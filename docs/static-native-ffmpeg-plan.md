# Static Native Builds & FFmpeg Audio Follow-up Plan

> Tracking follow-up work after `npl-lang/mynpl` PR #6 (`5ae236f`) and `kimmywork/npl` #94 (merged in PR #100, `600723a`).

## 1. Current Status & Context

- In PR #6 (`5ae236f`), `npl-ui` added `NPL_NATIVE_LINK=static` support (`libnpl_ui.a` + `libwgpu_native.a`), eliminating runtime dependencies on `libnpl_ui`, `libwgpu_native`, and `libnpl_runtime`.
- Because `package.meta` previously lacked `pkg-config` and `-L` support, `CMakeLists.txt` defaulted `NPL_UI_STATIC_FFMPEG=OFF` on macOS and Windows, and `package.meta` omitted FFmpeg from `darwin`/`windows` `system-libs`. As a result, `examples/nune-music-player` built with `--native=static` launches its GPU UI on macOS/Windows but cannot play audio (`NPL_UI_HAS_FFMPEG` is unset in `libnpl_ui.a`).
- Upstream `kimmywork/npl` status as of 2026-12-25:
  - **#94 (Merged in PR #100, `600723a`)**: `package.meta` `(native ...)` now supports `(pkg-config ...)`, `(lib-dirs ...)`, `(link-flags ...)`, `(optional ...)`, `(when ...)`, and `(static ...)` / `(shared ...)` scoping.
  - **#95 (Open, `elaborated`)**: `SIGSEGV` (exit 139) in `npl -j 4 build` right after parallel module precompile + `ensure-project-native!`. Until #95 is fixed and merged, use `-j 1` in CI/local builds if the crash reproduces.
  - **PR #104 (Open)**: Fixes Windows COFF / macOS Mach-O cstring section translation for seeds emitted after PR #100. Merge/wait for PR #104 before validating macOS/Windows builds against latest `kimmywork/npl` `master`.

## 2. Pre-flight Check (Important)

In `kimmywork/npl` PR #100, `pkg-run-pkg-config` always invokes `pkg-config --static --libs <pkg>` when `mode = "static"`. On systems with dynamically installed FFmpeg (e.g., Ubuntu `libavcodec-dev` or macOS Homebrew `ffmpeg`), `pkg-config --static --libs libavcodec` expands `Requires.private` / `Libs.private` and will fail if any private `.pc` dependency is missing.

Before editing `package.meta`, run on each target platform:

```bash
pkg-config --static --libs libavcodec libavformat libavutil libswscale libswresample
```

- **If it succeeds (exit 0)**: proceed directly with Section 3.
- **If it fails due to missing `Requires.private`**: first patch `lib/scheme/internal/frontend/package-meta.scm` in `kimmywork/npl` so `pkg-run-pkg-config` either falls back from `--static --libs` to `--libs` when static `.pc` resolution fails, or exposes an explicit mode toggle for linking shared system/Homebrew libraries from a static NPL binary.

## 3. Concrete Changes for `npl-lang/mynpl`

### 3.1 `CMakeLists.txt`

Enable `NPL_UI_STATIC_FFMPEG` by default across all platforms (whenever `PkgConfig` finds FFmpeg), removing the macOS/Windows opt-out branch:

```cmake
option(NPL_UI_STATIC_FFMPEG "Enable FFmpeg in static libnpl_ui.a" ON)
```

### 3.2 Root `package.meta`

Move FFmpeg (and Linux ALSA) from hardcoded `system-libs` into `(pkg-config ...)` scoped to `static`, and scope `system-libs` entries to `static` so `shared` builds do not over-link:

```scheme
  (native
    (prebuilt
      (linux-x86_64
        (static "lib/npl/native/libnpl_ui.a" "lib/npl/native/libwgpu_native.a")
        (shared "lib/npl/native/libnpl_ui.so"))
      (linux-arm64
        (static "lib/npl/native/libnpl_ui.a" "lib/npl/native/libwgpu_native.a")
        (shared "lib/npl/native/libnpl_ui.so"))
      (darwin-arm64
        (static "lib/npl/native/libnpl_ui.a" "lib/npl/native/libwgpu_native.a")
        (shared "lib/npl/native/libnpl_ui.dylib"))
      (darwin-x86_64
        (static "lib/npl/native/libnpl_ui.a" "lib/npl/native/libwgpu_native.a")
        (shared "lib/npl/native/libnpl_ui.dylib"))
      (windows-x86_64
        (static "lib/npl/native/libnpl_ui.a" "lib/npl/native/libwgpu_native.a")
        (shared "lib/npl/native/libnpl_ui.dll.a")))
    (pkg-config
      (static
        (optional "libavcodec" "libavformat" "libavutil" "libswscale" "libswresample")
        (when (feature? linux)
          (optional "alsa"))))
    (system-libs
      (linux
        ((static "X11" "freetype" "fontconfig" "dl" "pthread" "m")))
      (darwin
        ((static
           (framework "Cocoa")
           (framework "QuartzCore")
           (framework "Metal")
           (framework "CoreText")
           (framework "CoreGraphics")
           (framework "CoreFoundation")
           (framework "Foundation")
           (framework "AudioToolbox")
           (framework "IOKit")
           (framework "Security")
           "objc")))
      (windows
        ((static
           "user32" "gdi32" "imm32" "winmm"
           "d3d12" "dxgi" "d3dcompiler" "opengl32"
           "ws2_32" "userenv" "bcrypt" "ntdll" "advapi32" "shell32" "ole32")))))
```

### 3.3 Refresh All Lockfiles

Modifying the root `package.meta` updates the package content hash. Re-resolve all 6 manifests:

```bash
for m in \
  package.meta \
  pkgs/ds/package.meta \
  pkgs/music/package.meta \
  examples/nune-music-player/package.meta \
  examples/ui/package.meta \
  examples/fieldbook/package.meta; do
  npl --manifest "$m" pkg resolve
done
```

### 3.4 Verification Checklist

1. **Rebuild native static archive** (if reusing an existing `build/` directory, pass `-DNPL_UI_STATIC_FFMPEG=ON` or clean `build/`).
2. **Build & run `nune-music-player` statically** (use `-j 1` until `kimmywork/npl#95` lands):
   ```bash
   NPL_NATIVE_LINK=static npl --manifest examples/nune-music-player/package.meta --locked -j 1 build nune-music-player -o /tmp/nune-static
   /tmp/nune-static
   ```
   - Confirm UI launches from `/tmp` without `NPL_NATIVE_PATH` or `LD_LIBRARY_PATH`.
   - Confirm audio playback works on macOS, Linux, and Windows.
   - Verify via `ldd /tmp/nune-static` (Linux) / `otool -L /tmp/nune-static` (macOS) that `libnpl_ui`, `libwgpu_native`, and `libnpl_runtime` are not dynamically linked.
3. **Regression test shared/interpreter mode**:
   ```bash
   NPL_NATIVE_LINK=shared npl --locked test --all -j 1
   ```

## 4. Long-Term Note: Zero Third-Party Dynamic Dependencies

- Truly zero-dynamic-library GUI binaries are not possible on desktop OSes (macOS forbids static linking of system libraries/frameworks; Windows requires system DLLs like `kernel32`/`user32`/`d3d12`; Linux Vulkan/X11/ALSA/glibc require dynamic system libraries).
- The practical standalone target is **zero third-party dynamic libraries** (OS system libraries only).
- If full self-contained distribution without requiring FFmpeg installed on end-user machines is desired, prefer replacing FFmpeg audio decoding in `ui_media.c` with lightweight single-header C decoders (`miniaudio` / `dr_mp3` / `dr_flac` / `stb_vorbis`) or native OS media APIs (`AudioToolbox` / `Media Foundation`) rather than maintaining custom static FFmpeg builds and transitive dependency trees per platform.
