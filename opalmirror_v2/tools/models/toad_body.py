"""The Toad Leaper's sculpted body: the Mossback (Drayton, Dec 22 2026: "it looks unnatural as is and should be reworked to mesh
with the rest of the game better"; he picked this one of the three in `toad_concepts.py`).

A real toad's build, low and wide: no neck, a mouth from flank to flank, the back falling from the eyes to the rump, elbows
out, hind legs folded at its sides. Players called the first Mossback soft (Drayton, the same day), so it is starved now: bones
and spines through near-black slate skin, wounds, needle teeth, one small eye deep in its socket and fungus growing from the other.

Built with `sculpt_kit` in model metres (x to the model's left, y up, z forward), the mouth sculpted open by JAW_REST degrees so
it is a real hollow; the clips turn the jaw shut. Trunk, arms, thighs and shins are sculpts of their own that meet inside each
other: a folded leg touches itself and the flank, and as one skin it would stretch webs between them when it kicks out.
"""
import math

import numpy as np
from PIL import Image

import sculpt_kit
from glb_kit import Material, Mesh
from opalbuster_head import _at, _basis_y, _horn, rotx, roty, rotz, tile
from sculpt_kit import Sculpt, finish, roughen, weights

DOMAIN = ((-1.6, -0.1, -1.6), (1.6, 2.1, 1.5))
LO, HI, VOX = (-1.6, -0.05, -1.5), (1.6, 2.0, 1.45), 0.0125
SCALE = 0.75
noise = sculpt_kit._smooth_noise

# ---- the skeleton's joints, model metres (side +1 is R in the game's names: the viewer's right)
J = {'Hips': (0, 0.55, -0.62), 'Chest': (0, 0.72, -0.14), 'Belly': (0, 0.44, 0.02), 'Head': (0, 1.0, 0.02),
     'Throat': (0, 0.66, 0.3), 'Jaw': (0, 0.98, 0.02)}
SIDE = {'Arm': (0.62, 0.62, 0.04), 'Fore': (1.1, 0.49, 0.1), 'Hand': (0.99, 0.15, 0.56),
        'Thigh': (0.42, 0.46, -0.82), 'Shin': (1.05, 0.58, -0.28), 'Foot': (0.83, 0.15, -0.94)}
TOES = (1.14, 0.06, -0.26)                                      # the ball of the hind foot
for _n, (_x, _y, _z) in SIDE.items():
    J[_n + 'R'], J[_n + 'L'] = (_x, _y, _z), (-_x, _y, _z)
BONES = ['Hips', 'Chest', 'Belly', 'Head', 'Throat', 'Jaw'] + [n + s for s in 'RL' for n in ('Arm', 'Fore', 'Hand', 'Thigh', 'Shin', 'Foot')]
JAW_REST = 26.0                                                 # degrees the mouth is open as sculpted
HINGE = np.array(J['Jaw'])
EYE = np.array((0.43, 1.3, 0.5))
EYE_R = 0.06                                                   # small, at the bottom of a wide socket
EYES = {s: tuple(EYE * (k, 1, 1) + (k * 0.045, -0.005, 0.055)) for s, k in (('R', 1), ('L', -1))}

SKIN = [(4, 6, 11), (9, 12, 20), (16, 20, 31), (25, 31, 44), (37, 43, 57), (53, 59, 72), (74, 79, 90), (100, 103, 110)]      # bluer than it should look: the Grotto's torches turn slate to olive
MOSS = [(9, 12, 7), (16, 21, 10), (26, 33, 13), (39, 47, 18), (55, 63, 25), (75, 81, 35), (98, 101, 50)]                    # dying
TUFT = [(28, 54, 10), (46, 82, 14), (70, 112, 20), (100, 144, 30), (134, 172, 44)]
STONE = [(16, 16, 22), (25, 26, 33), (36, 37, 45), (50, 52, 59), (65, 68, 74), (82, 86, 90), (100, 104, 106), (118, 122, 120), (137, 141, 135), (156, 159, 150)]
PALE = [(26, 20, 23), (43, 34, 36), (64, 51, 51), (88, 72, 68), (114, 96, 87), (140, 121, 107), (164, 146, 128)]
GUM = [(8, 2, 4), (22, 5, 7), (46, 9, 11), (80, 17, 17), (116, 32, 28), (150, 58, 48)]
RAW = [(8, 2, 3), (18, 4, 5), (34, 7, 8), (54, 11, 12), (76, 19, 17), (98, 34, 28)]                                       # torn open
BONE = [(34, 27, 22), (62, 51, 41), (94, 79, 62), (128, 110, 86), (160, 142, 112), (188, 171, 138)]
SOCKET = [(3, 3, 4), (6, 5, 6), (12, 8, 9), (22, 12, 12)]
RAMPS = dict(skin=SKIN, moss=MOSS, stone=STONE, pale=PALE, gum=GUM, raw=RAW, bone=BONE, horn=BONE[:5], socket=SOCKET)


def jawed(p, deg=JAW_REST):
    """A point of the shut lower jaw, where it lies with the mouth open by `deg`."""
    return tuple(HINGE + rotx(deg) @ (np.asarray(p, float) - HINGE))


def lip(x):
    """How high the line of the mouth runs: a wide frown."""
    return 1.05 - 0.22 * np.abs(x / 0.72) ** 1.8


def scoop(s, c, r, rot=np.eye(3), k=0.02):
    c, r = np.asarray(c, float), np.asarray(r, float)
    m = r.max() + 2 * k
    sl, P = s.box(c - m, c + m)
    q = (P - c) @ rot
    a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
    s.acc[sl] = -s._smax(-s.acc[sl], np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min()), k)



# ===================================================================== the shapes
def ribs(s, bone, axis_y, zs, a0, a1, r, slope):
    """Bones pressing through the skin: a hoop round each side of the trunk at every z, running back as it drops."""
    todo = []
    for z in zs:
        for sd in (-1, 1):
            pts = []
            for k, a in enumerate(np.linspace(a0, a1, 9)):
                d = np.array((sd * math.sin(a), math.cos(a), 0))
                p, _ = s.hit(np.array((0, axis_y, z - slope * k / 8)) + d * 2, -d, 2.2)
                if p is not None:
                    pts.append((*p, r * (0.75 + 0.5 * math.sin(math.pi * k / 8))))
            if len(pts) > 3:
                todo.append(pts)
    for pts in todo:                                                                                   # found first, laid after, or each would ride on the last
        s.limb(bone, pts, 0.014)


def trunk(s):
    """Starved: ribs, shoulder blades and pelvis through the skin, a crest of spines, the belly fallen in between them."""
    s.blob('Chest', (0, 0.76, -0.08), (0.6, 0.44, 0.62), rotx(-14), 0.1)
    s.blob('Chest', (0, 1.08, -0.3), (0.42, 0.38, 0.52), rotx(-24), 0.12)
    s.blob('Hips', (0, 0.62, -0.74), (0.42, 0.36, 0.46), rotx(-22), 0.12)
    s.blob('Hips', (0, 0.42, -1.08), (0.16, 0.13, 0.2), k=0.1)
    s.blob('Belly', (0, 0.42, 0.02), (0.54, 0.3, 0.58), k=0.08)
    for sd in (-1, 1):
        s.limb('Hips', [(sd * 0.12, 1.02, -0.62, 0.06), (sd * 0.25, 0.92, -0.8, 0.075), (sd * 0.36, 0.7, -0.98, 0.05)], 0.02)   # the pelvis, through the skin
        s.limb('Chest', [(sd * 0.2, 1.3, -0.12, 0.05), (sd * 0.45, 1.08, 0.0, 0.07), (sd * 0.62, 0.78, 0.14, 0.09)], 0.025)       # shoulder blade
        s.blob('Chest', (sd * 0.6, 0.72, 0.2), (0.17, 0.18, 0.2), k=0.05)
    ribs(s, 'Chest', 0.7, (0.02, -0.12, -0.26, -0.4, -0.54), 0.45, 1.85, 0.036, 0.2)
    spine = [s.hit((0, 2.1, 0.02 - 0.105 * i), (0, -1, 0), 2) for i in range(1, 11)]                   # all found first, or each would stand on the last
    for i, (p, n) in enumerate(spine):
        if p is not None:
            ln = 0.2 - 0.009 * i
            s.claw('Chest' if p[2] > -0.6 else 'Hips', [(*(p - n * 0.03), 0.055), (*(p + n * ln * 0.45 + (0, 0, -0.03)), 0.036), (*(p + n * ln + (0, 0, -0.12)), 0.008)])


def head(s):
    """No neck: a broad wedge whose mouth runs from flank to flank."""
    R = rotx(JAW_REST)
    s.blob('Head', (0, 1.06, 0.36), (0.7, 0.25, 0.66), rotx(5), 0.08)
    s.blob('Head', (0, 1.13, 0.7), (0.46, 0.15, 0.32), rotx(14), 0.07)                                 # snout
    s.limb('Head', [(-0.64, 0.9, 0.24, 0.1), (-0.54, 0.98, 0.66, 0.095), (-0.24, 1.075, 0.95, 0.08), (0.24, 1.075, 0.95, 0.08), (0.54, 0.98, 0.66, 0.095),
                    (0.64, 0.9, 0.24, 0.1)], 0.05)                                                     # the upper lip's edge
    s.blob('Jaw', jawed((0, 0.86, 0.38)), (0.68, 0.2, 0.62), R, 0.06)
    s.limb('Jaw', [(*jawed((x, y, z)), r) for x, y, z, r in ((-0.62, 0.8, 0.22, 0.1), (-0.53, 0.89, 0.68, 0.1), (-0.23, 0.98, 0.94, 0.09), (0.23, 0.98, 0.94, 0.09),
                                                               (0.53, 0.89, 0.68, 0.1), (0.62, 0.8, 0.22, 0.1))], 0.04)
    s.blob('Jaw', jawed((0, 0.76, 0.46)), (0.4, 0.1, 0.34), R, 0.05)                                     # what is left of the sac under it
    s.blob('Throat', (0, 0.58, 0.4), (0.46, 0.24, 0.34), k=0.06)
    for sd in (-1, 1):
        e = EYE * (sd, 1, 1)
        s.blob('Head', e + (-sd * 0.03, -0.03, -0.06), (0.19, 0.17, 0.2), k=0.03)                      # the eye's dome
        s.blob('Head', (sd * 0.5, 1.2, 0.02), (0.16, 0.13, 0.3), roty(sd * 12) @ rotx(-14), 0.03)      # the poison gland
        s.blob('Head', (sd * 0.1, 1.19, 0.95), (0.05, 0.035, 0.045), k=0.04)
    for sd in (-1, 1):
        scoop(s, (sd * 0.33, 1.2, 0.86), (0.15, 0.07, 0.16), roty(sd * 30), 0.03)                      # hollow cheeks
        for x0, x1 in ((0.14, 0.1), (0.3, 0.26), (0.44, 0.42)):                                        # cords from the jaw to the breast
            s.limb('Throat', [(*jawed((sd * x0, 0.76, 0.72 - 0.2 * x0)), 0.03), (sd * x1, 0.5, 0.5, 0.03), (sd * x1 * 0.9, 0.3, 0.42, 0.02)], 0.015)


def lids(s):
    """After the sockets, sunk deep: a brow of bone over each eye, sloping down to the nose, with thorns through the skin."""
    for sd in (-1, 1):
        e = EYE * (sd, 1, 1)
        scoop(s, e + (sd * 0.05, -0.005, 0.1), (0.125, 0.1, 0.13), k=0.014)
        s.limb('Head', [(*(e + (-sd * 0.24, -0.06, 0.2)), 0.04), (*(e + (-sd * 0.1, 0.045, 0.2)), 0.066), (*(e + (sd * 0.04, 0.12, 0.15)), 0.066),
                        (*(e + (sd * 0.17, 0.14, 0.04)), 0.055), (*(e + (sd * 0.24, 0.17, -0.12)), 0.02)], 0.014)
        for x, y, z, ln in ((-0.06, 0.13, 0.13, 0.1), (0.06, 0.17, 0.08, 0.17), (0.17, 0.17, -0.02, 0.12)):       # thorns of bone over the brow
            q = e + (sd * x, y - 0.04, z)
            s.claw('Head', [(*q, 0.036), (*(q + (sd * 0.03, ln * 0.6, -0.02)), 0.022), (*(q + (sd * 0.07, ln, -0.08)), 0.005)])


def digit(s, b, c, sd, deg, ln, rr):
    """A finger of bone: two joints under the skin and a claw."""
    d = np.array((sd * math.sin(math.radians(deg)), 0, math.cos(math.radians(deg))))
    ln = ln * 1.08
    p = lambda t, y: tuple(c + d * t + (0, y, 0))
    s.limb(b, [(*p(0.04, 0.09), rr * 0.95), (*p(ln * 0.45, 0.13), rr * 0.75), (*p(ln * 0.85, 0.06), rr * 0.6)], 0.01)
    s.blob(b, p(ln * 0.47, 0.13), (rr * 0.95,) * 3, k=0.012)
    s.claw(b, [(*p(ln * 0.82, 0.065), rr * 0.68), (*p(ln * 1.05, 0.06), rr * 0.42), (*p(ln * 1.3, 0.008), 0.006)])


def arms(s):
    """Short and bowed: the elbow out at the side, the hand turned in, as if doing a press-up."""
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        a, f, h = 'Arm' + n, 'Fore' + n, 'Hand' + n
        s.limb(a, [(*at(0.62, 0.62, 0.0), 0.15), (*at(0.88, 0.55, 0.06), 0.105), (*at(1.08, 0.5, 0.1), 0.085)], 0.06)
        s.blob(f, at(1.12, 0.49, 0.08), (0.1, 0.1, 0.1), k=0.03)
        s.limb(f, [(*at(1.1, 0.48, 0.13), 0.09), (*at(1.08, 0.35, 0.32), 0.1), (*at(1.0, 0.14, 0.56), 0.06)], 0.035)
        s.blob(f, at(1.15, 0.4, 0.25), (0.05, 0.13, 0.08), rotx(-40), 0.03)
        c = np.array(at(0.98, 0.0, 0.6))
        s.blob(h, c + (0, 0.08, 0), (0.11, 0.075, 0.11), k=0.03)
        for deg, ln, r in ((-96, 0.24, 0.044), (-52, 0.33, 0.05), (-10, 0.34, 0.05), (34, 0.28, 0.044)):
            digit(s, h, c, sd, deg, ln, r)
        p, _ = s.hit((sd * 2, 0.5, 0.11), (-sd, 0, 0), 2)
        s.slab(f, p, (sd, 0.5, 0.2), (0.12, 0.11), 0.045, 60 + sd, sides=5, depth=0.1)


def thighs(s):
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        t = 'Thigh' + n
        s.limb(t, [(*at(0.42, 0.46, -0.82), 0.25), (*at(0.78, 0.56, -0.56), 0.24), (*at(1.03, 0.59, -0.3), 0.15)], 0.04)
        s.blob(t, at(0.8, 0.68, -0.56), (0.17, 0.12, 0.3), roty(sd * 42), 0.03)                        # the leaping muscle
        p, _ = s.hit((sd * 0.98, 2.0, -0.36), (0, -1, 0), 2)
        s.slab(t, p, (sd * 0.4, 1, 0.3), (0.15, 0.13), 0.055, 50 + sd, sides=5, up=(0, 0, 1), depth=0.12)


def shins(s):
    for n, sd in (('R', 1), ('L', -1)):
        at = lambda x, y, z: (sd * x, y, z)
        h, f = 'Shin' + n, 'Foot' + n
        s.blob(h, at(1.06, 0.58, -0.26), (0.135, 0.14, 0.135), k=0.02)                                 # knee
        s.limb(h, [(*at(1.08, 0.5, -0.32), 0.12), (*at(1.02, 0.36, -0.58), 0.14), (*at(0.84, 0.17, -0.94), 0.085)], 0.022)
        s.blob(f, at(0.82, 0.13, -0.97), (0.1, 0.11, 0.1), k=0.03)
        s.limb(f, [(*at(0.84, 0.1, -0.9), 0.085), (*at(1.0, 0.09, -0.55), 0.085), (*at(1.14, 0.085, -0.28), 0.095)], 0.02)
        c = np.array(at(1.14, 0.0, -0.26))
        for deg, ln, r in ((-32, 0.22, 0.04), (-6, 0.33, 0.046), (20, 0.4, 0.05), (45, 0.36, 0.046), (72, 0.24, 0.04)):
            digit(s, f, c, sd, deg, ln, r)
            d = np.array((sd * math.sin(math.radians(deg + 13)), 0, math.cos(math.radians(deg + 13))))
            if deg < 70:
                s.blob(f, c + d * ln * 0.45 + (0, 0.035, 0), (0.08, 0.018, 0.08), k=0.018)             # the web


def muzzle(p):
    """How far inside the head's own outline, seen from above, a point is (metres, roughly)."""
    return 0.74 * (1 - np.hypot(p[..., 0] / 0.76, (p[..., 2] - 0.3) / 0.82))


FULL = {}
def mouth(s):
    """Cuts the jaws apart and hollows them; keeps the head as it was in FULL, so the paint knows what is inside."""
    keep = s.acc.copy()
    for k in (0.3, 0.6):                                                                               # what the gap spans
        s.blob('Jaw', jawed((0, 0.95, 0.38), JAW_REST * k), (0.68, 0.17, 0.62), rotx(JAW_REST * k), 0.03)
    FULL['s'], FULL['acc'] = s, s.acc.copy()
    s.acc = keep
    sl, P = s.box((-1.0, 0.1, -0.05), (1.0, 1.4, 1.3))
    top = lip(P[..., 0])
    z = P[..., 2] - HINGE[2]
    low = top - 0.004 - np.maximum(z, 0) * math.tan(math.radians(JAW_REST))
    back = z - 0.12 - 0.12 * np.clip((np.abs(P[..., 0]) - 0.35) / 0.3, 0, 1)                           # cheek skin across each corner
    wedge = np.minimum(np.minimum(np.minimum(top - P[..., 1], P[..., 1] - low), back), muzzle(P))
    s.acc[sl] = -s._smax(-s.acc[sl], wedge.astype(np.float32), 0.012)
    scoop(s, (0, 0.99, 0.46), (0.5, 0.11, 0.42), k=0.03)                                               # the palate
    scoop(s, jawed((0, 0.93, 0.48)), (0.5, 0.1, 0.4), rotx(JAW_REST), 0.03)                            # the floor
    scoop(s, (0, 0.85, 0.14), (0.36, 0.2, 0.26), k=0.05)                                               # the gullet
    s.limb('Jaw', [(*jawed((0, 0.85, 0.74)), 0.06), (*jawed((0, 0.9, 0.5)), 0.085), (*jawed((0, 0.9, 0.22)), 0.07)], 0.03)
    s.blob('Jaw', jawed((0, 0.89, 0.48)), (0.24, 0.07, 0.32), rotx(JAW_REST), 0.02)                    # the tongue
    s.carve([jawed((0, 0.98, 0.72)), jawed((0, 0.985, 0.3))], 0.012, 0.012)


def inside(p):
    """How deep inside the mouth a point of the skin is: 0 outside, towards 1 in the gullet."""
    d = FULL['s'].sample(FULL['acc'], p) - 0.05
    ok = (d > 0) & (muzzle(p) > 0.03) & (p[:, 2] > -0.16) & (p[:, 1] < lip(p[:, 0]) + 0.12) & (p[:, 1] > 0.3)
    ok &= ~((np.abs(p[:, 0]) > 0.5) & (p[:, 2] < 0.66) & (muzzle(p) < 0.22))                          # skin in the corners: red shows there with the mouth shut
    return np.where(ok, 0.05 + 0.75 * np.clip(1 - (p[:, 2] - 0.1) / 0.6, 0, 1), 0)


STONES = [(-0.36, -0.14, 0.24, 0.22, 0.2), (0.36, -0.28, 0.26, 0.24, 0.23), (-0.42, -0.55, 0.2, 0.2, 0.15), (0.34, -0.74, 0.18, 0.17, 0.13)]                    # x, z, half-sizes, height
def stones(s):
    """Few, big and each at its own tilt, bedded in the moss: rubble that has settled on it, not the Geodeback's shell of plates."""
    rng = np.random.default_rng(14)
    for i, (x, z, a, b, h) in enumerate(STONES):
        p, n = s.hit((x * 1.6, 2.1, z + 0.1), np.array((-x * 0.6, -1.0, -0.1)), 2.4)
        if p is not None:
            s.slab('Chest' if z > -0.6 else 'Hips', p, n + rng.normal(0, 0.2, 3), (a, b), h, 11 + i, sides=5 + i % 2, up=(0, 0, 1), depth=0.24)
    e = EYE * (1, 1, 1)
    s.slab('Head', e + (0.0, 0.16, -0.03), (0.15, 1, 0.12), (0.17, 0.17), 0.06, 41, sides=5, up=(0, 0, 1), depth=0.1)          # one over one eye only


def warts(s):
    rng = np.random.default_rng(6)
    put = []
    for _ in range(3000):
        if len(put) >= 22:
            break
        x, z = rng.uniform(-0.85, 0.85), rng.uniform(-1.1, 0.75)
        p, n = s.hit((x * 1.5, 2.2, z), np.array((-x * 0.5, -1.4, 0)), 2.4)
        r = rng.uniform(0.028, 0.05)
        if p is None or p[1] < 0.55 or n[1] < 0.1 or any(np.linalg.norm(p - q) < (r + k) * 1.35 for q, k in put) \
                or min(np.linalg.norm(p - EYE * (k, 1, 1)) for k in (-1, 1)) < 0.27:
            continue
        s.blob(max(s.bone, key=lambda b: s.sample(s.bone[b], p[None])[0]), p - n * r * 0.25, (r, r, r), k=r * 0.4)
        put.append((p, r))


def jaw_lip(v, j, w, jaw):
    """The skin right under the gap goes wholly with the jaw, all the way to the corners, or the mouth never shuts there."""
    z = v[:, 2] - HINGE[2]
    low = lip(v[:, 0]) - 0.004 - np.maximum(z, 0) * math.tan(math.radians(JAW_REST))
    ease = lambda x: np.clip(x, 0, 1) ** 2 * (3 - 2 * np.clip(x, 0, 1))
    k = ease((v[:, 1] - low + 0.32) / 0.27) * ease((z - 0.03) / 0.19) * (v[:, 1] < low + 0.04 + 0.2 * np.clip(z, 0, 1)) * (muzzle(v) > -0.12)
    full = np.zeros((len(v), 24))
    np.put_along_axis(full, j, w, 1)
    full *= (1 - k)[:, None]
    full[:, jaw] += k
    top = np.argsort(-full, 1)[:, :4]
    got = np.take_along_axis(full, top, 1)
    return top, got / got.sum(1, keepdims=True)


# ===================================================================== the paint
def zones(s):
    def fn(p, n):
        i = np.clip(np.round((p - n * 0.6 * s.vox - s.lo) / s.vox).astype(int), 0, s.n - 1)
        plate = s.plate[i[:, 0], i[:, 1], i[:, 2]] > 0
        patch = noise(p, 0.45, 15)
        up = n[:, 1] + 0.16 * noise(p, 0.16, 12) + 0.1 * noise(p, 0.05, 13) + 0.12 * patch
        back = np.clip((0.45 - p[:, 2]) / 0.5, 0, 1) * np.clip((p[:, 1] - 0.5) / 0.3, 0, 1)            # thick on the back, thinning to the face and limbs
        grown = up > np.where(plate, 0.86, 1.0 - 0.72 * back)
        grown &= (p[:, 1] > 0.42) & ((p[:, 2] < 0.6) | (up > 1.02)) & (p[:, 2] < 0.85)
        grown &= (p[:, 1] > 1.06) | (p[:, 2] < 0.05) | (np.abs(p[:, 0]) > 0.72)                         # none in the mouth
        under = (n[:, 1] * -0.7 + n[:, 2] * 0.35 + 0.1 * noise(p, 0.12, 9) > 0.12) & (p[:, 1] < 0.86 - 0.35 * np.abs(p[:, 0])) & \
            (np.abs(p[:, 0]) < 0.72) & (p[:, 2] > -0.3)
        torn = noise(p, 0.3, 77) + 0.35 * noise(p, 0.07, 78)
        hide = (p[:, 1] > 0.2) & ~((p[:, 2] > 0.55) & (p[:, 1] > 0.8))                                  # no wounds on the face or the feet
        deep = np.min([np.linalg.norm(p - (EYE * (k, 1, 1) + (k * 0.05, 0, 0.09)), axis=1) for k in (-1, 1)], 0)
        return [('stone', plate), ('pale', under & ~plate), ('moss', grown), ('raw', hide & (torn > 1.6)), ('bone', hide & (torn > 2.1)),
                ('socket', deep < 0.125 + 0.012 * noise(p, 0.05, 9))]
    return fn


FOLDS = [((0, 0.6, 0.6), (0, 1, 0.3), 0.42, 0.085), ((0.88, 0.5, 0.1), (1, 0.2, 0), 0.16, 0.055), ((-0.88, 0.5, 0.1), (-1, 0.2, 0), 0.16, 0.055)]
PARTS = {'Toad': (('Hips', 'Chest', 'Belly', 'Head', 'Throat', 'Jaw'), 15000), 'ToadArms': (('ArmR', 'ForeR', 'HandR', 'ArmL', 'ForeL', 'HandL'), 5000),
         'ToadThighs': (('ThighR', 'ThighL'), 2000), 'ToadShins': (('ShinR', 'FootR', 'ShinL', 'FootL'), 4600)}


def part(name, order, outline):
    """One of the four sculpts: its Mesh (bound to the skeleton), the sculpt, and its skin by the bone that leads it."""
    sculpt_kit.DOMAIN = DOMAIN
    bones, tris = PARTS[name]
    s = Sculpt(VOX, LO, HI, bones)
    kw = {}
    if name == 'Toad':
        trunk(s); head(s); lids(s); stones(s); warts(s); mouth(s)
        for sd in (-1, 1):
            scoop(s, (sd * 0.1, 1.215, 0.985), (0.02, 0.017, 0.03), k=0.008)                           # nostril
        kw['dark'] = inside
    else:
        {'ToadArms': arms, 'ToadThighs': thighs, 'ToadShins': shins}[name](s)
    before = s.acc.copy()
    roughen(s, FOLDS, SCALE, 0.7)
    if name == 'Toad':                                                                                 # the mouth stays smooth
        sl, _ = s.box((-1, 0.3, 0.0), (1, 1.2, 1.3))
        s.acc[sl] = np.where(FULL['acc'][sl] > 0.06, before[sl], s.acc[sl])
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.002)[None, :, None].astype(np.float32))
    m, v, f = finish(s, name, tris, 56, outline, ramps=RAMPS, folds=FOLDS, scale=SCALE, lift=1.0, zones=zones(s), sun=(-0.15, 0.9, 0.4), **kw)
    j, w, full = weights(s, v, f, order, soft=0.05)
    if name == 'Toad':
        j, w = jaw_lip(v, j, w, order.index('Jaw'))
    from scipy.spatial import cKDTree
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        pad = ((0, 0), (0, 4 - j.shape[1]))                        # a skin always carries four bones a corner
        return np.pad(j[i], pad), np.pad(w[i], pad)
    m.binder = binder
    lead = np.asarray(bones)[full.argmax(1)]
    return m, s, {b: v[lead == b] for b in bones}


# ===================================================================== what is laid on it
def teeth(s, outline):
    """(upper teeth in Head space, lower in Jaw space): needles, crowded and uneven, a few twice as long as the rest."""
    bone = Material('toad_tooth', tile([(58, 44, 32), (96, 78, 54), (136, 116, 82), (170, 150, 110)], 3, spread=3.0), rough=0.5)
    up, lo = Mesh('TeethUp', outline), Mesh('TeethLow', outline)
    rng = np.random.default_rng(8)
    for mesh, jaw in ((up, False), (lo, True)):
        for deg in np.arange(-66, 67, 6.2) + (3 if jaw else 0):
            if rng.random() < 0.12:
                continue
            deg = deg + rng.normal(0, 1.2)
            ln = rng.uniform(0.08, 0.16) + (0.1 if rng.random() < 0.28 else 0)
            a = math.radians(deg)
            y = lip(0.66 * math.sin(a)) - (0.05 if jaw else -0.03)
            o = np.array((1.32 * math.sin(a), y, 0.28 + 1.32 * math.cos(a)))
            d = np.array((0, y, 0.28)) - o
            u = np.array((0, 1.0, 0)) if jaw else np.array((0, -1.0, 0))
            if jaw:
                o, d, u = np.array(jawed(o)), rotx(JAW_REST) @ d, rotx(JAW_REST) @ u
            p, _ = s.hit(o, d, 2.2)
            if p is None:
                continue
            d = d / np.linalg.norm(d)
            _horn(mesh, bone, p + d * 0.02 - np.array(J['Jaw' if jaw else 'Head']), u - d * rng.uniform(0.1, 0.35) + (rng.normal(0, 0.14), 0, 0),
                     0.012 + 0.07 * ln, ln, curl=d * 0.45, n=5, sides=5)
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
    img[(np.abs(v) < 0.16 * np.sqrt(np.clip(1 - (u / 0.62) ** 2, 0, 1)) + 0.05) & (np.abs(u) < 0.62)] = (6, 5, 2)
    img[(np.abs(u + 0.3) < 0.09) & (np.abs(v + 0.36) < 0.09)] = (255, 255, 235)
    return Image.fromarray(img.astype(np.uint8))


def eye(outline):
    """An eyeball at its own origin, looking along +z: the first version's slit eye, a dull amber."""
    g = np.asarray(eye_tex()).astype(float).max(-1, keepdims=True) / 255
    mat = Material('toad_eye', Image.fromarray(np.clip(np.array((206, 128, 26)) * g ** 2.2, 0, 255).astype(np.uint8)), rough=0.3, emissive=(0.8, 0.8, 0.8), emissive_tex=True)
    m = Mesh('Eye', outline)
    segs, rings = 16, 10
    P = lambda i, j: EYE_R * np.array((math.sin(math.pi * j / rings) * math.cos(math.tau * i / segs),
                                       math.sin(math.pi * j / rings) * math.sin(math.tau * i / segs), math.cos(math.pi * j / rings)))
    uv = lambda p: tuple(np.clip((0.5 + 0.56 * p[0] / EYE_R, 0.5 - 0.56 * p[1] / EYE_R) if p[2] > 0 else (0.99, 0.5), 0.01, 0.99))
    for j in range(rings):
        for i in range(segs):
            q = [P(i, j), P(i, j + 1), P(i + 1, j + 1), P(i + 1, j)]
            m.quad(mat, *q, *[uv(c) for c in q])
    return m


CAPS = [('Chest', -0.4, -0.1, 7, 0.34), ('Chest', 0.3, -0.36, 6, 0.3), ('Hips', 0.02, -0.72, 6, 0.26), ('Head', -0.46, 0.55, 9, 0.24), ('Chest', 0.6, 0.0, 4, 0.18)]      # bone, x, z, how many, the longest


def mushrooms(s, outline):
    """[(bone, where it stands, Mesh about that point)]: pale stalks that burst out of the skin, one clump through an eye."""
    stalk = Material('toad_stalk', tile([(84, 74, 60), (118, 106, 86), (152, 140, 114), (182, 170, 140)], 6, size=32), rough=0.8)
    bulb = Material('toad_bulb', tile([(104, 122, 60), (146, 160, 84)], 5, size=16), rough=0.5, emissive=(0.4, 0.4, 0.4), emissive_tex=True)
    rng, res = np.random.default_rng(5), []
    for k, (bone, x, z, count, size) in enumerate(CAPS):
        m, root = Mesh('Caps%d' % k, outline), None
        for i in range(count):
            if bone == 'Head':
                p = EYE * (-1, 1, 1) + (-0.05, 0, 0.06) + rng.normal(0, 0.035, 3)
                d = np.array((-0.35 + rng.normal(0, 0.4), 0.75 + rng.normal(0, 0.35), 0.9))
            else:
                q = np.array((x, z)) + rng.normal(0, 0.07, 2)
                p, n = s.hit((q[0], 2.0, q[1]), (0, -1, 0), 2)
                if p is None:
                    continue
                d = n * 0.5 + np.array((rng.normal(0, 0.3), 0.9, rng.normal(0, 0.3)))
            root = p if root is None else root
            ln = size * rng.uniform(0.45, 1.1)
            d = d / np.linalg.norm(d)
            pts = [p - root - d * 0.03 + d * ln * t + np.array((0.12 * math.sin(3 * t + i), 0.1 * t * t, 0.05 * math.cos(4 * t + i))) * ln * t for t in np.linspace(0, 1, 6)]
            m.tube(stalk, pts, [0.021, 0.016, 0.013, 0.012, 0.012, 0.014], sides=5)
            m.ellipsoid(bulb, 0.014, 0.024, 0.014, segs=6, rings=4, m=_at(pts[-1]))
        res.append((bone, root, m))
    return res


def beard(s, outline):
    """Moss hanging in tufts off the edge of the back: [(bone, Mesh in that bone's space)]."""
    mat = Material('toad_moss', tile(TUFT, 9, size=32, spread=2.6), rough=0.95)
    rng = np.random.default_rng(17)
    out = {'Chest': Mesh('TuftsC', outline), 'Hips': Mesh('TuftsH', outline)}
    for sd in (-1, 1):
        for z in np.linspace(0.1, -0.95, 13):
            z = z + rng.normal(0, 0.025)
            p, n = s.hit((sd * 1.5, 1.0 + 0.32 * z + rng.normal(0, 0.03), z), (-sd, 0, 0), 2)
            if p is None:
                continue
            b = 'Chest' if z > -0.6 else 'Hips'
            for _ in range(rng.integers(1, 4)):
                ln = rng.uniform(0.09, 0.24)
                _horn(out[b], mat, p - n * 0.02 + (0, rng.normal(0, 0.02), rng.normal(0, 0.035)) - np.array(J[b]), n * 0.8 + (0, -0.5, rng.normal(0, 0.2)), 0.032, ln,
                      curl=(0, -1.6, 0), n=3, sides=5)
    return list(out.items())
