#!/usr/bin/env bash
#
# fetch-sdcard-payload.sh — fetch, verify, and stage every EXTERNAL payload
# item the full-SD-card installer image needs (docs/decisions/0017-...md §4,
# the 0020 amendment, TASKS.md P5.3, PLAN.md §8).
#
# This is a BUILD-TIME tool. It does not touch our own build outputs
# (output/images/linux.img, output/images/zImage_dtb, the installer
# zImage_dtb) — that overlay is scripts/mk-sdcard.sh's job, which runs this
# script first and then copies OUR artifacts on top, exactly mirroring how
# .github/workflows/release.yml's "Assemble release tree" step overlays its
# own fresh linux.img/zImage_dtb over an otherwise-stock files/linux/ tree.
#
# Sources staged, and why each is safe/necessary:
#
#   1. The pinned stock release_20260912 archive (SAME URL/MD5/SHA256/size as
#      .github/workflows/release.yml — do not let these drift independently;
#      if release.yml's STOCK_* values ever change, mirror the change here).
#      Upstream commits it as split 7z volumes (.7z.001 + .7z.002), so
#      STOCK_RELEASE_URL is a whitespace-separated list of volume URLs that
#      are concatenated, in order, into one stock_release.7z; the MD5/
#      SHA256/size pins are those of the JOINED file (the only form the
#      on-device 7za ever sees -- docs/verification/stock-release-20260907.md
#      §6.2; the 2026-09-12 move to release_20260912 is recorded in
#      docs/verification/stock-release-20260912.md). We verify it byte-for-byte
#      BEFORE extracting anything from it, then
#      extract more members than release.yml does (which only takes
#      files/linux/*): files/linux/*, files/MiSTer, files/menu.rbf,
#      files/MiSTer_example.ini, files/Scripts/update.sh — the Windows-
#      installer-only members release.yml deliberately skips are exactly
#      what a from-scratch installer needs. uboot.img/updateboot are
#      re-verified by hash after extraction, same defense-in-depth
#      release.yml applies.
#   2. Scripts/update_all.sh — theypsilon/Update_All_MiSTer, raw file at a
#      pinned commit, sha256-verified (see PINNED_UPDATE_ALL_* below).
#   3. Scripts/wifi.sh — MiSTer-devel/Scripts_MiSTer, other_authors/wifi.sh,
#      raw file at a pinned commit, sha256-verified (see PINNED_WIFI_SH_*
#      below; path confirmed via docs/wifi-parity.md and the live repo).
#   4. _Console/*.rbf cores — MiSTer-devel/Distribution_MiSTer, ONLY when
#      SDCARD_CORES=1 (opt-in "full" variant). Not hash-pinned per the
#      accepted design (cores churn too fast for a stable per-file hash to
#      be worth maintaining) — instead pinned to a single source COMMIT
#      (PINNED_CORES_COMMIT below) for traceability, fetched via the GitHub
#      Contents API at that commit, and each file's size is cross-checked
#      against what that same API call reported (catches a truncated
#      download without requiring a content hash).
#
# Usage:
#   scripts/fetch-sdcard-payload.sh [STAGE_DIR]
#   STAGE_DIR=/some/dir scripts/fetch-sdcard-payload.sh
#   SDCARD_CORES=1 scripts/fetch-sdcard-payload.sh
#
# STAGE_DIR precedence: $1 wins over $STAGE_DIR wins over the default
# "<repo-root>/output-sdcard-stage" (the top-level Makefile's
# per-stage output-* naming).
#
# Result: <STAGE_DIR>/mister-payload/ populated per docs/verification/
# sdcard-payload.md's contract:
#   linux/...        (entire stock files/linux/*; mk-sdcard.sh overwrites
#                      linux/linux.img + linux/zImage_dtb with our own)
#   MiSTer            (stock files/MiSTer)
#   menu.rbf          (stock files/menu.rbf)
#   MiSTer.ini        (stock files/MiSTer_example.ini, renamed)
#   Scripts/update.sh, Scripts/update_all.sh, Scripts/wifi.sh
#   _Console/*.rbf    (only if SDCARD_CORES=1)
#
# Idempotent: safe to re-run. The large stock archive is downloaded once and
# cached under <STAGE_DIR>/.fetch-cache/ (skipped on a re-run if it is
# already present and still passes size+MD5+SHA-256); everything else is
# small enough that we simply re-fetch and re-verify every run, except
# already-downloaded core .rbf files (skipped if already present at the
# expected size).
#
# Exit: 0 = success. Non-zero + a message on stderr on any verification
# failure, missing tool, or network error (curl --retry covers transient
# blips; a hash/size mismatch is never retried — it means the wrong bytes
# arrived, not a flaky network).

set -o errexit
set -o nounset
set -o pipefail

# --- Locate the repo root -----------------------------------------------
# Assigned then marked readonly separately: `readonly X="$(cmd)"` masks
# cmd's exit status (shellcheck SC2155), matching the rest of scripts/.
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
readonly REPO_ROOT

# --- STAGE_DIR: $1 > $STAGE_DIR env > default ----------------------------
STAGE_DIR="${1:-${STAGE_DIR:-$REPO_ROOT/output-sdcard-stage}}"
readonly STAGE_DIR
readonly CACHE_DIR="$STAGE_DIR/.fetch-cache"
readonly WORK_DIR="$STAGE_DIR/.fetch-work"
readonly PAYLOAD_DIR="$STAGE_DIR/mister-payload"

# --- SDCARD_CORES: opt-in "full" variant ---------------------------------
SDCARD_CORES="${SDCARD_CORES:-0}"
readonly SDCARD_CORES

# --- Pinned stock reference archive --------------------------------------
# MUST match .github/workflows/release.yml's env block of the same names
# byte-for-byte. Overridable via environment so a caller (e.g. release.yml
# itself, once it wires this script in) can export its own copies instead
# of us duplicating the literals — but the defaults below are the source of
# truth if nothing overrides them.
: "${STOCK_RELEASE_URL:=https://raw.githubusercontent.com/MiSTer-devel/SD-Installer-Win64_MiSTer/cd80db9c0ab64ba38be95071a090a80c367d63cf/release_20260912.7z.001 https://raw.githubusercontent.com/MiSTer-devel/SD-Installer-Win64_MiSTer/cd80db9c0ab64ba38be95071a090a80c367d63cf/release_20260912.7z.002}"
: "${STOCK_RELEASE_MD5:=7cec2206e2a1133aa307c541219aa08f}"
: "${STOCK_RELEASE_SHA256:=35fcbaca57cd2471b1d353f3dd4bae7c7e67256f8c5c8b2d6d5cbcc78269a7ea}"
: "${STOCK_RELEASE_SIZE:=126546478}"
: "${STOCK_UBOOT_SHA256:=e2d46cf9fe1ec40ca2c9c7409870249f267e06f70e5736dc6d30b4e21fe62a64}"
: "${STOCK_UBOOT_SIZE:=515141}"
: "${STOCK_UPDATEBOOT_SHA256:=6ff2d50a080e26d7173b61c52083e9cc42ca658db0c5031b4da1c45c74a562f2}"
: "${STOCK_UPDATEBOOT_SIZE:=407}"

# --- Pinned Scripts/update_all.sh ----------------------------------------
# theypsilon/Update_All_MiSTer, path "update_all.sh" (repo root), pinned to a
# commit on that repo's default branch.
#
# AUTOMATED -- do not bump by hand. Renovate's `git-refs` custom manager
# (renovate.json, dep "theypsilon/Update_All_MiSTer") rewrites the _COMMIT
# line below; renovate-hash-sync.yml then refetches the raw file at that
# commit and rewrites the _SHA256/_SIZE lines in the same PR (case 4,
# scripts/hash-sync-sdcard-payload.sh). `git log -- scripts/fetch-sdcard-
# payload.sh` is the bump record; deliberately NOT restated as an "as of
# <date>" comment here, which Renovate cannot update and which would
# therefore start lying on the first automatic bump.
readonly PINNED_UPDATE_ALL_COMMIT="69ac49d50eef86cd18910bc189a8b2670c3a003e"
readonly PINNED_UPDATE_ALL_URL="https://raw.githubusercontent.com/theypsilon/Update_All_MiSTer/${PINNED_UPDATE_ALL_COMMIT}/update_all.sh"
readonly PINNED_UPDATE_ALL_SHA256="15db3c6050b5ee1960391344afe248ee49f25bdaae311051baeb7e77ab8c68f4"
readonly PINNED_UPDATE_ALL_SIZE="8628"

# --- Pinned Scripts/wifi.sh ------------------------------------------------
# MiSTer-devel/Scripts_MiSTer, path other_authors/wifi.sh (docs/wifi-parity.md
# confirms this exact path). Same automated bump path as update_all.sh above
# (Renovate dep "MiSTer-devel/Scripts_MiSTer" + renovate-hash-sync.yml case 4).
readonly PINNED_WIFI_SH_COMMIT="5005d03c43758b1a2cce61ae1a8c1d38b1fe34fa"
readonly PINNED_WIFI_SH_URL="https://raw.githubusercontent.com/MiSTer-devel/Scripts_MiSTer/${PINNED_WIFI_SH_COMMIT}/other_authors/wifi.sh"
readonly PINNED_WIFI_SH_SHA256="9d1e3165c44b25529fd71b4781ab848a2b0ce2b08815e9c6ffbc12ba9285e4f9"
readonly PINNED_WIFI_SH_SIZE="96637"

# --- Pinned _Console cores source commit (SDCARD_CORES=1 only) -----------
# MiSTer-devel/Distribution_MiSTer, default branch. Deliberately NOT per-file
# hash-pinned (user-waived caching for cores, per the accepted design in the
# plan this script implements) -- only the source commit is recorded, for
# traceability.
#
# AUTOMATED -- do not bump by hand. Renovate's `git-refs` custom manager
# (renovate.json, dep "MiSTer-devel/Distribution_MiSTer") rewrites the line
# below. It is the ONE payload pin with no companion sha256/size to refresh,
# so renovate-hash-sync.yml has nothing to rewrite for it -- but the bump is
# still not unattended: that workflow's case 5
# (scripts/hash-sync-cores-pin.sh) resolves CORES_API_URL at the NEW commit
# and fails the PR closed if the pin does not list a usable _Console at that
# commit. Without that check a cores bump would first be exercised at
# release time (release.yml's opt-in SDCARD_CORES=1 leg), which is the only
# place this pin is otherwise read.
#
# Any "as of <date>" note is deliberately absent -- Renovate cannot update a
# comment, so it would start lying on the first automatic bump. `git log --
# scripts/fetch-sdcard-payload.sh` is the bump record.
readonly PINNED_CORES_COMMIT="a7324383c51c6feaeb721be50149c05c15dba21a"
readonly CORES_API_URL="https://api.github.com/repos/MiSTer-devel/Distribution_MiSTer/contents/_Console?ref=${PINNED_CORES_COMMIT}"

# --- small helpers ---------------------------------------------------------
log() { printf 'fetch-sdcard-payload: %s\n' "$*"; }
err() { printf 'fetch-sdcard-payload: ERROR: %s\n' "$*" >&2; }
die() { err "$*"; exit 1; }

need_cmd() {
	command -v "$1" >/dev/null 2>&1 || die "required tool '$1' not found on PATH"
}

# size_of FILE -> stat -c %s, or empty string if the file does not exist.
size_of() {
	[ -f "$1" ] && stat -c %s "$1" || printf ''
}

# verify_file FILE EXPECTED_SIZE EXPECTED_SHA256 -> 0 if all match, else 1.
# Never fatal by itself -- callers decide whether a mismatch means
# "re-download" or "die".
verify_file() {
	local file="$1" want_size="$2" want_sha="$3"
	[ -f "$file" ] || return 1
	local got_size got_sha
	got_size="$(size_of "$file")"
	[ "$got_size" = "$want_size" ] || return 1
	got_sha="$(sha256sum "$file" | cut -d' ' -f1)"
	[ "$got_sha" = "$want_sha" ] || return 1
	return 0
}

# ============================================================================
# 1. Stock release archive: fetch (cached) + verify + extract needed members
# ============================================================================

fetch_verify_stock_archive() {
	local archive="$CACHE_DIR/stock_release.7z"
	mkdir -p "$CACHE_DIR"

	if [ -f "$archive" ]; then
		local size md5 sha
		size="$(size_of "$archive")"
		if [ "$size" = "$STOCK_RELEASE_SIZE" ]; then
			md5="$(md5sum "$archive" | cut -d' ' -f1)"
			sha="$(sha256sum "$archive" | cut -d' ' -f1)"
			if [ "$md5" = "$STOCK_RELEASE_MD5" ] && [ "$sha" = "$STOCK_RELEASE_SHA256" ]; then
				log "stock archive already cached and verified at $archive -- skipping download"
				return 0
			fi
		fi
		log "cached stock archive at $archive failed a check -- re-downloading"
		rm -f "$archive"
	fi

	# STOCK_RELEASE_URL is one or more volume URLs (whitespace-separated, in
	# order); the volumes are consecutive slices of one archive. The fetch +
	# join is scripts/verify-stock-payload.sh's `fetch-stock` -- ONE
	# implementation of the volume-order contract, shared with release.yml,
	# rather than a second copy here that would drift (it already had, on a
	# curl flag, before this call replaced the copy). That script reads the
	# pins from the environment and never defaults them, so the value this
	# script resolved above (env override or the default literal) is exported
	# for the duration of the call; on any failure it exits nonzero having
	# removed its own temp files, and `set -e` propagates that here.
	log "downloading stock release archive (volumes: $STOCK_RELEASE_URL)"
	STOCK_RELEASE_URL="$STOCK_RELEASE_URL" \
		"$REPO_ROOT/scripts/verify-stock-payload.sh" fetch-stock "$archive"

	local actual_size actual_md5 actual_sha256
	actual_size="$(stat -c %s "$archive")"
	[ "$actual_size" = "$STOCK_RELEASE_SIZE" ] ||
		die "stock_release.7z size $actual_size != expected $STOCK_RELEASE_SIZE"
	actual_md5="$(md5sum "$archive" | cut -d' ' -f1)"
	[ "$actual_md5" = "$STOCK_RELEASE_MD5" ] ||
		die "stock_release.7z MD5 $actual_md5 != expected $STOCK_RELEASE_MD5"
	actual_sha256="$(sha256sum "$archive" | cut -d' ' -f1)"
	[ "$actual_sha256" = "$STOCK_RELEASE_SHA256" ] ||
		die "stock_release.7z SHA-256 $actual_sha256 != expected $STOCK_RELEASE_SHA256"

	# Second, independent check: 7z's own internal CRCs (docs/downloader-
	# contract.md §5's own ordering; mirrors release.yml).
	if ! 7z t "$archive" >"$CACHE_DIR/stock-7z-test.log" 2>&1; then
		err "7z t $archive failed (corrupt archive despite matching hash)"
		cat "$CACHE_DIR/stock-7z-test.log" >&2
		die "aborting: stock archive failed internal-CRC test"
	fi
	log "stock archive verified: size/MD5/SHA-256/internal-CRC all match"
}

extract_stock_members() {
	local archive="$CACHE_DIR/stock_release.7z"
	local extract_dir="$WORK_DIR/stock-extract"
	rm -rf "$extract_dir"
	mkdir -p "$extract_dir"

	log "extracting needed members from stock archive"
	7z x -y "$archive" \
		"files/linux/*" \
		"files/MiSTer" \
		"files/menu.rbf" \
		"files/MiSTer_example.ini" \
		"files/Scripts/update.sh" \
		-o"$extract_dir" >/dev/null

	for member in \
		"files/linux/uboot.img" \
		"files/linux/updateboot" \
		"files/MiSTer" \
		"files/menu.rbf" \
		"files/MiSTer_example.ini" \
		"files/Scripts/update.sh"; do
		[ -f "$extract_dir/$member" ] || die "expected member '$member' missing after 7z extraction"
	done
}

reverify_uboot_updateboot() {
	local extract_dir="$WORK_DIR/stock-extract"
	local uboot="$extract_dir/files/linux/uboot.img"
	local updateboot="$extract_dir/files/linux/updateboot"

	verify_file "$uboot" "$STOCK_UBOOT_SIZE" "$STOCK_UBOOT_SHA256" ||
		die "uboot.img failed post-extraction size/sha256 verification -- NOT byte-identical to stock (docs/downloader-contract.md §8/§12)"
	verify_file "$updateboot" "$STOCK_UPDATEBOOT_SIZE" "$STOCK_UPDATEBOOT_SHA256" ||
		die "updateboot failed post-extraction size/sha256 verification"
	log "uboot.img and updateboot confirmed byte-identical to stock"
}

stage_stock_payload() {
	local extract_dir="$WORK_DIR/stock-extract/files"

	mkdir -p "$PAYLOAD_DIR/linux" "$PAYLOAD_DIR/Scripts"
	cp -a "$extract_dir/linux/." "$PAYLOAD_DIR/linux/"

	cp -f "$extract_dir/MiSTer" "$PAYLOAD_DIR/MiSTer"
	chmod 0755 "$PAYLOAD_DIR/MiSTer"

	cp -f "$extract_dir/menu.rbf" "$PAYLOAD_DIR/menu.rbf"
	cp -f "$extract_dir/MiSTer_example.ini" "$PAYLOAD_DIR/MiSTer.ini"
	cp -f "$extract_dir/Scripts/update.sh" "$PAYLOAD_DIR/Scripts/update.sh"
	chmod 0755 "$PAYLOAD_DIR/Scripts/update.sh"

	log "staged stock payload (linux/, MiSTer, menu.rbf, MiSTer.ini, Scripts/update.sh) into $PAYLOAD_DIR"
}

# ============================================================================
# 1b. Update-channel configuration — this project's own files, from the repo
# ============================================================================
# Staged AFTER stage_stock_payload() on purpose: that function does a
# `cp -a "$extract_dir/linux/."` and writes MiSTer.ini/Scripts/update.sh from
# the stock archive, and these files must survive that rather than be
# overwritten by it. No stock payload member carries these names today,
# but ordering it this way means a future stock release that does cannot
# silently win.
#
# What these do, one line each (full reasoning lives in the files themselves
# and in docs/user/onboarding.md):
#
#   downloader.ini
#       [MiSTer] update_linux = false — stops EVERY normal Downloader run from
#       applying a Linux image, so the official `distribution_mister` entry can
#       never overwrite ours. Cores and everything else still update normally.
#
#       It also reproduces Update All's OWN default database set
#       (distribution_mister, jtcores and
#       update_all_mister). That is not decoration: Update All only seeds those
#       defaults when downloader.ini does NOT exist
#       (transition_service.py, from_not_existing_downloader_ini), so shipping
#       this file at all suppresses the seeding. Reproducing the exact set keeps
#       a freshly flashed card equivalent to a stock one AND makes Update All
#       report the file as already canonical (does_downloader_ini_need_save ==
#       False), so it never rewrites it. distribution_mister must be declared
#       explicitly: the Downloader only auto-adds it when the base ini declares
#       NO databases at all (config_reader.py, _add_default_database).
#
#   Scripts/update_linux_modernization.sh
#       The one thing that updates OUR Linux image. It runs the Downloader
#       against its OWN private ini, in a private directory, declaring a single
#       database, with UPDATE_LINUX=true and --run-only. One candidate, so there
#       is nothing to sort and nothing to race, on every Downloader build.
#
#   Scripts/check_storage.sh
#       Checks this exFAT partition for damage and, if it finds any, offers to
#       repair it on the next boot (ADR 0026). A three-line shim: the tool is
#       /usr/sbin/mister-fsck-exfat in the rootfs, because a repair tool stored
#       on the partition it repairs is unavailable exactly when it is needed,
#       and because its other end is in the initramfs and the two must ship
#       together. Staged here only so the Scripts menu has an entry for it.
#
#   Scripts/pair_logitech.sh
#       Pairs a Logitech keyboard or mouse to a Unifying receiver
#       (docs/logitech-pairing.md). Same shim shape and same reason as
#       check_storage.sh above: the tool is /usr/sbin/mister-pair-logitech in
#       the rootfs, version-locked to the ltunify binary whose command grammar
#       it drives and whose always-exit-0 behaviour it works around, and both
#       ship inside one linux.img so they cannot drift. Staged here only so the
#       Scripts menu has an entry for it — which matters more than usual here,
#       because the user reaching for it may have no working keyboard to type a
#       command with.
#
#   Scripts/usb_full_speed_mode.sh
#       Switches USB full-speed mode (dwc2.fs_ddma, docs/dwc2-usb-irq.md). Same
#       shim shape: the tool is /usr/sbin/mister-usb-full-speed, shipped with the
#       kernel option it drives.
#
#   Scripts/cpu_isolation.sh
#       Keeps Linux work off CPU1 (docs/cpu-isolation.md). Same shim shape: the
#       tool is /usr/sbin/mister-cpu-isolation.
#
#   Scripts/security.sh
#       Shows and changes SSH and FTP security settings (ADR 0031). Same shim
#       shape: the tool is /usr/sbin/mister-security.
#
#   Scripts/smart_drive_info.sh
#       Shows USB drives' SMART health with smartctl (docs/smart-drive-info.md).
#       Same shim shape: the tool is /usr/sbin/mister-smart-info.
#
#   linux/security.conf
#       The hardened state a NEW card starts in (ADR 0031). The sdcard image is
#       the only thing that ships it: on an updated card the file is absent,
#       which means stock behaviour, so an upgrade changes nothing.
#
# Deliberately NOT staged here:
#
#   * a drop-in downloader_mister_linux_modernization.ini. The multi-db Linux
#     winner is chosen by position in downloader.ini (linux_updater.py sorts on
#     config['databases']), base-ini sections always precede drop-ins, and
#     Update All pins [distribution_mister] to the front — so a drop-in can
#     never outrank it. It would buy no protection while putting our database
#     into every normal update_all.sh run, where a transient failure of our
#     GitHub Pages site would fail the user's whole core update.
#
#   * (nothing else -- the updater keeps no state on the card, and there is no
#     boot-time component and no rootfs component to keep in step with it)
#
# A freshly flashed sdcard.img is therefore correctly configured with no user
# action at all: cores update, our Linux image stays put, and one entry in the
# Scripts menu updates it.

stage_update_channel() {
	local src="$REPO_ROOT/board/mister/de10nano/fat-payload"

	[ -d "$src" ] ||
		die "update-channel payload dir not found: $src"

	# Every Script, one loop. install.sh, uninstall.sh and the updater treat them
	# as one set too -- see install_scripts() in install.sh (ADR 0026).
	local scripts="Scripts/update_linux_modernization.sh Scripts/check_storage.sh Scripts/pair_logitech.sh Scripts/usb_full_speed_mode.sh Scripts/cpu_isolation.sh Scripts/security.sh Scripts/smart_drive_info.sh"
	local f
	for f in downloader.ini $scripts; do
		[ -f "$src/$f" ] || die "missing update-channel payload file: $src/$f"
	done

	mkdir -p "$PAYLOAD_DIR/Scripts"

	cp -f "$src/downloader.ini" "$PAYLOAD_DIR/downloader.ini"
	chmod 0644 "$PAYLOAD_DIR/downloader.ini"

	# 0755 explicitly rather than relying on cp -p / the checkout's mode: a
	# Scripts/ entry that lands 0644 is one the MiSTer menu will not run, and
	# nothing downstream notices.
	for f in $scripts; do
		cp -f "$src/$f" "$PAYLOAD_DIR/$f"
		chmod 0755 "$PAYLOAD_DIR/$f"
	done

	# A new card starts hardened; updates never ship this file (ADR 0031).
	[ -f "$src/linux/security.conf" ] || die "missing payload file: $src/linux/security.conf"
	cp -f "$src/linux/security.conf" "$PAYLOAD_DIR/linux/security.conf"
	chmod 0644 "$PAYLOAD_DIR/linux/security.conf"

	log "staged update-channel config (downloader.ini, $scripts, linux/security.conf)"
}

# ============================================================================
# 2. Scripts/update_all.sh and Scripts/wifi.sh — small, pinned raw fetches
# ============================================================================

fetch_pinned_script() {
	local url="$1" want_size="$2" want_sha="$3" dest="$4" label="$5"

	log "fetching $label"
	curl -fL --retry 3 --retry-connrefused -o "$dest.partial" "$url"
	mv -f "$dest.partial" "$dest"

	verify_file "$dest" "$want_size" "$want_sha" ||
		die "$label at $dest failed size/sha256 verification (expected size=$want_size sha256=$want_sha) -- pinned commit may have moved, or the fetch was tampered with"
	chmod 0755 "$dest"
	log "$label verified (sha256=$want_sha)"
}

fetch_update_all() {
	fetch_pinned_script \
		"$PINNED_UPDATE_ALL_URL" "$PINNED_UPDATE_ALL_SIZE" "$PINNED_UPDATE_ALL_SHA256" \
		"$PAYLOAD_DIR/Scripts/update_all.sh" \
		"Scripts/update_all.sh (theypsilon/Update_All_MiSTer@${PINNED_UPDATE_ALL_COMMIT})"
}

fetch_wifi_sh() {
	fetch_pinned_script \
		"$PINNED_WIFI_SH_URL" "$PINNED_WIFI_SH_SIZE" "$PINNED_WIFI_SH_SHA256" \
		"$PAYLOAD_DIR/Scripts/wifi.sh" \
		"Scripts/wifi.sh (MiSTer-devel/Scripts_MiSTer@${PINNED_WIFI_SH_COMMIT})"
}

# ============================================================================
# 3. _Console cores (SDCARD_CORES=1 only) -- no hash pin, commit-pin only
# ============================================================================

# Removes every entry of $1 that is not named in manifest $2's first column, so a core
# dropped or renamed at a newer pin does not survive from an earlier run.
prune_stale_cores() {
	local dir=$1 manifest=$2 f
	for f in "$dir"/* "$dir"/.[!.]*; do
		[ -e "$f" ] || [ -L "$f" ] || continue
		if ! cut -f1 "$manifest" | grep -qxF -- "${f##*/}"; then
			rm -rf -- "$f"
			log "_Console: removed ${f##*/}, not in the pinned listing"
		fi
	done
}

fetch_cores() {
	need_cmd jq

	local dest_dir="$PAYLOAD_DIR/_Console"
	mkdir -p "$dest_dir"

	log "listing _Console at MiSTer-devel/Distribution_MiSTer@${PINNED_CORES_COMMIT}"
	local listing="$WORK_DIR/console-listing.json"
	mkdir -p "$WORK_DIR"
	local -a auth_args=()
	if [ -n "${GITHUB_TOKEN:-}" ]; then
		auth_args=(-H "Authorization: Bearer $GITHUB_TOKEN")
	fi
	curl -fsSL --retry 3 --retry-connrefused \
		-H "Accept: application/vnd.github+json" \
		"${auth_args[@]}" \
		-o "$listing" \
		"$CORES_API_URL"

	# One jq pass builds a name<TAB>download_url<TAB>size manifest; the loop
	# below just reads it, instead of re-filtering the whole JSON document
	# on every iteration.
	local manifest="$WORK_DIR/console-manifest.tsv"
	jq -r '[.[] | select(.name | endswith(".rbf"))] | .[] | [.name, .download_url, (.size|tostring)] | @tsv' \
		"$listing" >"$manifest"

	local n
	n="$(wc -l <"$manifest")"
	[ "$n" -gt 0 ] || die "_Console listing at ${PINNED_CORES_COMMIT} returned zero .rbf files -- API shape changed or the pin is stale"
	log "found $n .rbf cores to fetch"

	local fetched=0 skipped=0 total_bytes=0
	local name url want_size got_size dest
	while IFS=$'\t' read -r name url want_size; do
		dest="$dest_dir/$name"
		got_size="$(size_of "$dest")"
		if [ "$got_size" = "$want_size" ]; then
			skipped=$((skipped + 1))
		else
			curl -fL --retry 3 --retry-connrefused -o "$dest.partial" "$url"
			mv -f "$dest.partial" "$dest"
			got_size="$(stat -c %s "$dest")"
			[ "$got_size" = "$want_size" ] ||
				die "core '$name' downloaded size $got_size != API-reported size $want_size (truncated/corrupt fetch)"
			fetched=$((fetched + 1))
		fi
		total_bytes=$((total_bytes + got_size))
	done <"$manifest"
	prune_stale_cores "$dest_dir" "$manifest"

	# Traceability record goes to WORK_DIR (build scratch), NOT inside
	# dest_dir: docs/verification/sdcard-payload.md §2 asserts every entry
	# under mister-payload/_Console/ matches "*.rbf" exactly, so nothing
	# else may be staged there.
	printf '%s\n' "$PINNED_CORES_COMMIT" >"$WORK_DIR/console-source-commit.txt"
	log "_Console: $fetched fetched, $skipped already present, $((total_bytes / 1024 / 1024)) MiB total (source commit ${PINNED_CORES_COMMIT}, recorded in $WORK_DIR/console-source-commit.txt)"
}

# ============================================================================
# main
# ============================================================================

main() {
	need_cmd curl
	need_cmd 7z
	need_cmd sha256sum
	need_cmd md5sum
	need_cmd stat

	mkdir -p "$STAGE_DIR" "$WORK_DIR" "$PAYLOAD_DIR"
	# A STAGE_DIR is reused across runs: start the payload empty, so a file dropped from it
	# cannot linger. _Console/ is kept for its per-core reuse; prune_stale_cores reconciles it.
	find "$PAYLOAD_DIR" -mindepth 1 -maxdepth 1 ! -name _Console -exec rm -rf {} +

	log "staging into $PAYLOAD_DIR (SDCARD_CORES=$SDCARD_CORES)"

	fetch_verify_stock_archive
	extract_stock_members
	reverify_uboot_updateboot
	stage_stock_payload
	stage_update_channel

	fetch_update_all
	fetch_wifi_sh

	if [ "$SDCARD_CORES" = "1" ]; then
		fetch_cores
	else
		# Reconcile with the requested variant even on a re-run against a
		# STAGE_DIR a PRIOR SDCARD_CORES=1 invocation populated (e.g. a
		# release.yml job building both sdcard.img and sdcard-full.img back
		# to back off one cached stock archive) -- otherwise a stale
		# _Console/ tree from that earlier run would silently survive into
		# what is supposed to be the minimal variant, violating the
		# exact-inventory contract in docs/verification/sdcard-payload.md.
		rm -rf "$PAYLOAD_DIR/_Console"
		log "SDCARD_CORES != 1 -- skipping _Console cores (minimal variant)"
	fi

	log "done. Payload staged at $PAYLOAD_DIR"
}

main "$@"
