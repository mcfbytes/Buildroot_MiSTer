# DE25-Nano base design — retired

**History. Retired 2026-12-02; nothing here is current except the links.** For what the board boots
today, read [`de25-boot-guide.md`](de25-boot-guide.md). This repo no longer holds FPGA sources.
`fpga/de25-base/` (our HDMI and scan-out RTL, its Icarus testbenches, and the Quartus container
tooling) was removed after `1487d75`; `git show 1487d75:fpga/de25-base/...` recovers any file, and
this page's full text is `git show 1487d75:docs/de25-base-image.md`.

**Why.** The base design existed to give the board a phase-1 image of our own with a picture
before Linux. Both jobs went elsewhere:

- **The phase-1 image** is Altera's stock 26.3 `ghrd.hps.jic`, written unmodified by the
  first-boot QSPI update ([ADR 0035](decisions/0035-de25-own-qspi-image-first-boot-flash.md)).
  Its HPS IO hash, `DF9589F2…`, defines candidate base generation 1
  ([ADR 0036](decisions/0036-de25-scope-and-base-generations.md) D3).
- **The picture** comes from the Menu core: U-Boot loads it on every boot and points its
  scan-out block at a splash ([`de25-uboot.md`](de25-uboot.md) §15). The Menu core is built in
  its own repository, against generation 1.

**What carried over.**

- The scan-out block's register map and its rules for software, the one video contract every
  bitstream with video follows: [`de25-fabric-interface.md`](de25-fabric-interface.md) §6.
- Which Quartus, the licences, the containers and hash test 1:
  [`de25-quartus.md`](de25-quartus.md).
- The HDL itself belongs with the shell and the core template, in their own repositories (ADR 0036
  D2, as amended). [`de25-framework-docs.md`](de25-framework-docs.md) lists where they and their
  documents are.
