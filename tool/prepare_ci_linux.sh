#!/usr/bin/env bash
set -euo pipefail

# An ARC runner has no privilege to modify the base image. APT verifies the
# Ubuntu indexes and downloads only; unpack runtime dependencies in job storage.
. /etc/os-release
case "$ID:$VERSION_CODENAME:$(dpkg --print-architecture)" in
  ubuntu:noble:amd64|ubuntu:jammy:amd64) ;;
  *) printf 'Unsupported CI Linux image: %s %s\n' "$ID" "$VERSION_CODENAME" >&2; exit 1 ;;
esac

runtime=$(mktemp -d "${RUNNER_TEMP:?}/oxwaldplayer-linux.XXXXXXXX")
mkdir -p "$runtime"/{lists,archives}/partial "$runtime/root"
components=main
if [ "${1:-flutter}" = release ]; then
  components='main universe'
fi
for suite in "$VERSION_CODENAME" "$VERSION_CODENAME-updates" "$VERSION_CODENAME-security"; do
  printf 'deb [signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] https://archive.ubuntu.com/ubuntu %s %s\n' "$suite" "$components"
done > "$runtime/sources.list"
cat > "$runtime/apt.conf" <<'APT'
#clear APT::Update::Post-Invoke;
#clear APT::Update::Post-Invoke-Success;
#clear DPkg::Post-Invoke;
APT
options=(
  -c "$runtime/apt.conf"
  -o Debug::NoLocking=true
  -o "Dir::State::lists=$runtime/lists"
  -o "Dir::Cache::archives=$runtime/archives"
  -o "Dir::Cache::pkgcache=$runtime/pkgcache.bin"
  -o "Dir::Cache::srcpkgcache=$runtime/srcpkgcache.bin"
  -o "Dir::Etc::sourcelist=$runtime/sources.list"
  -o Dir::Etc::sourceparts=-
)
packages=(libfontconfig1 libglu1-mesa unzip xz-utils)
case "${1:-flutter}" in
  flutter) ;;
  release) packages+=(make gcc nasm pkg-config patch) ;;
  *) printf 'Expected toolchain mode flutter or release.\n' >&2; exit 1 ;;
esac
apt-get "${options[@]}" update -qq
apt-get "${options[@]}" install --download-only --yes --no-install-recommends "${packages[@]}"
shopt -s nullglob
for archive in "$runtime/archives/"*.deb; do
  dpkg-deb --extract "$archive" "$runtime/root"
done
printf '%s/root/usr/bin\n' "$runtime" >> "${GITHUB_PATH:?}"
printf 'LD_LIBRARY_PATH=%s/root/usr/lib/x86_64-linux-gnu:%s/root/lib/x86_64-linux-gnu%s\n' \
  "$runtime" "$runtime" "${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}" >> "${GITHUB_ENV:?}"
