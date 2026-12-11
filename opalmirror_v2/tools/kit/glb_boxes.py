"""Helpers for kit collision boxes (used by kit_boxes.py): reading a glb's mesh, telling its
separate stones apart, testing points against them, growing a box inside a stone, and
writing boxes back as empty nodes named col_box_<n> whose transform carries the box
(scale = full size). The mesh and its binary data are never touched."""
import json, struct, sys
import numpy as np

CT = {5126: np.float32, 5125: np.uint32, 5123: np.uint16, 5121: np.uint8}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4}

def read(path):
    b = open(path, "rb").read()
    jl = struct.unpack_from("<I", b, 12)[0]
    js = json.loads(b[20:20 + jl])
    off = 20 + jl
    bl = struct.unpack_from("<I", b, off)[0]
    return js, b[off + 8: off + 8 + bl]

def acc(js, bin_, i):
    a = js["accessors"][i]; v = js["bufferViews"][a["bufferView"]]
    n = NC[a["type"]]; dt = CT[a["componentType"]]
    start = v.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = v.get("byteStride", 0)
    if stride and stride != n * np.dtype(dt).itemsize:
        raw = np.frombuffer(bin_, np.uint8, count=stride * a["count"], offset=start).reshape(-1, stride)
        return raw[:, :n * np.dtype(dt).itemsize].copy().view(dt).reshape(-1, n)
    return np.frombuffer(bin_, dt, count=a["count"] * n, offset=start).reshape(-1, n) if n > 1 else np.frombuffer(bin_, dt, count=a["count"], offset=start)

def shells(P, I):
    key = np.round(P / 1e-4).astype(np.int64)
    _, weld = np.unique(key, axis=0, return_inverse=True)
    weld = weld.ravel()
    par = np.arange(weld.max() + 1)
    def f(x):
        while par[x] != x:
            par[x] = par[par[x]]; x = par[x]
        return x
    T = weld[I.reshape(-1, 3)]
    for a, b, c in T:
        ra, rb, rc = f(a), f(b), f(c)
        par[rb] = ra; par[f(rc)] = ra
    roots = np.array([f(x) for x in weld])
    troot = roots[I.reshape(-1, 3)[:, 0]]
    return [(P[roots == r], P[I.reshape(-1, 3)[troot == r]]) for r in np.unique(roots)]

def inside(pts, tris):
    """ray parity along a skewed direction against a closed shell"""
    d = np.array([0.5773, 0.5779, 0.5767])
    a, b, c = tris[:, 0], tris[:, 1], tris[:, 2]
    e1, e2 = b - a, c - a
    h = np.cross(d, e2); det = (e1 * h).sum(1)
    ok = np.abs(det) > 1e-12
    a, e1, e2, h, det = a[ok], e1[ok], e2[ok], h[ok], det[ok]
    inv = 1 / det
    s = pts[:, None, :] - a[None]
    u = (s * h[None]).sum(2) * inv
    q = np.cross(s, e1[None])
    v = (q * d).sum(2) * inv
    t = (q * e2[None]).sum(2) * inv
    hit = (u >= 0) & (v >= 0) & (u + v <= 1) & (t > 0)
    return hit.sum(1) % 2 == 1

def obb(V):
    """smallest of: upright (yaw only) boxes and the principal-axis box"""
    best = None
    c = V.mean(0)
    cands = []
    for yaw in np.linspace(0, np.pi / 2, 19)[:-1]:
        cy, sy = np.cos(yaw), np.sin(yaw)
        cands.append(np.array([[cy, 0, -sy], [0, 1, 0], [sy, 0, cy]]))   # columns = axes
    w, v = np.linalg.eigh(np.cov((V - c).T))
    if np.linalg.det(v) < 0: v[:, 0] *= -1
    cands.append(v)
    for R in cands:
        L = (V - c) @ R
        lo, hi = L.min(0), L.max(0)
        vol = np.prod(hi - lo)
        if best is None or vol < best[0] - 1e-9:
            best = (vol, R, c + R @ ((lo + hi) / 2), hi - lo)
    return best[1], best[2], best[3]

def grow_box(V, T, seed=None):
    """The biggest box (axis-aligned in these coordinates) grown inside one stone; see
    simple_boxes. Returns (lo, hi) or None."""
    g2 = np.stack(np.meshgrid(np.linspace(0, 1, 6), np.linspace(0, 1, 6), indexing="ij"), -1).reshape(-1, 2)
    if True:
        lo0, hi0 = V.min(0), V.max(0)
        ext = hi0 - lo0
        c = (lo0 + hi0) / 2 if seed is None else seed
        if not inside(c[None], T)[0]:
            return None
        lo = c - 0.005; hi = c + 0.005
        def face_ok(a, side, lo, hi):
            o = [k for k in range(3) if k != a]
            pts = np.zeros((len(g2), 3))
            pts[:, a] = lo[a] if side == 0 else hi[a]
            for t, k in enumerate(o):
                pts[:, k] = lo[k] + g2[:, t] * (hi[k] - lo[k])
            return inside(pts, T).all()
        order = list(np.argsort(-ext))
        def grow(lo, hi, phase):
            grew = True
            while grew:
                grew = False
                for a in phase:
                    for side in (0, 1):
                        nlo, nhi = lo.copy(), hi.copy()
                        if side == 0: nlo[a] = max(lo[a] - 0.01, lo0[a])
                        else: nhi[a] = min(hi[a] + 0.01, hi0[a])
                        if ((nlo != lo).any() or (nhi != hi).any()) and face_ok(a, side, nlo, nhi):
                            lo, hi = nlo, nhi; grew = True
            return lo, hi
        lo, hi = grow(lo, hi, [order[0]])
        L = order[0]
        best = None
        # a broken end can stop the box widening: try it a little shorter at either end
        for t0 in (0.0, 0.1, 0.2, 0.3):
            for t1 in (0.0, 0.1, 0.2, 0.3):
                a_lo, a_hi = lo.copy(), hi.copy()
                span = hi[L] - lo[L]
                a_lo[L] += span * t0; a_hi[L] -= span * t1
                a_lo, a_hi = grow(a_lo, a_hi, order[1:])
                a_lo, a_hi = grow(a_lo, a_hi, order)
                v = np.prod(a_hi - a_lo)
                if best is None or v > best[0] * 1.15:
                    best = (v, a_lo, a_hi)
        lo, hi = best[1], best[2]
        if (hi - lo).min() < 0.03:
            return None
        return lo, hi


def write_boxes(js, bin_, dst, boxes):
    """Add the boxes [(R, centre, size, _)] to the glb as col_box nodes and write it out."""
    js["nodes"] = [n for n in js["nodes"] if not n.get("name", "").startswith("col_box")]
    scene = js["scenes"][js.get("scene", 0)]
    scene["nodes"] = [i for i in scene["nodes"] if i < len(js["nodes"])]
    out = []
    for R, c, s, fl in boxes:
        if s.min() < 0.04:
            continue
        # quaternion from R (columns = box axes)
        m = R; t = np.trace(m)
        if t > 0:
            S = np.sqrt(t + 1) * 2; q = [(m[2,1]-m[1,2])/S, (m[0,2]-m[2,0])/S, (m[1,0]-m[0,1])/S, S/4]
        else:
            i = int(np.argmax(np.diag(m))); j, k = (i+1) % 3, (i+2) % 3
            S = np.sqrt(1 + m[i,i] - m[j,j] - m[k,k]) * 2
            q = [0, 0, 0, 0]; q[i] = S/4; q[j] = (m[j,i]+m[i,j])/S; q[k] = (m[k,i]+m[i,k])/S; q[3] = (m[k,j]-m[j,k])/S
        out.append({"name": "col_box_%d" % len(out), "translation": [float(x) for x in c],
                    "rotation": [float(x) for x in q], "scale": [float(x) for x in s]})
    for n in out:
        js["nodes"].append(n); scene["nodes"].append(len(js["nodes"]) - 1)
    j = json.dumps(js, separators=(",", ":")).encode()
    j += b" " * (-len(j) % 4)
    b = bin_ + b"\0" * (-len(bin_) % 4)
    blob = struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(j) + 8 + len(b)) + struct.pack("<II", len(j), 0x4E4F534A) + j + struct.pack("<II", len(b), 0x004E4942) + b
    open(dst, "wb").write(blob)


