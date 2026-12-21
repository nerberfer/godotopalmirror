"""The Opalbuster's face, sculpted with the body's own tools (`sculpt_kit`) and painted the same way.

Drayton, Dec 21 2026, on the redesigned body: "can we redesign his face a bit". The face before (opalbuster_head) was made
of balls: round eyes, a grin and a chin like a puppet's. These are planes and overhangs: a stone brow that shades the
eyes, eyes that are slits under it, cheekbones, a mouth full of uneven teeth.

Coordinates are the Head node's own: metres, x to the model's left, y up, z forward, origin at the head pivot.
"""
import math

import numpy as np

from glb_kit import Material, Mesh
from opalbuster_body import RAMPS
from opalbuster_head import _at, _horn, _spike, cluster, rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen

VOX = 0.0085
TEXELS = 120                    # a metre (the head node is drawn at 0.82)
RELIEF = 0.5                    # the skin's relief, this much smaller than the body's
EYE = Material('obf_eye', color=(0.8, 0.1, 0.4, 1.0), emissive=(1.0, 0.12, 0.5), rough=0.3)
HEAD_FOLDS = [((0, 0.02, 0.6), (0, 1, 0.3), 0.13, 0.034), ((-0.2, -0.1, 0.3), (1, 0.7, 0), 0.12, 0.04),
              ((0.2, -0.1, 0.3), (-1, 0.7, 0), 0.12, 0.04), ((0, 0.0, -0.15), (0, 0, 1), 0.3, 0.06)]


class Head(Sculpt):
    def __init__(s, lo, hi):
        super().__init__(VOX, lo, hi, ('Head',))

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


def brute():
    """The same brute, meaner: one heavy stone brow bent into a scowl, sunken slits, cheekbones, a flat broken nose."""
    s = Head((-0.45, -0.42, -0.42), (0.45, 0.46, 0.8))
    _skull(s)
    s.block((0, -0.06, 0.36), (0.14, 0.085, 0.16), 0.05, rotx(6), 0.05)                  # muzzle
    for sd in (-1, 1):
        s.bar([(sd * 0.1, -0.02, 0.45, 0.045), (sd * 0.225, 0.015, 0.3, 0.055), (sd * 0.235, 0.0, 0.08, 0.06)], 0.03)   # cheekbone
        s.bar([(sd * 0.21, -0.02, 0.2, 0.06), (sd * 0.2, -0.17, 0.12, 0.075)], 0.04)     # the jaw's muscle
        s.block((sd * 0.115, 0.098, 0.425), (0.112, 0.042, 0.09), 0.03, rotx(-14) @ roty(sd * 24) @ rotz(sd * 24), 0.02)
        s.bar([(sd * 0.05, -0.03, 0.53, 0.035), (sd * 0.13, -0.12, 0.48, 0.03)], 0.02)   # a snarl beside the nose
    s.block((0, 0.075, 0.47), (0.045, 0.05, 0.055), 0.02, rotx(-18), 0.02)
    s.bar([(0, 0.05, 0.5, 0.035), (0.004, -0.02, 0.545, 0.045)], 0.02)
    for sd in (-1, 1):
        s.add((sd * 0.045, -0.032, 0.525), (0.042, 0.032, 0.04), k=0.012)
        s.scoop((sd * 0.034, -0.045, 0.56), (0.02, 0.011, 0.03), rotz(sd * 30), 0.006)
        s.scoop((sd * 0.112, 0.03, 0.47), (0.062, 0.032, 0.085), rotz(sd * 24), 0.01)    # the socket, under the brow
    s.scoop((0, -0.165, 0.42), (0.155, 0.065, 0.2), k=0.02)
    for sd in (-1, 1):
        s.scoop((sd * 0.15, -0.17, 0.4), (0.03, 0.045, 0.1), k=0.012)
    s.plate_at((-0.1, 0.4, 0.75), (0.02, -0.75, -0.8), (0.12, 0.085), 0.026, 33)
    s.plate_at((0.12, 0.42, 0.7), (-0.02, -0.75, -0.75), (0.1, 0.09), 0.022, 34, 5)
    s.plate_at((0, 0.7, 0.15), (0, -1, 0), (0.15, 0.13), 0.028, 35)
    for sd in (-1, 1):
        s.plate_at((sd * 0.7, 0.08, 0.35), (-sd, -0.1, -0.15), (0.1, 0.06), 0.022, 36 + sd, 5)
    j = Head((-0.42, -0.5, -0.12), (0.42, 0.0, 0.8))
    for sd in (-1, 1):
        j.bar([(sd * 0.21, -0.08, 0.08, 0.055), (sd * 0.215, -0.21, 0.16, 0.07), (sd * 0.16, -0.25, 0.42, 0.06),
               (sd * 0.05, -0.245, 0.53, 0.06)], 0.03)
    j.block((0, -0.255, 0.46), (0.13, 0.055, 0.1), 0.035, rotx(8), 0.03)
    j.add((0.0, -0.24, 0.3), (0.17, 0.045, 0.2), k=0.03)
    j.block((0.0, -0.29, 0.52), (0.07, 0.035, 0.045), 0.02, k=0.015)                    # the chin's boss
    j.plate_at((0, -0.3, 1.2), (0, 0, -1), (0.12, 0.05), 0.02, 38, 5)
    for sd in (-1, 1):
        j.plate_at((sd * 0.7, -0.22, 0.25), (-sd, 0, 0), (0.13, 0.055), 0.02, 40 + sd, 5)
    eyes = [((sd * 0.112, 0.024, 0.475), sd * 24, sd * 18, (0.034, 0.0095, 0.02)) for sd in (-1, 1)]
    up = [(x, -0.112 - abs(x) * 0.05, 0.475 - 1.6 * x * x, ln, r) for x, ln, r in
          ((-0.125, 0.11, 0.022), (-0.08, 0.05, 0.014), (-0.045, 0.065, 0.016), (-0.008, 0.045, 0.014), (0.03, 0.06, 0.015),
           (0.068, 0.04, 0.013), (0.118, 0.095, 0.021))]
    dn = [(x, -0.205, 0.525 - 1.8 * x * x, ln, r) for x, ln, r in
          ((-0.085, 0.05, 0.014), (-0.05, 0.065, 0.016), (-0.015, 0.04, 0.013), (0.025, 0.06, 0.015), (0.06, 0.045, 0.014),
           (0.09, 0.055, 0.014))]
    tusks = [((0.135, -0.22, 0.48), (0.55, 1, 0.25), 0.036, 0.25, (-0.5, 0.2, -0.3)),
             ((-0.135, -0.22, 0.48), (-0.55, 1, 0.25), 0.036, 0.13, (0.3, 0.2, -0.2))]
    return s, j, eyes, up, dn, tusks, (0, -0.16, 0.36), CROWN


def boar():
    """Half boar: a long wrinkled snout, small eyes set back, two pairs of tusks."""
    s = Head((-0.45, -0.45, -0.42), (0.45, 0.46, 0.9))
    _skull(s, 0.95)
    s.limb('Head', [(0, 0.02, 0.28, 0.165), (0, -0.045, 0.5, 0.12), (0, -0.07, 0.68, 0.098)], 0.05)
    s.add((0, -0.055, 0.735), (0.115, 0.085, 0.05), rotx(-14), 0.012)                    # the snout's disc
    for i in range(4):                                                                   # wrinkles rolled up behind it
        z = 0.45 + 0.06 * i
        s.bar([(-0.085, -0.01 - 0.02 * i, z, 0.022), (0, 0.085 - 0.03 * i, z + 0.01, 0.028), (0.085, -0.01 - 0.02 * i, z, 0.022)], 0.012)
    for sd in (-1, 1):
        s.bar([(sd * 0.1, 0.02, 0.4, 0.045), (sd * 0.22, 0.03, 0.24, 0.06), (sd * 0.24, 0.0, 0.05, 0.06)], 0.03)
        s.bar([(sd * 0.21, -0.02, 0.18, 0.07), (sd * 0.19, -0.18, 0.12, 0.08)], 0.04)
        s.block((sd * 0.105, 0.12, 0.35), (0.11, 0.04, 0.09), 0.03, rotx(-10) @ roty(sd * 28) @ rotz(sd * 26), 0.018)
        s.scoop((sd * 0.038, -0.055, 0.785), (0.021, 0.027, 0.03), rotz(sd * 18), 0.006)
        s.scoop((sd * 0.12, 0.052, 0.39), (0.05, 0.026, 0.07), rotz(sd * 26), 0.01)
        s.bar([(sd * 0.075, -0.09, 0.66, 0.035), (sd * 0.13, -0.12, 0.45, 0.04)], 0.02)  # the lip rides over the tusk
    s.scoop((0, -0.2, 0.46), (0.11, 0.07, 0.25), k=0.02)
    s.plate_at((-0.11, 0.42, 0.65), (0.02, -0.8, -0.75), (0.12, 0.085), 0.026, 33)
    s.plate_at((0.12, 0.42, 0.65), (-0.02, -0.8, -0.75), (0.11, 0.085), 0.024, 34, 5)
    s.plate_at((0, 0.7, 0.2), (0, -1, 0), (0.16, 0.12), 0.03, 35)
    for sd in (-1, 1):
        s.plate_at((sd * 0.7, 0.06, 0.25), (-sd, -0.1, -0.1), (0.11, 0.06), 0.022, 36 + sd, 5)
    j = Head((-0.42, -0.5, -0.12), (0.42, 0.0, 0.85))
    for sd in (-1, 1):
        j.bar([(sd * 0.2, -0.08, 0.08, 0.055), (sd * 0.2, -0.21, 0.16, 0.07), (sd * 0.11, -0.235, 0.45, 0.05),
               (sd * 0.04, -0.22, 0.62, 0.05)], 0.03)
    j.add((0.0, -0.235, 0.36), (0.12, 0.045, 0.28), k=0.03)
    for sd in (-1, 1):
        j.plate_at((sd * 0.7, -0.22, 0.25), (-sd, 0, 0), (0.12, 0.055), 0.02, 40 + sd, 5)
    eyes = [((sd * 0.12, 0.046, 0.40), sd * 26, sd * 34, (0.028, 0.0095, 0.02)) for sd in (-1, 1)]
    up = [(sd * x, -0.135, z, ln, 0.013) for sd in (-1, 1) for x, z, ln in ((0.075, 0.6, 0.04), (0.085, 0.53, 0.05), (0.095, 0.46, 0.04))]
    dn = [(sd * x, -0.2, z, ln, 0.013) for sd in (-1, 1) for x, z, ln in ((0.03, 0.655, 0.045), (0.07, 0.56, 0.045), (0.08, 0.5, 0.05), (0.09, 0.44, 0.04))]
    tusks = [((0.075, -0.205, 0.61), (1.0, 0.75, 0.35), 0.036, 0.3, (-0.9, 1.1, -0.5)),
             ((-0.075, -0.205, 0.61), (-1.0, 0.75, 0.35), 0.036, 0.15, (0.4, 0.5, -0.2)),
             ((0.11, -0.1, 0.52), (1.0, 0.1, 0.4), 0.028, 0.18, (-0.5, 1.3, 0)),
             ((-0.11, -0.1, 0.52), (-1.0, 0.1, 0.4), 0.028, 0.2, (0.5, 1.3, 0))]
    return s, j, eyes, up, dn, tusks, (0, -0.19, 0.42), CROWN


def skull():
    """A death's head of stone: hollow cheeks, no lips, no nose left, and crystal grown through its right eye."""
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
    for i in range(7):
        x = -0.096 + 0.032 * i
        j.bar([(x, -0.245, 0.525 - 2.2 * x * x, 0.014), (x, -0.205, 0.52 - 2.2 * x * x, 0.015)], 0.008)
    eyes = [((0.106, 0.026, 0.43), 17, 14, (0.024, 0.017, 0.02))]
    rng = np.random.default_rng(3)
    up = [(x, -0.13, 0.515 - 2.2 * x * x, rng.uniform(0.045, 0.075) * (1.5 if i in (0, 7) else 1), 0.0165)
          for i, x in enumerate(-0.115 + 0.033 * np.arange(8))]
    dn = [(x, -0.205, 0.52 - 2.2 * x * x, rng.uniform(0.035, 0.06), 0.015) for x in -0.096 + 0.032 * np.arange(7)]
    for sd in (-1, 1):
        j.plate_at((sd * 0.7, -0.21, 0.2), (-sd, 0, 0), (0.13, 0.065), 0.02, 40 + sd, 5)
    j.plate_at((0, -0.29, 1.2), (0, 0, -1), (0.1, 0.045), 0.018, 38, 5)
    tusks = [((0.13, -0.225, 0.45), (0.5, 1, 0.3), 0.032, 0.24, (-0.4, 0.2, -0.4)),
             ((-0.13, -0.225, 0.45), (-0.5, 1, 0.3), 0.032, 0.11, (0.3, 0.2, -0.2))]
    crown = CROWN + [((-0.105, 0.03, 0.4), (-0.35, 0.35, 1), 0.036, 0.19), ((-0.14, 0.055, 0.39), (-0.8, 0.6, 0.8), 0.026, 0.13),
                     ((-0.08, 0.005, 0.41), (0.1, -0.1, 1), 0.022, 0.1)]
    return s, j, eyes, up, dn, tusks, (0, -0.175, 0.36), crown


# crystals: (where a ray down finds the skull, direction, radius, length), a mane swept back from horns at the brow
CROWN = [((0.1, None, 0.12), (0.4, 1, -0.6), 0.05, 0.3), ((-0.09, None, 0.1), (-0.35, 1, -0.7), 0.055, 0.34),
         ((0.01, None, 0.2), (0.05, 1, -0.5), 0.042, 0.24), ((0.05, None, -0.05), (0.2, 0.9, -0.9), 0.06, 0.4),
         ((-0.08, None, -0.08), (-0.3, 0.9, -1), 0.055, 0.34),
         ((0.2, None, 0.3), (1, 0.75, 0.05), 0.036, 0.2), ((-0.2, None, 0.3), (-1, 0.75, 0.05), 0.038, 0.07)]
FACES = {'brute': brute, 'boar': boar, 'skull': skull}


def head(style, mats, jaw_pivot, outline):
    """(Head mesh, Jaw mesh in its own space, crystal mesh) of a face in FACES."""
    s, j, eyes, up, dn, tusks, mouth, crown = FACES[style]()
    jaw_pivot, mouth = np.asarray(jaw_pivot, float), np.asarray(mouth, float)
    spots = []
    for (x, y, z), d, r, ln in crown:
        b = np.array((x, y or 0, z), float)
        if y is None:
            p, _ = s.hit((x, 0.45, z), (0, -1, 0), 0.9)
            if p is None:
                continue
            b = p - np.array(d, float) / np.linalg.norm(d) * r * 0.6
        spots.append((b, d, r, ln))
    inside = lambda c, r: lambda p: np.clip(1.6 * (1 - np.linalg.norm((p - c) / r, axis=1)), 0, 1)
    roughen(s, HEAD_FOLDS, RELIEF, 0.8)
    roughen(j, HEAD_FOLDS, RELIEF, 0.8)
    kw = dict(ramps=RAMPS, folds=HEAD_FOLDS, scale=RELIEF, low=False, lift=1.3)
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
