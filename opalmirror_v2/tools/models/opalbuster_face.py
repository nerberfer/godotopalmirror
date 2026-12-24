"""The Opalbuster's head: a geode with a face. Boulders over the same glowing core as his body (`opalbuster_body`), eyes that
burn in the gap under a heavy brow, and a jaw that opens on a mouthful of amethyst.

Earlier faces, all Drayton's calls: a puppet's grin (Dec 21 2026: "can we redesign his face a bit"), a stone skull ("a weird
blocky face"), a horned beast's skull of old bone (Dec 22). The skull went with the redesign of Dec 24 2026 (full creative
freedom): bone belonged to a beast, not to a golem. Its horns of crystal, which he picked, stay.

Coordinates are the Head node's own: metres, x to the model's left, y up, z forward, origin at the head pivot.
"""
import math

import numpy as np

import amethyst_kit
from glb_kit import Material, Mesh
from opalbuster_body import CREASE, GRAIN, RAMPS, boulder, seams, zones
from opalbuster_head import _at, rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen

VOX = 0.0085
TEXELS = 110                    # a metre
RELIEF = 0.5                    # the stone's relief, this much smaller than the body's
EYE = Material('obf_eye', color=(1.0, 0.75, 0.9, 1.0), emissive=(1.0, 0.55, 0.85), rough=0.3)

SKULL = [  # centre, half sizes, turn (x, y, z). Mirrored pairs are given once, with x > 0, and jostled a little on each side
    ((0, 0.13, 0.08), (0.27, 0.23, 0.36), (10, 0, 2)),                                            # one great block, sloping back
    ((0.135, 0.195, 0.38), (0.175, 0.058, 0.12), (10, 16, 25)),                                   # the brow: overhangs, dips to a point between the eyes
    ((0, -0.02, 0.41), (0.12, 0.075, 0.13), (12, 0, -2)),                                         # the muzzle, short and blunt
    ((0.225, -0.05, 0.24), (0.07, 0.13, 0.2), (0, 16, 10)),                                       # cheeks, down over the corners of the mouth
]
SOCKET = ((0.128, 0.095, 0.44), (0.1, 0.04, 0.13), 25, 16)                                        # centre, radii, slant, turn: a slit burning under the brow
JAW = [((0.0, -0.33, 0.36), (0.2, 0.085, 0.17), (-10, 0, 2)), ((0.215, -0.25, 0.14), (0.065, 0.1, 0.25), (-14, 8, -6))]


def _rocks(s, rows, seed):
    rng = np.random.default_rng(seed)
    n = 0
    for c, r, a in rows:
        for sd in ((1, -1) if c[0] else (1,)):
            j = rng.normal(0, 0.006, 3) if c[0] else 0
            boulder(s, 'Head', np.array(c) * (sd, 1, 1) + j, r, (a[0] + rng.normal(0, 2), a[1] * sd, a[2] * sd), seed + n, 0.004)
            n += 1


def skull():
    s, j = (Sculpt(VOX, lo, hi, ('Head',)) for lo, hi in (((-0.6, -0.4, -0.45), (0.6, 0.6, 0.75)), ((-0.45, -0.55, -0.2), (0.45, 0.02, 0.75))))
    for g in (s, j):
        g.stone_cell, g.grain, g.geodes = 0.7, GRAIN, []
    s.limb('Head', [(0, 0.05, -0.1, 0.25), (0, -0.05, -0.34, 0.28)], 0.06)                        # the back of it, in the neck
    s.blob('Head', (0, 0.05, 0.16), (0.23, 0.15, 0.21), k=0.03)
    _rocks(s, SKULL, 10)
    for sd in (-1, 1):
        c, r, tilt, yaw = SOCKET
        c, R = np.array(c) * (sd, 1, 1), roty(sd * yaw) @ rotz(sd * tilt)
        sl, P = s.box(c - 0.2, c + 0.2)
        hole = (1 - np.linalg.norm(((P - c) @ R) / r, axis=-1)) * min(r)
        s.acc[sl] = np.minimum(s.acc[sl], -hole)
        s.plate[sl] = np.where(hole > -0.012, 0, s.plate[sl])                                     # the core shows in them
    j.limb('Head', [(-0.2, -0.17, 0.02, 0.06), (-0.17, -0.27, 0.2, 0.075), (0, -0.3, 0.33, 0.085), (0.17, -0.27, 0.2, 0.075), (0.2, -0.17, 0.02, 0.06)], 0.03)
    j.blob('Head', (0, -0.29, 0.17), (0.15, 0.035, 0.18), k=0.02)                                  # the floor of the mouth
    _rocks(j, JAW, 40)
    return s, j


# The horns (Drayton, Dec 22 2026: "can we do horned skull but the horns are crystals?", then "the long and short horns look
# odd", and of two matching pairs: "let's do curved up"). Each is a chain of crystals, every one growing out of the one before
# and turning further up: (direction, x away from the head; radius; length; how far along it the next one stands). Nothing grows
# in front of or beside the eyes (Drayton, Dec 21 2026: "there are crystals in the way of the eyes making them look weird").
HORN = [((1, 0.3, 0.0), 0.12, 0.36, 0.42), ((0.9, 0.62, 0.08), 0.104, 0.36, 0.42), ((0.6, 0.95, 0.18), 0.086, 0.36, 0.42), ((0.22, 1, 0.3), 0.064, 0.42, 0.5)]
SPUR = [((0.5, 1, -0.6), 0.05, 0.22, 0)]                                                              # a small one at its foot


def horns(mats, outline):
    m = Mesh('HeadCrystals', outline)
    for sd in (1, -1):
        for chain, seed in ((HORN, 410), (SPUR, 450)):
            p = np.array((sd * 0.27, 0.24, -0.04))
            for i, (d, r, ln, on) in enumerate(chain):
                d = np.array(d, float) * (sd, 1, 1)
                d /= np.linalg.norm(d)
                amethyst_kit.point(m, mats['dark' if i else 'quartz'], p - d * r * 0.4, d, r, ln, seed + i)
                p = p + d * ln * on
    return m


def _teeth(m, mats, up, rng):
    """Amethyst teeth, no two alike: a row along the lip that runs down to the corners, and in the jaw a pair of tusks, one
    broken short."""
    for i, a in enumerate(np.radians(np.linspace(-80, 80, 9 if up else 8))):
        ln = 0.045 + 0.075 * rng.random()
        if up:
            p, d = (0.15 * math.sin(a), -0.245 - 0.03 * math.sin(a) ** 2, 0.2 + 0.3 * math.cos(a)), (0.3 * math.sin(a), 1, 0.15)
        else:
            p, d = (0.15 * math.sin(a), -0.1 - 0.07 * math.sin(a) ** 2, 0.2 + 0.33 * math.cos(a)), (0.1 * math.sin(a), -1, 0.1)
            ln *= 1.6 if i in (2, 5) else 1.0
        d = np.array(d, float) + rng.normal(0, 0.12, 3) * (1, 0, 1)
        amethyst_kit.point(m, mats['quartz'], np.array(p) - np.array(d) * 0.02, d / np.linalg.norm(d), 0.014 + 0.13 * ln, ln * 1.35, 700 + 20 * up + i)
    if up:
        for sd, ln in ((1, 0.36), (-1, 0.25)):
            d = np.array((sd * 0.5, 1, 0.3))
            amethyst_kit.point(m, mats['quartz'], (sd * 0.15, -0.28, 0.42), d / np.linalg.norm(d), 0.048, ln, 760 + sd)


def head(mats, jaw_pivot, outline):
    """(Head mesh, Jaw mesh in its own space, crystal mesh) of the face."""
    s, j = skull()
    jaw_pivot = np.asarray(jaw_pivot, float)
    rng = np.random.default_rng(5)
    out = []
    for g, name, tris, up in ((s, 'Head', 9000, False), (j, 'Jaw', 5000, True)):
        roughen(g, [], RELIEF, 0.7)
        m, _, _ = finish(g, name, tris, TEXELS, outline, ramps=RAMPS, scale=RELIEF, low=False, lift=0.8, zones=zones(g))
        seams(m, g)
        m.crease = CREASE
        _teeth(m, mats, up, rng)
        out.append(m)
    hm, jm = out
    for sd in (-1, 1):
        hm.ellipsoid(EYE, 0.06, 0.02, 0.02, segs=10, rings=6, m=_at((sd * 0.128, 0.09, 0.4), roty(sd * 16) @ rotz(sd * 25)))
    for g in jm.groups.values():
        g[0] = [q - jaw_pivot for q in g[0]]
    return hm, jm, horns(mats, outline)
