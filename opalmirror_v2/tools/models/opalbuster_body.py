"""The Opalbuster's sculpted body: a golem of living geode, one skin that bends from the neck to the toes (the head is
`opalbuster_face`).

Drayton, Dec 24 2026: "i really still don't love the overall design. compared to others in the game, it looks very mediocre. do
a visual rework and i'll give you full creative freedom ... while retaining the amethyst golem style theme". The one before
was a brown brute with a beast's skull, rubble and crystals stuck on: four ideas, and from the side a man in a suit. This one
is a single idea: black violet boulders round a core of glowing crystal. The light shows wherever two boulders part (every
joint, `seams`), and where he has been broken open he is a geode (`GEODES`): bands of agate round a hollow of amethyst,
the biggest over his heart.

Everything is a signed-distance part in model metres (x to the model's left, y up, z forward) on a voxel grid
(`sculpt_kit`). `core` is what is under the stone, `BOULDERS` lie on it with gaps between. Each part belongs to a bone.
"""
import math

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

import amethyst_kit
import sculpt_kit
from opalbuster_head import cluster, rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen, weights

BONES = ['Hips', 'Torso', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL', 'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL']


def core(s):
    """What is under the stone: his glowing crystal flesh, thinner than the boulders, seen only between them."""
    s.blob('Hips', (-0.1, 1.55, -0.03), (0.36, 0.22, 0.28), rotz(-6))
    s.limb('Torso', [(-0.08, 1.62, 0.0, 0.26), (0.02, 1.9, 0.02, 0.32)], 0.1)
    s.blob('Torso', (0.22, 2.16, 0.02), (0.56, 0.4, 0.42), rotz(-20), 0.1)
    s.blob('Torso', (0.34, 2.5, -0.14), (0.52, 0.34, 0.44), rotx(-18), 0.12)
    s.limb('Torso', [(0.42, 2.42, 0.02, 0.29), (0.48, 2.28, 0.28, 0.26), (0.495, 2.17, 0.46, 0.23)], 0.08)      # the neck
    s.limb('ShoulderR', [(-0.24, 2.46, 0.14, 0.26), (-0.48, 2.24, 0.22, 0.22), (-0.76, 1.9, 0.33, 0.17)])
    s.limb('ShoulderL', [(0.9, 2.4, 0.16, 0.27), (0.99, 2.1, 0.24, 0.22), (1.01, 1.6, 0.33, 0.17)])
    s.limb('ForeR', [(-0.77, 1.89, 0.34, 0.17), (-0.95, 1.5, 0.37, 0.24), (-1.1, 0.85, 0.42, 0.27)])
    s.limb('ForeL', [(1.01, 1.6, 0.34, 0.17), (1.11, 1.3, 0.37, 0.24), (1.24, 0.82, 0.42, 0.27)])
    s.limb('LegR', [(-0.34, 1.5, 0.0, 0.27), (-0.5, 1.06, 0.1, 0.19)])
    s.limb('LegL', [(0.13, 1.5, 0.0, 0.27), (0.55, 0.98, 0.1, 0.19)])
    s.limb('ShinR', [(-0.52, 1.01, 0.1, 0.18), (-0.5, 0.3, 0.02, 0.17)])
    s.limb('ShinL', [(0.585, 0.92, 0.1, 0.18), (0.4, 0.3, 0.02, 0.17)])
    s.limb('FootR', [(-0.5, 0.28, 0.0, 0.16), (-0.51, 0.14, 0.16, 0.14)])
    s.limb('FootL', [(0.4, 0.28, 0.0, 0.16), (0.46, 0.14, 0.15, 0.14)])


# bone, centre, half sizes, turn in degrees (x, y, z). The big ones carry the silhouette, and no two are the same size
BOULDERS = [
    # ---- trunk: a pelvis block, a waist of two broken courses, a chest in two halves, a hump far behind the head
    ('Hips', (-0.12, 1.47, 0.03), (0.37, 0.24, 0.32), (4, 0, -8)),
    ('Torso', (-0.05, 1.82, 0.08), (0.36, 0.11, 0.3), (0, 10, -8)), ('Torso', (-0.05, 1.79, -0.2), (0.3, 0.14, 0.17), (10, 0, -4)),
    ('Torso', (0.6, 2.05, 0.16), (0.32, 0.32, 0.29), (-8, 16, -22)),
    ('Torso', (0.3, 2.6, -0.36), (0.5, 0.36, 0.5), (-26, 0, 6)),                        # the hump
    ('Torso', (0.0, 2.3, -0.48), (0.36, 0.42, 0.26), (-16, -16, 24)), ('Torso', (0.68, 2.28, -0.46), (0.34, 0.42, 0.26), (-16, 18, -16)),
    ('Torso', (0.38, 2.74, 0.08), (0.42, 0.13, 0.2), (-16, 0, 0)),                        # the yoke over his neck
    # ---- arms: a shoulder like a millstone, an elbow of light, forearms that grow into the fists
    ('ShoulderL', (1.06, 2.42, 0.1), (0.4, 0.44, 0.44), (0, 10, -26)), ('ShoulderL', (1.08, 1.95, 0.27), (0.2, 0.22, 0.24), (0, 14, 4)),
    ('ShoulderR', (-0.7, 2.06, 0.28), (0.21, 0.2, 0.24), (0, 0, -34)),
    ('ForeR', (-0.97, 1.42, 0.38), (0.32, 0.32, 0.31), (6, 16, -14)), ('ForeR', (-1.13, 0.79, 0.42), (0.4, 0.33, 0.41), (0, -14, -4)),
    ('ForeL', (1.12, 1.24, 0.38), (0.31, 0.27, 0.3), (-4, -14, 10)), ('ForeL', (1.27, 0.7, 0.42), (0.41, 0.3, 0.4), (0, 12, 4)),
    # ---- legs: short pillars, wider at the floor
    ('LegR', (-0.47, 1.32, 0.08), (0.25, 0.27, 0.28), (0, 0, -16)), ('LegL', (0.36, 1.28, 0.08), (0.26, 0.28, 0.28), (0, 0, 34)),
    ('ShinR', (-0.5, 0.65, 0.05), (0.22, 0.34, 0.26), (-3, 14, 0)), ('ShinL', (0.5, 0.6, 0.05), (0.23, 0.32, 0.26), (-3, -12, -12)),
    ('FootR', (-0.52, 0.15, 0.04), (0.29, 0.16, 0.29), (0, -8, 0)), ('FootL', (0.44, 0.15, 0.04), (0.29, 0.16, 0.29), (0, 16, 0)),
    ('FootR', (-0.68, 0.11, 0.37), (0.13, 0.11, 0.17), (0, -16, 0)), ('FootR', (-0.4, 0.12, 0.41), (0.15, 0.12, 0.18), (0, 4, 0)),
    ('FootL', (0.36, 0.12, 0.42), (0.15, 0.12, 0.18), (0, 4, 0)), ('FootL', (0.65, 0.11, 0.34), (0.13, 0.11, 0.17), (0, 26, 0)),
    # ---- his right shoulder: a low broken stump that crystal bursts out of. Drayton, Dec 24 2026, on the open geode it was:
    # "i hate the face and shoulder"; he picked this one. Last in the list, because a boulder's place in it seeds its shape
    ('ShoulderR', (-0.5, 2.36, 0.06), (0.36, 0.33, 0.42), (6, -14, 34)), ('ShoulderR', (-0.8, 2.26, 0.12), (0.2, 0.2, 0.3), (0, -20, 60)),
    ('ShoulderR', (-0.44, 2.6, -0.16), (0.24, 0.2, 0.26), (-20, 0, 20)),
]
# Broken open: bone, the boulder's centre, half sizes, turn, the way the break faces, the break this far out from the centre
# (of the half size that way), the hollow's half sizes (across, up, deep)
GEODES = [
    ('Torso', (-0.05, 2.17, 0.14), (0.44, 0.38, 0.36), (-6, -10, -14), (-0.24, -0.04, 1.0), 0.72, (0.21, 0.25, 0.26)),           # his heart
]


def _turn(a):
    return roty(a[1]) @ rotx(a[0]) @ rotz(a[2])


def boulder(s, bone, c, half, turn, seed, k=0.006):
    """A block with broken corners: six faces and ten bevels, none of them square to another."""
    rng = np.random.default_rng(900 + seed)
    c, r, R = np.asarray(c, float), np.asarray(half, float), _turn(turn)
    m = np.linalg.norm(r) + 0.05
    sl, P = s.box(c - m, c + m)
    q = ((P - c) @ R) / r
    faces = np.concatenate([np.eye(3), -np.eye(3)]) + rng.normal(0, 0.1, (6, 3))
    N = [(n / np.linalg.norm(n), rng.uniform(0.92, 1.02)) for n in faces]
    corners = np.array([(x, y, z) for x in (-1, 1) for y in (-1, 1) for z in (-1, 1)], float)
    edges = np.array([(1, 1, 0), (1, -1, 0), (-1, 1, 0), (-1, -1, 0), (0, 1, 1), (0, -1, 1), (0, 1, -1), (1, 0, 1), (-1, 0, 1)], float)
    for n in np.concatenate([corners, edges[rng.permutation(len(edges))[:6]]]) + rng.normal(0, 0.22, (14, 3)):
        N.append((n / np.linalg.norm(n), rng.uniform(1.08, 1.3)))
    d = np.min([off - q @ n for n, off in N], 0) * r.min()
    d = d.astype(np.float32)
    s.plate[sl] = np.where((d > s.acc[sl]) & (d > -0.04), 20 + seed * 5 % 200, s.plate[sl])
    if hasattr(s, 'stone'):
        s.stone[bone][sl] = np.maximum(s.stone[bone][sl], d)
    s._put(bone, sl, d, k)


def geode(s, spec, seed):
    bone, c, half, turn, face, out, hollow = spec
    boulder(s, bone, c, half, turn, seed)
    c, z = np.asarray(c, float), np.asarray(face, float) / np.linalg.norm(face)
    x = np.cross((0, 1, 0), z); x /= np.linalg.norm(x)
    y = np.cross(z, x)
    at = c + z * out * float(np.linalg.norm(np.asarray(half) * z))
    m = max(half) * 1.4
    sl, P = s.box(c - m, c + m)
    q = P - at
    h = q @ z
    wob = 0.02 * sculpt_kit._smooth_noise(P.reshape(-1, 3), 0.16, 90 + seed).reshape(h.shape)
    side = np.linalg.norm(np.stack([q @ x / hollow[0], q @ y / hollow[1], h / hollow[2]], -1), axis=-1)
    dig = (1 - side) * min(hollow)
    near = np.linalg.norm(P - c, axis=-1) < max(half) * 1.7
    for g in [s.acc] + [s.bone[b] for b in s.bone] + [s.stone[bone]]:                       # broken off flat, then hollowed
        a = g[sl]
        g[sl] = np.where(near, np.minimum(np.minimum(a, -h + wob), -dig), a)
    s.geodes.append((at, x, y, z, np.asarray(hollow, float), bone))


GAP = 0.028                     # metres between two bones' boulders, so nothing tears when they move: the core shows there
NEIGHBOURS = [('Hips', 'Torso'), ('Torso', 'ShoulderR'), ('Torso', 'ShoulderL'), ('ShoulderR', 'ForeR'), ('ShoulderL', 'ForeL'), ('Hips', 'LegR'),
              ('Hips', 'LegL'), ('LegR', 'ShinR'), ('LegL', 'ShinL'), ('ShinR', 'FootR'), ('ShinL', 'FootL')]


def part(s, under):
    """Opens the gaps: down to the core (`under`) between bones that join, right through between those that don't."""
    s.gap = np.zeros(s.n, bool)                             # the stone's faces in the joints: seen only when he bends
    for i, a in enumerate(BONES):
        for b in BONES[i + 1:]:
            join = (a, b) in NEIGHBOURS or (b, a) in NEIGHBOURS
            fa, fb = (s.stone if join else s.bone)[a], (s.stone if join else s.bone)[b]
            on = np.minimum(fa, fb) > -GAP
            if join:
                s.gap |= (np.minimum(fa, fb) > -0.1) & (np.maximum(fa, fb) > -1.5 * s.vox)
            if not on.any():
                continue
            floor = under[on] if join else np.minimum(under[on], -0.02)
            cut = np.maximum(np.abs(fa[on] - fb[on]) - GAP, floor)
            hit = cut < s.acc[on]
            s.acc[on] = np.minimum(s.acc[on], cut)
            pl = s.plate[on]
            pl[hit & (cut <= under[on] + 1e-4)] = 0
            s.plate[on] = pl


STONE_CELL = 0.62               # metres across a facet of its stone: great cleaved faces, a crack or two each
GRAIN = (0.45, 0.0)             # the stone's chips, faint; no pebbled hide on the core
CREASE = 0.8                    # cosine of the turn past which two faces of stone keep a hard edge
FOLDS = []


def sculpt(level=3):
    """level 1: the core, 2: with the boulders, 3: with the relief."""
    s = Sculpt(bones=BONES)
    s.stone_cell = STONE_CELL
    s.grain, s.geodes = GRAIN, []
    core(s)
    under, s.stone = s.acc.copy(), {b: np.full(s.n, -0.3, np.float32) for b in BONES}
    if level >= 2:
        for i, b in enumerate(BOULDERS):
            boulder(s, *b, seed=i)
        for i, g in enumerate(GEODES):
            geode(s, g, 60 + i)
        part(s, under)
    if level >= 3:
        roughen(s, FOLDS, amount=0.45)
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.002)[None, :, None].astype(np.float32))            # the soles are flat
    return s


# ===================================================================== the mesh and its paint
TRIS = 26000
DENSITY = 72                    # texels a metre
CORE = [(9, 4, 16), (18, 8, 30), (33, 14, 50), (54, 22, 74), (82, 32, 100), (116, 46, 126), (150, 66, 150), (184, 92, 172)]
STONE = [(5, 4, 9), (9, 7, 16), (15, 12, 25), (23, 18, 37), (33, 27, 52), (47, 39, 70), (66, 55, 94), (92, 78, 124)]
EDGE = [(12, 9, 20), (21, 16, 33), (34, 27, 52), (52, 43, 76), (76, 64, 106), (106, 92, 140), (138, 122, 172)]             # worn corners
HORN = [(34, 24, 44), (58, 44, 72), (88, 70, 104), (124, 102, 142), (160, 138, 178)]
GUM = [(24, 6, 30), (62, 16, 62), (118, 34, 100), (188, 70, 146), (255, 150, 206)]
# the agate round a hollow, from its lip outward: (metres wide, colours dark to light)
AGATE = [(0.018, 'aga_w'), (0.026, 'aga_l'), (0.014, 'aga_w'), (0.03, 'aga_v'), (0.016, 'aga_l'), (0.02, 'aga_d'), (0.012, 'aga_l')]
RAMPS = dict(skin=CORE, stone=STONE, rock=EDGE, horn=HORN, gum=GUM,
             aga_w=[(112, 96, 132), (160, 142, 180), (206, 190, 220), (240, 228, 246)], aga_l=[(84, 58, 112), (124, 90, 156), (164, 128, 196), (200, 168, 226)],
             aga_v=[(48, 24, 78), (74, 40, 112), (104, 62, 150), (136, 90, 184)], aga_d=[(22, 12, 38), (34, 20, 56), (50, 32, 78), (68, 46, 100)],
             druse=[(60, 18, 78), (104, 34, 112), (164, 60, 150), (222, 104, 186), (255, 176, 222)])


def on_stone(s, p):
    """Which of the points `p` are on a boulder."""
    i = np.clip(np.round((p - s.lo) / s.vox).astype(int), 0, s.n - 1)
    return s.plate[i[:, 0], i[:, 1], i[:, 2]] > 0


def in_geode(s, p, n):
    """For each point: metres out from the lip of the hollow along the break (-1: neither), and how deep in a hollow (0..1)."""
    band, deep = np.full(len(p), -1.0), np.zeros(len(p))
    for at, x, y, z, r, _ in s.geodes:
        q = p - at
        h = q @ z
        a, b = q @ x, q @ y
        e = np.hypot(a / r[0], b / r[1])
        out = (e - 1) * r[:2].mean() + 0.012 * sculpt_kit._smooth_noise(p, 0.1, 95)
        band = np.where((np.abs(h) < 0.05) & (n @ z > 0.55) & (out > -0.02) & (out < 0.3), np.maximum(out, 0), band)
        deep = np.where((h < 0.0) & (e < 1.12) & (n @ z < 0.97) & (h > -r[2] * 1.15) & (out < 0.012), np.clip(-h / r[2], 0.05, 1), deep)
    return band, deep


def zones(s):
    """What each point of the skin is painted as, later entries over earlier: stone, its worn corners, agate, the hollow."""
    noise = sculpt_kit._smooth_noise
    sharp = s.acc - ndimage.gaussian_filter(s.acc, 2.2)                                    # < 0 along an edge that stands out

    def fn(p, n):
        stone = on_stone(s, p - n * 0.6 * s.vox)
        worn = s.sample(sharp, p) + 0.0012 * noise(p, 0.12, 41) > 0.0075
        out = [('stone', stone), ('rock', stone & worn)]
        band, deep = in_geode(s, p, n)
        at = 0.0
        for w, name in AGATE:
            out.append((name, stone & (band >= at) & (band < at + w)))
            at += w
        out.append(('druse', deep > 0))
        return out
    return fn


SEAM = [(40, 12, 58), (96, 26, 100), (176, 52, 142), (228, 84, 166), (246, 128, 196)]     # the light between the stones, outermost first
SEAM_AT, SEAM_GLOW = (0.16, 0.36, 0.56, 0.76, 0.93), (0.3, 0.42, 0.55, 0.62, 0.66)


def seams(m, s):
    """The light in him: strongest where two boulders nearly meet over the core, and in the hollows."""
    mat = next(iter(m.groups))
    has = ~np.isnan(m.where[..., 0])
    p = m.where[has].astype(float)
    n = s.normal(p, 1.9 * s.vox)
    stone = on_stone(s, p - n * 0.6 * s.vox)
    walled = s.sample(ndimage.gaussian_filter((s.acc > 0).astype(np.float32), 4.0), p + n * 2.5 * s.vox)
    noise = sculpt_kit._smooth_noise
    near = s.sample(ndimage.distance_transform_edt(~((s.plate > 0) & (s.acc > 0))).astype(np.float32) * s.vox, p)
    g = 1.5 * np.clip((walled - 0.24) / 0.3, 0, 1) - 0.4 * np.clip(near / 0.12, 0, 1) + 0.16 * noise(p, 0.16, 7) + 0.1 * noise(p, 0.045, 8)
    vein = np.abs(noise(p, 0.26, 9)) < 0.11
    g = np.maximum(g, np.where(vein, 0.62, 0))
    g[stone] = 0
    _, deep = in_geode(s, p, n)
    g = np.where(deep > 0, 0.3 + 0.62 * deep + 0.16 * noise(p, 0.05, 12), g)
    gap = getattr(s, 'gap', None)                 # (his head has none)
    at = noise(p, 0.42, 21)
    steep = np.sqrt(sum(((noise(p + np.eye(3)[i] * 0.01, 0.42, 21) - at) / 0.01) ** 2 for i in range(3))) + 1e-6
    crack = (gap is not None) & stone & (np.abs(at) / steep < 0.011) & (noise(p, 0.6, 22) > 0.55)            # a few cracks right through a boulder, as wide all along; none in his face
    g = np.where(crack, 0.7, g)
    g += np.random.default_rng(3).normal(0, 0.04, len(p)) * (g > 0.05)
    joint = stone & (s.sample(ndimage.distance_transform_edt(~gap).astype(np.float32), p) < 1.3) if gap is not None else np.zeros(len(p), bool)
    ember = np.clip((walled - 0.36) / 0.14, 0, 1) * (0.5 + 0.24 * noise(p, 0.09, 23))                     # a joint's inner faces glow like embers
    g = np.where(joint, np.maximum(g, ember), g)
    level = np.digitize(g, SEAM_AT)
    col, c = np.asarray(mat.tex.convert('RGB')).astype(float), None
    glow = np.zeros_like(col)
    c, e = col[has], np.zeros((len(p), 3))
    for k, (tone, shine) in enumerate(zip(SEAM, SEAM_GLOW), 1):
        on = level == k
        c[on] = tone
        e[on] = np.array(tone) * shine
    col[has], glow[has] = c, e
    ix = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)
    img = lambda a: Image.fromarray(np.clip(a, 0, 255)[ix[0], ix[1]].astype(np.uint8))
    mat.tex, mat.emissive, mat.emissive_img = img(col), (1.0, 1.0, 1.0), img(glow)


def body(order, outline):
    """(the skinned body's Mesh, the sculpt, {bone: the points that follow it}). `order`: the skin's joint names."""
    s = sculpt()
    m, v, f = finish(s, 'Body', TRIS, DENSITY, outline, ramps=RAMPS, folds=FOLDS, zones=zones(s))
    m.crease = CREASE
    seams(m, s)
    J, W, full = weights(s, v, f, order, soft=0.012, kin=NEIGHBOURS)                       # (stone doesn't bend: only the core between does)
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        return J[i], W[i]
    m.binder = binder
    lead = np.asarray(BONES)[full.argmax(1)]
    return m, s, {b: v[lead == b] for b in BONES}


# ===================================================================== crystals
# Each one stands where a ray from outside meets the skin: (direction out of the body, radius, length). A few great points and
# lesser ones at their feet, all thrown one way, so each cluster has a shape of its own in silhouette.
FIST = {'R': (-1.13, 0.75, 0.43), 'L': (1.27, 0.68, 0.43)}
CLUB = [  # x: away from the body. One great blade and a few long ones
    ((0.62, 0.05, 0.85), 0.16, 0.66), ((0.0, -0.15, 1.0), 0.12, 0.5), ((1.0, 0.35, 0.05), 0.14, 0.62),
    ((-0.5, 0.05, 0.85), 0.085, 0.42), ((0.45, -0.5, 0.7), 0.075, 0.28), ((0.95, -0.3, -0.35), 0.08, 0.3), ((0.3, 0.75, 0.6), 0.065, 0.42)]
SHOULDER = {'L': [((0.5, 1, -0.35), 0.17, 0.8), ((1.15, 0.8, -0.15), 0.12, 0.55), ((0.0, 1.0, -0.75), 0.11, 0.55), ((0.95, 0.7, 0.55), 0.07, 0.36)],
            'R': [((0.9, 1.0, 0.1), 0.2, 1.0), ((0.25, 1.0, -0.15), 0.17, 0.78), ((1.2, 0.45, 0.35), 0.15, 0.72), ((0.5, 0.75, 0.8), 0.12, 0.5),
                  ((1.1, 0.7, -0.6), 0.12, 0.6), ((-0.3, 1.0, 0.45), 0.09, 0.38), ((1.0, 0.05, 0.75), 0.08, 0.36)]}
SHOULDER_AT = {'R': (-0.56, 2.5, 0.02), 'L': (1.05, 2.48, 0.05)}
RIDGE = [  # where a ray meets the back, which way the crystal points, radius, length: a swept-back crest that dwindles down the spine.
    # On all fours it is what stands highest: any longer and it goes well through the 3.75 m ceilings of the corridors
    ((0.42, 3.3, -0.34), (0.1, 1, -0.7), 0.18, 0.56), ((0.66, 3.3, -0.24), (0.6, 1, -0.6), 0.13, 0.42),
    ((0.16, 3.3, -0.36), (-0.5, 1, -0.75), 0.135, 0.44), ((0.3, 2.45, -2), (0.05, 0.75, -1), 0.13, 0.52),
    ((0.2, 2.1, -2), (0.05, 0.5, -1), 0.1, 0.38), ((-0.06, 1.78, -2), (0.0, 0.35, -1), 0.07, 0.26)]
STUB = 0.35                     # metres of a crystal on the body that hold it off the floor when it falls on them
SOAK = 0.06                     # metres the crystals' light reaches into the stone
SOAK_TONES, SOAK_SHINES = SEAM[:4], SEAM_GLOW[:4]


def _stand(m, mats, s, bone, origin, start, d, r, ln, seed, roots):
    """A crystal on the skin of `bone`, where the ray back along `d` from `start` meets it. Its foot, or None."""
    d = np.array(d, float) / np.linalg.norm(d)
    p, _ = s.hit(np.asarray(start) + d, -d, 1.6, bone)
    if p is not None:
        roots.append((p, r))
        amethyst_kit.point(m, mats['quartz'], p - origin - d * r * 0.7, d, r, ln, seed)
    return p


def club_crystals(s, mats, side, origin, outline, rng, roots):
    """A fist of crystal: great points fanned over the knuckles, lesser ones filling in at their feet."""
    sd = -1 if side == 'R' else 1
    m = _mesh('ClubCrystals' + side, outline)
    for i, (d, r, ln) in enumerate(CLUB):
        d = np.array(d) * (sd, 1, 1) / np.linalg.norm(d)
        p = _stand(m, mats, s, 'Fore' + side, origin, FIST[side], d, r, ln, 200 + i + 30 * (sd > 0), roots)
        if p is None:
            continue
        for k in range(3):
            d2 = d + rng.normal(0, 0.42, 3)
            d2 /= np.linalg.norm(d2)
            aside = np.cross(d, rng.normal(0, 1, 3))
            q = p + aside / np.linalg.norm(aside) * r * 0.8 - d * r * 0.5
            amethyst_kit.point(m, mats['quartz'], q - origin - d2 * r * 0.4, d2, r * rng.uniform(0.35, 0.5), ln * rng.uniform(0.32, 0.5),
                               260 + 5 * i + k)
    return m


def _mesh(name, outline):
    from glb_kit import Mesh
    return Mesh(name, outline)


def hollow_crystals(m, s, mats, k, origin, n=26):
    """The points lining a geode's hollow, all leaning to its middle."""
    at, x, y, z, r, bone = s.geodes[k]
    rng = np.random.default_rng(70 + k)
    for i in range(n):
        t = (i + 0.5) / n
        a = i * 2.39996
        rad = math.sqrt(t) * 0.97
        dep = math.sqrt(max(1 - rad * rad, 0.0))
        p = at + x * r[0] * rad * math.cos(a) + y * r[1] * rad * math.sin(a) - z * r[2] * dep
        d = (at + z * 0.12 - p) + rng.normal(0, 0.05, 3)
        d /= np.linalg.norm(d)
        size = rng.uniform(0.02, 0.05) * (1.25 if rad > 0.8 else 1.0)
        amethyst_kit.point(m, mats['quartz'], p - origin - d * size, d, size, size * rng.uniform(2.4, 4.6), 500 + 40 * k + i)


def shoulder_crystals(s, mats, side, origin, outline, roots):
    """The left carries a cluster swept back; out of the broken right one bursts a greater. On the shoulder's own bone: on the trunk it
    floated when the arm rose."""
    sd = -1 if side == 'R' else 1
    m = _mesh('ShoulderCrystals' + side, outline)
    stub = []
    for k, (d, r, ln) in enumerate(SHOULDER[side]):
        d = np.array(d) * (sd, 1, 1)
        p = _stand(m, mats, s, 'Shoulder' + side, origin, np.array(SHOULDER_AT[side]) + (0, 0, 0.1 * (k % 2)), d, r, ln,
                   330 + 7 * k + sd, roots)
        if p is not None:
            stub.append(p - origin + d / np.linalg.norm(d) * min(ln, STUB))
    m.stub = np.array(stub)
    return m


def ridge_crystals(s, mats, origin, outline, roots):
    """The crest of crystal down the back, and the points in the hollow over his heart (Torso space)."""
    spots = []
    for a, d, r, ln in RIDGE:
        p, _ = s.hit(a, (0, -1, 0) if a[1] > 3 else (0, 0, 1))
        if p is not None:
            roots.append((p, r))
            spots.append((p - origin - np.array(d) / np.linalg.norm(d) * r * 0.6, d, r, ln))
    m = _mesh('BackShard', outline)
    cluster(m, mats, spots, 23)
    hollow_crystals(m, s, mats, 0, origin)
    m.stub = np.array([b + np.array(d) / np.linalg.norm(d) * min(ln, STUB) for b, d, _, ln in spots])
    return m
