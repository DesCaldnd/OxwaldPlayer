#!/usr/bin/env bash
set -euo pipefail

# Fetch the pinned SDK and precache the targets used by this job rather than
# downloading the full stable archive with every prewarmed platform cache.
targets=(--linux --universal)
case "${1:-flutter}" in
  flutter) ;;
  release) targets+=(--android) ;;
  *) printf 'Expected toolchain mode flutter or release.\n' >&2; exit 1 ;;
esac
version=3.50.1
revision=ae9b586f34a8443573f82ef57c3bf914a908cbf7
sdk=$(mktemp -d "${RUNNER_TEMP:?}/oxwaldplayer-flutter.XXXXXXXX")/sdk
git -c advice.detachedHead=false clone --depth 1 --branch "$version" \
  https://github.com/flutter/flutter.git "$sdk"
[[ "$(git -C "$sdk" rev-parse HEAD)" == "$revision" ]]
export FLUTTER_SUPPRESS_ANALYTICS=true
"$sdk/bin/flutter" precache "${targets[@]}"
printf '%s/bin\n' "$sdk" >> "${GITHUB_PATH:?}"
printf 'FLUTTER_ROOT=%s\nFLUTTER_SUPPRESS_ANALYTICS=true\n' "$sdk" >> "${GITHUB_ENV:?}"
