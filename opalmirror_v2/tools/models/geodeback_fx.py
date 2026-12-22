"""The Geodeback's ring attacks in its own materials: writes assets/models/fx/geode_ring.glb, the pieces GeodeRing
(scripts/Visual/geode_ring.gd) lays round a ring by the hundred. Every piece stands on the origin, about 1 m tall, its
broad face toward +Z (outward, away from the Geodeback); the game scales and tips them.

    SlabA, SlabB, SlabC    plates of its shell stone, the heart's glow on the side that lay underneath, points of crystal in it
    PointA, PointB         crystals like the ones on its back, one great and two small to a clump
    Shard                  one crystal pointed at both ends, lying along X (the whirling halo)

    python3 tools/models/geodeback_fx.py [out_dir]"""
import math
import os
import sys

import numpy as np

import amethyst_kit
import geodeback_rig as G
from glb_kit import Material, Mesh, Node, write_glb

OUTLINE = 0.02
PX = G.glb_kit.PX_PER_M


def materials():
    rock = [Material('ring_rock%d' % i, G.img(G.pix_stone(G.STONE, 64, 30 + i, i)), rough=0.95) for i in range(3)]
    crys = amethyst_kit.quartz_mat('ring_crystal', 44.0)               # lit further up than its own: these are the danger
    core = Material('ring_core', G.img(G.pix_glow(G.AMETHYST[1:5], 32, 6)), rough=0.6, emissive=tuple(0.9 * g for g in G.GLOW), emissive_tex=True)
    return rock, crys, core


def face(m, mat, q):
    """A flat facet with its texture laid across it at the game's texel size."""
    q = [np.asarray(p, float) for p in q]
    n = G.norm(np.cross(q[1] - q[0], q[2] - q[0]))
    x = G.norm(np.cross([0, 1.0, 0], n)) if abs(n[1]) < 0.95 else np.array([1.0, 0, 0])
    y = np.cross(n, x)
    m.tri(mat, *q, *[((p @ x) * PX / mat.tw + 0.3, -(p @ y) * PX / mat.th + 0.6) for p in q])


def slab(name, seed, rock, crys, core):
    """A broken plate standing on edge: thick, chipped along the top, bulging outward like the shell it matches.
    (crys None: bare, for sun_fx.py's sandstone.)"""
    r = np.random.default_rng(seed)
    m = Mesh(name, OUTLINE)
    shape = [(0.5, -0.2), (-0.5, -0.2), (-0.6, 0.28), (-0.4, 0.66), (-0.08, 0.95), (0.2, 0.74), (0.55, 0.6), (0.62, 0.2)]
    n, sg = len(shape), 1 if seed % 2 else -1                        # an angular outline: broad foot, broken peak
    rim = [(sg * x * r.uniform(0.86, 1.12), y * r.uniform(0.88, 1.1)) for x, y in shape]
    front = [np.array((x * 0.8, y * 0.88 + 0.03, 0.11)) for x, y in rim]
    edge = [np.array((x, y, 0.03)) for x, y in rim]
    back = [np.array((x * 0.95, y, -0.1)) for x, y in rim]
    top, inner = np.array((0.08 * sg, 0.4, 0.19)), np.array((0.0, 0.42, -0.08))
    for i in range(n):
        j = (i + 1) % n
        up = (front[i][1] + front[j][1]) / 2 > 0.45
        for q, mat, way in (((top, front[i], front[j]), rock[2 if up else 1], (0, 0, 1)), ((inner, back[i], back[j]), core, (0, 0, -1)),
                            ((front[i], edge[i], edge[j]), rock[2 if up else 0], None), ((front[i], edge[j], front[j]), rock[2 if up else 0], None),
                            ((edge[i], back[i], back[j]), rock[1 if up else 0], None), ((edge[i], back[j], edge[j]), rock[1 if up else 0], None)):
            out = np.array(way, float) if way else (sum(q) / 3 - (0, 0.42, 0)) * (1, 1, 0.3)
            if np.cross(q[1] - q[0], q[2] - q[0]) @ out < 0:
                q = (q[0], q[2], q[1])
            face(m, mat, q)
    if crys is None:
        return m
    for _ in range(3):
        p = np.array((r.uniform(-0.3, 0.3), r.uniform(0.3, 0.65), -0.1))
        G.crystal(m, crys, p, G.norm((r.uniform(-0.4, 0.4), r.uniform(0.1, 0.8), -1)), r.uniform(0.045, 0.075), r.uniform(0.16, 0.3), r.uniform(0, 60))
    x = r.uniform(-0.35, 0.35)                                       # and one come through at its foot
    G.crystal(m, crys, np.array((x, 0.05, 0.12)), G.norm((x, 1.0, 0.7)), 0.07, r.uniform(0.3, 0.42), 20)
    return m


def point(name, seed, crys):
    r = np.random.default_rng(seed)
    m = Mesh(name, OUTLINE)
    G.crystal(m, crys, np.zeros(3), G.norm((r.uniform(-0.1, 0.1), 1, r.uniform(0, 0.12))), 0.15, 1.0, 10)
    for sg in (-1, 1):
        G.crystal(m, crys, np.array((sg * 0.13, 0, r.uniform(-0.05, 0.1))), G.norm((sg * r.uniform(0.35, 0.6), 1, r.uniform(0.0, 0.3))),
                  r.uniform(0.07, 0.1), r.uniform(0.38, 0.62), 40 * sg)
    return m


def shard(crys):
    m = Mesh('Shard', OUTLINE)
    G.crystal(m, crys, np.array((-0.08, 0, 0)), np.array((1.0, 0, 0)), 0.13, 0.62, 0)
    G.crystal(m, crys, np.array((0.02, 0, 0)), np.array((-1.0, 0, 0)), 0.115, 0.42, 30)
    return m


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(G.HERE, '..', '..', 'assets', 'models', 'fx')
    rock, crys, core = materials()
    root = Node('GeodeRing')
    for i, nm in enumerate(('SlabA', 'SlabB', 'SlabC')):
        root.add(Node(nm, slab(nm, 5 + i, rock, crys, core), t=(1.4 * i, 0, 0)))
    for i, nm in enumerate(('PointA', 'PointB')):
        root.add(Node(nm, point(nm, 21 + i, crys), t=(4.4 + 1.2 * i, 0, 0)))
    root.add(Node('Shard', shard(crys), t=(7.0, 0.3, 0)))
    write_glb(os.path.join(out, 'geode_ring.glb'), root, [], indexed=True)
    print('geode_ring.glb')


if __name__ == '__main__':
    main()
