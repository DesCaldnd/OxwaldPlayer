#!/usr/bin/env bash
# Install the pinned GitHub CLI into this ephemeral ARC job.
set -euo pipefail
cli=gh_2.106.1_linux_amd64
tools="$(mktemp -d "${RUNNER_TEMP:?}/oxwaldplayer-gh.XXXXXX")"
curl --fail --silent --show-error --location --retry 3 --connect-timeout 15 --max-time 120 \
  "https://github.com/cli/cli/releases/download/v2.106.1/$cli.tar.gz" -o "$tools/$cli.tar.gz"
printf '%s  %s\n' '1bbab1a7006c882dcfb729ea48dd592958b0a681b38da26692018f941955266d' \
  "$tools/$cli.tar.gz" | sha256sum --check --status
tar -xzf "$tools/$cli.tar.gz" -C "$tools" --strip-components=2 "$cli/bin/gh"
rm -- "$tools/$cli.tar.gz"
printf '%s\n' "$tools" >> "${GITHUB_PATH:?}"
