import bpy, math, sys, os
from mathutils import Vector
from PIL import Image
ATLAS = sys.argv[sys.argv.index('--') + 1]
_im = Image.open(ATLAS).convert('RGB')
(_im if ATLAS.endswith('_wall.png') else _im.crop((0, 0, 64, 64))).save('/tmp/kit_wall.png')
names = [l.split()[1] for l in open(os.environ.get('TRIS','tris.txt')) if l.startswith('TRIS')]
import os
only = os.environ.get('ONLY')
if only: names = [n for n in names if n in only.split(',')]
tris = {l.split()[1]: l.split()[2] for l in open(os.environ.get('TRIS','tris.txt')) if l.startswith('TRIS')}
for n in names:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 12; sc.cycles.use_denoising = True
    sc.render.resolution_x = sc.render.resolution_y = 300; sc.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = (0.05, 0.045, 0.045, 1)
    bpy.ops.import_scene.gltf(filepath=f"{os.environ.get('KIT','out')}/{n}.glb")
    objs = [x for x in sc.objects if x.type == 'MESH']; o = objs[0]
    m = bpy.data.materials.new('s'); m.use_nodes = True
    t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load('/tmp/kit_wall.png'); t.interpolation = 'Closest'
    _col = t.outputs['Color']
    if objs[0].data.color_attributes:
        _va = m.node_tree.nodes.new('ShaderNodeVertexColor'); _va.layer_name = objs[0].data.color_attributes[0].name
        _mx = m.node_tree.nodes.new('ShaderNodeMix'); _mx.data_type = 'RGBA'; _mx.blend_type = 'MULTIPLY'; _mx.inputs[0].default_value = 1.0
        m.node_tree.links.new(_col, _mx.inputs[6]); m.node_tree.links.new(_va.outputs['Color'], _mx.inputs[7]); _col = _mx.outputs[2]
    m.node_tree.links.new(_col, m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
    m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.95
    for x in objs: x.data.materials.clear(); x.data.materials.append(m)
    pts = [o.matrix_world @ Vector(c) for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
    c = (lo + hi) / 2; ext = (hi - lo).length
    cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = ext * 1.05
    co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co
    d = Vector((1.0, -1.3, 0.7)).normalized()
    co.location = c + d * ext * 2
    co.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    for nm, loc, e, col in [('k', (2, -2, 3), 600, (1, .85, .7)), ('r', (-3, 2, 1), 250, (.6, .7, 1))]:
        l = bpy.data.lights.new(nm, 'AREA'); l.energy = e * ext ** 2 / 9; l.color = col; l.size = ext
        lo_ = bpy.data.objects.new(nm, l); lo_.location = c + Vector(loc) * ext / 3; sc.collection.objects.link(lo_)
        tr = lo_.constraints.new('TRACK_TO'); tr.target = o
    sc.render.filepath = f'/tmp/kit_{n}.png'
    bpy.ops.render.render(write_still=True)
