################################################################################
#
# de25-menu-core
#
################################################################################

# The Menu core for base generation 1 (Quartus 26.3; docs/de25-sdcard.md).
DE25_MENU_CORE_VERSION = de25-menu-20261201
DE25_MENU_CORE_SITE = https://github.com/mcfbytes/Menu_MiSTer/releases/download/$(DE25_MENU_CORE_VERSION)
DE25_MENU_CORE_SOURCE = menu_DE25.core.rbf
DE25_MENU_CORE_EXTRA_DOWNLOADS = $(DE25_MENU_CORE_SITE)/menu_DE25.core.json
DE25_MENU_CORE_LICENSE = GPL-2.0-or-later
DE25_MENU_CORE_REDISTRIBUTE = YES
DE25_MENU_CORE_INSTALL_TARGET = NO
DE25_MENU_CORE_INSTALL_IMAGES = YES
DE25_MENU_CORE_DEPENDENCIES = host-python3

define DE25_MENU_CORE_EXTRACT_CMDS
	cp $(DE25_MENU_CORE_DL_DIR)/menu_DE25.core.rbf $(DE25_MENU_CORE_DL_DIR)/menu_DE25.core.json $(@D)/
endef

# A core whose HPS IO hash differs from the flash image's is refused by the SDM: fail here instead.
define DE25_MENU_CORE_BUILD_CMDS
	$(HOST_DIR)/bin/python3 -I $(DE25_MENU_CORE_PKGDIR)/check-core.py \
		$(@D)/menu_DE25.core.rbf $(@D)/menu_DE25.core.json $(DE25_QSPI_IMAGE_HPS_IO_HASH)
endef

define DE25_MENU_CORE_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(@D)/menu_DE25.core.rbf $(BINARIES_DIR)/de25-menu/menu.rbf
	$(INSTALL) -D -m 0644 $(@D)/menu_DE25.core.json $(BINARIES_DIR)/de25-menu/menu_DE25.core.json
endef

$(eval $(generic-package))
