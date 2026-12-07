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
BUILD_TOOLS="$(ls -d "${ANDROID_HOME}"/build-tools/* | sort -V | tail -1)"
APKSIGNER="$BUILD_TOOLS/apksigner"
AAPT="$BUILD_TOOLS/aapt"
apk_dir=build/app/outputs/flutter-apk
shopt -s nullglob
apks=("$apk_dir/app-release.apk" "$apk_dir"/app-*-release.apk)
if [ "${#apks[@]}" -lt 2 ]; then
  echo "Expected universal and split Android APKs in $apk_dir" >&2
  exit 1
fi

apk_identity() {
  "$AAPT" dump badging "$1" | sed -nE "s/^package: name='([^']+)' versionCode='([^']+)' versionName='([^']+)'.*$/\1\t\2\t\3/p"
}

universal_identity="$(apk_identity "${apks[0]}")"
expected_prefix="com.oxwald.player"$'\t'"$BUILD_NUMBER"$'\t'
if [[ "$universal_identity" != "$expected_prefix"* ]] ||
    [[ -n "${BUILD_NAME:-}" && "$universal_identity" != "$expected_prefix$BUILD_NAME" ]]; then
  echo "Unexpected package or version in ${apks[0]}: $universal_identity" >&2
  exit 1
fi

for apk in "${apks[@]}"; do
  identity="$(apk_identity "$apk")"
  if [[ "$identity" != "$universal_identity" ]]; then
    echo "Package or version mismatch in $apk: $identity (expected $universal_identity)" >&2
    exit 1
  fi
  certs="$("$APKSIGNER" verify --print-certs "$apk")"
  if [ -n "${APK_CERT_SHA256:-}" ]; then
    actual="$(sed -nE 's/^Signer #[0-9]+ certificate SHA-256 digest: ([[:xdigit:]]+)$/\1/p' <<< "$certs")"
    [[ "$actual" == "$APK_CERT_SHA256" ]] || { echo "Unexpected Android signer: $apk" >&2; exit 1; }
  else
    [[ "$certs" == *CN=OxwaldPlayer* ]] || { echo "Unexpected Android signer: $apk" >&2; exit 1; }
  fi
  "$ROOT/tool/check_apk_jni.sh" "$apk"
done
mkdir -p "$ROOT/dist"
cp "${apks[@]}" "$ROOT/dist/"
ls -la "$ROOT/dist"
