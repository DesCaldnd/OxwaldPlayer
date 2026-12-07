#!/usr/bin/env bash
# Build the release configuration without a debug or production signing key.
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
cd "$root/app"
if [[ -e android/key.properties || -L android/key.properties ]]; then
  echo 'Unsigned Android build requires a checkout without android/key.properties' >&2
  exit 1
fi

export ORG_GRADLE_PROJECT_oxwaldUnsignedRelease=true
flutter build apk --release --no-pub

apk=build/app/outputs/flutter-apk/app-release.apk
tools="${ANDROID_HOME:-${ANDROID_SDK_ROOT:?Android SDK is required}}/build-tools/36.0.0"
if finding=$("$tools/apksigner" verify --print-certs "$apk" 2>&1); then
  echo "Expected an unsigned Android APK: $apk" >&2
  exit 1
fi
if [[ "$finding" != $'DOES NOT VERIFY\nERROR: Missing META-INF/MANIFEST.MF' ]]; then
  printf '%s\n' "$finding" >&2
  exit 1
fi

"$tools/zipalign" -c -P 16 4 "$apk"
"$root/tool/check_apk_jni.sh" "$apk"
echo "Verified unsigned Android APK: $apk"
