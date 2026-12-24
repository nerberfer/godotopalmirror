"""The Gulping Mossback, the Grotto's Toad boss: the Toad Leaper's own body (`toad_body.py`, `toad_rig.py`) grown old and huge, with
a gullet that hangs to the floor, a sac in each cheek, tusks, a taller crest and more of the Grotto growing on it.

    python3 tools/models/toad_boss_rig.py [out_dir]        (needs what toad_rig.py needs)

Writes toad_boss.glb. Same skeleton as the toad's, plus Jaw > CheekR, CheekL (the sacs: channels cheek_r, cheek_l, 1 full).

Clips (each one's silhouette names its answer):
  hop_back  the gulp: off the floor at 0.3, down at 0.72, flat; then stare (loop), dead still
  snap      the tongue is out at 0.066; then gulp_pull (loop) while it reels you in
  pried     a blow at 0 wedges the jaws open and they strain shut again; spit_out: it gives up, out with you at 0.16
  chomp     the jaws shut on you at 0.1, two chews, spits at 1.0
  smashed   your blow lands at 0: the jaws torn open and the head thrown back; then gagged (loop), then recover
  lash_r, lash_l     that cheek fills and the head twists over it; the tongue leaves at 1.2, sweeps 1.36 to 1.78
  lash2_r, lash2_l   ...and whips back again 2.42 to 2.84
  swipe, swipe_l     the toad's own rake, strike 1.2, and its mirror
  lunge     back on its haunches, mouth shut; it leaves the floor at 1.2, jaws wide: then lunge_air (loop), and bite (shut at 0.05, down at 0.25)
  idle, walk, stunned, die     the toad's
R is +X, the viewer's right when it faces you. The timings are those of AbGulp, AbBossLash and AbLunge.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import toad_body as tb
import toad_rig as tr
from clip_kit import TAU
from glb_kit import Anim, write_glb
from sculpt_kit import finish  # noqa: F401  (toad_body paints through it)

HERE = os.path.dirname(os.path.abspath(__file__))
DENSITY = 80                  # texels a model metre (the toad's is 56): it is drawn nearly twice the toad's size

# ===================================================================== its body
CHEEK = tb.jawed((0.6, 0.82, 0.32))      # at the corner of the lower jaw, and it goes with the jaw
for _s, _k in (('R', 1), ('L', -1)):
    tb.J['Cheek' + _s] = (_k * CHEEK[0], CHEEK[1], CHEEK[2])
    tr.J['Cheek' + _s] = np.array(tb.J['Cheek' + _s], float)
tr.PARENT['Cheek'] = 'Jaw'
tb.BONES += ['CheekR', 'CheekL']
tb.PARTS['Toad'] = (tb.PARTS['Toad'][0], 19000)
tb.PARTS['ToadCheeks'] = (('CheekR', 'CheekL'), 1600)
tb.STONES[:] = [(-0.38, -0.1, 0.27, 0.24, 0.26), (0.36, -0.26, 0.3, 0.27, 0.3), (-0.44, -0.55, 0.24, 0.22, 0.2), (0.36, -0.74, 0.22, 0.2, 0.18),
                (-0.18, -0.92, 0.16, 0.15, 0.13)]
tb.CAPS[:] = [('Chest', -0.42, -0.12, 9, 0.44), ('Chest', 0.3, -0.38, 8, 0.4), ('Hips', 0.04, -0.74, 8, 0.34),
              ('Chest', 0.6, 0.0, 6, 0.26), ('Hips', -0.32, -0.88, 6, 0.24)]

_trunk, _head, _finish = tb.trunk, tb.head, tb.finish


def trunk(s):
    _trunk(s)
    spine = [s.hit((0, 2.1, -0.2 - 0.15 * i), (0, -1, 0), 2) for i in range(6)]
    for i, (p, n) in enumerate(spine):                             # the crest: tall blades between the toad's own thorns, leaning back, one snapped
        if p is None:
            continue
        ln = (0.42, 0.5, 0.2, 0.44, 0.34, 0.24)[i]
        lean = np.array((0.04 * (-1) ** i, 0, -0.5))
        s.claw('Chest' if p[2] > -0.6 else 'Hips', [(*(p - n * 0.05), 0.085), (*(p + (n + lean * 0.4) * ln * 0.5), 0.058),
                                                   (*(p + (n + lean) * ln), 0.03 if ln == 0.2 else 0.008)])


def head(s):
    _head(s)
    s.blob('Throat', (0, 0.42, 0.52), (0.5, 0.3, 0.4), k=0.08)     # the gullet, nearly on the floor
    s.blob('Throat', (0.06, 0.3, 0.46), (0.34, 0.2, 0.3), k=0.06)
    for sd in (-1, 1):
        s.claw('Head', [(sd * 0.62, 1.12, 0.12, 0.07), (sd * 0.82, 1.24, -0.02, 0.05), (sd * 0.98, 1.44, -0.12, 0.028), (sd * 1.02, 1.6, -0.12, 0.007)]
               if sd > 0 else [(sd * 0.62, 1.12, 0.12, 0.07), (sd * 0.82, 1.22, -0.02, 0.055), (sd * 0.92, 1.32, -0.08, 0.036)])      # a horn behind each eye, one broken off
        for x, z, ln in ((0.58, 0.84, 0.36 if sd > 0 else 0.2), (0.74, 0.52, 0.26)):                                       # tusks outside the lip
            p = lambda dx, y, dz: tb.jawed((sd * (x + dx), 0.92 + y, z + dz))
            s.claw('Jaw', [(*p(0, -0.05, 0.02), 0.058), (*p(0.06, ln * 0.5, 0.07), 0.042), (*p(0.05, ln, 0.04), 0.007 if ln > 0.2 else 0.024)])


def _dense(s, name, tris, density, outline, **kw):
    return _finish(s, name, tris, DENSITY, outline, **kw)


tb.trunk, tb.head, tb.finish = trunk, head, _dense

# ===================================================================== posing: the toad's, and the cheeks
tr.REST.update(cheek_r=0.0, cheek_l=0.0)
tr.LAG.update(cheek_r=0.03, cheek_l=0.03)
_value = tr.Curves.value
tr.Curves.value = lambda s, c, t: _value(s, c, t) if c in s.full[0] else np.atleast_1d(s.rest[c])      # the toad's own clips know no cheeks
_pose = tr.pose


SKIN = {}                     # the gullet's and the jaw's own skin (filled in as they are sculpted)
_part = tb.part


def cheeks(order, outline):
    """The two sacs, full: thin pale skin over lumps. The clips shrink them away inside the head (`pose`)."""
    s = tb.Sculpt(tb.VOX, tb.LO, tb.HI, tb.PARTS['ToadCheeks'][0])
    for sd in (-1, 1):
        b, c = 'Cheek' + 'LR'[sd > 0], np.array(CHEEK) * (sd, 1, 1)
        s.blob(b, c, (0.29, 0.3, 0.33), k=0.05)
        for x, y, z, k in ((0.12, 0.16, 0.08, 0.17), (0.14, -0.1, 0.14, 0.18), (0.1, 0.02, -0.17, 0.18)):
            s.blob(b, c + (sd * x, y, z), (k, k, k), k=0.04)
    tb.roughen(s, (), tb.SCALE, 0.5)
    vein = lambda p, n: [('raw', np.abs(tb.noise(p, 0.16, 31)) < 0.07)]
    m, v, f = _dense(s, 'ToadCheeks', 1600, 0, outline, ramps={**tb.RAMPS, 'skin': tb.PALE}, folds=(), scale=tb.SCALE, lift=1.0, zones=vein, sun=(-0.15, 0.9, 0.4))
    j, w, full = tb.weights(s, v, f, order, soft=0.01)
    from scipy.spatial import cKDTree
    near = cKDTree(v)
    pad = ((0, 0), (0, 4 - j.shape[1]))
    m.binder = lambda pos: (np.pad(j[near.query(pos)[1]], pad), np.pad(w[near.query(pos)[1]], pad))
    return m, s, {}


def part(name, *a):
    if name == 'ToadCheeks':
        return cheeks(*a)
    got = _part(name, *a)
    SKIN.update({b: got[2][b][::12] - tr.J[b] for b in ('Throat', 'Jaw') if b in got[2]})
    return got


tb.part = part


def _turn(q):
    x, y, z, w = np.asarray(q, float)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def _under(out):
    """How far its gullet or its chin is through the floor."""
    B = out['Body']
    rb = _turn(B['Q']) * B['s'][0]
    c = B['T'] + rb @ (tr.J['Chest'] - tr.J['Hips'])
    rc = rb @ _turn(out['Chest']['Q'])
    h = c + rc @ (tr.J['Head'] - tr.J['Chest'])
    rj = rc @ _turn(out['Head']['Q'])
    j = h + rj @ (tr.J['Jaw'] - tr.J['Head'])
    rj = rj @ _turn(out['Jaw']['Q'])
    low = min((c + (np.asarray(out['Throat']['T']) + SKIN['Throat'] * out['Throat']['s']) @ rc.T)[:, 1].min(), (j + SKIN['Jaw'] @ rj.T)[:, 1].min())
    return max(0.0, -low)


def pose(**over):
    out = _pose(**over)
    deep = _under(out)
    if deep > 0:                                                    # it lies on the floor, not in it
        b = np.asarray(over.get('body', (0, 0, 0)), float)
        out = _pose(**{**over, 'body': b + (0, deep, 0)})
    for s in 'RL':
        c = float(np.atleast_1d(over.get('cheek_' + s.lower(), 0.0))[0])
        out['Cheek' + s] = {'T': tr.J['Cheek' + s] - tr.J['Jaw'] + np.array(((0.38 * c - 0.16) * tr.SIGN[s], 0.07 * c, 0.14 * c)),
                            's': (0.12 + 1.05 * c,) * 3}
    return out


tr.pose = pose
keyed = tr.keyed


def mirrored(keys):
    """The same keys with right and left swapped."""
    swap = lambda c: c[:-2] + {'_r': '_l', '_l': '_r'}[c[-2:]] if c[-2:] in ('_r', '_l') and c != 'body_r' else c

    def val(c, v):
        if c in ('body_r', 'chest', 'head'):
            return (v[0], -v[1], -v[2])
        return (-v[0], v[1], v[2]) if np.ndim(v) else v
    return [(t, {swap(c): val(c, v) for c, v in p.items()}, k) for t, p, k in keys]


# ===================================================================== clips
FLAT = dict(hand_r=(0.3, 0, 0.12), hand_l=(-0.3, 0, 0.12), foot_r=(0.12, 0, 0), foot_l=(-0.12, 0, 0))
PULL = dict(body=(0, -0.1, 0.1), body_r=(1, 0, 0), chest=(3, 0, 0), head=(-31, 0, 0), jaw=64, throat=0.4, belly=0.06, eyes=0.0, **FLAT)

STILL = dict(body=(0, -0.2, 0.02), body_r=(5, 0, 0), chest=(6, 0, 0), head=(-6, 0, 0), jaw=0, throat=0.25, belly=0.05, eyes=0.0, **FLAT)
hop_back = keyed([            # leaves the floor at 0.3, down at 0.72: it dips at you, throws itself back off its hands, legs coming under it, and lands flat
    (0.0, {}, 'ease'),
    (0.2, {'body': (0, -0.24, 0.16), 'body_r': (9, 0, 0), 'chest': (8, 0, 0), 'head': (-10, 0, 0), 'jaw': 0, 'throat': 0.4, 'eyes': 0.5, 'hand_r': (0.14, 0, 0.16),
            'hand_l': (-0.14, 0, 0.12)}, 'flow'),
    (0.3, {'body': (0, 0.3, -0.12), 'body_r': (-15, 0, 0), 'chest': (-9, 0, 0), 'head': (4, 0, 0), 'throat': 0.0, 'eyes': 0.0, 'hand_r': (0.12, 0.2, 0.3),
           'hand_l': (-0.12, 0.26, 0.26), 'grip_r': 0.4, 'grip_l': 0.4, 'foot_r': (0.04, 0.0, 0.3), 'foot_l': (-0.04, 0.0, 0.26), 'heel_r': 24, 'heel_l': 24}, 'snap'),
    (0.48, {'body': (0, 0.62, -0.1), 'body_r': (-9, 0, 2), 'chest': (-3, 0, 1), 'head': (-2, 0, 0), 'hand_r': (0.24, 0.72, 0.2), 'hand_l': (-0.24, 0.78, 0.16),
            'foot_r': (0.1, 0.62, 0.2), 'foot_l': (-0.1, 0.56, 0.16), 'heel_r': 34, 'heel_l': 32}, 'flow'),
    (0.64, {'body': (0, 0.3, -0.04), 'body_r': (1, 0, 0), 'chest': (2, 0, 0), 'head': (-10, 0, 0), 'hand_r': (0.3, 0.34, 0.16), 'hand_l': (-0.3, 0.38, 0.14),
            'foot_r': (0.12, 0.12, 0.04), 'foot_l': (-0.12, 0.1, 0.02), 'heel_r': 8, 'heel_l': 8}, 'flow'),
    (0.72, dict(STILL, body=(0, -0.34, 0.06), body_r=(8, 0, 0), chest=(10, 0, 0), head=(2, 0, 0), throat=1.0, belly=0.14, eyes=0.8, grip_r=1, grip_l=1, heel_r=0, heel_l=0), 'snap'),
    (0.76, {}, 'hold'),
    (0.88, {'body': (0, -0.15, 0.0), 'body_r': (3, 0, 0), 'chest': (4, 0, 0), 'head': (-8, 0, 0), 'throat': 0.4, 'eyes': 0.0}, 'flow'),
    (1.0, STILL, 'ease')], hits=(0.3, 0.72), jolts=((0.72, 1.0),))

STARE_T = 1.2
def stare(t):
    """A frog with a fly in front of it: nothing moves but the skin of its throat."""
    a = TAU * t / STARE_T
    q = {c: np.array(v, float) for c, v in STILL.items()}
    q['throat'] = 0.25 + 0.16 * math.sin(3 * a)
    q['belly'] = 0.05 + 0.015 * math.sin(a)
    q['body'] = q['body'] + (0, 0.006 * math.sin(a), 0)
    return pose(**q)


snap = keyed([                # out of the stare: the head thrown forward and the jaws apart in two frames, and the tongue is gone
    (0.0, STILL, 'ease'),
    (0.066, dict(PULL, body=(0, -0.14, 0.26), jaw=74, throat=0.0, eyes=1.0), 'snap'),
    (0.1, {}, 'hold'),
    (0.3, PULL, 'ease')], hits=(0.066,), jolts=((0.066, 0.4),))

PULL_T = 0.5
def _haul(w, k):
    s = lambda d: k * math.sin(w - d)
    q = {c: np.array(v, float) for c, v in PULL.items()}
    q['body'] = q['body'] + (0, 0.02 * s(0.8), -0.05 * s(0))
    q['body_r'] = q['body_r'] + (-2.2 * s(0.2), 0, 1.0 * s(0.4))
    q['chest'] = q['chest'] + (-2.5 * s(0.5), 0, 0)
    q['head'] = q['head'] + (-2.5 * s(1.0), 0, 1.5 * s(1.4))
    q['jaw'] = q['jaw'] + 4 * s(1.3)
    q['throat'] = 0.6 + 0.6 * s(1.7)
    q['belly'] = 0.06 + 0.03 * s(1.5)
    q['eyes'] = 0.25 + 0.25 * s(1.9)
    return pose(**q)


def gulp_pull(t):
    """Braced flat, hauling the tongue in by gulps: the throat swallows, the trunk rocks back on each haul, the gape never closes."""
    return _haul(TAU * t / PULL_T, 1.0)


chomp = keyed([               # shut at 0.1; two chews that roll the head; spat at 1.0
    (0.0, PULL, 'ease'),
    (0.1, {'body': (0, -0.02, 0.2), 'body_r': (-2, 0, 0), 'head': (7, 0, 0), 'jaw': 5, 'throat': 0.8, 'eyes': 1.0, 'cheek_r': 0.35, 'cheek_l': 0.35}, 'snap'),
    (0.16, {}, 'hold'),
    (0.32, {'body': (0.03, 0.05, 0.08), 'body_r': (-5, 0, 3), 'chest': (-4, 5, 4), 'head': (-5, 8, 8), 'jaw': 26, 'eyes': 0.3, 'cheek_r': 0.7, 'cheek_l': 0.1}, 'flow'),
    (0.44, {'body': (0.02, -0.04, 0.1), 'body_r': (1, 0, 2), 'chest': (3, 4, 2), 'head': (6, 6, 4), 'jaw': 4, 'eyes': 1.0}, 'snap'),
    (0.6, {'body': (-0.03, 0.05, 0.06), 'body_r': (-5, 0, -3), 'chest': (-4, -5, -4), 'head': (-5, -8, -8), 'jaw': 26, 'eyes': 0.3, 'cheek_r': 0.1, 'cheek_l': 0.7}, 'flow'),
    (0.71, {'body': (-0.02, -0.04, 0.06), 'body_r': (1, 0, -2), 'chest': (3, -4, -2), 'head': (6, -6, -4), 'jaw': 4, 'eyes': 1.0}, 'snap'),
    (0.91, {'body': (0, 0.06, -0.2), 'body_r': (-10, 0, 0), 'chest': (-9, 0, 0), 'head': (8, 0, 0), 'jaw': 2, 'throat': 1.2, 'cheek_r': 0.8, 'cheek_l': 0.8, 'eyes': 0.5}, 'ease'),
    (1.0, {'body': (0, 0.02, 0.24), 'body_r': (1, 0, 0), 'chest': (3, 0, 0), 'head': (-18, 0, 0), 'jaw': 60, 'throat': 0.0, 'cheek_r': 0.0, 'cheek_l': 0.0, 'eyes': 0.0}, 'snap'),
    (1.06, {}, 'hold'),
    (1.34, {'body': (0, -0.06, 0.12), 'body_r': (2, 0, 0), 'chest': (3, 0, 0), 'head': (-4, 0, 2), 'jaw': 24, 'hand_r': (0.1, 0.06, 0.05), 'hand_l': (-0.2, 0, 0.1)}, 'flow'),
    (1.6, {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1, 'throat': 0.2, 'hand_r': (0, 0, 0), 'hand_l': (0, 0, 0),
           'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}, 'ease')],
    hits=(0.1, 1.0), jolts=((0.1, 1.2), (1.0, 0.5)))

STUN_T = 1.8
def gag_pose(t):
    """Slumped with its jaw on the floor: the hips roll round first, the head lolls last; two retches a loop."""
    a = TAU * t / STUN_T
    s = lambda d: math.sin(a - d)
    c = lambda d: math.cos(a - d)
    r = max(0.0, math.sin(2 * a - 0.4)) ** 3
    return dict(body=(0.09 * s(0), -0.12 + 0.05 * r, -0.04 + 0.05 * c(0)), body_r=(1 + 2.5 * c(0.2) - 3 * r, 0, -4 * s(0.2)),
                chest=(2 + 4 * c(0.6) - 5 * r, 5 * s(0.6), -6 * s(0.6)), head=(-19 + 6 * c(1.3) + 8 * r, 8 * s(1.3), -10 * s(1.3)), jaw=56 + 6 * c(1.9) - 8 * r,
                throat=0.4 + 0.9 * r, belly=0.05 + 0.05 * r, eyes=0.5 + 0.35 * r, hand_r=(0.2, 0, 0.1), hand_l=(-0.26, 0, 0.0), foot_r=(0.12, 0, 0), foot_l=(-0.12, 0, 0))


def gagged(t):
    return pose(**gag_pose(t))


SMASH = [                     # your blow lands at 0: jaws torn apart, head and chest thrown up and back over the hips, then it drops
    (0.0, PULL, 'ease'),
    (0.08, {'body': (0.03, 0.12, -0.24), 'body_r': (-15, 3, 3), 'chest': (-14, 6, 5), 'head': (-26, 10, 9), 'jaw': 84, 'throat': 0.0, 'eyes': 1.0,
            'hand_r': (0.3, 0.3, 0.1), 'grip_r': 0.4, 'hand_l': (-0.3, 0.14, 0.06), 'grip_l': 0.7}, 'snap'),
    (0.14, {}, 'hold'),
    (0.34, {'body': (0.07, 0.1, -0.33), 'body_r': (-17, 5, 5), 'chest': (-13, 9, 8), 'head': (-20, 14, 16), 'jaw': 70, 'hand_r': (0.44, 0.42, 0.0)}, 'flow'),
]
smashed = keyed(SMASH + [
    (0.6, {'body': (0.02, -0.2, -0.02), 'body_r': (5, 0, -2), 'chest': (8, 0, -2), 'head': (4, 0, 2), 'jaw': 48, 'throat': 1.0, 'hand_r': (0.24, 0, 0.12), 'grip_r': 1,
           'hand_l': (-0.28, 0, 0.02), 'grip_l': 1}, 'snap'),
    (0.65, {}, 'hold'),
    (0.95, dict(gag_pose(0.0)), 'ease')], hits=(0.08, 0.6), jolts=((0.08, 1.4), (0.6, 1.0)))

WEDGED = dict(PULL, body=(0, -0.06, -0.08), body_r=(-5, 0, 0), chest=(-5, 0, 0), head=(-30, 0, 0), jaw=74, throat=0.2, eyes=0.6)
pried = keyed([               # a blow at 0 knocks the jaws wide and the head off to one side; then they strain shut, in gulps, on whatever holds them
    (0.0, dict(WEDGED, jaw=58), 'ease'),
    (0.07, {'body': (0.03, 0.03, -0.2), 'body_r': (-11, 2, 2), 'chest': (-10, 4, 3), 'head': (-27, 9, 7), 'jaw': 84, 'throat': 0.0, 'eyes': 1.0}, 'snap'),
    (0.12, {}, 'hold'),
    (0.3, dict(WEDGED, jaw=66, head=(-26, -3, -2), throat=0.9), 'flow'),
    (0.42, {'jaw': 69, 'throat': 0.3, 'head': (-27, 2, 2)}, 'flow'),
    (0.66, {'body': (0, -0.1, 0.06), 'body_r': (-1, 0, 0), 'chest': (0, 0, 0), 'head': (-20, -2, -2), 'jaw': 50, 'throat': 1.1, 'eyes': 0.4}, 'flow'),
    (0.8, {'jaw': 53, 'throat': 0.4, 'head': (-21, 2, 1)}, 'flow'),
    (1.1, {'body': (0, -0.12, 0.12), 'head': (-13, 0, 0), 'jaw': 34, 'throat': 1.2, 'eyes': 0.7}, 'flow'),
    (2.4, {'head': (-6, 0, 0), 'jaw': 22, 'throat': 0.8}, 'ease')], hits=(0.07,), jolts=((0.07, 1.0),))

spit_out = keyed([            # it gives up: a heave back, and out with you at 0.16
    (0.0, dict(WEDGED, jaw=36, head=(-14, 0, 0)), 'ease'),
    (0.09, {'body': (0, 0.06, -0.2), 'body_r': (-10, 0, 0), 'chest': (-9, 0, 0), 'head': (4, 0, 0), 'jaw': 20, 'throat': 1.2}, 'flow'),
    (0.16, {'body': (0, 0.02, 0.24), 'body_r': (1, 0, 0), 'chest': (3, 0, 0), 'head': (-18, 0, 0), 'jaw': 64, 'throat': 0.0, 'eyes': 0.0}, 'snap'),
    (0.22, {}, 'hold'),
    (0.5, {'body': (0, -0.06, 0.12), 'body_r': (2, 0, 0), 'head': (-4, 0, 2), 'jaw': 24, 'hand_r': (0.1, 0.06, 0.05), 'hand_l': (-0.2, 0, 0.1)}, 'flow'),
    (0.85, {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1, 'throat': 0.2, 'hand_r': (0, 0, 0), 'hand_l': (0, 0, 0),
            'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}, 'ease')], hits=(0.16,), jolts=((0.16, 0.5),))

recover = keyed([             # hauls its tongue in, shakes its head, swallows
    (0.0, dict(gag_pose(0.0)), 'ease'),
    (0.22, {'body': (0, 0.08, -0.1), 'body_r': (-6, 0, 2), 'chest': (-5, -5, 4), 'head': (-4, -14, 8), 'jaw': 34, 'eyes': 0.6}, 'flow'),
    (0.38, {'body': (0, 0.07, -0.08), 'chest': (-4, 6, -4), 'head': (-2, 16, -9), 'jaw': 22}, 'flow'),
    (0.54, {'chest': (-3, -4, 3), 'head': (0, -11, 6), 'jaw': 12}, 'flow'),
    (0.72, {'body': (0, -0.03, 0), 'body_r': (0, 0, 0), 'chest': (2, 0, 0), 'head': (8, 0, 0), 'jaw': 0, 'eyes': 1.0, 'throat': 1.1}, 'snap'),
    (1.0, {'body': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1, 'eyes': 0.0, 'throat': 0.2, 'belly': 0.0, 'hand_r': (0, 0, 0), 'hand_l': (0, 0, 0),
           'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}, 'ease')], hits=(0.72,), jolts=((0.72, 0.5),))

COIL = {'body': (0.12, 0.1, -0.08), 'body_r': (-5, 6, 3), 'chest': (-5, 8, 5), 'head': (0, 10, 9), 'cheek_r': 1.1, 'jaw': 0, 'throat': 0.0}
OVER = {'body': (-0.13, 0.08, 0.05), 'body_r': (-4, -12, 6), 'chest': (-3, -18, 8), 'head': (-6, -30, 9)}
LASH = [                      # the head twists over the cheek that fills; the tongue leaves at 1.2 on that side and sweeps to the other
    (0.0, {}, 'ease'),
    (0.22, {'body': (-0.07, -0.05, 0.0), 'body_r': (2, -5, 3), 'chest': (3, -8, 4), 'head': (4, -12, 5), 'throat': 0.9, 'jaw': 0}, 'flow'),
    (0.62, dict(COIL, body_r=(-4, 4, 2), chest=(-4, 6, 3), head=(0, 7, 6), cheek_r=0.75, throat=0.4, hand_l=(-0.05, 0.18, 0.06), grip_l=0.6), 'flow'),
    (1.12, dict(COIL, hand_l=(-0.05, 0.22, 0.04)), 'ease'),
    (1.2, {'body': (0.1, 0.08, 0.04), 'body_r': (-4, 11, -6), 'chest': (-3, 17, -8), 'head': (-7, 31, -9), 'jaw': 44, 'cheek_r': 0.1, 'hand_l': (-0.1, 0, 0.1), 'grip_l': 1}, 'snap'),
    (1.36, {'jaw': 40, 'cheek_r': 0.0}, 'ease'),
    (1.57, {'body': (0, 0.05, 0.08), 'body_r': (-3, 0, 0), 'chest': (-3, 0, 0), 'head': (-8, 0, 0), 'hand_r': (0.04, 0.1, 0.06)}, 'flow'),
    (1.78, dict(OVER, hand_r=(0.05, 0.2, 0.1), grip_r=0.6), 'flow'),
]
lash_keys = LASH + [
    (1.92, {'head': (-4, -34, 10), 'jaw': 34}, 'out'),
    (2.12, {'body': (-0.04, -0.04, 0), 'body_r': (1, -4, 2), 'chest': (2, -6, 2), 'head': (6, -8, 2), 'jaw': 0, 'eyes': 1.0, 'throat': 0.8, 'hand_r': (0, 0, 0), 'grip_r': 1}, 'flow'),
    (2.4, {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1, 'eyes': 0.0, 'throat': 0.2, 'hand_l': (0, 0, 0)}, 'ease')]
lash2_keys = LASH + [         # the tongue stays out: it hangs on the far side, draws back a little further, then comes again
    (1.96, {'head': (-4, -36, 11), 'jaw': 36, 'body': (-0.16, 0.06, 0.0)}, 'out'),
    (2.32, {'body': (-0.18, 0.09, -0.06), 'body_r': (-6, -14, 8), 'chest': (-5, -21, 10), 'head': (-4, -40, 13), 'jaw': 42, 'hand_r': (0.06, 0.26, 0.06)}, 'ease'),
    (2.42, {'body_r': (-5, -13, 6), 'chest': (-3, -19, 8), 'head': (-7, -34, 9)}, 'ease'),
    (2.63, {'body': (0, 0.05, 0.08), 'body_r': (-3, 0, 0), 'chest': (-3, 0, 0), 'head': (-8, 0, 0), 'hand_r': (0.04, 0, 0.06), 'grip_r': 1}, 'flow'),
    (2.84, {'body': (0.12, 0.07, 0.05), 'body_r': (-4, 12, -6), 'chest': (-3, 18, -8), 'head': (-6, 30, -9), 'hand_l': (-0.05, 0.16, 0.08), 'grip_l': 0.7}, 'flow'),
    (2.98, {'head': (-4, 33, -10), 'jaw': 34}, 'out'),
    (3.18, {'body': (0.04, -0.04, 0), 'body_r': (1, 4, -2), 'chest': (2, 6, -2), 'head': (6, 8, -2), 'jaw': 0, 'eyes': 1.0, 'throat': 0.8, 'hand_l': (0, 0, 0), 'grip_l': 1}, 'flow'),
    (3.46, {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1, 'eyes': 0.0, 'throat': 0.2, 'hand_r': (0, 0, 0)}, 'ease')]
lash = lambda keys, two=False: keyed(keys, hits=(1.2,), jolts=((1.2, 0.4),) + (((2.42, 0.3),) if two else ()))

LUNGE = [                     # it leaves the floor at 1.2: a nod forward, then back onto its haunches with its chin tucked and its mouth shut, and out of it jaws first
    (0.0, {}, 'ease'),
    (0.16, {'body': (0, 0.05, 0.09), 'body_r': (3, 0, 0), 'chest': (3, 0, 0), 'head': (-5, 0, 0), 'jaw': 4}, 'flow'),
    (0.56, {'body': (0.03, -0.16, -0.5), 'body_r': (-17, 0, 2), 'chest': (-8, 0, 1), 'head': (17, 0, 0), 'jaw': 0, 'throat': 0.5, 'eyes': 0.2, 'hand_r': (0.05, 0, 0.1),
            'hand_l': (-0.05, 0, 0.06)}, 'flow'),
    (1.02, {'body': (-0.02, -0.24, -0.72), 'body_r': (-23, 0, -1), 'chest': (-12, 0, 0), 'head': (25, 0, 0), 'jaw': 3, 'throat': 0.9, 'eyes': 0.35}, 'ease'),
    (1.13, {'body': (0, -0.32, -0.8), 'body_r': (-19, 0, 0), 'chest': (-8, 0, 0), 'head': (22, 0, 0), 'jaw': 14}, 'ease'),
    (1.2, dict(tr.AIR, body=(0, 0.42, 0.3), body_r=(-9, 0, 0), head=(-20, 0, 0), jaw=60, throat=0.2, eyes=0.0, foot_r=(0, 0, -0.5), foot_l=(0, 0, -0.5), heel_r=44, heel_l=44), 'snap'),
    (1.3, dict(tr.AIR, head=(-24, 0, 0), jaw=76), 'out')]
lunge = keyed(LUNGE, hits=(1.2,), jolts=((1.2, 0.5),))


def lunge_air(t):
    """Stretched out, mouth first and gaping."""
    w = TAU * t / 0.6
    q = {k: np.array(v, float) for k, v in tr.AIR.items()}
    f, g = math.sin(w), math.sin(w - 1.2)
    q['body_r'] = q['body_r'] + (2 * f, 0, 4 * g)
    q['head'] = q['head'] + (-1.5 * f, 0, 3 * g)
    for i, s in enumerate('rl'):
        k = math.sin(w - 0.9 * i)
        q['hand_' + s] = q['hand_' + s] + (0.04 * k * (1 - 2 * i), 0.06 * k, 0.03 * f)
        q['foot_' + s] = q['foot_' + s] + (0, 0.06 * k, 0.05 * g)
    q['head'] = q['head'] + (-16, 0, 0)
    q['jaw'] = 76 + 4 * g
    return pose(**q)


bite = keyed([                # the jaws shut at 0.05, it drops to the floor behind them at 0.25, one shake of the head, and it gathers itself
    (0.0, dict(tr.AIR, head=(-24, 0, 0), jaw=76), 'ease'),
    (0.05, {'head': (9, 0, 0), 'jaw': 0, 'chest': (4, 0, 0), 'body': (0, 0.45, 0.3), 'eyes': 1.0, 'throat': 0.5}, 'snap'),
    (0.14, {'body': (0, 0.28, 0.24), 'head': (11, 0, 0), 'hand_r': (0.14, 0.22, 0.24), 'hand_l': (-0.14, 0.26, 0.2), 'grip_r': 0.8, 'grip_l': 0.8,
            'foot_r': (-0.05, 0.1, -1.1), 'foot_l': (0.05, 0.06, -1.0), 'heel_r': 50, 'heel_l': 48}, 'flow'),
    (0.25, {'body': (0, -0.2, 0.09), 'body_r': (5, 0, 0), 'chest': (7, 0, 0), 'head': (8, 0, 0), 'jaw': 9, 'throat': 1.0, 'belly': 0.12, 'hand_r': (0.12, 0, 0.12),
            'hand_l': (-0.12, 0, 0.12), 'grip_r': 1, 'grip_l': 1, 'foot_r': (0.06, 0, 0), 'foot_l': (-0.06, 0, 0), 'heel_r': 0, 'heel_l': 0}, 'snap'),
    (0.31, {}, 'hold'),
    (0.5, {'body': (0.03, 0.04, 0.0), 'body_r': (-2, 2, -1.5), 'chest': (-3, 6, 4), 'head': (-3, 12, 7), 'jaw': 5, 'throat': 0.4, 'belly': 0.0, 'eyes': 0.0}, 'flow'),
    (0.68, {'body': (-0.03, 0.03, -0.01), 'body_r': (0, -1, 1.5), 'chest': (-1, -5, -3), 'head': (2, -9, -5), 'jaw': 1, 'hand_r': (0.05, 0.08, 0.05), 'grip_r': 0.7,
            'hand_l': (0, 0, 0)}, 'flow'),
    (0.95, {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1, 'throat': 0.12, 'hand_r': (0, 0, 0), 'grip_r': 1,
            'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}, 'ease')], hits=(0.05, 0.25), jolts=((0.05, 0.6), (0.25, 1.0)))


# the toad's swipe, mirrored: its keys are inside `tr.swipe`, so the poses themselves are turned over
def swipe_l(t):
    p, out = tr.swipe(t), {}
    M = np.diag((-1.0, 1.0, 1.0))
    for k, v in p.items():
        name = k[:-1] + {'R': 'L', 'L': 'R'}[k[-1]] if k[-1] in 'RL' and k[0] != '_' else k
        w = dict(v) if isinstance(v, dict) else v
        if isinstance(v, dict):
            if 'T' in v:
                w['T'] = M @ np.asarray(v['T'], float)
            if 'Q' in v:
                x, y, z, q = np.asarray(v['Q'], float)
                w['Q'] = np.array((x, -y, -z, q))
        elif np.shape(v) == (3, 3):
            w = M @ v @ M
        elif not k.startswith('_cap'):
            w = M @ np.asarray(v, float)
        out[name] = w
    for i, (b, at) in enumerate(tr.CAPS):                          # (the caps don't stand in mirrored places)
        out['_cap%d' % i] = p['_cap%d' % i] * (-1, 1, 1) + (2 * at[0], 0, 0)
    return out


CLIPS = [('idle', tr.IDLE_T, tr.idle, True), ('walk', tr.WALK_T, tr.walk, True),
         ('hop_back', 1.0, hop_back, False), ('stare', STARE_T, stare, True), ('snap', 0.3, snap, False), ('gulp_pull', PULL_T, gulp_pull, True),
         ('pried', 2.4, pried, False), ('spit_out', 0.85, spit_out, False), ('chomp', 1.6, chomp, False),
         ('smashed', 0.95, smashed, False), ('gagged', STUN_T, gagged, True), ('recover', 1.0, recover, False),
         ('lash_r', 2.4, lash(lash_keys), False), ('lash_l', 2.4, lash(mirrored(lash_keys)), False),
         ('lash2_r', 3.46, lash(lash2_keys, True), False), ('lash2_l', 3.46, lash(mirrored(lash2_keys), True), False),
         ('swipe', 2.0, tr.swipe, False), ('swipe_l', 2.0, swipe_l, False),
         ('lunge', 1.3, lunge, False), ('lunge_air', 0.6, lunge_air, True), ('bite', 0.95, bite, False),
         ('stunned', tr.STUN_T, tr.stunned, True), ('die', 2.6, tr.die, False)]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root = tr.build()
    root.name = 'ToadBoss'
    anims = [Anim(n, ln, tr.springy(fn, ln, loop), fps=tr.FPS) for n, ln, fn, loop in CLIPS]
    path = os.path.join(out, 'toad_boss.glb')
    G = write_glb(path, root, anims, indexed=True)
    print(f'toad_boss.glb  nodes={len(G["nodes"])}  {os.path.getsize(path) // 1024} KB  clips={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
