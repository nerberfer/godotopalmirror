"""The Toad Leaper's sculpted body: one skin from the lips to the webbed toes, with a mouth that has an inside.

Drayton, Dec 21 2026, on the model before this (the sprite's drawing blown up like a balloon): "i dislike how blobby and
undefined it is, i dislike the lack of an inside of it's mouth". Kept from the drawing: the tall hunch on long arms, the
gaping maw with its uneven teeth, the folds under it, the eyes glowing on top of the head, the slate and yellow-green skin.
New, from real toads: a wide flat head with bony brow ridges, the big glands behind the eyes, a hanging throat, warts down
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
SIDE = {'Arm': (0.66, 1.42, 0.16), 'Fore': (1.0, 0.86, 0.26), 'Hand': (0.94, 0.2, 0.52),
        'Thigh': (0.4, 0.74, -0.62), 'Shin': (0.93, 0.7, -0.26), 'Foot': (0.66, 0.2, -0.8)}
TOES = (0.74, 0.06, -0.2)                                       # the ball of the hind foot
for _n, (_x, _y, _z) in SIDE.items():
    J[_n + 'R'], J[_n + 'L'] = (_x, _y, _z), (-_x, _y, _z)
BONES = ['Hips', 'Chest', 'Belly', 'Head', 'Throat', 'Jaw'] + [n + s for s in 'RL' for n in ('Arm', 'Fore', 'Hand', 'Thigh', 'Shin', 'Foot')]
JAW_REST = 24.0                                                 # degrees the mouth is open as sculpted
EYES = {'R': (0.45, 2.27, 0.46), 'L': (-0.45, 2.27, 0.46)}
EYE_R = 0.132

SKIN = [(5, 14, 4), (12, 25, 8), (23, 37, 20), (37, 51, 36), (54, 68, 50), (76, 90, 56), (106, 118, 58), (140, 149, 60), (176, 183, 72)]
PALE = [(14, 18, 8), (32, 36, 18), (56, 60, 34), (82, 84, 48), (108, 108, 62), (136, 134, 76), (162, 158, 92), (186, 180, 110), (208, 202, 134)]
WART = [(12, 12, 6), (26, 24, 12), (44, 38, 18), (66, 56, 26), (90, 74, 34), (114, 94, 44), (140, 116, 56), (164, 140, 72), (188, 166, 92)]
BLOT = [(3, 6, 3), (5, 10, 5), (8, 15, 7), (13, 22, 11), (20, 31, 16), (29, 41, 22), (42, 54, 28), (60, 72, 34), (88, 98, 44)]
GUM = [(14, 3, 9), (34, 7, 17), (66, 15, 30), (102, 28, 44), (146, 50, 64), (186, 84, 92)]
HORN = [(28, 24, 14), (52, 46, 28), (84, 76, 48), (120, 110, 74), (158, 148, 106)]
RAMPS = dict(skin=SKIN, pale=PALE, wart=WART, blot=BLOT, gum=GUM, horn=HORN)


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
    # the throat: a loose sack hung from the jaw
    s.blob('Throat', (0, 1.37, 0.48), (0.52, 0.24, 0.32), rotx(-24), 0.07)
    s.blob('Throat', (0, 1.2, 0.5), (0.38, 0.16, 0.2), k=0.06)


def arms(s):
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        a, f, h = 'Arm' + n, 'Fore' + n, 'Hand' + n
        s.blob(a, at(0.68, 1.42, 0.12), (0.22, 0.25, 0.23), rotz(sd * 24), 0.08)          # deltoid
        s.limb(a, [(*at(0.7, 1.38, 0.16), 0.17), (*at(0.99, 0.9, 0.25), 0.115)])
        s.blob(a, at(0.89, 1.14, 0.1), (0.095, 0.21, 0.1), rotz(sd * 31), 0.03)           # triceps
        s.blob(a, at(0.8, 1.17, 0.3), (0.09, 0.18, 0.08), rotz(sd * 31), 0.03)            # biceps
        s.blob(f, at(1.02, 0.87, 0.19), (0.085, 0.09, 0.085), k=0.03)                     # elbow
        s.limb(f, [(*at(1.0, 0.86, 0.26), 0.12), (*at(1.0, 0.66, 0.34), 0.155), (*at(0.95, 0.28, 0.5), 0.1)])
        s.blob(f, at(1.07, 0.66, 0.33), (0.09, 0.2, 0.12), rotx(-20), 0.03)
        s.limb(f, [(*at(0.92, 0.8, 0.36), 0.05), (*at(0.89, 0.3, 0.58), 0.035)], 0.02)
        # the hand: a broad pad, four thick fingers with knuckles, short webs
        s.blob(h, at(0.94, 0.11, 0.56), (0.15, 0.1, 0.16), k=0.05)
        c = np.array(at(0.94, 0.0, 0.56))
        tips = []
        for deg, ln, r in ((-58, 0.29, 0.056), (-16, 0.36, 0.062), (20, 0.35, 0.062), (62, 0.29, 0.056)):
            d = np.array((sd * math.sin(math.radians(deg)), 0, math.cos(math.radians(deg))))
            p = lambda t, y: tuple(c + d * t + (0, y, 0))
            s.limb(h, [(*p(0.08, 0.1), r), (*p(ln * 0.62, 0.105), r * 0.92), (*p(ln, 0.045), r * 0.72)], 0.02)
            s.blob(h, p(ln * 0.6, 0.12), (r * 1.08,) * 3, k=0.015)
            s.blob(h, p(ln, 0.045), (r * 1.05, 0.042, r * 1.05), k=0.015)
            s.claw(h, [(*p(ln + 0.02, 0.055), r * 0.55), (*p(ln + 0.12, 0.02), 0.01)])
            tips.append(c + d * ln * 0.62)
        for p, q in zip(tips, tips[1:]):
            s.blob(h, (p + q + c) / 3 + (0, 0.045, 0), (0.1, 0.022, 0.1), k=0.02)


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


UPPER_Y, FRONT, WIDE = 1.985, 0.95, 0.7                 # the upper lip: its height, how far forward, how far to the sides
def head(s):
    """A wide flat skull, a snout, bony ridges over the eyes, and the lower jaw hung open under it."""
    s.blob('Head', (0, 2.12, 0.2), (0.68, 0.21, 0.56), rotx(4), 0.08)
    s.limb('Head', [(0, 2.0, -0.12, 0.36), (0, 1.86, -0.32, 0.38)], 0.14)
    s.blob('Head', (0, 2.09, 0.62), (0.47, 0.14, 0.32), rotx(7), 0.06)
    up = lip_arc(UPPER_Y, FRONT, WIDE)
    s.limb('Head', [(*p, 0.066 + 0.012 * math.sin(i * 2.1)) for i, p in enumerate(up)], 0.04)
    for sd in (-1, 1):
        s.blob('Head', (sd * 0.44, 2.27, 0.27), (0.2, 0.165, 0.27), roty(sd * 12), 0.07)          # the eyes stand up out of the head
        s.limb('Head', [(sd * 0.14, 2.24, 0.8, 0.04), (sd * 0.28, 2.335, 0.66, 0.066), (sd * 0.44, 2.4, 0.53, 0.074),
                        (sd * 0.6, 2.375, 0.3, 0.066), (sd * 0.6, 2.26, 0.06, 0.05)], 0.035)     # the bony ridge over each eye
        s.limb('Head', [(sd * 0.32, 2.17, 0.62, 0.035), (sd * 0.48, 2.15, 0.58, 0.044), (sd * 0.62, 2.19, 0.4, 0.04)], 0.018)  # lower lid
        s.limb('Head', [(sd * 0.14, 2.24, 0.8, 0.04), (sd * 0.08, 2.15, 0.93, 0.034)], 0.03)      # ridge to the nostril
        s.blob('Head', (sd * 0.085, 2.13, 0.93), (0.055, 0.045, 0.045), k=0.02)
        s.blob('Head', (sd * 0.53, 2.03, -0.2), (0.19, 0.15, 0.37), roty(sd * 14) @ rotx(-26), 0.07)    # the poison gland
        s.blob('Head', (sd * 0.64, 1.96, 0.06), (0.1, 0.1, 0.16), k=0.04)                 # the jaw's hinge
        s.limb('Head', [(sd * 0.56, 2.1, 0.5, 0.035), (sd * 0.68, 2.06, 0.22, 0.045)], 0.03)      # cheekbone
    # the lower jaw, laid out shut and turned open
    lo = [opened(p) for p in lip_arc(UPPER_Y - 0.115, FRONT - 0.02, WIDE - 0.015, dip=-0.012)]
    s.limb('Jaw', [(*p, 0.06) for p in lo], 0.035)
    s.blob('Jaw', opened((0, 1.79, 0.37)), (0.6, 0.09, 0.48), rotx(JAW_REST), 0.06)
    for sd in (-1, 1):
        s.limb('Jaw', [(*opened((sd * 0.64, 1.83, 0.08)), 0.095), (*opened((sd * 0.53, 1.77, 0.5)), 0.08),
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
    wedge = np.minimum(np.minimum(top, low), P[..., 2] - (h[2] + 0.02))
    s.acc[sl] = -s._smax(-s.acc[sl], wedge.astype(np.float32), 0.02)
    scoop(s, (0, 1.95, 0.36), (0.5, 0.1, 0.42), k=0.03)                                  # the palate
    scoop(s, opened((0, 1.875, 0.38)), (0.53, 0.075, 0.44), rotx(JAW_REST), 0.03)           # the floor
    scoop(s, GULLET, (0.3, 0.17, 0.24), rotx(30), 0.05)
    scoop(s, (0, 1.62, -0.13), (0.17, 0.22, 0.15), rotx(12), 0.05)
    # the tongue, folded forward from the front of the jaw as a toad's is, its tip lying back
    s.limb('Jaw', [(*opened((0, 1.8, 0.66)), 0.05), (*opened((0, 1.835, 0.42)), 0.062), (*opened((0, 1.84, 0.16)), 0.05)], 0.03)
    s.blob('Jaw', opened((0, 1.835, 0.42)), (0.24, 0.05, 0.33), rotx(JAW_REST), 0.02)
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
    for count, rr in ((34, (0.03, 0.044)), (90, (0.015, 0.026))):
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
    ((1.0, 0.86, 0.3), (0.1, 1, -0.2), 0.16, 0.05), ((-1.0, 0.86, 0.3), (-0.1, 1, -0.2), 0.16, 0.05),
    ((0.94, 0.24, 0.5), (0, 1, -0.3), 0.12, 0.04), ((-0.94, 0.24, 0.5), (0, 1, -0.3), 0.12, 0.04),
    ((0.67, 0.22, -0.74), (0.3, 1, 0.5), 0.13, 0.045), ((-0.67, 0.22, -0.74), (-0.3, 1, 0.5), 0.13, 0.045),
    ((0.6, 1.7, 0.1), (0, 1, 0), 0.2, 0.06), ((-0.6, 1.7, 0.1), (0, 1, 0), 0.2, 0.06)]


def sculpt(level=3):
    """level 1: the shapes, 2: with the mouth, 3: with warts and the skin's relief."""
    s = Sculpt(VOX, LO, HI, BONES)
    trunk(s); arms(s); legs(s); head(s)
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
    lip = 0.88 * np.clip(1 - (np.abs(p[..., 0]) / 0.66) ** 2.6, 0, 1) ** 0.5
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
    d = np.where((p[:, 1] > UPPER_Y + 0.07) & (np.abs(p[:, 0]) > 0.36), 0, d)              # the cheek is thin there
    t = (p - np.array(opened((0, 1.835, 0.42)))) @ rotx(JAW_REST)
    tongue = (np.linalg.norm(t[:, [0, 2]] / (0.25, 0.36), axis=1) < 1) & (t[:, 1] > 0.0) & (t[:, 1] < 0.09) & (d > 0)
    return np.where(tongue, 0.06 + 0.5 * np.clip((0.3 - far) / 0.3, 0, 1), d)


def zones(p, n):
    """A pale belly, throat and inner arms; rusty warts and glands."""
    noise = sculpt_kit._smooth_noise(p, 0.16, 9) * 0.1 + sculpt_kit._smooth_noise(p, 0.05, 10) * 0.05
    under = np.clip(n[:, 2] * 0.55 - n[:, 1] * 0.55, -1, 1) + noise
    trunk_ = (np.abs(p[:, 0]) < 0.56) & (p[:, 1] < 1.78) & (p[:, 1] > 0.25) & (p[:, 2] > -0.35)
    pale = trunk_ & (under + np.random.default_rng(4).normal(0, 0.05, len(p)) > 0.26)
    # dark blotches down the back and bars across the limbs, as a toad is patterned
    m = sculpt_kit._smooth_noise(p, 0.42, 21) + 0.35 * sculpt_kit._smooth_noise(p, 0.12, 22)
    limb = np.abs(p[:, 0]) > 0.62
    bars = np.sin((p[:, 1] * 1.0 + p[:, 2] * 0.55 + 0.06 * m) * 17)
    blot = np.where(limb & (p[:, 1] < 1.35), bars > 0.35, m > 0.45) & (n[:, 1] > -0.6)
    from scipy.spatial import cKDTree
    c, r = np.array([w[0] for w in WARTS]), np.array([w[1] for w in WARTS])
    d, i = cKDTree(c).query(p)
    wart = d < r[i] * 1.02
    g = np.min([np.linalg.norm(((p - (sd * 0.53, 2.03, -0.2)) @ (roty(sd * 14) @ rotx(-26))) / (0.205, 0.17, 0.38), axis=1) for sd in (-1, 1)], 0)
    pores = sculpt_kit.cells(p, 0.075, 31)[0] > 0.012                                      # the gland: dark pits in olive
    gland = (g + noise < 0.93) & (n[:, 1] > -0.5) & pores
    return [('blot', blot), ('pale', pale), ('wart', wart | gland)]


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
    """(upper teeth in Head space, lower teeth in Jaw space): uneven little fangs round both lips, as the drawing has."""
    bone = Material('toad_tooth', tile([(120, 112, 74), (150, 140, 96), (180, 170, 120), (206, 198, 150)], 3, spread=3.0), rough=0.6)
    rng = np.random.default_rng(8)
    up, lo = Mesh('TeethUp', outline), Mesh('TeethLow', outline)
    for mesh, arc, jaw in ((up, lip_arc(UPPER_Y - 0.03, FRONT - 0.035, WIDE - 0.05, 0.06, 31), False),
                           (lo, lip_arc(UPPER_Y - 0.09, FRONT - 0.06, WIDE - 0.07, 0.06, 27), True)):
        for i, p in enumerate(arc[1:-1]):
            if rng.random() < 0.1:
                continue                                                                   # one lost
            big = i in ((6, 22) if not jaw else (8, 17))
            ln = 0.15 if big else rng.uniform(0.045, 0.095)
            d = np.array((-p[0] * 0.25 + rng.normal(0, 0.12), 1.0 if jaw else -1.0, rng.normal(0.0, 0.12)))
            p = np.array(p)
            if jaw:
                p, d = np.array(opened(p)), rotx(JAW_REST) @ d
            if big:
                _horn(mesh, bone, p - np.array(J['Jaw' if jaw else 'Head']), d, 0.03, ln, curl=(0, 0, -0.3), n=5, sides=6)
            else:
                _spike(mesh, bone, p - np.array(J['Jaw' if jaw else 'Head']), d, 0.02, ln)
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
    mat = Material('toad_eye', eye_tex(), rough=0.35, emissive=(1.5, 1.5, 1.5), emissive_tex=True)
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
