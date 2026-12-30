################################################################################
#
# mister-video-presets
#
################################################################################

# The three repositories Distribution_MiSTer takes these folders from. None of them names a licence.
MISTER_VIDEO_PRESETS_VERSION = 00416db7c6d0ae304e59e63ab06ccf95e23124cf
MISTER_VIDEO_PRESETS_SITE = $(call github,MiSTer-devel,Filters_MiSTer,$(MISTER_VIDEO_PRESETS_VERSION))
MISTER_VIDEO_PRESETS_MASKS = ShadowMasks_MiSTer-9f0948c50bbf5bdd9254417d13977b2ba2ef9d36
MISTER_VIDEO_PRESETS_INI = Presets_MiSTer-0b6571ec123b3b700d18d5e17fe4e9185c60c078
MISTER_VIDEO_PRESETS_EXTRA_DOWNLOADS = \
	$(foreach a,$(MISTER_VIDEO_PRESETS_MASKS) $(MISTER_VIDEO_PRESETS_INI),\
		https://github.com/MiSTer-devel/$(subst -,/archive/,$(a))/$(a).tar.gz)
MISTER_VIDEO_PRESETS_INSTALL_TARGET = NO
MISTER_VIDEO_PRESETS_INSTALL_IMAGES = YES

define MISTER_VIDEO_PRESETS_EXTRACT_EXTRA
	$(foreach a,$(MISTER_VIDEO_PRESETS_MASKS) $(MISTER_VIDEO_PRESETS_INI),
		$(call suitable-extractor,$(a).tar.gz) $(MISTER_VIDEO_PRESETS_DL_DIR)/$(a).tar.gz | \
			$(TAR) --strip-components=1 -C $(@D) $(TAR_OPTIONS) -)
endef
MISTER_VIDEO_PRESETS_POST_EXTRACT_HOOKS += MISTER_VIDEO_PRESETS_EXTRACT_EXTRA

define MISTER_VIDEO_PRESETS_INSTALL_IMAGES_CMDS
	rm -rf $(BINARIES_DIR)/mister-video-presets
	mkdir -p $(BINARIES_DIR)/mister-video-presets
	cp -R $(addprefix $(@D)/,Filters Filters_Audio Gamma Shadow_Masks Presets) \
		$(BINARIES_DIR)/mister-video-presets/
	find $(BINARIES_DIR)/mister-video-presets -type f -exec chmod 0644 {} +
endef

$(eval $(generic-package))
