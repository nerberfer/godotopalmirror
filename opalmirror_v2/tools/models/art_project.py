"""Texture a code-built model with a piece of concept art, by projecting the art onto it.

The model is built in metres so that, seen from the art's camera (orthographic, looking along -Z,
tilted down by `pitch`), it covers the drawing. Every triangle that faces that camera AND is not
hidden behind another part gets UVs straight into the art; everything else gets a tile cut from
the art. The art is brought down to its own pixel size and the background is replaced by the
nearest painted colour, so faces that reach a little past the drawn outline never show it.
"""
import math

import numpy as np
from PIL import Image

from glb_kit import Material, Mesh


class ArtProjector:
    def __init__(self, path, px_per_m, cx, ground, pitch, crop, down=4, colors=48, bg_tol=60, delight=0.0):
        self.path, self.k, self.cx, self.ground, self.crop, self.down = path, px_per_m, cx, ground, crop, down
        self.delight = delight
        self.sp, self.cp = math.sin(math.radians(pitch)), math.cos(math.radians(pitch))
        self.view = np.array([0.0, self.sp, self.cp])
        self.full = Image.open(path).convert('RGB')
        self.bg = np.asarray(self.full).astype(int)[4, 4]
        self.texture = self._texture(colors, bg_tol)
        self.material = Material('art', self.texture, rough=0.9)

    # ---- coordinates
    def wx(self, px):
        return (px - self.cx) / self.k

    def wy(self, py, z=0.0):
        return ((self.ground - py) / self.k + z * self.sp) / self.cp

    def w(self, px, py, z=0.0):
        return np.array([self.wx(px), self.wy(py, z), z])

    def screen(self, p):
        return self.cx + p[0] * self.k, self.ground - (p[1] * self.cp - p[2] * self.sp) * self.k

    def uv(self, p):
        px, py = self.screen(p)
        x0, y0, x1, y1 = self.crop
        return ((px - x0) / (x1 - x0), (py - y0) / (y1 - y0))

    # ---- textures
    def _texture(self, colors, tol):
        full = self.full.crop(self.crop)
        d = self.down
        w, h = full.width // d, full.height // d
        fa = np.asarray(full).astype(np.int32)
        is_bg = np.abs(fa - self.bg).sum(2) < tol
        blk = is_bg[:h * d, :w * d].reshape(h, d, w, d).mean((1, 3)) > 0.3
        small = full.resize((w, h), Image.BOX)
        if self.delight > 0:
            small = Image.fromarray(self._delight(np.asarray(small).astype(float), ~blk), 'RGB')
        small = small.quantize(colors, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert('RGB')
        a = np.asarray(small).astype(np.int32).copy()
        fill = blk.copy()
        while fill.any():
            pa = np.pad(a, ((1, 1), (1, 1), (0, 0)), mode='edge')
            pf = np.pad(fill, 1, mode='constant', constant_values=True)
            got = np.zeros_like(fill); new = a.copy()
            for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
                nb = pa[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]; nf = pf[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
                take = fill & ~nf & ~got
                new[take] = nb[take]; got |= take
            if not got.any():
                break
            a = new; fill &= ~got
        self.tex_size = (w, h)
        return Image.fromarray(a.astype(np.uint8), 'RGB').convert('RGBA')

    def _delight(self, a, mask, radius=10):
        """Take the painted light and shadow out: divide by the blurred brightness of the painted area, so
        the broad shading goes and the small detail (ribs, cracks, legs) stays. `delight` sets how much."""
        lum = a @ np.array([0.3, 0.59, 0.11])
        m = mask.astype(float)

        def box(x):
            c = np.pad(x, radius + 1, mode='edge').cumsum(0).cumsum(1)
            r2 = 2 * radius + 1
            return (c[r2:, r2:] - c[:-r2, r2:] - c[r2:, :-r2] + c[:-r2, :-r2])[:x.shape[0], :x.shape[1]]
        blur = box(lum * m) / np.maximum(box(m), 1e-6)
        target = np.median(lum[mask]) if mask.any() else lum.mean()
        f = np.clip((target / np.maximum(blur, 1.0)) ** self.delight, 0.55, 2.2)
        return np.clip(a * f[..., None], 0, 255).astype(np.uint8)

    def tile(self, box, colors=16):
        im = self.full.crop(box)
        im = im.resize((max(4, im.width // self.down), max(4, im.height // self.down)), Image.BOX)
        if self.delight > 0:                 # match the de-lit art: bring the tile to the same middle brightness
            a = np.asarray(im).astype(float)
            ref = np.asarray(self.texture.convert('RGB')).astype(float) @ np.array([0.3, 0.59, 0.11])
            lum = (a @ np.array([0.3, 0.59, 0.11])).mean()
            a = np.clip(a * ((np.median(ref) / max(lum, 1.0)) ** self.delight), 0, 255).astype(np.uint8)
            im = Image.fromarray(a, 'RGB')
        return im.quantize(colors, dither=Image.Dither.NONE).convert('RGBA')

    # ---- projection
    def project(self, parts, threshold=0.1, eps=0.04):
        """parts: list of (mesh_in_model_space, origin, keep_materials). Returns new meshes, moved to
        their origins. Facing triangles hidden behind other parts (as seen in the art) keep their tile."""
        w, h = self.tex_size
        depth = np.full((h, w), -1e9)
        tris = []          # (part index, material, tri, uv, facing)
        for pi, (mesh, origin, keep) in enumerate(parts):
            for mat, (pos, uv) in mesh.groups.items():
                P = np.asarray(pos, float).reshape(-1, 3, 3); U = np.asarray(uv, float).reshape(-1, 3, 2)
                for tri, tuv in zip(P, U):
                    n = np.cross(tri[1] - tri[0], tri[2] - tri[0]); n /= np.linalg.norm(n)
                    facing = mat not in keep and float(np.dot(n, self.view)) > threshold
                    tris.append((pi, mat, tri, tuv, facing))
                    if mat not in keep:
                        self._raster(depth, tri)
        out = [Mesh(m.name, m.outline) for m, _, _ in parts]
        for pi, mat, tri, tuv, facing in tris:
            o = np.asarray(parts[pi][1], float)
            if facing and self._visible(depth, tri, eps):
                out[pi].tri(self.material, *(tri - o), *[self.uv(q) for q in tri])
            else:
                out[pi].tri(mat, *(tri - o), *map(tuple, tuv))
        return out

    def _pix(self, tri):
        w, h = self.tex_size
        uv = np.array([self.uv(q) for q in tri])
        return uv[:, 0] * w, uv[:, 1] * h, tri @ self.view           # depth: bigger = nearer the camera

    def _raster(self, depth, tri):
        xs, ys, ds = self._pix(tri)
        h, w = depth.shape
        x0, x1 = int(max(0, math.floor(xs.min()))), int(min(w - 1, math.ceil(xs.max())))
        y0, y1 = int(max(0, math.floor(ys.min()))), int(min(h - 1, math.ceil(ys.max())))
        if x1 < x0 or y1 < y0:
            return
        gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        den = (ys[1] - ys[2]) * (xs[0] - xs[2]) + (xs[2] - xs[1]) * (ys[0] - ys[2])
        if abs(den) < 1e-9:
            return
        l0 = ((ys[1] - ys[2]) * (gx - xs[2]) + (xs[2] - xs[1]) * (gy - ys[2])) / den
        l1 = ((ys[2] - ys[0]) * (gx - xs[2]) + (xs[0] - xs[2]) * (gy - ys[2])) / den
        l2 = 1 - l0 - l1
        inside = (l0 >= -0.01) & (l1 >= -0.01) & (l2 >= -0.01)
        d = l0 * ds[0] + l1 * ds[1] + l2 * ds[2]
        sub = depth[y0:y1 + 1, x0:x1 + 1]
        np.maximum(sub, np.where(inside, d, -1e9), out=sub)

    def _visible(self, depth, tri, eps):
        xs, ys, ds = self._pix(tri)
        h, w = depth.shape
        # test the centroid and points part-way to each corner; visible if any of them is the nearest surface
        for t in (0.0, 0.5):
            for k in range(3):
                bx = xs.mean() * (1 - t) + xs[k] * t; by = ys.mean() * (1 - t) + ys[k] * t
                bd = ds.mean() * (1 - t) + ds[k] * t
                ix, iy = int(min(w - 1, max(0, bx))), int(min(h - 1, max(0, by)))
                if bd >= depth[iy, ix] - eps:
                    return True
        return False
