# Builds the war pick, maul, sickle and spear heads, plus the long (maul pole) and sickle-grip
# shafts, from the levelled reference art (<img>_rot.png) and the outlines in heads.json.
# Same conventions as the hatchet (../build.py): Blender Z runs along the haft towards the
# head, X is "down" in the levelled art, Y is thickness. Each head's origin is where it meets
# the haft; each haft's origin is its head_socket at the top, with a grip marker.
#   python3 heads_build.py -- <outdir> [names...]
import bpy, bmesh, json, math, sys
import numpy as np, cv2
from PIL import Image, ImageDraw
from mathutils import Vector, Matrix

ARGS = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else ['out']
OUT = ARGS[0]
J = json.load(open('heads.json'))
ONLY = ARGS[1:] or list(J.keys())


class Part:
    def __init__(self, name, d):
        self.name, self.d = name, d
        self.S, self.AX, self.SO = d['scale'], d['axis'], d['socket']
        self.crop = d['crop']

    def to3(self, px, py, y=0.0):
        return Vector(((py - self.AX) * self.S, y, (px - self.SO) * self.S))

    def px(self, co):
        return co.z / self.S + self.SO, co.x / self.S + self.AX

    def uv_of(self, px, py):
        x0, y0, x1, y1 = self.crop
        return ((px - x0) / (x1 - x0), 1.0 - (py - y0) / (y1 - y0))


# ---------------- textures ----------------
def texture(p, keep_draw, use_dark=False):
    img = np.asarray(Image.open(f"{p.d['img']}_rot.png").convert('RGB')).copy()
    H, W = img.shape[:2]
    keep = Image.new('L', (W, H), 0)
    keep_draw(ImageDraw.Draw(keep))
    keep = np.asarray(keep) > 0
    if use_dark:
        keep |= img.astype(float).mean(2) < 120
    keep = cv2.erode(keep.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
    x0, y0, x1, y1 = p.crop
    pad = 40
    sub = img[y0 - pad:y1 + pad, x0 - pad:x1 + pad]
    k = keep[y0 - pad:y1 + pad, x0 - pad:x1 + pad]
    sub = cv2.inpaint(sub, (~k).astype(np.uint8) * 255, 6, cv2.INPAINT_TELEA)[pad:-pad, pad:-pad]
    f = p.d.get('crunch', 2)
    t = Image.fromarray(sub).resize((max((x1 - x0) // f, 8), max((y1 - y0) // f, 8)), Image.BOX)
    if 'crunch' in p.d:          # smooth render -> chunky pixel art, to sit with the others
        t = t.quantize(48, dither=Image.Dither.NONE).convert('RGB')
    path = bpy.path.abspath(f'//tex_{p.name}.png') if bpy.data.filepath else f'tex_{p.name}.png'
    t.save(f'tex_{p.name}.png')
    return f'tex_{p.name}.png'


def lathe_keep(p, prof):
    def f(d):
        for (a, ra), (b, rb) in zip(prof, prof[1:]):
            for x in range(int(a), int(b) + 1):
                r = ra + (rb - ra) * ((x - a) / max(b - a, 1))
                d.line([(x, p.AX - r), (x, p.AX + r)], fill=255)
    return f


# ---------------- blender helpers ----------------
def material(name, tex, metal, rough):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; bsdf = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(bpy.path.abspath(tex) if bpy.data.filepath else __import__('os').path.abspath(tex))
    t.interpolation = 'Closest'
    nt.links.new(t.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Metallic'].default_value = metal
    bsdf.inputs['Roughness'].default_value = rough
    return m


def planar_uv(p, bm):
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            l[uv].uv = p.uv_of(*p.px(l.vert.co))


def fold_uv(p, bm, center):
    # side walls read pixels from just inside the outline, so they don't streak
    uv = bm.loops.layers.uv.verify()
    cx, cy = center
    for f in bm.faces:
        if abs(f.normal.y) > 0.6: continue
        for l in f.loops:
            co = l.vert.co
            if co.y >= 0: continue
            px, py = p.px(co)
            dx, dy = cx - px, cy - py; d = max(math.hypot(dx, dy), 1e-6)
            k = max(abs(co.y) * 2 / p.S, 6.0)
            l[uv].uv = p.uv_of(px + dx / d * k, py + dy / d * k)


def lathe_uv(p, bm):
    # uv_r: sample no wider than the painted shaft, so added detail reuses its wood
    rmax = p.d.get('uv_r', 1e9)
    uv = bm.loops.layers.uv.verify()
    for f in bm.faces:
        for l in f.loops:
            co = l.vert.co
            r = min(math.hypot(co.x, co.y) / p.S, rmax); th = math.atan2(abs(co.y), co.x)
            px = co.z / p.S + p.SO; py = p.AX + r * (1 - 2 * th / math.pi)
            l[uv].uv = p.uv_of(px, py)


def mesh_obj(name, bm, mat, parent, smooth=False):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    me.materials.append(mat)
    if smooth:
        for poly in me.polygons: poly.use_smooth = True
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.parent = parent
    return o


def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None); e.empty_display_size = 0.02
    e.location = loc; e.parent = parent; bpy.context.collection.objects.link(e)
    return e


def lathe(p, bm, prof, sides=8, rot=math.pi / 8):
    rings = []
    for px, rr in prof:
        if rr <= 0:
            rings.append([bm.verts.new(p.to3(px, p.AX))]); continue
        rings.append([bm.verts.new(Vector((math.cos(rot + 2 * math.pi * i / sides) * rr * p.S,
                                            math.sin(rot + 2 * math.pi * i / sides) * rr * p.S, (px - p.SO) * p.S)))
                      for i in range(sides)])
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1: continue
        if len(a) == 1 or len(b) == 1:
            c, ring = (a[0], b) if len(a) == 1 else (b[0], a)
            for i in range(sides): bm.faces.new((c, ring[i], ring[(i + 1) % sides]))
            continue
        for i in range(sides):
            j = (i + 1) % sides; bm.faces.new((a[i], a[j], b[j], b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)


def slab(p, poly, thick, cuts_z=(), cuts_x=(), center=None):
    """Flat outline given a thickness that varies per vertex: thick(px, py) -> metres."""
    bm = bmesh.new()
    bm.faces.new([bm.verts.new(p.to3(*q)) for q in poly])
    for xc in cuts_z:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=p.to3(xc, p.AX), plane_no=Vector((0, 0, 1)))
    for yc in cuts_x:
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=p.to3(p.SO, yc), plane_no=Vector((1, 0, 0)))
    bmesh.ops.triangulate(bm, faces=bm.faces[:], quad_method='BEAUTY', ngon_method='BEAUTY')
    th = {v: thick(*p.px(v.co)) for v in bm.verts}
    ret = bmesh.ops.extrude_face_region(bm, geom=bm.faces[:])
    newv = [g for g in ret['geom'] if isinstance(g, bmesh.types.BMVert)]
    key = lambda v: (round(v.co.x, 7), round(v.co.z, 7))
    tk = {key(v): t for v, t in th.items()}
    for v in bm.verts:
        v.co.y = tk[key(v)] / 2 if v in set(newv) else -tk[key(v)] / 2
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    planar_uv(p, bm)
    fold_uv(p, bm, center or (p.SO + 100, p.AX))
    return bm


def cone(p, bm, base, tip, r, sides=4, rot=math.pi / 4):
    """A low-poly spike from base to tip (Blender coords)."""
    axis = (tip - base).normalized()
    ref = Vector((0, 1, 0)) if abs(axis.y) < 0.9 else Vector((1, 0, 0))
    u = axis.cross(ref).normalized(); w = axis.cross(u)
    ring = [bm.verts.new(base + (u * math.cos(rot + 2 * math.pi * i / sides) + w * math.sin(rot + 2 * math.pi * i / sides)) * r) for i in range(sides)]
    t = bm.verts.new(tip)
    for i in range(sides): bm.faces.new((ring[i], ring[(i + 1) % sides], t))
    bm.faces.new(ring[::-1])


def interp(pl, x):
    return float(np.interp(x, [a for a, b in pl], [b for a, b in pl]))


# ---------------- the parts ----------------
def build_spear(p, root):
    d = p.d
    tex = texture(p, lambda dr: (dr.polygon([tuple(q) for q in d['slab']], fill=255), lathe_keep(p, d['lathe'])(dr)))
    mat = material('spear_head', tex, 0.15, 0.7)
    tip = d['slab'][6][0]
    def thick(px, py):
        k = min(max((tip - px) / 140.0, 0.12), 1.0)
        return 0.0025 + 0.011 * max(1 - abs(py - p.AX) / 55.0, 0) * k
    mesh_obj('blade', slab(p, d['slab'], thick, cuts_z=(1300, 1400, 1500, 1580), cuts_x=(p.AX,), center=(1450, p.AX)), mat, root)
    bm = bmesh.new(); lathe(p, bm, d['lathe']); lathe_uv(p, bm); mesh_obj('socket', bm, mat, root, True)


def build_sickle(p, root):
    d = p.d
    poly = d['spine'] + d['edge'][::-1][1:-1]
    tex = texture(p, lambda dr: dr.polygon([tuple(q) for q in poly], fill=255))
    mat = material('sickle_head', tex, 0.15, 0.7)
    tipx = d['spine'][-1][0]
    def thick(px, py):
        s, e = interp(d['spine'], px), interp(d['edge'], px)
        f = min(max((py - s) / max(e - s, 1), 0), 1)
        k = min(max((tipx - px) / 160.0, 0.15), 1.0)
        return 0.0018 + 0.010 * (1 - f) ** 1.2 * k
    mesh_obj('blade', slab(p, poly, thick, cuts_z=range(700, 1480, 80), center=(900, 610)), mat, root)


def build_maul(p, root):
    d = p.d
    x0, x1, y0, y1 = d['block']
    tex = texture(p, lambda dr: (dr.rectangle([x0, y0, x1, y1], fill=255), lathe_keep(p, d['lathe'])(dr)), use_dark=True)
    mat = material('maul_head', tex, 0.15, 0.75)
    half = (y1 - y0) / 2 * p.S * 0.92                  # square block: as deep as it is tall
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = Vector((((y0 if v.co.x < 0 else y1) - p.AX) * p.S, half * (1 if v.co.y > 0 else -1), ((x0 if v.co.z < 0 else x1) - p.SO) * p.S))
    bmesh.ops.bevel(bm, geom=bm.edges[:], offset=0.008, segments=1, affect='EDGES')
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    planar_uv(p, bm); fold_uv(p, bm, ((x0 + x1) / 2, p.AX))
    mesh_obj('block', bm, mat, root)
    # spikes round all four long faces, corner spikes at the front, and the long tip spike
    bm = bmesh.new()
    zs = [(x0 + (x1 - x0) * f - p.SO) * p.S for f in (0.2, 0.5, 0.8)]
    hx, hy = (y1 - y0) / 2 * p.S, half
    cx = ((y0 + y1) / 2 - p.AX) * p.S
    L, R = 42 * p.S, 9 * p.S
    for z in zs:
        for n in (Vector((1, 0, 0)), Vector((-1, 0, 0))):
            b = Vector((cx, 0, z)) + n * hx; cone(p, bm, b, b + n * L, R)
    zf = (x1 - p.SO) * p.S
    for sx in (1, -1):
        for sy in (1, -1):
            b = Vector((cx + sx * hx * 0.85, sy * hy * 0.85, zf - 0.01))
            cone(p, bm, b, b + Vector((sx, sy, 1.2)).normalized() * L * 1.1, R)
    tipx = d['blade'][1][0]
    cone(p, bm, Vector((cx, 0, zf - 0.005)), Vector((cx, 0, (tipx - p.SO) * p.S)), 20 * p.S, sides=6)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    planar_uv(p, bm); fold_uv(p, bm, ((x0 + x1) / 2, p.AX))
    mesh_obj('spikes', bm, mat, root)
    bm = bmesh.new(); lathe(p, bm, d['lathe']); lathe_uv(p, bm); mesh_obj('socket', bm, mat, root, True)


def build_pick(p, root):
    d = p.d
    sx0, sx1, sr = d['spike']
    tex = texture(p, lambda dr: (dr.polygon([tuple(q) for q in d['slab']], fill=255), lathe_keep(p, d['lathe'])(dr),
                                 dr.polygon([(sx0, p.AX - sr), (sx1, p.AX), (sx0, p.AX + sr)], fill=255)))
    mat = material('pick_head', tex, 0.15, 0.7)
    cx, cy = d['center']
    def thick(px, py):
        f = min(math.hypot(px - cx, py - cy) / 380.0, 1.0)
        return 0.026 + (0.006 - 0.026) * f ** 0.8
    mesh_obj('prongs', slab(p, d['slab'], thick, cuts_z=(1380, 1430), cuts_x=(560, 640, 740, 860, 980), center=(cx, cy)), mat, root)
    bm = bmesh.new(); lathe(p, bm, d['lathe']); lathe(p, bm, [[sx0, sr], [sx1, 0]], sides=4, rot=0)
    lathe_uv(p, bm); mesh_obj('socket', bm, mat, root, True)


def build_haft(p, root):
    d = p.d
    tex = texture(p, lathe_keep(p, d['lathe']))
    mat = material(p.name, tex, 0.0, 0.9)
    bm = bmesh.new(); lathe(p, bm, d['lathe']); lathe_uv(p, bm); mesh_obj('shaft', bm, mat, root, True)
    empty('head_socket', (0, 0, 0), root)
    empty('grip', p.to3(d['grip'], p.AX), root)


BUILD = {'spear': build_spear, 'sickle': build_sickle, 'maul': build_maul, 'pick': build_pick,
         'haft_long': build_haft, 'haft_sickle': build_haft}

bpy.ops.wm.read_factory_settings(use_empty=True)
roots = {}
for name in ONLY:
    p = Part(name, J[name])
    root = empty(name if name.startswith('haft') else f'{name}_head', (0, 0, 0))
    BUILD[name](p, root)
    if not name.startswith('haft'):
        a, b = J[name]['blade']
        empty('blade_a', p.to3(*a), root); empty('blade_b', p.to3(*b), root)
        gx, gy, gz = J[name]['gem']
        empty('gem_socket', p.to3(gx, gy, gz), root)
    roots[name] = root

def export(root, path):
    bpy.ops.object.select_all(action='DESELECT')
    for o in [root] + list(root.children_recursive): o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format='GLB')

for name, root in roots.items():
    export(root, f"{OUT}/{name if name.startswith('haft') else 'head_' + name}.glb")
bpy.ops.wm.save_as_mainfile(filepath=__import__('os').path.abspath(f'{OUT}/heads.blend'))
print('BUILT', list(roots))
