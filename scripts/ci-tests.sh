#!/usr/bin/env bash
#
# ci-tests.sh — CI-runnable, non-hardware parity test suite (P3.12).
#
# Consolidates, into ONE command:
#   - the existing image-contract scripts (check-zimage-dtb.sh, check-linux-img.sh,
#     check-size-budget.sh) -- called, not reimplemented;
#   - the Makefile's structural initramfs checks (check-initramfs, initramfs-verify);
#   - the full P1.12 QEMU boot test of the initramfs /init (scripts/test-initramfs.sh);
#   - a P2.2/P2.8-style stock-`MiSTer`-binary ABI smoke, run under qemu-user against
#     the built rootfs (the dynamic-link-resolves-clean check and the
#     dies-at-FPGA-access-not-earlier whitelist -- docs/abi-contract.md §2.4/§2.5,
#     A-10/A-22). NOTE: this is a *lightweight* interim of just those two qemu-user
#     gates. The full ABI/loader checklist (docs/abi-contract.md §13.1) now lives in
#     its own deliverable, scripts/check-abi.sh (P2.2), which build.yml runs
#     alongside this suite. The overlap on A-10/A-22 is deliberate: they are the two
#     highest-value checks and cheap enough to assert in both places.
#   - per-service / per-artifact parity checks harvested from each Phase 3 parity
#     doc's "verify-in-build" checklist, asserted against the built
#     output/images/rootfs.tar (the actual shipped artifact) and, where a binary
#     must run, qemu-user against output/target as the sysroot.
#
# Usage: scripts/ci-tests.sh [build-dir]
#   build-dir defaults to "output" (repo-root-relative). The image-contract
#   scripts and the artifact checks honor an override; scripts/test-initramfs.sh
#   reads the stage-1 cpio from the fixed output/images/ path (the package
#   installs it there).
#
# Output: one PASS/FAIL/SKIP line per check (grouped by phase/subsystem), full
# detail from called scripts shown inline, then a summary. SKIP never fails the
# suite; any FAIL does.
#
# The run is long (thousands of lines once the called scripts' own output is in
# there), so the LAST thing printed is a self-contained digest, in this order:
#
#     SKIPPED (n)   -- checks that did NOT run, with why. A skip is not a pass.
#     FAILURES (n)  -- every failure, with its reason. Omitted when there are none.
#     RESULT: PASS|FAIL
#
# So `scripts/ci-tests.sh | tail -n 30` tells you what broke and why, without
# scrolling or grepping -- which is the whole point: the previous version printed
# the failure ONLY at the moment it happened (on stderr, buried mid-run) and the
# end-of-run summary was a flat 46-line PASS/FAIL list, so a `tail` showed the
# counts and named nothing. An intermittent failure was seen but not identifiable.
# Under GitHub Actions each failure is additionally emitted as a ::error::
# annotation, so it shows up in the run UI rather than only in the raw log.
#
# Exit: 0 = every check PASSed or SKIPped. 1 = at least one FAIL. 2 = usage error.
#
# Env overrides (all optional):
#   CI_TESTS_SKIP_QEMU_SYSTEM=1   skip scripts/test-initramfs.sh (the slow one --
#                                 builds/reuses a whole QEMU test kernel and boots
#                                 it 6 times; everything else in this suite is fast)
#   CI_TESTS_LOG=<path>           where to write the machine-readable result list
#                                 (default: <build-dir>/ci-tests-results.txt). Best
#                                 -effort: if the path is not writable the run still
#                                 passes. Upload this as a CI artifact.
#   STOCK_UBOOT_IMG=<path>        a local stock uboot.img (docs/uboot-tasks.md U5):
#                                 when this exists, the U-Boot section runs the
#                                 FULL check-uboot-parity.sh/check-uboot-handoff.sh
#                                 comparison against it; otherwise it runs their
#                                 offline (structural-only / built-SPL-only)
#                                 subset and the full comparison is left to
#                                 .github/workflows/release.yml, which already
#                                 has the blob on every tagged release. Default,
#                                 same as scripts/test-uboot-parity.sh's:
#                                 <repo-root>/output-sdcard-stage/mister-payload/
#                                 linux/uboot.img (scripts/fetch-sdcard-payload.sh's
#                                 product path).

set -u
# Deliberately not -e: this script's entire job is "run every check, keep going,
# report the full picture" -- exactly test-initramfs.sh's own stated rationale.

prog=${0##*/}
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/.." && pwd)"

BUILD_DIR_ARG="${1:-output}"
case "$BUILD_DIR_ARG" in
	/*) BUILD_DIR="$BUILD_DIR_ARG" ;;
	*)  BUILD_DIR="$ROOT/$BUILD_DIR_ARG" ;;
esac

IMAGES="$BUILD_DIR/images"
TARGET="$BUILD_DIR/target"
HOST_SBIN="$BUILD_DIR/host/sbin"
ROOTFS_TAR="$IMAGES/rootfs.tar"
ZIMAGE_DTB="$IMAGES/zImage_dtb"
LINUX_IMG="$IMAGES/linux.img"
# The MAIN kernel's version. Every module/vermagic check below scopes to
# usr/lib/modules/$KVER/ on purpose: since ADR 0021's 2026-07-18 amendment the
# rootfs may also carry kernel-VARIANT trees (e.g. the RT beta's 7.2.0 — that
# example read "7.2.0-rc3*" until the pin reached 7.2 final on 2026-08-17; it
# is illustrative either way, nothing here globs on it,
# built by package/linux-rt in the same tree), and those are deliberately out of
# scope here — their depmod health is asserted by check-abi.sh A-25 (every
# tree), and their presence in CI by build.yml's merged-kver assert. Do not
# "fix" these checks to glob across all trees; they would then pass on the
# variant tree while the main one regressed.
#
# DERIVED, never hardcoded. This was literally `KVER=6.18.38` until 2026-07-19,
# and it drifted the moment the kernel moved to 6.18.39: every module check
# below started looking in usr/lib/modules/6.18.38/, found nothing, and
# reported six failures that all read like the kernel-module packages had gone
# stale ("a kernel bump needs 'make <pkg>-dirclean'") when in fact the build was
# fine and only this constant was wrong. A hardcoded version here does not fail
# safe -- it fails *misleadingly*, pointing the reader at the wrong subsystem.
#
# Read the DE10 board fragment specifically, which is what the scoping note
# above is about: configs/mister_rt.fragment overrides this symbol for the RT
# variant; the kernel-only stack shares this very fragment with the image
# (configs/fragments/stacks.mk), so there is no lockstep copy to worry about.
#
# Anchored to ^ and taking the last match on purpose: a comment quoting the
# symbol verbatim would otherwise match too -- the exact bug fixed in the
# hash-sync workflow (#42).
KVER=$(sed -n 's/^BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE="\([^"]*\)".*$/\1/p' \
	"$ROOT/configs/mister_de10nano_defconfig" | tail -1)
if [ -z "$KVER" ]; then
	echo "FATAL: could not read BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE from" >&2
	echo "       $ROOT/configs/mister_de10nano_defconfig" >&2
	exit 1
fi

# ---------------------------------------------------------------- reporting
PASS_COUNT=0
FAIL_COUNT=0
SKIP_COUNT=0
declare -a SUMMARY=()

# Why these two exist, and not just SUMMARY: a failing run buries its one FAIL
# line among ~45 PASS lines, and the end-of-run summary reprinted the same flat
# list -- so `tail` landed on the counts and showed WHICH checks failed nowhere.
# (That is not hypothetical; it is exactly how an intermittent failure was seen
# but not identified.) These hold the failures and skips, with their reason text,
# so the end of the run can reprint just those. Element format: "name<TAB>reason".
declare -a FAILED=()
declare -a SKIPPED=()

section() {
	printf '\n=== %s ===\n' "$*"
}

pass() {
	printf 'PASS  %s\n' "$1"
	SUMMARY+=("PASS  $1")
	PASS_COUNT=$((PASS_COUNT + 1))
}

fail() {
	# stderr, so a failure is still visible when stdout is redirected away --
	# but it is ALSO recorded in FAILED and reprinted to stdout at the end, so
	# that a plain `... | tail` (stdout only) can never miss it.
	printf 'FAIL  %s\n' "$1" >&2
	[ -n "${2:-}" ] && printf '      %s\n' "$2" >&2
	SUMMARY+=("FAIL  $1")
	FAILED+=("$1"$'\t'"${2:-}")
	FAIL_COUNT=$((FAIL_COUNT + 1))
}

skip() {
	printf 'SKIP  %s -- %s\n' "$1" "$2"
	SUMMARY+=("SKIP  $1 -- $2")
	SKIPPED+=("$1"$'\t'"$2")
	SKIP_COUNT=$((SKIP_COUNT + 1))
}

note() { printf '  %s\n' "$*"; }

# Run an external check-*.sh (or similar) command, show its output, then convert
# its exit code to one summary line. Reuses the script's own PASS/FAIL logic --
# does NOT re-derive it.
run_script() {
	local name=$1; shift
	printf -- '--- %s: %s ---\n' "$name" "$*"
	if "$@"; then
		pass "$name"
	else
		fail "$name" "'$*' exited nonzero -- see output above"
	fi
}

have() { command -v "$1" >/dev/null 2>&1; }

# require_present PATH LABEL -- PASS if PATH is in rootfs.tar, else FAIL.
require_present() {
	if tar_has "$1"; then
		pass "$2 present"
	else
		fail "$2 present" "$1 not in rootfs.tar"
	fi
}

# require_absent PATH LABEL [WHY] -- PASS if PATH is NOT in rootfs.tar, else FAIL.
# The mirror of require_present, for the deliberate-exclusion gates: a package
# whose upstream default installs more than we want (ADR 0022's client-only
# nfs-utils being the case in hand) regains the extra binaries silently on any
# option or version bump, and nothing else in the build would complain.
require_absent() {
	if tar_has "$1"; then
		fail "$2 absent" "$1 IS in rootfs.tar${3:+ -- $3}"
	else
		pass "$2 absent"
	fi
}

# not_busybox_symlink PATH LABEL -- PASS if PATH is present in rootfs.tar AND
# is not a symlink into busybox, else FAIL. For the T5 "two packages install
# the same path, BusyBox must not be the one that won" regression guard
# (board/mister/de10nano/busybox.fragment): a collision that quietly resolves
# back to the BusyBox stub -- e.g. a future edit re-enables the applet without
# noticing a real package already owns that path -- is silent at build time
# (last install just wins) and would otherwise only surface as a user running
# a crippled lsof/lsusb/mkdosfs/chvt/openvt at runtime. require_present alone
# does not catch that (both providers satisfy "present"), so this checks what
# provided it.
not_busybox_symlink() {
	local path="$1" label="$2" line
	if ! tar_has "$path"; then
		fail "$label is the real package, not BusyBox" "$path not in rootfs.tar at all"
		return
	fi
	line=$(tar tvf "$ROOTFS_TAR" -- "./$path" 2>/dev/null | head -1)
	case "$line" in
	*'-> '*busybox*)
		fail "$label is the real package, not BusyBox" "still a busybox symlink: $line" ;;
	*)
		pass "$label is the real package, not BusyBox" ;;
	esac
}

# ---------------------------------------------------------------- prereqs
[ -f "$ROOTFS_TAR" ] || { echo "$prog: no $ROOTFS_TAR -- run a build first (or pass the build dir as \$1)." >&2; exit 2; }

TAR_LIST="$(mktemp "${TMPDIR:-/tmp}/ci-tests-tarlist.XXXXXX")"
WORKDIR="$(mktemp -d "${TMPDIR:-/tmp}/ci-tests-work.XXXXXX")"
# shellcheck disable=SC2329 # invoked indirectly via `trap cleanup EXIT` below
cleanup() { rm -f "$TAR_LIST"; rm -rf "$WORKDIR"; }
trap cleanup EXIT
tar tf "$ROOTFS_TAR" > "$TAR_LIST"

# tar_has PATH -- PATH without leading "./"; true if that exact entry (file,
# dir, or symlink -- tar tf lists all of them by name regardless of type) is
# in the built rootfs.tar.
tar_has() { grep -qxF "./$1" "$TAR_LIST"; }

# tar_size PATH -- prints the byte size tar recorded for PATH (0 for dirs/symlinks).
tar_size() {
	tar tvf "$ROOTFS_TAR" -- "./$1" 2>/dev/null | awk '{print $3; exit}'
}

QEMU_ARM=""
have qemu-arm && QEMU_ARM=qemu-arm
qemu_target() {
	# Run a target-ARM binary from $TARGET against $TARGET as its own sysroot.
	"$QEMU_ARM" -L "$TARGET" "$@"
}

echo "$prog: build dir = $BUILD_DIR"
echo "$prog: rootfs.tar = $ROOTFS_TAR ($(wc -c <"$ROOTFS_TAR" | tr -d ' ') bytes, $(wc -l <"$TAR_LIST" | tr -d ' ') entries)"
[ -n "$QEMU_ARM" ] && echo "$prog: qemu-arm = $(command -v qemu-arm) ($(qemu-arm --version 2>&1 | head -1))" \
	|| echo "$prog: qemu-arm NOT FOUND -- qemu-user checks will SKIP"

# =============================================================================
section "Image contracts (A3 / A9 / ADR 0015 / size budget)"
# =============================================================================

run_script "check-zimage-dtb.sh"  "$ROOT/scripts/check-zimage-dtb.sh" "$ZIMAGE_DTB"
run_script "check-linux-img.sh"   "$ROOT/scripts/check-linux-img.sh"  "$LINUX_IMG" "$HOST_SBIN"
run_script "check-size-budget.sh" "$ROOT/scripts/check-size-budget.sh" "$LINUX_IMG" "$HOST_SBIN"

# =============================================================================
section "Initramfs (P1.10-P1.12, A7)"
# =============================================================================

# Since ADR 0030 the cpio is package/mister-initramfs (images/mister-initramfs.cpio)
# and the kernel embeds it through linux/linux-ext-mister-initramfs.mk, which
# fails the kernel's kconfig-fixup if the cpio is absent. What is left to assert
# here is the ARTIFACT: the built kernel config really names that cpio (I1/I2),
# and the cpio is the one next to it. verify.sh's applet/structure checks ran
# inside the package build and failed it if anything was wrong.
INITRAMFS_CPIO="$BUILD_DIR/images/mister-initramfs.cpio"
printf -- '--- initramfs embedding (kernel .config: CONFIG_BLK_DEV_INITRD=y, CONFIG_INITRAMFS_SOURCE=images/mister-initramfs.cpio) ---\n'
# The main kernel tree, uniqueness-guarded like every other kernel-tree glob
# in this suite (linux-[0-9]* excludes linux-firmware-*/linux-headers-*).
_ir_kc=("$BUILD_DIR"/build/linux-[0-9]*/.config)
KCFG="${_ir_kc[0]}"
if [ "${#_ir_kc[@]}" -ne 1 ] || [ ! -f "$KCFG" ]; then
	fail "initramfs embedding" "expected exactly one $BUILD_DIR/build/linux-[0-9]*/.config, found ${#_ir_kc[@]}"
elif [ ! -f "$INITRAMFS_CPIO" ]; then
	fail "initramfs embedding" "no $INITRAMFS_CPIO -- package/mister-initramfs did not build"
elif ! grep -qx 'CONFIG_BLK_DEV_INITRD=y' "$KCFG"; then
	fail "initramfs embedding" "CONFIG_BLK_DEV_INITRD is not y in $KCFG"
elif ! grep -q "^CONFIG_INITRAMFS_SOURCE=\".*/mister-initramfs.cpio\"" "$KCFG"; then
	fail "initramfs embedding" "CONFIG_INITRAMFS_SOURCE in $KCFG does not name mister-initramfs.cpio: $(grep '^CONFIG_INITRAMFS_SOURCE=' "$KCFG" || echo '(unset -- the kernel has NO initramfs and will panic on the FAT root)')"
else
	pass "initramfs embedding ($(grep '^CONFIG_INITRAMFS_SOURCE=' "$KCFG"), cpio $(stat -c %s "$INITRAMFS_CPIO") bytes)"
fi

if [ "${CI_TESTS_SKIP_QEMU_SYSTEM:-0}" = "1" ]; then
	skip "test-initramfs.sh (P1.12 QEMU boot test, 8 cases)" "CI_TESTS_SKIP_QEMU_SYSTEM=1"
elif ! have qemu-system-arm; then
	skip "test-initramfs.sh (P1.12 QEMU boot test, 8 cases)" "qemu-system-arm not found on PATH"
else
	printf -- '--- test-initramfs.sh: fat32 exfat fsck-request symlink label nonascii missing-image rootwait ---\n'
	printf '  (builds/reuses a QEMU test kernel and boots it 8 times -- can take several minutes)\n'
	if "$ROOT/scripts/test-initramfs.sh"; then
		pass "test-initramfs.sh (P1.12 QEMU boot test, 8 cases)"
	else
		fail "test-initramfs.sh (P1.12 QEMU boot test, 8 cases)" "one or more of the 8 cases failed -- see output above"
	fi
fi

# The same /init on the DE10's RT kernel series (7.2.y): the three cases that
# exercise the exfat driver, because 7.x exfat is iomap-based and board patch
# 0031 (Samsung-format symlinks, ADR 0019) is a separate re-anchored copy
# there (linux-patches-beta/). Its only other executions are aarch64 (the
# DE25 leg); the DE10-Nano runs it as 32-bit ARM, and the first field `ln -s`
# on an RT-booted board Oopsed (2026-09-11) on the pre-rewrite copy. Gated
# like the DE10 leg; a second multi_v7 kernel build, cached under
# work/test-initramfs-rt*.
if [ "${CI_TESTS_SKIP_QEMU_SYSTEM:-0}" = "1" ]; then
	skip "test-initramfs.sh --kernel rt (32-bit QEMU boot test on the RT kernel, exfat cases)" "CI_TESTS_SKIP_QEMU_SYSTEM=1"
elif ! have qemu-system-arm; then
	skip "test-initramfs.sh --kernel rt (32-bit QEMU boot test on the RT kernel, exfat cases)" "qemu-system-arm not found on PATH"
elif ! grep -q '^BR2_PACKAGE_LINUX_RT=y$' "$ROOT/configs/mister_de10nano_defconfig"; then
	skip "test-initramfs.sh --kernel rt (32-bit QEMU boot test on the RT kernel, exfat cases)" "BR2_PACKAGE_LINUX_RT is not enabled in configs/mister_de10nano_defconfig"
else
	printf -- '--- test-initramfs.sh --kernel rt: exfat fsck-request symlink ---\n'
	printf '  (builds/reuses a second QEMU test kernel at the RT pin -- can take several minutes)\n'
	if "$ROOT/scripts/test-initramfs.sh" --kernel rt exfat fsck-request symlink; then
		pass "test-initramfs.sh --kernel rt (32-bit QEMU boot test on the RT kernel, 3 exfat cases)"
	else
		fail "test-initramfs.sh --kernel rt (32-bit QEMU boot test on the RT kernel, 3 exfat cases)" "one or more of the 3 cases failed -- see output above"
	fi
fi

# The DE25-Nano's stage 1: the SAME package built for aarch64 by the DE25
# configuration -- once its stack enables BR2_LINUX_KERNEL_EXT_MISTER_INITRAMFS
# (ADR 0029 D11 keeps that off until a board has booted). Gated on the cpio
# EXISTING rather than on a board flag: a tree that has not built it has
# nothing to check here, but one that has must not skip it silently.
DE25_INITRAMFS_CPIO="$ROOT/output-de25/images/mister-initramfs.cpio"
if [ ! -f "$DE25_INITRAMFS_CPIO" ]; then
	skip "test-initramfs.sh --board de25nano (aarch64 QEMU boot test, 8 cases)" "no $DE25_INITRAMFS_CPIO -- the DE25 stack does not build package/mister-initramfs (D11)"
else
	if [ "${CI_TESTS_SKIP_QEMU_SYSTEM:-0}" = "1" ]; then
		skip "test-initramfs.sh --board de25nano (aarch64 QEMU boot test, 8 cases)" "CI_TESTS_SKIP_QEMU_SYSTEM=1"
	elif ! have qemu-system-aarch64; then
		skip "test-initramfs.sh --board de25nano (aarch64 QEMU boot test, 8 cases)" "qemu-system-aarch64 not found on PATH"
	else
		printf -- '--- test-initramfs.sh --board de25nano: the same 8 cases on qemu-system-aarch64 -M virt ---\n'
		printf '  (builds/reuses an aarch64 QEMU test kernel from the DE25 product config and boots it 8 times)\n'
		if "$ROOT/scripts/test-initramfs.sh" --board de25nano; then
			pass "test-initramfs.sh --board de25nano (aarch64 QEMU boot test, 8 cases)"
		else
			fail "test-initramfs.sh --board de25nano (aarch64 QEMU boot test, 8 cases)" "one or more of the 8 cases failed -- see output above"
		fi
	fi
fi

# =============================================================================
section "U-Boot (DE10-Nano, ships nowhere) -- docs/uboot-tasks.md U5"
# =============================================================================
# Owner decision 1: the DE10's mainline U-Boot builds inside
# configs/mister_de10nano_defconfig and SHIPS NOWHERE -- never named uboot.img,
# never staged into a release; the shipped bootloader stays the stock blob
# (docs/verification/uboot-mainline.md). This section asserts that boundary
# (always, offline, every PR) and then runs the two U4 gates
# (scripts/check-uboot-parity.sh, scripts/check-uboot-handoff.sh) at whatever
# depth the local tree supports:
#   - offline (every run): structural-only parity (SPL/uImage headers, CRCs,
#     the four SPL copies -- properties of the built .sfp alone, no stock
#     needed) and the handoff tables' presence in the built SPL (the same
#     image passed as both arguments -- scripts/check-uboot-handoff.sh's own
#     header documents this as a legitimate call shape);
#   - full (when a stock uboot.img is on disk -- STOCK_UBOOT_IMG, or a prior
#     scripts/fetch-sdcard-payload.sh run): the complete environment/
#     command-table comparison against stock. This is NOT required to pass in
#     every PR -- CI stays offline by design (no 126 MB download per run) --
#     it is what .github/workflows/release.yml runs unconditionally right
#     after its own stock-payload fetch, so every tagged release proves it.

UBOOT_SFP="$IMAGES/u-boot-with-spl.sfp"
UBOOT_SHIPPED_IMG="$IMAGES/uboot.img"

if [ -f "$UBOOT_SFP" ]; then
	pass "images/u-boot-with-spl.sfp exists ($(wc -c < "$UBOOT_SFP" | tr -d ' ') bytes)"
else
	fail "images/u-boot-with-spl.sfp exists" "not found at $UBOOT_SFP -- owner decision 1 builds it into every configs/mister_de10nano_defconfig image"
fi

if [ -e "$UBOOT_SHIPPED_IMG" ]; then
	fail "no images/uboot.img" "$UBOOT_SHIPPED_IMG exists -- the mainline build must never be named uboot.img (docs/uboot-tasks.md's naming rule; that name is reserved for the stock blob)"
else
	pass "no images/uboot.img (the mainline build ships nowhere)"
fi

# scripts/mk-release.sh stages named files only (linux.img, zImage_dtb[-rt],
# buildroot.config, linux.config, linux-rt.config, legal-info.tar.gz,
# release_<date>.7z, SHA256SUMS) -- asserted anyway, so a future edit that
# widens the stage cannot silently pick up either bootloader artifact.
#
# NOTE ON WHERE THIS BITES IN CI: in BOTH workflows this suite runs BEFORE
# scripts/mk-release.sh creates dist/ (build.yml never creates one at all;
# release.yml runs verify-image first and mk-release.sh after), so in CI this
# check always SKIPs -- it can only fire for a developer who runs the suite
# after a local mk-release.sh. The CI-side teeth for the same invariant are in
# .github/workflows/release.yml's "Verify U-Boot (DE10) parity against the
# stock blob" step, which runs after dist/ exists and greps it there. Keep
# both: this one catches it on the desk, that one catches it on a tag.
UBOOT_RELEASE_STAGE="$ROOT/dist"
if [ -d "$UBOOT_RELEASE_STAGE" ]; then
	_ub_stage_hits=$(find "$UBOOT_RELEASE_STAGE" -maxdepth 1 \( -name 'uboot.img' -o -name '*.sfp' \) 2>/dev/null)
	if [ -n "$_ub_stage_hits" ]; then
		fail "no uboot.img/*.sfp in the release stage" "$UBOOT_RELEASE_STAGE has: $(printf '%s' "$_ub_stage_hits" | tr '\n' ' ')"
	else
		pass "no uboot.img/*.sfp in the release stage ($UBOOT_RELEASE_STAGE)"
	fi
else
	skip "no uboot.img/*.sfp in the release stage" "no $UBOOT_RELEASE_STAGE yet -- this suite runs before scripts/mk-release.sh in both workflows, so the release-time assertion lives in .github/workflows/release.yml's U-Boot step instead"
fi

# The single build tree under this $BUILD_DIR -- uniqueness-guarded the same
# way the initramfs section guards the kernel .config glob above, but under a
# LOCAL `nullglob`: without it bash keeps an unmatched glob as its literal
# string, so "no U-Boot build tree at all" reported itself as "found 1" in the
# skip reason below. Saved and restored rather than set globally -- the rest of
# this suite's globs are written for the default (literal) behaviour.
if shopt -q nullglob; then _ub_nullglob_was_set=1; else _ub_nullglob_was_set=0; shopt -s nullglob; fi
_ub_uboot_tree=("$BUILD_DIR"/build/uboot-*)
[ "$_ub_nullglob_was_set" -eq 1 ] || shopt -u nullglob
UBOOT_BUILD_TREE=""
if [ "${#_ub_uboot_tree[@]}" -eq 1 ] && [ -d "${_ub_uboot_tree[0]}" ]; then
	UBOOT_BUILD_TREE="${_ub_uboot_tree[0]}"
fi
UBOOT_QTS_DIR="$UBOOT_BUILD_TREE/board/terasic/de10-nano/qts"
UBOOT_ELF="$UBOOT_BUILD_TREE/u-boot"

echo
printf -- '--- check-uboot-parity.sh (structural-only: no stock reference -- offline) ---\n'
if [ -f "$UBOOT_SFP" ]; then
	if "$ROOT/scripts/check-uboot-parity.sh" "$UBOOT_SFP"; then
		pass "check-uboot-parity.sh (structural-only, offline)"
	else
		fail "check-uboot-parity.sh (structural-only, offline)" "'check-uboot-parity.sh $UBOOT_SFP' exited nonzero -- see output above"
	fi
else
	skip "check-uboot-parity.sh (structural-only, offline)" "no $UBOOT_SFP to check"
fi

echo
printf -- '--- check-uboot-handoff.sh (built SPL only: same image as both arguments -- offline) ---\n'
if [ -f "$UBOOT_SFP" ] && [ -d "$UBOOT_QTS_DIR" ]; then
	if "$ROOT/scripts/check-uboot-handoff.sh" "$UBOOT_QTS_DIR" "$UBOOT_SFP" "$UBOOT_SFP"; then
		pass "check-uboot-handoff.sh (built SPL only, offline)"
	else
		fail "check-uboot-handoff.sh (built SPL only, offline)" "'check-uboot-handoff.sh $UBOOT_QTS_DIR $UBOOT_SFP $UBOOT_SFP' exited nonzero -- see output above"
	fi
elif [ ! -f "$UBOOT_SFP" ]; then
	skip "check-uboot-handoff.sh (built SPL only, offline)" "no $UBOOT_SFP to check"
elif [ -z "$UBOOT_BUILD_TREE" ]; then
	skip "check-uboot-handoff.sh (built SPL only, offline)" "expected exactly one $BUILD_DIR/build/uboot-*/ to read the QTS headers from, found ${#_ub_uboot_tree[@]}"
else
	skip "check-uboot-handoff.sh (built SPL only, offline)" "no $UBOOT_QTS_DIR -- the U-Boot tree is there but carries no QTS headers (patch 0003 did not apply?)"
fi

echo
# Two distinct reasons the full comparison can be unavailable, reported
# separately: an image that was never built is a different problem from a
# stock blob that was never fetched, and collapsing them into one message sent
# a reader looking for STOCK_UBOOT_IMG when the real fault was upstream of it.
UBOOT_STOCK_IMG="${STOCK_UBOOT_IMG:-$ROOT/output-sdcard-stage/mister-payload/linux/uboot.img}"
_ub_full_why=""
if [ ! -f "$UBOOT_SFP" ]; then
	_ub_full_why="no $UBOOT_SFP to compare -- nothing was built (see the FAIL above); the stock reference is not the missing piece"
elif [ ! -f "$UBOOT_STOCK_IMG" ]; then
	_ub_full_why="no stock uboot.img at $UBOOT_STOCK_IMG -- set STOCK_UBOOT_IMG, run scripts/fetch-sdcard-payload.sh, or leave it to .github/workflows/release.yml, which runs this full comparison on every tagged release (CI stays offline by design: no 126 MB download per PR)"
fi
if [ -z "$_ub_full_why" ]; then
	printf -- '--- check-uboot-parity.sh (full, against %s) ---\n' "$UBOOT_STOCK_IMG"
	_ub_parity_cmd=("$ROOT/scripts/check-uboot-parity.sh" "$UBOOT_SFP" "$UBOOT_STOCK_IMG")
	[ -f "$UBOOT_ELF" ] && _ub_parity_cmd+=("$UBOOT_ELF")
	_ub_spl_limit=""
	[ -x "$UBOOT_BUILD_TREE/tools/spl_size_limit" ] && _ub_spl_limit=$("$UBOOT_BUILD_TREE/tools/spl_size_limit" 2>/dev/null || true)
	if SPL_SIZE_LIMIT="$_ub_spl_limit" "${_ub_parity_cmd[@]}"; then
		pass "check-uboot-parity.sh (full, stock reference)"
	else
		fail "check-uboot-parity.sh (full, stock reference)" "'${_ub_parity_cmd[*]}' exited nonzero -- see output above"
	fi

	echo
	printf -- '--- check-uboot-handoff.sh (full, against %s) ---\n' "$UBOOT_STOCK_IMG"
	if [ -d "$UBOOT_QTS_DIR" ]; then
		if "$ROOT/scripts/check-uboot-handoff.sh" "$UBOOT_QTS_DIR" "$UBOOT_SFP" "$UBOOT_STOCK_IMG"; then
			pass "check-uboot-handoff.sh (full, stock reference)"
		else
			fail "check-uboot-handoff.sh (full, stock reference)" "'check-uboot-handoff.sh $UBOOT_QTS_DIR $UBOOT_SFP $UBOOT_STOCK_IMG' exited nonzero -- see output above"
		fi
	elif [ -z "$UBOOT_BUILD_TREE" ]; then
		skip "check-uboot-handoff.sh (full, stock reference)" "expected exactly one $BUILD_DIR/build/uboot-*/ to read the QTS headers from, found ${#_ub_uboot_tree[@]}"
	else
		skip "check-uboot-handoff.sh (full, stock reference)" "no $UBOOT_QTS_DIR -- the U-Boot tree is there but carries no QTS headers (patch 0003 did not apply?)"
	fi
else
	skip "check-uboot-parity.sh (full, stock reference)" "$_ub_full_why"
	skip "check-uboot-handoff.sh (full, stock reference)" "$_ub_full_why"
fi

# =============================================================================
section "DE25-Nano -- QSPI-write audit, Linux side (de25-boot-chain.md section 7 row 11)"
# =============================================================================
# The U-Boot-side half of this audit lives in external.mk's
# MISTER_UBOOT_DE25_QSPI_AUDIT hook (docs/uboot-tasks.md DU2), which runs
# inside the U-Boot build and asserts the resolved .config and the built
# u-boot.itb. This is the half that hook cannot see: a rootfs-shipped
# fw_env.config whose device line names an MTD device lets Linux-side
# `fw_setenv`/libubootenv write QSPI directly, without U-Boot involved --
# row 5's CONFIG_ENV_IS_IN_UBI=n guard does not protect this path, because
# fw_setenv does not consult U-Boot's compiled-in env driver at all
# (de25-boot-chain.md section 7 row 11: "Brick-class and silent").
#
# The grep is deliberately broad and fail-closed: any uncommented line naming
# "mtd" OR "ubi" fails. A UBI volume (/dev/ubi0_0) is the Linux-side twin of
# row 5's hazard -- fw_setenv writing a UBI volume attaches and writes the
# same QSPI MTD -- so it is caught by the same check rather than left to a
# second one.
DE25_TARGET="$ROOT/output-de25/target"
if [ ! -d "$DE25_TARGET" ]; then
	skip "DE25 rootfs: no fw_env.config names an MTD or UBI device" "no $DE25_TARGET -- the DE25 stack has not been built"
else
	_de25_fwenv_n=0
	_de25_bad_n=0
	while IFS= read -r _de25_f; do
		_de25_fwenv_n=$((_de25_fwenv_n + 1))
		_de25_hits=$(grep -viE '^[[:space:]]*#' "$_de25_f" | grep -iE 'mtd|ubi' || true)
		if [ -n "$_de25_hits" ]; then
			note "$_de25_f:"
			printf '%s\n' "$_de25_hits" | while IFS= read -r _de25_hl; do note "  $_de25_hl"; done
			_de25_bad_n=$((_de25_bad_n + 1))
		fi
	done < <(find "$DE25_TARGET" -name 'fw_env.config' -type f 2>/dev/null)
	if [ "$_de25_fwenv_n" -eq 0 ]; then
		pass "DE25 rootfs: no fw_env.config shipped -- nothing to audit"
	elif [ "$_de25_bad_n" -gt 0 ]; then
		fail "DE25 rootfs: fw_env.config names an MTD or UBI device" "de25-boot-chain.md section 7 row 11 -- fw_setenv would reach QSPI directly, bypassing every U-Boot-side guard (and external.mk's MISTER_UBOOT_DE25_QSPI_AUDIT cannot see this file); see the file(s) noted above"
	else
		pass "DE25 rootfs: fw_env.config present but names no MTD or UBI device ($_de25_fwenv_n file(s))"
	fi
fi

# ADR 0022 on the DE25 too: client-only NFS. Its defconfig needs the DE10's explicit
# `# BR2_PACKAGE_NFS_UTILS_RPC_NFSD is not set`, or the server, rpcbind and CONFIG_NFSD come back.
if [ ! -d "$DE25_TARGET" ]; then
	skip "DE25 rootfs: no NFS server or rpcbind" "no $DE25_TARGET -- the DE25 stack has not been built"
else
	_de25_nfs=""
	for _p in usr/sbin/rpc.nfsd usr/sbin/rpc.mountd usr/sbin/exportfs usr/sbin/rpcbind etc/init.d/S60nfs etc/init.d/S30rpcbind; do
		[ -e "$DE25_TARGET/$_p" ] && _de25_nfs="$_de25_nfs $_p"
	done
	_de25_kc=$(find "$ROOT/output-de25/build" -maxdepth 2 -path '*/linux-[0-9]*/.config' 2>/dev/null)
	for _c in $_de25_kc; do
		grep -q '^CONFIG_NFSD=' "$_c" && _de25_nfs="$_de25_nfs CONFIG_NFSD(${_c#"$ROOT"/})"
	done
	if [ -n "$_de25_nfs" ]; then
		fail "DE25 rootfs: no NFS server or rpcbind" "found:$_de25_nfs -- BR2_PACKAGE_NFS_UTILS_RPC_NFSD back at its default y in the DE25 defconfig?"
	else
		pass "DE25 rootfs: no NFS server or rpcbind, CONFIG_NFSD unset (ADR 0022)"
	fi
fi

# =============================================================================
section "ABI / stock-binary smoke (P2.2 + P2.8 core checks)"
# =============================================================================
# The stock `MiSTer` binary is a one-off P0.3-era extraction (work/, gitignored --
# not reproduced by a fresh `make all`), so this whole group degrades to SKIP
# when it isn't present, per this script's own design contract: a missing input
# is not a build regression.

STOCK_MISTER=""
for cand in "$ROOT/work/imgroot/tmp/MiSTer" "$ROOT/work/extracted/files/MiSTer"; do
	[ -f "$cand" ] && { STOCK_MISTER="$cand"; break; }
done

if [ -z "$QEMU_ARM" ]; then
	skip "dynamic-link resolution (P2.2/A-10)" "qemu-arm not found on PATH"
	skip "FPGA-access whitelist (P2.8/A-22)" "qemu-arm not found on PATH"
elif [ -z "$STOCK_MISTER" ]; then
	skip "dynamic-link resolution (P2.2/A-10)" "no stock MiSTer binary found (looked at work/imgroot/tmp/MiSTer, work/extracted/files/MiSTer -- a P0.3-era extraction, gitignored, not a build artifact)"
	skip "FPGA-access whitelist (P2.8/A-22)" "same missing stock-binary reason"
else
	MX="$WORKDIR/MiSTer.x"
	cp "$STOCK_MISTER" "$MX"
	chmod +x "$MX"

	printf -- '--- dynamic-link resolution: LD_TRACE_LOADED_OBJECTS against %s ---\n' "$TARGET"
	ldtrace_out="$WORKDIR/ldtrace.out"
	LD_TRACE_LOADED_OBJECTS=1 "$QEMU_ARM" -L "$TARGET" -E LD_TRACE_LOADED_OBJECTS=1 "$MX" >"$ldtrace_out" 2>&1
	ldtrace_rc=$?
	sed 's/^/  /' "$ldtrace_out"
	# NOTE: docs/abi-contract.md §2.4 measured "exactly 15 lines" against the
	# STOCK rootfs (work/imgroot) as a known-good baseline -- not a number to pin
	# against OUR rootfs, whose newer glibc legitimately resolves a different
	# (currently 14-line) set with no `libdl.so.2` line. The actual P2.2
	# assertion is "every name resolves, none 'not found'" -- that's what's
	# checked here.
	if [ "$ldtrace_rc" -eq 0 ] && [ -s "$ldtrace_out" ] && ! grep -qi 'not found' "$ldtrace_out"; then
		pass "dynamic-link resolution (P2.2/A-10): $(wc -l <"$ldtrace_out" | tr -d ' ') libs, none 'not found'"
	else
		fail "dynamic-link resolution (P2.2/A-10)" "rc=$ldtrace_rc, or a 'not found' entry above -- see $ldtrace_out"
	fi

	printf -- '--- FPGA-access whitelist: qemu-arm -strace, expect openat(.../dev/mem) EACCES then SIGSEGV, nothing earlier ---\n'
	strace_out="$WORKDIR/strace.out"
	timeout -k 5 20 "$QEMU_ARM" -L "$TARGET" -strace "$MX" >"$strace_out" 2>&1
	# The entry and the return are matched SEPARATELY, and the return is allowed to
	# be one line late. That is not sloppiness -- qemu-user's -strace is not
	# line-atomic. It emits the syscall entry and its return as two separate
	# writes, so with a threaded guest (the stock MiSTer binary is threaded)
	# another thread's line can land BETWEEN them and split the return off:
	#
	#   openat(AT_FDCWD,"/dev/mem",O_RDWR|...|O_CLOEXEC)852734 futex(...) = 0
	#    = -1 errno=13 (Permission denied)
	#
	# The old single-line regex (entry .* return) therefore missed roughly 1 run in
	# 40 -- measured, not guessed -- and reported it as "never reached /dev/mem",
	# i.e. announced a REGRESSION on what was really trace interleaving. That was
	# the suite's intermittent failure.
	devmem_entry='openat\(.*"/dev/mem"'
	devmem_denied='= *-1 .*(errno=13|EACCES)'
	if grep -q 'error while loading shared libraries' "$strace_out"; then
		fail "FPGA-access whitelist (P2.8/A-22)" "dynamic linker itself failed -- regression before any real syscall; see $strace_out"
	elif ! grep -qE "$devmem_entry" "$strace_out"; then
		fail "FPGA-access whitelist (P2.8/A-22)" "never reached openat(\"/dev/mem\") -- died earlier (regression) or ran past it; see $strace_out"
	elif grep -A1 -E "$devmem_entry" "$strace_out" | grep -qE "$devmem_denied"; then
		devmem_line=$(grep -nE "$devmem_entry" "$strace_out" | head -1 | cut -d: -f1)
		note "reached openat(\"/dev/mem\") at line $devmem_line of the trace (permission denied, as expected -- no FPGA bridge under qemu-user)"
		pass "FPGA-access whitelist (P2.8/A-22): dies at /dev/mem access, not earlier"
	else
		fail "FPGA-access whitelist (P2.8/A-22)" \
			"reached openat(\"/dev/mem\") but its return was not the expected -1 EACCES. If the trace shows it SUCCEEDING, whoever ran this has /dev/mem access (running as root?) and the check's premise no longer holds; see $strace_out"
	fi
fi

# =============================================================================
section "P3.1/P3.3 — Module autoload + vermagic"
# =============================================================================

MODULES_DEP="usr/lib/modules/$KVER/modules.dep"
MODULES_ALIAS="usr/lib/modules/$KVER/modules.alias"

if tar_has "$MODULES_DEP"; then
	dep_lines=$(tar xOf "$ROOTFS_TAR" "./$MODULES_DEP" 2>/dev/null | wc -l | tr -d ' ')
	if [ "$dep_lines" -gt 0 ]; then
		pass "modules.dep non-empty ($dep_lines lines)"
	else
		fail "modules.dep non-empty" "file present but empty -- depmod did not run or found nothing"
	fi
else
	fail "modules.dep non-empty" "$MODULES_DEP not in rootfs.tar"
fi

if tar_has "$MODULES_ALIAS"; then
	alias_lines=$(tar xOf "$ROOTFS_TAR" "./$MODULES_ALIAS" 2>/dev/null | wc -l | tr -d ' ')
	alias_content="$WORKDIR/modules.alias"
	tar xOf "$ROOTFS_TAR" "./$MODULES_ALIAS" 2>/dev/null > "$alias_content"
	if [ "$alias_lines" -gt 0 ]; then
		pass "modules.alias non-empty ($alias_lines lines)"
	else
		fail "modules.alias non-empty" "file present but empty"
	fi

	if grep -qi ' btusb$' "$alias_content"; then
		pass "btusb modalias present in modules.alias"
	else
		fail "btusb modalias present in modules.alias" "no 'alias usb:... btusb' line found"
	fi

	if grep -qiE ' (rtl8187|rtl8192cu|rtl8xxxu|r8188eu|8188eu|rtw88_usb|rtw_8[0-9]{3}[a-z]?u)$' "$alias_content"; then
		pass "Realtek USB WiFi modalias present in modules.alias"
	else
		fail "Realtek USB WiFi modalias present in modules.alias" "no rtl8187/rtl8192cu/rtl8xxxu/r8188eu/rtw88 alias line found"
	fi
else
	fail "modules.alias non-empty" "$MODULES_ALIAS not in rootfs.tar"
	skip "btusb modalias present in modules.alias" "modules.alias missing"
	skip "Realtek USB WiFi modalias present in modules.alias" "modules.alias missing"
fi

# Vermagic: every .ko/.ko.xz under this kernel's modules dir must agree on a
# single "$KVER ... ARMv7" string (mismatched vermagic = module refuses to load).
ko_list="$WORKDIR/ko_list.txt"
grep -E "^\./usr/lib/modules/$KVER/.*\.ko(\.xz)?\$" "$TAR_LIST" > "$ko_list" || true
ko_count=$(wc -l <"$ko_list" | tr -d ' ')
if [ "$ko_count" -eq 0 ]; then
	fail "module vermagic ($KVER, ARMv7)" "no .ko/.ko.xz files found under usr/lib/modules/$KVER"
elif ! have xz; then
	skip "module vermagic ($KVER, ARMv7)" "xz not found on PATH (needed to decompress .ko.xz)"
else
	vermagics="$WORKDIR/vermagics.txt"
	: > "$vermagics"
	while IFS= read -r member; do
		path="${member#./}"
		case "$path" in
		*.ko.xz)
			tar xOf "$ROOTFS_TAR" "./$path" 2>/dev/null | xz -dc 2>/dev/null | strings | grep -m1 '^vermagic=' >> "$vermagics"
			;;
		*.ko)
			tar xOf "$ROOTFS_TAR" "./$path" 2>/dev/null | strings | grep -m1 '^vermagic=' >> "$vermagics"
			;;
		esac
	done < "$ko_list"
	distinct=$(LC_ALL=C sort -u "$vermagics" | wc -l | tr -d ' ')
	bad=$(grep -cvE "^vermagic=$KVER .*ARMv7" "$vermagics" || true)
	if [ "$distinct" -eq 1 ] && [ "$bad" -eq 0 ]; then
		pass "module vermagic ($KVER, ARMv7): consistent across all $ko_count modules -- $(LC_ALL=C sort -u "$vermagics")"
	else
		fail "module vermagic ($KVER, ARMv7)" "$distinct distinct vermagic string(s) across $ko_count modules, $bad not matching '$KVER ... ARMv7':"
		sed 's/^/      /' "$vermagics" | LC_ALL=C sort -u >&2
	fi
fi

# =============================================================================
section "P3.3 — Firmware parity (docs/firmware-parity.md documented present-set)"
# =============================================================================

STOCK_FW_MD="$ROOT/docs/stock-inventory/20260907/firmware.md"
PARITY_FW_MD="$ROOT/docs/firmware-parity.md"

if [ ! -f "$STOCK_FW_MD" ] || [ ! -f "$PARITY_FW_MD" ]; then
	skip "firmware present-set (docs/firmware-parity.md)" "doc(s) missing: $STOCK_FW_MD / $PARITY_FW_MD"
else
	all_fw="$WORKDIR/fw_all66.txt"
	missing_fw="$WORKDIR/fw_missing10.txt"
	present_fw="$WORKDIR/fw_present.txt"
	# shellcheck disable=SC2016 # backticks are literal markdown code-span
	# delimiters in docs/stock-inventory/20260907/firmware.md, not command substitution.
	grep -E '^\| `[^`]+` \|' "$STOCK_FW_MD" | sed -E 's/^\| `([^`]+)`.*/\1/' | grep -v '/$' | LC_ALL=C sort > "$all_fw"
	awk '/\*\*Missing \([0-9]+\):\*\*/{f=1;next} f&&/^```/{c++;if(c==2)exit;next} f&&c==1{print}' "$PARITY_FW_MD" | LC_ALL=C sort > "$missing_fw"
	comm -23 "$all_fw" "$missing_fw" > "$present_fw"

	all_n=$(wc -l <"$all_fw" | tr -d ' ')
	missing_n=$(wc -l <"$missing_fw" | tr -d ' ')
	present_n=$(wc -l <"$present_fw" | tr -d ' ')
	note "docs say: $all_n stock files total, $missing_n documented as not reproduced (justified omissions), $present_n expected present"

	if [ "$all_n" -eq 0 ] || [ "$present_n" -eq 0 ]; then
		fail "firmware present-set (docs/firmware-parity.md)" "doc parsing produced an empty list -- doc format probably changed; script needs updating, not the build"
	else
		fw_missing_from_tar="$WORKDIR/fw_missing_from_tar.txt"
		: > "$fw_missing_from_tar"
		while IFS= read -r p; do
			tar_has "usr/lib/firmware/$p" || echo "$p" >> "$fw_missing_from_tar"
		done < "$present_fw"
		nmiss=$(wc -l <"$fw_missing_from_tar" | tr -d ' ')
		if [ "$nmiss" -eq 0 ]; then
			pass "firmware present-set: all $present_n documented-present stock files are in rootfs.tar"
		else
			fail "firmware present-set" "$nmiss of $present_n documented-present files are MISSING from rootfs.tar:"
			sed 's/^/      /' "$fw_missing_from_tar" >&2
		fi
	fi
fi

# =============================================================================
section "P3.2 — xone (Xbox One/Series accessory driver)"
# =============================================================================

xone_mods="xone_dongle xone_gip xone_gip_chatpad xone_gip_gamepad xone_gip_headset xone_gip_madcatz_glam xone_gip_madcatz_strat xone_gip_pdp_jaguar xone_wired"
xone_missing=""
for m in $xone_mods; do
	tar_has "usr/lib/modules/$KVER/updates/$m.ko.xz" || xone_missing="$xone_missing $m"
done
if [ -z "$xone_missing" ]; then
	pass "xone: all 9 .ko.xz modules present"
else
	fail "xone: all 9 .ko.xz modules present" "missing:$xone_missing"
fi

# =============================================================================
section "zaparoo-scanout (docs/zaparoo-scanout.md)"
# =============================================================================

if tar_has "usr/lib/modules/$KVER/updates/zaparoo_scanout.ko.xz"; then
	pass "zaparoo-scanout: zaparoo_scanout.ko.xz present"
else
	fail "zaparoo-scanout: zaparoo_scanout.ko.xz present" "missing usr/lib/modules/$KVER/updates/zaparoo_scanout.ko.xz"
fi

# In-kernel USB WiFi (ADR 0016 as updated in v10, docs/wifi-parity.md §6).
#
# This assertion USED to check the opposite thing: that the out-of-tree
# 8812au/8821au .ko.xz were present under updates/. They are deliberately gone
# now -- mainline gained rtw88_8812au / rtw88_8821au (the shared rtw88_88xxa
# core, 6.13), so BR2_PACKAGE_RTL8812AU and BR2_PACKAGE_RTL8821AU_MORROWNR are
# deselected. Asserting the in-kernel replacements is the same protection
# against the same failure: a chip silently losing its driver.
#
# The stale-kmod hazard the old comment described is real and NOT solved by
# moving in-tree -- it just moved too. A kernel version bump rebuilds in-tree
# modules into a NEW lib/modules/<newver>/ while any out-of-tree kernel-module
# PACKAGE (xone and, since v10.2, rtl8852cu-morrownr -- both asserted here)
# stays stamped against the OLD kernel, landing in a stale tree. Because these
# paths are $KVER-scoped, this check fires if the in-tree modules ever fail to
# build for the shipped kernel. Fix when it fires: `make <pkg>-dirclean` for the
# stale package, or `make linux-rebuild all`, then rebuild.
rtwdir="usr/lib/modules/$KVER/kernel/drivers/net/wireless/realtek/rtw88"
# All seven rtw88 USB parts 6.18 offers -- 8814au was migrated in PR #35;
# 8812au/8821au/8723du complete the set in v10.
rtw88_usb_mods="rtw88_8822bu rtw88_8822cu rtw88_8821cu rtw88_8814au rtw88_8723du rtw88_8821au rtw88_8812au"
rtw88_missing=""
for m in $rtw88_usb_mods; do
	tar_has "$rtwdir/$m.ko.xz" || rtw88_missing="$rtw88_missing $m"
done
if [ -z "$rtw88_missing" ]; then
	pass "in-kernel WiFi: all 7 rtw88 USB .ko.xz present (ADR 0016 / v10)"
else
	fail "in-kernel WiFi: all 7 rtw88 USB .ko.xz present (ADR 0016 / v10)" \
		"missing:$rtw88_missing -- a CONFIG_RTW88_*U was dropped, or a kernel bump left the module tree stale (make linux-rebuild all)"
fi

# The REDUNDANT out-of-tree forks must NOT come back: if both an OOT fork and
# the in-kernel driver for the same chip ship, they bind-fight on the same USB
# IDs and which one wins is load-order dependent (ADR 0016's stated reason for
# disabling, not merely not-enabling, them).
#
# The packages themselves were DELETED on 2026-09-10 (Config.in,
# docs/wifi-parity.md §11), so BR2_PACKAGE_RTL8812AU / _RTL8821AU_MORROWNR no
# longer exist to be re-enabled and this assertion can no longer fire from a
# defconfig edit. It is kept anyway, because the failure it describes does not
# need a Buildroot package: vendoring these drivers into
# board/mister/de10nano/linux-patches/, or restoring a package from git
# history, reaches the same bind-fight by a different route. The assertion
# costs one tar lookup and still names the real hazard.
#
# NOTE this list is specifically 8812au/8821au, and it is NOT a blanket "no
# out-of-tree WiFi" rule -- v10.2 deliberately ships one such module, 8852cu,
# asserted PRESENT just below. The two assertions do not contradict each other
# because ADR 0016's rule was never "no forks": it is "no fork for a chip
# mainline can already drive". 8812au/8821au have rtw88_8812au/rtw88_8821au;
# RTL8852CU has nothing (rtw89 is PCIe-only for 8852C). Anything added to this
# list must be a chip with an in-kernel USB driver in the shipped kernel.
ootwifi_present=""
for m in 8812au 8821au; do
	tar_has "usr/lib/modules/$KVER/updates/$m.ko.xz" && ootwifi_present="$ootwifi_present $m"
done
if [ -z "$ootwifi_present" ]; then
	pass "redundant out-of-tree WiFi forks absent (8812au/8821au, ADR 0016 / v10)"
else
	fail "redundant out-of-tree WiFi forks absent (8812au/8821au, ADR 0016 / v10)" \
		"present:$ootwifi_present -- would bind-fight the in-kernel rtw88_88xxa drivers on the same USB IDs"
fi

# The ONE permitted out-of-tree WiFi fork must be present: 8852cu.ko
# (package/rtl8852cu-morrownr, BR2_PACKAGE_RTL8852CU_MORROWNR=y), for the
# RTL8852CU/RTL8832CU Wi-Fi 6E USB chips. Mainline 6.18 has the 8852C chip HAL
# in rtw89 but only a PCIe bus file (rtw8852ce.c; no rtw8852cu.c), and
# RTW89_8852CE depends on PCI which this board has not got -- so without this
# module those dongles bind NOTHING. See docs/wifi-parity.md §8 and ADR 0016's
# v10.2 update.
#
# Same shape and same path as the xone assertion above (updates/, .ko.xz),
# because it is the same mechanism: the kernel's scripts/Makefile.modinst
# defaults INSTALL_MOD_DIR to `updates` for M= builds, and Buildroot xz-
# compresses modules. It therefore catches the same two failures -- the package
# silently building no .ko (its `obj-$(CONFIG_RTL8852CU)` needs the
# CONFIG_RTL8852CU=m the .mk passes, and its ccflags need the KSRC= override; if
# either is lost the build "succeeds" with zero objects), and a kernel bump
# leaving the module stamped against the OLD $KVER.
if tar_has "usr/lib/modules/$KVER/updates/8852cu.ko.xz"; then
	pass "out-of-tree WiFi: 8852cu.ko.xz present under updates/ (RTL8852CU, ADR 0016 / v10.2)"
else
	fail "out-of-tree WiFi: 8852cu.ko.xz present under updates/ (RTL8852CU, ADR 0016 / v10.2)" \
		"BR2_PACKAGE_RTL8852CU_MORROWNR dropped, the package built zero objects (CONFIG_RTL8852CU=m / KSRC= lost from MODULE_MAKE_OPTS), or a kernel bump left it stale (make rtl8852cu-morrownr-dirclean; make linux-rebuild all)"
fi

# The OTHER permitted out-of-tree WiFi driver: AICSemi AIC8800 (package/aic8800,
# BR2_PACKAGE_AIC8800=y). TWO modules, and both are required -- aic8800_fdrv
# alone is useless, because aic_load_fw is stage 1 of the bring-up (it claims
# the ROM-bootloader device, pushes the firmware, and the device re-enumerates
# for fdrv to claim) and exports the ten symbols fdrv links against. Mainline
# has no aic8800 driver over any bus, so without these a Tenda U2/U11/U11 Pro
# or TX1U Nano binds NOTHING. See docs/wifi-parity.md §10.
#
# NOTE THE SUBDIRECTORIES -- this is the one out-of-tree package here whose
# modules do NOT land flat in updates/. Every other one (xone, rtl8852cu) has
# its .ko at the root of the M= directory, so modules_install writes
# updates/<name>.ko.xz. This package's M= directory is the PARENT of two
# module subdirectories, and Makefile.modinst preserves each module's path
# relative to M=, giving updates/aic_load_fw/aic_load_fw.ko.xz. Measured with
# a real `modules_install` against 6.18.50, not assumed; an assertion written
# to the flat shape passes vacuously never and fails forever.
aic_missing=""
for m in aic_load_fw aic8800_fdrv; do
	tar_has "usr/lib/modules/$KVER/updates/$m/$m.ko.xz" || aic_missing="$aic_missing $m"
done
if [ -z "$aic_missing" ]; then
	pass "out-of-tree WiFi: aic_load_fw + aic8800_fdrv .ko.xz present (AIC8800, ADR 0016)"
else
	fail "out-of-tree WiFi: aic_load_fw + aic8800_fdrv .ko.xz present (AIC8800, ADR 0016)" \
		"missing:$aic_missing -- BR2_PACKAGE_AIC8800 dropped, the source moved away from drivers/aic8800 (AIC8800_MODULE_SUBDIRS), or a kernel bump left them stale (make aic8800-dirclean; make linux-rebuild all)"
fi

# AIC8800 firmware. Asserted SEPARATELY from the modules, and specifically at
# the per-chip subdirectory, because this is the package's most breakable
# assumption and it fails SILENTLY: the driver does not use request_firmware()
# (CONFIG_USE_FW_REQUEST=n), so none of /lib/firmware's normal search behaviour
# applies -- it filp_open()s "<aic_default_fw_path>/<variant>/<name>" built at
# runtime from the USB chipid. Blobs installed flat in /lib/firmware/, which is
# what every other firmware in this image does, would leave the driver probing
# and failing with nothing but a `firmware path = ...` line in dmesg. One file
# per variant is enough to catch a layout regression.
aicfw_missing=""
for f in \
	aic8800D80/fmacfw_8800d80_u02.bin \
	aic8800D80/fw_patch_table_8800d80_u02.bin \
	aic8800DC/fw_patch_8800dc_u02.bin \
	aic8800/fmacfw.bin \
	aic8800D80N/lmacfw_rf_8800d80n.bin \
	aic8800D80X2/fmacfw_8800d80x2.bin; do
	tar_has "usr/lib/firmware/$f" || aicfw_missing="$aicfw_missing $f"
done
if [ -z "$aicfw_missing" ]; then
	pass "AIC8800 firmware: per-chip blobs present under /lib/firmware/aic8800*/"
else
	fail "AIC8800 firmware: per-chip blobs present under /lib/firmware/aic8800*/" \
		"missing:$aicfw_missing -- AIC8800_FW_VARIANTS trimmed, or the blobs landed flat in /lib/firmware/ where the driver will never look"
fi

# Broadcom/Cypress FullMAC USB (v10): brcmfmac + its brcmutil helper. New in
# this image -- CONFIG_WLAN_VENDOR_BROADCOM was off entirely before.
brcm_missing=""
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/broadcom/brcm80211/brcmfmac/brcmfmac.ko.xz" \
	|| brcm_missing="$brcm_missing brcmfmac"
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/broadcom/brcm80211/brcmutil/brcmutil.ko.xz" \
	|| brcm_missing="$brcm_missing brcmutil"
if [ -z "$brcm_missing" ]; then
	pass "in-kernel WiFi: brcmfmac + brcmutil .ko.xz present (BCM43xx/CYW43xx USB, v10)"
else
	fail "in-kernel WiFi: brcmfmac + brcmutil .ko.xz present (BCM43xx/CYW43xx USB, v10)" \
		"missing:$brcm_missing -- CONFIG_BRCMFMAC/CONFIG_WLAN_VENDOR_BROADCOM dropped?"
fi

# Firmware for drivers that were being built with NO firmware at all
# (docs/wifi-parity.md §6.2/§6.3, docs/bluetooth-parity.md §9): MT7663U, ath3k,
# and the MediaTek BT half of the MT7921AU/MT7925U combo dongles whose WiFi half
# we already shipped, all probed and then failed at request_firmware(). Assert
# the blobs ship so that regression cannot recur silently.
#   - MT7663U needs BOTH ROM-patch/N9 pairs: the driver picks the N9 to match
#     whichever patch bound, so a half-set breaks a live fallback path.
#   - The QCA pair is the "_usb_" variant specifically -- btusb's QCA path is
#     self-contained (no CONFIG_BT_QCA) and asks for exactly these names.
#   - rtl8761b/bu back the most common cheap USB Bluetooth 5 dongles on sale;
#     they already shipped, and are asserted here so a firmware sub-option
#     reshuffle cannot drop them unnoticed.
fw_missing=""
for f in \
	mediatek/mt7663pr2h.bin mediatek/mt7663_n9_v3.bin \
	mediatek/mt7663pr2h_rebb.bin mediatek/mt7663_n9_rebb.bin \
	ath3k-1.fw \
	brcm/brcmfmac43143.bin brcm/brcmfmac43236b.bin \
	brcm/brcmfmac43242a.bin brcm/brcmfmac43569.bin \
	rtlwifi/rtl8192dufw.bin rsi/rs9113_wlan_qspi.rps rsi/rs9116_wlan.rps \
	mediatek/BT_RAM_CODE_MT7961_1_2_hdr.bin \
	mediatek/BT_RAM_CODE_MT7922_1_1_hdr.bin \
	mediatek/mt7925/BT_RAM_CODE_MT7925_1_1_hdr.bin \
	qca/rampatch_usb_00000302.bin qca/nvm_usb_00000302.bin \
	brcm/BCM-0bb4-0306.hcd brcm/BCM20702A1-0b05-17cb.hcd \
	rtl_bt/rtl8761b_fw.bin rtl_bt/rtl8761bu_fw.bin \
	rtl_bt/rtl8761cu_fw.bin rtl_bt/rtl8922au_fw.bin \
	qca/rampatch_usb_00130201.bin qca/rampatch_usb_00190200.bin \
	qca/QCA2066/rampatch_usb_00130201.bin \
	mediatek/BT_RAM_CODE_MT7961_1a_2_hdr.bin rt73.bin \
	mrvl/usb8797_uapsta.bin mrvl/usb8801_uapsta.bin mrvl/usbusb8997_combo_v4.bin
do
	tar_has "usr/lib/firmware/$f" || fw_missing="$fw_missing $f"
done
if [ -z "$fw_missing" ]; then
	pass "WiFi/BT firmware: mt7663/ath3k/brcmfmac/rtl8192du/rsi/rt73/mwifiex + MTK-BT/QCA-BT/brcm-hcd/rtl_bt present"
else
	fail "WiFi/BT firmware: mt7663/ath3k/brcmfmac/rtl8192du/rsi/rt73/mwifiex + MTK-BT/QCA-BT/brcm-hcd/rtl_bt present" \
		"missing:$fw_missing -- a driver would probe then fail at request_firmware()"
fi

# v10.1 USB WiFi round-out (docs/wifi-parity.md §7). Every one of these had its
# firmware checked above or already shipping; assert the modules themselves.
# ath6k/AR6004 is a DIRECTORY in Buildroot's file list, so the firmware check
# above deliberately does not name a file inside it -- covered here by the
# driver's presence plus the ATHEROS_6004 defconfig symbol.
v101_missing=""
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/realtek/rtlwifi/rtl8192du/rtl8192du.ko.xz" \
	|| v101_missing="$v101_missing rtl8192du"
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/ath/ath6kl/ath6kl_usb.ko.xz" \
	|| v101_missing="$v101_missing ath6kl_usb"
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/rsi/rsi_usb.ko.xz" \
	|| v101_missing="$v101_missing rsi_usb"
if [ -z "$v101_missing" ]; then
	pass "in-kernel WiFi: rtl8192du + ath6kl_usb + rsi_usb .ko.xz present (v10.1)"
else
	fail "in-kernel WiFi: rtl8192du + ath6kl_usb + rsi_usb .ko.xz present (v10.1)" \
		"missing:$v101_missing -- a CONFIG_ symbol was dropped, or the module tree is stale"
fi

# rtw89 USB drivers that exist only on 7.x, enabled on both 7.x kernels (docs/wifi-parity.md section 14).
# Asserted on the module trees because olddefconfig drops a fragment symbol silently.
RTW89_7X_MODS="rtw89_8852au rtw89_8852cu rtw89_8922au"
# A bare x.y pin (a .0 release, e.g. 7.3) installs its modules under x.y.0.
kver_dir() { case "$1" in *-rc*) printf '%s.0-%s' "${1%%-*}" "${1#*-}" ;; *.*.*|'') printf '%s' "$1" ;; *) printf '%s.0' "$1" ;; esac; }
RT_KVER=$(kver_dir "$(sed -n 's/^BR2_PACKAGE_LINUX_RT_VERSION="\([^"]*\)".*$/\1/p' \
	"$ROOT/configs/mister_de10nano_defconfig" | tail -1)")
rt89_missing=""
for m in $RTW89_7X_MODS; do
	tar_has "usr/lib/modules/$RT_KVER/kernel/drivers/net/wireless/realtek/rtw89/$m.ko.xz" \
		|| rt89_missing="$rt89_missing $m"
done
if [ -z "$RT_KVER" ]; then
	fail "RT kernel WiFi: rtw89 8852au/8852cu/8922au .ko.xz present" "could not read BR2_PACKAGE_LINUX_RT_VERSION"
elif [ -z "$rt89_missing" ]; then
	pass "RT kernel WiFi: rtw89 8852au/8852cu/8922au .ko.xz present ($RT_KVER)"
else
	fail "RT kernel WiFi: rtw89 8852au/8852cu/8922au .ko.xz present ($RT_KVER)" \
		"missing:$rt89_missing -- dropped from board/mister/de10nano/linux-rt.fragment, or linux-rt is stale"
fi
# The out-of-tree modules asserted above for $KVER, under the RT tree too (kernel-module-rt, buildroot-config.md §5.47).
rt_oot_missing=""
for m in $xone_mods zaparoo_scanout 8852cu aic_load_fw/aic_load_fw aic8800_fdrv/aic8800_fdrv; do
	tar_has "usr/lib/modules/$RT_KVER/updates/$m.ko.xz" || rt_oot_missing="$rt_oot_missing $m"
done
if [ -z "$RT_KVER" ]; then
	fail "RT kernel out-of-tree modules: xone, zaparoo-scanout, 8852cu, aic8800 present" "could not read BR2_PACKAGE_LINUX_RT_VERSION"
elif [ -z "$rt_oot_missing" ]; then
	pass "RT kernel out-of-tree modules: xone, zaparoo-scanout, 8852cu, aic8800 present ($RT_KVER)"
else
	fail "RT kernel out-of-tree modules: xone, zaparoo-scanout, 8852cu, aic8800 present ($RT_KVER)" \
		"missing:$rt_oot_missing -- a package lost \$(eval \$(kernel-module-rt)), or an RT bump left it stale (make <pkg>-dirclean)"
fi
DE25_KVER=$(kver_dir "$(sed -n 's/^BR2_LINUX_KERNEL_CUSTOM_VERSION_VALUE="\([^"]*\)".*$/\1/p' \
	"$ROOT/configs/mister_de25nano_defconfig" | tail -1)")
DE25_MODDIR="$ROOT/output-de25/target/lib/modules/$DE25_KVER/kernel/drivers/net/wireless/realtek/rtw89"
if [ ! -d "$ROOT/output-de25/target/lib/modules/$DE25_KVER" ]; then
	skip "DE25 kernel WiFi: rtw89 8852au/8852cu/8922au .ko.xz present" "no output-de25 module tree for ${DE25_KVER:-?} -- the DE25 stack has not been built"
else
	de25_89_missing=""
	for m in $RTW89_7X_MODS; do
		[ -f "$DE25_MODDIR/$m.ko.xz" ] || de25_89_missing="$de25_89_missing $m"
	done
	if [ -z "$de25_89_missing" ]; then
		pass "DE25 kernel WiFi: rtw89 8852au/8852cu/8922au .ko.xz present ($DE25_KVER)"
	else
		fail "DE25 kernel WiFi: rtw89 8852au/8852cu/8922au .ko.xz present ($DE25_KVER)" \
			"missing:$de25_89_missing -- dropped from board/mister/de25nano/linux.config, or the DE25 kernel is stale"
	fi
fi

# The SDIO bus drivers for the three vendors whose USB driver we build are all
# `default y`/`default m` under CONFIG_MMC=y, so each needs an explicit `is not
# set` in linux.config or olddefconfig silently builds a second bus driver for a
# slot this board does not have. Assert they stayed out of the image -- this is
# the check that catches a linux.config edit dropping those lines.
sdio_present=""
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/broadcom/brcm80211/brcmfmac/brcmfmac-sdio.ko.xz" \
	&& sdio_present="$sdio_present brcmfmac-sdio"
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/ath/ath6kl/ath6kl_sdio.ko.xz" \
	&& sdio_present="$sdio_present ath6kl_sdio"
tar_has "usr/lib/modules/$KVER/kernel/drivers/net/wireless/rsi/rsi_sdio.ko.xz" \
	&& sdio_present="$sdio_present rsi_sdio"
if [ -z "$sdio_present" ]; then
	pass "SDIO WiFi bus drivers absent (no SDIO WiFi slot on DE10-Nano, v10/v10.1)"
else
	fail "SDIO WiFi bus drivers absent (no SDIO WiFi slot on DE10-Nano, v10/v10.1)" \
		"present:$sdio_present -- a '# CONFIG_*_SDIO is not set' line was dropped from linux.config"
fi

xow_size=$(tar_size "usr/lib/firmware/xow_dongle.bin")
if [ "${xow_size:-0}" -eq 70620 ] 2>/dev/null; then
	pass "xow_dongle.bin present, 70620 bytes"
else
	fail "xow_dongle.bin present, 70620 bytes" "got size='${xow_size:-<missing>}'"
fi

xone_02e6_size=$(tar_size "usr/lib/firmware/xone_dongle_02e6.bin")
if [ "${xone_02e6_size:-0}" -eq 70008 ] 2>/dev/null; then
	pass "xone_dongle_02e6.bin present, 70008 bytes"
else
	fail "xone_dongle_02e6.bin present, 70008 bytes" "got size='${xone_02e6_size:-<missing>}'"
fi

# =============================================================================
section "P3.4 — WiFi userland"
# =============================================================================

for spec in "usr/bin/bash:bash" "usr/bin/dialog:dialog" "usr/sbin/iw:iw" "usr/sbin/ip:ip" "usr/sbin/iwconfig:iwconfig"; do
	path="${spec%%:*}"; label="${spec##*:}"
	if tar_has "$path"; then
		pass "$label present ($path)"
	else
		fail "$label present ($path)" "not in rootfs.tar"
	fi
done

if tar_has "usr/sbin/iwlist"; then
	pass "iwlist present (symlink to iwconfig)"
else
	fail "iwlist present (symlink to iwconfig)" "not in rootfs.tar"
fi
if tar_has "usr/sbin/iwgetid"; then
	pass "iwgetid present (symlink to iwconfig)"
else
	fail "iwgetid present (symlink to iwconfig)" "not in rootfs.tar"
fi

# /bin/sh and root's login shell are bash, as on stock (issue #144,
# docs/buildroot-config.md §5.19). One symbol (BR2_SYSTEM_BIN_SH_BASH) drives
# both through Buildroot's skeleton finalize hook, and kconfig drops that
# symbol SILENTLY if BR2_PACKAGE_BUSYBOX_SHOW_OTHERS ever goes away -- the
# build stays green and /bin/sh quietly becomes BusyBox ash again. Usr-merged
# rootfs: the tar records /bin/sh only as ./usr/bin/sh.
sh_line=$(tar tvf "$ROOTFS_TAR" -- "./usr/bin/sh" 2>/dev/null | head -1)
case "$sh_line" in
*'-> bash')
	pass "/bin/sh -> bash (stock parity, BR2_SYSTEM_BIN_SH_BASH)" ;;
'')
	fail "/bin/sh -> bash (stock parity, BR2_SYSTEM_BIN_SH_BASH)" "usr/bin/sh not in rootfs.tar" ;;
*)
	fail "/bin/sh -> bash (stock parity, BR2_SYSTEM_BIN_SH_BASH)" "is: $sh_line" ;;
esac
root_line=$(tar xOf "$ROOTFS_TAR" "./etc/passwd" 2>/dev/null | grep -m1 '^root:')
case "$root_line" in
root:*:/bin/bash)
	pass "root's login shell is /bin/bash (stock parity)" ;;
*)
	fail "root's login shell is /bin/bash (stock parity)" "passwd: ${root_line:-no root line}" ;;
esac

# =============================================================================
section "T2 — WiFi hotplug (70-persistent-net.rules, docs/wifi-parity.md §9)"
# =============================================================================
# Closes docs/stock-reconciliation.md §3c's former "top follow-up": a WiFi
# dongle plugged in after boot must come up without a reboot. The rule
# deliberately does NOT match stock's literal text (no NAME="wlan0", RUN+=
# targets %k via an async helper instead of a blocking `ifup -a`) -- see the
# rule file's own header comment and docs/wifi-parity.md §9 for the verified
# reasoning. These checks assert the artifact ships correctly AND that the
# two deliberate divergences have not silently been "corrected" back toward
# stock's text (which would regress two-adapter support -- see §9).

HOTPLUG_RULE="etc/udev/rules.d/70-persistent-net.rules"
HOTPLUG_SCRIPT="etc/wifi-hotplug.sh"

require_present "$HOTPLUG_RULE" "70-persistent-net.rules"
require_present "$HOTPLUG_SCRIPT" "wifi-hotplug.sh"

if tar_has "$HOTPLUG_SCRIPT"; then
	mode=$(tar tvf "$ROOTFS_TAR" -- "./$HOTPLUG_SCRIPT" 2>/dev/null | awk '{print $1; exit}')
	case "$mode" in
	-rwx*|-r-x*) pass "wifi-hotplug.sh executable ($mode)" ;;
	*) fail "wifi-hotplug.sh executable" "mode is '$mode', not executable -- RUN+= execs it directly, udev does not go through a shell" ;;
	esac
else
	skip "wifi-hotplug.sh executable" "$HOTPLUG_SCRIPT missing (see above)"
fi

# The rule file's mode is asserted exactly, unlike the script's (which only
# has to be executable): udev must be able to READ it, and nothing should ever
# execute it. 644 is also what docs/wifi-parity.md §9 "What ships" promises,
# and an unasserted documented mode is how that promise silently rots.
if tar_has "$HOTPLUG_RULE"; then
	mode=$(tar tvf "$ROOTFS_TAR" -- "./$HOTPLUG_RULE" 2>/dev/null | awk '{print $1; exit}')
	case "$mode" in
	-rw-r--r--) pass "70-persistent-net.rules mode 644 ($mode)" ;;
	*) fail "70-persistent-net.rules mode 644" "mode is '$mode', expected '-rw-r--r--' -- see docs/wifi-parity.md §9" ;;
	esac
else
	skip "70-persistent-net.rules mode 644" "$HOTPLUG_RULE missing (see above)"
fi

if tar_has "$HOTPLUG_RULE"; then
	# Comments stripped before any of the content checks below: the file's own
	# header comment QUOTES stock's original rule verbatim (NAME="wlan0" and
	# all) as part of explaining the divergence, which would otherwise false-
	# positive the very regression guard this section exists to run. Only the
	# active, uncommented directive lines are what actually ships as behavior.
	rule_content="$WORKDIR/70-persistent-net.rules"
	tar xOf "$ROOTFS_TAR" "./$HOTPLUG_RULE" 2>/dev/null | grep -v '^#' > "$rule_content"

	if grep -q 'KERNEL=="wlan\*"' "$rule_content"; then
		pass "70-persistent-net.rules matches KERNEL==\"wlan*\""
	else
		fail "70-persistent-net.rules matches KERNEL==\"wlan*\"" "no such match in the shipped rule"
	fi

	if grep -q 'RUN+="/etc/wifi-hotplug.sh up %k"' "$rule_content" \
		&& grep -q 'RUN+="/etc/wifi-hotplug.sh down %k"' "$rule_content"; then
		pass "70-persistent-net.rules RUN+= dispatches to wifi-hotplug.sh, targeted by %k"
	else
		fail "70-persistent-net.rules RUN+= dispatches to wifi-hotplug.sh, targeted by %k" \
			"expected both 'RUN+=\"/etc/wifi-hotplug.sh up %k\"' and '... down %k' -- see $rule_content"
	fi

	# Regression guard: NAME="wlan0" would break this image's two-adapter
	# support (auto wlan0 AND auto wlan1 in /etc/network/interfaces since
	# P2.3) -- see the rule file's own comment and docs/wifi-parity.md §9,
	# divergence 1, for why this is a deliberate, verified omission, not an
	# oversight to "fix" back toward stock's literal text.
	if grep -q 'NAME="wlan0"' "$rule_content"; then
		fail "70-persistent-net.rules has NOT reintroduced NAME=\"wlan0\"" \
			"found NAME=\"wlan0\" in the shipped rule -- this collapses wlan0/wlan1 to one name and breaks two-adapter support; see docs/wifi-parity.md §9"
	else
		pass "70-persistent-net.rules has NOT reintroduced stock's NAME=\"wlan0\" (two-adapter support preserved)"
	fi
else
	skip "70-persistent-net.rules content checks (KERNEL match, RUN+= target, NAME= regression guard)" "$HOTPLUG_RULE missing (see above)"
fi

# eudev 3.2.15 renames wlan0/eth0 by MAC address unless our file replaces its own (docs/wifi-parity.md §16).
NAMES_RULE="etc/udev/rules.d/80-net-name-slot.rules"
if tar_has "$NAMES_RULE" && ! tar xOf "$ROOTFS_TAR" "./$NAMES_RULE" 2>/dev/null | grep -qv '^#'; then
	pass "80-net-name-slot.rules is replaced by a file without rules (eth0 and wlan0 keep their names)"
else
	fail "80-net-name-slot.rules is replaced by a file without rules (eth0 and wlan0 keep their names)" \
		"$NAMES_RULE missing or not empty: eudev's own file renames wlan0 and Wi-Fi never starts"
fi
if tar xOf "$ROOTFS_TAR" ./etc/dhcpcd.conf 2>/dev/null | grep -qx 'nodev'; then
	pass "dhcpcd.conf sets nodev (an adapter plugged in later gets an address)"
else
	fail "dhcpcd.conf sets nodev (an adapter plugged in later gets an address)" "see docs/wifi-parity.md §16"
fi
NAMERS="$(tar tf "$ROOTFS_TAR" | grep -E '^\./(usr/)?lib/udev/rules\.d/.*\.rules$' | grep -v '/80-net-name-slot\.rules$' | while IFS= read -r r; do
	tar xOf "$ROOTFS_TAR" "$r" 2>/dev/null | grep -v '^#' | grep -q 'ID_NET_NAME' && echo "$r"; done)"
if [ -z "$NAMERS" ]; then
	pass "no other udev rule names network ports"
else
	fail "no other udev rule names network ports" "$NAMERS"
fi

# =============================================================================
section "ZeroCD WiFi dongles — usb_modeswitch (docs/wifi-parity.md §13, issue #189)"
# =============================================================================
# The binary without the data package: every rule needs its config and vice versa.

require_present "usr/sbin/usb_modeswitch" "usb_modeswitch"
require_present "usr/sbin/usb_modeswitch_dispatcher" "usb_modeswitch_dispatcher"
require_present "usr/lib/udev/usb_modeswitch" "usb_modeswitch udev wrapper"
require_absent "usr/share/usb_modeswitch/configPack.tar.gz" "usb_modeswitch_data config pack" \
	"BR2_PACKAGE_USB_MODESWITCH_DATA is deliberately off (docs/wifi-parity.md §13)"
require_absent "usr/lib/udev/rules.d/40-usb_modeswitch.rules" "usb_modeswitch_data udev rules" \
	"its ttyUSB* rule forks usb_modeswitch on every USB-serial add"
MS_RULE="etc/udev/rules.d/40-usb-modeswitch-wifi.rules"
if tar_has "$MS_RULE"; then
	ms_rule_ids=$(tar xOf "$ROOTFS_TAR" "./$MS_RULE" \
		| sed -n 's/^ATTR{idVendor}=="\([0-9a-f]*\)", ATTR{idProduct}=="\([0-9a-f]*\)", RUN+="usb_modeswitch .*/\1:\2/p' | sort)
	ms_conf_ids=$(sed -n 's|^\./usr/share/usb_modeswitch/\([0-9a-f]\{4\}:[0-9a-f]\{4\}\)$|\1|p' "$TAR_LIST" | sort)
	if [ -n "$ms_rule_ids" ] && [ "$ms_rule_ids" = "$ms_conf_ids" ]; then
		pass "40-usb-modeswitch-wifi.rules and /usr/share/usb_modeswitch/ list the same $(echo "$ms_rule_ids" | wc -l) IDs"
	else
		fail "40-usb-modeswitch-wifi.rules and /usr/share/usb_modeswitch/ list the same IDs" \
			"rules: $(printf %s "$ms_rule_ids" | tr "\n" " ") / configs: $(printf %s "$ms_conf_ids" | tr "\n" " ")"
	fi
else
	fail "40-usb-modeswitch-wifi.rules present" "$MS_RULE not in rootfs.tar"
fi

# =============================================================================
section "T3 — addon.tar §3c closure (helpers, console/UX config, mc)"
# =============================================================================
# docs/stock-reconciliation.md §3c. The seven stock helper scripts are vendored
# BYTE-IDENTICAL from addon.tar (verified against work/imgroot at vendoring
# time); these checks pin presence, mode, and one content marker each -- the
# marker is the line whose absence would mean the file was quietly replaced
# with something other than the stock script (or that a "cleanup" broke the
# documented mechanism).

# -- executable helpers: path, +x, and a stock content marker ----------------
# name:marker  (marker chosen from the script's load-bearing line)
for spec in \
	"usr/bin/vhd_mount:losetup /dev/loop1" \
	"usr/bin/m3u_play:mpg123 -@" \
	"usr/bin/timidity:MC_EXT_SELECTED" \
	"usr/sbin/vmode:/dev/MiSTer_cmd" \
	"usr/sbin/uartmode:midilink MENU QUIET" \
	"usr/sbin/btpair:btctl pair" \
	"usr/sbin/btctl:org.bluez" \
	"etc/jms583-phantom-guard.sh:152d" \
	; do
	f="${spec%%:*}"; marker="${spec#*:}"
	if ! tar_has "$f"; then
		fail "§3c helper $f present+executable+stock-marker" "$f not in rootfs.tar"
		continue
	fi
	mode=$(tar tvf "$ROOTFS_TAR" -- "./$f" 2>/dev/null | awk '{print $1; exit}')
	case "$mode" in
	-rwx*) : ;;
	*) fail "§3c helper $f present+executable+stock-marker" "mode is '$mode', not executable"; continue ;;
	esac
	if tar xOf "$ROOTFS_TAR" "./$f" 2>/dev/null | grep -qF "$marker"; then
		pass "§3c helper $f present+executable+stock-marker"
	else
		fail "§3c helper $f present+executable+stock-marker" "marker '$marker' not found -- file is not the vendored stock script"
	fi
done

# btctl must actually RUN on this image: it needs dbus-python + PyGObject
# (BR2_PACKAGE_DBUS_PYTHON / BR2_PACKAGE_PYTHON_GOBJECT -- the same bindings
# stock ships for its python3.9). Presence in the tar first, then a real
# import + a compile of the shipped script under qemu.
#
# MATCH .pyc, NOT .py. This defconfig sets BR2_PACKAGE_PYTHON3_PYC_ONLY=y, so
# target-finalize BYTE-COMPILES every module and DELETES the .py source --
# `site-packages/dbus/__init__.py` does not exist on this target and never
# will, while `__init__.pyc` does. An earlier revision asserted the .py and
# failed against a perfectly good build, with a message blaming a missing
# BR2_PACKAGE_* symbol that was in fact set. Both spellings are accepted below
# so the check keeps working if PYC_ONLY is ever turned off.
for sitepkg in "dbus:dbus-python" "gi:PyGObject (gi)"; do
	sitepkg_dir=${sitepkg%%:*}
	sitepkg_label=${sitepkg#*:}
	if grep -qE "^\./usr/lib/python3\.[0-9]+/site-packages/$sitepkg_dir/__init__\.pyc?$" "$TAR_LIST"; then
		pass "$sitepkg_label in site-packages (btctl runtime)"
	else
		fail "$sitepkg_label in site-packages (btctl runtime)" \
			"no site-packages/$sitepkg_dir/__init__.py[c] in rootfs.tar -- package not installed at all (note PYC_ONLY means .pyc is the expected spelling)"
	fi
done
if [ -z "$QEMU_ARM" ]; then
	skip "btctl imports + compiles (dbus, dbus.mainloop.glib, GLib)" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/python3" ] || [ ! -f "$TARGET/usr/sbin/btctl" ]; then
	skip "btctl imports + compiles (dbus, dbus.mainloop.glib, GLib)" "target python3 or usr/sbin/btctl not present in output/target"
else
	btctl_out="$WORKDIR/btctl-imports.out"
	# cfile= is MANDATORY here, not tidiness. py_compile.compile() with no
	# cfile writes to importlib.util.cache_from_source(file) -- for an
	# extension-less script that is
	# $TARGET/usr/sbin/__pycache__/btctlcpython-314.pyc (no dot: rpartition
	# ('.') finds none, so the stem and the cache tag concatenate). qemu_target
	# is `qemu-arm -L $TARGET ...`; -L only redirects the ELF loader, so the
	# path argument is a plain HOST path and that write really lands in
	# output/target. Buildroot never wipes output/target between builds, so the
	# next `make all` would tar a host-generated .pyc into rootfs.tar -- an
	# unasserted binary in the image (G6), and dead weight besides (btctl is
	# executed as a script, its __pycache__ is never consulted). A verification
	# script must not mutate the tree it verifies: send it to $WORKDIR, which
	# cleanup() rm -rf's on EXIT.
	if qemu_target "$TARGET/usr/bin/python3" -c \
		"import dbus, dbus.service, dbus.mainloop.glib; from gi.repository import GLib; import py_compile; py_compile.compile('$TARGET/usr/sbin/btctl', cfile='$WORKDIR/btctl.pyc', doraise=True)" \
		>"$btctl_out" 2>&1; then
		pass "btctl imports + compiles under target python (via qemu-arm)"
	else
		fail "btctl imports + compiles under target python" "$(tail -3 "$btctl_out" | tr '\n' ' ')"
	fi
fi
# No host-generated bytecode anywhere in the image. This is a real leak path,
# not paranoia: .gitignore:9 hides __pycache__/ from `git status`, but the
# rootfs overlay is copied by rsync, not by git -- SYSTEM_RSYNC
# (work/buildroot/system/system.mk:64-68) passes only RSYNC_VCS_EXCLUSIONS
# (work/buildroot/Makefile:642-644: .svn/.git/.hg/.bzr/CVS) plus --exclude
# .empty --exclude '*~'. __pycache__ is on neither list, so a stray py_compile
# run inside board/.../rootfs-overlay/ (or, before the cfile= fix above, inside
# output/target/) ships an invisible, unreviewed binary blob to the target. Both
# routes were live and both are now closed; this asserts they stay closed.
# Scoped to /usr/sbin is NOT enough -- match anywhere except python's own
# /usr/lib/python3.N tree, which legitimately ships precompiled bytecode
# (BR2_PACKAGE_PYTHON3_PYC_ONLY / _PY_PYC, work/buildroot/package/python3/
# Config.in:32,35). Today that tree holds the ONLY __pycache__ in the image
# (site-packages/libmount/), verified against output/images/rootfs.tar.
stray_pyc=$(grep -E '/__pycache__/' "$TAR_LIST" | grep -vE '^\./usr/lib/python3\.[0-9]+/' || true)
if [ -z "$stray_pyc" ]; then
	pass "no stray __pycache__ outside python3's stdlib"
else
	fail "no stray __pycache__ outside python3's stdlib" "host bytecode in image: $(echo "$stray_pyc" | tr '\n' ' ')"
fi

# -- fluidsynth path difference, resolved both ways --------------------------
# Stock has /usr/sbin/fluidsynth (real ELF); the fluidsynth package installs
# /usr/bin/fluidsynth. No shipped caller uses the absolute stock path
# (midilink: PATH `fluidsynth`; timidity wrapper: PATH; uartmode: killall by
# name; Main_MiSTer: no fluidsynth reference at all -- all verified), but
# third-party user scripts may hardcode stock's path, so a compat symlink
# closes the difference outright.
require_present "usr/bin/fluidsynth" "fluidsynth binary (package path)"
if tar_has "usr/sbin/fluidsynth"; then
	fs_link=$(tar tvf "$ROOTFS_TAR" -- "./usr/sbin/fluidsynth" 2>/dev/null | awk '{print $NF; exit}')
	if [ "$fs_link" = "/usr/bin/fluidsynth" ]; then
		pass "usr/sbin/fluidsynth compat symlink -> /usr/bin/fluidsynth (stock path resolves)"
	else
		fail "usr/sbin/fluidsynth compat symlink" "points at '$fs_link', expected /usr/bin/fluidsynth"
	fi
else
	fail "usr/sbin/fluidsynth compat symlink" "not in rootfs.tar -- stock's absolute path would dangle"
fi

# -- console/audio config ----------------------------------------------------
# asound.conf routes the ALSA default pcm into /dev/MrAudio (the in-kernel
# MiSTer SPI audio ring, CONFIG_SND_MISTER_AUDIO=y creates the device node --
# sound/drivers/MiSTer-audio-spi.c) so mpg123/aplay/fluidsynth are audible
# through the core's HDMI/analog output.
#
# NOT because hw:0 is missing -- hw:0 exists and MUST exist. MiSTer-audio-spi
# is a chardev SPI driver, not an ALSA driver (no card, no PCM), so the only
# ALSA card on this board is the patched snd-dummy: CONFIG_SND_DUMMY=y
# (board/mister/de10nano/linux.config:391, built in, enable[0]=1 at
# sound/drivers/dummy.c:51) registers it as card 0, and asound.conf's own
# innermost slave is literally `type hw; card 0` -- the `type file` plugin
# DUPLICATES the stream, so card 0 must accept S16_LE/48000/2ch or the whole
# default pcm fails to open (docs/abi-contract.md sec 8.2(a), 8.2(c)).
# The real failure mode WITHOUT this file: ALSA's default resolves to that
# dummy card, snd-dummy discards the samples and the system is silently mute
# (docs/phase0-review.md:128, "omit it and the system is silent").
if tar_has "etc/asound.conf" && tar xOf "$ROOTFS_TAR" ./etc/asound.conf 2>/dev/null | grep -qF '/dev/MrAudio'; then
	pass "etc/asound.conf present, targets /dev/MrAudio"
else
	fail "etc/asound.conf present, targets /dev/MrAudio" "missing, or no /dev/MrAudio route"
fi
# kbd.map blanks VC keycodes 88/113/114/115 (F12/Mute/Vol-/Vol+) -- the keys
# Main_MiSTer consumes via evdev; loading it stops the framebuffer console
# double-acting on them. Loaded by the guarded inittab line iff kbd's loadkeys
# ships (T5); the map itself is stock-identical and harmless alone.
if tar_has "etc/kbd.map" && tar xOf "$ROOTFS_TAR" ./etc/kbd.map 2>/dev/null | grep -qF 'keycode 88 ='; then
	pass "etc/kbd.map present, blanks keycode 88 (F12)"
else
	fail "etc/kbd.map present, blanks keycode 88 (F12)" "missing, or not the stock map"
fi
if tar xOf "$ROOTFS_TAR" ./etc/kbd.map 2>/dev/null | grep -qxF 'keycode 194 = backslash bar'; then
	pass "etc/kbd.map types backslash on the ISO key (keycode 194)"
else
	fail "etc/kbd.map types backslash on the ISO key (keycode 194)" "line missing"
fi
if tar xOf "$ROOTFS_TAR" ./etc/inittab 2>/dev/null | grep -qF '/usr/bin/loadkeys /etc/kbd.map'; then
	pass "inittab loads kbd.map (guarded loadkeys line)"
else
	fail "inittab loads kbd.map (guarded loadkeys line)" "no loadkeys line in etc/inittab"
fi

# Main's F9 only switches to tty1; without a getty there the screen stays empty.
if tar xOf "$ROOTFS_TAR" ./etc/inittab 2>/dev/null | grep -qxF 'tty1::respawn:/sbin/agetty --nohostname -L tty1 linux'; then
	pass "inittab runs a login on tty1 (F9 console)"
else
	fail "inittab runs a login on tty1 (F9 console)" "no tty1 agetty line in etc/inittab"
fi

# -- JMS583 phantom-LUN guard ------------------------------------------------
JMS_RULE="etc/udev/rules.d/60-jms583-phantom.rules"
if tar_has "$JMS_RULE" && tar xOf "$ROOTFS_TAR" "./$JMS_RULE" 2>/dev/null \
	| grep -qF 'ATTRS{idVendor}=="152d", ATTRS{idProduct}=="0583"'; then
	pass "60-jms583-phantom.rules present, matches JMS583 (152d:0583)"
else
	fail "60-jms583-phantom.rules present, matches JMS583 (152d:0583)" "missing or wrong match"
fi

# -- /dev/mister/* names for the HPS<->FPGA UIO nodes ------------------------
# Every linux,uio-name 0072 declares gets exactly one rule, and no rule names a
# node the DT lacks (docs/dts-mister-fpga-interface.md).
UIO_RULE="etc/udev/rules.d/65-mister-uio.rules"
UIO_DT="$ROOT/board/mister/de10nano/linux-patches/0072-dts-de10nano-MiSTer-fpga-interface.patch"
uio_dt_names=$(sed -n 's/^+.*linux,uio-name = "\([a-z0-9_]*\)";.*/\1/p' "$UIO_DT" | sort)
uio_rules=$(tar xOf "$ROOTFS_TAR" "./$UIO_RULE" 2>/dev/null || true)
uio_rule_names=$(printf '%s\n' "$uio_rules" | grep '^SUBSYSTEM=="uio"' \
	| sed -n 's/.*ATTR{name}=="\([a-z0-9_]*\)".*/\1/p' | sort)
if [ -n "$uio_dt_names" ] && [ "$uio_dt_names" = "$uio_rule_names" ]; then
	pass "65-mister-uio.rules names every 0072 UIO node ($(echo "$uio_dt_names" | wc -l))"
else
	fail "65-mister-uio.rules names every 0072 UIO node" \
		"rule set and DT linux,uio-name set differ (or the rule is missing)"
fi
# No /dev/mister/doorbell aliases: f2h lines have one path, irq/f2h-irq<N> (docs/dts-mister-fpga-interface.md §2.3).
if printf '%s\n' "$uio_rules" | grep -q 'mister/doorbell'; then
	fail "65-mister-uio.rules has no mister/doorbell aliases" "a doorbell alias came back; f2h lines live only under mister/irq/"
else
	pass "65-mister-uio.rules has no mister/doorbell aliases"
fi
# The mister user (8429, also in video for /dev/fb0) owns every /dev/mister UIO node.
if printf '%s\n' "$uio_rules" | grep -qxF 'SUBSYSTEM=="uio", ATTR{name}=="mister_*", GROUP="mister", MODE="0660"' &&
	tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep -q '^mister:x:8429:8429:' &&
	tar xOf "$ROOTFS_TAR" ./etc/group 2>/dev/null | grep -q '^mister:x:8429:' &&
	tar xOf "$ROOTFS_TAR" ./etc/group 2>/dev/null | grep -Eq '^video:x:28:(.*,)?mister(,|$)'; then
	pass "/dev/mister UIO nodes are root:mister 0660; mister is uid/gid 8429 and in video"
else
	fail "/dev/mister UIO nodes are root:mister 0660; mister is uid/gid 8429 and in video" \
		"65-mister-uio.rules, etc/passwd or etc/group changed"
fi

# -- vhd_mount's mount point -------------------------------------------------
# vhd_mount mounts /dev/loop1p1 on /media/rootfs; "/" is read-only at runtime,
# so the directory must ship in the image (same .gitkeep idiom as /media/fat).
if grep -qE '^\./media/rootfs/$' "$TAR_LIST"; then
	pass "/media/rootfs mount point ships in the image"
else
	fail "/media/rootfs mount point ships in the image" "vhd_mount has nowhere to mount on the read-only root"
fi

# -- mc (file manager + the MiSTer launcher wiring) --------------------------
require_present "usr/bin/mc" "mc binary"
require_present "usr/bin/memtool" "memtool (pengutronix, stock's usr/bin/memtool)"
# addon.tar's argv[0]/alias symlinks (memtool.c:475 dispatches on basename;
# `play` is what mc's stock sound.sh execs for au/voc/snd). Targets must not
# dangle: memtool from the package above, aplay from alsa-utils.
for spec in "usr/bin/md:memtool" "usr/bin/mw:memtool" "usr/bin/play:aplay"; do
	f="${spec%%:*}"; want="${spec#*:}"
	if ! tar_has "$f"; then
		fail "$f symlink -> $want" "not in rootfs.tar"
		continue
	fi
	got=$(tar tvf "$ROOTFS_TAR" -- "./$f" 2>/dev/null | awk '{print $NF; exit}')
	if [ "$got" = "$want" ]; then
		pass "$f symlink -> $want"
	else
		fail "$f symlink -> $want" "points at '$got'"
	fi
done
require_present "usr/share/mc/skins/MiSTer.ini" "mc MiSTer skin"
if tar_has "root/.config/mc/ini" && tar xOf "$ROOTFS_TAR" ./root/.config/mc/ini 2>/dev/null | grep -qx 'skin=MiSTer'; then
	pass "root mc config selects the MiSTer skin"
else
	fail "root mc config selects the MiSTer skin" "root/.config/mc/ini missing or no skin=MiSTer line"
fi
if tar_has "etc/mc/mc.ext.ini"; then
	mcext="$WORKDIR/mc.ext.ini"
	tar xOf "$ROOTFS_TAR" ./etc/mc/mc.ext.ini > "$mcext" 2>/dev/null
	mc_missing=""
	grep -qx '\[mc.ext.ini\]' "$mcext" || mc_missing="$mc_missing [mc.ext.ini]-version-group"
	grep -qx 'Open=echo load_core %d/%p >/dev/MiSTer_cmd' "$mcext" || mc_missing="$mc_missing rbf-load_core"
	grep -qx 'Open=vhd_mount %d/%p' "$mcext" || mc_missing="$mc_missing vhd_mount"
	grep -qx 'Open=m3u_play %f' "$mcext" || mc_missing="$mc_missing m3u_play"
	grep -qx 'Open=aplay %s' "$mcext" || mc_missing="$mc_missing wav-aplay"
	if [ -z "$mc_missing" ]; then
		pass "mc.ext.ini: version group + all 4 MiSTer handlers (rbf/vhd/m3u/wav)"
	else
		fail "mc.ext.ini: version group + all 4 MiSTer handlers" "missing:$mc_missing"
	fi
else
	fail "mc.ext.ini: version group + all 4 MiSTer handlers" "etc/mc/mc.ext.ini not in rootfs.tar"
fi
# [core] must carry BOTH patterns. Stock ADDED `extensions=rbf` to upstream's
# group; it did NOT trade away the Unix-coredump `regexp` (stock's own copy,
# work/imgroot/etc/mc/filehighlight.ini:22-25, has all three keys). mc appends
# `regexp` and `extensions` as two independent filters on one group
# (mc-4.8.33 lib/filehighlight/ini-file-read.c:251,:256), so both coexist.
# Asserting the regexp too pins the file to exactly two deltas vs the 4.8.33
# package default ([core] +rbf, [media] +vgm;vgz) -- an earlier draft silently
# dropped it, which was a third, undocumented divergence from stock.
if ! tar_has "etc/mc/filehighlight.ini"; then
	fail "filehighlight.ini: .rbf cores + upstream coredump regexp" "etc/mc/filehighlight.ini not in rootfs.tar"
else
	fh="$WORKDIR/filehighlight.ini"
	tar xOf "$ROOTFS_TAR" ./etc/mc/filehighlight.ini > "$fh" 2>/dev/null
	fh_missing=""
	grep -qE '^[[:space:]]*extensions=rbf$'          "$fh" || fh_missing="$fh_missing rbf-extensions"
	grep -qF 'regexp=^core\\.*\\d*$'                 "$fh" || fh_missing="$fh_missing coredump-regexp"
	if [ -z "$fh_missing" ]; then
		pass "filehighlight.ini: .rbf cores + upstream coredump regexp"
	else
		fail "filehighlight.ini: .rbf cores + upstream coredump regexp" "missing:$fh_missing"
	fi
fi

# -- var/lib/bluetooth (stock's addon 'placeholder' file, closed structurally)
# Stock kept the dir alive in its tar with a placeholder file; here bluez
# 5.79's own install ships the directory (Makefile.am:36, install -dm700) and
# /usr/bin/bluetoothd mounts the persistent ext4 image over it (S45bluetooth).
# mkdir -p on the read-only root would fail, so the dir MUST be in the image.
if grep -qE '^\./var/lib/bluetooth/$' "$TAR_LIST"; then
	pass "/var/lib/bluetooth ships in the image (BT persistence mount point)"
else
	fail "/var/lib/bluetooth ships in the image" "bluetoothd's mount point is missing on a read-only root"
fi

# -- bluetoothd runs jailed, never root (docs/bluetooth-parity.md §11). The
# control script, the shared jail helper, its minijail config, its uid, the
# D-Bus policy and the udev rule all have to land together.
BT_INIT="usr/bin/bluetoothd"
JAIL_LIB="usr/lib/mister/jail.sh"
BT_CONF="etc/minijail/bluetoothd.conf"
bt_init_body=$(tar xOf "$ROOTFS_TAR" "./$BT_INIT" 2>/dev/null || true)
jail_lib_body=$(tar xOf "$ROOTFS_TAR" "./$JAIL_LIB" 2>/dev/null || true)
bt_conf_body=$(tar xOf "$ROOTFS_TAR" "./$BT_CONF" 2>/dev/null || true)
# shellcheck disable=SC2016 # matched literally in the script text
if printf '%s' "$jail_lib_body" | grep -qxF 'MINIJAIL=/usr/bin/minijail0' &&
	printf '%s' "$jail_lib_body" | grep -qF -- '-T static -n --ambient' &&
	printf '%s' "$jail_lib_body" | grep -qF -- '-S "$JAIL_POLICY"' &&
	printf '%s' "$jail_lib_body" | grep -qF "^Seccomp:" &&
	printf '%s' "$jail_lib_body" | grep -qF 'pids.max'; then
	pass "$JAIL_LIB: no_new_privs, seccomp, pids cgroup and the /proc self-check"
else
	fail "$JAIL_LIB: no_new_privs, seccomp, pids cgroup and the /proc self-check" \
		"$JAIL_LIB missing, or MINIJAIL, '-T static -n --ambient', -S \"\$JAIL_POLICY\", pids.max or the Seccomp self-check is gone"
fi
if printf '%s' "$bt_init_body" | grep -qxF '. /usr/lib/mister/jail.sh' &&
	printf '%s' "$bt_init_body" | grep -qF 'socket: arg0 == 1 || arg0 == 31 || arg0 == 16 && arg2 == 15' &&
	printf '%s' "$bt_conf_body" | grep -qxF 'u = 8423' &&
	printf '%s' "$bt_conf_body" | grep -qxF 'g = 8423' &&
	printf '%s' "$bt_conf_body" | grep -qxF 'c = 0x1400' &&
	printf '%s' "$bt_conf_body" | grep -qxF 'fs-path-rx = /usr'; then
	pass "$BT_INIT jails bluetoothd as uid 8423 with NET_ADMIN+NET_BIND_SERVICE, a socket-family filter and Landlock"
else
	fail "$BT_INIT jails bluetoothd as uid 8423 with NET_ADMIN+NET_BIND_SERVICE, a socket-family filter and Landlock" \
		"$BT_INIT no longer sources $JAIL_LIB or lost its socket rule, or $BT_CONF lost u/g = 8423, c = 0x1400 or its Landlock rules"
fi
# jail_lock serialises the verbs with util-linux's flock (BusyBox's is off).
require_present "usr/bin/flock" "flock (util-linux; $JAIL_LIB's jail_lock)"
# Controllers matter more than the jail: a jail failure must start bluetoothd unjailed
# (docs/minijail.md, "When the jail fails"), loudly.
# shellcheck disable=SC2016 # matched literally in the script text
if printf '%s' "$bt_init_body" | grep -qF 'jail_launch_unjailed "$JAIL_EXEC"' &&
	printf '%s' "$bt_init_body" | grep -qF 'logger -p daemon.err -t bluetoothd "starting UNJAILED'; then
	pass "$BT_INIT falls back to an unjailed bluetoothd, logged at daemon.err, when the jail fails"
else
	fail "$BT_INIT falls back to an unjailed bluetoothd, logged at daemon.err, when the jail fails" \
		"the fallback or its syslog line is gone -- a jail failure would leave users with no controllers"
fi
# Main_MiSTer calls `/bin/bluetoothd renew` and `hcireset` (menu.cpp).
if printf '%s' "$bt_init_body" | grep -qF 'start|stop|restart|reload|renew)' &&
	printf '%s' "$bt_init_body" | grep -qE '^[[:space:]]+hcireset\)'; then
	pass "$BT_INIT keeps stock's start/stop/restart/reload/renew/hcireset verbs"
else
	fail "$BT_INIT keeps stock's start/stop/restart/reload/renew/hcireset verbs" \
		"a verb is gone -- Main_MiSTer's OSD pairing reset and hcireset call these"
fi
# -- syslogd and klogd run jailed (docs/minijail.md, "syslogd and klogd"):
# no capabilities / CAP_SYSLOG only, no network, and the unjailed fallback.
for d in syslogd:S01syslogd:8424:0x0 klogd:S02klogd:8425:0x400000000; do
	name=${d%%:*}; rest=${d#*:}; init=${rest%%:*}; rest=${rest#*:}; uid=${rest%%:*}; caps=${rest#*:}
	init_body=$(tar xOf "$ROOTFS_TAR" "./etc/init.d/$init" 2>/dev/null || true)
	conf_body=$(tar xOf "$ROOTFS_TAR" "./etc/minijail/$name.conf" 2>/dev/null || true)
	# shellcheck disable=SC2016 # matched literally in the script text
	if printf '%s' "$init_body" | grep -qxF '. /usr/lib/mister/jail.sh' &&
		printf '%s' "$init_body" | grep -qxF "JAIL_COMM=\$DAEMON" &&
		printf '%s' "$init_body" | grep -qF 'jail_launch_unjailed /sbin/$DAEMON' &&
		printf '%s' "$conf_body" | grep -qxF "u = $uid" &&
		printf '%s' "$conf_body" | grep -qxF "c = $caps" &&
		printf '%s' "$conf_body" | grep -qxF 'e' &&
		tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep -q "^[a-z]*:x:$uid:"; then
		pass "$init runs $name jailed as uid $uid, caps $caps, no network, with the unjailed fallback"
	else
		fail "$init runs $name jailed as uid $uid, caps $caps, no network, with the unjailed fallback" \
			"etc/init.d/$init no longer sources the helper or lost its fallback, etc/minijail/$name.conf lost u = $uid, c = $caps or 'e', or uid $uid is not in etc/passwd"
	fi
done
# -- wpa_supplicant runs jailed per interface (docs/wifi-parity.md section 15), with the fallback.
# wpa_cli must carry patch 0001, or the daemon cannot answer it without CAP_DAC_OVERRIDE.
wpa_body=$(tar xOf "$ROOTFS_TAR" ./usr/libexec/mister/wpa-jail 2>/dev/null || true)
wpa_conf=$(tar xOf "$ROOTFS_TAR" ./etc/minijail/wpa_supplicant.conf 2>/dev/null || true)
wpa_ifaces=$(tar xOf "$ROOTFS_TAR" ./etc/network/interfaces 2>/dev/null || true)
# shellcheck disable=SC2016 # matched literally in the script text
if printf '%s' "$wpa_body" | grep -qxF '. /usr/lib/mister/jail.sh' &&
	printf '%s' "$wpa_body" | grep -qxF 'JAIL_ARGS_MATCH="-i $IFACE"' &&
	printf '%s' "$wpa_body" | grep -qF 'jail_launch_unjailed "$JAIL_EXEC" $WPA_ARGS' &&
	printf '%s' "$wpa_conf" | grep -qxF 'u = 8426' &&
	printf '%s' "$wpa_conf" | grep -qxF 'c = 0x3000' &&
	tar xOf "$ROOTFS_TAR" ./usr/sbin/wpa_cli 2>/dev/null | grep -aqF getgrnam &&
	[ "$(printf '%s' "$wpa_ifaces" | grep -cxF '    pre-up /usr/libexec/mister/wpa-jail start $IFACE')" = 2 ] &&
	! printf '%s' "$wpa_ifaces" | grep -q '^ *pre-up wpa_supplicant' &&
	tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep -q '^wpa:x:8426:'; then
	pass "wpa_supplicant starts through wpa-jail as uid 8426, caps 0x3000, with the unjailed fallback"
else
	fail "wpa_supplicant starts through wpa-jail as uid 8426, caps 0x3000, with the unjailed fallback" \
		"usr/libexec/mister/wpa-jail lost the helper, JAIL_ARGS_MATCH or its fallback, wpa_supplicant.conf lost u/c, wpa_cli lacks patches/wpa_supplicant/0001 (no getgrnam), a wlan stanza does not call wpa-jail, or wpa is not uid 8426"
fi
# The socket must stay out of the helper's root-only /run/syslogd.
if tar xOf "$ROOTFS_TAR" ./etc/init.d/S01syslogd 2>/dev/null | grep -qxF 'SOCK_DIR=/run/log' &&
	tar xOf "$ROOTFS_TAR" ./etc/minijail/bluetoothd.conf 2>/dev/null | grep -qxF 'bind-mount = /run/log'; then
	pass "/dev/log points into /run/log, and bluetoothd's jail can reach it"
else
	fail "/dev/log points into /run/log, and bluetoothd's jail can reach it" \
		"S01syslogd's SOCK_DIR or bluetoothd.conf's /run/log bind changed -- jailed daemons lose syslog"
fi
# syslogd keeps no /tmp in its jail (the logs live in /run/log, linked from /tmp), klogd
# cannot clear the kernel log, and root ignores what another user plants in /tmp.
sl_init=$(tar xOf "$ROOTFS_TAR" ./etc/init.d/S01syslogd 2>/dev/null || true)
kl_init=$(tar xOf "$ROOTFS_TAR" ./etc/init.d/S02klogd 2>/dev/null || true)
tmp_ctl=$(tar xOf "$ROOTFS_TAR" ./etc/sysctl.d/10-protected-tmp.conf 2>/dev/null || true)
# shellcheck disable=SC2016 # matched literally in the script text
if printf '%s' "$sl_init" | grep -qF -- '-n -O "$SOCK_DIR/messages"' &&
	! tar xOf "$ROOTFS_TAR" ./etc/minijail/syslogd.conf 2>/dev/null | grep -q '^[^#]*/tmp' &&
	printf '%s' "$kl_init" | grep -qxF 'JAIL_SECCOMP_RULES="syslog: arg0 == 0 || arg0 == 1 || arg0 == 2 || arg0 == 7 || arg0 == 8; return 1' &&
	printf '%s' "$tmp_ctl" | grep -qxF 'fs.protected_regular = 2' &&
	printf '%s' "$tmp_ctl" | grep -qxF 'fs.protected_symlinks = 1'; then
	pass "syslogd's jail has no /tmp, klogd's syslog() is filtered, /tmp protections are on"
else
	fail "syslogd's jail has no /tmp, klogd's syslog() is filtered, /tmp protections are on" \
		"S01syslogd lost -O \$SOCK_DIR/messages, syslogd.conf binds /tmp again, S02klogd's syslog rule changed, or etc/sysctl.d/10-protected-tmp.conf lost a value"
fi
# gpm runs jailed with CAP_SYS_ADMIN only, TIOCSTI refused (docs/minijail.md "gpm").
gpm_body=$(tar xOf "$ROOTFS_TAR" ./usr/libexec/mister/gpm-jail 2>/dev/null || true)
gpm_conf=$(tar xOf "$ROOTFS_TAR" ./etc/minijail/gpm.conf 2>/dev/null || true)
# shellcheck disable=SC2016 # matched literally in the script text
if tar xOf "$ROOTFS_TAR" ./etc/inittab 2>/dev/null | grep -qxF '::sysinit:/usr/libexec/mister/gpm-jail start' &&
	printf '%s' "$gpm_body" | grep -qxF '. /usr/lib/mister/jail.sh' &&
	printf '%s' "$gpm_body" | grep -qxF 'ioctl: arg1 != 0x5412; return 1"' &&
	printf '%s' "$gpm_body" | grep -qF 'jail_launch_unjailed "$JAIL_EXEC" $GPM_ARGS' &&
	printf '%s' "$gpm_conf" | grep -qxF 'u = 8427' &&
	printf '%s' "$gpm_conf" | grep -qxF 'c = 0x200000' &&
	printf '%s' "$gpm_conf" | grep -qxF 'e' &&
	tar xOf "$ROOTFS_TAR" ./usr/sbin/gpm 2>/dev/null | grep -aqF GPM_FOREGROUND &&
	tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep -q '^gpm:x:8427:'; then
	pass "inittab starts gpm through gpm-jail as uid 8427, CAP_SYS_ADMIN only, TIOCSTI refused"
else
	fail "inittab starts gpm through gpm-jail as uid 8427, CAP_SYS_ADMIN only, TIOCSTI refused" \
		"etc/inittab, usr/libexec/mister/gpm-jail, etc/minijail/gpm.conf or etc/passwd changed, or usr/sbin/gpm lacks patches/gpm/0001 (no GPM_FOREGROUND)"
fi
# Sinden's driver runs jailed as uid 8428, no capabilities, no network (docs/minijail.md).
if tar tf "$ROOTFS_TAR" ./usr/sbin/mister-sinden-lightgun >/dev/null 2>&1; then
	sl_body=$(tar xOf "$ROOTFS_TAR" ./usr/sbin/mister-sinden-lightgun 2>/dev/null || true)
	sl_conf=$(tar xOf "$ROOTFS_TAR" ./etc/minijail/sinden-lightgun.conf 2>/dev/null || true)
	# shellcheck disable=SC2016 # matched literally in the script text
	if printf '%s' "$sl_body" | grep -qxF '. /usr/lib/mister/jail.sh' &&
		printf '%s' "$sl_body" | grep -qF 'elif jail_prepare && jail_launch "$@"; then' &&
		printf '%s' "$sl_body" | grep -qF 'launch_unjailed "$@"' &&
		printf '%s' "$sl_body" | grep -qF 'JAIL_SECCOMP_RULES="socket: arg0 == 1 || arg0 == 16 && arg2 == 15; return 97"' &&
		printf '%s' "$sl_conf" | grep -qxF 'u = 8428' &&
		printf '%s' "$sl_conf" | grep -qxF 'c = 0x0' &&
		printf '%s' "$sl_conf" | grep -qxF 'e' &&
		tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep -q '^sinden:x:8428:'; then
		pass "mister-sinden-lightgun runs Sinden's driver jailed as uid 8428, no capabilities, no network"
	else
		fail "mister-sinden-lightgun runs Sinden's driver jailed as uid 8428, no capabilities, no network" \
			"usr/sbin/mister-sinden-lightgun, etc/minijail/sinden-lightgun.conf or etc/passwd changed"
	fi
fi
bt_passwd=$(tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep '^bluetooth:' || true)
if [ "$(printf '%s' "$bt_passwd" | cut -d: -f3)" = 8423 ]; then
	pass "the bluetooth user is pinned to uid 8423 (board/mister/de10nano/users.table)"
else
	fail "the bluetooth user is pinned to uid 8423 (board/mister/de10nano/users.table)" \
		"etc/passwd has '${bt_passwd:-no bluetooth line}'"
fi
bt_dbus=$(tar xOf "$ROOTFS_TAR" ./etc/dbus-1/system.d/bluetoothd-jail.conf 2>/dev/null || true)
if printf '%s' "$bt_dbus" | grep -qF '<policy user="bluetooth">' &&
	printf '%s' "$bt_dbus" | grep -qF '<allow own="org.bluez"/>' &&
	printf '%s' "$bt_dbus" | grep -qF '<allow send_interface="org.bluez.Agent1"/>'; then
	pass "D-Bus lets the bluetooth user own org.bluez (etc/dbus-1/system.d/bluetoothd-jail.conf)"
else
	fail "D-Bus lets the bluetooth user own org.bluez" \
		"etc/dbus-1/system.d/bluetoothd-jail.conf missing or has no bluetooth policy -- the jailed daemon cannot get on the bus"
fi
bt_udev=$(tar xOf "$ROOTFS_TAR" ./etc/udev/rules.d/62-bluetoothd-jail.rules 2>/dev/null || true)
if printf '%s' "$bt_udev" | grep -qxF 'KERNEL=="uhid", GROUP="bluetooth", MODE="0660"' &&
	printf '%s' "$bt_udev" | grep -qF 'SUBSYSTEM=="hidraw", SUBSYSTEMS=="usb", ATTRS{idVendor}=="054c"'; then
	pass "udev gives the bluetooth group /dev/uhid (BLE HID) and USB Sony hidraw (sixaxis cable pairing)"
else
	fail "udev gives the bluetooth group /dev/uhid and USB Sony hidraw" \
		"etc/udev/rules.d/62-bluetoothd-jail.rules missing or changed -- BLE pads or DS3 cable pairing break under the jail"
fi

# =============================================================================
section "T5 — utility binaries closing the stock gap (docs/package-manifest.md §4c + §4f)"
# =============================================================================
# Highest-value binaries from each of the three T5 groups, plus regression
# guards for the BusyBox-applet collisions T5 found and fixed (board/mister/
# de10nano/busybox.fragment): a collision that "resolves" back to the BusyBox
# stub -- e.g. because a future edit re-enables the applet without noticing
# the real package already owns that path -- would be silent at build time
# (last install just wins) and only show up as a user running a crippled
# lsof/lsusb/mkdosfs/chvt/openvt at runtime. Presence alone does not catch
# that, so these checks additionally assert the shipped entry is NOT a
# busybox symlink where a real package is supposed to own the path.

# -- Group 1: paths stock ships as GNU coreutils ------------------------------
# History: T5 (§4c) first closed these by turning on eight BusyBox applets
# (stat/timeout/tac/shuf/comm/split/expand/groups). That was a reproduction of
# stock's GNU coreutils, not the stock binary. §4f now ships the real
# BR2_PACKAGE_COREUTILS and disables those applets, so the presence checks
# below are still valid but the provider is GNU coreutils -- asserted by the
# `not_busybox_symlink` block further down. `stat -c` remains the behavioural
# probe: it is the single most common scripted use, and it must keep working
# now that BusyBox's FEATURE_STAT_FORMAT is no longer in the picture.
require_present "usr/bin/stat" "stat"
require_present "usr/bin/timeout" "timeout"
if [ -z "$QEMU_ARM" ]; then
	skip "stat -c works (GNU coreutils)" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/stat" ]; then
	skip "stat -c works (GNU coreutils)" "$TARGET/usr/bin/stat not present in output/target"
elif qemu_target "$TARGET/usr/bin/stat" -c '%s' "$TARGET/usr/bin/stat" >/dev/null 2>&1; then
	pass "stat -c works (GNU coreutils)"
else
	fail "stat -c works (GNU coreutils)" "stat -c '%s' failed -- the shipped stat does not accept GNU coreutils' -c"
fi
for spec in "usr/bin/tac:tac" "usr/bin/shuf:shuf" "usr/bin/comm:comm" "usr/bin/split:split" "usr/bin/expand:expand" "usr/bin/groups:groups" "usr/bin/nc:nc"; do
	path="${spec%%:*}"; label="${spec##*:}"
	require_present "$path" "$label"
done
# Stock ships TWO names for netcat -- usr/bin/netcat (a real GNU Netcat 0.7.1
# ELF) and usr/bin/nc -> netcat beside it. BusyBox provides the second name
# only through its own separate alias applet (CONFIG_NETCAT, default n
# upstream: networking/nc.c:17-21), so this guards the easy-to-lose half of
# that pair -- CONFIG_NC=y alone satisfies the `nc` check above while leaving
# `netcat` a command-not-found. Substitution, not reproduction: our provider is
# BusyBox's nc, not GNU Netcat -- see board/mister/de10nano/busybox.fragment.
require_present "usr/bin/netcat" "netcat (BusyBox CONFIG_NETCAT alias -- stock's second name for the same command)"

# -- Group 2: wpa_supplicant CLI sub-options -----------------------------------
# Highest value-per-byte item in T5 and squarely WiFi work (P3.4/docs/wifi-
# parity.md territory) -- both are sub-options of the wpa_supplicant package
# already built for this image, not a new package.
require_present "usr/sbin/wpa_cli" "wpa_cli"
require_present "usr/sbin/wpa_passphrase" "wpa_passphrase"

# -- Group 3: the highest-value packages, one binary each ---------------------
# On a games console, joystick calibration/force-feedback tooling
# (linuxconsoletools) is arguably the single most valuable item in the whole
# T5 pass; 7-Zip is the highest-priority archival tool (MiSTer release
# archives are .7z -- without this, on-device extraction was impossible);
# dosfstools/exfatprogs are what a USB stick actually gets reformatted with.
require_present "usr/bin/jstest" "jstest (linuxconsoletools joystick calibration)"
require_present "usr/bin/fftest" "fftest (linuxconsoletools force-feedback test)"
require_present "usr/sbin/fsck.vfat" "fsck.vfat (dosfstools compat symlink)"
require_present "usr/sbin/mkfs.vfat" "mkfs.vfat (dosfstools compat symlink)"
require_present "usr/sbin/fatlabel" "fatlabel (dosfstools)"
require_present "usr/sbin/mkfs.exfat" "mkfs.exfat (exfatprogs)"
require_present "usr/sbin/fsck.exfat" "fsck.exfat (exfatprogs)"
# 7z support: upstream 7-Zip (package/7zip), NOT p7zip -- ADR 0023. Three
# things get asserted because three different mistakes are possible here.
require_present "usr/bin/7zz" "7zz (7-Zip 26.02, upstream -- replaced p7zip)"
# (1) BOTH aliases must resolve to 7zz, and each must be a SYMLINK. `7za` is
# the name a decade of community scripts reach for (every MiSTer that has ever
# updated has a /media/fat/linux/7za). `7zr` is subtler and matters more: it is
# the ONLY 7-Zip name stock's rootfs provides, so it is what a script written
# against stock calls. A broken alias is invisible until one of them runs.
#
# Requiring a symlink is what makes this double as the p7zip-regression guard.
# Buildroot never un-installs, so a target tree built before the swap keeps
# p7zip's REAL usr/bin/7zr ELF, and the image would then ship two different 7z
# implementations of two different vintages -- silent, because both "work". A
# bare presence check cannot tell those apart; "is a symlink to 7zz" can.
for sevenzip_alias in 7za 7zr; do
	if ! tar_has "usr/bin/$sevenzip_alias"; then
		fail "usr/bin/$sevenzip_alias alias -> 7zz present" "usr/bin/$sevenzip_alias not in rootfs.tar"
		continue
	fi
	sevenzip_entry=$(tar tvf "$ROOTFS_TAR" -- "./usr/bin/$sevenzip_alias" 2>/dev/null | head -1)
	sevenzip_link=${sevenzip_entry##*-> }
	case "$sevenzip_entry" in
	*'-> '*)
		if [ "$sevenzip_link" = "7zz" ]; then
			pass "usr/bin/$sevenzip_alias is a symlink -> 7zz"
		else
			fail "usr/bin/$sevenzip_alias symlink -> 7zz" "points at '$sevenzip_link', expected 7zz"
		fi ;;
	*)
		fail "usr/bin/$sevenzip_alias is a symlink -> 7zz" \
			"it is a REAL FILE, not a symlink -- almost certainly p7zip's own binary left behind by a pre-ADR-0023 target tree; run 'make p7zip-dirclean' and delete it ($sevenzip_entry)" ;;
	esac
done

# -- The payload 7za: output/images/7za, NOT a rootfs file --------------------
# This is the one that ends up at /media/fat/linux/7za on the persistent exFAT
# partition, via release.yml's files/linux/ payload and mk-sdcard.sh's
# mister-payload/linux/. Its absence silently restores the old behaviour --
# the Downloader fetching p7zip 16.02 (2016) off the internet -- so it is
# checked here rather than only in the release job.
if [ ! -f "$IMAGES/7za" ]; then
	fail "output/images/7za present (payload 7-Zip for /media/fat/linux/7za)" \
		"$IMAGES/7za missing -- package/7zip's INSTALL_IMAGES step did not run"
else
	# STATIC is a requirement, not an optimization: this binary outlives the
	# rootfs that installed it (u-boot.txt _vN rollback, a rollback to a stock
	# image on glibc ~2.32, or a stock user's Downloader run after having once
	# installed our release). Dynamically linked, it dies at exec with
	# GLIBC_2.xx-not-found and the Linux update fails at its first `7za t`.
	# Checked structurally (no INTERP segment, no NEEDED entries) rather than
	# by parsing `file`, which words this differently across versions.
	payload_interp=$(readelf -l "$IMAGES/7za" 2>/dev/null | grep -c INTERP || true)
	payload_needed=$(readelf -d "$IMAGES/7za" 2>/dev/null | grep -c NEEDED || true)
	payload_arch=$(readelf -h "$IMAGES/7za" 2>/dev/null | awk -F: '/Machine:/{print $2}' | tr -d ' ')
	if [ "$payload_interp" = "0" ] && [ "$payload_needed" = "0" ]; then
		pass "output/images/7za is statically linked (survives a rootfs rollback)"
	else
		fail "output/images/7za is statically linked" \
			"INTERP segments=$payload_interp, NEEDED entries=$payload_needed (both must be 0)"
	fi
	if [ "$payload_arch" = "ARM" ]; then
		pass "output/images/7za is a target-ARM ELF (Machine: ARM)"
	else
		fail "output/images/7za is a target-ARM ELF" "Machine reads '$payload_arch', expected ARM"
	fi

	# The behavioural contract, run against the real artifact: the EXACT command
	# pair linux_updater.py issues -- `7za t <archive>` then
	# `7za x -y <archive> files/linux/* -o<dir>`. The wildcard is the subtle
	# part: the on-device shell leaves `files/linux/*` unexpanded (no such dir
	# in its cwd) and passes it through literally, so 7-Zip's OWN pattern
	# matching decides what comes out. A regression there would extract the
	# whole archive -- including files/MiSTer, which the Downloader must never
	# overwrite -- and no exit code would reveal it. Self-round-trip, so no
	# host 7z is needed; cross-version compat against the pinned 2016 binary is
	# release.yml's qemu-arm step (docs/downloader-contract.md §4).
	if [ -z "$QEMU_ARM" ]; then
		skip "payload 7za runs the Downloader's t + x command pair" "qemu-arm not found on PATH"
	else
		sevenzip_work="$WORKDIR/7za-roundtrip"
		mkdir -p "$sevenzip_work/stage/files/linux" "$sevenzip_work/out"
		echo payload > "$sevenzip_work/stage/files/linux/linux.img"
		echo payload > "$sevenzip_work/stage/files/linux/zImage_dtb"
		echo decoy   > "$sevenzip_work/stage/files/MiSTer"
		# Read the whole banner block, not one line: 7-Zip's first stdout line
		# is EMPTY (the version is on line 2), and p7zip's giveaway "p7zip
		# Version ..." line is its line 2 -- so any single-line read is wrong
		# for one of the two. Both binaries print this to stdout, not stderr.
		sevenzip_banner=$("$QEMU_ARM" "$IMAGES/7za" 2>/dev/null | head -4)
		sevenzip_ver=$(printf '%s\n' "$sevenzip_banner" | grep -m1 -- '7-Zip')
		case "$sevenzip_banner" in
		*p7zip*)
			fail "payload 7za is upstream 7-Zip, not p7zip" "reports: ${sevenzip_ver:-$sevenzip_banner}" ;;
		*"7-Zip"*)
			pass "payload 7za self-reports upstream 7-Zip ($sevenzip_ver)" ;;
		*)
			fail "payload 7za self-reports upstream 7-Zip" "unrecognised banner: ${sevenzip_banner:-<no output>}" ;;
		esac
		if ( cd "$sevenzip_work/stage" && "$QEMU_ARM" "$IMAGES/7za" a -mx=1 -m0=lzma2 -ms=on ../t.7z files/ ) >/dev/null 2>&1 \
			&& "$QEMU_ARM" "$IMAGES/7za" t "$sevenzip_work/t.7z" >/dev/null 2>&1 \
			&& "$QEMU_ARM" "$IMAGES/7za" x -y "$sevenzip_work/t.7z" 'files/linux/*' -o"$sevenzip_work/out" >/dev/null 2>&1
		then
			sevenzip_got=$(cd "$sevenzip_work/out" && find . -type f | sed 's|^\./||' | LC_ALL=C sort | tr '\n' ' ')
			if [ "$sevenzip_got" = "files/linux/linux.img files/linux/zImage_dtb " ]; then
				pass "payload 7za: t + x -y 'files/linux/*' extracts exactly files/linux/ (files/MiSTer untouched)"
			else
				fail "payload 7za: x -y 'files/linux/*' extracts ONLY files/linux/" \
					"got: ${sevenzip_got:-<nothing>}"
			fi
		else
			fail "payload 7za runs the Downloader's a/t/x command sequence" "one of a, t or x exited nonzero under qemu-arm"
		fi
	fi
fi
# ntfsprogs SPLITS across bindir and sbindir, and not the way the package name
# suggests -- get this backwards and the gate fails deterministically on the
# first real build (it did, in review, before this was corrected).
# ntfsprogs/Makefile.am:17 `bin_PROGRAMS = ntfsfix ntfsinfo ntfscluster ntfsls
# ntfscat ntfscmp` -> /usr/bin, while :18's `sbin_PROGRAMS = mkntfs ntfslabel
# ntfsundelete ntfsresize ntfsclone ntfscp` -> /usr/sbin, plus the
# install-exec-hook at :166-169 symlinking mkfs.ntfs -> mkntfs there.
# ntfs-3g.mk passes no --exec-prefix override (unlike dosfstools.mk:13), so
# bindir really is /usr/bin. Stock lands identically: work/imgroot has
# usr/bin/ntfsfix and usr/sbin/{mkntfs,mkfs.ntfs}, and no usr/sbin/ntfsfix.
require_present "usr/sbin/mkfs.ntfs" "mkfs.ntfs (ntfs-3g NTFSPROGS -- found missing despite BR2_PACKAGE_NTFS_3G already being on, see defconfig)"
require_present "usr/bin/ntfsfix" "ntfsfix (ntfs-3g NTFSPROGS -- /usr/bin, not /usr/sbin; see the path-split note above)"
require_present "usr/bin/dtc" "dtc (BR2_PACKAGE_DTC_PROGRAMS -- library-only before T5)"
require_present "usr/bin/loadkeys" "loadkeys (kbd -- what makes the guarded inittab line + T3's etc/kbd.map actually load)"
require_present "usr/bin/setfont" "setfont (kbd)"
require_present "usr/bin/htop" "htop"
require_present "usr/bin/btop" "btop"
require_present "usr/bin/ncdu" "ncdu"
require_present "usr/bin/fd" "fd"
require_present "usr/bin/rg" "ripgrep"
require_present "usr/bin/pv" "pv"
require_present "usr/bin/tmux" "tmux"

# -- Regression guards: the BusyBox-applet collisions T5 found and fixed ------
not_busybox_symlink "usr/bin/lsof" "lsof"
not_busybox_symlink "usr/bin/lsusb" "lsusb"
not_busybox_symlink "usr/sbin/mkdosfs" "mkdosfs (dosfstools compat symlink)"
not_busybox_symlink "usr/bin/chvt" "chvt (kbd)"
not_busybox_symlink "usr/bin/openvt" "openvt (kbd)"
not_busybox_symlink "usr/bin/deallocvt" "deallocvt (kbd)"
not_busybox_symlink "usr/bin/setkeycodes" "setkeycodes (kbd)"

# -- The eighth collision, found by a user rather than by T5 (issue #130) -----
# T5 swept for applets clashing with packages it was ADDING; it never looked at
# a package stock ships that this image had DROPPED and BusyBox covered by the
# same name. `wget` was exactly that, and shipped as a crippled applet with no
# https support at all until 2026-09-01. See docs/package-manifest.md §4d.
# Three checks, because each catches a different way of regressing:
#   1. provider  -- BR2_PACKAGE_WGET off again (or CONFIG_WGET back on) would
#      silently hand usr/bin/wget back to BusyBox.
not_busybox_symlink "usr/bin/wget" "wget (GNU wget -- issue #130, https support)"
#   2. /etc/wgetrc -- installed by the GNU wget package only; the BusyBox applet
#      neither ships nor reads it, so this distinguishes the two providers by
#      something other than the binary itself -- stock has it, see
#      docs/stock-inventory/20250402/etc-configs.md:1097
require_present "etc/wgetrc" "/etc/wgetrc (GNU wget's config -- BusyBox's applet never reads one)"
#   3. +https    -- the actual bug. GNU wget's --version banner prints a feature
#      line of +/-flags; a wget built --without-ssl still installs, still owns
#      the path, and still ships wgetrc, so checks 1 and 2 would both pass while
#      https stayed broken. This is the only one that would have caught #130.
#      Deliberately NOT written as `qemu_target ... | grep -q`: a pipeline only
#      reports grep's status, so a qemu/loader/sysroot problem (empty output)
#      would be indistinguishable from the https regression and would send the
#      reader after the wrong bug -- the one failure mode this check exists to
#      name precisely. Run and test separately instead.
#      `--version` exits 0 even when wget warns on stderr that it cannot read
#      /etc/wgetrc -- which it DOES under qemu, because the file is not
#      root-owned in output/target and wget's startup-file security check
#      rejects it. Verified (exit 0, banner still on stdout), so the status
#      test below is safe; do not "fix" that warning by dropping the check.
if [ -z "$QEMU_ARM" ]; then
	skip "wget has https support (+https)" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/wget" ]; then
	skip "wget has https support (+https)" "$TARGET/usr/bin/wget not present in output/target"
else
	wget_ver="$WORKDIR/wget-version.txt"
	if ! qemu_target "$TARGET/usr/bin/wget" --version >"$wget_ver" 2>/dev/null; then
		fail "wget --version runs under qemu-arm" \
			"could not execute $TARGET/usr/bin/wget (loader/sysroot problem, not an https finding) -- +https NOT verified"
	elif grep -q -- '+https' "$wget_ver"; then
		pass "wget has https support (+https)"
	else
		fail "wget has https support (+https)" \
			"ran, but --version reports no +https -- built --without-ssl? banner: $(head -1 "$wget_ver")"
	fi
fi

# -- The ninth collision, found by a user rather than by T5 (issue #279) ------
# Stock ships GNU tar at usr/bin/tar; this image shipped only the BusyBox
# applet, whose CONFIG_FEATURE_SEAMLESS_GZ was off, so `tar -zxvf foo.tgz` died
# with "tar: invalid option -- 'z'". Stock's own BusyBox tar applet rejects -z
# too -- the working stock command was the GNU binary. Two checks, because
# each catches a different way of regressing:
#   1. provider  -- BR2_PACKAGE_TAR off again (or CONFIG_TAR back on) would
#      silently hand usr/bin/tar back to BusyBox.
not_busybox_symlink "usr/bin/tar" "tar (GNU tar -- issue #279, gzip support)"
#   2. behavior  -- provider alone is not enough: extract a real .tgz with the
#      exact -zxvf shape the issue reports and compare the payload.
if [ -z "$QEMU_ARM" ]; then
	skip "GNU tar -z extracts a .tgz (issue #279)" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/tar" ]; then
	skip "GNU tar -z extracts a .tgz (issue #279)" "$TARGET/usr/bin/tar not present in output/target"
else
	tar_ver="$WORKDIR/tar-version.txt"
	tgz="$WORKDIR/mister-tar-gzip-probe.tgz"
	tgz_name="mister-tar-gzip-probe.txt"
	tgz_out="$WORKDIR/mister-tar-gzip-extract"
	printf 'issue 279: tar -z probe\n' > "$WORKDIR/$tgz_name"
	mkdir -p "$tgz_out"
	tar czf "$tgz" -C "$WORKDIR" "$tgz_name"
	if ! qemu_target "$TARGET/usr/bin/tar" --version >"$tar_ver" 2>/dev/null; then
		fail "GNU tar --version runs under qemu-arm" \
			"could not execute $TARGET/usr/bin/tar (loader/sysroot problem, not a gzip finding)"
	elif ! grep -q 'GNU tar' "$tar_ver"; then
		fail "usr/bin/tar is GNU tar (issue #279)" \
			"provider is not GNU tar: $(head -1 "$tar_ver")"
	elif ! qemu_target "$TARGET/usr/bin/tar" -zxvf "$tgz" -C "$tgz_out" >"$WORKDIR/tar-gzip.log" 2>&1; then
		fail "GNU tar -z extracts a .tgz (issue #279)" \
			"tar -zxvf failed: $(head -2 "$WORKDIR/tar-gzip.log" | tr '\n' ' ')"
	elif ! cmp -s "$WORKDIR/$tgz_name" "$tgz_out/$tgz_name"; then
		fail "GNU tar -z extracts a .tgz (issue #279)" "extracted payload differs from source"
	else
		pass "GNU tar -z extracts a .tgz (issue #279)"
	fi
fi

# -- Stock binary parity Tier 1 + BlueZ (docs/package-manifest.md §4f) --------
# Same shape as the tar/wget checks above, at group scale: the Tier 1 packages
# replace BusyBox symlinks with stock's real providers, so (a) the provider at
# each path must not resolve back to busybox, (b) paths that were absent before
# must actually be installed, and (c) the binaries must execute and identify
# themselves as the expected implementation -- a stale or wrong build can own
# the path without being the stock binary.

# (a1) GNU coreutils samples. The 84 applets in the fragment's coreutils block
# cover the names BusyBox used to own; these samples include multi-call-binary
# paths, the 18 previously-absent names (pr/join/stdbuf/users/vdir) and the
# relocated chroot.
not_busybox_symlink "usr/bin/coreutils" "coreutils (multi-call GNU coreutils)"
not_busybox_symlink "usr/bin/ls" "ls (GNU coreutils)"
not_busybox_symlink "usr/bin/cat" "cat (GNU coreutils)"
not_busybox_symlink "usr/bin/pr" "pr (GNU coreutils -- previously absent)"
not_busybox_symlink "usr/bin/join" "join (GNU coreutils -- previously absent)"
not_busybox_symlink "usr/bin/stdbuf" "stdbuf (GNU coreutils -- previously absent)"
not_busybox_symlink "usr/bin/users" "users (GNU coreutils -- previously absent)"
not_busybox_symlink "usr/bin/vdir" "vdir (GNU coreutils -- previously absent)"
not_busybox_symlink "usr/sbin/chroot" "chroot (GNU coreutils)"
not_busybox_symlink "usr/bin/uptime" "uptime (GNU coreutils)"

# (a2) Restored provider groups: gzip, less, findutils, ncurses, OpenSSL,
# util-linux ipcmk, unzip/dos2unix/whois, net-tools, iputils, BlueZ.
not_busybox_symlink "usr/bin/less" "less"
not_busybox_symlink "usr/bin/find" "find (GNU findutils)"
not_busybox_symlink "usr/bin/xargs" "xargs (GNU findutils)"
not_busybox_symlink "usr/bin/gzip" "gzip (GNU gzip)"
not_busybox_symlink "usr/bin/zgrep" "zgrep (GNU gzip helper -- previously absent)"
not_busybox_symlink "usr/bin/clear" "clear (ncurses)"
not_busybox_symlink "usr/bin/reset" "reset (ncurses)"
not_busybox_symlink "usr/bin/openssl" "openssl (OpenSSL CLI)"
not_busybox_symlink "usr/bin/ipcmk" "ipcmk (util-linux, own IPCMK gate)"
not_busybox_symlink "usr/bin/unzip" "unzip"
not_busybox_symlink "usr/bin/dos2unix" "dos2unix"
not_busybox_symlink "usr/bin/mkpasswd" "mkpasswd (whois)"
not_busybox_symlink "usr/sbin/ifconfig" "ifconfig (net-tools)"
not_busybox_symlink "usr/bin/netstat" "netstat (net-tools)"
# net-tools upstream installs ifconfig/route to bin and arp to sbin; Buildroot's
# install hook (active because BR2_ROOTFS_MERGED_BIN is unset) then moves
# ifconfig/route from bin to sbin. With merged usr that lands all three under
# /usr/sbin, which is also stock's location. iputils' hook likewise moves arping
# to /usr/sbin. Do not "fix" these to a symmetric-looking list.
not_busybox_symlink "usr/sbin/route" "route (net-tools)"
not_busybox_symlink "usr/sbin/arp" "arp (net-tools)"
not_busybox_symlink "usr/bin/ping" "ping (iputils)"
not_busybox_symlink "usr/bin/ping6" "ping6 (iputils)"
not_busybox_symlink "usr/sbin/arping" "arping (iputils)"
not_busybox_symlink "usr/bin/btmon" "btmon (BlueZ monitor)"
not_busybox_symlink "usr/lib/udev/hid2hci" "hid2hci (BlueZ, installed into udevdir)"

# (a3) The five util-linux paths that were still BusyBox in the built tree, and
# the two ifupdown scripts -- the same last-install-wins hazard.
not_busybox_symlink "usr/sbin/fsck" "fsck (util-linux)"
not_busybox_symlink "usr/bin/lsblk" "lsblk (util-linux)"
not_busybox_symlink "usr/bin/uuidgen" "uuidgen (util-linux)"
not_busybox_symlink "usr/bin/linux32" "linux32 (util-linux setarch symlink)"
not_busybox_symlink "usr/bin/linux64" "linux64 (util-linux setarch symlink)"
not_busybox_symlink "usr/sbin/ifup" "ifup (ifupdown)"
not_busybox_symlink "usr/sbin/ifdown" "ifdown (ifupdown)"

# (a4) kill: util-linux (stock's provider), not the coreutils symlink external.mk now suppresses.
kill_line=$(tar tvf "$ROOTFS_TAR" -- ./usr/bin/kill 2>/dev/null | head -1)
if [ "${kill_line#-}" != "$kill_line" ] && tar xOf "$ROOTFS_TAR" ./usr/bin/kill 2>/dev/null | grep -aqF 'util-linux'; then
	pass "usr/bin/kill is util-linux's ELF (as on stock), not coreutils"
else
	fail "usr/bin/kill is util-linux's ELF (as on stock), not coreutils" "got: ${kill_line:-missing}"
fi

# (a5) gpm's version comes from its changelog, not `git describe` of the build checkout (patches/gpm/0002).
gpm_strings=$(tar xOf "$ROOTFS_TAR" ./usr/sbin/gpm 2>/dev/null | strings -a)
if printf '%s\n' "$gpm_strings" | grep -qxF 'gpm 1.20.7' && ! printf '%s\n' "$gpm_strings" | grep -qE '^gpm v[0-9]{4}\.'; then
	pass "gpm reports its release version (1.20.7), not the build checkout's git tag"
else
	fail "gpm reports its release version (1.20.7), not the build checkout's git tag" \
		"usr/sbin/gpm lacks 'gpm 1.20.7' or embeds a vYYYY. tag -- patches/gpm/0002 not applied, or gpm bumped"
fi

# (b) Paths that did not exist at all before this pass (not merely BusyBox).
for spec in \
	"usr/bin/pr:pr (GNU coreutils)" \
	"usr/bin/stdbuf:stdbuf (GNU coreutils)" \
	"usr/bin/zgrep:zgrep (GNU gzip helper)" \
	"usr/bin/tic:tic (ncurses target progs)" \
	"usr/bin/infocmp:infocmp (ncurses target progs)" \
	"usr/bin/tput:tput (ncurses target progs)" \
	"usr/bin/tset:tset (ncurses target progs)" \
	"usr/bin/openssl:openssl (OpenSSL CLI)" \
	"usr/bin/ipcmk:ipcmk (util-linux IPCMK)" \
	"usr/bin/btmon:btmon (BlueZ monitor)" \
	"usr/lib/udev/hid2hci:hid2hci (BlueZ hid2hci)"
do
	require_present "${spec%%:*}" "${spec#*:}"
done

# (c) Functional identity checks. Presence/provider alone cannot tell a stale
# build from the expected upstream implementation, so each binary is executed
# under qemu-arm and asked to identify itself.
for spec in \
	"usr/bin/coreutils:GNU coreutils:coreutils --version reports GNU coreutils" \
	"usr/bin/ls:GNU coreutils:ls --version reports GNU coreutils" \
	"usr/bin/less:less:less --version reports less" \
	"usr/bin/find:GNU findutils:find --version reports GNU findutils" \
	"usr/bin/gzip:gzip:gzip --version reports gzip"
do
	tier1_path=${spec%%:*}
	tier1_rest=${spec#*:}
	tier1_want=${tier1_rest%%:*}
	tier1_label=${tier1_rest#*:}
	if [ -z "$QEMU_ARM" ]; then
		skip "$tier1_label" "qemu-arm not found on PATH"
	elif [ ! -x "$TARGET/$tier1_path" ]; then
		skip "$tier1_label" "$TARGET/$tier1_path not present in output/target"
	else
		tier1_out="$WORKDIR/tier1-$(basename "$tier1_path")-version.txt"
		if ! qemu_target "$TARGET/$tier1_path" --version >"$tier1_out" 2>/dev/null; then
			fail "$tier1_label" \
				"could not execute $TARGET/$tier1_path (loader/sysroot problem, not a provider finding)"
		elif grep -qF -- "$tier1_want" "$tier1_out"; then
			pass "$tier1_label"
		else
			fail "$tier1_label" \
				"--version does not mention '$tier1_want': $(head -1 "$tier1_out")"
		fi
	fi
done
if [ -z "$QEMU_ARM" ]; then
	skip "openssl version runs (OpenSSL CLI)" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/openssl" ]; then
	skip "openssl version runs (OpenSSL CLI)" "$TARGET/usr/bin/openssl not present in output/target"
else
	tier1_out="$WORKDIR/tier1-openssl-version.txt"
	if ! qemu_target "$TARGET/usr/bin/openssl" version >"$tier1_out" 2>&1; then
		fail "openssl version runs (OpenSSL CLI)" \
			"openssl version exited nonzero: $(head -1 "$tier1_out")"
	elif grep -q 'OpenSSL' "$tier1_out"; then
		pass "openssl version runs (OpenSSL CLI)"
	else
		fail "openssl version runs (OpenSSL CLI)" \
			"unexpected output: $(head -1 "$tier1_out")"
	fi
fi

# =============================================================================
section "P3.5 — Bluetooth parity"
# =============================================================================

if tar_has "etc/bluetooth/main.conf"; then
	main_conf="$WORKDIR/main.conf"
	tar xOf "$ROOTFS_TAR" ./etc/bluetooth/main.conf > "$main_conf" 2>/dev/null
	bt_missing=""
	grep -qE '^Name[[:space:]]*=[[:space:]]*MiSTer[[:space:]]*$'                       "$main_conf" || bt_missing="$bt_missing Name=MiSTer"
	grep -qE '^FastConnectable[[:space:]]*=[[:space:]]*true[[:space:]]*$'               "$main_conf" || bt_missing="$bt_missing FastConnectable=true"
	grep -qE '^Privacy[[:space:]]*=[[:space:]]*off[[:space:]]*$'                        "$main_conf" || bt_missing="$bt_missing Privacy=off"
	grep -qE '^JustWorksRepairing[[:space:]]*=[[:space:]]*always[[:space:]]*$'          "$main_conf" || bt_missing="$bt_missing JustWorksRepairing=always"
	grep -qE '^AutoEnable[[:space:]]*=[[:space:]]*true[[:space:]]*$'                    "$main_conf" || bt_missing="$bt_missing AutoEnable=true"
	if [ -z "$bt_missing" ]; then
		pass "bluetooth main.conf: all 5 stock settings present"
	else
		fail "bluetooth main.conf: all 5 stock settings present" "missing/mismatched:$bt_missing"
	fi
else
	fail "bluetooth main.conf: all 5 stock settings present" "etc/bluetooth/main.conf not in rootfs.tar"
fi

# input.conf -- the HID half. Both settings are asserted with their VALUES, not
# merely "the file exists": each is also BlueZ's compiled-in default for one of
# the two, so a silently-empty or reverted file would otherwise look identical
# to a correct one on the ClassicBondedOnly side and be invisible here.
if tar_has "etc/bluetooth/input.conf"; then
	input_conf="$WORKDIR/input.conf"
	tar xOf "$ROOTFS_TAR" ./etc/bluetooth/input.conf > "$input_conf" 2>/dev/null

	# Kernel HIDP, not uhid: stock parity, keeps bluetoothd out of the
	# per-report data path, and repairs Main_MiSTer's bt_auto_disconnect
	# (input.cpp:4156 matches "bluetooth" in the sysfs path, which uhid's
	# /sys/devices/virtual/misc/uhid/... never contains).
	if grep -qE '^UserspaceHID[[:space:]]*=[[:space:]]*false[[:space:]]*$' "$input_conf"; then
		pass "bluetooth input.conf: UserspaceHID=false (kernel HIDP)"
	else
		fail "bluetooth input.conf: UserspaceHID=false (kernel HIDP)" \
			"not set; BlueZ defaults to uhid, which is the opposite of stock"
	fi

	# The security-relevant one. DS3/SIXAXIS support comes from bluez's own
	# CablePairing series (upstream in 5.83, and in the 5.86 Buildroot 2026.08
	# pins), NOT from disabling this -- flipping it false would drop the
	# encryption requirement for every BR/EDR HID device (CVE-2023-45866).
	if grep -qE '^ClassicBondedOnly[[:space:]]*=[[:space:]]*true[[:space:]]*$' "$input_conf"; then
		pass "bluetooth input.conf: ClassicBondedOnly=true (CVE-2023-45866 mitigation intact)"
	else
		fail "bluetooth input.conf: ClassicBondedOnly=true (CVE-2023-45866 mitigation intact)" \
			"not set to true -- if this was flipped to fix DS3 pairing, the supported route is bluez's own CablePairing series (already in the pinned bluez), which fixes it WITHOUT weakening every other BR/EDR HID device"
	fi
else
	fail "bluetooth input.conf present" "etc/bluetooth/input.conf not in rootfs.tar"
fi

# The CablePairing series is actually in the bluez source tree we build.
# Asserted against the BUILD TREE rather than the rootfs, because none of it is
# visible in a shipped file: bluetoothd's behaviour changes, its name and size
# do not. Without this, the series going missing would produce a perfectly
# green build in which a DS3 simply cannot connect over Bluetooth.
#
# WHAT THIS GUARDS CHANGED WITH THE 2026.08 BUMP, but the check did not. The
# series used to arrive as backports under
# board/mister/de10nano/patches/bluez5_utils/, because Buildroot pinned bluez
# 5.79 and the series landed upstream in 5.83; the gate then meant "our patches
# applied". Buildroot 2026.08 pins 5.86, which contains all of it, so that
# directory was deleted and the gate now means "the pinned bluez still carries
# it" -- a downgrade, a vendor fork, or a bluez that ever drops the series
# fails here instead of shipping silently. Deliberately kept: the assertion is
# on BEHAVIOUR reaching the tree, so it never had to care which mechanism put
# it there.
#
# CHOOSE THE MARKER CAREFULLY -- the obvious one is wrong. An earlier revision
# of this check grepped for BT_IO_SEC_LOW, which is VACUOUS: that string was
# already present in pristine 5.79 (profiles/input/server.c:274), and is in
# fact the very line the series replaces. The check passed identically whether
# the series was present or not -- inverted, if anything, since it matched most
# reliably on a tree WITHOUT it.
#
# server_set_cable_pairing comes only from the series and appeared nowhere in
# pristine 5.79 (verified against the unpatched tarball, along with
# get_necessary_sec_level, device_is_cable_pairing and
# btd_adapter_has_cable_pairing_devices -- any of the four would do).
#
# Same glob-into-an-array idiom as the CONFIG_NFSD gate below -- but note a
# stale sibling build dir from a version bump is REAL here (Buildroot never
# removes the old one), so the newest directory is chosen rather than demanding
# exactly one.
bluez_dirs=()
for _d in "$BUILD_DIR"/build/bluez5_utils-[0-9]*; do
	[ -d "$_d" ] && bluez_dirs+=("$_d")
done
if [ "${#bluez_dirs[@]}" -eq 0 ]; then
	skip "bluez CablePairing series present (DS3 over Bluetooth)" \
		"no $BUILD_DIR/build/bluez5_utils-[0-9]* directory found"
else
	# Newest by version sort, so a leftover tree from a previous pin does not
	# decide the verdict.
	bluez_newest=$(printf '%s\n' "${bluez_dirs[@]}" | sort -V | tail -1)
	if grep -q 'server_set_cable_pairing' "$bluez_newest/profiles/input/server.c" 2>/dev/null; then
		pass "bluez CablePairing series present in $(basename "$bluez_newest") (DS3 over Bluetooth)"
	else
		fail "bluez CablePairing series present (DS3 over Bluetooth)" \
			"server_set_cable_pairing absent from $bluez_newest/profiles/input/server.c -- the pinned bluez does not carry the CablePairing series (upstream since 5.83), so a DS3 cannot connect. If bluez was downgraded below 5.83 the series must be backported again; see docs/bluetooth-parity.md"
	fi
fi

# The kernel side of UserspaceHID=false, read from the RESOLVED .config: without
# CONFIG_BT_HIDP the setting would strand BR/EDR HID entirely (bluetoothd would
# have no kernel HIDP to hand its L2CAP sockets to). linux.config is a minimal
# defconfig, so its silence on the symbol proves nothing -- same reasoning as the
# CONFIG_NFSD gate in the netfs section.
#
# Same glob-into-an-array idiom as the CONFIG_NFSD gate below, and for the same
# stated reason: an unmatched glob expands to the literal pattern, so anything
# other than exactly one match is a stale-tree condition worth reporting rather
# than globbing past.
bt_kconfigs=()
for _c in "$BUILD_DIR"/build/linux-[0-9]*/.config; do
	[ -f "$_c" ] && bt_kconfigs+=("$_c")
done
if [ "${#bt_kconfigs[@]}" -ne 1 ]; then
	skip "CONFIG_BT_HIDP enabled (required by input.conf's UserspaceHID=false)" \
		"expected exactly one $BUILD_DIR/build/linux-[0-9]*/.config, found ${#bt_kconfigs[@]}"
elif grep -qE '^CONFIG_BT_HIDP=[ym]$' "${bt_kconfigs[0]}"; then
	pass "CONFIG_BT_HIDP enabled (required by input.conf's UserspaceHID=false)"
else
	fail "CONFIG_BT_HIDP enabled (required by input.conf's UserspaceHID=false)" \
		"not set in ${bt_kconfigs[0]} -- kernel HIDP is unavailable, so UserspaceHID=false would strand BR/EDR HID entirely"
fi

# =============================================================================
section "P3.6 — Samba parity"
# =============================================================================

for spec in "usr/sbin/smbd:smbd" "usr/sbin/nmbd:nmbd"; do
	require_present "${spec%%:*}" "${spec##*:}"
done

if tar_has "etc/fstab"; then
	fstab="$WORKDIR/fstab"
	tar xOf "$ROOTFS_TAR" ./etc/fstab > "$fstab" 2>/dev/null
	if grep -qE '^tmpfs[[:space:]]+/var/cache/samba[[:space:]]+tmpfs' "$fstab"; then
		pass "/var/cache/samba tmpfs in fstab"
	else
		fail "/var/cache/samba tmpfs in fstab" "no matching fstab line"
	fi
else
	fail "/var/cache/samba tmpfs in fstab" "etc/fstab not in rootfs.tar"
fi

if [ -z "$QEMU_ARM" ]; then
	skip "testparm -s parses smb.conf clean" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/testparm" ] || [ ! -f "$TARGET/etc/samba/smb.conf" ]; then
	skip "testparm -s parses smb.conf clean" "output/target/usr/bin/testparm or /etc/samba/smb.conf not present (build target tree incomplete) -- config file presence still checked above"
else
	tp_out="$WORKDIR/testparm.out"
	qemu_target "$TARGET/usr/bin/testparm" -s "$TARGET/etc/samba/smb.conf" >"$tp_out" 2>&1
	sed 's/^/  /' "$tp_out"
	# testparm exits nonzero here purely because /var/lib/samba, /var/cache/samba,
	# etc. don't pre-exist as real directories in the static build tree -- they're
	# tmpfs mounts created at boot (S91smb, fstab), same pattern as every other
	# read-only-root writable-state path in this project (ADR 0011). Confirmed by
	# hand: pointing testparm's lock/state/cache/pid dirs at real tmp dirs makes
	# the SAME config parse with rc=0. So "parses clean" here means the actual
	# syntax-parse signal ("Loaded services file OK."), not the process exit code.
	if grep -q 'Loaded services file OK' "$tp_out" && ! grep -qi 'Unknown parameter\|syntax error' "$tp_out"; then
		pass "testparm -s parses smb.conf clean (via qemu-arm)"
	else
		fail "testparm -s parses smb.conf clean" "no 'Loaded services file OK' (or a syntax error) in output above"
	fi
fi

# =============================================================================
section "P3.7 — SSH & FTP parity"
# =============================================================================

if grep -qxF './etc/init.d/S50proftpd' "$TAR_LIST"; then
	mode=$(tar tvf "$ROOTFS_TAR" -- ./etc/init.d/S50proftpd 2>/dev/null | awk '{print $1; exit}')
	case "$mode" in
	-rwx*|-r-x*) pass "S50proftpd present and executable ($mode)" ;;
	*) fail "S50proftpd present and executable" "mode is '$mode', not executable" ;;
	esac
else
	fail "S50proftpd present and executable" "etc/init.d/S50proftpd not in rootfs.tar"
fi

require_present "etc/init.d/S50sshd" "S50sshd"

# A user's SSH key on the FAT partition must be honoured, so that key access
# survives an image update. Asserted on the SHIPPED sshd_config, not the
# overlay source, because the overlay only matters if it actually reaches the
# rootfs.
#
# WHY THIS GATE EXISTS: an update replaces linux.img wholesale, so a key under
# /root/.ssh -- which lives inside that file -- does not survive one. (/ is also
# read-only at boot and a fresh image ships no /root/.ssh at all; it becomes
# writable only via /etc/profile's remount on interactive login, so putting a
# key there by hand needs a login first -- circular when the key IS the login
# method.) /media/fat/config/authorized_keys is the only location a user can
# write from an ordinary PC (card reader, any OS) that the update process does
# not touch. Dropping this line would silently return every user to "your key
# is gone after each update", with nothing else failing.
#
# WHY /media/fat/config AND NOT /media/fat/linux: it is where the community
# already puts this file -- security_fixes.sh (MiSTer-devel/Scripts_MiSTer) has
# read it from there since v2.1, 2021-12-17. We shipped the linux/ path first
# and moved in issue #183; S50sshd migrates the old file once, on boot. The
# checks below pin BOTH halves of that: the new path must be listed, and the
# old one must NOT be (two live locations is the confusion #183 exists to end),
# and the migration must still be present in the shipped init script.
if tar_has "etc/ssh/sshd_config"; then
	sshd_conf="$WORKDIR/sshd_config"
	tar xOf "$ROOTFS_TAR" ./etc/ssh/sshd_config > "$sshd_conf" 2>/dev/null
	if grep -qE '^AuthorizedKeysFile[[:space:]].*[[:space:]]/media/fat/config/authorized_keys[[:space:]]*$' "$sshd_conf"; then
		pass "sshd_config: AuthorizedKeysFile includes /media/fat/config/authorized_keys (key survives an image update)"
	else
		fail "sshd_config: AuthorizedKeysFile includes /media/fat/config/authorized_keys" \
			"absent -- a user key placed on the FAT partition would be ignored, so SSH key access would be lost on every image update. Actual: $(grep -E '^AuthorizedKeysFile' "$sshd_conf" || echo '<no AuthorizedKeysFile line>')"
	fi

	if grep -qE '^AuthorizedKeysFile[[:space:]].*/media/fat/linux/authorized_keys' "$sshd_conf"; then
		fail "sshd_config: the pre-#183 /media/fat/linux path is not listed" \
			"still present -- #183 standardised on /media/fat/config, and keeping both live recreates exactly the 'which file does my key go in?' confusion the change removes. S50sshd migrates the old file; it must not also be read."
	else
		pass "sshd_config: the pre-#183 /media/fat/linux path is gone (one FAT location, not two)"
	fi

	# StrictModes must stay at its default (yes). The FAT path above satisfies it
	# only because the initramfs mounts with fmask=0022,dmask=0022
	# (board/mister/common/initramfs-overlay/init); an explicit 'StrictModes no'
	# would mean someone worked around a permissions problem instead of fixing it.
	if grep -qE '^StrictModes[[:space:]]+no' "$sshd_conf"; then
		fail "sshd_config: StrictModes not disabled" \
			"'StrictModes no' is set -- the FAT authorized_keys path is designed to satisfy StrictModes, so disabling it hides a real permissions fault"
	else
		pass "sshd_config: StrictModes left at default (yes)"
	fi
else
	fail "sshd_config present" "etc/ssh/sshd_config not in rootfs.tar"
fi

# The other half of #183: the shipped S50sshd must still carry the one-time
# move of a pre-#183 key. Without it, anyone who followed the old FAQ silently
# loses key login on the update that lands this change -- sshd would simply
# stop reading the file they put on the card, with nothing to say why.
# Behaviour is unit-tested by scripts/test-authorized-keys-migration.sh; this
# only asserts the code reached the image.
if tar_has "etc/init.d/S50sshd"; then
	s50="$WORKDIR/S50sshd"
	tar xOf "$ROOTFS_TAR" ./etc/init.d/S50sshd > "$s50" 2>/dev/null
	if grep -q 'migrate_authorized_keys' "$s50" &&
		grep -q '^AUTHKEYS=/media/fat/config/authorized_keys' "$s50" &&
		grep -q '^AUTHKEYS_LEGACY=/media/fat/linux/authorized_keys' "$s50"; then
		pass "S50sshd: carries the one-time /media/fat/linux -> /media/fat/config authorized_keys migration"
	else
		fail "S50sshd: carries the one-time authorized_keys migration" \
			"migrate_authorized_keys and/or its AUTHKEYS/AUTHKEYS_LEGACY paths are missing from the shipped init script -- existing users' keys would not be moved, and sshd no longer reads the old location"
	fi
fi

# =============================================================================
section "ADR 0031 — security.conf: absent is stock, a new card is hardened"
# =============================================================================
# /media/fat/linux/security.conf is parsed by /usr/lib/mister/security.sh. No
# file means stock (upgraders); only the sdcard payload ships the hardened one.

SEC_LIB=usr/lib/mister/security.sh
SEC_CARD="$ROOT/board/mister/de10nano/fat-payload/linux/security.conf"
require_present "usr/sbin/mister-security" "mister-security tool"
require_present "$SEC_LIB" "security.conf parser"
require_absent "media/fat/linux/security.conf" "security.conf in the rootfs" \
	"the image must never carry the card's state: an update would change an upgrader's settings"

# Nothing on the update path may write the state file.
sec_writers=$(cd "$ROOT" && grep -l 'security\.conf' install.sh \
	board/mister/de10nano/fat-payload/Scripts/update_linux_modernization.sh \
	board/mister/de10nano/post-build.sh scripts/mk-release.sh 2>/dev/null)
if [ -z "$sec_writers" ]; then
	pass "update path (install.sh, updater, post-build, mk-release) never touches security.conf"
else
	fail "update path never touches security.conf" "mentioned in: $sec_writers"
fi

if tar_has "etc/ssh/sshd_config"; then
	sshd_conf="$WORKDIR/sshd_config"
	tar xOf "$ROOTFS_TAR" ./etc/ssh/sshd_config > "$sshd_conf" 2>/dev/null
	if grep -qE '^PermitRootLogin[[:space:]]+yes[[:space:]]*$' "$sshd_conf" &&
		! grep -qiE '^(PasswordAuthentication|KbdInteractiveAuthentication|AllowTcpForwarding)[[:space:]]+no' "$sshd_conf"; then
		pass "sshd_config: stock root password login when security.conf is absent"
	else
		fail "sshd_config: stock root password login when security.conf is absent" \
			"an upgrader with no security.conf would lose root:1 over SSH"
	fi
fi

for spec in "S50sshd:security_get ssh_password" "S50sshd:security_get ssh_forwarding" \
	"S50sshd:-o PermitRootLogin=prohibit-password -o PasswordAuthentication=no" \
	"S50sshd:-o AllowTcpForwarding=local -o \"PermitOpen=127.0.0.1:9091 localhost:9091\"" \
	"S50proftpd:security_get ftp" "S50proftpd:. /usr/lib/mister/security.sh" \
	"S50sshd:. /usr/lib/mister/security.sh"; do
	if tar xOf "$ROOTFS_TAR" "./etc/init.d/${spec%%:*}" 2>/dev/null | grep -qF -- "${spec#*:}"; then
		pass "${spec%%:*}: ${spec#*:}"
	else
		fail "${spec%%:*}: ${spec#*:}" "missing -- the card's security.conf would not take effect"
	fi
done

# The shipped parser, under the target's own busybox sh.
if [ -z "$QEMU_ARM" ] || [ ! -x "$TARGET/bin/busybox" ] || ! tar_has "$SEC_LIB"; then
	skip "security.conf parser under the target shell" "qemu-arm, target busybox or the parser not available"
else
	tar xOf "$ROOTFS_TAR" "./$SEC_LIB" > "$WORKDIR/security.sh"
	sec_get() { # <conf file> -- prints key=value for every key
		# shellcheck disable=SC2016 # expanded by the target shell
		MISTER_SECURITY_CONF="$1" qemu_target "$TARGET/bin/busybox" sh -c \
			'. "$0"; for k in ssh_password ssh_forwarding ftp ftp_allow_any ftp_drop_caps; do printf "%s=%s " "$k" "$(security_get "$k" 2>/dev/null)"; done' \
			"$WORKDIR/security.sh"
	}
	printf 'ssh_password = NO # comment\r\nftp=bogus\n' > "$WORKDIR/sec-odd.conf"
	for spec in "/nonexistent|ssh_password=yes ssh_forwarding=stock ftp=stock ftp_allow_any=no ftp_drop_caps=no " \
		"$SEC_CARD|ssh_password=no ssh_forwarding=limited ftp=off ftp_allow_any=no ftp_drop_caps=yes " \
		"$WORKDIR/sec-odd.conf|ssh_password=no ssh_forwarding=stock ftp=stock ftp_allow_any=no ftp_drop_caps=no "; do
		got=$(sec_get "${spec%%|*}")
		if [ "$got" = "${spec#*|}" ]; then
			pass "parser: ${spec%%|*} -> $got"
		else
			fail "parser: ${spec%%|*}" "want '${spec#*|}', got '$got'"
		fi
	done
fi

# The effective sshd config, from the target's own sshd: absent state and hardened.
if [ -z "$QEMU_ARM" ] || ! have ssh-keygen; then
	skip "sshd -T: stock when absent, key-only when hardened" "qemu-arm or ssh-keygen not found on PATH"
elif [ ! -x "$TARGET/usr/sbin/sshd" ] || [ ! -f "${sshd_conf:-}" ]; then
	skip "sshd -T: stock when absent, key-only when hardened" "target sshd or shipped sshd_config not available"
else
	ssh-keygen -q -t ed25519 -N '' -f "$WORKDIR/sec_hostkey" </dev/null
	sec_t() {
		qemu_target "$TARGET/usr/sbin/sshd" -T -f "$sshd_conf" -o "HostKey=$WORKDIR/sec_hostkey" "$@" 2>&1 |
			grep -iE '^(permitrootlogin|passwordauthentication|kbdinteractiveauthentication|allowtcpforwarding|permitopen) ' |
			tr 'A-Z\n' 'a-z '
	}
	sec_has() { # <got> <setting value>...
		local got=$1 w
		shift
		for w in "$@"; do case "$got" in *" $w "*) ;; *) return 1 ;; esac; done
	}
	got_stock=" $(sec_t) "
	got_hard=" $(sec_t -o PermitRootLogin=prohibit-password -o PasswordAuthentication=no \
		-o KbdInteractiveAuthentication=no -o AllowTcpForwarding=local \
		-o "PermitOpen=127.0.0.1:9091 localhost:9091") "
	if sec_has "$got_stock" "permitrootlogin yes" "passwordauthentication yes" "kbdinteractiveauthentication yes" "allowtcpforwarding yes" "permitopen any"; then
		pass "sshd -T with no security.conf is stock:$got_stock"
	else
		fail "sshd -T with no security.conf is stock" "got:$got_stock"
	fi
	if sec_has "$got_hard" "permitrootlogin without-password" "passwordauthentication no" "kbdinteractiveauthentication no" "allowtcpforwarding local" "permitopen 127.0.0.1:9091 localhost:9091" ||
		sec_has "$got_hard" "permitrootlogin prohibit-password" "passwordauthentication no" "kbdinteractiveauthentication no" "allowtcpforwarding local" "permitopen 127.0.0.1:9091 localhost:9091"; then
		pass "sshd -T hardened is key-only, forwarding limited:$got_hard"
	else
		fail "sshd -T hardened is key-only, forwarding limited" "got:$got_hard"
	fi
fi

section "ADR 0031 — proftpd per security.conf mode (ftp, ftp_allow_any, ftp_drop_caps)"
# =============================================================================
# S50proftpd turns the card's keys into -D defines; ftp_conf_for prints the
# directives proftpd.conf leaves active for a define set (docs/ssh-ftp-parity.md §1.5).

ftp_conf="$WORKDIR/proftpd.conf"
tar xOf "$ROOTFS_TAR" ./etc/proftpd.conf > "$ftp_conf" 2>/dev/null
ftp_conf_for() { # "<define> ..." -- active lines, whitespace squeezed
	awk -v defs=" $* " '
		/^[[:space:]]*<IfDefine[[:space:]]/ {
			d = $0; sub(/^[[:space:]]*<IfDefine[[:space:]]+/, "", d); sub(/>.*/, "", d)
			neg = sub(/^!/, "", d); on = (index(defs, " " d " ") > 0); if (neg) on = !on
			stack[++n] = on; next
		}
		/^[[:space:]]*<\/IfDefine>/ { n--; next }
		{ for (i = 1; i <= n; i++) if (!stack[i]) next; print }
	' "$ftp_conf" | sed 's/#.*//; s/[[:space:]]\{1,\}/ /g; s/^ //; s/ $//' | grep -v '^$'
}
ftp_mode_check() { # <label> <defines> <want|!unwanted>...
	local label=$1 defs=$2 w active bad=""
	shift 2
	active=$(ftp_conf_for "$defs")
	for w in "$@"; do
		case "$w" in
		!*) printf '%s\n' "$active" | grep -qxF -- "${w#!}" && bad="$bad [has: ${w#!}]" ;;
		*) printf '%s\n' "$active" | grep -qxF -- "$w" || bad="$bad [lacks: $w]" ;;
		esac
	done
	if [ -z "$bad" ]; then
		pass "proftpd.conf, $label"
	else
		fail "proftpd.conf, $label" "$bad"
	fi
}
if [ ! -s "$ftp_conf" ]; then
	fail "proftpd.conf present" "etc/proftpd.conf not in rootfs.tar"
else
	ftp_mode_check "ftp=stock (no defines) is stock" "" \
		"User root" "Umask 000" "RootLogin on" "<Anonymous ~ftp>" "CapabilitiesEngine off" \
		"!PassivePorts 50000 50099" "!Deny from all" "!CapabilitiesEngine on"
	ftp_mode_check "ftp=lan" "MISTER_FTP_LAN MISTER_FTP_LAN_ONLY" \
		"RootLogin on" "Umask 022" "PassivePorts 50000 50099" "MaxLoginAttempts 3" \
		"<Limit SITE_CHMOD>" "<Limit LOGIN>" \
		"Allow from 127.0.0.0/8 10.0.0.0/8 172.16.0.0/12 192.168.0.0/16 169.254.0.0/16" "Deny from all" \
		"!<Anonymous ~ftp>" "!Umask 000"
	ftp_mode_check "ftp=lan + ftp_allow_any=yes" "MISTER_FTP_LAN" "Umask 022" "!Deny from all" "!<Anonymous ~ftp>"
	ftp_mode_check "ftp_drop_caps=yes" "MISTER_FTP_DROP_CAPS" \
		"CapabilitiesEngine on" "CapabilitiesSet +CAP_DAC_OVERRIDE +CAP_FOWNER -CAP_SETUID" \
		"User nobody" "!User root" "!CapabilitiesEngine off"
fi

s50ftp="$WORKDIR/S50proftpd"
tar xOf "$ROOTFS_TAR" ./etc/init.d/S50proftpd > "$s50ftp" 2>/dev/null
# shellcheck disable=SC2016 # literal init-script text
for want in '-D MISTER_FTP_LAN' '-D MISTER_FTP_LAN_ONLY' '-D MISTER_FTP_DROP_CAPS' \
	'security_get ftp_allow_any' 'security_get ftp_drop_caps' \
	'/usr/bin/minijail0 -c "$FTP_CAPS" -B 0x2c --' 'FTP_CAPS=0x4cb'; do
	if grep -qF -- "$want" "$s50ftp"; then
		pass "S50proftpd: $want"
	else
		fail "S50proftpd: $want" "missing -- the card's ftp keys would not take effect as documented"
	fi
done
require_present "usr/bin/minijail0" "minijail0 (ftp_drop_caps)"

# The target's own proftpd: mod_cap built in, and every mode's config parses.
if [ -z "$QEMU_ARM" ] || [ ! -x "$TARGET/usr/sbin/proftpd" ] || [ ! -s "$ftp_conf" ]; then
	skip "proftpd -l / -t per mode" "qemu-arm, target proftpd or proftpd.conf not available"
else
	if qemu_target "$TARGET/usr/sbin/proftpd" -l 2>&1 | grep -qx '[[:space:]]*mod_cap.c'; then
		pass "proftpd has mod_cap.c (BR2_PACKAGE_PROFTPD_MOD_CAP)"
	else
		fail "proftpd has mod_cap.c (BR2_PACKAGE_PROFTPD_MOD_CAP)" "ftp_drop_caps=yes would drop nothing"
	fi
	for defs in "" "MISTER_FTP_LAN MISTER_FTP_LAN_ONLY" "MISTER_FTP_LAN MISTER_FTP_LAN_ONLY MISTER_FTP_DROP_CAPS" "MISTER_FTP_DROP_CAPS"; do
		set --
		for d in $defs; do set -- "$@" -D "$d"; done
		if out=$(qemu_target "$TARGET/usr/sbin/proftpd" -t -c "$ftp_conf" "$@" 2>&1); then
			pass "proftpd -t ${defs:-(stock)}"
		else
			fail "proftpd -t ${defs:-(stock)}" "$(printf '%s' "$out" | tail -n 2)"
		fi
	done
fi

# =============================================================================
section "P3.8 — MIDI / MT-32 parity"
# =============================================================================

for spec in "usr/sbin/mt32d:mt32d" "usr/sbin/midilink:midilink" "usr/sbin/mlinkutil:mlinkutil"; do
	require_present "${spec%%:*}" "${spec##*:}"
done

if grep -qE '^\./usr/lib/libmt32emu\.so' "$TAR_LIST"; then
	pass "libmt32emu.so* present ($(grep -cE '^\./usr/lib/libmt32emu\.so' "$TAR_LIST") files)"
else
	fail "libmt32emu.so* present" "no usr/lib/libmt32emu.so* entries in rootfs.tar"
fi

alsa_midi_missing=""
for t in amidi aconnect aplaymidi arecordmidi aseqdump aseqnet; do
	tar_has "usr/bin/$t" || alsa_midi_missing="$alsa_midi_missing $t"
done
if [ -z "$alsa_midi_missing" ]; then
	pass "ALSA MIDI tools present (amidi aconnect aplaymidi arecordmidi aseqdump aseqnet)"
else
	fail "ALSA MIDI tools present" "missing:$alsa_midi_missing"
fi

# =============================================================================
section "Main_MiSTer shared libraries"
# =============================================================================
# The five libraries backing the Main_MiSTer shared-lib refactor (no task ID
# -- referenced by name): Main stops vendoring lib/{zstd,miniz,lzma,libchdr}
# and links these instead. zstd + minizip (classic) + minizip-ng come from
# upstream Buildroot (defconfig), lzma-sdk + libchdr from this tree's
# package/. See docs/main-shared-libs.md.
#
# librcheevos is the SIXTH entry and is NOT one of those five: it replaces no
# vendored code and nothing links it yet (see package/rcheevos/rcheevos.mk).
# It is asserted here anyway, and for a sharper reason than the others -- a
# library with no consumer has NO other way to fail visibly. If it silently
# stopped being installed, every other check in this suite would still pass.
#
# libslint_cpp.so (the seventh) has one consumer outside this tree: an optional HD OSD client, which a stock
# Main never loads. Same reasoning as rcheevos: nothing here would notice it missing. docs/slint.md.
#
# minizip and minizip-ng are ALTERNATIVES, not a pair: Main links the classic
# libminizip.so.1 (zip.h/unzip.h API) today, while minizip-ng is staged for a
# future native mz_zip.h port. Both are asserted because both are shipped --
# and libminizip.so.1's absence is exactly the failure this section exists to
# catch ("MiSTer: error while loading shared libraries: libminizip.so.1").
#
# Version parts are WILDCARDED on purpose -- liblzma-sdk's SONAME is the FULL
# SDK version by policy (every bump is a loud ABI event, see
# package/lzma-sdk/lzma-sdk.mk), so a Renovate bump changes the filename
# itself. An exact-version assertion here would go stale and turn CI red on a
# legitimate bump -- exactly the PR #35 failure mode (commit 1341c93: the
# 8814au parity check outlived the in-kernel migration and every master build
# went red until the stale assertion was fixed).
for spec in \
	"libzstd\.so\.1:libzstd.so.1* (zstd)" \
	"libminizip\.so\.1:libminizip.so.1* (minizip, classic)" \
	"libminizip-ng\.so\.4:libminizip-ng.so.4* (minizip-ng)" \
	"liblzma-sdk\.so\.:liblzma-sdk.so.* (lzma-sdk)" \
	"libchdr\.so\.0:libchdr.so.0* (libchdr)" \
	"librcheevos\.so\.:librcheevos.so.* (rcheevos)" \
	"libslint_cpp\.so:libslint_cpp.so (slint)"; do
	lib_re="^\\./usr/lib/${spec%%:*}"
	lib_name="${spec#*:}"
	if grep -qE "$lib_re" "$TAR_LIST"; then
		pass "$lib_name present ($(grep -cE "$lib_re" "$TAR_LIST") files)"
	else
		fail "$lib_name present" "no matching usr/lib entries in rootfs.tar (grep -E '$lib_re')"
	fi
done

# =============================================================================
section "P3.9 — Python & Downloader ABI gate"
# =============================================================================

PY_MODS="ssl,zlib,bz2,lzma,curses,readline,pyexpat"
if [ -z "$QEMU_ARM" ]; then
	skip "python3 imports ($PY_MODS)" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/python3" ]; then
	skip "python3 imports ($PY_MODS)" "$TARGET/usr/bin/python3 not present or not executable"
else
	py_out="$WORKDIR/python-imports.out"
	if qemu_target "$TARGET/usr/bin/python3" -c "import $PY_MODS" >"$py_out" 2>&1; then
		pass "python3 imports ($PY_MODS) all succeed (via qemu-arm)"
	else
		fail "python3 imports ($PY_MODS)" "$(cat "$py_out")"
	fi
fi

# =============================================================================
section "Wide-char ncurses (BR2_PACKAGE_NCURSES_WCHAR)"
# =============================================================================
# The ABI contract (docs/package-manifest.md, ncurses row) requires the SONAME
# libncursesw.so.6 -- the WIDE build. Plain BR2_PACKAGE_NCURSES ships the narrow
# libncurses.so.6 instead, which is invisible to a "does it link" check (the whole
# stack is then self-consistently narrow) yet:
#   - breaks any libncursesw.so.6-linked ARM binary dropped on the device -- 35
#     stock binaries DT_NEEDED that exact SONAME; and
#   - strips the wide-char curses API from Python -- the window.get_wch() method
#     and its module-level companion _curses.unget_wch -- both compiled in only
#     against ncursesw. A TUI reading the UP arrow via window.get_wch() then fails
#     and falls back to echoing ^[[A instead of navigating.
# Assert the artifact: the wide SONAME is shipped, the narrow one is not, and the
# wide API is actually present.

require_present "usr/lib/libncursesw.so.6" "libncursesw.so.6 (wide, ABI-contract SONAME)"

if tar_has "usr/lib/libncurses.so.6"; then
	fail "narrow libncurses.so.6 NOT shipped (wide-only, stock parity)" \
		"libncurses.so.6 is present -- BR2_PACKAGE_NCURSES_WCHAR is off, or something re-introduced the narrow lib. Stock ships only libncursesw.so.6."
else
	pass "narrow libncurses.so.6 absent (wide-only build, stock parity)"
fi

# Functional proof, not just a filename. The discriminator is the MODULE-LEVEL
# _curses.unget_wch: it is compiled in only when _curses is built against the wide
# lib, so it is present on ncursesw and absent on narrow ncurses (verified both
# ways on this tree). Note we do NOT test get_wch here even though get_wch() is the
# call a TUI actually uses to read the UP arrow: get_wch is a *window method*, not
# a module attribute, so probing it needs a live initscr()'d terminal, which does
# not exist under qemu-user. unget_wch is its module-level companion from the same
# --enable-widec build and is the reliable, tty-free signal for the same thing.
if [ -z "$QEMU_ARM" ]; then
	skip "python3 curses wide-char API (unget_wch)" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/python3" ]; then
	skip "python3 curses wide-char API (unget_wch)" "$TARGET/usr/bin/python3 not present"
else
	wch_out="$WORKDIR/curses-wch.out"
	if qemu_target "$TARGET/usr/bin/python3" -c \
		'import _curses; assert hasattr(_curses, "unget_wch"), "_curses has no unget_wch -> built against NARROW ncurses; window.get_wch() (arrow-key read) will not work"' \
		>"$wch_out" 2>&1; then
		pass "python3 _curses is wide-char (unget_wch present -> get_wch key reads work)"
	else
		fail "python3 _curses is wide-char (unget_wch present)" \
			"$(cat "$wch_out") -- is BR2_PACKAGE_NCURSES_WCHAR=y?"
	fi
fi

# =============================================================================
section "Locale data (BR2_GENERATE_LOCALE)"
# =============================================================================
# BR2_ENABLE_LOCALE=y only compiles locale *support* into glibc. Generating the
# locale *data* is a separate knob (BR2_GENERATE_LOCALE), and it defaulted to
# "". An image built that way has NO /usr/lib/locale at all, which is invisible
# in every other check here -- nothing fails to link, no SONAME is missing, the
# rootfs looks perfectly healthy. It only bites at runtime, because our own
# rootfs-overlay /etc/profile exports LC_ALL=en_US.UTF-8: every login shell
# printed "setlocale: LC_ALL: cannot change locale (en_US.UTF-8)", and
# update_all.sh died outright on setlocale(LC_CTYPE, "") ->
#     locale.Error: unsupported locale setting
# before doing any work. Stock's /usr/lib/locale is a single ~2.9 MB
# locale-archive (docs/stock-inventory/20250402/disk-usage.md); so is ours.
#
# Assert the artifact, not the intent -- same rule as initramfs-verify.

require_present "usr/lib/locale/locale-archive" "glibc locale-archive"

# The locale /etc/profile actually asks for must be IN that archive. A present
# but wrong-locale archive would sail past the check above.
PROFILE="$ROOT/board/mister/de10nano/rootfs-overlay/etc/profile"
PROFILE_LOCALE="$(sed -n 's/^export LC_ALL=//p' "$PROFILE" | head -1)"
if [ -z "$PROFILE_LOCALE" ]; then
	skip "profile locale is generated" "no 'export LC_ALL=' in $PROFILE"
elif [ -z "$QEMU_ARM" ]; then
	skip "profile locale ($PROFILE_LOCALE) is generated" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/python3" ]; then
	skip "profile locale ($PROFILE_LOCALE) is generated" "$TARGET/usr/bin/python3 not present"
else
	# Reproduce update_all.sh's exact failing call (update_all/main.py:16) against
	# the rootfs we just built, with the same LC_ALL /etc/profile will export.
	loc_out="$WORKDIR/locale-setlocale.out"
	# `env`, not a "LC_ALL=x qemu_target ..." prefix: a var prefix on a shell
	# *function* lands in this script's own environment, and the host bash then
	# warns "setlocale: LC_ALL: cannot change locale" if the HOST lacks the
	# locale -- noise whose text is identical to the very bug this checks for.
	if env LC_ALL="$PROFILE_LOCALE" "$QEMU_ARM" -L "$TARGET" "$TARGET/usr/bin/python3" -c \
		'import locale; locale.setlocale(locale.LC_CTYPE, "")' >"$loc_out" 2>&1; then
		pass "setlocale(LC_CTYPE, \"\") under LC_ALL=$PROFILE_LOCALE (the update_all.sh call)"
	else
		fail "setlocale(LC_CTYPE, \"\") under LC_ALL=$PROFILE_LOCALE (the update_all.sh call)" \
			"$(cat "$loc_out") -- is BR2_GENERATE_LOCALE set, and does it include $PROFILE_LOCALE?"
	fi
fi

# =============================================================================
section "Timezone (tzdata + persistent /etc/localtime + first-boot autodetect)"
# =============================================================================
# Two independent things, both of which were missing and each of which alone
# breaks the timezone:
#
#   1. tzdata itself. We shipped no /usr/share/zoneinfo at all, so no TZ= value
#      could resolve. (BR2_TARGET_TZ_INFO was simply never enabled.)
#   2. The persistence mechanism. Stock makes /etc/localtime a symlink to
#      /media/fat/linux/timezone -- a file on the FAT *data* partition. That is
#      the whole trick: the rootfs is reflashed wholesale on every update, so a
#      timezone stored anywhere inside it is lost. Buildroot's own
#      BR2_TARGET_LOCALTIME instead points /etc/localtime at
#      ../usr/share/zoneinfo/Etc/UTC, which is IN the rootfs and therefore does
#      NOT persist -- so getting (1) right while leaving Buildroot's default
#      symlink in place would still be broken, just less obviously.
#
# Hence: assert the symlink TARGET, not merely that /etc/localtime exists.

STOCK_LOCALTIME_TARGET="/media/fat/linux/timezone"

# NB: assert the *posix/* path. Top-level zoneinfo/Etc is a SYMLINK to posix/Etc
# (tzdata.mk relinks every top-level zone that way, and stock has the identical
# shape), so "usr/share/zoneinfo/Etc/UTC" resolves on a live filesystem but is
# never a tar *entry* -- tar stores the symlink, not the path through it.
require_present "usr/share/zoneinfo/posix/Etc/UTC" "tzdata (usr/share/zoneinfo)"

lt_line="$(tar tvf "$ROOTFS_TAR" 2>/dev/null | grep -E '(^|[[:space:]])\./etc/localtime( |$|[[:space:]]*->)')"
lt_target="${lt_line##*-> }"
if [ -z "$lt_line" ]; then
	fail "/etc/localtime -> $STOCK_LOCALTIME_TARGET" "no ./etc/localtime entry in rootfs.tar"
elif [ "$lt_target" = "$STOCK_LOCALTIME_TARGET" ]; then
	pass "/etc/localtime -> $STOCK_LOCALTIME_TARGET (persists across reflash, stock parity)"
else
	fail "/etc/localtime -> $STOCK_LOCALTIME_TARGET" \
		"it points at '$lt_target' instead. If that is ../usr/share/zoneinfo/..., the rootfs-overlay symlink was lost and Buildroot's BR2_TARGET_LOCALTIME default won -- the timezone will NOT survive a reflash."
fi

# tzdata is only useful if a TZ= value actually resolves against it. Prove it
# with a zone that has a non-UTC offset and DST, so a stub/empty zoneinfo can't
# accidentally pass.
if [ -z "$QEMU_ARM" ]; then
	skip "TZ=America/New_York resolves against shipped zoneinfo" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/usr/bin/python3" ]; then
	skip "TZ=America/New_York resolves against shipped zoneinfo" "$TARGET/usr/bin/python3 not present"
else
	tz_out="$WORKDIR/tz-resolve.out"
	if env TZ=America/New_York "$QEMU_ARM" -L "$TARGET" "$TARGET/usr/bin/python3" -c \
		'import time; assert time.tzname == ("EST","EDT"), time.tzname; print(time.tzname)' \
		>"$tz_out" 2>&1; then
		pass "TZ=America/New_York resolves against shipped zoneinfo -> $(cat "$tz_out")"
	else
		fail "TZ=America/New_York resolves against shipped zoneinfo" \
			"$(cat "$tz_out") -- is BR2_TARGET_TZ_INFO=y?"
	fi
fi

# --- first-boot autodetection (ADR 0025) -------------------------------------
# The two checks above prove a timezone CAN be set and CAN persist. Neither says
# anything about a fresh card, where /media/fat/linux/timezone does not exist yet
# and glibc silently falls back to UTC. The dhcpcd hook is what fills it in, the
# first time the box gets an address. Assert the hook AND dhcpcd's runner, since
# a hook nothing sources is inert.
# NB /lib is a usr-merge symlink, so tar records these only under ./usr/lib/.
require_present "usr/lib/dhcpcd/dhcpcd-hooks/90-timezone" "dhcpcd 90-timezone hook (ADR 0025)"
require_present "usr/lib/dhcpcd/dhcpcd-run-hooks" "dhcpcd hook runner (sources 90-timezone)"

# curl is what the hook queries the geo-IP provider with, and the reason this
# feature needed no new package. If it ever drops out of the package set the hook
# degrades to a silent no-op, which is exactly the kind of quiet loss this suite
# exists to catch.
require_present "usr/bin/curl" "curl CLI (the hook's only runtime dependency)"

# The behaviour itself -- validation of the network-supplied zone name, the
# once-and-only-once contract, and the two properties it has purely by virtue of
# being SOURCED into dhcpcd's shell (leaks nothing, never exits its caller) -- is
# asserted by its own sandboxed harness, which needs no build and no network.
printf -- '--- test-timezone.sh: timezone hook behaviour (16 cases) ---\n'
if "$ROOT/scripts/test-timezone.sh"; then
	pass "test-timezone.sh (timezone hook behaviour, 16 cases)"
else
	fail "test-timezone.sh (timezone hook behaviour, 16 cases)" \
		"one or more cases failed -- see output above"
fi

# ...and again under the target's own interpreters. The host's /bin/sh (dash,
# on the CI runner) is a good POSIX proxy, but it is not what runs on the box,
# and this is a boot-path script: a construct dash accepts and the real shell
# does not would fail on hardware and nowhere else. On the box /bin/sh is bash
# (issue #144, stock parity), invoked through the `sh` symlink so it runs in
# POSIX mode -- `bash --posix` is the same thing spelled explicitly. BusyBox
# ash is still shipped and still a valid /etc/shells entry, so keep that run
# too: it is the stricter interpreter, and the hook must not depend on bash.
if [ -z "$QEMU_ARM" ]; then
	skip "test-timezone.sh under the target's own bash --posix (/bin/sh)" "qemu-arm not found on PATH"
	skip "test-timezone.sh under the target's own BusyBox ash" "qemu-arm not found on PATH"
else
	if [ ! -x "$TARGET/usr/bin/bash" ]; then
		skip "test-timezone.sh under the target's own bash --posix (/bin/sh)" "$TARGET/usr/bin/bash not present"
	else
		printf -- '--- test-timezone.sh: same cases, target bash --posix (what /bin/sh is on the box) under qemu-arm ---\n'
		if TZ_TEST_SH="$QEMU_ARM -L $TARGET $TARGET/usr/bin/bash --posix" \
			"$ROOT/scripts/test-timezone.sh"; then
			pass "test-timezone.sh under the target's own bash --posix (/bin/sh)"
		else
			fail "test-timezone.sh under the target's own bash --posix (/bin/sh)" \
				"passes on the host shell but not on the target's bash -- see output above"
		fi
	fi
	if [ ! -x "$TARGET/bin/busybox" ]; then
		skip "test-timezone.sh under the target's own BusyBox ash" "$TARGET/bin/busybox not present"
	else
		printf -- '--- test-timezone.sh: same cases, target BusyBox ash under qemu-arm ---\n'
		if TZ_TEST_SH="$QEMU_ARM -L $TARGET $TARGET/bin/busybox sh" \
			"$ROOT/scripts/test-timezone.sh"; then
			pass "test-timezone.sh under the target's own BusyBox ash"
		else
			fail "test-timezone.sh under the target's own BusyBox ash" \
				"passes on the host shell but not on BusyBox ash -- see output above"
		fi
	fi
fi

# --- cold-boot time sync (91-ntp-kick) ---------------------------------------
# Same shape as the timezone hook above, and for the same reason: ntpd is started
# by S49ntp before any network exists, so on a no-RTC board the clock waits on
# ntpd's DNS retry backoff (2-3-4-6-8-12-16-24-32-48-64s) rather than on the
# network. This hook restarts ntpd once, when an address actually arrives. Assert
# the hook AND dhcpcd's runner, since a hook nothing sources is inert.
require_present "usr/lib/dhcpcd/dhcpcd-hooks/91-ntp-kick" "dhcpcd 91-ntp-kick hook"
require_present "etc/init.d/S49ntp" "S49ntp (the hook restarts it; without it the kick is a no-op)"

# ntpd drops to the ntp user and serves no one (docs/init-parity.md, S49ntp row).
ntp_init_body=$(tar xOf "$ROOTFS_TAR" ./etc/init.d/S49ntp 2>/dev/null || true)
ntp_passwd=$(tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep '^ntp:' || true)
if printf '%s' "$ntp_init_body" | grep -qE '^NTPD_ARGS="-u ntp:ntp ' && [ -n "$ntp_passwd" ]; then
	pass "S49ntp runs ntpd -u ntp:ntp, and the ntp user exists"
else
	fail "S49ntp runs ntpd -u ntp:ntp, and the ntp user exists" \
		"no '-u ntp:ntp' in S49ntp (an overlay replaced Buildroot's?) or no ntp line in etc/passwd -- ntpd runs as root, or fails to start"
fi
if tar xOf "$ROOTFS_TAR" ./etc/ntp.conf 2>/dev/null | grep -qxF 'restrict default ignore'; then
	pass "/etc/ntp.conf: restrict default ignore (a client, not a time server)"
else
	fail "/etc/ntp.conf: restrict default ignore (a client, not a time server)" \
		"the default restriction changed -- ntpd answers the network again"
fi

# `iburst` is what makes the kick worth making: without it ntpd falls back to
# minpoll and takes minutes to select a source, so the restart would buy little.
# It ships in our overlay's ntp.conf, a copy of the package's; a rewrite could
# drop it with a green build.
# EVERY server line, not merely one of them: a bump that drops iburst from some
# of the pool lines would leave ntpd waiting at minpoll for those, which is the
# regression this is here to catch. Counted rather than grep -q'd.
if tar_has "etc/ntp.conf"; then
	ntp_conf_body=$(tar xOf "$ROOTFS_TAR" ./etc/ntp.conf 2>/dev/null)
	n_server=$(printf '%s\n' "$ntp_conf_body" | grep -cE '^server[[:space:]]')
	n_iburst=$(printf '%s\n' "$ntp_conf_body" | grep -cE '^server[[:space:]].*[[:space:]]iburst([[:space:]]|$)')
	if [ "$n_server" -eq 0 ]; then
		fail "/etc/ntp.conf keeps iburst on every server line" \
			"no 'server' lines at all -- 91-ntp-kick would have nothing to resolve"
	elif [ "$n_server" -eq "$n_iburst" ]; then
		pass "/etc/ntp.conf keeps iburst on every server line ($n_iburst/$n_server)"
	else
		fail "/etc/ntp.conf keeps iburst on every server line" \
			"only $n_iburst of $n_server server lines carry it; without iburst the 91-ntp-kick restart converges in minutes, not seconds"
	fi
else
	fail "/etc/ntp.conf present" "not in rootfs.tar"
fi

# The behaviour -- once per boot and not once per event, never starting an ntpd
# that is not running, not spending its one kick on a pass that bailed out, and
# the two SOURCED properties -- has its own sandboxed harness. No build, no
# board, no network.
printf -- '--- test-ntp-kick.sh: ntpd kick hook behaviour (38 cases) ---\n'
if "$ROOT/scripts/test-ntp-kick.sh"; then
	pass "test-ntp-kick.sh (ntpd kick hook behaviour, 38 cases)"
else
	fail "test-ntp-kick.sh (ntpd kick hook behaviour, 38 cases)" \
		"one or more cases failed -- see output above"
fi

if [ -z "$QEMU_ARM" ]; then
	skip "test-ntp-kick.sh under the target's own BusyBox ash" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/bin/busybox" ]; then
	skip "test-ntp-kick.sh under the target's own BusyBox ash" "$TARGET/bin/busybox not present"
else
	printf -- '--- test-ntp-kick.sh: same cases, target BusyBox ash under qemu-arm ---\n'
	if NTP_TEST_SH="$QEMU_ARM -L $TARGET $TARGET/bin/busybox sh" \
		"$ROOT/scripts/test-ntp-kick.sh"; then
		pass "test-ntp-kick.sh under the target's own BusyBox ash"
	else
		fail "test-ntp-kick.sh under the target's own BusyBox ash" \
			"passes on the host shell but not on BusyBox ash -- see output above"
	fi
fi

# Transmission joins LPD's multicast group only at start; an IPv4 lease after S92 leaves
# LPD off. 92-transmission-kick restarts it once (docs/bittorrent.md section 10).
require_present "usr/lib/dhcpcd/dhcpcd-hooks/92-transmission-kick" "dhcpcd 92-transmission-kick hook"
printf -- '--- test-transmission-kick.sh: transmission kick hook behaviour (33 cases) ---\n'
if "$ROOT/scripts/test-transmission-kick.sh"; then
	pass "test-transmission-kick.sh (transmission kick hook behaviour, 33 cases)"
else
	fail "test-transmission-kick.sh (transmission kick hook behaviour, 33 cases)" \
		"one or more cases failed -- see output above"
fi
if [ -z "$QEMU_ARM" ]; then
	skip "test-transmission-kick.sh under the target's own BusyBox ash" "qemu-arm not found on PATH"
elif [ ! -x "$TARGET/bin/busybox" ]; then
	skip "test-transmission-kick.sh under the target's own BusyBox ash" "$TARGET/bin/busybox not present"
else
	printf -- '--- test-transmission-kick.sh: same cases, target BusyBox ash under qemu-arm ---\n'
	if TM_TEST_SH="$QEMU_ARM -L $TARGET $TARGET/bin/busybox sh" \
		"$ROOT/scripts/test-transmission-kick.sh"; then
		pass "test-transmission-kick.sh under the target's own BusyBox ash"
	else
		fail "test-transmission-kick.sh under the target's own BusyBox ash" \
			"passes on the host shell but not on BusyBox ash -- see output above"
	fi
fi

# =============================================================================
section "P3.10 — Network filesystem client parity (NFS half per ADR 0022)"
# =============================================================================
# NB on paths: /sbin is a usr-merge symlink to usr/sbin, so tar records these
# helpers ONLY under ./usr/sbin/ -- never assert the ./sbin/ spelling, it can
# never match.

require_present "usr/sbin/mount.cifs" "mount.cifs"

# ADR 0022 REVERSED P3.10's original call. This check used to assert the exact
# opposite -- "mount.nfs ABSENT (parity, P3.10 dropped NFS client)" -- which was
# right while we shipped no NFS userland, and became the reason PR #59's build
# failed: the defconfig gained BR2_PACKAGE_NFS_UTILS=y and the gate dutifully
# reported the intended feature as a regression. Parity is a floor, not a
# ceiling (docs/netfs-parity.md); mount.nfs is now beyond-parity on purpose, so
# the assertion is inverted rather than deleted.
require_present "usr/sbin/mount.nfs"   "mount.nfs (ADR 0022, beyond parity)"
require_present "usr/sbin/mount.nfs4"  "mount.nfs4"
require_present "usr/sbin/umount.nfs"  "umount.nfs"
require_present "usr/sbin/umount.nfs4" "umount.nfs4"

# The half of ADR 0022 that is easy to lose. BR2_PACKAGE_NFS_UTILS_RPC_NFSD is
# `default y` upstream, so "client-only" survives exactly as long as our
# explicit `# ... is not set` does. Turning it back on would install these, add
# an S60nfs init script, select rpcbind -- and fire NFS_UTILS_LINUX_CONFIG_FIXUPS,
# whose KCONFIG_ENABLE_OPT flips the in-kernel NFS *server* on underneath our
# deliberate `# CONFIG_NFSD is not set`. A games console does not export
# filesystems; assert both sides of that, userland here and kernel below.
require_absent "usr/sbin/rpc.nfsd"   "rpc.nfsd (NFS server)"       "BR2_PACKAGE_NFS_UTILS_RPC_NFSD went back to its default y?"
require_absent "usr/sbin/rpc.mountd" "rpc.mountd (NFS server)"     "BR2_PACKAGE_NFS_UTILS_RPC_NFSD went back to its default y?"
require_absent "usr/sbin/exportfs"   "exportfs (NFS server)"       "BR2_PACKAGE_NFS_UTILS_RPC_NFSD went back to its default y?"
require_absent "etc/init.d/S60nfs"   "S60nfs init script"          "the NFS server init script is installed by BR2_PACKAGE_NFS_UTILS_RPC_NFSD"
require_absent "usr/sbin/rpcbind"    "rpcbind (portmapper)"        "BR2_PACKAGE_RPCBIND is selected by the NFS server; NFSv4 needs no portmapper"

# NB deliberately NOT asserted absent: rpc.statd, rpc.idmapd, nfsdcld*. All three
# are installed by a client-only nfs-utils and are inert with nothing starting
# them (ADR 0022 "Accepted limitations"). Their presence is not a server.

# The kernel side of the same invariant, read from the RESOLVED .config rather
# than the defconfig: CONFIG_NFSD's absence from board/mister/de10nano/linux.config proves
# nothing on its own (that file is a minimal defconfig -- an absent symbol may
# still be `default y`), and the flip we are guarding against comes from a
# Buildroot package's LINUX_CONFIG_FIXUPS, which edits the resolved .config and
# would never show up in ours.
# Filtered through -f rather than taken straight from the glob: an unmatched
# glob expands to the literal pattern, so a bare array would report "found 1"
# for "found none" -- the same fail-misleadingly shape as the hardcoded $KVER
# above. The linux-[0-9]* spelling (release.yml uses it too) excludes the
# linux-headers-*/linux-firmware-* siblings; more than one match means a stale
# tree from a version bump, which is a real thing to notice, not to glob past.
kconfigs=()
for _c in "$BUILD_DIR"/build/linux-[0-9]*/.config; do
	[ -f "$_c" ] && kconfigs+=("$_c")
done
if [ "${#kconfigs[@]}" -ne 1 ]; then
	skip "CONFIG_NFSD stays unset in the built kernel" \
		"expected exactly one $BUILD_DIR/build/linux-[0-9]*/.config, found ${#kconfigs[@]}"
elif grep -q '^CONFIG_NFSD=' "${kconfigs[0]}"; then
	fail "CONFIG_NFSD stays unset in the built kernel" \
		"$(grep '^CONFIG_NFSD=' "${kconfigs[0]}" | head -1) in ${kconfigs[0]} -- something (NFS_UTILS_LINUX_CONFIG_FIXUPS?) turned the in-kernel NFS server on"
else
	pass "CONFIG_NFSD stays unset in the built kernel (client-only, ADR 0022)"
fi

# =============================================================================
section "IPv6 — built in, off at boot until the card opts in (issue #188, ADR 0031)"
# =============================================================================
# Both kernels carry IPv6; the sysctl.d file is what keeps exposure unchanged.

for _kc in "${kconfigs[0]:-}" "$BUILD_DIR/images/linux-rt.config"; do
	if [ -z "$_kc" ] || [ ! -f "$_kc" ]; then
		skip "CONFIG_IPV6=y in ${_kc:-the 6.18 kernel}" "no resolved kernel config"
	elif grep -qx 'CONFIG_IPV6=y' "$_kc"; then
		pass "CONFIG_IPV6=y in $(basename "$(dirname "$_kc")")/$(basename "$_kc")"
	else
		fail "CONFIG_IPV6=y in $_kc" "$(grep -E '^(# )?CONFIG_IPV6[ =]' "$_kc" || echo 'no CONFIG_IPV6 line')"
	fi
done
if [ -n "${kconfigs[0]:-}" ] && grep -qx 'CONFIG_IP6_NF_FILTER=y' "${kconfigs[0]}"; then
	pass "CONFIG_IP6_NF_FILTER=y in the 6.18 kernel (ip6tables filter table)"
else
	fail "CONFIG_IP6_NF_FILTER=y in the 6.18 kernel (ip6tables filter table)" "not set in ${kconfigs[0]:-<no config>}"
fi

V6_SYSCTL="etc/sysctl.d/ipv6.conf"
if tar_has "$V6_SYSCTL"; then
	v6_conf=$(tar xOf "$ROOTFS_TAR" "./$V6_SYSCTL" | sed 's/[[:space:]]//g')
	for _l in net.ipv6.conf.all.disable_ipv6=1 net.ipv6.conf.default.disable_ipv6=1 net.ipv6.conf.lo.disable_ipv6=0; do
		if printf '%s\n' "$v6_conf" | grep -qxF "$_l"; then
			pass "$V6_SYSCTL sets $_l"
		else
			fail "$V6_SYSCTL sets $_l" "line missing -- IPv6 exposure would change without the card opting in"
		fi
	done
else
	fail "$V6_SYSCTL present" "not in rootfs.tar -- IPv6 would be live on every interface"
fi
v6_link=$(tar tvf "$ROOTFS_TAR" ./etc/sysctl.conf 2>/dev/null | sed -n 's/.* -> //p')
if [ "$v6_link" = "/media/fat/linux/sysctl.conf" ]; then
	pass "/etc/sysctl.conf -> /media/fat/linux/sysctl.conf (the opt-in hook)"
else
	fail "/etc/sysctl.conf -> /media/fat/linux/sysctl.conf (the opt-in hook)" "link target is '${v6_link:-<absent>}'"
fi
if tar xOf "$ROOTFS_TAR" ./etc/hosts 2>/dev/null | grep -qE '^::1[[:space:]]+localhost'; then
	pass "/etc/hosts maps ::1 to localhost"
else
	fail "/etc/hosts maps ::1 to localhost" "no '::1 localhost' line"
fi
require_present "usr/bin/ping6" "ping6"
require_present "usr/bin/traceroute6" "traceroute6"
if tar xOf "$ROOTFS_TAR" ./etc/proftpd.conf 2>/dev/null | grep -qE '^UseIPv6[[:space:]]+off'; then
	pass "proftpd.conf keeps UseIPv6 off (FTP stays IPv4-only, docs/ssh-ftp-parity.md)"
else
	fail "proftpd.conf keeps UseIPv6 off" "anonymous-writable FTP must not follow an IPv6 opt-in"
fi

# =============================================================================
section "Compaction — kept off mlocked RT pages (etc/sysctl.d/10-compaction.conf)"
# =============================================================================
# A migrated mlocked page is a minor fault on the RT thread that owns it; the
# non-RT kernel's defaults (1 / 20) allow that. Both knobs need CONFIG_COMPACTION.

for _kc in "${kconfigs[0]:-}" "$BUILD_DIR/images/linux-rt.config"; do
	if [ -z "$_kc" ] || [ ! -f "$_kc" ]; then
		skip "CONFIG_COMPACTION=y in ${_kc:-the 6.18 kernel}" "no resolved kernel config"
	elif grep -qx 'CONFIG_COMPACTION=y' "$_kc"; then
		pass "CONFIG_COMPACTION=y in $(basename "$(dirname "$_kc")")/$(basename "$_kc")"
	else
		fail "CONFIG_COMPACTION=y in $_kc" "the vm.compact* sysctls would not exist; the boot-time sysctl run would FAIL"
	fi
done
CMP_SYSCTL="etc/sysctl.d/10-compaction.conf"
if tar_has "$CMP_SYSCTL"; then
	cmp_conf=$(tar xOf "$ROOTFS_TAR" "./$CMP_SYSCTL" | sed 's/[[:space:]]//g')
	for _l in vm.compact_unevictable_allowed=0 vm.compaction_proactiveness=0; do
		if printf '%s\n' "$cmp_conf" | grep -qxF "$_l"; then
			pass "$CMP_SYSCTL sets $_l"
		else
			fail "$CMP_SYSCTL sets $_l" "line missing -- compaction could migrate an RT thread's locked pages"
		fi
	done
else
	fail "$CMP_SYSCTL present" "not in rootfs.tar -- compaction could migrate an RT thread's locked pages"
fi

# =============================================================================
section "Writeback age — replaces stock's /etc/resync (etc/sysctl.d/20-writeback.conf)"
# =============================================================================
# Stock's 5-second sync loop covered its old exFAT driver's lazy metadata. On mainline
# exfat /media/fat is sync, so only the rw root's ext4 needs a short writeback age.

WBA_SYSCTL="etc/sysctl.d/20-writeback.conf"
if tar_has "$WBA_SYSCTL"; then
	wba_conf=$(tar xOf "$ROOTFS_TAR" "./$WBA_SYSCTL" | sed 's/[[:space:]]//g')
	for _l in vm.dirty_expire_centisecs=500 vm.dirty_writeback_centisecs=500; do
		if printf '%s\n' "$wba_conf" | grep -qxF "$_l"; then
			pass "$WBA_SYSCTL sets $_l"
		else
			fail "$WBA_SYSCTL sets $_l" "line missing -- root fs data could sit unwritten for 30 s"
		fi
	done
else
	fail "$WBA_SYSCTL present" "not in rootfs.tar -- root fs data could sit unwritten for 30 s"
fi
if tar_has etc/resync || tar xOf "$ROOTFS_TAR" ./etc/inittab 2>/dev/null | grep -q '^[^#]*resync'; then
	fail "stock's /etc/resync is gone" "etc/resync or its inittab line is back; $WBA_SYSCTL replaces it"
else
	pass "stock's /etc/resync is gone (replaced by $WBA_SYSCTL)"
fi

# =============================================================================
section "Writeback — kept off the RT CPU (etc/init.d/S02writeback-cpumask)"
# =============================================================================
# A sysfs knob, not a sysctl: the unbound writeback workers flushing to a network share
# held a thread pinned to CPU 1 off for tens of ms. The boot script must be executable and
# write mask 1 (CPU 0) behind a [ -w ] guard, so a kernel without the file boots clean.

WB_INIT="etc/init.d/S02writeback-cpumask"
if grep -qxF "./$WB_INIT" "$TAR_LIST"; then
	mode=$(tar tvf "$ROOTFS_TAR" -- "./$WB_INIT" 2>/dev/null | awk '{print $1; exit}')
	case "$mode" in
	-rwx*|-r-x*) pass "$WB_INIT present and executable ($mode)" ;;
	*) fail "$WB_INIT present and executable" "mode is '$mode', not executable -- rcS would skip it" ;;
	esac
	wb_script=$(tar xOf "$ROOTFS_TAR" "./$WB_INIT")
	# shellcheck disable=SC2016 # the patterns match a literal $WB_CPUMASK in the script
	if printf '%s\n' "$wb_script" | grep -qxF 'WB_CPUMASK=/sys/bus/workqueue/devices/writeback/cpumask' \
		&& printf '%s\n' "$wb_script" | grep -qF 'echo 1 > "$WB_CPUMASK"' \
		&& printf '%s\n' "$wb_script" | grep -qF '[ -w "$WB_CPUMASK" ]'; then
		pass "$WB_INIT writes mask 1 to the writeback cpumask, guarded by [ -w ]"
	else
		fail "$WB_INIT writes mask 1 to the writeback cpumask, guarded by [ -w ]" "path, value or guard changed"
	fi
else
	fail "$WB_INIT present and executable" "not in rootfs.tar -- writeback could run on the RT CPU"
fi

# =============================================================================
section "DE10 kernel tuning — NEON crypto + -mtune=cortex-a9 (docs/de10-kernel-tuning.md)"
# =============================================================================
# olddefconfig drops a symbol silently when a dependency moves, and a renamed
# BR2_cortex_a9 guard in external.mk would drop the tune just as quietly.

# Same exactly-one rule as the NFSD check: a second tree is stale from a version bump.
k618=""; [ "${#kconfigs[@]}" -eq 1 ] && k618=${kconfigs[0]}
for _kc in "$k618" "$BUILD_DIR/images/linux-rt.config"; do
	for _sym in KERNEL_MODE_NEON CRYPTO_AES_ARM_BS CRYPTO_GHASH_ARM_CE; do
		if [ -z "$_kc" ] || [ ! -f "$_kc" ]; then
			skip "CONFIG_$_sym=y in ${_kc:-the 6.18 kernel}" "no single resolved kernel config (found ${#kconfigs[@]} 6.18 trees)"
		elif grep -qx "CONFIG_$_sym=y" "$_kc"; then
			pass "CONFIG_$_sym=y in $(basename "$(dirname "$_kc")")/$(basename "$_kc")"
		else
			fail "CONFIG_$_sym=y in $_kc" "$(grep -E "^(# )?CONFIG_${_sym}[ =]" "$_kc" || echo "no CONFIG_$_sym line")"
		fi
	done
done
rt_cmds=()
for _c in "$BUILD_DIR"/build/linux-rt-[0-9]*/kernel/sched/.core.o.cmd; do
	[ -f "$_c" ] && rt_cmds+=("$_c")
done
for _cmd in "${k618:+$(dirname "$k618")/kernel/sched/.core.o.cmd}" "$([ "${#rt_cmds[@]}" -eq 1 ] && echo "${rt_cmds[0]}")"; do
	if [ -z "$_cmd" ] || [ ! -f "$_cmd" ]; then
		skip "kernel compiled with -mtune=cortex-a9" "no single kernel build tree (${_cmd:-6.18: ${#kconfigs[@]}, RT: ${#rt_cmds[@]} found})"
	elif grep -q -- '-mtune=cortex-a9' "$_cmd"; then
		pass "kernel compiled with -mtune=cortex-a9 ($(basename "$(dirname "$(dirname "$(dirname "$_cmd")")")"))"
	else
		fail "kernel compiled with -mtune=cortex-a9" "absent from $_cmd -- LINUX_CFLAGS tune in external.mk not applied"
	fi
done

# =============================================================================
section "Kernel sandboxing and nftables — seccomp, Landlock, pids, jump labels (D13/D14, ADR 0031)"
# =============================================================================
# The OpenSSH sandbox and minijail -S need seccomp; with only one of the pair,
# sshd listens but drops every connection (docs/buildroot-config.md §5.19).

for _kc in "$k618" "$BUILD_DIR/images/linux-rt.config"; do
	_syms="SECCOMP SECCOMP_FILTER SECURITY SECURITY_LANDLOCK CGROUP_PIDS"
	_syms="$_syms NF_TABLES NF_TABLES_INET NFT_CT NFT_LIMIT NFT_LOG NFT_REJECT"
	# Upstream ARM drops jump labels under PREEMPT_RT on SMP (arch/arm/Kconfig).
	[ "$_kc" = "$k618" ] && _syms="$_syms JUMP_LABEL"
	for _sym in $_syms; do
		if [ -z "$_kc" ] || [ ! -f "$_kc" ]; then
			skip "CONFIG_$_sym=y in ${_kc:-the 6.18 kernel}" "${_kc:+$_kc not built}${_kc:-no single resolved 6.18 config (found ${#kconfigs[@]} trees)}"
		elif grep -qx "CONFIG_$_sym=y" "$_kc"; then
			pass "CONFIG_$_sym=y in $(basename "$(dirname "$_kc")")/$(basename "$_kc")"
		else
			fail "CONFIG_$_sym=y in $_kc" "$(grep -E "^(# )?CONFIG_${_sym}[ =]" "$_kc" || echo "no CONFIG_$_sym line")"
		fi
	done
	if [ -n "$_kc" ] && [ -f "$_kc" ]; then
		if grep -qE '^CONFIG_LSM="([^"]*,)?landlock[,"]' "$_kc"; then
			pass "Landlock is in CONFIG_LSM ($(basename "$_kc"))"
		else
			fail "Landlock is in CONFIG_LSM ($_kc)" "$(grep '^CONFIG_LSM=' "$_kc" || echo "no CONFIG_LSM line") -- built but never initialised"
		fi
	fi
done
if grep -qx 'BR2_PACKAGE_OPENSSH_SANDBOX=y' "$BUILD_DIR/.config" 2>/dev/null; then
	pass "BR2_PACKAGE_OPENSSH_SANDBOX=y (pairs with CONFIG_SECCOMP_FILTER above)"
else
	fail "BR2_PACKAGE_OPENSSH_SANDBOX=y" "the kernel has seccomp but sshd's pre-auth child is unsandboxed"
fi
if tar xOf "$ROOTFS_TAR" ./usr/libexec/sshd-auth 2>/dev/null | grep -aq 'preparing seccomp filter sandbox'; then
	pass "sshd-auth carries the seccomp filter sandbox"
else
	fail "sshd-auth carries the seccomp filter sandbox" "built SANDBOX_NULL? (stale openssh stamp -- make openssh-dirclean)"
fi
for _f in usr/sbin/nft etc/init.d/S35nftables; do
	if tar_has "$_f"; then
		pass "/$_f in the rootfs (nftables, Tier 1 item 6)"
	else
		fail "/$_f in the rootfs" "BR2_PACKAGE_NFTABLES dropped from the mister-userspace profile?"
	fi
done
if tar xOf "$ROOTFS_TAR" ./etc/default/nftables 2>/dev/null | grep -qx 'NFTABLES_CONFIG=/media/fat/linux/nftables.conf'; then
	pass "S35nftables reads its ruleset from the card"
else
	fail "S35nftables reads its ruleset from the card" "etc/default/nftables missing or changed: a ruleset in read-only /etc cannot be added by a user"
fi
if tar_has etc/nftables.conf; then
	fail "no ruleset ships" "/etc/nftables.conf is in the rootfs, but ADR 0031 ships nftables without a policy"
else
	pass "no nftables ruleset ships (ADR 0031: no policy by default)"
fi
if tar xOf "$ROOTFS_TAR" ./etc/fstab 2>/dev/null | grep -qE '^cgroup2[[:space:]]+/sys/fs/cgroup[[:space:]]+cgroup2[[:space:]]'; then
	pass "fstab mounts cgroup2 at /sys/fs/cgroup (S92transmission's pids limit)"
else
	fail "fstab mounts cgroup2 at /sys/fs/cgroup" "S92transmission refuses to start without the pids controller"
fi

# =============================================================================
section "P3.11 — RTC parity"
# =============================================================================

if grep -qE '^\./etc/init\.d/S05' "$TAR_LIST"; then
	fail "no S05rtc init script (kernel-only RTC parity)" "found: $(grep -E '^\./etc/init\.d/S05' "$TAR_LIST" | tr '\n' ' ')"
else
	pass "no S05* init script (kernel-only RTC parity, P3.11)"
fi

# =============================================================================
section "DualSense tooling (dualsensectl) + the gconv modules it drags in"
# =============================================================================

# The CLI itself and hidapi's hidraw backend -- the libusb backend cannot see a
# Bluetooth-connected pad, so asserting "some hidapi .so shipped" would not be
# the same assertion. See docs/dualsense-tooling.md.
require_present "usr/bin/dualsensectl" "dualsensectl CLI"

if grep -qE '^\./usr/lib/libhidapi-hidraw\.so' "$TAR_LIST"; then
	pass "libhidapi-hidraw.so* present ($(grep -cE '^\./usr/lib/libhidapi-hidraw\.so' "$TAR_LIST") files)"
else
	fail "libhidapi-hidraw.so* present" "no usr/lib/libhidapi-hidraw.so* entries in rootfs.tar"
fi

# glibc's gconv charset modules. NOT decorative, and not really about
# dualsensectl: docs/package-manifest.md §1 has them in stock's own SONAME
# inventory and names gconv/ in its "Not recommended to drop (tempting by size,
# but load-bearing)" list -- "needed for any non-ASCII filename over SMB". They
# were nonetheless absent from the target for this project's whole life (glibc
# built them into the sysroot; nothing installed them), and they arrived only
# as a transitive select of hidapi
# (BR2_TOOLCHAIN_GLIBC_GCONV_LIBS_COPY, with an empty _LIST meaning "all").
#
# That provenance is exactly why this is asserted here rather than trusted:
# turning BR2_PACKAGE_DUALSENSECTL back off would silently take SMB non-ASCII
# filename support with it, and nothing else in the build would say a word.
# The threshold is deliberately loose -- the point is "the directory is
# populated", not a specific module count that a glibc bump would churn.
gconv_count=$(grep -cE '^\./usr/lib/gconv/.*\.so$' "$TAR_LIST" || true)
if [ "$gconv_count" -ge 100 ]; then
	pass "glibc gconv charset modules present ($gconv_count .so files)"
else
	fail "glibc gconv charset modules present" \
		"found $gconv_count usr/lib/gconv/*.so in rootfs.tar (expected >=100); did BR2_TOOLCHAIN_GLIBC_GCONV_LIBS_COPY get turned off, or GCONV_LIBS_LIST pinned to a subset?"
fi

# =============================================================================
section "Logitech pairing (ltunify + mister-pair-logitech)"
# =============================================================================

# The CLI, and the wrapper that is the only thing meant to invoke it. Both, not
# either: the wrapper without ltunify is a script that dies on its own preflight
# check, and ltunify without the wrapper is a tool that will cheerfully pair to
# the wrong receiver (docs/logitech-pairing.md section 4).
require_present "usr/bin/ltunify" "ltunify CLI"
require_present "usr/sbin/mister-pair-logitech" "mister-pair-logitech wrapper"

# The udev rule upstream's `make install` would have dropped in. Asserted ABSENT
# rather than merely not-installed, because the way it would come back is
# somebody "fixing" ltunify.mk to use the stock install target -- at which point
# this fails and says why. It grants seat users access via TAG+="uaccess", which
# needs logind/elogind (not on this image), to a node root already owns.
require_absent "usr/lib/udev/rules.d/42-logitech-unify-permissions.rules" \
	"ltunify udev permission rule (deliberately not installed)"
require_absent "etc/udev/rules.d/42-logitech-unify-permissions.rules" \
	"ltunify udev permission rule in /etc (deliberately not installed)"

# read-dev-usbmon is upstream's usbmon-capture debugging tool. LTUNIFY_BUILD_CMDS
# builds only the `ltunify` target specifically so this never ships; it needs
# CONFIG_USB_MON (not enabled) and its helper is documented upstream as broken.
require_absent "usr/bin/read-dev-usbmon" \
	"ltunify's read-dev-usbmon debug tool (deliberately not built)"

# =============================================================================
section "USB full-speed mode (mister-usb-full-speed, docs/dwc2-usb-irq.md)"
# =============================================================================
# Scripts/usb_full_speed_mode.sh launches the tool; S09 runs its `boot` verb, which acts only on the card flag.

require_present "usr/sbin/mister-usb-full-speed" "mister-usb-full-speed tool"
FS_INIT="etc/init.d/S09usb-full-speed"
if tar_has "$FS_INIT"; then
	mode=$(tar tvf "$ROOTFS_TAR" -- "./$FS_INIT" 2>/dev/null | awk '{print $1; exit}')
	case "$mode" in
	-rwx*|-r-x*) pass "$FS_INIT present and executable ($mode)" ;;
	*) fail "$FS_INIT present and executable" "mode is '$mode', not executable -- rcS would skip it" ;;
	esac
	# shellcheck disable=SC2016 # matches a literal $TOOL in the script
	if tar xOf "$ROOTFS_TAR" "./$FS_INIT" | grep -qF '"$TOOL" boot'; then
		pass "$FS_INIT runs mister-usb-full-speed boot"
	else
		fail "$FS_INIT runs mister-usb-full-speed boot" "the every-boot choice would do nothing"
	fi
else
	fail "$FS_INIT present and executable" "not in rootfs.tar -- the every-boot choice would do nothing"
fi

# =============================================================================
section "CPU isolation (mister-cpu-isolation, docs/cpu-isolation.md)"
# =============================================================================
# Scripts/cpu_isolation.sh launches the tool; S03 runs its `boot` verb, and taskset does the work.

require_present "usr/sbin/mister-cpu-isolation" "mister-cpu-isolation tool"
require_present "usr/bin/taskset" "taskset (mister-cpu-isolation moves threads with it)"
CI_INIT="etc/init.d/S03cpu-isolation"
if tar_has "$CI_INIT"; then
	mode=$(tar tvf "$ROOTFS_TAR" -- "./$CI_INIT" 2>/dev/null | awk '{print $1; exit}')
	case "$mode" in
	-rwx*|-r-x*) pass "$CI_INIT present and executable ($mode)" ;;
	*) fail "$CI_INIT present and executable" "mode is '$mode', not executable -- rcS would skip it" ;;
	esac
	# shellcheck disable=SC2016 # matches a literal $TOOL in the script
	if tar xOf "$ROOTFS_TAR" "./$CI_INIT" | grep -qF '"$TOOL" boot'; then
		pass "$CI_INIT runs mister-cpu-isolation boot"
	else
		fail "$CI_INIT runs mister-cpu-isolation boot" "the every-boot choice would do nothing"
	fi
else
	fail "$CI_INIT present and executable" "not in rootfs.tar -- the every-boot choice would do nothing"
fi

# =============================================================================
section "Drive health (smartctl, mister-smart-info, docs/smart-drive-info.md)"
# =============================================================================
# smartctl only: external.mk drops smartd, its config and the drivedb updater.

require_present "usr/sbin/smartctl" "smartctl (smartmontools)"
require_present "usr/sbin/mister-smart-info" "mister-smart-info tool"
require_absent "usr/sbin/smartd" "smartd daemon" "the smartctl-only hook in external.mk did not run"
require_absent "usr/sbin/update-smart-drivedb" "update-smart-drivedb" "the smartctl-only hook in external.mk did not run"
require_absent "etc/smartd.conf" "smartd.conf" "the smartctl-only hook in external.mk did not run"

# =============================================================================
section "Process sandboxing (minijail, docs/minijail.md)"
# =============================================================================

require_present "usr/bin/minijail0" "minijail0"
require_present "usr/lib/libminijailpreload.so" "libminijailpreload.so (the -T dynamic preload)"
# LIBDIR=/usr/lib is what puts this path in the binary; -T dynamic loads it from there.
if tar xOf "$ROOTFS_TAR" ./usr/bin/minijail0 2>/dev/null | grep -aqF /usr/lib/libminijailpreload.so; then
	pass "minijail0's compiled-in preload path is /usr/lib/libminijailpreload.so"
else
	fail "minijail0's compiled-in preload path is /usr/lib/libminijailpreload.so" \
		"string not found in usr/bin/minijail0 -- was LIBDIR=/usr/lib dropped from minijail.mk?"
fi

# =============================================================================
section "BitTorrent (transmission, issue #186)"
# =============================================================================

# The daemon plus the four utils. transmission-remote is the one that matters
# most and is the easiest to lose: it comes from the BASE package's ENABLE_UTILS
# (default ON, never passed by Buildroot), not from _DAEMON, so a future
# Buildroot that starts passing -DENABLE_UTILS=OFF would take the entire
# headless interface away while the daemon still built and this file still
# passed -- unless remote is asserted separately. See docs/bittorrent.md §1.
require_present "usr/bin/transmission-daemon" "transmission-daemon"
require_present "usr/bin/transmission-remote" "transmission-remote (base package, ENABLE_UTILS)"
require_present "usr/bin/transmission-create" "transmission-create"
require_present "usr/bin/transmission-edit" "transmission-edit"
require_present "usr/bin/transmission-show" "transmission-show"

# Asserted ABSENT, deliberately: libtransmission is a static library, so
# transmission-cli would be a second full copy of the engine -- for the one
# binary that has no file-selection options at all (docs/buildroot-config.md
# §5.10). The way it comes back is somebody turning on BR2_PACKAGE_TRANSMISSION_CLI
# "for completeness", at which point this fails and says why.
require_absent "usr/bin/transmission-cli" \
	"transmission-cli (deliberately not built -- static libtransmission, no file selection)"
require_absent "usr/bin/transmission-gtk" "transmission-gtk (no X on this image)"

# THE INIT SCRIPT MUST BE OURS, not the one package/transmission installs.
# Filename-only presence proves nothing here: both files are called
# S92transmission and Buildroot's overlay copy is what decides which one lands.
# Upstream's runs as the `transmission` user out of /var/config -- i.e. inside
# linux.img, which every OS update replaces wholesale, taking resume/ and
# torrents/ with it. The two markers below are the two things that must be
# true of ours (docs/init-parity.md, docs/bittorrent.md §2).
TM_INIT="etc/init.d/S92transmission"
if ! tar_has "$TM_INIT"; then
	fail "$TM_INIT is the MiSTer overlay script" "$TM_INIT not in rootfs.tar"
else
	mode=$(tar tvf "$ROOTFS_TAR" -- "./$TM_INIT" 2>/dev/null | awk '{print $1; exit}')
	tm_init_body=$(tar xOf "$ROOTFS_TAR" "./$TM_INIT" 2>/dev/null || true)
	case "$mode" in
	-rwx*) : ;;
	*) fail "$TM_INIT is the MiSTer overlay script" "mode is '$mode', not executable" ;;
	esac
	if printf '%s' "$tm_init_body" | grep -qF "/media/fat/linux/transmission"; then
		pass "$TM_INIT keeps its state on /media/fat (survives an OS update)"
	else
		fail "$TM_INIT keeps its state on /media/fat (survives an OS update)" \
			"no /media/fat/linux/transmission in the shipped script -- package/transmission's own S92transmission (TRANSMISSION_HOME=/var/config/...) overwrote the overlay?"
	fi
	# OFF BY DEFAULT is the ADR 0031 (2026-09-21 amendment) regression oracle:
	# on a fresh card that directory does not exist, so the script must exit 0
	# before it starts anything.
	# shellcheck disable=SC2016 # the pattern matches a literal $HOME_DIR in the script
	if printf '%s' "$tm_init_body" | grep -qE '^\[ -d "\$HOME_DIR" \] \|\| exit 0'; then
		pass "$TM_INIT is off by default (opt-in directory gate)"
	else
		fail "$TM_INIT is off by default (opt-in directory gate)" \
			"the '[ -d \$HOME_DIR ] || exit 0' guard is gone -- the daemon would auto-start and listen on every boot (ADR 0031 amendment, 2026-09-21)"
	fi
	# JAILED, never root (docs/bittorrent.md §8.1): the shared helper (checked
	# with bluetoothd above), uid 8422 and DAC override only from its config file.
	tm_conf_body=$(tar xOf "$ROOTFS_TAR" ./etc/minijail/transmission.conf 2>/dev/null || true)
	if printf '%s' "$tm_init_body" | grep -qxF '. /usr/lib/mister/jail.sh' &&
		printf '%s' "$tm_init_body" | grep -qxF 'JAIL_NAME=transmission' &&
		printf '%s' "$tm_conf_body" | grep -qxF 'u = 8422' &&
		printf '%s' "$tm_conf_body" | grep -qxF 'g = 8422' &&
		printf '%s' "$tm_conf_body" | grep -qxF 'c = 0x2'; then
		pass "$TM_INIT runs the daemon through $JAIL_LIB as uid 8422 with CAP_DAC_OVERRIDE only"
	else
		fail "$TM_INIT runs the daemon through $JAIL_LIB as uid 8422 with CAP_DAC_OVERRIDE only" \
			"$TM_INIT no longer sources $JAIL_LIB, or etc/minijail/transmission.conf lost u/g = 8422 or c = 0x2"
	fi
	# Opt-in and network-facing, so it stays fail-closed: never the unjailed start.
	if printf '%s' "$tm_init_body" | grep -qF 'jail_launch_unjailed'; then
		fail "$TM_INIT never starts the daemon unjailed" \
			"it calls jail_launch_unjailed -- transmission must fail closed (docs/minijail.md, \"When the jail fails\")"
	else
		pass "$TM_INIT never starts the daemon unjailed"
	fi
	# Landlock, and the writable state bound noexec (docs/bittorrent.md §8.1).
	if printf '%s' "$tm_conf_body" | grep -qxF 'fs-path-rx = /usr' &&
		printf '%s' "$tm_conf_body" | grep -qxF 'fs-path-advanced-rw = /media/fat/linux/transmission' &&
		printf '%s' "$tm_conf_body" | grep -qF 'MS_REMOUNT|MS_NOEXEC'; then
		pass "etc/minijail/transmission.conf: Landlock rules and a noexec state mount"
	else
		fail "etc/minijail/transmission.conf: Landlock rules and a noexec state mount" \
			"fs-path-rx = /usr, the state directory's Landlock rule or its noexec remount is gone"
	fi
	# Syslog with levels (patches/transmission/0001): the option is built in, and passed
	# with the /dev/log bind it needs. A dropped patch makes the daemon reject its arguments.
	if tar xOf "$ROOTFS_TAR" ./usr/bin/transmission-daemon 2>/dev/null | grep -aqF 'log-syslog'; then
		pass "transmission-daemon has --log-syslog (patches/transmission/0001)"
	else
		fail "transmission-daemon has --log-syslog (patches/transmission/0001)" \
			"the patch did not apply -- $TM_INIT passes --log-syslog, which the daemon would reject"
	fi
	if printf '%s' "$tm_init_body" | grep -qF -- '-b /dev/log' &&
		printf '%s' "$tm_init_body" | grep -qF 'log=--log-syslog'; then
		pass "$TM_INIT binds /dev/log and passes --log-syslog"
	else
		fail "$TM_INIT binds /dev/log and passes --log-syslog" \
			"the bind or the option is gone -- the daemon's log loses its levels"
	fi
	# No logger pipe (the daemon logs itself), and no pidfile: the jail has no /var/run.
	if printf '%s' "$tm_init_body" | grep -qF -- "--pid-file ''" &&
		! printf '%s' "$tm_init_body" | grep -q '^[^#]*JAIL_LOG_TAG'; then
		pass "$TM_INIT passes --pid-file '' and pipes nothing through logger"
	else
		fail "$TM_INIT passes --pid-file '' and pipes nothing through logger" \
			"a settings.json pidfile would fail in the jail, or JAIL_LOG_TAG is back"
	fi
	tm_passwd=$(tar xOf "$ROOTFS_TAR" ./etc/passwd 2>/dev/null | grep '^transmission:' || true)
	if [ "$(printf '%s' "$tm_passwd" | cut -d: -f3)" = 8422 ]; then
		pass "the transmission user is pinned to uid 8422 (board/mister/de10nano/users.table)"
	else
		fail "the transmission user is pinned to uid 8422 (board/mister/de10nano/users.table)" \
			"etc/passwd has '${tm_passwd:-no transmission line}' -- BR2_ROOTFS_USERS_TABLES dropped?"
	fi
	# And it must not ship a settings.json of its own: the seed is written on
	# the CARD at first opt-in, never into the read-only rootfs.
	require_absent "var/config/transmission-daemon/settings.json" \
		"a settings.json inside linux.img (state belongs on /media/fat)"
fi

# =============================================================================
section "Summary"
# =============================================================================

echo ""
printf '%s\n' "${SUMMARY[@]}"
echo ""
printf '%s: %d passed, %d failed, %d skipped (%d total)\n' \
	"$prog" "$PASS_COUNT" "$FAIL_COUNT" "$SKIP_COUNT" "$((PASS_COUNT + FAIL_COUNT + SKIP_COUNT))"

# The full transcript above is long and the interesting part is at the top of it.
# Everything from here down is the digest: skips, then failures, then the verdict
# -- newest-reader-first, so `tail -n 30` answers "what broke and why" on its own.

# A SKIP is NOT a pass: the check did not run. Easy to miss in a green-looking
# wall of text (a missing qemu-arm silently skips the locale, timezone, ABI and
# Python gates), so name them rather than leaving them as a bare count.
if [ "$SKIP_COUNT" -gt 0 ]; then
	echo ""
	printf -- '---- SKIPPED (%d) -- these checks did NOT run ----\n' "$SKIP_COUNT"
	for _e in "${SKIPPED[@]}"; do
		printf '  SKIP  %s\n' "${_e%%$'\t'*}"
		printf '%s\n' "${_e#*$'\t'}" | sed 's/^/          /'
	done
fi

if [ "$FAIL_COUNT" -gt 0 ]; then
	echo ""
	printf -- '==== FAILURES (%d) ====\n' "$FAIL_COUNT"
	for _e in "${FAILED[@]}"; do
		_name="${_e%%$'\t'*}"
		_why="${_e#*$'\t'}"
		printf '  FAIL  %s\n' "$_name"
		# sed, not printf: a reason is often multi-line (a Python traceback, a
		# diff). printf would indent only the first line and let the rest ragged
		# out of the block, which is precisely when you most want it readable.
		[ -n "$_why" ] && printf '%s\n' "$_why" | sed 's/^/          /'
		# Surface each failure in the PR's Files-changed / run UI, not just in a
		# 3000-line log nobody opens. %0A is how a GitHub annotation carries a
		# newline; a raw one would truncate the message at the first line.
		if [ -n "${GITHUB_ACTIONS:-}" ]; then
			printf '::error title=ci-tests: %s::%s\n' "$_name" "${_why//$'\n'/%0A}"
		fi
	done
fi

# Machine-readable, and the thing to upload as a CI artifact / paste into a bug.
# Never fatal: a read-only or missing build dir must not turn a green run red.
CI_TESTS_LOG="${CI_TESTS_LOG:-$BUILD_DIR/ci-tests-results.txt}"
if { : > "$CI_TESTS_LOG"; } 2>/dev/null; then
	{
		printf '# %s -- %s\n' "$prog" "$(date -u +%Y-%m-%dT%H:%M:%SZ)"
		printf '# build-dir: %s\n' "$BUILD_DIR"
		printf '%s\n' "${SUMMARY[@]}"
		printf '# %d passed, %d failed, %d skipped (%d total)\n' \
			"$PASS_COUNT" "$FAIL_COUNT" "$SKIP_COUNT" \
			"$((PASS_COUNT + FAIL_COUNT + SKIP_COUNT))"
	} > "$CI_TESTS_LOG"
	echo ""
	printf 'results written to %s\n' "$CI_TESTS_LOG"
fi

echo ""
if [ "$FAIL_COUNT" -gt 0 ]; then
	echo "==== RESULT: FAIL ===="
	exit 1
fi
echo "==== RESULT: PASS ===="
exit 0
