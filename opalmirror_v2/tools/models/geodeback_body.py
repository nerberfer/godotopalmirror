"""The Geodeback's flesh: its neck, tail and four legs, sculpted as one body with sculpt_kit and skinned to the skeleton of
geodeback_rig.py (which owns the shell, the head, the crystals and the clips).

The front legs are a tortoise's digging arms: the elbow stands out to the side and back, the forearm comes down forward
onto a broad flat hand with five claws. The hind legs are heavier in the thigh, the knee out and forward, the foot set
back under it with four blunter claws. Each leg is three bones: Hip (the upper leg), Shin and Foot.
"""
import math

import numpy as np
from PIL import Image

import sculpt_kit
from sculpt_kit import Sculpt, finish, roughen, weights

LO, HI = (-1.8, -0.06, -2.15), (1.8, 1.5, 1.6)
VOX = 0.018
ANKLE = 0.17                    # how high the ankle stands over the sole
# leg: hip, knee (or elbow), foot (on the floor, under the ankle)
LEGS = {}
for _s, _n in ((1, 'R'), (-1, 'L')):
    LEGS['F' + _n] = (np.array((_s * 0.84, 0.9, 0.6)), np.array((_s * 1.2, 0.63, 0.5)), np.array((_s * 1.1, 0.0, 0.9)))
for _s, _n in ((1, 'R'), (-1, 'L')):
    LEGS['B' + _n] = (np.array((_s * 0.8, 0.88, -1.0)), np.array((_s * 1.13, 0.6, -0.76)), np.array((_s * 1.0, 0.0, -1.16)))
TAIL = ((0.0, 0.7, -1.45), (0.03, 0.42, -1.78), (0.1, 0.3, -2.06))


def toes_way(k):
    """Which way a foot points: forward and a little out."""
    d = np.array((1 if k[1] == 'R' else -1, 0.0, 2.4 if k[0] == 'F' else 2.0))
    return d / np.linalg.norm(d)


def leg(s, k):
    hip, knee, foot = LEGS[k]
    sg = 1 if k[1] == 'R' else -1
    front = k[0] == 'F'
    H, S, F = 'Hip' + k, 'Shin' + k, 'Foot' + k
    ank = foot + (0, ANKLE, 0)
    fw = toes_way(k)
    side = np.cross((0, 1, 0), fw)
    out = np.array((sg, 0.0, 0.0))
    if front:
        s.limb(H, [(*hip, 0.29), (*(hip * 0.45 + knee * 0.55 + (0, 0.03, 0)), 0.27), (*knee, 0.2)])
        s.blob(H, hip * 0.55 + knee * 0.45 + (0, 0.09, 0.07), (0.2, 0.18, 0.2))                   # the shoulder's muscle
        s.limb(S, [(*knee, 0.2), (*(knee * 0.62 + ank * 0.38 + out * 0.02), 0.225), (*ank, 0.155)])
        s.blob(S, knee * 0.7 + ank * 0.3 + (0, 0, -0.1), (0.15, 0.2, 0.13))                       # forearm, behind
        s.rock_blob(H, knee + out * 0.07 + (0, 0.05, -0.08), (0.13, 0.13, 0.13), 11, stone=False)  # the elbow's bone
    else:
        s.limb(H, [(*hip, 0.33), (*(hip * 0.5 + knee * 0.5), 0.31), (*knee, 0.22)])
        s.blob(H, hip * 0.5 + knee * 0.5 + (0, 0.0, 0.1), (0.24, 0.24, 0.22))                     # the thigh
        s.limb(S, [(*knee, 0.215), (*(knee * 0.6 + ank * 0.4 - fw * 0.06), 0.215), (*ank, 0.165)])
        s.blob(S, knee * 0.55 + ank * 0.45 - fw * 0.13, (0.15, 0.19, 0.15))                       # the calf
        s.rock_blob(H, knee + (out + fw) * 0.07, (0.13, 0.14, 0.13), 13, stone=False)              # the kneecap
        s.blob(F, foot - fw * 0.13 + (0, 0.08, 0), (0.14, 0.1, 0.14))                             # the heel
    s.blob(F, foot + fw * 0.07 + (0, 0.1, 0), (0.24, 0.12, 0.24))
    spread = (-0.62, -0.31, 0.0, 0.31, 0.62) if front else (-0.5, -0.17, 0.17, 0.5)
    for i, a in enumerate(spread):
        a = a * (1.15 if front else 1.0)
        d = fw * math.cos(a) + side * math.sin(a)
        b = foot + d * 0.17 + side * math.sin(a) * 0.07
        tip = foot + d * (0.33 if front else 0.29) + side * math.sin(a) * 0.08
        s.limb(F, [(*(b + (0, 0.1, 0)), 0.075), (*(tip + (0, 0.085, 0)), 0.066)], 0.02)
        ln = (0.2 if front else 0.13) * (1.0 - 0.25 * abs(a))
        if k == 'FL' and i == 1:
            ln *= 0.4                                                                            # one claw broken short
        s.claw(F, [(*(tip + d * 0.02 + (0, 0.1, 0)), 0.046), (*(tip + d * ln * 0.55 + (0, 0.09, 0)), 0.034),
                   (*(tip + d * ln + (0, 0.022, 0)), 0.012)])


def scutes(s, k):
    """Where the stones on the outside of a leg sit, shingled like a tortoise's; the inside is left as hide. A list of
    (bone, the stone's middle, the way it faces, its rim: points on the skin)."""
    hip, knee, foot = LEGS[k]
    sg = 1 if k[1] == 'R' else -1
    ank = foot + (0, ANKLE, 0)
    fw = toes_way(k)
    out = np.array((sg, 0.0, 0.0))
    rng = np.random.default_rng(20 + 17 * list(LEGS).index(k))
    shin = (-30, 38, 104) if k[0] == 'F' else (22, 92)
    spots = [('Shin', knee, ank, t, a + (22 if i else 0), sz) for i, (t, sz) in enumerate(((0.3, 0.135), (0.68, 0.105))) for a in shin]
    spots += [('Hip', hip, knee, t, a, 0.16) for t, a in ((0.45, 48), (0.5, -18), (0.55, 108))]
    found = []
    for bone, a0, a1, t, a, sz in spots:
        c = a0 * (1 - t) + a1 * t
        a = math.radians(a + rng.uniform(-6, 6))
        d = fw * math.cos(a) + out * math.sin(a) + (0, 0.5 if bone == 'Hip' else 0.12, 0)
        d /= np.linalg.norm(d)
        p, _ = s.hit(c + d * 0.7, -d, 0.9, bone + k)
        if p is None:
            continue
        u = np.cross((0, 1, 0), d)
        u /= np.linalg.norm(u)
        v = np.cross(d, u)
        n, off = int(rng.integers(5, 8)), rng.uniform(0, math.tau)
        rim = []
        for i in range(n):
            th = off + math.tau * (i + rng.uniform(-0.18, 0.18)) / n
            r = sz * rng.uniform(0.85, 1.12)
            q, _ = s.hit(p + (u * math.cos(th) + v * math.sin(th) * 1.1) * r + d * 0.3, -d, 0.45, bone + k)
            if q is not None:
                rim.append(q)
        if len(rim) >= 4:
            found.append((bone + k, p, d, rim))
    return found


def sculpt(neck_pts, neck_rad):
    sculpt_kit.DOMAIN = (LO, HI)
    sculpt_kit._CELLS.clear()
    bones = ['Shell', 'Neck', 'Neck2', 'Head', 'Tail'] + [b + k for k in LEGS for b in ('Hip', 'Shin', 'Foot')]
    s = Sculpt(VOX, LO, HI, bones)
    folds = []
    # the neck, with a line of vertebrae and a sinew down each side
    P = [np.array(p) for p in neck_pts]
    for b, i in (('Neck', 0), ('Neck2', 1), ('Head', 2)):
        s.limb(b, [(*P[i], neck_rad[i]), (*P[i + 1], neck_rad[i + 1])])
        q = (P[i] + P[i + 1]) / 2
        s.rock_blob(b, q + (0, neck_rad[i] * 0.93, 0), (0.075, 0.07, 0.09), 31 + i, stone=False)
        for sg in (1, -1):
            s.limb(b, [(*(P[i] + (sg * neck_rad[i] * 0.8, -0.05, 0)), 0.06),
                       (*(P[i + 1] + (sg * neck_rad[i + 1] * 0.75, -0.09, 0)), 0.05)], 0.03)
    folds.append((P[1], (0, 0.1, 1), 0.36, 0.085))
    # hide filling the shell's openings, for a limb to come out of a hollow and not from under a skirt of stone
    s.blob('Shell', (0, 0.96, 0.84), (0.38, 0.3, 0.3))
    for k, (hip, knee, foot) in LEGS.items():
        s.blob('Shell', hip * (0.96, 1, 0.96) + (0, 0.04, 0), (0.36, 0.28, 0.36))
    s.limb('Tail', [(*TAIL[0], 0.2), (*TAIL[1], 0.12), (*TAIL[2], 0.035)])
    for i, t in enumerate((0.25, 0.6, 1.0, 1.4)):                                             # a crest of spurs along it
        a = np.array(TAIL[int(t)]) * (1 - t % 1) + np.array(TAIL[int(t) + 1]) * (t % 1)
        r = 0.2 - 0.09 * t
        s.limb('Tail', [(*(a + (0, r * 0.8, 0)), 0.05 - 0.007 * i), (*(a + (0, r + 0.09 - 0.012 * i, -0.09)), 0.012)], 0.01)
    for k in LEGS:
        leg(s, k)
        hip, knee, foot = LEGS[k]
        folds.append((knee * 0.96 + (0, 0, 0.02), foot + (0, ANKLE, 0) - hip, 0.2, 0.075))
        folds.append((foot + (0, ANKLE + 0.02, 0), (0, 1, 0), 0.2, 0.06))
    roughen(s, folds)
    s.acc[:, :int(math.ceil((0.0 - LO[1]) / VOX)), :] = -0.3                                  # flat on the floor
    return s, folds


def flesh(order, outline, neck_pts, neck_rad, skin, horn, tris=17000, density=48):
    """The body's Mesh, bound to `order`, the function that gives any points the skin's weights, the sculpt and its folds."""
    s, folds = sculpt(neck_pts, neck_rad)
    m, v, f = finish(s, 'Flesh', tris, density, outline, ramps={'skin': skin, 'horn': horn}, folds=folds, low=False, lift=-0.2)
    # clustered pixels, no lone specks: how Drayton picked this enemy's surface. A texel unlike all four of its
    # neighbours takes the colour of the one before it
    mat = next(iter(m.groups))
    a = np.asarray(mat.tex.convert('RGB')).copy()
    lone = np.ones(a.shape[:2], bool)
    for ax, by in ((0, 1), (0, -1), (1, 1), (1, -1)):
        lone &= (a != np.roll(a, by, ax)).any(-1)
    a[lone] = np.roll(a, 1, 1)[lone]
    mat.tex = Image.fromarray(a)
    J, W, _ = weights(s, v, f, order)
    from scipy.spatial import cKDTree
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        return J[i], W[i]
    m.binder = binder
    return m, binder, s, folds
