# DE25-Nano: how the board boots, step by step

**Who this is for.** Anyone who wants to understand what happens between plugging in a DE25-Nano and
seeing the MiSTer menu: what runs, in what order, where each piece is stored, who made it, what can
be changed at that step, and what this project does there. It assumes you roughly know the
DE10-Nano, and nothing about how a 64-bit ARM system boots or about Agilex 5.

**How to read it.** §1 is the whole story in six sentences. §2 is background: how any 64-bit ARM
board boots, and what names like "TF-A BL31" mean. §4 and §5 are the overview of this board. §6
walks the chain one step at a time. §7 follows a brand-new card through its first three power-ons.
§8 explains resets. §9 lists everything that can be changed, with what it costs to get it wrong.
This page explains; it does not carry the evidence. Each step links to the document that does, and
§12 is the map.

**Unfamiliar word?** Every abbreviation is spelled out where it first appears, and **§3 is a
glossary** of all of them. Keep it open beside the rest.

**Status as of 2026-12-28.** The whole chain runs on real boards, from a factory-fresh flash to the
MiSTer menu and other cores. The developer's board ("the owner's board" below) has done every step
since 2026-12-04, and the tester's board of issue
[#318](https://github.com/mcfbytes/Buildroot_MiSTer/issues/318) runs the same cards. Only test cards
exist so far (`de25-test-*` pre-releases, the last on 2026-12-26), no user release. Two things came
out differently from the plan. The SDM refuses the restart request at the end of the flash update,
so the update ends with a power cycle. And an updated board's flash is read through the HPS
(`qspiread`), not the SDM.

**Neighbours.** The evidence and the risk register: [`de25-boot-chain.md`](de25-boot-chain.md). The
boot loader: [`de25-uboot.md`](de25-uboot.md). The card: [`de25-sdcard.md`](de25-sdcard.md). How
cores load after the boot, and why that way: [`de25-core-loading.md`](de25-core-loading.md). The
whole DE25 effort: [`de25-nano-overview.md`](de25-nano-overview.md).

Every step below says how far it is proven:

| Word | Meaning |
|---|---|
| **Measured** | seen on a real DE25-Nano (the #318 tester's board unless another is named) |
| **Built** | in the tree; checked at a desk, in QEMU or in a sandbox U-Boot; not yet run on a board |
| **Documented** | taken from Altera's or Terasic's documentation, or read from source code; not checked by us on a board |

Versions named here are the pins of that date. The pins themselves live in
`configs/mister_de25nano_defconfig` and `package/de25-*/`.

---

## 1. The short version

1. **A small separate processor inside the chip starts first.** Altera calls it the SDM (Secure
   Device Manager). It can read only the board's 16 MB flash chip (a *QSPI* flash), or a JTAG debug
   cable from a PC. It cannot read the SD card, so the board can never start from the card alone.
2. **The flash holds three things:** the SDM's own firmware; the pin and memory setup for the ARM
   processor, which Altera calls the HPS (Hard Processor System), and this setup the *phase-1*; and
   a first-stage boot loader (the *SPL*, U-Boot's Secondary Program Loader).
3. **The SPL brings up the memory, then reads one file from the SD card:** `u-boot.itb`. From that
   file on, everything is on the card and is built by this project.
4. **`u-boot.itb` holds two programs.** One is TF-A's BL31: a small piece of ARM's Trusted Firmware
   that stays in memory for as long as the board is on (§2 explains the name). The other is U-Boot,
   the boot loader. Before U-Boot starts Linux it runs two small scripts. The first rewrites the
   board's flash, once, on a card's first boot. The second loads the Menu core into the FPGA and
   puts a picture on HDMI, on every boot.
5. **U-Boot starts Linux.** A small first stage inside the kernel installs the card on its first
   boot, or mounts the real system on later ones. Main, the MiSTer program, then takes over the Menu
   core that U-Boot loaded.
6. **Cores are loaded later through the same SDM,** and the SDM accepts only cores that match what
   is in the flash. Terasic's factory flash accepts none, which is why step 4's one-time rewrite
   exists.

## 2. Background: how a 64-bit ARM board boots

Skip this section if exception levels, TF-A's boot stages and FIT images are familiar. The rest of
the page leans on all three.

### 2.1 Privilege levels

The DE25-Nano's processor is 64-bit ARM, also written AArch64 or arm64. (The DE10-Nano's is 32-bit
ARM.) A 64-bit ARM processor runs code at one of four privilege levels, called *exception levels*
and numbered EL0 to EL3:

| Level | Who runs there | Can it touch the hardware directly? |
|---|---|---|
| EL0 | ordinary programs (Main, a shell) | no |
| EL1 | an operating system kernel | most of it |
| EL2 | a hypervisor; also where U-Boot runs, and where Linux starts | most of it |
| EL3 | the *secure monitor* | all of it, including what the levels below are not allowed to do |

Code asks a higher level for a service with a special instruction. The one that matters here is the
**SMC** (Secure Monitor Call), which enters EL3.

On 64-bit ARM a few jobs are kept at EL3: switching a processor core on or off, resetting the
machine, and whatever else the chip maker chooses to protect. Linux never runs at EL3. So **a piece
of firmware has to stay behind at EL3 after boot, for as long as the board is on,** and Linux calls
it with SMCs. Two kinds of call matter on this board:

- **PSCI** (Power State Coordination Interface): ARM's standard set of calls for "start that core",
  "reboot", "power off". Every 64-bit ARM Linux system uses it.
- **SiP** (Silicon Provider) calls: calls the chip maker defines. On Agilex 5 they are the only way
  to reach the SDM, and so the only way to load a core or touch the flash.

The DE10-Nano has none of this. Its Linux runs with full control of the processor and writes the
FPGA's registers directly.

### 2.2 TF-A and its numbered stages

**TF-A** is Trusted Firmware-A, ARM's open-source reference firmware for the Cortex-A family of
processors. Older documents call it ATF (ARM Trusted Firmware). It describes a boot as a chain of
stages, each called **BL** for *boot loader* and given a number. The numbers are names of stages,
not versions:

| Stage | What it is | Runs at | Lifetime |
|---|---|---|---|
| **BL1** | the very first code after reset, in ROM | EL3 | until it has loaded BL2 |
| **BL2** | sets up main memory, then loads the stages below | EL3 or secure EL1, by platform | until it has loaded them |
| **BL31** | the **resident EL3 firmware**: the secure monitor that answers PSCI and SiP calls. Read it as "stage 3, part 1" | EL3 | **stays for as long as the board is on** |
| **BL32** | an optional secure operating system, hidden from Linux | secure EL1 | resident, if present |
| **BL33** | the ordinary boot loader, the one that starts the operating system: U-Boot | EL2 | until it has started Linux |

So "TF-A BL31" means: the part of ARM's Trusted Firmware that stays resident at EL3. A board does
not have to take every stage from TF-A, and this one does not:

| Stage | On the DE25-Nano | Step in §6 |
|---|---|---|
| BL1 | not ARM code at all: the SDM, a separate processor, does this job | 1 to 3 |
| BL2 | U-Boot's SPL (below), stored in the board's flash. TF-A's own BL2 is not used | 4 |
| BL31 | TF-A's BL31, built by this project | 5 |
| BL32 | none | — |
| BL33 | U-Boot, built by this project | 6 to 9 |

Altera uses its own two names for the same chain. The **FSBL** (first-stage boot loader) is the BL2
job: here, the SPL. The **SSBL** (second-stage boot loader) is everything the FSBL loads: here, BL31
and U-Boot together.

### 2.3 U-Boot, its SPL, and why there are two

**U-Boot** is the boot loader most ARM boards use, the DE10-Nano included. A boot loader's main
memory (DDR memory; on this board LPDDR4, a low-power kind) is not usable when the processor starts:
its interface has to be configured and *trained* first. Until then the only memory is a small RAM
inside the chip, 512 KiB here, and the whole of U-Boot does not fit in it.

So U-Boot is built in two parts. The **SPL** (Secondary Program Loader) is a cut-down first part
small enough for the on-chip RAM. Its whole job is to make main memory work and load the second
part. The second part is the full U-Boot, sometimes called *U-Boot proper*.

### 2.4 Two file formats: the device tree and the FIT

- **Device tree.** An ARM board cannot discover its own hardware the way a PC can. A device tree is
  a data file that lists it: which serial port is the console, where the SD controller is, how much
  memory there is. The source form is a `.dts` file and the compiled form a `.dtb` (device tree
  blob). U-Boot has one, and Linux has its own.
- **FIT** (Flattened Image Tree). U-Boot's container format: one file holding several programs, a
  checksum for each, and a note of where each belongs in memory. `u-boot.itb` is a FIT, and `.itb`
  means "FIT binary". Ours holds BL31, U-Boot and U-Boot's device tree.

### 2.5 The same chain, generic and on this board

```
 any 64-bit ARM board:    ROM (BL1) ─► memory setup (BL2) ─► BL31, stays ─► U-Boot (BL33) ─► Linux
                                                               ▲                              │
                                                               └────── SMC calls: PSCI, SiP ──┘

 the DE25-Nano:           SDM ──────► SPL ────────────────► BL31, stays ─► U-Boot ─────────► Linux
                          from the board's flash             └─ from the SD card ─────────────────
```

The left part is what makes this board unusual: the first stage is another processor, and it and the
SPL live in a flash chip on the board. The right part is ordinary.

## 3. Glossary

In the order the boot meets them. Each is also explained where it first appears.

| Word | Stands for | Meaning |
|---|---|---|
| **SoC** | System on Chip | one chip holding a processor and its peripherals. An *SoC FPGA* adds an FPGA beside them |
| **HPS** | Hard Processor System | Altera's name for the processor half of the chip: two Cortex-A76 and two Cortex-A55 cores and their peripherals (SD card, serial port, USB, Ethernet). "Hard" means built into the silicon, not made from FPGA logic |
| **Fabric** | | the FPGA half: the programmable logic a core is loaded into |
| **Bridges** | | the buses that join the HPS and the fabric. A core's registers are reached through one of them (the *lightweight*, or LW, bridge) |
| **SDM** | Secure Device Manager | a small processor inside the chip with its own boot ROM. It starts first, configures the chip, and stays running as the gatekeeper for FPGA loads, flash access and resets |
| **MSEL** | Mode Select | three pins the SDM reads at power-on to learn where to load from. On this board they are DIP switch SW5 |
| **AS** | Active Serial | the configuration scheme in which the chip itself reads a serial flash. "AS Fast" is the board's default |
| **QSPI flash** | Quad Serial Peripheral Interface | a serial flash chip with four data lines. The board's is 16 MB (`MT25QU128`), and the SDM loads from it |
| **JTAG** | Joint Test Action Group | the standard debug and programming port. The recovery route for the flash |
| **USB-Blaster III** | | the JTAG adapter built into the board, on a USB-C socket. The same socket carries the serial console |
| **Bitstream** | | configuration data for the chip. `.sof` is what a Quartus compile produces; `.rbf` (raw binary file) is the raw form; `.jic` is the Programmer's container for writing a flash over JTAG; `.rpd` is the raw flash bytes |
| **Quartus** | | Altera's FPGA design software. The *Programmer* is its tool for writing a chip or its flash over JTAG |
| **SDM firmware** | | the first thing in the flash, signed by Altera. The SDM's boot ROM loads it. Its version is the Quartus version that made the flash image. Altera also calls it configuration firmware, or CMF |
| **Phase-1** | | the part of the flash image that sets up the HPS's pins and memory interface and carries the first-stage loader. It holds no fabric logic |
| **Core** (`core.rbf`, phase-2) | | a fabric design, loaded after the HPS is running |
| **HPS-first / FPGA-first** | | the two shapes of a flash image. FPGA-first configures the whole chip, fabric included, before the HPS starts. HPS-first starts the HPS on a phase-1 alone and leaves the fabric empty until software asks for a core |
| **HPS IO hash** | | a 32-byte fingerprint of the phase-1's HPS setup. Every core carries one, and the SDM refuses a core whose hash differs from the running phase-1's |
| **Base generation** | | this project's name for one exact Quartus build, one base design and the HPS IO hash they produce. Cores are built against a generation |
| **GHRD** | Golden Hardware Reference Design | the vendor's example design for a board. Terasic's factory flash and Altera's `ghrd.hps.jic` are both built from one |
| **DDR, LPDDR4** | (Low-Power) Double Data Rate | the board's main memory: 1 GiB, shared between Linux and the fabric. It must be set up and trained before use (§2.3) |
| **On-chip RAM** | | 512 KiB of memory inside the chip, usable before DDR is |
| **FSBL** | First-Stage Boot Loader | Altera's name for the first ARM code to run. Here it is the SPL |
| **SPL** | Secondary Program Loader | the small first part of U-Boot: it sets up memory and loads the rest (§2.3). Stored inside the phase-1 |
| **SSBL** | Second-Stage Boot Loader | Altera's name for what the FSBL loads. Here: BL31 and U-Boot |
| **FIT**, `u-boot.itb` | Flattened Image Tree | U-Boot's container format (§2.4). `u-boot.itb` is one FIT holding TF-A BL31, U-Boot and U-Boot's device tree |
| **TF-A** | Trusted Firmware-A | ARM's reference firmware for the highest privilege level (§2.2). Also called ATF |
| **BL1, BL2, BL31, BL33** | Boot Loader stage … | TF-A's names for the stages of a boot (§2.2). **BL31** is the resident part: it stays at EL3 for as long as the board is on and is the only route to the SDM |
| **EL0 to EL3** | Exception Level | the processor's four privilege levels; EL3 is the highest (§2.1) |
| **SMC** | Secure Monitor Call | the instruction by which U-Boot or Linux calls into BL31 |
| **PSCI** | Power State Coordination Interface | the standard SMC calls for starting cores, reboot and power-off |
| **SiP call** | Silicon Provider | an SMC call defined by the chip maker. Here: the calls BL31 relays to the SDM |
| **Mailbox** | | the channel between the HPS and the SDM. Only BL31 uses it |
| **Device tree**, `.dtb` | Device Tree Blob | a data file describing the board's hardware to U-Boot or to Linux (§2.4) |
| **UART** | Universal Asynchronous Receiver-Transmitter | a serial port. The HPS's is the console all of this prints on |
| **preboot** | | a command U-Boot runs before its boot countdown. Ours runs two scripts from the card |
| **extlinux.conf** | | a small text file, in a format many boards share, that tells U-Boot which kernel, device tree and kernel arguments to use |
| **MBR** | Master Boot Record | the card's partition table, in its first sector |
| **p1, p2** | | the card's partitions: p1 is the hidden FAT boot partition, p2 the data partition (`MiSTer_Data`, `/media/fat`) |
| **initramfs, stage 1** | initial RAM filesystem | a small filesystem packed inside the kernel image and unpacked into memory. Ours is "stage 1": it installs the card or mounts the real root filesystem |
| **Main** | | the MiSTer host program, `/media/fat/MiSTer` |
| **Shell, scan-out block** | | parts of a DE25 MiSTer core: the shell identifies the core and gates it; the scan-out block drives HDMI from a framebuffer in memory ([`de25-fabric-interface.md`](de25-fabric-interface.md)) |
| **ADR** | Architecture Decision Record | a dated record of one project decision, in `docs/decisions/` |

## 4. Why this is harder than the DE10-Nano

On a DE10-Nano the SD card is everything: the processor's boot ROM reads the card, and a bad card is
fixed by writing a good one. On the DE25-Nano three things are different, and each one adds a moving
part.

| | DE10-Nano (Cyclone V) | DE25-Nano (Agilex 5) |
|---|---|---|
| Processor | 32-bit ARM | 64-bit ARM, with the privilege levels of §2.1 |
| What runs first | a boot ROM in the ARM processor | the SDM, a separate processor; the ARM cores wait in reset |
| Where the first code comes from | the SD card (the raw `0xA2` partition) | the QSPI flash chip soldered to the board |
| Memory and pin setup | inside the SPL, on the card | inside the flash (the phase-1); the card cannot change it |
| Who programs the FPGA | the ARM processor, directly; any `.rbf` loads | the SDM, on request; only a core that matches the flash loads |
| Quartus version for cores | a convention | part of the binary interface; a mismatch is refused |
| FPGA at power-on | empty until U-Boot loads `menu.rbf` | the same, once the flash is HPS-first (§6 step 3) |
| Firmware that stays resident under Linux | none | TF-A BL31 (§2.2), which relays every request to the SDM |
| Can a bad write leave the board unable to start? | no; re-write the card | a bad *card* cannot. A bad *flash* write can, and the fix is a PC and a USB cable |
| Card layout | data partition first, boot partition second | boot partition first (hidden), data partition second |

The three consequences that shape everything else:

- **The flash matters, and the card cannot replace it.** The first link of the chain is on the
  board. So there is exactly one flash write in this project, it is guarded, and recovery from a
  failed one is a PC step ([`user/de25-recovery.md`](user/de25-recovery.md)).
- **Cores and the flash must match.** A core carries a fingerprint of the processor-side setup, and
  the SDM compares it with the flash's. This project calls a matching set a *base generation*
  ([`de25-quartus.md`](de25-quartus.md) §5).
- **Everything that touches the FPGA or the flash goes through the SDM.** U-Boot and Linux ask TF-A,
  and TF-A asks the SDM. There is no direct register to poke as on the DE10.

## 5. The whole chain on one page

```
 ON THE BOARD: the chip, and its 16 MB QSPI flash                        (Altera's and Terasic's)
 ─────────────────────────────────────────────────────────────────────────────────────────────
  power on
     │
     ▼
  1  SDM boot ROM ......... in the silicon. Reads switch SW5 (MSEL): load from flash, or JTAG only
     │
     ▼
  2  SDM firmware ......... flash, offset 0. Stays running until power-off
     │
     ▼
  3  phase-1 .............. flash, offset 0x200000. HPS pins + memory interface. Fabric left empty
     │
     ▼
  4  SPL (first stage) .... inside the phase-1. Starts the ARM cores, trains the memory,
     │                      then reads the file u-boot.itb from the SD card
 ════╪════════════════════════════════════════════════════════════════════════════════════════
     │  ON THE SD CARD, partition 1: hidden FAT "DE25BOOT"                              (ours)
     ▼
  5  TF-A BL31 ............ inside u-boot.itb. Stays resident; relays requests to the SDM
     │
     ▼
  6  U-Boot ............... inside u-boot.itb
     │
     ├─ 7  de25-qspi/flash.scr ... a card's FIRST boot only: save the flash, rewrite it, then
     │                             restart the chip (or ask for a power cycle)
     ├─ 8  de25-boot/core.scr .... EVERY boot: load the Menu core through the SDM, show a picture
     ▼
  9  kernel + device tree .. from linux/ on partition 2; extlinux.conf on partition 1 as fallback
     │
     ▼
 10  Linux kernel + stage 1 ... first boot: the installer builds partition 2, then reboots
     │                          later boots: mount partition 2, loop-mount linux/linux.img
 ════╪════════════════════════════════════════════════════════════════════════════════════════
     │  ON THE SD CARD, partition 2: exFAT "MiSTer_Data" = /media/fat                   (ours)
     ▼
 11  the real system ...... init, drivers, network; then /media/fat/MiSTer (Main) adopts the
     │                      Menu core that step 8 loaded
     ▼
 12  other cores .......... loaded at runtime: Linux → TF-A → SDM → fabric. No reboot
```

| # | Step | Stored in | Made by | Can it be changed? | What this project does |
|---|---|---|---|---|---|
| 1 | SDM boot ROM, MSEL | silicon; switch SW5 | Altera | the switch only | leaves SW5 at the factory `001` |
| 2 | SDM firmware | flash | Altera | only by rewriting the flash | replaces Terasic's 25.1.1 with Altera's 26.3, once |
| 3 | Phase-1 | flash | Terasic (factory); Altera (after the update) | only by rewriting the flash | writes Altera's stock HPS-first image, unmodified |
| 4 | SPL | flash, inside the phase-1 | Terasic; then Altera | only by rewriting the flash | uses the resident one; our own SPL is only proposed (ADR 0039) |
| 5 | TF-A BL31 | card p1, in `u-boot.itb` | this project (mainline v2.16.0 + four patches) | replace the file | builds it |
| 6 | U-Boot | card p1, in `u-boot.itb` | this project (mainline 2026.10 + five patches) | replace the file; serial prompt | builds it, with only one command that can write the flash |
| 7 | Flash update script | card p1, `de25-qspi/` | this project | delete the request file to skip it | on by default |
| 8 | Menu core and picture | script and pictures on p1; `menu.rbf` on p2 | this project; the core from its own repository | delete or replace `menu.rbf` | loads it on every boot, after a hash check |
| 9 | kernel, device tree; `extlinux.conf` fallback | card p2 `linux/` once installed; p1 for the fallback | this project | edit or replace the files | generates them |
| 10 | Stage 1 and the installer | inside the kernel image | this project | pre-seed files on the setup volume | shared with the DE10, plus a DE25 installer |
| 11 | Root filesystem, Main | card p2 | this project; Main is prebuilt | replace the files, as on a DE10 | the DE10's userspace, rebuilt for 64-bit |
| 12 | Cores | card p2 | their own repositories | add cores built for the same base generation | ships a loader and the cores listed in `package/de25-cores` |

Everything above the first double line is the board. A new SD card does not change it. Only steps 2
to 4 can leave a board unable to start, and only step 7 ever writes them.

---

## 6. Step by step

Each step has the same five parts: what happens, the options at that step, what this project does,
how to tell it worked, and how far it is proven.

To watch any of this you need the serial console. It comes out of the same USB-C socket as the
on-board USB-Blaster, the board's JTAG adapter (an FT4232H chip serves both): connect that socket to
a PC and two serial ports appear, of which the first is the HPS console, at 115200 8N1
(**Documented**, Terasic's Getting Started Guide §5.6; the console on that socket is **Measured** on
the owner's board). Without it the only signals are the HPS LED
and, from step 8 on, HDMI.

### Step 1. Power-on: the SDM and the MSEL switch

**What happens.** When power arrives the ARM cores are held in reset. The SDM runs its boot ROM,
which reads three pins, MSEL[2:0] (mode select), to learn where the chip's configuration comes from.
On this board the pins are DIP switch SW5 (positions 1 to 3; position 4 is not connected).

**Options.**

| SW5 (MSEL[2:0]) | Scheme | Meaning |
|---|---|---|
| `001` (SW5.1 off, SW5.2 and SW5.3 on) | AS Fast (Active Serial) | the chip loads itself from the QSPI flash. **The factory setting** |
| `111` | JTAG | load nothing; wait for a PC on the USB-Blaster, the board's built-in JTAG adapter |

- Those two are all Terasic's manual documents (Table 3-2). The silicon has more, for example a
  slower flash mode at `011` (**Documented**: Altera's *Device Configuration User Guide*, "MSEL
  Settings"; not tried here).
- **There is no "start from the SD card" setting.** The card socket is wired to the HPS, which is
  not running yet. The manual's "alternative boot option" for the card means step 4, where the SPL
  reads it.
- JTAG works at `001` too: a tester flashed the board twice with SW5 there (**Measured**), and
  Altera's guide says the JTAG port takes priority over MSEL (**Documented**). Terasic's manual
  still asks for `111` when loading a `.sof` over JTAG.

**What we do.** Nothing. SW5 stays at `001`, and no user step ever moves it.

**How to tell.** With SW5 at `111` and no PC attached, expect nothing at all: no serial output and
no activity beyond the power LED (not tried here). Setting it back is the whole fix; nothing is
damaged.

**Proven.** **Measured**: every boot so far ran at `001`.

### Step 2. The SDM loads its firmware from the flash

**What happens.** The flash begins with the SDM's own firmware: four signed copies, at offsets
`0x0`, `0x80000`, `0x100000` and `0x180000`, about 420 KiB each. The boot ROM loads one and the SDM
runs it from then until power-off. This firmware is what later answers every request from the HPS:
"load this core", "read the flash", "reset the processor".

Two properties of it reach all the way up the chain:

- **Its version is the Quartus version that made the flash image.** Terasic's factory flash carries
  25.1.1. After our update the flash carries 26.3.0.
- **The SDM refuses a core built for a different firmware version,** even when the HPS IO hash
  matches (error `0xf0010056`; **Measured**). So a core's Quartus build must equal the flash's.

**Options.** The firmware changes only when the flash is rewritten: by the card's first boot (step
7), or from a PC over JTAG. Over JTAG, use the Programmer version the image was made with: a tester
found that a different Programmer left a different firmware in the flash
([`de25-quartus.md`](de25-quartus.md) §4).

The SDM is also where secure boot would be enforced, through fuses. Nothing this project ships
programs a fuse, a key or a signature. These boards accept unsigned images (**Measured**), and a
programmed fuse is the one thing on the board that could never be undone.

**What we do.** Write Altera's 26.3 image from offset 0, so the firmware is replaced together with
the phase-1 (step 7).

**How to tell.** There is no direct sign. Indirectly: cores built with 26.3.0 load only when the
firmware is 26.3.0.

**Proven.** **Measured**: the version rule (#318), and the 26.3 firmware, which has run on the owner's
board since 2026-12-04.

### Step 3. The phase-1: HPS pins and memory, and HPS-first against FPGA-first

**What happens.** After its firmware the SDM reads the configuration data at flash offset
`0x200000`. A flash image has one of two shapes:

| | FPGA-first | HPS-first |
|---|---|---|
| The flash holds | a full design: fabric logic, HPS setup and the SPL | the phase-1 only: HPS setup and the SPL |
| At power-on the SDM | configures the whole chip, then starts the HPS | sets up the HPS pins and memory interface, then starts the HPS. **The fabric stays empty** |
| Loading a core later | **not possible.** A full image is refused at runtime, and no core can be built to match | works, as often as wanted, for cores with the same HPS IO hash |
| Who ships it | **Terasic, on every board as sold** | Altera's baseline design for this board; **what this project writes** |

Three more things are fixed by the phase-1, not by anything on the card:

- **All memory and pin setup.** The DDR timings and the HPS pin assignments are compiled into the
  phase-1. There is no hand-off header as on the DE10, and our boot loader cannot change or repair
  them.
- **The HPS IO hash.** It is a fingerprint of exactly this setup, and it moves with the base design
  and with the Quartus version. A core loads only when its hash equals the flash's.
- **Who owns the flash once the HPS is up.** Terasic's image keeps it with the SDM. Altera's
  baseline hands it to the HPS (`QSPI_OWNERSHIP HPS`).

**Options.** Choosing a different phase-1 means building and flashing a different image, which is
developer work with Quartus Pro. It also defines which cores load afterwards, so it is not a
per-user choice. This project names the choice a *base generation* and freezes it ([ADR
0036](decisions/0036-de25-scope-and-base-generations.md) D3).

**What we do.** Candidate generation 1 is Altera's stock 26.3 image for this board, `ghrd.hps.jic`,
unmodified: Quartus Prime Pro 26.3.0 Build 114, HPS-first, HPS IO hash `DF9589F2…4B1F`. The card's
first boot writes it (step 7). Before that write the board runs Terasic's FPGA-first image, under
which no core loads and HDMI stays dark: the HDMI chip is wired to FPGA pins only, and Terasic's
design does not drive it.

**How to tell.** Under the factory image the FPGA's LED7 flashes about ten seconds after power-on;
Terasic's guide uses that as the sign the factory flash is intact. Under an HPS-first image the FPGA
LEDs stay dark until a core is loaded (**Measured** with the tester's own HPS-first image).

**Proven.** Factory image is FPGA-first and takes no cores: **Measured**. Cores load over an
HPS-first image: **Measured** with a tester-built 25.1.1 image, once from U-Boot, 20 times in a row
from Linux, and once after each of 10 reboots. Separately built cores over Altera's 26.3 image:
**Measured** on the owner's board since 2026-12-04, and on the tester's board. Detail:
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) §5.

### Step 4. The SPL: memory training, then the SD card

**What happens.** The SDM copies the SPL from the phase-1 into the HPS's small on-chip RAM and
releases the processor. The SPL is the first ARM code to run, and it does the BL2 job of §2.2. It:

1. sets up clocks and brings up the 1 GiB of LPDDR4, using the settings in the phase-1 (it prints
   `DDR:` lines on the serial console);
2. looks for the next stage. The order is compiled in; Terasic's SPL tries the SD card, then QSPI,
   then NAND;
3. on the SD card, opens the FAT filesystem on **partition 1** and reads a file called exactly
   **`u-boot.itb`** to address `0x82000000`;
4. checks the file's crc32 checksums (no signature keys are involved), unpacks it, and jumps to
   TF-A.

Those four facts are the whole interface between the board and the card: partition 1, FAT, that file
name, an unsigned FIT image. This is where the chain stops being the board's and becomes the card's.

**Which SPL.** Not ours, in either state. On a factory board it is Terasic's build of U-Boot
2025.01. After the update it is the SPL inside Altera's 26.3 image.

**Options.**

- *Our own SPL.* The tree compiles a mainline SPL and ships none of it. Using it would mean building
  our own flash image around it. Not done; [ADR
  0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) proposes how.
- *TF-A's BL2 as the first stage,* which Altera also supports. Not used here.
- A user cannot change this step: it is in the flash.

**What we do.** Shape the card to the resident SPL's contract. Partition 1 is FAT32 and holds
`u-boot.itb`. Its type byte is `0x1c` ("hidden FAT"), which the SPL ignores. It does not hide
partition 1 from Windows 11, which gives it a drive letter (observed 2026-12-17); that is harmless,
as it holds only boot files.

**How to tell.** A `U-Boot SPL` banner and `DDR:` lines on serial, then the SPL reporting it is
loading from `mmc`. If there is **no serial output at all**, the fault is before the card: power,
SW5, or the flash. If the SPL banner appears and nothing follows, suspect the card.

**Proven.** Terasic's SPL loads our `u-boot.itb`: **Measured**, 10 of 10 cold boots from an ordinary
FAT partition, and again from the hidden `0x1c` partition two days later. Altera's 26.3 SPL doing
the same: **Measured** on the owner's board, every boot since 2026-12-04. Detail:
[`de25-boot-chain.md`](de25-boot-chain.md) §2, §5 and §8.3.

### Step 5. TF-A BL31

**What happens.** `u-boot.itb` holds three things: TF-A's BL31, U-Boot, and U-Boot's device tree.
The SPL places BL31 at `0x80000000` and enters it first. BL31 is the secure monitor of §2.2. It sets
itself up at EL3, the processor's highest privilege level, starts U-Boot one level below it, and
**stays resident** for as long as the board runs. Two things go through it from then on:

- power and reset requests (the PSCI calls): starting the other three cores, `reboot`;
- every request to the SDM: loading a core, reading or writing the flash. U-Boot and Linux make an
  SMC call into BL31 (one of the SiP calls), and BL31 talks to the SDM through its mailbox.

**Options.** Its version and build options are ours to choose. A user changes it only by replacing
`u-boot.itb`.

**What we do.** Build mainline TF-A v2.16.0 for the `agilex5` platform, with its console pointed at
the same UART as everything else, four Cortex-A76 errata workarounds and four carried patches. Patch
`0002` lets an unmodified mainline kernel hand a core to the SDM ([ADR
0034](decisions/0034-de25-fpga-service-path.md)). Patch `0003` (2026-12-23) keeps temperature and
voltage readings from blocking the SDM mailbox that core loads use, and asks again when the SDM
refuses a load. Patch `0004` (2026-12-24) sends a core's first blocks to the SDM together, because the
SDM stops for good when the second one is late. Patch `0005` (2026-12-24) sets the processor clocks to the
chip's rated speeds, once, before U-Boot runs ([`de25-cpu-clocks.md`](de25-cpu-clocks.md)).

**How to tell.** `NOTICE:  BL31: v2.16.0…` lines on serial, between the SPL's output and U-Boot's
banner.

**Proven.** **Measured**: v2.15.0 with patch `0002` (#318); v2.16.0, which the flash update needs,
on the owner's board since 2026-12-04; patches `0003` to `0005` on the owner's board (2026-12-23 and
12-24), and on the test card of 2026-12-26. Detail: [`de25-uboot.md`](de25-uboot.md) §2 and §8.

### Step 6. U-Boot

**What happens.** U-Boot starts at `0x80200000`, moves itself to the top of memory, and brings up
the console and the SD card. It then does three things in order: runs its `preboot` command (steps 7
and 8), counts down five seconds, and runs its boot command (step 9).

What is unusual about this U-Boot:

- **It has no saved environment.** Its settings are the ones compiled in. The card carries no
  `uboot.env`, and the only place U-Boot would look for one is the FAT partition.
- **The stock commands that could write the flash are gone.** `sf`, `sspi`, `mtd` and `ubi` are
  compiled out, and the build fails if any comes back. The stock configuration would look for its
  environment in the flash and could write there merely by starting up.
- **Two commands of ours reach the flash.** `sdmflash` goes through the SDM and can write; step 7 is
  its only writer. `qspiread` goes through the HPS's own flash controller and can only read. Steps 7
  and 8 use it on an updated board, where the SDM refuses `sdmflash`.

**Options.**

- With the serial console, press a key during the five-second countdown for a U-Boot prompt. The
  `preboot` scripts have already run by then.
- A developer can replace `u-boot.itb` on partition 1. A file the SPL cannot load leaves the board
  silent after the SPL banner; writing a known-good card fixes it.
- Do not run `saveenv`. It would create `uboot.env` on the card, and that file would then override
  the built-in settings of every later release.
- The prompt also has `smc`, which makes a raw call into BL31. It is there for bench tests of the
  reset after the flash update, and no script uses it.

**What we do.** Build mainline U-Boot 2026.10 (the version Buildroot 2026.11 carries) with our own
small device tree (mainline has no DE25-Nano board) and five patches: a build fix, an SD-card reset
pulse, `sdmflash`, `qspiread`, and a network address made from the FPGA's chip ID (step 9).

**How to tell.** A `U-Boot 2026.10` banner, `DRAM:  1 GiB`, and `Loading Environment from FAT...`.
If it ever says `Loading Environment from UBI`, stop: that build can write the flash.

**Proven.** **Measured**: 2026.07 on #318's board (10 of 10 cold boots); 2026.10 with TF-A v2.16.0,
`sdmflash`, `qspiread` and the two scripts on the owner's board since 2026-12-04, and on the test
cards since 2026-12-08. Detail: [`de25-uboot.md`](de25-uboot.md) §4 to §11.

### Step 7. The one-time flash update (`de25-qspi/flash.scr`)

**What happens.** `preboot` first runs `de25-qspi/flash.scr` from partition 1. On almost every boot
it does nothing, because it acts only when the request file `de25-qspi/write-on-boot.rpd` is
present. A freshly written card carries that file, so **the first boot of a new card on a board
rewrites the board's flash**:

1. Load the request and check its size and crc32.
2. **Delete the request,** before the flash is touched. Nothing ever retries by itself.
3. Read the whole flash twice and compare the two reads. If the flash already holds the image, stop
   here and boot on: nothing is written.
4. Save the old flash onto the card as `de25-qspi/saved-<crc32>.rpd` (unless that exact copy is
   already there), and read the copy back.
5. Make one test write that changes no bit, to prove the write command works before anything is
   erased.
6. Erase all 16 MB, write the image, read it back and compare. On a failure, erase and write once
   more.
7. Ask the SDM to load the whole chip again from the new flash (`sdmflash reconfig 0`). The SDM
   refuses this on this board, so the script then stops, holds the HPS LED steady, and asks for a
   power cycle. If it ever accepted, the board would restart by itself.

Each sub-step runs only if every one before it passed. A failure is recorded on the card as
`de25-qspi/write-on-boot-failed.txt`, and what happens next depends on where it was:

- *before the erase, a file or checksum problem:* the script says so and boots on;
- *before the erase, a command to the SDM failed:* it stops with a slow blink. A power cycle clears
  the SDM's mailbox, and the next boot is a normal one;
- *after the erase:* it stops with a fast blink. The flash is incomplete.

All of it goes through the SDM's own flash commands, so it works while the SDM owns the flash, as it
does on a factory board. The screen is dark throughout: nothing can drive HDMI yet. The HPS LED is
the only signal without a serial console:

| HPS LED | Meaning | What to do |
|---|---|---|
| on, then blinking | working | **do not unplug** |
| steady on, after blinking | written and verified. **This is the normal end** | unplug, wait five seconds, plug in again |
| on without blinking, then off, then Linux boots | the board already has the image: the script reads the flash with `qspiread`, which does not blink the LED | nothing; do not unplug unless it stays on for several minutes |
| slow blink, forever | an SDM command failed before the erase; nothing changed | power-cycle; the board boots as before |
| fast blink, forever | failed after the erase | the flash is incomplete: restore it from a PC ([`user/de25-recovery.md`](user/de25-recovery.md)) |
| off, then Linux boots | nothing was written: already up to date, or a file or checksum problem | nothing; see `de25-qspi/write-on-boot-failed.txt` if it is there |

The whole step takes about three minutes on a factory board (**Measured**, owner's board, 2026-12-04),
most of it reading and saving the old flash. The LED's pin is set up by the phase-1 already in the
flash. Under Terasic's factory image it works (**Measured**, owner's board, driven from Linux).

**Why it exists.** Step 3: under Terasic's factory image no core can load. Rewriting the flash is
the only way to a board that runs MiSTer cores, and the project's goal is that a user needs only an
SD card for it ([ADR 0036](decisions/0036-de25-scope-and-base-generations.md) D4).

**Options.**

- **Skip it:** delete `de25-qspi/write-on-boot.rpd` from partition 1 before the first boot. The
  board then boots Linux on the factory flash, to a serial login, with no picture and no cores.
- **Do it from a PC instead:** flash `ghrd.hps.jic` over JTAG with the 26.3.0 Programmer. The request
  file can stay on the card: the script finds the flash up to date and writes nothing.
- **Build a card without it:** turn off `BR2_PACKAGE_DE25_QSPI_IMAGE`. The script still ships; the
  request does not.
- **A later flash update:** planned to arrive the same way, as a request file placed on
  partition 1 by the updater, together with the cores that need it. The script already acts on
  any boot that finds a request, but it cannot write an updated board's flash (below). What is
  missing is listed in [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) D6a, and
  [ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) proposes a way. Nothing
  publishes a request today.
- **Go back to factory:** flash Terasic's `golden_top_hps.jic` over JTAG. The copy saved at sub-step
  4 is the board's own previous flash; how to program that file from a PC is not written up yet.

**The risk, plainly.** Between the erase and the end of the verify (sub-step 6) a power cut leaves a
flash the SDM cannot start from. The board is then dark with any card until the flash is rewritten
from a PC over the USB-Blaster socket. That always works and nothing is damaged, but it is a PC
step. There is no fallback copy in the flash to cover this window (Altera's "remote system update"
layout is not used, [`de25-boot-chain.md`](de25-boot-chain.md) §8.4). Cutting the power on purpose in
this window has not been tried.

**After it.** The SDM reads its firmware and the phase-1 when the chip is configured, which
normally means at power-on. A plain reboot restarts only the processor, and what it would start
after a rewrite is not measured (§8). So the script ends by asking the SDM for a full
reconfiguration from the flash, which Altera describes as similar to a power-on. On the owner's
board the SDM refuses that request (`0xc`, not ready) on this kind of flash image (**Measured**,
2026-12-04; ADR 0035 gate B8), so the steady LED and the power cycle are what happens. The flash was
written and checked before the restart was asked for, so unplugging then is safe.

**A board that is already updated.** Altera's image hands the flash to the HPS (step 3), and the
SDM then refuses `sdmflash` (`0x81`) (**Measured**, 2026-12-04). So the script, and step 8's check
on every boot, read such a flash with `qspiread` through the HPS's own controller, read-only. On the
owner's board both reads matched, nothing was written and the boot went on (**Measured**,
2026-12-08; #318's board does the same). The card cannot write such a flash: if it holds some other
image, the script says so and boots on, and only JTAG can change it.

**Proven.** **Measured** on the owner's board, 2026-12-04: the card wrote Altera's image over the
factory flash and the board came up on it after a power cycle. Not done: a deliberate power cut
during the write. Detail: [`de25-uboot.md`](de25-uboot.md) §14, [ADR
0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) D4.

### Step 8. The Menu core and a picture (`de25-boot/core.scr`)

**What happens.** An HPS-first board powers on with an empty fabric, and the HDMI chip hangs off the
fabric. So on every boot `preboot` runs a second script that gives the board a core and a picture
before Linux starts, as U-Boot does on a DE10:

1. **Find the core.** `menu.rbf` from the root of the data partition (`/media/fat/menu.rbf`). On the
   install boot the data partition is not built yet, so the installer's copy on the shipped setup
   volume (`mister-payload/menu.rbf` on partition 2) is used.
2. **Check that it matches the flash.** The script reads the HPS IO hash out of the core and out of
   the flash and compares them. It tries `sdmflash` first and falls back to `qspiread`. On a
   mismatch it skips the load: the SDM would refuse it anyway.
3. **Unpack a picture into memory:** the boot screen, or the "DO NOT POWER OFF" screen on the
   install boot.
4. **Ask the SDM to load the core,** then enable the bridges between the HPS and the fabric.
5. **Check what was loaded.** The core's shell must answer with the expected identity and a 50 MHz
   clock. Then the script releases the shell.
6. **Start the picture.** The core's scan-out block is pointed at the picture in memory and drives
   HDMI at 1080p.
7. **Tell Linux.** `de25.boot_core=loaded` (or `skipped`) is added to the kernel arguments.

Any failure leaves the screen dark and boots on. Linux still starts.

**A guard against a load that hangs.** Before its first-ever load the script writes
`de25-boot/core-trying` on partition 1, and Linux replaces it with `core-ok` once it is running. If
a boot finds `core-trying` still there, the last attempt never reached Linux, and the script stops
loading until that file is deleted. After the first success U-Boot writes nothing.

**Options.**

- **Turn it off:** delete `menu.rbf` from `MiSTer_Data` on any PC. The board boots dark to Linux.
- **Re-arm it after a hang:** delete `de25-boot/core-trying` from partition 1.
- **Another boot core:** any core at that path that matches the flash and carries the same shell and
  scan-out block would be loaded the same way. The boot pictures are built into the card image
  (`de25-boot/*.raw.gz`).

**What we do.** Ship the Menu core (built in its own repository against generation 1, checked
against the flash image's hash when the card is built), the script and the two pictures. Since 2026-12-26
the Menu core also clears both SDRAM chips when it starts: the SDRAM keeps its contents over a core load, so
the next core would find the last one's data.

**How to tell.** A picture on HDMI a few seconds after power-on, and on serial `DE25: Menu loaded
and released; picture on`, or a `*** DE25: … ***` line naming the reason it was skipped.

**Proven.** **Measured** on the owner's board since 2026-12-04: the script, the shell checks and the
picture, on every boot. On Altera's image the SDM refuses sub-step 2's first read, so every boot
prints one `sdmflash` line with `SDM error 0x81` before `qspiread` runs. That line is expected. The
refusal on a hash mismatch is **Measured** there too: over the factory flash the script skipped the
load and Linux booted dark (2026-12-04), and it refused again in an ADR 0039 bench run (2026-12-17).
The other failure branches ran only in a sandbox U-Boot with mocked hardware (**Built**). Detail:
[`de25-uboot.md`](de25-uboot.md) §15, [`de25-fabric-interface.md`](de25-fabric-interface.md) §6.

### Step 9. U-Boot starts Linux

**What happens.** After the countdown U-Boot loads the kernel `Image` and the device tree
`socfpga_agilex5_de25nano.dtb` from `linux/` on the data partition, as a DE10 does, and starts the
kernel. If either file is missing (the install boot, the ext4 card, or a damaged data partition),
it falls back to its standard "distro boot": it looks at SD card partitions carrying the
*bootable* flag (only partition 1 has it), finds `/extlinux/extlinux.conf`, and follows it to
partition 1's own copies of the kernel and device tree. Either way the kernel gets these
arguments:

```
root=/dev/mmcblk0p2 loop=linux/linux.img ro rootwait console=ttyS0,115200 earlycon
mem=479M uio_pdrv_genirq.of_id=generic-uio vt.global_cursor_default=0
de25.boot_core=loaded
```

| Argument | Why |
|---|---|
| `root=/dev/mmcblk0p2 loop=linux/linux.img ro` | the system is a file on the data partition, as on the DE10; stage 1 reads these (step 10) |
| `mem=479M` | Linux uses only the first 479 MiB of the 1 GiB. The rest is shared with the fabric: the framebuffer, the scaler and core memory |
| `uio_pdrv_genirq.of_id=generic-uio` | creates the `/dev/mister/*` devices Main reaches the fabric through |
| `vt.global_cursor_default=0` | hides the text cursor, which would blink in Main's picture |
| `de25.boot_core=…` | step 8's outcome |

**Options.** The kernel and the device tree are ordinary files in `/media/fat/linux/`; updating
the kernel means replacing both, in step with the modules in `linux.img`. A line in
`/media/fat/linux/u-boot.txt` can set `v=` to add kernel arguments, as on the DE10. The same file
may set the board's network address (`ethaddr`). Without it, U-Boot makes a fixed one from the
FPGA's chip ID, so a board keeps its address with every card.
`extlinux.conf` and the fallback copies are ordinary files on partition 1. Editing them is a
debugging move; a mistake is fixed by restoring the file or re-writing the card. A second card
image (`sdcard-de25-ext4.img`) boots a plain ext4 root with no `loop=` and no installer, for people
who want an ordinary Linux root ([`de25-sdcard.md`](de25-sdcard.md) §1). It carries step 7, so its
first boot also rewrites the flash, but not step 8: no Menu core and no picture.

**What we do.** Generate the files in the build; the installer copies the kernel and device tree
from partition 1 into `linux/`. The copies on partition 1 stay, so a damaged data partition still
reaches stage 1, which can repair it.

**How to tell.** On an installed card, two `bytes read` lines and `Starting kernel ...`. On the
fallback, `Found /extlinux/extlinux.conf`, `Retrieving file: /Image`, `Starting kernel ...`. Then
kernel messages.

**Proven.** **Measured**: the extlinux path (#318), and the boot from `linux/` on the owner's board
(2026-12-17, commit `921fb16`, and the published cards of 2026-12-18 and 2026-12-26).

### Step 10. Linux, stage 1: install the card, or mount the system

**What happens.** The kernel carries a small initramfs: a filesystem packed inside the kernel image
and unpacked into memory. Its one program is the same `/init` script as on the DE10. It waits for
the SD card, then looks for the *installer flag*: a marker in the card's partition table that a
freshly written card carries.

- **Flag armed (a new card).** The DE25 installer runs. It copies the system from the setup volume
  (partition 2) into memory, grows partition 2 to the end of the card, formats it exFAT as
  `MiSTer_Data`, copies the system back, and installs it: `linux/linux.img`, the kernel and device
  tree (from partition 1), Main, the Menu core and the bundled cores. The system and the cores are
  xz-compressed on the setup volume, so that they fit in memory together. Files a user placed on the
  setup volume beforehand (`wpa_supplicant.conf`, `samba.sh`, `Scripts/`, `config/`) are carried
  over. Then it clears the flag and reboots. It never writes partition 1, so the card always
  boots. A power cut means the install carries on at the next power-on, except one between the
  format and the end of the copy back: the system was only in memory then, so the card has to be
  written again.
- **Flag spent (every later boot).** Stage 1 mounts partition 2, attaches `linux/linux.img` to a
  loop device (which makes a file behave like a disk) and mounts it read-only, makes the partition
  appear as `/media/fat`, and switches to the real system.

On the DE25 stage 1 also runs one small hook: if U-Boot reported `de25.boot_core=loaded`, it records
`core-ok` on partition 1 (step 8's guard).

**Options.** The pre-seed files above. A user can also request a filesystem repair of the data
partition, which stage 1 performs before it loop-mounts the system ([ADR
0026](decisions/0026-user-driven-exfat-fsck.md)).

**What we do.** Share `/init` between both boards and carry a separate, simpler installer for the
DE25 ([`de25-sdcard.md`](de25-sdcard.md) §3).

**How to tell.** `[init]` and `[installer]` lines on serial; on HDMI, the "DO NOT POWER OFF" picture
during the install. A failure prints a `BOOT FAILED` or `INSTALLER: FAILED` banner naming the step.

**Proven.** **Measured**: the install and the normal boot, on the tester's board with the first
version of the installer, and on the owner's board with the current one, which holds the system in
memory while it formats (2026-12-17). With the 71 cores of the 2026-12-26 card it takes 3 to 4 minutes.
Power cuts during the install are tested in QEMU only.

### Step 11. The real system and Main

**What happens.** From here the DE25 is deliberately the DE10: the same init scripts, users, network
services and `/media/fat` layout, rebuilt for 64-bit. `init`, the system's first program, starts the
services and launches `/media/fat/MiSTer`.

Main finds the fabric already holding the Menu core from step 8 and **adopts** it rather than
loading it again: it takes over the scan-out block, moves the picture from U-Boot's splash to its
own framebuffer (`/dev/fb0`), and releases the core's reset. It reaches the fabric only through
`/dev/fb0` and the `/dev/mister/*` devices.

Three pieces exist only on the DE25. The first two run just before Main, which needs them:

- `de25-fpga-load`, the kernel module that loads cores (step 12);
- `S12fpga-stage`, which prepares `/run/fpga`, the directory cores are staged in;
- `S13fabric-quiesce`, which at shutdown stops the fabric's memory traffic before the processor
  resets (§8).

**Options.** As on the DE10: `/media/fat/MiSTer` is a file on the data partition and can be
replaced.

**What we do.** Ship a prebuilt Main (`package/de25-main`). This repository does not build Main.

**How to tell.** The menu on HDMI; `de25.boot_core=loaded` in `/proc/cmdline`; a login prompt on
serial.

**Proven.** **Measured**: a plain power-on reaches the menu on the owner's board (since 2026-12-04)
and on the tester's.

### Step 12. Loading other cores

**What happens.** A core is loaded while Linux runs, with no reboot. The path is long but each link
is thin:

```
Main or a root shell
  → de25-fpga-load          a file name written to /sys/class/misc/de25-fpga-load/load
  → the kernel's FPGA manager and its service layer
  → an SMC call into TF-A BL31
  → the SDM's mailbox
  → the SDM checks the core and configures the fabric        (about two seconds)
```

The SDM applies the same two checks as always: the core's HPS IO hash must equal the flash's, and
its Quartus version must equal the SDM firmware's.

**Options.** Any core built against the board's base generation. Cores built with another Quartus
version or another base design are refused. The rules a host program must keep around a load (stop
traffic first, settle afterwards, never read an empty fabric) are in
[`de25-fabric-interface.md`](de25-fabric-interface.md) §4.

**What we do.** Ship the loader and a set of cores (`package/de25-cores`), each checked against the
flash image's hash when the card is built. The test card of 2026-12-26 has 71: NES, SNES, N64, PSX,
Minimig (Amiga), MemTest, ZX-Spectrum (Mikhail Zhukov's port), and 64 from
[MiSTer-de25-ports](https://github.com/mcfbytes/MiSTer-de25-ports). Most were only seen to start. On the card
a core is two files, an `.rbf` and a `.json` that names it; keep both.

**Known gap.** A load the SDM refuses through Linux does not return an error: it hangs the kernel's
service layer until the board is restarted (**Measured**, 2026-12-01; not tried again with TF-A patches `0003`
and `0004`). Main checks the core's hash against the flash's
before a load, by the framework's documentation and the project's statement on #318; a refusal by Main has not been shown on a board.
The loader itself does not check, so from a shell give it only cores known to match. The
loader does refuse a load while another program has the fabric's registers mapped (commit
`8e9db5b`).

**Proven.** **Measured**: the loader on #318's board (cold, after a reboot, and with a missing
file), and Main switching cores over Altera's 26.3 image on the owner's board, about two seconds per
load. Detail: [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §2 and §12.

---

## 7. A new card's first three power-ons

A board as sold, a freshly written card, and nothing skipped.

| | Power-on 1: the flash update | Power-on 2: the install | Power-on 3 and later: normal |
|---|---|---|---|
| SDM firmware | Terasic's 25.1.1 | Altera's 26.3 | Altera's 26.3 |
| Flash image | FPGA-first; Terasic's demo design runs | HPS-first; fabric empty | HPS-first; fabric empty |
| SPL | Terasic's | Altera's | Altera's |
| `flash.scr` (step 7) | **saves the old flash, writes the new one, asks for a power cycle** | the request is gone: does nothing | does nothing |
| `core.scr` (step 8) | not reached | loads the Menu core from the setup volume, shows "DO NOT POWER OFF" | loads `/media/fat/menu.rbf`, shows the boot screen |
| Linux | not reached | stage 1 runs the installer, then reboots | boots to Main and the menu |
| HDMI | dark | the install picture | boot screen, then the menu |
| HPS LED | blinking, then steady | — | — |
| Takes | about three minutes | 3 to 4 minutes (card of 2026-12-26) | — |
| Ends with | **the LED goes steady and you power-cycle the board** (the automatic restart is refused, gate B8) | an automatic reboot | — |
| If power is cut | before the erase: nothing changed. During the write: PC recovery | the install carries on, except in the one short window of step 10: then write the card again | nothing lost |

Variations:

- **A board whose flash already holds the image** (a second card on an updated board): if U-Boot can
  read the flash, power-on 1 finds it up to date, writes nothing, and carries straight on as
  power-on 2. U-Boot reads it with `qspiread` (step 7); this ran on the owner's board on
  2026-12-08.
- **The update skipped** (request file deleted): the board installs and boots Linux on the factory
  flash. The Menu core does not match that flash, so step 8 skips its load. No picture, no cores, a
  serial login only.
- **The update interrupted before the erase** (a power cut, or the slow-blink stop): the flash is
  untouched. The request is deleted as soon as it has been checked, so after that point the card
  does not try again by itself, and the board carries on as in the previous case. Writing the card
  again restores the request.

## 8. Resets: what restarts and what survives

| Event | SDM | Fabric | Processor |
|---|---|---|---|
| **Power-on, power cycle** | starts over: re-reads SW5, its firmware and the phase-1 from the flash | empty (HPS-first) | starts from the SPL |
| **`reboot` in Linux, `reset` in U-Boot** | keeps running, on the firmware and phase-1 it loaded at power-on | **keeps the loaded core** | reset; the SDM puts the SPL back into on-chip RAM and the chain runs again from step 4 |
| **Loading a core** (step 12) | keeps running | replaced | keeps running |

- The other documents call the middle row a *warm reboot*. In Altera's terms it is an HPS cold reset
  requested through the SDM: TF-A's reset handler sends the SDM a reset command (**Documented**,
  read from TF-A's source). That such a reset reloads only the SPL, and not the SDM's firmware or
  the phase-1, comes from Altera's documentation for the sibling chip families, not for Agilex 5
  itself.
- **After the flash update, a plain reboot is not enough.** It restarts only the processor. Use the
  power cycle the card asks for.
- **A fourth kind of restart: a reload requested through the SDM.** The SDM can be asked to
  reconfigure the whole chip from the flash, which Altera describes as similar to a power-on.
  `sdmflash reconfig 0` sends that request, and the flash update ends with it. The SDM refuses it
  on this board's kind of flash image (**Measured**, 2026-12-04, gate B8), so the card asks for a
  power cycle.
- **A core survives a reboot** (**Measured**). U-Boot loads the Menu core again anyway (step 8),
  this time over a live fabric (**Measured** on the owner's board). Loads from Linux in that situation print
  `bridge enable: Timeout hdskack` from BL31 once and still succeed (**Measured**), so expect the
  same message here.
- **The fabric must be quiet before a reboot.** A reset that cuts off the fabric's memory traffic
  mid-transfer may hang the processor until a power cycle. `S13fabric-quiesce` and the installer
  stop that traffic first.
- **The board's KEY3 button** is an HPS cold reset (Terasic's manual, Table 3-5), and both flash
  images' Quartus projects define the pin for one (`USE_HPS_COLD_RESET SDM_IO11`). It skips Linux's
  shutdown and the quiesce above; we have not tried it.
- **`reboot` from Linux works under TF-A v2.16.0** (**Measured**: every install ends in one, on both
  boards). `reset` at the U-Boot prompt is not recorded on its own
  ([`de25-uboot.md`](de25-uboot.md) §14).

## 9. What can be changed, and what it costs to get wrong

Three classes of consequence:

- **Bench**: the board may not start with any card until its flash is restored from a PC over the
  USB-Blaster socket. Other documents call this *brick-class*. It is always recoverable.
- **Card**: the board does not boot until the card is re-written or the file restored. Other
  documents call this *strand-class*.
- **Harmless**: the worst case is a dark screen or a missing feature.

| Layer | What can be changed | How | If it goes wrong |
|---|---|---|---|
| Switch SW5 | where the SDM loads from | the DIP switch | no start until set back to `001`. Harmless otherwise |
| Flash: SDM firmware, phase-1, SPL | which image the board starts from | the card's first boot (default); or a `.jic` over JTAG | **Bench** |
| | whether the card writes it | delete `de25-qspi/write-on-boot.rpd` before the first boot; or build without `BR2_PACKAGE_DE25_QSPI_IMAGE` | Harmless: the board stays on its current flash |
| Fuses and keys | secure boot | **never; nothing here does** | permanent |
| `u-boot.itb` (TF-A, U-Boot) | the boot loader | replace the file on partition 1 | **Card** |
| U-Boot settings | one boot's behaviour | the serial prompt | Harmless, unless `saveenv` is run: the saved file then overrides every later release (**Card**) |
| Boot core | whether U-Boot loads a core, and which | delete or replace `/media/fat/menu.rbf`; delete `de25-boot/core-trying` to re-arm | Harmless: dark screen, Linux still boots |
| `Image`, the device tree | the kernel | replace in `/media/fat/linux/` (and on partition 1 for the fallback) | **Card** |
| `extlinux.conf` | the fallback boot and its arguments | edit or replace on partition 1 | **Card** |
| The system | `linux/linux.img` on the data partition | replace the file | **Card**; stage 1 prints why it cannot boot |
| Main | `/media/fat/MiSTer` | replace the file | Harmless: no menu, Linux still up |
| Cores | what the fabric runs | add cores built for the same base generation | Harmless if matched. Main is meant to refuse a mismatched core (not shown on a board, step 12). Given straight to the loader, it hangs core loading until the board is restarted |

What **cannot** be changed from the card: the memory timings, the HPS pin setup, the SPL and the SDM
firmware. They belong to the flash image, and a different one is a new base generation.

A few things should never be run on this board, whatever a guide for another board says: any
`flash_program.bat` from Terasic's *demo* folders (they write a fabric-only image with no boot
loader), `flash_erase.bat` as a first step, `saveenv`, and any tool that programs fuses or keys. The
full register of what can leave a board unable to start, with the guard for each, is
[`de25-boot-chain.md`](de25-boot-chain.md) §7.

## 10. When it does not boot: which step failed

Connect the USB-Blaster socket to a PC and open the first of its two serial ports at 115200.

| What you see | The chain stopped at | Look at |
|---|---|---|
| Nothing on serial, with any card | steps 1 to 4: power, SW5, or the flash | SW5 at `001`? Then the flash: [`user/de25-recovery.md`](user/de25-recovery.md) |
| The SPL's banner and `DDR:` lines, then nothing | step 4: the SPL cannot load `u-boot.itb` | the card: re-write it, or try a known-good one |
| `BL31` lines but no U-Boot banner | steps 5 to 6 | a bad `u-boot.itb`; use a known-good card |
| The HPS LED blinks fast forever | step 7 failed after the erase | [`user/de25-recovery.md`](user/de25-recovery.md); the old flash is on the card |
| The HPS LED blinks slowly forever | step 7 stopped before the erase | power-cycle; nothing changed |
| U-Boot runs, HDMI stays dark, Linux boots | step 8 skipped or failed | the `*** DE25: … ***` line on serial; `de25-boot/core-trying` on partition 1; is the flash updated? |
| No `Starting kernel ...` | step 9 | `/media/fat/linux/Image` and the device tree; then partition 1's files (the fallback) |
| A `BOOT FAILED` or `INSTALLER: FAILED` banner | step 10 | the banner names the cause |
| A login prompt but no menu | step 11 | `/media/fat/MiSTer`; `cat /proc/cmdline` for `de25.boot_core=` |

The line-by-line serial checklists are [`de25-uboot.md`](de25-uboot.md) §11 and
[`de25-sdcard.md`](de25-sdcard.md) §7.

## 11. How much of this is proven

| Step | Measured on a board | Still open |
|---|---|---|
| 1 MSEL | boots at `001`; JTAG flashing at `001`, on both boards | JTAG flashing at `111` |
| 2 SDM firmware | a firmware and core version mismatch is refused; the 26.3 firmware runs | — |
| 3 Phase-1 | the factory image is FPGA-first and takes no cores; HPS-first images take cores repeatedly, Altera's 26.3 included | — |
| 4 SPL | Terasic's SPL loads our `u-boot.itb`, 10 of 10, also from the hidden partition; Altera's 26.3 SPL does too | our own SPL (ADR 0039, proposed) |
| 5 TF-A | v2.15.0; v2.16.0 with its four patches | — |
| 6 U-Boot | 2026.10 with `sdmflash`, `qspiread` and `preboot` | — |
| 7 Flash update | the write over the factory flash; an updated flash is recognised and left alone | a power cut during the write; an end without a power cycle |
| 8 Menu core and picture | on every boot; a core whose hash does not match is skipped and Linux boots dark | the other failure branches (sandbox only) |
| 9 Kernel start | from the exFAT `linux/`, and through extlinux | — |
| 10 Stage 1, installer | fresh installs on both boards; the xz payload with 71 cores on the owner's | a power cut on a real card (QEMU only) |
| 11 System, Main | Main adopts the Menu core and reaches the menu from a plain power-on | — |
| 12 Runtime loads | 30 loads with a tester-built pair; core switches from Main over Altera's 26.3 image | a refusal by Main; a hash check in the loader itself |
| Resets | a core survives a reboot; U-Boot reloads the Menu core after it; the SDM refuses a reload request on a standard image; an RSU-layout image does restart the board without a power cycle (one bench run, [ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) §6) | a first boot that restarts itself |

"Measured" means the owner's board, #318's board, or both; the steps say which. The live state table is
[`de25-nano-overview.md`](de25-nano-overview.md) §4, and the open tasks are in
[`de25-nano-tasks.md`](de25-nano-tasks.md).

## 12. Where to read more

| For | Read |
|---|---|
| Where the whole DE25 effort stands | [`de25-nano-overview.md`](de25-nano-overview.md) |
| The same chain as an evidence ledger, and everything that could leave a board unable to start | [`de25-boot-chain.md`](de25-boot-chain.md) |
| The boot loader build, the flash-write audit, the two `preboot` scripts in full | [`de25-uboot.md`](de25-uboot.md) |
| The card's layout, the installer, the serial checklist | [`de25-sdcard.md`](de25-sdcard.md) |
| Why the flash is rewritten, and the bench gates for it | [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) |
| The planned next flash layout, with a restart that needs no power cycle (nothing shipped) | [ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) (on hold), [ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) (proposed) |
| Porting a core | [`de25-framework-docs.md`](de25-framework-docs.md), [`de25-porting-lessons.md`](de25-porting-lessons.md) |
| Base generations and the project's scope | [ADR 0036](decisions/0036-de25-scope-and-base-generations.md), [`de25-quartus.md`](de25-quartus.md) |
| What a host program needs: loading cores, the address map, video | [`de25-fabric-interface.md`](de25-fabric-interface.md) |
| How cores load at runtime, as a guide | [`de25-core-loading.md`](de25-core-loading.md) |
| The core-loading path through the kernel | [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) |
| A user's first boot, and recovery from a PC | [`user/de25-first-boot.md`](user/de25-first-boot.md), [`user/de25-recovery.md`](user/de25-recovery.md) |
| The DE10-Nano's chain, for contrast | [`boot-chain.md`](boot-chain.md) |

Outside this repository: Terasic's DE25-Nano User Manual (§3.1 for SW5, §3.4 for the reset button)
and Getting Started Guide, both in the board's Resource Package; Altera's *Hard Processor System
Booting User Guide: Agilex 3 and Agilex 5 SoCs* and *Device Configuration User Guide: Agilex 5 FPGAs
and SoCs*.
