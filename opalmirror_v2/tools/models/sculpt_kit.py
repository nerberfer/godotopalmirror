"""Sculpting kit: builds an enemy's body as one volume out of signed-distance parts, roughens it, thins it, unwraps it, paints
it in the model's own pixel ramps and skins it to a skeleton. The Opalbuster (opalbuster_body.py) is the worked example;
the way to use it is the enemy sculpting skill (.claude/skills/enemy-sculpting).

    s = Sculpt(vox, lo, hi, bones)      a voxel box in metres (x to the model's left, y up, z forward)
    s.blob / s.limb / s.rock_blob       masses and muscles, each belonging to a bone, melting together over `k` metres
    s.slab / s.claw / s.carve           stone plates laid on the surface, claws, creases
    s.hit(from, direction)              where a ray meets the surface: how plates and crystals are placed
    roughen(s, folds)                   cuts the relief (facets, cracks, pebbled hide, folds at the joints)
    finish(s, name, tris, density, outline, ramps=...)       the painted Mesh, its vertices and triangles
    weights(s, v, f, order)             the four bones each vertex follows

Needs numpy, scipy, scikit-image, Pillow and bpy.
"""
import math

import numpy as np
from PIL import Image
from scipy import ndimage
from skimage import measure

from glb_kit import Material, Mesh

VOX = 0.016                     # metres a voxel, for a body about 3 m tall; about half that for a face
K = 0.06                        # how softly the masses run together
DOMAIN = ((-1.75, -0.05, -0.8), (1.8, 3.3, 1.0))              # the box the relief's cells fill: covers the whole model


class Sculpt:
    """Signed-distance parts (metres, positive inside) on a grid, each worked out only in its own box."""
    def __init__(s, vox=VOX, lo=DOMAIN[0], hi=DOMAIN[1], bones=('Body',)):
        s.vox, s.lo = vox, np.array(lo, float)
        s.n = np.ceil((np.array(hi) - s.lo) / vox).astype(int) + 1
        s.acc = np.full(s.n, -0.3, np.float32)
        s.bone = {b: np.full(s.n, -0.3, np.float32) for b in bones}
        s.plate = np.zeros(s.n, np.uint8)          # 0 flesh, else the plate's number
        s.rock = np.zeros(s.n, bool)               # the clubs' crystal rubble
        s.horn = np.zeros(s.n, bool)               # the toes' claws
        s.stone_cell = STONE_CELL                  # how broad the stone's facets are
        s.grain = (1.0, 1.0)                       # how strong the stone's chips and the hide's pebbles are

    def box(s, lo, hi):
        a = np.clip(np.floor((np.asarray(lo) - s.lo) / s.vox).astype(int), 0, s.n)
        b = np.clip(np.ceil((np.asarray(hi) - s.lo) / s.vox).astype(int) + 1, 0, s.n)
        sl = tuple(slice(i, j) for i, j in zip(a, b))
        ax = [s.lo[i] + s.vox * np.arange(a[i], b[i]) for i in range(3)]
        return sl, np.stack(np.meshgrid(*ax, indexing='ij'), -1).astype(np.float32)

    @staticmethod
    def _smax(a, b, k):
        h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
        return a * (1 - h) + b * h + k * h * (1 - h)

    def _put(s, bone, sl, d, k):
        s.acc[sl] = s._smax(s.acc[sl], d, k)
        s.bone[bone][sl] = np.maximum(s.bone[bone][sl], d)

    def blob(s, bone, c, r, rot=None, k=K):
        c, r = np.asarray(c, float), np.asarray(r, float)
        m = r.max() + 2 * k
        sl, P = s.box(c - m, c + m)
        q = P - c
        if rot is not None:
            q = q @ rot
        a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
        s._put(bone, sl, np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min()), k)

    def limb(s, bone, pts, k=K):
        """A chain of tapering round segments: pts [(x, y, z, r)]."""
        for p, q in zip(pts, pts[1:]):
            a, b, ra, rb = np.array(p[:3], float), np.array(q[:3], float), p[3], q[3]
            m = max(ra, rb) + 2 * k
            sl, P = s.box(np.minimum(a, b) - m, np.maximum(a, b) + m)
            ab = b - a
            t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
            s._put(bone, sl, ra + (rb - ra) * t - np.linalg.norm(P - a - t[..., None] * ab, axis=-1), k)

    def claw(s, bone, pts):
        before = s.acc.copy()
        s.limb(bone, pts, 0.008)
        s.horn |= (s.acc > before + 1e-4) & (s.acc > -0.03)

    def rock_blob(s, bone, c, r, seed, k=0.02, n=16, stone=True, rot=None):
        """A lump with flat broken faces: a ball cut by random planes."""
        rng = np.random.default_rng(seed)
        c, r = np.asarray(c, float), np.asarray(r, float)
        m = r.max() * 1.15 + 2 * k
        sl, P = s.box(c - m, c + m)
        q = P - c
        if rot is not None:
            q = q @ rot
        i = np.arange(n) + 0.5
        ph, th = np.arccos(1 - 2 * i / n), math.pi * (1 + 5 ** 0.5) * i
        N = np.stack([np.cos(th) * np.sin(ph), np.sin(th) * np.sin(ph), np.cos(ph)], 1) + rng.normal(0, 0.2, (n, 3))
        N /= np.linalg.norm(N, axis=1, keepdims=True)
        d = np.full(q.shape[:3], 9.0, np.float32)
        for nn in N:
            d = np.minimum(d, rng.uniform(0.82, 1.0) - (q / r) @ nn)
        d = d * r.min()
        if stone:
            s.rock[sl] |= d > s.acc[sl] - 0.004
        s._put(bone, sl, d, k)

    def slab(s, bone, c, normal, size, thick, seed, sides=6, k=0.012, up=(0, 1, 0), depth=0.3, corners=0.18):
        """A plate of stone laid on the body: the body's own surface raised by `thick` inside an angular outline of
        half-sizes `size` (across, up) facing `normal`, with a groove cut round it."""
        rng = np.random.default_rng(seed)
        c, n = np.asarray(c, float), np.asarray(normal, float)
        n /= np.linalg.norm(n)
        u = np.cross(np.asarray(up, float), n); u /= np.linalg.norm(u)
        v = np.cross(n, u)
        m = max(size) * 1.3 + depth * 0.7 + 0.05
        sl, P = s.box(c - m, c + m)
        q = P - c
        a, b, w = (q @ u) / size[0], (q @ v) / size[1], q @ n
        edge = np.full(a.shape, 9.0, np.float32)
        off = rng.uniform(0, math.tau)
        for i in range(sides):
            th = off + math.tau * (i + rng.uniform(-corners, corners)) / sides
            edge = np.minimum(edge, rng.uniform(0.82, 1.05) - (a * math.cos(th) + b * math.sin(th)))
        edge = edge * min(size)
        edge = np.minimum(edge, depth - np.abs(w))
        acc = s.acc[sl]
        crown = np.clip(edge / 0.12, 0, 1)                      # thickest in the middle, bevelled at the rim
        top = np.minimum(acc + thick * (0.6 + 0.4 * crown), edge * 1.6)
        near = [b for b in s.bone if b[:3] != 'Tor' and b[-1] != bone[-1] or (b[:3], bone[:3]) in (('For', 'Leg'), ('Leg', 'For'))]
        near = [s.bone[b][sl] for b in near if b != bone and b != 'Hips']
        if bone != 'Hips' and near:
            other = np.max(near, 0)
            top = np.where(other > s.bone[bone][sl], -0.3, top)       # not onto the arm that hangs beside a leg
        cut = 0.03 * (1 - np.abs(edge + 0.012) / 0.03).clip(0, 1) * (np.abs(w) < depth - 0.02)
        new = np.maximum(acc - cut, top)
        s.plate[sl] = np.where((top > acc - cut) & (top > -0.05), seed % 250 + 1, s.plate[sl])
        s.acc[sl] = new
        s.bone[bone][sl] = np.maximum(s.bone[bone][sl], top)

    def carve(s, pts, r, k=0.02):
        """A crease along a polyline."""
        for p, q in zip(pts, pts[1:]):
            a, b = np.array(p, float), np.array(q, float)
            m = r + 2 * k
            sl, P = s.box(np.minimum(a, b) - m, np.maximum(a, b) + m)
            t = np.clip(((P - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
            d = r - np.linalg.norm(P - a - t[..., None] * (b - a), axis=-1)
            s.acc[sl] = -s._smax(-s.acc[sl], d, k)

    def sample(s, grid, p, order=1):
        return ndimage.map_coordinates(grid, ((np.asarray(p) - s.lo) / s.vox).T, order=order, mode='nearest')

    def hit(s, a, d, far=3.0, bone=None):
        """Where a ray from outside first meets the body (or only this bone's part of it), and the surface's normal there."""
        d = np.asarray(d, float) / np.linalg.norm(d)
        t = np.arange(0, far, s.vox / 2)
        P = np.asarray(a, float) + t[:, None] * d
        i = np.nonzero(s.sample(s.acc if bone is None else s.bone[bone], P) > 0)[0]
        if not len(i):
            return None, None
        p = P[i[0]]
        return p, s.normal(p[None])[0]

    def normal(s, p, h=0.02):
        g = np.stack([s.sample(s.acc, p + h * e) - s.sample(s.acc, p - h * e) for e in np.eye(3)], 1)
        return -g / np.maximum(np.linalg.norm(g, axis=1, keepdims=True), 1e-9)


# ===================================================================== the skin's relief
# Three sizes, each fainter than the one above, with calm patches between: what is big enough is cut into the sculpt, and
# all of it is painted.
STONE_CELL, CHIP_CELL, HIDE_CELL = 0.17, 0.06, 0.066         # metres across: plate facets, chips along them, hide pebbles
_CELLS = {}


def cells(p, size, seed):
    """The two nearest of a field of scattered points: (how far inside its cell, 0 at the border, the cell's number, the
    offset from its middle), in metres."""
    from scipy.spatial import cKDTree
    if (size, seed) not in _CELLS:
        rng = np.random.default_rng(seed)
        ax = [np.arange(a - 0.3, b + 0.3, size) for a, b in zip(*DOMAIN)]
        g = np.stack(np.meshgrid(*ax, indexing='ij'), -1).reshape(-1, 3)
        g = g + rng.uniform(-0.45, 0.45, g.shape) * size
        _CELLS[(size, seed)] = (cKDTree(g), g)
    tree, g = _CELLS[(size, seed)]
    d, i = tree.query(p, k=2, workers=-1)
    return (d[:, 1] - d[:, 0]) / 2, i[:, 0], p - g[i[:, 0]]


def _smooth_noise(p, size, seed):
    return ndimage.map_coordinates(_noise(seed, 1.6), (p / (size / 3)).T % 64, order=1, mode='grid-wrap')


def relief(p, stone, fine=True, folds=(), scale=1.0, cell=None, grain=(1.0, 1.0)):
    """How far the surface stands out (metres) at points `p`, on stone or on hide, and how deep in a crack each is (0..1).
    `fine`: with what is too small to cut (it is only painted). `scale` shrinks it all, for the face;
    `cell`: metres across a facet of stone; `grain`: how strong its chips and the hide's pebbles are."""
    p = np.asarray(p, float)
    q = (p + 0.02 * scale * np.stack([_smooth_noise(p, 0.12 * scale, 40 + i) for i in range(3)], 1)) / scale   # no straight lines
    calm = np.clip(0.75 + 0.45 * _smooth_noise(p, 0.5 * scale, 50), 0.4, 1)
    h, crack = np.zeros(len(p)), np.zeros(len(p))
    a = stone
    if a.any():
        e, i, off = cells(q[a], cell or STONE_CELL, 61)
        rng = np.random.default_rng(62)
        tilt = rng.normal(0, 0.17, (int(i.max()) + 1, 3))[i]                     # each facet leans its own way
        f = np.clip((off * tilt).sum(1), -0.02, 0.02)
        c = np.clip(1 - e / 0.011, 0, 1)
        f -= 0.018 * c
        if fine:
            e2, i2, off2 = cells(q[a], CHIP_CELL, 63)
            broke = (np.random.default_rng(64).random(int(i2.max()) + 1) < 0.45)[i2] * calm[a] * grain[0]
            tilt2 = np.random.default_rng(65).normal(0, 0.3, (int(i2.max()) + 1, 3))[i2]
            f += broke * np.clip((off2 * tilt2).sum(1), -0.008, 0.008) - 0.006 * broke * np.clip(1 - e2 / 0.006, 0, 1)
            c = np.maximum(c, 0.6 * broke * np.clip(1 - e2 / 0.006, 0, 1))
        h[a], crack[a] = f, c
    a = ~stone
    if a.any():
        n = np.zeros(int(a.sum()))
        fold = np.zeros(len(n))
        for c, ax, far, gap in folds:
            v = q[a] - np.array(c) / scale
            ax = np.array(ax, float) / np.linalg.norm(ax)
            along = v @ ax
            near = np.exp(-(np.linalg.norm(v, axis=1) / far) ** 2 * 1.6)
            w = np.abs(np.sin(math.pi * along / gap)) ** 0.6                     # rounded rolls, tight creases
            n += near * 0.024 * (w - 0.7)
            fold = np.maximum(fold, near * np.clip(1 - w * 2.2, 0, 1))
        if fine:
            e, i, off = cells(q[a], HIDE_CELL, 71)
            size = np.random.default_rng(72).uniform(0.4, 1.2, int(i.max()) + 1)[i]
            n += 0.012 * grain[1] * size * calm[a] * np.clip(e / 0.022, 0, 1) ** 0.6
            fold = np.maximum(fold, 0.7 * grain[1] * calm[a] * np.clip(1 - e / 0.008, 0, 1))
        else:
            e, i, off = cells(q[a], HIDE_CELL * 1.6, 73)                          # lumps big enough to catch the light
            n += 0.012 * grain[1] * calm[a] * np.clip(e / 0.035, 0, 1)
        h[a], crack[a] = n, fold
    return h * scale, crack


def roughen(s, folds=(), scale=1.0, amount=1.0):
    """Cuts the relief into the sculpt."""
    near = np.abs(s.acc) < 0.06
    i = np.argwhere(near)
    p = s.lo + i * s.vox
    h, _ = relief(p, (s.plate > 0)[near], False, folds, scale, s.stone_cell, s.grain)
    h[(s.rock | s.horn)[near]] = 0
    s.acc[near] += (h * amount).astype(np.float32)


# ===================================================================== the mesh and its paint
def skin(s, blur=0.6):
    a = ndimage.gaussian_filter(s.acc, blur)
    v, f, _, _ = measure.marching_cubes(a, 0.0, spacing=(s.vox,) * 3)
    v = v + s.lo
    A, B, C = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    if np.einsum('ij,ij->i', A, np.cross(B, C)).sum() < 0:
        f = f[:, ::-1]
    return v, f


def thin_and_unwrap(v, f, tris=18000):
    """Thins the skin to `tris` triangles and unwraps it: vertices, triangles, and a uv for each triangle's corners."""
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    me = bpy.data.meshes.new('b')
    me.from_pydata(v.tolist(), [], f.tolist())
    ob = bpy.data.objects.new('b', me)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    mod = ob.modifiers.new('d', 'DECIMATE')
    mod.ratio = tris / len(f)
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier='d')
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='SELECT')
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), margin_method='FRACTION', island_margin=0.004, area_weight=0.5, correct_aspect=False,
                             scale_to_bounds=False)
    bpy.ops.object.mode_set(mode='OBJECT')
    me = ob.data
    vv = np.empty(len(me.vertices) * 3); me.vertices.foreach_get('co', vv)
    ff = np.empty(len(me.loops), np.int32); me.loops.foreach_get('vertex_index', ff)
    uv = np.empty(len(me.loops) * 2); me.uv_layers.active.data.foreach_get('uv', uv)
    return vv.reshape(-1, 3), ff.reshape(-1, 3), uv.reshape(-1, 3, 2)


def texels(v, f, uv, density=72):
    """Every texel the triangles cover: the image's side, rows, columns, and where on the body each one is."""
    P, A = v[f], None
    area = np.linalg.norm(np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0]), axis=1).sum() / 2
    e, g = uv[:, 1] - uv[:, 0], uv[:, 2] - uv[:, 0]
    uva = np.abs(e[:, 0] * g[:, 1] - e[:, 1] * g[:, 0]).sum() / 2
    side = int(math.ceil(density * math.sqrt(area / uva) / 16) * 16)
    where = np.full((side, side, 3), np.nan, np.float32)
    past = np.full((side, side), np.inf, np.float32)        # how far outside its triangle each texel is: the nearest one has it
    for t, q in zip(uv * side, P):
        lo = np.maximum(np.floor(t.min(0) - 1).astype(int), 0)
        hi = np.minimum(np.ceil(t.max(0) + 1).astype(int), side)
        xs, ys = np.meshgrid(np.arange(lo[0], hi[0]) + 0.5, np.arange(lo[1], hi[1]) + 0.5)
        d0, d1 = t[1] - t[0], t[2] - t[0]
        det = d0[0] * d1[1] - d0[1] * d1[0]
        if abs(det) < 1e-9:
            continue
        b = ((xs - t[0, 0]) * d1[1] - (ys - t[0, 1]) * d1[0]) / det
        c = ((ys - t[0, 1]) * d0[0] - (xs - t[0, 0]) * d0[1]) / det
        size = 0.75 / math.sqrt(abs(det))                       # a little past the edge, so no texel is missed
        ok = (b >= -size) & (c >= -size) & (b + c <= 1 + size)
        out = np.maximum(np.maximum(np.maximum(-b, -c), b + c - 1), 0) * math.sqrt(abs(det))
        iy, ix = np.nonzero(ok)
        u, w = np.maximum(b[ok], 0), np.maximum(c[ok], 0)       # (one past the edge is painted as the edge: further out is thin air)
        over = np.maximum(u + w, 1)
        w = q[0] + (u / over)[:, None] * (q[1] - q[0]) + (w / over)[:, None] * (q[2] - q[0])
        r, k = lo[1] + iy, lo[0] + ix
        put = out[ok] < past[r, k]
        where[r[put], k[put]], past[r[put], k[put]] = w[put], out[ok][put]
    return side, where


def _noise(seed, sigma, n=64):
    a = ndimage.gaussian_filter(np.random.default_rng(seed).random((n, n, n)), sigma, mode='wrap')
    return (a - a.mean()) / a.std()


def paint(s, where, ramps, folds=(), scale=1.0, low=True, dark=None, lift=0.0, zones=None, sun=(-0.42, 0.8, 0.42)):
    """The skin's colours, a texel at a time, out of the sculpt. `dark`: fn(points) -> how far inside the mouth (0..1).
    `ramps`: {'skin', 'rock', 'horn', 'gum'}: each a list of colours from dark to light (only the ones the sculpt uses).
    `zones`: fn(points, normals) -> [(ramp's name, which points take it)], for a belly or warts in colours of their own."""
    side = where.shape[0]
    has = ~np.isnan(where[..., 0])
    p = where[has].astype(float)
    n = s.normal(p, 1.9 * s.vox)
    k = s.vox / VOX
    fine = ndimage.gaussian_filter(s.acc, 0.8)
    small = ndimage.gaussian_filter(fine, 2.0) - fine                              # > 0 in a crease a few cm wide
    broad = ndimage.gaussian_filter((s.acc > 0).astype(np.float32), 7.0)           # how walled in a spot is
    cre = s.sample(small, p) / (0.004 * k)
    shut = s.sample(broad, p + n * 3 * s.vox)
    rng = np.random.default_rng(1)
    grain = rng.normal(0, 1, len(p))
    blot = _smooth_noise(p, 0.3 * scale, 2)
    i = np.clip(np.round((p - n * 0.6 * s.vox - s.lo) / s.vox).astype(int), 0, s.n - 1)
    at = lambda g: g[i[:, 0], i[:, 1], i[:, 2]]
    plate, rock, horn = at(s.plate), at(s.rock), at(s.horn) & ~at(s.rock)
    L = np.array(sun)                                                              # where the painted light comes from
    light = n @ L
    # the relief, lit from above: its faces turned to the light are pale, the far sides and the cracks dark
    T = L - n * light[:, None]
    T /= np.maximum(np.linalg.norm(T, axis=1, keepdims=True), 1e-6)
    step = 0.011 * scale
    h0, crack = relief(p, plate > 0, True, folds, scale, s.stone_cell, s.grain)
    h1, _ = relief(p + T * step, plate > 0, True, folds, scale, s.stone_cell, s.grain)
    lit = np.clip((h0 - h1) / step, -0.9, 0.9)
    val = 2.8 + lift + 1.5 * light
    if low:
        val -= 1.4 * np.clip((1.9 - p[:, 1]) / 1.9, 0, 1)                          # dark legs under a lit back
    val += np.where(plate > 0, 2.2 + (plate.astype(int) * 37 % 7) / 7 * 0.7, 0)
    val -= np.clip(cre, -1.1, 2.6) * 1.0
    val -= np.clip((shut - 0.36) / 0.2, 0, 1) * 2.2
    val += np.where(plate > 0, 3.0, 2.6) * lit - np.where(plate > 0, 2.6, 1.7) * crack
    pit = _smooth_noise(p, 0.05 * scale, 5)
    val -= np.where((plate > 0) & (pit > 1.9), 1.6, 0)                             # pits in the stone
    val += 0.4 * blot + 0.2 * grain
    out = np.array(ramps['skin'])[np.clip(np.round(val), 0, len(ramps['skin']) - 1).astype(int)]
    for name, on in zones(p, n) if zones else []:
        out[on] = np.array(ramps[name])[np.clip(np.round(val), 0, len(ramps[name]) - 1).astype(int)][on]
    if rock.any():
        rv = 2.4 + 1.9 * light - np.clip(cre, -1.2, 2.4) * 0.8 + 0.4 * blot + 0.35 * _smooth_noise(p, 0.07, 6) + 0.2 * grain
        out[rock] = np.array(ramps['rock'])[np.clip(np.round(rv), 0, len(ramps['rock']) - 1).astype(int)][rock]
    if horn.any():
        hv = 2.0 + 1.6 * light + 0.45 * _smooth_noise(p * (1, 0.3, 1), 0.04, 7) + 0.15 * grain - np.clip(cre, 0, 2)
        out[horn] = np.array(ramps['horn'])[np.clip(np.round(hv), 0, len(ramps['horn']) - 1).astype(int)][horn]
    if dark is not None:
        m = dark(p)
        gv = np.clip(np.round(2.6 - 3.2 * m + 0.5 * blot + 0.2 * grain), 0, len(ramps['gum']) - 1).astype(int)
        out[m > 0] = np.array(ramps['gum'])[gv][m > 0]
    img = np.zeros((side, side, 3), np.uint8)
    img[has] = out
    idx = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)
    return Image.fromarray(img[idx[0], idx[1]])


def weights(s, v, f, order, soft=0.035, kin=None):
    """Four bones and their shares for every vertex: the bones whose own shapes it is deepest in or nearest to,
    evened out along the skin so a joint bends over a hand's width. `kin`: the pairs of bones that may share a vertex."""
    d = np.stack([s.sample(s.bone[b], v) for b in s.bone], 1)
    w = np.exp((d - d.max(1, keepdims=True)) / soft)
    names = list(s.bone)
    if kin is not None:
        ok = np.array([[a == b or (a, b) in kin or (b, a) in kin for b in names] for a in names])
        lead = d.argmax(1)
        w *= ok[lead]
    w /= w.sum(1, keepdims=True)
    import scipy.sparse as sp
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    n = len(v)
    A = sp.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (n, n)).tocsr()
    A.data[:] = 1
    D = sp.diags(1 / np.maximum(np.asarray(A.sum(1)).ravel(), 1))
    for _ in range(4):
        w = 0.5 * w + 0.5 * (D @ A @ w)
    if kin is not None:
        w *= ok[lead]
        w /= w.sum(1, keepdims=True)
    top = np.argsort(-w, 1)[:, :4]
    ww = np.take_along_axis(w, top, 1)
    return np.array([order.index(b) for b in s.bone])[top], ww / ww.sum(1, keepdims=True), w


def finish(s, name, tris, density, outline, **kw):
    """A sculpt thinned, unwrapped and painted: its Mesh, vertices and triangles."""
    v, f, uv = thin_and_unwrap(*skin(s), tris=tris)
    side, where = texels(v, f, uv, density)
    m = Mesh(name, outline, smooth=True)
    m.where = where                                                                # each texel's place, for amethyst_kit.soak
    m.groups[Material(name.lower() + '_skin', paint(s, where, **kw), rough=0.85)] = [list(v[f].reshape(-1, 3)), list(uv.reshape(-1, 2))]
    return m, v, f
