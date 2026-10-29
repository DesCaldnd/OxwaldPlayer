#!/usr/bin/env bash
# Local release build (no GitHub Actions): split-per-abi + universal APK, signed, verified.
# Needs app/android/key.properties (not in git) pointing to the release keystore.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f /opt/sdk/env.sh ] && . /opt/sdk/env.sh
cd "$ROOT/app"
[ -f android/key.properties ] || { echo "android/key.properties missing — APK would be debug-signed" >&2; exit 1; }
BUILD_NUMBER="${BUILD_NUMBER:-$(git -C "$ROOT" rev-list --count HEAD)}"
ARGS=(--release --build-number="$BUILD_NUMBER")
[ -n "${BUILD_NAME:-}" ] && ARGS+=(--build-name="$BUILD_NAME")
flutter build apk "${ARGS[@]}"
flutter build apk "${ARGS[@]}" --split-per-abi
APKSIGNER="$(ls -d "${ANDROID_HOME}"/build-tools/* | sort -V | tail -1)/apksigner"
mkdir -p "$ROOT/dist"
for apk in build/app/outputs/flutter-apk/app-*release.apk; do
  "$APKSIGNER" verify --print-certs "$apk" | grep -q "CN=OxwaldPlayer" || { echo "bad signature: $apk" >&2; exit 1; }
  "$ROOT/tool/check_apk_jni.sh" "$apk"
  cp "$apk" "$ROOT/dist/"
done
ls -la "$ROOT/dist"
