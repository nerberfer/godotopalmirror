"""First-person hands, one pair per class, in the 3D enemy style (low-poly, pixel-textured, black-outlined), after
the armoured hands of medieval melee games: chunky, readable shapes with plates, straps and wraps.

  guardian  - steel plate gauntlet: articulated finger lames, a knuckle ridge, an hourglass cuff with a brass
              edge, mail at the wrist and a padded sleeve
  grappler  - fingerless leather brawler's glove: studded knuckle strap, bare fingertips, cloth wrist wraps,
              a laced leather bracer and a rolled linen sleeve
  arcanist  - bare hand with a cloth palm wrap and a gold ring, beaded bracelet, a wide robe sleeve with a gold
              trim band

Hand space: the grip runs along +Y through the origin (thumb end), knuckles forward (+Z), back of the hand +X,
wrist and forearm back toward -Z (and a little down). As built that is a left hand; mirror=True gives the right.

Run: python3 hands_rig.py OUT_DIR   (writes hand_<class>_r.glb and hand_<class>_l.glb)"""
import math
import os
import sys

import numpy as np

import glb_kit
from glb_kit import Material, Mesh, Node, T, write_glb, to_img, hexc

HI = 8                         # texture detail: each texture is drawn HI times finer than its pattern's design size
glb_kit.PX_PER_M = 120.0 * HI  # hands sit right in front of the camera: smooth, finely drawn textures (filtered,
                               # not pixelated), the same pattern scale as before
OUT = 0.0035
RG = 0.027                     # grip radius (a haft)
FT = 0.021                     # finger thickness


def _fbm(h, w, seed, feat, octaves=3, aniso=(1.0, 1.0)):
    """Tileable smooth noise in 0..1: white noise low-passed in the frequency domain, a few octaves. feat: the
    blob size in px; aniso stretches it (x, y), e.g. (0.15, 4) for brushed streaks running down the texture."""
    rng = np.random.default_rng(seed)
    fy, fx = np.fft.fftfreq(h)[:, None], np.fft.fftfreq(w)[None, :]
    out = np.zeros((h, w))
    for o in range(octaves):
        f = feat / 2 ** o
        sig = np.exp(-((fx * f * aniso[0]) ** 2 + (fy * f * aniso[1]) ** 2) * 2.0)
        n = np.real(np.fft.ifft2(np.fft.fft2(rng.standard_normal((h, w))) * sig))
        out += n / (n.std() + 1e-9) * 0.5 ** o
    out -= out.min()
    return out / (out.max() + 1e-9)


def _ramp(t, colors, weights=None):
    """Map 0..1 noise onto a palette, darkest to lightest, each colour taking an equal share of the texels."""
    cols = sorted((hexc(c).astype(float) for c in colors), key=lambda c: c @ (0.3, 0.59, 0.11))
    if len(cols) == 1:
        return np.broadcast_to(cols[0], t.shape + (3,)).copy()
    q = np.quantile(t, np.linspace(0.0, 1.0, len(cols)))
    return np.stack([np.interp(t, q, [c[k] for c in cols]) for k in range(3)], -1)


def _grain(a, seed, amt=6.0):
    """Fine per-texel grain so flat areas aren't plastic."""
    rng = np.random.default_rng(seed + 999)
    return np.clip(a + rng.normal(0, amt, a.shape[:2])[..., None], 0, 255)


def _mat(name, colors, weights, seed, size=16, cluster=1, **kw):
    """A softly mottled material (leather, cloth, skin, brass): the palette blended through smooth noise."""
    return Material(name, _soft_img(colors, seed, size, cluster), **kw)


def _soft_img(colors, seed, size=16, cluster=1):
    n = size * HI
    t = _fbm(n, n, seed, feat=max(3.0, cluster * HI * 0.9))
    return to_img(_grain(_ramp(t, colors), seed).astype(np.uint8))


def _mail(name):
    """Riveted mail: staggered rows of small round rings on a dark ground, lit from above."""
    n = 8 * HI
    a = np.zeros((n, n, 3)); a[:] = hexc('#24262e')
    yy, xx = np.mgrid[0:n, 0:n] + 0.5
    cell = 2 * HI                                    # a ring every 2 design px
    for row in range(-1, n // cell + 2):
        for col in range(-1, n // cell + 2):
            cx = (col + 0.5 * (row % 2)) * cell; cy = row * cell * 0.8
            dx = (xx - cx + n / 2) % n - n / 2; dy = (yy - cy + n / 2) % n - n / 2
            r = np.hypot(dx, dy)
            k = np.clip(1.0 - np.abs(r - cell * 0.42) / (cell * 0.14), 0, 1)
            lit = 0.65 + 0.35 * np.clip(-dy / (cell * 0.5), -1, 1)
            c = hexc('#9a9ca8') * lit[..., None]
            a = a * (1 - k[..., None]) + c * k[..., None]
    return Material(name, to_img(_grain(a, 7, 4).astype(np.uint8)), rough=0.5, metal=0.5)


def _bands(name, cols, seed, w=8, h=8):
    """Horizontal stripes (wraps, lacing, trim): soft-edged, with a faint weave and wear."""
    W, Hh = w * HI, h * HI
    y = (np.arange(Hh) + 0.5) / HI
    pal = np.array([hexc(cols[j % len(cols)]) for j in range(h)], float)
    j0 = np.floor(y - 0.5).astype(int) % h; j1 = (j0 + 1) % h
    f = np.clip((y - 0.5 - np.floor(y - 0.5) - 0.35) / 0.3, 0, 1)
    row = pal[j0] * (1 - f[:, None]) + pal[j1] * f[:, None]
    a = np.repeat(row[:, None, :], W, 1)
    weave = 0.92 + 0.08 * np.sin(np.arange(W) * math.pi / 2)[None, :]
    wear = 0.85 + 0.15 * _fbm(Hh, W, seed, HI * 1.5)
    return Material(name, to_img(_grain(a * (weave * wear)[..., None], seed, 4).astype(np.uint8)), rough=0.9)


def _frame(d, up=(0, 1.0, 0)):
    d = np.asarray(d, float); d = d / np.linalg.norm(d)
    u = np.cross(d, up); u /= np.linalg.norm(u); v = np.cross(u, d)
    return d, u, v


def _seg(m, mat, a, b, wy, t, up=(0, 1, 0), pad=0.0, rounded=False):
    """A box from a to b (plus pad past each end), wy tall along `up` and t thick; rounded: a 6-sided tube
    with a knuckle bulge at each end instead (bare or gloved fingers)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    x = b - a; L = np.linalg.norm(x); x /= L
    if rounded:
        r = (wy + t) / 4
        a0, b0 = a - x * pad, b + x * pad
        m.tube(mat, [a0, a0 + x * r * 0.5, (a0 + b0) / 2, b0 - x * r * 0.5, b0],
               [r * 0.75, r * 1.08, r * 0.96, r * 1.05, r * 0.7], sides=6)
        return
    y = np.asarray(up, float); y = y - x * np.dot(x, y); y /= np.linalg.norm(y)
    z = np.cross(x, y)
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = x, y, z, (a + b) / 2
    m.box(mat, (L + 2 * pad, wy, t), mm)


def _along(d, p0):
    """Matrix whose +Y runs along d, origin p0 (for lathes along the forearm)."""
    d, u, v = _frame(d)
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = u, d, v, p0
    return mm


# index, middle, ring, little: y of the finger's centre line, its thickness, the lengths of its three segments,
# the knuckle's angle round the grip (deg from the back of the hand, +X, toward the front, +Z) and its distance
# from the grip's axis, the radius the finger wraps at, and how far it drifts in y as it curls (fingers converge)
FINGERS = (
    (0.0325, 0.0215, (0.065, 0.038, 0.030), 30, 0.050, 0.039, -0.0015),
    (0.0100, 0.0225, (0.072, 0.045, 0.031), 26, 0.053, 0.040, 0.0),
    (-0.0125, 0.0210, (0.067, 0.042, 0.030), 33, 0.050, 0.039, 0.001),
    (-0.0330, 0.0178, (0.053, 0.030, 0.027), 46, 0.046, 0.035, 0.0025),
)


def _wrap(p0, L, R):
    """The next joint: distance L from p0 (in the XZ plane round the grip), at radius R, further round."""
    r0 = math.hypot(p0[0], p0[2]); a0 = math.atan2(p0[2], p0[0])
    c = (r0 * r0 + R * R - L * L) / (2 * r0 * R)
    return a0 + math.acos(max(-1.0, min(1.0, c)))


def _bone(m, mat, a, b, ra, rb, knuckle=1.1, sides=7):
    """A finger segment: tapered from ra to rb with a knuckle swell at its base."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    x = b - a; L = np.linalg.norm(x); x /= L
    m.tube(mat, [a - x * ra * 0.45, a + x * L * 0.18, a + x * L * 0.6, b, b + x * rb * 0.35],
           [ra * 0.8, ra * knuckle, (ra + rb) / 2, rb, rb * 0.55], sides=sides)


def _fingers(m, seg_mats, scale=(1.0, 1.0, 1.0), rounded=None):
    """Four fingers curled round the grip, each with its own length, thickness, knuckle position and curl (the
    middle finger longest and its knuckle proudest, the little finger short, set back and curled tighter).
    seg_mats: materials for (proximal, middle, distal); scale thickens each segment (plates over a glove).
    Returns each finger's joints [(mcp, pip, dip, tip, thickness)]."""
    out = []
    for y, wy, (lp, lm, ld), a0, r0, R, dy in FINGERS:
        a0 = math.radians(a0)
        mcp = np.array([r0 * math.cos(a0), y, r0 * math.sin(a0)])
        pts = [mcp]
        for k, L in enumerate((lp, lm, ld)):
            rr = R - 0.003 * (k == 2)
            ang = min(_wrap(pts[-1], L, rr), math.radians(300))
            pts.append(np.array([rr * math.cos(ang), y + dy * (k + 1), rr * math.sin(ang)]))
        r = wy / 2
        _bone(m, seg_mats[0], pts[0], pts[1], r * scale[0], r * 0.94 * scale[0], knuckle=1.18)
        _bone(m, seg_mats[1], pts[1], pts[2], r * 0.94 * scale[1], r * 0.86 * scale[1])
        _bone(m, seg_mats[2], pts[2], pts[3], r * 0.86 * scale[2], r * 0.7 * scale[2], knuckle=1.04)
        out.append((*pts, wy))
    return out


def _thumb(m, mats, s=1.0, rounded=None, pad_mat=None):
    """The thumb: the fleshy pad at its root, then two segments laid over the index finger."""
    if pad_mat is not None:
        m.ellipsoid(pad_mat, 0.017 * s, 0.022 * s, 0.02 * s, segs=8, rings=5, m=T(RG + 0.012, 0.02, -0.03))
    th = [np.array(p) for p in ((RG + 0.016, 0.03, -0.04), (0.012, 0.05, -0.046), (-0.016, 0.053, -0.036),
                                (-0.037, 0.047, -0.013))]
    _bone(m, mats[0], th[0], th[1], 0.0135 * s, 0.0125 * s, knuckle=1.05)
    _bone(m, mats[0], th[1], th[2], 0.0125 * s, 0.011 * s, knuckle=1.12)
    _bone(m, mats[1], th[2], th[3], 0.011 * s, 0.0078 * s, knuckle=1.08)


def _palm(m, mat, grow=1.0, lift=0.0):
    """The body of the hand: a domed, tapering block from the wrist (-Z) to the knuckles (+Z), on the +X side of
    the grip, wider across the knuckles than at the wrist. grow/lift: a plate shell over it."""
    n = 16
    ang = np.linspace(0, 2 * math.pi, n, endpoint=False)
    # a rounded rectangle (superellipse) in (width, thickness)
    shape = np.c_[np.sign(np.cos(ang)) * np.abs(np.cos(ang)) ** 0.75, -np.sign(np.sin(ang)) * np.abs(np.sin(ang)) ** 0.75]
    lv = [(-0.052, 0.033, 0.016, -0.004, RG + 0.016), (-0.024, 0.04, 0.0185, -0.002, RG + 0.018),
          (0.008, 0.0455, 0.0185, 0.0, RG + 0.017), (0.034, 0.0465, 0.016, 0.0, RG + 0.014)]
    lv = [(z, hw * grow, ht * grow, oy, ox + lift) for z, hw, ht, oy, ox in lv]
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2] = (0, 1, 0), (0, 0, 1), (1, 0, 0)
    m.loft(mat, shape, lv, mm)


def _limb(m, mat, w, d, s0, s1, r0, r1, seed, folds=0.0, flat=0.86, bulge=0.0, n=8, sides=14, mid=None):
    """A sculpted forearm or sleeve along d from s0 to s1 (distances from w): an oval section (flattened side to
    side), tapering r0 to r1, swelling by `bulge` in the middle (muscle or puffed cloth), and creased by `folds`:
    soft ridges at random angles that wander along the length, like cloth bunching."""
    rng = np.random.default_rng(seed)
    d, u, v = _frame(d)
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    nf = 5
    fa = rng.uniform(0, 2 * math.pi, nf); fw = rng.uniform(0.25, 0.55, nf); fs = rng.uniform(-1.5, 1.5, nf)
    fp = rng.uniform(0, 2 * math.pi, nf)
    rings, ss = [], np.linspace(s0, s1, n + 1)
    angs = np.linspace(0, 2 * math.pi, sides, endpoint=False)
    for i, sv in enumerate(ss):
        t = i / n
        rr = r0 + (r1 - r0) * t + bulge * math.sin(math.pi * t)
        if mid is not None:
            rr += mid(t)
        ring = []
        for a in angs:
            k = 1.0
            for j in range(nf):
                da = math.atan2(math.sin(a - fa[j] - fs[j] * t), math.cos(a - fa[j] - fs[j] * t))
                k += folds * math.exp(-(da / fw[j]) ** 2) * (0.6 + 0.4 * math.sin(fp[j] + 9 * t))
            ring.append(w + d * sv + rr * k * (math.cos(a) * back + flat * math.sin(a) * side))
        rings.append(ring)
    circ = 2 * math.pi * max(r0, r1)
    for i in range(n):
        v0, v1 = -ss[i] * glb_kit.PX_PER_M / mat.th, -ss[i + 1] * glb_kit.PX_PER_M / mat.th
        for j in range(sides):
            j2 = (j + 1) % sides
            u0 = j / sides * circ * glb_kit.PX_PER_M / mat.tw; u1 = (j + 1) / sides * circ * glb_kit.PX_PER_M / mat.tw
            m.quad(mat, rings[i][j], rings[i][j2], rings[i + 1][j2], rings[i + 1][j], (u0, v0), (u1, v0), (u1, v1),
                   (u0, v1))
    return back, side


def _strap(m, mat, buckle, w, d, s, r, width=0.016, flat=0.88):
    """A strap round the limb at distance s, with a buckle and its tongue on the back."""
    d_, u, v = _frame(d)
    back = v if v[0] > 0 else -v
    side = np.cross(d_, back)
    # an oval band that hugs the limb (flattened side to side like it), not a round hoop standing off it
    ang = np.linspace(0, 2 * math.pi, 17)
    rings = [[w + d_ * sv + r * (math.cos(a) * back + flat * math.sin(a) * side) for a in ang] for sv in (s, s + width)]
    circ = 2 * math.pi * r * (1 + flat) / 2
    for j in range(16):
        u0 = j / 16 * circ * glb_kit.PX_PER_M / mat.tw; u1 = (j + 1) / 16 * circ * glb_kit.PX_PER_M / mat.tw
        v1 = -width * glb_kit.PX_PER_M / mat.th
        m.quad(mat, rings[0][j], rings[0][j + 1], rings[1][j + 1], rings[1][j], (u0, 0), (u1, 0), (u1, v1), (u0, v1))
    bp = w + d_ * (s + width / 2) + back * (r + 0.002)
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = side, d_, back, bp
    m.box(buckle, (0.02, width + 0.008, 0.004), mm)
    mm[:3, 3] = bp + back * 0.003
    m.box(mat, (0.011, width - 0.004, 0.003), mm)
    tail = [bp + side * 0.01, bp + side * 0.024 - back * 0.004, bp + side * 0.032 - back * 0.012]
    m.tube(mat, tail, [0.0035] * 3, sides=4)


ARM_D = np.array([0.18, -0.42, -1.0]) / np.linalg.norm([0.18, -0.42, -1.0])
WRIST = np.array([0.03, -0.006, -0.04])
WRIST_CUT = 0.012   # m along the arm from WRIST: past this it's the forearm (a separate node)


def _steel(name, seed, size=16, light='#b4b8c4', mid='#9a9eac', dark='#6a6e7c', grime='#3e3a38', **kw):  # noqa
    """Worn plate steel: soft brushed streaks down the plate, a few fine bright scratches, grime in soft blotches."""
    n = size * HI
    rng = np.random.default_rng(seed)
    t = _fbm(n, n, seed, feat=HI * 2.5, aniso=(0.35, 4.0))
    a = _ramp(t, [dark, mid, light], [8, 60, 32])
    for _ in range(size // 2):                                                   # scratches
        y0, x0 = rng.integers(0, n, 2); L = rng.integers(2 * HI, 5 * HI); sl = rng.uniform(-0.3, 0.3)
        for i in range(L):
            yy, xx = int(y0 + i * sl) % n, (x0 + i) % n
            a[yy, xx] = a[yy, xx] * 0.4 + hexc('#dce0e8') * 0.6
    g = _fbm(n, n, seed + 5, feat=HI * 2.0)
    k = np.clip((g - 0.78) / 0.12, 0, 1)[..., None] * 0.7                        # grime
    a = a * (1 - k) + hexc(grime) * k
    kw.setdefault('rough', 0.45); kw.setdefault('metal', 0.65)       # satin, so the plate never flares white
    return Material(name, to_img(_grain(a, seed, 3).astype(np.uint8)), **kw)


def _quilt(name, base, line, seed, size=8):
    """Diamond-quilted padding: stitched seams, each diamond puffed (lighter in the middle)."""
    n = size * HI
    yy, xx = (np.mgrid[0:n, 0:n] + 0.5) / HI
    d1 = np.abs(((xx + yy) % size) - size / 2); d2 = np.abs(((xx - yy) % size) - size / 2)
    edge = size / 2 - np.maximum(d1, d2)              # 0 on a seam, larger toward a diamond's middle
    puff = np.clip(np.minimum(size / 2 - d1, size / 2 - d2) / (size / 4), 0, 1)
    b, l = hexc(base).astype(float), hexc(line).astype(float)
    a = b[None, None] * (0.8 + 0.3 * np.sqrt(puff))[..., None]
    seam = np.clip(1 - (size / 2 - np.maximum(d1, d2)) / 0.45, 0, 1)
    seam = np.clip(1 - np.minimum(size / 2 - d1, size / 2 - d2) / 0.4, 0, 1)
    a = a * (1 - seam[..., None]) + l * seam[..., None]
    a = a * (0.9 + 0.1 * _fbm(n, n, seed, HI * 2))[..., None]
    return Material(name, to_img(_grain(a, seed, 4).astype(np.uint8)), rough=0.95)


def guardian(m, left=True):
    """The Guardian's plate gauntlet, in the manner of late-medieval hourglass gauntlets: articulated finger lames
    over mail, a domed metacarpal plate with a brass-edged border and a ridge of knuckle bosses, three wrist lames,
    a fluted hourglass cuff with a rolled brass rim and a medallion, a fringe of mail, and a red quilted gambeson."""
    steel = _steel('plate_steel', 11)
    steel_dk = _steel('plate_steel_dark', 12, light='#8a8e9c', mid='#6e7282', dark='#50525e')
    brass = _mat('plate_brass', ['#b8944e', '#d4b062', '#8a6c38', '#e4c478'], [45, 25, 20, 10], 14, size=8, rough=0.3,
                 metal=0.8)
    leather = _mat('plate_leather', ['#3a2a26', '#46322c', '#2e2220'], [45, 35, 20], 13, rough=0.85)
    mail = _mail('plate_mail')
    gamb = _quilt('gambeson_red', '#5e2224', '#3a1416', 16)
    # under the plates: a leather glove, mail showing between the lames
    _palm(m, leather)
    joints = _fingers(m, (steel, steel_dk, steel_dk), scale=(1.16, 1.12, 1.08))
    _thumb(m, (steel, steel_dk), 1.12, pad_mat=leather)
    # the metacarpal plate: a shell bent round the back of the hand (centre and two bevelled sides)
    _palm(m, steel, grow=1.1, lift=0.003)
    # its brass-edged border and a central ridge
    m.tube(brass, [(RG + 0.04, -0.05, 0.024), (RG + 0.04, 0.05, 0.024)], [0.0035, 0.0035], sides=5)
    m.tube(brass, [(RG + 0.04, -0.04, -0.05), (RG + 0.04, 0.04, -0.05)], [0.0035, 0.0035], sides=5)
    m.tube(steel, [(RG + 0.042, 0.0, -0.046), (RG + 0.043, 0.0, 0.02)], [0.0045, 0.004], sides=4)
    # knuckle plate with a boss over each knuckle
    m.tube(steel, [(RG + 0.03, -0.044, 0.024), (RG + 0.034, 0.0, 0.03), (RG + 0.03, 0.046, 0.026)], [0.011, 0.013, 0.011], sides=7)
    for mcp, *_rest in joints:
        out = np.array([mcp[0], 0, mcp[2]]); out /= np.linalg.norm(out)
        p = mcp + out * 0.009
        m.ellipsoid(steel, 0.0085, 0.0085, 0.0085, segs=6, rings=4, m=T(*p))
    for y in (-0.04, 0.04):
        m.rock(brass, 0.004, 15, T(RG + 0.042, y, -0.012), squash=1.0)
    # wrist lames, overlapping toward the cuff
    w = WRIST
    d, u, v = _frame(ARM_D)
    for k in range(3):
        a0 = w + d * (0.0 + 0.017 * k)
        m.tube(steel if k % 2 == 0 else steel_dk, [a0, a0 + d * 0.019], [0.038 + 0.003 * k, 0.041 + 0.003 * k], sides=10)
    # the fluted hourglass cuff
    s0 = 0.05
    N = 16
    ang = np.linspace(0, 2 * math.pi, N, endpoint=False)
    flute = np.array([1.0 if k % 2 == 0 else 0.92 for k in range(N)])
    shape = np.c_[np.cos(ang) * flute, -np.sin(ang) * flute]
    lv = [(s0, 0.047, 0.047), (s0 + 0.04, 0.052, 0.052), (s0 + 0.085, 0.068, 0.068), (s0 + 0.11, 0.079, 0.079)]
    m.loft(steel, shape, lv, _along(ARM_D, w), cap_bottom=False, cap_top=False)
    m.lathe(brass, [(0.08, s0 + 0.105), (0.086, s0 + 0.112), (0.084, s0 + 0.12), (0.078, s0 + 0.122)], 12,
            _along(ARM_D, w), cap_bottom=False, cap_top=False)                                    # rolled rim
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    for a_ in np.linspace(0, 2 * math.pi, 8, endpoint=False):
        p = w + d * (s0 + 0.098) + 0.074 * (math.cos(a_) * back + math.sin(a_) * side)
        m.rock(brass, 0.0045, 31, T(*p), squash=1.0)
    med = w + d * (s0 + 0.06) + back * 0.058                                                      # the medallion
    m.lathe(brass, [(0.019, 0.0), (0.017, 0.005), (0.006, 0.008)], 10, _along(back, med), cap_bottom=False)
    m.tube(steel_dk, [med + back * 0.007 - side * 0.01, med + back * 0.007 + side * 0.01], [0.003, 0.003], sides=4)
    m.tube(steel_dk, [med + back * 0.007 - d * 0.01, med + back * 0.007 + d * 0.01], [0.003, 0.003], sides=4)
    # mail fringe out of the cuff and a band of quilted gambeson before the vambrace
    m.tube(mail, [w + d * (s0 - 0.01), w + d * (s0 + 0.09), w + d * (s0 + 0.17)], [0.044, 0.058, 0.06], sides=12)
    _limb(m, gamb, w, ARM_D, s0 + 0.15, s0 + 0.22, 0.059, 0.061, 101, folds=0.12, bulge=0.006, n=4)
    # the vambrace: a closed tube of two hinged plates, the upper ridged and brass-edged, riveted and strapped
    vb = _steel('vambrace_steel', 17, double=True)
    vb_dk = _steel('vambrace_under', 18, light='#8a8e9c', mid='#6e7282', dark='#50525e', double=True)
    v0, v1, arc = s0 + 0.2, 0.56, math.radians(105)
    angs = np.linspace(-arc, 2 * math.pi - arc, 19)
    rows = []
    for k in range(11):
        t = k / 10
        sv = v0 + (v1 - v0) * t
        rr = 0.062 + 0.012 * t + 0.005 * math.sin(math.pi * t)          # follows the swell of the forearm
        rows.append([w + d * sv + rr * (math.cos(a_) * back + 0.88 * math.sin(a_) * side) for a_ in angs])
    for k in range(10):
        for j in range(18):
            mat = vb if j < 9 else vb_dk
            m.ptri(mat, rows[k][j], rows[k][j + 1], rows[k + 1][j + 1])
            m.ptri(mat, rows[k][j], rows[k + 1][j + 1], rows[k + 1][j])
    lift = lambda p, h: p + (p - (w + d * np.dot(p - w, d))) / np.linalg.norm(p - (w + d * np.dot(p - w, d))) * h
    m.tube(steel, [lift(r_[4], 0.004) for r_ in rows], [0.005] * 11, sides=4)                  # the ridge
    for j in (0, 9):                                                                              # hinge lines
        m.tube(brass, [lift(r_[j], 0.002) for r_ in rows], [0.0038] * 11, sides=5)
        for k in (1, 3, 5, 7, 9):
            m.rock(brass, 0.0046, 40 + k, T(*lift(rows[k][j], 0.004)), squash=1.0)
    for k in (0, 10):                                                                             # rolled ends
        m.tube(brass, [lift(p, 0.002) for p in rows[k]], [0.0042] * 19, sides=5)
    for sv in (v0 + 0.08, v1 - 0.1):
        t = (sv - v0) / (v1 - v0)
        _strap(m, leather, brass, w, ARM_D, sv, (0.062 + 0.012 * t + 0.005 * math.sin(math.pi * t)) + 0.0025)
    # an etched band of brass round the middle of the upper plate
    em = [lift(p, 0.003) for p in rows[5][1:8]]
    m.tube(brass, em, [0.0055] * len(em), sides=4)
    # the gambeson sleeve beyond, puffed and creased, and the couter on the elbow
    _limb(m, gamb, w, ARM_D, v1 - 0.02, 1.1, 0.07, 0.074, 102, folds=0.14, bulge=0.008, n=12,
          mid=lambda t: 0.004 * math.sin(t * 30))
    ep = w + d * 0.66 + back * 0.062
    m.lathe(steel, [(0.052, 0.0), (0.048, 0.016), (0.032, 0.03), (0.005, 0.036)], 10, _along(back, ep), cap_bottom=False)
    m.lathe(brass, [(0.054, -0.002), (0.056, 0.004)], 10, _along(back, ep), cap_bottom=False, cap_top=False)
    m.tube(brass, [ep + back * 0.034, ep + back * 0.042], [0.006, 0.003], sides=6)


def _rot_z(deg):
    c, s_ = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return np.array([[c, -s_, 0, 0], [s_, c, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1.0]])


def _rot_axis_x2y():
    """Turns a lathe's +Y axis to +X (bosses standing off the back of the hand)."""
    return np.array([[0, 1, 0, 0], [-1, 0, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1.0]])


def _rust(name, seed, base=('#3e322e', '#4a3a32', '#2e2624'), rust=('#7a4424', '#9a5a2a', '#5a3420'), amount=0.28,
          size=16, **kw):
    """Dark iron eaten by orange rust in soft-edged blotches."""
    n = size * HI
    a = _ramp(_fbm(n, n, seed, HI * 1.2), list(base), [45, 35, 20])
    r = _ramp(_fbm(n, n, seed + 1, HI * 0.8), list(rust), [45, 35, 20])
    blot = _fbm(n, n, seed + 2, HI * 1.2)
    thr = np.quantile(blot, amount)
    k = np.clip((thr - blot) / 0.05 + 0.5, 0, 1)[..., None]
    a = a * (1 - k) + r * k
    kw.setdefault('rough', 0.6); kw.setdefault('metal', 0.45)
    return Material(name, to_img(_grain(a, seed).astype(np.uint8)), **kw)


def _link(m, mat, p, d, w, r, turn):
    """One chain link at p: an oval loop along d, turned 0 or 90 degrees about d."""
    d = np.asarray(d, float); d /= np.linalg.norm(d)
    u = np.cross(d, (0, 1.0, 0) if abs(d[1]) < 0.9 else (1.0, 0, 0)); u /= np.linalg.norm(u)
    v = np.cross(d, u)
    side = v if turn else u
    pts = [p + d * (w * math.cos(t)) + side * (w * 0.55 * math.sin(t)) for t in np.linspace(0, 2 * math.pi, 9)]
    m.tube(mat, pts, [r] * len(pts), sides=4)


def _chain(m, mat, a, b, sag, n):
    """A hanging chain from a to b, sagging by `sag` (down = -Y)."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    pts = [a + (b - a) * t + np.array([0, -sag * 4 * t * (1 - t), 0]) for t in np.linspace(0, 1, n + 1)]
    for k in range(n):
        p, q = pts[k], pts[k + 1]
        _link(m, mat, (p + q) / 2, q - p, np.linalg.norm(q - p) * 0.62, 0.0022, k % 2)


def _bolt(m, mat, p, axis, r=0.006, h=0.008):
    """A hex bolt head standing on `axis`, with a stub of thread."""
    p = np.asarray(p, float); axis = np.asarray(axis, float); axis /= np.linalg.norm(axis)
    m.tube(mat, [p, p + axis * h], [r, r], sides=6)
    m.tube(mat, [p + axis * h, p + axis * (h + 0.006)], [r * 0.45, r * 0.4], sides=5)


def _hook(m, steel, rust, brass, base, fwd, up):
    """The grappling hook, docked: a threaded shaft forward from `base`, a riveted hub, and two curved claws
    sweeping out (±up) and back, steel-tipped."""
    base, fwd, up = (np.asarray(v, float) for v in (base, fwd, up))
    side = np.cross(fwd, up)
    hub = base + fwd * 0.075
    m.tube(rust, [base - fwd * 0.012, base + fwd * 0.01], [0.0085, 0.0085], sides=6)                     # socket
    for k in range(5):                                                                              # thread
        q = base + fwd * (0.012 + 0.011 * k)
        m.tube(brass, [q, q + fwd * 0.007], [0.0062, 0.0062], sides=6)
    m.tube(rust, [base, hub], [0.0045, 0.0045], sides=6)
    m.tube(rust, [hub - fwd * 0.01, hub + fwd * 0.012], [0.013, 0.012], sides=8)                      # hub
    m.tube(brass, [hub + side * 0.012, hub + side * 0.018], [0.007, 0.006], sides=8)                  # its lens
    m.tube(steel, [hub + side * 0.018, hub + side * 0.0205], [0.0045, 0.002], sides=6)
    for s in (-1, 1):
        pts, rad = [], []
        for k in range(9):
            t = k / 8
            a = math.radians(5 + 150 * t)                     # sweeps out, then curls back toward the wrist
            rr = 0.062 * (0.25 + 0.75 * math.sin(math.radians(25 + 155 * t * 0.9)))
            pts.append(hub + fwd * (0.02 * math.cos(a) * 1.8 - 0.01 * t) + up * s * (rr + 0.01))
            rad.append(0.011 * (1 - t) + 0.0014)
        # bend the tips back toward the wrist so the claws read as hooks
        pts = [p - fwd * (0.07 * max(0.0, (k / 8) - 0.35) ** 1.6) for k, p in enumerate(pts)]
        m.tube(rust, pts[:7], rad[:7], sides=5)
        m.tube(steel, pts[6:], rad[6:], sides=4)                                                    # bright edge
        for k in (2, 4):                                                                            # rivets
            m.rock(brass, 0.0035, 60 + k, T(*(pts[k] + side * 0.007)), squash=1.0)
    return base


def grappler(m, left=True):
    """The Grappler's rusted winch gauntlet (left hand): a riveted leather glove with iron plates on the back,
    a caged copper coil drum on the forearm with a tension rail and spring, a big hub bolt, a torn leather cuff
    with buckled straps and a hanging chain, and the hook docked over the knuckles, its cable running back to the
    drum. The right hand wears the matching glove and cuff without the launcher."""
    leather = _mat('grip_leather', ['#2e2220', '#3a2a26', '#46322c', '#241a18'], [35, 30, 20, 15], 21, rough=0.75)
    leather_r = _rust('worn_leather', 28, base=('#2e2220', '#3a2a26', '#241a18'),
                      rust=('#6a3a22', '#7a4424', '#4a2c1e'), amount=0.22, rough=0.8, metal=0.0)
    iron = _rust('rust_iron', 29)
    iron2 = _rust('rust_iron_heavy', 30, amount=0.55)
    steel = _mat('hook_edge', ['#c8ccd4', '#a8acb6', '#e0e4ea'], [50, 30, 20], 31, size=4, rough=0.2, metal=0.9)
    brass = _rust('rust_brass', 32, base=('#a8884a', '#c8a85a', '#806838'), rust=('#6a4a24', '#5a3a1e', '#7a5428'),
                  amount=0.3, rough=0.35, metal=0.7)
    coil = _bands('copper_coil', ['#c87c3e', '#8a4e26', '#d89050', '#6a3a1e'], 33, h=4)
    cloth = _mat('sleeve_cloth', ['#3a302c', '#2e2624', '#463a34'], [45, 35, 20], 34, cluster=2, rough=0.95)
    strap = _mat('strap', ['#1e1614', '#2a1e1a', '#16100e'], [50, 30, 20], 35, rough=0.8)
    cable = _mat('cable', ['#d4a050', '#b88a40'], [60, 40], 36, size=4, rough=0.3, metal=0.7)

    # the glove: dark leather fingers with a rivet on every proximal segment
    _palm(m, leather_r)
    joints = _fingers(m, (leather_r, leather, leather), scale=(1.06, 1.02, 1.0))
    _thumb(m, (leather_r, leather), pad_mat=leather)
    for k, (mcp, pip, *_r) in enumerate(joints):                         # a rivet on each proximal segment
        mid = (mcp + pip) / 2
        out = np.array([mid[0], 0, mid[2]]); out /= np.linalg.norm(out)
        m.rock(brass, 0.0042, 70 + k, T(*(mid + out * 0.0105)), squash=1.0)
    # the back of the hand: three riveted iron lames stepping up to the knuckles, two hex bolts on top
    for k, z in enumerate((-0.03, -0.006, 0.018)):
        m.box(iron if k != 1 else iron2, (0.012, 0.094 - 0.004 * k, 0.026), T(RG + 0.038 + 0.002 * k, 0.0, z))
        for y in (-0.04, 0.04):
            m.rock(brass, 0.0035, 80 + k, T(RG + 0.046 + 0.002 * k, y, z), squash=1.0)
    m.tube(iron, [(RG + 0.03, -0.044, 0.024), (RG + 0.034, 0.0, 0.03), (RG + 0.03, 0.046, 0.026)], [0.009, 0.011, 0.009], sides=7)  # knuckle bar
    if not left:
        for y in (-0.02, 0.02):
            _bolt(m, brass, (RG + 0.052, y, -0.006), (1, 0, 0))
    w = WRIST
    d, u, v = _frame(ARM_D)
    # u is sideways (thumb side / little-finger side), v the back of the forearm; pick the side facing +X
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    ring = lambda s, r: [w + d * s + r * (math.cos(a) * back + math.sin(a) * side) for a in np.linspace(0, 2 * math.pi, 13)]
    # wrist band
    m.tube(leather_r, [w - d * 0.004, w + d * 0.04], [0.039, 0.041], sides=8)
    for a in np.linspace(0, 2 * math.pi, 5, endpoint=False):
        m.rock(brass, 0.004, 90, T(*(w + d * 0.018 + 0.042 * (math.cos(a) * back + math.sin(a) * side))), squash=1.0)
    if left:
        # the launcher: collar, copper coil drum, rear collar
        m.tube(iron, [w + d * 0.035, w + d * 0.06], [0.05, 0.052], sides=10)
        glb_kit.PX_PER_M = 360.0                                                                    # fine wire
        m.tube(coil, [w + d * 0.06, w + d * 0.19], [0.044, 0.044], sides=12)
        glb_kit.PX_PER_M = 120.0
        m.tube(iron2, [w + d * 0.19, w + d * 0.225], [0.054, 0.056], sides=10)
        for a in np.linspace(0, 2 * math.pi, 6, endpoint=False):                                   # the cage
            off = 0.055 * (math.cos(a + 0.3) * back + math.sin(a + 0.3) * side)
            m.tube(iron, [w + d * 0.055 + off, w + d * 0.195 + off], [0.0042, 0.0042], sides=4)
        hub = w + d * 0.205 + side * 0.058                                                          # big hub bolt
        m.tube(iron2, [hub - side * 0.004, hub + side * 0.008], [0.019, 0.017], sides=8)
        m.tube(brass, [hub + side * 0.008, hub + side * 0.014], [0.011, 0.006], sides=8)
        # the tension rail along the back of the drum, on two posts, with a coiled spring at the rear
        r0, r1 = w + d * 0.045 + back * 0.074, w + d * 0.22 + back * 0.074
        m.tube(iron, [r0, r1], [0.0055, 0.0055], sides=6)
        for p in (r0 + d * 0.01, r1 - d * 0.01):
            m.tube(iron, [p - back * 0.024, p], [0.004, 0.004], sides=4)
        for k in range(6):
            q = r1 - d * 0.006 + back * (0.004 + 0.0045 * k)
            m.tube(brass, [q, q + back * 0.0028], [0.0065, 0.0065], sides=6)
        m.tube(brass, [r1 - d * 0.006 + back * 0.032, r1 - d * 0.006 + back * 0.036], [0.003, 0.0025], sides=5)
        # the hook, docked over the knuckles, and its cable back to the drum
        hb = np.array([RG + 0.056, 0.0, 0.0])
        hook = Mesh('Hook', outline=OUT, smooth=False)      # its own node: the game hides it while it's out
        _hook(hook, steel, iron2, brass, hb, (0, 0, 1.0), (0, 1.0, 0))
        _EXTRA.append(Node('Hook', hook))
        m.tube(iron, [hb + np.array([-0.012, 0, -0.02]), hb + np.array([-0.012, 0, 0.012])], [0.006, 0.006], sides=4)
        start = w + d * 0.07 + back * 0.046
        m.tube(cable, [start, start - d * 0.03 + back * 0.012, hb - np.array([0, 0, 0.012])], [0.0016] * 3, sides=4)
        m.tube(brass, [start - d * 0.004, start + d * 0.008], [0.005, 0.005], sides=6)              # cable guide
    # the cuff: torn leather flaring toward the elbow, two buckled straps, a chain looped under it
    cs = 0.225 if left else 0.036
    m.lathe(leather_r, [(0.056, cs), (0.06, cs + 0.05), (0.072, cs + 0.11), (0.078, cs + 0.13)], 10,
            _along(ARM_D, w), cap_bottom=False, cap_top=False)
    for a in np.linspace(0, 2 * math.pi, 7, endpoint=False):                                      # torn tabs
        p = w + d * (cs + 0.135) + 0.075 * (math.cos(a) * back + math.sin(a) * side)
        _seg(m, leather_r, p, p + d * 0.02 + 0.006 * (math.cos(a) * back + math.sin(a) * side), 0.02, 0.006,
             up=tuple(-math.sin(a) * back + math.cos(a) * side))
    for k, s0 in enumerate((cs + 0.03, cs + 0.085)):
        rr = 0.062 + 0.012 * k
        m.tube(strap, [w + d * s0, w + d * (s0 + 0.014)], [rr, rr + 0.001], sides=10)
        bp = w + d * (s0 + 0.007) + back * (rr + 0.003)
        m.box(brass, (0.012, 0.022, 0.022), np.array([[*back, 0], [*side, 0], [*d, 0], [*bp, 1]]).T)   # buckle
    ca = w + d * (cs + 0.04) - side * 0.07
    cb = w + d * (cs + 0.12) - side * 0.072
    _chain(m, iron2, ca, cb, 0.06, 9)
    # a laced leather bracer up the forearm, a strapped pouch on it, then the shirt sleeve pushed up and bunched
    b0, b1 = cs + 0.1, cs + 0.36
    _limb(m, leather_r, w, ARM_D, b0, b1, 0.058, 0.066, 203, folds=0.03, bulge=0.004, n=8)
    # the laces cross over a seam on the thumb side
    seam = lambda sv, o: w + d * sv + (0.063 + 0.009 * (sv - b0) / (b1 - b0)) * (math.cos(o) * back + 0.86 * math.sin(o) * side)
    pts = [seam(b0 + 0.02 + (b1 - b0 - 0.04) * k / 12, 1.35 + (0.12 if k % 2 else -0.12)) for k in range(13)]
    m.tube(_mat('lace', ['#c8b48a', '#a89470'], [60, 40], 51, size=4), pts, [0.0022] * 13, sides=4)
    for k, p in enumerate(pts):                                                                   # eyelets
        m.rock(brass, 0.0032, 52 + k, T(*p), squash=1.0)
    ps = b0 + 0.05
    for sv in (ps, ps + 0.08):
        t = (sv - b0) / (b1 - b0)
        _strap(m, strap, brass, w, ARM_D, sv, 0.064 + 0.009 * t, width=0.012)
    pc = w + d * (ps + 0.046) + back * 0.082
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = side, d, back, pc
    m.box(leather_r, (0.05, 0.075, 0.03), mm)                                                    # the pouch
    mm[:3, 3] = pc + back * 0.016 - d * 0.012
    m.box(leather, (0.054, 0.05, 0.006), mm)                                                      # its flap
    mm[:3, 3] = pc + back * 0.02 + d * 0.012
    m.box(brass, (0.012, 0.01, 0.004), mm)                                                        # its catch
    m.tube(cloth, [w + d * (b1 - 0.01), w + d * (b1 + 0.03)], [0.078, 0.078], sides=12)  # rolled cuff
    _limb(m, cloth, w, ARM_D, b1 + 0.02, 1.1, 0.07, 0.074, 202, folds=0.18, bulge=0.01, n=12,
          mid=lambda t: 0.005 * math.sin(t * 27 + 1.0))


def _runes(name, seed, ground='#2a2040', ink='#9a7ae8', w=16, h=4, glow=(0.5, 0.35, 1.0)):
    """A band of little glowing glyphs (drawn on the design grid, then smoothed so the strokes are clean)."""
    rng = np.random.default_rng(seed)
    g = np.zeros((h, w))
    for i0 in range(0, w, 4):
        cell = rng.random((h, 3)) < 0.5
        cell[rng.integers(0, h), :] = True
        g[:, i0:i0 + 3] = cell
    big = np.kron(g, np.ones((HI, HI)))
    k = np.ones(HI // 2) / (HI // 2)
    big = np.apply_along_axis(lambda r: np.convolve(np.r_[r[-HI:], r, r[:HI]], k, 'same')[HI:-HI], 1, big)
    big = np.apply_along_axis(lambda r: np.convolve(np.r_[r[-HI:], r, r[:HI]], k, 'same')[HI:-HI], 0, big)
    a = hexc(ground).astype(float) * (1 - big[..., None]) + hexc(ink).astype(float) * big[..., None]
    return Material(name, to_img(a.astype(np.uint8)), emissive=glow, emissive_tex=True, rough=0.6)


def arcanist(m, left=True):
    """The Arcanist's hand: a violet half-glove with gold filigree over bare fingertips, two rings, a brass
    focus on the back of the hand holding a glowing crystal in four claws (fine chains run from it to the rings),
    stacked bangles, a leather bracer with a glowing rune plate and two strapped vials, and a layered sleeve: a
    tight inner cuff, then a wide bell sleeve with a rune-embroidered band and a ragged hem."""
    skin = _mat('skin', ['#b07a5a', '#a06c50', '#bc8866', '#94624a'], [40, 30, 20, 10], 31, rough=0.9)
    nails = _mat('nails', ['#3a2a3a', '#2a1e2a'], [60, 40], 40, size=4, rough=0.4)
    glove = _mat('half_glove', ['#5a3a7a', '#6a4a8e', '#4a3068', '#7a58a0'], [40, 30, 20, 10], 41, rough=0.7)
    gold = _mat('gold', ['#d4a84a', '#e8c464', '#a07c30'], [50, 30, 20], 34, size=4, rough=0.25, metal=0.85)
    crystal = Material('focus_crystal', _soft_img(['#b89aff', '#8a5ae8', '#e0d0ff'], 42, 4),
                       emissive=(0.65, 0.4, 1.0), emissive_tex=True, rough=0.1)
    gem2 = Material('ring_gem', _soft_img(['#4ae0c8', '#2aa898', '#a0fff0'], 35, 4),
                    emissive=(0.2, 0.8, 0.7), emissive_tex=True, rough=0.2)
    bracer = _mat('arc_bracer', ['#3a2a22', '#46342a', '#2e221c'], [45, 35, 20], 43, rough=0.8)
    runes = _runes('rune_plate', 44, glow=(0.8, 0.55, 1.4))
    hem_runes = _runes('hem_runes', 45, ground='#2c2244', ink='#d4a84a', glow=(0.35, 0.25, 0.05))
    robe = _mat('robe', ['#2e2448', '#33284e', '#3a2e5a', '#261e3c'], [40, 30, 20, 10], 36, cluster=2, rough=0.95)
    inner = _mat('inner_sleeve', ['#1e1a2a', '#26203a', '#181420'], [50, 30, 20], 46, rough=0.95)
    vial = Material('vial', _soft_img(['#ff6a8a', '#ff9ab0', '#c83a5a'], 47, 4),
                    emissive=(0.9, 0.25, 0.4), emissive_tex=True, rough=0.1)
    glass = _mat('vial_glass', ['#c8d8e0', '#a8bcc8'], [60, 40], 48, size=4, rough=0.1, metal=0.2)
    # the half glove: palm and proximal finger segments in violet leather, bare beyond, dark nails
    _palm(m, glove, grow=0.97)
    joints = _fingers(m, (glove, skin, skin), scale=(0.95, 0.9, 0.9))
    _thumb(m, (glove, skin), 0.94, pad_mat=glove)
    for mcp, pip, dip, tip, wy in joints:                                 # nails on the backs of the tips
        x = tip - dip; x /= np.linalg.norm(x)
        out = np.array([tip[0], 0, tip[2]]); out /= np.linalg.norm(out)
        p = tip - x * 0.006 + out * wy * 0.3
        mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = x, (0, 1, 0), np.cross(x, (0, 1, 0)), p
        m.box(nails, (0.011, wy * 0.6, 0.004), mm @ np.array([[1, 0, 0, 0], [0, 1, 0, 0], [0, 0, 1, 0], [0, 0, 0, 1.0]]))
    # gold filigree on the glove's back: a lozenge frame and the claw setting with its crystal
    fx = RG + 0.036
    lz = [(fx, 0.0, 0.03), (fx, 0.042, -0.006), (fx, 0.0, -0.042), (fx, -0.042, -0.006), (fx, 0.0, 0.03)]
    m.tube(gold, lz, [0.0025] * 5, sides=4)
    focus = np.array([fx + 0.006, 0.0, -0.006])
    m.lathe(gold, [(0.017, 0.0), (0.016, 0.005), (0.011, 0.008)], 8, T(*focus) @ _rot_axis_x2y(), cap_bottom=False)
    cr = focus + np.array([0.022, 0, 0])
    m.tube(crystal, [focus + np.array([0.004, 0, 0]), cr - np.array([0.006, 0, 0]), cr, cr + np.array([0.012, 0, 0])],
           [0.006, 0.011, 0.011, 0.0005], sides=6)
    for a_ in np.linspace(0, 2 * math.pi, 4, endpoint=False):                                     # the claws
        o = np.array([0, math.cos(a_), math.sin(a_)])
        m.tube(gold, [focus + o * 0.014 + np.array([0.006, 0, 0]), cr + o * 0.012, cr + o * 0.008 + np.array([0.008, 0, 0])],
               [0.0026, 0.0022, 0.0012], sides=4)
    # rings on the index and ring fingers, fine chains from the focus to them
    for (mcp, pip, dip, tip, wy), g in ((joints[0], gem2), (joints[2], crystal)):
        x = pip - mcp; L = np.linalg.norm(x); x /= L
        q = mcp + x * L * 0.55
        out = np.array([q[0], 0, q[2]]); out /= np.linalg.norm(out)
        m.tube(gold, [q - x * 0.004, q + x * 0.004], [wy * 0.56, wy * 0.56], sides=8)          # the band
        p = q + out * (wy * 0.56 + 0.002)
        m.rock(g, 0.0058, 9 + int(wy * 1000), T(*p), squash=1.0)
        ch = [focus + np.array([0.008, 0, 0]), (focus + p) / 2 + np.array([0.012, 0, 0]), p]
        m.tube(gold, ch, [0.0012] * 3, sides=3)
    w = WRIST
    d, u, v = _frame(ARM_D)
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    # stacked bangles at the wrist
    for k, r_ in enumerate((0.037, 0.039, 0.038)):
        a0 = w + d * (0.004 + 0.009 * k)
        m.tube(gold if k != 1 else _mat('bangle_jade', ['#2e7a64', '#3a8a74'], [60, 40], 49, size=4, rough=0.3),
               [a0, a0 + d * 0.006], [r_, r_], sides=10)
    # the bracer, a glowing rune plate on its back and two vials strapped beside it
    m.tube(bracer, [w + d * 0.03, w + d * 0.13], [0.04, 0.046], sides=10)
    for s_ in (0.034, 0.124):
        m.tube(gold, [w + d * s_, w + d * (s_ + 0.006)], [0.042 + s_ * 0.05, 0.042 + s_ * 0.05], sides=10)
    pc = w + d * 0.08 + back * 0.046
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = side, d, back, pc
    m.box(gold, (0.04, 0.074, 0.006), mm)
    mm[:3, 3] = pc + back * 0.0035
    m.box(runes, (0.032, 0.064, 0.004), mm)
    for k, sd in enumerate((-1, 1)):
        vp = w + d * 0.08 + back * 0.022 + side * sd * 0.044
        m.tube(glass, [vp - d * 0.034, vp - d * 0.026], [0.0085, 0.0085], sides=6)
        m.tube(vial if k == 0 else crystal, [vp - d * 0.026, vp + d * 0.022], [0.0085, 0.0085], sides=6)
        m.tube(gold, [vp + d * 0.022, vp + d * 0.03], [0.006, 0.004], sides=6)
    # layered sleeve: the tight inner cuff, then the wide bell sleeve with a rune band and a ragged hem
    m.tube(inner, [w + d * 0.12, w + d * 0.2], [0.046, 0.05], sides=10)
    hs = 0.2
    back_, side_ = _limb(m, robe, w, ARM_D, hs, 1.1, 0.07, 0.072, 303, folds=0.12, bulge=0.006, n=16, sides=18)
    # two embroidered trim strips running down the sleeve's seams, a patch of runes between them
    for o in (0.9, -0.9):
        strip = [w + d * sv + 0.079 * (math.cos(o) * back + 0.86 * math.sin(o) * side) for sv in np.linspace(hs + 0.03, 0.7, 12)]
        m.tube(hem_runes, strip, [0.0045] * 12, sides=4)
    pc_ = w + d * (hs + 0.28) + back * 0.08
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = side, d, back, pc_
    m.box(runes, (0.05, 0.07, 0.004), mm)
    mm[:3, 3] = pc_ - back * 0.001
    m.box(gold, (0.056, 0.076, 0.003), mm)
    cord = _bands('sleeve_cord', ['#c8a050', '#8a2a3a', '#c8a050', '#6a1e2a'], 50, h=4)
    hel = []
    for k in range(40):                                                   # a cord wound round the sleeve
        t = k / 39
        a_ = 2 * math.pi * 2.2 * t
        hel.append(w + d * (hs + 0.06 + 0.2 * t) + 0.073 * (math.cos(a_) * back + 0.9 * math.sin(a_) * side))
    m.tube(cord, hel, [0.0045] * len(hel), sides=5)
    end = hel[-1]
    m.tube(cord, [end, end - back * 0.03 + d * 0.01], [0.004, 0.004], sides=5)
    m.lathe(gold, [(0.004, 0.0), (0.006, 0.006), (0.007, 0.02), (0.002, 0.03)], 6,
            _along(-back, end - back * 0.03 + d * 0.01))                   # its tassel cap
    # a talisman hanging from the cord: a gold-rimmed disc with a glowing rune, and two beads above it
    tp = end - back * 0.045 + d * 0.02
    for k in range(2):
        m.rock(gem2, 0.005, 60 + k, T(*(end - back * (0.012 + 0.009 * k) + d * 0.005)), squash=1.0)
    m.tube(gold, [tp - side * 0.003, tp + side * 0.003], [0.016, 0.016], sides=10)
    m.tube(crystal, [tp - side * 0.0045, tp + side * 0.0045], [0.009, 0.009], sides=6)
    m.lathe(inner, [(0.066, hs + 0.003), (0.05, hs + 0.04)], 12, _along(ARM_D, w), cap_bottom=False)   # hollow
    m.lathe(hem_runes, [(0.0715, hs + 0.014), (0.069, hs + 0.038)], 12, _along(ARM_D, w), cap_bottom=False,
            cap_top=False)
    for k, a_ in enumerate(np.linspace(0, 2 * math.pi, 11, endpoint=False)):                     # ragged hem
        p = w + d * hs + 0.07 * (math.cos(a_) * back + math.sin(a_) * side)
        ln = 0.012 + 0.009 * ((k * 7) % 3)
        _seg(m, robe, p + d * 0.004, p - d * ln + 0.006 * (math.cos(a_) * back + math.sin(a_) * side), 0.026, 0.005,
             up=tuple(-math.sin(a_) * back + math.cos(a_) * side))


CLASSES = {'guardian': guardian, 'grappler': grappler, 'arcanist': arcanist}


_EXTRA = []          # extra nodes a class adds beside the fist (the grappler's detachable hook)


def _parts(m):
    """Connected pieces of the mesh (triangles sharing a corner), across materials: (tris (n,3,3), label per tri,
    [(mat, index in its group)] per tri)."""
    tris, ref = [], []
    for mat, (pos, _uv) in m.groups.items():
        P = np.asarray(pos, float).reshape(-1, 3, 3)
        tris.append(P); ref += [(mat, i) for i in range(len(P))]
    T_ = np.concatenate(tris)
    parent = np.arange(len(T_))

    def root(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]; a = parent[a]
        return a
    seen = {}
    for i, k in enumerate(map(tuple, np.round(T_.reshape(-1, 3) / 1e-5).astype(np.int64))):
        if k in seen:
            a, b = root(i // 3), root(seen[k])
            if a != b:
                parent[a] = b
        else:
            seen[k] = i // 3
    return T_, np.array([root(i) for i in range(len(T_))]), ref


_BARY = np.array([[1 / 3, 1 / 3, 1 / 3], [.6, .2, .2], [.2, .6, .2], [.2, .2, .6], [.5, .5, 0], [0, .5, .5], [.5, 0, .5],
                  [1, 0, 0], [0, 1, 0], [0, 0, 1]])


def _seat(m, small=600, reach=0.03, sink=0.0006):
    """Small pieces (rivets, studs, buckles, knots, bands) that ended up hovering off the surface they belong on are
    moved straight onto it, just sunk in, so nothing floats beside the glove."""
    T_, lab, ref = _parts(m)
    S = np.einsum('kj,njd->nkd', _BARY, T_)
    for c in np.unique(lab):
        mine = lab == c
        if mine.sum() > small:
            continue
        a = S[mine].reshape(-1, 3)
        lo, hi = a.min(0) - reach, a.max(0) + reach
        o = S[~mine].reshape(-1, 3)
        o = o[np.all((o > lo) & (o < hi), axis=1)]
        if not len(o):
            continue
        best, gap, pa, po = None, 1e9, None, None
        for i in range(0, len(a), 256):
            d2 = ((a[i:i + 256, None, :] - o[None, :, :]) ** 2).sum(-1)
            j = np.unravel_index(np.argmin(d2), d2.shape)
            if d2[j] < gap:
                gap, pa, po = d2[j], a[i + j[0]], o[j[1]]
        gap = math.sqrt(gap)
        if gap <= sink or gap > reach:
            continue
        shift = (po - pa) * (gap + sink) / gap
        for t in np.where(mine)[0]:
            mat, i = ref[t]
            pos = m.groups[mat][0]
            for q in range(3):
                pos[3 * i + q] = np.asarray(pos[3 * i + q], float) + shift


def _wrist_sides(m, wr, ad, small=0.04):
    """Which triangles go to the forearm node: past WRIST_CUT along the arm. A small piece (a rivet, a band, a lame)
    goes whole to the side its middle is on, so bending the wrist never tears it in two."""
    T_, lab, ref = _parts(m)
    along = np.einsum('nkd,d->nk', T_ - wr, ad)
    far = along.mean(1) > WRIST_CUT
    for c in np.unique(lab):
        mine = lab == c
        al = along[mine]
        if al.max() - al.min() < small:
            far[mine] = al.mean() > WRIST_CUT
    out = {mat: [False] * (len(g[0]) // 3) for mat, g in m.groups.items()}
    for t, (mat, i) in enumerate(ref):
        out[mat][i] = bool(far[t])
    return out


def hand(cls, mirror=False):
    m = Mesh('Hand', outline=OUT, smooth=False)
    _EXTRA.clear()
    CLASSES[cls](m, not mirror)
    _seat(m)
    if mirror:
        for g in m.groups.values():
            pos, uv = g
            for t in range(0, len(pos), 3):
                for q in range(3):
                    pos[t + q] = pos[t + q] * np.array([-1.0, 1.0, 1.0])
                pos[t + 1], pos[t + 2] = pos[t + 2], pos[t + 1]
                uv[t + 1], uv[t + 2] = uv[t + 2], uv[t + 1]
    # the forearm (everything past the wrist) is its own node, pivoting at the wrist, so the game can
    # bend it toward the elbow while the fist stays on the grip
    wr = WRIST * np.array([-1.0 if mirror else 1.0, 1.0, 1.0])
    ad = ARM_D * np.array([-1.0 if mirror else 1.0, 1.0, 1.0])
    fa = Mesh('Forearm', outline=OUT, smooth=False)
    side_of = _wrist_sides(m, wr, ad)
    for mat, (pos, uv) in list(m.groups.items()):
        keep_p, keep_u, arm_p, arm_u = [], [], [], []
        for t in range(0, len(pos), 3):
            far = side_of[mat][t // 3]
            (arm_p if far else keep_p).extend([pos[t] - wr, pos[t + 1] - wr, pos[t + 2] - wr] if far else pos[t:t + 3])
            (arm_u if far else keep_u).extend(uv[t:t + 3])
        m.groups[mat] = (keep_p, keep_u)
        if arm_p:
            fa.groups[mat] = (arm_p, arm_u)
    m.groups = {k: g for k, g in m.groups.items() if g[0]}
    root = Node('HandR' if mirror else 'HandL')
    root.add(Node('Fist', m), Node('Forearm', fa, t=tuple(wr)), *_EXTRA)
    return root


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), '..', '..', 'assets', 'models', 'hands')
    os.makedirs(out, exist_ok=True)
    for c in CLASSES:
        write_glb(os.path.join(out, f'hand_{c}_r.glb'), hand(c, True), [], smooth_tex=True)
        write_glb(os.path.join(out, f'hand_{c}_l.glb'), hand(c, False), [], smooth_tex=True)
        print(c)


if __name__ == '__main__':
    main()
