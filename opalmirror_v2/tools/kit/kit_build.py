# The gothic kit, batch 1: modular architecture pieces for the new level generator.
# Every piece is under 1,000 triangles. Blender Z-up (glTF export makes it Godot Y-up);
# origin at the floor centre of each piece unless noted; sizes in metres.
# Forms follow the Viollet-le-Duc references (clustered piers, pointed arches, chamfered
# ribs, moulded door frames, turned balusters).
#   python3 kit_build.py -- <outdir>
import bpy, bmesh, math, sys, os, random
from mathutils import Vector, Matrix

OUT = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'out'
os.makedirs(OUT, exist_ok=True)
R = random.Random(11)
BEVEL = 0.035                       # style B chamfer width (m)
CAP, CAP_COMPLEX = 1000, 1200       # triangle budgets; the bigger one for moulded pieces
COMPLEX = ('_worn', 'brazier_bowl', 'arch', 'capital', 'doorway', 'window', 'alcove', 'balcony', 'great_', 'spiral', 'dais', 'gallery')
NO_BEVEL = ('stair_step',)          # scaled in every direction in game: a chamfer would stretch
NO_CHAMFER = ('brazier_bowl', 'brazier_chain', 'brazier_anchor', 'torch_sconce')   # round iron: no chamfers (still shaded)


class M:
    """Geometry for one piece."""
    def __init__(self):
        self.bm = bmesh.new()
        self.members = []           # slender parts (for wear: where a snap can happen)
        self.blocks = False
        self.lathes = []            # [first vert, end vert]: turned stones (balusters, shafts)
        self.sweeps = []            # [path, normals, stones, first vert, end vert]: curved stone runs
                                    # (kit_boxes.py writes their joint lines down from these)

    def _member(self, kind, at, length, thick):
        self.members.append({'kind': kind, 'at': at, 'length': length, 'thick': thick, 'slender': length > 3.0 * thick})

    def v(self, p):
        return self.bm.verts.new(p)

    def f(self, vs):
        try:
            return self.bm.faces.new(vs)
        except ValueError:
            return None

    def lathe(self, prof, sides=8, rot=math.pi / 8, at=Vector(), caps=True):
        """prof: [(z, r), ...] bottom to top."""
        self.bm.verts.ensure_lookup_table()
        self.lathes.append([len(self.bm.verts), len(self.bm.verts) + len(prof) * sides])   # (kit_boxes.py: one upright box each)
        rings = []
        for z, r in prof:
            rings.append([self.v(at + Vector((math.cos(rot + 2 * math.pi * i / sides) * r, math.sin(rot + 2 * math.pi * i / sides) * r, z))) for i in range(sides)])
        for a, b in zip(rings, rings[1:]):
            for i in range(sides):
                j = (i + 1) % sides
                self.f((a[i], a[j], b[j], b[i]))
        if caps:
            self.f(rings[0][::-1]); self.f(rings[-1])
        z0, z1 = prof[0][0], prof[-1][0]
        if caps and z1 > z0:
            rmax = max(r for z, r in prof)
            self._member('up', lambda t, at=at.copy(), z0=z0, z1=z1: (at + Vector((0, 0, z0 + (z1 - z0) * t)), Vector((0, 0, 1))), z1 - z0, 2 * rmax)
        return rings

    def box(self, c, h, rot=0.0, tilt=Vector()):
        m = Matrix.Rotation(rot, 4, 'Z') @ Matrix.Rotation(tilt.x, 4, 'X') @ Matrix.Rotation(tilt.y, 4, 'Y')
        p = [self.v(Vector(c) + (m @ Vector((h[0] * sx, h[1] * sy, h[2] * sz)).to_4d()).to_3d())
             for sz in (-1, 1) for sy in (-1, 1) for sx in (-1, 1)]
        for q in ((0, 2, 3, 1), (4, 5, 7, 6), (0, 1, 5, 4), (2, 6, 7, 3), (0, 4, 6, 2), (1, 3, 7, 5)):
            self.f([p[k] for k in q])
        k = max(range(3), key=lambda i: h[i])
        ax = Vector((0, 0, 0)); ax[k] = 1.0
        d = (m @ ax.to_4d()).to_3d().normalized()
        second = sorted(h)[1]
        kind = 'up' if abs(d.z) > 0.7 else 'beam'
        self._member(kind, lambda t, c=Vector(c), d=d, hk=h[k], kind=kind: ((c - d * hk + d * 2 * hk * t) if kind == 'beam' else (c - d * hk + d * 2 * hk * t), d if d.z >= 0 else -d), 2 * h[k], 2 * second)

    def sweep(self, path, normals, profile, closed=True, stones=0):
        """Sweep a 2D profile [(u, v)] along a path; u runs along the given normal, v across (Y).
        stones: build it as separate blocks of this many segments each (an arch of voussoirs,
        each its own closed stone), for pieces that will be worn."""
        ring_pts = []
        for k, p in enumerate(path):
            t = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
            n = normals[k]
            b = t.cross(n).normalized()
            ring_pts.append([p + n * u + b * w for u, w in profile])
        m = len(profile)
        self.bm.verts.ensure_lookup_table()
        v_first = len(self.bm.verts)
        if stones:
            self.blocks = True          # built of separate blocks (wear lets whole stones fall)
        groups = [(0, len(path) - 1)] if not stones else [(k, min(k + stones, len(path) - 1)) for k in range(0, len(path) - 1, stones)]
        rings = []
        for g0, g1 in groups:
            rs = [[self.v(q) for q in ring_pts[k]] for k in range(g0, g1 + 1)]
            for a, c in zip(rs, rs[1:]):
                for i in range(m if closed else m - 1):
                    j = (i + 1) % m
                    self.f((a[i], a[j], c[j], c[i]))
            self.f(rs[0][::-1]); self.f(rs[-1])
            rings += rs if not rings else rs[1:]
        seg = [(path[k + 1] - path[k]).length for k in range(len(path) - 1)]
        total = sum(seg)
        thick = max(max(abs(u) for u, w in profile), max(abs(w) for u, w in profile) * 0.5)
        def at(t, path=list(path), seg=seg, total=total):
            want = t * total
            for k, L in enumerate(seg):
                if want <= L or k == len(seg) - 1:
                    f = min(want / L, 1.0) if L > 0 else 0.0
                    return path[k].lerp(path[k + 1], f), (path[k + 1] - path[k]).normalized()
                want -= L
        self._member('beam', at, total, thick)
        self.sweeps.append([[p.copy() for p in path], [n.copy() for n in normals], stones, v_first, len(self.bm.verts)])
        return rings

    def finish(self, name, bevel_angle=None):
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel_angle is not None:
            # style B: a small chamfer on every sharp edge (curves and flat diagonals are left alone)
            sharp = [e for e in bm.edges if e.is_manifold and e.calc_face_angle(0.0) > math.radians(bevel_angle)]
            if sharp:
                bmesh.ops.bevel(bm, geom=sharp, offset=BEVEL, offset_type='OFFSET', segments=1,
                                affect='EDGES', clamp_overlap=True, profile=0.5)
            bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        uv = bm.loops.layers.uv.verify()
        for face in bm.faces:                       # box projection, 1 texture repeat per 1.5 m
            n = face.normal
            ax = max(range(3), key=lambda i: abs(n[i]))
            for l in face.loops:
                co = l.vert.co
                a, b = [(co.y, co.z), (co.x, co.z), (co.x, co.y)][ax]
                l[uv].uv = (a / 1.5, b / 1.5)
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        return o, len(me.polygons)


def arch_curve(w, k=0.62, n=12, rise_scale=1.0):
    """Points of a pointed arch of span w along X (z up), and inward normals."""
    Rr = w * k; xc = -w / 2 + Rr; ta = math.acos(max(-1, min(1, -xc / Rr)))
    pts, nrm = [], []
    for i in range(n + 1):
        u = i / n; left = u <= 0.5
        t = (math.pi + (ta - math.pi) * (u * 2 if left else (1 - u) * 2))
        x = xc + Rr * math.cos(t); z = Rr * math.sin(t) * rise_scale
        cx = xc
        if not left: x = -x; cx = -xc
        p = Vector((x, 0, z)); c = Vector((cx, 0, 0))
        nn = (c - p); nn.y = 0
        nrm.append(nn.normalized() if nn.length > 1e-6 else Vector((0, 0, -1)))
        pts.append(p)
    # at the crown the two arcs meet at an angle; give the crown (and its neighbours,
    # blended) a straight-down normal so the moulding grows straight up instead of folding
    mid = n // 2
    nrm[mid] = Vector((0, 0, -1))
    for k in (mid - 1, mid + 1):
        if 0 <= k <= n:
            nrm[k] = (nrm[k] + Vector((0, 0, -1))).normalized()
    return pts, nrm


# ---------------- pieces ----------------

def capital(m, z, r):
    m.lathe([(z, r * 0.95), (z + 0.22, r * 1.25), (z + 0.42, r * 1.55)], sides=8)
    m.box((0, 0, z + 0.5), (r * 1.65, r * 1.65, 0.08), rot=math.pi / 4 * 0)        # abacus

def base(m, r):
    m.box((0, 0, 0.15), (r * 1.55, r * 1.55, 0.15))                                  # square plinth
    m.lathe([(0.3, r * 1.4), (0.38, r * 1.45), (0.48, r * 1.2), (0.56, r * 1.05)], sides=8)   # torus moulding

# Modular pillars: base + shaft + capital, any height. The shaft is exactly 1 m tall
# (z 0..1) so the generator stretches it to the height it needs; the stone is mapped in
# world space in game, so stretching never smears it. The base is 0.56 m tall; a capital
# (or a jagged break) sits on the top of the shaft.
PIER_R, COL_R = 0.45, 0.36

def pier_base():
    m = M(); base(m, PIER_R); return m

def pier_shaft():
    m = M(); r = PIER_R
    m.lathe([(0.0, r), (1.0, r)], sides=8, caps=False)
    for i in range(8):                                                               # engaged shafts
        a = 2 * math.pi * i / 8 + math.pi / 8
        sr = 0.14 if i % 2 == 0 else 0.1
        m.lathe([(0.0, sr), (1.0, sr)], sides=6, at=Vector((math.cos(a), math.sin(a), 0)) * (r + sr * 0.2), caps=False)
    return m

def pier_capital():
    m = M(); capital(m, 0.0, PIER_R + 0.12); return m

def fracture(m, keep_below, rough=0.03):
    """Cut the piece with fracture planes and cap the cuts: a stone shaft snaps along a
    slanting plane, often with a second, steeper shear taking a chunk off one side.
    keep_below: [(point, normal)], material above each plane is removed. The fresh faces
    get a slight roughness (a few cm), never spikes."""
    bm = m.bm
    for co, no in keep_below:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_outer=True)
        cut = [e for e in res['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
        if cut:
            filled = bmesh.ops.holes_fill(bm, edges=cut, sides=0)
            faces = filled['faces']
            if faces and rough > 0.0:                # (rough 0: a crisp, flat cleaved face)
                bmesh.ops.triangulate(bm, faces=faces)
                inner = set()
                for f in bm.faces:
                    pass
                tri = bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if abs(f.normal.dot(Vector(no))) > 0.98])['faces']
                sub = bmesh.ops.subdivide_edges(bm, edges=list({e for f in tri for e in f.edges}), cuts=1, use_grid_fill=True)
                for v in sub['geom_inner'] + sub['geom_split']:
                    if isinstance(v, bmesh.types.BMVert):
                        v.co += Vector(no) * R.uniform(-rough, rough)

def broken_shaft(kind, variant):
    """A 1.3 m length of shaft that ends in a break: stack it on a stretched shaft instead
    of a capital. Origin at its foot."""
    m = M()
    ht = 1.3
    if kind == 'great':                                               # a great compound pier's break (12 shafts)
        r = GREAT_R; ht = 1.8
        m.lathe([(0.0, r), (ht, r)], sides=12)
        for i in range(12):
            a = 2 * math.pi * i / 12
            sr = 0.2 if i % 3 == 0 else 0.13
            m.lathe([(0.0, sr), (ht, sr)], sides=6, at=Vector((math.cos(a), math.sin(a), 0)) * (r + sr * 0.25))
        rr = r + 0.25
    elif kind == 'pier':
        r = PIER_R
        m.lathe([(0.0, r), (1.3, r)], sides=8)
        for i in range(8):
            a = 2 * math.pi * i / 8 + math.pi / 8
            sr = 0.14 if i % 2 == 0 else 0.1
            m.lathe([(0.0, sr), (1.3, sr)], sides=6, at=Vector((math.cos(a), math.sin(a), 0)) * (r + sr * 0.2))
        rr = r + 0.15
    else:
        r = COL_R
        m.lathe([(0.0, r), (1.3, r)], sides=10)
        rr = r
    rng = random.Random(100 + variant * 7 + {'pier': 0, 'column': 50, 'great': 80}[kind])
    yaw = rng.uniform(0, math.tau)
    d = Vector((math.cos(yaw), math.sin(yaw), 0))
    tilt = rng.uniform(0.35, 0.6)                                    # slope of the main fracture
    hi = rng.uniform(0.95, 1.15) * ht / 1.3
    planes = [(Vector((0, 0, hi)), (d * math.sin(tilt) + Vector((0, 0, math.cos(tilt)))).normalized())]
    if variant != 1:                                                  # a steeper shear takes a chunk off the high side
        d2 = d.copy(); d2.rotate(Matrix.Rotation(rng.uniform(-0.6, 0.6), 3, 'Z'))
        planes.append((Vector((0, 0, hi - 0.15)) - d2 * rr * 0.35, (-d2 * 0.85 + Vector((0, 0, 0.5))).normalized()))
    if kind == 'great' and variant == 0:                              # a second shear across the front corner: one more plane
        d3 = d.copy(); d3.rotate(Matrix.Rotation(math.radians(115), 3, 'Z'))
        planes.append((Vector((0, 0, hi - 0.55)) + d3 * rr * 0.55, (d3 * 0.8 + Vector((0, 0, 0.6))).normalized()))
    fracture(m, planes, 0.0 if kind in ('pier', 'great') else 0.03)
    return m

def column_base():
    m = M(); base(m, COL_R); return m

def column_shaft():
    m = M(); m.lathe([(0.0, COL_R), (0.98, COL_R)], sides=10, caps=False); return m

def column_capital():
    m = M(); capital(m, 0.0, COL_R + 0.06); return m


def drum_fallen(length=1.0):
    m = M(); r = 0.36
    m.lathe([(-length / 2, r), (length / 2, r)], sides=10)
    o = m
    for v in o.bm.verts:                                                             # lie it down on Y
        v.co = Vector((v.co.x, v.co.z, v.co.y + r))
    return m

def arch_arcade(span=4.2, t=0.55, stones=0):
    """An arcade arch for one bay. Its OUTER edge lands exactly on the pier centres
    (x = +-span/2), so neighbouring arches meet side by side over a pier and never cross.
    The soffit (inner curve) spans span - 2t. Origin at the middle of the springing line."""
    m = M()
    w_in = span - 2 * t
    pts, nrm = arch_curve(w_in, 0.62, 14)
    # moulded arch, two orders, growing outward (away from the arch's centre) from the soffit
    prof = [(0.0, -0.22), (0.0, 0.22), (-0.18, 0.22), (-0.18, 0.4), (-t, 0.4), (-t, -0.4), (-0.18, -0.4), (-0.18, -0.22)]
    m.sweep(pts, nrm, prof, stones=stones)
    return m

def rib(span=1.0):
    """A chamfered vault rib, made for a 1 m span; the generator scales it across the vault."""
    m = M()
    pts, nrm = arch_curve(span, 0.62, 12)
    prof = [(0.0, -0.06), (0.0, 0.06), (-0.08, 0.12), (-0.3, 0.12), (-0.3, -0.12), (-0.08, -0.12)]
    m.sweep(pts, nrm, prof)
    return m

def doorway(w=3.2, h=4.0, depth=0.9):
    m = M(); jamb = 0.5
    spring = h - w * 0.62 * math.sin(math.acos(max(-1, min(1, (w / 2 - w * 0.62) / (w * 0.62))))) * 0.0
    spring = h - 1.6
    for s in (-1, 1):                                                                # jambs with a nook shaft
        m.box((s * (w / 2 + jamb / 2), 0, spring / 2), (jamb / 2, depth / 2, spring / 2))
        m.lathe([(0.0, 0.12), (spring, 0.12)], sides=6, at=Vector((s * (w / 2 + 0.05), -depth / 2 - 0.05, 0)))
        m.box((s * (w / 2 + jamb / 2), 0, spring + 0.08), (jamb / 2 + 0.06, depth / 2 + 0.06, 0.08))   # impost
    pts, nrm = arch_curve(w + 0.1, 0.62, 12, rise_scale=1.6 / ((w + 0.1) * 0.62 * 0.98))
    pts = [p + Vector((0, 0, spring + 0.16)) for p in pts]
    prof = [(0.0, -depth / 2), (0.0, depth / 2), (-0.2, depth / 2), (-0.2, depth / 2 + 0.1), (-0.5, depth / 2 + 0.1),
            (-0.5, -depth / 2 - 0.1), (-0.2, -depth / 2 - 0.1), (-0.2, -depth / 2)]
    m.sweep(pts, nrm, prof)
    return m

def wall_bay(w=4.2, h=6.0, t=0.6):
    """A wall section: plain face, a pilaster up one edge, a string course, and a blind lancet."""
    m = M()
    m.box((0, 0, h / 2), (w / 2, t / 2, h / 2))
    m.box((-w / 2 + 0.25, -t / 2 - 0.15, h / 2), (0.25, 0.15, h / 2))                          # pilaster
    m.box((0, -t / 2 - 0.08, 0.2), (w / 2, 0.08, 0.2))                                       # plinth course
    m.box((0, -t / 2 - 0.1, h * 0.55), (w / 2, 0.1, 0.07))                                    # string course
    pts, nrm = arch_curve(1.2, 0.7, 8)                                                     # blind lancet frame
    pts = [p + Vector((0.3, -t / 2, h * 0.55 + 0.9)) for p in pts]
    nrm = [Vector((n.x, 0, n.z)) for n in nrm]
    m.sweep(pts, nrm, [(0.0, -0.12), (0.0, 0.0), (-0.15, 0.0), (-0.15, -0.12)])
    for s in (-1, 1):
        m.box((0.3 + s * 0.6, -t / 2 - 0.06, h * 0.55 + 0.45), (0.075, 0.06, 0.45))
    return m

def extrude_side(m, prof, half_w):
    """A side profile [(y, z), ...] (counter-clockwise) extruded across X by +-half_w."""
    a = [m.v((-half_w, y, z)) for y, z in prof]
    b = [m.v((half_w, y, z)) for y, z in prof]
    n = len(prof)
    for i in range(n):
        j = (i + 1) % n
        m.f((a[i], a[j], b[j], b[i]))
    m.f(a[::-1]); m.f(b)

def extrude_front(m, poly, y0, y1):
    """A polygon in the wall plane [(x, z), ...] (counter-clockwise seen from the front, -Y), thick from y0 to y1."""
    f = [m.v((x, y0, z)) for x, z in poly]
    b = [m.v((x, y1, z)) for x, z in poly]
    n = len(poly)
    for i in range(n):
        j = (i + 1) % n
        m.f((f[i], f[j], b[j], b[i]))
    m.f(f); m.f(b[::-1])

def niche(m, cx, w, sill, spring, k, depth, face_y, n=8):
    """A shallow pointed niche cut into a wall whose face is at y=face_y: the wall face
    around it (as solid pieces), the niche's back, sill and arched head."""
    pts, _ = arch_curve(w, k, n)
    apex = spring + pts[n // 2].z
    left, right = cx - w / 2, cx + w / 2
    back = face_y + depth - 0.02           # just in front of the wall behind (no shared plane)
    # the arched head: soffit strip from the front edge to the back
    for i in range(n):
        a, b = pts[i], pts[i + 1]
        A = (cx + a.x, spring + a.z); B = (cx + b.x, spring + b.z)
        q = [m.v((A[0], face_y, A[1])), m.v((B[0], face_y, B[1])), m.v((B[0], back, B[1])), m.v((A[0], back, A[1]))]
        m.f(q)
    # back and sides of the recess
    m.f([m.v((left, back, sill)), m.v((right, back, sill)), m.v((right, back, spring)), m.v((left, back, spring))])
    back_arch = [m.v((cx + p.x, back, spring + p.z)) for p in pts]
    m.f(back_arch[::-1] if len(back_arch) > 2 else back_arch)
    # (the niche's sides and sill are the faces of the wall pieces around it)
    return apex, pts

def wall_alcove(w=4.2, h=6.0, t=0.6, niches=1):
    """A wall section with shallow pointed alcoves (1 wide one or 3 narrow): for candles,
    statues and cover. Origin at the floor, wall face toward -Y."""
    m = M(); d = 0.4                                   # niche depth
    face = -t / 2
    m.box((0, d / 2, h / 2), (w / 2, (t - d) / 2, h / 2))                                       # the solid back of the wall
    if niches == 1:
        spans = [(0.0, 1.5)]; sill, spring = 0.8, 2.8
    else:
        spans = [(-1.2, 0.8), (0.0, 0.8), (1.2, 0.8)]; sill, spring = 1.0, 2.3
    top = 0.0
    for cx, nw in spans:
        apex, pts = niche(m, cx, nw, sill, spring, 0.7, d, face)
        top = max(top, apex)
        # spandrels: the wall face between the arch and a flat line at the apex
        for side in (-1, 1):
            half = pts[: len(pts) // 2 + 1] if side < 0 else pts[len(pts) // 2:]
            poly = [(cx + p.x, spring + p.z) for p in half]
            corner = (cx + side * nw / 2, apex)
            poly = poly + [corner] if side < 0 else [corner] + poly
            extrude_front(m, poly if side < 0 else poly[::-1], face, face + d)
    # the rest of the front layer: one stone above the arches and one below the sills, each
    # the panel's full width, and piers between the niches only between those. (Each was its
    # own stone per niche, full height: their chamfered edges met in grooves that ran up the
    # wall between the niches and read as dark bands. Noah, Dec 2026.)
    xs = sorted([cx - nw / 2 for cx, nw in spans] + [cx + nw / 2 for cx, nw in spans])
    edges = [-w / 2] + xs + [w / 2]
    for i in range(0, len(edges), 2):
        x0, x1 = edges[i], edges[i + 1]
        if x1 - x0 > 1e-3:
            m.box(((x0 + x1) / 2, face + d / 2, (sill + top) / 2), ((x1 - x0) / 2, d / 2, (top - sill) / 2))    # piers between niches
    m.box((0, face + d / 2, sill / 2), (w / 2, d / 2, sill / 2))                                 # below the sills
    m.box((0, face + d / 2, (top + h) / 2), (w / 2, d / 2, (h - top) / 2))                      # above the arches
    for cx, nw in spans:                                                                        # projecting sill
        m.box((cx, face - 0.08, sill - 0.05), (nw / 2 + 0.12, 0.1, 0.05))
    return m

def buttress(h=6.0):
    """A stepped buttress to stand against a wall (good for wall-running between them).
    Origin at its foot against the wall; it juts out along -Y."""
    m = M()
    extrude_side(m, [(0, 0), (-1.1, 0), (-1.1, h * 0.45), (-0.75, h * 0.53), (-0.75, h * 0.78),
                     (-0.4, h * 0.86), (-0.4, h * 0.95), (0, h)], 0.42)
    m.box((0, -1.1 - 0.06, 0.2), (0.48, 0.08, 0.2))                                        # plinth lip
    return m

def balustrade(length=2.0, h=1.0):
    m = M()
    m.box((0, 0, 0.08), (length / 2 - 0.16, 0.16, 0.08))                                     # base rail (between the posts)
    m.box((0, 0, h - 0.06), (length / 2 - 0.16, 0.14, 0.06))                                 # hand rail
    n = 6
    for k in range(n):
        x = -length / 2 + length * (k + 0.5) / n
        m.lathe([(0.16, 0.05), (0.3, 0.09), (0.45, 0.11), (0.62, 0.06), (0.75, 0.05), (h - 0.12, 0.07)], sides=6, at=Vector((x, 0, 0)))
    for s in (-1, 1):
        m.box((s * (length / 2 - 0.08), 0, h / 2 + 0.03), (0.08, 0.18, h / 2 + 0.03))           # end posts
    return m

def merge(parts):
    """One piece from several separately built (and separately broken) parts."""
    m = M()
    for part in parts:
        m.members += part.members
        vm = {v: m.v(v.co.copy()) for v in part.bm.verts}
        for f in part.bm.faces:
            m.f([vm[v] for v in f.verts])
        part.bm.free()
    return m


def _rail(x0, x1, z, half_d, half_h):
    m = M(); m.box(((x0 + x1) / 2, 0, z), ((x1 - x0) / 2, half_d, half_h)); return m


def _baluster(x, h=1.0):
    m = M()
    m.lathe([(0.16, 0.05), (0.3, 0.09), (0.45, 0.11), (0.62, 0.06), (0.75, 0.05), (h - 0.12, 0.07)], sides=6, at=Vector((x, 0, 0)))
    return m


def _n(x, y, z):
    return Vector((x, y, z)).normalized()


def balustrade_worn(variant, length=2.0, h=1.0):   # (hand-made first try; superseded by kit_wear.py)
    """The balustrade after centuries: the same stone with pieces gone, never added.
    Every change is a fracture cut (material above the plane removed, the fresh face left
    slightly rough), the way the broken columns are made: slanting snaps, flat spalls
    cleaved off faces, chipped corners. Where a bite is taken out of one part (a notch),
    the part is split first and each side cut, so nothing is ever filled in.
    a: weathered (chips, a spall, a notch in the hand rail, one baluster snapped with its
       top still hanging from the rail).  b: ruined (a stretch of hand rail fallen, the
       balusters under it snapped, a post's top broken)."""
    half = length / 2
    xs = [-half + length * (k + 0.5) / 6 for k in range(6)]
    parts = []
    post = lambda s: (lambda m: (m.box((s * (half - 0.08), 0, h / 2 + 0.03), (0.08, 0.18, h / 2 + 0.03)), m)[1])(M())
    if variant == 'a':
        lp, rp = post(-1), post(1)
        fracture(lp, [(Vector((-half + 0.07, -0.08, h + 0.02)), _n(-0.45, -0.7, 0.55))], 0.0)       # top front corner chipped
        fracture(rp, [(Vector((half - 0.08, -0.15, 0.62)), _n(0.05, -1.0, 0.27))], 0.0)            # a flat spall cleaved off the face
        fracture(rp, [(Vector((half - 0.02, 0.14, 0.12)), _n(0.6, 0.6, -0.5))], 0.0)                # base corner knocked off
        parts += [lp, rp]
        # hand rail: a V bitten out of its top, a little right of centre
        ra, rb = _rail(-half + 0.16, 0.12, h - 0.06, 0.14, 0.06), _rail(0.12, half - 0.16, h - 0.06, 0.14, 0.06)
        fracture(ra, [(Vector((0.12, 0, h - 0.03)), _n(0.55, 0.12, 0.83))], 0.012)
        fracture(rb, [(Vector((0.12, 0, h - 0.04)), _n(-0.5, -0.1, 0.86))], 0.012)
        fracture(ra, [(Vector((-0.6, -0.1, h)), _n(-0.1, -0.75, 0.66))], 0.0)                     # worn front arris
        parts += [ra, rb]
        # base rail: a chip off its front top edge
        ba, bb = _rail(-half + 0.16, -0.55, 0.08, 0.16, 0.08), _rail(-0.55, half - 0.16, 0.08, 0.16, 0.08)
        fracture(ba, [(Vector((-0.55, -0.1, 0.15)), _n(0.55, -0.6, 0.58))], 0.0)
        fracture(bb, [(Vector((-0.55, -0.1, 0.14)), _n(-0.45, -0.65, 0.6))], 0.0)
        parts += [ba, bb]
        for k, x in enumerate(xs):
            if k == 4:
                lo, hi = _baluster(x, h), _baluster(x, h)                                          # snapped: the top still hangs from the rail
                fracture(lo, [(Vector((x, 0, 0.5)), _n(0.45, 0.3, 0.84))], 0.012)
                fracture(hi, [(Vector((x, 0, 0.71)), _n(0.35, -0.25, -0.9))], 0.012)
                parts += [lo, hi]
            elif k == 1:
                b = _baluster(x, h)
                fracture(b, [(Vector((x - 0.05, -0.06, 0.45)), _n(-0.35, -0.9, 0.25))], 0.0)       # a spall off the belly
                parts.append(b)
            else:
                parts.append(_baluster(x, h))
    else:
        lp, rp = post(-1), post(1)
        fracture(lp, [(Vector((-half + 0.08, 0, h + 0.01)), _n(-0.5, 0.15, 0.85))], 0.02)           # top snapped off, sloping out
        fracture(lp, [(Vector((-half + 0.02, -0.16, 0.35)), _n(-0.55, -0.75, 0.35))], 0.0)         # outer front corner gone
        fracture(rp, [(Vector((half - 0.08, 0.15, 0.55)), _n(0.0, 1.0, 0.3))], 0.0)               # back face spalled
        fracture(rp, [(Vector((half - 0.02, -0.12, h + 0.04)), _n(0.55, -0.55, 0.62))], 0.0)       # top corner chipped
        parts += [lp, rp]
        # hand rail: fallen between about -0.05 and 0.62, both ends snapped at a slant
        ra, rb = _rail(-half + 0.16, 0.0, h - 0.06, 0.14, 0.06), _rail(0.55, half - 0.16, h - 0.06, 0.14, 0.06)
        fracture(ra, [(Vector((-0.06, 0, h - 0.06)), _n(0.85, 0.2, 0.48))], 0.015)
        fracture(rb, [(Vector((0.62, 0, h - 0.06)), _n(-0.8, -0.15, 0.58))], 0.015)
        parts += [ra, rb]
        # base rail: a chunk gone from the front under the gap
        ba, bb = _rail(-half + 0.16, 0.3, 0.08, 0.16, 0.08), _rail(0.3, half - 0.16, 0.08, 0.16, 0.08)
        fracture(ba, [(Vector((0.3, -0.05, 0.12)), _n(0.6, -0.55, 0.58))], 0.012)
        fracture(bb, [(Vector((0.3, -0.05, 0.1)), _n(-0.5, -0.6, 0.62))], 0.012)
        parts += [ba, bb]
        for k, x in enumerate(xs):
            b = _baluster(x, h)
            if k == 3:
                fracture(b, [(Vector((x, 0, 0.56)), _n(-0.4, 0.25, 0.88))], 0.012)                  # snapped under the gap
            elif k == 4:
                fracture(b, [(Vector((x, 0, 0.3)), _n(0.35, -0.3, 0.89))], 0.012)                   # just a stump left
            elif k == 0:
                fracture(b, [(Vector((x + 0.04, -0.05, 0.6)), _n(0.3, -0.92, 0.2))], 0.0)          # cleaved side
            parts.append(b)
    return merge(parts)


def pebble_mound(radius=1.4, height=0.22):
    """The walkable part of a rubble pile: a low, gentle mound (collision in game)."""
    m = M(); rings, segs = 4, 12
    centre = m.v((0, 0, height))
    prev = None
    for ri in range(1, rings + 1):
        t = ri / rings
        ring = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            rr = radius * t * R.uniform(0.9, 1.08)
            z = height * (1 - t * t) ** 1.5 * R.uniform(0.85, 1.1) if ri < rings else 0.0
            ring.append(m.v((math.cos(a) * rr, math.sin(a) * rr, z)))
        for k in range(segs):
            j = (k + 1) % segs
            if prev is None:
                m.f((centre, ring[k], ring[j]))
            else:
                m.f((prev[k], ring[k], ring[j], prev[j]))
        prev = ring
    return m

def pebbles(radius=1.4, height=0.22, n=36):
    """Loose pebbles and chips lying on the mound (drawn only; you walk the mound)."""
    m = M()
    for k in range(n):
        a = R.uniform(0, math.tau); t = math.sqrt(R.uniform(0, 1)) * 1.05
        x, y = math.cos(a) * radius * t, math.sin(a) * radius * t
        z = height * max(1 - t * t, 0) ** 1.5
        s = R.uniform(0.05, 0.16)
        rot = R.uniform(0, math.tau)
        pts = [Vector((s * R.uniform(0.8, 1.3), 0, 0)), Vector((-s * R.uniform(0.8, 1.3), 0, 0)), Vector((0, s * R.uniform(0.6, 1.1), 0)),
               Vector((0, -s * R.uniform(0.6, 1.1), 0)), Vector((0, 0, s * R.uniform(0.4, 0.8))), Vector((0, 0, -s * 0.3))]
        mat = Matrix.Rotation(rot, 3, 'Z')
        vs = [m.v(Vector((x, y, z)) + mat @ p) for p in pts]
        for f in ((0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)):
            m.f([vs[i] for i in f])
    return m

def dais(w=4.0, d=2.4, h=0.8):
    m = M()
    m.box((0, 0, h / 2), (w / 2, d / 2, h / 2))
    m.box((0, -d / 2 - 0.35, h / 4), (w / 2 - 0.3, 0.35, h / 4))                             # front step
    return m

def corbel():
    """A carved bracket jutting from a wall: a ledge to mantle or stand on."""
    m = M()
    m.box((0, -0.35, 0.0), (0.4, 0.35, 0.1))
    for k in range(3):
        m.box((0, -0.12 * (3 - k), -0.15 - k * 0.15), (0.32 - k * 0.04, 0.12 * (3 - k), 0.075))
    return m

def merlon_section(length=2.0, h=2.2):
    """Rampart parapet: a wall with a merlon and a crenel (gap) per 2 m."""
    m = M()
    m.box((0, 0, 0.5), (length / 2, 0.3, 0.5))
    m.box((-length / 4, 0, 1.0 + (h - 1.0) / 2), (length / 4, 0.3, (h - 1.0) / 2))
    m.box((-length / 4, -0.31, 1.0 + (h - 1.0) * 0.55), (0.06, 0.01, 0.35))                   # arrow slit hint
    return m


# ---------------- batch 2 ----------------

def spiral_stair(radius=1.8, steps=16, rise=0.2, newel=0.28):
    """One full turn (16 steps, 3.2 m up) round a central newel; stack turns for any height.
    Origin at the centre of its foot; the first step points along +X."""
    m = M()
    m.lathe([(0.0, newel), (steps * rise, newel)], sides=8)
    arc = 2 * math.pi * radius / steps
    for k in range(steps):
        a = 2 * math.pi * (k + 0.5) / steps
        mid = (radius + newel * 0.5) / 2
        z = (k + 1) * rise
        m.box((math.cos(a) * mid, math.sin(a) * mid, z - 0.11), ((radius - newel * 0.5) / 2, arc * 0.62, 0.11), rot=a)
    return m

def gallery_deck(length=4.2, width=2.4, thick=0.35):
    """A section of gallery walkway. Origin at the middle of its top surface; the wall side is
    +Y, the open edge (-Y) has a moulded fascia. Put a balustrade on the open edge."""
    m = M()
    m.box((0, 0, -thick / 2), (length / 2, width / 2, thick / 2))
    m.box((0, -width / 2 - 0.06, -0.12), (length / 2, 0.06, 0.12))                          # fascia band
    m.box((0, -width / 2 - 0.03, -thick - 0.05), (length / 2, 0.08, 0.05))                   # drip moulding
    return m

def gallery_bracket(depth=2.2, h=1.6):
    """A big stepped bracket under a gallery deck, against the wall (+Y). Origin at the top
    against the wall, so it hangs under the deck's wall edge and reaches out under it."""
    m = M()
    steps = [(depth, 0.35), (depth * 0.72, 0.4), (depth * 0.45, 0.45), (depth * 0.22, 0.4)]
    z = 0.0
    for dd, hh in steps:
        m.box((0, -dd / 2, z - hh / 2), (0.35, dd / 2, hh / 2))
        z -= hh
    return m

def bridge_span(length=6.0, width=3.2, thick=0.5):
    """A bridge: deck, a pointed arch under it, low parapets. Origin at the middle of the deck top."""
    m = M()
    m.box((0, 0, -thick / 2), (length / 2, width / 2, thick / 2))
    for s in (-1, 1):                                                                       # parapets
        m.box((0, s * (width / 2 - 0.15), 0.4), (length / 2, 0.15, 0.4))
        m.box((0, s * (width / 2 - 0.15), 0.84), (length / 2 + 0.05, 0.2, 0.05))
    pts, nrm = arch_curve(length, 0.62, 12, rise_scale=0.55)
    rise = max(p.z for p in pts)
    pts = [p + Vector((0, 0, -thick - rise)) for p in pts]
    for p, n in zip(pts, nrm):
        pass
    prof = [(0.0, -width / 2), (0.0, width / 2), (-0.5, width / 2), (-0.5, -width / 2)]
    m.sweep(pts, nrm, prof)
    for s in (-1, 1):                                                                       # spandrels: fill between arch and deck
        half = pts[: len(pts) // 2 + 1] if s < 0 else pts[len(pts) // 2:]
        for wy in (-width / 2, width / 2):
            prev = None
            for p in half:
                top = Vector((p.x, wy, -thick)); bot = Vector((p.x, wy, p.z))
                if prev:
                    m.f((m.v(prev[0]), m.v(bot), m.v(top), m.v(prev[1])))
                prev = (bot, top)
    return m

def corner_pier_shaft():
    """1 m of shaft for an inside wall corner (the walls along +X and +Y): three shafts
    bundled into the corner. Stretch it like the other shafts."""
    m = M()
    m.lathe([(0.0, 0.22), (1.0, 0.22)], sides=8, at=Vector((0.12, 0.12, 0)), caps=False)
    for a in (0.15, 1.42):
        at = Vector((math.cos(a), math.sin(a), 0)) * 0.36 + Vector((0.05, 0.05, 0))
        m.lathe([(0.0, 0.11), (1.0, 0.11)], sides=6, at=at, caps=False)
    return m

def vault_boss(r=0.38):
    """A carved boss where vault ribs cross: a rosette with a short pendant. Origin at its top."""
    m = M()
    m.lathe([(0.0, r * 0.6), (-0.08, r), (-0.2, r * 0.95), (-0.28, r * 0.55), (-0.42, r * 0.3), (-0.5, 0.05)], sides=8)
    for i in range(8):                                                                      # petals
        a = 2 * math.pi * i / 8
        m.box((math.cos(a) * r * 0.9, math.sin(a) * r * 0.9, -0.14), (0.09, 0.05, 0.06), rot=a)
    return m

def portcullis(w=3.2, h=4.0, bar=0.06):
    """An iron grille for a 3.2 x 4 m doorway: bars, cross straps and spiked feet.
    Origin at the bottom centre. (Iron, not stone: give it the iron material in game.)"""
    m = M()
    n = 8
    for k in range(n):
        x = -w / 2 + w * (k + 0.5) / n
        m.box((x, 0, h / 2 + 0.1), (bar, bar, h / 2 - 0.1))
        a = m.v((x - bar, -bar, 0.2)); b = m.v((x + bar, -bar, 0.2)); c = m.v((x + bar, bar, 0.2)); d = m.v((x - bar, bar, 0.2))
        t = m.v((x, 0, 0.0))
        for p, q in ((a, b), (b, c), (c, d), (d, a)):
            m.f((p, q, t))
    for z in (0.7, 1.7, 2.7, 3.7):
        m.box((0, -bar * 1.6, z), (w / 2, bar * 0.6, bar * 1.4))
    return m

# ---------------- batch 3: grand rooms (split levels, Dark Souls scale) ----------------
# Level step = 3 m (one storey of a split-level hall); bays stay 4.2 m (great bays 8.4 m).
GREAT_R = 0.95

def great_pier_base():
    """Plinth for a great compound pier (12 shafts): a stepped square base 2.6 m wide."""
    m = M(); r = GREAT_R
    m.box((0, 0, 0.25), (1.3, 1.3, 0.25))
    m.box((0, 0, 0.62), (1.15, 1.15, 0.12))
    m.lathe([(0.74, r * 1.18), (0.86, r * 1.24), (1.0, r * 1.08), (1.1, r * 1.0)], sides=12)
    return m

def great_pier_shaft():
    """1 m of great compound pier (stretch to any height): a core with 12 attached shafts."""
    m = M(); r = GREAT_R
    m.lathe([(0.0, r), (1.0, r)], sides=12, caps=False)
    for i in range(12):
        a = 2 * math.pi * i / 12
        sr = 0.2 if i % 3 == 0 else 0.13
        m.lathe([(0.0, sr), (1.0, sr)], sides=6, at=Vector((math.cos(a), math.sin(a), 0)) * (r + sr * 0.25), caps=False)
    return m

def great_drum_fallen(length=1.2):      # (not in PIECES for now: fallen great drums looked awkward)
    """A drum of a great compound pier lying on its side (axis along Y), resting on the
    ground: the core and its 12 attached shafts, capped at both ends. Origin on the ground."""
    m = M(); r = GREAT_R
    m.lathe([(-length / 2, r), (length / 2, r)], sides=12)
    for i in range(12):
        a = 2 * math.pi * i / 12
        sr = 0.2 if i % 3 == 0 else 0.13
        m.lathe([(-length / 2, sr), (length / 2, sr)], sides=6, at=Vector((math.cos(a), math.sin(a), 0)) * (r + sr * 0.25))
    lift = r + 0.2 * 1.25                                                            # (an attached shaft's outer edge)
    for v in m.bm.verts:                                                             # lie it down on Y
        v.co = Vector((v.co.x, v.co.z, v.co.y + lift))
    return m

def great_pier_capital():
    """Capital for a great pier: a deep bell and a broad abacus (origin at the shaft top)."""
    m = M(); r = GREAT_R + 0.2
    m.lathe([(0.0, r), (0.35, r * 1.18), (0.75, r * 1.42), (0.9, r * 1.48)], sides=12)
    m.box((0, 0, 1.02), (r * 1.55, r * 1.55, 0.12))
    m.box((0, 0, 1.22), (r * 1.62, r * 1.62, 0.08))
    return m

def great_arch(span=8.4, t=0.9):
    """A great arch for a double bay (8.4 m), outer edge on the pier centres like arch_arcade:
    three moulded orders. Origin at the middle of its springing line."""
    m = M()
    w_in = span - 2 * t
    pts, nrm = arch_curve(w_in, 0.62, 18)
    prof = [(0.0, -0.35), (0.0, 0.35), (-0.25, 0.35), (-0.25, 0.55), (-0.55, 0.55), (-0.55, 0.7),
            (-t, 0.7), (-t, -0.7), (-0.55, -0.7), (-0.55, -0.55), (-0.25, -0.55), (-0.25, -0.35)]
    m.sweep(pts, nrm, prof)
    return m

STEP_RISE, STEP_RUN = 0.2, 0.4      # every stair in the game: 20 cm up, 40 cm deep

def stair_step():
    """One step, as a unit block: 1 m wide (x, centred), STEP_RUN deep (+Y from the front
    edge), 1 m tall from z = 0. The game scales x to the flight's width and z down to the
    flight's base, so a flight of any length is these blocks in a row; it stands and is
    walkable on its own, railings or not."""
    m = M()
    m.box((0, STEP_RUN / 2, 0.5), (0.5, STEP_RUN / 2, 0.5))
    return m

# ---------------- hanging braziers (firelight for high vaults) ----------------
# Iron, scaled up for rooms whose vaults are 12-20 m high so they read from the floor.

def chain_link(m, centre, length, width, wire, turn, axis=Vector((0, 0, 1)), sides=4, pts=6):
    """One oval chain link: a `sides`-sided wire swept round a rounded-rectangle loop of
    `pts` points, `length` along `axis`, `width` across, turned `turn` radians about it."""
    axis = axis.normalized()
    ref = Vector((1, 0, 0)) if abs(axis.x) < 0.9 else Vector((0, 1, 0))
    side = (ref - axis * ref.dot(axis)).normalized()
    side = (Matrix.Rotation(turn, 3, axis) @ side).normalized()
    plane_n = axis.cross(side)
    hl, hw = length / 2 - wire, width / 2 - wire
    loop = []
    for k in range(pts):
        a = 2 * math.pi * k / pts
        loop.append(centre + axis * (math.cos(a) * hl) + side * (math.sin(a) * hw))
    rings = []
    for k, p in enumerate(loop):
        t = (loop[(k + 1) % pts] - loop[k - 1]).normalized()
        out = t.cross(plane_n).normalized()
        if out.dot(p - centre) < 0:
            out = -out
        rings.append([m.v(p + (out * math.cos(math.pi / 4 + 2 * math.pi * i / sides) + plane_n * math.sin(math.pi / 4 + 2 * math.pi * i / sides)) * wire)
                      for i in range(sides)])
    for k in range(pts):
        a, b = rings[k], rings[(k + 1) % pts]
        for i in range(sides):
            j = (i + 1) % sides
            m.f((a[i], a[j], b[j], b[i]))

CHAIN_PITCH = 0.25                  # 4 links a metre (even, so stacked metres keep alternating)

def brazier_chain():
    """One metre of heavy chain, hanging straight down from its origin (z = 0 .. -1): stack
    as many as a vault needs; the links alternate and the pattern carries on across joins."""
    m = M()
    for k in range(4):
        chain_link(m, Vector((0, 0, -CHAIN_PITCH * (k + 0.5))), 0.34, 0.2, 0.035, (math.pi / 2) * (k % 2))
    return m

def brazier_anchor():
    """Where a brazier's chain meets the vault: an iron rose plate with an eye ring under it.
    Origin at the plate's top (against the stone); the chain hangs from z = -0.42."""
    m = M()
    m.lathe([(0.0, 0.42), (-0.05, 0.44), (-0.1, 0.36), (-0.13, 0.18), (-0.16, 0.1), (-0.17, 0.0)], sides=10, caps=False)
    for k in range(6):                                      # rivet heads round the plate
        a = 2 * math.pi * k / 6
        m.box((math.cos(a) * 0.33, math.sin(a) * 0.33, -0.065), (0.035, 0.035, 0.02))
    chain_link(m, Vector((0, 0, -0.29)), 0.28, 0.24, 0.04, 0.0, sides=4, pts=8)    # the eye
    return m

def brazier_bowl():
    """A hanging fire bowl: a ring at the top (origin, where the chain attaches), four chains
    down to lugs on the rim, an iron bowl with a raised band and four straps, and a bed of
    coals (the game adds the flames and light). About 1.4 m across, 1.9 m from ring to foot."""
    m = M()
    chain_link(m, Vector((0, 0, -0.14)), 0.3, 0.26, 0.045, 0.0, sides=4, pts=8)         # suspension ring
    top = Vector((0, 0, -0.27))
    rim_z = -1.25
    R = 0.7
    lugs = [Vector((math.cos(a) * (R + 0.04), math.sin(a) * (R + 0.04), rim_z + 0.05)) for a in (math.pi / 4, 3 * math.pi / 4, 5 * math.pi / 4, 7 * math.pi / 4)]
    for li, lug in enumerate(lugs):
        d = lug - top
        n = 3
        pitch = d.length / n
        for k in range(n):
            chain_link(m, top + d * ((k + 0.5) / n), pitch + 0.09, 0.15, 0.03, (math.pi / 2) * (k % 2) + li * 0.3, axis=d, sides=4, pts=6)
    # the bowl: outer wall with a raised band, a foot ring, the lip, then the coals inside
    z0 = rim_z
    m.lathe([(z0 - 0.62, 0.12), (z0 - 0.6, 0.2), (z0 - 0.52, 0.24), (z0 - 0.46, 0.4), (z0 - 0.33, 0.56),
             (z0 - 0.3, 0.61), (z0 - 0.24, 0.61), (z0 - 0.2, 0.64), (z0 - 0.06, 0.7), (z0 + 0.02, 0.74),
             (z0 + 0.06, 0.72), (z0 + 0.04, 0.64), (z0 - 0.08, 0.5), (z0 - 0.02, 0.32), (z0 + 0.06, 0.0)],
            sides=12, rot=0.0, caps=False)
    m.lathe([(z0 - 0.62, 0.12), (z0 - 0.63, 0.0)], sides=12, rot=0.0, caps=False)           # the foot's underside
    for a in (math.pi / 4, 3 * math.pi / 4, 5 * math.pi / 4, 7 * math.pi / 4):          # straps over the band, up to each lug
        c, s_ = math.cos(a), math.sin(a)
        for (za, ra), (zb, rb) in (((z0 - 0.46, 0.43), (z0 - 0.3, 0.63)), ((z0 - 0.3, 0.63), (z0 + 0.03, 0.76))):
            mid_r, mid_z = (ra + rb) / 2, (za + zb) / 2
            tilt = math.atan2(rb - ra, zb - za)
            m.box((c * mid_r, s_ * mid_r, mid_z), (0.02, 0.06, math.hypot(rb - ra, zb - za) / 2 + 0.02),
                  rot=a, tilt=Vector((0, tilt, 0)))
    return m

def torch_sconce():
    """A wall torch in the braziers' iron: a notched, riveted wall plate; a forged shaft with a
    knob at its foot, held by two collars; a cup on two curved arms carrying a cage of three
    bands and upright prongs ending in spikes (the front one tallest), with coals inside.
    Origin on the wall at the flame's height; the torch stands out from the wall along -Y
    (into the room); the flame's centre is 0.2 m out from the wall at the origin's height."""
    m = M()
    out = -0.2                                              # the cage's centre line, off the wall
    # wall plate with notched corners, and rivets
    pl = [(-0.12, -0.36), (-0.09, -0.33), (0.09, -0.33), (0.12, -0.36), (0.12, -0.74), (0.09, -0.77), (-0.09, -0.77), (-0.12, -0.74)]
    front = [m.v((x, -0.025, z)) for x, z in pl]
    back = [m.v((x, 0.0, z)) for x, z in pl]
    m.f(front); m.f(back[::-1])
    for i in range(len(pl)):
        j = (i + 1) % len(pl)
        m.f((front[i], back[i], back[j], front[j]))
    for x, z in ((-0.085, -0.38), (0.085, -0.38), (-0.085, -0.72), (0.085, -0.72)):
        m.box((x, -0.03, z), (0.012, 0.008, 0.012))
    # the forged shaft: a knob at the foot, slim, thickening up to the cup
    m.lathe([(-1.0, 0.0), (-0.99, 0.022), (-0.96, 0.03), (-0.93, 0.02), (-0.7, 0.019), (-0.45, 0.023), (-0.24, 0.027), (-0.2, 0.03)],
            sides=6, at=Vector((0, out, 0)), caps=False)
    # two collars round the shaft, tied back to the plate
    for z in (-0.4, -0.7):
        m.lathe([(z - 0.022, 0.034), (z + 0.022, 0.034)], sides=6, at=Vector((0, out, 0)), caps=True)
        m.box((0, (out - 0.025) / 2, z), (0.02, abs(out) / 2 - 0.02, 0.016))
    # the cup and its two curved arms out to the cage's bottom band
    m.lathe([(-0.24, 0.03), (-0.2, 0.05), (-0.18, 0.045)], sides=6, at=Vector((0, out, 0)), caps=True)
    R = 0.13
    for sd in (-1, 1):
        for (x0, z0), (x1, z1) in (((0.04, -0.2), (0.1, -0.19)), ((0.1, -0.19), (R, -0.14))):
            cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
            ln = math.hypot(x1 - x0, z1 - z0)
            m.box((sd * cx, out, cz), (ln / 2 + 0.008, 0.012, 0.01), tilt=Vector((0, -sd * math.atan2(z1 - z0, x1 - x0), 0)))
    # the cage: three bands (outer and inner faces), a floor of coals
    for zb in (-0.14, -0.02, 0.1):
        m.lathe([(zb, R), (zb + 0.04, R)], sides=10, at=Vector((0, out, 0)), caps=False)
        m.lathe([(zb + 0.04, R - 0.012), (zb, R - 0.012)], sides=10, at=Vector((0, out, 0)), caps=False)
        m.lathe([(zb + 0.04, R), (zb + 0.04, R - 0.012)], sides=10, at=Vector((0, out, 0)), caps=False)
    m.lathe([(-0.13, R - 0.01), (-0.11, R - 0.03), (-0.08, 0.06), (-0.07, 0.0)], sides=10, at=Vector((0, out, 0)), caps=False)   # coals
    # upright prongs round the cage, each ending in a spike; the front one rises tallest
    for k, a in enumerate((-math.pi / 2, math.pi / 6, 5 * math.pi / 6, math.pi / 2)):
        px, py = math.cos(a) * R, out + math.sin(a) * R
        tall = 0.34 if k == 0 else 0.22                     # k == 0: the one facing the room
        if k == 3:
            continue                                        # (none against the wall)
        m.box((px, py, (-0.16 + 0.14) / 2), (0.014, 0.014, 0.15))
        base = [m.v((px - 0.014, py - 0.014, 0.14)), m.v((px + 0.014, py - 0.014, 0.14)),
                m.v((px + 0.014, py + 0.014, 0.14)), m.v((px - 0.014, py + 0.014, 0.14))]
        tip = m.v((px, py, tall))
        for i in range(4):
            m.f((base[i], base[(i + 1) % 4], tip))
    # a short arm from the cage's back band to the plate, so the cage sits steady
    m.box((0, (out + R) / 2 - 0.005, 0.0), (0.012, abs(out + R) / 2 + 0.01, 0.012))
    return m

def stair_tread():
    """The top 20 cm of a step, never scaled in height (so its chamfered nosing stays true):
    1 m wide unit (x, centred; the game scales x to the flight's width), STEP_RUN deep,
    z = 0 .. STEP_RISE. Sits on a stair_step block that fills down to the flight's foot."""
    m = M()
    m.box((0, STEP_RUN / 2, STEP_RISE / 2), (0.5, STEP_RUN / 2, STEP_RISE / 2))
    return m

def stair_rail():
    """One step's worth of railing wall, sitting on a tread along the flight's outer edge:
    0.6 m thick (x, centred), STEP_RUN long, flat bottom on the tread (z = 0), its top
    following the nosing line (0.85 m above the front edge, rising STEP_RISE to the back),
    with a sloped coping. Lay one on every step for a railing of any length."""
    m = M()
    t, h = 0.3, 0.85
    out = []
    for xx in (-t, t):
        out.append([m.v((xx, 0, 0)), m.v((xx, STEP_RUN, 0)), m.v((xx, STEP_RUN, h + STEP_RISE)), m.v((xx, 0, h))])
    a, b = out
    m.f(a); m.f(b[::-1])
    for i in range(4):
        j = (i + 1) % 4
        m.f((a[i], b[i], b[j], a[j]))
    # coping: a slightly wider slab lying on the slope, overlapping the next segment's a touch
    for (lo, hi_) in ((h, h + 0.12),):
        c = []
        for xx in (-0.38, 0.38):
            c.append([m.v((xx, -0.01, lo)), m.v((xx, STEP_RUN + 0.01, lo + STEP_RISE)),
                      m.v((xx, STEP_RUN + 0.01, hi_ + STEP_RISE)), m.v((xx, -0.01, hi_))])
        a, b = c
        m.f(a); m.f(b[::-1])
        for i in range(4):
            j = (i + 1) % 4
            m.f((a[i], b[i], b[j], a[j]))
    return m

def stair_newel():
    """The heavy post at either end of a railing: origin at its foot, centre of the post."""
    m = M()
    m.box((0, 0, 0.65), (0.42, 0.42, 0.65))
    m.box((0, 0, 1.36), (0.48, 0.48, 0.06))
    m.box((0, 0, 1.47), (0.36, 0.36, 0.05))
    return m

def landing(w=6.0, d=6.0, h=3.0):
    """A stair landing / raised platform one level (3 m) up: a solid block with a moulded
    cornice round its top edge and a plinth course. Origin at the floor centre."""
    m = M()
    m.box((0, 0, (h - 0.24) / 2), (w / 2, d / 2, (h - 0.24) / 2))
    m.box((0, 0, h - 0.12), (w / 2 + 0.12, d / 2 + 0.12, 0.12))                      # cornice = the top surface
    m.box((0, 0, 0.18), (w / 2 + 0.08, d / 2 + 0.08, 0.18))
    return m

def terrace_wall(length=4.2, h=3.0):
    """The face of a split level: a retaining wall one level (3 m) tall with a plinth, a
    moulded coping and a pilaster at one end. Origin at its foot, face toward -Y."""
    m = M()
    m.box((0, 0.4, (h - 0.2) / 2), (length / 2, 0.4, (h - 0.2) / 2))
    m.box((0, -0.06, 0.2), (length / 2, 0.08, 0.2))
    m.box((0, 0.35, h - 0.1), (length / 2, 0.5, 0.1))                                     # coping = the top
    m.box((-length / 2 + 0.3, -0.12, h / 2), (0.3, 0.12, h / 2))
    return m

def parapet(length=4.2, h=1.05):
    """A solid parapet for upper levels and balconies (the heavy alternative to a balustrade),
    with a coping and a sunk panel. Origin at its foot."""
    m = M()
    m.box((0, 0, h / 2), (length / 2, 0.2, h / 2))
    m.box((0, 0, h + 0.06), (length / 2 + 0.04, 0.28, 0.06))
    m.box((0, -0.21, h * 0.5), (length / 2 - 0.4, 0.01, h * 0.28))
    return m

def balcony(length=4.2, depth=2.6, thick=0.5):
    """A balcony section jutting from a wall (+Y) one or two levels up: a deck with a deep
    moulded edge carried on two big carved corbels. Origin at the middle of the deck top."""
    m = M()
    m.box((0, 0, -thick / 2), (length / 2, depth / 2, thick / 2))
    m.box((0, -depth / 2 - 0.08, -0.18), (length / 2, 0.08, 0.18))
    m.box((0, -depth / 2 - 0.04, -thick - 0.06), (length / 2, 0.12, 0.06))
    for s in (-1, 1):
        x = s * (length / 2 - 0.6)
        for k, (dd, hh) in enumerate(((depth * 0.95, 0.4), (depth * 0.7, 0.45), (depth * 0.45, 0.5), (depth * 0.2, 0.5))):
            z = -thick - sum(h for _, h in ((depth * 0.95, 0.4), (depth * 0.7, 0.45), (depth * 0.45, 0.5), (depth * 0.2, 0.5))[:k])
            m.box((x, depth / 2 - dd / 2, z - hh / 2), (0.35, dd / 2, hh / 2))
    return m

def window_tall(w=2.2, h=7.0, depth=0.9):
    """A tall lancet window frame for great walls (a light source in grand halls): a deep
    moulded surround with a pointed head and a mullion. Origin at the sill centre; the
    opening is w wide, h tall."""
    m = M()
    spring = h - w * 0.75
    for s in (-1, 1):
        m.box((s * (w / 2 + 0.25), 0, spring / 2), (0.25, depth / 2, spring / 2))
    pts, nrm = arch_curve(w + 0.1, 0.72, 12)
    pts = [p + Vector((0, 0, spring)) for p in pts]
    m.sweep(pts, nrm, [(0.0, -depth / 2), (0.0, depth / 2), (-0.25, depth / 2), (-0.5, depth / 2 - 0.15), (-0.5, -depth / 2 + 0.15), (-0.25, -depth / 2)])
    m.box((0, 0, -0.1), (w / 2 + 0.55, depth / 2 + 0.1, 0.1))                              # sill
    return m

def stair_niche_arch(w=6.0, h=3.0, depth=1.0):
    """The arched opening under a landing or stair (the dark passage beneath a grand stair):
    a flat-faced wall slab with a pointed opening, to face a landing's side. Origin at the floor."""
    m = M()
    op = 2.4; spring = 1.6
    for s in (-1, 1):
        m.box((s * (op / 2 + (w / 2 - op / 2) / 2), 0, h / 2), ((w / 2 - op / 2) / 2, depth / 2, h / 2))
    pts, nrm = arch_curve(op, 0.62, 10)
    rise = max(p.z for p in pts)
    top = spring + rise
    m.box((0, 0, (top + h) / 2), (op / 2 - 0.001, depth / 2 - 0.001, (h - top) / 2))
    for side in (-1, 1):
        half = pts[: len(pts) // 2 + 1] if side < 0 else pts[len(pts) // 2:]
        poly = [(p.x, spring + p.z) for p in half]
        corner = (side * op / 2, top)
        poly = poly + [corner] if side < 0 else [corner] + poly
        extrude_front(m, poly if side < 0 else poly[::-1], -depth / 2, depth / 2)
    for i in range(len(pts) - 1):                                                     # soffit
        a, b = pts[i], pts[i + 1]
        m.f([m.v((a.x, -depth / 2, spring + a.z)), m.v((b.x, -depth / 2, spring + b.z)), m.v((b.x, depth / 2, spring + b.z)), m.v((a.x, depth / 2, spring + a.z))])
    return m

# Rocks for caverns (rock, not cut stone), after Noah's references: broad flat facets
# with crisp (chamfered) edges, cracks that split a stone into blocks, and stones stacked in
# clusters. Each rock is a box cut down by fracture planes (the same cut the broken columns
# use); a crack is the rock cut in two along one more plane with a hairline gap; a cluster
# is several rocks merged. Base flat on the ground, origin there. Built whole: wear them
# with kit_wear afterwards only if chosen.

def carve(m, mid, rr, length, depth=0.06, half_w=0.025):
    """A crack carved into the surface, never through the stone: a V-groove (three parallel
    lines where planes meet the surface, the middle one pressed in by depth), deepest in its
    middle and fading to nothing at both ends (length apart)."""
    bm = m.bm
    a = rr.uniform(0, math.tau)
    n = Vector((math.cos(a), math.sin(a), rr.uniform(-0.6, 0.6))).normalized()
    p = mid + n * rr.uniform(-0.15, 0.15)
    lines = []
    for off in (-half_w, 0.0, half_w):
        res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=p + n * off, plane_no=n, clear_outer=False, clear_inner=False)
        lines.append([v for v in res['geom_cut'] if isinstance(v, bmesh.types.BMVert)])
    cut = lines[1]
    if not cut:
        return
    upper = [v for v in cut if v.co.z > mid.z * 0.6]               # (it starts somewhere up the face, not at the ground)
    anchor = rr.choice(upper or cut).co.copy()
    for v in cut:
        w = 1.0 - (v.co - anchor).length / (length * 0.5)
        if w <= 0.0 or v.co.z < 0.02:
            continue
        out = Vector((v.co.x - mid.x, v.co.y - mid.y, (v.co.z - mid.z) * 0.5)).normalized()
        v.co -= out * depth * (w ** 0.5)

def rock(c, h, seed, cuts=9, rise=0.5, carves=0, split=False):
    """c: where it stands; h: half extents before cutting; rise: how much the cuts favour the
    top (a tall rock tapers); carves: cracks carved into its surface; split: a novelty, one
    crack right through it, top to bottom (two blocks, a few cm apart). Twice the cuts: half
    aimed at the box's corners (biting deep), the rest anywhere."""
    rr = random.Random(seed)
    yaw = rr.uniform(0, math.tau)
    tilt = Vector((rr.uniform(-0.08, 0.08), rr.uniform(-0.08, 0.08), 0))
    m = M(); m.box((c[0], c[1], c[2] + h[2]), h, rot=yaw, tilt=tilt)
    pts = [v.co.copy() for v in m.bm.verts]
    mid = sum(pts, Vector()) / len(pts)
    planes = []
    for i in range(cuts * 2):
        if i % 2 == 0:                                       # at a corner: between two sides, up toward the top
            a = yaw + math.pi / 4 + (i // 2 % 4) * math.pi / 2 + rr.uniform(-0.35, 0.35)
            el = rr.uniform(0.25, 0.55 + rise * 0.5)
            bite = rr.uniform(0.45, 0.72)
        else:
            a = rr.uniform(0, math.tau)
            el = rr.uniform(-0.05, 0.45 + rise * 0.6)
            bite = rr.uniform(0.6, 0.88)
        n = Vector((math.cos(a) * math.cos(el), math.sin(a) * math.cos(el), math.sin(el)))
        sup = max((p - mid).dot(n) for p in pts)
        planes.append((mid + n * sup * bite, n))
    planes.append((Vector((0, 0, c[2])), Vector((0, 0, -1))))   # flat on the ground (every stone stands on it)
    if split:
        ca = rr.uniform(0, math.tau)
        cn = Vector((math.cos(ca), math.sin(ca), rr.uniform(-0.12, 0.12))).normalized()
        cp = mid + cn * rr.uniform(-0.12, 0.12) * min(h[0], h[1])
        m.bm.free()
        halves = []
        for sign in (1, -1):
            hm = M(); hm.box((c[0], c[1], c[2] + h[2]), h, rot=yaw, tilt=tilt)
            fracture(hm, planes + [(cp, cn * sign)], 0.0)
            if sign < 0:
                for v in hm.bm.verts:
                    v.co += cn * 0.045
            halves.append(hm)
        for hm in halves:
            for k in range(carves):
                carve(hm, mid, rr, length=rr.uniform(0.6, 1.0) * max(h[0], h[1], h[2]) * 2)
        return halves
    fracture(m, planes, 0.0)
    for k in range(carves):
        carve(m, mid, rr, length=rr.uniform(0.6, 1.0) * max(h[0], h[1], h[2]) * 2)
    return [m]

ROCKS = {   # (merged into PIECES below; chamfered at 70 deg only, as approved)
    # single stones
    'boulder_a': lambda: rock((0, 0, 0), (0.45, 0.35, 0.3), 31, cuts=8, rise=0.3, carves=1),
    'boulder_b': lambda: rock((0, 0, 0), (0.75, 0.55, 0.45), 32, cuts=9, rise=0.5, carves=2),
    'boulder_c': lambda: rock((0, 0, 0), (0.9, 0.7, 0.95), 33, cuts=10, rise=0.8, carves=1, split=True),   # the novelty: split right through
    # a tall stone with smaller ones set into its foot (references 1 and 3)
    'rock_cluster_a': lambda: (rock((0, 0, 0), (0.75, 0.6, 1.15), 41, cuts=11, rise=1.0, carves=2)
        + rock((0.7, 0.2, 0), (0.5, 0.45, 0.45), 42, rise=0.4, carves=1)
        + rock((-0.6, -0.3, 0), (0.45, 0.4, 0.38), 43, rise=0.4)
        + rock((0.15, -0.7, 0), (0.38, 0.32, 0.26), 44, cuts=7, rise=0.3)
        + rock((-0.35, 0.6, 0), (0.3, 0.26, 0.22), 46, cuts=7, rise=0.3)
        + rock((1.05, -0.45, 0), (0.22, 0.2, 0.15), 45, cuts=6, rise=0.2)),
    # a low, wide heap of broken rock (reference 2): what a scree is made of
    'rock_cluster_b': lambda: (rock((0, 0, 0), (0.7, 0.55, 0.62), 51, cuts=9, rise=0.7, carves=2)
        + rock((0.72, 0.28, 0), (0.55, 0.45, 0.38), 52, rise=0.4, carves=1)
        + rock((-0.75, 0.15, 0), (0.5, 0.4, 0.32), 53, rise=0.4)
        + rock((0.1, 0.72, 0), (0.42, 0.34, 0.26), 54, cuts=7, rise=0.3)
        + rock((-0.3, -0.7, 0), (0.38, 0.3, 0.22), 55, cuts=7, rise=0.3)
        + rock((1.0, -0.55, 0), (0.25, 0.22, 0.15), 56, cuts=6, rise=0.2)
        + rock((-1.1, -0.45, 0), (0.2, 0.18, 0.12), 57, cuts=6, rise=0.2)),
    # small clusters close to the ground: knee high at most
    'rock_cluster_c': lambda: (rock((0, 0, 0), (0.55, 0.45, 0.3), 61, cuts=8, rise=0.3, carves=1)
        + rock((0.6, 0.3, 0), (0.35, 0.3, 0.2), 62, cuts=7, rise=0.2)
        + rock((-0.55, 0.2, 0), (0.3, 0.26, 0.16), 63, cuts=7, rise=0.2)
        + rock((0.1, -0.55, 0), (0.22, 0.2, 0.12), 64, cuts=6, rise=0.1)),
    'rock_cluster_d': lambda: (rock((0, 0, 0), (0.7, 0.4, 0.22), 71, cuts=8, rise=0.2, carves=1)
        + rock((0.75, -0.25, 0), (0.4, 0.32, 0.25), 72, cuts=7, rise=0.3)
        + rock((-0.8, 0.2, 0), (0.32, 0.28, 0.18), 73, cuts=7, rise=0.2)
        + rock((0.2, 0.5, 0), (0.25, 0.2, 0.12), 74, cuts=6, rise=0.1)
        + rock((-0.3, -0.5, 0), (0.2, 0.18, 0.1), 75, cuts=6, rise=0.1)),
    'rock_cluster_e': lambda: (rock((0, 0, 0), (0.45, 0.4, 0.35), 81, cuts=8, rise=0.4, carves=1)
        + rock((0.5, -0.35, 0), (0.4, 0.3, 0.22), 82, cuts=7, rise=0.2, carves=1)
        + rock((-0.25, 0.55, 0), (0.38, 0.28, 0.2), 83, cuts=7, rise=0.2)
        + rock((-0.6, -0.3, 0), (0.25, 0.22, 0.14), 84, cuts=6, rise=0.1)
        + rock((0.85, 0.3, 0), (0.2, 0.17, 0.1), 85, cuts=6, rise=0.1)),
}

# ---------------- wall ledges (2026-12-14) ----------------
# Ledges that stand out from a wall over a drop, for jump paths (chasm halls: RuinBuilder.
# _chasm_ledges). A full piece is 2.8 m along the wall, a half 1.4 m; 1.1 m deep.
LEDGE_W = 2.8
LEDGE_D = 1.1

def ledge_stone(w=LEDGE_W, d=LEDGE_D):
    """A stone ledge on carved corbels. Origin at the middle of its top surface's wall edge;
    it juts out along -Y."""
    m = M()
    m.box((0, -d / 2, -0.15), (w / 2, d / 2, 0.15))
    m.box((0, -d - 0.04, -0.21), (w / 2, 0.05, 0.08))                                      # drip moulding
    n = 3 if w > 2.0 else 2
    for i in range(n):
        x = -w / 2 + 0.35 + i * (w - 0.7) / max(n - 1, 1)
        for k in range(3):
            dk = d * 0.85 * (1.0 - k * 0.3)
            m.box((x, -dk / 2, -0.3 - 0.11 - k * 0.22), (0.2 - k * 0.03, dk / 2, 0.11))
    return m

def ledge_gallery(w=LEDGE_W, d=LEDGE_D + 0.2):
    """What's left of a fallen gallery: a deck stub broken off at one end, its bracket, and a
    stretch of balustrade along its side (never along the front: that edge is mantled).
    Origin at the middle of its top surface's wall edge; it juts out along -Y."""
    m = M()
    whole = w * 0.78
    x0 = -w / 2
    m.box((x0 + whole / 2, -d / 2, -0.175), (whole / 2, d / 2, 0.175))
    m.box((x0 + whole / 2, -d - 0.06, -0.12), (whole / 2, 0.06, 0.12))                      # fascia
    # the broken end: a few blocks of deck still hanging on, shorter toward the front
    for k, (len_k, dep_k) in enumerate(((0.32, 0.95), (0.2, 0.6), (0.12, 0.3))):
        xs = x0 + whole + sum(l for l, _ in ((0.32, 0.95), (0.2, 0.6), (0.12, 0.3))[:k])
        m.box((xs + len_k / 2, -d * dep_k / 2, -0.175 - k * 0.03), (len_k / 2, d * dep_k / 2, 0.175 - k * 0.03),
              tilt=Vector((0, 0.04 * (k + 1), 0)))
    for k, (dd, hh) in enumerate(((d * 0.9, 0.3), (d * 0.62, 0.35), (d * 0.36, 0.35))):
        z = -0.35 - sum(h for _, h in ((d * 0.9, 0.3), (d * 0.62, 0.35), (d * 0.36, 0.35))[:k])
        m.box((x0 + 0.45, -dd / 2, z - hh / 2), (0.3, dd / 2, hh / 2))                       # bracket
    # balustrade along the unbroken side
    xr = x0 + 0.12
    m.box((xr, -d / 2, 0.9), (0.08, d / 2 - 0.05, 0.06))                                    # rail
    m.box((xr, -d / 2, 0.06), (0.09, d / 2 - 0.05, 0.06))                                   # plinth
    for k in range(4):
        y = -0.15 - k * (d - 0.3) / 3
        m.box((xr, y, 0.48), (0.05, 0.05, 0.36))
    return m

def ledge_timber(w=LEDGE_W, d=LEDGE_D):
    """A timber platform: planks on beams set into the wall, propped by struts, one plank
    split off short. Origin at the middle of its top surface's wall edge; it juts out
    along -Y. (Wood: the builder gives it the timber material.)"""
    m = M()
    n = 5
    pd = d / n
    for k in range(n):
        y = -pd * (k + 0.5)
        short = 0.55 if k == n - 2 else 0.0
        lx = w - short
        m.box((-w / 2 + lx / 2, y, -0.04), (lx / 2, pd / 2 - 0.012, 0.04))
    for x in (-w / 2 + 0.25, 0.0, w / 2 - 0.25):
        m.box((x, -(d + 0.04) / 2, -0.17), (0.09, (d + 0.04) / 2, 0.09))                   # beams (not past the planks: heads catch on them)
        # a strut from the wall up to the beam's end
        L = math.hypot(d * 0.85, 0.9)
        m.box((x, -d * 0.425, -0.26 - 0.45), (0.06, L / 2, 0.06), tilt=Vector((-math.atan2(0.9, d * 0.85), 0, 0)))
    return m

PIECES = {
    'ledge_stone': lambda: ledge_stone(),
    'ledge_stone_half': lambda: ledge_stone(LEDGE_W / 2),
    'ledge_gallery': lambda: ledge_gallery(),
    'ledge_gallery_half': lambda: ledge_gallery(LEDGE_W / 2),
    'ledge_timber': lambda: ledge_timber(),
    'ledge_timber_half': lambda: ledge_timber(LEDGE_W / 2),
    'pier_base': pier_base, 'pier_shaft': pier_shaft, 'pier_capital': pier_capital,
    'pier_broken_a': lambda: broken_shaft('pier', 0), 'pier_broken_b': lambda: broken_shaft('pier', 1), 'pier_broken_c': lambda: broken_shaft('pier', 2),
    'column_base': column_base, 'column_shaft': column_shaft, 'column_capital': column_capital,
    'column_broken_a': lambda: broken_shaft('column', 0), 'column_broken_b': lambda: broken_shaft('column', 1), 'column_broken_c': lambda: broken_shaft('column', 2),
    'drum_fallen': lambda: drum_fallen(1.0),
    'arch_arcade': lambda: arch_arcade(4.2),
    'rib': lambda: rib(1.0),
    'doorway': lambda: doorway(),
    'wall_bay': lambda: wall_bay(),
    'wall_alcove': lambda: wall_alcove(niches=1),
    'wall_alcove_triple': lambda: wall_alcove(niches=3),
    'buttress': lambda: buttress(),
    'balustrade': lambda: balustrade(),
    'dais': lambda: dais(),
    'corbel': lambda: corbel(),
    'merlon': lambda: merlon_section(),
    'spiral_stair': lambda: spiral_stair(),
    'gallery_deck': lambda: gallery_deck(),
    'gallery_bracket': lambda: gallery_bracket(),
    'bridge_span': lambda: bridge_span(),
    'corner_pier_shaft': corner_pier_shaft,
    'vault_boss': lambda: vault_boss(),
    'portcullis': lambda: portcullis(),
    'great_pier_base': great_pier_base, 'great_pier_shaft': great_pier_shaft, 'great_pier_capital': great_pier_capital,
    'great_pier_broken_a': lambda: broken_shaft('great', 0), 'great_pier_broken_b': lambda: broken_shaft('great', 1), 'great_pier_broken_c': lambda: broken_shaft('great', 2),
    'great_arch': lambda: great_arch(),
    'stair_step': lambda: stair_step(),
    'stair_tread': lambda: stair_tread(),
    'stair_rail': lambda: stair_rail(),
    'stair_newel': lambda: stair_newel(),
    'brazier_anchor': lambda: brazier_anchor(),
    'brazier_chain': lambda: brazier_chain(),
    'brazier_bowl': lambda: brazier_bowl(),
    'torch_sconce': lambda: torch_sconce(),
    'landing': lambda: landing(),
    'terrace_wall': lambda: terrace_wall(),
    'parapet': lambda: parapet(),
    'balcony': lambda: balcony(),
    'window_tall': lambda: window_tall(),
    'stair_niche_arch': lambda: stair_niche_arch(),
}
for _n, _fn in ROCKS.items():
    PIECES[_n] = (lambda f: lambda: merge(f()))(_fn)

def bake_ao(objs):
    """Crevice shading (ambient occlusion) baked into each vertex's colour: grooves, inside
    corners and undersides darken; open faces stay full bright. Lifted so nothing goes black."""
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 48
    sc.render.bake.target = 'VERTEX_COLORS'
    for o in objs:
        ca = o.data.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')    # per face corner: a deep niche's shade doesn't bleed onto the faces round it
        o.data.color_attributes.active_color_name = 'Col'
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.bake(type='AO')
    for o in objs:
        for d in o.data.color_attributes['Col'].data:
            v = 0.5 + 0.5 * (d.color[0] ** 1.3)
            d.color = (v, v, v, 1.0)

bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.world = bpy.data.worlds.new('w')
mat = bpy.data.materials.new('kit_stone')
report = {}
import copy
ONLY = [n for n in os.environ.get('ONLY', '').split(',') if n]
for name, fn in PIECES.items():
    if ONLY and name not in ONLY:
        continue
    cap = CAP_COMPLEX if any(k in name for k in COMPLEX) else CAP
    chosen = None
    for ang in ((35, 50, 70, None) if name not in NO_BEVEL and name not in NO_CHAMFER else (None,)) if name not in ROCKS else (70, None):
        R.seed(hash(name) & 0xffff)                 # same random detail on every attempt
        parts = fn()
        if not isinstance(parts, list):
            parts = [(name, parts)]
        objs, tris = [], 0
        for part_name, part in parts:
            o, t = part.finish(part_name if len(parts) > 1 else name, ang)
            objs.append(o); tris += t
        if tris <= cap or ang is None:
            chosen = (objs, tris, ang); break
        for o in objs: bpy.data.objects.remove(o)
    objs, tris, ang = chosen
    for o in objs: o.data.materials.append(mat)
    if name not in NO_BEVEL:
        bake_ao(objs)
    report[name] = (tris, cap, ang)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs: o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', use_selection=True, export_format='GLB',
                              export_vertex_color='ACTIVE')
    for o in objs: bpy.data.objects.remove(o)
for k, (v, cap, ang) in report.items():
    print(f'TRIS {k:24s} {v:5d} / {cap}  bevel>{ang}' + ('   OVER BUDGET' if v > cap else ''))
