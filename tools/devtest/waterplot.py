"""Draws what tools/devtest/roundwater.lua printed: for each pair of spots, the ground round it (land, water), the
start and the goal, and the line Wolfgang walked in every trial; and prints the table of trials.

    python tools/devtest/waterplot.py <run.txt of the run> <folder for the pictures>

One picture per pair (<folder>/<pair>.png), one panel per trial: green = done, red = not done, grey = explore (which
has no goal to reach) and the trials where there is no way. Pillow only.
"""
import os
import re
import sys
from PIL import Image, ImageDraw, ImageFont

CELL = 9            # pixels a tile (4 m)
N = 61              # tiles a side
LAND, WATER = (196, 176, 122), (52, 86, 120)


def parse(path):
    maps, rows, tracks, trials, order = {}, {}, {}, [], []
    for line in open(path, encoding="utf-8", errors="replace"):
        m = re.search(r"\[PCTEST\] (.*)", line)
        if not m:
            continue
        text = m.group(1).rstrip()
        f = text.split()
        if f[0] == "MAP":
            maps[f[1]] = [float(v) for v in f[2:8]] + [" ".join(f[8:11])]
            order.append(f[1])
        elif f[0] == "ROW":
            rows.setdefault(f[1], {})[int(f[2])] = f[3]
        elif f[0] == "P":
            tracks.setdefault((f[1], f[2]), []).append((float(f[4]), float(f[5])))
        elif f[0] == "TRIAL":
            t = re.match(r"TRIAL (\S+) (\S+) (DONE|NOT DONE|not done \(no way\)|ended) (.*)", text)
            trials.append(t.groups())
    return maps, rows, tracks, trials, order


def panel(mp, rows, track, title, colour):
    mx, mz, ax, az, bx, bz = mp[:6]
    im = Image.new("RGB", (N * CELL, N * CELL + 22), (24, 24, 28))
    d = ImageDraw.Draw(im)
    for j in range(-30, 31):
        row = rows.get(j, "")
        for i in range(-30, 31):
            c = LAND if (i + 30 < len(row) and row[i + 30] == "#") else WATER
            d.rectangle(((i + 30) * CELL, (j + 30) * CELL + 22, (i + 31) * CELL - 1, (j + 31) * CELL + 21), fill=c)

    def xy(x, z):
        return ((x - mx) / 4 + 30.5) * CELL, ((z - mz) / 4 + 30.5) * CELL + 22
    if len(track) > 1:
        d.line([xy(x, z) for x, z in track], fill=colour, width=3)
        for x, z in track[::4]:
            px, py = xy(x, z)
            d.ellipse((px - 2, py - 2, px + 2, py + 2), fill=(20, 20, 20))
    for (x, z), col in (((ax, az), (255, 255, 255)), ((bx, bz), (255, 220, 40))):
        px, py = xy(x, z)
        d.ellipse((px - 6, py - 6, px + 6, py + 6), fill=col, outline=(0, 0, 0), width=2)
    if track:
        px, py = xy(*track[-1])
        d.rectangle((px - 5, py - 5, px + 5, py + 5), outline=(0, 0, 0), fill=colour, width=2)
    try:
        font = ImageFont.truetype(r"C:\Windows\Fonts\arial.ttf", 15)
    except OSError:
        font = ImageFont.load_default()
    d.text((4, 2), title, fill=(240, 240, 240), font=font)
    return im


def main(run, folder):
    os.makedirs(folder, exist_ok=True)
    maps, rows, tracks, trials, order = parse(run)
    for tag in order:
        mine = [t for t in trials if t[0] == tag]
        panels = []
        for _, name, result, rest in mine:
            colour = (40, 170, 60) if result == "DONE" else (200, 50, 40) if result == "NOT DONE" else (150, 150, 150)
            secs = rest.split(",")[0] if rest else ""
            panels.append(panel(maps[tag], rows[tag], tracks.get((tag, name), []), f"{tag} {name}: {result}, {secs}", colour))
        if not panels:
            continue
        cols = 3
        w, h = panels[0].size
        sheet = Image.new("RGB", (cols * w + (cols - 1) * 6, ((len(panels) + cols - 1) // cols) * (h + 6)), (10, 10, 12))
        for k, p in enumerate(panels):
            sheet.paste(p, ((k % cols) * (w + 6), (k // cols) * (h + 6)))
        sheet.save(os.path.join(folder, tag + ".png"))
        line, foot, water = maps[tag][6].split()
        print(f"{tag}: line {line} m with {water} m of water on it, way round reckoned {foot} m -> {tag}.png")
    done = sum(1 for t in trials if t[2] == "DONE")
    failed = sum(1 for t in trials if t[2] == "NOT DONE")
    print(f"{len(trials)} trials: {done} done, {failed} NOT DONE, {len(trials) - done - failed} without a goal to reach (explore, no way)")
    for tag, name, result, rest in trials:
        print(f"  {tag:6} {name:8} {result:18} {rest[:150]}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
