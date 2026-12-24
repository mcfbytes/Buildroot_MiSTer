# ADR 0035 — DE25-Nano: our own QSPI image, written once by the first boot

**Status:** Proposed (2026-11-25). *2026-12-23 note:* built and running. The card's first boot writes
Altera's stock 26.3 image once (D4), and that has run on the owner's board since 2026-12-04; the
later dated notes below supersede the older ones. Still open: the power-cut campaign (D4), and D6 to
D6b, now [ADR 0039](0039-de25-own-spl-rsu-flash-from-the-pipeline.md)'s subject. The owner agreed the
direction on 2026-11-25. Bench gates B0–B7 (§4) confirm or reverse each part. *2026-11-26:* B0 and
B2 passed on #318's bench, with an HPS-first image built there rather than one of ours (§5), so
D2 is decided. *2026-11-28:* the owner confirmed self-flash as the user path
([ADR 0036](0036-de25-scope-and-base-generations.md) D4). An independent review amended D3 to D6,
added gates B2b and B8, and extended B3 and B4; each change is dated below. *2026-12-01:* the
write moves from Linux to U-Boot, through the SDM (D4 amendment below). The image it writes is
Altera's stock 26.3 `ghrd.hps.jic`, packaged and on by default. *2026-12-02:* the whole path is
in the tree and on the `de25-test-20261202` card; none of it has run on a board yet.
*2026-12-03:* gate B8 now also tests a reload requested through the SDM, so that the first boot
can end without the user touching the power (§4, "B8 in order"). The owner also set the direction
for later flash updates: delivered like kernel and Main updates, and applied at the next boot
(D6a; gate B9). Not built. A possible future state, generations kept in slots with the card
choosing one, is recorded as a goal pending testing and review (D6b).
*2026-12-04:* the first day on the owner's board answered B9 (no: the generation-1 flash is
HPS-owned) and B8 (the SDM refuses the reload on a standard layout). [ADR 0037](0037-de25-generation-2-sdm-owned-flash-rsu.md) proposes the follow-up.
**Amends:** [ADR 0029](0029-de25-implementation-path.md) **D4**. Posture 1 stays the shipping
state until this ADR's image exists. After that, the rule "nothing we ship writes QSPI" becomes
"exactly one thing writes QSPI: the first-boot installer, once, verified". Also amends
[`de25-nano-tasks.md`](../de25-nano-tasks.md) **D2.9** item 4: the matched pair is written by the
first boot, not over JTAG.
**Source of record:** test T1 on #318 (2026-11-25);
[`de25-boot-chain.md`](../de25-boot-chain.md) §4, §5 and §7;
the overview's §5.3 as it then stood, now in [`de25-history.md`](../de25-history.md).

## 1. Context

**T1 closed the posture-1 route to cores.** It was run on #318 on 2026-11-25, against a factory
QSPI whose contents were verified byte for byte against `golden_top_hps.jic`.

- **A full-image RBF is rejected at runtime.** It was built from a default GHRD whose HPS IO hash
  equals the factory one. The SDM answers config status `0xf0040000`, "Bitstream element not
  understood".
- **An HPS-first `core.rbf` is rejected with the same status.** Making the design HPS-first, the
  only way `quartus_pfg` emits a `core.rbf`, changes the HPS IO hash. The SDM requires the
  incoming core to match the running phase-1's hash.
- **CvP is not in the design, and the Terasic System CD produces no `core.rbf`.**

So with Terasic's flash untouched, no artifact loads a core. This is the outcome
the overview's §5.3 (now in [`de25-history.md`](../de25-history.md)) and
[`de25-boot-chain.md`](../de25-boot-chain.md) §7 row 15 anticipated. A second T1 finding binds
every core build: **the HPS IO hash depends on the Quartus version as well as the GHRD revision.**
The same project compiled with 26.3 produced a different hash.

**Nothing can show a picture before our fabric is in.** The ADV7513's control I2C is wired to FPGA
pins only, on a bus separate from the HPS's (*UM* §3.6, Table 3-7). Terasic ships HDMI as separate
fabric-only demos, such as `…/FPGA/HDMI_ASx4/` in the Resource Package. The factory design is
believed to leave HDMI dark **[I; #318 to confirm]**. ItsAlive's DE25 path expects a
MiSTer-framework fabric (the mailbox and `fbcfg` MAGICs behind the LW bridge), so it refuses on the
factory design with exit 15. *(2026-12-02: the picture now comes from U-Boot loading the Menu
core, whose scan-out block it points at a splash, [`de25-uboot.md`](../de25-uboot.md) §15; the
DE25's boot and install pictures do not use ItsAlive.)*

**Recovery from a bad flash is a PC step, not a dead board.** It needs the on-board USB-Blaster III
(USB-C) and the free Quartus Programmer
([`de25-boot-chain.md`](../de25-boot-chain.md) §1, §6). No extra hardware is needed. Whether MSEL
must move to `111` for the flash is **[U]**: Terasic's guide names no switch change, Altera's guides
ask for it on one kit and not on another, and #318's two flashes did not record it. The owner's
bench settles it ([`user/de25-recovery.md`](../user/de25-recovery.md)).

**A self-built SPL is accepted.** The public DE25 port boots its own exFAT-aware SPL, merged into
its own `.jic`, and its unsigned local bitstreams load **[V there]**. On these boards neither the
SPL nor the bitstream needs a vendor signature.

## 2. Decision

**D1 — We ship our own QSPI image.** It holds SDM firmware, a phase-1 bitstream and an SPL. It and
every core are built from **one pinned Quartus version and one pinned base design**, so their HPS
IO hashes match. A core built against any other pin is refused before it is loaded (D2.9 item 2).
*2026-11-28:* the pin has a name, a **base generation**, and a candidate
([ADR 0036](0036-de25-scope-and-base-generations.md) D3).

**D2 — The image is HPS-first** *(decided 2026-11-26 by B2)*. The QSPI holds the phase-1 (I/O
and HPS configuration) and the SPL, and no fabric logic. Every fabric design, including the
boot-time one, is a `core.rbf` with the phase-1's HPS IO hash. The alternative cannot run cores:

- **FPGA-first** (a full design configured at every reset, as the factory image is): `quartus_pfg`
  emits only full images for it, and the SDM refuses a full image after boot (`0xf0040000`). Such
  a base could never load a MiSTer core at runtime.
- **HPS-first** passed B2. The bench loaded 32 cores without a fatal result, 10 of them after warm
  reboots. The public port's warm-reboot SError, the reason it retired HPS-first
  ([`de25-reference-implementation.md`](../de25-reference-implementation.md)), did not
  reproduce.

The boot-time core is loaded by U-Boot or by the SPL; which one is D3's choice. *(2026-12-02:
U-Boot loads the Menu core and shows a splash through its scan-out block,
[`de25-uboot.md`](../de25-uboot.md) §15; the base image's own splash is retired,
[`de25-base-image.md`](../de25-base-image.md).)* An HPS-first image configures no
fabric by itself, even at power-on (§5), so that load step is always needed. Linux then
replaces the boot-time core with the Menu.

**D3 — The SPL becomes ours, in two steps.** The first image carries the GHRD's own SPL, to prove
the image shape. Our mainline U-Boot SPL, which the tree already compiles and never ships
(`board/mister/de25nano/uboot.fragment`), replaces it in a separate bench flash (B6). An SPL that
reads exFAT is not needed: the card keeps its FAT boot partition
([`de25-sdcard.md`](../de25-sdcard.md) §1). *2026-11-28:* step 2 comes **before the first public
`.jic`**, not after it. A published `.jic` carries an SPL binary, and the GPL asks its publisher
for the complete source. Our own SPL is built by Buildroot, whose `legal-info` provides that; a
vendor's prebuilt SPL would leave us to reconstruct someone else's build.

**D4 — The first boot writes the image, once, in a short window.** *(Amended 2026-11-28; the
owner's decision that this is the user path is ADR 0036 D4.)*

*Amended 2026-12-01: U-Boot writes, through the SDM.* The owner ruled that the card updates the
QSPI to the generation's image (26.3 phase-1 and SDM firmware) on first boot, as the normal-user
path. A survey of prior work (the Terasic revB resource package, Terasic's public update guide,
Altera's and Terasic's U-Boot, the known DE25 ports) found one implementation that writes a
factory board's flash without JTAG: jclark/de25-nano-debian (MIT). Its U-Boot command `sdmflash`
sends the SDM's own QSPI mailbox commands, which work while the SDM keeps the flash. We take that
route instead of a Linux writer:
- **No handover and no kernel carry.** The SDM does the flash I/O, so B3's three disagreeing
  accounts of the handover no longer gate D4. They matter only for a later writer on a board
  whose flash the HPS owns (D2.16).
- **It runs before the installer,** from U-Boot's preboot, on a request the card ships with on p1
  (`de25-qspi/write-on-boot.rpd` and its crc32). The installer stays as it is, and still never
  writes p1.
- **It saves the whole old flash to p1 first** and checks that copy, so the JTAG recovery has the
  board's own contents, not only the factory image.
- **The bullets below mostly still hold.** The known-list rule narrows to "the flash already
  equal to the image is left alone": the full backup replaces the refusal to touch unknown
  contents. The LED signal is owed. The order is "erase all, write, verify, retry once", not
  "blank part first". Gate B4 measures that window, and an RSU-style order stays a later
  refinement.

The image is Altera's stock 26.3 DE25-Nano `ghrd.hps.jic`, SPL included (owner, 2026-12-01). It is
converted at build time by `package/de25-qspi-image`. On by default from 2026-12-01 (owner): testers are told before they boot a card, and the owner's board run follows.
Details and what is owed: [`de25-uboot.md`](../de25-uboot.md) §14.

- **The user is told first.** The release notes, the card's `README.txt` and
  [`user/de25-first-boot.md`](../user/de25-first-boot.md) say before the first boot: this card
  rewrites the board's flash once, the board then no longer boots cards that expect the factory
  flash, how long it takes, not to unplug it, and what the JTAG recovery is.
- **Only a board and a flash it recognises.** The installer writes only if the JTAG ID, the
  flash's JEDEC ID and the current flash contents are on a known list (the factory images, and
  our own older ones). Anything else is left alone, and the user is pointed at the JTAG guide.
- **Before the exFAT expand.** The write runs at the very start of the first-boot install.
- **The first write is made with the SDM owning the flash.** The factory image reports "QSPI
  ownership after HPS bring up: SDM" (§5), so the handover of gate B3 is needed for this write
  whatever our own image later sets.
- **Written in an order that keeps the exposed window short.** Everything new goes into the
  blank part of the flash first and is verified there; the region the SDM starts from is
  rewritten last. The HPS-first phase-1 measured about 828 KiB on the bench (§5); the layout
  that makes this order possible, and the window it leaves, are gate B4.
  *2026-12-01:* the write replaces the **SDM firmware** as well as the phase-1. The four signed
  firmware sections at the start of the flash come from the `quartus_pfg` version that made our
  `.jic`: 26.3.0 for generation 1, where every board ships 25.1.1. The SDM refuses a core whose
  Quartus version differs from its firmware's (§5), so a write that skipped these sections would
  leave our cores unloadable. They sit at offset 0, which the SDM starts from, so they fall in
  the window.
- **Read back and verify before any reset.** The SDM reads QSPI only when it starts, so the
  running system is unaffected until then. A mismatch is rewritten without rebooting.
- **Resumable.** If the flash already holds the image, the write is skipped. A reset before the
  verify re-runs it.
- **Signalled where it can be.** During the window the HPS LED (`hps_led0`, HPS GPIO, independent of
  the fabric) blinks a distinct pattern, and the serial console prints the warning. HDMI is dark:
  the factory fabric cannot drive it (§1).
- **The picture comes after the new image is running, and a reboot may not be enough.** A warm
  reboot does not make the SDM start again: #318 saw the fabric survive one (§5), and Altera
  describes an HPS cold reset as reloading only the first-stage loader **[S, sibling families]**.
  So after the write the old firmware and the factory phase-1 may still be running, and the
  boot core would be refused until a power cycle. Gate B8 finds out. Until it passes, the plan
  is that the installer asks for a power cycle (LED pattern, serial), and the next boot's
  U-Boot shows the install picture through the Menu core *(2026-12-02; was ItsAlive)*.
- **Proven by cutting the power.** Before the first release that writes the flash: a power-cut
  campaign on the owner's board, each cut recovered by the documented JTAG procedure.

**D5 — The user can always find the recovery.** *(Amended 2026-11-28.)* The card's visible
volume carries a short guide, the URL of
[`user/de25-recovery.md`](../user/de25-recovery.md) and the SHA-256 of each `.jic`. The `.jic`
files themselves are release assets (ours) or Terasic's own download (the factory one), not
files on the card: p1 is hidden from Windows, p2 is 16 MiB until the install has run, and a
`.jic` is 16 MiB ([`de25-sdcard.md`](../de25-sdcard.md) §1). Flashing from a PC stays the
documented recovery, and the bench tool.

**D6 — RSU for later updates, if it fits.** *(Amended 2026-11-28.)* RSU does **not** protect the
first write. The factory flash is a standard layout, not an RSU one (§5, B5), and turning it
into an RSU layout means rewriting the region the SDM starts from; no fallback exists while
that happens. What RSU buys is every write after that: a cut mid-update then boots the other
slot instead of needing a PC. It is also how a second base generation could live beside the
first ([`de25-quartus.md`](../de25-quartus.md) §7). Gate B5.

**D6a — Later flash updates arrive like every other update.** *(Owner direction 2026-12-03;
design open, nothing built.)* The SDM firmware is tied to the Quartus build of the cores
([`de25-quartus.md`](../de25-quartus.md) §5), so a new base generation means a new flash image
and a new set of cores together. The aim: the updater that fetches the kernel, Main and cores
also places a flash image on p1, and the next boot writes it, so the new cores and the flash
they need arrive as one step.

The boot half exists already. `de25-qspi/flash.scr` is not tied to a card's first boot: it acts
on any boot that finds `de25-qspi/write-on-boot.rpd` and its crc32 on p1, saves the old flash,
writes nothing if the flash already matches, verifies, and asks the SDM to reload the chip.
What it lacks to be an update channel:

1. **A write the HPS-owned flash accepts.** After generation 1 the flash belongs to the HPS.
   Whether `sdmflash` still reads and writes it is unknown (gate B9). If it does not, this route
   needs the QSPI handover of B3, or it does not exist.
2. **Power-cut safety.** On the standard layout every update has the first write's window: a cut
   in it needs a PC. That was accepted once, for a user who was told. As a routine update it
   needs either the RSU layout (D6, B5) or an explicit owner decision to accept the window, with
   the window made as short as B4 allows.
3. **Cores that follow the flash, not the download.** A core of the new generation does not load
   on the old flash, and the reverse. If the write is skipped or stops before the erase, the card
   must still work. So both generations' cores stay on the card until the running phase-1 is the
   new one, and Linux picks the set that matches it (the D2.9 guard compares the same hashes).
4. **One writer on the Linux side.** A helper that checks the image against the release's
   manifest (SHA-256, generation, board revision), writes it under another name and renames it
   last, so a half-copied file is never a request.
5. **The user is asked, and sees a picture.** A flash write is not a silent side effect of an
   update run. On an HPS-first board the Menu core can load before the write, so the "do not
   power off" picture can be on screen for it, which the first boot cannot do.
6. **The way back.** The saved `de25-qspi/saved-<crc32>.rpd` offered as a request restores the
   previous flash by the same route.

**D6b — Possible future state: generations in slots, and the card chooses.** *(Recorded
2026-12-03 as a goal, not a decision. It needs thorough testing and review before it is adopted.)*
Agilex 5 is a young family, so a new generation or two in the first years is to be expected
(D6a). On the RSU layout the flash holds several complete images in slots, each with its own
SDM firmware, phase-1 and SPL:

- an update writes the new generation into an empty slot and leaves the old one intact, so a
  power cut during it costs nothing;
- at boot, U-Boot reads which generation the card's Menu core is built for and, if the board
  started on another, asks the SDM to reload from the right slot (`sdmflash reconfig <slot
  offset>`, the documented use of that command);
- so a board keeps booting, with a picture, after a partial or failed update run, and an old card
  still works on an updated board.

*The owner's concern, which stands:* this puts new moving parts in the path every boot depends
on, early in the port, and it may be brittle in ways not yet seen. It is adopted only if it
proves simple and solid on the bench. What the review must cover, at least:

- gates B5 (an RSU image builds for 16 MB and Altera's SPL boots from it), B8 (the reload, here
  with a slot offset) and B9 (a slot written on a board already updated);
- a reload loop: the slot choice must not be able to restart the board forever, so it needs the
  same kind of guard as `de25-boot/core-trying`;
- a damaged slot or pointer table, and what the SDM's own fallback to the factory image shows
  the user;
- a card built for a generation the board does not hold;
- the time the extra reload adds to a boot;
- the cost of building and redistributing our own flash image, in place of Altera's stock one
  (B2b, B7).

If it is adopted, the cheapest moment is the first public release: a board whose first-boot
write already lays down the slot layout has one risky write in its life. A board flashed with
today's standard layout needs a second in-place rewrite to get there.

**Who runs this today.** *(Owner, 2026-12-03.)* The port is early in testing and far from a
public release. Anyone writing a DE25 card now is expected to be able to do the full JTAG
recovery ([`../user/de25-recovery.md`](../user/de25-recovery.md)). Until a public release, the
flash layout and the update process may change freely, with no migration promised for boards
flashed by a test card.

## 3. Consequences

- **The QSPI becomes a versioned artifact,** with its own version, release notes and support
  question ("which `.jic` is on this board?"). The phase-1/core pairing check of D2.9 item 2 is
  mandatory, not optional.
- **The installer gains a flash writer and its tests.** Like the DE10 installer, it needs a
  power-cut harness, here around the QSPI window.
- **ItsAlive on the factory design is not pursued,** because the board offers no route to the
  ADV7513 without our fabric (§1). *(2026-12-02: nor after the flash; U-Boot's Menu load gives the picture.)*
- **Nothing we ship touches fuses or keys.** No installer, tool or script sends a fuse, key or
  owner-root-key command to the SDM, and no image is signed or encrypted. A partly written flash
  is recoverable over JTAG; a programmed fuse is not, and a locked board would also add duties
  under the GPL-3 our HDL carries.
- **ADR 0029 D4's guards stay** until D4 here is implemented: the UBI-env line, and a DTS with no
  writable QSPI node. Implementing D4 replaces the DTS guard with one named writer, so the
  UBI-env guard still applies.

## 4. Bench gates (in order)

| # | Gate | Decides |
|---|---|---|
| B0 | The two-stage card (hidden `0x1c` p1, first-boot install) boots on the **factory** QSPI. This runs before any reflash, because after one the bench no longer runs the factory SPL | Posture-1 card layout; ADR 0029 D4's last check |
| B1 | The secure-boot fuse status (owner root key hash) | That an unsigned image is accepted on this board |
| B2 | #318's posture-2 plan: an HPS-first image with the GHRD SPL; `u-boot.itb` still loads; T1 at the U-Boot prompt; T3 from Linux (one load, then twenty, then a truncated RBF); plus about 10 warm reboots, each followed by an LW-bridge read, with a settle after each load | D1, D2 |
| B2b | *(added 2026-11-28)* The HPS IO hash holds across separate compiles: (1) the unmodified base reproduces the published hash; (2) the base plus `de25_hdmi`, and a design with clearly different fabric, keep it and load over one phase-1 | D1's premise that cores can be built independently ([ADR 0036](0036-de25-scope-and-base-generations.md) D3) |
| B3 | Linux writes QSPI on our kernel. The SDM does not stream flash data: `QSPI_OPEN` (mailbox command 50) hands the Cadence QSPI controller to the HPS, Linux drives the flash with the mainline `cadence-quadspi` driver, and `QSPI_CLOSE` (51) hands it back (§5). That needs a small carried client of `stratix10-svc`, under ADR 0029's vendor-patch bar, plus the controller node and `CONFIG_SPI_CADENCE_QUADSPI`, enabled only together with that client. Measure the write time too. *2026-11-28:* three accounts of the handover disagree and B3 must reconcile them: this row names `QSPI_OPEN` and `QSPI_CLOSE`; #318's trace adds `QSPI_DIRECT` (59); [`de25-reference-implementation.md`](../de25-reference-implementation.md) §3 records the direct controller path hanging and a chip-select re-assert before every write. An alternative to the carried client, to weigh: U-Boot does the handover for the installer boot only and enables the controller node for Linux, as Altera's environment does (`linux_qspi_enable`); no kernel carry, but U-Boot's QSPI audit is relaxed for that boot | Whether D4 is possible at all, and how long its window is |
| B4 | The time to erase, write and verify the phase-1 sectors. *2026-11-28:* and the write order: the standard and RSU layouts from `quartus_pfg`'s map files, which regions can be written into blank flash first, and the measured window in which a cut needs JTAG. Timing runs first on scratch data in the blank region above the image, which touches no boot data. *2026-12-01:* the order must cover the four SDM firmware sections, at `0x0`–`0x1E8FFF` on the factory image, not only the phase-1. Whether the SDM can start from one good section while the others are rewritten ("Max 4" upgrade slots) is part of this gate. After a power cycle, the running firmware version (`INTEL_SIP_SMC_FIRMWARE_VERSION`, [`de25-fpga-reconfig.md`](../de25-fpga-reconfig.md) §12) confirms the write took | The size of D4's window |
| B5 | Whether an RSU layout fits 16 MB and builds, with two slots | D6: later updates, and a second base generation |
| B6 | Our mainline SPL in the image. *2026-11-28:* before the first public `.jic` (D3); re-run B0's checks against it | D3 step 2 |
| B7 | The redistribution terms for a built `.jic`: Altera's SDM firmware, and Terasic's compiled GHRD, whose HDL headers forbid duplication outside Terasic boards. The repo carried only our own HDL, and since 2026-12-02 none ([`de25-base-image.md`](../de25-base-image.md)) | What D5 may ship, and what a release may attach |
| B8 | *(added 2026-11-28)* The reset after the write. On the factory image, rewrite the flash, then `reboot`: which firmware, phase-1 and SPL run afterwards, and does the boot core load? Then the same after a power cycle. *2026-12-03:* and whether the SDM will reload the whole chip from the flash on request (`sdmflash reconfig`), before and after the write; steps below | Whether D4 ends in a reboot, in a reload through the SDM, or asks the user for a power cycle |
| B9 | *(added 2026-12-03)* A second write, on a board already updated. With JTAG at hand: put the saved factory copy (`de25-qspi/saved-<crc32>.rpd`) on p1 as the request and boot. Does `sdmflash` read and write a flash the HPS owns, does the board come back on the factory image, and does the generation's request then take it forward again | D6a item 1: whether later flash updates can use this route at all. It is also the no-PC way back to factory |

**B8 in order** *(added 2026-12-03)*. The aim is a first boot the user only waits through: no
"unplug now", so no judgement about when pulling the power is safe. A plain reset is not expected
to be enough, because it restarts only the HPS (D4). What restarts the SDM is a full
reconfiguration, and besides power-on, JTAG and the nCONFIG pin, the SDM has one mailbox command
for it: `RSU_IMAGE_UPDATE` (0x5C), which takes the flash offset of an image. Altera documents it
for the RSU layout, where it resets and wipes the FPGA and the HPS and loads the named image,
"similar to a power-on reset" **[S]**. Whether it works on a standard image, as the factory's and
Altera's 26.3 both are, is **[U]**. U-Boot has it as `sdmflash reconfig <flash offset>`, and the
`smc` command is compiled in for the readings. All of it runs at the U-Boot prompt, with JTAG at
hand, and none of it writes the flash.

| Step | When | Do | Record |
|---|---|---|---|
| B8.1 | factory flash, before any write | `smc 0xC200001F` (firmware version), `smc 0xC200000B` (RSU status) | the four result words of each: the baseline |
| B8.2 | factory flash, before any write | `sdmflash reconfig 0` | the two status values it prints; whether the board restarts as from power-on (the SPL banner again, the fabric wiped and reloaded). This answers "does a standard image accept the command" with nothing at stake |
| B8.3 | after the write, before any reset | B8.1 again, then `reset` | which SPL banner, which firmware version, whether a core loads. This is the original B8 |
| B8.4 | after a second write on the factory flash (restore over JTAG first) | `sdmflash reconfig 0` | as B8.2, then B8.1: the new firmware and the new SPL must both be running, and the Menu core must load |
| B8.5 | if B8.4 passes | repeat B8.4's write and reload, 10 times | every one must come up on the new image |
| B8.6 | after a power cycle | B8.1, a core load | the reference all the above are compared with |

- A standard image starts at flash offset 0, where its SDM firmware is, so 0 is the offset to
  try. TF-A's own route to the command (`smc 0xC200000C <offset>`, then `reset`) cannot send 0:
  BL31 reads 0 as "no reload asked for". That is why `sdmflash` sends the mailbox command itself.
- **`de25-qspi/flash.scr` already ends in `sdmflash reconfig 0`,** after the verify *(owner
  decision 2026-12-03, ahead of the gate, so the first card on the owner's board tests the whole
  intended path)*. The command returns only when the SDM did not act, so the script then falls
  back to the steady LED and the power-cycle message. A card's first boot is therefore a B8.4
  run; B8.2 and B8.3 need the prompt before the write, which means a card without the request
  file. **If B8.5 passes,** the user page loses its "unplug" step. If the reload is accepted but
  the board comes up wrong, the line comes out of the script again.
- **If the SDM refuses, or the board hangs:** the flash is already written and verified, so a
  power cycle recovers and the plan stays as it is. The next thing to read is the schematic, for
  whether anything the HPS can drive reaches nCONFIG.
- A hang after B8.2 or B8.4 with the flash intact is a power cycle, not a JTAG recovery. Keep
  JTAG at hand anyway: these are the first runs of a command nobody has sent on this board.

If B3 fails, D4 falls back to a one-time PC flash over JTAG, as the public port does, and D5's
guide becomes the install step instead of the recovery step. That is the only case in which
users are asked to use JTAG to install (ADR 0036 D4).

## 5. Bench results

*#318, 2026-11-26.* The tester's own builds: Quartus 25.1.1 Build 125, Terasic System CD GHRD, the
GHRD's own SPL. Logs are on the bench, not in this repo.

| Gate | Result |
|---|---|
| B0 | **Pass (a)–(c).** On the untouched factory QSPI, master `20025ad`'s card boots. The factory SPL (`2025.01-gd0f8813fd6bf`) loads `u-boot.itb` from the hidden `0x1c` p1 as is. The installer runs and reboots exactly once. The second boot has `/media/fat` = the exFAT `MiSTer_Data`. (d), the Windows view, is not run: there is no Windows host on the bench |
| — | **The factory image is FPGA-first** (`HPS configuration order: HPS_AFTER_INIT_DONE`; `pfg -o hps=1` refuses it). The HDMI is dark under it: the monitor sees the hot-plug signal but no picture |
| B2 | **Pass.** An HPS-first pair from one `.sof`: phase-1 `hps.rbf` 847,872 B, `core.rbf` 1,581,056 B, the same HPS IO hash in both (`EA2C2695…`). Three clean default builds reproduced the factory hashes, so 25.1.1 Build 125 is deterministic on that bench. **T1:** `fpga load` at the U-Boot prompt says "FPGA reconfiguration OK!", the first runtime core load on a DE25. **T3:** a bench-only module calling `fpga_mgr_load()` loaded 20 cores in a row in one session, then one after each of 10 warm reboots, with every LW-bridge read stable and no SError |
| B2 note | `S2F/LWS2F bridge enable: Timeout hdskack` (from BL31) appears on **the first load after a warm reset**, when that load reconfigures a fabric that survived the reset. *2026-12-01, refined:* later loads in the same session are clean. A cold boot's load is clean too. T3's warm loop showed it every time only because each of its loads followed a reboot. Every such load still reached "operating" with working bridges. Record it; do not paper over it. Bench total: 30 loads (20 + 10), not 32 |
| Loader | **Pass** *(2026-12-01, card `de25-test-20261128`)*. `de25-fpga-load`, 1,581,056 B core. Cold load: `rc=0`, 2180 ms, clean. First load after a warm reboot: `rc=0`, 2791 ms, with the `hdskack` lines. Four more loads: `rc=0`, 2106 ms each, clean. The state goes `unknown → firmware request → write init → write complete → operating`, and the LEDs ran after each load. `nosuch.rbf`: `-ENOENT`, synchronous, state `firmware request error`, fabric untouched; the next valid load returns it to `operating` |
| SDM firmware | **A core is refused when the SDM firmware differs from its Quartus version, even with a matching HPS IO hash** *(2026-12-01)*. The board had been reflashed with the 26.3.0 Programmer. Then 25.1.1 cores failed with `0xf0010056`, "Bitstream Section Compatibility Update Error". Reflashing the same `.jic` with the 25.1.1 Programmer fixed it. The tester's account is that the Programmer writes its own SDM firmware; their readbacks matched the `.jic` in the phase-1 payload only. Through Linux, the refused load **hung the service layer**: `timeout waiting for svc layer buffers`, then a permanent D-state in `kthread_stop`. See [`de25-fpga-reconfig.md`](../de25-fpga-reconfig.md) §12 |
| B2b | **Test 1 passes** *(2026-11-28, our build host)*. Altera's baseline at tag `QPDS26.3_REL_BASELINE_PR`, unmodified, compiled with Quartus 26.3.0 Build 114, gives HPS IO hash `DF9589F2…` and IO hash `9E82C9A1…`, identical to Altera's published `ghrd.core.rbf` ([`de25-quartus.md`](../de25-quartus.md) §5). **Test 2, partly** *(2026-11-30)*: a host framework's first core, its own fabric on the same baseline and Quartus build, keeps `DF9589F2…` at the same file offset. Owed: the baseline plus `de25_hdmi`, and a load over one phase-1 on a board |
| B3 | **Desk result.** Reading the flash from Linux works as `QSPI_OPEN` → `cadence-quadspi` → `QSPI_CLOSE` (as U-Boot's `mailbox_s10.c` does). Never enable the controller without the handover: the SDM and the HPS must not both drive the flash. The factory image sets "QSPI ownership after HPS bring up: SDM", so the handover is required, not optional |
| D2 note | **An HPS-first image configures no fabric at power-on** *(2026-11-27, corrects the 2026-11-26 report)*. A cold boot leaves the fabric empty, LEDs dark, even with a core in QSPI; only an explicit `fpga load` (U-Boot or Linux) configures it. **A warm reboot keeps the loaded fabric**, and a power cycle clears it. That is also the `hdskack` latch's mechanism: every load after a warm reset reconfigures a live fabric |
| B5 | **Fits by size** *(2026-11-27)*. The factory image ends at `0x3450a1`, about 3.3 MiB of 16 MiB, and everything above is `0xFF`. Its layout is four 420 KiB firmware sections (CMF 1–4, Altera-signed, "Support firmware upgrade: TRUE (Max 4)", not identical copies) at byte offsets `0x0`/`0x80000`/`0x100000`/`0x180000`, plus a 1.3 MiB configuration payload at `0x200000`. (`quartus_pfg -i` prints the four sections at `0x0`/`0x40000`/`0x80000`/`0xC0000`; those are its own section offsets, not byte addresses in the flash.) That leaves about 12.7 MiB. It is a standard layout, not an RSU one, so RSU cannot protect the write that replaces it (D6). Not yet shown: that `quartus_pfg` builds an RSU layout from a factory `.sof` we rebuild (whose hashes match the factory's, per B2) plus our HPS-first image, and that the SPL handles it (B6) |

**The runtime loader is still open.** Mainline has no sysfs trigger for `fpga_mgr_load()`.
The bench module is option (b) of [`de25-fpga-reconfig.md`](../de25-fpga-reconfig.md) §3.2, and is
a bench artifact, not our loader. *2026-11-27:* ours is packaged as `package/de25-fpga-load`.
*2026-12-01:* it passed on #318's bench (the "Loader" row above); its pairing check is still open
([`de25-nano-tasks.md`](../de25-nano-tasks.md) D2.11).
