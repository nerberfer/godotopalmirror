"""Elder Geodeback, second round of design directions (Dec 20 2026; Drayton: the tortoise "feels very out of theme
with the game and a bit childish. i want it to be terrifying and visually dynamic").

    python3 tools/models/geodeback_concepts.py OUT_DIR [a b c]

Writes geodeback_<a|b|c>.glb, static blockouts for comparison renders only (no skeleton or clips). What made the
first one childish: a round dome, a big head held high with big round eyes and brows, stubby legs, a clean olive
skin. All three go the other way: low and wide or hulking, the head carried low and forward, small sunken or
hidden eyes, jagged silhouettes, dark dungeon stone, and the amethyst as something wrong growing out of it.

    a  Snapping horror: an alligator-snapping tortoise. A low, wide shell with three keels of jagged stone spikes
       and a serrated rear rim, a huge wedge head with a hooked beak held agape, crystal fangs along both jaws and
       a glowing violet lure worm on its tongue; small eyes far back under bony ridges; thick clawed legs and a long
       spiked tail.
    b  Crystal-ridden husk: an ancient tortoise long dead, worn by the geode. The shell is cracked open and crystals
       burst out of it; the head is a bare skull on a long sinewy neck held low, empty sockets with violet pinpoints
       deep inside, crystals pushing out of the back of the skull, the knees and the tail; gaunt limbs and long
       claws.
    c  Hooded colossus: a towering basalt shell whose front grows into a hood. The head waits in the dark under it,
       showing only six small glowing eyes and a wide mouth of crystal teeth; the hood's rim hangs with crystal
       fangs and a crown of dark crystal spires rises off its back; pillar legs in stone rings.
"""
import math
import os
import sys

import numpy as np
from scipy import ndimage
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_kit
from glb_kit import Material, Mesh, Node, Ry, write_glb
import geodeback_rig as G
from geodeback_rig import basis_from_y, crystal, hexc, img, norm, palette_map, smooth_noise, sstep

glb_kit.PX_PER_M = 80.0
VOX = 0.03


# ===================================================================== textures
def pal(*hexes):
    return [hexc(h) for h in hexes]


def stone(seed, cols, cracks=True, size=128):
    """Weathered stone in the given palette (the rig's stone tile, recoloured)."""
    keep = G.STONE
    G.STONE = cols
    t = G.stone_tile(size, seed, 1)
    G.STONE = keep
    return t


def scales(cols, seed=3):
    keep = G.SKIN
    G.SKIN = cols
    t = G.scale_tile(64, seed)
    G.SKIN = keep
    return t


def veined(cols, vein, seed):
    """Skin with dark veins running through it."""
    t = 0.15 + 0.6 * smooth_noise(64, 64, 4, 4, seed, 3)
    col = palette_map(t, cols)
    v = smooth_noise(64, 64, 5, 5, seed + 1, 2)
    line = 1 - sstep(np.abs(v - 0.5), 0.0, 0.035)
    return col + (np.array(vein, float) - col) * (0.85 * line)[..., None]


def bone_tex(seed):
    t = 0.3 + 0.55 * smooth_noise(64, 64, 3, 3, seed, 3)
    col = palette_map(t, pal('4a4038', '7a6c5c', 'a89880', 'cfc2a8'))
    cr = G.crack_mask(64, 6, seed + 2)
    return col * (1 - 0.6 * cr)[..., None]


def flat(h):
    return np.full((4, 4, 3), hexc(h), float)


# ===================================================================== volumes
class Vol:
    """A signed field on a grid (> 0 inside), built from named parts joined by a smooth union."""

    def __init__(self, lo, hi):
        self.lo = np.array(lo, float)
        n = np.ceil((np.array(hi) - self.lo) / VOX).astype(int) + 1
        xs = [self.lo[i] + VOX * np.arange(n[i]) for i in range(3)]
        X, Y, Z = np.meshgrid(*xs, indexing='ij')
        self.P = np.stack([X, Y, Z], -1).astype(np.float32)
        self.parts = {}
        self.cuts = []

    def capsule(self, a, b, ra, rb):
        a, b = np.asarray(a, np.float32), np.asarray(b, np.float32)
        ab = b - a
        t = np.clip(((self.P - a) @ ab) / (ab @ ab), 0, 1)
        return (ra + (rb - ra) * t) - np.linalg.norm(self.P - a - t[..., None] * ab, axis=-1)

    def chain(self, pts, radii):
        f = None
        for i in range(len(pts) - 1):
            c = self.capsule(pts[i], pts[i + 1], radii[i], radii[i + 1])
            f = c if f is None else np.maximum(f, c)
        return f

    def blob(self, c, r):
        r = np.asarray(r, np.float32)
        return (1.0 - np.linalg.norm((self.P - np.asarray(c, np.float32)) / r, axis=-1)) * r.min()

    def add(self, name, f):
        self.parts[name] = np.maximum(self.parts[name], f) if name in self.parts else f

    def mesh(self, name, mat_of, k=0.05, floor=0.0):
        acc = np.full(self.P.shape[:3], -1.0, np.float32)
        for v in self.parts.values():
            h = np.clip(0.5 + 0.5 * (v - acc) / k, 0, 1)
            acc = acc * (1 - h) + v * h + k * h * (1 - h)
        for c in self.cuts:
            acc = np.minimum(acc, -c)
        acc = np.where(self.P[..., 1] < floor, -1.0, acc)
        edge = np.zeros(acc.shape, bool)
        edge[[0, -1], :, :] = edge[:, [0, -1], :] = edge[:, :, [0, -1]] = True
        acc = np.where(edge, -1.0, acc)
        v, f, _, _ = measure.marching_cubes(ndimage.gaussian_filter(acc, 0.7), 0.0, spacing=(VOX,) * 3)
        v = v + self.lo
        a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
        if np.einsum('ij,ij->i', (a + b + c) / 3 - v.mean(0), np.cross(b - a, c - a)).sum() < 0:
            f = f[:, ::-1]
        names = list(self.parts)
        idx = np.clip(np.round((v - self.lo) / VOX).astype(int), 0, np.array(acc.shape) - 1)
        own = np.array(names)[np.stack([self.parts[n_][idx[:, 0], idx[:, 1], idx[:, 2]] for n_ in names], 1)
                              .argmax(1)]
        m = Mesh(name, 0.02, smooth=True)
        for t in f:
            pa, pb, pc = v[t]
            o = [own[i] for i in t]
            nz = norm(np.cross(pb - pa, pc - pa))
            m.ptri(mat_of(max(set(o), key=o.count), (pa + pb + pc) / 3, nz), pa, pb, pc)
        return m


def crag(V, name, c, r, n, size, rng, y_min=0.0, sink=0.55, flat=0.45):
    """n lumps standing out of an ellipsoid's top surface: the plates and crags that break up a smooth dome."""
    c, r = np.asarray(c, float), np.asarray(r, float)
    k = 0
    while k < n:
        x = rng.uniform(-r[0], r[0]) + c[0]
        z = rng.uniform(-r[2], r[2]) + c[2]
        p, n_ = on_ellipsoid(c, r, x, z)
        if p is None or p[1] < y_min:
            continue
        k += 1
        s_ = size * rng.uniform(0.7, 1.25)
        rad = np.array([s_, s_, s_]) * (1 - (1 - flat) * np.abs(n_))
        V.add(name, V.blob(p - n_ * s_ * sink, rad))


def spike(m, mat, base, d, r, h, sides=5, bend=None):
    """A jagged stone cone standing on `base` along `d`."""
    M = G.at(basis_from_y(norm(np.asarray(d, float))), np.asarray(base, float))
    m.lathe(mat, [(r, -0.05), (r * 0.62, h * 0.45), (r * 0.25, h * 0.8), (0.0, h)], sides, M, cap_bottom=True,
            cap_top=False)


def sphere(m, mat, c, r, segs=8):
    m.ellipsoid(mat, r, r, r, segs, 5, G.at(np.eye(4), np.asarray(c, float)))


def on_ellipsoid(c, r, x, z):
    """The top surface point of an ellipsoid above (x, z), and its normal."""
    c, r = np.asarray(c, float), np.asarray(r, float)
    q = 1 - ((x - c[0]) / r[0]) ** 2 - ((z - c[2]) / r[2]) ** 2
    if q <= 0:
        return None, None
    p = np.array([x, c[1] + r[1] * math.sqrt(q), z])
    return p, norm((p - c) / r ** 2)


def ring_point(c, r, ang, y):
    """A point on an ellipsoid at height y, angle ang round it (0 = front, +x side at +90)."""
    c, r = np.asarray(c, float), np.asarray(r, float)
    k = math.sqrt(max(1 - ((y - c[1]) / r[1]) ** 2, 0.0))
    p = np.array([c[0] + r[0] * k * math.sin(ang), y, c[2] + r[2] * k * math.cos(ang)])
    return p, norm((p - c) / r ** 2)


# ===================================================================== a: snapping horror
def concept_a():
    rng = np.random.default_rng(1)
    m_shell = Material('ca_shell', img(stone(11, pal('141217', '221e22', '352f2f', '4b423d', '615548'))), rough=0.95)
    m_keel = Material('ca_keel', img(stone(12, pal('0f0e12', '1c1a1d', '2c2727', '40372f', '574a3c'))), rough=0.9)
    m_skin = Material('ca_skin', img(scales(pal('0b0c0f', '15171a', '1f2224', '2c2f2e', '3b3c37', '4b4a40'))), rough=0.9)
    m_beak = Material('ca_beak', img(G.horn_tile(cols=pal('0d0b0b', '1d1816', '2e2622', '453a31'))), rough=0.4)
    m_mouth = Material('ca_mouth', img(palette_map(smooth_noise(32, 32, 4, 4, 2), pal('1a060c', '3a0d1a', '5c1a2a'))),
                       rough=0.35)
    m_lure = Material('ca_lure', img(G.glow_tile(G.AMETHYST[2:6], 32, 4)), rough=0.4, emissive=(0.9, 0.5, 1.0),
                      emissive_tex=True)
    m_crys = Material('ca_crystal', img(G.crystal_tex()), rough=0.25, emissive=(0.8, 0.55, 1.0), emissive_tex=True)
    m_eye = Material('ca_eye', img(flat('f0a8ff')), rough=0.3, emissive=(1.0, 0.55, 1.0), emissive_tex=True)
    m_claw = Material('ca_claw', img(G.horn_tile(cols=pal('0c0a09', '1e1a17', '3a322a'))), rough=0.5)

    SH_C, SH_R = (0.0, 0.98, -0.35), (1.5, 0.78, 1.8)
    V = Vol((-2.0, -0.05, -3.4), (2.0, 2.2, 2.9))
    V.add('shell', np.minimum(V.blob(SH_C, SH_R), V.P[..., 1] - 0.48))
    V.add('rim', np.minimum(V.blob((0, 0.6, -0.35), (1.62, 0.2, 1.92)), V.P[..., 1] - 0.48))
    crag(V, 'shell', SH_C, SH_R, 34, 0.34, rng, 0.7, 0.15, 0.4)
    # the head: a huge wedge, the jaws held open, the upper beak hooked
    V.add('neck', V.capsule((0, 0.95, 0.9), (0, 0.85, 1.45), 0.46, 0.4))
    skull = V.blob((0, 0.92, 1.72), (0.6, 0.36, 0.62))
    snout = V.capsule((0, 0.86, 1.85), (0, 0.84, 2.45), 0.36, 0.16)
    upper = np.maximum(skull, snout)
    hook = V.capsule((0, 0.86, 2.45), (0, 0.6, 2.6), 0.12, 0.025)
    gap_top = lambda z: 0.76 + (z - 1.6) * 0.2         # the mouth: between the two jaw lines, in front of the hinge
    gap_bot = lambda z: 0.7 - (z - 1.6) * 0.55
    Z = V.P[..., 2]
    Y = V.P[..., 1]
    mouth = np.minimum(np.minimum(Y - gap_bot(Z), gap_top(Z) - Y), Z - 1.6)
    mouth = np.minimum(mouth, 0.42 - np.abs(V.P[..., 0]))
    V.add('head', upper)
    V.add('beak', np.maximum(np.minimum(V.blob((0, 0.8, 2.3), (0.3, 0.2, 0.32)), 0.85 - Y + (Z - 2.0) * 0.3), hook))
    lower = V.blob((0, 0.46, 1.95), (0.44, 0.16, 0.6))
    lower = np.maximum(lower, V.capsule((0, 0.45, 2.3), (0, 0.22, 2.45), 0.11, 0.03))
    V.add('jaw', lower)
    V.cuts.append(mouth)
    V.add('tongue', V.blob((0, 0.55, 1.85), (0.22, 0.07, 0.3)))
    # bony ridges over the small eyes, knobs all over the head and neck
    for s in (1, -1):
        V.add('head', V.capsule((s * 0.22, 1.18, 1.95), (s * 0.48, 1.12, 1.55), 0.08, 0.1))
        V.cuts.append(V.blob((s * 0.4, 1.06, 1.78), (0.07, 0.06, 0.07)))
    for _ in range(70):
        a = rng.uniform(-1.2, 1.2)
        z = rng.uniform(1.0, 2.2)
        p, n_ = on_ellipsoid((0, 0.92, 1.72) if z > 1.4 else (0, 0.95, 1.15), (0.6, 0.36, 0.62) if z > 1.4 else
                             (0.46, 0.46, 0.6), math.sin(a) * 0.5, z)
        if p is not None:
            V.add('head', V.blob(p, np.full(3, rng.uniform(0.035, 0.07))))
    # legs: thick, bowed, scaled
    legs = {'FR': ((1.05, 0.75, 0.85), (1.45, 0.1, 1.25)), 'FL': ((-1.05, 0.75, 0.85), (-1.45, 0.1, 1.25)),
            'BR': ((1.0, 0.72, -1.25), (1.4, 0.1, -1.6)), 'BL': ((-1.0, 0.72, -1.25), (-1.4, 0.1, -1.6))}
    for k, (hip, foot) in legs.items():
        knee = np.array(hip) * 0.4 + np.array(foot) * 0.6 + [np.sign(hip[0]) * 0.15, 0.1, 0]
        V.add('leg', V.chain([hip, knee, foot], [0.34, 0.3, 0.27]))
        V.add('leg', V.blob(np.array(foot) + [0, 0.06, 0.08], (0.3, 0.12, 0.34)))
    V.add('tail', V.chain([(0, 0.7, -1.9), (0, 0.5, -2.6), (0, 0.22, -3.25)], [0.3, 0.18, 0.04]))
    body = V.mesh('Body', lambda o, mid, nz: {
        'shell': m_shell, 'rim': m_shell, 'beak': m_beak, 'jaw': m_beak if nz[1] < 0.5 else m_mouth,
        'tongue': m_mouth}.get(o, m_mouth if (o == 'head' and nz[1] < -0.55 and mid[2] > 1.65 and mid[1] < 0.9)
                                else m_skin))

    ex = Mesh('Extras', 0.02)
    # three keels of jagged spikes along the shell, the middle tallest
    for x, hk in ((-0.68, 0.7), (0.0, 1.0), (0.68, 0.7)):
        for z in np.arange(-1.75, 0.95, 0.36):
            p, n_ = on_ellipsoid(SH_C, SH_R, x, z + rng.uniform(-0.05, 0.05))
            if p is None:
                continue
            d = norm(n_ + np.array([0, 0, -0.55]))
            spike(ex, m_keel, p - n_ * 0.05, d, 0.16 * hk + 0.05, (0.36 + rng.uniform(0, 0.16)) * hk + 0.08)
    # serrated rim all round the back, short teeth along the sides
    for ang in np.linspace(math.radians(55), math.radians(305), 22):
        p, n_ = ring_point((0, 0.6, -0.35), (1.62, 0.2, 1.92), ang, 0.58)
        back = abs(math.cos(ang)) if math.cos(ang) < 0 else 0.0
        spike(ex, m_keel, p - n_ * 0.06, norm(n_ + [0, -0.35, 0]), 0.09 + 0.05 * back, 0.18 + 0.28 * back, 4)
    # crystal fangs along both jaws, the lure on the tongue
    for s in (1, -1):
        for t in np.linspace(0.05, 0.95, 7):
            z = 1.75 + 0.7 * t
            x = s * (0.36 * (1 - t) + 0.08)
            crystal(ex, m_crys, (x, gap_top(z) + 0.02, z), (0, -1, 0.15), 0.028, 0.13 * (1.2 - 0.5 * t), t * 3)
            crystal(ex, m_crys, (x * 0.95, gap_bot(z) - 0.02, z - 0.04), (0, 1, 0.25), 0.024, 0.1 * (1.2 - 0.5 * t),
                    t * 5)
    ex.tube(m_lure, [(0, 0.6, 2.0), (0.03, 0.7, 2.1), (-0.04, 0.78, 2.16), (0.02, 0.83, 2.24)],
            [0.045, 0.04, 0.032, 0.018], 6)
    sphere(ex, m_lure, (0.02, 0.84, 2.25), 0.04)
    for s in (1, -1):
        sphere(ex, m_eye, (s * 0.4, 1.06, 1.8), 0.038)
    # long claws
    for k, (hip, foot) in legs.items():
        f = np.array(foot)
        out = norm(np.array([f[0] * 0.25, 0, 1.0 if 'F' in k else -0.6]))
        side = np.cross([0, 1, 0], out)
        for i in (-1.5, -0.5, 0.5, 1.5):
            spike(ex, m_claw, f + out * 0.28 + side * i * 0.1 + [0, 0.07, 0], norm(out + [0, -0.35, 0]), 0.045, 0.26, 4)
    # spikes down the tail, a few amethyst points pushing out between the keels
    for t in np.linspace(0.05, 0.85, 7):
        p = np.array([0, 0.7 - 0.48 * t, -1.9 - 1.35 * t]) + [0, 0.3 * (1 - t) - 0.02, 0]
        spike(ex, m_keel, p, (0, 1, -0.6), 0.08 * (1 - t) + 0.03, 0.26 * (1 - t) + 0.08, 4)
    for x, z in ((0.35, -0.6), (-0.4, -1.1), (0.3, -1.5), (-0.3, 0.2), (0.38, 0.55)):
        p, n_ = on_ellipsoid(SH_C, SH_R, x, z)
        for j in range(3):
            crystal(ex, m_crys, p - n_ * 0.05, norm(n_ + rng.normal(0, 0.35, 3)), 0.04, rng.uniform(0.18, 0.32), j)
    return [body, ex]


# ===================================================================== b: crystal-ridden husk
def concept_b():
    rng = np.random.default_rng(2)
    m_shell = Material('cb_shell', img(stone(21, pal('17151a', '262229', '3a3238', '4f4549', '67595a'))), rough=0.95)
    m_skin = Material('cb_skin', img(veined(pal('1b1a1e', '2b2930', '3d3a40', '524d52'), hexc('3b1450'), 7)),
                      rough=0.85)
    m_bone = Material('cb_bone', img(bone_tex(5)), rough=0.7)
    m_void = Material('cb_void', img(flat('050307')), rough=1.0)
    m_core = Material('cb_core', img(G.glow_tile(G.AMETHYST[1:5], 64, 6)), rough=0.6, emissive=(0.6, 0.35, 0.85),
                      emissive_tex=True)
    m_crys = Material('cb_crystal', img(G.crystal_tex()), rough=0.25, emissive=(0.85, 0.6, 1.0), emissive_tex=True)
    m_eye = Material('cb_eye', img(flat('f6c8ff')), rough=0.3, emissive=(1.0, 0.7, 1.0), emissive_tex=True)
    m_claw = Material('cb_claw', img(G.horn_tile(cols=pal('1c1814', '3a3128', '5c5040'))), rough=0.5)

    SH_C, SH_R = (0.0, 1.32, -0.3), (1.35, 1.12, 1.6)
    V = Vol((-2.0, -0.05, -3.2), (2.0, 2.7, 3.0))
    V.add('shell', np.minimum(V.blob(SH_C, SH_R), V.P[..., 1] - 0.72))
    crag(V, 'shell', SH_C, SH_R, 40, 0.26, rng, 0.9, 0.15, 0.45)
    holes = [(0.55, -0.1), (-0.6, -0.75), (0.15, -1.35), (-0.35, 0.45)]
    hole_pts = []
    for x, z in holes:
        p, n_ = on_ellipsoid(SH_C, SH_R, x, z)
        hole_pts.append((p, n_))
        V.cuts.append(V.blob(p, (0.36, 0.36, 0.36)))
        V.add('core', V.blob(p - n_ * 0.34, (0.3, 0.3, 0.3)))     # the glow inside each break
    # a long sinewy neck held low and forward, vertebrae standing up along it
    neck = [(0, 1.15, 0.85), (0, 1.25, 1.3), (0, 1.0, 1.75), (0, 0.78, 2.05)]
    V.add('neck', V.chain(neck, [0.25, 0.19, 0.16, 0.15]))
    for i, t in enumerate(np.linspace(0.1, 0.9, 7)):
        seg = min(int(t * 3), 2)
        u = t * 3 - seg
        p = np.array(neck[seg]) * (1 - u) + np.array(neck[seg + 1]) * u
        V.add('neck', V.blob(p + [0, 0.16, 0], (0.06, 0.07, 0.05)))
        for s in (1, -1):
            V.add('neck', V.capsule(p + [s * 0.12, 0.0, 0], p + [s * 0.1, -0.05, 0.25], 0.035, 0.03))
    # the skull: long, bare, a cracked hooked beak, empty sockets
    V.add('skull', V.blob((0, 0.84, 2.2), (0.36, 0.3, 0.42)))
    V.add('skull', V.capsule((0, 0.8, 2.3), (0, 0.62, 2.95), 0.22, 0.06))
    V.add('skull', V.capsule((0, 0.64, 2.92), (0, 0.42, 3.0), 0.08, 0.015))           # the hooked beak
    V.add('skull', V.capsule((0, 1.12, 1.95), (0, 1.0, 2.55), 0.08, 0.05))           # a ridge down the crown
    for s in (1, -1):
        V.add('skull', V.capsule((s * 0.08, 1.06, 2.5), (s * 0.34, 1.0, 2.25), 0.07, 0.05))   # brow overhangs
        V.add('skull', V.capsule((s * 0.3, 0.86, 2.0), (s * 0.24, 0.7, 2.55), 0.06, 0.04))     # cheekbones
        V.cuts.append(V.blob((s * 0.2, 0.92, 2.42), (0.11, 0.1, 0.12)))
        V.add('void', V.blob((s * 0.18, 0.92, 2.36), (0.09, 0.09, 0.09)))
    V.add('jaw', V.capsule((0, 0.56, 2.15), (0, 0.3, 2.8), 0.12, 0.05))               # the jaw hanging open
    V.add('jaw', V.capsule((0.22, 0.66, 2.0), (0.06, 0.32, 2.75), 0.05, 0.03))
    V.add('jaw', V.capsule((-0.22, 0.66, 2.0), (-0.06, 0.32, 2.75), 0.05, 0.03))
    # gaunt legs, knobbly joints, long toes
    legs = {'FR': ((1.0, 0.9, 0.75), (1.55, 0.06, 1.2)), 'FL': ((-1.0, 0.9, 0.75), (-1.55, 0.06, 1.2)),
            'BR': ((0.95, 0.9, -1.2), (1.5, 0.06, -1.6)), 'BL': ((-0.95, 0.9, -1.2), (-1.5, 0.06, -1.6))}
    knees = {}
    for k, (hip, foot) in legs.items():
        knee = np.array(hip) * 0.45 + np.array(foot) * 0.55 + [np.sign(hip[0]) * 0.3, 0.45, 0]
        knees[k] = knee
        V.add('leg', V.chain([hip, knee, foot], [0.2, 0.13, 0.1]))
        V.add('leg', V.blob(knee, (0.17, 0.17, 0.17)))
    V.add('leg', V.chain([(0, 0.85, -1.75), (0, 0.55, -2.35), (0, 0.2, -2.8)], [0.16, 0.09, 0.03]))
    body = V.mesh('Body', lambda o, mid, nz: {'shell': m_shell, 'core': m_core, 'skull': m_bone, 'jaw': m_bone,
                                               'void': m_void}.get(o, m_skin), k=0.04)

    ex = Mesh('Extras', 0.02)
    for p, n_ in hole_pts:                                 # broken shell standing up round each break
        side = norm(np.cross(n_, [0.3, 0.1, 1.0]))
        for j in range(8):
            a = j / 8 * 2 * math.pi
            u = side * math.cos(a) + np.cross(n_, side) * math.sin(a)
            spike(ex, m_shell, p + u * 0.34 - n_ * 0.06, norm(n_ + u * 0.7), 0.1, rng.uniform(0.18, 0.34), 4)
    for p, n_ in hole_pts:                                 # crystals bursting out of each break
        for j in range(7):
            d = norm(n_ * 1.2 + rng.normal(0, 0.45, 3))
            crystal(ex, m_crys, p - n_ * 0.25 + rng.normal(0, 0.08, 3), d, rng.uniform(0.06, 0.11),
                    rng.uniform(0.55, 1.15), j)
    for s in (1, -1):                                      # pinpoints deep in the sockets
        sphere(ex, m_eye, (s * 0.17, 0.91, 2.33), 0.02)
    for t in np.linspace(0.1, 0.9, 6):                     # bone teeth along both jaws
        for s in (1, -1):
            z = 2.35 + 0.55 * t
            x = s * (0.17 * (1 - t) + 0.04)
            spike(ex, m_bone, (x, 0.6 - 0.18 * t + 0.02, z), (0, -1, 0.1), 0.025, 0.11, 4)
            spike(ex, m_bone, (x * 0.9, 0.5 - 0.3 * t, z - 0.05), (0, 1, 0.3), 0.022, 0.09, 4)
    for j, d in enumerate(((0.3, 0.8, -0.6), (-0.3, 0.8, -0.6), (0, 1, -0.3))):   # out of the back of the skull
        crystal(ex, m_crys, (0, 0.92, 2.1), norm(d), 0.045, 0.32 - 0.04 * j, j)
    for k, kn in knees.items():                            # out of the knees
        for j in range(2):
            crystal(ex, m_crys, kn, norm(np.array([np.sign(kn[0]), 0.9, 0]) + rng.normal(0, 0.3, 3)), 0.045,
                    rng.uniform(0.22, 0.36), j)
        f = np.array(legs[k][1])
        out = norm(np.array([f[0] * 0.3, 0, 1.0 if 'F' in k else -0.6]))
        side = np.cross([0, 1, 0], out)
        for i in (-1, 0, 1):
            ex.tube(m_claw, [f + side * i * 0.1, f + out * 0.25 + side * i * 0.16 + [0, 0.02, 0],
                             f + out * 0.42 + side * i * 0.2 + [0, -0.04, 0]], [0.04, 0.03, 0.0], 4)
    for j in range(3):
        crystal(ex, m_crys, (0, 0.2, -2.8), norm((0, 0.4, -1) + rng.normal(0, 0.3, 3)), 0.035, 0.3, j)
    return [body, ex]


# ===================================================================== c: hooded colossus
def concept_c():
    rng = np.random.default_rng(3)
    m_shell = Material('cc_shell', img(stone(31, pal('08070a', '121015', '1c1920', '2a2530', '3a3341'))), rough=0.95)
    m_ring = Material('cc_ring', img(stone(32, pal('0e0d10', '1a171c', '28232a', '39323a', '4c4249'))), rough=0.9)
    m_skin = Material('cc_skin', img(scales(pal('050506', '0b0b0d', '131216', '1c1a1f', '26232a', '302c33'))),
                      rough=0.9)
    m_maw = Material('cc_maw', img(G.glow_tile(pal('1a0620', '3a0c40', '6a1f6e', 'a04aa0'), 32, 9)), rough=0.4,
                     emissive=(0.7, 0.25, 0.75), emissive_tex=True)
    m_crys = Material('cc_crystal', img(G.crystal_tex()), rough=0.25, emissive=(0.55, 0.35, 0.8), emissive_tex=True)
    m_fang = Material('cc_fang', img(G.crystal_tex()), rough=0.25, emissive=(0.9, 0.65, 1.0), emissive_tex=True)
    m_eye = Material('cc_eye', img(flat('ff3cd2')), rough=0.3, emissive=(1.0, 0.25, 0.85), emissive_tex=True)
    m_claw = Material('cc_claw', img(G.horn_tile(cols=pal('060506', '141215', '262228'))), rough=0.5)

    SH_C, SH_R = (0.0, 1.45, -0.45), (1.55, 1.3, 1.75)
    HOOD_C, HOOD_R = (0.0, 1.45, 0.75), (1.25, 0.72, 1.05)
    V = Vol((-2.1, -0.05, -3.0), (2.1, 3.0, 2.6))
    V.add('shell', np.minimum(V.blob(SH_C, SH_R), V.P[..., 1] - 0.62))
    V.add('shell', V.blob(HOOD_C, HOOD_R))
    crag(V, 'shell', SH_C, SH_R, 30, 0.38, rng, 1.2, 0.12, 0.4)
    V.cuts.append(V.blob((0, 0.7, 1.25), (0.95, 0.78, 1.15)))       # the cave under the hood
    # the head in the dark under it: low, broad, a wide mouth glowing inside
    V.add('head', V.blob((0, 0.85, 1.3), (0.55, 0.36, 0.5)))
    V.add('head', V.capsule((0, 0.92, 0.7), (0, 0.88, 1.2), 0.42, 0.4))
    V.cuts.append(np.minimum(V.blob((0, 0.73, 1.72), (0.4, 0.075, 0.2)), V.P[..., 2] - 1.45))
    V.add('maw', V.blob((0, 0.73, 1.6), (0.36, 0.06, 0.1)))
    # pillar legs in stone rings
    legs = {'FR': ((1.05, 0.8, 0.5), (1.3, 0.08, 0.75)), 'FL': ((-1.05, 0.8, 0.5), (-1.3, 0.08, 0.75)),
            'BR': ((1.0, 0.8, -1.4), (1.25, 0.08, -1.65)), 'BL': ((-1.0, 0.8, -1.4), (-1.25, 0.08, -1.65))}
    for k, (hip, foot) in legs.items():
        V.add('leg', V.capsule(hip, foot, 0.42, 0.4))
        for t in (0.35, 0.7):
            c = np.array(hip) * (1 - t) + np.array(foot) * t
            V.add('ring', V.blob(c, (0.5, 0.1, 0.5)))
        V.add('ring', V.blob(np.array(foot) + [0, 0.05, 0.05], (0.52, 0.14, 0.55)))
    body = V.mesh('Body', lambda o, mid, nz: {'shell': m_shell, 'ring': m_ring, 'maw': m_maw}.get(o, m_skin),
                  k=0.05)

    ex = Mesh('Extras', 0.02)
    # six eyes in two rows, staring out of the dark
    for x, y in ((0.13, 1.0), (-0.13, 1.0), (0.3, 0.97), (-0.3, 0.97), (0.22, 1.1), (-0.22, 1.1)):
        z = 1.3 + 0.5 * math.sqrt(max(1 - (x / 0.55) ** 2 - ((y - 0.85) / 0.36) ** 2, 0))
        sphere(ex, m_eye, (x, y, z - 0.01), 0.05 if abs(x) < 0.2 else 0.04)
    # crystal teeth top and bottom of the mouth
    for s in (1, -1):
        for t in np.linspace(0.0, 1.0, 7):
            x = s * (0.03 + 0.32 * t)
            z = 1.84 - 0.25 * t * t
            crystal(ex, m_fang, (x, 0.81, z), (0, -1, 0.1), 0.022, 0.1 - 0.03 * t, t * 4)
            crystal(ex, m_fang, (x, 0.65, z - 0.02), (0, 1, 0.1), 0.02, 0.09 - 0.03 * t, t * 6)
    # the hood's rim hangs with crystal fangs, framing the dark
    for ang in np.linspace(math.radians(-80), math.radians(80), 17):
        p, n_ = ring_point(HOOD_C, HOOD_R, ang, 1.05)
        crystal(ex, m_fang, p - n_ * 0.06, norm((math.sin(ang) * 0.2, -1, 0.25)), 0.04,
                0.2 + 0.1 * math.cos(ang) + rng.uniform(0, 0.08), ang * 7)
    # a crown of dark crystal spires along its back, leaning back
    for x, z, h in ((0, 0.6, 1.3), (0.35, 0.1, 1.55), (-0.3, 0.0, 1.45), (0.0, -0.4, 1.8), (0.55, -0.7, 1.2),
                    (-0.6, -0.6, 1.3), (0.25, -1.1, 1.4), (-0.2, -1.4, 1.1), (0.75, 0.3, 0.8), (-0.75, 0.35, 0.85),
                    (0.95, -0.4, 0.7), (-1.0, -0.3, 0.75)):
        p, n_ = on_ellipsoid(SH_C, SH_R, x, z)
        if p is None:
            p, n_ = on_ellipsoid(HOOD_C, HOOD_R, x, z)
        d = norm(n_ + np.array([0, 0.6, -0.5]) + rng.normal(0, 0.12, 3))
        crystal(ex, m_crys, p - n_ * 0.1, d, 0.11 * h / 1.4 + 0.04, h, x * 5)
        for j in range(2):
            crystal(ex, m_crys, p - n_ * 0.05 + rng.normal(0, 0.12, 3), norm(d + rng.normal(0, 0.4, 3)), 0.05,
                    h * rng.uniform(0.3, 0.5), j)
    for k, (hip, foot) in legs.items():
        f = np.array(foot)
        out = norm(np.array([f[0] * 0.2, 0, 1.0 if 'F' in k else -0.7]))
        side = np.cross([0, 1, 0], out)
        for i in (-1, 0, 1):
            spike(ex, m_claw, f + out * 0.42 + side * i * 0.2 + [0, 0.1, 0], norm(out + [0, -0.5, 0]), 0.08, 0.32, 4)
    return [body, ex]


def build(which, out):
    meshes = {'a': concept_a, 'b': concept_b, 'c': concept_c}[which]()
    root = Node('Root')
    for m in meshes:
        root.add(Node(m.name, mesh=m))
    path = os.path.join(out, 'geodeback_%s.glb' % which)
    write_glb(path, root, (), smooth_tex=True, indexed=True)
    print(path, sum(len(g[0]) // 3 for m in meshes for g in m.groups.values()), 'tris')


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for w in (sys.argv[2:] or ['a', 'b', 'c']):
        build(w, out)
