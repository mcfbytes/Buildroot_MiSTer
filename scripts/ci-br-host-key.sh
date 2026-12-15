#!/usr/bin/env bash
# Print BUILDROOT_VERSION and BR_HOST_KEY (the DE10 host-toolchain cache key) as KEY=VALUE
# lines for $GITHUB_ENV; log to stderr. Used by buildroot-build and azcopy-release.yml.
set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/.."
workspace=${GITHUB_WORKSPACE:-$PWD}

# Same whitespace-tolerant read as renovate.json's matchString.
ver=$(sed -n -e 's/[[:space:]]*$//' -e 's/^BUILDROOT_VERSION[[:space:]]*?=[[:space:]]*//p' Makefile | head -1)
[ -n "$ver" ] || { echo "::error::could not read BUILDROOT_VERSION from Makefile" >&2; exit 1; }
ws_fp=$(printf '%s' "$workspace" | sha256sum | cut -c1-8)

# Toolchain fingerprint: the defconfig minus package and kernel lines
# (neither changes the compiler), plus any toolchain-source patches.
sed -e 's/^[[:space:]]*#.*$//' -e 's/[[:space:]]\+#.*$//' -e 's/[[:space:]]*$//' \
  configs/mister_de10nano_defconfig \
  | grep -vE '^($|BR2_PACKAGE_|BR2_LINUX_KERNEL)' \
  | sort > .br-toolchain-fingerprint
for d in gcc binutils glibc; do
  if [ -d "board/mister/de10nano/patches/$d" ]; then
    find "board/mister/de10nano/patches/$d" -type f -exec sha256sum {} + | sort >> .br-toolchain-fingerprint
  fi
done
echo "gen=1" >> .br-toolchain-fingerprint
# If the arch line is not in the fingerprint the filter above is broken
# and this key could restore the wrong compiler. Refuse rather than guess.
grep -q '^BR2_arm=y' .br-toolchain-fingerprint || { echo "::error::toolchain fingerprint lost BR2_arm=y -- the filter in this script is stale" >&2; exit 1; }
{ echo "Toolchain fingerprint ($(grep -c . .br-toolchain-fingerprint) lines):"; cat .br-toolchain-fingerprint; } >&2
tc_hash=$(sha256sum .br-toolchain-fingerprint | cut -d' ' -f1)
echo "Buildroot $ver, workspace $ws_fp, toolchain ${tc_hash:0:12}" >&2
echo "BUILDROOT_VERSION=$ver"
echo "BR_HOST_KEY=br-host-${ws_fp}-${ver}-${tc_hash}"
