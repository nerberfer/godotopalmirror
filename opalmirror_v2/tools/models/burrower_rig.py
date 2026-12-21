"""Dune Burrower v3: the concept-art worm on a bendable spine.

The body and the neck are skinned tubes. Each one has a row of joints along its centre line, so an
animation is just "where is the centre line now": the worm can slide along its own path (burrow,
erupt), curl (tail whip) or bend (bite) and the skin follows. The joints sit directly under the root
and are keyed in model space, which keeps the maths simple.

The concept art's own light and shadow are mostly taken out of the texture (ArtProjector delight)
and the body is smooth-shaded, so the game's lights do the shading instead of fighting the painting.
"""
import math
import os

import numpy as np

from art_project import ArtProjector
from glb_kit import (Anim, Material, Mesh, Node, M, Rx, T, PX_PER_M, mat_to_quat, paint_noise, to_img)
from sandstone_enemies import OUTLINE, TAU, _smooth, _tube_into, wave

HERE = os.path.dirname(os.path.abspath(__file__))
JOINT_SPACING = 0.15          # metres of spine per joint
BURY = 2.6                    # the tail and coil lie this far under the sand: only the neck and head ever show (Drayton, Dec 20 2026)


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    """0 -> 1 -> 0 over [a, b]."""
    return math.sin(math.pi * min(max((t - a) / (b - a), 0.0), 1.0))


def ramp(t, t0, t1):
    return ease((t - t0) / (t1 - t0))


def rot_between(a, b):
    """Smallest rotation taking unit vector a onto unit vector b."""
    v = np.cross(a, b); c = float(np.dot(a, b))
    if c < -0.9999:
        axis = np.cross(a, [1.0, 0, 0]) if abs(a[0]) < 0.9 else np.cross(a, [0, 1.0, 0])
        axis /= np.linalg.norm(axis)
        return 2 * np.outer(axis, axis) - np.eye(3)
    vx = np.array([[0, -v[2], v[1]], [v[2], 0, -v[0]], [-v[1], v[0], 0]])
    return np.eye(3) + vx + vx @ vx / (1 + c)


def axis_rot(axis, deg):
    axis = np.asarray(axis, float); axis /= np.linalg.norm(axis)
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    x, y, z = axis
    return np.array([[c + x * x * (1 - c), x * y * (1 - c) - z * s, x * z * (1 - c) + y * s],
                     [y * x * (1 - c) + z * s, c + y * y * (1 - c), y * z * (1 - c) - x * s],
                     [z * x * (1 - c) - y * s, z * y * (1 - c) + x * s, c + z * z * (1 - c)]])


DEBUG = {}          # handles for tools/checks (see check_whip.py)


class Path:
    """A dense centre line with arc lengths, parallel-transport frames and radii."""

    def __init__(self, pts, radii):
        self.P = np.asarray(pts, float)
        seg = np.linalg.norm(np.diff(self.P, axis=0), axis=1)
        self.s = np.r_[0, np.cumsum(seg)]
        self.F = self._frames(self.P)
        self.radii = np.asarray(radii, float)

    @staticmethod
    def _frames(P):
        t = np.gradient(P, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]
        ref = np.array([0, 0, 1.0]) if abs(t[0][2]) < 0.9 else np.array([0, 1.0, 0])
        u = np.cross(t[0], ref); u /= np.linalg.norm(u)
        F = []
        for i in range(len(P)):
            u = u - t[i] * np.dot(u, t[i]); u /= np.linalg.norm(u)
            F.append(np.c_[u, t[i], np.cross(u, t[i])])
        return np.array(F)

    def at(self, s):
        """Position and frame at arc length s (clamped to the path)."""
        s = min(max(s, 0.0), self.s[-1])
        i = int(np.clip(np.searchsorted(self.s, s) - 1, 0, len(self.s) - 2))
        f = (s - self.s[i]) / max(self.s[i + 1] - self.s[i], 1e-9)
        p = self.P[i] * (1 - f) + self.P[i + 1] * f
        Fm = self.F[i] if f < 0.5 else self.F[i + 1]
        return p, Fm


class Spine:
    """One stretch [i0, i1) of a shared Path, with joints every JOINT_SPACING metres. Sliding moves the joints
    along the whole path, so two spines on the same path move like one continuous worm."""

    def __init__(self, name, path, i0, i1):
        self.name, self.path, self.i0, self.i1 = name, path, i0, i1
        self.s0 = path.s[i0]
        self.length = path.s[i1 - 1] - self.s0
        nj = max(2, int(round(self.length / JOINT_SPACING)) + 1)
        self.js = np.linspace(self.s0, path.s[i1 - 1], nj)       # joint arc lengths (absolute, on the path)
        self.jnames = [f'{name}{k:02d}' for k in range(nj)]

    @property
    def pts(self):
        return self.path.P[self.i0:self.i1]

    @property
    def S(self):                                                # local arc lengths, 0 at this spine's start
        return self.path.s[self.i0:self.i1] - self.s0

    def rest(self):
        return [self.path.at(s) for s in self.js]

    # ---- poses: list of (position, frame) per joint
    def slide(self, d):
        """Every joint moved d metres further along the path."""
        return [self.path.at(s + d) for s in self.js]

    def deform(self, fn):
        """fn(points (n,3) of the rest stretch, local arc lengths) -> new points; frames follow the new tangents."""
        P0 = self.pts; S = self.S
        Q = fn(P0.copy(), S)
        t0 = np.gradient(P0, axis=0); t0 /= np.linalg.norm(t0, axis=1)[:, None]
        t1 = np.gradient(Q, axis=0); t1 /= np.linalg.norm(t1, axis=1)[:, None]
        # How each point turned. Walk from the end that stays put and carry the turn along, correcting it a little at
        # each step. (Taking the shortest turn from the rest tangent at every point on its own flips the frames half a
        # revolution once the body bends past ~180 degrees, which pinches the skin to nothing there.)
        n = len(P0)
        moved = np.linalg.norm(Q - P0, axis=1)
        order = range(n - 1, -1, -1) if moved[-1] <= moved[0] else range(n)
        M = [None] * n
        prev = None
        for i in order:
            R = np.eye(3) if prev is None else prev
            M[i] = rot_between(R @ t0[i], t1[i]) @ R
            prev = M[i]
        out = []
        for s in self.js - self.s0:
            i = int(np.clip(np.searchsorted(S, s), 0, len(S) - 1))
            # place the joint between the two nearest path points (not on the nearer one), so evenly spaced joints
            # stay evenly spaced and the skin between them never bunches or stretches
            h = max(i - 1, 0)
            f = 0.0 if i == h else float(np.clip((s - S[h]) / max(S[i] - S[h], 1e-9), 0.0, 1.0))
            out.append((Q[h] * (1 - f) + Q[i] * f, M[i] @ self.path.F[self.i0 + i]))
        return out

    def keys(self, pose):
        return {nm: {'T': p, 'Q': mat_to_quat(F)} for nm, (p, F) in zip(self.jnames, pose)}

    def binder(self):
        """Skin weights: each vertex follows the two joints either side of its place along the spine."""
        P = self.pts; S = self.path.s[self.i0:self.i1]; Rr = self.path.radii[self.i0:self.i1]
        T_ = np.gradient(P, axis=0); T_ /= np.linalg.norm(T_, axis=1)[:, None]

        def bind(pos):
            d = np.linalg.norm(pos[:, None, :] - P[None, :, :], axis=2) - Rr[None, :]
            i = np.argmin(np.abs(d), axis=1)
            sv = S[i] + np.einsum('ij,ij->i', pos - P[i], T_[i])
            sv = np.clip(sv, self.js[0], self.js[-1])
            j0 = np.clip(np.searchsorted(self.js, sv) - 1, 0, len(self.js) - 2)
            w1 = (sv - self.js[j0]) / (self.js[j0 + 1] - self.js[j0])
            J = np.zeros((len(pos), 4), int); Wt = np.zeros((len(pos), 4))
            J[:, 0] = j0; J[:, 1] = j0 + 1; Wt[:, 0] = 1 - w1; Wt[:, 1] = w1
            return J, Wt
        return bind


def bend(P, S, pivot_s, rot_of, toward_start, curl=1.0):
    """Curl part of a path: walking away from the pivot, each step turns a little more.
    rot_of(share) -> 3x3 rotation for one step; share is that step's part of the total bend."""
    Q = P.copy()
    idx = np.where(S < pivot_s)[0] if toward_start else np.where(S > pivot_s)[0]
    if len(idx) == 0:
        return Q
    order = idx[::-1] if toward_start else idx
    span = abs(S[order[-1]] - pivot_s)
    Rc = np.eye(3)
    prev = order[0] + (1 if toward_start else -1)
    for k in order:
        frac = abs(S[k] - pivot_s) / span                    # 0 at the pivot, 1 at the far end
        step = abs(S[k] - S[prev]) / span
        Rc = Rc @ rot_of(step * ((1 - curl) + curl * 2 * frac))   # curl=1: more turn toward the end; 0: an even arc
        Q[k] = Q[prev] + Rc @ (P[k] - P[prev])
        prev = k
    return Q


def dune_burrower():
    A = ArtProjector(os.path.join(HERE, 'art', 'dune_burrower_concept.png'), px_per_m=240.0, cx=800.0, ground=660.0,
                     pitch=6.0, crop=(60, 20, 1500, 720), down=4, delight=0.8)
    body_t = Material('burrower_body', A.tile((940, 600, 1004, 640)))
    dark_t = Material('burrower_dark', A.tile((1000, 380, 1100, 460)))
    for m_ in (body_t, dark_t):
        m_.tw, m_.th = m_.tw * PX_PER_M / (A.k / A.down), m_.th * PX_PER_M / (A.k / A.down)
    hook_t = Material('burrower_hook', A.tile((440, 160, 470, 260)))
    sand_m = Material('burrower_sand', to_img(paint_noise(16, 16, ['#c9a97c', '#b8966a', '#d8bb8e', '#a98a60'], [40, 30, 20, 10], 61)), rough=1.0)
    W = A.w
    R = lambda px: px / A.k

    # ------------------------------------------------------------------ shapes, in the art's layout
    # one even thickness from the coil to the neck (only the tail tapers), so nothing reads thin as the body pours through
    body_ctrl = [(170, 656, 0.2, 5), (230, 652, 0.25, 11), (320, 638, 0.3, 26), (420, 622, 0.38, 42), (520, 604, 0.45, 60),
                 (650, 586, 0.5, 76), (800, 582, 0.5, 80), (950, 582, 0.5, 80), (1100, 582, 0.48, 80), (1250, 576, 0.38, 80),
                 (1318, 524, 0.2, 80), (1325, 450, -0.05, 80), (1300, 360, -0.32, 80), (1240, 290, -0.56, 80),
                 (1150, 268, -0.72, 80), (1060, 270, -0.8, 80), (975, 295, -0.8, 80), (915, 350, -0.72, 82),
                 (880, 440, -0.65, 84), (865, 560, -0.6, 85), (860, 662, -0.6, 86)]
    # the curl over the top is rounder than the drawing's (Drayton, Dec 21 2026: the bend behind the head looked thin):
    # it turned within less than the body's own radius there, which pinched the skin; now no tighter than ~1.5x it
    neck_ctrl = [(610, 655, 0.15, 86), (660, 560, 0.12, 92), (740, 470, 0.08, 92), (800, 360, 0.05, 90), (805, 255, 0.05, 90),
                 (780, 160, 0.05, 90), (725, 98, 0.05, 90), (645, 72, 0.05, 90), (570, 82, 0.1, 90), (508, 112, 0.3, 90),
                 (468, 152, 0.55, 90)]

    def tube_of(ctrl, n):
        pts = _smooth([W(px, py, z) for px, py, z, _ in ctrl], n)
        rad = np.interp(np.linspace(0, len(ctrl) - 1, len(pts)), range(len(ctrl)), [R(r) for *_, r in ctrl])
        return pts, rad

    bpts, brad = tube_of(body_ctrl, 3)
    npts, nrad = tube_of(neck_ctrl, 3)
    body = Mesh('BodySkin', smooth=True)
    _tube_into([body], lambda i: 0, body_t, bpts, brad, sides=12, cap_start=False, cap_end=False)
    neckm = Mesh('NeckSkin', smooth=True)
    _tube_into([neckm], lambda i: 0, body_t, npts, nrad, sides=12, cap_start=False, cap_end=False)

    extras = Mesh('CoilBack', smooth=True)      # the inner coil turn and the hole's centre (static)
    hump = Mesh('Hump', smooth=True)            # the mound the neck comes up out of (static)
    cen = np.array([1070.0, 420.0])
    ring_ctrl = [(1110, 662, -1.15, 78)]
    for ang in np.linspace(-80, 250, 12):
        a_ = math.radians(ang)
        ring_ctrl.append((cen[0] + math.cos(a_) * 105, cen[1] - math.sin(a_) * 105, -1.15 + 0.1 * math.sin(a_), 62))
    ring_ctrl.append((985, 662, -1.2, 62))
    rp = _smooth([W(px, py, z) for px, py, z, _ in ring_ctrl], 3)
    _tube_into([extras], lambda i: 0, body_t, rp, np.full(len(rp), R(78)), sides=10, cap_start=False, cap_end=False)
    extras.slab(dark_t, [(math.cos(a_) * R(70), math.sin(a_) * R(70)) for a_ in np.linspace(0, TAU, 10, endpoint=False)], 0.0,
                T(*W(1070, 420, -1.25)), back=True, front_uv='planar', side_mat=body_t)
    done = A.project([(body, (0, 0, 0), set()), (neckm, (0, 0, 0), set()), (extras, (0, 0, 0), set())])
    body, neckm, extras = done
    body.smooth = neckm.smooth = extras.smooth = True

    # ------------------------------------------------------------------ shorter: squeeze tail and coil (after projection)
    x_tail, x_coil = A.wx(560), A.wx(870)

    def squeeze(x):
        if x < x_tail:
            return x_tail + (x - x_tail) * 1.0          # tail kept at full length: it's a weapon now
        if x > x_coil:
            return x_coil + (x - x_coil) * 0.68
        return x
    for mesh in (body, extras):
        for g in mesh.groups.values():
            g[0] = [np.array([squeeze(p[0]), p[1], p[2]]) - [0, BURY, 0] for p in g[0]]

    # ------------------------------------------------------------------ one path for the whole worm
    # tail tip -> coil -> where the body goes into the ground -> along just under the sand -> up out of the hump -> neck ->
    # head -> a dive hole in front -> a long shaft down. Body and neck are two stretches of this one path, so a slide
    # moves the whole worm through the same hole, head first, tail last.
    bfine, bfr = tube_of(body_ctrl, 8)
    bfine[:, 0] = [squeeze(x) for x in bfine[:, 0]]
    bfine[:, 1] -= BURY                         # the tail and the coil stay under the sand
    nfine, nfr = tube_of(neck_ctrl, 8)
    tb = bfine[-1] - bfine[-2]; tb /= np.linalg.norm(tb)
    tn = nfine[1] - nfine[0]; tn /= np.linalg.norm(tn)
    # the link climbs from the buried coil to where the neck breaks the surface, coming up in line with the neck: it
    # used to come up beside it and hook round just under the floor, a kink tighter than the body's radius that
    # creased the skin as the burrow slid the neck through it
    link = _smooth([bfine[-1], bfine[-1] + tb * 0.3, nfine[0] - tn * 1.8, nfine[0] - tn * 0.6, nfine[0]], 12)
    end_dir = (nfine[-1] - nfine[-2]) / np.linalg.norm(nfine[-1] - nfine[-2])
    hole = np.array([nfine[-1][0] - 0.25, 0.0, nfine[-1][2] + 0.55])        # where the head goes into the ground
    # One wide curve from the head down into the hole (Drayton, Dec 21 2026: the dive's bend looked thin and odd; it
    # turned within less than the body's own radius just past the head, so the skin pinched as the neck slid through
    # it): a cubic from the head along its own line, bending down over ~2 m, then straight down the shaft.
    u_ = np.linspace(0.0, 1.0, 40)[:, None]
    c0, c1, c2, c3 = nfine[-1], nfine[-1] + end_dir * 0.8, hole + [0.0, 1.2, 0.0], hole
    arc = (1 - u_) ** 3 * c0 + 3 * (1 - u_) ** 2 * u_ * c1 + 3 * (1 - u_) * u_ ** 2 * c2 + u_ ** 3 * c3
    dive = np.vstack([arc, hole + np.linspace(0.0, 2.5, 12)[1:, None] * [0.0, -1.0, 0.0]])
    shaft = np.linspace(dive[-1], dive[-1] + [0, -40.0, 0], 120)[1:]
    pts = np.vstack([bfine, link[1:-1], nfine, dive[1:], shaft])
    rad = np.r_[bfr, np.linspace(bfr[-1], nfr[0], len(link) - 2), nfr, np.full(len(dive) - 1 + len(shaft), nfr[-1])]
    path = Path(pts, rad)
    nb, nl, nn = len(bfine), len(link) - 2, len(nfine)
    body_sp = Spine('B', path, 0, nb)
    neck_sp = Spine('N', path, nb + nl, nb + nl + nn)
    i_hole = nb + nl + nn + int(np.argmax(dive[1:, 1] < 0.0))
    s_hole = path.s[i_hole]                     # arc length where the dive path goes under the floor

    link_sp = Spine('L', path, nb - 1, nb + nl + 1)      # the half-buried stretch that joins body to neck
    # a skinned tube along it, so the worm stays one piece when the body is pulled through
    lpts = np.vstack([bfine[-3:-1], path.P[nb - 1:nb + nl + 1], nfine[1:3]])
    lrad = np.r_[bfr[-3:-1], path.radii[nb - 1:nb + nl + 1], nfr[1:3]]
    linkm = Mesh('LinkSkin', smooth=True)
    _tube_into([linkm], lambda i: 0, body_t, lpts, lrad, sides=12, cap_start=False, cap_end=False)
    body.binder = body_sp.binder()
    neckm.binder = neck_sp.binder()
    linkm.binder = link_sp.binder()

    # ------------------------------------------------------------------ the sand it breaks out of
    coil_c = bfine[:, [0, 2]].mean(axis=0)
    coil_dir = np.array([coil_c[0] - nfine[0][0], 0.0, coil_c[1] - nfine[0][2]]); coil_dir /= np.linalg.norm(coil_dir)

    def sand_mound(base, along):
        """Sand heaped round the neck where it breaks the surface (Drayton, Dec 20 2026: a ridge trailing off over the
        buried coil looked weird while it stood still, so just the heap). A height field, sinking just under the floor
        at its edge."""
        mesh = Mesh('Sand', smooth=True)
        side = np.array([-along[2], 0.0, along[0]])
        rng = np.random.default_rng(62)
        A_, B_ = np.linspace(-1.3, 1.3, 19), np.linspace(-1.3, 1.3, 19)
        ripple = rng.uniform(-1, 1, (len(A_), len(B_)))

        def h(i, j):
            a, b = A_[i], B_[j]
            dome = 0.42 * math.exp(-(a * a / 0.85 ** 2 + b * b / 0.9 ** 2) ** 1.4)
            edge = min(i, j, len(A_) - 1 - i, len(B_) - 1 - j)
            top = dome
            return (top - 0.04 + 0.02 * ripple[i, j] * min(top / 0.1, 1.0)) if edge > 0 else -0.05
        P = [[base * [1, 0, 1] + along * A_[i] + side * B_[j] + [0, h(i, j), 0] for j in range(len(B_))] for i in range(len(A_))]
        uv = lambda p: (p[0] * PX_PER_M / sand_m.tw, p[2] * PX_PER_M / sand_m.th)
        for i in range(len(A_) - 1):
            for j in range(len(B_) - 1):
                a, b, c, d = P[i][j], P[i + 1][j], P[i + 1][j + 1], P[i][j + 1]
                mesh.tri(sand_m, a, c, b, uv(a), uv(c), uv(b))
                mesh.tri(sand_m, a, d, c, uv(a), uv(d), uv(c))
        return mesh

    # ------------------------------------------------------------------ the maw (from v2), on the last neck joint
    lip_m = Material('burrower_lip', to_img(paint_noise(8, 8, ['#8a3a2a', '#6a2a22', '#a8503a', '#4a1a18'], [45, 30, 15, 10], 71)), rough=0.6)
    gullet_m = Material('burrower_gullet', to_img(paint_noise(8, 8, ['#4a1010', '#2a0808', '#6a1818'], [45, 40, 15], 72)),
                        emissive=(0.3, 0.03, 0.02), emissive_tex=True, rough=0.4)
    tooth_m = Material('burrower_teeth', to_img(paint_noise(4, 4, ['#d8c8a8', '#bfae8c', '#e8dcc0'], [50, 30, 20], 73)), rough=0.5)
    blood = Material('burrower_blood', to_img(paint_noise(4, 8, ['#8a1a1e', '#6a1218', '#b02a26'], [50, 35, 15], 74)), rough=0.3)
    re = R(90)
    lip = Mesh('MawLip', OUTLINE, smooth=True)
    lip.lathe(body_t, [(re * 0.99, -0.14), (re * 1.0, -0.04), (re * 1.06, 0.04), (re * 1.12, 0.1)], 12, cap_bottom=False, cap_top=False)
    lip.lathe(lip_m, [(re * 1.12, 0.1), (re * 1.1, 0.145), (re * 1.0, 0.165), (re * 0.9, 0.15)], 12, cap_bottom=False, cap_top=False)
    throat = Mesh('Throat', smooth=True)
    throat.lathe(gullet_m, [(re * 0.92, 0.152), (re * 0.72, 0.06), (re * 0.45, -0.06), (re * 0.18, -0.16), (0.001, -0.2)], 12,
                 cap_bottom=False, cap_top=False)
    rings = []
    for ri, (rr, yy, n_, ln) in enumerate(((re * 0.86, 0.14, 16, 0.1), (re * 0.64, 0.05, 13, 0.085), (re * 0.42, -0.04, 10, 0.07))):
        tm = Mesh(f'Teeth{ri}')
        for k in range(n_):
            a0 = TAU * (k + 0.5 * ri) / n_
            u = np.array([math.cos(a0), 0, math.sin(a0)]); side = np.array([-u[2], 0, u[0]])
            b = u * rr + [0, yy, 0]
            tip = u * (rr - ln) + [0, yy + ln * 0.6, 0]
            w_ = TAU * rr / n_ * 0.42
            b1, b2, b3 = b + side * w_, b - side * w_, b - u * 0.02 - [0, 0.03, 0]
            tm.ptri(tooth_m, b1, b2, tip); tm.ptri(tooth_m, b2, b3, tip); tm.ptri(tooth_m, b3, b1, tip)
        rings.append(tm)

    # ------------------------------------------------------------------ nodes
    root = Node('DuneBurrower')
    joints = {}
    for sp in (body_sp, link_sp, neck_sp):
        for nm, (p, F) in zip(sp.jnames, sp.rest()):
            nd = Node(nm, t=p); nd.r = mat_to_quat(F)
            root.add(nd); joints[nm] = (nd, p, F)
    root.add(Node('Body', body, skin=[joints[n][0] for n in body_sp.jnames]))
    root.add(Node('Neck', neckm, skin=[joints[n][0] for n in neck_sp.jnames]))
    root.add(Node('Link', linkm, skin=[joints[n][0] for n in link_sp.jnames]))
    root.add(Node('CoilBack', extras))
    root.add(Node('Hump', sand_mound(nfine[0], coil_dir)))

    head_j, hp_, hF = joints[neck_sp.jnames[-1]]
    yv = end_dir; xv = np.cross([0, 0, 1.0], yv); xv /= np.linalg.norm(xv); zv = np.cross(xv, yv)
    maw_rot = np.c_[xv, yv, zv]
    maw = Node('Maw', lip, t=hF.T @ (nfine[-1] - hp_))
    maw.r = mat_to_quat(hF.T @ maw_rot)
    head_j.add(maw)
    gape_n = Node('Gape', throat); maw.add(gape_n)
    for ri, tm in enumerate(rings):
        gape_n.add(Node(f'Teeth{ri}', tm))
    hooks = ('HookL', 'HookM', 'HookR')
    for nm, ang, ln in zip(hooks, (35, 90, 145), (1.0, 1.15, 1.0)):
        a_ = math.radians(ang)
        u = np.array([math.cos(a_), 0, math.sin(a_)])
        hm = Mesh(nm, OUTLINE * 0.6, smooth=True)
        ctrl = [np.zeros(3), u * 0.12 * ln + [0, 0.1 * ln, 0], u * 0.18 * ln + [0, 0.26 * ln, 0],
                u * 0.1 * ln + [0, 0.4 * ln, 0], u * -0.02 * ln + [0, 0.42 * ln, 0]]
        hpts = _smooth(ctrl, 3)
        _tube_into([hm], lambda i: 0, hook_t, hpts, np.linspace(0.06, 0.012, len(hpts)), sides=6, cap_end=False)
        hm.box(blood, (0.018, 0.012, 0.018), T(*(hpts[-1] + [0, -0.006, 0])))
        maw.add(Node(nm, hm, t=u * re * 1.08 + [0, 0.1, 0]))

    # dirt bursts where the head and the body go in (hidden at rest)
    dirt_m = Material('burrower_dirt', to_img(paint_noise(8, 8, ['#6a4a3a', '#4a3428', '#8a6448', '#3a2820'], [45, 30, 15, 10], 75)))
    def dirt_node(nm, at, seed):
        dm_ = Mesh(nm, OUTLINE * 0.6)
        rng = np.random.default_rng(seed)
        for i in range(14):
            a_ = TAU * i / 14 + rng.uniform(-0.2, 0.2); d_ = rng.uniform(0.35, 0.75)
            dm_.rock(dirt_m, rng.uniform(0.08, 0.16), seed + i, T(math.cos(a_) * d_, rng.uniform(0.0, 0.25), math.sin(a_) * d_), squash=0.8)
        dm_.lathe(dirt_m, [(0.85, 0.0), (0.6, 0.18), (0.4, 0.08)], 12, cap_bottom=False, cap_top=False)
        root.add(Node(nm, dm_, t=(at[0], 0.0, at[2]), s=(0.001, 0.001, 0.001)))
    for nm, at, seed in (('DirtHead', hole, 400), ('DirtBase', np.array([nfine[0][0], 0, nfine[0][2]]), 500),
                         ('DirtCoil', np.array([coil_c[0], 0, coil_c[1]]), 600)):
        dirt_node(nm, at, seed)

    # ------------------------------------------------------------------ animation helpers
    tail_pivot = body_sp.S[np.argmin(np.abs(bfine[:, 0] - A.wx(760)))]      # idle: only the tip sways
    whip_pivot = body_sp.S[np.argmin(np.abs(bfine[:, 0] - A.wx(1150)))]     # whip: the whole ground run swings
    whip_mid = body_sp.S[np.argmin(np.abs(bfine[:, 0] - A.wx(560)))]        # where the tip's lag bend starts
    neck_len = neck_sp.length
    bury = s_hole + 0.8                         # slide that takes the tail tip under the floor too

    def neck_bend(deg_z, deg_y=0.0, sway=None):
        def fn(P, S):
            Q = bend(P, S, 0.25, lambda sh: axis_rot([0, 1, 0], deg_y * sh) @ axis_rot([0, 0, 1], deg_z * sh), toward_start=False)
            if sway is not None:
                w = (S / S[-1]) ** 1.5
                Q = Q + w[:, None] * np.asarray(sway)[None, :]
            return Q
        return neck_sp.deform(fn)

    def tail_curl(up, side, sway=0.0):
        def fn(P, S):
            return bend(P, S, tail_pivot, lambda sh: axis_rot([0, 1, 0], side * sh) @ axis_rot([0, 0, 1], -up * sh), toward_start=True,
                        curl=0.35)
        return body_sp.deform(fn)

    def tail_swing(up, side, lag_up, lag_side):
        """Swing the whole ground run of the body round its base (mostly stiff, like a club), then bend the last
        stretch by the lag so the tip trails behind and snaps through."""
        def fn(P, S):
            Q = bend(P, S, whip_pivot, lambda sh: axis_rot([0, 1, 0], side * sh) @ axis_rot([0, 0, 1], -up * sh), toward_start=True,
                     curl=-0.7)
            return bend(Q, S, whip_mid, lambda sh: axis_rot([0, 1, 0], lag_side * sh) @ axis_rot([0, 0, 1], -lag_up * sh),
                        toward_start=True, curl=0.6)
        return body_sp.deform(fn)

    def dirt(nm, s_, stretch=1.0):
        s_ = max(0.001, s_)
        return {nm: {'s': (1000 * s_, 1000 * s_ * stretch, 1000 * s_)}}

    def hidden(*names):
        return {nm: {'s': (0.001, 0.001, 0.001)} for nm in names}

    # ------------------------------------------------------------------ animations
    def idle(t):                    # 4 s
        out = {}
        out.update(neck_sp.keys(neck_bend(2.5 * wave(t, 4.0), 0.0, sway=(0.05 * wave(t, 4.0, 1.0), 0.03 * wave(t, 2.0), 0.08 * wave(t, 4.0)))))
        out.update(body_sp.keys(tail_curl(6 + 4 * wave(t, 2.0), 10 * wave(t, 4.0, 0.5))))
        out.update(link_sp.keys(link_sp.rest()))
        out['Gape'] = {'s': (1 + 0.05 * wave(t, 1.0), 1, 1 + 0.05 * wave(t, 1.0))}
        for ri in range(3):
            out[f'Teeth{ri}'] = {'r': (0, (1, -1, 1)[ri] * 90 * t / 4.0, 0)}
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, 7 * wave(t, 1.0, i * 1.1))}
        return out

    BITE_LEN, BITE_AT = 1.5, 1.0

    SLITHER = 0.9

    def slither(t):                 # 0.9 s loop: moving over the sand
        """The worm travels head first along its length (toward -X; the game turns the model to its heading). A wave
        rolls down the body from the neck to the tail tip, swinging the ground run side to side and lifting
        it a little in step, so the worm reads as crawling rather than sliding. The coil bobs with each push and the
        neck sways against the body."""
        ph = TAU * t / SLITHER

        def fn(P, S):
            # travelling head first (toward -X), so the tail swings round to trail out behind the coil (toward +X)
            P = bend(P, S, whip_pivot, lambda sh: axis_rot([0, 1, 0], 280 * sh) @ axis_rot([0, 0, 1], -3 * sh),
                     toward_start=True, curl=-0.5)
            # every offset fades in and out smoothly along the body, so neighbouring stretches never pull apart
            def fade(x0, x1):                                           # 0 at x0, 1 at x1 (either order)
                u = np.clip((S - x0) / (x1 - x0), 0.0, 1.0)
                return u * u * (3 - 2 * u)
            run = np.clip(1.0 - S / whip_pivot, 0.0, 1.0)              # 0 at the coil, 1 at the tail tip
            tail_w = fade(whip_pivot + 0.8, whip_pivot - 0.2)           # the ground run, easing out into the coil
            coil_w = fade(whip_pivot - 0.3, whip_pivot + 0.4) * fade(S[-1], S[-1] - 0.7)   # 0 where the link joins
            wavep = ph + TAU * (whip_pivot - S) / 2.2                  # the wave travels toward the tip
            # Swing: each stretch of the ground run is turned (about the vertical) by an angle that follows the wave,
            # and the run is rebuilt link by link from the coil outward, so it bends without stretching or tearing.
            turn = (0.10 + 0.32 * run) * np.sin(wavep) * tail_w
            Q = P.copy()
            order = np.where(S < whip_pivot + 0.8)[0][::-1]
            for j, k in enumerate(order):
                if k + 1 >= len(P):
                    continue
                c, s_ = math.cos(turn[k]), math.sin(turn[k])
                seg = P[k] - P[k + 1]
                Q[k] = Q[k + 1] + np.array([c * seg[0] + s_ * seg[2], seg[1], -s_ * seg[0] + c * seg[2]])
            lift = 0.05 * np.maximum(np.sin(wavep + 1.2), 0.0) * tail_w
            bob = 0.035 * np.sin(2 * ph) * coil_w                       # the coil rises a little with each push
            Q[:, 1] += lift + bob
            return Q
        out = body_sp.keys(body_sp.deform(fn))
        out.update(link_sp.keys(link_sp.rest()))
        out.update(neck_sp.keys(neck_bend(-4 + 3 * math.sin(2 * ph), 9 * math.sin(ph + 0.6),
                                          sway=(0.05 * math.sin(ph + 0.6), 0.03 * math.sin(2 * ph + 0.4), 0.0))))
        out['Gape'] = {'s': (1 + 0.04 * math.sin(2 * ph), 1, 1 + 0.04 * math.sin(2 * ph))}
        for ri in range(3):
            out[f'Teeth{ri}'] = {'r': (0, (1, -1, 1)[ri] * 90 * t / SLITHER, 0)}
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, 9 * math.sin(2 * ph + i * 1.1))}
        return out

    def bite(t):                    # 1.5 s: a big, slow rear back with the maw stretched wide and shaking, then the slam
        # The wind-up has to read from across a room: the head draws far back and up, the mouth and hooks open as far
        # as they go, and it trembles at the top before it slams forward and down at BITE_AT (the hit).
        if t < BITE_AT - 0.08:
            back = ease(t / 0.75); spread = ease(t / 0.8)
        else:
            k = ramp(t, BITE_AT - 0.08, BITE_AT + 0.04); rec = ramp(t, BITE_AT + 0.12, BITE_LEN)
            back = 1 - 2.0 * k + 1.0 * rec; spread = 1 - 1.5 * k + 0.5 * rec
        shiver = math.sin(t * 2 * math.pi * 14) * ramp(t, 0.55, 0.75) * (1 - ramp(t, BITE_AT - 0.1, BITE_AT - 0.04))
        out = neck_sp.keys(neck_bend(-48 * back + 2.5 * shiver, 3.0 * shiver))
        out.update(body_sp.keys(tail_curl(6 + 10 * max(back, 0), 0.0)))      # the tail tenses with it
        out.update(link_sp.keys(link_sp.rest()))
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, (1, -1, -1)[i] * (38 * spread + 4 * shiver))}
        gape = 1 + 0.3 * max(spread, -0.3)
        out['Gape'] = {'s': (gape, 1, gape)}
        out['Maw'] = {'s': (1 + 0.16 * max(spread, 0), 1, 1 + 0.16 * max(spread, 0))}
        for ri in range(3):
            out[f'Teeth{ri}'] = {'r': (0, (1, -1, 1)[ri] * 140 * t, 0)}           # the tooth rings grind as it winds up
        return out

    def smooth_keys(keys):
        """A curve through (time, value...) keys that keeps its speed through each key (Catmull-Rom), so the
        motion flows from one pose into the next instead of stopping at every key."""
        ts = [k[0] for k in keys]
        vs = [np.asarray(k[1:], float) for k in keys]

        def at(t):
            if t <= ts[0]:
                return vs[0]
            if t >= ts[-1]:
                return vs[-1]
            i = max(j for j in range(len(ts) - 1) if ts[j] <= t)
            t0, t1 = ts[i], ts[i + 1]
            p0, p1 = vs[i], vs[i + 1]
            m0 = (vs[i + 1] - vs[i - 1]) / (ts[i + 1] - ts[i - 1]) if 0 < i else np.zeros_like(p0)
            m1 = (vs[i + 2] - vs[i]) / (ts[i + 2] - ts[i]) if i + 2 < len(ts) else np.zeros_like(p0)
            h = t1 - t0; u = (t - t0) / h
            return ((2 * u ** 3 - 3 * u ** 2 + 1) * p0 + (u ** 3 - 2 * u ** 2 + u) * h * m0
                    + (-2 * u ** 3 + 3 * u ** 2) * p1 + (u ** 3 - u ** 2) * h * m1)
        return at

    # The slam (the Sand Wave attack, Dec 20 2026: replaced the tail whip). Wind-up 1.2 s: the neck rears up and back,
    # turning toward the player, maw stretched, and trembles at the top. At SLAM_AT it drives its head down into the sand
    # in front of it (the game sends the wave from there), holds it there a moment, then draws it out again.
    # Keys: (time, bend (+ forward and down), turn (+ toward the player), gape).
    SLAM_LEN, SLAM_AT = 2.1, 1.2
    slam_keys = smooth_keys([(0.0, 0, 0, 1.0), (0.45, -8, 6, 1.15), (0.8, -12, 10, 1.3), (1.04, -12, 10, 1.32),
                             (1.2, -8, 6, 0.85), (1.5, -6, 4, 0.9), (1.9, 0, 0, 1.0), (2.1, 0, 0, 1.0)])
    base_n = nfine[0].copy()
    slam_spot = np.array([-0.2, 0.0, base_n[2] + 1.75])       # in front, toward the player (+Z faces them): AbSandWave.SLAM_REACH x 0.8

    def curve_at(c, S):
        """Points at arc lengths S along the cubic Bezier c, carried on straight past its end."""
        u = np.linspace(0, 1, 240)[:, None]
        B = ((1 - u) ** 3) * c[0] + 3 * ((1 - u) ** 2) * u * c[1] + 3 * (1 - u) * u * u * c[2] + (u ** 3) * c[3]
        L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(B, axis=0), axis=1))]
        end_t = (B[-1] - B[-2]) / np.linalg.norm(B[-1] - B[-2])
        out = np.empty((len(S), 3))
        for k, s_ in enumerate(S):
            out[k] = [np.interp(s_, L, B[:, d]) for d in range(3)] if s_ <= L[-1] else B[-1] + end_t * (s_ - L[-1])
        return out

    def rear_curve(S):
        """Reared up tall, swaying back away from the player, maw to the sky."""
        return curve_at([base_n, base_n + [0.0, 1.6, 0.05], base_n + [0.3, 2.8, -0.55], base_n + [0.2, 3.2, -0.35]], S)

    def slam_curve(S):
        """The neck driven into the sand: up out of the mound, over, and straight down into the floor at slam_spot.
        Whatever length is left over goes on under the floor."""
        return curve_at([base_n, base_n + [0.0, 1.5, -0.1], slam_spot + [-0.1, 1.5, -0.5], slam_spot], S)

    def slam_k(t):                  # 0 = the keyed bend, 1 = head in the sand
        if t < 1.04:
            return 0.0
        if t < SLAM_AT:
            return ((t - 1.04) / (SLAM_AT - 1.04)) ** 2      # accelerating into the sand
        return 1.0 - ramp(t, 1.45, 1.9)

    dirt_node('DirtSlam', slam_spot, 700)

    def slam(t):                    # 2.1 s
        bendz, turn, gape = (float(x) for x in slam_keys(t))
        shiver = math.sin(t * 2 * math.pi * 13) * ramp(t, 0.7, 0.9) * (1 - ramp(t, 1.04, 1.1))
        k = slam_k(t)
        judder = 0.04 * math.sin(t * 2 * math.pi * 11) * bump(t, SLAM_AT, 1.45)      # shoving against the sand

        def fn(P, S):
            Qa = bend(P, S, 0.25, lambda sh: axis_rot([0, 1, 0], (turn + 2.0 * shiver) * sh)
                      @ axis_rot([0, 0, 1], (bendz + 2.5 * shiver) * sh), toward_start=False)
            r = ramp(t, 0.0, 0.8) if t < SLAM_AT else 0.0
            Q = (1 - k) * ((1 - r) * Qa + r * rear_curve(S)) + k * slam_curve(S)
            Q[:, 0] += judder * (S / S[-1])
            return Q
        out = neck_sp.keys(neck_sp.deform(fn))
        out.update(body_sp.keys(body_sp.rest()))
        out.update(link_sp.keys(link_sp.rest()))
        out['Gape'] = {'s': (gape, 1, gape)}
        spread = ramp(t, 0.2, 0.9) * (1 - ramp(t, 1.1, 1.25))
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, (1, -1, -1)[i] * (34 * spread + 4 * shiver))}
        for ri in range(3):
            out[f'Teeth{ri}'] = {'r': (0, (1, -1, 1)[ri] * 120 * t, 0)}
        out.update(dirt('DirtSlam', 1.3 * ramp(t, SLAM_AT - 0.02, SLAM_AT + 0.08) * (1 - ramp(t, 1.5, 1.95)), 1.2))
        out.update(hidden('DirtHead', 'DirtBase', 'DirtCoil'))
        return out

    DEBUG.update(body_sp=body_sp, neck_sp=neck_sp, link_sp=link_sp, neck_bend=neck_bend, slam_keys=slam_keys, SLAM_AT=SLAM_AT)

    def burrow(t):                  # 2.4 s: rears, dives head first, and the whole worm follows it down the one hole
        rear = ramp(t, 0.0, 0.2) * (1 - ramp(t, 0.2, 0.4))
        u = min(max((t - 0.35) / (2.3 - 0.35), 0.0), 1.0)
        d = bury * (0.35 * u * u + 0.65 * (1 - (1 - u) ** 1.6)) if u > 0 else 0.0     # quick start, keeps pulling to the end
        out = neck_sp.keys(neck_sp.slide(d) if d > 1e-3 else neck_bend(-20 * rear))
        out.update(body_sp.keys(body_sp.slide(d)))
        out.update(link_sp.keys(link_sp.slide(d)))
        out['CoilBack'] = {'t': (0, -2.0 * ramp(t, 0.45, 1.0), 0)}
        out['Hump'] = {'t': (0, -0.5 * ramp(t, 1.8, 2.4), 0)}
        out.update(dirt('DirtHead', ramp(t, 0.5, 0.7) * (1 - 0.4 * ramp(t, 1.9, 2.4)), 1 + 0.6 * (1 - ramp(t, 0.7, 1.2))))
        out.update(dirt('DirtBase', ramp(t, 0.5, 0.8) * (1 - ramp(t, 2.0, 2.4))))
        out.update(hidden('DirtCoil'))
        out['Gape'] = {'s': (1 - 0.3 * ramp(t, 0.35, 0.6), 1, 1 - 0.3 * ramp(t, 0.35, 0.6))}
        return out

    base = nfine[0].copy()
    up_dir = np.array([0.12, 1.0, 0.3]); up_dir /= np.linalg.norm(up_dir)
    rest_neck = neck_sp.pts.copy()

    def erupt(t):                   # 1.6 s: the mouth bursts straight up out of the floor, then the worm coils back to idle
        rise = 1 - (1 - ramp(t, 0.05, 0.42)) ** 2                       # how far the head has shot up
        coil = ramp(t, 0.42, 1.15)                                      # straight column -> idle curve
        over = math.sin(math.pi * ramp(t, 0.85, 1.55))

        def fn(P, S):
            col = base[None, :] + up_dir[None, :] * (S - neck_len * (1 - rise))[:, None]   # head on top, the rest below the floor
            Q = (1 - coil) * col + coil * rest_neck
            return bend(Q, S, 0.25, lambda sh: axis_rot([0, 0, 1], -16 * over * sh), toward_start=False)
        pose = neck_sp.deform(fn)
        out = neck_sp.keys(pose)
        sink = 2.4 * (1 - ramp(t, 0.45, 1.25))                         # the coil surfaces after the head
        bob = 0.08 * math.sin(math.pi * ramp(t, 1.1, 1.6))
        out.update(body_sp.keys([(p + [0, -sink + bob, 0], F) for p, F in body_sp.rest()]))
        out.update(link_sp.keys([(p + [0, -sink + bob, 0], F) for p, F in link_sp.rest()]))
        out['CoilBack'] = {'t': (0, -sink + bob, 0)}
        out['Hump'] = {'t': (0, -0.8 * (1 - ramp(t, 0.1, 0.5)), 0)}
        out.update(dirt('DirtBase', ramp(t, 0.0, 0.1) * (1 - ramp(t, 0.6, 1.1)), 1.6))
        # no burst over the coil: it lies BURY m under the floor, so its dirt came up on bare floor away from the heap
        # (Drayton, Dec 21 2026: "a second dirt eruption spawns outside of the sand")
        out.update(hidden('DirtHead', 'DirtCoil'))
        gape = 1 + 0.25 * ramp(t, 0.0, 0.2) * (1 - ramp(t, 0.6, 1.2)) + 0.1 * over
        out['Gape'] = {'s': (gape, 1, gape)}
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, (1, -1, -1)[i] * 25 * ramp(t, 0.0, 0.2) * (1 - ramp(t, 0.7, 1.3)))}
        return out

    # Death (Drayton, Dec 20 2026): its jaws go slack and the raised neck slumps forward onto the sand, while the back
    # half of the coil sinks into the sand it came out of. It stays there. Drayton: its back part should still come up
    # out of the ground, not lie detached: the base keeps rising out of the heap of sand in an arch before the rest
    # lies down on the floor, and the heap stays put.
    neck_rad = path.radii[neck_sp.i0:neck_sp.i1]

    def die(t):                     # 2.2 s
        k = min(max((t - 0.2) / 0.6, 0.0), 1.0)
        fall = k * k                                                    # the neck drops like a dead weight
        bounce = 0.07 * math.sin(math.pi * min(max((t - 0.8) / 0.25, 0.0), 1.0))
        rear = bump(t, 0.0, 0.3)                                        # a last spasm, rearing up before it goes

        def fn(P, S):
            fwd = P[-1] - P[0]; fwd[1] = 0.0; fwd /= np.linalg.norm(fwd)
            u = S / S[-1]
            # it lands curling round toward the player's side, not as a straight log: the heading turns along it
            ang = np.radians(95.0) * u ** 1.3
            c, s_ = np.cos(ang), np.sin(ang)
            head = np.stack([c * fwd[0] + s_ * fwd[2], np.zeros_like(u), -s_ * fwd[0] + c * fwd[2]], axis=1)
            steps = np.r_[0.0, np.diff(S)] * 0.95
            lying = P[0][None, :] + np.cumsum(head * steps[:, None], axis=0)
            # Drayton: the arch's bend was awkwardly sharp (a 0.5 m hump over 40% of the neck that ended in a kink): now
            # a long, low arch over 65% of it, rising out of the heap and easing flat onto the sand with no corner
            w = np.clip(u / 0.65, 0.0, 1.0)
            arch = 0.38 * (27.0 / 4.0) * w * (1 - w) ** 2              # rises from the base, peaks at a third, lands flat
            lying[:, 1] = P[0][1] + (neck_rad * 0.85 - P[0][1]) * (w * w * (3 - 2 * w)) + arch
            Q = (1 - fall) * P + fall * lying
            Q[:, 1] += bounce * u + 0.12 * rear * u
            return Q
        out = neck_sp.keys(neck_sp.deform(fn))
        sink = 0.45 * ramp(t, 0.5, 1.9)
        nb_ = len(body_sp.js)
        out.update(body_sp.keys([(p + [0, -sink * (1.0 - 0.6 * j / max(nb_ - 1, 1)), 0], F) for j, (p, F) in enumerate(body_sp.rest())]))
        out.update(link_sp.keys([(p + [0, -sink * 0.3, 0], F) for p, F in link_sp.rest()]))
        out['CoilBack'] = {'t': (0, -sink * 0.8, 0)}
        out['Hump'] = {'t': (0, 0, 0)}
        out.update(dirt('DirtCoil', 0.9 * ramp(t, 0.6, 1.0), 0.5))      # sand heaped round the sinking coil
        out.update(hidden('DirtHead', 'DirtBase'))
        slack = ramp(t, 0.0, 0.35)
        gape = 1 + 0.35 * slack - 0.1 * ramp(t, 0.9, 1.6)
        out['Gape'] = {'s': (gape, 1, gape)}
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, (1, -1, -1)[i] * (30 * slack + 6 * bump(t, 0.8, 1.1)))}
        return out

    return root, [Anim('idle', 4.0, idle), Anim('bite', BITE_LEN, bite, fps=48), Anim('slither', SLITHER, slither, fps=40), Anim('slam', SLAM_LEN, slam, fps=48),
                  Anim('burrow', 2.4, burrow), Anim('erupt', 1.6, erupt), Anim('die', 2.2, die, fps=30)]
