################################################################################
#
# external.mk for the MISTER BR2_EXTERNAL tree
#
# Pulls in every package .mk under package/*/*.mk. P3.1 added the Realtek
# Wi-Fi kernel-module packages; v9 narrowed the SELECTED set (defconfig) to the
# three 802.11ac chips with no mainline USB driver -- rtl8812au, rtl8814au-morrownr
# and rtl8821au-morrownr -- and moved 8188eu/8188fu/8821cu/8822bu onto in-kernel
# drivers (rtl8xxxu/rtw88; the now-deselected packages stay in the tree as a
# selectable fallback). P3.2 added xone (Xbox One/Series accessory driver) the
# same way (see PLAN.md §6, TASKS.md class D/E). This is the standard Buildroot
# br2-external idiom, so new packages need no change here — just add
# package/<name>/<name>.mk.
#
################################################################################

include $(BR2_EXTERNAL_MISTER_PATH)/package/pkg-kernel-module-rt.mk
include $(sort $(wildcard $(BR2_EXTERNAL_MISTER_PATH)/package/*/*.mk))

# Backport of Buildroot ce34b0b: perf on Linux >= 7.4 builds Rust tests with any host rustc.
# Drop at the next pin bump that carries it.
PERF_MAKE_FLAGS += NO_RUST=1

# Every enabled kernel-module package must also build for linux-rt
# (docs/buildroot-config.md §5.47).
ifeq ($(BR2_PACKAGE_LINUX_RT),y)
MISTER_RT_KMOD_MISSING = $(foreach p,$(PACKAGES),$(if $(value $(call UPPERCASE,$(p))_KERNEL_MODULES_BUILD),$(if $(value $(call UPPERCASE,$(p))_RT_KERNEL_MODULES_BUILD),,$(p))))
ifneq ($(strip $(MISTER_RT_KMOD_MISSING)),)
$(error kernel-module package(s) not built for linux-rt: $(MISTER_RT_KMOD_MISSING); add $$(eval $$(kernel-module-rt)) after $$(eval $$(kernel-module)), docs/buildroot-config.md §5.47)
endif
endif

# The stage-1 initramfs is embedded by linux/linux-ext-mister-initramfs.mk
# (a Buildroot "linux extension", included by linux/linux.mk before the
# kernel package is evaluated -- the only hook early enough to make the
# kernel DEPEND on package/mister-initramfs). It used to live here as a
# LINUX_KCONFIG_FIXUP_CMDS append against a cpio from a second Buildroot
# tree; ADR 0030 moved both the cpio and the fixup into the main build.


################################################################################
#
# dhcpcd: pin the hook set so it cannot depend on the BUILD HOST.
#
# dhcpcd's own ./configure decides which dhcpcd-hooks to install by probing the
# machine it runs on -- `which ntpd`, `which chronyd`,
# /usr/lib/systemd/systemd-timesyncd, `which ypbind` -- unless it is handed the
# list explicitly (configure: `if ! $HOOKSET` around the probes; HOOKSET is
# only set by --with-hooks). Buildroot's package/dhcpcd/dhcpcd.mk passes no
# --with-hooks, so the TARGET image inherited the host's daemons: a GitHub
# runner (ntpd/chronyd on PATH) shipped 50-ntp.conf, a developer box with
# systemd-timesyncd and no ntpd shipped 50-timesyncd.conf instead -- and the
# build was green either way. Found 2026-09-02 by diffing a CI image against a
# local one (docs/init-parity.md, dhcpcd row).
#
# This appends to the package's own CONFIG_OPTS -- legal because Buildroot
# includes BR2_EXTERNAL .mk files after package/*/*.mk (work/buildroot/
# Makefile: package includes first, then $(BR2_EXTERNAL_MKS)) and the
# DHCPCD_CONFIGURE_CMDS `define` expands $(DHCPCD_CONFIG_OPTS) when the recipe
# RUNS, not when the .mk is parsed. No Buildroot patch, no dhcpcd patch.
#
# The values reproduce the canonical (CI-built) image exactly: the base hooks
# 01-test/20-resolv.conf/30-hostname are unconditional in hooks/Makefile;
# `ntp.conf` selects 50-ntp.conf (we ship classic ntpd, BR2_PACKAGE_NTP, so
# DHCP-offered NTP servers land in /etc/ntp.conf as on stock); `yp.conf` keeps
# the 50-yp.conf EXAMPLE hook under /usr/share/dhcpcd/hooks, which CI also
# shipped. Names are hook stems: configure's find_hook() matches
# [0-9][0-9]-<stem>[.conf], so "ntp.conf" is right and "50-ntp.conf" silently
# matches nothing (verified against dhcpcd 10.2.4's configure).
# scripts/check-linux-img.sh asserts the resulting hook set, fail-closed.
#
################################################################################
ifeq ($(BR2_PACKAGE_DHCPCD),y)
DHCPCD_CONFIG_OPTS += --with-hooks=ntp.conf --with-eghooks=yp.conf
endif

# usr/bin/kill: util-linux owns it, as on stock; stop coreutils also installing it
# (last-install-wins race). Rationale: docs/package-manifest.md §4f.
ifeq ($(BR2_PACKAGE_COREUTILS)$(BR2_PACKAGE_UTIL_LINUX_KILL),yy)
ifeq ($(filter --enable-install-program=kill$(comma)uptime,$(COREUTILS_CONF_OPTS)),)
$(error coreutils.mk no longer passes --enable-install-program=kill,uptime; re-check the usr/bin/kill fix in external.mk)
endif
COREUTILS_CONF_OPTS := $(subst --enable-install-program=kill$(comma)uptime,--enable-install-program=uptime,$(COREUTILS_CONF_OPTS))
endif

################################################################################
#
# U-Boot / DE25-Nano: the QSPI-write audit as a build assertion.
#
# docs/de25-uboot.md section 7 is a hand-audited table of every U-Boot Kconfig
# symbol, command and default-environment string that could reach the DE25's
# QSPI flash (SDM firmware + the phase-1 HPS bitstream + the factory SPL --
# no power-loss-safe update path on this board, so a write there is
# brick-class with JTAG-only recovery). docs/de25-boot-chain.md section 5's
# final bullet and its section 9.3 open-concern row both record, as of
# 2026-08-21, that "no release writes QSPI" is "a policy, enforced by prose
# only" -- no CI check pins a DE25 U-Boot config to the audited state. This
# hook is that check, moved from prose into the build (docs/uboot-tasks.md
# DU2): a wrong fragment request, a wrong resolved .config, or a QSPI-write
# command string reaching u-boot.itb, fails `make uboot-rebuild` outright,
# naming both docs.
#
# Same mechanism as the dhcpcd block above: BR2_EXTERNAL_MKS is included by
# Buildroot's own Makefile AFTER every package/*.mk (work/buildroot/Makefile:
# package includes first, then $(BR2_EXTERNAL_MKS)), so UBOOT_POST_BUILD_HOOKS
# already carries its Buildroot-default value here, and appending to it is
# legal. The hook body is $(call)ed from $(BUILD_DIR)/%/.stamp_built's own
# recipe (package/pkg-generic.mk), where $(@D) is the package's build
# directory ($(BUILD_DIR)/uboot-<version>) -- no Buildroot patch, no U-Boot
# patch.
#
# Guarded on the DE25 U-Boot board defconfig specifically, not merely
# "aarch64": the repo's other board-distinguishing idiom is by architecture
# (package/mister-initramfs/mister-initramfs.mk:35, BR2_arm vs BR2_aarch64),
# but BR2_TARGET_UBOOT_BOARD_DEFCONFIG says directly "this is the DE25 U-Boot
# build", which is the fact this hook actually depends on. It is therefore
# inert on the DE10 tree, where that symbol is "socfpga_de10_nano": `make
# O=output printvars VARS='UBOOT_%_HOOKS MISTER_UBOOT_%'` there lists only the
# DE10 hook below [V, 2026-09-14, docs/de25-nano-tasks.md DU7 addition 1].
#
# THREE THINGS ARE AUDITED, and the first exists because of a trap:
#
#   1. The FRAGMENT (board/mister/de25nano/uboot.fragment). A fragment line
#      asking for one of these symbols does NOT necessarily show up in the
#      resolved .config: ENV_IS_IN_UBI `depends on MTD_UBI` and `depends on
#      CMD_UBI` (u-boot env/Kconfig), both off here, so kconfig SILENTLY DROPS
#      the request -- merge_config.sh prints an "override" warning and the
#      resolved .config gains no line at all. de25-uboot.md section 7 says
#      exactly this ("strictly stronger than 'not set' -- there is no line to
#      flip"), which is good news for safety and bad news for a checker that
#      only reads the resolved config: the request would pass unnoticed today
#      and become live the moment some other change satisfied its
#      dependencies. A fragment that asks to re-open a brick-class hazard is a
#      defect whether or not kconfig happened to grant it, so it fails here.
#
#   2. The RESOLVED .config ($(@D)/.config) -- section 7's table proper,
#      including CONFIG_ENV_IS_IN_FAT=y, the one permitted env location.
#
#   3. The built u-boot.itb, by `strings`: the default environment is compiled
#      in as text, and section 7's sharpest finding (the stock `bootcmd_qspi`,
#      `"ubi detach; sf probe && ... saveenv && ubi part root"`) is a QSPI
#      write living in a STRING, not in a symbol. One documented exception is
#      allowed and is pinned by its exact head -- see the comment on
#      QSPI_ENV_EXEMPT below.
#
################################################################################
ifeq ($(call qstrip,$(BR2_TARGET_UBOOT_BOARD_DEFCONFIG)),socfpga_agilex5)

# Section 7's symbol table, as one extended-regex alternation. Anchored with
# "^CONFIG_" and followed by "=" at the use site, so CONFIG_MTD matches
# CONFIG_MTD= and CONFIG_MTD_UBI= (its own alternative) but never
# CONFIG_SPL_MTD= or CONFIG_BLOBLIST_SIZE=.
MISTER_DE25_QSPI_SYMS = ENV_IS_IN_UBI|ENV_IS_IN_SPI_FLASH|ENV_IS_IN_NAND|ENV_IS_IN_MMC|SPI_FLASH_UNLOCK_ALL|SPI_FLASH_MTD|CMD_SPI|CMD_SF[A-Z_]*|DFU[A-Z_]*|CMD_DFU|FASTBOOT|EFI_CAPSULE[A-Z_]*|CMD_MTD[A-Z_]*|CMD_UBI[A-Z_]*|CMD_NAND|DM_MTD|MTD_UBI|MTD_RAW_NAND|HANDOFF|BLOBLIST

# Command strings that must not appear in the built FIT, plus the erase/write
# verbs that would make one of them dangerous. Section 7 names the first three.
MISTER_DE25_QSPI_STRS = sf probe|sf erase|sf write|sf update|ubi part|ubi create|mtdparts|mtd erase|mtd write|nand erase|nand write

# The ONE permitted `sf probe` occurrence, pinned by the head of its line.
#
# DEVIATION FROM docs/uboot-tasks.md DU2, stated plainly: DU2 asks for a
# u-boot.itb "free of `sf probe`". The good build is not, and cannot be
# without a U-Boot patch: include/configs/socfpga_soc64_common.h defines the
# default-env variable `linux_qspi_enable` unconditionally (unlike
# bootcmd_qspi, which is gated on CONFIG_CMD_SF and is genuinely absent here
# [V, checked]), so the string is compiled into every socfpga_soc64 build. Its
# CALLER: board_prep_linux() (arch/arm/mach-socfpga/board.c:194-197) runs it
# under `if (use_fit && IS_ENABLED(CONFIG_CADENCE_QSPI))`. CADENCE_QSPI is now
# on for the read-only qspiread (de25-uboot.md section 7), so two other gates
# keep it inert: CMD_SF, proven absent above, so `sf probe` is an unknown
# command; and PREBOOT's `setenv linux_qspi_enable` deletes the variable. A
# bare `mtdparts=` line is the MTD core's own read-only prefix parser
# (drivers/mtd/mtd_uboot.c), and the strings check drops it.
#
# The exemption is deliberately the narrowest that lets the good build pass:
# ONE occurrence, on a line starting with this exact text. Any second
# occurrence, any `sf probe` elsewhere, and any edit to the head of this
# variable (a bump that rewrites it, or someone splicing a write into the
# front of it) fails the build and forces a re-audit. Closing the deviation
# properly means guarding linux_qspi_enable under CONFIG_CADENCE_QSPI in the
# carried section-8 U-Boot patch -- upstreamable, out of DU2's scope, noted
# for DU5-prep.
MISTER_DE25_QSPI_ENV_EXEMPT = linux_qspi_enable=if sf probe; then echo Enabling QSPI at Linux DTB
# The one sanctioned writer: sdmflash, run only by this preboot line (de25-uboot.md §14).
# Its second script, core.scr, only reads (§15; post-image.sh refuses one that writes).
MISTER_DE25_QSPI_PREBOOT = setenv fdt_high 0x9d000000; setenv linux_qspi_enable; if test -e mmc 0:1 de25-qspi/flash.scr; then load mmc 0:1 $${scriptaddr} de25-qspi/flash.scr && source $${scriptaddr}; fi; if test -e mmc 0:1 de25-boot/core.scr; then load mmc 0:1 $${scriptaddr} de25-boot/core.scr && source $${scriptaddr}; fi; if test -e mmc 0:2 linux/u-boot.txt; then load mmc 0:2 $${scriptaddr} linux/u-boot.txt && env import -t $${scriptaddr} $${filesize}; fi

define MISTER_UBOOT_DE25_QSPI_AUDIT
	@set -eu; \
	cfg='$(@D)/.config'; \
	itb='$(@D)/u-boot.itb'; \
	frags='$(UBOOT_KCONFIG_FRAGMENT_FILES)'; \
	syms='$(MISTER_DE25_QSPI_SYMS)'; \
	strs='$(MISTER_DE25_QSPI_STRS)'; \
	exempt='$(MISTER_DE25_QSPI_ENV_EXEMPT)'; \
	doc1='docs/de25-uboot.md section 7'; \
	doc2='docs/de25-boot-chain.md section 5'; \
	for f in $$frags; do \
		[ -f "$$f" ] || continue; \
		hits=$$(grep -E "^[[:space:]]*CONFIG_($$syms)=" "$$f" || true); \
		[ -n "$$hits" ] || continue; \
		echo "MiSTer QSPI-write audit FAILED ($$doc1, $$doc2): $$f asks to enable a symbol this board must never carry --" >&2; \
		echo "$$hits" | sed 's/^/  /' >&2; \
		echo "  A fragment request is a defect even when kconfig drops it for unmet dependencies" >&2; \
		echo "  (ENV_IS_IN_UBI depends on MTD_UBI and CMD_UBI, both off here), because the resolved" >&2; \
		echo "  .config would then look clean while the file still asks to re-open a brick-class" >&2; \
		echo "  hazard. See $$doc1 and $$doc2." >&2; \
		exit 1; \
	done; \
	if [ ! -f "$$cfg" ]; then \
		echo "MiSTer QSPI-write audit: $$cfg not found -- cannot check against $$doc1 / $$doc2" >&2; \
		exit 1; \
	fi; \
	hits=$$(grep -E "^CONFIG_($$syms)=" "$$cfg" || true); \
	if [ -n "$$hits" ]; then \
		echo "MiSTer QSPI-write audit FAILED ($$doc1, $$doc2): the following symbols must be absent or unset in the resolved config --" >&2; \
		echo "$$hits" | sed 's/^/  /' >&2; \
		exit 1; \
	fi; \
	if ! grep -q '^CONFIG_ENV_IS_IN_FAT=y$$' "$$cfg"; then \
		echo "MiSTer QSPI-write audit FAILED ($$doc1, $$doc2): CONFIG_ENV_IS_IN_FAT=y is required -- FAT on the SD card is the only environment location this board may use" >&2; \
		exit 1; \
	fi; \
	if [ ! -f "$$itb" ]; then \
		echo "MiSTer QSPI-write audit: $$itb not found -- cannot check for embedded QSPI-write strings ($$doc1)" >&2; \
		exit 1; \
	fi; \
	hits=$$(strings "$$itb" | grep -E "$$strs" | sed '/^$$/d' | grep -vx 'mtdparts=' || true); \
	bad=$$(printf '%s\n' "$$hits" | sed '/^$$/d' | grep -v -F -e "$$exempt" || true); \
	nallowed=$$(printf '%s\n' "$$hits" | sed '/^$$/d' | grep -c -F -e "$$exempt" || true); \
	nverbs=$$(printf '%s\n' "$$hits" | sed '/^$$/d' | grep -F -e "$$exempt" | grep -oE "$$strs" | grep -c . || true); \
	if [ -n "$$bad" ] || [ "$$nallowed" -gt 1 ] || [ "$$nverbs" -gt 1 ]; then \
		echo "MiSTer QSPI-write audit FAILED ($$doc1, $$doc2): u-boot.itb carries a QSPI command string that is not the one documented, gate-closed exception --" >&2; \
		printf '%s\n' "$$hits" | sed '/^$$/d;s/^/  /' | cut -c1-120 >&2; \
		echo "  The only permitted occurrence is ONE line, carrying ONE of these verbs, beginning:" >&2; \
		echo "    $$exempt" >&2; \
		echo "  ($$doc1's linux_qspi_enable row: inert because CMD_SF is compiled out, which this hook" >&2; \
		echo "  has just re-proved, and PREBOOT deletes the variable.)" >&2; \
		exit 1; \
	fi; \
	pre='$(MISTER_DE25_QSPI_PREBOOT)'; \
	if grep -q '^CONFIG_CMD_SOCFPGA_SDMFLASH=y$$' "$$cfg" && \
		! grep -qxF "CONFIG_PREBOOT=\"$$pre\"" "$$cfg"; then \
		echo "MiSTer QSPI-write audit FAILED (docs/de25-uboot.md section 14): sdmflash is compiled in but CONFIG_PREBOOT is not the one pinned line --" >&2; \
		grep '^CONFIG_PREBOOT=' "$$cfg" | sed 's/^/  /' >&2 || echo "  (no CONFIG_PREBOOT)" >&2; \
		exit 1; \
	fi; \
	echo "MiSTer QSPI-write audit ($$doc1, $$doc2): PASS -- fragment, resolved .config and u-boot.itb all clean"
endef

UBOOT_POST_BUILD_HOOKS += MISTER_UBOOT_DE25_QSPI_AUDIT

endif # BR2_TARGET_UBOOT_BOARD_DEFCONFIG = socfpga_agilex5 (DE25-Nano)

ifeq ($(BR2_TARGET_ARM_TRUSTED_FIRMWARE),y)
# TF-A v2.16 builds from its contrib/dtc and contrib/zlib submodules, which the git tarball
# leaves out: dtc at its pin (v1.8.1), zlib from Buildroot's libzlib (docs/de25-uboot.md §8).
MISTER_TFA_DTC = dtc-1.8.1.tar.xz
ARM_TRUSTED_FIRMWARE_EXTRA_DOWNLOADS += https://cdn.kernel.org/pub/software/utils/dtc/$(MISTER_TFA_DTC)
define MISTER_TFA_CONTRIB_DTC
	mkdir -p $(@D)/contrib/dtc
	$(XZCAT) $(ARM_TRUSTED_FIRMWARE_DL_DIR)/$(MISTER_TFA_DTC) | \
		$(TAR) --strip-components=1 -C $(@D)/contrib/dtc $(TAR_OPTIONS) -
endef
ARM_TRUSTED_FIRMWARE_POST_EXTRACT_HOOKS += MISTER_TFA_CONTRIB_DTC

# Buildroot's own idiom (cf. qt5webengine); the explicit rule is needed because
# external.mk is read after boot/, when TF-A's patch rule is already expanded.
ARM_TRUSTED_FIRMWARE_PATCH_DEPENDENCIES += libzlib
$(ARM_TRUSTED_FIRMWARE_TARGET_PATCH): | libzlib-patch
arm-trusted-firmware-all-source: libzlib-all-source
arm-trusted-firmware-all-legal-info: libzlib-all-legal-info
ARM_TRUSTED_FIRMWARE_LICENSE := $(ARM_TRUSTED_FIRMWARE_LICENSE), GPL-2.0+ or BSD-2-Clause (libfdt, from dtc)
define MISTER_TFA_CONTRIB_ZLIB
	mkdir -p $(@D)/contrib/zlib
	cp $(LIBZLIB_DIR)/*.[ch] $(@D)/contrib/zlib/
endef
ARM_TRUSTED_FIRMWARE_POST_PATCH_HOOKS += MISTER_TFA_CONTRIB_ZLIB
endif

################################################################################
#
# U-Boot / DE10-Nano: the resolved-.config assertion inside the build.
#
# docs/uboot-mainline-port.md section 5 step 2 names this exact symbol list as
# the acceptance test for "the five deltas" (section 3.1): a fragment line
# ASKING for a symbol is not proof the symbol survived into the RESOLVED
# .config. A future Buildroot bump, a U-Boot bump that moves a Kconfig
# default out from under board/mister/de10nano/uboot.fragment, or a hand edit
# of the fragment itself, could drop one of them silently -- nothing short of
# reading $(@D)/.config after `olddefconfig` runs would notice. This hook is
# that read, moved from a one-time manual check (plan section 6's "Structural
# assertions") into every build, per docs/uboot-tasks.md task U3: "This is
# what makes the Buildroot-bump-moves-U-Boot case fail loudly."
#
# Same mechanism as the DE25 QSPI-audit block above: BR2_EXTERNAL_MKS is
# included by Buildroot's own Makefile AFTER every package/*.mk
# (work/buildroot/Makefile: package includes first, then
# $(BR2_EXTERNAL_MKS)), so UBOOT_POST_BUILD_HOOKS already carries its
# Buildroot-default value here, and appending to it is legal. The hook body
# is $(call)ed from $(BUILD_DIR)/%/.stamp_built's own recipe
# (package/pkg-generic.mk), where $(@D) is the package's build directory
# ($(BUILD_DIR)/uboot-<version>) -- no Buildroot patch, no U-Boot patch.
#
# Guarded on the DE10 U-Boot board defconfig specifically, the sibling of the
# DE25 block's own guard above: `make O=output-de25 printvars
# VARS='UBOOT_%_HOOKS MISTER_UBOOT_%'` on the DE25 tree must not print this
# hook's name, the same way the DE25 block is inert on the DE10 tree.
#
# Each symbol below is cited to the plan section that actually derives it,
# not forced onto section 3.1's five-row table where a symbol did not come
# from there: ENV_IS_IN_MMC/ENV_OFFSET/ENV_SIZE are section 3.3's
# environment-LOCATION divergence, not section 3.1 row 5 (which is the
# environment TEXT content, i.e. ENV_USE_DEFAULT_ENV_TEXT_FILE);
# TEXT_BASE is section 3.3's uImage-entry-point divergence and section 3.6's
# wiring; SPL_PAD_TO is section 3.5's size/headroom (the four 64 KiB SPL
# copies); CMD_MEMORY is section 3.4 (`mt`); ARCH_SOCFPGA_GEN5 is the Kconfig
# precondition section 3.1 row 1's own citation (common/spl/Kconfig:587)
# names by name.
#
################################################################################
ifeq ($(call qstrip,$(BR2_TARGET_UBOOT_BOARD_DEFCONFIG)),socfpga_de10_nano)

define MISTER_UBOOT_DE10_CONFIG_AUDIT
	@set -eu; \
	cfg='$(@D)/.config'; \
	spl='$(@D)/spl/u-boot-spl'; \
	nm='$(TARGET_NM)'; \
	doc='docs/uboot-mainline-port.md'; \
	if [ ! -f "$$cfg" ]; then \
		echo "MiSTer DE10 U-Boot resolved-.config audit: $$cfg not found -- cannot check against $$doc section 5 step 2" >&2; \
		exit 1; \
	fi; \
	fail=0; \
	assert_eq() { \
		sym=$$1; val=$$2; cite=$$3; \
		got=$$(grep -E "^CONFIG_$${sym}=" "$$cfg" || true); \
		want="CONFIG_$${sym}=$${val}"; \
		if [ "$$got" != "$$want" ]; then \
			echo "MiSTer DE10 U-Boot resolved-.config audit FAILED ($$doc): expected $$want in $$cfg, found '$${got:-<absent>}' -- $$cite" >&2; \
			fail=1; \
		fi; \
	}; \
	assert_unset() { \
		sym=$$1; cite=$$2; \
		got=$$(grep -E "^CONFIG_$${sym}=" "$$cfg" || true); \
		if [ -n "$$got" ]; then \
			echo "MiSTer DE10 U-Boot resolved-.config audit FAILED ($$doc): CONFIG_$${sym} must be unset in $$cfg, found '$$got' -- $$cite" >&2; \
			fail=1; \
		fi; \
	}; \
	assert_eq SYS_MMCSD_RAW_MODE_U_BOOT_USE_PARTITION_TYPE y 'section 3.1 row 1, SPL raw-mode selector'; \
	assert_eq SYS_MMCSD_RAW_MODE_U_BOOT_PARTITION_TYPE 0xa2 'section 3.1 row 1, SPL raw-mode selector (the type-0xA2 contract, boot-chain section 2.1)'; \
	assert_unset SYS_MMCSD_RAW_MODE_U_BOOT_USE_SECTOR 'section 3.1 row 1 and section 6 forbidden diffs, USE_SECTOR reappearing'; \
	assert_eq FS_EXFAT y 'section 3.1 row 3, exFAT'; \
	assert_eq ENV_IS_IN_MMC y 'section 3.3 bullet 2, environment location; boot-chain section 5 Consequence (b)'; \
	assert_eq ENV_OFFSET 0x200 'section 3.3 bullet 2, environment location; boot-chain section 5 Consequence (b)'; \
	assert_eq ENV_SIZE 0x1000 'section 3.3 bullet 2, environment location; boot-chain section 5 Consequence (b)'; \
	assert_eq ENV_USE_DEFAULT_ENV_TEXT_FILE y 'section 3.1 row 5, the entire environment'; \
	assert_eq TEXT_BASE 0x01000040 'section 3.3 bullet 1, uImage entry point; section 3.6, Buildroot wiring'; \
	assert_eq SPL_PAD_TO 0x10000 'section 3.5, size and headroom, the four SPL copies'; \
	assert_eq ARCH_SOCFPGA_GEN5 y 'section 3.1 row 1, the Kconfig precondition common/spl/Kconfig:587 names'; \
	assert_eq CMD_MEMORY y 'section 3.4, mt'; \
	if [ ! -f "$$spl" ]; then \
		echo "MiSTer DE10 U-Boot resolved-.config audit: $$spl not found -- cannot check for board_spl_mmc_get_uboot_raw_sector ($$doc section 3.1 row 2)" >&2; \
		fail=1; \
	elif ! "$$nm" "$$spl" 2>/dev/null | grep -q ' board_spl_mmc_get_uboot_raw_sector$$'; then \
		echo "MiSTer DE10 U-Boot resolved-.config audit FAILED ($$doc): board_spl_mmc_get_uboot_raw_sector not linked into $$spl -- section 3.1 row 2, the dead +0x200 hook fix" >&2; \
		fail=1; \
	fi; \
	if [ "$$fail" -ne 0 ]; then exit 1; fi; \
	echo "MiSTer DE10 U-Boot resolved-.config audit ($$doc): PASS -- section 3.1/3.3/3.4/3.5/3.6 deltas all present in $$cfg, board_spl_mmc_get_uboot_raw_sector linked into $$spl"
endef

UBOOT_POST_BUILD_HOOKS += MISTER_UBOOT_DE10_CONFIG_AUDIT

endif # BR2_TARGET_UBOOT_BOARD_DEFCONFIG = socfpga_de10_nano (DE10-Nano)

# Tune the DE10 kernel (and its out-of-tree modules) for the A9; the kernel's own -march=armv7-a
# otherwise defaults GCC 15's scheduling to Cortex-A53. See docs/de10-kernel-tuning.md.
ifeq ($(BR2_cortex_a9),y)
LINUX_CFLAGS += -mtune=cortex-a9
endif

# smartctl only: no smartd daemon, its config, or the drivedb updater (needs gpg); the drive
# database is compiled into smartctl. docs/buildroot-config.md §5.48.
ifeq ($(BR2_PACKAGE_SMARTMONTOOLS),y)
define MISTER_SMARTMONTOOLS_SMARTCTL_ONLY
	rm -f $(TARGET_DIR)/usr/sbin/smartd $(TARGET_DIR)/usr/sbin/update-smart-drivedb \
		$(TARGET_DIR)/etc/smartd.conf $(TARGET_DIR)/etc/smartd_warning.sh
	rm -rf $(TARGET_DIR)/etc/smartd_warning.d $(TARGET_DIR)/usr/share/smartmontools
endef
SMARTMONTOOLS_POST_INSTALL_TARGET_HOOKS += MISTER_SMARTMONTOOLS_SMARTCTL_ONLY
endif
