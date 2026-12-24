"""The Opalbuster's head: a boulder that is all mouth. No eyes, no brow, no nose; a glow and great splinters of amethyst inside.

Drayton, Dec 24 2026, on the golem's face before it (slit eyes over a row of teeth): "i hate the face and shoulder". Of three
pictured (`/mnt/project-files/opalbuster-rework/faces/`: a cracked stone mask, this one, the horned skull again) he picked this.
Earlier faces: a puppet's grin (Dec 21 2026), a stone skull ("a weird blocky face"), a horned beast's skull of old bone (Dec 22).
The horns of crystal, which he picked with that one, stay.

Coordinates are the Head node's own: metres, x to the model's left, y up, z forward, origin at the head pivot.
"""
import math

import numpy as np

import amethyst_kit
from glb_kit import Mesh
from opalbuster_body import CREASE, GRAIN, RAMPS, boulder, seams, zones
from sculpt_kit import Sculpt, finish, roughen

VOX = 0.0085
TEXELS = 110                    # a metre
RELIEF = 0.5                    # the stone's relief, this much smaller than the body's

def _rocks(s, rows, seed):
    rng = np.random.default_rng(seed)
    n = 0
    for c, r, a in rows:
        for sd in ((1, -1) if c[0] else (1,)):
            j = rng.normal(0, 0.006, 3) if c[0] else 0
            boulder(s, 'Head', np.array(c) * (sd, 1, 1) + j, r, (a[0] + rng.normal(0, 2), a[1] * sd, a[2] * sd), seed + n, 0.004)
            n += 1


def skull():
    """No eyes and no brow: a boulder that is all mouth, full of light and splinters of crystal."""
    s, j = (Sculpt(VOX, lo, hi, ('Head',)) for lo, hi in (((-0.6, -0.4, -0.45), (0.6, 0.6, 0.75)), ((-0.45, -0.55, -0.2), (0.45, 0.05, 0.75))))
    for g in (s, j):
        g.stone_cell, g.grain, g.geodes = 0.7, GRAIN, []
    s.limb('Head', [(0, 0.05, -0.1, 0.25), (0, -0.05, -0.34, 0.28)], 0.06)
    s.blob('Head', (0, 0.05, 0.12), (0.25, 0.13, 0.28), k=0.03)
    _rocks(s, [((0, 0.17, 0.08), (0.3, 0.17, 0.36), (20, 0, 4)), ((0.16, 0.06, 0.36), (0.17, 0.085, 0.14), (14, 28, 10)),
               ((0.27, 0.0, 0.12), (0.07, 0.15, 0.2), (0, 8, 6))], 210)
    j.limb('Head', [(-0.23, -0.15, 0.02, 0.06), (-0.2, -0.27, 0.22, 0.075), (0, -0.31, 0.36, 0.08), (0.2, -0.27, 0.22, 0.075), (0.23, -0.15, 0.02, 0.06)], 0.03)
    j.blob('Head', (0, -0.3, 0.17), (0.18, 0.035, 0.18), k=0.02)
    _rocks(j, [((0.13, -0.35, 0.34), (0.16, 0.09, 0.15), (-14, 28, 8)), ((0.255, -0.26, 0.12), (0.065, 0.1, 0.24), (-12, 8, -6))], 240)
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


def _teeth(m, mats, up):
    """Great uneven points that close past each other."""
    rng = np.random.default_rng(31 + up)
    for i, a in enumerate(np.radians(np.linspace(-85, 85, 10) if up else np.linspace(-78, 78, 9))):
        big = (0.24, 0.13, 0.2, 0.11, 0.17, 0.25, 0.12, 0.21, 0.14, 0.19)[(i * 3 + 4 * up) % 10] * rng.uniform(0.9, 1.1)
        r0 = 0.225
        p = np.array((r0 * math.sin(a), -0.27 if up else 0.0, 0.19 + 0.25 * math.cos(a)))
        d = np.array((0.28 * math.sin(a) * (1 if up else 0.5), 1 if up else -1, 0.22 * math.cos(a))) + rng.normal(0, 0.1, 3) * (1, 0, 1)
        amethyst_kit.point(m, mats['quartz'], p, d / np.linalg.norm(d), 0.022 + 0.1 * big, big * 1.2, 700 + 20 * up + i)


def head(mats, jaw_pivot, outline):
    """(Head mesh, Jaw mesh in its own space, crystal mesh) of the face."""
    s, j = skull()
    jaw_pivot = np.asarray(jaw_pivot, float)
    out = []
    for g, name, tris, up in ((s, 'Head', 9000, False), (j, 'Jaw', 5000, True)):
        roughen(g, [], RELIEF, 0.7)
        m, _, _ = finish(g, name, tris, TEXELS, outline, ramps=RAMPS, scale=RELIEF, low=False, lift=0.8, zones=zones(g))
        seams(m, g)
        m.crease = CREASE
        _teeth(m, mats, up)
        out.append(m)
    hm, jm = out
    for g in jm.groups.values():
        g[0] = [q - jaw_pivot for q in g[0]]
    return hm, jm, horns(mats, outline)
