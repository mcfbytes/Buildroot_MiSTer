################################################################################
#
# de25-nes-core
#
################################################################################

# The NES cores for base generation 1 (Quartus 26.3; docs/de25-sdcard.md): plain, and with the OCRAM mailbox.
DE25_NES_CORE_VERSION = de25-nes-20261202
DE25_NES_CORE_OCRAM_VERSION = de25-nes-ocram-20261202
DE25_NES_CORE_SITE = https://github.com/mcfbytes/NES_MiSTer/releases/download/$(DE25_NES_CORE_VERSION)
DE25_NES_CORE_OCRAM_SITE = https://github.com/mcfbytes/NES_MiSTer/releases/download/$(DE25_NES_CORE_OCRAM_VERSION)
DE25_NES_CORE_SOURCE = NES_DE25.core.rbf
DE25_NES_CORE_EXTRA_DOWNLOADS = \
	$(DE25_NES_CORE_SITE)/NES_DE25.core.json \
	$(DE25_NES_CORE_OCRAM_SITE)/NES_DE25_OCRAM.core.rbf \
	$(DE25_NES_CORE_OCRAM_SITE)/NES_DE25_OCRAM.core.json
DE25_NES_CORE_LICENSE = GPL-3.0
DE25_NES_CORE_REDISTRIBUTE = YES
DE25_NES_CORE_INSTALL_TARGET = NO
DE25_NES_CORE_INSTALL_IMAGES = YES
DE25_NES_CORE_DEPENDENCIES = host-python3

# Release name -> card name. Main lists _Console/<name>_<date>.rbf as <name> and reads the .json beside it.
DE25_NES_CORE_CORES = \
	NES_DE25:NES_20261202 \
	NES_DE25_OCRAM:NES_OCRAM_20261202

define DE25_NES_CORE_EXTRACT_CMDS
	$(foreach c,$(DE25_NES_CORE_CORES),
		cp $(DE25_NES_CORE_DL_DIR)/$(firstword $(subst :, ,$(c))).core.rbf \
			$(DE25_NES_CORE_DL_DIR)/$(firstword $(subst :, ,$(c))).core.json $(@D)/)
endef

# The same fail-closed check as the Menu core's.
define DE25_NES_CORE_BUILD_CMDS
	$(foreach c,$(DE25_NES_CORE_CORES),
		$(HOST_DIR)/bin/python3 -I $(DE25_MENU_CORE_PKGDIR)/check-core.py \
			$(@D)/$(firstword $(subst :, ,$(c))).core.rbf \
			$(@D)/$(firstword $(subst :, ,$(c))).core.json $(DE25_QSPI_IMAGE_HPS_IO_HASH))
endef

define DE25_NES_CORE_INSTALL_IMAGES_CMDS
	$(foreach c,$(DE25_NES_CORE_CORES),
		$(INSTALL) -D -m 0644 $(@D)/$(firstword $(subst :, ,$(c))).core.rbf \
			$(BINARIES_DIR)/de25-cores/_Console/$(lastword $(subst :, ,$(c))).rbf
		$(INSTALL) -D -m 0644 $(@D)/$(firstword $(subst :, ,$(c))).core.json \
			$(BINARIES_DIR)/de25-cores/_Console/$(lastword $(subst :, ,$(c))).json)
endef

$(eval $(generic-package))
