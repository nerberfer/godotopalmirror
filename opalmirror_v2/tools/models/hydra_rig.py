"""The Thorn Hydra, the Grotto floor boss: the Vine Lasher (vine_rig.py) grown into a three-headed plant.

    python3 tools/models/hydra_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes hydra_boss.glb and hydra_parts.glb (default: assets/models/enemies/).

hydra_boss.glb is one skinned mesh:
    Root                 the mound, its roots, moss and leaves
      Bulb               the calyx: breathes and leans (clips `idle`, `die`)
        P<i>_0, P<i>_1   five thick petals shut round the heart: hinge and tip (HydraNecks opens them)
        Heart            the glowing heart inside
      N<h>_0 .. N<h>_13  the three necks, bound straight out along +Z from their roots; the game poses them (HydraNecks)
        N<h>U, N<h>L     each head's upper and lower lobe
        C<h>             the torn end a cut neck shows (the game scales it up when the head comes off)
Heads (their shape says how each attacks, so they read apart in the dark):
    0 the Plough   low, wide and flat, ochre and mossy, two tusks reaching forward along the floor: sweeps the floor (jump)
    1 the Crest    tall fan of red thorns and a mane of leaves, blue green: sweeps at head height (slide)
    2 the Fang     long narrow crimson snout with the longest teeth, grows from the back over the bulb: lunges (dash)
hydra_parts.glb holds what the game copies on its own: Loose0..2 (each head with a rag of neck, for when it is cut off)
and Briar0..2 (thorny brambles, the hedge of the last phase).

The model faces +Z with its origin on the floor. Keep ROOTS, NECK_N and NECK_SEG in step with hydra_necks.gd.
"""
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import vine_rig as V
from glb_kit import Anim, Material, Mesh, Node, write_glb
from rig_shapes import Builder, cone, hexc, solid_texture, sphere
from spore_rig import bump, ease, qaxis, qmul, ramp

HERE = os.path.dirname(os.path.abspath(__file__))
NECK_N = 14
NECK_SEG = 0.5
ROOTS = [(0.82, 0.42, 0.42), (-0.82, 0.42, 0.42), (0.0, 0.55, -0.72)]
NECK_R = [(0.25, 0.15), (0.22, 0.13), (0.24, 0.14)]
HEAD = [(0.92, 0.66, 0.84), (0.74, 0.82, 0.78), (0.58, 0.74, 1.16)]     # each head's size next to the Lasher's trap
OPEN = 12.0                    # rest opening of each lobe, degrees
PETALS = 5
BULB_Y = 0.42


def tint(img, to, k, dark=1.0):
    """Pull a texture's hue toward `to`, keeping its light and dark."""
    a = np.array(img).astype(float)
    lum = a[:, :, :3] @ np.array([0.35, 0.5, 0.15])
    c = hexc(to)
    c = c / (c @ np.array([0.35, 0.5, 0.15]))
    a[:, :, :3] = np.clip((a[:, :, :3] * (1 - k) + lum[:, :, None] * c * k) * dark, 0, 255)
    return Image.fromarray(a.astype(np.uint8), 'RGBA')


SKIN = [('a07a36', 0.6, 0.85), ('3a7a72', 0.6, 0.8), ('a02c36', 0.74, 0.62)]


def materials():
    a = V.load_frame()
    up = V.blush(V.skin_texture(a, V.UPPER_SRC), True)
    lo = V.blush(V.skin_texture(a, V.LOWER_SRC), False)
    maw = V.maw_texture(a)
    m = {}
    m['maw'] = Material('hydra_maw', tex=maw, emissive=(0.8,) * 3, emissive_tex=True, rough=0.6)
    m['maw'].emissive_img = V.glow_texture(maw)
    m['tooth'] = Material('tooth', tex=solid_texture(['501c2f', '7d735f', '9f947f', 'c8bb9d', 'e0d6bd', 'f0e8d0']))
    m['lip'] = Material('lip', tex=solid_texture(['3e4318', '616328', '5a2a2a', '75303f', '99454f', 'b8707a', 'c98a8a']),
                        rough=0.5)
    m['gland'] = Material('gland', tex=solid_texture(['75303f', '99454f', 'c05a6c', 'd8707f']), emissive=(0.7,) * 3,
                          emissive_tex=True, rough=0.4)
    m['drool'] = Material('drool', tex=solid_texture(['c98a8a', 'e8b8b8', 'f4dada']), emissive=(0.35,) * 3,
                          emissive_tex=True, rough=0.2)
    m['throat'] = Material('throat', tex=solid_texture(['05020a', '12060c', '2a0c18', '501c2f']), rough=0.8)
    m['spine'] = Material('spine', tex=solid_texture(['3e4318', '616328', '848338', 'a7a348']))
    m['thorn'] = Material('thorn', tex=solid_texture(['3a2c22', '5a4632', 'c8bb9d', 'e0d6bd']))
    m['red'] = Material('red_thorn', tex=solid_texture(['501c2f', '7a2434', 'b03a3e', 'e07860']))
    m['leaf'] = Material('leaf', tex=V.leaf_texture(seed=1), double=True)
    m['mane'] = Material('mane', tex=V.leaf_texture(base=('16302e', '1f463f', '2a5f52', '3a7a66', '4f957c'), rib='8fd0b0',
                                                    seed=3), double=True)
    m['moss'] = Material('moss', tex=solid_texture(['3e4318', '515122', '616328', '80853e']))
    m['dirt'] = Material('dirt', tex=V.dirt_texture(3))
    m['root'] = Material('root', tex=V.bark_texture(9, light='6e5a3c', mid=('584630', '443626'), dark='2f251e',
                                                    deepest='1c1718', tip='1c1718'))
    m['flesh'] = Material('flesh', tex=solid_texture(['501c2f', '99454f', 'd8707f', 'f4b0a8']), emissive=(0.5,) * 3,
                          emissive_tex=True, rough=0.4)
    for h, (to, k, dk) in enumerate(SKIN):
        ut, lt = tint(up, to, k, dk), tint(lo, to, k, dk)
        m['up%d' % h], m['lo%d' % h] = Material('head%d_up' % h, tex=ut), Material('head%d_lo' % h, tex=lt)
        m['neck%d' % h] = Material('neck%d' % h, tex=tint(V.bark_texture(11 + h), to, k * 0.75, 0.95))
        m['uptex%d' % h], m['lotex%d' % h] = ut, lt
    # petals: outside dark ribbed green running to a wine red edge, inside hot pink veins like the maw
    m['petal'] = Material('petal', tex=petal_texture())
    m['petal_in'] = Material('petal_in', tex=maw, emissive=(0.35,) * 3, emissive_tex=True, rough=0.6)
    m['petal_in'].emissive_img = m['maw'].emissive_img
    ht = heart_texture()
    m['heart'] = Material('heart', tex=ht[0], emissive=(1.0,) * 3, emissive_tex=True, rough=0.35)
    m['heart'].emissive_img = ht[1]
    return m


def petal_texture(w=48, h=64):
    rng = np.random.default_rng(31)
    ramp_ = [hexc(c) for c in ('121c17', '1f2b1c', '2e3a20', '454c26', '616328', '848338')]
    t = np.zeros((h, w, 3))
    for y in range(h):
        v = y / (h - 1)                                         # 0 at the hinge, 1 at the tip
        for x in range(w):
            u = (x + 0.5) / w
            d = abs(u - 0.5) * 2
            rib = 0.5 + 0.5 * math.cos((u - 0.5) * math.tau * 5 * (1 - 0.35 * v))
            k = 0.8 + 2.7 * rib * (1 - 0.5 * d) + 0.9 * v + rng.uniform(-0.45, 0.45)
            if (y * 3 + int(d * 20)) % 23 == 0:
                k -= 1.2
            c = ramp_[int(min(5, max(0, k)))]
            edge = max(0.0, d - 0.72) / 0.28 + max(0.0, v - 0.75) / 0.25 * 0.8
            c = c * (1 - min(0.75, edge * 0.75)) + hexc('75303f') * min(0.75, edge * 0.75)
            t[y, x] = c
    return Image.fromarray(np.dstack([t, np.full((h, w), 255.0)]).astype(np.uint8), 'RGBA')


def heart_texture(w=128, h=80):
    """A swollen wine-dark pod with branching veins and pale seeds glowing through its skin."""
    rng = np.random.default_rng(77)
    base = [hexc(c) for c in ('5a1430', '7c1c3c', 'a02a4a', 'c0405a')]
    t, g = np.zeros((h, w, 3)), np.zeros((h, w, 3))
    for y in range(h):
        for x in range(w):
            lobe = 0.5 + 0.5 * math.cos(x / w * math.tau * 6)
            c = base[int(min(3, max(0, 3.2 * lobe + rng.uniform(-0.5, 0.5))))]
            t[y, x] = c
            g[y, x] = c * 0.45
    for _ in range(22):
        x, y, dx = rng.uniform(0, w), h - 1.0, rng.uniform(-0.6, 0.6)
        while y > 2:
            ix, iy = int(x) % w, int(y)
            t[iy, ix], g[iy, ix] = hexc('ffb09a'), hexc('ff8a70')
            x += dx + rng.uniform(-0.6, 0.6)
            y -= 1
            if rng.random() < 0.03:
                dx = -dx
    for _ in range(46):
        x, y = rng.integers(0, w), rng.integers(12, h - 12)
        for ox, oy, k in ((0, 0, 1), (1, 0, 0.9), (0, 1, 0.8), (1, 1, 0.7)):
            t[y + oy, (x + ox) % w], g[y + oy, (x + ox) % w] = hexc('ffb46a') * k, hexc('ff9a50') * k
    im = lambda q: Image.fromarray(np.dstack([q, np.full((h, w), 255.0)]).astype(np.uint8), 'RGBA')
    return im(t), im(g)


# ===================================================================== parts
def head(B, m, h, hinge, jneck, ju, jl):
    """Head h with its hinge at `hinge`, facing +Z."""
    size = np.array(HEAD[h])
    hinge = np.asarray(hinge, float)

    def fn(op):
        R = V.rotx(op)
        return lambda p: hinge + (R @ (np.asarray(p, float) * size))
    up, lo = fn(-OPEN), fn(OPEN)
    still = lambda p: hinge + np.asarray(p, float) * size
    ctx = dict(m_up=m['up%d' % h], m_lo=m['lo%d' % h], up_tex=m['uptex%d' % h], lo_tex=m['lotex%d' % h], m_maw=m['maw'],
               m_tooth=m['tooth'], m_lip=m['lip'], m_gland=m['gland'], m_drool=m['drool'])
    V.build_trap(B, ctx, up, lo, ju, jl, main=True)
    sphere(B, m['maw'], still((0, 0, 0.05)), 0.15, jneck, lambda q: (0.5, 0.82), segs=14, rings=8, squash=(1.7, 0.6, 0.8))
    sphere(B, m['throat'], still((0, 0, 0.1)), 0.1, jneck, lambda q: (0.3, 0.5), segs=12, rings=7, squash=(1.5, 0.5, 0.6))
    sphere(B, m['neck%d' % h], still((0, 0, -0.1)), 0.24, jneck, lambda q: (0.2 + 0.4 * (q[0] > hinge[0]), 0.5), segs=12, rings=8,
           squash=(1.2, 0.95, 1.0))
    top = lambda fx, fz: up(V.lobe_point(1, fx, fz, V.RY_UP))
    bot = lambda fx, fz: lo(V.lobe_point(-1, fx, fz, V.RY_LO))
    rng = np.random.default_rng(60 + h)
    # a heavy brow of two ridges, dark hollows under them: nothing on it looks friendly
    for s in (-1, 1):
        for k in range(4):
            p = top(s * (0.24 + 0.17 * k), 0.42 - 0.24 * k)
            cone(B, m['red' if h == 2 else 'thorn'], p, (s * 0.55, 0.55 - 0.05 * k, 0.5 - 0.45 * k), 0.075 - 0.008 * k,
                 0.3 + 0.06 * (k == 1), ju, sides=5, twist=k, u_side=0.375, u_tip=0.875)
    if h == 0:                      # the Plough: tusks along the floor, a knuckled back, moss
        for s in (-1, 1):
            for k, (fx, ln, r) in enumerate(((0.86, 0.66, 0.1), (0.5, 0.42, 0.075))):
                p = lo(V.lobe_point(-1, s * fx, 0.32 + 0.42 * k, V.RY_LO))
                q = p + np.array([s * 0.16, -0.05, ln * 0.55])
                cone(B, m['thorn'], p, q - p, r, np.linalg.norm(q - p), jl, sides=6, twist=k, u_side=0.375, u_tip=0.625)
                cone(B, m['thorn'], q, (-s * 0.08, 0.13, 0.5), r * 0.72, ln * 0.55, jl, sides=6, twist=k, u_side=0.625, u_tip=0.875)
        for k in range(30):
            fx, fz = rng.uniform(-0.7, 0.7), rng.uniform(-0.75, 0.45)
            sphere(B, m['moss'], top(fx, fz), rng.uniform(0.05, 0.12), ju, lambda p: (rng.uniform(0.1, 0.9), 0.5), segs=6,
                   rings=4, squash=(1.2, 0.5, 1.2))
        for k in range(5):
            cone(B, m['spine'], top(rng.uniform(-0.2, 0.2), -0.5 + 0.22 * k), (0, 1, -0.6), 0.1, 0.24, ju, sides=4, twist=k,
                 u_side=0.375, u_tip=0.875)
    elif h == 1:                    # the Crest: a fan of long red thorns and a mane
        for row, (fz, n, ln) in enumerate(((-0.05, 7, 0.85), (-0.45, 6, 0.6))):
            for k in range(n):
                a = (k - (n - 1) / 2) / ((n - 1) / 2)
                p = top(a * 0.62, fz - 0.12 * a * a)
                L = ln * (1 - 0.42 * a * a) * (0.88 + 0.24 * ((k * 3 + row) % 4) / 3)
                cone(B, m['red'], p, (a * 0.85, 1.0, -0.35 - 0.3 * row), 0.075, L, ju, sides=5, twist=k, u_side=0.375, u_tip=0.875)
        for k in range(13):
            a = k * math.tau / 13
            out = np.array([math.cos(a), math.sin(a), -0.75])
            V.leaf(B, m['mane'], hinge + out * np.array([0.14, 0.12, 0.1]), out, 0.7 + 0.16 * (k % 3), 0.15, jneck, lift=0.1,
                   droop=0.5, curl=0.2, up=(0, 0, 1.0), frill=0.22)
    else:                           # the Fang: long hooked teeth at the front of a narrow snout, spines swept back
        for s in (-1, 1):
            for fx, th_, ln in ((0.3, 0.32, 0.5), (0.7, 0.75, 0.34)):
                p = V.rim_point(s * th_, 0.05)
                b = up(p)
                V.fang(B, m['tooth'], b, (s * 0.06, -1, 0.22), (0, 0, -1), 0.065, ln, ju, sides=6)
            p = V.rim_point(s * 0.55, 0.05)
            V.fang(B, m['tooth'], lo(p), (s * 0.12, 1, 0.3), (0, 0, -1), 0.055, 0.34, jl, sides=6)
        for k in range(7):
            for s in (-1, 1):
                p = top(s * (0.2 + 0.05 * k), 0.35 - 0.2 * k)
                cone(B, m['red'], p, (s * 0.35, 0.6, -1.0), 0.06, 0.32 + 0.05 * k, ju, sides=5, twist=k, u_side=0.375, u_tip=0.875)
    if h != 1:                      # a ragged collar where the neck meets it
        for k in range(9):
            a = k * math.tau / 9 + 0.2
            out = np.array([math.cos(a), math.sin(a), -0.7])
            V.leaf(B, m['leaf'], hinge + out * np.array([0.13, 0.12, 0.08]), out, 0.44 + 0.1 * (k % 2), 0.13, jneck, lift=0.1,
                   droop=0.45, up=(0, 0, 1.0), frill=0.2)


def neck_radius(h, s):
    a, b = NECK_R[h]
    knots = 0.012 * math.sin(s * 47 + h) + 0.012 * math.sin(s * 23 + 2 * h)
    return a + (b - a) * s ** 0.8 + 0.12 * max(0.0, 1 - s / 0.07) ** 2 + knots


def neck(B, m, h, base, chain, parent):
    d = np.array([0, 0, 1.0])
    L = NECK_SEG * (NECK_N - 1)
    at = lambda s: base + d * L * s
    w = lambda s: V.smooth_weights(s, NECK_N - 1, chain, parent)
    V.build_tube(B, m['neck%d' % h], at, lambda s: neck_radius(h, s), None, chain, parent, n_len=78, sides=10, weights=w)
    rng = np.random.default_rng(90 + h)
    # two creepers wound round it, so it isn't a plain hose
    for c in range(2):
        pts, radii, jws = [], [], []
        for i in range(70):
            s = 0.02 + 0.95 * i / 69
            a = s * (26 if c == 0 else -19) + c * 2 + h
            r = neck_radius(h, s) * 1.02
            pts.append(at(s) + r * np.array([math.cos(a), math.sin(a), 0]))
            radii.append(0.034 * (1 - 0.4 * s))
            jws.append(w(s))
        V.tube_along(B, m['root' if c else 'spine'], pts, radii, jws, lambda i, ang: (0.3 + 0.2 * (i % 2), 0.5), sides=5)
    n = 34
    for k in range(n):                          # hooked thorns along its back and sides, bigger on the back
        s = 0.05 + 0.88 * (k + 0.3 * rng.random()) / n
        a = math.pi / 2 + rng.uniform(-1.9, 1.9)
        out = np.array([math.cos(a), math.sin(a), 0])
        back = max(0.0, math.sin(a))
        cone(B, m['red' if (k % 3 == 0 and h) else 'thorn'], at(s) + out * neck_radius(h, s) * 0.85, out - d * 0.55, 0.045 + 0.02 * back,
             0.15 + 0.15 * back, w(s), sides=4, twist=k, u_side=0.375, u_tip=0.875)
        if k % 7 == 3:
            V.leaf(B, m['mane' if h == 1 else 'leaf'], at(s) + out * neck_radius(h, s), out + d * 0.6, 0.5, 0.15, w(s), lift=0.4, droop=0.85)


def torn_end(B, m, h, c, j):
    """The end of a cut neck: a ring of torn rind round wet flesh."""
    r = NECK_R[h][1] * 1.35
    sphere(B, m['flesh'], c, r * 0.98, j, lambda p: (0.2 + 0.6 * min(1.0, abs(p[0] - c[0]) / r), 0.5), segs=12, rings=8, squash=(1, 1, 0.7))
    for k in range(9):
        a = k * math.tau / 9
        out = np.array([math.cos(a), math.sin(a), 0])
        cone(B, m['neck%d' % h], c + out * r * 0.8 - np.array([0, 0, 0.1]), out * 0.35 + np.array([0, 0, 1.0]), 0.06,
             0.22 + 0.1 * (k % 3), j, sides=4, twist=k, u_side=0.3, u_tip=0.1)


def petal_pt(i, s, x, inner=False):
    """Petal i, s from its hinge (0) to its tip (1), x across it (-1 .. 1): a deep curved shield leaning over the heart."""
    az = i * math.tau / PETALS
    phi = 0.12 + 1.02 * s                       # up the bulb's side and over the top
    r = 1.02 * math.sin(math.pi * min(1.0, 0.24 + 0.72 * s)) ** 0.8 * (0.94 if inner else 1.0) + (0.02 if i % 2 else 0.0)
    y = 1.95 * s ** 0.92 + 0.03 * math.sin(i * 2.3)
    half = 0.92 * math.sin(math.pi * (0.2 + 0.78 * s) ** 0.9) ** 0.7 * (math.tau / PETALS / 2) * 1.32
    a = az + x * half
    ridge = 0.05 * math.cos(x * math.pi * 2.5) * (1 - s) * (0 if inner else 1) + 0.1 * (1 - abs(x)) * s * (0 if inner else 1)
    rr = r + ridge - 0.05 * abs(x) ** 3
    return np.array([rr * math.sin(a), BULB_Y + y, rr * math.cos(a)])


def build_petals(B, m, J):
    for i in range(PETALS):
        def jw(s):
            k = V.smooth01((s - 0.3) / 0.4)
            return {J['P%d_0' % i]: 1 - k, J['P%d_1' % i]: k} if 0 < k < 1 else {J['P%d_%d' % (i, int(k >= 1))]: 1.0}
        nS, nX = 14, 12
        for inner in (False, True):
            mat = m['petal_in' if inner else 'petal']
            for a in range(nS):
                for b in range(nX):
                    s0, s1 = a / nS, (a + 1) / nS
                    x0, x1 = -1 + 2 * b / nX, -1 + 2 * (b + 1) / nX
                    P = [petal_pt(i, s, x, inner) for s, x in ((s0, x0), (s0, x1), (s1, x1), (s1, x0))]
                    if inner:
                        U = [((x + 1) / 2, 0.95 - 0.9 * s) for s, x in ((s0, x0), (s0, x1), (s1, x1), (s1, x0))]
                    else:
                        U = [((x + 1) / 2, 0.02 + 0.96 * s) for s, x in ((s0, x0), (s0, x1), (s1, x1), (s1, x0))]
                    far = np.array([0, BULB_Y + 0.9, 0]) if not inner else P[0] * np.array([4, 1, 4])
                    B.tri(mat, P[0], P[1], P[2], U[0], U[1], U[2], jw(s0), jw(s0), jw(s1), outward_from=far)
                    B.tri(mat, P[0], P[2], P[3], U[0], U[2], U[3], jw(s0), jw(s1), jw(s1), outward_from=far)
        for side in (-1, 1):                    # interlocking spines down both edges, like the trap's teeth
            for k in range(7):
                s = 0.24 + 0.1 * k
                p = petal_pt(i, s, side * 0.97)
                out = np.array([p[0], 0.0, p[2]])
                out /= np.linalg.norm(out)
                tang = np.array([out[2], 0, -out[0]]) * side
                cone(B, m['thorn'], p, tang * 0.8 + out * 0.55 + np.array([0, 0.35, 0]), 0.05, 0.27 - 0.015 * k, jw(s), sides=4,
                     twist=k, u_side=0.375, u_tip=0.875)
        for k in range(4):                      # a keel of thorns
            s = 0.2 + 0.18 * k
            p = petal_pt(i, s, 0)
            cone(B, m['spine'], p, np.array([p[0], 0.5, p[2]]), 0.08, 0.26 - 0.03 * k, jw(s), sides=5, twist=k, u_side=0.375, u_tip=0.875)


def build_heart(B, m, j):
    c = np.array([0, BULB_Y + 0.78, 0])
    nr, na = 18, 30

    def pt(r, k):
        phi, a = r / nr * math.pi, k / na * math.tau
        lob = 1 + 0.1 * math.cos(6 * a) * math.sin(phi) ** 2
        rad = 0.5 * math.sin(phi) ** 0.85 * lob * (1.0 + 0.16 * math.cos(phi - 2.0))
        return c + np.array([rad * math.sin(a), 0.62 * math.cos(phi), rad * math.cos(a)])
    for r in range(nr):
        for k in range(na):
            A, Bq, C, D = pt(r, k), pt(r, k + 1), pt(r + 1, k + 1), pt(r + 1, k)
            u = lambda rr, kk: (min(0.999, kk / na), 0.02 + 0.96 * rr / nr)
            if r:
                B.tri(m['heart'], A, Bq, C, u(r, k), u(r, k + 1), u(r + 1, k + 1), j, j, j, outward_from=c)
            B.tri(m['heart'], A, C, D, u(r, k), u(r + 1, k + 1), u(r + 1, k), j, j, j, outward_from=c)
    for k in range(12):                         # stamens round it, beaded
        a = k * math.tau / 12
        out = np.array([math.sin(a), 0, math.cos(a)])
        p0 = np.array([0, BULB_Y + 0.12, 0]) + out * 0.4
        p1 = p0 + out * 0.12 + np.array([0, 0.55 + 0.12 * (k % 3), 0])
        V.tube_along(B, m['flesh'], [p0, (p0 + p1) / 2 + out * 0.08, p1], [0.022, 0.018, 0.014], [j] * 3, lambda i, g: (0.4, 0.5), sides=5)
        sphere(B, m['gland'], p1, 0.05, j, lambda p: (0.85, 0.5), segs=7, rings=5)


def body(B, m, J, roots):
    jr = {J['Root']: 1.0}
    rx, ry, rz = 1.55, 0.62, 1.5
    rng = np.random.default_rng(21)
    na, nr = 44, 12
    phase = rng.uniform(0, 6.28, 6)

    def mp(r, k):
        phi, a = r / nr * math.pi / 2, k / na * math.tau
        lump = 1 + (0.07 * math.sin(3 * a + phase[0]) + 0.05 * math.sin(7 * a + phase[1] + 2 * phi)
                    + 0.04 * math.sin(11 * a + 5 * phi + phase[2])) * math.sin(phi)
        return np.array([rx * math.sin(phi) * math.sin(a) * lump, ry * math.cos(phi) * lump - 0.05 * (r == nr),
                         rz * math.sin(phi) * math.cos(a) * lump])
    uv = lambda p: (p[0] * 0.9 + 0.5, p[2] * 0.9 + 0.5)
    for r in range(nr):
        for k in range(na):
            A, Bp, C, D = mp(r, k), mp(r, k + 1), mp(r + 1, k + 1), mp(r + 1, k)
            if r:
                B.tri(m['dirt'], A, Bp, C, uv(A), uv(Bp), uv(C), jr, jr, jr, outward_from=(0, -0.5, 0))
            B.tri(m['dirt'], A, C, D, uv(A), uv(C), uv(D), jr, jr, jr, outward_from=(0, -0.5, 0))
    # great roots knuckling out over the soil and diving back into it, each its own way
    for i, chain in enumerate(roots):
        cj = [J[n.name] for n in chain[0]]
        V.build_tube(B, m['root'], chain[1], lambda s: (0.2 * (1 - s) ** 0.7 + 0.03) * (1 + 0.12 * math.sin(s * 31 + i)), [0.0, 0.5], cj, J['Root'],
                     n_len=30, sides=8, side_hint=chain[2])
        for k in range(4):
            s = 0.2 + 0.17 * k
            cone(B, m['thorn'], chain[1](s) + np.array([0, 0.08, 0]), np.array([0, 1, 0]) + chain[2] * (0.6 if k % 2 else -0.6), 0.045, 0.2,
                 V.chain_weights(s, [0.0, 0.5], cj, J['Root']), sides=4, twist=k, u_side=0.375, u_tip=0.875)
    V.moss(B, m['moss'], (0, 0, 0), rx, rz, ry, jr, n=60, seed=6)
    for k in range(11):
        a = k * math.tau / 11 + rng.uniform(-0.15, 0.15)
        out = np.array([math.sin(a), 0, math.cos(a)])
        V.leaf(B, m['leaf'], out * 0.95 + np.array([0, 0.36, 0]), out + np.array([0, 0.3, 0]), rng.uniform(1.0, 1.5), rng.uniform(0.28, 0.4), jr,
               lift=0.5, droop=0.85, twist=rng.uniform(-0.4, 0.4))
    # knots of wood where each neck leaves the mound
    for h, p in enumerate(ROOTS):
        p = np.array(p)
        sphere(B, m['neck%d' % h], p - np.array([0, 0.1, 0]), 0.36, jr, lambda q: (0.2 + 0.3 * (q[1] < p[1]), 0.5), segs=14, rings=9, squash=(1, 0.8, 1))


def hydra():
    m = materials()
    mesh = Mesh('ThornHydra', outline=0.02, smooth=True)
    B = Builder(mesh)
    top = Node('ThornHydra')
    rootj = top.add(Node('Root'))
    order = [rootj]
    bulb = rootj.add(Node('Bulb', t=(0, BULB_Y, 0)))
    order.append(bulb)
    hinges = []
    for i in range(PETALS):
        a = i * math.tau / PETALS
        o = np.array([math.sin(a), 0, math.cos(a)])
        p0, p1 = petal_pt(i, 0.0, 0), petal_pt(i, 0.45, 0)
        n0 = bulb.add(Node('P%d_0' % i, t=p0 - np.array([0, BULB_Y, 0])))
        n1 = n0.add(Node('P%d_1' % i, t=p1 - p0))
        order += [n0, n1]
        hinges.append(o)
    hrt = bulb.add(Node('Heart', t=(0, 0.2, 0)))
    order.append(hrt)
    roots = []
    for i, (az, reach) in enumerate(((25, 2.5), (68, 2.1), (112, 2.6), (160, 2.2), (205, 2.5), (250, 2.1), (292, 2.7), (335, 2.2))):
        a = math.radians(az)
        out = np.array([math.sin(a), 0, math.cos(a)])
        side = np.array([out[2], 0, -out[0]])
        w = 0.22 * (1 if i % 2 else -1)
        at = V.curve([out * 0.7 + [0, 0.3, 0], out * 1.2 + side * w * 0.4 + [0, 0.56, 0], out * (0.68 * reach) + side * w + [0, 0.3, 0],
                      out * (0.86 * reach) + side * w * 0.4 + [0, 0.1, 0], out * reach + side * w * -0.6 + [0, -0.15, 0]])
        n0 = rootj.add(Node('R%d_0' % i, t=at(0.0)))
        n1 = n0.add(Node('R%d_1' % i, t=at(0.5) - at(0.0)))
        order += [n0, n1]
        roots.append(([n0, n1], at, side))
    necks = []
    for h, p in enumerate(ROOTS):
        p = np.array(p)
        chain = []                                  # (not a chain of parents: stretched segments would shear their children)
        for k in range(NECK_N):
            q = p + np.array([0, 0, NECK_SEG * k])
            chain.append(rootj.add(Node('N%d_%d' % (h, k), t=q)))
        order += chain
        extra = [chain[-1].add(Node('N%dU' % h)), chain[-1].add(Node('N%dL' % h)), chain[-1].add(Node('C%d' % h))]
        order += extra
        necks.append((p, chain, q))
    J = {n.name: i for i, n in enumerate(order)}
    body(B, m, J, roots)
    build_heart(B, m, {J['Heart']: 1.0})
    build_petals(B, m, J)
    for h, (p, chain, tip) in enumerate(necks):
        cj = [J[n.name] for n in chain]
        neck(B, m, h, p, cj, J['Root'])
        head(B, m, h, tip, {J['N%dU' % h]: 0.5, J['N%dL' % h]: 0.5}, {J['N%dU' % h]: 1.0}, {J['N%dL' % h]: 1.0})
        torn_end(B, m, h, tip, {J['C%d' % h]: 1.0})
    mesh.binder = B.binder()
    top.add(Node('ThornHydraMesh', mesh, skin=order))

    def idle(t):                                # 4.8 s: the bulb breathes, its petals strain at the seams, the roots creep
        w = math.tau * t / 4.8
        o = {'Bulb': {'Q': qmul(qaxis((1, 0, 0), 1.6 * math.sin(w)), qaxis((0, 0, 1), 1.8 * math.sin(w + 1.2))),
                      'S': [1 + 0.02 * math.sin(2 * w), 1 + 0.03 * math.sin(2 * w + 0.8), 1 + 0.02 * math.sin(2 * w)]}}
        for i, (_, at, side) in enumerate(roots):
            o['R%d_0' % i] = {'Q': qaxis(side, 1.6 * math.sin(w + i * 1.9))}
            o['R%d_1' % i] = {'Q': qaxis(side, -2.4 * math.sin(w + i * 1.9 - 0.6))}
        return o

    def die(t):                                 # 3 s: a convulsion, then it sags into its own mound
        L = 3.0
        sp = bump(t, 0.0, 0.7)
        sag = ease(ramp(t, 0.6, 2.4))
        sh = math.sin(t * 52) * sp
        o = {'Bulb': {'Q': qmul(qaxis((1, 0, 0), -10 * sp + 26 * sag + 2 * sh), qaxis((0, 0, 1), 9 * sag + 3 * sh)),
                      'S': [1 + 0.12 * sp + 0.1 * sag, 1 + 0.1 * sp - 0.45 * sag, 1 + 0.12 * sp + 0.1 * sag]}}
        for i, (_, at, side) in enumerate(roots):
            c = ease(ramp(t, 0.5 + 0.08 * i, 1.7 + 0.08 * i))
            o['R%d_0' % i] = {'Q': qaxis(side, -9 * sp + 12 * c)}
            o['R%d_1' % i] = {'Q': qaxis(side, 14 * sp + 16 * c)}
        return o
    return top, [Anim('idle', 4.8, idle, fps=20), Anim('die', 3.0, die, fps=30)], len(B.tag_p) // 3


def briar(B, m, seed, j):
    """A clump of brambles about 2.4 m tall and 1.9 m wide: arching thorny canes, tangled."""
    rng = np.random.default_rng(seed)
    for c in range(9):
        x0, z0 = rng.uniform(-0.8, 0.8), rng.uniform(-0.2, 0.2)
        hgt = rng.uniform(1.7, 2.55)
        bend = rng.uniform(-0.9, 0.9)
        pts = V.curve([(x0, -0.35, z0), (x0 + 0.15 * bend, hgt * 0.45, z0 + rng.uniform(-0.25, 0.25)),
                       (x0 + 0.55 * bend, hgt * 0.92, z0 + rng.uniform(-0.3, 0.3)), (x0 + 1.05 * bend, hgt, z0 + rng.uniform(-0.3, 0.3)),
                       (x0 + 1.5 * bend, hgt * 0.72, z0 + rng.uniform(-0.3, 0.3))])
        n = 18
        P = [pts(i / n) for i in range(n + 1)]
        R = [0.075 * (1 - 0.75 * i / n) + 0.008 for i in range(n + 1)]
        V.tube_along(B, m['neck2'] if c % 3 == 0 else m['root'], P, R, [j] * (n + 1), lambda i, a: ((a / math.tau) % 1.0, i / n), sides=6)
        for i in range(1, n):
            a = i * 2.4 + c
            t = P[i + 1] - P[i]
            t /= np.linalg.norm(t)
            sd = np.cross(t, [0.2, 0.1, 1.0]); sd /= np.linalg.norm(sd)
            out = math.cos(a) * sd + math.sin(a) * np.cross(t, sd)
            cone(B, m['red'], P[i] + out * R[i] * 0.7, out - 0.3 * t, 0.028, 0.17, j, sides=4, twist=i, u_side=0.375, u_tip=0.875)
        if c % 2:
            V.leaf(B, m['leaf'], P[11], (rng.uniform(-1, 1), 0.3, rng.uniform(-1, 1)), 0.4, 0.13, j)


def parts():
    m = materials()
    top = Node('HydraParts')
    for h in range(3):
        mesh = Mesh('Loose%d' % h, outline=0.02, smooth=True)
        B = Builder(mesh)
        j = {0: 1.0}
        head(B, m, h, (0, 0, 0), j, j, j)
        L = 0.75
        at = V.curve([(0, 0, 0), (0.05, 0.04, -0.4), (-0.05, -0.05, -L)])
        V.build_tube(B, m['neck%d' % h], at, lambda s: NECK_R[h][1] * (1 + 0.2 * s), [0.0], [0], 0, n_len=8, sides=10)
        torn_end(B, m, h, np.array([-0.05, -0.05, -L]), j)
        top.add(Node('Loose%d' % h, mesh))
    for k in range(3):
        mesh = Mesh('Briar%d' % k, outline=0.02, smooth=True)
        B = Builder(mesh)
        briar(B, m, 5 + k, {0: 1.0})
        top.add(Node('Briar%d' % k, mesh))
    return top


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = hydra()
    p = os.path.join(out, 'hydra_boss.glb')
    write_glb(p, root, anims, indexed=True)
    print('hydra_boss.glb tris', tris, os.path.getsize(p) // 1024, 'KB')
    p = os.path.join(out, 'hydra_parts.glb')
    write_glb(p, parts(), [], indexed=True)
    print('hydra_parts.glb', os.path.getsize(p) // 1024, 'KB')


if __name__ == '__main__':
    main()
