################################################################################
#
# de25-memtest-core
#
################################################################################

# MemTest for base generation 1 (Quartus 26.3; docs/de25-sdcard.md), at the PSX core's SDRAM setting (CL2).
DE25_MEMTEST_CORE_VERSION = de25-memtest-20261206
DE25_MEMTEST_CORE_SITE = https://github.com/mcfbytes/MemTest_MiSTer/releases/download/$(DE25_MEMTEST_CORE_VERSION)
DE25_MEMTEST_CORE_SOURCE = memtest_DE25.core.rbf
DE25_MEMTEST_CORE_EXTRA_DOWNLOADS = $(DE25_MEMTEST_CORE_SITE)/memtest_DE25.core.json
DE25_MEMTEST_CORE_LICENSE = GPL-2.0+, GPL-3.0+ (the DE25 framework)
DE25_MEMTEST_CORE_REDISTRIBUTE = YES
DE25_MEMTEST_CORE_INSTALL_TARGET = NO
DE25_MEMTEST_CORE_INSTALL_IMAGES = YES
DE25_MEMTEST_CORE_DEPENDENCIES = host-python3

# Main lists _Utility/<name>_<date>.rbf as <name> and reads the .json beside it.
DE25_MEMTEST_CORE_CARD_NAME = MemTest_20261206

define DE25_MEMTEST_CORE_EXTRACT_CMDS
	cp $(DE25_MEMTEST_CORE_DL_DIR)/memtest_DE25.core.rbf $(DE25_MEMTEST_CORE_DL_DIR)/memtest_DE25.core.json $(@D)/
endef

# The same fail-closed check as the Menu core's.
define DE25_MEMTEST_CORE_BUILD_CMDS
	$(HOST_DIR)/bin/python3 -I $(DE25_MENU_CORE_PKGDIR)/check-core.py \
		$(@D)/memtest_DE25.core.rbf $(@D)/memtest_DE25.core.json $(DE25_QSPI_IMAGE_HPS_IO_HASH)
endef

define DE25_MEMTEST_CORE_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(@D)/memtest_DE25.core.rbf $(BINARIES_DIR)/de25-cores/_Utility/$(DE25_MEMTEST_CORE_CARD_NAME).rbf
	$(INSTALL) -D -m 0644 $(@D)/memtest_DE25.core.json $(BINARIES_DIR)/de25-cores/_Utility/$(DE25_MEMTEST_CORE_CARD_NAME).json
endef

$(eval $(generic-package))
