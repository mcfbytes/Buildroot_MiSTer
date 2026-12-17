# DE25-Nano: the first boot

> **Draft. Status as of 2026-12-09.** The flash update, the boot picture and the menu have run on
> one board (the developer's, since 2026-12-04). The board did not restart by itself after the
> flash update; it needed one unplug (step 7). Light patterns are what the card is built to show;
> times are **TBD** until measured.
>
> **The first boot of a card writes the board's flash**
> (Altera's 26.3 image, [ADR 0035](../decisions/0035-de25-own-qspi-image-first-boot-flash.md)).
> To keep a card from doing that, delete `de25-qspi/write-on-boot.rpd` from its first (hidden
> FAT) partition before the first boot. Windows does not show that partition; on Linux, mount
> the card's first partition.

## The short version

1. The DE25-Nano starts from a small flash chip on the board, not from the SD card. As shipped
   by Terasic, that chip holds a start-up image that cannot load MiSTer cores.
2. **The first time you boot a MiSTer card, the card replaces that start-up image.** It does
   this once. It takes about **TBD (gate B4)**. The write also replaces the firmware of the
   board's secure device manager.
3. **Do not unplug the board during that step.** If power is lost at the wrong moment, the board
   will not start until you restore the flash from a PC over USB
   ([`de25-recovery.md`](de25-recovery.md)). That recovery always works; nothing on the board is
   damaged for good.
4. After it, the board behaves like a DE10-Nano: the card is everything, and a new card or a
   normal update leaves the flash alone. A rare update that must rewrite the start-up image (a
   new "base generation") will say so before it starts.

## What changes, and how to undo it

| | Before (factory) | After |
|---|---|---|
| The flash holds | Terasic's start-up image and demo design | Altera's 26.3 DE25-Nano image |
| Terasic's own demo SD cards | boot | **may no longer boot** [U] (to be tried) |
| MiSTer cards | boot to a serial login only; no picture, no cores | boot to the menu |
| Going back | — | restore Terasic's image from a PC: [`de25-recovery.md`](de25-recovery.md), about TBD minutes |

Before writing, the card reads the board's whole old flash twice, compares the two reads, and
saves it onto itself as `de25-qspi/saved-<number>.rpd`. If the flash already holds the new
image, it writes nothing.

## What you need

- A DE25-Nano and its power supply.
- A microSD card. Size: TBD.
- A computer to write the card.
- An HDMI display.
- **Have these to hand, in case:** a USB-C cable and a PC running Windows or Linux
  ([`de25-recovery.md`](de25-recovery.md)). You do not need them for a normal install.

You do **not** need Quartus, a licence, a JTAG adapter or a serial cable.

## Steps

1. **Write the card.** Download the card image from the release page, check its SHA-256, and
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
   | **Checking, saving the old flash, writing: do not unplug** | blinking | dark | a few minutes, TBD (gate B4) |
   | Flash written and checked; the board restarts by itself (not seen so far: see step 7) | off for a moment | dark, then the next row | seconds |
   | Flash written and checked, but the board could not restart itself (what happens today) | **steady on**, nothing else happening | dark | until you unplug |
   | Stopped before erasing anything | slow blink, forever | dark | until you unplug; then power on normally |
   | Failed after the flash was erased | fast blink, forever | dark | — |
   | Installing Linux onto the card | TBD | the "DO NOT POWER OFF" picture, as on a DE10-Nano | TBD |
   | Every later start | TBD | a MiSTer Kun "Starting up..." picture until Main shows the menu | — |

   Once Linux runs, the LED blinks for its own reasons; that is not the update.

7. **When the LED stays steadily on, unplug the board, wait five seconds and plug it back in.**
   The flash is written and checked by then, and the board reads its new start-up image at
   power-on. A reset button is not enough. The card does ask the board to restart itself, but
   on the one board tried so far it refuses (gate B8), so expect this unplug once.
8. The card then finishes installing itself and restarts. Copy your files to `MiSTer_Data`
   after that, not before.

## If something goes wrong

| What you see | What it means | What to do |
|---|---|---|
| Power was lost during "installing Linux" | usually nothing is harmed | power on again; the install carries on. If it stops with a message to write the card again, power went while the installer's files existed only in memory: write the card again |
| Power was lost during the flash step, and the board now starts normally | power went before the erase (the old flash is intact), or after the write had finished | nothing to do. The card does not retry the update by itself; ask for help if you still want it |
| Power was lost during "writing the flash", and the board no longer starts, with any card | the flash is half written | [`de25-recovery.md`](de25-recovery.md). The board is not damaged |
| The LED blinks fast and never stops | the write failed after the flash was erased | [`de25-recovery.md`](de25-recovery.md); the old flash is on the card as `de25-qspi/saved-<number>.rpd` |
| The blinking never ends (longer than TBD) | TBD | TBD |
| Dark screen after "done" | TBD | TBD |
| The LED blinks slowly and never stops | the update stopped before erasing anything | unplug, wait five seconds, plug in. Nothing on the board changed; report `de25-qspi/write-on-boot-failed.txt` if it is on the card |
| The board boots on without the steady LED | the update stopped before erasing anything (a file problem) | nothing on the board changed. Report `de25-qspi/write-on-boot-failed.txt` if it is on the card |
| No start-up picture; the screen stays dark | the boot-time menu core load was refused or failed | the board still starts Linux, without a picture. If a load stopped the board before Linux started, the card leaves `de25-boot/core-trying` on its first partition, and later starts skip the load until that file is deleted. Deleting `menu.rbf` from `MiSTer_Data` turns the boot-time load off |

## Afterwards

- New cards and updates behave as on a DE10-Nano. They do not write the flash.
- A much later release may need a newer start-up image. That would be announced, and would
  follow the same rules as this page.
- To return the board to factory state, for resale or for Terasic's demos:
  [`de25-recovery.md`](de25-recovery.md).
- To understand what the board does at each step of a start, and what can be changed:
  [`../de25-boot-guide.md`](../de25-boot-guide.md).

## The text on the card (`MISTERSETUP/README.txt`)

The card carries a short text for the person who mounts it before booting. It is written by
`board/mister/de25nano/post-image.sh`. It covers the HPS LED patterns, that the old flash is
saved first, how to skip the update, the grow-and-install step that follows (including the one
moment when a power cut means writing the card again), and which files are kept. Its recovery pointer names `docs/user/de25-recovery.md` in the source, not a download
URL.

## For the people preparing that release

This page is done when every TBD above is replaced by something measured, and a person who has
never seen the board has followed it, with no serial cable, on a board restored to factory
state ([`../de25-nano-tasks.md`](../de25-nano-tasks.md), critical path, items 14 and 15).
