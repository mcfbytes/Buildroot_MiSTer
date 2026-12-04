################################################################################
#
# qcc2072-bt-firmware
#
################################################################################

# linux-firmware's own files, one release ahead of Buildroot's linux-firmware; docs/firmware-parity.md.
QCC2072_BT_FIRMWARE_VERSION = 20261124
QCC2072_BT_FIRMWARE_SITE = https://gitlab.com/kernel-firmware/linux-firmware/-/raw/$(QCC2072_BT_FIRMWARE_VERSION)/qca/QCC2072
QCC2072_BT_FIRMWARE_SOURCE = rampatch_usb_00200101.bin
QCC2072_BT_FIRMWARE_FILES = \
	rampatch_usb_00200101.bin \
	nvm_usb_00200101.bin \
	nvm_usb_00200101_0021.bin \
	nvm_usb_00200101_0022.bin \
	peripatch_usb_00220100.bin \
	perinvm_usb_00220100.bin
QCC2072_BT_FIRMWARE_EXTRA_DOWNLOADS = \
	$(filter-out $(QCC2072_BT_FIRMWARE_SOURCE),$(QCC2072_BT_FIRMWARE_FILES)) \
	https://gitlab.com/kernel-firmware/linux-firmware/-/raw/$(QCC2072_BT_FIRMWARE_VERSION)/LICENSES/LICENSE.qcom \
	https://gitlab.com/kernel-firmware/linux-firmware/-/raw/$(QCC2072_BT_FIRMWARE_VERSION)/LICENSES/NOTICE.qca
QCC2072_BT_FIRMWARE_LICENSE = Proprietary (redistributable)
QCC2072_BT_FIRMWARE_LICENSE_FILES = LICENSE.qcom NOTICE.qca
QCC2072_BT_FIRMWARE_REDISTRIBUTE = YES

# WHENCE's links for this entry, as link:target pairs: one NVM per board ID.
QCC2072_BT_FIRMWARE_LINKS = \
	perinvm_usb_00220100_0002.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0006.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0008.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_000f.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0011.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0013.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_001e.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_001f.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0021.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0022.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0201.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0601.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0604.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0605.bin:perinvm_usb_00220100.bin \
	perinvm_usb_00220100_0606.bin:perinvm_usb_00220100.bin \
	nvm_usb_00200101_0002.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_0006.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_0008.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_000f.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_0011.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_0013.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_001a.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_001c.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_001e.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_001f.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_0201.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_0601.bin:nvm_usb_00200101.bin \
	nvm_usb_00200101_0604.bin:nvm_usb_00200101_0021.bin \
	nvm_usb_00200101_0605.bin:nvm_usb_00200101_0021.bin \
	nvm_usb_00200101_0606.bin:nvm_usb_00200101_0022.bin

define QCC2072_BT_FIRMWARE_EXTRACT_CMDS
	$(foreach f,$(QCC2072_BT_FIRMWARE_FILES) LICENSE.qcom NOTICE.qca, \
		$(INSTALL) -m 0644 -D $(QCC2072_BT_FIRMWARE_DL_DIR)/$(f) $(@D)/$(f)$(sep))
endef

define QCC2072_BT_FIRMWARE_INSTALL_TARGET_CMDS
	$(foreach f,$(QCC2072_BT_FIRMWARE_FILES), \
		$(INSTALL) -m 0644 -D $(@D)/$(f) $(TARGET_DIR)/lib/firmware/qca/QCC2072/$(f)$(sep))
	$(foreach l,$(QCC2072_BT_FIRMWARE_LINKS), \
		ln -sf $(lastword $(subst :, ,$(l))) \
			$(TARGET_DIR)/lib/firmware/qca/QCC2072/$(firstword $(subst :, ,$(l)))$(sep))
endef

$(eval $(generic-package))
