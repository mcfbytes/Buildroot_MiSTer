#!/usr/bin/env python3
"""Check a DE25 core.rbf against its manifest and the generation's HPS IO hash.

Usage: check-core.py CORE.rbf MANIFEST.json HPS_IO_HASH   (docs/de25-quartus.md §6)
"""
import hashlib
import json
import struct
import sys


def fail(msg):
    sys.exit(f"check-core: {msg}")


def main():
    if len(sys.argv) != 4:
        fail(__doc__.strip().splitlines()[2])
    rbf_path, json_path, want = sys.argv[1:]
    with open(rbf_path, "rb") as f:
        rbf = f.read()
    with open(json_path) as f:
        man = json.load(f)
    gen = man.get("base_generation", {})
    if hashlib.sha256(rbf).hexdigest() != man.get("rbf_sha256"):
        fail("rbf_sha256 in the manifest does not match the core")
    # The HPIO section's start is the word at 0x408; the hash sits 0x374 into it.
    off = struct.unpack_from("<I", rbf, 0x408)[0] + 0x374
    if off != gen.get("hps_io_hash_offset"):
        fail(f"hash offset {off:#x} differs from the manifest's {gen.get('hps_io_hash_offset')!r}")
    got = rbf[off:off + 32].hex().upper()
    if got != want.upper() or got != str(gen.get("hps_io_hash", "")).upper():
        fail(f"HPS IO hash {got}; flash image {want.upper()}; manifest {gen.get('hps_io_hash')}")
    print(f"check-core: {rbf_path}: HPS IO hash {got[:8]}…{got[-4:]} at {off:#x}, matches the flash image")


if __name__ == "__main__":
    main()
