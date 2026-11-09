"""Builds the slyshayne.p3p pack's Tartarus screen art from the game's PSP_GAME/USRDIR/umd0.cpk:

    python -I gungnir/tools/p3p_tartarus.py gungnir/packs/slyshayne.p3p/assets/game umd0.cpk

- face_<character>.png: the party's faces from the battle panel (data/battle/panel/btlpanel.bin, b_face<NN>.spr),
  by character number (1 him, 99 her, 2 Yukari, 3 Aigis, 4 Mitsuru, 5 Junpei, 7 Akihiko, 8 Ken, 9 Shinjiro,
  10 Koromaru), with a cyan outline as the battle panel has them.
- pc_<id>.png: each Persona's head for the party cards, cut to the box at the card's top right and to the card's
  light half (the diagonal the dark half ends at), fading out to the left and the bottom.
- aff_<k>.png: the nine affinities' icons in the order the Persona screen shows them (Sl St Pi Fi Ic El Wi Li Da),
  and mark_<Wk|Str|Nul|Rpl|Dr>.png the marks under them, from the camp menu's sprite (data/init_free.bin, its
  init/camp.bin, c_main_01.spr).
- map_<chest|teleporter|stairs>.png: the minimap's markers for them (data/init_free.bin, smap/i_mini_map01.spr).
- shadow_alert.png: the red "!" over a Shadow coming at the party (data/field/pack/dng_init.pac, F_HAKEN.EPL).

Needs Pillow. The bundles are archives of named entries: a 32-byte name, its size at +32, its data at +44; a
sprite's pictures are TMX0 files (gungnir/tools/p3p_home.py reads them).
"""
import os
import re
import struct
import sys

from PIL import Image, ImageChops, ImageDraw, ImageFilter

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import p3p_home as H

FACES = {1: "01", 99: "99", 2: "02", 3: "03", 4: "04", 5: "05", 7: "07", 8: "08", 9: "09", 10: "10"}
FACE = 196          # px on the screen
FACE_PAD = 12       # around it, for the outline
OUTLINE = (5, (80, 205, 255))   # its width in px, and its colour
CARD = (472, 212)
CARD_RADIUS = 12
SPLIT = (320, 117)  # x where the card's light half starts, at its top and at its bottom
PBOX = (190, 0, 282, 146)       # the Persona's box in the card: x, y, w, h
# Personas whose face sits low in their picture: how far down to start the cut, as a share of the band.
DROP = {192: 0.35}  # Io
# And those too far left: how much further right to put them, as a share of the box's width.
SHIFT = {198: 0.15}  # Hermes
ICON_SCALE = 3      # the camp menu's 16 px icons
# The camp sprite's first picture: 16 px icons in a row from (1, 223), 17 apart. 7 is Almighty, 8 Light, 9 Dark.
ICONS = [0, 1, 2, 3, 4, 5, 6, 8, 9]
# Its second: the marks.
MARKS = {"Dr": (76, 76, 93, 85), "Rpl": (98, 75, 113, 87), "Wk": (55, 93, 71, 103), "Str": (77, 93, 92, 103),
         "Nul": (98, 93, 113, 103)}
# The minimap's markers (data/init_free.bin, smap/i_mini_map01.spr, its second picture), told apart on 2F's
# minimap: the glint sits on the chest, the ring on the teleporter. The stairs' glyph is also on smap8.tmx.
MINIMAP = {"chest": (3, 17, 11, 26), "teleporter": (50, 19, 58, 27), "stairs": (33, 3, 45, 15)}
MINIMAP_SCALE = 3
# The "!" over a Shadow that has seen the party and comes at them (data/field/pack/dng_init.pac, F_HAKEN.EPL, an
# atlas of its frames): the upright red one, as it stays once it has popped up.
ALERT = (147, 134, 170, 188)


def bundle(data):
    out = {}
    for m in re.finditer(rb"[A-Za-z0-9_]+\.(spr|tmx|bin)\0", data):
        p = m.start()
        if p + 48 > len(data):
            continue
        size = struct.unpack_from("<I", data, p + 32)[0]
        if 0 < size <= len(data) - p - 44:
            out.setdefault(m.group(0)[:-1].decode(), data[p + 44:p + 44 + size])
    return out


def pac(data):
    """data/init_free.bin: 252-byte names, the size at +252, the data at +256, padded to 64 bytes."""
    at, out = 0, {}
    while at + 256 <= len(data):
        name = data[at:at + 252].split(b"\0")[0]
        size = struct.unpack_from("<I", data, at + 252)[0]
        if not name or not name.isascii() or at + 256 + size > len(data) + 64:
            break
        out[name.decode()] = data[at + 256:at + 256 + size]
        at += 256 + (size + 63) // 64 * 64
    return out


def pictures(spr):
    return [H.tmx(spr[m.start() - 8:]) for m in re.finditer(b"TMX0", spr)]


def scaled(im, k):
    return im.resize((im.width * k, im.height * k), Image.NEAREST)


def outlined(face):
    face = H.smooth(H.cleaned(face), (FACE, FACE))
    big = Image.new("RGBA", (FACE + 2 * FACE_PAD,) * 2)
    big.alpha_composite(face, (FACE_PAD, FACE_PAD))
    r, col = OUTLINE
    a = big.getchannel("A").point(lambda v: 255 if v > 90 else 0)
    out = Image.new("RGBA", big.size, col + (0,))
    out.putalpha(a.filter(ImageFilter.MaxFilter(2 * r + 1)).filter(ImageFilter.GaussianBlur(1)))
    out.alpha_composite(big)
    return out


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3 - 2 * t)


def card_head(im, pid, fade_left=0.5, fade_bottom=0.4, zoom=0.55):
    """The Persona's head for the card, found as p3p_home.headshot() finds it."""
    im = H.cleaned(im)
    a = im.getchannel("A").point(lambda v: 255 if v > 40 else 0).filter(ImageFilter.MinFilter(11))
    box = a.getbbox()
    if not box:
        return None
    x0, y0, x1, y1 = box
    side = max(40, min(x1 - x0, round((y1 - y0) * 0.4)))
    band = a.crop((x0, y0, x1, y0 + side))
    cols = [sum(band.crop((x, 0, x + 1, side)).getdata()) for x in range(band.width)]
    cx = x0 + sum(i * c for i, c in enumerate(cols)) / (sum(cols) or 1)
    bx, by, w, h = PBOX
    sh = round(side * zoom)
    sw = round(sh * w / h)
    left = round(cx - sw * (0.62 + SHIFT.get(pid, 0)))
    top = y0 - round(side * 0.04) + round(side * DROP.get(pid, 0))
    pic = Image.new("RGBA", (sw, sh))
    pic.alpha_composite(im.crop((left, top, left + sw, top + sh)))
    pic = H.smooth(pic, (w, h))
    fade = Image.new("L", (w, h))
    for x in range(w):
        for y in range(h):
            fade.putpixel((x, y), round(255 * smoothstep(x / (w * fade_left)) * smoothstep((h - 1 - y) / (h * fade_bottom))))
    # The card's light half and its corners, at 4x for smooth edges.
    k = 4
    light = Image.new("L", (CARD[0] * k, CARD[1] * k))
    d = ImageDraw.Draw(light)
    d.polygon([(SPLIT[0] * k, 0), (CARD[0] * k, 0), (CARD[0] * k, CARD[1] * k), (SPLIT[1] * k, CARD[1] * k)], fill=255)
    corners = Image.new("L", light.size)
    ImageDraw.Draw(corners).rounded_rectangle((0, 0, CARD[0] * k - 1, CARD[1] * k - 1), CARD_RADIUS * k, fill=255)
    light = ImageChops.multiply(light, corners).resize(CARD, Image.LANCZOS).crop((bx, by, bx + w, by + h))
    pic.putalpha(ImageChops.multiply(ImageChops.multiply(pic.getchannel("A"), fade), light))
    return pic


def main(dst, cpk):
    idx = H.cpk_index(cpk)
    os.makedirs(dst, exist_ok=True)
    panel = bundle(H.cpk_read(cpk, idx["data/battle/panel/btlpanel.bin"]))
    for ch, nn in FACES.items():
        outlined(pictures(panel["b_face%s.spr" % nn])[0]).save(os.path.join(dst, "face_%d.png" % ch))
    for pid in range(1, 256):
        e = idx.get("data/camp/persona/pst_%03X.tmx" % pid)
        if e:
            pic = card_head(H.tmx(H.cpk_read(cpk, e)), pid)
            if pic:
                pic.save(os.path.join(dst, "pc_%d.png" % pid))
    free = pac(H.cpk_read(cpk, idx["data/init_free.bin"]))
    markers = pictures(free["smap/i_mini_map01.spr"])[1]
    for name, box in MINIMAP.items():
        scaled(markers.crop(box), MINIMAP_SCALE).save(os.path.join(dst, "map_%s.png" % name))
    dungeon = pac(H.cpk_read(cpk, idx["data/field/pack/dng_init.pac"]))
    pictures(dungeon["F_HAKEN.EPL"])[0].crop(ALERT).save(os.path.join(dst, "shadow_alert.png"))
    camp = bundle(free["init/camp.bin"])
    icons, marks = pictures(camp["c_main_01.spr"])[:2]
    for k, i in enumerate(ICONS):
        icon = icons.crop((1 + 17 * i, 223, 17 + 17 * i, 239))
        scaled(icon, ICON_SCALE).save(os.path.join(dst, "aff_%d.png" % k))
    for name, box in MARKS.items():
        scaled(marks.crop(box), ICON_SCALE).save(os.path.join(dst, "mark_%s.png" % name))


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(*sys.argv[1:])
