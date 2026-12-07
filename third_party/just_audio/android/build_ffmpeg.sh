#!/usr/bin/env bash
# Build the Apache-licensed Media3 wrapper against replaceable LGPL FFmpeg shared libraries.
set -euo pipefail

script_dir="$(cd "$(dirname "$0")" && pwd)"
ndk=$1
output=$2
shift 2
abis=("$@")
if [ ${#abis[@]} -eq 0 ]; then
  abis=(armeabi-v7a arm64-v8a x86_64)
fi

media_revision=df887a942222914836081f868067960eb0149547
ffmpeg_revision=b98349b2055a93b2a22381bc1a4c09c229f2b3cb
api=21
jobs=${OXWALD_FFMPEG_JOBS:-4}

toolchain=("$ndk"/toolchains/llvm/prebuilt/*/bin)
if [ ${#toolchain[@]} -ne 1 ] || [ ! -x "${toolchain[0]}/clang" ]; then
  echo "Android NDK LLVM toolchain not found: $ndk" >&2
  exit 1
fi
bin=${toolchain[0]}

mkdir -p "$(dirname "$output")"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
output_marker=.oxwald-media3-ffmpeg
marker_value=oxwald-media3-ffmpeg-v1

can_replace_output() (
  case "$(basename "$output")" in .|..) return 1;; esac
  [ ! -L "$output" ] || return 1
  [ -e "$output" ] || return 0
  [ -d "$output" ] || return 1
  local marker="$output/$output_marker"
  if [ -f "$marker" ] && [ ! -L "$marker" ]; then
    [ "$(cat "$marker")" = "$marker_value" ]
    return
  fi
  # Gradle may have already created the declared output directories.
  shopt -s dotglob nullglob
  for entry in "$output/"*; do
    case "$(basename "$entry")" in
      java|jniLibs|assets|sources)
        [ -d "$entry" ] && [ ! -L "$entry" ] &&
          [ -z "$(find "$entry" -mindepth 1 -print -quit)" ] || return 1
        ;;
      *) return 1;;
    esac
  done
  return 0
)

require_replaceable_output() {
  if ! can_replace_output; then
    printf 'Refusing to replace non-generated FFmpeg output: %s\n' "$output" >&2
    exit 1
  fi
}

require_replaceable_output
work=$(mktemp -d "$(dirname "$output")/ffmpeg-build.XXXXXXXX")
trap 'rm -rf -- "$work"' EXIT

checkout() {
  local url=$1 revision=$2 destination=$3
  local -a paths=("${@:4}")
  git init -q "$destination"
  "$script_dir/../../../tool/fetch_pinned_git.sh" "$destination" "$url" "$revision"
  if [ ${#paths[@]} -ne 0 ]; then
    git -C "$destination" sparse-checkout set "${paths[@]}"
  fi
  git -C "$destination" checkout --quiet --detach "$revision"
}
# The release archive carries the exact trees in these sibling directories.
archive_root="$(dirname "$script_dir")"
if [ -x "$archive_root/ffmpeg/configure" ] && [ -f "$archive_root/androidx-media3/jni/ffmpeg_jni.cc" ]; then
  ffmpeg="$archive_root/ffmpeg"
  wrapper="$archive_root/androidx-media3"
  media_license="$wrapper/LICENSE"
  from_archive=true
else
  checkout https://github.com/androidx/media.git "$media_revision" "$work/media" libraries/decoder_ffmpeg
  checkout https://github.com/FFmpeg/FFmpeg.git "$ffmpeg_revision" "$work/ffmpeg"
  ffmpeg="$work/ffmpeg"
  wrapper="$work/media/libraries/decoder_ffmpeg/src/main"
  media_license="$work/media/LICENSE"
  from_archive=false
fi
bundle="$work/bundle"
mkdir -p "$bundle/java" "$bundle/jniLibs" "$bundle/assets/licenses/media3-ffmpeg" "$bundle/sources"
cp -R "$wrapper/java/androidx" "$bundle/java/"
rm -f -- "$bundle/java/androidx/media3/decoder/ffmpeg/ExperimentalFfmpegVideoRenderer.java"
cp "$media_license" "$bundle/assets/licenses/media3-ffmpeg/Media3-LICENSE.txt"
cp "$ffmpeg/COPYING.LGPLv2.1" "$bundle/assets/licenses/media3-ffmpeg/FFmpeg-LGPL-2.1.txt"
cat > "$bundle/assets/licenses/media3-ffmpeg/SOURCES.txt" <<SOURCES
Media3 FFmpeg audio renderer: https://github.com/androidx/media/tree/$media_revision/libraries/decoder_ffmpeg
FFmpeg corresponding source: https://github.com/FFmpeg/FFmpeg/archive/$ffmpeg_revision.tar.gz
FFmpeg is dynamically linked and its libraries can be replaced when rebuilding/repackaging the APK.
Published APK/AAB releases accompany ffmpeg-media3-sources.tar.gz, which includes the build and configure commands.
Extract the archive and run from its root:
  bash build/build_ffmpeg.sh /path/to/ndk/28.2.13676358 /path/to/output [abi...]
The script uses the extracted sources without a network connection. Find the rebuilt Android libraries under output/jniLibs.
SOURCES

if [ "$from_archive" = false ]; then
  source_archive_args=(
    --prefix=build/ --add-file="$script_dir/build_ffmpeg.sh" --add-file="$bundle/assets/licenses/media3-ffmpeg/SOURCES.txt"
    --prefix=androidx-media3/ --add-file="$media_license"
    --prefix=androidx-media3/jni/ --add-file="$wrapper/jni/ffmpeg_jni.cc"
    --prefix=androidx-media3/java/androidx/media3/decoder/ffmpeg/
  )
  for java_file in "$bundle/java/androidx/media3/decoder/ffmpeg/"*.java; do
    source_archive_args+=("--add-file=$java_file")
  done
  git -C "$ffmpeg" archive --format=tar "${source_archive_args[@]}" --prefix=ffmpeg/ "$ffmpeg_revision" |
    gzip -n > "$bundle/sources/ffmpeg-media3-sources.tar.gz"
fi

decoders=(flac alac pcm_mulaw pcm_alaw mp3 aac ac3 eac3 dca mlp truehd)
decoder_options=()
for decoder in "${decoders[@]}"; do decoder_options+=("--enable-decoder=$decoder"); done

for abi in "${abis[@]}"; do
  case "$abi" in
    armeabi-v7a) arch=arm; cpu=armv7-a; target=armv7a-linux-androideabi; asm=();;
    arm64-v8a) arch=aarch64; cpu=armv8-a; target=aarch64-linux-android; asm=();;
    x86_64) arch=x86_64; cpu=x86-64; target=x86_64-linux-android; asm=(--disable-x86asm);;
    x86) arch=x86; cpu=i686; target=i686-linux-android; asm=(--disable-x86asm);;
    *) echo "Unsupported Android ABI: $abi" >&2; exit 1;;
  esac
  prefix="$work/install/$abi"
  dest="$bundle/jniLibs/$abi"
  mkdir -p "$work/compile/$abi" "$dest"
  (
    cd "$work/compile/$abi"
    "$ffmpeg/configure" \
      --prefix="$prefix" --target-os=android --enable-cross-compile --arch="$arch" --cpu="$cpu" \
      --cc="$bin/$target$api-clang" --cxx="$bin/$target$api-clang++" --host-cc=false \
      --nm="$bin/llvm-nm" --ar="$bin/llvm-ar" --ranlib="$bin/llvm-ranlib" --strip="$bin/llvm-strip" \
      --extra-ldflags=-Wl,-z,max-page-size=16384 \
      --enable-shared --disable-static --disable-gpl --disable-version3 --disable-nonfree --disable-autodetect \
      --disable-doc --disable-programs --disable-network --disable-everything \
      --disable-avdevice --disable-avformat --disable-avfilter --disable-swscale --disable-postproc \
      --disable-v4l2-m2m --disable-vulkan --enable-swresample "${asm[@]}" "${decoder_options[@]}"
    make -s -j"$jobs"
    make -s install-libs install-headers
  )
  cp "$prefix/lib/"{libavcodec,libavutil,libswresample}.so "$dest/"
  "$bin/$target$api-clang++" -std=c++11 -O2 -shared -static-libstdc++ \
    -I"$prefix/include" -L"$dest" -Wl,-z,max-page-size=16384 -Wl,-Bsymbolic -Wl,-soname,libffmpegJNI.so \
    "$wrapper/jni/ffmpeg_jni.cc" -lswresample -lavcodec -lavutil -llog -o "$dest/libffmpegJNI.so"
  "$bin/llvm-strip" --strip-unneeded "$dest/libffmpegJNI.so"
done

printf '%s\n' "$marker_value" > "$bundle/$output_marker"
require_replaceable_output
rm -rf -- "$output"
mv "$bundle" "$output"
