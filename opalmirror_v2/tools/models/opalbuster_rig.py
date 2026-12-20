"""Opalbuster in 3D (Amethyst, floors 5-6), after the sprite (`assets/sprites/opalbuster.png`).

    python3 tools/models/opalbuster_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes opalbuster.glb (default: assets/models/enemies/).

The sprite is a hunched brute of faceted amethyst plates: lavender plates lit on top, plum flesh between them, a
small skull of a head sunk low between huge shoulder plates under a crown of pink crystals, long arms that end in
gauntlets of crystal rubble hanging nearly to the floor, and short bowed legs on heavy feet. The model is built
from the same pieces: every part is a faceted lump (the convex hull of a jittered ellipsoid), coloured by which way
each facet faces (lit plate on top, body colour on the sides, shadow underneath, all from the sprite's palette), so
the game's light gives it the sprite's chiselled look from every side. The crystals are separate six-sided prisms
in the sprite's pinks, faintly glowing; the eyes glow.

It is rigid parts on a hierarchy (stone doesn't bend):
    Hips                    pelvis; carries the legs and the trunk
      Torso                 belly, chest, back hump with its crystal ridge, the crystal on the left shoulder it
                            rips off to throw (BackShard)
        Head > Jaw          skull, brow, glowing eyes, crystal crown; the jaw drops to roar
        ShoulderR > ForeR   (R = its right, -X) shoulder plate and upper arm; forearm and crystal gauntlet, and
                            HeldShard, the ripped crystal in its fist (scaled to nothing until it is held)
        ShoulderL > ForeL
      LegR > ShinR > FootR, LegL > ShinL > FootL        (feet are planted by a small two-bone solve)

The model faces +Z with its origin on the floor between its feet. Clips (game anims in brackets): idle [walk while
standing], walk, slam [slam], charge_windup [charge_windup], charge [charge], throw [throw], stunned [stunned],
leap_windup and leap_air [the leap's charge_windup and charge], land [land], die.
"""
import math
import os
import sys

import numpy as np
from scipy.spatial import ConvexHull

from glb_kit import Anim, Material, Mesh, Node, PX_PER_M, Rx, Ry, Rz, hexc, paint_noise, quat, quat_mul, to_img, \
    trs_matrix, write_glb

HERE = os.path.dirname(os.path.abspath(__file__))
OUTLINE = 0.012
TAU = 2 * math.pi


# ===================================================================== easing
def clamp01(x):
    return min(max(x, 0.0), 1.0)


def ease(x):
    x = clamp01(x)
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def bump(t, a, b):
    return math.sin(math.pi * clamp01((t - a) / (b - a)))


def snap(t, a, b):
    """Fast in (a quick strike): accelerating, no ease at the end."""
    x = clamp01((t - a) / (b - a))
    return x * x


def lerp(a, b, k):
    return a + (b - a) * k


def keys(t, pts):
    """Piecewise eased values: pts = [(time, value), ...] (values may be tuples)."""
    if t <= pts[0][0]:
        return np.asarray(pts[0][1], float)
    for (t0, v0), (t1, v1) in zip(pts, pts[1:]):
        if t <= t1:
            k = ease((t - t0) / max(t1 - t0, 1e-6))
            return np.asarray(v0, float) * (1 - k) + np.asarray(v1, float) * k
    return np.asarray(pts[-1][1], float)


# ===================================================================== textures (the sprite's palette)
def tex(name, cols, wts, seed, cluster=1, **kw):
    return Material(name, to_img(paint_noise(16, 16, cols, wts, seed, cluster)), **kw)


PLATE = tex('ob_plate', ['#a5659b', '#b671aa', '#905788', '#c177b6'], [50, 22, 18, 10], 11, cluster=2)
BODY = tex('ob_body', ['#583153', '#653b60', '#492844', '#7c4a73'], [50, 25, 18, 7], 12, cluster=2)
SHADE = tex('ob_shade', ['#311424', '#411c32', '#31202d', '#23101c'], [45, 25, 20, 10], 13, cluster=2)
BONE = tex('ob_bone', ['#8f6c7c', '#a89098', '#7c5a6c'], [50, 30, 20], 14, cluster=2)
CRYSTAL = tex('ob_crystal', ['#b7547e', '#994366', '#dd699b', '#7e3453', '#f075ab'], [30, 25, 20, 15, 10], 15,
              emissive=(0.55, 0.16, 0.3), emissive_tex=True, rough=0.35)
CRYSTAL_DK = tex('ob_crystal_dk', ['#722d4a', '#552036', '#64263f', '#8d3c5d'], [35, 25, 25, 15], 16,
                 emissive=(0.25, 0.06, 0.13), emissive_tex=True, rough=0.4)
EYE = tex('ob_eye', ['#ffd0ee', '#ff83c4', '#ffffff'], [40, 40, 20], 17, emissive=(1.0, 0.45, 0.78),
          emissive_tex=True, rough=0.2)


def stone(n):
    """Lit plate on top, body on the sides, shadow underneath: the sprite's chiselled light."""
    return BODY if n[1] > 0.45 else (SHADE if n[1] < -0.3 else (BODY if n[2] > 0.2 else SHADE))


def plate_mat(n):
    return PLATE if n[1] > 0.1 else (SHADE if n[1] < -0.6 else BODY)


def dark_mat(n):
    return BODY if n[1] > 0.55 else SHADE


# ===================================================================== shapes
def fib_dirs(n):
    i = np.arange(n) + 0.5
    phi = np.arccos(1 - 2 * i / n)
    th = math.pi * (1 + 5 ** 0.5) * i
    return np.c_[np.cos(th) * np.sin(phi), np.cos(phi), np.sin(th) * np.sin(phi)]


def hull(mesh, pts, mat_fn, origin):
    pts = np.asarray(pts, float)
    h = ConvexHull(pts)
    for s, eq in zip(h.simplices, h.equations):
        a, b, c = pts[s]
        if np.dot(np.cross(b - a, c - a), eq[:3]) < 0:
            b, c = c, b
        mesh.ptri(mat_fn(eq[:3]), a - origin, b - origin, c - origin)


def lump(mesh, c, r, seed, origin, n=14, mat_fn=stone, jitter=0.16, rot=None):
    """A faceted lump: the hull of n jittered points on an ellipsoid."""
    rng = np.random.default_rng(seed)
    d = fib_dirs(n)
    d = d + rng.normal(0, jitter * 0.6, d.shape)
    d /= np.linalg.norm(d, axis=1)[:, None]
    d *= rng.uniform(1 - jitter, 1 + jitter * 0.4, (n, 1))
    p = d * np.asarray(r, float)
    if rot is not None:
        p = p @ rot[:3, :3].T
    hull(mesh, p + np.asarray(c, float), mat_fn, origin)


def limb(mesh, a, b, ra, rb, seed, origin, n=8, mat_fn=stone):
    """A faceted capsule from a to b: the hull of two jittered rings and their caps."""
    rng = np.random.default_rng(seed)
    a, b = np.asarray(a, float), np.asarray(b, float)
    ax = (b - a) / np.linalg.norm(b - a)
    up = np.array([0, 0, 1.0]) if abs(ax[2]) < 0.9 else np.array([1.0, 0, 0])
    u = np.cross(ax, up); u /= np.linalg.norm(u); w = np.cross(ax, u)
    pts = []
    for p, r, k in ((a, ra, -1), (b, rb, 1)):
        for i in range(n):
            t = TAU * (i + rng.uniform(-0.2, 0.2)) / n
            rr = r * rng.uniform(0.85, 1.08)
            pts.append(p + rr * (math.cos(t) * u + math.sin(t) * w) + ax * rng.uniform(-0.04, 0.04))
        pts.append(p + ax * k * r * 0.55)
    hull(mesh, pts, mat_fn, origin)


def crystal(mesh, mat, base, d, length, r, origin, sides=6, seed=0):
    """A six-sided crystal: a prism with a pointed tip, sunk a little into what it grows from."""
    rng = np.random.default_rng(seed)
    d = np.asarray(d, float); d /= np.linalg.norm(d)
    base = np.asarray(base, float) - d * r * 0.6
    up = np.array([0, 1.0, 0]) if abs(d[1]) < 0.9 else np.array([1.0, 0, 0])
    u = np.cross(d, up); u /= np.linalg.norm(u); w = np.cross(d, u)
    rot0 = rng.uniform(0, TAU)
    ring = lambda p, rr: [p + rr * (math.cos(rot0 + TAU * i / sides) * u + math.sin(rot0 + TAU * i / sides) * w)
                          for i in range(sides)]
    A = ring(base, r)
    B = ring(base + d * length * 0.7, r * 0.92)
    tip = base + d * length
    o = np.asarray(origin, float)
    for i in range(sides):
        j = (i + 1) % sides
        mesh.ptri(mat, A[i] - o, A[j] - o, B[j] - o)
        mesh.ptri(mat, A[i] - o, B[j] - o, B[i] - o)
        mesh.ptri(mat, B[i] - o, B[j] - o, tip - o)
        mesh.ptri(mat, base - o, A[j] - o, A[i] - o)


def outward(p, c, bias=(0, 0, 0)):
    v = np.asarray(p, float) - np.asarray(c, float) + np.asarray(bias, float)
    return v / np.linalg.norm(v)


# ===================================================================== layout (metres, model space at rest)
HIPS = np.array([0.0, 1.18, -0.05])
TORSO = np.array([0.0, 1.32, -0.04])
HEAD = np.array([0.0, 1.98, 0.46])
JAW = np.array([0.0, 1.95, 0.58])
SHOULDER = np.array([0.62, 2.08, 0.12])        # x mirrored per side
ELBOW = np.array([0.86, 1.55, 0.30])
WRIST = np.array([0.92, 1.20, 0.42])
HIP = np.array([0.28, 1.10, -0.04])
KNEE = np.array([0.36, 0.66, 0.12])
ANKLE = np.array([0.35, 0.17, 0.0])
BACK_SHARD = np.array([0.40, 2.30, -0.02])     # on the left shoulder (it reaches across with its right hand)
HELD = np.array([0.98, 0.95, 0.66])            # on the right gauntlet's front (x mirrored to -X)


def sx(p, s):
    return np.array([p[0] * s, p[1], p[2]])


L_THIGH = float(np.linalg.norm((KNEE - HIP)[1:]))
L_SHIN = float(np.linalg.norm((ANKLE - KNEE)[1:]))


def build():
    root = Node('Opalbuster')
    tris = [0]

    def node(name, at, parent_at, mesh=None):
        return Node(name, mesh, t=tuple(np.asarray(at) - np.asarray(parent_at)))

    # ---------------------------------------------------------------- hips (pelvis)
    m = Mesh('Hips', OUTLINE)
    lump(m, (0, 1.2, -0.05), (0.36, 0.22, 0.27), 1, HIPS, n=14)
    for s in (-1, 1):                                  # the pale plates hanging over the hips (the sprite's light wedges)
        pts = [sx((0.10, 1.12, 0.17), s), sx((0.30, 1.14, 0.10), s), sx((0.20, 0.86, 0.20), s),
               sx((0.12, 1.12, 0.24), s), sx((0.28, 1.12, 0.17), s), sx((0.19, 0.88, 0.25), s)]
        hull(m, pts, lambda n: BONE if n[1] > -0.4 else SHADE, HIPS)
    hips = Node('Hips', m, t=tuple(HIPS))
    root.add(hips)

    # ---------------------------------------------------------------- torso
    m = Mesh('Torso', OUTLINE)
    lump(m, (0, 1.52, 0.04), (0.36, 0.26, 0.3), 2, TORSO, n=14)               # belly
    lump(m, (0, 1.86, 0.18), (0.58, 0.36, 0.42), 3, TORSO, n=18)              # chest
    lump(m, (0, 2.08, -0.08), (0.5, 0.28, 0.38), 4, TORSO, n=16)              # back hump
    for s in (-1, 1):
        lump(m, sx((0.24, 1.92, 0.48), s), (0.22, 0.15, 0.1), 5 + s, TORSO, n=12, mat_fn=plate_mat)   # pecs
        lump(m, sx((0.30, 2.17, 0.10), s), (0.22, 0.14, 0.24), 8 + s, TORSO, n=12, mat_fn=plate_mat)  # traps
        for k, (y, z) in enumerate(((1.68, 0.34), (1.55, 0.33))):            # abs
            lump(m, sx((0.11, y, z), s), (0.1, 0.07, 0.05), 20 + k * 3 + s, TORSO, n=10, mat_fn=dark_mat)
    rng = np.random.default_rng(30)
    ridge = [(-0.22, 2.3, -0.12), (-0.05, 2.33, -0.18), (0.12, 2.3, -0.16), (-0.12, 2.2, -0.34),
             (0.06, 2.22, -0.36), (0.22, 2.18, -0.28), (-0.3, 2.16, -0.28), (0.0, 2.08, -0.44)]
    for i, p in enumerate(ridge):                    # a crystal ridge growing out of the back
        d = outward(p, (0, 1.9, 0.0), (0, 0.35, -0.1))
        crystal(m, CRYSTAL if i % 3 else CRYSTAL_DK, p, d, rng.uniform(0.22, 0.42), rng.uniform(0.05, 0.08),
                TORSO, seed=40 + i)
    torso = Node('Torso', m, t=tuple(TORSO - HIPS))
    hips.add(torso)

    m = Mesh('BackShard', OUTLINE)                   # the crystal it rips off its left shoulder
    crystal(m, CRYSTAL, BACK_SHARD, (0.25, 1.0, -0.2), 0.5, 0.09, BACK_SHARD, seed=60)
    crystal(m, CRYSTAL_DK, BACK_SHARD + (0.06, -0.02, 0.04), (0.6, 0.8, 0.1), 0.26, 0.05, BACK_SHARD, seed=61)
    torso.add(node('BackShard', BACK_SHARD, TORSO, m))

    # ---------------------------------------------------------------- head
    m = Mesh('Head', OUTLINE)
    lump(m, (0, 2.0, 0.6), (0.2, 0.19, 0.2), 70, HEAD, n=14, mat_fn=dark_mat)             # skull
    lump(m, (0, 2.1, 0.74), (0.21, 0.06, 0.1), 71, HEAD, n=10, mat_fn=plate_mat)          # brow
    lump(m, (0, 2.0, 0.8), (0.05, 0.07, 0.05), 72, HEAD, n=8, mat_fn=plate_mat)           # nose ridge
    for s in (-1, 1):
        lump(m, sx((0.075, 2.045, 0.79), s), (0.035, 0.028, 0.03), 73 + s, HEAD, n=8, mat_fn=lambda n: EYE)
        lump(m, sx((0.15, 1.98, 0.68), s), (0.07, 0.08, 0.09), 76 + s, HEAD, n=8, mat_fn=dark_mat)   # cheeks
    rng = np.random.default_rng(80)
    crown = [(0, 2.18, 0.56), (-0.1, 2.16, 0.5), (0.1, 2.17, 0.52), (-0.05, 2.15, 0.42), (0.07, 2.14, 0.4),
             (-0.15, 2.1, 0.44), (0.15, 2.11, 0.45), (0.0, 2.2, 0.66), (-0.04, 2.08, 0.34)]
    for i, p in enumerate(crown):
        d = outward(p, (0, 1.95, 0.62), (0, 0.25, -0.12))
        crystal(m, CRYSTAL if i % 4 else CRYSTAL_DK, p, d, rng.uniform(0.12, 0.26), rng.uniform(0.03, 0.05),
                HEAD, seed=81 + i)
    head = Node('Head', m, t=tuple(HEAD - TORSO))
    torso.add(head)
    m = Mesh('Jaw', OUTLINE)
    lump(m, (0, 1.89, 0.68), (0.15, 0.08, 0.14), 90, JAW, n=10, mat_fn=dark_mat)
    for s in (-1, 1):                                 # two crystal tusks
        crystal(m, CRYSTAL, sx((0.08, 1.9, 0.8), s), (0.25 * s, 0.9, 0.3), 0.1, 0.022, JAW, sides=5, seed=91 + s)
    head.add(node('Jaw', JAW, HEAD, m))

    # ---------------------------------------------------------------- arms
    for side, s in (('R', -1), ('L', 1)):
        sh, el, wr = sx(SHOULDER, s), sx(ELBOW, s), sx(WRIST, s)
        m = Mesh('Shoulder' + side, OUTLINE)
        lump(m, sx((0.68, 2.18, 0.12), s), (0.29, 0.23, 0.29), 100 + s, sh, n=14, mat_fn=plate_mat)
        lump(m, sx((0.56, 2.26, 0.02), s), (0.15, 0.1, 0.16), 102 + s, sh, n=10, mat_fn=plate_mat)
        limb(m, sx((0.68, 2.02, 0.15), s), el, 0.21, 0.16, 104 + s, sh)
        lump(m, sx((0.8, 1.8, 0.28), s), (0.16, 0.2, 0.15), 106 + s, sh, n=10)                     # bicep
        shoulder = Node('Shoulder' + side, m, t=tuple(sh - TORSO))
        torso.add(shoulder)

        m = Mesh('Fore' + side, OUTLINE)
        limb(m, el, wr, 0.16, 0.18, 110 + s, el)
        lump(m, el + sx((0.02, -0.1, 0.05), s), (0.14, 0.12, 0.13), 114 + s, el, n=10, mat_fn=plate_mat)   # elbow
        g_top, g_bot = sx((0.93, 1.2, 0.43), s), sx((0.95, 0.5, 0.47), s)
        limb(m, g_top, g_bot, 0.2, 0.14, 112 + s, el, n=7, mat_fn=lambda n: CRYSTAL_DK)       # gauntlet core
        rng = np.random.default_rng(120 + s)
        for i in range(46):                          # crystal rubble all over it, longer toward the bottom
            k = rng.uniform(0, 1)
            c = g_top * (1 - k) + g_bot * k
            a = rng.uniform(0, TAU)
            rr = 0.2 * (1 - k) + 0.14 * k
            p = c + np.array([math.cos(a) * rr, 0, math.sin(a) * rr])
            d = outward(p, c, (0, -0.6 * k - 0.1, 0))
            crystal(m, CRYSTAL if rng.uniform() < 0.65 else CRYSTAL_DK, p, d, rng.uniform(0.08, 0.14) + 0.14 * k,
                    rng.uniform(0.035, 0.06), el, sides=5 + (i % 2), seed=200 + i + 60 * (s > 0))
        crystal(m, CRYSTAL, g_bot, (0.05 * s, -1, 0.15), 0.34, 0.08, el, seed=300 + s)       # the point it slams with
        crystal(m, CRYSTAL_DK, g_bot + sx((0.06, 0.04, 0.0), s), (0.5 * s, -1, 0.0), 0.2, 0.05, el, seed=302 + s)
        fore = Node('Fore' + side, m, t=tuple(el - sh))
        shoulder.add(fore)
        if side == 'R':                              # the ripped crystal in its fist, hidden until it is held
            hp = sx(HELD, s)
            m = Mesh('HeldShard', OUTLINE)
            crystal(m, CRYSTAL, hp - (0, 0.12, 0), (0.1, 1.0, 0.2), 0.42, 0.08, hp, seed=310)
            crystal(m, CRYSTAL_DK, hp - (0.02, 0.05, 0), (-0.4, 0.8, 0.2), 0.2, 0.045, hp, seed=311)
            fore.add(Node('HeldShard', m, t=tuple(hp - el), s=(0.001, 0.001, 0.001)))

    # ---------------------------------------------------------------- legs
    for side, s in (('R', -1), ('L', 1)):
        hp, kn, an = sx(HIP, s), sx(KNEE, s), sx(ANKLE, s)
        m = Mesh('Leg' + side, OUTLINE)
        limb(m, hp + (0, 0.04, 0), kn, 0.25, 0.18, 130 + s, hp)
        leg = Node('Leg' + side, m, t=tuple(hp - HIPS))
        hips.add(leg)
        m = Mesh('Shin' + side, OUTLINE)
        lump(m, kn + (0.01 * s, 0.03, 0.14), (0.17, 0.15, 0.11), 140 + s, kn, n=10, mat_fn=plate_mat)   # knee plate
        limb(m, kn, an, 0.18, 0.13, 142 + s, kn)
        lump(m, kn + (0.0, -0.2, -0.06), (0.15, 0.17, 0.14), 144 + s, kn, n=10)                   # calf
        shin = Node('Shin' + side, m, t=tuple(kn - hp))
        leg.add(shin)
        m = Mesh('Foot' + side, OUTLINE)
        lump(m, an + (0.01 * s, -0.07, 0.12), (0.2, 0.11, 0.29), 150 + s, an, n=12, mat_fn=dark_mat)
        for k, dx in enumerate((-0.09, 0.0, 0.09)):   # stubby toes
            lump(m, an + (dx * 1.2, -0.11, 0.4 - abs(dx) * 0.4), (0.07, 0.06, 0.08), 152 + k + 3 * (s > 0), an, n=8,
                 mat_fn=dark_mat)
        lump(m, an + (0.0, 0.0, -0.02), (0.13, 0.09, 0.12), 158 + s, an, n=10)               # ankle
        shin.add(Node('Foot' + side, m, t=tuple(an - kn)))

    return root


# ===================================================================== posing
def euler(rx=0.0, ry=0.0, rz=0.0):
    return (rx, ry, rz)


def leg_ik(hips_t, ankle, foot_pitch=0.0):
    """Planar (y-z) two-bone solve: thigh and shin X rotations (offsets from rest) that put the ankle at `ankle`
    (y, z, model space) with the hips moved by hips_t. Knees bend forward. Returns (thigh, shin, foot) degrees."""
    hip = np.array([HIP[1] + hips_t[1], HIP[2] + hips_t[2]])
    d = np.asarray(ankle, float) - hip
    dist = float(np.clip(np.linalg.norm(d), 0.2, L_THIGH + L_SHIN - 1e-4))
    a1 = math.acos(np.clip((L_THIGH ** 2 + dist ** 2 - L_SHIN ** 2) / (2 * L_THIGH * dist), -1, 1))
    base = math.atan2(d[1], d[0])
    th = base - a1                                    # knee to +Z
    knee = hip + L_THIGH * np.array([math.cos(th), math.sin(th)])
    sv = np.asarray(ankle, float) - knee
    sh = math.atan2(sv[1], sv[0])
    th0 = math.atan2(KNEE[2] - HIP[2], KNEE[1] - HIP[1])
    sh0 = math.atan2(ANKLE[2] - KNEE[2], ANKLE[1] - KNEE[1])
    t_off = math.degrees(th - th0)
    s_off = math.degrees(sh - sh0) - t_off
    return t_off, s_off, foot_pitch - t_off - s_off


def legs(f, hips_t, r_ankle, l_ankle, r_pitch=0.0, l_pitch=0.0):
    """Plant both feet: ankles given as (y, z) in model space."""
    for side, an, pitch in (('R', r_ankle, r_pitch), ('L', l_ankle, l_pitch)):
        a, b, c = leg_ik(hips_t, an, pitch)
        f['Leg' + side] = {'r': (a, 0, 0)}
        f['Shin' + side] = {'r': (b, 0, 0)}
        f['Foot' + side] = {'r': (c, 0, 0)}


STAND = (ANKLE[1], ANKLE[2])


def base_pose(hips=(0, 0, 0), torso=(0, 0, 0), head=(0, 0, 0), jaw=0.0, arm_r=(0, 0, 0), arm_l=(0, 0, 0),
              fore_r=(0, 0, 0), fore_l=(0, 0, 0), hips_r=(0, 0, 0)):
    return {'Hips': {'t': tuple(hips), 'r': tuple(hips_r)}, 'Torso': {'r': tuple(torso)}, 'Head': {'r': tuple(head)},
            'Jaw': {'r': (jaw, 0, 0)}, 'ShoulderR': {'r': tuple(arm_r)}, 'ShoulderL': {'r': tuple(arm_l)},
            'ForeR': {'r': tuple(fore_r)}, 'ForeL': {'r': tuple(fore_l)}}


def breathe(t, period=3.0):
    return math.sin(TAU * t / period)


# ---------------------------------------------------------------- clips
def idle(t):
    b = breathe(t, 3.0)
    look = 9 * math.sin(TAU * t / 6.0)
    f = base_pose(hips=(0, -0.01 * b, 0), torso=(2.5 + 1.5 * b, 0, 0), head=(-1.5 * b, look, 0), jaw=1.5 + 1.5 * b,
                  arm_r=(-2 - 2 * b, 0, -1.5 * b), arm_l=(-2 - 2 * b, 0, 1.5 * b),
                  fore_r=(-3 + 2 * math.sin(TAU * t / 3 + 0.8), 0, 0), fore_l=(-3 + 2 * math.sin(TAU * t / 3 + 1.1), 0, 0))
    legs(f, (0, -0.01 * b, 0), STAND, STAND)
    return f


WALK_T = 1.0
STRIDE = 0.42                 # the ankle's travel either side of its rest spot: 0.84 m a step, 1.4 m/s at 1x


def foot_cycle(u):
    """(y, z, pitch) of an ankle over one walk cycle; 0..0.6 on the ground moving back, then the swing forward."""
    u %= 1.0
    if u < 0.6:
        z = STRIDE - 2 * STRIDE * (u / 0.6)
        return ANKLE[1], ANKLE[2] + 0.04 + z, 0.0
    k = (u - 0.6) / 0.4
    z = -STRIDE + 2 * STRIDE * ease(k)
    return ANKLE[1] + 0.2 * math.sin(math.pi * k), ANKLE[2] + 0.04 + z, -14 * math.sin(math.pi * k)


def walk(t):
    p = t / WALK_T
    s1 = math.sin(TAU * p)
    bob = -0.05 + 0.045 * math.cos(2 * TAU * p)
    hips_t = (0.05 * s1, bob, 0.0)
    ry, zr, pr = foot_cycle(p)
    yl, zl, pl = foot_cycle(p + 0.5)
    f = base_pose(hips=hips_t, hips_r=(0, 5 * s1, -2.5 * s1), torso=(6, -9 * s1, 3 * s1),
                  head=(-3, 8 * s1, -2 * s1), jaw=2,
                  arm_r=(16 * s1 - 4, 0, -3), arm_l=(-16 * s1 - 4, 0, 3),
                  fore_r=(-6 + 8 * math.sin(TAU * p - 0.9), 0, 0), fore_l=(-6 - 8 * math.sin(TAU * p - 0.9), 0, 0))
    legs(f, hips_t, (ry, zr), (yl, zl), pr, pl)
    return f


CHARGE_T = 0.5


def charge(t):
    p = t / CHARGE_T
    s1 = math.sin(TAU * p)
    hips_t = (0.04 * s1, -0.12 + 0.06 * abs(math.cos(TAU * p)), 0.1)

    def fc(u):
        u %= 1.0
        if u < 0.45:
            return ANKLE[1], 0.25 + 0.55 - 1.1 * (u / 0.45), 0.0
        k = (u - 0.45) / 0.55
        return ANKLE[1] + 0.32 * math.sin(math.pi * k), 0.25 - 0.55 + 1.1 * ease(k), -25 * math.sin(math.pi * k)
    ry, zr, pr = fc(p)
    yl, zl, pl = fc(p + 0.5)
    f = base_pose(hips=hips_t, hips_r=(0, -8, 0), torso=(30 + 3 * s1, -16, 4 * s1), head=(-22, 10, 0), jaw=8,
                  arm_r=(30 + 12 * s1, 0, -8), arm_l=(-35 - 20 * s1, 0, 14),
                  fore_r=(-30, 0, 0), fore_l=(-40 - 10 * s1, 0, 0))
    legs(f, hips_t, (ry, zr), (yl, zl), pr, pl)
    return f


def charge_windup(t):
    """Head down like a bull, scraping its right foot back twice, then it lunges (strike_at 0.9)."""
    crouch = ramp(t, 0.0, 0.25)
    hips_t = (0.0, -0.14 * crouch, 0.04 * crouch)
    scrape = bump(t, 0.2, 0.45) + bump(t, 0.5, 0.75)
    go = ramp(t, 0.8, 0.95)
    f = base_pose(hips=(hips_t[0], hips_t[1] + 0.04 * go, hips_t[2] + 0.1 * go),
                  torso=(26 * crouch + 6 * go, -10 * crouch, 0), head=(-26 * crouch, 10 * crouch, 0),
                  jaw=10 * crouch + 6 * scrape, arm_r=(22 * crouch, 0, -10 * crouch), arm_l=(-10 * crouch, 0, 12 * crouch),
                  fore_r=(-25 * crouch, 0, 0), fore_l=(-35 * crouch, 0, 0))
    r_an = (ANKLE[1] + 0.06 * scrape, ANKLE[2] - 0.05 * crouch - 0.32 * scrape)
    legs(f, f['Hips']['t'], r_an, (ANKLE[1], ANKLE[2] + 0.12 * crouch), -15 * scrape, 0)
    return f


SLAM_AT = 0.9


def slam(t):
    """Both fists up over its head, then down in front of it (strike_at 0.9)."""
    up = ramp(t, 0.05, 0.72)
    down = snap(t, 0.74, SLAM_AT)
    rec = ramp(t, 1.15, 1.6)
    arm = lerp(lerp(0, -150, up), -40, down)
    arm = lerp(arm, -6, rec)
    hips_t = (0, lerp(lerp(0, 0.05, up), -0.26, down) * (1 - rec), lerp(0, 0.12, down) * (1 - rec))
    torso = lerp(lerp(3, -14, up), 34, down) * (1 - rec) + 3 * rec
    f = base_pose(hips=hips_t, torso=(torso, 0, 0), head=(lerp(lerp(0, 16, up), -26, down) * (1 - rec), 0, 0),
                  jaw=lerp(lerp(2, 22, up), 6, down) * (1 - rec),
                  arm_r=(arm, 0, lerp(lerp(0, 14, up), 4, down) * (1 - rec)),
                  arm_l=(arm, 0, -lerp(lerp(0, 14, up), 4, down) * (1 - rec)),
                  fore_r=(lerp(lerp(-3, -38, up), -8, down) * (1 - rec), 0, 0),
                  fore_l=(lerp(lerp(-3, -38, up), -8, down) * (1 - rec), 0, 0))
    f['Hips']['t'] = (hips_t[0], hips_t[1] + 0.03 * bump(t, SLAM_AT, SLAM_AT + 0.2) * (1 - rec), hips_t[2])
    legs(f, f['Hips']['t'], (ANKLE[1], ANKLE[2] - 0.1 * up * (1 - down)), STAND)
    return f


THROW_AT = 0.85


def throw(t):
    """Reaches across to the crystal on its left shoulder, rips it off, cocks and hurls it overhand (release 0.85)."""
    reach = ramp(t, 0.0, 0.32)
    rip = ramp(t, 0.36, 0.46)
    cock = ramp(t, 0.46, 0.72)
    hurl = snap(t, 0.72, THROW_AT)
    rec = ramp(t, 1.05, 1.45)
    # the right arm: across and up to the left shoulder, then back over the head, then whipped forward and down
    ax = lerp(lerp(lerp(0, -118, reach), -150, rip), -205, cock)
    ax = lerp(ax, -55, hurl)
    ax = lerp(ax, -4, rec)
    az = lerp(lerp(lerp(0, 58, reach), 40, rip), -12, cock)
    az = lerp(az, 6, hurl) * (1 - rec)
    fore = lerp(lerp(lerp(-3, -70, reach), -60, rip), -85, cock)
    fore = lerp(fore, -10, hurl) * (1 - rec)
    yaw = lerp(lerp(lerp(0, 20, reach), 10, rip), -28, cock)
    yaw = lerp(yaw, 26, hurl) * (1 - rec)
    lean = lerp(lerp(3, 8, reach), -10, cock)
    lean = lerp(lean, 24, hurl) * (1 - rec) + 3 * rec
    f = base_pose(hips=(0, -0.05 * cock - 0.04 * hurl * (1 - rec), 0.0), hips_r=(0, yaw * 0.35, 0),
                  torso=(lean, yaw * 0.65, -6 * cock * (1 - hurl)), head=(-lean * 0.4, -yaw * 0.6, 0),
                  jaw=(14 * bump(t, 0.36, 0.6) + 18 * bump(t, 0.72, 1.0)),
                  arm_r=(ax, 0, az), arm_l=(lerp(-4, -30, cock) * (1 - hurl) + 10 * hurl * (1 - rec), 0, 10 * cock * (1 - rec)),
                  fore_r=(fore, 0, 0), fore_l=(-10 * cock * (1 - rec), 0, 0))
    jolt = bump(t, 0.38, 0.5)
    f['BackShard'] = {'s': (1 - rip + 1e-3,) * 3, 'r': (0, 0, -25 * jolt)}
    regrow = ramp(t, 1.05, 1.45)
    if t > 0.5:
        f['BackShard'] = {'s': (max(regrow, 1e-3),) * 3}
    held = rip * (1 - (1.0 if t >= THROW_AT else 0.0))
    f['HeldShard'] = {'s': (max(held, 1e-3),) * 3}
    f['ShoulderL']['r'] = (f['ShoulderL']['r'][0], 0, f['ShoulderL']['r'][2] - 10 * jolt)
    legs(f, f['Hips']['t'], (ANKLE[1], ANKLE[2] - 0.12 * cock), (ANKLE[1], ANKLE[2] + 0.1 * hurl * (1 - rec)))
    return f


def stunned(t):
    p = t / 1.6
    s1, c1 = math.sin(TAU * p), math.cos(TAU * p)
    hips_t = (0.07 * s1, -0.1, 0.0)
    f = base_pose(hips=hips_t, hips_r=(0, 0, -3 * s1), torso=(16 + 3 * c1, 4 * s1, 6 * s1),
                  head=(22 + 6 * c1, 10 * math.sin(TAU * p + 0.6), -16 * math.sin(TAU * p + 0.4)), jaw=16 + 6 * c1,
                  arm_r=(10 + 6 * math.sin(TAU * p + 1.0), 0, -4 + 5 * s1), arm_l=(12 + 6 * math.sin(TAU * p + 1.3), 0, 4 + 5 * s1),
                  fore_r=(4, 0, 0), fore_l=(6, 0, 0))
    legs(f, hips_t, (ANKLE[1], ANKLE[2] + 0.06), (ANKLE[1], ANKLE[2] - 0.04))
    return f


LEAP_AT = 0.7


def leap_windup(t):
    """A deep crouch with the arms swung back, then it springs (strike_at 0.7)."""
    c = ramp(t, 0.0, 0.55)
    go = snap(t, 0.55, LEAP_AT)
    hips_t = (0, lerp(-0.36 * c, 0.06, go), lerp(0.05 * c, 0.12, go))
    f = base_pose(hips=hips_t, torso=(lerp(30 * c, 8, go), 0, 0), head=(lerp(-24 * c, -6, go), 0, 0), jaw=10 * c,
                  arm_r=(lerp(42 * c, -60, go), 0, -12 * c), arm_l=(lerp(42 * c, -60, go), 0, 12 * c),
                  fore_r=(-10 * c, 0, 0), fore_l=(-10 * c, 0, 0))
    legs(f, hips_t, (ANKLE[1], ANKLE[2] - 0.08 * c), (ANKLE[1], ANKLE[2] - 0.08 * c), 0, 0)
    return f


def leap_air(t):
    p = t / 0.6
    hips_t = (0, 0, 0)
    f = base_pose(hips=hips_t, torso=(-6 + 2 * math.sin(TAU * p), 0, 0), head=(6, 0, 0), jaw=20,
                  arm_r=(-150 + 6 * math.sin(TAU * p), 0, 22), arm_l=(-150 + 6 * math.sin(TAU * p + 0.4), 0, -22),
                  fore_r=(-30, 0, 0), fore_l=(-30, 0, 0))
    legs(f, hips_t, (ANKLE[1] + 0.42, ANKLE[2] + 0.12), (ANKLE[1] + 0.3, ANKLE[2] - 0.15), 15, -10)
    return f


def land(t):
    """It comes down fists first and absorbs it in a deep crouch."""
    hit = ramp(t, 0.0, 0.08)
    rise = ramp(t, 0.18, 0.6)
    k = hit * (1 - rise)
    hips_t = (0, -0.34 * k, 0.08 * k)
    f = base_pose(hips=hips_t, torso=(34 * k + 3, 0, 0), head=(-24 * k, 0, 0), jaw=12 * k,
                  arm_r=(lerp(-150, -38, hit) * (1 - rise) - 4 * rise, 0, 6 * k),
                  arm_l=(lerp(-150, -38, hit) * (1 - rise) - 4 * rise, 0, -6 * k),
                  fore_r=(-8 * k, 0, 0), fore_l=(-8 * k, 0, 0))
    legs(f, hips_t, STAND, STAND)
    return f


DIE_THUD = 1.55


def die(t):
    """Staggers back from the blow, its knees give, it pitches forward onto its gauntlets and slumps face down.
    The crystals keep their glow until EnemyModel guts it, then it shatters (death_end "shatter")."""
    rec = bump(t, 0.0, 0.5)
    kneel = ramp(t, 0.35, 0.95)
    fall = ease((t - 0.9) / (DIE_THUD - 0.9)) ** 1.6 if t > 0.9 else 0.0
    settle = bump(t, DIE_THUD, DIE_THUD + 0.25)
    # kneeling: hips down onto the heels, then the trunk topples forward from the knees
    hips_t = (0.0, -0.62 * kneel - 0.25 * fall, 0.1 * kneel + 0.5 * fall)
    f = base_pose(hips=hips_t, hips_r=(lerp(0, 58, fall) + 3 * settle, 0, 0),
                  torso=(lerp(-14 * rec + 10 * kneel, 28, fall), 6 * rec, 0),
                  head=(lerp(-18 * rec + 14 * kneel, 18, fall), 12 * kneel, -10 * kneel), jaw=lerp(8 * rec, 26, kneel),
                  arm_r=(lerp(14 * rec + 8 * kneel, -70, fall), 0, -10 * kneel),
                  arm_l=(lerp(14 * rec + 4 * kneel, -62, fall), 0, 14 * kneel),
                  fore_r=(lerp(0, -25, fall), 0, 0), fore_l=(lerp(0, -18, fall), 0, 0))
    # legs fold under it: thighs forward, shins back along the floor, feet flat
    for side, dt in (('R', 0.0), ('L', 4.0)):
        th = -82 * kneel - dt * kneel
        f['Leg' + side] = {'r': (th - 58 * fall, 0, 0)}
        f['Shin' + side] = {'r': (128 * kneel + dt * kneel, 0, 0)}
        f['Foot' + side] = {'r': (-46 * kneel, 0, 0)}
    return f


def die_heavy(t):
    """A finisher or Flawless kill: thrown back off its feet onto its back."""
    k = ramp(t, 0.0, 0.5)
    fall = ease((t - 0.25) / 0.75) ** 1.5 if t > 0.25 else 0.0
    settle = bump(t, 1.0, 1.25)
    hips_t = (0.0, -0.95 * fall, -0.55 * fall)
    f = base_pose(hips=hips_t, hips_r=(lerp(-10 * k, -78, fall) - 3 * settle, 0, 4 * fall),
                  torso=(lerp(-18 * k, -12, fall), 8 * k, 0), head=(lerp(-30 * k, -8, fall), 14 * fall, 0),
                  jaw=28 * k, arm_r=(lerp(-40 * k, -120, fall), 0, -40 * fall), arm_l=(lerp(-40 * k, -105, fall), 0, 44 * fall),
                  fore_r=(-20 * k, 0, 0), fore_l=(-26 * k, 0, 0))
    for side, d in (('R', 0.0), ('L', 1.0)):
        f['Leg' + side] = {'r': (lerp(0, -50 - 10 * d, fall), 0, 0)}
        f['Shin' + side] = {'r': (lerp(0, 30 + 20 * d, fall), 0, 0)}
        f['Foot' + side] = {'r': (lerp(0, 25, fall), 0, 0)}
    return f


_ROOT = None
_MESH_PTS = {}


def _root():
    global _ROOT
    if _ROOT is None:
        _ROOT = build()
        for nd in walk_nodes(_ROOT):
            if nd.mesh is not None:
                pts = np.concatenate([np.asarray(g[0]) for g in nd.mesh.groups.values()])
                _MESH_PTS[nd.name] = np.c_[pts, np.ones(len(pts))]
    return _ROOT


def _low(frame, names=None):
    W = fk(_root(), frame)
    return min((_MESH_PTS[n] @ W[n].T)[:, 1].min() for n in _MESH_PTS if names is None or n in names)


def fists_clear(fn, floor=0.03):
    """No gauntlet through the floor: swing that arm further forward (out in front) until it clears."""
    def g(t):
        f = fn(t)
        for s in 'RL':
            for _ in range(30):
                if _low(f, {'Fore' + s}) >= floor:
                    break
                r = f['Shoulder' + s]['r']
                f['Shoulder' + s] = {**f['Shoulder' + s], 'r': (r[0] - 2.5, r[1], r[2])}
        return f
    return g


def grounded(fn, from_t):
    """A body on the floor: lifted so nothing goes through it, and from `from_t` on brought down onto it."""
    def g(t):
        f = fn(t)
        low = _low(f)
        lift = -low if (low < 0 or t >= from_t) else 0.0
        h = f['Hips']['t']
        f['Hips'] = {**f['Hips'], 't': (h[0], h[1] + lift, h[2])}
        return f
    return g


CLIPS = [('idle', 3.0, idle), ('walk', WALK_T, walk), ('charge', CHARGE_T, charge), ('charge_windup', 1.1, charge_windup),
         ('slam', 1.7, slam), ('throw', 1.5, throw), ('stunned', 1.6, stunned), ('leap_windup', 0.8, leap_windup),
         ('leap_air', 0.6, leap_air), ('land', 0.6, land), ('die', 2.2, die), ('die_heavy', 1.6, die_heavy)]
CLIPS = [(n, ln, grounded(fists_clear(fn), DIE_THUD if n == 'die' else 1.0) if n.startswith('die') else fists_clear(fn))
         for n, ln, fn in CLIPS]


# ===================================================================== forward kinematics (for checks)
def fk(root, frame):
    out = {}

    def go(nd, parent):
        o = frame.get(nd.name, {})
        t = nd.t + np.asarray(o.get('t', (0, 0, 0)), float)
        q = quat_mul(nd.r, quat(*o.get('r', (0, 0, 0))))
        s = nd.s * np.asarray(o.get('s', (1, 1, 1)), float)
        w = parent @ trs_matrix(t, q, s)
        out[nd.name] = w
        for c in nd.children:
            go(c, w)
    go(root, np.eye(4))
    return out


def lowest(root, frame, names):
    """The lowest point (y) of the named parts' meshes in this frame."""
    W = fk(root, frame)
    low = 9.0
    for nd in walk_nodes(root):
        if nd.name in names and nd.mesh is not None:
            pts = np.concatenate([np.asarray(g[0]) for g in nd.mesh.groups.values()])
            p = (np.c_[pts, np.ones(len(pts))] @ W[nd.name].T)[:, :3]
            low = min(low, p[:, 1].min())
    return low


def walk_nodes(nd):
    yield nd
    for c in nd.children:
        yield from walk_nodes(c)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root = build()
    anims = [Anim(n, ln, fn) for n, ln, fn in CLIPS]
    path = os.path.join(out, 'opalbuster.glb')
    J = write_glb(path, root, anims)
    tris = sum(len(g[0]) // 3 for nd in walk_nodes(root) if nd.mesh for g in nd.mesh.groups.values())
    print(f'opalbuster.glb  nodes={len(J["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  '
          f'anims={[a.name for a in anims]}')
    if '--check' in sys.argv:
        feet = {'FootR', 'FootL'}
        fists = {'ForeR', 'ForeL'}
        for n, ln, fn in CLIPS:
            lows = [(round(t, 2), round(lowest(root, fn(t), feet), 3), round(lowest(root, fn(t), fists), 3))
                    for t in np.linspace(0, ln, 7)]
            print(n, lows)


if __name__ == '__main__':
    main()
