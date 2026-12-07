#!/usr/bin/env bash
# Attach the corresponding source of the Maven JAudiotagger used by the official Android build.
set -euo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
output=$1
gradle_cache="${GRADLE_USER_HOME:-$HOME/.gradle}/caches/modules-2/files-2.1"
coordinates='net.jthink/jaudiotagger/3.0.1'
base='https://repo.maven.apache.org/maven2/net/jthink/jaudiotagger/3.0.1'
binary="$(find "$gradle_cache/$coordinates" -name 'jaudiotagger-3.0.1.jar' -type f -print -quit)"

verify() {
  printf '%s  %s\n' "$1" "$2" | sha256sum --check --status
}

verify '68aa0fe601b05df683a843acf6f8d4793ab476f47da1ac3dab57e0b1886b0aee' "$binary"

mkdir -p "$(dirname "$output")"
output="$(cd "$(dirname "$output")" && pwd)/$(basename "$output")"
work="$(mktemp -d "$(dirname "$output")/jaudiotagger-sources.XXXXXXXX")"
trap 'rm -rf -- "$work"' EXIT
mkdir "$work/contents"

fetch() {
  local url=$1 checksum=$2 name=$3
  curl --fail --silent --show-error --location --retry 3 "$url" -o "$work/contents/$name"
  verify "$checksum" "$work/contents/$name"
}

fetch "$base/jaudiotagger-3.0.1-sources.jar" \
  'd9c79a145944e6bc37579403843c9da84cd81459e42c9877351802ee284f5858' jaudiotagger-3.0.1-sources.jar
fetch "$base/jaudiotagger-3.0.1.pom" \
  'f2978526656d884f7b91b518c567bcad330eb3541fd9372ebaeb771bed2e5188' pom.xml
fetch 'https://www.gnu.org/licenses/old-licenses/lgpl-2.1.txt' \
  '20e50fe7aae3e56378ebf0417d9de904f55a0e61e4df315333e632a4d3555d95' COPYING.LGPL-2.1.txt
cp "$root/docs/JAUDIOTAGGER-REBUILD.md" "$work/contents/README.md"

tar --format=gnu --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$work/contents" -cf - . |
  gzip -n > "$work/archive.tar.gz"
mv "$work/archive.tar.gz" "$output"
