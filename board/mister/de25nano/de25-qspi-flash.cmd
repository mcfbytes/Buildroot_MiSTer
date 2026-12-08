# The one-time QSPI update, run by preboot as de25-qspi/flash.scr (docs/de25-uboot.md §14).
# No apostrophes anywhere: the U-Boot shell rejects the whole script on one.

if test -e mmc 0:1 de25-qspi/write-on-boot.rpd; then
    echo "*** DE25 QSPI update: checking the request. The HPS LED blinks while it works. ***"
    sdmflash ctrlc off
    sdmflash led on
    setenv qf_ok yes
    setenv qf_erased no
    setenv qf_sdm ok
    setenv qf_step "loading the request"
    setenv qf_new_crc
    load mmc 0:1 0x98000000 de25-qspi/write-on-boot.txt || setenv qf_ok no
    if test "${qf_ok}" = yes; then
        env import -t 0x98000000 ${filesize} qf_new_crc || setenv qf_ok no
    fi
    if test "${qf_ok}" = yes; then
        load mmc 0:1 0x92000000 de25-qspi/write-on-boot.rpd || setenv qf_ok no
        setenv qf_size ${filesize}
    fi
    if test "${qf_ok}" = yes; then
        setenv qf_step "checking the request"
        setexpr qf_chk ${qf_size} % 4
        test "${qf_chk}" = 0 || setenv qf_ok no
        setexpr qf_chk ${qf_size} - 1
        setexpr qf_chk ${qf_chk} / 1000000
        test "${qf_chk}" = 0 || setenv qf_ok no
    fi
    if test "${qf_ok}" = yes; then
        hash crc32 0x92000000 ${qf_size} qf_chk || setenv qf_ok no
        test "${qf_chk}" = "${qf_new_crc}" || setenv qf_ok no
    fi

    # Used up before the flash is touched, so nothing here ever runs twice by itself.
    if fatrm mmc 0:1 de25-qspi/write-on-boot.rpd; then
        fatrm mmc 0:1 de25-qspi/write-on-boot.txt
    else
        test "${qf_ok}" = yes && setenv qf_step "removing the request"
        setenv qf_ok no
    fi

    setenv qf_hps no
    if test "${qf_ok}" = yes; then
        setenv qf_step "reading the flash"
        echo "${qf_step} twice (a few minutes)"
        if sdmflash read 0 0x90000000 0x1000000; then
            sdmflash read 0 0x94000000 0x1000000 || setenv qf_sdm failed
            test "${qf_sdm}" = ok || setenv qf_ok no
        else
            # A flash that gives the HPS the QSPI refuses sdmflash: read it through the HPS instead.
            echo "the SDM does not own this flash; reading it through the HPS"
            setenv qf_hps yes
            qspiread 0 0x90000000 0x1000000 || setenv qf_ok no
            if test "${qf_ok}" = yes; then
                qspiread 0 0x94000000 0x1000000 || setenv qf_ok no
            fi
        fi
    fi
    if test "${qf_ok}" = yes; then
        setenv qf_step "comparing the two reads"
        cmp.b 0x90000000 0x94000000 0x1000000 || setenv qf_ok no
    fi
    setenv qf_same no
    if test "${qf_ok}" = yes; then
        cmp.b 0x90000000 0x92000000 ${qf_size} && setenv qf_same yes
    fi
    if test "${qf_ok}" = yes && test "${qf_same}" = yes; then
        echo "*** DE25 QSPI update: the flash already holds this image; nothing written ***"
    fi
    # Only the SDM can write, and it refuses this flash: say so and boot on (qf_ok skip ends here).
    if test "${qf_ok}" = yes && test "${qf_same}" = no && test "${qf_hps}" = yes; then
        echo "*** DE25 QSPI update: this flash belongs to the HPS, so it cannot be updated from here; nothing written. JTAG: docs/user/de25-recovery.md ***"
        setenv qf_ok skip
    fi

    if test "${qf_ok}" = yes && test "${qf_same}" = no; then
        hash crc32 0x90000000 0x1000000 qf_crc || setenv qf_ok no
    fi
    if test "${qf_ok}" = yes && test "${qf_same}" = no; then
        setenv qf_step "saving the old flash as de25-qspi/saved-${qf_crc}.rpd"
        echo "${qf_step}"
        setenv filesize
        size mmc 0:1 de25-qspi/saved-${qf_crc}.rpd
        if test "${filesize}" != 1000000; then
            fatwrite mmc 0:1 0x90000000 de25-qspi/saved-${qf_crc}.rpd 0x1000000 || setenv qf_ok no
        fi
    fi
    if test "${qf_ok}" = yes && test "${qf_same}" = no; then
        setenv qf_step "checking the saved copy"
        setenv filesize
        load mmc 0:1 0x94000000 de25-qspi/saved-${qf_crc}.rpd || setenv qf_ok no
        test "${filesize}" = 1000000 || setenv qf_ok no
        hash crc32 0x94000000 0x1000000 qf_chk || setenv qf_ok no
        test "${qf_chk}" = "${qf_crc}" || setenv qf_ok no
    fi

    # Before any erase, one long write that changes no bit: on NOR, programming 0xFF is a no-op.
    if test "${qf_ok}" = yes && test "${qf_same}" = no; then
        mw.l 0x98001000 0xffffffff 0x400
        setenv qf_step "test-writing the last block with 0xFF"
        echo "${qf_step}"
        sdmflash write 0xfff000 0x98001000 0x1000 || setenv qf_sdm failed
        test "${qf_sdm}" = ok || setenv qf_ok no
    fi

    # Erase, write, compare; once more on a failure, since the old contents are gone by then.
    for qf_try in 1 2; do
        if test "${qf_ok}" = yes && test "${qf_same}" = no; then
            echo "*** DE25 QSPI update: writing (attempt ${qf_try}). Do not unplug the power. ***"
            setenv qf_done yes
            setenv qf_step "erasing the flash"
            setenv qf_erased yes
            sdmflash erase 0 0x1000000 || setenv qf_done no
            if test "${qf_done}" = yes; then
                setenv qf_step "writing the flash"
                sdmflash write 0 0x92000000 ${qf_size} || setenv qf_done no
            fi
            if test "${qf_done}" = yes; then
                setenv qf_step "comparing the flash"
                sdmflash read 0 0x94000000 ${qf_size} || setenv qf_done no
            fi
            if test "${qf_done}" = yes; then
                cmp.b 0x92000000 0x94000000 ${qf_size} || setenv qf_done no
            fi
            if test "${qf_done}" = yes; then
                setenv qf_same written
            fi
        fi
    done
    if test "${qf_same}" = no && test "${qf_erased}" = yes; then
        setenv qf_ok no
    fi

    if test "${qf_same}" = written; then
        echo "*** DE25 QSPI update: written and verified. Asking the board to restart from the new flash. ***"
        # Returns only if the SDM did not reload the chip (ADR 0035 gate B8): then ask for a power cycle.
        sdmflash led on
        sdmflash reconfig 0
        echo "*** The board did not restart by itself. ***"
        sdmflash halt ok "*** QSPI updated (LED steady). Unplug the power, wait five seconds, plug it in again. ***"
    fi
    if test "${qf_ok}" = no; then
        setenv qf_failed_while "${qf_step}"
        env export -t 0x98000000 qf_failed_while
        setexpr qf_chk ${filesize} - 1
        fatwrite mmc 0:1 0x98000000 de25-qspi/write-on-boot-failed.txt ${qf_chk}
        echo "*** DE25 QSPI update FAILED while ${qf_step}. ***"
        if test "${qf_erased}" = yes; then
            echo "*** The flash is incomplete: the board will not start from it again. ***"
            echo "*** Restore it over JTAG: docs/user/de25-recovery.md. The old contents are ***"
            echo "*** on this card as de25-qspi/saved-${qf_crc}.rpd. ***"
            sdmflash halt fail "*** QSPI update FAILED after the erase (LED fast blink): restore over JTAG. ***"
        elif test "${qf_sdm}" = failed; then
            sdmflash halt cycle "*** QSPI update stopped (LED slow blink). Nothing was erased. Unplug the power, wait five seconds, plug it in again. ***"
        else
            echo "*** Nothing was erased; booting on. ***"
        fi
    fi
    sdmflash led off
    sdmflash ctrlc on
fi
