"""The Workshop page's pictures from the game's frames (tools/workshop/frames/*.jpg, taken by tools/devtest/shots.lua):
  screenshots/<n>_<name>.jpg   1920 x 1080: the frame without the window's title bar, cut to 16:9
  preview.png                  1024 x 1024: the camp fire at night, the mod's name over it
  icon_512.png                 the mod's icon, big (modicon.png is this at 128; tools/ktex.py makes modicon.tex/.xml)
    python tools/workshop/make_pictures.py        (from the mod's folder; Pillow)
"""
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
F = os.path.join(HERE, "frames")
TITLEBAR = 31
SHOTS = [("1_talk_a", "1_talk"), ("2_work_a", "2_work"), ("5_camp_a", "3_camp"), ("3_trap_a", "4_trap"),
         ("4_fight_a", "5_fight"), ("6_night_a", "6_night"), ("7_torch_a", "7_torches")]
IMPACT = r"C:\Windows\Fonts\impact.ttf"
BAHN = r"C:\Windows\Fonts\bahnschrift.ttf"


def frame(name):
    im = Image.open(os.path.join(F, name + ".jpg")).convert("RGB")
    return im.crop((0, TITLEBAR, im.width, im.height))


def screenshots():
    os.makedirs(os.path.join(HERE, "screenshots"), exist_ok=True)
    for src, dst in SHOTS:
        im = frame(src)
        w = int(im.height * 16 / 9)
        x = (im.width - w) // 2
        im.crop((x, 0, x + w, im.height)).resize((1920, 1080), Image.LANCZOS).save(
            os.path.join(HERE, "screenshots", dst + ".jpg"), quality=92)


def outlined(d, xy, text, font, fill, ink=(18, 12, 8), width=6, anchor="mm"):
    d.text(xy, text, font=font, fill=fill, anchor=anchor, stroke_width=width, stroke_fill=ink)


def preview():
    im = frame("6_night_p")      # (an earlier take of the same scene, on brighter ground)
    # (the fire and the four round it: a square of the frame, clear of the game's own bars)
    box = (470, 178, 1670, im.height)       # (below the lines of speech and the name tags)
    sq = im.crop(box).resize((1024, 1024), Image.LANCZOS)
    # (a dark band at the top and the bottom, for the words)
    shade = Image.new("L", (1024, 1024), 0)
    d = ImageDraw.Draw(shade)
    for y in range(1024):
        a = 0
        if y < 400: a = 255 if y < 262 else int(255 * (1 - (y - 262) / 138) ** 1.2)
        if y > 820: a = min(255, int(300 * ((y - 820) / 204) ** 1.1))
        d.line([(0, y), (1024, y)], fill=a)
    sq.paste(Image.new("RGB", (1024, 1024), (8, 10, 16)), (0, 0), shade)
    d = ImageDraw.Draw(sq)
    outlined(d, (512, 92), "AI VILLAGERS", ImageFont.truetype(IMPACT, 150), (255, 214, 120), width=8)
    outlined(d, (512, 200), "SURVIVORS WITH MINDS OF THEIR OWN", ImageFont.truetype(BAHN, 44), (240, 236, 224), width=4)
    chips = ["THEY DECIDE", "THEY TALK", "THEY SURVIVE... OR NOT"]
    f = ImageFont.truetype(BAHN, 34)
    widths = [d.textlength(c, font=f) + 44 for c in chips]
    x = (1024 - sum(widths) - 20 * (len(chips) - 1)) / 2
    for c, w in zip(chips, widths):
        d.rounded_rectangle((x, 925, x + w, 985), 14, fill=(24, 18, 12), outline=(255, 214, 120), width=3)
        d.text((x + w / 2, 955), c, font=f, fill=(255, 232, 170), anchor="mm")
        x += w + 20
    sq.save(os.path.join(HERE, "preview.png"))


def icon():
    im = frame("6_night_p")      # (an earlier take of the same scene, on brighter ground)
    box = (500, 400, 1400, 1300)            # (the fire, Wendy and Wickerbottom's faces by it)
    S = 512
    art = im.crop(box).resize((S, S), Image.LANCZOS)
    out = Image.new("RGB", (S, S), (22, 15, 10))
    edge = 34
    out.paste(art.resize((S - 2 * edge, S - 2 * edge), Image.LANCZOS), (edge, edge))
    d = ImageDraw.Draw(out)
    # (a thin dark wooden frame, as the user's other Don't Starve Together mods' icons have)
    d.rectangle((0, 0, S - 1, S - 1), outline=(22, 15, 10), width=9)
    d.rectangle((9, 9, S - 10, S - 10), outline=(118, 82, 50), width=19)
    d.rectangle((28, 28, S - 29, S - 29), outline=(22, 15, 10), width=6)
    out.save(os.path.join(HERE, "icon_512.png"))
    out.resize((128, 128), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.dirname(HERE)), "modicon.png"))


if __name__ == "__main__":
    screenshots(); preview(); icon()
    print("done")
