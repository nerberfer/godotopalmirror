"""Vine Lasher in 3D, built from the sprite's own art (frame 0 of `assets/sprites/vine_lasher.png`).

    python3 tools/models/vine_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes vine_lasher.glb (default: assets/models/enemies/).

The sprite is a front view of a carnivorous plant: a flytrap head (a spiny green upper lobe and a darker lower lobe,
a pink maw lined with pale teeth between them) on a long thorny stalk, rooted in a dirt mound, standing on arched
root legs, with a bud on a short branch at its side. The model keeps the sprite's size and place (pixel_size 0.028,
about 3 m tall) and is built as a real plant:
    - the trap is two lobes hinged at the back, like a venus flytrap: each a half shell painted from the drawing (the
      upper lobe from the drawn upper head, the lower from the drawn lower head, projected straight on), with a
      pink inside taken from the drawn maw (its veins, darkening and glowing faintly toward the throat), interlocking
      pale teeth along both rims and a crest of green spines on top; the lobes open and snap shut
    - the stalk is a thorny tube rising from the mound in an S, carrying the trap out over its front
    - four arched root legs (the drawing shows the two at the sides) ending in pointed root tips dug into the floor
    - the bud on a short branch, with the drawing's red band
    - the dirt mound, lumpy, in the drawing's soil colours

It is one skinned mesh on a skeleton:
    Root                the model's origin on the floor (the mound and the legs' hips hang off it)
      S0 .. S4          the stalk, base to neck
        Head            the trap, at its hinge (pitch, turn)
          Upper, Lower  the two lobes (open / snap shut)
        B0, B1          (on S1) the bud's branch and the bud
      L<i>_0 .. L<i>_2  each root leg: hip, knee, ankle (i: 0 front right, 1 front left, 2 back right, 3 back left)

The model faces +Z with its origin on the floor. Clips (game names in brackets): idle [float], whip_l / whip_r
(the High-low whip from your left / right: low sweep at W_LOW, high snap W_SWEEP + W_HIGH later, the bite W_SWEEP + W_BITE
after that; AbVineWhip runs the same timeline), stuck (loops, jaws in the soil), rip (tears free), snare [snare] (the vine leaves the mouth at 1.1 s), stunned [stunned], die (the death clip).
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, write_glb
from spore_rig import Builder, bump, cone, ease, hexc, qaxis, qmul, ramp, solid_texture, sphere, torus

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'vine_lasher.png')
FW, FH = 104, 112             # one frame of the sheet
M_PER_PX = 0.028              # the sprite's pixel_size in the scene
OUTLINE = 0.02                # hull outline, metres (the game draws its own; this one is hidden)
MAW_GLOW = 0.55               # how strongly the throat glows

# ---- the trap (metres). The lobes hang off the hinge H, reaching forward (+Z) RZ*2.
H = np.array([-0.3, 2.2, -0.28])     # the hinge, in the model's frame
RX = 0.8                      # half the trap's width (the drawn head is 56 px = 1.57 m wide)
RZ = 0.56                     # half its length, hinge to the front rim
RY_UP, RY_LO = 0.4, 0.3       # how deep the upper and the lower lobe are
CUP = 0.55                    # how far the pink inside is cupped into each lobe (share of its depth)
REST_OPEN = 13.0              # each lobe's opening at rest, degrees (the drawing shows the maw open a little)
HEAD_PITCH = 9.0              # the trap tips down toward you, degrees
TEETH_UP, TEETH_LO = 13, 12   # teeth on each rim
TOOTH_LEN = 0.19

# where each texture comes from in the drawing (x0, y0, x1, y1, sprite pixels)
UPPER_SRC = (10, 6, 66, 23)   # the upper lobe: below the spikes down to the maw
LOWER_SRC = (12, 35, 62, 45)  # the lower lobe
MAW_SRC = (12, 23, 64, 36)    # the maw
PINKS = {'99454f', '501c2f', '75303f', '7d3a45'}
CREAMS = {'c8bb9d', '9f947f', 'e0d6bd'}

# the stalk: control points from the mound up to the hinge (it leans the way the drawing does, then carries the
# trap out over the front)
STALK_PTS = [(0.08, 0.22, -0.02), (0.06, 0.7, -0.14), (-0.08, 1.2, -0.32), (-0.26, 1.7, -0.42), (-0.32, 2.05, -0.38),
             (-0.3, 2.22, -0.26)]
STALK_SEGS = [0.0, 0.22, 0.44, 0.64, 0.84]     # S0..S4 along it
STALK_R = (0.2, 0.13)         # base and neck radius
LEG_SEGS = [0.0, 0.42, 0.78]
LEG_AZ = [72.0, -68.0, 142.0, -136.0]          # degrees from the front (+Z), + to the right (+X)
LEG_REACH = [1.42, 1.38, 1.2, 1.25]
BUD_ROOT_S = 0.28             # where the bud's branch leaves the stalk
BUD_AT = np.array([0.74, 1.08, 0.08])
BUD_R = 0.13
MOUND = (0.82, 0.36, 0.78)    # the dirt mound's radii
# Thorn hydra (Drayton, Dec 20 2026: "kind of just a boring piranha plant", and stepping back beat the whip): two long
# whip vines, each ending in a lesser trap, grow from the front of the mound. Bound straight out along VINE_AZ; every
# clip bends them (vine_pose), the rest pose coiled on the floor.
VINE_AZ = (38.0, -38.0)       # W0 on the right (+X), W1 on the left
VINE_ROOT = 0.6               # out from the middle, at the mound's edge
VINE_Y = 0.22
VINE_N = 10                   # joints W<v>_0 .. W<v>_9
VINE_SEG = 0.62               # between joints: 6.2 m of vine, then the head (Drayton: the whip needed more range)
VINE_R = (0.11, 0.05)
HEAD_SCALE = 0.42             # the lesser traps, as a share of the main one (about 0.5 m long)
HEAD_OPEN = 14.0              # their rest opening, degrees each lobe
# The High-low whip (AbVineWhip mirrors these): wind low, sweep low (jump it), rear, snap high (duck it), bite the floor
W_LOW = 1.2                   # low wind-up (WIND_STD)
W_SWEEP = 0.42                # each sweep
W_HIGH = 0.9                  # from the low sweep's end to the high one's start (WIND_QUICK)
W_BITE = 0.15                 # the high sweep's end to the jaws in the soil
W_HALF = 75.0                 # each sweep runs from W_HALF degrees on one side to W_HALF on the other
L_STRIKE = 1.2               # the Latch's wind-up (AbVineLatch: WIND_STD); the vine thrusts out here


def px_to_m(x, y):
    return np.array([(x - FW / 2) * M_PER_PX, 1.45 + (FH / 2 - y) * M_PER_PX])


def hx(c):
    return '%02x%02x%02x' % tuple(int(v) for v in c[:3])


# ===================================================================== the drawing
def load_frame():
    return np.array(Image.open(SPRITE).convert('RGBA').crop((0, 0, FW, FH))).astype(float)


def masked_fill(rgb, ok):
    _, (iy, ix) = ndimage.distance_transform_edt(~ok, return_indices=True)
    return rgb[iy, ix]


def classes(a):
    rgb, alpha = a[:, :, :3], a[:, :, 3]
    keys = np.array([[hx(rgb[y, x]) for x in range(FW)] for y in range(FH)])
    black = (rgb.sum(2) < 40) | (alpha == 0) | (keys == '3f4662') | (keys == '0b110e')
    pink = np.isin(keys, list(PINKS))
    cream = np.isin(keys, list(CREAMS))
    return rgb, black, pink, cream


SKIN_GREENS = {'848338', 'a7a348', '616328', '3e4318', '515122', '3c3d18', '80853e', '656b34'}


def skin_texture(a, src, scale=2):
    """A lobe's outer skin: the drawn head over src, keeping only its greens (the outline, the teeth, the maw and
    the drawing's grey and blue edge pixels painted over with the nearest green)."""
    rgb = a[:, :, :3]
    keys = np.array([[hx(rgb[y, x]) for x in range(FW)] for y in range(FH)])
    good = np.isin(keys, list(SKIN_GREENS)) & (a[:, :, 3] > 0)
    filled = masked_fill(rgb, good)
    x0, y0, x1, y1 = src
    crop = filled[y0:y1, x0:x1]
    # a little noise of the drawing's own darks so the stretched sides aren't flat
    img = Image.fromarray(np.dstack([crop, np.full(crop.shape[:2], 255.0)]).astype(np.uint8), 'RGBA')
    return img.resize((img.width * scale, img.height * scale), Image.NEAREST)


def maw_texture(a):
    """The trap's inside: the drawn maw's vein stripes (teeth and outline painted out), running from the rim (v = 0)
    back to the throat (v = 1), darkening toward the throat."""
    rgb, black, pink, cream = classes(a)
    filled = masked_fill(rgb, pink)
    x0, y0, x1, y1 = MAW_SRC
    cols = filled[y0:y1, x0:x1].mean(0)                 # one colour per column: the vein stripes
    W, Hh = cols.shape[0], 32
    rng = np.random.default_rng(5)
    deep = hexc('3a1022')
    t = np.zeros((Hh, W, 3))
    for j in range(Hh):
        k = j / (Hh - 1)
        for i in range(W):
            c = cols[i] * (1 - 0.15 * rng.random())
            if rng.random() < 0.06:
                c = hexc('501c2f')
            t[j, i] = c * (1 - 0.75 * k ** 1.5) + deep * 0.75 * k ** 1.5
    for j in range(2):                                   # a pale lip at the rim
        t[j] = t[j] * 0.4 + hexc('b8707a') * 0.6
    return Image.fromarray(np.dstack([t, np.full((Hh, W), 255.0)]).astype(np.uint8), 'RGBA')


def glow_texture(maw):
    """Emission for the maw: only the throat glows."""
    arr = np.array(maw).astype(float)
    Hh = arr.shape[0]
    k = np.clip((np.arange(Hh) / (Hh - 1) - 0.35) / 0.65, 0, 1) ** 1.3
    g = np.zeros_like(arr)
    g[:, :, :3] = (np.array([1.0, 0.32, 0.4]) * 255 * k[:, None, None])
    g[:, :, 3] = 255
    return Image.fromarray(g.astype(np.uint8), 'RGBA')


def bark_texture(seed, light='80853e', mid=('656b34', '49502a'), dark='2e3620', deepest='121c17', tip=None):
    """16 (round) x 64 (along): the drawn stalk's lit stripe, mid tones and dark side, uneven growth rings and specks."""
    rng = np.random.default_rng(seed)
    W, Hh = 16, 64
    L, M1, M2, D, DD = (hexc(c) for c in (light, mid[0], mid[1], dark, deepest))
    t = np.zeros((Hh, W, 3))
    rings = rng.random(Hh) < 0.12
    for y in range(Hh):
        for x in range(W):
            u = x / W
            c = L if 0.05 <= u < 0.22 else (M1 if u < 0.38 else (M2 if u < 0.6 else (D if u < 0.85 else DD)))
            if rings[y] and rng.random() < 0.8:
                c = c * 0.7
            if rng.random() < 0.05:
                c = hexc('3e4318')
            t[y, x] = c
    if tip is not None:
        y0 = int(0.88 * Hh)
        for y in range(y0, Hh):
            t[y] = t[y] * 0.5 + hexc(tip) * 0.5
    return Image.fromarray(np.dstack([t, np.full((Hh, W), 255.0)]).astype(np.uint8), 'RGBA')


def dirt_texture(seed):
    rng = np.random.default_rng(seed)
    cols = [hexc(c) for c in ('2f251e', '413224', '53402a', '1c1718')]
    W = Hh = 32
    t = np.zeros((Hh, W, 3))
    base = ndimage.gaussian_filter(rng.random((Hh, W)), 1.5, mode='wrap')
    base = (base - base.min()) / (base.max() - base.min())
    for y in range(Hh):
        for x in range(W):
            v = base[y, x]
            c = cols[0] if v < 0.45 else (cols[1] if v < 0.7 else cols[2])
            if rng.random() < 0.08:
                c = cols[3]
            t[y, x] = c
    return Image.fromarray(np.dstack([t, np.full((Hh, W), 255.0)]).astype(np.uint8), 'RGBA')


# ===================================================================== geometry helpers
def curve(points, n=200):
    """Catmull-Rom through points, returned as s -> point with s along the arc length (0..1)."""
    P = [np.asarray(p, float) for p in points]
    P = [2 * P[0] - P[1]] + P + [2 * P[-1] - P[-2]]
    dense = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(n):
            t = k / n
            dense.append(0.5 * (2 * p1 + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                                + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
    dense.append(P[-2])
    dense = np.array(dense)
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(dense, axis=0), axis=1))]
    L /= L[-1]

    def at(s):
        s = min(1.0, max(0.0, s))
        return np.array([np.interp(s, L, dense[:, k]) for k in range(3)])
    return at


def chain_weights(s, segs, chain, parent):
    """Blend between neighbouring joints round each joint's pivot (like the puffer's tentacles)."""
    n = len(segs)
    k = max(i for i in range(n) if segs[i] <= s + 1e-9)
    if k == n - 1:
        f = (s - segs[k]) / (1 - segs[k])
        return {chain[k]: 1.0} if f >= 0.3 or k == 0 else {chain[k]: 0.5 + f / 0.6, chain[k - 1]: 0.5 - f / 0.6}
    f = (s - segs[k]) / (segs[k + 1] - segs[k])
    prev = chain[k - 1] if k > 0 else parent
    if f < 0.5:
        return {chain[k]: 0.5 + f, prev: 0.5 - f} if prev is not None else {chain[k]: 1.0}
    return {chain[k]: 1.5 - f, chain[k + 1]: f - 0.5}


def build_tube(B, mat, at, radius, segs, chain, parent, n_len=30, sides=8, side_hint=(1.0, 0.0, 0.0)):
    ss = np.linspace(0, 1, n_len + 1)
    pts = [at(s) for s in ss]
    hint = np.asarray(side_hint, float)
    rings, frames = [], []
    for i, s in enumerate(ss):
        t = pts[min(i + 1, n_len)] - pts[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        a = hint - t * np.dot(hint, t)
        if np.linalg.norm(a) < 1e-4:
            a = np.cross(t, [0, 0, 1.0])
        a /= np.linalg.norm(a)
        b = np.cross(t, a)
        frames.append((a, b))
        r = radius(s)
        rings.append([pts[i] + r * (math.cos(k * math.tau / sides) * a + math.sin(k * math.tau / sides) * b)
                      for k in range(sides + 1)])
    for i in range(n_len):
        j0, j1 = chain_weights(ss[i], segs, chain, parent), chain_weights(ss[i + 1], segs, chain, parent)
        v0, v1 = ss[i], ss[i + 1]
        ref = (pts[i] + pts[i + 1]) / 2
        for k in range(sides):
            u0, u1 = k / sides, (k + 1) / sides
            A, Bq, C, D = rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]
            B.tri(mat, A, Bq, C, (u0, v0), (u1, v0), (u1, v1), j0, j0, j1, outward_from=ref)
            B.tri(mat, A, C, D, (u0, v0), (u1, v1), (u0, v1), j0, j1, j1, outward_from=ref)
    # caps
    for end, i in ((0, 0), (1, n_len)):
        if radius(ss[i]) < 1e-3:
            continue
        jw = chain_weights(ss[i], segs, chain, parent)
        c = pts[i]
        out = c + (pts[i] - pts[1 if i == 0 else n_len - 1])
        for k in range(sides):
            B.tri(mat, rings[i][k], rings[i][k + 1], c, (0.5, ss[i]), (0.5, ss[i]), (0.5, ss[i]), jw, jw, jw,
                  outward_from=2 * c - out)
    return pts, frames


def rotx(deg):
    a = math.radians(deg)
    c, s = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s], [0, s, c]])


# ===================================================================== the trap
def lobe_point(sign, fx, fz, ry):
    """A point on a lobe's shell in the hinge frame: fx across (-1..1), fz along (-1 hinge .. 1 front), on the
    ellipse of the lobe's outline; sign +1 upper, -1 lower."""
    r2 = fx * fx + fz * fz
    return np.array([RX * fx, sign * ry * math.sqrt(max(0.0, 1 - r2)), RZ + RZ * fz])


def build_lobe(B, sign, ry, m_skin, src, skin_tex, m_maw, jw, to_world):
    """The shell (outer skin, projected straight on from the drawing) and its cupped pink inside."""
    na, nr = 40, 12
    x0, y0, x1, y1 = src
    tw, th = skin_tex.size

    def uv_skin(p_local):
        u = (p_local[0] + RX) / (2 * RX)
        # how far round the shell from the rim (0) to the crest (1), so the drawing spreads evenly over the dome
        # instead of its top row stretching over the whole crest
        h = 1 - math.acos(min(1.0, abs(p_local[1]) / ry)) / (math.pi / 2)
        v = 1 - h if sign > 0 else h                    # the drawn upper head's top row is the crest
        return (min(0.999, max(0.001, u)), min(0.999, max(0.001, v)))

    def shell(phi, th_):
        # phi from the crest (0) to the rim (pi/2); th_ round the outline (0 at the front)
        fx, fz = math.sin(phi) * math.sin(th_), math.sin(phi) * math.cos(th_)
        return lobe_point(sign, fx, fz, ry)

    ctr_out = to_world(np.array([0.0, -sign * ry, RZ]))
    for r in range(nr):
        p0, p1 = r / nr * math.pi / 2, (r + 1) / nr * math.pi / 2
        for k in range(na):
            a0, a1 = k / na * math.tau, (k + 1) / na * math.tau
            A, Bp, C, D = shell(p0, a0), shell(p0, a1), shell(p1, a1), shell(p1, a0)
            W = [to_world(q) for q in (A, Bp, C, D)]
            U = [uv_skin(q) for q in (A, Bp, C, D)]
            if r > 0:
                B.tri(m_skin, W[0], W[1], W[2], U[0], U[1], U[2], jw, jw, jw, outward_from=ctr_out)
            B.tri(m_skin, W[0], W[2], W[3], U[0], U[2], U[3], jw, jw, jw, outward_from=ctr_out)
    # the inside: a cupped disc over the rim, facing the other lobe
    rings, na2 = 8, 40

    def inner(rr, th_):
        fx, fz = rr * math.sin(th_), rr * math.cos(th_)
        y = sign * ry * CUP * (1 - rr * rr)
        return np.array([RX * fx, y, RZ + RZ * fz])

    def uv_in(p_local):
        return ((p_local[0] + RX) / (2 * RX), min(0.999, max(0.001, 1 - p_local[2] / (2 * RZ))))
    above = to_world(np.array([0.0, sign * ry * 3, RZ]))
    for r in range(rings):
        r0, r1 = r / rings, (r + 1) / rings
        for k in range(na2):
            a0, a1 = k / na2 * math.tau, (k + 1) / na2 * math.tau
            A, Bp, C, D = inner(r0, a0), inner(r0, a1), inner(r1, a1), inner(r1, a0)
            W = [to_world(q) for q in (A, Bp, C, D)]
            U = [uv_in(q) for q in (A, Bp, C, D)]
            if r > 0:
                B.tri(m_maw, W[0], W[1], W[2], U[0], U[1], U[2], jw, jw, jw, outward_from=above)
            B.tri(m_maw, W[0], W[2], W[3], U[0], U[2], U[3], jw, jw, jw, outward_from=above)


def build_teeth(B, sign, ry, n, m_tooth, jw, to_world, offset):
    """Pale teeth along the rim, leaning out a little and pointing at the other lobe (they interlock: the two rims'
    teeth are offset by half a step)."""
    span = math.radians(150)
    for i in range(n):
        th_ = -span + (i + offset) / (n - 1 + 2 * offset) * 2 * span
        fx, fz = math.sin(th_), math.cos(th_)
        p = np.array([RX * fx * 0.98, 0.0, RZ + RZ * fz * 0.98])
        out = np.array([fx / RX, 0.0, fz / RZ])
        out /= np.linalg.norm(out)
        axis = out * 0.42 + np.array([0, -sign, 0])
        front = 0.75 + 0.25 * math.cos(th_)                      # the front teeth are longest
        L = TOOTH_LEN * front * (0.85 + 0.3 * ((i * 7) % 5) / 4)
        tip = p + axis / np.linalg.norm(axis) * L
        base_w, tip_w = to_world(p), to_world(tip)
        cone(B, m_tooth, base_w, tip_w - base_w, 0.032 * (0.8 + 0.4 * front), np.linalg.norm(tip_w - base_w) * 0.95,
             jw, sides=5, twist=i, u_side=1 / 6, u_tip=5 / 6)


def build_spines(B, ry, m_spine, jw, to_world):
    """The crest of green spines on the upper lobe (the drawing's crown), swept back a little."""
    rows = [(0.15, [-0.78, -0.5, -0.2, 0.12, 0.42, 0.7], 1.0), (0.55, [-0.62, -0.05, 0.55], 0.75),
            (-0.35, [-0.55, 0.0, 0.5], 0.8)]
    for fz, fxs, size in rows:
        for j, fx in enumerate(fxs):
            r2 = fx * fx + fz * fz
            if r2 >= 0.95:
                continue
            p = lobe_point(1, fx, fz, ry)
            n = np.array([p[0] / RX ** 2, p[1] / ry ** 2, (p[2] - RZ) / RZ ** 2])
            n /= np.linalg.norm(n)
            axis = n + np.array([0.0, 0.5, -0.25])
            L = (0.2 + 0.07 * ((j * 3) % 3) / 2) * size
            pw = to_world(p)
            tw = to_world(p + axis / np.linalg.norm(axis) * L)
            cone(B, m_spine, pw, tw - pw, 0.055 * size, np.linalg.norm(tw - pw), jw, sides=5, twist=j,
                 u_side=0.375, u_tip=0.875)


# ===================================================================== leaves, moss, lesser traps
def leaf_texture(base=('2e3620', '3e4318', '515122', '616328', '80853e'), rib='a7a348', seed=0, w=16, h=48):
    """A leaf: dark edges to a lighter middle, a pale midrib, side veins running out toward the tip."""
    rng = np.random.default_rng(seed)
    cols = [hexc(c) for c in base]
    t = np.zeros((h, w, 3))
    for y in range(h):
        for x in range(w):
            d = abs((x + 0.5) / w - 0.5) * 2                    # 0 middle, 1 edge
            k = int(min(len(cols) - 1, max(0, (1 - d) * (len(cols) - 0.2) + rng.uniform(-0.4, 0.4))))
            c = cols[k]
            vy = (y + d * 6) % 7                                 # side veins slanting toward the tip
            if vy < 1.0 and d < 0.85:
                c = (c + hexc(rib)) / 2
            if d < 0.13:
                c = hexc(rib)
            t[h - 1 - y, x] = c
    return Image.fromarray(np.dstack([t, np.full((h, w), 255.0)]).astype(np.uint8), 'RGBA')


def frame(out, up=(0, 1.0, 0)):
    out = np.asarray(out, float)
    out /= np.linalg.norm(out)
    up = np.asarray(up, float)
    side = np.cross(up, out)
    if np.linalg.norm(side) < 1e-4:
        side = np.cross([1.0, 0, 0], out)
    side /= np.linalg.norm(side)
    return out, side, np.cross(out, side)


def leaf(B, mat, base, out, length, width, jw, lift=0.25, droop=0.6, curl=0.15, twist=0.0, up=(0, 1.0, 0), frill=0.12):
    """A broad, serrated leaf: rises from `base` along `out`, arches and droops at the tip, cupped along its midrib."""
    o, side, u = frame(out, up)
    if twist:
        c, s_ = math.cos(twist), math.sin(twist)
        side, u = side * c + u * s_, u * c - side * s_
    nL, nW = 10, 4

    def pt(s, x):
        w = width * math.sin(math.pi * min(1.0, s * 1.08)) ** 0.75 * (1 + frill * math.sin(s * 38))
        h = length * (lift * s - droop * s * s) + curl * width * (1 - x * x)
        return np.asarray(base, float) + o * length * s + side * w * x + u * h
    below = np.asarray(base, float) - u * 50
    for i in range(nL):
        for k in range(nW):
            s0, s1 = i / nL, (i + 1) / nL
            x0, x1 = -1 + 2 * k / nW, -1 + 2 * (k + 1) / nW
            A, Bq, C, D = pt(s0, x0), pt(s0, x1), pt(s1, x1), pt(s1, x0)
            ua, ub, uc, ud = ((x0 + 1) / 2, s0), ((x1 + 1) / 2, s0), ((x1 + 1) / 2, s1), ((x0 + 1) / 2, s1)
            B.tri(mat, A, Bq, C, ua, ub, uc, jw, jw, jw, outward_from=below)
            B.tri(mat, A, C, D, ua, uc, ud, jw, jw, jw, outward_from=below)


def moss(B, mat, centre, rx, rz, y0, jw, n=26, seed=4):
    rng = np.random.default_rng(seed)
    for _ in range(n):
        a = rng.uniform(0, math.tau)
        r = math.sqrt(rng.uniform(0.15, 1.0))
        x, z = rx * r * math.sin(a), rz * r * math.cos(a)
        y = y0 * math.sqrt(max(0.0, 1 - r * r)) - 0.02
        sphere(B, mat, np.asarray(centre) + np.array([x, y, z]), rng.uniform(0.05, 0.1), jw,
               lambda p: (rng.uniform(0.1, 0.9), 0.5), segs=6, rings=4, squash=(1.2, 0.45, 1.2))


def mini_trap(B, ctx, tip, d, scale, jw, open_deg=22.0, jw_lo=None):
    """A small snapping trap at a vine's tip: the main trap's lobes and teeth, shrunk, opening along `d`."""
    d = np.asarray(d, float) / np.linalg.norm(d)
    x = np.cross([0, 1.0, 0], d)
    x /= np.linalg.norm(x)
    y = np.cross(d, x)
    M = np.column_stack([x, y, d])
    base = np.asarray(tip, float)

    def fn(op):
        R = rotx(op)
        return lambda p: base + M @ (scale * (R @ (np.asarray(p, float) - np.array([0, 0, 0.0]))))
    up_w, lo_w = fn(-open_deg), fn(open_deg)
    build_lobe(B, 1, RY_UP, ctx['m_up'], UPPER_SRC, ctx['up_tex'], ctx['m_maw'], jw, up_w)
    build_lobe(B, -1, RY_LO, ctx['m_lo'], LOWER_SRC, ctx['lo_tex'], ctx['m_maw'], jw_lo or jw, lo_w)
    build_teeth(B, 1, RY_UP, 9, ctx['m_tooth'], jw, up_w, 0.0)
    build_teeth(B, -1, RY_LO, 8, ctx['m_tooth'], jw_lo or jw, lo_w, 0.5)



# ===================================================================== the model
def vine_lasher(extra=None):
    """`extra(B, J, ctx)`: adds parts before the mesh is bound (vine_concepts.py)."""
    a = load_frame()
    up_tex = skin_texture(a, UPPER_SRC)
    lo_tex = skin_texture(a, LOWER_SRC)
    maw = maw_texture(a)
    m_up = Material('lasher_upper', tex=up_tex)
    m_lo = Material('lasher_lower', tex=lo_tex)
    m_maw = Material('lasher_maw', tex=maw, emissive=(MAW_GLOW,) * 3, emissive_tex=True, rough=0.6)
    m_maw.emissive_img = glow_texture(maw)
    m_tooth = Material('tooth', tex=solid_texture(['7d735f', '9f947f', 'c8bb9d', 'e0d6bd', 'e0d6bd', 'c8bb9d']))
    m_spine = Material('spine', tex=solid_texture(['3e4318', '616328', '848338', 'a7a348']))
    m_stalk = Material('stalk', tex=bark_texture(7))
    m_leg = Material('root_leg', tex=bark_texture(9, tip='1c1718'))
    m_dirt = Material('dirt', tex=dirt_texture(3))
    m_bud = Material('bud', tex=solid_texture(['3e4318', '616328', '848338', 'a7a348']))
    m_band = Material('bud_band', tex=solid_texture(['501c2f', '75303f', '99454f']))

    mesh = Mesh('VineLasher', outline=OUTLINE, smooth=True)
    B = Builder(mesh)

    # ---- skeleton
    stalk_at = curve(STALK_PTS)
    root = Node('VineLasher')
    rootj = root.add(Node('Root'))
    order = [rootj]
    stalk = []
    parent, prev = rootj, np.zeros(3)
    for k, s in enumerate(STALK_SEGS):
        p = stalk_at(s)
        nd = parent.add(Node('S%d' % k, t=p - prev))
        stalk.append(nd)
        parent, prev = nd, p
    order += stalk
    head = stalk[-1].add(Node('Head', t=H - prev))
    upper = head.add(Node('Upper'))
    lower = head.add(Node('Lower'))
    order += [head, upper, lower]
    # the bud's branch, off S1
    bud_root = stalk_at(BUD_ROOT_S)
    s1p = stalk_at(STALK_SEGS[1])
    b0 = stalk[1].add(Node('B0', t=bud_root - s1p))
    bud_mid = bud_root + (BUD_AT - bud_root) * 0.55 + np.array([0, 0.12, 0])
    b1 = b0.add(Node('B1', t=BUD_AT - bud_root))
    order += [b0, b1]
    # the legs
    leg_paths, legs = [], []
    for i, (az, reach) in enumerate(zip(LEG_AZ, LEG_REACH)):
        a_ = math.radians(az)
        out = np.array([math.sin(a_), 0.0, math.cos(a_)])
        side = np.cross([0, 1.0, 0], out)
        hip = np.array([0.0, 0.3, 0.0]) + out * 0.32
        knee = out * (0.55 * reach) + np.array([0, 0.95, 0]) + side * 0.06 * (1 if i % 2 else -1)
        ankle = out * (0.92 * reach) + np.array([0, 0.45, 0])
        foot = out * reach + np.array([0, -0.04, 0])
        at = curve([hip, out * 0.3 * reach + np.array([0, 0.75, 0]), knee, ankle, foot])
        leg_paths.append((at, out, side))
        chain = []
        parent, prev = rootj, np.zeros(3)
        for k, s in enumerate(LEG_SEGS):
            p = at(s)
            nd = parent.add(Node('L%d_%d' % (i, k), t=p - prev))
            chain.append(nd)
            parent, prev = nd, p
        legs.append(chain)
        order += chain
    # the whip vines
    vine_dirs = []
    for v, az in enumerate(VINE_AZ):
        a_ = math.radians(az)
        d = np.array([math.sin(a_), 0.0, math.cos(a_)])
        base = d * VINE_ROOT + np.array([0, VINE_Y, 0])
        vine_dirs.append((base, d))
        parent, prev = rootj, np.zeros(3)
        for k in range(VINE_N):
            p = base + d * VINE_SEG * k
            nd = parent.add(Node('W%d_%d' % (v, k), t=p - prev))
            order.append(nd)
            parent, prev = nd, p
        tip = base + d * VINE_SEG * (VINE_N - 1)
        order.append(parent.add(Node('W%dU' % v)))
        order.append(parent.add(Node('W%dL' % v)))
    J = {nd.name: i for i, nd in enumerate(order)}

    # ---- the trap: the lobes are built at their rest opening, the trap tipped down, in the model's frame
    pitch = rotx(HEAD_PITCH)

    def world_fn(open_deg):
        R = pitch @ rotx(open_deg)
        return lambda p: H + R @ np.asarray(p, float)
    up_w, lo_w = world_fn(-REST_OPEN), world_fn(REST_OPEN)
    ju, jl = {J['Upper']: 1.0}, {J['Lower']: 1.0}
    build_lobe(B, 1, RY_UP, m_up, UPPER_SRC, up_tex, m_maw, ju, up_w)
    build_lobe(B, -1, RY_LO, m_lo, LOWER_SRC, lo_tex, m_maw, jl, lo_w)
    build_teeth(B, 1, RY_UP, TEETH_UP, m_tooth, ju, up_w, 0.0)
    build_teeth(B, -1, RY_LO, TEETH_LO, m_tooth, jl, lo_w, 0.5)
    build_spines(B, RY_UP, m_spine, ju, up_w)
    # the hinge: a knot of stalk where the lobes meet it
    jh = {J['Head']: 1.0}
    sphere(B, m_stalk, H + pitch @ np.array([0, -0.06, -0.1]), 0.11, jh, lambda p: (0.2, 0.5), segs=10, rings=6,
           squash=(1.3, 1.0, 0.9))

    # ---- the stalk, with thorns
    sj = [J[nd.name] for nd in stalk]
    pts, frames = build_tube(B, m_stalk, stalk_at, lambda s: STALK_R[0] + (STALK_R[1] - STALK_R[0]) * s ** 0.8
                             + 0.05 * max(0.0, 1 - s / 0.08), STALK_SEGS, sj, J['Root'], n_len=36, sides=9)
    rng = np.random.default_rng(12)
    for k in range(9):
        s = 0.12 + 0.08 * k + rng.uniform(-0.02, 0.02)
        p = stalk_at(s)
        t = stalk_at(s + 0.01) - stalk_at(s - 0.01)
        t /= np.linalg.norm(t)
        ang = k * 2.4 + 0.5
        a_, b_ = frames[int(s * 36)]
        out = math.cos(ang) * a_ + math.sin(ang) * b_
        r = STALK_R[0] + (STALK_R[1] - STALK_R[0]) * s ** 0.8
        cone(B, m_spine, p + out * r * 0.8, out + t * 0.55, 0.04, 0.15 + 0.05 * rng.random(),
             chain_weights(s, STALK_SEGS, sj, J['Root']), sides=4, twist=k, u_side=0.375, u_tip=0.875)

    # ---- the bud on its branch
    bj = [J['B0'], J['B1']]
    bud_at = curve([bud_root, bud_mid, BUD_AT])
    build_tube(B, m_stalk, bud_at, lambda s: 0.075 - 0.025 * s, [0.0, 0.85], bj, sj[1], n_len=10, sides=7)
    jb = {J['B1']: 1.0}
    bud_c = BUD_AT + np.array([0.04, 0.08, 0.0])
    sphere(B, m_bud, bud_c, BUD_R, jb, lambda p: ((0.5 + 3 * max(0.0, (p - bud_c)[1] / BUD_R) // 1 * 0.999) / 4 if False
                                                  else (0.375 + 0.25 * (p - bud_c)[1] / BUD_R + 0.25) / 1.0, 0.5),
           segs=10, rings=7, squash=(1.0, 0.85, 1.0))
    torus(B, m_band, bud_c - np.array([0, 0.01, 0]), BUD_R * 0.98, 0.028, jb, lambda f: (0.5, 0.5), segs=14, sides=5)

    # ---- the legs
    for i, ((at, out, side), chain) in enumerate(zip(leg_paths, legs)):
        cj = [J[nd.name] for nd in chain]

        def lr(s):
            r = 0.105 * (1 - s) + 0.05 * s
            if s > 0.88:
                r *= max(0.0, 1 - (s - 0.88) / 0.12)
            return r
        _, lf = build_tube(B, m_leg, at, lr, LEG_SEGS, cj, J['Root'], n_len=26, sides=7, side_hint=side)
        for k, s in enumerate((0.3, 0.55, 0.72)):          # a few thorns along the top
            p = at(s)
            up = np.array([0, 1.0, 0]) + out * 0.3 + side * (0.4 if k % 2 else -0.4)
            cone(B, m_spine, p + up / np.linalg.norm(up) * lr(s) * 0.7, up, 0.03, 0.1,
                 chain_weights(s, LEG_SEGS, cj, J['Root']), sides=4, twist=k + i, u_side=0.375, u_tip=0.875)

    # ---- the whip vines: barbed, leafy, a lesser trap on each
    m_leaf = Material('leaf', tex=leaf_texture(seed=1), double=True)
    m_moss = Material('moss', tex=solid_texture(['3e4318', '515122', '616328', '80853e']))
    m_vine = Material('whip_vine', tex=bark_texture(11))
    m_thorn = Material('thorn', tex=solid_texture(['3a2c22', '5a4632', 'c8bb9d', 'e0d6bd']))
    ctx_trap = dict(m_up=m_up, m_lo=m_lo, up_tex=up_tex, lo_tex=lo_tex, m_maw=m_maw, m_tooth=m_tooth)
    vsegs = [k / (VINE_N - 1) for k in range(VINE_N - 1)]
    for v, (base, d) in enumerate(vine_dirs):
        chain = [J['W%d_%d' % (v, k)] for k in range(VINE_N)]
        tip = base + d * VINE_SEG * (VINE_N - 1)
        at = curve([base, (base + tip) / 2, tip])
        side = np.cross([0, 1.0, 0], d)

        def vr(s_):
            return VINE_R[0] + (VINE_R[1] - VINE_R[0]) * s_ + 0.05 * max(0.0, 1 - s_ / 0.05)
        build_tube(B, m_vine, at, vr, vsegs, chain[:-1], J['Root'], n_len=60, sides=8, side_hint=side)
        rng = np.random.default_rng(40 + v)
        n = 16
        for k in range(n):                                    # hooked thorns, pointing back toward the root
            s_ = (k + 0.6) / (n + 0.5)
            p = at(s_)
            a = k * 2.1 + v
            up = np.array([0, 1.0, 0])
            out = math.cos(a) * side + math.sin(a) * up
            jw = chain_weights(s_ * (VINE_N - 1) / (VINE_N - 1), vsegs, chain[:-1], J['Root'])
            cone(B, m_thorn, p + out * vr(s_) * 0.8, out - d * 0.6, 0.033, 0.12 + 0.05 * (1 - s_), jw, sides=4,
                 twist=k, u_side=0.375, u_tip=0.875)
            if k % 4 == 1:                                    # leaf tufts
                leaf(B, m_leaf, p + out * vr(s_), out + d * 0.8, 0.36, 0.11, jw, lift=0.4, droop=0.8)
        # the lesser trap, hinged at the tip joint (a collar of leaves where it meets the vine)
        jt = {J['W%d_%d' % (v, VINE_N - 1)]: 1.0}
        mini_trap(B, ctx_trap, tip, d, HEAD_SCALE, {J['W%dU' % v]: 1.0}, HEAD_OPEN, jw_lo={J['W%dL' % v]: 1.0})
        for k in range(5):
            a = k * math.tau / 5 + 0.3
            out = math.cos(a) * side + math.sin(a) * np.array([0, 1.0, 0])
            leaf(B, m_leaf, tip - d * 0.05 + out * 0.05, out - d * 0.7, 0.22, 0.08, jt, lift=0.2, droop=0.3)

    # ---- detail round the base: broad leaves between the root legs, moss on the mound, leaves up the stalk
    jr = {J['Root']: 1.0}
    rng = np.random.default_rng(5)
    for az in (0, 108, 180, 250, 310):
        a_ = math.radians(az + rng.uniform(-10, 10))
        out = np.array([math.sin(a_), 0.0, math.cos(a_)])
        leaf(B, m_leaf, out * 0.35 + np.array([0, 0.3, 0]), out + np.array([0, 0.25, 0]), rng.uniform(1.0, 1.25),
             rng.uniform(0.28, 0.34), jr, lift=0.45, droop=0.75, twist=rng.uniform(-0.3, 0.3))
    moss(B, m_moss, (0, 0, 0), MOUND[0], MOUND[2], MOUND[1], jr, seed=6)
    for k, s_ in enumerate((0.3, 0.52, 0.7)):
        p = stalk_at(s_)
        a = k * 2.3 + 0.6
        leaf(B, m_leaf, p, np.array([math.sin(a), 0.35, math.cos(a)]), 0.55, 0.16,
             chain_weights(s_, STALK_SEGS, sj, J['Root']), lift=0.5, droop=0.9)

    # ---- the mound: a lumpy dome of soil
    mx, my, mz = MOUND
    na, nr = 28, 8
    noise = np.random.default_rng(21).uniform(-1, 1, (nr + 1, na))
    noise = ndimage.uniform_filter(noise, 2, mode='wrap')

    def mp(r, k):
        phi = r / nr * math.pi / 2
        th_ = k / na * math.tau
        lump = 1 + 0.12 * noise[r, k % na] * math.sin(phi) + 0.0
        return np.array([mx * math.sin(phi) * math.sin(th_) * lump, my * math.cos(phi) * lump - 0.03 + 0.02 * (r == nr),
                         mz * math.sin(phi) * math.cos(th_) * lump])
    for r in range(nr):
        for k in range(na):
            A, Bp, C, D = mp(r, k), mp(r, k + 1), mp(r + 1, k + 1), mp(r + 1, k)
            uv = lambda p: (p[0] * 0.9 + 0.5, p[2] * 0.9 + 0.5)
            if r > 0:
                B.tri(m_dirt, A, Bp, C, uv(A), uv(Bp), uv(C), jr, jr, jr, outward_from=(0, -0.3, 0))
            B.tri(m_dirt, A, C, D, uv(A), uv(C), uv(D), jr, jr, jr, outward_from=(0, -0.3, 0))

    if extra is not None:
        extra(B, J, dict(stalk_at=stalk_at, pitch=pitch, m_stalk=m_stalk, m_spine=m_spine, m_leg=m_leg,
                         m_dirt=m_dirt, m_maw=m_maw, m_up=m_up, m_lo=m_lo, up_tex=up_tex,
                         lo_tex=lo_tex, m_tooth=m_tooth, leg_paths=leg_paths, root=root, rootj=rootj, order=order))
    mesh.binder = B.binder()
    root.add(Node('VineLasherMesh', mesh, skin=order))
    tris = len(B.tag_p) // 3

    # ===================================================================== animation
    def merge(*ds):
        o = {}
        for d in ds:
            for k, v in d.items():
                o.setdefault(k, {}).update(v)
        return o

    def stalk_pose(fwd=(0, 0, 0, 0, 0), side=(0, 0, 0, 0, 0), twist=0.0):
        """Each stalk joint turns forward (+, toward the front) and sideways (+, toward +X)."""
        o = {}
        for k in range(5):
            q = qmul(qaxis((0, 0, 1), -side[k]), qaxis((1, 0, 0), fwd[k]))
            if k == 0 and twist:
                q = qmul(qaxis((0, 1, 0), twist), q)
            o['S%d' % k] = {'Q': q}
        return o

    def jaws(open_=0.0, head_pitch=0.0, head_turn=0.0, chatter=0.0):
        """open_: degrees each lobe opens past its rest (negative closes; -REST_OPEN is shut)."""
        ax = pitch @ np.array([1.0, 0, 0])
        return {'Head': {'Q': qmul(qaxis((0, 1, 0), head_turn), qaxis(ax, head_pitch))},
                'Upper': {'Q': qaxis(ax, -(open_ + chatter))},
                'Lower': {'Q': qaxis(ax, open_ + chatter * 0.6)}}

    def legs_pose(brace=0.0, curl=0.0, t=0.0, fidget=0.0):
        """brace: the knees drop and splay (bracing for a strike); curl: the legs fold in under it (dying)."""
        o = {}
        for i, (at, out, side) in enumerate(leg_paths):
            f = fidget * math.sin(t * math.tau / 3.0 + i * 1.7)
            o['L%d_0' % i] = {'Q': qaxis(side, -8 * brace + 25 * curl + 3 * f)}
            o['L%d_1' % i] = {'Q': qaxis(side, 10 * brace + 40 * curl - 2 * f)}
            o['L%d_2' % i] = {'Q': qaxis(side, -4 * brace + 30 * curl)}
        return o

    def bud_pose(t, k=1.0, extra=0.0):
        return {'B0': {'Q': qaxis((0, 0, 1), k * 6 * math.sin(math.tau * t / 2.0) + extra)},
                'B1': {'Q': qaxis((1, 0, 0), k * 8 * math.sin(math.tau * t / 2.0 + 1.0))}}


    # ---- the whip vines. A vine pose: per joint `inward` (degrees toward the middle line, mirrored per vine), `pitch`
    # (up +), `world` (yaw added as is, + toward +X), `base` (yaw of the whole vine at its root) and `jaw` (the lesser
    # trap's opening past its rest, - shut)
    def vp(inward=None, pitch=None, world=None, base=0.0, jaw=0.0):
        z = [0.0] * VINE_N
        return dict(inward=list(inward or z), pitch=list(pitch or z), world=list(world or z), base=base, jaw=jaw)

    def vmix(a, b, k):
        return dict((key, [x + (y - x) * k for x, y in zip(a[key], b[key])] if isinstance(a[key], list)
                     else a[key] + (b[key] - a[key]) * k) for key in a)

    def vine_q(v, pose):
        az = math.radians(VINE_AZ[v])
        d = np.array([math.sin(az), 0.0, math.cos(az)])
        ax = np.cross([0, 1.0, 0], d)
        ax /= np.linalg.norm(ax)
        sgn = -1.0 if v == 0 else 1.0
        o = {}
        for k in range(VINE_N):
            yw = sgn * pose['inward'][k] + pose['world'][k] + (pose['base'] if k == 0 else 0.0)
            o['W%d_%d' % (v, k)] = {'Q': qmul(qaxis((0, 1, 0), yw), qaxis(ax, -pose['pitch'][k]))}
        o['W%dU' % v] = {'Q': qaxis(ax, -pose['jaw'])}
        o['W%dL' % v] = {'Q': qaxis(ax, pose['jaw'])}
        return o

    def vines(p0, p1):
        return merge(vine_q(0, p0), vine_q(1, p1))

    COIL = vp([-25, -35, -30, -5, 30, 50, 50, 25, -20, -25], [-14, 14, 0, 0, 0, 0, 0, 22, 25, -22])

    def coil(t, v, amp=1.0, jaw_snap=0.0):
        """Coiled at its side, head up and watching, a slow slither running down it, the jaws working."""
        ph = v * 1.7
        w = math.tau * t / 4.0
        p = vp([c + amp * 6 * math.sin(w * 2 - 0.7 * k + ph) for k, c in enumerate(COIL['inward'])],
               [c + amp * (4 * math.sin(w * 2 + ph + 1) if k >= 7 else 0) for k, c in enumerate(COIL['pitch'])],
               jaw=amp * (4 + 4 * math.sin(w * 3 + ph)) - jaw_snap)
        return p

    def v_low(az, v, lag=0.0, jaw=-HEAD_OPEN):
        return vp(None, [-10, 10, 0, 0, 0, 0, 0, 0, 3, 6], [lag * 2 * (k + 1) / (VINE_N * (VINE_N + 1)) for k in range(VINE_N)],
                  az - VINE_AZ[v], jaw)

    def v_high(az, v, lag=0.0, jaw=24.0):
        return vp(None, [60, -15, -15, -15, -15, 0, 0, 0, 0, 0], [lag * 2 * (k + 1) / (VINE_N * (VINE_N + 1)) for k in range(VINE_N)],
                  az - VINE_AZ[v], jaw)

    def v_rear(az, v, jaw=30.0, shake=0.0):
        return vp([0, 0, 0, shake, -shake, shake, 0, 0, 0, 0], [80, 10, 0, -15, -25, -30, -30, -25, -15, 10], None,
                  az - VINE_AZ[v], jaw)

    def v_bite(v, jaw=-HEAD_OPEN, tug=0.0):
        """Stuck: the vine snakes low along the floor and its head is driven into the soil about 5.8 m out,
        1.1 m to its side (AbVineWhip.BITE_AT/BITE_SIDE); `tug` heaves the near half up as it pulls."""
        az = 20.0 if v == 0 else -20.0
        return vp([0, 15, 20, 0, -20, -20, 0, 15, 10, 0],
                  [16 + 14 * tug, -10 - 4 * tug, -8 - 6 * tug, 0, 2, 0, -2, 0, -25, -35], None, az - VINE_AZ[v], jaw)

    def v_low_wind(az, v, drag=0.0):
        """Wound back low on its side: the vine flat on the floor, its head raised a little off it like a cobra's,
        jaws open, scraping back and forth (`drag`)."""
        return vp([0, 0, 0, 4 * drag, -4 * drag, 6 * drag, -6 * drag, 0, 0, 0],
                  [-10, 10, 0, 0, 0, 0, 0, 0, 14, 18], None, az - VINE_AZ[v], 22)

    def v_limp(v, slack=1.0):
        """Dead: the vine lies limp in a loose coil on the floor beside the plant, its jaws hanging open."""
        return vp([-10 * slack, -25 * slack, -30 * slack, -30 * slack, -28 * slack, -25 * slack, -20 * slack,
                   -10 * slack, 0, 10 * slack], [-8, 8, 0, 0, -1, -1, -1, -1, -1, -8], None, 0.0, 10)

    def idle(t):                    # 4 s loop: a slow sway rising up the stalk, the trap breathing, one hungry snap
        L = 4.0
        w = math.tau * t / L
        fwd = [1.5 * math.sin(w - 0.4 * k) for k in range(5)]
        sid = [2.2 * math.sin(w + 0.9 - 0.5 * k) for k in range(5)]
        breathe = 3 * math.sin(2 * w)
        snap = bump(t, 2.55, 2.75)                       # a quick hungry snap, then it gapes again
        gape = bump(t, 2.75, 3.4)
        o = merge(stalk_pose(fwd, sid), jaws(breathe - 14 * snap + 4 * gape, 3 * math.sin(w + 0.3) - 4 * snap,
                                              4 * math.sin(w * 0.5 * 2)),
                  legs_pose(0, 0, t, 1.0), bud_pose(t), vines(coil(t, 0), coil(t, 1)))
        return o

    def stunned(t):                 # 1.6 s loop: the stalk sags and lolls, the trap hangs slack and open
        w = math.tau * t / 1.6
        fwd = [4, 10 + 2 * math.sin(w), 14 + 3 * math.sin(w - 0.6), 10 + 3 * math.sin(w - 1.2), 12]
        sid = [3 * math.sin(w), 6 * math.sin(w - 0.4), 6 * math.sin(w - 0.8), 4 * math.sin(w - 1.2), 2]
        return merge(stalk_pose(fwd, sid), jaws(10 + 4 * math.sin(w * 2), 14, 6 * math.sin(w), 0),
                     legs_pose(0.4, 0, t), bud_pose(t, 0.3, 10),
                     vines(vmix(coil(t, 0, 0.3), v_limp(0, 0.6), 0.5), vmix(coil(t, 1, 0.3), v_limp(1, 0.6), 0.5)))

    def die(t):                     # 2.2 s: a spasm and a last snap, then it wilts: the stalk folds over in stages, the trap
        #                             flopping onto the floor in front, jaws slack; the legs curl in like a dead spider's
        spasm = bump(t, 0.0, 0.35)
        snap = bump(t, 0.1, 0.45)
        wilt1 = ease(ramp(t, 0.3, 0.9))
        wilt2 = ease(ramp(t, 0.6, 1.3))
        thud = bump(t, 1.25, 1.55)
        curl = ease(ramp(t, 0.5, 1.6))
        shake = 2 * math.sin(t * 60) * spasm
        fwd = [-4 * spasm + 8 * wilt1, -6 * spasm + 22 * wilt1 + 14 * wilt2, 26 * wilt1 + 24 * wilt2 + shake,
               18 * wilt2 - 4 * thud, 14 * wilt2]
        sid = [0, 6 * wilt1, 10 * wilt1 + 4 * wilt2, 5 * wilt2, 0]
        open_ = -(REST_OPEN + 1) * snap + 16 * ease(ramp(t, 0.6, 1.3)) - 4 * thud
        return merge(stalk_pose(fwd, sid), jaws(open_, -10 * spasm + 20 * wilt2, 0, 0),
                     legs_pose(-0.5 * spasm, curl, t), bud_pose(t, 0.2, 40 * wilt1),
                     vines(*[vmix(vmix(coil(t, v), v_rear(VINE_AZ[v], v, jaw=34), spasm),
                                  v_limp(v), ease(ramp(t, 0.35 + 0.15 * v, 1.2 + 0.15 * v)))
                             for v in (0, 1)]))

    # ---- the High-low whip, thrown by the vines (vine_q). The first vine (on the start side) winds up alone, low or
    # high, then sweeps across the front; the other then winds up at the other height on the far side and sweeps back;
    # then both heads bite into the floor in front and stick there. The plant's own body shows the height being wound:
    # it crouches toward the floor for a low sweep (and the low vine scrapes the floor) and stands tall for a high one.
    T1 = W_LOW
    T2 = T1 + W_SWEEP
    T3 = T2 + W_HIGH
    T4 = T3 + W_SWEEP
    T5 = T4 + W_BITE

    def crouch(k):                  # the body's low tell: the trap bowed down at the floor, jaws open, legs braced
        return [8 * k, 18 * k, 17 * k, 8 * k, -14 * k]

    def rise(k):                    # the high tell: stretched up and back, head tipped up
        return [-7 * k, -13 * k, -11 * k, -5 * k, 14 * k]

    def whip(side, high_first=False):
        a_v = 0 if side > 0 else 1                       # W0 lies on the right (+X): the first vine starts on `side`
        b_v = 1 - a_v

        def cocked(high, az, v, t, k_in):
            if high:
                shake = 6 * math.sin(t * 60) * k_in
                return v_rear(az, v, shake=shake)
            return v_low_wind(az, v, math.sin(t * 26) * k_in)

        def swept(high, az, v, lag):
            return v_high(az, v, lag=lag) if high else v_low(az, v, lag=lag)

        def f(t):
            a_hi = high_first
            b_hi = not high_first
            # the first vine: winds alone, sweeps from `side` across, then coils and bites
            k_a = ease(ramp(t, 0.1, 0.9))
            if t < T1:
                av = vmix(coil(t, a_v), cocked(a_hi, side * (W_HALF + 18), a_v, t, k_a), k_a)
                if t > T1 - 0.12:
                    av = vmix(av, swept(a_hi, side * W_HALF, a_v, 0.0), ease(ramp(t, T1 - 0.12, T1)))
            elif t < T2:
                u = ramp(t, T1, T2)
                av = swept(a_hi, side * W_HALF * (1 - 2 * ease(u)), a_v, side * 70 * bump(t, T1, T2))
            elif t < T4:
                av = vmix(swept(a_hi, -side * W_HALF, a_v, 0.0), coil(t, a_v, 0.3), ease(ramp(t, T2 + 0.05, T2 + 0.6)))
            else:
                av = vmix(coil(t, a_v, 0.3), v_bite(a_v), ease(ramp(t, T4 - 0.05, T5)))
            # the second vine: coiled and still until the first has swept, then winds on the far side and sweeps back
            k_b = ease(ramp(t, T2 + 0.05, T3 - 0.1))
            if t < T3:
                bv = vmix(coil(t, b_v, 0.5), cocked(b_hi, -side * (W_HALF + 18), b_v, t, k_b), k_b)
                if t > T3 - 0.12:
                    bv = vmix(bv, swept(b_hi, -side * W_HALF, b_v, 0.0), ease(ramp(t, T3 - 0.12, T3)))
            elif t < T4:
                u = ramp(t, T3, T4)
                bv = swept(b_hi, -side * W_HALF * (1 - 2 * ease(u)), b_v, -side * 70 * bump(t, T3, T4))
            else:
                bv = vmix(swept(b_hi, side * W_HALF, b_v, 0.0), v_bite(b_v), ease(ramp(t, T4, T5)))
            # the body tells the height being wound: k_a until the first sweep is done, then k_b
            tell_a = k_a * (1 - ease(ramp(t, T1 + 0.1, T2 + 0.15)))
            tell_b = k_b * (1 - ease(ramp(t, T3 + 0.1, T4)))
            lo = tell_a * (not a_hi) + tell_b * (not b_hi)
            hi = tell_a * a_hi + tell_b * b_hi
            jolt = bump(t, T5, T5 + 0.16)
            gape = ease(ramp(t, 0.2, 0.9)) * (1 - ease(ramp(t, T4, T5)))
            hiss = 0.8 * math.sin(t * 50) * gape
            fwd = [c + r + d for c, r, d in zip(crouch(lo), rise(hi), [3 * jolt, 0, hiss, 0, 0])]
            sid = [0, side * 4 * lo, side * 5 * lo, 0, 0]
            vv = {a_v: av, b_v: bv}
            return merge(stalk_pose(fwd, sid, 0), jaws(26 * gape - 8 * jolt + 8 * lo, 8 * gape - 14 * hi + 10 * lo, 0, hiss),
                         legs_pose(1.0 * gape + 0.8 * lo + 0.6 * jolt, 0, t), bud_pose(t, 0.4, -10 * gape),
                         vines(vv[0], vv[1]))
        return f

    def stuck(t):                   # 1.2 s loop: both heads clamped in the soil, the vines heaving to tear them free
        tug = bump(t % 0.6, 0.0, 0.45) ** 2
        shud = 0.8 * math.sin(t * 55) * tug
        return merge(stalk_pose([-2 * tug, -4 * tug, -3 * tug + shud, 2, 4], [0, 1.5 * shud, 0, 0, 0]),
                     jaws(18 + 6 * tug, 6, 0, shud * 2), legs_pose(1.0 + 0.3 * tug, 0, t), bud_pose(t, 0.3, -6 * tug),
                     vines(v_bite(0, tug=tug), v_bite(1, tug=bump((t + 0.3) % 0.6, 0.0, 0.45) ** 2)))

    def rip(t):                     # 0.5 s: yanks the heads out of the soil and coils back
        k = ease(ramp(t, 0.0, 0.2))
        back = ease(ramp(t, 0.15, 0.5))
        out = [vmix(vmix(v_bite(v), v_rear(VINE_AZ[v], v, jaw=20), k), coil(t, v), back) for v in (0, 1)]
        return merge(stalk_pose([0] * 5), jaws(12 * (1 - back), 0, 0, 0), legs_pose(1.0 * (1 - back), 0, t),
                     bud_pose(t, 0.4), vines(out[0], out[1]))

    # ---- the Latch (AbVineLatch): one vine cocks back into an S beside the stalk, head gaping and swaying toward you
    # (a snake about to strike), then thrusts forward at L_STRIKE; the game's VineReach stretches it the rest of the way
    # out to you and blends back; it coils again by the end. The main trap leans after it.
    def latch(v):
        sgn = 1.0 if v == 0 else -1.0                    # W0 lies on the right (+X)

        def f(t):
            cock = ease(ramp(t, 0.05, 0.8))
            thrust = ease(ramp(t, L_STRIKE - 0.08, L_STRIKE + 0.04))
            back = ease(ramp(t, L_STRIKE + 1.0, L_STRIKE + 1.6))
            sway = math.sin(t * math.tau * 1.6) * ramp(t, 0.3, 0.8) * (1 - thrust)
            shiver = math.sin(t * 70) * ramp(t, 0.75, L_STRIKE) * (1 - thrust)
            az = sgn * 14 + 6 * sway
            cocked = vp([0, 0, 25, -35 + 4 * shiver, -40, 20, 40 - 4 * shiver, 15, -10, -15],
                        [70, 15, 5, -10, -15, -20, -15, -10, 5, 10], None, az - VINE_AZ[v], 40 + 6 * sway)
            out = v_high(sgn * 6, v, jaw=34)
            vl = vmix(vmix(coil(t, v), cocked, cock), out, thrust)
            vl = vmix(vl, coil(t, v), back)
            other = coil(t, 1 - v, 0.6)
            lean = cock * (1 - thrust) - 0.6 * thrust * (1 - back)
            hiss = 0.8 * math.sin(t * 50) * cock * (1 - thrust)
            fwd = [-2 * lean, -5 * lean, -5 * lean + hiss, -3 * lean, 4 * lean]
            sid = [0, sgn * 3 * lean, sgn * 4 * lean, sgn * 2 * lean, 0]
            vv = {v: vl, 1 - v: other}
            return merge(stalk_pose(fwd, sid), jaws(22 * cock * (1 - back), 6 * cock, 0, hiss),
                         legs_pose(0.8 * cock * (1 - back), 0, t), bud_pose(t, 0.4), vines(vv[0], vv[1]))
        return f

    clips = [('idle', 4.0, idle), ('whip_l', T5 + 0.2, whip(-1.0)), ('whip_r', T5 + 0.2, whip(1.0)),
             ('whip_hl', T5 + 0.2, whip(-1.0, True)), ('whip_hr', T5 + 0.2, whip(1.0, True)),
             ('stuck', 1.2, stuck), ('rip', 0.5, rip), ('latch_0', L_STRIKE + 1.7, latch(0)), ('latch_1', L_STRIKE + 1.7, latch(1)), ('stunned', 1.6, stunned),
             ('die', 2.3, die)]
    anims = [Anim(nm, ln, fn, fps=30) for nm, ln, fn in clips]
    return root, anims, tris


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = vine_lasher()
    path = os.path.join(out, 'vine_lasher.glb')
    J = write_glb(path, root, anims, indexed=True)
    print(f'vine_lasher.glb  nodes={len(J["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
