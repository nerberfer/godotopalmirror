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
from glb_kit import Anim, Material, Mesh, Node, Ry, Rz, mat_to_quat, write_glb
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
    def __init__(self, name, mask, front, back_px, z0, front_mat, back_mat, tex_wh):
        """mask: its pixels; front/back_px: how far (px) the surface stands out in front of / behind z0 at each pixel."""
        self.name, self.mask = name, mask
        self.mesh = Mesh(name, OUTLINE, smooth=True)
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
    body_front = balloon(body, 30.0) * 0.65 + np.where(mouth, -hollow, relief)
    body_back = balloon(body, 30.0) * 1.15
    built = {'Body': Part('Body', body, body_front, body_back, 0.0, m_body, m_skin, (w, h))}
    z_of = {'ArmR': 11.0, 'ForeR': 11.0, 'ArmL': 9.0, 'ForeL': 9.0, 'LegR': 13.0, 'LegL': 12.0}
    for nm, mask in parts_px.items():
        whole = {'ArmR': arm_r, 'ForeR': arm_r, 'ArmL': arm_l, 'ForeL': arm_l}.get(nm, mask)
        fat = balloon(whole, 7.5)                                    # inflated as one arm, so the elbow has no pinch
        built[nm] = Part(nm, mask, fat + relief * 0.6, fat, z_of[nm], m_limb, None, (w, h))

    # ---- nodes
    piv = {'Body': px(HIPS), 'ArmR': px(SHOULDER_R, 10), 'ForeR': px((98, ELBOW_R), 11), 'ArmL': px(SHOULDER_L, 8),
           'ForeL': px((28, ELBOW_L), 9), 'LegR': px(HIP_R, 8), 'LegL': px(HIP_L, 8)}
    parent = {'ArmR': 'Body', 'ForeR': 'ArmR', 'ArmL': 'Body', 'ForeL': 'ArmL', 'LegR': 'Body', 'LegL': 'Body'}
    root = Node('ToadLeaper')
    nodes = {'Body': Node('Body', built['Body'].moved(piv['Body']), t=piv['Body'])}
    root.add(nodes['Body'])
    for nm in ('ArmR', 'ForeR', 'ArmL', 'ForeL', 'LegR', 'LegL'):
        nodes[nm] = Node(nm, built[nm].moved(piv[nm]), t=piv[nm] - piv[parent[nm]])
        nodes[parent[nm]].add(nodes[nm])

    # ---- pose helpers. Angles in degrees: rx + tips a part's top toward the viewer, rz + turns it counter-clockwise
    def body(out, t=(0, 0, 0), r=(0, 0, 0), squash=0.0):
        """squash: + flattens (shorter and wider), - stretches."""
        out['Body'] = {'t': tuple(t), 'r': tuple(r), 's': (1 + 0.6 * squash, 1 - squash, 1 + 0.6 * squash)}

    def arms(out, r=(0, 0, 0), l=(0, 0, 0), fr=(0, 0, 0), fl=(0, 0, 0)):
        out['ArmR'] = {'r': tuple(r)}; out['ArmL'] = {'r': tuple(l)}
        out['ForeR'] = {'r': tuple(fr)}; out['ForeL'] = {'r': tuple(fl)}

    def legs(out, r=(0, 0, 0), l=(0, 0, 0)):
        out['LegR'] = {'r': tuple(r)}; out['LegL'] = {'r': tuple(l)}

    def braced(out, sink, splay=1.0):
        """Keep the hands and feet about where they were while the body sinks by `sink` (0..1): the elbows go out."""
        a = 26 * sink * splay
        arms(out, r=(0, 0, a), l=(0, 0, -a), fr=(0, 0, -1.7 * a), fl=(0, 0, 1.7 * a))
        legs(out, r=(0, 0, 10 * sink), l=(0, 0, -10 * sink))

    # ---- clips
    def idle(t):                    # 2.4 s loop: slow, heavy breathing
        out = {}
        b = wave(t, 2.4)
        body(out, t=(0, 0.012 * b, 0), r=(-1.2 * b, 0, 0), squash=-0.018 * b)
        braced(out, -0.1 * b)
        return out

    def walk(t):                    # 0.9 s loop: lumbers from arm to arm
        out = {}
        ph = math.tau * t / 0.9
        s, c = math.sin(ph), math.cos(ph)
        body(out, t=(0.05 * s, 0.035 * abs(c), 0), r=(2 * math.cos(2 * ph), 5 * s, 4 * s), squash=0.02 * math.cos(2 * ph))
        liftr, liftl = max(0.0, c), max(0.0, -c)
        arms(out, r=(24 * s, 0, 6 * liftr), l=(-24 * s, 0, -6 * liftl), fr=(-30 * liftr, 0, -8 * liftr), fl=(-30 * liftl, 0, 8 * liftl))
        legs(out, r=(-16 * s, 0, 0), l=(16 * s, 0, 0))
        return out

    def tongue(t):                  # strike at 1.0 s: rears back, swells, then lunges mouth-first and holds
        out = {}
        rear = ramp(t, 0.0, 0.85)
        snap = ramp(t, 0.92, 1.02)
        hold = ramp(t, 1.05, 1.5)
        quiver = 0.012 * wave(t, 0.12) * rear * (1 - snap)
        body(out, t=(0, 0.08 * rear - 0.06 * snap, -0.22 * rear + 0.5 * snap - 0.08 * hold),
             r=(-15 * rear + 29 * snap - 5 * hold, 0, 0), squash=-0.07 * rear + 0.13 * snap - 0.04 * hold + quiver)
        lean = 15 * rear - 29 * snap + 5 * hold
        arms(out, r=(lean, 0, 6 * rear), l=(lean, 0, -6 * rear), fr=(-0.4 * lean, 0, -8 * rear), fl=(-0.4 * lean, 0, 8 * rear))
        legs(out, r=(lean * 0.8, 0, 0), l=(lean * 0.8, 0, 0))
        return out

    def hop_windup(t):              # launch at 1.0 s: two croaks as it sinks, then it springs
        out = {}
        sink = ramp(t, 0.05, 0.8)
        spring = ramp(t, 0.87, 1.0)
        croak = bump(t, 0.1, 0.4) + bump(t, 0.45, 0.75)
        down = sink * (1 - spring)
        body(out, t=(0, -0.3 * down + 0.2 * spring, -0.1 * down), r=(9 * down - 20 * spring, 0, 0),
             squash=0.2 * down - 0.05 * croak - 0.16 * spring)
        braced(out, down, 1.3)
        return out

    def hop_air(t):                 # 0.6 s loop: stretched out, arms flung wide, legs trailing
        out = {}
        f = wave(t, 0.6)
        body(out, t=(0, 0.2, 0), r=(-16 + 3 * f, 0, 2 * wave(t, 0.6, 1.2)), squash=-0.12)
        arms(out, r=(-25, 0, 62 + 5 * f), l=(-25, 0, -62 - 5 * f), fr=(-20, 0, 30), fl=(-20, 0, -30))
        legs(out, r=(38 + 5 * f, 0, 12), l=(38 - 5 * f, 0, -12))
        return out

    def land(t):                    # 0.7 s: a heavy splat that wobbles back up
        out = {}
        hit = ramp(t, 0.0, 0.07)
        rise = ramp(t, 0.12, 0.6)
        flat = hit * (1 - rise)
        wob = 0.05 * math.sin(t * 22) * rise * (1 - ramp(t, 0.45, 0.7))
        body(out, t=(0, -0.32 * flat, 0), r=(8 * flat, 0, 0), squash=0.28 * flat + wob)
        braced(out, flat, 1.5)
        return out

    def swipe(t):                   # strike at 1.2 s: the arm on your right lifts out wide, then rakes low across to your left
        out = {}
        cock = ramp(t, 0.0, 0.9)
        sweep = ramp(t, 1.2, 1.6)
        settle = ramp(t, 1.65, 2.0)
        body(out, t=(0.06 * cock - 0.12 * sweep * (1 - settle), -0.1 * cock * (1 - settle), 0.12 * sweep * (1 - settle)),
             r=(6 * cock * (1 - settle), 22 * cock - 50 * sweep + 28 * settle, -7 * cock + 12 * sweep - 5 * settle),
             squash=0.05 * cock * (1 - settle))
        out_ = cock * (1 - settle)
        raise_ = 74 * out_                                     # out to the side, hand low
        swing = -165 * sweep * (1 - settle)                    # round the front, about the upright axis
        q = mat_to_quat((Ry(swing) @ Rz(raise_))[:3, :3])
        out['ArmR'] = {'Q': q}
        out['ForeR'] = {'r': (0, 0, 20 * cock * (1 - sweep) - 12 * sweep * (1 - settle))}
        a = 14 * out_
        out['ArmL'] = {'r': (0, 0, -a)}; out['ForeL'] = {'r': (0, 0, 1.7 * a)}
        legs(out, r=(0, 0, 6 * out_), l=(0, 0, -6 * out_))
        return out

    def stunned(t):                 # 1.2 s loop: slumped and swaying
        out = {}
        w_ = wave(t, 1.2)
        body(out, t=(0.03 * w_, -0.16, 0.05), r=(11 + 2 * wave(t, 0.6), 0, 6 * w_), squash=0.1 + 0.015 * wave(t, 0.6))
        braced(out, 0.55, 1.2)
        return out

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
