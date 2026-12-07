#!/usr/bin/env bash
# Build the media-kit Android audio binaries from pinned source and save their source bundle.
set -euo pipefail

script="$(cd "$(dirname "$0")" && pwd)/build_libmpv.sh"
ndk="$(realpath "$1")"
cmake="$(realpath "$2")"
output="$(realpath -ms -- "$3")"
marker=.oxwald-media-kit-output

output_manifest() {
  (
    cd "$1"
    printf 'OxwaldPlayer media-kit native output v1\n'
    LC_ALL=C find . -mindepth 1 ! -path "./$marker" -printf '%y %P\n' | LC_ALL=C sort
    LC_ALL=C find . -type f ! -path "./$marker" -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum
  )
}

check_output() {
  if [ "$output" = / ] || [ "$output" != "$(realpath -m -- "$output")" ] || [ -L "$output" ]; then
    echo "Refusing an unsafe or symlinked output path: $output" >&2
    exit 1
  fi
  [ -e "$output" ] || return 0
  if [ -d "$output" ]; then
    # Gradle precreates the three declared output directories before invoking Exec.
    local unexpected
    unexpected=$(find "$output" -mindepth 1 -maxdepth 1 \
      ! \( -type d \( -name jniLibs -o -name assets -o -name sources \) \) -print -quit)
    if [ -z "$unexpected" ] && [ -z "$(find "$output" -mindepth 2 -print -quit)" ]; then
      return 0
    fi
    if [ -f "$output/$marker" ] && [ ! -L "$output/$marker" ] &&
      cmp -s "$output/$marker" <(output_manifest "$output"); then
      return 0
    fi
  fi
  echo "Refusing to overwrite an unrelated or modified output: $output" >&2
  exit 1
}
check_output
shift 3
abis=("$@")
if [ "${#abis[@]}" -eq 0 ]; then
  abis=(armeabi-v7a arm64-v8a x86_64)
fi

recipe_revision=87744be8b337c50ed54961249b7a97c5e8cc37c9
ffmpeg_revision=ea3d24bbe3c58b171e55fe2151fc7ffaca3ab3d2
mpv_revision=140ec21c89d671d392877a7f3b91d67e7d7b9239
mbedtls_revision=71c569d44bf3a8bd53d874c81ee8ac644dd6e9e3
framework_revision=94599c0e3b5036e086446a51a3f79640f70f22f6
libxml2_revision=f507d167f1755b7eaea09fb1a44d29aab828b6d1
libxml2_digest=5d2cc3d78bec3dbe212a9d7fa629ada25a7da928af432c93060ff5c17ee28a9c
helper_revision=42054e5d479f39ccbb0ae604862e2bcaf59b74c2
gas_revision=a120373ba30de06675d8c47617b315beef16c88e
waf_digest=93909bca823a675f9f40af7c65b24887c3a3c0efdf411ff1978ba827194bdeb0
api=21
export cores=${OXWALD_MPV_JOBS:-4}

if ! [ -x "$cmake" ] || ! [ -f "$ndk/build/cmake/android.toolchain.cmake" ]; then
  echo 'Missing Android NDK or CMake executable' >&2
  exit 1
fi
export PATH="$(dirname "$cmake"):$PATH"
for command in git make gcc pkg-config python3 nasm ninja patch; do
  command -v "$command" >/dev/null || { echo "Missing libmpv build tool: $command" >&2; exit 1; }
done
bin_paths=("$ndk"/toolchains/llvm/prebuilt/*/bin)
if [ "${#bin_paths[@]}" -ne 1 ] || ! [ -x "${bin_paths[0]}/llvm-strip" ]; then
  echo 'Could not locate the NDK LLVM toolchain' >&2
  exit 1
fi
bin=${bin_paths[0]}

mkdir -p "$(dirname "$output")"
work="$(mktemp -d "$(dirname "$output")/media-kit-build.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
source="$work/media-kit-libmpv-sources"
mkdir -p "$source" "$work/staging/jniLibs" "$work/staging/assets/licenses/media-kit-android" "$work/staging/sources"

export_source() {
  local repo=$1 revision=$2 dest=$3 checkout_dir
  checkout_dir=$(mktemp -d "$work/git.XXXXXXXX")
  git init -q "$checkout_dir"
  git -C "$checkout_dir" fetch --quiet --depth=1 "https://github.com/$repo.git" "$revision"
  if [ "$(git -C "$checkout_dir" rev-parse FETCH_HEAD)" != "$revision" ]; then
    echo "Unexpected source revision for $repo" >&2
    exit 1
  fi
  mkdir -p "$dest"
  git -C "$checkout_dir" archive "$revision" | tar -xf - -C "$dest"
  rm -rf -- "$checkout_dir"
}

verify_waf() {
  printf '%s  %s\n' "$waf_digest" "$source/tools/waf" | sha256sum --check --status
}

if [ -n "${OXWALD_MPV_SOURCE_DIR:-}" ]; then
  cp -a "$OXWALD_MPV_SOURCE_DIR"/. "$source/"
  verify_waf
else
  export_source media-kit/libmpv-android-audio-build "$recipe_revision" "$source/recipe"
  export_source FFmpeg/FFmpeg "$ffmpeg_revision" "$source/deps/ffmpeg"
  export_source mpv-player/mpv "$mpv_revision" "$source/deps/mpv"
  export_source Mbed-TLS/mbedtls "$mbedtls_revision" "$source/deps/mbedtls"
  export_source Mbed-TLS/mbedtls-framework "$framework_revision" "$source/deps/mbedtls/framework"
  # GNOME's release archive supplies the configure script generated for this tag.
  curl --fail --silent --show-error --location --retry 3 \
    https://download.gnome.org/sources/libxml2/2.10/libxml2-2.10.3.tar.xz -o "$work/libxml2.tar.xz"
  printf '%s  %s\n' "$libxml2_digest" "$work/libxml2.tar.xz" | sha256sum --check --status
  mkdir -p "$source/deps/libxml2"
  tar -xJf "$work/libxml2.tar.xz" -C "$source/deps/libxml2" --strip-components=1
  export_source media-kit/media-kit-android-helper "$helper_revision" "$source/helper"
  export_source FFmpeg/gas-preprocessor "$gas_revision" "$source/tools/gas-preprocessor"
  curl --fail --silent --show-error --location --retry 3 https://waf.io/waf-2.0.24 -o "$source/tools/waf"
  verify_waf
fi

cp "$script" "$source/build_libmpv.sh"
cp "$(dirname "$script")/LIBMPV.md" "$source/LIBMPV.md"
cat > "$source/PROVENANCE.txt" <<INFO
Android media-kit audio recipe: $recipe_revision
FFmpeg n6.0: $ffmpeg_revision
mpv v0.35.1: $mpv_revision
Mbed TLS v3.6.1: $mbedtls_revision
Mbed TLS framework: $framework_revision
libxml2 v2.10.3: $libxml2_revision; GNOME release archive SHA-256: $libxml2_digest
MediaKit Android helper: $helper_revision
gas-preprocessor: $gas_revision
Waf 2.0.24 SHA-256: $waf_digest
$(grep '^Pkg.Revision' "$ndk/source.properties")
$("$cmake" --version | head -n 1)
API level: $api
ABIs: ${abis[*]}
FFmpeg is LGPL 3 or later in this build: GPL and nonfree are disabled, version3 is enabled.
FFmpeg is statically linked into libmpv.so, which is loaded as a separate library.
INFO
tar -C "$work" --exclude-vcs -cf - media-kit-libmpv-sources |
  gzip -n > "$work/staging/sources/media-kit-libmpv-sources.tar.gz"

licenses="$work/staging/assets/licenses/media-kit-android"
cp "$source/deps/ffmpeg/COPYING.LGPLv3" "$licenses/FFmpeg-LGPL-3.txt"
cp "$source/deps/mpv/Copyright" "$licenses/mpv-Copyright.txt"
cp "$source/deps/mpv/LICENSE.LGPL" "$licenses/mpv-LGPL.txt"
cp "$source/deps/libxml2/Copyright" "$licenses/libxml2-Copyright.txt"
cp "$source/deps/mbedtls/LICENSE" "$licenses/Mbed-TLS-LICENSE.txt"
cp "$source/helper/LICENSE" "$licenses/MediaKit-Android-Helper-LICENSE.txt"
cp "$source/PROVENANCE.txt" "$source/LIBMPV.md" "$licenses/"

# Use the upstream flags and patches. Only the toolchain symlink and the unnecessary sudo differ.
build="$work/buildscripts"
cp -a "$source/recipe/buildscripts" "$build"
cp -a "$source/deps" "$build/"
mkdir -p "$build/sdk/android-sdk-linux/ndk" "$build/sdk/bin"
requested_ndk=$(sed -n 's/^v_ndk=//p' "$build/include/depinfo.sh")
ln -s "$ndk" "$build/sdk/android-sdk-linux/ndk/$requested_ndk"
cp "$source/tools/gas-preprocessor/gas-preprocessor.pl" "$build/sdk/bin/"
cp "$source/tools/waf" "$build/deps/mpv/waf"
ln -s "$(command -v python3)" "$build/sdk/bin/python"
chmod +x "$build/sdk/bin/gas-preprocessor.pl" "$build/deps/mpv/waf"
sed -i '/^[[:space:]]*sudo chmod +x \$BUILDSCRIPT[[:space:]]*$/d' "$build/build.sh"
for dependency in ffmpeg mpv; do
  for patch_file in "$build/patches/$dependency/"*.patch; do
    patch --batch --forward -p1 -d "$build/deps/$dependency" < "$patch_file"
  done
done
# The upstream helper is a standalone JNI library. Build it directly from its CMake project.
for abi in "${abis[@]}"; do
  case "$abi" in
    armeabi-v7a) arch=armv7l ;;
    arm64-v8a) arch=arm64 ;;
    x86_64) arch=x86_64 ;;
    x86) arch=x86 ;;
    *) echo "Unsupported Android ABI: $abi" >&2; exit 1 ;;
  esac
  bash -e "$build/build.sh" --arch "$arch"
  destination="$work/staging/jniLibs/$abi"
  mkdir -p "$destination"
  cp "$build/prefix/$abi/lib/libmpv.so" "$destination/"
  "$bin/llvm-strip" --strip-all "$destination/libmpv.so"
  "$cmake" -S "$source/helper/app/src/main/cpp" -B "$work/helper-$abi" -G Ninja \
    -DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" \
    -DANDROID_ABI="$abi" -DANDROID_PLATFORM="android-$api" \
    -DANDROID_STL=c++_static -DCMAKE_BUILD_TYPE=Release
  "$cmake" --build "$work/helper-$abi" --parallel "$cores"
  cp "$work/helper-$abi/libmediakitandroidhelper.so" "$destination/"
  "$bin/llvm-strip" --strip-unneeded "$destination/libmediakitandroidhelper.so"
done

output_manifest "$work/staging" > "$work/staging/$marker"
check_output
if [ -d "$output" ]; then
  mv -T -- "$output" "$work/previous"
fi
if ! mv -T -- "$work/staging" "$output"; then
  if [ -d "$work/previous" ] && ! mv -T -- "$work/previous" "$output"; then
    trap - EXIT
    echo "Previous output retained at $work/previous" >&2
  fi
  exit 1
fi
