# DE25-Nano FPGA reconfiguration and the HPS↔FPGA memory contract

This page describes how Linux loads an FPGA core on the DE25-Nano: every step from the file to the
fabric, what the kernel and the device tree must contain, what was measured, and what is still open.

**New to this?** Start with [`de25-core-loading.md`](de25-core-loading.md). It explains how cores
reach the fabric on this board, why other ports used the QSPI flash or a reboot, and why we load
from Linux. This page is the detail behind it.

**Status as of 2026-12-23.** It works, on two boards. U-Boot loads the Menu core at every boot and
Linux loads every other core. Sections 1 to 11 trace the kernel path in source (Linux 6.18.44, read
2026-08-21, with the differences at 7.4). **§12 is the bench evidence** (#318, 2026-11-26 to
2026-12-01; the owner's board from 2026-12-04) and wins wherever the two differ. The main open item
is the check before a load (§12.7). History of this document is in
[`de25-history.md`](de25-history.md).

Words used throughout: the **SDM** (Secure Device Manager) is the processor inside the chip that owns
configuration; **BL31** is the part of Trusted Firmware-A (TF-A) that stays resident at EL3, the most
privileged CPU level; an **SMC** is the call Linux makes to it; the **service layer** is the kernel
driver that makes those calls (`stratix10-svc`); **LWH2F** and **H2F** are the bridges through which
the CPU reaches the fabric.

Claims carry tags: **[V]** verified (source line or bench), **[S]** simulated or built only,
**[P]** planned, **[U]** unverified (the missing thing is named), **[I]** inference.

Related: [`de25-nano-plan.md`](de25-nano-plan.md) §1, §6, §7;
[`de25-boot-chain.md`](de25-boot-chain.md) §2 and §5;
[`de25-fabric-interface.md`](de25-fabric-interface.md) (what a host program needs);
[`de25-kernel-config.md`](de25-kernel-config.md); [`de25-dts-rationale.md`](de25-dts-rationale.md);
[ADR 0027](decisions/0027-de25-nano-multi-board-readiness.md),
[ADR 0034](decisions/0034-de25-fpga-service-path.md),
[ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md),
[ADR 0036](decisions/0036-de25-scope-and-base-generations.md).

**Sources.**

- Mainline **Linux 6.18.44** (then `output/build/linux-6.18.44`), cited as bare `file:line`. Every
  line number was opened and read. The DE25 kernel is 7.4;
  where 7.4 differs, the text says so and cites it (re-read in 7.4 final, 2026-12-23).
- Carried DE10 patches `board/mister/de10nano/linux-patches{,-beta}/`: `0001` (`MiSTer_fb`), the
  UIO patches `0043`, `0044`, `0045` (`0043`/`0044` are folded into
  `linux-patches/0072-dts-de10nano-MiSTer-fpga-interface.patch`;
  [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md)).
- Terasic **DE25-Nano User Manual** rev. 2025-09-05, 51 pp. (*UM*), read in full from the DigiKey
  mirror `mm.digikey.com/Volume0/opasdata/d220001/medias/docus/7704/P0804.pdf`.
- Upstream **Agilex 5 FPGA-manager series**, K. A. Romli (Altera), Nov 2025 (*A5-series*):
  `lkml.iu.edu` `2511.1/03492.html` (driver), `05879.html` (binding v3), `05877.html` (DTS v3).
- Altera Agilex 5 E-series **GHRD** boot examples (*GHRD*), rel-24.2 and rel-25.1.
- RocketBoards **Agilex 7** "Configuring FPGA Fabric From Linux" (*RB-A7*): analogy only.
- community.altera.com threads **312795** (*AXE5*, HPS-first U-Boot hang on reboot) and **314152**
  (*A5-overlay*). Direct fetch returns 403; the first is known from a Wayback snapshot and the
  second from search snippets, so both are **[U]**.
- Intel documents 683673, 813918, 814346/813752 (HPS TRM), 762191: **not read** (HTTP 403). Anything
  attributed to them is **[U]**.

---

## 1. The headline answer

Reconfiguration on Agilex 5 has no memory-mapped FPGA manager. The kernel hands the bitstream to
EL3 firmware over SMC and the SDM writes the fabric. Linux never parses the `.rbf` **[V, §2]**.

The four risks the desk research raised, and where they stand:

| Risk | Answer | Where |
|---|---|---|
| Authentication (VAB) rejects unsigned community cores | **No.** Unsigned, locally compiled cores load, from U-Boot and from Linux **[V]** | §5.2, §12 |
| Repeated configuration hangs (*AXE5*) | **Not reproduced.** 20 loads in a row, then one load after each of 10 warm reboots (30 in all), did not hang **[V]** | §6.1 row 4a, §12 |
| Mainline Agilex 5 support | The service layer and the FPGA manager bind with one TF-A patch (patch `0002`, [ADR 0034](decisions/0034-de25-fpga-service-path.md)) and a board DTS. No kernel patch on this path | §2.5, §3.1 |
| No overlay loader in mainline | We do not need one. A small module (`package/de25-fpga-load`) calls `fpga_mgr_load()` directly | §3.2, §12 |

**Cost of a switch.** A full reconfiguration takes about 2.1 s through the service layer
**[V, §12]**. HDMI on this board is an ADV7513 on FPGA pins with an FPGA-side control I2C
**[V *UM* §3.7.3]**, so every load blanks the display until the new core re-initialises the
transmitter. The claim is parity with the DE10 (video is fabric-owned there too), not
imperceptibility. The DE10's own switch time is **[U]**, unmeasured. Input survives a load: the
USB 2.0 OTG port is an HPS peripheral **[V *UM* §3.8.5]**.

**Two load paths exist.** U-Boot loads the Menu core on every boot ([`de25-uboot.md`](de25-uboot.md)
§15). Linux loads any later core through `de25-fpga-load` (§12). Both need a core whose HPS IO hash
matches the phase-1 in QSPI and that was built for the SDM firmware in QSPI (§5.1).

## 2. The reconfiguration path, end to end

### 2.1 The file on disk

`request_firmware()` searches `firmware_class.path`, `/lib/firmware/updates/<release>`,
`/lib/firmware/updates`, `/lib/firmware/<release>`, `/lib/firmware`
**[V `drivers/base/firmware_loader/main.c:471-483`]**. The parameter is `module_param_string(path,
…, 0644)`, writable at `/sys/module/firmware_class/parameters/path` **[V same file :485]**. The
image points it at `/run/fpga` (tmpfs) at boot
([`de25-fabric-interface.md`](de25-fabric-interface.md) §3).

### 2.2 The overlay properties

Our loader does not use overlays. This table is what `of-fpga-region.c` reads from an overlay, kept
because a vendor recipe or a third-party port may use it.

| Overlay property | Effect | Source |
|---|---|---|
| `firmware-name` | the `.rbf` to `request_firmware()` | `of-fpga-region.c:232-238` |
| `partial-fpga-config` | sets `FPGA_MGR_PARTIAL_RECONFIG` | `:223-224` |
| `external-fpga-config` | sets `FPGA_MGR_EXTERNAL_CONFIG` (already configured; skip) | `:226-227` |
| `encrypted-fpga-config` | sets `FPGA_MGR_ENCRYPTED_BITSTREAM`; **ignored by the Stratix10/Agilex manager** | `:229-230`; `stratix10-soc.c:186-193` |
| `config-complete-timeout-us` | the completion-poll ceiling; effectively mandatory, §4.3 | `:246-247` |
| `region-{freeze,unfreeze}-timeout-us` | bridge timeouts; inert with no bridges | `:240-244` |

**[V all six rows.]** An overlay that adds a *child* region carrying `firmware-name` is rejected
**[V `:207-214`, `:162-172`]**. A region with an overlay applied rejects a second one ("Region
already has overlay applied", **[V `:203`, `:301`]**).

### 2.3 Region → program

The overlay notifier registers at module init **[V `:455`]**. It acts on `OF_OVERLAY_PRE_APPLY` and
`OF_OVERLAY_POST_REMOVE` only **[V `:353-363`, `:375-379`]**. On `PRE_APPLY` it calls
`fpga_region_program_fpga()` **[V `:306`]**, which:

1. takes the region and locks the manager **[V `drivers/fpga/fpga-region.c:97-114`]**;
2. calls `fpga_bridges_disable()`, a no-op on Agilex because the bridge list is empty
   **[V `fpga-region.c:127`; `fpga-bridge.c:190-203`]**;
3. calls `fpga_mgr_load()` **[V `fpga-region.c:133`]**;
4. calls `fpga_bridges_enable()`, likewise a no-op **[V `fpga-region.c:139`; `fpga-bridge.c:166-181`]**.

Our loader enters at step 3.

### 2.4 Manager → SDM

`fpga_mgr_load()` with a `firmware_name` goes to `fpga_mgr_firmware_load()`, which
`request_firmware()`s the whole file **[V `drivers/fpga/fpga-mgr.c:572-582`, `:536-548`]**.
`stratix10-soc.c` implements `.write` **[V `:394`]**, so the buffer passes straight through
**[V `fpga-mgr.c:50-51`, `:480`]**. In `drivers/fpga/stratix10-soc.c`:

| Step | What it does | Timeout | Line |
|---|---|---|---|
| `write_init` | `COMMAND_RECONFIG` (+ `COMMAND_RECONFIG_FLAG_PARTIAL` if asked); on OK, allocates **4 × 512 KiB** service-layer buffers | 300 ms | `:175-230`; sizes `:19-20`; alloc `:215-216`; timeout `include/linux/firmware/intel/stratix10-svc-client.h:68` |
| `write` | fill a free buffer, `COMMAND_RECONFIG_DATA_SUBMIT`, reclaim via `COMMAND_RECONFIG_DATA_CLAIM` | 720 ms per buffer | `:250-262`, `:278-346`; `stratix10-svc-client.h:69` |
| `write_complete` | poll `COMMAND_RECONFIG_STATUS` until `SVC_STATUS_COMPLETED` / `SVC_STATUS_ERROR` | caller-supplied (`config-complete-timeout-us`) | `:348-390` |

**[V all rows.]** The manager requests the `SVC_CLIENT_FPGA` channel at probe and fails with
`couldn't get service channel (fpga)` if the service layer is missing **[V `:412-417`]**.

Linux never parses the bitstream, and every timeout above is a ceiling, not a duration.
`write_complete` clears `SVC_STATUS_COMPLETED` and `SVC_STATUS_ERROR` and loops on anything else
**[V `:376-388`]**, so `SVC_STATUS_BUSY` re-sends the status command against a shrinking budget.
On 6.18.44 that is the mechanism behind the 1 s quantisation in §6.1 row 7. Linux 7.4 sets
the request and buffer timeouts to 5000 ms
**[V `include/linux/firmware/intel/stratix10-svc-client.h:71-72` at 7.4]**.

### 2.5 Service layer → EL3 → fabric

`drivers/firmware/stratix10-svc.c` marshals commands into `INTEL_SIP_SMC_FPGA_CONFIG_*` SMCCC
calls from a CPU-0-bound kthread **[V `:835` `arm_smccc_smc`, `:856` `arm_smccc_hvc`]**. TF-A at
EL3 drives the SDM. The shared buffer region comes from the secure world:
`INTEL_SIP_SMC_FPGA_CONFIG_GET_MEM` returns address and size **[V `:696`]**, which the driver
`devm_memremap(…, MEMREMAP_WC)`s into a genpool **[V `:787`]**. The driver never reads the DT
`memory-region` property **[V]**. The DT node only keeps Linux off that RAM; the binding requires
it **[V `Documentation/devicetree/bindings/firmware/intel,stratix10-svc.yaml:51-64`]**.

On 6.18.44 the service thread polls `INTEL_SIP_SMC_FPGA_CONFIG_ISDONE` once per second
(`FPGA_CONFIG_STATUS_TIMEOUT_SEC 30` **[V `:40`]**, countdown `:283`, `msleep(1000)` `:295`) and
reports `SVC_STATUS_BUSY` on expiry **[V `:301`]**. Linux 7.4 keeps the 30 s budget but polls
every 20 ms for the first second and every 500 ms after that
(`svc_cmd_poll_status()`, `SVC_POLL_INTERVAL_MS_FAST`/`_SLOW` **[V 7.4 `stratix10-svc.c:63-71`,
`:484-512`]**).

Bridge freeze and thaw happen inside the SDM and TF-A, invisible to Linux. The Agilex region node
has no `fpga-bridges` property, and no arm64 Intel DTS references `altr,socfpga-*-bridge`
**[V `arch/arm64/boot/dts/intel/socfpga_agilex.dtsi:75-80`; grep of `arch/arm64/boot/dts/intel/`]**.

#### What BL31 does with those addresses on Agilex 5

Read in TF-A v2.15.0 ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §3 has the
line citations). Our build is TF-A v2.16.0 with patches `0002` to `0005`. Unpatched v2.16.0 behaves the
same way: it keeps the window, the range check and the subtraction
([`de25-dts-rationale.md`](de25-dts-rationale.md) §4.1).

- **The window.** `FPGA_CONFIG_GET_MEM` answers base `0x80400000`, length `0x1C00000`, inside
  `service_reserved`.
- **The range check.** Stock `FPGA_CONFIG_WRITE` rejects any buffer below `0x82000000`, which is
  the whole window just advertised. The kernel's first data submit comes back `REJECTED`.
- **The rebasing.** BL31 subtracts `0x80000000` from every accepted buffer address and reports
  completions with the subtracted value. The kernel matches completions by exact address and
  finds nothing.
- **The remapper.** Unless a caller asks for bypass, and unless a "revision A" scratch bit is set,
  BL31 writes `0x80000000` into two SDM address-remap registers at each start and write. The SDM
  addresses 29 bits; the remapper lets it reach DDR at 2 GiB without an SMMU.
- **Mainline never asks for bypass.** The vendor kernels and Linux v7.4's `intel,agilex5-svc`
  path do, and pair it with an SMMU mapping.

So on stock firmware a mainline kernel cannot program this fabric, with the SMMU on or off. Our
patch `0002` fixes the range check and the completion address
([`de25-uboot.md`](de25-uboot.md) §8). The tester confirmed on 2026-12-01 that the BL31 in their
loads carried it **[V]**.

Patch `0003` (2026-12-23) is about the same mailbox: it makes temperature and voltage requests from
Linux end properly, refuses them while a core loads, and asks the SDM up to four times when it
refuses to *start* a configuration. Before it, polling the sensors could block core loads until a
power cycle ([`de25-uboot.md`](de25-uboot.md) §8, [`de25-kernel-config.md`](de25-kernel-config.md) §4.1).
Patch `0004` (2026-12-24) sends a core's first blocks to the SDM together, and cancels a load that stops
([`de25-cpu-clocks.md`](de25-cpu-clocks.md) §4).

### 2.6 There is no second door for this manager

The manager's sysfs is `name`, `state`, `status`, all read-only **[V `fpga-mgr.c:655-657`]**. The
region's is `compat_id`, read-only **[V `fpga-region.c:175`]**. Neither exposes a write path or
ioctl. For the stratix10/agilex manager, an overlay or an in-kernel caller of `fpga_mgr_load()` is
the only way in. (Mainline has one other userspace door, the DFL FME ioctl at
`drivers/fpga/dfl-fme-pr.c:146`, but it binds only DFL hardware **[V]**.) That is why §3.2 needs a
kernel-side trigger.

## 3. The two gaps mainline does not fill

### 3.1 Agilex 5 in the kernel

| Piece | 6.18.44 | 7.4 |
|---|---|---|
| `/firmware/svc` node in `socfpga_agilex5.dtsi` | no | present, `intel,agilex5-svc`, with `iommus` |
| `intel,agilex5-svc` in the service driver's match table | no | yes; requires an attached IOMMU domain |
| `fpga-mgr` / `fpga-region` nodes in the dtsi | no | no |
| `intel,agilex5-soc-fpga-mgr` in the manager's match table | no | no |
| `smmu` node | no | present and **enabled** |
| `mmc` node | no | no (the SD6HC driver is in; the node is not) |

The 6.18.44 service driver matches `intel,stratix10-svc` and `intel,agilex-svc`
(`drivers/firmware/stratix10-svc.c:1133-1136`); the manager matches
`intel,stratix10-soc-fpga-mgr` and `intel,agilex-soc-fpga-mgr` (`drivers/fpga/stratix10-soc.c:448-452`);
both bindings list the same strings (`intel,stratix10-svc.yaml:33-36`,
`intel,stratix10-soc-fpga-mgr.yaml:22-25`) **[V]**. The 7.4 column was re-read in
7.4 final on 2026-12-23 (`stratix10-svc.c:2327-2329`, `stratix10-soc.c:452-453`,
`socfpga_agilex5.dtsi:83-87`, `:379`) **[V]**. 6.18.44's `socfpga_agilex5.dtsi` carries only a
`service_reserved` stub (32 MiB at `0x8000_0000`, `shared-dma-pool`, `no-map`) **[V `:18-29`]**.

Our board DTS authors the `fpga-mgr` child and the `fpga-region`, and sets the service node's
compatible to `intel,agilex-svc` (§4.2).

**Upstream series *A5-series* [V].** K. A. Romli (Altera), posted Nov 2025, respun to v6 by
2025-11-19, with a `Reviewed-by:` from the FPGA maintainer (Xu Yilun). Not in 7.4 **[V: the
match table and binding above]**:

- the driver change is one line: `{.compatible = "intel,agilex5-soc-fpga-mgr"}` in `s10_of_match`;
- the binding becomes a `oneOf` where Agilex 5 is `intel,agilex5-soc-fpga-mgr` with
  `intel,agilex-soc-fpga-mgr` as the declared fallback;
- the DTS adds the `fpga-mgr` under an `svc` block with `method = "smc"`,
  `memory-region = <&service_reserved>`, `iommus = <&smmu 10>`, plus a top-level `fpga-region`.

So the gen-1 string is the vendor-declared fallback, and the two-string form works at runtime on
the unmodified driver. This is confirmed on silicon by §12.

### 3.2 There is no generic overlay loader in mainline

`of_overlay_fdt_apply()` is exported (`drivers/of/overlay.c:1000`, `:1090`) and has two non-test
callers, `drivers/misc/lan966x_pci.c:131` and `drivers/misc/rp1/rp1_pci.c:281`. Each applies one
built-in overlay at probe and removes it at teardown (`lan966x_pci.c:136`, `rp1_pci.c:299`, `:315`):
one apply/remove per device lifetime **[V grep, 6.18.44]**.
`drivers/of/` has no `configfs.c` and no source mentions `device-tree/overlays` **[V]**. The
`/sys/kernel/config/device-tree/overlays/` workflow that vendor documents describe is
`CONFIG_OF_CONFIGFS`, an unmerged 2014 series (Antoniou) that vendors carry **[U provenance]**.
MiSTer's pattern of repeated apply/remove cycles has no mainline user.

The options, and what we do:

| Option | Cost | Status |
|---|---|---|
| (a) carry the out-of-tree `OF_CONFIGFS` patch | one more carried patch, unmerged since 2014 | not used |
| (b) a small board module over `fpga_mgr_load()` | ~100 lines we own, plus a userspace interface we own | **used**: `package/de25-fpga-load` (§12) |
| (c) preload the fabric in U-Boot only | no runtime switching | **used for the boot core** ([`de25-uboot.md`](de25-uboot.md) §15) |

Options (b) and (c) together give the boot load and the runtime switch. The module calls
`fpga_mgr_load()` directly and runs no overlay. The draft of its design is
[`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §4.3 and Appendix A.

## 4. What the DE25 kernel and device tree contain

### 4.1 Kconfig

`board/mister/de25nano/linux.config` sets:

| Symbol | Value | Dependency | Source |
|---|---|---|---|
| `CONFIG_ARCH_INTEL_SOCFPGA` | y | none | platform |
| `CONFIG_INTEL_STRATIX10_SERVICE` | y | `ARCH_INTEL_SOCFPGA && ARM64 && HAVE_ARM_SMCCC` | `drivers/firmware/Kconfig:142-144` |
| `CONFIG_FPGA` | y | none | `drivers/fpga/Kconfig:6` (`menuconfig FPGA`) |
| `CONFIG_FPGA_MGR_STRATIX10_SOC` | y | `ARCH_INTEL_SOCFPGA && INTEL_STRATIX10_SERVICE` | `drivers/fpga/Kconfig:61-63` |
| `CONFIG_FPGA_BRIDGE` | y | none; needed only because `FPGA_REGION` depends on it | `drivers/fpga/Kconfig:106` |
| `CONFIG_FPGA_REGION` | y | `FPGA_BRIDGE` | `drivers/fpga/Kconfig:145` |
| `CONFIG_OF_FPGA_REGION` | y | `OF && FPGA_REGION` | `drivers/fpga/Kconfig:153` |
| `CONFIG_OF_OVERLAY` | y | not selected by `OF_FPGA_REGION`; see below | `drivers/of/Kconfig:105-109` |
| `CONFIG_FW_LOADER` | y | default y | `drivers/base/firmware_loader/Kconfig:4-7` |

**[V all rows.]** `CONFIG_SOCFPGA_FPGA_BRIDGE` and `CONFIG_FPGA_MGR_SOCFPGA` are Cyclone V / Arria 10
only and stay unset **[V `drivers/fpga/Kconfig:15`, `:112`]**. `INTEL_STRATIX10_RSU` is
explicitly off: the service driver creates the RSU device with no DT node, so Kconfig is the only gate.
`SENSORS_ALTERA_SOCFPGA_HWMON` is on; BL31 refuses its requests while a core loads. No vendor-only symbol (`OF_CONFIGFS`, `FPGA_MGR_DEBUG_FS`, the FCS
set) exists in mainline. See [`de25-kernel-config.md`](de25-kernel-config.md) §5.

**The `OF_OVERLAY` trap [V].** `OF_FPGA_REGION` has no `select OF_OVERLAY` **[V
`drivers/fpga/Kconfig:153-155`]**. With `OF_OVERLAY=n`, `of_overlay_notifier_register()` is a
static-inline stub returning 0 **[V `include/linux/of.h:1763`, stub `:1784`]**, so the region driver
registers at boot and its notifier never fires. Only the overlay route is affected; our loader
calls `fpga_mgr_load()` directly. `linux.config` keeps the symbol on, and the
per-bump list in [`de25-kernel-config.md`](de25-kernel-config.md) §10 re-checks it. The script this page
once named as the place for a check was retired on 2026-09-11 (ADR 0030).

### 4.2 Device-tree nodes

The board DTS (`board/mister/de25nano/socfpga_agilex5_de25nano.dts`) inherits `/firmware/svc` from
the 7.x dtsi and adds:

```dts
&{/firmware/svc} {
	compatible = "intel,agilex-svc";     /* the physical-address SMC path our BL31 serves */

	fpga_mgr: fpga-mgr {
		compatible = "intel,agilex5-soc-fpga-mgr",
			     "intel,agilex-soc-fpga-mgr";   /* the stock driver binds via the second */
	};
};

/ {
	base_fpga_region: fpga-region {
		compatible = "fpga-region";
		#address-cells = <0x2>;
		#size-cells = <0x2>;
		fpga-mgr = <&fpga_mgr>;
	};
};

&smmu { status = "disabled"; };          /* ADR 0029 D10, ADR 0034; iommus properties stay, inert */
```

- There is no `fpga-bridges` property and there are no bridge nodes. The Cyclone V shape
  (`fpga_bridge0..3` at `0xff400000`/`0xff500000`/`0xff600000`/`0xffc25080`, `fpgamgr@ff706000`,
  `arch/arm/boot/dts/intel/socfpga/socfpga.dtsi:90,526-561` **[V]**) has no Agilex analogue and
  must not be transliterated.
- The two-string `compatible` is free and forward-compatible at runtime. It is not schema-clean:
  the binding is still a plain `enum` at 7.4 **[V]**, so `dtbs_check` warns until the `oneOf`
  binding lands (see
  [`de25-implementation-path.md`](de25-implementation-path.md) §2.5 and §8 Q4).
- Whoever calls `fpga_mgr_load()` must supply a completion timeout; with zero, `stratix10-soc`
  reports a timeout at once (§4.3).
- The base DT describes only HPS-side hardware; fabric-side nodes arrive with the core. A base DT
  that lists fabric peripherals the loaded bitstream lacks breaks overlay apply (*A5-overlay*:
  `OF: overlay: find target, node: /fragment@0, path '/soc/base_fpga_region' not found`
  **[U, snippet grade]**).
- Each choice is explained in [`de25-dts-rationale.md`](de25-dts-rationale.md).

### 4.3 The overlay route (not used by our loader)

```dts
/dts-v1/;
/plugin/;

&base_fpga_region {
	#address-cells = <0x2>;
	#size-cells = <0x2>;
	firmware-name = "cores/minimig.core.rbf";
	config-complete-timeout-us = <30000000>;   /* mandatory in practice */
};
```

**`config-complete-timeout-us` is effectively mandatory [V code / U consequence].**
`fpga_image_info_alloc()` zero-fills the field **[V `fpga-mgr.c:115`]**;
`of-fpga-region.c:246-247` overwrites it only if the property exists; `stratix10-soc.c:356` passes
`usecs_to_jiffies(0)` to `wait_for_completion_timeout()` **[V `:356-370`]**. A caller that leaves
it 0 almost always fails at once with `timeout waiting for RECONFIG_COMPLETED` / `-ETIMEDOUT`
(almost, because an already-signalled completion returns non-zero). Inferred from source, not run.
The per-core timeout belongs on the overlay, not on the base region.

## 5. RBF formats and the authentication question

### 5.1 Formats and pairing

- HPS-first splits the design into a **phase-1** `<design>.periph.rbf` (periphery, HPS pin and DDR
  bring-up, FSBL embedded; `quartus_pfg -o hps=on -o hps_path=…`; QSPI-resident) and a **phase-2**
  `<design>.core.rbf` (the fabric image; SD-resident) **[V *GHRD*]**.
- The SDM accepts a core only if its **HPS IO hash** equals the phase-1's. Our base generation 1
  (candidate) is Quartus Prime Pro 26.3.0 Build 114, Altera baseline
  `terasic-de25-nano-devkit/baseline-a55` tag `QPDS26.3_REL_BASELINE_PR` commit `8d88fc5`, hash
  `DF9589F2122209AF6D453BEE8BA0DD18F3192FA556B0B6E245CD3CB1A8FE4B1F` at offset `0x6A374`
  ([`de25-quartus.md`](de25-quartus.md) §6). Hash test 1 passed on 2026-11-28. Hash test 2 passed
  in part on 2026-11-30: a framework core keeps the hash. Separately compiled cores load over
  Altera's stock phase-1 on the owner's board: Menu since 2026-12-04, NES, PSX and MemTest since
  2026-12-07, SNES since 2026-12-18, N64 since 2026-12-19 **[V]**.
- The SDM also refuses a core built for a different SDM firmware version, even with a matching
  hash (`0xf0010056`, **[V]** #318, 2026-12-01). The Quartus Programmer version used for JTAG
  flashing matters because it writes its own SDM firmware (§12).
- Linux parses neither file. `request_firmware()` reads the file whole and `stratix10-soc.c`
  copies it into service-layer buffers **[V §2.4]**. A mismatch surfaces in Linux only as an SVC
  error status, or as a hang (§12).
- **Partial reconfiguration** is expressible (`partial-fpga-config` →
  `COMMAND_RECONFIG_FLAG_PARTIAL` **[V `of-fpga-region.c:223-224`; `stratix10-soc.c:186-193`]**).
  Whether Agilex 5 E-series supports it, and whether a MiSTer core would want it, is **[U]** and
  out of scope. U-Boot's `fpga load` asks for a partial load; the secure firmware re-enables the
  bridges only after a full one, so U-Boot runs `bridge enable` itself **[S: from the firmware
  source; [`de25-uboot.md`](de25-uboot.md) §15]**.
- **Encryption:** `encrypted-fpga-config` is ignored by this driver **[V `stratix10-soc.c:186-193`]**.
- No source states a cross-version rule between a QSPI phase-1 and an SD phase-2 beyond the hash
  and the SDM firmware version **[U]**. The project manages skew by convention
  ([`de25-boot-chain.md`](de25-boot-chain.md) §5).

### 5.2 VAB and authentication

**Answered [V]:** unsigned, locally compiled `core.rbf` files load on this board, from U-Boot and
from Linux (§12). Fuse status (ADR 0035 B1) is still to be read, as a formality. The *UM* contains
no occurrence of VAB, authentication, signing, QKY, efuse or secure boot **[V]**.

Authentication does not depend on how the bytes reach the SDM:

- The SDM authenticates the bitstream it receives. Linux and BL31 only tell it where to read. A
  wrong mapping gives a failed configuration, not an unauthenticated one.
- Mainline's reconfiguration request carries one flag, for partial reconfiguration. The vendor
  kernels add an authenticate-only request, which mainline lacks.
- So the SMMU decision and the BL31 patch have no bearing on enforcement. Enforcement is a
  per-device provisioning fact; a JTAG check on a given board is the authority.

For reference **[U, snippet only]**: once QKY/efuse keys are provisioned, the SDM rejects unsigned
or wrongly signed bitstreams, and U-Boot's VAB validates SHA384-signed FIT images through the SDM
(Altera community thread 317341; u-boot-list VAB series msg399550/397090/399718).

## 6. Latency

### 6.1 Evidence, kept apart

| # | Evidence | Class | What it says | Tag |
|---|---|---|---|---|
| 1 | Config time = bitstream ÷ (config clock × bus width); ~250 MHz internal config clock off OSC_CLK_1 | vendor figure, unread | a formula, no Agilex 5 numbers to put in it | **[U]** doc 683673 not read (403) |
| 2 | Agilex 5 datasheet "Configuration Bit Stream Sizes" table; A5EB013 row unread | vendor figure, unread | nothing usable | **[U]** doc 813918 not read |
| 3 | AXE5-Eagle `design.core.rbf` = 2,568,192 bytes (A5ED065/A5ED043, a larger die than our A5EB013) | community report | one real Agilex 5 bitstream size | **[V]** *AXE5*, Wayback snapshot 20260215052804 |
| 4 | Same log: `2568192 bytes read in 124 ms`, then `FPGA reconfiguration OK!`, no timestamp for the load | community report, U-Boot context | the 124 ms is the eMMC read; the SDM write is untimed | **[V figure / U applicability]** |
| 4a | The thread's subject: the system hangs when `core.rbf` is configured a second time or after a warm reboot; the LWH2F bridge is implicated; described as a silicon issue; workaround `bridge enable 0x3b` skips the F2H bridge | community report, adverse | on-silicon evidence against repeated configuration, in U-Boot | **[U]** search-corroborated; **did not reproduce on #318's bench** (§12) |
| 5 | Driver ceilings: 300 ms request, 720 ms per buffer, 4 × 512 KiB in flight | source | upper bounds, not durations | **[V]** `stratix10-soc.c:19-20`; `stratix10-svc-client.h:68-69` |
| 6 | *RB-A7* and the *A5-overlay* recipe set `config-complete-timeout-us = 30000000` | analogy (Agilex 7) + ceiling | a 30 s safety ceiling, not a duration | **[U]** |
| 7 | Service-layer status poll on **6.18.44**: `msleep(1000)` per iteration, 30 s limit, `SVC_STATUS_BUSY` on expiry (which `write_complete` re-sends). Linux 7.4 polls every 20 ms for 1 s, then every 500 ms (§2.5) | source | on 6.18.44, any configuration not complete at the first poll takes at least 1 s, in 1 s steps; on 7.4 the step is 500 ms after the first second | **[V]** `stratix10-svc.c:40,283,295,301`; `stratix10-soc.c:376-388`; 7.4 `stratix10-svc.c:63-71` |
| 8 | DE10 core switch "a few seconds", dominated by SD read and Main reinit | inference | the baseline for comparison; nobody has measured the DE10 split | **[U]** |

A 720 ms per-buffer timeout does not mean a buffer takes 720 ms, and a 30 s completion ceiling
does not mean a load takes 30 s.

### 6.2 What is measured

- **~2.1 s per load** through the service layer: #318's bench module, `insmod` to "operating";
  our `de25-fpga-load`, cold 2180 ms, first load after a warm reboot 2791 ms, later loads 2106 ms
  **[V, §12]**.
- A port's report puts a full reconfiguration at about 3 s SDM time and about 8 s end to end with
  settle windows ([`de25-boot-chain.md`](de25-boot-chain.md) §7b F5) **[U for our image]**.
- The split into storage read, copy, SDM write and teardown is not measured; §6.3 does that.
- How much of the ~2.1 s is the status poll (row 7: 1 s steps on 6.18.44, 500 ms steps after the
  first second on 7.4) is not known; §6.3 step 4 separates it **[U]**.

### 6.3 Remaining measurements (runnable)

Prerequisite: a DE25 board booted to Linux with `de25-fpga-load` (loaded at boot) and one
`core.rbf` built for A5EB013 against the phase-1 and SDM firmware in QSPI, staged in `/run/fpga`
([`de25-fabric-interface.md`](de25-fabric-interface.md) §3). Add `dyndbg='file stratix10-svc.c +p'` to the kernel command
line for the first run: the service driver then prints every SMC result, which is how a `REJECTED`
data submit shows up.

```sh
# 0. Establish that the stack bound at all.
ls -d /sys/class/fpga_manager/*/ && cat /sys/class/fpga_manager/fpga0/name
cat /sys/class/fpga_manager/fpga0/state          # expect "operating"/"unknown", not absent
ls -d /sys/class/fpga_region/*/
dmesg | grep -iE 'stratix10|svc|fpga'            # "couldn't get service channel (fpga)"
                                                 # means the svc node is wrong (§2.4)

# 1. Record the bitstream size.
stat -c '%n %s' /run/fpga/*.rbf

# 2. Isolate the storage read from the SDM write (drop caches, then warm).
#    /run/fpga is tmpfs, so time the read from the card copy (/media/fat/...) too.
sync; echo 3 > /proc/sys/vm/drop_caches
S=$(date +%s.%N); cat /run/fpga/x.core.rbf > /dev/null; E=$(date +%s.%N)
echo "cold read: $(echo "$E-$S" | bc)"           # repeat warm; the delta is the read cost

# 3. Time the load, warm cache, 20 iterations.
for i in $(seq 20); do
  S=$(date +%s.%N)
  echo x.core.rbf > /sys/class/misc/de25-fpga-load/load
  E=$(date +%s.%N); echo "load $i $(echo "$E-$S" | bc)"
done
# Report min/median/max. Probe an LWH2F-window read after every load, not just the first.

# 4. Kernel-side attribution for one run.
dmesg -c >/dev/null; echo x.core.rbf > /sys/class/misc/de25-fpga-load/load; dmesg | ts
# 'Requesting full reconfiguration' -> 'RECONFIG_COMPLETED' is the SDM window.
# A window that sits on the 500 ms poll steps (7.4, row 7) means the poll dominated.

# 5. Failure-mode checks, one run each.
#    - a truncated .rbf  -> the error must be diagnosable, not a hang
#    - a timeout of 0 passed to fpga_mgr_load() -> expect -ETIMEDOUT (§4.3); run several times
```

Deliverable: min/median/max for read and load, the bitstream size, and the SDM window. A **DE10
control run** instrumenting `fpga_io.cpp`'s core-load path is needed before any "parity with the
DE10" figure is quoted (row 8).

## 7. HPS↔FPGA memory semantics

### 7.1 What Linux can see

On Cyclone V there are four address-bearing bridge nodes and two in-tree drivers **[V
`socfpga.dtsi:526-561`; `altera-hps2fpga.c`, `altera-fpga2sdram.c`]**. The Agilex family exposes
no bridge device to Linux **[V §2.5]**. Bridge control belongs to the SDM and TF-A. Apertures are
things the board DTS declares from documentation, not things the kernel discovers. When a bridge
misbehaves, Linux has no driver, sysfs entry or error path to notice. A bridge access while the
fabric is empty or loading is a fatal asynchronous SError
([`de25-fabric-interface.md`](de25-fabric-interface.md) §4).

### 7.2 What the documentation says (weakly)

Agilex 5's HPS reportedly presents three MPU-visible H2F windows (1 GB at `0x0_4000_0000`, 15 GB
at `0x4_4000_0000`, 240 GB at `0x44_0000_0000`) and LWH2F at `0x0_2000_0000`, and a CCU whose
F2H and F2SDRAM datapaths are steerable per transaction by an AXUSER signal the fabric master
drives. Coherency would then be opt-in at fabric-IP design time **[U: TRM 814346/813752 returned
HTTP 403; search-snippet paraphrase]**. F2H and F2SDRAM window addresses and widths were not
recovered. The LWH2F base `0x2000_0000` is confirmed by the bench's reads **[V]**. If the AXUSER
story holds, a fabric frame reader or DMA master must be built to assert coherency, and the HPS
side cannot assume cache maintenance is free **[U]**.

### 7.3 The framebuffer and the DDR windows

The DE10 shape: `MiSTer_fb` is a fbdev platform driver that `memremap()`s a fixed window
(`reg = <0x22000000 0x800000>`, IRQ SPI 40), publishes `/dev/fb0` with pixels at `+4096`, and
turns the FPGA's per-frame interrupt into `FBIO_WAITFORVSYNC`
**[V `board/mister/de10nano/linux-patches/0001-fbdev-add-MiSTer_fb-driver.patch:6-11,31-45`]**.

The DE25 image carries the same driver (`linux-patches/0001`, `0070`, `0103`) and the UIO nodes
under `/dev/mister`:

| Requirement | State |
|---|---|
| An HPS-visible DRAM window the fabric can write | HPS DDR is LPDDR4A, the bank that can implement the HPS hard EMIF (*UM* §3.7.4: "can implement the Intel Agilex 5 FPGA EMIF IP with the Hard Processor Subsystem (HPS)"; HPS feature list "1GB LPDDR4 (32-bit data bus), share with FPGA") **[V *UM* p.7, §3.7.4]**. The tiles, addresses and UIO names are in [`de25-fabric-interface.md`](de25-fabric-interface.md) §5 and [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §5, §7 |
| A `/reserved-memory` `no-map` node over each window | in the board DTS |
| A per-frame interrupt from fabric to HPS | the core's shell provides none yet ([`de25-fabric-interface.md`](de25-fabric-interface.md) §8). `simplefb` cannot serve `FBIO_WAITFORVSYNC` **[I]**, so `MiSTer_fb` stays |
| Coherency or explicit cache maintenance | **[U]**, §7.2 |

The `MiSTer_fb` ioctl ABI is a fixed-width `__u32` argument, architecture-independent
**[V patch header]**. That the driver body has no arm32 assumptions is **[I]**; patch `0103` is the
arm64 portability change.

### 7.4 HDMI and the display path

The HDMI transmitter is fabric-owned and 1.4-class, so there is no HPS-side scan-out and no
kernel DRM path independent of the fabric.

- *UM* §3.7.3 is under §3.7 "Peripherals Connected to the FPGA", not §3.8 "…Hard Processor
  System", which lists push-buttons/LEDs, Gigabit Ethernet, UART-to-USB, micro SD, USB 2.0 OTG
  and the accelerometer only **[V *UM* contents pp.1-2]**.
- `HDMI_TX_D0..D23`, the clocks and the control bus (`HDMI_I2C_SCL PIN_BT1`, `HDMI_I2C_SDA
  PIN_BW2`) are FPGA pins; a separate `HPS_I2C_SCL/SDA` pair serves the HPS controller
  **[V *UM* §3.6, §3.7.3, Tables 3-7, 3-13]**.
- *UM* §3.7.3 describes the ADV7513 as HDMI v1.4 with 165 MHz and video up to 1080p/UXGA, while
  the p.7 feature bullet says "HDMI 2.0 Output Port (Support 1080P)" **[V both]**. Use v1.4,
  165 MHz, 1080p.
- The MIPI D-PHY connector (§3.7.7) is also fabric-wired **[V *UM*]**.
- **[U]** Whether the ADV7513's control I2C can be muxed onto the HPS bus (*UM* Figure 3-13, an
  image). It does not change the verdict.

This answers DP-10's question ([`de25-nano-plan.md`](de25-nano-plan.md) §6): there is no
HPS-reachable transmitter, so no kernel DRM path independent of the fabric.

The scan-out block that drives it, and its register map, are in
[`de25-fabric-interface.md`](de25-fabric-interface.md) §6.

### 7.5 A load while another process holds a fabric window

**Measured on the bench board, 2026-12-05, with the serial console attached [V].** A second Main
started beside a running one loads the Menu core at startup. The first Main still had the LW and
H2F windows mapped and in use. About 20 s after the load, CPU1 (the CPU Main pins itself to)
stopped answering even an NMI: a load or store into the window never completed. From there the
board either stays wedged, with the network and HDMI dead because one CPU still feeds the
watchdog, or the hardware watchdog U-Boot arms (30 s) resets it. Linux runs with `panic=0`, so a
panic alone never reboots the board. A field report of "HDMI dark, board unreachable" earlier
the same day has the same serial signature (an RCU stall on CPU1).

Linux cannot hold the bridges in reset around a load on Agilex 5, because it has no bridge
device (§7.1). So `de25-fpga-load` refuses instead. Before each load it walks every process and
returns `-EBUSY` if any process other than the writer has a page-frame mapping (a UIO window or
`/dev/mem`) that overlaps a fabric window: LWH2F `0x2000_0000`, 2 MiB, or the first H2F window
`0x4000_0000`, 1 GiB. The kernel log names the process:
`refused: pid N (comm) has a fabric window mapped`. The writer's own mappings are allowed. Main
stops its own window traffic around a load, and only it can do that.

Verified on the board: the same double-Main start is refused, the board stays up, and Main's own
core switches still load. What it does not cover:
- a thread of the writing process that touches a window during the load;
- a process that maps a window after the check and before the load reaches the fabric;
- devmem-style tools that map, access and unmap inside that window of time.

A single-instance lock in Main is the matching fix on that side.

## 8. DP-9: how the DE25 loads and signals

**Decision (DP-9, as narrowed).** The DE25 loads bitstreams through the kernel's FPGA manager
(§3.2) and does not port the carried UIO patches `0043` and `0044`.

- **Claim A: the FPGA manager and region are the loading architecture. Confirmed [V].** There is
  no memory-mapped FPGA manager on Agilex to write (§2.5), the sysfs is read-only and has no ioctl
  (§2.6), so a kernel-side `fpga_mgr_load()` caller is the only way in. Altera's *A5-series*
  standardises the same shape.
- **`0043` and `0044` are Cyclone V only.** `0043` allocates GIC SPI cells 48..55 for
  `f2h_irq8..15`; `0044` names `0xff200000 + 0x200000` (lwhps2fpga) and `0x20000000 + 0x20000000`
  (the DDR3 f2sdram aperture) **[V patch texts]**. None of these exists on Agilex 5.
- **`0045` is generic and is carried.** `UIO_MEM_PHYS_WC` is arch-independent and fixes a
  page-attribute throughput floor measured at about 100 MB/s write and 54 MB/s read on Cyclone V
  **[V patch body]**. It is in `board/mister/de25nano/linux-patches/`. Whether the floor
  reproduces on Agilex 5 is **[U]** (§11 row 10).
- **Claim B: the region stands "in place of" `0043`-`0045`. Refuted [V].** The region driver acts
  only on overlay apply and remove (`of-fpga-region.c:353-379`). It says nothing about how a
  running core signals the HPS or how the HPS reaches its registers and shared memory (that is
  what `0043`/`0044`/`0045` do on the DE10). The DE25 answer is re-derived for Agilex 5: the
  `/dev/mister` UIO nodes, including map-only windows and `f2h_irq` interrupt nodes on GIC SPI
  17+N **[U until a board confirms]**
  ([`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7), and the scan-out block in
  [`de25-fabric-interface.md`](de25-fabric-interface.md). The vsync line and coherency are still
  open (§11 rows 9 and 11).
- DP-9 in [`de25-nano-plan.md`](de25-nano-plan.md) §6 is the August wording of the decision, before
  this narrowing. The contract a running core and its host follow is now
  [`de25-fabric-interface.md`](de25-fabric-interface.md).

## 9. Weakest links in the evidence

- *AXE5* could not be re-fetched; its figures rest on a Wayback snapshot and its adverse subject
  on search corroboration.
- *A5-overlay* (thread 314152) is snippet grade only, and it is the only report of the Linux
  overlay path working on Agilex 5.
- Everything attributed to Intel documents is unread and **[U]**.

## 10. What was verified against source

Re-opened at the cited lines and not disputed: `stratix10-soc.c`, `of-fpga-region.c`,
`fpga-mgr.c`, `fpga-region.c`, `fpga-bridge.c`, `stratix10-svc.c`, `dfl-fme-pr.c`,
`firmware_loader/main.c`, the four Kconfig files, `include/linux/of.h`, both binding YAMLs, the
three dtsi files, and the DE10 patch texts. Quotable on that basis: the SMCCC-to-EL3 architecture
and `GET_MEM` buffer discovery; the overlay → program → load → SDM sequence; the buffer geometry
and every timeout being a ceiling; the ignored `encrypted-fpga-config` flag; the zero-default
completion timeout; the bareness of 6.18.44's `socfpga_agilex5.dtsi`; the absence of an Agilex 5
compatible and of a mainline overlay loader in 6.18.44; the `OF_OVERLAY` non-select trap; the
Kconfig table; the firmware search path; the Cyclone V-only content of `0043`/`0044`.

## 11. Open and answered unknowns

| # | Unknown | State |
|---|---|---|
| 1 | Does the factory QSPI ship with VAB/QKY keys, so unsigned cores are refused? | **Answered:** unsigned cores load (§5.2, §12) **[V]**. Fuse read (ADR 0035 B1) is a formality |
| 2 | Do `intel,agilex-svc` and `intel,agilex-soc-fpga-mgr` function on Agilex 5 silicon? | **Answered:** yes, with TF-A patch `0002` (§12, ADR 0034) **[V]** |
| 3 | Latency split: storage read, copy, SDM write | One figure, ~2.1 s per load (§12). The split is open (§6.3) |
| 4 | Does repeated configuration work cleanly? | **Answered for direct `fpga_mgr_load()`:** 30 loads, no hang (§12) **[V]**. The overlay path is untested and unused |
| 5 | Does a zero completion timeout fail at once? | Open, **[U]** (§6.3 step 5) |
| 6 | Which loader: `OF_CONFIGFS`, board module, or U-Boot only? | **Decided:** board module plus U-Boot boot load (§3.2) |
| 7 | A5EB013 `core.rbf` size | GHRD core 1,581,056 B **[V, §12]**. The Menu core is 1,875,968 B and the largest core on the card, PSX, 4,259,840 B (files of 2026-12-16 and 2026-12-15) **[V]** |
| 8 | F2H and F2SDRAM window addresses and widths | Open **[U]**: needs the HPS TRM 814346/813752. Blocks full use of §7.3 |
| 9 | Is fabric access to HPS LPDDR4A coherent by default, or must the master assert CCU/ACE-Lite via AXUSER? | Open **[U]**: TRM, then hardware |
| 10 | Does the `0045` write-combine floor reproduce on Agilex 5? | Open **[U]**: map the aperture Device-nGnRnE vs Normal-NC and measure |
| 11 | Which runtime doorbell and aperture mechanism the DE25 uses | Apertures: `/dev/mister` UIO nodes. Interrupts: `f2h_irq` UIO nodes in the DTS, SPI numbering **[U]**; no vsync line yet. Coherency: open. No DP of its own yet (§8) |
| 12 | Does Terasic's GHRD wire LPDDR4A to the HPS hard EMIF by default? | Open **[U]**: inspect the System CD's `golden_top` / `.qsys` |
| 13 | Phase-1 / phase-2 version skew across Quartus and SDM versions | **[V]** #318, 2026-12-01: no tolerance. A 26.3.0 SDM firmware refused a 25.1.1 core (`0xf0010056`) with a matching HPS IO hash. The SDM firmware version is part of a generation (ADR 0036 §7) |
| 14 | Does the `svc` node need `iommus = <&smmu 10>`? | The binding requires it only for `intel,agilex5-svc`. We inherit it and it is inert with the SMMU disabled **[V]** |
| 15 | Can the ADV7513's control I2C be muxed onto the HPS bus (*UM* Figure 3-13)? | Open **[U]**; does not change §7.4 |
| 16 | Silicon revision, the revision-A scratch bit, the SDM remap registers and the SMMU's reset state | **Answered [V]** by test T0 on #318, 2026-11-24: revision B, the bit clear, the remap registers 0, the SMMU off and not aborting ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §8) |
| 17 | Is there a phase-2 RBF matching the factory QSPI phase-1? | **Answered [V]:** no. The factory image is FPGA-first; a full image and an HPS-first `core.rbf` are both refused (`0xf0040000`), and the HPS IO hash also depends on the Quartus version ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md)) |

## 12. Bench results

### 12.1 Load paths today

| Path | When | What it does | State |
|---|---|---|---|
| U-Boot `de25-boot/core.scr` | every boot | loads `/media/fat/menu.rbf` (the install boot: `mister-payload/menu.rbf` on the shipped p2), checks size and the HPS IO hash, runs `fpga load` and `bridge enable`, checks the shell, releases it ([`de25-uboot.md`](de25-uboot.md) §15) | **[V]** on the owner's board, every boot since 2026-12-04, with the picture; the hash is read with `qspiread` on generation 1 |
| `package/de25-fpga-load` | runtime, from Linux | writes a file name to `/sys/class/misc/de25-fpga-load/load`; loads `/lib/firmware/<name>` (or the staging directory) as a full image | **[V]** on #318's bench, 2026-12-01; on the owner's board under Main since 2026-12-04 |
| Main (`package/de25-main`) | after boot | adopts the Menu core U-Boot loaded (takes over `RUN` and the scan-out) and loads other cores through the loader | **[V]** on the owner's board since 2026-12-04 (commits `ed51419`, `0392ec9`); see §12.6 |

### 12.2 #318, 2026-11-26/27

The tester's own builds (Quartus 25.1.1 Build 125, Terasic System CD GHRD), on our kernel and our
`u-boot.itb`. The full record is [ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md) §5.

| Question | Result |
|---|---|
| Can a core load against the **factory** QSPI image? | **No.** The factory image is FPGA-first, a full image is refused at runtime (`0xf0040000`), and an HPS-first `core.rbf` has the wrong HPS IO hash |
| Can it load against an **HPS-first** phase-1 with a matching hash? | **Yes.** U-Boot `fpga load`: "FPGA reconfiguration OK!". Linux: a bench module calling `fpga_mgr_load()` |
| Size and time | GHRD `core.rbf` 1,581,056 B; ~2.1 s per load, `insmod` to "operating" |
| Repeated loads | 20 in a row: clean, LW-bridge reads stable (`devmem 0x20000000` = `3`), no hang |
| Warm reboots | 10, a load and an LW-bridge read after each: no SError |
| Fabric across resets | An HPS-first image configures nothing at power-on, even with a core in QSPI. A warm reboot keeps the loaded fabric; a power cycle clears it |
| Known anomaly | The first load after a warm reset prints `S2F/LWS2F bridge enable: Timeout hdskack` (BL31): it reconfigures a fabric that survived the reset. Later loads in the session are clean. Every such load reached "operating". Total: 30 loads (20 + 10), plus one from U-Boot |
| JTAG flashing | MSEL `001` works |
| Factory SPL | loads our `u-boot.itb`, 10/10 cold boots; the two-stage card installs on factory flash (B0 a-c pass) |

### 12.3 Our loader on the bench (#318, 2026-12-01, card `de25-test-20261128`)

The loader is Appendix A of [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) plus a
log line per load; it builds with no warnings and passes `checkpatch --strict`. Every load returned
`rc=0` and reached "operating", with the LEDs running. The cold load took
2180 ms. The first load after a warm reboot took 2791 ms, with the `hdskack` lines; four more took
2106 ms each and were clean. `nosuch.rbf` returned `-ENOENT` at once and left the manager in
`firmware request error`. The next valid load returned it to "operating".

The bench procedure on that card:

```
modprobe de25-fpga-load
cp core.rbf /lib/firmware/
echo core.rbf > /sys/class/misc/de25-fpga-load/load   # returns the load's error, if any
dmesg | tail -n 3                                     # "core.rbf: loaded in N ms"
cat /sys/class/fpga_manager/fpga0/state              # "operating"
```

The image now loads the module at boot and stages cores in `/run/fpga`; the current interface is
[`de25-fabric-interface.md`](de25-fabric-interface.md) §3. The pairing check is not done (task
D2.11). The sysfs file is also the userspace test route.

### 12.4 A refused load hangs the service layer

A 25.1.1 core was refused by SDM firmware that a 26.3.0 Programmer had written. U-Boot reported
`0xf0010056`, "Bitstream Section Compatibility Update Error". Through Linux, `s10_ops_write()`
logged `timeout waiting for svc layer buffers`, then `stratix10_svc_done()` blocked in
`kthread_stop()` for good (D-state). The likely cause, from the 7.4 source and not yet traced
on a board **[I]**: the service thread is inside `svc_thread_cmd_data_claim()`. That loop
(`drivers/firmware/stratix10-svc.c:437-466`) keeps polling while BL31 answers OK or BUSY, with no
overall timeout, and never checks `kthread_should_stop()`. A refused load holds the FPGA manager's
lock until a reboot, and `completed` never catches up with `generation`.

A core with the wrong HPS IO hash hung the service layer the same way on 2026-12-02 **[V, #318]**
([`de25-fabric-interface.md`](de25-fabric-interface.md) §3). A check before the load (§12.7 items 2 and 3) is
the only clean refusal. Neither case has been tried again since TF-A patches `0003` and `0004` **[U]**. The loop is
unchanged in 7.4 final, and is worth reporting upstream once traced.

### 12.5 Reading the SDM firmware version [source-read, not run]

BL31 answers `INTEL_SIP_SMC_FIRMWARE_VERSION` (`0xC200001F`), a fast SMC. It sends the SDM a
`CONFIG_STATUS` mailbox command and returns word 1 masked with `0x00FFFFFF`
(`socfpga_sip_svc.c:660-680`, `socfpga_mailbox.h:227-229`, read in TF-A v2.15.0; v2.16.0 has the same
call, offset and mask).
The 7.4 service layer has it as `COMMAND_FIRMWARE_VERSION`, returned in `kaddr1`
(`stratix10-svc.c:605`, `:785`). No in-tree driver calls it. `de25-fpga-load` could publish it as
a `firmware_version` attribute, and the pre-load check could compare it with the manifest's
`generation.sdm_firmware`. Still owed:

- how the 24-bit value encodes a release (`25.1.1`, `26.3.0`): read on one board at each version;
- that the call stays safe while the SDM is refusing or hung.

### 12.6 The owner's board, since 2026-12-04

Generation 1 (Altera's stock 26.3 image) was written over the factory flash by the card's first
boot. Since then, on every boot, U-Boot loads the Menu core and shows a picture, a plain power-on
reaches the MiSTer menu, and Main loads other cores through `de25-fpga-load`: NES played on
2026-12-07, SNES on 2026-12-18 and N64 on 2026-12-19 (commits `c36d311`, `653d20a`, `a9b5394`) **[V]**.
The record, with commits, is [`de25-core-loading.md`](de25-core-loading.md) §4.8 and §6. The loader
itself took 2115 to 2125 ms for NES and PSX there (2026-12-04) **[V]**. A whole core switch from
Main's menu has not been timed.

Two findings bear on loading:

- **A second process using a fabric window during a load wedges a CPU.** The loader refuses such a
  load (§7.5).
- **Reading the SDM's sensors used to break loads.** Polling them wedged the mailbox that loads use,
  so the sensor driver was off from 2026-12-08. TF-A patch `0003` fixed the cause and the driver is
  on again since 2026-12-23 (commit `155003f`). In the bench test, four readers ran without a pause
  for 25 minutes while cores loaded: 58 of 58 loads succeeded **[V]**. A sensor read during a load
  returns `EAGAIN`.

### 12.7 What is left for core switching

1. **Bridge quiesce.** The DE10 Main stops HPS→fabric traffic around a switch. The DE25 contract
   is in [`de25-fabric-interface.md`](de25-fabric-interface.md) §4: stop the fabric DDR master
   before a load or reboot. Main does this, and loads cores routinely on the owner's board **[V]**.
   A load with a master left running has not been tried **[U]**. The public port needed 3 s
   before and 5 s after ([`de25-reference-implementation.md`](de25-reference-implementation.md));
   whether our `hdskack` path needs a settle is open **[U]**.
2. **The pairing guard.** A core whose HPS IO hash differs from the phase-1's is refused by the
   SDM. U-Boot checks the hash at boot. Main checks it before a load by the framework's
   documentation, but a refusal by Main has not been shown on a board. The kernel module does not
   check (D2.11).
3. **The SDM firmware check.** Nothing compares the SDM firmware version yet. It is needed, because
   a refusal on that hung the service layer (§12.4).
4. **The timing breakdown** of §6.3, through the loader, including a truncated RBF.
