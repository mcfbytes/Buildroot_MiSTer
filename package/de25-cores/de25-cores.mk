################################################################################
#
# de25-cores
#
################################################################################

# One line per core: repo, release tag, release file name, card folder, card name, and optionally the zip
# asset holding the two files when a release ships one (docs/de25-sdcard.md). Main lists <folder>/<name>_<date>.rbf as <name> and reads the .json beside it.
DE25_CORES_LIST = \
	mcfbytes/MemTest_MiSTer:de25-memtest-20261215:memtest_DE25:_Utility:MemTest_20261215 \
	mcfbytes/Minimig-AGA_MiSTer:de25-minimig-20261221:Minimig_DE25:_Computer:Minimig_20261221 \
	mcfbytes/N64_MiSTer:de25-n64-20261220:N64_DE25:_Console:N64_20261220 \
	mcfbytes/NES_MiSTer:de25-nes-20261216:NES_DE25:_Console:NES_20261216 \
	mcfbytes/PSX_MiSTer:de25-psx-20261215:PSX_DE25:_Console:PSX_20261215 \
	mcfbytes/SNES_MiSTer:de25-snes-20261218:SNES_DE25:_Console:SNES_20261218 \
	MikhailZhukov/ZX-Spectrum_MISTer:de25-v0.1.0:ZX-Spectrum_DE25:_Computer:ZX-Spectrum_20261215:ZX-Spectrum_DE25-20261215.zip

DE25_CORES_VERSION = 20261221
DE25_CORES_SOURCE =
DE25_CORES_LICENSE = GPL-2.0 (PSX), GPL-2.0+ (MemTest), GPL-3.0 (Minimig), GPL-3.0 (N64), GPL-3.0 (NES), GPL-3.0 (SNES), GPL-3.0+ (ZX-Spectrum), GPL-3.0+ (the DE25 framework)
DE25_CORES_REDISTRIBUTE = YES
DE25_CORES_INSTALL_TARGET = NO
DE25_CORES_INSTALL_IMAGES = YES
DE25_CORES_DEPENDENCIES = host-python3

de25-core-field = $(word $(2),$(subst :, ,$(1)))
de25-core-url = https://github.com/$(call de25-core-field,$(1),1)/releases/download/$(call de25-core-field,$(1),2)/$(call de25-core-field,$(1),3)

de25-core-zip = $(call de25-core-field,$(1),6)
de25-core-rel = https://github.com/$(call de25-core-field,$(1),1)/releases/download/$(call de25-core-field,$(1),2)
DE25_CORES_EXTRA_DOWNLOADS = $(foreach c,$(DE25_CORES_LIST),$(if $(call de25-core-zip,$(c)),\
	$(call de25-core-rel,$(c))/$(call de25-core-zip,$(c)),\
	$(call de25-core-url,$(c)).core.rbf $(call de25-core-url,$(c)).core.json))

define DE25_CORES_EXTRACT_CMDS
	$(foreach c,$(DE25_CORES_LIST),
		$(if $(call de25-core-zip,$(c)),
		$(HOST_DIR)/bin/python3 -I -m zipfile -e $(DE25_CORES_DL_DIR)/$(call de25-core-zip,$(c)) $(@D)/zip-$(call de25-core-field,$(c),3)
		cp $(@D)/zip-$(call de25-core-field,$(c),3)/$(call de25-core-field,$(c),3).core.rbf \
			$(@D)/zip-$(call de25-core-field,$(c),3)/$(call de25-core-field,$(c),3).core.json $(@D)/,
		cp $(DE25_CORES_DL_DIR)/$(call de25-core-field,$(c),3).core.rbf \
			$(DE25_CORES_DL_DIR)/$(call de25-core-field,$(c),3).core.json $(@D)/))
endef

# The same fail-closed check as the Menu core's.
define DE25_CORES_BUILD_CMDS
	$(foreach c,$(DE25_CORES_LIST),
		$(HOST_DIR)/bin/python3 -I $(DE25_MENU_CORE_PKGDIR)/check-core.py \
			$(@D)/$(call de25-core-field,$(c),3).core.rbf \
			$(@D)/$(call de25-core-field,$(c),3).core.json $(DE25_QSPI_IMAGE_HPS_IO_HASH))
endef

define DE25_CORES_INSTALL_IMAGES_CMDS
	rm -rf $(BINARIES_DIR)/de25-cores
	$(foreach c,$(DE25_CORES_LIST),
		$(INSTALL) -D -m 0644 $(@D)/$(call de25-core-field,$(c),3).core.rbf \
			$(BINARIES_DIR)/de25-cores/$(call de25-core-field,$(c),4)/$(call de25-core-field,$(c),5).rbf
		$(INSTALL) -D -m 0644 $(@D)/$(call de25-core-field,$(c),3).core.json \
			$(BINARIES_DIR)/de25-cores/$(call de25-core-field,$(c),4)/$(call de25-core-field,$(c),5).json)
endef

$(eval $(generic-package))
