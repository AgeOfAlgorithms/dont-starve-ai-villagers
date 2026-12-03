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
# (the words on the previews: IM Fell English, an old book's print - fonts/, SIL Open Font License. The user,
#  2026-12-03, of the yellow Impact title with boxed chips before it: "it looks too AI-coded")
TITLE = os.path.join(HERE, "fonts", "IMFeENsc28P.ttf")
ITALIC = os.path.join(HERE, "fonts", "IMFeENit28P.ttf")
BONE, GREY, INK = (232, 222, 198), (200, 192, 176), (10, 8, 8)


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


def shaded(sq, bottom=None):
    """a dark band at the top and the bottom of a 1024 square, for the words"""
    shade = Image.new("L", (1024, 1024), 0)
    d = ImageDraw.Draw(shade)
    for y in range(1024):
        a = 0
        if y < 400: a = 255 if y < 262 else int(255 * (1 - (y - 262) / 138) ** 1.2)
        if y > 820: a = min(255, int(300 * ((y - 820) / 204) ** 1.1))
        if bottom and y > bottom - 70: a = max(a, min(255, int(255 * (y - bottom + 70) / 70)))
        d.line([(0, y), (1024, y)], fill=a)
    sq.paste(Image.new("RGB", (1024, 1024), (8, 10, 16)), (0, 0), shade)


def words(sq, title, size, sub, bottom):
    d = ImageDraw.Draw(sq)
    d.text((512, 100), title, font=ImageFont.truetype(TITLE, size), fill=BONE, anchor="mm", stroke_width=4, stroke_fill=INK)
    d.text((512, 205), sub, font=ImageFont.truetype(ITALIC, 50), fill=GREY, anchor="mm", stroke_width=3, stroke_fill=INK)
    d.text((512, 958), bottom, font=ImageFont.truetype(ITALIC, 44), fill=BONE, anchor="mm", stroke_width=3, stroke_fill=INK)


def preview():
    im = frame("6_night_p")      # (an earlier take of the same scene, on brighter ground)
    # (the fire and the four round it: a square of the frame, clear of the game's own bars)
    box = (470, 178, 1670, im.height)       # (below the lines of speech and the name tags)
    sq = im.crop(box).resize((1024, 1024), Image.LANCZOS)
    shaded(sq)
    words(sq, "AI Villagers", 138, "survivors with minds of their own", "They decide.  They talk.  They survive... or not.")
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


# ---------------------------------------------------------------- the Observer's page (tools/workshop/observer/)
OBS = os.path.join(HERE, "observer")
OBS_SHOTS = [("follow_b", "1_follow"), ("journal", "2_journal"), ("far_b", "3_far"), ("map", "4_map"), ("sign", "5_sign"),
             ("night_a", "6_night")]


def oframe(name):
    im = Image.open(os.path.join(OBS, "frames", name + ".jpg")).convert("RGB")
    return im.crop((1, TITLEBAR, 1921, TITLEBAR + 1080))        # (a 1920 x 1080 window: tools/devtest/winsize.py)


def observer():
    os.makedirs(os.path.join(OBS, "screenshots"), exist_ok=True)
    for src, dst in OBS_SHOTS:
        im = oframe(src)
        if src == "map":            # (without the top strip: a hosted test world says "The game is auto-paused." there)
            im = im.crop((89, 100, 1831, 1080)).resize((1920, 1080), Image.LANCZOS)
        im.save(os.path.join(OBS, "screenshots", dst + ".jpg"), quality=92)
    # the preview: the camp at night seen through, with the watched villager's mind on the left as the mod shows it
    im = oframe("night_a")
    sq = im.crop((0, 0, 1080, 1080)).resize((1024, 1024), Image.LANCZOS)
    shaded(sq, bottom=870)          # (the pack's icons are under the bottom line: a full band there)
    words(sq, "AI Villagers", 104, "Observer", "Follow any villager.  See what they think.")
    sq.save(os.path.join(OBS, "preview.png"))
    # the icon: an eye, drawn, on a plain night blue - in the same wooden frame as the mod's own
    S, edge = 512, 34
    art = im.crop((560, 420, 1180, 1040)).resize((S - 2 * edge, S - 2 * edge), Image.LANCZOS)
    art = Image.new("RGB", art.size, (26, 30, 38))      # (plain: the eye over the scene read as clutter)
    out = Image.new("RGB", (S, S), (22, 15, 10))
    out.paste(art, (edge, edge))
    k = 4                                           # (drawn large and made smaller: smooth edges)
    lay = Image.new("RGBA", (S * k, S * k), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    cx, cy, w, h = S * k // 2, S * k // 2 + 28 * k, 165 * k, 92 * k
    import math
    top = [(cx - w + 2 * w * i / 60, cy - h * math.sin(math.pi * i / 60) ** 0.85) for i in range(61)]
    bot = [(cx + w - 2 * w * i / 60, cy + h * 0.8 * math.sin(math.pi * i / 60) ** 0.85) for i in range(61)]
    d.polygon(top + bot, fill=BONE + (255,))
    d.line(top + bot + top[:1], fill=INK + (255,), width=11 * k, joint="curve")
    r = 62 * k
    d.ellipse((cx - r, cy - r - 4 * k, cx + r, cy + r - 4 * k), fill=(70, 78, 86, 255), outline=INK + (255,), width=9 * k)
    r = 26 * k
    d.ellipse((cx - r, cy - r - 4 * k, cx + r, cy + r - 4 * k), fill=INK + (255,))
    for a in (-52, -28, 0, 28, 52):                 # (the lashes, as rays over it)
        ax, ay = math.sin(math.radians(a)), -math.cos(math.radians(a))
        d.line((cx + ax * 150 * k, cy + 10 * k + ay * 125 * k, cx + ax * 190 * k, cy + 10 * k + ay * 175 * k), fill=BONE + (255,), width=10 * k)
    lay = lay.resize((S, S), Image.LANCZOS)
    out.paste(lay, (0, 0), lay)
    d = ImageDraw.Draw(out)
    d.rectangle((0, 0, S - 1, S - 1), outline=(22, 15, 10), width=9)
    d.rectangle((9, 9, S - 10, S - 10), outline=(118, 82, 50), width=19)
    d.rectangle((28, 28, S - 29, S - 29), outline=(22, 15, 10), width=6)
    out.save(os.path.join(OBS, "icon_512.png"))
    out.resize((128, 128), Image.LANCZOS).save(os.path.join(os.path.dirname(os.path.dirname(HERE)), "observer", "modicon.png"))


if __name__ == "__main__":
    screenshots(); preview(); icon(); observer()
    print("done")
