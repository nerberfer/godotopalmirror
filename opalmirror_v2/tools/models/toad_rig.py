"""Toad Leaper in 3D: the sculpted body (`toad_body.py`) on its skeleton, and its clips.

    python3 tools/models/toad_rig.py [out_dir]        (needs numpy, Pillow, scipy, scikit-image and bpy)

Writes toad_leaper.glb (default: assets/models/enemies/). Faces +Z, origin on the floor. R is +X, the viewer's right.

    Body                     the whole toad: where it is and how it leans, turning about the hips
      Hips, Belly            the rump; the belly, which lags behind on a spring
      ThighR > ShinR > FootR (and L)      solved so a planted foot stays planted
      Chest
        Throat               the sac: it fills for a croak and lags like the belly
        Caps*, Tufts*        the stalks sway after the body, a clump at a time; the moss hangs from it
        Head > Jaw           the jaw is sculpted JAW_REST degrees open and turned shut by the clips
             > EyeR, EyeL    they sink into the head when it blinks or gulps, as a toad's do
        ArmR > ForeR > HandR (and L)

Clips (game names in brackets): idle, walk, tongue [tongue] strike 1.0, hop_windup [charge_windup] leaves the ground 1.0,
hop_air [charge], land [land], swipe [swipe] strike 1.2, stunned, die (bursts at 2.5). The tongue's
wind-up rears him up on his hind legs, mouth open at your head's height (Drayton, Dec 29 2026: low, it looked like a jump). His jaw hangs a little open even at rest (HANG).
He rests with his belly on the floor, so he has no height to crouch from: the belly flattens as he sinks (`grounded`), and
the wind-ups read by what they lift: the whole toad for the tongue, the throat for the hop, one arm for the swipe.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import toad_body as tb
from clip_kit import FPS, TAU, Curves, ease, jolt
from glb_kit import Anim, Node, Rx, Ry, Rz, mat_to_quat, write_glb

HERE = os.path.dirname(os.path.abspath(__file__))
OUTLINE = 0.02                # the previews' hull outline, metres
J = {k: np.array(v, float) for k, v in tb.J.items()}
SIGN = {'R': 1.0, 'L': -1.0}
BALL = {s: np.array((SIGN[s] * tb.TOES[0], 0.0, tb.TOES[2])) for s in 'RL'}       # the foot turns about it, heel down...
TIPS = {s: np.array((SIGN[s] * 1.25, 0.0, 0.1)) for s in 'RL'}                    # ...or about the toes' ends, heel up
PARENT = {'Hips': 'Body', 'Belly': 'Body', 'Chest': 'Body', 'Head': 'Chest', 'Throat': 'Chest', 'Jaw': 'Head',
          'Thigh': 'Body', 'Shin': 'Thigh', 'Foot': 'Shin', 'Arm': 'Chest', 'Fore': 'Arm', 'Hand': 'Fore'}

# ===================================================================== posing
# Channels: body (xyz m), body_r, chest, head (xyz degrees: x+ tips forward, y+ turns to the viewer's right, z+ rolls
# counter-clockwise), jaw (degrees open), throat and belly (how much fuller), eyes (1 sunk), hand_*, foot_* (xyz m from
# where they stand at rest), grip_* (1 the hand lies flat on the floor, 0 it follows the arm), heel_* (degrees up).
REST = {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1.0, 'throat': 0.0, 'belly': 0.0,
        'eyes': 0.0, 'bloat': 0.0, 'hand_r': (0, 0, 0), 'hand_l': (0, 0, 0), 'grip_r': 1.0, 'grip_l': 1.0,
        'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0), 'heel_r': 0.0, 'heel_l': 0.0}
HANG = 13.0                   # degrees the jaw hangs open at 'jaw' 0: too many teeth to shut it on
SAC = 0.5                     # there is little sac left to fill
# overlap: the hips start a move, the chest follows, then the head, and the loose parts come last
LAG = {'body': -0.03, 'body_r': -0.03, 'chest': 0.0, 'hand_r': 0.02, 'hand_l': 0.045, 'head': 0.045, 'jaw': 0.05, 'throat': 0.07,
       'belly': 0.07, 'eyes': 0.03}


def rot(r):
    return (Rz(r[2]) @ Ry(r[1]) @ Rx(r[0]))[:3, :3]


def frame(x, n):
    """A turn whose x runs along `x` and whose z is `n`, the normal of the limb's plane. (Taken from the pole instead,
    it flips over when a tightly folded limb runs along the pole.)"""
    x = x / np.linalg.norm(x)
    return np.stack([x, np.cross(n, x), n], 1)


def part_way(R, k):
    """A share k of the turn R."""
    q = np.asarray(mat_to_quat(R), float)
    q = -q if q[3] < 0 else q
    q = np.array([0, 0, 0, 1.0]) * (1 - k) + q * k
    x, y, z, w = q / np.linalg.norm(q)
    return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def _rest_limb(a, b, c):
    """Lengths, rest frames and the way the joint points, of a two-bone limb a-b-c."""
    d = c - a
    pole = (b - a) - d * ((b - a) @ d) / (d @ d)
    pole = pole / np.linalg.norm(pole)
    lean = pole - 0.3 * d / np.linalg.norm(d)                      # aimed a little away from c, so no pose lines the limb up with it
    n = np.cross(d / np.linalg.norm(d), pole)
    return np.linalg.norm(b - a), np.linalg.norm(c - b), frame(b - a, n), frame(c - b, n), lean


LIMB = {n + s: _rest_limb(*(J[k + s] for k in ks)) for n, ks in (('Arm', ('Arm', 'Fore', 'Hand')), ('Thigh', ('Thigh', 'Shin', 'Foot')))
        for s in 'RL'}


def solve(limb, a, c, pole):
    """World turns of a limb's two bones so that it runs from `a` to `c` (as far as it reaches), and where it ends."""
    l1, l2, F1, F2, _ = LIMB[limb]
    d = c - a
    dist = min(max(np.linalg.norm(d), abs(l1 - l2) + 0.03), (l1 + l2) * 0.992)
    d = d / np.linalg.norm(d)
    along = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
    p = pole - d * (pole @ d)
    p = p / np.linalg.norm(p)
    b = a + d * along + p * math.sqrt(max(l1 * l1 - along * along, 0.0))
    c = a + d * dist
    n = np.cross(d, p)
    return frame(b - a, n) @ F1.T, frame(c - b, n) @ F2.T, c


CAPS = []                     # (bone, where it stands) of each clump of mushrooms (filled in by build)
CAP_UP = np.array((0, 0.25, 0))
UNDER = {}                    # bone -> points of its skin, for `grounded` (filled in by build)
SQUASH = 0.45                 # how flat the belly can be pressed
def grounded(q, Rb, Tb, bl):
    """(how much flatter the belly must be, and then how far the body must rise) for it to lie on the floor, not in it."""
    f = float(q['belly'][0])

    def low(b, k):
        return float((Tb + bl * ((UNDER[b] - J[b]) * k + J[b] - J['Hips']) @ Rb.T)[:, 1].min()) - 0.01 if b in UNDER else 1.0
    flat = lambda x: low('Belly', belly_size(f, x))
    a, b = 0.0, SQUASH
    if flat(0.0) >= 0:
        b = 0.0
    elif flat(b) > 0:
        for _ in range(12):
            m = (a + b) / 2
            a, b = (m, b) if flat(m) < 0 else (a, m)
    return b, -min(0.0, flat(b), low('Hips', np.ones(3)))


def belly_size(f, press):
    return np.array((1 + f + 0.35 * press, (1 + 0.6 * f) * (1 - press), 1 + f + 0.25 * press))


def pose(**over):
    """Every node's place and turn from the channels."""
    q = {c: np.atleast_1d(np.asarray(over.get(c, v), float)) for c, v in REST.items()}
    num = lambda c: float(q[c][0])
    out = {}
    bl = 1 + num('bloat')
    Rb, Tb = rot(q['body_r']), J['Hips'] + q['body']
    press, rise = grounded(q, Rb, Tb, bl)
    Tb = Tb + (0, rise, 0)
    at_body = lambda p: Tb + Rb @ (bl * (p - J['Hips']))
    Rc = Rb @ rot(q['chest'])
    Tc = at_body(J['Chest'])
    at_chest = lambda p: Tc + Rc @ (bl * (p - J['Chest']))
    out['Body'] = {'T': Tb, 'Q': mat_to_quat(Rb), 's': (bl,) * 3}
    out['Chest'] = {'Q': mat_to_quat(rot(q['chest']))}
    out['Head'] = {'Q': mat_to_quat(rot(q['head']))}
    j = HANG + (1 - HANG / 45) * num('jaw')
    out['Jaw'] = {'Q': mat_to_quat(rot((j - tb.JAW_REST - 3.5, 0, 0)))}
    f = SAC * num('throat')
    out['Throat'] = {'T': J['Throat'] - J['Chest'] + np.array((0, 0.02, 0.07)) * f, 's': (1 + 0.22 * f, 1 + 0.2 * f, 1 + 0.42 * f)}
    f = num('belly')
    out['Belly'] = {'T': J['Belly'] - J['Hips'], 's': tuple(belly_size(f, press))}
    for s in 'RL':
        e = J_EYE[s] - J['Head']
        out['Eye' + s] = {'T': e + np.array((-0.04 * SIGN[s], -0.08, -0.1)) * num('eyes')}
        k = s.lower()
        # the arm, from the shoulder to a wrist over its hand
        A = at_chest(J['Arm' + s])
        R1, R2, end = solve('Arm' + s, A, J['Hand' + s] + q['hand_' + k], Rc @ LIMB['Arm' + s][4])
        grip = float(q['grip_' + k][0])
        R3 = R2 @ part_way(R2.T, grip)                             # level on the floor, or carried by the forearm
        out['Arm' + s] = {'Q': mat_to_quat(Rc.T @ R1)}
        out['Fore' + s] = {'Q': mat_to_quat(R1.T @ R2)}
        out['Hand' + s] = {'Q': mat_to_quat(R2.T @ R3)}
        # the leg, from the hip to an ankle carried by its foot
        h = float(q['heel_' + k][0])
        F = rot((h, 0, 0))
        piv = TIPS[s] if h > 0 else BALL[s]
        ankle = piv + q['foot_' + k] + F @ (J['Foot' + s] - piv)
        R1, R2, _ = solve('Thigh' + s, at_body(J['Thigh' + s]), ankle, Rb @ LIMB['Thigh' + s][4])
        out['Thigh' + s] = {'Q': mat_to_quat(Rb.T @ R1)}
        out['Shin' + s] = {'Q': mat_to_quat(R1.T @ R2)}
        out['Foot' + s] = {'Q': mat_to_quat(R2.T @ F)}
    out['_belly'], out['_throat'] = at_body(J['Belly']), at_chest(J['Throat'])
    out['_rb'], out['_rc'] = Rb, Rc
    Rh = Rc @ rot(q['head'])
    at_head = lambda p: at_chest(J['Head']) + Rh @ (bl * (p - J['Head']))
    for i, (b, p) in enumerate(CAPS):                              # the clumps' heads, for `springy` to sway
        at, R = {'Hips': (at_body, Rb), 'Chest': (at_chest, Rc), 'Head': (at_head, Rh)}[b]
        out['_cap%d' % i], out['_capr%d' % i] = at(p + CAP_UP), R
    return out


J_EYE = {s: np.array(tb.EYES[s], float) for s in 'RL'}


def keyed(keys, hits=(), jolts=()):
    """A clip from keys; `jolts`: (time, strength) of the shudders that run up through it after a blow."""
    curves = Curves(REST, keys, hits, LAG)

    def fn(t):
        q = curves(t)
        j, j2 = sum(jolt(t, a, k) for a, k in jolts), sum(jolt(t - 0.05, a, k) for a, k in jolts)
        q['body'] = q['body'] + (0, -0.03 * j, 0)
        q['chest'] = q['chest'] + (3.0 * j, 0, 0)
        q['head'] = q['head'] + (6.0 * j2, 0, 1.5 * j2)
        q['jaw'] = q['jaw'] + 5.0 * abs(j2)
        return pose(**q)
    return fn


def springy(fn, length, loop, most=0.075):
    """The belly and the throat lag behind the body and wobble after it, like weights on springs."""
    dt = 1 / 120.0
    n = int(round(length / dt))
    poses = [fn(i * dt) for i in range(n + 1)]
    offs = {}
    for key, stiff, damp in [('_belly', 170.0, 10.0), ('_throat', 240.0, 11.0)] + [('_cap%d' % i, 330.0 + 47 * (i * 3 % 7), 7.0) for i in range(len(CAPS))]:
        pts = [p[key] for p in poses]
        x, v = pts[0].copy(), np.zeros(3)
        for _ in range(8 if loop else 1):
            got = []
            for p in pts:
                v += (stiff * (p - x) - damp * v) * dt
                x = x + v * dt
                got.append(x - p)
        offs[key] = got

    def wrapped(t):
        p = fn(t)
        i = min(int(round(t / dt)), n)
        for key, node, turn in (('_belly', 'Belly', '_rb'), ('_throat', 'Throat', '_rc')):
            o = offs[key][i]
            ln = np.linalg.norm(o)
            p[node]['T'] = np.asarray(p[node]['T']) + p[turn].T @ (o * min(1.0, most / ln) if ln > 0 else o)
        for c in range(len(CAPS)):
            o = p['_capr%d' % c].T @ offs['_cap%d' % c][i] / CAP_UP[1]
            tip = lambda x: 26 * math.tanh(1.3 * x)
            p['Caps%d' % c] = {'Q': mat_to_quat(rot((tip(o[2]), 0, -tip(o[0]))))}
        return {k: v for k, v in p.items() if k[0] != '_'}
    return wrapped


# ===================================================================== clips
def bump(t, a, b):
    return math.sin(math.pi * (t - a) / (b - a)) ** 2 if a < t < b else 0.0


IDLE_T = 4.8
def idle(t):
    """Squatting and watching: the throat flutters without a stop, two slow breaths a loop that lift the stones on its back,
    its weight rolling from one hand to the other, the head turning on its own time, a blink that pulls the eyes in."""
    w = TAU * t / IDLE_T
    b, b1 = math.sin(2 * w), math.sin(2 * w - 0.6)
    s, s1 = math.sin(w), math.sin(w - 0.6)
    fill = 0.5 + 0.5 * math.sin(8 * w)
    look = 6 * math.sin(w - 1.1) + 2 * math.sin(3 * w)
    blink = max(bump(t, 1.5, 1.72), bump(t, 3.7, 3.92))
    return pose(body=(0.035 * s, 0.03 + 0.025 * b, 0.015 * math.sin(w + 1.0)), body_r=(-1.0 + 1.0 * b, 1.5 * s, -1.6 * s),
                chest=(-2.2 * b1, 3 * s1, 2.0 * s1), head=(1.0 - 1.6 * math.sin(2 * w - 1.1) - 3 * blink, look, 2.0 * math.sin(w - 1.6)),
                jaw=1.0 + 1.0 * fill * (0.5 + 0.5 * b1), throat=0.12 + 0.35 * fill + 0.12 * b1, belly=0.035 * b1, eyes=blink)


WALK_T = 0.8
STRIDE = 0.8                  # m a planted hand or foot travels back under it; at the scene's model_scale 0.8 that is
STANCE = 0.5                  # 1.6 m/s at 1x: its move_ref_speed
def step(u, lift):
    """(height, how far forward, how firmly it is down, 0..1 through the swing) of one step over the cycle."""
    u %= 1.0
    if u < STANCE:
        return 0.0, STRIDE * (0.5 - u / STANCE), 1.0, 0.0
    v = (u - STANCE) / (1 - STANCE)
    # it leaves at the speed it was planted at, and comes down at it: no slide at either end
    m = -STRIDE / STANCE * (1 - STANCE)
    h = lambda a, b, da, db: (2 * v ** 3 - 3 * v * v + 1) * a + (v ** 3 - 2 * v * v + v) * da + (3 * v * v - 2 * v ** 3) * b + (v ** 3 - v * v) * db
    return lift * math.sin(math.pi * v) ** 1.2, h(-STRIDE / 2, STRIDE / 2, m, m), 1 - math.sin(math.pi * v), v


def walk(t):
    """A sprawling crawl, belly just off the floor, each hand with the opposite foot: the body swings like a lizard's, the
    shoulder over the planted hand drops, the reaching side goes forward."""
    u = t / WALK_T
    p = TAU * u
    hr, hl = step(u, 0.2), step(u + 0.5, 0.2)
    fr, fl = step(u + 0.56, 0.12), step(u + 0.06, 0.12)
    reach = -math.cos(p - TAU * 0.98)                              # -1 as the right hand lands in front
    dip = math.cos(2 * p - 0.9)
    foot = lambda s, f: ((0.02 + 0.14 * (1 - f[2])) * SIGN[s], f[0], f[1] * 0.92)
    heel = lambda c: 22 * bump(c % 1.0, 0.36, 0.9)                 # it peels off the floor before it leaves it
    return pose(body=(0.05 * math.sin(p - 0.3), 0.15 - 0.03 * dip, 0.02), body_r=(-1 + 1.5 * dip, 8 * reach, -4 * math.sin(p - 0.2)),
                chest=(-1 - 2 * dip, -11 * reach, 5 * math.sin(p - 0.5)), head=(1 + 2.0 * math.cos(2 * p - 1.8), 3.0 * reach, -2.0 * math.sin(p - 0.8)),
                jaw=1.5, throat=0.25 + 0.2 * math.sin(2 * p), belly=0.02 * dip,
                hand_r=(0.02, hr[0], hr[1] - 0.1), hand_l=(-0.02, hl[0], hl[1] - 0.1), grip_r=hr[2], grip_l=hl[2],
                foot_r=foot('R', fr), foot_l=foot('L', fl), heel_r=heel(u + 0.56), heel_l=heel(u + 0.06))


REAR = dict(body=(0, 0.62, 0.1), body_r=(-54, 0, 0), chest=(-12, 0, 0), head=(50, 0, 0), jaw=44, throat=1.0, belly=0.04,
            hand_r=(-0.1, 0.95, -0.25), hand_l=(0.1, 1.02, -0.28), grip_r=0.0, grip_l=0.0)       # up on its hind legs, claws hanging
tongue = keyed([              # strikes at 1.0: it dips, then rears up as tall as you, and the mouth opens at your head's height: duck
    (0.0, {}, 'ease'),
    (0.16, {'body': (0, -0.06, 0.05), 'body_r': (4, 0, 0), 'chest': (5, 0, 0), 'head': (4, 0, 0), 'jaw': 0.0, 'eyes': 0.4}, 'ease'),
    (0.34, {'body': (0, 0.2, 0.04), 'body_r': (-22, 0, 2), 'chest': (-8, 0, 0), 'head': (18, 0, 0), 'jaw': 12, 'eyes': 0.0,
            'hand_r': (0, 0.3, 0.05), 'hand_l': (0, 0.14, 0.05), 'grip_r': 0.4, 'grip_l': 0.7}, 'flow'),
    (0.6, dict(REAR, body=(0, 0.58, 0.06), body_r=(-52, 0, 0), head=(47, 0, 0), jaw=30, throat=0.6), 'flow'),
    (0.93, dict(REAR, body=(0, 0.66, 0.0), body_r=(-59, 0, 0), chest=(-15, 0, 0), head=(56, 0, 0)), 'ease'),
    (1.0, dict(REAR, body_r=(-48, 0, 0), chest=(-6, 0, 0), head=(38, 0, 0), jaw=52, throat=0.1, belly=0.0,
               hand_r=(0.0, 0.85, -0.05), hand_l=(0.0, 0.95, -0.08)), 'snap'),
    (1.07, {}, 'hold'),
    (1.46, {'body': (0, 0.6, 0.06), 'body_r': (-51, 0, 0), 'chest': (-8, 0, 0), 'head': (43, 0, 0), 'jaw': 48}, 'ease'),
    (1.68, {'body': (0, -0.08, 0.04), 'body_r': (3, 0, 0), 'chest': (5, 0, 0), 'head': (6, 0, 0), 'jaw': 0.0, 'eyes': 1.0, 'throat': 0.8,
            'hand_r': (0, 0, 0), 'hand_l': (0, 0, 0), 'grip_r': 1.0, 'grip_l': 1.0}, 'snap'),     # the tongue is in: down on its hands, and the gulp
    (1.9, {'head': (0, 0, 0), 'jaw': 1.0, 'eyes': 0.0, 'throat': 0.2, 'body': (0, 0, 0), 'chest': (0, 0, 0), 'body_r': (0, 0, 0)}, 'ease')],
    hits=(1.0, 1.68), jolts=((1.0, 0.5), (1.68, 0.5)))

AIR = dict(body=(0, 0.55, 0.2), body_r=(4, 0, 0), chest=(-6, 0, 0), head=(-8, 0, 0), jaw=14, throat=0.0,
           hand_r=(0.18, 0.62, 0.42), hand_l=(-0.18, 0.7, 0.36), grip_r=0.35, grip_l=0.35,
           foot_r=(-0.2, 0.1, -2.6), foot_l=(0.2, 0.02, -2.5), heel_r=104, heel_l=100)          # stretched out, legs trailing
COIL = dict(body=(0, 0.54, -0.14), body_r=(42, 0, 0), chest=(6, 0, 0), head=(-38, 0, 0), jaw=0, throat=0.3, belly=0.0, eyes=0.3,
            hand_r=(0.5, 0, 0.1), hand_l=(-0.5, 0, 0.06), foot_r=(0.2, 0, 0.04), foot_l=(-0.2, 0, 0.04), heel_r=42, heel_l=42)
hop_windup = keyed([          # leaves the ground at 1.0. A croak lifts it on its hands, then the chin drops to the floor between wide
    (0.0, {}, 'ease'),        # elbows and the haunches rise behind it, a spring being pressed: low in front, high behind
    (0.09, {'body': (0, -0.05, 0.02), 'chest': (3, 0, 0), 'head': (4, 0, 0), 'throat': 0.2}, 'flow'),
    (0.3, {'body': (0, 0.2, -0.03), 'body_r': (-15, 0, 0), 'chest': (-8, 0, 0), 'head': (3, 0, 0), 'jaw': 17, 'throat': 1.8, 'belly': 0.05}, 'ease'),
    (0.44, {'body': (0.02, 0.06, -0.12), 'body_r': (6, 0, 1), 'chest': (4, 0, 0), 'head': (-8, 0, 0), 'jaw': 5, 'throat': 0.6,
            'hand_r': (0.32, 0.12, 0.08), 'hand_l': (-0.12, 0, 0), 'grip_r': 0.6, 'foot_r': (0.2, 0, 0.04)}, 'flow'),
    (0.56, dict(COIL, body=(-0.02, 0.36, -0.1), body_r=(31, 0, -1), head=(-31, 0, 0), throat=0.5, eyes=0.1, grip_r=1, hand_l=(-0.44, 0.05, 0.07),
                grip_l=0.8, heel_r=24, heel_l=24), 'flow'),
    (0.7, dict(COIL, throat=1.0, jaw=5, grip_l=1), 'flow'),
    (0.9, dict(COIL, body=(0, 0.62, -0.24), body_r=(48, 0, 0), chest=(8, 0, 0), head=(-44, 0, 0), throat=0.2, eyes=0.5, heel_r=52, heel_l=52), 'ease'),
    (0.95, {'body': (0, 0.5, 0.06), 'body_r': (14, 0, 0), 'chest': (-2, 0, 0), 'head': (-10, 0, 0), 'heel_r': 48, 'heel_l': 48, 'eyes': 0.0,
            'jaw': 4, 'hand_r': (0.25, 0.08, 0.14), 'hand_l': (-0.25, 0.08, 0.12), 'grip_r': 0.6, 'grip_l': 0.6}, 'snap'),
    (1.0, {'body': (0, 0.75, 0.42), 'body_r': (-15, 0, 0), 'foot_r': (0, 0, -0.45), 'foot_l': (0, 0, -0.45), 'chest': (-6, 0, 0), 'head': (-8, 0, 0), 'jaw': 10,
           'throat': 0.0, 'heel_r': 44, 'heel_l': 44, 'hand_r': (0.15, 0.55, 0.3), 'hand_l': (-0.15, 0.6, 0.26), 'grip_r': 0.4, 'grip_l': 0.4}, 'flow'),
    (1.1, AIR, 'out')], hits=(1.0,))


def hop_air(t):
    """Stretched out in the air, arms spread to land on you, legs trailing and still kicking out the last of the jump."""
    w = TAU * t / 0.6
    f, g = math.sin(w), math.sin(w - 1.2)
    q = {k: np.array(v, float) for k, v in AIR.items()}
    q['body_r'] = q['body_r'] + (2.0 * f, 0, 1.2 * g)
    q['chest'] = q['chest'] + (1.5 * g, 0, 0)
    q['head'] = q['head'] + (-1.5 * f, 0, 0)
    for i, s in enumerate('rl'):
        k = math.sin(w - 0.9 * i)
        q['hand_' + s] = q['hand_' + s] + (0.03 * k * (1 - 2 * i), 0.05 * k, 0.03 * f)
        q['foot_' + s] = q['foot_' + s] + (0, 0.05 * k, 0.05 * math.sin(w - 0.9 * i - 0.8))
    q['jaw'] = q['jaw'] + 3 * g
    return pose(**q)


land = keyed([                # hands and feet take it, the body drops through them and spreads on the floor, then it gathers itself in stages
    (0.0, dict(AIR, body=(0, 0.24, 0.08), body_r=(2, 0, 0), chest=(0, 0, 0), head=(-5, 0, 0), jaw=6, hand_r=(0.12, 0, 0.12), hand_l=(-0.12, 0, 0.12), grip_r=1,
               grip_l=1, foot_r=(0.06, 0, 0), foot_l=(-0.06, 0, 0), heel_r=0, heel_l=0), 'ease'),
    (0.07, {'body': (0, -0.2, 0.07), 'body_r': (4, 0, 0), 'chest': (6, 0, 0), 'head': (7, 0, 0), 'jaw': 15, 'throat': 1.0, 'belly': 0.12, 'eyes': 1.0}, 'out'),
    (0.13, {}, 'hold'),
    (0.36, {'body': (0.03, 0.05, 0.0), 'body_r': (-2, 0, -1.5), 'chest': (-3, 2, 2), 'head': (-4, 0, 0), 'jaw': 2, 'throat': 0.3, 'belly': 0.0, 'eyes': 0.0,
            'hand_l': (-0.08, 0.08, 0.08), 'grip_l': 0.7}, 'flow'),
    (0.52, {'body': (-0.03, 0.03, -0.02), 'body_r': (0, 0, 1.5), 'chest': (-2, -2, -1), 'hand_l': (0, 0, 0), 'grip_l': 1, 'hand_r': (0.06, 0.08, 0.06),
            'grip_r': 0.7, 'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}, 'flow'),
    (0.7, {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'jaw': 1, 'throat': 0.12, 'hand_r': (0, 0, 0), 'grip_r': 1}, 'ease')],
    hits=(0.07,), jolts=((0.07, 1.0),))

swipe = keyed([               # strikes at 1.2: it leans off the arm on your right, hauls it up and back, then rakes low across you
    (0.0, {}, 'ease'),
    (0.2, {'body': (0.06, -0.06, 0.02), 'body_r': (2, -4, -3), 'chest': (4, -6, -3), 'head': (2, 3, 0), 'throat': 0.3, 'hand_r': (0.04, 0, 0.04)}, 'flow'),
    (0.52, {'body': (-0.12, 0.05, -0.04), 'body_r': (-5, 6, 7), 'chest': (-4, 10, 8), 'head': (0, -8, -4), 'hand_r': (0.32, 0.75, 0.0), 'grip_r': 0.15,
            'throat': 0.6}, 'flow'),
    (0.86, {'body': (-0.18, 0.08, -0.1), 'body_r': (-9, 11, 11), 'chest': (-7, 16, 12), 'head': (1, -14, -7), 'hand_r': (0.36, 1.32, -0.25), 'grip_r': 0.0,
            'jaw': 7, 'throat': 0.9, 'heel_r': 8}, 'flow'),
    (1.14, {'body': (-0.21, 0.07, -0.14), 'body_r': (-10, 13, 12), 'chest': (-9, 19, 13), 'head': (2, -17, -8), 'hand_r': (0.3, 1.45, -0.36), 'jaw': 10}, 'ease'),
    (1.2, {'body': (-0.1, 0.0, 0.0), 'body_r': (-3, 6, 3), 'chest': (2, 10, 3), 'head': (0, -9, -3), 'hand_r': (0.5, 0.65, 0.2), 'jaw': 16, 'throat': 0.2}, 'snap'),
    (1.27, {'body': (-0.02, -0.05, 0.12), 'body_r': (3, -4, -3), 'chest': (6, -4, -4), 'head': (-4, 0, 2), 'hand_r': (0.2, 0.14, 0.6), 'heel_r': 14}, 'flow'),
    (1.36, {'body': (0.05, -0.08, 0.17), 'body_r': (4, -11, -5), 'chest': (7, -14, -7), 'head': (-5, 8, 4), 'hand_r': (-0.5, 0.1, 0.75), 'jaw': 12}, 'flow'),
    (1.5, {'body': (0.08, -0.06, 0.14), 'body_r': (3, -16, -6), 'chest': (6, -19, -8), 'head': (-3, 13, 5), 'hand_r': (-1.15, 0.22, 0.6), 'jaw': 5}, 'out'),
    (1.64, {'body': (0.06, -0.04, 0.09), 'body_r': (2, -13, -4), 'chest': (5, -16, -6), 'head': (1, 9, 2), 'hand_r': (-0.9, 0.16, 0.52), 'jaw': 2, 'heel_r': 6}, 'flow'),
    (1.86, {'body': (0.03, 0.02, 0.03), 'body_r': (0, -4, -1), 'chest': (1, -5, -2), 'head': (1, 2, 0), 'hand_r': (-0.02, 0.07, 0.1), 'grip_r': 0.8, 'heel_r': 0,
            'throat': 0.4}, 'flow'),
    (2.0, {'body': (0, 0, 0), 'body_r': (0, 0, 0), 'chest': (0, 0, 0), 'head': (0, 0, 0), 'hand_r': (0, 0, 0), 'grip_r': 1.0, 'throat': 0.12, 'jaw': 1}, 'ease')],
    hits=(1.2,))

STUN_T = 1.6
def stunned(t):
    """Slumped flat, everything rolling round: the hips lead, the chest follows, the head lolls last, its jaw hanging and its
    eyes half sunk."""
    a = TAU * t / STUN_T
    s = lambda d: math.sin(a - d)
    c = lambda d: math.cos(a - d)
    return pose(body=(0.07 * s(0), -0.1 + 0.02 * math.sin(2 * a), 0.04 + 0.04 * c(0)), body_r=(2 + 2 * c(0.2), 0, -3.5 * s(0.2)),
                chest=(3 + 4 * c(0.6), 4 * s(0.6), -6 * s(0.6)), head=(4 + 6 * c(1.3), 6 * s(1.3), -9 * s(1.3)), jaw=15 + 6 * c(1.9),
                throat=0.35 + 0.35 * math.sin(2 * a), belly=0.05 + 0.03 * math.sin(2 * a - 0.5), eyes=0.45 + 0.2 * math.sin(2 * a - 1),
                hand_r=(0.12, 0, 0.1), hand_l=(-0.16, 0, 0.02))


_die_keys = keyed([           # (Drayton, Dec 20 2026) its legs give out and it belly-flops, tucked in; then it bloats until it bursts at 2.5
    (0.0, {}, 'ease'),
    (0.13, {'body': (0, 0.16, -0.05), 'body_r': (-9, 0, 2), 'chest': (-8, 0, 2), 'head': (-10, 0, 5), 'jaw': 34, 'throat': 0.5, 'hand_r': (0.05, 0.12, 0.05),
            'grip_r': 0.5}, 'ease'),
    (0.5, {'body': (0.03, -0.2, 0.06), 'body_r': (4, 3, 4), 'chest': (5, 3, 4), 'head': (7, 5, 7), 'jaw': 12, 'throat': 0.7, 'belly': 0.14, 'eyes': 0.5,
           'hand_r': (0.18, 0, 0.12), 'grip_r': 1, 'hand_l': (-0.18, 0, 0.06), 'foot_r': (0.08, 0, 0.0), 'foot_l': (-0.08, 0, 0.0)}, 'snap'),
    (0.57, {}, 'hold'),
    (0.95, {'body': (0.03, -0.18, 0.05), 'head': (8, 7, 9), 'jaw': 5, 'throat': 0.1, 'belly': 0.02, 'eyes': 0.7}, 'ease'),
    (1.2, {'chest': (2, 3, 4), 'head': (3, 6, 8), 'jaw': 16, 'throat': 0.8, 'belly': 0.12, 'eyes': 0.4}, 'flow'),
    (1.42, {'chest': (4, 3, 4), 'head': (7, 5, 7), 'jaw': 6, 'throat': 0.5, 'belly': 0.12, 'bloat': 0.02}, 'flow'),
    (1.75, {'chest': (0, 2, 3), 'head': (0, 5, 6), 'jaw': 18, 'throat': 1.1, 'belly': 0.26, 'bloat': 0.05, 'eyes': 0.0, 'body': (0.02, -0.12, 0.05)}, 'flow'),
    (2.1, {'chest': (-3, 1, 2), 'head': (-4, 3, 4), 'jaw': 12, 'throat': 1.6, 'belly': 0.38, 'bloat': 0.1, 'body': (0.01, -0.06, 0.05), 'body_r': (2, 2, 2)}, 'flow'),
    (2.5, {'chest': (-6, 0, 1), 'head': (-9, 2, 2), 'jaw': 22, 'throat': 2.2, 'belly': 0.55, 'bloat': 0.18, 'body': (0, 0.02, 0.05), 'body_r': (0, 0, 0)}, 'snap'),
    (2.6, {}, 'hold')], hits=(0.5,), jolts=((0.5, 1.2),))


def die(t):
    p = _die_keys(t)
    k = max(0.0, (t - 0.9) / 1.6) ** 2                             # quivering harder as the skin tightens
    q = 0.02 * k * math.sin(t * (46 + 30 * k))
    for n in ('Throat', 'Belly'):
        p[n]['s'] = tuple(np.array(p[n]['s']) * (1 + q))
    p['Body']['s'] = tuple(np.array(p['Body']['s']) * (1 + 0.25 * q))
    return p


CLIPS = [('idle', IDLE_T, idle, True), ('walk', WALK_T, walk, True), ('tongue', 1.9, tongue, False), ('hop_windup', 1.1, hop_windup, False),
         ('hop_air', 0.6, hop_air, True), ('land', 0.7, land, False), ('swipe', 2.0, swipe, False), ('stunned', STUN_T, stunned, True),
         ('die', 2.6, die, False)]


# ===================================================================== the model
def build():
    root = Node('ToadLeaper')
    node = {'Body': root.add(Node('Body', t=J['Hips']))}
    where = dict(J, Body=J['Hips'])
    for b in tb.BONES:
        up, side = (PARENT[b], '') if b in PARENT else (PARENT[b[:-1]], b[-1])
        up = up if up in node else up + side
        node[b] = node[up].add(Node(b, t=where[b] - where[up]))
    got = {n: tb.part(n, tb.BONES, OUTLINE) for n in tb.PARTS}
    _, s, pts = got['Toad']
    UNDER.update({b: pts[b][pts[b][:, 1] < 0.7][::4] for b in ('Hips', 'Belly')})
    for n, (mesh, _, _) in got.items():
        root.add(Node(n, mesh, skin=[node[b] for b in tb.BONES]))
    upper, lower = tb.teeth(s, 0.008)
    node['Head'].add(Node('TeethUp', upper))
    node['Jaw'].add(Node('TeethLow', lower))
    for i, (b, p, m) in enumerate(tb.mushrooms(s, 0.012)):
        CAPS.append((b, p))
        node[b].add(Node('Caps%d' % i, m, t=p - J[b]))
    for b, m in tb.beard(s, 0.01):
        node[b].add(Node(m.name, m))
    for side in 'RL':
        node['Head'].add(Node('Eye' + side, tb.eye(0.0), t=J_EYE[side] - J['Head'], r=(0, 20 * SIGN[side], 0)))
    return root


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root = build()                                                 # first: the clips rest the body's own skin on the floor
    anims = [Anim(n, ln, springy(fn, ln, loop), fps=FPS) for n, ln, fn, loop in CLIPS]
    path = os.path.join(out, 'toad_leaper.glb')
    G = write_glb(path, root, anims, indexed=True)
    print(f'toad_leaper.glb  nodes={len(G["nodes"])}  {os.path.getsize(path) // 1024} KB  clips={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
