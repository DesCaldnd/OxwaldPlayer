#!/usr/bin/env bash
# Fails if a native library in the APK references a Java class (via JNI FindClass) that R8 stripped or renamed.
# Usage: tool/check_apk_jni.sh path/to/app.apk
set -euo pipefail
APK="$1"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
unzip -q "$APK" 'classes*.dex' 'lib/*' 'assets/licenses/media3-ffmpeg/*' 'assets/licenses/media-kit-android/*' -d "$TMP"
status=0
for abi_dir in "$TMP"/lib/*; do
  [ -f "$abi_dir/libflutter.so" ] || continue
  for lib in libffmpegJNI.so libavcodec.so libavutil.so libswresample.so libmpv.so libmediakitandroidhelper.so; do
    if [ ! -f "$abi_dir/$lib" ]; then
      echo "MISSING $(basename "$abi_dir")/$lib" >&2
      status=1
    fi
  done
done
notices=(
  media3-ffmpeg/{FFmpeg-LGPL-2.1.txt,Media3-LICENSE.txt,SOURCES.txt}
  media-kit-android/{FFmpeg-LGPL-3.txt,mpv-LGPL.txt,Mbed-TLS-LICENSE.txt,libxml2-Copyright.txt}
  media-kit-android/{MediaKit-Android-Helper-LICENSE.txt,PROVENANCE.txt,LIBMPV.md}
)
for notice in "${notices[@]}"; do
  if [ ! -s "$TMP/assets/licenses/$notice" ]; then
    echo "MISSING native library notice: $notice" >&2
    status=1
  fi
done
for so in "$TMP"/lib/*/*.so; do
  for cls in $(strings "$so" | grep -E '^(ai|com|androidx|io|is|org|dev)/[A-Za-z0-9_/$]+$' | sort -u); do
    if ! grep -a -q -F "L$cls;" "$TMP"/classes*.dex; then
      echo "MISSING $(basename "$so"): $cls" >&2; status=1
    fi
  done
done
[ $status = 0 ] && echo "JNI class check OK: $(basename "$APK")"
exit $status
