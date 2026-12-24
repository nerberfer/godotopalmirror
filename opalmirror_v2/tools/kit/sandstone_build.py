# Set pieces for Sandstone's own rooms (scripts/World/Ruin/ruin_sandstone.gd): the hanging platforms, and the
# signs in glyphs.py as flat meshes for walls (no room has them for now: RuinSandstone.SIGN_ROOMS).
# Blender Z-up, sizes in metres. Stone is mapped by world position in game; crevice shading is in the vertex colours.
# Needs bpy and shapely 2.1 or later.   ONLY=hang_slab,... python3 sandstone_build.py -- <outdir>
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
from glyphs import SIGNS, EMBLEMS, put, disc, ring, turned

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
    """The iron that carries the slab: a riveted hoop, a cross under it, and three eyes the chains hold."""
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
    for k in range(3):                     # three chains (Drayton, Dec 23 2026); hanging_platform's chains match
        t = math.tau * (k + 0.5) / 3
        d = Vector((math.cos(t), math.sin(t), 0))
        m.box(d * (PLATE + 0.07) + Vector((0, 0, -0.13)), (0.09, 0.13, 0.17), rot=t)
        chain_link(m, d * (PLATE + 0.1) + Vector((0, 0, 0.1)), 0.32, 0.22, 0.04, t, sides=4, pts=8)
    for k, t in enumerate((math.pi / 4, 3 * math.pi / 4)):
        m.box((0, 0, -0.39 - 0.03 * k), (PLATE, 0.09, 0.05), rot=t)
    return m


PIECES2 = {   # name: (build, chamfer edges sharper than this, or None)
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
