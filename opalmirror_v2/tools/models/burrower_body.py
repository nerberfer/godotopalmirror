"""The Dune Burrower's body, mouth and hooks (burrower_rig.py has the skeleton and the clips).

Same design as before (Drayton, Dec 21 2026: "i like the design now over the original art design"), but its surface is
real: the old one was a smooth tube with the concept drawing projected on one side. Every segment is an armoured ring
whose thick rear edge overlaps the next one, split into plates with a keel along the back, folded flesh along the belly,
and two rows of hooked legs a side, as in the concept. One function, `relief`, both raises the skin and shades its
texture, so the painted detail always sits on a shape.

The mouth: a pleated lip, a ribbed throat with real depth, and three rows of thick curved fangs. Few and big, because the
old rings of 39 thin triangles broke up into flicker a few metres away.
"""
import math

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

from glb_kit import Material, Mesh, hexc

TAU = math.tau
SIDES = 30
TEXELS = 72                     # a metre, on the body
RINGS = (0.0, 0.05, 0.12, 0.28, 0.46, 0.64, 0.82, 0.95)         # where each segment has a ring of points (0 = its rear edge)
KEEL = (0.0, 38.0, 76.0)        # degrees from the middle of the back: a row of plates centred on each, both sides

BACK = ['#120d0c', '#21181c', '#30262e', '#432e38', '#5e3238', '#803a30', '#a84a30', '#d06a38', '#e88c4e']
FLANK = ['#140b0a', '#2a1110', '#451714', '#641f18', '#842c1f', '#a44028', '#c25a36', '#dc824a']
BELLY = ['#180b0a', '#34120f', '#541a15', '#73271e', '#91392b', '#ab523d', '#c07054']
SPINE = ['#1a100c', '#38241a', '#5e4230', '#8a6a4c', '#b8976e', '#d8c096', '#ece0c0']
FANG = ['#170807', '#2c0d0b', '#4c1611', '#702018', '#963322', '#b9502e', '#d47a48']


def ramp(cols):
    return np.array([hexc(c) for c in cols])


def sstep(x, a, b):
    x = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


def noise(seed, shape, sigma):
    a = ndimage.gaussian_filter(np.random.default_rng(seed).random(shape), sigma, mode='wrap')
    return (a - a.mean()) / a.std()


class Segments:
    """The rings of the body: `edges` their rear edges along the worm (metres from the tail's tip)."""

    def __init__(s, length, seed=5):
        rng = np.random.default_rng(seed)
        e = [0.0]
        while e[-1] < length - 0.12:
            near = max(0.0, 1 - (length - e[-1]) / 1.0)                     # shorter toward the head
            e.append(e[-1] + (0.27 - 0.1 * near) * rng.uniform(0.88, 1.12))
        s.edges = np.array(e) * length / e[-1]
        s.n = len(e) - 1
        s.fat = rng.uniform(-0.008, 0.01, s.n)
        s.jag = noise(seed + 1, (s.n, 64), (0.4, 1.6))
        s.length = length

    def local(s, S):
        i = np.clip(np.searchsorted(s.edges, S, side='right') - 1, 0, s.n - 1)
        return i, (S - s.edges[i]) / (s.edges[i + 1] - s.edges[i])

    def relief(s, i, q, deg, fine=False):
        """Segment i, place q along it (0 rear edge .. 1), degrees from the middle of the back (-180..180) ->
        (height in metres, how far the skin slides back along the worm, crack 0..1, back 0..1, belly 0..1)."""
        a = np.abs(deg)
        back, belly = 1 - sstep(a, 78, 112), sstep(a, 112, 142)
        flank = 1 - back - belly
        lip = sstep(q, 0.0, 0.11)
        slope = lip * (1 - 0.72 * q)
        # plates: a groove between the rows, each plate humped, its rear edge scalloped and chipped
        row = np.abs(a[..., None] - np.array(KEEL)).argmin(-1)
        off = (a - np.array(KEEL)[row]) / 19.0                                # -1..1 across a plate
        groove = back * sstep(np.abs(off), 0.78, 1.0)
        hump = (1 - np.clip(np.abs(off), 0, 1) ** 2) * np.where(row == 0, 1.5, 1.0)
        jag = ndimage.map_coordinates(s.jag, [np.asarray(i, float), (deg % 360) / 360 * 64], order=1, mode='grid-wrap')
        fold = 0.5 + 0.5 * np.cos(TAU * (q * 3 + 0.12 * jag))                 # flesh gathers into small rolls
        h = (back * (0.060 * slope + 0.020 * hump * slope - 0.020 * groove * lip)
             + flank * (0.048 * slope + 0.010 * fold * lip)
             + belly * (0.026 * lip * np.sin(np.pi * np.clip(q * 0.9 + 0.1, 0, 1)) ** 0.6 + 0.012 * fold * lip))
        h = h + s.fat[i] * lip + 0.004 * jag
        slide = np.exp(-((q - 0.1) / 0.16) ** 2) * (back * (0.028 * hump + 0.012 * jag) + flank * (0.014 + 0.012 * jag))
        crack = np.maximum(np.clip(1 - q / 0.06, 0, 1), np.clip((q - 0.9) / 0.1, 0, 1) * 0.9)
        crack = np.maximum(crack, groove * 0.75)
        if fine:
            crack = np.maximum(crack, (1 - back) * np.clip(0.22 - fold, 0, 1) * 2.2)
        return h, slide, crack, back, belly


def paint(seg, look):
    """The body's texture: u round the worm (0.5 = the middle of the back), v along it from the tail."""
    w, h = int(round(TAU * 0.4 * TEXELS / 16) * 16), int(round(seg.length * TEXELS / 8) * 8)
    S = (np.arange(h) + 0.5) / h * seg.length
    deg = ((np.arange(w) + 0.5) / w - 0.5) * 360
    i, q = seg.local(S)
    I, D = np.meshgrid(i, deg, indexing='ij')
    Q = np.repeat(q[:, None], w, 1)
    H, _, crack, back, belly = seg.relief(I, Q, D, True)
    grain = noise(31, (h, w), (2.2, 0.5))                       # streaks along the body, as in the drawing
    blot = noise(32, (h, w), 5.0)
    pits = noise(33, (h, w), 0.9)
    edge = np.exp(-((Q - 0.13) / 0.075) ** 2)                   # the worn, sunlit rim of each ring
    val = 2.6 + 3.7 * edge * (0.75 + 0.35 * np.clip(grain, -1, 1.5)) - 1.6 * Q + 0.55 * grain + 0.45 * blot - 3.4 * crack
    val += 14.0 * (H - ndimage.gaussian_filter(H, (3, 4))) / 0.05 * 0.25
    val -= np.where((pits > 1.9) & (back > 0.5), 1.5, 0)
    out = np.zeros((h, w, 3), np.uint8)
    mix = 0.10 * noise(34, (h, w), 1.4)
    for cols, on, lift in ((look.get('flank', FLANK), np.ones((h, w), bool), 0.9), (look.get('back', BACK), back + mix > 0.5, 0.35),
                          (look.get('belly', BELLY), belly + mix > 0.5, 1.1)):
        c = ramp(cols)
        out[on] = c[np.clip(np.round(val + lift), 0, len(c) - 1).astype(int)][on]
    return Image.fromarray(out)


class Bound:
    """Remembers how far along the worm each point belongs, and turns that into joint weights."""

    def __init__(s, js):
        s.js, s.p, s.s = np.asarray(js), [], []

    def add(s, p, at):
        s.p.append(np.asarray(p, float).reshape(-1, 3)); s.s.append(np.broadcast_to(at, len(s.p[-1])).astype(float))

    def binder(s):
        tree, S = cKDTree(np.concatenate(s.p)), np.concatenate(s.s)

        def bind(pos):
            v = np.clip(S[tree.query(pos)[1]], s.js[0], s.js[-1])
            j = np.clip(np.searchsorted(s.js, v) - 1, 0, len(s.js) - 2)
            w = (v - s.js[j]) / (s.js[j + 1] - s.js[j])
            J, W = np.zeros((len(pos), 4), int), np.zeros((len(pos), 4))
            J[:, 0], J[:, 1], W[:, 0], W[:, 1] = j, j + 1, 1 - w, w
            return J, W
        return bind


def body(path, length, js, back_deg, outline, look={}):
    """The skin and its legs, along the first `length` metres of `path`; js: the joints' places along it;
    back_deg: which way round the path's frames the back is."""
    seg = Segments(length)
    mat = Material('burrower_body', paint(seg, look), rough=0.8)
    m = Mesh('Body', outline, smooth=True)
    b = Bound(js)
    deg = np.linspace(-180, 180, SIDES + 1)
    rows = [(i, q) for i in range(seg.n) for q in RINGS] + [(seg.n - 1, 1.0)]
    P, V = [], []

    def radius(S):
        return float(np.interp(S, path.s, path.radii))

    def out_dir(F, d):
        a = np.radians(back_deg + d)
        return np.cos(a) * F[:, 0] + np.sin(a) * F[:, 2]
    for i, q in rows:
        S = seg.edges[i] + q * (seg.edges[i + 1] - seg.edges[i])
        c, F = path.at(S)
        r = radius(S)
        h, slide, *_ = seg.relief(np.full(len(deg), i), np.full(len(deg), q), deg)
        k = r / 0.375
        ring = np.array([c + out_dir(F, d) * (r * 0.93 + hh * k) - F[:, 1] * sl * k for d, hh, sl in zip(deg, h, slide)])
        ring[-1] = ring[0]
        P.append(ring); V.append(S / length)
        b.add(ring, S)
    A, B = P[40], P[41]
    out = np.dot(np.cross(A[1] - A[0], B[1] - A[0]), A[0] - A[:-1].mean(0)) > 0          # which way round is outward
    for A, B, va, vb in zip(P, P[1:], V, V[1:]):
        for k in range(SIDES):
            u0, u1 = k / SIDES, (k + 1) / SIDES
            if out:
                m.quad(mat, A[k], A[k + 1], B[k + 1], B[k], (u0, va), (u1, va), (u1, vb), (u0, vb))
            else:
                m.quad(mat, A[k], B[k], B[k + 1], A[k + 1], (u0, va), (u0, vb), (u1, vb), (u1, va))
    tip = path.at(0.0)[0]
    for k in range(SIDES):
        m.tri(mat, tip, P[0][k + 1], P[0][k], (0.5, 0.001), (0.5, 0.001), (0.5, 0.001))
    b.add(tip, 0.0)
    m.binder = b.binder()

    # legs: a hooked pair on each side of the belly, a long one and a short one inside it
    legs, lb = Mesh('Legs', smooth=True), Bound(js)
    lm = fang_material('burrower_legs', 41)
    rng = np.random.default_rng(9)
    for i in range(seg.n - 1):
        S = seg.edges[i] + 0.45 * (seg.edges[i + 1] - seg.edges[i])
        c, F = path.at(S)
        r = radius(S)
        if r < 0.3:
            continue
        for d, ln, rr in ((124, 0.25, 0.036), (-124, 0.25, 0.036), (154, 0.14, 0.026), (-154, 0.14, 0.026)):
            ln *= rng.uniform(0.85, 1.15)
            n = out_dir(F, d + rng.uniform(-3, 3))
            t, inward = -F[:, 1], out_dir(F, 180) - n * np.dot(out_dir(F, 180), n)
            at = c + n * r * 0.93
            pts = [at - n * 0.03, at + n * ln * 0.45 + t * ln * 0.12, at + n * ln * 0.8 + t * ln * 0.42 + inward * ln * 0.15,
                   at + n * ln * 0.78 + t * ln * 0.85 + inward * ln * 0.45]
            was = len(legs._g(lm)[0])
            horn(legs, lm, smooth(pts, 2), [rr * x for x in (1.3, 1.0, 0.85, 0.7, 0.55, 0.35, 0.06)], 5)
            lb.add(np.array(legs.groups[lm][0][was:]), S)
    if look.get('spines'):
        spines(legs, lb, seg, path, radius, out_dir)
    legs.binder = lb.binder()
    return m, legs


def spines(m, b, seg, path, radius, out_dir):
    """A ragged crest of horn down the back, raked toward the tail: tallest over the shoulders, some snapped short."""
    mat = fang_material('burrower_spines', 43, SPINE)
    rng = np.random.default_rng(12)
    for i in range(1, seg.n - 1):
        S = seg.edges[i] + 0.3 * (seg.edges[i + 1] - seg.edges[i])
        c, F = path.at(S)
        r = radius(S)
        if r < 0.26:
            continue
        along = S / seg.length
        tall = 0.16 + 0.26 * math.exp(-((along - 0.8) / 0.16) ** 2) + 0.10 * math.exp(-((along - 0.45) / 0.2) ** 2)
        for d, k in ((0, 1.0), (38, 0.55), (-38, 0.55)) if i % 2 else ((0, 0.7),):
            ln = tall * k * rng.uniform(0.8, 1.2)
            n = out_dir(F, d + rng.uniform(-6, 6))
            t = -F[:, 1]
            at = c + n * r * 0.98
            pts = [at - n * 0.05, at + n * ln * 0.45 + t * ln * 0.1, at + n * ln * 0.85 + t * ln * 0.42, at + n * ln + t * ln * 0.95]
            rad = [0.075 * (0.6 + ln * 1.6) * x for x in (1.25, 1.0, 0.85, 0.68, 0.5, 0.28, 0.05)]
            if rng.random() < 0.2:                       # snapped off
                pts, rad = pts[:3], [0.075 * (0.6 + ln * 1.6) * x for x in (1.25, 1.05, 0.9, 0.75, 0.35)]
            was = len(m._g(mat)[0])
            horn(m, mat, smooth(pts, 2), rad, 6, 0.1)
            b.add(np.array(m.groups[mat][0][was:]), S)


def smooth(pts, n):
    from sandstone_enemies import _smooth
    return _smooth(pts, n)


def horn(m, mat, pts, radii, sides, ridge=0.0):
    """A curved spike along pts, its texture's v running from the root (0) to the point (1)."""
    pts = np.asarray(pts, float)
    t = np.gradient(pts, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]
    u = np.cross(t[0], [0.31, 0.2, 0.93]); u /= np.linalg.norm(u)
    rings, n = [], len(pts)
    for i in range(n):
        u = u - t[i] * np.dot(u, t[i]); u /= np.linalg.norm(u)
        w = np.cross(u, t[i])
        r = radii[i] * (1 + ridge * (i % 2) * (1 - i / n))
        rings.append([pts[i] + r * (math.cos(a) * u + math.sin(a) * w) for a in np.linspace(0, TAU, sides, endpoint=False)])
    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            v0, v1 = (i + 0.02) / (n - 1), min((i + 1) / (n - 1), 0.99)
            u0, u1 = k / sides, (k + 1) / sides
            A, B, C, D = rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]
            c = (pts[i] + pts[i + 1]) / 2
            if np.dot(np.cross(np.subtract(B, A), np.subtract(C, A)), np.mean([A, B, C, D], 0) - c) < 0:
                A, B, C, D, u0, u1 = B, A, D, C, u1, u0
            m.quad(mat, A, B, C, D, (u0, v0), (u1, v0), (u1, v1), (u0, v1))


def fang_material(name, seed, cols=FANG):
    """Horn: black at the root, rust red along it with streaks and growth rings, a pale worn ridge, the point dark and wet."""
    h, w = 40, 24
    v = (np.arange(h) + 0.5)[:, None] / h
    u = (np.arange(w) + 0.5)[None] / w
    val = 1.2 + 4.2 * np.sin(np.pi * np.clip(v * 1.05, 0, 1)) ** 0.8 * (0.62 + 0.38 * np.cos(TAU * u))
    val = val + 0.5 * noise(seed, (h, w), (2.0, 0.6)) - 0.9 * (np.sin(v * 42) > 0.75) * (v < 0.6)
    c = ramp(cols)
    return Material(name, Image.fromarray(c[np.clip(np.round(val), 0, len(c) - 1).astype(int)]), rough=0.4)


def revolve(m, mat, prof, sides, mod=None):
    """A surface of revolution about +y: prof [(radius, y)], mod(angle, row) -> (radius factor, y offset)."""
    R = []
    for j, (r, y) in enumerate(prof):
        row = []
        for k in range(sides):
            a = TAU * k / sides
            f, dy = mod(a, j) if mod else (1.0, 0.0)
            row.append(np.array([math.cos(a) * r * f, y + dy, math.sin(a) * r * f]))
        R.append(row)
    n = len(prof) - 1
    for j in range(n):
        for k in range(sides):
            k2 = (k + 1) % sides
            u0, u1, v0, v1 = k / sides, (k + 1) / sides, (j + 0.01) / n, (j + 0.99) / n
            m.quad(mat, R[j][k], R[j + 1][k], R[j + 1][k2], R[j][k2], (u0, v0), (u0, v1), (u1, v1), (u1, v0))


LOBES = 11


def mouth(re, outline, look={}):
    """(lip, throat, three rows of teeth, one hook built pointing outward along +x), in the maw's frame: +y is out of it."""
    # the lip: a rolled, pleated ring of muscle, one lobe behind each front tooth
    w, h = 132, 40
    v = (np.arange(h) + 0.5)[:, None] / h
    u = (np.arange(w) + 0.5)[None] / w
    pleat = np.cos(TAU * LOBES * u)
    val = 2.4 + 1.5 * pleat + 2.6 * np.exp(-((v - 0.52) / 0.12) ** 2) - 2.6 * np.exp(-((v - 0.86) / 0.09) ** 2) - 1.5 * (v < 0.1)
    val = val + 0.6 * noise(51, (h, w), (2.0, 0.6)) - 1.6 * (pleat < -0.86)
    col = ramp(FLANK)[np.clip(np.round(val), 0, 7).astype(int)]
    wet = np.broadcast_to(v > 0.66, val.shape)
    col[wet] = ramp(['#1c0706', '#3a0e0c', '#5e1713', '#84261e', '#a63a2c', '#c05a44'])[np.clip(np.round(val - 0.3), 0, 5).astype(int)][wet]
    lip_m = Material('burrower_lip', Image.fromarray(col), rough=0.55)
    lip = Mesh('MawLip', outline, smooth=True)
    prof = [(0.94, -0.2), (1.03, -0.1), (1.1, 0.0), (1.15, 0.09), (1.13, 0.16), (1.03, 0.2), (0.9, 0.175), (0.8, 0.1), (0.72, 0.0)]
    amp = [0.0, 0.015, 0.03, 0.045, 0.05, 0.05, 0.045, 0.03, 0.0]
    revolve(lip, lip_m, [(r * re, y) for r, y in prof], LOBES * 4,
            lambda a, j: (1 + amp[j] * math.cos(LOBES * a), 0.35 * amp[j] * math.cos(LOBES * a)))

    # the throat: ribbed, going down into the dark
    h, w = 48, 72
    v = (np.arange(h) + 0.5)[:, None] / h
    u = (np.arange(w) + 0.5)[None] / w
    val = 4.6 - 5.4 * v ** 0.8 + 0.9 * np.sin(v * 30) + 0.5 * noise(52, (h, w), (2.5, 0.8))
    c = ramp(['#070202', '#160504', '#2c0907', '#4a0f0c', '#6c1812', '#8e271c'])
    throat_m = Material('burrower_gullet', Image.fromarray(c[np.clip(np.round(np.broadcast_to(val, (h, w))), 0, 5).astype(int)]),
                        emissive=look.get('gullet', (0.3, 0.03, 0.02)), emissive_tex=True, rough=0.4)
    throat = Mesh('Throat', smooth=True)
    revolve(throat, throat_m, [(0.86 * re, 0.09), (0.76 * re, 0.0), (0.71 * re, -0.06), (0.62 * re, -0.11), (0.58 * re, -0.18),
                               (0.47 * re, -0.23), (0.42 * re, -0.31), (0.28 * re, -0.37), (0.004, -0.42)], 22)

    # teeth: thick, curved, leaning in over the throat; each deeper row smaller and darker, so the mouth reads as deep
    rng = np.random.default_rng(17)
    rows = []
    for ri, (rr, y, n, ln, rad, dim) in enumerate(((0.86, 0.13, LOBES, 0.2, 0.046, 1.0), (0.7, -0.02, 9, 0.14, 0.038, 0.68),
                                                   (0.54, -0.16, 7, 0.09, 0.03, 0.42))):
        c = ramp(['#54302a', '#8a6248', '#b8976e', '#d8c096', '#e8d8b4', '#f0e4c6']) * dim
        mt = Material(f'burrower_teeth{ri}', Image.fromarray(np.repeat(c.astype(np.uint8)[:, None], 4, 1)), rough=0.45)
        tm = Mesh(f'Teeth{ri}', smooth=True)
        for k in range(n):
            a = TAU * (k + 0.5 * ri + rng.uniform(-0.1, 0.1)) / n
            o = np.array([math.cos(a), 0, math.sin(a)])
            L = ln * rng.uniform(0.8, 1.15)
            base = o * rr * re + [0, y, 0]
            horn(tm, mt, smooth([base + o * 0.03 - [0, 0.03, 0], base - o * L * 0.3 + [0, L * 0.35, 0], base - o * L * 0.95 + [0, L * 0.4, 0]], 2),
                 [rad * x for x in (1.15, 1.0, 0.8, 0.5, 0.05)], 6)
        rows.append(tm)

    # a hook: ridged horn growing out of a swollen root, curling in over the mouth
    hook = Mesh('Hook', outline * 0.6, smooth=True)
    hm = fang_material('burrower_hook', 42)
    pts = smooth([(-0.05, -0.1, 0), (0.05, 0.02, 0), (0.15, 0.16, 0), (0.19, 0.34, 0), (0.11, 0.52, 0), (-0.05, 0.6, 0), (-0.17, 0.57, 0)], 3)
    n = len(pts)
    horn(hook, hm, pts, [0.082 * (1 - (i / (n - 1)) ** 1.6) ** 0.9 + 0.006 for i in range(n)], 8, 0.12)
    revolve(hook, lip_m, [(0.12, -0.07), (0.125, 0.0), (0.105, 0.05), (0.07, 0.075)], 10)
    return lip, throat, rows, hook
