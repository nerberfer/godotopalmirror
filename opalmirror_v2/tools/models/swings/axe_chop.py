"""The hatchet finisher, keyframed in Blender: a one-handed overhead chop, seen first person.

Each key gives the haft's angle in a vertical plane turned toward the crosshair, where the grip is (camera space,
metres, Godot axes: x right, y up, -z forward; the game's weapon camera: FOV 34, grip about 1.2 m out) and where
the forearm should run. The cutting edge leads the swing, so the head drives into the target edge first, and the
fist stays a real fist: the forearm follows the line the fist sets, so the wrist never folds.

Run (needs the bpy module: pip install bpy):
  python3 axe_chop.py            prints the "track3d" literal for WeaponMovesets.SHAPES.splitter
  python3 axe_chop.py render [N] also renders N POV frames with the game's hand and axe models (preview/)

In game, MeleeCombo blends into the first key over the wind-up, plays keys up to t = 0.6 through the strike's
active frames (the impact) and the rest over the follow-through, then blends back out on recovery."""
import json, math, os, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'preview')
M = os.path.join(HERE, '..', '..', '..', 'assets', 'models') + os.sep
HAND_YAW = 55.0                       # Offhand3D.GRIP_FIX.hatchet: the fist turned on the haft, knuckles to the edge
ARM_N = (0.072, -0.782, -0.619)       # ... and the forearm's natural line from that fist, in the hand's terms
FOREARM = 0.9                         # how far out along that line the elbow target sits
# The swing, after a heavy one-handed overhead (Mordhau's hand axe): wound up with the head back over the right
# shoulder, whipped over the top and down into the crosshair, through and down past the centre. The forearm
# comes up from below and behind the fist (into the screen from the bottom right), so the blade is in line with
# it and leads the cut; each key's roll about the haft is solved so the wrist stays nearly straight.
KEYS = [  # t, haft angle (deg; 0 upright, + head forward and down), plane turn toward the crosshair (deg),
          # grip (camera space), where the forearm should run from the fist, [edge-lead weight]
    (0.0, -10, -5, (0.27, -0.14, -1.2), (0.15, -0.9, 0.42)),    # lifting out of the guard
    (0.22, -75, -25, (0.31, -0.01, -1.18), (0.25, -0.9, 0.35)),   # wound up: up and back over the right shoulder
    (0.48, 0, 15, (0.28, 0.08, -1.25), (0.2, -0.8, 0.55)),       # over the top
    (0.65, 40, 22, (0.22, -0.1, -1.2), (0.15, -0.6, 0.78)),      # impact: head into the crosshair, edge first
    (1.0, 65, 22, (0.19, -0.4, -1.32), (0.2, -0.85, 0.5), 40),  # follow-through: carried on down below the view
]


def _rot_y(deg):
    import numpy as np
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def keys():
    """Solve each key's roll about the haft: the edge leading the cut and the fist's natural forearm line as close
    as it gets to the wanted one; the elbow goes on that line."""
    import numpy as np
    an = np.array(ARM_N) / np.linalg.norm(ARM_N)
    out = []
    for key in KEYS:
        t, th, yw, g, fd = key[:5]
        lw = key[5] if len(key) > 5 else 60.0      # how much the edge leading matters (not once the cut is done)
        fd = np.array(fd) / np.linalg.norm(fd)
        a = math.radians(th)
        y = _rot_y(yw) @ np.array([0, math.cos(a), -math.sin(a)])
        lead = _rot_y(yw) @ np.array([0, -math.sin(a), -math.cos(a)])
        u = np.array([1.0, 0, 0]); u = u - y * (u @ y); u /= np.linalg.norm(u); v = np.cross(y, u)
        best = None
        for ang in range(0, 360, 2):
            x = u * math.cos(math.radians(ang)) + v * math.sin(math.radians(ang))
            d = np.c_[x, y, np.cross(x, y)] @ _rot_y(HAND_YAW) @ an
            sc = math.degrees(math.acos(np.clip(d @ fd, -1, 1))) + lw * (1 - x @ lead)
            if best is None or sc < best[0]:
                best = (sc, x, d)
        _, x, d = best
        out.append({"t": t, "grip": list(g), "axis": [float(c) for c in y], "edge": [float(c) for c in x],
                    "elbow": [float(g[i] + d[i] * FOREARM) for i in range(3)]})
    return out


def gd_literal():
    v = lambda a: 'Vector3(%.3f, %.3f, %.3f)' % tuple(a)
    rows = ['"track3d": [   # keyframed in Blender (tools/models/swings/axe_chop.py): camera-space grip, haft, edge, elbow']
    for k in keys():
        rows.append('\t{"t": %.2f, "grip": %s, "axis": %s, "edge": %s, "elbow": %s},' % (
            k['t'], v(k['grip']), v(k['axis']), v(k['edge']), v(k['elbow'])))
    return '\n'.join(rows) + '\n],'


def render(N):
    import bpy
    from mathutils import Vector, Matrix, Quaternion
    KEYS = keys()
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    G = bpy.data.objects.new('GodotSpace', None); sc.collection.objects.link(G)
    G.rotation_euler = (math.radians(90), 0, 0)          # Godot (y-up) space inside Blender (z-up)

    def imp(path, parent):
        before = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=path)
        new = [o for o in bpy.data.objects if o not in before]
        w = bpy.data.objects.new('wrap', None); sc.collection.objects.link(w)
        w.parent = parent; w.rotation_euler = (math.radians(-90), 0, 0)   # undo the importer's y-up -> z-up
        for o in new:
            if o.parent is None:
                o.parent = w
        return w, new

    pivot = bpy.data.objects.new('pivot', None); sc.collection.objects.link(pivot); pivot.parent = G
    model = bpy.data.objects.new('model', None); sc.collection.objects.link(model); model.parent = pivot
    model.location = (0, 0.36, 0)                         # the grip sits on the pivot
    imp(M + 'weapons/haft_wood.glb', model); imp(M + 'weapons/head_hatchet.glb', model)
    hand = bpy.data.objects.new('hand', None); sc.collection.objects.link(hand); hand.parent = pivot
    hand.rotation_mode = 'QUATERNION'
    hand.rotation_quaternion = Quaternion((0, 1, 0), math.radians(HAND_YAW))
    hw, hnew = imp(M + 'hands/hand_guardian_r.glb', hand)
    fore = [o for o in hnew if o.name.startswith('Forearm')][0]
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); cam.parent = G
    cam.data.sensor_fit = 'VERTICAL'; cam.data.angle = math.radians(34); cam.data.clip_start = 0.05
    sc.camera = cam
    for rot, e, col in (((-38, -35, 0), 3.0, (1, 0.82, 0.62)), ((-15, 150, 0), 1.4, (0.55, 0.65, 1.0))):
        l = bpy.data.objects.new('l', bpy.data.lights.new('l', 'SUN')); sc.collection.objects.link(l); l.parent = G
        l.rotation_euler = [math.radians(a) for a in rot]; l.data.energy = e; l.data.color = col
    sc.world = bpy.data.worlds.new('w')
    bg = [n for n in sc.world.node_tree.nodes if n.type == 'BACKGROUND']
    if bg: bg[0].inputs['Color'].default_value = (0.45, 0.36, 0.3, 1)
    else: sc.world.color = (0.45, 0.36, 0.3)
    for m in bpy.data.materials:
        for n in (m.node_tree.nodes if m.use_nodes else []):
            if n.type == 'BSDF_PRINCIPLED': n.inputs['Metallic'].default_value = min(n.inputs['Metallic'].default_value, 0.3)
    sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 12; sc.cycles.use_denoising = False
    sc.render.resolution_x, sc.render.resolution_y = 960, 540
    sc.render.film_transparent = False
    S = 0.95
    # drop the black outline shells (Cycles can't cull them like the game does)
    import bmesh
    for o in [o for o in bpy.data.objects if o.type == 'MESH']:
        idx = [i for i, sl in enumerate(o.material_slots) if sl.material and sl.material.name.lower().startswith('outline')]
        if idx:
            bm = bmesh.new(); bm.from_mesh(o.data)
            bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index in idx], context='FACES')
            bm.to_mesh(o.data); bm.free()
    ARM_R = Vector((-0.18, -0.42, -1.0)).normalized()
    WR = Vector((-0.03, -0.006, -0.04))
    fore_rest = fore.matrix_basis.copy()

    def basis(axis, edge):
        y = Vector(axis).normalized(); x = Vector(edge); x = (x - y * x.dot(y)).normalized(); z = x.cross(y)
        return Matrix((x, y, z)).transposed()

    def key_at(t):
        ks = KEYS
        for i in range(len(ks) - 1):
            if ks[i]['t'] <= t <= ks[i + 1]['t']:
                a, b = ks[i], ks[i + 1]; k = (t - a['t']) / (b['t'] - a['t']); k = k * k * (3 - 2 * k)
                qa = basis(a['axis'], a['edge']).to_quaternion(); qb = basis(b['axis'], b['edge']).to_quaternion()
                lp = lambda u, v: Vector(u).lerp(Vector(v), k)
                return lp(a['grip'], b['grip']), qa.slerp(qb, k), lp(a['elbow'], b['elbow'])
        a = ks[-1]; return Vector(a['grip']), basis(a['axis'], a['edge']).to_quaternion(), Vector(a['elbow'])

    for f in range(N):
        t = f / (N - 1)
        g, q, elbow = key_at(t)
        pivot.matrix_basis = Matrix.LocRotScale(g, q, Vector((S, S, S)))
        fore.matrix_basis = fore_rest
        bpy.context.view_layer.update()
        # aim the forearm (pivoting at the wrist) at the elbow
        Gm = G.matrix_world
        wrist_w = fore.matrix_world.translation
        arm_now = (hand.matrix_world.to_3x3() @ ARM_R).normalized()
        want = ((Gm @ elbow) - wrist_w).normalized()
        rq = arm_now.rotation_difference(want)
        mw = fore.matrix_world.copy()
        new = Matrix.Translation(wrist_w) @ rq.to_matrix().to_4x4() @ Matrix.Translation(-wrist_w) @ mw
        fore.matrix_world = new
        bpy.context.view_layer.update()
        sc.render.filepath = os.path.join(OUT, 'frame_%02d.png' % f)
        bpy.ops.render.render(write_still=True)



if __name__ == '__main__':
    if len(sys.argv) > 1 and sys.argv[1] == 'render':
        render(int(sys.argv[2]) if len(sys.argv) > 2 else 9)
    else:
        print(gd_literal())
