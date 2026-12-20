"""Toad Leaper in 3D, built from the sprite's own art (frame 0 of `assets/sprites/toad_leaper.png`).

    python3 tools/models/toad_rig.py [out_dir]        (needs numpy, Pillow, scipy and scikit-image)

Writes toad_leaper.glb (default: assets/models/enemies/).

The sprite is a front three-quarter drawing, so the model is that drawing given depth. Each part of the drawing
(the body, each arm, each hind foot) is turned into a solid: thick in the middle of its outline and thin at its
edge, like a balloon blown up inside it, in a grid of small cubes one sprite pixel wide. The body also gets what
the drawing can't show: a back that slopes down and away to the rump, and the folded hind legs at its sides. Each
solid is smoothed and skinned over (marching cubes), and the drawing is projected onto it from the front, so from
the front it is the sprite, and turned it is a rounded toad. Faces turned too far from the viewer to carry the
drawing, and the back, take a skin tile cut from the drawing's flank.

It is one skinned mesh on a skeleton, so it bends instead of turning like cut-outs:
    Body                the whole toad: where it is and how it leans
      Hips, Chest       the lower and upper body (the skin blends between them, so the trunk bends and squashes)
      Belly             a soft lump on the front that lags behind the body's movement
      Jaw               the lower lip: a cover of skin over the drawing's open maw, which drops to open the mouth
      ArmR > ForeR > HandR, ArmL > ForeL > HandL        (R is the lit arm on the viewer's right, +X)
    FootR, FootL        the hind feet, which stay on the ground while the body moves over them

The model faces +Z with its origin on the floor. Clips (game names in brackets): idle, walk, tongue [tongue],
hop_windup [charge_windup], hop_air [charge], land [land], swipe [swipe], stunned.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage
from scipy.spatial import cKDTree
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, Rx, Ry, Rz, mat_to_quat, write_glb
from sandstone_enemies import wave

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'toad_leaper.png')
FRAMES = 21
M_PER_PX = 0.028              # the sprite's pixel_size in the scene: the model is the size the sprite was
GROUND = 114.0                # sprite row the feet stand on
CX = 64.0                     # sprite x at the model's x = 0
OUTLINE = 0.02                # hull outline, metres
Z_LO, Z_HI = -74, 46          # depth of the cube grid, in sprite pixels (+ toward the viewer)
CELL = 2                      # the skin is wrapped at this many pixels a cell

# ---- the parts, as polygons in sprite pixels (x right, y down)
ARM_R = [(86, 59), (93, 61), (99, 68), (105, 76), (106, 84), (106, 100), (105, 108), (109, 116), (99, 116), (91, 113),
         (90, 109), (93, 105), (93, 97), (92, 90), (90, 84), (88, 81), (88, 77), (86, 76), (85, 68)]
ARM_L = [(24, 62), (31, 60), (36, 66), (37, 78), (36, 90), (38, 98), (37, 104), (38, 113), (21, 113), (22, 104), (20, 92),
         (18, 84), (18, 72)]
LEG_L = [(38, 90), (47, 95), (53, 102), (59, 109), (59, 114), (38, 114)]
LEG_R = [(66, 101), (72, 98), (80, 96), (86, 99), (90, 106), (90, 114), (69, 114), (66, 108)]
BODY_HULL = [(24, 64), (30, 48), (38, 33), (48, 22), (60, 18), (80, 17), (87, 28), (88, 42), (92, 58), (93, 75), (88, 90),
             (78, 98), (60, 100), (45, 99), (32, 92), (25, 80)]       # the body, carried on behind the limbs
TILE = (27, 40, 55, 68)       # x0, y0, x1, y1 of the flank patch used as the skin tile
STEEP = 0.38                  # faces turned further than this from the viewer or from behind (normal z) take the skin tile
MOUTH = [(60, 29), (76, 27), (82, 35), (82, 56), (77, 70), (66, 75), (58, 67), (55, 48), (56, 36)]
JAW_GROW = 3                  # the jaw covers the maw and this many pixels round it (the teeth)
JAW_DROP = 0.86               # how much of its height the jaw gives up when the mouth is wide open
LIP_DARK = (22, 30, 14)       # the closed mouth's lip line
# the folded hind legs, as a sitting toad carries them: the thigh runs from the hip at the back forward to the knee
# beside the belly, and the shin folds back from the knee to the ankle. Each: |x| from centre, y, z; then a radius.
# The long foot lies forward along the ground from the ankle and ENDS in the drawing's own foot (J_FOOT), so the
# feet under the belly are the hind legs' toes: with a separate foot at the back it read as six legs (Drayton).
HIP, KNEE, ANKLE = (20.0, 90.0, -46.0), (35.0, 87.0, -8.0), (31.0, 106.0, -36.0)
THIGH_R, SHIN_R, FOOT_R = 12.0, 8.0, 5.5
RUMP = (100.0, -36.0, 27.0, 13.5, 26.0)   # the underside at the back, resting on the ground: y, z, then its three radii
# the side view, which the drawing doesn't show: at each row of the sprite, how far the middle of the body stands
# out in front (the snout, the throat, the belly) and how far it runs back (the hump behind the head, the long
# back sloping down to a low rump). Rows between are interpolated. (row, front, back), in sprite pixels.
PROFILE = [(17, 9, 9), (24, 17, 20), (32, 23, 31), (45, 25, 45), (60, 24, 56), (78, 23, 63), (92, 19, 63), (100, 12, 56)]
LIFT_ROWS = 28                # the legs and lower sides are painted from this many rows higher up the drawing
SIDE_BAND = 16                # the sides are painted from this many pixels of the drawing in from its edge
EYE_GLOW, MAW_GLOW = 1.6, 0.6  # how strongly the eyes, and the back of the open mouth, glow in the dark
EYES = [(56.0, 25.0), (82.0, 22.0)]   # the eyes stand up out of the head as domes this wide
EYE_R = 6.0
SPINE = 2.5                   # height of the ridge down the middle of the back
WARTS = 34                    # painted on the back

# ---- the skeleton, in sprite pixels (x, y, z)
J_HIPS = (64, 96, -18)
J_CHEST = (64, 60, 0)
J_BELLY = (64, 90, 10)
J_ARM = {'R': (91, 65, 5), 'L': (28, 65, 4)}
J_FORE = {'R': (98, 88, 10), 'L': (28, 88, 9)}
J_HAND = {'R': (101, 106, 14), 'L': (29, 104, 13)}
J_TIP = {'R': (102, 114, 16), 'L': (29, 112, 15)}          # where the hand meets the ground
J_FOOT = {'R': (79, 108, 12), 'L': (48, 108, 11)}
ARM_Z = (62.0, 4.0, 114.0, 15.0)   # an arm's depth runs from the shoulder (row, z) forward to the hand (row, z)
SIGN = {'R': 1.0, 'L': -1.0}


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def bump(t, a, b):
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a)) ** 2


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


def px(pt):
    """Sprite pixels (x, y, z) -> model metres."""
    return np.array([(pt[0] - CX) * M_PER_PX, (GROUND - pt[1]) * M_PER_PX, (pt[2] if len(pt) > 2 else 0.0) * M_PER_PX])


# ===================================================================== solids
def solid_of(mask, front, back, z0=0.0):
    """The cubes of a part: at each of its pixels, from `back` px behind z0 to `front` px in front of it."""
    zc = (np.arange(Z_LO, Z_HI) + 0.5)[None, None, :]
    f = (np.zeros(mask.shape) + z0 + front)[..., None]
    b = (np.zeros(mask.shape) + z0 - back)[..., None]
    return mask[..., None] & (zc < f) & (zc > b)


def skin_of(cubes, soften=0.9):
    """Smooth a solid and wrap it: vertices (n,3) in sprite pixels (x, y, z) and triangles (m,3), facing out."""
    vol = ndimage.gaussian_filter(np.pad(cubes, 4).astype(np.float32), soften)
    k = CELL                                                    # wrap it at CELL pixels a cell: fewer, larger triangles
    sy, sx, sz = (n // k * k for n in vol.shape)
    vol = vol[:sy, :sx, :sz].reshape(sy // k, k, sx // k, k, sz // k, k).mean((1, 3, 5))
    v, f, _, _ = measure.marching_cubes(vol, 0.5)
    v = v * k + (k - 1) / 2.0                                    # cell centres, back in pixels of the padded grid
    v = np.stack([v[:, 1] - 4 + 0.5, v[:, 0] - 4 + 0.5, v[:, 2] - 4 + Z_LO + 0.5], 1)
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    if np.einsum('ij,ij->i', a, np.cross(b, c)).sum() > 0:        # px space is left-handed (y down): keep it facing out in metres
        f = f[:, ::-1]
    return v, f


# ===================================================================== the toad
def toad_leaper():
    sheet = Image.open(SPRITE).convert('RGBA')
    fw = sheet.size[0] // FRAMES
    art = np.asarray(sheet.crop((0, 0, fw, sheet.size[1])))
    h, w = art.shape[:2]
    rgb, solid = art[..., :3], art[..., 3] > 127
    luma = rgb.astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32)
    rows = np.arange(h)[:, None] + np.zeros((1, w))

    # ---- who owns which pixel
    arm = {'R': poly_mask(ARM_R, w, h) & solid, 'L': poly_mask(ARM_L, w, h) & solid}
    foot = {'L': poly_mask(LEG_L, w, h) & solid & ~arm['L'], 'R': poly_mask(LEG_R, w, h) & solid & ~arm['R']}
    limbs = arm['R'] | arm['L'] | foot['L'] | foot['R']
    body = (solid & ~limbs) | (poly_mask(BODY_HULL, w, h) & solid)

    # ---- textures: the drawing for the limbs; the drawing with the limbs painted out for the body; a skin tile.
    # The sprite's own black outline is taken off (those pixels take their neighbours' colour): on a solid shape
    # it would smear into a black band down the sides. The model gets the same hull outline as the other 3D enemies.
    inner = ndimage.binary_erosion(solid)
    line = solid & ~inner & (luma < 30)
    limb_tex = spread(rgb, solid & ~line)
    body_tex = spread(rgb, solid & ~limbs & ~line)
    tile = body_tex[TILE[1]:TILE[3], TILE[0]:TILE[2]]
    # made to repeat without a seam: the patch is cross-faded with itself shifted by half, so its own edges fall where
    # the other copy shows, then put back into the drawing's colours
    n = tile.shape[0]
    fade = np.clip(1.6 * (1 - np.abs(np.arange(n) + 0.5 - n / 2) / (n / 2)), 0, 1)
    fade = (fade[:, None] * fade[None, :])[..., None]
    tile = tile * fade + np.roll(tile, (n // 2, n // 2), (0, 1)) * (1 - fade)
    skin_pal = np.unique(body_tex[TILE[1]:TILE[3], TILE[0]:TILE[2]].reshape(-1, 3), axis=0).astype(np.float32)
    tile = skin_pal[((tile.reshape(-1, 1, 3) - skin_pal[None]) ** 2).sum(2).argmin(1)].reshape(n, n, 3).astype(np.uint8)
    to_img = lambda a: Image.fromarray(np.dstack([a, np.full(a.shape[:2], 255, np.uint8)]).astype(np.uint8), 'RGBA')
    m_limb = Material('toad_art', to_img(limb_tex), rough=0.9)
    m_body = Material('toad_art_body', to_img(body_tex), rough=0.9)
    m_skin = Material('toad_skin', to_img(tile), rough=0.9)

    # ---- the body: the drawing blown up, the maw pushed in, and behind it a back sloping down to the rump
    relief = blur(luma - blur(luma, 6), 1) / 255.0 * 5.0            # painted folds and highlights, as a little relief
    mouth = poly_mask(MOUTH, w, h) & solid & (luma < 42)
    hollow = balloon(mouth, 7.0) * 2.0
    swell = balloon(body, 30.0)
    prof = np.array(PROFILE, float)
    bulge = swell / 30.0 * np.interp(rows, prof[:, 0], prof[:, 1])
    cols = np.arange(w)[None, :] + np.zeros((h, 1))
    ridge = SPINE * np.exp(-((cols + 0.5 - CX) / 3.0) ** 2) * sstep(rows, 30, 45) * (1 - sstep(rows, 85, 98))
    back = swell / 30.0 * np.interp(rows, prof[:, 0], prof[:, 2]) + ridge
    body_cubes = solid_of(body, bulge + np.where(mouth, -hollow, relief), back)
    yy, xx, zz = np.meshgrid(np.arange(h) + 0.5, np.arange(w) + 0.5, np.arange(Z_LO, Z_HI) + 0.5, indexing='ij')

    def toe_of(sd):                 # where a hind leg's long foot meets the drawing's foot
        return (J_FOOT[sd][0], 109.0, J_FOOT[sd][2] - 3.0)

    def capsule(a, b, r):
        a, b = np.array(a, float), np.array(b, float)
        ab = b - a
        t = np.clip(((xx - a[0]) * ab[0] + (yy - a[1]) * ab[1] + (zz - a[2]) * ab[2]) / (ab @ ab), 0, 1)
        return (xx - a[0] - t * ab[0]) ** 2 + (yy - a[1] - t * ab[1]) ** 2 + (zz - a[2] - t * ab[2]) ** 2 < r * r
    for sgn in (-1, 1):
        side = lambda p: (CX + sgn * p[0], p[1], p[2])
        TOE = toe_of('R' if sgn > 0 else 'L')
        TOE = (abs(TOE[0] - CX), TOE[1], TOE[2])
        body_cubes |= (capsule(side(HIP), side(KNEE), THIGH_R) | capsule(side(KNEE), side(ANKLE), SHIN_R)
                       | capsule(side(ANKLE), side(TOE), FOOT_R)) & (yy < GROUND)
    body_cubes |= (((xx - CX) / RUMP[2]) ** 2 + ((yy - RUMP[0]) / RUMP[3]) ** 2 + ((zz - RUMP[1]) / RUMP[4]) ** 2 < 1) & (yy < GROUND)
    for ex, ey in EYES:                                             # the eyes, standing up out of the head
        ez = bulge[int(ey), int(ex)] - 1.0
        body_cubes |= ((xx - ex) ** 2 + (yy - ey) ** 2 + ((zz - ez) / 1.2) ** 2 < EYE_R ** 2) & body[..., None]
    del yy, xx, zz

    # ---- the lower jaw: the drawing only has the mouth gaping, so the closed mouth is made here. A cover of skin
    # over the maw (teeth included), with the lip line along its top. It is hinged at the bottom of the mouth: to
    # open, it drops and bunches up there as the lower lip, and the drawing's own maw and teeth show behind it.
    jaw = ndimage.binary_dilation(mouth, iterations=JAW_GROW) & body & ~limbs
    around = spread(body_tex, body & ~limbs & ~jaw & (luma >= 42))    # the skin round the mouth, carried across it
    base = np.dstack([blur(around[..., c], 14) for c in range(3)])
    th, tw = tile.shape[:2]
    grain = np.tile(tile.astype(np.float32) - tile.reshape(-1, 3).mean(0), (h // th + 1, w // tw + 1, 1))[:h, :w]
    jaw_tex = np.clip(base + grain * 0.7, 0, 255)
    pal = np.unique(rgb[body & ~limbs & (luma >= 42)].reshape(-1, 3), axis=0).astype(np.float32)   # the drawing's own colours
    near = ((jaw_tex[jaw][:, None, :] - pal[None]) ** 2).sum(2).argmin(1)
    jaw_tex[jaw] = pal[near]
    above = np.pad(jaw, ((1, 0), (0, 0)))[:-1]
    above2 = np.pad(jaw, ((2, 0), (0, 0)))[:-2]
    jaw_tex[jaw & ~(above & above2)] = LIP_DARK
    m_jaw = Material('toad_jaw', to_img(jaw_tex), rough=0.9)

    # ---- the back: the drawing can't show it, so it is the drawing's own skin seen from behind, with the same folds
    # and the same light on the same side, the face painted out, and a spine and warts painted in
    face = ndimage.binary_dilation(poly_mask(MOUTH, w, h), iterations=5)
    for ex, ey in EYES:
        face |= (cols - ex) ** 2 + (rows - ey) ** 2 < (EYE_R + 2) ** 2
    plain = spread(body_tex, ~face & ~(luma < 42))
    plain = np.dstack([blur(plain[..., c], 10) for c in range(3)]) + grain * 0.8
    back_tex = body_tex.astype(np.float32)
    back_tex[face] = pal[((plain[face][:, None, :] - pal[None]) ** 2).sum(2).argmin(1)]
    shade = np.argsort(pal @ np.array([0.3, 0.59, 0.11], np.float32))          # the drawing's colours, dark to light
    dark, lite = pal[shade[len(shade) // 6]], pal[shade[len(shade) * 3 // 5]]
    rng = np.random.RandomState(7)
    for y in range(24, 96):                                          # the spine: a lit edge beside a dark one
        x = int(CX + 1.2 * math.sin(y * 0.35))
        back_tex[y, x] = dark
        if y % 4 == 0:
            back_tex[y, x + 1] = lite
    spots = np.argwhere(body & ~limbs & (swell > 6))
    for y, x in spots[rng.choice(len(spots), WARTS, replace=False)]:
        if abs(x - CX) < 4:
            continue
        back_tex[y, x:x + 2] = lite; back_tex[y + 1, x:x + 2] = dark
    # ---- the sides: painted from the drawing's own flank on that side, row for row, so the folds run round the body
    # at the same height and the lit side stays lit. Going back along the side, it reads the drawing inward from its
    # edge for SIDE_BAND pixels, then back out again, and so on.
    depth_n = Z_HI - Z_LO
    hop = np.arange(depth_n) % (2 * SIDE_BAND)
    hop = np.where(hop < SIDE_BAND, hop, 2 * SIDE_BAND - 1 - hop)
    has = body.any(1)
    row_of = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)[0]   # nearest row with body
    # the bottom rows of the drawing are the shadow under the belly: the legs and lower sides, which stand out in the
    # open, are painted from the flank above them instead
    ys = np.arange(h)
    row_of = row_of[np.clip(np.round(ys - LIFT_ROWS * sstep(ys, 78, 90)).astype(int), 0, h - 1)]
    side_tex = {}
    for sd in 'RL':
        img = np.zeros((h, depth_n, 3), np.float32)
        for y in range(h):
            xs = np.nonzero(body[row_of[y]])[0]
            cols_ = (xs.max() - 2 - hop) if sd == 'R' else (xs.min() + 2 + hop)
            img[y] = back_tex[row_of[y], np.clip(cols_, 0, w - 1)]
        side_tex[sd] = Material('toad_side_' + sd.lower(), to_img(img), rough=0.9)

    # ---- what glows: the eyes, and the back of the throat (seen only when the mouth opens)
    eye_px = np.zeros((h, w), bool)
    for ex, ey in EYES:
        eye_px |= ((cols + 0.5 - ex) ** 2 + (rows + 0.5 - ey) ** 2 < 2.6 ** 2) & (luma > 100)   # only the eye's own glint: a wider net lit the brow highlight beside it, which read as a second eye (Drayton)
    eye_px = ndimage.binary_dilation(eye_px)
    deep = (balloon(mouth, 7.0) / 7.0) ** 2
    maw_tex = body_tex.astype(np.float32) * (1 - deep[..., None]) + pal[shade[-1]] * 0.4 * deep[..., None]
    m_eye = Material('toad_eye', to_img(body_tex), rough=0.5, emissive=(EYE_GLOW,) * 3, emissive_tex=True)
    m_maw = Material('toad_maw', to_img(maw_tex), rough=0.9, emissive=(MAW_GLOW,) * 3, emissive_tex=True)

    # what stands outside the drawing's body (the hind legs) takes the skin tile, in the body's shade beside it
    # what stands outside the drawing's body (the hind legs, the rump) is painted from the drawing beside it: each
    # row carries on past the body's edge as its own mirror image, so the lit side stays lit
    mirror = np.zeros((h, w), int)
    for y in range(h):
        xs = np.nonzero(body[row_of[y]])[0]
        xl, xr = xs.min() + 1, xs.max() - 1
        xi = np.arange(w)
        mirror[y] = np.clip(np.where(xi > xr, 2 * xr - xi, np.where(xi < xl, 2 * xl - xi, xi)), xl, xr)
    beyond = back_tex[row_of[:, None], mirror]
    body_tex = np.where(body[..., None], body_tex, beyond)
    lifted = np.clip(np.round(ys - LIFT_ROWS * sstep(ys, 78, 90)).astype(int), 0, h - 1)
    back_tex = np.where(body[..., None], back_tex[lifted], beyond)    # the low back is out in the open too
    m_body = Material('toad_art_body', to_img(body_tex), rough=0.9)
    m_back = Material('toad_back', to_img(np.clip(back_tex, 0, 255)), rough=0.9)
    jaw_cubes = solid_of(jaw, bulge + 2.2 + balloon(jaw, 6.0) * 0.45, 0.0)

    # ---- the limbs: each blown up on its own, the arms running forward from the shoulder to the hand
    arm_z = ARM_Z[1] + (ARM_Z[3] - ARM_Z[1]) * np.clip((rows - ARM_Z[0]) / (ARM_Z[2] - ARM_Z[0]), 0, 1)
    solids = {'Body': (body_cubes, m_body), 'Jaw': (jaw_cubes, m_jaw)}
    for side in 'RL':
        fat = balloon(arm[side], 7.5)
        solids['Arm' + side] = (solid_of(arm[side], fat + relief * 0.6, fat, arm_z - (0.0 if side == 'R' else 1.0)), m_limb)
        fat = balloon(foot[side], 7.5)
        solids['Foot' + side] = (solid_of(foot[side], fat, fat, J_FOOT[side][2]), m_limb)

    # ---- the skeleton
    root = Node('ToadLeaper')
    body_n = root.add(Node('Body', t=px(J_HIPS)))
    rest = {'Hips': np.zeros(3), 'Chest': px(J_CHEST) - px(J_HIPS), 'Belly': px(J_BELLY) - px(J_HIPS)}
    joints = {'Body': body_n}
    for nm in ('Hips', 'Chest', 'Belly'):
        joints[nm] = body_n.add(Node(nm, t=rest[nm]))
    jaw_px = np.argwhere(jaw)
    j_jaw = (float(jaw_px[:, 1].mean()) + 0.5, float(jaw_px[:, 0].max()) + 1.0, 0.0)
    rest['Jaw'] = px(j_jaw) - px(J_HIPS)
    joints['Jaw'] = body_n.add(Node('Jaw', t=rest['Jaw']))
    for side in 'RL':
        rest['Arm' + side] = px(J_ARM[side]) - px(J_HIPS)
        joints['Arm' + side] = body_n.add(Node('Arm' + side, t=rest['Arm' + side]))
        joints['Fore' + side] = joints['Arm' + side].add(Node('Fore' + side, t=px(J_FORE[side]) - px(J_ARM[side])))
        joints['Hand' + side] = joints['Fore' + side].add(Node('Hand' + side, t=px(J_HAND[side]) - px(J_FORE[side])))
        joints['Foot' + side] = root.add(Node('Foot' + side, t=px(J_FOOT[side])))
    order = ['Hips', 'Chest', 'Belly', 'Jaw', 'ArmR', 'ForeR', 'HandR', 'ArmL', 'ForeL', 'HandL', 'FootR', 'FootL']
    jid = {nm: i for i, nm in enumerate(order)}

    # ---- how much each bone moves each vertex
    def weights_for(name, v):
        """v in sprite pixels -> (n, bones) weights."""
        wt = np.zeros((len(v), len(order)))
        x, y, z = v[:, 0], v[:, 1], v[:, 2]
        if name == 'Body':
            chest = 1 - np.maximum(sstep(y, 77, 99), sstep(-z, 20, 50))   # the whole face rides on the chest, so it keeps its shape; the long back goes with the hips
            belly = 0.6 * np.exp(-((x - J_BELLY[0]) / 22.0) ** 2 - ((y - J_BELLY[1]) / 12.0) ** 2) * sstep(z, 0, 12) * sstep(y, 76, 86)
            wt[:, jid['Chest']] = chest * (1 - belly)
            wt[:, jid['Hips']] = (1 - chest) * (1 - belly)
            wt[:, jid['Belly']] = belly
            for sd, sgn in (('R', 1), ('L', -1)):                # the long foot stretches from the ankle (hips) to the planted toes
                a = np.array([CX + sgn * ANKLE[0], ANKLE[1], ANKLE[2]]); b = np.array(toe_of(sd)); ab = b - a
                t = np.clip(((v - a) @ ab) / (ab @ ab), 0, 1)
                d = np.linalg.norm(v - a - t[:, None] * ab, axis=1)
                fw = sstep(t, 0.15, 0.85) * (1 - sstep(d, FOOT_R + 0.5, FOOT_R + 3.0)) * sstep(y, 100, 104)
                wt *= (1 - fw)[:, None]
                wt[:, jid['Foot' + sd]] += fw
        elif name == 'Jaw':
            wt[:, jid['Jaw']] = 1
        elif name.startswith('Arm'):
            side = name[-1]
            fore = sstep(y, J_FORE[side][1] - 6, J_FORE[side][1] + 6)
            hand = sstep(y, J_HAND[side][1] - 3, J_HAND[side][1] + 3)
            wt[:, jid['Arm' + side]] = 1 - fore
            wt[:, jid['Fore' + side]] = fore * (1 - hand)
            wt[:, jid['Hand' + side]] = hand
        else:
            wt[:, jid[name]] = 1
        return wt

    mesh = Mesh('Toad', OUTLINE, smooth=True)
    all_v, all_w = [], []
    tris = 0
    for name, (cubes, mat) in solids.items():
        v, f = skin_of(cubes, 0.8 if name != 'Body' else 0.9)
        P = np.stack([(v[:, 0] - CX) * M_PER_PX, (GROUND - v[:, 1]) * M_PER_PX, v[:, 2] * M_PER_PX], 1)
        uv = np.stack([v[:, 0] / w, v[:, 1] / h], 1)
        fn = np.cross(P[f[:, 1]] - P[f[:, 0]], P[f[:, 2]] - P[f[:, 0]])
        facing = fn[:, 2] / np.maximum(np.linalg.norm(fn, axis=1), 1e-12)
        suv = np.stack([(v[:, 2] - Z_LO) / (Z_HI - Z_LO), v[:, 1] / h], 1)
        for k, ((a, b, c), nz) in enumerate(zip(f, facing)):
            if name == 'Body' and nz >= STEEP:
                cx_, cy_ = int((v[a, 0] + v[b, 0] + v[c, 0]) / 3), int((v[a, 1] + v[b, 1] + v[c, 1]) / 3)
                inside = 0 <= cx_ < w and 0 <= cy_ < h
                m = m_eye if inside and eye_px[cy_, cx_] else m_maw if inside and mouth[cy_, cx_] else mat
                mesh.tri(m, P[a], P[b], P[c], uv[a], uv[b], uv[c])
            elif nz >= STEEP or name == 'Jaw':
                mesh.tri(mat, P[a], P[b], P[c], uv[a], uv[b], uv[c])
            elif name == 'Body' and nz <= -STEEP:
                mesh.tri(m_back, P[a], P[b], P[c], uv[a], uv[b], uv[c])
            elif name == 'Body':
                mesh.tri(side_tex['R' if fn[k, 0] > 0 else 'L'], P[a], P[b], P[c], suv[a], suv[b], suv[c])
            elif abs(nz) < STEEP:                                  # a limb's sides
                mesh.ptri(m_skin, P[a], P[b], P[c])
            else:                                                  # and its back: the same pixel as its front
                mesh.tri(mat, P[a], P[b], P[c], uv[a], uv[b], uv[c])
        all_v.append(P); all_w.append(weights_for(name, v)); tris += len(f)
    all_v, all_w = np.concatenate(all_v), np.concatenate(all_w)
    tree = cKDTree(all_v)

    def binder(pos):
        wt = all_w[tree.query(pos)[1]]
        top = np.argsort(-wt, axis=1)[:, :4]
        return top, np.take_along_axis(wt, top, 1)
    mesh.binder = binder
    root.add(Node('Toad', mesh, skin=[joints[nm] for nm in order]))

    # ================================================================= posing
    # A pose is: where the body is and how it leans, how the chest moves on the hips, where each hand and hind foot
    # is (an offset in metres from where it stands at rest: x toward the viewer's right, y up, z toward the viewer)
    # and how far the mouth is open. The arms are solved to reach their hands, so planted hands stay planted.
    origin0 = px(J_HIPS)
    hand0 = {s: px(J_TIP[s]) for s in 'RL'}
    foot0 = {s: px(J_FOOT[s]) for s in 'RL'}
    up0 = {s: px(J_FORE[s]) - px(J_ARM[s]) for s in 'RL'}
    fore0 = {s: px(J_HAND[s]) - px(J_FORE[s]) for s in 'RL'}
    tip0 = {s: px(J_TIP[s]) - px(J_HAND[s]) for s in 'RL'}
    ZERO = (0.0, 0.0, 0.0)
    rot = lambda r: (Rz(r[2]) @ Ry(r[1]) @ Rx(r[0]))[:3, :3]

    def arc(a, b):
        """The smallest rotation (3x3) that turns direction a onto direction b."""
        a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
        v = np.cross(a, b); c = float(a @ b); s = np.linalg.norm(v)
        if s < 1e-8:
            return np.eye(3)
        k = v / s
        K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
        return np.eye(3) + s * K + (1 - c) * (K @ K)

    def part_way(q, k):
        """A share k of the rotation q (quaternion xyzw)."""
        q = np.asarray(q, float)
        if q[3] < 0:
            q = -q
        out = np.array([0, 0, 0, 1.0]) * (1 - k) + q * k
        return out / np.linalg.norm(out)

    def rot_of(q):
        x, y, z, w_ = q
        return np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w_), 2 * (x * z + y * w_)],
                         [2 * (x * y + z * w_), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w_)],
                         [2 * (x * z - y * w_), 2 * (y * z + x * w_), 1 - 2 * (x * x + y * y)]])

    def pose(t=ZERO, r=ZERO, squash=0.0, chest=ZERO, chest_t=ZERO, swell=0.0, hands=None, feet=None, flat=None,
             mouth=0.0, puff=0.0, elbows=1.0, bloat=0.0):
        """t, r: the body's move and lean (r in degrees: rx + tips the top toward the viewer, ry + turns it to the
        viewer's right, rz + rolls it counter-clockwise). squash: + flattens the body, - stretches it. chest: the
        upper body's own turn on the hips; swell: it fills out. flat: how firmly each hand lies flat on the ground
        (1 planted, 0 free). feet: (x, y, z[, toes-down degrees]). mouth 0 shut .. 1 gaping; puff swells the throat."""
        hands = hands or {}; feet = feet or {}; flat = flat or {}
        out = {}
        Rb = rot(r)
        origin = origin0 + np.array(t, float)
        out['Body'] = {'T': origin, 'Q': mat_to_quat(Rb)}
        sc = np.array([1 + 0.6 * squash, 1 - squash, 1 + 0.6 * squash]) * (1 + bloat)     # bloat: blown up all over
        out['Hips'] = {'s': tuple(sc)}
        Rc = rot(chest)
        cs = (1 + 0.3 * (sc - 1)) * np.array([1 + swell, 1 + 0.4 * swell, 1 + swell])   # the head gives a little, the belly a lot
        ct = sc * rest['Chest'] + np.array(chest_t, float)
        on_chest = lambda p: ct + Rc @ (cs * (p - rest['Chest']))   # a point of the upper body, in the body's space
        out['Chest'] = {'T': ct, 'Q': mat_to_quat(Rc), 's': tuple(cs)}
        out['Belly'] = {'T': sc * rest['Belly'], 's': tuple(sc)}
        m = min(max(mouth, 0.0), 1.0)
        out['Jaw'] = {'T': on_chest(rest['Jaw']), 'Q': mat_to_quat(Rc),
                      's': tuple(cs * np.array([1 + 0.04 * m, 1 - JAW_DROP * m, 1 + 0.08 * puff - 0.25 * m]))}
        for side in 'RL':
            sh = on_chest(rest['Arm' + side])
            l1, l2 = np.linalg.norm(up0[side]), np.linalg.norm(fore0[side])
            tip = Rb.T @ (hand0[side] + np.array(hands.get(side, ZERO), float) - origin)
            k = flat.get(side, 1.0)
            wrist = tip - (Rb.T @ tip0[side]) * k - (arc(up0[side] + fore0[side], tip - sh) @ tip0[side]) * (1 - k)
            d = wrist - sh
            dist = min(max(np.linalg.norm(d), abs(l1 - l2) + 0.02), (l1 + l2) * 0.995)
            d = d / max(np.linalg.norm(d), 1e-6)
            along = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
            high = math.sqrt(max(l1 * l1 - along * along, 0.0))
            pole = np.array([SIGN[side] * elbows, 0.15, -0.45])     # the elbow bends outward and a little back
            pole = pole - d * (pole @ d); pole /= max(np.linalg.norm(pole), 1e-6)
            elbow = d * along + pole * high
            r1 = arc(up0[side], elbow)
            r2 = arc(fore0[side], r1.T @ (d * dist - elbow))
            level = mat_to_quat((Rb @ r1 @ r2).T)                   # what would turn the hand back to how it lay at rest
            out['Arm' + side] = {'T': sh, 'Q': mat_to_quat(r1)}
            out['Fore' + side] = {'Q': mat_to_quat(r2)}
            out['Hand' + side] = {'Q': part_way(level, k)}
            f = feet.get(side, ZERO)
            out['Foot' + side] = {'T': foot0[side] + np.array(f[:3], float),
                                  'Q': mat_to_quat(rot((f[3] if len(f) > 3 else 0.0, 0, 0)))}
        return out

    def springy(fn, length, loop, stiff=150.0, damp=11.0, most=0.09):
        """Wrap a clip so the belly lags behind the body's movement and settles after it, like a weight on a spring."""
        dt = 1 / 120.0
        n = int(round(length / dt))

        def anchor(t):
            p = fn(t)
            return np.asarray(p['Body']['T']) + rot_of(p['Body']['Q']) @ np.asarray(p['Belly']['T'])
        pts = [anchor(i * dt) for i in range(n + 1)]
        x, v = pts[0].copy(), np.zeros(3)
        offs = []
        for _ in range(3 if loop else 1):
            offs = []
            for i in range(n + 1):
                v += (stiff * (pts[i] - x) - damp * v) * dt
                x = x + v * dt
                offs.append(x - pts[i])

        def wrapped(t):
            p = fn(t)
            i = min(max(t / dt, 0), n)
            i0 = int(i); i1 = min(i0 + 1, n)
            off = offs[i0] * (1 - (i - i0)) + offs[i1] * (i - i0)
            ln = np.linalg.norm(off)
            if ln > most:
                off = off * most / ln
            p['Belly']['T'] = np.asarray(p['Belly']['T']) + rot_of(p['Body']['Q']).T @ off
            return p
        return wrapped

    def step(u, stride, lift):
        """A hand or foot taking a step: u 0..1 over one cycle, the first half planted and drifting back, the
        second half lifted and carried forward. Returns (y, z, how firmly it is down)."""
        u %= 1.0
        if u < 0.5:
            return 0.0, stride * (0.5 - 2 * u), 1.0
        v = (u - 0.5) * 2
        return lift * math.sin(math.pi * v), stride * (-0.5 + ease(v)), 1 - math.sin(math.pi * v)

    # ---- clips. The mouth stays shut except where the toad makes its noises: the croaks before a hop and the
    # slurp, strike and pull of the tongue.
    def idle(t):                    # 2.4 s loop: slow, heavy breathing over planted hands, the throat fluttering
        b = wave(t, 2.4)
        sway = wave(t, 2.4, 1.3)
        return pose(t=(0.01 * sway, 0.012 * b, 0), r=(-0.8 * b, 0, 0.5 * sway), squash=-0.01 * b,
                    chest=(-1.5 * b, 1.2 * sway, 0), chest_t=(0, 0.012 * b, 0), swell=0.025 * (0.5 + 0.5 * b),
                    puff=0.5 + 0.5 * wave(t, 0.6))

    def walk(t):                    # 0.9 s loop: a lumbering shuffle, each hand with the opposite foot
        u = t / 0.9
        ph = math.tau * u
        c = math.cos(ph)
        ry_, rz_, rk = step(u, 0.26, 0.17)
        ly_, lz_, lk = step(u + 0.5, 0.26, 0.17)
        fry, frz, _ = step(u + 0.55, 0.16, 0.08)
        fly, flz, _ = step(u + 0.05, 0.16, 0.08)
        return pose(t=(-0.045 * c, 0.028 * abs(math.sin(ph)) - 0.02, 0), r=(1.2 * math.cos(2 * ph), -2.5 * c, 2.5 * c),
                    squash=0.015 * math.cos(2 * ph + 0.6), chest=(0, -4 * c, 2 * c),
                    hands={'R': (0, ry_, rz_), 'L': (0, ly_, lz_)}, flat={'R': rk, 'L': lk},
                    feet={'R': (0, fry, frz, -160 * fry), 'L': (0, fly, flz, -160 * fly)},
                    puff=0.5 + 0.5 * wave(t, 0.45))

    def tongue(t):                  # strike at 1.0 s. Drayton, Dec 18 2026: the wind-up is only the toad stopping and opening its mouth
        still = ramp(t, 0.0, 0.2)                              # settles onto its hands and holds still
        gape = ramp(t, 0.1, 0.85)                              # the mouth opens wide, slowly, over the whole wind-up
        fire = bump(t, 0.97, 1.12)                             # the tongue leaving kicks the head forward a touch
        out = ramp(t, 0.97, 1.02) * (1 - ramp(t, 1.42, 1.6))   # mouth held wide while the tongue is out, shut once it's back
        back = bump(t, 1.4, 1.6)                               # a gulp as it comes home
        held = still * (1 - ramp(t, 1.42, 1.6))
        quiver = wave(t, 0.13) * gape * (1 - out)
        return pose(t=(0, -0.03 * held, 0.03 * fire - 0.02 * back),
                    r=(-2.5 * held * gape + 3 * fire, 0, 0), squash=0.02 * held - 0.03 * fire,
                    chest=(-5 * held * gape + 6 * fire - 3 * back, 0, 0.3 * quiver),
                    chest_t=(0, 0.02 * held * gape, 0.03 * fire),
                    swell=0.03 * gape * (1 - out) + 0.003 * quiver,
                    mouth=max(0.85 * gape * (1 - ramp(t, 1.42, 1.6)), out), puff=1.4 * gape * (1 - out) + 0.8 * back)

    def hop_windup(t):              # launch at 1.0 s: sinks in two croaks, mouth opening on each, then springs
        c1, c2 = bump(t, 0.08, 0.4), bump(t, 0.44, 0.78)
        sink = 0.45 * ramp(t, 0.02, 0.25) + 0.55 * ramp(t, 0.42, 0.62)
        spring = ramp(t, 0.86, 1.0)
        down = sink * (1 - spring)
        croak = c1 + c2
        lift = ramp(t, 0.93, 1.05)
        return pose(t=(0, -0.26 * down + 0.3 * spring, -0.1 * down + 0.1 * spring),
                    r=(5 * down + 10 * spring, 0, 0), squash=0.14 * down - 0.12 * spring,
                    chest=(4 * down - 9 * croak * down + 4 * spring, 0, 0), chest_t=(0, 0.03 * croak, 0),
                    swell=0.035 * croak,
                    hands={'R': (0.1 * lift, 0.35 * lift, -0.1 * lift), 'L': (-0.1 * lift, 0.35 * lift, -0.1 * lift)},
                    flat={'R': 1 - lift, 'L': 1 - lift},
                    feet={'R': (0, 0.1 * lift, 0, 30 * lift), 'L': (0, 0.1 * lift, 0, 30 * lift)},
                    mouth=0.6 * croak * (1 - spring), puff=1.6 * croak, elbows=1.4)

    def hop_air(t):                 # 0.6 s loop: stretched out over you, arms flung wide, feet trailing
        f = wave(t, 0.6)
        g = wave(t, 0.6, 1.4)
        return pose(t=(0, 0.25, 0.1), r=(12 + 2 * f, 0, 1.5 * g), squash=-0.1 + 0.01 * f, chest=(6 + 2 * g, 0, 0),
                    hands={'R': (0.5, 0.55 + 0.04 * g, 0.3), 'L': (-0.5, 0.55 - 0.04 * g, 0.3)}, flat={'R': 0, 'L': 0},
                    feet={'R': (0.05, 0.3 + 0.03 * f, -0.12, 35), 'L': (-0.05, 0.3 - 0.03 * f, -0.12, 35)})

    def land(t):                    # 0.7 s: slams down flat, hands thrown wide, then heaves back up and settles
        hit = ramp(t, 0.0, 0.06)
        rise = ramp(t, 0.14, 0.5)
        flat_ = hit * (1 - rise)
        over = bump(t, 0.3, 0.7) * 0.6
        wide = hit * (1 - ramp(t, 0.3, 0.62))
        hr, hl = bump(t, 0.3, 0.5), bump(t, 0.42, 0.62)       # each hand steps back in under it
        return pose(t=(0, -0.3 * flat_ + 0.03 * over, 0.04 * flat_), r=(6 * flat_ - 2 * over, 0, 0),
                    squash=0.24 * flat_ - 0.03 * over, chest=(10 * flat_ - 4 * over, 0, 0),
                    hands={'R': (0.22 * wide, 0.1 * hr, 0.1 * wide), 'L': (-0.22 * wide, 0.1 * hl, 0.1 * wide)},
                    flat={'R': 1 - hr, 'L': 1 - hl}, elbows=1.5)

    def swipe(t):                   # strike at 1.2 s: the arm on your right draws up and back, then rakes low across to your left
        cock = ramp(t, 0.0, 0.85)
        coil = ramp(t, 0.85, 1.15) * 0.15                      # a last small draw-back before it goes
        sweep = ramp(t, 1.17, 1.5) ** 0.8 if t > 1.17 else 0.0
        settle = ramp(t, 1.6, 2.0)
        held = (cock + coil) * (1 - sweep)
        thru = sweep * (1 - settle)
        ang = math.radians(-10 + 190 * sweep)                   # round the front: 0 = out to your right, 90 = at you
        rake = np.array([1.25 * math.cos(ang) + 0.1, 0.42 - 0.12 * math.sin(ang), 1.2 * math.sin(ang) + 0.1])
        high = np.array([1.55, 1.9, 0.15])
        tgt = hand0['R'] + ((high - hand0['R']) * held if sweep <= 0 else (rake - hand0['R'])) * (1 - settle)
        tremble = 0.015 * wave(t, 0.1) * cock * (1 - sweep)
        return pose(t=(-0.07 * held + 0.08 * thru, -0.05 * held - 0.1 * thru, -0.05 * held + 0.12 * thru),
                    r=(-2 * held + 6 * thru, 6 * held - 6 * thru, -5 * held + 5 * thru), squash=-0.02 * held + 0.05 * thru,
                    chest=(-3 * held + 8 * thru, 12 * held - 13 * thru, -6 * held + 6 * thru),
                    hands={'R': tuple(tgt - hand0['R'] + np.array([0, tremble, 0])), 'L': (0, 0.07 * bump(t, 1.62, 1.85), 0)},
                    flat={'R': 1 - min(1.0, 3 * (held + thru)), 'L': 1 - bump(t, 1.62, 1.85)},
                    feet={'R': (0, 0, 0.06 * thru), 'L': (0, 0, 0.06 * thru)})

    def stunned(t):                 # 1.2 s loop: slumped over its hands, the head rolling round
        a = math.tau * t / 1.2
        return pose(t=(0.04 * math.sin(a), -0.16 + 0.012 * math.sin(2 * a), 0.05 + 0.03 * math.cos(a)),
                    r=(7 + 2 * math.cos(a), 0, 4 * math.sin(a)), squash=0.08, elbows=1.3,
                    chest=(9 + 4 * math.cos(a), 0, 7 * math.sin(a)), puff=0.5 + 0.5 * wave(t, 0.4))

    def die(t):                     # 2.6 s (Drayton, Dec 20 2026): its legs give out and it belly-flops, tucked in (a
        #                             splayed corpse took up too much room); then it bloats, throat and belly
        #                             ballooning and quivering, until it bursts in blood at DIE_POP (the game hides it there)
        gasp = bump(t, 0.0, 0.3)                                # a last jerk up, mouth open
        k = min(max((t - 0.18) / 0.3, 0.0), 1.0)
        drop = k * k                                            # the legs give: it falls, faster and faster
        hit = bump(t, 0.48, 0.66)                               # the flop: squashed flat, then it settles
        wide = ramp(t, 0.2, 0.55)
        roll = ramp(t, 0.5, 1.0)
        bl = ramp(t, 0.85, 2.5)
        bl = bl * bl                                            # filling slowly, then faster
        quiver = (0.3 + bl) * math.sin(t * (40 + 30 * bl))
        gulp = bump(t, 0.9, 1.15) + 0.7 * bump(t, 1.4, 1.6)    # a couple of heaves before it fills
        return pose(t=(0.02 * roll, -0.33 * drop + 0.06 * gasp - 0.03 * hit + 0.1 * bl, 0.05 * drop),
                    r=(9 * drop - 5 * gasp + 2 * hit - 6 * bl, 0, 4 * roll + 1.5 * quiver * bl),
                    squash=0.12 * drop + 0.08 * hit - 0.04 * gasp - 0.12 * bl + 0.05 * gulp,
                    chest=(-8 * gasp + 14 * drop + 4 * hit - 8 * bl, -4 * roll, 8 * roll), chest_t=(0, 0.04 * bl, 0.02 * drop),
                    swell=0.06 * gasp + 0.1 * bl + 0.01 * quiver,
                    bloat=0.16 * bl + 0.006 * quiver,
                    hands={'R': (0.1 * wide, 0.12 * gasp * (1 - drop), 0.06 * wide), 'L': (-0.12 * wide, 0.12 * gasp * (1 - drop), 0.04 * wide)},
                    flat={'R': 1 - 0.7 * gasp * (1 - drop), 'L': 1 - 0.7 * gasp * (1 - drop)}, elbows=1.0 + 0.4 * wide,
                    mouth=0.45 * gasp + 0.3 * gulp, puff=-0.2 * roll + 1.8 * bl + 0.3 * gulp,
                    feet={'R': (0.03 * wide, 0, -0.04 * wide, -12 * wide), 'L': (-0.03 * wide, 0, -0.04 * wide, -12 * wide)})

    clips = [('idle', 2.4, idle, True), ('walk', 0.9, walk, True), ('tongue', 1.6, tongue, False),
             ('hop_windup', 1.1, hop_windup, False), ('hop_air', 0.6, hop_air, True), ('land', 0.7, land, False),
             ('swipe', 2.0, swipe, False), ('stunned', 1.2, stunned, True), ('die', 2.6, die, False)]
    anims = [Anim(nm, ln, springy(fn, ln, loop), fps=30) for nm, ln, fn, loop in clips]
    return root, anims, tris


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = toad_leaper()
    path = os.path.join(out, 'toad_leaper.glb')
    J = write_glb(path, root, anims, indexed=True)
    print(f'toad_leaper.glb  nodes={len(J["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
