################################################################################
#
# de25-psx-core
#
################################################################################

# The PSX core for base generation 1 (Quartus 26.3; docs/de25-sdcard.md): on-board SDRAM at CL2, fabric LPDDR4.
DE25_PSX_CORE_VERSION = de25-psx-20261206
DE25_PSX_CORE_SITE = https://github.com/mcfbytes/PSX_MiSTer/releases/download/$(DE25_PSX_CORE_VERSION)
DE25_PSX_CORE_SOURCE = PSX_DE25.core.rbf
DE25_PSX_CORE_EXTRA_DOWNLOADS = $(DE25_PSX_CORE_SITE)/PSX_DE25.core.json
DE25_PSX_CORE_LICENSE = GPL-2.0
DE25_PSX_CORE_REDISTRIBUTE = YES
DE25_PSX_CORE_INSTALL_TARGET = NO
DE25_PSX_CORE_INSTALL_IMAGES = YES
DE25_PSX_CORE_DEPENDENCIES = host-python3

# Main lists _Console/<name>_<date>.rbf as <name> and reads the .json beside it.
DE25_PSX_CORE_CARD_NAME = PSX_20261206

define DE25_PSX_CORE_EXTRACT_CMDS
	cp $(DE25_PSX_CORE_DL_DIR)/PSX_DE25.core.rbf $(DE25_PSX_CORE_DL_DIR)/PSX_DE25.core.json $(@D)/
endef

# The same fail-closed check as the Menu core's.
define DE25_PSX_CORE_BUILD_CMDS
	$(HOST_DIR)/bin/python3 -I $(DE25_MENU_CORE_PKGDIR)/check-core.py \
		$(@D)/PSX_DE25.core.rbf $(@D)/PSX_DE25.core.json $(DE25_QSPI_IMAGE_HPS_IO_HASH)
endef

define DE25_PSX_CORE_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(@D)/PSX_DE25.core.rbf $(BINARIES_DIR)/de25-cores/_Console/$(DE25_PSX_CORE_CARD_NAME).rbf
	$(INSTALL) -D -m 0644 $(@D)/PSX_DE25.core.json $(BINARIES_DIR)/de25-cores/_Console/$(DE25_PSX_CORE_CARD_NAME).json
endef

$(eval $(generic-package))
