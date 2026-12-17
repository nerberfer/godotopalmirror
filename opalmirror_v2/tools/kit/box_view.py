import bpy, sys, math, mathutils
a = sys.argv[sys.argv.index("--") + 1:]
src, out = a[0], a[1]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=src)
mat = bpy.data.materials.new("w"); mat.diffuse_color = (0.9, 0.2, 0.1, 1)
for o in list(bpy.data.objects):
    if o.name.startswith("col_box"):
        bpy.ops.mesh.primitive_cube_add(size=1)
        c = bpy.context.object; c.matrix_world = o.matrix_world
        c.data.materials.append(mat)
grey = bpy.data.materials.new("g"); grey.diffuse_color = (0.75, 0.75, 0.75, 1)
for o in list(bpy.data.objects):
    if o.type == 'MESH' and not o.name.startswith("Cube"):
        o.data.materials.clear(); o.data.materials.append(grey)
        o.display_type = 'WIRE'
lo = mathutils.Vector((9, 9, 9)); hi = -lo
for o in bpy.data.objects:
    if o.type == 'MESH' and not o.name.startswith("Cube"):
        for v in o.bound_box:
            p = o.matrix_world @ mathutils.Vector(v); lo = mathutils.Vector(map(min, lo, p)); hi = mathutils.Vector(map(max, hi, p))
ctr = (lo + hi) / 2; r = (hi - lo).length
sc = bpy.context.scene
cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam")); sc.collection.objects.link(cam); sc.camera = cam
cam.data.type = 'ORTHO'; cam.data.ortho_scale = r * 1.05
d = mathutils.Vector((0.9, -2.2, 0.9)).normalized()
cam.location = ctr + d * r * 3
cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'; sc.display.shading.show_xray = True; sc.display.shading.xray_alpha = 0.35; sc.display.shading.color_type = 'MATERIAL'
sc.render.resolution_x = 560; sc.render.resolution_y = 400
sc.render.filepath = out
bpy.ops.render.render(write_still=True)
