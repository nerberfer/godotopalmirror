import bpy, math, sys
bpy.ops.wm.open_mainfile(filepath='out/hatchet_parts.blend')
sc = bpy.context.scene
tris = 0
for o in sc.objects:
    if o.type == 'MESH':
        n = sum(len(p.vertices) - 2 for p in o.data.polygons); tris += n; print(o.name, n)
print('TRIS', tris)
piv = bpy.data.objects.new('pivot', None); sc.collection.objects.link(piv)
piv.location = (0.08, 0, -0.165)
for nm in ('hatchet_head', 'haft_wood'):
    o = sc.objects[nm]; o.parent = piv; o.location = (-0.08, 0, 0.165)
cam = bpy.data.cameras.new('cam'); cam.lens = 50
c = bpy.data.objects.new('cam', cam); sc.collection.objects.link(c); sc.camera = c
c.location = (0.08, -1.12, -0.165); c.rotation_euler = (math.radians(90), 0, 0)
def light(name, typ, loc, energy, col, size=0.5):
    l = bpy.data.lights.new(name, typ); l.energy = energy; l.color = col
    if typ == 'AREA': l.size = size
    o = bpy.data.objects.new(name, l); o.location = loc; sc.collection.objects.link(o)
    o.rotation_euler = (0, 0, 0)
    t = o.constraints.new('TRACK_TO'); t.target = piv
light('key', 'AREA', (1.2, -1.2, 0.8), 40, (1.0, 0.82, 0.62), 0.8)
light('rim', 'AREA', (-1.0, 1.0, 0.3), 45, (0.55, 0.65, 1.0), 0.6)
light('fill', 'AREA', (-0.8, -1.4, -0.6), 10, (0.9, 0.85, 0.8), 1.0)
w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
w.node_tree.nodes['Background'].inputs[0].default_value = (0.035, 0.03, 0.03, 1)
sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 24
sc.cycles.use_denoising = True
sc.render.resolution_x = sc.render.resolution_y = 420
sc.render.image_settings.file_format = 'PNG'; sc.view_settings.view_transform = 'Standard'; sc.render.resolution_x = sc.render.resolution_y = 480
N = int(sys.argv[-1]) if sys.argv[-1].isdigit() else 24
for i in ([0, 3] if N == 2 else range(N)):
    piv.rotation_euler = (0, 0, 2 * math.pi * i / 24)
    sc.render.filepath = f'/home/claude/wpn/frames/f{i:02d}.png'
    bpy.ops.render.render(write_still=True)
