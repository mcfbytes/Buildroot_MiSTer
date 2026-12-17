# Every boot: load the Menu core, release the shell, show a picture (docs/de25-uboot.md §15).
# No apostrophes anywhere: the U-Boot shell rejects the whole script on one. No < or >
# (redirections, so the line is skipped) and no a && b || c (c never runs when a fails).
# Any failure leaves the board dark and boots on; Linux learns the outcome from de25_boot.
# No & either: the line is dropped.
# Deleting /media/fat/menu.rbf turns it off: the payload copy on p2 is used only by the install boot.

setenv de25_boot de25.boot_core=skipped
setenv bc_ok yes
setenv bc_loaded no
setenv bc_rbf 0x90000000
setenv bc_tmp 0x91000000
setenv bc_img 0x92000000
setenv bc_fb 0xa1000000
mmc dev 0
setenv bc_armed no
if load mmc 0:1 0x91100200 de25-boot/install-flag.bin && mmc read 0x91100000 0x400 1; then
    cmp.b 0x91100000 0x91100200 0x200 && setenv bc_armed yes
fi

# An attempt that never reached Linux leaves core-trying behind and stops further ones.
if test -e mmc 0:1 de25-boot/core-ok; then
    setenv bc_first no
else
    setenv bc_first yes
    if test -e mmc 0:1 de25-boot/core-trying; then
        echo "*** DE25: the last core load never reached Linux; not loading. Delete de25-boot/core-trying on p1 to retry ***"
        setenv bc_ok no
    fi
fi

if test "${bc_ok}" = yes; then
    # At most 16 MiB plus one byte, so an oversized file is caught below, not run over.
    setenv bc_size 0
    if test "${bc_armed}" = yes; then
        load mmc 0:2 ${bc_rbf} mister-payload/menu.rbf 1000001 && setenv bc_size ${filesize}
    else
        load mmc 0:2 ${bc_rbf} menu.rbf 1000001 && setenv bc_size ${filesize}
    fi
    itest ${bc_size} -ge 10000 || setenv bc_ok no
    itest ${bc_size} -le 1000000 || setenv bc_ok no
    test "${bc_ok}" = yes || echo "*** DE25: no usable menu.rbf (${bc_size} bytes); booting without a picture ***"
fi

# The core must carry the HPS IO hash of the phase-1 in the flash, or the SDM refuses it.
if test "${bc_ok}" = yes; then
    setexpr.l bc_ptr *0x90000408
    setexpr bc_lim ${bc_size} - 0x394
    itest ${bc_ptr} -lt ${bc_lim} || setenv bc_ok no
    test "${bc_ok}" = yes || echo "*** DE25: menu.rbf is not a core image; not loading ***"
fi
if test "${bc_ok}" = yes; then
    # Standard flash: the hash block is at 0x200000. RSU flash: in the running slot, at +0x6A000.
    sdmflash rsu bc_slot || setenv bc_slot 0
    setenv bc_hio 0x200000
    itest ${bc_slot} -ne 0 && setexpr bc_hio ${bc_slot} + 0x6a000
    # An image that gives the HPS the flash refuses sdmflash; the HPS controller reads it then.
    sdmflash read ${bc_hio} ${bc_tmp} 0x1000 || qspiread ${bc_hio} ${bc_tmp} 0x1000 || setenv bc_ok no
fi
if test "${bc_ok}" = yes; then
    setexpr bc_hash ${bc_rbf} + ${bc_ptr}
    setexpr bc_hash ${bc_hash} + 0x374
    if cmp.b ${bc_hash} 0x91000348 0x20; then
        echo "DE25: menu.rbf matches the flash image"
    else
        echo "*** DE25: menu.rbf does not match the flash image; not loading ***"
        setenv bc_ok no
    fi
fi

# The picture: the install warning while the installer flag is armed, else the boot screen.
if test "${bc_ok}" = yes; then
    setenv bc_pic boot.raw.gz
    test "${bc_armed}" = yes && setenv bc_pic install.raw.gz
    setenv bc_draw no
    if load mmc 0:1 ${bc_img} de25-boot/${bc_pic} && unzip ${bc_img} ${bc_fb} 0x7e9000; then
        dcache flush
        setenv bc_draw yes
    fi
fi

if test "${bc_ok}" = yes && test "${bc_first}" = yes; then
    mw.l ${bc_tmp} 0x0a31 1
    fatwrite mmc 0:1 ${bc_tmp} de25-boot/core-trying 2 || setenv bc_ok no
fi
if test "${bc_ok}" = yes; then
    if fpga load 0 ${bc_rbf} ${bc_size}; then
        # U-Boot asks BL31 for a partial configuration, after which BL31 leaves the bridges alone.
        setenv bc_loaded yes
        bridge enable
        sleep 1
    else
        # Refused, not hung: no reason to stop future attempts. The bridges count as off.
        echo "*** DE25: the SDM refused menu.rbf; booting without a picture ***"
        test "${bc_first}" = yes && fatrm mmc 0:1 de25-boot/core-trying
        setenv bc_ok no
    fi
fi

# The shell, in the order its documentation asks for: identity, clock, release.
if test "${bc_ok}" = yes; then
    setexpr.l bc_v *0x20010000
    test "${bc_v}" = 41355348 || setenv bc_ok no
    setexpr.l bc_v *0x20010004
    test "${bc_v}" = 10002 || setenv bc_ok no
    # Bits 0-4 must all be set; route-A shells add bit 7 (pixel clock) and 8 (Si5332).
    setexpr.l bc_v *0x20010008
    setexpr bc_v ${bc_v} % 20
    test "${bc_v}" = 1f || setenv bc_ok no
    test "${bc_ok}" = yes || echo "*** DE25: no MiSTer shell in the fabric; not releasing ***"
fi
if test "${bc_ok}" = yes; then
    # 50 MHz over 100 ms, within 2 percent; measured again if the 32-bit counter wrapped.
    setenv bc_clk no
    for bc_i in 1 2; do
        if test "${bc_clk}" = no; then
            setexpr.l bc_t0 *0x20010018
            sleep 0.1
            setexpr.l bc_t1 *0x20010018
            setexpr bc_d ${bc_t1} - ${bc_t0}
            if itest ${bc_t1} -gt ${bc_t0}; then
                setenv bc_clk yes
                itest ${bc_d} -gt 4ac4a0 || setenv bc_ok no
                itest ${bc_d} -lt 4dd1e0 || setenv bc_ok no
            fi
        fi
    done
    test "${bc_clk}" = yes || setenv bc_ok no
    test "${bc_ok}" = yes || echo "*** DE25: the shell clock is wrong (${bc_d} ticks); not releasing ***"
fi
if test "${bc_ok}" = yes; then
    mw.l 0x20010014 1
    setenv bc_rel no
    for bc_i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
        if test "${bc_rel}" = no; then
            setexpr.l bc_v *0x2001000c
            if itest ${bc_v} -ge 4 && itest ${bc_v} -le 7; then
                setenv bc_rel yes
            else
                sleep 0.01
            fi
        fi
    done
    test "${bc_rel}" = yes || setenv bc_ok no
    test "${bc_ok}" = yes || echo "*** DE25: the shell did not report released ***"
fi
if test "${bc_ok}" = yes; then
    setenv de25_boot de25.boot_core=loaded
    mw.l 0x20010010 1
    setexpr.l bc_v *0x20012000
    if test "${bc_draw}" = yes && test "${bc_v}" = de25fb5a; then
        mw.l 0x20012014 0x780
        mw.l 0x20012018 0x438
        mw.l 0x2001201c 0x1e00
        mw.l 0x20012010 0
        mw.l 0x2001200c ${bc_fb}
        mw.l 0x20012008 1
        # GPO bit 31 (host present) starts the frames; set inside the core reset hold it wedges HDMI.
        sleep 0.5
        mw.l 0x20010100 0x80000000
        echo "DE25: Menu loaded and released; picture on"
    else
        echo "DE25: Menu loaded and released; no picture"
    fi
fi

# Loaded, then stopped by a check: that was no hang, so the next boot may try again.
if test "${bc_loaded}" = yes && test "${bc_ok}" = no && test "${bc_first}" = yes; then
    fatrm mmc 0:1 de25-boot/core-trying
fi
