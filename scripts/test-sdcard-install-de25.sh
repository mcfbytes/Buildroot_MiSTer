#!/usr/bin/env bash
#
# test-sdcard-install-de25.sh — run the DE25-Nano first-boot installer in QEMU on the
# built sdcard-de25.img and check the card it leaves (docs/de25-sdcard.md §3).
#
# Boots `qemu-system-aarch64 -M virt` with the test kernel scripts/test-initramfs.sh
# builds around THIS build's mister-initramfs.cpio, the card as a virtio disk. Every case
# has its own sparse card, and the cases run in parallel:
#   whole    a 64 GiB card, no interruption, discard on
#   cut-*    a power cut at one point of the install, then a boot that must finish it. After the
#            cut the host compares the parked copy with the shipped setup volume, byte for byte
#   small    a card with no room for two copies: refused, nothing changed
#   corrupt  one damaged byte in the install archive: refused, p2 unchanged
#   truncated  the archive cut to a half, then short of its last 4 KiB: refused, p2 unchanged
#   lost     the parked copy damaged after a cut: refused, the flag stays armed
# Each finished card is checked from the host (MBR, p1, flag, fsck.exfat) and from a shell in
# the guest (every file by its SHA-256, the pre-seed, no leftovers and no extras); "whole" also does a normal boot.
# Not the board's kernel, SD controller or U-Boot: the installer's logic, on the real payload.
#
# Usage: scripts/test-sdcard-install-de25.sh [case ...]
# Prereqs: `make de25`, then `scripts/test-initramfs.sh --board de25nano` (builds the
# QEMU kernel this uses); qemu-system-aarch64, sfdisk, mtools, fsck.exfat, cmp.
# Env: DE25_SDCARD_IMG, DE25_INSTALL_TIMEOUT (default 900 s a boot), DE25_TEST_JOBS (default 6).
# shellcheck disable=SC2015  # ok() and bad() always succeed, so A && ok || bad is an if/else
set -euo pipefail

ROOT=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
IMG="${DE25_SDCARD_IMG:-$ROOT/output-de25/images/sdcard-de25.img}"
CPIO="$ROOT/output-de25/images/mister-initramfs.cpio"
FLAG_BIN="$ROOT/output-de25/images/mister-install-flag.bin"
KERNEL="${TEST_INITRAMFS_KBUILD:-$ROOT/work/test-initramfs-de25-kbuild}/arch/arm64/boot/Image"
INSTALL_TIMEOUT="${DE25_INSTALL_TIMEOUT:-900}"
JOBS="${DE25_TEST_JOBS:-6}"
WORK="$ROOT/work/test-sdcard-install-de25"
ARCHIVE=mister-payload/install.tar.xz
CMDLINE="console=ttyAMA0,115200 root=/dev/vda2 loop=linux/linux.img ro rootwait mem=479M"
ROOTFS="$ROOT/output-de25/images/rootfs.ext4"
ALL="whole cut-parking cut-parked cut-grown cut-format cut-formatted cut-unpack cut-image cut-tail small corrupt truncated lost"

log()  { printf '[de25-install] %s\n' "$*"; }
die()  { printf 'test-sdcard-install-de25.sh: FATAL: %s\n' "$*" >&2; exit 2; }
# ok/bad write to stdout, which each case redirects to its own result file.
ok()   { printf 'ok   %s\n' "$*"; }
bad()  { printf 'FAIL %s\n' "$*"; }
need()  { grep -qF -- "$2" "$1" && ok "$3" || bad "$3 (no '$2' in ${1#"$ROOT"/})"; }
lacks() { grep -qF -- "$2" "$1" && bad "$3 ('$2' in ${1#"$ROOT"/})" || ok "$3"; }

for t in qemu-system-aarch64 sfdisk mcopy mdir fsck.exfat cmp timeout; do
	command -v "$t" >/dev/null 2>&1 || die "'$t' not found"
done
[ -f "$IMG" ] || die "no $IMG -- run 'make de25'"
[ -f "$FLAG_BIN" ] || die "no $FLAG_BIN -- run 'make de25'"
[ -f "$KERNEL" ] || die "no QEMU kernel at $KERNEL -- run 'scripts/test-initramfs.sh --board de25nano'"
[ "$KERNEL" -nt "$CPIO" ] ||
	die "$KERNEL is older than $CPIO, so it embeds a stale stage 1 -- re-run scripts/test-initramfs.sh --board de25nano"

# part CARD N FIELD -- start/size/type of MBR entry N, from sfdisk -d.
part() {
	sfdisk -d "$1" 2>/dev/null | grep -E "^[^ ]+$2 *:" | sed -n "s/.*$3= *\([^, ]*\).*/\1/p"
}
sectors() { dd if="$1" bs=512 skip="$2" count="$3" iflag=fullblock status=none; }
start_qemu() {  # start_qemu CARD LOG [args...] -- in the background; sets qpid
	local card=$1 logf=$2; shift 2
	timeout -k 10 "$INSTALL_TIMEOUT" qemu-system-aarch64 -M virt -cpu cortex-a76 -m 512 \
		-nographic -no-reboot -kernel "$KERNEL" \
		-drive file="$card",format=raw,if=none,id=sd0,discard="${DISCARD:-unmap}" \
		-device virtio-blk-device,drive=sd0,discard="$([ "${DISCARD:-unmap}" = unmap ] && echo on || echo off)" \
		"$@" > "$logf" 2>&1 <&0 &   # <&0: a background job's stdin is /dev/null otherwise
	qpid=$!
}
kill_qemu() {  # kill_qemu CARD -- the power cut
	pkill -KILL -f "file=$1," 2>/dev/null || true
	wait "$qpid" 2>/dev/null || true
	while pgrep -f "file=$1," >/dev/null; do sleep 0.2; done  # it holds the image's lock until it exits
}
run_to_end() { start_qemu "$1" "$2" -append "$CMDLINE" < /dev/null; wait "$qpid" 2>/dev/null || true; }
run_until() {  # run_until CARD LOG PATTERN DELAY -- cut the power DELAY s after PATTERN is logged
	local size         # or, with DELAY = +MIB, once that much more is on the card
	start_qemu "$1" "$2" -append "$CMDLINE" < /dev/null
	while kill -0 "$qpid" 2>/dev/null; do
		grep -qF -- "$3" "$2" 2>/dev/null && break
		sleep 0.1
	done
	case "$4" in
	+*)	size=$(( $(stat -c %b "$1") + ${4#+} * 2048 ))
		while kill -0 "$qpid" 2>/dev/null && [ "$(stat -c %b "$1")" -lt "$size" ]; do sleep 0.1; done ;;
	*)	sleep "$4" ;;
	esac
	kill_qemu "$1"
}

p1_start=$(part "$IMG" 1 start); p1_size=$(part "$IMG" 1 size)
p2_start=$(part "$IMG" 2 start); fat_size=$(part "$IMG" 2 size)

make_card() {  # make_card CARD SIZE -- the shipped image on a card of SIZE, with pre-seed files
	truncate -s "$2" "$1"
	dd if="$IMG" of="$1" bs=4M conv=notrunc,sparse status=none
	MTOOLS_SKIP_CHECK=1 mcopy -s -i "$1@@$((p2_start * 512))" "$WORK"/preseed/* ::
	sectors "$1" "$p2_start" "$fat_size" | sha256sum | cut -d' ' -f1 > "$1.fat"
}
park_lba() { echo $(( $(stat -c %s "$1") / 512 / 2048 * 2048 - 2048 - fat_size )); }
flag_armed() {
	[ "$(part "$1" 3 type)" = da ] && sectors "$1" 1024 1 | cmp -s - "$FLAG_BIN"
}
p1_same() {
	cmp -s <(sectors "$IMG" "$p1_start" "$p1_size") <(sectors "$1" "$p1_start" "$p1_size") &&
		ok "p1 is byte-identical to the shipped image's" || bad "p1 differs from the shipped image's"
}

check_card() {  # check_card CARD DIR -- a finished install, from the host and from a guest shell
	local card=$1 d=$2 n fifo fifo_fd
	n=$(( $(stat -c %s "$card") / 512 ))
	[ "$(part "$card" 1 type)" = 1c ] && [ "$(part "$card" 1 start)" = "$p1_start" ] &&
		[ "$(part "$card" 1 size)" = "$p1_size" ] && sfdisk -d "$card" | grep -E '^[^ ]+1 *:' | grep -q bootable &&
		ok "entry 1 is unchanged (0x1c, bootable, same start and size)" || bad "entry 1 changed"
	[ "$(part "$card" 2 type)" = 7 ] && [ "$(part "$card" 2 start)" = "$p2_start" ] &&
		[ "$(part "$card" 2 size)" = $((n - p2_start)) ] &&
		ok "entry 2 is 0x07 to the end of the card: no space is lost" ||
		bad "entry 2 is $(part "$card" 2 type)/$(part "$card" 2 start)/$(part "$card" 2 size)"
	[ -z "$(part "$card" 3 type)" ] && ok "entry 3 (the flag) is gone" || bad "entry 3 is still in the MBR"
	sectors "$card" 1024 1 | cmp -s - <(head -c 512 /dev/zero) && ok "the flag sector is spent" || bad "the flag sector is not zero"
	p1_same "$card"
	sectors "$card" $((n / 2048 * 2048 - 2048)) 1 | grep -qa MISTER-DE25-PARK && bad "the park record is still there" ||
		ok "the park record is gone"
	dd if="$card" of="$d/p2.img" bs=4M iflag=skip_bytes skip=$((p2_start * 512)) conv=sparse status=none
	fsck.exfat -n "$d/p2.img" > "$d/fsck.log" 2>&1 && ok "p2 is a clean exFAT (fsck.exfat -n)" ||
		{ bad "fsck.exfat -n on p2 failed"; sed 's/^/    /' "$d/fsck.log"; }
	[ "$(blkid -p -o value -s LABEL "$d/p2.img" 2>/dev/null)" = MiSTer_Data ] &&
		ok "p2 is labelled MiSTer_Data" || bad "p2 is not labelled MiSTer_Data"
	rm -f "$d/p2.img"

	# stdin is a FIFO held open: EOF on the console would end ash, and PID 1 with it.
	fifo="$d/console.fifo"; mkfifo "$fifo"
	exec {fifo_fd}<>"$fifo"   # both ways: opening one end alone waits for the other
	start_qemu "$card" "$d/shell.log" \
		-drive file="$ROOTFS",format=raw,if=none,id=ref,readonly=on -device virtio-blk-device,drive=ref \
		-append "console=ttyAMA0,115200 rdinit=/bin/sh" < "$fifo"
	for _ in $(seq 1 120); do grep -q 'BusyBox.*built-in shell' "$d/shell.log" 2>/dev/null && break; sleep 1; done
	sleep 1
	# shellcheck disable=SC2016  # guest script text: the guest expands it
	printf '%s\n' \
		'mount -t proc proc /proc; mount -t sysfs sysfs /sys; mount -t devtmpfs devtmpfs /dev' \
		'i=0; while [ ! -b /dev/vda2 ] && [ ! -b /dev/vdb2 ] && [ "$i" -lt 20 ]; do sleep 1; i=$((i + 1)); done' \
		'c=vda; r=vdb; [ -b /dev/vdb2 ] && { c=vdb; r=vda; }' \
		'mkdir -p /m1 /m2; mount -t vfat -o ro /dev/${c}1 /m1; mount -t exfat -o ro /dev/${c}2 /m2' \
		'cmp /dev/$r /m2/linux/linux.img && echo CHECK-IMG-SAME' \
		'cmp /m1/Image /m2/linux/Image && cmp /m1/socfpga_agilex5_de25nano.dtb /m2/linux/socfpga_agilex5_de25nano.dtb && echo CHECK-KERNEL-SAME' \
		'[ -e /m2/mister-payload ] || echo CHECK-NO-PAYLOAD' \
		'cat /m2/linux/wpa_supplicant.conf' \
		'[ -e /m2/linux/.mister-install-in-progress ] || echo CHECK-NO-TOKEN' \
		'sums() { for f in "$1"/* "$1"/.[!.]*; do if [ -d "$f" ]; then sums "$f"; elif [ -f "$f" ]; then case "$f" in /m2/linux/linux.img|/m2/linux/Image|/m2/linux/*.dtb) echo "CHECK-HAS $f" ;; *) sha256sum "$f" ;; esac; fi; done; }' \
		'sums /m2' \
		'echo CHECK-DONE' >&"$fifo_fd"
	for _ in $(seq 1 600); do grep -q '^CHECK-DONE' "$d/shell.log" 2>/dev/null && break; sleep 1; done
	exec {fifo_fd}>&-
	kill_qemu "$card"; rm -f "$fifo"
	need "$d/shell.log" 'CHECK-IMG-SAME' "linux/linux.img equals this build's rootfs.ext4"
	need "$d/shell.log" 'CHECK-KERNEL-SAME' "linux/Image and the DTB equal p1's (what U-Boot boots from now on)"
	need "$d/shell.log" 'CHECK-NO-PAYLOAD' "mister-payload/ is gone from p2"
	need "$d/shell.log" 'ssid="mister-test"' "the pre-seeded wpa_supplicant.conf landed in linux/"
	need "$d/shell.log" 'CHECK-NO-TOKEN' "the in-progress token is gone"
	# linux/u-boot.txt is the random MAC: QEMU has no chip ID.
	tr -d '\r' < "$d/shell.log" | sed -n 's#^\([0-9a-f]\{64\}\)  /m2/#\1  #p' | grep -v '  linux/u-boot\.txt$' | sort > "$d/sums.got"
	cmp -s "$WORK/sums.want" "$d/sums.got" && ok "all $(wc -l < "$WORK/sums.want") other files equal the build's and the pre-seed, and there are no more" ||
		{ bad "installed files differ from the build's"; diff "$WORK/sums.want" "$d/sums.got" | head -5 || true; }
}

cut_case() {  # cut_case NAME PATTERN DELAY STATE PARKED -- cut, look at the card, finish it
	local d="$WORK/$1" card="$WORK/$1/card.img" sum
	make_card "$card" 4G
	run_until "$card" "$d/cut.log" "$2" "$3"
	need "$d/cut.log" 'card state: fresh' "the installer saw a fresh card"
	need "$d/cut.log" "$2" "reached the cut"
	lacks "$d/cut.log" 'rebooting into MiSTer' "the cut came before the end"
	flag_armed "$card" && ok "after the cut the flag is still armed" || bad "after the cut the flag is not armed"
	if [ "$5" = parked ]; then
		sum=$(sectors "$card" "$(park_lba "$card")" "$fat_size" | sha256sum | cut -d' ' -f1)
		[ "$sum" = "$(cat "$card.fat")" ] && ok "after the cut the parked copy equals the setup volume, all $((fat_size / 2048)) MiB" ||
			bad "after the cut the parked copy differs from the setup volume"
	fi
	run_to_end "$card" "$d/finish.log"
	grep -qE "card state: ($4) " "$d/finish.log" && ok "the next boot saw: $(grep -oE 'card state: [a-z]+' "$d/finish.log")" ||
		bad "the next boot saw '$(grep -oE 'card state: [a-z]+' "$d/finish.log")', not $4"
	need "$d/finish.log" 'rebooting into MiSTer' "the next boot finished the install"
	lacks "$d/finish.log" 'INSTALLER: FAILED' "no installer failure banner"
	check_card "$card" "$d"
}

refused() {  # refused DIR CARD TEXT -- the last boot ended in the rescue banner with TEXT
	need "$1/run.log" 'INSTALLER: FAILED' "the installer refused"
	need "$1/run.log" "$3" "and said why"
	flag_armed "$2" && ok "the flag is still armed" || bad "the flag is not armed"
	p1_same "$2"
}
p2_untouched() {
	[ "$(sectors "$1" "$p2_start" "$fat_size" | sha256sum | cut -d' ' -f1)" = "$(cat "$1.fat")" ] &&
		[ "$(part "$1" 2 size)" = "$fat_size" ] && ok "p2 is unchanged" || bad "p2 changed"
}

run_case() {
	local d="$WORK/$1" card="$WORK/$1/card.img" off
	mkdir -p "$d"
	case "$1" in
	whole)
		make_card "$card" 64G
		run_to_end "$card" "$d/install.log"
		need "$d/install.log" 'payload parked and verified' "the files were parked at the end of the card"
		need "$d/install.log" 'the parked files are intact after the format' "the installer proved them after the format"
		need "$d/install.log" 'trim: done' "the free space was discarded at the end"
		need "$d/install.log" 'rebooting into MiSTer' "the install finished"
		lacks "$d/install.log" 'INSTALLER: FAILED' "no installer failure banner"
		sectors "$card" "$(park_lba "$card")" "$fat_size" | cmp -s - <(head -c $((fat_size * 512)) /dev/zero) &&
			ok "the parked copy was discarded: its space is free" || bad "the parked copy is still on the card"
		check_card "$card" "$d"
		start_qemu "$card" "$d/boot.log" -append "$CMDLINE" < /dev/null
		for _ in $(seq 1 180); do grep -q 'switching root' "$d/boot.log" 2>/dev/null && break; sleep 1; done
		sleep 1; kill_qemu "$card"
		lacks "$d/boot.log" '[installer]' "normal boot: the installer did not run"
		need "$d/boot.log" '/media/fat = /dev/vda2 (exfat)' "normal boot: /media/fat is p2"
		need "$d/boot.log" 'switching root' "normal boot: stage 1 loop-mounted linux.img and switched root" ;;
	cut-parking)   cut_case "$1" "parking the installer's files" 1 fresh no ;;
	cut-parked)    cut_case "$1" 'payload parked and verified' 0 'fresh|parked' parked ;;
	cut-grown)     cut_case "$1" 'sectors, to the end of the card' 0 parked parked ;;
	cut-format)    cut_case "$1" 'formatting exFAT' 0.1 parked parked ;;
	cut-formatted) cut_case "$1" 'intact after the format' 0 parked parked ;;
	# The archive holds the small files, then the cores, then linux.img.
	cut-unpack)    cut_case "$1" 'unpacking the files' "+$((before_img_mib / 2))" parked parked
		lacks "$d/cut.log" 'all files are unpacked' "the cut came in the middle of the cores" ;;
	cut-image)     DISCARD=ignore cut_case "$1" 'unpacking the files' "+$((before_img_mib + 100))" parked parked
		lacks "$d/cut.log" 'all files are unpacked' "the cut came in the middle of linux.img"
		need "$d/finish.log" 'trim: skipped' "a card without discard skips the trim" ;;
	# The tail is short: the cut may land before or after the token goes.
	cut-tail)      cut_case "$1" 'pre-seed applied: wpa_supplicant.conf' 0 'parked|finish' no ;;
	small)
		make_card "$card" $(( (p2_start + 2 * fat_size) / 2048 + 64 ))M
		run_until "$card" "$d/run.log" 'INSTALLER: FAILED' 2
		refused "$d" "$card" 'this card is too small'; p2_untouched "$card" ;;
	corrupt)
		make_card "$card" 4G
		# The middle of the archive: find 64 of its bytes in the volume and invert the first.
		MTOOLS_SKIP_CHECK=1 mcopy -n -i "$card@@$((p2_start * 512))" "::$ARCHIVE" "$d/a.xz"
		off=$(python3 -I - "$card" $((p2_start * 512)) $((fat_size * 512)) "$d/a.xz" <<'E'
import mmap, sys
card, start, size, xz = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), open(sys.argv[4], 'rb').read()
with open(card, 'r+b') as f:
    m = mmap.mmap(f.fileno(), start + size)
    i = m.find(xz[len(xz) // 2:len(xz) // 2 + 64], start)
    if i >= 0:
        m[i] ^= 0xFF
    print(i)
E
)
		rm -f "$d/a.xz"; [ "$off" -gt 0 ] && ok "damaged one byte of the archive" || bad "the archive was not found in the volume"
		sectors "$card" "$p2_start" "$fat_size" | sha256sum | cut -d' ' -f1 > "$card.fat"
		run_until "$card" "$d/run.log" 'INSTALLER: FAILED' 2
		refused "$d" "$card" 'install.tar.xz is corrupt'; p2_untouched "$card" ;;
	truncated)
		for cut in half tail; do
			make_card "$card" 4G
			MTOOLS_SKIP_CHECK=1 mcopy -n -i "$card@@$((p2_start * 512))" "::$ARCHIVE" "$d/a.xz"
			if [ "$cut" = half ]; then truncate -s $(( $(stat -c %s "$d/a.xz") / 2 )) "$d/a.xz"; else truncate -s -4096 "$d/a.xz"; fi
			MTOOLS_SKIP_CHECK=1 mcopy -o -i "$card@@$((p2_start * 512))" "$d/a.xz" "::$ARCHIVE" &&
				ok "$cut: the archive is $(stat -c %s "$d/a.xz") bytes now" || bad "$cut: could not shorten the archive"
			sectors "$card" "$p2_start" "$fat_size" | sha256sum | cut -d' ' -f1 > "$card.fat"
			run_until "$card" "$d/run.log" 'INSTALLER: FAILED' 2
			refused "$d" "$card" 'install.tar.xz is corrupt'; p2_untouched "$card"
			mv "$d/run.log" "$d/run-$cut.log"; rm -f "$card" "$d/a.xz"
		done ;;
	lost)
		make_card "$card" 4G
		run_until "$card" "$d/cut.log" 'intact after the format' 1
		printf 'damage' | dd of="$card" bs=512 seek=$(( $(park_lba "$card") + fat_size / 4 )) conv=notrunc status=none
		run_until "$card" "$d/run.log" 'INSTALLER: FAILED' 2
		refused "$d" "$card" "the installer's files at the end of the card are damaged" ;;
	*) bad "unknown case $1" ;;
	esac
	rm -f "$card"
	printf 'END\n'
}

cases="${*:-$ALL}"
rm -rf "$WORK"; mkdir -p "$WORK"
mkdir -p "$WORK/preseed/Scripts" "$WORK/preseed/config"
printf 'ssid="mister-test"\n' > "$WORK/preseed/wpa_supplicant.conf"
printf 'echo mine\n' > "$WORK/preseed/Scripts/My Script, 1.sh"
printf 'my own MENU.CFG\n' > "$WORK/preseed/config/MENU.CFG"   # wins over the build's
IMAGES="$ROOT/output-de25/images"
( cd "$IMAGES" && sha256sum de25-main/MiSTer de25-menu/menu.rbf de25-menu/menu.json | sed 's#  de25-[a-z]*/#  #'
  sha256sum < "$ROOT/board/mister/de25nano/wallpapers/de25-kun.png" | sed 's/-$/menu.png/'
  cd "$ROOT/board/mister/de25nano/wallpapers" && sha256sum -- *.png | sed 's#  #  wallpapers/#'
  cd "$WORK/preseed" && sha256sum Scripts/* config/* && sha256sum wpa_supplicant.conf | sed 's#  #  linux/#'
  for t in de25-cores mister-video-presets; do
	cd "$IMAGES/$t" && find . -type f -exec sha256sum {} + | sed 's#  \./#  #'
  done ) | sort > "$WORK/sums.want"
# What the archive holds before linux.img, in MiB.
before_img_mib=$(( $(cd "$IMAGES" && du -cbL de25-main de25-menu de25-cores mister-video-presets | tail -n 1 | cut -f1) / 1048576 ))
log "cases: $cases ($JOBS at a time)"
for c in $cases; do
	while [ "$(jobs -rp | wc -l)" -ge "$JOBS" ]; do wait -n || true; done
	( set +e; run_case "$c" ) > "$WORK/$c.result" 2>&1 &
done
wait
fail=0
for c in $cases; do
	if grep -q '^END$' "$WORK/$c.result" && ! grep -q '^FAIL' "$WORK/$c.result"; then
		log "PASS $c ($(grep -c '^ok ' "$WORK/$c.result") checks)"
	else
		log "FAIL $c"; grep -v '^ok \|^END$' "$WORK/$c.result" || true; fail=1
	fi
done
[ "$fail" -eq 0 ] && log "PASS (logs in ${WORK#"$ROOT"/})" || log "FAIL (logs in ${WORK#"$ROOT"/})"
exit "$fail"
