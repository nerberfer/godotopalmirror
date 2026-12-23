"""The Unbroken Wisp, a floor 6 boss (Drayton, Dec 23 2026: "break its rings"): the Crystal Wisp's body (`wisp_body.build_body()`), grown
into a boss, wearing three rings, one for each of your moves.

    python3 tools/models/wisp_boss_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes wisp_boss.glb (default: assets/models/enemies/), drawn at model_scale 1.85. What differs from the Crystal Wisp:
    Gyro0 > Spin0 > Ring0, Rider0_k     the LOW ring, flat round its keel (your jump)
    Gyro1 > Spin1 > Ring1, Rider1_k     the HIGH ring, flat round its crown (your slide)
    Gyro2 > Spin2 > Ring2, Rider2_k     the GATE, upright round all of it, facing you (your dash)
    Horn0..5                            a second, longer crown swept back; Blade0..1: long side crystals
The Gyros are posed by the clips. The Spins are turned by the game (WispBoss: a stopped ring stands still), so no clip keys them.
Clips (timings are AbWispRing, AbWispSpent, AbWispCrash and AbBlink's):
    float   4 s loop
    low, high, gate   1.6 s, the ring leaves at RELEASE 1.2 s: it crouches over the low one, tips forward; stretches tall under the high
            one, crown flung open; shrinks back behind the upright one, which swells in front of it
    spent   2 s loop, sagging, heaving for breath
    crash   0.9 s, down at 0.6 s; down 2 s loop, on its side, the rings lying round it; rise 1.5 s
    blink_out 0.35 s, blink_in 0.4 s, die 1.6 s (then the game bursts it apart)
"""
import math
import os
import sys

import numpy as np
from PIL import ImageEnhance

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Mesh, Node, write_glb
from wisp_body import C, TAIL_JOINTS, build_body, quartz
from wisp_concepts import OUTLINE, PINK, _tri_out, az, gem, group, merge, orient, part, qaxis, qmul, shard, uv
from wisp_rig import (bump, darts, ease, eye, find, lay_tails, plates, ramp, ring_out, smoothly, spires, tails)

RELEASE = 1.2
RIDER = ['a2', 'p0', 'p1', 'p2', 'p3']      # deeper than PINK: lit up, the shards on the rings went white
RINGS = [(0.58, -0.34, 0.024), (0.5, 0.48, 0.022), (0.74, 0.0, 0.026)]      # radius, height from the core, half thickness
RIGID = ['Body', 'Core', 'Eye', 'Iris', 'Pupil', 'Glint', 'LidU', 'LidL', 'Crown', 'Spire0', 'Spire1', 'Spire2', 'Spire3', 'Plate0',
         'Plate1', 'Plate2', 'Plate3', 'Keel', 'Gyro0', 'Gyro1', 'Gyro2', 'Horns', 'Blade0', 'Blade1']
UPRIGHT = qaxis((1, 0, 0), 90)
FLAT = np.array([0.0, 0.0, 0.0, 1.0])


def material(root, name):
    """A material the body already uses, by name."""
    stack = [root]
    while stack:
        n = stack.pop()
        stack += n.children
        if n.mesh:
            for m in n.mesh.groups:
                if m.name == name:
                    return m
    raise KeyError(name)


def ring_mesh(m, mat, at, R, w, studs, seed):
    """One smooth unbroken band, as on the Crystal Wisp (Drayton approved it, Dec 20 2026)."""
    prof = [(1.0, -0.45, 's3'), (1.0, 0.45, 's5'), (0.55, 1.0, 's6'), (-0.55, 1.0, 's4'),
            (-1.0, 0.45, 'g1'), (-1.0, -0.45, 'g0'), (-0.55, -1.0, 's1'), (0.55, -1.0, 's2')]
    n, segs = len(prof), 80

    def pt(a, j):
        return np.array([(R + prof[j % n][0] * w) * math.sin(a), prof[j % n][1] * w, (R + prof[j % n][0] * w) * math.cos(a)])
    for k in range(segs):
        a0, a1 = k / segs * math.tau, (k + 1) / segs * math.tau
        mid = np.array([R * math.sin((a0 + a1) / 2), 0, R * math.cos((a0 + a1) / 2)])
        for j in range(n):
            q = pt(a0, j), pt(a1, j), pt(a1, j + 1), pt(a0, j + 1)
            _tri_out(m, mat, q[0], q[1], q[2], uv(prof[j][2]), mid)
            _tri_out(m, mat, q[0], q[2], q[3], uv(prof[j][2]), mid)
    for d in studs:
        out, tng, up = az(d, 1.0, 0.0), az(d + 90, 1.0, 0.0), np.array([0, 1.0, 0])
        c, s = at + out * (R + w * 0.95), w * 1.1
        gem(m, mat, [c + out * s * 0.9, c - out * s * 0.4, c + tng * s * 1.3, c - tng * s * 1.3, c + up * s, c - up * s],
            ramp=PINK, at=at, bevel=0.3, seed=seed + int(d))


def build_boss():
    root = build_body()
    root.name = 'WispBoss'
    body = find(root, 'Body')
    m_gem, m_quartz = material(root, 'wisp_gem'), material(root, 'wisp_quartz')
    for m, k in ((m_gem, 0.72), (m_quartz, 0.62), (material(root, 'wisp_tail'), 0.8)):      # deeper: under the island's light it went white
        m.tex = ImageEnhance.Brightness(m.tex.convert('RGB')).enhance(k).convert('RGBA')
    body.children = [c for c in body.children if c.name not in ('Gyro0', 'Gyro1')]

    # the rings, each with crystals riding it that point the way it threatens: the low one's down and out, the high one's up,
    # the upright one's straight out like a sun's
    riders = [[(a, 0.2, 0.062, (0.9, -0.5)) for a in (0, 90, 180, 270)],
              [(a, 0.17, 0.045, (0.35, 1.0)) for a in (30, 102, 174, 246, 318)],
              [(a, 0.26 if k % 2 else 0.17, 0.066, (1.0, 0.0)) for k, a in enumerate(range(0, 360, 45))]]
    for i, (R, y, w) in enumerate(RINGS):
        at = C + np.array([0, y, 0])
        spin = group(group(body, 'Gyro%d' % i, at), 'Spin%d' % i, at)
        mm = Mesh('Ring%dMesh' % i, outline=OUTLINE)
        ring_mesh(mm, m_gem, at, R, w, [a + 22 for a, *_ in riders[i]], 50 + 20 * i)
        nd = Node('Ring%d' % i, mm)
        nd.world = at
        spin.add(nd)
        for k, (a, L, r, (o, u)) in enumerate(riders[i]):
            axis = az(a, o, u)
            foot = at + az(a, R, 0.0)

            def rider(m, p, L=L, r=r, axis=axis, foot=foot, k=k):
                gem(m, m_gem, orient(shard(L, r, rr=k), axis, foot + axis / np.linalg.norm(axis) * L * 0.32), ramp=RIDER, at=p, seed=60 + k)
            part(spin, 'Rider%d_%d' % (i, k), foot, rider)

    # a second crown behind the first, longer and swept back, and a long blade at each side
    horns = group(body, 'Horns', C + np.array([0, 0.12, -0.06]))
    for i, (a, lean, L, r) in enumerate([(-128, 40, 0.62, 0.06), (128, 44, 0.56, 0.06), (-158, 30, 0.72, 0.064), (160, 27, 0.68, 0.064),
                                         (-100, 58, 0.42, 0.05), (99, 55, 0.46, 0.05)]):
        axis = az(a, math.sin(math.radians(lean)), math.cos(math.radians(lean)))
        base = C + np.array([0, 0.11, -0.05]) + az(a, 0.1, 0)
        part(horns, 'Horn%d' % i, base,
             lambda m, at, i=i, axis=axis, base=base, L=L, r=r: quartz(m, m_quartz, L, r, axis, base, at, n=5 + i % 2, tip=0.5, rr=0.5 * i, seed=70 + i))
    for i, s in enumerate((-1, 1)):
        base = C + np.array([0.17 * s, -0.02, -0.02])

        def blade(m, at, s=s, base=base, i=i):
            quartz(m, m_quartz, 0.5 - 0.04 * i, 0.07, (s, 0.28, -0.12), base, at, n=6, tip=0.5, rr=0.3 + i, seed=80 + i)
            quartz(m, m_quartz, 0.3 + 0.03 * i, 0.05, (s, -0.42, 0.05), base - np.array([0, 0.05, 0]), at, n=5, tip=0.5, rr=0.9, seed=84 + i, lift=-1)
            quartz(m, m_quartz, 0.24, 0.042, (s * 0.8, 0.95, -0.1), base + np.array([0, 0.05, 0]), at, n=5, tip=0.5, rr=0.2, seed=88 + i, lift=1)
        part(body, 'Blade%d' % i, base, blade)
    return root


def gyro(i, move=(0, 0, 0), scale=1.0, tilt=(0.0, 0.0), q=None):
    """Ring i, moved from its place, `scale` as big, rocked `tilt` degrees about x and z (or lying as q)."""
    rest = UPRIGHT if i == 2 else FLAT
    b = rest if q is None else q
    return {'Gyro%d' % i: {'t': tuple(move), 's': (scale,) * 3, 'Q': qmul(qmul(qaxis((1, 0, 0), tilt[0]), qaxis((0, 0, 1), tilt[1])), b)}}


def side(open_, sweep=0.0):
    """The long side crystals and the back crown: open_ lifts and spreads them, sweep folds them back."""
    return {'Blade0': {'Q': qmul(qaxis((0, 0, 1), -22 * open_), qaxis((0, 1, 0), 40 * sweep))},
            'Blade1': {'Q': qmul(qaxis((0, 0, 1), 22 * open_), qaxis((0, 1, 0), -40 * sweep))},
            'Horns': {'Q': qaxis((1, 0, 0), -16 * open_ + 14 * sweep), 't': (0, 0.04 * open_, 0)}}


def mix(a, b, k):
    """Between two whole poses (a at k 0, b at k 1): moves and sizes straight, turns the short way."""
    from wisp_rig import slerp
    from glb_kit import quat

    def turn(d):
        return np.asarray(d['Q'], float) if 'Q' in d else np.asarray(quat(*d.get('r', (0, 0, 0))), float)
    out = {}
    for n in set(a) | set(b):
        x, y = a.get(n, {}), b.get(n, {})
        rest = UPRIGHT if n == 'Gyro2' else FLAT
        qa = turn(x) if ('Q' in x or 'r' in x) else rest
        qb = turn(y) if ('Q' in y or 'r' in y) else rest
        out[n] = {'Q': slerp(qa, qb, k)}
        if not n.startswith('T'):
            out[n]['t'] = tuple(np.asarray(x.get('t', (0, 0, 0)), float) * (1 - k) + np.asarray(y.get('t', (0, 0, 0)), float) * k)
            out[n]['s'] = tuple(np.asarray(x.get('s', (1, 1, 1)), float) * (1 - k) + np.asarray(y.get('s', (1, 1, 1)), float) * k)
    return out


def full(o):
    for n in RIGID:
        d = o.setdefault(n, {})
        d.setdefault('t', (0, 0, 0))
        if 'Q' not in d:
            d.setdefault('r', (0, 0, 0)) if n != 'Gyro2' else d.setdefault('Q', UPRIGHT)
        d.setdefault('s', (1, 1, 1))
    return o


def build():
    root = build_boss()
    chains = []
    for i in range(3):
        bones = [np.array(find(root, 'T%d_%d' % (i, k)).t, float) for k in range(TAIL_JOINTS)]
        chains.append(bones + [bones[-1]])
    body_at = np.array(find(root, 'Body').t, float)
    LOOKS = [(0.6, 9, 2), (1.5, -8, -4), (2.4, 0, 3), (3.4, 0, 0)]

    def float_(t):                  # heavy and slow: it sways, its rings rock against the sway, the eye hardly leaves you
        L = 4.0
        w = math.tau * t / L
        x, y = darts(t, LOOKS, L)
        bx, by = smoothly(t, LOOKS, L)
        blink = bump(t, 0.5, 0.7) + bump(t, 2.9, 3.1)
        o = {'Body': {'t': (0.05 * math.sin(w), 0.045 * math.sin(2 * w), 0.02 * math.cos(w)),
                      'r': (3 + 2.5 * math.sin(2 * w - 0.9) + 0.3 * by, 0.4 * bx, -4 * math.cos(w - 0.5))},
             'Core': {'s': (1 + 0.035 * math.sin(4 * w),) * 3}}
        return merge(o, gyro(0, (0, 0.03 * math.sin(2 * w - 0.8), 0), 1, (5 * math.sin(w + 0.6), 7 * math.cos(w - 0.9))),
                     gyro(1, (0, 0.03 * math.sin(2 * w + 0.7), 0), 1, (6 * math.sin(w + 2.2), 5 * math.cos(w + 0.8))),
                     gyro(2, tilt=(4 * math.sin(2 * w - 1.2), 3 * math.sin(w))),
                     eye(x - 0.3 * bx, y - 0.3 * by, pupil=0.85 + 0.12 * math.sin(2 * w + 1), shut=0.2 + 0.05 * math.sin(2 * w) + 0.8 * blink),
                     plates(0.15, breath=2 * w), spires(0.1 * math.sin(2 * w - 1.0), splay=0.16 + 0.16 * math.sin(2 * w - 1.5)),
                     side(0.12 * math.sin(2 * w - 0.6), 0.08 * math.sin(2 * w - 1.6)),
                     tails(t, L / 2, 0.9, lean=lambda u: 3 * math.sin(math.tau * u / L * 2), swing=lambda u: 5 * math.cos(math.tau * u / L - 0.5)))

    def throw(which):
        def pose(t):
            gather = bump(t, 0.0, 0.42)                              # the opposite way first
            up = ease(ramp(t, 0.16, 0.8)) + 0.14 * ramp(t, 0.8, RELEASE)      # still stretching at the top
            go = ramp(t, RELEASE - 0.12, RELEASE) ** 2               # speeding up into the release
            hold = up * (1 - go)
            fol = ring_out(t, RELEASE, 0.17, 1.15)
            late = ease(ramp(t, 0.24, 0.9)) * (1 - ramp(t, RELEASE - 0.06, RELEASE + 0.04))
            sh = 0.005 * math.sin(t * 80) * hold
            ring = up * (1 - ramp(t, RELEASE + 0.05, 1.5))
            idle = [gyro(i, tilt=(9 * fol, 6 * hold * (1 if i else -1))) for i in range(3)]
            if which == 0:                  # down over the low one: it crouches, tips its brow at you, sides spread like wings
                o = {'Body': {'t': (sh, 0.1 * gather - 0.3 * hold + 0.1 * fol, -0.08 * hold + 0.1 * fol), 'r': (-8 * gather + 24 * hold - 14 * fol, 0, 0)}}
                idle[0] = gyro(0, (0, -0.1 * ring, 0.16 * ring + 0.3 * go * ring), 1 + 0.55 * ring, (-20 * hold, 0))
                idle[1] = gyro(1, (0, -0.06 * hold, 0), 1 - 0.12 * hold, (-9 * fol, 0))
                rest = [plates(0.9 * late, drop=0.03 * late), spires(-0.25 * late, splay=0.1), side(1.5 * late - 0.6 * gather, 0.3 * late),
                        eye(0, 14 * hold, pupil=1 - 0.6 * hold, shut=0.25 + 0.35 * hold - 0.5 * max(0.0, fol)),
                        tails(t, 0.8, 0.6, lean=lambda u: 17 * ease(ramp(u, 0.2, 0.9)) * (1 - ramp(u, 1.08, RELEASE)) - 14 * ring_out(u, RELEASE, 0.16, 1.2))]
            elif which == 1:                # tall under the high one: it sinks, then stretches right up, crown flung open, the ring over it
                o = {'Body': {'t': (sh, -0.16 * gather + 0.3 * hold - 0.08 * fol, -0.04 * hold + 0.12 * fol), 'r': (9 * gather - 19 * hold + 17 * fol, 0, 0),
                              's': (1 - 0.07 * hold, 1 + 0.12 * hold, 1 - 0.07 * hold)}}
                idle[1] = gyro(1, (0, 0.3 * ring, 0.05 * ring + 0.35 * go * ring), 1 + 0.75 * ring, (15 * hold, 0))
                idle[0] = gyro(0, (0, 0.05 * hold, 0), 1 - 0.2 * hold, (9 * fol, 0))
                rest = [plates(-0.35 * late, tilt=-18 * late), spires(0.7 * late, splay=1.5 * late), side(-1.0 * late + 0.5 * gather, 0.5 * late),
                        eye(0, -17 * hold, pupil=1 - 0.5 * hold, shut=0.1 - 0.35 * hold),
                        tails(t, 0.8, 0.4, lean=lambda u: -3 * ease(ramp(u, 0.2, 0.9)) + 13 * ring_out(u, RELEASE, 0.16, 1.2))]
            else:                           # back behind the upright one: it shrinks away while the ring swells in front, then shoves it at you
                o = {'Body': {'t': (sh, 0.05 * gather, 0.1 * gather - 0.42 * hold + 0.24 * fol), 'r': (6 * gather - 9 * hold + 15 * fol, 0, 0),
                              's': (1 - 0.13 * hold,) * 3}}
                idle[2] = gyro(2, (0, 0, 0.55 * ring + 0.5 * go * ring), 1 + 0.4 * ring, (0, 0))
                idle[0] = gyro(0, (0, 0.12 * hold, -0.06 * hold), 1 - 0.32 * hold, (16 * hold, 0))
                idle[1] = gyro(1, (0, -0.12 * hold, -0.06 * hold), 1 - 0.3 * hold, (-16 * hold, 0))
                rest = [plates(-0.6 * late), spires(-0.5 * late, splay=-0.3 * late), side(-0.5 * late, 1.7 * late - 0.6 * max(0.0, fol)),
                        eye(0, 0, pupil=1 - 0.8 * hold + 0.6 * max(0.0, fol), iris=1 + 0.18 * hold, shut=0.12 - 0.2 * hold),
                        tails(t, 0.8, 0.5, lean=lambda u: -13 * ease(ramp(u, 0.2, 0.9)) * (1 - ramp(u, 1.08, RELEASE)) + 17 * ring_out(u, RELEASE, 0.17, 1.2))]
            o['Core'] = {'s': (1 + 0.22 * hold - 0.1 * max(0.0, fol),) * 3}
            return merge(o, *idle, *rest)
        return pose

    def spent(t):                   # 2 s loop: it hangs low with its brow down, heaving
        w = math.tau * t / 2.0
        h = math.sin(w)
        o = {'Body': {'t': (0.02 * math.sin(w + 1), -0.06 + 0.045 * h, 0.04), 'r': (15 + 5 * math.sin(w - 0.7), 0, 5 + 3 * math.sin(w + 1.2))},
             'Core': {'s': (0.92 + 0.07 * math.sin(2 * w),) * 3}}
        return merge(o, gyro(0, (0, -0.09 + 0.02 * math.sin(w - 1.2), 0), 1, (11 * math.sin(w - 0.6), 9 * math.cos(w - 0.6))),
                     gyro(1, (0, -0.12 + 0.02 * math.sin(w - 1.6), 0.03), 1, (13 + 8 * math.sin(w - 1.0), 8 * math.cos(w - 1.0))),
                     gyro(2, (0, -0.05, 0), 1, (-9 + 5 * math.sin(w - 0.9), 5 * math.cos(w))),
                     eye(6 * math.sin(w + 0.5), 10 + 4 * math.cos(w + 0.5), pupil=1.4 + 0.15 * h, shut=0.42 + 0.12 * h + 0.5 * bump(t, 1.2, 1.5)),
                     plates(0.6, drop=0.05, breath=w), spires(-0.2 + 0.1 * math.sin(w - 0.8), splay=0.7), side(-0.9 + 0.2 * math.sin(w - 0.9), 0.2),
                     tails(t, 2.0, 0.7, lean=lambda u: 4 * math.sin(math.tau * u / 2)))

    def lying(t):                   # 2 s loop: on its side, the rings slack on the floor round it; the eye rolls, one tail twitches
        w = math.tau * t / 2.0
        h = math.sin(w)
        o = {'Body': {'t': (0.1, -0.5 + 0.014 * h, 0.06), 'r': (16 + 2 * h, 6 * math.sin(w - 0.5), 58 + 2.5 * math.sin(w - 0.8))},
             'Core': {'s': (0.86 + 0.06 * h,) * 3}}
        # (they lie in the world, so each undoes the body's own turn: see _flat)
        limp = {'T%d_%d' % (i, k): {'Q': qmul(qaxis((0, 0, 1), -14 + 7 * i), qaxis((1, 0, 0), -5.5))} for i in range(3) for k in range(TAIL_JOINTS)}
        lay_tails({'Body': {'t': (0.1, -0.5, 0.06), 'r': (16, 0, 58)}, **limp}, chains, body_at, 1.0)      # laid once, then stirred
        for i in range(3):
            for k in range(TAIL_JOINTS):
                q = limp['T%d_%d' % (i, k)]
                q['Q'] = qmul(q['Q'], qaxis((0.3, 0, 1), (3.0 if i == 1 else 1.0) * math.sin(w * (2 if i == 1 else 1) - 0.6 * k + i)))
        return merge(o, _flat(o['Body'], 0, (0.05, 0.05, 0.16), (2.0, 5.0)), _flat(o['Body'], 1, (-0.62, 0.13, 0.3), (-9.0, 13.0)),
                     _flat(o['Body'], 2, (0.12, 0.08, -0.12), (5.0, -3.0)),
                     eye(20 * math.sin(w), 11 * math.cos(w), pupil=1.8, iris=0.95, shut=0.36 + 0.1 * h),
                     plates(0.45, drop=0.05, tilt=20, breath=w), spires(-0.05, splay=0.8 + 0.1 * h), side(-0.7 + 0.1 * h, 0.4), limp)

    def _flat(body, i, at, tilt):
        """Ring i lying in the world at `at` (x, height, z from under the wisp), rocked by tilt, whatever the body is doing."""
        from glb_kit import quat
        from wisp_rig import turn_by
        qb = np.asarray(quat(*body['r']), float)
        inv = qb * np.array([-1, -1, -1, 1])
        rest = np.array([0, RINGS[i][1], 0])
        want = np.asarray(at, float) - (body_at + np.asarray(body['t'], float))
        world = qmul(qaxis((1, 0, 0), tilt[0]), qaxis((0, 0, 1), tilt[1]))
        return {'Gyro%d' % i: {'t': tuple(turn_by(inv, want) - rest), 'Q': qmul(inv, world), 's': (1, 1, 1)}}

    def crash(t):                   # the rings lock; it jerks up as if caught by them, hangs a moment, and drops; they come down after it
        seize = ramp(t, 0.0, 0.1) * (1 - ease(ramp(t, 0.2, 0.5)))
        fall = ramp(t, 0.2, 0.6) ** 1.9
        sh = 0.018 * math.sin(t * 90) * seize
        air = merge({'Body': {'t': (sh, 0.12 * seize, -0.05 * seize), 'r': (-16 * seize, 0, 9 * seize)}, 'Core': {'s': (1 + 0.3 * seize,) * 3}},
                    gyro(0, tilt=(0, 14 * seize)), gyro(1, tilt=(-12 * seize, 0)), gyro(2, tilt=(10 * seize, 0)),
                    eye(0, -10 * seize, pupil=1 + 1.2 * seize, shut=0.1 - 0.5 * seize), plates(0.8 * seize), spires(0.5 * seize, splay=1.2 * seize),
                    side(1.2 * seize), tails(t, 0.8, 0.8, lean=-12 * seize))
        o = mix(air, lying(0.0), fall)
        jolt = ring_out(t, 0.6, 0.09, 4.5)
        b = o['Body']
        b['t'] = tuple(np.asarray(b['t']) + np.array([0, 0.07 * bump(t, 0.6, 0.76), 0]))
        b['Q'] = qmul(qaxis((0, 0, 1), -6 * jolt), b['Q'])
        for i in range(3):                                         # dropped like coins, one after another
            late = ramp(t, 0.24 + 0.05 * i, 0.66 + 0.07 * i) ** 1.8
            g = mix({'Gyro%d' % i: air['Gyro%d' % i]}, {'Gyro%d' % i: lying(0.0)['Gyro%d' % i]}, late)['Gyro%d' % i]
            rock = ring_out(t, 0.66 + 0.07 * i, 0.12, 5.0)
            g['Q'] = qmul(qaxis((1, 0, 0.4), 9 * rock), g['Q'])
            o['Gyro%d' % i] = g
        return o

    def rise(t):                    # it drags itself up, sags once, then swings upright and throws its rings open
        up = ease(ramp(t, 0.35, 1.3))
        heave = 0.25 * bump(t, 0.0, 0.45)
        o = mix(lying(0.0), float_((t - 1.5) % 4.0), min(1.0, up + heave * (1 - up)))
        flare = bump(t, 0.85, 1.5)
        for i in range(3):
            o['Gyro%d' % i]['s'] = tuple(np.asarray(o['Gyro%d' % i]['s']) * (1 + 0.18 * bump(t, 0.8 + 0.08 * i, 1.4 + 0.05 * i)))
        o['Crown']['t'] = tuple(np.asarray(o['Crown']['t']) + np.array([0, 0.06 * flare, 0]))
        return o

    def die(t):                     # the rings break loose and fall, the eye gutters, and it sinks in on itself, trembling; then it bursts
        k = ramp(t, 0.1, 0.9) ** 1.6
        sh = 0.02 * math.sin(t * 75) * (0.4 + 0.6 * ramp(t, 0.8, 1.6))
        flick = 1.0 if math.sin(t * 45) > -0.2 or t < 0.2 else 0.45
        o = mix(spent(0.0), lying(0.0), k)
        o['Body']['t'] = tuple(np.asarray(o['Body']['t']) + np.array([sh, 0.05 * bump(t, 0.9, 1.1), 0]))
        arch = ease(ramp(t, 0.8, 1.6))                               # it strains up off the floor to the last
        o['Body']['Q'] = qmul(qaxis((0, 0, 1), -20 * arch), o['Body']['Q'])
        o['Body']['t'] = tuple(np.asarray(o['Body']['t']) + np.array([0, 0.12 * arch, 0]))
        o['Core']['s'] = (0.9 * flick + 0.25 * ease(ramp(t, 1.1, 1.6)),) * 3
        o['Pupil'] = {'s': (1 + 2.2 * ease(ramp(t, 0.2, 1.0)), 1, 1)}
        return o

    def fold(k, t, d=1.0):          # as the Crystal Wisp's blink: lids shut, rings drawn in tight, everything pulled in after them
        late = ease(ramp(k, 0.25, 1.0))
        o = {'Body': {'s': (1 - 0.2 * late, 1 + 0.15 * late, 1 - 0.2 * late), 't': (0, 0.05 * late, 0), 'r': (0, 80 * late * d, 0)},
             'Core': {'s': (1 + 0.15 * k,) * 3}}
        return merge(o, gyro(0, (0, 0.3 * k, 0), 1 - 0.7 * k), gyro(1, (0, -0.4 * k, 0), 1 - 0.65 * k), gyro(2, scale=1 - 0.7 * k),
                     eye(pupil=1 - 0.5 * k, shut=0.1 + 0.9 * min(1.0, 2 * k)), plates(-0.5 * late), spires(-0.5 * late), side(-1.4 * late, 1.2 * late),
                     tails(t, 0.8, 0.5, lean=lambda u: -22 * late, swing=lambda u: 6 * late * d))

    def blink_in(t):
        k = 1 - ease(ramp(t, 0.0, 0.3))
        o = fold(k, t, -1.0)
        o['Body']['s'] = tuple(np.array(o['Body']['s']) * (1 + 0.1 * bump(t, 0.2, 0.4)))
        return o

    clips = [('float', 4.0, float_), ('low', 1.6, throw(0)), ('high', 1.6, throw(1)), ('gate', 1.6, throw(2)), ('spent', 2.0, spent),
             ('crash', 0.9, crash), ('down', 2.0, lying), ('rise', 1.5, rise), ('blink_out', 0.35, lambda t: fold(ease(ramp(t, 0.0, 0.3)), t)),
             ('blink_in', 0.4, blink_in), ('die', 1.6, die)]
    return root, [Anim(n, L, (lambda f: lambda t: full(f(t)))(f), fps=30) for n, L, f in clips]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = build()
    path = os.path.join(out, 'wisp_boss.glb')
    write_glb(path, root, anims)
    print('wrote', path)


if __name__ == '__main__':
    main()
