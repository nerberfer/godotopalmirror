"""What the Opalbuster's body and face share: its colours, bone and crystal materials, faceted crystals, teeth and tusks.
(The face itself was sculpted here until Dec 21 2026; it is `opalbuster_face` now.)

Colours: the drawing's plum ramp, graded darker, greyer and colder (`grade_rgb`: the threat pass, Drayton, Dec 21 2026:
"more cartoony than threatening"). Crystals are sharp, uneven, tapering prisms that lean (`prism`, `cluster`): they must not
"read more like a brain than like crystals".
"""
import math
import numpy as np
from scipy import ndimage
from glb_kit import Material, Mesh
from PIL import Image

TAU = math.tau
# ---- the threat grade: skin and paint greyed toward a cold violet, darker and with deeper shadows
GRADE = dict(desat=0.65, dark=0.72, gamma=1.15, tint=(0.85, 0.82, 1.0))


def grade_rgb(a):
    """The threat grade on an array of RGB colours (0..255, any shape ending in 3)."""
    a = np.asarray(a, np.float32)
    lum = a @ np.array([0.3, 0.59, 0.11], np.float32)
    g = a + (lum[..., None] * np.array(GRADE['tint'], np.float32) - a) * GRADE['desat']
    g = 255.0 * (np.clip(g / 255.0, 0, 1) ** GRADE['gamma']) * GRADE['dark']
    return np.clip(g, 0, 255)


PLUM = [tuple(int(c) for c in grade_rgb(p)) for p in
        [(23, 10, 18), (35, 16, 28), (49, 32, 45), (73, 40, 68), (88, 49, 83), (101, 59, 96), (124, 74, 115),
         (144, 87, 136), (165, 101, 155), (193, 119, 182)]]

# ---- crystals
TAPER, TIP_K = 0.6, 1.4                       # crystals narrow to this at the shoulder; points this much longer
CRYSTAL_TONES = [((0.78, 0.26, 0.52), (0.3, 0.04, 0.16)), ((0.62, 0.2, 0.5), (0.22, 0.03, 0.15)),
                 ((0.88, 0.42, 0.62), (0.38, 0.1, 0.22))]


def tile(cols, seed, size=64, grain=1.2, spread=2.2):
    """A small seamless noise texture quantised to the colours `cols`."""
    rng = np.random.default_rng(seed)
    n = sum(ndimage.gaussian_filter(rng.random((size, size)), s, mode='wrap') * w for s, w in ((grain * 0.6, 0.8), (grain * 1.6, 1.0), (3.0, 0.7)))
    n = (n - n.mean()) / (n.std() + 1e-6)
    v = np.clip(0.5 + n / (2 * spread), 0, 0.999)
    c = np.array(cols)
    return Image.fromarray(c[(v * len(c)).astype(int)].astype(np.uint8))


def materials():
    bone = Material('obh_bone', tile([(124, 92, 110), (143, 108, 124), (168, 144, 152), (196, 176, 180), (222, 206, 206)], 3,
                                     grain=1.0, spread=3.0), rough=0.6)
    crys_tip = Material('obh_crystal_tip', color=(0.98, 0.6, 0.82, 1.0), emissive=(0.5, 0.18, 0.38), rough=0.1)
    crys_dark = Material('obh_crystal_dk', color=(0.4, 0.09, 0.26, 1.0), emissive=(0.14, 0.02, 0.08), rough=0.2)
    tones = [Material('obh_crys_t%d' % i, color=c_ + (1.0,), emissive=e_, rough=0.15, metal=0.1)
             for i, (c_, e_) in enumerate(CRYSTAL_TONES)]
    return dict(crys_tones=tones, bone=bone, crys_tip=crys_tip, crys_dark=crys_dark)


def rotx(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])


def roty(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[c, 0, s_], [0, 1, 0], [-s_, 0, c]])


def rotz(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[c, -s_, 0], [s_, c, 0], [0, 0, 1]])


def prism(m, mats, base, axis, r, h, tip, rng, sides=6):
    """A sharp crystal: an uneven 5- or 6-sided prism from `base` along `axis`, `h` long, tapering (TAPER) to a point
    `tip` x TIP_K beyond that leans off its axis; the point's facets alternate a lighter material, two faces a darker
    one, so the facets read. (`sides` is ignored: each crystal picks its own.)"""
    axis = np.asarray(axis, float); axis /= np.linalg.norm(axis)
    u = np.cross(axis, [0.3, 0.1, 1.0]); u /= np.linalg.norm(u)
    v = np.cross(axis, u)
    sides = int(rng.integers(5, 7))
    off = rng.uniform(0, TAU)
    rr = [r * (1 + rng.uniform(-0.25, 0.25)) for _ in range(sides)]
    ang = [off + TAU * (i + rng.uniform(-0.2, 0.2)) / sides for i in range(sides)]
    base = np.asarray(base, float)
    ring = [base + rr[i] * (math.cos(ang[i]) * u + math.sin(ang[i]) * v) for i in range(sides)]
    top = [base + axis * h * (1 + rng.uniform(-0.15, 0.15)) + (q - base) * TAPER for q in ring]
    lean = rng.normal(0, 0.25 * r, 2)
    apex = base + axis * (h + tip * TIP_K) + lean[0] * u + lean[1] * v
    bot = base - axis * r * 0.8
    mid = base + axis * h * 0.5
    dark_i = int(rng.integers(sides)); dark_j = (dark_i + 2) % sides
    body = mats['crys_tones'][int(rng.integers(len(mats['crys_tones'])))]

    def tri(mat, a, b, c):
        if np.dot(np.cross(b - a, c - a), (a + b + c) / 3 - mid) < 0:
            b, c = c, b
        z = (0.0, 0.0)
        m.tri(mat, a, b, c, z, z, z)
    for i in range(sides):
        j = (i + 1) % sides
        side = mats['crys_dark'] if i in (dark_i, dark_j) else body
        tri(side, ring[i], ring[j], top[j])
        tri(side, ring[i], top[j], top[i])
        tri(mats['crys_tip'] if i % 2 == 0 else body, top[i], top[j], apex)
        tri(mats['crys_dark'], ring[j], ring[i], bot)


def cluster(m, mats, spots, seed, small=3):
    """spots: (base, direction, radius, length) per crystal; `small` little ones gather at each base."""
    rng = np.random.default_rng(seed)
    for base, d, r, L in spots:
        d = np.asarray(d, float); d /= np.linalg.norm(d)
        prism(m, mats, base, d, r, L * 0.72, L * 0.28, rng)
        for _ in range(small):
            d2 = d + rng.normal(0, 0.35, 3); d2 /= np.linalg.norm(d2)
            prism(m, mats, np.asarray(base) + rng.normal(0, r * 0.7, 3), d2, r * rng.uniform(0.35, 0.55),
                  L * rng.uniform(0.3, 0.5) * 0.72, L * 0.15, rng)


def _at(p, R=np.eye(3)):
    m = np.eye(4); m[:3, :3] = R; m[:3, 3] = p
    return m


def _basis_y(d):
    d = np.asarray(d, float); d /= np.linalg.norm(d)
    a = np.array([1.0, 0, 0]) if abs(d[0]) < 0.9 else np.array([0, 0, 1.0])
    x = np.cross(d, a); x /= np.linalg.norm(x)
    return np.stack([x, d, np.cross(x, d)], 1)


def _spike(mesh, mat, base, d, r, h, sides=5):
    mesh.lathe(mat, [(r, -0.01), (r * 0.8, h * 0.5), (r * 0.35, h * 0.9), (0.0, h)], sides,
               _at(np.asarray(base, float), _basis_y(d)), cap_bottom=True, cap_top=False)


def _horn(mesh, mat, base, d, r, h, curl=(0, 0, 0), n=6, sides=7):
    """A curved tusk: a tube of shrinking rings bending by `curl` along its length."""
    d = np.asarray(d, float); d /= np.linalg.norm(d)
    pts, p, dd = [], np.asarray(base, float), d.copy()
    for i in range(n + 1):
        pts.append(p.copy())
        dd = dd + np.asarray(curl) / n; dd /= np.linalg.norm(dd)
        p = p + dd * h / n
    mesh.tube(mat, pts, [r * (1 - i / n) ** 0.8 + 0.002 for i in range(n + 1)], sides=sides)
