"""Toad Leaper in 3D, built from the sprite's own art (frame 0 of `assets/sprites/toad_leaper.png`).

    python3 tools/models/toad_rig.py [out_dir]

Writes toad_leaper.glb (default: assets/models/enemies/).

The sprite is a front three-quarter drawing, so the model is that drawing given depth: every sprite pixel
becomes a small square of surface, pushed out toward the viewer like a balloon blown up inside the outline
(thick in the middle of a shape, thin at its edge), with the same pixel as its colour. Seen from the front it
is the sprite, pixel for pixel; turned, it has real volume, and the game's lights shade it. The dark maw is
pushed in to make a hollow, and the painted folds stand out a little as relief.

The limbs are cut out of the drawing (polygons below, in sprite pixels) and inflated on their own, in front
of the body, so they can move: ArmR/ForeR (the lit arm on the viewer's right, +X), ArmL/ForeL, LegR, LegL.
What an arm used to cover on the body is filled in from the pixels around it. The back, which the drawing
doesn't show, and any face turned too far from the viewer to carry the drawing without smearing it, take a
skin tile cut from the drawing's flank.

The model faces +Z with its origin on the floor. Clips (game names in brackets): idle, walk, tongue [tongue],
hop_windup [charge_windup], hop_air [charge], land [land], swipe [swipe], stunned.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, Rx, Ry, Rz, mat_to_quat, write_glb
from sandstone_enemies import wave

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'toad_leaper.png')
FRAMES = 21
M_PER_PX = 0.028              # the sprite's pixel_size in the scene: the model is the size the sprite was
GROUND = 114.0                # sprite row the feet stand on
CX = 63.5                     # sprite column at the model's x = 0
OUTLINE = 0.02                # hull outline, metres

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
STEEP = 0.5                   # faces turned further than this from the viewer (normal z) take the skin tile
MOUTH = [(60, 29), (76, 27), (82, 35), (82, 56), (77, 70), (66, 75), (58, 67), (55, 48), (56, 36)]
ELBOW_R, ELBOW_L = 88, 88     # sprite row where each arm splits into upper arm and forearm
SHOULDER_R, SHOULDER_L = (91, 65), (28, 65)
HIP_R, HIP_L = (78, 99), (46, 96)
HIPS = (64, 96)               # the body turns and squashes about this point
HAND_R, HAND_L = (100, 112), (29, 110)
FOOT_R, FOOT_L = (80, 113), (48, 113)
JAW_GROW = 3                  # the jaw covers the maw and this many pixels round it (the teeth)
JAW_DROP = 0.86               # how much of its height the jaw gives up when the mouth is wide open
LIP_DARK = (22, 30, 14)       # the closed mouth's lip line


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def bump(t, a, b):
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a)) ** 2


# ===================================================================== image helpers
def poly_mask(poly, w, h):
    im = Image.new('L', (w, h), 0)
    ImageDraw.Draw(im).polygon([(x + 0.5, y + 0.5) for x, y in poly], fill=255)
    return np.asarray(im) > 0


def edge_dist(mask):
    """For every pixel in the mask, its distance (px) to the nearest pixel outside it."""
    pad = np.pad(mask, 1)
    ins = np.argwhere(pad).astype(np.float32)
    out = np.argwhere(~pad).astype(np.float32)
    d = np.zeros(len(ins), np.float32)
    for i in range(0, len(ins), 400):
        blk = ins[i:i + 400]
        d[i:i + 400] = np.sqrt(((blk[:, None, :] - out[None, :, :]) ** 2).sum(2)).min(1)
    res = np.zeros(pad.shape, np.float32)
    res[pad] = d - 0.5
    return res[1:-1, 1:-1]


def balloon(mask, radius):
    """Height (px) of a rounded bulge over the mask: 0 at its edge, `radius` once that far inside."""
    d = np.minimum(edge_dist(mask), radius) / radius
    return radius * np.sqrt(np.clip(1 - (1 - d) ** 2, 0, 1))


def spread(rgb, known):
    """Fill the unknown pixels from the known ones around them, working outward."""
    rgb = rgb.astype(np.float32).copy(); known = known.copy()
    for _ in range(200):
        if known.all():
            break
        acc = np.zeros_like(rgb); cnt = np.zeros(known.shape, np.float32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            k = np.roll(known, (dy, dx), (0, 1)); c = np.roll(rgb, (dy, dx), (0, 1))
            if dy == 1: k[0, :] = False
            if dy == -1: k[-1, :] = False
            if dx == 1: k[:, 0] = False
            if dx == -1: k[:, -1] = False
            acc += c * k[..., None]; cnt += k
        new = (~known) & (cnt > 0)
        rgb[new] = acc[new] / cnt[new][:, None]
        known |= new
    return rgb.astype(np.uint8)


def blur(a, n=2):
    for _ in range(n):
        p = np.pad(a, 1, mode='edge')
        a = (p[:-2, 1:-1] + p[2:, 1:-1] + p[1:-1, :-2] + p[1:-1, 2:] + 4 * p[1:-1, 1:-1]) / 8
    return a


# ===================================================================== a part: pixels -> surface
class Part:
    def __init__(self, name, mask, front, back_px, z0, front_mat, back_mat, tex_wh, outline=OUTLINE):
        """mask: its pixels; front/back_px: how far (px) the surface stands out in front of / behind z0 at each pixel."""
        self.name, self.mask = name, mask
        self.mesh = Mesh(name, outline, smooth=True)
        h, w = mask.shape
        W, H = tex_wh

        def corners(a):                      # pixel values -> values at pixel corners (outside counts as 0)
            p = np.pad(np.where(mask, a, 0.0), 1)
            return (p[:-1, :-1] + p[1:, :-1] + p[:-1, 1:] + p[1:, 1:]) / 4
        zf, zb = corners(front), corners(back_px)

        def P(cx, cy, z):
            return np.array([(cx - CX - 0.5) * M_PER_PX, (GROUND - cy) * M_PER_PX, (z0 + z) * M_PER_PX])
        F = lambda cx, cy: P(cx, cy, zf[cy, cx])
        B = lambda cx, cy: P(cx, cy, -zb[cy, cx])
        uvf = lambda cx, cy: (cx / W, cy / H)
        for y, x in np.argwhere(mask):
            q = [F(x, y + 1), F(x + 1, y + 1), F(x + 1, y), F(x, y)]
            n = np.cross(q[1] - q[0], q[3] - q[0])
            if back_mat is not None and n[2] / max(np.linalg.norm(n), 1e-9) < STEEP:
                self.mesh.ppoly(back_mat, q)
            else:
                self.mesh.quad(front_mat, *q, uvf(x, y + 1), uvf(x + 1, y + 1), uvf(x + 1, y), uvf(x, y))
            q = [B(x, y), B(x + 1, y), B(x + 1, y + 1), B(x, y + 1)]
            if back_mat is not None:
                self.mesh.ppoly(back_mat, q)
            else:                                              # thin parts: the same pixel on both sides
                self.mesh.quad(front_mat, *q, uvf(x, y), uvf(x + 1, y), uvf(x + 1, y + 1), uvf(x, y + 1))
            c = ((x + 0.5) / W, (y + 0.5) / H)                 # the rim takes this pixel's colour
            for (dx, dy), (a, b) in (((0, -1), ((x, y), (x + 1, y))), ((1, 0), ((x + 1, y), (x + 1, y + 1))),
                                     ((0, 1), ((x + 1, y + 1), (x, y + 1))), ((-1, 0), ((x, y + 1), (x, y)))):
                nx, ny = x + dx, y + dy
                if 0 <= nx < w and 0 <= ny < h and mask[ny, nx]:
                    continue
                if back_mat is not None:
                    self.mesh.ppoly(back_mat, [F(*a), F(*b), B(*b), B(*a)])
                else:
                    self.mesh.quad(front_mat, F(*a), F(*b), B(*b), B(*a), c, c, c, c)

    def moved(self, pivot):
        """Re-base the vertices on a pivot (model space) and return the mesh."""
        for mat in self.mesh.groups:
            self.mesh.groups[mat][0] = [p - pivot for p in self.mesh.groups[mat][0]]
        return self.mesh


def px(pt, z=0.0):
    return np.array([(pt[0] - CX) * M_PER_PX, (GROUND - pt[1]) * M_PER_PX, z * M_PER_PX])


# ===================================================================== the toad
def toad_leaper():
    sheet = Image.open(SPRITE).convert('RGBA')
    fw = sheet.size[0] // FRAMES
    art = np.asarray(sheet.crop((0, 0, fw, sheet.size[1])))
    h, w = art.shape[:2]
    rgb, solid = art[..., :3], art[..., 3] > 127
    luma = rgb.astype(np.float32) @ np.array([0.3, 0.59, 0.11], np.float32)

    # ---- who owns which pixel
    arm_r = poly_mask(ARM_R, w, h) & solid
    arm_l = poly_mask(ARM_L, w, h) & solid
    leg_l = poly_mask(LEG_L, w, h) & solid & ~arm_l
    leg_r = poly_mask(LEG_R, w, h) & solid & ~arm_r
    limbs = arm_r | arm_l | leg_l | leg_r
    body = (solid & ~limbs) | (poly_mask(BODY_HULL, w, h) & solid)
    rows = np.arange(h)[:, None]
    parts_px = {
        'ArmR': arm_r & (rows < ELBOW_R + 2), 'ForeR': arm_r & (rows >= ELBOW_R - 2),
        'ArmL': arm_l & (rows < ELBOW_L + 2), 'ForeL': arm_l & (rows >= ELBOW_L - 2),
        'LegR': leg_r, 'LegL': leg_l,
    }

    # ---- textures: the drawing for the limbs; the drawing with the limbs painted out for the body; a skin tile
    # The sprite's own black outline is taken off (those pixels take their neighbours' colour): on a solid shape
    # it would smear into a black band down the sides. The model gets the same hull outline as the other 3D enemies.
    pad = np.pad(solid, 1)
    inner = pad[:-2, 1:-1] & pad[2:, 1:-1] & pad[1:-1, :-2] & pad[1:-1, 2:]
    line = solid & ~inner & (luma < 30)
    limb_tex = spread(rgb, solid & ~line)
    body_tex = spread(rgb, solid & ~limbs & ~line)
    # a skin tile for what the drawing can't show (the back, and faces turned too far from the viewer to carry it):
    # a patch of the flank, mirrored so that it repeats without a seam
    tile = body_tex[TILE[1]:TILE[3], TILE[0]:TILE[2]]
    tile = np.concatenate([np.concatenate([tile, tile[:, ::-1]], 1), np.concatenate([tile[::-1], tile[::-1, ::-1]], 1)], 0)
    to_img = lambda a: Image.fromarray(np.dstack([a, np.full(a.shape[:2], 255, np.uint8)]), 'RGBA')
    m_limb = Material('toad_art', to_img(limb_tex), rough=0.9)
    m_body = Material('toad_art_body', to_img(body_tex), rough=0.9)
    m_skin = Material('toad_skin', to_img(tile), rough=0.9)

    # ---- how far each pixel stands out
    relief = blur(luma - blur(luma, 6), 1) / 255.0 * 5.0            # painted folds and highlights, as a little relief
    mouth = poly_mask(MOUTH, w, h) & solid & (luma < 42)
    hollow = balloon(mouth, 7.0) * 2.0                               # the maw, pushed in
    bulge = balloon(body, 30.0) * 0.65
    body_front = bulge + np.where(mouth, -hollow, relief)
    body_back = balloon(body, 30.0) * 1.15
    built = {'Body': Part('Body', body, body_front, body_back, 0.0, m_body, m_skin, (w, h))}
    z_of = {'ArmR': 11.0, 'ForeR': 11.0, 'ArmL': 9.0, 'ForeL': 9.0, 'LegR': 13.0, 'LegL': 12.0}
    for nm, mask in parts_px.items():
        whole = {'ArmR': arm_r, 'ForeR': arm_r, 'ArmL': arm_l, 'ForeL': arm_l}.get(nm, mask)
        fat = balloon(whole, 7.5)                                    # inflated as one arm, so the elbow has no pinch
        built[nm] = Part(nm, mask, fat + relief * 0.6, fat, z_of[nm], m_limb, None, (w, h))

    # ---- the lower jaw: the drawing only has the mouth gaping, so the closed mouth is made here. A cover of skin
    # over the maw (teeth included), with the lip line along its top. It is hinged at the bottom of the mouth: to
    # open, it drops and bunches up there as the lower lip, and the drawing's own maw and teeth show behind it.
    jaw = mouth.copy()
    for _ in range(JAW_GROW):
        p = np.pad(jaw, 1)
        jaw = p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:] | jaw
    jaw &= body & ~limbs
    around = spread(body_tex, body & ~limbs & ~jaw & (luma >= 42))    # the skin round the mouth, carried across it
    base = np.dstack([blur(around[..., c].astype(np.float32), 3) for c in range(3)])
    th, tw = tile.shape[:2]
    grain = np.tile(tile.astype(np.float32) - tile.reshape(-1, 3).mean(0), (h // th + 1, w // tw + 1, 1))[:h, :w]
    base = np.dstack([blur(around[..., c].astype(np.float32), 14) for c in range(3)])
    jaw_tex = np.clip(base + grain * 0.7, 0, 255)
    pal = np.unique(rgb[body & ~limbs & (luma >= 42)].reshape(-1, 3), axis=0).astype(np.float32)   # the drawing's own colours
    near = ((jaw_tex[jaw][:, None, :] - pal[None]) ** 2).sum(2).argmin(1)
    jaw_tex[jaw] = pal[near]
    p = np.pad(jaw, ((1, 0), (0, 0)))[:-1]                           # the pixel above
    p2 = np.pad(jaw, ((2, 0), (0, 0)))[:-2]
    jaw_tex[jaw & ~p] = LIP_DARK
    jaw_tex[jaw & p & ~p2] = LIP_DARK
    m_jaw = Material('toad_jaw', to_img(jaw_tex.astype(np.uint8)), rough=0.9)
    jaw_front = bulge + 1.2 + balloon(jaw, 6.0) * 0.45 + relief * 0.3
    built['Jaw'] = Part('Jaw', jaw, jaw_front, np.zeros_like(bulge), 0.0, m_jaw, None, (w, h), outline=0.0)   # no outline: it is skin, not a separate thing

    # ---- nodes
    jaw_rows = np.argwhere(jaw)
    jaw_hinge = (float(jaw_rows[:, 1].mean()), float(jaw_rows[:, 0].max()) + 1.0)
    piv = {'Body': px(HIPS), 'ArmR': px(SHOULDER_R, 10), 'ForeR': px((98, ELBOW_R), 11), 'ArmL': px(SHOULDER_L, 8),
           'ForeL': px((28, ELBOW_L), 9), 'LegR': px(HIP_R, 8), 'LegL': px(HIP_L, 8), 'Jaw': px(jaw_hinge)}
    parent = {'ArmR': 'Body', 'ForeR': 'ArmR', 'ArmL': 'Body', 'ForeL': 'ArmL', 'LegR': 'Body', 'LegL': 'Body', 'Jaw': 'Body'}
    root = Node('ToadLeaper')
    nodes = {'Body': Node('Body', built['Body'].moved(piv['Body']), t=piv['Body'])}
    root.add(nodes['Body'])
    for nm in ('ArmR', 'ForeR', 'ArmL', 'ForeL', 'LegR', 'LegL', 'Jaw'):
        nodes[nm] = Node(nm, built[nm].moved(piv[nm]), t=piv[nm] - piv[parent[nm]])
        nodes[parent[nm]].add(nodes[nm])

    # ---- posing. A pose is: where the body is, where each hand and foot is (as an offset in metres from where it
    # stands at rest: x toward the viewer's right, y up, z toward the viewer), and how far the mouth is open. The
    # arms and legs are then solved to reach those spots, so planted hands and feet stay planted however the body
    # moves over them.
    hand_px = {'R': px(HAND_R, 11), 'L': px(HAND_L, 9)}
    foot_px = {'R': px(FOOT_R, 13), 'L': px(FOOT_L, 12)}
    ZERO = (0.0, 0.0, 0.0)

    def arc(a, b):
        """The smallest rotation (3x3) that turns direction a onto direction b."""
        a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
        v = np.cross(a, b); c = float(a @ b); s = np.linalg.norm(v)
        if s < 1e-8:
            return np.eye(3)
        k = v / s
        K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
        return np.eye(3) + s * K + (1 - c) * (K @ K)

    def pose(t=ZERO, r=ZERO, squash=0.0, hands=None, feet=None, mouth=0.0, puff=0.0, elbows=1.0):
        """squash: + flattens the body (shorter and wider), - stretches it. r in degrees: rx + tips the top toward
        the viewer, ry + turns it to the viewer's right, rz + rolls it counter-clockwise. mouth 0 shut .. 1 gaping;
        puff swells the throat."""
        hands = hands or {}; feet = feet or {}
        out = {}
        sc = np.array([1 + 0.6 * squash, 1 - squash, 1 + 0.6 * squash])
        out['Body'] = {'t': tuple(t), 'r': tuple(r), 's': tuple(sc)}
        R = (Rz(r[2]) @ Ry(r[1]) @ Rx(r[0]))[:3, :3]
        origin = piv['Body'] + np.array(t, float)
        local = lambda world: (R.T @ (world - origin)) / sc          # model space -> the body's own space
        for side, sgn in (('R', 1.0), ('L', -1.0)):
            sh = piv['Arm' + side] - piv['Body']; el = piv['Fore' + side] - piv['Body']; ha = hand_px[side] - piv['Body']
            up, fore = el - sh, ha - el
            l1, l2 = np.linalg.norm(up), np.linalg.norm(fore)
            d = local(hand_px[side] + np.array(hands.get(side, ZERO), float)) - sh
            dist = min(max(np.linalg.norm(d), abs(l1 - l2) + 0.02), (l1 + l2) * 0.995)
            d = d / max(np.linalg.norm(d), 1e-6)
            along = (l1 * l1 - l2 * l2 + dist * dist) / (2 * dist)
            high = math.sqrt(max(l1 * l1 - along * along, 0.0))
            pole = np.array([sgn * elbows, 0.15, -0.45])            # the elbow bends outward and a little back
            pole = pole - d * (pole @ d); pole /= max(np.linalg.norm(pole), 1e-6)
            elbow = d * along + pole * high
            r1 = arc(up, elbow)
            r2 = arc(fore, r1.T @ (d * dist - elbow))
            out['Arm' + side] = {'Q': mat_to_quat(r1)}; out['Fore' + side] = {'Q': mat_to_quat(r2)}
            hip = piv['Leg' + side] - piv['Body']; leg = foot_px[side] - piv['Leg' + side]
            v = local(foot_px[side] + np.array(feet.get(side, ZERO), float)) - hip
            out['Leg' + side] = {'Q': mat_to_quat(arc(leg, v)),
                                 's': (1.0, min(max(np.linalg.norm(v) / np.linalg.norm(leg), 0.55), 1.3), 1.0)}
        m = min(max(mouth, 0.0), 1.0)
        out['Jaw'] = {'s': (1 + 0.04 * m, 1 - JAW_DROP * m, 1 + 0.07 * puff - 0.25 * m)}
        return out

    def step(u, stride, lift):
        """A foot or hand taking a step: u 0..1 over one cycle, the first half planted and drifting back, the
        second half lifted and carried forward. Returns (y, z)."""
        u %= 1.0
        if u < 0.5:
            return 0.0, stride * (0.5 - 2 * u)
        v = (u - 0.5) * 2
        return lift * math.sin(math.pi * v), stride * (-0.5 + ease(v))

    # ---- clips. The mouth stays shut except where the toad makes its noises: the croaks before a hop and the
    # slurp, strike and pull of the tongue.
    def idle(t):                    # 2.4 s loop: slow, heavy breathing over planted hands, the throat fluttering
        b = wave(t, 2.4)
        sway = wave(t, 2.4, 1.3)
        return pose(t=(0.012 * sway, 0.022 * b, 0), r=(-1.5 * b, 0, 0.8 * sway), squash=-0.022 * b,
                    puff=0.5 + 0.5 * wave(t, 0.6))

    def walk(t):                    # 0.9 s loop: a lumbering shuffle, each hand with the opposite foot
        u = t / 0.9
        ph = math.tau * u
        s = math.sin(ph)
        ry_, rz_ = step(u, 0.26, 0.2)
        ly_, lz_ = step(u + 0.5, 0.26, 0.2)
        fry, frz = step(u + 0.55, 0.16, 0.09)
        fly, flz = step(u + 0.05, 0.16, 0.09)
        return pose(t=(-0.05 * math.cos(ph), 0.03 * abs(s) - 0.02, 0), r=(1.5 * math.cos(2 * ph), -4 * math.cos(ph), 3.5 * math.cos(ph)),
                    squash=0.02 * math.cos(2 * ph + 0.6),
                    hands={'R': (0, ry_, rz_), 'L': (0, ly_, lz_)}, feet={'R': (0, fry, frz), 'L': (0, fly, flz)},
                    puff=0.5 + 0.5 * wave(t, 0.45))

    def tongue(t):                  # strike at 1.0 s: draws back with the mouth creeping open, lunges mouth-first, holds the pull
        rear = ramp(t, 0.0, 0.8)
        snap = ramp(t, 0.93, 1.02) ** 0.7 if t > 0.93 else 0.0
        over = bump(t, 1.0, 1.25)                              # carries a little past, then settles
        back = ramp(t, 1.3, 1.6)
        quiver = wave(t, 0.11) * rear * (1 - snap)
        fwd = snap * (1 - back)
        gape = max(0.18 * ramp(t, 0.0, 0.25) + 0.3 * ramp(t, 0.25, 0.9), snap) * (1 - ramp(t, 1.38, 1.58))
        return pose(t=(0, 0.1 * rear * (1 - snap) - 0.05 * fwd, -0.24 * rear * (1 - snap) + (0.34 + 0.08 * over) * fwd),
                    r=(-13 * rear * (1 - snap) + (15 + 4 * over) * fwd, 0, 0.6 * quiver),
                    squash=-0.08 * rear * (1 - snap) + 0.012 * quiver + (0.09 - 0.06 * over) * fwd,
                    feet={'R': (0, 0, 0.3 * fwd), 'L': (0, 0, 0.3 * fwd)},
                    mouth=gape + 0.04 * quiver, puff=rear * (1 - snap) * 1.5)

    def hop_windup(t):              # launch at 1.0 s: sinks in two croaks, mouth opening on each, then springs
        c1, c2 = bump(t, 0.08, 0.4), bump(t, 0.44, 0.78)
        sink = 0.45 * ramp(t, 0.02, 0.25) + 0.55 * ramp(t, 0.42, 0.62)
        spring = ramp(t, 0.86, 1.0)
        down = sink * (1 - spring)
        croak = c1 + c2
        lift = ramp(t, 0.93, 1.05)
        return pose(t=(0, -0.3 * down + 0.05 * croak * down + 0.3 * spring, -0.1 * down + 0.1 * spring),
                    r=(8 * down - 6 * croak * down + 12 * spring, 0, 0),
                    squash=0.2 * down - 0.07 * croak - 0.17 * spring,
                    hands={'R': (0.1 * lift, 0.35 * lift, -0.1 * lift), 'L': (-0.1 * lift, 0.35 * lift, -0.1 * lift)},
                    feet={'R': (0, 0.08 * lift, 0), 'L': (0, 0.08 * lift, 0)},
                    mouth=0.6 * croak * (1 - spring), puff=1.6 * croak, elbows=1.4)

    def hop_air(t):                 # 0.6 s loop: stretched out over you, arms flung wide, legs trailing
        f = wave(t, 0.6)
        g = wave(t, 0.6, 1.4)
        return pose(t=(0, 0.25, 0.1), r=(14 + 2 * f, 0, 1.5 * g), squash=-0.13 + 0.01 * f,
                    hands={'R': (0.5, 0.55 + 0.04 * g, 0.3), 'L': (-0.5, 0.55 - 0.04 * g, 0.3)},
                    feet={'R': (0.1, 0.22 + 0.03 * f, -0.4), 'L': (-0.1, 0.22 - 0.03 * f, -0.4)})

    def land(t):                    # 0.7 s: slams down flat, hands thrown wide, then heaves back up and settles
        hit = ramp(t, 0.0, 0.06)
        rise = ramp(t, 0.14, 0.5)
        flat = hit * (1 - rise)
        over = bump(t, 0.3, 0.7) * 0.6
        wob = math.sin((t - 0.14) * 26) * math.exp(-(t - 0.14) * 7) if t > 0.14 else 0.0
        wide = hit * (1 - ramp(t, 0.3, 0.62))
        hr, hl = bump(t, 0.3, 0.5), bump(t, 0.42, 0.62)       # each hand steps back in under it
        return pose(t=(0, -0.34 * flat + 0.03 * over, 0.04 * flat), r=(9 * flat - 2 * over, 0, 1.5 * wob),
                    squash=0.3 * flat + 0.05 * wob - 0.04 * over,
                    hands={'R': (0.22 * wide, 0.1 * hr, 0.1 * wide), 'L': (-0.22 * wide, 0.1 * hl, 0.1 * wide)},
                    elbows=1.5)

    def swipe(t):                   # strike at 1.2 s: the arm on your right draws up and back, then rakes low across to your left
        cock = ramp(t, 0.0, 0.85)
        coil = ramp(t, 0.85, 1.15) * 0.15                      # a last small draw-back before it goes
        sweep = ramp(t, 1.17, 1.5) ** 0.8 if t > 1.17 else 0.0
        settle = ramp(t, 1.6, 2.0)
        held = (cock + coil) * (1 - sweep)
        thru = sweep * (1 - settle)
        ang = math.radians(-10 + 190 * sweep)                   # round the front: 0 = out to your right, 90 = at you
        rake = np.array([1.25 * math.cos(ang) + 0.1, 0.42 - 0.12 * math.sin(ang), 1.2 * math.sin(ang) + 0.1])
        up = np.array([1.55, 1.9, 0.15])
        rest_hand = hand_px['R']
        tgt = rest_hand + ((up - rest_hand) * held if sweep <= 0 else (rake - rest_hand)) * (1 - settle)
        tremble = 0.015 * wave(t, 0.1) * cock * (1 - sweep)
        return pose(t=(-0.08 * held + 0.1 * thru, -0.08 * held - 0.12 * thru, -0.06 * held + 0.16 * thru),
                    r=(-3 * held + 9 * thru, 14 * held - 15 * thru, -8 * held + 8 * thru),
                    squash=-0.03 * held + 0.07 * thru,
                    hands={'R': tuple(tgt - rest_hand + np.array([0, tremble, 0])),
                           'L': (0, 0.07 * bump(t, 1.62, 1.85), 0)},
                    feet={'R': (0, 0, 0.14 * thru), 'L': (0, 0, 0.14 * thru)})

    def stunned(t):                 # 1.2 s loop: slumped over its hands, rolling round
        a = math.tau * t / 1.2
        return pose(t=(0.05 * math.sin(a), -0.2 + 0.015 * math.sin(2 * a), 0.06 + 0.04 * math.cos(a)),
                    r=(12 + 3 * math.cos(a), 0, 7 * math.sin(a)), squash=0.11 + 0.015 * math.sin(2 * a), elbows=1.3,
                    puff=0.5 + 0.5 * wave(t, 0.4))

    anims = [Anim('idle', 2.4, idle, fps=30), Anim('walk', 0.9, walk, fps=30), Anim('tongue', 1.6, tongue, fps=30),
             Anim('hop_windup', 1.1, hop_windup, fps=30), Anim('hop_air', 0.6, hop_air, fps=30),
             Anim('land', 0.7, land, fps=30), Anim('swipe', 2.0, swipe, fps=30), Anim('stunned', 1.2, stunned, fps=30)]
    return root, anims


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = toad_leaper()
    J = write_glb(os.path.join(out, 'toad_leaper.glb'), root, anims, indexed=True)
    tris = sum(J['accessors'][p['indices']]['count'] for m in J['meshes'] for p in m['primitives']) // 3
    print(f'toad_leaper.glb  nodes={len(J["nodes"])}  tris={tris}  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
