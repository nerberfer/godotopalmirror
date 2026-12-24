"""The Arcanist's hands and staffs, workshopped with Drayton (Dec 2026).

Hands (built with hands_rig's anatomy: palm, four fingers of different lengths curled round a grip, thumb, wrist and
forearm node), three directions:
  scholar   - fingerless aubergine leather glove with gold stitching and rolled hems, an opal signet ring, a flared
              gauntlet cuff, a fitted linen under-sleeve and a turned-back robe cuff with an embroidered band
  runes     - a bare hand with glowing rune lines traced over the back of the hand and up the fingers, gold rings,
              linen wraps at the wrist, a laced bracer and a loose rolled sleeve
  artificer - a full violet glove with brass thimble claws on two fingers, a brass focus holding an opal on the
              back of the hand, a bracer with a rune plate, and a layered bell sleeve

Drayton picked the Scholar (it is the game's Arcanist hand, both sides). The others stay for comparison renders.

Staffs (one per staff type: ash, bone, crystal, storm), held in the left hand. Model origin = the middle of the grip,
the shaft along +Y. Each has an empty gem bezel under the head (GemSocket: the game sets the equipped staff gem in it)
and a Tip node where the spell-coloured cast glow sits. Drayton: no scrolls shown on the staff, and a thinner outline
than the hands and weapons. Heads (Drayton picked each from in-game concept sheets, Dec 15 2026):
  ash      - charred ember: a burnt top with glowing cracks, four charred claws gripping a live coal, sparks above
             (picked over leafy tines, antler boughs, a crook, a knothole burl, a wooden bloom, an owl totem and a
             feathered hoop)
  bone     - jawbone crescent: a mandible rising round a violet orb, teeth turned in (the first round skull looked silly;
             a ram skull and a rib cage were the other tries)
  crystal  - geode cluster: a riveted steel cup with a tall crystal and six leaning shards (over a single point and a
             floating ring)
  storm    - lightning fork: zig-zag copper prongs round the orb (over a copper crescent and gyroscope rings)

Run: python3 arcanist_rig.py            (writes assets/models/hands/hand_arcanist_*.glb and assets/models/staff/)
     python3 arcanist_rig.py concepts DIR  (every hand direction, for comparison)"""
import math
import os
import sys

import numpy as np

import hands_rig as H
from hands_rig import _mat, _soft_img, _fbm, _ramp, _grain, _bands, _steel, _frame, _limb, _along, _strap, \
    _palm, _fingers, _thumb, _bone, RG, WRIST, ARM_D, HI
from glb_kit import Material, Mesh, Node, T, write_glb, to_img, hexc

SPELL = {'arcane': '#cc8cff', 'firebolt': '#ff8033', 'frost': '#8cccff', 'spark': '#bfb3ff', 'stone': '#ccA673',
         'blink': '#80ffd9', 'ward': '#ffe680'}
GEMS = {'ruby': '#e0303a', 'sapphire': '#3a6ae8', 'emerald': '#2ec46a', 'topaz': '#f0b030', 'amethyst': '#a050e0',
        'malachite': '#1e9a6a', 'opal': '#e8f0ff'}


# ------------------------------------------------------------------ shared materials
def _glow(name, col, seed, amt=1.0, size=4):
    c = hexc(col).astype(float)
    pal = ['#%02x%02x%02x' % tuple(np.clip(c * k, 0, 255).astype(int)) for k in (0.7, 1.0, 1.25)]
    return Material(name, _soft_img(pal, seed, size), emissive=tuple(c / 255 * amt), emissive_tex=True, rough=0.2)


def _opal(name, seed, size=6):
    """Opal: a milky ground with soft flashes of colour."""
    n = size * HI
    base = _ramp(_fbm(n, n, seed, HI * 0.8), ['#d8e0f0', '#c8d4ec', '#eef2fa'])
    for k, col in enumerate(('#5ae0c8', '#e870c8', '#70a0ff', '#f0d060')):
        f = _fbm(n, n, seed + 10 + k, HI * 0.6)
        w = np.clip((f - 0.72) / 0.12, 0, 1)[..., None] * 0.7
        base = base * (1 - w) + hexc(col) * w
    return Material(name, to_img(_grain(base, seed, 3).astype(np.uint8)), emissive=(0.35, 0.35, 0.42),
                    emissive_tex=True, rough=0.15)


def _gold(seed=34):
    return _mat('gold', ['#d4a84a', '#e8c464', '#a07c30'], [50, 30, 20], seed, size=4, rough=0.3, metal=0.85)


def _brass(seed=60):
    return _mat('brass', ['#a8843e', '#c49c50', '#7a5e2c', '#d8b468'], [40, 30, 20, 10], seed, size=6, rough=0.35,
                metal=0.8)


def _skin(seed=31):
    return _mat('skin', ['#b07a5a', '#a06c50', '#bc8866', '#94624a'], [40, 30, 20, 10], seed, rough=0.9)


def _linen(name, seed, light='#d8ccb0'):
    c = hexc(light).astype(float)
    pal = ['#%02x%02x%02x' % tuple(np.clip(c * k, 0, 255).astype(int)) for k in (0.78, 0.9, 1.0)]
    n = 16 * HI
    t = _fbm(n, n, seed, HI * 0.7)
    a = _ramp(t, pal)
    weave = 0.93 + 0.07 * (np.sin(np.arange(n) * math.pi / 2)[None, :] * np.sin(np.arange(n) * math.pi / 2)[:, None])
    return Material(name, to_img(_grain(a * weave[..., None], seed, 4).astype(np.uint8)), rough=0.95)


def _surface(build, pad=0.0007):
    """A function (y, z) -> the point on top of a part's +X side (the back of the hand), for laying lines on it."""
    tmp = Mesh('tmp')
    build(tmp)
    P = np.concatenate([np.asarray(g[0], float) for g in tmp.groups.values()])

    def at(y, z):
        d2 = (P[:, 1] - y) ** 2 + (P[:, 2] - z) ** 2
        near = P[d2 < 0.006 ** 2]
        if not len(near):
            near = P[np.argsort(d2)[:6]]
        return np.array([near[:, 0].max() + pad, y, z])
    return at


def _out(p):
    if H.POSE == 'ledge':                      # an open hand: outward is up off its back
        return np.array([1.0, 0.0, 0.0])
    o = np.array([p[0], 0.0, p[2]])
    return o / np.linalg.norm(o)


def _finger_line(joints, k, seg=(0, 1), lift=1.0, frac=(0.15, 0.85)):
    """Points along the back of finger k's segments (radially out from the grip)."""
    mcp, pip, dip, tip, wy = joints[k]
    pts = [mcp, pip, dip, tip]
    out = []
    for s in range(seg[0], seg[1] + 1):
        a, b = pts[s], pts[s + 1]
        for t in np.linspace(frac[0], frac[1], 4):
            p = a + (b - a) * t
            r = wy / 2 * (1.0 - 0.08 * s) * lift
            out.append(p + _out(p) * (r + 0.0006))
    return out


def _ring(m, mat, joints, k, at=0.55, thick=0.004, gem=None, gem_r=0.0055):
    mcp, pip, dip, tip, wy = joints[k]
    x = pip - mcp; L = np.linalg.norm(x); x /= L
    q = mcp + x * L * at
    m.tube(mat, [q - x * thick / 2, q + x * thick / 2], [wy * 0.56, wy * 0.56], sides=10)
    if gem is not None:
        p = q + _out(q) * (wy * 0.56 + 0.0015)
        m.lathe(mat, [(gem_r * 1.15, 0.0), (gem_r * 1.15, 0.002)], 8, _along(_out(q), q + _out(q) * wy * 0.5),
                cap_bottom=False)
        m.ellipsoid(gem, gem_r, gem_r * 0.6, gem_r * 0.85, segs=8, rings=4, m=_along(_out(q), p + _out(q) * 0.001))


def _hem(m, mat, joints, k, s=1, r=1.04, w=0.003):
    """A rolled hem round finger k where the glove ends (s: 1 = at the middle knuckle)."""
    mcp, pip, dip, tip, wy = joints[k]
    pts = [mcp, pip, dip, tip]
    x = pts[s] - pts[s - 1]; x /= np.linalg.norm(x)
    q = pts[s] - x * 0.003
    rad = wy / 2 * (1.0 - 0.06 * s) * r
    m.tube(mat, [q - x * w / 2, q + x * w / 2], [rad, rad], sides=10)


# ------------------------------------------------------------------ hands
def scholar(m, left=True):
    """Fingerless aubergine leather glove: gold-stitched seams, rolled hems at the knuckles, an opal signet ring,
    a flared gauntlet cuff edged in gold, a fitted linen under-sleeve and a turned-back robe cuff."""
    skin = _skin()
    glove = _mat('glove_leather', ['#4a2840', '#58304c', '#3c2034', '#64385a'], [40, 30, 20, 10], 71, rough=0.75)
    hemm = _mat('glove_hem', ['#3a1e32', '#46263c'], [60, 40], 72, size=4, rough=0.7)
    gold = _gold()
    opal = _opal('signet_opal', 73)
    linen = _linen('under_sleeve', 74, '#5a5070')
    robe = _mat('robe_violet', ['#2e2448', '#362a54', '#3e3060', '#261e3c'], [40, 30, 20, 10], 75, cluster=2,
                rough=0.95)
    embroid = H._runes('cuff_embroidery', 76, ground='#2c2244', ink='#d4a84a', glow=(0.18, 0.12, 0.02))
    _palm(m, glove, grow=0.98)
    joints = _fingers(m, (glove, skin, skin), scale=(0.97, 0.92, 0.92))
    _thumb(m, (glove, skin), 0.95, pad_mat=glove)
    for k in range(4):
        _hem(m, hemm, joints, k)
    # gold stitching: a seam down the back of the hand toward each of the middle knuckles, and one across
    surf = _surface(lambda t: _palm(t, glove, grow=0.98))
    for k in (0, 1, 2, 3):
        y = H.FINGERS[k][0] * 0.8
        line = [surf(y * f, z) for f, z in ((0.5, -0.04), (0.75, -0.015), (0.95, 0.012))]
        m.tube(gold, line, [0.0011] * 3, sides=4)
    m.tube(gold, [surf(y, -0.046) for y in np.linspace(-0.03, 0.036, 6)], [0.0011] * 6, sides=4)
    # the opal signet on the ring finger, a thin gold band on the index
    _ring(m, gold, joints, 2, at=0.62, gem=opal, gem_r=0.0062)
    _ring(m, gold, joints, 0, at=0.7, thick=0.0025)
    w = WRIST
    d, u, v = _frame(ARM_D)
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    # the gauntlet cuff: leather flaring over the wrist, a gold edge, a strap with a small buckle
    m.lathe(glove, [(0.037, -0.004), (0.041, 0.02), (0.048, 0.05), (0.052, 0.07)], 14, _along(ARM_D, w),
            cap_bottom=False, cap_top=False)
    m.lathe(gold, [(0.0525, 0.066), (0.055, 0.07), (0.054, 0.075)], 14, _along(ARM_D, w), cap_bottom=False,
            cap_top=False)
    _strap(m, hemm, gold, w, ARM_D, 0.012, 0.039, width=0.011)
    # fitted linen under-sleeve, then the robe sleeve with its turned-back cuff
    _limb(m, linen, w, ARM_D, 0.05, 0.2, 0.05, 0.056, 401, folds=0.06, bulge=0.003, n=8)
    _limb(m, robe, w, ARM_D, 0.19, 1.1, 0.066, 0.072, 402, folds=0.09, bulge=0.006, n=16, sides=18)
    m.lathe(robe, [(0.064, 0.17), (0.078, 0.18), (0.08, 0.24), (0.07, 0.25)], 16, _along(ARM_D, w),
            cap_bottom=False, cap_top=False)
    m.lathe(embroid, [(0.0795, 0.188), (0.0805, 0.226)], 16, _along(ARM_D, w), cap_bottom=False, cap_top=False)
    for s_ in (0.185, 0.229):
        m.lathe(gold, [(0.0805, s_), (0.0815, s_ + 0.004)], 16, _along(ARM_D, w), cap_bottom=False, cap_top=False)
    m.lathe(robe, [(0.048, 0.168), (0.064, 0.17)], 16, _along(ARM_D, w), cap_bottom=False, cap_top=False)


def runes(m, left=True, glow='#b07aff'):
    """A bare hand with glowing rune lines over the back of the hand and up three fingers, gold rings, linen wraps
    at the wrist, a laced leather bracer and a loose sleeve pushed up the forearm."""
    skin = _skin(81)
    ink = _glow('rune_ink', glow, 82, amt=1.2)
    gold = _gold()
    nails = _mat('nails', ['#c89a86', '#b4887a'], [60, 40], 83, size=4, rough=0.4)
    wrap = _linen('wrist_wrap', 84)
    bracer = _mat('bracer_leather', ['#5a3e2c', '#664834', '#4a3224'], [45, 35, 20], 85, rough=0.8, double=True)
    lace = _mat('lace', ['#a08050', '#806438'], [60, 40], 86, size=4, rough=0.9)
    robe = _mat('robe_dusk', ['#3a2c50', '#44345c', '#4c3a66', '#30243e'], [40, 30, 20, 10], 87, cluster=2,
                rough=0.95)
    _palm(m, skin)
    joints = _fingers(m, (skin, skin, skin))
    _thumb(m, (skin, skin), 1.0, pad_mat=skin)
    for mcp, pip, dip, tip, wy in joints:                                   # nails on the fingertips
        x = tip - dip; x /= np.linalg.norm(x)
        o = _out(tip)
        p = tip - x * 0.0065 + o * wy * 0.26
        mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = x, (0, 1, 0), np.cross(x, (0, 1, 0)), p
        m.box(nails, (0.01, wy * 0.55, 0.003), mm)
    # rune lines: a circle on the back of the hand, lines out to three fingers, glyph marks on the segments
    surf = _surface(lambda t: _palm(t, skin))
    c0 = np.array([0.0, -0.016])
    circ = [surf(c0[0] + 0.017 * math.cos(a), c0[1] + 0.017 * math.sin(a)) for a in np.linspace(0, 2 * math.pi, 17)]
    m.tube(ink, circ, [0.0009] * 17, sides=4)
    m.tube(ink, [surf(c0[0] + 0.008 * math.cos(a), c0[1] + 0.008 * math.sin(a)) for a in np.linspace(0.3, 2 * math.pi - 0.3, 11)],
           [0.0008] * 11, sides=4)
    for k in (0, 1, 2):
        y = H.FINGERS[k][0]
        a0 = math.atan2(0.01, y - c0[0]) if False else math.atan2(1.0, 0.0)
        start = surf(c0[0] + 0.017 * (y - c0[0]) / math.hypot(y - c0[0], 0.03),
                     c0[1] + 0.017 * 0.03 / math.hypot(y - c0[0], 0.03))
        line = [start] + [surf(y * f, z) for f, z in ((0.85, 0.012), (1.0, 0.024))]
        m.tube(ink, line, [0.0009] * len(line), sides=4)
        fl = _finger_line(joints, k, seg=(0, 0), frac=(0.2, 0.75))
        m.tube(ink, fl, [0.0008] * len(fl), sides=4)
        # a little cross-glyph on the middle segment
        mcp, pip, dip, tip, wy = joints[k]
        q = pip + (dip - pip) * 0.5
        o = _out(q); xx = (dip - pip) / np.linalg.norm(dip - pip)
        q = q + o * (wy / 2 * 0.92 + 0.0006)
        m.tube(ink, [q - xx * 0.005, q + xx * 0.005], [0.0008, 0.0008], sides=4)
        m.tube(ink, [q - np.array([0, 1, 0]) * 0.0035, q + np.array([0, 1, 0]) * 0.0035], [0.0008, 0.0008], sides=4)
    _ring(m, gold, joints, 1, at=0.6, thick=0.0035)
    _ring(m, gold, joints, 3, at=0.6, thick=0.003)
    w = WRIST
    d, u, v = _frame(ARM_D)
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    # bare forearm (skin) under everything, wraps spiralling over the wrist
    _limb(m, skin, w, ARM_D, 0.08, 0.3, 0.04, 0.047, 501, n=6, flat=0.88)
    wrapb = _bands('wrist_wrap', ['#d8ccb0', '#c4b494', '#e0d4b8', '#b8a888'], 84, h=4)
    m.lathe(wrapb, [(0.038, -0.002), (0.0405, 0.01), (0.042, 0.05), (0.0445, 0.086), (0.043, 0.09)], 14,
            _along(ARM_D, w), cap_bottom=False, cap_top=False)
    for k in range(7):                                                   # the wrap's overlapping edges
        s0 = 0.004 + 0.012 * k
        edge = [w + d * (s0 + 0.007 * (a / (2 * math.pi))) + (0.0412 + 0.0004 * k) * (math.cos(a) * back + 0.88 * math.sin(a) * side)
                for a in np.linspace(0, 2 * math.pi, 15)]
        m.tube(wrap, edge, [0.0016] * 15, sides=4)
    # a band of runes round the forearm between the wraps and the bracer
    ring = [w + d * 0.1 + 0.0445 * (math.cos(a) * back + 0.88 * math.sin(a) * side) for a in np.linspace(0, 2 * math.pi, 25)]
    m.tube(ink, ring, [0.0009] * 25, sides=4)
    for a in np.linspace(0, 2 * math.pi, 9, endpoint=False):
        p = w + d * 0.1 + 0.0447 * (math.cos(a) * back + 0.88 * math.sin(a) * side)
        m.tube(ink, [p - d * 0.006, p + d * 0.006], [0.0008, 0.0008], sides=4)
    # the laced bracer: open on top, crossed lacing over the gap
    v0, v1 = 0.12, 0.27
    arc = math.radians(25)
    angs = np.linspace(arc, 2 * math.pi - arc, 17)
    rows = []
    for k in range(7):
        t = k / 6
        rr = 0.0475 + 0.009 * t
        rows.append([w + d * (v0 + (v1 - v0) * t) + rr * (math.cos(a) * back + 0.88 * math.sin(a) * side) for a in angs])
    for k in range(6):
        for j in range(16):
            m.ptri(bracer, rows[k][j], rows[k][j + 1], rows[k + 1][j + 1])
            m.ptri(bracer, rows[k][j], rows[k + 1][j + 1], rows[k + 1][j])
    for k in range(6):
        a, b = rows[k][0], rows[k + 1][-1]
        m.tube(lace, [a, (a + b) / 2 + back * 0.002, b], [0.0016] * 3, sides=4)
        a, b = rows[k][-1], rows[k + 1][0]
        m.tube(lace, [a, (a + b) / 2 + back * 0.002, b], [0.0016] * 3, sides=4)
    # the loose sleeve pushed up: a thick rolled edge, then deep folds
    _limb(m, robe, w, ARM_D, 0.3, 1.1, 0.068, 0.074, 502, folds=0.16, bulge=0.008, n=16, sides=18)
    m.lathe(robe, [(0.05, 0.27), (0.072, 0.285), (0.076, 0.31), (0.068, 0.322)], 16, _along(ARM_D, w),
            cap_bottom=False, cap_top=False)


def artificer(m, left=True):
    """A full violet glove with brass thimble claws on the index and middle fingers, a brass focus holding an opal on
    the back of the hand, a bracer with a glowing rune plate, and a layered bell sleeve."""
    glove = _mat('half_glove', ['#5a3a7a', '#6a4a8e', '#4a3068', '#7a58a0'], [40, 30, 20, 10], 41, rough=0.7)
    glove_dk = _mat('glove_dark', ['#4a3068', '#553a74', '#3e2858'], [40, 35, 25], 42, rough=0.7)
    brass = _brass()
    opal = _opal('focus_opal', 91)
    bracer = _mat('arc_bracer', ['#3a2a22', '#46342a', '#2e221c'], [45, 35, 20], 43, rough=0.8)
    plate = H._runes('rune_plate', 44, glow=(0.8, 0.55, 1.4))
    hem_runes = H._runes('hem_runes', 45, ground='#2c2244', ink='#d4a84a', glow=(0.3, 0.2, 0.04))
    robe = _mat('robe', ['#2e2448', '#33284e', '#3a2e5a', '#261e3c'], [40, 30, 20, 10], 36, cluster=2, rough=0.95)
    inner = _mat('inner_sleeve', ['#1e1a2a', '#26203a', '#181420'], [50, 30, 20], 46, rough=0.95)
    _palm(m, glove)
    joints = _fingers(m, (glove, glove_dk, glove), scale=(1.0, 1.0, 1.0))
    _thumb(m, (glove, glove_dk), 1.0, pad_mat=glove)
    # brass thimble claws over the index and middle fingertips
    for k in (0, 1):
        mcp, pip, dip, tip, wy = joints[k]
        x = tip - dip; L = np.linalg.norm(x); x /= L
        r = wy / 2 * 0.86
        m.tube(brass, [dip + x * L * 0.25, dip + x * L * 0.6, tip, tip + x * r * 0.9],
               [r * 1.1, r * 1.05, r * 0.85, r * 0.2], sides=8)
        m.tube(brass, [dip + x * L * 0.22, dip + x * L * 0.3], [r * 1.2, r * 1.2], sides=8)
    # the focus: a brass setting on the back of the hand with an opal, four claws and two bands down to the cuff
    surf = _surface(lambda t: _palm(t, glove))
    c = surf(0.0, -0.01)
    m.lathe(brass, [(0.019, -0.002), (0.018, 0.004), (0.013, 0.008)], 10, T(*c) @ H._rot_axis_x2y(), cap_bottom=False)
    m.ellipsoid(opal, 0.0085, 0.012, 0.011, segs=10, rings=5, m=T(*(c + np.array([0.008, 0, 0]))))
    for a_ in np.linspace(0, 2 * math.pi, 4, endpoint=False) + math.pi / 4:
        o = np.array([0, math.cos(a_), math.sin(a_)])
        m.tube(brass, [c + o * 0.015 + np.array([0.004, 0, 0]), c + o * 0.012 + np.array([0.011, 0, 0]),
                       c + o * 0.008 + np.array([0.014, 0, 0])], [0.0022, 0.0018, 0.0008], sides=4)
    for y in (-0.03, 0.03):
        m.tube(brass, [surf(y * 0.55, -0.02), surf(y, -0.04), surf(y, -0.05)], [0.0016] * 3, sides=4)
    w = WRIST
    d, u, v = _frame(ARM_D)
    back = v if v[0] > 0 else -v
    side = np.cross(d, back)
    # the glove's cuff and the bracer with its rune plate
    m.tube(glove, [w - d * 0.004, w + d * 0.035], [0.038, 0.042], sides=12)
    m.tube(brass, [w + d * 0.03, w + d * 0.036], [0.0435, 0.0435], sides=12)
    m.tube(bracer, [w + d * 0.036, w + d * 0.14], [0.0425, 0.048], sides=12)
    for s_ in (0.038, 0.134):
        r_ = 0.0435 + (s_ - 0.036) * 0.045
        m.tube(brass, [w + d * s_, w + d * (s_ + 0.006)], [r_, r_], sides=12)
    pc = w + d * 0.088 + back * 0.0465
    mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = side, d, back, pc
    m.box(brass, (0.036, 0.07, 0.005), mm)
    mm[:3, 3] = pc + back * 0.003
    m.box(plate, (0.028, 0.06, 0.004), mm)
    # the layered sleeve: inner cuff, then the bell sleeve with a rune band
    m.tube(inner, [w + d * 0.13, w + d * 0.21], [0.048, 0.052], sides=12)
    hs = 0.2
    _limb(m, robe, w, ARM_D, hs, 1.1, 0.07, 0.072, 303, folds=0.12, bulge=0.006, n=16, sides=18)
    m.lathe(inner, [(0.066, hs + 0.003), (0.05, hs + 0.04)], 14, _along(ARM_D, w), cap_bottom=False)
    m.lathe(hem_runes, [(0.0715, hs + 0.012), (0.0705, hs + 0.04)], 14, _along(ARM_D, w), cap_bottom=False,
            cap_top=False)


HANDS = {'scholar': scholar, 'runes': runes, 'artificer': artificer}


# ------------------------------------------------------------------ staffs
GRIP = (-0.085, 0.085)           # the wrapped grip the hand closes round


def _wood(name, seed, cols=('#6a4428', '#7a5230', '#5a3820', '#8a6038')):
    n = 16 * HI
    t = _fbm(n, n, seed, HI * 0.9, aniso=(0.3, 5.0))
    a = _ramp(t, list(cols))
    knots = _fbm(n, n, seed + 3, HI * 2)
    k = np.clip((knots - 0.85) / 0.08, 0, 1)[..., None] * 0.5
    a = a * (1 - k) + hexc('#3a2414') * k
    return Material(name, to_img(_grain(a, seed, 4).astype(np.uint8)), rough=0.85)


def _bone_mat(name, seed):
    return _mat(name, ['#b8a888', '#a89878', '#c4b494', '#8a7a5c'], [40, 30, 20, 10], seed, rough=0.85)


def _grip_wrap(m, seed, r=0.0255):
    wrap = _bands('grip_wrap', ['#4a3226', '#3a261c', '#5a3e2e', '#3a261c'], seed, h=4)
    hel = []
    for k in range(90):
        t = k / 89
        a = 2 * math.pi * 9 * t
        hel.append((r * math.cos(a), GRIP[0] + (GRIP[1] - GRIP[0]) * t, r * math.sin(a)))
    m.tube(wrap, [(0, GRIP[0] - 0.002, 0), (0, GRIP[1] + 0.002, 0)], [r - 0.001, r - 0.001], sides=12)
    m.tube(wrap, hel, [0.0042] * 90, sides=5)


FACE = -1.6   # where round the shaft (rad about +Y from +X) the staff's face (gem, skull, cradle, leaves) looks: toward the player's eye as the staff is held


def _turned(m, fn, ang=None):
    """Build fn(m) and turn what it added about the shaft (+Y) by ang (default FACE)."""
    ang = FACE if ang is None else ang
    before = {k: len(g[0]) for k, g in m.groups.items()}
    fn(m)
    c, s_ = math.cos(ang), math.sin(ang)
    R = np.array([[c, 0, -s_], [0, 1, 0], [s_, 0, c]])
    for k, g in m.groups.items():
        for i in range(before.get(k, 0), len(g[0])):
            g[0][i] = R @ np.asarray(g[0][i], float)


def _gem_setting(m, y, shaft_r):
    """An empty brass bezel on the shaft's front under the head; the game sets the equipped gem in it."""
    _gem_setting0(m, y, shaft_r)
    ANCHORS['gem'] = (shaft_r + 0.009, y, 0.0)


def _gem_setting0(m, y, shaft_r):
    brass = _brass(62)
    dark = _mat('bezel_dark', ['#2a1e18', '#342620'], [60, 40], 63, size=4, rough=0.9)
    x0 = shaft_r + 0.003
    m.lathe(brass, [(0.0115, 0.0), (0.0125, 0.003), (0.0105, 0.0055)], 10, _along((1, 0, 0), (x0, y, 0)),
            cap_bottom=False, cap_top=False)
    m.lathe(dark, [(0.0105, 0.0055), (0.0, 0.004)], 10, _along((1, 0, 0), (x0, y, 0)), cap_bottom=False,
            cap_top=False)
    for a in np.linspace(0, 2 * math.pi, 4, endpoint=False) + math.pi / 4:        # four little prongs
        o = np.array([0, math.cos(a), math.sin(a)])
        m.tube(brass, [(x0 + 0.004, y, 0) + o * 0.0105, (x0 + 0.009, y, 0) + o * 0.0075], [0.0018, 0.0009], sides=4)


ANCHORS = {}     # staff anchor points the game uses: 'gem' (GemSocket) and 'tip' (where the cast glow sits)


def staff_ash(m):
    wood = _wood('ashwood', 101)
    path, radii = [], []
    for k in range(24):                                  # a slightly crooked shaft
        y = -0.85 + 1.25 * k / 23
        path.append((0.004 * math.sin(y * 7.0) + 0.003 * math.sin(y * 17), y, 0.004 * math.cos(y * 5.0)))
        radii.append(0.0205 + 0.003 * (1 - k / 23) + 0.0012 * math.sin(k * 2.3))
    m.tube(wood, path, radii, sides=9)
    _grip_wrap(m, 104)
    _gem_setting(m, 0.33, 0.02)
    _ash_ember(m, wood, np.array(path[-1]))


def staff_bone(m):
    bone = _bone_mat('bone', 111)
    bone_dk = _mat('bone_dark', ['#9a8a6a', '#8a7a5c', '#aa9a7a'], [40, 35, 25], 112, rough=0.85)
    # vertebrae: a knobbly shaft
    path, radii = [], []
    for k in range(60):
        y = -0.85 + 1.21 * k / 59
        path.append((0, y, 0))
        ph = (y * 9.0) % 1.0
        radii.append(0.019 + 0.0045 * math.exp(-((ph - 0.5) / 0.12) ** 2))
    m.tube(bone, path, radii, sides=9)
    for y in np.arange(-0.8, 0.36, 1 / 9.0):
        yy = y + (0.5 - ((y * 9.0) % 1.0)) / 9.0
        if GRIP[0] - 0.01 < yy < GRIP[1] + 0.01:
            continue
        for sd in (1, -1):                                # little side processes
            m.tube(bone_dk, [(0, yy, sd * 0.02), (0.004, yy - 0.004, sd * 0.03)], [0.005, 0.002], sides=5)
    _grip_wrap(m, 114)
    _gem_setting(m, 0.33, 0.021)
    _head_jaw(m, bone, bone_dk)


def _head_jaw(m, bone, bone_dk):
    """A great lower jaw rising in a crescent, teeth turned inward, holding a violet orb in its bite."""
    orb = _glow('bone_orb', '#b07aff', 118, amt=1.1)
    teeth = _mat('teeth', ['#e0d4b8', '#d0c4a4'], [60, 40], 119, size=4, rough=0.6)
    oc = np.array([0.0, 0.47, 0.0])
    ANCHORS['tip'] = tuple(oc)
    m.lathe(bone, [(0.019, 0.355), (0.026, 0.37), (0.02, 0.39)], 10, cap_bottom=False)            # the chin
    for sd in (-1, 1):
        pts = [(0, 0.375, sd * 0.012), (0, 0.39, sd * 0.034), (0, 0.42, sd * 0.05), (0, 0.46, sd * 0.054),
               (0, 0.5, sd * 0.048), (0, 0.53, sd * 0.034), (0, 0.548, sd * 0.024)]
        pts = [np.array(p) for p in pts]
        m.tube(bone, pts, [0.011, 0.0105, 0.01, 0.0095, 0.009, 0.008, 0.006], sides=7)
        m.tube(bone_dk, [pts[-1], pts[-1] + (0, 0.022, sd * 0.008), pts[-1] + (0, 0.03, sd * 0.002)],
               [0.006, 0.004, 0.0015], sides=5)                                                      # the jaw's hinge prong
        for k in range(1, 6):                                                                      # teeth, pointing in
            p = (pts[k] + pts[k + 1]) / 2
            inward = np.array([0, oc[1] - p[1], -p[2]]); inward /= np.linalg.norm(inward)
            for dx in (-0.0045, 0.0045):
                q = p + inward * 0.008 + (dx, 0, 0)
                m.tube(teeth, [q, q + inward * 0.012], [0.0034, 0.0005], sides=5)
    m.ellipsoid(orb, 0.023, 0.023, 0.023, segs=10, rings=6, m=T(*oc))


def _ash_ember(m, wood, top):
    """Ash as in cinders: the top of the shaft is charred black with glowing cracks, splitting into four burnt claws
    that grip a live coal; a few sparks drift above it."""
    char = _mat('char', ['#1e1612', '#2a201a', '#16100c', '#342820'], [40, 30, 20, 10], 107, rough=0.95)
    crack = _glow('ember_crack', '#ff7a2a', 108, amt=1.2)
    coal = _glow('ash_coal', '#ff8a3a', 109, amt=1.0)
    m.tube(char, [top - (0, 0.12, 0), top - (0, 0.06, 0), top + (0, 0.015, 0)], [0.0212, 0.0222, 0.024], sides=9)
    for k in range(7):                                                            # glowing cracks in the char
        a = 2.4 * k + 0.3
        y0 = top[1] - 0.1 + 0.017 * k
        o = np.array([math.cos(a), 0, math.sin(a)])
        o2 = np.array([math.cos(a + 0.35), 0, math.sin(a + 0.35)])
        m.tube(crack, [o * 0.0232 + (0, y0, 0), o2 * 0.0236 + (0, y0 + 0.022, 0)], [0.0022, 0.0012], sides=4)
    oc = top + (0, 0.07, 0)
    for a in np.linspace(0, 2 * math.pi, 4, endpoint=False) + math.pi / 4:
        o = np.array([math.cos(a), 0, math.sin(a)])
        pts = [top + o * 0.012, top + (0, 0.03, 0) + o * 0.03, oc - (0, 0.01, 0) + o * 0.036,
               oc + (0, 0.02, 0) + o * 0.026, oc + (0, 0.035, 0) + o * 0.012]
        m.tube(char, pts, [0.009, 0.008, 0.0065, 0.0045, 0.0015], sides=6)
        m.tube(crack, [pts[1] + o * 0.007, pts[2] + o * 0.006], [0.0015, 0.001], sides=4)
    m.rock(coal, 0.026, 110, m=T(*oc), squash=0.85)
    ANCHORS['tip'] = tuple(oc)
    for q, r in (((0.004, 0.06, 0.012), 0.004), ((-0.004, 0.085, -0.01), 0.003), ((0.002, 0.105, 0.004), 0.0022)):
        m.ellipsoid(crack, r, r * 1.4, r, segs=5, rings=3, m=T(*(oc + q)))


def staff_crystal(m):
    steel = _steel('staff_steel', 121, light='#c8ccd8', mid='#a8acbc', dark='#7a7e8e')
    crystal = Material('staff_crystal', _soft_img(['#a8d8ff', '#d8f0ff', '#78b0e8'], 122, 6),
                       emissive=(0.35, 0.6, 0.9), emissive_tex=True, rough=0.08)
    m.tube(steel, [(0, -0.85, 0), (0, 0.4, 0)], [0.019, 0.0175], sides=10)
    for y in (-0.45, -0.2, 0.36):
        m.lathe(steel, [(0.019, y - 0.008), (0.024, y - 0.004), (0.024, y + 0.004), (0.019, y + 0.008)], 10,
                cap_bottom=False, cap_top=False)
    _grip_wrap(m, 124)
    _gem_setting(m, 0.33, 0.019)
    _crystal_cluster(m, steel, crystal)


def _crystal_cluster(m, steel, crystal):
    """A geode cluster: a steel cup on the shaft with a tall central crystal and six shorter shards leaning out."""
    base = np.array([0, 0.4, 0])
    m.lathe(steel, [(0.018, 0.0), (0.03, 0.012), (0.036, 0.026), (0.032, 0.032), (0.022, 0.03)], 12, T(*base),
            cap_bottom=False)
    for y in (0.012, 0.026):                                                     # rivets round the cup
        for a in np.linspace(0, 2 * math.pi, 8, endpoint=False):
            r = 0.031 if y < 0.02 else 0.037
            m.ellipsoid(steel, 0.0022, 0.0022, 0.0022, segs=5, rings=3,
                        m=T(r * math.cos(a), base[1] + y, r * math.sin(a)))
    m.tube(crystal, [base + (0, 0.015, 0), base + (0, 0.05, 0), base + (0, 0.13, 0), base + (0, 0.19, 0)],
           [0.012, 0.018, 0.015, 0.0], sides=6)
    shards = ((0.0, 0.11, 0.34), (1.6, 0.085, 0.45), (3.2, 0.1, 0.38), (4.7, 0.075, 0.5), (0.8, 0.06, 0.6),
              (3.9, 0.06, 0.62))
    for a, L, lean in shards:
        o = np.array([math.cos(a), 0, math.sin(a)])
        d = np.array([0, 1.0, 0]) + o * lean; d /= np.linalg.norm(d)
        p0 = base + (0, 0.022, 0) + o * 0.012
        w = 0.0085 * L / 0.1
        m.tube(crystal, [p0, p0 + d * L * 0.3, p0 + d * L * 0.8, p0 + d * L], [w * 0.8, w, w * 0.8, 0.0], sides=5)
    ANCHORS['tip'] = (0.0, 0.5, 0.0)


def staff_storm(m):
    iron = _mat('storm_iron', ['#3a3e4a', '#464a58', '#30343e', '#525868'], [40, 30, 20, 10], 131, rough=0.55,
                metal=0.6)
    copper = _mat('copper', ['#c06a3a', '#d88048', '#9a5028', '#e89a60'], [40, 30, 20, 10], 132, size=4, rough=0.35,
                  metal=0.8)
    orb = _glow('storm_orb', '#78a8ff', 133, amt=1.0)
    m.tube(iron, [(0, -0.85, 0), (0, 0.42, 0)], [0.018, 0.017], sides=10)
    _grip_wrap(m, 134)
    _gem_setting(m, 0.3, 0.018)
    hel = []
    for k in range(80):                                 # a copper coil below the head
        t = k / 79
        a = 2 * math.pi * 11 * t
        hel.append((0.0215 * math.cos(a), 0.34 + 0.07 * t, 0.0215 * math.sin(a)))
    m.tube(copper, hel, [0.0032] * 80, sides=5)
    _storm_fork(m, iron, copper, orb)


def _storm_fork(m, iron, copper, orb):
    """Two copper prongs bent like lightning bolts rising from an iron collar, the orb crackling between them."""
    m.lathe(iron, [(0.017, 0.41), (0.026, 0.425), (0.026, 0.44), (0.016, 0.455)], 10, cap_bottom=False)
    oc = np.array([0, 0.52, 0])
    for sd in (1, -1):                                                           # zig-zag bolts in the YZ plane
        pts = [(0, 0.44, sd * 0.012), (0, 0.47, sd * 0.04), (0, 0.5, sd * 0.03), (0, 0.535, sd * 0.052),
               (0, 0.565, sd * 0.036), (0, 0.61, sd * 0.05)]
        pts = [np.array(q, float) for q in pts]
        r0, r1 = (0.0065, 0.006, 0.0055, 0.005, 0.0045), (0.006, 0.0055, 0.005, 0.0045, 0.0008)
        for a, b, ra, rb in zip(pts, pts[1:], r0, r1):
            m.tube(copper, [a, b], [ra, rb], sides=5)
            m.ellipsoid(copper, ra, ra, ra, segs=6, rings=3, m=T(*a))
    m.tube(iron, [(0, 0.455, 0), (0, 0.49, 0)], [0.008, 0.004], sides=6)        # a spike under the orb
    m.ellipsoid(orb, 0.024, 0.024, 0.024, segs=10, rings=6, m=T(*oc))
    ANCHORS['tip'] = tuple(oc)


STAFFS = {'ash': staff_ash, 'bone': staff_bone, 'crystal': staff_crystal, 'storm': staff_storm}


STAFF_OUT = 0.0012   # a thin outline on the staffs (Drayton: less of the heavy outline)


def staff(kind):
    """The staff model: Body (the mesh), GemSocket (the bezel's centre, facing out) and Tip (the cast glow)."""
    ANCHORS.clear()
    m = Mesh('Staff', outline=STAFF_OUT, smooth=False)
    _turned(m, STAFFS[kind])                 # built facing +X, then turned so its face is toward the eye
    c, s_ = math.cos(FACE), math.sin(FACE)
    R = np.array([[c, 0, -s_], [0, 1, 0], [s_, 0, c]])
    gem, tip = R @ np.array(ANCHORS['gem']), R @ np.array(ANCHORS['tip'])
    root = Node('Staff')
    root.add(Node('Body', m), Node('GemSocket', t=tuple(gem)), Node('Tip', t=tuple(tip)))
    return root


def hand(style, mirror=False):
    H.CLASSES['_arc'] = HANDS[style]
    return H.hand('_arc', mirror)


def main():
    """python3 arcanist_rig.py [concepts OUT_DIR]: with no arguments writes the game's Arcanist hands (Scholar) and
    the four staffs; 'concepts' writes every hand direction to OUT_DIR for comparison renders."""
    here = os.path.dirname(os.path.abspath(__file__))
    if len(sys.argv) > 1 and sys.argv[1] == 'concepts':
        out = sys.argv[2] if len(sys.argv) > 2 else '/tmp/arc_models'
        os.makedirs(out, exist_ok=True)
        for s in HANDS:
            write_glb(os.path.join(out, f'arc_{s}_r.glb'), hand(s, True), [], smooth_tex=True)
            write_glb(os.path.join(out, f'arc_{s}_l.glb'), hand(s, False), [], smooth_tex=True)
        for k in STAFFS:
            write_glb(os.path.join(out, f'staff_{k}.glb'), staff(k), [], smooth_tex=True)
        return
    hands = os.path.join(here, '..', '..', 'assets', 'models', 'hands')
    staffs = os.path.join(here, '..', '..', 'assets', 'models', 'staff')
    os.makedirs(staffs, exist_ok=True)
    write_glb(os.path.join(hands, 'hand_arcanist_r.glb'), hand('scholar', True), [], smooth_tex=True)
    write_glb(os.path.join(hands, 'hand_arcanist_l.glb'), hand('scholar', False), [], smooth_tex=True)
    for k in STAFFS:
        write_glb(os.path.join(staffs, f'staff_{k}.glb'), staff(k), [], smooth_tex=True)
        print('staff', k)


if __name__ == '__main__':
    main()
