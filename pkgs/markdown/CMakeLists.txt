cmake_minimum_required(VERSION 3.20)
project(mynpl_markdown LANGUAGES C)

# Opt-in external package. Nothing in the root UI build links cmark.
set(NPL_PREFIX "" CACHE PATH "Installed NPL SDK prefix")
set(NPL_NATIVE_OUTPUT_DIR "${CMAKE_CURRENT_SOURCE_DIR}/lib/npl/native"
    CACHE PATH "Directory for the NPL native library")
find_path(NPL_INCLUDE_DIR NAMES npl/npl.h
  HINTS "${NPL_PREFIX}/include" REQUIRED)
find_library(NPL_RUNTIME_SHARED NAMES npl_runtime
  HINTS "${NPL_PREFIX}/lib/npl" REQUIRED)
find_package(PkgConfig REQUIRED)
pkg_check_modules(CMARK REQUIRED IMPORTED_TARGET libcmark-gfm)
find_library(CMARK_EXTENSIONS NAMES cmark-gfm-extensions
  HINTS ${CMARK_LIBRARY_DIRS} REQUIRED)
find_package(Threads REQUIRED)

add_library(mynpl_markdown SHARED native/markdown.c)
target_compile_features(mynpl_markdown PRIVATE c_std_99)
target_include_directories(mynpl_markdown PRIVATE "${NPL_INCLUDE_DIR}/npl")
target_link_libraries(mynpl_markdown PRIVATE
  "${NPL_RUNTIME_SHARED}" PkgConfig::CMARK "${CMARK_EXTENSIONS}" Threads::Threads)
if(MSVC)
  target_compile_options(mynpl_markdown PRIVATE /W4)
else()
  target_compile_options(mynpl_markdown PRIVATE -Wall -Wextra -Wpedantic)
endif()
set_target_properties(mynpl_markdown PROPERTIES
  LIBRARY_OUTPUT_DIRECTORY "${NPL_NATIVE_OUTPUT_DIR}"
  RUNTIME_OUTPUT_DIRECTORY "${NPL_NATIVE_OUTPUT_DIR}"
  WINDOWS_EXPORT_ALL_SYMBOLS ON)
