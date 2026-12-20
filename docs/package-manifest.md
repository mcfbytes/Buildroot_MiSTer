# Package manifest — stock SONAME/binary → Buildroot mapping

> ⚠ **Stock moved to Release 20260907, checked 2026-09-10 — this document is still
> 20250402-based and was not regenerated.** The 251-SONAME input set below is
> `docs/stock-inventory/20250402/binaries-needed-union.txt`. It was **not** re-derived
> against Release 20260907's rootfs for this pass — but the underlying evidence needed to
> do so now exists: `docs/stock-inventory/20260907/binaries-needed-union.txt` (250 SONAMEs;
> `docs/stock-inventory/20260907/shared-libraries.md` shows the same 1,039/534/507
> shared-library counts as 20250402 — see `docs/version-delta.md`'s banner). Since the
> Buildroot userland was independently found unchanged between the two releases
> (`README.md`, `docs/stock-inventory/README.md`), this table's mappings are not expected
> to need new entries, but that has not been confirmed by an actual `comm` re-run against
> the new union list — treat every row below as a 20250402 measurement until that
> comparison is done.

Task: **P0.7**. Deliverable consumed directly by **P2.1** (full package set) and the
version-jump risk owners **P3.6** (Samba), **P3.7** (SSH/FTP), **P3.9** (Python).

> **Which Buildroot this describes (read first).** The mapping below was *established*
> against **2026.02.3** — that is the tree every "verified by reading the file" claim
> here was read from. **The image now ships Buildroot 2026.11** (bumped by hand to
> 2026.05.x in PR #54, by Renovate within that line, then by hand to 2026.08 on
> 2026-09-05 and to 2026.11 on 2026-12-04). Rows touched by those bumps have been updated in place and say so inline; the
> clearest case is PCRE1, removed upstream in 2026.05 and consequently dropped here
> (see the `libpcre.so.1` / `libpcreposix.so.0` rows). Untouched rows still carry their
> 2026.02.3 provenance, which is the honest thing for them to carry — a version string
> re-typed without re-reading the file would be worth less than a dated one.
>
> **What is *not* trusted to this document:** the ABI contract itself. `scripts/check-abi.sh`
> re-derives the SONAME/loader checklist from the **built image** on every CI run, so
> the 12-SONAME guarantee is machine-verified against whatever Buildroot is actually
> pinned, whatever this file says.

**Buildroot ref this mapping was read from:** branch `2026.02.x` @ commit
`679b9ead7620bbf193620d1ebf56f53c1764d37a` = tag **`2026.02.3`**, cloned
`--depth 1` into `work/buildroot` (gitignored, not committed — standing rule 1).
GitLab canonical remote: `https://gitlab.com/buildroot.org/buildroot.git`.

**Method.** Every mapping below was verified by reading the actual file in the pinned
tree: the package's `package/<name>/Config.in` for the exact `BR2_PACKAGE_*` symbol
(and any load-bearing sub-options), and its `package/<name>/<name>.mk` for the
`<NAME>_VERSION` (or `<NAME>_VERSION_MAJOR`) that Buildroot 2026.02 actually ships.
Nothing here is from memory. Where a SONAME's major-version stability across the
version jump could not be settled from the Buildroot tree alone (bluez, imlib2,
libtiff, libffi), it was additionally cross-checked against current (2026) Arch/Debian
package metadata — cited inline.

Input set: the **251** distinct SONAMEs in `docs/stock-inventory/20250402/binaries-needed-union.txt`
(P0.3). **All 251 are accounted for below — zero unmapped.**

---

## Headline finding: the 12-SONAME ABI contract survives intact

PLAN §3 states the stock `MiSTer` binary's 12 `DT_NEEDED` entries are the load-bearing
ABI contract and "every one of these SONAMEs must be present with the same major
version." Verified against the pinned Buildroot 2026.02.3 tree (plus current-distro
cross-checks for the two riskiest ones):

| # | SONAME | Same major in 2026.02? | Evidence |
|---|---|---|---|
| 1 | `libc.so.6` | **yes** | glibc 2.42; `libc.so.6` is symbol-versioned and has never bumped its SONAME (this is *why* glibc ABI compat works at all — old binaries linked against `libc.so.6` from 1997 still run against today's glibc) |
| 2 | `libstdc++.so.6` | **yes** | GCC 14.3.0 (default); frozen at `.so.6` since GCC 3.4 (2004) |
| 3 | `libm.so.6` | **yes** | glibc 2.42, same file as libc |
| 4 | `librt.so.1` | **yes** | glibc 2.42 |
| 5 | `libpthread.so.0` | **yes** | glibc 2.42 — note: glibc ≥2.34 merged pthread into `libc.so.6` itself, but still installs an empty `libpthread.so.0` compat stub, so the SONAME still resolves for anything that `DT_NEEDS` it |
| 6 | `libgcc_s.so.1` | **yes** | GCC 14.3.0 toolchain runtime |
| 7 | `libfreetype.so.6` | **yes** | `BR2_PACKAGE_FREETYPE` 2.14.3; frozen at `.so.6` since FreeType 2.0 |
| 8 | `libbz2.so.1.0` | **yes** | `BR2_PACKAGE_BZIP2` 1.0.8, unchanged since 2000 |
| 9 | `libpng16.so.16` | **yes** | `BR2_PACKAGE_LIBPNG` 1.6.58 — the "16" is libpng's parallel-install branch tag, part of the package's identity |
| 10 | `libz.so.1` | **yes** | `BR2_PACKAGE_ZLIB_NG` 2.3.3 in `ZLIB_COMPAT` mode (provider under the `BR2_PACKAGE_ZLIB` choice; `BR2_PACKAGE_LIBZLIB` is the Buildroot default, we select zlib-ng instead). **SONAME is unchanged** — compat mode installs `libz.so.1`, so nothing that `DT_NEEDS` it can tell the difference |
| 11 | `libImlib2.so.1` | **yes** | `BR2_PACKAGE_IMLIB2` 1.12.5. **Specifically checked per the task's flag** — current Arch `imlib2` 1.12.6-1 sonames page still lists only `libImlib2.so.1` |
| 12 | `libbluetooth.so.3` | **yes** | `BR2_PACKAGE_BLUEZ5_UTILS` 5.86. **Specifically checked per the task's flag** — current Arch `bluez-libs` package `Provides: libbluetooth.so=3`; Debian/Ubuntu still name the runtime package `libbluetooth3` at recent bluez versions |

**No project-threatening ABI break exists in this set.** This is the single most
important fact this task turned up: nothing forces a redesign of the ABI-parity
strategy in PLAN §3. The two libraries PLAN itself flagged as most likely to have
moved (bluez, imlib2) did not move.

Two *non-critical* SONAMEs elsewhere in the 251-set **did** bump major version
(`libtiff.so.5→6`, `libffi.so.7→8`) plus one big one (OpenSSL `.so.1.1`→`.so.3`,
not in the 12-set either). None of these matter for us because we rebuild every
consumer from source against the new libraries — a version bump only bites when a
*pre-built* binary expects the old SONAME, and the only pre-built binary we carry
forward unmodified is `MiSTer` itself, whose 12 dependencies are all confirmed above.
See the per-library notes in the tables below.

---

## 1. SONAME → Buildroot package (all 251, zero unmapped)

Columns: **SONAME** | **stock realfile** (version hint, from `shared-libraries.md`) |
**Buildroot package** (`BR2_PACKAGE_*` symbol, cited from `Config.in`) |
**BR 2026.02.3 version** (cited from the package's `.mk`) | **major bump?** | **notes**.

### Toolchain (glibc + gcc) — produced by the toolchain build, not `package/`

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `ld-linux-armhf.so.3` | `ld-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libc.so.6` | `libc-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libm.so.6` | `libm-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libpthread.so.0` | `libpthread-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc ≥2.34 merged pthread into libc; `.so.0` kept as an empty compat stub so this SONAME still resolves |
| `librt.so.1` | `librt-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libdl.so.2` | `libdl-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libresolv.so.2` | `libresolv-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libutil.so.1` | `libutil-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libcrypt.so.1` | `libcrypt-2.31.so` | glibc (internal toolchain) | 2.42 | no | glibc; SONAME symbol-versioned, never bumps (PLAN §3) |
| `libgcc_s.so.1` | `libgcc_s.so.1` | gcc (internal toolchain, `BR2_GCC_VERSION_14_X`) | 14.3.0 | no | libgcc; SONAME frozen at 1 since GCC 3.x |
| `libstdc++.so.6` | `libstdc++.so.6.0.28` | gcc (internal toolchain, `BR2_INSTALL_LIBSTDCPP`) | 14.3.0 | no | libstdc++; SONAME frozen at 6 since GCC 3.4 (2004) |
| `libatomic.so.1` | `libatomic.so.1.2.0` | gcc (internal toolchain) | 14.3.0 | no | part of libgcc's runtime libs |

### glibc iconv/gconv charset modules

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libCNS.so` | `libCNS.so` | glibc iconv/gconv modules (`BR2_ENABLE_LOCALE=y`) | 2.42 | n/a | built automatically with glibc when locale support is enabled; not a separate package |
| `libGB.so` | `libGB.so` | glibc iconv/gconv modules (`BR2_ENABLE_LOCALE=y`) | 2.42 | n/a | built automatically with glibc when locale support is enabled; not a separate package |
| `libISOIR165.so` | `libISOIR165.so` | glibc iconv/gconv modules (`BR2_ENABLE_LOCALE=y`) | 2.42 | n/a | built automatically with glibc when locale support is enabled; not a separate package |
| `libJIS.so` | `libJIS.so` | glibc iconv/gconv modules (`BR2_ENABLE_LOCALE=y`) | 2.42 | n/a | built automatically with glibc when locale support is enabled; not a separate package |
| `libJISX0213.so` | `libJISX0213.so` | glibc iconv/gconv modules (`BR2_ENABLE_LOCALE=y`) | 2.42 | n/a | built automatically with glibc when locale support is enabled; not a separate package |
| `libKSC.so` | `libKSC.so` | glibc iconv/gconv modules (`BR2_ENABLE_LOCALE=y`) | 2.42 | n/a | built automatically with glibc when locale support is enabled; not a separate package |

### Compression

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libz.so.1` | `libz.so.1.2.11` | `BR2_PACKAGE_ZLIB_NG` (via `BR2_PACKAGE_ZLIB` provider choice) | 2.3.3 compat | no | zlib SONAME has never bumped, and zlib-ng's `ZLIB_COMPAT` mode keeps it. `zlibVersion()` reports `1.3.1.zlib-ng` rather than a plain `1.x.y`, which is the one observable difference; decode output is bit-identical (verified on the rig) |
| `libbz2.so.1.0` | `libbz2.so.1.0.8` | `BR2_PACKAGE_BZIP2` | 1.0.8 | no | unchanged since bzip2 1.0 (2000) |
| `liblzma.so.5` | `liblzma.so.5.2.5` | `BR2_PACKAGE_XZ` | 5.8.3 | no |  |
| `liblzo2.so.2` | `liblzo2.so.2.0.0` | `BR2_PACKAGE_LZO` | 2.10 | no |  |

### Graphics / fonts / image codecs

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libfreetype.so.6` | `libfreetype.so.6.17.4` | `BR2_PACKAGE_FREETYPE` | 2.14.3 | no | SONAME frozen at 6 since FreeType 2.0 |
| `libpng16.so.16` | `libpng16.so.16.37.0` | `BR2_PACKAGE_LIBPNG` | 1.6.58 | no | the "16" is the libpng 1.6 parallel-install branch tag, baked into the SONAME by design |
| `libjpeg.so.8` | `libjpeg.so.8.2.2` | `BR2_PACKAGE_JPEG_TURBO` (default `jpeg` provider on ARM/NEON) | 3.1.2 | no | **verified**: Buildroot builds jpeg-turbo with `-DWITH_JPEG8=ON` (`package/jpeg-turbo/jpeg-turbo.mk`), i.e. libjpeg-8 ABI compat mode → `libjpeg.so.8`, matching stock exactly (Debian's default jpeg-turbo build instead targets `.so.62`; Buildroot deliberately does not) |
| `libtiff.so.5` | `libtiff.so.5.6.0` | `BR2_PACKAGE_TIFF` | 4.7.1 | **YES** | libtiff bumped its SONAME **5→6** (confirmed: Debian trixie/forky ship `libtiff6` for 4.7.x). Not one of the 12 MiSTer-binary-critical libs; used internally by imlib2's TIFF loader plugin, which we rebuild together, so this is not a parity break for us — flag only for anyone dlopen'ing libtiff directly |
| `libgif.so.7` | `libgif.so.7.2.0` | `BR2_PACKAGE_GIFLIB` | 6.1.2 | no | giflib SONAME has been 7 since the 5.x series and stays 7 through the 6.x series |
| `libImlib2.so.1` | `libImlib2.so.1.6.1` | `BR2_PACKAGE_IMLIB2` | 1.12.5 | no | **verified** (Arch `imlib2` sonames page, 1.12.6-1): still `libImlib2.so.1` — one of the 12 critical SONAMEs, confirmed safe |
| `libxkbcommon.so.0` | `libxkbcommon.so.0.0.0` | `BR2_PACKAGE_LIBXKBCOMMON` | 1.9.2 | no |  |
| `libSDL2-2.0.so.0` | `libSDL2-2.0.so.0.14.0` | `BR2_PACKAGE_SDL2` | 2.32.10 | no | SDL2 bakes "2.0" into the SONAME by convention regardless of point release |

### Audio

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libasound.so.2` | `libasound.so.2.0.0` | `BR2_PACKAGE_ALSA_LIB` | 1.2.15.3 | no |  |
| `libatopology.so.2` | `libatopology.so.2.0.0` | `BR2_PACKAGE_ALSA_LIB` | 1.2.15.3 | no | same package as libasound |
| `libao.so.4` | `libao.so.4.1.0` | `BR2_PACKAGE_LIBAO` | 1.2.2 | no |  |
| `libvorbis.so.0` | `libvorbis.so.0.4.9` | `BR2_PACKAGE_LIBVORBIS` | 1.3.7 | no |  |
| `libvorbisenc.so.2` | `libvorbisenc.so.2.0.12` | `BR2_PACKAGE_LIBVORBIS` | 1.3.7 | no |  |
| `libvorbisfile.so.3` | `libvorbisfile.so.3.3.8` | `BR2_PACKAGE_LIBVORBIS` | 1.3.7 | no |  |
| `libogg.so.0` | `libogg.so.0.8.4` | `BR2_PACKAGE_LIBOGG` | 1.3.6 | no |  |
| `libmpg123.so.0` | `libmpg123.so.0.44.12` | `BR2_PACKAGE_MPG123` | 1.33.4 | no |  |
| `libout123.so.0` | `libout123.so.0.2.2` | `BR2_PACKAGE_MPG123` | 1.33.4 | no |  |
| `libid3tag.so.0` | `libid3tag.so.0.3.0` | `BR2_PACKAGE_LIBID3TAG` | 0.16.3 | no |  |
| `libmodplug.so.1` | `libmodplug.so.1.0.0` | `BR2_PACKAGE_LIBMODPLUG` | git snapshot d1b97ed… | no | upstream unmaintained since ~2018; Buildroot tracks a post-release git snapshot, ABI frozen |
| `libfluidsynth.so.3` | `libfluidsynth.so.3.0.0` | `BR2_PACKAGE_FLUIDSYNTH` (+`BR2_PACKAGE_FLUIDSYNTH_ALSA_LIB` for the ALSA seq MIDI backend, P3.8) | 2.4.7 | no |  |

### Crypto / TLS

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libcrypto.so.1.1` | `libcrypto.so.1.1` | `BR2_PACKAGE_LIBOPENSSL` (via `BR2_PACKAGE_OPENSSL` provider choice) | 3.6.2 | **YES** | OpenSSL 1.1→3.x: SONAME `libcrypto.so.1.1`→`libcrypto.so.3`. See risk table — not one of the 12 MiSTer-critical libs; every consumer is rebuilt against 3.x, so this is not a parity break, only relevant to any pre-built third-party `.so` a community script might ship |
| `libssl.so.1.1` | `libssl.so.1.1` | `BR2_PACKAGE_LIBOPENSSL` | 3.6.2 | **YES** | `libssl.so.1.1`→`libssl.so.3`, same as above |
| `libgnutls.so.30` | `libgnutls.so.30.29.1` | `BR2_PACKAGE_GNUTLS` | 3.8.13 | no |  |
| `libhogweed.so.6` | `libhogweed.so.6.4` | `BR2_PACKAGE_NETTLE` | 3.10.2 | no |  |
| `libnettle.so.8` | `libnettle.so.8.4` | `BR2_PACKAGE_NETTLE` | 3.10.2 | no |  |
| `libgmp.so.10` | `libgmp.so.10.4.1` | `BR2_PACKAGE_GMP` | 6.3.0 | no |  |
| `libtasn1.so.6` | `libtasn1.so.6.6.1` | `BR2_PACKAGE_LIBTASN1` | 4.21.0 | no |  |
| `libgcrypt.so.20` | `libgcrypt.so.20.3.3` | `BR2_PACKAGE_LIBGCRYPT` | 1.12.0 | no |  |
| `libgpg-error.so.0` | `libgpg-error.so.0.31.1` | `BR2_PACKAGE_LIBGPG_ERROR` | 1.61 | no |  |
| `libssh2.so.1` | `libssh2.so.1.0.1` | `BR2_PACKAGE_LIBSSH2` | 1.11.1 | no |  |

### Networking / D-Bus / GLib

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libcurl.so.4` | `libcurl.so.4.7.0` | `BR2_PACKAGE_LIBCURL` (+`BR2_PACKAGE_LIBCURL_CURL` for the CLI, +`BR2_PACKAGE_LIBCURL_OPENSSL` for TLS-backend parity) | 8.20.0 | no | stock 7.78.0 → 8.20.0, no SONAME change (curl has never bumped `libcurl.so.4`) |
| `libdbus-1.so.3` | `libdbus-1.so.3.19.13` | `BR2_PACKAGE_DBUS` | 1.14.10 | no |  |
| `libdbus-c++-1.so.0` | `libdbus-c++-1.so.0.0.0` | `BR2_PACKAGE_DBUS_CPP` | 0.9.0 | no | package literally builds `libdbus-c++-$(VER).tar.gz` — same upstream project as stock |
| `libdbus-glib-1.so.2` | `libdbus-glib-1.so.2.3.4` | `BR2_PACKAGE_DBUS_GLIB` | 0.114 | no |  |
| `libevent-2.1.so.7` | `libevent-2.1.so.7.0.1` | `BR2_PACKAGE_LIBEVENT` | 2.1.12 | no |  |
| `libevent_core-2.1.so.7` | `libevent_core-2.1.so.7.0.1` | `BR2_PACKAGE_LIBEVENT` | 2.1.12 | no |  |
| `libnl-3.so.200` | `libnl-3.so.200.26.0` | `BR2_PACKAGE_LIBNL` | 3.11.0 | no |  |
| `libnl-genl-3.so.200` | `libnl-genl-3.so.200.26.0` | `BR2_PACKAGE_LIBNL` | 3.11.0 | no |  |
| `libnl-route-3.so.200` | `libnl-route-3.so.200.26.0` | `BR2_PACKAGE_LIBNL` | 3.11.0 | no |  |
| `libip4tc.so.2` | `libip4tc.so.2.0.0` | `BR2_PACKAGE_IPTABLES` | 1.8.11 | no |  |
| `libip6tc.so.2` | `libip6tc.so.2.0.0` | `BR2_PACKAGE_IPTABLES` | 1.8.11 | no |  |
| `libxtables.so.12` | `libxtables.so.12.3.0` | `BR2_PACKAGE_IPTABLES` | 1.8.11 | no |  |
| `libgio-2.0.so.0` | `libgio-2.0.so.0.6600.8` | `BR2_PACKAGE_LIBGLIB2` | 2.86.5 | no |  |
| `libglib-2.0.so.0` | `libglib-2.0.so.0.6600.8` | `BR2_PACKAGE_LIBGLIB2` | 2.86.5 | no |  |
| `libgobject-2.0.so.0` | `libgobject-2.0.so.0.6600.8` | `BR2_PACKAGE_LIBGLIB2` | 2.86.5 | no |  |
| `libgmodule-2.0.so.0` | `libgmodule-2.0.so.0.6600.8` | `BR2_PACKAGE_LIBGLIB2` | 2.86.5 | no |  |
| `libgirepository-1.0.so.1` | `libgirepository-1.0.so.1.0.0` | `BR2_PACKAGE_GOBJECT_INTROSPECTION` | 1.84.0 | no |  |

### util-linux / e2fsprogs / disk & fs tools

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libblkid.so.1` | `libblkid.so.1.1.0` | `BR2_PACKAGE_UTIL_LINUX_LIBBLKID` | 2.41.4 | no |  |
| `libfdisk.so.1` | `libfdisk.so.1.1.0` | `BR2_PACKAGE_UTIL_LINUX_LIBFDISK` | 2.41.4 | no |  |
| `libmount.so.1` | `libmount.so.1.1.0` | `BR2_PACKAGE_UTIL_LINUX_LIBMOUNT` | 2.41.4 | no |  |
| `libsmartcols.so.1` | `libsmartcols.so.1.1.0` | `BR2_PACKAGE_UTIL_LINUX_LIBSMARTCOLS` | 2.41.4 | no |  |
| `libuuid.so.1` | `libuuid.so.1.3.0` | `BR2_PACKAGE_UTIL_LINUX_LIBUUID` | 2.41.4 | no |  |
| `libext2fs.so.2` | `libext2fs.so.2.4` | `BR2_PACKAGE_E2FSPROGS` | 1.47.3 | no |  |
| `libe2p.so.2` | `libe2p.so.2.3` | `BR2_PACKAGE_E2FSPROGS` | 1.47.3 | no |  |
| `libcom_err.so.2` | `libcom_err.so.2.1` | `BR2_PACKAGE_E2FSPROGS` | 1.47.3 | no | distinct from Samba's bundled `libcom_err-samba4.so.0` |
| `libparted.so.2` | `libparted.so.2.0.2` | `BR2_PACKAGE_PARTED` | 3.6 | no |  |
| `libntfs-3g.so.88` | `libntfs-3g.so.88.0.0` | `BR2_PACKAGE_NTFS_3G` | 2022.10.3 | no |  |
| `libkmod.so.2` | `libkmod.so.2.3.6` | `BR2_PACKAGE_KMOD` | 33 | no |  |
| `libinotifytools.so.0` | `libinotifytools.so.0.4.1` | `BR2_PACKAGE_INOTIFY_TOOLS` | 3.20.2.2 | no |  |
| `libjq.so.1` | `libjq.so.1.0.4` | `BR2_PACKAGE_JQ` | 1.8.1 | no |  |
| `libexpat.so.1` | `libexpat.so.1.8.1` | `BR2_PACKAGE_EXPAT` | 2.8.1 | no |  |
| `libpopt.so.0` | `libpopt.so.0.0.1` | `BR2_PACKAGE_POPT` | 1.19 | no |  |
| `libreadline.so.8` | `libreadline.so.8.1` | `BR2_PACKAGE_READLINE` | 8.3 | no |  |
| `libhistory.so.8` | `libhistory.so.8.1` | `BR2_PACKAGE_READLINE` | 8.3 | no |  |
| `libncursesw.so.6` | `libncursesw.so.6.1` | `BR2_PACKAGE_NCURSES` **+ `BR2_PACKAGE_NCURSES_WCHAR`** | 6.6 | no | the **`w`** = wide-char build; needs `BR2_PACKAGE_NCURSES_WCHAR=y`. Bare `BR2_PACKAGE_NCURSES` ships the NARROW `libncurses.so.6`, NOT this SONAME. Was shipped narrow by omission and restored (see defconfig comment at `BR2_PACKAGE_NCURSES_WCHAR`). |
| `libformw.so.6` | `libformw.so.6.1` | `BR2_PACKAGE_NCURSES` **+ `BR2_PACKAGE_NCURSES_WCHAR`** | 6.6 | no | wide-char; same `BR2_PACKAGE_NCURSES_WCHAR` requirement as `libncursesw.so.6` |
| `libmenuw.so.6` | `libmenuw.so.6.1` | `BR2_PACKAGE_NCURSES` **+ `BR2_PACKAGE_NCURSES_WCHAR`** | 6.6 | no | wide-char; same `BR2_PACKAGE_NCURSES_WCHAR` requirement as `libncursesw.so.6` |
| `libpanelw.so.6` | `libpanelw.so.6.1` | `BR2_PACKAGE_NCURSES` **+ `BR2_PACKAGE_NCURSES_WCHAR`** | 6.6 | no | wide-char; same `BR2_PACKAGE_NCURSES_WCHAR` requirement as `libncursesw.so.6` |
| `libslang.so.2` | `libslang.so.2.3.2` | `BR2_PACKAGE_SLANG` | 2.3.3 | no |  |
| `libnewt.so.0.52` | `libnewt.so.0.52.21` | `BR2_PACKAGE_NEWT` | 0.52.23 | no |  |
| `libgpm.so.2` | `libgpm.so.2.1.0` | `BR2_PACKAGE_GPM` | 1.20.7 | no |  |

### USB / input

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libusb-0.1.so.4` | `libusb-0.1.so.4.4.4` | `BR2_PACKAGE_LIBUSB_COMPAT` | 0.1.8 (compat shim over libusb-1.0) | no |  |
| `libusb-1.0.so.0` | `libusb-1.0.so.0.3.0` | `BR2_PACKAGE_LIBUSB` | 1.0.30 | no |  |
| `libevdev.so.2` | `libevdev.so.2.3.0` | `BR2_PACKAGE_LIBEVDEV` | 1.13.5 | no |  |
| `libinput.so.10` | `libinput.so.10.13.0` | `BR2_PACKAGE_LIBINPUT` | 1.31.1 | no |  |
| `libmtdev.so.1` | `libmtdev.so.1.0.0` | `BR2_PACKAGE_MTDEV` | 1.1.7 | no |  |

### Bluetooth

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libbluetooth.so.3` | `libbluetooth.so.3.19.5` | `BR2_PACKAGE_BLUEZ5_UTILS` (+`_PLUGINS_SIXAXIS`, `_DEPRECATED` for hciconfig/hcitool/sdptool/rfcomm/l2ping/hcidump parity) | 5.86 | no | **verified**: Arch's current `bluez-libs` package still `Provides: libbluetooth.so=3` — one of the 12 critical SONAMEs, confirmed safe |

### PAM / capabilities

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libpam.so.0` | `libpam.so.0.85.1` | `BR2_PACKAGE_LINUX_PAM` | 1.7.2 | no |  |
| `libpam_misc.so.0` | `libpam_misc.so.0.82.1` | `BR2_PACKAGE_LINUX_PAM` | 1.7.2 | no |  |
| `libcap.so.2` | `libcap.so.2.48` | `BR2_PACKAGE_LIBCAP` | 2.78 | no |  |
| `libcap-ng.so.0` | `libcap-ng.so.0.0.0` | `BR2_PACKAGE_LIBCAP_NG` | 0.8.5 | no |  |

### lftp (bundled internal libs)

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `liblftp-jobs.so.0` | `liblftp-jobs.so.0.0.0` | `BR2_PACKAGE_LFTP` | 4.9.2 | no | bundled internal libs of the lftp package, same version as stock |
| `liblftp-network.so` | `liblftp-network.so` | `BR2_PACKAGE_LFTP` | 4.9.2 | no | bundled internal libs of the lftp package, same version as stock |
| `liblftp-pty.so` | `liblftp-pty.so` | `BR2_PACKAGE_LFTP` | 4.9.2 | no | bundled internal libs of the lftp package, same version as stock |
| `liblftp-tasks.so.0` | `liblftp-tasks.so.0.0.0` | `BR2_PACKAGE_LFTP` | 4.9.2 | no | bundled internal libs of the lftp package, same version as stock |

### Misc small libraries

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libfdt.so.1` | `libfdt-1.6.0.so` | `BR2_PACKAGE_DTC` | 1.7.2 | no |  |
| `libsudo_util.so.0` | `libsudo_util.so.0.0.0` | `BR2_PACKAGE_SUDO` | 1.9.17p2 | no |  |
| `libffi.so.7` | `libffi.so.7.1.0` | `BR2_PACKAGE_LIBFFI` | 3.4.8 | **YES** | libffi bumped **7→8** (confirmed: Debian bookworm/sid ship `libffi8` for 3.4.x). Used by Python ctypes, GLib closures, Samba's Python bindings; rebuilt together so not a parity break for us, flagged for completeness |
| `libi2c.so.0` | `libi2c.so.0.1.1` | `BR2_PACKAGE_I2C_TOOLS` | 4.4 | no |  |
| `libjim.so.0.79` | `libjim.so.0.79` | `BR2_PACKAGE_JIMTCL` | 0.83 | no | installs as `libjim.so.$(JIMTCL_VERSION)` — version *is* the SONAME by this package's convention; needed by `jimsh` and, notably, `usb_modeswitch_dispatcher` (3G/LTE modem mode-switching), not just an obscure shell |
| `liblockfile.so.1` | `liblockfile.so.1.0` | `BR2_PACKAGE_LIBLOCKFILE` | 1.17 | no |  |
| `libtorrent.so.21` | `libtorrent.so.21.0.0` | `BR2_PACKAGE_LIBTORRENT` | 0.15.3 | **YES (likely)** | rakshasa's libtorrent (rtorrent's library, distinct from libtorrent-rasterbar); SONAME has moved past 21 in this version range per Debian's experimental packaging (`libtorrent27`). **Recommend dropping `rtorrent`/`libtorrent` entirely (see Drop list) — nothing MiSTer-side uses it**, so the exact soname doesn't matter. **Still dropped, but the premise is no longer true (2026-09-21, issue #186):** this image now ships a BitTorrent client again, `transmission` (§5's row, `docs/bittorrent.md`). It does **not** restore this SONAME — transmission links its own static `libtransmission` and shares no code with rakshasa's libtorrent — so anything that `dlopen`ed `libtorrent.so.21` on stock is still broken here, which remains a hypothetical: nothing in the ecosystem does |
| `libxml2.so.2` | `libxml2.so.2.9.12` | `BR2_PACKAGE_LIBXML2` | 2.15.3 | no |  |
| `libmagic.so.1` | `libmagic.so.1.0.0` | `BR2_PACKAGE_FILE` | 5.46 | no |  |
| `libpcre.so.1` | *(not provided)* | — | — | no | **Intentional parity deviation (Buildroot 2026.05).** PCRE1 was removed upstream (EOL/unmaintained; now a `Config.in.legacy` stub). Nothing in this image needs `libpcre.so.1`: the stock `MiSTer` binary does not link it (no `-lpcre`, verified against `origin/master`), Python uses its built-in `sre` engine, and 2026.05's `slang` dropped its pcre module. The only stock consumers were `wget`/`zsh`. **Corrected 2026-09-01 (issue #130):** the "neither of which we build" half of this sentence used to be true and is no longer — `BR2_PACKAGE_WGET=y` now ships GNU wget again (§4d below). That does **not** weaken this row: this Buildroot's `wget.mk:16` passes `--disable-pcre` unconditionally, so modern GNU wget does not link PCRE1 under any configuration, and `wget.mk:67` builds it against `BR2_PACKAGE_PCRE2` instead. `zsh` is still not built. `libpcre2-8.so.0` (PCRE2) is provided as the modern replacement, pulled by `libglib2`/`libselinux` and listed explicitly in the defconfig. |
| `libpcreposix.so.0` | *(not provided)* | — | — | no | Dropped with PCRE1 (same row above) — it is PCRE1's POSIX wrapper. PCRE2 ships its own `libpcre2-posix.so.3`. |
| `libudev.so.1` | `libudev.so.1.6.3` | `BR2_PACKAGE_EUDEV` | 3.2.14 | no | eudev, not systemd-udev — matches PLAN §3 ("hotplug is eudev, not mdev") |

### Python (on-device interpreter — A6 ABI surface)

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libpython3.9.so.1.0` | `libpython3.9.so.1.0` | `BR2_PACKAGE_PYTHON3` | 3.14.5 | **YES (intentional, A6)** | stock 3.9 (EOL) → 3.14.5. This is the on-device Python ABI surface (A6) — see risk table, owner P3.9 |

### Already-broken / dangling in stock (P0.3 finding)

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libarchive.so.13` | — | `BR2_PACKAGE_LIBARCHIVE` exists (3.8.7) | 3.8.7 | n/a | package itself is fine, but the *consumer*, `archivemount`, has **no Buildroot package** — see Gaps. Already dangling in stock (P0.3); recommend dropping the tool rather than packaging it |
| `libfuse.so.2` | — | `BR2_PACKAGE_LIBFUSE` exists (2.9.9) | 2.9.9 | n/a | package itself is fine (would satisfy this SONAME); same disposition as above — the gap is `archivemount`, not libfuse |
| `libdb-5.3.so` | — | `BR2_PACKAGE_BERKELEYDB` exists (5.3.28) | 5.3.28 | n/a | package itself is fine and *would* satisfy this SONAME exactly (5.3), but the consumer `libjack.so.0.0.28` (JACK1) is dangling/unused in stock and nothing NEEDs it in turn — see Drop list |

### True gaps — no Buildroot package exists

| SONAME | stock realfile | Buildroot package | version | bump? | notes |
|---|---|---|---|---|---|
| `libhid.so.0` | `libhid.so.0.0.0` | **GAP — no Buildroot package** | — | n/a | legacy `libhid` (USB-HID-via-libusb-0.1) project; only consumer is `libhid-detach-device`, an obscure CLI tool. Recommend dropping the tool (see Gaps/Drop) |
| `libadplug.so` | — | **GAP — no Buildroot package** | — | n/a | AdPlug (AdLib music emulation library); only consumer is `adplay`. Recommend dropping (see Gaps/Drop) |
| `libbinio.so` | — | **GAP — no Buildroot package** | — | n/a | AdPlug's binary-I/O helper lib; same consumer/disposition as libadplug |

### Samba (bundled monolithic build — `BR2_PACKAGE_SAMBA4`, version 4.23.8)

Buildroot's `samba4` package (`package/samba4/samba4.mk`, `SAMBA4_VERSION = 4.23.8`,
cited) configures with
`--bundled-libraries='!asn1_compile,!compile_et'` — i.e. **everything except two
small host-side codegen tools is bundled and built as part of the samba4 tree**,
exactly reproducing the ~120-library sprawl stock ships (bundled talloc, tdb, tevent,
ldb, and a bundled Heimdal Kerberos implementation — Buildroot carries a separate
`heimdal` package too, but samba4 does not use it; it builds its own copy). This single
`BR2_PACKAGE_SAMBA4=y` line is therefore responsible for **125 of the 251 SONAMEs**
below — do not read this as 125 separate packages.

The 5 `cpython-39-x86-64-linux-gnu`-tagged entries are Samba's own Python bindings;
the Python ABI tag is baked into the filename by Samba's own waf build, so under our
target Python (3.14, see below) these files would be named e.g.
`libpyldb-util.cpython-314-arm-linux-gnueabihf.so.2` — **not** byte-identical to the
stock string, but that's expected and harmless: nothing outside Samba's own runtime
ever references the literal old filename. (Note also that stock's own tag says
`x86-64` on an ARM device — an artifact of MiSTer-devel's build pipeline, not
something to reproduce.) Whether these get built at all is controlled by
`BR2_PACKAGE_PYTHON3` being enabled (which we need anyway for A6/P3.9), *not* by
`BR2_PACKAGE_SAMBA4_AD_DC` — recommend leaving `SAMBA4_AD_DC` **off** regardless (see
Drop list): it only gates the Active-Directory-domain-controller-specific pieces,
which MiSTer's standalone file-server role never uses.

| SONAME | stock realfile | notes |
|---|---|---|
| `libCHARSET3-samba4.so` | `libCHARSET3-samba4.so` |  |
| `libLIBWBCLIENT-OLD-samba4.so` | `libLIBWBCLIENT-OLD-samba4.so` |  |
| `libMESSAGING-SEND-samba4.so` | `libMESSAGING-SEND-samba4.so` |  |
| `libMESSAGING-samba4.so` | `libMESSAGING-samba4.so` |  |
| `libaddns-samba4.so` | `libaddns-samba4.so` |  |
| `libads-samba4.so` | `libads-samba4.so` |  |
| `libasn1-samba4.so.8` | `libasn1-samba4.so.8.0.0` |  |
| `libasn1util-samba4.so` | `libasn1util-samba4.so` |  |
| `libauth-samba4.so` | `libauth-samba4.so` |  |
| `libauth-unix-token-samba4.so` | `libauth-unix-token-samba4.so` |  |
| `libauth4-samba4.so` | `libauth4-samba4.so` |  |
| `libauthkrb5-samba4.so` | `libauthkrb5-samba4.so` |  |
| `libcli-cldap-samba4.so` | `libcli-cldap-samba4.so` |  |
| `libcli-ldap-common-samba4.so` | `libcli-ldap-common-samba4.so` |  |
| `libcli-ldap-samba4.so` | `libcli-ldap-samba4.so` |  |
| `libcli-nbt-samba4.so` | `libcli-nbt-samba4.so` |  |
| `libcli-smb-common-samba4.so` | `libcli-smb-common-samba4.so` |  |
| `libcli-spoolss-samba4.so` | `libcli-spoolss-samba4.so` |  |
| `libcliauth-samba4.so` | `libcliauth-samba4.so` |  |
| `libclidns-samba4.so` | `libclidns-samba4.so` |  |
| `libcluster-samba4.so` | `libcluster-samba4.so` |  |
| `libcmdline-contexts-samba4.so` | `libcmdline-contexts-samba4.so` |  |
| `libcmdline-credentials-samba4.so` | `libcmdline-credentials-samba4.so` |  |
| `libcom_err-samba4.so.0` | `libcom_err-samba4.so.0.25` |  |
| `libcommon-auth-samba4.so` | `libcommon-auth-samba4.so` |  |
| `libctdb-event-client-samba4.so` | `libctdb-event-client-samba4.so` |  |
| `libdbwrap-samba4.so` | `libdbwrap-samba4.so` |  |
| `libdcerpc-binding.so.0` | `libdcerpc-binding.so.0.0.1` |  |
| `libdcerpc-samba-samba4.so` | `libdcerpc-samba-samba4.so` |  |
| `libdcerpc-samba4.so` | `libdcerpc-samba4.so` |  |
| `libdcerpc-server-core.so.0` | `libdcerpc-server-core.so.0.0.1` |  |
| `libdcerpc.so.0` | `libdcerpc.so.0.0.1` |  |
| `libevents-samba4.so` | `libevents-samba4.so` |  |
| `libflag-mapping-samba4.so` | `libflag-mapping-samba4.so` |  |
| `libgenrand-samba4.so` | `libgenrand-samba4.so` |  |
| `libgensec-samba4.so` | `libgensec-samba4.so` |  |
| `libgpo-samba4.so` | `libgpo-samba4.so` |  |
| `libgse-samba4.so` | `libgse-samba4.so` |  |
| `libgssapi-samba4.so.2` | `libgssapi-samba4.so.2.0.0` |  |
| `libhcrypto-samba4.so.5` | `libhcrypto-samba4.so.5.0.1` |  |
| `libhdb-samba4.so.11` | `libhdb-samba4.so.11.0.2` |  |
| `libheimbase-samba4.so.1` | `libheimbase-samba4.so.1.0.0` |  |
| `libhttp-samba4.so` | `libhttp-samba4.so` |  |
| `libhx509-samba4.so.5` | `libhx509-samba4.so.5.0.0` |  |
| `libidmap-samba4.so` | `libidmap-samba4.so` |  |
| `libinterfaces-samba4.so` | `libinterfaces-samba4.so` |  |
| `libiov-buf-samba4.so` | `libiov-buf-samba4.so` |  |
| `libkrb5-samba4.so.26` | `libkrb5-samba4.so.26.0.0` |  |
| `libkrb5samba-samba4.so` | `libkrb5samba-samba4.so` |  |
| `libldb-cmdline-samba4.so` | `libldb-cmdline-samba4.so` |  |
| `libldb-key-value-samba4.so` | `libldb-key-value-samba4.so` |  |
| `libldb-tdb-err-map-samba4.so` | `libldb-tdb-err-map-samba4.so` |  |
| `libldb-tdb-int-samba4.so` | `libldb-tdb-int-samba4.so` |  |
| `libldb.so.2` | `libldb.so.2.3.0` |  |
| `libldbsamba-samba4.so` | `libldbsamba-samba4.so` |  |
| `liblibcli-lsa3-samba4.so` | `liblibcli-lsa3-samba4.so` |  |
| `liblibcli-netlogon3-samba4.so` | `liblibcli-netlogon3-samba4.so` |  |
| `liblibsmb-samba4.so` | `liblibsmb-samba4.so` |  |
| `libmessages-dgm-samba4.so` | `libmessages-dgm-samba4.so` |  |
| `libmessages-util-samba4.so` | `libmessages-util-samba4.so` |  |
| `libmsghdr-samba4.so` | `libmsghdr-samba4.so` |  |
| `libmsrpc3-samba4.so` | `libmsrpc3-samba4.so` |  |
| `libndr-krb5pac.so.0` | `libndr-krb5pac.so.0.0.1` |  |
| `libndr-nbt.so.0` | `libndr-nbt.so.0.0.1` |  |
| `libndr-samba-samba4.so` | `libndr-samba-samba4.so` |  |
| `libndr-samba4.so` | `libndr-samba4.so` |  |
| `libndr-standard.so.0` | `libndr-standard.so.0.0.1` |  |
| `libndr.so.1` | `libndr.so.1.0.1` |  |
| `libnetapi.so.0` | `libnetapi.so.0` |  |
| `libnetif-samba4.so` | `libnetif-samba4.so` |  |
| `libnpa-tstream-samba4.so` | `libnpa-tstream-samba4.so` |  |
| `libnss-info-samba4.so` | `libnss-info-samba4.so` |  |
| `libpopt-samba3-cmdline-samba4.so` | `libpopt-samba3-cmdline-samba4.so` |  |
| `libpopt-samba3-samba4.so` | `libpopt-samba3-samba4.so` |  |
| `libposix-eadb-samba4.so` | `libposix-eadb-samba4.so` |  |
| `libprinting-migrate-samba4.so` | `libprinting-migrate-samba4.so` |  |
| `libpyldb-util.cpython-39-x86-64-linux-gnu.so.2` | `libpyldb-util.cpython-39-x86-64-linux-gnu.so.2.3.0` | Python-ABI-tagged internal binding, see paragraph above |
| `libpytalloc-util.cpython-39-x86-64-linux-gnu.so.2` | `libpytalloc-util.cpython-39-x86-64-linux-gnu.so.2.3.2` | Python-ABI-tagged internal binding, see paragraph above |
| `libregistry-samba4.so` | `libregistry-samba4.so` |  |
| `libreplace-samba4.so` | `libreplace-samba4.so` |  |
| `libroken-samba4.so.19` | `libroken-samba4.so.19.0.1` |  |
| `libsamba-cluster-support-samba4.so` | `libsamba-cluster-support-samba4.so` |  |
| `libsamba-credentials.so.1` | `libsamba-credentials.so.1.0.0` |  |
| `libsamba-debug-samba4.so` | `libsamba-debug-samba4.so` |  |
| `libsamba-errors.so.1` | `libsamba-errors.so.1` |  |
| `libsamba-hostconfig.so.0` | `libsamba-hostconfig.so.0.0.1` |  |
| `libsamba-modules-samba4.so` | `libsamba-modules-samba4.so` |  |
| `libsamba-net.cpython-39-x86-64-linux-gnu-samba4.so` | `libsamba-net.cpython-39-x86-64-linux-gnu-samba4.so` | Python-ABI-tagged internal binding, see paragraph above |
| `libsamba-passdb.so.0` | `libsamba-passdb.so.0.28.0` |  |
| `libsamba-policy.cpython-39-x86-64-linux-gnu.so.0` | `libsamba-policy.cpython-39-x86-64-linux-gnu.so.0.0.1` | Python-ABI-tagged internal binding, see paragraph above |
| `libsamba-python.cpython-39-x86-64-linux-gnu-samba4.so` | `libsamba-python.cpython-39-x86-64-linux-gnu-samba4.so` | Python-ABI-tagged internal binding, see paragraph above |
| `libsamba-security-samba4.so` | `libsamba-security-samba4.so` |  |
| `libsamba-sockets-samba4.so` | `libsamba-sockets-samba4.so` |  |
| `libsamba-util.so.0` | `libsamba-util.so.0.0.1` |  |
| `libsamba3-util-samba4.so` | `libsamba3-util-samba4.so` |  |
| `libsamdb-common-samba4.so` | `libsamdb-common-samba4.so` |  |
| `libsamdb.so.0` | `libsamdb.so.0.0.1` |  |
| `libsecrets3-samba4.so` | `libsecrets3-samba4.so` |  |
| `libserver-id-db-samba4.so` | `libserver-id-db-samba4.so` |  |
| `libserver-role-samba4.so` | `libserver-role-samba4.so` |  |
| `libsmb-transport-samba4.so` | `libsmb-transport-samba4.so` |  |
| `libsmbclient-raw-samba4.so` | `libsmbclient-raw-samba4.so` |  |
| `libsmbclient.so.0` | `libsmbclient.so.0.7.0` |  |
| `libsmbconf.so.0` | `libsmbconf.so.0` |  |
| `libsmbd-base-samba4.so` | `libsmbd-base-samba4.so` |  |
| `libsmbd-shim-samba4.so` | `libsmbd-shim-samba4.so` |  |
| `libsocket-blocking-samba4.so` | `libsocket-blocking-samba4.so` |  |
| `libsys-rw-samba4.so` | `libsys-rw-samba4.so` |  |
| `libtalloc-report-printf-samba4.so` | `libtalloc-report-printf-samba4.so` |  |
| `libtalloc-report-samba4.so` | `libtalloc-report-samba4.so` |  |
| `libtalloc.so.2` | `libtalloc.so.2.3.2` |  |
| `libtdb-wrap-samba4.so` | `libtdb-wrap-samba4.so` |  |
| `libtdb.so.1` | `libtdb.so.1.4.3` |  |
| `libtevent-util.so.0` | `libtevent-util.so.0.0.1` |  |
| `libtevent.so.0` | `libtevent.so.0.10.2` |  |
| `libtime-basic-samba4.so` | `libtime-basic-samba4.so` |  |
| `libtrusts-util-samba4.so` | `libtrusts-util-samba4.so` |  |
| `libutil-cmdline-samba4.so` | `libutil-cmdline-samba4.so` |  |
| `libutil-reg-samba4.so` | `libutil-reg-samba4.so` |  |
| `libutil-setid-samba4.so` | `libutil-setid-samba4.so` |  |
| `libutil-tdb-samba4.so` | `libutil-tdb-samba4.so` |  |
| `libwbclient.so.0` | `libwbclient.so.0.15` |  |
| `libwinbind-client-samba4.so` | `libwinbind-client-samba4.so` |  |
| `libwind-samba4.so.0` | `libwind-samba4.so.0.0.0` |  |
| `libxattr-tdb-samba4.so` | `libxattr-tdb-samba4.so` |  |

**Total rows across all tables above: 251 — matches the 251-SONAME input set exactly.**

---

## 2. User-facing binaries → packages

The daemons and tools stock ships that users/scripts depend on directly (not just
via SONAME), pulled from `docs/stock-inventory/20250402/etc-configs.md`'s init-script list and
`binaries-needed-full.txt`'s `/usr/bin`, `/usr/sbin` paths — not guessed.

Several versions in this table have since moved, across two Buildroot bumps. The
2026.05.1 bump (PR #54) moved **Samba 4.23.8 → 4.24.3**, **OpenSSH 10.2p1 → 10.3p1**,
**ProFTPD 1.3.8d → 1.3.9a**, and OpenSSL 3.6.2 → 3.6.3. The 2026.05.2 bump then moved
**Samba 4.24.3 → 4.24.5**, **OpenSSH 10.3p1 → 10.5p1** and **wpa_supplicant 2.11 →
2.12**. The two whose parity analyses that invalidates are flagged at the top of
[`samba-parity.md`](samba-parity.md) and [`ssh-ftp-parity.md`](ssh-ftp-parity.md) — and
the OpenSSH move broke SSH outright on the shipped image, which that document now
records.

The **2026.08 line bump** (2026-09-05) then moved the toolchain itself —
**gcc 14.4.0 → 15.3.0**, **glibc 2.43 → 2.44**, gdb 15.2 → 16.3 — plus
**bluez 5.79 → 5.86**, Samba 4.24.5 → 4.24.6 and OpenSSL 3.6.3 → 3.6.4. The bluez
move is the consequential one for this document: 5.86 already contains the
upstream `CablePairing` series this repo had been backporting, so
`board/mister/de10nano/patches/bluez5_utils/` was deleted (see
[`bluetooth-parity.md`](bluetooth-parity.md) §10). dhcpcd is **still 10.2.4** and
its `--with-hooks` host-probing bug is **still unfixed upstream** — Buildroot
2026.08's `package/dhcpcd/dhcpcd.mk` still passes no `--with-hooks`, so
`external.mk`'s override remains load-bearing. Versions verified against
`make show-info` on the 2026.08 build, 2026-09-05.

The **2026.11 line bump** (2026-12-04) kept the compiler and C library (gcc
15.3.0, glibc 2.44 with upstream's newer 2.44-branch fixes) and moved binutils
2.45.1 → 2.46.1, U-Boot 2026.07 → 2026.10, Samba 4.24.6 → 4.25.2, bluez 5.86 →
5.87, nfs-utils 2.9.1 → 3.1.1, glib 2.88.4 → 2.90.1, zstd 1.5.7 → 1.6.0,
dhcpcd 10.2.4 → 10.5.2 and rust 1.97.1 → 1.99.1. **OpenSSL went DOWN, 3.6.5 →
3.5.10**: upstream deliberately moved to the 3.5 LTS series. The SONAME is still
`libssl.so.3`/`libcrypto.so.3`, and no ELF in either board's target tree needs
an `OPENSSL_3.6.0` symbol version (scanned with `readelf -V`, both boards).
dhcpcd's `dhcpcd.mk` still passes no `--with-hooks`, so `external.mk`'s
override stays. Versions read off `make show-info` on both boards' 2026.11
configurations against the 2026.08.2 ones, 2026-12-04.

| Role | Stock | Buildroot package | BR 2026.02.3 version | Init script (P2.3 parity) |
|---|---|---|---|---|
| SMB/CIFS file server | Samba 4.14.6 (`smbd`, `nmbd`) | `BR2_PACKAGE_SAMBA4` | 4.23.8 | `S91smb` |
| SSH server | OpenSSH 8.6p1 (`sshd`) | `BR2_PACKAGE_OPENSSH` | 10.2p1 | `S50sshd` |
| FTP server | ProFTPD (stock ships it, exact version not in IKCONFIG) | `BR2_PACKAGE_PROFTPD` | 1.3.8d | `S50proftpd` |
| Bluetooth stack | bluez 5.61 (`bluetoothd`) | `BR2_PACKAGE_BLUEZ5_UTILS` | 5.86 | `S45bluetooth` → symlink to `/bin/bluetoothd` control script (P0.3 finding) |
| WiFi supplicant | wpa_supplicant 2.x | `BR2_PACKAGE_WPA_SUPPLICANT` (+`_NL80211`, +`_WEXT` — stock's `/etc/network/interfaces` passes `-D nl80211,wext`, both drivers must be built) | 2.11 | invoked from `ifupdown` `pre-up` in `/etc/network/interfaces`, not its own S-script |
| DHCP client | dhcpcd | `BR2_PACKAGE_DHCPCD` | 10.2.4 | `S41dhcpcd` |
| NTP daemon | `ntpd` (classic ntp.org, not chrony/openntpd) | `BR2_PACKAGE_NTP` | 4.2.8p18 | `S49ntp` |
| D-Bus | dbus | `BR2_PACKAGE_DBUS` | 1.14.10 | `S30dbus` |
| udev / hotplug | eudev (**not** systemd-udev, **not** mdev — PLAN §3) | `BR2_PACKAGE_EUDEV` | 3.2.14 | `S10udev` |
| Software synth for MIDI/MT-32 | FluidSynth | `BR2_PACKAGE_FLUIDSYNTH` (+`_ALSA_LIB` for the ALSA-seq MIDI backend) | 2.4.7 | none — driven directly by the `MiSTer` binary, not a daemon; see note below |
| CIFS client mount | `mount.cifs` | `BR2_PACKAGE_CIFS_UTILS` | 7.4 | none (on-demand, P3.10) |
| NFS client mount | NFS utils | `BR2_PACKAGE_NFS_UTILS` | 2.8.6 | none (on-demand, P3.10) |
| On-device interpreter | Python 3.9 | `BR2_PACKAGE_PYTHON3` | **3.14.5** | n/a — see A6 risk entry |
| File sync (Downloader/updater rsync-based steps) | rsync | `BR2_PACKAGE_RSYNC` | 3.4.3 | n/a |
| HTTP client (Downloader, scripts) | curl 7.78.0 | `BR2_PACKAGE_LIBCURL` +`_CURL` (installs the CLI, off by default) +`_OPENSSL` (TLS backend parity — stock's `curl` links `libcrypto`/`libssl`, not GnuTLS) | 8.20.0 | n/a |
| Init/shell userland | BusyBox 1.33.1 (274 applets) | `BR2_PACKAGE_BUSYBOX` | 1.37.0 | provides `rcS`/`rcK`, most of `/bin` |
| Privilege elevation | sudo | `BR2_PACKAGE_SUDO` | 1.9.17p2 | n/a |
| Bluetooth legacy tools (`hciconfig`, `hcitool`, `sdptool`, `rfcomm`, `l2ping`, `hcidump`) | present in stock | `BR2_PACKAGE_BLUEZ5_UTILS_DEPRECATED=y` | 5.86 | upstream bluez gates these behind this option now |
| PS3 controller pairing | `sixaxis.so` bluez plugin | `BR2_PACKAGE_BLUEZ5_UTILS_PLUGINS_SIXAXIS=y` | 5.86 | pulls in `_PLUGINS_HID` transitively (`select`, don't set separately) |

**MT-32 / soundfont note (P3.8):** `MidiLink.INI`, `mt32-rom-data/`, and `soundfonts/`
are **not** Linux userland — they are data files shipped under `files/linux/` on the
FAT partition (per `docs/verification/stock-release-20250402.md`'s archive-layout
listing) that the `MiSTer` binary itself reads directly via `libfluidsynth.so.3` and
its own built-in MT-32 emulation. There is no separate Buildroot package for MT-32
ROM handling — it's a data/asset parity concern (carry the files forward unmodified),
not a package-mapping concern. `MidiLink.INI` itself configures the Windows-side
MidiLink companion app, not anything running on-device.

---

## 3. Version-jump risk table

This is the point of the task. For each package with a meaningful jump: the
*specific* breaking changes, grounded in the actual stock config (`etc-configs.md`)
or the actual consumer source (`Downloader_MiSTer`), and an owning task.

### Samba 4.14.6 → 4.23.8 (owner: P3.6)

Nine major releases apart. Read against the **verbatim stock `smb.conf`**
(`docs/stock-inventory/20250402/etc-configs.md`):

- **SMB1 already off by default since Samba 4.11** (`client/server min protocol =
  SMB2_02`) — stock is already 4.14, so this is not a *new* regression from our jump.
  Stock's `smb.conf` never sets `server min protocol`, so both stock and our rebuild
  fall through to the same SMB2-minimum default. Any DOS/Win9x-era "nostalgia"
  client that needed SMB1 was **already broken on stock 4.14.6**; this is a
  pre-existing condition, not something we introduce.
- **`unix extensions` — not set in stock's smb.conf, default applies both sides. But
  Samba 4.23 changes what that default means**: Samba 4.23's release notes add a new
  *`smb3 unix extensions`* parameter and enable **SMB3 POSIX extensions by default**
  (distinct from the old SMB1-era `unix extensions`, which stock also never sets)
  — i.e. neither version has the admin setting anything, but 4.23's default behavior
  for POSIX-aware clients (recent Linux/macOS SMB3 clients) differs from 4.14's. Net
  effect is more-correct permission/symlink semantics for modern clients connecting
  over SMB3 — a likely-positive but **untested** behavior change. P3.6 should verify
  file permissions/symlinks through the `[sdcard]`/`[usb0-7]` shares from a modern
  Linux client specifically.
- **Guest/anonymous access** (`public = yes` / `writeable = yes` on `[sdcard]`,
  `[usb0]`–`[usb7]`, `[tmp]`): stock never sets `map to guest`, so both versions use
  Samba's long-standing default (`Never` — guest mapping only for explicit guest-user
  logins, not failed auth). This directive's meaning has not changed across the jump.
  `writeable` (the stock spelling, vs. the more common `writable`) is a long-standing
  Samba synonym in both versions — confirmed still accepted, no rename risk.
- **`valid users`/`invalid users`/`read list`/`write list` now hard-fail the tree
  connect on unresolvable names as of 4.21** (previously silently skipped) — stock's
  shipped `smb.conf` sets **none** of these on any active share, so this doesn't fire
  for the shipped config, but **any user-customized smb.conf that added one of these
  directives could newly fail to start** — worth a callout in the FAQ (P4.8), not a
  code fix.
- **`server role = standalone server`, `workgroup`, `server string`, `log file`,
  `max log size`, `dns proxy`** — all still valid, unchanged parameters in 4.23.
- **`nmbd` (NetBIOS/WINS)** is still built and shipped in Samba 4.23 (not yet removed
  upstream as of this release), so NetBIOS name resolution/browsing parity is
  preservable if desired — but it's increasingly legacy upstream and a reasonable
  candidate to drop if modern clients (mDNS/Explorer's SMB-over-QUIC-adjacent
  discovery, or just typing the IP/`.local` name) suffice; P3.6's call.
- **Recommendation for P3.6**: ship the stock `smb.conf` close to verbatim (same
  shares, same `public`/`writeable` flags), explicitly test file creation/permission
  behavior on the SMB3-POSIX-by-default change, and treat AD DC / ADS (`samba-tool`,
  domain join) as explicitly out of scope (see Drop list — `SAMBA4_AD_DC` should stay
  off).

### OpenSSH 8.6p1 → 10.2p1 (owner: P3.7)

- **`ssh-rsa` (RSA/SHA-1) signatures disabled by default since OpenSSH 8.8** (2021).
  RSA *keys* still work automatically via RFC 8332 SHA-256/512 signatures on any
  reasonably modern client; only clients/libraries that hard-code the legacy SHA-1
  RSA signature scheme (old libssh2/paramiko builds, ancient PuTTY) will fail unless
  `PubkeyAcceptedAlgorithms` is widened. Low risk for interactive users, worth a FAQ
  line for anyone scripting against MiSTer's sshd with an old SSH library.
- **`scp` defaults to the SFTP protocol instead of legacy scp/rcp since OpenSSH 9.0**
  (2022). Stock's `sshd_config` already enables `Subsystem sftp
  /usr/libexec/sftp-server` (verbatim, `etc-configs.md`), so the server side is
  already compatible either way — this only matters if a MiSTer-side script *invokes*
  `scp` as a client against some *other*, very old SFTP-less server, which is not a
  pattern used anywhere in the stock image.
- **`PermitRootLogin`: upstream compiled-in default changed `yes`→`prohibit-password`
  back in OpenSSH 7.0 (2015)** — already true for stock's 8.6p1, so irrelevant to this
  jump specifically. What matters (and does **not** change with the version bump,
  because it's an explicit config line, not a default): stock's shipped
  `sshd_config` **explicitly sets `PermitRootLogin yes`** (verbatim,
  `etc-configs.md`), and P0.3 additionally found `/etc/passwd`/`/etc/shadow` ship a
  **fixed, publicly-known default root password** with root as the only
  login-capable account. **P3.7 must carry `PermitRootLogin yes` forward for parity
  (per the task's own instruction: keep parity, don't silently harden) — meaning the
  version jump does nothing to fix this exposure, it simply comes along for the
  ride.** This combination (root login enabled + fixed default password) must be
  documented prominently in the user-facing FAQ (P4.8), exactly as P0.3 flagged.
- **Host keys**: stock ships baked-in DSA/ECDSA/Ed25519/RSA host keys shared byte-for-byte
  across every never-regenerated stock installation (P0.3 finding, `etc-configs.md`).
  OpenSSH 10.x still generates/accepts DSA host keys for backward compat but has
  refused to *offer* `ssh-dss` client/server auth by default since ~7.0 — again
  pre-existing on stock 8.6p1, not new. P3.7 needs to decide (and document, per P2.4)
  whether we regenerate fresh host keys at first boot or ship a fixed set — either
  way, document the choice in the FAQ per the fingerprint-reuse caveat P0.3 raised.

### Python 3.9 → 3.14.5 (owner: P3.9, constraint A6)

Buildroot 2026.02.3's `python3` package (`package/python3/python3.mk`,
`PYTHON3_VERSION_MAJOR = 3.14`, `PYTHON3_VERSION = 3.14.5`) ships **3.14.5** — newer
even than PLAN's estimate of "3.13+". There is no legacy-version toggle in Buildroot's
`python3` package (single `BR2_PACKAGE_PYTHON3` symbol, no version choice); a 3.9 target
would have to be a custom out-of-tree package, which is not recommended (EOL, no
security fixes upstream).

**`Downloader_MiSTer` itself declares Python 3.9 as its own target**, verified from
its checked-out source (`work/Downloader_MiSTer`, cloned by P0.3):
- `.github/actions/setup-python/action.yml`: `description: 'Setup Python 3.9'`,
  `python-version: '3.9'` — its entire CI matrix runs against 3.9, not a range.
- `src/Dockerfile.nuitka`: installs `python3.9-dev` and runs `python3.9 -m pip install
  'nuitka~=2.8.4' …` to build the compiled/packaged binary distribution.

This is exactly the risk A6 describes, now with hard evidence: the tool that *is* the
system's own updater has never been run, tested, or CI-validated against anything
newer than 3.9. Concretely, 3.9→3.14 removes/changes, among others:
- `distutils` — **removed** in 3.12 (deprecated since 3.10). Any community script
  still doing `from distutils import ...` (common in older setup.py-style tooling)
  breaks outright.
- `imp` — **removed** in 3.12 (use `importlib`).
- `asynchat`, `asyncore`, `smtpd` — **removed** in 3.12 (deprecated since 3.6/3.10).
- `cgi`, `cgitb` — **removed** in 3.13.
- `typing.io`/`typing.re` submodules — removed 3.13.
- broader syntax/semantics deprecations across five major releases (3.10 pattern
  matching is additive so not a risk; f-string parsing changes in 3.12; stricter
  `asyncio` loop-policy changes; etc).

**Action for P3.9 (already scoped correctly in TASKS.md)**: run `Downloader_MiSTer`'s
own test suite under `qemu-arm` + the *target* Python, and smoke-test popular
community scripts (`update_all`, etc.). Per the task's own framing, the correct fix
for real incompatibilities is **reporting them upstream to `Downloader_MiSTer` /
community script authors**, not silently pinning an EOL interpreter — Buildroot
2026.02 gives us no easy way to pin 3.9 even if we wanted to.

### bluez 5.61 → 5.86 (owner: P3.5) — confirmed safe

`libbluetooth.so.3` unchanged (see headline finding). Behavior-level: bluez5's
`main.conf` schema (verbatim stock config uses `FastConnectable`, `Privacy`,
`JustWorksRepairing`, `AutoEnable` — all still valid keys in current bluez) has been
stable across this range; no known breaking `main.conf` schema change. The bigger
P3.5 item is behavioral/packaging, not ABI: current bluez5_utils gates the classic
CLI tools (`hciconfig`, `hcitool`, `sdptool`, `rfcomm`, `l2ping`, `hcidump`) — all
present in stock — behind `BR2_PACKAGE_BLUEZ5_UTILS_DEPRECATED`, and the PS3
`sixaxis.so` plugin behind its own explicit option (both in the paste list, §6).

### curl 7.78.0 → 8.20.0 (owner: P3.9/general) — confirmed safe

`libcurl.so.4` has never bumped its SONAME in curl's history; this is a large version
jump with essentially zero ABI risk. Behaviorally, curl 8.x removed a handful of very
old protocol/TLS-backend combinations and defaults to HTTP/2 more aggressively, none
of which affect the plain HTTPS `GET`/download usage `Downloader_MiSTer` and
community update scripts rely on.

### BusyBox 1.33.1 → 1.37.0 (owner: whoever owns rootfs-overlay, P2.3)

Four years of BusyBox releases. No applet in the 274-applet stock list
(`docs/stock-inventory/20250402/busybox-applets.md`) has been removed in that span; this is a
routine bump. The one item worth a deliberate look in P2.3: BusyBox `init`'s
`inittab`/`rcS`/`rcK` semantics stock relies on (`::sysinit`, backgrounding with `&`,
the `[ ! -f "$i" ]` symlink-following guard that makes `S45bluetooth`'s symlink trick
work) are unchanged in current BusyBox — confirm during P2.3, not a version-jump risk
per se.

### Secondary SONAME bumps worth flagging (none in the 12-critical set, no action required)

| Library | Stock | BR 2026.02.3 | Bump | Why it doesn't matter here |
|---|---|---|---|---|
| OpenSSL | 1.1.1 (`libcrypto/libssl.so.1.1`) | 3.6.2 (`BR2_PACKAGE_LIBOPENSSL`) | `.so.1.1`→`.so.3` | Every consumer (curl, samba4, wpa_supplicant, gnutls's fallback, lftp, rtorrent-if-kept) is rebuilt from source against 3.x in the same build. OpenSSL 1.1 is EOL upstream (Sept 2023) regardless. Only matters if a community script ships a pre-built ARM `.so` linked against 1.1 — none are known to. |
| libtiff | 4.x → `.so.5` | 4.7.1 → `.so.6` (confirmed via Debian `libtiff6`) | 5→6 | Only consumed internally by imlib2's TIFF loader plugin, rebuilt together. |
| libffi | 3.x → `.so.7` | 3.4.8 → `.so.8` (confirmed via Debian `libffi8`) | 7→8 | Consumed by Python ctypes, GLib, Samba's Python glue — all rebuilt together. |

---

## 4. Gaps — stock things with no Buildroot package

Every gap below has a disposition (task's done-when criterion).

| Item | Consumer | Buildroot package? | Disposition | Owner |
|---|---|---|---|---|
| `libhid` (`libhid.so.0`) | `libhid-detach-device` | **none** | Drop the tool. Legacy USB-HID-via-libusb-0.1 project, superseded everywhere by `libusb`/`hidapi`; nothing MiSTer-specific uses it | rootfs package list (P2.1) |
| AdPlug (`libadplug.so`, `libbinio.so`) | `adplay` | **none** | Drop the tool. AdLib/OPL music player CLI; not part of any MiSTer audio path (FluidSynth + ALSA handle that) | rootfs package list (P2.1) |
| `archivemount` | (itself, needs `libarchive.so.13`+`libfuse.so.2`) | **none** (both of its *dependencies*, `libarchive` and `libfuse`, DO exist in Buildroot — `BR2_PACKAGE_LIBARCHIVE` 3.8.7, `BR2_PACKAGE_LIBFUSE` 2.9.9 — but `archivemount` the tool itself is not packaged by Buildroot) | Drop. Already **dangling/non-functional in stock** per P0.3 — reproducing a broken binary faithfully is not a goal. If ever wanted, it's a straightforward `package/` addition (FUSE + libarchive glue, small C source) — file as a future community request, not a P0.7 blocker | Gaps list only, no Phase-3 task currently owns it |
| Realtek out-of-tree WiFi — **stale row, kept for history; see the note below** (11ac: `8812au`, `8821au`) | kernel modules, class E | none (by design — morrownr forks) | **Not this task's gap** — owned by P3.1/v9 as Buildroot `kernel-module` packages sourced from morrownr. v9 moved `8188eu`/`rtl8188fu` (→ in-kernel `rtl8xxxu`), `8821cu` (→ `rtw88_8821cu`) and `88x2bu` (→ `rtw88_8822bu`) to mainline; PR #35 later moved `8814au` (→ in-kernel `rtw88_8814au`) the same way, ~~leaving only `8812au` and `8821au` out-of-tree (no mainline USB driver)~~. **Superseded twice**: v10 moved `8812au`/`8821au` to mainline too (`rtw88_88xxa` core, 6.13), taking the out-of-tree count to zero; v10.2 then added **one** new out-of-tree package for a chip that was never in this row at all — `rtl8852cu-morrownr` (RTL8852CU/RTL8832CU Wi-Fi 6E), because mainline's `rtw89` HAL for that chip has no USB bus file, only a PCI one this board can't reach. ~~Current state: **one** out-of-tree WiFi kernel-module package, not the two named in this row's title.~~ **Superseded a third time (2026-09-10):** `package/aic8800` was added for the AICSemi AIC8800 family (Wi-Fi 6 + BT, driver **and** ~6.6 MiB of firmware, from `radxa-pkg/aic8800`; since 2026-10-04 from `shenmintao/aic8800d80`, the tree stock vendored, `docs/wifi-parity.md` §10.2) — mainline has no aic8800 driver over any bus — and the **seven deselected packages named in this row were deleted outright** (`rtl8188eu-aircrack-ng`, `rtl8188fu`, `rtl8812au`, `rtl8814au-morrownr`, `rtl8821au-morrownr`, `rtl8821cu-morrownr`, `rtl88x2bu`), because a package the image never builds still costs a Renovate PR stream, a hash-sync entry and a CI path filter. Current state: **two** out-of-tree WiFi kernel-module packages (`rtl8852cu-morrownr`, `aic8800`) and **zero** sourced-but-deselected ones. See [ADR 0016](decisions/0016-mainline-first-wifi-drivers.md) (its v10.2 update has the gap analysis, its 2026-09-10 update the two changes above) and `docs/wifi-parity.md` §8, §10.1, §11, §12 | P3.1/v9 → 2026-09-10 |
| `xone` (Xbox Wireless) | kernel modules, class D | none (out-of-tree upstream project) | **Closed by P3.2** — `package/xone` (driver, `dlundqvist/xone` fork) + `package/xow-firmware` + `package/cabextract` (dongle firmware, Microsoft-sourced at build time, `docs/decisions/0003-xone-firmware.md`) | P3.2 |
| MT-32 ROM / soundfont data | `MiSTer` binary's built-in synth, via `libfluidsynth.so.3` | n/a — not software, it's asset data (`mt32-rom-data/`, `soundfonts/`) shipped under `files/linux/` | Carry forward unmodified as static assets, not a rootfs package concern | P3.8 |

### 4b. Follow-ups surfaced by T3 (addon.tar §3c) — stock base-rootfs binaries this manifest never dispositioned

Found while verifying the §3c helper scripts' callees against the built image
(2026-07-27). None is an `addon.tar` item, so T3 deliberately did **not**
enable them — they are package-set decisions for this manifest's owner. All
four have upstream Buildroot packages (re-checked on the pinned
`work/buildroot` tree), so each would be a plain enable if wanted:

| Stock binary | Verified consumer | Buildroot package | Cost of current absence |
|---|---|---|---|
| `usr/sbin/pppd` | `uartmode` mode 1 (PPP-over-UART for retro PCs; only entered when the user creates `/media/fat/linux/ppp_options`) | `pppd` | `uartmode 1` respawn-loops with "not found" errors *iff* the user has created `ppp_options`; otherwise the mode cleanly prints "skip pppd" |
| `usr/bin/modplug123` | stock mc's mod/s3m/xm/it handler (`work/imgroot/etc/mc/mc.ext`) | `modplugtools` (`libmodplug` is already `=y`) | tracker-module playback in mc reports "not found" (upstream 4.8.33 default falls to `mikmod`, also absent) |
| `usr/bin/ogg123` | stock mc's ogg handler; mc 4.8.33's own `sound.sh` ogg branch | `vorbis-tools` (`libvorbis`/`libogg` already `=y`) | ogg playback in mc reports "not found" |
| `usr/bin/mikmod` | a **symlink → `modplug123`** in stock's `addon.tar` (not a real binary); mc 4.8.33's own `sound.sh` mod branch execs `mikmod` | covered by `modplugtools` + one symlink, if ever wanted | dangling target — the symlink is deliberately not vendored (see `docs/stock-reconciliation.md` §3c symlink note) |

---

### 4c. T5 — utility binaries stock ships that this image left out, plus four it does not (2026-07-27)

A filename diff of stock's `/bin`,`/sbin`,`/usr/bin`,`/usr/sbin` (`work/imgroot`)
against `output/images/rootfs.tar` found 315 differences. Most are noise — a
full Perl install (§5, `perl5/` row), python3.9-versioned scripts, and GNU
long-form duplicates of BusyBox applets already covered elsewhere in this
document. The items below are the real gaps this task closed, plus what it
found and fixed along the way. Every package was confirmed present in the
pinned `work/buildroot/package/` tree and its `Config.in`/`.mk` read directly
(not assumed) before being added — **seven** genuine collisions with a BusyBox
applet that was already **on** turned up this way (`lsof`, `lsusb`, `mkdosfs`,
`chvt`, `deallocvt`, `openvt`, `setkeycodes`, across four packages), not
discovered later at boot; see `board/mister/de10nano/busybox.fragment`'s own
T5 comments for the full citations. (An earlier revision of this paragraph
said "three" — written before `kbd` joined the pass and never updated; the
"all seven disabled" sentence at the end of this section is the correct
count.)

⚠️ **Not everything in these tables is a stock gap.** Each row's stock status
was re-checked against `work/imgroot` directly (2026-07-27), and three shapes
turned up. Read the whole row, not just the heading:

- **Gap closed** (the majority) — stock ships it, we now do too, at the same
  path. Verified present in stock: `usr/bin/{htop,tmux,picocom,socat,zip,lzop,
  spi-config,spi-pipe,bt-adapter,bt-agent,bt-device,dtc,jstest,fftest,
  jscal,lsusb,rz,sz,loadkeys,setfont,ntfsfix}`, `usr/sbin/{ethtool,wpa_cli,
  wpa_passphrase,mkfs.fat,mkfs.exfat,mkfs.ntfs}`.
- **Beyond stock** — `strace`, `evtest`, `tcpdump`, `iperf3`. `find
  work/imgroot -name X` returns **nothing** for any of the four; none appears
  in the 315-difference stock-only name set either. They are net-new
  debugging/diagnostic tooling, deliberately carried anyway — not gaps.
- **Upgrade over stock** — `lsof` and `7zip`.
  - `lsof`: stock's `usr/bin/lsof` is a symlink → `../../bin/busybox`, i.e.
    stock's provider *is* the BusyBox applet. Enabling `BR2_PACKAGE_LSOF` and
    turning `CONFIG_LSOF` off is a deliberate divergence in favour of the real
    lsof, not parity restoration. (The other BusyBox collisions in this pass do
    restore parity — stock's `usr/bin/{chvt,deallocvt,openvt,setkeycodes}` are
    real kbd ELFs, its `usr/bin/lsusb` is the 150980-byte usbutils ELF, and its
    `usr/sbin/mkdosfs` is a symlink → `mkfs.fat`.)
  - `7zip` (**not** "gap closed at the same path" — corrected 2026-07-27):
    stock's only 7-Zip-family binary is `usr/bin/7zr`, and re-identifying it
    rather than just confirming the path shows it is **p7zip 16.02**
    (`7-Zip (a) [32] 16.02 … 2016-05-21`, 973,392 bytes). We ship upstream
    7-Zip **26.02** as `usr/bin/7zz`, aliased from both `7za` and `7zr` — so
    stock's path *is* answered, by a ten-years-newer superset. Stock ships no
    `7za` and no `7z` at all, which is why `mc`'s `ext.d/archive.sh`
    `7za l` branch is dead on stock and works here.  See
    [ADR 0023](decisions/0023-ship-7zip-instead-of-fetching-p7zip-16.md).

**Group 1 — BusyBox applets, present in BusyBox 1.38.0 but off in this
image's config. Eight of the nine are ones stock ships as GNU coreutils
(`work/imgroot/usr/bin/{stat,timeout,tac,shuf,comm,split,expand,groups}` are
all symlinks → `coreutils`), so turning the applet on reproduces the command
at the same path. `nc` is the exception — see its own row:**

> **Superseded 2026-10-31 by §4f.** These eight applets were a *reproduction*
> of stock's GNU coreutils, not the stock binary. `BR2_PACKAGE_COREUTILS=y`
> now ships the real thing and all eight BusyBox applets are disabled; read the
> rows below as the history of the T5 fix, not as the current provider. `nc`
> is **not** superseded — it remains the one deliberate BusyBox substitution.

| Applet | Binary(ies) it provides | Why a MiSTer user/script needs it |
|---|---|---|
| `stat` (+ `FEATURE_STAT_FORMAT`, `FEATURE_STAT_FILESYSTEM`) | `stat` | `-c FORMAT` and `-f` are both gated behind their own feature symbol, EXPLICITLY pinned off in the base `busybox.config` (not merely defaulted) — without them, `stat -c '%s' file`, the single most common scripted use of `stat`, fails outright |
| `timeout` | `timeout` | ordinary shell scripts use `timeout N cmd`; a MiSTer script that runs fine on stock previously failed outright on this image |
| `tac` | `tac` | reverse-line-order cat; scripting convenience, stock parity |
| `shuf` | `shuf` | random-order line shuffling; scripting convenience, stock parity |
| `comm` | `comm` | compare two sorted files; scripting convenience, stock parity |
| `split` (+ `FEATURE_SPLIT_FANCY`) | `split` | without the feature symbol (also pinned off explicitly), `-b`'s `k`/`m`/`g` size suffixes do not work |
| `expand` | `expand` | tabs-to-spaces; scripting convenience, stock parity |
| `groups` | `groups` | print a user's group membership; stock parity |
| `nc` (+ `NETCAT` alias, + `NC_SERVER`, `NC_EXTRA`, `NC_110_COMPAT`) | `nc`, `netcat` | **NOT a coreutils row and not a byte-for-byte reproduction — a deliberate substitution.** Stock's provider is a separate GNU tool: `work/imgroot/usr/bin/netcat` is a 34376-byte ARM ELF whose strings read "GNU netcat %s, a rewrite of the famous networking tool." / "netcat (The GNU Netcat) %s" — GNU Netcat, i.e. exactly what Buildroot's own `package/netcat` builds (`netcat.mk:7`, `NETCAT_VERSION = 0.7.1`) — with `usr/bin/nc` a symlink → `netcat` beside it. BusyBox's `nc` is a different implementation with a different option set; the trade is ~11 kB of applet against a whole extra package, and it is accepted for ad-hoc on-device poking. Stock's *second* name is kept too: `CONFIG_NETCAT=y` (BusyBox's own alias applet, `networking/nc.c:17-21`, `default n` upstream, same `usr/bin/netcat` path) alongside `CONFIG_NC=y`, or `netcat` would be command-not-found. ALL THREE feature symbols were also pinned off explicitly — without them `nc` cannot listen (`-l`), cannot do `-e`/`-i`/`-w`, and cannot do UDP/verbose/`-z` (`-u`/`-v`/`-z`) at all, which is not much of a netcat for on-device network debugging |

**Group 2 — WiFi CLI, sub-options of the wpa_supplicant package already
built:**

| Symbol | Binary | Why |
|---|---|---|
| `BR2_PACKAGE_WPA_SUPPLICANT_CLI` | `usr/sbin/wpa_cli` | interactive/scriptable control of a running `wpa_supplicant` (status, scan, reassociate, saved-network selection) — highest value-per-byte item in this pass, and squarely WiFi work (P3.4) |
| `BR2_PACKAGE_WPA_SUPPLICANT_PASSPHRASE` | `usr/sbin/wpa_passphrase` | turns an ASCII passphrase into the PSK hex blob `wpa_supplicant.conf` wants, so a script never has to embed the plaintext passphrase |

**Group 3 — packages, one row each (binaries, dependency notes, and any
surprise found while adding it):**

| Package | Binaries | Notes |
|---|---|---|
| `htop` | `htop` | zero marginal dependency cost — selects `NCURSES`, already on |
| `btop` | `btop` | resource monitor (C++); needs libstdc++, threads, WCHAR, locale, GCC >= 14, all already on; `BTOP_GPU` left off |
| `linuxconsoletools` (+`JOYSTICK`, +`FORCEFEEDBACK`) | `jstest`, `jscal`, `jscal-store`, `jscal-restore`, `evdev-joystick`, `fftest`, `ffcfstress`, `ffmvforce`, `ffset` (+ `inputattach`, upstream's own unconditional default, not asked for but harmless) | on a games console, arguably the single most valuable item in this whole pass. `FORCEFEEDBACK` selects `SDL2`, already on |
| `ethtool` | `ethtool` | no dependencies |
| `usbutils` | `usr/bin/lsusb`, `usr/bin/usb-devices` | this image did not already get `lsusb` from anywhere else (checked); **collides with BusyBox's own `lsusb` applet**, which was already on — disabled in `busybox.fragment` |
| `evtest` | `evtest` | **BEYOND STOCK, not a gap closed** — `find work/imgroot -name evtest` returns nothing; stock has no evtest at all. Added anyway: raw evdev event dumping is the first thing you reach for when a controller misbehaves on a games console. No dependencies |
| `socat` | `socat` | needs `BR2_USE_MMU`, already true |
| `picocom` | `picocom` | no dependencies; does not collide with BusyBox's differently-named `microcom` |
| `lrzsz` | `rz`, `sz` (+ `lrz`/`lsz`/`rb`/`sb`/`rx`/`sx` compat symlinks, bonus beyond stock) | stock ships `rz`/`sz` (`docs/stock-reconciliation.md` §3c); needs dynamic libs, already true |
| `dosfstools` (+`FATLABEL`, +`FSCK_FAT`, +`MKFS_FAT`) | `fatlabel`, `dosfslabel`, `fsck.fat`, `fsck.vfat`, `fsck.msdos`, `dosfsck`, `mkfs.fat`, `mkfs.vfat`, `mkfs.msdos`, `mkdosfs` | each of the three sub-options **defaults to "n" with nothing in the parent's own prompt text to say so** — confirmed by reading `dosfstools.mk` directly, each is a separate `ifeq(...,y)` install guard; leaving any one unset means that binary (and its compat symlinks) silently does not install. `mkdosfs` **collides with BusyBox's own `mkdosfs` applet**, already on — disabled in `busybox.fragment` |
| `exfatprogs` | `mkfs.exfat`, `fsck.exfat`, `exfatlabel`, `dump.exfat`, `exfat2img`, `tune.exfat` | no sub-options, no collision (BusyBox has no exFAT support at all) |
| `ncdu` | `ncdu` | **BEYOND STOCK** — interactive disk-usage browser for the SD card and USB drives (added 2026-12-16 on owner request); C (1.x line), selects `NCURSES`, already on; no BusyBox collision |
| `fd` | `fd` | **BEYOND STOCK** — fast, friendlier `find` for ROM libraries (added 2026-12-18 on user request); Rust, selects `HOST_RUSTC`, which other packages already build; ~4.1 MB stripped on aarch64; no BusyBox collision, GNU `find` stays |
| `ripgrep` | `rg` | **BEYOND STOCK** — recursive search far faster than BusyBox `grep` (added 2026-12-18 on user request); Rust, selects `HOST_RUSTC`; ~4.8 MB stripped on aarch64; no BusyBox collision |
| `smartmontools` | `smartctl` | **BEYOND STOCK** — SMART health of USB/M.2 drives, for `Scripts/smart_drive_info.sh` (added 2026-12-19 on tester request); C++, needs `libstdc++` (on); ~860 KB stripped on DE10. `smartd`, its config and `update-smart-drivedb` are deleted by a post-install hook in `external.mk` (buildroot-config.md §5.48, [`smart-drive-info.md`](smart-drive-info.md)) |
| `pv` | `pv` | **BEYOND STOCK** — progress and rate for pipes and large copies (added 2026-12-18 on user request); C, ~127 KiB on aarch64; no BusyBox collision |
| `ntfs-3g` `NTFSPROGS` sub-option | `mkfs.ntfs` (→ `mkntfs`), `ntfsfix`, + the rest of ntfsprogs | **found missing despite `BR2_PACKAGE_NTFS_3G` already being `=y`** since P2.1 — a real oversight, not a deliberate omission: the sub-option defaults to "n" with no dependency of its own (`package/ntfs-3g/Config.in`), and without it `ntfs-3g.mk` passes `--disable-ntfsprogs`. Fixed in place next to the existing `BR2_PACKAGE_NTFS_3G=y` line |
| `tmux` | `tmux` | chosen over `screen` (§5) — not both. Needs `BR2_USE_WCHAR`+`BR2_ENABLE_LOCALE` (both true); selects `LIBEVENT`+`NCURSES`, both already on |
| `strace` | `strace` | **BEYOND STOCK, not a gap closed** — `find work/imgroot -name strace` returns nothing. Already enabled *temporarily* by the `DEBUG TOOLING` block (`docs/debug-tooling.md`); this promotes it to a *permanent* part of the package set so it keeps shipping once that block is eventually deleted (and is what `docs/package-manifest.md` §5's `ltrace` row leans on when it rejects ltrace). Set in both places deliberately (harmless, same value — `make mister_de10nano_defconfig` prints a benign "override: reassigning to symbol BR2_PACKAGE_STRACE") |
| `lsof` | `usr/bin/lsof` | **An UPGRADE over stock, not parity restoration** — stock's `usr/bin/lsof` is a symlink → `../../bin/busybox`, so stock's provider is the BusyBox applet, and choosing the real lsof is a deliberate divergence (worth it: the applet has no network-socket, NFS, `-p` or `-i` support). Needs `BUSYBOX_SHOW_OTHERS`, already on (for `i2c-tools`); **collides with BusyBox's own `lsof` applet**, already on — disabled in `busybox.fragment` |
| `tcpdump` | `tcpdump` | **BEYOND STOCK, not a gap closed** — `find work/imgroot -name tcpdump` returns nothing. Added anyway for on-device WiFi/network debugging (P3.4 territory). Selects `LIBPCAP` automatically; `TCPDUMP_SMB` ("possibly-buggy" per its own Config.in) deliberately left off |
| `iperf3` | `iperf3` | **BEYOND STOCK, not a gap closed** — `find work/imgroot -name 'iperf*'` returns nothing (no iperf2 either). Added anyway: throughput measurement is how a WiFi driver change gets judged. Needs `BR2_TOOLCHAIN_HAS_ATOMIC`+`_THREADS`, both true |
| `7zip` (**ours**, `package/7zip` — replaced `p7zip`) | `7zz` + `7za` alias, and a **static** `output/images/7za` payload artifact | **highest-priority archival tool** — MiSTer release archives are `.7z`, so on-device extraction was previously impossible. Upstream 7-Zip 26.02, not the dead-at-16.02 p7zip port Buildroot packages. The static payload copy ships to `/media/fat/linux/7za`, the path the Downloader hardcodes and otherwise fills by downloading **p7zip 16.02 (2016)** off the internet — [ADR 0023](decisions/0023-ship-7zip-instead-of-fetching-p7zip-16.md). Aliased from **both** `7za` and `7zr` — `7zr` because that is stock's only 7-Zip binary name and therefore the only one a script written against stock can call |
| `zip` | `zip` | no dependencies; BusyBox has `unzip` but no `zip` applet of its own |
| `lzop` | `lzop` | selects `LZO`, already on. Installs ONLY the `lzop` binary (verified against upstream 1.04's `Makefile.am`: `bin_PROGRAMS = src/lzop`, no `unlzop`/`lzopcat` symlinks) — does not collide with BusyBox's differently-named `unlzop`/`lzopcat` applets |
| `dtc` `DTC_PROGRAMS` sub-option | `dtc`, `fdtget`, `fdtput`, `fdtdump`, `convert-dtsv0`, `dtdiff` | **`BR2_PACKAGE_DTC=y` had been library-only (`libfdt`) since P2.1** — `package/dtc/Config.in` says explicitly "only the library is installed... say 'y' to 'dtc programs', below." The `dtc` CLI itself had never actually shipped. Fixed in place next to the existing `BR2_PACKAGE_DTC=y` line |
| `i2c-tools` | (already `=y`, P3.11) | listed in this task's Group 3, but **already fully enabled** with no gating sub-options — nothing to add |
| `spi-tools` | `spi-config`, `spi-pipe` | no dependencies at all beyond host-side autoreconf |
| `bluez-tools` | `bt-adapter`, `bt-agent`, `bt-device`, `bt-network`, `bt-obex` | every one of its `select`s (`DBUS`, `DBUS_GLIB`, `LIBGLIB2`, `READLINE`) was already on — genuinely zero marginal dependency cost. **Independent of** stock's vendored `usr/sbin/btctl`/`btpair` (T3, `docs/stock-reconciliation.md` §3c): those are dbus-python + PyGObject talking to `bluetoothd` directly, not wrappers around these CLI tools — two separate Bluetooth control paths that happen to ship together |
| `kbd` | `loadkeys`, `setfont`, `showkey`, `dumpkeys`, `chvt`, `deallocvt`, `openvt`, `setkeycodes`, `kbd_mode`, `psfxtable`, `fgconsole`, `kbdrate`, `kbdinfo`, `setvtrgb`, `mapscrn`, `loadunimap`, `setleds`, `setmetamode`, `unicode_start`/`unicode_stop` | the SAME upstream package stock's own loadkeys/setfont/showkey/dumpkeys came from. T3 (2026-07-27) had already vendored `etc/kbd.map` and restored the guarded inittab lines in anticipation of this landing (`docs/stock-reconciliation.md` §3c). **Collides with FOUR BusyBox applets already on** — `chvt`, `deallocvt`, `openvt`, `setkeycodes` — all four disabled in `busybox.fragment`. Also installs kbd's own full `consolefonts`/`keymaps`/`consoletrans`/`unimaps` data trees as an unconditional side effect (§5's zoneinfo/consolefonts row, updated) |

**Explicitly REJECTED** (not gaps missed — see the updated §5 rows for full
reasoning): `perl`, `vim`, `screen`, target `gdb`, `ltrace`, `unrar`.

**BusyBox-applet collisions found and fixed** (real packages above vs.
BusyBox applets that were already on): `lsof`, `lsusb`, `mkdosfs`, `chvt`,
`deallocvt`, `openvt`, `setkeycodes` — all seven disabled in
`board/mister/de10nano/busybox.fragment`, same non-deterministic
"last-install-wins" hazard that file's own ifup/ifdown and util-linux blocks
already document, same fix. `scripts/ci-tests.sh` §"T5" asserts the real
package won each one, not just that the path is present.

---

### 4d. GNU wget — an eighth BusyBox collision T5 missed (issue #130, 2026-09-01)

T5's collision sweep (§4c) enumerated the applets that clash with packages *it
was adding*. It never looked at a package stock ships that this image had
dropped **and** BusyBox happened to cover by the same name — so `wget` fell
through every net, and shipped as a crippled BusyBox applet for as long as this
image has existed. A user found it, not a build check.

**What stock ships.** A real GNU wget ELF at `usr/bin/wget`, linked
`libc.so.6, libgnutls.so.30, libnettle.so.8, libpcre.so.1, libuuid.so.1,
libz.so.1` (`docs/stock-inventory/20250402/binaries-needed-full.txt:351`), plus GNU
wget's own `/etc/wgetrc` (`etc-configs.md:1097`, 4945 bytes — a file the BusyBox
applet never reads). Stock's BusyBox 1.33.1 *also* had the applet compiled in
(`busybox-applets.md:278`, one of its 274), but the GNU binary owned the path,
so the applet was unreachable as `wget`. Same shape as §4c's `lsusb`/`chvt`
rows: two providers, one path, the real ELF wins.

**What we shipped instead, and why it broke.** BusyBox was the only provider
(`busybox.links:217`), built with `CONFIG_FEATURE_WGET_HTTPS` **and**
`CONFIG_FEATURE_WGET_OPENSSL` both off (resolved `.config:1009-1010`). With
neither set, `SSL_SUPPORTED` is 0, the `P_HTTPS` arm of the scheme dispatch is
preprocessed away (`networking/wget.c:568-572` sits inside `#if SSL_SUPPORTED`),
and every `https://` URL reaches the fallthrough at `wget.c:578`:
`bb_error_msg_and_die("not an http or ftp url: %s")`. That is the verbatim text
in issue #130. `curl` was unaffected — we build it with OpenSSL — which is why
the report reads "but curl works!".

**Why it had been left out, and why that reason no longer holds.** The only
recorded rationale is the PCRE1 row in §"Libraries" above: *"the only stock
consumers were `wget`/`zsh`, neither of which we build."* That was written to
justify dropping `libpcre.so.1` after Buildroot 2026.05 removed PCRE1, and it
quietly took wget down with it. The premise is stale — this Buildroot's
`wget.mk:16` passes `--disable-pcre` **unconditionally**, so GNU wget does not
link PCRE1 in any configuration, and `wget.mk:67` builds it against the
`BR2_PACKAGE_PCRE2` we already ship. Restoring wget resurrects nothing.

**The fix.** `BR2_PACKAGE_WGET=y` in the defconfig, `# CONFIG_WGET is not set`
in `board/mister/de10nano/busybox.fragment`. No other symbol had to change:
`BR2_PACKAGE_BUSYBOX_SHOW_OTHERS=y`, `BR2_USE_WCHAR=y` and `BR2_USE_MMU=y` (the
package's three `Config.in` dependencies) were all already set. TLS backend is
GnuTLS — stock's — for free, because `wget.mk:26` prefers `BR2_PACKAGE_GNUTLS`
over OpenSSL when both are present and we set both.

**Resulting link set vs stock.** This is a parity claim, so it was *built* and
`readelf -d`'d rather than predicted from the `.mk` — and doing so turned up one
difference the prediction missed (`libunistring`, last row). Each line is traced
to the `wget.mk` conditional that decides it:

| stock DT_NEEDED | ours | how |
|---|---|---|
| `libgnutls.so.30`, `libnettle.so.8` | same | `wget.mk:26`, `--with-ssl=gnutls` (`BR2_PACKAGE_GNUTLS=y`) |
| `libuuid.so.1` | same | `wget.mk:46`, `--with-libuuid` (`BR2_PACKAGE_UTIL_LINUX_LIBUUID=y`) |
| `libz.so.1` | same | `wget.mk:53`, `--with-zlib` (`BR2_PACKAGE_ZLIB=y`) |
| `libc.so.6`, `ld-linux-armhf.so.3` | same | — |
| `libpcre.so.1` | `libpcre2-8.so.0` | intended substitution. `wget.mk:16` `--disable-pcre` is unconditional; `wget.mk:67` `--enable-pcre2` (`BR2_PACKAGE_PCRE2=y`) |
| *(absent)* | *(absent)* | `libpsl`, `libidn2`, `c-ares` — `wget.mk:18/40/60` all take their `--without`/`--disable` branches here, and none appears in stock's list either |
| *(absent)* | `libunistring.so.5` | **unpredicted, benign.** wget 1.25.0's bundled gnulib links `-lunistring`; stock's older wget did not, and `shared-libraries.md` has no libunistring row. Costs nothing: `BR2_PACKAGE_LIBUNISTRING=y` was *already* set and `usr/lib/libunistring.so.5.2.1` was already in the image before this change, pulled in by another package. No new runtime dependency, no new bytes. |

**Verified, not assumed** (2026-09-01, `make wget` against the warm tree):
`./configure` resolved to `--with-ssl=gnutls --disable-pcre --enable-pcre2
--with-libuuid --with-zlib --without-libpsl --disable-iri --without-cares`,
its summary reports `PCRE: yes, via libpcre2`, and the built ARM ELF's
`--version` banner under `qemu-arm` reads `+https ... +ssl/gnutls`. The
installed `/etc/wgetrc` is **4945 bytes — byte-for-byte stock's size**
(`etc-configs.md:1097`). Before the change, `output/target/usr/bin/wget` was
a symlink → `../../bin/busybox`; after it, a 564,760-byte GNU wget ELF.

**Rejected alternative.** Flipping `CONFIG_FEATURE_WGET_HTTPS=y` in the
fragment is the one-line version and is the wrong call. BusyBox's own Kconfig
help for that symbol states its internal TLS "does *not* check that the peer is
who it claims to be", does not verify signature hashes on incoming data, and
does not check the peer's certificate — an `https://` that silently accepts an
impersonating server, on a device whose network use is downloading cores and
updates. It would also still ignore `/etc/wgetrc` and still not match stock's
option set.

**Stated divergence.** Stock kept `CONFIG_WGET=y` *and* shipped the GNU ELF, so
`busybox wget` stayed reachable there. Buildroot cannot express that safely —
two packages owning `usr/bin/wget` is the install-order race
`busybox.fragment` exists to prevent — so the applet is off and that spelling is
gone. The `wget` name, which is what scripts actually use, is answered by a
strictly more capable binary. Guarded by `scripts/ci-tests.sh` §"T5"
(`not_busybox_symlink usr/bin/wget`, plus an `/etc/wgetrc` presence check that
distinguishes the two providers).

---

### 4e. GNU tar — gzip support regression (issue #279, 2026-10-31)

The ninth BusyBox collision, and the same shape as §4d: stock ships a real GNU
binary, this image dropped it, and BusyBox covered the name with a less capable
applet.

**What stock ships.** `usr/bin/tar` is a 479,180-byte GNU tar ELF linked against
libc only (`docs/stock-inventory/20260907/binaries-needed-full.txt:322`);
executed under qemu-arm it reports `tar (GNU tar) 1.32`. Stock's BusyBox 1.33.1
*also* had the tar applet compiled in (the 20250402 audit lists it at
`docs/stock-inventory/20250402/busybox-applets.md:240`; the 20260907 rootfs was
re-checked under qemu-arm for this PR: 274 applets, `tar` included), but the
GNU ELF owned the path, so the `tar` name never reached it.

**What we shipped, and why it broke.** Only the BusyBox `CONFIG_TAR` applet, and
Buildroot's base `busybox.config:143` pins `CONFIG_FEATURE_SEAMLESS_GZ` off.
That symbol gates the `z` option letter itself (`archival/tar.c:998`), so
`tar -zxvf tailscale_*.tgz` died with issue #279's verbatim
`tar: invalid option -- 'z'`. Stock's own BusyBox tar applet rejects `-z` the
same way — confirming the working stock command was GNU tar, not BusyBox.

**The fix.** `BR2_PACKAGE_TAR=y` in the defconfig (Buildroot GNU tar 1.35) and
`# CONFIG_TAR is not set` in `board/mister/de10nano/busybox.fragment`, so the
GNU ELF owns `/usr/bin/tar` deterministically rather than by install order. The
package's three `Config.in` dependencies — `BR2_PACKAGE_BUSYBOX_SHOW_OTHERS`,
`BR2_USE_WCHAR`, `BR2_USE_MMU` — were already set. `BR2_PACKAGE_ACL` and
`BR2_PACKAGE_ATTR` are both off, so `tar.mk` takes `--without-posix-acls` and
`--without-xattrs` and the result links libc only, matching stock's NEEDED set.
The version differs (stock 1.32, ours 1.35); nothing the issue's `-zxvf`
invocation depends on changed.

**Verified, not assumed** (2026-10-31, warm tree): the defconfig's resolved
`.config` has `BR2_PACKAGE_TAR=y`; the busybox `.config` has
`# CONFIG_TAR is not set`; `output/target/usr/bin/tar` is a GNU tar ELF and
`tar --version` under qemu-arm prints `GNU tar`; `tar -zxvf` of a real `.tgz`
extracts the payload byte-identically. Guarded by `scripts/ci-tests.sh` §"T5"
(`not_busybox_symlink usr/bin/tar` plus a functional `-zxvf` extraction).

---

### 4f. Stock binary parity Tier 1 + BlueZ (issue #279 follow-up, 2026-10-31)

§4e fixed one path; this pass applies the same finding at group scale. Stock's
`/bin`, `/sbin`, `/usr/bin` and `/usr/sbin` are dominated by real GNU/upstream
ELFs where this image had BusyBox symlinks. For the Tier 1 set the real package
is now enabled **and** the colliding BusyBox applet disabled, so the stock
provider — not install order — owns each path. All symbols live in
`package/mister-userspace/Config.in` (the profile that owns package selection);
the matching `# CONFIG_… is not set` lines live in
`board/mister/de10nano/busybox.fragment`.

**Symbols added**

| Area | Symbols |
|---|---|
| compression | `BR2_PACKAGE_GZIP` |
| crypto / TLS | `BR2_PACKAGE_LIBOPENSSL_BIN` (the CLI; `LIBOPENSSL` itself was already on) |
| util-linux | `BR2_PACKAGE_UTIL_LINUX_IPCMK` — `ipcmk` has its own gate in `util-linux.mk`, it is not part of `_BINARIES` |
| ncurses | `BR2_PACKAGE_NCURSES_TARGET_PROGS` |
| Bluetooth | `BR2_PACKAGE_BLUEZ5_UTILS_MONITOR`, `BR2_PACKAGE_BLUEZ5_UTILS_TOOLS_HID2HCI` |
| Tier 1 block | `BR2_PACKAGE_COREUTILS`, `BR2_PACKAGE_LESS`, `BR2_PACKAGE_FINDUTILS`, `BR2_PACKAGE_NET_TOOLS`, `BR2_PACKAGE_IPUTILS` (+ `_ARPING`, `_CLOCKDIFF`, `_PING`, `_TRACEPATH`), `BR2_PACKAGE_UNZIP`, `BR2_PACKAGE_DOS2UNIX`, `BR2_PACKAGE_WHOIS` |

**Restored path groups** (versions are Buildroot 2026.08's; stock's are the
20260907 rootfs)

| Package | Paths now shipped |
|---|---|
| GNU coreutils 9.10 (stock 8.32) | **105 paths**: 84 names BusyBox previously supplied (the 84 applets now disabled), 18 that were absent outright — `b2sum`, `basenc`, `csplit`, `dir`, `dircolors`, `fmt`, `join`, `numfmt`, `pathchk`, `pinky`, `pr`, `ptx`, `sha224sum`, `stdbuf`, `sum`, `unexpand`, `users`, `vdir` — plus `[` (`-> test`), `kill` (also installed by util-linux, which wins the path as on stock) and `coreutils` itself. Stock's `chcon`/`runcon` are **not** shipped: Buildroot builds them only with `BR2_PACKAGE_LIBSELINUX`, which this image does not enable. `/usr/bin/coreutils` is the multi-call ELF and each path is its symlink. Replaces the BusyBox applets for `ls`, `cat`, `cp`, `mv`, `rm`, `stat`, `timeout`, `sort`, `head`, `tail`, `chmod`, `chown`, `date`, `dd`, `df`, `du`, `echo`, `env`, `expr`, `install`, `ln`, `mkdir`, `mknod`, `mktemp`, `od`, `printf`, `readlink`, `realpath`, `seq`, `sha*sum`, `sleep`, `sync`, `tee`, `touch`, `tr`, `uname`, `uptime`, `wc`, `whoami`, `yes`, and the rest of the 84 |
| gzip 1.14 | GNU `gzip`, `gunzip`, `zcat` plus the **11 helpers**: `gzexe`, `uncompress`, `zcmp`, `zdiff`, `zegrep`, `zfgrep`, `zforce`, `zgrep`, `zless`, `zmore`, `znew` (BusyBox's applet provided only the first three names) |
| less 704 | `less` — stock has no `/usr/bin/lesskey`; lesskey support is the `LESSKEY` environment variable pointing at the existing `/media/fat/linux/lesskey` distribution data, not a restored stock binary |
| findutils 4.10.0 | `find`, `xargs`, `locate`, `updatedb`; the package also installs `usr/libexec/frcode` (present in the built tree) |
| net-tools 2.10 | `ifconfig`, `route`, `netstat`, `arp`, `ipmaddr`, `mii-tool`, `plipconfig`, `rarp`, `slattach`, `nameif` |
| iputils 20250605 | `ping`, `ping6`, `arping`, `clockdiff`, `tracepath` (the four sub-options plus the `ping6 -> ping` symlink). iputils 20250605 has **no** `traceroute6`, so `CONFIG_TRACEROUTE6` stays BusyBox (see the fragment's issue #188 note) |
| unzip 6.0 | `unzip` — stock 20260907 has no `zipinfo`/`funzip`, and Buildroot installs only this binary |
| dos2unix 7.5.5 | `dos2unix`, `unix2dos`, `mac2unix`, `unix2mac` |
| whois 5.6.5 | `whois`, `mkpasswd` |
| OpenSSL 3.6.5 CLI | `usr/bin/openssl` — `LIBOPENSSL_BIN`, not a new library; the CLI was the missing half (`libssl`/`libcrypto` were already shipped) |
| util-linux | `usr/bin/ipcmk`. Five applets that had been left to BusyBox despite util-linux owning the paths are now disabled: `FSCK`, `LSBLK`, `UUIDGEN`, `LINUX32`, `LINUX64` (the last two are `setarch` symlinks). This removes the last non-deterministic util-linux/BusyBox collisions, see [util-linux-parity.md](util-linux-parity.md) |
| ncurses 6.6 | the eight stock target programs — `tic`, `toe`, `tput`, `tset`, `infocmp`, `tabs`, `captoinfo`, `infotocap` — plus ncurses' own `clear`/`reset` symlinks (`reset -> tset`), which the BusyBox `CLEAR`/`RESET` applets previously shadowed |
| BlueZ 5.86 | `usr/bin/btmon` (`BLUEZ5_UTILS_MONITOR`) and `usr/lib/udev/hid2hci` (`BLUEZ5_UTILS_TOOLS_HID2HCI`, installed by upstream into `$(UDEV_DIR)` = `/usr/lib/udev`, which is also stock's path) |

**`btmgmt` is deliberately not shipped.** BlueZ builds it (`tools/btmgmt` is in
`noinst_PROGRAMS`, built when the CLI client is enabled), but Buildroot 5.86's
install target does not install `noinst_PROGRAMS`. There is no
`BR2_PACKAGE_BLUEZ5_UTILS_TOOLS_BTMGMT` symbol and this pass does not add a
custom post-install hook for it, so stock's `usr/bin/btmgmt` remains unmatched.
Do not expect it in `output/target`.

**§4c's BusyBox coreutils reproductions are superseded.** §4c Group 1 turned
on eight BusyBox applets (`stat`, `timeout`, `tac`, `shuf`, `comm`, `split`,
`expand`, `groups`) because stock's providers were GNU coreutils; that was a
reproduction, not the stock binary. With `BR2_PACKAGE_COREUTILS=y` all eight
applets are disabled and GNU coreutils owns the paths, so the §4c rows for them
are historical. `nc` is **not** affected: it was never a coreutils row, and it
remains the one deliberate BusyBox substitution (stock's `netcat` is GNU
Netcat 0.7.1; BusyBox's `nc` + `netcat` alias still ship).

**Rejected / not in scope** (checked, deliberately not added):

- `raw` — util-linux's option `depends on !BR2_TOOLCHAIN_HEADERS_AT_LEAST_5_14`;
  our 6.18 headers make it unbuildable, and the `raw(8)` interface is gone.
- `mlocate` — no Buildroot package in this tree; findutils already provides
  `locate`/`updatedb` (same paths stock's mlocate occupies).
- `xmlwf` — `package/expat/expat.mk` hardcodes `--without-xmlwf`.
- `lshw` — pulls hwdata, whose size is not justified for a diagnostic no MiSTer
  script uses.
- `dash`, `mksh` — additional shells, no stock-parity requirement (stock's
  `/bin/sh` is BusyBox ash).
- `e2tools`, NTP sub-tools, `fping`, `ed`, `fbv`, `fbgrab`, `edid-decode`/
  `read-edid`, xkb tools, libinput's python measure/replay tools, and the other
  unapproved optional packages surfaced by the missing-path audit — none is
  part of Tier 1; each stays a documented gap/rejection rather than an
  accidental `select`.

**`usr/bin/kill` and gpm's version (found by the per-path reconciliation).**
Buildroot's `coreutils.mk` hardcodes `--enable-install-program=kill,uptime`, so
coreutils and util-linux both installed `usr/bin/kill` and util-linux won only
by install order. Adding `--enable-no-install-program=kill` is not an option,
because coreutils' configure rejects a program that is both included and
excluded. So `external.mk` rewrites the option to `=uptime` when
`BR2_PACKAGE_UTIL_LINUX_KILL=y`, and errors out if `coreutils.mk` ever stops
passing it verbatim. Separately, gpm's `autogen.sh` took its version from
`git describe`, which, for a tarball unpacked inside this checkout, answered
with *this repo's* tag (`gpm v2026.10.23-beta`).
`board/mister/de10nano/patches/gpm/0002` makes it read the changelog
(`gpm 1.20.7`). See [stock-binary-reconciliation.md](stock-binary-reconciliation.md).

**Guards.** `scripts/ci-tests.sh` §"T5" asserts that coreutils samples, every
restored provider group, the five util-linux paths and `ifup`/`ifdown` are not
BusyBox symlinks; that the previously-absent paths are present; and that GNU
coreutils/less/findutils/gzip/openssl execute under qemu-arm and report their
GNU/upstream identity. It also asserts that `usr/bin/kill` is util-linux's ELF
and that `usr/sbin/gpm` embeds `gpm 1.20.7`, not a `vYYYY.` tag.

---

## 5. Drop list — what stock ships that we should not

The rootfs is **93% full** (297/347 MiB per PLAN §4.2, confirmed 13.6% free by
`docs/verification/stock-release-20250402.md`) and we must land ≥15% free in a 512 MiB
image (PLAN §11/P2.7). A modern package set will not shrink on its own
(PLAN §4.2), so every dropped package is real budget. From
`docs/stock-inventory/20250402/disk-usage.md`:

| Item | Size (stock) | Why drop | Disposition |
|---|---|---|---|
| `archivemount` + would-be `libfuse`/`libarchive` fix | small, but see above | already broken in stock (dangling deps), zero known users | drop entirely, don't fix |
| `adplay`/AdPlug/libbinio | small | no Buildroot package, no known MiSTer use | drop |
| `libhid-detach-device`/libhid | small | no Buildroot package, obscure/superseded API | drop |
| JACK1 (`libjack.so.0.0.28`) + its dangling `libdb-5.3.so` need | small | dangling in stock (P0.3), nothing NEEDs `libjack` itself either — completely unused; MiSTer's audio path is ALSA-direct + FluidSynth, not JACK | drop; if a future use case needs JACK, Buildroot's modern `jack2` (1.9.22) is available and would not have this dangling-dependency problem at all |
| `rtorrent` + `libtorrent` (rakshasa) | binary + lib | nothing in MiSTer's ecosystem uses a BitTorrent client on-device; the SONAME has also drifted past stock's `.so.21` in this version range (Debian ships `libtorrent27` for 0.15.7) so it isn't even a clean 1:1 carry-forward | **rtorrent itself: still dropped. The capability: RESTORED (2026-09-21, issue #186) by a different package.** This row is the only place the manifest records that **stock ships a BitTorrent client** — `usr/bin/rtorrent` + `libtorrent.so.21`, present in both the 20250402 and 20260907 stock inventories — so when issue #186 argued for one it was arguing to restore a stock capability, not to add a new one, and this row's *use-case* premise is what it overturned: freely redistributable preservation and homebrew sets are published over BitTorrent and nowhere else, and without a client the board needs a PC in the middle. The SONAME half of the reasoning stands and is why the answer is **not** to un-drop rtorrent. Neither is the deciding factor: several boards on one LAN should fetch a set once and get it from each other afterwards, which is **Local Peer Discovery**, and rakshasa's libtorrent 0.15.3 has none — a full `src/dht/` but no LPD at all; the standard group `239.192.152.143` appears nowhere in its tree. `BR2_PACKAGE_TRANSMISSION` + `_DAEMON` have LPD, DHT, PEX, µTP and per-file selection, are upstream-packaged, and ship **off by default** behind a card directory (`docs/buildroot-config.md` §5.10, `docs/bittorrent.md`, ADR 0031's 2026-09-21 amendment). `transmission-cli` is deliberately not built — static `libtransmission` means a second full copy of the engine, for the one binary with no file-selection options at all |
| Samba AD DC/ADS (`BR2_PACKAGE_SAMBA4_AD_DC`, `_ADS`) | ~ several MB of python/jansson/openldap deps, per samba4's own `SAMBA4_DEPENDENCIES` gating | MiSTer is a standalone SMB file server, never a domain controller or AD member; leave both sub-options **off** | space + attack-surface reduction |
| `python3.9/` site-packages weight (largest single `/usr/lib` consumer per `disk-usage.md`) | 35.84 MiB | not a drop of the interpreter itself (needed, A6) | P3.9/P2.7 should audit which stock-bundled *site-packages* (if any beyond stdlib) are actually MiSTer-specific vs. generic distro cruft, and whether Buildroot's `python3` install-strip options (`.pyc` optimization, docstring stripping — both selectable in `python3.mk`) are enabled |
| `perl5/` (1484 files) | 27.48 MiB | stock's own init/service scripts are all shell, not Perl — no known MiSTer-specific Perl dependency | audit whether anything MiSTer-specific needs Perl at all; if nothing does, this is the single largest pure-drop candidate in the image — flag for P2.1/P2.7 to verify no hidden Perl dependency (e.g. some util-linux or e2fsprogs helper script) before cutting. **REJECTED by maintainer decision, not just deferred (T5, 2026-07-27):** the still-open "verify no hidden Perl dependency" audit this row calls for was **not** re-run as part of T5 (out of scope for a utility-binaries pass) — this is a scope decision, not a completed audit: anyone who needs Perl on-device can build their own image from this repo, so Perl stays off regardless of what a future audit would find. If a hidden Perl dependency is ever found, that is a bug in the *dependent* to fix, not a reason to reopen this row. |
| `vim`, `zsh`, `joe`, `mc` (Midnight Commander), `screen`, `gdb` | ~15 MiB combined (vim 9.13, zsh 4.22, joe 0.3+0.28, mc 1.1+1.1, screen 0.27, gdb 0.4) | interactive power-user shell tools with no MiSTer-specific role; BusyBox's `vi`/`ash` cover the minimum needed for on-device editing/debugging | **RESOLVED (2026-07-14):** `joe` and `nano` are now **enabled** (`BR2_PACKAGE_JOE=y`, `BR2_PACKAGE_NANO=y`) — people SSH in to edit `wpa_supplicant.conf`/`MiSTer.ini`, and BusyBox `vi` is a hostile way to do that. Note `nano` is also in stock (`binaries-needed-full.txt:218`) and was missing from this row. `vim`, `zsh`, `screen` remain **off** — `vim` is the heavy one, though its `libgpm` dep is already satisfied (`BR2_PACKAGE_GPM=y`) if full parity is later wanted. **`mc` is no longer off (T3, 2026-07-27):** the "no MiSTer-specific role" premise was wrong for mc specifically — stock *wires its media/core helpers into mc* (`addon.tar` overlays `etc/mc/mc.ext` with `.rbf`-loads-core / vhd_mount / m3u_play handlers, ships a MiSTer skin, and `usr/bin/timidity` reads mc's `$MC_EXT_SELECTED`), so mc is the UI those §3c helpers were written for; `BR2_PACKAGE_MC=y` with the ported config set, see `docs/stock-reconciliation.md` §3c. **`gdb` is no longer off** (2026-07-21): it is enabled, with gdbserver and the full debugger, by the temporary `DEBUG TOOLING` block — see `docs/debug-tooling.md`. That is *not* a reversal of this row's reasoning (gdb still has no MiSTer-specific role in a shipping image); it is a debugging branch that reverts as one unit, and this row goes back to reading "off" when it does. **T5 (2026-07-27) re-confirms `vim`, `screen` and target `gdb` stay off, each for its own reason, independently of the above:** `screen` specifically because `tmux` (`BR2_PACKAGE_TMUX=y`, docs §4c below) was added as this image's terminal multiplexer — the two overlap completely, and only one is wanted. `vim` because BusyBox `vi` plus the already-enabled `nano` are judged sufficient for on-device editing; `vim`'s own `libgpm` prerequisite is still satisfied if that call is ever revisited. Target `gdb` (as opposed to `gdbserver`) specifically because host `gdb` + `gdbserver` cross-debugging is judged the better shape for this project and a target debugger is 4-8 MB — this is a *permanent* call about the package manifest, not in tension with the temporary `DEBUG TOOLING` block still shipping one for the open RT-latency work; when that block is deleted (`docs/debug-tooling.md` §5), this row's "off" becomes true again with no further edit needed here. `ltrace` and `unrar` were also considered and rejected in the same T5 pass — see the new row below, they were never listed in this table before. |
| `ltrace` | small-to-medium (target ltrace + its ELF/dwarf parsing libs) | narrow tool, with a longstanding, well-documented upstream limitation of being frequently broken on ARM (not specific to this toolchain); `strace` (now permanently enabled, docs §4c below) supersedes what this image needs from it | **REJECTED (T5, 2026-07-27):** not added |
| `unrar` (RARLAB, non-free licence) | small | non-free licence, avoided on principle (the "rule G6" this row used to cite is about not committing binaries to git — PLAN.md §2 — not licensing; corrected 2026-07-27); not needed anyway — MiSTer release archives are `.7z`, not `.rar`, and `7zip`/`7zz` (docs §4c below) closes the archive-extraction gap. `7zz` additionally brings RAR/RAR5 **extraction** along under LGPL-2.1+ with the unRAR restriction, which is a far weaker thing than vendoring RARLAB's own binary (ADR 0023 §5) | **REJECTED (T5, 2026-07-27):** not added, non-free licence is the primary reason independent of need |
| `/usr/share/zoneinfo` full tzdata, `/usr/share/consolefonts`+`/usr/share/keymaps` | ~2.6 MiB (zoneinfo 1.57, fonts+keymaps ~1) | stock's `/timezone` is fixed to `Etc/UTC` anyway; console fonts/keymaps beyond the one stock actually uses are unused | **RESOLVED (2026-07-14) — zoneinfo is now ENABLED (`BR2_TARGET_TZ_INFO=y`, zonelist `default`), reversing the trim.** This row's own caveat is exactly what bit: tzdata was never enabled, so the image shipped with **no `/usr/share/zoneinfo` at all** and no `TZ=` value could resolve. The "stock is fixed to `Etc/UTC` anyway" premise was also wrong — it conflated `/etc/timezone` (a label, indeed `Etc/UTC`) with `/etc/localtime` (the file glibc actually reads), which in stock is a **symlink to `/media/fat/linux/timezone`** on the FAT data partition. That indirection is stock's timezone-*persistence* mechanism: the rootfs is reflashed wholesale on update, so a timezone stored inside it cannot survive. We now ship that same symlink from the rootfs-overlay (it deliberately overwrites the `../usr/share/zoneinfo/Etc/UTC` symlink `BR2_TARGET_LOCALTIME` installs, which would NOT persist). Stock's zoneinfo is plain Buildroot tzdata at the default zonelist (both `posix/` and `right/` subtrees present), so this is a 1:1 reproduction, not a judgement call. Guarded by `scripts/ci-tests.sh` §"Timezone parity". `consolefonts`/`keymaps` no longer read simply **off** as of **T5 (2026-07-27)**: `BR2_PACKAGE_KBD=y` (docs §4c below) installs its *own* `/usr/share/consolefonts` and `/usr/share/keymaps` trees as an unconditional side effect of `kbd`'s `install-data-hook` (kbd-2.9.0 `data/Makefile.am:73` runs `install-keymaps install-consolefonts install-consoletrans install-unimaps` together, no knob to install only one) — not because this row's trim call was reversed on purpose the way zoneinfo's was. That is real, previously-absent data (~5.5 MiB uncompressed source across the four trees, smaller once gzip'd at build time per kbd's own `--enable-compress=auto` default; not measured against a real build for this task — see the defconfig's own `BR2_PACKAGE_KBD` comment). Either way this is not a size concern, just a correction to what this row claims ships: `./scripts/check-size-budget.sh output/images/linux.img` on the last built image reports **512 MiB total, 290 MiB used, 222 MiB free (43.4%)** against the 15% threshold, so the full uncompressed worst case is ~2.5% of the headroom. (That measurement predates T3/T5's ~21 new packages, so real free space after they land is lower — re-run the script after the next real build.) ⚠️ **The 1.57 MiB in the Size column understates the real image cost by ~3×.** It is the *apparent* size (sum of file bytes, 1,642,867 B — the units `disk-usage.md` reports). On the ext4 image, zoneinfo's 1,191 mostly-tiny zone files each round up to a 4 KiB block, so actual *block* usage is ~4.9 MB. For size-budget decisions against the fixed 512 MiB image, use block usage, not the byte column — this gap applies to any many-small-files directory in that table. Either way it is not a concern here: **222 MiB (43.4%) of the 512 MiB image is free** — 290 MiB is the *used* half of that split, per `scripts/check-size-budget.sh`, and an earlier revision of this row and of the defconfig's `BR2_PACKAGE_KBD` comment had the two swapped. |

**Not recommended to drop** (tempting by size, but load-bearing): `python3.9/`
stdlib itself (A6), `samba/` core (15.4 MiB, the actual file-server), `gconv/`
(5.49 MiB, needed for any non-ASCII filename over SMB), `modules/` (24.1 MiB, WiFi/BT
— classes D/E, P3.1-3.3), `firmware/` (2.43 MiB, same).

---

## 6. Ready-to-paste `BR2_PACKAGE_*` list (for P2.1)

Grouped to match the tables above. Comments mark every non-obvious line — the naming
gotchas the task specifically warned about (`LIBOPENSSL` not `OPENSSL`, `LIBCURL` not
`CURL`, and for zlib a concrete provider — `ZLIB_NG` or `LIBZLIB` — not `ZLIB` alone,
etc.), sub-options needed for stock parity that aren't pulled in by default, and places
where a Buildroot `select` already drags in a dependency transitively so P2.1 shouldn't
also set it by hand.

```
# --- toolchain ---
# glibc is the internal-toolchain default; no separate symbol needed beyond the
# normal BR2_TOOLCHAIN_BUILDROOT_* / architecture choice made in P1.x. Enable locale
# support so glibc builds its gconv charset modules (libCNS.so, libGB.so, etc. —
# needed for non-ASCII filenames over SMB):
BR2_ENABLE_LOCALE=y
BR2_TOOLCHAIN_BUILDROOT_CXX=y          # libstdc++ (MiSTer binary, samba4, rtorrent-if-kept)

# --- compression ---
BR2_PACKAGE_ZLIB=y                      # meta-prompt
BR2_PACKAGE_ZLIB_NG=y                   # NOT "BR2_PACKAGE_ZLIB" alone -- concrete provider.
                                        # zlib-ng in ZLIB_COMPAT mode; still installs libz.so.1.
                                        # BR2_PACKAGE_LIBZLIB is the classic-zlib alternative.
BR2_PACKAGE_BZIP2=y
BR2_PACKAGE_XZ=y
BR2_PACKAGE_LZO=y

# --- graphics / fonts ---
BR2_PACKAGE_FREETYPE=y
BR2_PACKAGE_LIBPNG=y
BR2_PACKAGE_JPEG=y                       # meta-prompt
BR2_PACKAGE_JPEG_TURBO=y                 # default on ARM/NEON; builds -DWITH_JPEG8=ON
                                          # -> libjpeg.so.8, matching stock exactly
BR2_PACKAGE_TIFF=y
BR2_PACKAGE_GIFLIB=y
BR2_PACKAGE_IMLIB2=y                     # critical ABI-contract SONAME (libImlib2.so.1)
BR2_PACKAGE_LIBXKBCOMMON=y
BR2_PACKAGE_SDL2=y

# --- audio ---
BR2_PACKAGE_ALSA_LIB=y                   # provides libasound + libatopology together
BR2_PACKAGE_LIBAO=y
BR2_PACKAGE_LIBVORBIS=y                  # provides vorbis + vorbisenc + vorbisfile together
BR2_PACKAGE_LIBOGG=y
BR2_PACKAGE_MPG123=y                     # provides libmpg123 + libout123 together
BR2_PACKAGE_LIBID3TAG=y
BR2_PACKAGE_LIBMODPLUG=y
BR2_PACKAGE_FLUIDSYNTH=y
BR2_PACKAGE_FLUIDSYNTH_ALSA_LIB=y         # ALSA-seq MIDI backend -- needed for stock's
                                          # ALSA MIDI device list to match (P3.8)

# --- crypto / TLS ---
BR2_PACKAGE_OPENSSL=y                     # meta-prompt
BR2_PACKAGE_LIBOPENSSL=y                  # NOT "BR2_PACKAGE_OPENSSL" alone -- concrete
                                          # provider. 1.1->3.6.2, SONAME .so.1.1->.so.3,
                                          # harmless (everything rebuilt together, see risk table)
BR2_PACKAGE_GNUTLS=y
BR2_PACKAGE_LIBGCRYPT=y
BR2_PACKAGE_LIBSSH2=y
# nettle, gmp, libtasn1, libgpg-error, libffi are all pulled in transitively as
# dependencies of gnutls/gcrypt/samba4/python3 -- do not set separately.

# --- networking / D-Bus / GLib ---
BR2_PACKAGE_LIBCURL=y
BR2_PACKAGE_LIBCURL_CURL=y                # installs the `curl` CLI binary -- off by
                                          # default, stock ships it, community scripts use it
BR2_PACKAGE_LIBCURL_OPENSSL=y              # TLS backend parity: stock's curl links
                                          # libcrypto/libssl, not GnuTLS
BR2_PACKAGE_DBUS=y
BR2_PACKAGE_DBUS_CPP=y                    # dbusxx-introspect; low-value but zero-cost parity
BR2_PACKAGE_DBUS_GLIB=y
BR2_PACKAGE_LIBEVENT=y
BR2_PACKAGE_LIBNL=y
BR2_PACKAGE_IPTABLES=y
BR2_PACKAGE_LIBGLIB2=y
BR2_PACKAGE_GOBJECT_INTROSPECTION=y

# --- util-linux / e2fsprogs / disk & fs tools ---
BR2_PACKAGE_UTIL_LINUX=y
BR2_PACKAGE_UTIL_LINUX_LIBBLKID=y          # each lib sub-option defaults to "n" --
BR2_PACKAGE_UTIL_LINUX_LIBFDISK=y           # must be listed explicitly or the
BR2_PACKAGE_UTIL_LINUX_LIBMOUNT=y           # corresponding SONAME won't be built
BR2_PACKAGE_UTIL_LINUX_LIBSMARTCOLS=y
BR2_PACKAGE_UTIL_LINUX_LIBUUID=y
BR2_PACKAGE_E2FSPROGS=y
BR2_PACKAGE_PARTED=y
BR2_PACKAGE_NTFS_3G=y                       # stock has no NTFS driver at all (kernel side);
                                            # this is userland-only parity for exFAT/NTFS
                                            # USB drives via FUSE, matches stock's ntfs-3g
BR2_PACKAGE_KMOD=y
BR2_PACKAGE_INOTIFY_TOOLS=y
BR2_PACKAGE_JQ=y
BR2_PACKAGE_EXPAT=y
BR2_PACKAGE_POPT=y
BR2_PACKAGE_READLINE=y
BR2_PACKAGE_NCURSES=y
BR2_PACKAGE_SLANG=y
BR2_PACKAGE_NEWT=y
BR2_PACKAGE_GPM=y
BR2_PACKAGE_LIBARCHIVE=y                    # keep the library (samba4 can use it); do NOT
                                            # package archivemount itself -- see Drop list
BR2_PACKAGE_LIBFUSE=y                        # ditto -- real dependents may want it even
                                            # though archivemount itself is dropped

# --- USB / input ---
BR2_PACKAGE_LIBUSB=y
BR2_PACKAGE_LIBUSB_COMPAT=y                 # legacy libusb-0.1 API shim -- still NEEDed
                                            # by name (libusb-0.1.so.4) in stock's binary set
BR2_PACKAGE_LIBEVDEV=y
BR2_PACKAGE_LIBINPUT=y
BR2_PACKAGE_MTDEV=y
BR2_PACKAGE_USB_MODESWITCH=y                # ZeroCD WiFi dongles, NOT stock; _DATA stays
                                            # off (docs/wifi-parity.md §13, issue #189)

# --- Bluetooth ---
BR2_PACKAGE_BLUEZ5_UTILS=y
BR2_PACKAGE_BLUEZ5_UTILS_DEPRECATED=y        # hciconfig/hcitool/sdptool/rfcomm/l2ping/
                                             # hcidump -- all present in stock, gated by
                                             # this option upstream now
BR2_PACKAGE_BLUEZ5_UTILS_PLUGINS_SIXAXIS=y   # PS3 controller BT pairing (selects
                                             # _PLUGINS_HID transitively -- don't set that too)

# --- PAM / capabilities ---
BR2_PACKAGE_LINUX_PAM=y
BR2_PACKAGE_LIBCAP=y
BR2_PACKAGE_LIBCAP_NG=y

# --- misc small libraries / tools ---
BR2_PACKAGE_DTC=y                            # libfdt
BR2_PACKAGE_SUDO=y
BR2_PACKAGE_I2C_TOOLS=y                       # for the i2c-gpio RTC add-on, P3.11
BR2_PACKAGE_JIMTCL=y                          # NOT just an obscure shell -- usb_modeswitch's
                                              # dispatcher links it
BR2_PACKAGE_LIBLOCKFILE=y
BR2_PACKAGE_LIBXML2=y
BR2_PACKAGE_FILE=y                            # libmagic
# PCRE1 removed upstream in Buildroot 2026.05 (EOL); nothing in the image needs
# libpcre.so.1 (see the libpcre rows above). PCRE2 is the replacement:
BR2_PACKAGE_PCRE2=y                           # libpcre2-8.so.0 -- PCRE1 replacement
BR2_PACKAGE_EUDEV=y                           # NOT mdev -- PLAN §3 explicit requirement

# --- lftp ---
BR2_PACKAGE_LFTP=y                            # provides all 4 bundled liblftp-*.so together

# --- Python (A6) ---
BR2_PACKAGE_PYTHON3=y                         # 3.14.5 -- no legacy-version toggle exists in
                                              # NB: incomplete -- see the banner below; the
                                              # live defconfig also needs PYTHON3_{SSL,ZLIB,
                                              # BZIP2,XZ,PYEXPAT,READLINE,CURSES}=y (P3.9)
                                              # Buildroot 2026.02; see P3.9 risk entry

# --- Samba (single package covers ~125 of the 251 SONAMEs, see section 1) ---
BR2_PACKAGE_SAMBA4=y
# Deliberately NOT set (standalone file server only, not a domain controller/member):
#   BR2_PACKAGE_SAMBA4_AD_DC
#   BR2_PACKAGE_SAMBA4_ADS
#   BR2_PACKAGE_SAMBA4_SMBTORTURE

# --- daemons / user-facing binaries (section 2) ---
BR2_PACKAGE_OPENSSH=y
BR2_PACKAGE_PROFTPD=y
BR2_PACKAGE_WPA_SUPPLICANT=y
BR2_PACKAGE_WPA_SUPPLICANT_NL80211=y          # default y already, listed for clarity
BR2_PACKAGE_WPA_SUPPLICANT_WEXT=y             # stock's interfaces file passes
                                              # "-D nl80211,wext" -- both drivers needed
BR2_PACKAGE_DHCPCD=y
BR2_PACKAGE_NTP=y                             # classic ntpd, matches stock -- NOT chrony/openntpd
BR2_PACKAGE_CIFS_UTILS=y
BR2_PACKAGE_NFS_UTILS=y
BR2_PACKAGE_RSYNC=y
BR2_PACKAGE_BUSYBOX=y                         # 1.38.0 in this Buildroot (busybox.mk:7),
                                              # always on; parity with STOCK's 274-applet
                                              # set (stock runs 1.33.1) is a P2.3 config
                                              # concern, not a package-selection one

# --- explicitly NOT carried forward (Drop list, section 5) ---
#   archivemount (broken in stock; its deps libarchive/libfuse ARE kept above for others)
#   adplay / adplug / binio          -- no Buildroot package, no known MiSTer use
#   libhid / libhid-detach-device    -- no Buildroot package, superseded API
#   jack1/jack2 (libjack)            -- dangling in stock, unused by MiSTer
#   rtorrent / libtorrent            -- unused BitTorrent client, SONAME already drifted
```

> ⚠ **This list is deliberately not identical to the live defconfig.**
> `configs/mister_de10nano_defconfig` currently also carries a bannered
> `DEBUG TOOLING` block — gdb (+ gdbserver + full debugger), strace,
> perf and rt-tests — which is **temporary and out of scope for this manifest**: it is
> not stock parity and never claimed to be. Do **not** reconcile the two by
> adding those symbols here, and do **not** "fix" the defconfig by deleting the
> block. Two further, *intentional* divergences: (1) §6's `BR2_PACKAGE_PYTHON3=y` line
> predates P3.9 — the live defconfig also sets
> `BR2_PACKAGE_PYTHON3_{SSL,ZLIB,BZIP2,XZ,PYEXPAT,READLINE,CURSES}=y`
> (`configs/mister_de10nano_defconfig`), and `_SSL`/`_ZLIB` are **hard blockers**
> for Downloader_MiSTer (`docs/python-compat.md`), so do not paste this Python block
> without them. (2) The ~21 utility packages added by T3/T5 are documented in §4c above,
> not repeated here. §6 remains the P2.1 stock-parity paste list, not a defconfig mirror.
> See `docs/debug-tooling.md`; the DEBUG TOOLING block goes away as one unit when the
> investigations that justify it close, at which point the two agree again.
> (The field hard-hang half **closed 2026-07-21**; the RT-latency measurement
> is still outstanding, so the block stays for now.)

---

## Summary for the report

- **Buildroot ref this mapping was read from**: branch `2026.02.x` @
  `679b9ead7620bbf193620d1ebf56f53c1764d37a` = tag `2026.02.3`. **The image now ships
  2026.08** — see the note at the top of this document for what that does and does not
  change.
- **12/12 critical ABI-contract SONAMEs (PLAN §3) confirmed at the same major version**
  in Buildroot 2026.02.3, including the two PLAN flagged as highest-risk
  (`libbluetooth.so.3`, `libImlib2.so.1`) — cross-checked against current Arch/Debian
  packaging as an independent sanity check. **No project-threatening finding here.**
- **0 of 251 SONAMEs unmapped** — every one has a package, a toolchain/glibc
  attribution, or an explicit gap-with-disposition.
- **3 confirmed already-broken-in-stock dangling dependencies** (P0.3):
  `archivemount`'s `libarchive.so.13`+`libfuse.so.2`, and `libjack.so.0.0.28`'s
  `libdb-5.3.so`. All three: the *library* side generally does exist in Buildroot, but
  recommend dropping the *broken consumer* rather than reproducing it.
- **3 true gaps with zero Buildroot package**: `libhid`/`libhid-detach-device`,
  `libadplug`+`libbinio`/`adplay`. All three: obscure, unused by MiSTer, drop.
- **Top version-jump risks**: Samba 4.14→4.23 (config/behavior audit, owner P3.6),
  OpenSSH 8.6→10.2 combined with the pre-existing `PermitRootLogin yes` +
  fixed-default-password posture (owner P3.7, document don't silently fix), Python
  3.9→3.14 against `Downloader_MiSTer`'s own 3.9-pinned CI (owner P3.9, A6).