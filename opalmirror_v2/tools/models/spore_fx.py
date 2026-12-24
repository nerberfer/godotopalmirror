"""The Sporemother's ring in her own flesh: writes assets/models/fx/spore_ring.glb, the pieces GeodeRing (AbPufferDrop.SKIN) heaves up round her.
The same piece names as geodeback_fx.py. Each stands on the origin, about 1 m tall, facing +Z.

    SlabA, SlabB, SlabC    swollen toadstools leaning outward, dark caps with glowing gills
    PointA, PointB         her lime thorns, one great and two small, with a few boils at their foot

And assets/models/fx/spore_cap.glb, the toadstool cap she throws like a saw (SporeCap): 1.95 m to its rim, origin at the rim's height, thorns bent
the way it spins (anticlockwise from above), glowing gills under it.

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


# ---------------------------------------------------------------- the cap she throws
CAP_R, CAP_H = 1.95, 0.66
CAP_PX = 104                                           # texture pixels across it


def _across():
    """Every pixel of a square laid over the cap: x, z in rim radii, the distance from the middle, the angle."""
    y, x = np.mgrid[0:CAP_PX, 0:CAP_PX]
    X, Z = ((x + 0.5) / CAP_PX - 0.5) / 0.48, ((y + 0.5) / CAP_PX - 0.5) / 0.48
    return X, Z, np.hypot(X, Z), np.arctan2(Z, X)


def _uv(p):
    return 0.5 + 0.48 * p[0] / (CAP_R * 1.03), 0.5 + 0.48 * p[2] / (CAP_R * 1.03)


def cap_top():
    """Her dark hide, mottled, streaked toward a ragged pale rim, with torn patches of an old veil stuck to it."""
    from PIL import Image
    from scipy import ndimage
    rng = np.random.default_rng(29)
    X, Z, d, a = _across()
    ramp = np.array(sb.hx('0f2224 16302f 1f4340 2a574c 3a6e58 558a60 7eaa6b b0c681'))
    n = ndimage.gaussian_filter(rng.random(d.shape), 2.2, mode='wrap')
    val = 3.4 - 2.3 * d + 22 * (n - n.mean()) + rng.normal(0, 0.3, d.shape)
    val += 0.7 * np.sin(23 * a + 3 * np.sin(3 * a)) * np.clip(d - 0.35, 0, 1)                      # streaks down to the rim
    val += 3.0 * (d > 0.93 + 0.03 * np.sin(17 * a) + 0.02 * np.sin(29 * a + 1))
    img = ramp[np.clip(np.round(val), 0, 7).astype(int)]
    veil = np.array(sb.hx('5b6a4c 8f9a6a bcc48c e2e6b6'))
    for _ in range(46):
        r, w = math.sqrt(rng.uniform(0.0, 0.8)), rng.uniform(0, math.tau)
        q = np.hypot(X - r * math.cos(w), Z - r * math.sin(w)) / (rng.uniform(0.035, 0.1) * (1.15 - 0.5 * r))
        q += 0.25 * np.sin(5 * np.arctan2(Z - r * math.sin(w), X - r * math.cos(w)) + r * 40)
        img[q < 1.25] = ramp[0]
        for lim, c in ((1.0, 0), (0.85, 1), (0.6, 2), (0.3, 3)):
            img[q < lim] = veil[c]
    return Image.fromarray(img.astype(np.uint8))


def cap_gills():
    """Gills running out from the stem, twice as many past half way: bright edges, dark between, and brightest nearest the stem."""
    from PIL import Image
    rng = np.random.default_rng(31)
    X, Z, d, a = _across()
    ramp = np.array(sb.hx('0c1c12 17351a 2b5a22 4f8a2e 86c344 bdee68 eaffb0'))
    n = np.where(d < 0.3, 14, np.where(d < 0.62, 28, 56))
    val = 3.1 + 2.4 * np.cos(n * (a + 0.12 * np.sin(5 * d + 1))) - 1.6 * d + rng.normal(0, 0.25, d.shape)
    val += 2.0 * np.exp(-((d - 0.17) / 0.08) ** 2)
    val = np.where(d > 0.95, 1.0, val)
    return Image.fromarray(ramp[np.clip(np.round(val), 0, 6).astype(int)].astype(np.uint8))


def cap(mats):
    """One cap: a dome with a lip curling under, the gills a shallow hollow, the torn stub of the stem, thorns all round."""
    top, gills, stem, boil = mats
    horn = Material('spore_cap_thorn', sb.strip('2c5a3a 4d8034 7eb43c b4dc58 e4f7a8'), rough=0.6)
    rng = np.random.default_rng(37)
    m = Mesh('Cap', OUTLINE, smooth=True)
    B, sides = Plain(m), 40
    wob = lambda k: 1 + 0.022 * math.sin(math.tau * 5 * k / sides + 1) + 0.014 * math.sin(math.tau * 9 * k / sides)
    at = lambda h, r, k: np.array((math.cos(math.tau * k / sides) * r * wob(k), h + 0.03 * math.sin(math.tau * 3 * k / sides) * r / CAP_R,
                                   math.sin(math.tau * k / sides) * r * wob(k)))

    def turned(rows, mat, up):
        for (h0, r0), (h1, r1) in zip(rows, rows[1:]):
            for k in range(sides):
                q = [at(h0, r0, k), at(h0, r0, k + 1), at(h1, r1, k + 1), at(h1, r1, k)]
                inside = sum(q) / 4 * (0.5, 0, 0.5) + (0, -3.0 * up, 0)
                for t in ((0, 1, 2), (0, 2, 3)):
                    B.tri(mat, *[q[i] for i in t], *[_uv(q[i]) for i in t], outward_from=inside)
    dome = [(-0.07, CAP_R * 0.955), (-0.045, CAP_R)] + [(CAP_H * math.sin(u) ** 0.9, CAP_R * max(math.cos(u) ** 0.8, 0.002)) for u in np.linspace(0.06, math.pi / 2, 9)]
    turned(dome, top, 1)
    turned([(-0.07, CAP_R * 0.955), (0.03, CAP_R * 0.8), (0.1, CAP_R * 0.5), (0.07, CAP_R * 0.2), (0.02, CAP_R * 0.15)], gills, -1)
    n = 12
    stub = [(0.06, 0.34), (-0.08, 0.25), (-0.19, 0.24), (-0.25, 0.2), (-0.17, 0.02)]                 # torn off short: under it you still fit
    for i, ((h0, r0), (h1, r1)) in enumerate(zip(stub, stub[1:])):
        for k in range(n):
            pt = lambda h, r, j: np.array((math.cos(math.tau * j / n) * r, h - (0.05 * (j % 2) if h < -0.2 else 0), math.sin(math.tau * j / n) * r))
            q = [pt(h0, r0, k), pt(h0, r0, k + 1), pt(h1, r1, k + 1), pt(h1, r1, k)]
            for t in ((0, 1, 2), (0, 2, 3)):
                B.tri(stem, *[q[e] for e in t], *[(0.5, 0.1 + 0.2 * (i + (e > 1))) for e in t], outward_from=np.array((0, (h0 + h1) / 2 + (0.3 if i == 3 else 0), 0)))
    keep, sb.SPIKES[:] = list(sb.SPIKES), []
    for k in range(13):                                # the thorns: long, hooked the way it spins
        a = math.tau * (k + rng.uniform(-0.14, 0.14)) / 13
        out, way = np.array((math.cos(a), 0, math.sin(a))), np.array((math.sin(a), 0, -math.cos(a)))
        big = k % 3 != 1
        sb.thorn(B, horn, out * CAP_R * 0.93 + (0, 0.02, 0), out + 0.35 * way, 0.13 if big else 0.09, rng.uniform(0.5, 0.62) if big else 0.34, {},
                 curl=1.1 * way + (0, -0.05, 0), n=5, sides=6)
    sb.SPIKES[:] = keep
    for _ in range(9):                                 # boils
        a, r = rng.uniform(0, math.tau), CAP_R * rng.uniform(0.35, 0.85)
        h = CAP_H * math.sin(math.acos((r / CAP_R) ** 1.25)) ** 0.9
        sb.ball(B, boil, (r * math.cos(a), h - 0.01, r * math.sin(a)), rng.uniform(0.06, 0.12), np.eye(3), {},
                lambda p: (0.5 + 0.45 * p[0], 0.5 - 0.45 * p[1]), 8, 6)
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
    root = Node('SporeCap')
    root.add(Node('Cap', cap((Material('spore_cap_top', cap_top(), rough=0.7), Material('spore_cap_gills', cap_gills(), rough=0.8, emissive=(0.8, 0.8, 0.8),
                                                                                    emissive_tex=True), mats[0], mats[3]))))
    write_glb(os.path.join(out, 'spore_cap.glb'), root, [], indexed=True)
    print('spore_ring.glb, spore_cap.glb')


if __name__ == '__main__':
    main()
