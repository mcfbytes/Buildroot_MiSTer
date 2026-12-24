# DE25-Nano device tree — rationale

The file this document justifies is
[`board/mister/de25nano/socfpga_agilex5_de25nano.dts`](../board/mister/de25nano/socfpga_agilex5_de25nano.dts),
a **mainline** board device tree for the Terasic DE25-Nano (Agilex 5) on Linux 7.4. A device tree
(DTS in source, DTB when compiled) is the file that tells the kernel which hardware is present, at
which addresses.

**Status as of 2026-12-23.** The file is in daily use. It booted to a login on the tester's board on
2026-11-24 (#318, master `c197eff`) and has run on the owner's board since 2026-12-04, with the
picture, Main and core loads **[V]**. The desk checks of §2 were last run in full at 7.4-rc3; `dtc`
was run again on the current file at 7.4 final on 2026-12-23, with no warning of ours. The history
of this document is in [`de25-history.md`](de25-history.md).

Tags: **[V]** verified, **[I]** inference, **[U]** unverified. `[U2]`, `[U4]` and so on are the
numbered questions of §7.

A wrong device-tree value does not fail the build, it fails the *board*, and several of the
mistakes available on this SoC are silent. This document records why each node is the way it
is, and what was deliberately **not** copied from the three reference trees that carry a
complete DE25-Nano DTS. Mainline claims are line citations into the kernel source named beside
them; validation results are from the commands in §1.

Read alongside [`de25-kernel-config.md`](de25-kernel-config.md) (the kernel options),
[`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §4 (the FPGA nodes) and
[`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7 (the `/dev/mister` nodes and the
memory map). "Implementation path" below is the August 2026 desk study
[`de25-implementation-path.md`](de25-implementation-path.md); the vendor comparison is
[`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md).

---

## 0. The four trees

| Column | What it is |
|---|---|
| **MAINLINE** | The kernel's `arch/arm64/boot/dts/intel/socfpga_agilex5.dtsi` and the in-tree board file `socfpga_agilex5_socdk.dts`. The base we `#include` and the baseline we compare warnings against. |
| **TERASIC** | `github.com/terasic/linux-socfpga` @ `de25-nano-6.12.11-lts` — `socfpga_agilex5_de25_nano.dts` (207 lines) + its 1255-line `.dtsi`. The board vendor's own BSP; the SD4HC form. |
| **ALTERA** | `github.com/altera-fpga/linux-socfpga` @ `socfpga-6.18.20-lts` (`d8e46bd82a1e`) — `socfpga_agilex5_de25_nano.dts` (206 lines) + its `.dtsi`. Altera's cleanup of Terasic's file; the best *wiring* reference. Its `mmc0` is SD6HC and matches ours; its `vqmmc` regulator is not copied (§3). |
| **PORT** | A third-party DE25-Nano Linux port (6.18.38 + vendor backports), consulted read-only; not public — `socfpga_agilex5_de25_nano.dts` (262 lines) + its 1016-line `.dtsi`. TERASIC plus MiSTer-specific additions. The only one of the four with an observed SD boot on real DE25 silicon when this file was written. |

`OURS` = `MAINLINE` + the board file in this repo. No SoC `.dtsi` is patched: everything is
authored in the board file, by reference (`&label`) or by path (`&{/firmware/svc}`). No DE25
kernel patch touches a binding, so a stock kernel validates the shipped DTS.

---

## 1. Method (reproducible)

Nothing here needs a cross compiler; DTB generation and schema checking are host-only.

```sh
# 0. A private, writable copy of the pinned kernel.  Do NOT use output/build/linux-*;
#    that is a live build tree.
# Run from the repository root; WORK is any scratch directory.
REPO=$PWD; mkdir -p "$WORK"
tar -xf dl/linux/linux-<pin>.tar.xz -C "$WORK"
cd "$WORK/linux-<pin>"

# 1. Drop the board file in and register it.
cp "$REPO/board/mister/de25nano/socfpga_agilex5_de25nano.dts" \
   arch/arm64/boot/dts/intel/
sed -i 's#\t\t\t\tsocfpga_agilex5_socdk.dtb \\#\t\t\t\tsocfpga_agilex5_de25nano.dtb \\\n&#' \
   arch/arm64/boot/dts/intel/Makefile

# 2. Kconfig only needs HOSTCC, so allnoconfig works with no aarch64 toolchain present.
make ARCH=arm64 HOSTCC=gcc allnoconfig

# 3. dtc.  The target path is relative to arch/arm64/boot/dts.
make ARCH=arm64 HOSTCC=gcc          intel/socfpga_agilex5_de25nano.dtb   # default DTC_FLAGS
make ARCH=arm64 HOSTCC=gcc W=1      intel/socfpga_agilex5_de25nano.dtb
make ARCH=arm64 HOSTCC=gcc W=2      intel/socfpga_agilex5_de25nano.dtb
# ... and the same against the in-tree baseline:
make ARCH=arm64 HOSTCC=gcc W=2      intel/socfpga_agilex5_socdk.dtb

# 4. dtbs_check (dtschema 2026.9).
# dtschema in a Python venv: pip install dtschema
rm -f arch/arm64/boot/dts/intel/socfpga_agilex5_de25nano.dtb \
      Documentation/devicetree/bindings/processed-schema.json
make ARCH=arm64 HOSTCC=gcc CHECK_DTBS=y intel/socfpga_agilex5_de25nano.dtb

# 5. Structural check: decompile what was BUILT and verify the load-bearing node names and
#    that the fpga-mgr phandle resolves.
dtc -I dtb -O dts -o de25nano.decompiled.dts \
    arch/arm64/boot/dts/intel/socfpga_agilex5_de25nano.dtb
```

`make ARCH=arm64 defconfig` is not usable here (no aarch64 compiler on the host) and is not
needed: `allnoconfig` satisfies kbuild, and the `%.dtb` rule does not depend on `CC`.

The last full run was at 7.4-rc3, before the `mmc0` speed, OCRAM and video-layout nodes were
added. On 2026-12-23 the current file was compiled against 7.4 final with the kernel's own `dtc`:
no warnings by default, none from the unit-address and address-cell checks, and the same six
strict-name warnings as the in-tree SoCDK board **[V]**. `dtbs_check` has not been re-run on the
current file **[U]**; the binding it warns about is unchanged in 7.4 final.

---

## 2. Results

### 2.1 `dtc`

| | default `DTC_FLAGS` | `W=1` | `W=2` |
|---|---|---|---|
| MAINLINE baseline (`socfpga_agilex5_socdk.dtb`) | **0** | **0** | 6 |
| **OURS** (`socfpga_agilex5_de25nano.dtb`) | **0** | **0** | 6 |
| **new warnings introduced** | **0** | **0** | **0** |

The six `W=2` warnings are `property_name_chars_strict` on `snps,wr_osr_lmt` /
`snps,rd_osr_lmt` in the three `stmmac-axi-config` nodes of the shared `socfpga_agilex5.dtsi`.
They are upstream's, present in the baseline, none is ours.

### 2.2 `dtbs_check`

**5 warnings**, all in `/firmware/svc/fpga-mgr`, all class **(a)**: the DT form is the
forward-correct one and the *binding* has not caught up. The two-string `fpga-mgr` compatible
is checked against a binding that is still a flat `enum`. Each of the two schemas that validate
the node reports it twice, plus one summary line.

| # | Warning (abridged; verbatim in §2.3) | Schema |
|---|---|---|
| 1 | `fpga-mgr:compatible:0: 'intel,agilex5-soc-fpga-mgr' is not one of [...]` | `intel,stratix10-svc.yaml` |
| 2 | `fpga-mgr:compatible: [...] is too long` | `intel,stratix10-svc.yaml` |
| 3 | `compatible:0: 'intel,agilex5-soc-fpga-mgr' is not one of [...]` | `intel,stratix10-soc-fpga-mgr.yaml` |
| 4 | `compatible: [...] is too long` | `intel,stratix10-soc-fpga-mgr.yaml` |
| 5 | `failed to match any schema with compatible: ['intel,agilex5-soc-fpga-mgr', 'intel,agilex-soc-fpga-mgr']` | summary of 1–4 |

Class key: **(a)** expected, as above; **(b)** inherited from the mainline dtsi: **none** (the
in-tree SoCDK board emits zero); **(c)** ours to fix: **none**. No warning concerns the `svc`
node's own properties or `mmc@10808000`, which validates against `cdns,sd6hc.yaml`.

### 2.3 Verbatim output

```
arch/arm64/boot/dts/intel/socfpga_agilex5_de25nano.dtb: svc (intel,agilex-svc): fpga-mgr:compatible:0: 'intel,agilex5-soc-fpga-mgr' is not one of ['intel,stratix10-soc-fpga-mgr', 'intel,agilex-soc-fpga-mgr']
	from schema $id: http://devicetree.org/schemas/firmware/intel,stratix10-svc.yaml
arch/arm64/boot/dts/intel/socfpga_agilex5_de25nano.dtb: svc (intel,agilex-svc): fpga-mgr:compatible: ['intel,agilex5-soc-fpga-mgr', 'intel,agilex-soc-fpga-mgr'] is too long
	from schema $id: http://devicetree.org/schemas/firmware/intel,stratix10-svc.yaml
arch/arm64/boot/dts/intel/socfpga_agilex5_de25nano.dtb: fpga-mgr (intel,agilex5-soc-fpga-mgr): compatible:0: 'intel,agilex5-soc-fpga-mgr' is not one of ['intel,stratix10-soc-fpga-mgr', 'intel,agilex-soc-fpga-mgr']
	from schema $id: http://devicetree.org/schemas/fpga/intel,stratix10-soc-fpga-mgr.yaml
arch/arm64/boot/dts/intel/socfpga_agilex5_de25nano.dtb: fpga-mgr (intel,agilex5-soc-fpga-mgr): compatible: ['intel,agilex5-soc-fpga-mgr', 'intel,agilex-soc-fpga-mgr'] is too long
	from schema $id: http://devicetree.org/schemas/fpga/intel,stratix10-soc-fpga-mgr.yaml
arch/arm64/boot/dts/intel/socfpga_agilex5_de25nano.dtb: /firmware/svc/fpga-mgr: failed to match any schema with compatible: ['intel,agilex5-soc-fpga-mgr', 'intel,agilex-soc-fpga-mgr']
```

### 2.4 The remaining warnings are a binding gap

Restructuring `intel,stratix10-soc-fpga-mgr.yaml`'s `compatible` from a flat two-value `enum`
into the `oneOf`/`items` shape of Khairul's v6 binding patch (implementation path §2.5) clears
all five. This was confirmed by applying that shape to a scratch tree and re-running. The
patch has not landed. We accept the warning instead of dropping the SoC-specific string, and
carry no local binding patch for it: a live upstream series exists, and we would have to
un-carry ours later. Re-check on every kernel bump ([U8]).

### 2.5 Structural check on the built blob

`dtc -I dtb -O dts` of the built blob shows:

```
	firmware {
		svc {
			compatible = "intel,agilex-svc";
			method = "smc";
			memory-region = <...>;
			iommus = <... 0x0a>;
			fpga-mgr {
				compatible = "intel,agilex5-soc-fpga-mgr", "intel,agilex-soc-fpga-mgr";
			};
		};
	};
	fpga-region {
		compatible = "fpga-region";
		#address-cells = <0x02>;
		#size-cells = <0x02>;
		fpga-mgr = <...>;
	};
```

Resolved phandles: `fpga-region`'s `fpga-mgr` points at `/firmware/svc/fpga-mgr`; `svc`'s
`memory-region` at `/reserved-memory/svcbuffer@0` (`service_reserved`); every `iommus` at
`/soc@0/iommu@16000000` (smmu).

The node is literally named **`svc`**, under a node literally named **`firmware`**, with
`method = "smc"`. Those are the three constraints `s10_init()`
(`drivers/fpga/stratix10-soc.c`), `stratix10_svc_init()` (`drivers/firmware/stratix10-svc.c`)
and `get_invoke_func()` impose. None is expressed as a compatible, and all are easy to lose
when authoring by hand.

**Coverage audit.** Every enabled DMA master carries an `iommus` phandle, even though `&smmu`
is disabled and they are all inert as shipped. This makes the SMMU-on leg a one-line change
(§4.3):

| enabled master | `iommus` | status |
|---|---|---|
| `/soc@0/ethernet@10810000` | `<&smmu 1>` | okay |
| `/soc@0/mmc@10808000` | `<&smmu 5>` | okay |
| `/soc@0/usb@10b00000` | `<&smmu 6>` | okay |
| `/soc@0/dma-bus@10db0000/dma-controller@0` | `<&smmu 8>` | enabled |
| `/soc@0/dma-bus@10db0000/dma-controller@10000` | `<&smmu 9>` | enabled |
| `/firmware/svc` | `<&smmu 10>` | enabled |
| `/soc@0/iommu@16000000` (the SMMU itself) | — | **disabled** |

Node statuses: `serial@10c02100` okay, `serial@10c02000` disabled, `ethernet@10810000` okay,
`usb@10b00000` okay, `i2c@10c02900` okay, `gpio@10c03300` okay, `gpio@10c03200` disabled,
**`iommu@16000000` disabled**, `mmc@10808000` okay, `spi@108d2000` (qspi) disabled,
`watchdog@10d00200`…`watchdog@10d00600` okay, `nand-controller@10b80000` disabled.

### 2.6 Checks at the pin

Run on pristine kernel trees (no DE25 patch touches a binding, so stock = shipped):

- `dtc` with the kernel's `W=1` check set: **0 warnings**.
- `dtc` from the 7.4-rc3 tree with default checks plus `avoid_unnecessary_addr_size`,
  `alias_paths`, `unique_unit_address` and `unit_address_vs_reg`: **0 warnings**, byte-identical
  to the DTB `make de25` built.
- `W=2`: only the six mainline `snps,*_osr_lmt` warnings of §2.1.
- `dtbs_check` (dtschema 2026.9): the five `fpga-mgr` warnings of §2.2 and nothing else.
- The `/mister` group and `gpio-keys` extension (§3): `dt-validate` adds only `generic-uio`
  noise, which has no binding: 67 `linux,uio-name` "not of type" lines and one unknown-vendor
  `mister,map-writecombine` (the DE10's UIO patch draws the same). `gpio-keys` and
  `reserved-memory` validate clean.

### 2.7 `mmc0` is an SD6HC node

The block is a Cadence SD6HC. Linux v7.4 adds `Documentation/devicetree/bindings/mmc/cdns,sd6hc.yaml`
and an `altr,agilex5-sd6hc` match in `drivers/mmc/host/sdhci-cadence-core.c`. Its driver data
gives a 40-bit DMA mask, `SDHCI_QUIRK_CAP_CLOCK_BASE_BROKEN` with the base clock taken from
`ciu`, ACMD12/ACMD23 quirks, and an init hook that asserts and releases all three resets
together. The node follows the binding exactly and matches Altera's 6.18 dtsi node for the
same block:

```
compatible = "altr,agilex5-sd6hc", "cdns,sd6hc";
resets = <&rst SDMMC_RESET>, <&rst COMBOPHY_RESET>, <&rst SDMMC_OCP_RESET>;
reset-names = "sdhc-reset", "combophy", "sdmmc-ocp";
clocks = <&clkmgr AGILEX5_SDMCLK>, <&clkmgr AGILEX5_L4_MP_CLK>;
clock-names = "ciu", "biu";
```

None of the binding's `cdns,iocell-*` / `cdns,delay-element-ps` properties is set, so the
driver's defaults apply; the card read of §2.8 ran on them **[V #318]**. The `sdhci-caps` base-clock override is
inert (the quirk ignores the capability's base-clock field) and harmless. The probe-time reset
means Linux does not depend on U-Boot's PHY state.

### 2.8 `mmc0` runs SD high speed at 50 MHz

```
max-frequency = <50000000>;
cap-sd-highspeed;
sdhci-caps-mask = <0x00002000 0x0000ff00>;
```

**Why the stages need not match.** v7.4's `sdhci-cadence-phy-v6.c` computes the PHY and `HRS`
timings from the card clock period. `sdhci_cdns6_set_clock()` and
`sdhci_cdns6_set_uhs_signaling()` call `sdhci_cdns6_phy_reconfigure()`, which rewrites the PHY
registers and `HRS07`/`09`/`10`/`16` whenever the clock or timing changes. None of it is read
from DT. The SDHCI soft reset at probe zeroes `HRS07`/`10`/`16` anyway (T0 capture, #318). So
Linux never runs on U-Boot's values and can pick its own mode.

**Evidence [V on hardware, #318].** On 7.4-rc4 after a UHS SDR50 U-Boot, a full 32 GB
`dd if=/dev/mmcblk0` read had no errors and a clean `dmesg`: 23.5 MB/s with this node on the
tester's tree, and 23.6 MB/s on master `c197eff`.

**Not done.** UHS stays off under Linux. `no-1-8-v` stays, and there is no `vqmmc-supply` for
ALTERA's level shifter ([U4]). Caps1 bit 13 (use tuning for SDR50) stays masked.

---

## 3. Node-by-node

`—` = absent from that tree. "MAINLINE" means `socfpga_agilex5.dtsi` unless a board file is
named.

| Node / property | Source | Verdict | Why |
|---|---|---|---|
| `#include "socfpga_agilex5.dtsi"` | all three | **kept** | The board file patches no SoC `.dtsi`. Everything is a reference or a path override. |
| `model` | — | **changed** | `"Terasic DE25-Nano"`. All three references say `"SoCFPGA Agilex5 Terasic DE25-Nano"`; ours is the board name, which is what `/proc/device-tree/model` should read. |
| root `compatible` | all three | **kept** (`intel,socfpga-agilex5-socdk`, `intel,socfpga-agilex5`) | Factually wrong — this is not an SoCDK — but `Documentation/devicetree/bindings/arm/altera.yaml` is a **closed five-value enum** for Agilex 5 boards, so `terasic,de25-nano` would fail dtbs_check for zero gain: arm64 has no `DT_MACHINE_START` table, so nothing matches on it. Board identity lives in `model`. The honest fix is a one-line upstream `altera.yaml` patch ([U6]). |
| `aliases/serial0 = &uart1` | TERASIC + ALTERA + PORT | **kept** | See "Console UART". |
| `aliases/ethernet0 = &gmac0` | TERASIC + ALTERA + PORT | **kept** | **Load-bearing.** U-Boot's `fdt_fixup_ethernet()` walks `/aliases` for `ethernetN` and writes `$ethaddr` into the node it names. Without it the MAC is never injected — the identical DE10 lesson, [`dts-comparison.md`](dts-comparison.md) §3.3. |
| `aliases/i2c1 = &i2c1` | ALTERA only | **kept** | Pins the one enabled adapter to `/dev/i2c-1` instead of dynamic numbering ([`dts-comparison.md`](dts-comparison.md) §2). |
| `chosen/stdout-path` | all three | **kept** | `"serial0:115200n8"`. |
| `chosen/bootargs` | TERASIC + PORT | **dropped** | Self-contradictory *and* dead. Their string sets `console=`/`earlycon=` to `0x10c02000` (= **uart0**) while their own `stdout-path` resolves to uart1, and U-Boot's `fdt_chosen()` overwrites `/chosen/bootargs` from `$bootargs` regardless. ALTERA's file also dropped it. |
| `leds { compatible = "gpio-leds" }` | all three | **kept** | |
| LED child node name | ALTERA (`led-0`) | **changed** from TERASIC/PORT (`hps0`) | `leds-gpio.yaml`'s child pattern is `(^led-[0-9a-f]$|led)`; `hps0` matches neither and is rejected under `additionalProperties: false`. A no-op at runtime: the class-device name comes from `label`, so `/sys/class/leds/hps_led0` is the same ABI as the DE10. |
| `label = "hps_led0"`, `gpios = <&portb 17 GPIO_ACTIVE_LOW>` | all three | **kept** | Identical in all three. |
| `linux,default-trigger = "mmc0"` | — (DE10 stock has it) | **not added** | One line to add if wanted; the trigger resolves because the mmc core registers a simple trigger named after `dev_name(&host->class_dev)`. |
| `memory@80000000` | — in MAINLINE dtsi | **authored** | See "Memory". |
| `base_fpga_region: fpga-region` | TERASIC + ALTERA `.dtsi`; absent from MAINLINE | **authored** | Implementation path §3.1. `compatible = "fpga-region"`, `#address-cells`/`#size-cells` = 2, `fpga-mgr = <&fpga_mgr>`. `fpga-region.yaml` requires exactly `compatible` + `fpga-mgr`. |
| `fpga-bridges`, any bridge node | — | **deliberately absent** | The Cyclone V `fpga_bridge0..3` shape has no Agilex analogue ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §4.2). |
| `config-complete-timeout-us` | — | **deliberately absent** | It belongs on the per-core **overlay**, not the base region ([`de25-fpga-reconfig.md`](de25-fpga-reconfig.md) §4.3). `of-fpga-region.c` reads it from the overlay's target node. |
| `/firmware/svc` `compatible` | MAINLINE `intel,agilex5-svc` | **overridden** to `intel,agilex-svc` | See "The svc node". |
| `/firmware/svc` `method`, `memory-region`, `iommus` | MAINLINE | **kept, inherited** | `method = "smc"` is required or `get_invoke_func()` fails probe `-ENXIO`. `iommus` is required by the binding only for the agilex5 string; it stays legal under `intel,agilex-svc` and is inert as shipped (§4.3). **`memory-region` is not read by the driver**: it uses whatever BL31 answers to `FPGA_CONFIG_GET_MEM` (`stratix10-svc.c`). BL31 answers `0x80400000`, inside `service_reserved` ([U9]). |
| `fpga_mgr` child | TERASIC/ALTERA (single string) | **changed** | Two-string fallback `"intel,agilex5-soc-fpga-mgr", "intel,agilex-soc-fpga-mgr"`. Binds the **stock** driver: `s10_of_match[]` (`drivers/fpga/stratix10-soc.c`) carries no `.data` and never branches on which entry matched, and OF matching walks the whole list. Costs the five dtbs_check warnings of §2.2; avoids a carried match-table line. |
| `altr,smmu_enable_quirk` on svc / fpga_mgr | TERASIC | **dropped** | Vendor-live, mainline-inert: zero hits in mainline. It gates SDM DMA setup in *Terasic's* `stratix10-svc.c`. |
| `interrupts`/`interrupt-parent` on svc | TERASIC | **dropped** | Not in `intel,stratix10-svc.yaml`, not read by mainline's `stratix10-svc.c`. |
| `hwmon` / `temp_volt` child of svc | TERASIC + PORT | **dropped** | `compatible = "intel,soc64-hwmon"` exists nowhere in mainline. Mainline's `socfpga-hwmon` needs no DT node (the svc driver creates its device) and picks its channel table from the svc compatible (`drivers/hwmon/socfpga-hwmon.c`). Under `intel,agilex-svc` that would be the Agilex 7 table; DE25 kernel patch `0104` selects the Agilex 5 one instead. The driver was off from 2026-12-08 to 2026-12-23, because polling it wedged the SDM mailbox; TF-A patch `0003` fixed that and it is on ([`de25-kernel-config.md`](de25-kernel-config.md) §4.1). |
| `fcs-hal` / `fcs-crypto` children | TERASIC | **dropped** | `intel,agilex5-soc-fcs-hal` is absent from mainline. |
| `&smmu` status | all three set `okay` | **changed → `disabled`** | The one design divergence from every reference, **and from mainline**, whose dtsi enables the node (`socfpga_agilex5.dtsi` has no `status` on it). ADR 0029 D10, kept by ADR 0034; reasoning in §4. Every `iommus` property is kept and goes inert (§4.3). |
| **`mmc0`** — `compatible` | ALTERA | **`altr,agilex5-sd6hc`, `cdns,sd6hc`** | The block is a Cadence SD6HC, bound by U-Boot, Altera 6.18 and Linux v7.4 the same way. §2.7. |
| `mmc0` `reg`, `interrupts` | TERASIC + ALTERA + PORT (identical) | **kept** | `0x10808000 0x1000`, `GIC_SPI 96 IRQ_TYPE_LEVEL_HIGH`. |
| `mmc0` node name | — | **changed** | `mmc@10808000`, not the references' `mmc0@10808000`. Generic node name per `mmc-controller.yaml`. |
| `mmc0` `resets` + `reset-names` | ALTERA | **kept, three entries** | `sdhc-reset`, `combophy`, `sdmmc-ocp`, per the SD6HC binding; the driver's init hook asserts and releases all three at probe. |
| `mmc0` `fifo-depth = <0x800>` | TERASIC + ALTERA + PORT | **dropped** | Dead: it is a `dw_mmc` property that travelled here by copy. Same class as the DE10's `speed-mode`/`timeouts` ([`dts-comparison.md`](dts-comparison.md) §4 D3/D4). |
| `mmc0` `#address-cells`/`#size-cells` | all three | **dropped** | The node has no children (`avoid_unnecessary_addr_size` noise). |
| `mmc0` `clocks` + `clock-names` | ALTERA | **kept, both entries** | `<&clkmgr AGILEX5_SDMCLK>, <&clkmgr AGILEX5_L4_MP_CLK>` / `"ciu", "biu"`, the SD6HC binding's order. Gate clocks register with `agilex_gateclk_ops` (`clk-gate-s10.c`), which has **no `.enable`/`.disable`**, so enabling is a no-op and `clk_disable_unused()` cannot turn `sdmclk` off. |
| `mmc0` `iommus` | all three | **kept, inert as shipped** | `&smmu` is disabled, so `of_iommu_xlate()` returns `-ENODEV` and mmc0 DMAs physically. Mandatory the moment `&smmu` is flipped to `okay`. §4.3. |
| `mmc0` `dma-coherent` | all three | **absent** | The SD controller is treated as non-coherent. §4.5. |
| `mmc0` `bus-width = <4>`, `disable-wp` | all three | **kept** | 4-bit microSD, no write-protect switch wired. |
| `mmc0` `cap-sd-highspeed` | TERASIC + ALTERA (PORT drops it) | **kept** | High speed has two independent enables: this property (`mmc_of_parse()`, `drivers/mmc/core/host.c`) and capability bit 21 (`sdhci.c`). Both are on. §2.8. |
| `mmc0` `max-frequency` | PORT `25000000` (ALTERA `200000000`; TERASIC none) | **`50000000`** | SD high speed. §2.8. |
| `mmc0` `no-1-8-v` | TERASIC + PORT | **kept** | 3.3 V-only signalling. Also why we can safely omit ALTERA's `vqmmc-supply` level-shifter regulator (below). |
| `mmc0` `no-sdio` | TERASIC + PORT | **kept** | SD card slot only; MiSTer WiFi is USB. |
| `mmc0` `sd-uhs-sdr50` | TERASIC | **dropped** | Contradicts `no-1-8-v` in the same node: every UHS mode needs 1.8 V signalling, which `MMC_CAP2_NO_1_8_V` bars. |
| `mmc0` `sdhci-caps` / `sdhci-caps-mask` | TERASIC (ALTERA has a wider mask) | **kept** | `__sdhci_read_caps()` (`drivers/mmc/host/sdhci.c`) applies them to `SDHCI_CAPABILITIES{,_1}`; the uint64 is `<caps1 caps>`. `sdhci-caps = <0 0xc800>` sets the CAPS0 base clock field to 200 MHz (inert, §2.7). The mask `<0x2000 0xff00>` clears caps1 bit 13 (`SDHCI_USE_SDR50_TUNING`) and the CAPS0 base-clock field; bit 21 (`SDHCI_CAN_DO_HISPD`) is not masked. ALTERA also masks SDR50/SDR104/DDR50 in caps1 — moot under `no-1-8-v`. |
| `mmc0` 40 × `cdns,phy-*` / `cdns,hrs*` | TERASIC + PORT | **dropped — and must stay dropped** | They are SD4HC-driver properties. The SD6HC driver computes PHY and `HRS` timings itself (§2.8). |
| `mmc0` `vmmc-supply` / `vqmmc-supply` + `sd_emmc_power` / `sd_io_1v8_reg` regulators | ALTERA only | **dropped** | Would mean authoring a `regulator-fixed` and a `regulator-gpio` (on `portb 3`) that no other reference has and no bench test has exercised. Under `no-1-8-v` the level shifter never has to switch, and U-Boot's SD boot from the same card shows the hardware default is the 3.3 V state. [U4]. |
| `&gmac0` `status`, `phy-mode`, `phy-handle`, `max-frame-size` | all three (identical) | **kept** | `phy-mode = "rgmii"`, **not** `"rgmii-id"`: ALTERA's file states the TX/RX delays are on the PCB, so asking the PHY for internal delay too would double it — the same trap as the DE10's `gmac1` ([`dts-comparison.md`](dts-comparison.md) §3.2). |
| `&gmac0` `dma-coherent` | MAINLINE dtsi | **deleted** | `/delete-property/ dma-coherent;` in the board file. Same first-boot rule as `mmc0`: §4.5. `usb0` has no `dma-coherent` in mainline, so no enabled DMA master claims coherency. |
| `&gmac0` `mdio0` node name | all three **and MAINLINE's own socdk** | **kept** | Does not match `mdio.yaml`'s `$nodename` pattern, but it is what the in-tree board uses, and dtbs_check does not flag it. Cosmetic at runtime: `stmmac_of_get_mdio()` finds the node by `compatible = "snps,dwmac-mdio"`, never by name. |
| `ethernet-phy@0 { reg = <1>; }` | all three | **changed → `ethernet-phy@1`** | A unit-address/`reg` mismatch that dtc reports under `-Wunit_address_vs_reg`. PHY address **1** is the real value (all three agree on `reg`). A no-op: `of_mdiobus_register()` addresses the PHY from `reg`. §5 D3. |
| `&gmac1`, `&gmac2` | — | **left disabled** | One RJ45 on this board; MAINLINE's default is disabled. |
| `&gpio1 { status = "okay" }` | all three | **kept** | Provides `portb`, which `led-0` and `key-0` use. `gpio0` stays disabled. |
| `&i2c1 { status = "okay" }` | all three | **kept** | The only i²C bus enabled, so exactly one adapter, pinned to 1 by the alias. |
| `&uart1 { status = "okay" }` | all three | **kept** | Console. `uart0` left disabled — see "Console UART". |
| `&usb0 { status = "okay"; disable-over-current }` | all three | **kept** | `disable-over-current` is live (`Documentation/devicetree/bindings/usb/dwc2.yaml`). No `dr_mode`: none of the three sets one, so dwc2 reads the OTG capability from the hardware ([U5]). |
| `&watchdog0..4 { status = "okay" }` | all three | **kept, all five** | `dw_wdt` sets `WDOG_HW_RUNNING` when it finds the watchdog already started by firmware, and the watchdog core then pets it until userspace opens the device. A watchdog started by the SPL whose node is **disabled** in Linux is never petted and resets the board. Enabling costs a `/dev/watchdogN`; not enabling could cost a boot. |
| `disable-over-current` on `&watchdog4` | TERASIC → ALTERA → PORT | **dropped** | A copy-paste of the `usb0` property onto a watchdog; meaningless to `snps,dw-wdt`. |
| `&osc1 { clock-frequency = <25000000> }` | all three | **kept** | MAINLINE declares `osc1` as a `fixed-clock` with `clock-frequency = <0>`; it is the root of the peripheral clock tree, so leaving it at 0 gives a zero rate everywhere downstream. The DE10 question ([`dts-comparison.md`](dts-comparison.md) §4.1) has the opposite answer here: it *does* need setting. |
| `&qspi` + `flash@0` + partitions | ALTERA only | **dropped** | TERASIC and PORT leave it disabled too. Enabling it exposes the board's QSPI to `/dev/mtd` writes, and the QSPI contents are the board's recoverable-only-over-JTAG state ([`de25-boot-chain.md`](de25-boot-chain.md) §7 row 10). The one QSPI write belongs to U-Boot's first-boot flash step ([`de25-uboot.md`](de25-uboot.md) §14), not to Linux. |
| `mister_fb`, `ascal_scratch`, `x86ram`, `mister_fb_mem` reserved regions | PORT only | **same addresses, our names** | The DTS carries the DE10's tile and UIO names at PORT's addresses. See "The video layout" and [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7. |
| `&i2c1`'s vendor `status` whitespace, `&mmc` label | — | n/a | We define our own label `mmc0`; the references' `&mmc` label lives in a `.dtsi` we do not patch. |

### The MiSTer `/mister` group, the f2h lines and the HPS key

The last `/ { }` block adds the MiSTer HPS<->FPGA interface with the DE10's node and UIO names,
so the shared udev rule builds the same `/dev/mister/*`. Addresses, the SPI `17 + N` evidence
and the SError hazard are in [`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md)
§7, not repeated here. Beside it, `gpio-keys` declares `hps_key0` on HPS GPIO40 (`portb` 16,
beside the LED on 17), which the public port wires to the board's HPS key. `GPIO_ACTIVE_LOW` is
assumed from the LED and is **[U]**. The G-sensor behind HPS GPIO34's I2C enable is not
described (part unidentified).

**The on-chip RAM.** Agilex 5's OCRAM is 512 KiB at physical `0x0` (`socfpga_agilex5.dtsi`
`ocram: sram@0`, `mmio-sram`). `/mister/ocram@0` exposes `0x00000..0x7dfff` as `mister_ocram`,
which is `/dev/mister/ocram` through the existing rule. Three `reg`-only children of `&ocram`,
`mister-ocram@0`, `bl31-sram@7e000` and `handoff-sram@7f000`, leave the kernel's sram pool
empty. The two pages left out are BL31's, which holds the secondary-CPU words
`PLAT_CPUID_RELEASE` (`0x7eff0`) and `PLAT_SEC_ENTRY` (`0x7eff8`) that BL31 reads and writes
at runtime, and the SPL handoff block (`SOC64_HANDOFF_BASE` = `0x7f000` on Agilex 5). The boot-stage usage
and hazards are in `dts-mister-fpga-interface.md` §7.

### The video layout

The addresses match the third-party port's, so its fabric and its Main run on this image
unchanged, and any other MiSTer host program for the DE25 can follow the same map. They are facts read from PORT's
fabric top, its Main and its board DTS; nothing was copied. The full table is in
[`dts-mister-fpga-interface.md`](dts-mister-fpga-interface.md) §7.

- **Scaler scratch, `mister-scaler@9e000000`, 32 MiB.** PORT's ascal has `RAMSIZE` = 32 MiB and
  adds the base the HPS writes into the fbcfg mailbox (LW `0x2001_0200`) to every access. 32 MiB
  from `0x9E00_0000` ends at `0xA000_0000`, so the scratch covers the old `ddr-low`/handoff
  addresses. Those two sit 32 MiB lower, at `0x9DF0_0000` and `0x9DFF_F000`, and `mem=479M`
  keeps Linux below them.
- **Framebuffer, `mister-fb@a0000000`, 32 MiB.** The port's Main sets `FB_ADDR = 0xA000_0000`
  and maps three 1080p 8888 buffers there. A root node `mister-fb@a0000000`
  (`compatible = "MiSTer_fb"`) covers buffer 0 only, 8 MiB, as the DE10's stock node does, so
  `/dev/fb0`'s `smem_start` is `0xA000_1000`. No `interrupts`: there is no vsync line, so every
  `FBIO_WAITFORVSYNC` times out after 50 ms. `f2h_irq[0]` stays free for a future vsync line.
  The prebuilt Main (`package/de25-main`) uses `/dev/fb0` as `BASE` for the Menu core it adopts,
  and U-Boot's boot picture sits at `0xA100_0000`, inside this 32 MiB reservation.
- **Core DDRAM, `mister-core@b0000000`, 256 MiB.** PORT's fabric relocates a core's DE10 address
  `0x3xxx_xxxx` by setting bit 31, so its window is `0xB000_0000`–`0xBFFF_FFFF`, the DE10's own
  `0x3000_0000` window plus `0x8000_0000`. `mister-core@a2000000` (224 MiB) fills the rest of
  the aperture; PORT gives those bytes to Linux, we keep them reserved so the 512 MiB aperture
  stays whole: it is the DE10's core window translated, and DE10 cores use `0x2xxx_xxxx` too
  (Minimig's share at `0x27FF_4000`). SNES MSU-1 data starts at `0x2060_0000`, which translates
  into `mister-fb`, not here, and a large data file runs on through this tile (up to
  `0x1F20_0000` bytes).
- **The scaler scratch's UIO node, `scaler@9e000000` = `mister_scaler`.** Below the aperture, so
  `mister_ddr_aperture` cannot reach it; a scaler-out reader maps it through this node. Its
  `/dev/mister/scaler` rule is in the DE25's own overlay (`65-mister-uio-de25.rules`), because
  the shared rules file names exactly the DE10's nodes.

The prebuilt Main uses the UIO nodes (`ddr-aperture` for its three 8 MiB slots) and `/dev/fb0`,
never `/dev/mem`. The port's Main maps its windows through `/dev/mem`; every one is above `mem=`
and `no-map`, which is what `CONFIG_STRICT_DEVMEM=y` needs. Two things the port does at boot
that this image does not do:

1. **Program the scaler base.** The port's `mister-fb` service waits for its MENU fabric, then
   writes `0x9E00_0000` to the fbcfg word. Until something writes it, that port's ascal is gated.
   On this image the step is manual, and only for that port's cores (the `devmem` lines in
   [`de25-sdcard.md`](de25-sdcard.md) §7). Cores built on our framework have the base compiled in
   (since 2026-11-30, commit `12644d8`).
2. **Load `stratix10_rsu`** for its core switching. Not a layout question; not done here.

### The svc node — described as `intel,agilex-svc`

The board file overrides one property of the inherited node and adds the `fpga_mgr` child
([ADR 0034](decisions/0034-de25-fpga-service-path.md)):

```dts
&{/firmware/svc} {
	compatible = "intel,agilex-svc";
	fpga_mgr: fpga-mgr { … };
};
```

`method`, `memory-region` and `iommus = <&smmu 10>` are inherited unchanged.

**Why this string.**

1. **The string selects behaviour, and we need the Agilex behaviour.** Our BL31 (with TF-A patch
   `0002`) serves the physical-address SMC contract (§4.1). From Linux v7.4, `intel,agilex5-svc`
   means something else: probe fails `-ENODEV` unless an IOMMU domain is attached, and buffers
   are IOVAs. With `&smmu` disabled that string would stop probing. `intel,agilex-svc` keeps
   the physical path on every kernel version.
2. **Agilex 5 BL31 does not speak the Agilex protocol unchanged.** BL31's Agilex 5 code handles
   addresses differently ([`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §3.2).
3. **No kernel patch.** `intel,agilex-svc` is in the stock match table (`stratix10-svc.c`); at
   7.4 its driver data only adds the PSCI notifier below.

**What it costs.** One node names the wrong SoC family. `socfpga-hwmon` would therefore select
the Agilex 7 channel table, so kernel patch `0104` makes it pick the Agilex 5 one. On 7.4 and later the node also gets a
PSCI notifier that offlines secondary CPUs on a warm reboot only.

**Schema.** `intel,agilex-svc` is in the binding's enum; `iommus` is required only for the
agilex5 string and stays legal here (`intel,stratix10-svc.yaml`). No new `dtbs_check` warning.

**Three structural constraints** ride on this subtree and are satisfied by mainline's node shape,
which we inherit: the node must literally be named `svc` (`stratix10-soc.c`), its parent must
literally be named `firmware` (`stratix10-svc.c`), and `method` must be present or probe fails.

**The `fpga_mgr` child keeps its two-string form**, `"intel,agilex5-soc-fpga-mgr",
"intel,agilex-soc-fpga-mgr"`. The stock driver binds through the second string. It costs the
five `dtbs_check` warnings of §2.2.

### Console UART

The file enables `uart1` and leaves `uart0` at MAINLINE's disabled default.

- TERASIC, ALTERA and PORT *all three* set `aliases { serial0 = &uart1; }` and
  `&uart1 { status = "okay"; }`, and none of them enables uart0.
- MAINLINE's `socfpga_agilex5_socdk.dts` uses uart0, but that is a **different board**; HPS
  UART pinmux is board wiring, not SoC wiring.
- TERASIC's/PORT's `bootargs` name `0x10c02000` (uart0), which contradicts their own
  `stdout-path` in the same node. ALTERA's rewrite **deleted the bootargs string entirely**
  while keeping `serial0 = &uart1`: the bootargs were stale SoCDK residue.
- UART addresses are identical across MAINLINE, TERASIC and PORT (`uart0` = `serial@10c02000`,
  `uart1` = `serial@10c02100`), so this is a wiring question, not an addressing one.

**Settled `[V]`.** The DE25 **U-Boot** tree closes it independently of any Linux DTS: Terasic's
public branch (`github.com/terasic/u-boot-socfpga` @ `de25-nano-v2025.01`,
`arch/arm/dts/socfpga_agilex5_de25_nano.dts:11`) has `serial0 = &uart1`, and `...-u-boot.dtsi`
sets `stdout-path = "serial0:115200n8"`. The PORT booted Linux over that console, and so does this
image.

### Memory

MAINLINE's `.dtsi` has no memory node, so the board file supplies one.

| Tree | value |
|---|---|
| TERASIC, PORT | `memory { reg = <0 0x80000000 0 0x80000000>; }` — 2 GiB, and a node name with no unit address |
| ALTERA, MAINLINE socdk | `memory@80000000 { reg = <0x0 0x80000000 0x0 0x0>; }` — size 0, "we expect the bootloader to fill in the reg" |
| **OURS** | `memory@80000000 { reg = <0x0 0x80000000 0x0 0x40000000>; }` — **1 GiB** |

1 GiB at `0x8000_0000` matches the *UM* and the DE25 **U-Boot** DTS — Terasic's public branch
(`github.com/terasic/u-boot-socfpga` @ `de25-nano-v2025.01`,
`arch/arm/dts/socfpga_agilex5_de25_nano-u-boot.dtsi`), which carries
`memory { /* 1GB */ reg = <0 0x80000000 0 0x40000000>; }`.

**What that value is.** It is a *declared constant in a bootloader device tree*, not a
measurement. The real size is discovered at runtime by the IO96B controller:
`drivers/ddr/altera/sdram_agilex5.c` computes `hw_size` from `io96b_ctrl->overall_size`,
**caps** the DT-declared size at it, and prints
`DDR: Warning: DRAM size from device tree (...) exceeds the actual hardware capacity(...)` on
mismatch. U-Boot then rewrites Linux's node wholesale from `bi_dram`
(`arch/arm/lib/bootm-fdt.c` → `fdt_fixup_memory_banks()`, under `CONFIG_ARCH_FIXUP_FDT_MEMORY`,
default `y`).

So the value here only matters if that fixup does not run. It is still the right value to state:
TERASIC and PORT's 2 GiB over-claims, ALTERA's and MAINLINE socdk's size 0 boots nothing without
the fixup, and under-claiming degrades gracefully. U-Boot's `DDR:` lines are the only authority
on the real size; a `DDR: Warning` there means one of these DTS constants is wrong.

All DRAM lives in `0x8000_0000..0xBFFF_FFFF`, entirely inside 32 bits. That is what makes
SMMU-off safe (§4).

---

## 4. The SMMU / `mmc0` decision (implementation path §8 Q2 and §8 Q1)

> **Status: owner decision, ADR 0029 D10, kept by
> [ADR 0034](decisions/0034-de25-fpga-service-path.md).** The SMMU ships disabled. DMA
> isolation is a non-goal for this image (the DE10's Cyclone V has no SMMU, so this is parity).

**Decision: `&smmu { status = "disabled"; }`.** This diverges from all three references and
from mainline, whose dtsi enables the node. Every `iommus` property in the tree is kept and is
inert.

Stock BL31 cannot program the fabric from mainline in *any* SMMU mode, because of two
address-handling mismatches (§4.1). That is fixed in BL31 (TF-A patch `0002`), not by the SMMU
choice.

### 4.1 What blocks the mainline path, and what is done about it

Full trace with line citations: [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §3.
Stock BL31 read at v2.15.0. v2.16.0's `plat/intel/soc/common/socfpga_sip_svc.c` keeps the same
window, range check and subtraction; its one change is which silicon may request remapper bypass.
The shipped build is v2.16.0 with patches `0002` and `0003`; `0003` does not touch this contract.

| Step | Kernel (7.3 reading) | Stock BL31 on Agilex 5 |
|---|---|---|
| 1 | Asks for a buffer window with `FPGA_CONFIG_GET_MEM` and builds a pool of **physical** addresses over it (`stratix10-svc.c`) | Answers `0x80400000`, ending at `0x82000000` |
| 2 | Submits each buffer's physical address with `FPGA_CONFIG_WRITE` | **Rejects** every address below `BL31_LIMIT` = `0x82000000` — the whole window it advertised |
| 3 | Gets no callback for a rejected data submit; the FPGA manager times out after 5 s | — |
| 4 | Looks completed addresses up by exact match | Returns each address with `0x80000000` **subtracted** |
| 5 | No buffer is ever unlocked; over 2 MiB the write loop spins (`stratix10-soc.c`) | — |

Steps 2 and 4 are firmware behaviour and do not depend on the SMMU. They are why the vendor
driver adds `0x80000000` to an IOVA: the sum clears BL31's range check, and BL31's subtraction
hands the IOVA back.

**With the SMMU on there is a further problem at 7.3**: the service device inherits
`iommus = <&smmu 10>`, gets a translated default domain over an empty page table, and the
physical addresses it submits are unmapped IOVAs. From v7.4 the upstream driver handles that for
the `intel,agilex5-svc` string.

**What is done.** TF-A patch `0002` makes BL31 accept the advertised window and return the
caller's own address ([`de25-uboot.md`](de25-uboot.md) §8). The service node is described as
`intel,agilex-svc` so the kernel keeps using that physical contract (§3, "The svc node"). The
tester confirmed on 2026-12-01 that the BL31 in their loads carried the patch.

The `RECONFIG_REQUEST` timeout seen on a 6.18-class driver (implementation path §2.6) is not
explained by this: it happens before any data submit, and that driver's request timeout was
300 ms where 7.3 waits 5000 ms (`stratix10-svc-client.h`).

### 4.2 Is the SMMU needed by the hardware? No

- **Evidence:** BL31 has a mode that does not involve the SMMU. Unless a caller asks for
  bypass, it programs the SDM address remapper with the DDR base and gives the SDM an address
  relative to it. U-Boot's `fpga load` uses exactly that path with a raw DDR address, and never
  enables the SMMU. Cores load over an HPS-first flash from U-Boot (T1) and from Linux (T3)
  with the SMMU off **[V #318, 2026-11-26]**, and the runtime loader (`package/de25-fpga-load`)
  passed on the same bench 2026-12-01. Every core load on the owner's board since 2026-12-04 runs the
  same way **[V]**.
- **What the other drivers say:** the vendor kernel refuses to run without the SMMU, and so does v7.4's driver for
  the agilex5 string. Both are driver policy, not a statement about the hardware.

The silicon is rev B (`POR_1` bit 1 clear, remap registers 0, SMMU off with `GBPA.ABORT` = 0;
T0, #318) [U11]. The fallback order, if SMMU-off ever fails, is in
[`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §8.

### 4.3 Why every `iommus` property stays

With `&smmu` disabled, `of_iommu_xlate()` returns `-ENODEV` for the unavailable IOMMU node
(`drivers/iommu/of_iommu.c`), and `of_iommu_configure()` treats that as "this device has no
IOMMU", not as an error. Every `iommus` phandle therefore goes inert at once, with no per-node
edits, and every master DMAs physically.

Deleting them would be wrong, because the SMMU-on leg must be a **one-line change**:
`arm_smmu_init_initial_stes()` fills *every* stream-table entry with `arm_smmu_make_abort_ste()`
(`arm-smmu-v3.c`), so under an enabled SMMU a master with no `iommus` property does not bypass
— it **aborts**. The tree is correct for both configurations; only `&smmu`'s `status` selects
between them.

For FPGA programming the SMMU-on shape needs two more things: the service node back on
`intel,agilex5-svc`, and a kernel whose service driver maps its buffers (v7.4 or a backport).
See [`de25-vendor-kernel-delta.md`](de25-vendor-kernel-delta.md) §6.3 and §8, test T5.

### 4.4 The `mmc0` DMA width (§8 Q2)

With the SMMU off the failure mode **cannot occur**: it is the IOVA allocator handing out an
address above bit 39 that a 40-bit-wired controller truncates, and with no translation there
are no IOVAs. Every DRAM address on this board is inside `0x8000_0000..0xBFFF_FFFF` (§3,
Memory). The v7.4 SD6HC driver data carries the 40-bit DMA mask for the SMMU-on leg (§2.7).

### 4.5 `dma-coherent` — absent until measured

`mmc0` has no `dma-coherent`, and `&gmac0` deletes the property it inherits from mainline's
dtsi ([U2]).

- **The asymmetry decides it.** `dma-coherent` on a master that is not coherent corrupts data
  silently. Leaving it off a master that is coherent is always correct and only slower, because
  the kernel then does the cache maintenance itself.
- **Nobody has measured coherency in the shape we ship.** Mainline and all three vendor trees assert the
  property with the SMMU **on**. We run with it off.
- **The only DE25 evidence for an untranslated shape is non-coherent.** The public DE25 port, on
  the vendor kernel, runs `gmac0` and the SD controller with no translation and with
  `dma-coherent` deleted. U-Boot also treats its DMA as non-coherent. An earlier port's setup
  notes recorded SD ADMA corruption under `iommu.passthrough=1` after a JTAG load.

A boot that corrupts the root filesystem is the hardest failure to diagnose, so the
property stays off. Both masters work without it. Restoring it on each master is an A/B measurement, not a default ([U2]).

---

## 5. Deliberate divergences from the reference files

Every difference a node-by-node diff against TERASIC/ALTERA/PORT turns up. D1–D6 are changes of
*form*; the content drops are in §3.

| # | Divergence | Why |
|---|---|---|
| D1 | `mmc0@10808000` → **`mmc@10808000`** | Generic node name (`mmc-controller.yaml`). The device is named from the translated `reg`, so `10808000.mmc` either way. |
| D2 | LED child `hps0` → **`led-0`** (ALTERA's form) | `leds-gpio.yaml` child pattern `(^led-[0-9a-f]$|led)`; `hps0` is rejected under `additionalProperties: false`. ABI unchanged: `/sys/class/leds/hps_led0` comes from `label`. |
| D3 | `ethernet-phy@0 { reg = <1>; }` → **`ethernet-phy@1 { reg = <1>; }`** | Silences `-Wunit_address_vs_reg`, the one dtc warning a verbatim transcription would add. A no-op: `of_mdiobus_register()` addresses PHYs from `reg`. All three references carry the mismatch. |
| D4 | `memory { … }` → **`memory@80000000 { … }`**, and 2 GiB → **1 GiB** | Unit address for dtc; size from the U-Boot DTS constant (§3, Memory). Both consumers still find the node: Linux scans `device_type = "memory"`, and U-Boot's `fdt_fixup_memory_banks()` uses libfdt's `fdt_subnode_offset()`, whose name comparison accepts a trailing `@unit-address`. |
| D5 | `model` → **`"Terasic DE25-Nano"`** | The board's name rather than a compilation of SoC and board. |
| D6 | `&watchdog4` loses `disable-over-current` | A watchdog has no over-current line. Copy-paste from `usb0`. |
| D7 | `&smmu` `okay` → **`disabled`** | The one *design* divergence (§4). All `iommus` properties retained so the reverse is a small change. |
| D8 | `mmc0` runs **`max-frequency = <50000000>`** with `cap-sd-highspeed` | SD high speed on the SD6HC driver's own timings (§2.8). |
| D9 | `/firmware/svc` `compatible` → **`intel,agilex-svc`** | Selects the physical-address SMC path our patched BL31 serves, on every kernel version (§3, "The svc node"). |
| D10 | `mmc0` and `gmac0` have no **`dma-coherent`** | Unmeasured with the SMMU off; non-coherent is always correct (§4.5). |
| D11 | `mmc0` caps mask clears caps1 bit 13 and the CAPS0 base-clock field, not bit 21 | Bit 21 (`SDHCI_CAN_DO_HISPD`) stays on for high speed (§2.8). |

---

## 6. What this document does **not** prove

- **That `mmc0` DMAs correctly under every shape.** §4.5 takes the safe side on coherency; [U2]
  records what is given up. §4.4's failure mode is out of reach with the SMMU off, which is a
  change of exposure, not a proof.
- **That a refused FPGA load fails cleanly through Linux.** A load the SDM refuses through the
  stratix10 service layer hangs it permanently instead of returning an error. U-Boot's
  boot script (`de25-boot/core.scr`) checks the core's HPS IO hash against the flash's before
  loading (`de25-uboot.md` §15).
- **PHY timing margins.** `phy-mode = "rgmii"` with the delays on the PCB is ALTERA's claim,
  cross-checked against the other two references. Ethernet works on the owner's board
  (2026-12-04, commit `81b662d`); its throughput and error rate have not been recorded. The PHY is a
  KSZ9031RNX by the board manual ([`de25-kernel-config.md`](de25-kernel-config.md) §4.3).

---

## 7. `[U]` — open and closed questions

### Open

| # | Question | Why it matters | How it is settled |
|---|---|---|---|
| **U2** | Are the SDMMC and gmac0 masters cache-coherent **with the SMMU off**? | `dma-coherent` on a non-coherent master is silent data corruption. The vendors' evidence is all SMMU-**on**. The reference DE25 tree's setup guide records ADMA corrupting early SD init under `iommu.passthrough=1` ([`de25-reference-implementation.md`](de25-reference-implementation.md), the "SD host needed capping at 25 MHz" finding). | Shipped non-coherent, so nothing depends on the answer. To restore the property: a sustained `dd` round trip with checksum on SD, and a multi-GiB checksummed transfer on Ethernet, each with and without it. |
| **U4** | Does the SD I/O rail need ALTERA's `regulator-gpio` on `portb 3`? | ALTERA wires `vqmmc-supply` to a 1.8 V/3.3 V level shifter; we rely on `no-1-8-v` plus the boot-default state. | Only matters if UHS is ever wanted under Linux. Until then the shifter never switches. |
| **U5** | `dr_mode` for `usb0` | Unset in all three references, so dwc2 reads OTG capability from the hardware. A MiSTer image wants host mode. | Observe `/sys/class/udc` and whether hubs enumerate; add `dr_mode = "host"` if OTG guesses wrong. |
| **U6** | Should the root compatible say `terasic,de25-nano`? | Currently claims to be an SoCDK. Nothing on arm64 reads it, but it is wrong. | A one-line upstream patch to `Documentation/devicetree/bindings/arm/altera.yaml`, then a one-line DTS change. |
| **U7** | Does `sdhci-caps`' 200 MHz base-clock constant match the silicon? | Moot with the SD6HC driver, which takes the base clock from `ciu` (§2.7). | Remove the property when convenient; no action needed. |
| **U8** | Do the five `fpga-mgr` binding warnings get fixed upstream? | Until then this DTB carries 5 warnings and a CI gate would have to allow-list them. | Watch Khairul's v6 fpga-mgr binding series (implementation path §8 Q4). Re-check on every kernel bump. |

### Closed

| # | Question | Answer |
|---|---|---|
| U1 | Is the console `uart1`? | **Yes [V].** The DE25 U-Boot tree sets `serial0 = &uart1` and `stdout-path = "serial0:…"`, and the PORT booted Linux on that console. See "Console UART". |
| U3 | Can default speed and the 25 MHz cap be lifted? | **Yes [V #318].** Linux runs SD high speed at 50 MHz on 7.4 (§2.8); U-Boot runs SD high speed too since 2026-12-04, because UHS wedged a SanDisk card ([`de25-uboot.md`](de25-uboot.md) §5.1). |
| U9 | Does BL31 hand back the svc buffer we think it does? | **Yes, from source (v2.15.0 and v2.16.0):** TF-A answers `0x80400000` with length `0x1C00000` (`plat/intel/soc/agilex5/include/socfpga_plat_def.h`, `plat/intel/soc/common/socfpga_sip_svc.c`), inside `service_reserved` (`0x80000000` + 32 MiB, `no-map`). `memory-region` is dead on mainline: the driver `memremap`s whatever the SMC returns. If a BL31 ever answered outside that region the driver would map live kernel RAM, so on a changed BL31 check `dyndbg='file stratix10-svc.c +p'` against `/proc/device-tree/reserved-memory/svcbuffer@0/reg` before the first load. The shipped v2.16.0 build runs on the owner's board and loads cores there since 2026-12-04, which it could not do with a wrong buffer window. |
| U10 | Can mainline's svc program the fabric, SMMU off, through the patched BL31? | **Yes [V #318].** Over an HPS-first flash: once from U-Boot (T1), 20 loads in a row from Linux plus one after each of 10 warm reboots (30 loads, T3) with the tester's own 25.1.1 pair. Main loads cores this way on the owner's board since 2026-12-04. `S2F/LWS2F bridge enable: Timeout hdskack` appears only on the first load after a warm reset. |
| U11 | Silicon revision, revision-A workaround bit, SDM remap registers, SMMU reset state? | **Rev B [V, T0 #318]:** `POR_1` bit 1 clear, remap registers 0, SMMU off with `GBPA.ABORT` = 0. |
| U12 | Does Linux's SDHCI reset at probe clear the SD6HC `HRS`/PHY registers U-Boot programmed? | **Yes [V, T0 #318]:** the reset zeroes `HRS07`/`10`/`16`, and 7.4's driver reprograms them (§2.8). |

