"""The Observer's map pins: one teardrop pin per colour, for the places each villager remembers (the user, 2026-11-17:
"places remembered should show on the map with different colored markers for each villager").

    python tools/make_pins.py        (needs Pillow: the conda env "teardown")

Writes observer/images/aivobs_pins.png / .tex (KTEX, tools/ktex.py) / .xml: aivpin_1.tex .. aivpin_12.tex, 64 x 64
each. The colours and their names are also in observer/modmain.lua (PINS) - keep the two in step.
"""
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ktex  # noqa: E402

COLOURS = [("red", (228, 60, 50)), ("orange", (245, 140, 30)), ("yellow", (250, 215, 50)), ("lime", (150, 215, 50)),
           ("green", (40, 160, 70)), ("teal", (40, 190, 180)), ("sky", (90, 170, 250)), ("blue", (50, 90, 220)),
           ("purple", (150, 80, 220)), ("pink", (250, 120, 190)), ("white", (240, 240, 235)), ("grey", (160, 165, 170))]
N, S = 64, 4


def pin(rgb):
    im = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx, cy, r = N * S // 2, 24 * S, 18 * S
    tip = (cx, 60 * S)
    ink = (30, 22, 16, 255)

    def shape(grow, fill):
        rr = r + grow
        d.polygon([(cx - rr * 0.80, cy + rr * 0.60), (cx + rr * 0.80, cy + rr * 0.60), (tip[0], tip[1] + grow * 1.6)], fill=fill)
        d.ellipse([cx - rr, cy - rr, cx + rr, cy + rr], fill=fill)
    shape(3 * S, ink)
    shape(0, rgb + (255,))
    d.ellipse([cx - 7 * S, cy - 7 * S, cx + 7 * S, cy + 7 * S], fill=ink)
    return im.resize((N, N), Image.LANCZOS)


def main():
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "observer", "images")
    os.makedirs(out, exist_ok=True)
    sheet = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    els = []
    for i, (_, rgb) in enumerate(COLOURS):
        col, row = i % 4, i // 4
        sheet.paste(pin(rgb), (col * N, row * N))
        u1, u2 = col * N / 256, (col + 1) * N / 256
        v2, v1 = 1 - row * N / 256, 1 - (row + 1) * N / 256
        els.append('<Element name="aivpin_%d.tex" u1="%.6f" u2="%.6f" v1="%.6f" v2="%.6f" />' % (i + 1, u1, u2, v1, v2))
    png = os.path.join(out, "aivobs_pins.png")
    sheet.save(png)
    ktex.write(png, os.path.join(out, "aivobs_pins.tex"))
    with open(os.path.join(out, "aivobs_pins.xml"), "w", encoding="utf-8", newline="\n") as f:
        f.write('<Atlas><Texture filename="aivobs_pins.tex" /><Elements>' + "".join(els) + "</Elements></Atlas>\n")
    print(ktex.info(os.path.join(out, "aivobs_pins.tex"))[1][0])


main()
