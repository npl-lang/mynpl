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

- An unmodified installation or build of `npl` (`npl`, `nplc`, `npli`, `include/npl/npl.h`, `lib/npl/libnpl_runtime.{a,so,dylib,dll}`)
- CMake >= 3.20 and a C99 compiler
- Platform system libraries:
  - **Linux**: `libx11-dev`, `libfreetype-dev`, `libfontconfig-dev`, `pkg-config`, Vulkan driver (plus `libavcodec-dev`, `libavformat-dev`, `libavutil-dev`, `libswscale-dev`, `libswresample-dev`, `libasound2-dev` for media/audio)
  - **macOS**: Xcode Command Line Tools (Cocoa / Metal / CoreText); install `brew install ffmpeg pkg-config` for audio/media support (including static builds)
  - **Windows**: Win32 SDK (MSVC or MinGW-w64); install FFmpeg + `pkg-config` via MSYS2 or vcpkg for audio/media support (including static builds)

## Build Native Library (`libnpl_ui`)

```bash
# 1. Fetch wgpu-native v29.0.1.1 (the sole third-party dependency)
./tools/fetch_wgpu_native.sh        # or ./tools/fetch_wgpu_native.ps1 on Windows

# 2. Build both static (libnpl_ui.a) and shared (libnpl_ui.{so,dylib,dll})
#    and stage them (plus wgpu_native) into ./lib/npl/native/
cmake -S . -B build -DNPL_PREFIX=/path/to/npl/prefix
cmake --build build
```

Both static (`libnpl_ui.a` + `libwgpu_native.a`) and shared (`libnpl_ui.{so,dylib,dll}` + `wgpu_native`) libraries are staged into `./lib/npl/native/`, and `npl build` also invokes CMake automatically via `CMakeLists.txt`.

## Standalone Static Binaries (`NPL_NATIVE_LINK=static`)

With `NPL_NATIVE_LINK=static`, `npl` links `libnpl_ui.a`, `libwgpu_native.a`, and `libnpl_runtime.a` directly into a single self-contained executable that runs from any directory without `NPL_NATIVE_PATH` or external `.so`/`.dylib` files:

```bash
# Build a self-contained Nune music player binary
NPL_NATIVE_LINK=static npl --manifest examples/nune-music-player/package.meta --locked -j 4 build nune-music-player -o ./nune-music-player
./nune-music-player

# Build any other UI example statically
NPL_NATIVE_LINK=static npl --manifest examples/ui/package.meta --locked -j 4 build hello-window -o ./hello-window
./hello-window
```

FFmpeg audio/media support is enabled in `libnpl_ui.a` by default on all platforms whenever CMake finds FFmpeg via `pkg-config` (`NPL_UI_STATIC_FFMPEG=ON`). On macOS and Windows, root `package.meta` resolves FFmpeg link flags automatically via `(pkg-config (static ...))`; on Linux, it links via `system-libs`. Pass `-DNPL_UI_STATIC_FFMPEG=OFF` to CMake to build a media-free static archive. See [docs/static-native-linking.md](docs/static-native-linking.md) for platform details and troubleshooting.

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

1. Add `npl-ui` to your project's schema-3 `package.meta`:
   ```scheme
   (dependencies
     (github (npl-lang mynpl) v0.1.0))
   ;; or during local development:
   ;; (dependencies (path "../mynpl"))
   ```
2. Run `npl pkg resolve`, then import `(npl ui)` normally:
   ```scheme
   (import (scheme base) (npl ui))
   ```
3. Build statically with `NPL_NATIVE_LINK=static npl build` (or install `libnpl_ui` into your NPL prefix via `cmake --install build --prefix /path/to/npl/prefix` for shared/interpreter runs).
