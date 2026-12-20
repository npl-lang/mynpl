# npl-ui

GPU-accelerated desktop UI framework for [NPL](https://github.com/kimmywork/npl) (WebGPU via `wgpu-native`, supporting Linux, macOS, and Windows), organized as a **multi-package schema-3 workspace** with zero modifications required to the `npl` compiler or runtime.

## Package Layout

- **Core subpackages under `lib/npl/ui/`** (re-exported by root `package.meta` via `(export (path ...))`):
  - `lib/npl/ui/core` (`npl-ui-core`): `native`, `signal`, `draw`, `path`, `async`, `text-edit`, `theme`, `scene`
  - `lib/npl/ui/anim` (`npl-ui-anim`): spring & tween animations
  - `lib/npl/ui/sxml` (`npl-ui-sxml`): declarative SXML VNode engine
  - `lib/npl/ui/tw` (`npl-ui-tw`): Tailwind-style utility notation
  - `lib/npl/ui/components` (`npl-ui-components`): `canvas`, `primitives`, `components`
  - `lib/npl/ui/inspector` (`npl-ui-inspector`): `inspector-model`, `inspector`
  - `lib/npl/ui/automation` (`npl-ui-automation`): headless UI automation & test driver
- **Optional subpackages under `pkgs/`**:
  - `pkgs/ds` (`npl-ui-ds`): Material Design 3, Fluent 2, IBM Carbon, Apple HIG, and Nune design systems
  - `pkgs/media` (`npl-ui-media`): audio playback & image decoding bindings
  - `pkgs/music` (`npl-ui-music`): Nune music client modules & NetEase integration
  - `pkgs/markdown` & `pkgs/markdown-html`: CommonMark / GFM parser & HTML renderer
- **Example application packages under `examples/`**:
  - `examples/ui` (`npl-ui-examples`): UI showcases and playgrounds
  - `examples/nune-music-player` (`nune-music-player`): standalone Nune music player app
  - `examples/fieldbook` (`mynpl-fieldbook-example`): Fieldbook showcase app

## Prerequisites

- An unmodified installation or build of `npl` (`npl`, `nplc`, `npli`, `include/npl/npl.h`, `lib/npl/libnpl_runtime.{so,dylib,dll}`)
- CMake >= 3.20 and a C99 compiler
- Platform system libraries:
  - **Linux**: `libx11-dev`, `libfreetype-dev`, `libfontconfig-dev`, `pkg-config`, Vulkan driver
  - **macOS**: Xcode Command Line Tools (Cocoa / Metal / CoreText)
  - **Windows**: Win32 SDK (MSVC or MinGW-w64)

## Build Native Library (`libnpl_ui`)

```bash
# 1. Fetch wgpu-native v29.0.1.1 (the sole third-party dependency)
./tools/fetch_wgpu_native.sh        # or ./tools/fetch_wgpu_native.ps1 on Windows

# 2. Build libnpl_ui and stage it (plus wgpu_native) into ./lib/npl/native/
cmake -S . -B build -DNPL_PREFIX=/path/to/npl/prefix
cmake --build build
```

`libnpl_ui` and its sibling `wgpu_native` are staged into `./lib/npl/native/` with `$ORIGIN` / `@loader_path` rpath, which `(npl native)` discovers automatically when running from this directory.

## Test & Run Examples (with unmodified `npl`)

```bash
# Run all tests across root and subpackages in parallel (via npli + (npl test))
NPL_NATIVE_LINK=shared npl --locked test --all -j 4

# Build & run any UI example
NPL_NATIVE_LINK=shared npl --manifest examples/ui/package.meta --locked run studio-showcase
NPL_NATIVE_LINK=shared npl --manifest examples/ui/package.meta --locked run hello-window

# Build & run the standalone Nune music player
NPL_NATIVE_LINK=shared npl --manifest examples/nune-music-player/package.meta --locked run nune-music-player

# Full visual quality gate
./tools/ui_visual_gate.sh
```

## Use `npl-ui` from Another NPL Project

1. Install `libnpl_ui` into your NPL toolchain prefix (or add `<npl-ui>/lib/npl/native` to `NPL_NATIVE_PATH`):
   ```bash
   cmake --install build --prefix /path/to/npl/prefix
   ```
2. Add `npl-ui` to your project's schema-3 `package.meta`:
   ```scheme
   (dependencies
     (github (npl-lang mynpl) v0.1.0))
   ;; or during local development:
   ;; (dependencies (path "../mynpl"))
   ```
3. Run `npl pkg resolve`, then import `(npl ui)` normally:
   ```scheme
   (import (scheme base) (npl ui))
   ```
