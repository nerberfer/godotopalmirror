# Set pieces for Sandstone's own rooms (scripts/World/Ruin/ruin_sandstone.gd): the obelisk, broken off, with the
# lengths and the tip that fell from it, carved with the signs in glyphs.py, and the dune bowl's hanging platforms.
# Blender Z-up, sizes in metres. Stone is mapped by world position in game; crevice shading is in the vertex colours.
# Needs bpy and shapely 2.1 or later.   ONLY=obelisk_stump,... python3 sandstone_build.py -- <outdir>
import sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
OUTDIR = argv[0]
WANT = [n for n in os.environ.get('ONLY', '').split(',') if n]
os.environ['ONLY'] = '__none__'
sys.argv = ['kit_build.py', '--', OUTDIR]
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
exec(compile(open(os.path.join(here, 'kit_build.py')).read(), 'kit_build.py', 'exec'))
import bpy, bmesh, math, random
from mathutils import Vector, Matrix
import shapely
from shapely.geometry import Polygon
from shapely.ops import unary_union
from glyphs import SIGNS, EMBLEMS, put, disc, ring, turned

RELIEF = 0.0
DEEP = 0.1                          # how far the emblems are cut in; the small signs a little less
CUT, SIDE = 1, 2                    # what a face is, for its shading: the floor of a carving, its sides


# ---------------- carving ----------------

def parts(g):
    return [] if g is None or g.is_empty else [p for p in getattr(g, 'geoms', [g]) if p.geom_type == 'Polygon' and p.area > 1e-5]


def triangles(g):
    out = []
    for p in parts(g):
        out += [list(t.exterior.coords)[:3] for t in parts(shapely.constrained_delaunay_triangles(p))]
    return out


def carve_panel(m, panel, cut, at, deep=DEEP):
    """A flat face with a design sunk into it. at(u, v, out) puts a point of the design in space."""
    tag = m.bm.faces.layers.int.get('part') or m.bm.faces.layers.int.new('part')
    def tri(t, out, kind):
        f = m.f([m.v(at(u, v, out)) for u, v in t])
        if f:
            f[tag] = kind
    cut = cut.intersection(panel.buffer(-0.02)).buffer(0)
    for t in triangles(panel.difference(cut)):
        tri(t, 0.0, 0)
    for p in parts(cut):
        for t in triangles(p):
            tri(t, -deep, CUT)
        for loop in [p.exterior] + list(p.interiors):
            c = list(loop.coords)
            for a, b in zip(c, c[1:]):
                f = m.f([m.v(at(*a, 0.0)), m.v(at(*b, 0.0)), m.v(at(*b, -deep)), m.v(at(*a, -deep))])
                if f:
                    f[tag] = SIDE


def inlay_panel(m, gems, at, deep=DEEP):
    """The opals set in a design's cuts: a little short of the face, with an edge of their own."""
    for p in parts(gems):
        p = p.buffer(-0.012)
        for q in parts(p):
            for t in triangles(q):
                m.f([m.v(at(u, v, -deep * 0.35)) for u, v in t])
            for loop in [q.exterior] + list(q.interiors):
                c = list(loop.coords)
                for a, b in zip(c, c[1:]):
                    m.f([m.v(at(*a, -deep * 0.35)), m.v(at(*b, -deep * 0.35)), m.v(at(*b, -deep - 0.01)), m.v(at(*a, -deep - 0.01))])


# ---------------- the obelisk ----------------

def on_face(side, half, taper, u, z, out=0.0):
    """A point on one of the four faces: u across it (to the right as you face it), z up it, out of it."""
    p = Vector((half - taper * z + out, u, z))
    p.rotate(Matrix.Rotation(side * math.pi / 2, 3, 'Z'))
    return p


def shaft(m, half, z0, z1, taper, cham, designs, tip=0.0):
    """A square shaft with cut corners, `half` wide at z=0, narrowing by `taper` a metre, a design cut into each face;
    tip: a point this tall on top."""
    ring = lambda z, h, c: [Vector((x, y, z)) for x, y in [(h, -h + c), (h, h - c), (h - c, h), (-h + c, h), (-h, h - c), (-h, -h + c), (-h + c, -h), (h - c, -h)]]
    lo, hi = ring(z0, half - taper * z0, cham), ring(z1, half - taper * z1, cham)
    for side in range(4):
        w0, w1 = half - taper * z0 - cham, half - taper * z1 - cham
        panel = Polygon([(-w0, z0), (w0, z0), (w1, z1), (-w1, z1)])
        carve_panel(m, panel, designs[side], lambda u, z, out, side=side: on_face(side, half, taper, u, z, out))
        i, j = side * 2 + 1, (side * 2 + 2) % 8                 # the cut corner after it
        m.f([m.v(lo[i]), m.v(lo[j]), m.v(hi[j]), m.v(hi[i])])
    m.f([m.v(p) for p in lo][::-1])
    m.f([m.v(p) for p in hi])
    if tip:
        # the pointed cap stands out a little over the shaft, as a course of its own
        h = half - taper * z1 + 0.14
        a, b = [m.v(p) for p in ring(z1, h, cham)], [m.v(p) for p in ring(z1 + 0.3, h, cham)]
        top = m.v(Vector((0, 0, z1 + tip)))
        m.f(a[::-1])
        for i in range(8):
            j = (i + 1) % 8
            m.f((a[i], a[j], b[j], b[i]))
            m.f((b[i], b[j], top))


def rule(w, z, t=0.05):
    return shapely.box(-w, z - t * 0.5, w, z + t * 0.5)


def writing(rr, w, z, s, pool):
    """A line of small signs, `s` tall, across -w..w."""
    n = max(int(2 * w / (s * 1.18)), 1)
    out = []
    for k in range(n):
        if not pool:
            pool += rr.sample(sorted(SIGNS), len(SIGNS))
        out.append(put(SIGNS[pool.pop()](), -w + 2 * w * (k + 0.5) / n, z, s * 0.5))
    return out


def join(signs):
    return unary_union([g[0] for g in signs]), unary_union([g[1] for g in signs if g[1] is not None])


def frame(half, taper, cham, z0, z1, inset, t):
    """A line round the face, following its edges."""
    w0, w1 = half - taper * z0 - cham - inset, half - taper * z1 - cham - inset
    p = Polygon([(-w0, z0), (w0, z0), (w1, z1), (-w1, z1)])
    return p.difference(p.buffer(-t, join_style='mitre'))


def stump_faces():
    """What still stands says: a border of dunes, two lines of writing, the emblem, and writing broken off with the top."""
    rr = random.Random(12)
    out = []
    for side in range(4):
        pool = []
        w = lambda z: 3.0 - 0.03 * z - 0.34 - 0.42
        signs = [(frame(3.0, 0.03, 0.34, 0.45, 10.2, 0.16, 0.09), None)]
        steps = [Polygon([(x - 0.24, 0.72), (x + 0.24, 0.72), (x + 0.24, 0.84), (x + 0.12, 0.84), (x + 0.12, 0.96), (x - 0.12, 0.96), (x - 0.12, 0.84), (x - 0.24, 0.84)])
                 for x in (-1.96 + 0.56 * k for k in range(8))]
        signs += [(unary_union(steps + [rule(w(1), z) for z in (1.14, 2.02, 2.9, 7.35, 8.4, 9.45)]), None)]
        signs += writing(rr, w(1.6), 1.58, 0.66, pool) + writing(rr, w(2.5), 2.46, 0.66, pool)
        signs.append(put(EMBLEMS[side](), 0, 5.1, 1.3))
        signs += writing(rr, w(7.9), 7.87, 0.8, pool) + writing(rr, w(8.9), 8.92, 0.8, pool)
        out.append(join(signs))
    return out


def length_faces(seed, z0, z1, middle, inset=0.12):
    """A fallen length: an emblem in the middle of each face, a line or two of writing either side of it."""
    rr = random.Random(seed)
    out = []
    order = rr.sample(range(4), 4)
    for side in range(4):
        pool = []
        w = 1.55 - 0.24 - 0.3
        signs = [(frame(1.55, 0.012, 0.24, z0, z1, 0.09, 0.06), None), put(EMBLEMS[order[side]](), 0, middle, 0.66)]
        for sd in (-1, 1):
            z = middle + sd * 1.2
            while z0 + 0.1 < z < z1 - 0.1:
                signs.append((rule(w, z), None))
                if z0 + 0.1 < z + sd * 0.7 < z1 - 0.1:
                    signs += writing(rr, w, z + sd * 0.37, 0.56, pool)
                z += sd * 0.74
        out.append(join(signs))
    return out


def obelisk(half, z0, z1, taper, cham, faces, planes, tip=0.0):
    """The stone, and (as a piece of its own) the opals set in it."""
    m = M()
    shaft(m, half, z0, z1, taper, cham, [f[0] for f in faces], tip)
    bmesh.ops.remove_doubles(m.bm, verts=m.bm.verts[:], dist=1e-4)
    g = M()
    for side in range(4):
        inlay_panel(g, faces[side][1], lambda u, z, out, side=side: on_face(side, half, taper, u, z, out))
    bmesh.ops.remove_doubles(g.bm, verts=g.bm.verts[:], dist=1e-4)
    for x in (m, g):
        for co, no in planes:
            bmesh.ops.bisect_plane(x.bm, geom=x.bm.verts[:] + x.bm.edges[:] + x.bm.faces[:], plane_co=co, plane_no=no, clear_outer=True)
    # the broken ends, from the plain stone (filling a cut across the carving leaves holes)
    plain = M()
    shaft(plain, half, z0, z1, taper, cham, [Polygon()] * 4)
    bmesh.ops.remove_doubles(plain.bm, verts=plain.bm.verts[:], dist=1e-4)
    bmesh.ops.recalc_face_normals(plain.bm, faces=plain.bm.faces)
    fracture(plain, planes, 0.0)
    for f in plain.bm.faces:
        if any(all(abs((v.co - co).dot(no)) < 1e-3 for v in f.verts) for co, no in planes):
            m.f([m.v(v.co) for v in f.verts])
    return m, g


def obelisk_stump():
    """What still stands: 6 m wide at the foot, about 9 m tall, broken off at a slant."""
    return obelisk(3.0, -0.3, 10.5, 0.03, 0.34, stump_faces(),
                   [(Vector((0, 0, 8.3)), Vector((0.42, 0.18, 0.89)).normalized()),
                    (Vector((-1.5, -1.2, 8.3)), Vector((-0.75, -0.35, 0.56)).normalized()),
                    (Vector((1.0, 2.35, 7.2)), Vector((0.25, 0.86, 0.45)).normalized())])


def lie(m, g):
    """Lay an upright piece down along X, its upper side at 0 (the origin is the middle of its top)."""
    for x in (m, g):
        for v in x.bm.verts:
            v.co = Vector((v.co.z, v.co.y, -v.co.x))
    top = max(v.co.z for v in m.bm.verts)
    for x in (m, g):
        for v in x.bm.verts:
            v.co.z -= top
    return m, g


def obelisk_length(seed):
    """A length of the shaft, 6 m long and 3 m thick, snapped at both ends and lying down."""
    rr = random.Random(seed)
    planes = []
    for e in (-1, 1):
        a = rr.uniform(0, math.tau)
        planes.append((Vector((0, 0, e * rr.uniform(2.75, 3.0))), Vector((math.cos(a) * 0.32, math.sin(a) * 0.32, e)).normalized()))
        b = a + rr.uniform(2.2, 4.0)
        planes.append((Vector((math.cos(b) * 0.9, math.sin(b) * 0.9, e * 2.7)), Vector((math.cos(b) * 0.8, math.sin(b) * 0.8, e * 0.7)).normalized()))
    return lie(*obelisk(1.55, -3.6, 3.6, 0.012, 0.24, length_faces(seed, -3.5, 3.5, 0.0), planes))


def obelisk_tip():
    """The top of it: a snapped length and the pointed cap."""
    return lie(*obelisk(1.55, -3.4, 1.0, 0.012, 0.24, length_faces(9, -3.3, 0.85, -0.55),
                        [(Vector((0, 0, -2.7)), Vector((0.3, 0.2, -1)).normalized()),
                         (Vector((-0.9, 0.5, -2.5)), Vector((-0.75, 0.3, -0.7)).normalized())], 3.4))


# ---------------- the dune bowl's hanging platforms ----------------

PLATE = 1.55                        # a platform's radius (HangingPlatform.RADIUS)

def hang_slab(broken=False):
    """A round slab with the sun cut into its top, 0.34 m thick: the top is at 0. broken: what's left of one."""
    m = M()
    rim = disc(0, 0, PLATE - 0.06, 20)
    sun = [disc(0, 0, 0.3, 16), ring(0, 0, 0.48, 0.035, 20), ring(0, 0, 1.2, 0.03, 28)]
    for k in range(16):
        ray = Polygon([(0.62, -0.07), (1.06, 0), (0.62, 0.07)]) if k % 2 == 0 else shapely.box(0.62, -0.028, 0.88, 0.028)
        sun.append(turned(ray, 22.5 * k))
    carve_panel(m, rim, unary_union(sun), lambda u, v, out: Vector((u, v, out)), 0.05)
    c = list(rim.exterior.coords)
    bot = [m.v(Vector((x * 0.93, y * 0.93, -0.34))) for x, y in c[:-1]]
    for k in range(20):
        a, b = c[k], c[k + 1]
        m.f([m.v(Vector((*a, 0))), m.v(Vector((*b, 0))), bot[(k + 1) % 20], bot[k]])
    m.f(bot[::-1])
    bmesh.ops.remove_doubles(m.bm, verts=m.bm.verts[:], dist=1e-4)
    if broken:
        fracture(m, [(Vector((0.1, 0.0, 0)), Vector((0.93, 0.3, 0.2)).normalized()), (Vector((0.0, 0.7, 0)), Vector((0.45, 0.88, -0.15)).normalized())], 0.0)
    return m


def hang_frame():
    """The iron that carries the slab: a riveted hoop, a cross under it, and four eyes the chains hold."""
    m = M()
    n = 20
    prof = [(PLATE - 0.05, -0.27), (PLATE + 0.03, -0.27), (PLATE + 0.03, -0.05), (PLATE - 0.05, -0.05)]
    rings = [[m.v(Vector((math.cos(math.tau * k / n) * r, math.sin(math.tau * k / n) * r, z))) for r, z in prof] for k in range(n)]
    for k in range(n):
        a, b = rings[k], rings[(k + 1) % n]
        for i in range(4):
            j = (i + 1) % 4
            m.f((a[i], b[i], b[j], a[j]))
        t = math.tau * (k + 0.5) / n
        if k % 5 != 2:
            m.box((math.cos(t) * (PLATE + 0.035), math.sin(t) * (PLATE + 0.035), -0.16), (0.02, 0.035, 0.035), rot=t)
    for k in range(4):
        t = math.tau * (k + 0.5) / 4
        d = Vector((math.cos(t), math.sin(t), 0))
        m.box(d * (PLATE + 0.07) + Vector((0, 0, -0.13)), (0.09, 0.13, 0.17), rot=t)
        chain_link(m, d * (PLATE + 0.1) + Vector((0, 0, 0.1)), 0.32, 0.22, 0.04, t, sides=4, pts=8)
    for k, t in enumerate((math.pi / 4, 3 * math.pi / 4)):
        m.box((0, 0, -0.39 - 0.03 * k), (PLATE, 0.09, 0.05), rot=t)
    return m


PIECES2 = {   # name: (build, chamfer edges sharper than this, or None)
    'obelisk_stump': (obelisk_stump, None), 'obelisk_length_a': (lambda: obelisk_length(3), None), 'obelisk_length_b': (lambda: obelisk_length(8), None),
    'obelisk_tip': (obelisk_tip, None),
    'hang_slab': (hang_slab, None), 'hang_slab_broken': (lambda: hang_slab(True), None), 'hang_frame': (hang_frame, None),
}
BEVEL = 0.03


def darken(o):
    """The cuts are darker than the face, or they can't be read across a room: sand and shadow sit in them."""
    tag = o.data.attributes.get('part')
    if tag is None:
        return
    for p in o.data.polygons:
        v = {CUT: 0.4, SIDE: 0.62}.get(tag.data[p.index].value)
        if v:
            for l in p.loop_indices:
                d = o.data.color_attributes['Col'].data[l]
                d.color = (d.color[0] * v, d.color[1] * v, d.color[2] * v, 1.0)
    o.data.attributes.remove(o.data.attributes['part'])


def export(o, name):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{name}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')


for name, (fn, ang) in PIECES2.items():
    if WANT and name not in WANT:
        continue
    R.seed(5)
    built = fn()
    stone, gems = built if isinstance(built, tuple) else (built, None)
    o, tris = stone.finish(name, ang)
    o.data.materials.append(mat)
    bake_ao([o])
    darken(o)
    export(o, name)
    print('PIECE', name, tris)
    if gems:                                                  # NAME_opal: its opals, in the same place
        g, tris = gems.finish(name + '_opal', None)
        export(g, name + '_opal')
        bpy.data.objects.remove(g)
        print('PIECE', name + '_opal', tris)
    if os.environ.get('SHOT'):
        cam = bpy.data.cameras.new('c'); co = bpy.data.objects.new('c', cam); bpy.context.collection.objects.link(co)
        lt = bpy.data.lights.new('l', 'SUN'); lt.energy = 3.5; lo = bpy.data.objects.new('l', lt); bpy.context.collection.objects.link(lo)
        lo.rotation_euler = (0.9, 0.2, 0.9)
        sc.world.color = (0.25, 0.25, 0.3)
        box = [o.matrix_world @ Vector(b) for b in o.bound_box]
        mid = sum(box, Vector()) / 8; size = max((b - mid).length for b in box)
        co.location = mid + Vector((0.9, -1.0, 0.45)).normalized() * size * 2.6
        co.rotation_euler = (mid - co.location).to_track_quat('-Z', 'Y').to_euler()
        cam.lens = 45; sc.camera = co
        sc.render.resolution_x = 640; sc.render.resolution_y = 480; sc.cycles.samples = 12
        sc.render.filepath = f'{OUTDIR}/{name}.png'
        bpy.ops.render.render(write_still=True)
        bpy.data.objects.remove(co); bpy.data.objects.remove(lo)
    bpy.data.objects.remove(o)
