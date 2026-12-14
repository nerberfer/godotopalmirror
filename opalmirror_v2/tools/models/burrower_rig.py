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
JOINT_SPACING = 0.22          # metres of spine per joint


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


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


class Spine:
    """A centre line (dense samples) with parallel-transport frames, an extension past its end (where it
    can slide to), and joints every JOINT_SPACING metres."""

    def __init__(self, name, pts, radii, extension):
        self.name = name
        full = np.vstack([pts, extension[1:]])
        self.n_rest = len(pts)
        seg = np.linalg.norm(np.diff(full, axis=0), axis=1)
        self.s = np.r_[0, np.cumsum(seg)]              # arc length of every sample
        self.P = full
        self.F = self._frames(full)
        self.radii = np.r_[radii, np.full(len(extension) - 1, radii[-1])]
        self.length = self.s[self.n_rest - 1]
        nj = max(2, int(round(self.length / JOINT_SPACING)) + 1)
        self.js = np.linspace(0, self.length, nj)          # joint arc lengths
        self.jnames = [f'{name}{k:02d}' for k in range(nj)]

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
        """Position and frame at arc length s (clamped to the extended path)."""
        s = min(max(s, 0.0), self.s[-1])
        i = int(np.clip(np.searchsorted(self.s, s) - 1, 0, len(self.s) - 2))
        f = (s - self.s[i]) / max(self.s[i + 1] - self.s[i], 1e-9)
        p = self.P[i] * (1 - f) + self.P[i + 1] * f
        Fm = self.F[i] if f < 0.5 else self.F[i + 1]
        return p, Fm

    def rest(self):
        return [self.at(s) for s in self.js]

    # ---- poses: list of (position, frame) per joint
    def slide(self, d):
        """Every joint moved d metres further along the path (into the extension)."""
        return [self.at(s + d) for s in self.js]

    def deform(self, fn):
        """fn(points (n,3) of the rest path, arc lengths) -> new points; frames follow the new tangents."""
        P0 = self.P[:self.n_rest]
        Q = fn(P0.copy(), self.s[:self.n_rest])
        t0 = np.gradient(P0, axis=0); t0 /= np.linalg.norm(t0, axis=1)[:, None]
        t1 = np.gradient(Q, axis=0); t1 /= np.linalg.norm(t1, axis=1)[:, None]
        out = []
        for s in self.js:
            i = int(np.clip(np.searchsorted(self.s[:self.n_rest], s), 0, self.n_rest - 1))
            out.append((Q[i], rot_between(t0[i], t1[i]) @ self.F[i]))
        return out

    def keys(self, pose):
        return {nm: {'T': p, 'Q': mat_to_quat(F)} for nm, (p, F) in zip(self.jnames, pose)}

    def binder(self):
        """Skin weights: each vertex follows the two joints either side of its place along the spine."""
        P = self.P[:self.n_rest]; S = self.s[:self.n_rest]; Rr = self.radii[:self.n_rest]
        T_ = np.gradient(P, axis=0); T_ /= np.linalg.norm(T_, axis=1)[:, None]

        def bind(pos):
            d = np.linalg.norm(pos[:, None, :] - P[None, :, :], axis=2) - Rr[None, :]
            i = np.argmin(np.abs(d), axis=1)
            sv = S[i] + np.einsum('ij,ij->i', pos - P[i], T_[i])
            sv = np.clip(sv, 0, self.js[-1])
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
    shadow = Material('burrower_shadow', to_img(paint_noise(8, 8, ['#3a2e3e', '#2e2434', '#4a3a48'], [60, 25, 15], 61)), rough=1.0)
    W = A.w
    R = lambda px: px / A.k

    # ------------------------------------------------------------------ shapes, in the art's layout
    body_ctrl = [(170, 606, 0.2, 4), (230, 614, 0.25, 9), (320, 626, 0.3, 20), (420, 622, 0.38, 30), (520, 614, 0.45, 48),
                 (650, 598, 0.5, 64), (800, 598, 0.5, 66), (950, 598, 0.5, 66), (1100, 596, 0.48, 64), (1250, 584, 0.38, 62),
                 (1318, 530, 0.2, 66), (1325, 450, -0.05, 64), (1300, 360, -0.32, 66), (1240, 290, -0.56, 68),
                 (1150, 268, -0.72, 66), (1060, 270, -0.8, 64), (975, 295, -0.8, 62), (915, 350, -0.72, 60),
                 (880, 440, -0.65, 58), (865, 560, -0.6, 58), (860, 662, -0.6, 58)]
    neck_ctrl = [(610, 655, 0.15, 70), (660, 560, 0.12, 96), (740, 470, 0.08, 92), (800, 360, 0.05, 90), (795, 250, 0.05, 90),
                 (765, 165, 0.05, 90), (715, 110, 0.05, 90), (645, 85, 0.05, 90), (570, 97, 0.1, 90), (512, 135, 0.3, 90),
                 (490, 165, 0.55, 90)]

    def tube_of(ctrl, n):
        pts = _smooth([W(px, py, z) for px, py, z, _ in ctrl], n)
        rad = np.interp(np.linspace(0, len(ctrl) - 1, len(pts)), range(len(ctrl)), [R(r) for *_, r in ctrl])
        return pts, rad

    bpts, brad = tube_of(body_ctrl, 3)
    npts, nrad = tube_of(neck_ctrl, 3)
    body = Mesh('BodySkin', smooth=True)
    _tube_into([body], lambda i: 0, body_t, bpts, brad, sides=12, cap_start=False)
    neckm = Mesh('NeckSkin', smooth=True)
    _tube_into([neckm], lambda i: 0, body_t, npts, nrad, sides=12, cap_start=False, cap_end=False)

    extras = Mesh('Extras', smooth=True)        # the inner coil turn, the hump, the hole's centre (static)
    cen = np.array([1070.0, 420.0])
    ring_ctrl = [(1110, 662, -1.15, 62)]
    for ang in np.linspace(-80, 250, 12):
        a_ = math.radians(ang)
        ring_ctrl.append((cen[0] + math.cos(a_) * 105, cen[1] - math.sin(a_) * 105, -1.15 + 0.1 * math.sin(a_), 62))
    ring_ctrl.append((985, 662, -1.2, 62))
    rp = _smooth([W(px, py, z) for px, py, z, _ in ring_ctrl], 3)
    _tube_into([extras], lambda i: 0, body_t, rp, np.full(len(rp), R(62)), sides=10, cap_start=False, cap_end=False)
    extras.ellipsoid(body_t, R(130), R(110), 0.45, segs=10, rings=5, m=T(*W(645, 590, -0.1)))
    extras.slab(dark_t, [(math.cos(a_) * R(70), math.sin(a_) * R(70)) for a_ in np.linspace(0, TAU, 10, endpoint=False)], 0.0,
                T(*W(1070, 420, -1.25)), back=True, front_uv='planar', side_mat=body_t)
    shade = Mesh('Shadow')
    for x0, x1, zc, dz in ((300, 1460, 0.45, 0.12), (700, 1380, -0.3, 0.4)):
        p0, p1 = W(x0, 660), W(x1, 660)
        ring = [((p0[0] + p1[0]) / 2 + math.cos(a) * (p1[0] - p0[0]) / 2, math.sin(a) * dz) for a in np.linspace(0, TAU, 12, endpoint=False)]
        shade.slab(shadow, ring, 0.0, M(T(0, 0.008, zc), Rx(-90)), back=False, front_uv='planar')

    done = A.project([(body, (0, 0, 0), set()), (neckm, (0, 0, 0), set()), (extras, (0, 0, 0), set()), (shade, (0, 0, 0), {shadow})])
    body, neckm, extras, shade = done
    body.smooth = neckm.smooth = extras.smooth = True

    # ------------------------------------------------------------------ shorter: squeeze tail and coil (after projection)
    x_tail, x_coil = A.wx(560), A.wx(870)

    def squeeze(x):
        if x < x_tail:
            return x_tail + (x - x_tail) * 1.0          # tail kept at full length: it's a weapon now
        if x > x_coil:
            return x_coil + (x - x_coil) * 0.68
        return x
    for mesh in (body, extras, shade):
        for g in mesh.groups.values():
            g[0] = [np.array([squeeze(p[0]), p[1], p[2]]) for p in g[0]]

    # ------------------------------------------------------------------ spines
    bfine, bfr = tube_of(body_ctrl, 8)
    bfine[:, 0] = [squeeze(x) for x in bfine[:, 0]]
    bend_down = bfine[-1] + np.array([0, -4.0, 0])
    body_sp = Spine('B', bfine, bfr, np.linspace(bfine[-1], bend_down, 20))

    nfine, nfr = tube_of(neck_ctrl, 8)
    end_dir = (nfine[-1] - nfine[-2]) / np.linalg.norm(nfine[-1] - nfine[-2])
    hole = np.array([nfine[-1][0] - 0.25, 0.0, nfine[-1][2] + 0.55])        # where the head goes into the ground
    dive = _smooth([nfine[-1], nfine[-1] + end_dir * 0.3, hole + [0.0, 0.55, -0.05], hole + [0, 0.0, 0.0],
                    hole + [0.05, -0.9, -0.1], hole + [0.05, -4.5, -0.2]], 8)
    neck_sp = Spine('N', nfine, nfr, dive)

    body.binder = body_sp.binder()
    neckm.binder = neck_sp.binder()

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
    for sp in (body_sp, neck_sp):
        for nm, (p, F) in zip(sp.jnames, sp.rest()):
            nd = Node(nm, t=p); nd.r = mat_to_quat(F)
            root.add(nd); joints[nm] = (nd, p, F)
    root.add(Node('Body', body, skin=[joints[n][0] for n in body_sp.jnames]))
    root.add(Node('Neck', neckm, skin=[joints[n][0] for n in neck_sp.jnames]))
    root.add(Node('Extras', extras))
    root.add(Node('Shadow', shade))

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
    for nm, at, seed in (('DirtHead', hole, 400), ('DirtBody', np.array([bfine[-1][0], 0, bfine[-1][2]]), 500)):
        dm_ = Mesh(nm, OUTLINE * 0.6)
        rng = np.random.default_rng(seed)
        for i in range(14):
            a_ = TAU * i / 14 + rng.uniform(-0.2, 0.2); d_ = rng.uniform(0.35, 0.75)
            dm_.rock(dirt_m, rng.uniform(0.08, 0.16), seed + i, T(math.cos(a_) * d_, rng.uniform(0.0, 0.25), math.sin(a_) * d_), squash=0.8)
        dm_.lathe(dirt_m, [(0.85, 0.0), (0.6, 0.18), (0.4, 0.08)], 12, cap_bottom=False, cap_top=False)
        root.add(Node(nm, dm_, t=(at[0], 0.0, at[2]), s=(0.001, 0.001, 0.001)))

    # ------------------------------------------------------------------ animation helpers
    tail_pivot = body_sp.s[np.argmin(np.abs(bfine[:, 0] - A.wx(760)))]     # where the tail starts bending
    neck_len, body_len = neck_sp.length, body_sp.length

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
            Q = bend(P, S, tail_pivot, lambda sh: axis_rot([0, 1, 0], side * sh) @ axis_rot([0, 0, 1], -up * sh), toward_start=True,
                     curl=0.35)
            if sway:
                w = np.clip((tail_pivot - S) / tail_pivot, 0, 1) ** 1.5
                Q[:, 2] += w * sway
            return Q
        return body_sp.deform(fn)

    def dirt(nm, s_, stretch=1.0):
        s_ = max(0.001, s_)
        return {nm: {'s': (1000 * s_, 1000 * s_ * stretch, 1000 * s_)}}

    # ------------------------------------------------------------------ animations
    def idle(t):                    # 4 s
        out = {}
        out.update(neck_sp.keys(neck_bend(2.5 * wave(t, 4.0), 0.0, sway=(0.05 * wave(t, 4.0, 1.0), 0.03 * wave(t, 2.0), 0.08 * wave(t, 4.0)))))
        out.update(body_sp.keys(tail_curl(6 + 4 * wave(t, 2.0), 10 * wave(t, 4.0, 0.5))))
        out['Gape'] = {'s': (1 + 0.05 * wave(t, 1.0), 1, 1 + 0.05 * wave(t, 1.0))}
        for ri in range(3):
            out[f'Teeth{ri}'] = {'r': (0, (1, -1, 1)[ri] * 90 * t / 4.0, 0)}
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, 7 * wave(t, 1.0, i * 1.1))}
        return out

    def bite(t):                    # 0.8 s: rears up and back, mouth wide, slams forward and down
        if t < 0.45:
            back = ease(t / 0.45); spread = back
        else:
            k = ramp(t, 0.45, 0.57); rec = ramp(t, 0.6, 0.8)
            back = 1 - 2.2 * k + 1.2 * rec; spread = 1 - 1.6 * k + 0.6 * rec
        out = neck_sp.keys(neck_bend(-30 * back))
        out.update(body_sp.keys(body_sp.rest()))
        for i, nm in enumerate(hooks):
            out[nm] = {'r': (0, 0, (1, -1, -1)[i] * 22 * spread)}
        gape = 1 + 0.12 * max(spread, -0.4)
        out['Gape'] = {'s': (gape, 1, gape)}
        out['Maw'] = {'s': (1 + 0.08 * max(spread, 0), 1, 1 + 0.08 * max(spread, 0))}
        return out

    def tail_whip(t):               # 1.4 s: tail coils up behind (wind-up), then lashes round across the front
        wind = ramp(t, 0.0, 0.55)
        strike = ramp(t, 0.68, 0.86)
        settle = ramp(t, 0.95, 1.4)
        over = math.sin(math.pi * ramp(t, 0.78, 1.05)) * (1 - settle)
        up = 120 * wind * (1 - strike) + 25 * strike * (1 - settle)
        side = -60 * wind * (1 - strike) + (120 * strike + 30 * over) * (1 - settle)
        out = body_sp.keys(tail_curl(up, side))
        lean = -10 * wind * (1 - strike) + 14 * strike * (1 - settle)      # the neck leans into the swing
        out.update(neck_sp.keys(neck_bend(0, lean)))
        out['Gape'] = {'s': (1 + 0.15 * wind * (1 - settle), 1, 1 + 0.15 * wind * (1 - settle))}
        return out

    def burrow(t):                  # 2.0 s: rears, dives head first; the neck and then the body pour in after it
        rear = ramp(t, 0.0, 0.18) * (1 - ramp(t, 0.18, 0.35))
        dn = (neck_len + 0.6) * ramp(t, 0.35, 1.3) ** 1.3
        db = (body_len + 0.3) * ramp(t, 0.7, 2.0) ** 1.2
        out = neck_sp.keys(neck_sp.slide(dn) if dn > 1e-3 else neck_bend(-20 * rear))
        out.update(body_sp.keys(body_sp.slide(db)))
        out['Extras'] = {'t': (0, -2.0 * ramp(t, 0.9, 1.7), 0)}
        out['Shadow'] = {'s': (max(0.001, 1 - ramp(t, 1.2, 2.0)),) * 3}
        out.update(dirt('DirtHead', ramp(t, 0.55, 0.75) * (1 - 0.35 * ramp(t, 1.2, 1.8)), 1 + 0.6 * (1 - ramp(t, 0.75, 1.3))))
        out.update(dirt('DirtBody', ramp(t, 0.9, 1.1) * (1 - 0.35 * ramp(t, 1.6, 2.0)), 1 + 0.6 * (1 - ramp(t, 1.1, 1.6))))
        out['Gape'] = {'s': (1 - 0.3 * ramp(t, 0.35, 0.6), 1, 1 - 0.3 * ramp(t, 0.35, 0.6))}
        return out

    def erupt(t):                   # 1.4 s: dirt blows out, the head bursts up out of the hole, the body follows
        dn = (neck_len + 0.6) * (1 - ramp(t, 0.1, 0.8))
        db = (body_len + 0.3) * (1 - ramp(t, 0.25, 1.2))
        over = math.sin(math.pi * ramp(t, 0.75, 1.3))
        out = neck_sp.keys(neck_sp.slide(dn) if dn > 1e-3 else neck_bend(-18 * over))
        out.update(body_sp.keys(body_sp.slide(db)))
        out['Extras'] = {'t': (0, -2.0 * (1 - ramp(t, 0.5, 1.1)), 0)}
        out['Shadow'] = {'s': (max(0.001, ramp(t, 0.4, 1.2)),) * 3}
        out.update(dirt('DirtHead', ramp(t, 0.0, 0.12) * (1 - ramp(t, 0.6, 1.2)), 1.5))
        out.update(dirt('DirtBody', ramp(t, 0.2, 0.32) * (1 - ramp(t, 0.9, 1.4)), 1.5))
        out['Gape'] = {'s': (1 + 0.18 * over, 1, 1 + 0.18 * over)}
        return out

    return root, [Anim('idle', 4.0, idle), Anim('bite', 0.8, bite), Anim('tail_whip', 1.4, tail_whip),
                  Anim('burrow', 2.0, burrow), Anim('erupt', 1.4, erupt)]
