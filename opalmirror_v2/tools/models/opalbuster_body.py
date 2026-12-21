"""The Opalbuster's sculpted body: one skin that bends, from the neck to the toes (the head is `opalbuster_head`).

Drayton, Dec 21 2026: "can you give the 3d model a redesign now that you have the extra tool too?" The body before this
was the drawing cut into 12 rigid balloons; this one is sculpted the way the Sculpt Models skill says to: big masses
first (a gorilla's shoulders, knuckle arms and bowed legs under a bison's hump), merged into one volume, then muscles where they work, then
plates of stone laid over the parts that take the blows, and nothing between them, so the eye has somewhere to rest.

Everything is a signed-distance part in model metres (x to the model's left, y up, z forward), smooth-unioned on a
voxel grid and skinned with marching cubes (`sculpt`). Each part belongs to a bone; a vertex follows the bones whose
parts it lies nearest (`weights`), so elbows, knees and the waist bend. The mesh is then thinned and unwrapped in bpy,
and its paint is baked a texel at a time (`paint`) from the sculpt itself: hollows dark, ridges and upward planes lit,
the plates paler than the flesh, in the head's own plum ramp.
"""
import math

import numpy as np

from glb_kit import Mesh
from opalbuster_head import PLUM, rotx, roty, rotz
from sculpt_kit import VOX, Sculpt, finish, roughen, weights

BONES = ['Hips', 'Torso', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL', 'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL']


def masses(s):
    """The big shapes: what reads in silhouette."""
    # ---- trunk: it leans to its left (+x) and hunches forward over a narrow waist
    s.blob('Hips', (-0.12, 1.56, -0.05), (0.36, 0.2, 0.24), rotz(-6))
    s.limb('Torso', [(-0.09, 1.66, 0.02, 0.25), (0.0, 1.9, 0.05, 0.28)], 0.1)
    s.blob('Torso', (0.25, 2.18, 0.08), (0.56, 0.4, 0.39), rotz(-24), 0.1)
    s.blob('Torso', (0.34, 2.55, -0.1), (0.52, 0.38, 0.42), rotz(6) @ rotx(-18), 0.12)                          # the hump
    s.blob('Torso', (0.42, 2.74, -0.02), (0.3, 0.22, 0.28), rotx(-15), 0.12)
    s.limb('Torso', [(0.42, 2.44, 0.05, 0.31), (0.48, 2.3, 0.3, 0.29), (0.495, 2.17, 0.5, 0.275)], 0.1)      # the neck
    s.limb('Torso', [(0.35, 2.62, 0.02, 0.2), (-0.2, 2.48, 0.08, 0.19)], 0.08)                                  # yoke
    s.limb('Torso', [(0.45, 2.55, 0.02, 0.2), (0.86, 2.38, 0.08, 0.17)], 0.08)
    # ---- arms: long, the reach of a knuckle-walker, thin above and swelling into the clubs
    s.blob('ShoulderR', (-0.4, 2.36, 0.17), (0.38, 0.29, 0.33), rotz(42), 0.07)
    s.limb('ShoulderR', [(-0.42, 2.3, 0.2, 0.2), (-0.76, 1.9, 0.33, 0.145)])
    s.blob('ShoulderL', (0.95, 2.27, 0.18), (0.29, 0.34, 0.32), rotz(-14), 0.07)
    s.limb('ShoulderL', [(0.97, 2.22, 0.2, 0.2), (1.01, 1.6, 0.33, 0.14)])
    s.limb('ForeR', [(-0.77, 1.89, 0.34, 0.15), (-0.97, 1.55, 0.37, 0.2), (-1.09, 1.1, 0.4, 0.17), (-1.12, 0.8, 0.42, 0.2)])
    s.limb('ForeL', [(1.01, 1.6, 0.34, 0.145), (1.1, 1.3, 0.37, 0.19), (1.2, 0.95, 0.4, 0.17), (1.25, 0.75, 0.42, 0.2)])
    # ---- legs: short and bowed under the weight
    s.limb('LegR', [(-0.36, 1.52, 0.0, 0.25), (-0.5, 1.06, 0.1, 0.17)])
    s.limb('ShinR', [(-0.52, 1.01, 0.1, 0.16), (-0.53, 0.7, 0.03, 0.13), (-0.5, 0.3, 0.0, 0.115)])
    s.limb('LegL', [(0.13, 1.52, 0.0, 0.25), (0.55, 0.98, 0.1, 0.17)])
    s.limb('ShinL', [(0.585, 0.92, 0.1, 0.16), (0.54, 0.65, 0.03, 0.13), (0.39, 0.3, 0.0, 0.115)])
    for b, x, turn in (('FootR', -0.5, 9), ('FootL', 0.4, -22)):
        R = roty(-turn)
        at = lambda p: tuple(np.array((x, 0, 0)) + R @ np.array(p, float))
        s.limb(b, [(*at((0, 0.28, 0.0)), 0.125), (*at((0, 0.13, 0.2)), 0.15)], 0.05)
        s.blob(b, at((0, 0.1, -0.12)), (0.14, 0.13, 0.15), R, 0.05)                       # heel
        s.blob(b, at((0, 0.1, 0.2)), (0.24, 0.12, 0.2), R, 0.05)
        for i, (tx, tz, r) in enumerate(((-0.19, 0.33, 0.085), (0.0, 0.41, 0.1), (0.19, 0.34, 0.095))):
            s.blob(b, at((tx, 0.085, tz)), (r, 0.09, r * 1.35), R @ roty(tx * 90), 0.025)
            out = np.array((tx * 0.5, 0, 1.0)) / math.hypot(tx * 0.5, 1.0)
            q = np.array((tx, 0, tz)) + out * r * 0.9
            s.claw(b, [(*at(q + (0, 0.1, 0)), r * 0.62), (*at(q + out * 0.09 + (0, 0.07, 0)), r * 0.42),
                       (*at(q + out * 0.17 + (0, 0.025, 0)), 0.012)])


def muscles(s):
    """The second reading: what the brute works with."""
    # pectorals, lats, the arch of the ribs, belly
    s.blob('Torso', (0.02, 2.24, 0.36), (0.27, 0.19, 0.15), rotz(-22), 0.03)
    s.blob('Torso', (0.6, 2.08, 0.32), (0.25, 0.19, 0.15), rotz(-16), 0.03)
    s.limb('Torso', [(-0.22, 2.32, -0.12, 0.19), (-0.24, 1.86, -0.08, 0.09)], 0.04)
    s.limb('Torso', [(0.72, 2.24, -0.12, 0.2), (0.24, 1.8, -0.1, 0.09)], 0.04)
    for i in range(3):                                                                  # belly, three rows
        y = 1.62 + 0.15 * i
        cx = -0.1 + 0.3 * (y - 1.6)
        for sd in (-1, 1):
            s.blob('Torso' if i else 'Hips', (cx + sd * 0.095, y, 0.235 + 0.025 * i), (0.1, 0.075, 0.07), rotz(-12), 0.018)
    for sd, x0 in ((-1, -0.3), (1, 0.2)):
        for i in range(3):                                                              # ribs' teeth down the flank
            y = 1.86 + 0.12 * i
            s.limb('Torso', [(x0 + (0.1 if sd > 0 else 0.0) * i + 0.02, y, 0.18, 0.055),
                             (x0 + (0.1 if sd > 0 else 0.0) * i + 0.1 * -sd, y - 0.07, 0.28, 0.035)], 0.02)
    # the back: two ropes either side of the spine, shoulder blades
    for sd in (-1, 1):
        s.limb('Torso', [(-0.1 + sd * 0.1, 1.6, -0.19, 0.08), (0.02 + sd * 0.12, 1.95, -0.24, 0.1),
                         (0.2 + sd * 0.15, 2.3, -0.4, 0.11)], 0.03)
    s.blob('Torso', (-0.1, 2.42, -0.36), (0.24, 0.2, 0.14), rotz(30), 0.03)
    s.blob('Torso', (0.68, 2.4, -0.36), (0.24, 0.2, 0.14), rotz(-24), 0.03)
    for x, b in ((-0.33, 'LegR'), (0.1, 'LegL')):
        s.blob(b, (x, 1.5, -0.17), (0.22, 0.23, 0.15), k=0.08)
    # cords of the neck
    s.limb('Torso', [(0.2, 2.5, 0.2, 0.08), (0.36, 2.26, 0.5, 0.06)], 0.03)
    s.limb('Torso', [(0.74, 2.44, 0.2, 0.08), (0.63, 2.24, 0.5, 0.06)], 0.03)
    # arms: biceps in front, triceps behind, a bony elbow; forearm cords
    s.blob('ShoulderR', (-0.55, 2.16, 0.36), (0.12, 0.22, 0.11), rotz(-38), 0.025)
    s.blob('ShoulderR', (-0.62, 2.14, 0.14), (0.13, 0.25, 0.12), rotz(-36), 0.025)
    s.blob('ShoulderL', (0.95, 1.98, 0.36), (0.12, 0.23, 0.11), rotz(4), 0.025)
    s.blob('ShoulderL', (1.05, 1.98, 0.15), (0.13, 0.26, 0.12), rotz(2), 0.025)
    s.blob('ForeR', (-0.81, 1.88, 0.23), (0.09, 0.1, 0.1), k=0.025)
    s.blob('ForeL', (1.04, 1.6, 0.22), (0.09, 0.1, 0.1), k=0.025)
    s.limb('ForeR', [(-0.72, 1.86, 0.4, 0.07), (-0.87, 1.55, 0.48, 0.1), (-1.02, 1.25, 0.48, 0.05)], 0.025)
    s.limb('ForeL', [(0.95, 1.6, 0.4, 0.07), (1.0, 1.33, 0.48, 0.1), (1.12, 1.05, 0.48, 0.05)], 0.025)
    # legs: the outer thigh swells, the calf hangs behind, a tendon to the heel
    s.blob('LegR', (-0.58, 1.33, 0.07), (0.13, 0.25, 0.16), rotz(-14), 0.03)
    s.blob('LegR', (-0.39, 1.27, 0.15), (0.12, 0.22, 0.11), rotz(-12), 0.03)
    s.blob('LegL', (0.46, 1.32, 0.05), (0.14, 0.27, 0.16), rotz(34), 0.03)
    s.blob('LegL', (0.3, 1.2, 0.15), (0.12, 0.22, 0.11), rotz(36), 0.03)
    s.blob('ShinR', (-0.56, 0.74, -0.08), (0.12, 0.2, 0.11), rotz(-4), 0.03)
    s.blob('ShinR', (-0.46, 0.76, -0.07), (0.09, 0.19, 0.1), rotz(-4), 0.03)
    s.blob('ShinL', (0.6, 0.68, -0.08), (0.12, 0.2, 0.11), rotz(-14), 0.03)
    s.blob('ShinL', (0.49, 0.7, -0.07), (0.09, 0.19, 0.1), rotz(-14), 0.03)
    s.limb('ShinR', [(-0.51, 0.6, -0.12, 0.05), (-0.5, 0.2, -0.13, 0.045)], 0.03)
    s.limb('ShinL', [(0.53, 0.55, -0.12, 0.05), (0.39, 0.2, -0.13, 0.045)], 0.03)


def clubs(s):
    """The fists: the hand is long gone inside a boulder of crystal rubble."""
    rng = np.random.default_rng(4)
    for b, path, fist in (('ForeR', [(-1.0, 1.5, 0.38), (-1.09, 1.12, 0.4), (-1.12, 0.8, 0.42)], (-1.12, 0.68, 0.43)),
                          ('ForeL', [(1.13, 1.22, 0.38), (1.2, 0.95, 0.4), (1.25, 0.8, 0.42)], (1.26, 0.67, 0.43))):
        s.rock_blob(b, fist, (0.3, 0.26, 0.31), int(rng.integers(999)), 0.015, 15)
        path = np.array(path)
        for i in range(15):                                                 # rubble creeping up the forearm, thinning out
            t = (i / 14) ** 0.8
            j = min(int(t * 2), 1); u = t * 2 - j
            c = path[2 - j] * (1 - u) + path[1 - j] * u
            a = i * 2.4 + rng.uniform(-0.3, 0.3)
            r = 0.16 - 0.075 * t
            c = c + np.array([math.cos(a), 0.0, math.sin(a)]) * (0.14 + 0.02 * (1 - t))
            s.rock_blob(b, c, (r, r * rng.uniform(1.0, 1.5), r), int(rng.integers(999)), 0.012, 11)


PLATES = [  # bone, where the ray starts, its direction, half-sizes (across, up), thickness, seed, sides
    # down the spine like a bison in armour, each laid over the one below it
    ('Hips', (-0.1, 1.58, -1.5), (0, 0, 1), (0.3, 0.15), 0.05, 13, 6),
    ('Torso', (0.02, 1.85, -1.5), (0, -0.1, 1.2), (0.22, 0.15), 0.055, 12, 5),
    ('Torso', (0.14, 2.12, -1.5), (0, -0.15, 1.2), (0.27, 0.17), 0.06, 11, 6),
    ('Torso', (0.3, 2.5, -1.5), (0, -0.2, 1.2), (0.36, 0.24), 0.07, 10, 6),
    ('Torso', (0.02, 3.2, 1.3), (0.02, -0.85, -1.15), (0.29, 0.21), 0.08, 3, 6),        # the drawing's great plate
    ('Torso', (0.4, 3.6, 0.45), (0.0, -1, -0.45), (0.31, 0.24), 0.06, 14, 6),            # the crest of the hump
    ('ShoulderR', (-1.3, 3.0, 0.75), (0.9, -0.75, -0.5), (0.3, 0.29), 0.085, 5, 6),
    ('ShoulderR', (-1.4, 2.6, 0.95), (0.85, -0.55, -0.75), (0.15, 0.12), 0.055, 6, 5),
    ('ShoulderR', (-1.4, 2.35, 1.0), (0.85, -0.35, -0.8), (0.1, 0.16), 0.045, 7, 5),
    ('ShoulderL', (1.7, 2.95, 1.0), (-0.7, -0.7, -0.8), (0.32, 0.3), 0.085, 8, 6),
    ('ShoulderL', (1.9, 2.0, 0.8), (-0.9, -0.1, -0.6), (0.14, 0.14), 0.055, 9, 5),
    ('ForeR', (-1.5, 1.75, 1.0), (0.6, -0.1, -0.75), (0.15, 0.19), 0.05, 25, 6),
    ('ForeL', (1.6, 1.5, 1.0), (-0.6, -0.1, -0.75), (0.15, 0.2), 0.05, 26, 5),
    ('LegR', (-1.2, 1.7, -0.9), (0.8, -0.15, 0.8), (0.17, 0.2), 0.05, 23, 6),             # the haunches
    ('LegL', (0.95, 1.7, -0.9), (-0.8, -0.15, 0.8), (0.17, 0.2), 0.05, 24, 6),
    ('LegL', (1.3, 1.6, 0.6), (-0.8, -0.3, -0.5), (0.17, 0.24), 0.055, 15, 6),
    ('LegR', (-1.2, 1.55, 0.8), (0.65, -0.25, -0.7), (0.17, 0.2), 0.055, 16, 6),
    ('ShinR', (-0.53, 1.08, 1.0), (0, -0.05, -1), (0.15, 0.13), 0.07, 17, 6),
    ('ShinL', (0.62, 0.98, 1.0), (-0.03, -0.05, -1), (0.15, 0.13), 0.07, 18, 6),
    ('ShinR', (-0.54, 0.68, 1.0), (0, 0, -1), (0.12, 0.2), 0.045, 19, 5),
    ('ShinL', (0.56, 0.62, 1.0), (0, 0, -1), (0.12, 0.19), 0.045, 20, 5),
    ('FootR', (-0.5, 0.7, 0.8), (0, -0.75, -0.8), (0.17, 0.12), 0.045, 21, 6),
    ('FootL', (0.5, 0.7, 0.8), (-0.05, -0.75, -0.8), (0.17, 0.12), 0.045, 22, 6),
]


def plates(s):
    for bone, a, d, size, thick, seed, sides in PLATES:
        p, n = s.hit(a, d, bone=bone)
        if p is not None:
            s.slab(bone, p, n, size, thick, seed, sides)


# ===================================================================== the skin's relief (Drayton, Dec 21 2026: "he is a
# little too smooth now and should have some more texture"). Three sizes, each fainter than the one above, with calm
# patches between: what is big enough is cut into the sculpt, and all of it is painted.
FOLDS = [  # creases across the way a joint squeezes: where, along which way the limb runs, how far they reach, spacing
    ((-0.05, 1.78, 0.1), (0.15, 1, 0), 0.2, 0.062), ((0.47, 2.32, 0.3), (0, -0.5, 1), 0.2, 0.065),
    ((-0.77, 1.89, 0.36), (-0.55, -1, 0.1), 0.17, 0.05), ((1.01, 1.6, 0.36), (0.2, -1, 0.1), 0.17, 0.05),
    ((-0.52, 1.02, -0.02), (0, 1, 0), 0.14, 0.05), ((0.58, 0.94, -0.02), (0.3, 1, 0), 0.14, 0.05),
    ((-0.5, 0.29, 0.04), (0, 1, -0.4), 0.12, 0.042), ((0.39, 0.29, 0.04), (0, 1, -0.4), 0.12, 0.042),
    ((-0.12, 2.2, 0.3), (1, 0.6, 0), 0.14, 0.055), ((0.8, 2.1, 0.3), (1, -0.4, 0), 0.14, 0.055)]
def sculpt(level=3):
    """level 1: masses only (the silhouette), 2: with muscles, 3: with clubs and plates."""
    s = Sculpt(bones=BONES)
    masses(s)
    if level >= 2:
        muscles(s)
    clubs(s)
    if level >= 3:
        plates(s)
        roughen(s, FOLDS)
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.002)[None, :, None].astype(np.float32))            # the soles are flat
    return s


# ===================================================================== the mesh and its paint
TRIS = 26000
DENSITY = 72                    # texels a metre
ROCK = [(16, 7, 18), (30, 12, 30), (46, 18, 42), (66, 26, 56), (92, 38, 72), (122, 56, 92), (154, 84, 118)]

HORN = [(34, 24, 34), (58, 44, 56), (88, 70, 82), (124, 102, 112), (160, 138, 142)]
GUM = [(10, 4, 8), (24, 8, 16), (48, 14, 28), (78, 26, 44), (108, 42, 62)]
RAMPS = dict(skin=PLUM, rock=ROCK, horn=HORN, gum=GUM)


def body(order, outline):
    """(the skinned body's Mesh, the sculpt, {bone: the points that follow it}). `order`: the skin's joint names."""
    s = sculpt()
    m, v, f = finish(s, 'Body', TRIS, DENSITY, outline, ramps=RAMPS, folds=FOLDS)
    J, W, full = weights(s, v, f, order)
    from scipy.spatial import cKDTree
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        return J[i], W[i]
    m.binder = binder
    lead = np.asarray(BONES)[full.argmax(1)]
    return m, s, {b: v[lead == b] for b in BONES}


# ===================================================================== crystals
SPIKES = ((4, (0.085, 0.11), (0.32, 0.42), 0.24), (9, (0.05, 0.075), (0.2, 0.3), 0.13), (16, (0.025, 0.04), (0.1, 0.18), 0.07))
#         how many, radius, length, how far from the next: a few great points, some middling, a scatter of splinters
RIDGE = [  # where a ray meets the back, which way the crystal points, radius, length: a crest that dwindles down the spine
    ((0.66, 3.3, -0.35), (0.25, 1, -0.45), 0.12, 0.62), ((0.5, 3.3, -0.42), (-0.05, 1, -0.7), 0.1, 0.5),
    ((0.8, 3.3, -0.2), (0.6, 1, -0.3), 0.08, 0.4), ((0.3, 3.3, -0.44), (-0.2, 0.9, -0.9), 0.08, 0.36),
    ((0.34, 2.31, -2), (0.1, 0.55, -1), 0.075, 0.32), ((0.2, 1.98, -2), (0.1, 0.45, -1), 0.06, 0.24),
    ((0.06, 1.72, -2), (0, 0.4, -1), 0.045, 0.17),
    ((-0.14, 3.3, -0.12), (-0.5, 1, -0.5), 0.06, 0.28), ((-0.02, 3.3, -0.2), (-0.2, 1, -0.7), 0.045, 0.2)]


def club_crystals(s, pts, mats, bone, origin, outline, rng):
    """Crystals bursting out of a club's rubble, biggest round the fist."""
    from opalbuster_head import prism
    rock = s.sample(s.rock.astype(np.float32), pts) > 0.4
    pts = pts[rock]
    n = s.normal(pts, 0.03)
    fist = (pts[:, 1].max() - pts[:, 1]) / np.ptp(pts[:, 1])
    m = Mesh('ClubCrystals' + bone[-1], outline)
    placed = []
    for count, rr, ll, gap in SPIKES:
        w = np.clip(fist, 0.02, 1) ** (2.2 if rr[0] > 0.08 else 1.1)
        w = w * np.where(n[:, 1] > -0.75, 1, 1e-4)                        # not under the fist, where it stands on the floor
        got = 0
        for i in rng.choice(len(pts), min(len(pts), 900), replace=False, p=w / w.sum()):
            if any(np.linalg.norm(pts[i] - q) < g for q, g in placed) or got >= count:
                continue
            placed.append((pts[i], gap)); got += 1
            d = n[i] + rng.normal(0, 0.25, 3) + np.array((0, 0.05, 0.15))
            d /= np.linalg.norm(d)
            r, ln = rng.uniform(*rr), rng.uniform(*ll)
            prism(m, mats, pts[i] - origin - d * r * 0.8, d, r, ln * 0.72, ln * 0.28, rng)
    return m


def ridge_crystals(s, mats, origin, outline):
    """The crest of crystal down the back, set into the skin (Torso space)."""
    from opalbuster_head import cluster
    spots = []
    for a, d, r, ln in RIDGE:
        ray = (0, -1, 0) if a[1] > 3 else (0, 0, 1)
        p, _ = s.hit(a, ray)
        if p is not None:
            spots.append((p - origin - np.array(d) / np.linalg.norm(d) * r * 0.6, d, r, ln))
    m = Mesh('BackShard', outline)
    cluster(m, mats, spots, 23)
    return m

