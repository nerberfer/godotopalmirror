"""The Spore Puffer's body: a sculpted head with a face that has depth, and eight tentacles that taper and curve.

Drayton, Dec 21 2026, on the model before this (the sprite's drawing wrapped round a ball, with plain tubes under it): "i don't
like how flat it's face is and how non fluid the tentacles look". Kept from the drawing: the round spiked head shaded in bands
from the upper left, its dark spots, the dark-rimmed row of three grey eyes low on the face, pale inner and dark teal outer
tentacles that splay to lime hooks. New: the eyes sit deep in one socket under a heavy brow, with lids; cheeks; a snout under
them ending in a puckered, toothed mouth with a throat; the spots are pits; the tentacles have suckers and grow out of
collars in the head's underside.

Built with `sculpt_kit` in model metres (x to the viewer's right, y up, z forward), the origin at the enemy's own.
"""
import math

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.interpolate import CubicSpline
from scipy.spatial import cKDTree

import sculpt_kit
from glb_kit import Material
from opalbuster_head import rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen, weights

C = np.array((0.0, 1.338, 0.0))                       # the head's middle: where the drawing has it
R = (0.5, 0.45, 0.48)                                 # its radii
sculpt_kit.DOMAIN = ((-0.85, 0.4, -0.85), (0.85, 2.2, 0.95))
VOX = 0.0085
TRIS, DENSITY, SCALE = 11000, 105, 0.42

MOUTH = C + (0, -0.43, 0.4)                         # the middle of the lips
MOUTH_AX = np.array((0, -0.62, 0.78)) / np.hypot(0.62, 0.78)     # the way it points: ahead and down
EYES = [C + p for p in ((-0.18, -0.19, 0.385), (0.0, -0.195, 0.43), (0.18, -0.19, 0.385))]
EYE_R = (0.094, 0.1, 0.094)
EYE_YAW = (-13, 0, 13)
POD_R = 0.17
J = {'Head': C, 'Mouth': MOUTH - MOUTH_AX * 0.03, 'Brow': C + (0, -0.1, 0.36), 'CheekR': C + (0.27, -0.29, 0.26), 'CheekL': C + (-0.27, -0.29, 0.26)}
BONES = list(J)


def hx(s):
    return [tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) for h in s.split()]


SKIN = hx('16302f 26443f 38564e 4a645b 5d766b 6d807d 8d9f8f a5b59f bccbb0 d9e8c8')
SPOT = hx('081c26 0c2430 112d38 183842 1f4247 264c4f 2e5756 3a6560 477268 5a8375')
PALE = hx('1c3338 2c464b 3e5659 4c6265 5e7472 6d807d 7e9189 8d9f95 9daea1 adbdad')
TEAL = hx('061820 0b222c 112d38 183842 1f4247 264c4f 2e5756 356160 3d6c65 4a7b70')
SOCK = hx('16302f 1c383a 234345 2b4d4d 335755 3c605c 476a64 53756d 607f75 6e8a7f')
LIPS = hx('081c26 0c2430 112d38 1b3b42 264c4f 33595a 466a66 5f7f77 7c978b 9db3a2')
GUM = hx('0a0a10 1c1119 321c28 4d2c39 6b414a 865860')
HORN = hx('1d4a20 3a7a2b 5a9a35 7ec146 a8dd62')
RAMPS = dict(skin=SKIN, hi1=SKIN[1:] + SKIN[-1:], hi2=SKIN[2:] + SKIN[-1:] * 2, hi3=SKIN[4:] + SKIN[-1:] * 4, low=SKIN[:1] + SKIN[:-1], spot=SPOT, pale=PALE, teal=TEAL, sock=SOCK, lips=LIPS, gum=GUM, horn=HORN)

# the drawing's spots: x, y in its pixels, and how big
SPOTS_PX = [(26.4, 19.4, 2.6), (34.9, 13.9, 2.0), (39.9, 19.6, 1.9), (36.6, 22.4, 2.1), (31.7, 24.4, 2.1), (42.2, 23.6, 1.7), (47.3, 23.6, 2.4),
            (49.4, 27.9, 1.9), (42.9, 28.0, 2.3), (28.3, 28.6, 2.2)]


# ===================================================================== the head
def ring(c, ax, r, n, r_at=None):
    """Points round a circle about `ax`, and each one's outward direction."""
    u = np.cross(ax, (1.0, 0, 0)); u /= np.linalg.norm(u)
    w = np.cross(ax, u)
    out = []
    for i in range(n):
        a = math.tau * i / n
        d = math.cos(a) * u + math.sin(a) * w
        out.append((np.asarray(c) + d * (r if r_at is None else r_at(a)), d))
    return out


def scoop(s, c, r, rot=np.eye(3), k=0.02):
    c, r = np.asarray(c, float), np.asarray(r, float)
    m = r.max() + 2 * k
    sl, P = s.box(c - m, c + m)
    q = (P - c) @ rot
    a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
    s.acc[sl] = -s._smax(-s.acc[sl], np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min()), k)


def head(s, specs):
    s.blob('Head', C + (0, 0.02, -0.01), R, k=0.08)
    s.blob('Head', C + (0.03, 0.2, -0.12), (0.4, 0.27, 0.35), rotz(5), 0.1)                       # the dome sits back a little
    # the underside gathers into a collar for each tentacle
    for sp in specs:
        p, q, w = sp.at(0.0), sp.at(0.045), sp.at(0.1)
        s.limb('Head', [(*(C * 0.35 + p * 0.65), 0.13), (*p, 0.125), (*q, 0.108), (*w, 0.084)], 0.045)
    # the snout under the eyes, blunt and wide, and a cheek either side of it
    s.limb('Head', [(*(C + (0, -0.2, 0.1)), 0.25), (*(C + (0, -0.32, 0.25)), 0.19), (*(MOUTH - MOUTH_AX * 0.07), 0.15)], 0.06)
    for sd, n in ((1, 'CheekR'), (-1, 'CheekL')):
        s.blob(n, J[n], (0.13, 0.1, 0.13), roty(sd * 30) @ rotz(sd * 20), 0.06)
    # one socket for the three eyes, a pill lying on its side as drawn. Its walls hug the eyeballs all the way round: any gap left
    # over them shows as a black hole when a lid or the brow moves (Drayton, Dec 21 2026)
    for (x, y, z), er in zip(EYES, EYE_R):
        for ahead in (0.0, 0.07):
            scoop(s, (x, y, z + ahead), (er * 1.02,) * 3, k=0.012)
    # its rim: the dome hangs over the eyes in a heavy fold, and a thinner one runs under them
    edge = lambda a: C + (0.33 * math.copysign(abs(math.cos(a)) ** 0.7, math.cos(a)), -0.19 + 0.125 * math.copysign(abs(math.sin(a)) ** 0.8, math.sin(a)),
                          0.455 - 0.17 * abs(math.cos(a)) ** 2.2 + (0.022 if math.sin(a) > 0 else -0.035) * abs(math.sin(a)))
    top = [edge(a) for a in np.radians((172, 150, 125, 100, 80, 55, 30, 8))]
    s.limb('Brow', [(*p, q) for p, q in zip(top, (0.034, 0.045, 0.05, 0.045, 0.047, 0.053, 0.046, 0.034))], 0.035)
    low = [edge(a) for a in np.radians((188, 212, 240, 270, 300, 328, 352))]
    s.limb('Head', [(*p, q) for p, q in zip(low, (0.035, 0.034, 0.03, 0.028, 0.03, 0.035, 0.035))], 0.022)
    # the lips: a ring of puckered folds
    n = 11
    rng = np.random.default_rng(5)
    for i, (p, d) in enumerate(ring(MOUTH, MOUTH_AX, 0.112, n)):
        r = 0.042 * rng.uniform(0.84, 1.16)
        s.limb('Mouth', [(*(p - MOUTH_AX * 0.05 + d * 0.026), r * 0.95), (*(p + d * 0.008), r), (*(p + MOUTH_AX * 0.022 - d * 0.024), r * 0.62)], 0.01)
    # the throat
    s.carve([MOUTH + MOUTH_AX * 0.1, MOUTH - MOUTH_AX * 0.04], 0.08, 0.02)
    s.carve([MOUTH - MOUTH_AX * 0.05, MOUTH - MOUTH_AX * 0.17], 0.105, 0.04)


# degrees from the top, degrees round from the front, length (m), and the buds beside it (which way round its foot, their size)
THORNS = [(2, 180, 0.32, ((200, 0.4), (75, 0.3))), (33, 88, 0.29, ((160, 0.42),)), (32, -92, 0.28, ((20, 0.32), (190, 0.4))),
          (63, 86, 0.24, ((100, 0.38),)), (64, -92, 0.25, ((60, 0.42),)), (38, 172, 0.26, ((90, 0.4), (250, 0.32))),
          (62, 140, 0.22, ((200, 0.4),)), (60, -140, 0.23, ((150, 0.36),)), (74, 184, 0.20, ((40, 0.42),)), (92, 118, 0.14, ()),
          (93, -120, 0.16, ()), (99, 165, 0.12, ()), (98, -160, 0.13, ())]
SPIKES = []                                            # (foot, direction, length, radius) of each, for `spikes`
PITS = []                                              # (centre, radius) of each spot, for the paint
def thorns_and_pits(s):
    rng = np.random.default_rng(3)
    SPIKES.clear()
    for deg, az, ln, buds in THORNS:                   # the drawing's five across the crown, and more behind
        a, b = math.radians(deg), math.radians(az)
        d = np.array((math.sin(a) * math.sin(b), math.cos(a), math.sin(a) * math.cos(b)))
        p, n = s.hit(C + d * 1.2, -d)
        e1 = np.cross(n, (0.2, 0.1, 1.0)); e1 /= np.linalg.norm(e1)
        e2 = np.cross(n, e1)
        r = ln * 0.24
        s.blob('Head', p - n * 0.02, (r * 1.7, r * 1.1, r * 1.7), k=0.05)                    # the skin swells up round its foot
        for i in range(6):                             # and splits into a ragged collar gripping it
            c = math.tau * (i + rng.uniform(-0.2, 0.2)) / 6
            o = math.cos(c) * e1 + math.sin(c) * e2
            s.limb('Head', [(*(p + o * r * 1.5 - n * 0.01), r * 0.42), (*(p + o * r * 1.02 + n * r * rng.uniform(0.5, 1.1)), r * 0.24)], 0.014)
        lean = n + rng.normal(0, 0.07, 3)
        SPIKES.append((p - n * 0.012, lean, ln, r))
        for way, size in buds:
            c = math.radians(way)
            o = math.cos(c) * e1 + math.sin(c) * e2
            q, m = s.hit(p + o * r * 2.5 + n * 0.3, -n)
            s.blob('Head', q - m * 0.012, (r * size * 1.9,) * 3, k=0.03)
            SPIKES.append((q - m * 0.004, m + o * 0.35, ln * size, r * size * 1.1))
    PITS.clear()
    feet = [C + np.array((math.sin(a) * math.sin(b), math.cos(a), math.sin(a) * math.cos(b))) * R for a, b in np.radians([t[:2] for t in THORNS])]
    def pit(o, d, r):
        p, n = s.hit(o, d)
        if p is None or min(np.linalg.norm(p - f) for f in feet) < 0.1 + r or any(np.linalg.norm(p - q) < (r + rr) * 1.05 for q, rr in PITS):
            return False
        PITS.append((p, r))
        k = np.eye(3)
        s.blob('Head', p - n * r * 0.55, (r * 1.35,) * 3, k=0.02)                            # a raised rim
        scoop(s, p + n * r * 0.52, (r * 0.95,) * 3, k, 0.008)
        return True
    for x, y, r in SPOTS_PX:
        pit((C[0] + (x - 36) * 0.0215, C[1] + (27 - y) * 0.0215, 2.0), (0, 0, -1), r * 0.0165)
    got = 0
    while got < 26:                                    # the same round the sides and the back, in clusters
        a, h = rng.uniform(0.9, math.tau - 0.9), rng.uniform(-0.55, 0.9)
        d = np.array((math.sin(a) * math.sqrt(1 - h * h), h, math.cos(a) * math.sqrt(1 - h * h)))
        got += pit(C + d * 1.2, -d, rng.choice((0.022, 0.03, 0.036, 0.045))) or 0


FOLDS = [(C + (0, -0.02, 0.45), (0, 1, 0.1), 0.2, 0.045), (C + (0.3, -0.36, 0.2), (0.5, 1, 0), 0.14, 0.036), (C + (-0.3, -0.36, 0.2), (-0.5, 1, 0), 0.14, 0.036),
         (C + (0, -0.36, 0.32), (0, -0.4, 0.9), 0.15, 0.034)]


def sculpt(specs, level=3):
    s = Sculpt(VOX, (-0.66, 0.62, -0.66), (0.66, 2.02, 0.68), BONES)
    head(s, specs)
    if level >= 2:
        thorns_and_pits(s)
    if level >= 3:
        before, inside = s.acc.copy(), None
        roughen(s, FOLDS, SCALE, 0.8)
        sl, P = s.box(MOUTH - 0.2, MOUTH + 0.2)
        inside = np.linalg.norm(P - MOUTH, axis=-1) < 0.09
        s.acc[sl] = np.where(inside, before[sl], s.acc[sl])
    return s


def in_mouth(p):
    q = p - MOUTH
    along = q @ MOUTH_AX
    off = np.linalg.norm(q - along[:, None] * MOUTH_AX, axis=1)
    deep = np.clip(0.012 - along, 0, 0.2)
    return np.where((off < np.where(along > -0.045, 0.092, 0.135)) & (along < 0.012) & (along > -0.23), 0.12 + 5.5 * deep, 0)


def zones(specs):
    collars = [(sp.at(0.06), sp.outer) for sp in specs]
    pits, rad = np.array([q for q, _ in PITS]), np.array([r for _, r in PITS])

    def fn(p, n):
        wob = sculpt_kit._smooth_noise(p, 0.1, 9) * 0.012
        d, i = cKDTree(pits).query(p)
        spot = d < rad[i] * 1.0 + wob * 0.4
        q = p - C
        sock = np.min([np.linalg.norm((p - e) / (1.0, 1.0, 1.6), axis=1) for e in EYES], 0) < 0.122 + wob * 0.5
        sock &= (q[:, 2] > 0.2) & (q[:, 1] > -0.27)                         # not down on the snout
        lip = np.linalg.norm(p - MOUTH, axis=1) < 0.15 + wob
        dist = np.array([np.linalg.norm(p - c, axis=1) for c, _ in collars])
        near = dist.argmin(0)
        out = np.array([o for _, o in collars])[near]
        col = (dist.min(0) < 0.135 + wob * 1.5) & (q[:, 1] < -0.2)
        # the drawing's bands: round and round from a highlight on the upper left
        band = (q / R) @ (np.array((-0.42, 0.55, 0.72)) / np.linalg.norm((-0.42, 0.55, 0.72))) + wob * 2 + np.random.default_rng(9).normal(0, 0.012, len(p))
        face = q[:, 1] > -0.33
        return [('hi1', face & (band > 0.38)), ('hi2', face & (band > 0.7)), ('hi3', face & (band > 0.955)), ('low', band < -0.25), ('spot', spot), ('teal', col & out), ('pale', col & ~out), ('lips', lip), ('sock', sock)]
    return fn


def body(specs, order, outline):
    s = sculpt(specs)
    m, v, f = finish(s, 'Puffer', TRIS, DENSITY, outline, ramps=RAMPS, folds=FOLDS, scale=SCALE, low=False, lift=1.1,
                     zones=zones(specs), dark=in_mouth)
    j, w, _ = weights(s, v, f, order, soft=0.03)
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        return j[i], w[i]
    m.binder = binder
    return m, s


# ===================================================================== the tentacles
JOINTS = 10
SEG = np.linspace(0.0, 0.9, JOINTS)                    # where the joints sit along a tentacle (0 root, 1 tip)
TIP = 0.87                                             # the lime hook starts here


class Tentacle:
    """One tentacle's rest shape: a smooth curve from under the head, measured along its length."""
    def __init__(s, az, outer, length, seed):
        rng = np.random.default_rng(seed)
        s.outer, s.seed = outer, seed
        phi, az = math.radians(130 if outer else 140), math.radians(az)
        s.out = np.array((math.sin(az), 0.0, math.cos(az)))
        s.side = np.array((math.cos(az), 0.0, -math.sin(az)))
        root = C + np.array(R) * 0.84 * (math.sin(phi) * math.sin(az), math.cos(phi), math.sin(phi) * math.cos(az))
        # (down, out, sideways), metres: over the hip, in at the knee, then a long sweep out to the hook, as drawn
        if outer:
            k = [(0, 0, 0), (0.16, 0.1, 0.01), (0.42, 0.135, 0.03), (0.68, 0.09, 0.0), (0.9, 0.17, -0.04), (1.12, 0.37, -0.03), (1.3, 0.55, 0.02),
                 (1.4, 0.58, 0.04), (1.47, 0.5, 0.05)]
        else:
            k = [(0, 0, 0), (0.16, 0.035, 0.0), (0.4, 0.06, 0.06), (0.64, -0.0, 0.035), (0.86, -0.01, -0.07), (1.08, 0.08, -0.06), (1.26, 0.18, 0.03),
                 (1.36, 0.21, 0.06), (1.42, 0.13, 0.07)]
        k = np.array(k) * (length, 1.0, rng.choice((-1, 1)) * rng.uniform(0.8, 1.3)) + np.r_[[(0, 0, 0)] * 2, rng.normal(0, 0.022, (7, 3))]
        P = root + k[:, :1] * (0, -1, 0) + k[:, 1:2] * s.out + k[:, 2:] * s.side
        t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        fine = CubicSpline(t, P)(np.linspace(0, t[-1], 400))
        s.run = np.r_[0, np.cumsum(np.linalg.norm(np.diff(fine, axis=0), axis=1))]
        s.len = s.run[-1]
        s.run /= s.len
        s.fine = fine
        s.bumps = rng.uniform(0, math.tau, 2)

    def at(s, u):
        return np.array([np.interp(u, s.run, s.fine[:, i]) for i in range(3)])

    def radius(s, u):
        r = np.interp(u, (0, 0.07, 0.2, 0.45, 0.7, 0.86, 0.94, 1.0), (0.098, 0.084, 0.069, 0.06, 0.046, 0.034, 0.026, 0.005))
        return r * (1.06 if s.outer else 0.96) * (1 + 0.05 * math.sin(15 * u + s.bumps[0]) + 0.03 * math.sin(37 * u + s.bumps[1]))

    def weights(s, u, chain, body_):
        """Shared smoothly between three joints, so a bend runs along it instead of folding at one."""
        x = u / (SEG[1] - SEG[0])                      # joint k carries k .. k+1
        k = min(int(x), JOINTS - 1)
        f = min(x - k, 1.0)
        w = {k - 1: 0.5 * (1 - f) ** 2, k: 0.75 - (f - 0.5) ** 2, k + 1: 0.5 * f ** 2}
        out = {}
        for i, a in w.items():
            b = body_ if i < 0 else chain[min(i, JOINTS - 1)]
            out[b] = out.get(b, 0.0) + a
        return out


def specs():
    """0-3 the pale inner ones (front pair beside the snout, back pair), 4-7 the dark outer ones."""
    out = [Tentacle(a, False, 1.0 + 0.03 * ((i * 7) % 3), 11 + i) for i, a in enumerate((50, -52, 156, -153))]
    return out + [Tentacle(a, True, 1.0 + 0.03 * ((i * 5) % 3), 31 + i) for i, a in enumerate((82, -85, 121, -118))]


SKIN_W, SKIN_H = 48, 192                               # the tentacle skin: round (0 = the suckers' side) by along


def tentacle_skin(pale):
    """Lit from the upper left as drawn: a pale stripe down one side, dark down the other; blotches, creases across it,
    paler flesh between the suckers, and the lime hook with a ragged edge."""
    ramp = PALE if pale else TEAL
    rng = np.random.default_rng(7 if pale else 8)
    noise = lambda a, b: (lambda n: (n - n.mean()) / n.std())(ndimage.gaussian_filter(rng.random((SKIN_H, SKIN_W)), (a, b), mode='wrap'))
    y, x = np.mgrid[0:SKIN_H, 0:SKIN_W]
    u, v = (x + 0.5) / SKIN_W, (y + 0.5) / SKIN_H
    val = 5.3 + 2.0 * np.cos(math.tau * (u - 0.62)) + 0.55 * noise(5, 3) + 0.3 * rng.normal(0, 1, u.shape)
    blot = noise(4, 3) > 1.15
    val = np.where(blot, val - 2.2, val)
    row = np.cumsum(rng.uniform(5, 10, 40))                                                  # creases, closer toward the tip
    for r in row * (1.35 - 0.6 * row / SKIN_H):
        val -= 1.8 * np.clip(1 - np.abs(y - r - 1.6 * np.sin(math.tau * u + r)) / 1.1, 0, 1) * (np.abs(u - 0.5) < 0.42)
    under = np.minimum(u, 1 - u) < 0.12
    val = np.where(under, 6.6 + 0.5 * noise(2, 2), val)
    val -= 1.3 * np.clip(1 - v / 0.1, 0, 1)                                                  # shaded under the head
    img = np.array(ramp)[np.clip(np.round(val), 0, 9).astype(int)]
    green = v > TIP - 0.012 + 0.012 * noise(0.8, 1.2)
    g = np.clip(np.round(2.3 + 1.6 * np.cos(math.tau * (u - 0.62)) + 0.3 * rng.normal(0, 1, u.shape)), 0, 4).astype(int)
    img = np.where(green[..., None], np.array(HORN)[g], img)
    return Image.fromarray(img.astype(np.uint8))


def tentacle(B, mats, sp, chain, body_):
    """The tube, its two rows of suckers and the small claws beside the hook."""
    n, sides = 40, 10
    us = np.linspace(0, 1, n + 1)
    P = np.array([sp.at(u) for u in us])
    T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
    a = -sp.out - T[0] * (-sp.out @ T[0]); a /= np.linalg.norm(a)                              # toward the body: the suckers' side
    frames = []
    for t in T:                                                                               # carried along without twisting
        a = a - t * (a @ t); a /= np.linalg.norm(a)
        frames.append((a, np.cross(t, a)))
    def pt(i, k):
        c = math.tau * k / sides
        A, Bi = frames[i]
        r = sp.radius(us[i])
        flat = 0.86 if math.cos(c) > 0.5 else 1.0
        return P[i] + r * (flat * math.cos(c) * A + math.sin(c) * Bi)
    W = [sp.weights(u, chain, body_) for u in us]
    for i in range(n):
        for k in range(sides):
            q = [pt(i, k), pt(i, k + 1), pt(i + 1, k + 1), pt(i + 1, k)]
            uv = [(k / sides, us[i]), ((k + 1) / sides, us[i]), ((k + 1) / sides, us[i + 1]), (k / sides, us[i + 1])]
            w = [W[i], W[i], W[i + 1], W[i + 1]]
            mid = (P[i] + P[i + 1]) / 2
            B.tri(mats['skin'], q[0], q[1], q[2], uv[0], uv[1], uv[2], w[0], w[1], w[2], outward_from=mid)
            B.tri(mats['skin'], q[0], q[2], q[3], uv[0], uv[2], uv[3], w[0], w[2], w[3], outward_from=mid)
    # suckers
    u, sd = 0.14, 1
    while u < TIP - 0.02:
        i = u * n
        i0 = int(i)
        A = frames[i0][0] * (1 - i + i0) + frames[i0 + 1][0] * (i - i0)
        Bi, t, r = frames[i0][1], T[i0], sp.radius(u)
        d = A * math.cos(0.42) * 0.88 + Bi * sd * math.sin(0.42)
        d /= np.linalg.norm(d)
        c = sp.at(u) + d * r * 0.86
        e1 = np.cross(d, t); e1 /= np.linalg.norm(e1)
        e2 = np.cross(d, e1)
        rr = r * 0.36
        w = sp.weights(u, chain, body_)
        circ = lambda rad, h: [c + d * h + rad * (math.cos(math.tau * k / 7) * e1 + math.sin(math.tau * k / 7) * e2) for k in range(7)]
        base, lip, cup = circ(rr * 0.8, 0.0), circ(rr, rr * 0.75), c + d * rr * 0.25
        for k in range(7):
            m = (k + 1) % 7
            light, lt, dk = (0.875, 0.5), (0.625, 0.5), (0.125, 0.5)
            B.tri(mats['sucker'], base[k], base[m], lip[m], lt, lt, light, w, w, w, outward_from=c)
            B.tri(mats['sucker'], base[k], lip[m], lip[k], lt, light, light, w, w, w, outward_from=c)
            B.tri(mats['sucker'], lip[k], lip[m], cup, (0.375, 0.5), (0.375, 0.5), dk, w, w, w, outward_from=c - d)
        u += (r * 0.5) / sp.len + 0.008
        sd = -sd
    # the drawing's forked foot
    i = int(0.93 * n)
    for sg in (-1, 1):
        d = T[i] * 0.55 + frames[i][1] * sg * 0.8 - frames[i][0] * 0.25
        thorn(B, mats['claw'], P[i], d, 0.019, 0.1, sp.weights(0.93, chain, body_), curl=T[i] * 0.7)


def thorn(B, mat, base, d, r, h, jw, curl=(0, 0, 0), n=4, sides=5):
    d = np.asarray(d, float) / np.linalg.norm(d)
    pts, p = [], np.asarray(base, float)
    for i in range(n + 1):
        pts.append(p.copy())
        d = d + np.asarray(curl) / n; d /= np.linalg.norm(d)
        p = p + d * h / n
    e1 = np.cross(d, (0.3, 1, 0.2)); e1 /= np.linalg.norm(e1)
    e2 = np.cross(d, e1)
    rows = [[q + max(r * (1 - i / n) ** 0.8, 0.001) * (math.cos(math.tau * k / sides) * e1 + math.sin(math.tau * k / sides) * e2) for k in range(sides)]
            for i, q in enumerate(pts)]
    for i in range(n):
        for k in range(sides):
            m, uv, mid = (k + 1) % sides, ((0.25 + 0.5 * i / n) if k % 2 else (0.45 + 0.5 * i / n), 0.5), (pts[i] + pts[i + 1]) / 2
            B.tri(mat, rows[i][k], rows[i][m], rows[i + 1][m], uv, uv, uv, jw, jw, jw, outward_from=mid)
            B.tri(mat, rows[i][k], rows[i + 1][m], rows[i + 1][k], uv, uv, uv, jw, jw, jw, outward_from=mid)


# ===================================================================== eyes, teeth, throat, pod
def eye_skin():
    """The drawing's eye: a grey ball lit from the upper left, a dark iris with a paler ring. Looked at along +z."""
    y, x = np.mgrid[0:32, 0:32]
    u, v = (x - 15.5) / 15.5, (y - 15.5) / 15.5
    rng = np.random.default_rng(4)
    ball = np.array(hx('1b2b30 2e4347 4c6265 6d807d 8d9f95 adbdad cddac4'))
    val = 4.7 - 1.3 * u - 2.0 * v - 1.8 * (u * u + v * v) + rng.normal(0, 0.25, u.shape)
    ang = np.arctan2(v, u)
    img = ball[np.clip(np.round(val), 0, 6).astype(int)]
    rad = np.hypot(u, v)
    vein = (np.abs(np.sin(ang * 4.5 + 3 * rad + np.sin(rad * 14) * 0.4)) < 0.1) & (rad > 0.56)
    img[vein] = (74, 92, 86)
    iris = np.array(hx('0a1c22 112d38 2e5756 477268 1f4247 0a1c22'))
    k = np.clip((rad / 0.5 * 5.2 + 0.35 * np.sin(ang * 13)).astype(int), 0, 5)
    img = np.where((rad < 0.5)[..., None], iris[k], img)
    return Image.fromarray(img.astype(np.uint8))


def strip(cols):
    return Image.fromarray(np.array([hx(cols)], np.uint8))


def ball(B, mat, c, r, rot, jw, uv, segs=12, rings=8, squash=(1, 1, 1)):
    """A ball whose pole looks along rot's z."""
    c = np.asarray(c, float)
    U = lambda i, j: np.array((math.sin(math.pi * j / rings) * math.cos(math.tau * i / segs), math.sin(math.pi * j / rings) * math.sin(math.tau * i / segs),
                               math.cos(math.pi * j / rings)))
    for j in range(rings):
        for i in range(segs):
            q = [U(i, j), U(i, j + 1), U(i + 1, j + 1), U(i + 1, j)]
            w = [c + rot @ (p * r * squash) for p in q]
            t = [uv(p) for p in q]
            if j < rings - 1:
                B.tri(mat, w[0], w[1], w[2], t[0], t[1], t[2], jw, jw, jw, outward_from=c)
            if j > 0:
                B.tri(mat, w[0], w[2], w[3], t[0], t[2], t[3], jw, jw, jw, outward_from=c)


def spike_skin():
    """Round (ridges) by along: skin-dark at the foot, green, lime toward a pale point, with growth rings and streaks."""
    y, x = np.mgrid[0:48, 0:30]
    rng = np.random.default_rng(12)
    ramp = np.array(hx('16302f 1d4a20 2c6426 3f7a2c 5a9a35 7ec146 a8dd62 d6f0a0'))
    v = (y + 0.5) / 48
    val = 0.6 + 6.0 * v ** 0.8 + 1.0 * np.cos(math.tau * x / 6) + 0.25 * rng.normal(0, 1, x.shape)
    val += rng.normal(0, 0.45, 30)[None, :]                                                  # streaks down it
    for k in (0.1, 0.19, 0.27, 0.36, 0.46, 0.58):
        val -= 1.3 * np.clip(1 - np.abs(y - 48 * k - 0.9 * np.sin(math.tau * x / 10 + 9 * k)) / 0.9, 0, 1)
    return Image.fromarray(ramp[np.clip(np.round(val), 0, 7).astype(int)].astype(np.uint8))


def spikes(B, mat, jw):
    """Ridged thorns that hook back off the face, each out of its collar of skin."""
    n, sides = 7, 10
    for foot, d, ln, r in SPIKES:
        d = d / np.linalg.norm(d)
        back = np.array((0, 0.25, -1.0)) if d[2] > -0.6 else np.array((0, 1.0, 0.0))       # back, or up on the ones behind
        back = back - d * (back @ d)
        P, p = [], foot
        for i in range(n + 1):
            P.append(p)
            d = d + back * 0.95 * (i + 1) / n / n * 1.6; d /= np.linalg.norm(d)
            p = p + d * ln / n
        P = np.array(P)
        T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
        a = np.cross(T[0], (0.3, 0.2, 1.0))
        rows = []
        for i, (q, t) in enumerate(zip(P, T)):
            a = a - t * (a @ t); a /= np.linalg.norm(a)
            b, u = np.cross(t, a), i / n
            w = max(r * (1 - u) ** 0.85 * (1 + 0.16 * math.sin(9.5 * u)), 0.0008)
            rows.append([q + w * (1.0 if k % 2 == 0 else 0.76) * (math.cos(math.tau * k / sides + 0.5 * u) * a + math.sin(math.tau * k / sides + 0.5 * u) * b)
                         for k in range(sides)])
        for i in range(n):
            mid = (P[i] + P[i + 1]) / 2
            for k in range(sides):
                m, uv = (k + 1) % sides, lambda kk, ii: (kk / sides, min(max(ii / n, 0.01), 0.99))
                B.tri(mat, rows[i][k], rows[i][m], rows[i + 1][m], uv(k, i), uv(k + 1, i), uv(k + 1, i + 1), jw, jw, jw, outward_from=mid)
                B.tri(mat, rows[i][k], rows[i + 1][m], rows[i + 1][k], uv(k, i), uv(k + 1, i + 1), uv(k, i + 1), jw, jw, jw, outward_from=mid)


def lid(B, mat, c, r, rot, jw, segs=18, rows=6):
    """An upper lid half shut: a thick shell over the eye's upper half, from its edge across the front back to behind it.
    It turns about the eye's side-to-side axis."""
    def pt(i, j, k):                                   # i: side to side, j: front edge to back, k: 0 inside, 1 outside
        a, b = math.pi * i / segs, math.radians(165) * j / rows
        d = np.array((-math.cos(a), math.sin(a) * math.sin(b), math.sin(a) * math.cos(b)))
        return c + rot @ (d * r * (1.045 if k == 0 else 1.11 + 0.015 * (j == 0)))
    for i in range(segs):
        for j in range(rows):
            for k in (0, 1):
                q, u = [pt(i, j, k), pt(i + 1, j, k), pt(i + 1, j + 1, k), pt(i, j + 1, k)], ((0.375 if j == 0 else 0.625 if j < 3 else 0.375) if k else 0.125, 0.5)
                for t in ((0, 1, 2), (0, 2, 3)):
                    away = c if k else 2 * sum(q) / 4 - c
                    B.tri(mat, *[q[x] for x in t], u, u, u, jw, jw, jw, outward_from=away)
        q, u = [pt(i, 0, 0), pt(i + 1, 0, 0), pt(i + 1, 0, 1), pt(i, 0, 1)], (0.375, 0.5)
        for t in ((0, 1, 2), (0, 2, 3)):               # its edge
            B.tri(mat, *[q[x] for x in t], u, u, u, jw, jw, jw, outward_from=c + rot @ (0, r * 0.4, r * 0.9))


def eyes(B, jt):
    """The eyes with their pupils and lids. They get no outline: its black showed in every slit between them."""
    m_eye = Material('puffer_eye', eye_skin(), rough=0.35)
    m_pupil = Material('puffer_pupil', color=(0.5, 0.95, 0.4, 1.0), emissive=(0.55, 1.0, 0.38))
    m_lid = Material('puffer_lid', strip('16302f 4a645b 6d807d 8d9f8f'), rough=0.85)
    clip = lambda t: min(max(t, 0.01), 0.99)
    for i, (c, r, yaw) in enumerate(zip(EYES, EYE_R, EYE_YAW)):
        rot = roty(yaw)
        ball(B, m_eye, c, r, rot, {jt[f'Eye{i}']: 1.0}, lambda p: (clip(0.5 + 0.5 * p[0]), clip(0.5 - 0.5 * p[1])), 18, 11)
        ball(B, m_pupil, c + rot @ (0, 0, r * 0.95), r * 0.2, rot, {jt[f'Pupil{i}']: 1.0}, lambda p: (0.5, 0.5), 8, 5, squash=(1, 1.15, 0.35))
        lid(B, m_lid, c, r, rot, {jt[f'Lid{i}']: 1.0})


def parts(B, jt):
    """The spikes, the teeth, the glowing throat and the spore pod. `jt`: joint name -> number."""
    m_tooth = Material('puffer_tooth', strip('6a7048 989c68 c2c48e e2e2b8'), rough=0.6)
    m_maw = Material('puffer_maw', color=(0.2, 0.34, 0.16, 1.0), emissive=(0.38, 0.7, 0.26))
    m_pod = Material('puffer_pod', color=(0.35, 0.5, 0.25, 1.0), emissive=(0.5, 0.82, 0.32))
    spikes(B, Material('puffer_spike', spike_skin(), rough=0.7), {jt['Head']: 1.0})
    rng = np.random.default_rng(6)
    jm = {jt['Mouth']: 1.0}
    for i, (p, d) in enumerate(ring(MOUTH - MOUTH_AX * 0.012, MOUTH_AX, 0.088, 11)):
        ln = rng.uniform(0.04, 0.07)
        thorn(B, m_tooth, p, -d * 0.75 + MOUTH_AX * 0.45 + rng.normal(0, 0.12, 3), 0.014, ln, jm, curl=-MOUTH_AX * 0.5, n=3)
    back = MOUTH - MOUTH_AX * 0.15
    rim = [p for p, _ in ring(back, MOUTH_AX, 0.12, 12)]
    for k in range(12):
        B.tri(m_maw, rim[k], rim[(k + 1) % 12], back - MOUTH_AX * 0.05, (0.5, 0.5), (0.5, 0.5), (0.5, 0.5), jm, jm, jm, outward_from=back - MOUTH_AX)
    jp = {jt['Pod']: 1.0}
    ball(B, m_pod, C, POD_R, np.eye(3), jp, lambda p: (0.5, 0.5), 12, 7)
    for k in range(9):
        a, h = k * 2.4, 1 - 2 * (k + 0.5) / 9
        d = np.array((math.cos(a) * math.sqrt(1 - h * h), h, math.sin(a) * math.sqrt(1 - h * h)))
        ball(B, m_pod, C + d * POD_R * 0.86, 0.05, np.eye(3), jp, lambda p: (0.5, 0.5), 6, 4)


def tentacles(B, sps, chains, body_):
    claw = Material('puffer_claw', strip('1d4a20 3a7a2b 7ec146 a8dd62'), rough=0.6)
    for pale in (True, False):
        mats = {'skin': Material('puffer_tentacle_' + ('pale' if pale else 'dark'), tentacle_skin(pale), rough=0.85), 'claw': claw,
                'sucker': Material('puffer_sucker_' + ('pale' if pale else 'dark'),
                                   strip('26393c 5e7472 9daea1 c9d5c2' if pale else '0b222c 264c4f 4a7b70 7fa694'), rough=0.7)}
        for sp, chain in zip(sps, chains):
            if sp.outer != pale:
                tentacle(B, mats, sp, chain, body_)
