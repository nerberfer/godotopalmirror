"""The Opalbuster's sculpted body: one skin that bends, from the neck to the toes (the head is `opalbuster_head`).

Drayton, Dec 21 2026: "can you give the 3d model a redesign now that you have the extra tool too?" The body before this
was the drawing cut into 12 rigid balloons; this one is sculpted the way the Sculpt Models skill says to: big masses
first (a gorilla's shoulders, knuckle arms and bowed legs under a bison's hump), merged into one volume, then muscles where they work, then
plates of stone laid over the parts that take the blows, and nothing between them, so the eye has somewhere to rest.

Everything is a signed-distance part in model metres (x to the model's left, y up, z forward), smooth-unioned on a
voxel grid and skinned with marching cubes (`sculpt`). Each part belongs to a bone; a vertex follows the bones whose
parts it lies nearest (`weights`), so elbows, knees and the waist bend. The mesh is then thinned and unwrapped in bpy,
and its paint is baked a texel at a time (`paint`) from the sculpt itself: hollows dark, ridges and upward planes lit,
the plates dark violet stone over plum hide.
"""
import math

import numpy as np

from glb_kit import Mesh
import amethyst_kit
import sculpt_kit
from opalbuster_head import cluster, rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen, weights

BONES = ['Hips', 'Torso', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL', 'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL']


def masses(s):
    """The big shapes: what reads in silhouette."""
    # ---- trunk: it leans to its left (+x) and hunches forward over a narrow waist
    s.blob('Hips', (-0.12, 1.56, -0.05), (0.38, 0.2, 0.27), rotz(-6))
    s.limb('Torso', [(-0.09, 1.66, 0.02, 0.25), (0.0, 1.9, 0.05, 0.28)], 0.1)
    s.blob('Torso', (0.25, 2.18, 0.08), (0.64, 0.42, 0.42), rotz(-24), 0.1)
    s.blob('Torso', (0.34, 2.55, -0.1), (0.62, 0.42, 0.46), rotz(6) @ rotx(-18), 0.12)                          # the hump
    s.blob('Torso', (0.42, 2.74, -0.02), (0.3, 0.22, 0.28), rotx(-15), 0.12)
    s.limb('Torso', [(0.42, 2.44, 0.05, 0.31), (0.48, 2.3, 0.3, 0.29), (0.495, 2.17, 0.5, 0.275)], 0.1)      # the neck
    s.limb('Torso', [(0.35, 2.62, 0.02, 0.2), (-0.2, 2.48, 0.08, 0.19)], 0.08)                                  # yoke
    s.limb('Torso', [(0.45, 2.55, 0.02, 0.2), (0.86, 2.38, 0.08, 0.17)], 0.08)
    # ---- arms: long, the reach of a knuckle-walker, thin above and swelling into the clubs
    s.blob('ShoulderR', (-0.4, 2.36, 0.17), (0.43, 0.32, 0.36), rotz(42), 0.07)
    s.limb('ShoulderR', [(-0.42, 2.3, 0.2, 0.25), (-0.76, 1.9, 0.33, 0.165)])
    s.blob('ShoulderL', (0.95, 2.27, 0.18), (0.34, 0.37, 0.36), rotz(-14), 0.07)
    s.limb('ShoulderL', [(0.97, 2.22, 0.2, 0.25), (1.01, 1.6, 0.33, 0.16)])
    s.limb('ForeR', [(-0.77, 1.89, 0.34, 0.165), (-0.97, 1.55, 0.37, 0.235), (-1.09, 1.1, 0.4, 0.2), (-1.12, 0.8, 0.42, 0.2)])
    s.limb('ForeL', [(1.01, 1.6, 0.34, 0.16), (1.1, 1.3, 0.37, 0.225), (1.2, 0.95, 0.4, 0.2), (1.25, 0.75, 0.42, 0.2)])
    # ---- legs: short and bowed under the weight
    s.limb('LegR', [(-0.36, 1.52, 0.0, 0.28), (-0.5, 1.06, 0.1, 0.18)])
    s.limb('ShinR', [(-0.52, 1.01, 0.1, 0.16), (-0.53, 0.7, 0.03, 0.13), (-0.5, 0.3, 0.0, 0.115)])
    s.limb('LegL', [(0.13, 1.52, 0.0, 0.28), (0.55, 0.98, 0.1, 0.18)])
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
            s.claw(b, [(*at(q + (0, 0.1, 0)), r * 0.62), (*at(q + out * 0.13 + (0, 0.09, 0)), r * 0.42),
                       (*at(q + out * 0.28 + (0, 0.025, 0)), 0.012)])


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
            s.blob('Torso' if i else 'Hips', (cx + sd * 0.095, y, 0.235 + 0.025 * i), (0.12, 0.08, 0.05), rotz(-12), 0.03)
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
    s.limb('Torso', [(0.16, 1.98, 0.34, 0.035), (0.32, 2.4, 0.42, 0.045)], 0.02)                       # the breastbone
    for i in range(9):                                                                                 # the spine, through the hide
        t = i / 8
        p, n = s.hit((-0.1 + 0.42 * t, 1.6 + 0.85 * t, -1.6), (0, 0, 1), 2)
        if p is not None:
            s.claw('Torso', [(*(p - n * 0.02), 0.06), (*(p + n * 0.07), 0.04), (*(p + n * 0.18 + (0, 0.05, 0)), 0.01)])


def clubs(s):
    """The fists: the hand is long gone inside a boulder of crystal rubble."""
    rng = np.random.default_rng(4)
    for b, path, fist in (('ForeR', [(-1.0, 1.5, 0.38), (-1.09, 1.12, 0.4), (-1.12, 0.8, 0.42)], (-1.12, 0.68, 0.43)),
                          ('ForeL', [(1.13, 1.22, 0.38), (1.2, 0.95, 0.4), (1.25, 0.8, 0.42)], (1.26, 0.67, 0.43))):
        s.rock_blob(b, fist, (0.32, 0.28, 0.33), int(rng.integers(999)), 0.015, 15)
        path = np.array(path)
        for i in range(10):                                                 # rubble creeping up the forearm, thinning out
            t = (i / 9) ** 0.8
            j = min(int(t * 2), 1); u = t * 2 - j
            c = path[2 - j] * (1 - u) + path[1 - j] * u
            a = i * 2.4 + rng.uniform(-0.3, 0.3)
            r = 0.18 - 0.08 * t
            c = c + np.array([math.cos(a), 0.0, math.sin(a)]) * (0.14 + 0.02 * (1 - t))
            s.rock_blob(b, c, (r, r * rng.uniform(1.0, 1.5), r), int(rng.integers(999)), 0.012, 11)


STONE_CELL = 0.42               # metres across a facet of its stone: broad and calm, so the crystals lead the eye
PLATES = [  # bone, centre, half-sizes, turn (degrees: x, z), seed: broken slabs that stand off the shoulders and back
    ('ShoulderR', (-0.5, 2.52, 0.08), (0.2, 0.4, 0.3), (0, 38), 3),
    ('ShoulderR', (-0.72, 2.36, 0.16), (0.12, 0.33, 0.24), (10, 58), 4),
    ('ShoulderR', (-0.36, 2.6, 0.25), (0.14, 0.3, 0.12), (-20, 14), 5),
    ('ShoulderL', (1.02, 2.46, 0.08), (0.22, 0.42, 0.3), (0, -30), 6),
    ('ShoulderL', (1.22, 2.24, 0.16), (0.12, 0.36, 0.25), (-10, -46), 7),
    ('ShoulderL', (0.86, 2.56, 0.27), (0.14, 0.32, 0.12), (-18, -8), 8),
    ('Torso', (0.4, 2.86, -0.12), (0.34, 0.2, 0.3), (-20, 6), 9),
    ('Torso', (0.1, 2.68, 0.0), (0.24, 0.17, 0.3), (-10, 24), 10),
    ('Torso', (0.68, 2.72, -0.02), (0.22, 0.17, 0.28), (-10, -22), 11),
    ('Torso', (0.26, 2.5, -0.42), (0.34, 0.28, 0.14), (-24, 8), 12),
    ('ShinR', (-0.53, 0.98, 0.2), (0.13, 0.22, 0.09), (-8, 4), 13),
    ('ShinL', (0.6, 0.9, 0.2), (0.13, 0.22, 0.09), (-8, -6), 14),
]


def plates(s):
    for bone, c, size, (rx, rz), seed in PLATES:
        old, was = s.acc.copy(), s.rock.copy()
        s.rock_blob(bone, c, np.array(size) * 1.22 + 0.02, 70 + seed, 0.008, 9, rot=rotz(rz) @ rotx(rx))
        new = s.rock & (~was | (s.acc > old + 0.002))              # painted as plate, not as the fists' rubble
        s.plate[new] = 20 + seed * 9
        s.rock[new] = False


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
    s.stone_cell = STONE_CELL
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
HIDE = [(6, 3, 7), (13, 7, 13), (23, 13, 21), (35, 21, 30), (50, 32, 41), (67, 46, 54), (88, 64, 70), (112, 86, 88)]
STONE = [(5, 4, 9), (11, 8, 18), (19, 14, 29), (29, 22, 42), (42, 33, 57), (59, 48, 76), (80, 68, 98), (106, 93, 122)]
#       dark amethyst over plum hide, like the Geodeback's. Never grey: that is the Bulwark trait's iron
ROCK = [(9, 7, 14), (16, 13, 24), (26, 21, 37), (39, 32, 53), (56, 46, 72), (78, 65, 95), (104, 88, 120)]

HORN = [(34, 24, 34), (58, 44, 56), (88, 70, 82), (124, 102, 112), (160, 138, 142)]
GUM = [(10, 4, 8), (24, 8, 16), (48, 14, 28), (78, 26, 44), (108, 42, 62)]
RAW = [(8, 2, 3), (18, 4, 5), (34, 7, 8), (54, 11, 12), (76, 19, 17), (98, 34, 28)]                        # torn open
BONE = [(34, 27, 22), (62, 51, 41), (94, 79, 62), (128, 110, 86), (160, 142, 112), (188, 171, 138)]
RAMPS = dict(skin=HIDE, stone=STONE, rock=ROCK, horn=HORN, gum=GUM, raw=RAW, bone=BONE)


def on_stone(s, p):
    """Which of the points `p` are on a plate."""
    i = np.clip(np.round((p - s.lo) / s.vox).astype(int), 0, s.n - 1)
    return s.plate[i[:, 0], i[:, 1], i[:, 2]] > 0


def zones(s):
    """What each point of the skin is painted as, later entries over earlier: wounds down to the bone, stone, its worn edges."""
    noise = sculpt_kit._smooth_noise

    def fn(p, n):
        stone = on_stone(s, p - n * 0.6 * s.vox)
        torn = noise(p, 0.34, 77) + 0.35 * noise(p, 0.07, 78)
        worn = noise(p, 0.06, 41) + 0.5 * noise(p, 0.02, 42) > 1.7
        return [('raw', ~stone & (torn > 1.5)), ('bone', ~stone & (torn > 2.05)), ('stone', stone), ('rock', stone & worn)]
    return fn


def body(order, outline):
    """(the skinned body's Mesh, the sculpt, {bone: the points that follow it}). `order`: the skin's joint names."""
    s = sculpt()
    m, v, f = finish(s, 'Body', TRIS, DENSITY, outline, ramps=RAMPS, folds=FOLDS,
                     zones=zones(s))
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
# Each one stands where a ray from outside meets the skin: (direction out of the body, radius, length). A few great points and
# lesser ones at their feet, all thrown one way, so each cluster has a shape of its own in silhouette.
FIST = {'R': (-1.12, 0.68, 0.43), 'L': (1.26, 0.67, 0.43)}
CLUB = [  # x: away from the body. One great blade and a few long ones
    ((0.62, 0.0, 0.85), 0.15, 0.72), ((0.05, -0.2, 1.0), 0.1, 0.5), ((1.0, 0.3, 0.1), 0.13, 0.68),
    ((0.8, 0.8, -0.4), 0.085, 0.3), ((-0.5, 0.05, 0.8), 0.075, 0.5), ((0.4, -0.5, 0.7), 0.07, 0.28),
    ((0.9, -0.3, -0.3), 0.07, 0.24), ((0.3, 0.8, 0.5), 0.06, 0.52), ((-0.2, 0.2, -1.0), 0.06, 0.2)]
SHOULDER_AT = {'R': (-0.62, 2.62, 0.05), 'L': (1.12, 2.5, 0.05)}
SHOULDER = [
    ((0.9, 1, -0.6), 0.12, 0.85), ((1.3, 0.5, -0.2), 0.07, 0.3), ((0.3, 1.1, -0.8), 0.07, 0.55),
    ((1.0, 0.8, 0.35), 0.045, 0.34)]
RIDGE = [  # where a ray meets the back, which way the crystal points, radius, length: a swept-back crest that dwindles down the spine.
    # On all fours it is what stands highest: any longer and it goes well through the 3.75 m ceilings of the corridors
    ((0.52, 3.3, -0.36), (0.1, 1, -0.62), 0.165, 0.52), ((0.76, 3.3, -0.26), (0.7, 1, -0.5), 0.125, 0.4),
    ((0.27, 3.3, -0.4), (-0.42, 1, -0.75), 0.12, 0.4), ((0.95, 3.3, -0.05), (1.4, 0.8, -0.7), 0.095, 0.34),
    ((-0.05, 3.3, -0.2), (-0.95, 0.9, -0.95), 0.1, 0.36), ((0.34, 2.31, -2), (0.1, 0.6, -1), 0.1, 0.46),
    ((0.16, 1.98, -2), (0.05, 0.5, -1), 0.075, 0.32)]
STUB = 0.35                     # metres of a crystal on the body that hold it off the floor when it falls on them
SOAK = 0.13                     # metres the crystals' light reaches into the skin...
SOAK_TONES = [(46, 8, 14), (88, 16, 24), (138, 34, 46), (255, 120, 176)]        # ...as an inflamed wound, outermost first
SOAK_SHINES = (0.0, 0.04, 0.12, 0.8)


def _stand(m, mats, s, bone, origin, start, d, r, ln, seed, roots):
    """A crystal on the skin of `bone`, where the ray back along `d` from `start` meets it. Its foot, or None."""
    d = np.array(d, float) / np.linalg.norm(d)
    p, _ = s.hit(np.asarray(start) + d, -d, 1.6, bone)
    if p is not None:
        roots.append((p, r))
        amethyst_kit.point(m, mats['quartz'], p - origin - d * r * 0.7, d, r, ln, seed)
    return p


def club_crystals(s, mats, side, origin, outline, rng, roots):
    """A fist of crystal: five great points fanned over the knuckles, lesser ones filling in at their feet."""
    sd = -1 if side == 'R' else 1
    m = Mesh('ClubCrystals' + side, outline)
    for i, (d, r, ln) in enumerate(CLUB):
        d = np.array(d) * (sd, 1, 1) / np.linalg.norm(d)
        p = _stand(m, mats, s, 'Fore' + side, origin, FIST[side], d, r, ln, 200 + i + 30 * (sd > 0), roots)
        if p is None:
            continue
        for k in range(3):
            d2 = d + rng.normal(0, 0.42, 3)
            d2 /= np.linalg.norm(d2)
            aside = np.cross(d, rng.normal(0, 1, 3))
            q = p + aside / np.linalg.norm(aside) * r * 0.8 - d * r * 0.5
            amethyst_kit.point(m, mats['quartz'], q - origin - d2 * r * 0.4, d2, r * rng.uniform(0.35, 0.5), ln * rng.uniform(0.32, 0.5),
                               260 + 5 * i + k)
    return m


def shoulder_crystals(s, mats, side, origin, outline, roots):
    """A cluster swept back off the shoulder. On the shoulder's own bone: on the trunk it floated when the arm rose."""
    sd = -1 if side == 'R' else 1
    m = Mesh('ShoulderCrystals' + side, outline)
    stub = []
    for k, (d, r, ln) in enumerate(SHOULDER):
        d = np.array(d) * (sd, 1, 1)
        p = _stand(m, mats, s, 'Shoulder' + side, origin, np.array(SHOULDER_AT[side]) + (0, 0, 0.1 * (k % 2)), d, r, ln,
                   330 + 7 * k + sd, roots)
        if p is not None:
            stub.append(p - origin + d / np.linalg.norm(d) * min(ln, STUB))
    m.stub = np.array(stub)
    return m


def ridge_crystals(s, mats, origin, outline, roots):
    """The crest of crystal down the back, set into the skin (Torso space)."""
    spots = []
    for a, d, r, ln in RIDGE:
        p, _ = s.hit(a, (0, -1, 0) if a[1] > 3 else (0, 0, 1))
        if p is not None:
            roots.append((p, r))
            spots.append((p - origin - np.array(d) / np.linalg.norm(d) * r * 0.6, d, r, ln))
    m = Mesh('BackShard', outline)
    cluster(m, mats, spots, 23)
    m.stub = np.array([b + np.array(d) / np.linalg.norm(d) * min(ln, STUB) for b, d, _, ln in spots])
    return m
