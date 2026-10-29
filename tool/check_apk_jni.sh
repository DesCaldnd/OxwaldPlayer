#!/usr/bin/env bash
# Fails if a native library in the APK references a Java class (via JNI FindClass) that R8 stripped or renamed.
# Usage: tool/check_apk_jni.sh path/to/app.apk
set -euo pipefail
APK="$1"
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
unzip -q "$APK" 'classes*.dex' 'lib/*' -d "$TMP"
status=0
for so in "$TMP"/lib/*/*.so; do
  for cls in $(strings "$so" | grep -E '^(ai|com|androidx|io|is|org|dev)/[A-Za-z0-9_/$]+$' | sort -u); do
    if ! grep -a -q -F "L$cls;" "$TMP"/classes*.dex; then
      echo "MISSING $(basename "$so"): $cls" >&2; status=1
    fi
  done
done
[ $status = 0 ] && echo "JNI class check OK: $(basename "$APK")"
exit $status
