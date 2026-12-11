# An assembled corner of a grand split-level hall from the batch 3 pieces.
import bpy, math
from mathutils import Vector, Euler
bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
def put(name, loc, rz=0.0, sz=1.0):
    bpy.ops.import_scene.gltf(filepath=f'out/{name}.glb')
    for o in bpy.context.selected_objects:
        if o.type == 'MESH':
            o.location = loc; o.rotation_euler = (0, 0, rz); o.scale = (1, 1, sz)
# imperial stair: a centre flight up 3 m to a landing, then two flights turning back up to
# 6 m landings on either side (both stand on the floor)
put('grand_stair', Vector((0, 0, 0)))                         # y 0..6, z 0..3
put('landing', Vector((0, 9, 0)))                             # y 6..12, top at 3 m
put('stair_niche_arch', Vector((0, 12.0, 0)))                 # passage through the landing's back
for s in (-1, 1):
    put('grand_stair', Vector((s * 6.6, 12, 3)), math.pi)     # from the landing (y 12) back toward -Y, up to 6 m
    put('landing', Vector((s * 6.6, 3, 0)), 0, 2.0)           # 6 m tall blocks the side flights arrive on
# parapets round the upper landings
for s in (-1, 1):
    for y in (1.0, 5.0):
        put('parapet', Vector((s * 9.5, y, 6)), math.pi / 2)
# great piers with a great arch between them, one either side
for x in (-16.8, -8.4):
    put('great_pier_base', Vector((x, -6, 0)))
    put('great_pier_shaft', Vector((x, -6, 1.1)), 0, 8.9)
    put('great_pier_capital', Vector((x, -6, 10.0)))
put('great_arch', Vector((-12.6, -6, 11.3)))
# a balcony on the side wall under a tall window
put('window_tall', Vector((0, 14.5, 7.0)))
bpy.ops.wm.save_as_mainfile(filepath='/tmp/grand_demo.blend')
