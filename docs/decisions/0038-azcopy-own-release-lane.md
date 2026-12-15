# ADR 0038 — azcopy gets its own release lane

**Status:** Proposed (2026-12-15, at the owner's direction: azcopy moves "onto its own separate
build and release process", reusing Buildroot's cached host tools, so it is no longer rebuilt
and re-released with every DE10-Nano release).
**Amends:** the `build-azcopy` job of `release.yml`, described in
[`docs/ci.md#azcopy-release-asset`](../ci.md#azcopy-release-asset) before this ADR.
**Mechanics:** [`docs/ci.md#azcopy-release-lane`](../ci.md#azcopy-release-lane);
the package itself: [`docs/azcopy.md`](../azcopy.md).

## 1. Context

`azcopy` is packaged but not in the image (39 MiB, `docs/azcopy.md` §1). It shipped as a
static `azcopy-<version>-armv7.xz` asset on every DE10 release, built by a `build-azcopy` job
inside `release.yml`. That job:

- rebuilt an unchanged binary on every tag, and re-published it under every release;
- restored no toolchain cache, so it built the whole ARMv7 cross toolchain from source each
  time (its `timeout-minutes: 60` was mostly gcc), on top of host-go;
- tied an azcopy bump to the DE10 release cadence: a new AzCopy reached users only when the
  next image release was cut, and a broken azcopy build blocked the image release
  (`publish` had `needs: [build, build-azcopy]`).

## 2. Decision

1. **A separate workflow, `azcopy-release.yml`**, runs on `workflow_dispatch` and on pushes to
   master that touch `package/azcopy/**` (or the workflow itself). No schedule and no PR
   trigger: PRs keep only `lint.yml`'s cheap `azcopy version/hash pin consistency` gate.
2. **It publishes only when the inputs changed.** A `plan` job fingerprints the inputs
   (`azcopy.mk` and `azcopy.hash` without comments, the patches, the Buildroot pin, and the
   lane's `AZCOPY_LANE_GEN`) and compares it with the fingerprint recorded in the newest
   `azcopy-v<version>-<n>` release. Same fingerprint: the run stops after ~10 s. `force` on a
   dispatch overrides.
3. **Its own tags: `azcopy-v<version>-<n>`**, `n` from 1, never reused. A rebuild of the same
   AzCopy version (a patch, a Buildroot/Go bump) takes the next `n`. The release is a non-draft
   **pre-release, never marked latest** (the DE25 lane's shape), so it can never displace a
   DE10 release on the repository's "latest" and `publish-db.yml` (which acts only on `v*`)
   never sees it. Assets: `azcopy-<version>-armv7.xz`, its `.sha256`, AzCopy's `LICENSE` and
   `NOTICE.txt`, plus a provenance attestation for the `.xz`.
4. **It reuses master's DE10 caches, read-only.** It restores the same `buildroot-tarball-*`,
   `br-dl-*` and `br-host-*` entries `buildroot-build` saves, computing `BR_HOST_KEY` with the
   same script (`scripts/ci-br-host-key.sh`, which the action now calls too). It never saves a
   cache: an azcopy-shaped `output/host` saved under the image's key would hand every later
   image build a host tree missing its own host packages.
5. **`release.yml` stops building azcopy.** Its `publish` needs only `build`, and its release
   notes point at the azcopy releases instead of describing an attached asset. Nothing else in
   the DE10 release changes; no installer, `db.json` or script consumed the asset.

## 3. Consequences

- An azcopy bump that merges to master is published within ~20 minutes, independent of the
  image release.
- The DE10 release loses one runner and one failure mode.
- **Not reused:** host-go. The image selects no Go package, so `host-go` and its bootstrap
  chain are not in `br-host-*`; the lane builds them every run (about 4 of the 6 minutes a
  warm local `make azcopy` took, `docs/ci.md#azcopy-release-lane`). glibc and the kernel
  headers are target packages, outside the `output/build/host-*` glob, so they are rebuilt
  into the restored staging tree too. Both are minutes, not the ~45-minute toolchain.
- The binary grew with 10.34.2: 48,253,532 bytes stripped and static (10.32.7: 40,944,380),
  10,364,732 bytes as `.xz` (was ~8.3 MiB). `docs/azcopy.md` §1.
- A cold `br-host-*` (a toolchain-changing Buildroot bump not yet built on master) makes the
  lane build the toolchain itself and warn; it still saves nothing.
- The first run after this ADR merges publishes `azcopy-v10.34.2-1`. Older DE10 releases keep
  their attached `azcopy-*-armv7.xz` assets; nothing deletes them.
