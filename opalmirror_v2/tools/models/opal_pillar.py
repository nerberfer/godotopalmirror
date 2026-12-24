"""The Opalbuster boss's crystal pillar (scripts/Enemies/opal_pillar.gd): writes assets/models/fx/opal_pillar.glb.

    PillarA, PillarB    one great six-sided amethyst point, 2.5 m across its corners and 5.6 m tall, a face toward +Z, its edges
                        bevelled, with slimmer ones grown against its foot. Standing on the origin.
    Chunk00 ..          the same point broken: put back at their nodes' places they are the pillar again.

The faces stay flat and bare from 0.9 m up: you kick off them. No textures: shaders/enemy/opal_pillar.gdshader draws the crystal
from the UVs, which are metres. u = 4 x face number + metres from the face's middle, v = metres up; u 2 off a face's middle is an
edge's bevel, and v under -5 is a broken face.

    python3 tools/models/opal_pillar.py [out_dir]"""
import math
import os
import sys

import numpy as np

from glb_kit import Material, Mesh, Node, write_glb
from wisp_body import _tri_uv

RADIUS, HEIGHT = 1.25, 5.6                    # opal_pillar.gd's
FLAT = RADIUS * math.cos(math.pi / 6)
OUTLINE = 0.02
BEVEL = 0.075                                 # m each side of a corner
FOOT = -0.3
LEVELS = [FOOT, 0.95, 1.9, 2.8, 3.75, 4.7]    # where it breaks across
BROKEN = -9.0


def ring(radius, bevel):
    """Twelve points round it, two at each corner: point 2i and 2i+1 end face i (whose normal points i x 60 degrees from +Z)."""
    out = []
    for i in range(6):
        n = np.array([math.sin(i * math.tau / 6), math.cos(i * math.tau / 6)])
        t = np.array([n[1], -n[0]])
        half = radius / 2 - bevel
        flat = radius * math.cos(math.pi / 6)
        out += [n * flat - t * half, n * flat + t * half]
    return np.array(out)


def strip(m, mat, low, high, mid, base=0, foot=0.0):
    """The twelve sides between two rings of points: face, bevel, face, bevel ..."""
    for k in range(12):
        j = (k + 1) % 12
        a, b, c, d = low[k], low[j], high[j], high[k]
        half = np.linalg.norm(b - a) / 2
        side(m, mat, a, b, c, d, half, base + 4.0 * (k // 2) + (2.0 if k % 2 else 0.0), foot, mid)


def side(m, mat, a, b, c, d, half, u, foot, mid):
    ua, ub, uc, ud = (u - half, a[1] - foot), (u + half, b[1] - foot), (u + half, c[1] - foot), (u - half, d[1] - foot)
    _tri_uv(m, mat, a, b, c, ua, ub, uc, mid)
    _tri_uv(m, mat, a, c, d, ua, uc, ud, mid)


def point(m, mat, base, axis, radius, height, seed, bevel, face0):
    """A six-sided point with bevelled edges leaning along `axis`, its shoulders at different heights and its tip off centre."""
    r = np.random.default_rng(seed)
    axis = np.array(axis, float)
    axis /= np.linalg.norm(axis)
    x = np.cross([0, 0, 1.0], axis)
    x = x / np.linalg.norm(x) if np.linalg.norm(x) > 1e-6 else np.array([1.0, 0, 0])
    z = np.cross(x, axis)
    xz = ring(radius, bevel)

    def at(p, y):
        return np.array(base, float) + x * p[0] + z * p[1] + axis * y
    if abs(axis[1] - 1) < 1e-9:                                      # upright: exactly on the axes, faces where the game has them
        x, z = np.array([1.0, 0, 0]), np.array([0, 0, 1.0])
    up = np.repeat(height + r.uniform(-0.09, 0.06, 6) * height, 2)                 # each face ends level
    low, high = [at(p, 0.0) for p in xz], [at(p, u) for p, u in zip(xz, up)]
    mid = at((0, 0), height / 2)
    strip(m, mat, low, high, mid, face0, base[1])
    tip = at(r.uniform(-0.2, 0.2, 2) * radius, height + 1.15 * radius)
    for k in range(12):
        j = (k + 1) % 12
        half = np.linalg.norm(high[j] - high[k]) / 2
        u = face0 + 4.0 * (k // 2) + (2.0 if k % 2 else 0.0)
        _tri_uv(m, mat, high[k], high[j], tip, (u - half, high[k][1] - base[1]), (u + half, high[j][1] - base[1]),
                (u, tip[1] - base[1]), mid)
    return low, high, tip


def pillar(name, seed, mat):
    r = np.random.default_rng(seed)
    m = Mesh(name, OUTLINE)
    low, _, _ = point(m, mat, (0, FOOT, 0), (0, 1, 0), RADIUS, HEIGHT - FOOT, 40 + seed, BEVEL, 0.0)
    root = np.array([0, FOOT - 0.55, 0.0])                            # seen from below while it flies: a broken root
    for k in range(12):
        _tri_uv(m, mat, low[k], low[(k + 1) % 12], root, (low[k][0], BROKEN), (low[(k + 1) % 12][0], BROKEN - 0.4), (0, BROKEN - 1),
                np.array([0, 1.0, 0]))
    corners = r.permutation(6)[:4]
    for i, c in enumerate(corners):                                   # slimmer ones grown into its corners, leaning off it
        a = (c + 0.5) * math.tau / 6
        d = np.array([math.sin(a), 0, math.cos(a)])
        lean = r.uniform(0.1, 0.3)
        point(m, mat, d * RADIUS * 0.95 + [0, FOOT, 0], (d[0] * lean, 1, d[2] * lean), r.uniform(0.2, 0.32),
              r.uniform(0.75, 1.9), seed * 10 + i, 0.03, 24.0 * (i + 1))
    return m


def chunks(mat):
    """The great point in pieces: broken across at LEVELS, each length split into three, every break slanted its own way."""
    r = np.random.default_rng(8)
    xz = ring(RADIUS, BEVEL)
    cuts, hearts = [], []
    for y in LEVELS:
        sx, sz = r.uniform(-0.28, 0.28, 2) if y > FOOT else (0, 0)
        c = r.uniform(-0.25, 0.25, 2)
        cuts.append([np.array([p[0], y + sx * p[0] + sz * p[1], p[1]]) for p in xz])
        hearts.append(np.array([c[0], y + sx * c[0] + sz * c[1], c[1]]))
    tip = np.array([0.1, HEIGHT + 1.3, -0.1])
    out = []

    def add(faces, outer):
        pts = np.array([p for f in faces + outer for p in f[:3]])
        mid = pts.mean(0)
        m = Mesh('Chunk%02d' % len(out), OUTLINE)
        for a, b, c in faces:
            e = (b - a) / max(np.linalg.norm(b - a), 1e-6)                             # laid flat, in metres
            k = np.dot(c - a, e)
            _tri_uv(m, mat, a - mid, b - mid, c - mid, (0, BROKEN), (np.linalg.norm(b - a), BROKEN),
                    (k, BROKEN - np.linalg.norm(c - a - e * k)), np.zeros(3))
        for a, b, c, ua, ub, uc in outer:
            _tri_uv(m, mat, a - mid, b - mid, c - mid, ua, ub, uc, np.zeros(3))
        out.append((m, mid))

    for lv in range(len(LEVELS)):
        low, h0 = cuts[lv], hearts[lv]
        last = lv == len(LEVELS) - 1
        for w in range(1 if last else 3):
            start = 2 * ((lv + 2 * w) % 6)
            n = 12 if last else 4
            broken, outer = [], []
            for k in range(start, start + n):
                k, j = k % 12, (k + 1) % 12
                half = np.linalg.norm(low[j] - low[k]) / 2
                u = 4.0 * (k // 2) + (2.0 if k % 2 else 0.0)
                broken.append((low[k], low[j], h0))
                if last:
                    outer.append((low[k], low[j], tip, (u - half, low[k][1]), (u + half, low[j][1]), (u, tip[1])))
                    continue
                high, h1 = cuts[lv + 1], hearts[lv + 1]
                broken.append((high[k], high[j], h1))
                q = [(low[k], (u - half, low[k][1])), (low[j], (u + half, low[j][1])), (high[j], (u + half, high[j][1])), (high[k], (u - half, high[k][1]))]
                for t in ((0, 1, 2), (0, 2, 3)):
                    outer.append(tuple(q[i][0] for i in t) + tuple(q[i][1] for i in t))
            if not last:
                for k in (start % 12, (start + n) % 12):
                    broken += [(low[k], h0, h1), (low[k], h1, high[k])]
            add(broken, outer)
    return out


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets',
                                                             'models', 'fx')
    mat = Material('pillar_crystal', color=(0.3, 0.14, 0.42, 1), rough=0.5)
    root = Node('OpalPillar')
    for i, nm in enumerate(('PillarA', 'PillarB')):
        root.add(Node(nm, pillar(nm, 3 + i, mat), t=(4.5 * i, 0, 0)))
    for m, mid in chunks(mat):
        root.add(Node(m.name, m, t=tuple(float(v) for v in mid + [0, 0, 4.5])))       # (4.5 m in front, for looking at the file)
    write_glb(os.path.join(out, 'opal_pillar.glb'), root, [], indexed=True)
    print('opal_pillar.glb', 2 + len(LEVELS) * 3 - 2, 'pieces')


if __name__ == '__main__':
    main()
