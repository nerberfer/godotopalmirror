"""The Sand Sentry's skeleton, parts and clips. Run: python3 sentry_rig.py [out.glb]   (the shapes are sentry_body.py)"""
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

import sentry_body as sb
from glb_kit import Anim, Material, Mesh, Node, Rx, Ry, Rz, T, mat_to_quat, paint_noise, to_img, write_glb

# Each joint carries one storey of the tower: the flesh between storeys is what bends.
JOINTS = {'J1': 0.25, 'J2': 0.93, 'J3': 1.35, 'J4': 1.8}                       # name -> the height it turns at
CARRY = {'J1': ('Eye3', 'BlockLow', 'BlockHeel'), 'J2': ('Eye2', 'Eye4', 'BlockLeft', 'BlockRight'),
         'J3': ('Eye1', 'BlockBack'), 'J4': ('BlockTop', 'Eye0')}
TRIS = dict(Core=13000, Rubble=6000, BlockTop=4500)


def _part(nm):
    s = sb.core() if nm == 'Core' else sb.rubble() if nm == 'Rubble' else sb.block(nm)
    m, v, f = sb.painted(s, nm, TRIS.get(nm, 1800), 0.0, nm == 'Core')
    return nm, m, s


def shift(m, by):
    for g in m.groups.values():
        g[0] = [np.asarray(p) - by for p in g[0]]
    return m


def bind(pos):
    """The storeys a point of the flesh follows, by its height."""
    y = np.asarray(pos)[:, 1]
    hs = list(JOINTS.values())
    k = np.stack([np.clip((y - h) / 0.16 + 0.5, 0, 1) for h in hs], 1)
    k = k * k * (3 - 2 * k)
    w = np.stack([1 - k[:, 0], k[:, 0] - k[:, 1], k[:, 1] - k[:, 2], k[:, 2] - k[:, 3], k[:, 3]], 1).clip(0)
    top = np.argsort(-w, 1)[:, :4]
    ww = np.take_along_axis(w, top, 1)
    return top, ww / ww.sum(1, keepdims=True)


def build():
    with ProcessPoolExecutor(4) as ex:
        parts = {n: (m, s) for n, m, s in ex.map(_part, ['Core', 'Rubble', *sb.BLOCKS])}
    eye = Material('sentry_eye', sb.eye_tex(), rough=0.7, emissive=(1.0, 0.38, 0.26), emissive_tex=True)
    lidm = Material('sentry_lid', sb.lid_tex(), rough=0.6, double=True)
    blood = Material('sentry_blood', to_img(paint_noise(8, 8, ['#c4221c', '#b01a1a', '#d8301f'], [60, 25, 15], 5, cluster=2)),
                     rough=0.15, emissive=(0.16, 0.16, 0.16), emissive_tex=True)
    poolm = Material('sentry_pool', to_img(paint_noise(32, 32, ['#5a1218', '#7a1a1c', '#3a0c14', '#9a2622'], [42, 28, 20, 10], 52, cluster=2)), rough=0.25)
    root = Node('SandSentry')
    root.add(Node('Rubble', parts['Rubble'][0]), Node('Pool', sb.pool(poolm)))
    core = root.add(Node('Core'))
    at, node = np.zeros(3), core
    joints, where = {}, {}
    for j, h in JOINTS.items():
        p = np.array((0, h, 0.0))
        node = node.add(Node(j, t=tuple(p - at)))
        at, joints[j], where[j] = p, node, p
    cm, cs = parts['Core']
    rng = np.random.default_rng(6)
    for nm, down in (('Eye1', 0.5), ('Eye2', 0.42), ('Eye3', 0.62), ('Eye4', 0.4)):
        sb.tears(cm, blood, cs, nm, rng, down)
    cm.binder = bind
    root.add(Node('CoreMesh', cm, skin=[core, *joints.values()]))
    for j, names in CARRY.items():
        for nm in names:
            if nm.startswith('Block'):
                c = np.array(sb.BLOCKS[nm][0])
                m, s = parts[nm]
                if nm == 'BlockTop':
                    sb.tears(m, blood, s, 'Eye0', rng, 0.62, 5)
                joints[j].add(Node(nm, shift(m, c), t=tuple(c - where[j])))
                continue
            c, r, (yaw, up), _, (a, b) = sb.EYES[nm]
            i = nm[-1]
            sock = joints[j].add(Node('Socket' + i, t=tuple(np.array(c) - where[j]), r=(-up, yaw, 0)))
            sock.add(Node(nm, sb.eyeball(nm, r, eye)), Node('LidU' + i, sb.lid('LidU' + i, r, a, True, lidm)),
                     Node('LidL' + i, sb.lid('LidL' + i, r, b, False, lidm)))
    return root


def bump(t, at, half):
    """0 to 1 and back round `at`."""
    x = abs(t - at) / half
    return 0.0 if x >= 1 else (1 - x * x) ** 2


def idle(t):                       # 6 s: it breathes, turns its storeys against each other, blinks one eye at a time, looks about
    w = lambda per, ph=0.0: math.sin(math.tau * t / per + ph)
    out = {'J1': {'r': (0.6 * w(3), 1.6 * w(6), 0.8 * w(6, 1.0))}, 'J2': {'r': (0.8 * w(3, -0.5), -2.2 * w(6, -0.4), 1.0 * w(6, 2.2))},
           'J3': {'r': (-0.7 * w(3, -0.9), 2.4 * w(6, -0.8), -1.0 * w(6, 0.3))}, 'J4': {'r': (0.8 * w(3, -1.3), -2.0 * w(6, -1.2), 0.9 * w(6, 1.8))}}
    looks = ((0.3, 0, 0), (1.3, 11, -3), (2.5, -8, 5), (3.4, 4, 2), (4.6, -12, -2), (5.5, 0, 0))
    blinks = {'0': (3.35,), '1': (1.2, 4.9), '2': (2.3,), '3': (0.8, 4.2), '4': (2.0, 5.2)}
    for i, bs in blinks.items():
        u = (t + 0.37 * int(i)) % 6.0
        yaw = pitch = 0.0
        for (a, y0, p0), (b, y1, p1) in zip(looks, looks[1:]):      # eyes jump, then hold
            if a <= u < b:
                k = min(max((u - b + 0.12) / 0.12, 0), 1)
                k = k * k * (3 - 2 * k)
                yaw, pitch = y0 + (y1 - y0) * k, p0 + (p1 - p0) * k
        shut = max(bump(t, b, 0.14) for b in bs)
        out['Eye' + i] = {'r': (pitch, yaw, 0)}
        out['LidU' + i] = {'r': (34 * shut, 0, 0)}
        out['LidL' + i] = {'r': (-14 * shut, 0, 0)}
    return out


# ---------------------------------------------------------------- attacks: a few key poses, each part a little late

LAG = {'J1': 0.0, 'J2': 0.025, 'J3': 0.05, 'J4': 0.075}        # s, foot first and the top block last
STARE = {'U': -13.0, 'L': 11.0}                                # lids flung wide; 34 and -14 meet in a blink


def smooth(k):
    k = min(max(k, 0.0), 1.0)
    return k * k * (3 - 2 * k)


def track(t, keys):
    """[(time, value, how)]: `how` is the way into that key: 'ease', 'blow' (speeds up into it) or 'out' (fast, then settles)."""
    if t <= keys[0][0]:
        return np.array(keys[0][1], float)
    for (a, va, _), (b, vb, how) in zip(keys, keys[1:]):
        if t < b:
            k = (t - a) / (b - a)
            k = k ** 3 if how == 'blow' else 1 - (1 - k) ** 3 if how == 'out' else smooth(k)
            return np.array(va, float) + (np.array(vb, float) - np.array(va, float)) * k
    return np.array(keys[-1][1], float)


def shudder(t, at, size, rate=11.0, fade=0.16):
    """A shake that starts at a blow and dies away."""
    return 0.0 if t < at else size * math.exp(-(t - at) / fade) * math.sin(math.tau * rate * (t - at))


def lids(out, eyes, shut):
    """shut: 1 closed, 0 as at rest, -1 staring."""
    for i in eyes:
        u, l = (34 * shut, -14 * shut) if shut > 0 else (-STARE['U'] * shut, -STARE['L'] * shut)
        out['LidU' + i], out['LidL' + i] = {'r': (u, 0, 0)}, {'r': (l, 0, 0)}


def pose(t, hit, joints, lift=None):
    """The storeys at t: the blow lands on `hit` for all of them, everything before and after it trails up the tower."""
    out = {}
    for j, keys in joints.items():
        late = LAG[j] * min(abs(t - hit) / 0.12, 1.0)
        out[j] = {'r': tuple(track(t - late, keys))}
        if lift:
            out[j]['t'] = (0, float(track(t - late, lift)[0]), 0)
    return out


def charge_bolt(t):                # 1.2 s, fires at 0.7: winds back and round, every eye on you, then whips forward
    rest = (0, 0, 0)
    out = pose(t, 0.7, {
        'J1': [(0, rest, ''), (0.14, (3, 0, 0), 'ease'), (0.5, (-7, 7, 0), 'ease'), (0.62, (-8, 8, 0), 'ease'), (0.7, (7, -2, 0), 'blow'), (0.8, (8, -2, 0), 'out'), (1.2, rest, 'ease')],
        'J2': [(0, rest, ''), (0.14, (3, 0, 0), 'ease'), (0.5, (-8, 10, 2), 'ease'), (0.62, (-9, 12, 2), 'ease'), (0.7, (8, -3, 0), 'blow'), (0.8, (9, -3, 0), 'out'), (1.2, rest, 'ease')],
        'J3': [(0, rest, ''), (0.14, (2, 0, 0), 'ease'), (0.5, (-8, -8, -2), 'ease'), (0.62, (-10, -9, -2), 'ease'), (0.7, (9, 3, 0), 'blow'), (0.8, (10, 3, 0), 'out'), (1.2, rest, 'ease')],
        'J4': [(0, rest, ''), (0.14, (2, 0, 0), 'ease'), (0.5, (-9, -9, 3), 'ease'), (0.62, (-11, -10, 3), 'ease'), (0.7, (12, 2, 0), 'blow'), (0.8, (13, 2, 0), 'out'), (1.2, rest, 'ease')]})
    for n, j in enumerate(JOINTS):
        x, y, z = out[j]['r']
        out[j]['r'] = (x + shudder(t, 0.72, 2.0 + n), y, z + shudder(t, 0.74, 1.5))
    lids(out, '0123', -smooth((t - 0.1) / 0.35) * (1 - smooth((t - 0.95) / 0.25)) + 1.6 * bump(t, 0.76, 0.1))
    turn = -sum(out[j]['r'][1] for j in JOINTS)
    look = smooth(t / 0.2) * (1 - smooth((t - 0.9) / 0.3))
    for i, share in (('3', 0.25), ('2', 0.6), ('1', 0.8), ('0', 1.0)):          # the eyes stay on you as the tower winds round
        out['Eye' + i] = {'r': (0, turn * share * look, 0)}
    return out


def laser(t):                      # 1.8 s, fires at 1.1: folds down over its top eye, squeezed shut, then rears up and it flies open
    rest = (0, 0, 0)
    fold = lambda a, b, c, tw: [(0, rest, ''), (0.12, (-3, 0, 0), 'ease'), (0.55, (a, tw, 0), 'ease'), (1.0, (a + b, tw * 1.3, 0), 'ease'),
                                (1.1, (c, 0, 0), 'blow'), (1.2, (c * 1.2, 0, 0), 'out'), (1.45, (c * 0.9, 0, 0), 'ease'), (1.8, rest, 'ease')]
    out = pose(t, 1.1, {'J1': fold(6, 2, -4, 3), 'J2': fold(11, 3, -5, -5), 'J3': fold(13, 3, -5, 5), 'J4': fold(15, 4, -3, -4)},
               [(0, (0,), ''), (0.55, (-0.03,), 'ease'), (1.0, (-0.045,), 'ease'), (1.1, (0.03,), 'blow'), (1.8, (0,), 'ease')])
    strain = smooth((t - 0.5) / 0.5) * (t < 1.1)
    for n, j in enumerate(JOINTS):                                                 # it trembles harder as the light builds
        x, y, z = out[j]['r']
        out[j]['r'] = (x + shudder(t, 1.12, 1.5), y, z + strain * 0.9 * math.sin(math.tau * 9 * t + n * 1.3))
    top = [(0, (0,), ''), (0.4, (1,), 'ease'), (1.02, (1,), 'ease'), (1.1, (-1,), 'blow'), (1.45, (-1,), 'ease'), (1.8, (0,), 'ease')]
    lids(out, '0', float(track(t, top)[0]))
    for i, d in (('1', 0.05), ('2', 0.1), ('3', 0.15)):
        lids(out, i, 0.7 * smooth((t - d - 0.1) / 0.35) * (1 - smooth((t - 1.1 - d) / 0.15)))
    return out


# where each block goes as the ring gathers and when the tower stands open (metres out from its place)
OUTWARD = {'BlockLeft': (-1, 0.1, 0.1), 'BlockRight': (1, 0.1, 0.1), 'BlockBack': (0, 0.1, -1), 'BlockLow': (0.9, 0, 0.3), 'BlockHeel': (-0.6, 0, -0.8), 'BlockTop': (0, 1, 0)}


def shockwave(t):                  # 1.1 s, lands at 0.8 (the game lifts it to 0.69 and drops it): stretches tall and loose, then slams shut
    rest = (0, 0, 0)
    up = lambda tw: [(0, rest, ''), (0.14, (4, 0, 0), 'ease'), (0.55, (-3, tw, 0), 'ease'), (0.69, (-4, tw * 1.25, 0), 'ease'), (0.8, (3, 0, 0), 'blow'), (1.1, (0, 0, 0), 'ease')]
    out = pose(t, 0.8, {'J1': up(6), 'J2': up(-9), 'J3': up(9), 'J4': up(-12)},
               [(0, (0,), ''), (0.14, (-0.035,), 'ease'), (0.55, (0.06,), 'ease'), (0.69, (0.07,), 'ease'), (0.8, (-0.07,), 'blow'), (1.1, (0,), 'ease')])
    apart = float(track(t, [(0, (0,), ''), (0.14, (-0.02,), 'ease'), (0.55, (0.1,), 'ease'), (0.69, (0.12,), 'ease'), (0.8, (-0.03,), 'blow'), (1.1, (0,), 'ease')])[0])
    for n, (nm, d) in enumerate(OUTWARD.items()):
        if nm != 'BlockTop':
            out[nm] = {'t': tuple(apart * np.array(d)), 'r': (0, 0, apart * 40 * math.sin(math.tau * 3 * t + n))}
    lids(out, '0123', -smooth((t - 0.1) / 0.3) * (1 - smooth((t - 0.72) / 0.06)) + smooth((t - 0.72) / 0.06) * (1 - smooth((t - 0.9) / 0.2)))
    return out


def stunned(t):                    # 2.0 s loop: slumped open, blocks hanging off the flesh, the eyes rolling
    w = lambda ph, per=2.0: math.sin(math.tau * t / per - ph)
    out = {'J1': {'r': (1 + 1.2 * w(0), 0, 5 + 2.0 * w(0.4)), 't': (0, -0.03, 0)},
           'J2': {'r': (2 + 1.6 * w(0.5), 3 * w(0.6), -9 + 2.6 * w(0.9)), 't': (0, -0.05 + 0.01 * w(0, 1.0), 0)},
           'J3': {'r': (3 + 2.0 * w(1.0), 3 * w(1.1), 9 + 3.0 * w(1.4)), 't': (0, -0.05 + 0.012 * w(0.5, 1.0), 0)},
           'J4': {'r': (5 + 2.6 * w(1.6), 4 * w(1.7), -16 + 4.0 * w(2.0)), 't': (0, -0.03, 0)}}
    for n, (nm, d) in enumerate(OUTWARD.items()):
        if nm != 'BlockTop':
            out[nm] = {'t': tuple((0.075 + 0.015 * w(n, 1.0)) * np.array(d) + (0, -0.04, 0)), 'r': (0, 0, -9 * d[0] + 1.5 * w(n * 1.3))}
    for n, i in enumerate('0123'):
        out['Eye' + i] = {'r': (12 * math.cos(math.tau * t / 2 + n * 1.9), 16 * math.sin(math.tau * t / 2 + n * 1.9), 0)}
        lids(out, i, -0.6 if n % 2 else 0.35 + 0.1 * w(n))
    return out


# ---------------------------------------------------------------- death: the blocks come away one by one, the flesh folds up

G = 9.8
# when each block lets go (s), its push (m/s), how it lies at the end (degrees)
FALLS = {'BlockHeel': (0.12, (-0.5, 0.2, -0.9), (70, 40, 10)), 'BlockRight': (0.3, (1.3, 0.5, 0.5), (15, -30, -95)),
         'BlockBack': (0.45, (-0.2, 0.4, -1.2), (-100, 10, 15)), 'BlockLow': (0.6, (0.8, 0.2, -0.4), (10, 30, -80)),
         'BlockLeft': (0.62, (-1.1, 0.4, 0.4), (20, 35, 92)), 'BlockTop': (0.5, (0.12, 0.3, 1.1), (62, 14, -12))}
# a heavy kill: burst off it together and thrown back, away from the blow
FALLS_HEAVY = {'BlockHeel': (0.05, (-1.0, 0.8, -1.8), (80, 60, 20)), 'BlockRight': (0.03, (2.2, 1.5, -1.0), (30, -50, -100)),
               'BlockBack': (0.04, (0.3, 1.4, -2.6), (-190, 10, 15)), 'BlockLow': (0.07, (1.8, 0.7, -1.3), (20, 40, -85)),
               'BlockLeft': (0.03, (-2.2, 1.6, -0.9), (30, 50, 96)), 'BlockTop': (0.06, (0.3, 1.5, -1.5), (-84, 20, 10))}


def turned(r):
    return Rz(r[2]) @ Ry(r[1]) @ Rx(r[0])


def chain(out):
    """World matrices of the storeys in a pose."""
    m, at, ms = np.eye(4), 0.0, {}
    for j, h in JOINTS.items():
        o = out.get(j, {})
        m = m @ T(*(np.array((0, h - at, 0.0)) + np.array(o.get('t', (0, 0, 0))))) @ turned(o.get('r', (0, 0, 0)))
        ms[j], at = m, h
    return ms


def tumble(nm, start, t0, push, lie, t):
    """A loose block's world matrix: falls from `start`, bounces once, comes to rest on a face."""
    end = turned(lie)
    half = np.array(sb.BLOCKS[nm][1]) / 2
    floor = float(np.abs(end[1, :3]) @ half) * 0.9                 # how high its middle lies; a little sunk into the sand
    p0, u = start[:3, 3], t - t0
    fall = (push[1] + math.sqrt(push[1] ** 2 + 2 * G * max(p0[1] - floor, 0.01))) / G
    slide = 0.22                                                    # it skids a little after landing
    if u < fall:
        y, along = p0[1] + push[1] * u - G * u * u / 2, u
    else:
        hop = 0.16 * math.sqrt(2 * G * max(p0[1] - floor, 0.01))
        v = u - fall
        y, along = floor + max(hop * v - G * v * v / 2, 0.0), fall + slide * (1 - math.exp(-v / slide))
    k = min(u / fall, 1.0)
    rock = 0.0 if u < fall else 7 * math.exp(-(u - fall) / 0.12) * math.sin(math.tau * 4 * (u - fall))
    m = turned(tuple(np.array(lie) * (k ** 1.3) + (rock, 0, rock * 0.6)))
    if nm == 'BlockTop':                                           # it starts turned with its storey, the rest near enough upright
        m = m @ start_turn(start, k)
    m[:3, 3] = (p0[0] + push[0] * along, y, p0[2] + push[2] * along)
    return m


def start_turn(start, k):
    """What is left of the turn a block had when it let go."""
    q = mat_to_quat(start[:3, :3])
    a = 2 * math.acos(min(abs(q[3]), 1.0)) * (1 - k)
    n = np.linalg.norm(q[:3])
    if n < 1e-6:
        return np.eye(4)
    x, y, z = q[:3] / n * (1 if q[3] >= 0 else -1)
    c, s, d = math.cos(a), math.sin(a), 1 - math.cos(a)
    m = np.eye(4)
    m[:3, :3] = [[c + x * x * d, x * y * d - z * s, x * z * d + y * s], [y * x * d + z * s, c + y * y * d, y * z * d - x * s],
                 [z * x * d - y * s, z * y * d + x * s, c + z * z * d]]
    return m


def dying(flesh, falls, shut_at):
    """A death clip: `flesh(t)` poses the storeys, the blocks fall free of them, the eyes gutter and close."""
    def fn(t):
        out = flesh(t)
        ms = chain(out)
        for nm, (t0, push, lie) in falls.items():
            if t <= t0:
                continue
            j = next(k for k, v in CARRY.items() if nm in v)
            c = np.array(sb.BLOCKS[nm][0])
            seat = T(*(c - (0, JOINTS[j], 0)))
            m = tumble(nm, chain(flesh(t0))[j] @ seat, t0, push, lie, t)
            riders = [(nm, np.eye(4))]
            if nm == 'BlockTop':                                    # its eye goes with it
                e, _, (yaw, up), _, _ = sb.EYES['Eye0']
                riders.append(('Socket0', T(*(np.array(e) - c)) @ Ry(yaw) @ Rx(-up)))
            for name, on in riders:
                loc = np.linalg.inv(ms[j]) @ m @ on
                out[name] = {'T': tuple(loc[:3, 3]), 'Q': tuple(mat_to_quat(loc[:3, :3]))}
        for n, i in enumerate('32410'):
            s = shut_at + 0.13 * n
            lids(out, i, -bump(t, 0.08, 0.2) + 0.5 * bump(t, s - 0.25, 0.09) + 0.92 * smooth((t - s) / 0.22))
        return out
    return fn


def fold_up(t):                    # the flesh loses what held it up: sways, then folds forward storey by storey into the pool
    rest = (0, 0, 0)
    out = {j: {'r': tuple(track(t, [(0, rest, ''), (0.16, back, 'out'), (a, rest, 'ease'), (b, down, 'blow'), (b + 0.12, tuple(0.93 * np.array(down)), 'out'), (b + 0.3, down, 'ease')]))}
           for j, back, a, b, down in (('J1', (-4, 0, 3), 0.55, 1.25, (24, -8, 8)), ('J2', (-5, 0, -4), 0.5, 1.2, (44, 10, -10)),
                                      ('J3', (-6, 0, 5), 0.45, 1.12, (38, -14, 12)), ('J4', (-6, 0, -5), 0.4, 1.05, (30, 12, -8)))}
    drop = float(track(t, [(0, (0,), ''), (0.5, (0,), ''), (1.25, (-0.26,), 'blow'), (2.6, (-0.33,), 'out')])[0])
    out['J1']['t'] = (0, drop * 0.45, 0)
    out['J2']['t'] = (0, drop, 0)
    out['J3']['t'] = (0, drop * 0.4, 0)
    return out


def thrown_back(t):                # a heavy kill: snapped backwards off its foot, landing on its back
    rest = (0, 0, 0)
    out = {j: {'r': tuple(track(t, [(0, rest, ''), (b, down, 'out'), (c, land, 'blow'), (c + 0.1, tuple(0.92 * np.array(land)), 'out'), (c + 0.25, land, 'ease')]))}
           for j, b, c, down, land in (('J1', 0.14, 0.5, (-14, 4, 0), (-30, 8, 4)), ('J2', 0.18, 0.54, (-20, -6, 5), (-42, -8, 8)),
                                       ('J3', 0.22, 0.58, (-22, 6, -5), (-32, 10, -10)), ('J4', 0.26, 0.62, (-24, -6, 6), (-18, -12, 8)))}
    drop = float(track(t, [(0, (0,), ''), (0.15, (0,), ''), (0.52, (-0.24,), 'blow'), (1.4, (-0.3,), 'out')])[0])
    out['J1']['t'], out['J2']['t'], out['J3']['t'] = (0, drop * 0.45, 0), (0, drop, 0), (0, drop * 0.4, 0)
    return out


CLIPS = [('idle', 6.0, idle), ('charge_bolt', 1.2, charge_bolt), ('laser', 1.8, laser), ('shockwave', 1.1, shockwave), ('stunned', 2.0, stunned),
         ('die', 2.6, dying(fold_up, FALLS, 0.75)), ('die_heavy', 1.4, dying(thrown_back, FALLS_HEAVY, 0.4))]


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'enemies', 'sand_sentry.glb')
    write_glb(out, build(), [Anim(n, ln, fn, fps=30) for n, ln, fn in CLIPS], indexed=True)
    print('wrote', out)


if __name__ == '__main__':
    main()
