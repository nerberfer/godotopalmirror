# Assembles flights from stair_step / stair_rail / stair_newel the way the game will, to check them.
import bpy, math, sys
from mathutils import Vector, Matrix
RISE, RUN = 0.2, 0.4
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 16; sc.cycles.use_denoising = True
sc.render.resolution_x, sc.render.resolution_y = 900, 420; sc.view_settings.view_transform = 'Standard'
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0.05, 0.045, 0.045, 1)
mat = bpy.data.materials.new('s'); mat.use_nodes = True; nt = mat.node_tree
tc = nt.nodes.new('ShaderNodeTexCoord'); mp = nt.nodes.new('ShaderNodeMapping'); mp.inputs['Scale'].default_value = (0.25,) * 3
tx = nt.nodes.new('ShaderNodeTexImage'); tx.image = bpy.data.images.load(sys.argv[-1]); tx.projection = 'BOX'; tx.projection_blend = 0.1; tx.interpolation = 'Closest'
nt.links.new(tc.outputs['Object'], mp.inputs['Vector']); nt.links.new(mp.outputs['Vector'], tx.inputs['Vector'])
nt.links.new(tx.outputs['Color'], nt.nodes['Principled BSDF'].inputs['Base Color'])
nt.nodes['Principled BSDF'].inputs['Roughness'].default_value = 0.95
src = {}
for n in ('stair_step', 'stair_rail', 'stair_newel'):
    bpy.ops.import_scene.gltf(filepath=f'out/{n}.glb')
    o = [x for x in sc.objects if x.type == 'MESH' and x.name.startswith(n)][0]
    o.hide_render = True; o.hide_viewport = True; src[n] = o
parts = []
def put(n, xf):
    o = src[n].copy(); o.data = src[n].data.copy(); o.hide_render = o.hide_viewport = False
    o.matrix_world = xf; o.data.materials.clear(); o.data.materials.append(mat)
    sc.collection.objects.link(o); parts.append(o)
def flight(at, steps, width, rails):
    for k in range(steps):
        put('stair_step', Matrix.Translation(at + Vector((0, k * RUN, 0))) @ Matrix.Diagonal((width, 1, (k + 1) * RISE, 1)))
    for s in rails:
        x = s * (width / 2 - 0.3)
        for k in range(steps):
            put('stair_rail', Matrix.Translation(at + Vector((x, k * RUN, (k + 1) * RISE))))
        put('stair_newel', Matrix.Translation(at + Vector((x, 0, 0))))
        put('stair_newel', Matrix.Translation(at + Vector((x, steps * RUN, steps * RISE))))
flight(Vector((0, 0, 0)), 4, 3.0, ())
flight(Vector((5, 0, 0)), 9, 3.6, (1,))
flight(Vector((11.5, 0, 0)), 15, 6.0, (-1, 1))
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = 19
co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co
d = Vector((0.9, -1.3, 0.75)).normalized(); c = Vector((7.5, 3, 1.4))
co.location = c + d * 40; co.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
for nm, loc, e, col in [('k', (8, -8, 12), 9000, (1, .85, .7)), ('r', (-12, 8, 4), 3500, (.6, .7, 1))]:
    l = bpy.data.lights.new(nm, 'AREA'); l.energy = e; l.color = col; l.size = 15
    lo = bpy.data.objects.new(nm, l); lo.location = c + Vector(loc); sc.collection.objects.link(lo)
    e_ = bpy.data.objects.new('t', None); e_.location = c; sc.collection.objects.link(e_)
    lo.constraints.new('TRACK_TO').target = e_
sc.render.filepath = '/tmp/stairs_demo.png'
bpy.ops.render.render(write_still=True)
