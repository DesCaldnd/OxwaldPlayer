#!/usr/bin/env bash
# Provision the same pinned Android packages for owner CI and release jobs.
set -euo pipefail

sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:?Android SDK is required}}
packages=('platforms;android-35' 'platforms;android-36' 'ndk;28.2.13676358' 'cmake;3.22.1')
for delay in 0 3 12; do
  if (( delay )); then
    printf 'Retrying the pinned Android SDK packages in %s seconds\n' "$delay" >&2
    sleep "$delay"
  fi
  if timeout --kill-after=5 600 sdkmanager --install "${packages[@]}" &&
      [[ -s "$sdk/platforms/android-35/android.jar" && -s "$sdk/platforms/android-36/android.jar" &&
         -s "$sdk/ndk/28.2.13676358/source.properties" && -x "$sdk/cmake/3.22.1/bin/cmake" ]]; then
    exit 0
  fi
done
echo 'Could not install all pinned Android SDK packages after three attempts' >&2
exit 1
