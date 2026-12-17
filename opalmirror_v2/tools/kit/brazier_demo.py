# Preview: anchor + 3 m of chain + the bowl, assembled as the game would hang them; iron, with a fire.
import bpy, math
from mathutils import Vector
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 24; sc.cycles.use_denoising = True
sc.render.resolution_x, sc.render.resolution_y = 900, 900; sc.view_settings.view_transform = 'Standard'
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0.05, 0.045, 0.045, 1)
iron = bpy.data.materials.new('iron'); iron.use_nodes = True; nt = iron.node_tree; b = nt.nodes['Principled BSDF']
b.inputs['Base Color'].default_value = (0.13, 0.12, 0.115, 1); b.inputs['Metallic'].default_value = 0.85; b.inputs['Roughness'].default_value = 0.5
va = nt.nodes.new('ShaderNodeVertexColor'); va.layer_name = 'Col'
mx = nt.nodes.new('ShaderNodeMix'); mx.data_type = 'RGBA'; mx.blend_type = 'MULTIPLY'; mx.inputs[0].default_value = 1.0
mx.inputs[6].default_value = (0.13, 0.12, 0.115, 1); nt.links.new(va.outputs['Color'], mx.inputs[7]); nt.links.new(mx.outputs[2], b.inputs['Base Color'])
def put(n, z, yaw=0.0):
    bpy.ops.import_scene.gltf(filepath=f'out/{n}.glb')
    o = bpy.context.selected_objects[0]; o.location.z = z; o.rotation_euler.z = yaw
    if o.data.color_attributes: va.layer_name = o.data.color_attributes[0].name
    o.data.materials.clear(); o.data.materials.append(iron)
    return o
top = 6.0
put('brazier_anchor', top)
z = top - 0.42
for k in range(3):
    put('brazier_chain', z); z -= 1.0
put('brazier_bowl', z)
# the vault above (a slab) and the fire: glowing coals + a warm light
bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, top)); bpy.context.object.rotation_euler.x = math.pi
coal = bpy.data.materials.new('coal'); coal.use_nodes = True
cb = coal.node_tree.nodes['Principled BSDF']; cb.inputs['Emission Color'].default_value = (1, 0.35, 0.08, 1); cb.inputs['Emission Strength'].default_value = 6
bpy.ops.mesh.primitive_uv_sphere_add(radius=0.45, location=(0, 0, z - 1.2)); s = bpy.context.object; s.scale.z = 0.35; s.data.materials.append(coal)
l = bpy.data.lights.new('fire', 'POINT'); l.energy = 900; l.color = (1, 0.55, 0.25); l.shadow_soft_size = 0.4
lo = bpy.data.objects.new('fire', l); lo.location = (0, 0, z - 0.7); sc.collection.objects.link(lo)
f = bpy.data.lights.new('fill', 'AREA'); f.energy = 300; f.size = 8; f.color = (0.6, 0.65, 0.8)
fo = bpy.data.objects.new('fill', f); fo.location = (6, -6, 2); sc.collection.objects.link(fo)
fo.rotation_euler = (Vector((0, 0, 2)) - fo.location).to_track_quat('-Z', 'Y').to_euler()
cam = bpy.data.cameras.new('c'); cam.type = 'ORTHO'; cam.ortho_scale = 7.6
co = bpy.data.objects.new('c', cam); sc.collection.objects.link(co); sc.camera = co
d = Vector((1.0, -1.3, 0.15)).normalized(); c = Vector((0, 0, 2.6))
co.location = c + d * 30; co.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
sc.render.filepath = '/tmp/brazier_full.png'; bpy.ops.render.render(write_still=True)
cam.ortho_scale = 2.6; c = Vector((0, 0, z - 0.9)); co.location = c + Vector((1.0, -1.3, 0.6)).normalized() * 30
co.rotation_euler = (-Vector((1.0, -1.3, 0.6)).normalized()).to_track_quat('-Z', 'Y').to_euler()
sc.render.filepath = '/tmp/brazier_close.png'; bpy.ops.render.render(write_still=True)
