# The MiSTer HPS<->FPGA interface in the device tree

How the DE10-Nano's fixed HPS<->FPGA resources are described in its device tree, what each
node maps and with which page attribute, the evidence for every address, what is left out and
why, and how userspace uses each node. The DTS itself carries only a header line per node group
and the one-line hazards that must sit next to a node; everything else is here.

Patches (shared by the 6.18 and RT lines; the beta `series` symlinks them):

| patch | what |
|---|---|
| `linux-patches/0072-dts-de10nano-MiSTer-fpga-interface.patch` | the device-tree description below |
| `linux-patches/0045-uio-writecombine.patch` | `UIO_MEM_PHYS_WC` + the `mister,map-writecombine` property parse in `uio_pdrv_genirq` |
| `linux.config` | `CONFIG_UIO=y`, `CONFIG_UIO_PDRV_GENIRQ=y`, `CONFIG_CMDLINE="uio_pdrv_genirq.of_id=generic-uio"` + `CONFIG_CMDLINE_EXTEND=y` |
| `rootfs-overlay/etc/udev/rules.d/65-mister-uio.rules` | the `/dev/mister/*` symlinks; `scripts/ci-tests.sh` checks it names exactly the DT's UIO nodes |

**Naming: one name per device.** The UIO name is `mister_<name>`; udev adds `/dev/mister/<name>`
with `_` as `-`. IRQ nodes are `mister_f2h_irq<N>`, N the hardware f2h line, at
`/dev/mister/irq/f2h-irq<N>`, the only path for a line: no role aliases. The one udev alias is
`/dev/mister/fb` (§5). 0072 replaced the beta-only
`0043-dts-uio-doorbells` and `0044-dts-uio-fpga-regions` and renamed their nodes to this scheme
(`mister_doorbell<k>` is now `mister_f2h_irq<k+7>`, `mister_lw_window` is `mister_lw_bridge`).
The target is the MiSTer kernel fork (`scripts/export-kernel-tree.sh`);
mainline would want a real binding and driver instead of `generic-uio`, which is out of scope.

**Stock Main_MiSTer is unaffected.** It maps everything through `/dev/mem`, which these nodes do not
touch. The reserved-memory tiles lie outside `memblock.memory` under `mem=511M`, so ARM's
`pfn_valid()` (`arch/arm/mm/init.c:126-145`, which tests `memblock.memory`, not `no-map`) and
therefore every `/dev/mem` page attribute are what they were. A UIO client written against the
0043/0044 names needs the rename (§2.3).

## 1. The tree

```
/reserved-memory                      no-map tiles, 0x1ff00000..0x3fffffff, no overlap
    mister-ddr-low@1ff00000           0x000ff000   DDR above mem=511M (A2065 window et al.)
    mister-handoff@1ffff000           0x00001000   U-Boot handoff / reboot-flag page
    mister-scaler@20000000            0x01800000   ascal scaler, 3 slots
    mister-core@21800000              0x00800000   core-owned
    mister-fb@22000000                0x01800000   HPS framebuffer   <- MiSTer_fb memory-region
    mister-core@23800000              0x1c800000   core-owned, to the top of the aperture
    (RT line only: ramoops@1fe00000, patch 0046)
/MiSTer_fb@22000000                   + memory-region = <&mister_fb_mem>
/soc/sram@ffff0000 (&ocram)           + mister-ocram@0, 0x0000..0xefff, beside 0004's flags-sram@f000
/mister                               simple-mfd, ranges
    lw-bridge@ff200000                mister_lw_bridge      SO, never WC        H-1
    h2f-bridge@c0000000               mister_h2f_bridge     SO                  H-1, whole window
    fpga-mgr@ff706000                 mister_fpga_mgr       SO                  GPO +0x10, GPI +0x14
    ddr-aperture@20000000             mister_ddr_aperture   WC (with 0045)
    ddr-low@1ff00000                  mister_ddr_low        SO, two maps
    ocram@ffff0000                    mister_ocram          SO, 60 KiB          warm-boot SPL image
    fabric-irqs                       simple-mfd, interrupt-parent = <&intc>
        f2h-irq1 .. f2h-irq63         mister_f2h_irq1 .. mister_f2h_irq63
```

0072 appends a second `/ { ... };` block at the end of the DTS instead of editing nodes in place.
dtc merges it into `/reserved-memory` and `MiSTer_fb@22000000`, so the patch applies with or
without the RT line's ramoops node (0046) and whatever size `MiSTer_fb`'s own `reg` has.

`/mister` and `fabric-irqs` are `simple-mfd`, not `simple-bus`: the IRQ nodes carry no `reg`, which
dtc's `simple_bus_reg` check flags under `W=1`, and `simple-mfd` is populated by
`of_platform_default_populate()` the same way. The group sits at the root, not under
`soc/bus@ff200000` (`&fpga`), which belongs to the FPGA image's own overlay. Overlapping `reg`
between the two is no conflict: neither the bus nor `uio_pdrv_genirq` requests its region.

## 2. Evidence, per node

Evidence rows were re-read at the sources they cite. Legacy = `Main_MiSTer_master`; core RTL = the published
`sys/` template, quoted from `NES_MiSTer/sys/` (identical lines in every core the map lists).

### 2.1 Reserved memory

| tile | base | size | evidence / arithmetic |
|---|---|---|---|
| ddr-low | `0x1ff00000` | `0xff000` | `mem=511M` = `0x1ff00000` is the kernel's top (`board/mister/de10nano/uboot.env:80,99`). The minimig A2065 flat window is `0x1ff00000` + 64 KiB (`support/minimig/minimig_a2065_ddr3.h:17`); the tile runs to the handoff page. |
| handoff | `0x1ffff000` | `0x1000` | legacy `fpga_io.cpp:398,601` `shmem_map(0x1FFFF000, 0x1000)`; U-Boot `fpgaload` clears it (`uboot.env:92`). |
| scaler (shared) | `0x20000000` | `0x1800000` | `sys_top.v:716-721` `RAMBASE 0x20000000`, `RAMSIZE 0x800000` (`0x200000` under `MISTER_SMALL_VBUF`, SNES); ascal triple-buffers at `base + b*RAMSIZE` (`ascal.vhd:436-443`): 3 x 8 MiB = 24 MiB. Shared: stock SNES (`MISTER_SMALL_VBUF`, 6 MiB of slots) starts its MSU data track at `0x20600000`, inside this tile. |
| core (lo) | `0x21800000` | `0x800000` | the gap between the scaler's end and the framebuffer; core-owned (SNES MSU, Jaguar, ...). |
| fb (shared) | `0x22000000` | `0x1800000` | `MiSTer_fb@22000000` (`0004`); legacy `video.cpp:37` `FB_ADDR = 0x20000000 + 32 MiB` and `:2414` maps `FB_SIZE*4*3` = 1920*1080*12 = `0x17BB000`, rounded up to 24 MiB, below the Menu core's wipe at `0x24000000`. Shared: stock SNES resumes its MSU track at `0x22800000`, past the 8 MiB hole (legacy `user_io.cpp:2882-2888`). Its upper 16 MiB is shared too: the SPARCstation 20 boot PROM `0x22f00000-0x22f7ffff` and RAM from `0x23000000` live there, as do, on stock, the SNES/SGB MSU track and legacy's `video_menu_bg` buffers `0x227e9000-0x237bafff`; the HD OSD client and the fb mode clear stay below `0x22800000`. |
| core (hi) | `0x23800000` | `0x1c800000` | the rest: `0x40000000 - 0x23800000`. |

The tiles sum to `0x00100000 + 0x20000000` exactly (`0xff000 + 0x1000 + 0x1800000 + 0x800000 +
0x1800000 + 0x1c800000`) and are adjacent, `0x1ff00000` to `0x40000000`. They must not overlap: `of_reserved_mem` reports overlap as an error.

**Why carve-outs at all:** `memory@0` declares 1 GiB and only U-Boot's `mem=511M`, which this repo
does not own, kept the kernel out of the aperture. Lose that token and a write-combined user mapping
of the aperture would alias pages the kernel maps cacheable, which ARMv7 leaves UNPREDICTABLE.
With `no-map` the DTB alone keeps the kernel out.

**"Shared" tiles are reserved from the kernel, not from cores.** A client may move the SNES MSU
track above the fb tile; stock keeps it inside both tiles.

**The framebuffer tile is 24 MiB and matches 0071's `reg`** (`0x22000000 + 0x1800000`, PR #297).
The driver reads its `reg`, not the `memory-region` (`MiSTer_fb.c` is untouched here), so until 0071
lands the 8 MiB stock `reg` simply sits inside the tile. Merge order between the two is free.

### 2.2 The `/mister` windows

| node | base | size | attribute | evidence |
|---|---|---|---|---|
| lw-bridge | `0xff200000` | `0x200000` | SO | U-Boot `base_addr_ac5.h:45` `SOCFPGA_LWFPGASLAVES_ADDRESS`; mainline `socfpga.dtsi` `fpga: bus@ff200000` |
| h2f-bridge | `0xc0000000` | `0x3c000000` | SO | U-Boot `base_addr_ac5.h:9` `SOCFPGA_FPGA_SLAVES_ADDRESS 0xc0000000`; the window ends at the STM, `:10` `0xfc000000`: `0xfc000000 - 0xc0000000 = 0x3c000000` (960 MiB) |
| fpga-mgr | `0xff706000` | `0x1000` | SO | legacy `fpga_base_addr_ac5.h:49`; GPO at `+0x10`, GPI at `+0x14` (`fpga_manager.h:17-18`) |
| ddr-aperture | `0x20000000` | `0x20000000` | WC with 0045, else SO | the HPS view of FPGA DDR, `0x20000000 \| (x & 0x1FFFFFFF)`; the f2sdram ports |
| ddr-low | `0x1ff00000` / `0x1ffff000` | `0xff000` / `0x1000` | SO | as the two tiles above; map0 / map1 |
| ocram | `0xffff0000` | `0xf000` | SO | `socfpga.dtsi` `ocram: sram@ffff0000`, 64 KiB; the top page stays out (§2.4) |

**H-1 (LW and h2f).** An access to an offset no fabric slave decodes never completes: the SoC
hard-hangs with no fault, no panic, no console output, power cycle only. Seen three times on
silicon, all reads; a write also waits for a fabric response, so presume it equally lethal. The
menu core decodes nothing in the LW window. **On the h2f window it is the whole window:** every
core checkout on this host (48 `sys/sysmem.sv` copies) instantiates `cyclonev_hps_interface_hps2fpga`
with only `port_size_config` and no slave (`NES_MiSTer/sys/sysmem.sv:398-402`), so no offset answers (`port_size_config` `2'b11` in every copy). The node is kept as a root-only
H-1 trap, describing the hardware, not as a usable window. Mapping is safe; touching is not. A consumer
touches only offsets the loaded core declares; "probe to see what answers" is destructive,
diagnostics included. No signal is ever delivered, so a SIGBUS guard cannot help.

**Never write-combine LW or h2f.** WC is Normal memory, which ARMv7 may read speculatively; a WC
mapping of an H-1 window could hang the SoC off a mispredicted path with no program access at all.
That is why `mister,map-writecombine` is per node and the aperture is a node of its own.

**fpga-mgr is shared with the kernel's `fpgamgr0`** (`altr,socfpga-fpga-mgr`,
`CONFIG_FPGA_MGR_SOCFPGA=y`), which claims the page. That driver touches it only for an `fpga_mgr`
write, and Main programs the FPGA itself, so this is the same sharing `/dev/mem` has always had.
`uio_pdrv_genirq` does not request the region, so the two do not collide at probe.

**Bridges are not enabled from the DT.** U-Boot's `fpgaload` runs `bridge enable`
(`uboot.env:92`) and Main's bridge sequencer owns the enable order (mmio-windows §1, rows 4-7);
`fpga_bridge0..2` stay as `0004` left them, with no `bridge-enable` property.

### 2.3 Fabric-to-HPS interrupts

`sys_top.v:573-576`: `wire [63:0] f2h_irq = {video_sync,HDMI_TX_VS};` into
`cyclonev_hps_interface_interrupts .irq(f2h_irq)`. Line N of that vector (N = 0..63; Quartus'
`f2h_irq0[31:0]` is N = 0..31, `f2h_irq1[31:0]` is N = 32..63) is GIC SPI cell `40 + N`, i.e.
cells 40..103. The cell is the SPI index, not the INTID (INTID = cell + 32). The existing
`MiSTer_fb` node uses the same convention: cell 40 = `HDMI_TX_VS`.

| N | cell | node / uio name | trigger | evidence |
|---|---|---|---|---|
| 0 | 40 | none (MiSTer_fb) | edge (fb driver) | `HDMI_TX_VS`, owned by `MiSTer_fb` (`0004`); the only f2h line a kernel driver claims in either DTB |
| 1 | 41 | `f2h-irq1` / `mister_f2h_irq1` | EDGE_RISING | `video_sync` (`sys_top.v:1532-1542`): high for one line at the sync line, a pulse with no ack register; measured 60.17 Hz on silicon |
| 2..7 | 42..47 | `f2h-irq2..7` / `mister_f2h_irq2..7` | LEVEL_HIGH | tied 0 in every published core; platform reserve (audio watermark, CEC) per the allocation policy |
| 8..15 | 48..55 | `f2h-irq8..15` / `mister_f2h_irq8..15` (doorbell pool) | LEVEL_HIGH | the doorbell pool; `TurboGrafx16_MiSTer/sys/mister_cd_ring.v:158` `doorbell ... level, LEVEL_HIGH -> f2h_irq[8]` |
| 16..63 | 56..103 | `f2h-irq16..63` / `mister_f2h_irq16..63` | LEVEL_HIGH | tied 0 in every published core |

**Trigger types follow the fabric.** A doorbell is backed by a cause register the FPGA holds high
until userspace acknowledges it; edge would lose a second event raised before the first is acked,
level cannot. `video_sync` is a pulse, so edge. Lines no core drives take the doorbell convention,
and a core that drives one must follow it.

**Lines nobody drives never fire, and no line can storm.** `uio_pdrv_genirq_handler()` calls
`disable_irq_nosync()` on every interrupt and only `irqcontrol(1)` (userspace writing a 1 to
`/dev/uioN`) re-enables it (`drivers/uio/uio_pdrv_genirq.c`); for level lines the probe sets
`IRQ_DISABLE_UNLAZY`, so the line is truly masked while the cause is cleared. A line a buggy core
holds high fires once and stays masked until someone re-arms it. Measured: pool nodes on undriven
lines recorded zero events and zero initial count across 42 s of armed polling (the 0043 rig run).
`f2h-irq1` is edge-triggered, so its disable is lazy: the first `video_sync` edge fires the handler
and is masked, a later one only sets `IRQS_PENDING` and masks the line at the GIC, uncounted
(`handle_edge_irq()` returns before `kstat_incr_irqs_this_cpu()`), and is replayed on the first arm.
With no consumer `/proc/interrupts` shows 1 (measured on 7.3.4 RT
on the rig), and **the first armed `read()` may return a stale
vsync: discard the first event after arming** (§5).

**Every line fires once per FPGA reprogram.** Lines 2..63 read 0 only until the first core load:
reprogramming the FPGA fires every f2h line once, and the kernel then masks each until a program
arms it, so after any core load all 63 lines read 1 in `/proc/interrupts` (measured, same record).

**One IRQ thread per node.** UIO requests each line with `request_threaded_irq()`, so every node
has an `irq/NN-mister_f2h_irqN` kthread at `SCHED_FIFO` 50; on the RT kernel forced threading
doubles that: 126 threads, measured (63 primary + 63 forced-thread secondaries). They sleep unless
their line fires and cost about 1-1.5 MB in all; on 6.18 they are new. Measured on RT, all 126 had
`Cpus_allowed_list` 0, following the GIC effective affinity, with nothing pinning them; they must
stay off the RT CPU (CPU 1) (§6).

**Each claim is exclusive.** `uio_pdrv_genirq` refuses `IRQF_SHARED`, so a node takes its line from
any future in-kernel consumer; such a consumer deletes that one node.

**Why line 0 has no node.** `MiSTer_fb` requests it with `IRQF_SHARED` (`MiSTer_fb.c:357`) while
`uio_pdrv_genirq` requests without it, so whichever probes second fails to get the line; and even
if both held it, the UIO handler masks the line on every fire until userspace re-arms it, which
would starve the framebuffer's vsync.

**The doorbell pool has no alias.** Pool ordinal k (1..8) is f2h line k+7, SPI cell k+47
(`TurboGrafx16_MiSTer/sys/sys_top.v:590-591`: f2h_irq[8] is doorbell 1). Which lines a core uses
is a contract between that core and its client, so a client opens `irq/f2h-irq<k+7>` itself. The
`/dev/mister/doorbell/<k>` symlinks went 2026-11-25, with no consumer; `ci-tests.sh` keeps them out.

### 2.4 The on-chip RAM (`mister_ocram`)

The HPS's 64 KiB OCRAM is the data plane of the fpga2hps mailboxes: the fabric reaches it as an AXI master, the host
maps it. The node and the reserved child are one pair:

- **The kernel's own node is `mmio-sram` over all 64 KiB** (`socfpga.dtsi` `ocram: sram@ffff0000`).
  `drivers/misc/sram.c` maps it (`devm_ioremap_resource_wc`, which also claims the region) and
  pools every byte not covered by a `reg`-only child; such a child is reserved, never mapped,
  exported or cleared (`sram_reserve_regions()`). `0004`'s `flags-sram@f000` holds the top page;
  `mister-ocram@0` holds `0x0000..0xefff`, so the pool is empty and no in-kernel user can take a
  byte the host and fabric own. The two children are adjacent and do not overlap (overlap is a
  probe error there).
- **Nothing in this image allocates from that pool today.** Its two socfpga users are the
  suspend-to-RAM self-refresh copy (`arch/arm/mach-socfpga/pm.c`, built only with
  `CONFIG_SOCFPGA_SUSPEND`) and the Altera EDAC's OCRAM error-injection buffer
  (`drivers/edac/altera_edac.c` `ocram_alloc_mem()`, `CONFIG_EDAC_ALTERA_OCRAM`); both are unset on
  6.18 and RT. Enabling either later fails soft (an allocation error at its init or trigger), never
  a write into the mailbox. The SMP trampoline goes to DDR address 0 (`platsmp.c`), not OCRAM.
- **Warm boot uses the low bytes.** The SPL is linked at `0xffff0000` (`CONFIG_SPL_TEXT_BASE`) and
  stays resident (46,386 B in the 2026.07 build), and U-Boot arms warm boot from OCRAM
  (`misc_gen5.c` `arch_early_init_r()`, `0xae9efebc` into `romcodegrp.warmramgrp.enable`). The
  kernel never clears a reserved child, so this change leaves both as they were; a client clears
  the enable before its first store, which is the one-line hazard on the node.
- **The map stops at `0xf000`.** The top page is the boot ROM's workspace and `flags-sram`; the
  UIO map (60 KiB, page-aligned) cannot reach it, and `uio_mmap_physical()` refuses a longer map.
- **SO, as `/dev/mem` gives it.** Under the kernel's WC pool mapping the user mapping is a second,
  strongly-ordered alias of plain RAM; the kernel never touches the reserved bytes, and `/dev/mem`
  (`STRICT_DEVMEM` off) makes the same alias, so the node moves no attribute. Not write-combined:
  WC would need an L2 store-buffer sync before each ring publish.
- **Stock is unaffected.** Stock Main does not touch OCRAM; a stock-Main mailbox port keeps `/dev/mem`.

## 3. Left out, and why

- **Line 0** (`HDMI_TX_VS`): `MiSTer_fb`'s vsync; a UIO node would fail to share it or starve it (§2.3).
- **Per-core regions** (MSU track, savestates, rewind rings, CD buffers, ...). Cores change without
  kernel updates; per-core layouts stay in userspace, as offsets into
  `mister_ddr_aperture`. The DT carries only the board-level tiles every core shares.
- **FPGA-to-HPS DMA request lines**: they need a dmaengine binding and no core uses them. A future
  fb/DRM driver gets mem-to-mem DMA from the existing `pdma` node (`pl330`) with no DT change; the
  request lines matter only if fabric logic paces the transfers.
- **The FPGA-manager data port** (`0xffb90000`), **SDRAM controller** (`0xffc20000`), **reset
  manager** (`0xffd05000`), **system manager** (`0xffd08000`), **NIC-301** (`0xff800000`): owned by
  kernel drivers (fpga-mgr, sdr, reset, syscon) or tied to the frozen bridge sequence; whether those
  jobs move to kernel frameworks is an on-device evaluation (doorbell-axi-rt.md §4), not a DT edit.
  Main keeps `/dev/mem` for them.
- **ramoops** (`0046`): RT line only; it needs `CONFIG_PSTORE*`, which the 6.18 line does not set.

## 4. Kernel side

- `uio_pdrv_genirq` has an empty `of_match_table` filled from its `of_id` parameter; built in, the
  kernel command line is the only way to set it. `CONFIG_CMDLINE_EXTEND` appends
  `CONFIG_CMDLINE` after U-Boot's `/chosen` bootargs (`drivers/of/fdt.c`), so `root=`, `mem=511M` and
  the rest survive. Never `CMDLINE_FORCE`: it overwrites them and the board does not boot. If
  `u-boot.txt`'s `$v` contains `--`, or the line exceeds `COMMAND_LINE_SIZE` (1024), the appended
  `of_id` token is silently lost (passed to init, or truncated): the board boots, but no UIO node
  binds.
- `linux,uio-name` gives the exported name verbatim (`uio_pdrv_genirq.c`), so node names follow DT
  convention while userspace keeps its names.
- **Write-combining is a two-part unlock.** Stock `uio_mmap_physical()` maps `UIO_MEM_PHYS` with
  `pgprot_noncached()` (Strongly-ordered on ARMv7: ~100 MB/s write, ~54 MB/s read into the aperture,
  measured). 0045 adds `UIO_MEM_PHYS_WC` (`pgprot_writecombine()`, Normal non-cacheable) and the
  property parse. Without 0045 the property is ignored and the aperture maps SO: slower, never
  unsafe. It never degrades to a cached mapping, which would corrupt memory the FPGA writes without
  snooping the A9 caches. `/dev/mem` cannot give WC at `0x20000000` and above: for `!pfn_valid`
  ranges ARM's `phys_mem_access_prot()` returns `pgprot_noncached()` whatever the flags. Below it
  the reverse holds: `pfn_valid()` rounds to the 4 MiB pageblock `[0x1fc00000, 0x20000000)`
  (`arch/arm/mm/init.c:126-145`), so the ddr-low and handoff tiles are `pfn_valid`, and `/dev/mem`
  with `O_SYNC` maps them WC while their UIO node maps them SO.

## 5. Userspace: how to map each node

1. Find the node by name: scan `/sys/class/uio/uio*/name`, or open `/dev/mister/<name>` from the udev
   rule. Never key on the `uioN` minor; adding a node renumbers every minor after it.
2. Read `/sys/class/uio/uioN/maps/mapM/{addr,size,offset}`.
3. `mmap(NULL, len, PROT_READ|PROT_WRITE, MAP_SHARED, fd, M * getpagesize())`. The offset selects
   the map; every map is mapped from its base, so reaching offset X needs `len >= X + n` (VA only:
   the mappings are `VM_PFNMAP`, cost no RAM and are not page-locked by `mlockall`).
   - **MAP_SHARED only.** UIO does not check the flags; a `MAP_PRIVATE` mapping copies the page on
     the first write and every later store lands in anonymous RAM the FPGA never sees, while
     read-back through the same mapping still passes.
   - `mister_ddr_low`: map0 = `0x1ff00000` (A2065 window at +0), map1 = the handoff page.
4. On the WC aperture a store is not visible when it retires: fence (`dmb`/`dsb`) between the payload
   and whatever publishes it (doorbell, strobe, ring index).
5. Interrupts: `write(fd, &(uint32_t){1}, 4)` arms the line, a blocking `read(fd, &count, 4)` returns
   the event count when it fires; clear the core's cause register, then arm again. Discard the
   first event after the first arm: an edge line (`f2h-irq1`) replays an edge latched while it was
   masked, and a level line may report one raised before its consumer started. `open()` snapshots
   the event count (`uio_open()`), so the once-per-reprogram edge (§2.3) is not replayed to a new
   listener; a consumer already armed across a core load does see it.

`/dev/mister/` view (eudev, `65-mister-uio.rules`): `lw-bridge`, `h2f-bridge`, `fpga-mgr`,
`ddr-aperture`, `ddr-low`, `ocram`, `irq/f2h-irq1` .. `irq/f2h-irq63`, and one alias,
`fb` (the `MiSTer_fb`
framebuffer, matched by its `fix.id`; `/dev/fb0` itself is unchanged). The UIO nodes are
`root:mister 0660`; `mister` (uid/gid 8429, `users.table`) is also in `video`, which owns `/dev/fb0`
by eudev's default rule. That is groundwork for a non-root Main: stock Main still runs as root, and
still opens `/dev/mem`, which no group can grant.

## 6. Verified, and what only the rig can show

Verified off-device (2026-11-13): both lines apply the full series at `-F0` (6.18.63, 7.3.4), with
and without the `MiSTer_fb` 24 MiB resize; the DTB builds with 0 dtc warnings by default and the
same 5 pre-existing `socfpga.dtsi` warnings under `W=1` as before; the decompiled DTB has 68 unique
UIO names, SPI cells 40..103 each exactly once, and the merged `/reserved-memory`, whose `mister-*`
tiles are adjacent from `0x1ff00000` to `0x40000000`; `drivers/uio/`
compiles with 0045 under both resolved configs; the RT resolved config is unchanged and the 6.18 one
gains exactly the UIO and cmdline symbols. With `mister_ocram` (2026-11-22, 6.18.64 and 7.3.5):
0072 applies at `-F0` to both lines; the DTB keeps 0 / 5 (`W=1`) warnings; the decompiled DTB
differs from the previous one only by `/mister/ocram@ffff0000` and `sram@ffff0000`'s new
`mister-ocram@0` child (`flags-sram@f000`, `ranges`, the phandle and `ocram-ecc`'s `iram`
unchanged), with 69 unique UIO names. QEMU has no Cyclone V machine, so probing is rig-only:

- all 69 UIO devices probe on both kernels, with the names above, and `/dev/mister/*` (the fb
  alias included) appears;
- `/proc/cmdline` ends in `uio_pdrv_genirq.of_id=generic-uio` with U-Boot's tokens intact;
- the boot log lists the six reserved tiles, no overlap error, and `/proc/iomem` is unchanged below
  `0x1ff00000`. The 16 KB log buffer has usually dropped those lines by the time anyone looks; on
  RT read them from pstore's console record (`/sys/fs/pstore/console-ramoops-0`, patch 0046);
- with no consumer, `f2h-irq1` shows 1 in `/proc/interrupts` and stays masked; lines 2..63 show 0
  until the first core load and 1 each after it (§2.3);
- no `irq/NN-mister_*` thread has CPU 1 in its affinity (`/proc/irq/NN/smp_affinity_list`,
  `taskset -p` on the kthreads), on both kernels;
- stock Main behaves as before; a UIO client resolves `mister_fpga_mgr` through UIO on both
  lines, still SO;
- the aperture's WC throughput on the 6.18 line;
- `mister_ocram` probes with one 60 KiB map; the boot log has no `sram` probe error (an overlap or
  out-of-range child fails it); `/proc/iomem` still names `ffff0000.sram` over the 64 KiB; and
  after boot `warmramgrp.enable` still reads `0xae9efebc` (nothing in the kernel cleared it).

## 7. DE25-Nano (Agilex 5): the same interface, moved

The DE25 board DTS (`board/mister/de25nano/socfpga_agilex5_de25nano.dts`, last `/ { }` block)
carries the same `/mister` group with the **same UIO names**, so the shared
`65-mister-uio.rules` (the DE25 takes the DE10's whole rootfs overlay) builds the same
`/dev/mister/*` tree and `0045` (symlinked into the DE25 series) gives `ddr-aperture` the same
write-combined mapping. The one DE25-only node, `mister_scaler`, gets its rule from
`board/mister/de25nano/rootfs-overlay/etc/udev/rules.d/65-mister-uio-de25.rules`, an overlay
layered after the DE10's: the shared file names exactly the DE10's nodes (`ci-tests.sh` checks
both ways), and the DE25 `post-build.sh` checks every DTS UIO name against the two files. Owner decision 2026-11-17: these windows are a **starting point** for an
aarch64 Main_MiSTer, not a frozen ABI — they may move.

**Memory: the third-party DE25 port's video layout, the DE10's names (2026-11-24).** The DE25's
1 GiB of HPS LPDDR4 starts at `0x8000_0000`. The goal is compatibility: the bitstreams and the
Main_MiSTer build of the third-party DE25 port (the one with an observed boot on DE25 silicon)
must run on this image unchanged, so the framebuffer and the scaler scratch sit where that port's
fabric and Main put them, and any other host program should take the same layout. Every address below is a fact
read from that port's sources (its fabric top, its Main's `video.cpp`/`scaler.cpp`/`user_io.cpp`
and its board DTS); no source file was copied.

| DE25 | size | DE10 twin | node | who uses it |
|---|---|---|---|---|
| `0x8000_0000`–`0x9DEF_FFFF` | 479 MiB | `0x0`–`0x1FEF_FFFF` | Linux, `mem=479M` | the kernel |
| `0x9DF0_0000` | 1020 KiB | `0x1FF0_0000` | `mister-ddr-low`, `ddr-low` map 0 | not referenced by the port's Main |
| `0x9DFF_F000` | 4 KiB | `0x1FFF_F000` | `mister-handoff`, `ddr-low` map 1 | nothing; the port's Main maps an anonymous page instead |
| `0x9E00_0000` | 32 MiB | `0x2000_0000` (24 MiB) | `mister-scaler` | ascal's scratch: the fabric's `RAMSIZE` is 32 MiB from the base the HPS writes into the fbcfg mailbox |
| `0xA000_0000` | 32 MiB | `0x2200_0000` (24 MiB) | `mister-fb`; `/dev/fb0` = its first 8 MiB | Main's `FB_ADDR`: three 1080p 8888 buffers, buffer 0 at `+0x1000` is `/dev/fb0`'s `smem_start` |
| `0xA200_0000` | 224 MiB | `0x2200_0000` | `mister-core@a2000000` (`mister_core_lo`) | nothing in the port; kept out of Linux because it is inside the aperture, where DE10 cores' `0x2xxx_xxxx` addresses land under a whole-window translation (Minimig's share `0x27FF_4000`; SNES MSU-1 data, which starts at `0x2060_0000` inside `mister-fb` and runs through this tile when large) |
| `0xB000_0000` | 256 MiB | `0x3000_0000` | `mister-core@b0000000` (`mister_core_hi`) | core DDRAM: the port's fabric sets bit 31 on a core's DE10 address, so `0x3E00_0000` lands at `0xBE00_0000` |
| `0xA000_0000` | 512 MiB | `0x2000_0000` | `mister_ddr_aperture`, write-combined | the aperture, mask `0x1FFF_FFFF`; now holds the fb at `+0` and the cores |

What moved from the 2026-11-17 layout (the DE10's tiles at `+0x8000_0000`): the scaler went from
`0xA000_0000` (24 MiB) to `0x9E00_0000` (32 MiB), below the aperture; the fb went from
`0xA200_0000` (24 MiB) to `0xA000_0000` (32 MiB); `ddr-low` and the handoff page moved down by
32 MiB to sit under the scaler, as they sit under it on the DE10; the core tiles re-cut at the
fb's end and at `0xB000_0000`; and `mem=` dropped from `511M` to `479M`. UIO names did not change;
`mister_ddr_low`'s two maps moved. The aperture is unchanged.

Every window the port's Main touches through `/dev/mem` (`0x9E00_0000`, `0xA000_0000`,
`0xB000_0000`–`0xBFFF_FFFF`) is above the `mem=` line and `no-map`, so `CONFIG_STRICT_DEVMEM=y`
lets it map them. The scaler scratch lies below the aperture, so it has its own UIO node,
`scaler@9e000000` = `mister_scaler` = `/dev/mister/scaler`, 32 MiB, write-combined like the
aperture: a scaler-out reader (a screenshot) maps it there instead of through `/dev/mem`. The
fabric writes it continuously once `fbcfg` is set; nothing on the HPS should write it.

`mem=479M` is on the extlinux `append` line (`post-image.sh`, checked by
`check-sdcard-de25.sh`) as well as the `no-map` tiles, as on the DE10. The DTB's
`mister-fb@a0000000` node (`compatible = "MiSTer_fb"`, 8 MiB, no interrupt) is claimed by the
DE10's `MiSTer_fb` driver, `0001` + `0070` + the arm64 fix `0103`. It has no vsync interrupt yet:
`FBIO_WAITFORVSYNC` times out after 50 ms, as on the port, until a fabric line is chosen
(`f2h_irq[0]`, SPI 17, is kept free for it).

**The scaler base is a register, not a constant.** The port's fabric gates ascal until the HPS
writes the scratch base into an fbcfg mailbox word in the LW bridge (`0x2001_0200`, magic
`0x5CA6_23FB` at `+0x1C`), and its Main reads that word back to find the scaler. The port sets it
from a boot service; this image has none yet (`de25-dts-rationale.md`, "The video layout").

**Bridges.** `lw-bridge@2000_0000` (LWH2F, 2 MiB as on the DE10; the port's shell decodes the
first 4 MiB and puts its GPO/GPI PIOs at `+0x2_0000`/`+0x2_0010`) and `h2f-bridge@4000_0000`
(the first 1 GiB H2F window; the 15 GiB and 240 GiB windows above 4 GiB are not described).
Addresses from Altera's Agilex 5 GSRD user guide **[V doc, U on this board]**. There is **no
`fpga-mgr` node**: Cyclone V's GPO/GPI registers live in the HPS FPGA manager, Agilex 5 has no
equivalent, so a DE25 shell must provide them as fabric PIOs behind `lw-bridge`; the shared
rule's `mister_fpga_mgr` line simply never matches.

**On-chip RAM (2026-11-24).** `ocram@0`, `mister_ocram`, `/dev/mister/ocram`, the same name as
§2.4. It covers 504 KiB, `0x00000..0x7dfff`, of Agilex 5's 512 KiB OCRAM at physical `0x0`,
mapped as Device memory (strongly ordered). `&ocram` gains three `reg`-only children so the
`mmio-sram` pool is empty, as §2.4 does on the DE10: `mister-ocram@0` over the same range,
`bl31-sram@7e000` over BL31's page, and `handoff-sram@7f000` over the top page.

What uses the OCRAM, from source:
- **The boot stages only.** The factory SPL runs from it (`CFG_SYS_INIT_RAM_ADDR 0x0`, size
  `0x80000`, `socfpga_soc64_common.h`) and leaves its handoff block at `0x7f000`
  (`handoff_soc64.h`). U-Boot proper reads that block before relocating. TF-A v2.15.0 would use
  `0x7d000` as BL2's MMC buffer, but this chain has no BL2.
- **BL31's two words.** BL31 runs from DDR (`BL31_BASE 0x80000000`), but TF-A v2.16.0 keeps
  `PLAT_CPUID_RELEASE` at `0x7eff0` and `PLAT_SEC_ENTRY` at `0x7eff8`
  (`plat/intel/soc/common/include/platform_def.h:127-128`). They are written at setup and by
  PSCI (`agilex5/bl31_plat_setup.c:59`, `common/socfpga_psci.c:77,92,345`) and read when a
  secondary CPU starts (`common/aarch64/plat_helpers.S`). `mister_ocram` therefore stops at
  `0x7dfff`, so no UIO user can reach that page.
- **No DE10-style warm-boot hazard.** Agilex 5 warm reset goes back through the SDM, which
  reloads the SPL, so no resident image has to survive.

**Hazards.**
- **Non-secure access: passes on hardware [V, #318, 2026-11-24].** It depends on the OCRAM
  firewall the factory SPL leaves, since TF-A opens it explicitly only on Stratix 10
  (`socfpga_firewall.c:112`). The tester's board, on master `c197eff`:
  - At the U-Boot prompt (EL2, non-secure), before anything touched the node: `md.l 0x40000`
    read zeros, and a `mw.l` of `0x12345678` read back unchanged, with no hang and no SError.
  - Under Linux: `/proc/iomem` lists `00000000-0007ffff : 0.sram sram@0`, `dmesg` has no `sram`
    lines, and `mister_ocram` is one of the 68 UIO devices.
  - The `/dev/mister/ocram` symlink was not yet confirmed; that is the udev rule's job.
- **Fabric reach.** Whether the F2H bridge reaches OCRAM through the CCU under that firewall is
  also open.
- **Aligned accesses only.** It is Device memory on arm64, so an unaligned access faults; plain
  `memcpy` is not safe on the mapping.

**Interrupts.** 63 nodes `f2h-irq1..63`, same names and types as §2.3, at
**GIC SPI cell `17 + N`** (17–80). Evidence **[U, desk]**: Altera's Agilex devicetree HOWTO maps
f2h bit 0 to GIC interrupt 49 = SPI 17; an Altera KB note says the Agilex 5 GHRD's push-button
PIO belongs on IRQ 17; and both mainline Agilex 5 and Agilex 7 dtsi leave SPI 4–80 unused. The
first board run (or a GHRD-generated DTS) must confirm it before any core relies on a line.

**Hazard, stronger than H-1.** On Agilex 5 a read of `lw-bridge`/`h2f-bridge` while the fabric is
unconfigured, or too soon after config-complete, is an asynchronous SError or a hung AXI bus
(`de25-reference-implementation.md`). Probing a UIO node touches nothing, so the nodes are safe in
the base DTB; userspace must see `/sys/class/fpga_manager/fpga0/state` = `operating` first.

**Kernel side.** `CONFIG_UIO`, `CONFIG_UIO_PDRV_GENIRQ` (DE25 `linux.config` §15); the
`uio_pdrv_genirq.of_id=generic-uio` binding rides the extlinux `append` line instead of the DE10's
`CONFIG_CMDLINE` + `CMDLINE_EXTEND`, because the DE25's command line is ours end to end.
`board/mister/de25nano/post-build.sh` fails the build if a DTS UIO name has no rule.
