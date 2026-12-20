# Frequently asked questions

---

## Is this safe to run?

**This is a personal-use project.** It has not yet reached the sustainability
sign-off gate described in
[ADR 0014](../decisions/0014-sustainability-deferred-not-waived.md): a named maintainer
has not yet committed, in writing, to tracking upstream `6.18.y` kernel security releases
through their end of life. Until that happens, this is offered opt-in, to people who
understand that posture — see [`beta-testing.md`](beta-testing.md) for the fuller
picture.

Hardware validation to date: **boot, Bluetooth (controller pairing), WiFi (WPA3 5 GHz
auto-connect), and the Downloader (HTTPS update) have all been confirmed on one real
DE10-Nano board.** Samba and MIDI are currently build- and CI-verified only — they have
not yet been exercised on real hardware. Treat anything not listed above as unverified in
practice until proven otherwise on your own hardware.

The kernel is pinned to a specific release on the **6.18 LTS** line (which release moves
with upstream stable — `configs/fragments/de10nano.fragment` is the pin), and the 6.18 line
**has booted on real hardware** — from the CI-built artifact rather than a local build,
with every out-of-tree module present, Bluetooth firmware loading, and no kernel
BUG/Oops/panic. WiFi is confirmed too: the RTL8822BU auto-connects at boot to a
**WPA3/SAE** network (PMF required), driven by **mainline `rtw88`** rather than an
out-of-tree driver.

One real bug has been found and fixed on hardware since then, and it is worth knowing
about because it explains why "it compiles and boots" is not the same as "it is correct":
early builds **auto-overclocked the board to 1.2 GHz**, because the carried overclock
driver was written for 5.15 and a kernel flag it relied on changed meaning in 6.18. It is
fixed — the default is 800 MHz and the overclock is opt-in again — but that is the class
of defect a five-year forward-port produces, and it is why the hardware list above is
deliberately short.

---

<a id="whats-the-default-root-password-and-is-that-a-problem"></a>
<a id="remote-login"></a>
## How do I log in over SSH or FTP? What's the root password?

**It depends on how the card was set up.** Stock MiSTer lets anyone on your network log
in as root over SSH and FTP with the password `1`, which is printed in every guide.

- **Updated from stock or from an earlier release of this image:** nothing changes.
  SSH and FTP accept root with the root password, as before.
- **Flashed from this project's SD card image:** the card starts **hardened**. SSH
  accepts only a key, SSH forwarding reaches only Transmission's web UI, and there is no
  FTP server at all.

The difference is one file on the card, `linux/security.conf`. The SD card image ships
it; an update never creates or changes it, and **no file means stock behaviour**.

**Change it with Scripts > security.sh** from the MiSTer menu. It shows the current
settings and offers two presets, *Hardened* and *Stock*, plus each setting on its own.
Over SSH the same tool is `mister-security status`, `mister-security harden`,
`mister-security stock`, or `mister-security set <setting> <value>`. It rewrites the
file and restarts SSH and FTP, so you do not need to reboot. You can also edit the file
from a PC and reboot; deleting it gives you stock behaviour.

| Setting | Stock (no file) | Hardened (new SD card) |
|---|---|---|
| `ssh_password` | `yes`: root can log in with the password | `no`: SSH and SFTP take only a key |
| `ssh_forwarding` | `stock`: any SSH port forward | `limited`: only Transmission's web UI (port 9091) |
| `ftp` | `stock`: root FTP with the password, anonymous FTP too | `off`: no FTP server |
| `ftp_drop_caps` | `no` | `yes`: once FTP is on, a logged-in session loses root's powers beyond file transfer |

**Turning FTP on.** Pick one of the two FTP modes:

- `ftp=stock`: exactly what stock does, anonymous login included.
- `ftp=lan`: root with the root password, from your home network only (addresses
  starting `192.168.`, `10.`, `172.16.`-`172.31.`, `169.254.`), no anonymous login,
  and passive ports 50000-50099. If you reach your
  MiSTer from elsewhere (a VPN with other addresses, a port-forward), also set
  `ftp_allow_any=yes`.

Over SSH: `mister-security set ftp lan`. Both modes see the whole filesystem, as stock
does, so copying a new `linux.img` or kernel into `/media/fat/linux` works as before.

**`ftp_drop_caps`** is an option for either mode, and defence in depth only: the FTP
server runs in a minijail and each session keeps just what file transfer needs (writing
files anywhere, active mode). It cannot stop someone with the password from replacing
`/media/fat/MiSTer`, which runs as root; the password and the network are what protect
FTP. It does stop a break-in through the FTP server from loading kernel modules, touching
raw devices or mounting things. Set it to `no` if something you rely on stops working.

**With `ssh_password=no` you need a key.** Put your public key in
`config/authorized_keys` on the card ([how](#ssh-key-persist)). SSH and SFTP then work
with the key, and keep working after every update. Most "FTP" programs (WinSCP,
FileZilla, Cyberduck) also speak SFTP, which uses the same key and encrypts everything.
Without a key, sshd still runs but nobody can log in; the boot messages say
`NO REMOTE LOGIN`. Adding a key is enough; you do not need to reboot.

**FTP sends the password unencrypted.** Use SFTP when you can.

**The console is not affected.** The root password is still stock's `1` on the serial
console, and the MiSTer menu and its Scripts work as always. Someone who can touch the
board can already pull the card, so a password there would protect nothing.

**If root can log in with a password, change it** on any network you do not fully
control: log in and run `passwd`. **An image update puts it back to `1`**, because
`/etc/shadow` lives inside `linux.img`, which an update replaces. Re-run `passwd` after
every update until the persistence work in
[ADR 0031](../decisions/0031-secure-by-default-network-posture.md) lands. A key on the
card survives updates already. (An empty password is always refused.)

---

<a id="ssh-host-keys-changed"></a>
## My SSH client says the host key changed / warns about a possible attack. What's going on?

This is expected, and it's actually a security improvement over stock, not a regression.

**Stock MiSTer ships the exact same SSH host keys, baked into the image, on every single
device.** Anyone who has ever looked at a stock `linux.img` has those keys; there is no
way to change them from a stock image, and there is no host-key warning to protect you
from impersonation, because every stock box presents the same "valid-looking" key.

**This image generates a unique SSH host key per device, the first time it boots** (see
[ADR 0015](../decisions/0015-per-device-ssh-host-keys.md) for the full mechanism and
rationale — it mirrors the same approach stock already uses for Bluetooth pairing keys).
The key is generated once and then persists on the SD card's data partition across
ordinary reboots and future updates of this image.

The consequence: the very first time you connect to this image over SSH, your client will
refuse, because it remembers the *old* key (stock's shared key, or a previous device's
key) and this box is presenting a genuinely different one. This is your SSH client
correctly noticing that the server's identity changed — because it did. Clear the old
entry once, per client:

```sh
ssh-keygen -R mister.lan        # or: ssh-keygen -R <the box's IP address>
```

You'll see this same one-time warning again if you ever [roll back](rollback.md) to
stock (the key reverts to stock's shared key) or move between different MiSTer devices
running this image.

---

<a id="ssh-key-persist"></a>
## How do I log in with an SSH key, and make it survive image updates?

Put your **public** key in a file called `authorized_keys` in the `config` folder on the
card's main (exFAT) partition — the same partition you see when you put the card in your
PC:

```
/media/fat/config/authorized_keys      # on the box
<card>\config\authorized_keys          # from Windows/macOS with a card reader
```

Paste in the contents of your **`.pub`** file (e.g. `~/.ssh/id_ed25519.pub`) — one key
per line, more than one key is fine. That's the whole procedure: no shell access needed,
no script to edit, and it works from any OS. Then connect normally:

```sh
ssh -i ~/.ssh/id_ed25519 root@mister.lan
```

**Why that location, and why it survives an update.** An OS update replaces `linux.img`
wholesale. The usual place for a key, `/root/.ssh/authorized_keys`, lives *inside* that
file, so the update throws it away. (You *can* put a key there once you are logged in —
the root filesystem starts read-only and becomes writable when you log in — but you need
to be logged in first, which is awkward when the key is how you wanted to log in, and it
is gone again after the next update.) The exFAT partition is never reflashed, so a key
kept there is picked up again after every update. `sshd` reads both locations, so you do
not have to choose.

It is also the file the community's `security_fixes.sh` script has used since 2021, so a
key you already set up for stock MiSTer works here as-is — with one difference in your
favour: that script *copies* the key into `linux.img` and therefore has to be re-run
after every OS update, while this image reads the card file directly and never needs it
re-run.

> **This location moved.** Beta releases up to and including `v2026.09.16-beta` read
> `/media/fat/`**`linux`**`/authorized_keys` instead. If that is where your key is, you do
> not have to do anything: the first boot after updating moves it to
> `/media/fat/config/authorized_keys` for you (merging it in if you already had keys
> there), prints a line to the console saying so, and removes the old file. Nothing is
> deleted until the new file is confirmed to hold every key the old one had, and if the
> move cannot be completed, that boot keeps reading the old location so key login still
> works.

This is the same principle as the per-device host keys above: anything that must outlive
an update lives on the data partition, not in the image.

> **Note:** the key file is read by the SSH server as root, so treat the card as you would
> any machine you can log into. Put only your **public** key there — never a private key.
> With `ssh_password=no` ([Scripts > security.sh](#remote-login)) SSH is key-only;
> otherwise both the key and the password
> work.

---

## What actually changed vs. stock?

| | Stock | This project |
|---|---|---|
| Kernel | **5.15.1** (forked Nov 2021; never took a single `5.15.y` stable update) | **6.18** LTS, on a stable `.y` line with ongoing security backports |
| Buildroot | **2021.02.4** | **2026.05.2** — roughly five years newer |
| glibc | **2.31** | **2.43** |
| OpenSSL | **1.1.1** (end-of-life since 2023-09-11 — no upstream fixes since) | **3.5.10** (LTS series) |
| WiFi drivers | Six out-of-tree vendor forks, no WPA3 for several chips | Mainline `rtw88`/`rtw89`/`rtl8xxxu`/`mt7921u` etc. where mainline covers the chip (kept as out-of-tree only for the handful of chips mainline still doesn't drive) — **WPA3/SAE hardware-verified working**, which the out-of-tree fork it replaces was not |
| USB controller/HID support | Stock's existing set | Broader — several additional mainline HID drivers (gamepad and input device support mainline gained since 2021) |

Full detail with citations: [`../version-delta.md`](../version-delta.md) (versions) and
[`../patch-provenance.md`](../patch-provenance.md) (kernel patch-by-patch disposition).

**One known regression, stated plainly:** the **Logitech G923 PlayStation-mode** wheel
loses force feedback and range control (steering, pedals, and buttons still work as a
plain joystick). This is a deliberate, documented trade-off — the G923 **Xbox** variant,
and all G29/G27/G25 wheels, are fully supported with force feedback intact. See
[`../patch-provenance.md`](../patch-provenance.md) §9.3 for the full reasoning.

---

## How do updates work? Will I get stuck in a re-flash loop?

No. Every release is offered exactly once. Earlier in this project's development, the
version scheme used to derive the published update version had a real bug that would have
caused exactly that loop (every Downloader run would have looked like a new update was
available, forever, re-flashing the bootloader each time). That has been fixed at the
source: the image's own internal version stamp and the published update version are now
both derived from the release's own tagged date, so they always agree, and a device that's
already up to date is correctly recognized as such on every subsequent run. See
[ADR 0018](../decisions/0018-db-json-version-is-release-date-driven.md) for the full
mechanism, if you're curious.

Practically: opt in once (see [`onboarding.md`](onboarding.md)), then run
`Scripts/update_linux_modernization.sh` whenever you want to pull a new release — it uses
the same on-device Downloader machinery official updates use, and a device already on the
current release is correctly recognised as such and left alone.

**Note that this image does *not* install itself during a routine `update_all.sh` run**,
by design. Opting in sets `update_linux = false`, which stops *every* normal run from
applying *any* Linux image — that is what keeps the official image from overwriting this
one, since the two would otherwise race for the single Linux update slot the Downloader
allows per run. Your cores keep updating exactly as before; only the Linux image is
gated, and only that one script lifts the gate.

---

<a id="reverted-to-stock"></a>
## I was running this image, ran my normal update, and it put stock back. Was that a bug?

No — and it's worth knowing why, because the same mechanism is what makes rollback safe.

The version check is a plain "is it different?" comparison. It has **no concept of newer
or older**: there is no date parsing and no `<`/`>` anywhere in it. So whenever the
official database is the only one offering a Linux entry, it sees that your version isn't
the official one and reinstalls stock — regardless of your version being "higher."

It happens whenever `update_linux` is **not** `false` on that card, because that setting
is the only thing standing between the official Linux entry and your image. The usual
causes:

- **The image was installed some other way** — copied on by hand, restored from a backup —
  without ever running `Scripts/update_linux_modernization.sh`, so the setting was never
  written. Run it once; see [`onboarding.md`](onboarding.md#step-1).
- **Something set `update_linux` back to `true`.** Boot-time upkeep repairs this on the
  next boot, so it should be self-correcting. Check with
  `Scripts/update_linux_modernization.sh --status`.
- **An updater launched under a different script name.** The Downloader derives which
  `.ini` it reads from the launcher's own filename, so a renamed copy (say
  `Scripts/mycopy.sh`) reads `/media/fat/mycopy.ini` — a file we have never written, where
  the Linux update defaults to on. `update.sh` and `update_all.sh` both reach
  `downloader.ini` and are unaffected; see
  [ADR 0025](../decisions/0025-update-linux-kill-switch-and-private-updater.md).

**How to tell it happened at all:** this image records the version it expects, and the
next boot after a revert prints a loud banner on the console and writes
`Scripts/.config/mister_linux_modernization/REVERTED`.

**The fix in every case:** run `Scripts/update_linux_modernization.sh`. It repairs the
setting and reinstalls the image. (If you *wanted* stock back, congratulations — you've
already done it. See [`rollback.md`](rollback.md).)

---

<a id="opted-in-nothing-happened"></a>
## I opted in, the update ran fine, and nothing happened. Why?

In order of how often it's the cause:

1. **You ran a *normal* update, not this project's script.** This is by far the most
   common reason, and it is intentional: `update_all.sh` and `Scripts/update.sh`
   deliberately apply no Linux image at all now. Run
   `Scripts/update_linux_modernization.sh` — that is the only thing that updates this
   image.
2. **You're already on this image.** Updates are offered once; if your `/MiSTer.version`
   already matches the current release, a run that changes nothing is the correct result.
   `--status` tells you both numbers side by side.
3. **The script reported "UPDATE DID NOT HAPPEN".** That is not the same as nothing
   happening — it means the Downloader ran, reported no error, and still installed no
   image. The usual cause is running out of space on `/media/fat` partway through
   extraction. The Downloader's exit code cannot report that (it does not inspect the
   Linux update's result at all), which is exactly why the script checks separately.
   Free some space and try again; the log named in that message says which phase failed.

The quickest way to distinguish these is a deterministic one-off run:
`/media/fat/Scripts/update.sh --run-only mister_linux_modernization`. If that installs the
image, the problem was #3 or #4. If it still does nothing, it's #1 or #2.

---

## My MiSTer picked its own timezone by itself. What was that?

**This image looks up your timezone once**, the first time it connects to a network, and
writes it to `/media/fat/linux/timezone` — the file `/etc/localtime` points at, and the
same file the community `timezone.sh` script writes. Stock leaves that file missing, so a
fresh card runs on **UTC** forever unless you go and set it by hand; if you are anywhere
west of Greenwich, every save-state timestamp, screenshot name and OSD clock is quietly
wrong.

**What is sent.** A request to `ip-api.com` — the same service `timezone.sh`'s
"Automatic" mode uses — which sees your public IP and answers with a timezone name like
`America/New_York`. That is the whole exchange: the request carries nothing else, and
nothing is stored remotely. It happens **once**: once a provider has answered with a
timezone name, the box never asks again.

A captive portal — a hotel or airport login page, or an ISP that shows a search page for a
name that does not exist — does **not** count as an answer, even though it replies. Those
networks stop intercepting eventually, and the box would be stuck on UTC forever if a login
page could use up its one lookup.

**That first request is plain HTTP, not HTTPS.** ip-api.com's free tier does not offer TLS,
and it is the provider the community script already uses. So anyone who controls your
network can read that request, and can answer it in place of ip-api. What that buys them is
a wrong clock: the answer is only ever used to pick a file out of the zoneinfo already on
your card, and anything that is not a timezone this image ships is discarded unread. It
cannot become a download, a command, or a file of their choosing. A second provider,
`ipapi.co`, is tried over HTTPS when the first does not answer — which also covers networks
that block or intercept plain HTTP. If a cleartext request is not acceptable on your
network at all, opt out below and set the timezone by hand.

**It will never overwrite a timezone you set.** Run `timezone.sh`, or drop a zoneinfo
file at `/media/fat/linux/timezone` yourself, and that is final.

**To opt out before it ever runs**, create an empty file called `timezone.autodetect` in
the `linux` folder of your SD card, next to `wpa_supplicant.conf`. Nothing will be sent.
(That is the same file the box writes itself once a provider has answered — you can open
it, it explains itself.)

**If your box had no network on its first boot, nothing is lost.** Being offline is not an
answer, so the one guess is not spent — and nothing is even sent, because the lookup is not
something the box does at boot and then gives up on. It is attached to the moment the
network actually arrives, so with no network there is nothing to send and nothing to give
up on. That moment is when the box gets an address: finish setting up Wi-Fi, and it fires on that connection, whether that is
the same boot or three boots later. (It is a dhcpcd hook, sitting in the same place as the
one dhcpcd uses to update `/etc/resolv.conf`.) If you use a **static IP** set only in
`/etc/network/interfaces`, dhcpcd never runs and this never fires — set the timezone with
`timezone.sh`.

**One cosmetic wrinkle on the boot where it lands:** the menu clock can still show UTC
until you reboot once. The timezone is read by each program when it starts, and the MiSTer
menu starts before the lookup finishes. It is correct from the next boot on, permanently.

**To make it try again** after it has settled on something you do not want: delete both
`timezone` and `timezone.autodetect` from the `linux` folder, then reconnect or reboot — or just run
`timezone.sh`, which is quicker and lets you pick.

Full reasoning, including why geo-IP rather than something that talks to nobody:
[ADR 0025](../decisions/0025-first-boot-timezone-autodetect.md).

---

## Can I check my SD card for corruption?

Yes — **Scripts > check_storage.sh**.

MiSTer's data partition is exFAT, which has **no journal**. Every save, config and
screenshot is written straight through to the card, but a multi-step change (allocate
space, update the map, write the directory entry) is not one atomic operation. Pull the
power in the wrong millisecond and the card can be left with a small inconsistency. It is
rare per power cut — but nothing ever cleans it up, so it accumulates over the years, and
Windows will start offering to "Scan and fix" a card that never gets scanned.

Nothing does this automatically, on purpose. See below.

**What the script does.** It runs a **read-only** check while the MiSTer is running,
showing progress on screen. It changes nothing and is safe to run at any time. How long it
takes depends on how many files are on the card, not how big it is — seconds on a fresh
card, several minutes on a full one.

* **No problems found** → it says so and stops. Nothing else happens. This is the usual
  outcome.
* **Problems found** → it shows them, tells you how long the repair will take (measured on
  *your* card, by the check it just ran), and asks you to confirm in a yes/no box. **You do
  not need a keyboard** — move with the d-pad, pick with your controller's first button,
  back out with the second. The box starts on **No**, so nothing happens unless you
  deliberately move to Yes. If you walk away, it times out and changes nothing.

**If you say yes, read this.** The repair runs on the **next boot** — it cannot run while
the MiSTer is on, because the MiSTer is running from a file on the very partition being
repaired. During it:

* **The screen stays black the whole time. There is no picture and no progress bar.** The
  MiSTer cannot display anything that early in boot. This is normal, and it is the reason
  the repair is never scheduled behind your back.
* **Do not power off.** Interrupting a repair is far more dangerous than the problems it is
  fixing.
* It runs **once**. If you do power-cycle through it, the next boot comes up normally rather
  than trying again — so you can never get stuck in a loop of long boots.

**To cancel** a scheduled repair before rebooting: `mister-fsck-exfat --cancel` over SSH.
Running the script again will *tell* you a repair is still scheduled, but it will not call
it off by itself — a check run against a card that is in use cannot prove a repair is
unnecessary, so it does not overrule a decision you already made. Over SSH you also get
`--status`, `--check-only` and `--schedule`.

**Some findings are false alarms.** The check runs while the card is in use, so files move
underneath it. Treat the result as a strong hint, not a verdict — and run it from the
Scripts menu with no core loaded, which is the quietest the card ever is.

Full reasoning, including why this is not automatic and why the card is not simply
formatted as ext4:
[ADR 0026](../decisions/0026-user-driven-exfat-fsck.md).

---

## My Logitech keyboard came with a different receiver. Can I pair it?

Usually — **Scripts > pair_logitech.sh**.

First, the case that needs nothing: if the keyboard or mouse came **in the same box** as
its little USB receiver, it is already paired and just works. Plug the receiver in. That is
true on stock too, and it covers most people.

This script is for the other case — binding a device to a receiver it did not ship with.
A lost or dead dongle and a spare from the drawer; a second-hand receiver that remembers
somebody else's keyboard; a keyboard and a mouse you would rather have on one dongle than
two. There is no way to do that without a tool, because the pairing handshake is the one
part of Logitech support that Linux has no built-in interface for.

**Run it, then switch the device off and on.** With one receiver plugged in it asks nothing
at all — which is on purpose, because if the keyboard you are pairing is your only keyboard
then you have no way to answer a question. Pick the entry with a gamepad and follow the
screen. It tells you afterwards whether the device actually paired, rather than leaving you
to guess.

**It does not work with every Logitech receiver.** The small ones marked **Unifying**
(an orange star) and the plain **Nano** receivers, yes. **Bolt** receivers (a newer, larger
logo) and the **Lightspeed** dongles that come with gaming mice, no — those speak a
different pairing protocol. The script recognises them and says so rather than failing
mysteriously. Pair those on a PC or Mac and bring the receiver back; once paired, the
MiSTer drives them perfectly well.

Bluetooth Logitech devices are a different thing entirely and have no dongle — those pair
with **btpair**, the same as any other Bluetooth controller.

Over SSH there is more: `mister-pair-logitech list` shows every receiver and all six of its
slots, and `unpair` frees one when the receiver is full. Full detail:
[docs/logitech-pairing.md](../logitech-pairing.md).

---

## My overclock script sets scaling_max_freq to 1200000 but the CPU stays at 800 MHz

This is expected on this image, and it takes one extra command.

**The kernel has a `boost` switch that must be turned on before `scaling_max_freq` can go above
800 MHz.** Community overclock scripts written for stock 5.15 (which never had this switch) or
for this image before it added one write only `scaling_max_freq` and expect that alone to reach
1000/1200 MHz. On this kernel, writing `scaling_max_freq` above `800000` is silently clamped back
to `800000` until you also do:

```sh
echo 1 > /sys/devices/system/cpu/cpufreq/boost
```

After that, `scaling_max_freq` (or `scaling_setspeed` under the `userspace` governor) can reach
`1000000`/`1200000` as before. This switch exists because of the auto-overclock bug mentioned
above — **the fix for "the board silently overclocks itself and can hang"** was to make the
1000/1200 MHz rows opt-in (`boost` off by default) rather than always available, and this is the
one-line cost of that fix to a script that used to just write `scaling_max_freq`. If you maintain
an overclock script, add the `echo 1 > .../cpufreq/boost` line once, before any
`scaling_max_freq` write.

---

<a id="how-to-report-a-bug"></a>
## How do I report a bug?

Please use the issue templates — they exist specifically to make sure the details needed
to actually diagnose a hardware-adjacent bug are included:

- **Bug Report** template — requires your `/MiSTer.version` (read the first 6 bytes of
  that file), a description of what went wrong, and kernel output (`dmesg`). A serial
  console log (see [`serial-recovery.md`](serial-recovery.md)) is optional but by far the
  most valuable thing you can attach if you have one, especially for anything boot-related.
- **Hardware Test Report** template — for reporting what does and doesn't work on your
  specific board/peripheral combination, even if nothing is actually broken. This is how
  the hardware compatibility matrix grows beyond the one board this project has been
  validated on so far.

Both templates are visible on the repository's Issues page. The more specific the
`MiSTer.version`, `dmesg` excerpt, and (if available) serial log, the faster any real
problem can be narrowed down — this project has one validated board and no dedicated
support staff, so a well-filled-out report genuinely determines whether a bug is fixable
at all.

---

## Can the MiSTer download torrents by itself?

Yes, but you have to switch it on — and on a fresh card **nothing is running and nothing
is listening**. The image ships `transmission-daemon`; it stays off until you make one
directory:

```sh
mkdir -p /media/fat/linux/transmission
/etc/init.d/S92transmission start
```

From then on it starts at every boot, and everything it remembers — settings, which
torrents you have, how far each one got, what you are seeding — lives in that directory on
the card, so **an OS update does not touch it**. Delete or rename the directory and the
feature is gone again, completely.

Why it is here: a lot of freely redistributable material — homebrew, public-domain
collections, large preservation archives — is only published over BitTorrent, because the
people publishing it cannot pay for the bandwidth to hand it out directly. A MiSTer is a
good machine for that: it is often left on, it already has the big card in it, and it can
keep sharing back what it fetched. If you have more than one MiSTer on the same network,
they will find each other and swap pieces at LAN speed instead of each pulling the same
files over your internet connection.

**Driving it.** Everything goes through `transmission-remote` over SSH. The habit worth
learning on a big collection is to add it *paused*, look at what is in it, and pick:

```sh
transmission-remote --start-paused -a '<magnet or .torrent URL>'
transmission-remote -l                 # list, with id numbers
transmission-remote -t 1 --files       # what is in torrent 1
transmission-remote -t 1 -G all -g 3,7 # deselect all, then take files 3 and 7
transmission-remote -t 1 -s            # start
```

Added *running*, it fetches the whole thing, which on a collection torrent can be hundreds
of gigabytes.

**The web interface** is deliberately not reachable from other machines — the daemon only
listens on the board itself. To use it, forward the port from your PC:

```sh
ssh -L 9091:127.0.0.1:9091 root@mister.lan
```

then open `http://127.0.0.1:9091/`. That is on purpose: a remote-control port with no
password on it should not be sitting on your network, and it is also why the board does
**not** ask your router to open a port for it. Everything still works — it just shares a
little more slowly than a machine with an open port would.

Full details, including what this does and does not support: [`../bittorrent.md`](../bittorrent.md).

---

## Does my MiSTer do IPv6?

It can, but it is off unless you turn it on. Stock MiSTer has no IPv6 at all. This image
builds it into the kernel, then disables it on every network interface at boot, so a
fresh card behaves exactly like stock.

Why off? Your router's NAT is most likely what keeps your MiSTer unreachable from the
internet today. IPv6 usually gives the box a public address, and no firewall ruleset
ships by default (see the next question). SSH would then be reachable from anywhere your
router allows.

To turn it on, create `/media/fat/linux/sysctl.conf` with these two lines and reboot:

```
net.ipv6.conf.all.disable_ipv6 = 0
net.ipv6.conf.default.disable_ipv6 = 0
```

dhcpcd then configures a stable-private SLAAC address. FTP stays IPv4-only either way.
`ping6` and `traceroute6` are available for troubleshooting. Delete the file and reboot
to turn it back off. The OSD still shows only your IPv4 address.

## Why does this image change the kernel's memory-compaction and writeback settings?

When free memory gets fragmented, the kernel *compacts* it: it moves pages around to make
larger contiguous blocks. By default it will also move pages a program has locked in RAM.
A real-time program locks its memory precisely so it never waits on the kernel. When one
of its locked pages is moved, the program stalls until the move finishes.

A main binary that runs a real-time thread to feed the core is exactly that kind of program.
With forced compaction running, such a thread was measured stalling for 21 ms, longer than a
whole frame, and a TAS replay lost sync. So the image ships
`/etc/sysctl.d/10-compaction.conf`, which sets:

```
vm.compact_unevictable_allowed = 0
vm.compaction_proactiveness = 0
```

The first stops compaction from moving locked pages. The second stops the kernel compacting
in the background on its own. Compaction still runs when something actually needs a large
block. Real-time (PREEMPT_RT) kernels already default the first setting to 0 for this
reason. Stock MiSTer's own binary does not lock its memory, so it is unaffected either way.

To go back to the kernel defaults, add these two lines to `/media/fat/linux/sysctl.conf`
(create it if it does not exist, or add them below your IPv6 lines) and reboot:

```
vm.compact_unevictable_allowed = 1
vm.compaction_proactiveness = 20
```

That file is applied after everything in `/etc/sysctl.d/`, so its values win.

The same thread is also held up by *writeback*, the kernel work that flushes written files
out to their disk or share. The DE10-Nano has two CPUs, and a real-time main binary keeps
its time-critical thread on CPU 1. When a program writes to a network share (a CIFS/SMB
mount), the kernel's writeback worker can run on that same CPU for tens of milliseconds at
a time: 25-39 ms was measured, again longer than a frame. Moving writeback to CPU 0 alone
removed it in all three runs. This setting is not a sysctl, so the image applies it at boot from
`/etc/init.d/S02writeback-cpumask`, which runs:

```
echo 1 > /sys/bus/workqueue/devices/writeback/cpumask
```

The value is a CPU bitmask: `1` is CPU 0 only, `3` (the kernel default) is both. Writeback
to a local SD card or USB drive is still done, just on CPU 0. A kernel without the file is
left alone. To go back to the default, add this line to `/media/fat/linux/user-startup.sh`
(create it if it does not exist), which runs after the boot script:

```
echo 3 > /sys/bus/workqueue/devices/writeback/cpumask
```

One more writeback setting replaces stock's `/etc/resync`, a script that ran `sync` every
5 seconds. Your SD card's data partition is mounted so that every write goes straight to
the card, so the script did nothing for it. It did matter for the Linux system image
(`linux/linux.img`): files written there once you log in can sit in memory for up to 30
seconds before reaching the card. `/etc/sysctl.d/20-writeback.conf` shortens that to 5:

```
vm.dirty_expire_centisecs = 500
vm.dirty_writeback_centisecs = 500
```

To go back to the kernel default of 30 seconds, add `vm.dirty_expire_centisecs = 3000`
to `/media/fat/linux/sysctl.conf` and reboot.

## What does Scripts > usb_full_speed_mode.sh do?

It switches the MiSTer's USB port to *full speed* (12 Mbit/s). At that speed the USB
controller schedules transfers itself, and its interrupts drop from about 9,000 a second
to about 100. That frees CPU 0, which loads files, streams CD images and runs the network.
The MiSTer main program runs on CPU 1, so input lag does not change.

The cost is that every USB device runs at 12 Mbit/s or less. USB drives get very slow,
USB Wi-Fi and Ethernet adapters slow down or stop working, and 1000 Hz controllers and mice
are read at 500 Hz. Pads, keyboards, mice and Bluetooth dongles otherwise work as before.

Pick the entry with a gamepad. Switching disconnects all USB devices for a second or two.
By default the change lasts until the next reboot. Choose "every boot" to keep it; that
writes `/media/fat/linux/usb_full_speed`, and deleting the file turns it off again. The
script will not switch while a USB drive is mounted. Details:
[`dwc2-usb-irq.md`](../dwc2-usb-irq.md#switching-it-from-the-scripts-menu).

## What does Scripts > cpu_isolation.sh do?

The MiSTer main program runs on CPU 1. Linux can still put other work there, such as an
update, unpacking, a file transfer or Samba, and while it does the main program gets only
part of that CPU. This script keeps every other Linux program on CPU 0.

That may stop occasional stutter while something runs in the background. The cost is that
Linux work gets one CPU instead of two, so updates and file transfers can take longer.

There are two ways to switch it on:

- **Now**: moves the running programs to CPU 0. It lasts until the next reboot, or pick
  "every boot", which writes `/media/fat/linux/cpu_isolation` (delete it to stop).
- **Advanced**: adds `isolcpus=domain,managed_irq,1 irqaffinity=0` to the kernel command
  line in `/media/fat/linux/u-boot.txt` and applies after a reboot. Only the `v=` line is
  changed, and the old file is kept as `u-boot.txt.before-cpu-isolation`.

Details, including why `irqaffinity=0` changes nothing on this board:
[`cpu-isolation.md`](../cpu-isolation.md).

## What does Scripts > smart_drive_info.sh do?

It shows the health record (SMART) of a USB drive, or of an M.2 drive on a carrier board
that connects it over USB: temperature, hours powered on, wear and errors. It can also
start the drive's own short or long self-test, which changes nothing on the drive, and save
a full report to `/media/fat/logs/smart/` to share.

SD cards have no SMART, so the MiSTer's SD card cannot be checked this way. A USB drive
reports SMART only if its USB bridge passes it on. Many do, but NVMe bridges often refuse
self-tests. Details: [`smart-drive-info.md`](../smart-drive-info.md).

## Can I run a firewall?

Yes. The image ships `nft` (nftables) and the legacy `iptables`/`ip6tables`, but no rules:
a fresh card accepts the same connections as stock. To load a ruleset at every boot, put
it in `/media/fat/linux/nftables.conf`. This example accepts everything from your local
network and drops unsolicited traffic from anywhere else, over IPv4 and IPv6 alike:

```
flush ruleset
table inet filter {
	chain input {
		type filter hook input priority filter; policy drop;
		ct state established,related accept
		ct state invalid drop
		iif lo accept
		meta l4proto { icmp, ipv6-icmp } accept
		ip saddr { 10.0.0.0/8, 172.16.0.0/12, 192.168.0.0/16 } accept
		ip6 saddr { fe80::/10, fc00::/7 } accept
	}
}
```

Check it before you reboot with `nft -c -f /media/fat/linux/nftables.conf`, and apply it
straight away with `/etc/init.d/S35nftables restart`. A mistake can lock you out of SSH
and FTP. If it does, delete the file from the card on another computer, or log in on the
serial console. Run `nft flush ruleset` to remove the rules until the next boot.

## See also

- [`onboarding.md`](onboarding.md) — how to opt in, and why there is no longer a multi-database race to lose
- [`rollback.md`](rollback.md) — how to get back to stock
- [`serial-recovery.md`](serial-recovery.md) — recovering a box that won't boot
- [`beta-testing.md`](beta-testing.md) — the broader personal-use/beta posture
- [`../logitech-pairing.md`](../logitech-pairing.md) — which Logitech receivers can be paired on-box, and why the others cannot
- [`../bittorrent.md`](../bittorrent.md) — the BitTorrent client: turning it on, driving it, and its limits
- [ADR 0014](../decisions/0014-sustainability-deferred-not-waived.md),
  [ADR 0015](../decisions/0015-per-device-ssh-host-keys.md),
  [ADR 0018](../decisions/0018-db-json-version-is-release-date-driven.md),
  [ADR 0025](../decisions/0025-first-boot-timezone-autodetect.md)
