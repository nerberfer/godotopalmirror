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
from shapely import affinity
from mathutils.bvhtree import BVHTree
import numpy as np
import broken_stone
from glyphs import SIGNS, EMBLEMS, put, disc, ring, turned, worn

RELIEF = 0.0
DEEP = 0.045                        # how far the signs are cut in: shallow, old work (Drayton: "more subtle")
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


# ---------------- the obelisk ----------------

def on_face(side, half, taper, u, z, out=0.0):
    """A point on one of the four faces: u across it (to the right as you face it), z up it, out of it."""
    p = Vector((half - taper * z + out, u, z))
    p.rotate(Matrix.Rotation(side * math.pi / 2, 3, 'Z'))
    return p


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


def stump_faces():
    """What still stands says: the emblem, a line of writing under it, and one broken off with the top; all well worn."""
    rr = random.Random(12)
    out = []
    for side in range(4):
        w, pool = 1.9, []
        signs = [put(EMBLEMS[side](), 0, 5.2, 0.92), rule(w, 3.52, 0.035), rule(w, 2.78, 0.035)]
        signs += writing(rr, w, 3.15, 0.5, pool) + writing(rr, w, 7.55, 0.5, pool)
        out.append(worn(unary_union(signs), rr, 0.12, 0.5))
    return out


def length_faces(seed, middle):
    """A fallen length: a small emblem on two of its faces, and a line of writing across it nearer one end."""
    rr = random.Random(seed)
    out = []
    order = rr.sample(range(4), 4)
    for side in range(4):
        w, pool = 1.0, []
        signs = [] if side % 2 else [put(EMBLEMS[order[side]](), 0, middle, 0.5)]
        z = middle + rr.choice((-1, 1)) * 1.45
        signs += writing(rr, w, z, 0.44, pool) + [rule(w, z - 0.32, 0.03), rule(w, z + 0.32, 0.03)]
        out.append(worn(unary_union(signs), rr, 0.12, 0.4))
    return out


def rock(name, lo, hi, step, tris, half, taper, breaks, seed, faces, tip=None, calm=None, shelf=None):
    """A piece of the shaft as weathered stone (broken_stone.py) of about `tris` triangles, the signs laid on what is
    left of its faces: where the stone has gone, they have too."""
    p = broken_stone.grid(lo, hi, step)
    d = broken_stone.shaft(p, half, taper, breaks, seed, tip=tip, calm=calm, shelf=shelf)
    for ax in range(3):                                     # closed where the grid ends
        for end in (0, -1):
            at = [slice(None)] * 3; at[ax] = end
            d[tuple(at)] = np.maximum(d[tuple(at)], step)
    points, quads = broken_stone.surface(d, p)
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in points], [], [tuple(int(i) for i in f) for f in quads])
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    for ob in bpy.context.selected_objects:
        ob.select_set(False)
    o.select_set(True)
    m = M()
    m.bm.from_mesh(me)
    loose(m.bm)
    bmesh.ops.triangulate(m.bm, faces=m.bm.faces[:])
    m.bm.to_mesh(me); m.bm.free()
    mod = o.modifiers.new('d', 'DECIMATE'); mod.ratio = min(1.0, tris / len(me.polygons))
    bpy.ops.object.modifier_apply(modifier='d')
    m = M()
    m.bm.from_mesh(o.data)
    bpy.data.objects.remove(o)
    tree = BVHTree.FromBMesh(m.bm)
    for side, signs in enumerate(faces):
        lay_signs(m, tree, signs, side, half, taper)
    return m


def loose(bm):
    """Drop the crumbs that hang in the air: keep the biggest piece."""
    left, best = set(bm.verts), []
    while left:
        todo, piece = [left.pop()], []
        while todo:
            v = todo.pop(); piece.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w in left:
                    left.discard(w); todo.append(w)
        if len(piece) > len(best):
            best = piece
    keep = set(best)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in keep], context='VERTS')


def lay_signs(m, tree, signs, side, half, taper):
    """The signs of one face, laid on the uneven stone a hair above it, darkest under their upper edges."""
    tag = m.bm.faces.layers.int.get('part') or m.bm.faces.layers.int.new('part')
    signs = signs.buffer(0)
    lip = signs.difference(affinity.translate(signs, 0.0, -0.022)).buffer(0)
    normal = on_face(side, half, taper, 0, 0, 1.0) - on_face(side, half, taper, 0, 0)
    cell = 0.16
    for part, kind in ((signs.difference(lip), CUT), (lip, SIDE)):
        x0, y0, x1, y1 = part.bounds
        for i in range(math.floor(x0 / cell), math.ceil(x1 / cell)):
            for j in range(math.floor(y0 / cell), math.ceil(y1 / cell)):
                for t in triangles(part.intersection(shapely.box(i * cell, j * cell, (i + 1) * cell, (j + 1) * cell))):
                    on = []
                    for u, z in t:
                        hit, no, _, far = tree.ray_cast(on_face(side, half, taper, u, z, 1.0), -normal)
                        if hit is None or not 0.86 < far < 1.13 or no.dot(normal) < 0.8:
                            break                           # flaked or broken off here
                        on.append((hit + normal * 0.012, far))
                    if len(on) < 3 or max(q[1] for q in on) - min(q[1] for q in on) > 0.05:
                        continue
                    f = m.f([m.v(q[0]) for q in on])
                    if f:
                        f[tag] = kind


def slant(co, no, rough=1.0):
    return (co, tuple(Vector(no).normalized()), rough)


SHELF = 6.2

def obelisk_stump():
    """What still stands: 6 m wide at the foot, broken off at a slant about 9.5 m up. The corner at (+x, -y) is gone
    from SHELF up, leaving a ledge big enough for the chest and you (RuinSandstone.SHELF_TOP), the rest standing over it."""
    return rock('s', (-3.3, -3.3, -0.3), (3.3, 3.3, 11.0), 0.075, 11500, 3.0, 0.03,
                [slant((0, 0, 8.7), (0.3, -0.12, 0.94), 1.3), slant((-1.9, -1.4, 8.3), (-0.55, -0.62, 0.56), 1.3),
                 slant((1.0, 2.45, 7.6), (0.35, 0.82, 0.45), 1.2)], 101, stump_faces(),
                shelf=(slant((0, 0, SHELF), (0, 0, 1), 0.4), slant((0.15, -0.15, SHELF), (0.68, -0.68, 0.27), 1.2)))


def lie(m):
    """Lay an upright piece down along X, its upper side at 0 (the origin is the middle of its top)."""
    for v in m.bm.verts:
        v.co = Vector((v.co.z, v.co.y, -v.co.x))
    top = max(v.co.z for v in m.bm.verts)
    for v in m.bm.verts:
        v.co.z -= top
    return m


def obelisk_length(seed):
    """A length of the shaft, 6 m long and 3 m thick, snapped at both ends and lying down."""
    rr = random.Random(seed)
    breaks = []
    for e in (-1, 1):
        a = rr.uniform(0, math.tau)
        breaks.append(slant((0, 0, e * rr.uniform(2.75, 3.0)), (math.cos(a) * 0.32, math.sin(a) * 0.32, e)))
        b = a + rr.uniform(2.2, 4.0)
        breaks.append(slant((math.cos(b) * 0.9, math.sin(b) * 0.9, e * 2.7), (math.cos(b) * 0.8, math.sin(b) * 0.8, e * 0.7)))
    return lie(rock('l', (-1.8, -1.8, -3.7), (1.8, 1.8, 3.7), 0.055, 5500, 1.55, 0.012, breaks, seed, length_faces(seed, 0.0), calm=2))


def obelisk_tip():
    """The top of it: a snapped length and its point."""
    return lie(rock('t', (-1.8, -1.8, -3.5), (1.8, 1.8, 4.6), 0.055, 5500, 1.55, 0.012,
                    [slant((0, 0, -2.7), (0.3, 0.2, -1)), slant((-0.9, 0.5, -2.5), (-0.75, 0.3, -0.7)), slant((0, 0, 4.05), (0.2, 0.3, 1), 0.6)],
                    57, length_faces(9, -0.55), tip=(1.0, 3.4), calm=2))


# ---------------- the dune bowl's hanging platforms ----------------

PLATE = 1.55                        # a platform's radius (HangingPlatform.RADIUS)

def hang_slab():
    """A round slab with the sun cut into its top, 0.34 m thick: the top is at 0."""
    m = M()
    rim = disc(0, 0, PLATE - 0.06, 20)
    sun = [disc(0, 0, 0.3, 16), ring(0, 0, 0.48, 0.035, 20), ring(0, 0, 1.2, 0.03, 28)]
    for k in range(16):
        ray = Polygon([(0.62, -0.07), (1.06, 0), (0.62, 0.07)]) if k % 2 == 0 else shapely.box(0.62, -0.028, 0.88, 0.028)
        sun.append(turned(ray, 22.5 * k))
    carve_panel(m, rim, unary_union(sun), lambda u, v, out: Vector((u, v, out)))
    c = list(rim.exterior.coords)
    bot = [m.v(Vector((x * 0.93, y * 0.93, -0.34))) for x, y in c[:-1]]
    for k in range(20):
        a, b = c[k], c[k + 1]
        m.f([m.v(Vector((*a, 0))), m.v(Vector((*b, 0))), bot[(k + 1) % 20], bot[k]])
    m.f(bot[::-1])
    bmesh.ops.remove_doubles(m.bm, verts=m.bm.verts[:], dist=1e-4)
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
    'hang_slab': (hang_slab, None), 'hang_frame': (hang_frame, None),
}
BEVEL = 0.03


def darken(o):
    """The cuts are a little darker than the face: sand and shadow sit in them."""
    tag = o.data.attributes.get('part')
    if tag is None:
        return
    for p in o.data.polygons:
        v = {CUT: 0.68, SIDE: 0.6}.get(tag.data[p.index].value)
        if v:
            for l in p.loop_indices:                          # (set, not multiplied: a narrow cut's own shading is far darker)
                o.data.color_attributes['Col'].data[l].color = (v, v, v, 1.0)
    o.data.attributes.remove(o.data.attributes['part'])


def export(o, name):
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{name}.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')


for name, (fn, ang) in PIECES2.items():
    if WANT and name not in WANT:
        continue
    R.seed(5)
    o, tris = fn().finish(name, ang)
    o.data.materials.append(mat)
    bake_ao([o])
    darken(o)
    export(o, name)
    print('PIECE', name, tris)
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


# ---------------- signs for the walls ----------------

def rune_mesh(name, g):
    """A sign a metre tall as a flat mesh facing -Y (+Z in game), laid on any flat stone in that stone's own texture:
    a shade darker than the wall, darkest under its upper edges, as a shallow cut is."""
    g = g.buffer(0)
    lip = g.difference(affinity.translate(g, 0.0, -0.022)).buffer(0)
    me = bpy.data.meshes.new(name)
    verts, faces, shade = [], [], []
    for part, v in ((g.difference(lip), 0.7), (lip, 0.5)):
        for t in triangles(part):
            if (t[1][0] - t[0][0]) * (t[2][1] - t[0][1]) - (t[1][1] - t[0][1]) * (t[2][0] - t[0][0]) < 0:
                t = t[::-1]
            faces.append(tuple(range(len(verts), len(verts) + 3)))
            verts += [(x, 0.0, y) for x, y in t]
            shade += [v] * 3
    me.from_pydata(verts, [], faces)
    col = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
    for k, v in enumerate(shade):
        col.data[k].color = (v, v, v, 1.0)
    me.color_attributes.active_color_name = 'Col'
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    return o


if not WANT or 'runes' in WANT:
    signs = [rune_mesh('rune_' + k, put(fn(), 0, 0, 0.5)) for k, fn in SIGNS.items()]
    signs += [rune_mesh('emblem_' + fn.__name__[2:], put(fn(), 0, 0, 0.33)) for fn in EMBLEMS]
    bpy.ops.object.select_all(action='DESELECT')
    for o in signs:
        o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/runes.glb', use_selection=True, export_format='GLB', export_vertex_color='ACTIVE')
    print('PIECE runes', sum(len(o.data.polygons) for o in signs))
