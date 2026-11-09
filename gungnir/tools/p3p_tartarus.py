"""Builds the slyshayne.p3p pack's Tartarus screen art from the game's PSP_GAME/USRDIR/umd0.cpk:

    python -I gungnir/tools/p3p_tartarus.py gungnir/packs/slyshayne.p3p/assets/game umd0.cpk

- face_<character>.png: the party's faces from the battle panel (data/battle/panel/btlpanel.bin, b_face<NN>.spr),
  by character number (1 him, 99 her, 2 Yukari, 3 Aigis, 4 Mitsuru, 5 Junpei, 7 Akihiko, 8 Ken, 9 Shinjiro,
  10 Koromaru).
- aff_<k>.png: the nine affinities' icons in the order the Persona screen shows them (Sl St Pi Fi Ic El Wi Li Da),
  and mark_<Wk|Str|Nul|Rpl|Dr>.png the marks under them, from the camp menu's sprite (data/init_free.bin, its
  init/camp.bin, c_main_01.spr).

Needs Pillow. The bundles are archives of named entries: a 32-byte name, its size at +32, its data at +44; a
sprite's pictures are TMX0 files (gungnir/tools/p3p_home.py reads them).
"""
import os
import re
import struct
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import p3p_home as H

FACES = {1: "01", 99: "99", 2: "02", 3: "03", 4: "04", 5: "05", 7: "07", 8: "08", 9: "09", 10: "10"}
FACE = 152          # px on the screen
ICON_SCALE = 3      # the camp menu's 16 px icons
# The camp sprite's first picture: 16 px icons in a row from (1, 223), 17 apart. 7 is Almighty, 8 Light, 9 Dark.
ICONS = [0, 1, 2, 3, 4, 5, 6, 8, 9]
# Its second: the marks.
MARKS = {"Dr": (76, 76, 93, 85), "Rpl": (98, 75, 113, 87), "Wk": (55, 93, 71, 103), "Str": (77, 93, 92, 103),
         "Nul": (98, 93, 113, 103)}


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


def main(dst, cpk):
    idx = H.cpk_index(cpk)
    os.makedirs(dst, exist_ok=True)
    panel = bundle(H.cpk_read(cpk, idx["data/battle/panel/btlpanel.bin"]))
    for ch, nn in FACES.items():
        face = H.cleaned(pictures(panel["b_face%s.spr" % nn])[0])
        H.smooth(face, (FACE, FACE)).save(os.path.join(dst, "face_%d.png" % ch))
    camp = bundle(pac(H.cpk_read(cpk, idx["data/init_free.bin"]))["init/camp.bin"])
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
