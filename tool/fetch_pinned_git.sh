#!/usr/bin/env bash
# Fetch a pinned public source, retrying transient network failures before a native build.
set -euo pipefail

checkout=$1
url=$2
revision=$3
if [[ ! "$url" =~ ^https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+\.git$ || ! "$revision" =~ ^[a-f0-9]{40}$ ]]; then
  echo 'Native source fetch requires a pinned public GitHub commit' >&2
  exit 1
fi

for delay in 0 3 12; do
  if (( delay )); then
    printf 'Retrying %s at the same pinned revision in %s seconds\n' "$url" "$delay" >&2
    sleep "$delay"
  fi
  if timeout --kill-after=5 240 git -C "$checkout" fetch --quiet --depth=1 "$url" "$revision"; then
    if [[ "$(git -C "$checkout" rev-parse --verify FETCH_HEAD)" != "$revision" ]]; then
      printf 'Unexpected source revision for %s\n' "$url" >&2
      exit 1
    fi
    exit 0
  fi
done
printf 'Could not fetch pinned native source %s after three attempts\n' "$url" >&2
exit 1
