"""Scarab Swarmer in 3D: the skeleton and the clips (its parts are built in `scarab_body.py`).

    python3 tools/models/scarab_rig.py [out_dir]        (needs numpy, scipy, scikit-image, Pillow and bpy)

Writes sand_scarab.glb (default: assets/models/enemies/). Faces +Z; R is +X. The origin is on the floor under it as it would
stand; the game lifts it itself.

    Body                        the whole beetle, turning about its middle
      Shell                     the hump
      Abd0 > Abd1 > Abd2        the belly, one skin over three joints: it curls and lags behind
      Head                      with the eyes and teeth
        HornR/L, JawR/L, FeelerR/L > FeelerR/LTip
      LegFront/Mid/Back R/L > ...Knee > ...Foot
      WingLower/Upper R/L 0..4  each wing a chain of five joints under one skin, so it bows and the tip trails

An insect's body is hard, so apart from the belly and the wings every part is its own rigid mesh: the death crumbles them one by one.

Clips (game names the same): fly; dive_windup (leaves at 0.9 s); dive; crash (0.6 s, the dive ploughing to a stop); stunned
(dazed, loops); rise (0.6 s, takes off again); die (on its back at 0.5 s). The dive's timing is AbDive's.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import scarab_body as sb
from clip_kit import TAU, Curves, ease, jolt
from glb_kit import Anim, Mesh, Node, write_glb
from rig_shapes import Builder

HERE = os.path.dirname(os.path.abspath(__file__))
OUTLINE = 0.004               # the previews' hull outline, metres
FPS = 48                      # keys a second: a wing beats 8 times in one
BEAT = 8.0                    # wing beats a second in flight
FLY, STUN = 2.0, 1.5          # the loops, seconds: whole beats of the wings and whole waves of everything else
SIDES = (('R', 1.0), ('L', -1.0))
LEG_NAMES = tuple(sb.LEGS)
WING_NAMES = tuple(sb.WINGS)


# ===================================================================== turns
def qa(axis, deg):
    h = math.radians(deg) / 2
    return np.array([*(np.asarray(axis, float) * math.sin(h)), math.cos(h)])


def qm(*qs):
    """Turns composed left to right as written: the last is applied first."""
    a = qs[0]
    for b in qs[1:]:
        x1, y1, z1, w1 = a
        x2, y2, z2, w2 = b
        a = np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                      w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])
    return a


X, Y, Z = np.eye(3)


def other(q, sd):
    """A right-hand part's turn as its left-hand twin makes it."""
    return q if sd > 0 else q * (1, -1, -1, 1)


OUT = {}                      # each leg's way out from the body, and the axis that lifts it
for _nm, _pts in sb.LEGS.items():
    _o = np.array((_pts[1][0] - _pts[0][0], 0, _pts[1][2] - _pts[0][2]))
    OUT[_nm] = np.cross(_o / np.linalg.norm(_o), Y)

# ===================================================================== poses
# A leg pose: for front, middle and back: swing (+ forward), lift (+ the knee up), knee (+ folds the shin under), ankle.
LEGS = {'hang': ((14, -2, 16, 26), (4, -4, 12, 30), (-6, -8, -2, 30)),
        'gather': ((30, 6, 62, 52), (16, 2, 66, 56), (12, 0, 66, 50)),
        'reach': ((26, 32, -34, -26), (14, 26, -18, -14), (-20, -16, -24, -10)),
        'trail': ((-62, -26, -14, -22), (-52, -30, -20, -20), (-26, -34, -44, -26)),
        'brace': ((34, 14, -44, 6), (22, 8, -34, 4), (18, -2, -20, 0)),
        'limp': ((14, -24, 4, 24), (-2, -30, 8, 30), (-18, -34, 2, 34)),
        'push': ((-6, -30, -26, -30), (-10, -34, -24, -30), (-16, -38, -34, -30)),
        'curl': ((-18, -58, 88, 84), (0, -62, 92, 86), (26, -58, 92, 80))}
# Channels: pos (metres), rot (x + nose down, y + to its left, z + rolls), abd (curl + under, sideways), head (as rot), horns (+ apart),
# jaw (+ apart), feel (+ up), legs (the 12 above), wings: amp (how far they beat, degrees), up (what they beat about), sweep (+ back),
# twist (+ front edge down), case (how far the wing cases stand up), limp (0..1 beating is lost on its right side)
REST = {'pos': (0, 0, 0), 'rot': (0, 0, 0), 'abd': (0, 0), 'head': (0, 0, 0), 'horns': 0.0, 'jaw': 0.0, 'feel': 0.0, 'legs': LEGS['hang'],
        'amp': 40.0, 'up': 8.0, 'sweep': 20.0, 'twist': -34.0, 'case': 34.0, 'csweep': 26.0}
LAG = {'pos': -0.02, 'rot': 0.0, 'abd': 0.07, 'head': 0.03, 'horns': 0.05, 'jaw': 0.06, 'feel': 0.08, 'legs': 0.04}


def flat(pose):
    return {k: (np.array(LEGS[v] if isinstance(v, str) else v, float).ravel() if k == 'legs' else v) for k, v in pose.items()}


def curves(keys, hits=()):
    return Curves(flat(REST), [(t, flat(p), c) for t, p, c in keys], hits, LAG)


def pose(q, beat, sway=0.0, t=0.0, kick=0.0, per=1.0, limp=0.0):
    """The whole beetle from its channels. beat: how far round the wing beat is (turns). sway: how loosely the legs hang, one wave
    in `per` seconds; kick: how hard they thrash. limp: how much its right wings fail."""
    o = {}
    f = lambda c: float(np.atleast_1d(q[c])[0])
    x, y, z = q['rot']
    o['Body'] = {'t': tuple(q['pos']), 'Q': qm(qa(Y, y), qa(X, x), qa(Z, z))}
    w = lambda k, ph: math.sin(TAU * (k * t / per - ph))
    for i in range(3):
        c, s = q['abd']
        o[f'Abd{i}'] = {'Q': qm(qa(X, -c * (0.24, 0.34, 0.42)[i]), qa(Y, s * (0.25, 0.35, 0.4)[i]))}
    x, y, z = q['head']
    o['Head'] = {'Q': qm(qa(Y, y), qa(X, x), qa(Z, z))}
    for n, sd in SIDES:
        late = 0.0 if sd > 0 else 0.11                  # its two sides never move quite together
        o['Horn' + n] = {'Q': other(qm(qa(Y, f('horns')), qa(X, -0.25 * f('horns'))), sd)}
        o['Jaw' + n] = {'Q': other(qa(Z, f('jaw')), sd)}
        o['Feeler' + n] = {'Q': other(qm(qa(X, -f('feel') + 7 * w(2, 0.3 + late * 2)), qa(Y, 7 * w(3, late * 3))), sd)}
        o[f'Feeler{n}Tip'] = {'Q': qa(X, -0.6 * f('feel') + 14 * w(2, 0.5 + late * 2))}
        for i, nm in enumerate(LEG_NAMES):
            sw, lift, knee, ank = np.asarray(q['legs'])[4 * i:4 * i + 4]
            ph = 0.21 * i + late * (1.0 if i != 1 else 2.6)
            k = lambda n_, d: math.sin(TAU * (n_ * t / per - 1.7 * ph - d))
            a = OUT[nm]
            sw += 4 * sway * w(1, ph) + 16 * kick * k(3, 0.0)
            lift += 5 * sway * w(1, ph + 0.1) + 17 * kick * k(4, 0.1)
            knee += 9 * sway * w(1, ph + 0.22) + 30 * kick * k(4, 0.25)
            ank += 13 * sway * w(1, ph + 0.34) + 32 * kick * k(4, 0.4)
            o[nm + n] = {'Q': other(qm(qa(Y, -sw), qa(a, lift)), sd)}
            o[nm + n + 'Knee'] = {'Q': other(qa(a, -knee), sd)}
            o[nm + n + 'Foot'] = {'Q': other(qa(a, -ank), sd)}
        lost = limp if sd > 0 else 0.25 * limp
        amp, up, sweep, tw = f('amp') * (1 - 0.85 * lost), f('up') - 46 * lost, f('sweep') + 14 * lost, f('twist')
        for nm in WING_NAMES:
            low = nm == 'WingLower'
            a_ = amp if low else 0.2 * amp              # the wing cases are held up, trembling; the wings under them do the work
            u_ = up if low else f('case') - 30 * lost
            for k in range(sb.WING_JOINTS):
                b = math.sin(TAU * (beat - 0.075 * k - late * 0.12))
                v = math.cos(TAU * (beat - 0.075 * k - late * 0.12))
                if k == 0:                              # the front edge leads: it dips on the way down and lifts on the way up
                    r = qm(qa(Y, sweep if low else f('csweep')), qa(Z, u_ + a_ * b), qa(X, (tw if low else 0.6 * tw) - 0.35 * a_ * v))
                else:                                   # and the rest trails, bowing against the stroke
                    r = qm(qa(Z, -a_ * 0.30 * v * (0.7 + 0.2 * k) - (2.0 if low else 1.0)), qa(X, -a_ * 0.12 * v))
                o[f'{nm}{n}{k}'] = {'Q': other(r, sd)}
    return o


# ===================================================================== clips
def fly(t):
    """Hangs from its beating wings: bobbing with a lean to each side, belly pumping, legs dangling, the head searching about."""
    w = lambda n, ph=0.0: math.sin(TAU * (n * t / FLY - ph))
    q = dict(flat(REST))
    b = BEAT * t
    q['pos'] = (0.028 * w(1), 0.03 * w(2, 0.1) - 0.012 * math.sin(TAU * b), 0.012 * w(1, 0.3))
    q['rot'] = (-9 + 3.5 * w(2, 0.32), 3 * w(1, 0.2), -6 * w(1, 0.02))
    q['abd'] = (12 + 9 * w(2, 0.45) + 3 * w(4, 0.1), 7 * w(1, 0.2))
    q['head'] = (9 + 4 * w(2, 0.5), 9 * w(1, 0.55) + 3 * w(3, 0.1), 5 * w(1, 0.25))
    q['horns'], q['jaw'] = 3 * w(2, 0.7), 5 + 6 * w(4, 0.0) + 3 * w(6, 0.3)
    return pose(q, b, 1.0, t, 0.0, FLY / 2)


WIND = 0.9                    # EnemyAbility.WIND_QUICK
DIVE_POSE = dict(pos=(0, 0.02, 0.03), rot=(14, 0, 0), abd=(-14, 0), head=(-6, 0, 0), horns=-7.0, jaw=20.0, feel=-30.0, legs='trail',
                 amp=9.0, up=30.0, sweep=56.0, twist=-52.0, case=40.0, csweep=54.0)


def dive_windup():
    """0.9 s: it sinks and curls up tight, then rears high with everything flung open, tightens, and tips over into the dive."""
    q = curves([(0.0, dict(rot=(-9, 0, 0), abd=(12, 0), head=(9, 0, 0)), 'ease'),
                (0.2, dict(pos=(0, -0.075, 0.0), rot=(9, 0, 3), abd=(52, 0), head=(18, 0, -4), horns=-9.0, jaw=0.0, feel=-15.0, legs='gather', amp=34.0, up=-8.0,
                           sweep=8.0), 'ease'),
                (0.42, dict(pos=(0, 0.09, -0.1), rot=(-30, 0, -2), abd=(64, 0), head=(12, 0, 3), horns=13.0, jaw=20.0, feel=25.0, legs='reach', amp=48.0, up=14.0,
                            sweep=6.0, twist=-52.0, case=58.0, csweep=12.0), 'flow'),
                (0.68, dict(pos=(0, 0.15, -0.2), rot=(-43, 0, 0), abd=(80, 0), head=(26, 0, 0), horns=21.0, jaw=30.0, feel=38.0, amp=56.0, up=18.0, case=66.0), 'ease'),
                (WIND, DIVE_POSE, 'snap')], (WIND,))

    def fn(t):
        c = q(t)
        shake = ease((t - 0.35) / 0.3) * (1 - ease((t - 0.74) / 0.12))              # straining at the top
        c['rot'] = c['rot'] + shake * np.array((1.3 * math.sin(TAU * 11 * t), 0, 2.2 * math.sin(TAU * 9 * t)))
        c['head'] = c['head'] + shake * np.array((0, 0, 3.0 * math.sin(TAU * 9 * t - 1)))
        return pose(c, BEAT * t + 3.0 * t * t, 1 - ease(t / 0.3), t, 0.0, WIND)       # the beat quickens with the buzz
    return fn


DIVE_BEATS = 5                # in the dive's 0.3 s loop


def dive(t):
    """0.3 s loop: a dart, horns closed in front, wings laid back and thrumming, legs and belly streaming behind."""
    q = curves([(0.0, DIVE_POSE, 'ease')])(0.0)
    w = lambda n, ph=0.0: math.sin(TAU * (n * t / 0.3 - ph))
    q['rot'] = q['rot'] + np.array((1.2 * w(2), 0, 5 * w(1)))
    q['abd'] = q['abd'] + np.array((4 * w(2, 0.2), 6 * w(1, 0.3)))
    q['jaw'] = q['jaw'] + 5 * w(2)
    return pose(q, DIVE_BEATS * t / 0.3 + BEAT * WIND + 3 * WIND ** 2, 0.45, t, 0.0, 0.3)


CRASH = 0.6
STUN_POSE = dict(pos=(0, -0.05, 0), rot=(10, 0, 10), abd=(34, 0), head=(24, 0, 10), horns=5.0, jaw=14.0, feel=-22.0, legs='limp', amp=30.0, up=-4.0, sweep=26.0,
                 twist=-26.0, case=12.0, csweep=40.0)


def crash():
    """0.6 s: the dive ploughs to a stop. Its legs shoot out to brake, its tail swings up over its head, it slews round and drops back."""
    q = curves([(0.0, DIVE_POSE, 'ease'),
                (0.1, dict(pos=(0, -0.1, 0.05), rot=(38, -8, -12), abd=(60, 6), head=(-26, 0, -8), horns=16.0, jaw=32.0, feel=40.0, legs='brace', amp=30.0, up=48.0, sweep=2.0,
                           twist=-70.0, case=70.0, csweep=6.0), 'out'),
                (0.26, dict(pos=(0.03, -0.02, 0.02), rot=(24, -16, -26), abd=(-12, -12), head=(14, 10, 14), amp=24.0, up=22.0), 'flow'),
                (0.42, dict(pos=(-0.02, -0.085, 0), rot=(-8, 6, 16), abd=(44, 8), head=(32, -6, 14), horns=0.0, jaw=8.0, feel=-10.0, legs='limp', up=-14.0, sweep=22.0,
                            twist=-26.0, case=20.0, csweep=30.0), 'flow'),
                (CRASH, STUN_POSE, 'ease')])

    def fn(t):
        c = q(t)
        c['rot'] = c['rot'] + np.array((jolt(t, 0.08, 9), 0, jolt(t, 0.1, 8)))
        c['head'] = c['head'] + np.array((jolt(t, 0.13, 13), jolt(t, 0.15, 9), 0))
        return pose(c, BEAT * t, 0.4, t, 0.8 * ease(t / 0.2) * (1 - ease((t - 0.35) / 0.25)), CRASH, stall(0.0) * ease(t / CRASH))
    return fn


def stall(t):
    """How far its right wings have failed: twice a loop they cut out, and catch again."""
    return 0.35 + 0.65 * max(0.0, math.sin(TAU * (2 * t / STUN + 0.05))) ** 1.5


def stunned(t):
    """1.5 s loop: hanging lopsided from wings that cut out and catch again, belly sagging, legs loose, the head lolling."""
    w = lambda n, ph=0.0: math.sin(TAU * (n * t / STUN - ph))
    q = curves([(0.0, STUN_POSE, 'ease')])(0.0)
    s = stall(t) - stall(0.0)
    q['pos'] = q['pos'] + np.array((0.03 * w(1), -0.075 * s + 0.012 * w(2, 0.4), 0.015 * (math.cos(TAU * t / STUN) - 1)))
    q['rot'] = q['rot'] + np.array((6 * w(1, 0.0), 6 * w(1, 0.0), -16 * s + 5 * w(2, 0.0)))
    q['abd'] = q['abd'] + np.array((9 * w(2, 0.0) + 3 * w(4, 0.0), 13 * w(1, 0.0)))
    q['head'] = q['head'] + np.array((7 * w(2, 0.0), 16 * w(1, 0.0), 11 * w(1, 0.0)))
    q['jaw'] = q['jaw'] + 9 * w(2, 0.0)
    return pose(q, BEAT * t, 1.3, t, 0.28, STUN, stall(t))


RISE = 0.6


def rise():
    """0.6 s: it shakes its head clear, tucks and dips, then the wings bite and it heaves itself up."""
    q = curves([(0.0, STUN_POSE, 'ease'),
                (0.2, dict(pos=(0, -0.13, 0), rot=(13, 0, -3), abd=(58, 0), head=(20, 0, 0), horns=-8.0, jaw=0.0, legs='gather', amp=44.0, up=12.0, sweep=8.0, twist=-34.0, case=52.0,
                           csweep=16.0), 'ease'),
                (0.38, dict(pos=(0, 0.07, 0), rot=(-24, 0, 2), abd=(-6, 0), head=(2, 0, 0), horns=9.0, jaw=18.0, feel=12.0, legs='push', amp=60.0, up=2.0, sweep=10.0), 'flow'),
                (RISE, dict(pos=(0, 0, 0), rot=(-9, 0, 0), abd=(12, 0), head=(9, 0, 0), horns=0.0, jaw=5.0, feel=0.0, legs='hang', amp=40.0, up=8.0, sweep=20.0, case=34.0, csweep=26.0), 'ease')])

    def fn(t):
        c = q(t)
        c['head'] = c['head'] + np.array((0, 20 * math.sin(TAU * 6 * t), 9 * math.sin(TAU * 6 * t - 1))) * (1 - ease((t - 0.1) / 0.18)) * ease(t / 0.05)
        return pose(c, BEAT * t + 1.5 * t, 0.5, t, 0.0, RISE, 0.35 * (1 - ease(t / 0.2)))
    return fn


DIE, DIE_LAND = 1.7, 0.5      # the scene's death_thud is DIE_LAND


def die(on_back):
    """1.7 s (Drayton, Dec 20 2026: it curls its legs in with a last twitch, like a real dead beetle): a spasm, the wings fold, it
    rolls over onto its back at 0.5 s, rocks on its shell, and the legs draw in one after another."""
    dead = dict(abd=(26, 0), head=(-18, 8, 6), horns=-10.0, jaw=26.0, feel=-30.0, legs='curl', amp=0.0, up=-13.0, sweep=66.0, twist=-4.0, case=-6.0, csweep=60.0)
    q = curves([(0.0, dict(rot=(-9, 0, 0), abd=(12, 0), head=(9, 0, 0)), 'ease'),
                (0.12, dict(pos=(0, 0.05, 0), rot=(-26, 0, 25), abd=(-24, 8), head=(-22, 0, -10), horns=18.0, jaw=34.0, feel=35.0, legs='reach', amp=34.0, up=30.0, sweep=20.0), 'out'),
                (0.34, dict(pos=(0, on_back * 0.62 + 0.12, 0), rot=(-8, 0, 118), abd=(10, 4), sweep=48.0, up=4.0, amp=16.0, legs='limp'), 'flow'),
                (DIE_LAND, dict(pos=(0, on_back, 0), rot=(4, 0, 186), amp=0.0, up=-12.0, sweep=62.0, twist=-4.0, case=-4.0, csweep=58.0), 'snap'),
                (0.64, dict(pos=(0, on_back + 0.018, 0), rot=(-5, 0, 193), abd=(34, 0), head=(-26, 10, 6)), 'out'),
                (0.84, dict(pos=(0, on_back, 0), rot=(4, 0, 173), **{k: v for k, v in dead.items() if k != 'legs'}), 'ease'),
                (1.02, dict(rot=(2, 0, 184), legs='curl'), 'ease'),
                (1.3, dict(rot=(3, 0, 180)), 'ease'), (DIE, dict(rot=(3, 0, 180)), 'ease')], (DIE_LAND,))

    def fn(t):
        c = q(t)
        tw = lambda a, b, k: k * math.sin(math.pi * min(max((t - a) / (b - a), 0), 1))
        kick = tw(0.0, 0.5, 0.5) + tw(0.6, 0.95, 0.75) + tw(1.08, 1.28, 0.5) + tw(1.36, 1.5, 0.25)
        c['abd'] = c['abd'] + np.array((jolt(t, DIE_LAND, 16) + tw(1.08, 1.28, 10), 0))
        c['head'] = c['head'] + np.array((jolt(t, DIE_LAND, 12), 0, 0))
        o = pose(c, BEAT * t, 0.0, t, kick, 1.0)
        for i, nm in enumerate(LEG_NAMES):              # drawn in one after another
            for n, sd in SIDES:
                d = 0.05 * i + (0.09 if sd < 0 else 0.0)
                late = pose(q(max(t - d, 0)), 0, 0, t, kick, 1.0)
                for part in ('', 'Knee', 'Foot'):
                    o[nm + n + part] = late[nm + n + part]
        return o
    return fn


# ===================================================================== the model
def sand_scarab():
    mats = sb.materials()
    root = Node('SandScarab')
    body = root.add(Node('Body', t=sb.BODY))
    shell = sb.shell_mesh(OUTLINE, mats)
    body.add(Node('Carapace', shell))
    head = body.add(Node('Head', sb.head_mesh(OUTLINE, mats), t=sb.NECK - sb.BODY))
    head.add(Node('Eyes', sb.eyes(OUTLINE, mats)))
    mir = lambda p, sd: np.asarray(p, float) * (sd, 1, 1)
    for n, sd in SIDES:
        head.add(Node('Horn' + n, sb.horn(OUTLINE, sd, mats), t=mir(sb.HORN - sb.NECK, sd)))
        head.add(Node('Jaw' + n, sb.jaw(OUTLINE, sd, mats), t=mir(sb.JAW - sb.NECK, sd)))
        f = head.add(Node('Feeler' + n, sb.feeler(0, OUTLINE, sd, mats), t=mir(sb.FEELER - sb.NECK, sd)))
        f.add(Node(f'Feeler{n}Tip', sb.feeler(1, OUTLINE, sd, mats), t=mir(sb.FEELER_KNEE - sb.FEELER, sd)))
        for nm, pts in sb.LEGS.items():
            up, prev = body, sb.BODY
            for seg, part in enumerate(('', 'Knee', 'Foot')):
                up = up.add(Node(nm + n + part, sb.leg_part(nm, seg, OUTLINE, sd, mats), t=mir(np.array(pts[seg]) - prev, sd)))
                prev = np.array(pts[seg])
    joints, prev, up = [], sb.BODY, body
    for i, p in enumerate(sb.ABD):
        up = up.add(Node(f'Abd{i}', t=p - prev))
        joints.append(up); prev = p
    up.add(Node('Tail', sb.tail(OUTLINE, mats)))
    body.add(Node('Belly', sb.belly_mesh(OUTLINE, [j.name for j in joints]), t=-sb.BODY, skin=joints))
    for nm, w in sb.WINGS.items():
        F, G = np.array(w['front'], float), np.array(w['back'], float)
        ln = np.linalg.norm(F[-1] - (F[0] + G[0]) / 2) * w['size'] / 1150.0
        for n, sd in SIDES:
            joints, up, prev = [], body, sb.BODY
            for k, u in enumerate(sb.SPAN):
                p = np.array(w['hinge']) + (u * ln, 0, 0)
                up = up.add(Node(f'{nm}{n}{k}', t=mir(p - prev, sd)))
                joints.append(up); prev = p
            mesh = Mesh(nm + n, OUTLINE)
            B = Builder(mesh)
            sb.wing(B, mats['wing'], nm, range(sb.WING_JOINTS), sd)
            mesh.binder = B.binder()
            body.add(Node(nm + n, mesh, t=-sb.BODY, skin=joints))
    top = max(p[1] for g in shell.groups.values() for p in g[0])                                # the shell's crest, spines and all
    on_back = top - 0.035 - sb.BODY[1]                                                          # lying on it, the spines a little in the sand
    clips = [('fly', FLY, fly), ('dive_windup', WIND, dive_windup()), ('dive', 0.3, dive), ('crash', CRASH, crash()), ('stunned', STUN, stunned),
             ('rise', RISE, rise()), ('die', DIE, die(on_back))]
    return root, [Anim(n, ln, fn, fps=60 if n == 'dive' else FPS) for n, ln, fn in clips]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = sand_scarab()
    path = os.path.join(out, 'sand_scarab.glb')
    J = write_glb(path, root, anims, indexed=True)
    tris = sum(J['accessors'][p['indices']]['count'] for m in J['meshes'] for p in m['primitives']) // 3
    print(f'sand_scarab.glb  nodes={len(J["nodes"])}  tris={tris} (half of them the preview outline)  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
