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
[ -n "${OXWALD_PLAYER_RELEASE_ED25519:-}" ] &&
  ARGS+=(--dart-define="OXWALD_PLAYER_RELEASE_ED25519=$OXWALD_PLAYER_RELEASE_ED25519")
[ -n "${APK_CERT_SHA256:-}" ] &&
  ARGS+=(--dart-define="OXWALD_PLAYER_APK_CERT_SHA256=$APK_CERT_SHA256")
flutter build apk "${ARGS[@]}"
flutter build apk "${ARGS[@]}" --split-per-abi
APKSIGNER="$(ls -d "${ANDROID_HOME}"/build-tools/* | sort -V | tail -1)/apksigner"
mkdir -p "$ROOT/dist"
for apk in build/app/outputs/flutter-apk/app-*release.apk; do
  certs="$("$APKSIGNER" verify --print-certs "$apk")"
  if [ -n "${APK_CERT_SHA256:-}" ]; then
    actual="$(sed -nE 's/^Signer #[0-9]+ certificate SHA-256 digest: ([[:xdigit:]]+)$/\1/p' <<< "$certs")"
    [[ "$actual" == "$APK_CERT_SHA256" ]] || { echo "Unexpected Android signer: $apk" >&2; exit 1; }
  else
    [[ "$certs" == *CN=OxwaldPlayer* ]] || { echo "Unexpected Android signer: $apk" >&2; exit 1; }
  fi
  "$ROOT/tool/check_apk_jni.sh" "$apk"
  cp "$apk" "$ROOT/dist/"
done
ls -la "$ROOT/dist"
