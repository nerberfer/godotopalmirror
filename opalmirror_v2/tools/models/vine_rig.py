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
# The High-low whip (AbVineWhip mirrors these): wind low, sweep low (jump it), rear, snap high (duck it), bite the floor
W_LOW = 1.2                   # low wind-up (WIND_STD)
W_SWEEP = 0.42                # each sweep
W_HIGH = 0.9                  # from the low sweep's end to the high one's start (WIND_QUICK)
W_BITE = 0.15                 # the high sweep's end to the jaws in the soil
W_HALF = 75.0                 # each sweep runs from W_HALF degrees on one side to W_HALF on the other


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


# ===================================================================== the model
def vine_lasher():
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

    # ---- the mound: a lumpy dome of soil
    jr = {J['Root']: 1.0}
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
                  legs_pose(0, 0, t, 1.0), bud_pose(t))
        return o

    def snare(t):                   # the vine leaves the mouth at 1.1 s: it draws back and the trap gapes wide toward you,
        #                             thrusts forward as the vine shoots out of the mouth, then reels it in hard
        draw = ease(ramp(t, 0.0, 0.9))
        thrust = ease(ramp(t, 1.0, 1.12))
        reel = ease(ramp(t, 1.25, 1.65))
        rest = ease(ramp(t, 1.7, 2.1))
        pre = draw * (1 - thrust)
        fwd_k = thrust * (1 - reel)
        pull = reel * (1 - rest)
        shiver = 0.7 * math.sin(t * 60) * ramp(t, 0.6, 1.0) * (1 - thrust)
        fwd = [-3 * pre + 5 * fwd_k - 6 * pull, -8 * pre + 16 * fwd_k - 10 * pull, -10 * pre + 8 * fwd_k - 12 * pull,
               -6 * pre - 6 * fwd_k - 8 * pull + shiver, 4 * pre - 8 * fwd_k - 4 * pull]
        open_ = 38 * pre + 30 * fwd_k + 20 * pull * (1 - rest)
        return merge(stalk_pose(fwd, [0, 0, 0, 0, 0]), jaws(open_, 8 * pre - 2 * fwd_k - 10 * pull, 0, shiver),
                     legs_pose(0.6 * pre + 1.0 * pull, 0, t), bud_pose(t, 0.5))

    def stunned(t):                 # 1.6 s loop: the stalk sags and lolls, the trap hangs slack and open
        w = math.tau * t / 1.6
        fwd = [4, 10 + 2 * math.sin(w), 14 + 3 * math.sin(w - 0.6), 10 + 3 * math.sin(w - 1.2), 12]
        sid = [3 * math.sin(w), 6 * math.sin(w - 0.4), 6 * math.sin(w - 0.8), 4 * math.sin(w - 1.2), 2]
        return merge(stalk_pose(fwd, sid), jaws(10 + 4 * math.sin(w * 2), 14, 6 * math.sin(w), 0),
                     legs_pose(0.4, 0, t), bud_pose(t, 0.3, 10))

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
                     legs_pose(-0.5 * spasm, curl, t), bud_pose(t, 0.2, 40 * wilt1))

    # ---- the High-low whip. Yaw comes from S0's twist: + turns the trap toward +X, as the game's sweep angle does
    LOW = ([60, 28, 15, -22, -22], -22)          # trap centre 0.45 m up, 2.3 m out: the jaws skim the floor
    COIL = ([38, 18, 8, -14, -12], -14)          # wound low to one side, drawn in
    REAR = ([18, 0, -10, -10, 8], -30)           # reared up over the far side, gaping, 2.4 m up
    HIGH = ([32, 24, 12, -26, -26], -20)         # trap centre 1.8 m up, 2.3 m out: head height, level
    BITE = ([45, 32, 22, -5, -10], -20)          # jaws buried in the soil 1.9 m in front
    T1 = W_LOW
    T2 = T1 + W_SWEEP
    T3 = T2 + W_HIGH
    T4 = T3 + W_SWEEP
    T5 = T4 + W_BITE

    def mix(a, b, k):
        return ([x + (y - x) * k for x, y in zip(a[0], b[0])], a[1] + (b[1] - a[1]) * k)

    def whip(side):
        def f(t):
            coil = ease(ramp(t, 0.05, 0.95))
            if t < T1:                                   # wind low to `side`, trembling at the end
                k = ease(ramp(t, T1 - 0.1, T1))
                pose = mix(mix(([0] * 5, 0), COIL, coil), LOW, k)
                yaw = side * (W_HALF + 22 * coil * (1 - k))
                open_ = 10 * coil * (1 - k) - 6 * k
            elif t < T2:                                 # the low sweep, jaws shut to a blade
                pose = LOW
                yaw = side * W_HALF * (1 - 2 * ease(ramp(t, T1, T2)))
                open_ = -6
            elif t < T3:                                 # rears up on the far side, gaping
                r = ease(ramp(t, T2, T2 + 0.45))
                k = ease(ramp(t, T3 - 0.1, T3))
                pose = mix(mix(LOW, REAR, r), HIGH, k)
                yaw = -side * (W_HALF + 12 * r * (1 - k))
                open_ = -6 + 46 * r - 16 * k
            elif t < T4:                                 # the high snap back across, mouth wide at head height
                pose = HIGH
                yaw = -side * W_HALF * (1 - 2 * ease(ramp(t, T3, T4)))
                open_ = 24
            else:                                        # whips down in front and bites into the floor
                k = ease(ramp(t, T4, T5))
                pose = mix(HIGH, BITE, k)
                yaw = side * W_HALF * (1 - k)
                open_ = 24 + 10 * k - (REST_OPEN + 1 + 34) * ease(ramp(t, T5 - 0.05, T5 + 0.04))
            tremble = 0.9 * math.sin(t * 70) * (ramp(t, 0.8, T1) * (t < T1) + ramp(t, T3 - 0.35, T3) * (T2 < t < T3))
            jolt = 6 * bump(t, T5, T5 + 0.16)            # the impact jars up the stalk
            fwd = list(pose[0])
            fwd[3] += tremble + jolt
            fwd[4] -= jolt * 0.5
            brace = min(1.0, coil * 1.2) * (1 - 0.3 * bump(t, T2, T3))
            return merge(stalk_pose(fwd, [0, 0, 0, 0, 0], yaw), jaws(open_, pose[1], 0, tremble * 2),
                         legs_pose(brace, 0, t), bud_pose(t, 0.4, -12 * coil))
        return f

    def stuck(t):                   # 1.2 s loop: jaws clamped in the soil, the stalk heaving back twice to tear free
        tug = bump(t % 0.6, 0.0, 0.45) ** 2
        shud = 0.8 * math.sin(t * 55) * tug
        fwd = list(BITE[0])
        fwd = [fwd[0] - 4 * tug, fwd[1] - 5 * tug, fwd[2] - 3 * tug + shud, fwd[3] + 4 * tug, fwd[4] + 3 * tug]
        return merge(stalk_pose(fwd, [0, 1.5 * shud, 0, 0, 0]), jaws(-(REST_OPEN + 1), BITE[1] + 6 * tug, 0, 0),
                     legs_pose(1.2 + 0.3 * tug, 0, t), bud_pose(t, 0.3, -6 * tug))

    def rip(t):                     # 0.5 s: yanks the jaws out of the soil, spitting it, and settles back up
        k = ease(ramp(t, 0.0, 0.18))
        back = ease(ramp(t, 0.12, 0.5))
        pose = mix(BITE, ([-8, -12, -8, 4, 6], -10), k)
        pose = mix(pose, ([0] * 5, 0), back)
        open_ = -(REST_OPEN + 1) * (1 - k) + 22 * k * (1 - back)
        return merge(stalk_pose(pose[0], [0, 0, 0, 0, 0]), jaws(open_, pose[1], 0, 0),
                     legs_pose(1.2 * (1 - back), 0, t), bud_pose(t, 0.4))

    clips = [('idle', 4.0, idle), ('whip_l', T5 + 0.2, whip(-1.0)), ('whip_r', T5 + 0.2, whip(1.0)),
             ('stuck', 1.2, stuck), ('rip', 0.5, rip), ('snare', 2.1, snare), ('stunned', 1.6, stunned),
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
