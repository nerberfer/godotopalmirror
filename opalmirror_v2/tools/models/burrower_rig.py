"""Dune Burrower v4: a segmented worm on one chain of joints, moved the way a worm moves.

`burrower_body.py` builds the skin, legs, mouth and hooks. This file has the path it lies on, the skeleton and the clips.

The worm is one tube from a tail tip under the floor (`STUB_DEPTH`) up through the sand to the mouth. A pose is a field of
directions along it (`Pose.t`, one unit vector a sample), so blending two poses turns the body and never shortens it.
Three things make it read as a worm (Drayton, Dec 21 2026: "i wish its animations read more like a worm"):
  - `lag`: a move starts at the base in the sand and runs up to the mouth (attacks land together: `hits`);
  - `ripple`: bends that travel along the body instead of the whole neck swaying at once;
  - `squeeze`: rings of muscle travelling along it, each stretch getting thicker as it bunches and thinner as it reaches.
The joints sit directly under the root and are keyed in model space.
"""
import math
import os
from types import SimpleNamespace

import numpy as np

from burrower_body import body, mouth, revolve
from glb_kit import Anim, Material, Mesh, Node, PX_PER_M, mat_to_quat, paint_noise, to_img
from sandstone_enemies import OUTLINE, TAU, _smooth

JOINT_SPACING = 0.15          # metres of worm per joint
STUB_DEPTH = 2.2              # under the floor the neck ends in a stub this deep: only the neck and head ever show (Drayton, Dec 20 2026)
STUB_EASE = 0.7               # how far it runs on along the neck's line before turning straight down
TAIL = 1.5                    # the stub tapers to its tip over this much
PPM = 240.0                   # the concept drawing's pixels per metre (the neck's line is measured on it)
FPS = 30


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    """0 -> 1 -> 0 over [a, b]."""
    return math.sin(math.pi * min(max((t - a) / (b - a), 0.0), 1.0))


def ramp(t, t0, t1):
    return ease((t - t0) / (t1 - t0))


def unit(v):
    return v / np.maximum(np.linalg.norm(v, axis=-1, keepdims=True), 1e-9)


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



class Pose:
    """t: the body's direction at every sample of the neck, f: the flat way it leans there (its belly turns that way),
    base: where its foot is, from its rest place."""

    def __init__(self, t, f, base=(0.0, 0.0, 0.0)):
        self.t, self.base = unit(np.asarray(t, float)), np.asarray(base, float)
        self.f = unit(np.broadcast_to(np.asarray(f, float), self.t.shape) * [1, 0, 1])


def dune_burrower(look=None, more=None):
    """look: how a variant differs (burrower_boss.py: `at` the drawing's point that stands over the origin, `stub` how much
    of it is buried, `slam` where the head goes in from there, `hooks` their lengths, and what `body` and `mouth` take);
    more(rig): its extra clips, given everything built here."""
    look = look or {}
    # ------------------------------------------------------------------ the line it lies on
    at_x, at_z = look.get('at', (800.0, 0.0))
    stub_depth = look.get('stub', STUB_DEPTH)
    W = lambda px, py, z: np.array([(px - at_x) / PPM, (660.0 - py) / PPM, z - at_z])
    neck_ctrl = [(610, 655, 0.15, 86), (660, 560, 0.12, 92), (740, 470, 0.08, 92), (800, 360, 0.05, 90), (805, 255, 0.05, 90),
                 (780, 160, 0.05, 90), (725, 98, 0.05, 90), (645, 72, 0.05, 90), (570, 82, 0.1, 90), (508, 112, 0.3, 90),
                 (468, 152, 0.55, 90)]
    nfine = _smooth([W(px, py, z) for px, py, z, _ in neck_ctrl], 8)
    nfr = np.interp(np.linspace(0, len(neck_ctrl) - 1, len(nfine)), range(len(neck_ctrl)), [r / PPM for *_, r in neck_ctrl])
    tn = unit(nfine[1] - nfine[0])
    flat = tn * [1, 0, 1]
    s_c = [nfine[0], nfine[0] - tn * STUB_EASE, nfine[0] - flat * 0.3 + [0, -stub_depth + STUB_EASE, 0],
           nfine[0] - flat * 0.3 + [0, -stub_depth, 0]]
    u = np.linspace(0, 1, 400)[:, None]
    B = (1 - u) ** 3 * s_c[0] + 3 * (1 - u) ** 2 * u * s_c[1] + 3 * (1 - u) * u * u * s_c[2] + u ** 3 * s_c[3]
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(B, axis=0), axis=1))]
    n = int(round(L[-1] / 0.05))
    stub = np.array([[np.interp(x, L, B[:, d]) for d in range(3)] for x in np.linspace(0, L[-1], n + 1)])[::-1]
    k = np.clip(np.linspace(0, L[-1], n + 1) / TAIL, 0, 1)
    stub_r = nfr[0] * (0.16 + 0.84 * np.sin(k * math.pi / 2) ** 0.9)

    # One path for the whole worm: tail tip, up to the neck's base, the neck, then a wide curve from the head down into a
    # hole in front (never tighter than the body can bend) and a long shaft. The burrow slides it along this.
    end_dir = unit(nfine[-1] - nfine[-2])
    hole = np.array([nfine[-1][0] - 0.25, 0.0, nfine[-1][2] + 0.55])
    v = np.linspace(0.0, 1.0, 40)[:, None]
    c0, c1, c2, c3 = nfine[-1], nfine[-1] + end_dir * 0.8, hole + [0.0, 1.2, 0.0], hole
    arc = (1 - v) ** 3 * c0 + 3 * (1 - v) ** 2 * v * c1 + 3 * (1 - v) * v ** 2 * c2 + v ** 3 * c3
    shaft = hole + np.linspace(0.0, 42.0, 260)[1:, None] * [0.0, -1.0, 0.0]
    pts = np.vstack([stub, nfine[1:], arc[1:], shaft])
    ns, nn = len(stub), len(nfine)
    path = Path(pts, np.r_[stub_r, nfr[1:], np.full(len(pts) - ns - nn + 1, nfr[-1])])
    s_base, s_head = path.s[ns - 1], path.s[ns + nn - 2]
    s_hole = path.s[ns + nn - 2 + int(np.argmax(arc[1:, 1] <= 1e-6)) + 1]
    LEN = s_head - s_base
    js = np.linspace(0.0, s_head, int(round(s_head / JOINT_SPACING)) + 1)
    names = [f'W{i:02d}' for i in range(len(js))]
    top = path.F[int(np.argmax(pts[:ns + nn, 1]))]                             # the back is up where the neck is highest
    back_deg = math.degrees(math.atan2(top[1, 2], top[1, 0]))

    # ------------------------------------------------------------------ nodes
    skin, legs = body(path, s_head, js, back_deg, OUTLINE, look)
    root = Node('DuneBurrower')
    rest_F = [path.at(s) for s in js]
    joints = []
    for nm, (p, F) in zip(names, rest_F):
        nd = Node(nm, t=p); nd.r = mat_to_quat(F)
        root.add(nd); joints.append(nd)
    root.add(Node('Skin', skin, skin=joints), Node('LegSkin', legs, skin=joints))

    re = 0.375
    lip, throat, teeth, hook = mouth(re, OUTLINE, look)
    hp_, hF = rest_F[-1]
    xv = np.cross([0, 0, 1.0], end_dir); xv /= np.linalg.norm(xv)
    maw = Node('Maw', lip, t=hF.T @ (nfine[-1] - hp_))
    maw.r = mat_to_quat(hF.T @ np.c_[xv, end_dir, np.cross(xv, end_dir)])
    joints[-1].add(maw)
    gape_n = Node('Gape', throat); maw.add(gape_n)
    for ri, tm in enumerate(teeth):
        (maw if ri == 0 else gape_n).add(Node(f'Teeth{ri}', tm))
    # three on each side of the face, mirrored (Drayton, Dec 21 2026: "matching 3 spikes coming out of the other side")
    HOOKS = (('HookL', 35, 0.95), ('HookM', 90, 1.12), ('HookR', 145, 1.0),
             ('HookL2', 325, 0.95), ('HookM2', 270, 1.12), ('HookR2', 215, 1.0))
    HOOKS = tuple((nm, ang, ln * k) for (nm, ang, ln), k in zip(HOOKS, look.get('hooks', (1.0,) * 6)))
    for nm, ang, ln in HOOKS:
        a = math.radians(ang)
        hm = Mesh(nm, hook.outline, smooth=True)
        hm.groups = {mt: [[np.asarray(p) * ln for p in ps], uv] for mt, (ps, uv) in hook.groups.items()}
        maw.add(Node(nm, hm, t=np.array([math.cos(a), 0, math.sin(a)]) * re * 1.1 + [0, 0.05, 0], r=(0, -ang, 0)))

    # the sand: the heap round its neck, and the craters thrown up where it breaks the floor (the game gives them its live
    # sand, scripts/Visual/live_sand.gd)
    sand_m = Material('burrower_sand', to_img(paint_noise(16, 16, ['#c9a97c', '#b8966a', '#d8bb8e', '#a98a60'], [40, 30, 20, 10], 61)), rough=1.0)
    HEAP = 1.3

    def heap():
        mesh = Mesh('Sand', smooth=True)
        rng = np.random.default_rng(62)
        A = np.linspace(-HEAP, HEAP, 19)
        rough_ = rng.uniform(-1, 1, (19, 19))

        def pt(i, j):
            a, b = A[i], A[j]
            d = 0.42 * math.exp(-(a * a / 0.85 ** 2 + b * b / 0.9 ** 2) ** 1.4)
            y = d - 0.04 + 0.02 * rough_[i, j] * min(d / 0.1, 1.0) if 0 < min(i, j, 18 - i, 18 - j) else -0.05
            return nfine[0] * [1, 0, 1] + [a, y, b]
        for i in range(18):
            for j in range(18):
                a, b, c, d = pt(i, j), pt(i, j + 1), pt(i + 1, j + 1), pt(i + 1, j)
                mesh.ptri(sand_m, a, b, c); mesh.ptri(sand_m, a, c, d)
        return mesh

    root.add(Node('Hump', heap()))

    def crater(nm, at, seed):
        """A torn ring of sand pushed up round a hole (hidden at rest)."""
        mesh = Mesh(nm, smooth=True)
        rng = np.random.default_rng(seed)
        ph = rng.uniform(0, TAU, 4)

        def mod(a, j):
            w = 0.10 * math.sin(3 * a + ph[0]) + 0.08 * math.sin(5 * a + ph[1]) + 0.05 * math.sin(9 * a + ph[2])
            return 1 + w * (1.4 - 0.25 * j), (0.0, 0.03, 0.075, 0.05, 0.0)[j] * (math.sin(3 * a + ph[3]) + 0.5 * math.sin(5 * a + ph[1]))
        revolve(mesh, sand_m, [(1.1, -0.04), (0.8, 0.1), (0.56, 0.27), (0.42, 0.16), (0.3, -0.05)], 26, mod)
        root.add(Node(nm, mesh, t=(at[0], 0.0, at[2]), s=(0.001, 0.001, 0.001)))

    base0 = nfine[0].copy()
    slam_spot = np.array(look['slam'] if 'slam' in look else [-0.2, 0.0, base0[2] + 1.75])       # in front, toward the player (+Z faces them): AbSandWave.SLAM_REACH x 0.8
    for nm, at, seed in (('DirtHead', hole, 400), ('DirtBase', base0, 500), ('DirtSlam', slam_spot, 700)):
        crater(nm, at, seed)

    # ------------------------------------------------------------------ poses
    N = 90
    S = np.linspace(0, LEN, N)                  # the neck, sampled; U runs 0 at the sand to 1 at the mouth
    U, ds = S / LEN, LEN / (N - 1)
    REST_P = np.array([path.at(s_base + s)[0] for s in S])
    REST = Pose(np.gradient(REST_P, axis=0), (-1, 0, 0))
    STUB_S = js[js < s_base - 1e-6]
    STUB_T = np.array([path.at(s)[1][:, 1] for s in np.linspace(0, s_base, 60)])
    UP = np.array([0.0, 1.0, 0.0])

    def curve(ctrl, f):
        """A pose from points (forward, up, sideways) in metres from the neck's foot; forward is the flat direction f."""
        f = unit(np.array([f[0], 0.0, f[1]], float))
        side = np.cross(UP, f)
        P = _smooth([a * f + b * UP + (c[0] if c else 0.0) * side for a, b, *c in ctrl], 24)
        l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        T_ = unit(np.gradient(P, axis=0))
        return Pose(np.array([[np.interp(s, l, T_[:, d]) for d in range(3)] for s in S]), f)

    def through(P, f):
        return Pose(np.gradient(P, axis=0), f)

    def mix(a, b, w):
        """Pose a turned toward b by w (a number, or one for each sample)."""
        w = np.broadcast_to(np.asarray(w, float), (N,))[:, None]
        dot = np.clip(np.sum(a.t * b.t, 1, keepdims=True), -1, 1)
        th = np.arccos(dot)
        flat_ = th < 1e-3
        sn = np.where(flat_, 1.0, np.sin(th))
        t = np.where(flat_, a.t, (np.sin((1 - w) * th) * a.t + np.sin(w * th) * b.t) / sn)
        return Pose(t, a.f * (1 - w) + b.f * w, a.base + (b.base - a.base) * w[0])

    def play(keys, t, lag=0.0, hits=()):
        """The pose at time t through keys [(time, pose, curve)]: each sample runs `lag` seconds behind the sand by the
        time you reach the mouth, except that everything arrives together at the times in `hits`.
        curve: how it comes into that key: 'ease', 'flow' (no stop), 'fast' (speeding up into it), 'out' (slowing)."""
        sh = lag * U
        for h in hits:
            sh = sh * min(1.0, abs(t - h) / 0.16) if t <= h else sh * min(1.0, (t - h) / 0.3)
        tt = np.clip(t - sh, keys[0][0], keys[-1][0])
        out = keys[0][1]
        for (t0, _, _), (t1, p1, cv) in zip(keys, keys[1:]):
            x = np.clip((tt - t0) / (t1 - t0), 0, 1)
            x = {'ease': x * x * (3 - 2 * x), 'flow': x, 'fast': x ** 2.2, 'out': 1 - (1 - x) ** 2}[cv]
            out = mix(out, p1, x)
        return out

    def ripple(p, side, up):
        """Bends the pose by per-sample angles (radians): sideways, and up/down."""
        s_ = unit(np.cross(UP, p.t) + 1e-4)
        v_ = np.cross(p.t, s_)
        return Pose(p.t + np.tan(np.clip(side, -1, 1))[:, None] * s_ + np.tan(np.clip(up, -1, 1))[:, None] * v_, p.f, p.base)

    def squeeze(t, period, waves, amp, up=True):
        """Rings of muscle running along the worm: how long each sample is drawn out (+) or bunched (-)."""
        return amp * np.sin(TAU * (waves * U - t / period * (1 if up else -1)))

    def keys_of(p, long=0.0):
        """Joint keys of the whole worm for a pose. long: per-sample stretch; what bunches gets fatter."""
        long = np.broadcast_to(np.asarray(long, float), (N,)) * np.clip((1 - U) / 0.12, 0, 1)       # the mouth keeps its size
        step = p.t * (1 + long)[:, None]
        P = REST_P[0] + p.base + np.vstack([[0, 0, 0], np.cumsum((step[1:] + step[:-1]) / 2 * ds, axis=0)])
        fat = 1 - 0.75 * long
        # under the sand the stub carries on along the neck's own line, then hangs as it rests
        ss = np.linspace(0, s_base, 60)
        w = np.exp(-((s_base - ss) / 0.55))[:, None]
        st = unit(STUB_T * (1 - w) + p.t[0] * w)
        dd = ss[1] - ss[0]
        below = P[0] - np.vstack([np.cumsum(((st[1:] + st[:-1]) / 2 * dd)[::-1], axis=0)[::-1], [0, 0, 0]])
        A, T_, G = np.r_[ss[:-1], s_base + S], np.vstack([st[:-1], p.t]), np.r_[np.full(59, fat[0]), fat]
        P = np.vstack([below[:-1], P])
        Fl = np.vstack([p.f[0] * w[:-1] + np.array([-1.0, 0, 0]) * (1 - w[:-1]), p.f])
        at = lambda X: np.array([[np.interp(s, A, X[:, d]) for d in range(3)] for s in js])
        return joint_keys(at(P), unit(at(T_)), at(Fl), np.interp(js, A, G))

    def upright(t, f):
        """The frame of a stretch running along t whose belly faces the way it leans (f), or the floor once it's level."""
        side = np.cross(UP, f)
        side = unit(side - t * np.dot(side, t))
        return np.c_[np.cross(side, t), t, side]

    REST_UP = [upright(F[:, 1], np.array([-1.0, 0, 0])) for _, F in rest_F]

    def joint_keys(P, T_, Fl, fat):
        return {nm: {'T': P[i], 'Q': mat_to_quat(upright(T_[i], unit(Fl[i])) @ REST_UP[i].T @ rest_F[i][1]), 's': (fat[i], 1.0, fat[i])}
                for i, nm in enumerate(names)}

    def slide(d, wob=0.0, t=0.0):
        """The whole worm d metres further along its path, pulled through in gulps."""
        w = wob * np.sin(TAU * (js / 1.5 - t * 2.2))
        at = [path.at(s + d + x) for s, x in zip(js, w)]
        fat = 1 + 0.75 * wob * TAU / 1.5 * np.cos(TAU * (js / 1.5 - t * 2.2)) * -1.0
        fat[-3:] = 1
        return {nm: {'T': p, 'Q': mat_to_quat(F), 's': (fat[i], 1.0, fat[i])} for i, (nm, (p, F)) in enumerate(zip(names, at))}

    def jaws(open_, hooks=None, t=0.0, gulp=0.0):
        """The mouth: open_ 0 puckered .. 1 wide; hooks -1 closed in over it .. 1 spread; gulp: the rows swallow in turn."""
        hooks = open_ if hooks is None else hooks
        out = {'Maw': {'s': (0.93 + 0.2 * open_, 1.0 + 0.05 * open_, 0.93 + 0.2 * open_)},
               'Gape': {'s': (0.82 + 0.3 * open_, 1.0, 0.82 + 0.3 * open_)}}
        for ri in range(3):
            g = 1 + gulp * math.sin(TAU * t - ri * 1.1) - (0.10 - 0.10 * open_ if ri == 0 else 0.0)
            out[f'Teeth{ri}'] = {'s': (g, 1, g)}
        for i, (nm, _, _) in enumerate(HOOKS):
            out[nm] = {'r': (0, 0, -34 * hooks + 5 * gulp / 0.05 * math.sin(TAU * t + i % 3 * 1.3))}
        return out

    def dirt(nm, s_, tall=1.0):
        s_ = max(0.001, s_)
        return {nm: {'s': (1000 * s_, 1000 * s_ * tall, 1000 * s_)}}

    NO_DIRT = {nm: {'s': (1, 1, 1)} for nm in ('DirtHead', 'DirtBase', 'DirtSlam')}

    def frame(*parts):
        out = dict(NO_DIRT)
        for p in parts:
            out.update(p)
        return out

    AIM = (end_dir[0], end_dir[2])                           # where the mouth looks at rest (flat)
    ENV = np.sin(math.pi * np.clip(U, 0, 1)) ** 0.8          # bends that leave the foot and the mouth where they point

    # ------------------------------------------------------------------ clips
    IDLE = 4.0

    def idle(t):
        """Reared out of the sand, never still: slow bends climb the neck while the mouth stays on you, and it swallows."""
        a = TAU * t / IDLE
        p = ripple(REST, 0.20 * ENV * np.sin(a - 4.2 * U) + 0.07 * ENV * np.sin(2 * a - 7.0 * U + 1.0),
                   0.10 * ENV * np.sin(2 * a - 4.5 * U) + 0.05 * np.sin(a + 0.6) * U)
        return frame(keys_of(p, squeeze(t, IDLE / 2, 1.3, 0.085)), jaws(0.12 + 0.12 * math.sin(a), 0.05 * math.sin(2 * a), t, 0.05))

    SLITHER = 1.0
    low = curve([(0, 0), (-0.12, 0.8), (0.2, 1.5), (0.85, 1.72), (1.5, 1.45), (2.1, 1.2), (2.65, 1.2)], (-1, 0))
    hunched = curve([(0, 0), (-0.32, 0.8), (-0.1, 1.65), (0.55, 2.1), (1.15, 1.75), (1.55, 1.25), (2.0, 1.05)], (-1, 0))

    def slither(t):
        """Ploughing through the sand: it reaches out long and thin, then bunches up and drags itself after its head, while
        an S runs back along it."""
        a = TAU * t / SLITHER
        reach = 0.5 - 0.5 * np.cos(a - 1.3 * U)
        p = ripple(mix(hunched, low, reach), 0.26 * (0.35 + 0.65 * ENV) * np.sin(a + 5.0 * U), 0.05 * np.sin(2 * a + 4.0 * U))
        p.base = np.array([-0.10 * math.sin(a), 0.05 * math.cos(a), 0.05 * math.sin(a + 1.0)])
        return frame(keys_of(p, 0.13 * np.sin(a - 1.3 * U - 1.2)), jaws(0.1 + 0.1 * math.sin(a), 0.1 * math.sin(a), t, 0.04))

    # Bite (AbBite): it bunches down, draws back into a coil with the mouth wide, then the coil lets go and the whole neck
    # goes out at you, landing at BITE_AT.
    BITE_LEN, BITE_AT = 1.5, 1.0
    crouch = curve([(0, 0), (-0.45, 0.6), (-0.5, 1.35), (0.05, 1.85), (0.65, 1.65), (0.85, 1.15), (1.15, 0.85)], AIM)
    coil = curve([(0, 0), (-0.72, 0.62), (-1.05, 1.45), (-0.62, 2.15), (0.0, 2.1), (0.35, 1.72), (0.85, 1.62)], AIM)
    coil2 = curve([(0, 0), (-0.86, 0.55), (-1.28, 1.35), (-0.9, 2.12), (-0.25, 2.18), (0.12, 1.82), (0.62, 1.76)], AIM)
    strike = curve([(0, 0), (0.3, 0.95), (0.95, 1.5), (1.85, 1.6), (2.7, 1.4), (3.35, 1.12)], AIM)
    spent = curve([(0, 0), (0.25, 0.95), (0.85, 1.5), (1.65, 1.45), (2.25, 0.95), (2.6, 0.55)], AIM)
    bite_keys = [(0.0, REST, ''), (0.28, crouch, 'ease'), (0.62, coil, 'ease'), (0.88, coil2, 'flow'), (BITE_AT, strike, 'fast'),
                 (1.07, strike, 'flow'), (1.24, spent, 'out'), (BITE_LEN, REST, 'ease')]

    def bite(t):
        p = play(bite_keys, t, 0.07, (BITE_AT, BITE_LEN))
        shiver = ramp(t, 0.5, 0.75) * (1 - ramp(t, 0.86, 0.92))
        shock = math.exp(-(t - BITE_AT) * 9) if t >= BITE_AT else 0.0
        p = ripple(p, 0.035 * shiver * np.sin(TAU * 11 * t - 6 * U) + 0.10 * shock * np.sin(TAU * 8 * (t - BITE_AT) - 5 * U) * U,
                   0.03 * shiver * np.sin(TAU * 9 * t - 5 * U))
        bunch = -0.16 * ramp(t, 0.05, 0.6) * (1 - ramp(t, 0.88, 0.97)) + 0.17 * bump(t, 0.9, 1.2)
        wave = 0.09 * np.sin(TAU * (1.4 * U - 2.4 * t)) * ramp(t, 0.1, 0.4) * (1 - ramp(t, 0.8, 0.92))
        o = ramp(t, 0.25, 0.7) * (1 - ramp(t, BITE_AT - 0.015, BITE_AT + 0.05)) + 0.12 * (1 - ramp(t, 0.1, 0.3)) + 0.15 * ramp(t, 1.15, 1.45)
        h = 1.25 * ramp(t, 0.25, 0.75) * (1 - ramp(t, BITE_AT - 0.04, BITE_AT + 0.03)) - 0.75 * bump(t, BITE_AT - 0.03, 1.3)
        return frame(keys_of(p, bunch + wave), jaws(o, h + 0.05 * shiver * math.sin(TAU * 10 * t), t, 0.05 * shiver))

    # Sand Wave (AbSandWave): it sinks, climbs to its full height with its head hooked over you like a cobra's, then the
    # whole neck comes over and drives the head into the sand at SLAM_AT, where a gulp runs down it and out into the wave.
    SLAM_LEN, SLAM_AT = 2.1, 1.2
    SF = (slam_spot[0] - base0[0], slam_spot[2] - base0[2])
    sunk = curve([(0, 0), (-0.4, 0.55), (-0.35, 1.3), (0.25, 1.65), (0.8, 1.3), (0.95, 0.75), (1.15, 0.4)], SF)
    tall = curve([(0, 0), (-0.12, 1.1), (-0.42, 2.15), (-0.5, 3.0), (-0.12, 3.55), (0.42, 3.45), (0.72, 3.05)], SF)
    tall2 = curve([(0, 0), (-0.2, 1.1), (-0.66, 2.1), (-0.86, 2.95), (-0.55, 3.6), (0.02, 3.68), (0.42, 3.35)], SF)

    def bezier(c):
        q = np.linspace(0, 1, 240)[:, None]
        P = ((1 - q) ** 3) * c[0] + 3 * ((1 - q) ** 2) * q * c[1] + 3 * (1 - q) * q * q * c[2] + (q ** 3) * c[3]
        l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        e = unit(P[-1] - P[-2])
        return through(np.array([[np.interp(s, l, P[:, d]) for d in range(3)] if s <= l[-1] else P[-1] + e * (s - l[-1]) for s in S]), (SF[0], 0, SF[1]))
    buried = bezier([base0, base0 + [0.0, 1.5, -0.1], slam_spot + [-0.1, 1.5, -0.5], slam_spot])
    slam_keys = [(0.0, REST, ''), (0.27, sunk, 'ease'), (0.78, tall, 'ease'), (1.02, tall2, 'flow'), (SLAM_AT, buried, 'fast'),
                 (1.5, buried, 'flow'), (1.78, sunk, 'ease'), (SLAM_LEN, REST, 'ease')]

    def slam(t):
        p = play(slam_keys, t, 0.09, (SLAM_AT, SLAM_LEN))
        shiver = ramp(t, 0.65, 0.9) * (1 - ramp(t, 1.0, 1.06))
        inside = ramp(t, SLAM_AT, SLAM_AT + 0.05) * (1 - ramp(t, 1.45, 1.6))
        p = ripple(p, 0.04 * shiver * np.sin(TAU * 9 * t - 6 * U) + 0.07 * inside * ENV * np.sin(TAU * 4.5 * t - 5 * U),
                   0.03 * shiver * np.sin(TAU * 8 * t - 4 * U) + 0.05 * inside * ENV * np.sin(TAU * 6 * t))
        long = (-0.15 * bump(t, 0.05, 0.5) + 0.10 * ramp(t, 0.45, 0.9) * (1 - ramp(t, 1.1, 1.2))
                + 0.17 * inside * np.sin(TAU * (1.2 * U - 2.6 * (t - SLAM_AT)))
                + 0.07 * np.sin(TAU * (1.3 * U - 2.0 * t)) * ramp(t, 0.1, 0.4) * (1 - ramp(t, 0.9, 1.05)))
        o = 0.12 + 0.88 * ramp(t, 0.35, 0.95) * (1 - ramp(t, 1.08, 1.18)) + 0.4 * bump(t, 1.6, 2.05)
        h = 1.2 * ramp(t, 0.35, 0.95) * (1 - ramp(t, 1.08, 1.18)) - 0.8 * inside
        d = ramp(t, SLAM_AT - 0.02, SLAM_AT + 0.07)
        return frame(keys_of(p, long), jaws(o, h, t, 0.04), dirt('DirtSlam', 1.05 * d * (1 - 0.35 * ramp(t, 1.45, 2.05)), (1.5 - 0.5 * ramp(t, 1.22, 1.45)) * (1 - ramp(t, 1.55, 2.08)) + 0.001))

    # Burrow (AbBurrow plays it at double speed): it draws back, then pours head first down the hole it opens in front,
    # its own tail coming up out of the heap after it.
    bury = s_hole + 0.9
    dive_back = curve([(0, 0), (-0.45, 0.7), (-0.6, 1.5), (-0.1, 2.15), (0.55, 2.1), (0.95, 1.65), (1.2, 1.2)], AIM)

    def burrow(t):
        u_ = min(max((t - 0.42) / (2.32 - 0.42), 0.0), 1.0)
        d = bury * (0.55 * (1 - (1 - u_) ** 1.5) + 0.45 * u_ * u_ * (3 - 2 * u_)) * min(1.0, u_ / 0.12)
        w = ramp(t, 0.0, 0.32) * (1 - ramp(t, 0.36, 0.62))
        out = slide(d, 0.06 * ramp(t, 0.4, 0.7), t)
        if w > 0.001:
            back = keys_of(mix(REST, dive_back, np.clip(w * 1.0, 0, 1)), -0.12 * w)
            k = ramp(t, 0.36, 0.62)
            for nm in names:
                q0, q1 = back[nm]['Q'], out[nm]['Q']
                q1 = q1 if np.dot(q0, q1) > 0 else -q1
                q = q0 * (1 - k) + q1 * k
                out[nm] = {'T': back[nm]['T'] * (1 - k) + out[nm]['T'] * k, 'Q': q / np.linalg.norm(q),
                           's': tuple(np.array(back[nm]['s']) * (1 - k) + np.array(out[nm]['s']) * k)}
        fall = ramp(t, 1.75, 2.35)
        o = 0.12 + 0.6 * ramp(t, 0.1, 0.35) * (1 - ramp(t, 0.5, 0.7))
        return frame(out, jaws(o, 0.8 * ramp(t, 0.1, 0.35) * (1 - ramp(t, 0.5, 0.65)) - 0.7 * ramp(t, 0.6, 0.8)),
                     {'Hump': {'t': (0, -0.5 * fall, 0)}},
                     dirt('DirtHead', 0.95 * ramp(t, 0.62, 0.8) * (1 + 0.04 * math.sin(t * 31)), 1.25 * (1 - 0.65 * fall)))

    # Bursting out (AbBurrow leaves it exposed for EXPOSE 2.2 s): the mouth shoots straight up, the body overshoots and
    # topples, and it hangs there dazed before it gathers itself.
    ERUPT = 2.2
    f_up = unit(np.array([0.10, 1.0, 0.22]))
    column = Pose(np.repeat(f_up[None], N, 0), (AIM[0], 0, AIM[1]))
    arch = curve([(0, 0), (-0.25, 1.1), (-0.2, 2.2), (0.3, 3.0), (1.0, 3.05), (1.45, 2.6)], AIM)
    daze = curve([(0, 0), (-0.2, 0.95), (0.15, 1.7), (0.85, 1.85), (1.4, 1.4), (1.62, 0.8), (1.75, 0.38)], AIM)
    erupt_keys = [(0.0, column, ''), (0.3, column, 'flow'), (0.52, arch, 'out'), (0.86, daze, 'fast'), (1.72, daze, 'flow'), (ERUPT, REST, 'ease')]

    def erupt(t):
        rise = 1 - (1 - min(max(t / 0.27, 0.0), 1.0)) ** 2
        p = play(erupt_keys, t, 0.10, (ERUPT,))
        dz = ramp(t, 0.8, 1.05) * (1 - ramp(t, 1.7, 2.1))
        hit = math.exp(-(t - 0.86) * 5) if t > 0.86 else 0.0
        p = ripple(p, 0.16 * dz * np.sin(TAU * t / 1.1 - 3.0 * U) * U, 0.10 * hit * np.sin(TAU * 3.2 * (t - 0.86)) * U + 0.04 * dz * np.sin(TAU * t / 0.55 - 3 * U))
        p.base = -f_up * LEN * 1.12 * (1 - rise)
        long = 0.2 * (1 - ramp(t, 0.2, 0.5)) - 0.12 * bump(t, 0.5, 1.1) + 0.07 * dz * np.sin(TAU * (1.2 * U - t / 0.55))
        o = 1.0 * (1 - ramp(t, 0.45, 0.8)) + (0.45 + 0.2 * math.sin(TAU * t / 0.55)) * dz + 0.12 * ramp(t, 1.8, 2.2)
        return frame(keys_of(p, long), jaws(o, 1.2 * (1 - ramp(t, 0.4, 0.75)) - 0.3 * dz, t, 0.05),
                     {'Hump': {'t': (0, -0.5 * (1 - ramp(t, 0.05, 0.35)), 0)}},
                     dirt('DirtBase', 1.0 * ramp(t, -0.08, 0.1) * (1 + 0.35 * ramp(t, 0.1, 0.9)), 1.7 * (1 - ramp(t, 0.12, 0.9)) + 0.001))

    STUN = 2.0
    slump = curve([(0, 0), (-0.2, 0.95), (0.1, 1.75), (0.8, 1.95), (1.35, 1.5), (1.55, 0.9), (1.7, 0.5)], AIM)

    def stunned(t):
        """Reeling: the head hangs and swings round, dragging the neck after it."""
        a = TAU * t / STUN
        p = ripple(slump, 0.24 * np.sin(a - 2.6 * U) * U ** 0.7, 0.10 * np.sin(a + 1.6 - 2.6 * U) * U)
        return frame(keys_of(p, squeeze(t, STUN / 2, 1.2, 0.07)), jaws(0.45 + 0.15 * math.sin(2 * a), -0.2, t, 0.05))

    # Death: a last heave, then the strength goes out of it from the sand up and it falls along its length, writhing less
    # and less. It lands curling round toward you with its foot still arching up out of the heap (Drayton, Dec 20 2026).
    fwd = unit((REST_P[-1] - REST_P[0]) * [1, 0, 1])
    ang = np.radians(95.0) * U ** 1.3
    c_, s__ = np.cos(ang), np.sin(ang)
    lie = REST_P[0] + np.cumsum(np.stack([c_ * fwd[0] + s__ * fwd[2], np.zeros(N), -s__ * fwd[0] + c_ * fwd[2]], 1) * np.r_[0, np.full(N - 1, ds)][:, None], 0)
    q_ = np.clip(U / 0.65, 0, 1)
    lie[:, 1] = REST_P[0][1] + (0.375 * 0.9 - REST_P[0][1]) * (q_ * q_ * (3 - 2 * q_)) + 0.38 * 6.75 * q_ * (1 - q_) ** 2
    lying = through(lie, np.stack([c_ * fwd[0] + s__ * fwd[2], np.zeros(N), -s__ * fwd[0] + c_ * fwd[2]], 1))
    heave = curve([(0, 0), (-0.15, 1.1), (-0.5, 2.1), (-0.7, 2.95), (-0.45, 3.55), (0.0, 3.75)], AIM)
    die_keys = [(0.0, REST, ''), (0.3, heave, 'out'), (0.42, heave, 'flow'), (0.95, lying, 'fast'), (2.2, lying, 'flow')]

    def die(t):
        p = play(die_keys, t, 0.12)
        land = max(t - 1.05, 0.0)
        gone = math.exp(-land * 3.2) * min(land / 0.08, 1.0) * (1 - ramp(t, 1.8, 2.2))
        p = ripple(p, 0.30 * gone * np.sin(TAU * 2.4 * land - 6 * U) * ENV, 0.10 * gone * np.abs(np.sin(TAU * 1.7 * land)) * np.clip(U - 0.35, 0, 1))
        long = 0.12 * bump(t, 0.05, 0.5) + 0.10 * gone * np.sin(TAU * (1.3 * U - 2 * land)) - 0.05 * ramp(t, 0.9, 1.3)
        o = 0.15 + 0.85 * bump(t, 0.0, 0.8) + 0.5 * ramp(t, 0.8, 1.2) - 0.15 * ramp(t, 1.4, 2.1)
        return frame(keys_of(p, long), jaws(o, 1.1 * bump(t, 0.0, 0.7) + 0.3 * ramp(t, 0.8, 1.2) + 0.5 * gone * math.sin(TAU * 3 * t)), {'Hump': {'t': (0, 0, 0)}})

    clips = [('idle', IDLE, idle), ('bite', BITE_LEN, bite), ('slither', SLITHER, slither), ('slam', SLAM_LEN, slam),
             ('burrow', 2.4, burrow), ('erupt', ERUPT, erupt), ('stunned', STUN, stunned), ('die', 2.2, die)]
    if more:
        clips += more(SimpleNamespace(**locals()))
    return root, [Anim(nm, ln, fn, fps=FPS) for nm, ln, fn in clips]


if __name__ == '__main__':
    import sys
    from glb_kit import write_glb
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'models', 'enemies', 'dune_burrower.glb')
    root, anims = dune_burrower()
    write_glb(out, root, anims, indexed=True, mip=True)
    print('wrote', out, os.path.getsize(out) // 1024, 'KB')
