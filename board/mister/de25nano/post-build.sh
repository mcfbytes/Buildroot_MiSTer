#!/bin/sh
# Runs after the DE10's post-build.sh: every generic-uio node in the DE25 DTS must have
# a /dev/mister rule, in the shared 65-mister-uio.rules or in this board's overlay's
# 65-mister-uio-de25.rules (docs/dts-mister-fpga-interface.md §7).
set -eu
board_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
rules_dir="$1/etc/udev/rules.d"

# The DE10's CPU1 isolation and CPU0 writeback mask assume its two A9s; on the DE25 CPU1 is an A55.
# Not shipped until the big.LITTLE layout is decided (DP-6, docs/cpu-isolation.md).
rm -f "$1/etc/init.d/S02writeback-cpumask" "$1/etc/init.d/S03cpu-isolation" "$1/usr/sbin/mister-cpu-isolation"
dts="$board_dir/socfpga_agilex5_de25nano.dts"

missing=""
names=$(sed -n 's/.*linux,uio-name = "\([a-z0-9_]*\)";.*/\1/p' "$dts")
# A missing file reads as empty, so every name it should have carried is reported.
rules=$(cat "$rules_dir/65-mister-uio.rules" "$rules_dir/65-mister-uio-de25.rules" 2>/dev/null || true)
for n in $names; do
	printf '%s\n' "$rules" | grep -q "ATTR{name}==\"$n\"," || missing="$missing $n"
done
if [ -n "$missing" ]; then
	echo "post-build.sh(de25nano): FATAL: no /dev/mister rule for:$missing" >&2
	exit 1
fi
echo "post-build.sh(de25nano): all $(echo "$names" | wc -l) DTS UIO nodes have a /dev/mister rule"
