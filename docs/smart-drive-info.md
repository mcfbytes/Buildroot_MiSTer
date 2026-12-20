# Drive health: `smartctl` and Scripts > smart_drive_info.sh

**Status (2026-12-19): experimental, untested on hardware.** Shipped so testers with USB
and M.2 drives can report what their bridges pass through.

The DE10 image ships `smartctl` from smartmontools 7.5 (Buildroot's own package) and a
Scripts-menu tool that drives it with a gamepad. The `smartd` monitoring daemon is not
shipped.

## Why

A tester asked for smartmontools for the SuperStation One, a DE10-Nano carrier with an M.2
slot. Its M.2 drive sits behind a USB-to-NVMe bridge on the DE10's single dwc2 USB port.
Users report the bridge is "JMS583 or something", so most likely a JMicron JMS583
(USB ID `152d:0583`).

## What ships

- `/usr/sbin/smartctl`, about 860 KB stripped. It needs `libstdc++`, which the image
  already has. The drive database is compiled into the binary.
- `/usr/sbin/mister-smart-info`, the tool, and `Scripts/smart_drive_info.sh`, its
  launcher (the same shim shape as the other Scripts, ADR 0026).
- Nothing else. A post-install hook in `external.mk` deletes what upstream also installs:
  `smartd` (about 580 KB), `/etc/smartd.conf`, `smartd_warning.sh` and its directory,
  `update-smart-drivedb` (it needs `gpg` to verify downloads, which the image lacks) and
  `/usr/share/smartmontools/drivedb.h`. That file is the same database smartctl has built
  in. `scripts/ci-tests.sh` fails if `smartd` or its config comes back.

No kernel change. smartctl reaches a USB disk with `SG_IO` on `/dev/sdX`, which needs no
`CONFIG_CHR_DEV_SG`. `uas` and `usb-storage` are already built in.

## What can and cannot report SMART

- **SD cards have no SMART.** smartctl cannot query `/dev/mmcblk*`. The tool says so when
  only the SD card is present.
- **USB drives report SMART only if the bridge passes it through.**
  - SATA drives behind a SATA bridge: SAT (`-d sat`), which nearly all modern bridges do.
  - NVMe drives need a vendor passthrough: JMicron JMS583 (`-d sntjmicron`), ASMedia
    ASM2362 (`-d sntasmedia`), Realtek RTL9210 (`-d sntrealtek`).
  - Cheap flash sticks and some enclosures pass nothing. The drive then shows only its
    SCSI identity.
- `-d auto` uses smartctl's drive database, which knows most of these bridges by USB ID,
  but not all of them.

### How the tool picks a `-d` type

For each drive it tries, in order, and keeps the first that returns ATA or NVMe identity
data (`Device Model:` / `Model Family:` or `Model Number:`):

1. `auto`;
2. the type its USB ID implies, if known: `152d:0583` → `sntjmicron`, `174c:2362` →
   `sntasmedia`, `0bda:9210`/`0bda:9220` → `sntrealtek`;
3. `sntjmicron`, `sntasmedia`, `sntrealtek`, `sat`.

Each try has a 20-second timeout, because some bridges never answer a passthrough they do
not know. "Read through another bridge type" in the drive's menu tries any of these by
hand, plus `sat,12`, `usbjmicron` and `usbcypress`.

### NVMe self-tests through a bridge

Reading NVMe health through the JMS583 works. NVMe **self-tests** through it often do
not: the bridge does not pass the Device Self-test admin command. The tool runs
`smartctl -t short|long` with a 30-second timeout. If smartctl's exit status reports a
failed command, or the output does not say the test has begun, the tool shows smartctl's
answer and says the bridge refused the test. It does not wait or retry.

## The tool

`Scripts > smart_drive_info.sh` explains SMART, then lists `/dev/sd*` drives with media.
Each drive's menu offers:

| Item | smartctl |
|---|---|
| Health summary | `-H -A`, verdict and key figures first (reallocated/pending sectors, temperature, power-on hours; NVMe wear, spare, media errors) |
| Drive identity | `-i` |
| All SMART data | `-a` |
| Error log | `-l error` |
| Self-test progress and log | `-c` progress lines (ATA), then `-l selftest` |
| Start a short / long self-test | `-t short` / `-t long`, after a yes/no screen giving the drive's own time estimate (ATA polling time) |
| Abort a running self-test | `-X`, after a yes/no screen |
| Read through another bridge type | probes the chosen `-d` type |
| Save a full report | `--scan-open`, `-x`, the probe log and `lsusb -t` to `/media/fat/logs/smart/smart_<dev>_<model>_<time>.txt` |

Every result is a scrollable text box, and every choice is a menu or yes/no screen, so a
gamepad (up/down, A/Enter, B/Esc) is enough. smartctl's exit status bits are decoded
under each result (failing drive, attributes at threshold, errors logged).

Only self-tests send anything but reads to the drive. Self-tests run inside the drive and
change no data. There are no SMART enable/disable, attribute-autosave, standby or firmware
actions.

Over SSH: `mister-smart-info status` (health and identity of every USB drive) and
`mister-smart-info report [sdX]` (save reports). Without a terminal and `dialog` the
tool prints the `status` view.

## For testers

1. Plug in the drive (or boot with the M.2 drive fitted), then run
   **Scripts > smart_drive_info.sh**.
2. Pick the drive. The menu header says which `-d` type worked, or that none did.
3. Look at **Health summary**. Optionally start a **short self-test**, wait two minutes,
   and open **Self-test progress and log**.
4. Pick **Save a full report** and share the file from `/media/fat/logs/smart/` (over
   the network, or with the SD card in a PC), along with what the bridge is.

Useful to hear either way: the USB ID in the report, whether `-d auto` found the drive,
and whether self-tests started.
