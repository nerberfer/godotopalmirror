"""Opalbuster in 3D (Amethyst, floors 5-6), built from the sprite's own art (frame 0 of `assets/sprites/opalbuster.png`).

    python3 tools/models/opalbuster_rig.py [out_dir] [--check]     (needs numpy, Pillow, scipy and scikit-image)

Writes opalbuster.glb (default: assets/models/enemies/).

Drayton, Dec 20 2026: the first 3D version (faceted lumps and crystal prisms in the sprite's palette) didn't look
like the drawing; "redesign this to match the original art that was underlying it". So, like the toad and the
puffer, the model is the drawing itself given depth, at the sprite's size and place (0.0225 m a pixel, feet on the
floor): a hunched brute leaning to its left, a small skull sunk between huge lavender shoulder plates under a crown
of pink crystal, long arms whose forearms are clubs of crystal rubble, and bowed legs on heavy feet.

Each part of the drawing (head, jaw, each shoulder and upper arm, each crystal forearm, pelvis, thighs, shins,
feet, and the trunk behind them) is cut out by a polygon in sprite pixels and blown up like a balloon inside its
outline, in a grid of cubes one pixel wide, at a depth chosen for it (the trunk hunches forward, the head juts out
in front of it, the crystal clubs hang forward of the shoulders, the feet reach forward). Each solid is smoothed and
skinned over (marching cubes) and the drawing is projected onto it from the front, so from the front it is the
sprite. Its back takes the same pixels (the face painted out), and its sides are painted from the drawing's own
edge on that side, row by row, so the plates and crystals run round it. The drawing's black outline is taken off;
the game draws its own 1-pixel outline (`Outline.apply`). The pink crystal pixels glow faintly (and flare with the
telegraph glow).

It is rigid parts on a hierarchy (stone doesn't bend):
    Hips                    pelvis; carries the legs and the trunk
      Torso                 the trunk and the hump of its back; BackShard, a crystal on the hump behind its left
                            shoulder that it breaks off to throw
        Head > Jaw          skull under the crystal crown; the jaw drops to roar
        ShoulderR > ForeR   (R = its right, -X, on the viewer's left) shoulder plate and upper arm; the crystal club
        ShoulderL > ForeL   ForeL also carries HeldShard, the broken-off crystal (scaled to nothing until it is held)
      LegR > ShinR > FootR, LegL > ShinL > FootL        (feet are planted by a small two-bone solve)

The model faces +Z with its origin on the floor. Clips (game anims in brackets): idle [walk while standing], walk,
slam [slam], charge_windup [charge_windup], charge [charge], throw [throw], stunned [stunned], leap_windup and
leap_air [the leap's charge_windup and charge], land [land], die, die_heavy.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, quat, quat_mul, trs_matrix, write_glb

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'opalbuster.png')
FRAMES = 23
M_PER_PX = 0.0225             # the sprite's pixel_size in the scene: the model is the size the sprite was
GROUND = 184.0                # sprite row the feet stand on (the bottom edge of the last row)
CX = 115.0                    # sprite x at the model's x = 0 (between the feet)
OUTLINE = 0.02                # baked hull outline, metres (the game replaces it with its own)
Z_LO, Z_HI = -64, 56          # depth of the cube grid, in sprite pixels (+ toward the viewer)
CELL = 2                      # the skin is wrapped at this many pixels a cell
STEEP = 0.38                  # faces turned further than this from the viewer or from behind take the side paint
SIDE_BAND = 9                 # the sides are painted from this many pixels of the drawing in from its edge
GLOW = 0.5                    # how strongly the pink crystal glows (x its own colour)
GLOW_AWAY = 0.25              # on the sides and back, which carry more crystal pixels than the drawing shows
TAU = 2 * math.pi

# ---- the parts, as polygons in sprite pixels (x right, y down). Earlier parts take the pixels they share.
POLYS = {
    'ForeR': [(52, 100), (62, 94), (74, 92), (84, 96), (86, 104), (82, 120), (80, 140), (72, 150),
              (60, 160), (52, 160), (54, 140), (52, 120)],
    'ForeL': [(148, 114), (156, 110), (166, 110), (172, 122), (178, 140), (186, 150), (195, 152), (202, 158),
              (200, 164), (180, 163), (162, 160), (152, 150), (150, 130)],
    'FootR': [(78, 168), (106, 168), (110, 184), (78, 184)],
    'FootL': [(114, 168), (144, 168), (152, 177), (152, 184), (114, 184)],
    'ShinR': [(82, 138), (104, 138), (103, 170), (84, 170)],
    'ShinL': [(130, 140), (149, 140), (146, 152), (141, 172), (118, 172), (122, 150), (120, 146)],
    'LegR': [(82, 112), (104, 112), (105, 124), (103, 140), (82, 140), (80, 124)],
    'LegL': [(114, 112), (140, 112), (150, 132), (149, 146), (136, 148), (122, 148), (116, 134)],
    'ShoulderR': [(80, 82), (86, 70), (100, 64), (112, 62), (124, 63), (126, 72), (118, 80), (108, 86), (98, 96),
                  (90, 104), (84, 108), (76, 104), (76, 94)],
    'ShoulderL': [(146, 70), (152, 66), (162, 68), (168, 78), (168, 96), (167, 110), (164, 118), (156, 118),
                  (151, 104), (147, 90)],
    'Jaw': [(127, 87), (147, 85), (148, 92), (142, 99), (130, 99), (125, 93)],
    'Head': [(123, 60), (130, 53), (143, 52), (152, 60), (152, 70), (149, 78), (148, 92), (141, 98), (131, 97),
             (126, 88), (124, 76)],
    'Hips': [(94, 104), (150, 100), (152, 112), (140, 118), (120, 122), (102, 121), (86, 120), (84, 110)],
}
# the trunk carries on behind the head and the shoulders
TORSO_HULL = [(86, 82), (96, 68), (112, 59), (124, 55), (146, 58), (158, 72), (160, 98), (152, 110), (120, 114), (98, 112),
              (88, 100)]
# the crystal it breaks off to throw: cut from the drawing's own crystal club (the left club's pointed end)
SHARD_POLY = [(174, 140), (186, 148), (198, 156), (196, 162), (178, 160), (170, 152)]

# ---- the joints, in sprite pixels (x, y, z)
J = {
    'Hips': (118, 112, 0), 'Torso': (118, 106, -2),
    'Head': (137, 86, 20), 'Jaw': (137, 88, 26),
    'ShoulderR': (106, 72, 10), 'ForeR': (81, 100, 15),
    'ShoulderL': (156, 76, 10), 'ForeL': (160, 114, 15),
    'LegR': (95, 114, 0), 'ShinR': (92, 139, 5), 'FootR': (93, 171, 0),
    'LegL': (124, 114, 0), 'ShinL': (141, 143, 5), 'FootL': (132, 171, 0),
    'BackShard': (140, 74, -4), 'HeldShard': (170, 132, 26),
}
PARENT = {'Hips': None, 'Torso': 'Hips', 'Head': 'Torso', 'Jaw': 'Head', 'ShoulderR': 'Torso', 'ForeR': 'ShoulderR',
          'ShoulderL': 'Torso', 'ForeL': 'ShoulderL', 'BackShard': 'Torso', 'HeldShard': 'ForeL',
          'LegR': 'Hips', 'ShinR': 'LegR', 'FootR': 'ShinR', 'LegL': 'Hips', 'ShinL': 'LegL', 'FootL': 'ShinL'}


def px(p):
    """Sprite pixels (x, y, z) -> model metres."""
    return np.array([(p[0] - CX) * M_PER_PX, (GROUND - p[1]) * M_PER_PX, p[2] * M_PER_PX])


def sstep(x, a, b):
    x = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


# ===================================================================== image helpers
def poly_mask(poly, w, h):
    im = Image.new('L', (w, h), 0)
    ImageDraw.Draw(im).polygon([(x + 0.5, y + 0.5) for x, y in poly], fill=255)
    return np.asarray(im) > 0


def balloon(mask, radius):
    """Height (px) of a rounded bulge over the mask: 0 at its edge, `radius` once that far inside."""
    d = np.minimum(np.maximum(ndimage.distance_transform_edt(mask) - 0.5, 0), radius) / radius
    return radius * np.sqrt(np.clip(1 - (1 - d) ** 2, 0, 1))


def spread(rgb, known):
    """Fill the unknown pixels from the nearest known ones."""
    idx = ndimage.distance_transform_edt(~known, return_distances=False, return_indices=True)
    return rgb[idx[0], idx[1]]


def blur(a, n=2):
    return ndimage.gaussian_filter(a.astype(np.float32), 0.7 * math.sqrt(n), mode='nearest')


def no_specks(mask, least=30):
    lab, n = ndimage.label(mask)
    if n <= 1:
        return mask
    sizes = ndimage.sum(mask, lab, range(1, n + 1))
    return np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s >= least])


def solid_of(mask, front, back, z0):
    """The cubes of a part: at each of its pixels, from `back` px behind z0 to `front` px in front of it."""
    zc = (np.arange(Z_LO, Z_HI) + 0.5)[None, None, :]
    shape = mask.shape
    f = (np.zeros(shape) + z0 + front)[..., None]
    b = (np.zeros(shape) + z0 - back)[..., None]
    return mask[..., None] & (zc < f) & (zc > b)


def skin_of(cubes, soften=0.85):
    """Smooth a solid and wrap it: vertices (n,3) in sprite pixels (x, y, z) and triangles (m,3), facing out."""
    vol = ndimage.gaussian_filter(np.pad(cubes, 4).astype(np.float32), soften)
    k = CELL
    sy, sx, sz = (n // k * k for n in vol.shape)
    vol = vol[:sy, :sx, :sz].reshape(sy // k, k, sx // k, k, sz // k, k).mean((1, 3, 5))
    v, f, _, _ = measure.marching_cubes(vol, 0.5)
    v = v * k + (k - 1) / 2.0
    v = np.stack([v[:, 1] - 4 + 0.5, v[:, 0] - 4 + 0.5, v[:, 2] - 4 + Z_LO + 0.5], 1)
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    if np.einsum('ij,ij->i', a, np.cross(b, c)).sum() > 0:       # px space is left-handed (y down): face out in metres
        f = f[:, ::-1]
    return v, f


def is_crystal(c):
    """The drawing's pink crystal (its plates and flesh are lavender and plum, much bluer)."""
    c = np.asarray(c, float)
    return (c[..., 0] > 1.3 * c[..., 2]) & (c[..., 0] > 100)


# ===================================================================== the Opalbuster
def build():
    sheet = Image.open(SPRITE).convert('RGBA')
    fw = sheet.size[0] // FRAMES
    art = np.asarray(sheet.crop((0, 0, fw, sheet.size[1])))
    h, w = art.shape[:2]
    rgb, solid = art[..., :3], no_specks(art[..., 3] > 127)
    luma = rgb.astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32)
    rows = np.arange(h)[:, None] + np.zeros((1, w))
    cols = np.arange(w)[None, :] + np.zeros((h, 1))

    # ---- who owns which pixel
    own, taken = {}, np.zeros((h, w), bool)
    for k, poly in POLYS.items():
        own[k] = no_specks(poly_mask(poly, w, h) & solid & ~taken, 12)
        taken |= own[k]
    hull = poly_mask(TORSO_HULL, w, h)
    own['Torso'] = no_specks(solid & ~taken & hull)           # (a stray speck outside every part is dropped)
    head_px = own['Head'] | own['Jaw']
    torso_mask = own['Torso'] | (hull & solid)

    # ---- textures. The drawing's black outline is taken off (those pixels take their neighbours' colour); the
    # trunk's hidden part (behind the head and shoulders) is painted from its own visible pixels.
    inner = ndimage.binary_erosion(solid)
    line = solid & ~inner & (luma < 34)
    front = spread(rgb, solid & ~line)
    torso_front = spread(rgb, own['Torso'] & ~line)
    # the back of the head: the face painted out with the plum skin round it (the crown stays)
    face = head_px & (rows > 70)
    skin = solid & ~line & ~head_px & ~is_crystal(rgb) & (luma > 40)
    plain = np.dstack([blur(spread(rgb, skin)[..., c], 6) for c in range(3)])
    pal = np.unique(rgb[skin].reshape(-1, 3), axis=0).astype(np.float32)
    back = front.astype(np.float32)
    back[face] = pal[((plain[face][:, None, :] - pal[None]) ** 2).sum(2).argmin(1)]
    # the jaw opening shows the back of the mouth: dark, with a faint pink glow deep in it
    maw = own['Jaw']
    deep = (balloon(maw, 4.0) / 4.0)[..., None]
    mouth_tex = front.astype(np.float32) * (1 - 0.8 * deep) + np.array([120, 30, 70], np.float32) * 0.5 * deep

    # ---- the sides: for each part, painted from the drawing's own edge on that side, row by row
    depth_n = Z_HI - Z_LO
    hop = np.arange(depth_n) % (2 * SIDE_BAND)
    hop = np.where(hop < SIDE_BAND, hop, 2 * SIDE_BAND - 1 - hop)
    side_cols = []

    def side_strip(mask, tex, sd):
        has = mask.any(1)
        row_of = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)[0]
        img = np.zeros((h, depth_n, 3), np.float32)
        for y in range(h):
            xs = np.nonzero(mask[row_of[y]])[0]
            span = max(xs.max() - xs.min() - 1, 1)
            hh = np.minimum(hop, span)
            cc = (xs.max() - 1 - hh) if sd == 'R' else (xs.min() + 1 + hh)
            img[y] = tex[row_of[y], np.clip(cc, 0, w - 1)]
        side_cols.append(img)
        return len(side_cols) - 1

    to_img = lambda a: Image.fromarray(np.dstack([np.clip(a, 0, 255), np.full(a.shape[:2], 255)]).astype(np.uint8), 'RGBA')

    def mats(name, img, glow=GLOW):
        """A plain material and a glowing one, for the crystal triangles."""
        im = to_img(img)
        return (Material(name, im, rough=0.85),
                Material(name + '_glow', im, rough=0.5, emissive=(glow,) * 3, emissive_tex=True))

    # ---- depth: where each part sits (z0) and how far it bulges in front of and behind that
    relief = blur(luma - blur(luma, 6), 1) / 255.0 * 4.0           # painted plates and crystals, as a little relief
    lean = 16.0 * sstep(rows, 108, 66)                               # the hunch: the upper trunk comes forward
    sw = balloon(torso_mask, 26.0)
    hump = 5.0 * sstep(rows, 56, 70) * (1 - sstep(rows, 92, 112)) * sstep(sw, 0, 14)
    parts = {'Torso': (torso_mask, sw * 0.45 + relief, sw * 0.55 + hump, lean - 2.0, None)}

    def part(k, r, z0, front_extra=0.0, back_extra=0.0, rel=1.0):
        b = balloon(own[k], r)
        parts[k] = (own[k], np.maximum(b + front_extra + relief * rel, 2.0), np.maximum(b + back_extra, 2.0), z0, front)
    part('Head', 12.0, 26.0 + 4 * sstep(rows, 60, 85), rel=1.4)
    part('Jaw', 6.0, 31.0)
    for sd in 'RL':
        part('Shoulder' + sd, 12.0, 15.0 + 2.0 * sstep(rows, 70, 110), rel=1.2)
        part('Fore' + sd, 11.0, 16.0, rel=1.6)
        part('Leg' + sd, 9.0, 1.0 + 4.0 * sstep(rows, 116, 140))
        part('Shin' + sd, 7.0, 5.0 - 5.0 * sstep(rows, 140, 168))
        part('Foot' + sd, 7.0, 4.0, front_extra=9.0 * sstep(rows, 168, 178), back_extra=2.0)
    part('Hips', 13.0, 2.0)
    # the head: the face part is cut back where the jaw sits, so an open jaw shows the dark of the mouth behind it
    hm, hf, hb, hz, _ = parts['Head']
    parts['Head'] = (hm | own['Jaw'], np.where(own['Jaw'], 3.0, hf), np.where(own['Jaw'], 8.0, hb), hz, front)
    shard = no_specks(poly_mask(SHARD_POLY, w, h) & solid)

    # ---- the meshes
    tex_ids = {}
    plain_mats = {'front': mats('ob_art', front), 'torso': mats('ob_trunk', torso_front), 'back': mats('ob_back', back, GLOW_AWAY),
                  'mouth': mats('ob_mouth', mouth_tex)}
    tex_img = {'front': front, 'torso': torso_front, 'back': back, 'mouth': mouth_tex}
    side_id = {}
    for k, (mask, _, _, _, tex) in parts.items():
        tex = back if tex is None else tex                # the trunk's sides: its back's plates, not the dark chest
        for sd in 'RL':
            side_id[(k, sd)] = side_strip(mask, tex, sd)
    side_id[('Shard', 'R')] = side_strip(shard, front, 'R')
    side_id[('Shard', 'L')] = side_strip(shard, front, 'L')
    atlas = np.concatenate(side_cols, 1)
    side_mats = mats('ob_sides', atlas, GLOW_AWAY)
    aw = atlas.shape[1]

    def mesh_of(name, cubes, origin_px, tex_key, back_key, side_key, rot=None, place=None):
        v, f = skin_of(cubes)
        P = np.stack([(v[:, 0] - CX) * M_PER_PX, (GROUND - v[:, 1]) * M_PER_PX, v[:, 2] * M_PER_PX], 1)
        fn = np.cross(P[f[:, 1]] - P[f[:, 0]], P[f[:, 2]] - P[f[:, 0]])     # in metres (px space is left-handed)
        P = P - px(origin_px)
        if rot is not None:
            P = P @ rot.T
        if place is not None:
            P = P + place
        uv = np.stack([v[:, 0] / w, v[:, 1] / h], 1)
        nz = fn[:, 2] / np.maximum(np.linalg.norm(fn, axis=1), 1e-12)
        nx = fn[:, 0]
        m = Mesh(name, OUTLINE, smooth=True)
        for (a, b, c), z, x in zip(f, nz, nx):
            cx_, cy_ = (v[a, 0] + v[b, 0] + v[c, 0]) / 3, (v[a, 1] + v[b, 1] + v[c, 1]) / 3
            if abs(z) >= STEEP:
                key = tex_key if z > 0 else back_key
                img = tex_img[key]
                col = img[int(np.clip(cy_, 0, h - 1)), int(np.clip(cx_, 0, w - 1))]
                mat = plain_mats[key][1 if is_crystal(col) else 0]
                m.tri(mat, P[a], P[b], P[c], uv[a], uv[b], uv[c])
            else:
                sd = 'R' if x < 0 else 'L'                      # px x runs the same way as model x
                off = side_id[(side_key, sd)] * depth_n
                su = lambda i: ((off + v[i, 2] - Z_LO) / aw, v[i, 1] / h)
                cz = (v[a, 2] + v[b, 2] + v[c, 2]) / 3
                col = atlas[int(np.clip(cy_, 0, h - 1)), int(np.clip(off + cz - Z_LO, 0, aw - 1))]
                m.tri(side_mats[1 if is_crystal(col) else 0], P[a], P[b], P[c], su(a), su(b), su(c))
        return m, len(f)

    nodes = {}
    root = Node('Opalbuster')
    tris = 0
    for k in ('Hips', 'Torso', 'Head', 'Jaw', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL',
              'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL'):
        mask, fr, bk, z0, tex = parts[k]
        cubes = solid_of(mask, fr, bk, z0)
        key = {'Torso': 'torso', 'Head': 'mouth'}.get(k, 'front')
        mesh, n = mesh_of(k, cubes, J[k], key, 'back', k)
        tris += n
        par = PARENT[k]
        nodes[k] = Node(k, mesh, t=tuple(px(J[k]) - (px(J[par]) if par else 0)))
        (nodes[par] if par else root).add(nodes[k])

    # the crystal shard: cut from the club, stood on the hump behind its left shoulder, and a copy held in the fist
    b = balloon(shard, 5.0)
    cubes = solid_of(shard, np.maximum(b + relief * 1.6, 2.0), np.maximum(b, 2.0), 0.0)
    sp = np.argwhere(shard).mean(0)
    centre = (sp[1] + 0.5, sp[0] + 0.5, 0.0)
    up_back = np.array([[1, 0, 0], [0, 0.42, 0.91], [0, -0.91, 0.42]]) @ np.array(
        [[0.5, -0.87, 0], [0.87, 0.5, 0], [0, 0, 1]])                # turned to point up and back out of the hump
    mesh, n = mesh_of('BackShard', cubes, centre, 'front', 'back', 'Shard', rot=up_back)
    tris += n
    nodes['BackShard'] = Node('BackShard', mesh, t=tuple(px(J['BackShard']) - px(J['Torso'])))
    nodes['Torso'].add(nodes['BackShard'])
    held = np.array([[0.5, -0.87, 0], [0.87, 0.5, 0], [0, 0, 1]])   # point up in the fist
    mesh, n = mesh_of('HeldShard', cubes, centre, 'front', 'back', 'Shard', rot=held)
    tris += n
    nodes['HeldShard'] = Node('HeldShard', mesh, t=tuple(px(J['HeldShard']) - px(J['ForeL'])), s=(0.001,) * 3)
    nodes['ForeL'].add(nodes['HeldShard'])
    return root, tris


# ===================================================================== posing
# rest joint places, in metres
HIP = {s: px(J['Leg' + s]) for s in 'RL'}
KNEE = {s: px(J['Shin' + s]) for s in 'RL'}
ANKLE = {s: px(J['Foot' + s]) for s in 'RL'}
L_THIGH = {s: float(np.linalg.norm((KNEE[s] - HIP[s])[1:])) for s in 'RL'}
L_SHIN = {s: float(np.linalg.norm((ANKLE[s] - KNEE[s])[1:])) for s in 'RL'}
STAND = {s: (ANKLE[s][1], ANKLE[s][2]) for s in 'RL'}


def clamp01(x):
    return min(max(x, 0.0), 1.0)


def ease(x):
    x = clamp01(x)
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def bump(t, a, b):
    return math.sin(math.pi * clamp01((t - a) / (b - a)))


def snap(t, a, b):
    """Fast in (a quick strike): accelerating, no ease at the end."""
    x = clamp01((t - a) / (b - a))
    return x * x


def lerp(a, b, k):
    return a + (b - a) * k


def leg_ik(side, hips_t, ankle, foot_pitch=0.0):
    """Planar (y-z) two-bone solve: thigh and shin X rotations (offsets from rest) that put the ankle at `ankle`
    (y, z, model space) with the hips moved by hips_t. Knees bend forward. Returns (thigh, shin, foot) degrees."""
    H, K, A = HIP[side], KNEE[side], ANKLE[side]
    lt, ls = L_THIGH[side], L_SHIN[side]
    hip = np.array([H[1] + hips_t[1], H[2] + hips_t[2]])
    d = np.asarray(ankle, float) - hip
    dist = float(np.clip(np.linalg.norm(d), 0.2, lt + ls - 1e-4))
    a1 = math.acos(np.clip((lt ** 2 + dist ** 2 - ls ** 2) / (2 * lt * dist), -1, 1))
    base = math.atan2(d[1], d[0])
    th = base - a1                                    # knee to +Z
    knee = hip + lt * np.array([math.cos(th), math.sin(th)])
    sv = np.asarray(ankle, float) - knee
    sh = math.atan2(sv[1], sv[0])
    th0 = math.atan2(K[2] - H[2], K[1] - H[1])
    sh0 = math.atan2(A[2] - K[2], A[1] - K[1])
    t_off = math.degrees(th - th0)
    s_off = math.degrees(sh - sh0) - t_off
    return t_off, s_off, foot_pitch - t_off - s_off


def legs(f, hips_t, r_ankle, l_ankle, r_pitch=0.0, l_pitch=0.0):
    """Plant both feet: ankles given as (y, z) in model space."""
    for side, an, pitch in (('R', r_ankle, r_pitch), ('L', l_ankle, l_pitch)):
        a, b, c = leg_ik(side, hips_t, an, pitch)
        f['Leg' + side] = {'r': (a, 0, 0)}
        f['Shin' + side] = {'r': (b, 0, 0)}
        f['Foot' + side] = {'r': (c, 0, 0)}


def at(side, dy=0.0, dz=0.0):
    return (ANKLE[side][1] + dy, ANKLE[side][2] + dz)


def base_pose(hips=(0, 0, 0), torso=(0, 0, 0), head=(0, 0, 0), jaw=0.0, arm_r=(0, 0, 0), arm_l=(0, 0, 0),
              fore_r=(0, 0, 0), fore_l=(0, 0, 0), hips_r=(0, 0, 0)):
    return {'Hips': {'t': tuple(hips), 'r': tuple(hips_r)}, 'Torso': {'r': tuple(torso)}, 'Head': {'r': tuple(head)},
            'Jaw': {'r': (jaw, 0, 0)}, 'ShoulderR': {'r': tuple(arm_r)}, 'ShoulderL': {'r': tuple(arm_l)},
            'ForeR': {'r': tuple(fore_r)}, 'ForeL': {'r': tuple(fore_l)}}


def breathe(t, period=3.0):
    return math.sin(TAU * t / period)


# ---------------------------------------------------------------- clips
def idle(t):
    b = breathe(t, 3.0)
    look = 7 * math.sin(TAU * t / 6.0)
    f = base_pose(hips=(0, -0.012 * b, 0), torso=(1.5 + 1.5 * b, 0, 0), head=(-1.5 * b, look, 0), jaw=1.5 + 1.5 * b,
                  arm_r=(-1.5 * b, 0, -1.5 * b), arm_l=(-1.5 * b, 0, 1.5 * b),
                  fore_r=(-2 + 2 * math.sin(TAU * t / 3 + 0.8), 0, 0), fore_l=(-2 + 2 * math.sin(TAU * t / 3 + 1.1), 0, 0))
    legs(f, f['Hips']['t'], STAND['R'], STAND['L'])
    return f


WALK_T = 1.0
STRIDE = 0.4                  # the ankle's travel either side of its rest spot: 0.8 m a step, 1.4 m/s at 1x


def foot_cycle(side, u):
    """(y, z, pitch) of an ankle over one walk cycle; 0..0.6 on the ground moving back, then the swing forward."""
    u %= 1.0
    if u < 0.6:
        z = STRIDE - 2 * STRIDE * (u / 0.6)
        return ANKLE[side][1], ANKLE[side][2] + 0.04 + z, 0.0
    k = (u - 0.6) / 0.4
    z = -STRIDE + 2 * STRIDE * ease(k)
    return ANKLE[side][1] + 0.2 * math.sin(math.pi * k), ANKLE[side][2] + 0.04 + z, -14 * math.sin(math.pi * k)


def walk(t):
    p = t / WALK_T
    s1 = math.sin(TAU * p)
    bob = -0.05 + 0.045 * math.cos(2 * TAU * p)
    hips_t = (0.05 * s1, bob, 0.0)
    ry, zr, pr = foot_cycle('R', p)
    yl, zl, pl = foot_cycle('L', p + 0.5)
    f = base_pose(hips=hips_t, hips_r=(0, 5 * s1, -2.5 * s1), torso=(4, -8 * s1, 3 * s1),
                  head=(-3, 7 * s1, -2 * s1), jaw=2,
                  arm_r=(15 * s1 - 3, 0, -2), arm_l=(-15 * s1 - 3, 0, 2),
                  fore_r=(-6 + 8 * math.sin(TAU * p - 0.9), 0, 0), fore_l=(-6 - 8 * math.sin(TAU * p - 0.9), 0, 0))
    legs(f, hips_t, (ry, zr), (yl, zl), pr, pl)
    return f


CHARGE_T = 0.5


def charge(t):
    p = t / CHARGE_T
    s1 = math.sin(TAU * p)
    hips_t = (0.04 * s1, -0.14 + 0.06 * abs(math.cos(TAU * p)), 0.1)

    def fc(side, u):
        u %= 1.0
        if u < 0.45:
            return ANKLE[side][1], 0.25 + 0.55 - 1.1 * (u / 0.45), 0.0
        k = (u - 0.45) / 0.55
        return ANKLE[side][1] + 0.34 * math.sin(math.pi * k), 0.25 - 0.55 + 1.1 * ease(k), -25 * math.sin(math.pi * k)
    ry, zr, pr = fc('R', p)
    yl, zl, pl = fc('L', p + 0.5)
    f = base_pose(hips=hips_t, hips_r=(0, -6, 0), torso=(26 + 3 * s1, -12, 4 * s1), head=(-20, 8, 0), jaw=8,
                  arm_r=(28 + 12 * s1, 0, -6), arm_l=(-32 - 20 * s1, 0, 10),
                  fore_r=(-26, 0, 0), fore_l=(-36 - 10 * s1, 0, 0))
    legs(f, hips_t, (ry, zr), (yl, zl), pr, pl)
    return f


def charge_windup(t):
    """Head down like a bull, scraping its right foot back twice, then it lunges (strike_at 0.9)."""
    crouch = ramp(t, 0.0, 0.25)
    hips_t = (0.0, -0.16 * crouch, 0.04 * crouch)
    scrape = bump(t, 0.2, 0.45) + bump(t, 0.5, 0.75)
    go = ramp(t, 0.8, 0.95)
    f = base_pose(hips=(hips_t[0], hips_t[1] + 0.04 * go, hips_t[2] + 0.1 * go),
                  torso=(24 * crouch + 6 * go, -9 * crouch, 0), head=(-24 * crouch, 9 * crouch, 0),
                  jaw=10 * crouch + 6 * scrape, arm_r=(20 * crouch, 0, -8 * crouch), arm_l=(-10 * crouch, 0, 10 * crouch),
                  fore_r=(-22 * crouch, 0, 0), fore_l=(-32 * crouch, 0, 0))
    legs(f, f['Hips']['t'], at('R', 0.06 * scrape, -0.05 * crouch - 0.32 * scrape), at('L', 0, 0.12 * crouch),
         -15 * scrape, 0)
    return f


SLAM_AT = 0.9


def slam(t):
    """Both clubs up over its head, then down in front of it (strike_at 0.9)."""
    up = ramp(t, 0.05, 0.72)
    down = snap(t, 0.74, SLAM_AT)
    rec = ramp(t, 1.15, 1.6)
    arm = lerp(lerp(0, -150, up), -42, down)
    arm = lerp(arm, -4, rec)
    hips_t = (0, lerp(lerp(0, 0.05, up), -0.28, down) * (1 - rec), lerp(0, 0.12, down) * (1 - rec))
    torso = lerp(lerp(2, -14, up), 32, down) * (1 - rec) + 2 * rec
    f = base_pose(hips=hips_t, torso=(torso, 0, 0), head=(lerp(lerp(0, 14, up), -24, down) * (1 - rec), 0, 0),
                  jaw=lerp(lerp(2, 22, up), 6, down) * (1 - rec),
                  arm_r=(arm, 0, lerp(lerp(0, -18, up), 6, down) * (1 - rec)),
                  arm_l=(arm, 0, lerp(lerp(0, 18, up), -6, down) * (1 - rec)),
                  fore_r=(lerp(lerp(-3, -30, up), -6, down) * (1 - rec), 0, 0),
                  fore_l=(lerp(lerp(-3, -30, up), -6, down) * (1 - rec), 0, 0))
    f['Hips']['t'] = (hips_t[0], hips_t[1] + 0.03 * bump(t, SLAM_AT, SLAM_AT + 0.2) * (1 - rec), hips_t[2])
    legs(f, f['Hips']['t'], at('R', 0, -0.1 * up * (1 - down)), STAND['L'])
    return f


THROW_AT = 0.85


def throw(t):
    """Reaches up and back over its left shoulder, breaks the crystal off its hump, cocks and hurls it overhand
    with the same arm, as the sprite does (release 0.85)."""
    reach = ramp(t, 0.0, 0.32)
    rip = ramp(t, 0.36, 0.46)
    cock = ramp(t, 0.46, 0.72)
    hurl = snap(t, 0.72, THROW_AT)
    rec = ramp(t, 1.05, 1.45)
    # the left arm: up and back to the hump, then further back over the head, then whipped forward and down
    ax = lerp(lerp(lerp(0, -175, reach), -165, rip), -200, cock)
    ax = lerp(ax, -50, hurl)
    ax = lerp(ax, -3, rec)
    az = lerp(lerp(lerp(0, -18, reach), -10, rip), 8, cock)
    az = lerp(az, -6, hurl) * (1 - rec)
    fore = lerp(lerp(lerp(-3, -75, reach), -60, rip), -80, cock)
    fore = lerp(fore, -10, hurl) * (1 - rec)
    yaw = lerp(lerp(lerp(0, -12, reach), -6, rip), 24, cock)
    yaw = lerp(yaw, -24, hurl) * (1 - rec)
    lean = lerp(lerp(2, -4, reach), -10, cock)
    lean = lerp(lean, 22, hurl) * (1 - rec) + 2 * rec
    f = base_pose(hips=(0, -0.05 * cock - 0.04 * hurl * (1 - rec), 0.0), hips_r=(0, yaw * 0.35, 0),
                  torso=(lean, yaw * 0.65, 6 * cock * (1 - hurl)), head=(-lean * 0.4, -yaw * 0.6, 0),
                  jaw=(14 * bump(t, 0.36, 0.6) + 18 * bump(t, 0.72, 1.0)),
                  arm_l=(ax, 0, az), arm_r=(lerp(-4, -26, cock) * (1 - hurl) + 10 * hurl * (1 - rec), 0, -8 * cock * (1 - rec)),
                  fore_l=(fore, 0, 0), fore_r=(-10 * cock * (1 - rec), 0, 0))
    jolt = bump(t, 0.38, 0.5)
    f['BackShard'] = {'s': (1 - rip + 1e-3,) * 3, 'r': (0, 0, 25 * jolt)}
    if t > 0.5:
        f['BackShard'] = {'s': (max(ramp(t, 1.05, 1.45), 1e-3),) * 3}
    held = rip * (1 - (1.0 if t >= THROW_AT else 0.0))
    f['HeldShard'] = {'s': (max(held, 1e-3),) * 3}
    legs(f, f['Hips']['t'], at('R', 0, 0.1 * hurl * (1 - rec)), at('L', 0, -0.12 * cock))
    return f


def stunned(t):
    p = t / 1.6
    s1, c1 = math.sin(TAU * p), math.cos(TAU * p)
    hips_t = (0.07 * s1, -0.1, 0.0)
    f = base_pose(hips=hips_t, hips_r=(0, 0, -3 * s1), torso=(14 + 3 * c1, 4 * s1, 6 * s1),
                  head=(20 + 6 * c1, 10 * math.sin(TAU * p + 0.6), -14 * math.sin(TAU * p + 0.4)), jaw=16 + 6 * c1,
                  arm_r=(8 + 6 * math.sin(TAU * p + 1.0), 0, -3 + 5 * s1), arm_l=(10 + 6 * math.sin(TAU * p + 1.3), 0, 3 + 5 * s1),
                  fore_r=(4, 0, 0), fore_l=(6, 0, 0))
    legs(f, hips_t, at('R', 0, 0.06), at('L', 0, -0.04))
    return f


LEAP_AT = 0.7


def leap_windup(t):
    """A deep crouch with the clubs swung back, then it springs (strike_at 0.7)."""
    c = ramp(t, 0.0, 0.55)
    go = snap(t, 0.55, LEAP_AT)
    hips_t = (0, lerp(-0.4 * c, 0.06, go), lerp(0.05 * c, 0.12, go))
    f = base_pose(hips=hips_t, torso=(lerp(28 * c, 8, go), 0, 0), head=(lerp(-22 * c, -6, go), 0, 0), jaw=10 * c,
                  arm_r=(lerp(40 * c, -60, go), 0, -10 * c), arm_l=(lerp(40 * c, -60, go), 0, 10 * c),
                  fore_r=(-10 * c, 0, 0), fore_l=(-10 * c, 0, 0))
    legs(f, hips_t, at('R', 0, -0.08 * c), at('L', 0, -0.08 * c), 0, 0)
    return f


def leap_air(t):
    p = t / 0.6
    hips_t = (0, 0, 0)
    f = base_pose(hips=hips_t, torso=(-6 + 2 * math.sin(TAU * p), 0, 0), head=(6, 0, 0), jaw=20,
                  arm_r=(-150 + 6 * math.sin(TAU * p), 0, -20), arm_l=(-150 + 6 * math.sin(TAU * p + 0.4), 0, 20),
                  fore_r=(-26, 0, 0), fore_l=(-26, 0, 0))
    legs(f, hips_t, at('R', 0.42, 0.12), at('L', 0.3, -0.15), 15, -10)
    return f


def land(t):
    """It comes down clubs first and absorbs it in a deep crouch."""
    hit = ramp(t, 0.0, 0.08)
    rise = ramp(t, 0.18, 0.6)
    k = hit * (1 - rise)
    hips_t = (0, -0.36 * k, 0.08 * k)
    f = base_pose(hips=hips_t, torso=(30 * k + 2, 0, 0), head=(-22 * k, 0, 0), jaw=12 * k,
                  arm_r=(lerp(-150, -40, hit) * (1 - rise) - 3 * rise, 0, -6 * k),
                  arm_l=(lerp(-150, -40, hit) * (1 - rise) - 3 * rise, 0, 6 * k),
                  fore_r=(-8 * k, 0, 0), fore_l=(-8 * k, 0, 0))
    legs(f, hips_t, STAND['R'], STAND['L'])
    return f


DIE_THUD = 1.55


def die(t):
    """Staggers back from the blow, its knees give, it pitches forward onto its clubs and slumps face down.
    The crystals keep their glow until EnemyModel guts it, then it shatters (death_end "shatter")."""
    rec = bump(t, 0.0, 0.5)
    kneel = ramp(t, 0.35, 0.95)
    fall = ease((t - 0.9) / (DIE_THUD - 0.9)) ** 1.6 if t > 0.9 else 0.0
    settle = bump(t, DIE_THUD, DIE_THUD + 0.25)
    hips_t = (0.0, -0.8 * kneel - 0.25 * fall, 0.1 * kneel + 0.5 * fall)
    f = base_pose(hips=hips_t, hips_r=(lerp(0, 58, fall) + 3 * settle, 0, 0),
                  torso=(lerp(-14 * rec + 10 * kneel, 26, fall), 6 * rec, 0),
                  head=(lerp(-18 * rec + 14 * kneel, 16, fall), 12 * kneel, -10 * kneel), jaw=lerp(8 * rec, 24, kneel),
                  arm_r=(lerp(14 * rec + 8 * kneel, -70, fall), 0, -8 * kneel),
                  arm_l=(lerp(14 * rec + 4 * kneel, -62, fall), 0, 10 * kneel),
                  fore_r=(lerp(0, -25, fall), 0, 0), fore_l=(lerp(0, -18, fall), 0, 0))
    for side, dt in (('R', 0.0), ('L', 4.0)):           # legs fold under it: thighs forward, shins back, feet flat
        f['Leg' + side] = {'r': (-82 * kneel - dt * kneel - 58 * fall, 0, 0)}
        f['Shin' + side] = {'r': (128 * kneel + dt * kneel, 0, 0)}
        f['Foot' + side] = {'r': (-46 * kneel, 0, 0)}
    return f


def die_heavy(t):
    """A finisher or Flawless kill: thrown back off its feet onto its back."""
    k = ramp(t, 0.0, 0.5)
    fall = ease((t - 0.25) / 0.75) ** 1.5 if t > 0.25 else 0.0
    settle = bump(t, 1.0, 1.25)
    hips_t = (0.0, -1.2 * fall, -0.6 * fall)
    f = base_pose(hips=hips_t, hips_r=(lerp(-10 * k, -78, fall) - 3 * settle, 0, 4 * fall),
                  torso=(lerp(-18 * k, -12, fall), 8 * k, 0), head=(lerp(-28 * k, -8, fall), 14 * fall, 0),
                  jaw=26 * k, arm_r=(lerp(-40 * k, -120, fall), 0, 36 * fall), arm_l=(lerp(-40 * k, -105, fall), 0, -40 * fall),
                  fore_r=(-20 * k, 0, 0), fore_l=(-26 * k, 0, 0))
    for side, d in (('R', 0.0), ('L', 1.0)):
        f['Leg' + side] = {'r': (lerp(0, -50 - 10 * d, fall), 0, 0)}
        f['Shin' + side] = {'r': (lerp(0, 30 + 20 * d, fall), 0, 0)}
        f['Foot' + side] = {'r': (lerp(0, 25, fall), 0, 0)}
    return f


# ===================================================================== keeping it out of the floor
_ROOT = None
_MESH_PTS = {}


def _root():
    global _ROOT
    if _ROOT is None:
        _ROOT, _ = build()
        for nd in walk_nodes(_ROOT):
            if nd.mesh is not None:
                pts = np.concatenate([np.asarray(g[0]) for g in nd.mesh.groups.values()])
                _MESH_PTS[nd.name] = np.c_[pts, np.ones(len(pts))]
    return _ROOT


def _low(frame, names=None):
    W = fk(_root(), frame)
    return min((_MESH_PTS[n] @ W[n].T)[:, 1].min() for n in _MESH_PTS
               if (names is None or n in names) and n != 'HeldShard')


def fists_clear(fn, floor=0.03):
    """No club through the floor: swing that arm further forward (out in front) until it clears."""
    def g(t):
        f = fn(t)
        for s in 'RL':
            for _ in range(30):
                if _low(f, {'Fore' + s}) >= floor:
                    break
                r = f['Shoulder' + s]['r']
                f['Shoulder' + s] = {**f['Shoulder' + s], 'r': (r[0] - 2.5, r[1], r[2])}
        return f
    return g


def grounded(fn, from_t):
    """A body on the floor: lifted so nothing goes through it, and from `from_t` on brought down onto it."""
    def g(t):
        f = fn(t)
        low = _low(f)
        lift = -low if (low < 0 or t >= from_t) else 0.0
        h = f['Hips']['t']
        f['Hips'] = {**f['Hips'], 't': (h[0], h[1] + lift, h[2])}
        return f
    return g


CLIPS = [('idle', 3.0, idle), ('walk', WALK_T, walk), ('charge', CHARGE_T, charge), ('charge_windup', 1.1, charge_windup),
         ('slam', 1.7, slam), ('throw', 1.5, throw), ('stunned', 1.6, stunned), ('leap_windup', 0.8, leap_windup),
         ('leap_air', 0.6, leap_air), ('land', 0.6, land), ('die', 2.2, die), ('die_heavy', 1.6, die_heavy)]
CLIPS = [(n, ln, grounded(fists_clear(fn), DIE_THUD if n == 'die' else 1.0) if n.startswith('die') else fists_clear(fn))
         for n, ln, fn in CLIPS]


# ===================================================================== forward kinematics (for checks)
def fk(root, frame):
    out = {}

    def go(nd, parent):
        o = frame.get(nd.name, {})
        t = nd.t + np.asarray(o.get('t', (0, 0, 0)), float)
        q = quat_mul(nd.r, quat(*o.get('r', (0, 0, 0))))
        s = nd.s * np.asarray(o.get('s', (1, 1, 1)), float)
        w = parent @ trs_matrix(t, q, s)
        out[nd.name] = w
        for c in nd.children:
            go(c, w)
    go(root, np.eye(4))
    return out


def walk_nodes(nd):
    yield nd
    for c in nd.children:
        yield from walk_nodes(c)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 and not sys.argv[1].startswith('--') else \
        os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root = _root()
    anims = [Anim(n, ln, fn) for n, ln, fn in CLIPS]
    path = os.path.join(out, 'opalbuster.glb')
    J_ = write_glb(path, root, anims, indexed=True)
    tris = sum(len(g[0]) // 3 for nd in walk_nodes(root) if nd.mesh for g in nd.mesh.groups.values())
    print(f'opalbuster.glb  nodes={len(J_["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  '
          f'anims={[a.name for a in anims]}')
    if '--check' in sys.argv:
        for n, ln, fn in CLIPS:
            lows = [(round(t, 2), round(_low(fn(t), {'FootR', 'FootL'}), 3), round(_low(fn(t), {'ForeR', 'ForeL'}), 3))
                    for t in np.linspace(0, ln, 7)]
            print(n, lows)


if __name__ == '__main__':
    main()
