"""The merchant's package (Drayton, Dec 29 2026: "the first room on the next floor could have a package from the merchant with your
item"): a parcel wrapped in the purple cloth of his robe, tied with cord and closed with a seal of opal.

Run: python3 package_rig.py   -> assets/models/props/package.glb
Metres, +Y up, front +Z, origin on the floor. The node "Cord" is what comes undone.
"""
import math
import os

import numpy as np

import chest_rig as C
from chest_rig import Tone, block, disc, metal, ramp, stud
from glb_kit import Mesh, Node, write_glb

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'models', 'props', 'package.glb')
OUTLINE = 0.012


def cloth(cols, seed, n=48):
    """Coarse weave with slanting creases."""
    rng = np.random.default_rng(seed)
    dark, mid, light, hi = ramp(*cols)
    a = np.tile(mid, (n, n, 1))
    a[::2, ::2] = mid * 0.86 + dark * 0.14
    for _ in range(16):
        y, x, L, s = rng.integers(n), rng.integers(n), rng.integers(8, 22), rng.choice((-1, 1))
        for k in range(L):
            a[(y + k) % n, (x + s * (k // 2)) % n] = light if k % 7 else hi
            a[(y + k) % n, (x + s * (k // 2) + 1) % n] = dark
    return a


CLOTH = Tone('pk_cloth', cloth(('#281a38', '#4a3163', '#6a4a86', '#8a68a6'), 4))
LINING = Tone('pk_lining', cloth(('#3c1118', '#6e1f29', '#93323a', '#b4504f'), 9))
CORD = Tone('pk_cord', metal(('#4a3820', '#8c7044', '#b3935e', '#d8bd86'), 5))
BRASS = Tone('pk_brass', metal(('#33270f', '#79622f', '#9b8148', '#c4a868'), 13, wear=0.3), hi=1.25, lo=0.6)
OPAL = Tone('pk_opal', C.opal(5), glow=0.75, hi=1.15, lo=0.8)
W, H, D = 0.36, 0.36, 0.27                                      # half its width and depth, and its height


def bulge(p):
    """A soft parcel: fuller at the middle, drawn in at the top."""
    y = p[1] / H
    k = 1.0 + 0.10 * math.sin(math.pi * min(max(y, 0), 1)) - 0.07 * max(y - 0.6, 0)
    return np.array((p[0] * k, p[1] + 0.015 * (1 - (p[0] / W) ** 2) * (y > 0.9), p[2] * k))


def parcel():
    b, s = Mesh('Box', outline=OUTLINE), Mesh('Cord', outline=OUTLINE)
    ys = np.linspace(0, H, 4)
    for i in range(3):                                          # in three layers, so that it can bulge
        block(b, CLOTH, (-W, W), (ys[i], ys[i + 1] + 0.004), (-D, D), 0.028 if i else 0.02, bulge)
    for sx in (1, -1):                                          # the wrap's ends, folded over the sides
        block(b, CLOTH, sorted((sx * W * 1.03, sx * W * 1.12)), (0.05, H * 0.72), (-D * 0.62, D * 0.62), 0.02)
        block(b, LINING, sorted((sx * W * 1.02, sx * W * 1.09)), (H * 0.70, H * 0.80), (-D * 0.5, D * 0.5), 0.012)
    top = H + 0.022
    r = 0.017
    X, Z = W * 1.15, D * 1.13                                   # cord: once round each way
    s.tube(CORD.mid, [(-X, 0.01, 0), (-X - 0.012, H * 0.5, 0), (-W * 0.97, top - 0.01, 0), (0, top + 0.012, 0), (W * 0.97, top - 0.01, 0), (X + 0.012, H * 0.5, 0), (X, 0.01, 0)], [r] * 7, 6)
    s.tube(CORD.mid, [(0, 0.01, -Z), (0, H * 0.5, -Z), (0, top - 0.01, -D * 0.95), (0, top + 0.012, 0), (0, top - 0.01, D * 0.95), (0, H * 0.5, Z), (0, 0.01, Z)], [r] * 7, 6)
    for sx in (1, -1):                                          # the bow
        s.tube(CORD.hi, [(0, top + 0.02, 0), (sx * 0.075, top + 0.085, 0.035), (sx * 0.155, top + 0.075, 0.05), (sx * 0.135, top + 0.025, 0.045), (0, top + 0.02, 0.01)], [0.013] * 5, 5)
        s.tube(CORD.mid, [(0, top + 0.02, 0.01), (sx * 0.06, top + 0.02, 0.10), (sx * 0.095, top - 0.005, 0.20)], [0.012, 0.011, 0.009], 5)
    disc(s, BRASS, (0, H * 0.52, Z + 0.012), (0, 0, 1), 0.052, 0.082, 0.022, 12)          # the seal, on the front
    disc(s, OPAL, (0, H * 0.52, Z + 0.010), (0, 0, 1), 0.0, 0.058, 0.026, 12)
    for a in range(4):
        t = math.radians(45 + 90 * a)
        stud(s, BRASS, (0.067 * math.cos(t), H * 0.52 + 0.067 * math.sin(t), Z + 0.034), (0, 0, 1), 0.009, 0.008)
    root = Node('Package')
    root.add(Node('Box', b), Node('Cord', s))
    return root


if __name__ == '__main__':
    write_glb(OUT, parcel(), indexed=True)
    print(OUT, os.path.getsize(OUT) // 1024, 'KB')
