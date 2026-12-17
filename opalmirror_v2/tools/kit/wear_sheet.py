# Render glbs one by one with the same camera and light, for a labelled contact sheet.
#   python3 wear_sheet.py -- <dir> <texture> <name,name,...> <out_prefix> [view]
import bpy, sys, os
from mathutils import Vector
a = sys.argv[sys.argv.index('--') + 1:]
DIR, TEX, NAMES, OUTP = a[0], a[1], a[2].split(','), a[3]
VIEW = a[4] if len(a) > 4 else 'three'
FRAME = [float(x) for x in a[5].split(',')] if len(a) > 5 else None     # fixed bounds: every candidate framed the same
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 16; sc.cycles.use_denoising = True
sc.render.resolution_x, sc.render.resolution_y = 560, 380
sc.view_settings.view_transform = 'Standard'
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0.05, 0.045, 0.045, 1)
m = bpy.data.materials.new('s'); m.use_nodes = True
t = m.node_tree.nodes.new('ShaderNodeTexImage'); t.image = bpy.data.images.load(TEX); t.interpolation = 'Closest'
va = m.node_tree.nodes.new('ShaderNodeVertexColor'); va.layer_name = 'Color'
mx = m.node_tree.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1.0
m.node_tree.links.new(t.outputs['Color'], mx.inputs[6]); m.node_tree.links.new(va.outputs['Color'], mx.inputs[7])
m.node_tree.links.new(mx.outputs[2], m.node_tree.nodes['Principled BSDF'].inputs['Base Color'])
m.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.95
bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0, 0))
g = bpy.context.object; gm = bpy.data.materials.new('g'); gm.use_nodes = True
gm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.08, 0.07, 0.065, 1); g.data.materials.append(gm)
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'
co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co
lights = []
for nm, loc, e, col in [('k', (3, -5, 6), 2500, (1, .85, .7)), ('r', (-6, 3, 2), 700, (.6, .7, 1))]:
    l = bpy.data.lights.new(nm, 'AREA'); l.energy = e; l.color = col; l.size = 4
    lo = bpy.data.objects.new(nm, l); lo.location = Vector(loc); sc.collection.objects.link(lo)
    tr = lo.constraints.new('TRACK_TO'); tr.target = g
for n in NAMES:
    for o in [o for o in sc.objects if o.type == 'MESH' and o != g]:
        bpy.data.objects.remove(o)
    bpy.ops.import_scene.gltf(filepath=f'{DIR}/{n}.glb')
    objs = [o for o in sc.objects if o.type == 'MESH' and o != g]
    for o in objs:
        o.data.materials.clear(); o.data.materials.append(m)
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector([min(p[i] for p in pts) for i in range(3)]); hi = Vector([max(p[i] for p in pts) for i in range(3)])
    if FRAME:
        lo, hi = Vector(FRAME[:3]), Vector(FRAME[3:])          # (Blender coordinates, Z up)
    c = (lo + hi) / 2; ext = (hi - lo).length
    cam.ortho_scale = ext * 1.0
    if VIEW.startswith('dir:'):                     # any direction, from the piece out toward the camera
        d = Vector([float(x) for x in VIEW[4:].split(',')]).normalized()
    else:
        d = Vector((0.55, -1.0, 0.45)).normalized() if VIEW == 'three' else Vector((0.0, -1.0, 0.12)).normalized()
    co.location = c + d * ext * 3
    co.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = f'{OUTP}_{n}.png'
    bpy.ops.render.render(write_still=True)
