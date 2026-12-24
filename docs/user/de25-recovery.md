# DE25-Nano: restoring the board's flash from a PC

> **Draft. Status as of 2026-12-23.** The procedure is Terasic's own, from the board's Getting
> Started Guide. What has been done with it: a tester flashed one board twice (#318). The
> developer's board was put back to MiSTer's image with it, and to its factory contents from a copy
> read out of its own flash (2026-12-04), both with the 26.3.0 Programmer. **Not tried on the
> developer's board:** Terasic's published factory file with the 25.1.1 Programmer. Items marked
> **TBD** are not checked yet. Nobody has yet recovered a board from a write that was really cut short.
>
> What the first boot does to the flash: [`de25-first-boot.md`](de25-first-boot.md).

## When you need this

- The board shows no sign of life with any SD card, after a first boot that was interrupted
  ([`de25-first-boot.md`](de25-first-boot.md)).
- The board's HPS LED blinks fast and never stops after a card's first boot: the flash write
  failed after the flash was erased. The old flash is saved on the card's first partition
  (`DE25BOOT`) as `de25-qspi/saved-<number>.rpd` (TBD: how to program that file from a PC).
- You want the board back in factory state: for Terasic's demos, or for resale.

**The board is not damaged in any of these cases.** The flash chip can always be rewritten over
the board's own USB port. Nothing MiSTer ships changes the chip's fuses or keys, which are the
only things that could not be undone.

## What you need

| | |
|---|---|
| A PC | Windows or Linux, 64-bit. Not a Mac: Altera publishes no macOS version |
| A USB-C cable | a data cable, to the board's **USB-Blaster** port (TBD: which connector, with a photo) |
| The Programmer | Altera's free **Quartus Prime Pro Programmer and Tools**, **exactly the version the image names**: 25.1.1 for Terasic's factory image, and 26.3.0 for MiSTer's (Altera's 26.3 image; done on the developer's board). On the developer's board the 26.3.0 Programmer refused Terasic's `golden_top_hps.jic` before writing anything, with a JTAG ID mismatch. A tester also found that another version left other chip firmware in the flash. The chip then refuses cores built for another firmware version, with an error that does not mention versions (error `0xf0010056`, [V] #318). It is a separate, much smaller download than Quartus, and needs **no licence** |
| A flash image (`.jic`) | Terasic's factory image, or MiSTer's, below |

You do not need a JTAG adapter: one is built into the board.

## The image

| Image | Where | Check |
|---|---|---|
| **Terasic's factory image**, `golden_top_hps.jic` | inside Terasic's DE25-Nano *Resource Package* (from Terasic's DE25-Nano resources page), under `Demonstration/SoC_FPGA/GHRD/output_files/`. The `flash_program.bat` beside it, in `program_qspi_flash/`, programs that file | 16,777,447 bytes in both packages. revA v1.0.0: SHA-256 `e3d20c2d066761fd02897422ba361aa19faafcd0240dd2782965754cc61b38a4`. revB v1.0.0: SHA-256 `f0326cb10f2b1c6109dff2b124f7875e3dc719a6682201dc9753a54422c7c9b9` |
| **MiSTer's image**, Altera's DE25-Nano 26.3 image `ghrd.hps.jic` (the same image a MiSTer card writes on its first boot) | Altera's RocketBoards download, `https://releases.rocketboards.org/2026.10/gsrd/agilex5_terasic_de25_nano_gsrd.baseline-a55/ghrd.hps.jic`. No MiSTer user release exists yet, only test pre-releases | SHA-256 `eb1e8ef6a3fc94636bf0dcb1f8f05a125cfc1194a752f328e2609613e884b725` (pinned in `package/de25-qspi-image`). The card's `README.txt` does not list it |

**Use the package for your board revision.** Terasic publishes one per revision (revA, revB);
the revision is printed on the board (TBD: where). The wrong revision's image writes without an
error and then does not start the board; writing the right one fixes that.

**Which to choose.** Either restores a board that will not start. With Terasic's image the
board is as shipped, and a MiSTer card's first boot writes the flash again. With MiSTer's
image the board is ready for MiSTer cards with no further flash step.

## Steps

1. **Install the Programmer.** On Windows, also install the USB-Blaster III driver that comes
   with it (TBD: exact steps, checked on a clean machine).
2. **Check the image's SHA-256** against the table above or the release page.
3. **Power the board and connect the USB-C cable** to the USB-Blaster port. No SD card is
   needed.
4. **Leave the MSEL switch (SW5) at the factory `001`.** Programming worked with it there on both
   boards. Only if the next step fails, set SW5 to `111`, repeat the step, and set SW5
   **back to `001`** afterwards: the board does not start from its flash at `111`.
   If two Quartus versions are installed, close the other one's `jtagd` and replug the USB cable
   before programming.
5. **Program.** In the folder holding the `.jic`:

   ```
   quartus_pgm -m jtag -c 1 -o "pvi;golden_top_hps.jic"
   ```

   For MiSTer's image, use `ghrd.hps.jic` in place of `golden_top_hps.jic`.

   This programs the flash through the chip and verifies it. It took about half a minute on the
   developer's board, with the 26.3.0 Programmer. Terasic's package runs the same command from `flash_program.bat`.

   **If the board still starts from MiSTer's image** (you are going back to factory, not repairing),
   the FPGA may be the second device on the cable. Run `jtagconfig --enum`. If it lists
   `ARM_CORESIGHT_SOC_600` first, add `@2` to the file name: `"pvi;golden_top_hps.jic@2"`.
6. **Wait for it to report success.** If the cable is pulled or the PC sleeps part-way, nothing
   is lost: run the command again.
7. **Unplug the board's power, wait a few seconds, and plug it back in.** The chip reads its
   flash when power arrives; a reset button may not make it read the new image.
8. Insert an SD card and power on.

## If it does not work

| What you see | Try |
|---|---|
| The Programmer finds no cable | another cable (many USB-C cables carry no data); the right connector on the board; the driver (step 1) |
| It finds the cable but no device | board power; SW5 (step 4) |
| It names the wrong device or JTAG ID | the `@2` note in step 5; the Programmer version the image names |
| "Verify" fails | run it again; then download the image again and re-check its SHA-256 |
| It succeeds but the board does not start | SW5 back at `001`? The right revision's package? A full power cycle (step 7)? |
| Anything else | open an issue with the Programmer's full output, the board revision and the SW5 positions |

## Do not

- **Do not run `flash_erase.bat`** from Terasic's package as a first step. It erases the flash
  and leaves the board with nothing to start from until you program an image.
- **Do not run a `flash_program.bat` from one of the package's demo folders.** Those write a
  demo design with no boot loader. Use only the one under `GHRD/output_files/program_qspi_flash/`.
- **Do not use any tool or guide that programs fuses, keys or "secure boot"** on this board.
  That cannot be undone.

## For developers

The same procedure, with its sources and the reasons for each warning, is in
[`../de25-boot-chain.md`](../de25-boot-chain.md) §6 and §7. How the flash fits into the board's
start: [`../de25-boot-guide.md`](../de25-boot-guide.md). Before a first write on a board,
read its flash back and keep the copy ([`../de25-nano-tasks.md`](../de25-nano-tasks.md), bench
order, step 1).
