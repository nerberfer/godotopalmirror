# Box collision for kit pieces, worked out once on the INTACT piece and written down, then
# stripped back for each worn variant.
#
#   python3 kit_boxes.py -- intact <kit_dir> <spec_dir> <piece> [<piece> ...]
#       builds each piece as kit_build.py does, works out its boxes, writes the spec
#       (<spec_dir>/<piece>.json: its joint lines and boxes) and adds the boxes to
#       <kit_dir>/<piece>.glb as col_box nodes (the mesh is untouched)
#   python3 kit_boxes.py -- variant <spec_dir> <piece> <in.glb> <out.glb>
#       a worn variant of <piece>: keeps the boxes whose stone is still there, cut back
#       along the stone where part of it has broken off
#
# How a piece's boxes are found (all in the piece's own frame, before chamfering):
#   - a stone that is a plain block (a box() in kit_build): exactly that block
#   - a curved run of stone (a sweep(): arch rings, mouldings): cut into stones at its
#     joint lines (every `stones` segments, or 2 if it was built in one piece); one box per
#     stone, turned to it, grown inside it, then stretched along it to overlap the next
#     stone by OVERLAP at each joint (no gaps along the curve); a symmetric run is mirrored
#     so both halves match exactly
#   - anything else (turned balusters and shafts, carved walls): boxes grown inside it,
#     upright, as many as it takes to fill most of it
import sys, os, json
argv = sys.argv[sys.argv.index('--') + 1:]
os.environ['ONLY'] = '__none__'
sys.argv = ['kit_build.py', '--', '/tmp']
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
exec(compile(open(os.path.join(here, 'kit_build.py')).read(), 'kit_build.py', 'exec'))
import numpy as np, bmesh
import glb_boxes as gb

OVERLAP = 0.04          # how far a curved stone's box reaches past its joint into the next
STEP = 2                # joint spacing (segments) for a sweep built in one piece
FILL = 0.85             # carved stones: keep adding boxes until they fill this much of it
MAX_FILL_BOXES = 6

# the arch stones as wear builds them (separate voussoirs, 2 segments each)
BUILD = {'arch_arcade': lambda: arch_arcade(4.2, stones=2)}

C = np.array([[1.0, 0, 0], [0, 0, 1.0], [0, -1.0, 0]])      # Blender (x, y, z up) -> glTF (x, z, -y)
def gl(v):
    return C @ np.array([v[0], v[1], v[2]], float)


def tris_of(faces):
    out = []
    for f in faces:
        vs = [gl(v.co) for v in f.verts]
        for k in range(1, len(vs) - 1):
            out.append([vs[0], vs[k], vs[k + 1]])
    return np.array(out)


def bm_shells(bm):
    bm.faces.ensure_lookup_table()
    seen, out = set(), []
    for f in bm.faces:
        if f.index in seen:
            continue
        stack, comp = [f], []
        seen.add(f.index)
        while stack:
            g = stack.pop(); comp.append(g)
            for v in g.verts:
                for h in v.link_faces:
                    if h.index not in seen:
                        seen.add(h.index); stack.append(h)
        out.append(comp)
    return out


def as_block(faces):
    """A plain block (6 flat quads, opposite faces parallel): its exact box, else None."""
    if len(faces) != 6 or any(len(f.verts) != 4 for f in faces):
        return None
    vs = list({v for f in faces for v in f.verts})
    if len(vs) != 8:
        return None
    v0 = vs[0]
    nb = [e.other_vert(v0) for e in v0.link_edges]
    if len(nb) != 3:
        return None
    axes = [gl(n.co) - gl(v0.co) for n in nb]
    lens = [np.linalg.norm(a) for a in axes]
    A = np.stack([a / l for a, l in zip(axes, lens)], 1)
    if abs(abs(np.linalg.det(A)) - 1) > 1e-3:
        return None                                   # not square-cornered
    P = np.array([gl(v.co) for v in vs])
    c = P.mean(0)
    if np.linalg.det(A) < 0:
        A[:, 2] *= -1
    loc = (P - c) @ A
    return A, c, loc.max(0) - loc.min(0)


def fill_boxes(T, max_boxes=MAX_FILL_BOXES):
    """Upright boxes grown inside a carved stone until they fill most of it."""
    V = T.reshape(-1, 3)
    lo, hi = V.min(0), V.max(0)
    n = np.maximum(2, np.ceil((hi - lo) / 0.08).astype(int))
    g = np.stack(np.meshgrid(*[lo[i] + (np.arange(n[i]) + 0.5) * (hi[i] - lo[i]) / n[i] for i in range(3)], indexing="ij"), -1).reshape(-1, 3)
    pts = g[gb.inside(g, T)]
    if len(pts) == 0:
        return []
    covered = np.zeros(len(pts), bool)
    out = []
    rng = np.random.default_rng(1)
    while covered.mean() < FILL and len(out) < max_boxes:
        free = np.nonzero(~covered)[0]
        best = None
        cands = [pts[free].mean(0)] + [pts[i] for i in rng.choice(free, min(8, len(free)), replace=False)]
        for sd in cands:
            if not gb.inside(sd[None], T)[0]:
                continue
            r = gb.grow_box(V, T, seed=sd)
            if r is None:
                continue
            inb = np.all((pts >= r[0] - 1e-6) & (pts <= r[1] + 1e-6), 1)
            gain = (inb & ~covered).sum()
            if best is None or gain > best[0]:
                best = (gain, r, inb)
        if best is None or best[0] < 0.05 * len(pts) or np.prod(best[1][1] - best[1][0]) < 0.004:
            break
        covered |= best[2]
        out.append((np.eye(3), (best[1][0] + best[1][1]) / 2, best[1][1] - best[1][0], 1))
    return out


def turned_box(T):
    """A turned stone (baluster, shaft, drum): one box along its axis, through its whole
    length, as thick as its narrowest turn, so the turned profile bulges past it but
    nothing pokes out. Its axis is whichever of the three gives the biggest such box."""
    V = T.reshape(-1, 3)
    lo, hi = V.min(0), V.max(0)
    c = (lo + hi) / 2
    best = None
    for ax in range(3):
        o = [k for k in range(3) if k != ax]
        ts = np.linspace(lo[ax] + 0.01, hi[ax] - 0.01, 24)
        h = 0.0
        for r in np.linspace(0.005, min(hi[o[0]] - lo[o[0]], hi[o[1]] - lo[o[1]]) / 2, 60):
            q = []
            for t in ts:
                for s0 in (-1, 1):
                    for s1 in (-1, 1):
                        p = c.copy(); p[ax] = t; p[o[0]] += s0 * r; p[o[1]] += s1 * r; q.append(p)
            if not gb.inside(np.array(q), T).all():
                break
            h = r
        if h < 0.015:
            continue
        blo, bhi = c.copy(), c.copy()
        blo[ax], bhi[ax] = lo[ax], hi[ax]
        blo[o] -= h; bhi[o] += h
        v = np.prod(bhi - blo)
        if best is None or v > best[0]:
            best = (v, blo, bhi, ax)
    return None if best is None else best[1:]


def sweep_boxes(m, sw):
    """One box per stone of a curved run, meeting its neighbours (see the header)."""
    path, normals, stones, v0, v1 = sw
    step = stones or STEP
    bm = m.bm
    bm.verts.ensure_lookup_table()
    vset = set(range(v0, v1))
    faces = [f for f in bm.faces if all(v.index in vset for v in f.verts)]
    T = tris_of(faces)
    cen = T.mean(1)
    pts = [gl(p) for p in path]
    tan = [(pts[min(k + 1, len(pts) - 1)] - pts[max(k - 1, 0)]) for k in range(len(pts))]
    tan = [t / np.linalg.norm(t) for t in tan]
    nrm = [gl(n) for n in normals]
    joints = [(pts[k], tan[k]) for k in range(step, len(pts) - 1, step)]
    nblk = len(joints) + 1
    blk = np.zeros(len(T), int)
    for p, t in joints:
        blk += ((cen - p) @ t > 0)
    boxes = []
    for b in range(nblk):
        k0 = b * step; k1 = min(k0 + step, len(pts) - 1)
        along = pts[k1] - pts[k0]; along /= np.linalg.norm(along)
        km = (k0 + k1) // 2
        through = np.cross(tan[km], nrm[km]); through /= np.linalg.norm(through)
        across = np.cross(through, along)
        R = np.stack([along, across, through], 1)
        Tb = T[blk == b]
        if len(Tb) == 0:
            boxes.append(None); continue
        Vb = Tb.reshape(-1, 3); mid = Vb.mean(0)
        best = None
        for off in np.linspace(-0.25, 0.25, 7):
            o = mid + across * off
            r = gb.grow_box((Vb - o) @ R, (Tb - o) @ R, seed=np.zeros(3))
            if r is not None and (best is None or np.prod(r[1] - r[0]) > best[0]):
                best = (np.prod(r[1] - r[0]), r[0] + R.T @ (o - mid), r[1] + R.T @ (o - mid))
        if best is None:
            boxes.append(None); continue
        lo, hi = best[1], best[2]
        boxes.append([R, mid + R @ ((lo + hi) / 2), hi - lo])
    # symmetric runs (arches): mirror the left half so both sides match
    sym = all(np.min([np.linalg.norm(q - np.array([-p[0], p[1], p[2]])) for q in pts]) < 1e-4 for p in pts)
    if sym and all(b is not None for b in boxes):
        Mx = np.diag([-1.0, 1.0, 1.0])
        half = nblk // 2
        out = boxes[:half]
        if nblk % 2:
            R, c, s = boxes[half]
            # the middle stone: centred, level along x
            out.append([np.stack([np.array([1.0, 0, 0]), np.cross(R[:, 2], [1.0, 0, 0]), R[:, 2]], 1), np.array([0.0, c[1], c[2]]), s])
        for R, c, s in reversed(boxes[:half]):
            R2 = Mx @ R @ Mx
            R2[:, 0] *= -1; R2[:, 2] *= -1               # keep the frame right-handed and running up the arch
            out.append([R2, Mx @ c, s])
        boxes = out
    # stretch each along its stone to overlap the next at the joints; the run's two ends
    # (where it meets a pier or wall) are left where the stone ends
    g2 = np.stack(np.meshgrid(np.linspace(-0.5, 0.5, 5), np.linspace(-0.5, 0.5, 5), indexing="ij"), -1).reshape(-1, 2)
    ends_planes = [(pts[0], -tan[0]), (pts[-1], tan[-1])]
    out = []
    for b in boxes:
        if b is None:
            continue
        R, c, s = b
        ax = R[:, 0]
        ends = []
        for sgn in (-1, 1):
            lim = None
            for p, t in joints:
                den = ax @ t
                if abs(den) < 1e-6:
                    continue
                d = ((p - c) @ t) / den
                if d * sgn > 0 and (lim is None or abs(d) < lim):
                    lim = abs(d) + OVERLAP
            for p, t in ends_planes:
                den = ax @ t
                if abs(den) < 1e-6:
                    continue
                d = ((p - c) @ t) / den
                if d * sgn > 0 and (lim is None or abs(d) < lim):
                    lim = abs(d)
            lim = s[0] / 2 if lim is None else max(lim, s[0] / 2)
            e = s[0] / 2
            while e + 0.01 <= lim + 1e-9:
                face = np.zeros((len(g2), 3)); face[:, 0] = sgn * (e + 0.01)
                face[:, 1] = g2[:, 0] * s[1] * 0.98; face[:, 2] = g2[:, 1] * s[2] * 0.98
                if gb.inside(c + face @ R.T, T).mean() < 0.7:      # a corner may round past the curve a little
                    break
                e += 0.01
            ends.append(sgn * e)
        s2 = s.copy(); s2[0] = ends[1] - ends[0]
        out.append({"rot": R, "c": c + ax * (ends[0] + ends[1]) / 2, "size": s2, "along": 0})
    return out, joints, vset


def piece_spec(name):
    m = BUILD.get(name, PIECES[name])()
    assert not isinstance(m, list), name + ": multi-part pieces aren't handled yet"
    bm = m.bm
    bm.verts.index_update(); bm.faces.index_update()
    bm.verts.ensure_lookup_table(); bm.faces.ensure_lookup_table()
    boxes, joints, used = [], [], set()
    for sw in m.sweeps:
        bx, jt, vset = sweep_boxes(m, sw)
        boxes += bx; joints += [[p.tolist(), t.tolist()] for p, t in jt]; used |= vset
    kinds = {"block": 0, "curved": len(boxes), "turned": 0, "filled": 0}
    for v0, v1 in m.lathes:
        vset = set(range(v0, v1))
        faces = [f for f in bm.faces if all(v.index in vset for v in f.verts)]
        T = tris_of(faces)
        r = turned_box(T)
        used |= vset
        if r is not None:
            boxes.append({"rot": np.eye(3), "c": (r[0] + r[1]) / 2, "size": r[1] - r[0], "along": int(r[2])}); kinds["turned"] += 1
    for faces in bm_shells(bm):
        if all(v.index in used for f in faces for v in f.verts):
            continue
        blk = as_block(faces)
        if blk is not None:
            A, c, s = blk
            boxes.append({"rot": A, "c": c, "size": s, "along": int(np.argmax(s))}); kinds["block"] += 1
            continue
        T = tris_of(faces)
        V = T.reshape(-1, 3)
        # a plain slab that isn't square to the axes (a sloped coping): its own tight box
        R, c, s = gb.obb(V)
        g = np.stack(np.meshgrid(*[np.linspace(-0.45, 0.45, 5)] * 3, indexing="ij"), -1).reshape(-1, 3)
        if gb.inside(c + (g * s) @ R.T, T).mean() >= 0.97:
            boxes.append({"rot": R, "c": c, "size": s, "along": int(np.argmax(s))}); kinds["block"] += 1
            continue
        vol = np.prod(V.max(0) - V.min(0))
        for R, c, s, _ in fill_boxes(T, 4 if vol > 0.3 else 1):
            boxes.append({"rot": R, "c": c, "size": s, "along": int(np.argmax(s))}); kinds["filled"] += 1
    return boxes, joints, kinds


def to_tuples(boxes):
    return [(np.array(b["rot"]), np.array(b["c"]), np.array(b["size"]), 1.0) for b in boxes]


def load_glb_tris(path):
    js, bin_ = gb.read(path)
    P, I = [], []
    for n in js["nodes"]:
        if "mesh" not in n:
            continue
        for pr in js["meshes"][n["mesh"]]["primitives"]:
            p = gb.acc(js, bin_, pr["attributes"]["POSITION"]).astype(np.float64)
            I.append(gb.acc(js, bin_, pr["indices"]).astype(np.int64) + sum(len(x) for x in P)); P.append(p)
    P = np.vstack(P); I = np.concatenate(I)
    return js, bin_, [T for V, T in gb.shells(P, I)]


def inside_any(q, shl):
    """In stone (any of the separate stones: where two overlap, parity alone would say no)."""
    hit = np.zeros(len(q), bool)
    for T in shl:
        a, b = T.reshape(-1, 3).min(0), T.reshape(-1, 3).max(0)
        sel = np.all((q >= a - 1e-6) & (q <= b + 1e-6), 1) & ~hit
        if sel.any():
            hit[np.nonzero(sel)[0][gb.inside(q[sel], T)]] = True
    return hit


def box_fill(b, T, n=4):
    g = np.stack(np.meshgrid(*[np.linspace(-0.4, 0.4, n)] * 3, indexing="ij"), -1).reshape(-1, 3)
    R, c, s = np.array(b["rot"]), np.array(b["c"]), np.array(b["size"])
    return inside_any(c + (g * s) @ R.T, T).mean()


def intact(kit_dir, spec_dir, names):
    os.makedirs(spec_dir, exist_ok=True)
    for name in names:
        boxes, joints, kinds = piece_spec(name)
        js, bin_, T = load_glb_tris(os.path.join(kit_dir, name + ".glb"))
        # the piece in the game must be the piece we built: every box should sit in its stone
        fills = [box_fill(b, T) for b in boxes]
        bad = [i for i, f in enumerate(fills) if f < 0.75]
        spec = {"piece": name, "overlap": OVERLAP,
                "joints": joints,               # [point, direction along the run] in glTF coords
                "boxes": [{"centre": np.round(b["c"], 4).tolist(), "size": np.round(b["size"], 4).tolist(),
                           "rot": np.round(np.array(b["rot"]), 5).tolist(), "along": b["along"]} for b in boxes]}
        json.dump(spec, open(os.path.join(spec_dir, name + ".json"), "w"), indent=1)
        gb.write_boxes(js, bin_, os.path.join(kit_dir, name + ".glb"), to_tuples(boxes))
        print("BOXES %-22s %2d boxes (%d blocks, %d curved, %d turned, %d filled), %d joints%s" % (
            name, len(boxes), kinds["block"], kinds["curved"], kinds["turned"], kinds["filled"], len(joints),
            "" if not bad else "  CHECK: boxes %s sit only %s in stone" % (bad, [round(fills[i], 2) for i in bad])))


def variant(spec_dir, name, src, dst):
    spec = json.load(open(os.path.join(spec_dir, name + ".json")))
    js, bin_, T = load_glb_tris(src)
    g = np.stack(np.meshgrid(np.linspace(-0.4, 0.4, 4), np.linspace(-0.4, 0.4, 4), indexing="ij"), -1).reshape(-1, 2)
    kept = []
    for b in spec["boxes"]:
        R, c, s, L = np.array(b["rot"]), np.array(b["centre"]), np.array(b["size"]), b["along"]
        o = [k for k in range(3) if k != L]
        n_sl = 10
        present = []
        for i in range(n_sl):
            loc = np.zeros((len(g), 3)); loc[:, L] = ((i + 0.5) / n_sl - 0.5) * s[L]
            loc[:, o[0]] = g[:, 0] * s[o[0]]; loc[:, o[1]] = g[:, 1] * s[o[1]]
            present.append(inside_any(c + loc @ R.T, T).mean() >= 0.8)
        best, run = (0, 0, 0), None
        for i, p in enumerate(present + [False]):
            if p and run is None: run = i
            if not p and run is not None:
                if i - run > best[0]: best = (i - run, run, i)
                run = None
        if best[0] < 3:                              # under 30% of the stone left: it's gone
            continue
        a, z = best[1] / n_sl - 0.5, best[2] / n_sl - 0.5
        s2 = s.copy(); s2[L] = (z - a) * s[L]
        c2 = c + R[:, L] * ((a + z) / 2) * s[L]
        # where the stone has been cut back across its sides (a sheared corner, a slab broken
        # on the slant), draw each side of the box in until it is back in the stone
        gs = np.linspace(-0.47, 0.47, 6)
        lo_b = -s2 / 2; hi_b = s2 / 2
        for it in range(40):
            moved = False
            for k in o:
                kk = [x for x in o if x != k][0]
                for sg in (-1, 1):
                    pts = []
                    for u in gs:
                        for w in gs:
                            p = np.zeros(3)
                            p[k] = (hi_b[k] if sg > 0 else lo_b[k]) - sg * 0.01
                            p[L] = lo_b[L] + (u + 0.5) * (hi_b[L] - lo_b[L])
                            p[kk] = lo_b[kk] + (w + 0.5) * (hi_b[kk] - lo_b[kk])
                            pts.append(p)
                    if inside_any(c2 + np.array(pts) @ R.T, T).mean() < 0.95 and hi_b[k] - lo_b[k] > 0.1:
                        step = 0.03 * s[k]
                        if sg > 0: hi_b[k] -= step
                        else: lo_b[k] += step
                        moved = True
            if not moved:
                break
        c2 = c2 + R @ ((lo_b + hi_b) / 2)
        s2 = hi_b - lo_b
        kept.append((R, c2, s2, 1.0))
    gb.write_boxes(js, bin_, dst, kept)
    print("BOXES %-22s %d of %d kept" % (os.path.basename(dst), len(kept), len(spec["boxes"])))


if argv[0] == "intact":
    intact(argv[1], argv[2], argv[3:])
elif argv[0] == "variant":
    variant(argv[1], argv[2], argv[3], argv[4])
