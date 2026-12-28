# DE25-Nano: the first boot

> **Draft, for test cards. Status as of 2026-12-28.** The normal path on this page has run
> on the developer's board since 2026-12-04, and test cards run on a second board. The failure cases have
> not been provoked on a board. There is no user release
> yet. Do this only if you could restore the board from a PC ([`de25-recovery.md`](de25-recovery.md)).
> Items marked **TBD** are not measured yet.
>
> **The first boot of a card writes the board's flash**
> (Altera's 26.3 image, [ADR 0035](../decisions/0035-de25-own-qspi-image-first-boot-flash.md)).
> To keep a card from doing that, delete `de25-qspi/write-on-boot.rpd` from its first partition
> (`DE25BOOT`) before the first boot. Windows 11 shows that partition as a second small drive; on
> Linux, mount the card's first partition.

## The short version

1. The DE25-Nano starts from a small flash chip on the board, not from the SD card. As shipped
   by Terasic, that chip holds a start-up image that cannot load MiSTer cores.
2. **The first time you boot a MiSTer card, the card replaces that start-up image.** It does
   this once. It takes about three minutes. The write also replaces the firmware of the
   board's secure device manager.
3. **Do not unplug the board during that step.** If power is lost at the wrong moment, the board
   will not start until you restore the flash from a PC over USB
   ([`de25-recovery.md`](de25-recovery.md)). Nothing on the board is damaged for good. The restore has
   worked on two boards, but nobody has yet needed it after a write that was really cut short.
4. After it, the board behaves like a DE10-Nano: the card is everything, and a new card or a
   normal update leaves the flash alone. Today's cards cannot write it a second time.

## What changes, and how to undo it

| | Before (factory) | After |
|---|---|---|
| The flash holds | Terasic's start-up image and demo design | Altera's 26.3 DE25-Nano image |
| Terasic's own demo SD cards | boot | **may no longer boot** [U] (to be tried) |
| MiSTer cards | boot to a serial login only; no picture, no cores | boot to the menu |
| Going back | — | restore Terasic's image from a PC: [`de25-recovery.md`](de25-recovery.md). The write itself takes under a minute |

Before writing, the card reads the board's whole old flash twice, compares the two reads, and
saves it onto itself as `de25-qspi/saved-<number>.rpd`. If the flash already holds the new
image, it writes nothing and carries straight on to the install (step 8).

## What you need

- A DE25-Nano and its power supply.
- A microSD card of 2 GB or more, plus room for your games. Writing erases it, so do not take your only
  DE10-Nano card. That card is laid out for the other board ([why](../de25-faq.md#4-why-can-i-not-use-my-de10-nanos-card-or-cores)).
- A computer to write the card.
- An HDMI display.
- **Have these to hand, in case:** a USB-C cable and a PC running Windows or Linux
  ([`de25-recovery.md`](de25-recovery.md)). You do not need them for a normal install.

You do **not** need Quartus, a licence, a JTAG adapter or a serial cable.

## Steps

1. **Write the card.** Download `sdcard-de25.img.xz` from the newest `de25-test-` pre-release on the
   [Releases page](https://github.com/mcfbytes/Buildroot_MiSTer/releases), check its SHA-256, and
   write it with balenaEtcher, Raspberry Pi Imager or `dd`. Writing erases the whole card.
2. **Optional: Wi-Fi and settings.** The card shows a volume called `MISTERSETUP`, which holds
   the installer's files (`mister-payload/`; leave them alone) and `README.txt`. Files you put
   there before the first boot are kept: `wpa_supplicant.conf`, `samba.sh`, `Scripts/`,
   `config/`. Windows may also show a second small volume, `DE25BOOT`, with the boot files: leave
   it alone too.
3. **Leave the board's switches alone.** SW5 (MSEL) stays as shipped. No switch needs moving,
   now or later.
4. **Use a power source you trust for the next few minutes.** Not a USB port that sleeps, not a
   power strip someone may switch off.
5. **Insert the card and power on.**
6. **Wait.** The screen stays dark during the flash step: it runs before Linux starts, and
   nothing drives HDMI yet. What you can see:

   | Stage | The board's HPS LED | HDMI | Lasts |
   |---|---|---|---|
   | **Checking, saving the old flash, writing: do not unplug** | blinking | dark | about three minutes |
   | Flash written and checked | **steady on**, nothing else happening | dark | until you unplug (step 7) |
   | Stopped before erasing anything | slow blink, about once a second, forever | dark | until you unplug; then power on normally |
   | Failed after the flash was erased | fast blink, about five times a second, forever | dark | see the table below |
   | Installing Linux onto the card | not a signal | the "DO NOT POWER OFF" picture, as on a DE10-Nano | 3 to 4 minutes (card of 2026-12-26, 71 cores) |
   | Every later start | not a signal | a MiSTer Kun "Starting up..." picture until Main shows the menu | — |

   On a board that already has the new image, the first two rows do not happen. The LED comes on
   and stays on without blinking while the card checks the flash, then goes off, and the install
   starts by itself. Do not unplug then, unless the LED stays on for several minutes.

   While the card works the LED blinks with the flash commands, so not at an even rate. The two fault blinks are even.
   Once Linux runs, the LED blinks for its own reasons; that is not the update.

7. **When the LED has blinked and then stays steadily on, unplug the board, wait five seconds and plug it back in.**
   The flash is written and checked by then, and the board reads its new start-up image at
   power-on. A reset button is not enough. The board cannot do this restart by itself today, so
   expect this unplug once.
8. The card then finishes installing itself and restarts. Do not unplug it during that. Copy your
   files to `MiSTer_Data` after that, not before.

## If something goes wrong

| What you see | What it means | What to do |
|---|---|---|
| Power was lost during "installing Linux" | usually nothing is harmed | power on again; the install carries on. If it stops with a message to write the card again, power went while the installer's files existed only in memory: write the card again |
| Power was lost during the flash step, and the board now starts normally | power went before the erase (the old flash is intact), or after the write had finished | if the menu appears later, nothing to do. If the screen stays dark, the update did not happen, and this card does not try again by itself: write the card again |
| Power was lost during "writing the flash", and the board no longer starts, with any card | the flash is half written | [`de25-recovery.md`](de25-recovery.md). The board is not damaged |
| The LED blinks fast and never stops | the write failed after the flash was erased | [`de25-recovery.md`](de25-recovery.md); the old flash is on the card as `de25-qspi/saved-<number>.rpd` |
| The blinking goes on much longer than three minutes | not seen so far | do not unplug while it blinks unless you are ready to restore the flash from a PC. A serial console shows which step it is on |
| Dark screen after the unplug in step 7 | the Menu core was not loaded; see "No start-up picture" below | give the install a few minutes, then look at that row |
| The LED blinks slowly and never stops | the update stopped before erasing anything | unplug, wait five seconds, plug in. Nothing on the board changed; report `de25-qspi/write-on-boot-failed.txt` if it is on the card |
| The board boots on without the steady LED | the update stopped before erasing anything (a file problem) | nothing on the board changed. Report `de25-qspi/write-on-boot-failed.txt` if it is on the card |
| No start-up picture; the screen stays dark | the boot-time menu core load was refused or failed | the board still starts Linux, without a picture. If a load stopped the board before Linux started, the card leaves `de25-boot/core-trying` on its first partition, and later starts skip the load until that file is deleted. Deleting `menu.rbf` from `MiSTer_Data` turns the boot-time load off |

## Afterwards

- New cards and updates behave as on a DE10-Nano. They do not write the flash.
- The board keeps its network (MAC) address with every new card, from the test card of 2026-12-26 on: it is
  made from the FPGA's own ID. To choose another one, add a line `ethaddr=02:…` (six pairs of hex digits) to
  `linux/u-boot.txt` on `MiSTer_Data` after the install, and end the line with Enter. A new card needs it again.
- **Network login is open, as on a stock MiSTer:** SSH accepts `root` with MiSTer's well-known default password. The
  hardened settings of this project's new DE10-Nano cards come to this board before its first user release. Until then,
  use it on a network you trust.
- The card brings the cores, not games, system ROMs or BIOS files. Most cores were only seen to start; the
  [list](https://github.com/mcfbytes/MiSTer-de25-ports) says what was tried.
- A much later release may need a newer start-up image. That would be announced. Today's cards
  cannot write a board that already has the new image, so it would need a PC, or a method that does not exist yet.
- To return the board to factory state, for resale or for Terasic's demos:
  [`de25-recovery.md`](de25-recovery.md).
- To understand what the board does at each step of a start, and what can be changed:
  [`../de25-boot-guide.md`](../de25-boot-guide.md). What is on the card and how it is laid out:
  [`../de25-sdcard.md`](../de25-sdcard.md). Common questions: [`../de25-faq.md`](../de25-faq.md).

## The text on the card (`MISTERSETUP/README.txt`)

The card carries a short text for the person who mounts it before booting. It is written by
`board/mister/de25nano/post-image.sh`. It covers the HPS LED patterns, that the old flash is
saved first, how to skip the update, the grow-and-install step that follows (including the one
moment when a power cut means writing the card again), and which files are kept. Its recovery
pointer names `docs/user/de25-recovery.md` in the source, not a download URL.

## For the people preparing that release

This page is done when every TBD above is replaced by something measured, and a person who has
never seen the board has followed it, with no serial cable, on a board restored to factory
state ([`../de25-nano-tasks.md`](../de25-nano-tasks.md), critical path, items 14 and 15).
