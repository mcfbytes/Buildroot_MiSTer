# DE25-Nano: where it stands and how it works

**What this covers.** The front page of the DE25-Nano work: what it is, what runs today, how the
board differs from the DE10-Nano, and which document to read next. It is for someone technical who
has not followed the work. Every section links to the document that holds the evidence.

**Status as of 2026-12-28.** A card boots the board to the MiSTer menu and loads cores from files.
Everything published is a test build; there is no user release. The live to-do list is
[`de25-nano-tasks.md`](de25-nano-tasks.md). To port a core, go straight to
[`de25-porting-lessons.md`](de25-porting-lessons.md); to understand a boot, to
[`de25-boot-guide.md`](de25-boot-guide.md). Short answers to common questions, and why things are done
this way: [`de25-faq.md`](de25-faq.md). The rest of the map is in [§7](#7-map-of-the-documents).

Tags: **[V]** verified (the text says where); **[U]** unverified.

---

## 1. The goal, and what runs today

The DE25-Nano is a Terasic board with an Altera Agilex 5 chip: an FPGA and a 64-bit ARM processor
in one package, as the DE10-Nano is with a Cyclone V. The owner's goal: "for a user to be able to
flash an SD-card and boot MiSTer as they currently do with DE10-Nano without having to mess with
JTAG or anything else." The decision record is
[ADR 0036](decisions/0036-de25-scope-and-base-generations.md).

**What runs [V, owner's board, since 2026-12-04].** This repository builds an SD card. From a plain
power-on the bootloader loads the Menu core and shows a picture, Linux starts, Main (the MiSTer host
program) takes over the menu, and other cores load from the card in about two seconds.

**The one step a DE10-Nano does not have.** The factory flash on the board cannot take MiSTer cores.
So a card's first boot rewrites that flash, once, with Altera's stock image for the board, after
saving the old contents to the card. It then asks for one power cycle
([`user/de25-first-boot.md`](user/de25-first-boot.md)). If the write is interrupted, the flash is
restored from a PC ([`user/de25-recovery.md`](user/de25-recovery.md)).

**Cores, 2026-12-26.** The card carries 71 cores and the Menu, every one a pre-release. The list is
`package/de25-cores/de25-cores.mk`, plus `package/de25-menu-core`.

| Cores | From | Seen on a board |
|---|---|---|
| Menu | `Menu_MiSTer` | every boot |
| NES, SNES, N64 | their own repositories | played: picture, sound, controls |
| PSX | its own repository | played, with savestates; sound checked |
| Mega Drive, TurboGrafx-16, Game Boy, Atari 7800, Neo Geo | [`MiSTer-de25-ports`](https://github.com/mcfbytes/MiSTer-de25-ports) | played: picture and sound; controls, except on the Neo Geo |
| Minimig (Amiga) | its own repository | boots AmigaVision; two CD32 games start |
| ZX-Spectrum | Mikhail Zhukov's port | runs; its own release has the tests |
| MemTest | its own repository | long runs without errors |
| 59 more consoles and computers | [`MiSTer-de25-ports`](https://github.com/mcfbytes/MiSTer-de25-ports), whose README lists them | each starts and shows the right picture or runs a program; sound, controls and saves mostly not tried |

The newest test card, `de25-test-20261226`, carries exactly these. Test cards are the `de25-test-*` pre-releases,
made for [issue #318](https://github.com/mcfbytes/Buildroot_MiSTer/issues/318). Not on the card: Saturn, ao486,
Atari 800 and 5200. Some of the cores contain files that allow non-commercial use only.

## 2. The board beside the DE10-Nano

| | DE10-Nano | DE25-Nano | What it means |
|---|---|---|---|
| Processor (HPS) | two 32-bit ARM Cortex-A9 | two Cortex-A76 and two Cortex-A55, 64-bit | the whole userspace is rebuilt for 64-bit; the stock 32-bit Main does not run |
| FPGA | Cyclone V, 41,910 ALMs | Agilex 5, 46,800 ALMs | little spare room: the framework takes about 12,000 to 13,000 ALMs, and the largest ports fill 95 to 96 % ([`de25-porting-lessons.md`](de25-porting-lessons.md) §3.4) |
| FPGA tool | Quartus 17 | Quartus Prime Pro 26.3, free licences | builds some RTL differently, often without an error ([`de25-synthesis-differences.md`](de25-synthesis-differences.md)) |
| What starts the board | the SD card | a 16 MB flash chip on the board, then the SD card | the flash must hold the right image; see the facts below |
| Loading a core | Main writes the FPGA manager's registers | Linux hands the file to the chip's configuration processor, the SDM | about 2 s; a mismatched core is refused ([`de25-core-loading.md`](de25-core-loading.md)) |
| Core SDRAM | add-on module, 3.3 V | 128 MB soldered on, 1.8 V | stricter command timing; DE10 controllers may need changes. A module on the GPIO header has been tried on the bench only ([`de25-addon-sdram.md`](de25-addon-sdram.md)) |
| HPS DDR, shared with Linux | several ports into the FPGA | one port, shared by core, scaler and audio | higher bandwidth, longer wait for each read ([`de25-memory-interfaces.md`](de25-memory-interfaces.md)) |
| Fabric LPDDR4, for the FPGA alone | none | 1 GiB (`DDRAM2`), with a controller of our own | a core can opt in and has it to itself; it calibrates for 1.2 s at each load |
| PLLs | fractional, retuned while running | whole-number ratios, fixed when the core is built, except the HDMI pixel clock | a core's clocks need planning ([`de25-core-clocks.md`](de25-core-clocks.md)) |
| Video | HDMI from the FPGA, plus analog add-ons | HDMI from the FPGA, 1080p class | no analog video, direct video, S/PDIF or user port in the framework: no CRT, and no original controllers (SNAC) |
| ADC (cassette input) | LTC2308 | TLA2518, on header J5 | the framework reads it behind the DE10's ports ([DE25-ADC.md](https://github.com/mcfbytes/Template_MiSTer/blob/de25-framework/docs/DE25-ADC.md)). It passes its simulation; no tape has been read on a board |

**Six facts that explain the rest.**

1. **The chip boots from its QSPI flash, never from the SD card.** The SDM (Secure Device Manager), a
   small processor in the chip, starts first. It can read only the flash or a JTAG cable
   **[V, board wiring]**.
2. **The flash holds the SDM's firmware and a "phase-1"; cores are files.** The phase-1 sets up the
   processor's pins and memory and carries the first-stage loader (SPL). It puts nothing in the
   FPGA fabric. Each core is a separate `.rbf` file on the card. This boot order is called
   "HPS-first".
3. **A core loads only over a matching phase-1 and SDM firmware.** The SDM compares a 32-byte value,
   the HPS IO hash, which depends on the base design and the Quartus version. It also refuses a core
   built for another SDM firmware version **[V, #318]**. So every core is built against one named
   *base generation* ([`de25-quartus.md`](de25-quartus.md) §5). Generation 1
   is Altera's stock 26.3 image, hash `DF9589F2…`.
4. **Terasic's factory flash cannot take cores at all.** It uses the other order, "FPGA-first", and
   refuses every runtime load **[V, #318]**. HDMI is dark under it.
5. **So the card's first boot rewrites the flash, once.** U-Boot does it through the SDM, before
   Linux starts ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md)).
6. **The board powers on with an empty FPGA.** U-Boot loads the Menu core on every boot, or there
   would be no picture. A warm reboot keeps the loaded core; a power cycle clears it **[V, #318]**.

## 3. The boot chain

```mermaid
flowchart TD
  subgraph flash["Board flash (QSPI)"]
    SDM["1. SDM firmware<br/>Altera"] --> SPL["2. Phase-1 and SPL<br/>Altera's stock 26.3 image"]
  end
  subgraph p1["Card partition 1: FAT, DE25BOOT"]
    ITB["3. u-boot.itb<br/>TF-A BL31 + U-Boot"]
    FL["First boot only:<br/>rewrite the flash, ask for a power cycle"]
    CORE["4. Every boot:<br/>check and load the Menu core, show a picture"]
  end
  subgraph p2["Card partition 2: exFAT, MiSTer_Data = /media/fat"]
    LIN["5. linux/Image, then linux/linux.img"]
    MAIN["6. Main"]
    CORES["Other cores, loaded at runtime"]
  end
  SPL --> ITB
  ITB -.-> FL
  ITB --> CORE --> LIN --> MAIN --> CORES
```

| # | Link | Stored in | What it is | Run on a board |
|---|---|---|---|---|
| 1 | SDM firmware | flash | Altera's 26.3, written by the first boot (Terasic's before that) | **[V, owner's board]** |
| 2 | Phase-1 and SPL | flash | Altera's stock `ghrd.hps.jic`, unmodified. An SPL of our own is proposed in [ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) | **[V, owner's board]** |
| 3 | `u-boot.itb` | card, FAT p1 | built here: TF-A's BL31 (the resident firmware that relays requests to the SDM) and mainline U-Boot | **[V]** under Terasic's SPL and Altera's |
| 4 | Menu core | card, `/media/fat/menu.rbf` | loaded by U-Boot after its hash is checked against the flash. A refused load still boots Linux, with a dark screen | **[V, owner's board]**, every boot |
| 5 | Linux | card, exFAT p2 | `linux/Image` and its device tree; the root is `linux/linux.img`, as on the DE10. A copy on p1 serves the install boot and recovery | **[V, owner's board, 2026-12-17]** (`921fb16`) |
| 6 | Main and cores | card, exFAT p2 | a prebuilt Main (`package/de25-main`); `package/de25-fpga-load` gives it the kernel's FPGA loader | **[V, owner's board]** |

A brand-new card also runs an installer once, inside step 5: it formats p2 to the card's size and
copies the system there. Step by step, with what can be changed where:
[`de25-boot-guide.md`](de25-boot-guide.md). The evidence and what could leave a board unable to
start: [`de25-boot-chain.md`](de25-boot-chain.md).

**The running system.** What a core and Main see once everything is up:

```mermaid
flowchart LR
  subgraph HPS["ARM side: Linux"]
    MAIN["Main"]
    FB["/dev/fb0: menu and OSD picture"]
    LOAD["de25-fpga-load, then BL31, then the SDM"]
  end
  subgraph FPGA["FPGA: one core file"]
    SHELL["DE25 framework:<br/>link, scaler, audio, HDMI"]
    EMU["The core (emu)"]
  end
  HDDR[("1 GiB LPDDR4<br/>shared with Linux")]
  FDDR[("1 GiB LPDDR4<br/>FPGA only: DDRAM2")]
  SD[("128 MB SDRAM")]
  MAIN -- "LW bridge: registers" --> SHELL
  MAIN -- "/dev/mister/ddr-aperture" --> HDDR
  MAIN --> FB --> HDDR
  MAIN --> LOAD -- "loads the file" --> FPGA
  SHELL --- EMU
  SHELL --- HDDR
  EMU --- SD
  EMU -. "optional" .- FDDR
  SHELL --> HDMI["HDMI"]
```

What a host program needs to load and talk to a core:
[`de25-fabric-interface.md`](de25-fabric-interface.md). The memory map Linux publishes:
[`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7. The framework itself lives in
another repository; [`de25-framework-docs.md`](de25-framework-docs.md) says where.

## 4. Where things stand

**Tester's board** = one remote DE25-Nano, issue #318. **Owner's board** = on the bench since
2026-12-04. A result on one board is one board.

| Piece | State | Where shown |
|---|---|---|
| TF-A and U-Boot under the factory SPL | 10 of 10 cold boots | tester, 2026-11-24 |
| The same under Altera's 26.3 SPL | every boot | owner, since 2026-12-04 |
| First-boot flash write | wrote generation 1 over the factory flash; ends with a power cycle | owner, 2026-12-04 |
| The card on a flash that already holds generation 1 | reads it, writes nothing, boots on | owner, 2026-12-08 (`15c64cc`) |
| Card installer, today's layout (payload on p2, kernel on the exFAT) | installed from a fresh card, including from the factory SPL | owner, 2026-12-17 (`921fb16`), 2026-12-18 (`de25-test-20261218`) |
| The same with an xz-compressed payload and 71 cores | installed from a fresh write in 3 to 4 minutes; all 144 core and Menu files read back identical | owner, 2026-12-26 (`de25-test-20261226`) |
| The same with the payload parked at the end of the card (2026-12-28) | QEMU only | QEMU |
| Installer, power cuts | finishes after a cut at any of eight points in QEMU; no cut tried on hardware | QEMU |
| U-Boot's Menu load and picture | every boot. It refused a core when it could not match the flash's hash | owner; the refusal 2026-12-04 over the factory flash, and 2026-12-17 ([ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) §6) |
| Runtime loads, bench module | 20 in a row, then one after each of 10 warm reboots | tester, 2026-11-26 |
| Runtime loads, our loader | 58 of 58 with the sensors being read without a pause | owner, 2026-12-23 ([`de25-kernel-config.md`](de25-kernel-config.md) §4.1) |
| Runtime loads while the CPU clocks change under full load | hung now and then until TF-A patch `0004`; with it 245 of 245 in four runs | owner, 2026-12-24 ([`de25-cpu-clocks.md`](de25-cpu-clocks.md) §3, §4) |
| Main | reaches the menu from a plain power-on and loads other cores | owner, since 2026-12-04 |
| HDMI modes other than 1080p60 | the framework sets the pixel clock per mode ("route A"); every pinned core is built on it (ZX-Spectrum since 2026-12-28). Seen on a screen: 1280x720 and 1920x1080 at 60 Hz, with ZX-Spectrum. No list of tried modes exists | framework and core releases; tester, 2026-12-16 |
| Temperature and voltage sensors | on again, after a fix in TF-A | owner, 2026-12-23 (`155003f`) |
| CPU speeds | the chip's rated speeds: 833 or 1250 MHz (A55), 933 or 1400 MHz (A76), by a cpufreq driver of our own. Top speed all the time since 2026-12-28; the card of 2026-12-26 starts at the lower one | owner, 2026-12-24 (`29d4495`), 2026-12-28 |
| MAC address | made from the FPGA's chip ID, so a board keeps it with every card | owner, 2026-12-24 (`7068637`), 2026-12-26 on the published card |
| Same userspace as the DE10 | Wi-Fi, Bluetooth, Samba, SSH and the rest are built from the same package lists; no per-feature hardware audit has been done on this board | build |
| Updater for the operating system | not built: write a new card, or replace files by hand | — |

**Known limits**

- **One manual power cycle** after the flash write: the SDM refuses to reload the chip.
- **The card can write the flash only once.** The new image gives the flash to the ARM side, and the
  SDM then refuses writes. A later change to the flash needs JTAG
  ([ADR 0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) §1).
- **A core the SDM refuses through Linux** left the kernel's service layer hung until a reboot
  (tester, 2026-12-01). U-Boot checks the hash before its own load. The kernel loader does not, so a
  host program must check first. TF-A patches `0003` and `0004` (2026-12-23 and 12-24) retry a refusal and
  end a load that has stopped. A core with the wrong hash has not been tried again since.
- **A core that uses the FPGA's own LPDDR4 may fail to start.** N64 and PSX did in 2 of about 100 loads
  (owner, 2026-12-24); loading again helped. The framework has had a fix since that day; no count
  of loads with it is recorded ([`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md)).
- **After a warm reset**, the first load prints `S2F/LWS2F bridge enable: Timeout hdskack` and still
  succeeds (tester; not explained).

## 5. Gates and open work

The bench gates for the flash image come from
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) §4 and §5:

| Gate | Question | State, 2026-12-28 |
|---|---|---|
| B0 | does the two-stage card boot on the factory flash? | **pass** (a–c). (d), the Windows view, was seen on 2026-12-17 with the new layout: Windows 11 shows both partitions |
| B1 | fuse status | not read |
| B2 | do cores load over an HPS-first image, and after warm reboots? | **pass** |
| B2b | does the hash hold across separate compiles? | test 1 **pass**. Test 2 not run as named, but the Menu and all 71 cores on the card were built separately, carry the hash, and load. Closing it is the owner's call |
| B3 | a write from Linux | replaced on 2026-12-01: U-Boot writes, through the SDM |
| B4 | write time, order, and the window in which a power cut needs JTAG | the whole update takes about 3 minutes (test card notes); the window is not measured |
| B5 | does an RSU layout fit and build? | **yes:** built (ADR 0037 G2) and booted (ADR 0039 R1, 2026-12-17). RSU is Altera's flash layout with a fallback image and update slots |
| B6 | our own SPL | not built; proposed in ADR 0039 |
| B7 | redistribution terms | Altera's stock image ships under its baseline licence (MIT-style, Altera devices only) |
| B8 | can the board restart itself after the write? | **no** on the factory image and on generation 1. **Yes** on an RSU layout, once, from U-Boot (ADR 0039 R2) |
| B9 | can the card write the flash a second time? | **no** on generation 1 |

**What stands between the test cards and a user release:** a power-cut campaign on the flash write, the decision on
whose SPL goes in the flash, hardened network settings on the card ([ADR 0031](decisions/0031-secure-by-default-network-posture.md)),
the recovery guide rehearsed end to end with times, the pairing check in the loader, and a way to
update an installed card.
[ADR 0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) (Proposed) would remove the
power cycle for later updates and give the card a single visible partition. Tasks and order:
[`de25-nano-tasks.md`](de25-nano-tasks.md).

## 6. Two boards

| Board | Role |
|---|---|
| The owner's | everything destructive or visual: the flash write, JTAG reflashes, HDMI, core bring-up, the power-cut campaign |
| The tester's (#318) | the second unit: gave the first boot, install and core-load results, and runs the test cards |

The boards differ. The Si5332 clock chip answers on the FPGA's camera I2C bus on the owner's board
and not on the tester's. It seems to be connected on revision C boards only, which is what testing in the
wild has shown and Terasic has not confirmed. So the framework treats it as optional
([`de25-si5332-overview.md`](de25-si5332-overview.md)).

## 7. Map of the documents

Pick your row, then read down.

### For users

| Document | What it gives you |
|---|---|
| [`de25-faq.md`](de25-faq.md) | short answers: what works, what does not, and why it is done this way |
| [`user/de25-first-boot.md`](user/de25-first-boot.md) | what a new card does to the board, and what the lights mean. Draft: some times are missing |
| [`user/de25-recovery.md`](user/de25-recovery.md) | restoring the flash from a PC. Draft |

### For someone porting a core

| Document | What it gives you |
|---|---|
| [`de25-porting-lessons.md`](de25-porting-lessons.md) | **start here:** the checklist, the Quartus Prime Pro traps, the board faults six ports hit and how each was found |
| [`de25-simulation.md`](de25-simulation.md) | checking a port before its first build: simulators that work, benches that prove something, a checklist |
| [`de25-framework-docs.md`](de25-framework-docs.md) | where the framework is, and its own porting guide, PLL, video-clock, Genlock, bridge and mailbox documents; the documents of the ports repository |
| [clock-fitting.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/clock-fitting.md), [clock-math.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/clock-math.md) (ports repository) | from a machine's clocks to PLL settings, and how close an integer PLL can get |
| [de25-clocks.md](https://github.com/mcfbytes/MiSTer-de25-ports/blob/main/de25-clocks.md) (ports repository) | every released core's clock against the DE10-Nano's |
| [`de25-quartus.md`](de25-quartus.md) | which Quartus, the two licences, the version freeze, what a core build must do |
| [`de25-synthesis-differences.md`](de25-synthesis-differences.md) | RTL that Quartus Prime Pro builds differently from Quartus 17, and how to check a core |
| [`de25-memory-interfaces.md`](de25-memory-interfaces.md) | every memory path on both boards: speed, sharing, and what to put on which port |
| [`de25-ddr-latency.md`](de25-ddr-latency.md) | DDR latency measured on both boards, what it costs the N64, and the plan. The current word on the subject |
| [`de25-fabric-lpddr4.md`](de25-fabric-lpddr4.md) | the FPGA-only memory (`DDRAM2`): the memory IP, bench figures, design |
| [`de25-core-clocks.md`](de25-core-clocks.md) | a core's PLLs: the PSX video clock that never locked, and the rule for a port |
| [`de25-psx-sdram-port.md`](de25-psx-sdram-port.md) | a worked example: moving a fast SDRAM controller to the 1.8 V chips |
| [`de25-bench-methods.md`](de25-bench-methods.md) | loading, measuring and photographing a core under test from a shell |
| [`de25-addon-sdram.md`](de25-addon-sdram.md) | bench notes: MiSTer's SDRAM module on the DE25's GPIO header. No released core uses it |
| [`de25-si5332-overview.md`](de25-si5332-overview.md) | the clock chip behind smooth HDMI, in plain words |
| [`de25-si5332.md`](de25-si5332.md), [`de25-clocks-inventory.md`](de25-clocks-inventory.md) | the same in register detail; every clock on the board and the options studied. The chip facts and pin tables are current; the option studies are of 2026-12-09, before route A was built |

### For someone working on the OS or a host program

| Document | What it gives you |
|---|---|
| [`de25-boot-guide.md`](de25-boot-guide.md) | **start here:** the boot, one step at a time, assuming only DE10 knowledge |
| [`de25-core-loading.md`](de25-core-loading.md) | how a core reaches the FPGA, why other ports used the flash or a reboot, and the log of how this path was proven |
| [`de25-fabric-interface.md`](de25-fabric-interface.md) | the contract for a host program: loading, rules around a load, address map, video block |
| [`de25-boot-chain.md`](de25-boot-chain.md) | the boot as an evidence ledger, and what would brick or strand a board |
| [`de25-uboot.md`](de25-uboot.md) | building TF-A and U-Boot, their patches, the flash update and the boot-time core load in full |
| [`de25-sdcard.md`](de25-sdcard.md) | the card's layout, its build, the installer and its tests |
| [`de25-cpu-clocks.md`](de25-cpu-clocks.md) | the processor clocks, changing them at run time, and the core loads that hung |
| [`de25-kernel-config.md`](de25-kernel-config.md), [`de25-dts-rationale.md`](de25-dts-rationale.md) | why each kernel option and each device-tree node is the way it is |
| [`linux-patches/README.md`](../board/mister/de25nano/linux-patches/README.md) | the kernel patches the DE25 carries |
| [`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) | the kernel's reconfiguration path in depth; §12 holds the bench results |
| [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7 | the `/dev/mister` nodes and the memory map |
| [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) | desk study, partly tested since: vendor kernels against mainline |
| [`ci.md`](ci.md#de25-manual-lane) | the manual build lane. It has not yet produced a release |
| [`de25-nano-tasks.md`](de25-nano-tasks.md) | what is open and what is done |

### Decisions

| ADR | Decides | Status |
|---|---|---|
| [0027](decisions/0027-de25-nano-multi-board-readiness.md) | same repository, manual CI lane, release namespace | Accepted, amended by 0036 |
| [0029](decisions/0029-de25-implementation-path.md) | the first build's shape: mainline kernel, TF-A, U-Boot | Accepted 2026-12-28, as the record of the first build; partly replaced by 0034 to 0036 |
| [0034](decisions/0034-de25-fpga-service-path.md) | fix the FPGA path in TF-A, keep the kernel plain | Accepted 2026-12-28 |
| [0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) | the first boot writes the flash once | Accepted 2026-12-28 |
| [0036](decisions/0036-de25-scope-and-base-generations.md) | the goal, and base generations | Accepted 2026-12-28; generation 1 declared |
| [0037](decisions/0037-de25-generation-2-sdm-owned-flash-rsu.md) | a second flash generation with update slots | On hold |
| [0039](decisions/0039-de25-own-spl-rsu-flash-from-the-pipeline.md) | our own SPL and an update-slot flash, built in CI | Proposed; two of seven gates ran |

### Proposals, finished plans and history

Correct for their dates and kept because other documents cite them. Do not take a current status
from these.

| Document | What it is |
|---|---|
| [`de25-memory-layout-proposal.md`](de25-memory-layout-proposal.md) | desk study: another layout for the shared DDR. Not adopted |
| [`de25-ddram2-publication-plan.md`](de25-ddram2-publication-plan.md) | finished plan: how `DDRAM2` and the PSX core were published on 2026-12-07 |
| [`de25-base-image.md`](de25-base-image.md) | why this repository no longer holds FPGA source |
| [`de25-nano-plan.md`](de25-nano-plan.md) | the 2026-08 readiness plan, with what became of each decision point |
| [`de25-implementation-path.md`](de25-implementation-path.md) | the 2026-08 desk analysis behind ADR 0029 |
| [`de25-reference-implementation.md`](de25-reference-implementation.md) | what a third-party port's sources showed in 2026-08 |
| [`de25-patch-portability.md`](de25-patch-portability.md) | the 2026-08 audit of the DE10 kernel patches |
| [`de25-readiness-ledger.md`](de25-readiness-ledger.md) | the 2026-08 list of DE10 assumptions in scripts and CI |
| [`de25-history.md`](de25-history.md) | the dated record: phases, waves, and text moved out of live documents |
