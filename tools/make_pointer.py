"""The Observer's finger pointer: a gloved hand that points where the mouse is, for a stream that does not show the
system's cursor (the user, 2026-11-19: "can you make an animated finger icon for my in-game mouse pointer? I need this
for streaming cuz I'm not streaming my mouse positions").

    python tools/make_pointer.py        (needs Pillow: the conda env "teardown")

Writes observer/images/aivobs_pointer.png / .tex (KTEX, tools/ktex.py) / .xml:
    aivptr_up.tex    128 x 128, the hand pointing, its fingertip at TIP (pixels from the top left)
    aivptr_down.tex  128 x 128, the hand pressing (the finger short, the hand nearer), the fingertip at the same spot
    aivptr_ring.tex  64 x 64, the ring that spreads from a click
TIP is also in observer/modmain.lua (PTR_TIP) - keep the two in step.
"""
import os
import sys

from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import ktex  # noqa: E402

N, S = 128, 4
TIP = (22, 14)                      # where the fingertip is in the finished 128 x 128 picture
TILT = 28                           # degrees the hand leans to the left
INK = (38, 26, 18, 255)
GLOVE = (250, 244, 228, 255)
SHADE = (214, 200, 172, 255)
CUFF = (176, 52, 44, 255)
CUFF_SHADE = (130, 34, 30, 255)


def hand(finger):
    """The hand pointing straight up, its fingertip at (53, 8) of a 128 box; `finger`: how long the finger shows.
    An INDEX finger, read at a glance (the first drawing had the finger in the middle of the fist and read as the
    other one - the user, 2026-11-19): the finger at the fist's edge, the three others folded as knuckles stepping
    down on its one side, and the thumb standing well out on the other."""
    im = Image.new("RGBA", (N * S, N * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    top = 8
    base = top + finger                 # where the finger meets the fist
    E = 3.5                             # the outline's width

    def rr(box, r, fill, grow=0.0):
        d.rounded_rectangle([(box[0] - grow) * S, (box[1] - grow) * S, (box[2] + grow) * S, (box[3] + grow) * S],
                            radius=(r + grow) * S, fill=fill)

    def capsule(a, b, w, fill, grow=0.0):
        r = (w / 2 + grow) * S
        d.line([(a[0] * S, a[1] * S), (b[0] * S, b[1] * S)], fill=fill, width=int(2 * r))
        for q in (a, b):
            d.ellipse([q[0] * S - r, q[1] * S - r, q[0] * S + r, q[1] * S + r], fill=fill)

    sleeve = ((53, base + 36, 88, base + 60), 5)
    fist = ((46, base + 2, 94, base + 42), 13)
    index = ((46, top, 60, base + 14), 7)
    knuckles = [((60, base - 8, 72, base + 16), 6), ((71, base - 4, 83, base + 16), 6), ((82, base + 1, 94, base + 16), 6)]
    thumb = ((52, base + 28), (29, base + 8), 13)
    # (the ink of everything first, so that no part's outline cuts into its neighbour)
    for box, r in [sleeve, fist, index] + knuckles:
        rr(box, r, INK, E)
    capsule(thumb[0], thumb[1], thumb[2], INK, E)
    rr(sleeve[0], sleeve[1], CUFF)
    rr((53, base + 52, 88, base + 60), 4, CUFF_SHADE)
    rr(fist[0], fist[1], GLOVE)
    for box, r in knuckles:
        rr(box, r, GLOVE)
    capsule(thumb[0], thumb[1], thumb[2], GLOVE)
    rr(index[0], index[1], GLOVE)
    # the folded fingers: the lines between them, and where they tuck under
    for x, y in ((60.5, base - 1), (71.5, base + 2), (82.5, base + 6)):
        d.line([(x * S, y * S), (x * S, (base + 17) * S)], fill=INK, width=int(2.4 * S))
    d.line([(62 * S, (base + 18) * S), (92 * S, (base + 18) * S)], fill=INK, width=int(2.2 * S))
    # a little shade under the fist and along the finger
    rr((52, base + 32, 90, base + 38), 3, SHADE)
    rr((56, top + 8, 58, base + 6), 1, SHADE)
    # the wrist's edge of the glove
    d.line([(53 * S, (base + 39) * S), (88 * S, (base + 39) * S)], fill=INK, width=int(2.6 * S))
    # lean it, about the fingertip, and put the fingertip at TIP
    tip = (53 * S, top * S)
    im = im.rotate(TILT, resample=Image.BICUBIC, center=tip, translate=(TIP[0] * S - tip[0], TIP[1] * S - tip[1]))
    return im.resize((N, N), Image.LANCZOS)


def ring():
    n = 64
    im = Image.new("RGBA", (n * S, n * S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = n * S // 2
    for r, w, col in ((29, 7, INK), (27.5, 4, (255, 250, 235, 255))):
        d.ellipse([c - r * S, c - r * S, c + r * S, c + r * S], outline=col, width=int(w * S))
    return im.resize((n, n), Image.LANCZOS)


def main():
    out = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "observer", "images")
    os.makedirs(out, exist_ok=True)
    sheet = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    els = []

    def put(name, im, x, y):
        sheet.paste(im, (x, y))
        w, h = im.size
        els.append('<Element name="%s.tex" u1="%.6f" u2="%.6f" v1="%.6f" v2="%.6f" />' % (
            name, x / 256, (x + w) / 256, 1 - (y + h) / 256, 1 - y / 256))
    put("aivptr_up", hand(46), 0, 0)
    put("aivptr_down", hand(32), 128, 0)
    put("aivptr_ring", ring(), 0, 128)
    png = os.path.join(out, "aivobs_pointer.png")
    sheet.save(png)
    ktex.write(png, os.path.join(out, "aivobs_pointer.tex"))
    with open(os.path.join(out, "aivobs_pointer.xml"), "w", encoding="utf-8", newline="\n") as f:
        f.write('<Atlas><Texture filename="aivobs_pointer.tex" /><Elements>' + "".join(els) + "</Elements></Atlas>\n")
    print(ktex.info(os.path.join(out, "aivobs_pointer.tex"))[1][0])


main()
