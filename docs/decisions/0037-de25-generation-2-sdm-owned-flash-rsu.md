# ADR 0037 — DE25-Nano generation 2: an SDM-owned flash in an RSU layout

**Status:** On hold (2026-12-05). Accepted 2026-12-04, then G3 failed on the board with Altera's SPL
(§5), and the owner chose to stay on Altera's stock generation 1, preferring vendor firmware to our
own build. The board runs generation 1. *2026-12-23:* still on hold. G3's cause is narrower since
2026-12-17: an RSU image whose flash the HPS owns boots with Altera's SPL (ADR 0039 §6, R1), so SDM
ownership is the remaining suspect.
**Amended by:** [ADR 0039](0039-de25-own-spl-rsu-flash-from-the-pipeline.md) (proposed): our own SPL, built in CI.
**Amends:** [ADR 0035](0035-de25-own-qspi-image-first-boot-flash.md) D6, D6a and D6b. This turns
D6b from a goal into a plan with gates, for the owner to accept or reject.
**Source of record:** the owner's bench, 2026-12-04, the first day on generation 1 (ADR 0035
§4, gates B8 and B9). The bench log stays outside the repo.

## 1. Context

Generation 1 is Altera's stock 26.3 GHRD: HPS-first, a standard (non-RSU) layout of 2.39 MiB at
the bottom of the 16 MiB flash. It boots, it loads the Menu, and NES runs on it. The first day on
the board also found two things it cannot do.

1. **The SDM no longer serves the flash.** The GHRD sets `QSPI_OWNERSHIP HPS`. After the HPS has
   come up, `QSPI_OPEN` gets SDM error `0x81`, so `sdmflash` can neither read nor write the
   flash. This answers gate B9 (ADR 0035 D6a item 1) with a no:
   - `de25-qspi/flash.scr` cannot update a generation-1 board;
   - the boot core's hash check needed a second route: `qspiread`, which reads through the
     HPS's own controller, read-only ([`de25-uboot.md`](../de25-uboot.md) §4.3).
2. **The board cannot restart itself.** `sdmflash reconfig 0` (the SDM's `RSU_IMAGE_UPDATE`,
   `0x5C`) is refused with `0xc` (not ready), 5 s later, on the factory image and on generation 1
   alike (gate B8.2 and B8.3). Altera documents that command for the RSU layout. So the first
   boot, and any later flash update, still ends with "power-cycle the board".

The owner wants both: later flash updates that arrive like kernel and Main updates (D6a), and a
board that restarts itself after a flash write.

## 2. Decision (proposed)

**D1 — Generation 2 gives the flash back to the SDM.** A base built from Altera's same 26.3
baseline, with `QSPI_OWNERSHIP SDM`. The SDM then keeps serving `QSPI_OPEN`, as it did on the
factory image, where `flash.scr`'s write ran and verified. One setting fixes the update route and
the hash check's first route at once. `qspiread` stays for generation-1 boards only (D5).

**D2 — Generation 2 is an RSU layout.** Altera's remote system update layout, built by
`quartus_pfg` from the same base:

| Region | Holds | Rough size |
|---|---|---|
| decision firmware | the SDM's boot-time choice of image, plus its pointer tables (SPT, CPB) | under 1 MiB |
| factory image | firmware, phase-1 and SPL: the image the SDM falls back to | about 2.4 MiB |
| application slot P1 | a whole generation (its own firmware, phase-1, SPL) | about 2.4 MiB |
| application slot P2 | the same, for the next generation | about 2.4 MiB |

That is about 8 MiB of 16, by today's generation-1 size; gate G2 measures the real map. The
layout gives:

- **a target for the restart command.** `RSU_IMAGE_UPDATE` takes the flash offset of an
  application image, which this layout has and a standard one does not;
- **power-cut safety for every write after this one.** An update writes the slot that is not
  running, then makes it current. A cut mid-write leaves the running slot, and the factory image,
  untouched;
- **the D6b slots,** if the owner later adopts the "card chooses the generation" idea. D2 does
  not decide that. It only lays the flash out so that it stays possible.

**D3 — The factory image is generation 2 itself, and never rewritten by an update.** It is the
fallback the SDM boots when both slots are bad. Updates touch the slots and the pointer tables
only.

**D4 — `flash.scr` learns slots.** Today it writes a whole image at offset 0. On generation 2 it:

1. reads the running slot from the SDM (`RSU_STATUS`, `smc 0xC200000B`);
2. writes the other slot, verifies it, then makes it the boot choice;
3. asks the SDM to load it (`sdmflash reconfig <slot offset>`), through the same
   once-only marker as `de25-boot/core-trying`, so a slot that never reaches Linux cannot restart
   the board forever. The SDM's own fallback and this marker must agree; gate G6.

Mainline U-Boot has no RSU command (`cmd/rsu.c` is Altera-fork only). The pointer-table update
is a few mailbox calls; how to add them (a small patch beside `0004-arm-socfpga-qspiread-command`,
or TF-A's RSU SiP calls) is a G4 finding, not decided here.

**D5 — Generation-1 boards move by JTAG, once.** `flash.scr` cannot write an HPS-owned flash, and
no route through the HPS controller is proposed (the U-Boot QSPI audit keeps writes off). Before a
public release, a test board has no migration promise (ADR 0035, "Who runs this today"), and the
one generation-1 board is the owner's, with the JTAG drill at 31 s. So: the owner writes
generation 2's `.jic` with the Programmer, once. `qspiread` and its audit exemption are removed
when no generation-1 board is left.

**D6 — `qspiread` must not run on an SDM-owned flash.** The SDM and the HPS must never drive the
flash at the same time (ADR 0035 §5, B3). On generation 2 `sdmflash read` succeeds, so the
fallback is not reached, but a transient failure would reach it. Until D5's removal, `core.scr`
runs `qspiread` only after `sdmflash` has failed with `0x81` specifically, or `qspiread` itself
refuses unless the SDM reports HPS ownership. Which of the two is a G3 detail.

## 3. What changes for cores

- **Whether the HPS IO hash survives the ownership change is unknown** [U]. If it does, the
  Menu, NES and PSX cores of generation 1 load on generation 2 unchanged. If it does not,
  generation 2 is a new base generation ([ADR 0036](0036-de25-scope-and-base-generations.md)),
  and every core is rebuilt against it. That is cheap today (three cores), and dearer with every
  core added, which argues for doing this before the first public release.
- The SDM firmware stays the 26.3 one, so a core's Quartus version does not change.

## 4. Gates (in order)

| # | Gate | Decides |
|---|---|---|
| G1 | Build the base with `QSPI_OWNERSHIP SDM`. Compare the HPS IO hash with `DF9589F2…` | §3: whether the cores carry over |
| G2 | `quartus_pfg` builds the RSU layout (factory + P1 + P2) for the 16 MiB n25q128a11. Read its map; check the factory image's SPL boots | D2's map and sizes; ADR 0035 B5 |
| G3 | JTAG-write the RSU `.jic` on the bench board. Cold boot: `sdmflash read` works (no `0x81`), the hash check passes without `qspiread`, the Menu loads with its picture | D1, D5, D6 |
| G4 | At the U-Boot prompt: `smc 0xC200000B` reads the RSU status; `sdmflash reconfig <P1 offset>` restarts the board as from power-on, 10 times | D2's restart; the end of "power-cycle the board" |
| G5 | `flash.scr` writes P2 while P1 runs, verifies, switches, reloads; then back to P1 | D4 |
| G6 | Power cut during G5's write (several points). Then a deliberately corrupt P2 made current: the SDM falls back, the marker stops a loop, and the user sees a picture or a clear message | D3, D4's guard |
| G7 | ADR 0035 B7 for a `.jic` we build ourselves from Altera's baseline: may a release attach it? | whether generation 2 ships as a file or is built by each user |

G1 and G2 run on the build host and touch no board. G3 to G6 need the board, the owner and JTAG.

## 5. Bench results

*2026-12-04/05, the owner's board.*

| Gate | Result |
|---|---|
| G1 | **Pass.** `QSPI_OWNERSHIP SDM` on Altera's baseline (Quartus 26.3.0 Build 114) keeps HPS IO hash `DF9589F2…`; `quartus_pfg -i` reports "QSPI ownership after HPS bring up: SDM". The generation-1 cores carry over |
| G2 | **Builds.** Factory `0x210000`, SPT0/1 and CPB0/1 `0x320000`–`0x35FFFF`, P1 `0x400000`–`0x7FFFFF`, P2 `0x800000`–`0xBFFFFF`. Slots need fixed, 64 KiB-aligned addresses; `auto` put P2 at `0x42D000` |
| G3 | **Fail with Altera's SPL.** The JTAG write verified (22 s). On power-on Altera's SPL (`2026.07`, Oct 13) printed "QSPI: Reference clock at 0 kHz" five times and restarted, then on each later pass "Trying to boot from RAM", "Unsupported Boot Device", and a loop. It never tried the SD card. Generation 1 with the same SPL reports 500000 kHz and boots from MMC1. Not yet separated: SDM ownership against the RSU layout (a standard-layout SDM-owned image, 183 bytes from generation 1, is built and unrun). The board went back to generation 1 by JTAG and booted |

**JTAG note.** With an HPS-first image whose SPL is running, the chain shows the HPS debug port
(`ARM_CORESIGHT_SOC_600`) as device 1 and the FPGA as device 2, so the Programmer needs `…jic@2`.
With the SPL stopped or looping, the FPGA is device 1 again. Check `jtagconfig --enum` first.

**Owner, 2026-12-05:** stay on Altera's stock generation 1 for now. The preference is to ship the
vendor's firmware rather than our own build, while still aiming for a seamless install.

## 6. Alternatives

- **Stay on generation 1.** No self-restart, no flash updates without a PC, `qspiread` forever.
  Fine for a bench, not for users.
- **SDM ownership in a standard layout** (D1 without D2). Fixes updates and the hash check. Does
  not fix the restart, since the command needs an application image, and every update keeps the
  first write's power-cut window.
- **Write the flash through the HPS controller on generation 1.** Keeps the layout, but needs
  QSPI writes in U-Boot or Linux, which both audits exist to keep out, and still no restart.

## 7. Consequences

- One more JTAG write on the owner's board (D5), and possibly a rebuild of every core (§3).
- `flash.scr` grows slot logic, and U-Boot a small RSU addition, both under the same audit.
- From then on, a flash update is a routine, power-cut-safe step that ends in a restart, and the
  "unplug the board" line leaves the user guide.
