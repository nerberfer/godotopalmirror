"""Crystal Wisp in 3D, built to the sprite (`assets/sprites/crystal_wisp.png`, frame 0) and its palette.

    python3 tools/models/wisp_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes crystal_wisp.glb (default: assets/models/enemies/).

The sprite is a front view of a slate-blue crystal with a pointed top, chunky faceted shoulders and a glowing pink
core in the middle, two pink shards floating at its sides, and a purple wisp of a tail. In 3D the crystal is a
cage round the core, so the core shows from every side and the cage can open (the core is what it shoots from):
    - Core              the pink light (a faceted ball with a white-hot heart), at the sprite's core
    - Crown             the pointed top: a six-sided gem cap over the core (lifts to open the cage)
    - Plate0..3         four shoulder shards round the core, front-left, front-right, back-right, back-left
                        (flare out to open it); the gaps between them show the core
    - Keel              the point under the core, where the tail hangs from
    - Orbit             spins the two pink shards (Shard0, Shard1) round the crystal
    - Fan0..4           five pink shards kept inside the crown, grown out into a fan over it (the sprite's
                        charge_fan frames)
    - T0_0 .. T0_5      the tail's joints, root to tip (one skinned, twisted tube; `EnemyModel.drag_prefix = "T"`
                        lets it trail behind when the wisp drifts)
The crystal parts are separate meshes (so a death can shatter them piece by piece); the tail is one skinned mesh.

The model keeps the sprite's size and place (pixel_size 0.03, the quad's middle 0.75 m above the enemy's origin,
which floats at hover height). It faces +Z. Clips: float (loop), charge_bolt (the bolt leaves at 0.55 s),
open (the cage opened wide, held: the Exposed pose).
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy.spatial import ConvexHull, cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, write_glb

M_PER_PX = 0.03                # the sprite's pixel_size
QUAD_Y = 0.75                  # the sprite quad's middle above the enemy's origin
CX, CY = 32.0, 32.0            # sprite pixel at x = 0, y = QUAD_Y
OUTLINE = 0.016


def px(x, y):
    return ((x - CX) * M_PER_PX, QUAD_Y + (CY - y) * M_PER_PX)


CORE = np.array([0.0, px(32, 27.5)[1], 0.0])     # 0.885
CORE_R = 0.13
TIP_Y = px(32, 10)[1]                            # 1.41
GIRDLE_Y = px(32, 29)[1]                         # the widest point of the shoulders
GIRDLE_R = 15.5 * M_PER_PX                       # 0.465
KEEL_Y = px(32, 37.5)[1]                         # the point under the core
TAIL_TOP = KEEL_Y + 0.06
# the tail's middle line in the drawing (sprite x at sprite y), an easy S down and to the left
TAIL_PX = [(32.5, 37), (35.0, 42), (33.0, 46.5), (28.5, 50.5), (27.5, 54), (30.5, 57.5)]
SEGS = 6
PLATE_AZ = [-48.0, 48.0, 132.0, -132.0]          # front-left, front-right, back-right, back-left (deg from +Z)
PLATE_W = 42.0                                   # each shoulder's width round the core (deg)
ORBIT_R = 0.6
FAN_N = 5

# the sprite's palette
SLATE = ['3d4b59', '3d5174', '637990', '8aa0ac', 'b4cac6', 'd8f0e4']     # dark to lit
PINK = ['5a1c53', '7c416e', '9e668a', 'c08ba6', 'ffd6de']
TAIL = ['162a59', '261c61', '483b7c', '695a97', '8b79b2', 'ac98cd']
CORE_PINK = (1.0, 0.59, 0.78)


def hexc(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def ramp(t, a, b):
    return min(1.0, max(0.0, (t - a) / (b - a)))


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a))


def qaxis(axis, deg):
    axis = np.asarray(axis, float)
    n = np.linalg.norm(axis)
    if n < 1e-9 or abs(deg) < 1e-9:
        return np.array([0.0, 0.0, 0.0, 1.0])
    axis = axis / n
    h = math.radians(deg) / 2
    return np.array([*(axis * math.sin(h)), math.cos(h)])


def qmul(a, b):
    x1, y1, z1, w1 = a
    x2, y2, z2, w2 = b
    return np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                     w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])


def strip(hexes):
    """A strip of flat colours, one texel each (u = (i + 0.5) / n)."""
    t = np.array([[hexc(h) for h in hexes]], float)
    return Image.fromarray(np.dstack([t, np.full((1, len(hexes)), 255.0)]).astype(np.uint8), 'RGBA')


def u_of(i, n):
    return ((i + 0.5) / n, 0.5)


LIGHT = np.array([-0.45, 0.75, 0.5])
LIGHT /= np.linalg.norm(LIGHT)


def facet_shade(nrm, n_cols, lo=0, seed=0):
    """Which colour of a strip a crystal facet gets: drawn the way the sprite lights it (from the upper left and in
    front), a little uneven so neighbouring facets don't blend, but softer than the drawing (the room lights it too)."""
    d = float(np.dot(nrm, LIGHT))
    k = 0.5 + 0.5 * d + 0.12 * math.sin(seed * 12.9898)
    return int(np.clip(round(lo + k * (n_cols - 1 - lo)), lo, n_cols - 1))


def crystal(mesh, mat, pts, n_cols, centre=None, lo=0, seed=0, at=(0, 0, 0)):
    """A convex, flat-faceted crystal round the given points (in the part's own space, `at` subtracted)."""
    pts = np.asarray(pts, float) - np.asarray(at, float)
    hull = ConvexHull(pts)
    c = pts.mean(0) if centre is None else np.asarray(centre, float) - np.asarray(at, float)
    # merge coplanar triangles into one colour: group by the hull's plane equations
    planes = {}
    for k, simplex in enumerate(hull.simplices):
        key = tuple(np.round(hull.equations[k], 4))
        planes.setdefault(key, []).append(simplex)
    for pi, (key, tris) in enumerate(planes.items()):
        nrm = np.array(key[:3])
        col = facet_shade(nrm, n_cols, lo, seed * 31 + pi)
        uv = u_of(col, n_cols)
        for s in tris:
            a, b, cc = pts[s[0]], pts[s[1]], pts[s[2]]
            if np.dot(np.cross(b - a, cc - a), (a + b + cc) / 3 - c) < 0:
                b, cc = cc, b
            mesh.tri(mat, a, b, cc, uv, uv, uv)


def ring(y, r, n, phase=0.0, rx=None, rz=None, ox=0.0, oz=0.0):
    rx = r if rx is None else rx
    rz = r if rz is None else rz
    return [(ox + rx * math.sin(phase + k * math.tau / n), y, oz + rz * math.cos(phase + k * math.tau / n)) for k in range(n)]


def az_pt(az_deg, r, y):
    a = math.radians(az_deg)
    return (r * math.sin(a), y, r * math.cos(a))


# ===================================================================== the tail (skinned)
def tail_path():
    """Points down the tail's middle line, from the keel to the tip, with a slight lean back (-Z) as if it trails."""
    ys = [px(0, y)[1] for _, y in TAIL_PX]
    xs = [px(x, 0)[0] for x, _ in TAIL_PX]
    ys[0] = TAIL_TOP
    pts = []
    for i, (x, y) in enumerate(zip(xs, ys)):
        s = i / (len(xs) - 1)
        pts.append(np.array([x, y, -0.12 * s * s]))
    # Catmull-Rom through them
    out = []
    P = [pts[0]] + pts + [pts[-1]]
    for i in range(1, len(P) - 2):
        for k in range(8):
            u = k / 8
            p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u
                              + (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3))
    out.append(pts[-1])
    return np.array(out)


def tail_texture():
    """16 round x 64 along: the purple wisp with two pale streaks spiralling down it, darker toward the tip."""
    W, H = 16, 64
    cols = [hexc(c) for c in TAIL]
    img = np.zeros((H, W, 3))
    for j in range(H):
        s = j / (H - 1)
        for i in range(W):
            a = i / W
            stripe = math.cos(math.tau * (a + 0.7 * s))       # two streaks winding round
            lvl = 3.2 - 1.6 * s + 1.3 * stripe + 0.5 * math.sin(j * 1.7 + i * 0.9)
            img[j, i] = cols[int(np.clip(round(lvl), 0, len(cols) - 1))]
    return Image.fromarray(np.dstack([img, np.full((H, W), 255.0)]).astype(np.uint8), 'RGBA')


def build_tail(mesh, mat, path, joint_s):
    """A twisted three-lobed tube along `path`; returns (positions, joints, weights) per vertex for the binder."""
    n = len(path)
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    L /= L[-1]
    sides = 12
    rings = []
    for i in range(n):
        s = L[i]
        t = path[min(i + 1, n - 1)] - path[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        side = np.cross(t, [0, 0, 1.0]); side /= np.linalg.norm(side)
        up = np.cross(side, t)
        r = 0.12 * (1 - s) ** 0.9 + 0.01
        if s < 0.08:                      # flares into the keel
            r *= 1.0 + 0.35 * (1 - s / 0.08)
        twist = 1.1 * math.tau * s
        rg = []
        for k in range(sides):
            a = k / sides * math.tau
            lobe = 1.0 + 0.16 * math.cos(2 * (a - twist))
            rg.append(path[i] + r * lobe * (math.cos(a) * side + math.sin(a) * up))
        rings.append(rg)
    P, Jn, Wn = [], [], []

    def vert_w(s):
        # joints sit at joint_s; blend between the two round s
        k = np.searchsorted(joint_s, s) - 1
        k = int(np.clip(k, 0, len(joint_s) - 1))
        if k == len(joint_s) - 1:
            return [k], [1.0]
        f = (s - joint_s[k]) / (joint_s[k + 1] - joint_s[k])
        f = ease(f)
        return [k, k + 1], [1 - f, f]

    for i in range(n - 1):
        for k in range(sides):
            k2 = (k + 1) % sides
            a, b = rings[i][k], rings[i][k2]
            c, d = rings[i + 1][k2], rings[i + 1][k]
            ua, ub = (k / sides, L[i]), ((k + 1) / sides, L[i])
            uc, ud = ((k + 1) / sides, L[i + 1]), (k / sides, L[i + 1])
            mesh.tri(mat, a, c, b, ua, uc, ub)
            mesh.tri(mat, a, d, c, ua, ud, uc)
            for p, s in ((a, L[i]), (b, L[i]), (c, L[i + 1]), (d, L[i + 1])):
                P.append(p)
                js, ws = vert_w(s)
                Jn.append(js + [0] * (4 - len(js)))
                Wn.append(ws + [0.0] * (4 - len(ws)))
    # the tip: a point
    tip = path[-1] + (path[-1] - path[-2]) * 1.5
    for k in range(sides):
        a, b = rings[-1][k], rings[-1][(k + 1) % sides]
        mesh.tri(mat, a, tip, b, (k / sides, 1.0), (k / sides, 1.0), ((k + 1) / sides, 1.0))
        for p in (a, tip, b):
            P.append(p)
            Jn.append([len(joint_s) - 1, 0, 0, 0])
            Wn.append([1.0, 0, 0, 0])
    # the top cap, hidden in the keel
    c0 = path[0] + np.array([0, 0.03, 0])
    for k in range(sides):
        a, b = rings[0][k], rings[0][(k + 1) % sides]
        mesh.tri(mat, a, b, c0, (0.5, 0.0), (0.5, 0.0), (0.5, 0.0))
        for p in (a, b, c0):
            P.append(p)
            Jn.append([0, 0, 0, 0])
            Wn.append([1.0, 0, 0, 0])
    return np.array(P), np.array(Jn, int), np.array(Wn, float), L


# ===================================================================== the model
def crystal_wisp():
    m_slate = Material('wisp_crystal', tex=strip(SLATE), rough=0.45, emissive=(0.07, 0.09, 0.11))
    m_pink = Material('wisp_shard', tex=strip(PINK), rough=0.5, emissive=(0.16, 0.05, 0.11))
    m_core = Material('wisp_core', color=(0.95, 0.32, 0.62, 1.0), emissive=(0.78, 0.22, 0.52))
    m_heart = Material('wisp_heart', color=(1.0, 0.7, 0.85, 1.0), emissive=(1.0, 0.62, 0.82))
    m_tail = Material('wisp_tail', tex=tail_texture(), emissive=(0.07, 0.05, 0.13))

    root = Node('CrystalWisp')
    body = root.add(Node('Body', t=(0, CORE[1], 0)))       # everything hangs off the core's middle
    C0 = CORE

    def part(name, mesh_fn, outline=OUTLINE, at=None):
        at = C0 if at is None else np.asarray(at, float)
        m = Mesh(name + 'Mesh', outline=outline)
        mesh_fn(m, at)
        return Node(name, m, t=tuple(at - C0))

    # ---- the core: a faceted ball with a white-hot heart
    def core_mesh(m, at):          # a pink diamond standing on its point, like the drawing's glow
        w, h = CORE_R, CORE_R * 1.15
        pts = np.array([(0, h, 0), (0, -h, 0)] + [(w * math.sin(a), 0, w * math.cos(a))
                                                  for a in np.linspace(0, math.tau, 7)[:-1]]) + at
        crystal(m, m_core, pts, 1, at=at)
    core = body.add(part('Core', core_mesh, outline=0.0))

    def heart_mesh(m, at):
        r = CORE_R * 0.5
        pts = np.array([(r, 0, 0), (-r, 0, 0), (0, r * 1.35, 0), (0, -r * 1.35, 0), (0, 0, r), (0, 0, -r)]) + at
        crystal(m, m_heart, pts, 1, at=at)
    core.children.append(part('Heart', heart_mesh, outline=0.0, at=C0 + np.array([0, 0, 0.045])))
    core.children[-1].t = np.array([0, 0, 0.045])

    # ---- the crown: a six-sided gem cap, an edge to the front like the drawing (lit left face, dark right)
    crown_at = np.array([0, CORE[1] + 0.12, 0])

    def crown_mesh(m, at):
        y0 = CORE[1] + 0.15
        pts = ring(y0, 0.2, 6, phase=math.pi / 6)            # underside, round the top of the core
        pts += ring(CORE[1] + 0.21, 0.33, 6, phase=0.0, rz=0.3)  # the rim, an edge pointing at +Z
        pts += ring(CORE[1] + 0.35, 0.22, 6, phase=0.0, rz=0.2)  # a step, so the spire has two tiers of facets
        pts += [(0, TIP_Y, 0)]
        crystal(m, m_slate, pts, len(SLATE), lo=1, seed=1, at=at)
    body.add(part('Crown', crown_mesh, at=crown_at))

    # ---- the shoulders: chunky shards pointing out round the girdle
    for i, az in enumerate(PLATE_AZ):
        w = PLATE_W / 2
        mid = np.array(az_pt(az, 0.3, GIRDLE_Y))

        def plate_mesh(m, at, az=az, w=w, i=i):
            y = GIRDLE_Y
            pts = [az_pt(az - w, 0.19, y + 0.12), az_pt(az + w, 0.19, y + 0.12),           # inner edge, top
                   az_pt(az - w * 0.9, 0.18, y - 0.12), az_pt(az + w * 0.9, 0.18, y - 0.12),  # inner edge, bottom
                   az_pt(az - w * 0.75, 0.29, y + 0.16), az_pt(az + w * 0.75, 0.29, y + 0.16),  # the top shelf
                   az_pt(az - w * 0.8, 0.32, y - 0.08), az_pt(az + w * 0.8, 0.32, y - 0.08),
                   az_pt(az + (6 if i % 2 else -6), GIRDLE_R + 0.08, y + 0.02),                       # the outer point
                   az_pt(az, 0.26, y - 0.2)]                                                   # under, toward the keel
            crystal(m, m_slate, pts, len(SLATE), seed=10 + i, at=at)
        body.add(part('Plate%d' % i, plate_mesh, at=mid))

    # ---- the keel: the point under the core
    keel_at = np.array([0, KEEL_Y + 0.12, 0])

    def keel_mesh(m, at):
        pts = ring(CORE[1] - 0.15, 0.15, 5, phase=0.3) + ring(KEEL_Y + 0.1, 0.12, 5, phase=0.9) + [(0.0, KEEL_Y - 0.02, 0.0)]
        crystal(m, m_slate, pts, len(SLATE), lo=0, seed=20, at=at)
    body.add(part('Keel', keel_mesh, at=keel_at))

    # ---- the orbiting shards: long pink bipyramids, tipped like the drawing's
    orbit = body.add(Node('Orbit'))

    def shard_pts(L, r, n=5, rr=0.0):
        pts = [(0, L * 0.55, 0), (0, -L * 0.45, 0)]
        pts += [(r * math.sin(a + rr), L * 0.08, r * math.cos(a + rr)) for a in np.linspace(0, math.tau, n + 1)[:-1]]
        pts += [(r * 0.8 * math.sin(a + rr + 0.4), -L * 0.12, r * 0.8 * math.cos(a + rr + 0.4))
                for a in np.linspace(0, math.tau, n + 1)[:-1]]
        return np.array(pts)

    for i, (az, tilt, L) in enumerate([(-90.0, 28.0, 0.32), (90.0, -32.0, 0.36)]):
        def shard_mesh(m, at, L=L, i=i):
            crystal(m, m_pink, shard_pts(L, 0.1, rr=i), len(PINK), seed=30 + i)
        p = np.array(az_pt(az, ORBIT_R * (0.85 if i == 0 else 1.0), 0.0)) + np.array([0, 0.03 if i == 0 else 0.1, 0])
        sm = Mesh('Shard%dMesh' % i, outline=OUTLINE)
        shard_mesh(sm, None)
        orbit.add(Node('Shard%d' % i, sm, t=tuple(p), r=(0, 0, tilt)))

    # ---- the fan: five shards kept small inside the crown, grown out over it to shoot
    for i in range(FAN_N):
        sm = Mesh('Fan%dMesh' % i, outline=OUTLINE)
        crystal(sm, m_pink, shard_pts(0.24, 0.07, rr=i * 0.7), len(PINK), seed=40 + i)
        body.add(Node('Fan%d' % i, sm, t=(0, 0.2, 0), s=(0.05, 0.05, 0.05)))

    # ---- the tail
    path = tail_path()
    joint_s = np.linspace(0.0, 1.0, SEGS + 1)[:-1]
    L = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(path, axis=0), axis=1))])
    L /= L[-1]
    jpos = [path[int(np.argmin(np.abs(L - s)))] for s in joint_s]
    tm = Mesh('TailMesh', outline=OUTLINE * 0.8)
    P, Jn, Wn, _ = build_tail(tm, m_tail, path, joint_s)
    tree = cKDTree(P)

    def bind(pos):
        _, idx = tree.query(pos)
        return Jn[idx], Wn[idx]
    tm.binder = bind
    joints = []
    parent = body
    prev = CORE
    for k in range(SEGS):
        j = parent.add(Node('T0_%d' % k, t=tuple(jpos[k] - prev)))
        joints.append(j)
        parent, prev = j, jpos[k]
    root.add(Node('Tail', tm, skin=joints))

    # ===================================================================== animation
    fan_rest = {'Fan%d' % i: {'s': (0.05, 0.05, 0.05)} for i in range(FAN_N)}

    def merge(*ds):
        o = {}
        for d in ds:
            for k, v in d.items():
                o.setdefault(k, {}).update(v)
        return o

    def tail(t, period=1.6, amp=1.0, lean=0.0):
        """A wave running down the tail: each joint swings side to side (about Z) and a little front to back."""
        o = {}
        for k in range(SEGS):
            d = k / (SEGS - 1)
            w = math.tau * t / period - 1.0 * k
            side = amp * (5 + 10 * d) * (math.sin(w) + 0.3 * math.sin(2 * w + 0.7))
            fb = amp * (3 + 6 * d) * math.sin(w + 1.4) + lean * (1 if k == 0 else 0.4)
            o['T0_%d' % k] = {'Q': qmul(qaxis((0, 0, 1), side), qaxis((1, 0, 0), fb))}
        return o

    def cage(open_, lift=None, spin=0.0):
        """open_ 0..1: the shoulders swing out and down off the core, the crown rises; spin turns the cage."""
        lift = open_ if lift is None else lift
        o = {'Crown': {'t': (0, 0.16 * lift, 0), 'r': (0, spin, 0)}}
        for i, az in enumerate(PLATE_AZ):
            out = np.array(az_pt(az, 1.0, 0.0))
            o['Plate%d' % i] = {'t': tuple(out * 0.13 * open_ + np.array([0, -0.03 * open_, 0])),
                                'Q': qaxis(np.cross([0, 1, 0], out), -22 * open_)}
        return o

    def float_(t):                  # 4 s loop: a slow bob, the cage breathing, the shards circling once
        L = 4.0
        u = t / L
        bob = 0.05 * math.sin(math.tau * 2 * u)
        breath = 0.12 + 0.08 * math.sin(math.tau * 2 * u + 1.2)
        pulse = 1.0 + 0.08 * math.sin(math.tau * 4 * u)
        o = {'Body': {'t': (0, bob, 0), 'r': (2.5 * math.sin(math.tau * u), 0, 3 * math.sin(math.tau * 2 * u + 0.5))},
             'Core': {'s': (pulse, pulse, pulse)},
             'Orbit': {'r': (0, 360 * u, 0)},
             'Shard0': {'r': (0, 140 * u, 6 * math.sin(math.tau * 2 * u))},
             'Shard1': {'r': (0, -120 * u, 6 * math.sin(math.tau * 2 * u + 2))}}
        return merge(o, cage(breath * 0.35, lift=breath * 0.25), fan_rest, tail(t, period=L / 2.5, amp=1.0))

    def charge_bolt(t):             # bolt leaves at 0.55 s: the cage cracks open, the core swells and draws back, the
        #                             shards swing round to the front and point in; then it spits and snaps shut
        ch = ease(ramp(t, 0.0, 0.5))
        fire = ramp(t, 0.55, 0.6)
        settle = ease(ramp(t, 0.62, 1.0))
        pre = ch * (1 - fire)
        recoil = fire * (1 - settle)
        pulse = 1.0 + 0.35 * pre + 0.05 * math.sin(t * 70) * pre - 0.2 * recoil
        o = {'Body': {'t': (0, 0.03 * pre, -0.06 * pre - 0.1 * recoil), 'r': (-8 * pre + 10 * recoil, 0, 0)},
             'Core': {'s': (pulse, pulse, pulse), 't': (0, 0, -0.04 * pre + 0.06 * recoil)},
             'Orbit': {'r': (0, 0, 0)},
             'Shard0': {'t': (0.06 * pre, 0, 0.35 * pre), 'r': (0, 0, -20 * pre)},
             'Shard1': {'t': (-0.06 * pre, 0, 0.35 * pre), 'r': (0, 0, 22 * pre)}}
        return merge(o, cage(0.85 * pre + 0.2 * recoil, lift=0.6 * pre), fan_rest,
                     tail(t, period=0.5, amp=1.4 * pre + 0.6, lean=-10 * pre + 18 * recoil))

    def open_(t):                   # 1 s loop: opened wide and trembling, core bare (the Exposed pose)
        tr = 0.012 * math.sin(t * 60)
        pulse = 1.15 + 0.1 * math.sin(math.tau * 3 * t)
        o = {'Body': {'t': (tr, -0.04, 0), 'r': (6, 0, 0)},
             'Core': {'s': (pulse, pulse, pulse)},
             'Orbit': {'r': (0, 360 * t, 0)}}
        return merge(o, cage(1.0, lift=1.0, spin=10 * math.sin(math.tau * t)), fan_rest,
                     tail(t, period=0.5, amp=1.6))

    def die(t):                     # 1.4 s (first pass): it shudders, the core flickers and shrinks, the cage loosens
        #                             and comes apart, the shards stop circling and drift down, the tail goes limp;
        #                             the game drops it and crumbles the pieces
        sh = 0.02 * math.sin(t * 75) * (1 - ramp(t, 0.5, 0.9))
        flick = 1.0 if math.sin(t * 40) > -0.3 or t < 0.2 else 0.6
        core_s = max(0.05, (1 - ease(ramp(t, 0.3, 1.1))) * flick)
        loose = ease(ramp(t, 0.2, 1.2))
        o = {'Body': {'t': (sh, -0.05 * loose, 0), 'r': (18 * loose, 0, -12 * loose)},
             'Core': {'s': (core_s, core_s, core_s)},
             'Orbit': {'r': (0, 25 * loose, 0)},
             'Shard0': {'t': (-0.1 * loose, -0.35 * loose, 0), 'r': (0, 0, 70 * loose)},
             'Shard1': {'t': (0.1 * loose, -0.3 * loose, 0), 'r': (0, 0, -80 * loose)},
             'Crown': {'t': (0.05 * loose, 0.1 * loose, 0), 'r': (0, 0, 25 * loose)}}
        for i, az in enumerate(PLATE_AZ):
            out = np.array(az_pt(az, 1.0, 0.0))
            o['Plate%d' % i] = {'t': tuple(out * 0.16 * loose + np.array([0, -0.08 * loose * (1 + i % 2), 0])),
                                'Q': qaxis(np.cross([0, 1, 0], out), -45 * loose)}
        tl = {}
        for k in range(SEGS):
            tl['T0_%d' % k] = {'Q': qmul(qaxis((0, 0, 1), (6 + 3 * k) * math.sin(t * 9 - k) * (1 - loose)),
                                         qaxis((1, 0, 0), -14 * loose))}
        return merge(o, fan_rest, tl)

    anims = [Anim('float', 4.0, float_, fps=30), Anim('charge_bolt', 1.0, charge_bolt, fps=30),
             Anim('open', 1.0, open_, fps=30), Anim('die', 1.4, die, fps=30)]
    return root, anims


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..',
                                                             'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = crystal_wisp()
    path = os.path.join(out, 'crystal_wisp.glb')
    write_glb(path, root, anims)
    print('wrote', path)


if __name__ == '__main__':
    main()
