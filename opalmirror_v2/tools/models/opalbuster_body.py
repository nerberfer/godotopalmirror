"""The Opalbuster's sculpted body: one skin that bends, from the neck to the toes (the head is `opalbuster_head`).

Drayton, Dec 21 2026: "can you give the 3d model a redesign now that you have the extra tool too?" The body before this
was the drawing cut into 12 rigid balloons; this one is sculpted the way the Sculpt Models skill says to: big masses
first (a gorilla's shoulders, knuckle arms and bowed legs under a bison's hump), merged into one volume, then muscles where they work, then
plates of stone laid over the parts that take the blows, and nothing between them, so the eye has somewhere to rest.

Everything is a signed-distance part in model metres (x to the model's left, y up, z forward), smooth-unioned on a
voxel grid and skinned with marching cubes (`sculpt`). Each part belongs to a bone; a vertex follows the bones whose
parts it lies nearest (`weights`), so elbows, knees and the waist bend. The mesh is then thinned and unwrapped in bpy,
and its paint is baked a texel at a time (`paint`) from the sculpt itself: hollows dark, ridges and upward planes lit,
the plates paler than the flesh, in the head's own plum ramp.
"""
import math

import numpy as np
from scipy import ndimage
from skimage import measure
from PIL import Image

from glb_kit import Material, Mesh
from opalbuster_head import PLUM, rotx, roty, rotz

VOX = 0.016
LO, HI = (-1.75, -0.05, -0.8), (1.8, 3.3, 1.0)
K = 0.06                        # how softly the masses run together
BONES = ['Hips', 'Torso', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL', 'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL']


class Sculpt:
    """Signed-distance parts (metres, positive inside) on a grid, each worked out only in its own box."""
    def __init__(s, vox=VOX):
        s.vox, s.lo = vox, np.array(LO)
        s.n = np.ceil((np.array(HI) - s.lo) / vox).astype(int) + 1
        s.acc = np.full(s.n, -0.3, np.float32)
        s.bone = {b: np.full(s.n, -0.3, np.float32) for b in BONES}
        s.plate = np.zeros(s.n, np.uint8)          # 0 flesh, else the plate's number
        s.rock = np.zeros(s.n, bool)               # the clubs' crystal rubble
        s.horn = np.zeros(s.n, bool)               # the toes' claws

    def box(s, lo, hi):
        a = np.clip(np.floor((np.asarray(lo) - s.lo) / s.vox).astype(int), 0, s.n)
        b = np.clip(np.ceil((np.asarray(hi) - s.lo) / s.vox).astype(int) + 1, 0, s.n)
        sl = tuple(slice(i, j) for i, j in zip(a, b))
        ax = [s.lo[i] + s.vox * np.arange(a[i], b[i]) for i in range(3)]
        return sl, np.stack(np.meshgrid(*ax, indexing='ij'), -1).astype(np.float32)

    @staticmethod
    def _smax(a, b, k):
        h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
        return a * (1 - h) + b * h + k * h * (1 - h)

    def _put(s, bone, sl, d, k):
        s.acc[sl] = s._smax(s.acc[sl], d, k)
        s.bone[bone][sl] = np.maximum(s.bone[bone][sl], d)

    def blob(s, bone, c, r, rot=None, k=K):
        c, r = np.asarray(c, float), np.asarray(r, float)
        m = r.max() + 2 * k
        sl, P = s.box(c - m, c + m)
        q = P - c
        if rot is not None:
            q = q @ rot
        a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
        s._put(bone, sl, np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min()), k)

    def limb(s, bone, pts, k=K):
        """A chain of tapering round segments: pts [(x, y, z, r)]."""
        for p, q in zip(pts, pts[1:]):
            a, b, ra, rb = np.array(p[:3], float), np.array(q[:3], float), p[3], q[3]
            m = max(ra, rb) + 2 * k
            sl, P = s.box(np.minimum(a, b) - m, np.maximum(a, b) + m)
            ab = b - a
            t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
            s._put(bone, sl, ra + (rb - ra) * t - np.linalg.norm(P - a - t[..., None] * ab, axis=-1), k)

    def claw(s, bone, pts):
        before = s.acc.copy()
        s.limb(bone, pts, 0.008)
        s.horn |= (s.acc > before + 1e-4) & (s.acc > -0.03)

    def rock_blob(s, bone, c, r, seed, k=0.02, n=16, stone=True, rot=None):
        """A lump with flat broken faces: a ball cut by random planes."""
        rng = np.random.default_rng(seed)
        c, r = np.asarray(c, float), np.asarray(r, float)
        m = r.max() * 1.15 + 2 * k
        sl, P = s.box(c - m, c + m)
        q = P - c
        if rot is not None:
            q = q @ rot
        i = np.arange(n) + 0.5
        ph, th = np.arccos(1 - 2 * i / n), math.pi * (1 + 5 ** 0.5) * i
        N = np.stack([np.cos(th) * np.sin(ph), np.sin(th) * np.sin(ph), np.cos(ph)], 1) + rng.normal(0, 0.2, (n, 3))
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        d = np.full(q.shape[:3], 9.0, np.float32)
        for nn in N:
            d = np.minimum(d, rng.uniform(0.82, 1.0) - (q / r) @ nn)
        d = d * r.min()
        if stone:
            s.rock[sl] |= d > s.acc[sl] - 0.004
        s._put(bone, sl, d, k)

    def slab(s, bone, c, normal, size, thick, seed, sides=6, k=0.012, up=(0, 1, 0), depth=0.3, corners=0.18):
        """A plate of stone laid on the body: the body's own surface raised by `thick` inside an angular outline of
        half-sizes `size` (across, up) facing `normal`, with a groove cut round it."""
        rng = np.random.default_rng(seed)
        c, n = np.asarray(c, float), np.asarray(normal, float)
        n /= np.linalg.norm(n)
        u = np.cross(np.asarray(up, float), n); u /= np.linalg.norm(u)
        v = np.cross(n, u)
        m = max(size) * 1.3 + depth * 0.7 + 0.05
        sl, P = s.box(c - m, c + m)
        q = P - c
        a, b, w = (q @ u) / size[0], (q @ v) / size[1], q @ n
        edge = np.full(a.shape, 9.0, np.float32)
        off = rng.uniform(0, math.tau)
        for i in range(sides):
            th = off + math.tau * (i + rng.uniform(-corners, corners)) / sides
            edge = np.minimum(edge, rng.uniform(0.82, 1.05) - (a * math.cos(th) + b * math.sin(th)))
        edge = edge * min(size)
        edge = np.minimum(edge, depth - np.abs(w))
        acc = s.acc[sl]
        crown = np.clip(edge / 0.12, 0, 1)                      # thickest in the middle, bevelled at the rim
        top = np.minimum(acc + thick * (0.6 + 0.4 * crown), edge * 1.6)
        near = [b for b in BONES if b[:3] != 'Tor' and b[-1] != bone[-1] or (b[:3], bone[:3]) in (('For', 'Leg'), ('Leg', 'For'))]
        other = np.max([s.bone[b][sl] for b in near if b != bone and b != 'Hips'], 0)
        if bone != 'Hips':
            top = np.where(other > s.bone[bone][sl], -0.3, top)       # not onto the arm that hangs beside a leg
        cut = 0.03 * (1 - np.abs(edge + 0.012) / 0.03).clip(0, 1) * (np.abs(w) < depth - 0.02)
        new = np.maximum(acc - cut, top)
        s.plate[sl] = np.where((top > acc - cut) & (top > -0.05), seed % 250 + 1, s.plate[sl])
        s.acc[sl] = new
        s.bone[bone][sl] = np.maximum(s.bone[bone][sl], top)

    def carve(s, pts, r, k=0.02):
        """A crease along a polyline."""
        for p, q in zip(pts, pts[1:]):
            a, b = np.array(p, float), np.array(q, float)
            m = r + 2 * k
            sl, P = s.box(np.minimum(a, b) - m, np.maximum(a, b) + m)
            t = np.clip(((P - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
            d = r - np.linalg.norm(P - a - t[..., None] * (b - a), axis=-1)
            s.acc[sl] = -s._smax(-s.acc[sl], d, k)

    def sample(s, grid, p, order=1):
        return ndimage.map_coordinates(grid, ((np.asarray(p) - s.lo) / s.vox).T, order=order, mode='nearest')

    def hit(s, a, d, far=3.0, bone=None):
        """Where a ray from outside first meets the body (or only this bone's part of it), and the surface's normal there."""
        d = np.asarray(d, float) / np.linalg.norm(d)
        t = np.arange(0, far, s.vox / 2)
        P = np.asarray(a, float) + t[:, None] * d
        i = np.nonzero(s.sample(s.acc if bone is None else s.bone[bone], P) > 0)[0]
        if not len(i):
            return None, None
        p = P[i[0]]
        return p, s.normal(p[None])[0]

    def normal(s, p, h=0.02):
        g = np.stack([s.sample(s.acc, p + h * e) - s.sample(s.acc, p - h * e) for e in np.eye(3)], 1)
        return -g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


def masses(s):
    """The big shapes: what reads in silhouette."""
    # ---- trunk: it leans to its left (+x) and hunches forward over a narrow waist
    s.blob('Hips', (-0.12, 1.56, -0.05), (0.36, 0.2, 0.24), rotz(-6))
    s.limb('Torso', [(-0.09, 1.66, 0.02, 0.25), (0.0, 1.9, 0.05, 0.28)], 0.1)
    s.blob('Torso', (0.25, 2.18, 0.08), (0.56, 0.4, 0.39), rotz(-24), 0.1)
    s.blob('Torso', (0.34, 2.55, -0.1), (0.52, 0.38, 0.42), rotz(6) @ rotx(-18), 0.12)                          # the hump
    s.blob('Torso', (0.42, 2.74, -0.02), (0.3, 0.22, 0.28), rotx(-15), 0.12)
    s.limb('Torso', [(0.42, 2.44, 0.05, 0.31), (0.48, 2.3, 0.3, 0.29), (0.495, 2.17, 0.5, 0.275)], 0.1)      # the neck
    s.limb('Torso', [(0.35, 2.62, 0.02, 0.2), (-0.2, 2.48, 0.08, 0.19)], 0.08)                                  # yoke
    s.limb('Torso', [(0.45, 2.55, 0.02, 0.2), (0.86, 2.38, 0.08, 0.17)], 0.08)
    # ---- arms: long, the reach of a knuckle-walker, thin above and swelling into the clubs
    s.blob('ShoulderR', (-0.4, 2.36, 0.17), (0.38, 0.29, 0.33), rotz(42), 0.07)
    s.limb('ShoulderR', [(-0.42, 2.3, 0.2, 0.2), (-0.76, 1.9, 0.33, 0.145)])
    s.blob('ShoulderL', (0.95, 2.27, 0.18), (0.29, 0.34, 0.32), rotz(-14), 0.07)
    s.limb('ShoulderL', [(0.97, 2.22, 0.2, 0.2), (1.01, 1.6, 0.33, 0.14)])
    s.limb('ForeR', [(-0.77, 1.89, 0.34, 0.15), (-0.97, 1.55, 0.37, 0.2), (-1.09, 1.1, 0.4, 0.17), (-1.12, 0.8, 0.42, 0.2)])
    s.limb('ForeL', [(1.01, 1.6, 0.34, 0.145), (1.1, 1.3, 0.37, 0.19), (1.2, 0.95, 0.4, 0.17), (1.25, 0.75, 0.42, 0.2)])
    # ---- legs: short and bowed under the weight
    s.limb('LegR', [(-0.36, 1.52, 0.0, 0.25), (-0.5, 1.06, 0.1, 0.17)])
    s.limb('ShinR', [(-0.52, 1.01, 0.1, 0.16), (-0.53, 0.7, 0.03, 0.13), (-0.5, 0.3, 0.0, 0.115)])
    s.limb('LegL', [(0.13, 1.52, 0.0, 0.25), (0.55, 0.98, 0.1, 0.17)])
    s.limb('ShinL', [(0.585, 0.92, 0.1, 0.16), (0.54, 0.65, 0.03, 0.13), (0.39, 0.3, 0.0, 0.115)])
    for b, x, turn in (('FootR', -0.5, 9), ('FootL', 0.4, -22)):
        R = roty(-turn)
        at = lambda p: tuple(np.array((x, 0, 0)) + R @ np.array(p, float))
        s.limb(b, [(*at((0, 0.28, 0.0)), 0.125), (*at((0, 0.13, 0.2)), 0.15)], 0.05)
        s.blob(b, at((0, 0.1, -0.12)), (0.14, 0.13, 0.15), R, 0.05)                       # heel
        s.blob(b, at((0, 0.1, 0.2)), (0.24, 0.12, 0.2), R, 0.05)
        for i, (tx, tz, r) in enumerate(((-0.19, 0.33, 0.085), (0.0, 0.41, 0.1), (0.19, 0.34, 0.095))):
            s.blob(b, at((tx, 0.085, tz)), (r, 0.09, r * 1.35), R @ roty(tx * 90), 0.025)
            out = np.array((tx * 0.5, 0, 1.0)) / math.hypot(tx * 0.5, 1.0)
            q = np.array((tx, 0, tz)) + out * r * 0.9
            s.claw(b, [(*at(q + (0, 0.1, 0)), r * 0.62), (*at(q + out * 0.09 + (0, 0.07, 0)), r * 0.42),
                       (*at(q + out * 0.17 + (0, 0.025, 0)), 0.012)])


def muscles(s):
    """The second reading: what the brute works with."""
    # pectorals, lats, the arch of the ribs, belly
    s.blob('Torso', (0.02, 2.24, 0.36), (0.27, 0.19, 0.15), rotz(-22), 0.03)
    s.blob('Torso', (0.6, 2.08, 0.32), (0.25, 0.19, 0.15), rotz(-16), 0.03)
    s.limb('Torso', [(-0.22, 2.32, -0.12, 0.19), (-0.24, 1.86, -0.08, 0.09)], 0.04)
    s.limb('Torso', [(0.72, 2.24, -0.12, 0.2), (0.24, 1.8, -0.1, 0.09)], 0.04)
    for i in range(3):                                                                  # belly, three rows
        y = 1.62 + 0.15 * i
        cx = -0.1 + 0.3 * (y - 1.6)
        for sd in (-1, 1):
            s.blob('Torso' if i else 'Hips', (cx + sd * 0.095, y, 0.235 + 0.025 * i), (0.1, 0.075, 0.07), rotz(-12), 0.018)
    for sd, x0 in ((-1, -0.3), (1, 0.2)):
        for i in range(3):                                                              # ribs' teeth down the flank
            y = 1.86 + 0.12 * i
            s.limb('Torso', [(x0 + (0.1 if sd > 0 else 0.0) * i + 0.02, y, 0.18, 0.055),
                             (x0 + (0.1 if sd > 0 else 0.0) * i + 0.1 * -sd, y - 0.07, 0.28, 0.035)], 0.02)
    # the back: two ropes either side of the spine, shoulder blades
    for sd in (-1, 1):
        s.limb('Torso', [(-0.1 + sd * 0.1, 1.6, -0.19, 0.08), (0.02 + sd * 0.12, 1.95, -0.24, 0.1),
                         (0.2 + sd * 0.15, 2.3, -0.4, 0.11)], 0.03)
    s.blob('Torso', (-0.1, 2.42, -0.36), (0.24, 0.2, 0.14), rotz(30), 0.03)
    s.blob('Torso', (0.68, 2.4, -0.36), (0.24, 0.2, 0.14), rotz(-24), 0.03)
    for x, b in ((-0.33, 'LegR'), (0.1, 'LegL')):
        s.blob(b, (x, 1.5, -0.17), (0.22, 0.23, 0.15), k=0.08)
    # cords of the neck
    s.limb('Torso', [(0.2, 2.5, 0.2, 0.08), (0.36, 2.26, 0.5, 0.06)], 0.03)
    s.limb('Torso', [(0.74, 2.44, 0.2, 0.08), (0.63, 2.24, 0.5, 0.06)], 0.03)
    # arms: biceps in front, triceps behind, a bony elbow; forearm cords
    s.blob('ShoulderR', (-0.55, 2.16, 0.36), (0.12, 0.22, 0.11), rotz(-38), 0.025)
    s.blob('ShoulderR', (-0.62, 2.14, 0.14), (0.13, 0.25, 0.12), rotz(-36), 0.025)
    s.blob('ShoulderL', (0.95, 1.98, 0.36), (0.12, 0.23, 0.11), rotz(4), 0.025)
    s.blob('ShoulderL', (1.05, 1.98, 0.15), (0.13, 0.26, 0.12), rotz(2), 0.025)
    s.blob('ForeR', (-0.81, 1.88, 0.23), (0.09, 0.1, 0.1), k=0.025)
    s.blob('ForeL', (1.04, 1.6, 0.22), (0.09, 0.1, 0.1), k=0.025)
    s.limb('ForeR', [(-0.72, 1.86, 0.4, 0.07), (-0.87, 1.55, 0.48, 0.1), (-1.02, 1.25, 0.48, 0.05)], 0.025)
    s.limb('ForeL', [(0.95, 1.6, 0.4, 0.07), (1.0, 1.33, 0.48, 0.1), (1.12, 1.05, 0.48, 0.05)], 0.025)
    # legs: the outer thigh swells, the calf hangs behind, a tendon to the heel
    s.blob('LegR', (-0.58, 1.33, 0.07), (0.13, 0.25, 0.16), rotz(-14), 0.03)
    s.blob('LegR', (-0.39, 1.27, 0.15), (0.12, 0.22, 0.11), rotz(-12), 0.03)
    s.blob('LegL', (0.46, 1.32, 0.05), (0.14, 0.27, 0.16), rotz(34), 0.03)
    s.blob('LegL', (0.3, 1.2, 0.15), (0.12, 0.22, 0.11), rotz(36), 0.03)
    s.blob('ShinR', (-0.56, 0.74, -0.08), (0.12, 0.2, 0.11), rotz(-4), 0.03)
    s.blob('ShinR', (-0.46, 0.76, -0.07), (0.09, 0.19, 0.1), rotz(-4), 0.03)
    s.blob('ShinL', (0.6, 0.68, -0.08), (0.12, 0.2, 0.11), rotz(-14), 0.03)
    s.blob('ShinL', (0.49, 0.7, -0.07), (0.09, 0.19, 0.1), rotz(-14), 0.03)
    s.limb('ShinR', [(-0.51, 0.6, -0.12, 0.05), (-0.5, 0.2, -0.13, 0.045)], 0.03)
    s.limb('ShinL', [(0.53, 0.55, -0.12, 0.05), (0.39, 0.2, -0.13, 0.045)], 0.03)


def clubs(s):
    """The fists: the hand is long gone inside a boulder of crystal rubble."""
    rng = np.random.default_rng(4)
    for b, path, fist in (('ForeR', [(-1.0, 1.5, 0.38), (-1.09, 1.12, 0.4), (-1.12, 0.8, 0.42)], (-1.12, 0.68, 0.43)),
                          ('ForeL', [(1.13, 1.22, 0.38), (1.2, 0.95, 0.4), (1.25, 0.8, 0.42)], (1.26, 0.67, 0.43))):
        s.rock_blob(b, fist, (0.3, 0.26, 0.31), int(rng.integers(999)), 0.015, 15)
        path = np.array(path)
        for i in range(15):                                                 # rubble creeping up the forearm, thinning out
            t = (i / 14) ** 0.8
            j = min(int(t * 2), 1); u = t * 2 - j
            c = path[2 - j] * (1 - u) + path[1 - j] * u
            a = i * 2.4 + rng.uniform(-0.3, 0.3)
            r = 0.16 - 0.075 * t
            c = c + np.array([math.cos(a), 0.0, math.sin(a)]) * (0.14 + 0.02 * (1 - t))
            s.rock_blob(b, c, (r, r * rng.uniform(1.0, 1.5), r), int(rng.integers(999)), 0.012, 11)


PLATES = [  # bone, where the ray starts, its direction, half-sizes (across, up), thickness, seed, sides
    # down the spine like a bison in armour, each laid over the one below it
    ('Hips', (-0.1, 1.58, -1.5), (0, 0, 1), (0.3, 0.15), 0.05, 13, 6),
    ('Torso', (0.02, 1.85, -1.5), (0, -0.1, 1.2), (0.22, 0.15), 0.055, 12, 5),
    ('Torso', (0.14, 2.12, -1.5), (0, -0.15, 1.2), (0.27, 0.17), 0.06, 11, 6),
    ('Torso', (0.3, 2.5, -1.5), (0, -0.2, 1.2), (0.36, 0.24), 0.07, 10, 6),
    ('Torso', (0.02, 3.2, 1.3), (0.02, -0.85, -1.15), (0.29, 0.21), 0.08, 3, 6),        # the drawing's great plate
    ('Torso', (0.4, 3.6, 0.45), (0.0, -1, -0.45), (0.31, 0.24), 0.06, 14, 6),            # the crest of the hump
    ('ShoulderR', (-1.3, 3.0, 0.75), (0.9, -0.75, -0.5), (0.3, 0.29), 0.085, 5, 6),
    ('ShoulderR', (-1.4, 2.6, 0.95), (0.85, -0.55, -0.75), (0.15, 0.12), 0.055, 6, 5),
    ('ShoulderR', (-1.4, 2.35, 1.0), (0.85, -0.35, -0.8), (0.1, 0.16), 0.045, 7, 5),
    ('ShoulderL', (1.7, 2.95, 1.0), (-0.7, -0.7, -0.8), (0.32, 0.3), 0.085, 8, 6),
    ('ShoulderL', (1.9, 2.0, 0.8), (-0.9, -0.1, -0.6), (0.14, 0.14), 0.055, 9, 5),
    ('ForeR', (-1.5, 1.75, 1.0), (0.6, -0.1, -0.75), (0.15, 0.19), 0.05, 25, 6),
    ('ForeL', (1.6, 1.5, 1.0), (-0.6, -0.1, -0.75), (0.15, 0.2), 0.05, 26, 5),
    ('LegR', (-1.2, 1.7, -0.9), (0.8, -0.15, 0.8), (0.17, 0.2), 0.05, 23, 6),             # the haunches
    ('LegL', (0.95, 1.7, -0.9), (-0.8, -0.15, 0.8), (0.17, 0.2), 0.05, 24, 6),
    ('LegL', (1.3, 1.6, 0.6), (-0.8, -0.3, -0.5), (0.17, 0.24), 0.055, 15, 6),
    ('LegR', (-1.2, 1.55, 0.8), (0.65, -0.25, -0.7), (0.17, 0.2), 0.055, 16, 6),
    ('ShinR', (-0.53, 1.08, 1.0), (0, -0.05, -1), (0.15, 0.13), 0.07, 17, 6),
    ('ShinL', (0.62, 0.98, 1.0), (-0.03, -0.05, -1), (0.15, 0.13), 0.07, 18, 6),
    ('ShinR', (-0.54, 0.68, 1.0), (0, 0, -1), (0.12, 0.2), 0.045, 19, 5),
    ('ShinL', (0.56, 0.62, 1.0), (0, 0, -1), (0.12, 0.19), 0.045, 20, 5),
    ('FootR', (-0.5, 0.7, 0.8), (0, -0.75, -0.8), (0.17, 0.12), 0.045, 21, 6),
    ('FootL', (0.5, 0.7, 0.8), (-0.05, -0.75, -0.8), (0.17, 0.12), 0.045, 22, 6),
]


def plates(s):
    for bone, a, d, size, thick, seed, sides in PLATES:
        p, n = s.hit(a, d, bone=bone)
        if p is not None:
            s.slab(bone, p, n, size, thick, seed, sides)


def sculpt(level=3):
    """level 1: masses only (the silhouette), 2: with muscles, 3: with clubs and plates."""
    s = Sculpt()
    masses(s)
    if level >= 2:
        muscles(s)
    clubs(s)
    if level >= 3:
        plates(s)
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.002)[None, :, None].astype(np.float32))            # the soles are flat
    return s


def skin(s, blur=0.6):
    a = ndimage.gaussian_filter(s.acc, blur)
    v, f, _, _ = measure.marching_cubes(a, 0.0, spacing=(s.vox,) * 3)
    v = v + s.lo
    A, B, C = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    if np.einsum('ij,ij->i', A, np.cross(B, C)).sum() < 0:
        f = f[:, ::-1]
    return v, f


# ===================================================================== the mesh and its paint
TRIS = 18000
DENSITY = 48                    # texels a metre
ROCK = [(16, 7, 18), (30, 12, 30), (46, 18, 42), (66, 26, 56), (92, 38, 72), (122, 56, 92), (154, 84, 118)]

HORN = [(34, 24, 34), (58, 44, 56), (88, 70, 82), (124, 102, 112), (160, 138, 142)]


def thin_and_unwrap(v, f, tris=TRIS):
    """Thins the skin to `tris` triangles and unwraps it: vertices, triangles, and a uv for each triangle's corners."""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new('b')
    me.from_pydata(v.tolist(), [], f.tolist())
    ob = bpy.data.objects.new('b', me)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    mod = ob.modifiers.new('d', 'DECIMATE')
    mod.ratio = tris / len(f)
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier='d')
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.004, area_weight=0.5, correct_aspect=False,
                             scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    me = ob.data
    vv = np.empty(len(me.vertices) * 3); me.vertices.foreach_get('co', vv)
    ff = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', ff)
    uv = np.empty(len(me.loops) * 2); me.uv_layers.active.data.foreach_get('uv', uv)
    return vv.reshape(-1, 3), ff.reshape(-1, 3), uv.reshape(-1, 3, 2)


def texels(v, f, uv):
    """Every texel the triangles cover: the image's side, rows, columns, and where on the body each one is."""
    P, A = v[f], None
    area = np.linalg.norm(np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]), axis=1).sum() / 2
    e, g = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    uva = np.abs(e[:, 0] * g[:, 1] - e[:, 1] * g[:, 0]).sum() / 2
    side = int(math.ceil(DENSITY * math.sqrt(area / uva) / 16) * 16)
    where = np.full((side, side, 3), np.nan, np.float32)
    for t, q in zip(uv * side, P):
        lo = np.maximum(np.floor(t.min(0) - 1).astype(int), 0)
        hi = np.minimum(np.ceil(t.max(0) + 1).astype(int), side)
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
        d0, d1 = t[1] - t[0], t[2] - t[0]
        det = d0[0] * d1[1] - d0[1] * d1[0]
        if abs(det) < 1e-9:
            continue
        b = ((xs - t[0, 0]) * d1[1] - (ys - t[0, 1]) * d1[0]) / det
        c = ((ys - t[0, 1]) * d0[0] - (xs - t[0, 0]) * d0[1]) / det
        size = 0.75 / math.sqrt(abs(det))                       # a little past the edge, so no texel is missed
        ok = (b >= -size) & (c >= -size) & (b + c <= 1 + size)
        inside = (b >= 0) & (c >= 0) & (b + c <= 1)
        iy, ix = np.nonzero(ok)
        w = q[0] + b[ok][:, None] * (q[1] - q[0]) + c[ok][:, None] * (q[2] - q[0])
        r, k = lo[1] + iy, lo[0] + ix
        put = inside[ok] | np.isnan(where[r, k, 0])
        where[r[put], k[put]] = w[put]
    return side, where


def _noise(seed, sigma, n=64):
    a = ndimage.gaussian_filter(np.random.default_rng(seed).random((n, n, n)), sigma, mode='wrap')
    return (a - a.mean()) / a.std()


def paint(s, where):
    """The skin's colours, a texel at a time, out of the sculpt."""
    side = where.shape[0]
    has = ~np.isnan(where[..., 0])
    p = where[has]
    n = s.normal(p, 0.03)
    fine = ndimage.gaussian_filter(s.acc, 0.8)
    small = ndimage.gaussian_filter(fine, 2.0) - fine                              # > 0 in a crease a few cm wide
    broad = ndimage.gaussian_filter((s.acc > 0).astype(np.float32), 7.0)           # how walled in a spot is
    cre = s.sample(small, p)
    shut = s.sample(broad, p + n * 0.05)
    grain = np.random.default_rng(1).normal(0, 1, len(p))
    blot = ndimage.map_coordinates(_noise(2, 2.2), (p / 0.04).T % 64, order=1, mode='grid-wrap')
    streak = ndimage.map_coordinates(_noise(3, 1.2), ((p / (0.02, 0.07, 0.02)).T) % 64, order=1, mode='grid-wrap')
    i = np.clip(np.round((p - n * 0.01 - s.lo) / s.vox).astype(int), 0, s.n - 1)
    plate = s.plate[i[:, 0], i[:, 1], i[:, 2]]
    rock = s.rock[i[:, 0], i[:, 1], i[:, 2]]
    horn = s.horn[i[:, 0], i[:, 1], i[:, 2]] & ~rock
    light = n @ np.array((-0.42, 0.8, 0.42))
    low = np.clip((1.9 - p[:, 1]) / 1.9, 0, 1)                                     # dark legs under a lit back
    val = 2.9 + 1.7 * light - 1.5 * low
    val += np.where(plate > 0, 2.5 + (plate * 37 % 7) / 7 * 0.7, 0)
    val -= np.clip(cre / 0.004, -1.1, 2.6) * 1.1
    val -= np.clip((shut - 0.36) / 0.2, 0, 1) * 2.4
    val += 0.35 * blot + 0.28 * streak * (plate == 0) + 0.16 * grain
    out = np.array(PLUM)[np.clip(np.round(val), 0, len(PLUM) - 1).astype(int)]
    rv = 2.4 + 1.9 * light - np.clip(cre / 0.004, -1.2, 2.4) * 0.8 + 0.4 * blot + 0.15 * grain
    out[rock] = np.array(ROCK)[np.clip(np.round(rv), 0, len(ROCK) - 1).astype(int)][rock]
    hv = 2.0 + 2.0 * light + 0.3 * streak + 0.15 * grain - np.clip(cre / 0.004, 0, 2)
    out[horn] = np.array(HORN)[np.clip(np.round(hv), 0, len(HORN) - 1).astype(int)][horn]
    img = np.zeros((side, side, 3), np.uint8)
    img[has] = out
    idx = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)
    return Image.fromarray(img[idx[0], idx[1]])


def weights(s, v, f, order, soft=0.035):
    """Four bones and their shares for every vertex: the bones whose own shapes it is deepest in or nearest to,
    evened out along the skin so a joint bends over a hand's width."""
    d = np.stack([s.sample(s.bone[b], v) for b in BONES], 1)
    w = np.exp((d - d.max(1, keepdims=True)) / soft)
    w /= w.sum(1, keepdims=True)
    import scipy.sparse as sp
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    n = len(v)
    A = sp.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
    A.data[:] = 1
    D = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1))
    for _ in range(4):
        w = 0.5 * w + 0.5 * (D @ A @ w)
    top = np.argsort(-w, 1)[:, :4]
    ww = np.take_along_axis(w, top, 1)
    return np.array([order.index(b) for b in BONES])[top], ww / ww.sum(1, keepdims=True), w


def body(order, outline):
    """(the skinned body's Mesh, the sculpt, {bone: the points that follow it}). `order`: the skin's joint names."""
    s = sculpt()
    v, f, uv = thin_and_unwrap(*skin(s))
    side, where = texels(v, f, uv)
    mat = Material('ob_body', paint(s, where), rough=0.85)
    m = Mesh('Body', outline, smooth=True)
    m.groups[mat] = [list(v[f].reshape(-1, 3)), list(uv.reshape(-1, 2))]
    J, W, full = weights(s, v, f, order)
    from scipy.spatial import cKDTree
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        return J[i], W[i]
    m.binder = binder
    lead = np.asarray(BONES)[full.argmax(1)]
    return m, s, {b: v[lead == b] for b in BONES}


# ===================================================================== crystals
SPIKES = ((4, (0.085, 0.11), (0.32, 0.42), 0.24), (9, (0.05, 0.075), (0.2, 0.3), 0.13), (16, (0.025, 0.04), (0.1, 0.18), 0.07))
#         how many, radius, length, how far from the next: a few great points, some middling, a scatter of splinters
RIDGE = [  # where a ray meets the back, which way the crystal points, radius, length: a crest that dwindles down the spine
    ((0.66, 3.3, -0.35), (0.25, 1, -0.45), 0.12, 0.62), ((0.5, 3.3, -0.42), (-0.05, 1, -0.7), 0.1, 0.5),
    ((0.8, 3.3, -0.2), (0.6, 1, -0.3), 0.08, 0.4), ((0.3, 3.3, -0.44), (-0.2, 0.9, -0.9), 0.08, 0.36),
    ((0.34, 2.31, -2), (0.1, 0.55, -1), 0.075, 0.32), ((0.2, 1.98, -2), (0.1, 0.45, -1), 0.06, 0.24),
    ((0.06, 1.72, -2), (0, 0.4, -1), 0.045, 0.17),
    ((-0.14, 3.3, -0.12), (-0.5, 1, -0.5), 0.06, 0.28), ((-0.02, 3.3, -0.2), (-0.2, 1, -0.7), 0.045, 0.2)]


def club_crystals(s, pts, mats, bone, origin, outline, rng):
    """Crystals bursting out of a club's rubble, biggest round the fist."""
    from opalbuster_head import prism
    rock = s.sample(s.rock.astype(np.float32), pts) > 0.4
    pts = pts[rock]
    n = s.normal(pts, 0.03)
    fist = (pts[:, 1].max() - pts[:, 1]) / np.ptp(pts[:, 1])
    m = Mesh('ClubCrystals' + bone[-1], outline)
    placed = []
    for count, rr, ll, gap in SPIKES:
        w = np.clip(fist, 0.02, 1) ** (2.2 if rr[0] > 0.08 else 1.1)
        w = w * np.where(n[:, 1] > -0.75, 1, 1e-4)                        # not under the fist, where it stands on the floor
        got = 0
        for i in rng.choice(len(pts), min(len(pts), 900), replace=False, p=w / w.sum()):
            if any(np.linalg.norm(pts[i] - q) < g for q, g in placed) or got >= count:
                continue
            placed.append((pts[i], gap)); got += 1
            d = n[i] + rng.normal(0, 0.25, 3) + np.array((0, 0.05, 0.15))
            d /= np.linalg.norm(d)
            r, ln = rng.uniform(*rr), rng.uniform(*ll)
            prism(m, mats, pts[i] - origin - d * r * 0.8, d, r, ln * 0.72, ln * 0.28, rng)
    return m


def ridge_crystals(s, mats, origin, outline):
    """The crest of crystal down the back, set into the skin (Torso space)."""
    from opalbuster_head import cluster
    spots = []
    for a, d, r, ln in RIDGE:
        ray = (0, -1, 0) if a[1] > 3 else (0, 0, 1)
        p, _ = s.hit(a, ray)
        if p is not None:
            spots.append((p - origin - np.array(d) / np.linalg.norm(d) * r * 0.6, d, r, ln))
    m = Mesh('BackShard', outline)
    cluster(m, mats, spots, 23)
    return m

