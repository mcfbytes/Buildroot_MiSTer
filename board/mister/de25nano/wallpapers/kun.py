# Generates de25-kun.png: MiSTer Kun (by HeWhoisRed, a gift to the MiSTer community) on a night stage.
# Needs inkscape; Kun's paths come from art-src/upstream (hash-checked by art-src/gen.py's rule).
import hashlib, os, random, re, subprocess
HERE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(HERE, "..", "..", "..", "..", "art-src", "upstream", "mister_kun_fullcolor.svg")
raw = open(SRC, "rb").read()
assert hashlib.sha256(raw).hexdigest() == "03a820c50a06fb7cb477bcd3004f3146e638f629503539128c357e13ff68bd80"
kun = "".join(p for p in re.findall(r'<path [^>]*/>', raw.decode()) if 'm-81.806' not in p)
W, H = 1920, 1080
rnd = random.Random(25)
stars = "".join(f'<rect x="{rnd.randrange(W)}" y="{rnd.randrange(int(H*0.6))}" width="{s}" height="{s}" fill="#{c}" opacity="{rnd.uniform(0.4,1):.2f}"/>'
                for s, c in ((rnd.choice((2, 2, 3, 4)), rnd.choice(("ffffff", "ffffff", "ffd9f0", "bfe8ff"))) for _ in range(220)))
floor = "".join(f'<line x1="0" y1="{y:.1f}" x2="{W}" y2="{y:.1f}" stroke="#e88cb8" stroke-width="{1+i/14:.1f}" opacity="{0.15+0.5*i/24:.2f}"/>'
                for i, y in ((i, 820 + 260*(i/24)**2) for i in range(1, 25)))
floor += "".join(f'<line x1="{960+k*12}" y1="820" x2="{960+k*170}" y2="{H}" stroke="#5fd0ff" stroke-width="1.5" opacity="0.35"/>' for k in range(-14, 15))
svg = f'''<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{H}" viewBox="0 0 {W} {H}">
<defs>
 <linearGradient id="sky" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#0b0820"/><stop offset="0.65" stop-color="#2a1650"/><stop offset="0.76" stop-color="#6a2a70"/></linearGradient>
 <radialGradient id="glow" cx="0.5" cy="0.5" r="0.5"><stop offset="0" stop-color="#e88cb8" stop-opacity="0.55"/><stop offset="1" stop-color="#e88cb8" stop-opacity="0"/></radialGradient>
 <radialGradient id="vig" cx="0.5" cy="0.5" r="0.75"><stop offset="0.6" stop-color="#000" stop-opacity="0"/><stop offset="1" stop-color="#000" stop-opacity="0.55"/></radialGradient>
</defs>
<rect width="{W}" height="{H}" fill="url(#sky)"/>{stars}
<rect y="820" width="{W}" height="{H-820}" fill="#0d0718"/>{floor}
<line x1="0" y1="820" x2="{W}" y2="820" stroke="#ff9ad5" stroke-width="3"/>
<ellipse cx="1560" cy="640" rx="420" ry="420" fill="url(#glow)"/>
<ellipse cx="1560" cy="1000" rx="260" ry="34" fill="#000" opacity="0.45"/>
<g transform="translate(1290 470) scale(0.54)">{kun}</g>
<rect width="{W}" height="{H}" fill="url(#vig)"/>
<text x="48" y="1042" font-family="DejaVu Sans Mono" font-weight="bold" font-size="30" fill="#ff9ad5">MiSTer DE25-Nano</text>
<text x="1872" y="1050" text-anchor="end" font-family="DejaVu Sans" font-size="16" fill="#b9a6d6" opacity="0.8">MiSTer Kun by HeWhoisRed</text>
</svg>'''
tmp = os.path.join(HERE, "kun.tmp.svg")
open(tmp, "w").write(svg)
subprocess.run(["inkscape", tmp, "--export-type=png", f"--export-filename={os.path.join(HERE, 'de25-kun.png')}",
                f"--export-width={W}", f"--export-height={H}", "--export-background-opacity=1"], check=True, capture_output=True)
os.remove(tmp)
from PIL import Image  # RGB, like the other wallpapers
png = os.path.join(HERE, "de25-kun.png")
Image.open(png).convert("RGB").save(png, optimize=True)
