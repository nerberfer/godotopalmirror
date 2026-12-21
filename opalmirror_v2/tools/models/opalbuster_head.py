"""The Opalbuster's sculpted head and jaw, and its crystals (Drayton, Dec 21 2026, picked "B" of the mockups in
/mnt/project-files/opalbuster-3d/v11_head_crystal_options.png).

The drawing's head, inflated and painted, read badly up close ("the head just splits open as a jaw", "rudimentary"),
and its crown of crystals and the hump's read "more like a brain than like crystals". So the head is sculpted instead:
signed-distance parts (blobs, capsules, rounded boxes) smooth-unioned and skinned with marching cubes, like
geodeback_rig.face_volume. A heavy brow over dark sockets with glowing eyes, a boxy muzzle, fangs; the lower jaw is its
own mesh with tusks, so an open mouth shows teeth and a throat. Skin is shaded in three bands of the drawing's plum
ramp by curvature (creases dark, ridges lit). Crystals are faceted prisms (`cluster`): horns at the brow corners and a
mane behind the head, and a cluster on the hump (`BACK`).

Threat pass (Drayton, Dec 21 2026: "more cartoony than threatening"; he approved
/mnt/project-files/opalbuster-3d/v12_threat_look.png): the skin is graded darker and greyer (`grade_rgb`, also used by
opalbuster_rig on the body's paint), the eyes are smaller pinpoints, the crystals are sharp, uneven, tapering points
that lean (`prism`), the right brow horn is snapped off and the right tusk is broken short (`TUSK_SHORT`).

Coordinates are the Head node's own: metres, x to the model's left, y up, z forward, origin at the head pivot.
"""
import math
import numpy as np
from scipy import ndimage
from skimage import measure
from glb_kit import Material, Mesh
from PIL import Image

TAU = math.tau
DENS = 80.0                      # texels a metre on the head
# ---- the threat grade: skin and paint greyed toward a cold violet, darker and with deeper shadows
GRADE = dict(desat=0.65, dark=0.72, gamma=1.15, tint=(0.85, 0.82, 1.0))
CRYSTAL_GRADE = ((0.55, 0.35, 0.6), 0.7)      # painted crystal pixels on the body: luma x this tint x this (dimmer)


def grade_rgb(a):
    """The threat grade on an array of RGB colours (0..255, any shape ending in 3)."""
    a = np.asarray(a, np.float32)
    lum = a @ np.array([0.3, 0.59, 0.11], np.float32)
    g = a + (lum[..., None] * np.array(GRADE['tint'], np.float32) - a) * GRADE['desat']
    g = 255.0 * (np.clip(g / 255.0, 0, 1) ** GRADE['gamma']) * GRADE['dark']
    return np.clip(g, 0, 255)


def grade_crystal(a):
    """Painted crystal pixels: dimmed and pushed violet, so the sharp 3D crystals are the bright ones."""
    a = np.asarray(a, np.float32)
    lum = a @ np.array([0.3, 0.59, 0.11], np.float32)
    return np.clip(lum[..., None] * np.array(CRYSTAL_GRADE[0], np.float32) * CRYSTAL_GRADE[1], 0, 255)


PLUM = [tuple(int(c) for c in grade_rgb(p)) for p in
        [(23, 10, 18), (35, 16, 28), (49, 32, 45), (73, 40, 68), (88, 49, 83), (101, 59, 96), (124, 74, 115),
         (144, 87, 136), (165, 101, 155), (193, 119, 182)]]
SKIN_BANDS = ((0, 3), (3, 7), (6, 10))        # slices of PLUM: crease, middle, ridge
SKIN_SPREAD = 6.0                             # noise contrast inside a band (higher = calmer)
CREASE = (0.003, -0.003)                      # curvature above the first is a crease, below the second a ridge
CURV_BLUR = 1.6
VOX = 0.01                                    # metres a voxel
K = 0.05                                      # smooth-union radius

# ---- head shape
CROWN_Y = 0.15
SKULL_R = (0.23, 0.2, 0.32)
TEMPLE_X, TEMPLE_R = 0.17, (0.07, 0.08, 0.11)
JOWL_X, JOWL_R = 0.16, (0.085, 0.09, 0.12)
BROW = dict(dx=0.11, y=0.085, z=0.46, half=(0.115, 0.035, 0.07), round=0.025, tilt=-14, yaw=20, roll=17,
            mid=(0.06, 0.055, 0.055))
MUZZLE = dict(c=(0, -0.07, 0.39), half=(0.16, 0.075, 0.13), round=0.05, tilt=8)
ADDS = [('bag', (-0.1, 0.005, 0.475), (0.045, 0.02, 0.03)), ('bag', (0.1, 0.005, 0.475), (0.045, 0.02, 0.03)),
        ('masseter', (-0.215, -0.13, 0.3), (0.06, 0.09, 0.08)), ('masseter', (0.215, -0.13, 0.3), (0.06, 0.09, 0.08)),
        ('cheekbone', (-0.18, 0.02, 0.4), (0.07, 0.04, 0.08)), ('cheekbone', (0.18, 0.02, 0.4), (0.07, 0.04, 0.08))]
FURROWS = [((-0.012, 0.2, 0.5), (-0.008, 0.12, 0.53), 0.008), ((0.012, 0.2, 0.5), (0.008, 0.12, 0.53), 0.008),
           ((-0.06, 0.03, 0.52), (-0.13, -0.08, 0.49), 0.009), ((0.06, 0.03, 0.52), (0.13, -0.08, 0.49), 0.009),
           ((-0.03, 0.06, 0.55), (0.03, 0.06, 0.55), 0.006), ((-0.04, 0.075, 0.535), (0.04, 0.075, 0.535), 0.006),
           ((-0.035, 0.105, 0.525), (0.035, 0.105, 0.525), 0.005),
           ((-0.15, -0.06, 0.47), (-0.2, -0.13, 0.42), 0.008), ((0.15, -0.06, 0.47), (0.2, -0.13, 0.42), 0.008)]
# ---- eyes and mouth
EYE_DX, EYE_Y, EYE_TILT = 0.105, 0.02, 22
SOCKET, SOCKET_OFF = (0.068, 0.042, 0.09), (0, -0.012, 0.0)
SOCKET_PAINT = (0.1, 0.07, 0.12)              # the darkest skin round each eye, so it glows out of shadow
EYE_R = (0.022, 0.01, 0.016)               # small pinpoints deep in the sockets
EYE_COL, EYE_GLOW = (0.85, 0.12, 0.42, 1.0), (1.0, 0.1, 0.5)
MOUTH_W, MOUTH_H = 0.19, 0.06
MOUTH_CORNERS = [((-0.17, -0.17, 0.42), (0.035, 0.03, 0.08)), ((0.17, -0.17, 0.42), (0.035, 0.03, 0.08))]
TEETH_N, TEETH_W, TEETH_LEN = 6, 0.11, (0.05, 0.075)
# ---- jaw
JAW_W, UNDERBITE = 1.15, 0.06
LTEETH_N, LTEETH_LEN = 6, (0.035, 0.05)
TUSK, TUSK_R, TUSK_OUT, TUSK_CURL = 0.2, 0.036, 0.35, 0.25
TUSK_SHORT = 0.65                             # the right tusk (model -x) is broken off this short
# ---- crystals: (base, direction, radius, length), small ones gather at each base
CROWN = [((0.13, 0.38, 0.0), (0.45, 1, -0.45), 0.06, 0.32), ((-0.13, 0.38, 0.0), (-0.45, 1, -0.45), 0.06, 0.34),
         ((0.07, 0.3, -0.16), (0.2, 0.8, -0.9), 0.06, 0.36), ((-0.08, 0.3, -0.16), (-0.25, 0.8, -0.9), 0.065, 0.42),
         ((0.21, 0.24, -0.06), (0.9, 0.7, -0.4), 0.045, 0.22), ((-0.21, 0.24, -0.06), (-0.9, 0.7, -0.4), 0.045, 0.24),
         ((0.0, 0.4, 0.06), (0, 1, -0.6), 0.06, 0.3), ((0.07, 0.4, 0.2), (0.45, 1, 0.1), 0.04, 0.18),
         ((-0.09, 0.38, 0.22), (-0.5, 1, 0.1), 0.04, 0.16),
         ((0.24, 0.17, 0.33), (1, 0.6, 0.2), 0.03, 0.12), ((-0.24, 0.17, 0.33), (-1, 0.6, 0.2), 0.035, 0.05)]  # brow horns,
# the right one snapped off to a stub
BACK = [((0.0, 0.0, 0.0), (0, 1, -0.3), 0.09, 0.5), ((-0.25, -0.05, -0.1), (-0.3, 1, -0.5), 0.07, 0.38),
        ((0.22, -0.1, -0.05), (0.4, 1, -0.4), 0.06, 0.3), ((-0.1, -0.15, -0.3), (-0.1, 0.8, -1), 0.07, 0.36)]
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
    dark = Material('obh_mouth', tile([(12, 5, 9), (23, 10, 18), (40, 14, 30), (60, 18, 42)], 4, spread=3.0), rough=0.9)
    eye = Material('obh_eye', color=EYE_COL, emissive=EYE_GLOW, rough=0.3)
    crys_tip = Material('obh_crystal_tip', color=(0.98, 0.6, 0.82, 1.0), emissive=(0.5, 0.18, 0.38), rough=0.1)
    crys_dark = Material('obh_crystal_dk', color=(0.4, 0.09, 0.26, 1.0), emissive=(0.14, 0.02, 0.08), rough=0.2)
    tones = [Material('obh_crys_t%d' % i, color=c_ + (1.0,), emissive=e_, rough=0.15, metal=0.1)
             for i, (c_, e_) in enumerate(CRYSTAL_TONES)]
    skins = [Material('obh_skin%d' % i, tile(PLUM[a:b], 10 + i, grain=0.8, spread=SKIN_SPREAD), rough=0.9)
             for i, (a, b) in enumerate(SKIN_BANDS)]
    return dict(crys_tones=tones, bone=bone, dark=dark, eye=eye, crys_tip=crys_tip, crys_dark=crys_dark, skins=skins)


class Field:
    """Named signed-distance parts on a voxel grid (positive inside), smooth-unioned."""
    def __init__(s, lo, hi, vox):
        s.lo, s.vox = np.asarray(lo, float), vox
        n = np.ceil((np.asarray(hi) - s.lo) / vox).astype(int) + 1
        xs = [s.lo[i] + vox * np.arange(n[i]) for i in range(3)]
        s.P = np.stack(np.meshgrid(*xs, indexing='ij'), -1)
        s.parts = {}

    def blob(s, c, r, rot=None):
        q = s.P - np.asarray(c, float)
        if rot is not None:
            q = q @ rot
        r = np.asarray(r, float)
        return (1.0 - np.linalg.norm(q / r, axis=-1)) * r.min()

    def capsule(s, a, b, ra, rb, scale=(1, 1, 1)):
        sc = np.asarray(scale, float)
        P = s.P / sc
        a, b = np.asarray(a, float) / sc, np.asarray(b, float) / sc
        ab = b - a
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
        return (ra + (rb - ra) * t) - np.linalg.norm(P - a - t[..., None] * ab, axis=-1)

    def rbox(s, c, half, rad, rot=None):
        q = s.P - np.asarray(c, float)
        if rot is not None:
            q = q @ rot
        d = np.abs(q) - (np.asarray(half) - rad)
        return -(np.linalg.norm(np.maximum(d, 0), axis=-1) + np.minimum(d.max(-1), 0) - rad)

    def add(s, name, v):
        s.parts[name] = np.maximum(s.parts[name], v) if name in s.parts else v

    def union(s, k):
        acc = np.full(s.P.shape[:3], -1.0)
        for v in s.parts.values():
            h = np.clip(0.5 + 0.5 * (v - acc) / k, 0, 1)
            acc = acc * (1 - h) + v * h + k * h * (1 - h)
        return acc


def rotx(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])


def roty(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[c, 0, s_], [0, 1, 0], [-s_, 0, c]])


def rotz(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[c, -s_, 0], [s_, c, 0], [0, 0, 1]])


def surface(field, acc, blur=0.8):
    a = ndimage.gaussian_filter(acc, blur) if blur else acc
    edge = np.zeros(a.shape, bool)
    edge[[0, -1], :, :] = edge[:, [0, -1], :] = edge[:, :, [0, -1]] = True
    a = np.where(edge, -1.0, a)
    v, f, _, _ = measure.marching_cubes(a, 0.0, spacing=(field.vox,) * 3)
    v = v + field.lo
    A, B, C = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    if np.einsum('ij,ij->i', (A + B + C) / 3 - v.mean(0), np.cross(B - A, C - A)).sum() < 0:
        f = f[:, ::-1]
    return v, f


def ptri(m, mat, a, b, c):
    """A triangle textured by planar projection along its main axis, DENS texels a metre."""
    n = np.cross(b - a, c - a)
    i, j = [(2, 1), (0, 2), (0, 1)][int(np.argmax(np.abs(n)))]
    f = lambda p: (p[i] * DENS / mat.tw, -p[j] * DENS / mat.th)
    m.tri(mat, a, b, c, f(a), f(b), f(c))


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


def _skin_mat(skins, cc):
    return skins[0] if cc > CREASE[0] else skins[2] if cc < CREASE[1] else skins[1]


def _curvature(acc):
    s = ndimage.gaussian_filter(acc, CURV_BLUR)
    return ndimage.gaussian_filter(s, 3.5) - s          # > 0 in creases


def _at_vertices(field, grid, v):
    ii = np.clip(np.round((v - field.lo) / field.vox).astype(int), 0, np.array(grid.shape) - 1)
    return grid[ii[:, 0], ii[:, 1], ii[:, 2]]


def head(mats, jaw_pivot, outline):
    """(Head mesh, Jaw mesh in jaw-local coordinates, crystal mesh), all in Head-node coordinates but the jaw."""
    jaw_pivot = np.asarray(jaw_pivot, float)
    skins = mats['skins']
    F = Field((-0.44, -0.38, -0.34), (0.44, 0.62, 0.78), VOX)
    F.add('skull', F.blob((0, CROWN_Y, 0.1), SKULL_R))
    F.add('skull', F.blob((0, 0.06, -0.1), (0.3, 0.25, 0.26)))
    F.add('neck', F.capsule((0, 0.04, -0.05), (0, -0.06, -0.32), 0.24, 0.28, (1.3, 1, 1)))
    for sd in (-1, 1):
        F.add('temple', F.blob((sd * TEMPLE_X, 0.12, 0.25), TEMPLE_R))
        F.add('jowl', F.blob((sd * JOWL_X, -0.1, 0.25), JOWL_R))
        F.add('brow', F.rbox((sd * BROW['dx'], BROW['y'], BROW['z']), BROW['half'], BROW['round'],
                             rot=rotx(BROW['tilt']) @ roty(-sd * BROW['yaw']) @ rotz(sd * BROW['roll'])))
    F.add('brow', F.rbox((0, BROW['y'] + 0.06, BROW['z'] - 0.03), BROW['mid'], BROW['round'], rot=rotx(BROW['tilt'] - 12)))
    F.add('muzzle', F.rbox(MUZZLE['c'], MUZZLE['half'], MUZZLE['round'], rot=rotx(MUZZLE['tilt'])))
    F.add('nose', F.blob((0, 0.0, 0.5), (0.07, 0.055, 0.06)))
    F.add('nose', F.capsule((0, 0.075, 0.46), (0, 0.01, 0.525), 0.03, 0.045))
    for sd in (-1, 1):
        F.add('nose', F.blob((sd * 0.045, -0.015, 0.5), (0.04, 0.035, 0.04)))
    F.add('lip', F.capsule((-0.15, -0.1, 0.44), (0.15, -0.1, 0.44), 0.05, 0.05, (1, 0.7, 1.15)))
    for name, c_, r_ in ADDS:
        F.add(name, F.blob(c_, r_))
    acc = F.union(K)
    eyes = []
    for sd in (-1, 1):
        c = np.array((sd * EYE_DX, EYE_Y, 0.45))
        acc = np.minimum(acc, -F.blob(c + SOCKET_OFF, SOCKET, rot=rotz(sd * EYE_TILT)))
        eyes.append(c)
    for p0, p1, r_ in FURROWS:                              # snarl lines and creases, carved in
        acc = np.minimum(acc, -F.capsule(p0, p1, r_, r_ * 0.6))
    mouth_c = np.array((0, -0.145, 0.4))
    acc = np.minimum(acc, -F.blob(mouth_c, (MOUTH_W, MOUTH_H, 0.17)))
    for c_, r_ in MOUTH_CORNERS:                            # corners turned down, a scowl rather than a grin
        acc = np.minimum(acc, -F.blob(c_, r_))
    cv_grid = _curvature(acc)
    v, f = surface(F, acc)
    cv = _at_vertices(F, cv_grid, v)
    hm = Mesh('Head', outline, smooth=True)
    for a, b, c in f:
        P = v[[a, b, c]]
        mid = P.mean(0)
        if any(np.linalg.norm((mid - e) / (0.07, 0.05, 0.08)) < 1.0 for e in eyes):
            mat = mats['dark']
        elif np.linalg.norm((mid - mouth_c) / (0.2, 0.06, 0.18)) < 1.0:
            mat = mats['dark']
        elif any(np.linalg.norm((mid - e) / SOCKET_PAINT) < 1.0 for e in eyes):
            mat = skins[0]
        else:
            mat = _skin_mat(skins, cv[[a, b, c]].mean())
        ptri(hm, mat, *P)
    for sd, e in zip((-1, 1), eyes):
        hm.ellipsoid(mats['eye'], *EYE_R, segs=10, rings=6, m=_at(e + (0, 0, 0.03), rotz(sd * EYE_TILT)))
    rng = np.random.default_rng(5)
    for x in np.linspace(-TEETH_W, TEETH_W, TEETH_N):
        _spike(hm, mats['bone'], (x, -0.105, 0.455 - 0.03 * (x / 0.12) ** 2), (0, -1, 0.15), 0.016, rng.uniform(*TEETH_LEN))

    # ---- the jaw
    G = Field((-0.42, -0.46, -0.1), (0.42, -0.02, 0.8), VOX)
    G.add('jaw', G.blob((0, -0.2, 0.33), (0.23 * JAW_W, 0.1, 0.2)))
    G.add('chin', G.blob((0, -0.215, 0.47 + UNDERBITE), (0.15 * JAW_W, 0.075, 0.08)))
    for sd in (-1, 1):
        G.add('ramus', G.capsule((sd * 0.2 * JAW_W, -0.1, 0.1), (sd * 0.2 * JAW_W, -0.2, 0.36), 0.06, 0.075))
    G.add('lowlip', G.capsule((-0.14 * JAW_W, -0.15, 0.47 + UNDERBITE), (0.14 * JAW_W, -0.15, 0.47 + UNDERBITE), 0.04, 0.04, (1, 0.8, 1)))
    gacc = G.union(0.03)
    tongue_c = np.array((0, -0.125, 0.36))
    gacc = np.minimum(gacc, -G.blob(tongue_c, (0.16 * JAW_W, 0.045, 0.16)))
    gcv_grid = _curvature(gacc)
    gv, gf = surface(G, gacc)
    gcv = _at_vertices(G, gcv_grid, gv)
    jm = Mesh('Jaw', outline, smooth=True)
    for a, b, c in gf:
        P = gv[[a, b, c]]
        mid = P.mean(0)
        if mid[1] > -0.15 and np.linalg.norm((mid - tongue_c) / (0.18 * JAW_W, 0.07, 0.18)) < 1:
            mat = mats['dark']
        else:
            mat = _skin_mat(skins, gcv[[a, b, c]].mean())
        ptri(jm, mat, *(P - jaw_pivot))
    for x in np.linspace(-0.1 * JAW_W, 0.1 * JAW_W, LTEETH_N):
        _spike(jm, mats['bone'], np.array((x, -0.145, 0.48 + UNDERBITE - 0.03 * (x / 0.12) ** 2)) - jaw_pivot, (0, 1, -0.1),
               0.013, rng.uniform(*LTEETH_LEN))
    for sd in (-1, 1):
        base = np.array((sd * 0.13 * JAW_W, -0.155, 0.475 + UNDERBITE)) - jaw_pivot
        _horn(jm, mats['bone'], base, (sd * TUSK_OUT, 1.0, 0.1), TUSK_R, TUSK * (TUSK_SHORT if sd < 0 else 1.0),
              curl=(sd * TUSK_CURL, 0, -0.4))
    cm = Mesh('HeadCrystals', outline, smooth=False)
    cluster(cm, mats, CROWN, 11)
    return hm, jm, cm


def back_crystals(mats, outline):
    """The crystal cluster on the hump, about the BackShard node."""
    m = Mesh('BackShard', outline)
    cluster(m, mats, BACK, 23)
    return m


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
