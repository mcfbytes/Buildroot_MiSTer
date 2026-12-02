# DE25-Nano: the fabric interface for a host program

**What this is.** Everything a MiSTer-style host program (a Main, a test tool) needs to load
cores into the DE25-Nano's fabric and talk to them, in one place. It states what is measured,
what is planned and what is still open, and links to the detailed records instead of repeating
them. **Status 2026-11-28.**

**Evidence tags:** **[V]** verified on DE25 hardware (#318's bench unless noted); **[S]**
verified in simulation or by building; **[P]** planned, not built; **[U]** unknown.

## 1. The model in one paragraph

Agilex 5 boots from its QSPI flash, never from the SD card. The flash holds an **HPS-first
phase-1**: the I/O and processor setup plus the SPL, and no fabric logic. Every fabric design
is a separate **`core.rbf`**, and the SDM accepts one only if it carries the **same HPS IO
hash** as the phase-1. That hash depends on the base design **and the Quartus version**. At
power-on the fabric is empty. U-Boot loads a boot core, and Linux replaces it with any other
core at runtime, as often as needed. A warm reboot keeps whatever core is loaded; a power cycle
clears it. Records: [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) §5,
[`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12.

## 2. Which cores load

| Phase-1 in the flash | What loads at runtime |
|---|---|
| Terasic's factory image (FPGA-first, every board as shipped) | **nothing**: a full image is refused (`0xf0040000`), and no HPS-first core matches its hash **[V]** |
| An HPS-first image (ours, or Altera's public `ghrd.hps.jic`) | a `core.rbf` with the **same HPS IO hash** **[V, for cores split from the same compile as the phase-1]**. That a *separately compiled* core on the same base design and Quartus build keeps the hash is **[U]**: hash test 1 passed at the desk on 2026-11-28, test 2 is not run ([`de25-quartus.md`](de25-quartus.md) §5) |

So every core a host program offers must be built against one pinned base, a **base generation**
([ADR 0036](decisions/0036-de25-scope-and-base-generations.md) D3). A core built
against another base is refused by the SDM. A host program should check the pairing before
asking (§4), so the user sees "built for a different base image", not a bare SDM status.

## 3. Loading a core from Linux

The image ships `de25-fpga-load`, a small kernel module **[S: built, not yet run on a board]**:

```
lsmod | grep de25_fpga_load                            # loaded at boot (modules-load.d)
cp menu.core.rbf /run/fpga/                            # the staging directory; bare names only
echo menu.core.rbf > /sys/class/misc/de25-fpga-load/load
cat /sys/class/fpga_manager/fpga0/state                # "operating" after success
```

- **Loaded at boot** by `S11modules` from `/etc/modules-load.d/de25-fpga-load.conf`. Loading it
  only registers the trigger; it finds the FPGA manager at the first write, and touches neither
  the fabric nor the SDM until then. A host checks that the trigger exists.
- **Staging: `/run/fpga`.** At boot, `/etc/init.d/S12fpga-stage` creates it (tmpfs, `root:root`,
  0755) and points the kernel's firmware path (`/sys/module/firmware_class/parameters/path`) at
  it, so a staged core costs RAM, not SD-card writes. The kernel searches that path **before**
  `/lib/firmware` for every driver's firmware, so it must never be a world- or group-writable
  directory: a planted file named like a Wi-Fi blob would be loaded. Name staged files
  `<name>.core.rbf`, which no driver's firmware uses, and leave the path alone; a host program
  only writes files into the directory. `/lib/firmware` still works (the read-only root).

- **The write is synchronous.** It returns when the SDM reports done, with the load's error if
  any: `-EINVAL` for a bad name, `-EBUSY` while another load runs, `-ENODEV` without an FPGA
  manager, and the FPGA manager's code for an SDM refusal. It waits up to 30 s.
- **`generation`** (read-only, next to `load`) reads `<16 hex digits>-<n>`. The hex part is
  random per module load; `n` counts loads that reached the fabric, and moves before the
  fabric is touched (a rejected name or a busy manager leaves it alone). A host that records
  it with its own state, for example in a crash-recovery marker, can tell later whether anyone
  has loaded a core since: a different value means the fabric may hold someone else's core.
- **The module cannot be unloaded** (it has no exit handler), so the nonce and both counts span
  the whole boot. Which core manifest applies is [ADR 0036](decisions/0036-de25-scope-and-base-generations.md) §7.
- **`completed`** (read-only) has the same form and moves when `fpga_mgr_load()` returns,
  success or failure. While `generation` and `completed` differ a load is in flight; once they
  are equal, `fpga_manager/fpga0/state` is final for the last load.
- **After a load, BL31 re-enables the bridges with handshakes the fabric answers**
  (`fpgahsack`, the F2SDRAM flush ack). Each waits up to 300 ms, prints `… Timeout` on failure
  and carries on; nothing fails the load. A core that cannot answer them, for example because
  the logic that acks is clocked by a clock not yet running, costs a second or so of timeouts
  and leaves that bridge in an untested state. Answer the handshakes combinationally, or from a
  clock that runs from user-mode entry, as Altera's baseline does with its loop-back.
- **dmesg** gets one line per load: `<name>: loaded in N ms`, or `load failed (err)`.
- **Time:** about 2.1 s for a 1.58 MB core, start to "operating", through the same kernel path
  **[V: the bench's equivalent module]**.
- **Root only.** Source: `package/de25-fpga-load/src/de25-fpga-load.c`.
- **Open:** the name must be a bare file in the firmware path, and cores will live in folders
  on the exFAT volume, so a host copies the core into `/run/fpga` first. The interface a host needs (the bitstream as written data, or a path) is
  to be decided before a host is written against this one (D2.11).

## 4. Rules around a load

| Rule | Why | Tag |
|---|---|---|
| **Never touch a bridge window while the fabric is empty or being loaded.** That includes every `/dev/mister/*` map into the LW or H2F windows | a read of an unconfigured fabric is a fatal asynchronous SError | [V on the public DE25 port; standing rule] |
| **Stop all HPS→fabric traffic before a load, and stop the fabric's own DDR masters before a load or a reboot.** For the base design's framebuffer: write `CTRL` 0, wait for `STATUS` bit 2 (idle). Do not rely on reconfiguration to stop a master | a load turns the F2SDRAM bridge off with no drain, and a warm reboot keeps the fabric running while the HPS resets DDR; a burst abandoned mid-flight may hang the HPS until a power cycle | [P: never tried with a master active; the full quiesce contract is open, D2.11] |
| **After a failed or refused load, treat the bridges as off** until a later load succeeds | the secure firmware re-enables the bridges only after a successful *full* load; a bridge access before then is an SError. U-Boot's `fpga load` asks for a partial one, so U-Boot must run `bridge enable` itself (`de25-uboot.md` §15) | [S: from the firmware source] |
| **Settle after a load before the first bridge access** | the public DE25 port needed about 3 s before and 5 s after; our bench saw no failure with a plain settle, and the figures for our image are not measured | [U for our image] |
| **Check the HPS IO hash and the SDM firmware version before loading** | the SDM refuses a mismatched core. A core refused for an SDM firmware mismatch (`0xf0010056`) hung the kernel's service layer for good, with no errno | [P: D2.9 item 2, D2.11; the hang V on #318's bench] |
| **Expect `S2F/LWS2F bridge enable: Timeout hdskack` from BL31 on the first load after a warm reboot** | that load reconfigures a fabric that survived the HPS reset. Later loads in the same session, and a cold boot's, are clean. Every such load reached "operating" in 30 bench loads and the loader run | [V], to be explained |
| **`firmware request error` is not a stuck fabric** | a name the loader cannot find returns `-ENOENT` and leaves the manager in that state. The fabric is untouched, and the next valid load returns it to "operating" | [V 2026-12-01] |
| **One writer.** Only one program loads cores and owns the bridges at a time | two writers on the same registers corrupt each other | standing rule |

## 5. Address map (HPS side)

| Window | Base | Size | Linux | Notes |
|---|---|---|---|---|
| LW bridge (LWH2F) | `0x2000_0000` | 2 MiB described | `/dev/mister/lw-bridge` | the fabric's register space; Altera's baseline puts its peripherals here **[V: the bench's reads]** |
| H2F bridge | `0x4000_0000` | 1 GiB described | `/dev/mister/h2f-bridge` | the windows above 4 GiB are not described |
| HPS DDR | `0x8000_0000` | 1 GiB | Linux below `mem=479M` | the reserved tiles above it: [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7 |
| Scaler scratch | `0x9E00_0000` | 32 MiB tile | `/dev/mister/scaler` | written by a fabric scaler; the HPS only reads it |
| Framebuffer | `0xA000_0000` (image at `+0x1000`) | 32 MiB tile | `/dev/fb0` (`MiSTer_fb`) | §6 |
| Fabric DDR aperture | `0xA000_0000` | 512 MiB | `/dev/mister/ddr-aperture` | core DDRAM; a core's DE10 address plus `0x8000_0000` |
| OCRAM | `0x0` | 508 KiB | `/dev/mister/ocram` | boot stages only; nothing at runtime |

This is the host's view. The one full table (every reserved tile, UIO names, mapping rules) is
[`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §5 and §7; other documents link
there and do not repeat it. Agilex 5 has no
Cyclone V-style GPO/GPI registers in the HPS FPGA manager. A DE25 base design must provide
them as fabric registers behind the LW bridge **[P: not designed]**.

## 6. Video

A core with video carries the scan-out block at LW `0x1_2000` (CPU `0x2001_2000`). It drives
HDMI at a fixed 1080p60 and sets up the ADV7513 itself, about 200 ms after the host releases the
fabric. It shows the core's own picture until software sets `CTRL`, then scans out a linear
XRGB8888 framebuffer in HPS DDR over the F2SDRAM port, scaled by the largest whole factor up to
4× that fits and centred on black **[S: from our first RTL of the block, simulated only;
unconfirmed for the Menu core's block]**.

**Register map** (word offsets from the block's base):

| Word | Name | Access | Reset | Meaning |
|---|---|---|---|---|
| 0 | `MAGIC` | RO | `0xDE25FB5A` | identifies the block |
| 1 | `VERSION` | RO | `3` | 2: byte enables, `STATUS` bits 1, 7, 8; 3: bits 2 and 3 |
| 2 | `CTRL` | RW | `0` | bit 0: show the framebuffer, else the bitstream's own picture |
| 3 | `BASE_LO` | RW | `0xA0001000` | framebuffer address bits 31:8; bits 7:0 read as 0 (256-byte aligned) |
| 4 | `BASE_HI` | RW | `0` | address bits 39:32 |
| 5 | `WIDTH` | RW | `640` | pixels, 1–1920 |
| 6 | `HEIGHT` | RW | `480` | lines, 1–1080 |
| 7 | `STRIDE` | RW | `2560` | bytes per line; bits 7:0 read as 0. Must be ≥ `WIDTH`×4 |
| 8 | `HDMI_CTL` | RW | `0x60` | bit 16: re-run the ADV7513 init |
| 9 | `STATUS` | RO, W1C bits 1:0 | | 31:16 frame count; 8 ADV7513 init NACKed; 7 ADV7513 init done; 6:4 scale in use; 3 settings accepted (the reader is fetching); 2 idle (off at the last frame boundary and no fetch running); 1 sticky read error; 0 sticky underrun |
| 10 | `HDMI_ST` | RO | | the ADV7513 side's state |
| 11–15 | — | — | `0` | read as 0; writes are ignored |

**The contract** (owner, 2026-11-28; [ADR 0036](decisions/0036-de25-scope-and-base-generations.md)
§5 item 1). Every bitstream with video presents this block at this offset with these rules:

- `BASE` is a CPU physical address. XRGB8888 only (byte 0 blue, byte 2 red).
- The registers latch at a frame boundary, so a `BASE` write is a tear-free flip.
- An invalid setting shows black, not garbage. Invalid means a zero size, a size over 1080p, a
  stride under `WIDTH`×4, or a region (`BASE` to `BASE` + `HEIGHT`×`STRIDE` + 256) outside HPS DDR.
  The last burst of a row may read up to 252 B past the row's last pixel, so the region must stay
  readable for 256 B past each row. `STATUS` bit 3 tells an accepted setting from a rejected one.
- The block may answer only after its host has released the fabric. A tool that draws without
  the host (U-Boot's splash, an installer) checks `MAGIC`, writes the mode, then sets `CTRL`.
- The reset values are `MiSTer_fb`'s defaults (its region's `+0x1000`, 640×480, stride rounded up
  to 256 B), so the driver's default mode shows correctly once `CTRL` is set. Another mode is two
  writes that must agree: `/sys/module/MiSTer_fb/parameters/mode` (`format rb width height
  stride`) and these registers.

**Rules for software.**

- **Change a mode with `CTRL` 0:** write `CTRL` 0, then the settings, then `CTRL` 1. A frame
  boundary between two of the writes would otherwise show one frame of a half-written mode.
- **Stop the reader before a core load or a reboot:** write `CTRL` 0 and wait for `STATUS` bit 2
  (idle), at most two frames (34 ms). A load turns the F2SDRAM bridge off with no drain, and a
  warm reboot keeps the fabric running while the HPS resets DDR; an abandoned burst may hang the
  HPS until a power cycle. Neither has been tried with the reader running.

**The LW map a host program's shell uses** (agreed 2026-11-28; from its design, not yet compiled):
`0x1_0000`–`0x1_0FFF` its shell page (ID, status, control, a bridge-clock tick counter at
`0x1_0018`), `0x1_1000`–`0x1_1FFF` kept for its growth, `0x1_2000`–`0x1_2FFF` the framebuffer
block, `0x4_0000`–`0xB_FFFF` a core directory. Every LW address answers OKAY; nothing outside
the shell page answers with data until the host releases the core. A base design keeps
`0x1_0000` answering too, so a host can probe after any load. The HDMI transmitter is reachable
only through the fabric, so nothing can show a picture before a core with this block is loaded.

**One video contract** (owner, 2026-11-28; [ADR 0036](decisions/0036-de25-scope-and-base-generations.md)
§5 item 1): the scan-out block above, at LW `0x1_2000` in every core with video. The public
DE25 port's `fbcfg` word (LW `0x1_0200`) is not adopted; that port's own
bitstreams keep theirs. On a core whose host releases the fabric explicitly, identify the shell
and release it before touching the block.

## 7. Flash ownership and updates

| Phase-1 | QSPI after boot | Consequence |
|---|---|---|
| Terasic factory | SDM-owned | Linux can reach the flash only through the SDM's `QSPI_OPEN`/`QSPI_CLOSE` handover |
| Altera's baseline (and ours, if built from it) | HPS-owned (`QSPI_OWNERSHIP HPS`) | Linux can drive the flash with mainline `cadence-quadspi`, as Altera's U-Boot sets up |

A host program should never write the flash. The first-boot installer is the one planned writer
([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) D4). It runs on a factory
board, so that write is made under the first row whatever our own image sets.

## 8. Open items a host program depends on

| Item | Where it is tracked |
|---|---|
| The quiesce and settle contract around a load | D2.11 in [`de25-nano-tasks.md`](de25-nano-tasks.md) |
| The HPS-IO-hash pairing check: a core's hash is 32 bytes at a per-generation offset (`0x6A374` for 26.3.0 Build 114, [`de25-quartus.md`](de25-quartus.md) §6); the running phase-1's comes from the generation manifest. A hash-mismatched load through this loader is untested. A load the SDM refused for its firmware version hung the service layer (ADR 0035 §5, "SDM firmware") | D2.9 item 2, D2.11; the owner's bench |
| GPO/GPI registers (the Cyclone V HPS-to-fabric control words) on Agilex 5 | not designed |
| A vsync interrupt line for the scan-out block | the core's shell; none yet |
| The `hdskack` messages after a warm reset | ADR 0035 §5 |
| The loader's interface for cores outside `/lib/firmware` | D2.11 |
| One video contract (§6) | ADR 0036 §5, D2.14 |
| Whether separately compiled cores keep the hash (hash test 2) | [`de25-quartus.md`](de25-quartus.md) §5 |
