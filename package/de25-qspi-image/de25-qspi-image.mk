################################################################################
#
# de25-qspi-image
#
################################################################################

# Altera's prebuilt DE25-Nano baseline for Quartus 26.3 (docs/de25-uboot.md §14).
DE25_QSPI_IMAGE_VERSION = 2026.10
DE25_QSPI_IMAGE_SITE = https://releases.rocketboards.org/$(DE25_QSPI_IMAGE_VERSION)/gsrd/agilex5_terasic_de25_nano_gsrd.baseline-a55
DE25_QSPI_IMAGE_SOURCE = ghrd.hps.jic
DE25_QSPI_IMAGE_EXTRA_DOWNLOADS = \
	$(DE25_QSPI_IMAGE_SITE)/ghrd.hps.rbf \
	https://raw.githubusercontent.com/altera-fpga/agilex5-ed-hps-baseline/8d88fc5aaa426942f63684d2a7cbc8acab82bb73/LICENSE
DE25_QSPI_IMAGE_LICENSE = Altera baseline licence (MIT-style; Altera devices only; export terms), GPL-2.0+ (the SPL)
DE25_QSPI_IMAGE_LICENSE_FILES = LICENSE
# Its SPL is U-Boot (GPL-2.0+), built by Altera; the source commit is in docs/de25-uboot.md §14.
DE25_QSPI_IMAGE_REDISTRIBUTE = YES
DE25_QSPI_IMAGE_INSTALL_TARGET = NO
DE25_QSPI_IMAGE_INSTALL_IMAGES = YES
DE25_QSPI_IMAGE_DEPENDENCIES = host-python3

# The generation this image defines; the converter refuses any other HPS IO hash.
DE25_QSPI_IMAGE_HPS_IO_HASH = DF9589F2122209AF6D453BEE8BA0DD18F3192FA556B0B6E245CD3CB1A8FE4B1F

define DE25_QSPI_IMAGE_EXTRACT_CMDS
	cp $(DE25_QSPI_IMAGE_DL_DIR)/ghrd.hps.jic $(DE25_QSPI_IMAGE_DL_DIR)/ghrd.hps.rbf \
		$(DE25_QSPI_IMAGE_DL_DIR)/LICENSE $(@D)/
endef

define DE25_QSPI_IMAGE_BUILD_CMDS
	$(HOST_DIR)/bin/python3 -I $(DE25_QSPI_IMAGE_PKGDIR)/jic2rpd.py \
		$(@D)/ghrd.hps.jic $(@D)/ghrd.hps.rbf $(DE25_QSPI_IMAGE_HPS_IO_HASH) \
		$(@D)/de25-qspi-hps.rpd
endef

define DE25_QSPI_IMAGE_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0644 $(@D)/de25-qspi-hps.rpd $(BINARIES_DIR)/de25-qspi-hps.rpd
endef

$(eval $(generic-package))
