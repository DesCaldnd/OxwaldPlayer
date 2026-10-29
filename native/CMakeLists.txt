# liboxw_native: C++17, no external dependencies. Host build (Linux, with tests via ctest) and
# Android (NDK toolchain, ABIs arm64-v8a / armeabi-v7a / x86_64). See tool/build_native.sh.
cmake_minimum_required(VERSION 3.18)
project(oxw_native LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_CXX_STANDARD_REQUIRED ON)
set(CMAKE_CXX_EXTENSIONS OFF)
set(CMAKE_POSITION_INDEPENDENT_CODE ON)
if(NOT CMAKE_BUILD_TYPE)
  set(CMAKE_BUILD_TYPE Release)
endif()

option(OXW_BUILD_TESTS "Build native unit tests (host only)" ON)

set(OXW_SOURCES
  src/fft.cpp
  src/mel.cpp
  src/resample.cpp
  src/fragments.cpp
  src/fm.cpp
)

# Object library so the shared library and the test runner share one compilation.
add_library(oxw_native_obj OBJECT ${OXW_SOURCES})
target_include_directories(oxw_native_obj PUBLIC include PRIVATE src)
# No exceptions/RTTI: nothing may unwind through the C ABI anyway (an allocation failure aborts).
# No -ffast-math: results must match the reference across ABIs.
target_compile_options(oxw_native_obj PRIVATE -Wall -Wextra -Wpedantic -Wshadow -fvisibility=hidden
  -fvisibility-inlines-hidden -fno-exceptions -fno-rtti -ffunction-sections -fdata-sections)

# The FM must reproduce the pure-Dart reference (DartFm) and give identical models on every ABI: no FMA
# contraction (arm64 compilers contract a*b+c by default).
set_source_files_properties(src/fm.cpp PROPERTIES COMPILE_OPTIONS "-ffp-contract=off")

add_library(oxw_native SHARED $<TARGET_OBJECTS:oxw_native_obj>)
target_include_directories(oxw_native PUBLIC include)
if(ANDROID)
  # 16 KB page alignment (required for Android 15+ devices with 16 KB pages); static libc++.
  # Only the oxw_* C ABI is exported (--exclude-libs hides the statically linked libc++).
  target_link_options(oxw_native PRIVATE -Wl,-z,max-page-size=16384 -Wl,--gc-sections -Wl,--exclude-libs,ALL
    -static-libstdc++)
  target_link_libraries(oxw_native PRIVATE m)
else()
  target_link_libraries(oxw_native PRIVATE m)
endif()

if(OXW_BUILD_TESTS AND NOT ANDROID)
  enable_testing()
  add_executable(oxw_native_tests tests/test_main.cpp tests/test_mel.cpp tests/test_resample.cpp
    tests/test_fragments.cpp tests/test_fm.cpp $<TARGET_OBJECTS:oxw_native_obj>)
  target_include_directories(oxw_native_tests PRIVATE include src tests)
  target_compile_options(oxw_native_tests PRIVATE -Wall -Wextra)
  target_link_libraries(oxw_native_tests PRIVATE m)
  add_test(NAME oxw_native_tests COMMAND oxw_native_tests)
  add_executable(oxw_native_bench tests/bench_mel.cpp $<TARGET_OBJECTS:oxw_native_obj>)
  target_include_directories(oxw_native_bench PRIVATE include)
  target_link_libraries(oxw_native_bench PRIVATE m)
  add_executable(oxw_fm_bench tests/bench_fm.cpp $<TARGET_OBJECTS:oxw_native_obj>)
  target_include_directories(oxw_fm_bench PRIVATE include)
  target_link_libraries(oxw_fm_bench PRIVATE m)
endif()
