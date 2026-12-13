# npl-ui

GPU-accelerated desktop UI framework for [NPL](https://github.com/kimmywork/npl) (WebGPU via `wgpu-native`, supporting Linux, macOS, and Windows), packaged as a **standalone schema-3 NPL package** with zero modifications required to the `npl` compiler or runtime.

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
# Run all 23 unit tests (via npli)
npl --locked test

# Build & run any example (use NPL_NATIVE_LINK=shared so compiled executables share libnpl_runtime)
NPL_NATIVE_LINK=shared npl --locked run studio-showcase
NPL_NATIVE_LINK=shared npl --locked run hello-window

# Headless PNG / PPM capture
NPL_NATIVE_LINK=shared npl --locked run studio-showcase --headless-png studio.png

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
     (github (kimmywork npl-ui) v0.1.0))
   ;; or during local development:
   ;; (dependencies (path "../npl-ui"))
   ```
3. Run `npl pkg resolve`, then import `(npl ui)` normally:
   ```scheme
   (import (scheme base) (npl ui))
   ```
