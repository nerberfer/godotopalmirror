# Builds the modular hatchet (head + ash haft + tassel) in Blender and exports glTF.
# Blender is Z-up: Z runs along the haft (towards the head), X towards the blade edge,
# Y is thickness. glTF export converts to Godot's Y-up.
import bpy, bmesh, json, math, sys
from mathutils import Vector
P = json.load(open('parts.json'))
S, AX, SOCK = P['scale'], P['axis'], P['socket']
OUT = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else '.'

def to3(px, py, y=0.0):
    return Vector(((py - AX) * S, y, (px - SOCK) * S))

def material(name, tex, crop, alpha=False, metal=0.0, rough=0.8):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; bsdf = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(f'//{tex}' if False else bpy.path.abspath(tex))
    t.interpolation = 'Closest'
    nt.links.new(t.outputs['Color'], bsdf.inputs['Base Color'])
    if alpha:
        nt.links.new(t.outputs['Alpha'], bsdf.inputs['Alpha'])
        m.blend_method = 'CLIP' if hasattr(m, 'blend_method') else None
        m.surface_render_method = 'DITHERED'
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Roughness'].default_value = rough
    m['crop'] = crop
    return m

def planar_uv(bm, crop):
    x0, y0, x1, y1 = crop
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            px = co.z / S + SOCK; py = co.x / S + AX
            l[uv].uv = ((px - x0) / (x1 - x0), 1.0 - (py - y0) / (y1 - y0))


def fold_uv(bm, crop, center):
    # Side walls: instead of stretching the edge pixel across the wall, fold the
    # texture over the edge so the back corner of the wall reads pixels from just
    # inside the outline (as if the painted surface wrapped round the thickness).
    x0, y0, x1, y1 = crop
    uv = bm.loops.layers.uv.verify()
    cx, cy = center
    for f in bm.faces:
        if abs(f.normal.y) > 0.6: continue
        for l in f.loops:
            co = l.vert.co
            if co.y >= 0: continue
            px = co.z / S + SOCK; py = co.x / S + AX
            dx, dy = cx - px, cy - py; d = max((dx * dx + dy * dy) ** 0.5, 1e-6)
            k = max(abs(co.y) * 2 / S, 8.0)
            px += dx / d * k; py += dy / d * k
            l[uv].uv = ((px - x0) / (x1 - x0), 1.0 - (py - y0) / (y1 - y0))

def lathe_uv(bm, crop):
    # Round parts: spread the painted side evenly round the circumference
    # (by angle) rather than projecting flat, which smears the top and bottom.
    x0, y0, x1, y1 = crop
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            r = (co.x * co.x + co.y * co.y) ** 0.5
            th = math.atan2(abs(co.y), co.x)
            px = co.z / S + SOCK; py = AX + r / S * (1 - 2 * th / math.pi)
            l[uv].uv = ((px - x0) / (x1 - x0), 1.0 - (py - y0) / (y1 - y0))

def obj(name, bm, mat, parent=None, smooth=False):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    me.materials.append(mat)
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    if smooth:
        for p in me.polygons: p.use_smooth = True
        o.modifiers.new('sm', 'SMOOTH_BY_ANGLE') if False else None
    o.parent = parent
    return o

def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None); e.empty_display_size = 0.02
    e.location = loc; e.parent = parent; bpy.context.collection.objects.link(e)
    return e

def lathe(bm, prof, sides=8, rot=math.pi / 8):
    rings = []
    for px, rr in prof:
        if rr <= 0:
            rings.append([bm.verts.new(to3(px, AX))]); continue
        ring = []
        for i in range(sides):
            a = rot + 2 * math.pi * i / sides
            ring.append(bm.verts.new(Vector((math.cos(a) * rr * S, math.sin(a) * rr * S, (px - SOCK) * S))))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 or len(b) == 1:
            c, ring = (a[0], b) if len(a) == 1 else (b[0], a)
            for i in range(sides):
                bm.faces.new((c, ring[i], ring[(i + 1) % sides]))
            continue
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)

bpy.ops.wm.read_factory_settings(use_empty=True)
import numpy as np
E, Ep = P['edge'], P['edge_in']
T0, T1, T2 = 0.030, 0.009, 0.002   # blade thickness: cheek, bevel line, edge

# ---------------- head ----------------
head_mat = material('hatchet_head', 'tex_head.png', P['head_crop'], metal=0.15, rough=0.75)
head = empty('hatchet_head', (0, 0, 0))
# blade: flat 2D layout, cut into rows, then given a tapering thickness
bm = bmesh.new()
main = [bm.verts.new(to3(*p)) for p in P['blade_main']]
bm.faces.new(main)
for yc in (620, 680, 760):
    geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=to3(0, yc), plane_no=Vector((1, 0, 0)))
bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method='BEAUTY', ngon_method='BEAUTY')
key = lambda v: (round(v.co.x, 6), round(v.co.z, 6))
vmap = {key(v): v for v in bm.verts}
inner = [vmap[key(bm_v)] if False else vmap[(round(to3(*p).x, 6), round(to3(*p).z, 6))] for p in Ep for bm_v in [None]]
outer = [bm.verts.new(to3(*p)) for p in E]
for i in range(len(E) - 1):
    bm.faces.new((outer[i], outer[i + 1], inner[i + 1], inner[i]))
bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-6)
edge_keys = {(round(to3(*p).x, 6), round(to3(*p).z, 6)) for p in E}
in_keys = {(round(to3(*p).x, 6), round(to3(*p).z, 6)) for p in Ep}
ex = np.array([p[0] for p in Ep], float); ey = np.array([p[1] for p in Ep], float)
def thick(v):
    k = key(v)
    if k in edge_keys: return T2
    if k in in_keys: return T1
    px = v.co.z / S + SOCK; py = v.co.x / S + AX
    lim = np.interp(px, ex, ey)
    f = min(max((py - 560) / (lim - 560), 0), 1)
    return T0 + (T1 - T0) * f ** 0.8
th = {v: thick(v) for v in bm.verts}
ret = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
newv = [g for g in ret['geom'] if isinstance(g, bmesh.types.BMVert)]
front = set(newv)
for v in bm.verts:
    if v in front: continue
    v.co.y = -th[v] / 2
src = {}
for v in newv:
    k = key(v)
    t = next(th[o] for o in th if key(o) == k)
    v.co.y = t / 2
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bmesh.ops.triangulate(bm, faces=bm.faces[:])
planar_uv(bm, P['head_crop']); fold_uv(bm, P['head_crop'], (1300, 700))
obj('blade', bm, head_mat, head)
# eye block (bevelled box)
x0, x1, y0, y1 = P['eye']; ew = 0.046
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
for v in bm.verts:
    v.co = Vector((((y0 if v.co.x < 0 else y1) - AX) * S, ew / 2 * (1 if v.co.y > 0 else -1), ((x0 if v.co.z < 0 else x1) - SOCK) * S))
bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.004, segments=1, affect='EDGES')
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
planar_uv(bm, P['head_crop']); fold_uv(bm, P['head_crop'], (1337, 487))
obj('eye', bm, head_mat, head)
for nm in ('collar', 'poll'):
    bm = bmesh.new(); lathe(bm, P[nm]); lathe_uv(bm, P['head_crop'])
    obj(nm, bm, head_mat, head, smooth=True)
empty('gem_socket', to3(1337, 487, ew / 2 + 0.002), head)
# ends of the cutting edge, for the swing trail
empty('blade_a', to3(*P['edge'][0]), head)
empty('blade_b', to3(*P['edge'][-1]), head)

# ---------------- haft (ash) ----------------
haft_mat = material('haft_wood', 'tex_haft.png', P['haft_crop'], rough=0.9)
haft = empty('haft_wood', (0, 0, 0))
bm = bmesh.new(); lathe(bm, P['haft']); lathe_uv(bm, P['haft_crop'])
obj('shaft', bm, haft_mat, haft, smooth=True)
empty('head_socket', (0, 0, 0), haft)
empty('grip', to3(P['grip'], AX), haft)
TASSEL = False  # ribbon removed for now; set True to bring it back
if TASSEL:
    # tassel: a 3-segment ribbon hanging from the butt, its own node so it can sway
    tas_mat = material('tassel', 'tex_tassel.png', P['tassel_crop'], alpha=True, rough=1.0)
    pts = P['tassel']; anchor = to3(*pts[0])
    tas = empty('tassel', anchor, haft); tas.rotation_euler = (0, math.radians(64), 0)  # hang down the haft
    bm = bmesh.new(); w = P['tassel_w'] / 2
    rows = []
    for i, (px, py) in enumerate(pts):
        a, b = Vector(pts[max(i - 1, 0)]), Vector(pts[min(i + 1, len(pts) - 1)])
        d = (b - a).normalized(); n = Vector((-d.y, d.x)) * w * (1 - 0.3 * i / (len(pts) - 1))
        rows.append([bm.verts.new(to3(px - n.x, py - n.y) - anchor), bm.verts.new(to3(px + n.x, py + n.y) - anchor)])
    for a, b in zip(rows, rows[1:]):
        bm.faces.new((a[0], a[1], b[1], b[0]))
    for v in bm.verts: v.co += anchor
    planar_uv(bm, P['tassel_crop'])
    for v in bm.verts: v.co -= anchor
    o = obj('ribbon', bm, tas_mat, tas)
    o.data.materials[0].use_backface_culling = False

def export(root, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in [root] + list(root.children_recursive): o.select_set(True)
    loc = root.location.copy(); root.location = (0, 0, 0)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB', export_extras=True)
    root.location = loc
export(head, f'{OUT}/head_hatchet.glb')
export(haft, f'{OUT}/haft_wood.glb')
bpy.ops.wm.save_as_mainfile(filepath=bpy.path.abspath(f'{OUT}/hatchet_parts.blend'))
print('BUILT')
