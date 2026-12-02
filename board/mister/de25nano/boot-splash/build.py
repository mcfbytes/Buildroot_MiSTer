#!/usr/bin/env python3
"""Build the DE25-Nano boot screen, boot-1920x1080.png.

U-Boot shows it on every boot after it loads the Menu core, until Main
takes the screen (docs/de25-uboot.md section 15). Same grid, palette and
mascot as the installer splash (../../de10nano/installer-splash), so the
two read as one family: 320x180 cells, scaled x6 to the fabric's fixed
1080p output. Needs ImageMagick 7 and DejaVu Sans Bold.
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "de10nano", "installer-splash"))
import build as s  # noqa: E402  (the installer splash's helpers and palette)


def main(out):
    tmp = os.path.join(HERE, "_t")
    os.makedirs(tmp, exist_ok=True)
    t = lambda n: os.path.join(tmp, n)
    W, H = s.W, 180

    cat_s = 32 * 3
    cat = t("cat.png")
    s.run(["magick", s.KUN, "-scale", f"{cat_s}x{cat_s}", f"PNG32:{cat}"])
    name = s.label(t("name.png"), "MiSTer", 200, 30, s.PINK)
    sub = s.label(t("sub.png"), "Starting up...", 200, 11, s.WHITE)
    cred = s.label(t("cred.png"), "MiSTer Kun by HeWhoisRed", 150, 10, s.DIM, "east")
    nw, nh = s.sz(name)
    sw, sh = s.sz(sub)
    cw, ch = s.sz(cred)

    block_h = cat_s + 6 + nh + 5 + sh
    cat_y = (H - block_h) // 2
    name_y = cat_y + cat_s + 6
    sub_y = name_y + nh + 5

    base = t("base.png")
    s.run(["magick", "-size", f"{W}x{H}", f"xc:{s.BG}", f"PNG32:{base}"])
    parts = [(cat, (W - cat_s) // 2, cat_y), (name, (W - nw) // 2, name_y),
             (sub, (W - sw) // 2, sub_y), (cred, 302 - cw, 167 - ch)]
    cmd = ["magick", base]
    for p, x, y in parts:
        cmd += ["(", p, ")", "-geometry", f"+{x}+{y}", "-composite"]
    cmd += ["-scale", "600%", "-alpha", "remove", "-alpha", "off",
            "-depth", "8", f"PNG32:{out}"]
    s.run(cmd)
    for f in os.listdir(tmp):
        os.remove(os.path.join(tmp, f))
    os.rmdir(tmp)


if __name__ == "__main__":
    main(os.path.join(HERE, "boot-1920x1080.png"))
