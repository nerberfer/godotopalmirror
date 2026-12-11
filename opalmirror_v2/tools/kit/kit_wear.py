# Wear for the gothic kit: centuries of ruin applied to any piece, only ever by taking
# stone away. Used by kit_build.py (it needs that file's M class and the bpy module).
#
#   wear(m, seed, amount, protect=[...], anchors=[...])
#
# The piece is still a set of separate shells (each lathe, box or sweep its own closed
# solid) when this runs, before the chamfer and the triangulation. Every change is a plane
# cut on ONE shell (the stone beyond the plane is removed and the cut capped), so nothing
# is ever added. Three kinds, the way the broken-column references break:
#   chips   a corner or arris knocked off (a small wedge, a crisp flat face)
#   spalls  a shallow slab cleaved off a broad face (a slightly tilted cut)
#   snaps   a slender member (baluster, rail, shaft, arch ring) broken through at a slant:
#           upright members lose their top, beams and arches lose a stretch (a gap)
# Every cut must stay local: where its plane crosses the shell it may only touch stone
# near the chosen spot (a plane is endless; this stops it slicing a far part of the same
# shell). Protected boxes (where a piece meets its neighbours, so it stays recognisable and
# still lines up in a run) are never cut. Last, anything left that no longer rests on the
# ground (or on an anchor box, for pieces hung from walls), directly or through stone it
# touches, has fallen and is removed; so are crumbs too small to matter.
import bmesh, math, random
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree


# ---------------- shells ----------------

def shells(bm):
    """Connected solids: lists of faces."""
    bm.faces.ensure_lookup_table()
    seen, out = set(), []
    for f0 in bm.faces:
        if f0 in seen:
            continue
        comp, todo = [], [f0]
        seen.add(f0)
        while todo:
            f = todo.pop()
            comp.append(f)
            for e in f.edges:
                for g in e.link_faces:
                    if g not in seen:
                        seen.add(g)
                        todo.append(g)
        out.append(comp)
    return out


def shell_verts(faces):
    return list({v for f in faces for v in f.verts})


def shell_edges(faces):
    return list({e for f in faces for e in f.edges})


def bounds(verts):
    lo = Vector((min(v.co.x for v in verts), min(v.co.y for v in verts), min(v.co.z for v in verts)))
    hi = Vector((max(v.co.x for v in verts), max(v.co.y for v in verts), max(v.co.z for v in verts)))
    return lo, hi


def in_box(p, box, pad=0.0):
    lo, hi = box
    return all(lo[i] - pad <= p[i] <= hi[i] + pad for i in range(3))


# ---------------- one cut ----------------

def plane_ok(faces, co, no, site, reach, depth=None, protect=(), keep_some=True):
    """Would cutting this shell with the plane (removing the side the normal points to)
    stay local and legal? Returns False if: nothing would go; everything would go (unless
    allowed); the plane crosses the shell anywhere further than `reach` from the site; any
    removed stone sticks out more than `depth` beyond the plane; or it touches a protected
    box."""
    vs = shell_verts(faces)
    d = {v: (v.co - co).dot(no) for v in vs}
    out = [v for v in vs if d[v] > 1e-5]
    if not out or (keep_some and len(out) == len(vs)):
        return False
    if depth is not None and max(d[v] for v in out) > depth:
        return False
    for v in out:
        if (v.co - site).length > reach + (depth or 0.0) + 0.05 and depth is not None:
            return False
        for b in protect:
            if in_box(v.co, b):
                return False
    for e in shell_edges(faces):
        a, b = e.verts
        da, db = d[a], d[b]
        if (da > 0) != (db > 0):
            t = da / (da - db)
            x = a.co.lerp(b.co, t)
            if (x - site).length > reach:
                return False
            for bx in protect:
                if in_box(x, bx):
                    return False
    return True


def cut_shell(bm, faces, co, no, rough, rng):
    """Remove the shell's stone beyond the plane and cap the cut (crisp when rough is 0,
    else lightly broken up by a few cm, never spiked)."""
    geom = shell_verts(faces) + shell_edges(faces) + list(faces)
    res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_outer=True)
    cut = [e for e in res['geom_cut'] if isinstance(e, bmesh.types.BMEdge) and e.is_valid]
    if not cut:
        return
    filled = bmesh.ops.holes_fill(bm, edges=cut, sides=0)['faces']
    bmesh.ops.recalc_face_normals(bm, faces=[f for f in bm.faces])
    if filled and rough > 0.0:
        tri = bmesh.ops.triangulate(bm, faces=filled)['faces']
        sub = bmesh.ops.subdivide_edges(bm, edges=list({e for f in tri for e in f.edges}), cuts=1, use_grid_fill=True)
        for v in sub['geom_inner'] + sub['geom_split']:
            if isinstance(v, bmesh.types.BMVert):
                v.co += Vector(no) * rng.uniform(-rough, rough)
    bm.normal_update()


def shell_at(bm, p):
    """The shell a point lies in: the smallest one whose bounds hold it (a member's own
    stone, not a neighbour that happens to have a vertex nearer); else the nearest."""
    best, bv = None, 1e18
    near, nd = None, 1e9
    for s in shells(bm):
        vs = shell_verts(s)
        lo, hi = bounds(vs)
        if in_box(p, (lo, hi), 0.01):
            vol = max(hi.x - lo.x, 1e-3) * max(hi.y - lo.y, 1e-3) * max(hi.z - lo.z, 1e-3)
            if vol < bv:
                bv, best = vol, s
        dd = min((v.co - p).length for v in vs)
        if dd < nd:
            nd, near = dd, s
    return best if best is not None else near


# ---------------- the three kinds of damage ----------------

def thin(faces):
    """The shell's smallest extent (its thickness, roughly)."""
    lo, hi = bounds(shell_verts(faces))
    return min(hi - lo)


def tilt(v, rng, lo, hi):
    """v turned by a random angle between lo and hi (radians) about a random axis across it."""
    v = Vector(v).normalized()
    a = v.orthogonal().normalized()
    a.rotate(Matrix.Rotation(rng.uniform(0, math.tau), 3, v))
    return (Matrix.Rotation(rng.uniform(lo, hi), 3, a) @ v).normalized()


def chip(bm, rng, protect, scale, bite=0.3):
    """Knock a corner or an arris off some shell."""
    for _ in range(30):
        ss = shells(bm)
        s = rng.choice(ss)
        vs = shell_verts(s)
        # stone goes first at its tops: the higher a corner, the likelier it's knocked off
        z0 = min(x.co.z for x in vs); z1 = max(x.co.z for x in vs); span = max(z1 - z0, 1e-3)
        v = rng.choices(vs, weights=[(0.25 + (x.co.z - z0) / span) ** 1.5 for x in vs])[0]
        fn = [f.normal for f in v.link_faces if f in s]
        if len(fn) < 2:
            continue
        spread = max(a.angle(b, 0) for a in fn for b in fn)
        if spread < math.radians(50):
            continue                                   # not a corner or edge
        n = sum(fn, Vector()).normalized()
        if n.length < 0.5:
            continue
        n = tilt(n, rng, 0.0, 0.45)
        depth = min(rng.uniform(0.04, 0.2) * scale, bite * thin(s))      # never more than a bite of a thin part
        co = v.co - n * depth
        if plane_ok(s, co, n, v.co, 0.38 * scale, depth + 0.01, protect):
            cut_shell(bm, s, co, n, 0.0, rng)
            return True
    return False


def spall(bm, rng, protect, scale, bite=0.25):
    """Cleave a shallow slab off a broad face: a cut a little off the face's angle."""
    for _ in range(30):
        ss = shells(bm)
        s = rng.choice(ss)
        big = [f for f in s if f.calc_area() > 0.04 * scale * scale]
        if not big:
            continue
        f = rng.choice(big)
        p = f.calc_center_median()
        n = tilt(f.normal, rng, math.radians(9), math.radians(22))
        co = p - f.normal * rng.uniform(0.0, 0.03 * scale)
        if plane_ok(s, co, n, p, 0.9 * scale, min(0.3 * scale, bite * thin(s)), protect):
            cut_shell(bm, s, co, n, 0.0, rng)
            return True
    return False


def snap(bm, members, rng, protect):
    """Break a slender member through at a slant: an upright loses its top; a beam or an
    arch loses a stretch."""
    slender = [mb for mb in members if mb['slender']]
    for _ in range(30):
        if not slender:
            return False
        mb = rng.choices(slender, weights=[x['length'] for x in slender])[0]   # long members (rails, rings) break more often
        t = rng.uniform(0.3, 0.8)
        p, tan = mb['at'](t)
        s = shell_at(bm, p)
        if s is None or (shell_verts(s) and min((v.co - p).length for v in shell_verts(s)) > mb['thick'] * 2):
            continue
        reach = mb['thick'] * 1.6
        if mb['kind'] == 'up':
            n = tilt(Vector((0, 0, 1)), rng, math.radians(15), math.radians(38))
            if plane_ok(s, p, n, p, reach, None, protect):
                cut_shell(bm, s, p, n, 0.012, rng)
                return True
        else:
            gap = rng.uniform(0.15, 0.55) * mb['length'] / 2.0
            n1 = tilt(tan, rng, math.radians(15), math.radians(40))
            n2 = tilt(-tan, rng, math.radians(15), math.radians(40))
            p2 = p + tan * gap
            if not (plane_ok(s, p, n1, p, reach, None, protect) and plane_ok(s, p2, n2, p2, reach, None, protect)):
                continue
            # the stretch between the two cuts goes: split the shell in two copies, cut each
            dup = bmesh.ops.duplicate(bm, geom=shell_verts(s) + shell_edges(s) + list(s))
            other = [g for g in dup['geom'] if isinstance(g, bmesh.types.BMFace)]
            cut_shell(bm, s, p, n1, 0.012, rng)
            cut_shell(bm, other, p2, n2, 0.012, rng)
            return True
    return False


def collapse(bm, rng, protect):
    """A whole section gives way: one big slanting break through every part it crosses,
    toward one end of the piece. At least one protected end must survive it."""
    lo, hi = bounds(list(bm.verts))
    size = hi - lo
    ax = 0 if size.x >= size.y else 1
    for _ in range(20):
        side = rng.choice((-1, 1))
        d = Vector((0, 0, 0)); d[ax] = side
        n = (d * math.cos(rng.uniform(0.45, 1.0)) + Vector((0, 0, 1)) * math.sin(rng.uniform(0.45, 1.0))).normalized()
        n = tilt(n, rng, 0.0, 0.25)
        frac = rng.uniform(0.15, 0.45)
        co = (lo + hi) / 2 + d * size[ax] * (0.5 - frac) + Vector((0, 0, rng.uniform(-0.1, 0.25) * size.z))
        doomed = [b for b in protect if any(((Vector(c) - co).dot(n) > 0) for c in (b[0], b[1], Vector((b[0].x, b[0].y, b[1].z)), Vector((b[1].x, b[1].y, b[0].z))))]
        if protect and len(doomed) >= len(protect):
            continue                                   # it would take every end: no longer recognisable
        survivors = [b for b in protect if b not in doomed]
        cut_any = False
        for s in shells(bm):
            vs = shell_verts(s)
            if not any((v.co - co).dot(n) > 1e-5 for v in vs):
                continue
            if any(in_box(v.co, b) for v in vs for b in survivors) and not all((v.co - co).dot(n) > 1e-5 for v in vs):
                if not plane_ok(s, co, n, co, 1e9, None, survivors):
                    continue
            if all((v.co - co).dot(n) > 1e-5 for v in vs):
                bmesh.ops.delete(bm, geom=list(s), context='FACES')     # wholly beyond: gone
            else:
                cut_shell(bm, s, co, n, 0.0, rng)       # (a big face: left flat, roughening it makes flaps)
            cut_any = True
        if cut_any:
            return True
    return False


def loosen(bm, rng, protect, max_size=2.0):
    """A whole block falls out of a piece built of blocks (an arch's voussoirs)."""
    ss = shells(bm)
    if len(ss) < 4:
        return False
    # the higher a stone, the likelier it fell (arches lose the crown and keep their legs)
    zs = [sum(v.co.z for v in shell_verts(x)) / max(len(shell_verts(x)), 1) for x in ss]
    z0, z1 = min(zs), max(zs)
    weights = [0.15 + ((z - z0) / max(z1 - z0, 1e-3)) ** 2 for z in zs]
    for _ in range(20):
        s = rng.choices(ss, weights=weights)[0]
        vs = shell_verts(s)
        lo, hi = bounds(vs)
        if (hi - lo).length > max_size or any(in_box(v.co, b) for v in vs for b in protect):
            continue
        bmesh.ops.delete(bm, geom=list(s), context='FACES')
        return True
    return False


def _thickness(faces):
    """How thin a shell really is: its smallest extent across any of its own face
    directions (a slanted blade is thin even when its bounds are not)."""
    vs = shell_verts(faces)
    best = 1e9
    dirs = []
    for f in faces:
        n = f.normal
        if n.length > 0.5 and all(abs(n.dot(d)) < 0.97 for d in dirs):
            dirs.append(n.copy())
        if len(dirs) >= 12:
            break
    for d in dirs:
        ds = [v.co.dot(d) for v in vs]
        best = min(best, max(ds) - min(ds))
    return best


# ---------------- what fell ----------------

def prune(bm, anchors, ground_z, protect=(), crumb=0.12, sliver=0.07):     # (no blades or shards left standing)
    """Remove crumbs and slivers (stone that thin would have crumbled: a blade left between
    two cuts), then everything not resting on the ground (or an anchor box), directly or
    through shells it touches."""
    ss = shells(bm)
    info = []
    for s in ss:
        vs = shell_verts(s)
        lo, hi = bounds(vs)
        info.append((s, vs, lo, hi))
    def gone_small(i):
        s, vs, lo, hi = i
        if any(in_box(v.co, b) for v in vs for b in protect):
            return False
        return (hi - lo).length < crumb or _thickness(s) < sliver
    keep = [i for i in info if not gone_small(i)]
    drop = [i for i in info if gone_small(i)]
    trees = []
    for s, vs, lo, hi in keep:
        idx = {v: k for k, v in enumerate(vs)}
        tris = []
        for f in s:
            fv = [idx[v] for v in f.verts]
            for k in range(1, len(fv) - 1):
                tris.append((fv[0], fv[k], fv[k + 1]))
        trees.append(BVHTree.FromPolygons([v.co.copy() for v in vs], tris))
    n = len(keep)
    grounded = []
    for s, vs, lo, hi in keep:
        g = lo.z <= ground_z + 0.02
        for b in anchors:
            if any(in_box(v.co, b, 0.02) for v in vs):
                g = True
        grounded.append(g)
    touch = [[False] * n for _ in range(n)]
    for a in range(n):
        la, ha = keep[a][2], keep[a][3]
        for b in range(a + 1, n):
            lb, hb = keep[b][2], keep[b][3]
            if any(la[i] > hb[i] + 0.02 or lb[i] > ha[i] + 0.02 for i in range(3)):
                continue
            hit = any(trees[b].find_nearest(v.co, 0.015)[0] is not None for v in keep[a][1]) or \
                  any(trees[a].find_nearest(v.co, 0.015)[0] is not None for v in keep[b][1]) or \
                  bool(trees[a].overlap(trees[b]))
            touch[a][b] = touch[b][a] = hit
    ok = set(k for k in range(n) if grounded[k])
    todo = list(ok)
    while todo:
        k = todo.pop()
        for j in range(n):
            if touch[k][j] and j not in ok:
                ok.add(j)
                todo.append(j)
    gone = [keep[k] for k in range(n) if k not in ok] + drop
    for s, vs, lo, hi in gone:
        bmesh.ops.delete(bm, geom=list(s), context='FACES')
    loose = [v for v in bm.verts if not v.link_faces]
    if loose:
        bmesh.ops.delete(bm, geom=loose, context='VERTS')
    return len(gone)


# ---------------- the whole treatment ----------------

def wear(m, seed, amount, protect=(), anchors=(), scale=1.0):
    """Ruin piece m (an M, still in separate shells) in place. amount 0..1: how far gone.
    protect: boxes ((lo), (hi)) never cut. anchors: boxes that hold a piece up besides the
    ground (a wall it's fixed to). Returns a short report."""
    rng = random.Random(seed)
    bm = m.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])     # outward, and up to date, before reading any
    bm.normal_update()
    ground_z = min(v.co.z for v in bm.verts)
    protect = [(Vector(a), Vector(b)) for a, b in protect]
    anchors = [(Vector(a), Vector(b)) for a, b in anchors]
    keep_shells = [p for p in protect]
    n_chip = 3 + int(round(amount * 11))
    n_spall = 1 + int(round(amount * 4))
    n_snap = int(round(amount * 3.5))
    bite = 0.25 + 0.2 * amount                      # how deep chips and spalls may eat into a part
    done = {'chip': 0, 'spall': 0, 'snap': 0}
    ops = ['snap'] * n_snap + ['spall'] * n_spall + ['chip'] * n_chip   # big breaks first, chips on what's left
    nb = len(shells(bm))
    blocks = getattr(m, 'blocks', False)
    if blocks:                                  # built of blocks: more of them can fall the further gone it is
        ops = ["snap"] * max(1, int(amount * 3.0 + 0.2)) + ["spall"] * n_spall + ["chip"] * n_chip     # 1, 2 or 3 stones
    if amount >= 0.8 and not blocks:
        ops = ['collapse'] + ops                     # far gone: a whole section has given way
    for op in ops:
        if op == 'collapse':
            done['collapse'] = done.get('collapse', 0) + collapse(bm, rng, protect)
            continue
        if op == 'snap' and blocks:
            done[op] += loosen(bm, rng, protect)      # built of blocks: a stone falls out instead
        elif op == 'snap':
            done[op] += snap(bm, m.members, rng, protect)
        elif op == 'spall':
            done[op] += spall(bm, rng, protect, scale, bite)
        else:
            done[op] += chip(bm, rng, protect, scale, bite)
    done['fell'] = prune(bm, anchors, ground_z, protect)
    # every protected box must still hold stone (the piece stays recognisable)
    done['intact'] = (not keep_shells) or any(any(in_box(v.co, b) for v in bm.verts) for b in keep_shells)
    return done
