"""Builds the slyshayne.p3p pack's battle pages' art from the game's PSP_GAME/USRDIR/umd0.cpk:

    python -I gungnir/tools/p3p_battle.py gungnir/packs/slyshayne.p3p/assets/game umd0.cpk

The pages copy the camp menu's detail pages (gungnir/notes/p3p-menu-design.md); their art is the camp menu's own
sprite, data/init_free.bin's init/camp.bin, c_main_01.spr.

- bt_title_<word>.png: the pages' titles in the camp menu's heavy italic, white (tinted when drawn), HEIGHT px
  tall. PERSONA is the game's own; the others are spelt from letters cut out of its titles (there's no B F G H J
  Q V W X Z among them). TARTARUS is the Tartarus screen's.
- bt_floor_f.png: the F after the Tartarus screen's floor number (bt_res_d's digits), typeset as they are.
- bt_arrow_l.png, bt_arrow_r.png: the header's outlined arrows, white.
- bt_aff_<k>.png: the affinities' icons (Sl St Pi Fi Ic El Wi Li Da), white, rebuilt smooth as the titles are.
- pf_<id>.png: each Persona's whole picture from data/camp/persona/pst_<id>.tmx, as the Persona page shows it,
  trimmed and set square with its feet on the bottom edge, so it can stand on the screen's.
- bt_hero_<1|99>.png: the protagonists' camp pictures (data/init_2.bin and init_2F.bin, camp/bustup/c_chaNNa.tmx),
  as a flat white silhouette (tinted when drawn), trimmed and set square with the head at the top.
- bt_bg_<g>.png, bt_band_<g>.png: the pages' background and band, him 0 and her 1. The camp menu has a layer
  over them and the art, strongest towards the bottom right, which adds its light. The pack can't add light, so
  it's added to them here, and to copies of the art: pf_<id>_<g>.png (the Persona), pf_<id>_c<g>.png (its light
  copy) and bt_hero_<1|99>_<g>.png (the silhouette), each for where the manifest draws it.
- bt_res_<word>.png and bt_font_r<name>.png/.json: the RESULT screen's words, star and italic digits
  (data/battle/result/result_s.bin), for the RESULTS page; the words white, the digits in their colours.
- bt_font_<role><0|1>.png and .json: the pack's body font (font_home_white, from p3p_home.py, which has to have
  run first) in the pages' text colours, him 0 and her 1 (FONTS).

The sprites are tiny (PERSONA is 24 px tall), so the titles are rebuilt at CUT_H px: blown up, smoothed over
about a source pixel and cut back to a hard edge, which turns the pixel steps into curves. Needs Pillow.
"""
import json
import os
import re
import struct
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import p3p_home as H
import p3p_tartarus as T

HEIGHT = 86        # the titles' ink, top to bottom, on the 1080 px screen (the game's PERSONA is about 750 wide)
ARROW = 62         # the arrows' height
SLANT = 0.33       # the titles' italic: x shift per px of height
CUT_H = 320        # letters are cut and cleaned this tall
PAGES = ["ANALYSIS", "PERSONA", "PARTY"]
# The big titles, by sprite index, and the letters they spell.
WORDS = {204: "PERSONA", 9: "MAIN", 275: "ITEM", 297: "SKILL", 317: "SYSTEM", 302: "STATUS", 406: "CALENDAR",
         520: "ADVANTAGE!!"}
# Where each letter is cut from: (title sprite, the letter's place in it); checked by eye.
LETTERS = {"P": (204, 0), "E": (204, 1), "R": (204, 2), "S": (204, 3), "O": (204, 4), "N": (204, 5), "A": (204, 6),
           "M": (9, 0), "I": (9, 2), "T": (275, 1), "K": (297, 1), "L": (297, 3), "U": (302, 3), "Y": (317, 1),
           "C": (406, 0), "D": (520, 1)}
# EQUIPPED up the right edge, as the camp menu runs MAIN MENU: its letters' height and the space after it.
EDGE_H, EDGE_GAP = 200, 0.7
ARROW_SPRITE = 206
# The affinities' icons, in the order the Persona page shows them (Sl St Pi Fi Ic El Wi Li Da), and their height.
AFFINITY_SPRITES = [223, 224, 225, 226, 227, 228, 229, 230, 231]
ICON = 40
# The pages' text colours, his and hers, measured on the camp menu's Persona page with each protagonist: ink on
# the light panels and the background, softer labels on them, labels on the navy band, and gold.
FONTS = {"ink": ("#003A5C", "#6B010A"), "soft": ("#2A6CA8", "#A23A52"), "label": ("#5398DB", "#B45F72"),
         "gold": ("#FFC348", "#FFDE00")}
# The menu's layer over the background, the band and the art (not the panels): it adds LIGHT[g] times its
# strength, which is 0 over the top left and grows past a diagonal from the bottom left to the top right, to the
# right and faster downwards: (x * GROW[0] + y * GROW[1] - GROW[2]) / 150, x and y in the screen's pixels.
# Sampled on the Persona page with each (1920 wide there, so x is stretched): hers takes the background from
# #FF759A to almost #FF75FF and brightens the band's red and blue; his adds less red and green, so it shows on
# the band (as blue) and turns the art lavender. The pack can't add a layer's light to what's under it, so it's
# added here, to the pictures it covers, at where the manifest puts them (ART_AT and so on). Him 0, her 1.
LIGHT = ((49, 23, 560), (0xFF, 0x00, 0x96))
GROW = (0.0375 * 1920 / 1240, 0.0875, 72)
BG = ((0x2B, 0x96, 0xFD), (0xFF, 0x75, 0x9A))
BAND, BAND_H = ((0x00, 0x3A, 0x5C), (0x6B, 0x01, 0x0A)), 226
# The manifest's rects: the Persona, its flat light copy behind it, and the PARTY page's silhouette; the copy's
# and the silhouette's colours.
ART_AT, ART_COPY_AT, HERO_AT = (440, 140, 1000, 1000), (400, 170, 1000, 1000), (600, 250, 860, 860)
ART_COPY = ((0x4F, 0xA3, 0xFD), (0xFF, 0x9B, 0xC8))
HERO = BAND
SCREEN = (1240, 1080)
# The RESULT screen's sprites (result_099.spr): the big words by (file name, sprite, height on the screen), and
# the star. Its small print (EXP, PLv, the caption and the digits, 10 to 13 px tall there) is too small to blow
# up: it fills in. It's set instead in TYPE_FONT, widened and slanted to look like it, by (file name, text, cap
# height); the caption's lines in CAPTION_FONT. The digits are made into fonts bt_font_r<name> by DIGIT_FONTS
# (cap height, colour: the band's navy and red for the ink; a cell can't be over 64 px) and BIG_DIGIT_H pictures
# bt_res_d<n> (white).
RESULT_WORDS = [("result", 1, 100), ("status", 2, 60)]
RESULT_STAR, STAR_H = 26, 40
TYPE_FONT, TYPE_WIDE = "C:/Windows/Fonts/ariblk.ttf", 1.4
# (name, text, cap height, slant): the band's EXP stands upright, as the game's does.
RESULT_TYPESET = [("expsmall", "EXP", 26, SLANT), ("plv", "PLv", 26, SLANT), ("exp", "EXP", 48, 0.0),
                  ("expmid", "EXP", 44, SLANT)]
CAPTION_FONT, CAPTION_H = "C:/Windows/Fonts/arialbd.ttf", 15
CAPTION = ["It is the experience value", "acquired by the battle."]
BIG_DIGIT_H = 66
DIGIT_FONTS = {"gain": (32, "#FFFFFF"), "ink0": (34, "#003A5C"), "ink1": (34, "#6B010A")}


def fonts(dst):
    src = os.path.join(dst, "font_home_white.json")
    meta = json.load(open(src))
    sheet = Image.open(os.path.join(dst, os.path.basename(meta["sheet"]))).convert("RGBA")
    for role, colours in FONTS.items():
        for g, colour in enumerate(colours):
            tinted = Image.new("RGBA", sheet.size, colour)
            tinted.putalpha(sheet.getchannel("A"))
            name = "bt_font_%s%d" % (role, g)
            tinted.save(os.path.join(dst, name + ".png"))
            m = dict(meta, sheet=os.path.dirname(meta["sheet"]) + "/" + name + ".png")
            with open(os.path.join(dst, name + ".json"), "w") as f:
                json.dump(m, f, indent=1)


def lit(g, rgb, alpha, at):
    """A picture of colour rgb (an array h x w x 3, or one colour) and alpha with protagonist g's layer added,
    drawn at at = (x, y, width, height) on the screen."""
    h, w = alpha.shape
    x0, y0, aw, ah = at
    ys, xs = np.mgrid[0:h, 0:w]
    k = np.maximum(0, (x0 + (xs + 0.5) * aw / w) * GROW[0] + (y0 + (ys + 0.5) * ah / h) * GROW[1] - GROW[2])
    out = np.asarray(rgb, np.float64) + (k / 150)[..., None] * np.asarray(LIGHT[g], np.float64)
    out = np.dstack([np.clip(np.round(out), 0, 255), alpha]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def layers(dst):
    w, h = SCREEN
    full = np.full((h, w), 255, np.uint8)
    for g in (0, 1):
        lit(g, BG[g], full, (0, 0, w, h)).convert("RGB").save(os.path.join(dst, "bt_bg_%d.png" % g))
        lit(g, BAND[g], full[:BAND_H], (0, 0, w, BAND_H)).convert("RGB").save(
            os.path.join(dst, "bt_band_%d.png" % g))


def lit_art(g, im, at, flat=None):
    """The picture im (or its shape in colour flat) with protagonist g's layer added where it's drawn."""
    a = np.asarray(im.convert("RGBA"))
    return lit(g, flat if flat else a[..., :3], a[..., 3], at)


def sprites(s):
    """An SPR0 file's pictures and its sprites' (picture, rectangle). The 8 bytes before the magic belong to it: u16
    flags, u16 id, u32 0, SPR0, u32 header size, u32 file size, u16 pictures, u16 sprites, u32 picture table, u32
    sprite table; each table holds (u32 0, u32 offset). A sprite is 128 bytes, its picture at +0x14 and x1, y1, x2,
    y2 at +0x54."""
    _, _, _, magic, _, _, tc, sc, to, so = struct.unpack_from("<HHI4sIIHHII", s, 0)
    assert magic == b"SPR0"
    pics = [H.tmx(s[struct.unpack_from("<II", s, to + 8 * k)[1]:]) for k in range(tc)]
    out = []
    for k in range(sc):
        o = struct.unpack_from("<II", s, so + 8 * k)[1]
        out.append((struct.unpack_from("<I", s, o + 0x14)[0], struct.unpack_from("<4I", s, o + 0x54)))
    return pics, out


def fit(im, h):
    return im.resize((max(1, round(im.width * h / im.height)), h), Image.LANCZOS)


def unshear(im, k):
    h = im.height
    return im.transform((im.width, h), Image.AFFINE, (1, -k, k * h, 0, 1, 0), Image.BICUBIC)


def shear(im, k):
    h = im.height
    return im.transform((im.width + round(k * h), h), Image.AFFINE, (1, k, -k * h, 0, 1, 0), Image.BICUBIC)


def clean(im, blur, edge=0.5):
    """White, with a hard smooth edge: the alpha blurred and re-thresholded steeply at edge (lower is bolder)."""
    a = im.getchannel("A").filter(ImageFilter.GaussianBlur(blur))
    t = edge * 255
    a = a.point(lambda v: 0 if v < t - 24 else 255 if v > t + 24 else round((v - t + 24) * 255 / 48))
    out = Image.new("RGBA", im.size, "white")
    out.putalpha(a)
    return out


def ink(im):
    a = im.getchannel("A").point(lambda v: 1 if v > 80 else 0)
    w, h = a.size
    px = a.load()
    return [sum(px[x, y] for y in range(h)) for x in range(w)]


def split(im, n):
    """Cuts an upright word into n letters at its emptiest columns, no two cuts closer than a fifth of its height."""
    cols = ink(im)
    w, h = im.width, im.height
    cuts = []
    for x in sorted(range(2, w - 2), key=lambda x: (cols[x], abs(x - w / 2))):
        if len(cuts) == n - 1:
            break
        if all(abs(x - c) > h * 0.2 for c in cuts) and h * 0.15 < x < w - h * 0.15:
            cuts.append(x)
    edges = [0] + sorted(cuts) + [w]
    return [(edges[i], edges[i + 1]) for i in range(n)]


def stem(g):
    """A letter's typical stroke width over its height: the median run of ink along its rows."""
    a = g.getchannel("A").point(lambda v: 1 if v > 127 else 0)
    w, h = a.size
    px = a.load()
    runs = []
    for y in range(h // 5, h - h // 5, max(1, h // 40)):
        n = 0
        for x in range(w):
            if px[x, y]:
                n += 1
            elif n:
                runs.append(n)
                n = 0
        if n:
            runs.append(n)
    runs.sort()
    return runs[len(runs) // 2] / h if runs else 0


def solid(g):
    """g with only its big pieces of ink: a corner of a neighbouring letter cut with it is dropped."""
    mask = g.getchannel("A").point(lambda v: 1 if v > 40 else 0)
    px = mask.load()
    w, h = mask.size
    label = 2
    for y in range(h):
        for x in range(w):
            if px[x, y] == 1 and label < 255:
                ImageDraw.floodfill(mask, (x, y), label)
                label += 1
    counts = mask.histogram()
    big = max(counts[2:label]) if label > 2 else 0
    keep = mask.point(lambda v: 255 if v >= 2 and counts[v] >= big * 0.15 else 0)
    # Smooth edges kept: the letter's own alpha, cut to the pieces kept (grown a pixel to keep their fringe).
    a = ImageChops.multiply(g.getchannel("A"), keep.filter(ImageFilter.MaxFilter(5)))
    out = g.copy()
    out.putalpha(a)
    return out


def letters(cut):
    """The letters, upright, white, CUT_H tall from the cap's top to the baseline, and the gap PERSONA has."""
    words = {}
    for i in set(i for i, _ in LETTERS.values()):
        im = cut(i)
        im = im.crop(im.getbbox())
        z = CUT_H / im.height
        # Blown up before un-slanting, so the shear doesn't smear the few source pixels.
        big = im.resize((round(im.width * z), CUT_H), Image.BICUBIC)
        up = clean(unshear(big, SLANT), 0.45 * z)
        words[i] = (up, split(up, len(WORDS[i])))
    lib = {}
    for ch, (i, k) in LETTERS.items():
        up, segs = words[i]
        x0, x1 = segs[k]
        g = up.crop((x0, 0, x1, CUT_H))
        cols = [x for x, v in enumerate(ink(g)) if v > CUT_H // 25]  # drops slivers of the neighbours
        g = g.crop((cols[0], 0, cols[-1] + 1, CUT_H))
        bb = g.getbbox()
        lib[ch] = fit(solid(g).crop((0, bb[1], g.width, bb[3])), CUT_H)
    # Letters from other titles are a little heavier or lighter: bring each to PERSONA's weight.
    want = sorted(stem(lib[c]) for c in "PERSONA")[3]
    for ch, g in lib.items():
        s = stem(g)
        if s and abs(s - want) > 0.01:
            r = CUT_H / 40
            edge = min(0.85, max(0.15, 0.5 + (s - want) * CUT_H / (2 * r) * 0.5))
            lib[ch] = clean(g, r, edge)
    up, segs = words[204]
    boxes = []
    for x0, x1 in segs:
        bb = up.crop((x0, 0, x1, CUT_H)).getbbox()
        boxes.append((x0 + bb[0], x0 + bb[2]))
    gaps = sorted(boxes[k + 1][0] - boxes[k][1] for k in range(len(boxes) - 1))
    return lib, gaps[len(gaps) // 2]


def q_from_o(o):
    """No title has a Q: it's PERSONA's O with a tail through its bottom right, a stroke as heavy as the O's."""
    w, h = o.size
    s = stem(o) * h
    big = Image.new("L", (w * 4, h * 4))
    ImageDraw.Draw(big).line([(w * 4 * 0.66, h * 4 * 0.76), (w * 4 * 1.0, h * 4 * 1.0)], fill=255, width=round(s * 4))
    tail = big.resize((w, h), Image.LANCZOS)
    a = ImageChops.lighter(o.getchannel("A"), tail)
    q = Image.new("RGBA", (w, h), "white")
    q.putalpha(a)
    return q


def title(lib, gap, word, height=HEIGHT):
    parts = [lib[c] for c in word]
    out = Image.new("RGBA", (sum(p.width for p in parts) + gap * (len(parts) - 1), CUT_H))
    x = 0
    for p in parts:
        out.alpha_composite(p, (x, 0))
        x += p.width + gap
    # Slanted at the cut's size, then brought down once, so the edges stay clean.
    return fit(shear(out, SLANT), height)


def edge_word(lib, gap, word):
    """The word the way the camp menu runs MAIN MENU up its right edge: EDGE_H tall, turned to read upwards, with
    EDGE_GAP of its height after it so it repeats when tiled down the screen."""
    w = title(lib, gap, word, EDGE_H)
    out = Image.new("RGBA", (w.width + round(EDGE_GAP * EDGE_H), EDGE_H))
    out.alpha_composite(w, (0, 0))
    return out.rotate(90, expand=True)


def bigger(im, h, smooth=False):
    """A sprite trimmed and brought to h px tall: blown up and cleaned to a hard edge as the titles are, or (for
    small print, which a hard edge would lose) scaled smoothly."""
    im = im.crop(im.getbbox())
    big = im.resize((im.width * 8, im.height * 8), Image.BICUBIC)
    if smooth:
        out = Image.new("RGBA", big.size, "white")
        out.putalpha(big.getchannel("A"))
        return fit(out, h)
    return fit(clean(big, 0.45 * 8), h)


def typeset(text, h, font=None, wide=None, slant=SLANT, ref="EXP0"):
    """Text in white, h px from the top of its capitals to the baseline: by default in TYPE_FONT widened by
    TYPE_WIDE and slanted as the titles are, the way the RESULT screen's small print looks."""
    z = 4
    f = ImageFont.truetype(font or TYPE_FONT, round(h * z * 1.45))
    top, base = f.getbbox(ref)[1], f.getbbox("E")[3]
    im = Image.new("L", (int(f.getlength(text)) + 8 * z, base - top + 2 * z), 0)
    ImageDraw.Draw(im).text((4 * z, z - top), text, font=f, fill=255)
    im = im.resize((round(im.width * (wide or TYPE_WIDE)), im.height), Image.LANCZOS)
    k = slant
    im = im.transform((im.width + round(k * im.height), im.height), Image.AFFINE, (1, k, -k * im.height, 0, 1, 0),
                      Image.BICUBIC)
    box = im.getbbox()
    im = im.crop((box[0], 0, box[2], im.height))
    s = h / (base - top)
    im = im.resize((max(1, round(im.width * s)), round(im.height * s)), Image.LANCZOS)
    out = Image.new("RGBA", im.size, "white")
    out.putalpha(im)
    return out


def result_art(dst, cpk, idx):
    """The RESULT screen's words and digits (bt_res_*.png, white, and the digits as bt_font_rnum_<colour>), from
    data/battle/result/result_s.bin's simple_s.bin: a count, then named SPR0 files, result_099.spr the first."""
    simple = T.pac(H.cpk_read(cpk, idx["data/battle/result/result_s.bin"]))["simple_s.bin"]
    pics, rects = sprites(simple[simple.find(b"SPR0") - 8:])

    def cut(i):
        t, (x1, y1, x2, y2) = rects[i]
        return pics[t].crop((x1, y1, x2 + 1, y2 + 1)).convert("RGBA")

    for name, i, h in RESULT_WORDS:
        bigger(cut(i), h).save(os.path.join(dst, "bt_res_%s.png" % name))
    for name, text, h, k in RESULT_TYPESET:
        typeset(text, h, slant=k).save(os.path.join(dst, "bt_res_%s.png" % name))
    # The caption's two lines, in plain bold.
    lines = [typeset(t, CAPTION_H, CAPTION_FONT, 1.0, 0.0, "I") for t in CAPTION]
    gap = round(CAPTION_H * 0.35)
    caption = Image.new("RGBA", (max(im.width for im in lines), sum(im.height for im in lines) + gap))
    caption.alpha_composite(lines[0], (0, 0))
    caption.alpha_composite(lines[1], (0, lines[0].height + gap))
    caption.save(os.path.join(dst, "bt_res_caption.png"))
    bigger(cut(RESULT_STAR), STAR_H).save(os.path.join(dst, "bt_res_star.png"))
    # The EXP won is bigger than a font's cell can be (64 px): a picture for each digit, all as wide.
    big = [typeset(str(d), BIG_DIGIT_H) for d in range(10)]
    bw = max(d.width for d in big)
    for d, im in enumerate(big):
        out = Image.new("RGBA", (bw, im.height))
        out.alpha_composite(im, ((bw - im.width) // 2, 0))
        out.save(os.path.join(dst, "bt_res_d%d.png" % d))
    # The digits, as fonts (drawn pixel for pixel, so one for each height): a cell each, advancing by their ink
    # less the italic's overhang.
    for name, (h, rgb) in DIGIT_FONTS.items():
        digits = [typeset(str(d), h) for d in range(10)]
        cw = max(d.width for d in digits) + 2
        ch = max(d.height for d in digits)
        sheet = Image.new("RGBA", (cw * 11, ch))
        for d, im in enumerate(digits):
            sheet.alpha_composite(im, (cw * (d + 1), 0))
        tinted = Image.new("RGBA", sheet.size, rgb)
        tinted.putalpha(sheet.getchannel("A"))
        name = "bt_font_r" + name
        tinted.save(os.path.join(dst, name + ".png"))
        advances = [round(h * 0.5)] + [im.width - round(h * 0.12) for im in digits]
        with open(os.path.join(dst, name + ".json"), "w") as f:
            json.dump({"sheet": "assets/game/" + name + ".png", "cell": [cw, ch], "columns": 11,
                       "chars": " 0123456789", "advances": advances, "line_h": ch, "missing": " "}, f, indent=1)


def main(dst, cpk):
    idx = H.cpk_index(cpk)
    os.makedirs(dst, exist_ok=True)
    result_art(dst, cpk, idx)
    fonts(dst)
    layers(dst)
    free = T.pac(H.cpk_read(cpk, idx["data/init_free.bin"]))
    camp = free["init/camp.bin"]
    m = re.search(rb"c_main_01\.spr\0", camp)
    pics, rects = sprites(camp[camp.find(b"SPR0", m.start()) - 8:])

    def cut(i):
        t, (x1, y1, x2, y2) = rects[i]
        return pics[t].crop((x1, y1, x2, y2)).convert("RGBA")

    lib, gap = letters(cut)
    lib["Q"] = q_from_o(lib["O"])
    for word in PAGES + ["TARTARUS"]:
        title(lib, gap, word).save(os.path.join(dst, "bt_title_%s.png" % word.lower()))
    # The Tartarus screen's floor: bt_res_d's digits and this F after them.
    typeset("F", BIG_DIGIT_H).save(os.path.join(dst, "bt_floor_f.png"))
    edge_word(lib, gap, "EQUIPPED").save(os.path.join(dst, "bt_edge_equipped.png"))
    for k, i in enumerate(AFFINITY_SPRITES):
        # Their inner lines are half-transparent pixels, which a hard edge would lose: scaled smoothly instead.
        icon = cut(i)
        icon = icon.crop(icon.getbbox())
        out = Image.new("RGBA", icon.size, "white")
        out.putalpha(icon.getchannel("A"))
        fit(out.resize((icon.width * 8, icon.height * 8), Image.BICUBIC), ICON).save(
            os.path.join(dst, "bt_aff_%d.png" % k))
    arrow = cut(ARROW_SPRITE)
    arrow = arrow.crop(arrow.getbbox())
    z = 4 * ARROW / arrow.height
    big = clean(arrow.resize((round(arrow.width * z), 4 * ARROW), Image.BICUBIC), 0.45 * z)
    arrow = fit(big, ARROW)
    arrow.save(os.path.join(dst, "bt_arrow_l.png"))
    arrow.transpose(Image.FLIP_LEFT_RIGHT).save(os.path.join(dst, "bt_arrow_r.png"))
    for pid in range(1, 256):
        e = idx.get("data/camp/persona/pst_%03X.tmx" % pid)
        if e:
            im = H.cleaned(H.tmx(H.cpk_read(cpk, e)))
            im = im.crop(im.getbbox())
            side = max(im.size)
            sq = Image.new("RGBA", (side, side))
            sq.alpha_composite(im, ((side - im.width) // 2, side - im.height))
            sq.save(os.path.join(dst, "pf_%d.png" % pid))
            for g in (0, 1):
                lit_art(g, sq, ART_AT).save(os.path.join(dst, "pf_%d_%d.png" % (pid, g)))
                lit_art(g, sq, ART_COPY_AT, ART_COPY[g]).save(os.path.join(dst, "pf_%d_c%d.png" % (pid, g)))
    for ch, (bundle, name) in {1: ("data/init_2.bin", "c_cha01a"), 99: ("data/init_2F.bin", "c_cha99a")}.items():
        pic = T.pac(H.cpk_read(cpk, idx[bundle]))["camp/bustup/%s.tmx" % name]
        im = H.cleaned(H.tmx(pic))
        flat = Image.new("RGBA", im.size, "white")
        flat.putalpha(im.getchannel("A").point(lambda v: 255 if v > 60 else 0).filter(ImageFilter.GaussianBlur(0.6)))
        # Trimmed and set square, the head at the top and the figure centred, so it can hang from a fixed point.
        flat = flat.crop(flat.getbbox())
        side = max(flat.size)
        sq = Image.new("RGBA", (side, side))
        sq.alpha_composite(flat, ((side - flat.width) // 2, 0))
        sq.save(os.path.join(dst, "bt_hero_%d.png" % ch))
        for g in (0, 1):
            lit_art(g, sq, HERO_AT, HERO[g]).save(os.path.join(dst, "bt_hero_%d_%d.png" % (ch, g)))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
