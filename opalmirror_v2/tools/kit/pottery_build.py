# Pottery (prop modelling specs, batch 1): squat bowl, oil flask, storage jar and lidded urn,
# each a lathe spin of a profile so it reads as wheel-thrown, in two shapes (_a, _b). Pots are
# hollow (an outer and an inner wall joined at the lip). Each comes intact and worn (_worn:
# dents broken out of its lip, the wall kept closed), and as a set of fracture pieces
# (_frags: 3-4 large pieces of the wall with its full thickness, cracks zigzagging along a finer
# triangulation; handles go with a neighbouring piece, a lid stays whole). In game a pot
# that is struck bursts into its pieces as physics bodies that tumble and settle (RuinPot);
# nothing collides with the player.
# Origin at the middle of the pot's foot on the floor; each fracture piece is its own object
# placed where it sits in the pot. UVs: u round the pot, v up its profile
# (assets/textures/props/clay.png, from ambientCG Clay001).
#   python3 pottery_build.py -- <outdir> [<clay.png>]        (POTS=name,name to build some)
import sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
OUTDIR = argv[0]
TEX = argv[1] if len(argv) > 1 else None
here = os.path.dirname(os.path.abspath(__file__))
os.environ['BONES'] = '__none__'                 # (bone_build's helpers, without building bones)
sys.argv = ['bone_build.py', '--', OUTDIR]
exec(compile(open(os.path.join(here, 'bone_build.py')).read(), 'bone_build.py', 'exec'))
import bpy, bmesh, math, random
from mathutils import Vector, Matrix, Euler

TRI_CAP = 1000
FRAG_CAP = 1200       # a broken piece (lives a few seconds; the kit allows 1,200 for moulded pieces)


# --- shapes ----------------------------------------------------------------------------------
# A body is a list of (height, radius) from the foot (h 0) up to the rim, in metres. Spec
# profile guides (height fractions from the base): bowl widest at 0.7, rim turned out; flask
# widest at 0.35, neck from 0.6 at a third of the body's width, flared lip; jar widest at 0.6,
# neck at 0.88, rolled rim; urn straight 0.05-0.65, shoulder at 0.75, domed lid with a knob.

def bowl_body(H, R, v):
    return [(0.0, R * 0.42), (H * 0.08, R * 0.44), (H * 0.1, R * 0.52), (H * 0.4, R * 0.86),
            (H * 0.7, R * (1.0 + 0.02 * v)), (H * 0.92, R * 0.98), (H, R * 1.03)]


def flask_body(H, R, v):
    n = R * 0.36
    return [(0.0, R * 0.5), (H * 0.04, R * 0.62), (H * 0.18, R * 0.92), (H * 0.35, R),
            (H * 0.5, R * 0.86), (H * 0.6, n * 1.25), (H * 0.66, n), (H * 0.9, n * (0.92 - 0.06 * v)),
            (H * 0.96, n * 1.15), (H, n * 1.45)]


def jar_body(H, R, v):
    n = R * 0.52
    return [(0.0, R * 0.38), (H * 0.04, R * 0.48), (H * 0.2, R * 0.78), (H * 0.4, R * 0.95),
            (H * 0.6, R), (H * 0.74, R * (0.9 - 0.04 * v)), (H * 0.84, R * 0.66), (H * 0.88, n),
            (H * 0.95, n * 0.98), (H * 0.975, n * 1.1), (H, n * 1.06)]


def urn_body(H, R, v):
    return [(0.0, R * 0.8), (H * 0.05, R * 0.84), (H * 0.35, R * (0.85 + 0.03 * v)), (H * 0.65, R * 0.9),
            (H * 0.75, R), (H * 0.84, R * 0.88), (H * 0.9, R * 0.74), (H * 0.95, R * 0.72), (H, R * 0.76)]


def lid_profile(R_rim):
    """A domed lid with a knob, solid, its flange sitting just inside the urn's rim."""
    r = R_rim * 1.06
    k = SCALE
    return [(0.0, 0.0), (0.0, R_rim * 0.86), (-0.012 * k, R_rim * 0.84), (-0.012 * k, R_rim * 0.92),   # the flange
            (0.0, r), (0.012 * k, r * 0.98), (0.03 * k, r * 0.72), (0.042 * k, 0.02 * k), (0.046 * k, 0.017 * k),
            (0.058 * k, 0.024 * k), (0.066 * k, 0.0)]


# Twice the spec's sizes (Noah, 2026-12-13: the spec's pots read half the size they
# should): a jar stands about 1.2 m, a bowl 0.24 m. Every size below is the spec's, x SCALE.
SCALE = 2.0
SHAPES = {
    # name: body, height, radius, wall, segments, handles, lid, inner depth when intact
    'pot_bowl_a': (bowl_body, 0.12, 0.125, 0.008, 9, 0, False, None, 0),
    'pot_bowl_b': (bowl_body, 0.1, 0.135, 0.008, 10, 0, False, None, 1),
    'pot_flask_a': (flask_body, 0.25, 0.06, 0.007, 8, 1, False, 0.09, 0),
    'pot_flask_b': (flask_body, 0.23, 0.065, 0.007, 9, 1, False, 0.09, 1),
    'pot_jar_a': (jar_body, 0.6, 0.175, 0.012, 12, 2, False, 0.14, 0),
    'pot_jar_b': (jar_body, 0.56, 0.185, 0.012, 12, 2, False, 0.14, 1),
    'pot_urn_a': (urn_body, 0.45, 0.15, 0.01, 10, 0, True, 0.06, 0),
    'pot_urn_b': (urn_body, 0.42, 0.155, 0.01, 10, 0, True, 0.06, 1),
}
SHAPES = {k: (v[0], v[1] * SCALE, v[2] * SCALE, v[3] * SCALE) + v[4:7] + (None if v[7] is None else v[7] * SCALE, v[8])
          for k, v in SHAPES.items()}


# --- building ---------------------------------------------------------------------------------

def _inward(body, i, t):
    """The point t inside the wall at body[i] (offset along the profile's normal)."""
    h, r = body[i]
    a = body[max(i - 1, 0)]
    c = body[min(i + 1, len(body) - 1)]
    dh, dr = c[0] - a[0], c[1] - a[1]
    l = math.hypot(dh, dr) or 1.0
    nh, nr = dr / l, -dh / l              # (normal pointing out of the pot)
    return (h - nh * t, max(r - nr * t, 0.0))


def hollow(body, t, depth=None):
    """The whole profile of a hollow pot: foot centre, outside up to the lip, inside back
    down. depth: how far the inside goes below the lip before it closes (intact pots with a
    narrow neck only need a little, the dark mouth); None: all the way to the floor."""
    H = body[-1][0]
    prof = [(0.0, 0.0)] + body
    inner = []
    for i in range(len(body) - 1, 0, -1):
        p = _inward(body, i, t)
        if depth is not None and p[0] < H - depth:
            inner.append((H - depth, p[1]))
            break
        inner.append(p)
    floor = inner[-1][0] if depth is not None else max(t * 1.6, body[1][0] + t)
    if depth is None:
        inner.append((floor, max(inner[-1][1] * 0.6, 0.0)))
    inner.append((floor, 0.0))
    return prof + inner


def revolve(b, prof, segs, at=Matrix(), turn=0.0):
    """Spin a profile [(h, r)] round the vertical axis; radius 0 makes a single point."""
    rings = []
    for h, r in prof:
        if r < 1e-5:
            rings.append([b.bm.verts.new(at @ Vector((0, 0, h)))])
        else:
            rings.append([b.bm.verts.new(at @ Vector((r * math.cos(2 * math.pi * k / segs + turn),
                                                      r * math.sin(2 * math.pi * k / segs + turn), h)))
                          for k in range(segs)])
    rmax = max(r for _, r in prof)
    vs = [0.0]
    for i in range(1, len(prof)):
        vs.append(vs[-1] + math.hypot(prof[i][0] - prof[i - 1][0], prof[i][1] - prof[i - 1][1]))
    circ = 2 * math.pi * rmax
    for i in range(len(rings) - 1):
        A, B = rings[i], rings[i + 1]
        for k in range(segs):
            j = (k + 1) % segs
            if len(A) == 1 and len(B) == 1:
                continue
            if len(A) == 1:
                quad = (A[0], B[j], B[k])
            elif len(B) == 1:
                quad = (A[k], A[j], B[0])
            else:
                quad = (A[k], A[j], B[j], B[k])
            f = b._face(quad)
            if f:
                for l in f.loops:
                    p = at.inverted() @ l.vert.co
                    a = math.atan2(p.y, p.x) % (2 * math.pi)
                    l[b.uv].uv = (circ * a / (2 * math.pi), vs[i] if l.vert in A else vs[i + 1])


def handle(b, at, a, h_top, r_top, h_bot, r_bot, out, thick):
    """A loop handle in the vertical plane at angle a, from the neck down to the shoulder."""
    d = Vector((math.cos(a), math.sin(a), 0))
    pts = []
    for k in range(6):
        s = k / 5
        rr = r_top + (r_bot - r_top) * s + out * math.sin(math.pi * s) + out * 0.35 * (1 - s)
        hh = h_top + (h_bot - h_top) * (s * s * 0.6 + s * 0.4)
        pts.append(at @ (d * rr + Vector((0, 0, hh))))
    b.tube(pts, [(thick, thick * 0.75)] * len(pts), 5, up=Vector((0, 0, 1)).cross(d))


def handle_specs(name):
    """[(angle, h_top, r_top, h_bottom, r_bottom, out, thickness)] for a pot's handles."""
    body_fn, H, R, t, segs, handles, lidded, depth, v = SHAPES[name]
    body = body_fn(H, R, v)
    out = []
    top = body[-4] if handles == 2 else body[-3]
    sh = max(body, key=lambda p: p[1])
    for k in range(handles):
        a = math.pi * (k * 2 / handles) + 0.3
        if handles == 2:       # jar: neck to shoulder, either side
            out.append((a, top[0], top[1] * 0.98, sh[0] + (H - sh[0]) * 0.35, sh[1] * 0.93, R * 0.18, 0.011 * SCALE))
        else:                  # flask: one small loop from the neck to the shoulder
            out.append((a, H * 0.86, top[1], H * 0.55, body[4][1] * 0.98, R * 0.3, 0.0055 * SCALE))
    return out


def pot(b, name, at=Matrix(), full=False, with_lid=True):
    """Build a pot (and its lid, seated) into b."""
    body_fn, H, R, t, segs, handles, lidded, depth, v = SHAPES[name]
    body = body_fn(H, R, v)
    revolve(b, hollow(body, t, None if full else depth), segs, at)   # (wound facing out, as spun)
    before = set(b.bm.faces)
    for spec in handle_specs(name):
        handle(b, at, *spec)
    hf = [f for f in b.bm.faces if f not in before]
    if hf:                                    # the handles' tubes: let Blender face them out
        bmesh.ops.recalc_face_normals(b.bm, faces=hf)
    if lidded and with_lid:
        lid(b, name, at @ Matrix.Translation((0, 0, H)))
    return body


def lid(b, name, at):
    body_fn, H, R, t, segs, *_ = SHAPES[name]
    revolve(b, lid_profile(body_fn(H, R, 0)[-1][1]), segs, at)


# --- wear and fracture ----------------------------------------------------------------------

def _ang(v):
    return math.atan2(v.y, v.x) % (2 * math.pi)


def _adiff(a, b):
    return abs((a - b + math.pi) % (2 * math.pi) - math.pi)


def worn(b, name, rng):
    """An old pot: a few dents broken out of its lip. The lip is pressed down, never cut
    open, so the wall stays closed (no holes into the hollow between its two faces)."""
    body_fn, H, R, t, segs, handles, lidded, depth, v = SHAPES[name]
    pot(b, name)
    for _ in range(rng.randint(1, 3)):
        a0 = rng.uniform(0, 2 * math.pi)
        w = (2 * math.pi / segs) * rng.uniform(0.7, 1.4)
        dep = H * rng.uniform(0.04, 0.1)
        for vv in b.bm.verts:
            co = vv.co
            if co.z > H - dep and co.z <= H + 0.0005 and _adiff(_ang(co), a0) < w:
                k = 1.0 - (_adiff(_ang(co), a0) / w) ** 2
                co.z = min(co.z, H - dep * k * rng.uniform(0.75, 1.0))


FRAGS = {'pot_bowl': 3, 'pot_flask': 3, 'pot_jar': 4, 'pot_urn': 3}   # (an urn's lid is a 4th piece)


def fracture(name, rng):
    """The pot's wall split into chunky pieces: [(Bone, centre)]. The outer surface is cut
    finer and its points nudged, then each triangle joins the nearest of a few weighted
    seed points (so cracks zigzag along triangle edges); each piece is then given the
    wall's thickness (solidify), so its broken edges show solid clay."""
    body_fn, H, R, t, segs, handles, lidded, depth, v = SHAPES[name]
    body = body_fn(H, R, v)
    S = Bone()
    revolve(S, [(0.0, 0.0)] + body, segs)
    bm = S.bm
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    step = min(2 * math.pi * R / segs, H / len(body)) * 0.22
    for vv in bm.verts:                  # nudge inner points round and up the wall (not the rim)
        if vv.is_boundary or math.hypot(vv.co.x, vv.co.y) < 1e-4:
            continue
        r = math.hypot(vv.co.x, vv.co.y)
        a = _ang(vv.co) + rng.uniform(-1, 1) * step / r
        vv.co = Vector((r * math.cos(a), r * math.sin(a), vv.co.z + rng.uniform(-1, 1) * step * 0.7))
    bm.faces.ensure_lookup_table()
    faces = list(bm.faces)
    area = [f.calc_area() for f in faces]
    n = FRAGS[name.rsplit('_', 1)[0]]
    # a few big pieces: seeds spread round the pot at mid heights, so each piece is a large
    # curved wedge of the wall (the foot splits between them)
    a0 = rng.uniform(0, 2 * math.pi)
    seeds = []
    for k in range(n):
        a = a0 + 2 * math.pi * k / n + rng.uniform(-0.35, 0.35)
        h = H * rng.uniform(0.3, 0.7)
        seeds.append(Vector((math.cos(a) * R, math.sin(a) * R, h)))
    w = [rng.uniform(0.85, 1.15) for _ in seeds]
    cell = [min(range(n), key=lambda k: (f.calc_center_median() - seeds[k]).length * w[k]) for f in faces]
    # no slivers: a patch of a cell cut off from the rest joins the cell around it
    idx = {f: i for i, f in enumerate(faces)}
    for _ in range(4):
        seen = set()
        for i, f in enumerate(faces):
            if i in seen:
                continue
            isle, stack = [], [i]
            seen.add(i)
            while stack:
                j = stack.pop()
                isle.append(j)
                for e in faces[j].edges:
                    for g in e.link_faces:
                        k = idx[g]
                        if k not in seen and cell[k] == cell[i]:
                            seen.add(k)
                            stack.append(k)
            if len(isle) < 6:
                near = {}
                for j in isle:
                    for e in faces[j].edges:
                        for g in e.link_faces:
                            if cell[idx[g]] != cell[i]:
                                near[cell[idx[g]]] = near.get(cell[idx[g]], 0) + 1
                if near:
                    new = max(near, key=near.get)
                    for j in isle:
                        cell[j] = new
    pieces = []
    for k in sorted(set(cell)):
        P = Bone()
        P.bm.free()
        P.bm = bm.copy()
        P.uv = P.bm.loops.layers.uv.verify()
        P.bm.faces.ensure_lookup_table()
        dead = [P.bm.faces[i] for i in range(len(faces)) if cell[i] != k]
        bmesh.ops.delete(P.bm, geom=dead, context='FACES')
        loose = [vv for vv in P.bm.verts if not vv.link_faces]
        bmesh.ops.delete(P.bm, geom=loose, context='VERTS')
        if not P.bm.faces:
            continue
        thicken(P, t)
        pieces.append([P, seeds[k]])
    # handles go with the piece whose seed is nearest the handle's middle
    for spec in handle_specs(name):
        a, h1, r1, h2, r2, out, th = spec
        mid = Vector((math.cos(a), math.sin(a), 0)) * ((r1 + r2) * 0.5 + out) + Vector((0, 0, (h1 + h2) * 0.5))
        P = min(pieces, key=lambda pc: (pc[1] - mid).length)[0]
        handle(P, Matrix(), *spec)
    if lidded:
        L = Bone()
        lid(L, name, Matrix.Translation((0, 0, H)))
        pieces.append([L, Vector((0, 0, H))])
    return [pc[0] for pc in pieces]


def thicken(P, t):
    """Give a piece of the pot's outer surface its wall: a copy moved inward by t (toward the
    axis on the wall, up on the base, both at the foot's corner) with its faces turned round,
    and a strip closing every broken edge. Worked out from the pot's own shape, so it never
    spikes where a piece's outline pinches to a point (Blender's solidify did)."""
    bm = P.bm
    inner = {}
    for v in list(bm.verts):
        c = v.co
        r = math.hypot(c.x, c.y)
        d = Vector((0, 0, 0))
        if c.z > 0.004 and r > 1e-4:
            d -= Vector((c.x / r, c.y / r, 0)) * t
        if c.z <= 0.004 or (c.z < t * 1.5):
            d += Vector((0, 0, t))
        if c.z <= 0.004 and r > 1e-4 and any(e.other_vert(v).co.z > 0.004 for e in v.link_edges):
            d -= Vector((c.x / r, c.y / r, 0)) * t        # the foot's corner
        inner[v] = bm.verts.new(c + d)
    outer = list(bm.faces)
    rims = [e for e in bm.edges if len(e.link_faces) == 1]
    for f in outer:
        vs = [inner[v] for v in f.verts]
        vs.reverse()
        try:
            g = bm.faces.new(vs)
            for l, lo in zip(g.loops, reversed(list(f.loops))):
                l[P.uv].uv = lo[P.uv].uv
        except ValueError:
            pass
    for e in rims:
        a, b = e.verts
        f = e.link_faces[0]
        # keep the strip's winding opposite to the outer face's use of this edge
        loop = next(l for l in f.loops if l.edge == e)
        if loop.vert == a:
            a, b = b, a
        try:
            bm.faces.new((a, b, inner[b], inner[a]))
        except ValueError:
            pass
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])


def piece_object(P, oname):
    """A fracture piece as its own object, its origin at its middle (so it spins true)."""
    bm = P.bm
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    c = sum((vv.co for vv in bm.verts), Vector()) / len(bm.verts)
    for vv in bm.verts:
        vv.co -= c
    me = bpy.data.meshes.new(oname); bm.to_mesh(me); bm.free()
    for p in me.polygons:
        p.use_smooth = False
    o = bpy.data.objects.new(oname, me); bpy.context.collection.objects.link(o)
    o.location = c
    return o, len(me.polygons)


cmat = bpy.data.materials.new('clay')
cmat.use_nodes = True
if TEX:
    nt = cmat.node_tree
    img = nt.nodes.new('ShaderNodeTexImage')
    img.image = bpy.data.images.load(TEX)
    img.interpolation = 'Closest'
    nt.links.new(img.outputs['Color'], nt.nodes['Principled BSDF'].inputs['Base Color'])
    nt.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.85

jobs = []
for i, name in enumerate(SHAPES):
    jobs.append((name, 'intact', i * 7 + 1))
    jobs.append((name + '_worn', 'worn', i * 7 + 2))
    jobs.append((name + '_frags', 'frags', i * 7 + 3))

only = [n for n in os.environ.get('POTS', '').split(',') if n]
for out, kind, seed in jobs:
    if only and out not in only:
        continue
    name = out.split('_worn')[0].split('_frags')[0]
    rng = random.Random(seed)
    if kind == 'frags':
        objs, tris = [], []
        for k, P in enumerate(fracture(name, rng)):
            o, n_t = piece_object(P, '%s_%d' % (out, k))
            o.data.materials.append(cmat)
            objs.append(o)
            tris.append(n_t)
        assert max(tris) <= FRAG_CAP, (out, tris)
        bake_ao(objs)
        bpy.ops.object.select_all(action='DESELECT')
        for o in objs:
            o.select_set(True)
        bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{out}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')
        print('POT %-28s %2d pieces, %s tris' % (out, len(objs), tris))
        for o in objs:
            bpy.data.objects.remove(o)
        continue
    b = Bone()
    if kind == 'worn':
        worn(b, name, rng)
    else:
        pot(b, name)
    o, tris = b.finish(out, 1.0, False)
    assert tris <= TRI_CAP, (out, tris)
    o.data.materials.append(cmat)
    bake_ao([o])
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{out}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')
    dims = o.dimensions
    print('POT %-28s %4d tris  %.2f x %.2f x %.2f m' % (out, tris, dims.x, dims.y, dims.z))
    bpy.data.objects.remove(o)
