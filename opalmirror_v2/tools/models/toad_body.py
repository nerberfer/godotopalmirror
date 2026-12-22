"""The Toad Leaper's sculpted body: one skin from the lips to the webbed toes, with a mouth that has an inside.

Drayton, Dec 21 2026, on the model before this (the sprite's drawing blown up like a balloon): "i dislike how blobby and
undefined it is, i dislike the lack of an inside of it's mouth". Kept from the drawing: the tall hunch on long arms, the
gaping maw with its uneven teeth, the folds under it, the eyes glowing on top of the head, the slate and yellow-green skin.
New, from real toads: the big glands behind the eyes, a hanging throat, warts down
the back, the angular hump of the pelvis, long folded hind legs and webbed feet.

Built with `sculpt_kit` in model metres (x to the model's left, y up, z forward). The skin is sculpted with the mouth OPEN
by JAW_REST degrees, so the lips are two edges and the mouth a real hollow; the clips close it by turning the jaw back up.
"""
import math

import numpy as np
from scipy import ndimage

import sculpt_kit
from glb_kit import Material, Mesh
from opalbuster_head import _at, _horn, _spike, rotx, roty, rotz, tile
from sculpt_kit import Sculpt, finish, roughen, weights

sculpt_kit.DOMAIN = ((-1.5, -0.1, -1.6), (1.5, 2.9, 1.3))       # the relief's cells cover this model's own box
VOX = 0.0125
LO, HI = (-1.42, -0.05, -1.5), (1.42, 2.78, 1.2)
TRIS, DENSITY = 21000, 60
SCALE = 0.75                                                    # the skin's relief, this much smaller than the Opalbuster's

# ---- the skeleton's joints, model metres (side +1 is R in the game's names: the viewer's right)
J = {'Hips': (0, 0.8, -0.55), 'Chest': (0, 1.3, -0.05), 'Belly': (0, 0.85, 0.25), 'Head': (0, 1.9, -0.05),
     'Throat': (0, 1.45, 0.35), 'Jaw': (0, 1.9, 0.02)}
SIDE = {'Arm': (0.6, 1.22, 0.14), 'Fore': (1.08, 0.88, 0.05), 'Hand': (0.88, 0.17, 0.5),
        'Thigh': (0.4, 0.74, -0.62), 'Shin': (0.93, 0.7, -0.26), 'Foot': (0.66, 0.2, -0.8)}
TOES = (0.74, 0.06, -0.2)                                       # the ball of the hind foot
for _n, (_x, _y, _z) in SIDE.items():
    J[_n + 'R'], J[_n + 'L'] = (_x, _y, _z), (-_x, _y, _z)
BONES = ['Hips', 'Chest', 'Belly', 'Head', 'Throat', 'Jaw'] + [n + s for s in 'RL' for n in ('Arm', 'Fore', 'Hand', 'Thigh', 'Shin', 'Foot')]
JAW_REST = 24.0                                                 # degrees the mouth is open as sculpted
EYES = {'R': (0.44, 2.27, 0.42), 'L': (-0.44, 2.27, 0.42)}
EYE_R = 0.155

# the sprite's own greens: near-black, grey-green, and a sudden acid yellow where the light lands
SKIN = [(6, 14, 2), (11, 23, 6), (18, 30, 14), (30, 41, 26), (44, 55, 43), (58, 69, 54), (84, 99, 62), (132, 142, 61), (170, 176, 62)]
PALE = [(8, 18, 3), (15, 27, 10), (26, 37, 22), (41, 52, 40), (55, 66, 54), (72, 86, 59), (102, 114, 61), (146, 154, 61), (180, 187, 70)]
WART = [(8, 16, 3), (18, 29, 10), (34, 44, 22), (52, 63, 34), (74, 86, 44), (98, 110, 52), (128, 138, 58), (156, 163, 62), (184, 190, 74)]
BLOT = [(4, 9, 2), (6, 15, 3), (10, 21, 6), (16, 28, 12), (25, 36, 21), (38, 49, 34), (56, 68, 48), (92, 104, 56), (138, 146, 60)]
LIT = [(11, 23, 6), (24, 35, 14), (46, 56, 30), (76, 86, 40), (102, 112, 48), (124, 133, 54), (142, 150, 57), (156, 162, 59), (170, 176, 62)]
HALF = [(9, 19, 4), (17, 28, 10), (30, 41, 22), (48, 59, 36), (66, 77, 46), (84, 95, 52), (104, 114, 56), (132, 141, 59), (158, 165, 61)]           # between the two
GUM = [(7, 8, 3), (17, 9, 7), (36, 11, 14), (64, 18, 24), (98, 34, 38), (134, 60, 56)]
HORN = [(28, 24, 14), (52, 46, 28), (84, 76, 48), (120, 110, 74), (158, 148, 106)]
RAMPS = dict(skin=SKIN, pale=PALE, wart=WART, blot=BLOT, lit=LIT, half=HALF, gum=GUM, horn=HORN)


def opened(p, deg=JAW_REST):
    """A point of the closed lower jaw, where it lies with the mouth open by `deg`."""
    h = np.array(J['Jaw'])
    return tuple(h + rotx(deg) @ (np.asarray(p, float) - h))


def lip_arc(y, front, wide, back=0.02, n=9, dip=0.0):
    """Points round the mouth's edge from corner to corner."""
    out = []
    for i in range(n):
        a = math.pi * i / (n - 1)
        out.append((-wide * math.cos(a) * (1.0 if abs(math.cos(a)) > 0.99 else 0.97), y - dip * math.sin(a) ** 6,
                    back + (front - back) * math.sin(a) ** 0.75))
    return out


def trunk(s):
    s.blob('Hips', (0, 0.74, -0.62), (0.5, 0.44, 0.56), k=0.12)
    s.blob('Hips', (0, 0.54, -0.98), (0.27, 0.23, 0.27), k=0.12)
    s.blob('Chest', (0, 1.36, 0.02), (0.64, 0.52, 0.5), k=0.14)
    s.blob('Chest', (0, 1.68, -0.32), (0.5, 0.38, 0.5), rotx(-28), 0.14)                 # the hump behind the head
    s.limb('Hips', [(0, 1.25, -0.55, 0.36), (0, 0.95, -0.85, 0.3)], 0.14)                # the long back
    s.blob('Belly', (0, 0.82, 0.14), (0.66, 0.44, 0.48), k=0.14)
    s.blob('Belly', (0, 0.62, -0.1), (0.5, 0.3, 0.5), k=0.14)
    for sd in (-1, 1):
        s.blob('Hips', (sd * 0.17, 1.1, -0.86), (0.1, 0.1, 0.26), rotx(42), 0.1)         # the angular hump of the pelvis
        s.limb('Chest', [(sd * 0.3, 1.72, -0.48, 0.09), (sd * 0.24, 1.3, -0.84, 0.07)], 0.06)
        s.blob('Chest', (sd * 0.42, 1.46, -0.3), (0.2, 0.3, 0.2), rotz(sd * 18), 0.12)    # shoulder blade
        s.blob('Belly', (sd * 0.5, 0.86, 0.0), (0.2, 0.34, 0.36), rotz(sd * 10), 0.08)        # flanks bulging over the legs
        s.limb('Chest', [(sd * 0.3, 2.0, -0.14, 0.24), (sd * 0.45, 1.68, -0.06, 0.28), (sd * 0.54, 1.36, 0.06, 0.25), (sd * 0.5, 1.08, 0.08, 0.2)],
               0.14)                                                                       # one slope from the eyes down into the arms
    s.blob('Chest', (0, 1.12, 0.26), (0.5, 0.34, 0.3), k=0.12)                            # throat and belly hang as one front
    # the throat: a loose sack hung from the jaw
    s.blob('Throat', (0, 1.36, 0.45), (0.5, 0.25, 0.3), rotx(-24), 0.1)
    s.blob('Throat', (0, 1.17, 0.46), (0.42, 0.2, 0.2), k=0.1)


def drapes(s):
    """The sprite's loose skin: folds hanging in loops from the corners of the mouth round the throat and belly, and down
    the shoulders. Each is a ridge laid on the surface, none quite level or evenly spaced."""
    rng = np.random.default_rng(6)
    def ridge(pts, dirs, rad, k):
        runs, run = [], []
        for o, d in zip(pts, dirs):
            p, n = s.hit(o, d, 3.0)
            if p is None or (run and np.linalg.norm(p - run[-1][0]) > 0.2):
                runs.append(run); run = []
            if p is not None:
                run.append((p, n))
        for run in runs + [run]:
            m = len(run)
            for i in range(m - 1):
                (p, n), (q, w) = run[i], run[i + 1]
                e = lambda j: rad * (0.35 + 0.65 * math.sin(math.pi * (j + 0.5) / m) ** 0.6)
                c = (p + q) / 2
                b = max(s.bone, key=lambda b: s.sample(s.bone[b], c[None])[0])
                s.limb(b, [(*(p - n * e(i) * 0.35), e(i)), (*(q - w * e(i + 1) * 0.35), e(i + 1))], k)
    for i in range(8):                                                                     # the loops
        y0, tilt = 1.36 - 0.102 * i + rng.normal(0, 0.01), rng.normal(0, 0.05)
        half = 0.6 - 0.012 * i
        xs = np.linspace(-half, half, 17)
        ridge([(x + 0.02 * math.sin(9 * x + i), y0 + (0.5 - 0.02 * i) * (abs(x) / 0.6) ** 2.2 + tilt * x, 2.0) for x in xs], [(0, 0, -1)] * 17,
              rng.uniform(0.042, 0.058), 0.014)
    for sd in (-1, 1):                                                                     # down the shoulders and flanks
        for i in range(5):
            ang = 24 + 21 * i + rng.normal(0, 3)
            d = np.array((sd * math.sin(math.radians(ang)), 0, math.cos(math.radians(ang))))
            ys = np.linspace(1.95 - 0.02 * i, 1.0, 9)
            ridge([(*(d * 2.0)[[0]], y, d[2] * 2.0 - 0.1 - 0.12 * (1.95 - y)) for y in ys], [-d] * 9, rng.uniform(0.028, 0.04), 0.02)


def arms(s):
    """A toad's forelimb, not a man's: a short upper arm that leaves the flank with no shoulder to it, the elbow out and back,
    one stout forearm swelling below it and thin at the wrist, and the hand turned in, its four long fingers spread."""
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        a, f, h = 'Arm' + n, 'Fore' + n, 'Hand' + n
        s.limb(a, [(*at(0.56, 1.26, 0.13), 0.2), (*at(0.84, 1.05, 0.1), 0.165), (*at(1.06, 0.89, 0.06), 0.125)], 0.08)
        s.blob(f, at(1.09, 0.88, 0.02), (0.1, 0.1, 0.1), k=0.04)                          # elbow
        s.limb(f, [(*at(1.08, 0.87, 0.06), 0.125), (*at(1.05, 0.66, 0.2), 0.16), (*at(0.96, 0.4, 0.37), 0.115), (*at(0.88, 0.17, 0.5), 0.078)], 0.04)
        s.blob(f, at(1.1, 0.7, 0.16), (0.09, 0.19, 0.12), rotz(-sd * 16) @ rotx(-38), 0.04)       # the forearm's one big muscle
        c = np.array(at(0.87, 0.0, 0.53))
        s.blob(h, c + (0, 0.08, 0), (0.115, 0.075, 0.115), k=0.04)
        tips = []
        for deg, ln, r in ((-92, 0.25, 0.043), (-52, 0.35, 0.047), (-14, 0.36, 0.047), (30, 0.29, 0.043)):
            d = np.array((sd * math.sin(math.radians(deg)), 0, math.cos(math.radians(deg))))
            p = lambda t, y: tuple(c + d * t + (0, y, 0))
            s.limb(h, [(*p(0.05, 0.075), r * 1.2), (*p(ln * 0.55, 0.075), r), (*p(ln, 0.036), r * 0.72)], 0.018)
            s.blob(h, p(ln, 0.034), (r * 0.98, 0.034, r * 0.98), k=0.012)                 # the pad at its tip
            tips.append(c + d * ln * 0.5)
        for p, q in zip(tips, tips[1:]):
            s.blob(h, (p + q + c) / 3 + (0, 0.036, 0), (0.085, 0.02, 0.085), k=0.02)


def legs(s):
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        t, h, f = 'Thigh' + n, 'Shin' + n, 'Foot' + n
        s.limb(t, [(*at(0.4, 0.74, -0.62), 0.26), (*at(0.72, 0.76, -0.38), 0.235), (*at(0.92, 0.7, -0.26), 0.14)], 0.05)
        s.blob(t, at(0.72, 0.9, -0.42), (0.27, 0.12, 0.17), roty(-sd * 40) @ rotz(-sd * 8), 0.03)     # the great leaping muscle
        s.blob(t, at(0.74, 0.62, -0.5), (0.24, 0.12, 0.14), roty(-sd * 40), 0.03)
        s.blob(h, at(0.95, 0.72, -0.22), (0.11, 0.12, 0.11), k=0.025)                                 # knee
        s.limb(h, [(*at(0.93, 0.68, -0.26), 0.12), (*at(0.86, 0.5, -0.45), 0.145), (*at(0.67, 0.22, -0.8), 0.085)], 0.035)
        s.blob(h, at(0.92, 0.46, -0.54), (0.09, 0.2, 0.1), rotz(-sd * 22) @ rotx(38), 0.025)          # calf
        s.blob(f, at(0.66, 0.16, -0.84), (0.1, 0.13, 0.11), k=0.04)                                    # heel
        s.limb(f, [(*at(0.66, 0.16, -0.8), 0.09), (*at(0.71, 0.13, -0.48), 0.088), (*at(TOES[0], 0.09, TOES[2]), 0.1)], 0.03)
        c, tips = np.array(at(TOES[0], 0, TOES[2])), []
        for deg, ln, r in ((-46, 0.24, 0.044), (-20, 0.34, 0.05), (4, 0.42, 0.054), (27, 0.37, 0.05), (54, 0.26, 0.044)):
            d = np.array((sd * math.sin(math.radians(deg)), 0, math.cos(math.radians(deg))))
            p = lambda q, y: tuple(c + d * q + (0, y, 0))
            s.limb(f, [(*p(0.02, 0.085), r * 1.1), (*p(ln * 0.6, 0.08), r), (*p(ln, 0.035), r * 0.7)], 0.016)
            s.blob(f, p(ln, 0.035), (r * 0.95, 0.034, r * 0.95), k=0.012)
            tips.append(c + d * ln * 0.72)
        for p, q in zip(tips, tips[1:]):
            for w in (0.35, 0.7):
                s.blob(f, c + ((p + q) / 2 - c) * w + (0, 0.035, 0), (0.09, 0.02, 0.1), k=0.02)


UPPER_Y, FRONT, WIDE = 1.985, 0.95, 0.6                 # the upper lip: its height, how far forward, how far to the sides
def head(s):
    """A flat high brow with the eyes sunk under its corners, a short snout, and the lower jaw hung open under it."""
    s.blob('Head', (0, 2.13, 0.2), (0.58, 0.22, 0.56), rotx(4), 0.08)
    s.limb('Head', [(0, 2.0, -0.12, 0.36), (0, 1.86, -0.32, 0.38)], 0.14)
    s.blob('Head', (0, 2.09, 0.62), (0.44, 0.15, 0.32), rotx(7), 0.06)
    up = lip_arc(UPPER_Y, FRONT, WIDE)
    s.limb('Head', [(*p, 0.066 + 0.012 * math.sin(i * 2.1)) for i, p in enumerate(up)], 0.04)
    for sd in (-1, 1):
        s.blob('Head', (sd * 0.42, 2.25, 0.24), (0.22, 0.2, 0.27), roty(sd * 14), 0.07)               # the corners of the head, a socket in each
        s.limb('Head', [(0.0, 2.36, 0.5, 0.1), (sd * 0.2, 2.375, 0.5, 0.1), (sd * 0.4, 2.4, 0.47, 0.085), (sd * 0.56, 2.36, 0.36, 0.07),
                        (sd * 0.61, 2.24, 0.22, 0.05)], 0.05)                                         # the flat high brow, its ends hanging over the eyes
        s.limb('Head', [(sd * 0.17, 2.235, 0.71, 0.04), (sd * 0.3, 2.325, 0.63, 0.056), (sd * 0.44, 2.39, 0.54, 0.062), (sd * 0.58, 2.36, 0.38, 0.055)],
               0.025)                                                                                 # the lid slanting down over it
        s.limb('Head', [(sd * 0.27, 2.19, 0.6, 0.045), (sd * 0.42, 2.13, 0.58, 0.05), (sd * 0.57, 2.14, 0.42, 0.045)], 0.025)     # the bag under each
        s.blob('Head', (sd * 0.17, 2.25, 0.62), (0.15, 0.12, 0.2), rotx(20), 0.06)                    # the lumpy front between them
        s.blob('Head', (sd * 0.09, 2.12, 0.91), (0.06, 0.045, 0.05), k=0.05)
        s.blob('Head', (sd * 0.47, 2.03, -0.2), (0.17, 0.14, 0.34), roty(sd * 14) @ rotx(-26), 0.07)    # the poison gland
        s.blob('Head', (sd * 0.54, 1.96, 0.06), (0.1, 0.1, 0.16), k=0.04)                 # the jaw's hinge
        s.limb('Head', [(sd * 0.49, 2.1, 0.5, 0.035), (sd * 0.58, 2.06, 0.22, 0.045)], 0.03)      # cheekbone
    # the lower jaw, laid out shut and turned open
    lo = [opened(p) for p in lip_arc(UPPER_Y - 0.115, FRONT - 0.02, WIDE - 0.015, dip=-0.012)]
    s.limb('Jaw', [(*p, 0.06) for p in lo], 0.035)
    s.blob('Jaw', opened((0, 1.79, 0.37)), (0.51, 0.09, 0.48), rotx(JAW_REST), 0.06)
    for sd in (-1, 1):
        s.limb('Jaw', [(*opened((sd * 0.54, 1.83, 0.08)), 0.095), (*opened((sd * 0.45, 1.77, 0.5)), 0.08),
                       (*opened((sd * 0.18, 1.77, 0.81)), 0.07)], 0.03)                    # the bone's edge
    s.blob('Jaw', opened((0, 1.8, 0.89)), (0.13, 0.05, 0.06), rotx(JAW_REST), 0.03)


def scoop(s, c, r, rot=np.eye(3), k=0.02):
    c, r = np.asarray(c, float), np.asarray(r, float)
    m = r.max() + 2 * k
    sl, P = s.box(c - m, c + m)
    q = (P - c) @ rot
    a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
    s.acc[sl] = -s._smax(-s.acc[sl], np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min()), k)


GULLET = (0, 1.8, -0.02)
def mouth(s):
    """Cuts the mouth out: the slit between the lips, the vault under the palate, the floor of the jaw, a gullet
    going down; then the tongue lying in it."""
    h = np.array(J['Jaw'])
    sl, P = s.box((-0.9, 1.3, -0.1), (0.9, 2.1, 1.15))
    lower = rotx(JAW_REST) @ np.array((0, 1, 0))
    top = (UPPER_Y - 0.035) - P[..., 1]
    low = (P - np.array(opened((0, UPPER_Y - 0.088, 0.4)))) @ lower
    web = 0.17 * np.clip((np.abs(P[..., 0]) - 0.28) / 0.14, 0, 1)                          # cheek skin across each corner
    wedge = np.minimum(np.minimum(top, low), P[..., 2] - (h[2] + 0.02 + web))
    s.acc[sl] = -s._smax(-s.acc[sl], wedge.astype(np.float32), 0.02)
    scoop(s, (0, 1.95, 0.36), (0.43, 0.1, 0.42), k=0.03)                                  # the palate
    scoop(s, opened((0, 1.875, 0.38)), (0.46, 0.075, 0.44), rotx(JAW_REST), 0.03)           # the floor
    scoop(s, GULLET, (0.3, 0.17, 0.24), rotx(30), 0.05)
    scoop(s, (0, 1.62, -0.13), (0.17, 0.22, 0.15), rotx(12), 0.05)
    # the tongue, folded forward from the front of the jaw as a toad's is, its tip lying back
    s.limb('Jaw', [(*opened((0, 1.8, 0.66)), 0.05), (*opened((0, 1.835, 0.42)), 0.062), (*opened((0, 1.84, 0.16)), 0.05)], 0.03)
    s.blob('Jaw', opened((0, 1.835, 0.42)), (0.21, 0.05, 0.33), rotx(JAW_REST), 0.02)
    s.carve([opened((0, 1.905, 0.66)), opened((0, 1.91, 0.42)), opened((0, 1.905, 0.16))], 0.012, 0.012)
    for sd in (-1, 1):                                                                     # ribs across the palate
        for z in (0.24, 0.4, 0.56):
            s.limb('Head', [(sd * 0.03, 2.062, z + 0.04, 0.012), (sd * 0.24, 2.045, z, 0.012)], 0.02)
        scoop(s, (sd * 0.095, 2.14, 0.97), (0.018, 0.016, 0.03), k=0.008)                 # nostril


WARTS = []                      # (centre, radius) of each, for the paint
def warts(s):
    """Rows of big ones down the back and scattered small ones; none on the face's front or the belly."""
    rng = np.random.default_rng(12)
    WARTS.clear()
    put = lambda p, r, b: (s.blob(b, p, (r, r, r), k=r * 0.45), WARTS.append((p, r)))
    def bone_at(p):
        return max(s.bone, key=lambda b: s.sample(s.bone[b], np.asarray(p)[None])[0])
    def far(p, r):
        return all(np.linalg.norm(p - q) > (r + rr) * 1.25 for q, rr in WARTS)
    for sd in (-1, 1):
        for i in range(6):                                                                 # the rows beside the spine
            p, n = s.hit((sd * (0.17 + 0.035 * math.sin(i * 2)), 3.0, -0.1 - 0.17 * i), (0, -1, 0.12))
            if p is not None:
                r = (0.058, 0.066, 0.05, 0.06, 0.046, 0.038)[i] * (1.0 if sd > 0 else 0.9)
                put(p - n * r * 0.3, r, bone_at(p))
    for count, rr in ((22, (0.03, 0.044)), (70, (0.015, 0.026))):
        got = tries = 0
        while got < count and tries < 1500:
            tries += 1
            a = rng.uniform(0, math.tau)
            o = np.array((math.cos(a) * 2.2, rng.uniform(0.5, 3.0), math.sin(a) * 2.2 - 0.3))
            p, n = s.hit(o, np.array((0, rng.uniform(0.7, 1.9), -0.4)) - o, 3.4)
            if p is None or (p[2] > 0.3 and 1.35 < p[1] < 2.2) or p[2] > 0.7 or (abs(p[0]) < 0.55 and p[2] > 0.2) or n[1] < -0.35 or p[1] < 0.3:
                continue
            r = rng.uniform(*rr)
            if far(p, r):
                put(p - n * r * 0.3, r, bone_at(p)); got += 1


FOLDS = [  # where, along which way the limb runs, how far, spacing (metres)
    ((0, 1.3, 0.55), (0, 1, 0.15), 0.4, 0.075), ((0, 0.95, 0.45), (0, 1, 0), 0.4, 0.085),
    ((0.6, 1.0, 0.0), (0.2, 1, 0), 0.26, 0.075), ((-0.6, 1.0, 0.0), (-0.2, 1, 0), 0.26, 0.075),
    ((1.04, 0.86, 0.1), (0.3, 1, -0.4), 0.16, 0.05), ((-1.04, 0.86, 0.1), (-0.3, 1, -0.4), 0.16, 0.05),
    ((0.9, 0.22, 0.47), (0.3, 1, -0.5), 0.12, 0.04), ((-0.9, 0.22, 0.47), (-0.3, 1, -0.5), 0.12, 0.04),
    ((0.67, 0.22, -0.74), (0.3, 1, 0.5), 0.13, 0.045), ((-0.67, 0.22, -0.74), (-0.3, 1, 0.5), 0.13, 0.045),
    ((0.6, 1.7, 0.1), (0, 1, 0), 0.2, 0.06), ((-0.6, 1.7, 0.1), (0, 1, 0), 0.2, 0.06)]


def sculpt(level=3):
    """level 1: the shapes, 2: with the mouth, 3: with warts and the skin's relief."""
    s = Sculpt(VOX, LO, HI, BONES)
    trunk(s); arms(s); legs(s); head(s)
    if level >= 2:
        drapes(s)
    if level >= 2:
        mouth(s)
        find_cave(s)
    if level >= 3:
        warts(s)
        before = s.acc.copy()
        roughen(s, FOLDS, SCALE, 0.9)
        s.acc = np.where(s.cave > 0, before, s.acc)                                       # but the mouth stays smooth inside
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.002)[None, :, None].astype(np.float32))
    return s


_CAVE = {}
def _lip_depth(p):
    """How far behind the lips' inner line a point is, metres; and its distance from the jaw's hinge."""
    q = p - np.array(J['Jaw'])
    far = np.hypot(q[..., 1], q[..., 2])
    lip = 0.88 * np.clip(1 - (np.abs(p[..., 0]) / (WIDE - 0.04)) ** 2.6, 0, 1) ** 0.5
    gullet = 0.4 * (1 - np.linalg.norm((p - (0, 1.72, -0.04)) / (0.44, 0.44, 0.36), axis=-1))      # behind the hinge
    return np.where(q[..., 2] > 0.02, lip - far, gullet), far


def find_cave(s):
    """The hollow of the mouth: the air behind the lips that joins the gullet, not the air over the face."""
    sl, P = s.box((-0.7, 1.3, -0.45), (0.7, 2.2, 1.0))
    air = (s.acc[sl] < 0) & (_lip_depth(P)[0] > 0.02)
    lab, _ = ndimage.label(air)
    i = tuple(((np.array((0, 1.9, 0.3)) - P[0, 0, 0]) / s.vox).round().astype(int))
    cave = ndimage.binary_dilation(lab == lab[i], iterations=2)
    s.cave = np.zeros(s.n, np.float32)
    s.cave[sl] = cave
    _CAVE['s'] = s


def in_mouth(p):
    """How deep inside the mouth a point of the skin is: 0 outside, towards 1 in the gullet. The tongue is always paler."""
    s = _CAVE['s']
    d, far = _lip_depth(p)
    d = np.where(s.sample(s.cave, p) > 0.4, 0.3 + 0.6 * np.clip(1 - far / 0.7, 0, 1), 0)
    d = np.where((p[:, 1] > UPPER_Y + 0.07) & (np.abs(p[:, 0]) > 0.3), 0, d)              # the cheek is thin there
    t = (p - np.array(opened((0, 1.835, 0.42)))) @ rotx(JAW_REST)
    tongue = (np.linalg.norm(t[:, [0, 2]] / (0.22, 0.36), axis=1) < 1) & (t[:, 1] > 0.0) & (t[:, 1] < 0.09) & (d > 0)
    return np.where(tongue, 0.06 + 0.5 * np.clip((0.3 - far) / 0.3, 0, 1), d)


def zones(p, n):
    """The sprite's light and shade, a slightly paler belly, blotches, warts and glands."""
    noise = sculpt_kit._smooth_noise(p, 0.16, 9) * 0.1 + sculpt_kit._smooth_noise(p, 0.05, 10) * 0.05
    under = np.clip(n[:, 2] * 0.55 - n[:, 1] * 0.55, -1, 1) + noise
    trunk_ = (np.abs(p[:, 0]) < 0.56) & (p[:, 1] < 1.78) & (p[:, 1] > 0.25) & (p[:, 2] > -0.35)
    pale = trunk_ & (under + np.random.default_rng(4).normal(0, 0.05, len(p)) > 0.26)
    # dark blotches, as a toad is patterned
    m = sculpt_kit._smooth_noise(p, 0.42, 21) + 0.35 * sculpt_kit._smooth_noise(p, 0.12, 22)
    blot = (m > 0.45) & (n[:, 1] > -0.6)
    from scipy.spatial import cKDTree
    c, r = np.array([w[0] for w in WARTS]), np.array([w[1] for w in WARTS])
    d, i = cKDTree(c).query(p)
    wart = d < r[i] * 1.02
    g = np.min([np.linalg.norm(((p - (sd * 0.47, 2.03, -0.2)) @ (roty(sd * 14) @ rotx(-26))) / (0.185, 0.16, 0.35), axis=1) for sd in (-1, 1)], 0)
    pores = sculpt_kit.cells(p, 0.075, 31)[0] > 0.012                                      # the gland: dark pits in olive
    gland = (g + noise < 0.93) & (n[:, 1] > -0.5) & pores
    # the drawing's hard light, painted on: acid yellow on what faces its right, near black on what faces away
    broad = sculpt_kit._smooth_noise(p, 0.3, 14) * 0.05 + np.random.default_rng(9).normal(0, 0.035, len(p))
    side = n @ (np.array((0.88, 0.3, 0.37)) / np.linalg.norm((0.88, 0.3, 0.37))) + broad
    brow = (n[:, 1] * 0.8 + n[:, 2] * 0.35 + broad) * ((p[:, 1] > 2.16) & (p[:, 2] > 0.28) & (np.abs(p[:, 0]) < 0.34))           # and on the brow
    side = np.maximum(side, brow)
    hollow = np.min([np.linalg.norm((p - EYES[k]) / (1.0, 0.9, 1.3), axis=1) for k in 'RL'], 0) < 0.18 + broad * 0.3
    return [('blot', blot | (side < -0.35)), ('pale', pale), ('half', side > 0.68), ('wart', wart | gland), ('lit', side > 0.84), ('blot', hollow)]


def body(order, outline):
    s = sculpt()
    m, v, f = finish(s, 'Toad', TRIS, DENSITY, outline, ramps=RAMPS, folds=FOLDS, scale=SCALE, lift=0.7, zones=zones,
                     dark=in_mouth)
    j, w, full = weights(s, v, f, order, soft=0.05)
    from scipy.spatial import cKDTree
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        return j[i], w[i]
    m.binder = binder
    lead = np.asarray(BONES)[full.argmax(1)]
    return m, s, {b: v[lead == b] for b in BONES}


# ===================================================================== teeth, eyes
def teeth(outline):
    """(upper teeth in Head space, lower teeth in Jaw space): a few long uneven fangs with gaps, as the drawing has."""
    bone = Material('toad_tooth', tile([(70, 74, 44), (104, 106, 62), (140, 140, 84), (172, 170, 108)], 3, spread=3.0), rough=0.6)
    rng = np.random.default_rng(8)
    up, lo = Mesh('TeethUp', outline), Mesh('TeethLow', outline)
    fangs = {False: {-0.82: 0.09, -0.6: 0.19, -0.4: 0.1, -0.2: 0.13, 0.04: 0.08, 0.2: 0.15, 0.42: 0.07, 0.62: 0.21, 0.85: 0.08},
             True: {-0.7: 0.08, -0.46: 0.13, -0.08: 0.06, 0.32: 0.07, 0.5: 0.12, 0.78: 0.06}}                       # along the lip: length, m
    for mesh, jaw in ((up, False), (lo, True)):
        arc = np.array(lip_arc(UPPER_Y - 0.09, FRONT - 0.06, WIDE - 0.07, 0.06, 41) if jaw else
                       lip_arc(UPPER_Y - 0.03, FRONT - 0.035, WIDE - 0.05, 0.06, 41))
        for at, ln in fangs[jaw].items():
            p = arc[int(round((at + 1) * 20))]
            d = np.array((-p[0] * 0.25 + rng.normal(0, 0.1), 1.0 if jaw else -1.0, rng.normal(0.0, 0.08)))
            if jaw:
                p, d = np.array(opened(p)), rotx(JAW_REST) @ d
            _horn(mesh, bone, p - np.array(J['Jaw' if jaw else 'Head']), d, 0.018 + 0.08 * ln, ln, curl=(0, 0, -0.35), n=5, sides=6)
    return up, lo


def eye_tex():
    """A golden eye with a level slit: 32x32, looked at along +z, wrapped by `eye`."""
    from PIL import Image
    y, x = np.mgrid[0:32, 0:32]
    u, v = (x - 15.5) / 15.5, (y - 15.5) / 15.5
    rad = np.hypot(u, v)
    rng = np.random.default_rng(2)
    ray = np.sin(np.arctan2(v, u) * 11) * 0.12 + rng.normal(0, 0.1, rad.shape)
    ring = np.array([(255, 246, 150), (246, 222, 84), (214, 176, 40), (150, 112, 20), (60, 44, 10), (10, 12, 4)])
    img = ring[np.clip((rad * 5.2 + ray).astype(int), 0, 5)]
    img[(np.abs(v) < 0.2 * np.sqrt(np.clip(1 - (u / 0.62) ** 2, 0, 1)) + 0.02) & (np.abs(u) < 0.62)] = (6, 5, 2)
    img[(np.abs(u + 0.3) < 0.09) & (np.abs(v + 0.36) < 0.09)] = (255, 255, 235)
    return Image.fromarray(img.astype(np.uint8))


def eye(outline):
    """An eyeball at its own origin, looking along +z."""
    mat = Material('toad_eye', eye_tex(), rough=0.35, emissive=(1.3, 1.3, 1.3), emissive_tex=True)
    m = Mesh('Eye', outline)
    segs, rings = 14, 9
    P = lambda i, j: EYE_R * np.array((math.sin(math.pi * j / rings) * math.cos(math.tau * i / segs),
                                       math.sin(math.pi * j / rings) * math.sin(math.tau * i / segs), math.cos(math.pi * j / rings)))
    uv = lambda p: (0.5 + 0.62 * p[0] / EYE_R * (1 if p[2] > 0 else 1.6) * 0.8, 0.5 - 0.62 * p[1] / EYE_R * (1 if p[2] > 0 else 1.6) * 0.8)
    clip = lambda t: (min(max(t[0], 0.01), 0.99), min(max(t[1], 0.01), 0.99))
    for j in range(rings):
        for i in range(segs):
            q = [P(i, j), P(i, j + 1), P(i + 1, j + 1), P(i + 1, j)]
            m.quad(mat, *q, *[clip(uv(c)) for c in q])
    return m
