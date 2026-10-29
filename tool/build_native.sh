#!/usr/bin/env bash
# Builds liboxw_native (native/, C++17, CMake) for the host (+ runs the native unit tests via ctest)
# and/or for Android via the NDK, copying the Android .so files to
#   app/android/app/src/main/jniLibs/<abi>/liboxw_native.so
# which the Android Gradle plugin packages into the APK automatically (no Gradle changes needed;
# dart:ffi then loads it with DynamicLibrary.open('liboxw_native.so')).
#
#   tool/build_native.sh                 # host + all Android ABIs
#   tool/build_native.sh --host          # host only: native/build-host/liboxw_native.so + ctest
#   tool/build_native.sh --android [abi...]   # default ABIs: arm64-v8a armeabi-v7a x86_64
#
# Env: ANDROID_NDK (default: $ANDROID_HOME/ndk/<newest>, or /opt/sdk/android/ndk/28.2.13676358),
#      ANDROID_PLATFORM (default android-26 = app minSdk), BUILD_TYPE (default Release),
#      CMAKE (default: cmake from PATH, else $ANDROID_HOME/cmake/<ver>/bin/cmake).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/native"
JNI="$ROOT/app/android/app/src/main/jniLibs"
BUILD_TYPE="${BUILD_TYPE:-Release}"
PLATFORM="${ANDROID_PLATFORM:-android-26}"
DEFAULT_ABIS=(arm64-v8a armeabi-v7a x86_64)
[ -f /opt/sdk/env.sh ] && . /opt/sdk/env.sh >/dev/null 2>&1 || true
ANDROID_HOME="${ANDROID_HOME:-/opt/sdk/android}"

CMAKE="${CMAKE:-$(command -v cmake || ls -d "$ANDROID_HOME"/cmake/*/bin/cmake 2>/dev/null | sort -V | tail -1)}"
[ -x "$CMAKE" ] || { echo "cmake not found" >&2; exit 1; }
GEN=()
command -v ninja >/dev/null 2>&1 && GEN=(-G Ninja)
JOBS="$(nproc 2>/dev/null || echo 4)"

build_host() {
  echo "== host ($BUILD_TYPE)"
  "$CMAKE" -S "$SRC" -B "$SRC/build-host" "${GEN[@]}" -DCMAKE_BUILD_TYPE="$BUILD_TYPE" >/dev/null
  "$CMAKE" --build "$SRC/build-host" -j "$JOBS"
  (cd "$SRC/build-host" && ctest --output-on-failure)
  echo "   -> $SRC/build-host/liboxw_native.so"
}

build_android() {
  local ndk="${ANDROID_NDK:-}"
  if [ -z "$ndk" ]; then
    ndk="$(ls -d "$ANDROID_HOME"/ndk/* 2>/dev/null | sort -V | tail -1 || true)"
    [ -n "$ndk" ] || ndk=/opt/sdk/android/ndk/28.2.13676358
  fi
  [ -f "$ndk/build/cmake/android.toolchain.cmake" ] || { echo "NDK not found at $ndk" >&2; exit 1; }
  local strip
  strip="$(ls "$ndk"/toolchains/llvm/prebuilt/*/bin/llvm-strip | head -1)"
  for abi in "$@"; do
    echo "== android $abi ($PLATFORM, NDK $(basename "$ndk"))"
    local out="$SRC/build-android-$abi"
    "$CMAKE" -S "$SRC" -B "$out" "${GEN[@]}" -DCMAKE_BUILD_TYPE="$BUILD_TYPE" \
      -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
      -DANDROID_ABI="$abi" -DANDROID_PLATFORM="$PLATFORM" -DANDROID_STL=c++_static \
      -DOXW_BUILD_TESTS=OFF >/dev/null
    "$CMAKE" --build "$out" -j "$JOBS"
    mkdir -p "$JNI/$abi"
    "$strip" --strip-unneeded -o "$JNI/$abi/liboxw_native.so" "$out/liboxw_native.so"
    echo "   -> $JNI/$abi/liboxw_native.so ($(stat -c %s "$JNI/$abi/liboxw_native.so") bytes)"
  done
}

case "${1:-all}" in
  --host) build_host ;;
  --android)
    shift
    if [ $# -gt 0 ]; then build_android "$@"; else build_android "${DEFAULT_ABIS[@]}"; fi
    ;;
  all) build_host; build_android "${DEFAULT_ABIS[@]}" ;;
  *) sed -n '2,16p' "$0"; exit 2 ;;
esac
