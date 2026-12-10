import bpy, math, sys
from mathutils import Vector
SETS = [('hatchet', 'haft_short_iron'), ('hatchet', 'haft_short_crystal'), ('maul', 'haft_long_iron'), ('maul', 'haft_long_crystal')]
ANG = [20, 160]
W, H = 300, 560
def scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 16; sc.cycles.use_denoising = True
    sc.render.resolution_x, sc.render.resolution_y = W, H
    sc.view_settings.view_transform = 'Standard'
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    w.node_tree.nodes['Background'].inputs[0].default_value = (0.035, 0.03, 0.03, 1)
    return sc
for head, haft in SETS:
    sc = scene()
    piv = bpy.data.objects.new('piv', None); sc.collection.objects.link(piv)
    for f in (f'out/head_{head}.glb', f'out/{haft}.glb'):
        bpy.ops.import_scene.gltf(filepath=f)
        for o in bpy.context.selected_objects:
            if o.parent is None: o.parent = piv
    pts = [o.matrix_world @ Vector(c) for o in sc.objects if o.type == 'MESH' for c in o.bound_box]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    c = (lo + hi) / 2; ext = max(hi.z - lo.z, (hi.x - lo.x) * H / W)
    for o in list(piv.children): o.location -= c
    cam = bpy.data.cameras.new('cam'); cam.type = 'ORTHO'; cam.ortho_scale = ext * 1.08
    co = bpy.data.objects.new('cam', cam); sc.collection.objects.link(co); sc.camera = co
    co.location = (0, -3, 0); co.rotation_euler = (math.radians(90), 0, 0)
    for nm, loc, e, col in [('key', (1.5, -1.5, 1.2), 140, (1, .82, .62)), ('rim', (-1.4, 1.4, .4), 90, (.55, .65, 1)), ('fill', (-1, -1.8, -.8), 30, (.9, .85, .8))]:
        l = bpy.data.lights.new(nm, 'AREA'); l.energy = e; l.color = col; l.size = 1.0
        o = bpy.data.objects.new(nm, l); o.location = loc; sc.collection.objects.link(o)
        t = o.constraints.new('TRACK_TO'); t.target = piv
    for a in ANG:
        piv.rotation_euler = (0, 0, math.radians(a))
        sc.render.filepath = f'/home/claude/wpn/heads/fh_{haft}_{a}.png'
        bpy.ops.render.render(write_still=True)
