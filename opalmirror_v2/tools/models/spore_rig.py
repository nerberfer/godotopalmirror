"""Spore Puffer in 3D: the skeleton and the clips (the body itself is sculpted in `spore_body.py`).

    python3 tools/models/spore_rig.py [out_dir]        (needs numpy, scipy, scikit-image, Pillow and bpy)

Writes spore_puffer.glb (default: assets/models/enemies/).

It keeps the size and place of the sprite it replaced (pixel_size 0.022, the quad's middle 0.7 m above the enemy's origin,
which floats at hover height). Skeleton:
    Body                the whole creature, at the head's centre (bob, tilt)
      Head              the head (swells and squeezes)
        Brow, CheekR/L  the fold over the eyes; the cheeks (they balloon while it holds a pod)
        Mouth           the lips (dilate)
        Pod             the spore pod (kept inside the head, pushed out into the lips to fire)
        Eye0..2 > Pupil0..2, Lid0..2
      T<i>_0 .. T<i>_9  each tentacle's joints, root to tip (i: 0-3 pale inner, 4-7 dark outer)

The model faces +Z with its origin at the enemy's origin. Clips (game names in brackets): float [float], charge_spore
[charge_spore] (the pod leaves at 1.0 s), stunned [stunned], die (the death clip), spin_web [the Web state's charge_spore] (the
spore web spun between three spat pods and kicked at 2.4 s).

What makes the tentacles flow: a bend starts at the root and each joint further down follows it a little later (`follow`), a
wave runs along them all the time (`drift`), and the skin shares every bend between three joints.
"""
import math
import os
import sys
from types import SimpleNamespace

import numpy as np
from scipy.spatial import cKDTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import spore_body as sb
from clip_kit import Curves
from glb_kit import Anim, Mesh, Node, write_glb
from opalbuster_head import roty

OUTLINE = 0.018               # the preview hull, metres
N = sb.JOINTS
DEPTH = np.linspace(0, 1, N)
FLARE_W = np.exp(-3.4 * DEPTH) / np.exp(-3.4 * DEPTH).sum()             # a flare swings the tentacle out from its root
CURL_W = (0.25 + DEPTH) / (0.25 + DEPTH).sum()                           # a curl bends it more toward the tip
LAG = 0.3                     # seconds the tip runs behind the root

# the spore web while it is spun (SporeWeb: CORNERS, HOLD_SPREAD, HOLD_UP, HOLD_AHEAD, SPIT_AT, SPIN_FROM, SPIN_TO,
# KICK_AT): its pods' rest corners (x right as the web travels, so mirrored here), its hub's height, and the timeline
WEB_CORNERS = [(-1.9, -0.9), (1.9, -0.9), (0.0, 1.4)]
WEB_HUB_Y = (-0.9 - 0.9 + 1.4) / 3.0 - 0.15
WEB_SPREAD, WEB_UP, WEB_AHEAD = 0.6, 0.42, 1.3
WEB_SPIT_AT = (0.45, 0.65, 0.85)
WEB_SPIN_FROM, WEB_SPIN_TO, WEB_KICK_AT = 1.1, 2.1, 2.4
# the death clip's timeline (the scene's EnemyModel death_thud, death_cue_at and death_pop mirror it): it hits the
# floor at DIE_LAND, lies still, starts swelling at DIE_SWELL and bursts at DIE_POP
DIE_LAND, DIE_SWELL, DIE_POP = 0.45, 1.7, 3.4
FLOAT = 4.8                   # the idle loop: two pulses

C, RY = sb.C, sb.R[1]
POD_OUT = sb.MOUTH + sb.MOUTH_AX * 0.05 - C                              # from the head's middle to between the lips


def ramp(t, a, b):
    return min(1.0, max(0.0, (t - a) / (b - a)))


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    """0 -> 1 -> 0 over [a, b]."""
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


REST = {'t': (0, 0, 0), 'Q': (0, 0, 0, 1), 's': (1, 1, 1)}


def mix(a, b, w):
    """Pose a, a share `w` of the way to pose b."""
    out = {}
    for k in {**a, **b}:
        out[k] = {}
        for c, r in REST.items():
            x, y = np.asarray(a.get(k, {}).get(c, r), float), np.asarray(b.get(k, {}).get(c, r), float)
            if c == 'Q' and x @ y < 0:
                y = -y
            v = x + (y - x) * w
            out[k][c] = v / np.linalg.norm(v) if c == 'Q' else v
    return out


class Builder:
    """Triangles into one Mesh, with each vertex's joints and weights remembered for the binder."""

    def __init__(self, mesh):
        self.mesh = mesh
        self.tag_p, self.tag_j, self.tag_w = [], [], []

    def tri(self, mat, a, b, c, ua, ub, uc, ja, jb, jc, outward_from=None):
        a, b, c = (np.asarray(p, float) for p in (a, b, c))
        if outward_from is not None:
            n = np.cross(b - a, c - a)
            if np.dot(n, (a + b + c) / 3 - np.asarray(outward_from, float)) < 0:
                b, c, ub, uc, jb, jc = c, b, uc, ub, jc, jb
        self.mesh.tri(mat, a, b, c, ua, ub, uc)
        for p, jw in ((a, ja), (b, jb), (c, jc)):
            self.tag_p.append(p)
            js = list(jw.keys())[:4]
            ws = [jw[k] for k in js]
            self.tag_j.append(js + [0] * (4 - len(js)))
            self.tag_w.append(ws + [0.0] * (4 - len(ws)))

    def binder(self):
        J = np.array(self.tag_j, int)
        W = np.array(self.tag_w, float)
        tree = cKDTree(np.array(self.tag_p))

        def bind(pos):
            _, i = tree.query(pos)
            return J[i], W[i]
        return bind


# ===================================================================== the model
def spore_puffer(more=None):
    """more(kit): more clips [(name, seconds, fn)] built from this one's helpers (the Sporemother, spore_boss_rig.py)."""
    specs = sb.specs()
    root = Node('SporePuffer')
    node = {'Body': root.add(Node('Body', t=C))}
    node['Head'] = node['Body'].add(Node('Head'))
    for nm in ('Brow', 'CheekR', 'CheekL', 'Mouth'):
        node[nm] = node['Head'].add(Node(nm, t=sb.J[nm] - C))
    node['Pod'] = node['Head'].add(Node('Pod'))
    for i, (c, r, yaw) in enumerate(zip(sb.EYES, sb.EYE_R, sb.EYE_YAW)):
        node[f'Eye{i}'] = node['Head'].add(Node(f'Eye{i}', t=c - C))
        node[f'Pupil{i}'] = node[f'Eye{i}'].add(Node(f'Pupil{i}', t=roty(yaw) @ (0, 0, r * 0.95)))
        node[f'Lid{i}'] = node['Head'].add(Node(f'Lid{i}', t=c - C))
    for ti, sp in enumerate(specs):
        up, prev = node['Body'], C
        for k, u in enumerate(sb.SEG):
            nm, p = f'T{ti}_{k}', sp.at(u)
            node[nm] = up.add(Node(nm, t=p - prev))
            up, prev = node[nm], p
    order = list(node.values())
    J = {nd.name: i for i, nd in enumerate(order)}

    names = [nd.name for nd in order]
    skin, _ = sb.body(specs, names, OUTLINE)
    root.add(Node('SporePufferSkin', skin, skin=order))
    mesh = Mesh('SporePuffer', outline=OUTLINE, smooth=True)
    B = Builder(mesh)
    sb.parts(B, J)
    sb.tentacles(B, specs, [[J[f'T{ti}_{k}'] for k in range(N)] for ti in range(len(specs))], J['Body'])
    mesh.binder = B.binder()
    root.add(Node('SporePufferMesh', mesh, skin=order))
    eyes = Mesh('SporePufferEyes', outline=0.0, smooth=True)
    E = Builder(eyes)
    sb.eyes(E, J)
    eyes.binder = E.binder()
    root.add(Node('SporePufferEyes', eyes, skin=order))
    tris = sum(len(g[0]) // 3 for m in (skin, mesh, eyes) for g in m.groups.values())

    # ===================================================================== animation
    lid_ax = [roty(y) @ (1, 0, 0) for y in sb.EYE_YAW]
    roots = [sp.at(0.0) for sp in specs]
    phase = [1.7 * i + 0.4 * math.sin(5 * i) for i in range(len(specs))]

    def merge(*ds):
        o = {}
        for d in ds:
            for k, v in d.items():
                o.setdefault(k, {}).update(v)
        return o

    def pod(k, size=1.0):
        """k: 0 inside the head, 1 between the lips."""
        return {'Pod': {'t': POD_OUT * k, 's': (size * (0.3 + 0.7 * k),) * 3}}

    def face(lids=(-30, -30, -30), look=(0, 0), brow=0.0, cheeks=1.0, mouth=1.0, pupil=1.0, rolls=None):
        """lids: degrees each is shut (-35 wide open, 0 half, 50 shut). look: right, down (it hangs above you, so it looks
        down a little by itself). brow: metres it presses down."""
        o = {'Brow': {'t': (0, -brow, 0.4 * brow)}, 'Mouth': {'s': (mouth, mouth, mouth)}}
        for c in ('CheekR', 'CheekL'):
            o[c] = {'s': (cheeks,) * 3}
        for i in range(3):
            yaw, pitch = look if rolls is None else rolls[i]
            o[f'Eye{i}'] = {'Q': qmul(qaxis((0, 1, 0), yaw), qaxis((1, 0, 0), 9 + pitch))}
            o[f'Pupil{i}'] = {'s': (pupil, pupil, 1)}
            o[f'Lid{i}'] = {'Q': qaxis(lid_ax[i], lids[i])}
        return o

    def head(sx, sy):
        """The head swollen or squeezed, with the tentacles' roots carried along on its skin."""
        o = {'Head': {'s': (sx, sy, sx)}}
        for ti, p in enumerate(roots):
            o[f'T{ti}_0'] = {'t': (p - C) * (sx - 1, sy - 1, sx - 1)}
        return o

    def bent(fn):
        """The tentacles from fn(tentacle, joint, depth) -> (degrees outward, degrees sideways)."""
        o = {}
        for ti, sp in enumerate(specs):
            for k in range(N):
                b, l = fn(ti, k, DEPTH[k])
                o[f'T{ti}_{k}'] = {'Q': qmul(qaxis(sp.side, -b), qaxis(sp.out, l))}
        return o

    def drift(t, ti, d):
        """The wave that never stops, two or three times round in the idle loop, wider toward the tip: the tips draw loops."""
        a, p = math.tau * t / FLOAT, phase[ti]
        b = (2.0 + 5.5 * d) * math.sin(2 * a - 5.6 * d + p) + (1.2 + 2.6 * d) * math.sin(3 * a - 8.0 * d + 1.7 * p)
        l = (1.8 + 5.0 * d) * math.sin(2 * a - 5.0 * d + p + 1.5) + (1.0 + 2.6 * d) * math.sin(a - 4.0 * d + 2.3 * p)
        return b, l

    def follow(fn, t, ti, d, lag=LAG):
        """fn(time) as this joint gets it: later the further down the tentacle, each tentacle a touch off the others."""
        return fn(t - lag * d - 0.03 * (0.5 + 0.5 * math.sin(2.3 * phase[ti])))

    def pulse(t):
        """The jellyfish stroke, twice a loop: a quick squeeze (1), a slow opening (-1)."""
        a = math.tau * 2 * t / FLOAT
        return math.sin(a - 0.55 * math.sin(a))

    def idle(t, sway=1.0):
        """What the float does to the body and the tentacles: (y, pitch, roll, swell, tentacle fn)."""
        a = math.tau * t / FLOAT
        lift = pulse(t - 0.22)

        def fn(ti, k, d):
            b, l = drift(t, ti, d)
            sq = follow(pulse, t, ti, d, 0.75)
            b = sway * (b - 17 * sq * FLARE_W[k] - 26 * follow(pulse, t - 0.1, ti, d, 0.75) * CURL_W[k])
            return b, sway * l
        return 0.065 * lift, 2.8 * pulse(t - 0.45), 2.2 * math.sin(a + 0.6), 0.03 * pulse(t - 0.05), fn

    def blink(t, at, i):
        return bump(t, at + 0.05 * i, at + 0.05 * i + 0.2)

    def float_(t):                  # 4.8 s loop: two jellyfish strokes; it looks one way, then the other, and blinks
        y, pitch, roll, sq, fn = idle(t)
        a = math.tau * t / FLOAT
        yaw = 5 * math.sin(a)
        look = 16 * (ease(ramp(t, 0.5, 0.65)) - 2 * ease(ramp(t, 2.3, 2.5)) + ease(ramp(t, 3.7, 3.85)))
        lids = [-30 + 4 * math.sin(2 * a + i) + 80 * max(blink(t, 1.5, i), blink(t, 3.75, 2 - i)) for i in range(3)]
        return merge({'Body': {'t': (0.02 * math.sin(a + 1.2), y, 0),
                               'Q': qmul(qaxis((0, 1, 0), yaw), qmul(qaxis((1, 0, 0), pitch), qaxis((0, 0, 1), roll)))}},
                     face(lids, (look, 3 * math.sin(a + 2)), 0.005 * math.sin(2 * a), 1 + 0.05 * math.sin(2 * a - 1), 1 + 0.12 * math.sin(2 * a + 0.8)),
                     pod(0), bent(fn), head(1 - sq, 1 + 0.8 * sq))

    def tentacles_too(o, fn):
        """Adds the tentacles' bends without losing where `head` moved their roots."""
        return merge(o, bent(fn))

    # the spore pod. It gathers (sinks, tentacles drawn in), draws itself up and back with its cheeks ballooning while the
    # tentacles unfurl like an umbrella, holds the pod between its lips, and at 1.0 s spits it with a lunge like a sneeze: the
    # tentacles whip shut after it
    off = dict(y=0, z=0, pitch=0, sx=1, sy=1, cheeks=1, mouth=1, lid=0, brow=0, flare=0, curl=0, pod=0, pupil=1, sway=1)
    spit = Curves(off, [
        (0.0, {}, 'ease'),
        (0.2, dict(y=-0.06, z=0.03, pitch=8, sx=0.95, sy=1.02, cheeks=0.92, mouth=0.85, lid=12, flare=-14, curl=16), 'flow'),
        (0.55, dict(y=-0.04, z=-0.05, pitch=-9, sx=1.08, sy=1.06, cheeks=1.35, mouth=1.0, lid=14, brow=0.012, flare=26, curl=-26, pod=0.25, sway=0.7), 'flow'),
        (0.86, dict(y=-0.07, z=-0.12, pitch=-19, sx=1.15, sy=1.12, cheeks=1.6, mouth=1.75, lid=18, brow=0.02, flare=40, curl=-46, pod=0.85, pupil=1.4, sway=0.4), 'ease'),
        (0.96, dict(y=-0.075, z=-0.14, pitch=-22, sx=1.17, sy=1.13, cheeks=1.68, mouth=1.95, lid=22, flare=44, curl=-50, pod=1.0, pupil=1.5), 'ease'),
        (1.0, dict(y=0.0, z=0.1, pitch=4, sx=0.92, sy=0.9, cheeks=0.8, mouth=2.15, lid=46, brow=0.03, flare=24, curl=-20), 'snap'),
        (1.09, dict(y=0.05, z=0.2, pitch=15, sx=0.86, sy=0.84, cheeks=0.68, mouth=1.7, lid=56, flare=-26, curl=34, pupil=1), 'out'),
        (1.3, dict(y=0.06, z=0.03, pitch=-5, sx=1.05, sy=1.04, cheeks=1.05, mouth=0.9, lid=-10, brow=0, flare=9, curl=-12, sway=0.8), 'flow'),
        (1.6, {**off}, 'ease')], hits=(1.0,), lag=dict(brow=0.03, lid=0.02, cheeks=0.02))

    def charge_spore(t):
        q, u = {c: float(v[0]) for c, v in spit(t).items()}, t - 1.6
        y, pitch, roll, sq, fn = idle(u)
        chan = lambda c: (lambda x: float(spit(max(x, 0.0))[c][0]))
        flare, curl = chan('flare'), chan('curl')
        tremble = 0.009 * math.sin(t * 88) * ramp(t, 0.6, 0.95) * (t < 1.0)

        def whip(ti, k, d):
            b, l = fn(ti, k, d)
            late = (0.13 + 0.12 * ramp(1.0, t, t + 0.3)) * d * min(1.0, (1.6 - t) / 0.2)            # the tips follow the root; caught up by the end
            return (q['sway'] * b + (1.0 if specs[ti].outer else 0.85) * flare(t - late) * FLARE_W[k] + curl(t - late) * CURL_W[k],
                    q['sway'] * l + tremble * 120 * d)
        lids = [q['lid'] - 30 + 4 * math.sin(i) for i in range(3)]
        gone = t >= 0.999
        o = merge({'Body': {'t': (tremble, y + q['y'], q['z']), 'Q': qmul(qaxis((1, 0, 0), pitch + q['pitch']), qaxis((0, 0, 1), roll))}},
                  face(lids, (0, 0.12 * -q['pitch']), q['brow'], q['cheeks'], q['mouth'] * (1 + 0.12 * math.sin(0.8) * ramp(t, 1.3, 1.6)), q['pupil']),
                  pod(0) if gone else pod(q['pod']), head(q['sx'] - sq, q['sy'] + 0.8 * sq))
        return tentacles_too(o, whip)

    def stunned(t):                 # 1.2 s loop: sagging and lolling, the tentacles dragged behind it, each eye rolling by itself
        a = math.tau * t / 1.2

        def limp(ti, k, d):
            p = phase[ti]
            return (-7 * FLARE_W[k] + 10 * CURL_W[k] + (1.5 + 4.5 * d) * math.sin(a - 4.2 * d + 0.5 * p),
                    11 * math.sin(a - 0.6 - 3.5 * d) * (0.35 + 0.65 * d) * 0.6 + 2.0 * math.sin(2 * a - 5 * d + p))
        rolls = [(17 * math.cos(a + 2.1 * i), 14 * math.sin(a + 2.1 * i)) for i in range(3)]
        o = merge({'Body': {'t': (0.04 * math.sin(a), -0.15 + 0.025 * math.sin(2 * a), 0.02 * math.cos(a)),
                            'Q': qmul(qaxis((0, 0, 1), 12 * math.sin(a - 0.3)), qaxis((1, 0, 0), 11 + 4 * math.cos(a)))}},
                  face((8 + 6 * math.sin(a), -12, 16 + 6 * math.sin(a + 2)), brow=0.012, cheeks=0.92 + 0.05 * math.sin(a), mouth=1.35 + 0.15 * math.sin(a + 1),
                       pupil=0.45, rolls=rolls), pod(0), head(1.03 + 0.015 * math.sin(2 * a), 0.95 - 0.02 * math.sin(2 * a)))
        return tentacles_too(o, limp)

    # ---- the spore web (SporeWeb / AbSporeWeb; the times match SporeWeb's SPIT_AT .. KICK_AT): it spits three pods
    #      one after another, they hover apart in front of it, the two front tentacles whirl round between them spinning
    #      the web, then every tentacle draws back and whips forward to kick the web at you
    #      (Drayton, Dec 21 2026: "i do like the spore web spin and kick animation": the redesign kept its motion)
    rest_dir = [sp.at(0.97) - sp.at(0.0) for sp in specs]
    hub = np.array([0.0, WEB_UP + WEB_HUB_Y * WEB_SPREAD, WEB_AHEAD])      # the web's hub, in the model's frame
    pods = [np.array([-c[0] * WEB_SPREAD, WEB_UP + c[1] * WEB_SPREAD, WEB_AHEAD]) for c in WEB_CORNERS]

    def aim(ti, target, w):
        """Turn tentacle ti at its root so it points at target (a share w of the way)."""
        a = rest_dir[ti] / np.linalg.norm(rest_dir[ti])
        b = np.asarray(target, float) - roots[ti]
        b /= np.linalg.norm(b)
        ang = math.degrees(math.acos(max(-1.0, min(1.0, float(np.dot(a, b))))))
        return qaxis(np.cross(a, b), ang * w)

    def spin_web(t):
        spits = [bump(t, s - 0.16, s + 0.1) for s in WEB_SPIT_AT]           # a squeeze for each pod
        squeeze = max(spits)
        nxt = next((s for s in WEB_SPIT_AT if t < s + 0.02), None)          # the pod being pushed into the mouth
        pod_k = ease(ramp(t, nxt - 0.2, nxt - 0.02)) if nxt is not None else 0.0
        swell = ease(ramp(t, 0.0, 0.35)) * (1 - ease(ramp(t, 0.9, 1.1)))
        spin = ease(ramp(t, 0.95, 1.2)) * (1 - ease(ramp(t, WEB_SPIN_TO - 0.05, WEB_SPIN_TO + 0.1)))
        coil = ease(ramp(t, WEB_SPIN_TO, WEB_KICK_AT - 0.1))
        kick = ease(ramp(t, WEB_KICK_AT - 0.1, WEB_KICK_AT))
        settle = ease(ramp(t, WEB_KICK_AT + 0.1, 3.0))
        lean = -8 * coil * (1 - kick) + 14 * kick * (1 - settle)          # leans back to wind up, forward with the kick
        d = 1 + 0.3 * swell + 0.4 * spin + 0.3 * coil
        o = merge({'Body': {'t': (0, 0.05 * squeeze - 0.06 * coil * (1 - kick) + 0.05 * kick * (1 - settle),
                                  -0.12 * coil * (1 - kick) + 0.1 * kick * (1 - settle)),
                            'Q': qaxis((1, 0, 0), -6 * swell + 4 * spin + lean)}},
                  face([-30 + 30 * squeeze - 14 * spin + 26 * coil * (1 - settle)] * 3, brow=0.02 * coil * (1 - settle) + 0.01 * spin,
                       cheeks=1 + 0.3 * swell + 0.25 * pod_k - 0.3 * squeeze, mouth=1 + 0.35 * swell + 0.75 * pod_k + 0.2 * squeeze, pupil=d),
                  pod(pod_k, 0.85), head(1 + 0.06 * swell - 0.1 * squeeze, 1 + 0.05 * swell - 0.14 * squeeze))
        flare, curl, sway = 14 * swell, -8 * swell + 10 * coil, 0.5 + 0.3 * spin

        def fn(ti, k, d):
            w = math.tau * t / 1.2 - 5.5 * d + 1.7 * ti
            return (flare * FLARE_W[k] - curl * CURL_W[k] + sway * 0.6 * (4 + 9 * d) * (math.sin(w) + 0.35 * math.sin(2 * w + ti)),
                    sway * 0.6 * (3.5 + 7 * d) * (math.sin(w + 1.3 + ti) + 0.3 * math.sin(2 * w + 2.1 * ti)))
        base = tentacles_too(o, fn)
        # the two front tentacles whirl round the hub, opposite each other, the circle widening as the web grows
        grow = ease(ramp(t, WEB_SPIN_FROM, WEB_SPIN_TO))
        r = (0.2 + 0.6 * grow) * WEB_SPREAD * 1.9
        th = math.tau * 2.2 * t
        right, up = np.array([1.0, 0, 0]), np.array([0, 1.0, 0])
        targets = {0: hub + r * (math.cos(th) * right + math.sin(th) * up),
                   1: hub - r * (math.cos(th) * right + math.sin(th) * up)}
        # the front-side ones reach toward the two low pods, the rest lean in a little
        targets[4] = pods[0]
        targets[5] = pods[1]
        pitch = 45 * coil * (1 - kick) - 80 * kick * (1 - settle)          # + draws the tips back, - whips them forward
        for ti in range(len(specs)):
            key = 'T%d_0' % ti
            q = base[key]['Q']
            if ti in targets:
                q = qmul(aim(ti, targets[ti], spin * (0.9 if ti < 2 else 0.6)), q)
            else:
                q = qmul(aim(ti, hub, spin * 0.25), q)
            q = qmul(qaxis((1, 0, 0), pitch), q)
            base[key]['Q'] = q
        return mix(base, float_(max(t - 3.0 + FLOAT, 0.0) % FLOAT), ease(ramp(t, WEB_KICK_AT + 0.15, 3.0)))       # back into the float
    # the dead tentacles, solved flat on the floor from root to tip: each joint's (degrees outward, sideways), with the body lying
    # as `die` leaves it before it swells
    LIE_TILT, LIE_ROLL, LIE_SY = -20.0, 5.0, 0.93
    turn = lambda q, v: v + 2 * np.cross(q[:3], np.cross(q[:3], v) + q[3] * v)
    lying = []
    for ti, sp in enumerate(specs):
        q0 = qmul(qaxis((0, 0, 1), LIE_ROLL), qaxis((1, 0, 0), LIE_TILT))
        P = [sp.at(u) for u in sb.SEG] + [sp.at(1.0)]
        at, bends = np.array((0, RY * LIE_SY + 0.03, 0)) + turn(q0, (P[0] - C) * (1.08, LIE_SY, 1.08)), []
        for k in range(N):
            l = 9 * math.sin(4.6 * DEPTH[k] + phase[ti])
            low = max(sp.radius(sb.SEG[k]) + 0.012, at[1] - 0.12)
            tries = []
            for b in np.arange(-70, 116, 1.5):
                q = qmul(q0, qmul(qaxis(sp.side, -b), qaxis(sp.out, l)))
                d = turn(q, P[k + 1] - P[k])
                tries.append((abs(at[1] + d[1] - low) - 0.12 * (d @ sp.out) + 0.0002 * abs(b), b, q, d))
            _, b, q0, d = min(tries, key=lambda x: x[0])
            at = at + d
            bends.append((b, l))
        lying.append(bends)

    def die(t):                     # 3.6 s (Drayton, Dec 20 2026: "on death it needs to be more obvious that it died so
        #                             the player can get away... it falls to the floor and takes a bit longer before
        #                             exploding"): a spasm, it drops like a stone (EnemyModel death_fall "drop" brings
        #                             the origin to the floor, and the clip lowers the head onto it), the tentacles
        #                             streaming up behind it, then slapping down one after another, tips last; it lies
        #                             limp, eyes rolled up and lids sagging, a twitch or two; then from DIE_SWELL it bloats and
        #                             throbs, faster and faster (puffer_swell), the eyes forced wide at the end, and bursts at
        #                             DIE_POP s (the game hides the model there and leaves its spore cloud)
        spasm = bump(t, 0.0, 0.3)
        drop = ramp(t, 0.05, DIE_LAND) ** 2
        u = t - DIE_LAND
        impact = math.exp(-u / 0.13) * math.cos(math.tau * 3.2 * u) if u > 0 else 0.0
        bloat = ease(ramp(t, DIE_SWELL, DIE_POP - 0.05))
        # the throb quickens from 3 to 16 a second (the phase is the rate's integral)
        v = max(t - DIE_SWELL, 0.0)
        beat = 0.5 + 0.5 * math.sin(math.tau * (3 * v + 6.5 * v * v / (DIE_POP - DIE_SWELL)))
        tremble = (0.004 + 0.02 * bloat) * math.sin(t * 95) * (1 if t > DIE_SWELL else 0.3 * spasm)
        sc = 1 + 0.08 * spasm + 0.17 * impact + 0.42 * bloat + 0.06 * bloat * beat
        sy = 1 - 0.1 * spasm - 0.07 * drop - 0.24 * impact + 0.34 * bloat + 0.05 * bloat * beat
        rest_y = RY * sy + 0.03 - C[1]                               # lying: the underside rests on the floor however squashed or swollen it is
        twitch = sum(bump(t, a, a + 0.3) for a in (0.95, 1.4)) * 0.7 + bloat * (0.4 + 0.6 * beat)
        bulge = ease(ramp(t, DIE_POP - 0.9, DIE_POP - 0.05))
        dead = ease(ramp(t, 0.05, 0.5))
        lids = [-30 * spasm + (22 + 9 * (i == 0) - 24 * (i == 2)) * dead - 50 * bulge for i in range(3)]
        rolls = [(6 * (i - 1) * dead, -26 * dead * (1 - bulge)) for i in range(3)]
        roll, tilt = 5 * drop * (1 - 0.6 * bloat), -20 * drop * (1 - 0.35 * bloat)
        o = merge({'Body': {'t': (tremble, rest_y * drop, 0.5 * tremble), 'Q': qmul(qaxis((0, 0, 1), roll), qaxis((1, 0, 0), tilt - 9 * spasm))}},
                  face(lids, brow=0.015 * dead, cheeks=1 + 0.3 * spasm - 0.1 * dead + 0.45 * bloat, mouth=1 + 0.6 * spasm + 0.35 * dead + 0.35 * bloat,
                       pupil=max(1 - 0.75 * dead, 0.2) + 1.3 * bulge, rolls=rolls), pod(0), head(sc, sy))
        for i in range(3):
            o[f'Eye{i}']['t'] = sb.MOUTH_AX * 0.03 * bulge

        def fn(ti, k, d):
            p, outer = phase[ti], specs[ti].outer
            late = 0.05 * math.sin(3.1 * p) + 0.05
            land = lambda x: ease(ramp(x, DIE_LAND - 0.06, DIE_LAND + 0.13))
            down = land(t - late - 0.24 * d)
            up = ease(ramp(t - 0.12 * d, 0.04, 0.32)) * (1 - down)
            # flat on the floor: every piece turned level, whatever its bend at rest
            level, side = lying[ti][k]
            if k == 0:                                               # the body rolls over a little as it swells
                level += (tilt - LIE_TILT) * specs[ti].out[2] - (roll - LIE_ROLL) * specs[ti].out[0]
            b = down * level + up * ((62 if outer else 48) * FLARE_W[k] + 85 * CURL_W[k])
            w = t - late - 0.24 * d - DIE_LAND
            b += 6 * d * math.exp(-max(w, 0) / 0.12) * math.sin(math.tau * 5 * max(w, 0))                      # it bounces once
            l = down * side + twitch * (1.5 + 5 * d) * math.sin(7 * t - 4 * d + p)          # it lies in curves, and twitches
            b += 0.35 * twitch * d * 4 * max(math.sin(6 * t - 4 * d + p), 0)
            return b, l
        return tentacles_too(o, fn)

    clips = [('float', FLOAT, float_), ('charge_spore', 1.6, charge_spore), ('stunned', 1.2, stunned), ('die', DIE_POP + 0.2, die),
             ('spin_web', 3.0, spin_web)]
    if more:
        clips = more(SimpleNamespace(**locals()))
    anims = [Anim(nm, ln, fn, fps=30) for nm, ln, fn in clips]
    return root, anims, tris


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = spore_puffer()
    path = os.path.join(out, 'spore_puffer.glb')
    J = write_glb(path, root, anims, indexed=True)
    print(f'spore_puffer.glb  nodes={len(J["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
