import bpy, math
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 24; sc.cycles.use_denoising = True
sc.render.resolution_x, sc.render.resolution_y = 700, 900; sc.view_settings.view_transform = 'Standard'
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0.05, 0.045, 0.045, 1)
iron = bpy.data.materials.new('iron'); iron.use_nodes = True; nt = iron.node_tree; b = nt.nodes['Principled BSDF']
b.inputs['Metallic'].default_value = 0.85; b.inputs['Roughness'].default_value = 0.5
va = nt.nodes.new('ShaderNodeVertexColor')
mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1.0
mx.inputs[6].default_value = (0.13, 0.12, 0.115, 1); nt.links.new(va.outputs['Color'], mx.inputs[7]); nt.links.new(mx.outputs[2], b.inputs['Base Color'])
bpy.ops.import_scene.gltf(filepath='out/torch_sconce.glb')
o = bpy.context.selected_objects[0]
va.layer_name = o.data.color_attributes[0].name if o.data.color_attributes else ''
o.data.materials.clear(); o.data.materials.append(iron)
bpy.ops.mesh.primitive_plane_add(size=3, location=(0, 0.002, -0.4)); wl = bpy.context.object; wl.rotation_euler.x = math.pi / 2
wm = bpy.data.materials.new('wall'); wm.use_nodes = True; wm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.5, 0.48, 0.45, 1); wl.data.materials.append(wm)
l = bpy.data.lights.new('fire', 'POINT'); l.energy = 40; l.color = (1, 0.55, 0.25); l.shadow_soft_size = 0.05
lo = bpy.data.objects.new('fire', l); lo.location = (0, -0.2, 0.02); sc.collection.objects.link(lo)
f = bpy.data.lights.new('fill', 'AREA'); f.energy = 25; f.size = 3
fo = bpy.data.objects.new('fill', f); fo.location = (1.5, -2.5, 0.5); sc.collection.objects.link(fo)
fo.rotation_euler = (Vector((0, 0, -0.4)) - fo.location).to_track_quat('-Z', 'Y').to_euler()
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = 1.55
co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co
for name, d in (('front', Vector((0.0, -1.0, 0.0))), ('side', Vector((1.0, -0.8, 0.25)))):
    c = Vector((0, -0.1, -0.38)); dn = d.normalized()
    co.location = c + dn * 10; co.rotation_euler = (-dn).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = f'/tmp/torch_{name}.png'; bpy.ops.render.render(write_still=True)
