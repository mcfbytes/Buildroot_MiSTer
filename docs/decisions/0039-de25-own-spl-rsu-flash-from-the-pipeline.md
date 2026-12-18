# ADR 0039 — DE25-Nano: our own SPL in an RSU flash, built by the release pipeline

**Status:** Proposed (2026-12-17); on hold, not on master (2026-12-18). Gates R1 and R2 passed on the bench (§6); §7 has the plan and what is left.
**Amends:** [ADR 0037](0037-de25-generation-2-sdm-owned-flash-rsu.md) (on hold). This keeps its RSU
layout and gates, and adds two things it lacked: our own SPL, and a way to build the flash image in
CI without a Quartus compile.
**Builds on:** [ADR 0035](0035-de25-own-qspi-image-first-boot-flash.md) (first-boot flash),
[`de25-sdcard.md`](../de25-sdcard.md) §1 (the step-1 card, 2026-12-17).
**Source of record:** a build-host research pass, 2026-12-17. Its notes and scripts stay outside
the repo; the facts this ADR rests on are restated in §2.

## 1. Context

The step-1 card (2026-12-17) boots the kernel from the exFAT `MiSTer_Data`, as on the DE10, but it
still needs a 63 MiB FAT p1. The reason is the SPL in the board's flash: Altera's, built with FAT
support only (`CONFIG_SPL_FS_FAT`, boot partition 1). The card cannot change that SPL without
writing the flash, and the board cannot restart itself after a flash write (ADR 0037 §1), so the
first boot still ends with "power-cycle the board".

The owner wants three things: a card with one visible partition, as on the DE10; flash updates
that restart the board by themselves; and no Quartus compile in the build and release pipelines.

## 2. What the research found

All of this is on the build host. Nothing has been checked on a board.

1. **`quartus_pfg` needs no licence.** Quartus Pro 26.3.0 Build 114's Programming File Generator
   runs with no licence file, takes 5–13 s, and gives byte-identical output for the same input.
   It cannot take an `.rbf`: putting an SPL into an image needs the `.sof`.
2. **The image format.**
   - An `.rbf` is the SDM firmware (`0x6A000` bytes) followed by sections in 4 KiB blocks.
   - Each section's header carries SHA-384s over its blocks, CRC-32 trailers, and a **32-byte
     keyed hash** whose key is inside Quartus.
   - The SPL is not encrypted. It is raw deflate (zlib level 9) of the SPL, padded to 16 bytes,
     followed by a 0x660-byte handoff block from the `.sof`.
   - A `.jic` holds the flash image bit-reversed, plus a CRC-16.
3. **Changing the SPL changes only the HPS section.** The firmware and the HPS IO and core
   sections stay byte for byte the same. A small script rebuilds the HPS section and matches
   `quartus_pfg` in every byte except the keyed hash and the 56 bytes that depend on it.
4. **Keyed hashes tie an image to its compile.** Altera's published image cannot take our SPL;
   images come from our own compile of Altera's baseline. Its HPS IO hash, `DF9589F2…`, is the
   same as Altera's (ADR 0037 G1), so cores carry over.
5. **The RSU layout is reproducible.**
   - `quartus_pfg` places four decision-firmware copies at `0x0`–`0x180000`, their data at
     `0x200000`, the factory image at `0x210000`, the pointer tables at `0x320000`–`0x35FFFF`,
     and slots P1 and P2 at `0x400000` and `0x800000`.
   - Slots hold the `.hps.rbf` unchanged.
   - A script rebuilds `quartus_pfg`'s RSU `.rpd` and `.jic` byte for byte in four cases.
6. **The restart is already in our firmware path.** TF-A v2.16 forwards the mainline
   `stratix10-rsu` driver's `reboot_image` to the SDM (`RSU_IMAGE_UPDATE`, `0x5C`) on the next
   reboot. With a slot at a non-zero offset, that is a full reload from flash, with no power
   cycle. On a standard (non-RSU) image the SDM refuses it (ADR 0037 §1), so converting a board
   still ends with one power cycle.

## 3. Decision (proposed)

**D1 — The release pipeline runs `quartus_pfg`; nothing compiles.**
- The pipeline takes three inputs:
  - our GHRD `.sof`, compiled once and pinned by sha256 like any other download;
  - the SPL from this build's U-Boot;
  - the `.pfg` layout file.
- It installs Altera's standalone Programmer and Tools package for the pinned Quartus version,
  and caches it.
- It produces the RSU `.jic` (for JTAG) and the `.rpd` the card writes.
- The research scripts become an independent check, not the generator. They decode the output
  and fail the build if its map, sections or checksums differ from what §2 says.

[U] That the standalone package contains `quartus_pfg`, and that it runs on a GitHub runner, is
gate R7. Mirroring the tools is excluded: Altera's licence terms, not ours, decide who may host
them.

**D2 — Quartus stays pinned at 26.3.0 Build 114.**
- Its SDM firmware is what the board runs (§2.2), so a Quartus version change is a firmware
  change, decided on its own.
- 26.3.1's Agilex 5 SDM changes are non-JTAG device provisioning and an optional mailbox CRC.
  Neither is needed here.

**D3 — Our SPL loads `u-boot.itb` from a raw 0xA2 partition, as on the DE10.**
- Mainline SPL supports this (`CONFIG_SYS_MMCSD_RAW_MODE_U_BOOT_USE_PARTITION_TYPE`), with no
  filesystem code in the SPL.
- p1 becomes the exFAT `MiSTer_Data`. The alternative, an exFAT reader in the SPL, needs patches
  mainline does not carry.
- U-Boot proper already boots the kernel from the exFAT.

**D4 — The flash is ADR 0037's RSU layout.**
- The factory image and both slots hold our SPL.
- Updates write the slot that is not running, switch to it, and restart through D5.
- The factory image is written only by the first conversion and by JTAG.

**D5 — Restart through Linux and TF-A.**
- `reboot_image` names the slot, and a normal `reboot` does the rest.
- This needs no U-Boot RSU command: mainline has none, and ADR 0037 D4 left the choice open.

**D6 — The card converts a board once, then the card converts itself.**
1. A fresh step-1 card writes our RSU image on its first boot, through `flash.scr`. This works
   on boards whose flash the SDM still serves: the factory state.
2. The board is power-cycled once.
3. On the next boot, the installer confirms that the flash holds our SPL by reading back and
   hashing the image the SDM reports as running. Only then does it re-lay the card: p1 becomes
   exFAT, and the 0xA2 partition holds `u-boot.itb`.
4. A card whose check fails stays on the step-1 layout, which boots on every board.

The owner's generation-1 board, which has an HPS-owned flash, moves by JTAG (ADR 0037 D5).

## 4. Risks

- **A wrong keyed hash.** Quartus rejects such an image, and the SDM very likely does too. On a
  standard layout that means a dark board until JTAG. D1 never computes the hash itself:
  `quartus_pfg` does, every time.
- **The conversion's write window.** Converting rewrites `0x0`–`0x20FFFF`. A power cut there
  needs JTAG. Writing the factory image and slots first and the decision firmware last keeps the
  window to that one region.
- **Fallback covers only what the SDM can see.** An SPL that loads but then hangs is not caught,
  unless the HPS watchdog is wired to RSU, which our SPL does not do yet (gate R5).
- **Factory-state boards ship Quartus 25.1.1 firmware.** None of this has run from that state.
- **ADR 0037's G3 failure is unexplained.** Altera's SPL saw a 0 kHz QSPI reference clock on an
  SDM-owned RSU image. R1 separates the RSU layout from the ownership change before anything
  else depends on either.

## 5. Gates (in order)

| # | Gate | Where | Decides |
|---|---|---|---|
| R1 | JTAG-write an HPS-owned RSU image with Altera's SPL. Cold boot to Linux | bench | whether the layout, or SDM ownership, broke G3 |
| R2 | From U-Boot, `sdmflash reconfig` to P1: the board restarts as from power-on, 10 times | bench | D5 |
| R3 | The same image with our SPL, and a card with a 0xA2 partition: boots to the Menu | bench | D3 |
| R4 | An SDM-owned RSU image with our SPL: `flash.scr` writes P2 while P1 runs, switches, restarts | bench | D4, and ADR 0037 G3–G5 |
| R5 | Power cuts during R4's write; a corrupt P2 made current; an SPL that hangs | bench | D4's fallback, the watchdog |
| R6 | A board back in the factory state (JTAG): a fresh card converts it, one power cycle, then the card re-lays itself | bench | D6 |
| R7 | CI installs the pinned Programmer and Tools, runs `quartus_pfg`, and the check in D1 passes | CI | D1 |

R7 and the script checks run on the build host and in CI. R1–R6 need the owner, the board and
JTAG, and start from Altera's or Terasic's image written back by JTAG.

## 6. Bench results

*2026-12-17, the owner's board. Images written by JTAG; the board went back to generation 1 by JTAG
afterwards.*

| Gate | Result |
|---|---|
| R1 | **Pass, with one finding.** The HPS-owned RSU image with Altera's SPL boots to Linux from the step-1 card. So the RSU layout did not cause ADR 0037's G3 failure; SDM ownership is the remaining suspect. `smc 0xC200000B` returns `0x400000`: the SDM booted slot P1, with no error. **Finding:** the boot core refused `menu.rbf`. `core.scr` reads the HPS IO hash at the fixed offset `0x200000` + `0x348`. On the RSU layout that offset holds the decision-firmware data, and the running image's hash is at the slot's offset + `0x6A348` (`0x46A348` for P1, `0x27A348` for the factory image) |
| R2 | **Pass, from U-Boot.** `smc 0xC200000C 0x400000` (TF-A stores the slot), then `reset` (PSCI): TF-A sends `RSU_IMAGE_UPDATE` and the board restarts from P1 as from power-on, with no power cycle. `sdmflash reconfig 0x400000`, which sends the mailbox command directly, is refused (call status 4, mailbox status `0x9`); the reset path is the one to use. Run once; the ten runs are owed |

What R1 and R2 add to the work:

- **The boot core reads the running slot.** U-Boot's `smc` prints its result but cannot store it,
  so a small `sdmflash` subcommand sets the running image's offset in an environment variable.
  `core.scr` then reads the hash at that offset + `0x6A348`, or at `0x200000` + `0x348` on a
  standard layout. Trying the candidate offsets in turn is not an option: a core accepted
  against the wrong image can wedge the SDM.
- **The restart stays in U-Boot.** `sdmflash reconfig <slot>` now takes the R2 route (TF-A's
  `RSU_UPDATE`, then a PSCI reset), so `flash.scr` can restart the board right after it writes a
  slot. `CONFIG_INTEL_STRATIX10_RSU` stays off in the kernel: Linux never writes the flash, and
  another SDM mailbox user is a risk (`docs/de25-kernel-config.md` §4.1). This replaces D5's
  Linux `reboot_image` route.
- **The stock layout still needs a power cycle.** TF-A reads offset 0 as "no slot set", and the
  SDM refuses `RSU_IMAGE_UPDATE` on a non-RSU image, so restarting without a power cycle needs the
  RSU layout. Converting a board to it costs one power cycle.

## 7. Plan and status (2026-12-18)

**Where things stand.** Step 1 (ADR 0037's amended layout on master: Altera's 26.3 SDM firmware
and SPL, a small `DE25BOOT`, the kernel on the exFAT) is close to the goal. Its one cost is the
power cycle on first boot, and the RSU layout does not remove it: converting a board to RSU is
itself a power cycle. What RSU would add is **later** firmware updates that restart the board
without a power cycle. The stock layout cannot do that (§6). So this ADR is on hold while the
owner weighs that gain against the gates left. The work lives on branch `de25-rsu-restart`,
which does not go to master until then.

**On the branch.** `sdmflash rsu` and the TF-A `reconfig` route; `core.scr` reads the running
slot's hash; post-image's read-only guard allows both. It builds, and the card checks pass.
Not yet run on a board.

| Item | State | Needs the bench |
|---|---|---|
| R1 HPS-owned RSU, Altera's SPL | Passed | — |
| R2 restart into P1 | Passed once from U-Boot; ten runs owed | yes, short: R1 image plus this branch's `u-boot.itb` |
| Branch check: `menu.rbf` loads on an RSU flash | Owed | yes, the same session as R2 |
| R3 our SPL, 0xA2 card | Images built, not run | yes |
| R4 SDM-owned slot update | Not started; G3's suspect | yes |
| R5 power cuts, watchdog | Not started | yes, longest session |
| R6 factory-board conversion | Not started | yes, needs JTAG back to factory |
| R7 `quartus_pfg` in CI | Not started | no |
| Pipeline: RSU image from the build, behind an option that ships nothing | Not started (research scripts exist) | no |
| `flash.scr`: write a slot, then `sdmflash reconfig` | Not started; meaningful only after R4 | testable only on the bench |

**What can move without the bench:** R7 and the pipeline item. Both are build-side and change
nothing a card ships. Every remaining hardware gate needs the owner and JTAG, so the ADR cannot
be accepted without bench time. The shortest useful session is R2's ten runs plus the
`menu.rbf` check, one JTAG write each way.

## 8. Alternatives

- **Keep the step-1 card.** It works on every board today, keeps a 63 MiB p1, and needs a power
  cycle after every flash write.
- **Run `quartus_pfg` on a developer's machine and pin its keyed hash in the repo.** The research
  showed that this works, with a re-mint whenever the SPL changes. Not chosen: the owner prefers
  the pipeline to produce every byte itself.
- **An exFAT reader in the SPL** instead of D3. It gives the same single partition, but carries
  out-of-tree SPL patches. D3 is mainline and matches the DE10.
