"""Add box collision to a kit glb: one oriented box per stone (connected shell), stored as
empty nodes named col_box_<n> whose transform carries the box (scale = full size). The mesh
and its binary data are untouched. Usage: python3 glb_boxes.py in.glb out.glb"""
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

def fit(V, T, depth=0):
    R, c, s = obb(V)
    g = (np.stack(np.meshgrid(*[np.linspace(-0.4, 0.4, 5)] * 3, indexing="ij"), -1).reshape(-1, 3)) * s
    fill = inside(c + g @ R.T, T).mean()
    if fill >= 0.72 or depth >= 3 or s.max() < 0.45 or len(V) < 16:
        return [(R, c, s, fill)]
    ax = int(np.argmax(s))
    side = ((V - c) @ R[:, ax]) > 0
    if side.all() or not side.any():
        return [(R, c, s, fill)]
    return fit(V[side], T, depth + 1) + fit(V[~side], T, depth + 1)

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

def main(src, dst):
    js, bin_ = read(src)
    mnode = next(i for i, n in enumerate(js["nodes"]) if "mesh" in n)
    assert all(k not in js["nodes"][mnode] for k in ("rotation", "scale", "matrix")) and not any(js["nodes"][mnode].get("translation", [0, 0, 0])), "mesh node must be at the origin"
    P, I = [], []
    for pr in js["meshes"][js["nodes"][mnode]["mesh"]]["primitives"]:
        p = acc(js, bin_, pr["attributes"]["POSITION"]).astype(np.float64)
        I.append(acc(js, bin_, pr["indices"]).astype(np.int64) + sum(len(x) for x in P)); P.append(p)
    P = np.vstack(P); I = np.concatenate(I)
    js["nodes"] = [n for n in js["nodes"] if not n.get("name", "").startswith("col_box")]
    scene = js["scenes"][js.get("scene", 0)]
    scene["nodes"] = [i for i in scene["nodes"] if i < len(js["nodes"])]
    out = []
    boxes = []
    for V, T in shells(P, I):
        if len(V) >= 8:
            boxes += fit(V, T)
    fills = []
    for R, c, s, fl in boxes:
        if s.min() < 0.04:
            continue
        fills.append(fl)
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
    lo, hi = P.min(0), P.max(0)
    print("%s: %d boxes, fill %.2f-%.2f" % (dst.split("/")[-1], len(out), min(fills), max(fills)))

if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
