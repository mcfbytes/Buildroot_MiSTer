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
# USB full-speed mode is the DE10 kernel's dwc2.fs_ddma patch; the DE25 kernel has no such option.
rm -f "$1/etc/init.d/S09usb-full-speed" "$1/usr/sbin/mister-usb-full-speed"
# Main starts at sysinit, before rcS: give it the core loader, /run/fpga and its sysctls first.
inittab="$1/etc/inittab"
main_line='::sysinit:/media/fat/MiSTer &'
if ! grep -qxF "$main_line" "$inittab"; then
	echo "post-build.sh(de25nano): FATAL: $inittab has no '$main_line' line" >&2
	exit 1
fi
if ! grep -qxF '::sysinit:/sbin/modprobe de25-fpga-load' "$inittab"; then
	awk -v m="$main_line" '$0 == m {
		print "::sysinit:/sbin/modprobe de25-fpga-load"
		print "::sysinit:/etc/init.d/S12fpga-stage start"
		print "::sysinit:/sbin/sysctl -q -p /etc/sysctl.d/10-compaction.conf"
	} { print }' "$inittab" > "$inittab.new" && mv "$inittab.new" "$inittab"
fi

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
