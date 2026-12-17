# Iron and crystal shafts for the short (hatchet, war pick) and long (maul, spear) pools.
# Designed rather than traced: a turned core plus added pieces (bands, studs, spikes,
# shards), each material its own mesh so every part stays a single surface in Godot.
# Same conventions as the wood shafts: origin = head_socket at the top, shaft runs down -Z,
# grip marker where the hand holds it. Keep the top no wider than the smallest head socket.
#   python3 haft_build.py -- <outdir>
import bpy, bmesh, math, sys, os
import numpy as np
from PIL import Image
from mathutils import Vector

OUT = sys.argv[sys.argv.index('--') + 1] if '--' in sys.argv else 'out'
# length (top to butt), grip depth, core radius - matched to haft_wood / haft_long
POOLS = {'short': (0.50, 0.36, 0.0148), 'long': (0.88, 0.45, 0.0178)}
rng = np.random.default_rng(7)


# ---------------- pixel textures ----------------
def tex(name, fn, n=32):
    path = os.path.abspath(f'tex_{name}.png')
    Image.fromarray(fn(n).astype(np.uint8)).save(path)
    return path

def iron(n):
    base = rng.normal(0, 1, (n, n)); img = np.zeros((n, n, 3))
    v = 52 + 10 * base
    img[..., 0], img[..., 1], img[..., 2] = v * 1.0, v * 0.98, v * 1.05
    rust = rng.random((n, n)) > 0.93
    img[rust] = [92, 48, 30]
    img[::8, :] *= 1.35                                  # hammered seams catch the light
    return np.clip(img, 0, 255)

def leather(n):
    y, x = np.mgrid[0:n, 0:n]
    wrap = ((x + y * 2) % 8 < 2)                        # spiral wrap lines
    img = np.zeros((n, n, 3)); img[...] = [58, 34, 24]
    img[wrap] = [30, 18, 14]
    img += rng.normal(0, 5, (n, n, 1))
    return np.clip(img, 0, 255)

def crystal(n):
    y, x = np.mgrid[0:n, 0:n]
    t = (y / n)
    img = np.zeros((n, n, 3))
    img[..., 0] = 60 + 50 * t; img[..., 1] = 110 - 40 * t; img[..., 2] = 165 - 15 * t
    streak = ((x * 3 + y) % 11 == 0)
    img[streak] = [150, 215, 240]
    img[rng.random((n, n)) > 0.93] = [70, 40, 120]
    return np.clip(img, 0, 255)


def material(name, path, metal, rough, emit=None):
    m = bpy.data.materials.new(name); m.use_nodes = True
    nt = m.node_tree; b = nt.nodes['Principled BSDF']
    t = nt.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(path); t.interpolation = 'Closest'
    nt.links.new(t.outputs['Color'], b.inputs['Base Color'])
    b.inputs['Metallic'].default_value = metal; b.inputs['Roughness'].default_value = rough
    if emit:
        nt.links.new(t.outputs['Color'], b.inputs['Emission Color'])
        b.inputs['Emission Strength'].default_value = emit
    return m


# ---------------- geometry ----------------
class Mesh:
    """Collects geometry for one material, with cylindrical UVs (tiles every 5 cm)."""
    def __init__(self):
        self.bm = bmesh.new()

    def lathe(self, prof, sides=8, rot=math.pi / 8):
        bm = self.bm; rings = []
        for z, r in prof:
            if r <= 0:
                rings.append([bm.verts.new((0, 0, z))]); continue
            rings.append([bm.verts.new((math.cos(rot + 2 * math.pi * i / sides) * r, math.sin(rot + 2 * math.pi * i / sides) * r, z)) for i in range(sides)])
        for a, b in zip(rings, rings[1:]):
            if len(a) == 1 and len(b) == 1: continue
            if len(a) == 1 or len(b) == 1:
                c, ring = (a[0], b) if len(a) == 1 else (b[0], a)
                for i in range(sides): bm.faces.new((c, ring[i], ring[(i + 1) % sides]))
                continue
            for i in range(sides):
                j = (i + 1) % sides; bm.faces.new((a[i], a[j], b[j], b[i]))
        if len(rings[0]) > 1: bm.faces.new(rings[0])
        if len(rings[-1]) > 1: bm.faces.new(rings[-1][::-1])

    def spike(self, base, tip, r, sides=4, rot=math.pi / 4):
        bm = self.bm
        axis = (tip - base).normalized()
        ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
        u = axis.cross(ref).normalized(); w = axis.cross(u)
        ring = [bm.verts.new(base + (u * math.cos(rot + 2 * math.pi * i / sides) + w * math.sin(rot + 2 * math.pi * i / sides)) * r) for i in range(sides)]
        t = bm.verts.new(tip)
        for i in range(sides): bm.faces.new((ring[i], ring[(i + 1) % sides], t))
        bm.faces.new(ring[::-1])

    def shard(self, base, tip, r, sides=6):
        """A crystal: hex prism that tapers to a point (two-thirds prism, one-third point)."""
        bm = self.bm
        axis = (tip - base); L = axis.length; axis.normalize()
        ref = Vector((0, 0, 1)) if abs(axis.z) < 0.9 else Vector((1, 0, 0))
        u = axis.cross(ref).normalized(); w = axis.cross(u)
        mk = lambda c, rr: [bm.verts.new(c + (u * math.cos(2 * math.pi * i / sides) + w * math.sin(2 * math.pi * i / sides)) * rr) for i in range(sides)]
        a = mk(base, r * 0.8); b = mk(base + axis * L * 0.62, r); t = bm.verts.new(tip)
        for i in range(sides):
            j = (i + 1) % sides
            bm.faces.new((a[i], a[j], b[j], b[i])); bm.faces.new((b[i], b[j], t))
        bm.faces.new(a[::-1])

    def obj(self, name, mat, parent, smooth=False):
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts[:], dist=1e-7)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        uv = bm.loops.layers.uv.verify()
        for f in bm.faces:
            for l in f.loops:
                co = l.vert.co
                l[uv].uv = ((math.atan2(co.y, co.x) / math.pi + 1) * 1.0, co.z / 0.05)
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        me.materials.append(mat)
        for p in me.polygons: p.use_smooth = smooth
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o); o.parent = parent
        return o


def empty(name, loc, parent=None):
    e = bpy.data.objects.new(name, None); e.location = loc; e.parent = parent
    bpy.context.collection.objects.link(e); return e


def band(m, z, r, h):
    m.lathe([(z + h / 2, r * 0.92), (z + h / 2 - h * 0.15, r), (z - h / 2 + h * 0.15, r), (z - h / 2, r * 0.92)])


def build_iron(pool, root, mats):
    L, G, r0 = POOLS[pool]
    core, metal, grip = Mesh(), Mesh(), Mesh()
    # forged octagonal core, flat shaded so the facets read
    core.lathe([(0.0, r0), (-L + 0.05, r0)])
    # collar under the head with a ring of four short hooked spikes
    metal.lathe([(0.0, r0 * 1.12), (-0.012, r0 * 1.32), (-0.03, r0 * 1.32), (-0.04, r0 * 1.05)])
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2; d = Vector((math.cos(a), math.sin(a), 0))
        metal.spike(d * r0 * 1.25 + Vector((0, 0, -0.026)), d * (r0 + 0.045) + Vector((0, 0, -0.002)), 0.006)
    # riveted bands along the shaft, studs on each
    zs = [-0.12, -0.24] if pool == 'short' else [-0.13, -0.26, -0.62, -0.74]
    for z in zs:
        band(metal, z, r0 * 1.28, 0.018)
        for i in range(4):
            a = i * math.pi / 2; d = Vector((math.cos(a), math.sin(a), 0))
            metal.spike(d * r0 * 1.22 + Vector((0, 0, z)), d * (r0 * 1.28 + 0.007) + Vector((0, 0, z)), 0.0045)
    # leather grip between two ferrules, ridged by the wrap
    g0, g1 = -G + 0.075, -G - 0.075
    band(metal, g0 + 0.006, r0 * 1.3, 0.014); band(metal, g1 - 0.006, r0 * 1.3, 0.014)
    n = 12; prof = []
    for i in range(n + 1):
        z = g0 - (g0 - g1) * i / n
        prof.append((z, r0 * (1.13 if i % 2 else 1.06)))
    grip.lathe(prof)
    # heavy pommel ending in a spike
    zb = -L + 0.05
    metal.lathe([(zb + 0.01, r0 * 1.05), (zb, r0 * 1.45), (zb - 0.02, r0 * 1.6), (zb - 0.035, r0 * 1.2), (zb - 0.04, r0 * 0.9)])
    metal.spike(Vector((0, 0, zb - 0.038)), Vector((0, 0, -L - 0.03)), r0 * 0.85)
    core.obj('core', mats['iron'], root)
    metal.obj('fittings', mats['iron_dark'], root)
    grip.obj('grip_wrap', mats['leather'], root)


def build_crystal(pool, root, mats):
    L, G, r0 = POOLS[pool]
    core, metal, grip, shards = Mesh(), Mesh(), Mesh(), Mesh()
    # faceted crystal core (hexagonal)
    core.lathe([(-0.02, r0 * 0.95), (-L + 0.06, r0 * 0.95)], sides=6, rot=0)
    # dark iron cage: collar, grip ferrules, butt cap
    metal.lathe([(0.0, r0 * 1.12), (-0.01, r0 * 1.3), (-0.028, r0 * 1.3), (-0.034, r0 * 1.0)])
    g0, g1 = -G + 0.07, -G - 0.07
    band(metal, g0 + 0.006, r0 * 1.28, 0.014); band(metal, g1 - 0.006, r0 * 1.28, 0.014)
    grip.lathe([(g0, r0 * 1.1), (g1, r0 * 1.1)])
    zb = -L + 0.06
    metal.lathe([(zb + 0.01, r0 * 1.0), (zb, r0 * 1.35), (zb - 0.02, r0 * 1.35), (zb - 0.03, r0 * 0.9)])
    # crystals: a crown of shards under the head angled up and out, a ring part way down,
    # and a cluster bursting out of the butt
    for i in range(4):
        a = i * math.pi / 2 + 0.3; d = Vector((math.cos(a), math.sin(a), 0))
        b = d * r0 * 1.1 + Vector((0, 0, -0.045))
        shards.shard(b, b + (d * 0.9 + Vector((0, 0, 0.6))).normalized() * 0.045, 0.0065)
    zm = -0.2 if pool == 'short' else -0.68
    for i in range(3):
        a = i * 2 * math.pi / 3; d = Vector((math.cos(a), math.sin(a), 0))
        b = d * r0 * 0.9 + Vector((0, 0, zm))
        shards.shard(b, b + (d + Vector((0, 0, -0.25))).normalized() * 0.03, 0.005)
    tips = [(0, 0, -1, 0.075, 0.009)] + [(math.cos(a), math.sin(a), -1.3, 0.05, 0.007) for a in (0.4, 2.5, 4.4)]
    for x, y, z, ln, rr in tips:
        d = Vector((x, y, z)).normalized(); b = Vector((0, 0, zb - 0.022))
        shards.shard(b, b + d * ln, rr)
    core.obj('core', mats['crystal'], root)
    shards.obj('shards', mats['crystal'], root)
    metal.obj('fittings', mats['iron_dark'], root)
    grip.obj('grip_wrap', mats['leather'], root)


bpy.ops.wm.read_factory_settings(use_empty=True)
mats = {
    'iron': material('haft_iron', tex('iron', iron), 0.55, 0.55),
    'iron_dark': material('haft_iron_dark', tex('iron_dark', lambda n: iron(n) * 0.75), 0.6, 0.5),
    'leather': material('haft_leather', tex('leather', leather), 0.0, 0.9),
    'crystal': material('haft_crystal', tex('crystal', crystal), 0.0, 0.3, emit=0.18),
}
roots = {}
for pool in POOLS:
    for kind, fn in (('iron', build_iron), ('crystal', build_crystal)):
        name = f'haft_{pool}_{kind}'
        root = empty(name, (0, 0, 0))
        fn(pool, root, mats)
        empty('head_socket', (0, 0, 0), root)
        empty('grip', (0, 0, -POOLS[pool][1]), root)
        roots[name] = root
for name, root in roots.items():
    bpy.ops.object.select_all(action='DESELECT')
    for o in [root] + list(root.children_recursive): o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUT}/{name}.glb', use_selection=True, export_format='GLB')
bpy.ops.wm.save_as_mainfile(filepath=os.path.abspath(f'{OUT}/hafts_iron_crystal.blend'))
print('BUILT', list(roots))
