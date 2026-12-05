################################################################################
#
# de25-main
#
################################################################################

# Prebuilt and statically linked; runs as Main when installed as /media/fat/MiSTer.
DE25_MAIN_VERSION = v0.7.1
DE25_MAIN_SITE = https://github.com/mcfbytes/Tasty_MiSTer/releases/download/$(DE25_MAIN_VERSION)
DE25_MAIN_SOURCE = tasty-aarch64
DE25_MAIN_EXTRA_DOWNLOADS = \
	https://raw.githubusercontent.com/mcfbytes/Tasty_MiSTer/$(DE25_MAIN_VERSION)/LICENSE
DE25_MAIN_LICENSE = GPL-3.0
DE25_MAIN_LICENSE_FILES = LICENSE
DE25_MAIN_REDISTRIBUTE = YES
DE25_MAIN_INSTALL_TARGET = NO
DE25_MAIN_INSTALL_IMAGES = YES

define DE25_MAIN_EXTRACT_CMDS
	cp $(DE25_MAIN_DL_DIR)/tasty-aarch64 $(DE25_MAIN_DL_DIR)/LICENSE $(@D)/
endef

define DE25_MAIN_INSTALL_IMAGES_CMDS
	$(INSTALL) -D -m 0755 $(@D)/tasty-aarch64 $(BINARIES_DIR)/de25-main/MiSTer
endef

$(eval $(generic-package))
