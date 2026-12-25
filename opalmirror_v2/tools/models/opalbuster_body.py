"""The Opalbuster's sculpted body: a beast of living stone, one skin that bends from the neck to the toes (the head is
`opalbuster_face`).

Drayton, Dec 24 2026, on the golem of boulders before it: "he still looks a little cartoonish, especially compared to enemies
like the toad and the burrower", and the scarab. Beside them he was candy coloured (crystals twice as bright as their bodies),
a man-shaped stack of rounded blocks, inked with pale rims, with nothing small, thin or dirty on him. Of two mock-ups
(`/mnt/project-files/opalbuster-rework/less-cartoonish/`) he picked this over a repaint of the boulders: a gorilla crossed with
a bear, under overlapping plates of broken stone like a pangolin's. What keeps him from going back:

- The paint is nearly black and dirty, a violet stone and never grey (that is the Bulwark trait's iron). Bright colour only in a
  few places: his throat, the feet of his crystals, a vein or two. No pale rim round a stone.
- He has the joints and muscles of an animal, and small things on the big ones: claws, thin crystals, ribs.
- No holes. The golem was broken open over his heart ("gross looking circular hole", "it gives me trypophobia"): no round
  hollows, and no clusters of small holes or points.

Everything is a signed-distance part in model metres (x to the model's left, y up, z forward) on a voxel grid (`sculpt_kit`).
Each part belongs to a bone.
"""
import math

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

import amethyst_kit
import sculpt_kit
from opalbuster_head import cluster, rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen, weights

BONES = ['Hips', 'Torso', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL', 'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL']
noise = sculpt_kit._smooth_noise


def masses(s):
    """The big shapes: what reads in silhouette."""
    # ---- trunk: a barrel of a chest under a bear's hump, the neck coming straight out of it
    s.blob('Hips', (-0.12, 1.52, -0.05), (0.38, 0.24, 0.31), rotz(-6))
    s.limb('Torso', [(-0.09, 1.64, 0.02, 0.27), (0.02, 1.9, 0.06, 0.32)], 0.1)
    s.blob('Torso', (0.24, 2.16, 0.12), (0.66, 0.42, 0.46), rotz(-22), 0.1)
    s.blob('Torso', (0.34, 2.56, -0.2), (0.62, 0.4, 0.54), rotz(4) @ rotx(-20), 0.12)
    s.limb('Torso', [(0.36, 2.6, -0.05, 0.36), (0.45, 2.4, 0.24, 0.33), (0.495, 2.2, 0.46, 0.27)], 0.1)
    # ---- arms: forearms as thick as his thighs, heavier than the arm above
    s.blob('ShoulderR', (-0.46, 2.34, 0.12), (0.42, 0.33, 0.38), rotz(42), 0.07)
    s.limb('ShoulderR', [(-0.46, 2.3, 0.18, 0.27), (-0.77, 1.88, 0.33, 0.19)])
    s.blob('ShoulderL', (0.98, 2.3, 0.14), (0.36, 0.4, 0.4), rotz(-14), 0.07)
    s.limb('ShoulderL', [(0.98, 2.22, 0.2, 0.27), (1.01, 1.6, 0.33, 0.18)])
    s.limb('ForeR', [(-0.77, 1.89, 0.32, 0.17), (-0.93, 1.56, 0.37, 0.27), (-1.07, 1.12, 0.41, 0.225), (-1.12, 0.86, 0.43, 0.19)])
    s.limb('ForeL', [(1.01, 1.6, 0.32, 0.17), (1.09, 1.32, 0.37, 0.26), (1.2, 0.98, 0.41, 0.22), (1.25, 0.8, 0.43, 0.19)])
    # ---- legs: short, bowed under the weight, on clawed feet
    s.limb('LegR', [(-0.35, 1.5, -0.02, 0.3), (-0.5, 1.06, 0.12, 0.2)])
    s.limb('LegL', [(0.13, 1.5, -0.02, 0.3), (0.55, 0.98, 0.12, 0.2)])
    s.limb('ShinR', [(-0.52, 1.01, 0.1, 0.18), (-0.53, 0.7, 0.0, 0.145), (-0.5, 0.3, -0.02, 0.115)])
    s.limb('ShinL', [(0.585, 0.92, 0.1, 0.18), (0.54, 0.65, 0.0, 0.145), (0.39, 0.3, -0.02, 0.115)])
    for b, x, turn in (('FootR', -0.5, 9), ('FootL', 0.4, -22)):
        R = roty(-turn)
        at = lambda p: tuple(np.array((x, 0, 0)) + R @ np.array(p, float))
        s.limb(b, [(*at((0, 0.28, -0.02)), 0.12), (*at((0, 0.12, 0.2)), 0.15)], 0.05)
        s.blob(b, at((0, 0.09, -0.14)), (0.13, 0.11, 0.15), R, 0.05)                      # heel
        for tx, tz, r in ((-0.17, 0.3, 0.075), (-0.05, 0.4, 0.085), (0.09, 0.39, 0.08), (0.2, 0.27, 0.065)):
            s.blob(b, at((tx, 0.075, tz)), (r, 0.08, r * 1.5), R @ roty(tx * 90), 0.02)
            s.claw(b, [(*at((tx * 1.05, 0.1, tz + r)), r * 0.6), (*at((tx * 1.2, 0.085, tz + r + 0.11)), r * 0.4),
                       (*at((tx * 1.3, 0.015, tz + r + 0.22)), 0.01)])


def muscles(s):
    """The second reading: what the brute works with."""
    s.blob('Torso', (0.0, 2.2, 0.44), (0.3, 0.2, 0.14), rotz(-22), 0.03)                  # chest and flanks
    s.blob('Torso', (0.62, 2.04, 0.4), (0.26, 0.2, 0.14), rotz(-14), 0.03)
    s.limb('Torso', [(-0.26, 2.32, -0.12, 0.2), (-0.26, 1.84, -0.06, 0.09)], 0.04)
    s.limb('Torso', [(0.76, 2.24, -0.12, 0.21), (0.28, 1.8, -0.08, 0.09)], 0.04)
    for sd, x0 in ((-1, -0.3), (1, 0.24)):                                                # ribs through the flank
        for i in range(5):
            y, x = 1.74 + 0.1 * i, x0 + (0.09 if sd > 0 else -0.01) * i
            s.limb('Torso', [(x - sd * 0.02, y + 0.09, -0.1, 0.03), (x + sd * 0.06, y + 0.03, 0.12, 0.036), (x - sd * 0.05, y - 0.06, 0.32, 0.022)], 0.012)
    for x, b in ((-0.33, 'LegR'), (0.1, 'LegL')):
        s.blob(b, (x, 1.46, -0.2), (0.23, 0.24, 0.16), k=0.08)
    s.limb('Torso', [(0.18, 2.5, 0.26, 0.08), (0.36, 2.2, 0.52, 0.055)], 0.03)            # cords of the neck
    s.limb('Torso', [(0.78, 2.4, 0.24, 0.08), (0.64, 2.18, 0.52, 0.055)], 0.03)
    # arms: biceps in front, triceps behind, the elbow's bone, two cords down the forearm
    s.blob('ShoulderR', (-0.56, 2.14, 0.38), (0.13, 0.22, 0.12), rotz(-38), 0.022)
    s.blob('ShoulderR', (-0.66, 2.12, 0.12), (0.14, 0.25, 0.13), rotz(-36), 0.022)
    s.blob('ShoulderL', (0.94, 1.96, 0.38), (0.13, 0.23, 0.12), rotz(4), 0.022)
    s.blob('ShoulderL', (1.08, 1.98, 0.13), (0.14, 0.26, 0.13), rotz(2), 0.022)
    s.limb('ForeR', [(-0.8, 1.88, 0.18, 0.1), (-0.84, 2.02, -0.06, 0.03)], 0.02)
    s.limb('ForeL', [(1.05, 1.6, 0.18, 0.1), (1.1, 1.74, -0.06, 0.03)], 0.02)
    s.limb('ForeR', [(-0.7, 1.86, 0.42, 0.07), (-0.84, 1.56, 0.54, 0.11), (-1.02, 1.16, 0.52, 0.045)], 0.02)
    s.limb('ForeR', [(-0.86, 1.84, 0.3, 0.07), (-1.1, 1.5, 0.32, 0.11), (-1.18, 1.12, 0.36, 0.045)], 0.02)
    s.limb('ForeL', [(0.93, 1.6, 0.42, 0.07), (0.98, 1.34, 0.54, 0.11), (1.1, 1.0, 0.52, 0.045)], 0.02)
    s.limb('ForeL', [(1.1, 1.58, 0.3, 0.07), (1.27, 1.3, 0.32, 0.11), (1.33, 1.0, 0.36, 0.045)], 0.02)
    # legs: the outer thigh swells, the calf hangs behind, a tendon to the heel
    s.blob('LegR', (-0.6, 1.32, 0.06), (0.14, 0.27, 0.18), rotz(-14), 0.025)
    s.blob('LegR', (-0.38, 1.27, 0.19), (0.13, 0.24, 0.12), rotz(-12), 0.025)
    s.blob('LegL', (0.47, 1.32, 0.04), (0.15, 0.29, 0.18), rotz(34), 0.025)
    s.blob('LegL', (0.28, 1.18, 0.19), (0.13, 0.24, 0.12), rotz(36), 0.025)
    for x in (-0.57, -0.46):
        s.blob('ShinR', (x, 0.74, -0.1), (0.11, 0.2, 0.12), rotz(-4), 0.02)
    for x in (0.61, 0.49):
        s.blob('ShinL', (x, 0.68, -0.1), (0.11, 0.2, 0.12), rotz(-14), 0.02)
    s.limb('ShinR', [(-0.51, 0.6, -0.16, 0.045), (-0.5, 0.18, -0.17, 0.04)], 0.02)
    s.limb('ShinL', [(0.53, 0.55, -0.16, 0.045), (0.39, 0.18, -0.17, 0.04)], 0.02)


FIST = {'R': (-1.12, 0.7, 0.44), 'L': (1.26, 0.67, 0.44)}
KNUCKLES = {}                   # side -> [(where, radius)], for the claws


def hands(s):
    """Great curled paws, walked on by the knuckles: a heel, four fingers folded under, a thumb."""
    for side, sd in (('R', -1), ('L', 1)):
        b, c = 'Fore' + side, np.array(FIST[side])
        s.blob(b, c + (0, 0.03, -0.01), (0.25, 0.16, 0.22), k=0.05)
        KNUCKLES[side] = []
        for x, r in ((-0.2, 0.08), (-0.07, 0.095), (0.07, 0.092), (0.2, 0.075)):
            over, under = c + (x * 1.12, 0.05 - 0.02 * abs(x), 0.21 - 0.4 * x * x), c + (x * 1.3, -0.13, 0.27 - 0.5 * x * x)
            s.limb(b, [(*(c + (x * 0.75, 0.1, 0.0)), r * 0.75), (*over, r), (*under, r * 0.85), (*(under + (0, -0.03, -0.17)), r * 0.7)], 0.01)
            KNUCKLES[side].append((over, r))
        t = c + (-sd * 0.25, -0.02, 0.08)
        s.limb(b, [(*(c + (-sd * 0.14, 0.04, 0.0)), 0.09), (*t, 0.072), (*(t + (-sd * 0.02, -0.11, 0.09)), 0.05)], 0.02)


def shingle(s, bone, c, n, d, w, l, t, seed, reach=0.22):
    """A plate of stone `2w` wide and `2l` long lying along `d` like a scale: thin at its root, standing `t` off the skin at its broken
    end. `c`, `n`: a point of the skin and its normal."""
    rng = np.random.default_rng(seed)
    c, n = np.asarray(c, float), np.asarray(n, float) / np.linalg.norm(n)
    d = np.asarray(d, float)
    d = d - n * (d @ n)
    d /= np.linalg.norm(d)
    x = np.cross(d, n)
    m = max(w, l) * 1.25 + reach * 0.6
    sl, P = s.box(c - m, c + m)
    q = P - c
    a, b, h = q @ x / w, q @ d / l, q @ n
    end = 0.86 + 0.13 * noise(P.reshape(-1, 3), 0.09, 300 + seed % 7).reshape(a.shape) - 0.42 * np.abs(a + rng.normal(0, 0.15)) ** 1.6
    edge = np.minimum.reduce([(1 - np.abs(a) * (1 + 0.12 * b)) * w, (end - b) * l, (b + 1) * l, reach - np.abs(h)])
    own = s.bone[bone][sl]
    top = np.minimum(own + t * (0.15 + 0.85 * np.clip((b + 1) / 2, 0, 1) ** 1.2) * (1 - 0.35 * a * a), edge * 1.3)
    for o in s.bone:                                              # not onto the arm that hangs beside it
        if o != bone and not {o, bone} <= {'Torso', 'Hips'}:
            top = np.where(s.bone[o][sl] > own + 0.02, -0.3, top)
    s.plate[sl] = np.where((top > s.acc[sl]) & (top > -0.04), 1 + seed % 240, s.plate[sl])
    s.acc[sl] = np.maximum(s.acc[sl], top)
    s.bone[bone][sl] = np.maximum(own, top)


def row(s, bone, pts, w, l, t, seed, side):
    """Plates one after another past `pts`, each found on the skin from `side` (or side(point)). The last is laid first, so that each
    covers the root of the next."""
    rng, got = np.random.default_rng(seed), []
    for p in np.array(pts, float):
        f = np.array(side(p) if callable(side) else side, float)
        f /= np.linalg.norm(f)
        at, n = s.hit(p + f * 0.7, -f, 1.4, bone)
        if at is not None:
            got.append((at, n))
    for i in reversed(range(len(got))):
        at, n = got[i]
        along = got[i + 1][0] - at if i + 1 < len(got) else at - got[i - 1][0]
        shingle(s, bone, at, n, along + rng.normal(0, 0.03, 3), w * (1 - 0.09 * i + rng.uniform(-0.12, 0.12)), l * rng.uniform(0.9, 1.15),
                t * rng.uniform(0.8, 1.25), seed + i)


SPINE = [(0.45, 2.66, 0.2), (0.42, 2.85, -0.05), (0.37, 2.88, -0.32), (0.3, 2.72, -0.58), (0.18, 2.45, -0.66), (0.05, 2.14, -0.5), (-0.06, 1.86, -0.34)]


def plates(s):
    """His stone: rows of broken plates from the nape over the hump to the rump, down the shoulders, forearms, thighs and shins."""
    for k, (dx, w) in enumerate(((-0.62, 0.2), (0.62, 0.2), (-0.33, 0.23), (0.33, 0.23))):
        row(s, 'Torso', [(x + dx * (1 - 0.1 * abs(i - 2)), y - abs(dx) * 0.34, z + 0.03) for i, (x, y, z) in enumerate(SPINE[1:])], w, 0.24, 0.085,
            20 + 20 * k, lambda p: p - (0.25, 2.05, 0.0))
    row(s, 'Torso', SPINE, 0.27, 0.25, 0.11, 110, lambda p: p - (0.2, 2.1, 0.05))
    row(s, 'Hips', [(-0.12, 1.72, -0.3), (-0.13, 1.55, -0.4), (-0.13, 1.38, -0.3)], 0.24, 0.2, 0.07, 120, (0, 0.1, -1))
    row(s, 'ShoulderR', [(-0.42, 2.68, 0.06), (-0.66, 2.52, 0.1), (-0.84, 2.3, 0.16), (-0.93, 2.08, 0.22)], 0.3, 0.23, 0.1, 130, (-0.8, 0.8, 0.1))
    row(s, 'ShoulderL', [(0.98, 2.72, 0.06), (1.22, 2.54, 0.1), (1.32, 2.28, 0.15), (1.3, 2.02, 0.22)], 0.31, 0.24, 0.1, 140, (0.9, 0.6, 0.1))
    row(s, 'ShoulderR', [(-0.4, 2.5, 0.42), (-0.6, 2.32, 0.5)], 0.2, 0.2, 0.07, 150, (-0.3, 0.3, 1))
    row(s, 'ShoulderL', [(0.98, 2.5, 0.46), (1.04, 2.26, 0.52)], 0.2, 0.2, 0.07, 155, (0.2, 0.3, 1))
    row(s, 'ForeR', [(-1.05, 1.7, 0.34), (-1.2, 1.45, 0.36), (-1.3, 1.2, 0.4), (-1.34, 0.98, 0.42)], 0.22, 0.18, 0.075, 160, (-1, 0.2, 0.25))
    row(s, 'ForeL', [(1.25, 1.45, 0.34), (1.38, 1.25, 0.36), (1.44, 1.05, 0.4), (1.46, 0.88, 0.42)], 0.22, 0.17, 0.075, 170, (1, 0.2, 0.25))
    row(s, 'ForeR', [(-0.9, 1.62, 0.65), (-1.0, 1.35, 0.68), (-1.08, 1.1, 0.66)], 0.16, 0.17, 0.055, 180, (-0.1, 0.1, 1))
    row(s, 'ForeL', [(1.04, 1.4, 0.65), (1.12, 1.15, 0.68), (1.18, 0.95, 0.66)], 0.16, 0.16, 0.055, 185, (0.1, 0.1, 1))
    row(s, 'LegR', [(-0.62, 1.48, 0.14), (-0.68, 1.25, 0.2)], 0.19, 0.18, 0.06, 190, (-0.7, 0, 0.7))
    row(s, 'LegL', [(0.42, 1.48, 0.14), (0.6, 1.25, 0.2)], 0.19, 0.18, 0.06, 195, (0.7, 0, 0.7))
    row(s, 'ShinR', [(-0.53, 0.98, 0.3), (-0.53, 0.76, 0.2), (-0.51, 0.55, 0.15)], 0.13, 0.14, 0.055, 200, (-0.1, 0, 1))
    row(s, 'ShinL', [(0.6, 0.9, 0.3), (0.56, 0.7, 0.2), (0.5, 0.5, 0.15)], 0.13, 0.14, 0.055, 205, (0.1, 0, 1))


STONE_CELL = 0.24               # metres across a facet of its stone
GRAIN = (1.0, 0.75)             # how strong the stone's chips and the hide's pebbles are
CREASE = 0.7                    # cosine of the turn past which two faces keep a hard edge
FOLDS = [  # creases across the way a joint squeezes: where, along which way the limb runs, how far they reach, spacing
    ((-0.77, 1.9, 0.36), (-0.55, -1, 0.1), 0.17, 0.05), ((1.01, 1.6, 0.36), (0.2, -1, 0.1), 0.17, 0.05),
    ((-0.5, 0.29, 0.04), (0, 1, -0.4), 0.12, 0.042), ((0.39, 0.29, 0.04), (0, 1, -0.4), 0.12, 0.042),
    ((-0.05, 1.72, 0.25), (0.15, 1, 0), 0.22, 0.06)]


JOINED = [('Hips', 'Torso'), ('Torso', 'ShoulderR'), ('Torso', 'ShoulderL'), ('ShoulderR', 'ForeR'), ('ShoulderL', 'ForeL'), ('Hips', 'LegR'),
          ('Hips', 'LegL'), ('LegR', 'LegL'), ('Torso', 'LegR'), ('Torso', 'LegL'), ('LegR', 'ShinR'), ('LegL', 'ShinL'), ('ShinR', 'FootR'), ('ShinL', 'FootL')]
ARMPIT = 2.02                   # metres up: below it his upper arms hang free of his flanks
GAP = 0.055                     # how far apart: thin enough and the blur of the skin closes it again


def free_arms(s):
    """Cuts his arms loose from what they hang against, or the skin between stretches into a web when they rise."""
    y = (s.lo[1] + s.vox * np.arange(s.n[1]))[None, :, None]
    for sd in 'RL':
        for arm in ('Shoulder' + sd, 'Fore' + sd):
            for b in ('Torso', 'Hips', 'LegR', 'LegL', 'ShinR', 'ShinL'):
                cut = np.abs(s.bone[arm] - s.bone[b]) - GAP
                near = np.minimum(s.bone[arm], s.bone[b]) > -0.09
                if (arm, b) == ('Shoulder' + sd, 'Torso'):
                    near = near & (y < ARMPIT)
                    cut = np.maximum(cut, (y - ARMPIT + 0.12) * 0.7)                        # closing toward the armpit
                s.acc = np.where(near, np.minimum(s.acc, cut), s.acc).astype(np.float32)


def sculpt(level=3):
    """level 1: masses only (the silhouette), 2: with muscles and hands, 3: with plates and the relief."""
    lo, hi = sculpt_kit.DOMAIN
    s = Sculpt(lo=(lo[0], lo[1], -1.15), hi=hi, bones=BONES)          # room behind him: a hump cut off by the box stands open
    s.stone_cell, s.grain = STONE_CELL, GRAIN
    masses(s)
    if level >= 2:
        muscles(s)
        hands(s)
    if level >= 3:
        plates(s)
        free_arms(s)
        roughen(s, FOLDS, amount=0.8)
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.002)[None, :, None].astype(np.float32))            # the soles are flat
    return s


# ===================================================================== the mesh and its paint
TRIS = 30000
DENSITY = 72                    # texels a metre
HIDE = [(7, 5, 10), (13, 9, 17), (22, 15, 27), (33, 23, 38), (47, 33, 51), (63, 46, 65), (83, 62, 81), (106, 82, 100)]
STONE = [(5, 4, 8), (10, 8, 15), (17, 13, 24), (26, 20, 36), (38, 29, 50), (53, 42, 67), (72, 58, 87), (96, 79, 110)]
WORN = [(11, 8, 16), (19, 14, 26), (30, 23, 40), (44, 34, 56), (62, 49, 76), (84, 69, 98), (110, 93, 122)]                 # chipped edges
DIRT = [(9, 7, 8), (17, 13, 14), (29, 22, 22), (43, 33, 31), (60, 47, 42), (79, 64, 56), (100, 83, 72)]                    # dust lying on him
RUST = [(9, 3, 4), (18, 6, 6), (32, 10, 9), (50, 17, 12), (70, 27, 18), (92, 40, 26)]                                      # stains run down
HORN = [(24, 18, 22), (42, 32, 36), (66, 52, 52), (94, 76, 70), (126, 104, 92)]
GUM = [(8, 2, 5), (18, 4, 9), (36, 8, 17), (60, 14, 28), (92, 26, 44)]
RAMPS = dict(skin=HIDE, stone=STONE, rock=WORN, dirt=DIRT, rust=RUST, horn=HORN, gum=GUM)


def on_stone(s, p):
    """Which of the points `p` are on a plate."""
    i = np.clip(np.round((p - s.lo) / s.vox).astype(int), 0, s.n - 1)
    return s.plate[i[:, 0], i[:, 1], i[:, 2]] > 0


def zones(s, face=False):
    """What each point of the skin is painted as, later entries over earlier: stone, its chipped edges, stains, dirt."""
    sharp = s.acc - ndimage.gaussian_filter(s.acc, 2.2)                                    # large along an edge that stands out
    k = 0.5 if face else 1.0

    def fn(p, n):
        stone = on_stone(s, p - n * 0.6 * s.vox)
        worn = s.sample(sharp, p) + 0.006 * noise(p, 0.05, 41) + 0.004 * noise(p, 0.2, 43) > 0.0165     # here and there, not a rim
        dust = 0.9 * n[:, 1] + 0.75 * noise(p, 0.13 * k, 51) + 0.35 * noise(p, 0.03, 52)                # on top of him, and up his legs
        if not face:
            dust += 1.1 * np.clip((0.55 - p[:, 1]) / 0.5, 0, 1) - 0.25
        rust = noise(p * np.array((1, 0.28, 1)), 0.09 * k, 61) + 0.45 * noise(p, 0.025, 62)
        return [('stone', stone), ('rock', stone & worn), ('rust', stone & (rust > 2.1)),
                ('dirt', stone & (dust > 1.45) & (noise(p, 0.02, 53) > -0.7))]
    return fn


LIGHT = [(44, 11, 38), (92, 24, 66), (160, 46, 104), (232, 110, 160)]                     # the light in him, dimmest first
LIGHT_AT, LIGHT_GLOW = (0.2, 0.42, 0.62, 0.8), (0.1, 0.3, 0.55, 0.75)


def shine(m, s, f):
    """Paints light into the skin: f(points, normals) -> how strong, 0..1."""
    mat = next(iter(m.groups))
    has = ~np.isnan(m.where[..., 0])
    p = m.where[has].astype(float)
    g = f(p, s.normal(p, 1.9 * s.vox))
    col = np.asarray(mat.tex.convert('RGB')).astype(float)
    glow = np.zeros_like(col)
    c, e = col[has], np.zeros((len(p), 3))
    for lo, tone, k in zip(LIGHT_AT, LIGHT, LIGHT_GLOW):
        c[g > lo], e[g > lo] = tone, np.array(tone) * k
    col[has], glow[has] = c, e
    ix = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)
    img = lambda a: Image.fromarray(np.clip(a, 0, 255)[ix[0], ix[1]].astype(np.uint8))
    mat.tex, mat.emissive, mat.emissive_img = img(col), (1.0, 1.0, 1.0), img(glow)


def veins(s):
    """A few cracks in the hide between his plates where the light shows."""
    def fn(p, n):
        q = p + 0.05 * np.stack([noise(p, 0.11, 70 + i) for i in range(3)], 1) + 0.018 * np.stack([noise(p, 0.035, 80 + i) for i in range(3)], 1)
        a = noise(q, 0.34, 9)
        steep = np.sqrt(sum(((noise(q + np.eye(3)[i] * 0.01, 0.34, 9) - a) / 0.01) ** 2 for i in range(3)))
        clear = steep > 3.5                                              # (where the field lies flat the line would be a broad patch)
        line = clear * np.clip(1.25 - np.abs(a) / np.maximum(steep, 1e-6) / 0.02, 0, 1) * (noise(q, 0.05, 23) > -0.5)
        return 0.95 * line * np.clip(1.2 * noise(q, 0.5, 22) - 0.35, 0, 1) * ~on_stone(s, p - n * 0.6 * s.vox) * (p[:, 1] < 2.2)              # (none on the neck, which only shows when he rears up)
    return fn


def body(order, outline):
    """(the skinned body's Mesh, the sculpt, {bone: the points that follow it}). `order`: the skin's joint names."""
    s = sculpt()
    m, v, f = finish(s, 'Body', TRIS, DENSITY, outline, ramps=RAMPS, folds=FOLDS, zones=zones(s))
    m.crease = CREASE
    shine(m, s, veins(s))
    J, W, full = weights(s, v, f, order, kin=JOINED)
    near = cKDTree(np.concatenate([v, v + outline * s.normal(v, 1.9 * s.vox)]))            # (the outline's hull stands off the skin)

    def binder(pos):
        i = near.query(pos)[1] % len(v)
        return J[i], W[i]
    m.binder = binder
    lead = np.asarray(BONES)[full.argmax(1)]
    return m, s, {b: v[lead == b] for b in BONES}


# ===================================================================== crystals
# Long, thin and uneven. Each stands where a ray from outside meets the skin: (direction out of the body, radius, length).
SPURS = [  # off the outside of the forearm; x: away from the body
    ((1, 0.55, -0.35), 0.075, 0.62), ((0.9, 0.15, -0.6), 0.055, 0.44), ((0.7, 0.95, 0.1), 0.05, 0.4), ((1, -0.1, 0.15), 0.045, 0.26),
    ((0.6, 0.6, -0.9), 0.04, 0.36), ((0.8, 0.7, 0.5), 0.034, 0.24)]
CLAW = (0.3, 0.42, 0.36, 0.26)  # metres of crystal on each finger, thumb's side first
SHOULDER = {'L': [((0.5, 1, -0.5), 0.105, 0.85), ((1.1, 0.75, -0.35), 0.075, 0.6), ((0.05, 1, -0.9), 0.07, 0.56), ((0.9, 0.5, 0.4), 0.045, 0.3),
                  ((0.7, 1, 0.1), 0.05, 0.42), ((1.3, 0.3, -0.5), 0.04, 0.36)],
            'R': [((0.9, 1.0, -0.2), 0.135, 1.05), ((0.3, 1.0, -0.45), 0.1, 0.74), ((1.25, 0.45, -0.1), 0.1, 0.8), ((0.6, 0.85, 0.45), 0.07, 0.46),
                  ((1.1, 0.7, -0.75), 0.075, 0.62), ((-0.2, 1.0, 0.1), 0.05, 0.4), ((1.1, 0.1, 0.5), 0.05, 0.4), ((0.2, 0.9, 0.75), 0.04, 0.28)]}
SHOULDER_AT = {'R': (-0.72, 2.46, 0.04), 'L': (1.17, 2.46, 0.05)}       # well out on the arm's own skin: nearer the neck it stretches
RIDGE = [  # where a ray meets the back, which way the crystal points, radius, length: a swept-back crest that dwindles down the spine.
    # On all fours it is what stands highest: any longer and it goes well through the 3.75 m ceilings of the corridors
    ((0.46, 3.3, -0.1), (0.1, 1, -0.7), 0.1, 0.44), ((0.38, 3.3, -0.36), (-0.1, 1, -0.8), 0.115, 0.5), ((0.6, 3.3, -0.3), (0.5, 1, -0.8), 0.07, 0.4),
    ((0.14, 3.3, -0.38), (-0.6, 1, -0.8), 0.075, 0.4), ((0.3, 2.5, -2), (0.05, 0.7, -1), 0.085, 0.5), ((0.18, 2.2, -2), (0.05, 0.5, -1), 0.07, 0.42),
    ((0.05, 1.9, -2), (0.0, 0.35, -1), 0.055, 0.32), ((-0.1, 1.6, -2), (0, 0.2, -1), 0.04, 0.24), ((0.42, 2.3, -2), (0.6, 0.5, -1), 0.04, 0.28),
    ((0.0, 2.35, -2), (-0.6, 0.5, -1), 0.04, 0.28)]
STUB = 0.35                     # metres of a crystal on the body that hold it off the floor when it falls on them
SOAK = 0.03                     # metres the crystals' light reaches into the skin
SOAK_TONES, SOAK_SHINES = [(20, 7, 18), (40, 11, 30), (84, 24, 54), (170, 60, 110)], (0.0, 0.05, 0.2, 0.6)


def _stand(m, mats, s, bone, origin, start, d, r, ln, seed, roots):
    """A crystal on the skin of `bone`, where the ray back along `d` from `start` meets it. Its foot, or None."""
    d = np.array(d, float) / np.linalg.norm(d)
    p, _ = s.hit(np.asarray(start) + d, -d, 1.6, bone)
    if p is not None:
        roots.append((p, r))
        amethyst_kit.point(m, mats['quartz'], p - origin - d * r * 0.7, d, r, ln, seed)
    return p


def _mesh(name, outline):
    from glb_kit import Mesh
    return Mesh(name, outline)


def club_crystals(s, mats, side, origin, outline, roots):
    """His claws, a hooked chain of crystal on every finger, and the spurs of the forearm."""
    sd = -1 if side == 'R' else 1
    m = _mesh('ClubCrystals' + side, outline)
    for i, ((at, r), ln) in enumerate(zip(KNUCKLES[side], CLAW)):
        x = (i - 1.5) * 0.16
        p = at + (0, 0.02, r * 0.7)
        roots.append((p, 0.05))
        p = p - origin
        for k, d in enumerate(((x, 0.1, 1), (x * 0.75, -0.5, 0.9), (x * 0.3, -1.0, 0.55))):
            d = np.array(d, float) / np.linalg.norm(d)
            amethyst_kit.point(m, mats['dark' if k else 'quartz'], p - d * 0.025, d, 0.062 * (1 - 0.2 * k), ln * 0.62, 200 + 9 * i + sd + k)
            p = p + d * ln * 0.31
    for k, (d, r, ln) in enumerate(SPURS):
        _stand(m, mats, s, 'Fore' + side, origin, np.array(FIST[side]) + (0, 0.2 + 0.05 * (k % 3), -0.02), np.array(d) * (sd, 1, 1), r, ln,
               240 + k + 30 * (sd > 0), roots)
    return m


def shoulder_crystals(s, mats, side, origin, outline, roots):
    """A cluster swept back off each shoulder, the right one's greater. On the shoulder's own bone: on the trunk it floated when the
    arm rose."""
    sd = -1 if side == 'R' else 1
    m = _mesh('ShoulderCrystals' + side, outline)
    stub = []
    for k, (d, r, ln) in enumerate(SHOULDER[side]):
        d = np.array(d) * (sd, 1, 1)
        p = _stand(m, mats, s, 'Shoulder' + side, origin, np.array(SHOULDER_AT[side]) + (0, 0, 0.1 * (k % 2)), d, r, ln,
                   330 + 7 * k + sd, roots)
        if p is not None:
            stub.append(p - origin + d / np.linalg.norm(d) * min(ln, STUB))
    m.stub = np.array(stub)
    return m


def ridge_crystals(s, mats, origin, outline, roots):
    """The crest of crystal down the back (Torso space)."""
    spots = []
    for a, d, r, ln in RIDGE:
        p, _ = s.hit(a, (0, -1, 0) if a[1] > 3 else (0, 0, 1))
        if p is not None:
            roots.append((p, r))
            spots.append((p - origin - np.array(d) / np.linalg.norm(d) * r * 0.6, d, r, ln))
    m = _mesh('BackShard', outline)
    cluster(m, mats, spots, 23)
    m.stub = np.array([b + np.array(d) / np.linalg.norm(d) * min(ln, STUB) for b, d, _, ln in spots])
    return m
