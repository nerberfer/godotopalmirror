"""The Elder Burrower, the Sandstone boss: the Dune Burrower's own body (burrower_rig.py), older and far longer.

Its back is bleached and crusted by the sand, a crest of horn runs down it, its hooks are long. It has
the Burrower's clips and its own, for the fight in scripts/Enemies/burrower_boss.gd:
  scythe_high, scythe_low, scythe_both, scythe_triple
                                         the whole neck swings round it at head height, along the floor, or out and back
  breach                                 the whole worm leaps out of the floor, over, and in again
  hauled                                 a counter drags it a notch out of the sand
  beach, beached, dive, die_beached      dragged right out onto the floor, belly up; then back down; or dying there
"""
import math
import os
import sys

import numpy as np

from burrower_rig import TAU, Pose, bump, dune_burrower, ramp, unit
from glb_kit import mat_to_quat

LOOK = {
    'at': (610.0, 0.15),                 # the neck's foot stands over the origin: it turns and is hit round that
    'stub': 3.4,
    'slam': (0.0, 0.0, 1.8),             # AbSandWave.slam_reach / the model's scale
    'spines': True,
    'hooks': (1.35, 1.6, 1.3, 1.3, 1.5, 1.4),
    'back': ['#17110f', '#2e2420', '#4a3b32', '#6b5746', '#8a7058', '#a98b6a', '#c6a882', '#dec49c', '#efdfbe'],
    'flank': ['#120708', '#260c10', '#3f1118', '#5c1820', '#7a2428', '#983630', '#b4503c', '#cc7450'],
    'belly': ['#1c0a0a', '#3c1412', '#64211d', '#8c3429', '#ae4e3a', '#c86e52', '#dc9270'],
    'gullet': (0.75, 0.16, 0.04),
}

# The fight's own timings (scripts/Enemies/abilities/ab_scythe.gd, ab_breach.gd and burrower_boss.gd use the same)
WIND = 1.2                              # a scythe's wind-up
PASS = 0.9                              # s one swing takes
TURN = 0.55                             # s between the swing out and the swing back
SWING = 150.0                           # degrees each side of where it faces
BREACH = 1.2
WAVE_GAP = 1.35                         # s between the waves of one slam (AbSandWave)
SPAN = 4.0                              # m from where it comes out to where it goes in


def swing(x):
    """How far through a swing it is (0..1) at x of its time: AbScythe.swing."""
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def boss_clips(g):
    UP, U, S, N, js, names = g.UP, g.U, g.S, g.N, g.js, g.names

    # ------------------------------------------------------------------ the scythe
    def reach(ctrl, deg):
        """The neck lying along ctrl (forward, up), each stretch of it turned to its own angle deg (0 = +Z, the player)."""
        P = g.curve(ctrl, (0, 1))
        a = np.radians(deg)
        c, s = np.cos(a), np.sin(a)
        turn = lambda v: np.stack([v[:, 0] * c + v[:, 2] * s, v[:, 1], -v[:, 0] * s + v[:, 2] * c], 1)
        return Pose(turn(P.t), turn(np.broadcast_to(P.f, (N, 3))))

    HIGH = [(0, 0), (-0.12, 0.75), (0.2, 1.35), (1.0, 1.55), (2.1, 1.5), (3.2, 1.46), (4.4, 1.44)]
    COCK_HIGH = [(0, 0), (-0.35, 0.85), (-0.35, 1.8), (0.35, 2.25), (1.1, 2.0), (1.6, 1.7), (2.2, 1.6)]
    LOW = [(0, 0), (0.12, 0.42), (0.6, 0.42), (1.4, 0.24), (2.4, 0.2), (3.4, 0.2), (4.6, 0.2)]
    COCK_LOW = [(0, 0), (-0.3, 0.6), (-0.15, 1.15), (0.6, 0.95), (1.2, 0.45), (1.9, 0.24), (2.6, 0.22)]

    def scythe(kinds):
        n = len(kinds)
        length = WIND + n * PASS + (n - 1) * TURN + 0.75
        ctrl = {'high': (HIGH, COCK_HIGH), 'low': (LOW, COCK_LOW)}

        def fn(t):
            deg = np.full(N, SWING)                     # it starts drawn round to its left and swings right first
            pose = None
            k_mow = 0.0
            for i, kind in enumerate(kinds):
                t0 = WIND + i * (PASS + TURN)
                side = 1 if i % 2 == 0 else -1
                out, cock = ctrl[kind]
                if t < t0 or i == 0:
                    # winding: coiled back over that side, creeping further round
                    k = ramp(t, t0 - (0.8 if i == 0 else TURN), t0 - 0.12)
                    pose_c = reach(cock, np.full(N, side * (SWING + 22 * ramp(t, t0 - 0.5, t0 - 0.05) - 22 * swing((t - t0 + 0.05) / 0.05))))
                    if i == 0:
                        pose = g.mix(g.REST, pose_c, ramp(t, 0.0, 0.6))
                    else:
                        pose = g.mix(pose, pose_c, k)
                if t >= t0 - 0.12:
                    lag = 0.05 * U
                    d = np.array([side * SWING * (1 - 2 * swing((t - l - t0) / PASS)) for l in lag])
                    go = reach(out, d)
                    pose = g.mix(pose, go, ramp(t, t0 - 0.12, t0 + 0.1)) if t < t0 + 0.1 else go
                    k_mow = max(k_mow, bump(t, t0 - 0.05, t0 + PASS + 0.15))
            end = WIND + n * PASS + (n - 1) * TURN
            pose = g.mix(pose, g.REST, ramp(t, end + 0.15, length))
            shiver = ramp(t, 0.6, 1.0) * (1 - ramp(t, WIND - 0.1, WIND))
            pose = g.ripple(pose, 0.035 * shiver * np.sin(TAU * 10 * t - 6 * U), 0.03 * shiver * np.sin(TAU * 8 * t - 5 * U)
                            + 0.05 * k_mow * g.ENV * np.sin(TAU * 3 * t - 5 * U))
            coil = -0.13 * ramp(t, 0.1, 0.8) * (1 - ramp(t, WIND - 0.1, WIND + 0.12))
            o = 0.15 + 0.7 * ramp(t, 0.4, 1.0) * (1 - ramp(t, end, end + 0.4))
            return g.frame(g.keys_of(pose, coil + 0.12 * k_mow + g.squeeze(t, 0.8, 1.3, 0.05)), g.jaws(o, 0.9 * o, t, 0.04))
        return length, fn

    # ------------------------------------------------------------------ the whole body along a line on or over the floor
    BODY = g.s_head

    class Way:
        """A line for the whole worm: points, the flat way its belly leans at each, how far it is rolled over (degrees)."""

        def __init__(w, parts):
            P, F, R = [], [], []
            for pts, f, roll in parts:
                pts = np.asarray(pts, float)
                f = np.broadcast_to(np.asarray(f, float), pts.shape)
                roll = np.broadcast_to(np.asarray(roll, float), len(pts))
                P.append(pts); F.append(f); R.append(roll)
            P, F, R = np.vstack(P), np.vstack(F), np.concatenate(R)
            keep = np.r_[True, np.linalg.norm(np.diff(P, axis=0), axis=1) > 1e-6]
            w.P, w.F, w.R = P[keep], F[keep], R[keep]
            w.s = np.r_[0, np.cumsum(np.linalg.norm(np.diff(w.P, axis=0), axis=1))]

        def at(w, s):
            s = np.clip(s, 0, w.s[-1])
            pick = lambda X: np.stack([np.interp(s, w.s, X[:, d]) for d in range(3)], 1)
            return pick(w.P), pick(w.F), np.interp(s, w.s, w.R)

        def where(w, test):
            return w.s[int(np.argmax([test(p) for p in w.P]))]

    def lay(way, head, wob=0.0, t=0.0, lift=None, roll=0.0, side=None):
        """Joint keys for the worm with its head `head` metres along `way`; wob: gulps running along it; lift: metres up."""
        phase = TAU * (js / 1.6 - t * 1.8)
        P, F, R = way.at(js - BODY + head + wob * np.sin(phase))
        if lift is not None:
            P = P + lift[:, None] * UP
        if side is not None:
            P = P + side[:, None] * unit(np.cross(UP, F))
        T_ = unit(np.gradient(P, axis=0))
        fat = 1 - 0.75 * wob * TAU / 1.6 * np.cos(phase)
        fat[-3:] = 1
        out = {}
        for i, nm in enumerate(names):
            B = g.upright(T_[i], unit(F[i]))
            a = math.radians(R[i] + (roll if np.isscalar(roll) else roll[i]))
            c, s = math.cos(a), math.sin(a)
            x, z = B[:, 0] * c + B[:, 2] * s, -B[:, 0] * s + B[:, 2] * c
            out[nm] = {'T': P[i], 'Q': mat_to_quat(np.c_[x, B[:, 1], z] @ g.REST_UP[i].T @ g.rest_F[i][1]), 's': (fat[i], 1.0, fat[i])}
        return out

    def bez(a, b, c, d, n=50):
        v = np.linspace(0, 1, n)[:, None]
        a, b, c, d = (np.asarray(x, float) for x in (a, b, c, d))
        return (1 - v) ** 3 * a + 3 * (1 - v) ** 2 * v * b + 3 * (1 - v) * v ** 2 * c + v ** 3 * d

    down = lambda at, m: np.asarray(at, float) - np.linspace(0, m, 60)[:, None] * UP

    # Breach: out of the floor where you stood, over in one long arch, and in again SPAN further on (+Z).
    Z = (0, 0, 1)
    over = Way([(down((0, 0, 0), BODY + 1)[::-1], Z, 0), (bez((0, 0, 0), (0, 3.7, 0.1), (0, 3.7, SPAN - 0.1), (0, 0, SPAN)), Z, 0),
                (down((0, 0, SPAN), BODY + 3), Z, 0)])
    out_s, in_s = over.where(lambda p: p[1] >= -1e-6), over.where(lambda p: p[2] > SPAN - 0.02 and p[1] < 0.02)

    def breach(t):
        far = in_s + BODY + 0.4 - out_s
        u = min(max(t / (BREACH - 0.08), 0), 1)
        head = out_s + 0.25 + far * (u ** 0.9)
        into = ramp(t, 0.40, 0.52)
        shut = ramp(t, 0.22, 0.42)
        return g.frame(lay(over, head, 0.05, t), g.jaws(1.0 - 0.9 * shut, 1.2 - 1.9 * shut),
                       {'Hump': {'t': (0, -0.7, 0)}},
                       {**g.dirt('DirtBase', 1.25 * ramp(t, -0.1, 0.07) * (1 + 0.2 * ramp(t, 0.1, 0.8)), 1.8 * (1 - ramp(t, 0.15, 1.1)) + 0.001),
                        'DirtHead': {'s': tuple(1000 * x for x in (max(0.001, 1.15 * into), max(0.001, 1.15 * into * (1.6 - 1.3 * ramp(t, 0.6, 1.2))), max(0.001, 1.15 * into))),
                                     'T': np.array([0.0, 0.0, SPAN])}})

    # Beached: dragged up out of its hole, over, and down in one loose coil round it, rolling onto its back; the head lolls
    # out toward the player. The dive goes on along the same line.
    r0, r1, turns = 0.95, 1.6, 1.0
    a = np.linspace(0, TAU * turns, 160)
    rad = r0 + (r1 - r0) * a / a[-1]
    LIE = 0.33                                        # the middle of a body lying on the floor
    start = math.radians(200)
    coil = np.stack([rad * np.sin(start + a), np.full(160, LIE), rad * np.cos(start + a)], 1)
    tan = unit(np.gradient(coil, axis=0))
    t_end, last = tan[-1], coil[-1]
    outw = unit(last * [1, 0, 1])
    tail = bez(last, last + t_end * 0.45, last + t_end * 0.75 + outw * 0.35, last + t_end * 0.8 + outw * 0.95, 30)
    head_way = unit(tail[-1] - tail[-2])
    arc0 = bez((0, 0, 0), (0, 2.9, 0), coil[0] - tan[0] * 1.0 + 2.6 * UP, coil[0], 60)
    f0 = unit(coil[0] * [1, 0, 1])
    hole = tail[-1] * [1, 0, 1] + head_way * 1.0
    hop = bez(tail[-1], tail[-1] + head_way * 0.35 + 0.9 * UP, hole + 1.5 * UP - head_way * 0.05, hole, 50)
    way = Way([(down((0, 0, 0), BODY + 1)[::-1], f0, 0),
               (arc0, np.linspace(0, 1, 60)[:, None] * tan[0] + (1 - np.linspace(0, 1, 60))[:, None] * f0, 0),
               (coil, tan, np.clip(np.linspace(0, 6, 160), 0, 1) * 165),
               (tail, unit(np.gradient(tail, axis=0)), 165),
               (hop, head_way, np.linspace(165, 0, 50)),
               (down(hole, BODY + 3), head_way, 0)])
    s_up = way.where(lambda p: p[1] >= -1e-6)
    len_arc = np.linalg.norm(np.diff(arc0, axis=0), axis=1).sum()
    s_lie = s_up + len_arc + np.linalg.norm(np.diff(coil, axis=0), axis=1).sum() + np.linalg.norm(np.diff(tail, axis=0), axis=1).sum()
    print('body %.2f m, coil to head %.2f m, neck %.2f' % (BODY, s_lie - s_up - len_arc, g.LEN))
    s_in = way.where(lambda p: np.linalg.norm(p - hole) < 0.04)
    HEAD = js / BODY

    def writhe(t, k):
        """Lying there: humps heave along it, it rocks on its back, the head lifts and drops."""
        b = TAU * t / 2.0
        lift = k * (0.20 * np.maximum(np.sin(2 * b - 9.0 * HEAD), 0) ** 2 * np.sin(math.pi * np.clip(HEAD, 0, 1))
                    + 0.22 * np.clip((HEAD - 0.86) / 0.14, 0, 1) * (0.5 + 0.5 * math.sin(b)))
        return {'lift': lift, 'roll': k * 24 * np.sin(b - 5.0 * HEAD), 'side': k * 0.10 * np.sin(b * 2 - 8.0 * HEAD)}

    def blend(a_, b_, k):
        out = {}
        for nm in names:
            q0, q1 = a_[nm]['Q'], b_[nm]['Q']
            q = q0 * (1 - k) + (q1 if np.dot(q0, q1) > 0 else -q1) * k
            out[nm] = {'T': a_[nm]['T'] * (1 - k) + b_[nm]['T'] * k, 'Q': q / np.linalg.norm(q),
                       's': tuple(np.array(a_[nm]['s']) * (1 - k) + np.array(b_[nm]['s']) * k)}
        return out

    BEACH = 1.3

    def beach(t):
        u = min(max((t - 0.1) / 0.85, 0), 1)
        h0 = s_up + g.LEN * 0.92
        k = ramp(t, 0.9, BEACH)
        flop = math.exp(-(t - 0.95) * 6) * abs(math.sin(TAU * 1.6 * (t - 0.95))) if t > 0.95 else 0.0
        w = writhe(t - BEACH, k)
        w['lift'] = w['lift'] + 0.35 * flop * np.sin(math.pi * np.clip(HEAD * 2 % 1, 0, 1))
        body = lay(way, h0 + (s_lie - h0) * (1 - (1 - u) ** 1.35), 0.05 * (1 - k), t, **w)
        if t < 0.22:
            body = blend(g.keys_of(g.mix(g.REST, g.column, ramp(t, 0, 0.14)), 0.12 * ramp(t, 0, 0.1)), body, ramp(t, 0.06, 0.22))
        return g.frame(body, g.jaws(1.0 - 0.4 * ramp(t, 0.8, 1.2), 1.1 - 0.9 * ramp(t, 0.6, 1.1), t, 0.05),
                       {'Hump': {'t': (0, -0.42 * ramp(t, 0.4, 0.9), 0)}},
                       g.dirt('DirtBase', 1.2 * ramp(t, -0.05, 0.15) * (1 + 0.2 * ramp(t, 0.2, 0.9)), 1.5 * (1 - 0.7 * ramp(t, 0.3, 1.0))))

    LYING = [{'Hump': {'t': (0, -0.42, 0)}}, g.dirt('DirtBase', 1.44, 0.45)]

    def beached(t):
        o = 0.6 + 0.3 * math.sin(TAU * t)
        return g.frame(lay(way, s_lie, 0.035, t / 1.8, **writhe(t, 1.0)), g.jaws(o, 0.2 + 0.3 * math.sin(TAU * t + 1), t, 0.06), *LYING)

    DIVE = 1.5

    def dive(t):
        u = min(max((t - 0.18) / 1.25, 0), 1)
        k = 1 - ramp(t, 0.0, 0.3)
        head = s_lie + (s_in + BODY + 0.5 - s_lie) * (0.35 * u + 0.65 * u * u)
        into = ramp(t, 0.42, 0.56)
        return g.frame(lay(way, head, 0.045 * ramp(t, 0.1, 0.3), t, **writhe(t, k)), g.jaws(0.8 * k + 0.1, 0.7 - 1.3 * ramp(t, 0.2, 0.5)),
                       {'Hump': {'t': (0, -0.42 - 0.3 * ramp(t, 0.8, 1.4), 0)}},
                       {**g.dirt('DirtBase', 1.44, 0.45 * (1 - ramp(t, 0.5, 1.3)) + 0.001),
                        'DirtHead': {'s': tuple(1000 * max(0.001, x * into) for x in (1.05, 1.4 * (1 - 0.8 * ramp(t, 0.8, 1.5)), 1.05)), 'T': hole * [1, 0, 1]}})

    def die_beached(t):
        """One great heave, every hump of it off the floor, then it goes slack from the tail up."""
        k = 1 - ramp(t, 0.55, 1.5)
        w = writhe(t * 1.8, 1.0)
        big = bump(t, 0.05, 0.7)
        lift = k * w['lift'] * (1 + 1.6 * big) + 0.9 * big * np.clip((HEAD - 0.7) / 0.3, 0, 1) ** 1.5
        slack = 0.03 * ramp(t, 0.9, 1.6)
        return g.frame(lay(way, s_lie, 0.035 * k, t * 0.9, lift - slack, w['roll'] * k + 10 * (1 - k) * np.sin(4 * HEAD), w['side'] * k),
                       g.jaws(0.5 + 0.5 * big - 0.2 * ramp(t, 1.0, 1.6), 0.9 * big + 0.2 * k), *LYING)

    # More waves from one slam (AbSandWave.waves, WAVE_GAP): it hauls its head out and rears right up again before each, so
    # every wave has a wind-up you can see (Drayton, Dec 22 2026: the second "only had a windup for the first").
    def slams(n):
        A = g.SLAM_AT
        at = [A + i * WAVE_GAP for i in range(n)]
        length = g.SLAM_LEN + (n - 1) * WAVE_GAP
        keys = [(0.0, g.REST, ''), (0.27, g.sunk, 'ease'), (0.78, g.tall, 'ease'), (1.02, g.tall2, 'flow'), (A, g.buried, 'fast')]
        for a, b in zip(at, at[1:]):
            keys += [(a + 0.16, g.buried, 'flow'), (b - 0.52, g.tall, 'ease'), (b - 0.18, g.tall2, 'flow'), (b, g.buried, 'fast')]
        e = at[-1]
        keys += [(e + 0.3, g.buried, 'flow'), (e + 0.58, g.sunk, 'ease'), (length, g.REST, 'ease')]

        def feel(w):
            """What the slam does besides its pose, at w of its own time: shiver, in the sand, stretch, jaws, hooks, crater."""
            shiver = ramp(w, 0.65, 0.9) * (1 - ramp(w, 1.0, 1.06))
            inside = ramp(w, A, A + 0.05) * (1 - ramp(w, 1.45, 1.6))
            long = (-0.15 * bump(w, 0.05, 0.5) + 0.10 * ramp(w, 0.45, 0.9) * (1 - ramp(w, 1.1, 1.2))
                    + 0.17 * inside * np.sin(TAU * (1.2 * U - 2.6 * (w - A))))
            o = 0.12 + 0.88 * ramp(w, 0.35, 0.95) * (1 - ramp(w, 1.08, 1.18)) + 0.4 * bump(w, 1.6, 2.05)
            h = 1.2 * ramp(w, 0.35, 0.95) * (1 - ramp(w, 1.08, 1.18)) - 0.8 * inside
            d = ramp(w, A - 0.02, A + 0.07)
            return (shiver, inside, long, o, h, 1.05 * d * (1 - 0.35 * ramp(w, 1.45, 2.05)),
                    (1.5 - 0.5 * ramp(w, 1.22, 1.45)) * (1 - ramp(w, 1.55, 2.08)))

        def fn(t):
            i = sum(t >= a for a in at) - 1                     # the last wave sent
            f = feel(t if i < 0 else A + t - at[i])
            if 0 <= i < n - 1:
                k = ramp(t, at[i] + 0.4, at[i] + 0.75)
                f = tuple(x * (1 - k) + y * k for x, y in zip(f, feel(A - (at[i + 1] - t))))
            shiver, inside, long, o, h, wide, high = f
            p = g.play(keys, t, 0.09, (*at, length))
            p = g.ripple(p, 0.04 * shiver * np.sin(TAU * 9 * t - 6 * U) + 0.07 * inside * g.ENV * np.sin(TAU * 4.5 * t - 5 * U),
                         0.03 * shiver * np.sin(TAU * 8 * t - 4 * U) + 0.05 * inside * g.ENV * np.sin(TAU * 6 * t))
            return g.frame(g.keys_of(p, long), g.jaws(o, h, t, 0.04), g.dirt('DirtSlam', wide, high + 0.001))
        return length, fn

    # Hauled: a counter's blow wrenches it up out of the sand; it whips over and sinks back, not as far as it was.
    HAULED = 0.8
    wrench = g.curve([(0, 0), (0.18, 1.1), (0.12, 2.2), (-0.35, 3.1), (-1.05, 3.5), (-1.6, 3.3)], g.AIM)
    reel = g.curve([(0, 0), (-0.35, 0.9), (-0.55, 1.8), (-0.25, 2.6), (0.45, 2.75), (0.95, 2.3)], g.AIM)
    haul_keys = [(0.0, g.REST, ''), (0.14, wrench, 'out'), (0.26, wrench, 'flow'), (0.5, reel, 'ease'), (HAULED, g.REST, 'ease')]

    def hauled(t):
        p = g.play(haul_keys, t, 0.06, (HAULED,))
        jolt = math.exp(-t * 6)
        p = g.ripple(p, 0.16 * jolt * np.sin(TAU * 5 * t - 5 * U) * U, 0.08 * jolt * np.sin(TAU * 6 * t - 4 * U))
        p.base = np.array([0.0, 0.55 * ramp(t, 0.0, 0.12) * (1 - ramp(t, 0.28, 0.7)), 0.0])
        return g.frame(g.keys_of(p, 0.12 * bump(t, 0.0, 0.4)), g.jaws(0.15 + 0.85 * bump(t, 0.0, 0.6), 1.2 * bump(t, 0.0, 0.55), t, 0.05),
                       g.dirt('DirtBase', 1.25 * bump(t, -0.1, HAULED), 1.3 * bump(t, -0.05, 0.6) + 0.001))

    return [('scythe_high', *scythe(['high'])), ('scythe_low', *scythe(['low'])), ('scythe_both', *scythe(['high', 'low'])),
            ('scythe_triple', *scythe(['high', 'low', 'high'])), ('hauled', HAULED, hauled),
            ('slam2', *slams(2)), ('slam3', *slams(3)), ('breach', BREACH, breach), ('beach', BEACH, beach), ('beached', 2.0, beached),
            ('dive', DIVE, dive), ('die_beached', 2.0, die_beached)]


if __name__ == '__main__':
    from glb_kit import write_glb
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'models', 'enemies', 'elder_burrower.glb')
    root, anims = dune_burrower(LOOK, boss_clips)
    write_glb(out, root, anims, indexed=True, mip=True)
    print('wrote', out, os.path.getsize(out) // 1024, 'KB')
