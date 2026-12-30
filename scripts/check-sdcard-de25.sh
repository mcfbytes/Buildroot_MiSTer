#!/bin/sh
#
# check-sdcard-de25.sh — static verification of a built `sdcard-de25.img`
# (D2.4). No hardware, no boot: everything below is asserted from the raw image
# file alone, the same posture as check-sdcard.sh / check-linux-img.sh /
# check-zimage-dtb.sh.
#
# THIS IS NOT scripts/check-sdcard.sh WITH DIFFERENT CONSTANTS, and it must
# never be refactored into one. That script asserts the Cyclone V BootROM's
# contract: MBR p1 = FAT32, MBR p2 = type 0xA2 whose raw head is a byte-exact
# `uboot.img`. On Agilex 5 that mechanism does not exist — the SDM boots the
# FSBL out of QSPI and the FSBL reads a FILESYSTEM ("No 0xA2 analogue [V]",
# docs/de25-boot-chain.md §2). The two checkers assert opposite things about
# partition 2 on purpose; see docs/de25-readiness-ledger.md coupling (b), which
# says in as many words: write a sibling checker for the Agilex layout instead
# of relaxing the DE10 constants.
#
# The assertions, and why each one exists:
#
#  1. PARTITION TABLE IS MBR: boot, data, installer flag, AND NO 0xA2.
#     MBR because that is the only partition-table type any evidence says a
#     DE25-Nano has been seen booting from (board/mister/de25nano/
#     genimage-sdcard.cfg's `partition-table-type` note has the full argument
#     and its two citations). Two partitions (ADR 0029 D3) plus the transient
#     installer flag in entry 3, which the first boot deletes (ADR 0033; the
#     layout is docs/de25-sdcard.md §1). No 0xA2, because a 0xA2 partition here is
#     DE10 lore transplanted onto a board whose BootROM does not scan for it:
#     harmless in itself, and a reliable sign that the DE10's genimage config
#     or its `updateboot` habits are being cargo-culted across.
#
#  2. p1 IS HIDDEN FAT32 (0x1c), BOOTABLE, LABELLED, AND HOLDS THE BOOT FILES.
#     `u-boot.itb` is the whole interface between this card and the board's
#     boot firmware: the factory SPL loads it BY NAME from a FAT filesystem on
#     partition 1 (CONFIG_SPL_FS_FAT=y, SYS_MMCSD_FS_BOOT_PARTITION=1,
#     docs/de25-boot-chain.md §2 step 4 / §8.3). `Image`, the DTB and
#     `extlinux/extlinux.conf` are what U-Boot proper needs until the exFAT
#     holds linux/Image (first boot, and the fallback after it). FAT32
#     specifically — not FAT16 — because the partition-type byte says FAT32 and
#     a type byte that lies about its filesystem is how a card boots on one
#     reader and not another.
#
#     p1 IS AN ALLOW-LIST, NOT A REQUIRED-SET: anything beyond those
#     entries fails the image. U-Boot's distro boot runs `scan_dev_for_scripts`
#     immediately after `scan_dev_for_extlinux` on the SAME partition, so a
#     stray `/boot.scr` is not decoration — it executes the moment extlinux
#     fails, before any prompt, with the whole U-Boot command set available. A
#     `uboot.env` is refused for a different reason: the card deliberately
#     ships none (docs/de25-uboot.md §10), and a seeded one would override the
#     compiled-in environment on every already-written card, forever.
#
#  3. u-boot.itb IS THE FIT THIS BUILD PRODUCED, AND ONE THE FACTORY SPL CAN
#     ACTUALLY EXECUTE. Three assertions, because the file being present under
#     the right name proves nothing about what is inside it: (a) byte-identical
#     to the build's own `u-boot.itb`; (b) `dumpimage -l` shows the
#     de25-uboot.md §6.1 contract — images `uboot` (load 0x80200000), `atf`
#     (load 0x80000000), `fdt-0`, and a default configuration signed `crc32`;
#     (c) the decompiled FIT declares no `rsa`/`required`/`sha<n>`
#     verification. (c) matters most and is the least obvious: the factory SPL
#     is built with `CONFIG_SPL_FIT_SIGNATURE=y` and its control DTB carries NO
#     KEYS (boot-chain §7 row 6, §8.3), so a FIT demanding key verification
#     strands the board at SPL on EVERY boot — which, with no serial console
#     attached, is indistinguishable from a bad card.
#
#  4. extlinux.conf PARSES, NAMES THE RIGHT ROOT DEVICE AND CONSOLE, AND
#     MENTIONS NO FLASH. `root=/dev/mmcblk0p2 loop=linux/linux.img ro` is the
#     DE10's two-stage boot (docs/de25-sdcard.md); `console=ttyS0,115200` is HPS uart1, the only
#     enabled 8250 port on this board, and getting it wrong produces a board
#     that looks dead rather than one that prints an error. The `sf probe` /
#     `ubi` / `mtd` grep is the paper-thin but real enforcement of "nothing on
#     this card references QSPI": a QSPI write on this board is brick-class,
#     recoverable only with JTAG and a PC, with no RSU safety net
#     (docs/de25-boot-chain.md §6, §7 rows 1/5/10/11/12).
#
#  5. THE INSTALL ARCHIVE HOLDS THIS BUILD'S FILES AND NO OTHERS. Every file in
#     install.tar.xz is hashed and compared, by name and content, with what the
#     build made: rootfs.ext4, Main, the Menu core, the cores, the filters and
#     masks, the pictures. Only files and folders, owned by 0/0, with relative
#     names. linux.img is also `e2fsck -fn` clean, labelled `rootfs`, a real ext4.
#
#  5b. p2 IS THE SETUP VOLUME AND ENTRY 3 IS AN ARMED FLAG. p2 is FAT labelled
#     MISTERSETUP, starts on 64 MiB, and holds README.txt and
#     mister-payload/ with install.tar.xz and U-Boot's menu.rbf, nothing else
#     (the installer keys on the label);
#     entry 3 is type 0xda at LBA 1024 for 1024 sectors, and its first sector is
#     mister-install-flag.bin, or stage 1 boots straight past the installer.
#
#  6. THE IMAGE FITS A BUDGET. 64 MiB + p2 (the payload + 30% + 32 MiB) ≈ 400 MiB.
#     $EXPECT_MAX_IMAGE_BYTES defaults to 1 GiB:
#     enough headroom that a modest rootfs bump does not trip it, tight enough
#     that a runaway one does. Raise it deliberately, in the commit that grows
#     the rootfs — never to make a red run go green.
#
# Usage:
#   scripts/check-sdcard-de25.sh <sdcard-de25.img> [reference-images-dir]
#
#   [reference-images-dir]  where the PRISTINE build artifacts live — the
#                           `u-boot.itb` that assertion 3a compares against.
#                           Defaults to $DE25_REF_DIR, then $BINARIES_DIR, then
#                           the image's own directory (Buildroot puts both in
#                           BINARIES_DIR), then <repo>/output-de25/images.
#
# Environment overrides (all optional; each is pinned, not derived, and must be
# kept in sync BY HAND with board/mister/de25nano/genimage-sdcard.cfg and
# board/mister/de25nano/post-image.sh — there is no source of truth to read
# them from at check time, the same caveat check-linux-img.sh's header gives):
#   $EXPECT_FAT_LABEL       default DE25BOOT
#   $EXPECT_ROOTFS_LABEL    default rootfs
#   $EXPECT_DTB_NAME        default socfpga_agilex5_de25nano.dtb
#   $EXPECT_ROOT_DEV        default /dev/mmcblk0p2
#   $EXPECT_SETUP_LABEL     default MISTERSETUP
#   $EXPECT_CONSOLE         default ttyS0,115200
#   $EXPECT_MAX_IMAGE_BYTES default 1073741824 (1 GiB)
#   $MIN_BOOT_PART_SECTORS  default 129024 (63 MiB); 1048576 (512 MiB) for the ext4 card
#
# Host tools: sfdisk (util-linux), mtools (mdir/mcopy/mlabel), e2fsprogs
# (dumpe2fs/e2fsck), u-boot-tools (dumpimage), dtc, dd, cmp. Resolved from
# $DE25_HOST_DIR/{bin,sbin}, then BINARIES_DIR/../host/{bin,sbin}, then this
# repo's output-de25/host/{bin,sbin}, then PATH — so a Buildroot build that
# produced the image can always check it: BR2_PACKAGE_HOST_GENIMAGE pulls in
# host-mtools and host-dosfstools, BR2_TARGET_ROOTFS_EXT2 pulls in
# host-e2fsprogs, and BR2_TARGET_UBOOT's FIT support pulls in host-uboot-tools
# (dumpimage) and host-dtc. dumpimage is NOT a distro tool, which is exactly
# why the search list is longer than a bare PATH lookup: an unfindable
# dumpimage would leave assertion 3 unrunnable, and a checker that skips the
# FIT is how a card ships carrying a FIT nobody ever opened. A missing tool is
# exit 2, never a silent skip. Unlike check-sdcard.sh there is NO root
# loop-mount fallback — mtools has never been optional for anyone who can
# build this image.
#
# Exit: 0 = all assertions pass; 1 = a contract violation; 2 = usage/IO/tooling
# error.

set -eu

prog=${0##*/}
fail=0

# --- pinned layout contract --------------------------------------------------
BOOT_PART_NUM=1
BOOT_PART_TYPE=1c             # 0x1c, hidden FAT32 LBA -- genimage-sdcard.cfg
DATA_PART_NUM=2
DATA_PART_TYPE=c              # 0x0c, the shipped setup volume; exFAT 0x07 after install
FLAG_PART_NUM=3
FLAG_PART_TYPE=da             # install-flag.conf: FLAG_TYPE, FLAG_LBA, FLAG_SECTORS
FLAG_LBA=1024
FLAG_SECTORS=1024
EXPECT_PART_COUNT=3           # boot, data, flag (docs/de25-sdcard.md §1)
FORBIDDEN_PART_TYPE=a2        # the Cyclone V BootROM's type byte; alien here

# Two cards share this checker (docs/de25-sdcard.md §1): `exfat`, the two-stage card,
# and `ext4`, a plain rw ext4 root. Picked from the file name; $DE25_CARD_LAYOUT overrides.
case "${DE25_CARD_LAYOUT:-}" in
	exfat|ext4) layout=$DE25_CARD_LAYOUT ;;
	'') case ${1:-} in *-ext4.img) layout=ext4 ;; *) layout=exfat ;; esac ;;
	*) echo "${0##*/}: DE25_CARD_LAYOUT must be exfat or ext4" >&2; exit 2 ;;
esac
if [ "$layout" = ext4 ]; then
	DATA_PART_TYPE=83         # Linux; the rootfs itself, grown on first boot
	EXPECT_PART_COUNT=2       # boot, root -- no installer flag
	: "${MIN_BOOT_PART_SECTORS:=1048576}"   # 512 MiB
	: "${EXPECT_MAX_IMAGE_BYTES:=1610612736}"
fi

: "${EXPECT_FAT_LABEL:=DE25BOOT}"
: "${EXPECT_ROOTFS_LABEL:=rootfs}"
: "${EXPECT_DTB_NAME:=socfpga_agilex5_de25nano.dtb}"
: "${EXPECT_ROOT_DEV:=/dev/mmcblk0p2}"
: "${EXPECT_SETUP_LABEL:=MISTERSETUP}"
: "${EXPECT_CONSOLE:=ttyS0,115200}"
: "${EXPECT_MAX_IMAGE_BYTES:=1073741824}"
: "${MIN_BOOT_PART_SECTORS:=129024}"    # 63 MiB: boot files only; the payload is on p2
DATA_ALIGN_SECTORS=131072     # the exFAT card's p2 starts on 64 MiB, a multiple of every SD erase unit

EXPECT_KERNEL_NAME=Image
EXPECT_FIT_NAME=u-boot.itb
EXTLINUX_PATH=extlinux/extlinux.conf
PAYLOAD_ARCHIVE=mister-payload/install.tar.xz
PAYLOAD_MENU=mister-payload/menu.rbf

# Substrings that must not appear anywhere in extlinux.conf. Matched
# case-insensitively and as plain substrings, deliberately over-broad: there is
# no legitimate word containing "ubi" or "mtd" in a boot configuration for a
# board whose flash we are forbidden to touch.
QSPI_FORBIDDEN='sf probe
ubi
mtd'

note() { printf '  %s\n' "$*"; }
ok()   { printf 'ok   %s\n' "$*"; }
bad()  { printf 'FAIL %s\n' "$*" >&2; fail=1; }

usage() {
	echo "usage: $prog <sdcard-de25.img> [reference-images-dir]" >&2
	exit 2
}

[ $# -ge 1 ] && [ $# -le 2 ] || usage
img=$1
ref_dir_arg=${2:-}
[ -f "$img" ] || { echo "$prog: no such file: $img" >&2; exit 2; }

img_dir=$(CDPATH='' cd -- "$(dirname -- "$img")" && pwd)
script_dir=$(CDPATH='' cd -- "$(dirname -- "$0")" && pwd)
repo_root=$(CDPATH='' cd -- "$script_dir/.." && pwd)

# --- where the PRISTINE build artifacts live (assertion 2a's reference) ------
# In a real build this is BINARIES_DIR, which is also where sdcard-de25.img
# itself lands -- so $img_dir is the right answer almost always. The explicit
# arg and $DE25_REF_DIR exist for checking an image that has been moved away
# from its build tree (a copy under test, a release artifact).
ref_dir=${ref_dir_arg:-${DE25_REF_DIR:-${BINARIES_DIR:-}}}
if [ -z "$ref_dir" ]; then
	if [ -f "$img_dir/$EXPECT_FIT_NAME" ]; then
		ref_dir=$img_dir
	else
		ref_dir="$repo_root/output-de25/images"
	fi
fi

# --- host tools -------------------------------------------------------------
# Searched in order: $DE25_HOST_DIR (an explicit Buildroot HOST_DIR), the one
# implied by the image's own location (BINARIES_DIR/../host, Buildroot's
# layout), this repo's output-de25/host, then PATH. dumpimage in particular is
# NOT a distro tool -- it comes from host-uboot-tools, which the DE25 build
# enables for exactly this purpose (docs/de25-uboot.md §10) -- so PATH alone
# would leave assertion 2b silently unrunnable, which is how a checker ends up
# passing a FIT it never opened.
tool_dirs="${DE25_HOST_DIR:+$DE25_HOST_DIR/bin $DE25_HOST_DIR/sbin} \
$img_dir/../host/bin $img_dir/../host/sbin \
$repo_root/output-de25/host/bin $repo_root/output-de25/host/sbin"

find_tool() {  # find_tool NAME -> absolute path, or exit 2
	for _d in $tool_dirs; do
		if [ -x "$_d/$1" ]; then
			echo "$_d/$1"
			return 0
		fi
	done
	if command -v "$1" >/dev/null 2>&1; then
		command -v "$1"
		return 0
	fi
	echo "$prog: cannot find '$1' (looked in $tool_dirs and PATH)" >&2
	exit 2
}

sfdisk_bin=$(find_tool sfdisk)
mdir_bin=$(find_tool mdir)
mcopy_bin=$(find_tool mcopy)
mlabel_bin=$(find_tool mlabel)
dumpe2fs_bin=$(find_tool dumpe2fs)
e2fsck_bin=$(find_tool e2fsck)
dumpimage_bin=$(find_tool dumpimage)
dtc_bin=$(find_tool dtc)
command -v dd >/dev/null 2>&1 || { echo "$prog: dd not found on PATH" >&2; exit 2; }
command -v cmp >/dev/null 2>&1 || { echo "$prog: cmp not found on PATH" >&2; exit 2; }
command -v gzip >/dev/null 2>&1 || { echo "$prog: gzip not found on PATH" >&2; exit 2; }
command -v xz >/dev/null 2>&1 || { echo "$prog: xz not found on PATH" >&2; exit 2; }
command -v sha256sum >/dev/null 2>&1 || { echo "$prog: sha256sum not found on PATH" >&2; exit 2; }
tar --version 2>/dev/null | grep -q 'GNU tar' || { echo "$prog: tar on PATH is not GNU tar" >&2; exit 2; }

work=$(mktemp -d "${TMPDIR:-/tmp}/check-sdcard-de25.XXXXXX")
# shellcheck disable=SC2329 # invoked indirectly via `trap cleanup EXIT` below
cleanup() { rm -rf "$work"; }
trap cleanup EXIT

img_bytes=$(wc -c <"$img" | tr -d ' ')
printf '%s: %s (%s bytes, %s layout)\n' "$prog" "$img" "$img_bytes" "$layout"

# =============================================================================
# 0. Size budget
# =============================================================================
if [ "$img_bytes" -le "$EXPECT_MAX_IMAGE_BYTES" ]; then
	ok "image size $img_bytes bytes <= \$EXPECT_MAX_IMAGE_BYTES ($EXPECT_MAX_IMAGE_BYTES)"
else
	bad "image size $img_bytes bytes EXCEEDS \$EXPECT_MAX_IMAGE_BYTES ($EXPECT_MAX_IMAGE_BYTES) -- raise the budget deliberately, in the commit that grew the card"
fi

# =============================================================================
# 1. Partition table: MBR, exactly two partitions, no 0xA2
# =============================================================================
dump=$("$sfdisk_bin" -d "$img" 2>/dev/null) ||
	{ echo "$prog: sfdisk -d failed on $img (not a partitioned image?)" >&2; exit 2; }

# sfdisk -d prints `label: dos` for MBR and `label: gpt` for GPT.
label_line=$(printf '%s\n' "$dump" | sed -n 's/^label:[[:space:]]*//p' | head -n1)
if [ "$label_line" = "dos" ]; then
	ok "partition table is MBR/dos (the only type a DE25-Nano has been observed booting from -- genimage-sdcard.cfg's partition-table-type note)"
else
	bad "partition table is '$label_line', expected 'dos' (MBR). GPT support in the FACTORY SPL is unproven, not disproven -- changing this needs a hardware retest, not a desk decision"
fi

# Independent of sfdisk's opinion: a real GPT (or a protective-MBR hybrid)
# carries the "EFI PART" signature at LBA 1. Checked separately so a
# hybrid/protective layout cannot pass by looking like plain dos above.
gpt_sig=$(dd if="$img" bs=1 skip=512 count=8 status=none 2>/dev/null | tr -d '\0' || true)
if [ "$gpt_sig" = "EFI PART" ]; then
	bad "a GPT header signature ('EFI PART') is present at LBA 1 -- this image is GPT or MBR/GPT hybrid"
else
	ok "no GPT header signature at LBA 1"
fi

# One "<name>N : start=..., size=..., type=..." line per MBR slot, in
# partition-table order, so the Nth match is unambiguously MBR partition N
# regardless of how sfdisk names the device from our image path.
part_lines=$(printf '%s\n' "$dump" | grep -E '^[^[:space:]]+[0-9]+[[:space:]]*:.*start=') || true
part_count=$(printf '%s\n' "$part_lines" | grep -c . || true)
note "sfdisk -d reports $part_count partition(s)"

if [ "$part_count" -eq "$EXPECT_PART_COUNT" ]; then
	ok "exactly $EXPECT_PART_COUNT partitions ($layout layout)"
else
	bad "$part_count partition(s), expected exactly $EXPECT_PART_COUNT for the $layout layout (docs/de25-sdcard.md §1)"
fi

field() {  # field LINE NAME -> value
	printf '%s\n' "$1" | sed -n "s/.*[[:space:]]$2=[[:space:]]*\\([^,[:space:]]*\\).*/\\1/p"
}
get_part() {  # get_part N -> the Nth partition-table line, or empty
	printf '%s\n' "$part_lines" | sed -n "${1}p"
}

a2_seen=0
_n=0
while [ "$_n" -lt "$part_count" ]; do
	_n=$(( _n + 1 ))
	_t=$(field "$(get_part "$_n")" type | tr 'A-F' 'a-f')
	[ "$_t" = "$FORBIDDEN_PART_TYPE" ] && a2_seen=1
done
if [ "$a2_seen" -eq 0 ]; then
	ok "no 0x$FORBIDDEN_PART_TYPE partition (there is no BootROM raw-partition scan on Agilex 5 -- boot-chain §2 'No 0xA2 analogue')"
else
	bad "a 0x$FORBIDDEN_PART_TYPE partition is present -- that is the Cyclone V BootROM's contract (docs/boot-chain.md §2.1) and it means nothing on this board. DE10 layout lore has been cargo-culted here"
fi

boot_line=$(get_part "$BOOT_PART_NUM")
data_line=$(get_part "$DATA_PART_NUM")
flag_line=$(get_part "$FLAG_PART_NUM")

boot_start=""
if [ -z "$boot_line" ]; then
	bad "MBR partition $BOOT_PART_NUM (FAT boot) not found"
else
	boot_start=$(field "$boot_line" start)
	boot_size=$(field "$boot_line" size)
	boot_type=$(field "$boot_line" type | tr 'A-F' 'a-f')
	note "partition $BOOT_PART_NUM: start=$boot_start size=$boot_size(sectors) type=$boot_type"
	if [ "$boot_type" = "$BOOT_PART_TYPE" ]; then
		ok "partition $BOOT_PART_NUM type=0x$BOOT_PART_TYPE (hidden FAT32 LBA; the factory SPL reads it as partition 1)"
	else
		bad "partition $BOOT_PART_NUM type='$boot_type', expected '$BOOT_PART_TYPE' (0x1c hidden FAT32 LBA)"
	fi
	case "$boot_line" in
		*bootable*) ok "partition $BOOT_PART_NUM is marked bootable (distro boot scans only bootable partitions, so p2 is never searched)" ;;
		*) bad "partition $BOOT_PART_NUM is not marked bootable -- distro boot would also scan the user-writable p2 for extlinux.conf and boot.scr" ;;
	esac
	if [ "$boot_size" -ge "$MIN_BOOT_PART_SECTORS" ]; then
		ok "partition $BOOT_PART_NUM size $boot_size sectors >= $MIN_BOOT_PART_SECTORS ($((MIN_BOOT_PART_SECTORS / 2048)) MiB floor)"
	else
		bad "partition $BOOT_PART_NUM size $boot_size sectors < $MIN_BOOT_PART_SECTORS ($((MIN_BOOT_PART_SECTORS / 2048)) MiB floor)"
	fi
fi

data_start=""
data_size=""
if [ -z "$data_line" ]; then
	bad "MBR partition $DATA_PART_NUM (setup / data) not found"
else
	data_start=$(field "$data_line" start)
	data_size=$(field "$data_line" size)
	data_type=$(field "$data_line" type | tr 'A-F' 'a-f')
	note "partition $DATA_PART_NUM: start=$data_start size=$data_size(sectors) type=$data_type"
	if [ "$data_type" = "$DATA_PART_TYPE" ]; then
		ok "partition $DATA_PART_NUM type=0x$DATA_PART_TYPE ($layout layout)"
	else
		bad "partition $DATA_PART_NUM type='$data_type', expected '$DATA_PART_TYPE' for the $layout layout"
	fi
	if [ -n "$boot_start" ] && [ "$data_start" -ge $(( boot_start + boot_size )) ] &&
	   [ $(( data_start % 2048 )) -eq 0 ]; then
		ok "partition $DATA_PART_NUM starts after p1, on a 1 MiB boundary (the installer refuses anything else)"
	else
		bad "partition $DATA_PART_NUM start $data_start is not after p1 on a 1 MiB boundary"
	fi
	if [ "$layout" = exfat ]; then
		if [ $(( data_start % DATA_ALIGN_SECTORS )) -eq 0 ]; then
			ok "partition $DATA_PART_NUM starts on a 64 MiB boundary (every SD erase unit size divides it)"
		else
			bad "partition $DATA_PART_NUM start $data_start is not on a 64 MiB boundary"
		fi
	fi
fi

if [ "$layout" = ext4 ]; then
	: # no installer: the partition-count check above already refuses a third entry
elif [ -z "$flag_line" ]; then
	bad "MBR partition $FLAG_PART_NUM (installer flag) not found -- stage 1 would boot past the installer"
else
	flag_start=$(field "$flag_line" start)
	flag_size=$(field "$flag_line" size)
	flag_type=$(field "$flag_line" type | tr 'A-F' 'a-f')
	if [ "$flag_type" = "$FLAG_PART_TYPE" ] && [ "$flag_start" = "$FLAG_LBA" ] && [ "$flag_size" = "$FLAG_SECTORS" ]; then
		ok "partition $FLAG_PART_NUM is the installer flag: type 0x$FLAG_PART_TYPE at LBA $FLAG_LBA, $FLAG_SECTORS sectors"
	else
		bad "partition $FLAG_PART_NUM is type=$flag_type start=$flag_start size=$flag_size, expected 0x$FLAG_PART_TYPE/$FLAG_LBA/$FLAG_SECTORS (install-flag.conf)"
	fi
	ref_flag="$ref_dir/mister-install-flag.bin"
	if [ -f "$ref_flag" ]; then
		if dd if="$img" bs=512 skip="$FLAG_LBA" count=1 status=none 2>/dev/null | cmp -s - "$ref_flag"; then
			ok "LBA $FLAG_LBA holds this build's mister-install-flag.bin (the flag is armed)"
		else
			bad "LBA $FLAG_LBA does not hold $ref_flag -- the installer would never run"
		fi
	else
		bad "no reference mister-install-flag.bin at $ref_flag -- cannot prove the flag is armed"
	fi
fi

# =============================================================================
# 2. p1: FAT32, labelled, and the four files
# =============================================================================
mt() {  # mt TOOL ARGS... -- run an mtools binary against p1 at its byte offset
	_tool=$1; shift
	MTOOLS_SKIP_CHECK=1 "$_tool" -i "${img}@@${boot_offset}" "$@"
}
mt2() {  # mt2 TOOL ARGS... -- the same against p2, the exFAT card's setup volume
	_tool=$1; shift
	MTOOLS_SKIP_CHECK=1 "$_tool" -i "${img}@@$(( data_start * 512 ))" "$@"
}

if [ -z "$boot_start" ]; then
	bad "cannot inspect p1 -- partition $BOOT_PART_NUM was not found above"
else
	boot_offset=$(( boot_start * 512 ))

	# FAT width, read straight out of the BPB rather than trusted from the
	# partition-type byte: FAT32's filesystem-type string lives at offset 0x52
	# of the boot sector (FAT12/16 put theirs at 0x36 instead), so this is the
	# one place the image itself says which it is.
	fat_type=$(dd if="$img" bs=1 skip=$(( boot_offset + 82 )) count=8 status=none 2>/dev/null | tr -d '\0' || true)
	case $fat_type in
		FAT32*)
			ok "p1 filesystem is FAT32 (BPB fs-type = '$fat_type'), matching its 0x1c type byte"
			;;
		*)
			bad "p1 BPB fs-type at offset 0x52 is '$fat_type', not FAT32 -- mkfs.vfat picks FAT16 at this size unless '-F 32' is forced (genimage-sdcard.cfg extraargs)"
			;;
	esac

	if mt "$mlabel_bin" -s :: > "$work/mlabel.out" 2> "$work/mlabel.err"; then
		# mlabel prints " Volume label is DE25BOOT   " -- note the LEADING
		# space and the FAT 11-character padding on the right. Both are
		# stripped here; anchoring on a bare "^Volume" silently never matches.
		fat_label=$(sed -n 's/^[[:space:]]*Volume label is[[:space:]]*//p' "$work/mlabel.out" \
			| head -n1 | sed 's/[[:space:]]*$//')
		if [ "$fat_label" = "$EXPECT_FAT_LABEL" ]; then
			ok "p1 volume label = '$EXPECT_FAT_LABEL'"
		else
			bad "p1 volume label = '${fat_label:-<none>}', expected '$EXPECT_FAT_LABEL'"
		fi
	else
		bad "could not read p1's volume label (mlabel failed)"
		sed 's/^/    /' "$work/mlabel.err" >&2
	fi

	actual="$work/p1-inventory.txt"
	if mt "$mdir_bin" -b -/ :: > "$work/mdir.out" 2> "$work/mdir.err"; then
		tr -d '\r' < "$work/mdir.out" \
			| sed -e 's#^::##' -e 's#^/##' -e '/^$/d' \
			| LC_ALL=C sort -u > "$actual"
		note "p1 holds $(wc -l < "$actual" | tr -d ' ') entries"
		wanted="$EXPECT_FIT_NAME $EXPECT_KERNEL_NAME $EXPECT_DTB_NAME $EXTLINUX_PATH"
		for want in $wanted; do
			if grep -qxF "$want" "$actual"; then
				ok "p1 holds $want"
			else
				bad "p1 is MISSING $want"
			fi
		done
		# p1 IS AN ALLOW-LIST, NOT A REQUIRED-SET. Anything not on the list
		# below fails the image, and this is the assertion with the sharpest
		# teeth on the card.
		#
		# Why extras cannot be "informational": U-Boot's distro boot runs
		# `scan_dev_for_scripts` IMMEDIATELY AFTER `scan_dev_for_extlinux` on
		# the same partition. So a stray `/boot.scr` is not inert decoration
		# -- it is code that executes the moment extlinux fails for any
		# reason, before anyone gets a prompt, with the full U-Boot command
		# set available to it. A `boot.scr` containing a flash-erase command
		# is a brick-class payload that this checker used to wave through.
		#
		# `uboot.env` is on the list of named offenders for a different
		# reason: the card DELIBERATELY ships no environment file
		# (docs/de25-uboot.md §10). A seeded one silently OVERRIDES the
		# compiled-in environment forever after, so the next release's
		# bootcmd/bootargs/boot_targets change would be ignored on every
		# already-written card. Its appearance means somebody re-opened that
		# decision without saying so.
		#
		# When p1 legitimately grows a file -- a core.rbf, say -- add it here
		# and to genimage-sdcard.cfg's `files` list in the same commit. That
		# is the point: growing the card is a decision, not an accident.
		if [ "$layout" = exfat ]; then
			extras=$(grep -vxF -e "$EXPECT_FIT_NAME" -e "$EXPECT_KERNEL_NAME" \
				-e "$EXPECT_DTB_NAME" -e "$EXTLINUX_PATH" -e 'extlinux/' \
				-e 'de25-boot/' -e 'de25-boot/core.scr' -e 'de25-boot/boot.raw.gz' \
				-e 'de25-boot/install.raw.gz' -e 'de25-boot/install-flag.bin' \
				-e 'de25-qspi/' -e 'de25-qspi/flash.scr' -e 'de25-qspi/write-on-boot.rpd' \
				-e 'de25-qspi/write-on-boot.txt' "$actual" || true)
		else
			extras=$(grep -vxF -e "$EXPECT_FIT_NAME" -e "$EXPECT_KERNEL_NAME" \
				-e "$EXPECT_DTB_NAME" -e "$EXTLINUX_PATH" -e 'extlinux/' \
				-e 'de25-qspi/' -e 'de25-qspi/flash.scr' -e 'de25-qspi/write-on-boot.rpd' \
				-e 'de25-qspi/write-on-boot.txt' "$actual" || true)
		fi
		if [ -z "$extras" ]; then
			ok "p1 holds nothing beyond the expected files (no boot.scr, no uboot.env; flash.scr and de25-boot/core.scr run only from preboot)"
		else
			bad "p1 holds entries outside the allow-list -- p1 is an allow-list, not a required-set:"
			printf '%s\n' "$extras" | sed 's/^/    + /' >&2
			note "A stray boot.scr / *.scr EXECUTES: distro boot runs scan_dev_for_scripts"
			note "  right after scan_dev_for_extlinux on this same partition, so it runs the"
			note "  moment extlinux fails -- with the whole U-Boot command set available."
			note "A uboot.env must not ship either: the card deliberately has none"
			note "  (docs/de25-uboot.md §10); a seeded one overrides the compiled-in"
			note "  environment on every already-written card, forever."
			note "If p1 is meant to grow a file, add it to this allow-list AND to"
			note "  genimage-sdcard.cfg's files list in the same commit."
		fi
	else
		bad "could not read p1's file inventory (mdir failed -- is p1 a FAT filesystem at all?)"
		sed 's/^/    /' "$work/mdir.err" >&2
		: > "$actual"
	fi

	# ---------------------------------------------------------------------
	# 3. u-boot.itb -- the file the factory SPL actually executes
	# ---------------------------------------------------------------------
	# Three independent assertions, because each of the first two can be
	# satisfied by something that still does not boot:
	#
	#  (a) byte-identical to the build's own u-boot.itb. Catches a swapped,
	#      truncated or hand-edited FIT outright.
	#  (b) dumpimage -l: the contract terms from docs/de25-uboot.md §6.1 --
	#      images `uboot` (load 0x80200000), `atf` (load 0x80000000) and
	#      `fdt-0`, plus a default configuration whose signature algo is
	#      crc32. A FIT that parses but loads U-Boot at the wrong address is
	#      a silent no-boot.
	#  (c) NO key-based verification anywhere. The factory SPL is built with
	#      CONFIG_SPL_FIT_SIGNATURE=y and its control DTB carries NO KEYS
	#      (docs/de25-boot-chain.md §7 row 6, §8.3), so a FIT that DEMANDS a
	#      verification the SPL cannot perform strands the board at SPL on
	#      every boot -- and without a serial console that is
	#      indistinguishable from a bad card. Grepping the decompiled FIT for
	#      rsa/required/sha<n> is cruder than parsing it, deliberately: it
	#      catches the property in any spelling, on images as well as on
	#      configurations, including nodes dumpimage does not summarise.
	itb="$work/u-boot.itb"
	if mt "$mcopy_bin" "::/$EXPECT_FIT_NAME" "$itb" > "$work/mcopy-itb.out" 2> "$work/mcopy-itb.err"; then

		# (a) -------------------------------------------------------------
		ref_itb="$ref_dir/$EXPECT_FIT_NAME"
		if [ -f "$ref_itb" ]; then
			if cmp -s "$itb" "$ref_itb"; then
				ok "p1's $EXPECT_FIT_NAME is byte-identical to $ref_itb"
			else
				bad "p1's $EXPECT_FIT_NAME DIFFERS from $ref_itb -- the card carries a FIT this build did not produce"
			fi
		else
			bad "no reference $EXPECT_FIT_NAME at $ref_itb -- cannot prove the card's FIT is the one this build produced (pass the images dir as argument 2, or set \$DE25_REF_DIR)"
		fi

		# (b) -------------------------------------------------------------
		if "$dumpimage_bin" -l "$itb" > "$work/dumpimage.out" 2> "$work/dumpimage.err"; then
			di="$work/dumpimage.out"

			check_fit_image() {  # check_fit_image NAME EXPECTED_LOAD
				if ! grep -qE "^ Image [0-9]+ \($1\)\$" "$di"; then
					bad "$EXPECT_FIT_NAME has no image named '$1' (factory-SPL FIT contract, de25-uboot.md §6.1)"
					return
				fi
				_load=$(awk -v n="$1" '
					$0 ~ "^ Image [0-9]+ \\(" n "\\)$" { inb = 1; next }
					inb && /^ (Image|Default|Configuration)/ { inb = 0 }
					inb && /Load Address:/ { print $3; exit }' "$di")
				if [ "$_load" = "$2" ]; then
					ok "$EXPECT_FIT_NAME image '$1' loads at $2"
				else
					bad "$EXPECT_FIT_NAME image '$1' loads at '${_load:-<none>}', expected $2"
				fi
			}

			check_fit_image uboot 0x80200000
			check_fit_image atf 0x80000000

			if grep -qE '^ Image [0-9]+ \(fdt-0\)$' "$di"; then
				ok "$EXPECT_FIT_NAME has the 'fdt-0' image"
			else
				bad "$EXPECT_FIT_NAME has no 'fdt-0' image"
			fi

			def_cfg=$(sed -n "s/^ Default Configuration: '\\(.*\\)'\$/\\1/p" "$di" | head -n1)
			if [ -n "$def_cfg" ]; then
				ok "$EXPECT_FIT_NAME names a default configuration: '$def_cfg'"
			else
				bad "$EXPECT_FIT_NAME names no default configuration -- board_fit_config_name_match() falls back to /configurations/default, and there would be none"
			fi

			sign_algo=$(sed -n 's/^  Sign algo:[[:space:]]*//p' "$di" | head -n1)
			case $sign_algo in
				crc32*)
					ok "$EXPECT_FIT_NAME signature algo is crc32 ('$sign_algo') -- an integrity stamp, no keys" ;;
				'')
					bad "$EXPECT_FIT_NAME's default configuration carries no signature node at all (expected a crc32 integrity stamp)" ;;
				*)
					bad "$EXPECT_FIT_NAME signature algo is '$sign_algo', expected crc32 -- the factory SPL has FIT_SIGNATURE on with NO keys, so anything else is a card that strands at SPL on every boot" ;;
			esac
		else
			bad "dumpimage -l could not parse p1's $EXPECT_FIT_NAME -- it is not a FIT image"
			sed 's/^/    /' "$work/dumpimage.err" >&2
		fi

		# (c) -------------------------------------------------------------
		if "$dtc_bin" -I dtb -O dts -o "$work/itb.dts" "$itb" >/dev/null 2>&1; then
			if key_hits=$(grep -inE 'rsa|required|sha[0-9]' "$work/itb.dts"); then
				bad "$EXPECT_FIT_NAME declares key-based verification -- the factory SPL has no keys and would refuse to boot it:"
				printf '%s\n' "$key_hits" | sed 's/^/    /' >&2
			else
				ok "$EXPECT_FIT_NAME declares no rsa/required/sha<n> verification"
			fi
		else
			bad "dtc could not decompile p1's $EXPECT_FIT_NAME as a device tree -- a FIT *is* a DTB, so this is not one"
		fi
	else
		bad "could not read $EXPECT_FIT_NAME from p1"
		sed 's/^/    /' "$work/mcopy-itb.err" >&2
	fi

	# ---------------------------------------------------------------------
	# 4. extlinux.conf
	# ---------------------------------------------------------------------
	conf="$work/extlinux.conf"
	if mt "$mcopy_bin" "::/$EXTLINUX_PATH" "$conf" > "$work/mcopy.out" 2> "$work/mcopy.err"; then
		conf_body=$(tr -d '\r' < "$conf" | sed -e 's/^[[:space:]]*//' -e '/^#/d' -e '/^$/d')

		default_label=$(printf '%s\n' "$conf_body" | sed -n 's/^default[[:space:]]\{1,\}//p' | head -n1)
		if [ -n "$default_label" ]; then
			ok "extlinux.conf names a default entry: '$default_label'"
			if printf '%s\n' "$conf_body" | grep -qE "^label[[:space:]]+$default_label\$"; then
				ok "extlinux.conf has a matching 'label $default_label' block"
			else
				bad "extlinux.conf's 'default $default_label' names a label that does not exist -- U-Boot would find no entry to boot"
			fi
		else
			bad "extlinux.conf has no 'default' directive"
		fi

		for key in kernel fdt append; do
			if printf '%s\n' "$conf_body" | grep -qE "^${key}[[:space:]]"; then
				ok "extlinux.conf has a '$key' directive"
			else
				bad "extlinux.conf has no '$key' directive"
			fi
		done

		# The kernel and DTB it names must actually be on this partition.
		for key in kernel fdt; do
			val=$(printf '%s\n' "$conf_body" | sed -n "s/^${key}[[:space:]]\{1,\}//p" | head -n1)
			rel=${val#/}
			if [ -z "$rel" ]; then
				continue
			elif grep -qxF "$rel" "$actual"; then
				ok "extlinux.conf's $key '$val' exists on p1"
			else
				bad "extlinux.conf's $key '$val' is NOT on p1 -- U-Boot would abort mid-boot"
			fi
		done

		append=$(printf '%s\n' "$conf_body" | sed -n 's/^append[[:space:]]\{1,\}//p' | head -n1)
		note "append = $append"
		case " $append " in
			*" root=$EXPECT_ROOT_DEV "*)
				ok "kernel args name root=$EXPECT_ROOT_DEV (p2 -- docs/de25-sdcard.md §1)" ;;
			*)  bad "kernel args do not name root=$EXPECT_ROOT_DEV" ;;
		esac
		if [ "$layout" = exfat ]; then
			case " $append " in
				*" loop=linux/linux.img "*) ok "kernel args name loop=linux/linux.img (stage 1 loop-mounts the rootfs off p2, as on the DE10)" ;;
				*)  bad "kernel args lack loop=linux/linux.img -- stage 1 would mount p2 itself as the root filesystem" ;;
			esac
			case " $append " in
				*" ro "*) ok "kernel args mount the root read-only (ro), as on the DE10" ;;
				*)  bad "kernel args lack ro -- the loop-mounted rootfs would come up read-write" ;;
			esac
		else
			case " $append " in
				*" loop="*) bad "kernel args name loop= -- the ext4 card's p2 IS the root filesystem" ;;
				*) ok "kernel args name no loop= (stage 1 mounts p2 directly)" ;;
			esac
			case " $append " in
				*" rw "*) ok "kernel args mount the root read-write (rw): the ext4 card's root is the user's to edit" ;;
				*)  bad "kernel args lack rw -- the ext4 root would come up read-only and could not grow" ;;
			esac
		fi
		case " $append " in
			*" console=$EXPECT_CONSOLE "*)
				ok "kernel args name console=$EXPECT_CONSOLE (HPS uart1, the board's header UART)" ;;
			*)  bad "kernel args do not name console=$EXPECT_CONSOLE -- a wrong console makes the board look dead rather than print an error" ;;
		esac
		case " $append " in
			*" rootwait "*) ok "kernel args include rootwait (the SD controller probes asynchronously)" ;;
			*) bad "kernel args do not include rootwait -- the root device may not exist yet when the kernel looks for it" ;;
		esac
		case " $append " in
			*" mem=479M "*) ok "kernel args include mem=479M (Linux stays below the MiSTer windows at 0x9df00000)" ;;
			*) bad "kernel args do not include mem=479M -- Linux would allocate the FPGA-shared LPDDR" ;;
		esac
		if [ "$layout" = exfat ]; then
			# shellcheck disable=SC2016 # the literal \${de25_boot}, which U-Boot expands
			case " $append " in
				*' ${de25_boot} '*) ok "kernel args carry \${de25_boot} (U-Boot's Menu load reports to stage 1)" ;;
				*) bad "kernel args lack \${de25_boot} -- stage 1 cannot tell whether U-Boot released a core" ;;
			esac
		fi
		case " $append " in
			*" uio_pdrv_genirq.of_id=generic-uio "*) ok "kernel args bind the generic-uio nodes (/dev/mister)" ;;
			*) bad "kernel args lack uio_pdrv_genirq.of_id=generic-uio -- no /dev/mister node would bind" ;;
		esac

		# The QSPI grep. Over-broad on purpose; see QSPI_FORBIDDEN above.
		# Iterated with IFS=newline rather than through a pipe, so the hits
		# file is written by THIS shell and not by a subshell whose variables
		# would evaporate.
		hits="$work/qspi-hits.txt"
		: > "$hits"
		_oldifs=$IFS
		IFS='
'
		for pat in $QSPI_FORBIDDEN; do
			if grep -qiF -- "$pat" "$conf"; then
				printf '%s\n' "$pat" >> "$hits"
			fi
		done
		IFS=$_oldifs
		if [ ! -s "$hits" ]; then
			ok "extlinux.conf mentions none of: sf probe / ubi / mtd (nothing on this card references QSPI)"
		else
			bad "extlinux.conf mentions QSPI-flash machinery: $(tr '\n' ' ' < "$hits")"
			note "a QSPI write on this board is brick-class with JTAG-and-a-PC recovery and no RSU (boot-chain §6, §7 rows 1/5/10/11/12)"
		fi
	else
		bad "could not read $EXTLINUX_PATH from p1"
		sed 's/^/    /' "$work/mcopy.err" >&2
	fi
fi

# =============================================================================
# 5. p2: a clean ext4 labelled `rootfs`
# =============================================================================
check_rootfs_ext4() {  # check_rootfs_ext4 FILE WHAT -- label, ext4 features, fsck-clean
	if hdr=$("$dumpe2fs_bin" -h "$1" 2>/dev/null); then
		ok "$2 is an ext2/3/4 filesystem (dumpe2fs -h succeeded)"
		_label=$(printf '%s\n' "$hdr" | sed -n 's/^Filesystem volume name:[[:space:]]*//p')
		if [ "$_label" = "$EXPECT_ROOTFS_LABEL" ]; then
			ok "$2 volume label = '$EXPECT_ROOTFS_LABEL'"
		else
			bad "$2 volume label = '$_label', expected '$EXPECT_ROOTFS_LABEL' (BR2_TARGET_ROOTFS_EXT2_LABEL)"
		fi
		_features=$(printf '%s\n' "$hdr" | sed -n 's/^Filesystem features:[[:space:]]*//p')
		case " $_features " in
			*" extent "*) ok "$2 has the 'extent' feature -- a real ext4" ;;
			*)  bad "$2 lacks the 'extent' feature -- BR2_TARGET_ROOTFS_EXT2_4 selects ext4, and this is not one" ;;
		esac
		if "$e2fsck_bin" -fn "$1" > "$work/e2fsck.out" 2>&1; then
			ok "$2 is fsck-clean (e2fsck -fn)"
		else
			bad "e2fsck -fn found problems in $2 (exit $?)"
			sed 's/^/    /' "$work/e2fsck.out" >&2
		fi
	else
		bad "$2 is not an ext2/3/4 filesystem (dumpe2fs -h failed)"
	fi
}

# --- the install archive: every file this build made for the card, and no other ------
# want_files: "sha256  name-in-the-archive" of each file, from the build's own output.
want_files() {
	[ ! -f "$ref_dir/rootfs.ext4" ] || printf '%s  linux/linux.img.part\n' "$(sha256sum < "$ref_dir/rootfs.ext4" | cut -d' ' -f1)"
	for _f in de25-main/MiSTer de25-menu/menu.rbf de25-menu/menu.json; do
		[ -f "$ref_dir/$_f" ] && printf '%s  %s\n' "$(sha256sum < "$ref_dir/$_f" | cut -d' ' -f1)" "${_f#*/}"
	done
	for _d in "$ref_dir/de25-cores" "$ref_dir/mister-video-presets"; do
		[ -d "$_d" ] && ( cd "$_d" && find . -type f -exec sha256sum {} + | sed 's#  \./#  #' )
	done
	_w="$repo_root/board/mister/de25nano/wallpapers"
	( cd "$_w" && sha256sum -- *.png | sed 's#  #  wallpapers/#' )
	printf '%s  menu.png\n' "$(sha256sum < "$_w/de25-kun.png" | cut -d' ' -f1)"
	printf '%s  config/MENU.CFG\n' "$({ printf '\002'; head -c 15 /dev/zero; } | sha256sum | cut -d' ' -f1)"
}
if [ "$layout" = ext4 ]; then
	: # no payload: p2 itself is checked below
elif [ -z "$data_start" ]; then
	bad "cannot inspect the payload -- partition $DATA_PART_NUM was not found above"
else
	arc="$work/install.tar.xz"
	p2="$work/linux.img"
	# tar runs this for each file: the data comes on stdin, the name in TAR_FILENAME.
	cat > "$work/member" <<'E'
#!/bin/sh
if [ "$TAR_FILENAME" = linux/linux.img.part ]; then h=$(tee "$P2_IMG" | sha256sum); else h=$(sha256sum); fi
printf '%s  %s\n' "${h%% *}" "$TAR_FILENAME" >> "$GOT"
E
	: > "$work/got"
	rm -f "$work/xz.bad"
	if mt2 "$mcopy_bin" "::/$PAYLOAD_ARCHIVE" "$arc" > "$work/mcopy-arc.out" 2> "$work/arc.err" &&
	   { xz -dc "$arc" 2>> "$work/arc.err" || : > "$work/xz.bad"; } |
		P2_IMG="$p2" GOT="$work/got" tar -xvvf - --numeric-owner --quoting-style=literal --index-file="$work/list" \
			--to-command="sh '$work/member'" 2>> "$work/arc.err" &&
	   [ ! -e "$work/xz.bad" ]; then
		rm -f "$arc"
		ok "p2's $PAYLOAD_ARCHIVE unpacks cleanly"
		if [ -f "$ref_dir/rootfs.ext4" ]; then
			want_files | LC_ALL=C sort > "$work/want"
			LC_ALL=C sort "$work/got" > "$work/got.sorted"
			if cmp -s "$work/want" "$work/got.sorted"; then
				ok "the archive holds this build's $(wc -l < "$work/want" | tr -d ' ') files, byte for byte, and no others"
			else
				bad "the archive's files are not this build's (- build, + archive):"
				diff -U0 "$work/want" "$work/got.sorted" | grep '^[-+][0-9a-f]' | head -n 20 | sed 's/^/    /' >&2
			fi
		else
			bad "no reference rootfs.ext4 at $ref_dir -- cannot prove the archive is this build's"
		fi
		# Only plain files and folders, all 0/0: the listing's first two columns.
		odd=$(grep -v -E '^[-d][rwx-]{9} +0/0 ' "$work/list" || true)
		if [ -z "$odd" ]; then
			ok "the archive holds only files and folders, owned by 0/0"
		else
			bad "the archive holds entries that are no plain file or folder of 0/0:"
			printf '%s\n' "$odd" | head -n 20 | sed 's/^/    + /' >&2
		fi
		# Names: relative, no "..", and only in the places the card has (an allow-list).
		sed -E 's/^[^ ]+ +0\/0 +[0-9]+ [^ ]+ [^ ]+ //' "$work/list" > "$work/names"
		if grep -q -E '^/|(^|/)\.\.(/|$)' "$work/names"; then
			bad "the archive holds an absolute or .. path"
		else
			ok "every name in the archive is relative, without .."
		fi
		arc_extras=$(grep -vxF -e linux/ -e linux/linux.img.part -e MiSTer -e menu.rbf -e menu.json -e menu.png \
				-e config/ -e config/MENU.CFG "$work/names" |
			grep -v -E '^_(Console|Computer|Utility)/([A-Za-z0-9_.-]+\.(rbf|json))?$' |
			grep -v -E '^(Filters|Filters_Audio|Gamma|Shadow_Masks|Presets)/' |
			grep -v -E '^wallpapers/([A-Za-z0-9_.-]+\.png)?$' || true)
		if [ -z "$arc_extras" ]; then
			ok "the archive holds nothing outside its allow-list"
		else
			bad "the archive holds entries outside its allow-list:"
			printf '%s\n' "$arc_extras" | sed 's/^/    + /' >&2
		fi
		if [ "$(tail -n 1 "$work/names")" = linux/linux.img.part ]; then
			ok "linux.img is the archive's last entry"
		else
			bad "linux.img is not the archive's last entry (linux/linux.img.part)"
		fi
		if [ -f "$p2" ]; then
			check_rootfs_ext4 "$p2" "the archive's linux.img"
		else
			bad "the archive holds no linux/linux.img.part -- nothing would boot"
		fi
		rm -f "$p2"
	else
		bad "could not read and unpack $PAYLOAD_ARCHIVE from p2"
		sed 's/^/    /' "$work/arc.err" >&2
	fi
fi

# --- p2: the ext4 card's root, or the exFAT card's setup volume ------------------
if [ -z "$data_start" ]; then
	bad "cannot inspect p2 -- partition $DATA_PART_NUM was not found above"
elif [ "$layout" = ext4 ]; then
	p2="$work/p2.ext4"
	dd if="$img" of="$p2" bs=512 skip="$data_start" count="$data_size" status=none
	ref_rootfs="$ref_dir/rootfs.ext4"
	if [ -f "$ref_rootfs" ] && cmp -s "$p2" "$ref_rootfs"; then
		ok "p2 is byte-identical to $ref_rootfs"
	else
		bad "p2 is not byte-identical to $ref_rootfs -- the card carries a root this build did not produce"
	fi
	check_rootfs_ext4 "$p2" "p2"
	rm -f "$p2"
else
	data_offset=$(( data_start * 512 ))
	if MTOOLS_SKIP_CHECK=1 "$mlabel_bin" -i "${img}@@${data_offset}" -s :: > "$work/mlabel2.out" 2>&1; then
		setup_label=$(sed -n 's/^[[:space:]]*Volume label is[[:space:]]*//p' "$work/mlabel2.out" | head -n1 | sed 's/[[:space:]]*$//')
		if [ "$setup_label" = "$EXPECT_SETUP_LABEL" ]; then
			ok "p2 volume label = '$EXPECT_SETUP_LABEL' (the installer's 'fresh card' test)"
		else
			bad "p2 volume label = '${setup_label:-<none>}', expected '$EXPECT_SETUP_LABEL' -- the installer would treat the card as foreign and skip the install"
		fi
	else
		bad "could not read p2's volume label -- p2 is not a FAT filesystem"
	fi
	if MTOOLS_SKIP_CHECK=1 "$mdir_bin" -i "${img}@@${data_offset}" -b -/ :: > "$work/mdir2.out" 2>&1; then
		# README.txt, the archive, and the menu.rbf that U-Boot reads on the install boot: an allow-list.
		p2_extras=$(tr -d '\r' < "$work/mdir2.out" | sed -e 's#^::##' -e 's#^/##' -e '/^$/d' | LC_ALL=C sort -u |
			grep -vxF -e README.txt -e 'mister-payload/' -e "$PAYLOAD_ARCHIVE" -e "$PAYLOAD_MENU" || true)
		if tr -d '\r' < "$work/mdir2.out" | sed -e 's#^::##' -e 's#^/##' | grep -qxF README.txt; then
			ok "p2 holds README.txt"
		else
			bad "p2 has no README.txt"
		fi
		if [ ! -f "$ref_dir/de25-menu/menu.rbf" ]; then
			note "this build made no menu.rbf: the install boot has no picture"
		elif mt2 "$mcopy_bin" "::/$PAYLOAD_MENU" "$work/menu.rbf" > /dev/null 2>&1 &&
		     cmp -s "$work/menu.rbf" "$ref_dir/de25-menu/menu.rbf"; then
			ok "p2's $PAYLOAD_MENU is this build's menu.rbf (U-Boot's picture on the install boot)"
		else
			bad "p2's $PAYLOAD_MENU is missing or is not this build's menu.rbf"
		fi
		if [ -z "$p2_extras" ]; then
			ok "p2 holds README.txt, the install archive and menu.rbf, nothing else"
		else
			bad "p2 holds entries outside its allow-list:"
			printf '%s\n' "$p2_extras" | sed 's/^/    + /' >&2
		fi
	else
		bad "could not list p2's files"
	fi
fi

if [ "$fail" -eq 0 ]; then
	echo "$prog: all assertions passed"
else
	echo "$prog: CONTRACT VIOLATED" >&2
fi
exit "$fail"
