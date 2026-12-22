"""The Scarab Sunroller, the Scarab floor boss: the Swarmer's own body (`scarab_body.py`, `scarab_rig.py`) in lapis and gold, with a
rayed shovel for a crown, heavier horns, a disc of sunstone in its shell and another in its chest, and clips for its own fight.

    python3 tools/models/scarab_boss_rig.py [out_dir]        (needs what scarab_rig.py needs)

Writes scarab_boss.glb. Same skeleton and joint names as the Swarmer; what is added:
  Head > Shovel    the fan of flat rays over its brow: it rolls and bats the sun ball with it (AbSunBall)
  SunShell, SunChest   the sunstones; the chest one shows only when it lies on its back

Clips. In the air: fly; ram_windup (leaves at 1.2 s) and dive; shear_windup (1.2) and shear, the high pass; slam_windup (1.2), slam (falling)
and land (0.6); crash (0.6), stunned, rise. On the floor: stand, roll (2.0 s, packing the ball), serve (shoves at 0.45), bat (hits at 0.25),
flip (lands on its back at 0.6), flipped, right (on its feet at 0.6), die, die_flipped. The timings are AbSunPass's and AbSunBall's.
Feet on the floor are solved to where they stand (`plant`).
"""
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import scarab_body as sb
import scarab_rig as sr
from clip_kit import TAU, Curves, ease, jolt
from glb_kit import Anim, Material, Node, write_glb
from scarab_rig import LEG_NAMES, OUT, SIDES, X, Y, Z, flat, other, pose, qa, qm

HERE = os.path.dirname(os.path.abspath(__file__))
hx = sb.hx

# ===================================================================== its colours: lapis plate, gold where the Swarmer burns orange
LAPIS = hx('03050f 070c22 0b1540 10225c 173483 2349a6 3a68c4 6691d6 a4bfe8')
GOLD = hx('1a0a04 3a1a08 63300c 8e4d10 b87018 dc9626 f4ba3c ffd968 fff0a8')
BRONZE = hx('0e0a0c 1c1416 30211c 493222 65472a 856034 a57d44 c49f62 e0c690')
UNDER = hx('0c0610 1c0c20 311530 4b2140 6a304c 8b4456 ab6060 c88470 e4b490')
PITS_ = hx('05060f 0a0e20 101a36 182850 223a6a 345288 5070a6 7a96c2 a8bedc')
sb.TEAL, sb.EMBER, sb.PLATE, sb.BELLY, sb.PIT = LAPIS, GOLD, BRONZE, UNDER, PITS_
sb.RAMPS = dict(skin=LAPIS, plate=BRONZE, ember=GOLD, belly=UNDER, pit=PITS_, gum=sb.MAW, horn=LAPIS, rock=LAPIS)
sb.HORN_PATH = [(0.0, 0.0, 0.0), (0.062, 0.024, 0.05), (0.138, 0.030, 0.13), (0.188, -0.006, 0.228), (0.186, -0.085, 0.31), (0.142, -0.176, 0.352),
                (0.085, -0.246, 0.345)]
sr.BEAT = 6.0                 # a bigger beetle beats its wings slower
BEAT = sr.BEAT


_wing_skin = sb.wing_skin


def wing_skin():
    """The Swarmer's wings, their colours turned to its own: every texel keeps how light it is."""
    a = np.asarray(_wing_skin()).astype(float)
    lum = a @ (0.3, 0.55, 0.15)
    green = (a[..., 1] > a[..., 0] * 1.02) & (a[..., 1] > a[..., 2])
    red = a[..., 0] > a[..., 1] * 1.25
    k = np.clip(lum / 215.0 * 8.0 + 0.4, 0, 8).round().astype(int)
    out = np.where(red[..., None], np.array(GOLD)[k], np.where(green[..., None], np.array(BRONZE)[np.clip(k + 1, 0, 8)], np.array(LAPIS)[k]))
    return Image.fromarray(out.astype(np.uint8))


sb.wing_skin = wing_skin


# ===================================================================== its own parts
CROWN = sb.H(0, 0.398, 0.262)                          # where the shovel's rays meet, over the brow
RAYS = ((0, 0.285, 0.036), (20, 0.225, 0.029), (40, 0.245, 0.031), (61, 0.165, 0.024), (83, 0.150, 0.022))      # turn from the middle, length, half-width


def shovel(outline, mats):
    """A fan of flat, pointed rays, long and short by turns, on a thick dished plate, leaning up and forward: a dung beetle's shovel, worn like a sun."""
    B = sb.Rigid('m', sb.NECK, outline)
    fw = np.array((0, 0.60, 0.80)); fw /= np.linalg.norm(fw)
    up = np.cross(fw, X); up /= np.linalg.norm(up)
    if up[1] < 0:
        up = -up

    def slab(rows, mat):
        """Cross-sections (centre, side vector, half-width, half-thickness) joined into a closed, faceted bar."""
        rings = []
        for c, s, w, h in rows:
            n = up
            rings.append([c + s * w, c + s * w * 0.55 + n * h, c - s * w * 0.55 + n * h, c - s * w, c - s * w * 0.55 - n * h, c + s * w * 0.55 - n * h])
        m = len(rows)
        for i in range(m - 1):
            mid = (rows[i][0] + rows[i + 1][0]) / 2
            for k in range(6):
                j = (k + 1) % 6
                v0, v1 = i / (m - 1), (i + 1) / (m - 1)
                B.tri(mat, rings[i][k], rings[i][j], rings[i + 1][j], (k / 6, v0), ((k + 1) / 6, v0), ((k + 1) / 6, v1), outward_from=mid)
                B.tri(mat, rings[i][k], rings[i + 1][j], rings[i + 1][k], (k / 6, v0), ((k + 1) / 6, v1), (k / 6, v1), outward_from=mid)
        for i, o in ((0, 1), (m - 1, m - 2)):
            for k in range(1, 5):
                B.tri(mat, rings[i][0], rings[i][k], rings[i][k + 1], (0.1, i / m), (0.5, i / m), (0.9, i / m), outward_from=rows[o][0])
    for a, ln, w in RAYS:
        for sg in ((1,) if a == 0 else (1, -1)):
            t = math.radians(a * sg)
            d = fw * math.cos(t) + X * math.sin(t)
            s = np.cross(up, d)
            ln_ = ln * (0.93 if (a, sg) == (39, -1) else 1.0)            # one worn short
            dish = lambda u: up * 0.035 * u * u                            # the rays curl up a little at the end
            slab([(CROWN + d * ln_ * u + dish(u), s, w * k, 0.013 * q) for u, k, q in
                  ((0.0, 0.85, 1.25), (0.35, 1.0, 1.1), (0.62, 0.84, 0.9), (0.86, 0.48, 0.65), (1.0, 0.10, 0.25))], mats['ray'])
    slab([(CROWN + fw * u, X, w, h) for u, w, h in ((-0.045, 0.050, 0.020), (0.0, 0.086, 0.026), (0.05, 0.088, 0.022), (0.075, 0.05, 0.012))], mats['ray'])
    sb.bead(B, mats['sun'], CROWN + fw * 0.022 + up * 0.022, 0.026, (0.5, 0.5), 10, 7, (1.0, 0.55, 1.0))
    return B.mesh


def sunstone(origin, c, n, r, outline, mats, bezel=True):
    """A cut disc of glowing stone set in a ring of gold lumps."""
    B = sb.Rigid('m', origin, outline)
    c, n = np.asarray(c, float), np.asarray(n, float) / np.linalg.norm(n)
    a = np.cross(n, X if abs(n[0]) < 0.8 else Z); a /= np.linalg.norm(a)
    b = np.cross(n, a)
    p = lambda k, q, h: c + (a * math.cos(TAU * k / 8) + b * math.sin(TAU * k / 8)) * r * q + n * h
    for k in range(8):
        for lo, hi in (((1.0, -0.4 * r), (0.92, 0.16 * r)), ((0.92, 0.16 * r), (0.5, 0.42 * r))):
            q = [p(k, *lo), p(k + 1, *lo), p(k + 1, *hi), p(k, *hi)]
            B.tri(mats['sun'], q[0], q[1], q[2], (0, 0), (1, 0), (1, 1), outward_from=c)
            B.tri(mats['sun'], q[0], q[2], q[3], (0, 0), (1, 1), (0, 1), outward_from=c)
        B.tri(mats['sun_hot'], c + n * 0.42 * r, p(k, 0.5, 0.42 * r), p(k + 1, 0.5, 0.42 * r), (0.5, 0.5), (0, 0), (1, 0), outward_from=c - n)
        if bezel:
            sb.thorn(B, mats['ray'], p(k + 0.5, 1.12, -0.12 * r), n * 0.7 + (p(k + 0.5, 1, 0) - c) / r, r * 0.24, r * (0.62 if k % 2 else 0.42), n=3, sides=5)
    return B.mesh


def materials():
    m = sb.materials()
    m['ray'] = Material('scarab_ray', sb.spine_skin(GOLD[1:8]), rough=0.45)
    m['spine'] = Material('scarab_spine', sb.spine_skin(BRONZE[1:8]), rough=0.6)
    m['claw'] = Material('scarab_claw', sb.spine_skin(GOLD[0:7]), rough=0.5)
    glow = lambda n, c, e: Material(n, color=(*c, 1.0), emissive=e, rough=0.4)
    m['sun'] = glow('scarab_sun', (1.0, 0.62, 0.14), (0.95, 0.46, 0.06))
    m['sun_hot'] = glow('scarab_sun_hot', (1.0, 0.86, 0.46), (1.0, 0.74, 0.26))
    m['stud'] = glow('scarab_stud', (1.0, 0.72, 0.22), (0.95, 0.52, 0.10))
    m['eye'] = glow('scarab_eye', (0.9, 0.34, 0.05), (0.85, 0.25, 0.02))
    m['eye_hot'] = glow('scarab_eye_hot', (1.0, 0.85, 0.4), (1.0, 0.72, 0.2))
    return m


# ===================================================================== feet that stay where they stand
def rot(q):
    x, y, z, w = q
    return np.array(((1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)), (2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)),
                     (2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y))))


def leg_turns(nm, sd, q):
    a = OUT[nm]
    return [other(qm(qa(Y, -q[0]), qa(a, q[1])), sd), other(qa(a, -q[2]), sd), other(qa(a, -q[3]), sd)]


def toe(nm, sd, Rb, at, q):
    P = [np.array(p) * (sd, 1, 1) for p in sb.LEGS[nm]]
    p, R = at + Rb @ (P[0] - sb.BODY), Rb
    for i, t in enumerate(leg_turns(nm, sd, q)):
        R = R @ rot(t)
        p = p + R @ (P[i + 1] - P[i])
    return p


def plant(o, legs, stand=None):
    """Turns the hip and knee of these legs ((name, side), ...) so that each foot stands on its own spot whatever the body does."""
    Rb, at = rot(o['Body']['Q']), sb.BODY + np.array(o['Body']['t'], float)
    for (nm, n), how in legs.items():
        sd = 1.0 if n == 'R' else -1.0
        k, start = how if isinstance(how, tuple) else (how, (0, 0, 0, 0))
        if k <= 0:
            continue
        goal = np.array(sb.LEGS[nm][3]) * (sd, 1, 1)
        q = np.zeros(4)
        for _ in range(7):
            e = goal - toe(nm, sd, Rb, at, q)
            J = np.stack([(toe(nm, sd, Rb, at, q + np.eye(4)[i] * 0.5) - toe(nm, sd, Rb, at, q)) / 0.5 for i in range(3)], 1)
            q[:3] += np.clip(J.T @ np.linalg.solve(J @ J.T + 1e-6 * np.eye(3), e), -25, 25)
        q[3] = np.clip(-(q[1] - q[2]) * 0.5, -40, 40)            # the foot stays about level
        q[:3] = np.clip(q[:3], -75, 75)
        q = q * k + np.asarray(start, float) * (1 - k)
        for part, t in zip(('', 'Knee', 'Foot'), leg_turns(nm, sd, q)):
            o[nm + n + part] = {'Q': t}
    return o


ALL = {(nm, n): 1.0 for nm in LEG_NAMES for n, _ in SIDES}
HIND = {(nm, n): 1.0 for nm in LEG_NAMES[1:] for n, _ in SIDES}
sr.LEGS['stand'] = ((0, 0, 0, 0),) * 3
sr.LEGS['rake'] = ((30, 12, -10, -46), (10, 8, 4, -30), (-34, -6, -16, -30))        # hanging forward like the tines of a rake
sr.LEGS['splay'] = ((10, 30, -4, 6), (4, 32, 0, 8), (-10, 30, -4, 6))
sr.LEGS['scrub'] = ((20, 34, 26, 20), (0, 0, 0, 0), (0, 0, 0, 0))
FOLD = dict(amp=0.0, up=-12.0, sweep=70.0, twist=-4.0, case=-2.0, csweep=62.0)      # wings shut
GUARD = dict(pos=(0, 0.02, 0), rot=(4, 0, 0), abd=(8, 0), head=(6, 0, 0), horns=0.0, jaw=6.0, feel=0.0, legs='stand', **FOLD)
curves = sr.curves
AIR = dict(rot=(-9, 0, 0), abd=(12, 0), head=(9, 0, 0))
WIND = 1.2                    # EnemyAbility.WIND_STD


# ===================================================================== in the air
def ram_windup():
    """1.2 s: it sinks and curls tight, rears high with its horns flung wide, strains there, and tips over into the ram."""
    q = curves([(0.0, AIR, 'ease'),
                (0.28, dict(pos=(0, -0.09, 0.02), rot=(14, 0, 4), abd=(54, 0), head=(20, 0, -4), horns=-9.0, jaw=0.0, feel=-15.0, legs='gather', amp=34.0, up=-8.0,
                            sweep=8.0), 'ease'),
                (0.58, dict(pos=(0, 0.08, -0.12), rot=(-32, 0, -3), abd=(62, 0), head=(14, 0, 3), horns=15.0, jaw=22.0, feel=25.0, legs='reach', amp=48.0, up=14.0,
                            sweep=6.0, twist=-52.0, case=58.0, csweep=12.0), 'flow'),
                (0.96, dict(pos=(0, 0.13, -0.24), rot=(-46, 0, 0), abd=(80, 0), head=(30, 0, 0), horns=24.0, jaw=32.0, feel=38.0, amp=54.0, up=18.0, case=68.0), 'ease'),
                (WIND, sr.DIVE_POSE, 'snap')], (WIND,))

    def fn(t):
        c = q(t)
        s = ease((t - 0.55) / 0.3) * (1 - ease((t - 1.0) / 0.12))
        c['rot'] = c['rot'] + s * np.array((1.2 * math.sin(TAU * 9 * t), 0, 2.0 * math.sin(TAU * 7 * t)))
        return pose(c, BEAT * t + 2.0 * t * t, 1 - ease(t / 0.3), t, 0.0, WIND)
    return fn


SHEAR_POSE = dict(pos=(0, 0.0, 0.0), rot=(3, 0, 0), abd=(-26, 0), head=(-10, 0, 0), horns=30.0, jaw=26.0, feel=-20.0, legs='rake', amp=11.0, up=2.0, sweep=-6.0,
                  twist=-8.0, case=16.0, csweep=2.0)


def shear_windup():
    """1.2 s: it draws its wings in and up over its back, then throws them out flat to their full width and hangs its hooked legs
    down like a rake, its horns wide open: one long level line at your head."""
    q = curves([(0.0, AIR, 'ease'),
                (0.32, dict(pos=(0, 0.05, -0.05), rot=(-16, 0, 0), abd=(46, 0), head=(26, 0, 0), horns=-12.0, jaw=0.0, legs='curl', amp=12.0, up=66.0, sweep=30.0, twist=-40.0,
                            case=78.0, csweep=30.0), 'ease'),
                (0.62, dict(pos=(0, 0.02, -0.08), rot=(6, 0, 0), abd=(-14, 0), head=(-6, 0, 0), horns=34.0, jaw=30.0, feel=30.0, legs='rake', amp=6.0, up=10.0, sweep=-10.0,
                            twist=-10.0, case=26.0, csweep=-2.0), 'out'),
                (1.0, dict(pos=(0, 0.03, -0.16), rot=(-7, 0, 0), abd=(-20, 0), head=(4, 0, 0), horns=39.0, jaw=36.0, up=14.0, sweep=-14.0, case=30.0), 'ease'),
                (WIND, SHEAR_POSE, 'snap')], (WIND,))

    def fn(t):
        c = q(t)
        s = ease((t - 0.6) / 0.2) * (1 - ease((t - 1.02) / 0.12))
        c['rot'] = c['rot'] + s * np.array((0, 0, 3.0 * math.sin(TAU * 5 * t)))
        return pose(c, BEAT * t + 3.0 * t * t, 0.5, t, 0.0, WIND)
    return fn


def shear(t):
    """0.4 s loop: planing flat, wings spread and humming, the hooked legs swinging under it."""
    q = curves([(0.0, SHEAR_POSE, 'ease')])(0.0)
    w = lambda n, ph=0.0: math.sin(TAU * (n * t / 0.4 - ph))
    q['rot'] = q['rot'] + np.array((1.0 * w(2), 0, 4 * w(1)))
    q['abd'] = q['abd'] + np.array((4 * w(1, 0.2), 5 * w(1, 0.4)))
    return pose(q, 6 * t / 0.4 + BEAT * WIND + 3 * WIND ** 2, 0.9, t, 0.0, 0.4)


SLAM_POSE = dict(pos=(0, 0, 0), rot=(12, 0, 0), abd=(30, 0), head=(14, 0, 0), horns=14.0, jaw=24.0, feel=30.0, legs='splay', amp=5.0, up=72.0, sweep=20.0, twist=-60.0,
                 case=80.0, csweep=20.0)


def slam_windup():
    """1.2 s: it balls up, legs clenched and head tucked, wings hauling it upward, then flings every leg out over the drop."""
    q = curves([(0.0, AIR, 'ease'),
                (0.26, dict(pos=(0, -0.08, 0), rot=(-4, 0, 0), abd=(44, 0), head=(18, 0, 0), horns=6.0, legs='gather', amp=58.0, up=6.0, sweep=8.0), 'ease'),
                (0.62, dict(pos=(0, 0.06, 0), rot=(26, 0, 3), abd=(96, 0), head=(46, 0, 0), horns=-14.0, jaw=0.0, feel=-30.0, legs='curl', amp=64.0, up=16.0, case=64.0,
                            csweep=16.0), 'flow'),
                (1.0, dict(pos=(0, 0.10, 0), rot=(34, 0, -2), abd=(110, 0), head=(54, 0, 0), horns=-18.0, amp=60.0, up=24.0, case=70.0), 'ease'),
                (WIND, SLAM_POSE, 'snap')], (WIND,))

    def fn(t):
        c = q(t)
        s = ease((t - 0.6) / 0.2) * (1 - ease((t - 1.02) / 0.12))
        c['rot'] = c['rot'] + s * np.array((1.5 * math.sin(TAU * 8 * t), 0, 1.5 * math.sin(TAU * 6 * t)))
        return pose(c, BEAT * t + 2.0 * t * t, 0.2, t, 0.0, WIND)
    return fn


def slam(t):
    q = curves([(0.0, SLAM_POSE, 'ease')])(0.0)
    w = lambda n, ph=0.0: math.sin(TAU * (n * t / 0.3 - ph))
    q['rot'] = q['rot'] + np.array((1.0 * w(2), 0, 2.0 * w(1)))
    return pose(q, 3 * t / 0.3, 0.3, t, 0.0, 0.3)


LAND = 0.6


def settle(fn, legs=ALL):
    """A clip on the floor: its feet planted."""
    return lambda t: plant(fn(t), legs(t) if callable(legs) else legs)


def land():
    """0.6 s: flat on its feet on the first frame, belly to the floor, wings slapping down after it; then it shoves itself up."""
    q = curves([(0.0, dict(pos=(0, -0.11, 0), rot=(5, 0, 0), abd=(2, 0), head=(22, 0, 0), horns=14.0, jaw=30.0, feel=-30.0, legs='stand', amp=0.0, up=30.0, sweep=16.0, twist=-20.0,
                            case=50.0, csweep=20.0), 'ease'),
                (0.1, dict(pos=(0, -0.145, 0.01), rot=(9, 0, 2), abd=(-12, 0), head=(34, 0, 3), up=-26.0, sweep=24.0, case=2.0), 'out'),
                (0.34, dict(pos=(0, -0.08, 0), rot=(2, 0, -2), abd=(14, 0), head=(10, 0, -3), horns=4.0, jaw=8.0, up=-14.0, sweep=48.0, twist=-6.0, csweep=44.0), 'flow'),
                (LAND, GUARD, 'ease')], (0.0,))

    def fn(t):
        c = q(t)
        c['abd'] = c['abd'] + np.array((jolt(t, 0.02, 16), 0))
        c['head'] = c['head'] + np.array((jolt(t, 0.05, 10), 0, 0))
        return pose(c, 0.0, 0.0, t)
    return settle(fn)


RISE = 0.6


def rise():
    """0.6 s from the floor or from hanging low: it crouches, its wings snap open and bite, and it heaves itself up."""
    q = curves([(0.0, GUARD, 'ease'),
                (0.2, dict(pos=(0, -0.11, 0), rot=(12, 0, 0), abd=(40, 0), head=(18, 0, 0), horns=-8.0, legs='gather', amp=30.0, up=30.0, sweep=8.0, twist=-34.0, case=56.0,
                           csweep=16.0), 'ease'),
                (0.38, dict(pos=(0, 0.07, 0), rot=(-24, 0, 2), abd=(-6, 0), head=(2, 0, 0), horns=9.0, jaw=18.0, feel=12.0, legs='push', amp=62.0, up=2.0, sweep=10.0), 'flow'),
                (RISE, dict(pos=(0, 0, 0), rot=(-9, 0, 0), abd=(12, 0), head=(9, 0, 0), horns=0.0, jaw=5.0, feel=0.0, legs='hang', amp=40.0, up=8.0, sweep=20.0, case=34.0, csweep=26.0), 'ease')])
    return lambda t: pose(q(t), BEAT * t + 1.5 * t, 0.4 * ease(t / 0.3), t, 0.0, RISE)


# ===================================================================== on the floor
STAND = 2.0


def stand(t):
    """2 s loop: braced on six feet, breathing, its head weaving from side to side as it watches the ball, wing cases ticking."""
    w = lambda n, ph=0.0: math.sin(TAU * (n * t / STAND - ph))
    q = curves([(0.0, GUARD, 'ease')])(0.0)
    q['pos'] = q['pos'] + np.array((0.018 * w(1), 0.012 * w(2, 0.1), 0))
    q['rot'] = q['rot'] + np.array((2.0 * w(2, 0.3), 3 * w(1, 0.15), 2.5 * w(1)))
    q['abd'] = q['abd'] + np.array((7 * w(2, 0.4), 5 * w(1, 0.3)))
    q['head'] = q['head'] + np.array((4 * w(2, 0.5), 9 * w(1, 0.35), 3 * w(1, 0.2)))
    q['jaw'] = q['jaw'] + 6 + 6 * w(4)
    q['case'] = q['case'] + 4 * max(0.0, w(1, 0.6)) ** 3
    return plant(pose(q, 0.0, 0.0, t), ALL)


ROLL = 2.0


def roll():
    """2 s: head down, it rakes the sand in under its shovel with both forelegs, faster and faster, backing up and rising as the ball
    swells against its brow."""
    low = dict(pos=(0, -0.05, -0.03), rot=(17, 0, 0), abd=(-10, 0), head=(26, 0, 0), horns=10.0, jaw=4.0, legs='scrub')
    q = curves([(0.0, GUARD, 'ease'), (0.25, low, 'ease'),
                (1.1, dict(pos=(0, 0.0, -0.07), rot=(8, 0, 0), abd=(4, 0), head=(16, 0, 0), horns=20.0), 'flow'),
                (1.7, dict(pos=(0, 0.045, -0.10), rot=(-4, 0, 0), abd=(20, 0), head=(6, 0, 0), horns=28.0), 'ease'),
                (ROLL, dict(pos=(0, 0.045, -0.11), rot=(-5, 0, 0), abd=(22, 0), head=(5, 0, 0)), 'ease')])

    def fn(t):
        c = q(t)
        work = ease(t / 0.3) * (1 - ease((t - 1.75) / 0.2))
        ph = 2.2 * t + 0.5 * t * t
        s = math.sin(TAU * ph)
        c['rot'] = c['rot'] + work * np.array((2.0 * math.sin(TAU * ph * 2), 5 * s, 3 * s))
        c['head'] = c['head'] + work * np.array((5 * math.sin(TAU * ph * 2 - 1), -5 * s, 4 * s))
        o = plant(pose(c, 0.0, 0.0, t), HIND)
        k = ease(t / 0.25)
        for n, sd in SIDES:                                                # one foreleg reaches out as the other rakes in
            a = TAU * (ph + (0.0 if sd > 0 else 0.5))
            r = (14 + 30 * math.cos(a) * work, 24 + 20 * math.sin(a) * work + 14 * ease((t - 1.0) / 0.7), 18 - 30 * math.cos(a) * work, 24 - 24 * math.cos(a) * work)
            for part, t_ in zip(('', 'Knee', 'Foot'), leg_turns('LegFront', sd, np.array(r) * k)):
                o['LegFront' + n + part] = {'Q': t_}
        return o
    return fn


READY = dict(pos=(0, 0.045, -0.11), rot=(-5, 0, 0), abd=(22, 0), head=(5, 0, 0), horns=28.0, jaw=4.0, legs='scrub', **FOLD)
SERVE, BAT = 0.45, 0.25


def shove(first, hit, end, back):
    """It drops its head, rocks back on its hind legs and drives the shovel up and through the ball at `hit`."""
    q = curves([(0.0, first, 'ease'),
                (hit * 0.55, dict(pos=(0, -0.075, -0.13 * back), rot=(16 + 8 * back, 0, 5), abd=(48, 0), head=(38, 0, 6), horns=20.0, jaw=0.0, legs='scrub'), 'ease'),
                (hit, dict(pos=(0, 0.035, 0.12), rot=(-17, 0, -3), abd=(-16, 0), head=(-30, 0, -4), horns=6.0, jaw=26.0, feel=30.0, legs='scrub'), 'snap'),
                (hit + 0.1, dict(pos=(0, 0.07, 0.15), rot=(-28, 0, -5), abd=(-26, 0), head=(-38, 0, -4)), 'out'),
                (end, GUARD, 'ease')], (hit,))

    def fn(t):
        c = q(t)
        c['abd'] = c['abd'] + np.array((jolt(t, hit, 14), 0))
        k = ease((t - hit - 0.12) / max(end - hit - 0.2, 0.05))
        up = tuple(np.array((14, 44, 30, 20)))
        first_down = 0.0 if first is READY else 1 - ease(t / (hit * 0.5))
        legs = dict(HIND)
        legs[('LegFront', 'R')] = legs[('LegFront', 'L')] = (max(k, first_down, 1e-6), up)
        return plant(pose(c, 0.0, 0.0, t), legs)
    return fn


# --- knocked onto its back
FLIP_LAND, FLIP, BACK = 0.6, 0.95, 1.6
top = 0.0                     # set by build(): how high its middle is, lying on its shell


def on_back(**kw):
    return dict(dict(pos=(0, top, 0), rot=(6, 0, 180), abd=(20, 0), head=(-16, 0, 0), horns=6.0, jaw=20.0, feel=-20.0, legs='limp', amp=0.0, up=-13.0, sweep=52.0,
                     twist=-4.0, case=-6.0, csweep=50.0), **kw)


def flip():
    """0.95 s: the ball takes it full in the face; it goes up and over with its legs flung out, and lands on its shell at 0.6."""
    q = curves([(0.0, GUARD, 'ease'),
                (0.08, dict(pos=(0, 0.02, -0.12), rot=(-34, 0, 10), abd=(40, 0), head=(-44, 0, 10), horns=30.0, jaw=40.0, feel=40.0, legs='reach', up=20.0, sweep=30.0, case=40.0), 'out'),
                (0.32, dict(pos=(0, top * 0.75 + 0.42, -0.16), rot=(-30, 0, 92), abd=(-20, 8), head=(-20, 0, 0), up=26.0, sweep=20.0, case=50.0, csweep=20.0, legs='splay'), 'flow'),
                (FLIP_LAND, on_back(pos=(0, top, -0.05), abd=(44, 0), head=(20, 0, 0), legs='reach'), 'snap'),
                (0.72, on_back(pos=(0, top + 0.03, -0.03), rot=(-4, 0, 189), abd=(6, 0), head=(-34, 0, 6)), 'out'),
                (FLIP, on_back(), 'ease')], (FLIP_LAND,))

    def fn(t):
        c = q(t)
        c['abd'] = c['abd'] + np.array((jolt(t, FLIP_LAND, 18), 0))
        c['head'] = c['head'] + np.array((jolt(t, FLIP_LAND, 16), 0, 0))
        return pose(c, 0.0, 0.0, t, 0.8 * ease((t - 0.1) / 0.2) * (1 - 0.3 * ease((t - 0.7) / 0.25)), 1.0)
    return fn


def flipped(t):
    """1.6 s loop: rocking on its shell, all six legs clawing at the air, head craning to see, the sunstone in its chest bare."""
    w = lambda n, ph=0.0: math.sin(TAU * (n * t / BACK - ph))
    q = curves([(0.0, on_back(), 'ease')])(0.0)
    q['rot'] = q['rot'] + np.array((3 * w(2), 7 * w(1, 0.2) - 7 * math.sin(-TAU * 0.2), 11 * w(1)))
    q['abd'] = q['abd'] + np.array((12 * w(2), 9 * w(1)))
    q['head'] = q['head'] + np.array((9 * w(2), 14 * w(1), 8 * w(1)))
    q['jaw'] = q['jaw'] + 9 * w(4)
    q['case'] = q['case'] + 3 * w(4)
    return pose(q, 0.0, 0.6, t, 0.56, BACK)


RIGHT_LAND, RIGHT = 0.6, 0.95


def right():
    """0.95 s: it rocks once, its wing cases punch it off the floor, it rolls over and stamps down on its feet at 0.6."""
    q = curves([(0.0, on_back(), 'ease'),
                (0.18, on_back(rot=(8, 0, 206), abd=(56, 0), head=(10, 0, 0), legs='curl'), 'ease'),
                (0.4, dict(pos=(0, top * 0.6 + 0.36, 0), rot=(-6, 0, 96), abd=(10, 0), head=(0, 0, 0), legs='splay', up=40.0, sweep=20.0, case=60.0, csweep=20.0), 'flow'),
                (RIGHT_LAND, dict(pos=(0, -0.09, 0), rot=(6, 0, 0), abd=(0, 0), head=(22, 0, 0), horns=16.0, jaw=30.0, legs='stand', up=24.0, sweep=20.0, case=44.0), 'snap'),
                (0.7, dict(pos=(0, -0.12, 0), rot=(10, 0, 2), abd=(-10, 0), head=(30, 0, 0), up=-16.0, case=0.0), 'out'),
                (RIGHT, GUARD, 'ease')], (RIGHT_LAND,))

    def fn(t):
        o = pose(q(t), 0.0, 0.0, t, 0.5 * (1 - ease(t / 0.3)), 1.0)
        return plant(o, ALL) if t >= RIGHT_LAND - 1e-6 else o
    return fn


DIE_BACK = 1.5


def die_flipped():
    """1.5 s, killed on its back: one great heave, then the legs draw in, one after another, and its head falls back."""
    q = curves([(0.0, on_back(), 'ease'),
                (0.16, on_back(pos=(0, top + 0.09, 0), rot=(-16, 0, 194), abd=(-30, 8), head=(-44, 0, -10), horns=30.0, jaw=44.0, legs='reach'), 'out'),
                (0.36, on_back(pos=(0, top, 0), rot=(8, 0, 172), abd=(40, 0), head=(16, 8, 8), legs='limp'), 'snap'),
                (0.8, on_back(rot=(3, 0, 185), abd=(30, 0), head=(-12, 8, 6), horns=-6.0, legs='curl'), 'ease'),
                (DIE_BACK, on_back(rot=(4, 0, 180), abd=(26, 0), head=(-26, 10, 8), horns=-10.0, jaw=28.0, legs='curl'), 'ease')], (0.36,))

    def fn(t):
        tw = lambda a, b, k: k * math.sin(math.pi * min(max((t - a) / (b - a), 0), 1))
        o = pose(q(t), 0.0, 0.0, t, tw(-0.2, 0.5, 0.6) + tw(0.95, 1.15, 0.35), 1.0)
        for i, nm in enumerate(LEG_NAMES):
            for n, sd in SIDES:
                late = pose(q(max(t - 0.07 * i - (0.1 if sd < 0 else 0.0), 0)), 0, 0, t, tw(-0.2, 0.5, 0.6) + tw(0.95, 1.15, 0.35), 1.0)
                for part in ('', 'Knee', 'Foot'):
                    o[nm + n + part] = late[nm + n + part]
        return o
    return fn


# ===================================================================== put together
def build():
    global top
    made = {}
    keep = sb.materials
    base = materials()
    sb.materials = lambda: base                                        # the Swarmer's builder, in its colours
    try:
        root, anims = sr.sand_scarab()
    finally:
        sb.materials = keep
    root.name = 'ScarabBoss'
    old = {a.name: a for a in anims}

    def find(n, nm):
        if n.name == nm:
            return n
        for c in n.children:
            r = find(c, nm)
            if r:
                return r
    head, body, shell = find(root, 'Head'), find(root, 'Body'), find(root, 'Carapace')
    head.add(Node('Shovel', shovel(sr.OUTLINE, base)))
    body.add(Node('SunShell', sunstone(sb.BODY, (0, 0.545, -0.045), (0, 1, -0.28), 0.058, sr.OUTLINE, base)))
    body.add(Node('SunChest', sunstone(sb.BODY, (0, 0.222, 0.055), (0, -1, 0.22), 0.050, sr.OUTLINE, base)))
    peak = max(p[1] for g in shell.mesh.groups.values() for p in g[0])
    top = peak - 0.035 - sb.BODY[1]
    clips = [('ram_windup', WIND, ram_windup()), ('shear_windup', WIND, shear_windup()), ('shear', 0.4, shear), ('slam_windup', WIND, slam_windup()),
             ('slam', 0.3, slam), ('land', LAND, land()), ('rise', RISE, rise()), ('stand', STAND, stand), ('roll', ROLL, roll()),
             ('serve', 1.0, shove(READY, SERVE, 1.0, 1.0)), ('bat', 0.75, shove(GUARD, BAT, 0.75, 0.6)), ('flip', FLIP, flip()),
             ('flipped', BACK, flipped), ('right', RIGHT, right()), ('die_flipped', DIE_BACK, die_flipped())]
    out = [old[n] for n in ('fly', 'dive', 'crash', 'stunned', 'die')]
    return root, out + [Anim(n, ln, fn, fps=60 if ln <= 0.4 else (30 if ln >= 1.5 else 40)) for n, ln, fn in clips]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = build()
    path = os.path.join(out, 'scarab_boss.glb')
    J = write_glb(path, root, anims, indexed=True)
    tris = sum(J['accessors'][p['indices']]['count'] for m in J['meshes'] for p in m['primitives']) // 3
    print(f'scarab_boss.glb  nodes={len(J["nodes"])}  tris={tris} (half of them the preview outline)  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
