# Static Native Linking & FFmpeg Media Support (`NPL_NATIVE_LINK=static`)

This document explains how `mynpl` (`npl-ui`) builds and links standalone native binaries with `NPL_NATIVE_LINK=static` (including FFmpeg audio/media support in `examples/nune-music-player`), and documents platform-specific linking behavior and caveats.

## How It Works

1. **CMake (`CMakeLists.txt`)**
   - `NPL_UI_STATIC_FFMPEG` defaults to `ON` on all platforms (Linux, macOS, Windows).
   - When `pkg-config` detects FFmpeg (`libavcodec`, `libavformat`, `libavutil`, `libswscale`, `libswresample`) at configure time, `libnpl_ui.a` compiles `ui_media.c` with `NPL_UI_HAS_FFMPEG=1` (and `NPL_UI_HAS_ALSA=1` on Linux when `alsa` is found).
   - If FFmpeg is not installed on the build host, or if `-DNPL_UI_STATIC_FFMPEG=OFF` is passed explicitly, `libnpl_ui.a` falls back to the stub implementation (`npl_ui_media_available()` returns `0`).

2. **Root Manifest (`package.meta`)**
   - In `static` mode, `npl` links `libnpl_ui.a`, `libwgpu_native.a`, and `libnpl_runtime.a` directly into the final executable—eliminating runtime dependencies on `libnpl_ui.{so,dylib,dll}`, `wgpu_native.{so,dylib,dll}`, and `libnpl_runtime.{so,dylib,dll}`.
   - **macOS & Windows**: Root `package.meta` declares:
     ```scheme
     (pkg-config
       (static
         (when (or (feature? darwin) (feature? windows))
           (optional "libavformat" "libavcodec" "libswscale" "libswresample" "libavutil"))))
     ```
     This uses the `(pkg-config ...)` support added in `kimmywork/npl#94` (PR #100) to query `pkg-config --static --libs` at link time, automatically discovering non-standard prefixes such as Homebrew (`/opt/homebrew/lib`, `/usr/local/lib`), MSYS2 (`/mingw64/lib`, `/ucrt64/lib`), or vcpkg. Because the entry is marked `(optional ...)`, hosts without FFmpeg still link cleanly against the stub `libnpl_ui.a`.
   - **Linux**: Root `package.meta` continues to link FFmpeg and ALSA via `(system-libs (linux (...)))` (`avformat`, `avcodec`, `swscale`, `swresample`, `avutil`, `asound`) rather than `pkg-config --static --libs`. Debian/Ubuntu split `-dev` packages declare dozens of transitive codec libraries in `Libs.private` (such as `-lvpx`, `-ldav1d`, `-lrsvg-2`, `-lx264`, `-lx265`) whose `-dev` packages are not installed by `libavcodec-dev`; linking against standard system paths via `-lavformat -lavcodec ...` avoids missing transitive `.a` errors on Ubuntu/Debian CI and developer machines.

3. **Shared Mode (`NPL_NATIVE_LINK=shared`)**
   - The `(pkg-config (static ...))` block is scoped strictly to `static` mode and emits no flags in `shared` mode, where `libnpl_ui.{so,dylib,dll}` already links its native dependencies at CMake build time.

## Building & Verifying

### Prerequisites

- **Linux (Debian/Ubuntu)**:
  ```bash
  sudo apt-get install -y libx11-dev libfreetype-dev libfontconfig-dev pkg-config \
    libavcodec-dev libavformat-dev libavutil-dev libswscale-dev libswresample-dev libasound2-dev
  ```
- **macOS (Homebrew)**:
  ```bash
  brew install ffmpeg pkg-config
  ```
- **Windows (MSYS2 UCRT64 / MinGW64)**:
  ```bash
  pacman -S mingw-w64-ucrt-x86_64-ffmpeg mingw-w64-ucrt-x86_64-pkgconf
  ```

### Build & Check Commands

```bash
# 1. Configure and build libnpl_ui.a (re-run whenever CMakeLists.txt changes)
./tools/fetch_wgpu_native.sh
cmake -S . -B build -G Ninja -DNPL_PREFIX=/path/to/npl/prefix
cmake --build build

# 2. Confirm FFmpeg symbols are compiled into libnpl_ui.a
nm -u lib/npl/native/libnpl_ui.a | grep avformat_open_input

# 3. Build standalone nune-music-player binary
NPL_NATIVE_LINK=static npl --manifest examples/nune-music-player/package.meta --locked -j 4 \
  build nune-music-player -o ./nune-music-player

# 4. Inspect dynamic library dependencies
# Linux:
ldd ./nune-music-player
# macOS:
otool -L ./nune-music-player
```

If `pkg-config` is installed in a custom location or using a non-default search path (e.g., vcpkg or custom static FFmpeg prefix), set `PKG_CONFIG` and/or `PKG_CONFIG_PATH` before running both `cmake` and `npl build`.

### Disabling FFmpeg in Static Builds

To build a smaller static archive without FFmpeg/ALSA dependencies:

```bash
cmake -S . -B build -G Ninja -DNPL_PREFIX=/path/to/npl/prefix -DNPL_UI_STATIC_FFMPEG=OFF
cmake --build build
```

## Platform Limits & Zero-Dynamic-Library Notes

Even with `NPL_NATIVE_LINK=static`, GUI/GPU desktop applications still link against OS-provided system libraries:

- **macOS**: System frameworks (`Cocoa`, `Metal`, `QuartzCore`, `AudioToolbox`, etc.) and `libSystem.B.dylib` are always dynamically linked by Apple's ABI; fully static executables are not supported on macOS. Note also that Homebrew's `ffmpeg` ships `.dylib` files alongside `.a` files, so macOS `ld64` links dynamically against Homebrew's FFmpeg dylibs unless `PKG_CONFIG_PATH` points to a static-only FFmpeg prefix.
- **Windows**: Core Win32/DirectX DLLs (`kernel32.dll`, `user32.dll`, `d3d12.dll`, `dxgi.dll`, `winmm.dll`, etc.) are always provided by the OS.
- **Linux**: X11/Vulkan/GPU drivers and glibc are normally dynamically linked so the binary works with the host's GPU driver stack.

If truly self-contained audio playback with zero external FFmpeg runtime dependencies is desired in the future (especially on macOS/Windows), `ui_media.c`'s audio path can optionally swap FFmpeg for header-only decoders (`miniaudio` + `dr_mp3` / `dr_flac` / `stb_vorbis`) or OS-native decoders (`AudioToolbox` on macOS, `Media Foundation` on Windows) while keeping FFmpeg optional for video recording.
