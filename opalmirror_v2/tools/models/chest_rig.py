"""The seven treasure chests (Drayton, Dec 21 2026: "actually model each of the 7 chests", bronze, silver and gold,
an opal version of each, and the one on the floor), replacing the two-frame chest sprite.

Run: python3 chest_rig.py [OUT_DIR]   -> chest_<floor|bronze|silver|gold|opal_bronze|opal_silver|opal_gold>.glb

One builder, dressed by STYLES. Real joinery instead of a painted box: chamfered boards on a flaring body, a
barrel lid of staves, metal bands, corners, studs, a lock with its hasp, ring handles, feet. Pixel tiles at
PX_PER_M, nearest filtering, like the walls; bevels take a lighter or darker tile so edges read at 480x270.
Each step up adds to the silhouette, so the tier shows before its colour does: the floor chest is plain worn
oak and black iron; bronze stands on ball feet with a round boss; silver is taller on claw feet, with a mirror
for a lock and pointed corners; gold has its mirror ringed in cut blocks like the exit mirror's rim, a low cresting along
the lid and corner finials. The opal ones keep their tier's metal and shape, with panels of dark opal that catch light in
a few flakes, and opal crystals grown out of the seams in a few places.

Nodes: Body, Lid (its origin is the hinge: the game turns it about X to open) and Loot (the treasure, hidden
once the chest is emptied). Metres, +Y up, front +Z, origin on the floor.
"""
import math
import os
import sys

import numpy as np

import glb_kit
from glb_kit import Material, Mesh, Node, T, M, Rx, Ry, Rz, write_glb, to_img, hexc, xf

glb_kit.PX_PER_M = 44.0
HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, '..', '..', 'assets', 'models', 'props')
OUTLINE = 0.012              # only marks which meshes the game outlines (Outline.apply draws its own line)


# ------------------------------------------------------------------ pixel tiles
def ramp(*cols):
    return [hexc(c).astype(float) for c in cols]


def wood(cols, seed, n=48):
    """Boards seen along the grain: long streaks of darker and lighter pixels, a knot or two."""
    rng = np.random.default_rng(seed)
    dark, mid, light, hi = ramp(*cols)
    a = np.tile(mid, (n, n, 1))
    for _ in range(95):
        y, x, L = rng.integers(n), rng.integers(n), rng.integers(5, 22)
        a[y, (x + np.arange(L)) % n] = [dark, light, light, hi][rng.choice(4, p=[0.5, 0.25, 0.17, 0.08])]
    for _ in range(2):
        y, x = rng.integers(n), rng.integers(n)
        for dy, L in ((-1, 3), (0, 5), (1, 3)):
            a[(y + dy) % n, (x - L // 2 + np.arange(L)) % n] = dark
        a[y, x] = light
    return a


def metal(cols, seed, n=32, wear=0.5, patina=None):
    """Hammered metal: clustered dents, each with a lit pixel up left and a dark one down right. patina: a
    colour gathering in a few of them."""
    rng = np.random.default_rng(seed)
    dark, mid, light, hi = ramp(*cols)
    a = np.tile(mid, (n, n, 1))
    for _ in range(int(22 * wear) + 8):
        y, x, w, h = rng.integers(n), rng.integers(n), rng.integers(2, 5), rng.integers(1, 3)
        for j in range(h):
            a[(y + j) % n, (x + np.arange(w)) % n] = mid * 0.88 + dark * 0.12
        a[(y - 1) % n, (x + np.arange(w - 1)) % n] = light * 0.6 + mid * 0.4
        a[(y + h) % n, (x + 1 + np.arange(w - 1)) % n] = dark * 0.6 + mid * 0.4
    for _ in range(5):
        a[rng.integers(n), rng.integers(n)] = hi
    if patina:
        for _ in range(7):
            y, x, w = rng.integers(n), rng.integers(n), rng.integers(2, 6)
            a[y, (x + np.arange(w)) % n] = hexc(patina)
            a[(y + 1) % n, (x + 1 + np.arange(max(w - 2, 1))) % n] = hexc(patina) * 0.8
    return a


def lacquer(cols, seed, n=48):
    """Deep polished panels: nearly flat, a few long soft reflections."""
    rng = np.random.default_rng(seed)
    dark, mid, light, hi = ramp(*cols)
    a = np.tile(mid, (n, n, 1))
    for _ in range(26):
        y, x, L = rng.integers(n), rng.integers(n), rng.integers(8, 20)
        a[y, (x + np.arange(L)) % n] = dark if rng.random() < 0.6 else light
    for _ in range(5):
        y, x = rng.integers(n), rng.integers(n)
        a[y, (x + np.arange(3)) % n] = hi
    return a


OPAL = ('#0f2b4e', '#154770', '#1c6c94', '#2a98b4', '#52c4d0', '#9ce8e4')
OPAL_FIRE = ('#58d8e4', '#2f8cc4', '#bdf4f4', '#7fe8dc', '#246aa8', '#94d4f4')       # its crystals


DEEP_OPAL = ('#0c1626', '#12243a', '#173550', '#1d4c66', '#2b7488', '#5fb0b8', '#28264a')
DEEP_ODDS = (0.22, 0.28, 0.22, 0.13, 0.05, 0.0, 0.1)
DEEP_FIRE = ('#3d8fa4', '#245a7e', '#86c4cc', '#4f9f9f', '#1c4468', '#6494b4')       # the crystals on the chests


def opal(seed, n=48):
    """Ice blue opal (Drayton, Dec 21 2026): slanting clouds drifting from deep teal to pale cyan and back, with a
    few pale sparks. Tileable."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:n, 0:n] / n * 2 * math.pi
    f = (x + 2 * y) / (2 * math.pi) + 0.18 * np.sin(x - y + rng.uniform(0, 6)) + 0.12 * np.sin(2 * x + y + rng.uniform(0, 6))
    pal = np.array(ramp(*OPAL))
    pal = np.concatenate([pal, pal[-2:0:-1]])
    a = pal[(f * len(pal) + rng.uniform(-0.2, 0.2, (n, n))).astype(int) % len(pal)]
    for _ in range(12):
        j, i = rng.integers(n), rng.integers(n)
        a[j, (i + np.arange(2)) % n] = hexc('#eefaff')
    return a


def deep_opal(seed, n=48, cells=46):
    """The exit mirror's glass while it sleeps: big dark flakes in deep blue, a few of them catching light. Tileable."""
    rng = np.random.default_rng(seed)
    at = rng.uniform(0, n, (cells, 2))
    y, x = np.mgrid[0:n, 0:n]
    wrap = lambda v: (v + n / 2) % n - n / 2
    d = np.stack([np.hypot(wrap(x - cx), wrap(y - cy) * 0.75) for cx, cy in at])
    near = np.argsort(d, 0)[:2]
    pal = np.array(ramp(*DEEP_OPAL))
    kind = rng.choice(len(pal), cells, p=DEEP_ODDS)
    a = pal[kind[near[0]]]
    edge = np.take_along_axis(d, near[1:2], 0)[0] - np.take_along_axis(d, near[:1], 0)[0] < 1.0
    a[edge] = a[edge] * 0.72
    lit = rng.choice(cells, 4, replace=False)             # light running along the edges of a few
    vein = edge & np.isin(near[0], lit)
    a[vein] = pal[4]
    a[vein & (rng.random((n, n)) < 0.12)] = pal[5]
    return a


def mirror(n=24):
    """Glass: slanting bands of reflected light."""
    y, x = np.mgrid[0:n, 0:n]
    pal = np.array(ramp('#4c6c9c', '#6f9ac4', '#a6d0ea', '#eefaff', '#86b4da', '#5c80b0'))
    return pal[((x + y) // 2) % 6]


class Tone:
    """A surface with its lit and shaded bevel tiles."""

    def __init__(self, name, arr, glow=0.0, hi=1.32, lo=0.6):
        def mat(suffix, k):
            img = to_img(np.clip(arr * k, 0, 255).astype(np.uint8))
            return Material(name + suffix, img, emissive=(glow, glow, glow) if glow else None, emissive_tex=bool(glow))
        self.mid, self.hi, self.lo = mat('', 1.0), mat('_hi', hi), mat('_lo', lo)


def flat(name, col, glow=0.0):
    c = hexc(col).astype(float)
    return Material(name, to_img(np.tile(c, (4, 4, 1)).astype(np.uint8)),
                    emissive=tuple(glow * v / 255.0 for v in c) if glow else None)


# ------------------------------------------------------------------ solids
def face(mesh, mat, pts, away):
    """A flat polygon turned to look away from the point `away`."""
    pts = [np.asarray(p, float) for p in pts]
    n = np.cross(pts[1] - pts[0], pts[2] - pts[0])
    if np.dot(n, np.mean(pts, 0) - away) < 0:
        pts = pts[::-1]
    mesh.ppoly(mat, pts)


def hexa(mesh, tone, c, b=0.008):
    """A chamfered six-sided block. c[(i, j, k)], i/j/k 0 or 1 along its three edges (j roughly up)."""
    c = {k: np.asarray(v, float) for k, v in c.items()}
    mid = np.mean(list(c.values()), 0)
    P = {}
    for key in c:
        for a in range(3):                      # this corner's point on the face across axis a
            p = c[key].copy()
            for o in range(3):
                if o != a:
                    k2 = list(key); k2[o] = 1 - k2[o]
                    d = c[tuple(k2)] - c[key]; L = np.linalg.norm(d)
                    p += d / max(L, 1e-9) * min(b, L * 0.45)
            P[key, a] = p
    ring = [(0, 0), (1, 0), (1, 1), (0, 1)]
    at = lambda a, s, u, v: tuple(np.insert([u, v], a, s))
    for a in range(3):
        for s in (0, 1):
            face(mesh, tone.mid, [P[at(a, s, u, v), a] for u, v in ring], mid)
    for e in range(3):                          # the twelve edges
        a1, a2 = [a for a in range(3) if a != e]
        for s1 in (0, 1):
            for s2 in (0, 1):
                k = [0, 0, 0]; k[a1], k[a2] = s1, s2
                k0, k1 = list(k), list(k); k0[e], k1[e] = 0, 1
                pts = [P[tuple(k0), a1], P[tuple(k1), a1], P[tuple(k1), a2], P[tuple(k0), a2]]
                up = (np.mean(pts, 0) - mid)
                n = np.cross(pts[1] - pts[0], pts[2] - pts[0]); n = n / max(np.linalg.norm(n), 1e-9)
                n = n if np.dot(n, up) > 0 else -n
                face(mesh, tone.hi if n[1] > 0.25 else (tone.lo if n[1] < -0.25 else tone.mid), pts, mid)
    for key in c:
        face(mesh, tone.hi if key[1] else tone.lo, [P[key, 0], P[key, 1], P[key, 2]], mid)


def block(mesh, tone, x, y, z, b=0.008, warp=None, m=None):
    """An axis-aligned block from its (lo, hi) ranges, bent by warp(point) or placed by matrix m."""
    c = {(i, j, k): (x[i], y[j], z[k]) for i in (0, 1) for j in (0, 1) for k in (0, 1)}
    if warp:
        c = {k: warp(np.asarray(v, float)) for k, v in c.items()}
    if m is not None:
        c = {k: xf(m, [v])[0] for k, v in c.items()}
    hexa(mesh, tone, c, b)


def basis(n, up=(0, 1, 0)):
    n = np.asarray(n, float); n = n / np.linalg.norm(n)
    u = np.cross(up, n)
    if np.linalg.norm(u) < 1e-3:
        u = np.cross((0, 0, 1), n)
    u /= np.linalg.norm(u)
    return u, np.cross(n, u), n


def stud(mesh, tone, at, n, r=0.014, h=0.010, sides=6):
    """A domed nail head sitting on a surface."""
    u, v, n = basis(n); at = np.asarray(at, float)
    ang = [2 * math.pi * (i + 0.5) / sides for i in range(sides)]
    ring = lambda k, d: [at + n * d + (u * math.cos(a) + v * math.sin(a)) * r * k for a in ang]
    lo, up = ring(1.0, -0.004), ring(0.62, h)
    for i in range(sides):
        j = (i + 1) % sides
        s = math.sin((ang[i] + ang[j if j else 0] + (2 * math.pi if j == 0 else 0)) / 2)
        face(mesh, tone.hi if s > 0.3 else (tone.lo if s < -0.3 else tone.mid), [lo[i], lo[j], up[j], up[i]], at - n)
    face(mesh, tone.hi, up, at - n)


def disc(mesh, tone, at, n, r0, r1, h, sides=14, squash=1.0, inner=True):
    """A raised ring (r0 inner, r1 outer radius) on a surface; r0 0 gives a boss."""
    u, v, n = basis(n); at = np.asarray(at, float)
    ang = [2 * math.pi * (i + 0.5) / sides for i in range(sides)]
    ring = lambda r, d: [at + n * d + (u * math.cos(a) + v * math.sin(a) * squash) * r for a in ang]
    b = min(0.008, (r1 - r0) * 0.3)
    seq = [ring(r1, -0.004), ring(r1, h - b), ring(r1 - b, h)] + ([ring(r0 + b, h), ring(r0, h - b), ring(r0, -0.004)] if r0 > 0 else [])
    mids = at + n * (h * 0.4)
    for k in range(len(seq) - 1):
        for i in range(sides):
            j = (i + 1) % sides
            pts = [seq[k][i], seq[k][j], seq[k + 1][j], seq[k + 1][i]]
            s = math.sin(ang[i] + math.pi / sides) * (1 if k < 2 else -1)
            core = mids + (np.mean(pts, 0) - mids - n * np.dot(np.mean(pts, 0) - mids, n)) / max(np.linalg.norm(np.mean(pts, 0) - mids), 1e-6) * (r0 + r1) / 2 if r0 > 0 else at - n
            t = tone.mid if k == 2 else (tone.hi if s > 0.25 else (tone.lo if s < -0.25 else tone.mid))
            face(mesh, t, pts, core)
    if r0 <= 0:
        face(mesh, tone.mid, seq[-1], at - n)


def torus(mesh, tone, at, n, R, r, segs=14, sides=5, a0=0.0, a1=360.0):
    u, v, n = basis(n); at = np.asarray(at, float)
    full = abs(a1 - a0) >= 359.9
    k = segs if full else segs + 1
    A = [math.radians(a0 + (a1 - a0) * i / segs) for i in range(k)]
    cen = [at + (u * math.cos(a) + v * math.sin(a)) * R for a in A]
    rings = [[c + (((c - at) / R) * math.cos(b) + n * math.sin(b)) * r for b in [2 * math.pi * (s + 0.5) / sides for s in range(sides)]] for c in cen]
    for i in range(segs):
        j = (i + 1) % k
        for s in range(sides):
            s2 = (s + 1) % sides
            pts = [rings[i][s], rings[i][s2], rings[j][s2], rings[j][s]]
            mid = (cen[i] + cen[j]) / 2
            up = (np.mean(pts, 0) - mid)[1] / r
            face(mesh, tone.hi if up > 0.35 else (tone.lo if up < -0.35 else tone.mid), pts, mid)


def spike(mesh, tones, base, tip, r, sides=5, twist=0.0, waist=0.62):
    """A crystal or finial: a prism up to `waist` of its length, then a point. tones: one per side, repeating."""
    base, tip = np.asarray(base, float), np.asarray(tip, float)
    u, v, n = basis(tip - base, up=(0.13, 0.2, 0.97))
    L = np.linalg.norm(tip - base)
    ring = lambda k, d: [base + n * d + (u * math.cos(a) + v * math.sin(a)) * r * k
                         for a in [twist + 2 * math.pi * i / sides for i in range(sides)]]
    lo, up = ring(0.8, 0.0), ring(1.0, L * waist)
    for i in range(sides):
        j = (i + 1) % sides
        m = tones[i % len(tones)]
        ax = base + n * L * 0.4
        face(mesh, m, [lo[i], lo[j], up[j], up[i]], ax)
        face(mesh, m, [up[i], up[j], tip], ax)


# ------------------------------------------------------------------ the chest
BLACK_IRON = ('#26242c', '#45434f', '#6c6a78', '#a09fae')
BRONZE = ('#4a3020', '#8e6640', '#bd915c', '#ecca90')
SILVER = ('#525c7c', '#8f9cba', '#c6d2e6', '#f4f8ff')
GOLD = ('#8a5a14', '#dca031', '#ffd45e', '#fff3b0')
BRASS = ('#5f4a1c', '#a08038', '#d0ac58', '#f4dc96')

# What the chests are made of now (Drayton, Dec 22 2026: the good ones were "so bright and shiny" and didn't match the
# theme): old metal, dark in the dents and only rubbed bright here and there, on dark seasoned boards.
OLD_IRON = ('#1e1c22', '#38353c', '#524e57', '#77727c')
OLD_BRONZE = ('#241a14', '#573f2c', '#745640', '#9a7c5c')
OLD_SILVER = ('#2b2d38', '#62656f', '#858995', '#b4b8c0')
OLD_GOLD = ('#241d13', '#66552e', '#857241', '#b8a36c')
OLD_BRASS = ('#2c2414', '#655431', '#857046', '#ac966a')

STYLES = {
    'floor': dict(wood=wood(('#2c1e15', '#4c3624', '#5e452f', '#73583f'), 3), trim=OLD_IRON, lock=OLD_BRASS,
                  w=0.47, h=0.38, d=0.29, lid=0.22, boards=3, flare=0.03, feet=None, crest=None, worn=0.007),
    'bronze': dict(wood=wood(('#1f1410', '#38241c', '#452e24', '#573d30'), 5), trim=OLD_BRONZE, lock=OLD_BRONZE,
                   w=0.48, h=0.40, d=0.30, lid=0.25, boards=3, flare=0.05, feet='ball', crest=None, worn=0.005),
    'silver': dict(wood=wood(('#12141c', '#21242f', '#2b2f3c', '#3c4150'), 7), trim=OLD_SILVER, lock=OLD_SILVER,
                   w=0.48, h=0.42, d=0.30, lid=0.28, boards=3, flare=0.07, feet='claw', crest='silver', worn=0.004),
    'gold': dict(wood=wood(('#1a0d10', '#2f171b', '#3c1f23', '#4e2d30'), 9), trim=OLD_GOLD, lock=OLD_GOLD,
                 w=0.50, h=0.43, d=0.31, lid=0.30, boards=3, flare=0.08, feet='claw', crest='gold', worn=0.004),
}
STAVES = 7
# How much bigger each stands than the sizes above (Drayton, Dec 22 2026: "let's make them bigger"), a step up a tier.
# chest.gd's SCALE holds the same numbers for the collision, light and name.
SCALE = {'floor': 1.25, 'bronze': 1.3, 'silver': 1.4, 'gold': 1.5}


def crystals(mesh, tones, at, out, n, size, seed):
    """A cluster of opal crystals leaning out of a seam."""
    rng = np.random.default_rng(seed)
    u, v, o = basis(out)
    for i in range(n):
        big = i == 0
        d = o + (0 if big else 1) * (u * rng.uniform(-0.8, 0.8) + v * rng.uniform(-0.5, 0.8))
        d = d / np.linalg.norm(d)
        L = size * (1.0 if big else rng.uniform(0.4, 0.75))
        p = np.asarray(at, float) + (0 if big else 1) * (u * rng.uniform(-0.05, 0.05) + v * rng.uniform(-0.03, 0.03)) - o * 0.02
        k = rng.integers(len(tones))
        spike(mesh, tones[k:] + tones[:k], p, p + d * L, max(L * 0.2, 0.012), sides=5, twist=rng.uniform(0, 6))


def build(key):
    is_opal = key.startswith('opal_')
    st = STYLES[key.replace('opal_', '')]
    W, H, D, LH, F = st['w'], st['h'], st['d'], st['lid'], st['flare']
    rng = np.random.default_rng(len(key) * 7 + 1)
    board = Tone('ch_opal', deep_opal(21 + len(key)), glow=0.3, hi=1.3, lo=0.62) if is_opal else Tone('ch_board', st['wood'])
    trim = Tone('ch_trim', metal(st['trim'], 11, patina={'bronze': '#456a5e', 'gold': '#4a3516'}.get(key.replace('opal_', ''))), hi=1.2, lo=0.6)
    lock = Tone('ch_lock', metal(st['lock'], 13, wear=0.2), hi=1.25, lo=0.6)
    dark = flat('ch_dark', '#120c12')
    lining = flat('ch_lining', '#0a1420' if is_opal else {'floor': '#1d1410', 'bronze': '#1c100d', 'silver': '#10121a', 'gold': '#220a0e'}[key])
    glass = Tone('ch_glass', opal(5) * 0.72 if is_opal else mirror() * 0.62, glow=0.25 if is_opal else 0.06)
    fire = [flat('ch_fire%d' % i, c, 0.22) for i, c in enumerate(DEEP_FIRE)]

    foot = {None: 0.0, 'ball': 0.075, 'claw': 0.07}[st['feet']]
    top = foot + H
    k = lambda y: 1.0 + F * (y - foot) / H                # the body flares toward the rim
    warp = lambda p: np.array([p[0] * k(p[1]), p[1], p[2] * k(p[1])])
    body, bits = Mesh('Body', outline=OUTLINE), Mesh('BodyBits')
    lid, lbits = Mesh('Lid', outline=OUTLINE), Mesh('LidBits')
    t = 0.045                                             # wall thickness

    # ---- body: boards, a floor and a dark lining
    ys = np.linspace(foot, top, st['boards'] + 1)
    for i in range(st['boards']):
        y = (ys[i], ys[i + 1])
        for s in (1, -1):
            j = lambda: rng.uniform(-st['worn'], st['worn'])
            e = j()
            block(body, board, (-W, W), y, sorted((s * (D - t), s * (D + e))), 0.010, warp)
            e = j()
            block(body, board, sorted((s * (W - t), s * (W + e))), y, (-(D - t), D - t), 0.010, warp)
    iw, idp = W - t - 0.002, D - t - 0.002
    c0 = [warp(np.array(p, float)) for p in ((-iw, foot + 0.03, -idp), (iw, foot + 0.03, -idp), (iw, foot + 0.03, idp), (-iw, foot + 0.03, idp))]
    c1 = [warp(np.array((p[0] / k(p[1]), top - 0.004, p[2] / k(p[1])))) for p in c0]
    far = np.array([0, 50.0, 0])
    body.ppoly(lining, c0[::-1])
    for i in range(4):
        j = (i + 1) % 4
        q = [c0[i], c0[j], c1[j], c1[i]]
        out = np.mean(q, 0) * 3.0; out[1] = np.mean(q, 0)[1]
        face(body, lining, q, out)                        # looks inward
    face(body, dark, [warp(np.array((x, foot, z), float)) for x, z in ((-W, -D), (W, -D), (W, D), (-W, D))], np.array([0, foot + 1.0, 0]))

    # ---- metal: a skirt, a rim, corner posts, straps and their studs
    P = 0.014                                             # how proud of the wood it stands
    def frame(mesh, y, grow=0.0, w=warp, d0=0.02):
        g = P + grow
        for s in (1, -1):
            block(mesh, trim, (-W - g, W + g), y, sorted((s * (D - d0), s * (D + g))), 0.007, w)
            block(mesh, trim, sorted((s * (W - d0), s * (W + g))), y, (-(D - d0), D - d0), 0.007, w)
    skirt, rim = 0.055, 0.045
    frame(body, (foot - 0.002, foot + skirt), 0.006)
    frame(body, (top - rim, top), 0.0)
    post = 0.075
    for sx in (1, -1):
        for sz in (1, -1):
            y = (foot + skirt - 0.004, top - rim + 0.004)
            block(body, trim, sorted((sx * (W - post), sx * (W + P))), y, sorted((sz * (D - 0.02), sz * (D + P))), 0.007, warp)
            block(body, trim, sorted((sx * (W - 0.02), sx * (W + P))), y, sorted((sz * (D - post), sz * (D - 0.02))), 0.007, warp)
            for q in (0.25, 0.75):
                yy = y[0] + (y[1] - y[0]) * q
                stud(bits, trim, warp(np.array((sx * (W - 0.03), yy, sz * (D + P)))), (0, 0, sz))
                stud(bits, trim, warp(np.array((sx * (W + P), yy, sz * (D - 0.03)))), (sx, 0, 0))
    straps = {'floor': [0.24], 'bronze': [0.25], 'silver': [0.2], 'gold': [0.21]}[key.replace('opal_', '')]
    sw = 0.032
    for x in straps:
        for sx in (1, -1):
            for sz in (1, -1):
                y = (foot + skirt - 0.004, top - rim + 0.004)
                block(body, trim, (sx * x - sw, sx * x + sw), y, sorted((sz * (D - 0.02), sz * (D + P * 0.8))), 0.007, warp)
                for q in (0.2, 0.5, 0.8):
                    stud(bits, trim, warp(np.array((sx * x, y[0] + (y[1] - y[0]) * q, sz * (D + P * 0.8)))), (0, 0, sz), 0.012)
    for sx in (1, -1):                                    # ring handles on the ends
        at = warp(np.array((sx * (W + 0.004), foot + H * 0.56, 0.0)))
        disc(body, trim, at, (sx, 0, 0), 0.0, 0.045, 0.016, 8)
        torus(body, lock, at + np.array((sx * 0.026, -0.052, 0)), (sx, 0, 0.0), 0.058, 0.011)

    # ---- feet
    if st['feet'] == 'ball':
        for sx in (1, -1):
            for sz in (1, -1):
                at = T(sx * (W - 0.03), 0.042, sz * (D - 0.03))
                body.ellipsoid(trim.mid, 0.058, 0.042, 0.058, 9, 5, at)
    elif st['feet'] == 'claw':
        for sx in (1, -1):
            for sz in (1, -1):
                o = np.array((sx, 0, sz)) / math.sqrt(2)
                base = np.array((sx * (W - 0.045), 0, sz * (D - 0.045)))
                block(body, trim, (-0.045, 0.045), (0.03, foot + 0.03), (-0.045, 0.05), 0.012,
                      m=M(T(*base), Ry(math.degrees(math.atan2(o[0], o[2])))))
                for a in (-32, 0, 32):                    # three talons
                    d = xf(Ry(math.degrees(math.atan2(o[0], o[2])) + a), [(0, 0, 1)])[0]
                    p = base + d * 0.03 + np.array((0, 0.045, 0))
                    bits.tube(trim.hi, [p, p + d * 0.045 + np.array((0, -0.006, 0)), p + d * 0.072 + np.array((0, -0.043, 0))], [0.02, 0.018, 0.004], 5)

    # ---- the lid, about its hinge at the back of the rim
    LW, LD = W * (1 + F) + 0.004, D * (1 + F) + 0.004
    hinge = np.array((0.0, top, -LD))
    base_h = 0.05                                         # its straight sides, under the barrel
    def arc(a, r=0.0, x=0.0):
        """A point on the lid: a from 0 (front) to 180 (back), r out from the staves' outside."""
        c, s = math.cos(math.radians(a)), math.sin(math.radians(a))
        n = np.array((c / LD, s / LH)); n /= np.linalg.norm(n)
        return np.array((x, base_h + LH * s + n[1] * r, LD + LD * c + n[0] * r))
    A = np.linspace(0, 180, STAVES + 1)
    def bow(mesh, tone, x, r0, r1, a0, a1, b=0.009):
        hexa(mesh, tone, {(i, j, q): arc((a0, a1)[q], (r0, r1)[j], x[i]) for i in (0, 1) for j in (0, 1) for q in (0, 1)}, b)
    for i in range(STAVES):
        e = rng.uniform(-st['worn'], st['worn'])
        bow(lid, board, (-LW + 0.012, LW - 0.012), -0.034, e, A[i], A[i + 1], 0.010)
    lid_w = lambda p: p
    def lid_frame(y, g):
        for s in (1, -1):
            z = (LD + s * (LD - 0.03), LD + s * (LD + g))
            block(lid, trim, (-LW - g, LW + g), y, sorted(z), 0.007)
            block(lid, trim, sorted((s * (LW - 0.03), s * (LW + g))), y, (0.03, 2 * LD - 0.03), 0.007)
    lid_frame((0.004, base_h + 0.006), P)
    for s in (1, -1):                                     # the ends: boards under an arch of metal
        end = [arc(a, -0.03, s * (LW - 0.01)) for a in np.linspace(0, 180, STAVES + 1)]
        face(lid, board.mid, end, np.array((0, 0.1, LD)))
        face(lid, lining, [p - np.array((s * 0.035, 0, 0)) for p in end], np.array((s * 5.0, 0.1, LD)))
        for i in range(STAVES):
            bow(lid, trim, sorted((s * (LW - 0.05), s * (LW + P))), -0.05, P, A[i], A[i + 1])
        for a in (28, 62, 90, 118, 152):
            stud(lbits, trim, arc(a, P, s * (LW - 0.018)), arc(a, 1.0) - arc(a, 0.0), 0.012)
        n = 1 if st['crest'] is None else 0
        if n:
            disc(lid, trim, (s * (LW - 0.012), base_h + LH * 0.4, LD), (s, 0, 0), 0.0, 0.05, 0.02, 8)
        else:
            disc(lid, trim, (s * (LW - 0.012), base_h + LH * 0.42, LD), (s, 0, 0), 0.04, 0.068, 0.018, 12)
            disc(lbits, glass, (s * (LW - 0.012), base_h + LH * 0.42, LD), (s, 0, 0), 0.0, 0.042, 0.006, 12)
    for i in range(STAVES):                               # inside of the barrel
        p = [arc(A[i], -0.037, -LW + 0.04), arc(A[i], -0.037, LW - 0.04), arc(A[i + 1], -0.037, LW - 0.04), arc(A[i + 1], -0.037, -LW + 0.04)]
        face(lid, lining, p, arc((A[i] + A[i + 1]) / 2, 1.0))
    for x in straps:
        for sx in (1, -1):
            for i in range(STAVES):
                bow(lid, trim, (sx * x - sw, sx * x + sw), -0.01, P * 0.8, A[i], A[i + 1])
            for a in A[1:-1]:
                stud(lbits, trim, arc(a, P * 0.8, sx * x), arc(a, 1.0) - arc(a, 0.0), 0.012)

    # ---- the lock, and what the better chests wear over it
    front = D * k(top - 0.06) + P
    zl = 2 * LD + P                                       # the lid's front, in the lid's own space
    at = np.array((0, top - 0.075, front - 0.006))
    if st['crest'] is None:
        r = 0.075 if key == 'floor' else 0.088
        if key == 'floor':
            block(body, lock, (-0.062, 0.062), (top - 0.15, top - 0.012), (front - 0.02, front + 0.014), 0.012)
        else:
            disc(body, lock, at, (0, 0, 1), 0.0, r, 0.022, 14)
            disc(body, lock, at, (0, 0, 1), r * 0.62, r * 0.8, 0.032, 14)
        zk = front + (0.0145 if key == 'floor' else 0.0165)
        bits.ellipsoid(dark, 0.013, 0.013, 0.004, 8, 4, T(0, top - 0.078, zk))
        block(bits, Tone('ch_key', np.tile(hexc('#120c12').astype(float), (4, 4, 1))), (-0.006, 0.006), (top - 0.112, top - 0.08), (zk - 0.004, zk + 0.003), 0.001)
        block(lid, trim, (-0.036, 0.036), (-0.045, base_h + 0.012), (zl - 0.012, zl + 0.022), 0.009)      # the hasp
        stud(lbits, trim, (0, 0.028, zl + 0.022), (0, 0, 1), 0.014)
    else:
        big = st['crest'] == 'gold'
        r = 0.105 if big else 0.092
        c = np.array((0, base_h + 0.03, zl + 0.004))      # a mirror for a lock: it rides on the lid, over the seam
        if big:                                           # cut blocks round it and a keystone, like the exit mirror's rim
            for i in range(12):
                a0, a1 = (math.pi / 2 + 2 * math.pi * (i + e) / 12 for e in (-0.44, 0.44))
                out = r + (0.052 if i == 0 else 0.03)
                hexa(lid, lock, {(q, j, w): c + np.array((math.cos(a) * o, math.sin(a) * o * 1.12, z)) for q, a in enumerate((a0, a1))
                                 for j, o in enumerate((r - 0.012, out)) for w, z in enumerate((-0.008, 0.026 if i == 0 else 0.018))}, 0.006)
        disc(lid, lock, c, (0, 0, 1), r * 0.7, r, 0.03, 18, squash=1.12)
        disc(lbits, glass, c, (0, 0, 1), 0.0, r * 0.72, 0.012, 18, squash=1.12)
        for a in (0, 90, 180, 270):
            d = np.array((math.cos(math.radians(a)), math.sin(math.radians(a)) * 1.12, 0))
            stud(lbits, glass if big else lock, c + d * r * 0.86 + np.array((0, 0, 0.028)), (0, 0, 1), 0.015, 0.014)
        block(body, lock, (-0.05, 0.05), (top - 0.13, top - 0.01), (front - 0.02, front + 0.008), 0.012)
        # gussets in the panels' corners and a stone set in each side panel, front and back
        y0, y1 = foot + skirt, top - rim
        for sz in (1, -1):
            for x0, x1 in ((-straps[0] + sw, straps[0] - sw), (straps[0] + sw, W - post), (-W + post, -straps[0] - sw)):
                g = min(0.075, (x1 - x0) * 0.42)
                for cx, dx in ((x0, 1), (x1, -1)):
                    for cy, dy in ((y0, 1), (y1, -1)):
                        tri = [(cx - dx * 0.004, cy - dy * 0.004), (cx + dx * g, cy - dy * 0.004), (cx + dx * g * 0.3, cy + dy * g * 0.3), (cx - dx * 0.004, cy + dy * g)]
                        lo3 = [warp(np.array((x, y, sz * (D - 0.004)))) for x, y in tri]
                        up3 = [warp(np.array((x, y, sz * (D + P * 0.62)))) for x, y in tri]
                        core = np.mean(lo3, 0) - np.array((0, 0, sz * 0.02))
                        face(body, trim.mid, up3, core)
                        for q in range(4):
                            w = (q + 1) % 4
                            face(body, trim.hi if dy < 0 else trim.lo, [lo3[q], lo3[w], up3[w], up3[q]], core)
                if x1 - x0 < 0.25:
                    m0 = warp(np.array(((x0 + x1) / 2, (y0 + y1) / 2, sz * D)))
                    disc(body, trim, m0, (0, 0, sz), 0.0, 0.034, 0.012, 4, squash=1.5)
                    disc(bits, glass, m0 + np.array((0, 0, sz * 0.008)), (0, 0, sz), 0.0, 0.02, 0.012, 4, squash=1.5)
        # corner finials on the lid's shoulders, a crest along its top
        for sx in (1, -1):
            for a in (38, 142):
                n = arc(a, 1.0) - arc(a, 0.0)
                p = arc(a, P * 0.5, sx * (LW - 0.02))
                q = p + (n * 0.75 + np.array((sx * 0.5, 0.35, 0))) * (0.062 if big else 0.05)
                spike(lid, [trim.hi, trim.mid, trim.lo, trim.mid], p, q, 0.026 if big else 0.02, 5, waist=0.35)
        if big:
            block(lid, trim, (-0.4, 0.4), (base_h + LH - 0.004, base_h + LH + 0.026), (LD - 0.022, LD + 0.022), 0.008)
            for x, hgt in ((-0.3, 0.05), (-0.15, 0.065), (0.0, 0.1), (0.15, 0.065), (0.3, 0.05)):      # a low cresting of blunt leaves
                p = np.array((x, base_h + LH + 0.02, LD))
                spike(lid, [trim.hi, trim.mid, trim.lo, trim.mid], p, p + np.array((0, hgt, 0)), 0.017 + hgt * 0.12, 4, waist=0.45)
        else:
            block(lid, trim, (-0.17, 0.17), (base_h + LH - 0.004, base_h + LH + 0.022), (LD - 0.02, LD + 0.02), 0.008)
            torus(lid, trim, (0, base_h + LH + 0.02, LD), (0, 0, 1), 0.052, 0.011, 9, 5, 0, 180)       # a carrying arch
            for sx in (1, -1):
                p = np.array((sx * 0.12, base_h + LH + 0.018, LD))
                spike(lid, [trim.hi, trim.mid, trim.lo, trim.mid], p, p + np.array((0, 0.06, 0)), 0.017, 4, waist=0.4)

    # ---- opal breaking out of the seams
    if is_opal:
        # grown from a few places, one big cluster to a chest, not a sprinkle over all of it
        s0 = {'opal_bronze': 0.13, 'opal_silver': 0.16, 'opal_gold': 0.19}[key]
        n0 = {'opal_bronze': 5, 'opal_silver': 6, 'opal_gold': 7}[key]
        for i, (sx, sz, y, sc) in enumerate(((1, 1, foot + 0.04, 0.95), (-1, -1, foot + 0.05, 1.0), (-1, 1, foot + 0.03, 0.55))):
            crystals(body, fire, warp(np.array((sx * (W + 0.005), y, sz * (D + 0.005)))), (sx, 0.75, sz * 0.8), n0, s0 * sc, 31 + i)
        for i, (x, a, sc) in enumerate(((-0.37, 112, 1.15), (0.38, 48, 0.6))):
            if key == 'opal_bronze' and i == 1:
                continue
            o = arc(a, 1.0) - arc(a, 0.0)
            crystals(lid, fire, arc(a, 0.0, x), o + np.array((0.5 * np.sign(x), 0.3, 0)), n0, s0 * sc, 41 + i)

    # ---- what's inside: a heap of coins and a few stones
    loot = Mesh('Loot')
    coin = Tone('ch_coin', metal(('#463418', '#86682f', '#a98849', '#d0b47c'), 17, n=16, wear=0.3), glow=0.08)
    r2 = np.random.default_rng(5)
    mw, md, my = iw * k(top) - 0.02, idp * k(top) - 0.02, top - 0.10
    hill = lambda x, z: my + 0.075 * max(0.0, 1 - (x / mw) ** 2 * 0.9 - (z / md) ** 2 * 0.8)
    n = 9
    gx, gz = np.linspace(-mw, mw, n + 4), np.linspace(-md, md, n)
    for i in range(len(gx) - 1):
        for j in range(n - 1):
            q = [(gx[i], gz[j]), (gx[i], gz[j + 1]), (gx[i + 1], gz[j + 1]), (gx[i + 1], gz[j])]
            loot.ppoly([coin.mid, coin.lo][(i + j) % 2], [np.array((x, hill(x, z) - 0.004, z)) for x, z in q])
    for _ in range(80):
        x, z = r2.uniform(-0.94, 0.94) * mw, r2.uniform(-0.92, 0.92) * md
        nrm = np.array((r2.normal(0, 0.35), 1.0, r2.normal(0, 0.35) + 0.25))
        stud(loot, coin, (x, hill(x, z) + r2.uniform(0, 0.012), z), nrm, r2.uniform(0.022, 0.032), 0.008, 7)
    gems = [flat('ch_gem%d' % i, c, 0.35) for i, c in enumerate(('#b8443a', '#d8887a', '#3d9a62', '#86c8a0', '#477fb8', '#94b8d4'))]
    for i, (x, z) in enumerate(((-0.2, 0.09), (0.12, 0.02), (0.27, 0.12), (-0.06, 0.15), (-0.31, -0.03))):
        p = np.array((x, hill(x, z) + 0.004, z))
        pair = fire[i % 3:i % 3 + 3] if is_opal else gems[(i % 3) * 2:(i % 3) * 2 + 2]
        d = np.array((r2.normal(0, 0.4), 1, r2.normal(0, 0.4))); d /= np.linalg.norm(d)
        spike(loot, pair, p - d * 0.02, p + d * 0.055, 0.03, 6, waist=0.45)

    root = Node('Chest')
    root.add(Node('Body', body), Node('BodyBits', bits), Node('Loot', loot))
    ln = Node('Lid', lid, t=tuple(hinge)); ln.add(Node('LidBits', lbits)); root.add(ln)
    return root


def build_scaled(key):
    """build() at the chest's SCALE, with the pixels of its textures kept at the same size in the world."""
    k, px = SCALE[key.replace('opal_', '')], glb_kit.PX_PER_M
    glb_kit.PX_PER_M = px * k
    try:
        root = build(key)
    finally:
        glb_kit.PX_PER_M = px

    def grow(n):
        n.t = n.t * k
        for g in (n.mesh.groups.values() if n.mesh else ()):
            g[0][:] = [p * k for p in g[0]]
        for c in n.children:
            grow(c)
    grow(root)
    return root


KEYS = ['floor', 'bronze', 'silver', 'gold', 'opal_bronze', 'opal_silver', 'opal_gold']

if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    for key in KEYS:
        path = os.path.join(out, 'chest_%s.glb' % key)
        write_glb(path, build_scaled(key), indexed=True)
        print(key, os.path.getsize(path) // 1024, 'KB')
