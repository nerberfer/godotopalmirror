"""The Sporemother's ring in her own flesh: writes assets/models/fx/spore_ring.glb, the pieces GeodeRing (AbPufferDrop.SKIN) heaves up round her.
The same piece names as geodeback_fx.py. Each stands on the origin, about 1 m tall, facing +Z.

    SlabA, SlabB, SlabC    swollen toadstools leaning outward, dark caps with glowing gills
    PointA, PointB         her lime thorns, one great and two small, with a few boils at their foot

    python3 tools/models/spore_fx.py [out_dir]"""
import math
import os
import sys

import numpy as np

import spore_boss_rig as Q
import spore_body as sb
from glb_kit import Material, Mesh, Node, write_glb

OUTLINE = 0.02


class Plain:
    """`spore_body`'s builders write (material, points, uvs, joints): these pieces have no bones."""
    def __init__(s, mesh):
        s.m = mesh

    def tri(s, mat, a, b, c, ua, ub, uc, *_, outward_from=None):
        a, b, c = (np.asarray(p, float) for p in (a, b, c))
        if outward_from is not None and np.cross(b - a, c - a) @ ((a + b + c) / 3 - outward_from) < 0:
            b, c, ub, uc = c, b, uc, ub
        s.m.tri(mat, a, b, c, ua, ub, uc)


def lathe(B, rows, mats, lean, sides=9):
    """rows: (height, radius) from the foot up; mats[i] covers rows i to i + 1; `lean`: metres the top hangs forward."""
    at = lambda h: np.array((0.0, h, lean * h * h))
    P = [[at(h) + (r * math.cos(math.tau * k / sides), 0.35 * r * math.sin(math.tau * k / sides) * -lean, r * math.sin(math.tau * k / sides)) for k in range(sides)]
         for h, r in rows]
    for i, m in enumerate(mats):
        under = rows[i + 1][0] <= rows[i][0] + 1e-6 or rows[i + 1][1] > rows[i][1] * 1.8
        mid = at((rows[i][0] + rows[i + 1][0]) / 2) + ((0, 0.4, 0) if under else (0, 0, 0))
        for k in range(sides):
            j, v0, v1 = (k + 1) % sides, 0.03 + 0.94 * i / len(mats), 0.03 + 0.94 * (i + 1) / len(mats)
            u0, u1 = k / sides, (k + 1) / sides
            B.tri(m, P[i][k], P[i][j], P[i + 1][j], (u0, v0), (u1, v0), (u1, v1), outward_from=mid)
            B.tri(m, P[i][k], P[i + 1][j], P[i + 1][k], (u0, v0), (u1, v1), (u0, v1), outward_from=mid)


def cap_skin():
    """Mottled flesh, light over the crown and dark at the rim (v from the foot of the piece to its top)."""
    from PIL import Image
    from scipy import ndimage
    rng = np.random.default_rng(17)
    ramp = np.array(sb.hx('1a3a36 29534a 3d6e58 568a62 78a56b a0c07a cbd898'))
    y, x = np.mgrid[0:48, 0:48]
    n = ndimage.gaussian_filter(rng.random((48, 48)), 2.0, mode='wrap')
    val = 0.2 + 6.0 * (y + 0.5) / 48 + 16 * (n - n.mean()) + rng.normal(0, 0.3, n.shape)
    return Image.fromarray(ramp[np.clip(np.round(val), 0, 6).astype(int)].astype(np.uint8))


def toadstool(name, seed, mats):
    stem, cap, gill, boil = mats
    r = np.random.default_rng(seed)
    m = Mesh(name, OUTLINE, smooth=True)
    B, w = Plain(m), r.uniform(0.9, 1.15)
    h = r.uniform(0.6, 0.68)
    rows = [(-0.15, 0.2), (0.1, 0.15), (0.35, 0.12), (h, 0.14), (h - 0.08, 0.4 * w), (h - 0.02, 0.46 * w), (h + 0.12, 0.4 * w), (h + 0.25, 0.24 * w), (h + 0.31, 0.01)]
    lathe(B, rows, [stem, stem, stem, gill, cap, cap, cap, cap], 0.35)
    uv = lambda p: (0.5 + 0.45 * p[0], 0.5 - 0.45 * p[1])
    for _ in range(4):                                 # boils on the cap
        a = r.uniform(0.2, math.pi - 0.2)
        y = h + r.uniform(0.06, 0.2)
        sb.ball(B, boil, (0.36 * w * math.cos(a), y, 0.35 * y * y + 0.33 * w * math.sin(a)), r.uniform(0.045, 0.075), np.eye(3), {}, uv, 7, 5)
    return m


def thorns(name, seed, horn, boil):
    r = np.random.default_rng(seed)
    m = Mesh(name, OUTLINE, smooth=True)
    B = Plain(m)
    keep, sb.SPIKES[:] = list(sb.SPIKES), []
    sb.SPIKES.append((np.array((0, -0.05, 0.0)), np.array((r.uniform(-0.1, 0.1), 1, 0.45)), 1.05, 0.17))
    for sg in (-1, 1):
        sb.SPIKES.append((np.array((sg * 0.16, -0.04, 0.05)), np.array((sg * r.uniform(0.4, 0.6), 1, 0.6)), r.uniform(0.45, 0.65), 0.11))
    sb.spikes(B, horn, {})
    sb.SPIKES[:] = keep
    for k in range(3):
        sb.ball(B, boil, (r.uniform(-0.25, 0.25), 0.05, 0.17 + r.uniform(0, 0.08)), r.uniform(0.06, 0.09), np.eye(3), {}, lambda p: (0.5 + 0.45 * p[0], 0.5 - 0.45 * p[1]), 7, 5)
    return m


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'fx')
    mats = (Material('spore_stem', sb.strip('1f2d30 394c4a 5d7164 8a9980'), rough=0.9), Material('spore_cap', cap_skin(), rough=0.7),
            Material('spore_gill', color=(0.4, 0.62, 0.25, 1.0), emissive=(0.5, 0.85, 0.32)), Q.glow_mat())
    horn = Material('spore_horn', sb.spike_skin(), rough=0.6)
    root = Node('SporeRing')
    for i, nm in enumerate(('SlabA', 'SlabB', 'SlabC')):
        root.add(Node(nm, toadstool(nm, 5 + i, mats), t=(1.4 * i, 0, 0)))
    for i, nm in enumerate(('PointA', 'PointB')):
        root.add(Node(nm, thorns(nm, 21 + i, horn, mats[3]), t=(4.4 + 1.2 * i, 0, 0)))
    write_glb(os.path.join(out, 'spore_ring.glb'), root, [], indexed=True)
    print('spore_ring.glb')


if __name__ == '__main__':
    main()
