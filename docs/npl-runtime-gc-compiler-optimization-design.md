# NPL 语言 / 运行时 / 编译器性能与内存优化设计文档

> 目标仓库：`npl`（runtime / GC / compiler / stdlib）
> 背景输入：`mynpl/build/zune_music_player_memory_analysis.md` 及 macOS arm64 4 份 1ms CPU 采样（`sample_of_zune_music_player_01..04.txt`）
> 目标：消除长时运行桌面 GUI / 高频分配应用的内存棘轮（16.7GB 峰值）、O(全堆) Minor GC 卡顿以及热路径数值塔/TLS 分配开销。

---

## 1. 问题诊断总览

从 `zune_music_player` 30 分钟长时运行采样中观察到的语言/运行时层核心瓶颈：

| 现象 | 实测证据 | 根因定位 |
|---|---|---|
| 堆内存只增不减，峰值达 16.7GB | 4 份采样中 `npl_gc_sweep_internal` / `npl_bibop_full_sweep` 均为 **0 次** | `alloc.c` 与 `bibop.c` 只 `mmap` 不归还；Full GC 阈值 `max(live*2, 128MB)` 形成晋升棘轮 |
| Minor GC 占主线程非等待 CPU 第一热点（~15%） | `npl_bibop_minor_evacuate_and_sweep` (84–197 采样) + `npl_bibop_mark_remembered` (47–101 采样) | Minor GC 对整个 BIBOP 页表做 4 遍全表扫描，复杂度 **O(全堆)**，触碰大量冷页引起缺页 |
| 保守栈扫描误将垃圾固化进老年代 | `gc.c:38-56`, `bibop.c:548-585` | 页内只要有 1 个 pinned pair，整张 64KB 页直接晋升为 old |
| 后台/阻塞态不触发 GC | `bibop.c:271-315`, `alloc.c:535-549` | 仅在分配慢路径触发；blocked/excluded 线程的 locked pair 路径不调 `maybe_collect` |
| 整数位运算与比较触发完整 R7RS 数值塔 | Sample 02 中 `integer-division (33)` / `exact-integer-value (23)` / `integer-quotient (22)` / `integer-modulo (17)` | 缺少 fixnum 快速路径内联与原生位运算/字节序原语 |
| 跨动态库 Shadow-Stack / TLS 高频开销 | `_tlv_get_addr (36)` + `npl_gc_root (48)` + `restore (25)` | 每次 GC root 压栈/恢复均跨 dylib 查询动态 TLS |

### 1.1 Windows 2.38 GB 进程内存转储（DMP）实测佐证

对 Windows 实测运行态 `zune_music_player.DMP`（`MEM_PRIVATE COMMIT` 合计 **2,383.33 MB**）按页头魔数与对象 tag 全量统计：

| 内存区域 | 占用 | 占比 | 关键发现 |
|---|---:|---:|---|
| **`NPLMETA0`（1,331 个 1MB arena）** | **1,375.00 MB** | **57.7%** | 含 **~570 万个 `BOX_CLOSURE`（544.5 MB）** + **~330 万个 `BOX_CONTINUATION_SEGMENT`（203.9 MB）** + 约 **626 MB** 的 48B 对象头，长期未触发 Full GC 回收 |
| **`NPLBIBOP` 空闲/已清空页（382 页）** | **382.00 MB** | **16.0%** | 页头为 free/empty（`q1 = 0xffff00c3...`），未通过 `VirtualFree(..., MEM_DECOMMIT)` 归还 OS |
| **`NPLBIBOP` 活跃页（165 页）** | **165.00 MB** | **6.9%** | 正常活跃小对象 |
| **`NPLMETA1` 大对象（73 个）** | **112.00 MB** | **4.7%** | 含 50 MB 音频 `BOX_BYTEVECTOR` 等 |
| **非 NPL 原生内存（DX12 / UI / FFmpeg / OS）** | **349.33 MB** | **14.7%** | 其中 283.6 MB 为 DX12/AMD 上传堆，16 MB 为字形图集，49.8 MB 为线程栈与 FFmpeg/CRT |

补充设计要求（针对 `NPLMETA0` 与 Continuation Marks）：
1. **`NPLMETA0` 48 字节对象头压缩与 Full GC 回收**：当前每个小对象（如 32B~64B 的 closure / continuation segment）额外携带 48B `NPLMETA0` 元数据头，空间放大近 2 倍；且 Full GC 必须能回收空 `NPLMETA0` arena 并归还 OS。
2. **`BOX_CONTINUATION_SEGMENT`（tag 41）轻量化**：`with-continuation-mark` / `parameterize` 应优先使用栈帧内联 mark 或可被 Minor GC 回收的 young nursery 分配，避免每次动态绑定都直接落入 `NPLMETA0` 老年代。

---

## 2. P0 — GC 与内存管理架构改造

### 2.1 消除 Minor GC 的 O(全堆) 页表扫描（`runtime/bibop.c`）

**现状**：
- `npl_bibop_mark_remembered` 遍历所有已分配页 × 64 个 remember-set words。
- `npl_bibop_minor_evacuate_and_sweep` 对全页表做 4 遍线性扫描。当堆扩展到数 GB 时，每次 Minor GC 必须触碰数万~数十万冷页页头，导致 STW 线性恶化与大量缺页中断。

**设计方案**：
1. 在 `NplBibopPage` 页头增加双向侵入式链表指针（或紧凑动态数组）：
   - `young_list`：仅包含当前处于 young 代的 64KB 页。
   - `rem_list`：仅包含写屏障置位了 remembered-set bit 的 old 页（由写屏障在首次将 `rem_bitmap` 从全 0 置非 0 时入队，原子 CAS `in_rem_list` 标志位防重复入队）。
2. Minor GC 流程改为：
   - **Mark Remembered**：仅遍历 `rem_list`，扫描非零 bitmap slot；若整页扫描后无跨代指针，则清空 `in_rem_list` 并移出链表。
   - **Evacuate & Sweep**：仅遍历 `young_list`，将存活 young pair 复制到 old bump-pointer 页；清空 `young_list` 中可回收页并放回 `free_pages` 池。
3. **复杂度**：从 `O(total_pages)` 降至 `O(young_pages + remembered_pages)`，STW 与总堆大小彻底解耦。

### 2.2 消除页级 Pin 整页晋升（`runtime/bibop.c`, `runtime/gc.c`）

**现状**：保守扫描 C 栈命中某个 young pair 时，标记该 pair 的 pin bit，导致整张 64KB 页晋升为 old，其余 99% 已死亡或非 pin 的 slot 被迫滞留在老年代直到下一次 Full GC。

**设计方案**：
- **方案 A（推荐，改动小）**：为 pinned young pair 保持页留在 `young_list` 的同时，将其余未 pin 的存活 pair 正常 evacuate 到 old 页；将该页剩余未 pin slot 全部清零并挂入该页的 `pinned_free_mask`（不再将该页整体转成 old，下一次 Minor GC 若 pin 解除即可整页释放）。
- **方案 B（更彻底）**：将 `gc.c` 中已明确由编译器管理的 Scheme 帧全面切换到精确 Shadow-Stack，仅对 C FFI 回调边界做保守扫描，大幅降低误 pin 概率。

### 2.3 打破 Full GC 阈值棘轮与主动空闲整理（`runtime/gc-sweep.c`, `runtime/alloc.c`）

**现状**：`threshold = max(allocated * 2, 128MB)`，live 越大 Full GC 越稀少；后台阻塞时不触发 GC。

**设计方案**：
1. **双条件 Full GC 触发**：
   - 条件 1（总量上限封顶）：`next_full_threshold = min(live * 2, live + g_max_headroom)`（默认 `g_max_headroom = 256MB`，支持环境变量 `NPL_GC_MAX_HEADROOM` 配置）。
   - 条件 2（晋升预算）：记录 `old_promoted_since_full`，当自上次 Full GC 以来晋升到老年代的字节数超过 `max(64MB, live / 2)` 时，强制将下一次回收升级为 Full GC。
2. **修复 locked 分配路径**：`npl_bibop_alloc_pair` 的 blocked/excluded 路径增加原子计数 `g_alloc_since_gc`，达到阈值时置全局 `g_gc_requested = 1`，在安全点或 `npl_gc_block_end()` 立即检查触发回收。
3. **新增 Idle GC 提示 API**（`runtime/npl-gc.h`）：
   - 导出 `void npl_gc_hint_idle(void)`（Scheme 侧 `(gc-hint-idle!)`）：当应用进入后台/窗口最小化/空闲超过 2 秒且 `old_promoted_since_full > 16MB` 时，执行一次低延迟 Full GC + OS 物理页归还。

### 2.4 归还空闲内存给操作系统（`runtime/alloc.c`, `runtime/bibop.c`）

**现状**：1MB boxed chunk 与 1MB BIBOP superblock 一旦 `mmap` 便永久驻留进程地址空间，物理脏页无法被 OS 回收。

**设计方案**：
- 在 Full GC sweep 末尾遍历空 superblock / 空 boxed chunk：
  - 保留少量热缓存（例如最多保留 4 个空 1MB superblock 避免抖动）；
  - 超出保留上限的空块：
    - macOS / Linux：调用 `madvise(ptr, size, MADV_FREE)`（或对长期空闲块 `munmap` 并从页表摘除）；
    - Windows：调用 `VirtualFree(ptr, size, MEM_DECOMMIT)`（保留虚拟地址或 `MEM_RELEASE`）。
- BIBOP page table 扩容时，在确认所有线程完成 STW 同步后释放旧 generation 的页表数组，不再永久泄漏历代页表。

### 2.5 补齐 BIBOP 与分代诊断指标（`runtime/diag.c`）

在 `SIGINFO` / `NPL_STATS=1` 诊断输出中新增以下字段，确保可与 `vmmap` / `footprint` / Windows `PrivateMemorySize` 精确对账：
- `bibop.mapped_bytes`、`bibop.committed_bytes`
- `bibop.young_pages`、`bibop.old_pages`、`bibop.free_pages`、`bibop.pinned_pages`
- `bibop.remembered_pages`
- `gc.promoted_bytes_since_full`、`gc.full_threshold`、`gc.madvise_reclaimed_bytes`

---

## 3. P1 — 编译器与标准库热路径优化

### 3.1 Fixnum 快速路径内联（`nplc` 代码生成）

**问题**：Sample 02 显示大量 CPU 消耗在 `integer-quotient`、`integer-modulo`、`integer-add`、`compare-integers`、`odd?`、`even?` 的通用 R7RS 数值塔检查（`real? → rational? → integer?`）以及变参比较的 `npl_cons` 打包。

**设计方案**：
1. 在 MIR / C 代码生成层对 2 参数高频原语（`+`, `-`, `*`, `quotient`, `modulo`, `<`, `<=`, `=`, `>`, `>=`, `odd?`, `even?`）生成内联 fast-path：
   ```c
   if (LIKELY(npl_is_fixnum(a) && npl_is_fixnum(b))) {
       // 直接 CPU 指令计算 + 溢出检查，0 分配、0 函数调用
   } else {
       // 回退到通用 R7RS 数值塔慢路径
   }
   ```
2. 二元/三元比较（`(< a b)`、`(= a b)`）在编译期展开为固定参数调用，禁止为固定参数调用构造 rest-args pair 列表。

### 3.2 原生 Bytevector 字节序与 Fixnum 位运算原语（标准库）

在 `(npl bytevector)` 与 `(npl bitwise)` 中内置编译器可内联的原生原语（避免上层框架用 `quotient/modulo` 手写位运算）：
- 位运算：`fxand`, `fxior`, `fxxor`, `fxnot`, `fxarithmetic-shift`（单条机器指令，0 分配）。
- 字节序读写：`bytevector-u32-ref/le`, `bytevector-u32-set!/le`, `bytevector-s32-ref/le`, `bytevector-f32-ref/le`, `bytevector-f32-set!/le`（边界检查后直接 `memcpy` 4 字节，0 分配）。

### 3.3 降低 Shadow-Stack 与动态 TLS 开销（`nplc` + `runtime/gc.c`）

**问题**：Sample 02/04 中 `_tlv_get_addr` + `npl_gc_root` / `restore` 合计超过 120 采样。

**设计方案**：
1. **缓存线程上下文指针**：每个可能触发分配的编译函数在入口仅取一次 `NplThreadState *ts = npl_current_thread_state()`（或直接通过隐藏第一参数传入 `ts`），函数体内的 root 压栈/弹出全部改为内联指针操作：
   ```c
   size_t saved_roots = ts->root_len;
   ts->roots[ts->root_len++] = &local_var;
   ...
   ts->root_len = saved_roots;
   ```
   仅当 `ts->root_len >= ts->root_cap` 时才调用慢路径扩容函数，彻底消除高频跨 dylib 调用和 `_tlv_get_addr`。
2. **叶子函数免 Root**：对经过逃逸/分配分析确认不分配堆对象且不调用未知闭包的叶子函数，完全省略 shadow-stack 帧。

### 3.4 标准库高频高阶函数去闭包化（`(scheme base)`）

Sample 02 中 `for-each`（27 采样）与 `assoc`（29 采样）频繁触发 `npl_make_flat_closure` 和 `npl_segment_make`：
- 为 `for-each`、`map` 提供 1-list / 2-list 专用尾递归入口（不走通用 `case-lambda` / rest-list 解包）；
- `assoc` / `assq` / `assv` / `member` / `memq` 改为无内部闭包捕获的直接尾递归循环。

---

## 4. 验收指标与回归验证方案

1. **长时运行内存回归**：`NPL_STATS=1 ./build/zune_music_player` 连续播放 + 后台切出/切回 30 分钟：
   - 峰值 footprint 控制在 **< 600 MB**（修复前 16.7 GB）；
   - 后台静置 1 分钟后经 `madvise` / `MEM_DECOMMIT` 物理内存回落稳定，无单调增长；
   - `SIGINFO` 中 `gc.full_collections > 0` 且 `bibop.old_pages` 有回落。
2. **CPU 采样回归**：`sample` 2 秒采样中：
   - `npl_bibop_minor_evacuate_and_sweep` + `npl_bibop_mark_remembered` 占比降至 **< 3%**（修复前 ~15%）；
   - `_tlv_get_addr` 与 `integer-division` 在 UI 主循环中基本消失。
