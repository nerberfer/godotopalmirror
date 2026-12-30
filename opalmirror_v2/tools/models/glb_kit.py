"""Tiny toolkit for building low-poly, pixel-textured glTF (.glb) models in code.

No Blender needed: shapes are built from a few primitives (loft/lathe, tube, rock,
extruded polygon), textured with small hand-painted pixel tiles (nearest filtering),
flat-shaded on purpose, with an optional inverted-hull black outline so the models
read like the game's outlined sprites at 480x270. Node hierarchies and baked
keyframe animations are written straight into the .glb, so Godot imports them as a
scene with an AnimationPlayer.

Conventions: metres, +Y up, the model faces +Z (glTF "forward").
"""
import io
import json
import math
import struct

import numpy as np
from PIL import Image

PX_PER_M = 40.0          # texel density, close to the walls (64 px per 1.5 m) and the enemy sprites


# ----------------------------------------------------------------- matrices
def T(x=0.0, y=0.0, z=0.0):
    m = np.eye(4)
    m[:3, 3] = (x, y, z)
    return m


def S(x=1.0, y=None, z=None):
    y = x if y is None else y
    z = x if z is None else z
    return np.diag([x, y, z, 1.0])


def Rx(deg):
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    m = np.eye(4); m[1, 1] = c; m[1, 2] = -s; m[2, 1] = s; m[2, 2] = c
    return m


def Ry(deg):
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    m = np.eye(4); m[0, 0] = c; m[0, 2] = s; m[2, 0] = -s; m[2, 2] = c
    return m


def Rz(deg):
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    m = np.eye(4); m[0, 0] = c; m[0, 1] = -s; m[1, 0] = s; m[1, 1] = c
    return m


def M(*ms):
    """Compose left to right as written: M(A, B) applies B first, then A."""
    out = np.eye(4)
    for m in ms:
        out = out @ m
    return out


def quat(rx=0.0, ry=0.0, rz=0.0):
    """Euler degrees (applied X, then Y, then Z... as Rz*Ry*Rx) to quaternion xyzw."""
    m = Rz(rz) @ Ry(ry) @ Rx(rx)
    return mat_to_quat(m[:3, :3])


def mat_to_quat(r):
    t = np.trace(r)
    if t > 0:
        s = math.sqrt(t + 1.0) * 2
        w = 0.25 * s; x = (r[2, 1] - r[1, 2]) / s; y = (r[0, 2] - r[2, 0]) / s; z = (r[1, 0] - r[0, 1]) / s
    elif r[0, 0] > r[1, 1] and r[0, 0] > r[2, 2]:
        s = math.sqrt(1.0 + r[0, 0] - r[1, 1] - r[2, 2]) * 2
        w = (r[2, 1] - r[1, 2]) / s; x = 0.25 * s; y = (r[0, 1] + r[1, 0]) / s; z = (r[0, 2] + r[2, 0]) / s
    elif r[1, 1] > r[2, 2]:
        s = math.sqrt(1.0 + r[1, 1] - r[0, 0] - r[2, 2]) * 2
        w = (r[0, 2] - r[2, 0]) / s; x = (r[0, 1] + r[1, 0]) / s; y = 0.25 * s; z = (r[1, 2] + r[2, 1]) / s
    else:
        s = math.sqrt(1.0 + r[2, 2] - r[0, 0] - r[1, 1]) * 2
        w = (r[1, 0] - r[0, 1]) / s; x = (r[0, 2] + r[2, 0]) / s; y = (r[1, 2] + r[2, 1]) / s; z = 0.25 * s
    q = np.array([x, y, z, w]); return q / np.linalg.norm(q)


def xf(m, p):
    p = np.asarray(p, float)
    return (np.c_[p, np.ones(len(p))] @ m.T)[:, :3]


# ----------------------------------------------------------------- textures
def hexc(h):
    h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.uint8)


def paint_noise(w, h, colors, weights, seed, cluster=1):
    """Tileable speckle: pick from a palette by weight, in clusters of `cluster` px."""
    rng = np.random.default_rng(seed)
    cw, ch = max(1, w // cluster), max(1, h // cluster)
    idx = rng.choice(len(colors), size=(ch, cw), p=np.array(weights) / sum(weights))
    idx = np.kron(idx, np.ones((cluster, cluster), int))[:h, :w]
    pal = np.array([hexc(c) for c in colors])
    return pal[idx]


def to_img(arr):
    if arr.shape[2] == 3:
        arr = np.dstack([arr, np.full(arr.shape[:2], 255, np.uint8)])
    return Image.fromarray(arr.astype(np.uint8), 'RGBA')


# ----------------------------------------------------------------- scene objects
class Material:
    def __init__(self, name, tex=None, color=(1, 1, 1, 1), emissive=None, emissive_tex=False,
                 unlit=False, double=False, rough=0.95, metal=0.0):
        self.name, self.tex, self.color = name, tex, color
        self.emissive, self.emissive_tex, self.unlit, self.double = emissive, emissive_tex, unlit, double
        self.rough, self.metal = rough, metal
        self.tw, self.th = (tex.size if tex is not None else (32, 32))


class Mesh:
    """Flat-shaded triangles grouped by material. Every triangle gets its own vertices."""

    def __init__(self, name, outline=0.0, smooth=False):
        self.name, self.outline, self.smooth = name, outline, smooth
        self.crease = 0.0            # > 0: the cosine beyond which two smooth faces keep an edge between them
        self.groups = {}      # Material -> [pos list, uv list]
        self.binder = None    # for skinned meshes: fn(positions (n,3)) -> (joints (n,4) int, weights (n,4))

    def _g(self, mat):
        return self.groups.setdefault(mat, [[], []])

    def tri(self, mat, a, b, c, ua, ub, uc):
        a, b, c = (np.asarray(p, float) for p in (a, b, c))
        if np.linalg.norm(np.cross(b - a, c - a)) < 1e-9:     # skip collapsed triangles (poles, tips)
            return
        g = self._g(mat)
        g[0] += [a, b, c]; g[1] += [ua, ub, uc]

    def quad(self, mat, a, b, c, d, ua, ub, uc, ud):
        self.tri(mat, a, b, c, ua, ub, uc); self.tri(mat, a, c, d, ua, uc, ud)

    # -- planar UV at the shared texel density, by dominant face axis (per-face triplanar)
    def ptri(self, mat, a, b, c, off=(0.0, 0.0)):
        a, b, c = map(np.asarray, (a, b, c))
        n = np.cross(b - a, c - a)
        ax = int(np.argmax(np.abs(n)))
        i, j = [(2, 1), (0, 2), (0, 1)][ax]
        f = lambda p: (p[i] * PX_PER_M / mat.tw + off[0], -p[j] * PX_PER_M / mat.th + off[1])
        self.tri(mat, a, b, c, f(a), f(b), f(c))

    def ppoly(self, mat, pts, off=(0.0, 0.0)):
        pts = [np.asarray(p, float) for p in pts]
        for k in range(1, len(pts) - 1):
            self.ptri(mat, pts[0], pts[k], pts[k + 1], off)

    # -- primitives ------------------------------------------------------
    def loft(self, mat, shape, levels, m=np.eye(4), cap_bottom=True, cap_top=True, top_peak=None,
             cap_mat=None, v_off=0.0):
        """shape: (k,2) xz outline, counter-clockwise seen from above.
        levels: list of (y, sx, sz[, ox, oz[, yjitter array]]). Cylindrical UVs at PX_PER_M."""
        shape = np.asarray(shape, float); k = len(shape)
        area = np.sum(shape[:, 0] * np.roll(shape[:, 1], -1) - np.roll(shape[:, 0], -1) * shape[:, 1])
        if area > 0:                       # outward faces need the opposite order in (x, z)
            shape = shape[::-1]
            levels = [lv if len(lv) < 6 else (*lv[:5], np.asarray(lv[5])[::-1]) for lv in levels]
        rings = []
        for lv in levels:
            y, sx, sz = lv[:3]
            ox, oz = (lv[3], lv[4]) if len(lv) >= 5 else (0.0, 0.0)
            yj = np.asarray(lv[5]) if len(lv) >= 6 else np.zeros(k)
            ring = np.c_[shape[:, 0] * sx + ox, y + yj, shape[:, 1] * sz + oz]
            rings.append(xf(m, ring))
        # u along the perimeter (measured on the first ring), v along height
        lv0 = levels[0]
        per = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.r_[shape, shape[:1]] * [lv0[1], lv0[2]], axis=0), axis=1))]
        us = per * PX_PER_M / mat.tw
        for r in range(len(rings) - 1):
            v0 = -levels[r][0] * PX_PER_M / mat.th + v_off
            v1 = -levels[r + 1][0] * PX_PER_M / mat.th + v_off
            A, B = rings[r], rings[r + 1]
            for i in range(k):
                j = (i + 1) % k
                self.quad(mat, A[i], A[j], B[j], B[i], (us[i], v0), (us[i + 1], v0), (us[i + 1], v1), (us[i], v1))
        cm = cap_mat or mat
        if cap_bottom:
            A = rings[0]; c = A.mean(0)
            for i in range(k):
                self.ptri(cm, c, A[(i + 1) % k], A[i])
        if cap_top:
            B = rings[-1]; c = B.mean(0)
            if top_peak is not None:
                c = xf(m, [top_peak])[0]
            for i in range(k):
                self.ptri(cm, c, B[i], B[(i + 1) % k])

    def lathe(self, mat, profile, segs, m=np.eye(4), **kw):
        """profile: list of (radius, y). Built with loft on a unit circle."""
        ang = np.linspace(0, 2 * math.pi, segs, endpoint=False)
        circle = np.c_[np.cos(ang), -np.sin(ang)]   # CCW from above (+y)
        self.loft(mat, circle, [(y, r, r) for r, y in profile], m, **kw)

    def ellipsoid(self, mat, rx, ry, rz, segs=8, rings=5, m=np.eye(4)):
        prof = []
        for i in range(rings + 1):
            t = math.pi * i / rings
            prof.append((max(math.sin(t), 1e-3), -math.cos(t)))
        ang = np.linspace(0, 2 * math.pi, segs, endpoint=False)
        circle = np.c_[np.cos(ang), -np.sin(ang)]
        lv = [(y * ry, r * rx, r * rz) for r, y in prof]
        self.loft(mat, circle, lv, m, cap_bottom=False, cap_top=False)

    def tube(self, mat, path, radii, sides=4, m=np.eye(4)):
        """A tapered tube along a polyline; radius 0 at the end gives a point."""
        path = xf(m, path); n = len(path)
        radii = np.asarray(radii, float)
        t = np.gradient(path, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]
        up = np.array([0, 1, 0]) if abs(t[0][1]) < 0.9 else np.array([1, 0, 0])
        u = np.cross(t[0], up); u /= np.linalg.norm(u)
        rings, L = [], [0.0]
        for i in range(n):
            if i:
                L.append(L[-1] + np.linalg.norm(path[i] - path[i - 1]))
                u = u - t[i] * np.dot(u, t[i]); u /= np.linalg.norm(u)
            w = np.cross(t[i], u)
            ring = [path[i] + radii[i] * (math.cos(a) * u + math.sin(a) * w)
                    for a in np.linspace(0, 2 * math.pi, sides, endpoint=False)]
            rings.append(ring)
        circ = 2 * math.pi * max(radii.max(), 0.02)
        for i in range(n - 1):
            v0, v1 = -L[i] * PX_PER_M / mat.th, -L[i + 1] * PX_PER_M / mat.th
            for s in range(sides):
                s2 = (s + 1) % sides
                u0 = s / sides * circ * PX_PER_M / mat.tw; u1 = (s + 1) / sides * circ * PX_PER_M / mat.tw
                self.quad(mat, rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s],
                          (u0, v0), (u1, v0), (u1, v1), (u0, v1))
        c = path[0]
        for s in range(sides):
            self.ptri(mat, c, rings[0][(s + 1) % sides], rings[0][s])
        if radii[-1] > 1e-4:
            c = path[-1]
            for s in range(sides):
                self.ptri(mat, c, rings[-1][s], rings[-1][(s + 1) % sides])

    def rock(self, mat, r, seed, m=np.eye(4), squash=0.7):
        """A jittered icosahedron: a faceted pebble or boulder."""
        p = (1 + 5 ** 0.5) / 2
        v = np.array([[-1, p, 0], [1, p, 0], [-1, -p, 0], [1, -p, 0], [0, -1, p], [0, 1, p], [0, -1, -p], [0, 1, -p],
                      [p, 0, -1], [p, 0, 1], [-p, 0, -1], [-p, 0, 1]], float)
        v /= np.linalg.norm(v[0])
        f = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6),
             (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10),
             (8, 6, 7), (9, 8, 1)]
        rng = np.random.default_rng(seed)
        v = v * (r * rng.uniform(0.75, 1.15, (12, 1)))
        v[:, 1] *= squash
        v = xf(m, v)
        for a, b, c in f:
            self.ptri(mat, v[a], v[b], v[c], off=(rng.integers(0, 8) / 8, 0))

    def box(self, mat, size, m=np.eye(4), off=(0.0, 0.0)):
        sx, sy, sz = (np.asarray(size, float) / 2)
        c = xf(m, [[x, y, z] for x in (-sx, sx) for y in (-sy, sy) for z in (-sz, sz)])
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            self.ppoly(mat, [c[i] for i in f], off)

    def slab(self, mat, pts2d, depth, m=np.eye(4), side_mat=None, front_uv='fit', back=True):
        """Extrude a 2D outline (CCW, in the XY plane) toward +Z by `depth`.
        front_uv='fit' maps the outline's bounds to the full texture (for painted decals)."""
        pts = np.asarray(pts2d, float)
        lo, hi = pts.min(0), pts.max(0)
        fr = xf(m, np.c_[pts, np.full(len(pts), depth)])
        bk = xf(m, np.c_[pts, np.zeros(len(pts))])
        fit = lambda q: ((q[0] - lo[0]) / (hi[0] - lo[0]), 1 - (q[1] - lo[1]) / (hi[1] - lo[1]))
        n = len(pts)
        for k in range(1, n - 1):
            if front_uv == 'fit':
                self.tri(mat, fr[0], fr[k], fr[k + 1], fit(pts[0]), fit(pts[k]), fit(pts[k + 1]))
            else:
                self.ptri(mat, fr[0], fr[k], fr[k + 1])
            if back:
                self.ptri(side_mat or mat, bk[0], bk[k + 1], bk[k])
        sm = side_mat or mat
        if depth > 0:
            for i in range(n):
                j = (i + 1) % n
                self.ppoly(sm, [bk[i], bk[j], fr[j], fr[i]])


class Node:
    def __init__(self, name, mesh=None, t=(0, 0, 0), r=(0, 0, 0), s=(1, 1, 1), skin=None):
        self.name, self.mesh, self.skin = name, mesh, skin      # skin: list of joint Nodes
        self.t, self.r, self.s = np.array(t, float), quat(*r), np.array(s, float)
        self.children = []

    def add(self, *nodes):
        self.children += nodes
        return nodes[0] if len(nodes) == 1 else nodes


class Anim:
    """Baked keyframes: fn(time) -> {node_name: {'t': xyz, 'r': euler deg, 's': xyz}} (offsets from rest),
    or absolute values with 'T' (translation) and 'Q' (quaternion xyzw)."""

    def __init__(self, name, length, fn, fps=24):
        self.name, self.length, self.fn, self.fps = name, length, fn, fps


# ----------------------------------------------------------------- outline (inverted hull)
def outline_tris(pos, width):
    pos = np.asarray(pos, float).reshape(-1, 3, 3)
    fn = np.cross(pos[:, 1] - pos[:, 0], pos[:, 2] - pos[:, 0])       # area-weighted
    keys = np.round(pos.reshape(-1, 3) / 1e-4).astype(np.int64)
    _, inv = np.unique(keys, axis=0, return_inverse=True)
    inv = inv.reshape(-1)
    acc = np.zeros((inv.max() + 1, 3))
    np.add.at(acc, inv, np.repeat(fn, 3, axis=0))
    nrm = acc / np.maximum(np.linalg.norm(acc, axis=1, keepdims=True), 1e-9)
    grown = pos.reshape(-1, 3) + nrm[inv] * width
    grown = grown.reshape(-1, 3, 3)[:, ::-1]            # flip winding: we see the hull's inside
    return grown.reshape(-1, 3)


# ----------------------------------------------------------------- writer
def write_glb(path, root, anims=(), outline_color=(0.0, 0.0, 0.0), smooth_tex=False, indexed=False, mip=False):
    """mip: crisp texels up close, but mipmapped, so fine detail doesn't flicker at a distance.
    smooth_tex: filtered, mipmapped textures (finely drawn ones) instead of crisp nearest-neighbour texels.
    indexed: share identical vertices through an index buffer (much smaller files for smooth, dense meshes)."""
    filt = {"magFilter": 9729, "minFilter": 9987} if smooth_tex else {"magFilter": 9728, "minFilter": 9986 if mip else 9728}
    bin_ = bytearray()
    J = {"asset": {"version": "2.0", "generator": "opalmirror glb_kit.py"}, "scene": 0,
         "scenes": [{"nodes": [0]}], "nodes": [], "meshes": [], "materials": [], "accessors": [],
         "bufferViews": [], "buffers": [], "textures": [], "images": [],
         "samplers": [dict(filt, wrapS=10497, wrapT=10497)],
         "extensionsUsed": ["KHR_materials_unlit", "KHR_materials_emissive_strength"]}

    def view(data, target=None):
        while len(bin_) % 4:
            bin_.append(0)
        off = len(bin_); bin_.extend(data)
        bv = {"buffer": 0, "byteOffset": off, "byteLength": len(data)}
        if target:
            bv["target"] = target
        J["bufferViews"].append(bv)
        return len(J["bufferViews"]) - 1

    def acc(arr, typ, target=None, minmax=False):
        arr = np.ascontiguousarray(arr, np.float32)
        a = {"bufferView": view(arr.tobytes(), target), "componentType": 5126, "count": len(arr), "type": typ}
        if minmax:
            a["min"] = arr.min(0).tolist(); a["max"] = arr.max(0).tolist()
        J["accessors"].append(a)
        return len(J["accessors"]) - 1

    tex_ids, mat_ids = {}, {}

    def tex_index(img):
        if id(img) not in tex_ids:
            b = io.BytesIO(); jpg = getattr(img, "as_jpeg", False)      # (as_jpeg: a painted surface with no transparency)
            img.save(b, 'JPEG', quality=90, subsampling=0) if jpg else img.save(b, 'PNG')
            J["images"].append({"bufferView": view(b.getvalue()), "mimeType": "image/jpeg" if jpg else "image/png"})
            J["textures"].append({"sampler": 0, "source": len(J["images"]) - 1})
            tex_ids[id(img)] = len(J["textures"]) - 1
        return tex_ids[id(img)]

    def mat_index(m):
        if m not in mat_ids:
            pbr = {"baseColorFactor": list(m.color), "metallicFactor": m.metal, "roughnessFactor": m.rough}
            d = {"name": m.name, "pbrMetallicRoughness": pbr, "doubleSided": m.double}
            maps = not getattr(m, "shared", False)              # (shared: the game puts its own copy of this material on, by name)
            if m.tex is not None and maps:
                pbr["baseColorTexture"] = {"index": tex_index(m.tex)}
            if getattr(m, "orm_img", None) is not None and maps:     # roughness in green, metal in blue
                pbr["metallicRoughnessTexture"] = {"index": tex_index(m.orm_img)}
                pbr["metallicFactor"] = pbr["roughnessFactor"] = 1.0
            if getattr(m, "normal_img", None) is not None and maps:
                d["normalTexture"] = {"index": tex_index(m.normal_img)}
            if m.emissive is not None:
                d["emissiveFactor"] = [min(1.0, c) for c in m.emissive]
                strength = max(m.emissive)
                if strength > 1.0:
                    d["extensions"] = {"KHR_materials_emissive_strength": {"emissiveStrength": strength}}
                if getattr(m, "emissive_img", None) is not None:     # an emission map of its own
                    d["emissiveTexture"] = {"index": tex_index(m.emissive_img)}
                elif m.emissive_tex and m.tex is not None and maps:
                    d["emissiveTexture"] = {"index": tex_index(m.tex)}
            if m.unlit:
                d.setdefault("extensions", {})["KHR_materials_unlit"] = {}
            J["materials"].append(d)
            mat_ids[m] = len(J["materials"]) - 1
        return mat_ids[m]

    outline_mat = Material("outline", color=(*outline_color, 1.0), unlit=True)

    def acc_u16(arr):
        arr = np.ascontiguousarray(arr, np.uint16)
        J["accessors"].append({"bufferView": view(arr.tobytes(), 34962), "componentType": 5123, "count": len(arr), "type": "VEC4"})
        return len(J["accessors"]) - 1

    def skin_attrs(mesh, pos, attrs):
        if mesh.binder is not None:
            j, w = mesh.binder(np.asarray(pos, float))
            w = np.asarray(w, float); w /= np.maximum(w.sum(1, keepdims=True), 1e-9)
            attrs["JOINTS_0"] = acc_u16(j); attrs["WEIGHTS_0"] = acc(w, "VEC4", 34962)
        return attrs

    def smooth_normals(mesh):
        # one normal per position, averaged over every (single-sided) triangle that touches it
        allp = [np.asarray(p, float) for m, (p, _) in mesh.groups.items() if not m.double]
        if not allp:
            return None
        P = np.concatenate(allp).reshape(-1, 3, 3)
        fn = np.cross(P[:, 1] - P[:, 0], P[:, 2] - P[:, 0])
        keys = np.round(P.reshape(-1, 3) / 1e-4).astype(np.int64)
        table = {}
        for k, n in zip(map(tuple, keys), np.repeat(fn, 3, axis=0)):
            table[k] = table.get(k, 0) + n
        return table

    def creased_normals(pos, n, cos):
        # each corner's normal, averaged only over the triangles there that turn less than the crease: broken stone keeps its edges
        keys = np.round(pos / 1e-4).astype(np.int64)
        _, group = np.unique(keys, axis=0, return_inverse=True)
        order = np.argsort(group.reshape(-1), kind='stable')
        out = np.empty_like(pos)
        for ix in np.split(order, np.flatnonzero(np.diff(group.reshape(-1)[order])) + 1):
            f = n[ix // 3]
            out[ix] = ((f @ f.T) > cos).astype(float) @ f
        return out / np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-12)

    def indexed_prim(pos, nrm, uv, mesh=None):
        cols = [np.asarray(pos, np.float32), np.asarray(nrm, np.float32)] + ([np.asarray(uv, np.float32)] if uv is not None else [])
        allv = np.concatenate(cols, 1)
        uniq, inv = np.unique(np.round(allv, 6), axis=0, return_inverse=True)
        inv = np.asarray(inv, np.uint32).reshape(-1)
        attrs = {"POSITION": acc(uniq[:, 0:3], "VEC3", 34962, True), "NORMAL": acc(uniq[:, 3:6], "VEC3", 34962)}
        if uv is not None:
            attrs["TEXCOORD_0"] = acc(uniq[:, 6:8], "VEC2", 34962)
        if mesh is not None:
            skin_attrs(mesh, uniq[:, 0:3], attrs)
        J["accessors"].append({"bufferView": view(np.ascontiguousarray(inv).tobytes(), 34963), "componentType": 5125,
                               "count": len(inv), "type": "SCALAR"})
        return {"attributes": attrs, "indices": len(J["accessors"]) - 1}

    def mesh_index(mesh):
        prims = []
        all_pos = []
        table = smooth_normals(mesh) if mesh.smooth else None
        for mat, (pos, uv) in mesh.groups.items():
            pos = np.asarray(pos, float); uv = np.asarray(uv, float)
            tri = pos.reshape(-1, 3, 3)
            n = np.cross(tri[:, 1] - tri[:, 0], tri[:, 2] - tri[:, 0])
            n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-12)
            nrm = np.repeat(n, 3, axis=0)
            if mesh.crease and not mat.double:
                nrm = creased_normals(pos, n, mesh.crease)
            elif table is not None and not mat.double:
                keys = np.round(pos / 1e-4).astype(np.int64)
                sm = np.array([table[tuple(k)] for k in keys])
                sm /= np.maximum(np.linalg.norm(sm, axis=1, keepdims=True), 1e-12)
                nrm = np.where((np.einsum('ij,ij->i', sm, nrm) > 0.2)[:, None], sm, nrm)   # keep hard creases
            if indexed:
                prims.append({**indexed_prim(pos, nrm, uv, mesh), "material": mat_index(mat)})
            else:
                attrs = {"POSITION": acc(pos, "VEC3", 34962, True), "NORMAL": acc(nrm, "VEC3", 34962),
                         "TEXCOORD_0": acc(uv, "VEC2", 34962)}
                prims.append({"attributes": skin_attrs(mesh, pos, attrs), "material": mat_index(mat)})
            if not mat.double:
                all_pos.append(pos)
        if mesh.outline > 0 and all_pos:
            op = outline_tris(np.concatenate(all_pos), mesh.outline)
            on = np.cross(op.reshape(-1, 3, 3)[:, 1] - op.reshape(-1, 3, 3)[:, 0],
                          op.reshape(-1, 3, 3)[:, 2] - op.reshape(-1, 3, 3)[:, 0])
            on /= np.maximum(np.linalg.norm(on, axis=1, keepdims=True), 1e-12)
            if indexed:
                prims.append({**indexed_prim(op, np.tile([0.0, 1.0, 0.0], (len(op), 1)), None, mesh), "material": mat_index(outline_mat)})   # unlit: one normal lets corners share
            else:
                attrs = {"POSITION": acc(op, "VEC3", 34962, True), "NORMAL": acc(np.repeat(on, 3, axis=0), "VEC3", 34962)}
                prims.append({"attributes": skin_attrs(mesh, op, attrs), "material": mat_index(outline_mat)})
        J["meshes"].append({"name": mesh.name, "primitives": prims})
        return len(J["meshes"]) - 1

    by_name, world, order = {}, {}, []

    def number(nd, parent_m):                 # pass 1: indices and rest world matrices
        by_name[nd.name] = (len(order), nd); order.append(nd)
        world[id(nd)] = parent_m @ trs_matrix(nd.t, nd.r, nd.s)
        for c in nd.children:
            number(c, world[id(nd)])

    number(root, np.eye(4))
    J["nodes"] = [None] * len(order)
    for i, nd in enumerate(order):            # pass 2: write them
        d = {"name": nd.name}
        if np.any(nd.t != 0): d["translation"] = nd.t.tolist()
        if not np.allclose(nd.r, [0, 0, 0, 1]): d["rotation"] = nd.r.tolist()
        if not np.allclose(nd.s, 1): d["scale"] = nd.s.tolist()
        if nd.mesh is not None: d["mesh"] = mesh_index(nd.mesh)
        if nd.skin:
            ibm = np.array([np.linalg.inv(world[id(j)]).T.reshape(-1) for j in nd.skin])   # column-major
            J.setdefault("skins", []).append({"joints": [by_name[j.name][0] for j in nd.skin],
                                              "inverseBindMatrices": acc(ibm, "MAT4")})
            d["skin"] = len(J["skins"]) - 1
        if nd.children:
            d["children"] = [by_name[c.name][0] for c in nd.children]
        J["nodes"][i] = d

    if anims:
        J["animations"] = []
    for an in anims:
        n = int(round(an.length * an.fps)) + 1
        times = np.linspace(0, an.length, n)
        frames = [an.fn(t) for t in times]
        names = sorted({k for f in frames for k in f})
        t_acc = acc(times.reshape(-1, 1), "SCALAR", minmax=True)
        chans, samps = [], []
        for nm in names:
            idx, nd = by_name[nm]
            for key, chan in (("t", "translation"), ("r", "rotation"), ("s", "scale")):
                absk = {"t": "T", "r": "Q"}.get(key)
                if not any(key in f.get(nm, {}) or (absk and absk in f.get(nm, {})) for f in frames):
                    continue
                vals = []
                for f in frames:
                    o = f.get(nm, {})
                    if key == "t" and "T" in o:
                        vals.append(np.asarray(o["T"], float))
                    elif key == "r" and "Q" in o:
                        vals.append(np.asarray(o["Q"], float))
                    elif key == "t":
                        vals.append(nd.t + np.array(o.get("t", (0, 0, 0))))
                    elif key == "s":
                        vals.append(nd.s * np.array(o.get("s", (1, 1, 1))))
                    else:
                        q = quat(*o.get("r", (0, 0, 0)))
                        vals.append(quat_mul(nd.r, q))
                vals = np.array(vals)
                if key == "r":   # keep quaternions on one hemisphere so interpolation doesn't flip
                    for i in range(1, len(vals)):
                        if np.dot(vals[i], vals[i - 1]) < 0:
                            vals[i] = -vals[i]
                samps.append({"input": t_acc, "output": acc(vals, "VEC4" if key == "r" else "VEC3"),
                              "interpolation": "LINEAR"})
                chans.append({"sampler": len(samps) - 1, "target": {"node": idx, "path": chan}})
        J["animations"].append({"name": an.name, "channels": chans, "samplers": samps})

    for k in ("textures", "images", "materials"):
        if not J[k]:
            J.pop(k)
    while len(bin_) % 4:
        bin_.append(0)
    J["buffers"] = [{"byteLength": len(bin_)}]
    js = json.dumps(J, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(bin_)
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A)); f.write(js)
        f.write(struct.pack("<II", len(bin_), 0x004E4942)); f.write(bin_)
    return J


def trs_matrix(t, q, s):
    x, y, z, w = q
    r = np.array([[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                  [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                  [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])
    m = np.eye(4); m[:3, :3] = r * np.asarray(s, float)[None, :]; m[:3, 3] = t
    return m


def quat_mul(a, b):
    x1, y1, z1, w1 = a; x2, y2, z2, w2 = b
    return np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2,
                     w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                     w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2,
                     w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])
