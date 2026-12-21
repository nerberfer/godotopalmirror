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
      Torso                 the trunk and the hump of its back; BackShard, a cluster of crystal on the hump behind its
                            left shoulder
        Head > Jaw          the sculpted head (opalbuster_head: not from the drawing) with HeadCrystals, horns at the
                            brow and a mane behind; the jaw drops to roar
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
import opalbuster_head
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
# the head (Drayton, Dec 21 2026): sculpted, not drawn (`opalbuster_head`); it stands HEAD_FWD px forward of the shoulders,
# clear of the trunk, on a neck
NAPE = 9.0                    # px: the hump swells forward round the head into the back of the skull (Drayton, Dec 21 2026:
NAPE_R = 13.0                 # "the transition between the head and the hunchback"; it ended in a flat black wall), this far out
NECK_SHADE = 0.7               # the neck's skin is the back's plum, in the shadow of the head
HEAD_FWD = 7.0
HEAD_S = 0.82                 # the threat pass (Drayton, Dec 21 2026: "more cartoony than threatening"): the head smaller,
HEAD_SHIFT = (0.0, -0.06, 0.05)   # set lower and further forward (metres), hunched between the shoulders
JAW_REST = 7.0                # degrees the jaw always hangs open past each clip's own pose: it breathes through its mouth
CLUBS = dict(n=30, gap=0.085, r=(0.045, 0.09), len=(0.14, 0.34), fist=1.5, bias=(0, -0.5, 0.25), seed=7)
NECK = ((137.0, 90.0), (8.0, 7.5), 6.0)    # the neck's cross-section: centre and radii (sprite px), and where it starts (z)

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
    # the lower jaw, its top edge along the middle of the mouth (Drayton, Dec 21 2026: "the jaw needs work": it was cut
    # under the eyes, so it carried the upper teeth with it and a seam ran across the face)
    'Jaw': [(126, 90), (136, 89.5), (147, 89), (148, 93), (142, 99), (130, 99), (125, 94)],
    'Head': [(123, 60), (130, 53), (143, 52), (152, 60), (152, 70), (149, 78), (148, 92), (141, 98), (131, 97),
             (126, 88), (124, 76)],
    'Hips': [(94, 104), (150, 100), (152, 112), (140, 118), (120, 122), (102, 121), (86, 120), (84, 110)],
}
# the trunk carries on behind the head and the shoulders
TORSO_HULL = [(86, 82), (96, 68), (112, 59), (124, 55), (146, 58), (158, 72), (160, 98), (152, 110), (120, 114), (98, 112),
              (88, 100)]

# ---- the joints, in sprite pixels (x, y, z)
J = {
    'Hips': (118, 112, 0), 'Torso': (118, 106, -2),
    'Head': (137, 86, 20 + HEAD_FWD),
    'Jaw': (137, 90, 22 + HEAD_FWD),          # hinged behind the mouth, so it drops down and back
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


def skin_of(cubes, soften=0.85, scale=1, at=(0.0, 0.0, Z_LO)):
    """Smooth a solid and wrap it: vertices (n,3) in sprite pixels (x, y, z) and triangles (m,3), facing out.
    A solid built at `scale` times the drawing's resolution gives its grid's corner `at` (x, y, z) in sprite pixels."""
    vol = ndimage.gaussian_filter(np.pad(cubes, 4).astype(np.float32), soften)
    k = CELL
    sy, sx, sz = (n // k * k for n in vol.shape)
    vol = vol[:sy, :sx, :sz].reshape(sy // k, k, sx // k, k, sz // k, k).mean((1, 3, 5))
    v, f, _, _ = measure.marching_cubes(vol, 0.5)
    v = v * k + (k - 1) / 2.0
    v = np.stack([(v[:, 1] - 4 + 0.5) / scale + at[0], (v[:, 0] - 4 + 0.5) / scale + at[1],
                  (v[:, 2] - 4 + 0.5) / scale + at[2]], 1)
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
    # round the head the drawing's trunk is the head's dark shadow; in 3D that's the hump's slope up into the skull, so it
    # takes the hump's own skin (the nearest lit skin, in the drawing's palette) instead of a black wall
    d_head = ndimage.distance_transform_edt(~head_px)
    tl = torso_front.astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32)
    nape_px = (d_head < NAPE_R) & (tl < 55) & (rows < 100)
    near = spread(rgb, skin).astype(np.float32)
    shade = 0.62 + 0.33 * np.clip(d_head / NAPE_R, 0, 1)            # darker in close under the head
    q = pal[((near[nape_px][:, None, :] - pal[None]) ** 2).sum(2).argmin(1)] * shade[nape_px][:, None]
    torso_front = torso_front.copy()
    torso_front[nape_px] = q.astype(torso_front.dtype)
    back = front.astype(np.float32)
    back[face] = pal[((plain[face][:, None, :] - pal[None]) ** 2).sum(2).argmin(1)]
    # the drawing's crown is replaced by real crystals on the sculpted head: where it showed on the trunk, plain skin
    crown = ndimage.binary_dilation(head_px & (rows < 78), iterations=3) & solid
    cq = pal[((plain[crown][:, None, :] - pal[None]) ** 2).sum(2).argmin(1)]
    back[crown] = cq
    front = front.astype(np.float32); front[crown] = cq; front = front.astype(np.uint8)
    torso_front = torso_front.astype(np.float32); torso_front[crown] = cq; torso_front = torso_front.astype(np.uint8)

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
        """A plain material and a glowing one, for the crystal triangles. The paint takes the threat grade (darker,
        greyer skin; painted crystals dimmed), while which triangles glow is still read from the drawing's colours."""
        img = np.asarray(img, np.float32)
        cr = is_crystal(img)
        img = np.where(cr[..., None], opalbuster_head.grade_crystal(img), opalbuster_head.grade_rgb(img))
        im = to_img(img)
        return (Material(name, im, rough=0.85),
                Material(name + '_glow', im, rough=0.5, emissive=(glow,) * 3, emissive_tex=True))

    # ---- depth: where each part sits (z0) and how far it bulges in front of and behind that
    relief = blur(luma - blur(luma, 6), 1) / 255.0 * 4.0           # painted plates and crystals, as a little relief
    lean = 16.0 * sstep(rows, 108, 66)                               # the hunch: the upper trunk comes forward
    sw = balloon(torso_mask, 26.0)
    hump = 5.0 * sstep(rows, 56, 70) * (1 - sstep(rows, 92, 112)) * sstep(sw, 0, 14)
    nape = NAPE * sstep(NAPE_R - d_head, 0, NAPE_R) * (1 - sstep(rows, 94, 106))
    parts = {'Torso': (torso_mask, sw * 0.45 + relief + nape, sw * 0.55 + hump, lean - 2.0, None)}

    def part(k, r, z0, front_extra=0.0, back_extra=0.0, rel=1.0):
        b = balloon(own[k], r)
        parts[k] = (own[k], np.maximum(b + front_extra + relief * rel, 2.0), np.maximum(b + back_extra, 2.0), z0, front)
    for sd in 'RL':
        part('Shoulder' + sd, 12.0, 15.0 + 2.0 * sstep(rows, 70, 110), rel=1.2)
        part('Fore' + sd, 11.0, 16.0, rel=1.6)
        part('Leg' + sd, 9.0, 1.0 + 4.0 * sstep(rows, 116, 140))
        part('Shin' + sd, 7.0, 5.0 - 5.0 * sstep(rows, 140, 168))
        part('Foot' + sd, 7.0, 4.0, front_extra=9.0 * sstep(rows, 168, 178), back_extra=2.0)
    part('Hips', 13.0, 2.0)
    # the neck: a thick round stalk from the trunk's front into the back of the head, so the head stands off the shoulders
    (ncx, ncy), (nrx, nry), nz = NECK
    neck = ((cols + 0.5 - ncx) / nrx) ** 2 + ((rows + 0.5 - ncy) / nry) ** 2 <= 1.0
    neck_end = 26.0 + HEAD_FWD + 3.0
    parts['Neck'] = (neck, np.full((h, w), (neck_end - nz) / 2), np.full((h, w), (neck_end - nz) / 2), (neck_end + nz) / 2,
                     back * NECK_SHADE)
    zc = (np.arange(Z_LO, Z_HI) + 0.5)[None, None, :]
    u = np.clip((zc - nz) / (neck_end - nz), 0, 1)
    flare = 1.2 - 0.35 * u                                      # thick where it leaves the shoulders, narrowing into the skull
    neck_cubes = ((((cols + 0.5 - ncx)[..., None] / (nrx * flare)) ** 2 +
                   ((rows + 0.5 - ncy)[..., None] - 6.0 * (1 - u)) ** 2 / (nry * flare) ** 2) <= 1.0) & (zc > nz) & (zc < neck_end)

    # ---- the meshes
    tex_ids = {}
    plain_mats = {'front': mats('ob_art', front), 'torso': mats('ob_trunk', torso_front), 'back': mats('ob_back', back, GLOW_AWAY)}
    tex_img = {'front': front, 'torso': torso_front, 'back': back}
    side_id = {}
    for k, (mask, _, _, _, tex) in parts.items():
        tex = back if tex is None else tex                # the trunk's sides: its back's plates, not the dark chest
        for sd in 'RL':
            side_id[(k, sd)] = side_strip(mask, tex, sd)
            if k == 'Neck':                               # shaded darker toward the head, mottled like the skin round it
                zz = np.arange(Z_LO, Z_HI) + 0.5
                shade = 1.0 - 0.45 * np.clip((zz - nz) / (neck_end - nz), 0, 1)
                rng = np.random.default_rng(7 if sd == 'R' else 8)
                mott = 1.0 + 0.35 * (blur(rng.random((h, depth_n)), 3) - 0.5) * 4
                side_cols[-1] = side_cols[-1] * shade[None, :, None] * mott[..., None]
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
    tri_count = lambda m: sum(len(g[0]) // 3 for g in m.groups.values())
    head_mats = opalbuster_head.materials()
    head_mesh, jaw_mesh, crown_mesh = opalbuster_head.head(head_mats, px(J['Jaw']) - px(J['Head']), OUTLINE)
    for k in ('Hips', 'Torso', 'Neck', 'Head', 'Jaw', 'ShoulderR', 'ForeR', 'ShoulderL', 'ForeL',
              'LegR', 'ShinR', 'FootR', 'LegL', 'ShinL', 'FootL'):
        if k in ('Head', 'Jaw'):
            mesh = head_mesh if k == 'Head' else jaw_mesh
            n = tri_count(mesh)
        else:
            mask, fr, bk, z0, tex = parts[k]
            key = {'Torso': 'torso', 'Neck': 'torso'}.get(k, 'front')
            cubes = neck_cubes if k == 'Neck' else solid_of(mask, fr, bk, z0)
            mesh, n = mesh_of(k, cubes, J.get(k, J['Torso']), key, 'back', k)
        tris += n
        par = PARENT.get(k, 'Torso')
        nodes[k] = Node(k, mesh, t=tuple(px(J.get(k, J['Torso'])) - (px(J[par]) if par else 0)))
        if k == 'Head':                                 # smaller, lower and further forward: hunched, not a mascot
            nodes[k].t = nodes[k].t + np.asarray(HEAD_SHIFT)
            nodes[k].s = nodes[k].s * HEAD_S
        (nodes[par] if par else root).add(nodes[k])

    nodes['Head'].add(Node('HeadCrystals', crown_mesh))         # crystal horns at the brow and a mane behind
    tris += tri_count(crown_mesh)
    # a cluster of crystal on the hump behind its left shoulder
    m = opalbuster_head.back_crystals(head_mats, OUTLINE)
    tris += tri_count(m)
    nodes['BackShard'] = Node('BackShard', m, t=tuple(px(J['BackShard']) - px(J['Torso'])))
    nodes['Torso'].add(nodes['BackShard'])
    # the crystal it tears out of the floor and throws (Drayton, Dec 21 2026): a wall amethyst like the old cave floors'
    # (and like the thrown crystal and the pillar it grows into in game), held in the left fist
    m = amethyst('HeldShard')
    tris += tri_count(m)
    nodes['HeldShard'] = Node('HeldShard', m, t=tuple(px(J['HeldShard']) - px(J['ForeL'])), s=(0.001,) * 3)
    nodes['ForeL'].add(nodes['HeldShard'])
    rng = np.random.default_rng(CLUBS['seed'])
    for sd in 'RL':
        m = club_crystals(nodes['Fore' + sd].mesh, head_mats, sd, rng)
        tris += tri_count(m)
        nodes['Fore' + sd].add(Node('ClubCrystals' + sd, m))
    return root, tris


def club_crystals(fore, mats, sd, rng):
    """Sharp crystals breaking out of a forearm club, thickest round the fist (CLUBS). The drawing's lumpy crystal
    pixels under them stop glowing (their triangles move to the plain material), so the points are what shines."""
    plain = {m.name: m for m in fore.groups}
    tris = []
    for mat in list(fore.groups):
        if not mat.name.endswith('_glow'):
            continue
        tris.append(np.asarray(fore.groups[mat][0]).reshape(-1, 3, 3))
        base = plain.get(mat.name[:-5])
        if base is not None:
            g = fore.groups.pop(mat)
            fore._g(base)[0].extend(g[0]); fore._g(base)[1].extend(g[1])
    T = np.concatenate(tris)
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    area = np.linalg.norm(n, axis=1) / 2
    n = n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
    cen = T.mean(1)
    yy = cen[:, 1]
    fist = (yy.max() - yy) / max(yy.max() - yy.min(), 1e-6)            # 1 at the fist end
    w = area * (fist ** CLUBS['fist'] + 1e-3)
    picked = []
    for i in rng.choice(len(T), size=min(4000, len(T)), replace=False, p=w / w.sum()):
        if all(np.linalg.norm(cen[i] - q) > CLUBS['gap'] for q in picked):
            picked.append(cen[i])
            if len(picked) >= CLUBS['n']:
                break
    m = Mesh('ClubCrystals' + sd, OUTLINE)
    for q in picked:
        i = int(np.argmin(np.linalg.norm(cen - q, axis=1)))
        d = n[i] + rng.normal(0, 0.3, 3) + np.asarray(CLUBS['bias'])
        d /= np.linalg.norm(d)
        r = rng.uniform(*CLUBS['r'])
        ln = rng.uniform(*CLUBS['len'])
        opalbuster_head.prism(m, mats, q - d * r * 0.5, d, r, ln * 0.72, ln * 0.28, rng)
    return m


AMETHYST = Material('ob_amethyst', color=(0.4, 0.25, 0.55, 1.0), emissive=(0.5, 0.31, 0.7), rough=0.15, metal=0.2)


def prism(m, base, axis, r, h, tip, rng, sides=6):
    """A faceted crystal: a `sides`-gon prism from `base` along `axis`, `h` long, with a point `tip` beyond."""
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    u = np.cross(axis, [0.3, 0.1, 1.0]); u /= np.linalg.norm(u)
    v = np.cross(axis, u)
    off = rng.uniform(0, TAU)
    ring = [np.asarray(base) + r * (1 + rng.uniform(-0.06, 0.06)) * (math.cos(off + TAU * i / sides) * u +
                                                                      math.sin(off + TAU * i / sides) * v)
            for i in range(sides)]
    top = [q + axis * h for q in ring]
    apex = np.asarray(base) + axis * (h + tip)
    bot = np.asarray(base) - axis * 0.02
    z = (0.0, 0.0)
    mid = np.asarray(base) + axis * h * 0.5

    def tri(a, b, c):                                 # wound to face out (right-handed, glTF's front)
        if np.dot(np.cross(b - a, c - a), (a + b + c) / 3 - mid) < 0:
            b, c = c, b
        m.tri(AMETHYST, a, b, c, z, z, z)
    for i in range(sides):
        j = (i + 1) % sides
        tri(ring[i], ring[j], top[j])
        tri(ring[i], top[j], top[i])
        tri(top[i], top[j], apex)
        tri(ring[j], ring[i], bot)


def amethyst(name):
    """A small cluster of violet prisms pointing up out of the fist."""
    rng = np.random.default_rng(11)
    m = Mesh(name, OUTLINE)
    prism(m, (0, -0.05, 0), (0.05, 1, 0.1), 0.1, 0.34, 0.14, rng)
    for k in range(3):
        a = TAU * k / 3 + 0.4
        d = np.array([math.cos(a) * 0.55, 1.0, math.sin(a) * 0.55])
        prism(m, (math.cos(a) * 0.06, -0.04, math.sin(a) * 0.06), d, 0.055, 0.16 + 0.04 * k, 0.08, rng)
    return m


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
            'Jaw': {'r': (jaw + JAW_REST, 0, 0)}, 'ShoulderR': {'r': tuple(arm_r)}, 'ShoulderL': {'r': tuple(arm_l)},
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


WALK_T = 0.9
STRIDE = 0.5                  # the ankle's travel either side of its rest spot: 1 m a step, 2.1 m/s at 1x (2.6 m/s at the
STANCE = 0.55                 # scene's model_scale 1.25: its move_ref_speed), so at its 3.4 m/s chase it plays 1.3x
WALK_SINK = 0.15              # it walks crouched: the hips this far down, so the long strides reach
KNUCKLE_LEAN = 30.0           # the knuckle-walk: the trunk pitched this far forward over the clubs (degrees)
KNUCKLE_SINK = 0.28           # the hips this far down
KNUCKLE_X = {'R': -1.3, 'L': 1.4}    # where the fists land either side (the drawing's shoulders aren't symmetric)
KNUCKLE_Y = 0.04              # the club's lowest point this high as it bears down (its crystals bite into the floor)
KNUCKLE_Z = {'R': 0.6, 'L': 0.85}              # the middle of a fist's stance, in front of the hips
KNUCKLE_STRIDE = STRIDE       # each way from the middle: the fists keep pace with the feet
KNUCKLE_STANCE = STANCE
KNUCKLE_LIFT = 0.32
KNUCKLE_LAG = 0.25            # each fist lands a quarter cycle after the foot on its side
KNUCKLE_N = 36                # the arms are solved at this many points round the cycle
ARM_SEEDS = ([-30, 0, 0, 40], [-30, 40, -20, 40], [-10, 0, -10, 80], [-40, 20, 0, 0])   # right arm; mirrored for the left
ELBOW = {'R': (-35.0, 100.0), 'L': (-100.0, 0.0)}   # the elbows' range from the drawing's pose (its right arm is drawn bent)


def foot_cycle(side, u):
    """(y, z, pitch) of an ankle over one walk cycle: 0..STANCE planted and moving back, then the swing forward."""
    u %= 1.0
    if u < STANCE:
        z = STRIDE - 2 * STRIDE * (u / STANCE)
        return ANKLE[side][1], ANKLE[side][2] + 0.04 + z, 6 * (1 - ramp(u, 0.0, 0.12)) - 18 * ramp(u, STANCE - 0.12, STANCE)
    k = (u - STANCE) / (1 - STANCE)
    z = -STRIDE + 2 * STRIDE * ease(k)
    return ANKLE[side][1] + 0.26 * math.sin(math.pi * k ** 0.8), ANKLE[side][2] + 0.04 + z, lerp(-18, 6, ease(k))


def club_cycle(side, u):
    """(x, y, z) of a club's fist over one walk cycle, model space: KNUCKLE_STANCE planted on its crystals and moving
    back at the feet's speed, then lifted and swung forward."""
    u %= 1.0
    x = KNUCKLE_X[side]
    if u < KNUCKLE_STANCE:
        k = u / KNUCKLE_STANCE
        return x, KNUCKLE_Y, KNUCKLE_Z[side] + KNUCKLE_STRIDE * (1 - 2 * k)
    k = (u - KNUCKLE_STANCE) / (1 - KNUCKLE_STANCE)
    return (x * (1 - 0.12 * math.sin(math.pi * k)), KNUCKLE_Y + KNUCKLE_LIFT * math.sin(math.pi * k ** 0.7),
            KNUCKLE_Z[side] + KNUCKLE_STRIDE * (2 * ease(k) - 1))


def aim_fist(f, side, target, r0, floor=0.02, pull=0.0004):
    """Shoulder (3 angles) and elbow solved together, starting from `r0` (shoulder xyz, elbow), so the club's far end is
    over `target` (model space; its y is for the forearm's lowest point, which is what touches the floor) with no part
    of the forearm under `floor`, the elbow within ELBOW. Returns the solution (4 angles)."""
    from scipy.optimize import minimize
    key, fk_ = 'Shoulder' + side, 'Fore' + side
    r0 = np.asarray(r0, float)
    tip = _club_tip(side)
    pts = _MESH_PTS[fk_][::max(1, len(_MESH_PTS[fk_]) // 300)]
    goal = np.asarray(target, float)

    def cost(r, pull=pull):
        g = {**f, key: {**f[key], 'r': tuple(r[:3])}, fk_: {'r': (r[3], 0, 0)}}
        W = fk(_root(), g)[fk_]
        p = (W @ tip)[:3]
        ys = (pts @ W.T)[:, 1]
        under = np.minimum(ys - floor, 0.0)
        return ((p[0] - goal[0]) ** 2 + (p[2] - goal[2]) ** 2 + (ys.min() - goal[1]) ** 2 +
                4.0 * float(np.sum(under ** 2)) + 0.01 * (max(r[3] - ELBOW[side][1], 0.0) + max(ELBOW[side][0] - r[3], 0.0)) ** 2 +
                pull * float(np.sum(((r - r0) / 10.0) ** 2)))
    best = None
    starts = [r0, r0 + np.r_[0.0, 0.0, 0.0, 45.0], r0 - np.r_[0.0, 0.0, 0.0, 45.0]]
    starts += [np.asarray(q, float) * (1 if side == 'R' else np.r_[1, -1, -1, -1]) for q in ARM_SEEDS]
    for s0 in starts:                                   # the arms have more than one solution: try a few
        simplex = np.vstack([s0] + [s0 + 8.0 * np.eye(4)[i] for i in range(4)])     # (zeros would start it microscopic)
        res = minimize(cost, s0, method='Nelder-Mead',
                       options={'xatol': 0.05, 'fatol': 1e-9, 'maxiter': 2000, 'initial_simplex': simplex})
        # pick by the fit, near the last pose only as a tie-break (the pull alone held it on a sliding branch)
        score = cost(res.x, pull * 0.1)
        if best is None or score < best[0]:
            best = (score, res.x)
    return best[1]


def _knuckle_body(p, rest=False):
    """The knuckle-walk's body over one cycle (p 0..1), without the arms; `rest` for the standing pose."""
    if rest:
        f = base_pose(hips=(0, -KNUCKLE_SINK, 0.12), torso=(KNUCKLE_LEAN, 0, 0), head=(-KNUCKLE_LEAN * 0.85, 0, 0), jaw=5)
        legs(f, f['Hips']['t'], STAND['R'], STAND['L'])
        return f
    land = math.cos(2 * TAU * (p - 0.3))               # the hips: high over a planted foot, low just after each landing
    plant = math.cos(2 * TAU * (p - KNUCKLE_LAG - 0.08))   # the shoulders: down just after each fist lands
    sway = math.cos(TAU * (p - 0.27))                  # over the right foot (model -x) while it's planted
    reach = math.cos(TAU * (p - KNUCKLE_LAG + 0.05))   # +1 with the right fist reaching forward
    hips_t = (-0.06 * sway, -KNUCKLE_SINK + 0.05 * land, 0.12)
    ry, zr, pr = foot_cycle('R', p)
    yl, zl, pl = foot_cycle('L', p + 0.5)
    lean = KNUCKLE_LEAN + 4 * max(0.0, -plant)
    # (yaw +: the left side goes back; roll +: the left side up)
    f = base_pose(hips=hips_t, hips_r=(0, 7 * reach, -3 * sway),
                  torso=(lean, 14 * reach, 8 * math.cos(TAU * (p - KNUCKLE_LAG - 0.05))),   # dips onto the fist that lands
                  head=(-lean * 0.85 - 2 * plant, -10 * reach, -4 * sway),
                  jaw=5 + 6 * max(0.0, -plant))
    legs(f, hips_t, (ry, zr), (yl, zl), pr, pl)
    return f


_KNUCKLE = {}
KNUCKLE_CACHE = os.path.join(HERE, 'opalbuster_knuckle.json')   # the solved table, kept while this file and the head's
                                                               # source are unchanged (solving it takes about 2 minutes)


def _knuckle_table():
    """The arms' solution at KNUCKLE_N points round the walk cycle, solved in order, each from the one before, twice
    round so the loop closes (fists that stay planted don't slide, and no frame flips to another solution)."""
    if 'walk' in _KNUCKLE:
        return _KNUCKLE
    import hashlib, json
    key = hashlib.sha1(open(__file__, 'rb').read() + open(os.path.join(HERE, 'opalbuster_head.py'), 'rb').read()
                       ).hexdigest()
    try:
        c = json.load(open(KNUCKLE_CACHE))
        if c.get('key') == key:
            _KNUCKLE.update({k: {sd: np.array(v) for sd, v in c[k].items()} for k in ('walk',)})
            return _KNUCKLE
    except (OSError, ValueError, KeyError):
        pass
    sols = {'R': [None] * KNUCKLE_N, 'L': [None] * KNUCKLE_N}
    prev = {'R': np.r_[-10.0, 0.0, -4.0, 20.0], 'L': np.r_[-10.0, 0.0, 4.0, -20.0]}
    for lap in range(2):
        for i in range(KNUCKLE_N):
            p = i / KNUCKLE_N
            f = _knuckle_body(p)
            for sd, u in (('R', p - KNUCKLE_LAG), ('L', p + 0.5 - KNUCKLE_LAG)):
                prev[sd] = aim_fist(f, sd, club_cycle(sd, u), prev[sd])
                sols[sd][i] = prev[sd]
    _KNUCKLE['walk'] = {sd: np.array(v) for sd, v in sols.items()}
    json.dump({'key': key, 'walk': {sd: np.round(v, 4).tolist() for sd, v in _KNUCKLE['walk'].items()}},
              open(KNUCKLE_CACHE, 'w'))
    return _KNUCKLE


def _arms(f, sol):
    for sd in 'RL':
        f['Shoulder' + sd] = {'r': tuple(sol[sd][:3])}
        f['Fore' + sd] = {'r': (float(sol[sd][3]), 0, 0)}
    return f


def walk(t):
    """A knuckle-walk (Drayton, Dec 21 2026: "the walk needs to be improved", with the threat pass): pitched forward
    over its clubs like a gorilla, it walks on its fists, the crystals biting the floor. Feet and fists in a lateral
    sequence (right foot, right fist, left foot, left fist, a quarter cycle apart), the weight dropping onto each fist
    as it lands (the shoulders dip, the jaw drops with the effort), the shoulders rolling and swinging forward with the
    reaching arm, the hips lower and swaying over the planted foot, the head low, thrust forward and steady."""
    p = (t / WALK_T) % 1.0
    tab = _knuckle_table()['walk']
    x = p * KNUCKLE_N
    i = int(x) % KNUCKLE_N
    j = (i + 1) % KNUCKLE_N
    k = x - int(x)
    return _arms(_knuckle_body(p), {sd: tab[sd][i] * (1 - k) + tab[sd][j] * k for sd in 'RL'})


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


THROW_AT = 1.2
DIG_AT = 0.42                 # the club bites into the floor (AbThrow throws up grit then: DIG_AT / THROW_AT of its wind-up)
THROW_LEN = 1.8


HELD_SIZE = 2.2               # the torn-out crystal's size in the fists (x the amethyst as built)


def throw(t):
    """Heaves a boulder of crystal over its head with both clubs (Drayton, Dec 21 2026: "the throw animation is
    particularly bad"; he approved the storyboard /mnt/project-files/opalbuster-3d/v12_throw_storyboard.png): it plants a
    foot and stoops, both clubs bite into the floor (DIG_AT), it rips the crystal up with a jerk, straightens hauling it
    up its chest to over its head and arches back, then whips it down and forward, letting go at THROW_AT out in front,
    and follows through bent over with its weight on the front foot before it settles."""
    f = _throw_keys(t)
    held = ramp(t, 0.44, 0.56) * (0.0 if t >= THROW_AT else 1.0)
    # HeldShard rests at scale 0.001 (hidden) and a clip's scale multiplies that
    f['HeldShard'] = {'s': (max(held * HELD_SIZE * 1000.0, 1.0),) * 3}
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


# ---------------------------------------------------------------- the Rampage and the Wrecker (Dec 20 2026)
# Posed from keys: each key is (time, pose, curve into it). A pose names only what moves; the rest is at rest.
# Channels: hips (xyz m), hips_r, torso, head (xyz deg), jaw, arm_r, arm_l (xyz deg), fore_r, fore_l (deg),
# foot_r, foot_l ((dy, dz) m from the ankle's rest spot, pitch deg).
REST = {'hips': (0, 0, 0), 'hips_r': (0, 0, 0), 'torso': (2, 0, 0), 'head': (0, 0, 0), 'jaw': 2.0, 'arm_r': (0, 0, 0),
        'arm_l': (0, 0, 0), 'fore_r': -3.0, 'fore_l': -3.0, 'foot_r': (0, 0, 0), 'foot_l': (0, 0, 0)}


def _mix(a, b, k):
    if isinstance(a, tuple):
        return tuple(lerp(x, y, k) for x, y in zip(a, b))
    return lerp(a, b, k)


def keyed(keys):
    """fn(t) from [(time, pose, curve)], curve 'ease' (smooth), 'snap' (accelerating: a blow) or 'out' (fast then
    settling). Each pose carries over what it doesn't name from the pose before."""
    full = []
    cur = dict(REST)
    for tk, pose, curve in keys:
        cur = {**cur, **pose}
        full.append((tk, dict(cur), curve))

    def fn(t):
        if t <= full[0][0]:
            q = full[0][1]
        elif t >= full[-1][0]:
            q = full[-1][1]
        else:
            for (t0, a, _), (t1, b, curve) in zip(full, full[1:]):
                if t0 <= t <= t1:
                    x = clamp01((t - t0) / max(t1 - t0, 1e-6))
                    k = x * x if curve == 'snap' else (1 - (1 - x) ** 2 if curve == 'out' else ease(x))
                    q = {c: _mix(a[c], b[c], k) for c in a}
                    break
        f = base_pose(hips=q['hips'], hips_r=q['hips_r'], torso=q['torso'], head=q['head'], jaw=q['jaw'],
                      arm_r=q['arm_r'], arm_l=q['arm_l'], fore_r=(q['fore_r'], 0, 0), fore_l=(q['fore_l'], 0, 0))
        fr, fl = q['foot_r'], q['foot_l']
        legs(f, f['Hips']['t'], at('R', fr[0], fr[1]), at('L', fl[0], fl[1]), fr[2], fl[2])
        return f
    return fn


# The Rampage's timeline (ab_rampage.gd's constants: keep them in step). The overhead slam lands at R_SLAM, the low
# sweep runs R_LOW..+R_SWEEP (the left club, from its own side across to its right), the haymaker R_HIGH..+R_SWEEP
# (the right club, from its right side across), then it overbalances and the game plays `stunned`.
# the throw (see `throw`): plant and stoop, clubs into the floor, rip, haul up the chest, overhead and arched back,
# whip down to the release, follow through, settle
_throw_keys = keyed([
    (0.0, {}, 'ease'),
    (0.3, {'hips': (0, -0.3, 0.12), 'torso': (42, 0, 0), 'head': (-34, 0, 0), 'jaw': 10, 'arm_r': (-40, 0, -6),
           'arm_l': (-40, 0, 6), 'fore_r': -18, 'fore_l': -18, 'foot_l': (0, 0.25, 0), 'foot_r': (0, -0.05, 0)}, 'ease'),
    (DIG_AT, {'hips': (0, -0.36, 0.15), 'torso': (48, 0, 0), 'arm_r': (-28, 0, -4), 'arm_l': (-28, 0, 4),
              'fore_r': -4, 'fore_l': -4, 'jaw': 16}, 'snap'),
    (0.56, {'hips': (0, -0.3, 0.1), 'torso': (40, 0, 0), 'head': (-30, 0, 0), 'arm_r': (-46, 0, -24), 'arm_l': (-46, 0, 24),
            'fore_r': -14, 'fore_l': -14, 'jaw': 24}, 'out'),
    (0.82, {'hips': (0, -0.12, 0.02), 'torso': (6, 0, 0), 'head': (-6, 0, 0), 'jaw': 12, 'arm_r': (-100, 0, -40),
            'arm_l': (-100, 0, 40), 'fore_r': -60, 'fore_l': -60}, 'ease'),
    (1.04, {'hips': (0, -0.05, -0.08), 'torso': (-20, 0, 0), 'head': (14, 0, 0), 'jaw': 30, 'arm_r': (-184, 0, -34),
            'arm_l': (-184, 0, 34), 'fore_r': -42, 'fore_l': -42, 'foot_r': (0, -0.12, 0)}, 'ease'),
    (1.12, {'torso': (-24, 0, 0), 'arm_r': (-192, 0, -34), 'arm_l': (-192, 0, 34), 'hips': (0, -0.07, -0.1)}, 'ease'),
    (THROW_AT, {'hips': (0, -0.22, 0.24), 'torso': (40, 0, 0), 'head': (-28, 0, 0), 'jaw': 28, 'arm_r': (-70, 0, -36),
                'arm_l': (-70, 0, 36), 'fore_r': -10, 'fore_l': -10, 'foot_l': (0, 0.45, 0), 'foot_r': (0.06, -0.2, -20)},
     'snap'),
    (1.45, {'hips': (0, -0.3, 0.28), 'torso': (50, 0, 0), 'head': (-36, 0, 0), 'jaw': 10, 'arm_r': (-22, 0, 4),
            'arm_l': (-22, 0, -4), 'fore_r': -4, 'fore_l': -4}, 'out'),
    (THROW_LEN, {'hips': (0, 0, 0.05), 'torso': (2, 0, 0), 'head': (0, 0, 0), 'jaw': 2, 'arm_r': (0, 0, 0),
                 'arm_l': (0, 0, 0), 'fore_r': -3, 'fore_l': -3, 'foot_l': (0, 0.2, 0), 'foot_r': (0, 0, 0)}, 'ease'),
])

R_SLAM = 1.2                  # WIND_STD
R_GAP = 0.9                   # WIND_QUICK: one blow's end to the next one's start
R_SWEEP = 0.42
R_LOW = R_SLAM + R_GAP
R_HIGH = R_LOW + R_SWEEP + R_GAP
R_END = R_HIGH + R_SWEEP
RAMPAGE_T = R_END + 0.7

rampage = keyed([
    (0.0, {}, 'ease'),
    # the right club goes up over its head; the left hangs back for balance
    (0.95, {'hips': (0, 0.05, -0.04), 'torso': (-12, -8, 0), 'head': (10, -4, 0), 'jaw': 18, 'arm_r': (-168, 0, 8),
            'fore_r': -28, 'arm_l': (16, 0, 10), 'foot_r': (0, -0.1, 0)}, 'ease'),
    (R_SLAM - 0.06, {'hips': (0, 0.07, -0.06), 'torso': (-16, -6, 0), 'arm_r': (-176, 0, 10), 'fore_r': -34}, 'ease'),
    # ...and comes down in front of it, into the floor
    (R_SLAM, {'hips': (0, -0.26, 0.14), 'torso': (34, 10, 0), 'head': (-24, -6, 0), 'jaw': 6, 'arm_r': (-52, 0, 40),
              'fore_r': -4, 'arm_l': (22, 0, 12), 'foot_r': (0, 0.05, 0)}, 'snap'),
    (R_SLAM + 0.22, {'hips': (0, -0.29, 0.15), 'torso': (36, 5, 0)}, 'out'),
    # wrenched out, the body turns to its left and the left club drops low behind it
    (R_LOW - 0.12, {'hips': (0, -0.2, 0.05), 'hips_r': (0, 12, 0), 'torso': (22, 32, -4), 'head': (-14, -24, 0),
                    'jaw': 12, 'arm_r': (-60, -10, -6), 'fore_r': -18, 'arm_l': (-30, 50, 2), 'fore_l': -14,
                    'foot_r': (0, 0, 0), 'foot_l': (0, -0.08, 0)}, 'ease'),
    (R_LOW, {'hips_r': (0, 14, 0), 'torso': (26, 36, -4), 'arm_l': (-32, 56, 2)}, 'ease'),
    # the low sweep: across to its right, skimming the floor
    (R_LOW + R_SWEEP, {'hips': (0, -0.28, 0.1), 'hips_r': (0, -26, 0), 'torso': (32, -52, 4), 'head': (-20, 30, 0),
                       'jaw': 16, 'arm_r': (-20, -20, -10), 'fore_r': -10, 'arm_l': (-38, -105, -4), 'fore_l': -6,
                       'foot_l': (0, 0.04, 0)}, 'ease'),
    # the right club rears up high on its right side, the body coiled that way
    (R_HIGH - 0.15, {'hips': (0, -0.1, 0.0), 'hips_r': (0, -16, 0), 'torso': (14, -40, -6), 'head': (-10, 26, 0),
                     'jaw': 20, 'arm_r': (-62, -88, -14), 'fore_r': -14, 'arm_l': (-6, 0, 10), 'fore_l': -8,
                     'foot_r': (0, -0.12, 0), 'foot_l': (0, 0.06, 0)}, 'ease'),
    (R_HIGH, {'torso': (14, -44, -6), 'arm_r': (-62, -96, -14), 'fore_r': -16}, 'ease'),
    # the haymaker: back across at head height
    (R_END, {'hips': (0, -0.14, 0.1), 'hips_r': (0, 18, 0), 'torso': (20, 42, 6), 'head': (-12, -22, 0), 'jaw': 10,
             'arm_r': (-58, 85, 0), 'fore_r': -8, 'arm_l': (10, 0, 14), 'foot_r': (0, 0.08, 0)}, 'ease'),
    # ...and it overbalances: the swing carries it round, it stumbles and sags into its daze
    (R_END + 0.25, {'hips': (0, -0.14, 0.12), 'hips_r': (0, 24, -4), 'torso': (20, 52, 10), 'head': (14, -10, -10),
                    'arm_r': (-50, 74, 6), 'fore_r': -6, 'foot_r': (0.12, 0.2, -10)}, 'out'),
    (RAMPAGE_T, {'hips': (0, -0.1, 0.0), 'hips_r': (0, 0, -3), 'torso': (17, 0, 0), 'head': (26, 0, -6), 'jaw': 22,
                 'arm_r': (8, 0, -3), 'fore_r': 4, 'arm_l': (10, 0, 3), 'fore_l': 6, 'foot_r': (0, 0.06, 0),
                 'foot_l': (0, -0.04, 0)}, 'ease'),
])

_TIP = {}


def _club_tip(side):
    """The club's far end in its Fore node's own space (the mesh point furthest from the shoulder at rest)."""
    if side not in _TIP:
        W = fk(_root(), {})
        pts = _MESH_PTS['Fore' + side] @ W['Fore' + side].T
        sh = W['Shoulder' + side][:3, 3]
        far = pts[np.argmax(np.linalg.norm(pts[:, :3] - sh, axis=1))]
        _TIP[side] = np.linalg.inv(W['Fore' + side]) @ far
    return _TIP[side]


def aim_club(f, side, target, pull=0.002):
    """Turn the shoulder so the club's far end reaches `target` (model space, metres), staying near the keyed angles
    (`pull`) so the solution doesn't flip between frames."""
    from scipy.optimize import minimize
    key = 'Shoulder' + side
    r0 = np.asarray(f[key]['r'], float)
    tip = _club_tip(side)
    goal = np.asarray(target, float)

    def cost(r):
        g = {**f, key: {**f[key], 'r': tuple(r)}}
        p = (fk(_root(), g)['Fore' + side] @ tip)[:3]
        return float(np.sum((p - goal) ** 2)) + pull * float(np.sum(((r - r0) / 10.0) ** 2))
    best = minimize(cost, r0, method='Nelder-Mead', options={'xatol': 0.2, 'fatol': 1e-6, 'maxiter': 600})
    f[key] = {**f[key], 'r': tuple(best.x)}
    return f


def _on_ring(bearing, dist, y):
    b = math.radians(bearing)
    return (dist * math.sin(b), y, dist * math.cos(b))


def _blend_arm(f, side, solved, k):
    key = 'Shoulder' + side
    f[key] = {**f[key], 'r': tuple(lerp(a, b, k) for a, b in zip(f[key]['r'], solved[key]['r']))}
    return f


_rampage_keys = rampage
SWEEP_HALF = 80.0             # the clubs' sweeps, degrees either side (the game's W_HALF is 75; the club draws past it)
GAME_SCALE = 1.25             # the scene's model_scale (the threat pass made it bigger): the sweeps' heights are the game's
                              # (feet clear the low one at 0.4 m, the high one passes at 1.7 m), so they're divided by it


def rampage(t):
    """The Rampage (ab_rampage.gd): the overhead slam into the floor in front, the low sweep with the left club, the
    haymaker with the right; the clubs' ends are put on their paths (aim_club), the keys pose the body round them."""
    f = _rampage_keys(t)
    lead = 0.12
    if R_SLAM - 0.04 <= t <= R_SLAM + 0.5:                       # the slam's club in the floor in front of it
        k = clamp01((t - (R_SLAM - 0.04)) / 0.04) * (1 - ramp(t, R_SLAM + 0.3, R_SLAM + 0.5))
        f = _blend_arm(f, 'R', aim_club(dict(f), 'R', _on_ring(-8, 1.9, 0.08)), k)
    if R_LOW - lead <= t <= R_LOW + R_SWEEP + 0.3:               # low: from its left across to its right, at the shins
        u = ease((t - R_LOW) / R_SWEEP)
        k = clamp01((t - (R_LOW - lead)) / lead) * (1 - ramp(t, R_LOW + R_SWEEP, R_LOW + R_SWEEP + 0.3))
        b = lerp(SWEEP_HALF, -SWEEP_HALF, u) + (12 * (1 - clamp01((t - (R_LOW - lead)) / lead)) if t < R_LOW else 0)
        f = _blend_arm(f, 'L', aim_club(dict(f), 'L', _on_ring(b, 1.95, 0.4 / GAME_SCALE)), k)
    if R_HIGH - lead <= t <= R_END + 0.25:                       # high: from its right across to its left, head height
        u = ease((t - R_HIGH) / R_SWEEP)
        k = clamp01((t - (R_HIGH - lead)) / lead) * (1 - ramp(t, R_END, R_END + 0.25))
        b = lerp(-SWEEP_HALF, SWEEP_HALF, u)
        f = _blend_arm(f, 'R', aim_club(dict(f), 'R', _on_ring(b, 2.15, 1.7 / GAME_SCALE)), k)
    return f


WRECK_AT = 2.0                # WIND_HEAVY: the Wrecker charge launches (strike_at)
_wreck_keys = keyed([
    (0.0, {}, 'ease'),
    # rears up and bellows, clubs spread wide
    (0.55, {'hips': (0, 0.08, -0.06), 'torso': (-20, 0, 0), 'head': (-30, 0, 0), 'jaw': 34, 'arm_r': (-55, 0, -70),
            'arm_l': (-55, 0, 70), 'fore_r': -50, 'fore_l': -50}, 'out'),
    (0.85, {'torso': (-22, 0, 0), 'head': (-34, 0, 0), 'jaw': 36, 'arm_r': (-60, 0, -76), 'arm_l': (-60, 0, 76)}, 'ease'),
    # drops low like a bull, head down, clubs planted in front
    (1.15, {'hips': (0, -0.24, 0.06), 'torso': (30, -6, 0), 'head': (-28, 6, 0), 'jaw': 12, 'arm_r': (-36, 0, -10),
            'arm_l': (-36, 0, 10), 'fore_r': -24, 'fore_l': -24, 'foot_l': (0, 0.14, 0)}, 'out'),
    (1.85, {'hips': (0, -0.26, 0.08), 'torso': (32, -8, 0)}, 'ease'),
    (WRECK_AT, {'hips': (0, -0.16, 0.18), 'torso': (36, -10, 0), 'head': (-22, 8, 0), 'arm_r': (-10, 0, -8),
                'arm_l': (-50, 0, 10)}, 'snap'),
])


def wreck_windup(t):
    """The Wrecker charge's wind-up (the breaker; strike_at WRECK_AT): it rears up and bellows, drops low with its head
    down, scrapes its right foot back twice, and launches."""
    f = _wreck_keys(t)
    scrape = bump(t, 1.2, 1.48) + bump(t, 1.52, 1.8)
    legs(f, f['Hips']['t'], at('R', 0.06 * scrape, -0.34 * scrape), at('L', 0, 0.14 * ramp(t, 0.85, 1.15)),
         -16 * scrape, 0)
    f['Jaw'] = {'r': (f['Jaw']['r'][0] + 6 * scrape, 0, 0)}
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
         ('slam', 1.7, slam), ('throw', THROW_LEN, throw), ('stunned', 1.6, stunned), ('leap_windup', 0.8, leap_windup),
         ('leap_air', 0.6, leap_air), ('land', 0.6, land), ('die', 2.2, die), ('die_heavy', 1.6, die_heavy),
         ('rampage', RAMPAGE_T, rampage), ('wreck_windup', WRECK_AT + 0.1, wreck_windup)]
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
