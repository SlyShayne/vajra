"""Draws the Tartarus map's Shadow marks into the slyshayne.p3p pack:

    python -I gungnir/tools/p3p_shadow_dot.py gungnir/packs/slyshayne.p3p/assets

- shadow_dot.png: a dot white in the middle going to crimson at its rim, as a fresnel shader shades a sphere.
- shadow_glow.png: a soft crimson halo with a white heart, drawn growing and fading when a Shadow first shows.

Needs Pillow and numpy.
"""
import os
import sys

import numpy as np
from PIL import Image

CRIMSON = np.array([196, 18, 48], float)
DEEP = np.array([110, 6, 24], float)
WHITE = np.array([255, 255, 255], float)


def dot(size=96):
    c = (size - 1) / 2
    y, x = np.mgrid[0:size, 0:size]
    t = np.hypot(x - c, y - c) / (size * 0.46)  # 0 middle, 1 rim
    # Fresnel: the rim faces away, so it takes the colour; the middle faces out and stays white.
    k = np.clip(t, 0, 1) ** 1.1
    rgb = WHITE * (1 - k)[..., None] + CRIMSON * k[..., None]
    # A darker band right at the rim to set it off from the map.
    rim = np.clip((t - 0.86) / 0.14, 0, 1)[..., None]
    rgb = rgb * (1 - rim) + DEEP * rim
    a = np.clip((1 - t) * size * 0.46, 0, 1)  # one pixel of antialiasing
    out = np.dstack([rgb, a * 255]).round().astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def glow(size=192):
    c = (size - 1) / 2
    y, x = np.mgrid[0:size, 0:size]
    t = np.hypot(x - c, y - c) / (size / 2)
    a = np.clip(1 - t, 0, 1) ** 0.9
    k = np.clip(t * 1.25, 0, 1) ** 1.5
    rgb = WHITE * (1 - k)[..., None] + CRIMSON * k[..., None]
    out = np.dstack([rgb, a * 255]).round().astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def main(dst):
    os.makedirs(dst, exist_ok=True)
    dot().save(os.path.join(dst, "shadow_dot.png"))
    glow().save(os.path.join(dst, "shadow_glow.png"))


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
