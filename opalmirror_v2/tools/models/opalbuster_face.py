"""The Opalbuster's face, sculpted with the body's own tools (`sculpt_kit`) and painted the same way.

Drayton, Dec 21 2026, on the redesigned body: "can we redesign his face a bit". The face before (opalbuster_head) was made
of balls: round eyes, a grin and a chin like a puppet's. These are planes and overhangs. He picked the stone skull
from three (/mnt/project-files/opalbuster-3d/v14_texture_and_faces.png; the scowling brute and the boar are in git history).

Coordinates are the Head node's own: metres, x to the model's left, y up, z forward, origin at the head pivot.
"""
import math

import numpy as np

from glb_kit import Material, Mesh
from opalbuster_body import RAMPS, STONE_CELL
from opalbuster_head import _at, _horn, _spike, cluster, rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen

VOX = 0.0085
SKULL = [(13, 8, 20), (26, 16, 41), (43, 29, 64), (61, 45, 86), (81, 64, 112), (106, 86, 136), (132, 112, 160),
         (160, 143, 186)]        # the skull's stone: violet like the plates, paler so the face leads
TEXELS = 120                    # a metre (the head node is drawn at 0.82)
RELIEF = 0.5                    # the skin's relief, this much smaller than the body's
EYE = Material('obf_eye', color=(0.8, 0.1, 0.4, 1.0), emissive=(1.0, 0.12, 0.5), rough=0.3)
HEAD_FOLDS = [((0, 0.02, 0.6), (0, 1, 0.3), 0.13, 0.034), ((-0.2, -0.1, 0.3), (1, 0.7, 0), 0.12, 0.04),
              ((0.2, -0.1, 0.3), (-1, 0.7, 0), 0.12, 0.04), ((0, 0.0, -0.15), (0, 0, 1), 0.3, 0.06)]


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


def _skull(s, wide=1.0):
    """A long low skull, sloping back into the neck."""
    s.add((0, 0.08, 0.1), (0.2 * wide, 0.16, 0.3), rotx(8), 0.06)
    s.add((0, 0.05, -0.1), (0.27, 0.22, 0.24), k=0.08)
    s.bar([(0, 0.02, -0.08, 0.25), (0, -0.05, -0.34, 0.29)], 0.08)
    s.add((0, -0.13, 0.13), (0.185, 0.17, 0.15), k=0.04)                                 # the throat, behind the teeth


def skull():
    """A death's head of stone: hollow cheeks, no lips, no nose left, two eyes burning deep in their sockets."""
    s = Head((-0.45, -0.42, -0.42), (0.45, 0.46, 0.8))
    _skull(s, 1.05)
    s.block((0, -0.045, 0.37), (0.12, 0.085, 0.14), 0.045, rotx(4), 0.04)
    for sd in (-1, 1):
        s.block((sd * 0.12, 0.115, 0.41), (0.12, 0.04, 0.085), 0.03, rotx(-10) @ roty(sd * 22) @ rotz(sd * 17), 0.015)
        s.bar([(sd * 0.09, -0.035, 0.47, 0.035), (sd * 0.215, -0.02, 0.34, 0.045), (sd * 0.25, 0.01, 0.08, 0.055)], 0.02)
        s.bar([(sd * 0.21, 0.02, 0.12, 0.075), (sd * 0.19, -0.18, 0.1, 0.085)], 0.03)
        s.scoop((sd * 0.21, -0.105, 0.33), (0.075, 0.055, 0.11), k=0.02)                 # hollow under the cheekbone
        s.scoop((sd * 0.108, 0.035, 0.46), (0.07, 0.047, 0.1), rotz(sd * 17), 0.012)
        s.scoop((sd * 0.022, -0.035, 0.52), (0.02, 0.04, 0.06), rotz(sd * 14), 0.006)    # the nose is two holes
    s.bar([(0, 0.09, 0.47, 0.035), (0, 0.02, 0.5, 0.022)], 0.02)
    for i in range(8):                                                                   # the roots of its teeth
        x = -0.115 + 0.033 * i
        s.bar([(x, -0.07, 0.515 - 2.2 * x * x, 0.012), (x, -0.125, 0.515 - 2.2 * x * x, 0.016)], 0.008)
    s.scoop((0, -0.185, 0.4), (0.15, 0.06, 0.2), k=0.012)
    s.plate_at((-0.12, 0.42, 0.72), (0.0, -0.8, -0.8), (0.12, 0.085), 0.028, 33)
    s.plate_at((0.12, 0.42, 0.72), (0.0, -0.8, -0.8), (0.12, 0.08), 0.024, 34, 5)
    for sd in (-1, 1):
        s.plate_at((sd * 0.7, 0.0, 0.3), (-sd, 0, -0.15), (0.13, 0.05), 0.02, 36 + sd, 5)
    s.plate_at((0, 0.7, 0.12), (0, -1, 0), (0.17, 0.13), 0.028, 35)
    s.carve([(0.1, 0.32, 0.3), (0.07, 0.22, 0.42), (0.1, 0.13, 0.5), (0.13, 0.05, 0.5)], 0.012, 0.008)
    j = Head((-0.42, -0.5, -0.12), (0.42, 0.0, 0.8))
    for sd in (-1, 1):
        j.bar([(sd * 0.21, -0.08, 0.09, 0.065), (sd * 0.21, -0.21, 0.17, 0.08), (sd * 0.15, -0.25, 0.4, 0.055),
               (sd * 0.05, -0.245, 0.5, 0.05)], 0.025)
    j.block((0, -0.27, 0.48), (0.1, 0.045, 0.05), 0.02, rotx(-8), 0.02)
    j.add((0.0, -0.255, 0.28), (0.15, 0.03, 0.19), k=0.02)
    j.add((0.0, -0.205, 0.33), (0.1, 0.06, 0.18), k=0.02)                               # the tongue
    for i in range(7):
        x = -0.096 + 0.032 * i
        j.bar([(x, -0.245, 0.525 - 2.2 * x * x, 0.014), (x, -0.205, 0.52 - 2.2 * x * x, 0.015)], 0.008)
    eyes = [((sd * 0.106, 0.028, 0.445), sd * 17, sd * 14, (0.03, 0.016, 0.02)) for sd in (-1, 1)]
    rng = np.random.default_rng(3)
    up = [(x, -0.13, 0.515 - 2.2 * x * x, rng.uniform(0.045, 0.075) * (1.5 if i in (0, 7) else 1), 0.0165)
          for i, x in enumerate(-0.115 + 0.033 * np.arange(8))]
    dn = [(x, -0.205, 0.52 - 2.2 * x * x, rng.uniform(0.035, 0.06), 0.015) for x in -0.096 + 0.032 * np.arange(7)]
    for sd in (-1, 1):
        j.plate_at((sd * 0.7, -0.21, 0.2), (-sd, 0, 0), (0.13, 0.065), 0.02, 40 + sd, 5)
    j.plate_at((0, -0.29, 1.2), (0, 0, -1), (0.1, 0.045), 0.018, 38, 5)
    tusks = [((0.13, -0.225, 0.45), (0.5, 1, 0.3), 0.032, 0.24, (-0.4, 0.2, -0.4)),
             ((-0.13, -0.225, 0.45), (-0.5, 1, 0.3), 0.032, 0.11, (0.3, 0.2, -0.2))]
    return s, j, eyes, up, dn, tusks, (0, -0.175, 0.36)


# crystals: (where a ray down finds the skull, direction, radius, length): a mane swept back, and two horns on the temples
# behind the brow, the right one snapped short. Nothing grows in front of or beside the eyes (Drayton, Dec 21 2026: "there
# are crystals in the way of the eyes making them look weird").
CROWN = [((0.1, 0.12), (0.4, 1, -0.6), 0.05, 0.3), ((-0.09, 0.1), (-0.35, 1, -0.7), 0.055, 0.34),
         ((0.01, 0.2), (0.05, 1, -0.5), 0.042, 0.24), ((0.05, -0.05), (0.2, 0.9, -0.9), 0.06, 0.4),
         ((-0.08, -0.08), (-0.3, 0.9, -1), 0.055, 0.34),
         ((0.17, 0.1), (0.9, 1, -0.35), 0.04, 0.24), ((-0.17, 0.1), (-0.9, 1, -0.35), 0.042, 0.09)]


def head(mats, jaw_pivot, outline):
    """(Head mesh, Jaw mesh in its own space, crystal mesh) of the face."""
    s, j, eyes, up, dn, tusks, mouth = skull()
    jaw_pivot, mouth = np.asarray(jaw_pivot, float), np.asarray(mouth, float)
    spots = []
    for (x, z), d, r, ln in CROWN:
        p, _ = s.hit((x, 0.45, z), (0, -1, 0), 0.9)
        spots.append((p - np.array(d, float) / np.linalg.norm(d) * r * 0.6, d, r, ln))
    inside = lambda c, r: lambda p: np.clip(1.6 * (1 - np.linalg.norm((p - c) / r, axis=1)), 0, 1)
    roughen(s, HEAD_FOLDS, RELIEF, 0.8)
    roughen(j, HEAD_FOLDS, RELIEF, 0.8)
    kw = dict(ramps={**RAMPS, 'skin': SKULL}, folds=HEAD_FOLDS, scale=RELIEF, low=False, lift=1.3)
    hm, _, _ = finish(s, 'Head', 9000, TEXELS, outline, dark=inside(mouth - (0, 0.03, 0.08), (0.17, 0.13, 0.3)), **kw)
    jm, v, _ = finish(j, 'Jaw', 4500, TEXELS, outline, dark=inside(mouth - (0, 0.03, 0), (0.15, 0.055, 0.19)), **kw)
    for c, tilt, yaw, size in eyes:
        _slit(hm, c, tilt, yaw, size)
    rng = np.random.default_rng(5)
    _teeth(hm, mats['bone'], up, rng)
    _teeth(jm, mats['bone'], dn, rng, True)
    for base, d, r, h, curl in tusks:
        _horn(jm if base[1] < -0.15 else hm, mats['bone'], base, d, r, h, curl=curl, n=7, sides=7)
    for g in jm.groups.values():
        g[0] = [q - jaw_pivot for q in g[0]]
    cm = Mesh('HeadCrystals', outline)
    cluster(cm, mats, spots, 11, small=2)
    return hm, jm, cm
