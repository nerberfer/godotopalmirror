"""3D shields for the first-person view. The face and rim are built straight from their sprites
(assets/weapons/face_*, rim_*, back_*): every opaque pixel becomes a block of a curved slab, so the model shows the
sprite art exactly, with depth (the face bowed like a real heater shield; the rim proud of it). The inside, which
you see while blocking, is drawn like the hands (hands_rig.py): finely painted, filtered textures (materials named
fine_*, which the game filters) and modelled straps, rivets, a leather-wrapped grip and a quilted arm pad in the
gauntlet's red gambeson, instead of the back_* sprite (Drayton, Dec 21 2026: the pixel back clashed with the hands). Each emblem is a modelled relief on the face: a ram's head (bash), crossed
blades (parry), a mirror (reflect) and a tower (bulwark). The game stacks the three parts for the equipped items.

Run: python3 shield_rig.py [OUT_DIR]   (writes the parts: shield_face_*, shield_rim_*, shield_emblem_*)"""
import math
import os
import sys

import numpy as np
from PIL import Image

import glb_kit
from glb_kit import Material, Mesh, Node, T, write_glb, paint_noise, to_img, hexc
import hands_rig as HR                  # the hands' texture painters (it sets its own texel density; reset below)

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, '..', '..', 'assets', 'weapons')
glb_kit.PX_PER_M = 100.0     # finer texels for the 3D emblems
PX = 0.62 / 72              # metres per sprite pixel: the shield is ~0.62 m tall
BULGE = 0.045               # how far the middle of the face bows out
EMBLEM_SCALE = 1.3
GRIP_Y, GRIP_Z = 0.049, -0.004   # the hand grip's axis (runs along X) over the upper strap, on the inside


def load(name):
    return Image.open(os.path.join(ART, name + '.png')).convert('RGBA')


def bow(x, y, w_half):
    """Height of the shield's front surface at (x, y): bowed across, flatter toward the point."""
    u = np.clip(x / w_half, -1.0, 1.0)
    return BULGE * (1.0 - u * u) * (0.75 + 0.25 * np.clip(y / 0.3 + 0.5, 0.0, 1.0))


def extrude(mesh, mat, img, front, back, mask=None, back_mat=None, back_img_w=None, side_mat=None):
    """Every opaque pixel of img -> a block between back(x, y) and front(x, y) (functions of metres).
    Front UVs are the sprite itself; the back shows back_mat's sprite mirrored (seen from behind) if given;
    sides take the colour of their own pixel."""
    a = np.asarray(img)[:, :, 3] > 100
    if mask is not None:
        a &= mask
    H, W = a.shape
    cx, cy = W / 2.0, H * 0.42
    X = lambda i: (i - cx) * PX
    Y = lambda j: (cy - j) * PX
    side_mat = side_mat or mat
    for j in range(H):
        for i in range(W):
            if not a[j, i]:
                continue
            xs = (X(i), X(i + 1)); ys = (Y(j), Y(j + 1))
            c = [(xs[0], ys[0]), (xs[1], ys[0]), (xs[1], ys[1]), (xs[0], ys[1])]      # tl tr br bl (seen from front)
            uv = [(i / W, j / H), ((i + 1) / W, j / H), ((i + 1) / W, (j + 1) / H), (i / W, (j + 1) / H)]
            F = [np.array([x, y, front(x, y)]) for x, y in c]
            B = [np.array([x, y, back(x, y)]) for x, y in c]
            mesh.quad(mat, F[3], F[2], F[1], F[0], uv[3], uv[2], uv[1], uv[0])
            if back_mat is not None:
                buv = [(1 - u, v) for u, v in uv]
                mesh.quad(back_mat, B[0], B[1], B[2], B[3], buv[0], buv[1], buv[2], buv[3])
            mid = ((i + 0.5) / W, (j + 0.5) / H)
            for (di, dj, k0, k1) in ((0, -1, 0, 1), (1, 0, 1, 2), (0, 1, 2, 3), (-1, 0, 3, 0)):
                ni, nj = i + di, j + dj
                if 0 <= ni < W and 0 <= nj < H and a[nj, ni]:
                    continue
                mesh.quad(side_mat, F[k0], B[k0], B[k1], F[k1], mid, mid, mid, mid)
    return a


T_FACE = 0.011
W_HALF = 64 / 2 * PX                      # every face sprite is 64 px wide


def zf(x, y):
    """The front surface of the face."""
    return float(bow(x, y, W_HALF)) + T_FACE


# ------------------------------------------------------------------ body, inside and rim, in the hands' style
# (Drayton, Dec 21 2026: the back and rim should match the fittings and gloves.) The shield's outline is the sprite's,
# smoothed; the front still shows the face sprite's pixels, but everything is real geometry: boards, plates, ribs,
# facets and a swept rim, each bevelled and outlined, with the hands' soft, finely drawn textures (fine_*, filtered).
FINE = 960.0                 # texels per metre, as on the hands
GRIP_X = 0.085               # the grip's posts, either side of the middle
STRAP_Y = (GRIP_Y, (30.24 - 44.5) * PX)   # the two straps (rows 22-27 and 42-47 of the back sprites)
STRAP_X = 0.16               # each strap's half length
STRAP_W = 6 * PX             # its width
INSET = 0.013                # the inside's boards and plates stop this far in from the edge
BACK_H = {'oak': 0.0055, 'iron': 0.0035, 'hide': 0.0035, 'crystal': 0.0055}   # what the straps lie on


class _Fine:
    """Sets glb_kit's texel density to FINE while these parts are built (tube/ptri UVs use it)."""
    def __enter__(self):
        self.old = glb_kit.PX_PER_M; glb_kit.PX_PER_M = FINE
    def __exit__(self, *a):
        glb_kit.PX_PER_M = self.old


def zb(x, y):
    """The inside surface of the face."""
    return float(bow(x, y, W_HALF)) - T_FACE


# ---- 2D helpers (polygons counter-clockwise as seen from the front, x right, y up, metres)
def _outline():
    """The face sprites' shape (all four share it) as a smooth convex polygon: the pixel staircase, rounded off."""
    a = np.asarray(load('face_oak'))[:, :, 3] > 100
    H, W = a.shape
    cx, cy = W / 2.0, H * 0.42
    rows = [j for j in range(H) if a[j].any()]
    left, right = [], []
    for j in rows:
        xs = np.nonzero(a[j])[0]
        for yy in (j, j + 1):
            left.append(((xs.min() - cx) * PX, (cy - yy) * PX))
            right.append(((xs.max() + 1 - cx) * PX, (cy - yy) * PX))
    poly = np.array(left[::-1][:0] + left + right[::-1])     # down the left, up the right
    # (down the left side, up the right: counter-clockwise seen from the front)
    for _ in range(4):                                        # Chaikin: cut every corner
        q = np.roll(poly, -1, 0)
        poly = np.stack([0.75 * poly + 0.25 * q, 0.25 * poly + 0.75 * q], 1).reshape(-1, 2)
    seg = np.linalg.norm(np.roll(poly, -1, 0) - poly, axis=1)
    L = np.r_[0, np.cumsum(seg)]
    t = np.linspace(0, L[-1], int(L[-1] / 0.008), endpoint=False)  # even spacing round it
    closed = np.vstack([poly, poly[:1]])
    poly = np.c_[np.interp(t, L, closed[:, 0]), np.interp(t, L, closed[:, 1])]
    for _ in range(40):                                       # relax the leftover ripple of the pixel steps
        poly = 0.5 * poly + 0.25 * (np.roll(poly, 1, 0) + np.roll(poly, -1, 0))
    return poly


def _resample(poly, step):
    out = []
    n = len(poly)
    for k in range(n):
        p, q = np.asarray(poly[k], float), np.asarray(poly[(k + 1) % n], float)
        L = np.linalg.norm(q - p)
        if L < 1e-9:
            continue
        m = max(1, int(math.ceil(L / step)))
        for t in range(m):
            out.append(p + (q - p) * t / m)
    return np.array(out)


def _spaced(poly, step):
    """Points evenly spaced `step` apart round a closed polygon."""
    closed = np.vstack([poly, poly[:1]])
    L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(closed, axis=0), axis=1))]
    t = np.linspace(0, L[-1], max(3, int(round(L[-1] / step))), endpoint=False)
    return np.c_[np.interp(t, L, closed[:, 0]), np.interp(t, L, closed[:, 1])]


def _normals(poly):
    """Outward unit normals at each vertex (counter-clockwise polygon)."""
    prv, nxt = np.roll(poly, 1, 0), np.roll(poly, -1, 0)
    t = nxt - prv
    t /= np.linalg.norm(t, axis=1)[:, None] + 1e-12
    return np.c_[t[:, 1], -t[:, 0]]


def _offset(poly, d):
    """Grow (d > 0) or shrink (d < 0) a convex polygon, mitred."""
    n = len(poly)
    out = []
    for k in range(n):
        p, a_, b_ = poly[k], poly[k - 1], poly[(k + 1) % n]
        e1 = p - a_; e1 /= np.linalg.norm(e1) + 1e-12
        e2 = b_ - p; e2 /= np.linalg.norm(e2) + 1e-12
        n1, n2 = np.array([e1[1], -e1[0]]), np.array([e2[1], -e2[0]])
        m = n1 + n2; m /= np.linalg.norm(m) + 1e-12
        out.append(p + m * d / max(0.3, float(m @ n1)))
    return np.array(out)


def _clip(poly, a, b, c):
    """Keep the part of a convex polygon where a*x + b*y + c >= 0."""
    out = []
    n = len(poly)
    for k in range(n):
        p, q = poly[k], poly[(k + 1) % n]
        fp, fq = a * p[0] + b * p[1] + c, a * q[0] + b * q[1] + c
        if fp >= 0:
            out.append(p)
        if (fp >= 0) != (fq >= 0):
            out.append(p + (q - p) * fp / (fp - fq))
    return np.array(out)


def _box2(poly, x0, x1, y0, y1):
    for a_, b_, c_ in ((1, 0, -x0), (-1, 0, x1), (0, 1, -y0), (0, -1, y1)):
        if len(poly) < 3:
            return poly
        poly = _clip(poly, a_, b_, c_)
    return poly


# ---- 3D builders
def _face_tri(mesh, mat, a, b, c, ua, ub, uc, want):
    """A triangle turned to face `want` (so the winding never has to be worked out by hand)."""
    a, b, c = (np.asarray(p, float) for p in (a, b, c))
    if np.cross(b - a, c - a) @ np.asarray(want, float) < 0:
        b, c, ub, uc = c, b, uc, ub
    mesh.tri(mat, a, b, c, ua, ub, uc)


def _face_quad(mesh, mat, a, b, c, d, ua, ub, uc, ud, want):
    _face_tri(mesh, mat, a, b, c, ua, ub, uc, want)
    _face_tri(mesh, mat, a, c, d, ua, uc, ud, want)


def _plate(top, side, tmat, smat, poly, base, h, bevel=0.0015, tilt=None, rings=6):
    """A raised piece on the inside (a board, plate, rib or facet): its top follows the bow (plus tilt(x, y), metres,
    if given) h above `base`, a chamfer `bevel` wide, sides down to base. Toward the viewer is -z."""
    poly = _resample(np.asarray(poly, float), 0.012)
    if len(poly) < 3:
        return
    inner = _offset(poly, -bevel)
    tl = (lambda x, y: 0.0) if tilt is None else tilt
    Z = lambda q, hh: np.array([q[0], q[1], zb(q[0], q[1]) - base - hh - tl(q[0], q[1])])
    uv = lambda q: (q[0] * FINE / tmat.tw, -q[1] * FINE / tmat.th)
    c = inner.mean(0)
    lv = [c + (inner - c) * k / rings for k in range(rings + 1)]
    for r in range(rings):
        A, B = lv[r], lv[r + 1]
        for k in range(len(inner)):
            k2 = (k + 1) % len(inner)
            if r == 0:
                _face_tri(top, tmat, Z(c, h), Z(B[k], h), Z(B[k2], h), uv(c), uv(B[k]), uv(B[k2]), (0, 0, -1))
            else:
                _face_quad(top, tmat, Z(A[k], h), Z(A[k2], h), Z(B[k2], h), Z(B[k], h),
                           uv(A[k]), uv(A[k2]), uv(B[k2]), uv(B[k]), (0, 0, -1))
    nrm = _normals(poly)
    hb = max(0.0, h - bevel * 0.8)
    L = 0.0
    for k in range(len(poly)):
        k2 = (k + 1) % len(poly)
        want = np.r_[nrm[k] + nrm[k2], 0.0]
        l2 = L + np.linalg.norm(poly[k2] - poly[k])
        u0, u1 = L * FINE / smat.tw, l2 * FINE / smat.tw
        _face_quad(top, tmat, Z(inner[k], h), Z(inner[k2], h), Z(poly[k2], hb), Z(poly[k], hb),
                   uv(inner[k]), uv(inner[k2]), uv(poly[k2]), uv(poly[k]), want + np.array([0, 0, -1.0]))
        _face_quad(side, smat, Z(poly[k], hb), Z(poly[k2], hb), Z(poly[k2], 0), Z(poly[k], 0),
                   (u0, 0), (u1, 0), (u1, hb * FINE / smat.th), (u0, hb * FINE / smat.th), want)
        L = l2


def _wood(name, seed, cols, across=False):
    """Board wood like the hands' leather: soft grain streaks along the board, fine grain, a few dark pores."""
    n = 16 * HR.HI
    t = HR._fbm(n, n, seed, feat=HR.HI * 1.2, aniso=(6.0, 0.25) if across else (0.25, 6.0))
    a = HR._ramp(t, cols)
    rng = np.random.default_rng(seed)
    for _ in range(30):                                       # pores: short dark ticks along the grain
        y0, x0 = rng.integers(0, n, 2); L = rng.integers(3, 9)
        for i in range(L):
            yy, xx = (y0, (x0 + i) % n) if across else ((y0 + i) % n, x0)
            a[yy, xx] = a[yy, xx] * 0.72
    return Material(name, to_img(HR._grain(a, seed, 3).astype(np.uint8)), rough=0.85)


def _inside_parts(face, top, side):
    """The modelled inside of each face, on the dark body behind it (which shows in the gaps)."""
    poly = _offset(OUTLINE, -INSET)
    if face == 'oak':
        boards = [_wood('fine_oak_%d' % k, 61 + k, c) for k, c in enumerate((
            ['#3a2618', '#4a3020', '#5a3c28'], ['#402a1a', '#523622', '#62442c'], ['#36241a', '#46301e', '#563a26']))]
        end = _wood('fine_oak_end', 64, ['#2a1a12', '#3a2618'])
        batten = _wood('fine_oak_batten', 65, ['#2e1e14', '#3e2a1c', '#4a3222'], across=True)
        iron = HR._steel('fine_nail', 66, size=8, light='#8a8e9c', mid='#6e7282', dark='#50525e')
        w, gap = 0.092, 0.003
        k = 0
        for x0 in np.arange(-0.32, 0.32, w):
            b = _box2(poly, x0 + gap / 2, x0 + w - gap / 2, -1, 1)
            if len(b) >= 3:
                _plate(top, side, boards[k % 3], end, b, 0.0, BACK_H[face], bevel=0.002)
            k += 1
        for by in (0.17, -0.155):                               # two battens across the boards, nailed
            b = _box2(_offset(OUTLINE, -0.03), -1, 1, by - 0.022, by + 0.022)
            _plate(top, side, batten, end, b, BACK_H[face], 0.006, bevel=0.0025)
            xs = b[:, 0]
            for nx in np.linspace(xs.min() + 0.02, xs.max() - 0.02, 5):
                _rivet(top, iron, nx, by, BACK_H[face] + 0.006, r=0.004, h=0.0025)
    elif face == 'iron':
        plate = HR._steel('fine_iron_plate', 67, light='#7c808e', mid='#5e6270', dark='#40424e')
        rib = HR._steel('fine_iron_rib', 68)
        iron = HR._steel('fine_iron_rivet', 69, size=8)
        _plate(top, side, plate, plate, poly, 0.0, BACK_H[face], bevel=0.003)
        ry = 0.1                                                # the cross, as the sprite's back has it
        hz = _box2(_offset(OUTLINE, -0.025), -1, 1, ry - 0.011, ry + 0.011)
        _plate(top, side, rib, rib, hz, BACK_H[face], 0.004, bevel=0.002)
        y_top, y_bot = OUTLINE[:, 1].max() - 0.025, OUTLINE[:, 1].min() + 0.05
        cuts = sorted([y_top, ry + 0.011, ry - 0.011, STRAP_Y[0] + STRAP_W / 2 + 0.006, STRAP_Y[0] - STRAP_W / 2 - 0.006,
                       STRAP_Y[1] + STRAP_W / 2 + 0.006, STRAP_Y[1] - STRAP_W / 2 - 0.006, y_bot], reverse=True)
        for y1, y0 in zip(cuts[::2], cuts[1::2]):                # the upright, broken where the cross and straps run
            if y1 - y0 > 0.012:
                _plate(top, side, rib, rib, _box2(poly, -0.011, 0.011, y0, y1), BACK_H[face], 0.004, bevel=0.002)
        for q in _spaced(_offset(OUTLINE, -0.026), 0.07):
            _rivet(top, iron, q[0], q[1], BACK_H[face], r=0.0045, h=0.003)
    elif face == 'hide':
        hide = HR._mat('fine_rawhide', ['#5a3c26', '#6a4a30', '#7a5638', '#4e3420'], [30, 35, 20, 15], 70, size=16,
                       cluster=2, rough=0.85)
        lace = HR._mat('fine_lace', ['#c8b48a', '#a89470'], [60, 40], 71, size=4)
        _plate(top, side, hide, hide, poly, 0.0, BACK_H[face], bevel=0.004)
        # lacing over the edge: a stitch from the hide's border out round the shield's edge every 2.6 cm
        ring = _spaced(poly, 0.026)
        nr = _normals(ring)
        for q, nv in zip(ring, nr):
            a_ = (q[0] - nv[0] * 0.006, q[1] - nv[1] * 0.006)
            b_ = (q[0] + nv[0] * (INSET + 0.002), q[1] + nv[1] * (INSET + 0.002))
            top.tube(lace, [(a_[0], a_[1], zb(*a_) - BACK_H[face] - 0.0012),
                            ((a_[0] + b_[0]) / 2, (a_[1] + b_[1]) / 2, zb(*b_) - 0.0025),
                            (b_[0], b_[1], zb(*b_) + 0.002)], [0.0018] * 3, sides=4)
    else:   # crystal: four facets meeting on a centre ridge and a chevron, as on the sprite
        mats = [HR._mat('fine_crystal_%d' % k, c, [35, 35, 30], 72 + k, size=16, cluster=3, rough=0.25, metal=0.3)
                for k, c in enumerate((['#28447e', '#365a9a', '#4a6eb0'], ['#1c3264', '#28447e', '#30508e'],
                                       ['#20386e', '#2c4a86', '#3a5c9e'], ['#162a56', '#1e3668', '#28447e']))]
        edge = HR._mat('fine_crystal_edge', ['#8ab4e8', '#a8d0f8'], [60, 40], 76, size=4, rough=0.2,
                       emissive=(0.12, 0.2, 0.32), emissive_tex=True)
        H = BACK_H[face]
        # each facet rises toward the ridge and the chevron, so the four catch the light differently
        def tilt(x, y, up):
            return (0.0 - 0.006 * min(1.0, abs(x) / 0.2)) + (0.0 if up else -0.0015)
        g = 0.0025
        for sx in (-1, 1):
            half = _clip(poly, sx, 0, -g)
            # chevron line y = -0.06 + 0.35|x|: above it the upper facet, below the lower
            upper = _clip(half, -0.35 * sx, 1, 0.06 - g)
            lower = _clip(half, 0.35 * sx, -1, -0.06 - g)
            for part, up, m in ((upper, True, mats[0 if sx < 0 else 1]), (lower, False, mats[2 if sx < 0 else 3])):
                if len(part) >= 3:
                    _plate(top, side, m, edge, part, 0.0, H, bevel=0.0025,
                           tilt=lambda x, y, up=up: tilt(x, y, up))
    return poly


def _rivet(mesh, mat, x, y, lift, r=0.0065, h=0.0045):
    """A domed rivet head standing on the inside."""
    m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = (1, 0, 0), (0, 0, -1), (0, 1, 0), (x, y, zb(x, y) - lift)
    prof = [(r, 0.0)] + [(r * math.cos(t), h * math.sin(t)) for t in np.linspace(0.3, math.pi / 2 * 0.95, 4)]
    mesh.lathe(mat, prof, 8, m, cap_bottom=False, top_peak=(0, h, 0))


def _ribbon(mesh, mat, x0, x1, y, w, lift, thick, n=14, edge=None):
    """A flat band laid across the inside (following its bow) from x0 to x1, centred on row y: its outer face,
    two long edges and the ends. UVs at the fine density, so it shows its texture at the hands' scale."""
    xs = np.linspace(x0, x1, n + 1)
    edge = edge or mat
    def P(x, yy, h):
        return np.array([x, yy, zb(x, yy) - lift - h])
    for k in range(n):
        xa, xb = xs[k], xs[k + 1]
        ua, ub = (xa - x0) * FINE / mat.tw, (xb - x0) * FINE / mat.tw
        v0, v1 = 0.0, w * FINE / mat.th
        t = [P(xa, y + w / 2, thick), P(xb, y + w / 2, thick), P(xb, y - w / 2, thick), P(xa, y - w / 2, thick)]
        mesh.quad(mat, t[0], t[1], t[2], t[3], (ua, v0), (ub, v0), (ub, v1), (ua, v1))
        for yy in (y + w / 2, y - w / 2):
            q = [P(xa, yy, 0), P(xb, yy, 0), P(xb, yy, thick), P(xa, yy, thick)]
            if yy < y:
                q = q[::-1]
            mesh.ppoly(edge, q)
    for x in (x0, x1):
        q = [P(x, y + w / 2, 0), P(x, y + w / 2, thick), P(x, y - w / 2, thick), P(x, y - w / 2, 0)]
        mesh.ppoly(edge, q if x == x0 else q[::-1])


def _pillow(mesh, mat, x0, x1, y, w, lift, thick, nx=18, ny=6):
    """A padded cushion on the inside: puffed up in the middle, pressed flat at its edges (no sides needed)."""
    us, vs = np.linspace(-1, 1, nx + 1), np.linspace(-1, 1, ny + 1)
    def P(u, v):
        x, yy = (x0 + x1) / 2 + u * (x1 - x0) / 2, y + v * w / 2
        h = thick * max(0.0, 1 - abs(u) ** 6) ** 0.5 * max(0.0, 1 - abs(v) ** 3) ** 0.5
        return np.array([x, yy, zb(x, yy) - lift - h])
    UV = lambda u, v: ((u + 1) / 2 * (x1 - x0) * FINE / mat.tw, (1 - v) / 2 * w * FINE / mat.th)
    for i in range(nx):
        for j in range(ny):
            a, b = us[i], us[i + 1]; c, e = vs[j + 1], vs[j]
            mesh.quad(mat, P(a, c), P(b, c), P(b, e), P(a, e), UV(a, c), UV(b, c), UV(b, e), UV(a, e))


def _stitched_leather(name, seed, base, dark, w_m, l_m):
    """A strap's leather: mottled, with a row of stitches along each edge (texture laid along the strap)."""
    tw, th = int(l_m * FINE), int(w_m * FINE)
    n = HR._fbm(th, tw, seed, feat=6, aniso=(4.0, 0.5))
    a = HR._ramp(n, [dark, base, '#5a3e2e'])
    yy, xx = np.mgrid[0:th, 0:tw] + 0.5
    for ey in (th * 0.16, th * 0.84):
        on = (np.abs(yy - ey) < 0.9) & (((xx / 7.0) % 1.0) < 0.6)
        a[on] = a[on] * 0.3 + HR.hexc('#c8b48a') * 0.55
    edge = np.clip(1 - np.minimum(yy, th - yy) / 2.0, 0, 1)
    a = a * (1 - 0.45 * edge[..., None])
    return Material(name, to_img(HR._grain(a, seed, 3).astype(np.uint8)), rough=0.8)


def _front_tex(img):
    """The face sprite with its see-through pixels filled from their neighbours (the smooth outline cuts across the
    staircase, so a texel just outside the drawing can show)."""
    a = np.asarray(img).copy()
    on = a[:, :, 3] > 100
    for _ in range(3):
        p = np.pad(a, ((1, 1), (1, 1), (0, 0))); po = np.pad(on, 1)
        for dj, di in ((0, 1), (2, 1), (1, 0), (1, 2)):
            take = ~on & po[dj:dj + on.shape[0], di:di + on.shape[1]]
            a[take] = p[dj:dj + on.shape[0], di:di + on.shape[1]][take]
            on = on | take
    a[:, :, 3] = 255
    return Image.fromarray(a)


OUTLINE = _outline()


EDGE_COLS = {'oak': ['#2a1a12', '#3a2618', '#46301e'], 'iron': ['#40424e', '#5e6270', '#6e7282'],
             'hide': ['#4e3420', '#5a3c26', '#6a4a30'], 'crystal': ['#1c3264', '#28447e', '#365a9a']}


def face_part(face):
    """The body of the shield: the face sprite on a smooth bowed front, a bevelled edge all round, the modelled
    inside, and the fittings: the hand grip on the upper strap, a quilted arm pad under the lower strap."""
    face_img = load('face_' + face)
    W, H = face_img.size
    f_m = Material('shield_face_' + face, _front_tex(face_img), rough=0.8)
    # front, edge and the dark inside are one closed shell, so its outline hull is a proper one (an open sheet's
    # hull showed through the inside as dark patches)
    front = edge = inside = Mesh('Face')
    parts = Mesh('InsideParts')
    fit = Mesh('Fittings', outline=0.003)
    o = OUTLINE
    # the front: a fan from the middle to the outline, in rings, UV'd straight onto the sprite
    fuv = lambda q: (q[0] / PX / W + 0.5, (H * 0.42 - q[1] / PX) / H)
    cen = np.array([0.0, o[:, 1].mean()])
    R = 12
    lv = [cen + (o - cen) * k / R for k in range(R + 1)]
    F = lambda q: np.array([q[0], q[1], zf(q[0], q[1])])
    for r in range(R):
        A, B = lv[r], lv[r + 1]
        for k in range(len(o)):
            k2 = (k + 1) % len(o)
            if r == 0:
                _face_tri(front, f_m, F(cen), F(B[k]), F(B[k2]), fuv(cen), fuv(B[k]), fuv(B[k2]), (0, 0, 1))
            else:
                _face_quad(front, f_m, F(A[k]), F(A[k2]), F(B[k2]), F(B[k]), fuv(A[k]), fuv(A[k2]), fuv(B[k2]),
                           fuv(B[k]), (0, 0, 1))
    with _Fine():
        side_m = HR._mat('fine_edge_' + face, EDGE_COLS[face], [30, 40, 30], 60, size=8, rough=0.7,
                         metal=0.5 if face == 'iron' else 0.0)
        base_m = HR._mat('fine_inside_' + face, ['#140e0c', '#1c1410'], [60, 40], 59, size=8, rough=0.95)
        # the edge: straight round from the front, then a chamfer onto the back
        nrm = _normals(o)
        ch = _offset(o, -0.004)
        L = 0.0
        for k in range(len(o)):
            k2 = (k + 1) % len(o)
            l2 = L + np.linalg.norm(o[k2] - o[k])
            u0, u1 = L * FINE / side_m.tw, l2 * FINE / side_m.tw
            want = np.r_[nrm[k] + nrm[k2], 0.0]
            P = lambda q, z: np.array([q[0], q[1], z])
            fz = lambda q: zf(q[0], q[1]); bz = lambda q: zb(q[0], q[1]) + 0.004
            v = lambda z: z * FINE / side_m.th
            _face_quad(edge, side_m, P(o[k], fz(o[k])), P(o[k2], fz(o[k2])), P(o[k2], bz(o[k2])), P(o[k], bz(o[k])),
                       (u0, 0), (u1, 0), (u1, v(2 * T_FACE - 0.004)), (u0, v(2 * T_FACE - 0.004)), want)
            _face_quad(edge, side_m, P(o[k], bz(o[k])), P(o[k2], bz(o[k2])), P(ch[k2], zb(*ch[k2])),
                       P(ch[k], zb(*ch[k])), (u0, 0), (u1, 0), (u1, v(0.005)), (u0, v(0.005)), want - np.r_[0, 0, 1.0])
            L = l2
        # the dark body behind the inside's pieces (it shows in the gaps between them)
        # in rings, so its flat triangles follow the bow (one big fan cut in front of the boards)
        c2 = ch.mean(0)
        bl = [c2 + (ch - c2) * k / R for k in range(R + 1)]
        Bq = lambda q: np.array([q[0], q[1], zb(*q)])
        buv = lambda q: (q[0] * FINE / base_m.tw, -q[1] * FINE / base_m.th)
        for r in range(R):
            A, B = bl[r], bl[r + 1]
            for k in range(len(ch)):
                k2 = (k + 1) % len(ch)
                if r == 0:
                    _face_tri(inside, base_m, Bq(c2), Bq(B[k]), Bq(B[k2]), buv(c2), buv(B[k]), buv(B[k2]), (0, 0, -1))
                else:
                    _face_quad(inside, base_m, Bq(A[k]), Bq(A[k2]), Bq(B[k2]), Bq(B[k]), buv(A[k]), buv(A[k2]),
                               buv(B[k2]), buv(B[k]), (0, 0, -1))
        _inside_parts(face, parts, parts)
        lift = BACK_H[face]
        leather = _stitched_leather('fine_strap', 71, '#4a3226', '#2a1c16', STRAP_W, 2 * STRAP_X)
        sedge = HR._mat('fine_strap_edge', ['#2a1c16', '#34241c'], [60, 40], 72, size=4, rough=0.85)
        brass = HR._mat('fine_brass', ['#b8944e', '#d4b062', '#8a6c38', '#e4c478'], [45, 25, 20, 10], 14, size=8,
                        rough=0.3, metal=0.8)
        iron = HR._steel('fine_iron', 73, size=8, light='#8a8e9c', mid='#6e7282', dark='#50525e')
        wrap = HR._bands('fine_grip_wrap', ['#3a2a26', '#3a2a26', '#2a1e1a', '#4a362e', '#4a362e', '#2a1e1a'], 74)
        pad = HR._quilt('fine_arm_pad', '#5e2224', '#3a1416', 75, size=6)
        # the two straps (enarmes), riveted at both ends with brass
        for sy in STRAP_Y:
            _ribbon(fit, leather, -STRAP_X, STRAP_X, sy, STRAP_W, lift, 0.0045, edge=sedge)
            for sx in (-STRAP_X + 0.014, STRAP_X - 0.014):
                for dy in (-STRAP_W * 0.25, STRAP_W * 0.25):
                    _rivet(fit, brass, sx, sy + dy, lift + 0.0045, r=0.0048, h=0.0035)
        # the lower strap rides on a quilted pad, where the forearm rests (the gauntlet's red gambeson)
        py = STRAP_Y[1]
        _pillow(fit, pad, -STRAP_X + 0.02, STRAP_X - 0.02, py, STRAP_W * 2.3, lift + 0.0045, 0.014)
        _ribbon(fit, leather, -0.05, 0.05, py, STRAP_W, lift + 0.017, 0.003, edge=sedge)
        bx = 0.055                                                          # its buckle and the strap's tail
        m = np.eye(4); m[:3, 3] = (bx, py, zb(bx, py) - lift - 0.021)
        fit.box(brass, (0.012, STRAP_W + 0.008, 0.004), m)
        _ribbon(fit, leather, bx + 0.004, bx + 0.045, py, STRAP_W * 0.8, lift + 0.017, 0.003, n=4, edge=sedge)
        # the hand grip: a leather-wrapped bar on two iron posts over the upper strap, brass caps at its ends
        gy, gz, gx = GRIP_Y, GRIP_Z, GRIP_X
        fit.tube(wrap, [(-gx - 0.012, gy, gz), (gx + 0.012, gy, gz)], [0.019, 0.019], sides=10)
        for sx in (-1, 1):
            x = sx * (gx + 0.012)
            fit.tube(brass, [(x, gy, gz), (x + sx * 0.008, gy, gz)], [0.021, 0.017], sides=10)
            bz = zb(sx * gx, gy) - lift - 0.0045
            fit.tube(iron, [(sx * gx, gy, bz), (sx * gx, gy, gz)], [0.012, 0.009], sides=6)
            m = np.eye(4); m[:3, 3] = (sx * gx, gy, bz - 0.001)
            fit.box(iron, (0.03, STRAP_W + 0.004, 0.003), m)                # its foot plate on the strap
            _rivet(fit, iron, sx * gx, gy, lift + 0.0075, r=0.005, h=0.003)
    root = Node('ShieldFace')
    root.add(Node('Face', front), Node('InsideParts', parts), Node('Fittings', fit))
    return root


# ---- rims: a band swept round the edge, wrapping it front and back, with rivets (and spikes)
RIM_SPEC = {   # band width over the face, cross-section roundness (0 flat .. 1 half-round), rivet spacing
    'bronze': dict(w=0.016, round=1.0, rivets=0.0, cols=['#8a6c38', '#b8944e', '#d4b062', '#e4c478'], metal=0.8),
    'iron': dict(w=0.02, round=0.35, rivets=0.075, cols=['#40424e', '#585c6a', '#6e7282', '#8a8e9c'], metal=0.65),
    'spiked': dict(w=0.022, round=0.35, rivets=0.0, cols=['#34363e', '#4a4c58', '#5e6270', '#767a88'], metal=0.65),
    'wide': dict(w=0.034, round=0.2, rivets=0.055, cols=['#6e7282', '#8a8e9c', '#a4a8b4', '#b8bcc8'], metal=0.7),
}
SPIKES = [(-0.24, 0.23), (0.24, 0.23), (-0.25, 0.03), (0.25, 0.03), (-0.2, -0.17), (0.2, -0.17), (-0.09, -0.3),
          (0.09, -0.3), (0.0, -0.36)]


def rim_part(rim):
    sp = RIM_SPEC[rim]
    rim_m = Mesh('Rim', smooth=sp['round'] > 0.6)
    bits = Mesh('RimBits')
    with _Fine():
        if rim == 'bronze':
            band = HR._steel('fine_rim_bronze', 81, size=12, light='#e0c070', mid='#c09a50', dark='#8a6c38',
                             grime='#5a4424', rough=0.32, metal=0.8)
        else:
            band = HR._steel('fine_rim_' + rim, 82 + RIMS.index(rim), size=12, light=sp['cols'][3], mid=sp['cols'][2],
                             dark=sp['cols'][1], grime=sp['cols'][0], rough=0.42, metal=sp['metal'])
        rivet = HR._mat('fine_rim_rivet', ['#b8944e', '#d4b062', '#8a6c38'], [50, 30, 20], 85, size=4, rough=0.3,
                        metal=0.8) if rim == 'wide' else band
        spike = HR._steel('fine_rim_spike', 86, size=8, light='#c4c8d4', mid='#9a9eac', dark='#6a6e7c')
        o = OUTLINE
        nrm = _normals(o)
        w, e, t = sp['w'], 0.006, 0.004          # over the face, out past its edge, thickness over each side
        # cross-section (n outward from the edge, z from the face's middle surface): a U over the edge
        k_r = sp['round']                         # 1: a half-round bead; smaller: squarer, flatter shoulders
        ex = 0.3 + 0.7 * k_r
        prof = [(-w, T_FACE + 0.0005), (-w + 0.0025, T_FACE + t)]
        for a in np.linspace(math.pi / 2, -math.pi / 2, 11):
            c_, s_ = math.cos(a), math.sin(a)
            prof.append((-0.002 + (e + 0.002) * abs(c_) ** ex, (T_FACE + t) * math.copysign(abs(s_) ** ex, s_)))
        prof += [(-w + 0.0025, -T_FACE - t), (-w, -T_FACE - 0.0005)]
        plen = np.r_[0, np.cumsum([math.dist(prof[i], prof[i + 1]) for i in range(len(prof) - 1)])]
        def P(k, pn, pz):
            q = o[k] + nrm[k] * pn
            return np.array([q[0], q[1], float(bow(q[0], q[1], W_HALF)) + pz])
        L = np.r_[0, np.cumsum(np.linalg.norm(np.roll(o, -1, 0) - o, axis=1))]
        for k in range(len(o)):
            k2 = (k + 1) % len(o)
            for i in range(len(prof) - 1):
                (n0, z0), (n1, z1) = prof[i], prof[i + 1]
                want = np.r_[nrm[k] * (n0 + n1 + 0.01), (z0 + z1)]
                if abs(z0 + z1) > 2 * T_FACE:
                    want = np.r_[nrm[k] * 0.2, np.sign(z0 + z1)]
                _face_quad(rim_m, band, P(k, n0, z0), P(k2, n0, z0), P(k2, n1, z1), P(k, n1, z1),
                           (L[k] * FINE / band.tw, plen[i] * FINE / band.th), (L[k + 1] * FINE / band.tw,
                            plen[i] * FINE / band.th), (L[k + 1] * FINE / band.tw, plen[i + 1] * FINE / band.th),
                           (L[k] * FINE / band.tw, plen[i + 1] * FINE / band.th), want)
        if sp['rivets']:
            mid = _spaced(_offset(o, -w * 0.5), sp['rivets'])
            for q in mid:
                for side in (1, -1):
                    z = float(bow(q[0], q[1], W_HALF)) + side * (T_FACE + t)
                    m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = (1, 0, 0), (0, 0, side), (0, -side, 0), \
                        (q[0], q[1], z)
                    prof_r = [(0.0042, 0.0)] + [(0.0042 * math.cos(a), 0.003 * math.sin(a))
                                                for a in np.linspace(0.3, math.pi / 2 * 0.95, 4)]
                    bits.lathe(rivet, prof_r, 8, m, cap_bottom=False, top_peak=(0, 0.003, 0))
        if rim == 'spiked':
            for tx, ty in SPIKES:
                k = int(np.argmin(np.linalg.norm(o - (tx, ty), axis=1)))
                q, n2 = o[k], nrm[k]
                z = float(bow(q[0], q[1], W_HALF))
                base = (q[0] + n2[0] * e * 0.6, q[1] + n2[1] * e * 0.6, z)
                tip = (q[0] + n2[0] * (e + 0.032), q[1] + n2[1] * (e + 0.032), z)
                mid_ = tuple(np.add(base, tip) / 2)
                bits.tube(spike, [base, mid_, tip], [0.009, 0.005, 0.0], sides=6)
    root = Node('ShieldRim')
    root.add(Node('Rim', rim_m))
    if bits.groups:
        root.add(Node('RimBits', bits))
    return root


def emblem_part(emblem):
    emb = Mesh('Emblem', outline=0.0035)
    EMBLEMS[emblem](emb, lambda x, y: zf(x * EMBLEM_SCALE, y * EMBLEM_SCALE))
    for pos, _uv in emb.groups.values():                # built small, then spread over the face (depth kept)
        for k in range(len(pos)):
            pos[k] = np.asarray(pos[k], float) * np.array([EMBLEM_SCALE, EMBLEM_SCALE, 1.0])
    root = Node('ShieldEmblem')
    root.add(Node('Emblem', emb))
    return root


def shield(face, rim, emblem):
    """A whole shield in one model (for previews)."""
    root = Node('Shield')
    root.add(face_part(face), rim_part(rim), emblem_part(emblem))
    return root


# ------------------------------------------------------------------ emblems: real 3D reliefs, one per shield move
def _m(name, cols, weights, seed, size=8, **kw):
    return Material(name, to_img(paint_noise(size, size, cols, weights, seed)), **kw)


def _stripes(name, cols, **kw):
    a = np.array([[hexc(cols[j % len(cols)])] * 4 for j in range(8)], np.uint8)
    return Material(name, to_img(a), **kw)


def _face_m(x, y, z):
    """Local frame on the shield front: +Y of the frame points out of the face (for lathes)."""
    m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = (1, 0, 0), (0, 0, 1), (0, -1, 0), (x, y, z)
    return m


def _dome(mesh, mat, x, y, z, r, h, segs=12):
    prof = [(r * math.cos(t), h * math.sin(t)) for t in np.linspace(0, math.pi / 2 * 0.97, 5)]
    mesh.lathe(mat, prof, segs, _face_m(x, y, z), cap_bottom=False, top_peak=(0, h, 0))


def em_ram(mesh, zf):
    """Ram: a bronze ram's head with ridged horns curling out to either side."""
    bronze = _m('ram_bronze', ['#b8843e', '#c8984a', '#9a6c30', '#d8b060'], [40, 25, 20, 15], 51, rough=0.4, metal=0.6)
    ridges = _stripes('ram_horn', ['#c8984a', '#c8984a', '#8a6028', '#d8b060'], rough=0.45, metal=0.5)
    eye = Material('ram_eye', to_img(np.full((2, 2, 3), [255, 90, 40], np.uint8)), emissive=(1.0, 0.35, 0.1))
    cy = 0.02
    _dome(mesh, bronze, 0, cy, zf(0, cy) - 0.004, 0.042, 0.026)                         # brow boss
    mesh.ellipsoid(bronze, 0.026, 0.055, 0.02, segs=8, rings=5, m=T(0, cy - 0.055, zf(0, cy - 0.055) + 0.008))  # snout
    for s in (-1, 1):
        mesh.rock(eye, 0.0065, 3, T(s * 0.02, cy - 0.012, zf(0, cy) + 0.02), squash=1.0)
        c = np.array([s * 0.07, cy - 0.01])
        path, rad = [], []
        for k in range(22):
            t = k / 21
            a = math.radians(110 - 400 * t) if s > 0 else math.radians(70 + 400 * t)
            r = 0.052 * (1 - 0.62 * t)
            p = c + r * np.array([math.cos(a), math.sin(a)])
            path.append((p[0], p[1], zf(p[0], p[1]) + 0.012 + 0.012 * (1 - t)))
            rad.append(0.017 * (1 - 0.65 * t))
        mesh.tube(ridges, path, rad, sides=6)


def em_duelist(mesh, zf):
    """Duelist: two slender blades crossed point-up behind a small steel boss."""
    steel = _m('duel_steel', ['#c4c8d4', '#aeb2c0', '#d8dce6'], [50, 30, 20], 52, rough=0.25, metal=0.8)
    dark = _m('duel_hilt', ['#3a2a24', '#4a342a'], [60, 40], 53)
    gold = _m('duel_gold', ['#d4a84a', '#e8c464', '#a07c30'], [50, 30, 20], 54, rough=0.3, metal=0.8)
    for s in (-1, 1):
        ang = math.radians(s * 34)
        d = np.array([math.sin(-ang), math.cos(ang)])          # along the blade, toward the point (up)
        n = np.array([d[1], -d[0]])
        g = np.array([0.0, -0.02]) - d * 0.1                   # the guard
        lift = 0.016 if s > 0 else 0.008
        P = lambda q, h=0.0: (q[0], q[1], zf(q[0], q[1]) + lift + h)
        mesh.tube(steel, [P(g), P(g + d * 0.2), P(g + d * 0.3)], [0.011, 0.009, 0.0005], sides=4)   # diamond blade
        mesh.tube(gold, [P(g - n * 0.042), P(g + n * 0.042)], [0.007, 0.007], sides=6)               # cross-guard
        mesh.tube(dark, [P(g), P(g - d * 0.055)], [0.008, 0.008], sides=6)                            # grip
        mesh.rock(gold, 0.012, 7 + s, T(*P(g - d * 0.065)), squash=1.0)                               # pommel
    _dome(mesh, steel, 0, -0.02, zf(0, -0.02) + 0.012, 0.03, 0.018)
    _dome(mesh, gold, 0, -0.02, zf(0, -0.02) + 0.028, 0.011, 0.008, segs=8)


def em_mirror(mesh, zf):
    """Mirror: a polished convex disc that catches the light, in a silver bezel set with opals."""
    W = 16
    tex = np.zeros((W, W, 3), np.uint8)
    for j in range(W):
        for i in range(W):
            u, v = (i + 0.5) / W * 2 - 1, (j + 0.5) / W * 2 - 1
            band = abs((u + v) * 0.7 + 0.25)
            k = 1.0 - 0.35 * (u * u + v * v)
            col = np.array([150, 170, 200]) * k
            if band < 0.18:
                col = np.array([235, 245, 255])
            elif band < 0.32:
                col = np.array([200, 215, 235])
            tex[j, i] = np.clip(col, 0, 255)
    glass = Material('mirror_glass', to_img(tex), emissive=(0.22, 0.26, 0.32), emissive_tex=True, rough=0.1, metal=0.3)
    silver = _m('mirror_silver', ['#c0c4cc', '#a8acb8', '#d4d8e0'], [50, 30, 20], 55, rough=0.3, metal=0.8)
    opal = Material('mirror_opal', to_img(paint_noise(4, 4, ['#e8d8f8', '#a8e8e0', '#f8c8d8'], [40, 30, 30], 56)),
                    emissive=(0.3, 0.3, 0.35), emissive_tex=True, rough=0.2)
    cx, cy, R, H, N = 0.0, 0.0, 0.07, 0.016, 20
    z0 = zf(cx, cy) + 0.006
    rings = [(r, H * (1 - r * r)) for r in (1.0, 0.75, 0.45, 0.0)]
    pts = lambda r, h: [(cx + R * r * math.cos(2 * math.pi * k / N), cy + R * r * math.sin(2 * math.pi * k / N),
                         z0 + h) for k in range(N)]
    uvf = lambda p: (((p[0] - cx) / R + 1) / 2, (1 - (p[1] - cy) / R) / 2)
    for (r0, h0), (r1, h1) in zip(rings, rings[1:]):
        A, B = pts(r0, h0), pts(r1, h1)
        for k in range(N):
            k2 = (k + 1) % N
            if r1 == 0.0:
                mesh.tri(glass, A[k], A[k2], B[0], uvf(A[k]), uvf(A[k2]), uvf(B[0]))
            else:
                mesh.quad(glass, A[k], A[k2], B[k2], B[k], uvf(A[k]), uvf(A[k2]), uvf(B[k2]), uvf(B[k]))
    ring = [(cx + (R + 0.006) * math.cos(a), cy + (R + 0.006) * math.sin(a), z0 + 0.002)
            for a in np.linspace(0, 2 * math.pi, 25)]
    mesh.tube(silver, ring, [0.011] * len(ring), sides=6)
    for a in np.linspace(math.pi / 2, math.pi / 2 + 2 * math.pi, 6, endpoint=False):
        mesh.rock(opal, 0.0105, int(a * 7), T(cx + (R + 0.006) * math.cos(a), cy + (R + 0.006) * math.sin(a), z0 + 0.012),
                  squash=1.0)


def em_tower(mesh, zf):
    """Tower: a raised iron keep with battlements, flanking turrets and a dark gate."""
    W = 8
    t = np.zeros((W, W, 3), np.uint8)
    for j in range(W):
        for i in range(W):
            mortar = j % 4 == 3 or (i + (4 if (j // 4) % 2 else 0)) % 8 == 7
            t[j, i] = hexc('#3c3e4a') if mortar else hexc(['#7c7e8c', '#868896', '#70727e'][(i * 7 + j * 3) % 3])
    stone = Material('tower_iron', to_img(t), rough=0.55, metal=0.4)
    dark = _m('tower_gate', ['#141218', '#1c1820'], [60, 40], 57)
    gold = _m('tower_brass', ['#b8944e', '#d4b062'], [60, 40], 58, rough=0.35, metal=0.7)
    cy = -0.02
    Z = lambda x, y: zf(x, y)
    def block(x, y, w, h, d, mat=stone):
        mesh.box(mat, (w, h, d), T(x, y, Z(x, y) + d / 2 - 0.004))
    block(0, cy, 0.1, 0.13, 0.026)                                       # the keep
    for x in (-0.034, 0.0, 0.034):
        block(x, cy + 0.077, 0.022, 0.024, 0.026)                         # merlons
    for s in (-1, 1):
        block(s * 0.07, cy + 0.01, 0.042, 0.19, 0.034)                    # turrets
        block(s * 0.07, cy + 0.113, 0.05, 0.018, 0.038)                   # turret parapet
        block(s * 0.07, cy + 0.04, 0.012, 0.03, 0.038, dark)              # arrow slit
    block(0, cy - 0.04, 0.036, 0.05, 0.03, dark)                          # the gate
    gx, gy = 0.0, cy - 0.015
    arch = [(gx + 0.018 * math.cos(a), gy + 0.018 * math.sin(a), Z(gx, gy) + 0.0265) for a in np.linspace(0, math.pi, 7)]
    mesh.ppoly(dark, [(gx, gy, arch[0][2])] + arch)                     # its round top
    mesh.tube(gold, [(-0.1, cy - 0.072, Z(0, cy) + 0.02), (0.1, cy - 0.072, Z(0, cy) + 0.02)], [0.006, 0.006], sides=6)


EMBLEMS = {'bash': em_ram, 'parry': em_duelist, 'reflect': em_mirror, 'bulwark': em_tower}


FACES = ('oak', 'iron', 'hide', 'crystal')
RIMS = ('bronze', 'iron', 'spiked', 'wide')
EMBLEM_TYPES = ('bash', 'parry', 'reflect', 'bulwark')


def main():
    """Writes the parts the game puts together (shield_face_*, shield_rim_*, shield_emblem_*)."""
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'shield')
    os.makedirs(out, exist_ok=True)
    for f in FACES:
        write_glb(os.path.join(out, f'shield_face_{f}.glb'), face_part(f), [])
    for r in RIMS:
        write_glb(os.path.join(out, f'shield_rim_{r}.glb'), rim_part(r), [])
    for e in EMBLEM_TYPES:
        write_glb(os.path.join(out, f'shield_emblem_{e}.glb'), emblem_part(e), [])
    print(len(FACES) + len(RIMS) + len(EMBLEM_TYPES), 'parts')


if __name__ == '__main__':
    main()
