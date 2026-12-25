"""The Opalbuster's head: an eyeless beast, all mouth. The plates of his back run on over a low skull to the snout, his lips are
gone and his teeth are long, crooked and stained, one here and there missing.

Drayton, Dec 24 2026: "i hate the face" (a golem's, with slit eyes over a row of teeth), then of three he picked the one with no eyes
and a huge mouth, then this one on the beast's body (`opalbuster_body`) over the same mouth in a boulder, whose pink gums and
tidy teeth looked like a grin. Earlier faces: a puppet's grin (Dec 21 2026), a stone skull ("a weird blocky face"), a horned beast's
skull of old bone (Dec 22). The horns of crystal, which he picked with that one, stay.

Coordinates are the Head node's own: metres, x to the model's left, y up, z forward, origin at the head pivot.
"""
import numpy as np

import amethyst_kit
from glb_kit import Mesh
from opalbuster_body import CREASE, RAMPS, noise, shine, shingle, zones
from opalbuster_head import rotx, rotz
from sculpt_kit import Sculpt, finish, roughen

VOX = 0.0085
TEXELS = 110                    # a metre
RELIEF = 0.5                    # the stone's relief, this much smaller than the body's


def _plate(g, start, way, d, w, l, t, seed, reach):
    at, n = g.hit(start, way, 1.2)
    if at is not None:
        shingle(g, 'Head', at, n, d, w, l, t, seed, reach)


def skull():
    s, j = (Sculpt(VOX, lo, hi, ('Head',)) for lo, hi in (((-0.55, -0.42, -0.72), (0.55, 0.62, 0.95)), ((-0.45, -0.55, -0.25), (0.45, 0.1, 0.95))))
    for g in (s, j):
        g.stone_cell, g.grain = 0.42, (1.0, 0.8)
    # ---- the skull: low and long, running down into a muzzle
    s.limb('Head', [(0, 0.04, -0.1, 0.26), (0, -0.02, -0.36, 0.26)], 0.06)
    s.blob('Head', (0, 0.14, 0.04), (0.27, 0.17, 0.3), rotx(8), 0.04)
    s.limb('Head', [(0, 0.13, 0.2, 0.19), (0, 0.085, 0.42, 0.145), (0, 0.06, 0.58, 0.115)], 0.04)
    s.blob('Head', (0, 0.12, 0.62), (0.095, 0.06, 0.07), k=0.03)
    for sd in (1, -1):
        s.blob('Head', (sd * 0.22, 0.0, 0.06), (0.1, 0.17, 0.18), rotz(sd * 8), 0.03)                                     # the jaw's muscle
        s.limb('Head', [(sd * 0.25, 0.12, 0.02, 0.06), (sd * 0.19, 0.13, 0.26, 0.05), (sd * 0.1, 0.13, 0.46, 0.035)], 0.02)     # cheekbone
        s.limb('Head', [(sd * 0.185, 0.0, 0.22, 0.04), (sd * 0.145, 0.005, 0.44, 0.036), (sd * 0.07, 0.005, 0.63, 0.034)], 0.02)     # gum
        s.carve([(sd * 0.035, 0.135, 0.70), (sd * 0.075, 0.15, 0.64), (sd * 0.085, 0.17, 0.58)], 0.014, 0.008)            # nostril slits
    for i, (z, w) in enumerate(((0.34, 0.13), (0.14, 0.17), (-0.08, 0.2))):
        _plate(s, (0, 0.9, z), (0, -1, 0), (0.05 * (-1) ** i, 0, -1), w, 0.15, 0.045, 11 + i, 0.12)
    for sd in (1, -1):
        for i, (x, y, z, w) in enumerate(((0.14, 0.2, 0.26, 0.1), (0.23, 0.2, 0.08, 0.13), (0.27, 0.16, -0.12, 0.15))):
            d = np.array((-sd * 0.8, -0.6, 0))
            _plate(s, np.array((sd * x, y, z)) - d * 0.5, d, (sd * 0.35, -0.1, -1), w, 0.14, 0.04, 31 + i + 7 * (sd > 0), 0.12)
    # ---- the jaw: a trap, with a tongue in it and spines under the chin
    U = [(0.24, -0.12, 0.0, 0.07), (0.21, -0.22, 0.16, 0.075), (0.15, -0.25, 0.4, 0.062), (0.065, -0.255, 0.57, 0.058)]
    j.limb('Head', U + [(-x, y, z, r) for x, y, z, r in U[::-1]], 0.025)
    j.blob('Head', (0, -0.27, 0.28), (0.15, 0.035, 0.3), k=0.02)
    j.limb('Head', [(0, -0.225, 0.12, 0.06), (0, -0.215, 0.3, 0.05), (0.02, -0.225, 0.46, 0.025)], 0.012)
    for sd in (1, -1):
        for i, (y, z, w) in enumerate(((-0.26, 0.36, 0.07), (-0.24, 0.16, 0.09), (-0.17, -0.02, 0.1))):
            _plate(j, (sd * 0.7, y, z), (-sd, 0, 0), (0, 0.12, -1), w, 0.12, 0.03, 51 + i + 7 * (sd > 0), 0.1)
        j.limb('Head', [(sd * 0.05, -0.3, 0.55, 0.03), (sd * 0.055, -0.38, 0.58, 0.008)], 0.01)
        j.limb('Head', [(sd * 0.12, -0.29, 0.42, 0.028), (sd * 0.14, -0.37, 0.42, 0.007)], 0.01)
    return s, j


# The horns (Drayton, Dec 22 2026: "can we do horned skull but the horns are crystals?", then "the long and short horns look
# odd", and of two matching pairs: "let's do curved up"). Each is a chain of crystals, every one growing out of the one before
# and turning further up: (direction, x away from the head; radius; length; how far along it the next one stands).
HORN = [((1, 0.3, -0.25), 0.09, 0.34, 0.42), ((0.9, 0.62, 0.0), 0.08, 0.36, 0.42), ((0.6, 0.95, 0.2), 0.066, 0.36, 0.42), ((0.22, 1, 0.38), 0.05, 0.42, 0.5)]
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


TEETH = 12                      # a side
SIZES, OFTEN = (0.06, 0.09, 0.12, 0.17, 0.22), (.2, .26, .26, .17, .11)


def _teeth(m, mats, low):
    """Uneven points that close past each other, thin and crooked. The fangs aren't a pair, and one here and there is gone."""
    rng = np.random.default_rng(90 + low)
    for sd in (1, -1):
        for i in range(TEETH):
            t = min(max((i + rng.uniform(-0.25, 0.25)) / (TEETH - 1), 0), 1)                 # from the back of the jaw to the front
            x, z = np.interp(t, (0, 0.45, 0.85, 1), (0.19, 0.15, 0.08, 0.02)), np.interp(t, (0, 0.45, 0.85, 1), (0.16, 0.42, 0.6, 0.645))
            big = rng.choice(SIZES, p=OFTEN)
            if i == (8 if low else 9):
                big = 0.25 if sd > 0 else 0.17
            if rng.random() < 0.07:
                continue
            d = np.array((sd * (0.22 if low else 0.1), 1 if low else -1, 0.16)) + rng.normal(0, 0.17, 3) * (1, 0, 1)
            p = np.array((sd * x * (0.92 if low else 1), -0.215 if low else 0.0, z - (0.035 if low else 0)))
            amethyst_kit.point(m, mats['tooth'], p, d / np.linalg.norm(d), 0.013 + 0.075 * big, big * 1.1, 700 + 40 * low + 3 * i + (sd > 0))


def head(mats, jaw_pivot, outline):
    """(Head mesh, Jaw mesh in its own space, crystal mesh) of the face."""
    s, j = skull()
    out = []
    for g, name, tris, low in ((s, 'Head', 11000, False), (j, 'Jaw', 7000, True)):
        roughen(g, [], RELIEF, 0.8)

        def inside(p, low=low):
            return ((p[:, 0] / 0.195) ** 2 + ((p[:, 2] - 0.05) / 0.6) ** 2 < 1) & (p[:, 1] > -0.262 if low else p[:, 1] < 0.03)

        def into(p, n):
            """What faces the middle of his mouth: the root of his jaw and his nape don't, and they show when he throws his head back."""
            q = np.array((0, -0.1, 0.3)) - p
            return (q * n).sum(1) / np.linalg.norm(q, axis=1) > 0.3
        m, _, _ = finish(g, name, tris, TEXELS, outline, ramps=RAMPS, scale=RELIEF, low=False, lift=0.6,
                         zones=lambda p, n, base=zones(g, True): base(p, n) + [('gum', inside(p) & into(p, n))])

        def throat(p, n):
            """Far back in his mouth."""
            return inside(p) * into(p, n) * np.clip((0.3 - p[:, 2]) / 0.32, 0, 1) * (0.9 + 0.12 * noise(p, 0.05, 8))
        shine(m, g, throat)
        m.crease = CREASE
        _teeth(m, mats, low)
        out.append(m)
    hm, jm = out
    for g in jm.groups.values():
        g[0] = [q - np.asarray(jaw_pivot, float) for q in g[0]]
    return hm, jm, horns(mats, outline)
