"""The Grappler's gloves, modelled in Blender (the bpy module) after Drayton's reference: a rusted winch gauntlet
on a dark riveted leather glove, a caged copper coil drum on the forearm, a torn leather cuff with buckles and a
hanging chain, and the claw hook (two crescent claws on a riveted hub, a ribbed shaft and the cable back to the drum).

The glove itself is one sculpted piece: palm, fingers (each its own length, thickness and knuckle), thumb and cuff are
fused by a voxel remesh and smoothed, so the fingers grow out of the hand and nothing floats. The hard parts (knuckle
plates, rivets, collars, cage, rail, spring, bolts) are bevelled and seated on that surface.

Same hand space and node layout as hands_rig.py (the game's Offhand3D poses them the same way):
  hand_grappler_l.glb  HandL > Fist (open launcher hand and the whole launcher forearm), Hook_<type> (the docked
                       hook for each hook item: claw, harpoon, snare, grapnel; the game shows the equipped one)
  hand_grappler_r.glb  HandR > Fist (the fist round the weapon's grip), Forearm (past the wrist, pivoting there)
Grip along +Y through the origin, knuckles +Z, back of the hand +X, forearm along ARM_D from WRIST.

Run: python3.11 grappler_blend.py [OUT_DIR]   (needs: pip install bpy; numpy and Pillow)"""
import math
import os
import sys

import numpy as np
import bpy
import bmesh
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import glb_kit                                     # noqa: E402
from glb_kit import Mesh, Node, write_glb          # noqa: E402
import hands_rig as hr                             # noqa: E402

HOOK_SCALE = 0.8
# the docked hook for each hook item (ItemDB.HOOKS) besides the claw: hook_options.py functions, picked by Drayton
HOOK_MODELS = {'harpoon': 'harpoon_whaler', 'snare': 'snare_fork', 'grapnel': 'grapnel_anchor'}
OUT = 0.0035                     # outline width, as the other hands
ARM_D = hr.ARM_D
WRIST = hr.WRIST
RG = hr.RG


# ------------------------------------------------------------------ materials (finely drawn, filtered)
def materials():
    M = {}
    M['leather'] = hr._mat('g_leather', ['#4a3426', '#5a4030', '#3a2a20', '#62482f'], None, 121, rough=0.7)
    M['leather_w'] = hr._mat('g_leather_dark', ['#241a16', '#2e221c', '#3a2a22', '#1c1410'], None, 128, rough=0.6)
    M['iron'] = hr._rust('g_iron', 129, amount=0.4)
    M['iron2'] = hr._rust('g_iron_heavy', 130, amount=0.62)
    M['steel'] = hr._mat('g_edge', ['#d0d4dc', '#aeb2bc', '#e6eaf0'], None, 131, size=4, rough=0.2, metal=0.9)
    M['brass'] = hr._rust('g_brass', 132, base=('#a8884a', '#c8a85a', '#806838'), rust=('#6a4a24', '#5a3a1e', '#7a5428'),
                          amount=0.3, rough=0.35, metal=0.7)
    M['copper'] = hr._mat('g_copper', ['#c87c3e', '#a8602e', '#d89450', '#8a4e26'], None, 133, size=8, rough=0.35, metal=0.6)
    M['core'] = hr._mat('g_core', ['#1c1412', '#241a16'], None, 134, rough=0.8)
    M['strap'] = hr._mat('g_strap', ['#1e1614', '#2a1e1a', '#16100e'], None, 135, rough=0.8)
    M['cable'] = hr._mat('g_cable', ['#d4a050', '#b88a40'], None, 136, size=4, rough=0.3, metal=0.7)
    M['rope'] = hr._mat('g_rope', ['#8a6a40', '#6a5030', '#9a7a4a', '#5a4428'], None, 138, size=4, rough=0.9)
    M['cloth'] = hr._mat('g_cloth', ['#3a302c', '#2e2624', '#463a34'], None, 137, cluster=2, rough=0.95)
    return M


# ------------------------------------------------------------------ Blender helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def new_obj(name, bm, mat_names):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for n in mat_names:
        m = bpy.data.materials.get(n) or bpy.data.materials.new(n)
        ob.data.materials.append(m)
    return ob


def V(p):
    return Vector((float(p[0]), float(p[1]), float(p[2])))


def frame(d, up=(0.0, 1.0, 0.0)):
    d = np.asarray(d, float); d = d / np.linalg.norm(d)
    u = np.cross(d, up)
    if np.linalg.norm(u) < 1e-6:
        u = np.cross(d, (1.0, 0, 0))
    u /= np.linalg.norm(u); v = np.cross(u, d)
    return d, u, v


def tube(bm, path, radii, sides=8, mat=0, caps=True, flat=1.0, up=None, twist=0.0):
    """A tube along path (points) with per-point radii; flat squashes the section along the second axis."""
    path = [np.asarray(p, float) for p in path]
    rings = []
    prev_u = None
    for i, p in enumerate(path):
        if i == 0:
            d = path[1] - path[0]
        elif i == len(path) - 1:
            d = path[-1] - path[-2]
        else:
            d = path[i + 1] - path[i - 1]
        d = d / np.linalg.norm(d)
        if prev_u is None:
            ref = np.asarray(up, float) if up is not None else (np.array([0, 1.0, 0]) if abs(d[1]) < 0.9 else np.array([1.0, 0, 0]))
            u = np.cross(d, ref)
        else:
            u = prev_u - d * np.dot(prev_u, d)
        u /= np.linalg.norm(u); prev_u = u
        v = np.cross(d, u)
        r = radii[i]
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides + twist
            ring.append(bm.verts.new(V(p + r * (math.cos(a) * u + flat * math.sin(a) * v))))
        rings.append(ring)
    faces = []
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            f = bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
            f.material_index = mat; faces.append(f)
    if caps:
        for ring, rev in ((rings[0], True), (rings[-1], False)):
            f = bm.faces.new(list(reversed(ring)) if rev else ring)
            f.material_index = mat; faces.append(f)
    return rings


def lathe(bm, axis_p, axis_d, profile, sides=16, mat=0, cap0=True, cap1=True, flat=1.0, phase=0.0):
    """profile: [(radius, s)] along axis_d from axis_p."""
    d, u, v = frame(axis_d)
    p0 = np.asarray(axis_p, float)
    pts = [p0 + d * s for r, s in profile]
    return tube(bm, pts, [r for r, s in profile], sides=sides, mat=mat, caps=False, flat=flat,
                up=np.cross(d, u) if False else None, twist=phase) if False else _lathe_rings(bm, p0, d, u, v, profile, sides, mat, cap0, cap1, flat, phase)


def _lathe_rings(bm, p0, d, u, v, profile, sides, mat, cap0, cap1, flat, phase):
    rings = []
    for r, s in profile:
        ring = []
        for k in range(sides):
            a = 2 * math.pi * k / sides + phase
            ring.append(bm.verts.new(V(p0 + d * s + r * (math.cos(a) * u + flat * math.sin(a) * v))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            f = bm.faces.new((rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]))
            f.material_index = mat
    if cap0:
        f = bm.faces.new(list(reversed(rings[0]))); f.material_index = mat
    if cap1:
        f = bm.faces.new(rings[-1]); f.material_index = mat
    return rings


def box(bm, size, mtx, mat=0):
    r = bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix(mtx) @ Matrix.Diagonal((*size, 1.0)))
    for f in {f for v in r['verts'] for f in v.link_faces}:
        f.material_index = mat
    return r['verts']


def sphere(bm, r, c, mat=0, seg=10, rings=6, squash=(1, 1, 1)):
    res = bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r,
                                    matrix=Matrix.Translation(V(c)) @ Matrix.Diagonal((*squash, 1.0)))
    for f in {f for v in res['verts'] for f in v.link_faces}:
        f.material_index = mat
    return res['verts']


def mtx_axes(x, y, z, o):
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, y, z, o
    return m.tolist()


def add_mod(ob, kind, **kw):
    md = ob.modifiers.new(kind.lower(), kind)
    for k, v in kw.items():
        setattr(md, k, v)
    return md


def apply_all(ob):
    bpy.context.view_layer.objects.active = ob
    for md in list(ob.modifiers):
        bpy.ops.object.modifier_apply(modifier=md.name)


def bevel(ob, w, seg=2, angle=40):
    md = add_mod(ob, 'BEVEL', width=w, segments=seg, limit_method='ANGLE')
    md.angle_limit = math.radians(angle)
    return md


def smooth_shade(ob, angle=50):
    for p in ob.data.polygons:
        p.use_smooth = True
    try:
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.shade_auto_smooth(angle=math.radians(angle))
    except Exception:
        pass


# ------------------------------------------------------------------ the glove (one sculpted piece)
# per finger: y at the knuckle, thickness, segment lengths (FINGERS proportions, gloved a little fuller)
OPEN = (
    (0.031, 0.0225, (0.064, 0.038, 0.030), (30, 40, 30), 0.004),
    (0.009, 0.0235, (0.071, 0.045, 0.031), (26, 42, 32), 0.0),
    (-0.013, 0.0222, (0.066, 0.042, 0.030), (30, 46, 34), -0.003),
    (-0.033, 0.0192, (0.052, 0.031, 0.027), (38, 50, 38), -0.007),
)
KNUCKLE_Z = (0.040, 0.043, 0.041, 0.034)
BACK_X = RG + 0.034                    # top of the back of the hand at the knuckles


def finger_chain(y, z0, lens, bends, spread, x0):
    """Joints of a relaxed finger from its knuckle: each segment bends further toward the palm (-X)."""
    p = np.array([x0, y, z0]); pts = [p]; ang = 0.0
    for L, b in zip(lens, bends):
        ang += math.radians(b)
        d = np.array([-math.sin(ang), spread, math.cos(ang)]); d /= np.linalg.norm(d)
        p = p + d * L; pts.append(p)
    return pts


def fist_chain(y, wy, lens, a0, r0, R, dy):
    """The FINGERS curl round the weapon's grip (hands_rig._fingers)."""
    a0 = math.radians(a0)
    pts = [np.array([r0 * math.cos(a0), y, r0 * math.sin(a0)])]
    for k, L in enumerate(lens):
        rr = R - 0.003 * (k == 2)
        ang = min(hr._wrap(pts[-1], L, rr), math.radians(300))
        pts.append(np.array([rr * math.cos(ang), y + dy * (k + 1), rr * math.sin(ang)]))
    return pts


def palm(bm, cx, grow=1.0):
    """The body of the hand: a domed superellipse loft from the wrist (-Z) to the knuckles (+Z)."""
    n = 20
    lv = [(-0.06, 0.031, 0.0175), (-0.035, 0.038, 0.0195), (-0.005, 0.0445, 0.0205), (0.022, 0.047, 0.0195),
          (0.038, 0.046, 0.016)]
    rings = []
    for z, hw, ht in lv:
        ring = []
        for k in range(n):
            a = 2 * math.pi * k / n
            c, s = math.cos(a), math.sin(a)
            yy = np.sign(c) * abs(c) ** 0.7 * hw * grow
            xx = np.sign(s) * abs(s) ** 0.8 * ht * grow
            ring.append(bm.verts.new(V((cx + xx, yy, z))))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(n):
            bm.faces.new((rings[i][k], rings[i][(k + 1) % n], rings[i + 1][(k + 1) % n], rings[i + 1][k]))
    bm.faces.new(list(reversed(rings[0]))); bm.faces.new(rings[-1])


def finger_tubes(bm, pts, wy):
    r = wy / 2
    rs = [r * 1.08, r * 0.98, r * 0.9, r * 0.78]
    # a rounded tip: one more short point
    d = pts[-1] - pts[-2]; d /= np.linalg.norm(d)
    path = [pts[0] - (pts[1] - pts[0]) * 0.15]
    rad = [r * 1.0]
    for i in range(3):
        a, b = pts[i], pts[i + 1]
        path += [a + (b - a) * 0.12, a + (b - a) * 0.5]
        rad += [rs[i] * 1.06, (rs[i] + rs[i + 1]) / 2 * 0.95]
    path += [pts[-1], pts[-1] + d * r * 0.45, pts[-1] + d * r * 0.8]
    rad += [rs[3], rs[3] * 0.8, rs[3] * 0.35]
    tube(bm, path, rad, sides=10)


def thumb_pts(fist):
    """The thumb's joints: its root at the heel of the hand, then two segments."""
    cx = RG + 0.016
    if fist:
        return [np.array(p) for p in ((RG + 0.016, 0.03, -0.04), (0.012, 0.05, -0.046), (-0.016, 0.053, -0.036),
                                      (-0.037, 0.047, -0.013))]
    return [np.array(p) for p in ((cx - 0.004, 0.032, -0.038), (cx - 0.012, 0.058, -0.012), (cx - 0.022, 0.066, 0.016),
                                  (cx - 0.034, 0.062, 0.038))]


def glove_body(fist, cuff_len):
    """The leather glove as one fused mesh (voxel remeshed)."""
    bm = bmesh.new()
    cx = RG + 0.016
    palm(bm, cx)
    joints = []
    if fist:
        for y, wy, lens, a0, r0, R, dy in hr.FINGERS:
            pts = fist_chain(y, wy, lens, a0, r0, R, dy)
            finger_tubes(bm, pts, wy * 1.06)
            joints.append(pts)
    else:
        for (y, wy, lens, bends, spread), kz in zip(OPEN, KNUCKLE_Z):
            pts = finger_chain(y, kz, lens, bends, spread, cx + 0.004)
            finger_tubes(bm, pts, wy)
            joints.append(pts)
    # the thumb: a fleshy root at the heel of the hand, then two segments
    th = thumb_pts(fist)
    sphere(bm, 0.019, th[0] + np.array([0.0, -0.004, 0.006]), squash=(0.8, 1.0, 1.25))
    tube(bm, [th[0], th[0] + (th[1] - th[0]) * 0.5, th[1], th[1] + (th[2] - th[1]) * 0.5, th[2],
              th[2] + (th[3] - th[2]) * 0.5, th[3], th[3] + (th[3] - th[2]) * 0.3],
         [0.016, 0.0145, 0.0135, 0.0128, 0.0122, 0.0112, 0.0098, 0.005], sides=10)
    joints.append(th)
    # the wrist and the glove's cuff, flowing back along the forearm
    d, u, v = frame(ARM_D)
    w = WRIST
    lathe(bm, w, ARM_D, [(0.03, -0.03), (0.034, 0.0), (0.038, 0.02), (0.041, cuff_len)], sides=16)
    ob = new_obj('glove', bm, ['leather_w'])
    add_mod(ob, 'REMESH', mode='VOXEL', voxel_size=0.0016, adaptivity=0.0)
    add_mod(ob, 'SMOOTH', factor=0.8, iterations=6)
    apply_all(ob)
    add_mod(ob, 'DECIMATE', ratio=0.075)
    apply_all(ob)
    smooth_shade(ob, 70)
    return ob, joints


# ------------------------------------------------------------------ surface helpers
class Surface:
    def __init__(self, ob):
        dg = bpy.context.evaluated_depsgraph_get()
        self.bvh = BVHTree.FromObject(ob, dg)

    def near(self, p):
        loc, nrm, idx, dist = self.bvh.find_nearest(V(p))
        return np.array(loc), np.array(nrm)

    def ray(self, p, d, far=0.2):
        loc, nrm, idx, dist = self.bvh.ray_cast(V(p), V(d), far)
        return (np.array(loc), np.array(nrm)) if loc is not None else (None, None)


def rivet(bm, surf, p, r=0.0034, mat=0, sink=0.35):
    """A domed rivet seated on the surface nearest p."""
    loc, n = surf.near(p)
    c = loc - n * r * sink
    d, u, v = frame(n)
    res = bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=5, radius=r,
                                    matrix=Matrix(mtx_axes(u, v, d * 0.7, c)))
    for f in {f for vv in res['verts'] for f in vv.link_faces}:
        f.material_index = mat


def plate_on(surf, ys, zs, lift, thick, cx, mat_idx, bm, curl=0.0):
    """A plate shaped to the back of the glove: a grid over (y, z), each point projected down (-X) onto the glove
    and lifted by `lift`, then given thickness. Returns nothing (adds to bm)."""
    top, bot = [], []
    for z in zs:
        rt, rb = [], []
        for y in ys:
            loc, n = surf.ray(np.array([cx + 0.1, y, z]), (-1, 0, 0), 0.3)
            if loc is None:
                loc, n = surf.near(np.array([cx, y, z]))
            rt.append(bm.verts.new(V(loc + n * (lift + thick))))
            rb.append(bm.verts.new(V(loc + n * lift)))
        top.append(rt); bot.append(rb)
    ny, nz = len(ys), len(zs)
    for i in range(nz - 1):
        for j in range(ny - 1):
            f = bm.faces.new((top[i][j], top[i + 1][j], top[i + 1][j + 1], top[i][j + 1])); f.material_index = mat_idx
            f = bm.faces.new((bot[i][j], bot[i][j + 1], bot[i + 1][j + 1], bot[i + 1][j])); f.material_index = mat_idx
    for i in range(nz - 1):                                 # sides
        for g, j in ((top, 0), (top, ny - 1)):
            a, b, c, d_ = top[i][j], top[i + 1][j], bot[i + 1][j], bot[i][j]
            f = bm.faces.new((a, d_, c, b) if j == 0 else (a, b, c, d_)); f.material_index = mat_idx
    for j in range(ny - 1):
        for i, rev in ((0, False), (nz - 1, True)):
            a, b, c, d_ = top[i][j], top[i][j + 1], bot[i][j + 1], bot[i][j]
            f = bm.faces.new((a, b, c, d_) if not rev else (a, d_, c, b)); f.material_index = mat_idx


# ------------------------------------------------------------------ the claw hook (after the reference)
def claw_hook(base, fwd, up):
    """The docked claw hook: a cable eye, a ribbed brass-banded shaft, a riveted hub with a brass pivot cap, and two
    crescent claws sweeping out from the hub and curling back, their inner edges bright steel."""
    base, fwd, up = (np.asarray(x, float) for x in (base, fwd, up))
    fwd /= np.linalg.norm(fwd); up /= np.linalg.norm(up)
    side = np.cross(fwd, up)
    bm = bmesh.new()
    IR, I2, BR, ST = 0, 1, 2, 3
    hub = base + fwd * 0.052
    # cable eye and socket
    eye = base - fwd * 0.012
    res = bmesh.ops.create_circle(bm, segments=10, radius=0.0075, matrix=Matrix(mtx_axes(fwd, side, up, eye)))
    ring = res['verts']
    tube(bm, [eye - fwd * 0.004 + up * 0.0, eye + fwd * 0.004], [0.0, 0.0], sides=3)
    bm.verts.ensure_lookup_table()
    for v in ring:
        bm.verts.remove(v)
    pts = [eye + 0.0075 * (math.cos(a) * fwd + math.sin(a) * up) for a in np.linspace(0, 2 * math.pi, 13)]
    tube(bm, pts, [0.0022] * 13, sides=6, mat=I2, caps=False)
    tube(bm, [base - fwd * 0.004, base + fwd * 0.012], [0.0065, 0.0072], sides=10, mat=I2)          # socket
    # the shaft: a dark core with brass bands (the threaded grip of the reference)
    tube(bm, [base + fwd * 0.012, hub - fwd * 0.008], [0.0045, 0.0045], sides=8, mat=IR)
    for k in range(3):
        q = base + fwd * (0.018 + 0.0085 * k)
        tube(bm, [q, q + fwd * 0.0042], [0.0063, 0.0063], sides=10, mat=BR)
    tube(bm, [hub - fwd * 0.014, hub - fwd * 0.006], [0.0062, 0.009], sides=10, mat=IR)            # collar
    # the hub: a short drum across the claws' plane, a brass cap and pin on each face
    tube(bm, [hub - side * 0.0085, hub + side * 0.0085], [0.0135, 0.0135], sides=14, mat=IR)
    for s in (-1, 1):
        c0 = hub + side * s * 0.0085
        tube(bm, [c0, c0 + side * s * 0.0035], [0.0105, 0.008], sides=14, mat=BR)
        tube(bm, [c0 + side * s * 0.0035, c0 + side * s * 0.006], [0.0042, 0.0028], sides=8, mat=ST)
    # the claws: crescents in the (fwd, up) plane, thin across (side), sharp, curling back toward the shaft
    for s in (-1, 1):
        outer, inner = [], []
        N = 22
        for k in range(N + 1):
            t = k / N
            a = math.radians(-10 + 205 * t)                     # sweeps forward, out and round, then back
            R = 0.052 + 0.012 * math.sin(math.pi * t * 0.9)
            c = hub + fwd * 0.018 + up * s * 0.006
            p = c + R * (math.cos(math.radians(90) - a) * fwd * 0.82 + math.sin(math.radians(90) - a) * 0 * fwd
                         ) if False else c + R * (math.sin(a) * fwd * 0.75 * (1 - 0.35 * t) + (1 - math.cos(a)) * 0.55 * up * s)
            p = p - fwd * 0.034 * t ** 1.6                       # the tip curls back toward the shaft
            w = 0.024 * (1 - t) ** 0.85 * (0.75 + 0.6 * math.sin(math.pi * min(1, t * 1.6)))
            w = max(w, 0.0006)
            outer.append(p); inner.append(None)
            inner[-1] = w
        # in-plane normal of the curve (pointing away from the hub side) -> outer edge, inner edge
        th = 0.0042
        rings = []
        for k in range(N + 1):
            p = outer[k]
            d = (outer[min(k + 1, N)] - outer[max(k - 1, 0)]); d /= np.linalg.norm(d)
            nrm = np.cross(side, d) * s                         # in plane, perpendicular to the curve
            if np.dot(nrm, p - hub) < 0:
                nrm = -nrm
            w = inner[k]
            o = p + nrm * w * 0.35                                # outer spine
            i_ = p - nrm * w * 0.65                               # inner, sharpened edge
            mid = (o + i_) / 2
            tk = th * (1 - (k / N) ** 2 * 0.8)
            rings.append([bm.verts.new(V(o + side * tk)), bm.verts.new(V(o - side * tk)),
                          bm.verts.new(V(mid - side * tk * 0.7)), bm.verts.new(V(i_)),
                          bm.verts.new(V(mid + side * tk * 0.7))])
        for k in range(N):
            a, b = rings[k], rings[k + 1]
            for j in range(5):
                j2 = (j + 1) % 5
                f = bm.faces.new((a[j], a[j2], b[j2], b[j]))
                f.material_index = ST if j in (2, 3) else I2
        f = bm.faces.new(list(reversed(rings[0]))); f.material_index = I2
        f = bm.faces.new(rings[-1]); f.material_index = ST
        # a root collar where the claw leaves the hub, and two brass rivets on the claw's face
        tube(bm, [outer[0] - fwd * 0.004, outer[0] + (outer[2] - outer[0]) * 0.6], [0.008, 0.0072], sides=10, mat=IR)
        for k in (5, 10):
            for sd in (-1, 1):
                c = outer[k] + side * sd * 0.0034
                sphere(bm, 0.0026, c, mat=BR, seg=8, rings=4, squash=(1, 1, 1))
    for vv in bm.verts:                                     # docked: the claws end about at the knuckles
        vv.co = V(base) + (vv.co - V(base)) * HOOK_SCALE
    ob = new_obj('hook', bm, ['iron', 'iron2', 'brass', 'steel'])
    bpy.context.view_layer.objects.active = ob
    smooth_shade(ob, 40)
    return ob


# ------------------------------------------------------------------ the launcher forearm
def launcher(surf, w, mats_order):
    """Collars, the copper coil drum and its cage, the tension rail and spring, the side hub bolt, the threaded rod."""
    d, u, v = frame(ARM_D)
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    idx = {n: i for i, n in enumerate(mats_order)}
    bm = bmesh.new()
    P = lambda s, r=0.0, a=0.0: w + d * s + r * (math.cos(a) * back + math.sin(a) * side)
    # front collar (two stepped rings), the drum core and its flanges, the rear collar
    lathe(bm, w, ARM_D, [(0.046, 0.036), (0.052, 0.038), (0.054, 0.05), (0.052, 0.062), (0.047, 0.064)], sides=24,
          mat=idx['iron'])
    lathe(bm, w, ARM_D, [(0.04, 0.062), (0.04, 0.192)], sides=24, mat=idx['core'], cap0=False, cap1=False)
    for s0 in (0.064, 0.186):
        lathe(bm, w, ARM_D, [(0.04, s0), (0.05, s0), (0.05, s0 + 0.006), (0.04, s0 + 0.006)], sides=24,
              mat=idx['iron2'], cap0=False, cap1=False)
    lathe(bm, w, ARM_D, [(0.047, 0.19), (0.055, 0.193), (0.057, 0.205), (0.057, 0.222), (0.05, 0.226)], sides=24,
          mat=idx['iron2'])
    # the coil: copper wire wound round the drum
    turns, s0, s1, rc = 19, 0.072, 0.184, 0.0432
    n = turns * 16
    pts = [P(s0 + (s1 - s0) * k / n, rc, 2 * math.pi * turns * k / n) for k in range(n + 1)]
    coil = bmesh.new()
    tube(coil, pts, [0.0029] * len(pts), sides=5, mat=idx['copper'])
    # the cage: four flat bars between the collars, each bolted at both ends
    for a in (0.35, 1.95, 3.55, 5.0):
        for (sa, sb) in ((0.058, 0.196),):
            pa, pb = P(sa, 0.0565, a), P(sb, 0.0565, a)
            nr = math.cos(a) * back + math.sin(a) * side
            tg = np.cross(d, nr)
            box(bm, (0.009, 0.004, np.linalg.norm(pb - pa)), mtx_axes(tg, nr, d, (pa + pb) / 2), mat=idx['iron'])
            for p in (pa + d * 0.006, pb - d * 0.006):
                tube(bm, [p + nr * 0.001, p + nr * 0.0045], [0.0033, 0.0028], sides=6, mat=idx['brass'])
    # the tension rail along the top on two posts, a coiled spring at its rear end
    r0, r1 = P(0.04, 0.074), P(0.215, 0.074)
    tube(bm, [r0, r1], [0.0048, 0.0048], sides=8, mat=idx['iron'])
    for p in (r0 + d * 0.012, r1 - d * 0.012):
        tube(bm, [p - back * 0.024, p], [0.0042, 0.0042], sides=6, mat=idx['iron'])
    sp0 = r1 - d * 0.004
    nsp = 7 * 12
    sp = [sp0 + back * (0.003 + 0.022 * k / nsp) + 0.0055 * (math.cos(2 * math.pi * 7 * k / nsp) * d +
                                                               math.sin(2 * math.pi * 7 * k / nsp) * side)
          for k in range(nsp + 1)]
    tube(bm, sp, [0.0015] * len(sp), sides=5, mat=idx['brass'])
    tube(bm, [sp0 + back * 0.025, sp0 + back * 0.03], [0.0035, 0.003], sides=6, mat=idx['brass'])
    # the threaded rod standing off the front collar, with its nut (the reference's brass screw)
    tr = P(0.05, 0.054, -0.55)
    nr = math.cos(-0.55) * back + math.sin(-0.55) * side
    tube(bm, [tr, tr + nr * 0.03], [0.0034, 0.0034], sides=8, mat=idx['brass'])
    for k in range(5):
        q = tr + nr * (0.006 + 0.004 * k)
        tube(bm, [q, q + nr * 0.002], [0.0044, 0.0044], sides=8, mat=idx['brass'])
    tube(bm, [tr + nr * 0.012, tr + nr * 0.019], [0.0072, 0.0072], sides=6, mat=idx['iron2'])
    # the big hub bolt on the drum's thumb side, with a brass dome (the reference's front bolt)
    hb = P(0.05, 0.054, 1.35)
    nr = math.cos(1.35) * back + math.sin(1.35) * side
    tube(bm, [hb - nr * 0.002, hb + nr * 0.009], [0.017, 0.016], sides=8, mat=idx['iron2'])
    sphere(bm, 0.011, hb + nr * 0.009, mat=idx['brass'], seg=12, rings=6, squash=(1, 1, 1))
    # bolts round the front collar
    for a in np.linspace(0, 2 * math.pi, 8, endpoint=False):
        nr = math.cos(a) * back + math.sin(a) * side
        p = P(0.05, 0.054, a)
        tube(bm, [p - nr * 0.001, p + nr * 0.004], [0.004, 0.0036], sides=6, mat=idx['brass'])
    ob = new_obj('launcher', bm, mats_order)
    bevel(ob, 0.0012, 1, 35)
    apply_all(ob)
    smooth_shade(ob, 35)
    oc = new_obj('coil', coil, mats_order)
    smooth_shade(oc, 80)
    return [ob, oc]


def cuff_and_sleeve(w, s_cuff, mats_order, long_sleeve=True, chain=True):
    """The torn leather cuff flaring toward the elbow, its buckled straps, a chain looped under it, the laced bracer
    and the bunched shirt sleeve."""
    d, u, v = frame(ARM_D)
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    idx = {n: i for i, n in enumerate(mats_order)}
    P = lambda s, r=0.0, a=0.0: w + d * s + r * (math.cos(a) * back + math.sin(a) * side)
    bm = bmesh.new()
    # the cuff: a flared leather tube whose rear edge is torn into uneven tabs
    nside = 28
    rng = np.random.default_rng(7)
    tear = 0.012 + 0.016 * rng.random(nside)
    tear = np.where(np.arange(nside) % 2 == 0, tear, tear * 0.35)
    prof = [(0.056, 0.0), (0.06, 0.03), (0.066, 0.07), (0.074, 0.11)]
    rings = []
    for r, s in prof:
        rings.append([bm.verts.new(V(P(s_cuff + s, r * (1 + 0.03 * math.sin(3 * a + s * 40)), a)))
                      for a in np.linspace(0, 2 * math.pi, nside, endpoint=False)])
    rings.append([bm.verts.new(V(P(s_cuff + 0.11 + tear[k], 0.077 + 0.004 * rng.random(), a)))
                  for k, a in enumerate(np.linspace(0, 2 * math.pi, nside, endpoint=False))])
    for i in range(len(rings) - 1):
        for k in range(nside):
            f = bm.faces.new((rings[i][k], rings[i][(k + 1) % nside], rings[i + 1][(k + 1) % nside], rings[i + 1][k]))
            f.material_index = idx['leather_w']
    # the straps with their brass buckles
    for k, s0 in enumerate((0.022, 0.07)):
        rr = 0.0615 + 0.008 * k
        lathe(bm, w, ARM_D, [(rr, s_cuff + s0), (rr + 0.0025, s_cuff + s0 + 0.002), (rr + 0.0025, s_cuff + s0 + 0.013),
                             (rr, s_cuff + s0 + 0.015)], sides=24, mat=idx['strap'], cap0=False, cap1=False)
        bp = P(s_cuff + s0 + 0.0075, rr + 0.004, 0.4)
        nr = math.cos(0.4) * back + math.sin(0.4) * side
        tg = np.cross(d, nr)
        # a buckle frame: four bars round a hole
        for off, sz in ((tg * 0.009, (0.003, 0.003, 0.022)), (-tg * 0.009, (0.003, 0.003, 0.022)),
                        (d * 0.0095, (0.021, 0.003, 0.003)), (-d * 0.0095, (0.021, 0.003, 0.003))):
            box(bm, sz, mtx_axes(tg, nr, d, bp + off), mat=idx['brass'])
        tube(bm, [bp - tg * 0.008, bp + tg * 0.004], [0.0012, 0.0012], sides=4, mat=idx['brass'])  # tongue
    if chain:
        # a chain looped from the cuff's underside
        ca, cb = P(s_cuff + 0.025, 0.063, math.pi + 0.5), P(s_cuff + 0.1, 0.072, math.pi - 0.6)
        sag = -back * 0.07
        nl = 11
        cpts = [ca + (cb - ca) * t + sag * 4 * t * (1 - t) for t in np.linspace(0, 1, nl + 1)]
        for k in range(nl):
            p, q = cpts[k], cpts[k + 1]
            dd = q - p; L = np.linalg.norm(dd); dd /= L
            uu = np.cross(dd, side if k % 2 else back); uu /= np.linalg.norm(uu)
            c = (p + q) / 2
            lp = [c + dd * (L * 0.62 * math.cos(t)) + uu * (L * 0.36 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 11)]
            tube(bm, lp, [0.0019] * 11, sides=5, mat=idx['iron2'], caps=False)
    # the laced bracer under the cuff and up the forearm, then the shirt sleeve, pushed up and bunched
    b0, b1 = s_cuff + 0.1, s_cuff + 0.32
    lathe(bm, w, ARM_D, [(0.062, b0 - 0.02), (0.064, b0 + 0.05), (0.068, b1 - 0.04), (0.069, b1)], sides=24,
          mat=idx['leather'], cap0=False, cap1=False)
    lace = [P(b0 + 0.03 + (b1 - b0 - 0.06) * k / 10, 0.0675, 1.45 + (0.14 if k % 2 else -0.14)) for k in range(11)]

    if long_sleeve:
        sl = []
        for k in range(14):
            s = b1 - 0.01 + k * 0.06
            r = 0.074 + 0.006 * math.sin(k * 2.1) + (0.012 if k == 0 else 0.0)
            sl.append((r, s))
        lathe(bm, w, ARM_D, sl, sides=20, mat=idx['cloth'], cap0=False, cap1=True)
    ob = new_obj('cuff', bm, mats_order)
    smooth_shade(ob, 45)
    return ob


# ------------------------------------------------------------------ build and export
def to_mesh(obs, name, M, mats_order, uv_scale_obs=None):
    """Blender objects -> one glb_kit Mesh (positions, per-corner UVs at the shared texel density, smooth normals)."""
    m = Mesh(name, outline=OUT, smooth=True)
    for ob in obs:
        bpy.context.view_layer.objects.active = ob
        for o in bpy.context.scene.objects:
            o.select_set(o == ob)
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='SELECT')
        bpy.ops.uv.smart_project(angle_limit=math.radians(55), island_margin=0.002, scale_to_bounds=False)
        bpy.ops.uv.average_islands_scale()
        bpy.ops.object.mode_set(mode='OBJECT')
        me = ob.data
        me.calc_loop_triangles()
        print('  tris', ob.name, len(me.loop_triangles))
        uvl = me.uv_layers.active.data
        # world-size the UVs: total 3D area vs total UV area
        A = sum(t.area for t in me.loop_triangles)
        a = 0.0
        for t in me.loop_triangles:
            p = [np.array(uvl[li].uv) for li in t.loops]
            a += abs(np.cross(p[1] - p[0], p[2] - p[0])) / 2
        k = math.sqrt(A / max(a, 1e-12))
        mw = ob.matrix_world
        for t in me.loop_triangles:
            matname = ob.material_slots[t.material_index].name if ob.material_slots else mats_order[0]
            mat = M[matname]
            sc = k * glb_kit.PX_PER_M / mat.tw
            vs = [np.array(mw @ me.vertices[vi].co) for vi in t.vertices]
            uvs = [tuple(np.array(uvl[li].uv) * sc) for li in t.loops]
            m.tri(mat, vs[0], vs[1], vs[2], uvs[0], uvs[1], uvs[2])
    return m


def hand_shell(fist, mats, idx, gtop=None):
    """One pose of the left glove with its hard parts: knuckle plates, rivets and the hook's guide saddle.
    fist=False: the relaxed open hand (hook docked); True: closed round the rope (hook out)."""
    glove, joints = glove_body(fist, 0.07)
    surf = Surface(glove)
    cx = RG + 0.016
    bm = bmesh.new()
    plate_on(surf, np.linspace(-0.042, 0.04, 9), np.linspace(0.02, 0.046, 4), 0.0015, 0.0045, cx, idx['iron'], bm)
    plate_on(surf, np.linspace(-0.038, 0.036, 9), np.linspace(-0.004, 0.016, 3), 0.0015, 0.004, cx, idx['iron2'], bm)
    plate_on(surf, np.linspace(-0.034, 0.032, 9), np.linspace(-0.028, -0.008, 3), 0.0015, 0.004, cx, idx['iron'], bm)
    for z, ys in ((0.033, (-0.036, -0.012, 0.012, 0.034)), (0.006, (-0.03, 0.028)), (-0.018, (-0.028, 0.026))):
        for y in ys:
            loc, n = surf.ray(np.array([cx + 0.1, y, z]), (-1, 0, 0), 0.3)
            if loc is not None:
                rivet(bm, surf, loc + n * 0.006, 0.0036, idx['brass'], sink=-0.6)
    for pts in joints[:4]:                                                       # a rivet on each first segment
        mid = (pts[0] + pts[1]) / 2
        out = np.array([0.03, 0, 0]) if not fist else (mid / max(np.linalg.norm(mid[[0, 2]]), 1e-6)) * np.array([0.03, 0, 0.03])
        rivet(bm, surf, mid + out, 0.0032, idx['brass'], sink=0.3)
    # the hook's guide on top of the knuckle plate: a raised iron saddle with a ring
    if gtop is None:
        loc, n = surf.ray(np.array([cx + 0.1, 0.0, 0.03]), (-1, 0, 0), 0.3)
        gtop = loc + n * 0.006
    box(bm, (0.012, 0.022, 0.03), mtx_axes((1, 0, 0), (0, 1, 0), (0, 0, 1), gtop + np.array([0.002, 0, -0.04])), mat=idx['iron2'])
    ob_parts = new_obj('parts', bm, mats)
    bevel(ob_parts, 0.0012, 2, 35)
    apply_all(ob_parts)
    smooth_shade(ob_parts, 35)
    glove.data.materials.clear()
    glove.data.materials.append(bpy.data.materials.get('leather_w'))
    return glove, ob_parts, surf, gtop, joints


# ------------------------------------------------------------------ the left glove's rig: open hand -> fist
FIST_BLEND = 0.008           # m either side of a joint where the two bones' weights cross over


def _rot_between(a, b):
    """The shortest-arc rotation (3x3) taking direction a onto direction b."""
    a = a / np.linalg.norm(a); b = b / np.linalg.norm(b)
    v = np.cross(a, b); c = float(np.dot(a, b)); s_ = np.linalg.norm(v)
    if s_ < 1e-9:
        return np.eye(3)
    k = v / s_
    K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]])
    ang = math.atan2(s_, c)
    return np.eye(3) + math.sin(ang) * K + (1 - math.cos(ang)) * K @ K


def glove_rig(joints_open):
    """Bones for the open glove (a root, three per finger, three for the thumb), the skin weights and the 'grip'
    animation that curls it into the fist (Drayton, Dec 18 2026: the hand used to swap between an open and a
    closed mesh in one frame). Each bone turns its segment onto the matching segment of the designed fist
    (fist_chain, thumb_pts(True)), so the curl is a real rotation at every knuckle, not a blend of two shapes.
    Returns (root Node, joint Nodes, binder, Anim, the posed joints at full grip)."""
    fist = [fist_chain(y, wy, lens, a0, r0, R, dy) for y, wy, lens, a0, r0, R, dy in hr.FINGERS] + [thumb_pts(True)]
    radii = [o[1] * 0.5 for o in OPEN] + [0.016]
    root = Node('GripRoot')
    joints = [root]
    chains, posed, local_q = [], [], {}
    for c, (op, fp) in enumerate(zip(joints_open, fist)):
        op = [np.asarray(p, float) for p in op]
        parent, prev_head, Rw_prev = root, np.zeros(3), np.eye(3)
        pts_posed = [op[0]]
        for k in range(3):
            nd = Node('G%d_%d' % (c, k), t=tuple(op[k] - prev_head))
            parent.add(nd)
            joints.append(nd)
            Rw = _rot_between(op[k + 1] - op[k], fp[k + 1] - fp[k])
            local_q[nd.name] = glb_kit.mat_to_quat(Rw_prev.T @ Rw)
            pts_posed.append(pts_posed[-1] + Rw @ (op[k + 1] - op[k]))
            parent, prev_head, Rw_prev = nd, op[k], Rw
        chains.append((op, radii[c]))
        posed.append(pts_posed)

    def binder(P):
        P = np.asarray(P, float)
        n = len(P)
        J = np.zeros((n, 4), int); W = np.zeros((n, 4)); W[:, 0] = 1.0
        best = np.full(n, np.inf)
        b = FIST_BLEND
        ramp = lambda x: np.clip((x + b) / (2 * b), 0, 1)
        for c, (op, rc) in enumerate(chains):
            seg_d, seg_s = [], []
            acc_len = 0.0
            for k in range(3):
                a, e = op[k], op[k + 1]
                ab = e - a; L = np.linalg.norm(ab)
                t = np.clip(((P - a) @ ab) / (L * L), 0, 1)
                tr = ((P - a) @ ab) / (L * L)                       # unclamped, for the knuckle side
                seg_d.append(np.linalg.norm(P - (a + np.outer(t, ab)), axis=1))
                seg_s.append(acc_len + (tr if k == 0 else t) * L)
                acc_len += L
            seg_d = np.array(seg_d); seg_s = np.array(seg_s)
            kk = seg_d.argmin(0)
            d = seg_d[kk, np.arange(n)]
            s_ = seg_s[kk, np.arange(n)]
            take = (d < rc * 1.7) & (d < best)
            if not take.any():
                continue
            best[take] = d[take]
            L0 = np.linalg.norm(op[1] - op[0]); L1 = L0 + np.linalg.norm(op[2] - op[1])
            w_root = 1 - ramp(s_)
            w0 = ramp(s_) * (1 - ramp(s_ - L0))
            w1 = ramp(s_ - L0) * (1 - ramp(s_ - L1))
            w2 = ramp(s_ - L1)
            base = 1 + c * 3
            J[take] = np.array([0, base, base + 1, base + 2])
            W[take] = np.stack([w_root, w0, w1, w2], 1)[take]
        return J, W

    def grip(t):
        k = t / 1.0
        out = {}
        for nm, q in local_q.items():
            # slerp from rest (identity) to the fist rotation
            q = np.asarray(q, float)
            if q[3] < 0:
                q = -q
            ang = 2 * math.acos(min(1.0, q[3]))
            if ang < 1e-6:
                out[nm] = {'Q': (0.0, 0.0, 0.0, 1.0)}
                continue
            axis = q[:3] / math.sin(ang / 2)
            a = ang * k
            out[nm] = {'Q': tuple(np.r_[axis * math.sin(a / 2), math.cos(a / 2)])}
        return out

    return root, joints, binder, glb_kit.Anim('grip', 1.0, grip, fps=24), posed


def build_left(M):
    reset()
    w = WRIST
    cx = RG + 0.016
    mats = ['leather', 'leather_w', 'iron', 'iron2', 'brass', 'copper', 'core', 'strap', 'cable', 'cloth', 'steel']
    idx = {n: i for i, n in enumerate(mats)}
    glove, ob_parts, surf, gtop, joints_open = hand_shell(False, mats, idx)
    hook_base = gtop + np.array([0.008, 0.0, -0.05])
    ob_l = launcher(surf, w, mats)
    ob_c = cuff_and_sleeve(w, 0.222, mats)
    # the cable from the drum's top, over the wrist and the back of the hand into the hook's eye
    bm = bmesh.new()
    d, u, v = frame(ARM_D)
    back = v if v[0] > 0 else -v
    start = w + d * 0.07 + back * 0.05
    pts = [start, start - d * 0.03 + back * 0.012]
    for z in (-0.05, -0.035):
        loc, nn = surf.ray(np.array([cx + 0.1, 0.0, z]), (-1, 0, 0), 0.3)
        pts.append(loc + nn * 0.011)
    pts.append(hook_base - np.array([0, 0, 0.012]))
    tube(bm, pts, [0.0017] * len(pts), sides=6, mat=idx['cable'])
    tube(bm, [start - d * 0.006, start + d * 0.01], [0.0055, 0.0055], sides=8, mat=idx['brass'])   # cable guide
    ob_cab = new_obj('cable', bm, mats)
    smooth_shade(ob_cab, 60)
    import hook_options as ho                      # the other hooks (Drayton, Dec 18 2026), same base and eye
    hooks = {'claw': claw_hook(hook_base, (0, 0, 1.0), (0, 1.0, 0))}
    for kind, fn in HOOK_MODELS.items():
        hooks[kind] = getattr(ho, fn)(hook_base, (0, 0, 1.0), (0, 1.0, 0))
    gear = to_mesh([*ob_l, ob_c, ob_cab], 'Gear', M, mats)
    open_m = to_mesh([glove, ob_parts], 'Glove', M, mats)
    rig_root, rig_joints, binder, grip_anim, posed = glove_rig(joints_open)
    open_m.binder = binder
    hks = {k: to_mesh([ob], 'Hook_' + k, M, ['iron', 'iron2', 'brass', 'steel'] if k == 'claw' else ho.MATS)
           for k, ob in hooks.items()}
    # the rope while the hook is out: on the open hand (the moment it fires) the world rope starts at the launcher,
    # where the hook sat (RopeEye), and moves into the fist as the hand closes on it (RopeEyeGrip, the middle of
    # the channel the curled fingers make, at the top of the fist by the index finger). No rope mesh in the hand:
    # the viewmodel draws over the world rope, so it seems to come out of the fist (Drayton, Dec 18 2026: the bits
    # of rope on the hand made no sense).
    eye = np.asarray(hook_base, float) - np.array([0, 0, 0.012]) * HOOK_SCALE
    ring = np.array([p for ch in posed[:4] for p in ch[1:]])
    cxz = ring[:, [0, 2]].mean(0)
    grip_eye = np.array([cxz[0], 0.044, cxz[1]])
    print('fist channel', grip_eye)
    root = Node('HandL')
    root.add(Node('Fist', gear), rig_root, Node('Glove', open_m, skin=rig_joints),
             *[Node('Hook_' + k, m) for k, m in hks.items()],
             Node('RopeEye', t=tuple(eye)), Node('RopeEyeGrip', t=tuple(grip_eye)), Node('HookEye', t=tuple(eye)))
    return root, [grip_anim]


def build_right(M):
    reset()
    glove, joints = glove_body(True, 0.07)
    surf = Surface(glove)
    w = WRIST
    cx = RG + 0.016
    mats = ['leather', 'leather_w', 'iron', 'iron2', 'brass', 'copper', 'core', 'strap', 'cable', 'cloth', 'steel']
    idx = {n: i for i, n in enumerate(mats)}
    bm = bmesh.new()
    plate_on(surf, np.linspace(-0.042, 0.04, 9), np.linspace(0.012, 0.036, 4), 0.0015, 0.0045, cx, idx['iron'], bm)
    plate_on(surf, np.linspace(-0.036, 0.034, 9), np.linspace(-0.016, 0.004, 3), 0.0015, 0.004, cx, idx['iron2'], bm)
    for z, ys in ((0.024, (-0.036, -0.012, 0.012, 0.034)), (-0.006, (-0.028, 0.026))):
        for y in ys:
            loc, n = surf.ray(np.array([cx + 0.1, y, z]), (-1, 0, 0), 0.3)
            if loc is not None:
                rivet(bm, surf, loc + n * 0.006, 0.0036, idx['brass'], sink=-0.6)
    for pts in joints[:4]:
        mid = (pts[0] + pts[1]) / 2
        out = np.array([mid[0], 0, mid[2]]); out /= np.linalg.norm(out)
        rivet(bm, surf, mid + out * 0.03, 0.0032, idx['brass'], sink=0.3)
    ob_parts = new_obj('parts', bm, mats)
    bevel(ob_parts, 0.0012, 2, 35)
    apply_all(ob_parts)
    smooth_shade(ob_parts, 35)
    ob_c = cuff_and_sleeve(w, 0.03, mats, chain=True)
    glove.data.materials.clear()
    glove.data.materials.append(bpy.data.materials.get('leather_w'))
    m = to_mesh([glove, ob_parts, ob_c], 'Hand', M, mats)
    return split_right(m)


def split_right(m):
    """Mirror to the right hand and cut the forearm off at the wrist (hands_rig.hand)."""
    for g in m.groups.values():
        pos, uv = g
        for t in range(0, len(pos), 3):
            for q in range(3):
                pos[t + q] = np.asarray(pos[t + q], float) * np.array([-1.0, 1.0, 1.0])
            pos[t + 1], pos[t + 2] = pos[t + 2], pos[t + 1]
            uv[t + 1], uv[t + 2] = uv[t + 2], uv[t + 1]
    wr = WRIST * np.array([-1.0, 1.0, 1.0])
    ad = ARM_D * np.array([-1.0, 1.0, 1.0])
    fa = Mesh('Forearm', outline=OUT, smooth=True)
    side_of = hr._wrist_sides(m, wr, ad)
    for mat, (pos, uv) in list(m.groups.items()):
        keep_p, keep_u, arm_p, arm_u = [], [], [], []
        for t in range(0, len(pos), 3):
            far = side_of[mat][t // 3]
            (arm_p if far else keep_p).extend([pos[t] - wr, pos[t + 1] - wr, pos[t + 2] - wr] if far else pos[t:t + 3])
            (arm_u if far else keep_u).extend(uv[t:t + 3])
        m.groups[mat] = (keep_p, keep_u)
        if arm_p:
            fa.groups[mat] = (arm_p, arm_u)
    m.groups = {k: g for k, g in m.groups.items() if g[0]}
    root = Node('HandR')
    root.add(Node('Fist', m), Node('Forearm', fa, t=tuple(wr)))
    return root


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'hands')
    os.makedirs(out, exist_ok=True)
    glb_kit.PX_PER_M = 120.0 * hr.HI
    M = materials()
    left, anims = build_left(M)
    write_glb(os.path.join(out, 'hand_grappler_l.glb'), left, anims, smooth_tex=True, indexed=True)
    print('left')
    write_glb(os.path.join(out, 'hand_grappler_r.glb'), build_right(M), [], smooth_tex=True, indexed=True)
    print('right')


if __name__ == '__main__':
    main()
