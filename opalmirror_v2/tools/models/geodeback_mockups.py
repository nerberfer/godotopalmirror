"""Geodeback look mockups, part by part (Dec 21 2026; Drayton: the fight works but "the design doesn't mesh well
with the rest of the game ... mockup the enemy piece by piece in several ways and i could give input on the things
i like and don't like about each").

    python3 tools/models/geodeback_mockups.py OUT_DIR [name ...]

Writes static glbs (no skeleton or clips), one per mockup, for comparison renders only. Each mockup is the base
(today's design, approximated: small stones, bare skull, scaly legs, a crystal crown, smooth textures, the
drawing's palette) with ONE thing swapped, so a sheet shows the options for one part side by side:

    shell     stones (base), scutes (big tortoise scutes with growth rings), boulders (the drawing's ring of round
              boulders round the rim), ridged (scutes pushed up into a jagged keel, a serrated back rim)
    head      skull (base), turtle (the drawing's green head and yellow hooked beak), helm (a turtle head under a
              stone brow plate with crystal horns), snapper (a wide wedge head, jaws open, crystal teeth)
    legs      scaly (base), sprite (thick bowed green legs, big claws), greaves (stone bands like the shell),
              crystal (crystal growths at the elbows and knees)
    crystals  crown (base), cluster (a few huge points, like the drawing), seams (shards bursting out of the shell
              in five places), spine (a row of spires down the back)
    surface   smooth (base: filtered, finely drawn), pixel (pixel-art texels like the other enemies: clustered cells
              with a dark lower edge and a lit upper one), chunky (big flat facets, flat colours)
    palette   drawing (base: the sprite's grey stone and teal skin), basalt (near-black stone, magenta glow), bone
              (pale bleached stone and skin, deep violet), slate (violet-grey stone like the Amethyst floors, warm
              skin)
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
from geodeback_rig import basis_from_y, hexc, img, norm, palette_map, smooth_noise, sstep

SH_C = np.array([0.0, 1.28, -0.12])
SH_R = np.array([1.32, 1.22, 1.58])
FLOOR = 0.66
GEODE_D = norm(np.array([0.0, 0.86, 0.36]))
HEAD_O = np.array([0.0, 1.02, 1.3])      # where the neck meets the head


def pal(*h):
    return [hexc(x) for x in h]


PALETTES = {
    'drawing': dict(stone=pal('342f3d', '4f474c', '6b5e5a', '867669', 'a28e78'), seam=hexc('4c3573'),
                    skin=pal('102033', '283840', '3f514e', '576a5c', '6e836a', '869c78'),
                    horn=pal('726558', '988870', 'beab88'), bone=pal('4e474a', '7a7072', 'a39a96', 'c8bed6'),
                    crys=pal('180b25', '28123c', '4c3573', '775c94', 'a183b5', 'f6d2f7'), glow=(0.6, 0.4, 0.9)),
    'basalt': dict(stone=pal('0e0d12', '1b1920', '2a2630', '3c3644', '524a5a'), seam=hexc('a0207a'),
                   skin=pal('0b0a0e', '16141b', '221f29', '2f2b38', '3e3949', '504a5c'),
                   horn=pal('2a2226', '453a3e', '6a5a5c'), bone=pal('3a3438', '5e5559', '857a7c', 'aa9ea0'),
                   crys=pal('2a0420', '4e0a3c', '8a1a68', 'c93a98', 'f06cc4', 'ffd0f0'), glow=(1.0, 0.25, 0.75)),
    'bone': dict(stone=pal('5a5048', '7e7266', 'a29584', 'c3b6a0', 'ded3bc'), seam=hexc('3a1a5c'),
                 skin=pal('3c3638', '5a5254', '7a7070', '978c88', 'b3a8a0', 'ccc2b6'),
                 horn=pal('3a3030', '5c4c48', '84706a'), bone=pal('6a6260', '958c86', 'c0b6aa', 'e4dccc'),
                 crys=pal('12061e', '240c3c', '42186c', '6a2c9e', '9a5ccc', 'e0c4f6'), glow=(0.45, 0.2, 0.85)),
    'slate': dict(stone=pal('221d30', '342c46', '4a405e', '625676', '7e7092'), seam=hexc('c070ff'),
                  skin=pal('2a1510', '45271c', '64392a', '84503a', 'a3694c', 'c08560'),
                  horn=pal('3a2a20', '5c4434', '86684e'), bone=pal('4a4040', '726666', '9c8e8c', 'c4b6b0'),
                  crys=pal('180b25', '2e1250', '5a2a96', '8c4ed0', 'bc86f0', 'f4dcff'), glow=(0.75, 0.45, 1.0)),
}

BASE = dict(shell='stones', head='skull', legs='scaly', crystals='crown', surface='smooth', palette='drawing')
MOCKUPS = {'base': {}}
for part, opts in (('shell', ('scutes', 'boulders', 'ridged')), ('head', ('turtle', 'helm', 'snapper')),
                   ('legs', ('sprite', 'greaves', 'crystal')), ('crystals', ('cluster', 'seams', 'spine')),
                   ('surface', ('pixel', 'chunky')), ('palette', ('basalt', 'bone', 'slate'))):
    for o in opts:
        MOCKUPS['%s_%s' % (part, o)] = {part: o}


# ===================================================================== textures
def pix_cells(cols, cell, seed, size=64, flat=0.0):
    """Pixel-art cells: a Voronoi split of a tiling texture, each cell one palette shade, a dark pixel line along
    its lower right edge and a lit one along its upper left (the way the enemy sprites shade boulders and scales)."""
    rng = np.random.default_rng(seed)
    n = max(4, int(size * size / (cell * cell)))
    pts = rng.uniform(0, size, (n, 2))
    yy, xx = np.mgrid[0:size, 0:size]
    best = np.full((size, size), 1e9)
    lab = np.zeros((size, size), int)
    for i, (py, px) in enumerate(pts):
        dy = np.minimum(np.abs(yy - py), size - np.abs(yy - py))
        dx = np.minimum(np.abs(xx - px), size - np.abs(xx - px))
        d = dy * dy + dx * dx * (1.0 + flat)
        m = d < best
        best[m] = d[m]
        lab[m] = i
    k = len(cols)
    base = rng.integers(1, max(2, k - 1), n)
    idx = base[lab].copy()
    dn = np.roll(np.roll(lab, -1, 0), -1, 1) != lab          # the pixel down-right is another cell: dark edge
    up = np.roll(np.roll(lab, 1, 0), 1, 1) != lab             # up-left: lit edge
    idx = np.where(up, np.minimum(idx + 1, k - 1), idx)
    idx = np.where(dn, 0, idx)
    c = np.array(cols, float)
    return c[idx]


def pix_crystal(cols):
    h, w = 24, 8
    t = np.linspace(0, 1, h)[::-1, None] + np.zeros((1, w))
    across = np.abs(np.linspace(-1, 1, w))[None, :]
    q = np.clip((0.2 + 0.7 * t - 0.3 * across) * (len(cols) - 1), 0, len(cols) - 1).astype(int)
    q[:, 1] = np.minimum(q[:, 1] + 1, len(cols) - 1)           # a lit facet edge
    q[:, -1] = np.maximum(q[:, -1] - 1, 0)
    return np.array(cols, float)[q]


def recolour(cols, f, *a, **kw):
    keep = G.STONE, G.SKIN, G.AMETHYST
    G.STONE = G.SKIN = G.AMETHYST = cols
    try:
        return f(*a, **kw)
    finally:
        G.STONE, G.SKIN, G.AMETHYST = keep


def flat(c):
    return np.full((4, 4, 3), c, float)


def materials(P, surface):
    g = P['glow']
    cr = P['crys']
    if surface == 'pixel':
        tex = dict(stone=pix_cells(P['stone'], 7, 3), skin=pix_cells(P['skin'], 3, 5, flat=0.6),
                   horn=pix_cells(P['horn'], 4, 7, flat=1.5), bone=pix_cells(P['bone'], 9, 9),
                   crys=pix_crystal(cr[1:]), bowl=pix_cells(cr[:4], 3, 11))
    elif surface == 'chunky':
        tex = dict(stone=flat(P['stone'][2]), skin=flat(P['skin'][3]), horn=flat(P['horn'][1]),
                   bone=flat(P['bone'][2]), crys=flat(cr[3]), bowl=flat(cr[2]))
    else:
        tex = dict(stone=recolour(P['stone'], G.stone_tile, 128, 30, 1), skin=recolour(P['skin'], G.scale_tile),
                   horn=G.horn_tile(cols=P['horn']),
                   bone=palette_map(0.3 + 0.55 * smooth_noise(64, 64, 3, 3, 5, 3), P['bone']) *
                   (1 - 0.5 * G.crack_mask(64, 6, 7))[..., None],
                   crys=recolour(cr, G.crystal_tex), bowl=G.glow_tile(cr[:4], 64, 8))
    M = dict(
        stone=Material('mk_stone', img(tex['stone']), rough=0.95),
        skin=Material('mk_skin', img(tex['skin']), rough=0.85),
        horn=Material('mk_horn', img(tex['horn']), rough=0.6),
        bone=Material('mk_bone', img(tex['bone']), rough=0.7),
        crys=Material('mk_crys', img(tex['crys']), rough=0.25, emissive=g, emissive_tex=True),
        bowl=Material('mk_bowl', img(tex['bowl']), rough=0.6, emissive=g, emissive_tex=True),
        seam=Material('mk_seam', img(flat(np.array(P['stone'][0], float) * 0.55 + np.array(P['seam'], float) * 0.45)),
                      rough=0.6, emissive=tuple(0.14 * x for x in g)),
        under=Material('mk_under', img(flat(np.array(P['stone'][0], float) * 0.6)), rough=1.0),
        void=Material('mk_void', img(flat(hexc('07040c'))), rough=1.0, emissive=tuple(0.08 * x for x in g)),
        eye=Material('mk_eye', img(flat(cr[5])), rough=0.3, emissive=tuple(min(1.0, 1.2 * x) for x in g)),
    )
    return M


# ===================================================================== fields
class Grid:
    def __init__(self, lo, hi, vox):
        self.lo, self.vox = np.array(lo, float), vox
        n = np.ceil((np.array(hi) - self.lo) / vox).astype(int) + 1
        xs = [self.lo[i] + vox * np.arange(n[i]) for i in range(3)]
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

    def field(self, k):
        acc = np.full(self.P.shape[:3], -1.0, np.float32)
        for v in self.parts.values():
            h = np.clip(0.5 + 0.5 * (v - acc) / k, 0, 1)
            acc = acc * (1 - h) + v * h + k * h * (1 - h)
        for c in self.cuts:
            acc = np.minimum(acc, -c)
        return acc

    def owners(self, v):
        names = list(self.parts)
        idx = np.clip(np.round((v - self.lo) / self.vox).astype(int), 0, np.array(self.P.shape[:3]) - 1)
        return np.array(names)[np.stack([self.parts[n_][idx[:, 0], idx[:, 1], idx[:, 2]] for n_ in names], 1)
                               .argmax(1)]


def surface_of(acc, lo, vox, floor=None, P=None, blur=0.7):
    if floor is not None:
        acc = np.where(P[..., 1] < floor, -1.0, acc)
    edge = np.zeros(acc.shape, bool)
    edge[[0, -1], :, :] = edge[:, [0, -1], :] = edge[:, :, [0, -1]] = True
    acc = np.where(edge, -1.0, acc)
    v, f, _, _ = measure.marching_cubes(ndimage.gaussian_filter(acc, blur), 0.0, spacing=(vox,) * 3)
    v = v + lo
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    if np.einsum('ij,ij->i', (a + b + c) / 3 - v.mean(0), np.cross(b - a, c - a)).sum() < 0:
        f = f[:, ::-1]
    return v, f


def fib_dirs(n, seed):
    out = []
    for i in range(n):
        y = 1 - 2 * (i + 0.5) / n
        r = math.sqrt(max(1 - y * y, 0))
        th = math.pi * (3 - math.sqrt(5)) * i + seed
        out.append([r * math.cos(th), y, r * math.sin(th)])
    return np.array(out)


def on_dome(d):
    """The dome's surface point along direction d (from its centre, in metres) and its normal."""
    d = norm(np.asarray(d, float))
    s = 1.0 / np.linalg.norm(d / SH_R)
    p = SH_C + d * s
    return p, norm(d / SH_R ** 2)


def rim_y(P):
    """The shell rim's height over each point (vectorised geodeback_rig.rim_y): the arches over the neck and legs."""
    b = np.degrees(np.arctan2(P[..., 0] - SH_C[0], P[..., 2] - SH_C[2]))
    best = np.zeros(P.shape[:-1], np.float32)
    for bear, ht, w in G.ARCHES:
        d = np.abs((b - bear + 180) % 360 - 180)
        best = np.maximum(best, np.where(d < w, ht * np.cos(np.pi / 2 * np.minimum(d / w, 1)) ** 1.2, 0))
    return FLOOR + best


def shell_seeds(kind):
    """Directions (in the dome's unit space) of the plates' middles, and each plate's lift."""
    rng = np.random.default_rng(4)
    if kind == 'stones' or kind == 'boulders':
        n = 90 if kind == 'stones' else 45
        d = norm_rows(fib_dirs(n, 0.3) + rng.normal(0, 0.09 if n > 60 else 0.12, (n, 3)))
        d = d[d[:, 1] > -0.55]
        lift = rng.uniform(0.06, 0.13, len(d))
        return d, lift
    # a tortoise's scutes: five down the spine, four each side, a ring of marginals round the rim
    ds, lift = [], []
    for i, z in enumerate(np.linspace(0.62, -0.72, 5)):
        ds.append([0.0, math.sqrt(1 - z * z), z])
        lift.append(0.2 if kind == 'ridged' else 0.14)
    for s in (1, -1):
        for z in np.linspace(0.62, -0.66, 4):
            y = 0.2
            x = math.sqrt(max(1 - y * y - z * z, 0.05))
            ds.append([s * x, y, z])
            lift.append(0.16 if kind == 'ridged' else 0.13)
    for i in range(22):
        a = math.tau * (i + 0.5) / 22
        ds.append([math.sin(a) * 0.93, -0.45, math.cos(a) * 0.93])
        lift.append(0.1)
    return norm_rows(np.array(ds, float)), np.array(lift)


def norm_rows(a):
    return a / np.linalg.norm(a, axis=1, keepdims=True)


def build_shell(o, M):
    """The shell, its plastron and (for the crown and cluster) the geode's crater, one rigid mesh."""
    kind, cryst = o['shell'], o['crystals']
    vox = 0.075 if o['surface'] == 'chunky' else 0.03
    g = Grid((-1.75, 0.45, -2.05), (1.75, 2.75, 1.75), vox)
    q = (g.P - SH_C) / SH_R
    ql = np.linalg.norm(q, axis=-1)
    u = q / np.maximum(ql, 1e-6)[..., None]
    seeds, lift = shell_seeds(kind)
    dots = np.tensordot(u, seeds.T.astype(np.float32), axes=1)          # (..., K)
    top2 = -np.partition(-dots, 1, axis=-1)[..., :2]
    first = dots.argmax(-1)
    w = top2[..., 0] - top2[..., 1]                                       # 0 on a seam, larger inside a plate
    if kind == 'scutes':
        prof = np.floor(np.clip(w / 0.09, 0, 1) * 3.0) / 3.0               # three growth-ring terraces
        prof = 0.25 + 0.75 * prof
        prof = np.where(w < 0.02, 0.0, prof)
    elif kind == 'ridged':
        prof = np.clip(w / 0.16, 0, 1) ** 0.8                              # each scute peaked like a pyramid
        prof = np.where(w < 0.02, 0.0, 0.3 + 0.7 * prof)
    else:
        prof = sstep(np.clip(w / 0.05, 0, 1), 0.0, 1.0) * (1.0 + 0.25 * np.sin(13 * u[..., 0] + 7 * u[..., 2]) *
                                                              np.sin(11 * u[..., 1] + 3 * u[..., 0]))
        prof = np.where(w < 0.012, 0.0, prof)
    scale = 1.0 + lift[first] * prof
    rmin = SH_R.min()
    dome = (1.0 - ql / scale) * rmin
    g.add('dome', dome)
    g.add('plastron', g.blob((0, 0.72, -0.12), (1.18, 0.14, 1.42)))
    if kind == 'boulders':
        rng = np.random.default_rng(9)
        for i in range(11):
            a = math.tau * (i + 0.5) / 11 + rng.uniform(-0.1, 0.1)
            if abs(((math.degrees(a) + 180) % 360) - 180) < 22:            # leave the neck's opening clear
                continue
            p = SH_C + np.array([math.sin(a) * SH_R[0] * 1.04, 0.0, math.cos(a) * SH_R[2] * 1.04])
            p[1] = 0.95
            r = rng.uniform(0.42, 0.52)
            g.add('boulder', g.blob(p, (r, r * 0.9, r)))
    acc = g.field(0.04)
    acc = np.minimum(acc, (g.P[..., 1] - rim_y(g.P)) * 2.0 + np.where(np.abs(g.P[..., 0]) < 1.2, 0, 0))
    acc = np.maximum(acc, g.parts['plastron'])                         # the belly plate stays under the openings
    crater = None
    if cryst in ('crown', 'cluster'):
        gp, gn = on_dome(GEODE_D)
        cr = 0.62 if cryst == 'crown' else 0.78
        crater = (gp + gn * 0.28, cr)
        acc = np.minimum(acc, -g.blob(crater[0], (cr, cr, cr)))
    v, f = surface_of(acc, g.lo, vox)
    own = g.owners(v)
    # the seam field at each vertex, for colouring
    qv = (v - SH_C) / SH_R
    uv = qv / np.linalg.norm(qv, axis=1, keepdims=True)
    dv = uv @ seeds.T
    t2 = -np.partition(-dv, 1, axis=1)[:, :2]
    wv = t2[:, 0] - t2[:, 1]
    m = Mesh('Shell', 0.02, smooth=o['surface'] != 'chunky')
    for t in f:
        pa, pb, pc = v[t]
        mid = (pa + pb + pc) / 3
        nz = norm(np.cross(pb - pa, pc - pa))
        oo = [own[i] for i in t]
        if crater is not None and np.linalg.norm(mid - crater[0]) < crater[1] + 0.06 and \
                nz @ norm(crater[0] - mid) > 0.2:
            mat = M['bowl']
        elif nz[1] < -0.55 and mid[1] < 1.1:
            mat = M['under']
        elif 'boulder' in oo:
            mat = M['stone']
        elif wv[t].mean() < (0.02 if kind in ('scutes', 'ridged') else 0.012) and 'plastron' not in oo:
            mat = M['seam']
        else:
            mat = M['stone']
        m.ptri(mat, pa, pb, pc)
    return m


# ===================================================================== flesh: neck, head, legs, tail
class Scaled:
    """A grid seen through a scale about a point: the turtle-family heads are modelled at one size, shown bigger."""

    def __init__(self, g, o, k):
        self.g, self.o, self.k = g, np.asarray(o, float), k
        self.cuts = g.cuts

    def p(self, q):
        return self.o + (np.asarray(q, float) - self.o) * self.k

    def blob(self, c, r):
        return self.g.blob(self.p(c), np.asarray(r, float) * self.k)

    def capsule(self, a, b, ra, rb):
        return self.g.capsule(self.p(a), self.p(b), ra * self.k, rb * self.k)

    def add(self, name, f):
        self.g.add(name, f)


def head_parts(g, kind, ex, M):
    """Adds the head's parts to the flesh grid g, and its rigid bits (eyes, teeth, horns) to ex."""
    if kind != 'skull':
        g = Scaled(g, HEAD_O + [0, 0, 0.15], 1.28 if kind != 'snapper' else 1.15)
        sp, K = g.p, g.k
    if kind == 'skull':
        def f(p):                                        # the husk skull, modelled long, tucked in at 0.9
            return HEAD_O + (np.array(p, float) - np.array([0.0, 0.9, 1.85])) * 0.9 + np.array([0, 0, 0.05])
        g.add('bone', g.blob(f((0, 0.84, 2.2)), np.array((0.36, 0.3, 0.42)) * 0.9))
        g.add('bone', g.capsule(f((0, 0.8, 2.3)), f((0, 0.62, 2.95)), 0.2, 0.055))
        g.add('bone', g.capsule(f((0, 0.64, 2.92)), f((0, 0.42, 3.0)), 0.07, 0.014))
        g.add('bone', g.capsule(f((0, 1.12, 1.95)), f((0, 1.0, 2.55)), 0.07, 0.045))
        for s in (1, -1):
            g.add('bone', g.capsule(f((s * 0.08, 1.06, 2.5)), f((s * 0.34, 1.0, 2.25)), 0.063, 0.045))
            g.add('bone', g.capsule(f((s * 0.3, 0.86, 2.0)), f((s * 0.24, 0.7, 2.55)), 0.055, 0.036))
            g.cuts.append(g.blob(f((s * 0.2, 0.92, 2.42)), (0.1, 0.09, 0.11)))
            g.add('void', g.blob(f((s * 0.18, 0.92, 2.36)), (0.08, 0.08, 0.08)))
            G.crystal(ex, M['eye'], f((s * 0.17, 0.91, 2.33)), np.array([0, 0, 1.0]), 0.02, 0.04, 0)
        g.add('bone', g.capsule(f((0, 0.56, 2.15)), f((0, 0.3, 2.8)), 0.11, 0.045))
        for s in (1, -1):
            g.add('bone', g.capsule(f((s * 0.22, 0.66, 2.0)), f((s * 0.06, 0.32, 2.75)), 0.045, 0.027))
        for t in np.linspace(0.1, 0.9, 6):
            for s in (1, -1):
                z = 2.35 + 0.55 * t
                x = s * (0.17 * (1 - t) + 0.04)
                G.spike(ex, M['bone'], f((x, 0.6 - 0.18 * t + 0.02, z)), (0, -1, 0.1), 0.022, 0.1, 4)
        for j, d in enumerate(((0.3, 0.8, -0.6), (-0.3, 0.8, -0.6), (0, 1, -0.3))):
            G.crystal(ex, M['crys'], f((0, 0.92, 2.1)), norm(np.array(d)), 0.042, 0.3 - 0.04 * j, j)
        return
    if kind in ('turtle', 'helm'):
        c = HEAD_O + np.array([0, 0.04, 0.38])
        g.add('skin', g.blob(c, (0.3, 0.27, 0.4)))
        g.add('skin', g.capsule(c + [0, -0.02, 0.1], c + [0, -0.08, 0.42], 0.22, 0.14))       # the snout
        g.add('skin', g.blob(c + [0, -0.17, 0.12], (0.22, 0.12, 0.3)))                         # the throat
        g.add('horn', g.capsule(c + [0, 0.02, 0.4], c + [0, -0.1, 0.62], 0.13, 0.05))          # the upper beak
        g.add('horn', g.capsule(c + [0, -0.1, 0.62], c + [0, -0.24, 0.6], 0.05, 0.015))         # its hook
        g.add('horn', g.capsule(c + [0, -0.18, 0.34], c + [0, -0.2, 0.5], 0.09, 0.04))          # the lower beak
        for s in (1, -1):
            e = c + [s * 0.2, 0.08, 0.22]
            g.add('skin', g.capsule(e + [-s * 0.08, 0.1, -0.06], e + [s * 0.05, 0.08, 0.08], 0.07, 0.05))  # brow
            g.cuts.append(g.blob(e, (0.065, 0.055, 0.06)))
            ex.ellipsoid(M['eye'], 0.045 * K, 0.04 * K, 0.045 * K, 8, 5, G.at(np.eye(4), sp(e + [s * 0.005, -0.005, 0.0])))
        if kind == 'helm':
            g.add('helm', g.blob(c + [0, 0.17, 0.02], (0.36, 0.17, 0.46)))                       # a stone cap
            g.add('helm', g.capsule(c + [-0.3, 0.14, 0.3], c + [0.3, 0.14, 0.3], 0.09, 0.09))   # its brow visor
            for s in (1, -1):
                G.crystal(ex, M['crys'], sp(c + [s * 0.2, 0.26, -0.05]), norm(np.array([s * 0.5, 0.8, -0.5])),
                          0.06 * K, 0.42 * K, s)
                G.crystal(ex, M['crys'], sp(c + [s * 0.12, 0.3, 0.12]), norm(np.array([s * 0.3, 1.0, -0.2])),
                          0.04 * K, 0.26 * K, s + 2)
        return
    if kind == 'snapper':
        c = HEAD_O + np.array([0, 0.0, 0.42])
        g.add('skin', g.blob(c, (0.4, 0.25, 0.46)))
        for s in (1, -1):                                 # cheek knobs and a bumpy top
            g.add('skin', g.blob(c + [s * 0.3, -0.04, -0.05], (0.13, 0.13, 0.15)))
        rng = np.random.default_rng(3)
        for _ in range(12):
            p = c + [rng.uniform(-0.25, 0.25), 0.2, rng.uniform(-0.25, 0.3)]
            g.add('skin', g.blob(p, (0.06, 0.05, 0.06)))
        g.add('horn', g.capsule(c + [0, 0.02, 0.3], c + [0, -0.02, 0.62], 0.2, 0.08))          # upper jaw
        g.add('horn', g.capsule(c + [0, -0.02, 0.62], c + [0, -0.2, 0.66], 0.08, 0.02))        # the hook
        g.add('horn', g.capsule(c + [0, -0.24, 0.18], c + [0, -0.4, 0.55], 0.16, 0.06))        # lower jaw, open
        g.cuts.append(g.capsule(c + [0, -0.13, 0.25], c + [0, -0.2, 0.75], 0.07, 0.1))         # the gape
        g.add('void', g.capsule(c + [0, -0.12, 0.2], c + [0, -0.18, 0.4], 0.06, 0.05))
        for t in np.linspace(0.0, 1.0, 5):
            for s in (1, -1):
                z = c[2] + 0.32 + 0.26 * t
                x = s * 0.13 * (1 - 0.6 * t)
                G.crystal(ex, M['crys'], sp(np.array([x, c[1] - 0.08 - 0.02 * t, z])), np.array([0, -1, 0.2]),
                          0.022 * K, 0.09 * K, 0)
                G.crystal(ex, M['crys'], sp(np.array([x, c[1] - 0.24 - 0.12 * t, z - 0.04])), np.array([0, 1, 0.2]),
                          0.02 * K, 0.08 * K, 0)
        for s in (1, -1):
            e = c + [s * 0.24, 0.17, -0.12]
            ex.ellipsoid(M['eye'], 0.035 * K, 0.03 * K, 0.035 * K, 8, 5, G.at(np.eye(4), sp(e)))
            g.add('skin', g.capsule(e + [-s * 0.06, 0.06, -0.04], e + [s * 0.05, 0.05, 0.06], 0.045, 0.035))


def leg_parts(g, kind, ex, M):
    rng = np.random.default_rng(41)
    for k, (hip, _, foot) in G.LEGS.items():
        rh, rf = (0.3, 0.34) if k[0] == 'F' else (0.28, 0.31)
        out = np.array([np.sign(hip[0]), 0.0, 0.0])
        bow = {'sprite': 0.22, 'greaves': 0.1, 'crystal': 0.14}.get(kind, 0.12)
        knee = hip * 0.45 + foot * 0.55 + out * bow
        r_scale = {'sprite': 1.15, 'greaves': 0.78}.get(kind, 1.0)
        rh_, rf_ = rh * r_scale, rf * r_scale
        g.add('leg', g.capsule(hip, knee, rh_, rh_ * 1.05))
        g.add('leg', g.capsule(knee, foot + [0, 0.2, 0], rh_ * 1.05, rf_))
        g.add('leg', g.capsule(foot + [0, 0.02, 0], foot + [0, 0.22, 0], rf_ * 1.05, rf_ * 1.02))
        # folds of skin filling the shell's opening
        oo = norm(np.array([hip[0], 0.0, hip[2] - SH_C[2]]))
        g.add('leg', g.blob(hip + oo * 0.02 + [0, 0.04, 0], (0.36, 0.28, 0.36)))
        if kind in ('scaly', 'crystal'):
            for t_ in np.linspace(0.12, 0.9, 7):
                ax = hip + (knee - hip) * min(t_ * 2, 1) if t_ < 0.5 else knee + (foot + [0, 0.2, 0] - knee) * (t_ * 2 - 1)
                for j_ in range(9):
                    a = math.tau * (j_ + 0.5 * (int(t_ * 10) % 2)) / 9 + rng.uniform(-0.15, 0.15)
                    c = ax + np.array([math.cos(a), 0.0, math.sin(a)]) * rh_ + [0, rng.uniform(-0.03, 0.03), 0]
                    g.add('leg', g.blob(c, np.array([0.12, 0.09, 0.12]) * rng.uniform(0.8, 1.15)))
            if kind == 'scaly':
                for t_ in (0.25, 0.45, 0.65):
                    ax = hip + (knee - hip) * min(t_ * 2, 1) if t_ < 0.5 else knee + (foot - knee) * (t_ * 2 - 1)
                    g.add('leg', g.capsule(ax + out * rh_ * 0.8, ax + out * (rh_ + 0.13) + [0, -0.06, 0], 0.065,
                                           0.015))
            else:                                         # crystals out of the elbow and the forearm
                for j in range(3):
                    d = norm(out * 0.9 + np.array([0, 0.7, 0]) + rng.normal(0, 0.3, 3))
                    G.crystal(ex, M['crys'], knee + out * rh_ * 0.7, d, rng.uniform(0.05, 0.08),
                              rng.uniform(0.28, 0.48), j)
                for j in range(2):
                    p = knee * 0.5 + foot * 0.5 + out * rh_ * 0.8 + [0, 0.1, 0]
                    G.crystal(ex, M['crys'], p, norm(out + rng.normal(0, 0.4, 3)), 0.04, rng.uniform(0.16, 0.26), j)
        elif kind == 'greaves':
            for t_ in (0.18, 0.4, 0.62, 0.82):                 # stone bands round the leg, like the shell
                ax = hip + (knee - hip) * min(t_ * 2, 1) if t_ < 0.5 else knee + (foot + [0, 0.2, 0] - knee) * (t_ * 2 - 1)
                for j_ in range(7):
                    a = math.tau * (j_ + 0.5 * (int(t_ * 10) % 2)) / 7
                    c = ax + np.array([math.cos(a), 0.0, math.sin(a)]) * rh_ * 0.95
                    g.add('greave', g.blob(c, (0.13, 0.08, 0.13)))
            g.add('greave', g.blob(knee + out * rh_ * 0.6 + [0, 0.02, 0.05], (0.17, 0.17, 0.17)))
        fwd = norm(foot - hip * [1, 0, 1] + [0, 0, 0.6])
        side = np.cross([0, 1, 0], fwd)
        for i, s in enumerate((-1, 0, 1)):
            base = foot + fwd * rf_ * 0.85 + side * s * rf_ * 0.55 + [0, 0.07, 0]
            if kind in ('sprite', 'greaves'):                  # long, curved claws
                ex.tube(M['horn'], [base, base + fwd * 0.16 + [0, 0.0, 0], base + fwd * 0.28 + [0, -0.07, 0]],
                        [0.06, 0.045, 0.0], 5)
            else:
                g.add('toe', g.blob(base, (0.08, 0.07, 0.08)))


def build_flesh(o, M, ex):
    vox = 0.08 if o['surface'] == 'chunky' else 0.033
    g = Grid((-1.85, -0.05, -2.2), (1.85, 1.75, 2.6), vox)
    g.add('skin', g.chain([(0, 0.95, 0.5), (0, 1.0, 0.92), (0, 1.03, 1.3)], [0.3, 0.27, 0.24]))  # the neck
    g.add('skin', g.blob((0.0, 0.98, 1.0), (0.34, 0.3, 0.3)))                                      # its folds
    g.add('skin', g.capsule((0, 0.66, -1.5), (0, 0.32, -1.98), 0.17, 0.03))                       # the tail
    g.add('skin', g.blob((0, 0.82, -0.12), (1.05, 0.22, 1.3)))                                     # body in the shell
    head_parts(g, o['head'], ex, M)
    leg_parts(g, o['legs'], ex, M)
    acc = g.field(0.035 if o['head'] == 'skull' else 0.05)
    v, f = surface_of(acc, g.lo, vox, floor=0.0, P=g.P, blur=0.6)
    own = g.owners(v)
    mats = {'skin': M['skin'], 'leg': M['skin'], 'bone': M['bone'], 'void': M['void'], 'horn': M['horn'],
            'toe': M['horn'], 'helm': M['stone'], 'greave': M['stone']}
    if o['head'] == 'skull':
        mats['skin'] = M['skin']
    m = Mesh('Flesh', 0.02, smooth=o['surface'] != 'chunky')
    for t in f:
        oo = [own[i] for i in t]
        key = max(set(oo), key=oo.count)
        m.ptri(mats.get(key, M['skin']), *v[t])
    return m


# ===================================================================== crystals
def build_crystals(o, M, ex):
    kind = o['crystals']
    rng = np.random.default_rng(5)
    gp, gn = on_dome(GEODE_D)
    tx = norm(np.cross(gn, [0, 0, 1.0]))
    ty = np.cross(gn, tx)
    if kind == 'crown':
        for i in range(9):
            if i == 0:
                off, lean, ln, r = np.zeros(3), 0.0, 0.95, 0.18
            else:
                a = math.tau * (i - 1) / 8 + rng.uniform(-0.25, 0.25)
                off = (math.cos(a) * tx + math.sin(a) * ty) * 0.62 * rng.uniform(0.38, 0.62)
                lean, ln, r = 0.55, rng.uniform(0.5, 0.8), rng.uniform(0.11, 0.15)
            d = norm(gn + (norm(off) * lean if np.linalg.norm(off) > 0 else 0) + rng.normal(0, 0.08, 3))
            G.crystal(ex, M['crys'], gp + off - gn * 0.12, d, r, ln, i)
    elif kind == 'cluster':
        for i, (a, rad, lean, ln, r) in enumerate(((0, 0, 0, 1.55, 0.3), (0.4, 0.42, 0.45, 1.15, 0.24),
                                                    (2.4, 0.4, 0.5, 1.05, 0.22), (4.3, 0.42, 0.42, 1.2, 0.25),
                                                    (5.5, 0.3, 0.7, 0.75, 0.18))):
            off = (math.cos(a) * tx + math.sin(a) * ty) * rad
            d = norm(gn + (norm(off) * lean if rad > 0 else 0))
            G.crystal(ex, M['crys'], gp + off - gn * 0.2, d, r, ln, i)
    elif kind == 'seams':
        spots = [(0.55, 0.7, 0.3), (-0.6, 0.65, -0.2), (0.15, 0.85, -0.55), (-0.35, 0.8, 0.5), (0.7, 0.45, -0.6)]
        for sd in spots:
            p, n_ = on_dome(np.array(sd) * SH_R)
            for j in range(6):
                d = norm(n_ * 1.3 + rng.normal(0, 0.45, 3))
                G.crystal(ex, M['crys'], p - n_ * 0.12 + rng.normal(0, 0.06, 3), d, rng.uniform(0.06, 0.11),
                          rng.uniform(0.4, 0.95), j)
            ex.ellipsoid(M['bowl'], 0.22, 0.12, 0.22, 8, 4, G.at(basis_from_y(n_), p - n_ * 0.04))
    elif kind == 'spine':
        for i, t in enumerate(np.linspace(0.0, 1.0, 7)):
            z = 0.75 - 1.6 * t
            p, n_ = on_dome(np.array([0.0, 1.0, z / 1.2]) * SH_R)
            h = 1.05 - 0.6 * t + (0.2 if i == 1 else 0)
            G.crystal(ex, M['crys'], p - n_ * 0.12, norm(n_ + [0, 0, -0.35]), 0.12 + 0.06 * (1 - t), h, i)
            for s in (1, -1):
                q = p + np.array([s * 0.26, -0.05, 0])
                G.crystal(ex, M['crys'], q - n_ * 0.1, norm(n_ + [s * 0.5, 0, -0.3]), 0.06, 0.35 * (1.2 - t), i + s)


def build_extras_ridged(o, M, ex):
    if o['shell'] != 'ridged':
        return
    rng = np.random.default_rng(8)
    for i, z in enumerate(np.linspace(0.62, -0.72, 5)):              # a keel spike on each spine scute
        if o['crystals'] in ('crown', 'cluster') and i == 1:
            continue
        p, n_ = on_dome(np.array([0.0, math.sqrt(1 - z * z), z]) * SH_R)
        G.spike(ex, M['stone'], p + n_ * 0.02, norm(n_ + [0, 0, -0.45]), 0.3, 0.85, 5)
    for s in (1, -1):                                                 # smaller ones on the side scutes
        for z in np.linspace(0.62, -0.66, 4):
            d = np.array([s * math.sqrt(max(1 - 0.2 ** 2 - z * z, 0.05)), 0.2, z])
            p, n_ = on_dome(norm(d) * SH_R)
            G.spike(ex, M['stone'], p + n_ * 0.02, norm(n_ + [0, 0.3, -0.4]), 0.2, 0.5, 5)
    for i in range(9):                                                # a serrated back rim
        a = math.pi + (i - 4) * 0.2
        p = SH_C + np.array([math.sin(a) * SH_R[0] * 1.02, 0.0, math.cos(a) * SH_R[2] * 1.02])
        p[1] = 0.85
        G.spike(ex, M['stone'], p, norm(np.array([math.sin(a), -0.5, math.cos(a)])), 0.18, 0.45, 4)


def build(name, out):
    o = dict(BASE)
    o.update(MOCKUPS[name])
    glb_kit.PX_PER_M = {'pixel': 40.0, 'chunky': 40.0}.get(o['surface'], 80.0)
    M = materials(PALETTES[o['palette']], o['surface'])
    ex = Mesh('Extras', 0.02)
    meshes = [build_shell(o, M), build_flesh(o, M, ex)]
    build_crystals(o, M, ex)
    build_extras_ridged(o, M, ex)
    meshes.append(ex)
    root = Node('Root')
    for m in meshes:
        root.add(Node(m.name, mesh=m))
    path = os.path.join(out, 'mk_%s.glb' % name)
    write_glb(path, root, (), smooth_tex=o['surface'] == 'smooth', indexed=True)
    print(path, sum(len(g[0]) // 3 for m in meshes for g in m.groups.values()), 'tris', flush=True)


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for n in (sys.argv[2:] or list(MOCKUPS)):
        build(n, out)
