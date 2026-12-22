"""The Scarab Swarmer's body: a sculpted head, shell and belly, legs with hooked claws, studded horns and wings that bend.

Drayton, Dec 21 2026, agreed to every fix on the list for the model before this, which was three balls with the drawing
(`art/scarab_concept.png`) projected on from the side: from the front, where you fight it, the face was smeared stripes. Kept
from it: the big pincer horns and the teal, orange and green. The drawing sets the proportions; the wings still wear it.

Built with `sculpt_kit` in model metres: +Z forward, x to the viewer's right as it faces you, y up, the origin on the floor
under it as drawn standing. Everything on its right (+x) is mirrored to its left.
"""
import math
import os

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

import sculpt_kit
from glb_kit import Material, Mesh
from opalbuster_head import rotx, roty, rotz
from sculpt_kit import Sculpt, finish, roughen, weights

HERE = os.path.dirname(os.path.abspath(__file__))
sculpt_kit.DOMAIN = ((-1.5, -0.3, -1.7), (1.5, 2.6, 2.0))
SCALE = 0.26                                          # its relief, against the Opalbuster's

BODY = np.array((0.0, 0.33, 0.0))                     # what everything hangs from
NECK = np.array((0.0, 0.345, 0.15))
HEAD_SIZE = 1.22                                      # the drawing's head, a little bigger: the face is what you fight
ABD = [np.array(p) for p in ((0.0, 0.345, -0.06), (0.0, 0.29, -0.17), (0.0, 0.225, -0.27))]


def hx(s):
    return [tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) for h in s.split()]


TEAL = hx('020a0e 05151c 092129 0e2f37 154148 1f565a 2f706d 4b9084 7ab5a2')
EMBER = hx('12040a 2a090e 4c1012 741c16 a2301a cc4a1e ec7026 ff9c38 ffcc6c')
BELLY = hx('0a040a 180812 290e1c 3c1426 531d30 6c2a3a 8a3c46 a85658 c67c74')
PLATE = hx('0a0e18 121a26 1b2736 283848 3a4a58 50606c 6c7c84 8e9a9c b0b8b4')      # not darker: its back went to a black lump in a dim room
PIT = hx('030b0f 061419 0a2028 0f2c36 163e47 1f5058 2e696b 45857f 65a297')
MAW = hx('050306 120609 260b10 3e1218 5a1b20 742a2a')
RAMPS = dict(skin=TEAL, plate=PLATE, ember=EMBER, belly=BELLY, pit=PIT, gum=MAW, horn=TEAL, rock=TEAL)


def H(x, y, z):
    """A point of the head, given at the drawing's size."""
    return NECK + (np.array((x, y, z), float) - NECK) * HEAD_SIZE


def bar(s, bone, pts, k):
    s.limb(bone, [(*p[:3], p[3]) for p in pts], k)


def scoop(s, c, r, rot=np.eye(3), k=0.008):
    c, r = np.asarray(c, float), np.asarray(r, float)
    m = r.max() + 2 * k
    sl, P = s.box(c - m, c + m)
    q = (P - c) @ rot
    a, b = np.linalg.norm(q / r, axis=-1), np.linalg.norm(q / (r * r), axis=-1)
    s.acc[sl] = -s._smax(-s.acc[sl], np.where(b > 1e-6, a * (1 - a) / np.maximum(b, 1e-6), r.min()), k)


# ===================================================================== the shell
HUMP, HUMP_R = np.array((0.0, 0.415, 0.035)), np.array((0.185, 0.135, 0.175))
PITS = []                                              # (centre, radius) of each pit in the shell
SPINES = []                                            # (foot, normal, length)


def thorax():
    s = Sculpt(0.0062, (-0.3, 0.16, -0.24), (0.3, 0.62, 0.3), ('Thorax',))
    b = 'Thorax'
    s.blob(b, HUMP, HUMP_R, rotx(8), 0.04)
    s.blob(b, (0, 0.47, -0.02), (0.13, 0.085, 0.13), k=0.05)                                # it humps up behind the head
    s.blob(b, (0, 0.30, 0.03), (0.125, 0.09, 0.14), k=0.04)                                 # the chest, where the legs join
    for sd in (-1, 1):
        s.blob(b, (sd * 0.13, 0.40, 0.10), (0.075, 0.09, 0.085), rotz(sd * 20), 0.025)       # shoulders of plate
        bar(s, b, [(sd * 0.05, 0.525, 0.10, 0.02), (sd * 0.125, 0.475, 0.14, 0.024), (sd * 0.165, 0.385, 0.15, 0.024),
                   (sd * 0.14, 0.295, 0.14, 0.018)], 0.014)                                  # the raised collar round the head
        bar(s, b, [(sd * 0.03, 0.555, 0.02, 0.012), (sd * 0.11, 0.525, -0.03, 0.016), (sd * 0.165, 0.45, -0.06, 0.016)], 0.014)
        s.carve([(sd * 0.06, 0.56, 0.055), (sd * 0.16, 0.5, 0.05), (sd * 0.2, 0.40, 0.03), (sd * 0.18, 0.31, 0.0)], 0.008, 0.006)
        for z in (0.11, 0.02, -0.07):                                                        # a socket for each leg
            s.blob(b, (sd * 0.1, 0.275, z), (0.042, 0.038, 0.04), k=0.018)
    bar(s, b, [(0, 0.535, 0.12, 0.014), (0, 0.565, 0.02, 0.018), (0, 0.53, -0.11, 0.016)], 0.02)
    return s


def pits_and_spines(s):
    rng = np.random.default_rng(8)
    PITS.clear(); SPINES.clear()

    def at(a, h):
        """The shell's surface: `a` degrees round from the top toward its left, `h` along it, back to front."""
        a = math.radians(a)
        d = np.array((math.sin(a), math.cos(a), 0.0))
        o = np.array((0, 0.40, h))
        return s.hit(o + d * 0.4, -d, 0.6)
    # spines: a crest and two rows a side, the tallest at the back of the hump, all swept back
    for row, n, ln in ((0, 11, 0.135), (20, 9, 0.11), (-20, 9, 0.11), (42, 8, 0.08), (-42, 8, 0.08), (66, 5, 0.05), (-66, 5, 0.05)):
        for i, z in enumerate(np.linspace(-0.115, 0.125, n)):
            p, m = at(row + rng.uniform(-3, 3), z + rng.uniform(-0.006, 0.006))
            if p is not None:
                SPINES.append((p, m, ln * (1.1 - 0.75 * i / n) * rng.uniform(0.75, 1.2)))
    feet = np.array([p for p, _, _ in SPINES])
    for tries in range(900):
        side = 1 if tries % 2 else -1
        p, n = at(side * rng.uniform(6, 100), rng.uniform(-0.13, 0.17))
        r = rng.choice((0.010, 0.013, 0.017, 0.021))
        if p is None or n[2] > 0.93 or np.linalg.norm(feet - p, axis=1).min() < r + 0.006 or any(np.linalg.norm(p - q) < (r + rr) * 1.25 for q, rr in PITS):
            continue
        PITS.append((p, r))
        s.blob('Thorax', p - n * r * 0.55, (r * 1.45,) * 3, k=0.008)
        scoop(s, p + n * r * 0.4, (r * 0.95,) * 3, k=0.004)
        if len(PITS) > 92:
            break
    for p, n, ln in SPINES:
        s.blob('Thorax', p - n * 0.004, (min(ln * 0.17, 0.014),) * 3, k=0.01)


def shell_zones(p, n):
    pits, rad = np.array([q for q, _ in PITS]), np.array([r for _, r in PITS])
    d, i = cKDTree(pits).query(p)
    wob = sculpt_kit._smooth_noise(p, 0.05, 9)
    back = (0.085 - p[:, 2]) * 5.0 + (p[:, 1] - 0.41) * 4.5 + 0.22 * wob                       # orange over the back, teal at the front
    under = p[:, 1] < 0.315 + 0.008 * wob
    return [('ember', (back > 0.12) & ~under), ('belly', under & (np.abs(p[:, 0]) < 0.062 + 0.022 * wob)), ('pit', d < rad[i] * 0.86)]


# ===================================================================== the belly
def abdomen():
    s = Sculpt(0.0062, (-0.23, 0.02, -0.46), (0.23, 0.5, 0.04), ('Abd0', 'Abd1', 'Abd2'))
    n = 8
    for i in range(n):                                  # fat rolls, one behind the other, drooping to the tail
        u = i / (n - 1)
        c = np.array((0, 0.35 - 0.05 * u - 0.15 * u * u, -0.045 - 0.35 * u + 0.05 * u * u))
        r = np.interp(u, (0, 0.22, 0.45, 0.75, 1), (0.112, 0.134, 0.124, 0.082, 0.036))
        s.blob('Abd' + str(min(int(u * 3), 2)), c, (r * 1.05, r * 0.98, 0.046), rotx(-22 - 22 * u), 0.010)
        if i < n - 1:                                   # a hard plate over the top of each
            s.blob('Abd' + str(min(int(u * 3), 2)), c + (0, r * 0.32, -0.012), (r * 0.94, r * 0.74, 0.034), rotx(-30 - 20 * u), 0.008)
    s.limb('Abd1', [(0, 0.345, -0.06, 0.085), (0, 0.29, -0.19, 0.1), (0, 0.19, -0.30, 0.035)], 0.02)
    return s


def belly_zones(p, n):
    mid = np.interp(-p[:, 2], (0.05, 0.36), (0.405, 0.23))
    wob = sculpt_kit._smooth_noise(p, 0.05, 9)
    return [('belly', np.ones(len(p), bool)), ('plate', p[:, 1] > mid + 0.012 * wob),
            ('ember', (np.abs(p[:, 1] - mid - 0.008) < 0.010 + 0.010 * wob) & (np.abs(p[:, 0]) > 0.05) & (wob > 0.2))]


TAIL = np.array((0.0, 0.185, -0.33))


def tail(outline, mats):
    """The ragged threads that hang from its tail end."""
    B, rng = Rigid('m', ABD[2], outline * 0.6), np.random.default_rng(12)
    for i in range(9):
        a = math.tau * i / 9
        c = TAIL + (0.034 * math.cos(a), -0.008 + 0.012 * math.sin(a), 0.025 * math.sin(a))
        thorn(B, mats['tail'], c, (0.35 * math.cos(a), -1, -0.45), 0.0095, rng.uniform(0.045, 0.1), (0, -0.4, 0.3 * math.sin(i * 2.0)), 4, 4)
    return B.mesh


# ===================================================================== the head
# clustered eyes: (where, size), its right side
EYES = [(H(0.050, 0.300, 0.334), 0.0245), (H(0.088, 0.302, 0.300), 0.0195), (H(0.076, 0.266, 0.318), 0.0145), (H(0.104, 0.332, 0.262), 0.0125)]
JAW = H(0.040, 0.250, 0.315)
FEELER = H(0.082, 0.248, 0.290)
HORN = H(0.074, 0.372, 0.235)
MOUTH = H(0, 0.232, 0.335)


def head():
    s = Sculpt(0.0048, H(-0.17, 0.17, 0.1), H(0.17, 0.46, 0.42), ('Head',))
    b, z = 'Head', HEAD_SIZE
    B = lambda pts, k: bar(s, b, [(*H(*p[:3]), p[3] * z) for p in pts], k)
    s.blob(b, H(0, 0.318, 0.225), np.array((0.106, 0.078, 0.092)) * z, k=0.02)
    s.blob(b, H(0, 0.352, 0.195), np.array((0.092, 0.055, 0.085)) * z, rotx(18), 0.02)          # the hood of the skull
    B([(0, 0.325, 0.10, 0.075), (0, 0.32, 0.19, 0.08)], 0.02)                                    # the neck, inside the collar
    B([(0, 0.285, 0.29, 0.046), (0, 0.268, 0.332, 0.036), (0, 0.254, 0.350, 0.027)], 0.014)       # the snout
    for sd in (-1, 1):
        # a heavy brow, down from the temple to the snout: the eyes look out from under it
        B([(sd * 0.115, 0.362, 0.245, 0.020), (sd * 0.090, 0.344, 0.300, 0.021), (sd * 0.050, 0.332, 0.338, 0.020), (sd * 0.014, 0.306, 0.355, 0.015)], 0.007)
        B([(sd * 0.030, 0.392, 0.225, 0.011), (sd * 0.034, 0.366, 0.300, 0.013), (sd * 0.016, 0.334, 0.345, 0.011)], 0.007)      # ridges down the skull
        B([(sd * 0.066, 0.362, 0.205, 0.034), (sd * 0.078, 0.375, 0.245, 0.030)], 0.012)          # the horn's root
        B([(sd * 0.110, 0.280, 0.225, 0.022), (sd * 0.092, 0.252, 0.285, 0.020), (sd * 0.052, 0.246, 0.330, 0.016)], 0.008)     # the cheek under the eyes
        for (c, r) in EYES:
            c = c * (sd, 1, 1)
            scoop(s, c + (0, 0, 0.006), (r * 1.08,) * 3, k=0.005)
        s.blob(b, H(sd * 0.036, 0.240, 0.348), (0.0155 * z,) * 3, k=0.004)                          # the red bulbs beside the mouth
        s.blob(b, H(sd * 0.022, 0.300, 0.366), (0.0085 * z,) * 3, k=0.004)
    for i in range(3):                                  # the snout is ribbed
        y = 0.292 - 0.017 * i
        s.carve([H(-0.034, y - 0.006, 0.33 + 0.009 * i), H(0, y, 0.372 + 0.003 * i), H(0.034, y - 0.006, 0.33 + 0.009 * i)], 0.004, 0.004)
    scoop(s, MOUTH + (0, 0, 0.012), np.array((0.030, 0.020, 0.034)) * z, k=0.006)
    return s


def head_zones(p, n):
    wob = sculpt_kit._smooth_noise(p, 0.04, 9)
    a = np.abs(p) * (1, 0, 0) + p * (0, 1, 1)
    near = np.min([np.linalg.norm(a - c, axis=1) - r for c, r in EYES], 0)
    bulbs = np.min([np.linalg.norm(a - H(*c), axis=1) for c in ((0.036, 0.240, 0.348),)], 0) < 0.021
    small = np.linalg.norm(a - H(0.022, 0.300, 0.366), axis=1) < 0.012
    low = H(0, 0.296, 0)[1] + 0.008 * wob
    return [('ember', (p[:, 1] < low) & (p[:, 2] > H(0, 0, 0.25)[2])), ('ember', (near < 0.013 + 0.004 * wob)), ('pit', near < 0.004), ('ember', bulbs | small)]


# ===================================================================== small parts
class Rigid:
    """The Builder's `tri` for a part that moves as one piece, in its own node's space."""
    def __init__(s, name, origin, outline, sd=1, smooth=True):
        s.mesh, s.o, s.sd = Mesh(name, outline, smooth), np.asarray(origin, float), sd

    def tri(s, mat, a, b, c, ua, ub, uc, *_, outward_from=None):
        a, b, c = (np.asarray(p, float) for p in (a, b, c))
        if outward_from is not None and np.dot(np.cross(b - a, c - a), (a + b + c) / 3 - np.asarray(outward_from, float)) < 0:
            b, c, ub, uc = c, b, uc, ub
        f = lambda p: (p - s.o) * (s.sd, 1, 1)
        if s.sd < 0:                                    # the mirrored one: turned inside out again
            b, c, ub, uc = c, b, uc, ub
        s.mesh.tri(mat, f(a), f(b), f(c), ua, ub, uc)


def smooth_path(pts, n):
    from scipy.interpolate import CubicSpline
    P = np.array(pts, float)
    t = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
    return CubicSpline(t, P)(np.linspace(0, t[-1], n)), t / t[-1]


def loft(B, mat, P, radii, v0, v1, sides=8, up=(0, 1, 0), oval=1.0):
    """A tube along the points P. Its texture runs round it from its top (u 0) and along it from v0 to v1."""
    P, n = np.asarray(P, float), len(P)
    T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
    rows = []
    a = np.asarray(up, float)
    for i in range(n):
        a = a - T[i] * (a @ T[i]); a /= np.linalg.norm(a)
        b = np.cross(T[i], a)
        rows.append([P[i] + radii[i] * (math.cos(math.tau * k / sides) * a * oval + math.sin(math.tau * k / sides) * b) for k in range(sides)])
    for i in range(n - 1):
        mid = (P[i] + P[i + 1]) / 2
        va, vb = v0 + (v1 - v0) * i / (n - 1), v0 + (v1 - v0) * (i + 1) / (n - 1)
        for k in range(sides):
            m, ua, ub = (k + 1) % sides, k / sides, (k + 1) / sides
            B.tri(mat, rows[i][k], rows[i][m], rows[i + 1][m], (ua, va), (ub, va), (ub, vb), outward_from=mid)
            B.tri(mat, rows[i][k], rows[i + 1][m], rows[i + 1][k], (ua, va), (ub, vb), (ua, vb), outward_from=mid)
    for i, v in ((0, v0), (n - 1, v1)):
        away = P[1] if i == 0 else P[-2]
        for k in range(sides):
            B.tri(mat, P[i], rows[i][k], rows[i][(k + 1) % sides], (0.5, v), (k / sides, v), ((k + 1) / sides, v), outward_from=away)


def thorn(B, mat, base, d, r, h, curl=(0, 0, 0), n=4, sides=5, v0=0.0, v1=1.0):
    d = np.asarray(d, float) / np.linalg.norm(d)
    P, p = [], np.asarray(base, float) - d * r * 0.5
    for i in range(n + 1):
        P.append(p.copy())
        p = p + d * h / n
        d = d + np.asarray(curl, float) / n; d /= np.linalg.norm(d)
    up = np.array((0.3, 1, 0.2)) if abs(d[1]) < 0.9 else np.array((1.0, 0, 0.2))
    loft(B, mat, P, [max(r * (1 - i / n) ** 0.8, 0.0006) for i in range(n + 1)], v0 + 0.02, v1 - 0.02, sides, up)


def bead(B, mat, c, r, uv=(0.5, 0.5), segs=9, rings=6, squash=(1, 1, 1)):
    c = np.asarray(c, float)
    U = lambda i, j: c + r * np.array(squash) * (math.sin(math.pi * j / rings) * math.cos(math.tau * i / segs), math.cos(math.pi * j / rings), math.sin(math.pi * j / rings) * math.sin(math.tau * i / segs))
    for j in range(rings):
        for i in range(segs):
            q = [U(i, j), U(i, j + 1), U(i + 1, j + 1), U(i + 1, j)]
            if j < rings - 1:
                B.tri(mat, q[0], q[1], q[2], uv, uv, uv, outward_from=c)
            if j > 0:
                B.tri(mat, q[0], q[2], q[3], uv, uv, uv, outward_from=c)


def _grain(h, w, seed, a, b):
    n = ndimage.gaussian_filter(np.random.default_rng(seed).random((h, w)), (a, b), mode='wrap')
    return (n - n.mean()) / n.std()


def _pick(ramp, val):
    return np.array(ramp)[np.clip(np.round(val), 0, len(ramp) - 1).astype(int)]


def leg_skin():
    """Round (0 = the top) by along: hip to knee, knee to ankle, ankle to claw. Teal plate lit from above, ember at the joints."""
    h, w = 144, 24
    y, x = np.mgrid[0:h, 0:w]
    v = (y + 0.5) / h
    val = 3.4 + 2.2 * np.cos(math.tau * (x + 0.5) / w) + 0.6 * _grain(h, w, 1, 4, 1.2) + 0.25 * _grain(h, w, 2, 0.5, 0.5)
    img = _pick(TEAL, val)
    warm = np.max([np.exp(-((v - c) / d) ** 2) * k for c, d, k in ((0.30, 0.05, 1.15), (0.02, 0.05, 0.9), (0.655, 0.03, 0.9), (0.98, 0.06, 1.0))], 0) + 0.12 * _grain(h, w, 3, 2.5, 1.5)
    img = np.where((warm > 0.62)[..., None], _pick(EMBER, val - 0.4), img)
    for c in (0.7, 0.745, 0.79, 0.835, 0.88):                                                     # the foot's rings
        img = np.where((np.abs(v - c) < 0.005)[..., None], np.array(TEAL[0]), img)
    return Image.fromarray(img.astype(np.uint8))


def horn_skin():
    """Teal at the root to a burning red tip, darker underneath, with growth rings."""
    h, w = 112, 24
    y, x = np.mgrid[0:h, 0:w]
    v = (y + 0.5) / h
    val = 3.9 + 2.3 * np.cos(math.tau * (x + 0.5) / w) + 0.5 * _grain(h, w, 4, 5, 1.0) + 0.25 * _grain(h, w, 5, 0.5, 0.5)
    for c in np.cumsum(np.linspace(0.05, 0.085, 11)):
        val -= 1.5 * np.clip(1 - np.abs(v - c - 0.006 * np.sin(math.tau * x / w * 2 + 40 * c)) / 0.009, 0, 1)
    under = 0.5 - 0.5 * np.cos(math.tau * (x + 0.5) / w)
    red = v + 0.32 * under + 0.05 * _grain(h, w, 6, 2, 1.5)
    return Image.fromarray(np.where((red > 0.68)[..., None], _pick(EMBER, val + 0.2), _pick(TEAL, val)).astype(np.uint8))


def spine_skin(ramp):
    h, w = 24, 12
    y, x = np.mgrid[0:h, 0:w]
    return Image.fromarray(_pick(ramp, 1.2 + 4.2 * (y / h) + 1.2 * np.cos(math.tau * x / 6) + 0.3 * _grain(h, w, 7, 1, 1)).astype(np.uint8))


# ===================================================================== legs, horns, jaws, feelers
# hip, knee, ankle, toe on its right side: arched up out of the body, then down, as a beetle stands
LEGS = {'LegFront': ((0.095, 0.275, 0.11), (0.235, 0.315, 0.215), (0.285, 0.085, 0.33), (0.30, 0.022, 0.445)),
        'LegMid': ((0.10, 0.270, 0.02), (0.275, 0.310, 0.005), (0.355, 0.070, 0.00), (0.44, 0.020, 0.045)),
        'LegBack': ((0.095, 0.270, -0.07), (0.250, 0.305, -0.18), (0.310, 0.075, -0.34), (0.335, 0.020, -0.455))}


def leg_part(nm, seg, outline, sd, mats):
    """One piece of a leg (0 thigh, 1 shin, 2 foot with its claws)."""
    J = [np.array(p) for p in LEGS[nm]]
    a, b = J[seg], J[seg + 1]
    B = Rigid('m', a, outline, sd)
    out = np.array((J[1][0] - J[0][0], 0, J[1][2] - J[0][2])); out /= np.linalg.norm(out)
    d = (b - a) / np.linalg.norm(b - a)
    bow = np.cross(np.cross(d, out if seg else (0, 1, 0)), d)
    bow /= np.linalg.norm(bow)
    if seg == 0:                                        # a heavy thigh, ridged along the top
        P = [a + (b - a) * u + bow * 0.022 * math.sin(math.pi * u) for u in np.linspace(0, 1, 9)]
        loft(B, mats['leg'], P, [0.021, 0.027, 0.032, 0.034, 0.032, 0.027, 0.023, 0.024, 0.017], 0.0, 0.33, 8, oval=1.2)
        for u in (0.45, 0.68):
            thorn(B, mats['spine'], P[int(u * 8)] + (0, 0.026, 0), (0, 1, 0) + out * 0.7, 0.008, 0.03, out * 0.6, 3)
    elif seg == 1:                                      # a thin shin, flaring into a spurred ankle
        P = [a + (b - a) * u + bow * 0.018 * math.sin(math.pi * u) for u in np.linspace(0, 1, 9)]
        loft(B, mats['leg'], P, [0.022, 0.021, 0.018, 0.0155, 0.014, 0.0135, 0.015, 0.0205, 0.013], 0.33, 0.67, 8, bow)
        for u, ln in ((3, 0.024), (5, 0.03)):
            thorn(B, mats['spine'], P[u] + out * 0.011, out + d * 0.7, 0.006, ln, d * 0.5, 3)
        for k in (-1, 1):
            thorn(B, mats['spine'], P[7], d + 0.7 * k * np.cross(d, bow) + bow * 0.3, 0.008, 0.042, d * 0.5, 3)
    else:                                               # a beaded foot and a big hooked claw
        P = [a + (b - a) * u + np.array((0, 0.012, 0)) * math.sin(math.pi * u) for u in np.linspace(0, 1, 13)]
        loft(B, mats['leg'], P, [0.012 if i % 3 else 0.0085 for i in range(12)] + [0.0165], 0.67, 0.93, 7)
        flat = d * (1, 0, 1); flat /= np.linalg.norm(flat)
        side = np.cross(flat, (0, 1, 0))
        bead(B, mats['leg'], b, 0.0185, (0.05, 0.96), 8, 5, (1, 0.9, 1))
        for k, ln in ((1, 0.088), (-1, 0.07)):
            thorn(B, mats['claw'], b + side * k * 0.007, flat + (0, 0.75, 0) + side * 0.35 * k, 0.0115, ln, (0, -3.4, 0), 7, 6)
    return B.mesh


HORN_PATH = [(0.0, 0.0, 0.0), (0.045, 0.028, 0.055), (0.105, 0.038, 0.13), (0.142, 0.006, 0.215), (0.140, -0.065, 0.285), (0.105, -0.150, 0.318), (0.062, -0.215, 0.315)]


def horn(outline, sd, mats):
    P, _ = smooth_path(np.array(HORN_PATH) + HORN, 22)
    B = Rigid('m', HORN, outline, sd)
    u = np.linspace(0, 1, 22)
    r = np.interp(u, (0, 0.06, 0.2, 0.5, 0.8, 1), (0.036, 0.041, 0.034, 0.028, 0.017, 0.0015)) * (1 + 0.035 * np.sin(u * 60))
    loft(B, mats['horn'], P, r, 0, 1, 9)
    T = np.gradient(P, axis=0); T /= np.linalg.norm(T, axis=1, keepdims=True)
    for i, size in ((4, 1.0), (7, 1.15), (10, 1.0), (13, 0.85), (16, 0.65)):                       # studs that glow along the inside
        inn = np.array((-0.75, -0.85, -0.35)); inn -= T[i] * (inn @ T[i]); inn /= np.linalg.norm(inn)
        thorn(B, mats['stud'], P[i] + inn * r[i] * 0.72, inn, 0.017 * size, 0.03 * size, n=2, sides=6)
    for i in (2, 5, 8):
        o = np.array((0.3, 1, 0)); o -= T[i] * (o @ T[i]); o /= np.linalg.norm(o)
        thorn(B, mats['spine'], P[i] + o * r[i] * 0.85, o - T[i] * 0.4, 0.008, 0.026, -T[i] * 0.7, 3)
    return B.mesh


def jaw(outline, sd, mats):
    """One of the two fangs that work side to side under its snout, with a shorter one behind it."""
    B = Rigid('m', JAW, outline, sd)
    bead(B, mats['jaw'], JAW, 0.021, (0.1, 0.2), 8, 6, (1, 1, 1.1))
    thorn(B, mats['fang'], JAW + (0.004, -0.008, 0.012), (0.22, -1, 0.42), 0.0155, 0.098, (-0.85, -0.1, -0.35), 7, 7)
    thorn(B, mats['fang'], JAW + (0.012, -0.008, -0.012), (0.45, -1, 0.05), 0.011, 0.06, (-0.8, 0, 0), 5, 6)
    return B.mesh


FEELER_KNEE = FEELER + (0.075, 0.035, 0.085)


def feeler(seg, outline, sd, mats):
    a = FEELER if seg == 0 else FEELER_KNEE
    B = Rigid('m', a, outline * 0.6, sd)
    if seg == 0:
        P, _ = smooth_path([a, a + (0.04, 0.03, 0.035), FEELER_KNEE], 6)
        loft(B, mats['leg'], P, [0.009, 0.007, 0.006, 0.006, 0.006, 0.0075], 0.35, 0.6, 5)
    else:
        P, _ = smooth_path([a, a + (0.028, -0.01, 0.035), a + (0.036, -0.055, 0.055)], 6)
        loft(B, mats['leg'], P, [0.0065, 0.0055, 0.0055, 0.006, 0.0125, 0.007], 0.7, 0.99, 6)
    return B.mesh


def teeth(B, mats):
    rng = np.random.default_rng(4)
    for i, x in enumerate((-0.022, -0.011, 0.001, 0.012, 0.023)):
        thorn(B, mats['fang'], H(x, 0.243, 0.366 - 9 * x * x), (x * 4, -1, 0.15), 0.0062, rng.uniform(0.022, 0.04), (0, 0, -0.5), 3, 5)


def eyes(outline, mats):
    B = Rigid('m', NECK, 0.0)
    for sd in (-1, 1):
        for c, r in EYES:
            bead(B, mats['eye'], c * (sd, 1, 1), r, (0.375, 0.5), 11, 8)
            f = np.array((sd * c[0] * 1.2, 0.02, 0.24)); f /= np.linalg.norm(f)                       # a hot middle, looking ahead
            bead(B, mats['eye_hot'], c * (sd, 1, 1) + f * r * 0.68, r * 0.46, (0.5, 0.5), 8, 6)
    return B.mesh


# ===================================================================== wings
WING_JOINTS = 5
SPAN = np.array((0.0, 0.2, 0.42, 0.63, 0.82))          # where a wing's joints sit, root to tip
# the drawing's wings: their front and back edges, root to tip, in its pixels
WINGS = {
    'WingLower': dict(front=[(778, 232), (776, 190), (640, 186), (500, 200), (380, 242), (262, 322), (160, 420), (70, 552)],
                      back=[(778, 238), (742, 302), (642, 335), (545, 398), (470, 432), (340, 470), (200, 520), (70, 552)], hinge=(0.085, 0.485, -0.035), size=1.12, ragged=0.13),
    'WingUpper': dict(front=[(742, 168), (728, 122), (600, 104), (470, 100), (330, 120), (200, 160), (100, 224)],
                      back=[(742, 176), (715, 203), (600, 190), (430, 196), (300, 210), (200, 214), (100, 224)], hinge=(0.065, 0.515, 0.03), size=1.0, ragged=0.05)}
WING_BOX, WING_DOWN = (56, 84, 796, 564), 4


def wing_skin():
    """The drawing's own wings, the paper round them filled in with their nearest colours."""
    im = Image.open(os.path.join(HERE, 'art', 'scarab_concept.png')).convert('RGB').crop(WING_BOX)
    a = np.asarray(im).astype(int)
    paper = (a.min(-1) > 150) & (a.max(-1) - a.min(-1) < 60)
    paper = ndimage.binary_dilation(paper, iterations=4)
    i = ndimage.distance_transform_edt(paper, return_distances=False, return_indices=True)
    im = Image.fromarray(a[i[0], i[1]].astype(np.uint8)).resize((im.width // WING_DOWN, im.height // WING_DOWN), Image.BOX)
    return im.quantize(40, dither=Image.Dither.NONE).convert('RGB')


def wing(B, mat, nm, joints, sd):
    """A wing lying flat and straight out to its side (+x), the front edge forward, arched like a leaf, on a chain of joints."""
    w = WINGS[nm]
    F, G = np.array(w['front'], float), np.array(w['back'], float)
    root, tip = (F[0] + G[0]) / 2, F[-1]
    ax = (tip - root) / np.linalg.norm(tip - root)
    pr = np.array((-ax[1], ax[0]))
    if pr[1] > 0:
        pr = -pr                                        # toward the front edge (up in the drawing)
    ln = np.linalg.norm(tip - root)
    edge = lambda E, u: np.array([np.interp(u, np.maximum.accumulate((E - root) @ ax / ln), E[:, k]) for k in (0, 1)])
    n, m = 18, 5
    hinge, k = np.array(w['hinge']), w['size'] / 1150.0
    us = np.linspace(0, 1, n + 1)
    pts, uvs = {}, {}
    for i, u in enumerate(us):
        f, g = edge(F, u), edge(G, u)
        if i % 2 and u > 0.2:
            g = f + (g - f) * (1 - w['ragged'])         # the torn back edge
        for j in range(m + 1):
            v = j / m
            q = f + (g - f) * v
            r = q - root
            y = 0.05 * math.sin(math.pi * min(u * 1.1, 1)) + 0.10 * abs(f - g) @ np.ones(2) * k * math.sin(math.pi * v ** 0.7) - 0.02 * v + (0.004 if i % 2 else 0)
            pts[i, j] = hinge + (r @ ax * k, y, r @ pr * k)
            uvs[i, j] = ((q[0] - WING_BOX[0]) / (WING_BOX[2] - WING_BOX[0]), (q[1] - WING_BOX[1]) / (WING_BOX[3] - WING_BOX[1]))

    def share(u):
        x = np.interp(u, np.r_[SPAN, 1.0], np.arange(WING_JOINTS + 1))
        a = min(int(x), WING_JOINTS - 1)
        t = min(x - a, 1.0)
        out = {}
        for i, s in ((a - 1, 0.5 * (1 - t) ** 2), (a, 0.75 - (t - 0.5) ** 2), (a + 1, 0.5 * t * t)):
            i = joints[min(max(i, 0), WING_JOINTS - 1)]
            out[i] = out.get(i, 0) + s
        return out
    W = [share(u) for u in us]
    mir = np.array((sd, 1, 1))
    for i in range(n):
        for j in range(m):
            for lay in (0.0016, -0.0016):              # a face above and one below
                q = [(i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1)]
                p = [(pts[c] + (0, lay, 0)) * mir for c in q]
                mid = sum(p) / 4 - np.array((0, lay * 100, 0))
                for t in ((0, 1, 2), (0, 2, 3)):
                    B.tri(mat, *[p[c] for c in t], *[uvs[q[c]] for c in t], *[W[q[c][0]] for c in t], outward_from=mid)
        # the veined front edge, a thin rib
    for i in range(n - 1):
        a, b = pts[i, 0] * mir, pts[i + 1, 0] * mir
        r0, r1 = 0.0095 * (1 - us[i]) + 0.0015, 0.0095 * (1 - us[i + 1]) + 0.0015
        t = (b - a) / np.linalg.norm(b - a)
        e1 = np.cross(t, (0, 1, 0)); e1 /= np.linalg.norm(e1); e2 = np.cross(t, e1)
        ring = lambda c, r: [c + r * (math.cos(math.tau * z / 5) * e1 + math.sin(math.tau * z / 5) * e2) for z in range(5)]
        A, C = ring(a, r0), ring(b, r1)
        for z in range(5):
            y = (z + 1) % 5
            B.tri(mat, A[z], A[y], C[y], uvs[i, 0], uvs[i, 0], uvs[i + 1, 0], W[i], W[i], W[i + 1], outward_from=(a + b) / 2)
            B.tri(mat, A[z], C[y], C[z], uvs[i, 0], uvs[i + 1, 0], uvs[i + 1, 0], W[i], W[i + 1], W[i + 1], outward_from=(a + b) / 2)


# ===================================================================== put together
def materials():
    glow = lambda n, c, e: Material(n, color=(*c, 1.0), emissive=e, rough=0.4)
    return {'leg': Material('scarab_leg', leg_skin(), rough=0.7), 'horn': Material('scarab_horn', horn_skin(), rough=0.6),
            'spine': Material('scarab_spine', spine_skin(hx('030d12 08202a 0d2f38 1b5156 266765 358078 7cb8a6')), rough=0.7),
            'claw': Material('scarab_claw', spine_skin(hx('0c0508 1c070c 380d10 5c1615 86251a b23a1e d85624')), rough=0.6),
            'fang': Material('scarab_fang', spine_skin(hx('2c1220 5e3a3a 8c6a58 b89a78 d8c49c ece0c0 f6f0dc')), rough=0.5),
            'tail': Material('scarab_tail', spine_skin(BELLY[1:7]), rough=0.9), 'jaw': Material('scarab_jaw', spine_skin(EMBER[1:8]), rough=0.7), 'wing': Material('scarab_wing', wing_skin(), rough=0.8),
            'stud': glow('scarab_stud', (1.0, 0.5, 0.12), (0.9, 0.36, 0.06)), 'eye': glow('scarab_eye', (0.8, 0.2, 0.03), (0.75, 0.15, 0.015)),
            'eye_hot': glow('scarab_eye_hot', (1.0, 0.62, 0.15), (1.0, 0.5, 0.1))}


def at(mesh, o):
    for g in mesh.groups.values():
        g[0] = [p - o for p in g[0]]
    return mesh


def shell_mesh(outline, mats):
    s = thorax()
    pits_and_spines(s)
    roughen(s, (), SCALE, 0.7)
    m, _, _ = finish(s, 'Carapace', 9000, 190, outline, ramps=RAMPS, scale=SCALE, low=False, lift=0.55, zones=shell_zones)
    B = Rigid('m', (0, 0, 0), outline)
    B.mesh = m
    for p, n, ln in SPINES:
        thorn(B, mats['spine'], p, n + (0, 0, -0.35), min(ln * 0.13, 0.0125), ln, (0, 0, -0.9), 5, 6)
    return at(m, BODY)


def head_mesh(outline, mats):
    s = head()
    before = s.acc.copy()
    roughen(s, (), SCALE * 0.8, 0.5)
    s.acc = np.where(before > 0.03, before, s.acc)
    m, _, _ = finish(s, 'Head', 9000, 250, outline, ramps=RAMPS, scale=SCALE * 0.8, low=False, lift=0.6, zones=head_zones,
                     dark=lambda p: np.clip(1.5 * (1 - np.linalg.norm((p - MOUTH - (0, 0, 0.004)) / (0.036, 0.024, 0.036), axis=1)), 0, 1))
    B = Rigid('m', (0, 0, 0), outline)
    B.mesh = m
    teeth(B, mats)
    return at(m, NECK)


def belly_mesh(outline, order):
    s = abdomen()
    folds = [((0, 0.24, -0.17), (0, -0.35, -1), 0.6, 0.085)]
    roughen(s, folds, SCALE, 0.6)
    m, v, f = finish(s, 'Belly', 6000, 170, outline, ramps=RAMPS, scale=SCALE, low=False, lift=0.5, zones=belly_zones, folds=folds)
    j, w, _ = weights(s, v, f, order, soft=0.02)
    j, w = np.pad(j, ((0, 0), (0, 1))), np.pad(w, ((0, 0), (0, 1)))                           # three joints, a glTF vertex has four
    near = cKDTree(v)

    def binder(pos):
        i = near.query(pos)[1]
        return j[i], w[i]
    m.binder = binder
    return m
