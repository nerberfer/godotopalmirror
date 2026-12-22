"""The Opalbuster boss's crystal wall (scripts/Enemies/crystal_wall.gd): writes assets/models/fx/crystal_wall.glb.

    WallA, WallB    a slab of great amethyst points grown side by side, 3.4 m wide, 4.3 m tall and 0.7 m thick, its broad
                    faces toward +Z and -Z, small points round its foot. Standing on the origin.

The crystal is the one on his back (`amethyst_kit.quartz_mat`), lit from the root like everything of his that is alive.

    python3 tools/models/crystal_wall.py [out_dir]"""
import os
import sys

import numpy as np

import amethyst_kit
from glb_kit import Mesh, Node, write_glb
from wisp_body import TH, quartz

WIDTH, HEIGHT, THICK = 3.4, 4.3, 0.7          # crystal_wall.gd's
OUTLINE = 0.02
TEXELS = 26.0                                 # a metre: the tile is TH long and the points are tall


def wall(name, seed, mat):
    r = np.random.default_rng(seed)
    m = Mesh(name, OUTLINE)
    n = 5
    edges = np.linspace(-WIDTH / 2, WIDTH / 2, n + 1)
    edges[1:-1] += r.uniform(-0.09, 0.09, n - 1)
    tall = r.permutation([1.0, 0.9, 0.95, 0.84, 0.78])
    for i in range(n):                                               # the great points: their tops uneven, feet in the floor
        x, w = (edges[i] + edges[i + 1]) / 2, edges[i + 1] - edges[i]
        lean = (r.uniform(-0.03, 0.03), 1.0, r.uniform(-0.015, 0.015))
        quartz(m, mat, HEIGHT * tall[i] + 0.15, w * 0.62, lean, (x, -0.15, r.uniform(-0.06, 0.06)), (0, 0, 0), n=6, tip=0.17,
               rr=r.choice([0.0, 0.5]), base_tip=0.02, seed=seed * 10 + i, squash=THICK * 0.5 / (w * 0.62) * 1.08, texels=TEXELS)
    for i in range(4):                                               # slimmer ones in the seams, a step lighter
        s = 1 if i % 2 else -1
        quartz(m, mat, HEIGHT * r.uniform(0.34, 0.66), r.uniform(0.13, 0.18), (r.uniform(-0.05, 0.05), 1.0, s * 0.03),
               (edges[1 + i % (n - 1)], -0.1, s * 0.27), (0, 0, 0), n=6, tip=0.2, rr=r.uniform(0, 1), base_tip=0.02,
               seed=seed * 10 + 20 + i, lift=1, texels=TEXELS)
    for i in range(12):                                              # and a skirt of small ones leaning out of the floor
        s, x = 1 if i % 2 else -1, WIDTH * r.uniform(-0.5, 0.5)
        out = (r.uniform(-0.35, 0.35) + (0.5 if x > 1.4 else -0.5 if x < -1.4 else 0), 1.0, s * r.uniform(0.3, 0.7))
        amethyst_kit.point(m, mat, (x, -0.05, s * 0.3), out, r.uniform(0.07, 0.12), r.uniform(0.35, 0.8), seed * 50 + i)
    return m


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets',
                                                             'models', 'fx')
    mat = amethyst_kit.quartz_mat('wall_crystal', TH * 0.34, 0.8)
    root = Node('CrystalWall')
    for i, nm in enumerate(('WallA', 'WallB')):
        root.add(Node(nm, wall(nm, 3 + i, mat), t=(4.5 * i, 0, 0)))
    write_glb(os.path.join(out, 'crystal_wall.glb'), root, [], indexed=True)
    print('crystal_wall.glb')


if __name__ == '__main__':
    main()
