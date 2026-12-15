# Ferns (props): clumps of fronds rising from one root and arching over, built as cut-out
# cards (Noah, 2026-12-15: cards over modelled leaflets, "drastically better"). Each frond is
# one strip along its bent stem, V-folded down the middle, carrying a drawing of a frond
# (alpha for its outline: a hard cut-out, glTF MASK).
# Five species, each with its own frond shape and its own green, all drawn into one atlas
# (fern.png, a row each), so every fern shares one material:
#   broad: lance-shaped, leaflets longest a third of the way up, toothed (moss)
#   sword: long and narrow, many short smooth leaflets of even length (sage)
#   lacy:  triangular, leaflets longest at the base, deeply toothed (jade)
#   plume: dense, widest in the middle, broad leaflets almost closing the gaps (olive)
#   lady:  dense and feathery, many deeply toothed leaflets close together (pine)
# The greens come from a leaf photo (ambientCG LeafSet022, pixelated by
# tools/textures/prop_tex.py), washed and light-starved but greener than real (a fantasy).
# Origin at the root, on the floor. No collision (props never impede movement).
#   python3 fern_build.py -- ../../assets/models/props ../textures/fern_leaf [names]
#   (then move fern.png from the models folder to assets/textures/props)
# leaf_dir holds fern_leaf_<colour>.png for each species' colour (made with prop_tex.py from
# a crop of LeafSet022's leaf surface; base colours in COLOURS below).
import sys, os
argv = sys.argv[sys.argv.index('--') + 1:]
OUTDIR, LEAF_DIR = argv[0], argv[1]
FERN_ONLY = argv[2].split(',') if len(argv) > 2 else []
os.environ['ONLY'] = '__none__'
sys.argv = ['kit_build.py', '--', OUTDIR]
here = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, here)
exec(compile(open(os.path.join(here, 'kit_build.py')).read(), 'kit_build.py', 'exec'))
import bpy, bmesh, math, random
from mathutils import Vector
from PIL import Image, ImageDraw

TRI_CAP = 1000
CARD_PX = 128            # atlas pixels per metre of a 1 m frond (the walls use 64; a leaflet needs more)
ATLAS_LEN = 1.0          # each frond is drawn 1 m long; a card stretches it to its own length

SHAPES = {   # pairs, leaflet length (x frond), half width (x leaflet), lobes, angle (deg), profile, seed
    'broad': dict(pairs=12, plen=0.24, wd=0.15, lobes=2, ang=(58, 68), profile='lance', seed=101),
    'sword': dict(pairs=17, plen=0.11, wd=0.13, lobes=0, ang=(70, 78), profile='even', seed=102),
    'lacy': dict(pairs=9, plen=0.27, wd=0.17, lobes=3, ang=(50, 58), profile='triangle', seed=103, deep=0.25),
    # (Noah, 2026-12-15: two more species with a denser footprint)
    'plume': dict(pairs=14, plen=0.2, wd=0.19, lobes=1, ang=(58, 66), profile='oblong', seed=104, deep=0.6),
    'lady': dict(pairs=13, plen=0.25, wd=0.19, lobes=3, ang=(52, 60), profile='lance', seed=105, deep=0.3),
}
COLOURS = {'broad': 'moss', 'sword': 'sage', 'lacy': 'jade', 'plume': 'olive', 'lady': 'pine'}
# base colours (tools/textures/prop_tex.py has the recipe): olive 108,116,84  moss 96,124,74  sage 106,134,96
# jade 84,128,94  pine 70,106,86
ROWS = list(SHAPES)


def width_at(profile, t):
    """How long the leaflets are at t (0 root, 1 tip), 0..1."""
    if profile == 'lance':
        w = math.sin(math.pi * min(1.0, (t - 0.08) / 0.95)) ** 0.8
        return w * (1.0 - 0.55 * max(0.0, t - 0.35) / 0.65)
    if profile == 'oblong':                                          # widest in the middle, blunt at both ends
        return min(1.0, (t - 0.12) / 0.15) * min(1.0, (1.0 - t) / 0.3) ** 0.7
    if profile == 'even':
        return min(1.0, (t - 0.12) / 0.12) * min(1.0, (1.0 - t) / 0.18)
    return min(1.0, (t - 0.12) / 0.08) * max(0.42, (1.0 - t) / 0.8)  # triangle: longest at the base (a little to the tip)


def frond_shape(shape, rng):
    """The frond laid flat, 1 m, stem along +X: a bare stalk for its first 15%, then leaflet
    pairs. Each leaflet: (x on the stem, side, outline [(along, across)], angle off the stem)."""
    sp = SHAPES[shape]
    out = []
    for i in range(sp['pairs']):
        t = 0.15 + 0.83 * (i + 0.5) / sp['pairs']
        pl = ATLAS_LEN * sp['plen'] * max(0.0, width_at(sp['profile'], t)) * rng.uniform(0.92, 1.05)
        if pl < 0.015:
            continue
        for side in (1, -1):
            wd, k = pl * sp['wd'], sp['lobes']
            notch = sp.get('deep', 0.55)                      # how far in each tooth's notch reaches (lower: deeper)
            pts = [(0.0, -wd * 0.35)]
            for j in range(1, k + 1):                         # one side's teeth: out, then in
                a = j / (k + 1) * pl
                pts.append((a - pl * 0.08, -wd * (1.0 - j / (k + 1) * 0.55)))
                pts.append((a + pl * 0.05, -wd * (notch - j / (k + 1) * 0.3)))
            if k == 0:
                pts.append((pl * 0.45, -wd))
            pts.append((pl, 0.0))
            if k == 0:
                pts.append((pl * 0.45, wd))
            for j in range(k, 0, -1):
                a = j / (k + 1) * pl
                pts.append((a + pl * 0.05, wd * (notch - j / (k + 1) * 0.3)))
                pts.append((a - pl * 0.08, wd * (1.0 - j / (k + 1) * 0.55)))
            pts.append((0.0, wd * 0.35))
            out.append((t * ATLAS_LEN, side, pts, math.radians(rng.uniform(*sp['ang']))))
    return out


def atlas(out_png):
    """Every frond shape drawn flat in its own row, leaflets filled from the leaf texture, a
    darker stem down the middle, alpha outside. Returns {shape: (v0, v1, half width m)}."""
    rows, masks = {}, []
    for shape in ROWS:
        fr = frond_shape(shape, random.Random(SHAPES[shape]['seed']))
        reach = max(max(abs(a * math.sin(ang)) + abs(cr * math.cos(ang)) for a, cr in o) for _, _, o, ang in fr) * 1.05
        W, H = int(ATLAS_LEN * CARD_PX), int(reach * 2 * CARD_PX) + 2
        m = Image.new('L', (W, H), 0)
        d = ImageDraw.Draw(m)
        px = lambda u, v: (u * CARD_PX, H / 2 - v * CARD_PX)
        for x, side, outline, ang in fr:
            dx, dy = math.cos(ang), side * math.sin(ang)
            d.polygon([px(x + dx * a - dy * cr, dx * cr + dy * a) for a, cr in outline], fill=255)
        d.line([px(0, 0), px(ATLAS_LEN * 0.97, 0)], fill=255, width=2)   # (the stem ends at the last leaflets)
        masks.append((shape, m, reach))
    W = int(ATLAS_LEN * CARD_PX)
    H = sum(m.height for _, m, _ in masks)
    img = Image.new('RGBA', (W, H))
    y = 0
    for shape, m, reach in masks:
        leaf = Image.open(f'{LEAF_DIR}/fern_leaf_{COLOURS[shape]}.png').convert('RGB')
        stem = tuple(int(c * 0.72) for c in leaf.resize((1, 1), Image.BOX).getpixel((0, 0)))
        tile = Image.new('RGB', m.size)
        for x0 in range(0, m.width, leaf.width):
            for y0 in range(0, m.height, leaf.height):
                tile.paste(leaf, (x0, y0))
        ImageDraw.Draw(tile).line([(0, m.height / 2), (m.width * 0.97, m.height / 2)], fill=stem, width=2)
        tile.putalpha(m)
        img.paste(tile, (0, y))
        rows[shape] = (1.0 - (y + m.height) / H, 1.0 - y / H, reach)   # (UV v runs up from the bottom)
        y += m.height
    img.save(out_png)
    return rows


def frond_path(length, rise, droop, n=8):
    """The stem's curve: points (along, up) from the root; it leaves at rise (radians up) and
    turns steadily down to droop at the tip."""
    pts, p, step = [(0.0, 0.0)], Vector((0.0, 0.0)), length / (n - 1)
    for i in range(1, n):
        a = rise + (droop - rise) * (i - 0.5) / (n - 1)
        p = p + Vector((math.cos(a), math.sin(a))) * step
        pts.append((p.x, p.y))
    return pts


def to_world(yaw, along, up, side_off, lift=0.0):
    c, s = math.cos(yaw), math.sin(yaw)
    return Vector((c, s, 0)) * along + Vector((-s, c, 0)) * side_off + Vector((0, 0, up + lift))


class Mesh:
    def __init__(self):
        self.bm = bmesh.new()
        self.uv = self.bm.loops.layers.uv.verify()

    def poly(self, pts, uvs):
        f = self.bm.faces.new([self.bm.verts.new(p) for p in pts])
        for l, uv in zip(f.loops, uvs):
            l[self.uv].uv = uv
        return f

    def finish(self, name):
        bm = self.bm
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
        for p in me.polygons:
            p.use_smooth = False
        o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
        return o, len(me.polygons)


def fern(rows, rng, fronds, species, length, rise, droop):
    """One plant: fronds of its species' shape round the root, each its length x 0.7..1.05,
    leaving the root at rise (deg range) and drooping to droop."""
    m = Mesh()
    for i in range(fronds):
        shape = species
        yaw = (i + rng.uniform(-0.35, 0.35)) / fronds * math.tau
        L = length * rng.uniform(0.7, 1.05)
        path = frond_path(L, math.radians(rng.uniform(*rise)), math.radians(rng.uniform(*droop)))
        v0, v1, reach = rows[shape]
        hw = reach * L / ATLAS_LEN
        for j in range(1, len(path)):
            cols = []
            for k in (j - 1, j):
                a, up = path[k]
                u = k / (len(path) - 1)
                cols.append([(to_world(yaw, a, up, -hw, hw * 0.25), (u, v0)), (to_world(yaw, a, up, 0.0), (u, (v0 + v1) / 2)),
                             (to_world(yaw, a, up, hw, hw * 0.25), (u, v1))])
            for s in range(2):
                q = [cols[0][s], cols[1][s], cols[1][s + 1], cols[0][s + 1]]
                m.poly([p for p, _ in q], [uv for _, uv in q])
    return m


def material(name, png):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    img = nt.nodes.new('ShaderNodeTexImage')
    img.image = bpy.data.images.load(png)
    img.interpolation = 'Closest'
    bsdf = nt.nodes['Principled BSDF']
    nt.links.new(img.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Roughness'].default_value = 0.85
    rnd = nt.nodes.new('ShaderNodeMath'); rnd.operation = 'ROUND'      # a hard cut-out (glTF MASK)
    nt.links.new(img.outputs['Alpha'], rnd.inputs[0])
    nt.links.new(rnd.outputs[0], bsdf.inputs['Alpha'])
    mat.use_backface_culling = False
    return mat


# One plant, one frond shape (Noah, 2026-12-15: a fern is one plant; variety comes from different
# species, each with its own fronds). Each species comes as a small sprig and a clump, and
# broad and lacy also as a large spreading plant.
FERNS = {   # name: (species, fronds, frond length m, rise deg, droop deg, seed)
    'fern_broad_sprig': ('broad', 4, 0.42, (55, 75), (-10, 10), 11),        # ankle high
    'fern_broad_clump': ('broad', 10, 1.0, (55, 72), (-30, -5), 21),        # knee high
    'fern_broad_large': ('broad', 14, 1.3, (48, 66), (-40, -15), 31),       # big, spreading
    'fern_sword_sprig': ('sword', 5, 0.45, (65, 82), (0, 20), 12),
    'fern_sword_clump': ('sword', 12, 1.05, (65, 82), (-15, 10), 22),       # upright, narrow fronds
    'fern_lacy_sprig': ('lacy', 4, 0.38, (55, 72), (-5, 15), 13),
    'fern_lacy_clump': ('lacy', 9, 0.95, (50, 65), (-35, -10), 23),         # low and arching
    'fern_lacy_large': ('lacy', 13, 1.25, (42, 60), (-40, -15), 33),
    'fern_plume_sprig': ('plume', 5, 0.4, (60, 78), (-5, 15), 14),
    'fern_plume_clump': ('plume', 12, 0.95, (58, 76), (-20, 5), 24),        # a dense, upright shuttlecock
    'fern_plume_large': ('plume', 16, 1.2, (52, 70), (-30, -5), 34),
    'fern_lady_sprig': ('lady', 5, 0.4, (55, 72), (-10, 10), 15),
    'fern_lady_clump': ('lady', 12, 1.0, (50, 68), (-35, -10), 25),         # dense, feathery, arching
}
png = f'{OUTDIR}/fern.png'
rows = atlas(png)
mat = material('fern', png)
for name, (species, n, length, rise, droop, seed) in FERNS.items():
    if FERN_ONLY and name not in FERN_ONLY:
        continue
    o, tris = fern(rows, random.Random(seed), n, species, length, rise, droop).finish(name)
    assert tris <= TRI_CAP, (name, tris)
    o.data.materials.append(mat)
    bpy.ops.object.select_all(action='DESELECT'); o.select_set(True)
    bpy.ops.export_scene.gltf(filepath=f'{OUTDIR}/{name}.glb', use_selection=True, export_format='GLB')
    d = o.dimensions
    print('FERN %-18s %4d tris  %.2f x %.2f x %.2f m' % (name, tris, d.x, d.y, d.z))
    bpy.data.objects.remove(o)
