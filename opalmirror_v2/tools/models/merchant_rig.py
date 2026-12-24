"""The merchant in the game: the Mirror Trader (Drayton picked it from three designs, Dec 22 2026, over the pack peddler and
the stall keeper in merchant_concepts.py). A tall hooded figure with a cracked opal mirror for a face; he waits wrapped in his
cloak and throws it open to show the wares hung in its red lining.

Run: python3 merchant_rig.py [out.glb]   -> assets/models/props/merchant.glb (about 25 s; needs numpy, scipy, scikit-image, bpy)

The cloak is sculpted wide open. Each side of it hangs on three hinges (W<side>0..2, side L is +X) that fold it round to the
front, and each hinge carries a second one (H<side>0..2) for the cloth below the arms, which trails behind (`Spring`). Every ware
hangs on its own node by its hook, so it swings. Clips: `wrapped` (loop, cloak shut), `open` (the greeting), `idle` (loop, cloak
open), `bow` (after a purchase), `close`. Faces +Z, origin on the floor, metres."""
import os
import sys

from merchant_kit import *
from chest_rig import basis, opal
from clip_kit import FPS, TAU, Curves
from glb_kit import Anim, Node, write_glb

sculpt_kit.DOMAIN = ((-1.6, -0.1, -1.2), (1.6, 2.8, 1.2))
OUT = os.path.join(ASSETS, 'props', 'merchant.glb')

# ===================================================================== the skeleton
HINGE = [0.24, 0.52, 0.80]                                   # how far out along the open cloak each hinge is
CX, CZ = [0, 0.27, 0.74, 1.06], [-0.26, -0.2, 0.02, 0.3]      # the open cloak from above: x and z from the middle to the hand
WY, HY = 1.62, 1.3                                           # the hinges' height, and where the loose cloth begins
SPINE, CHEST, HEAD = (0, 0.92, 0), (0, 1.36, 0), (0, 1.84, 0.03)
SIDES = (('L', 1), ('R', -1))
JOINTS = ['Body', 'Spine', 'Chest', 'Head'] + [k + s + str(i) for s, _ in SIDES for i in range(3) for k in 'WH']


def hinge(sd, i):
    return np.array((sd * HINGE[i], WY, float(np.interp(HINGE[i], CX, CZ))))


def smooth(x, a, b):
    t = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


# ===================================================================== the body
def cloak(u, v):
    a = (u - 0.5) * 2                                                       # -1..1 across
    A = np.abs(a)
    arm = np.interp(A, [0, 0.2, 0.55, 1.0], [1.78, 1.72, 1.6, 1.68])         # its top edge, along the arms
    low = np.interp(A, [0, 0.5, 0.8, 1.0], [0.03, 0.06, 0.22, 0.42]) + 0.05 * np.sin(A * 23) * np.clip(A * 2, 0, 1)
    wide = np.interp(v, [0, 0.35, 1], [1.0, 1.0, 0.86])
    x = np.sign(a) * np.interp(A, [0, 0.2, 0.6, 1], CX) * wide
    calm = 1 - 0.75 * np.clip((A - 0.12) / 0.1, 0, 1)                          # the lining hangs smoother where the wares are
    z = np.interp(A, [0, 0.2, 0.6, 1], CZ) + calm * (0.055 * np.sin(a * 26 + 1) + 0.02 * np.sin(a * 47)) * (0.2 + v) + 0.05 * v * np.sin(a * 9)
    return (x, arm + (low - arm) * v, z)


def sculpt():
    s = Sculpt(0.0125, (-1.35, -0.05, -0.6), (1.35, 2.5, 0.8), ('Robe', 'Hood', 'Cloak'))
    s.limb('Robe', [(0, 0.05, -0.02, 0.24), (0, 0.6, -0.02, 0.185), (0, 1.15, 0.0, 0.17), (0, 1.55, -0.02, 0.2)], 0.08)
    s.blob('Robe', (0, 0.08, 0.0), (0.33, 0.3, 0.3), k=0.1)
    pleat(s, (0, 0), -0.05, 1.5, 9, 0.085, 21)
    sheet(s, 'Cloak', cloak, 0.022, 420, 320, 0.02)
    for sd in (-1, 1):                                                      # the arms that hold it
        s.limb('Cloak', [(sd * 0.2, 1.72, -0.06, 0.13), (sd * 0.6, 1.58, 0.06, 0.1), (sd * 0.95, 1.67, 0.3, 0.07)], 0.05)
        for i, x in enumerate((0.36, 0.46, 0.57, 0.67, 0.78)):               # creases where the cloth pulls over them
            y, z = np.interp(x, [0.2, 0.6, 0.95], [1.72, 1.58, 1.67]), np.interp(x, [0.2, 0.6, 0.95], [-0.06, 0.06, 0.3])
            s.carve([(sd * (x + 0.05 * math.sin(q * 1.3 + i)), y + 0.115 * math.cos(q), z + 0.115 * math.sin(q)) for q in np.linspace(-0.3, 2.6, 8)], 0.011, 0.016)
    # a short mantle over the shoulders, its edge cut in points
    s.blob('Robe', (0, 1.72, -0.03), (0.33, 0.15, 0.24), rotx(10), 0.05)
    def mantle(u, v):
        th = (u - 0.5) * 2 * 2.0
        r = 0.2 + 0.17 * v ** 0.8
        y = 1.83 - 0.2 * v - 0.055 * v * np.abs(np.sin(th * 4.5)) ** 0.8
        return (r * 1.12 * np.sin(th), y, 0.0 + r * 0.92 * np.cos(th))
    sheet(s, 'Robe', mantle, 0.019, 260, 90, 0.012)
    cave, R, at = hood(s, (0, 2.0, 0.12), 6, 0, 1.12, 0.14, 0.02)
    for sd in (-1, 1):                                                      # the cowl's folds, running back from the brow
        for a0, r0 in ((25, 0.235), (62, 0.23), (100, 0.225)):
            a = math.radians(a0) * sd
            s.carve([at(r0 * math.sin(a) * w, 0.03 + 0.27 * math.cos(a) * w, z) for z, w in ((0.1, 0.98), (0.0, 1.0), (-0.1, 0.98), (-0.2, 0.86))], 0.012, 0.02)
    blobcut(s, *cave, k=0.02)
    cut_floor(s)
    return s, cave, R, at


def body(s, cave, order):
    ic, near = in_cave(cave), in_cave(cave, 1.24)

    def zones(p, n):
        A = np.abs(p[:, 0])
        narrow = np.interp((1.68 - p[:, 1]) / 1.26, [0.35, 1], [1.0, 0.86])
        back = np.interp(A / narrow, CX, CZ) + 0.03
        lining = (p[:, 1] < 1.62) & (A > 0.15) & (n[:, 2] - n[:, 0] * np.sign(p[:, 0]) * 0.4 > 0.05)
        lining &= (np.abs(p[:, 2] - back) < 0.17) & ((A > 0.36) | (p[:, 2] < -0.05) | ((A > 0.24) & (p[:, 1] > 0.5)))
        edge = lining & (np.abs(A - 1.06 * narrow + 0.05) < 0.018)
        # a woven diamond pattern in the lining, a shade darker
        a, b = (A * 9.5) % 1 - 0.5, (p[:, 1] * 6.2 + 0.5 * (np.floor(A * 9.5) % 2)) % 1 - 0.5
        dia = lining & (np.abs(np.abs(a) + np.abs(b) - 0.36) < 0.07)
        brow = near(p) & ~ic(p) & (p[:, 2] > 0.2) & (p[:, 1] > 1.75)
        r, th = np.hypot(p[:, 0] / 1.12, p[:, 2] / 0.92), np.arctan2(p[:, 0] / 1.12, p[:, 2] / 0.92)
        point = 1.63 - 0.055 * np.abs(np.sin(th * 4.5)) ** 0.8                                    # the mantle's edge
        mant = (p[:, 2] > 0.02) & (r > 0.3) & (r < 0.42) & (p[:, 1] < point + 0.022) & (p[:, 1] > 1.53) & (A < 0.37)
        band = (p[:, 1] < 0.17) & (p[:, 1] > 0.115) & (A < 0.42) & (p[:, 2] > 0)
        return [('lining', lining), ('weave', dia), ('gold', edge | brow | mant | band), ('mud', muddy(p, 0.24)), ('black', ic(p))]
    weave = RED[:1] + RED[:-1]
    m, v, f = finish(s, 'Robe', 24000, 72, OUTLINE, ramps=dict(skin=PURPLE, lining=RED, weave=weave, gold=GOLDC, black=BLACK, mud=MUD), low=True,
                     lift=1.1, zones=zones)
    # which joints each point follows
    d = {b: s.sample(s.bone[b], v) for b in s.bone}
    A, y = np.abs(v[:, 0]), v[:, 1]
    wing = 1 / (1 + np.exp(-(d['Cloak'] - np.maximum(d['Robe'], d['Hood'])) / 0.012)) * smooth(A, 0.2, 0.32)
    head = smooth(y, 1.74, 1.86) * (d['Hood'] > d['Cloak'] - 0.02)
    chest, spine = smooth(y, 1.05, 1.42), smooth(y, 0.45, 0.95)
    W = np.zeros((len(v), len(order)))
    col = lambda n: order.index(n)
    core = 1 - wing
    W[:, col('Head')] = core * head
    W[:, col('Chest')] = core * (1 - head) * chest
    W[:, col('Spine')] = core * (1 - head) * (1 - chest) * spine
    W[:, col('Body')] = core * (1 - head) * (1 - chest) * (1 - spine)
    loose = 1 - smooth(y, 0.5, HY)
    k1, k2 = smooth(A, HINGE[1] - 0.09, HINGE[1] + 0.09), smooth(A, HINGE[2] - 0.09, HINGE[2] + 0.09)
    for sn, sd in SIDES:
        on = wing * (v[:, 0] * sd > 0)
        for i, share in enumerate((1 - k1, k1 * (1 - k2), k1 * k2)):
            W[:, col('H%s%d' % (sn, i))] = on * share * loose
            W[:, col('W%s%d' % (sn, i))] = on * share * (1 - loose)
    import scipy.sparse as sp
    e = np.concatenate([f[:, [0, 1]], f[:, [1, 2]], f[:, [2, 0]]])
    G = sp.coo_matrix((np.ones(len(e) * 2), (np.r_[e[:, 0], e[:, 1]], np.r_[e[:, 1], e[:, 0]])), (len(v),) * 2).tocsr()
    G.data[:] = 1
    D = sp.diags(1 / np.maximum(np.asarray(G.sum(1)).ravel(), 1))
    for _ in range(3):
        W = 0.5 * W + 0.5 * (D @ G @ W)
    top = np.argsort(-W, 1)[:, :4]
    ww = np.take_along_axis(W, top, 1)
    ww /= ww.sum(1, keepdims=True)
    tree = cKDTree(v)

    def binder(pos):
        i = tree.query(pos)[1]
        return top[i], ww[i]
    m.binder = binder
    return m


def face_mirror(g, R, at):
    """The oval opal mirror in its gold frame: shards round a crack, each tilted a little so they catch the light apart."""
    m = Mesh('Face', OUTLINE)
    fire = Tone('m_opal', opal(5, 48), glow=0.9, hi=1.15, lo=0.8)
    dark = flat('m_crack', '#04121e')
    fc, nz = np.array(at(0, -0.01, 0.13)), R @ np.array((0, 0, 1.0))
    ux, uy = R @ np.array((1.0, 0, 0)), R @ np.array((0, 1.0, 0))
    disc(m, dark, fc - nz * 0.002, nz, 0, 0.12, 0.008, 24, 1.42) if hasattr(dark, 'mid') else m.ppoly(
        dark, [fc + ux * math.sin(-a) * 0.12 + uy * math.cos(-a) * 0.17 + nz * 0.004 for a in np.linspace(0, TAU, 25)[:-1]])
    disc(m, g.gold, fc, nz, 0.112, 0.142, 0.03, 24, 1.42)
    rng = np.random.default_rng(3)
    N = 24
    P = lambda a, r: np.array((math.sin(a) * 0.118 * r, math.cos(a) * 0.118 * 1.42 * r))
    hub = np.array((0.028, 0.045))
    cuts = [0, 3, 7, 10, 14, 19, 21]
    for i, c0 in enumerate(cuts):
        c1 = cuts[(i + 1) % len(cuts)] + (N if i == len(cuts) - 1 else 0)
        tilt, lift = rng.normal(0, 0.08, 2), rng.uniform(0.0, 0.006)
        pts = [hub] + [P(TAU * k / N, 1) for k in range(c0, c1 + 1)]
        cen = np.mean(pts, 0)
        pts = [cen + (p - cen) * 0.955 for p in pts]
        w = [fc + ux * p[0] + uy * p[1] + nz * (0.014 + lift + (p - cen) @ tilt) for p in pts]
        t = (fire.mid, fire.hi, fire.lo)[i % 3]
        uv = [(p[0] * 3.2 + i * 0.23, -p[1] * 3.2 + i * 0.31) for p in pts]
        for k in range(1, len(w) - 1):
            b, c = (k, k + 1) if np.dot(np.cross(w[k] - w[0], w[k + 1] - w[0]), nz) > 0 else (k + 1, k)
            m.tri(t, w[0], w[b], w[c], uv[0], uv[b], uv[c])
    for a in range(0, 360, 45):                                             # points round the frame
        d = np.array((math.sin(math.radians(a)), math.cos(math.radians(a)) * 1.42))
        stud(m, g.gold, fc + ux * d[0] * 0.138 + uy * d[1] * 0.138 + nz * 0.026, nz, 0.013, 0.012)
    return m


# ===================================================================== the wares
BROOCH = 1.7                                                               # its height
SWING = {}                                                                  # node -> (the side it hangs on, its hinge, the length it swings by)


def moved(m, off):
    for p, _ in m.groups.values():
        p[:] = [q - off for q in p]
    return m


SLOTS = [(0.445, 1.43), (-0.445, 1.43), (0.815, 1.48), (-0.815, 1.48)]             # where each hook is: x, y
ROPE, OFF = 0.09, 0.045                                                      # its cord, and how far its back is held off the cloth
HALF, LONG = 0.18, 0.81                                                      # the biggest ware there is (scripts/World/ware_model.gd, ROOM), hung from its cord


def wares(g, s, nodes):
    """Four hooks in the lining, each with a cord. The game hangs what he is selling at the cord's end, (0, -ROPE, OFF)."""
    for k, (x, y) in enumerate(SLOTS):
        sn, sd = ('L', 1) if x > 0 else ('R', -1)
        i = int(np.searchsorted(HINGE, abs(x)) - 1)
        q, n = s.hit((x, y, 1.6), (0, 0, -1), 3.0)
        yaw = -sd * (15 if k < 2 else 34)                                     # faces about the way the cloth does
        hook = q + (0, 0, 0.008)
        par = nodes['W' + sn + str(i)]
        nd = par.add(Node('Hook%d' % k, t=hook - par.at, r=(0, yaw, 0)))
        m = Mesh('Ware%d' % k, OUTLINE)
        g.rope_(m, [(0, 0, 0), (0, -ROPE * 0.4, OFF * 0.9), (0, -ROPE - 0.012, OFF + 0.02)], 0.007)
        stud(m, g.brass, (0, 0, 0), (0, 0, 1), 0.02, 0.014)
        nd.add(Node('Ware%d' % k, m))
        SWING['Ware%d' % k] = (sn, i, 0.4)


def dress(g, s, nodes):
    """What he wears: an opal brooch that holds the mantle shut, the belt and the lantern at his hip."""
    m = Mesh('Brooch', OUTLINE)
    at, n = s.hit((0, BROOCH, 1.6), (0, 0, -1), 3.0)
    n = np.array((0, n[1], n[2])) / np.hypot(n[1], n[2])
    disc(m, g.gold, at, n, 0.032, 0.056, 0.016, 12)
    stud(m, Tone('m_opal', opal(5, 48), glow=0.3, hi=1.1, lo=0.8), at + n * 0.004, n, 0.036, 0.02, 10)
    u, v, _ = basis(n)
    for a in range(0, 360, 90):
        stud(m, g.gold, at + (u * math.cos(math.radians(a)) + v * math.sin(math.radians(a))) * 0.058, n, 0.014, 0.018)
    nodes['Chest'].add(Node('Brooch', moved(m, nodes['Chest'].at)))
    b = Mesh('Belt', OUTLINE)
    b.tube(g.leather, [(0.215 * math.sin(a), 0.98, 0.215 * math.cos(a)) for a in np.linspace(0, TAU, 21)], [0.024] * 21, 5)
    disc(b, g.brass, (0, 0.98, 0.235), (0, 0, 1), 0.022, 0.05, 0.015, 10)
    nodes['Spine'].add(Node('Belt', moved(b, nodes['Spine'].at)))
    at = np.array((-0.13, 0.965, 0.265))
    w = Mesh('Lantern', OUTLINE)
    g.lantern(w, at, 0.9)
    nodes['Spine'].add(Node('Lantern', moved(w, at), t=at - nodes['Spine'].at))


# ===================================================================== the clips
# Channels: fold_l, fold_r (1 shut, 0 open, below 0 flung wide), drop (degrees the arms hang lower), body, spine, chest, head
# (xyz degrees: x+ tips forward, y+ turns to his left, z+ leans to his right), rise (metres)
FOLD = (22.0, 49.0, 42.0)                                                   # degrees each hinge turns to shut the cloak
REST = dict(fold_l=0, fold_r=0, drop_l=0, drop_r=0, spine=(0, 0, 0), chest=(0, 0, 0), head=(0, 0, 0), rise=0)
SHUT = dict(fold_l=1, fold_r=1, drop_l=7, drop_r=7, spine=(2, 0, 0), chest=(5, 0, 0), head=(7, 0, 0), rise=-0.03)
LAG = dict(spine=-0.03, chest=0.0, fold_r=0.0, fold_l=0.07, drop_r=0.02, drop_l=0.08, head=0.07)


class Spring:
    """The loose cloth and the wares, dragged after the arms: how far behind the fold they are, at every frame."""
    def __init__(s, x, dt, w=9.0, z=0.32):
        s.dt, sub = dt, 16
        y, v, s.off = x[0], 0.0, []
        for i in range(len(x)):
            for k in range(sub if i else 0):
                t = x[i - 1] + (x[i] - x[i - 1]) * (k + 1) / sub
                v += (w * w * (t - y) - 2 * z * w * v) * dt / sub
                y += v * dt / sub
            s.off.append(y - x[i])

    def __call__(s, t):
        return s.off[min(int(round(t / s.dt)), len(s.off) - 1)]


def pose(q, off, t, n, breeze):
    """One frame: q the channels, off {side: (the cloth's lag, the wares' lag)}, breeze(k) a slow wave of the loop."""
    f = {'Body': {'t': (0, float(q['rise'][0]) * 0.3, 0)}, 'Spine': {'r': tuple(q['spine'])}, 'Chest': {'r': tuple(q['chest']), 't': (0, float(q['rise'][0]), 0)},
         'Head': {'r': tuple(q['head'])}}
    lean = float(q['spine'][0] + q['chest'][0])
    # shut, the cloak lies closer to him than the wares are deep: they are put away while it covers them
    shown = lambda sn: 0.001 + 0.999 * (1 - float(smooth(q['fold_' + sn.lower()][0], 0.28, 0.5)))
    for sn, sd in SIDES:
        fold, drop = float(q['fold_' + sn.lower()][0]), float(q['drop_' + sn.lower()][0])
        cloth, sway = off[sn]
        turned = 0.0
        for i in range(3):
            a = FOLD[i] * fold + (5.0 * fold if i == 2 and sn == 'R' else 0)           # the right side laps over the left
            f['W%s%d' % (sn, i)] = {'r': (0, -sd * a, (-sd * drop if i == 0 else 0))}
            turned += a
            wind = 2.2 * breeze(i * 1.3 + (0 if sd > 0 else 2)) * (1 - 0.6 * max(fold, 0))
            f['H%s%d' % (sn, i)] = {'r': (wind - lean * math.cos(math.radians(turned)), -sd * FOLD[i] * cloth * 0.9, (sd * drop * 0.6 if i == 0 else 0))}
    for name, (sn, i, L) in SWING.items():
        cloth, sway = off[sn]
        k = 1.0 / (0.5 + L)
        x = -sway * 34 * k * (i + 1) / 2 + 2.5 * breeze(hash_(name)) - lean * 0.5
        f[name] = {'r': (x, 0, (1 if sn == 'L' else -1) * sway * 10 * k), 's': (shown(sn),) * 3}
    hip, seen = 3 * breeze(0.7), min(shown('L'), shown('R'))
    f['Lantern'] = {'r': (-lean - 1.5 * hip, 0, hip), 's': (seen,) * 3}
    return f


def hash_(name):
    return sum(map(ord, name)) * 0.77


def clip(name, length, keys, wave=(), hits=()):
    """wave: fn(t) -> {channel: what a loop's slow waves add}."""
    c = Curves(REST, [(a, k, e) for a, k, e in keys], hits, LAG)
    n = int(round(length * FPS)) + 1
    ts = np.linspace(0, length, n)
    q = []
    for t in ts:
        v = {k: np.array(x, float) for k, x in c(t).items()}
        for k, d in (wave(t) if wave else {}).items():
            v[k] = v[k] + d
        q.append(v)
    dt = 1 / FPS
    off = {}
    for sn, _ in SIDES:
        x = [float(v['fold_' + sn.lower()][0]) for v in q]
        off[sn] = (Spring(x, dt), Spring(x, dt, 6.5, 0.28))
    turns = max(1, round(length / 2.4))
    fade = (lambda t: 1.0) if wave else (lambda t: 0.6)
    fn = lambda t: pose(q[min(int(round(t * FPS)), n - 1)], {s: (a(t), b(t)) for s, (a, b) in off.items()}, t, n,
                        lambda ph: fade(t) * (math.sin(TAU * turns * t / length + ph) - (0 if wave else math.sin(ph))))
    return Anim(name, length, fn, FPS)


class Clear:
    """Keeps every ware in front of the cloth: at each frame the cloth under it is bent as the game will bend it, and the ware is
    swung forward far enough that its flat back, HALF to each side and down to LONG, lies clear of it."""
    MARGIN = 0.012

    def __init__(s, root, mesh, joints):
        s.root, s.joints = root, joints
        pos = np.unique(np.round(np.concatenate([np.asarray(p, float) for p, _ in mesh.groups.values()]), 5), axis=0)
        pos = pos[(np.abs(pos[:, 0]) > 0.1) & (pos[:, 1] > 0.3) & (pos[:, 1] < 1.6)]
        s.pos = np.c_[pos, np.ones(len(pos))]
        s.idx, s.w = mesh.binder(pos)

    def world(s, f):
        out = {}
        def go(nd, P):
            d = f.get(nd.name, {})
            x, y, z, w = nd.r
            R = np.eye(4)
            R[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)], [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                         [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
            r = d.get('r', (0, 0, 0))
            out[nd.name] = P @ T(*(nd.t + np.asarray(d.get('t', (0, 0, 0))))) @ R @ Rz(r[2]) @ Ry(r[1]) @ Rx(r[0])
            for c in nd.children:
                go(c, out[nd.name])
        go(s.root, np.eye(4))
        return out

    def cloth(s, W):
        J = np.stack([W[n.name] @ T(*-n.at) for n in s.joints])
        return np.einsum('vj,vjab,vb->va', s.w, J[s.idx], s.pos)

    def need(s, f):
        """Degrees each ware has to hang forward, and how deep the cloth is in it as posed (metres)."""
        W = s.world(f)
        c = s.cloth(W)
        out = {}
        for name in SWING:
            p = (c @ np.linalg.inv(W['Hook' + name[4:]]).T)[:, :3]
            p = p[(np.abs(p[:, 0]) < HALF) & (p[:, 1] < -ROPE) & (p[:, 1] > -LONG) & (np.abs(p[:, 2]) < 0.24)]
            d, z = -p[:, 1], p[:, 2]
            a = np.arccos(np.clip((OFF - s.MARGIN) / np.hypot(d, z), -1, 1)) - np.arctan2(d, z)
            back = math.radians(-f[name]['r'][0])
            out[name] = (math.degrees(a.max()), float((z * math.cos(back) - d * math.sin(back)).max() - OFF))
        return out

    def fix(s, anim, loop):
        """The clip with its wares held clear."""
        n = int(round(anim.length * FPS)) + 1
        F = [anim.fn(k / FPS) for k in range(n)]
        need = [s.need(f) for f in F]
        deep = -1.0
        for name in SWING:
            lo = np.array([min(q[name][0], 60.0) for q in need])
            pad = (lambda x: np.r_[x[-7:-1], x, x[1:7]]) if loop else (lambda x: np.r_[[x[0]] * 6, x, [x[-1]] * 6])
            e = pad(lo)
            e = np.array([e[max(0, k - 3):k + 4].max() for k in range(len(e))])                            # early, late and smooth
            e = np.convolve(np.r_[[e[0]] * 3, e, [e[-1]] * 3], np.ones(7) / 7, 'valid')[6:-6]
            for k, f in enumerate(F):
                fwd = -f[name]['r'][0]
                over = fwd - e[k]
                f[name]['r'] = (-(e[k] + (over if over > 3 else 3 * math.exp((over - 3) / 3))), 0, f[name]['r'][2])   # swings freely, but never back past it
        if loop:
            print('  ', {w: (round(np.mean([-f[w]['r'][0] for f in F]), 1), round(np.mean([q[w][0] for q in need]), 1)) for w in SWING})
        for k, f in enumerate(F):
            got = s.need(f)
            deep = max([deep] + [got[w][1] for w in SWING if f[w]['s'][0] > 0.3])
        print('  %-8s wares hang %2.0f..%2.0f degrees forward, cloth %.1f mm from the nearest' % (
            anim.name, min(-f[w]['r'][0] for f in F for w in SWING), max([0] + [-f[w]['r'][0] for f in F for w in SWING if f[w]['s'][0] > 0.3]), -deep * 1000))
        return Anim(anim.name, anim.length, lambda t: F[min(int(round(t * FPS)), n - 1)], FPS)


def clips():
    W1, I1 = 4.8, 7.2
    w = lambda t, T_, k=1, ph=0.0: math.sin(TAU * k * t / T_ + ph)

    def wrapped(t):                                                         # breathing, a slow lean, the mirror turning to look about
        return dict(chest=(1.0 * w(t, W1, 2), 1.5 * w(t, W1), 0), spine=(0, 0, 1.2 * w(t, W1, 1, 0.6)), head=(1.5 * w(t, W1, 2, -0.7), 9 * w(t, W1, 1, -0.4), 2.5 * w(t, W1, 1, 0.9)),
                    rise=0.008 * w(t, W1, 2), fold_l=0.012 * w(t, W1, 2, 0.4), fold_r=0.012 * w(t, W1, 2, 0.1))

    def idle(t):                                                            # each arm rises and gives in its own time, to show off its side
        return dict(chest=(1.0 * w(t, I1, 3), 3.0 * w(t, I1), 0), spine=(0, 0, 1.8 * w(t, I1, 1, 0.6)), head=(2 * w(t, I1, 3, -0.7) + 1.5, 7 * w(t, I1, 1, -0.5), 7 * w(t, I1, 1, 0.7)),
                    rise=0.008 * w(t, I1, 3), fold_l=0.05 * w(t, I1, 2, 0.4), fold_r=0.05 * w(t, I1, 2, 2.3), drop_l=2.5 * w(t, I1, 1, 0.4), drop_r=2.5 * w(t, I1, 1, 3.4))
    # each one-off begins and ends on the loops' own first frames
    add = lambda base, d: {k: tuple(np.atleast_1d(np.asarray(base.get(k, REST[k]), float)) + d.get(k, 0)) for k in REST}
    shut, wide = add(SHUT, wrapped(0)), add(REST, idle(0))
    pull = dict(fold_l=1.13, fold_r=1.13, drop_l=12, drop_r=12, spine=(6, 0, 0), chest=(12, -6, 0), head=(14, -6, 0), rise=-0.07)
    fling = dict(fold_l=-0.2, fold_r=-0.2, drop_l=-7, drop_r=-9, spine=(-4, 0, 0), chest=(-7, 3, 0), head=(-9, 4, -6), rise=0.035)
    return [
        clip('wrapped', W1, [(0, SHUT, 'ease'), (W1, SHUT, 'ease')], wrapped),
        clip('open', 2.0, [(0, shut, 'ease'), (0.32, pull, 'ease'), (0.72, fling, 'snap'), (0.84, dict(fling, fold_l=-0.23, fold_r=-0.22), 'out'), (1.35, wide, 'ease'), (2.0, wide, 'ease')], hits=(0.72,)),
        clip('idle', I1, [(0, REST, 'ease'), (I1, REST, 'ease')], idle),
        clip('bow', 2.0, [(0, wide, 'ease'), (0.22, dict(spine=(-3, 0, 0), chest=(-4, 0, 0), head=(-7, 0, -4), rise=0.02), 'ease'),
                          (0.75, dict(spine=(14, 0, 0), chest=(20, 4, 0), head=(20, 4, 6), fold_l=0.22, fold_r=-0.12, drop_l=9, drop_r=2, rise=-0.05), 'ease'),
                          (1.15, dict(spine=(15, 0, 0), chest=(22, 4, 0), head=(24, 4, 7), fold_l=0.26, fold_r=-0.14, drop_l=10, drop_r=2, rise=-0.055), 'ease'), (2.0, wide, 'ease')]),
        clip('close', 1.3, [(0, wide, 'ease'), (0.2, dict(fold_l=-0.1, fold_r=-0.1, chest=(-3, 0, 0), head=(-3, 0, 0), rise=0.015), 'ease'),
                            (0.8, dict(add(SHUT, {}), fold_l=1.06, fold_r=1.06, chest=(9, 0, 0), head=(12, 0, 0)), 'ease'), (1.3, shut, 'ease')])]


# ===================================================================== all of it
def build():
    g = Goods()
    s, cave, R, at = sculpt()
    root = Node('Merchant')
    nodes = {}

    def joint(name, p, par):
        nd = Node(name, t=np.asarray(p, float) - (nodes[par].at if par else 0))
        nd.at = np.asarray(p, float)
        nodes[name] = (nodes[par] if par else root).add(nd)
    joint('Body', (0, 0, 0), None); joint('Spine', SPINE, 'Body'); joint('Chest', CHEST, 'Spine'); joint('Head', HEAD, 'Chest')
    for sn, sd in SIDES:
        for i in range(3):
            p = hinge(sd, i)
            joint('W%s%d' % (sn, i), p, 'W%s%d' % (sn, i - 1) if i else 'Chest')
            joint('H%s%d' % (sn, i), (p[0], HY, p[2]), 'W%s%d' % (sn, i))
    robe = body(s, cave, JOINTS)
    root.add(Node('Robe', robe, skin=[nodes[n] for n in JOINTS]))
    nodes['Head'].add(Node('Face', moved(face_mirror(g, R, at), nodes['Head'].at)))
    for sn, sd in SIDES:
        h = hand('Hand' + sn, (sd * 0.98, 1.68, 0.36), (sd * 0.5, 0.35, 0.75), (sd * 0.3, 0.7, -0.6), sd, (52, 60, 66, 70), 1.3, 0.8, 0.8)
        nodes['W%s2' % sn].add(Node('Hand' + sn, moved(h, nodes['W%s2' % sn].at)))
    wares(g, s, nodes)
    dress(g, s, nodes)
    return root, Clear(root, robe, [nodes[n] for n in JOINTS])


if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    r, clear = build()
    J = write_glb(out, r, [clear.fix(a, a.name in ('wrapped', 'idle')) for a in clips()], indexed=True, mip=True)
    tri = sum(J['accessors'][p['indices']]['count'] // 3 for m in J['meshes'] for p in m['primitives'] if J['materials'][p['material']]['name'] != 'outline')
    print(out, os.path.getsize(out) // 1024, 'KB,', tri, 'triangles,', len(J['meshes']), 'meshes,', sum(len(m['primitives']) for m in J['meshes']), 'surfaces')
