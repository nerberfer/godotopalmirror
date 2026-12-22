# Weathered, broken stone as a distance field, turned into a mesh: chipped edges, flaked faces, cracks and jagged
# breaks. Used by sandstone_build.py for the obelisk. Only needs numpy (it comes with bpy).
import numpy as np


# ---------------- chance that depends on place ----------------

def _hash(i, j, k, seed):
    """0..1 for each whole-numbered cell."""
    h = (i * 374761393 + j * 668265263 + k * 1440662683 + seed * 1274126177) & 0xffffffff
    h = ((h ^ (h >> 13)) * 1274126177) & 0xffffffff
    h = ((h ^ (h >> 16)) * 2246822519) & 0xffffffff
    return ((h ^ (h >> 13)) & 0xffffff) / float(0x1000000)


def noise(p, size, seed):
    """Smooth, -1..1, with lumps about `size` across."""
    q = p / size
    c = np.floor(q).astype(np.int64)
    f = q - c
    f = f * f * (3 - 2 * f)
    out = 0.0
    for a in (0, 1):
        for b in (0, 1):
            for d in (0, 1):
                w = (f[..., 0] if a else 1 - f[..., 0]) * (f[..., 1] if b else 1 - f[..., 1]) * (f[..., 2] if d else 1 - f[..., 2])
                out = out + w * _hash(c[..., 0] + a, c[..., 1] + b, c[..., 2] + d, seed)
    return out * 2 - 1


class Cells:
    """Space split into irregular lumps about `size` across: how rock breaks. near: distance to the crack between two."""
    def __init__(self, p, size, seed):
        q = p / size
        c = np.floor(q).astype(np.int64)
        best = np.full(q.shape[:-1], 1e9)
        second = best.copy()
        self.id = np.zeros(q.shape, np.int64)
        self.to = np.zeros(q.shape)
        for a in (-1, 0, 1):
            for b in (-1, 0, 1):
                for d in (-1, 0, 1):
                    n = c + np.array([a, b, d])
                    at = n + np.stack([_hash(n[..., 0], n[..., 1], n[..., 2], seed + s) for s in (1, 2, 3)], -1)
                    v = q - at
                    r = np.sqrt((v ** 2).sum(-1))
                    closer = r < best
                    second = np.where(closer, best, np.minimum(second, r))
                    best = np.where(closer, r, best)
                    self.id[closer] = n[closer]
                    self.to[closer] = v[closer]
        self.near = (second - best) * size
        self.to *= size
        self.seed = seed

    def pick(self, s):
        """A number 0..1 for each lump."""
        return _hash(self.id[..., 0], self.id[..., 1], self.id[..., 2], self.seed + 10 + s)

    def facet(self, step, tilt):
        """Each lump a flat facet of its own, `step` higher or lower than the next and tilted."""
        t = np.stack([self.pick(s) - 0.5 for s in (4, 5, 6)], -1) * 2 * tilt
        return (self.pick(0) - 0.5) * 2 * step + (t * self.to).sum(-1)


# ---------------- field to mesh ----------------

def grid(lo, hi, h):
    n = [int(np.ceil((b - a) / h)) + 1 for a, b in zip(lo, hi)]
    ax = [a + np.arange(k) * h for a, k in zip(lo, n)]
    return np.stack(np.meshgrid(*ax, indexing='ij'), -1)


def surface(d, p):
    """The surface where d crosses 0 (below 0 is stone), as points and four-sided faces (surface nets)."""
    s = d < 0
    n = np.array(d.shape) - 1
    total = np.zeros(tuple(n) + (3,))
    count = np.zeros(tuple(n))
    corner = [(a, b, c) for a in (0, 1) for b in (0, 1) for c in (0, 1)]
    take = lambda arr, o: arr[o[0]:o[0] + n[0], o[1]:o[1] + n[1], o[2]:o[2] + n[2]]
    for u in corner:
        for ax in range(3):
            if u[ax]:
                continue
            v = tuple(1 if i == ax else u[i] for i in range(3))
            du, dv = take(d, u), take(d, v)
            cross = take(s, u) != take(s, v)
            t = np.where(cross, du / np.where(cross, du - dv, 1), 0)[..., None]
            total += np.where(cross[..., None], take(p, u) * (1 - t) + take(p, v) * t, 0)
            count += cross
    has = count > 0
    index = np.full(tuple(n), -1)
    index[has] = np.arange(has.sum())
    points = total[has] / count[has][:, None]
    faces = []
    for ax in range(3):
        a1, a2 = (ax + 1) % 3, (ax + 2) % 3
        lo = [slice(None)] * 3; lo[ax] = slice(0, -1)
        hi = [slice(None)] * 3; hi[ax] = slice(1, None)
        for sign, edge in ((1, s[tuple(lo)] & ~s[tuple(hi)]), (-1, ~s[tuple(lo)] & s[tuple(hi)])):
            e = np.argwhere(edge)
            e = e[(e[:, a1] > 0) & (e[:, a2] > 0) & (e[:, a1] < n[a1]) & (e[:, a2] < n[a2])]
            ring = []
            for o1, o2 in ((1, 1), (0, 1), (0, 0), (1, 0)):
                c = e.copy(); c[:, a1] -= o1; c[:, a2] -= o2
                ring.append(index[c[:, 0], c[:, 1], c[:, 2]])
            faces.append(np.stack(ring if sign > 0 else ring[::-1], -1))
    return points, np.concatenate(faces)


# ---------------- a broken shaft ----------------

def shaft(p, half, taper, breaks, seed, wear=1.0, tip=None, calm=None, shelf=None):
    """A square shaft standing on Z, `half` wide at z=0, broken off at `breaks` (point, outward normal, roughness).
    tip: (where the point starts, how tall). calm: a side (0..3) kept level enough to stand on.
    shelf: (floor, wall), each a break: a piece gone from above the one and outside the other, leaving a ledge."""
    x, y, z = p[..., 0], p[..., 1], p[..., 2]
    w = half - taper * z
    # how near a break is: stone gives way most there
    raw = [((p - np.array(co)) * np.array(no)).sum(-1) for co, no, _ in breaks]
    frail = np.exp(np.maximum.reduce([np.minimum(r, 0) for r in raw]) / 0.7) if raw else 0.0
    if shelf:
        gone = [((p - np.array(co)) * np.array(no)).sum(-1) for co, no, _ in shelf]
        frail = np.maximum(frail, np.exp(np.minimum(np.minimum(*gone), 0) / 0.4))
    # the faces: gently uneven, with flakes gone in layers, and cracks along the joints of the rock
    dents = 0.03 * noise(p, 1.3, seed) + 0.018 * noise(p, 0.45, seed + 1)
    ragged = noise(p, 1.7, seed + 2) + 0.3 * noise(p, 0.5, seed + 3) + 0.3 * frail
    flakes = 0.055 * (ragged > 0.45) + 0.07 * (ragged > 0.72)
    joints = Cells(p + 0.12 * np.stack([noise(p, 0.5, seed + s) for s in (4, 5, 6)], -1), 1.9, seed + 7)
    open_ = np.clip(noise(p, 2.1, seed + 8) * 1.6 + 0.1 + 0.6 * frail, 0, 1)
    cracks = 0.16 * open_ * np.clip(1 - joints.near / (0.05 + 0.07 * open_), 0, 1)
    sides = [x, y, -x, -y]
    d = np.full(x.shape, -1e9)
    for k, a in enumerate(sides):
        quiet = 0.35 if k == calm else 1.0
        d = np.maximum(d, a - w + wear * (dents * quiet + flakes * quiet + cracks) + 0.02)
    # the corners: knocked off in angular chips, most of them small, a few big. How much goes depends on where along the
    # corner a point is, not how deep in: so no splinters are left standing over a hollow
    chance = noise(p * np.array([0, 0, 1.0]), 1.2, seed + 9) * 0.5 + 0.5
    for i, (a, b) in enumerate(((1, 1), (1, -1), (-1, 1), (-1, -1))):
        out = np.array([a, b, 0]) / np.sqrt(2)
        r = (p * out).sum(-1) - w * np.sqrt(2)
        on = p - r[..., None] * out
        chips, bits = Cells(on, 0.8, seed + 20 + i), Cells(on, 0.3, seed + 30 + i)
        loss = 0.12 + 0.42 * chance * chips.pick(0) ** 2 + 0.05 * bits.pick(0) + 0.22 * frail * chips.pick(1)
        d = np.maximum(d, r + wear * loss + 0.8 * chips.facet(0, 0.22) + bits.facet(0, 0.12))
    if tip:
        z0, tall = tip
        slope = w / tall
        lean = [(a - (z0 + tall - z) * slope) / np.sqrt(1 + slope ** 2) for a in sides]
        chips, bits = Cells(p, 0.8, seed + 70), Cells(p, 0.32, seed + 71)
        for k in range(4):                                  # (its ridges chipped as the corners are, its faces more flaked)
            deep = wear * (dents * 1.6 + flakes + cracks + 0.08 * (noise(p, 0.95, seed + 72) + 0.3 * noise(p, 0.4, seed + 73) > 0.15))
            d = np.maximum(d, lean[k] + deep)
            ridge = (lean[k] + lean[(k + 1) % 4]) * 0.72
            d = np.maximum(d, ridge + wear * (0.12 + 0.3 * chance * chips.pick(0) + 0.05 * bits.pick(0)) + bits.facet(0, 0.1))
    # the breaks: big flat facets at their own slants, stepped, with small ones on them
    def snapped(k, r, no, rough):
        on = p - r[..., None] * np.array(no)
        big, small = Cells(on, 1.05, seed + 40 + k), Cells(on, 0.34, seed + 50 + k)
        return r + rough * (big.facet(0.13, 0.24) + small.facet(0.025, 0.13) + 0.05 * noise(on, 0.6, seed + 60 + k))
    for k, (r, (_, no, rough)) in enumerate(zip(raw, breaks)):
        d = np.maximum(d, snapped(k, r, no, rough))
    if shelf:
        d = np.maximum(d, np.minimum(*[snapped(7 + k, r, no, rough) for k, (r, (_, no, rough)) in enumerate(zip(gone, shelf))]))
    return d
