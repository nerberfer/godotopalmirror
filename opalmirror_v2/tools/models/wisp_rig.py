"""Crystal Wisp in 3D: the Reliquary eye (Drayton picked it, Dec 20 2026, from the three directions in
`wisp_concepts.py`; the first pass, a plain cage round the core, "looked very basic and uninteresting").

    python3 tools/models/wisp_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes crystal_wisp.glb (default: assets/models/enemies/). The geometry is `wisp_concepts.concept_a()`: a pink
core with an eye in it, held in a gyroscope of two crystal rings that turn opposite ways, the sprite's two pink
side shards riding on the rings, a crown of spires, four shoulder clusters, a keel, and three braided ribbon tails.
Every crystal facet is bevelled and the facets that face the core glow pink. Sprite size and place (origin = the
hover origin, core 0.885 m up), facing +Z.

Nodes:
    Body                    everything (bob, tilt)
      Core                  the pink orb
      Eye > Iris, Pupil     the eye (turn Eye to look; scale Pupil to narrow or dilate it)
      Crown > Spire0..3     the spires on top
      Plate0..3             shoulder clusters: front-left, front-right, back-right, back-left
      Keel                  the point under the core
      Gyro0/1 > Spin0/1 > Ring0/1, Shard0/1    the tilted rings (Gyro: tilt, Spin: turn) and their riders
      T0_0..4, T1_.., T2_.. the three tail chains (`EnemyModel.drag_prefix = "T"`)
Clips: float (4 s loop), charge_bolt (the bolt leaves at FIRE 0.55 s), open (1 s loop, the Exposed pose), die.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, write_glb
from wisp_concepts import az, chain_sway, concept_a, merge, qaxis

FIRE = 0.55
PLATE_AZ = [-50, 50, 130, -130]
SPIRES = [(0, 0), (-120, 22), (120, 22), (180, 30)]      # each spire's lean: azimuth, degrees from upright


def ramp(t, a, b):
    return min(1.0, max(0.0, (t - a) / (b - a)))


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a))


def plates(open_, drop=0.0, tilt=0.0):
    """The shoulders swing out from the core (open_ 0..1, in metres x 0.12), dropping and tipping as they go."""
    o = {}
    for i, a in enumerate(PLATE_AZ):
        out = az(a, 1.0, 0.0)
        o['Plate%d' % i] = {'t': tuple(out * 0.12 * open_ + np.array([0, -drop * (1 + 0.4 * (i % 2)), 0])),
                            'Q': qaxis(np.cross([0, 1, 0], out), 25 * open_ + tilt)}
    return o


def spires(lift, splay=0.0):
    o = {'Crown': {'t': (0, 0.12 * lift, 0)}}
    for i, (a, lean) in enumerate(SPIRES):
        if lean:
            out = az(a, 1.0, 0.0)
            o['Spire%d' % i] = {'Q': qaxis(np.cross([0, 1, 0], out), 18 * splay)}
    return o


def tails(t, period, amp, lean=0.0):
    o = {}
    for i in range(3):
        o.update(chain_sway('T%d' % i, 5, t, period, amp, phase=i * 0.8, lean=lean))
    return o


def eye(look_x=0.0, look_y=0.0, pupil=1.0, iris=1.0):
    """pupil: the slit's width (1 rest, < 1 narrowed, > 1 dilated)."""
    return {'Eye': {'r': (look_y, look_x, 0)}, 'Pupil': {'s': (pupil, 1.0, 1.0)}, 'Iris': {'s': (iris, iris, 1.0)}}


def build():
    root, anims = concept_a()

    def float_(t):                  # 4 s loop: a slow bob, the rings turning a full circle each way, the eye looking about
        L = 4.0
        u = t / L
        bob = 0.05 * math.sin(math.tau * 2 * u)
        o = {'Body': {'t': (0, bob, 0), 'r': (2.5 * math.sin(math.tau * u), 0, 3 * math.sin(math.tau * 2 * u + 0.5))},
             'Spin0': {'r': (0, 360 * u, 0)}, 'Spin1': {'r': (0, -360 * u, 0)},
             'Core': {'s': (1 + 0.05 * math.sin(math.tau * 4 * u),) * 3}}
        breathe = 0.15 + 0.15 * math.sin(math.tau * 2 * u)
        return merge(o, eye(10 * math.sin(math.tau * u), 5 * math.sin(math.tau * 2 * u)), plates(breathe),
                     spires(0.1 * math.sin(math.tau * 2 * u + 1)), tails(t, L / 2.5, 1.0))

    def charge_bolt(t):             # the bolt leaves at FIRE: the rings spin up and swing upright to face you like a
        #                             sight, the eye narrows to a slit, the cage flares and the core swells; it spits
        #                             the bolt with a recoil and settles
        ch = ease(ramp(t, 0.0, FIRE - 0.05))
        fire = ramp(t, FIRE, FIRE + 0.05)
        settle = ease(ramp(t, FIRE + 0.1, 1.0))
        pre = ch * (1 - fire)
        recoil = fire * (1 - settle)
        spin = 90 * t + 900 * ch * ch + 300 * fire          # degrees: winding up, still turning after the shot
        tr = 0.008 * math.sin(t * 80) * pre
        o = {'Body': {'t': (tr, 0.02 * pre, -0.05 * pre - 0.12 * recoil), 'r': (-6 * pre + 12 * recoil, 0, 0)},
             'Spin0': {'r': (0, spin, 0)}, 'Spin1': {'r': (0, -spin, 0)},
             'Gyro0': {'r': (26 * pre, 0, -18 * pre)}, 'Gyro1': {'r': (-30 * pre, 0, 24 * pre)},
             'Core': {'s': (1 + 0.25 * pre - 0.15 * recoil,) * 3}}
        return merge(o, eye(pupil=1 - 0.65 * pre + 0.6 * recoil, iris=1 + 0.15 * pre), plates(0.7 * pre + 0.3 * recoil),
                     spires(0.6 * pre, splay=pre), tails(t, 0.6, 0.6 + 0.8 * pre, lean=-8 * pre + 14 * recoil))

    def open_(t):                   # 1 s loop: the Exposed pose: shoulders and spires splayed, the rings slowed and
        #                             tipped back, the eye wide and the core bare and throbbing
        tr = 0.01 * math.sin(t * 55)
        o = {'Body': {'t': (tr, -0.04, 0), 'r': (8, 0, 0)},
             'Spin0': {'r': (0, 60 * t, 0)}, 'Spin1': {'r': (0, -60 * t, 0)},
             'Gyro0': {'r': (18, 0, 0)}, 'Gyro1': {'r': (-18, 0, 0)},
             'Core': {'s': (1.15 + 0.08 * math.sin(math.tau * 3 * t),) * 3}}
        return merge(o, eye(6 * math.sin(math.tau * t), -4, pupil=1.8, iris=1.15), plates(1.0, drop=0.02),
                     spires(0.9, splay=1.0), tails(t, 0.5, 1.4))

    def die(t):                     # 1.6 s: the eye flickers and its pupil swallows the iris, the rings grind to a stop
        #                             and fall slack off their tilt, the cage loosens and sags, the tails go limp;
        #                             the game drops it and crumbles the pieces
        stop = ease(ramp(t, 0.0, 0.9))
        spin = 90 * (t - 0.5 * t * stop)
        flick = 1.0 if (math.sin(t * 45) > -0.2 or t < 0.25) else 0.5
        dil = 1 + 2.5 * ease(ramp(t, 0.2, 1.0))
        dim = (1 - 0.7 * ease(ramp(t, 0.6, 1.4))) * flick
        loose = ease(ramp(t, 0.3, 1.4))
        sh = 0.02 * math.sin(t * 70) * (1 - ramp(t, 0.4, 0.8))
        o = {'Body': {'t': (sh, -0.06 * loose, 0), 'r': (16 * loose, 0, -10 * loose)},
             'Spin0': {'r': (0, spin, 0)}, 'Spin1': {'r': (0, -spin, 0)},
             'Gyro0': {'t': (0.04 * loose, -0.25 * loose, 0), 'r': (-40 * loose, 0, 25 * loose)},
             'Gyro1': {'t': (-0.05 * loose, -0.3 * loose, 0), 'r': (35 * loose, 0, -30 * loose)},
             'Core': {'s': (max(0.05, dim),) * 3}}
        limp = {}
        for i in range(3):
            for k in range(5):
                limp['T%d_%d' % (i, k)] = {'Q': qaxis((1, 0, 0), -12 * loose + (6 + 2 * k) * math.sin(t * 8 - k + i) * (1 - loose))}
        return merge(o, eye(0, -10 * loose, pupil=dil, iris=max(0.05, dim)), plates(0.5 * loose, drop=0.12 * loose,
                     tilt=30 * loose), spires(-0.1 * loose, splay=1.4 * loose), limp)

    return root, [Anim('float', 4.0, float_, fps=30), Anim('charge_bolt', 1.0, charge_bolt, fps=30),
                  Anim('open', 1.0, open_, fps=30), Anim('die', 1.6, die, fps=30)]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..',
                                                             'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = build()
    path = os.path.join(out, 'crystal_wisp.glb')
    write_glb(path, root, anims)
    print('wrote', path)


if __name__ == '__main__':
    main()
