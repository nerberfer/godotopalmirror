"""Sand Sentry attack effects in the 3D enemy style: faceted, pixel-textured from the sentry's own concept art,
black-outlined. Writes assets/models/fx/sentry_bolt.glb (the bolt its eye throws) and sentry_shard.glb (one stone spike;
the shockwave ring is a circle of these thrown up from the floor).

Run: python3 sentry_fx.py [out_dir]"""
import math
import os
import sys

import numpy as np

from glb_kit import Anim, Material, Mesh, Node, M, T, Rx, Ry, Rz, write_glb, paint_noise, to_img
import sentry_boss_body as sb
from sandstone_enemies import _art_tile

FX_OUTLINE = 0.012


def sentry_bolt():
    """The Sentry's stare torn loose: a burning eye in a ragged collar of flesh, thorns swept back round it and ropes of
    blood lashing behind. It travels along -Z (Godot forward), looking where it goes."""
    eye = Material('bolt_eye', sb.eye_tex(), rough=0.7, emissive=(1.0, 0.45, 0.3), emissive_tex=True)
    flesh = Material('bolt_flesh', sb.lid_tex(), rough=0.7)
    blood = Material('bolt_blood', to_img(paint_noise(8, 8, ['#ff5a3c', '#e0302a', '#ff9a6a', '#b01c22'], [40, 30, 15, 15],
                                                      71, cluster=2)), emissive=(1.0, 0.35, 0.25), emissive_tex=True, rough=0.4)
    root = Node('SentryBolt')
    root.add(Node('Ball', sb.eyeball('Ball', 0.15, eye), r=(0, 180, 0)))
    collar = Mesh('Collar', outline=FX_OUTLINE)
    collar.ellipsoid(flesh, 0.163, 0.163, 0.13, 10, 6, T(0, 0, 0.075))
    rng = np.random.default_rng(9)
    for k in range(9):                                                   # thorns: out from the rim, bent back by its speed
        a = k * math.tau / 9 + rng.uniform(-0.15, 0.15)
        d, ln = np.array((math.cos(a), math.sin(a), 0)), rng.uniform(0.8, 1.25)
        collar.tube(flesh, [d * 0.12 + (0, 0, 0.03), d * 0.2 + (0, 0, 0.05), d * 0.255 * ln + (0, 0, 0.16), d * 0.23 * ln + (0, 0, 0.32 * ln)],
                    [0.04, 0.034, 0.02, 0.0], 5)
    root.add(Node('Collar', collar))
    lash = {}
    for k in range(5):
        a = k * math.tau / 5 + 0.3
        d, ln = np.array((math.cos(a), math.sin(a), 0)), (1.0, 0.7, 0.9, 0.6, 0.8)[k]
        near, far = Mesh(f'Rope{k}', outline=FX_OUTLINE), Mesh(f'Tip{k}', outline=FX_OUTLINE)
        near.tube(blood, [d * 0.08, d * 0.1 + (0, 0, 0.15), (0, 0, 0.3 * ln)], [0.05, 0.045, 0.034], 5)
        far.tube(blood, [(0, 0, -0.01), (0, 0, 0.16 * ln), (0, 0, 0.36 * ln)], [0.034, 0.022, 0.0], 5)
        rope = root.add(Node(f'Rope{k}', near, t=(0, 0, 0.08)))
        rope.add(Node(f'Tip{k}', far, t=(0, 0, 0.3 * ln)))
        lash[k] = a

    def fly(t):                      # 0.5 s loop
        w = lambda ph: math.sin(math.tau * t / 0.25 - ph)
        out = {'Collar': {'r': (0, 0, 7 * math.sin(math.tau * t / 0.5))}, 'Ball': {'s': (1 + 0.05 * w(0),) * 3}}
        for k, a in lash.items():
            out[f'Rope{k}'] = {'r': (12 * math.sin(a) + 9 * w(k), -12 * math.cos(a) + 9 * w(k + 1.5), 0)}
            out[f'Tip{k}'] = {'r': (18 * w(k + 1.2), 18 * w(k + 2.7), 0)}
        return out
    return root, [Anim('fly', 0.5, fly, fps=30)]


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
