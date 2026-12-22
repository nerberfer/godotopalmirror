"""The Sand Sentry's sculpted tower (Drayton, Dec 21 2026: his least favourite things were "the back of the model, the fact that
most of the detail only shows in 2d, and that the eyes aren't as striking in the game as in the original design").

It keeps the concept art's design (art/sand_sentry_concept.png): ruined blocks held in a column of folded flesh, four bleeding
eyes, red stone. Everything is a real volume now, all the way round: chipped blocks, sinews that grip them, ridged folds round
the eyes, and eyes that are balls behind lids of their own, so they can look, blink and stare.

Parts, in model metres (x to the model's left, y up, z forward): the flesh (`core`, one skin that bends), the blocks (`block`,
rigid), the eyes (`eyeball`, `lid`), the tears (`tears`), and the fallen stones round the foot (`rubble`, `pool`), which
belong to the floor and don't turn with the tower, so they lie all the way round it.
"""
import math

import numpy as np
from PIL import Image
from scipy import ndimage

import sculpt_kit as kit
from glb_kit import Material, Mesh, Ry, paint_noise, to_img
from sculpt_kit import Sculpt

kit.DOMAIN = ((-1.7, -0.1, -1.7), (1.7, 2.9, 1.7))

hexs = lambda *a: [tuple(int(c[i:i + 2], 16) for i in (0, 2, 4)) for c in a]
STONE = hexs('140a10', '22141c', '33222f', '443040', '5c3a44', '7a4446', '9c4b45', 'bb5548', 'cf6f5a', 'e0907a')
FLESH = hexs('0f0508', '1b0d13', '2a1821', '3a2431', '4c2e39', '643840', '7e4447', '99504b', 'b3665a')
# the halls' torches turn everything redder, which drowned the red eyes: the body starts out cooler than the concept's to end up like it
COOL = np.array((0.8, 1.02, 1.24))
STONE, FLESH = ([tuple(np.clip(np.array(c) * COOL, 0, 255).astype(int)) for c in ramp] for ramp in (STONE, FLESH))
SUN = (0.5, 0.74, 0.45)                 # the concept's light: from its left (the viewer's right), above and in front

YAW = 23.6                              # the concept's blocks all stand turned the same way
BLOCKS = {  # centre, size, extra turn (degrees: yaw, roll), seed
    'BlockTop': ((0.0, 2.18, 0.0), (0.86, 0.8, 0.82), (0, 0), 5),
    'BlockLeft': ((-0.36, 1.16, 0.0), (0.42, 0.7, 0.48), (0, 3), 6),
    'BlockRight': ((0.34, 1.1, -0.04), (0.4, 0.54, 0.42), (0, -4), 7),
    'BlockBack': ((-0.02, 1.5, -0.33), (0.46, 0.42, 0.34), (-14, 5), 8),
    'BlockLow': ((0.42, 0.42, -0.02), (0.44, 0.7, 0.46), (4, 0), 9),
    'BlockHeel': ((-0.24, 0.42, -0.36), (0.46, 0.62, 0.4), (30, -5), 10),
}
GRIPPED = ('BlockLeft', 'BlockRight', 'BlockBack', 'BlockLow', 'BlockHeel')      # the ones fingers of flesh hold
SHAPE = {}                              # block name -> `hewn`'s taper and cut (the boss's crown: sentry_boss_rig.py)
EYES = {  # centre, radius, the way it faces (degrees: turn, up), what it sits in, how far its lids stand open (degrees: upper, lower)
    'Eye0': ((0.14, 2.1, 0.30), 0.185, (6, 0), 'BlockTop', (25, 30)),
    'Eye1': ((-0.05, 1.56, 0.24), 0.145, (-4, 0), 'Core', (22, 27)),
    'Eye2': ((0.2, 1.13, 0.29), 0.155, (8, 0), 'Core', (23, 28)),
    'Eye3': ((-0.07, 0.72, 0.36), 0.19, (-3, 0), 'Core', (22, 27)),
    'Eye4': ((0.13, 1.02, -0.33), 0.15, (168, 0), 'Core', (17, 14)),                # one that watches its back, half shut
}


def rot(yaw=0.0, pitch=0.0, roll=0.0):
    y, p, r = (math.radians(a) for a in (yaw, -pitch, roll))
    Y = np.array([[math.cos(y), 0, math.sin(y)], [0, 1, 0], [-math.sin(y), 0, math.cos(y)]])
    X = np.array([[1, 0, 0], [0, math.cos(p), -math.sin(p)], [0, math.sin(p), math.cos(p)]])
    Z = np.array([[math.cos(r), -math.sin(r), 0], [math.sin(r), math.cos(r), 0], [0, 0, 1]])
    return Y @ X @ Z


def block_frame(nm):
    c, size, (yaw, roll), seed = BLOCKS[nm]
    return np.array(c), np.array(size), rot(YAW + yaw, 0, roll), seed


# ===================================================================== sculpting
def hewn(s, bone, c, size, R, seed, chips=9, wear=0.05, k=0.02, taper=0.0, cut=None):
    """A block of cut stone: nearly square sides, its corners and edges broken off by flat chips.
    taper: how far its sides lean in as it rises. cut: ((x, y, z), at), a plane it was broken off along."""
    rng = np.random.default_rng(seed)
    c, h = np.asarray(c, float), np.asarray(size, float) / 2
    m = np.linalg.norm(h) + 0.05
    sl, P = s.box(c - m, c + m)
    q = (P - c) @ R
    d = np.full(q.shape[:3], 9.0, np.float32)
    for ax in range(3):
        for sd in (-1, 1):
            n = np.zeros(3); n[ax] = sd
            n += rng.normal(0, 0.03, 3) + (0, taper * (ax != 1), 0); n /= np.linalg.norm(n)
            d = np.minimum(d, h[ax] - q @ n)
    for _ in range(chips):                                         # a corner or an edge knocked off
        sg = rng.choice([-1, 1], 3).astype(float)
        if rng.random() < 0.55:
            sg[rng.integers(3)] = rng.uniform(-0.5, 0.5)
        n = sg * rng.uniform(0.6, 1.3, 3); n /= np.linalg.norm(n)
        reach = np.abs(n) @ (h * np.minimum(np.abs(sg), 1))
        d = np.minimum(d, reach - rng.uniform(0.3, 1.0) * wear * 1.6 - (q - 0) @ n)
    if cut:
        n = np.array(cut[0], float); n /= np.linalg.norm(n)
        d = np.minimum(d, cut[1] - q @ n)
    s.plate[sl] = np.where(d > np.maximum(s.acc[sl], -0.03), seed % 250 + 1, s.plate[sl])
    s._put(bone, sl, d, k)


def eye_folds(s, bone, nm, rings=((1.45, 0.034), (1.85, 0.036)), mound=1.0):
    """The flesh round an eye: a mound, almond ridges round it (heavy above, bags below), and the hole for the ball."""
    c, r, (yaw, up), _, _ = EYES[nm]
    c, R = np.array(c), rot(yaw, up)
    rng = np.random.default_rng(int(nm[-1]) + 40)
    s.blob(bone, c + R @ (0, 0.02, -0.35 * r), np.array((2.15, 1.62, 1.0)) * r * mound, R, 0.05)
    for j, (f, th) in enumerate(rings):
        for sd in (1, -1):
            pts = []
            wide = f * (1.0 if sd > 0 else 0.96)
            for a in np.linspace(-1, 1, 15):
                x = a * wide * r * 1.12
                lift = (1 - abs(a) ** 2.2) * (f - 0.28) * r * (0.98 if sd > 0 else 0.82)
                y = sd * lift + rng.normal(0, 0.006)
                z = 0.74 * r - 0.5 * r * (f - 1.3) - 0.95 * r * a * a
                w = th * (r / 0.17) * (0.45 + 0.75 * (1 - a * a)) * (1.1 if sd > 0 else 0.95)
                pts.append((*(c + R @ (x, y, z)), max(w, 0.008)))
            s.limb(bone, pts, 0.013)
    # crow's feet
    for sd in (-1, 1):
        for a in (-24, 4, 30):
            d = np.array((sd * math.cos(math.radians(a)), math.sin(math.radians(a)), -0.55))
            p0 = c + R @ (d * 1.55 * r + (0, 0, 0.62 * r))
            p1 = c + R @ (d * 2.35 * r + (0, 0, 0.45 * r))
            s.limb(bone, [(*p0, 0.022), (*p1, 0.008)], 0.014)
    hole = r * 1.2
    sl, P = s.box(c - hole - 0.04, c + hole + 0.04)
    s.acc[sl] = -s._smax(-s.acc[sl], hole - np.linalg.norm(P - c, axis=-1), 0.012)
    front = c + R @ (0, 0, r)                                       # and nothing in front of it
    s.carve([tuple(front), tuple(c + R @ (0, 0, 2.6 * r))], r * 0.9, 0.02)


def block(nm):
    c, size, R, seed = block_frame(nm)
    m = np.linalg.norm(size) / 2 + 0.16
    s = Sculpt(0.0125, c - m, c + m, bones=('Block',))
    top = nm == 'BlockTop'
    hewn(s, 'Block', c, size, R, seed, 12 if top else 9, 0.085 if top else 0.06, **SHAPE.get(nm, {}))
    if top:
        eye_folds(s, 'Block', 'Eye0', rings=((1.45, 0.034), (1.8, 0.03)), mound=0.93)
        rng = np.random.default_rng(3)                              # stone gone soft under the eye, running down off the block
        for i, (x, z) in enumerate(((-0.2, 0.34), (-0.02, 0.4), (0.13, 0.38), (0.28, 0.3))):
            s.limb('Block', [(x, 1.98, z, 0.05), (x + 0.03, 1.86, z + 0.015, 0.06), (x - 0.02, 1.76, z - 0.05, 0.035)], 0.02)
        e, r = np.array(EYES['Eye0'][0]), EYES['Eye0'][1]           # round the eye the stone has turned to flesh
        sl, P = s.box(e - 2.4 * r, e + 2.4 * r)
        q = (P - e) / r
        edge = np.sqrt((q[..., 0] * 0.8) ** 2 + q[..., 1] ** 2 + (1.3 * np.minimum(q[..., 2], 0)) ** 2) + 0.12 * kit._smooth_noise(P.reshape(-1, 3), 0.1, 65).reshape(P.shape[:3])
        s.plate[sl] = np.where((edge < 1.62) | ((q[..., 1] < -0.9) & (np.abs(q[..., 0]) < 1.1 - 0.25 * (q[..., 1] + 0.9)) & (q[..., 2] > -0.3)), 0, s.plate[sl])
    weather(s)
    return s


def core():
    """The flesh: a heavy trunk that swells round each eye and squeezes between the blocks, with sinews gripping the stone."""
    s = Sculpt(0.0135, (-0.85, -0.06, -0.85), (0.85, 2.35, 0.85), bones=('Core',))
    B = 'Core'
    s.limb(B, [(0, -0.1, 0, 0.5), (0.0, 0.3, 0.0, 0.38), (-0.03, 0.75, 0.02, 0.32), (0.02, 1.1, 0.0, 0.27), (-0.03, 1.5, 0.0, 0.24),
               (0.0, 1.75, 0.0, 0.23), (0, 1.98, 0, 0.24)], 0.08)         # ends inside the top block, closed: the death bares it
    # roots spreading at the foot, between the stones
    for i in range(9):
        a = i * math.tau / 9 + 0.25
        d = np.array((math.sin(a), 0, math.cos(a)))
        s.limb(B, [(*(d * 0.32 + (0, 0.42, 0)), 0.09), (*(d * 0.52 + (0, 0.17, 0)), 0.075), (*(d * 0.74 + (0, 0.02, 0)), 0.045)], 0.035)
    # ropes of sinew winding up the trunk, all the way round
    rng = np.random.default_rng(12)
    for i in range(15):
        a0, y0 = i * math.tau / 15 + rng.uniform(-0.15, 0.15), rng.uniform(0.15, 0.4)
        turn, y1 = rng.uniform(-0.9, 0.9), rng.uniform(1.5, 1.95)
        pts = []
        for t in np.linspace(0, 1, 13):
            y = y0 + (y1 - y0) * t
            r = np.interp(y, [0, 0.3, 0.75, 1.1, 1.5, 1.95], [0.5, 0.385, 0.325, 0.28, 0.25, 0.27])
            a = a0 + turn * t + 0.16 * math.sin(t * 9 + i)
            pts.append((math.sin(a) * r, y, math.cos(a) * r, rng.uniform(0.028, 0.05)))
        s.limb(B, pts, 0.018)
    # fingers of flesh that hold each block: over its nearest edges, thinning to nothing on its faces
    for nm in GRIPPED:
        c, size, R, seed = block_frame(nm)
        g = np.random.default_rng(seed + 100)
        inward = -c * (1, 0, 1); inward /= np.linalg.norm(inward)
        side = np.cross((0, 1, 0), inward)
        for sd in (-1, 1):
            for v in (-0.62, -0.1, 0.42):
                y = c[1] + (v + g.uniform(-0.12, 0.12)) * size[1] / 2
                p = []
                for out, w, th in ((0.75, 0.55, 0.055), (0.25, 0.98, 0.045), (-0.2, 1.05, 0.034), (-0.62, 1.03, 0.014)):
                    q = c + inward * out * size[2] / 2 + side * sd * w * max(size[0], size[2]) / 2 * 1.04
                    p.append((q[0], y + g.uniform(-0.03, 0.03) - 0.05 * (0.75 - out), q[2], th))
                s.limb(B, p, 0.018)
        for x in (-0.3, 0.25):                                     # and over its top
            q0 = c + inward * 0.55 * size[2] + side * x * size[0]
            q1 = c + inward * 0.1 * size[2] + side * x * size[0]
            q2 = c - inward * 0.28 * size[2] + side * (x + 0.05) * size[0]
            y = c[1] + size[1] / 2
            s.limb(B, [(q0[0], y + 0.07, q0[2], 0.06), (q1[0], y + 0.012, q1[2], 0.04), (q2[0], y + 0.002, q2[2], 0.012)], 0.018)
    # under the top block the flesh spreads to carry it
    for i in range(10):
        a = i * math.tau / 10
        d = np.array((math.sin(a), 0, math.cos(a)))
        s.limb(B, [(*(d * 0.22 + (0, 1.5, 0)), 0.04), (*(d * 0.27 + (0, 1.7, 0)), 0.045), (*(d * 0.36 + (0, 1.83, 0)), 0.035)], 0.02)
    for nm in ('Eye1', 'Eye2', 'Eye3', 'Eye4'):
        eye_folds(s, B, nm)
    weather(s)
    return s


def rubble():
    """The fallen stones, lying all round the foot. They stay on the floor while the tower turns inside them."""
    s = Sculpt(0.0165, (-1.5, -0.05, -1.5), (1.5, 0.62, 1.5), bones=('Rubble',))
    rng = np.random.default_rng(21)
    n = 15
    for i in range(n):
        a = i * math.tau / n + rng.uniform(-0.1, 0.1)
        big = i % 3 == 0
        w = rng.uniform(0.3, 0.38) if big else rng.uniform(0.19, 0.26)
        h = rng.uniform(0.3, 0.46) if big else rng.uniform(0.18, 0.4)
        r = rng.uniform(0.8, 0.88) + (0.06 if big else 0)
        c = (math.sin(a) * r, h * 0.42, math.cos(a) * r)
        hewn(s, 'Rubble', c, (w, h, w * rng.uniform(0.8, 1.1)), rot(rng.uniform(0, 90), rng.uniform(-13, 13), rng.uniform(-13, 13)),
             200 + i, 6, 0.045, 0.006)
    for i in range(26):
        a, r = rng.uniform(0, math.tau), rng.uniform(0.98, 1.36)
        w = rng.uniform(0.05, 0.12) * (1.5 - 0.6 * (r - 0.98) / 0.38)
        s.rock_blob('Rubble', (math.sin(a) * r, w * 0.35, math.cos(a) * r), (w, w * 0.8, w), 300 + i, 0.006, 11, stone=False)
    s.plate[...] = 1
    weather(s)
    return s


# ===================================================================== the eyes
def eye_tex(n=48):
    """The concept's eye, looked at along +z: a big black pupil in a crimson iris, its lower rim burning, dark at the edge."""
    y, x = np.mgrid[0:n, 0:n]
    u, v = (x - (n - 1) / 2) / (n / 2), (y - (n - 1) / 2) / (n / 2)
    rad, ang = np.hypot(u, v), np.arctan2(v, u)
    rng = np.random.default_rng(4)
    ramp = np.array(hexs('0a0204', '2a060a', '5a0c10', '8e1418', 'c22420', 'ea3e28', 'ff6a3c', 'ffa566'))
    ray = 0.55 * np.sin(ang * 17 + 2 * np.sin(ang * 5)) + rng.normal(0, 0.45, rad.shape)
    low = np.clip((v + 0.12) / 0.55, 0, 1)                             # light pooled in the lower half
    val = 2.5 + 3.3 * low - 1.5 * np.clip(-v / 0.4, 0, 1) + ray - np.clip((rad - 0.52) / 0.2, 0, 1) * 4.2
    val += np.clip(1 - np.abs(rad - 0.32) / 0.07, 0, 1) * 1.1               # a hot ring round the pupil
    img = ramp[np.clip(np.round(val), 0, 6).astype(int)]
    img[rad < 0.27] = (6, 1, 3)
    veins = (rad > 0.72) & (np.sin(ang * 11 + 5 * rad) > 0.86)
    img[veins] = (122, 20, 22)
    img[(np.hypot(u + 0.17, v + 0.2) < 0.05)] = (255, 190, 160)          # a wet glint
    return Image.fromarray(img.astype(np.uint8)).convert('RGBA')


def eyeball(name, r, mat):
    m = Mesh(name, 0.0, smooth=True)
    segs, rings = 16, 10
    P = lambda i, j: r * np.array((math.sin(math.pi * j / rings) * math.cos(math.tau * i / segs),
                                   math.sin(math.pi * j / rings) * math.sin(math.tau * i / segs), math.cos(math.pi * j / rings)))

    def uv(p):
        k = math.acos(max(min(p[2] / r, 1), -1)) / (math.pi / 2)          # how far round from the front
        q = math.hypot(p[0], p[1]) or 1.0
        k = min(k, 0.98) * 0.5
        return 0.5 + k * p[0] / q, 0.5 - k * p[1] / q
    for j in range(rings):
        for i in range(segs):
            q = [P(i, j), P(i, j + 1), P(i + 1, j + 1), P(i + 1, j)]
            m.quad(mat, *q, *[uv(c) for c in q])
    return m


def lid_tex():
    a = np.zeros((16, 32, 3), np.uint8)
    rng = np.random.default_rng(8)
    ramp = np.array(FLESH)
    for y in range(16):
        base = [0, 2, 5, 6, 5, 2, 4, 5, 3, 1, 3, 4, 2, 1, 2, 1][y]
        a[y] = ramp[np.clip(np.round(base + rng.normal(0, 0.45, 32)), 0, 8).astype(int)]
    return Image.fromarray(a).convert('RGBA')


def lid(name, r, edge, upper, mat):
    """One lid at rest: a thick shell over the ball from its almond edge back into the head. It shuts by turning about x."""
    m = Mesh(name, 0.0, smooth=True)
    sg = 1 if upper else -1
    n, k = 14, 5
    inner, outer = 1.03 * r, (1.24 if upper else 1.19) * r

    def at(u, el, rad):                                                # u: -1..1 across, el: degrees up from straight ahead
        az = math.radians(88) * u
        e = math.radians(el) * sg
        # great circles about the x axis: corners stay put as it turns
        return rad * np.array((math.sin(az), math.cos(az) * math.sin(e), math.cos(az) * math.cos(e)))
    rows = []
    for j in range(k + 2):
        row = []
        for i in range(n + 1):
            u = -1 + 2 * i / n
            e0 = edge * (1 - 0.55 * abs(u) ** 2.4) if upper else edge * (1 - 0.4 * abs(u) ** 2)
            if j == 0:
                row.append(at(u, e0 + 3, inner))
            else:
                t = (j - 1) / k
                row.append(at(u, e0 + (112 - e0) * t, outer * (1 + 0.05 * math.sin(math.pi * min(t * 3, 1)))))
        rows.append(row)
    for j in range(k + 1):
        for i in range(n):
            q = [rows[j][i], rows[j][i + 1], rows[j + 1][i + 1], rows[j + 1][i]]
            uv = [(i / n, (j + 0.02) / (k + 1)), ((i + 1) / n, (j + 0.02) / (k + 1)), ((i + 1) / n, (j + 0.98) / (k + 1)), (i / n, (j + 0.98) / (k + 1))]
            if not upper:
                q, uv = q[::-1], uv[::-1]
            m.quad(mat, *q, *uv)
    return m


# ===================================================================== blood
def tears(m, mat, s, nm, rng, down, count=4, origin=(0, 0, 0)):
    """Blood running from an eye's lower lid over whatever is below it, as thin raised runs that end in a drop."""
    c, r, (yaw, up), _, _ = EYES[nm]
    c, R = np.array(c), rot(yaw, up)
    fwd, side = R @ (0, 0, 1), R @ (1, 0, 0)
    for i in range(count):
        x = (i - (count - 1) / 2) * r * 0.3 + rng.uniform(-0.012, 0.012)
        ln = down * (1.0 if i == 1 else rng.uniform(0.35, 0.75))
        w = rng.uniform(0.011, 0.016) * (1.3 if i == 1 else 1)
        ys = np.arange(r * 0.55, ln, 0.03)
        z = []
        for y in ys:
            p, _ = s.hit(c + side * x + fwd - np.array((0, y, 0)), -fwd, 1.25)
            here = (p - c) @ fwd if p is not None else -9
            z.append(max(here, z[-1] - 0.02 if z else r * 1.1))                # it hangs free under an overhang, then finds the wall
        z = np.array(z)
        for _ in range(3):
            z = np.maximum(z, np.convolve(np.pad(z, 1, mode='edge'), (0.25, 0.5, 0.25), 'valid'))
        pts = [c + side * (x + 0.006 * math.sin(y * 9 + i)) + fwd * (q + 0.002) - np.array((0, y, 0)) - np.array(origin) for y, q in zip(ys, z)]
        t = np.linspace(0, 1, len(pts))
        rad = w * (1.25 - 0.75 * t + 0.12 * np.sin(np.arange(len(pts)) * 1.3))
        rad[-2:] = w * 0.95
        m.tube(mat, pts, list(rad), sides=5)


def pool(mat):
    """Blood soaked into the floor between the stones, uneven all round."""
    rng = np.random.default_rng(31)
    m = Mesh('Pool')
    n = 28
    r = 1.12 + 0.12 * np.sin(np.arange(n) * 1.35) + rng.uniform(-0.1, 0.1, n)
    for i in range(n):
        a, b = i * math.tau / n, (i + 1) * math.tau / n
        p, q = r[i] * np.array((math.sin(a), 0, math.cos(a))), r[(i + 1) % n] * np.array((math.sin(b), 0, math.cos(b)))
        y = np.array((0, 0.012, 0))
        uv = lambda v: (v[0] * 1.6, v[2] * 1.6)
        m.tri(mat, y, p + y, q + y, uv(y), uv(p), uv(q))
    return m


# ===================================================================== surface
CRACK_CELL = 0.27                       # metres between cracks: the concept's blocks have broad calm faces


def cracks(p):
    """How deep in a crack each point of stone is (0..1), and the tone of the slab it lies on. Only some of the seams between
    slabs are open, so the lines wander and stop, and don't close into cobbles."""
    q = p + 0.026 * np.stack([kit._smooth_noise(p, 0.16, 40 + i) for i in range(3)], 1) + \
        0.012 * np.stack([kit._smooth_noise(p, 0.045, 44 + i) for i in range(3)], 1)
    kit.cells(q[:1], CRACK_CELL, 81)
    tree, _ = kit._CELLS[(CRACK_CELL, 81)]
    d, i = tree.query(q, k=2, workers=-1)
    a, b = np.minimum(i[:, 0], i[:, 1]), np.maximum(i[:, 0], i[:, 1])
    h = np.modf(np.sin(a * 12.9898 + b * 78.233) * 43758.5453)[0] % 1.0
    open_ = np.clip((h - 0.42) / 0.12, 0, 1)
    wide = 0.007 + 0.006 * np.clip(kit._smooth_noise(p, 0.2, 51), -0.6, 1.5)
    tone = np.modf(np.sin(i[:, 0] * 91.17) * 9543.31)[0] % 1.0
    return open_ * np.clip(1.25 - (d[:, 1] - d[:, 0]) / 2 / np.maximum(wide, 0.002), 0, 1), tone


def wrinkles(p):
    """Creases of the flesh (0..1): almond rings round every eye, closing up toward it, and long strands up the trunk between."""
    out, near = np.zeros(len(p)), np.zeros(len(p))
    for nm, (c, r, (yaw, up), _, _) in EYES.items():
        q = (p - np.array(c)) @ rot(yaw, up) / r
        f = np.hypot(q[:, 0] * 0.74, q[:, 1] * np.where(q[:, 1] > 0, 1.0, 1.12)) + 0.05 * kit._smooth_noise(p, 0.09, 61)
        on = np.clip((2.35 - f) / 0.5, 0, 1) * (q[:, 2] > -0.75) * (f > 1.02)
        ph = np.abs((f - 1.02) / 0.235 % 1.0 - 0.5) * 2                                # 1 at a crease
        c_ = np.clip((ph - 0.62) / 0.38, 0, 1) * np.clip(0.75 + 0.6 * kit._smooth_noise(p, 0.12, 62), 0, 1)
        out = np.maximum(out, on * c_)
        near = np.maximum(near, on)
    a = np.arctan2(p[:, 0], p[:, 2]) * 11 + 1.3 * kit._smooth_noise(p * (1, 0.35, 1), 0.12, 63) + p[:, 1] * 3
    strand = np.clip((np.abs(np.sin(a)) - 0.8) / 0.2, 0, 1)
    return np.maximum(out, 0.7 * strand * (1 - near))


def weather(s):
    """Cuts the cracks and a few dents into the stone."""
    near = (np.abs(s.acc) < 0.05) & (s.plate > 0)
    i = np.argwhere(near)
    p = s.lo + i * s.vox
    c, _ = cracks(p)
    f = (np.abs(s.acc) < 0.05) & (s.plate == 0)
    j = np.argwhere(f)
    s.acc[f] -= (0.013 * wrinkles(s.lo + j * s.vox)).astype(np.float32)
    dent = np.clip(kit._smooth_noise(p, 0.17, 55) - 1.1, 0, 1.2)
    s.acc[near] -= (0.017 * c + 0.007 * dent).astype(np.float32)


def paint(s, where, flesh):
    side = where.shape[0]
    has = ~np.isnan(where[..., 0])
    p = where[has].astype(float)
    n = s.normal(p, 1.6 * s.vox)
    fine = ndimage.gaussian_filter(s.acc, 0.8)
    small = ndimage.gaussian_filter(fine, 2.2) - fine
    broad = ndimage.gaussian_filter((s.acc > 0).astype(np.float32), 6.0)
    cre = np.clip(s.sample(small, p) / 0.0035, -1.3, 2.4)
    shut = s.sample(broad, p + n * 3 * s.vox)
    i = np.clip(np.round((p - n * 0.7 * s.vox - s.lo) / s.vox).astype(int), 0, s.n - 1)
    stone = s.plate[i[:, 0], i[:, 1], i[:, 2]] > 0
    L = np.array(SUN) / np.linalg.norm(SUN)
    light = n @ L
    back = np.clip(n @ np.array((-0.8, 0.1, -0.5)), 0, 1)                   # a little cool light on the far side, so it keeps its shape
    grain = np.random.default_rng(1).normal(0, 1, len(p))
    blot = kit._smooth_noise(p, 0.13, 2)
    walled = np.clip((shut - 0.34) / 0.22, 0, 1)
    c, tone = cracks(p)
    pit = np.clip(kit._smooth_noise(p, 0.05, 5) - 1.75, 0, 0.5) * 2
    sv = 4.35 + 2.9 * light + 0.7 * back + 0.9 * (tone - 0.5) - 0.75 * cre - 2.2 * walled - 3.8 * c - 2.2 * pit + 0.35 * blot + 0.12 * grain
    fv = 2.95 + 2.7 * light + 0.7 * back - 1.1 * cre - 2.6 * walled - 2.7 * wrinkles(p) + 0.35 * blot + 0.15 * grain
    out = np.where(stone[:, None], np.array(STONE)[np.clip(np.round(sv), 0, len(STONE) - 1).astype(int)],
                   np.array(FLESH)[np.clip(np.round(fv), 0, len(FLESH) - 1).astype(int)])
    img = np.zeros((side, side, 3), np.uint8)
    img[has] = out
    idx = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)
    return Image.fromarray(img[idx[0], idx[1]])


def painted(s, name, tris, outline, flesh=False, density=72):
    v, f, uv = kit.thin_and_unwrap(*kit.skin(s), tris=tris)
    side, where = kit.texels(v, f, uv, density)
    m = Mesh(name, outline, smooth=True)
    m.groups[Material(name.lower() + '_skin', paint(s, where, flesh), rough=0.9)] = [list(v[f].reshape(-1, 3)), list(uv.reshape(-1, 2))]
    return m, v, f
