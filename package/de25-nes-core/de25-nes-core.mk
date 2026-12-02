################################################################################
#
# de25-nes-core
#
################################################################################

# The NES core for base generation 1 (Quartus 26.3; docs/de25-sdcard.md).
DE25_NES_CORE_VERSION = de25-nes-20261202
DE25_NES_CORE_SITE = https://github.com/mcfbytes/NES_MiSTer/releases/download/$(DE25_NES_CORE_VERSION)
DE25_NES_CORE_SOURCE = NES_DE25.core.rbf
DE25_NES_CORE_EXTRA_DOWNLOADS = $(DE25_NES_CORE_SITE)/NES_DE25.core.json
DE25_NES_CORE_LICENSE = GPL-3.0
DE25_NES_CORE_REDISTRIBUTE = YES
DE25_NES_CORE_INSTALL_TARGET = NO
DE25_NES_CORE_INSTALL_IMAGES = YES
DE25_NES_CORE_DEPENDENCIES = host-python3

define DE25_NES_CORE_EXTRACT_CMDS
	cp $(DE25_NES_CORE_DL_DIR)/NES_DE25.core.rbf $(DE25_NES_CORE_DL_DIR)/NES_DE25.core.json $(@D)/
endef

# The same fail-closed check as the Menu core's.
define DE25_NES_CORE_BUILD_CMDS
	$(HOST_DIR)/bin/python3 -I $(DE25_MENU_CORE_PKGDIR)/check-core.py \
		$(@D)/NES_DE25.core.rbf $(@D)/NES_DE25.core.json $(DE25_QSPI_IMAGE_HPS_IO_HASH)
endef

# Main lists _Console/NES_<date>.rbf as "NES" and reads the .json beside it; MGLs find it too.
define DE25_NES_CORE_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(@D)/NES_DE25.core.rbf $(BINARIES_DIR)/de25-cores/_Console/NES_20261202.rbf
	$(INSTALL) -D -m 0644 $(@D)/NES_DE25.core.json $(BINARIES_DIR)/de25-cores/_Console/NES_20261202.json
endef

$(eval $(generic-package))
