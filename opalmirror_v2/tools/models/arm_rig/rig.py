"""The first-person right arm as a real rig, built in Blender from the game's own models (needs: pip install bpy).

Bones: upper_arm (shoulder -> elbow), forearm (elbow -> wrist), forearm_twist (the same, carrying the forearm's roll:
the forearm mesh is weighted from the forearm at the elbow end to the twist at the wrist end, so a roll twists it
the way a real forearm does instead of turning it rigidly), and hand (the fist). Each swing in ../swings/swings.py
is a set of joint angles per key (shoulder, elbow, forearm roll, wrist, all inside a person's range); the rig is
posed from them, previewed from the game's weapon camera, and exported with one action per swing.

Run:
  python3 rig.py preview NAME [NAME...]   renders each swing from the game camera to preview/NAME_###.png and a GIF
  python3 rig.py export                  writes assets/models/hands/arm_r_rig.glb (armature, skinned arm, actions)"""
import math, os, sys
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'swings'))
import swings  # noqa: E402

M = os.path.join(HERE, '..', '..', '..', 'assets', 'models') + os.sep
OUT = os.path.join(HERE, 'preview')
S_HAND = 0.9                        # the fist and weapon are drawn at this scale (Weapon3D.SIZE)
# The resting forearm as the game draws it (camera space columns), and where its wrist joint sits
REST_FORE = [(-0.467695, 0.375711, 0.800064), (0.307842, 0.917729, -0.251011), (-0.828550, 0.128896, -0.544877)]
FORE_JOINT = (-0.03, -0.006, -0.04)    # the hand model's Forearm node (the wrist joint)
HEAD_GLB = {"hatchet": "head_hatchet.glb", "maul": "head_maul.glb", "pick": "head_pick.glb"}
HAFT_GLB = {"hatchet": "haft_wood.glb", "maul": "haft_long.glb", "pick": "haft_wood.glb"}
HAFT_STRETCH = {"maul": 1.0}


def frames(q, head):
    """Everything the rig needs from one set of joint angles (camera space): shoulder, upper-arm turn, elbow,
    forearm turn (unrolled), forearm roll, wrist, fist, grip, weapon basis."""
    grip = swings.HEADS[head]["grip"]
    C = swings.hand_fix(head)
    az, el, hum, bend, pron, wf, wd = q
    R = swings._R
    Rs = R('y', az) @ R('x', el) @ R('z', hum)
    S = np.array(swings.SHOULDER[grip])
    E = S + Rs @ np.array([0, 0, -swings.UPPER])
    Rf = Rs @ R('x', bend)
    W = E + Rf @ np.array([0, 0, -swings.FORE])
    Rt = Rf @ R('z', pron)
    H = Rt @ R('x', wf) @ R('y', wd) @ C
    g = W - H @ np.array(swings.WRIST)
    P = H @ swings._rot_y(swings.HEADS[head]["yaw"]).T
    return dict(S=S, Rs=Rs, E=E, Rf=Rf, Rt=Rt, W=W, H=H, g=g, P=P)


def _m4(Rm, t):
    from mathutils import Matrix
    m = Matrix.Identity(4)
    for i in range(3):
        for j in range(3):
            m[i][j] = float(Rm[i][j])
        m[i][3] = float(t[i])
    return m


def build(head):
    """A fresh scene: the arm rig at rest, skinned, the weapon for `head`, and the game's weapon camera."""
    import bpy
    from mathutils import Matrix
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    G = bpy.data.objects.new('GodotSpace', None); sc.collection.objects.link(G)
    G.rotation_euler = (math.radians(90), 0, 0)          # children are in Godot's (y-up) camera space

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

    rest = frames(swings.rest_arm("hammer"), head)
    # the armature, in camera space
    arm = bpy.data.armatures.new('ArmR'); rig = bpy.data.objects.new('ArmR', arm)
    sc.collection.objects.link(rig); rig.parent = G
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode='EDIT')
    v = lambda a: tuple(float(x) for x in a)
    bu = arm.edit_bones.new('upper_arm'); bu.head = v(rest['S']); bu.tail = v(rest['E'])
    bf = arm.edit_bones.new('forearm'); bf.head = v(rest['E']); bf.tail = v(rest['W']); bf.parent = bu
    bt = arm.edit_bones.new('forearm_twist'); bt.head = v(rest['E']); bt.tail = v(rest['W']); bt.parent = bf
    bh = arm.edit_bones.new('hand'); bh.head = v(rest['W']); bh.tail = v(rest['W'] + rest['H'] @ np.array([0, 0.08, 0]))
    bh.parent = bt
    for b in (bf, bt, bh):
        b.use_connect = False
    bpy.ops.object.mode_set(mode='OBJECT')
    # the game's fist and forearm, placed where the game draws them at rest, skinned to the rig
    hw, hnew = imp(M + 'hands/hand_guardian_r.glb', None)
    fist = [o for o in hnew if o.name.startswith('Fist')][0]
    fore = [o for o in hnew if o.name.startswith('Forearm')][0]
    bpy.context.view_layer.update()
    Gm = G.matrix_world
    fist_g = _m4(rest['H'] * S_HAND, rest['g'])
    fore_g = _m4(np.array(REST_FORE).T * S_HAND, rest['g'] + rest['H'] @ np.array(swings.WRIST))
    fist_local = fist.matrix_world.copy()                 # (the wrap undid the importer: the hand model's space)
    fist.parent = None; fist.matrix_world = Gm @ fist_g @ fist_local
    from mathutils import Vector
    fore_local = fore.matrix_world.copy()                 # its node sits at the wrist joint in the hand model
    fore.parent = None
    fore.matrix_world = Gm @ fore_g @ Matrix.Translation(-Vector(FORE_JOINT)) @ fore_local
    bpy.context.view_layer.update()
    # weights: fist all to the hand; forearm from forearm (elbow end) to forearm_twist (wrist end)
    E = Gm @ _vec(rest['E']); W = Gm @ _vec(rest['W'])
    for o in (fist, fore):
        mw = o.matrix_world.copy()
        o.parent = rig; o.matrix_world = mw
        md = o.modifiers.new('Armature', 'ARMATURE'); md.object = rig
    gh = fist.vertex_groups.new(name='hand'); gh.add(range(len(fist.data.vertices)), 1.0, 'REPLACE')
    gf = fore.vertex_groups.new(name='forearm'); gt = fore.vertex_groups.new(name='forearm_twist')
    ax = (E - W); L = ax.length; ax.normalize()
    for vtx in fore.data.vertices:
        p = fore.matrix_world @ vtx.co
        k = min(max((p - W).dot(ax) / L, 0.0), 1.0)     # 0 at the wrist, 1 at the elbow
        tw = (1.0 - k) ** 1.5
        gt.add([vtx.index], tw, 'REPLACE'); gf.add([vtx.index], 1.0 - tw, 'REPLACE')
    # the weapon, on its own pivot (posed each frame, not exported)
    piv = bpy.data.objects.new('pivot', None); sc.collection.objects.link(piv); piv.parent = G
    piv.rotation_mode = 'QUATERNION'
    model = bpy.data.objects.new('model', None); sc.collection.objects.link(model); model.parent = piv
    hw2, hn2 = imp(M + 'weapons/' + HAFT_GLB[head], model)
    gnode = [o for o in hn2 if o.name.startswith('grip')]
    bpy.context.view_layer.update()
    gp = (model.matrix_world.inverted() @ gnode[0].matrix_world).translation if gnode else None
    imp(M + 'weapons/' + HEAD_GLB[head], model)
    bpy.context.view_layer.update()
    model.location = (0, 0.36, 0) if gp is None else (-gp[0], -gp[1], -gp[2])
    # the weapon camera
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); cam.parent = G
    cam.data.sensor_fit = 'VERTICAL'; cam.data.angle = math.radians(swings.FOV); cam.data.clip_start = 0.05
    sc.camera = cam
    for rot, e, col in (((-38, -35, 0), 3.0, (1, 0.82, 0.62)), ((-15, 150, 0), 1.4, (0.55, 0.65, 1.0))):
        l = bpy.data.objects.new('l', bpy.data.lights.new('l', 'SUN')); sc.collection.objects.link(l); l.parent = G
        l.rotation_euler = [math.radians(a) for a in rot]; l.data.energy = e; l.data.color = col
    sc.world = bpy.data.worlds.new('w'); sc.world.color = (0.3, 0.26, 0.24)
    return dict(rig=rig, piv=piv, G=G, rest=rest, head=head)


def _vec(a):
    from mathutils import Vector
    return Vector((float(a[0]), float(a[1]), float(a[2])))


def pose(ctx, q):
    """Pose the rig (and the weapon) from one set of joint angles."""
    import bpy
    from mathutils import Matrix
    f = frames(q, ctx['head']); r = ctx['rest']; rig = ctx['rig']
    D = {
        'upper_arm': (f['Rs'] @ r['Rs'].T, f['S'], r['S']),
        'forearm': (f['Rf'] @ r['Rf'].T, f['E'], r['E']),
        'forearm_twist': (f['Rt'] @ r['Rt'].T, f['E'], r['E']),
        'hand': (f['H'] @ r['H'].T, f['W'], r['W']),
    }
    for name in ('upper_arm', 'forearm', 'forearm_twist', 'hand'):
        Rm, p, p0 = D[name]
        d = _m4(Rm, p - Rm @ p0)
        pb = rig.pose.bones[name]
        pb.matrix = d @ pb.bone.matrix_local
        bpy.context.view_layer.update()
    s = S_HAND
    ctx['piv'].matrix_basis = _m4(f['P'] * s, f['g'])
    bpy.context.view_layer.update()
    return f


def preview(names, n=24, res=(480, 270)):
    import bpy
    from PIL import Image
    os.makedirs(OUT, exist_ok=True)
    gifs = []
    for name in names:
        head = swings.SWINGS[name]["head"]
        ctx = build(head)
        sc = bpy.context.scene
        sc.render.engine = 'CYCLES'; sc.cycles.device = 'CPU'; sc.cycles.samples = 8
        sc.cycles.use_denoising = False; sc.cycles.max_bounces = 2
        sc.render.resolution_x, sc.render.resolution_y = res
        ks = swings.keys(name)
        ts = [k[0] for k in swings.SWINGS[name]['keys']]
        qs = swings.joints(name)
        paths = []
        for i in range(n):
            u = i / (n - 1)
            pose(ctx, swings._hermite(ts, qs, u))
            sc.render.filepath = os.path.join(OUT, '%s_%03d.png' % (name, i))
            bpy.ops.render.render(write_still=True)
            paths.append(sc.render.filepath)
        ims = [Image.open(p).convert('P', palette=Image.ADAPTIVE) for p in paths]
        g = os.path.join(OUT, name + '.gif')
        ims[0].save(g, save_all=True, append_images=ims[1:], duration=50, loop=0)
        gifs.append(g)
    return gifs


if __name__ == '__main__':
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'preview':
        print(preview(sys.argv[2:]))
