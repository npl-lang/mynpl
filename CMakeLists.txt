cmake_minimum_required(VERSION 3.20)
project(npl_ui VERSION 0.1.0 LANGUAGES C)

set(CMAKE_C_STANDARD 99)
set(CMAKE_C_STANDARD_REQUIRED ON)
set(CMAKE_C_EXTENSIONS OFF)

# ---- Locate installed NPL SDK (unmodified npl master) -----------------------
set(NPL_PREFIX "" CACHE PATH "Prefix of installed NPL toolchain (contains include/npl and lib/npl)")
if(NOT NPL_PREFIX AND DEFINED ENV{NPL_PREFIX})
  set(NPL_PREFIX "$ENV{NPL_PREFIX}")
endif()
if(NOT NPL_PREFIX)
  find_program(_npl_cli NAMES npl nplc npli)
  if(_npl_cli)
    get_filename_component(_npl_bin_dir "${_npl_cli}" DIRECTORY)
    get_filename_component(NPL_PREFIX "${_npl_bin_dir}" DIRECTORY)
  endif()
endif()

find_path(NPL_INCLUDE_DIR
  NAMES npl/npl.h
  HINTS "${NPL_PREFIX}/include" "$ENV{NPL_INCLUDE}"
)
if(NOT NPL_INCLUDE_DIR)
  message(FATAL_ERROR
    "Could not find npl/npl.h. Pass -DNPL_PREFIX=/path/to/npl/prefix (or build tree).")
endif()

# Support both <prefix>/include/npl/npl.h and checkout runtime/npl.h
set(_npl_inc_dirs "${NPL_INCLUDE_DIR}" "${NPL_INCLUDE_DIR}/npl")

set(NPL_NATIVE_LINK "shared" CACHE STRING "NPL native link mode (shared or static)")

find_library(NPL_RUNTIME_SHARED
  NAMES npl_runtime libnpl_runtime
  HINTS "${NPL_PREFIX}/lib/npl" "${NPL_PREFIX}/lib"
)
if(NOT NPL_RUNTIME_SHARED AND NOT APPLE AND NOT NPL_NATIVE_LINK STREQUAL "static")
  message(FATAL_ERROR
    "Could not find shared libnpl_runtime under ${NPL_PREFIX}/lib/npl.")
endif()

# ---- Locate wgpu-native (only third-party dependency) -----------------------
set(NPL_WGPU_NATIVE_VERSION "v29.0.1.1" CACHE STRING "wgpu-native release tag")
set(NPL_WGPU_NATIVE_DIR "" CACHE PATH "Path to extracted wgpu-native archive")

if(NOT NPL_WGPU_NATIVE_DIR)
  if(WIN32)
    if(MSVC)
      set(_npl_wgpu_target "windows-x86_64-msvc")
    else()
      set(_npl_wgpu_target "windows-x86_64-gnu")
    endif()
  elseif(APPLE)
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "arm64|aarch64")
      set(_npl_wgpu_target "macos-aarch64")
    else()
      set(_npl_wgpu_target "macos-x86_64")
    endif()
  else()
    if(CMAKE_SYSTEM_PROCESSOR MATCHES "aarch64|arm64")
      set(_npl_wgpu_target "linux-aarch64")
    else()
      set(_npl_wgpu_target "linux-x86_64")
    endif()
  endif()
  set(_npl_wgpu_default "${CMAKE_SOURCE_DIR}/.cache/wgpu-native/${NPL_WGPU_NATIVE_VERSION}/${_npl_wgpu_target}")
  if(EXISTS "${_npl_wgpu_default}/include/webgpu/webgpu.h")
    set(NPL_WGPU_NATIVE_DIR "${_npl_wgpu_default}")
  endif()
endif()

if(NOT NPL_WGPU_NATIVE_DIR OR NOT EXISTS "${NPL_WGPU_NATIVE_DIR}/include/webgpu/webgpu.h")
  message(FATAL_ERROR
    "wgpu-native (${NPL_WGPU_NATIVE_VERSION}) not found. "
    "Run ./tools/fetch_wgpu_native.sh (or .ps1) or pass -DNPL_WGPU_NATIVE_DIR=<dir>.")
endif()

# ---- Sources & platform bindings --------------------------------------------
set(_ui_native_dir "${CMAKE_SOURCE_DIR}/lib/npl/ui/native")
set(_npl_ui_core_sources
  ${_ui_native_dir}/ui_handles.c
  ${_ui_native_dir}/ui_gpu_wgpu.c
  ${_ui_native_dir}/ui_image_registry.c
  ${_ui_native_dir}/ui_gpu_pipelines.c
  ${_ui_native_dir}/ui_gpu_cmds.c
  ${_ui_native_dir}/ui_gpu_glass.c
  ${_ui_native_dir}/ui_material.c
  ${_ui_native_dir}/ui_layout.c
  ${_ui_native_dir}/ui_scene.c
  ${_ui_native_dir}/ui_text.c
  ${_ui_native_dir}/ui_text_cache.c
  ${_ui_native_dir}/ui_path.c
  ${_ui_native_dir}/ui_eq.c
  ${_ui_native_dir}/ui_ffi.c
)
set(_npl_ui_media_source "${_ui_native_dir}/ui_media.c")

set(_npl_ui_libs "")
set(_npl_ui_defs "")
set(_npl_ui_media_defs "")
set(_npl_ui_media_static_defs "")
set(_npl_ui_includes ${_npl_inc_dirs} "${NPL_WGPU_NATIVE_DIR}/include")
set(_npl_ui_media_includes "")

# Enable FFmpeg in static libnpl_ui.a on all platforms when pkg-config finds
# FFmpeg at configure time. Root package.meta resolves FFmpeg linker flags via
# (pkg-config (static ...)) on macOS/Windows (supporting Homebrew, MSYS2, and
# vcpkg prefixes) and via system-libs on Linux. Pass -DNPL_UI_STATIC_FFMPEG=OFF
# to build a media-free static archive.
option(NPL_UI_STATIC_FFMPEG "Enable FFmpeg in static libnpl_ui.a" ON)

if(WIN32)
  list(APPEND _npl_ui_core_sources ${_ui_native_dir}/ui_platform_win32.c)
  if(EXISTS "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.dll.a")
    set(_npl_wgpu_link "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.dll.a")
    set(_npl_wgpu_static "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.a")
  else()
    set(_npl_wgpu_link "${NPL_WGPU_NATIVE_DIR}/lib/wgpu_native.dll.lib")
    set(_npl_wgpu_static "${NPL_WGPU_NATIVE_DIR}/lib/wgpu_native.lib")
  endif()
  set(_npl_wgpu_runtime "${NPL_WGPU_NATIVE_DIR}/lib/wgpu_native.dll")
  list(APPEND _npl_ui_libs "${_npl_wgpu_link}" user32 gdi32 imm32 winmm)
  if(NOT MSVC)
    list(APPEND _npl_ui_libs -Wl,-Bstatic pthread -Wl,-Bdynamic)
  endif()
  find_package(PkgConfig QUIET)
  if(PkgConfig_FOUND)
    pkg_check_modules(NPL_UI_FFMPEG QUIET libavcodec libavformat libavutil libswscale libswresample)
    if(NPL_UI_FFMPEG_FOUND)
      list(APPEND _npl_ui_media_defs NPL_UI_HAS_FFMPEG=1)
      if(NPL_UI_STATIC_FFMPEG)
        list(APPEND _npl_ui_media_static_defs NPL_UI_HAS_FFMPEG=1)
      endif()
      list(APPEND _npl_ui_media_includes ${NPL_UI_FFMPEG_INCLUDE_DIRS})
      list(APPEND _npl_ui_libs ${NPL_UI_FFMPEG_LINK_LIBRARIES})
    endif()
  endif()
elseif(APPLE)
  enable_language(OBJC)
  list(APPEND _npl_ui_core_sources ${_ui_native_dir}/ui_platform_macos.m)
  set(_npl_wgpu_link "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.dylib")
  set(_npl_wgpu_runtime "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.dylib")
  set(_npl_wgpu_static "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.a")
  list(APPEND _npl_ui_libs "${_npl_wgpu_link}"
    "-framework Cocoa" "-framework QuartzCore" "-framework CoreText"
    "-framework CoreGraphics" "-framework CoreFoundation"
    "-framework AudioToolbox")
  find_package(PkgConfig QUIET)
  if(PkgConfig_FOUND)
    pkg_check_modules(NPL_UI_FFMPEG QUIET libavcodec libavformat libavutil libswscale libswresample)
    if(NPL_UI_FFMPEG_FOUND)
      list(APPEND _npl_ui_media_defs NPL_UI_HAS_FFMPEG=1)
      if(NPL_UI_STATIC_FFMPEG)
        list(APPEND _npl_ui_media_static_defs NPL_UI_HAS_FFMPEG=1)
      endif()
      list(APPEND _npl_ui_media_includes ${NPL_UI_FFMPEG_INCLUDE_DIRS})
      list(APPEND _npl_ui_libs ${NPL_UI_FFMPEG_LINK_LIBRARIES})
    endif()
  endif()
else()
  list(APPEND _npl_ui_core_sources ${_ui_native_dir}/ui_platform_linux.c)
  set(_npl_wgpu_link "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.so")
  set(_npl_wgpu_runtime "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.so")
  set(_npl_wgpu_static "${NPL_WGPU_NATIVE_DIR}/lib/libwgpu_native.a")
  find_package(PkgConfig QUIET)
  if(PkgConfig_FOUND)
    pkg_check_modules(NPL_UI_X11 QUIET x11)
    pkg_check_modules(NPL_UI_FT QUIET freetype2 fontconfig)
    pkg_check_modules(NPL_UI_FFMPEG QUIET libavcodec libavformat libavutil libswscale libswresample)
    pkg_check_modules(NPL_UI_ALSA QUIET alsa)
  endif()
  if(NPL_UI_FFMPEG_FOUND)
    list(APPEND _npl_ui_media_defs NPL_UI_HAS_FFMPEG=1)
    if(NPL_UI_STATIC_FFMPEG)
      list(APPEND _npl_ui_media_static_defs NPL_UI_HAS_FFMPEG=1)
    endif()
    list(APPEND _npl_ui_media_includes ${NPL_UI_FFMPEG_INCLUDE_DIRS})
    list(APPEND _npl_ui_libs ${NPL_UI_FFMPEG_LINK_LIBRARIES})
  endif()
  if(NPL_UI_ALSA_FOUND)
    list(APPEND _npl_ui_media_defs NPL_UI_HAS_ALSA=1)
    if(NPL_UI_STATIC_FFMPEG)
      list(APPEND _npl_ui_media_static_defs NPL_UI_HAS_ALSA=1)
    endif()
    list(APPEND _npl_ui_media_includes ${NPL_UI_ALSA_INCLUDE_DIRS})
    list(APPEND _npl_ui_libs ${NPL_UI_ALSA_LIBRARIES})
  endif()
  if(NPL_UI_X11_FOUND)
    list(APPEND _npl_ui_includes ${NPL_UI_X11_INCLUDE_DIRS})
    list(APPEND _npl_ui_libs ${NPL_UI_X11_LIBRARIES})
  else()
    list(APPEND _npl_ui_libs X11)
  endif()
  if(NPL_UI_FT_FOUND)
    list(APPEND _npl_ui_defs NPL_UI_HAS_FREETYPE=1)
    list(APPEND _npl_ui_includes ${NPL_UI_FT_INCLUDE_DIRS})
    list(APPEND _npl_ui_libs ${NPL_UI_FT_LIBRARIES})
  else()
    find_package(Freetype QUIET)
    find_library(NPL_UI_FONTCONFIG_LIB fontconfig)
    find_path(NPL_UI_FONTCONFIG_INC fontconfig/fontconfig.h)
    if(Freetype_FOUND AND NPL_UI_FONTCONFIG_LIB)
      list(APPEND _npl_ui_defs NPL_UI_HAS_FREETYPE=1)
      list(APPEND _npl_ui_includes ${FREETYPE_INCLUDE_DIRS} ${NPL_UI_FONTCONFIG_INC})
      list(APPEND _npl_ui_libs ${FREETYPE_LIBRARIES} ${NPL_UI_FONTCONFIG_LIB})
    endif()
  endif()
  list(APPEND _npl_ui_libs "${_npl_wgpu_link}" m pthread)
endif()

if(NPL_UI_FFMPEG_FOUND)
  message(STATUS "npl_ui: FFmpeg found (static libnpl_ui.a FFmpeg=${NPL_UI_STATIC_FFMPEG})")
else()
  message(STATUS "npl_ui: FFmpeg not found; building media stubs")
endif()

# ---- Embed WGSL shaders into generated header -------------------------------
set(_npl_ui_shader_dir "${_ui_native_dir}/shaders")
set(_npl_ui_shader_header "${CMAKE_BINARY_DIR}/generated/ui_shaders_embedded.h")
file(GLOB _npl_ui_shader_files CONFIGURE_DEPENDS "${_npl_ui_shader_dir}/*.wgsl")
add_custom_command(
  OUTPUT "${_npl_ui_shader_header}"
  DEPENDS "${CMAKE_SOURCE_DIR}/cmake/embed_shaders.cmake" ${_npl_ui_shader_files}
  COMMAND ${CMAKE_COMMAND}
    -DSHADER_DIR=${_npl_ui_shader_dir}
    -DOUT=${_npl_ui_shader_header}
    -P "${CMAKE_SOURCE_DIR}/cmake/embed_shaders.cmake"
  COMMENT "npl_ui: embedding WGSL shaders"
  VERBATIM)
add_custom_target(npl_ui_shaders DEPENDS "${_npl_ui_shader_header}")

# ---- Output directory for shared & static native libraries ------------------
set(NPL_NATIVE_OUTPUT_DIR "${CMAKE_SOURCE_DIR}/lib/npl/native" CACHE PATH
  "Directory where libnpl_ui and sibling wgpu_native are staged for (npl native)")

# Optional sanitizer instrumentation for native debugging (OFF | address | thread | undefined).
set(NPL_UI_SANITIZER "OFF" CACHE STRING "Enable Clang/GCC sanitizer for libnpl_ui (OFF, address, thread, undefined)")
set_property(CACHE NPL_UI_SANITIZER PROPERTY STRINGS OFF address thread undefined)

# Shared OBJECT library for all non-media sources (compiled once for both targets).
add_library(npl_ui_objects OBJECT ${_npl_ui_core_sources})
add_dependencies(npl_ui_objects npl_ui_shaders)
set_target_properties(npl_ui_objects PROPERTIES POSITION_INDEPENDENT_CODE ON)
target_include_directories(npl_ui_objects PRIVATE
  "${_ui_native_dir}"
  "${CMAKE_BINARY_DIR}/generated"
  ${_npl_ui_includes}
)
if(_npl_ui_defs)
  target_compile_definitions(npl_ui_objects PRIVATE ${_npl_ui_defs})
endif()
if(MSVC)
  target_compile_options(npl_ui_objects PRIVATE /W3)
else()
  target_compile_options(npl_ui_objects PRIVATE -Wall -Wextra)
endif()
if(NPL_UI_SANITIZER AND NOT NPL_UI_SANITIZER STREQUAL "OFF" AND NOT MSVC)
  message(STATUS "npl_ui: enabling sanitizer=${NPL_UI_SANITIZER}")
  target_compile_options(npl_ui_objects PRIVATE "-fsanitize=${NPL_UI_SANITIZER}" -fno-omit-frame-pointer -g)
endif()

# ---- Static archive libnpl_ui.a (for NPL_NATIVE_LINK=static) ----------------
add_library(npl_ui_static STATIC
  $<TARGET_OBJECTS:npl_ui_objects>
  ${_npl_ui_media_source}
)
add_dependencies(npl_ui_static npl_ui_shaders)
set_target_properties(npl_ui_static PROPERTIES
  OUTPUT_NAME "npl_ui"
  ARCHIVE_OUTPUT_DIRECTORY "${NPL_NATIVE_OUTPUT_DIR}"
)
target_include_directories(npl_ui_static PRIVATE
  "${_ui_native_dir}"
  "${CMAKE_BINARY_DIR}/generated"
  ${_npl_ui_includes}
  ${_npl_ui_media_includes}
)
if(_npl_ui_defs OR _npl_ui_media_static_defs)
  target_compile_definitions(npl_ui_static PRIVATE ${_npl_ui_defs} ${_npl_ui_media_static_defs})
endif()
if(MSVC)
  target_compile_options(npl_ui_static PRIVATE /W3)
else()
  target_compile_options(npl_ui_static PRIVATE -Wall -Wextra)
endif()
if(NPL_UI_SANITIZER AND NOT NPL_UI_SANITIZER STREQUAL "OFF" AND NOT MSVC)
  target_compile_options(npl_ui_static PRIVATE "-fsanitize=${NPL_UI_SANITIZER}" -fno-omit-frame-pointer -g)
endif()

if(EXISTS "${_npl_wgpu_static}")
  get_filename_component(_wgpu_static_name "${_npl_wgpu_static}" NAME)
  add_custom_command(TARGET npl_ui_static POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory "${NPL_NATIVE_OUTPUT_DIR}"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
      "${_npl_wgpu_static}" "${NPL_NATIVE_OUTPUT_DIR}/${_wgpu_static_name}"
    COMMENT "npl_ui: staging ${_wgpu_static_name} beside libnpl_ui.a"
  )
endif()

# ---- Shared library libnpl_ui.{so,dylib,dll} (for npli / shared builds) -----
if(APPLE OR NPL_RUNTIME_SHARED)
  add_library(npl_ui SHARED
    $<TARGET_OBJECTS:npl_ui_objects>
    ${_npl_ui_media_source}
  )
  add_dependencies(npl_ui npl_ui_shaders)
  set_target_properties(npl_ui PROPERTIES
    OUTPUT_NAME "npl_ui"
    LIBRARY_OUTPUT_DIRECTORY "${NPL_NATIVE_OUTPUT_DIR}"
    RUNTIME_OUTPUT_DIRECTORY "${NPL_NATIVE_OUTPUT_DIR}"
    ARCHIVE_OUTPUT_DIRECTORY "${NPL_NATIVE_OUTPUT_DIR}"
  )
  target_include_directories(npl_ui PRIVATE
    "${_ui_native_dir}"
    "${CMAKE_BINARY_DIR}/generated"
    ${_npl_ui_includes}
    ${_npl_ui_media_includes}
  )
  if(_npl_ui_defs OR _npl_ui_media_defs)
    target_compile_definitions(npl_ui PRIVATE ${_npl_ui_defs} ${_npl_ui_media_defs})
  endif()

  if(APPLE)
    # Resolve runtime NplVal helpers from the host npli/nplc shared runtime.
    target_link_options(npl_ui PRIVATE "-Wl,-undefined,dynamic_lookup")
    set_target_properties(npl_ui PROPERTIES
      BUILD_RPATH "@loader_path"
      INSTALL_RPATH "@loader_path"
    )
  elseif(WIN32)
    target_link_libraries(npl_ui PRIVATE "${NPL_RUNTIME_SHARED}")
    if(MSVC)
      set_target_properties(npl_ui PROPERTIES WINDOWS_EXPORT_ALL_SYMBOLS ON)
    else()
      target_link_options(npl_ui PRIVATE -Wl,--export-all-symbols)
    endif()
  else()
    target_link_libraries(npl_ui PRIVATE "${NPL_RUNTIME_SHARED}")
    set_target_properties(npl_ui PROPERTIES
      BUILD_RPATH "$ORIGIN"
      INSTALL_RPATH "$ORIGIN"
    )
  endif()
  target_link_libraries(npl_ui PRIVATE ${_npl_ui_libs})

  if(MSVC)
    target_compile_options(npl_ui PRIVATE /W3)
  else()
    target_compile_options(npl_ui PRIVATE -Wall -Wextra)
  endif()
  if(NPL_UI_SANITIZER AND NOT NPL_UI_SANITIZER STREQUAL "OFF" AND NOT MSVC)
    target_compile_options(npl_ui PRIVATE "-fsanitize=${NPL_UI_SANITIZER}" -fno-omit-frame-pointer -g)
    target_link_options(npl_ui PRIVATE "-fsanitize=${NPL_UI_SANITIZER}")
  endif()

  # Copy wgpu_native shared library beside libnpl_ui so $ORIGIN/@loader_path finds it.
  get_filename_component(_wgpu_rt_name "${_npl_wgpu_runtime}" NAME)
  add_custom_command(TARGET npl_ui POST_BUILD
    COMMAND ${CMAKE_COMMAND} -E make_directory "${NPL_NATIVE_OUTPUT_DIR}"
    COMMAND ${CMAKE_COMMAND} -E copy_if_different
      "${_npl_wgpu_runtime}" "${NPL_NATIVE_OUTPUT_DIR}/${_wgpu_rt_name}"
    COMMENT "npl_ui: staging ${_wgpu_rt_name} beside libnpl_ui"
  )

  # Optional install into <NPL_PREFIX>/lib/npl/native for global discovery.
  install(TARGETS npl_ui npl_ui_static
    LIBRARY DESTINATION lib/npl/native
    RUNTIME DESTINATION lib/npl/native
    ARCHIVE DESTINATION lib/npl/native
  )
  install(FILES "${_npl_wgpu_runtime}" DESTINATION lib/npl/native)
else()
  install(TARGETS npl_ui_static
    ARCHIVE DESTINATION lib/npl/native
  )
endif()
if(EXISTS "${_npl_wgpu_static}")
  install(FILES "${_npl_wgpu_static}" DESTINATION lib/npl/native)
endif()
