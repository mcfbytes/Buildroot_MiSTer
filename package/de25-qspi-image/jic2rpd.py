#!/usr/bin/env python3
"""Altera .jic -> the raw bytes the QSPI flash holds, cross-checked against the .rbf.

Usage: jic2rpd.py IMAGE.jic PHASE1.rbf HPS_IO_HASH OUT.rpd   (docs/de25-uboot.md §14)
"""
import struct
import sys

FLASH = 0x1000000
DATA_TYPE = 0x1C          # the record holding the flash image: 12-byte sub-header, then 16 MiB
CMF_END = 0x6A000         # the .rbf's CMF section ends here
CMF_COPIES = (0x0, 0x80000, 0x100000, 0x180000)   # the SDM firmware, four times
HPIO_AT = 0x200000        # where the flash holds the .rbf's HPIO + HPS sections
HASH_AT = HPIO_AT + 0x348
IO_MAGIC = 0x97566593


def fail(msg):
    sys.exit(f"jic2rpd: {msg}")


def records(jic):
    if jic[:4] != b"JIC\0":
        fail("not a .jic (no JIC magic)")
    off = 12
    while off + 6 <= len(jic):
        kind, length = struct.unpack_from("<HI", jic, off)
        yield kind, jic[off + 6:off + 6 + length]
        off += 6 + length
    if off != len(jic):
        fail(f"records end at {off:#x}, file at {len(jic):#x}")


def main():
    if len(sys.argv) != 5:
        fail(__doc__.strip().splitlines()[2])
    jic_path, rbf_path, want_hash, out_path = sys.argv[1:]
    with open(jic_path, "rb") as f:
        jic = f.read()
    with open(rbf_path, "rb") as f:
        rbf = f.read()

    recs = dict(records(jic))
    if recs.get(0x1B, b"").rstrip(b"\0") != b"MT25QU128":
        fail(f"flash device is {recs.get(0x1B)!r}, not MT25QU128")
    data = recs.get(DATA_TYPE)
    if data is None or len(data) != 12 + FLASH:
        fail("no 16 MiB flash-image record")

    # A .jic stores each byte bit-reversed; the flash holds them plain.
    rev = bytes(int(f"{b:08b}"[::-1], 2) for b in range(256))
    flash = data[12:].translate(rev)

    tail = len(rbf) - CMF_END
    expect = bytearray(b"\xff" * FLASH)
    for at in CMF_COPIES:
        expect[at:at + CMF_END] = rbf[:CMF_END]
    expect[HPIO_AT:HPIO_AT + tail] = rbf[CMF_END:]
    if flash != expect:
        bad = next(i for i in range(FLASH) if flash[i] != expect[i])
        fail(f"flash differs from the .rbf layout (4 CMF copies + HPIO at {HPIO_AT:#x}) at {bad:#x}")
    if struct.unpack_from("<I", flash, HPIO_AT)[0] != IO_MAGIC or flash[HPIO_AT + 12:HPIO_AT + 16] != b"HPIO":
        fail(f"no HPIO section at {HPIO_AT:#x}")
    got = flash[HASH_AT:HASH_AT + 32].hex().upper()
    if got != want_hash.upper():
        fail(f"HPS IO hash {got}, expected {want_hash}")

    # Up to the last data byte, word-aligned: U-Boot erases the whole flash before writing.
    end = (len(flash.rstrip(b"\xff")) + 3) & ~3
    with open(out_path, "wb") as f:
        f.write(flash[:end])
    print(f"jic2rpd: {out_path}: {end} bytes, HPS IO hash {got[:8]}…{got[-4:]}")


if __name__ == "__main__":
    main()
