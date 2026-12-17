"""Sand Sentry attack effects in the 3D enemy style: faceted, pixel-textured from the sentry's own concept art,
black-outlined. Writes assets/models/fx/sentry_bolt.glb (the bolt it spits) and sentry_shard.glb (one stone spike;
the shockwave ring is a circle of these thrown up from the floor).

Run: python3 sentry_fx.py [out_dir]"""
import math
import os
import sys

import numpy as np

from glb_kit import Anim, Material, Mesh, Node, M, T, Rx, Ry, Rz, write_glb, paint_noise, to_img
from sandstone_enemies import _art_tile

FX_OUTLINE = 0.012


def sentry_bolt():
    """A clot of glowing blood wrapped in three chips of the sentry's red stone, with two drops trailing behind.
    It travels along -Z (Godot forward); the chips roll round that axis."""
    blood = Material('bolt_blood', to_img(paint_noise(8, 8, ['#ff5a3c', '#e0302a', '#ff9a6a', '#b01c22'], [40, 30, 15, 15],
                                                      71, cluster=2)), emissive=(1.0, 0.35, 0.25), emissive_tex=True, rough=0.4)
    stone = Material('bolt_stone', _art_tile((722, 80, 794, 144)))
    core = Mesh('BoltCore', outline=FX_OUTLINE)
    core.rock(blood, 0.13, 3, squash=1.0)
    for k, (z, r) in enumerate(((0.2, 0.065), (0.34, 0.04))):            # drops trailing behind (+Z is behind)
        core.rock(blood, r, 10 + k, T(0, 0, z), squash=1.0)
    chips = Mesh('BoltChips', outline=FX_OUTLINE)
    for k in range(3):
        a = k * math.tau / 3
        chips.rock(stone, 0.075, 20 + k, M(T(math.cos(a) * 0.15, math.sin(a) * 0.15, -0.02), Rz(math.degrees(a))), squash=0.55)
    root = Node('SentryBolt')
    root.add(Node('Core', core), Node('Chips', chips))

    def roll(t):                     # 0.5 s loop
        return {'Chips': {'r': (0, 0, 360 * t / 0.5)}, 'Core': {'s': (1 + 0.08 * math.sin(math.tau * t / 0.25),) * 3}}
    return root, [Anim('roll', 0.5, roll, fps=30)]


def sentry_shard():
    """One spike of the sentry's red stone, ~0.7 m tall, base on the floor at the origin, leaning a little."""
    stone = Material('shard_stone', _art_tile((642, 100, 706, 228)))
    red = Material('shard_red', _art_tile((722, 80, 794, 144)))
    m = Mesh('Shard', outline=FX_OUTLINE)
    shape = np.array([(1.0, 0.0), (0.35, 0.9), (-0.8, 0.55), (-0.75, -0.6), (0.3, -0.95)])
    m.loft(stone, shape, [(0.0, 0.17, 0.15), (0.32, 0.13, 0.11, 0.02, 0.0), (0.55, 0.06, 0.05, 0.05, 0.01)],
           cap_bottom=False, top_peak=(0.08, 0.72, 0.02), cap_mat=red)
    m.rock(red, 0.08, 31, T(0.14, 0.03, 0.1), squash=0.6)                 # broken bits at the foot
    m.rock(stone, 0.06, 32, T(-0.13, 0.02, -0.08), squash=0.6)
    root = Node('SentryShard')
    root.add(Node('Shard', m))
    return root, []


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'fx')
    os.makedirs(out, exist_ok=True)
    for name, fn in (('sentry_bolt', sentry_bolt), ('sentry_shard', sentry_shard)):
        root, anims = fn()
        write_glb(os.path.join(out, name + '.glb'), root, anims, outline_color=(0.1, 0.05, 0.08))
        print(name)


if __name__ == '__main__':
    main()
