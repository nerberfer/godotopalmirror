"""The Opalbuster's face, sculpted with the body's own tools (`sculpt_kit`) and painted the same way.

Drayton, Dec 21 2026, on the redesigned body: "can we redesign his face a bit". The face before (opalbuster_head) was made
of balls: round eyes, a grin and a chin like a puppet's. The stone skull that followed read as "a weird blocky face" (Drayton,
Dec 22 2026, after players called some enemies soft); of two new ones he picked this horned beast's skull of old bone.

Coordinates are the Head node's own: metres, x to the model's left, y up, z forward, origin at the head pivot.
"""
import math

import numpy as np

import amethyst_kit
import sculpt_kit
from glb_kit import Material, Mesh
from opalbuster_body import RAMPS
from opalbuster_head import _at, _spike, rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen

VOX = 0.0085
STONE_CELL = 0.33
SKULL = [(13, 8, 9), (26, 18, 18), (45, 34, 32), (68, 54, 48), (94, 77, 67), (121, 102, 88), (147, 128, 110), (170, 152, 132)]     # old bone
TEXELS = 120                    # a metre (the head node is drawn at 0.82)
RELIEF = 0.5                    # the skin's relief, this much smaller than the body's
EYE = Material('obf_eye', color=(0.9, 0.3, 0.45, 1.0), emissive=(1.0, 0.3, 0.55), rough=0.3)

class Head(Sculpt):
    def __init__(s, lo, hi):
        super().__init__(VOX, lo, hi, ('Head',))
        s.stone_cell = STONE_CELL

    def add(s, c, r, rot=None, k=0.04):
        s.blob('Head', c, r, rot, k)

    def bar(s, pts, k=0.03):
        s.limb('Head', pts, k)

    def block(s, c, half, rad, rot=np.eye(3), k=0.03):
        c, half = np.asarray(c, float), np.asarray(half, float)
        m = np.linalg.norm(half) + 2 * k
        sl, P = s.box(c - m, c + m)
        d = np.abs((P - c) @ rot) - (half - rad)
        s._put('Head', sl, -(np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - rad), k)

    def scoop(s, c, r, rot=np.eye(3), k=0.015):
        """Carves a hollow."""
        c, r = np.asarray(c, float), np.asarray(r, float)
        m = r.max() + 2 * k
        sl, P = s.box(c - m, c + m)
        q = (P - c) @ rot
        a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
        d = np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min())
        s.acc[sl] = -s._smax(-s.acc[sl], d, k)

    def plate_at(s, a, d, size, thick, seed, sides=6, depth=0.12):
        p, n = s.hit(a, d, 1.6)
        s.slab('Head', p, n, size, thick, seed, sides, k=0.008, depth=depth)


def _teeth(mesh, mat, row, rng, up=False):
    """Uneven teeth: row of (x, y, z, length, radius)."""
    for x, y, z, ln, r in row:
        d = (rng.normal(0, 0.12) - x * 0.4 * (1 if up else -1), 1 if up else -1, rng.normal(0.08, 0.1))
        _spike(mesh, mat, (x, y, z), d, r, ln, sides=5)


def _slit(mesh, c, tilt, yaw, size):
    mesh.ellipsoid(EYE, *size, segs=10, rings=6, m=_at(c, roty(yaw) @ rotz(tilt)))


def skull():
    """A long horned beast's skull: a wedge that narrows to the nose, nothing square in it."""
    s, j = Head((-0.6, -0.46, -0.42), (0.6, 0.6, 1.0)), Head((-0.45, -0.55, -0.12), (0.45, 0.02, 1.0))
    s.bar([(0, 0.02, -0.08, 0.25), (0, -0.05, -0.34, 0.31)], 0.08)                                     # the back of it, in the neck
    s.add((0, 0.09, 0.05), (0.21, 0.16, 0.27), rotx(8), 0.06)
    for sd in (-1, 1):
        s.bar([(sd * 0.07, 0.05, 0.25, 0.115), (sd * 0.045, -0.01, 0.48, 0.07), (sd * 0.028, -0.055, 0.7, 0.045)], 0.035)
        s.bar([(sd * 0.025, 0.115, 0.42, 0.028), (sd * 0.12, 0.185, 0.32, 0.052), (sd * 0.23, 0.235, 0.16, 0.05), (sd * 0.27, 0.24, 0.02, 0.03)], 0.016)
        s.bar([(sd * 0.075, -0.015, 0.47, 0.028), (sd * 0.19, 0.005, 0.32, 0.042), (sd * 0.255, 0.03, 0.12, 0.042), (sd * 0.24, 0.05, -0.05, 0.05)], 0.016)
        s.bar([(sd * 0.13, -0.075, 0.24, 0.035), (sd * 0.095, -0.085, 0.45, 0.032), (sd * 0.04, -0.095, 0.7, 0.03)], 0.02)
        s.bar([(sd * 0.21, 0.17, 0.0, 0.075), (sd * 0.3, 0.22, -0.03, 0.07)], 0.03)
        s.scoop((sd * 0.135, 0.085, 0.36), (0.07, 0.044, 0.11), rotz(sd * 24), 0.008)
        s.scoop((sd * 0.185, -0.08, 0.24), (0.05, 0.055, 0.16), k=0.015)
        s.scoop((sd * 0.026, -0.02, 0.69), (0.016, 0.026, 0.085), rotz(-sd * 12), 0.005)
        j.bar([(sd * 0.21, -0.06, 0.05, 0.055), (sd * 0.19, -0.2, 0.13, 0.062), (sd * 0.115, -0.225, 0.4, 0.04), (sd * 0.035, -0.215, 0.66, 0.036)], 0.018)
    s.bar([(0, 0.2, 0.25, 0.035), (0, 0.075, 0.5, 0.022), (0, 0.01, 0.68, 0.016)], 0.02)
    s.scoop((0, -0.15, 0.4), (0.07, 0.05, 0.3), k=0.01)
    j.add((0, -0.235, 0.33), (0.1, 0.025, 0.26), k=0.02)
    for pts in ([(0.1, 0.4, 0.12), (0.05, 0.27, 0.26), (0.08, 0.2, 0.36), (0.03, 0.12, 0.46)], [(-0.2, 0.32, 0.14), (-0.15, 0.24, 0.26), (-0.17, 0.2, 0.33)], [(-0.06, 0.06, 0.55), (-0.09, 0.0, 0.54), (-0.06, -0.06, 0.58)]):
        s.carve(pts, 0.011, 0.004)
    rng = np.random.default_rng(12)
    up, dn = [], []
    for sd in (-1, 1):
        for i, t in enumerate(np.linspace(0, 1, 7)):
            x, z = 0.115 * (1 - t) + 0.035 * t, 0.3 + 0.4 * t
            ln = rng.uniform(0.045, 0.085) + (0.09 if i == 5 else 0)
            if not (sd < 0 and i == 3):                                                                # one lost
                up.append((sd * x, -0.1, z, ln, 0.015 + 0.05 * ln))
            if not (sd > 0 and i == 2):
                dn.append((sd * (x + 0.004), -0.2, z - 0.03, rng.uniform(0.04, 0.08) + (0.07 if i == 5 else 0), 0.017))
    eyes = [((sd * 0.125, 0.078, 0.315), sd * 24, sd * 22, (0.03, 0.0095, 0.016)) for sd in (-1, 1)]
    return s, j, eyes, up, dn, (0, -0.16, 0.3)


# The horns (Drayton, Dec 22 2026: "can we do horned skull but the horns are crystals?", then "the long and short horns look
# odd", and of two matching pairs: "let's do curved up"). Each is a chain of crystals, every one growing out of the one before
# and turning further up: (direction, x away from the head; radius; length; how far along it the next one stands). Nothing grows
# in front of or beside the eyes (Drayton, Dec 21 2026: "there are crystals in the way of the eyes making them look weird").
HORN = [((1, 0.3, 0.0), 0.11, 0.36, 0.42), ((0.9, 0.62, 0.08), 0.096, 0.36, 0.42), ((0.6, 0.95, 0.18), 0.08, 0.36, 0.42), ((0.22, 1, 0.3), 0.06, 0.42, 0.5)]
SPUR = [((0.5, 1, -0.6), 0.045, 0.22, 0)]                                                             # a small one at its foot


def horns(mats, outline):
    m = Mesh('HeadCrystals', outline)
    for sd in (1, -1):
        for chain, seed in ((HORN, 410), (SPUR, 450)):
            p = np.array((sd * 0.22, 0.2, -0.02))
            for i, (d, r, ln, on) in enumerate(chain):
                d = np.array(d, float) * (sd, 1, 1)
                d /= np.linalg.norm(d)
                amethyst_kit.point(m, mats['dark' if i else 'quartz'], p - d * r * 0.4, d, r, ln, seed + i)
                p = p + d * ln * on
    return m


def head(mats, jaw_pivot, outline):
    """(Head mesh, Jaw mesh in its own space, crystal mesh) of the face."""
    s, j, eyes, up, dn, mouth = skull()
    jaw_pivot, mouth = np.asarray(jaw_pivot, float), np.asarray(mouth, float)
    inside = lambda c, r: lambda p: np.clip(1.6 * (1 - np.linalg.norm((p - c) / r, axis=1)), 0, 1)
    roughen(s, [], RELIEF, 0.35)
    roughen(j, [], RELIEF, 0.15)
    noise = sculpt_kit._smooth_noise
    raw = lambda p, n: [('raw', (p[:, 2] < 0.1 + 0.05 * noise(p, 0.07, 5)) | (noise(p, 0.12, 31) + 0.4 * noise(p, 0.03, 32) > 1.5))]        # meat still on it
    kw = dict(ramps={**RAMPS, 'skin': SKULL}, scale=RELIEF, low=False, lift=0.9, zones=raw)
    hm, _, _ = finish(s, 'Head', 9000, TEXELS, outline, dark=inside(mouth - (0, 0.03, 0.08), (0.17, 0.13, 0.3)), **kw)
    jm, v, _ = finish(j, 'Jaw', 4500, TEXELS, outline, dark=inside(mouth - (0, 0.03, 0), (0.15, 0.055, 0.19)), **kw)
    for c, tilt, yaw, size in eyes:
        _slit(hm, c, tilt, yaw, size)
    rng = np.random.default_rng(5)
    _teeth(hm, mats['bone'], up, rng)
    _teeth(jm, mats['bone'], dn, rng, True)
    for g in jm.groups.values():
        g[0] = [q - jaw_pivot for q in g[0]]
    return hm, jm, horns(mats, outline)
