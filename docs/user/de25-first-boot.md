# DE25-Nano: the first boot

> **Draft, updated 2026-12-01.**
>
> - **Cards built from master since 2026-12-01 write the board's flash on their first boot**
>   (Altera's 26.3 image, [ADR 0035](../decisions/0035-de25-own-qspi-image-first-boot-flash.md)).
>   That step has **not yet run on a board**. To keep a card from writing the flash, delete
>   `de25-qspi/write-on-boot.rpd` from its first (hidden FAT) partition before the first boot.
>   Windows does not show that partition; on Linux, mount the card's first partition.
> - The light patterns below are what the card is built to show; times are **TBD** until
>   measured on a board.

## The short version

1. The DE25-Nano starts from a small flash chip on the board, not from the SD card. As shipped
   by Terasic, that chip holds a start-up image that cannot load MiSTer cores.
2. **The first time you boot a MiSTer card, the card replaces that start-up image.** It does
   this once. It takes about **TBD (gate B4)**.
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
| The flash holds | Terasic's start-up image and demo design | MiSTer's start-up image |
| Terasic's own demo SD cards | boot | **may no longer boot** (TBD: to be tried) |
| MiSTer cards | boot to a serial login only; no picture, no cores | boot to the menu |
| Going back | — | restore Terasic's image from a PC: [`de25-recovery.md`](de25-recovery.md), about TBD minutes |

Before writing, the card saves the board's whole old flash onto itself as
`de25-qspi/saved-<number>.rpd`, and checks the copy. If the flash already holds the new image,
it writes nothing.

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
2. **Optional: Wi-Fi and settings.** The card shows one small volume, `MISTERSETUP`. Files you
   put there before the first boot are kept: `wpa_supplicant.conf`, `samba.sh`, `Scripts/`,
   `config/`.
3. **Leave the board's switches alone.** SW5 (MSEL) stays as shipped. No switch needs moving,
   now or later.
4. **Use a power source you trust for the next few minutes.** Not a USB port that sleeps, not a
   power strip someone may switch off.
5. **Insert the card and power on.**
6. **Wait.** The screen stays dark during the flash step: the factory image cannot drive HDMI.
   What you can see:

   | Stage | The board's HPS LED | HDMI | Lasts |
   |---|---|---|---|
   | **Checking, saving the old flash, writing: do not unplug** | on, then blinking | dark | a few minutes, TBD (gate B4) |
   | Flash written and checked | **steady on**, nothing else happening | dark | until you unplug |
   | Stopped before erasing anything | slow blink, forever | dark | until you unplug; then power on normally |
   | Failed after the flash was erased | fast blink, forever | dark | — |
   | Installing Linux onto the card | TBD | the "DO NOT POWER OFF" picture, as on a DE10-Nano | TBD |
   | Every later start | TBD | a MiSTer Kun "starting up" picture, then dark until Main shows the menu | — |

   A dark screen during all of the flash step is normal: it happens before Linux starts, and
   nothing drives HDMI yet. Once Linux runs, the LED blinks for its own reasons; that is not the
   update.

7. **When the LED stays steadily on, unplug the board, wait five seconds and plug it back in.**
   The board reads its new start-up image only at power-on. A reset button is not enough.
8. The card then finishes installing itself and restarts. Copy your files to `MiSTer_Data`
   after that, not before.

## If something goes wrong

| What you see | What it means | What to do |
|---|---|---|
| Power was lost during "installing Linux" | nothing is harmed | power on again; the install starts over |
| Power was lost during the flash step, and the board now starts normally | power went before the erase (the old flash is intact), or after the write had finished | nothing to do. The card does not retry the update by itself; ask for help if you still want it |
| Power was lost during "writing the flash", and the board no longer starts, with any card | the flash is half written | [`de25-recovery.md`](de25-recovery.md). The board is not damaged |
| The LED blinks fast and never stops | the write failed after the flash was erased | [`de25-recovery.md`](de25-recovery.md); the old flash is on the card as `de25-qspi/saved-<number>.rpd` |
| The blinking never ends (longer than TBD) | TBD | TBD |
| Dark screen after "done" | TBD | TBD |
| The LED blinks slowly and never stops | the update stopped before erasing anything | unplug, wait five seconds, plug in. Nothing on the board changed; report `de25-qspi/write-on-boot-failed.txt` if it is on the card |
| The board boots on without the steady LED | the update stopped before erasing anything (a file problem) | nothing on the board changed. Report `de25-qspi/write-on-boot-failed.txt` if it is on the card |

## Afterwards

- New cards and updates behave as on a DE10-Nano. They do not write the flash.
- A much later release may need a newer start-up image. That would be announced, and would
  follow the same rules as this page.
- To return the board to factory state, for resale or for Terasic's demos:
  [`de25-recovery.md`](de25-recovery.md).

## The text on the card (`MISTERSETUP/README.txt`)

Proposed for the release that writes the flash. Today's cards carry a shorter text
(`board/mister/de25nano/post-image.sh`), which is right for them.

```
MiSTer for the DE25-Nano -- this card is not installed yet.

READ THIS FIRST. The first boot changes the board, once:

  * It replaces the start-up image in the board's flash chip, so that
    the board can load MiSTer cores. This takes about TBD.
  * While it does, the screen is dark and the HPS LED blinks.
    DO NOT UNPLUG THE BOARD while it blinks. When the LED stays
    steadily on, unplug the board, wait five seconds, plug it in.
  * If power is lost during that step the board may not start. It is
    not damaged: restore it from a PC with a USB-C cable.
    Guide:  <URL of docs/user/de25-recovery.md>
  * Afterwards, Terasic's own demo cards may not boot. The same guide
    puts the factory image back.

Then it grows this partition to fill the card, formats it exFAT (label
MiSTer_Data), installs Linux onto it and restarts. If power is lost
during THAT part, just power on again.

Optional: files placed here before the first boot are kept --
wpa_supplicant.conf (Wi-Fi), samba.sh, and Scripts/ or config/.
Everything else on this partition is erased by the install.

Recovery files (not on this card; download them on a PC):
  MiSTer flash image    <release URL>     SHA-256 <hash>
  Terasic factory image <Terasic's URL>   SHA-256 <hash>
```

## For the people preparing that release

This page is done when every TBD above is replaced by something measured, and a person who has
never seen the board has followed it, with no serial cable, on a board restored to factory
state ([`../de25-nano-tasks.md`](../de25-nano-tasks.md), critical path, items 14 and 15).
