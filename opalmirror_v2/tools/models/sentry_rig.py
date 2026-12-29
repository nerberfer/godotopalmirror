"""The Sand Sentry's skeleton, parts and clips. Run: python3 sentry_rig.py [out.glb]   (the shapes are sentry_body.py)"""
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor
from functools import lru_cache

import numpy as np

import sentry_body as sb
from glb_kit import Anim, Material, Mesh, Node, Rx, Ry, Rz, T, mat_to_quat, paint_noise, to_img, write_glb

# Each joint carries one storey of the tower: the flesh between storeys is what bends.
JOINTS = {'J1': 0.25, 'J2': 0.93, 'J3': 1.35, 'J4': 1.8}                       # name -> the height it turns at
CARRY = {'J1': ('Eye3', 'BlockLow', 'BlockHeel'), 'J2': ('Eye2', 'Eye4', 'BlockLeft', 'BlockRight'),
         'J3': ('Eye1', 'BlockBack'), 'J4': ('BlockTop', 'Eye0')}


def _part(nm):
    s = sb.core() if nm == 'Core' else sb.rubble() if nm == 'Rubble' else sb.block(nm)
    m, v, f = sb.painted(s, nm, sb.TRIS.get(nm, sb.TRIS['Block']), 0.0, nm == 'Core')
    return nm, m, s


def shift(m, by):
    for g in m.groups.values():
        g[0] = [np.asarray(p) - by for p in g[0]]
    return m


# ---------------------------------------------------------------- the pieces each block breaks into when it dies

PIECES = {'BlockTop': 20, 'BlockLeft': 11, 'BlockRight': 10, 'BlockBack': 9, 'BlockLow': 11, 'BlockHeel': 10}
BITS = {}                                                      # piece name -> (its block, its middle from the block's, its radius)


def bits(nm, mesh, inside):
    """A block's own triangles shared out between pieces, each closed by a wedge running in to the block's heart, closed by a blunt wedge toward the block's heart, so The game hides them (EnemyModel, `Bit*`) and swaps them in for the block at death."""
    tris = [(mat, k) for mat, g in mesh.groups.items() for k in range(0, len(g[0]), 3)]
    mid = np.array([np.mean(mesh.groups[m][0][k:k + 3], axis=0) for m, k in tris])
    rng = np.random.default_rng(sum(map(ord, nm)))
    n = PIECES[nm]
    seeds = [mid[rng.integers(len(mid))]]
    while len(seeds) < n:                                      # spread the pieces over the block, unevenly
        far = np.min([np.linalg.norm(mid - q, axis=1) for q in seeds], axis=0)
        seeds.append(mid[rng.choice(len(mid), p=far ** 2 / (far ** 2).sum())])
    near = np.argmin([np.linalg.norm(mid - q, axis=1) for q in seeds], axis=0)
    out = []
    for b in range(n):
        own = [tris[i] for i in np.nonzero(near == b)[0]]
        if len(own) < 6:
            continue
        c = mid[near == b].mean(0) * 0.8
        m = Mesh(f'Bit{nm[5:]}{b}', smooth=mesh.smooth)
        edges = {}
        for mat, k in own:
            g = mesh.groups[mat]
            q = [np.asarray(p) - c for p in g[0][k:k + 3]]
            m.tri(mat, *q, *g[1][k:k + 3])
            for x, y in ((0, 1), (1, 2), (2, 0)):
                kx, ky = tuple(np.round(q[x], 4)), tuple(np.round(q[y], 4))
                if (ky, kx) in edges:
                    del edges[(ky, kx)]
                else:
                    edges[(kx, ky)] = (q[x], q[y])
        heart = -c * 0.5                                       # part of the way to the block's middle: chunky, not a spike
        side = np.cross(c, (0.3, 1.0, 0.2)); side /= np.linalg.norm(side)
        flat = np.stack([side, np.cross(c / np.linalg.norm(c), side)], 1) * 2.4        # its broken face, seen square on
        for x, y in edges.values():
            m.tri(inside, y, x, heart, *[tuple(q @ flat) for q in (y, x, heart)])
        BITS[m.name] = (nm, c, float(np.linalg.norm(mid[near == b] - mid[near == b].mean(0), axis=1).max()))
        out.append(Node(m.name, m, t=tuple(c)))
    return out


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
    eye = Material('sentry_eye', sb.eye_tex(), rough=0.7, emissive=sb.EYE_GLOW, emissive_tex=True)
    lidm = Material('sentry_lid', sb.lid_tex(), rough=0.6, double=True)
    blood = Material('sentry_blood', to_img(paint_noise(8, 8, list(sb.BLOOD), [60, 25, 15], 5, cluster=2)),
                     rough=0.15, emissive=sb.BLOOD_GLOW, emissive_tex=sb.BLOOD_GLOW is not None)
    poolm = Material('sentry_pool', to_img(paint_noise(32, 32, list(sb.POOL), [42, 28, 20, 10], 52, cluster=2)), rough=0.25)
    inside = Material('sentry_inside', to_img(paint_noise(24, 24, list(sb.INSIDE), [42, 28, 20, 10], 77, cluster=2)), rough=0.9)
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
                shift(m, c)
                joints[j].add(Node(nm, m, t=tuple(c - where[j])))
                for b in bits(nm, m, inside):
                    b.t = b.t + c - where[j]
                    joints[j].add(b)
                continue
            c, r, (yaw, up), _, (a, b) = sb.EYES[nm]
            i = nm[-1]
            sock = joints[j].add(Node('Socket' + i, t=tuple(np.array(c) - where[j]), r=(-up, yaw, 0)))
            sock.add(Node(nm, sb.eyeball(nm, r, eye)), Node('LidU' + i, sb.lid('LidU' + i, r, a, True, lidm)),
                     Node('LidL' + i, sb.lid('LidL' + i, r, b, False, lidm)))
    return root


def shut_by(nm):
    """How far an eye's upper and lower lid turn (degrees) to meet: the wider it stands open, the further."""
    a, b = sb.EYES[nm][4]
    return 0.72 * (a + b), 0.28 * (a + b)


SHUT = {nm[-1]: shut_by(nm) for nm in sb.EYES}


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
        lids(out, i, shut)
    return out


# ---------------------------------------------------------------- attacks: a few key poses, each part a little late

LAG = {'J1': 0.0, 'J2': 0.025, 'J3': 0.05, 'J4': 0.075}        # s, foot first and the top block last
STARE = {'U': -13.0, 'L': 11.0}                                # lids flung wide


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
        u, l = (SHUT[i][0] * shut, -SHUT[i][1] * shut) if shut > 0 else (-STARE['U'] * shut, -STARE['L'] * shut)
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


def heave(t, moves, v=0.0):
    """Tons of rock (Drayton: it is made of rock, so nothing bends over smoothly; and many quick little shoves looked like a
    glitch). [(from, to, value, how)] in frames of 1/30 s: a long move that starts slowly, grinds up to speed and stops hard on `to`,
    then gives back a little. how: 'heave', 'slam' (all its speed at the end), 'press' (a steady grind) or 'back' (soft at both ends)."""
    f = t * 30.0
    for a, b, to, how in moves:
        if f <= a:
            break
        if f < b:
            k = (f - a) / (b - a)
            k = {'heave': k * k * (1.6 - 0.6 * k), 'slam': k ** 3, 'whip': k ** 7, 'press': k, 'back': smooth(k)}[how]
            return v + (to - v) * k
        give = (to - v) * -0.05 * math.sin((f - b) * math.pi / 3.0) * math.exp(-(f - b) / 2.0) if how == 'heave' else 0.0
        v = to
        if give and all(f <= m[0] for m in moves if m[0] >= b):
            return v + give
    return v


def tower(t, turns, drops=None):
    """The storeys from their tracks: joint -> (pitch, turn, lean), each a list of moves."""
    return {j: {'r': tuple(heave(t, m) for m in turns[j]), 't': (0, heave(t, (drops or {}).get(j, [])), 0)} for j in JOINTS}


def charge_bolt(t):                # 1.2 s, fires at 0.7 (frame 21): the foot heaves over to one side in one piece, then the top is levered back over it, and it
    def part(a, b, x, y, z, hit, back):      # all slams upright and forward. The lean is gone by frame 19.5: the shot leaves the top eye on frame 20 and must not start to one side
        return ([(a, b, x, 'heave'), (16.5, 21, hit, 'whip'), (*back, 0.0, 'back')], [(a, b, y, 'heave'), (16.5, 20.5, 0.0, 'slam')],
                [(a, b, z, 'heave'), (16.5, 19.5, 0.0, 'slam')])
    foot, top = (25, 33), (26, 35.5)
    out = tower(t, {'J1': part(1, 9, -7, 3, 5, 7, foot), 'J2': part(1, 9, -8, 5, 9, 8, foot),
                    'J3': part(6.5, 15.5, -9, -4, 5, 9, top), 'J4': part(6.5, 15.5, -10, -4, 19, 12, top)})
    lids(out, '0123', -smooth((t - 0.1) / 0.35) * (1 - smooth((t - 0.95) / 0.25)) + 1.6 * bump(t, 0.76, 0.1))
    turn = -sum(out[j]['r'][1] for j in JOINTS)
    look = smooth(t / 0.2) * (1 - smooth((t - 0.9) / 0.3))
    for i, share in (('3', 0.25), ('2', 0.6), ('1', 0.8), ('0', 1.0)):          # the eyes stay on you as it turns
        out['Eye' + i] = {'r': (0, turn * share * look, 0)}
    return out


# how far its slabs are pushed out like shoulders as the top comes down (m), and how far they lean out: any further and they leave the fingers of flesh that hold them
HUNCH = {'BlockLeft': (-0.1, 0.02, 0.03, 5), 'BlockRight': (0.1, 0.02, 0.03, -5), 'BlockLow': (0.07, 0, 0.03, 0), 'BlockHeel': (-0.08, 0, 0.02, 0)}


def laser(t):                      # 1.8 s, fires at 1.1 (frame 33): the foot sinks forward, the top comes down on it over its shut eye and pushes the slabs out, it
    def part(a, b, x, more, up, back):       # all grinds lower, then heaves up and the eye flies open
        return [(a, b, x, 'heave'), (b + 1, 29, x + more, 'press'), (29, 33, up, 'slam'), (*back, 0.0, 'back')]
    foot, top = (40, 51), (42, 53.5)
    out = tower(t, {'J1': (part(1.5, 11, 6, 2, -4, foot), [], []), 'J2': (part(1.5, 11, 16, 2, -5, foot), [(1.5, 11, -4, 'heave'), (29, 33, 0, 'slam')], []),
                    'J3': (part(8, 20, 20, 3, -5, top), [], []), 'J4': (part(8, 20, 23, 4, -3, top), [(8, 20, 4, 'heave'), (29, 33, 0, 'slam')], [])},
                {'J2': part(1.5, 11, -0.09, -0.01, 0.03, foot), 'J3': part(8, 20, -0.11, -0.02, 0.03, top), 'J4': part(8, 20, -0.09, -0.02, 0.03, top)})
    wide = heave(t, [(13, 20, 1.0, 'heave'), (29, 33, 0.0, 'slam')])
    for nm, (x, y, z, roll) in HUNCH.items():
        out[nm] = {'t': (x * wide, y * wide, z * wide), 'r': (0, 0, roll * wide)}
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


def landing(nm, start, push, lie):
    """How long a block falls."""
    floor = float(np.abs(turned(lie)[1, :3]) @ (np.array(sb.BLOCKS[nm][1]) / 2)) * 0.9
    return (push[1] + math.sqrt(push[1] ** 2 + 2 * G * max(start[1, 3] - floor, 0.01))) / G


def loose(start, t0, v, spin, rest, t):
    """One piece flying free: falls, hops once, skids and stops turning."""
    u, p0 = t - t0, start[:3, 3]
    fall = (v[1] + math.sqrt(v[1] ** 2 + 2 * G * max(p0[1] - rest, 0.001))) / G
    if u < fall:
        y, along = p0[1] + v[1] * u - G * u * u / 2, u
    else:
        w, hop = u - fall, 0.25 * math.sqrt(2 * G * max(p0[1] - rest, 0.001))
        y, along = rest + max(hop * w - G * w * w / 2, 0.0), fall + 0.14 * (1 - math.exp(-w / 0.14))
    m = turned(tuple(np.array(spin) * along)) @ start
    m[:3, 3] = (p0[0] + v[0] * along, y, p0[2] + v[2] * along)
    return m


def dying(flesh, falls, shut_at, burst=False):
    """A death clip: `flesh(t)` poses the storeys. Pieces shake loose from each block and drop, then what is left of it
    comes away whole and smashes on the floor (`burst`: every block blows apart where it stands). The eyes gutter and close."""
    storeys = lru_cache(None)(lambda t: chain(flesh(t)))
    seats = {nm: (next(k for k, v in CARRY.items() if nm in v), np.array(sb.BLOCKS[nm][0])) for nm in falls}

    def seated(nm, t):
        j, c = seats[nm]
        return storeys(t)[j] @ T(*(c - (0, JOINTS[j], 0)))
    ends = {nm: t0 + landing(nm, seated(nm, t0), push, lie) for nm, (t0, push, lie) in falls.items()}

    @lru_cache(None)
    def block(nm, t):
        t0, push, lie = falls[nm]
        return seated(nm, t) if t <= t0 else tumble(nm, seated(nm, t0), t0, push, lie, t)

    def plan(name, nm, c, r):
        """When a piece leaves its block, how fast, how it spins."""
        g = np.random.default_rng(sum(map(ord, name)) * 7 + burst)
        t0, push, _ = falls[nm]
        out = np.array(c) / (np.linalg.norm(c) or 1.0)
        if burst:
            go = t0 + g.uniform(0, 0.05)
            v = np.array(push) * g.uniform(0.6, 1.2) + out * g.uniform(0.6, 1.8)
        elif g.random() < 0.35 and name != 'Socket0':
            go = g.uniform(0.15, 0.95) * ends[nm] - 0.05        # an early one: shaken off the standing tower
            go = min(max(go, 0.1), max(t0 - 0.02, 0.1))
            v = out * g.uniform(0.3, 0.8)
        else:
            go = ends[nm] + g.uniform(0, 0.03)
            v = np.array(push) * 0.5 + block(nm, go)[:3, :3] @ out * g.uniform(0.7, 1.7) + (0, g.uniform(0.3, 1.1), 0)
        return go, v, g.uniform(-420, 420, 3), max(r * g.uniform(0.35, 0.55), 0.03)
    plans = {}

    def fn(t):
        out = flesh(t)
        ms = storeys(t)
        e, r0, (yaw, up), _, _ = sb.EYES['Eye0']
        eye = (np.array(e) - sb.BLOCKS['BlockTop'][0])
        riders = {**BITS, 'Socket0': ('BlockTop', eye, r0 * 1.7)}
        for name, (nm, c, r) in riders.items():
            if name not in plans:
                plans[name] = plan(name, nm, c, r)
            go, v, spin, rest = plans[name]
            on = T(*c) @ (Ry(yaw) @ Rx(-up) if name == 'Socket0' else np.eye(4))
            if t <= go:
                m = block(nm, t) @ on
                if name != 'Socket0':
                    k = smooth((t - go + 0.25) / 0.25) * 0.012       # it trembles before it goes
                    m = T(k * math.sin(t * 90 + r * 50), k * math.sin(t * 77 + r * 90), 0) @ m
            else:
                m = loose(block(nm, go) @ on, go, v, spin if name != 'Socket0' else (90, 0, 25), rest, t)
            loc = np.linalg.inv(ms[seats[nm][0]]) @ m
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
         ('die', 2.6, dying(fold_up, FALLS, 0.75)), ('die_heavy', 1.4, dying(thrown_back, FALLS_HEAVY, 0.4, True))]


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'enemies', 'sand_sentry.glb')
    write_glb(out, build(), [Anim(n, ln, fn, fps=60 if n in ('charge_bolt', 'laser') else 30) for n, ln, fn in CLIPS], indexed=True)
    print('wrote', out)


if __name__ == '__main__':
    main()
