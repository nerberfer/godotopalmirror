"""The Opalbuster boss's crystal pillar (scripts/Enemies/opal_pillar.gd): writes assets/models/fx/opal_pillar.glb.

    PillarA, PillarB    one great six-sided amethyst point, 2.5 m across its corners and 5.6 m tall, a face toward +Z, with
                        slimmer ones grown against its foot and small ones leaning out round it. Standing on the origin.

The faces stay flat and bare from 0.9 m up: you kick off them. The colours are the crystal's on his back (`amethyst_kit.quartz_mat`),
lit from the root like everything of his that is alive.

    python3 tools/models/opal_pillar.py [out_dir]"""
import math
import os
import sys

import numpy as np

import amethyst_kit
from PIL import Image
from glb_kit import Material, Mesh, Node, write_glb
from wisp_body import COL, GLOWS, SHADES, TH, _tri_uv, quartz
from wisp_concepts import hexc

RADIUS, HEIGHT = 1.25, 5.6                    # opal_pillar.gd's
OUTLINE = 0.02
TEXELS = 22.0                                 # a metre: the tile is TH long and the pillar is tall


FACE = 36                                      # texels across one face of the great point ...
LONG = 156                                     # ... and along it, foot to tip (28 a metre)


def faces_texture(seed):
    """The six faces side by side, foot at the top: pink light at the root fading up into violet, great slanting planes
    inside the crystal, growth lines, and a pale bevel down each edge. It glows a little all over, so its far side reads
    violet and never black."""
    r = np.random.default_rng(seed)
    shades = [np.array(hexc(COL[n]), float) for n in SHADES]
    glows = [np.array(hexc(COL[n]), float) for n in GLOWS]
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0
    col, lit = np.zeros((LONG, FACE * 6, 3)), np.zeros((LONG, FACE * 6, 3))
    y, x = np.mgrid[0:LONG, 0:FACE].astype(float)
    for i in range(6):
        level = 2.1 + 0.45 * math.cos(i * math.tau / 6 + 0.6) + 0.9 * (y / LONG)                      # paler toward the tip
        for _ in range(7):                                             # planes inside it: one side of a slanted line a step off
            slope, at = r.uniform(-1.6, 1.6), r.uniform(0, LONG)
            d = y - at - slope * (x - FACE / 2)
            band = r.uniform(8, 34)
            level += np.where((d > 0) & (d < band), r.choice([-0.75, 0.8]), 0.0)
        level += np.where((r.random(FACE) < 0.22)[x.astype(int)], 0.45, 0.0)                          # growth lines
        level += (bayer[y.astype(int) % 4, x.astype(int) % 4] - 0.5) * 0.35
        edge = np.minimum(x, FACE - 1 - x)
        level += np.where(edge < 1, 2.6, np.where(edge < 2, 1.0, 0.0))
        k = np.clip(np.round(level), 0, 7).astype(int)
        c = np.array(shades)[k]
        root = 1.0 - (y + 3.5 * np.sin(x * 0.9 + i) + 2.5 * np.sin(x * 2.3 + 2 * i)) / (LONG * 0.2)
        g = root * 3.1 + (bayer[y.astype(int) % 4, x.astype(int) % 4] - 0.5) * 0.55
        hot = g > 0.45
        c[hot] = np.array(glows)[np.clip(g[hot], 0, 3).astype(int)]
        e = c * 0.34
        e[hot] = c[hot] * np.clip(0.35 + 0.35 * root[hot], 0.35, 0.8)[:, None]
        col[:, FACE * i:FACE * (i + 1)], lit[:, FACE * i:FACE * (i + 1)] = c, e
    alpha = np.full((LONG, FACE * 6, 1), 255.0)
    return tuple(Image.fromarray(np.concatenate([t, alpha], 2).clip(0, 255).astype(np.uint8), 'RGBA') for t in (col, lit))


def great(m, mat, seed):
    """The point itself: six flat faces up to where they lean in to an off-centre tip."""
    r = np.random.default_rng(seed)
    shoulder = HEIGHT + r.uniform(-0.5, 0.35, 6)
    tip = np.array([r.uniform(-0.25, 0.25), HEIGHT + 1.35, r.uniform(-0.25, 0.25)])
    a = (np.arange(6) + 0.5) * math.tau / 6
    foot = np.stack([np.sin(a) * RADIUS, np.full(6, -0.15), np.cos(a) * RADIUS], 1)
    top = foot.copy()
    top[:, 1] = shoulder
    mid = np.array([0, HEIGHT / 2, 0])
    high = tip[1] + 0.15
    for i in range(6):
        j = (i + 1) % 6

        def uv(at, u):
            return ((FACE * (i + 0.5 / FACE + u * (1 - 1 / FACE))) / (FACE * 6), min(0.998, (at[1] + 0.15) / high))
        for t in ((foot[i], foot[j], top[j], 0, 1, 1), (foot[i], top[j], top[i], 0, 1, 0), (top[i], top[j], tip, 0, 1, 0.5)):
            _tri_uv(m, mat, t[0], t[1], t[2], uv(t[0], t[3]), uv(t[1], t[4]), uv(t[2], t[5]), mid)


def pillar(name, seed, mat, small):
    r = np.random.default_rng(seed)
    m = Mesh(name, OUTLINE)
    great(m, mat, seed)
    for i in range(3):                                               # half-tall ones grown into its corners
        a = (2 * i + r.integers(0, 2)) * math.tau / 6 + math.tau / 12
        d = np.array([math.sin(a), 0, math.cos(a)])
        quartz(m, small, r.uniform(1.5, 3.0), r.uniform(0.24, 0.34), (d[0] * 0.05, 1.0, d[2] * 0.05), d * RADIUS * 0.9 + [0, -0.15, 0],
               (0, 0, 0), n=6, tip=0.3, rr=r.uniform(0, 1), base_tip=0.02, seed=seed * 10 + 2 + i, lift=1, texels=TEXELS)
    for i in range(16):                                              # and a skirt of small ones leaning out of the floor
        a = (i + r.uniform(-0.3, 0.3)) * math.tau / 16
        d = np.array([math.sin(a), 0, math.cos(a)])
        lean = r.uniform(0.45, 0.95)
        amethyst_kit.point(m, small, tuple(d * RADIUS * 0.9 + [0, -0.05, 0]), (d[0] * lean, 1.0, d[2] * lean), r.uniform(0.09, 0.16),
                           r.uniform(0.45, 0.95), seed * 50 + i)
    return m


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets',
                                                             'models', 'fx')
    small = amethyst_kit.quartz_mat('pillar_points', TH * 0.4, 0.8)
    tex, lit = faces_texture(4)
    mat = Material('pillar_crystal', tex=tex, rough=0.55, emissive=(1.0, 1.0, 1.0))
    mat.emissive_img = lit
    root = Node('OpalPillar')
    for i, nm in enumerate(('PillarA', 'PillarB')):
        root.add(Node(nm, pillar(nm, 3 + i, mat, small), t=(4.5 * i, 0, 0)))
    write_glb(os.path.join(out, 'opal_pillar.glb'), root, [], indexed=True)
    print('opal_pillar.glb')


if __name__ == '__main__':
    main()
