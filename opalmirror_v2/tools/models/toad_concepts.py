"""Three directions for the Toad Leaper (Dec 22 2026; Drayton: "it looks unnatural as is and should be reworked to mesh with
the rest of the game better"). `python3 toad_concepts.py OUT_DIR [horned moss brood] [--open]` writes toad_<name>[_open].glb there:
still figures to look at, no skeleton or clips.

All three share a real toad's build in place of the upright one: low and wide, no neck, the back falling from the eyes to
the rump, elbows out, hind legs folded against the flanks. Each has one dark skin, one accent colour and one thing to look at.

    horned   a horned frog: spikes over the eyes, a mouth as wide as its body, black-edged rust blotches
    moss     cracked stone and moss grown over its back, with the Grotto's glowing mushrooms
    brood    a Surinam toad: glowing eggs sunk in pits all over its back
"""
import math
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import sculpt_kit
from glb_kit import Material, Mesh, Node, write_glb
from opalbuster_head import _at, _basis_y, _horn, rotx, roty, rotz, tile
from sculpt_kit import Sculpt, cells, finish, roughen
from toad_body import eye_tex, scoop

sculpt_kit.DOMAIN = ((-1.6, -0.1, -1.6), (1.6, 2.1, 1.5))
LO, HI, VOX = (-1.6, -0.05, -1.5), (1.6, 2.0, 1.45), 0.0125
OUTLINE = 0.02
HINGE = np.array((0, 0.98, 0.02))                    # the jaw's
noise = sculpt_kit._smooth_noise

RAMPS = {
    'horned': dict(
        skin=[(4, 10, 12), (7, 18, 20), (11, 28, 30), (17, 42, 41), (27, 58, 54), (42, 78, 68), (66, 102, 84), (100, 132, 104)],
        accent=[(36, 9, 7), (60, 15, 9), (90, 24, 11), (124, 37, 13), (160, 55, 17), (190, 78, 26), (214, 108, 44), (232, 144, 76)],
        edge=[(3, 5, 7), (4, 8, 10), (6, 12, 14), (9, 17, 19), (12, 23, 25)],
        pale=[(44, 34, 26), (76, 60, 44), (112, 92, 66), (146, 124, 88), (178, 156, 112), (204, 186, 138), (224, 210, 166)]),
    'moss': dict(
        skin=[(7, 11, 14), (13, 20, 24), (21, 31, 35), (32, 45, 47), (47, 62, 61), (66, 82, 77), (90, 106, 96), (120, 134, 118)],
        accent=[(15, 30, 9), (26, 50, 13), (42, 76, 18), (62, 104, 24), (88, 134, 34), (118, 162, 48), (150, 188, 70)],
        stone=[(16, 16, 22), (24, 25, 32), (34, 35, 43), (46, 48, 56), (59, 62, 69), (73, 77, 82), (88, 92, 95), (104, 108, 107), (122, 126, 121), (142, 145, 136)],
        edge=[(5, 7, 9), (8, 11, 14), (12, 16, 19)],
        pale=[(26, 32, 32), (44, 53, 50), (66, 77, 70), (92, 104, 91), (120, 131, 112), (148, 157, 134)]),
    'brood': dict(
        skin=[(8, 7, 14), (14, 12, 24), (22, 19, 36), (33, 28, 51), (47, 40, 67), (66, 55, 86), (91, 76, 108), (122, 104, 134)],
        accent=[(52, 14, 16), (84, 24, 20), (124, 40, 26), (164, 64, 36), (200, 96, 52), (226, 134, 80)],
        edge=[(8, 4, 10), (14, 7, 16), (22, 11, 23)],
        pale=[(48, 34, 46), (78, 57, 68), (112, 86, 92), (146, 118, 116), (178, 150, 140), (204, 180, 164)]),
}
GUM = [(10, 4, 8), (26, 7, 13), (54, 13, 22), (96, 26, 38), (142, 48, 58), (180, 78, 82)]
for r in RAMPS.values():
    r['gum'] = GUM


def jawed(p, deg):
    return tuple(HINGE + rotx(deg) @ (np.asarray(p, float) - HINGE))


def lip(x, kind):
    """How high the line of the mouth runs: a wide frown."""
    return 1.05 - (0.27 if kind == 'horned' else 0.22) * np.abs(x / 0.72) ** 1.8


def body(s, kind):
    w = {'horned': 1.0, 'moss': 1.0, 'brood': 1.08}[kind]
    hump = {'horned': 0.0, 'moss': 0.1, 'brood': 0.12}[kind]
    s.blob('Chest', (0, 0.74, -0.08), (0.74 * w, 0.5, 0.66), rotx(-14), 0.1)
    s.blob('Chest', (0, 1.0 + hump, -0.3), (0.56 * w, 0.34 + hump * 0.4, 0.55), rotx(-24), 0.12)      # the back, highest behind the eyes
    s.blob('Hips', (0, 0.6, -0.74), (0.55 * w, 0.4, 0.5), rotx(-22), 0.12)
    s.blob('Hips', (0, 0.4, -1.08), (0.24, 0.17, 0.2), k=0.12)
    s.blob('Belly', (0, 0.4, 0.05), (0.72 * w, 0.34, 0.66), k=0.1)                                     # resting on the floor
    for sd in (-1, 1):
        s.blob('Belly', (sd * 0.56 * w, 0.48, -0.12), (0.26, 0.32, 0.44), k=0.06)                      # flanks bulging between the legs
        s.blob('Hips', (sd * 0.17, 0.93, -0.72), (0.08, 0.09, 0.24), rotx(-38) , 0.07)                 # the angular hump of the pelvis
        s.limb('Chest', [(sd * 0.56, 1.12, -0.02, 0.1), (sd * 0.6, 0.96, -0.38, 0.09), (sd * 0.5, 0.78, -0.75, 0.06)], 0.05)   # a fold down each side


def arms(s):
    """Short and bowed: the elbow out at the side, the hand turned in, as if doing a press-up."""
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        a, f, h = 'Arm' + n, 'Fore' + n, 'Hand' + n
        low = 0.0 if sd > 0 else 0.05                                                                 # one hand set a little ahead of the other
        s.limb(a, [(*at(0.6, 0.66, 0.28), 0.2), (*at(0.86, 0.55, 0.27), 0.165), (*at(1.06, 0.5, 0.24), 0.125)], 0.06)
        s.blob(f, at(1.09, 0.49, 0.22), (0.1, 0.1, 0.1), k=0.03)
        s.limb(f, [(*at(1.07, 0.48, 0.27), 0.12), (*at(1.06, 0.35, 0.42 + low), 0.15), (*at(1.0, 0.14, 0.62 + low), 0.085)], 0.035)
        s.blob(f, at(1.13, 0.4, 0.36 + low), (0.07, 0.15, 0.12), rotx(-40), 0.03)
        c = np.array(at(0.98, 0.0, 0.66 + low))
        s.blob(h, c + (0, 0.08, 0), (0.11, 0.075, 0.11), k=0.03)
        for deg, ln, r in ((-96, 0.24, 0.044), (-52, 0.33, 0.05), (-10, 0.34, 0.05), (34, 0.28, 0.044)):
            digit(s, h, c, sd, deg, ln, r)


def digit(s, b, c, sd, deg, ln, r):
    d = np.array((sd * math.sin(math.radians(deg)), 0, math.cos(math.radians(deg))))
    p = lambda t, y: tuple(c + d * t + (0, y, 0))
    s.limb(b, [(*p(0.05, 0.08), r * 1.15), (*p(ln * 0.5, 0.095), r), (*p(ln, 0.036), r * 0.7)], 0.014)
    s.blob(b, p(ln, 0.036), (r * 1.05, 0.036, r * 1.05), k=0.01)


def legs(s):
    """Folded: the knee stands up beside the flank, the shin runs back, the long foot lies forward again under it."""
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        t, h, f = 'Thigh' + n, 'Shin' + n, 'Foot' + n
        s.limb(t, [(*at(0.42, 0.46, -0.82), 0.25), (*at(0.78, 0.56, -0.56), 0.24), (*at(1.03, 0.6, -0.3), 0.15)], 0.04)
        s.blob(t, at(0.8, 0.68, -0.56), (0.17, 0.12, 0.3), roty(sd * 42), 0.03)                         # the leaping muscle
        s.blob(h, at(1.06, 0.6, -0.25), (0.12, 0.13, 0.12), k=0.02)                                    # knee
        s.limb(h, [(*at(1.08, 0.5, -0.32), 0.12), (*at(1.02, 0.36, -0.58), 0.14), (*at(0.84, 0.17, -0.94), 0.085)], 0.022)
        s.blob(f, at(0.82, 0.13, -0.97), (0.1, 0.11, 0.1), k=0.03)
        s.limb(f, [(*at(0.84, 0.1, -0.9), 0.085), (*at(1.0, 0.09, -0.55), 0.085), (*at(1.14, 0.085, -0.28), 0.095)], 0.02)
        c = np.array(at(1.14, 0.0, -0.26))
        for deg, ln, r in ((-32, 0.22, 0.04), (-6, 0.33, 0.046), (20, 0.4, 0.05), (45, 0.36, 0.046), (72, 0.24, 0.04)):
            digit(s, f, c, sd, deg, ln, r)
            d = np.array((sd * math.sin(math.radians(deg + 13)), 0, math.cos(math.radians(deg + 13))))
            if deg < 70:
                s.blob(f, c + d * ln * 0.45 + (0, 0.035, 0), (0.08, 0.018, 0.08), k=0.018)              # the web


EYE = np.array((0.43, 1.3, 0.5))
EYE_R = 0.13
def head(s, kind, gape):
    """No neck: a broad wedge whose mouth runs from flank to flank. Upper and lower jaws are cut apart by `mouth`."""
    J = lambda p: jawed(p, gape)
    R = rotx(gape)
    s.blob('Head', (0, 1.06, 0.36), (0.7, 0.25, 0.66), rotx(5), 0.08)
    s.blob('Head', (0, 1.13, 0.7), (0.46, 0.15, 0.32), rotx(14), 0.07)                                  # snout
    s.limb('Head', [(-0.64, 0.9, 0.24, 0.1), (-0.54, 0.98, 0.66, 0.095), (-0.24, 1.075, 0.95, 0.08), (0.24, 1.075, 0.95, 0.08), (0.54, 0.98, 0.66, 0.095),
                    (0.64, 0.9, 0.24, 0.1)], 0.05)                                                      # the upper lip's edge
    s.blob('Jaw', J((0, 0.86, 0.38)), (0.68, 0.2, 0.62), R, 0.06)
    s.limb('Jaw', [(*J((-0.6, 0.76, 0.22)), 0.1), (*J((-0.5, 0.85, 0.66)), 0.085), (*J((-0.22, 0.95, 0.92)), 0.075), (*J((0.22, 0.95, 0.92)), 0.075),
                   (*J((0.5, 0.85, 0.66)), 0.085), (*J((0.6, 0.76, 0.22)), 0.1)], 0.04)
    s.blob('Throat', J((0, 0.68, 0.46)), (0.54, 0.22, 0.42), R, 0.09)                                    # the loose sac
    s.blob('Throat', (0, 0.6, 0.42), (0.6, 0.26, 0.34), k=0.1)
    for sd in (-1, 1):
        e = EYE * (sd, 1, 1)
        s.blob('Head', e + (-sd * 0.03, -0.03, -0.06), (0.2, 0.19, 0.22), k=0.05)                       # the eye's dome
        s.blob('Head', (sd * 0.5, 1.2, 0.02), (0.16, 0.13, 0.3), roty(sd * 12) @ rotx(-14), 0.03)       # the poison gland
        s.blob('Head', (sd * 0.1, 1.19, 0.95), (0.05, 0.035, 0.045), k=0.04)
    return J


def lids(s, kind):
    """After the sockets: a heavy lid over each eye, sloping down to the nose, and a rim under it."""
    for sd in (-1, 1):
        e = EYE * (sd, 1, 1)
        scoop(s, e + (sd * 0.05, 0.0, 0.07), (EYE_R * 0.97,) * 3, k=0.012)
        up = 0.02 if kind == 'brood' else 0.0
        s.limb('Head', [(*(e + (-sd * 0.2, -0.05, 0.2)), 0.05), (*(e + (-sd * 0.1, 0.035 + up, 0.17)), 0.066), (*(e + (sd * 0.02, 0.09 + up, 0.15)), 0.072),
                        (*(e + (sd * 0.13, 0.12 + up, 0.08)), 0.068), (*(e + (sd * 0.2, 0.08, -0.04)), 0.045)], 0.02)
        s.limb('Head', [(*(e + (-sd * 0.12, -0.08, 0.15)), 0.03), (*(e + (sd * 0.03, -0.145, 0.14)), 0.036), (*(e + (sd * 0.17, -0.1, 0.03)), 0.03)], 0.018)


def muzzle(p):
    """How far inside the head's own outline, seen from above, a point is (metres, roughly)."""
    return 0.74 * (1 - np.hypot(p[..., 0] / 0.76, (p[..., 2] - 0.3) / 0.82))


FULL = {}
def mouth(s, kind, gape):
    """Cuts the jaws apart and hollows them; keeps the head as it was in FULL, so the paint knows what is inside."""
    keep = s.acc.copy()
    for k in (0.3, 0.6):                                                                              # what the gap spans
        s.blob('Jaw', jawed((0, 0.95, 0.38), gape * k), (0.68, 0.17, 0.62), rotx(gape * k), 0.03)
    FULL['s'], FULL['acc'] = s, s.acc.copy()
    s.acc = keep
    sl, P = s.box((-1.0, 0.1, -0.05), (1.0, 1.4, 1.3))
    top = lip(P[..., 0], kind)
    z = P[..., 2] - HINGE[2]
    low = top - 0.028 - np.maximum(z, 0) * math.tan(math.radians(gape))
    back = z - 0.12 - 0.12 * np.clip((np.abs(P[..., 0]) - 0.35) / 0.3, 0, 1)
    wedge = np.minimum(np.minimum(top - P[..., 1], P[..., 1] - low), back)
    wedge = np.minimum(wedge, muzzle(P))                                                               # the head only, not the arms beside it
    if gape < 6:                                                                                       # shut: only a line between the lips
        wedge = np.minimum(wedge, 0.075 - FULL['acc'][sl])
    s.acc[sl] = -s._smax(-s.acc[sl], wedge.astype(np.float32), 0.012)
    if gape < 6:
        return
    scoop(s, (0, 0.99, 0.46), (0.5, 0.11, 0.42), k=0.03)
    scoop(s, jawed((0, 0.93, 0.48), gape), (0.5, 0.1, 0.4), rotx(gape), 0.03)
    scoop(s, (0, 0.85, 0.14), (0.36, 0.2, 0.26), k=0.05)
    J = lambda p: jawed(p, gape)
    s.limb('Jaw', [(*J((0, 0.85, 0.74)), 0.06), (*J((0, 0.9, 0.5)), 0.085), (*J((0, 0.9, 0.22)), 0.07)], 0.03)
    s.blob('Jaw', J((0, 0.89, 0.48)), (0.24, 0.07, 0.32), rotx(gape), 0.02)
    s.carve([J((0, 0.98, 0.72)), J((0, 0.985, 0.3))], 0.012, 0.012)


def inside(p):
    s = FULL['s']
    d = s.sample(FULL['acc'], p) - 0.05
    ok = (d > 0) & (muzzle(p) > 0.03) & (p[:, 2] > 0.0) & (p[:, 1] < lip(p[:, 0], 'x') + 0.12) & (p[:, 1] > 0.3)
    deep = np.clip(1 - (p[:, 2] - 0.1) / 0.6, 0, 1)
    return np.where(ok, 0.05 + 0.75 * deep, 0)


SPOTS = []
def warts(s, seed, count, sizes, lowest=0.55):
    """A few big ones in loose rows, not a rash."""
    rng = np.random.default_rng(seed)
    got = 0
    for _ in range(4000):
        if got >= count:
            break
        x, z = rng.uniform(-0.85, 0.85), rng.uniform(-1.1, 0.35)
        p, n = s.hit((x * 1.5, 2.2, z), np.array((-x * 0.5, -1.4, 0)), 2.4)
        if p is None or p[1] < lowest or n[1] < 0.1:
            continue
        r = rng.uniform(*sizes)
        if any(np.linalg.norm(p - q) < (r + rr) * 1.35 for q, rr in SPOTS) or min(np.linalg.norm(p - EYE * (k, 1, 1)) for k in (-1, 1)) < 0.27:
            continue
        s.blob('Chest', p - n * r * 0.25, (r, r, r), k=r * 0.4)
        SPOTS.append((p, r)); got += 1


def near_spot(p, k=1.0):
    if not SPOTS:
        return np.zeros(len(p), bool)
    from scipy.spatial import cKDTree
    d, i = cKDTree([q for q, _ in SPOTS]).query(p)
    return d < np.array([r for _, r in SPOTS])[i] * k


def under(p, n):
    """The pale throat and belly."""
    return (n[:, 1] * -0.7 + n[:, 2] * 0.35 + 0.1 * noise(p, 0.12, 9) > 0.12) & (p[:, 1] < 0.86 - 0.35 * np.abs(p[:, 0])) & (np.abs(p[:, 0]) < 0.72) & (p[:, 2] > -0.3)


# ===================================================================== the parts laid on
def eyes(col=None):
    tex = eye_tex()
    if col is not None:                                                                                # the same eye in another colour
        a = np.asarray(tex).astype(float)
        g = a.max(-1, keepdims=True) / 255
        a = np.where(g > 0.2, np.array(col) * g ** 1.2 + 255 * np.clip(g - 0.92, 0, 1) * 2, a)
        from PIL import Image
        tex = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    mat = Material('toad_eye', tex, rough=0.3, emissive=(1.0, 1.0, 1.0), emissive_tex=True)
    m = Mesh('Eye', 0.0)
    segs, rings = 16, 10
    P = lambda i, j: EYE_R * np.array((math.sin(math.pi * j / rings) * math.cos(math.tau * i / segs),
                                       math.sin(math.pi * j / rings) * math.sin(math.tau * i / segs), math.cos(math.pi * j / rings)))
    uv = lambda p: tuple(np.clip((0.5 + 0.56 * p[0] / EYE_R, 0.5 - 0.56 * p[1] / EYE_R) if p[2] > 0 else (0.99, 0.5), 0.01, 0.99))
    for j in range(rings):
        for i in range(segs):
            q = [P(i, j), P(i, j + 1), P(i + 1, j + 1), P(i + 1, j)]
            m.quad(mat, *q, *[uv(c) for c in q])
    return m


def teeth(s, kind, gape):
    bone = Material('toad_tooth', tile([(92, 78, 60), (134, 118, 88), (176, 160, 120), (212, 198, 156)], 3, spread=3.0), rough=0.5)
    m = Mesh('Teeth', 0.008)
    up = {-62: 0.1, -50: 0.17, -39: 0.09, -27: 0.13, -13: 0.07, 6: 0.1, 18: 0.08, 31: 0.18, 43: 0.1, 57: 0.13}
    lo = {-54: 0.09, -34: 0.2, -20: 0.08, 2: 0.07, 24: 0.1, 37: 0.17, 52: 0.08}
    if gape < 6:
        up, lo = {}, {-46: 0.24, 44: 0.19}
    for jaw, row in ((False, up), (True, lo)):
        for deg, ln in row.items():
            a = math.radians(deg)
            e = np.array((0.66 * math.sin(a), 0, 0.28 + 0.66 * math.cos(a)))                            # from the front, round the lips
            y = lip(e[0], kind) - (0.05 if jaw else -0.03)
            o = np.array((e[0] * 2, y, 0.28 + (e[2] - 0.28) * 2))
            d = np.array((0, y, 0.28)) - o
            if jaw:
                o, d = np.array(jawed(o, gape)), rotx(gape) @ d
            p, n = s.hit(o, d, 2.2)
            if p is None:
                continue
            d = d / np.linalg.norm(d)
            inset = 0.055 if gape > 6 else 0.012
            dirn = np.array((0, 1.0, 0)) if jaw else np.array((0, -1.0, 0))
            dirn = (rotx(gape) @ dirn if jaw else dirn) - d * (0.15 if gape > 6 else 0.3)
            _horn(m, bone, p + d * inset, dirn, 0.016 + 0.13 * ln, ln, curl=d * 0.35, n=5, sides=6)
    return m


def mushrooms(s, tops):
    dark = Material('cap_dark', tile([(18, 92, 96), (26, 128, 126), (40, 168, 158), (72, 206, 190)], 5), rough=0.5, emissive=(0.55, 0.55, 0.55), emissive_tex=True)
    gill = Material('cap_gill', color=(0.62, 1.0, 0.93, 1), rough=0.5, emissive=(0.5, 0.95, 0.85))
    stem = Material('cap_stem', tile([(118, 128, 112), (150, 158, 138), (180, 186, 164)], 6), rough=0.8)
    m = Mesh('Mushrooms', 0.012)
    rng = np.random.default_rng(5)
    for (x, z), count, size in tops:
        for i in range(count):
            q = np.array((x, z)) + rng.normal(0, 0.075, 2) * (i > 0)
            p, n = s.hit((q[0], 2.0, q[1]), (0, -1, 0), 2)
            if p is None:
                continue
            r = size * (1.0 if i == 0 else rng.uniform(0.35, 0.7))
            h = r * rng.uniform(1.5, 2.2)
            B = _at(p - n * 0.02, _basis_y(n * 0.7 + np.array((rng.normal(0, 0.25), 0.8, rng.normal(0, 0.25)))))
            m.lathe(stem, [(r * 0.26, 0), (r * 0.19, h * 0.6), (r * 0.22, h)], 7, B)
            m.lathe(gill, [(r * 0.22, h * 0.93), (r * 0.94, h * 0.9)], 11, B, cap_bottom=False, cap_top=False)
            m.lathe(dark, [(r * 0.94, h * 0.89), (r, h * 0.97), (r * 0.8, h + r * 0.34), (r * 0.42, h + r * 0.56), (0.0, h + r * 0.62)], 11, B, cap_bottom=False, cap_top=False)
    return m


PITS = []
def pits(s):
    """Craters with swollen rims over the back, shoulders and round the glands, an egg to go in each."""
    rng = np.random.default_rng(21)
    base = s.acc.copy()
    for r0, r1, count in ((0.105, 0.13, 9), (0.075, 0.1, 18), (0.05, 0.065, 26)):
        got = 0
        for _ in range(3000):
            if got >= count:
                break
            x, z = rng.uniform(-0.95, 0.95), rng.uniform(-1.05, 0.34)
            p, n = s.hit((x * 1.7, 2.2, z + 0.25), np.array((-x * 0.7, -1.4, -0.25)), 2.6)
            r = rng.uniform(r0, r1)
            if p is None or p[1] < 0.72 or n[1] < 0.05 or min(np.linalg.norm(p - EYE * (k, 1, 1)) for k in (-1, 1)) < 0.2 + r:
                continue
            if any(np.linalg.norm(p - q) < (r + rr) * 1.28 for q, _, rr in PITS):
                continue
            PITS.append((p, n, r)); got += 1
    for p, n, r in PITS:
        s.blob('Chest', p - n * r * 0.35, (r * 1.42, r * 1.0, r * 1.42), _basis_y(n), r * 0.35)
    for p, n, r in PITS:
        scoop(s, p + n * r * 0.28, (r * 0.98, r * 0.95, r * 0.98), _basis_y(n), 0.012)


def egg_tex():
    """An egg lit from within, something curled up in it."""
    from PIL import Image
    y, x = np.mgrid[0:24, 0:24]
    u, v = (x - 11.5) / 11.5, (y - 11.5) / 11.5
    rad = np.hypot(u + 0.12, v + 0.15)
    ring = np.array([(255, 226, 130), (255, 192, 78), (246, 146, 40), (214, 98, 24), (156, 54, 18), (96, 26, 16)])
    img = ring[np.clip((rad * 5.2).astype(int), 0, 5)]
    curl = np.abs(np.hypot(u - 0.05, v - 0.02) - 0.33) < 0.12
    a = np.arctan2(v - 0.02, u - 0.05)
    img[curl & (a > -2.2) & (a < 1.6)] = (92, 26, 14)
    img[np.hypot(u + 0.13, v + 0.27) < 0.19] = (52, 12, 10)
    return Image.fromarray(img.astype(np.uint8))


def eggs():
    mat = Material('toad_egg', egg_tex(), rough=0.2, emissive=(1.0, 1.0, 1.0), emissive_tex=True)
    m = Mesh('Eggs', 0.0)
    rng = np.random.default_rng(4)
    for p, n, r in PITS:
        if rng.random() < 0.12:
            continue                                                                                   # hatched: an empty pit
        q = r * 0.84
        B = _basis_y(n) @ roty(rng.uniform(0, 360))
        c = p + n * r * -0.05
        segs, rings = 10, 4
        V = lambda i, j: c + B @ (q * np.array((math.sin(1.9 * j / rings) * math.cos(math.tau * i / segs), math.cos(1.9 * j / rings),
                                                math.sin(1.9 * j / rings) * math.sin(math.tau * i / segs))))
        U = lambda i, j: (0.5 + 0.48 * j / rings * math.cos(math.tau * i / segs), 0.5 + 0.48 * j / rings * math.sin(math.tau * i / segs))
        for j in range(rings):
            for i in range(segs):
                k = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                m.quad(mat, *[V(*e) for e in k], *[U(*e) for e in k])
    return m


# ===================================================================== the three
def horned(s):
    for sd in (-1, 1):
        e = EYE * (sd, 1, 1)
        s.limb('Head', [(*(e + (sd * 0.06, 0.1, 0.04)), 0.1), (*(e + (sd * 0.13, 0.24, 0.05)), 0.062), (*(e + (sd * 0.24, 0.4, 0.0)), 0.02)], 0.04)   # the horn over each eye
        for i, (x, y, z, r) in enumerate(((0.66, 1.1, 0.12, 0.06), (0.7, 1.0, -0.08, 0.055), (0.72, 0.9, -0.28, 0.05), (0.68, 0.8, -0.5, 0.042))):
            p, n = s.hit((sd * 1.6, y + 0.1, z), (-sd, 0, 0), 2)                                       # a fringe of spikes along each side
            if p is not None:
                s.limb('Chest', [(*(p - n * 0.03), r * 1.3), (*(p + np.array((sd * 0.16, 0.09, -0.03)) * r / 0.055), r * 0.25)], 0.03)
    s.limb('Head', [(0, 1.23, 0.86, 0.05), (0, 1.31, 0.9, 0.02)], 0.03)
    for i in range(9):                                                                                  # the crest down its spine
        z = 0.2 - 0.14 * i
        p, n = s.hit((0, 2.1, z), (0, -1, 0), 2)
        if p is not None:
            r = 0.05 + 0.018 * math.sin(math.pi * i / 8)
            s.limb('Chest', [(*(p - n * 0.02), r * 1.2), (*(p + n * r * 1.9 + (0, 0, -0.05)), r * 0.25)], 0.03)
    warts(s, 3, 26, (0.03, 0.055))


def horned_zones(p, n):
    q = p.copy(); q[:, 0] = np.abs(q[:, 0]) + 0.05 * noise(p, 0.3, 31)                                 # nearly the same on both sides
    q += 0.05 * np.stack([noise(p, 0.18, 32 + i) for i in range(3)], 1)
    e, i, _ = cells(q, 0.44, 77)
    on = (np.random.default_rng(8).random(int(i.max()) + 1) < 0.52)[i]
    leg = p[:, 1] < 0.12
    blotch, pale = on & (e > 0.05) & ~leg, under(p, n)
    ring = on & (e > 0.012) & (e <= 0.05) & ~leg
    tip = np.min([np.linalg.norm(p - (EYE * (sd, 1, 1) + (sd * 0.24, 0.4, 0.0)), axis=1) for sd in (-1, 1)], 0) < 0.2
    spine = (np.abs(p[:, 0] + 0.015 * noise(p, 0.1, 5)) < 0.035) & (n[:, 1] > 0.1) & (p[:, 1] > 0.6)
    bars = pale & (cells(p, 0.17, 78)[0] < 0.018)
    return [('accent', blotch), ('edge', ring), ('pale', pale), ('edge', bars), ('pale', spine | tip)]


def moss(s):
    rng = np.random.default_rng(14)
    spots = [(0, 0.1, 0.25, 0.2), (-0.3, -0.12, 0.25, 0.22), (0.32, -0.16, 0.27, 0.23), (0.02, -0.32, 0.26, 0.24), (-0.5, -0.45, 0.25, 0.22),
             (0.5, -0.52, 0.24, 0.22), (-0.13, -0.68, 0.25, 0.22), (0.24, -0.8, 0.2, 0.18), (-0.38, -0.86, 0.19, 0.17), (-0.63, -0.14, 0.18, 0.2), (0.66, -0.18, 0.18, 0.2),
             (0.02, -1.02, 0.18, 0.15)]
    for i, (x, z, a, b) in enumerate(spots):
        p, n = s.hit((x * 1.6, 2.1, z + 0.1), np.array((-x * 0.6, -1.0, -0.1)), 2.4)
        if p is not None:
            s.slab('Chest', p, n + rng.normal(0, 0.12, 3), (a, b), rng.uniform(0.07, 0.14), 11 + i, sides=6, up=(0, 0, 1), depth=0.22)
    for sd in (-1, 1):
        e = EYE * (sd, 1, 1)
        s.slab('Head', e + (sd * 0.0, 0.16, -0.03), (sd * 0.15, 1, 0.12), (0.17, 0.17), 0.06, 40 + sd, sides=5, up=(0, 0, 1), depth=0.1)     # stone brows
        p, n = s.hit((sd * 2, 0.75, -0.3), (-sd, -0.05, 0), 2, bone='Shin' + ('R' if sd > 0 else 'L'))
        if p is not None:
            s.slab('Shin' + ('R' if sd > 0 else 'L'), p, (sd, 0.8, 0.5), (0.13, 0.13), 0.05, 50 + sd, sides=5, depth=0.12)                    # and knees
        p, n = s.hit((sd * 2, 0.5, 0.25), (-sd, 0, 0), 2)
        s.slab('Fore' + ('R' if sd > 0 else 'L'), p, (sd, 0.5, 0.2), (0.12, 0.11), 0.045, 60 + sd, sides=5, depth=0.1)
    warts(s, 6, 14, (0.03, 0.05))


def moss_zones(s):
    def zones(p, n):
        i = np.clip(np.round((p - n * 0.6 * s.vox - s.lo) / s.vox).astype(int), 0, s.n - 1)
        plate = s.plate[i[:, 0], i[:, 1], i[:, 2]] > 0
        up = n[:, 1] + 0.16 * noise(p, 0.16, 12) + 0.1 * noise(p, 0.05, 13)
        patch = noise(p, 0.45, 15)
        grown = (up > 0.72 - 0.12 * patch) & (p[:, 1] > 0.5) & (p[:, 2] < 0.75) & (patch > -0.6)
        return [('stone', plate), ('pale', under(p, n) & ~plate), ('accent', grown)]
    return zones


def brood_zones(p, n):
    from scipy.spatial import cKDTree
    d, i = cKDTree([q for q, _, _ in PITS]).query(p)
    r = np.array([r for _, _, r in PITS])[i]
    rim, hole = (d < r * 1.32), (d < r * 0.98)
    return [('pale', under(p, n)), ('accent', rim), ('edge', hole)]


def build(kind, gape):
    SPOTS.clear(); PITS.clear()
    s = Sculpt(VOX, LO, HI, ['Hips', 'Chest', 'Belly', 'Head', 'Throat', 'Jaw'] + [n + k for k in 'RL' for n in ('Arm', 'Fore', 'Hand', 'Thigh', 'Shin', 'Foot')])
    body(s, kind); arms(s); legs(s); head(s, kind, gape)
    if kind == 'brood':
        pits(s)
    lids(s, kind)
    if kind == 'horned':
        horned(s)
    if kind == 'moss':
        moss(s)
    mouth(s, kind, gape)
    for sd in (-1, 1):
        scoop(s, (sd * 0.1, 1.215, 0.985), (0.02, 0.017, 0.03), k=0.008)
    folds = [((0, 0.6, 0.6), (0, 1, 0.3), 0.42, 0.085), ((0.86, 0.5, 0.3), (1, 0.2, 0), 0.16, 0.055), ((-0.86, 0.5, 0.3), (-1, 0.2, 0), 0.16, 0.055)]
    before = s.acc.copy()
    roughen(s, folds, 0.75, 0.7)
    ins = FULL['acc'] > 0.06
    sl, P = s.box((-1, 0.3, 0.0), (1, 1.2, 1.3))
    s.acc[sl] = np.where(ins[sl], before[sl], s.acc[sl])
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.002)[None, :, None].astype(np.float32))
    zones = {'horned': horned_zones, 'brood': brood_zones, 'moss': moss_zones(s)}[kind]
    m = finish(s, 'Toad', 24000, 56, OUTLINE, ramps=RAMPS[kind], folds=folds, scale=0.75, lift=1.0, zones=zones, dark=inside, sun=(-0.15, 0.9, 0.4))[0]
    root = Node('Toad' + kind.title())
    root.add(Node('Body', m), Node('Teeth', teeth(s, kind, gape)))
    for sd in (-1, 1):
        root.add(Node('Eye' + 'LR'[sd > 0], eyes({'moss': (90, 255, 226)}.get(kind)), t=EYE * (sd, 1, 1) + (sd * 0.035, 0.0, 0.045), r=(-4, 30 * sd, 0)))
    if kind == 'moss':
        root.add(Node('Mushrooms', mushrooms(s, [((-0.34, -0.1), 5, 0.13), ((0.42, -0.34), 4, 0.105), ((0.05, -0.6), 5, 0.12), ((0.62, 0.02), 3, 0.07), ((-0.6, -0.55), 3, 0.085)])))
    if kind == 'brood':
        root.add(Node('Eggs', eggs()))
    return root


def one(job):
    out, kind, gape = job
    path = os.path.join(out, 'toad_%s%s.glb' % (kind, '_open' if gape > 6 else ''))
    write_glb(path, build(kind, gape), [], indexed=True)
    return path


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    kinds = [a for a in sys.argv[2:] if a[0] != '-'] or list(RAMPS)
    with ProcessPoolExecutor(3) as ex:
        for p in ex.map(one, [(out, k, g) for g in ([2.0, 30.0] if '--open' in sys.argv else [2.0]) for k in kinds]):
            print(p)
