#!/bin/sh
#
# post-image.sh — assemble the DE25-Nano SD-card image (D2.4).
#
# Buildroot calls this after every image build (BR2_ROOTFS_POST_IMAGE_SCRIPT,
# system/Config.in: "executed from the main Buildroot source directory as the
# current directory", first argument = BINARIES_DIR). It does three things and
# no more:
#
#   1. Generates $BINARIES_DIR/extlinux/extlinux.conf from the template below.
#      Every name and every kernel argument on this card has exactly ONE
#      author, and it is this script: the genimage config lists file names, the
#      checker asserts them, and neither invents them.
#   2. Runs genimage via Buildroot's own support/scripts/genimage.sh against
#      board/mister/de25nano/genimage-sdcard.cfg, producing
#      $BINARIES_DIR/sdcard-de25.img and sdcard-de25-ext4.img.
#   3. Hands the result to scripts/check-sdcard-de25.sh, which is the one and
#      only place the layout assertions live. A checker failure is a nonzero
#      exit, which Buildroot treats as a failed build (its Makefile runs
#      post-image scripts as ordinary recipe lines, with no `|| true`).
#
# It does NOT re-derive the boot chain. That is docs/de25-boot-chain.md §2/§8.3
# and the genimage config's header; the short version is that the factory SPL
# in QSPI — which nothing we ship ever writes (ADR 0029 D4) — reads a file
# called `u-boot.itb` from a FAT filesystem on partition 1, and that is our
# whole interface to the board's boot firmware.
#
# THE MISSING u-boot.itb CASE. Until D2.2 lands BR2_TARGET_UBOOT there is no
# FIT in BINARIES_DIR, and a card without one is a card that cannot boot. The
# default is therefore to FAIL. Set DE25_ALLOW_NO_UBOOT=1 to downgrade that to
# "skip the card, build succeeds" — for kernel/rootfs iteration and for the
# dry-run harness only. It is an opt-in with a loud message, never a default,
# because a silently u-boot.itb-less image is exactly the artifact somebody
# writes to a card and then debugs at a dead serial console for an hour.
#
# Usage: post-image.sh BINARIES_DIR [buildroot-config-name...]
#   (Buildroot always passes BINARIES_DIR first; any BR2_ROOTFS_POST_SCRIPT_ARGS
#   follow it and are ignored here.)
#
# Environment (all supplied by Buildroot's EXTRA_ENV, package/Makefile.in:362):
#   BUILD_DIR   genimage's scratch dir lives at $BUILD_DIR/genimage.tmp. If
#               unset, derived from BINARIES_DIR — see the assertion below for
#               why an EMPTY value must never reach genimage.sh.
#   BR2_CONFIG  read by genimage.sh only, for its optional bmaptool step.

set -eu

prog="post-image.sh(de25nano)"
board_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
# board/mister/de25nano -> repo root is three levels up.
repo_root=$(CDPATH='' cd -- "$board_dir/../../.." && pwd)

genimage_cfg="$board_dir/genimage-sdcard.cfg"
checker="$repo_root/scripts/check-sdcard-de25.sh"

# ---------------------------------------------------------------------------
# The names. Changing one here means changing it in genimage-sdcard.cfg too —
# which is why check_cfg_mentions() below refuses to run if they drift apart.
# ---------------------------------------------------------------------------
FIT_NAME=u-boot.itb                          # SPL_FS_LOAD_PAYLOAD_NAME, boot-chain §8.3
KERNEL_NAME=Image                            # BR2_LINUX_KERNEL_IMAGE=y (uncompressed)
DTB_NAME=socfpga_agilex5_de25nano.dtb        # BR2_LINUX_KERNEL_CUSTOM_DTS_PATH basename
ROOTFS_NAME=rootfs.ext4                      # BR2_TARGET_ROOTFS_EXT2 + _EXT2_4
SDCARD_NAME="sdcard-de25.img"                # the `image` section in the cfg
SDCARD_EXT4_NAME="sdcard-de25-ext4.img"      # the ext4 card, same cfg
EXT4_BOOT_DIR=ext4-boot                      # its extlinux.conf, staged under a different name
PAYLOAD_DIR=mister-payload                   # on the shipped p2; the installer's source (docs/de25-sdcard.md §3)
ARCHIVE_NAME=install.tar.xz                  # in PAYLOAD_DIR: every file the install puts on the card
STAGE_DIR=de25-install                       # the tree the archive is made from; removed afterwards
SETUP_DIR=de25-setup                         # staging for the shipped p2: README.txt and the payload
SETUP_VFAT=setup-de25.vfat                   # p2's FAT image, built here and sized to the payload
FLAG_NAME=mister-install-flag.bin            # package/mister-initramfs; written to MBR entry 3

# Kernel command line, and the two halves of it that can silently produce a
# board that looks dead:
#
#   root=/dev/mmcblk0p2 loop=linux/linux.img ro — the DE10's two-stage boot
#     (ADR 0029 D11): stage-1 /init mounts the exFAT p2, loop-mounts linux.img
#     off it and moves p2 to /media/fat. See docs/de25-sdcard.md.
#
#   console=ttyS0,115200 — the DE25-Nano's header UART is HPS **uart1**
#     (serial@10c02100), aliased serial0 with stdout-path "serial0:115200n8" in
#     board/mister/de25nano/socfpga_agilex5_de25nano.dts. It is the only
#     enabled 8250 port, so it is ttyS0 under any 8250 numbering rule. uart0 is
#     the SoC Development Kit's console and is a different board.
#     `earlycon` (no argument) picks the port up from stdout-path.
ROOT_DEV=/dev/mmcblk0p2
CONSOLE_ARG=ttyS0,115200
# mem=479M keeps Linux below the MiSTer windows at 0x9df00000 (the lowest is ddr-low,
# under the scaler scratch at 0x9e000000); the of_id binds the generic-uio nodes
# (docs/dts-mister-fpga-interface.md §7).
MEM_ARG=479M
UIO_ARG=uio_pdrv_genirq.of_id=generic-uio
# fbcon's cursor sits on fb0, which Main's picture shares: hide it.
CURSOR_ARG=vt.global_cursor_default=0
# ${de25_boot} is left for U-Boot to expand: de25-boot/core.scr sets it (docs/de25-uboot.md §15).
# shellcheck disable=SC2016
BOOT_CORE_ARG='${de25_boot}'
BOOTARGS="root=$ROOT_DEV loop=linux/linux.img ro rootwait console=$CONSOLE_ARG earlycon mem=$MEM_ARG $UIO_ARG $CURSOR_ARG $BOOT_CORE_ARG"
# The ext4 card: p2 is the root itself, read-write, so it can be edited and grown.
BOOTARGS_EXT4="root=$ROOT_DEV rw rootwait console=$CONSOLE_ARG earlycon mem=$MEM_ARG $UIO_ARG $CURSOR_ARG"

die() {
	echo "$prog: FATAL: $*" >&2
	exit 1
}

note() { printf '%s: %s\n' "$prog" "$*"; }

[ $# -ge 1 ] || die "usage: $prog BINARIES_DIR"
binaries_dir=$1
[ -d "$binaries_dir" ] || die "BINARIES_DIR '$binaries_dir' is not a directory"
binaries_dir=$(CDPATH='' cd -- "$binaries_dir" && pwd)

[ -f "$genimage_cfg" ] || die "genimage config not found: $genimage_cfg"
[ -x "$checker" ] || die "checker not found or not executable: $checker"

# --- the cfg and this script must agree on every file name -------------------
# Cheap, and it catches the one class of drift that would otherwise surface as
# a genimage "file not found" three steps later, or worse as a card missing a
# file nobody notices until it does not boot.
check_cfg_mentions() {
	grep -q -- "$1" "$genimage_cfg" ||
		die "genimage-sdcard.cfg does not mention '$1' — this script and that config have drifted apart; fix both in the same commit"
}
for _n in "$FIT_NAME" "$KERNEL_NAME" "$DTB_NAME" "$PAYLOAD_DIR" "$SETUP_VFAT" "$FLAG_NAME" "$SDCARD_NAME" \
          "$SDCARD_EXT4_NAME" "$EXT4_BOOT_DIR"; do
	check_cfg_mentions "$_n"
done

# --- locate Buildroot's genimage wrapper -------------------------------------
# THE BUILDROOT WAY, and it is worth saying why rather than calling genimage
# directly: support/scripts/genimage.sh already handles the two things that are
# easy to get wrong by hand — it passes an EMPTY --rootpath (genimage copies
# the whole rootpath into its tmpdir, so handing it TARGET_DIR would waste
# minutes and gigabytes for an image type that never reads it), and it wipes
# GENIMAGE_TMP first, which genimage insists be empty.
#
# Normal case: cwd is the Buildroot source directory, so ./support/... resolves.
# The other two entries exist so this script is runnable stand-alone (the
# dry-run harness, and anyone re-assembling a card from an existing
# output-de25/ without a full rebuild).
genimage_sh=${DE25_GENIMAGE_SH:-}
if [ -z "$genimage_sh" ]; then
	for _c in "$PWD/support/scripts/genimage.sh" \
	          "$repo_root/work/buildroot/support/scripts/genimage.sh"; do
		if [ -x "$_c" ]; then
			genimage_sh=$_c
			break
		fi
	done
fi
[ -n "$genimage_sh" ] && [ -x "$genimage_sh" ] ||
	die "Buildroot's support/scripts/genimage.sh not found (cwd=$PWD); set \$DE25_GENIMAGE_SH"

# --- BUILD_DIR must be non-empty before genimage.sh sees it ------------------
# genimage.sh does `GENIMAGE_TMP="${BUILD_DIR}/genimage.tmp"` and then
# `rm -rf "${GENIMAGE_TMP}"` with no guard of its own. An empty BUILD_DIR turns
# that into an rm -rf on an absolute path at the filesystem root. Buildroot
# always exports it (package/Makefile.in:362); this derives Buildroot's own
# layout ($(BASE_DIR)/build beside $(BASE_DIR)/images) when it is absent, and
# refuses to continue if the result is still empty.
if [ -z "${BUILD_DIR:-}" ]; then
	BUILD_DIR=$(CDPATH='' cd -- "$binaries_dir/.." && pwd)/build
	note "BUILD_DIR was unset; using $BUILD_DIR"
fi
[ -n "$BUILD_DIR" ] || die "BUILD_DIR is empty — refusing to hand that to genimage.sh"
mkdir -p "$BUILD_DIR"
export BUILD_DIR
export BINARIES_DIR="$binaries_dir"

# =============================================================================
# 1. Inputs
# =============================================================================
# Every missing input is reported, not just the first: someone whose build is
# missing both the kernel and the rootfs should learn that in one run.
missing=""
for _f in "$KERNEL_NAME" "$DTB_NAME" "$ROOTFS_NAME" "$FLAG_NAME"; do
	[ -f "$binaries_dir/$_f" ] || missing="$missing $_f"
done
if [ -n "$missing" ]; then
	echo "$prog: FATAL: missing from $binaries_dir:$missing" >&2
	echo "$prog:   $KERNEL_NAME     <- BR2_LINUX_KERNEL_IMAGE=y" >&2
	echo "$prog:   $DTB_NAME        <- BR2_LINUX_KERNEL_CUSTOM_DTS_PATH" >&2
	echo "$prog:   $ROOTFS_NAME     <- BR2_TARGET_ROOTFS_EXT2 + BR2_TARGET_ROOTFS_EXT2_4" >&2
	echo "$prog:   $FLAG_NAME <- BR2_LINUX_KERNEL_EXT_MISTER_INITRAMFS (package/mister-initramfs)" >&2
	exit 1
fi

if [ ! -f "$binaries_dir/$FIT_NAME" ]; then
	if [ "${DE25_ALLOW_NO_UBOOT:-0}" = 1 ]; then
		note "WARNING: no $FIT_NAME in $binaries_dir, and DE25_ALLOW_NO_UBOOT=1 —"
		note "WARNING: SKIPPING $SDCARD_NAME. The kernel and rootfs are built; there"
		note "WARNING: is NO SD-card image, and nothing produced by this build can boot"
		note "WARNING: a DE25-Nano. Unset DE25_ALLOW_NO_UBOOT to make this a hard error."
		# A card from an EARLIER run must not survive this one: the de25 recipe
		# reports whatever sdcard-de25.img it finds, and a stale image would make
		# the skip above a lie. Remove the card and its p1 filesystem image.
		rm -f "$binaries_dir/$SDCARD_NAME" "$binaries_dir/$SDCARD_EXT4_NAME" \
			"$binaries_dir/boot-de25.vfat" "$binaries_dir/boot-de25-ext4.vfat" "$binaries_dir/setup-de25.vfat"
		exit 0
	fi
	die "no $FIT_NAME in $binaries_dir.
       The factory SPL loads that FIT by name from p1 and nothing else will do
       (docs/de25-boot-chain.md §2 step 4, §8.3), so a card without it cannot
       boot. It comes from BR2_TARGET_UBOOT + BR2_TARGET_ARM_TRUSTED_FIRMWARE
       in configs/mister_de25nano_defconfig (docs/buildroot-config.md §6.9),
       so a missing FIT means that stanza did not build.
       To build the kernel and rootfs anyway and skip the card, re-run with
       DE25_ALLOW_NO_UBOOT=1."
fi

note "inputs in $binaries_dir:"
for _f in "$FIT_NAME" "$KERNEL_NAME" "$DTB_NAME" "$ROOTFS_NAME"; do
	printf '  %-32s %s bytes\n' "$_f" "$(wc -c <"$binaries_dir/$_f" | tr -d ' ')"
done

# =============================================================================
# 2. Stage the FAT payload's one generated file: extlinux/extlinux.conf
# =============================================================================
# genimage's vfat handler copies the `extlinux` DIRECTORY out of --inputpath
# (= BINARIES_DIR) recursively, so this is where it has to land. Written to a
# temp file and renamed, so an interrupted run never leaves a half-written
# boot configuration for the next one to package.
# write_extlinux PATH BOOTARGS: one template for both cards.
write_extlinux() {
	_conf=$1 _args=$2
	mkdir -p "$(dirname -- "$_conf")"
	tmp_conf="$_conf.tmp.$$"
	trap 'rm -f "$tmp_conf"' EXIT
	cat > "$tmp_conf" <<EOF
# extlinux.conf — MiSTer DE25-Nano developer OS.
#
# GENERATED by board/mister/de25nano/post-image.sh. Every value here is a
# variable in that script; editing this file on the card is a debugging move,
# not a fix, and the next image build overwrites it.
#
# Read by U-Boot PROPER (its extlinux bootmeth / distro sysboot path), never by
# the factory SPL — the SPL's only interest in this partition is $FIT_NAME
# (docs/de25-boot-chain.md §2 step 4). Paths below are absolute within this
# same FAT partition.
#
# Nothing here may reference the board's QSPI flash, by any spelling: no
# flash-probe command, no flash-volume or raw-flash device name. A QSPI write
# is brick-class on this board, with JTAG-and-a-PC recovery and no RSU safety
# net (docs/de25-boot-chain.md §6, §7 rows 1/5/10/11/12).
# scripts/check-sdcard-de25.sh greps this file for the three spellings and
# fails the build on any hit — which is also why this notice does not spell
# them out.

# Tenths of a second. One entry, so this only ever costs a second of boot.
timeout 10
default de25

label de25
	menu label MiSTer DE25-Nano developer OS
	kernel /$KERNEL_NAME
	fdt /$DTB_NAME
	append $_args
EOF
	mv "$tmp_conf" "$_conf"
	trap - EXIT
	note "wrote $_conf"
	sed 's/^/  | /' "$_conf"
}
write_extlinux "$binaries_dir/extlinux/extlinux.conf" "$BOOTARGS"
write_extlinux "$binaries_dir/$EXT4_BOOT_DIR/extlinux.conf" "$BOOTARGS_EXT4"

# U-Boot's own exFAT boot appends ${de25_boot} to CONFIG_BOOTARGS: it must be BOOTARGS minus that.
if [ -f "$binaries_dir/$FIT_NAME" ]; then
	_have=$(grep -a -o 'bootargs=[^[:cntrl:]]*' "$binaries_dir/$FIT_NAME" | head -n 1)
	[ "$_have" = "bootargs=${BOOTARGS% "$BOOT_CORE_ARG"}" ] ||
		die "$FIT_NAME's compiled-in '${_have:-no bootargs}' is not BOOTARGS minus \${de25_boot} (board/mister/de25nano/uboot.fragment and this script disagree)"
fi

# =============================================================================
# 2b. Stage the shipped p2: the installer's payload and a README
# =============================================================================
# One archive of everything the installer puts on the card (docs/de25-sdcard.md §5).
# crc32 is the check BusyBox's xzcat knows; big blocks let like cores share the 8 MiB dictionary.
XZ_ARGS="-6 --check=crc32 -T4 --block-size=64MiB"
payload="$binaries_dir/$SETUP_DIR/$PAYLOAD_DIR"
stage="$binaries_dir/$STAGE_DIR"
rm -rf "${binaries_dir:?}/${PAYLOAD_DIR:?}" "${binaries_dir:?}/${SETUP_DIR:?}" "${stage:?}"
mkdir -p "$payload" "$stage/linux" "$stage/config" "$stage/wallpapers"
# Hard links (cp -l): the tree exists only for tar to read. The installer drops ".part" once linux.img is whole.
cp -lL "$binaries_dir/$ROOTFS_NAME" "$stage/linux/linux.img.part"
# Main, the Menu core and its manifest (Main reads <core>.json) land in /media/fat's root.
for f in de25-main/MiSTer de25-menu/menu.rbf de25-menu/menu.json; do
	[ -f "$binaries_dir/$f" ] || continue
	cp -lL "$binaries_dir/$f" "$stage/${f#*/}"
	note "staged ${f#*/}"
done
# Game cores, already in their /media/fat folders (package/de25-*-core).
if [ -d "$binaries_dir/de25-cores" ]; then
	cp -Rl "$binaries_dir/de25-cores/." "$stage/"
	note "staged: $(cd "$binaries_dir/de25-cores" && find . -type f | sed 's|^\./||' | tr '\n' ' ')"
fi
# Filters, audio filters, gamma curves, shadow masks and presets, as the updater would fetch them.
if [ -d "$binaries_dir/mister-video-presets" ]; then
	cp -Rl "$binaries_dir/mister-video-presets/." "$stage/"
	note "staged $(find "$binaries_dir/mister-video-presets" -type f | wc -l) filter, mask, gamma and preset files"
fi
# Menu backgrounds: Main picks one of /media/fat/wallpapers at random when there is no menu.png.
cp -p "$BR2_EXTERNAL_MISTER_PATH"/board/mister/de25nano/wallpapers/*.png "$stage/wallpapers/"
note "staged wallpapers: $(cd "$stage/wallpapers" && find . -type f | sed 's|^\./||' | tr '\n' ' ')"
# The default background is MiSTer Kun; delete /media/fat/menu.png to rotate through wallpapers/ instead.
cp -p "$BR2_EXTERNAL_MISTER_PATH"/board/mister/de25nano/wallpapers/de25-kun.png "$stage/menu.png"
# Main keeps the Menu background mode in status bits [3:1]; byte 0 = 0x02 is mode 1, the picture (F1 cycles it).
{ printf '\002'; head -c 15 /dev/zero; } > "$stage/config/MENU.CFG"
[ -z "$(find "$stage" ! -type f ! -type d)" ] || die "$STAGE_DIR holds something that is no file and no folder"

# The order: folders and small files, the cores one after another, linux.img last.
list="$BUILD_DIR/$STAGE_DIR.list"
find "$stage" -mindepth 1 -printf '%P\0' | LC_ALL=C sort -z > "$list.all"
{
	LC_ALL=C grep -zv -e '^_.*\.rbf$' -e '^linux/linux\.img\.part$' "$list.all"
	LC_ALL=C grep -z '^_.*\.rbf$' "$list.all" || true
	printf 'linux/linux.img.part\0'
} > "$list"
# The flag file carries tar's result out of the pipe: sh has no pipefail.
rm -f "$list.bad"
# shellcheck disable=SC2086  # XZ_ARGS is a list
{
	tar -C "$stage" --format=gnu --owner=0 --group=0 --numeric-owner --mode=u=rwX,go=rX \
		--mtime="@${SOURCE_DATE_EPOCH:-315532800}" --hard-dereference --no-recursion \
		--null --verbatim-files-from -T "$list" -cf - || : > "$list.bad"
} | "$HOST_DIR/bin/xz" $XZ_ARGS -c > "$payload/$ARCHIVE_NAME"
[ ! -e "$list.bad" ] || die "tar failed on $STAGE_DIR"
note "built $PAYLOAD_DIR/$ARCHIVE_NAME ($(wc -c <"$payload/$ARCHIVE_NAME" | tr -d ' ') bytes, $(find "$stage" -type f | wc -l) files)"
# What the files take on a card of up to 32 GiB (32 KiB clusters; a folder takes one).
inst_kib=$(find "$stage" -mindepth 1 -printf '%y %s\n' | awk '{ n += $1 == "d" ? 1 : int($2 / 32768) + 1 } END { print n * 32 }')
# U-Boot reads this copy for its picture on the install boot (de25-boot-core.cmd).
[ ! -f "$stage/menu.rbf" ] || cp -p "$binaries_dir/de25-menu/menu.rbf" "$payload/menu.rbf"
rm -rf "${stage:?}" "$list" "$list.all"
cat > "$binaries_dir/$SETUP_DIR/README.txt" <<'EOF'
MiSTer for the DE25-Nano -- this card is not installed yet.

READ THIS FIRST. The first boot updates the board's flash chip, once,
to the start-up image MiSTer cores need. The screen stays dark; the
board's HPS LED shows what is happening:
  blinking         working -- DO NOT UNPLUG
  steady on        done, but the board could not restart by itself --
                   unplug, wait five seconds, plug in again
  slow blink       stopped, nothing changed -- unplug and plug in again
  fast blink       failed after erasing -- the board needs a JTAG
                   restore (docs/user/de25-recovery.md in the source)
The old flash is saved on this card's first partition first. To skip
the update, delete de25-qspi/write-on-boot.rpd from that partition
before the first boot.

After that, the next boot takes a few minutes: it copies this
partition's files to the end of the card, grows the partition to fill
the card, formats it exFAT (label MiSTer_Data), installs from the copy
and reboots. The copy's space is free again afterwards. If power is
lost on the way, the next power-on starts the install again.

Optional: files placed here before that first boot are kept --
wpa_supplicant.conf (Wi-Fi), samba.sh, and Scripts/ or config/.
Everything else on this partition is erased by the install.
EOF

# p2's FAT image, sized like the DE10's payload FAT (scripts/mk-sdcard.sh): content + 30% + 32 MiB.
setup_vfat="$binaries_dir/$SETUP_VFAT"
setup_kib=$(du -sk --apparent-size "$binaries_dir/$SETUP_DIR" | awk '{print $1}')
setup_kib=$(( (setup_kib * 13 / 10 + 32768 + 1023) / 1024 * 1024 ))
# The installer needs the volume twice, the installed files and 256 MiB spare: keep a "4 GB" card (3.7e9 bytes) enough.
[ $((65536 + inst_kib + 262144 + setup_kib + 2048)) -le 3613281 ] ||
	die "the install needs $(( (65536 + inst_kib + 262144 + setup_kib + 2048) / 1024 )) MiB, more than a 4 GB card has"
rm -f "$setup_vfat"
mkfs.vfat -F 32 -i 4d695354 -n MISTERSETUP -C "$setup_vfat" "$setup_kib" >/dev/null ||
	die "mkfs.vfat failed building $SETUP_VFAT"
( cd "$binaries_dir/$SETUP_DIR" && MTOOLS_SKIP_CHECK=1 mcopy -s -m -i "$setup_vfat" README.txt "$PAYLOAD_DIR" :: ) ||
	die "mcopy of the payload into $SETUP_VFAT failed"
note "built $SETUP_VFAT ($setup_kib KiB) with README.txt and $PAYLOAD_DIR/"

# =============================================================================
# 2c. Stage the one-time QSPI update (de25-qspi/ on p1; docs/de25-uboot.md §14)
# =============================================================================
# flash.scr always ships; the request (write-on-boot.rpd + its crc32) only when
# package/de25-qspi-image (BR2_PACKAGE_DE25_QSPI_IMAGE) has put the image in BINARIES_DIR.
qspi="$binaries_dir/de25-qspi"
rm -rf "${qspi:?}"
mkdir -p "$qspi"
mkimage_bin="${HOST_DIR:-$binaries_dir/../host}/bin/mkimage"
[ -x "$mkimage_bin" ] || die "no mkimage at $mkimage_bin (BR2_PACKAGE_HOST_UBOOT_TOOLS)"
# The smc command is for the bench (ADR 0035 gate B8): neither shipped script may call it.
for cmd in de25-qspi-flash.cmd de25-boot-core.cmd; do
	! grep -v '^[[:space:]]*#' "$board_dir/$cmd" | grep -q -E '(^|[;&|[:space:]])smc([[:space:]]|$)' ||
		die "$cmd calls smc: raw SiP calls are for the U-Boot prompt only"
done
"$mkimage_bin" -A arm64 -T script -C none -n "DE25 QSPI update" \
	-d "$board_dir/de25-qspi-flash.cmd" "$qspi/flash.scr" >/dev/null ||
	die "mkimage failed on de25-qspi-flash.cmd"
qspi_rpd="$binaries_dir/de25-qspi-hps.rpd"
if grep -qx 'BR2_PACKAGE_DE25_QSPI_IMAGE=y' "${BR2_CONFIG:-/dev/null}"; then
	[ -f "$qspi_rpd" ] || die "BR2_PACKAGE_DE25_QSPI_IMAGE=y but no $qspi_rpd"
	cp "$qspi_rpd" "$qspi/write-on-boot.rpd"
	# U-Boot imports this line as qf_new_crc; "hash crc32" prints 8 lower-case hex digits.
	printf 'qf_new_crc=%s\n' "$(gzip -c "$qspi_rpd" | tail -c8 | od -An -tx4 -N4 | tr -d ' \n')" \
		> "$qspi/write-on-boot.txt"
	note "staged the QSPI update request ($(wc -c <"$qspi_rpd" | tr -d ' ') bytes, $(cat "$qspi/write-on-boot.txt"))"
else
	note "BR2_PACKAGE_DE25_QSPI_IMAGE is off: the card carries flash.scr but no QSPI update request"
fi

# =============================================================================
# 2d. Stage the boot-time Menu load and its pictures (de25-boot/ on p1; docs/de25-uboot.md §15)
# =============================================================================
boot="$binaries_dir/de25-boot"
rm -rf "${boot:?}"
mkdir -p "$boot"
# Only flash.scr may change the flash: every sdmflash in this script must be a literal read.
! grep -v '^[[:space:]]*#' "$board_dir/de25-boot-core.cmd" | grep 'sdmflash' |
	grep -q -v -E '^[[:space:]]*sdmflash read 0x[0-9a-f]+ \$\{bc_tmp\} 0x[0-9a-f]+ ' ||
	die "de25-boot-core.cmd may only read the flash, with a literal sdmflash read"
"$mkimage_bin" -A arm64 -T script -C none -n "DE25 boot core" \
	-d "$board_dir/de25-boot-core.cmd" "$boot/core.scr" >/dev/null ||
	die "mkimage failed on de25-boot-core.cmd"
png2raw="$BR2_EXTERNAL_MISTER_PATH/board/mister/de10nano/installer-splash/png2raw.py"
python3 "$png2raw" "$board_dir/boot-splash/boot-1920x1080.png" "$boot/boot.raw.gz" ||
	die "png2raw failed on the boot screen"
python3 "$png2raw" "$BR2_EXTERNAL_MISTER_PATH/board/mister/de10nano/installer-splash/splash-1920x1080.png" \
	"$boot/install.raw.gz" || die "png2raw failed on the install screen"
for _f in boot install; do
	[ "$(gzip -dc "$boot/$_f.raw.gz" | wc -c)" -eq 8294400 ] || die "$_f.raw.gz is not one 1920x1080 frame"
done
# U-Boot compares this with LBA 1024 to pick the install picture; the flag itself is genimage's.
cp "$binaries_dir/mister-install-flag.bin" "$boot/install-flag.bin"
note "staged de25-boot/ (core.scr, boot.raw.gz, install.raw.gz, install-flag.bin)"

# =============================================================================
# 3. Assemble
# =============================================================================
note "running $genimage_sh -c $genimage_cfg"
"$genimage_sh" -c "$genimage_cfg" || die "genimage failed assembling $SDCARD_NAME and $SDCARD_EXT4_NAME"

for _card in "$SDCARD_NAME" "$SDCARD_EXT4_NAME"; do
	[ -f "$binaries_dir/$_card" ] ||
		die "genimage reported success but produced no $binaries_dir/$_card"
	note "wrote $binaries_dir/$_card ($(wc -c <"$binaries_dir/$_card" | tr -d ' ') bytes)"
done

# =============================================================================
# 4. The one and only contract check
# =============================================================================
"$checker" "$binaries_dir/$SDCARD_NAME"
"$checker" "$binaries_dir/$SDCARD_EXT4_NAME"
