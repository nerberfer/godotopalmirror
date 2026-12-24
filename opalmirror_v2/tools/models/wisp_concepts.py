"""Crystal Wisp design directions (Dec 20 2026; Drayton: the first 3D pass "looks very basic and uninteresting").

    python3 tools/models/wisp_concepts.py OUT_DIR [a b c]

Writes crystal_wisp_<a|b|c>.glb, each with a `float` clip, for comparison renders. All three keep the sprite's
size, place (origin = hover origin, core about 0.9 m up) and palette, and share the richer parts the first pass
lacked: bevelled gem facets (each facet a lit rim round a flat face, like a cut stone), facets that face the core
glowing pink from inside (an emission map), several sizes of crystal, and a tail of twisted ribbons on joint
chains (`T<i>_<k>`, so `EnemyModel.drag_prefix = "T"` trails them).

    a  Reliquary eye: a pink eye in the core that can follow you, held in a gyroscope of two crystal rings
       that turn opposite ways, the sprite's side shards riding on them; the crown a cluster of three spires
    b  Geode bloom: a closed bud of five geode petals, dark banded rock outside, lined with glowing amethyst
       druze inside, cracked open round a cluster of pink core crystals; half-geodes orbit it; the tail hangs
       from a chain of small crystals
    c  Shard wraith: a hood of overlapping slate plates crowned with spikes, the core as a face inside with two
       eye glints, two floating claw hands of pink shards (the sprite's side shards), a ragged robe of ribbons
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy.spatial import ConvexHull, cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, write_glb

OUTLINE = 0.016
CORE_Y = 0.885


def hexc(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


# ---------------------------------------------------------------- one palette strip for every gem facet
# name -> (colour, glow colour or None). The emission map glows only the glow columns.
# s0..s7 are violet amethyst, shared with the Opalbuster and the Geodeback (amethyst_kit.py). They were a cold grey slate
# until Dec 21 2026: grey is what the Bulwark trait's iron plates look like.
PAL = [
    ('s0', '1c1440', None), ('s1', '2f2163', None), ('s2', '46328a', None), ('s3', '6048ab', None),
    ('s4', '7d64c6', None), ('s5', '9d86da', None), ('s6', 'c2b0ee', None), ('s7', 'e6dcff', None),
    ('p0', '5a1c53', None), ('p1', '7c416e', None), ('p2', '9e668a', None), ('p3', 'c08ba6', None),
    ('p4', 'ffd6de', None),
    ('g0', '8a3a7c', 'a8346f'), ('g1', 'c25a9c', 'e0569a'), ('g2', 'ff96c8', 'ff7ab8'),
    ('g3', 'ffd6ea', 'ffc8e2'), ('g4', 'ffffff', 'fff0f8'),
    ('v0', '0e062d', None), ('v1', '241244', None), ('v2', '3b1f5b', None), ('v3', '512c73', None),
    ('a0', '4a2f7a', '3a1a66'), ('a1', '6b47a8', '5a2f99'), ('a2', '9a74d6', '7d4fd0'), ('a3', 'c9b0ff', 'a884ff'),
    ('r0', '22222c', None), ('r1', '33313f', None), ('r2', '48455a', None), ('r3', '615d76', None),
    ('b0', 'e8f4f0', None), ('b1', 'a9c4d2', None), ('b2', '7a6aa8', None), ('b3', 'd6a8d0', None),
]
PAL_IDX = {n: i for i, (n, _, _) in enumerate(PAL)}


def pal_textures():
    n = len(PAL)
    col = np.array([[hexc(c) for _, c, _ in PAL]], float)
    glo = np.array([[hexc(g) if g else np.zeros(3) for _, _, g in PAL]], float)
    a = np.full((1, n, 1), 255.0)
    return (Image.fromarray(np.concatenate([col[..., None].squeeze(-1), a], 2).astype(np.uint8), 'RGBA'),
            Image.fromarray(np.concatenate([glo, a], 2).astype(np.uint8), 'RGBA'))


def uv(name):
    return ((PAL_IDX[name] + 0.5) / len(PAL), 0.5)


LIGHT = np.array([-0.45, 0.75, 0.55])
LIGHT /= np.linalg.norm(LIGHT)


def shade(ramp_names, nrm, seed=0, lift=0):
    """Pick a colour from a dark-to-lit ramp by how a facet faces the drawing's light (upper left, front)."""
    d = float(np.dot(nrm, LIGHT))
    k = 0.5 + 0.5 * d + 0.1 * math.sin(seed * 12.9898 + 1.3)
    i = int(np.clip(round(k * (len(ramp_names) - 1)) + lift, 0, len(ramp_names) - 1))
    return i


SLATE = ['s1', 's2', 's3', 's4', 's5', 's6']
PINK = ['p1', 'p2', 'p3', 'p4', 'g3']
ROCK = ['r0', 'r1', 'r2', 'r3']
AMETH = ['a0', 'a1', 'a2', 'a3']


def gem(mesh, mat, pts, ramp=SLATE, at=(0, 0, 0), bevel=0.24, lift=0.0, seed=0, glow_from=None,
        glow_ramp=('g0', 'g1', 'g2'), rim_up=1, face_override=None):
    """A convex crystal round pts, every facet bevelled: a rim band one step lighter than the facet, round an
    inset face. Facets that look toward glow_from (a point, e.g. the core) take the glowing ramp instead."""
    pts = np.asarray(pts, float) - np.asarray(at, float)
    hull = ConvexHull(pts)
    c0 = pts.mean(0)
    planes = {}
    for k, s in enumerate(hull.simplices):
        key = tuple(np.round(hull.equations[k], 4))
        planes.setdefault(key, set()).update(s.tolist())
    gp = None if glow_from is None else np.asarray(glow_from, float) - np.asarray(at, float)
    for pi, (key, idx) in enumerate(planes.items()):
        n = np.array(key[:3])
        poly = pts[list(idx)]
        c = poly.mean(0)
        e1 = poly[0] - c
        if np.linalg.norm(e1) < 1e-9:
            continue
        e1 /= np.linalg.norm(e1)
        e2 = np.cross(n, e1)
        order = np.argsort([math.atan2(np.dot(p - c, e2), np.dot(p - c, e1)) for p in poly])
        poly = poly[order]
        r = ramp
        if gp is not None:
            to = gp - c
            if np.dot(n, to) > 0.25 * np.linalg.norm(to):
                r = list(glow_ramp)
        if face_override:
            r = face_override(c, n) or r
        i = shade(r, n, seed * 17 + pi)
        face, rim = r[i], r[min(len(r) - 1, i + rim_up)]
        inner = c + (poly - c) * (1 - bevel) + n * lift
        m = len(poly)
        for k in range(m):
            a, b = poly[k], poly[(k + 1) % m]
            ia, ib = inner[k], inner[(k + 1) % m]
            _tri_out(mesh, mat, a, b, ib, uv(rim), c0)
            _tri_out(mesh, mat, a, ib, ia, uv(rim), c0)
        for k in range(1, m - 1):
            _tri_out(mesh, mat, inner[0], inner[k], inner[k + 1], uv(face), c0)


def _tri_out(mesh, mat, a, b, c, u, centre):
    if np.dot(np.cross(b - a, c - a), (a + b + c) / 3 - centre) < 0:
        b, c = c, b
    mesh.tri(mat, a, b, c, u, u, u)


def shard(L, r, n=5, rr=0.0, top=0.55, waist=0.1):
    """A long bipyramid crystal along +Y, base at y = -L*(1-top)."""
    pts = [(0, L * top, 0), (0, -L * (1 - top), 0)]
    pts += [(r * math.sin(a + rr), L * waist, r * math.cos(a + rr)) for a in np.linspace(0, math.tau, n + 1)[:-1]]
    pts += [(r * 0.75 * math.sin(a + rr + 0.5), -L * 0.15, r * 0.75 * math.cos(a + rr + 0.5))
            for a in np.linspace(0, math.tau, n + 1)[:-1]]
    return np.array(pts)


def prism(L, r, n=6, tip=0.3, rr=0.0, base_tip=0.0):
    """A quartz point: an n-sided column of length L along +Y from the origin, a pyramid tip tip*L long."""
    pts = []
    for a in np.linspace(0, math.tau, n + 1)[:-1]:
        x, z = r * math.sin(a + rr), r * math.cos(a + rr)
        pts += [(x, 0, z), (x, L * (1 - tip), z)]
    pts.append((0, L, 0))
    if base_tip:
        pts.append((0, -base_tip * L, 0))
    return np.array(pts)


def orient(pts, axis, at):
    """pts built along +Y, turned to point along axis and moved to at."""
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    y = np.array([0, 1.0, 0])
    v = np.cross(y, axis)
    s, c = np.linalg.norm(v), float(np.dot(y, axis))
    if s < 1e-9:
        R = np.eye(3) if c > 0 else np.diag([1, -1, -1.0])
    else:
        k = v / s
        K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
        R = np.eye(3) + s * K + (1 - c) * K @ K
    return pts @ R.T + np.asarray(at, float)


def az(deg, r, y):
    a = math.radians(deg)
    return np.array([r * math.sin(a), y, r * math.cos(a)])


# ---------------------------------------------------------------- ribbons and tails (skinned)
def ribbon_tex(kind):
    """16 across x 64 along. 'wisp': the purple tail, pale edges, streaks; 'robe': darker violet, ragged pale hem."""
    W, H = 16, 64
    if kind == 'robe':
        cols = [hexc(c) for c in ('0e062d', '241244', '3b1f5b', '512c73', '695a97', '8b79b2', 'ac98cd')]
    else:
        cols = [hexc(c) for c in ('162a59', '261c61', '483b7c', '695a97', '8b79b2', 'ac98cd', 'd2c6f0')]
    img = np.zeros((H, W, 3))
    for j in range(H):
        s = j / (H - 1)
        for i in range(W):
            a = i / (W - 1)
            edge = abs(a - 0.5) * 2
            lvl = 2.6 + 2.0 * edge ** 2 - 1.2 * s + 0.8 * math.sin(j * 0.55 + i * 1.3) * (0.4 + edge)
            if kind == 'robe':
                lvl += 1.6 * max(0, s - 0.8) / 0.2
            img[j, i] = cols[int(np.clip(round(lvl), 0, len(cols) - 1))]
    return Image.fromarray(np.dstack([img, np.full((H, W), 255.0)]).astype(np.uint8), 'RGBA')


def catmull(pts, per=8):
    P = [pts[0]] + list(pts) + [pts[-1]]
    out = []
    for i in range(1, len(P) - 2):
        for k in range(per):
            u = k / per
            p0, p1, p2, p3 = (np.asarray(P[j], float) for j in (i - 1, i, i + 1, i + 2))
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3))
    out.append(np.asarray(pts[-1], float))
    return np.array(out)


def skinned_strip(name, mat, ctrl, width, thick, twist, segs, parent, chain_name, lobes=0, flat_tip=True,
                  round_bend=False):
    """A flat ribbon (or a lobed tube if lobes) along the control points, skinned on its own chain of joints
    under parent. width(s), thick(s): half sizes. round_bend: blend three joints (a quadratic B-spline), so a long
    chain bends as one curve. Returns (Node with skin, joints)."""
    path = catmull(ctrl)
    n = len(path)
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    L /= L[-1]
    js = np.linspace(0, 1, segs + 1)[:-1]
    jpos = [path[int(np.argmin(np.abs(L - s)))] for s in js]
    sides = 10
    rings = []
    for i in range(n):
        s = L[i]
        t = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        side = np.cross(t, [0, 0, 1.0])
        if np.linalg.norm(side) < 1e-6:
            side = np.cross(t, [1.0, 0, 0])
        side /= np.linalg.norm(side)
        up = np.cross(side, t)
        tw = twist * math.tau * s
        sd = math.cos(tw) * side + math.sin(tw) * up
        ud = -math.sin(tw) * side + math.cos(tw) * up
        w, th = width(s), thick(s)
        rg = []
        for k in range(sides):
            a = k / sides * math.tau
            if lobes:
                rr = 1.0 + 0.18 * math.cos(lobes * a)
                rg.append(path[i] + w * rr * math.cos(a) * sd + th * rr * math.sin(a) * ud)
            else:
                rg.append(path[i] + w * math.cos(a) * sd + th * math.sin(a) * ud)
        rings.append(rg)
    mesh = Mesh(name + 'Mesh', outline=OUTLINE * 0.8)
    P, J, W = [], [], []

    def wts(s):
        if round_bend:
            x = s * segs
            k = min(segs - 1, int(x))
            u = x - k - 0.5
            return ([max(k - 1, 0), k, min(k + 1, segs - 1), 0],
                    [0.5 * (0.5 - u) ** 2, 0.75 - u * u, 0.5 * (0.5 + u) ** 2, 0])
        k = int(np.clip(np.searchsorted(js, s) - 1, 0, len(js) - 1))
        if k == len(js) - 1:
            return [k, 0, 0, 0], [1.0, 0, 0, 0]
        f = (s - js[k]) / (js[k + 1] - js[k])
        f = f * f * (3 - 2 * f)
        return [k, k + 1, 0, 0], [1 - f, f, 0, 0]

    def put(a, b, c, ua, ub, uc, sa, sb, sc):
        mesh.tri(mat, a, b, c, ua, ub, uc)
        for p, s in ((a, sa), (b, sb), (c, sc)):
            P.append(p)
            j, w = wts(s)
            J.append(j)
            W.append(w)

    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            u0, u1 = abs(math.cos(k / sides * math.tau)), abs(math.cos(k2 / sides * math.tau))
            u0, u1 = 0.5 + 0.5 * math.cos(k / sides * math.tau), 0.5 + 0.5 * math.cos(k2 / sides * math.tau)
            a, b, c, d = rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]
            put(a, c, b, (u0, L[i]), (u1, L[i + 1]), (u1, L[i]), L[i], L[i + 1], L[i])
            put(a, d, c, (u0, L[i]), (u0, L[i + 1]), (u1, L[i + 1]), L[i], L[i + 1], L[i + 1])
    tip = path[-1] + (path[-1] - path[-2]) * 1.2
    for k in range(sides):
        a, b = rings[-1][k], rings[-1][(k + 1) % sides]
        put(a, tip, b, (0.5, 1), (0.5, 1), (0.5, 1), 1, 1, 1)
    top = path[0] + (path[0] - path[1]) * 0.5
    for k in range(sides):
        a, b = rings[0][k], rings[0][(k + 1) % sides]
        put(a, b, top, (0.5, 0), (0.5, 0), (0.5, 0), 0, 0, 0)
    P = np.array(P)
    Jn, Wn = np.array(J, int), np.array(W, float)
    tree = cKDTree(P)

    def bind(pos):
        _, ix = tree.query(pos)
        return Jn[ix], Wn[ix]
    mesh.binder = bind
    joints = []
    par, prev = parent, np.asarray(parent_world(parent), float)
    for k in range(segs):
        j = par.add(Node('%s_%d' % (chain_name, k), t=tuple(jpos[k] - prev)))
        j.world = jpos[k]
        joints.append(j)
        par, prev = j, jpos[k]
    return Node(name, mesh, skin=joints), joints


def parent_world(node):
    return getattr(node, 'world', np.zeros(3))


def merge(*ds):
    o = {}
    for d in ds:
        for k, v in d.items():
            o.setdefault(k, {}).update(v)
    return o


def qaxis(axis, deg):
    axis = np.asarray(axis, float)
    nrm = np.linalg.norm(axis)
    if nrm < 1e-9 or abs(deg) < 1e-9:
        return np.array([0.0, 0.0, 0.0, 1.0])
    axis = axis / nrm
    h = math.radians(deg) / 2
    return np.array([*(axis * math.sin(h)), math.cos(h)])


def qmul(a, b):
    x1, y1, z1, w1 = a
    x2, y2, z2, w2 = b
    return np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                     w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])


def chain_sway(prefix, segs, t, period, amp, phase=0.0, lean=0.0):
    o = {}
    for k in range(segs):
        d = k / max(segs - 1, 1)
        w = math.tau * t / period - 0.9 * k + phase
        side = amp * (4 + 9 * d) * (math.sin(w) + 0.3 * math.sin(2 * w + 0.7 + phase))
        fb = amp * (3 + 5 * d) * math.sin(w + 1.4) + lean
        o['%s_%d' % (prefix, k)] = {'Q': qmul(qaxis((0, 0, 1), side), qaxis((1, 0, 0), fb))}
    return o


class Kit:
    def __init__(self):
        img, glow = pal_textures()
        self.gem = Material('wisp_gem', tex=img, rough=0.45, emissive=(1.0, 1.0, 1.0))
        self.gem.emissive_img = glow
        self.wisp = Material('wisp_tail', tex=ribbon_tex('wisp'), emissive=(0.08, 0.06, 0.14))
        self.robe = Material('wisp_robe', tex=ribbon_tex('robe'), emissive=(0.05, 0.03, 0.09))


def part(parent, name, at, build, outline=OUTLINE, r=(0, 0, 0)):
    """A rigid piece: its mesh is built in world space around `at` and stored relative to it."""
    m = Mesh(name + 'Mesh', outline=outline)
    build(m, np.asarray(at, float))
    nd = Node(name, m, t=tuple(np.asarray(at, float) - parent_world(parent)), r=r)
    nd.world = np.asarray(at, float)
    parent.add(nd)
    return nd


def group(parent, name, at, r=(0, 0, 0)):
    nd = Node(name, t=tuple(np.asarray(at, float) - parent_world(parent)), r=r)
    nd.world = np.asarray(at, float)
    parent.add(nd)
    return nd


# ================================================================ A: reliquary eye
def concept_a():
    K = Kit()
    C = np.array([0, CORE_Y, 0])
    root = Node('CrystalWisp')
    body = group(root, 'Body', C)

    # the core: a bevelled pink orb with an eye: a pale iris disc and a dark slit pupil, turned as one (Eye)
    def core(m, at):
        pts = [az(a + 18 * (i % 2), 0.13 * math.sin(p), 0.13 * math.cos(p)) for i, p in enumerate(np.linspace(0.45, 2.7, 4))
               for a in range(0, 360, 60)]
        pts += [(0, 0.15, 0), (0, -0.15, 0)]
        gem(m, K.gem, np.array(pts) + C, ramp=['g1', 'g2', 'g3'], at=at, bevel=0.3, rim_up=1)
    part(body, 'Core', C, core, outline=0.0)
    eye = group(body, 'Eye', C)

    def iris(m, at):
        pts = [C + np.array([0.1 * math.sin(a), 0.1 * math.cos(a), 0.095]) for a in np.linspace(0, math.tau, 9)[:-1]]
        pts += [C + np.array([0.075 * math.sin(a), 0.075 * math.cos(a), 0.125]) for a in np.linspace(0, math.tau, 9)[:-1]]
        gem(m, K.gem, pts, ramp=['g2', 'g3', 'g3'], at=at, bevel=0.35)
    part(eye, 'Iris', C, iris, outline=0.0)

    def pupil(m, at):
        pts = np.array([(0, 0.085, 0.127), (0, -0.085, 0.127), (0.03, 0, 0.127), (-0.03, 0, 0.127),
                        (0, 0.06, 0.142), (0, -0.06, 0.142), (0.012, 0, 0.145), (-0.012, 0, 0.145)]) + C
        gem(m, K.gem, pts, ramp=['v0', 'v1'], at=at, bevel=0.2)
    part(eye, 'Pupil', C, pupil, outline=0.0)

    # the crown: three spires in a cluster, the middle one tall, leaning out a little
    crown = group(body, 'Crown', C + np.array([0, 0.2, 0]))
    for i, (lean_az, lean, L, r) in enumerate([(0, 0, 0.42, 0.11), (-120, 22, 0.28, 0.08), (120, 22, 0.3, 0.085),
                                               (180, 30, 0.2, 0.06)]):
        axis = np.array([0, 1.0, 0]) if lean == 0 else az(lean_az, math.sin(math.radians(lean)), math.cos(math.radians(lean)))
        base = C + np.array([0, 0.17, 0]) + az(lean_az, 0.07 if lean else 0, 0)

        def spire(m, at, axis=axis, base=base, L=L, r=r, i=i):
            gem(m, K.gem, orient(prism(L, r, n=6, tip=0.38, rr=0.3 * i, base_tip=0.15), axis, base), at=at, seed=i,
                glow_from=C)
        part(crown, 'Spire%d' % i, base, spire)

    # the cage: four shoulder clusters, each a main shard pointing out and a smaller one beside it
    for i, a in enumerate([-50, 50, 130, -130]):
        out = az(a, 1.0, 0.0)
        base = C + az(a, 0.19, -0.04)

        def shoulder(m, at, a=a, out=out, base=base, i=i):
            main = orient(prism(0.27, 0.08, n=5, tip=0.35, rr=0.4, base_tip=0.2),
                          out + np.array([0, 0.15, 0]), base)
            gem(m, K.gem, main, at=at, seed=10 + i, glow_from=C)
            side = orient(prism(0.16, 0.05, n=5, tip=0.4, rr=1.1),
                          out * 0.8 + np.array([0, -0.6, 0]) + az(a + 90, 0.3 * (1 if i % 2 else -1), 0),
                          base + np.array([0, -0.06, 0]))
            gem(m, K.gem, side, at=at, seed=20 + i, glow_from=C)
        part(body, 'Plate%d' % i, base, shoulder)

    def keel(m, at):
        pts = [C + az(a, 0.12, -0.12) for a in range(0, 360, 72)] + [C + az(a + 36, 0.08, -0.25) for a in range(0, 360, 72)]
        pts += [C + np.array([0, -0.36, 0])]
        gem(m, K.gem, pts, at=at, seed=30, glow_from=C)
    part(body, 'Keel', C + np.array([0, -0.22, 0]), keel)

    # the gyroscope: two rings of linked crystal segments, tilted, the side shards riding on them
    def ring_mesh(m, at, R, segs, w, seed, ramp, studs=()):
        """One unbroken bevelled band (Drayton, Dec 20 2026: the first ring, gem segments with a spike every third,
        looked janky). Its cross-section is an octagon; every face keeps one colour all the way round, the inner one
        glowing toward the core, so the band looks the same at any turn. The spin shows on what rides it: the shards
        and a few flush pink studs (`studs`, degrees round the ring)."""
        prof = [(1.0, -0.45, 's3'), (1.0, 0.45, 's5'), (0.55, 1.0, 's6'), (-0.55, 1.0, 's4'),
                (-1.0, 0.45, 'g1'), (-1.0, -0.45, 's2'), (-0.55, -1.0, 's1'), (0.55, -1.0, 's2')]
        n = len(prof)

        def ptat(a, j):
            dr, dy = prof[j % n][0] * w, prof[j % n][1] * w
            return np.array([(R + dr) * math.sin(a), dy, (R + dr) * math.cos(a)])   # relative to `at`, as gem() stores
        for k in range(segs):
            a0, a1 = k / segs * math.tau, (k + 1) / segs * math.tau
            mid = np.array([R * math.sin((a0 + a1) / 2), 0, R * math.cos((a0 + a1) / 2)])
            for j in range(n):
                col = uv(prof[j][2])
                p00, p01 = ptat(a0, j), ptat(a0, j + 1)
                p10, p11 = ptat(a1, j), ptat(a1, j + 1)
                _tri_out(m, K.gem, p00, p10, p11, col, mid)
                _tri_out(m, K.gem, p00, p11, p01, col, mid)
        for d in studs:
            a = math.radians(d)
            out = np.array([math.sin(a), 0, math.cos(a)])
            tng = np.array([math.cos(a), 0, -math.sin(a)])
            c = at + out * (R + w * 0.95)
            s_ = w * 0.85
            pts = [c + out * s_ * 0.9, c - out * s_ * 0.4, c + tng * s_ * 1.3, c - tng * s_ * 1.3,
                   c + np.array([0, s_, 0]), c - np.array([0, s_, 0])]
            gem(m, K.gem, pts, ramp=PINK, at=at, bevel=0.3, seed=seed + int(d))
    rings = []
    for i, (R, tilt, roll) in enumerate([(0.56, 64, 18), (0.47, -60, -24)]):
        g = group(body, 'Gyro%d' % i, C, r=(tilt, 0, roll))
        spin = group(g, 'Spin%d' % i, C)
        mm = Mesh('Ring%dMesh' % i, outline=OUTLINE)
        ring_mesh(mm, C, R, 72 if i == 0 else 64, 0.019, 50 + 20 * i, SLATE,
                  studs=(0, 180) if i == 0 else (30, 150))
        nd = Node('Ring%d' % i, mm)
        nd.world = C
        spin.add(nd)
        # pink shards set on the rings (the sprite's side shards): Shard0 and Shard2 on the outer ring, opposite each
        # other, Shard1 on the inner one. The game fires them (Shard volley) and grows them back.
        for k, side in ([(0, 1), (2, -1)] if i == 0 else [(1, -1)]):
            sp = C + np.array([R * side, 0, 0])

            def rider(m, at, k=k, side=side):
                gem(m, K.gem, orient(shard(0.32, 0.09, rr=k), [-0.3 * side, 1, 0.2], at), ramp=PINK, at=at,
                    seed=60 + k)
            part(spin, 'Shard%d' % k, sp, rider)
        rings.append(g)

    # the tail: three twisted ribbons braided round each other
    for i in range(3):
        ph = i * math.tau / 3
        ctrl = []
        for k, s in enumerate(np.linspace(0, 1, 7)):
            y = CORE_Y - 0.3 - 0.95 * s
            rr = 0.09 * (1 - s) + 0.02
            ang = ph + 3.0 * s
            sway = 0.1 * math.sin(2.6 * s * math.pi) - 0.04
            ctrl.append(np.array([sway + rr * math.cos(ang), y, -0.12 * s * s + rr * math.sin(ang)]))
        node, _ = skinned_strip('Tail%d' % i, K.wisp, ctrl, lambda s: 0.075 * (1 - s) ** 0.7 + 0.01,
                                lambda s: 0.018 * (1 - s) + 0.006, 0.8, 5, body, 'T%d' % i)
        root.add(node)

    def float_(t):
        L = 4.0
        u = t / L
        bob = 0.05 * math.sin(math.tau * 2 * u)
        o = {'Body': {'t': (0, bob, 0), 'r': (2.5 * math.sin(math.tau * u), 0, 3 * math.sin(math.tau * 2 * u + 0.5))},
             'Spin0': {'r': (0, 360 * u, 0)}, 'Spin1': {'r': (0, -360 * u, 0)},
             'Eye': {'r': (4 * math.sin(math.tau * 2 * u), 8 * math.sin(math.tau * u), 0)},
             'Crown': {'t': (0, 0.015 * math.sin(math.tau * 2 * u + 1), 0)}}
        for i in range(4):
            o['Plate%d' % i] = {'t': tuple(az([-50, 50, 130, -130][i], 0.02 * (1 + math.sin(math.tau * 2 * u + i)), 0))}
        tails = {}
        for i in range(3):
            tails.update(chain_sway('T%d' % i, 5, t, L / 2.5, 1.0, phase=i * 0.8))
        return merge(o, tails)
    return root, [Anim('float', 4.0, float_, fps=30)]


# ================================================================ B: geode bloom
def concept_b():
    K = Kit()
    C = np.array([0, CORE_Y + 0.02, 0])
    root = Node('CrystalWisp')
    body = group(root, 'Body', C)

    # core: a cluster of three pink crystals pointing out of one heart
    def core(m, at):
        for i, (axis, L, r) in enumerate([((0, 1, 0.15), 0.4, 0.1), ((-0.8, 0.5, 0.4), 0.3, 0.08),
                                          ((0.8, 0.45, 0.35), 0.31, 0.08), ((0.1, -1, 0.3), 0.22, 0.07),
                                          ((0.2, 0.3, 1.0), 0.26, 0.07)]):
            gem(m, K.gem, orient(prism(L, r, n=6, tip=0.35, base_tip=0.3, rr=i), axis, C + np.array([0, -0.02, 0])),
                ramp=['g1', 'g2', 'g3', 'g4'], at=at, seed=i, bevel=0.3)
    part(body, 'Core', C, core, outline=0.0)

    # five petals: thick curved shells of geode, rough rock outside, banded at the broken edges, druze inside
    NP = 5
    for i in range(NP):
        a = i * 360 / NP + 36

        def petal(m, at, a=a, i=i):
            # the shell as a few convex chunks so it can curve round the core
            out = az(a, 1, 0)
            for k, (y0, y1, r0, r1) in enumerate([(-0.26, -0.08, 0.16, 0.27), (-0.08, 0.1, 0.27, 0.3),
                                                  (0.1, 0.26, 0.29, 0.2), (0.26, 0.42, 0.2, 0.04)]):
                w0, w1 = 16 - 2 * k, 14 - 3 * k
                pts = []
                for (y, r, w) in ((y0, r0, w0), (y1, r1, w1)):
                    for da in (-w, w, 0):
                        pts.append(C + az(a + da, r + (0.03 if da == 0 else 0), y))
                        pts.append(C + az(a + da, r + 0.07 + (0.03 if da == 0 else 0), y))

                def face(c, n, a=a):
                    # inside faces (toward the core) are druze; the outside rough rock; the rest the banded break
                    to = C - (c + 0)
                    if np.dot(n, to) > 0.3 * np.linalg.norm(to):
                        return None
                    if np.dot(n, az(a, 1, 0)) > 0.55:
                        return ['r1', 'r2', 'r3', 's3']
                    return ['b2', 'b1', 'b0', 'b3']
                gem(m, K.gem, pts, at=at, bevel=0.18, seed=i * 7 + k, glow_from=C, glow_ramp=('a0', 'a1', 'a2'),
                    face_override=face)
            # druze: small amethyst points on the inside, pointing at the core
            rng = np.random.default_rng(10 + i)
            for k in range(7):
                y = rng.uniform(-0.2, 0.3)
                da = rng.uniform(-18, 18)
                rr = 0.24 if -0.08 < y < 0.12 else 0.2
                base = C + az(a + da, rr, y)
                gem(m, K.gem, orient(prism(rng.uniform(0.05, 0.09), rng.uniform(0.018, 0.03), n=4, tip=0.5),
                                     (C - base) + np.array([0, rng.uniform(-0.05, 0.1), 0]), base),
                    ramp=['a1', 'a2', 'a3'], at=at, bevel=0.2, seed=k)
        part(body, 'Plate%d' % i, C + az(a, 0.18, -0.27), petal, r=(0, 0, 0))
        body.children[-1].r = qaxis(np.cross([0, 1, 0], az(a, 1, 0)), 24)

    # a crown of small amethyst points where the petal tips nearly meet
    def tipcap(m, at):
        for k in range(4):
            base = C + az(k * 90 + 20, 0.05, 0.36)
            gem(m, K.gem, orient(prism(0.12, 0.03, n=5, tip=0.45), az(k * 90 + 20, 0.4, 1), base), ramp=AMETH, at=at,
                seed=k)
    part(body, 'Crown', C + np.array([0, 0.36, 0]), tipcap)

    # two amethyst clusters orbiting (the sprite's side shards)
    orbit = group(body, 'Orbit', C)
    for i, (side, h) in enumerate([(-1, 0.08), (1, -0.02)]):
        at_ = C + np.array([side * 0.62, h, 0])

        def cluster(m, at, side=side, i=i):
            for k, (d, L, r) in enumerate([((0, 1, 0), 0.26, 0.06), ((side * 0.7, 0.6, 0.3), 0.17, 0.045),
                                           ((-side * 0.5, 0.5, -0.4), 0.14, 0.04), ((0.2, -1, 0.1), 0.13, 0.04)]):
                gem(m, K.gem, orient(prism(L, r, n=6, tip=0.4, rr=k + i, base_tip=0.2), d, at), ramp=PINK, at=at, seed=k)
        part(orbit, 'Shard%d' % i, at_, cluster)

    # the tail: a hanging chain of small crystals, a ribbon of wisp spiralling down round it
    hang = []
    prev = body
    for k in range(4):
        p = C + np.array([0.02 * math.sin(k * 1.7), -0.3 - 0.16 * k, -0.02 * k])

        def bead(m, at, k=k):
            gem(m, K.gem, orient(prism(0.13 - 0.02 * k, 0.045 - 0.006 * k, n=5, tip=0.4, base_tip=0.4, rr=k),
                                 (0.1 * math.sin(k), -1, 0), at), ramp=AMETH, at=at, seed=k)
        nd = part(prev, 'Drop%d' % k, p, bead)
        prev = nd
    for i in range(2):
        ph = i * math.pi
        ctrl = []
        for s in np.linspace(0, 1, 7):
            ang = ph + 4.0 * s
            rr = 0.11 * (1 - 0.5 * s)
            ctrl.append(np.array([rr * math.cos(ang) + 0.06 * math.sin(3 * s), CORE_Y - 0.28 - 1.0 * s,
                                  rr * math.sin(ang) - 0.1 * s * s]))
        node, _ = skinned_strip('Tail%d' % i, K.wisp, ctrl, lambda s: 0.06 * (1 - s) ** 0.6 + 0.01,
                                lambda s: 0.014 * (1 - s) + 0.005, 0.6, 5, body, 'T%d' % i)
        root.add(node)

    def float_(t):
        L = 4.0
        u = t / L
        bob = 0.05 * math.sin(math.tau * 2 * u)
        breathe = 0.5 + 0.5 * math.sin(math.tau * 2 * u)
        o = {'Body': {'t': (0, bob, 0), 'r': (2.5 * math.sin(math.tau * u), 0, 3 * math.sin(math.tau * 2 * u + 0.5))},
             'Orbit': {'r': (0, 360 * u, 0)},
             'Core': {'r': (0, 90 * u, 0), 's': (1 + 0.05 * breathe,) * 3}}
        for i in range(NP):
            a = i * 360 / NP + 36
            out = az(a, 1, 0)
            o['Plate%d' % i] = {'Q': qaxis(np.cross([0, 1, 0], out), (24 + 8 * breathe)),
                                't': tuple(out * 0.02 * breathe)}
        for k in range(4):
            o['Drop%d' % k] = {'r': (4 * math.sin(math.tau * u * 2 - k), 0, 6 * math.sin(math.tau * u * 2 - 0.8 * k))}
        tails = {}
        for i in range(2):
            tails.update(chain_sway('T%d' % i, 5, t, L / 2.5, 1.0, phase=i * 1.2))
        return merge(o, tails)
    return root, [Anim('float', 4.0, float_, fps=30)]


# ================================================================ C: shard wraith
def concept_c():
    K = Kit()
    C = np.array([0, CORE_Y, 0])
    root = Node('CrystalWisp')
    body = group(root, 'Body', C)
    HOOD_C = C + np.array([0, 0.12, -0.02])

    # the hood: overlapping plates on a dome round the head, open at the front
    hood = group(body, 'Crown', HOOD_C)
    plates = []
    for a in (90, 130, 170, 210, 250, 270):
        plates.append((a, 0.55))
    for a in (60, 95, 130, 165, 195, 230, 265, 300):
        plates.append((a, 1.15))
    for a in (-25, 0, 25):
        plates.append((a, 0.62))          # the brim over the face
    for a in (60, 300):
        plates.append((a, 0.6))
    for i, (a, el) in enumerate(plates):
        ar = math.radians(a)
        n = np.array([math.sin(el) * math.sin(ar), math.cos(el), math.sin(el) * math.cos(ar)])
        mer = np.array([math.cos(el) * math.sin(ar), -math.sin(el), math.cos(el) * math.cos(ar)])
        p = HOOD_C + n * 0.25

        def plate(m, at, n=n, mer=mer, p=p, i=i, el=el):
            side = np.cross(n, mer)
            L, W, T = (0.3, 0.15, 0.045) if el > 1 else (0.24, 0.15, 0.045)
            c = p + mer * 0.06
            pts = [c - mer * L * 0.5 + side * W * 0.5, c - mer * L * 0.5 - side * W * 0.5,
                   c + mer * L * 0.5 + side * W * 0.15, c + mer * L * 0.5 - side * W * 0.15, c + mer * L * 0.62,
                   c + side * W * 0.55, c - side * W * 0.55,
                   c + n * T + side * W * 0.25, c + n * T - side * W * 0.25, c + n * T * 0.8 + mer * L * 0.3,
                   c - n * T * 0.6 + mer * L * 0.2, c - n * T * 0.6 - mer * L * 0.3]
            gem(m, K.gem, pts, at=at, seed=i, glow_from=C)
        part(hood, 'Plate%d' % i, p, plate)
    # crown spikes rising out of the hood
    for i, (a, lean, L) in enumerate([(0, 0, 0.36), (-40, 25, 0.24), (40, 25, 0.24), (-100, 40, 0.16), (100, 40, 0.16)]):
        axis = np.array([0, 1.0, 0]) if lean == 0 else az(a, math.sin(math.radians(lean)), math.cos(math.radians(lean)))
        base = HOOD_C + az(a, 0.1 if lean else 0, 0.24)

        def spike(m, at, axis=axis, base=base, L=L, i=i):
            gem(m, K.gem, orient(prism(L, 0.05 + 0.1 * L, n=5, tip=0.45, rr=i, base_tip=0.15), axis, base), at=at, seed=40 + i)
        part(hood, 'Spike%d' % i, base, spike)
    # the face: the dark inside of the hood, two eye glints over the pink diamond core
    def shadow(m, at):
        pts = [HOOD_C + np.array([0.15 * math.sin(a), 0.02 + 0.17 * math.cos(a), 0.1 + dz])
               for a in np.linspace(0, math.tau, 11)[:-1] for dz in (0.0, -0.04)]
        gem(m, K.gem, pts, ramp=['v0', 'v1', 'v1'], at=at, bevel=0.1, seed=3)
    part(body, 'Shade', HOOD_C, shadow, outline=0.0)
    eye = group(body, 'Eye', HOOD_C)
    for i, side in enumerate((-1, 1)):
        ep = HOOD_C + np.array([side * 0.075, 0.07, 0.205])

        def glint(m, at, side=side):
            pts = at + 1.6 * np.array([(0, 0.035, 0), (0, -0.02, 0), (side * 0.045, 0.012, 0), (-side * 0.02, 0.012, 0),
                                       (0, 0.008, 0.02)])
            gem(m, K.gem, pts, ramp=['g2', 'g3'], at=at, bevel=0.2)
        part(eye, 'Glint%d' % i, ep, glint, outline=0.0)

    def core(m, at):
        pts = [at + np.array([0, 0.12, 0]), at + np.array([0, -0.15, 0])] + \
              [at + az(a, 0.085, 0) for a in range(0, 360, 60)]
        gem(m, K.gem, pts, ramp=['g1', 'g2', 'g3'], at=at, bevel=0.3)
    part(body, 'Core', C + np.array([0, -0.1, 0.12]), core, outline=0.0)
    # shoulder pauldrons
    for i, side in enumerate((-1, 1)):
        p = C + np.array([side * 0.27, -0.06, 0.0])

        def pauldron(m, at, side=side, i=i):
            pts = [at + np.array([side * dx, dy, dz]) for dx, dy, dz in
                   [(-0.08, 0.08, 0.1), (-0.08, 0.08, -0.12), (0.12, 0.02, 0.1), (0.12, 0.02, -0.12),
                    (0.06, -0.12, 0.08), (0.06, -0.12, -0.1), (0.2, -0.06, 0), (-0.05, -0.08, 0)]]
            gem(m, K.gem, pts, at=at, seed=60 + i, glow_from=C)
        part(body, 'Pauldron%d' % i, p, pauldron)

    # hands: a small palm crystal and four long pink finger shards splayed, floating at the sides
    for i, side in enumerate((-1, 1)):
        hp = C + np.array([side * 0.5, -0.12 + 0.08 * i, 0.18])
        hand = group(body, 'Hand%d' % i, hp)

        def palm(m, at, side=side):
            pts = [at + 1.4 * np.array(v) for v in [(0, 0.06, 0), (0, -0.07, 0), (side * 0.05, 0, 0.03), (-side * 0.04, 0, 0.03),
                                                   (0, 0, -0.04), (side * 0.03, 0.03, 0.05)]]
            gem(m, K.gem, pts, ramp=SLATE, at=at, seed=70)
        part(hand, 'Palm%d' % i, hp, palm)
        for f in range(4):
            fa = math.radians(-50 + 30 * f)
            d = np.array([side * math.cos(fa) * 0.5, math.sin(fa) * 0.9 - 0.1, 0.6])
            base = hp + d / np.linalg.norm(d) * 0.06

            def finger(m, at, d=d, base=base, f=f):
                L = 0.32 if f in (1, 2) else 0.25
                gem(m, K.gem, orient(shard(L, 0.042, n=4, rr=f, top=0.75, waist=0.0), d, base), ramp=PINK, at=at, seed=f)
            part(hand, 'Finger%d_%d' % (i, f), base, finger)

    # the robe: five ragged ribbons from under the hood, gathering into a twisted tail
    for i in range(5):
        a = -100 + i * 50
        start = C + az(a, 0.2, -0.18)
        ctrl = [start]
        for s in np.linspace(0.2, 1, 5):
            gather = s ** 0.7
            p = C + az(a, 0.2 * (1 - gather) + 0.03, -0.18 - 0.95 * s)
            p += np.array([0.12 * math.sin(2.4 * s * math.pi) * gather - 0.03, 0, -0.14 * s * s])
            ctrl.append(p)
        L = 1.0 - 0.12 * abs(i - 2)
        ctrl = [ctrl[0] + (c - ctrl[0]) * L for c in ctrl]
        node, _ = skinned_strip('Robe%d' % i, K.robe, ctrl, lambda s: 0.085 * (1 - s) ** 0.6 + 0.012,
                                lambda s: 0.012, 0.35 + 0.1 * (i % 2), 5, body, 'T%d' % i)
        root.add(node)

    def float_(t):
        L = 4.0
        u = t / L
        bob = 0.05 * math.sin(math.tau * 2 * u)
        o = {'Body': {'t': (0, bob, 0), 'r': (2 * math.sin(math.tau * u), 0, 2.5 * math.sin(math.tau * 2 * u + 0.5))},
             'Crown': {'r': (3 * math.sin(math.tau * u + 1), 6 * math.sin(math.tau * u), 0)},
             'Hand0': {'t': (0, 0.04 * math.sin(math.tau * 2 * u + 1), 0.02 * math.sin(math.tau * u)),
                       'r': (8 * math.sin(math.tau * 2 * u), 0, -10 * math.sin(math.tau * 2 * u + 1))},
             'Hand1': {'t': (0, 0.04 * math.sin(math.tau * 2 * u + 2.5), 0.02 * math.sin(math.tau * u + 1)),
                       'r': (8 * math.sin(math.tau * 2 * u + 1.5), 0, 10 * math.sin(math.tau * 2 * u + 2.5))},
             'Core': {'s': (1 + 0.06 * math.sin(math.tau * 4 * u),) * 3}}
        tails = {}
        for i in range(5):
            tails.update(chain_sway('T%d' % i, 5, t, L / 2.5, 0.8, phase=i * 0.7))
        return merge(o, tails)
    return root, [Anim('float', 4.0, float_, fps=30)]


def main():
    out = sys.argv[1]
    which = sys.argv[2:] or ['a', 'b', 'c']
    os.makedirs(out, exist_ok=True)
    for w in which:
        root, anims = {'a': concept_a, 'b': concept_b, 'c': concept_c}[w]()
        p = os.path.join(out, 'crystal_wisp_%s.glb' % w)
        write_glb(p, root, anims)
        print('wrote', p)


if __name__ == '__main__':
    main()
