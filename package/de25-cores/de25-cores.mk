################################################################################
#
# de25-cores
#
################################################################################

# One line per core: repo, release tag, card folder, and the name of its two release files (.rbf, .json), which
# is their name on the card too. Main lists <name>_<date>.rbf as <name> and reads the .json beside it.
DE25_CORES_LIST = \
	mcfbytes/MemTest_MiSTer:de25-memtest-20261225:_Utility:MemTest_20261225 \
	mcfbytes/Minimig-AGA_MiSTer:de25-minimig-20261225:_Computer:Minimig_20261225 \
	mcfbytes/N64_MiSTer:de25-n64-20261225:_Console:N64_20261225 \
	mcfbytes/NES_MiSTer:de25-nes-20261226:_Console:NES_20261226 \
	mcfbytes/PSX_MiSTer:de25-psx-20261225:_Console:PSX_20261225 \
	mcfbytes/SNES_MiSTer:de25-snes-20261225:_Console:SNES_20261225 \
	$(DE25_CORES_PORTS)

# github.com/mcfbytes/MiSTer-de25-ports: one release a core, from its cores.json.
DE25_CORES_PORTS = \
	mcfbytes/MiSTer-de25-ports:de25-acornatom-20261225:_Computer:AcornAtom_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-altair8800-20261225:_Computer:Altair8800_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-amstrad-20261225:_Computer:Amstrad_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-amstrad-pcw-20261225:_Computer:PCW_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-apple-i-20261225:_Computer:Apple-I_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-apple-ii-20261225:_Computer:Apple-II_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-apple-iigs-20261226:_Computer:Apple-IIgs_20261226 \
	mcfbytes/MiSTer-de25-ports:de25-aquarius-20261225:_Computer:Aquarius_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-archie-20261225:_Computer:Archie_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-atarist-20261225:_Computer:AtariST_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-bk0011m-20261225:_Computer:BK0011M_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-c128-20261225:_Computer:C128_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-c16-20261225:_Computer:C16_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-c64-20261225:_Computer:C64_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-coco2-20261225:_Computer:CoCo2_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-coco3-20261225:_Computer:CoCo3_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-colecoadam-20261225:_Computer:ColecoAdam_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-enterprise-20261225:_Computer:Enterprise_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-fm-7-20261225:_Computer:FM-7_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-jupiter-20261225:_Computer:Jupiter_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-laser310-20261225:_Computer:Laser310_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-maclc-20261225:_Computer:MacLC_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-macplus-20261225:_Computer:MacPlus_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-msx-20261225:_Computer:MSX_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-oric-20261225:_Computer:Oric_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-pc88-20261225:_Computer:PC88_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-pcjr-20261225:_Computer:PCjr_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-pcxt-20261225:_Computer:PCXT_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-pcxt-ega-20261225:_Computer:PCXT-EGA_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-pdp1-20261225:_Computer:PDP1_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-pet2001-20261225:_Computer:PET2001_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-ql-20261225:_Computer:QL_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-sharpmz-20261225:_Computer:SharpMZ_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-svi328-20261225:_Computer:SVI328_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-tandy1000-20261225:_Computer:Tandy1000_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-ti-99-4a-20261225:_Computer:Ti994a_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-trs-80-20261225:_Computer:TRS-80_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-tsconf-20261225:_Computer:TSConf_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-vic20-20261225:_Computer:VIC20_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-x68000-20261225:_Computer:X68000_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-zx81-20261225:_Computer:ZX81_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-zxnext-20261225:_Computer:ZXNext_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-3do-20261225:_Console:3DO_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-adventurevision-20261225:_Console:AdventureVision_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-atari7800-20261225:_Console:Atari7800_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-ay-3-8500-20261225:_Console:AY-3-8500_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-cdi-20261225:_Console:CDi_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-channelf-20261225:_Console:ChannelF_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-colecovision-20261225:_Console:ColecoVision_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-creativision-20261225:_Console:CreatiVision_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-gameandwatch-20261225:_Console:GameAndWatch_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-gameboy-20261225:_Console:Gameboy_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-intv-20261225:_Console:Intv_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-megadrive-20261226:_Console:MegaDrive_20261226 \
	mcfbytes/MiSTer-de25-ports:de25-neogeo-20261225:_Console:NeoGeo_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-odyssey2-20261225:_Console:Odyssey2_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-pokemonmini-20261225:_Console:PokemonMini_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-studioii-20261225:_Console:Studio-II_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-supercassettevision-20261225:_Console:SuperCassetteVision_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-supervision-20261225:_Console:SuperVision_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-turbografx16-20261226:_Console:TurboGrafx16_20261226 \
	mcfbytes/MiSTer-de25-ports:de25-vc4000-20261225:_Console:VC4000_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-virtualboy-20261225:_Console:VirtualBoy_20261225 \
	mcfbytes/MiSTer-de25-ports:de25-wonderswan-20261225:_Console:WonderSwan_20261225

# A release whose files come in a zip under other names: repo, tag, card folder, card name, zip, name in the zip.
DE25_CORES_ZIP_LIST = \
	MikhailZhukov/ZX-Spectrum_MISTer:de25-v0.2.0:_Computer:ZX-Spectrum_20261216:ZX-Spectrum_DE25-20261216-routeA.zip:ZX-Spectrum_DE25.core

DE25_CORES_VERSION = 20261228
DE25_CORES_SOURCE =
# Each core keeps its original project's licence; some files of a few cores allow non-commercial use only.
DE25_CORES_LICENSE = GPL-2.0+, GPL-3.0, GPL-3.0+, others (see each release)
DE25_CORES_REDISTRIBUTE = YES
DE25_CORES_INSTALL_TARGET = NO
DE25_CORES_INSTALL_IMAGES = YES
DE25_CORES_DEPENDENCIES = host-python3

de25-core-field = $(word $(2),$(subst :, ,$(1)))
de25-core-url = https://github.com/$(call de25-core-field,$(1),1)/releases/download/$(call de25-core-field,$(1),2)

DE25_CORES_EXTRA_DOWNLOADS = \
	$(foreach c,$(DE25_CORES_LIST),$(addprefix $(call de25-core-url,$(c))/$(call de25-core-field,$(c),4),.rbf .json)) \
	$(foreach c,$(DE25_CORES_ZIP_LIST),$(call de25-core-url,$(c))/$(call de25-core-field,$(c),5))

# Everything ends up as <card folder>/<card name>.{rbf,json}, the card's own layout.
define DE25_CORES_EXTRACT_CMDS
	$(foreach c,$(DE25_CORES_LIST),
		mkdir -p $(@D)/card/$(call de25-core-field,$(c),3)
		cp $(addprefix $(DE25_CORES_DL_DIR)/$(call de25-core-field,$(c),4),.rbf .json) $(@D)/card/$(call de25-core-field,$(c),3)/)
	$(foreach c,$(DE25_CORES_ZIP_LIST),
		$(HOST_DIR)/bin/python3 -I -m zipfile -e $(DE25_CORES_DL_DIR)/$(call de25-core-field,$(c),5) $(@D)/zip-$(call de25-core-field,$(c),4)
		mkdir -p $(@D)/card/$(call de25-core-field,$(c),3)
		$(foreach e,rbf json,
			cp $(@D)/zip-$(call de25-core-field,$(c),4)/$(call de25-core-field,$(c),6).$(e) \
				$(@D)/card/$(call de25-core-field,$(c),3)/$(call de25-core-field,$(c),4).$(e)))
endef

# The same fail-closed check as the Menu core's.
define DE25_CORES_BUILD_CMDS
	$(foreach c,$(DE25_CORES_LIST) $(DE25_CORES_ZIP_LIST),
		$(HOST_DIR)/bin/python3 -I $(DE25_MENU_CORE_PKGDIR)/check-core.py \
			$(addprefix $(@D)/card/$(call de25-core-field,$(c),3)/$(call de25-core-field,$(c),4),.rbf .json) $(DE25_QSPI_IMAGE_HPS_IO_HASH))
endef

define DE25_CORES_INSTALL_IMAGES_CMDS
	rm -rf $(BINARIES_DIR)/de25-cores
	mkdir -p $(BINARIES_DIR)/de25-cores
	cp -R $(@D)/card/. $(BINARIES_DIR)/de25-cores/
	find $(BINARIES_DIR)/de25-cores -type f -exec chmod 0644 {} +
endef

$(eval $(generic-package))
