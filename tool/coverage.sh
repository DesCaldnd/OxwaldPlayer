#!/usr/bin/env bash
# Runs tests with coverage for one package (or all) and prints line coverage.
# Usage: tool/coverage.sh [packages/<name>|app]
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
[ -f /opt/sdk/env.sh ] && . /opt/sdk/env.sh
targets=("$@")
[ ${#targets[@]} -eq 0 ] && targets=(packages/* app)
dart pub global activate coverage >/dev/null 2>&1 || true
for t in "${targets[@]}"; do
  cd "$ROOT/$t"
  [ -d test ] || continue
  rm -rf coverage
  if grep -q 'sdk: flutter' pubspec.yaml; then
    flutter test --coverage >/dev/null
  else
    dart test --coverage=coverage >/dev/null
    dart pub global run coverage:format_coverage --lcov -i coverage -o coverage/lcov.info --report-on=lib >/dev/null
  fi
  # Exclude generated code.
  awk -F: '/^SF:/{skip=($2 ~ /\.g\.dart$|\/generated\//)} !skip && /^LF:/{f+=$2} !skip && /^LH:/{h+=$2} END{if(f>0) printf "%-22s %5d/%-5d %5.1f%%\n", "'"$t"'", h, f, 100*h/f; else print "'"$t"' no lines"}' coverage/lcov.info
done
