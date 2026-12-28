# DE25-Nano: the fabric interface for a host program

**What this is.** Everything a MiSTer-style host program (a Main, a test tool) needs to load
cores into the DE25-Nano's fabric and talk to them. It links to the detailed records instead of
repeating them.

**Status, 2026-12-28.** The boot-time path (flash write, U-Boot core load, picture, Main on the DE25, TF-A v2.16)
has run on the owner's board since 2026-12-04, and Main loads cores at runtime there. Shells built
since 2026-12-15 use **route A**: the pixel clock follows the video mode (§6).

**Neighbours:** why cores load this way, with the log: [`de25-core-loading.md`](de25-core-loading.md). Porting a core:
[`de25-porting-lessons.md`](de25-porting-lessons.md). The shell's full register map is the framework's
[DE25.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md) and, for the pixel clock,
[DE25-VIDEO-INTERFACE.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-VIDEO-INTERFACE.md);
where this page and those differ on a register, those win.

**Evidence tags:** **[V]** verified on DE25 hardware (#318's bench unless noted); **[S]**
verified in simulation or by building; **[P]** planned, not built; **[U]** unknown; **[I]**
inferred.

## 1. The model in one paragraph

Agilex 5 boots from its QSPI flash, never from the SD card. The flash holds an **HPS-first
phase-1**: the I/O and processor setup plus the SPL, and no fabric logic. The card's first boot
writes Altera's stock 26.3 `ghrd.hps.jic` there ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md),
[`de25-uboot.md`](de25-uboot.md) §14). Every fabric design is a separate **core `.rbf`**, and
the SDM accepts one only if it carries the **same HPS IO hash** as the phase-1. That hash
depends on the base design **and the Quartus version**. At power-on the fabric is empty. On
every boot U-Boot loads the Menu core (`/media/fat/menu.rbf`) and releases it
([`de25-uboot.md`](de25-uboot.md) §15) **[V: owner's board, every boot since 2026-12-04]**; Linux can replace it with any other core at runtime, as
often as needed. A warm reboot keeps whatever core is loaded; a power cycle clears it. Records:
ADR 0035 §5, [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §12.

The prebuilt Main (`package/de25-main`) adopts the Menu core U-Boot loaded: it takes
over `RUN` and the scan-out, and moves `BASE` to `/dev/fb0` (§6) **[V: owner's board, since 2026-12-04]**. It reaches the fabric only
through `/dev/fb0` and the `/dev/mister` UIO nodes (§5), never `/dev/mem`.

## 2. Which cores load

| Phase-1 in the flash | What loads at runtime |
|---|---|
| Terasic's factory image (FPGA-first, every board as shipped, until the card's first boot rewrites it) | **nothing**: a full image is refused (`0xf0040000`), and no HPS-first core matches its hash **[V]** |
| An HPS-first image (ours: Altera's stock 26.3 `ghrd.hps.jic`; or another HPS-first build, such as the tester's 25.1.1 pair) | a core `.rbf` with the **same HPS IO hash** **[V, for cores split from the same compile as the phase-1]**. A separately compiled core on the same base design and Quartus build: hash test 1 passed 2026-11-28; test 2 passed in part (a framework core keeps the hash, 2026-11-30); the Menu core and every core in `package/de25-cores`, each compiled on its own, load over Altera's stock phase-1 on the owner's board **[V, since 2026-12-04]** ([`de25-quartus.md`](de25-quartus.md) §5) |

So every core a host program offers must be built against one pinned base, a **base generation**
([ADR 0036](decisions/0036-de25-scope-and-base-generations.md) D3). Generation 1:
Quartus Prime Pro 26.3.0 Build 114, Altera's `baseline-a55` tag `QPDS26.3_REL_BASELINE_PR`
(`8d88fc5`), HPS IO hash `DF9589F2122209AF6D453BEE8BA0DD18F3192FA556B0B6E245CD3CB1A8FE4B1F`.

A core built against another base is refused by the SDM. The SDM also refuses a core built for
a different SDM firmware version even when the hash matches (error `0xf0010056`, [V] #318
2026-12-01); the Quartus Programmer version used for JTAG flashing matters. A host program
should check the pairing before asking (§4), so the user sees "built for a different base
image", not a bare SDM status.

## 3. Loading a core from Linux

The image ships `de25-fpga-load`, a small kernel module (`package/de25-fpga-load`). It passed
#318's bench on 2026-12-01: a cold load, a load after a warm reboot, and a missing file
**[V]**, and Main has loaded every core through it on the owner's board since 2026-12-04 **[V]**. The module does not
check the pairing (§4); a host must (D2.11).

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
- **`completed`** (read-only) has the same form and moves when `fpga_mgr_load()` returns,
  success or failure. While `generation` and `completed` differ a load is in flight; once they
  are equal, `fpga_manager/fpga0/state` is final for the last load.
- **The module cannot be unloaded** (it has no exit handler), so the nonce and both counts span
  the whole boot. Which core manifest applies: [ADR 0036](decisions/0036-de25-scope-and-base-generations.md) §7.
- **After a load, BL31 re-enables the bridges with handshakes the fabric answers**
  (`fpgahsack`, the F2SDRAM flush ack). Each waits up to 300 ms, prints `… Timeout` on failure
  and carries on; nothing fails the load. A core that cannot answer them, for example because
  the logic that acks is clocked by a clock not yet running, costs a second or so of timeouts
  and leaves that bridge in an untested state. Answer the handshakes combinationally, or from a
  clock that runs from user-mode entry, as Altera's baseline does with its loop-back.
- **dmesg** gets one line per load: `<name>: loaded in N ms`, or `load failed (err)`.
- **Time:** about 2.1 s for a 1.58 MB core, start to "operating" **[V: the bench's equivalent
  module]**.
- **Root only.** Source: `package/de25-fpga-load/src/de25-fpga-load.c`.
- **A load the SDM refuses can hang the stratix10 service layer for good** instead of returning
  an error. Both kinds did on #318's bench **[V]**: an SDM firmware mismatch (`0xf0010056`), and
  an HPS IO hash mismatch (`timeout waiting for svc layer buffers`, 2026-12-02). Hence the
  pairing check before every load. Neither has been tried again since.
- **A busy SDM is retried.** Since 2026-12-23 (TF-A patch `0003`) BL31 asks up to four times, 100 ms apart, when the
  SDM refuses to start a configuration, and it refuses Linux's sensor requests while one runs. On the owner's board 58
  of 58 core loads passed with the sensors read without pause **[V]** ([`de25-core-loading.md`](de25-core-loading.md)
  §4.8). TF-A patch `0004` (2026-12-24) sends a core's first blocks together, so that the SDM does not run dry, and
  cancels a load that makes no progress. How Linux sees an SDM refusal with these patches has not been tried.
- **A window mapped by another process blocks a load.** If any other process has the LW or H2F window mapped, the
  write returns `-EBUSY` and names the process in the kernel log.
- **A bare name only.** The name must be a bare file in the firmware path, and cores live in folders on the exFAT
  volume, so a host copies the core into `/run/fpga` first. Main does.

## 4. Rules around a load

| Rule | Why | Tag |
|---|---|---|
| **Never touch a bridge window while the fabric is empty or being loaded.** That includes every `/dev/mister/*` map into the LW or H2F windows | a read of an unconfigured fabric is a fatal asynchronous SError | [V on the public DE25 port; standing rule] |
| **Stop all HPS→fabric traffic before a load, and stop the fabric's own DDR masters before a load or a reboot.** For the scan-out block: write `CTRL` 0, wait for `STATUS` bit 2 (idle). For Main's DDR master: the installer runs `boot-core quiesce`, and `/etc/init.d/S13fabric-quiesce` does it at shutdown. Do not rely on reconfiguration to stop a master | a load turns the F2SDRAM bridge off with no drain, and a warm reboot keeps the fabric running while the HPS resets DDR; a burst abandoned mid-flight may hang the HPS until a power cycle | Main stops its DDR master before every core load and reloads cores routinely **[V: owner's board]**. What an unquiesced load does has not been tried, and the full contract is open (D2.11) |
| **After a failed or refused load, treat the bridges as off** until a later load succeeds | the secure firmware re-enables the bridges only after a successful *full* load; a bridge access before then is an SError. U-Boot's `fpga load` asks for a partial one, so U-Boot runs `bridge enable` itself ([`de25-uboot.md`](de25-uboot.md) §15) | [S: from the firmware source] |
| **Settle after a load before the first bridge access** | the public DE25 port needed about 3 s before and 5 s after; our bench saw no failure with a plain settle, and the figures for our image are not measured | [U for our image] |
| **Check the HPS IO hash and the SDM firmware version before loading** | the SDM refuses a mismatched core, and a refusal hangs the kernel's service layer (§3) | [the hang V on #318's bench; U-Boot checks the hash at every boot, Main before a load by the framework's documentation (no refusal by Main shown on a board), the module does not (D2.11); nothing compares the SDM version] |
| **Expect `S2F/LWS2F bridge enable: Timeout hdskack` from BL31 on the first load after a warm reboot** | that load reconfigures a fabric that survived the HPS reset. Later loads in the same session, and a cold boot's, are clean. Every such load reached "operating" in 30 bench loads and the loader run | [V], to be explained |
| **`firmware request error` is not a stuck fabric** | a name the loader cannot find returns `-ENOENT` and leaves the manager in that state. The fabric is untouched, and the next valid load returns it to "operating" | [V 2026-12-01] |
| **One writer.** Only one program loads cores and owns the bridges at a time | two writers on the same registers corrupt each other | standing rule |

The 30 bench loads: one from U-Boot, 20 in a row from Linux, and one after each of 10 warm
reboots, with the tester's own 25.1.1 pair on an HPS-first flash **[V]**.

## 5. Address map (HPS side)

| Window | Base | Size | Linux | Notes |
|---|---|---|---|---|
| LW bridge (LWH2F) | `0x2000_0000` | 2 MiB described | `/dev/mister/lw-bridge` | the fabric's register space; Altera's baseline puts its peripherals here **[V: the bench's reads]** |
| H2F bridge | `0x4000_0000` | 1 GiB described | `/dev/mister/h2f-bridge` | the windows above 4 GiB are not described |
| HPS DDR | `0x8000_0000` | 1 GiB | Linux below `mem=479M` | the reserved tiles above it: [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7 |
| Scaler scratch | `0x9E00_0000` | 32 MiB tile | `/dev/mister/scaler` | written by a fabric scaler; the HPS only reads it |
| Framebuffer | `0xA000_0000` (image at `+0x1000`) | 32 MiB tile | `/dev/fb0` (`MiSTer_fb`) | §6 |
| Fabric DDR aperture | `0xA000_0000` | 512 MiB | `/dev/mister/ddr-aperture` | core DDRAM; a core's DE10 address plus `0x8000_0000`. Main uses it for its three 8 MiB slots |
| OCRAM | `0x0` | 504 KiB | `/dev/mister/ocram` | boot stages; BL31's page at `0x7e000` and the handoff page are excluded |
| Fabric LPDDR4B | `0x4000_0000` (H2F) | 1 GiB | `/dev/mister/h2f-bridge`; a write-combining node `/dev/mister/core-ram` is planned and not in the DTS | the fabric-side bank, a core's second DDR port (`DDRAM2`). The window answers with it only in a core built with `MISTER_DE25_DDRAM2_CPU`; §5.1 |

### 5.1 The fabric memory path (LPDDR4B) **[V: bench, 2026-12-06, a probe build of the Menu core]**

The board's second 1 GiB LPDDR4 bank (LPDDR4B) has its own memory controller in the fabric. The framework offers a
second core port on it, `DDRAM2`, for a core's own traffic. A core's `DDRAM` stays in HPS memory behind the aperture
above, with everything Main loads or reads. The released PSX (2026-12-07), N64 (2026-12-19) and Minimig (2026-12-21)
cores use it, and since 2026-12-25 3DO, CDi and X68000. A core may also be built so that Main reaches the fabric
memory through the H2F window, for things outside gameplay. Design, method and the full results are in
[`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md); what one read costs on either port is in
[`de25-ddr-latency.md`](de25-ddr-latency.md).

How every memory path compares with the DE10-Nano's, and what goes on which port, is in
[`de25-memory-interfaces.md`](de25-memory-interfaces.md).

| Measured | Figure | How it was measured |
|---|---|---|
| Calibration, every core load | **1.19 s** after user mode (3 loads), on top of the 2.1 s load | the probe's timer; our IP settings, without the read and write equalisation stages. With Terasic's settings (both on): 5.73 to 5.77 s over 21 loads. Without them, one hour under Linux memory load: 5,166 passes over 1 GiB, 0 errors |
| The fabric port itself | 3,175 MB/s write, 3,200 MB/s read, sequential | the probe's built-in test: the port's ceiling at 100 MHz × 256 bits |
| CPU through the H2F bridge, 16-byte accesses | **33 MB/s write, 17 MB/s read** | `/dev/mem`, which maps the window as **device memory**: one bridge transaction per 16 bytes. This is the **floor** |
| CPU through the H2F bridge, 8-byte accesses | 16.6 MB/s write, 8.7 MB/s read | same mapping; about 480 ns per write and 920 ns per read transaction, whatever the width |
| CPU through the planned write-combining node | writes estimated 75 to 110 MB/s; reads expected to stay about 17 MB/s | **not measured**: the node does not exist yet. The CPU merges writes, not reads |

Nothing else changed while the test ran: 886 passes over 1 GiB with Linux under memory load, 0
errors. Don't quote the `/dev/mem` figures as the path's ceiling for writes.

This is the host's view. The one full table (every reserved tile, UIO names, mapping rules) is
[`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §5 and §7; other documents link
there and do not repeat it. Agilex 5 has no Cyclone V-style GPO/GPI registers in the HPS FPGA
manager, so every core's shell provides them in its pair page **[V: Main drives them on the owner's board since
2026-12-04; the details below are from the shell's sources]**:

- **Shell gate first.** `FABRIC_CTRL` (LW `0x1_0014`) bit 0 is RELEASE: a store of 1 sets it, a
  store of 0 is ignored, and only a shell reset clears it. Until it is set, the core's LW window
  reads `0xDEADBEEF` and drops stores everywhere outside the pair page.
- **Then wait for `SHELL_STAT.released`** (LW `0x1_000C` bit 2), at least 100 ms, before the first mount or file.
  Since the framework of 2026-12-25 the bit rises only when the core's 40 ms start-up reset is over. Before, it rose
  at once, and a mount could fall into the reset and be lost: ZXNext did not find its boot card **[V: owner's board,
  2026-12-25]**.
- **GPO** at LW `0x1_0100` (CPU `0x2001_0100`). Bits 31:30 keep the DE10's reset combination:
  `01` asserts the core's reset; `10` releases it only on a transition from `00` (write `00`,
  then `10`, as the DE10 host does). The reset request powers up asserted, so the core stays in
  reset until a host does that; U-Boot never writes GPO, and on the DE25 Main does it after
  adopting the core. GPO stores are queued, at most 16 words not yet presented to the core;
  `PAIR_STAT` (LW `0x1_0114`) reports the level, an overflow flag (write 1 to clear) and a
  saturating overflow count.
- **GPI** at LW `0x1_0104`. With GPO bit 31 clear it reads the core magic `0x5CA623A4`; with it
  set it reads the core's status bits 30:0, bit 31 reading 0.

### 5.2 What travels over which link

A core on the DE10 talks to Main over one path, SPI words through the HPS's general-purpose registers. On this board the same
protocol runs over a register pair behind the LW bridge. This page calls it the serial link. Two faster paths take the bulk.

| Path | Carries | In |
|---|---|---|
| **LW window**: registers in the bridge | controllers and keyboards; in some cores event flags, which Main does not use yet | every core with `MISTER_LW_PAD` |
| **OCRAM mailbox**: rings in the HPS's on-chip memory, read by the fabric itself | OSD rows; file downloads (NES, SNES, Minimig and 48 of the 64 cores in MiSTer-de25-ports); disc sectors and memory-card blocks (PSX); disk blocks (Minimig) | per core, by macro |
| **Serial link** | core status and options, saves, small transfers, and everything a core has no other path for | every core |
| **HPS DDR** | ROMs with a fast load, savestates, surfaces Main draws | per core |

**Why.** Every word on the serial link is a store, a wait for the answer, and the same again. The bridge needs about 480
ns for
a store and 920 ns for a read. That was measured on the HPS-to-FPGA bridge, not on this one. From it a word costs about
2.8 µs, so
a 512-byte block takes about 0.7 ms with 16-bit words and 1.4 ms with 8-bit words **[calculated; never measured on the
link]**. In the mailbox the ARM side writes to memory and the fabric fetches it, so no word waits.

**Rules that follow for a core:**

- **The download gap.** The mailbox delivers words faster than SPI did, every 4 clocks by default. A core that needs
  longer loses words without an error. SNES loses one at 4 when a refresh is in the way, and uses 6; NES and Minimig
  use 5 **[simulated]**, and so do most of the other ports. `ioctl_wait` must rise within the gap less 3 clocks.
- **Data and status are not in order between two paths.** A status word on the serial link can overtake a sector in the
  mailbox. The host has to wait until the core's read index has passed the sector before it sends the status **[read in the
  source, and simulated for one CD core]**.
- **Hold a block request still.** `sd_lba`, `sd_blk_cnt` and the direction must not change between the rise of `sd_rd`
  or `sd_wr` and `sd_ack`. With the mailbox before 2026-12-24 a request that moved could wait for ever. The framework
  now sends such a request again **[simulated]**, but the rule stays: a disk request whose block count moves at the
  wrong moment can still hang **[read]**.
- The first kind of sector slot can only read. Slots for images that are written need the mount-slot form, which moves one
  block at a time.

**In the framework since 2026-12-24, not in use yet:** three more paths. None has been tried on a board.

| Path | What it is | Needs |
|---|---|---|
| serial port, `MISTER_DE25_UART` | a 16550-compatible port in the fabric, for a core's modem or MIDI. Built into 11 released ports, C64 and Atari ST among them ([DE25-UART.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-UART.md)) | a kernel part, not in this repository, and Main |
| disk lane, `MISTER_OCRAM_DISK` | whole tracks and multi-block transfers, up to 16 KB, through on-chip memory; the serial link stays as the fallback. In no build ([DE25-DISK.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-DISK.md)) | Main |
| saves over the disk lane | battery saves of console cores, so that regular checks for new save data leave the serial link | the disk lane, and cores that honour `ioctl_wait` during a save |

## 6. Video

A core with video carries the scan-out block at LW `0x1_2000` (CPU `0x2001_2000`). It drives
HDMI and sets up the ADV7513 itself, about 200 ms after the host releases the
fabric. After a load the output is 1080p60. On a route-A shell (`SHELL_CAPS` bit 7) Main then sets the pixel clock
for the chosen mode, up to 148.5 MHz: 720p60 and 1080p60 were read back locked on the board, 2026-12-16 **[V]**. On an
older shell it stays 1080p60, and Main (v0.7.7 and later) keeps to it. It shows the core's own picture until software sets `CTRL`, then scans out a linear
XRGB8888 framebuffer in HPS DDR. The Menu core's block (in the framework repository's
`sys/de25/`) implements this register map; its pixel path feeds the framebuffer through the
core's scaler, so a smaller framebuffer gets the largest aspect-preserving fit, which may be
fractional, centred: 640×480 shows as 1440×1080. The scaler's filter is off while the block
owns it; whether that gives nearest-neighbour is unverified. Main shows only 1920×1080
framebuffers today **[from the shell's sources; the 1080p case V on the owner's board]**.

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
| 8 | `HDMI_CTL` | RW | `0x60` | 7:0 the ADV7513's input clock delay; bit 16: re-run the ADV7513 init |
| 9 | `STATUS` | RO, W1C bits 1:0 | | 31:16 frame count; 9 fan controller NACKed; 8 ADV7513 init NACKed; 7 ADV7513 init done; 6:4 reserved, read as 0 on the Menu core; 3 settings accepted (the reader is fetching); 2 idle (off at the last frame boundary and no fetch running); 1 sticky read error (an AXI error, or a read outside the DDR window); 0 sticky underrun, which no build sets: the scaler has no underrun output, so a late fetch is not reported here |
| 10 | `HDMI_ST` | RO | | the ADV7513 side's state |
| 11–15 | — | — | `0` | read as 0; writes are ignored. A bench build made with `MISTER_DE25_PROBE` puts its clock meters here ([`de25-bench-methods.md`](de25-bench-methods.md) §3) |
| 16–19 | — | — | `0` | read as 0; writes are ignored. The same bench macro puts the scaler's read timing here ([`de25-bench-methods.md`](de25-bench-methods.md) §3.4) |

**The contract** ([ADR 0036](decisions/0036-de25-scope-and-base-generations.md) §5 item 1).
Every bitstream with video presents this block at this offset with these rules:

- `BASE` is a CPU physical address. XRGB8888 only (byte 0 blue, byte 2 red).
- The registers latch at a frame boundary, so a `BASE` write is a tear-free flip. The boundary is
  the rising edge of the HDMI vertical sync, where the frame count in `STATUS` also steps. The
  scaler takes the new base at the falling edge of that sync, five lines later at 1080p, so the
  frame after the boundary is read from the new buffer **[S: from the RTL]**. For a host that
  flips between two buffers: once the frame count has moved by one after the store, the old
  buffer is no longer read. Two stores of `BASE` inside one frame show only the second.
- An invalid setting shows black, not garbage. Invalid means a zero size, a size over 1080p, a
  stride under `WIDTH`×4, or a region (`BASE` to `BASE` + `HEIGHT`×`STRIDE` + 256) outside HPS DDR.
  The last burst of a row may read up to 252 B past the row's last pixel, so the region must stay
  readable for 256 B past each row. `STATUS` bit 3 tells an accepted setting from a rejected one.
- The block may answer only after its host has released the fabric. A tool that draws without
  the host (U-Boot's picture, an installer) checks `MAGIC`, writes the mode, then sets `CTRL`.
- The reset values are `MiSTer_fb`'s defaults (its region's `+0x1000`, 640×480, stride rounded up
  to 256 B), so the driver's default mode shows correctly once `CTRL` is set. Another mode is two
  writes that must agree: `/sys/module/MiSTer_fb/parameters/mode` (`format rb width height
  stride`) and these registers.

**Who sets what** **[V: owner's board, since 2026-12-04]**. U-Boot shows its boot or install picture
through the block at `0x2001_2000` with the framebuffer at `0xA100_0000`, at 1920×1080. The
prebuilt Main then moves `BASE` to `/dev/fb0` at `0xA000_1000`.

**Rules for software.**

- **Change a mode with `CTRL` 0:** write `CTRL` 0, then the settings, then `CTRL` 1. A frame
  boundary between two of the writes would otherwise show one frame of a half-written mode.
- **Stop the reader before a core load or a reboot:** write `CTRL` 0 and wait for `STATUS` bit 2
  (idle), at most two frames (34 ms). A load turns the F2SDRAM bridge off with no drain, and a
  warm reboot keeps the fabric running while the HPS resets DDR; an abandoned burst may hang the
  HPS until a power cycle. What happens without the stop has not been tried.

**How large a framebuffer the reader can fetch** **[V: bench, 2026-12-04, the Menu core]**. The
framebuffer is read through the core's scaler: 128-bit words at 100 MHz, in bursts whose length
is fixed when the core is built.

| Build | Burst | Measured | 1920×1080 at 60 Hz (498 MB/s) |
|---|---|---|---|
| the Menu core (`MENU_CORE` in its qsf) | 2048 B | bursts 128 clocks long, first word after at most 1.8 µs | clean: a 1-pixel test pattern is steady |
| a core without `MENU_CORE` (measured on the Menu core before its qsf set the macro) | 256 B | two bursts in flight, first word after about 1.5 µs: about 290 MB/s | too slow: the right end of each line arrives late |

- The symptom of a fetch that is too slow is a vertical bar of stale pixels near the right edge
  (x about 1880) and shimmer on 1-pixel patterns. It looks like an HDMI link fault and is not
  one: the ADV7513's clock-delay setting does not move it.
- `STATUS` bit 0 (underrun) did not report it.
- At 960×540 with the same stride, scaled 2× by the block, the 256 B build was steady. A host
  that draws over a core other than the Menu should therefore use a 960×540 framebuffer until
  the burst is raised.
- The Menu core was first built without `MENU_CORE` and showed exactly this; its qsf now sets it
  (release `de25-menu-20261204`). A larger burst for every core is a framework change that has
  not been tried.
- Over the PSX core, while that core produced no video at all (2026-12-04), a framebuffer did
  not show. The reading then was that the scaler had no input vertical sync. With the core's
  video running ([`de25-core-clocks.md`](de25-core-clocks.md)) a 960×540 framebuffer shows over
  it (2026-12-05).
- **Open: an occasional small tear over the PSX core** **[V: seen by the owner, 2026-12-05; cause
  not known]**. A 960×540 framebuffer over the PSX core showed an occasional small tear or
  flicker across the whole surface. Over the NES core it showed none. The PSX core is the only
  one whose own DDR port is busy (its video memory is in HPS DDR), and all three ports share one
  in-order queue into the HPS, so a late line fetch is the first suspect: 960×540 has a margin
  of about 2.2 with the port to itself. A late fetch shows stale pixels at the right end of a
  line; one longer than two output lines shifts the rest of that frame by a source line.
  Nothing in a release build reports it. The bench macro's words 16–19 measure it.
- **The scaler's bob deinterlacing also applies to a host framebuffer** **[S: from the RTL, not
  tried]**. While the core's video is interlaced and the core asks for bob (the PSX core's
  "Deinterlacing" option; weave is its default), the scaler reads the framebuffer's lines in
  bob's pattern, a different half of the rows in each field. This is upstream's behaviour.

**The shell and the LW map.** Every core carries a shell, and the Menu core's is the one U-Boot checks. Map **[from
the shell's design; the pages U-Boot and Main use are V]**: `0x1_0000`–`0x1_0FFF` its shell page (ID, status, control,
a bridge-clock tick counter at `0x1_0018`), `0x1_1000`–`0x1_1FFF` kept for its growth, `0x1_2000`–`0x1_2FFF` the
scan-out block, `0x1_3000`–`0x1_3FFF` the pixel-clock page (route A only), `0x1_5000`–`0x1_5FFF` a core's clock rates
and `0x1_8000`–`0x1_8FFF` the core's serial port (each only in a core built with it), `0x4_0000`–`0xB_FFFF` a core
directory. Every LW address answers OKAY; nothing outside the shell page answers with data until the host releases the
core. A base design keeps `0x1_0000` answering too, so a host can probe after any load.

`SHELL_CAPS` (LW `0x1_0008`) says what a shell has. Test the bit before using the feature:

| Bit | Meaning |
|---|---|
| 0 | the GPO/GPI pair |
| 1 | the DDR master |
| 2 | the scan-out block at `0x1_2000` |
| 3 | audio |
| 4 | the scan-out block's ADV7513 words |
| 5 | the fabric-side memory, `DDRAM2` |
| 6 | the CPU window to that memory |
| 7 | the pixel-clock page at `0x1_3000` (route A) |
| 8 | the Si5332 clock-chip support behind `vsync_adjust=2` |
| 9 | the clock-rate page at `0x1_5000` (`MISTER_DE25_RATES`); no released core has it |
| 10 | the serial port at `0x1_8000` (`MISTER_DE25_UART`). **Reads below offset `0x800` change its state**: a tool that dumps the window must skip them |
| 11 | the word SAVE_STAT, `0x1_0024` (shells since 2026-12-24) |

Two words of the shell page are newer than the first shells:

- **SAVE_STAT** (`0x1_0024`) says whether the core has written its save memory: bit 1 the core reports its writes, bit
  0 written since a store of 1 to that bit. NES and SNES report since their releases of 2026-12-25 and 26. A host that
  reads 2 need not fetch the save.
- **DDR_STAT** (`0x1_001C`) bits 31:19 and **CRAM_STAT** (`0x1_0020`) bits 14:3 say why a core did not start: PLL
  locks, recalibrations, the state of the fabric memory. They read 0 in shells before 2026-12-24. The bits are in
  [DE25.md, "When a core does not
  start"](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25.md#when-a-core-does-not-start).

U-Boot identifies the shell before it touches the block: magic `0x41355348`, generation
`0x10002`, capabilities with bits 0-4 set (`0x1F`; route-A shells also set bits 7 and 8), and a tick counter within 2 % of 50 MHz over 100 ms. It then
releases the shell with `FABRIC_CTRL` (`0x2001_0014`) and starts the DDR master with `RUN` 1
([`de25-uboot.md`](de25-uboot.md) §15; `board/mister/de25nano/de25-boot-core.cmd`) **[V: owner's
board, every boot since 2026-12-04]**. A host on any core whose shell must be released
explicitly does the same: identify the shell, release it, then use the block.

The HDMI transmitter is reachable only through the fabric, so nothing shows a picture before a
core with this block is loaded.

**One video contract:** the scan-out block above, at LW `0x1_2000` in every core with video.
The public DE25 port's `fbcfg` word (LW `0x1_0200`) is not used; that port's own bitstreams
keep theirs.

## 7. Flash ownership and updates

| Phase-1 | QSPI after boot | Consequence |
|---|---|---|
| Terasic factory | SDM-owned | Linux can reach the flash only through the SDM's `QSPI_OPEN`/`QSPI_CLOSE` handover |
| Altera's baseline (what the first boot writes) | HPS-owned (`QSPI_OWNERSHIP HPS`) | Linux can drive the flash with mainline `cadence-quadspi`, as Altera's U-Boot sets up |

A host program never writes the flash. The one writer is U-Boot on the card's first boot
(`de25-qspi/flash.scr`, `sdmflash`), which runs on a factory board, so it writes under the first
row. It saves the old flash to the card first ([`de25-uboot.md`](de25-uboot.md) §14,
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) D4). There is no Linux-side
QSPI handover. Once generation 1 is in, the SDM refuses `QSPI_OPEN` (`0x81`), so that writer cannot
write the flash again; U-Boot only reads it, with `qspiread` **[V, owner's board, 2026-12-04]**
([ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) §1).

## 8. Open items a host program depends on

| Item | Where it is tracked |
|---|---|
| The quiesce and settle contract around a load, written down and tested without the quiesce | D2.11 in [`de25-nano-tasks.md`](de25-nano-tasks.md) |
| The HPS-IO-hash pairing check in the kernel module, and an SDM-version check anywhere: a core's hash is 32 bytes at a per-generation offset (`0x6A374` for 26.3.0 Build 114, [`de25-quartus.md`](de25-quartus.md) §6); the running phase-1's comes from the generation manifest. Seen so far: a mismatched load through Linux hung the service layer (§3) | D2.9 item 2, D2.11; the owner's bench |
| A vsync interrupt line for the scan-out block | the core's shell; none yet |
| The `hdskack` messages after a warm reset | ADR 0035 §5 |
| The write-combining node for the fabric memory, `/dev/mister/core-ram` | here; no released core needs it |
| One video contract (§6) | ADR 0036 §5, D2.14 |
| Hash test 2's formal close: 71 separately compiled cores and the Menu already load on the owner's board; whether generation 1 stops being a *candidate* is the owner's call | [`de25-quartus.md`](de25-quartus.md) §5, [ADR 0036](decisions/0036-de25-scope-and-base-generations.md) §4 |
