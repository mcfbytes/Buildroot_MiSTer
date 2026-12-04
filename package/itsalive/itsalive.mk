################################################################################
#
# itsalive
#
################################################################################

# ItsAlive_MiSTer: bring up HDMI + /dev/fb0 on a MiSTer with no Main_MiSTer
# running. On the DE10 it ships ONLY in the stage-1 cpio (never the rootfs),
# where it draws the first-boot installer's "installing, do not power off"
# splash (ADR 0020 section 9, issue #185; ADR 0033) and the boot-time exFAT
# repair's (ADR 0026 section 6). On the DE25, which has no stage-1 cpio yet,
# it ships in the rootfs as /usr/bin/itsalive, a manual tool that nothing runs
# at boot: its fabric guard refuses an unconfigured fabric, but a boot script
# calling it would still need one. Upstream Buildroot 2026.08 has
# no such package (checked: nothing under work/buildroot/package/its*).
#
# THE FIRST CARGO PACKAGE IN THIS TREE. Three things worth knowing:
#
#   1. host-rustc is pulled in automatically by $(cargo-package) and resolves
#      to host-rust-bin: a ~200 MB prebuilt toolchain download plus a ~30 MB
#      rust-std for the target triple, no compile. The triple Buildroot derives
#      for the DE10 (armv7 + EABIHF + glibc) is armv7-unknown-linux-gnueabihf,
#      whose std tarball package/rust-bin/rust-bin.hash already pins (Slint
#      pulls the same toolchain into the same build).
#
#   2. THE BINARY IS STATIC: the stage-1 cpio has no libc, and on glibc
#      ITSALIVE_CARGO_ENV below asks for +crt-static (2026-10-08). The
#      crate's own .cargo/config.toml also asks for rust-lld and +crt-static so
#      that upstream's CI can cross-link with nothing installed; Buildroot's
#      cargo infrastructure hands cargo its linker and rustflags through
#      CARGO_TARGET_<TRIPLE>_LINKER / _RUSTFLAGS environment variables, which
#      cargo ranks ABOVE a config file, so the two do not fight: Buildroot's
#      arm-buildroot-linux-gnueabihf-gcc does the link, and
#      package/mister-initramfs/verify.sh fails the build unless `file` reports
#      "statically linked".
#
#   3. THE .hash LINE IS NOT THE HASH OF THE GITHUB TARBALL. $(cargo-package)
#      sets ITSALIVE_DOWNLOAD_POST_PROCESS = cargo, so what lands in dl/ -- and
#      what is checked -- is the post-`cargo vendor` itsalive-<sha>-cargo6.tar.gz
#      repacked by Buildroot's own support/download/helpers. Same situation as
#      azcopy's -go2 tarball; read package/itsalive/itsalive.hash before touching
#      the value, and NEVER add this package to renovate-hash-sync.yml's
#      HASH_SYNC_PACKAGES (case 1's curl-and-hash loop would write a
#      plausible-looking wrong value).
#
# Pinned to a commit, not a tag: the project cuts no releases, and
# renovate.json's git-refs manager for it tracks master's HEAD exactly like the
# out-of-tree driver pins. a2869a0 is the tip of ItsAlive_MiSTer's `de25`
# branch, two commits on the master 797378a the 2026-09-21 rig session verified
# on a DE10-Nano (docs/testlogs/); it adds the DE25 register path and leaves
# the DE10's words and order unchanged. Until master fast-forwards to it,
# Renovate will offer 797378a, which is a downgrade.
ITSALIVE_VERSION = a2869a081be5d058bc5f148bbc338d9879da65fc
ITSALIVE_SITE = $(call github,mcfbytes,ItsAlive_MiSTer,$(ITSALIVE_VERSION))
ITSALIVE_LICENSE = GPL-3.0+
ITSALIVE_LICENSE_FILES = LICENSE

# Static: the stage-1 initramfs has no libc. Replaces pkg-cargo.mk's ARM RUSTFLAGS, so
# its one flag is repeated here; the later assignment wins.
ITSALIVE_RUSTFLAGS = -Clink-arg=-Wl,--allow-multiple-definition -Ctarget-feature=+crt-static
# rustc >= 1.99 makes this static-pie on armv7, which needs an rcrt1.o our ARM glibc lacks.
ifeq ($(BR2_arm),y)
ITSALIVE_RUSTFLAGS += -Crelocation-model=static
endif
ITSALIVE_CARGO_ENV = \
	CARGO_TARGET_$(call UPPERCASE,$(RUSTC_TARGET_NAME))_RUSTFLAGS="$(ITSALIVE_RUSTFLAGS)"

ITSALIVE_BIN = $(ITSALIVE_DIR)/target/$(RUSTC_TARGET_NAME)/$(if $(BR2_ENABLE_DEBUG),debug,release)/itsalive

# Built for the stage-1 cpio only, which copies ITSALIVE_BIN.
ifeq ($(BR2_PACKAGE_MISTER_INITRAMFS_ITSALIVE),y)
ITSALIVE_INSTALL_TARGET = NO
endif

$(eval $(cargo-package))
