"""Authored first-person swings (shape "track3d" in WeaponMovesets.SHAPES), keyframed here and previewed in Blender.

Each key gives where the grip is (camera space, metres, Godot axes: x right, y up, -z forward; the game's weapon
camera: FOV 34, grip about 1.2-1.4 m out), which way the haft points, and where the forearm should run. The haft is
given either as (angle, turn): tipped angle deg from upright (+ forward and down) in a vertical plane turned turn deg
toward the crosshair, or as ("dir", azimuth, elevation): azimuth deg from straight ahead (+ right), elevation deg
up from level. Each key's roll about the haft is solved so the striking side leads the motion and the fist's
natural forearm line is as close as it gets to the wanted one; the elbow goes on that line, so the wrist stays
straight. The motion reads after Mordhau's one-handed weapons: a wind-up that coils the weapon back, one long fast
release through the target, and a follow-through that carries on past it.

In game (MeleeCombo._track_u), the wind-up runs keys 0 -> "cock" while blending in from the last pose, the active
frames run "cock" -> "strike" (accelerating), the follow-through the rest; hits count from hit_from() on, wherever
the weapon's striking point (edge middle, spike tip) really is on screen.

Run (render needs the bpy module: pip install bpy):
  python3 swings.py                 prints every swing's literal
  python3 swings.py apply           writes them into scripts/Player/weapon_movesets.gd
  python3 swings.py check           prints, per key, where the striking point is on screen (-1..1, 0 = crosshair)
  python3 swings.py render NAME [N] renders N POV frames of one hatchet swing with the game's models (preview/)"""
import math, os, re, sys

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, 'preview')
M = os.path.join(HERE, '..', '..', '..', 'assets', 'models') + os.sep
MOVESETS = os.path.join(HERE, '..', '..', '..', 'scripts', 'Player', 'weapon_movesets.gd')
FOREARM = 0.9                         # how far out along the fist's forearm line the elbow target sits
FOV = 34.0
HAMMER = (55.0, (0.072, -0.782, -0.619))       # Offhand3D.GRIP_FIX: fist turned on the haft so the striking side is
SIDE = (-35.0, (-0.267, -0.676, -0.687))       # in line with the forearm; SIDE = the old grip (Offhand3D.HAND_YAW)
# per head: the hand on the haft (yaw relative to the model, forearm line), the striking point in the model's frame
# (Weapon3D.strike_local at scale 0.9)
HEADS = {
    "hatchet": {"hand": HAMMER, "strike": (0.163, 0.358, 0.0)},
    "maul": {"hand": HAMMER, "strike": (0.0, 0.709, 0.0)},
    "pick": {"hand": (45.0, SIDE[1]), "strike": (0.208, 0.404, 0.0),    # old grip, head turned -80 on the haft
             "back": (-0.100, 0.352, 0.0)},                             # the back spike (Weapon3D: blade_a)
}
SWINGS = {
    # Hatchet finisher: a heavy one-handed overhead. Wound up with the head back over the right shoulder, whipped
    # over the top and down into the crosshair edge first, carried on down below the view.
    "splitter": {"head": "hatchet", "cock": 0.22, "strike": 0.72, "keys": [
        (0.0, (-10, -5), (0.27, -0.14, -1.2), (0.15, -0.9, 0.42)),       # lifting out of the guard
        (0.22, (-75, -25), (0.31, -0.01, -1.18), (0.25, -0.9, 0.35)),    # wound up: up and back over the right shoulder
        (0.48, (0, 18), (0.26, 0.08, -1.25), (0.2, -0.8, 0.55)),         # over the top
        (0.65, (40, 32), (0.17, -0.1, -1.2), (0.15, -0.6, 0.78)),        # impact: head into the crosshair, edge first
        (1.0, (65, 32), (0.15, -0.4, -1.32), (0.2, -0.85, 0.5), 40),     # follow-through: on down below the view
    ]},
    # Mace (a flanged head: any side strikes, so the face barely matters, and the forearm runs where it wants).
    # Smash: the one-handed mace overhead, high right down through the centre.
    "slam": {"head": "maul", "cock": 0.24, "strike": 0.74, "keys": [
        (0.0, (-10, -5), (0.28, -0.16, -1.3), (0.15, -0.9, 0.42), 8),
        (0.24, ("dir", 158, 55), (0.36, 0.02, -1.3), (0.25, -0.9, 0.35), 8),   # up and back over the right shoulder
        (0.48, (0, 18), (0.28, 0.08, -1.35), (0.2, -0.8, 0.55), 8),      # over the top
        (0.66, (62, 24), (0.17, -0.25, -1.35), (0.15, -0.6, 0.78), 8),   # impact on the crosshair
        (1.0, (85, 26), (0.14, -0.48, -1.4), (0.2, -0.85, 0.5), 8),      # carried on down
    ]},
    # Haymaker: drawn back flat out to the right, swept level across through the crosshair to the far left.
    "wide": {"head": "maul", "cock": 0.24, "strike": 0.7, "keys": [
        (0.0, (85, 26), (0.14, -0.48, -1.4), (0.2, -0.85, 0.5), 8),          # where the smash ended
        (0.24, ("dir", 115, 20), (0.42, -0.04, -1.2), (0.2, -0.6, 0.75), 8),   # drawn back out right
        (0.45, ("dir", 60, 12), (0.33, 0.0, -1.3), (0.5, -0.5, 0.7), 8),
        (0.62, ("dir", 0, 8), (0.15, -0.04, -1.4), (0.6, -0.5, 0.6), 8),        # impact: head straight ahead
        (1.0, ("dir", -75, 10), (-0.08, -0.12, -1.3), (0.7, -0.4, 0.6), 8),     # carried through to the left
    ]},
    # Earthshaker: heaved up from the left and over the top, slammed straight down in front.
    "earthshaker": {"head": "maul", "cock": 0.25, "strike": 0.74, "keys": [
        (0.0, ("dir", -75, 10), (-0.08, -0.12, -1.3), (0.7, -0.4, 0.6), 8),   # where the haymaker ended
        (0.25, ("dir", 169, 72), (0.1, 0.15, -1.25), (0.2, -0.95, 0.2), 8),     # overhead, head tipped back
        (0.47, ("dir", 5, 85), (0.06, 0.24, -1.25), (0.15, -0.9, 0.4), 8),      # straight up
        (0.66, ("dir", 0, 5), (0.05, -0.15, -1.4), (0.15, -0.7, 0.7), 8),       # slammed down level in front
        (1.0, ("dir", 0, -20), (0.07, -0.42, -1.4), (0.2, -0.85, 0.5), 8),
    ]},
    # War pick (the spike leads; one-handed like the hatchet). Peck: high right, spiked down onto the crosshair.
    "peck": {"head": "pick", "cock": 0.2, "strike": 0.7, "keys": [
        (0.0, (-10, -5), (0.27, -0.14, -1.2), (0.15, -0.9, 0.42)),
        (0.2, (-60, -20), (0.3, 0.0, -1.2), (0.25, -0.9, 0.35)),
        (0.45, (0, 18), (0.26, 0.06, -1.25), (0.2, -0.8, 0.55)),
        (0.62, (45, 32), (0.16, -0.1, -1.2), (0.15, -0.6, 0.78)),
        (1.0, (70, 32), (0.14, -0.4, -1.3), (0.2, -0.85, 0.5), 40),
    ]},
    # Cross: a backhand. Out of the peck, drawn across to the left, then swept flat left to right so it builds
    # speed before the back spike drives in, carried on out to the right.
    "cross": {"head": "pick", "back": True, "cock": 0.24, "strike": 0.72, "keys": [
        (0.0, (70, 32), (0.14, -0.4, -1.3), (0.2, -0.85, 0.5), 40),            # where the peck ended
        (0.24, ("dir", -120, 25), (-0.18, -0.05, -1.15), (0.7, -0.5, 0.5), 40),  # drawn across to the left
        (0.45, ("dir", -60, 15), (-0.12, -0.02, -1.3), (0.6, -0.5, 0.6), 40),
        (0.62, ("dir", 0, 10), (0.0, -0.04, -1.4), (0.4, -0.6, 0.7), 40),        # back spike on the crosshair
        (1.0, ("dir", 70, 12), (0.25, -0.1, -1.3), (0.2, -0.7, 0.65), 20),       # carried out to the right
    ]},
    # Pry (pick finisher): out of the backhand, the pick drops low in front, then the spike hooks up into them and
    # rips on up and back toward you.
    "pry": {"head": "pick", "cock": 0.24, "strike": 0.72, "keys": [
        (0.0, ("dir", 70, 12), (0.25, -0.1, -1.3), (0.2, -0.7, 0.65), 20),     # where the backhand ended
        (0.24, ("dir", 10, -35), (0.1, -0.35, -1.3), (0.2, -0.6, 0.75), 20),   # dropped low, spike down in front
        (0.45, ("dir", 5, 10), (0.05, -0.15, -1.4), (0.2, -0.7, 0.6)),
        (0.62, ("dir", 0, 45), (0.05, -0.02, -1.35), (0.2, -0.8, 0.55)),       # hooked up into them
        (1.0, ("dir", 10, 80), (0.12, 0.12, -1.15), (0.2, -0.9, 0.3), 20),     # ripped up and back toward you
    ]},
}


def _rot_y(deg):
    import numpy as np
    c, s = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[c, 0, s], [0, 1, 0], [-s, 0, c]])


def _point(name):
    """The striking point in the model's frame: the edge middle / spike tip, or the back of the head."""
    hd = HEADS[SWINGS[name]["head"]]
    return hd["back"] if SWINGS[name].get("back") else hd["strike"]


def _axis(h):
    """Haft direction (toward the head) and the way its head moves when the angle grows (the vertical form)."""
    import numpy as np
    if h[0] == "dir":
        az, el = math.radians(h[1]), math.radians(h[2])
        return np.array([math.sin(az) * math.cos(el), math.sin(el), -math.cos(az) * math.cos(el)]), None
    a = math.radians(h[0])
    return (_rot_y(h[1]) @ np.array([0, math.cos(a), -math.sin(a)]),
            _rot_y(h[1]) @ np.array([0, -math.sin(a), -math.cos(a)]))


def keys(name):
    """Solve the roll about the haft at every key together (cheapest path over 4-degree steps): the striking side
    leading the motion, the fist's natural forearm line close to the wanted one with the elbow hanging below the
    fist, and the fist turning about the haft as little as it can between keys (a forearm can only roll so far:
    turning it round the haft is what reads as a twisting arm). The elbow goes on the fist's forearm line."""
    import numpy as np
    sw = SWINGS[name]
    hd = HEADS[sw["head"]]
    yaw, an = hd["hand"]
    an = np.array(an) / np.linalg.norm(an)
    side = -1.0 if sw.get("back") else 1.0         # a backhand: the back of the head leads and strikes
    reach = float(np.linalg.norm(_point(name)))
    ks = sw["keys"]
    tips = [np.array(k[2]) + _axis(k[1])[0] * reach for k in ks]
    angs = [math.radians(a) for a in range(0, 360, 4)]
    cand = []                                       # per key: (axis, [(cost, x, d)])
    for i, key in enumerate(ks):
        t, h, g, fd = key[:4]
        lw = key[4] if len(key) > 4 else 60.0      # how much the striking side leading matters (not once it's done)
        fd = np.array(fd) / np.linalg.norm(fd)
        y, lead = _axis(h)
        if lead is None:                           # the way the head is travelling here
            lead = tips[min(i + 1, len(ks) - 1)] - tips[max(i - 1, 0)]
        lead = lead - y * (lead @ y)
        lead = lead / (np.linalg.norm(lead) or 1.0)
        u = np.array([1.0, 0, 0]); u = u - y * (u @ y); u /= np.linalg.norm(u); v = np.cross(y, u)
        row = []
        for ang in angs:
            x = u * math.cos(ang) + v * math.sin(ang)
            d = np.c_[x, y, np.cross(x, y)] @ _rot_y(yaw) @ an
            c = math.degrees(math.acos(np.clip(d @ fd, -1, 1))) + lw * (1 - side * (x @ lead))
            if d[1] > -0.3:                        # the elbow hangs below the fist...
                c += 200 * (d[1] + 0.3)
            if d[2] < 0.25:                        # ... and back toward you: never out past it
                c += 200 * (0.25 - d[2])
            row.append((c, x, d))
        cand.append((y, row))

    def roll_between(y0, x0, y1, x1):
        ax = np.cross(y0, y1); sn = np.linalg.norm(ax)
        if sn > 1e-6:
            ax /= sn; a0 = math.atan2(sn, float(y0 @ y1))
            x0 = x0 * math.cos(a0) + np.cross(ax, x0) * math.sin(a0) + ax * (ax @ x0) * (1 - math.cos(a0))
        return math.degrees(math.acos(np.clip(x0 @ x1, -1, 1)))

    n = len(angs)
    best = [r[0] for r in cand[0][1]]
    back = []
    for i in range(1, len(cand)):
        y0, r0 = cand[i - 1]; y1, r1 = cand[i]
        nb, bk = [], []
        for j in range(n):
            costs = [best[k] + ROLL_KEEP * roll_between(y0, r0[k][1], y1, r1[j][1]) for k in range(n)]
            k = int(np.argmin(costs)); nb.append(costs[k] + r1[j][0]); bk.append(k)
        best = nb; back.append(bk)
    j = int(np.argmin(best)); path = [j]
    for bk in reversed(back):
        j = bk[j]; path.append(j)
    path.reverse()
    out = []
    for key, (y, row), j in zip(ks, cand, path):
        _, x, d = row[j]
        g = key[2]
        out.append({"t": key[0], "grip": list(g), "axis": [float(c) for c in y], "edge": [float(c) for c in x],
                    "elbow": [float(g[i] + d[i] * FOREARM) for i in range(3)]})
    return out


ROLL_KEEP = 1.5    # cost per degree the fist turns about the haft between keys, beyond what the haft's own turn carries
HEAD_CLEAR = 0.9  # the head never comes nearer the camera than this (m): it would clip into the player
HIT_NEAR = 0.25    # hits count once the striking point comes within this of the crosshair (x half-height of
                   # the view): up close a big enemy fills the screen, and the weapon over your head isn't touching it


def _strike_ndc(name, k):
    import numpy as np
    sp = np.array(_point(name))
    tw = math.tan(math.radians(FOV / 2))
    y = np.array(k["axis"]); x = np.array(k["edge"]); z = np.cross(x, y)
    c = np.array(k["grip"]) + np.c_[x, y, z] @ sp
    return np.array([c[0] / -c[2] / tw, c[1] / -c[2] / tw])


def hit_from(name):
    """Where hits start counting: the first point after the wind-up where the striking point, on its way in,
    comes within HIT_NEAR of the crosshair (keys sampled straight between)."""
    import numpy as np
    sw = SWINGS[name]
    ks = keys(name)
    pts = [(k["t"], _strike_ndc(name, k)) for k in ks]
    for (t0, a), (t1, b) in zip(pts, pts[1:]):
        if t1 <= sw["cock"]:
            continue
        for i in range(41):
            f = i / 40
            if np.linalg.norm(a + (b - a) * f) <= HIT_NEAR:
                return round(max(t0 + (t1 - t0) * f, sw["cock"]), 2)
    return sw["strike"]


def clearance(name):
    """Keys whose head comes nearer the camera than HEAD_CLEAR."""
    import numpy as np
    sp = np.array(_point(name))
    bad = []
    for k in keys(name):
        y = np.array(k["axis"]); x = np.array(k["edge"]); z = np.cross(x, y)
        c = np.array(k["grip"]) + np.c_[x, y, z] @ sp
        if -c[2] < HEAD_CLEAR:
            bad.append((k["t"], round(float(-c[2]), 2)))
    return bad


def check(name):
    """Where the striking point is on screen at each key (x, y: -1..1 of the half-height; 0, 0 = the crosshair)."""
    import numpy as np
    sp = np.array(_point(name))
    tw = math.tan(math.radians(FOV / 2))
    prev = None
    for k in keys(name):
        y = np.array(k["axis"]); x = np.array(k["edge"]); z = np.cross(x, y)
        c = np.array(k["grip"]) + np.c_[x, y, z] @ sp
        g = np.array(k["grip"])
        B = np.c_[x, y, z]
        roll = 0.0
        if prev is not None:
            py, px = prev[:, 1], prev[:, 0]
            ax = np.cross(py, y); sn = np.linalg.norm(ax)
            if sn > 1e-6:
                ax /= sn; a0 = math.atan2(sn, float(py @ y))
                px = px * math.cos(a0) + np.cross(ax, px) * math.sin(a0) + ax * (ax @ px) * (1 - math.cos(a0))
            roll = math.degrees(math.acos(np.clip(px @ x, -1, 1)))
        prev = B
        print("  roll %3.0f" % roll, end="")
        print("  t=%.2f  strike (%+.2f %+.2f)  grip (%+.2f %+.2f)  elbow %s" % (k["t"], c[0] / -c[2] / tw, c[1] / -c[2] / tw,
              g[0] / -g[2] / tw, g[1] / -g[2] / tw, " ".join("%+.2f" % e for e in k["elbow"])))


def gd_literal(name):
    v = lambda a: 'Vector3(%.3f, %.3f, %.3f)' % tuple(a)
    sw = SWINGS[name]
    rows = ['"track": {"cock": %.2f, "strike": %.2f, "hit": %.2f%s},' % (sw["cock"], sw["strike"], hit_from(name),
                                                                    ', "back": 1' if sw.get("back") else ''),
            '"track3d": [   # authored in tools/models/swings/swings.py: camera-space grip, haft, edge, elbow']
    for k in keys(name):
        rows.append('\t{"t": %.2f, "grip": %s, "axis": %s, "edge": %s, "elbow": %s},' % (
            k['t'], v(k['grip']), v(k['axis']), v(k['edge']), v(k['elbow'])))
    return '\n'.join(rows) + '\n],'


def apply():
    """Write every swing into its shape in weapon_movesets.gd (replacing what was there)."""
    s = open(MOVESETS).read()
    for name in SWINGS:
        m = re.search(r'\n\t"%s": \{[^\n]*\n' % re.escape(name), s)
        if not m:
            raise SystemExit("no shape " + name)
        end = s.index('\n\t},', m.end())
        body = s[m.end():end]
        body = re.sub(r'\t\t"track": \{[^\n]*\n', '', body)
        body = re.sub(r'\t\t"track3d": \[.*?\n\t\t\],(\n|$)', '', body + '\n', flags=re.S)
        lit = ''.join('\t\t' + l + '\n' for l in gd_literal(name).split('\n'))
        s = s[:m.end()] + body.rstrip('\n') + '\n' + lit.rstrip('\n') + s[end:]
    open(MOVESETS, 'w').write(s)


def render(name, N):
    import bpy
    if SWINGS[name]["head"] != "hatchet":
        raise SystemExit("render: hatchet swings only (the preview rig has the short haft)")
    HAND_YAW = HEADS["hatchet"]["hand"][0]
    from mathutils import Vector, Matrix, Quaternion
    KEYS = keys(name)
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
    cmd = sys.argv[1] if len(sys.argv) > 1 else ''
    if cmd == 'render':
        render(sys.argv[2], int(sys.argv[3]) if len(sys.argv) > 3 else 9)
    elif cmd == 'apply':
        apply()
    elif cmd == 'check':
        for n in (sys.argv[2:] or SWINGS):
            print(n, "head too near the camera at %s" % clearance(n) if clearance(n) else ""); check(n)
    else:
        for n in SWINGS:
            print(n); print(gd_literal(n))
