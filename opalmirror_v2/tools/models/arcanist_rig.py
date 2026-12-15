"""The Arcanist's hands and staffs, workshopped with Drayton (Dec 2026).

Hands (built with hands_rig's anatomy: palm, four fingers of different lengths curled round a grip, thumb, wrist and
forearm node), three directions:
  scholar   - fingerless aubergine leather glove with gold stitching and rolled hems, an opal signet ring, a flared
              gauntlet cuff, a fitted linen under-sleeve and a turned-back robe cuff with an embroidered band
  runes     - a bare hand with glowing rune lines traced over the back of the hand and up the fingers, gold rings,
              linen wraps at the wrist, a laced bracer and a loose rolled sleeve
  artificer - a full violet glove with brass thimble claws on two fingers, a brass focus holding an opal on the
              back of the hand, a bracer with a rune plate, and a layered bell sleeve

Staffs (one per staff type: ash, bone, crystal, storm), held in the left hand. Model origin = the middle of the grip,
the shaft along +Y; the front (the side the player sees) is +X. Each has a gem setting under the head and three scroll
sockets (Dash, Jump, Slide, top to bottom) between the hand and the head, drawn in one of three styles:
  cases   - little brass-capped glass scroll cases strapped to the shaft, the scroll glowing inside
  collars - brass rings with a glowing glyph band
  wraps   - paper bands wrapped round the shaft, an inked glyph glowing on the front, tied with cord

Run: python3 arcanist_rig.py OUT_DIR [concepts]"""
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
SOCKET_Y = (0.27, 0.2, 0.13)     # Dash, Jump, Slide (top to bottom)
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
    return _mat(name, ['#d8ccb0', '#c8b898', '#e4dac4', '#a89878'], [40, 30, 20, 10], seed, rough=0.8)


def _grip_wrap(m, seed, r=0.0255):
    wrap = _bands('grip_wrap', ['#4a3226', '#3a261c', '#5a3e2e', '#3a261c'], seed, h=4)
    hel = []
    for k in range(90):
        t = k / 89
        a = 2 * math.pi * 9 * t
        hel.append((r * math.cos(a), GRIP[0] + (GRIP[1] - GRIP[0]) * t, r * math.sin(a)))
    m.tube(wrap, [(0, GRIP[0] - 0.002, 0), (0, GRIP[1] + 0.002, 0)], [r - 0.001, r - 0.001], sides=12)
    m.tube(wrap, hel, [0.0042] * 90, sides=5)


FACE = float(os.environ.get("ARC_FACE", "0"))   # where round the shaft (rad about +Y from +X) the sockets and gem face: toward the player's eye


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


def _sockets(m, style, colors, shaft_r, seed=0):
    _turned(m, lambda mm: _sockets0(mm, style, colors, shaft_r, seed))


def _sockets0(m, style, colors, shaft_r, seed=0):
    """The three scroll sockets on the shaft's front (+X), Dash at the top."""
    brass = _brass(61 + seed)
    for i, (y, col) in enumerate(zip(SOCKET_Y, colors)):
        glow = _glow(f'socket_{i}', SPELL[col], 200 + i, amt=1.1)
        if style == 'cases':
            # a strap round the shaft holding a little glass case on the front
            m.tube(brass, [(0, y - 0.006, 0), (0, y + 0.006, 0)], [shaft_r + 0.002] * 2, sides=12)
            x0 = shaft_r + 0.009
            m.tube(brass, [(x0, y - 0.028, 0), (x0, y - 0.02, 0)], [0.0085, 0.0085], sides=8)
            m.tube(brass, [(x0, y + 0.02, 0), (x0, y + 0.028, 0), (x0, y + 0.032, 0)], [0.0085, 0.0085, 0.004], sides=8)
            m.tube(glow, [(x0, y - 0.02, 0), (x0, y + 0.02, 0)], [0.0072, 0.0072], sides=8)
            for a in (0.6, -0.6, math.pi):                      # cage bars over the glass
                p = np.array([x0 + 0.0078 * math.cos(a), 0, 0.0078 * math.sin(a)])
                m.tube(brass, [p + (0, y - 0.02, 0), p + (0, y + 0.02, 0)], [0.0011] * 2, sides=4)
        elif style == 'collars':
            m.lathe(brass, [(shaft_r + 0.001, y - 0.016), (shaft_r + 0.006, y - 0.013), (shaft_r + 0.006, y - 0.007),
                            (shaft_r + 0.0045, y - 0.006)], 14, cap_bottom=False, cap_top=False)
            m.lathe(glow, [(shaft_r + 0.0042, y - 0.006), (shaft_r + 0.0042, y + 0.006)], 14, cap_bottom=False,
                    cap_top=False)
            m.lathe(brass, [(shaft_r + 0.0045, y + 0.006), (shaft_r + 0.006, y + 0.007), (shaft_r + 0.006, y + 0.013),
                            (shaft_r + 0.001, y + 0.016)], 14, cap_bottom=False, cap_top=False)
            # glyph studs standing proud of the band
            for a in np.linspace(0, 2 * math.pi, 6, endpoint=False):
                p = np.array([(shaft_r + 0.0048) * math.cos(a), y, (shaft_r + 0.0048) * math.sin(a)])
                m.rock(brass, 0.0022, 300 + i, T(*p), squash=1.0)
        else:  # wraps
            paper = _linen(f'paper_{i}', 210 + i, '#e8dcc0')
            m.tube(paper, [(0, y - 0.018, 0), (0, y + 0.018, 0)], [shaft_r + 0.0012] * 2, sides=14)
            mm = np.eye(4); mm[:3, 0], mm[:3, 1], mm[:3, 2] = (0, 0, -1), (0, 1, 0), (1, 0, 0)
            mm[:3, 3] = (shaft_r + 0.0012, y, 0)
            gl = _glyph(f'glyph_{i}', SPELL[col], i)
            m.slab(gl, [(-0.008, -0.015), (0.008, -0.015), (0.008, 0.015), (-0.008, 0.015)], 0.0009, mm, back=False)
            cord = _mat('cord', ['#8a2a2a', '#a83a34', '#6a1e20'], [40, 40, 20], 220, size=4, rough=0.9)
            for dy in (-0.019, 0.019):
                m.tube(cord, [(0, y + dy - 0.0015, 0), (0, y + dy + 0.0015, 0)], [shaft_r + 0.0028] * 2, sides=12)
            # the knot and two short tails on the left side
            kp = np.array([0, y - 0.019, shaft_r + 0.003])
            m.ellipsoid(cord, 0.003, 0.003, 0.003, segs=6, rings=4, m=T(*kp))
            for dx in (-0.004, 0.004):
                m.tube(cord, [kp, kp + (dx, -0.012, 0.002), kp + (dx * 1.5, -0.02, 0.001)], [0.0014, 0.0013, 0.0009], sides=4)


def _glyph(name, col, seed):
    """A painted glyph on paper: a bright stroke pattern in the spell's colour, glowing."""
    n = 8 * HI
    rng = np.random.default_rng(seed + 40)
    g = np.zeros((14, 8))
    g[1:13, 3:5] = 1                                    # spine
    for r in rng.choice(range(2, 12), 4, replace=False):
        a, b = sorted(rng.integers(1, 7, 2)); g[r, a:b + 1] = 1
    g[0, 2:6] = 1; g[13, 2:6] = 1
    big = np.kron(g, np.ones((HI, HI)))
    paper = np.broadcast_to(hexc('#e8dcc0').astype(float), big.shape + (3,))
    c = hexc(col).astype(float)
    a = paper * (1 - big[..., None]) + c * big[..., None]
    em = tuple(c / 255 * 0.9)
    return Material(name, to_img(a.astype(np.uint8)), emissive=em, emissive_tex=True, rough=0.8)


def _gem_setting(m, y, shaft_r, gem):
    _turned(m, lambda mm: _gem_setting0(mm, y, shaft_r, gem))


def _gem_setting0(m, y, shaft_r, gem):
    brass = _brass(62)
    gm = _glow('staff_gem', GEMS[gem], 230, amt=0.5)
    x0 = shaft_r + 0.004
    m.lathe(brass, [(0.011, 0.0), (0.012, 0.003), (0.009, 0.005)], 8, _along((1, 0, 0), (x0, y, 0)), cap_bottom=False)
    m.rock(gm, 0.0085, 231, _along((1, 0, 0), (x0 + 0.006, y, 0)), squash=0.8)


def staff_ash(m, sockets, colors, gem):
    wood = _wood('ashwood', 101)
    leaf = _mat('leaf', ['#4a8a3a', '#5aa04a', '#3a6e2e', '#6ab45a'], [40, 30, 20, 10], 102, rough=0.7)
    orb = _glow('ash_orb', '#5ad070', 103, amt=0.7)
    path, radii = [], []
    for k in range(24):                                  # a slightly crooked shaft
        y = -0.85 + 1.25 * k / 23
        path.append((0.004 * math.sin(y * 7.0) + 0.003 * math.sin(y * 17), y, 0.004 * math.cos(y * 5.0)))
        radii.append(0.0205 + 0.003 * (1 - k / 23) + 0.0012 * math.sin(k * 2.3))
    m.tube(wood, path, radii, sides=9)
    _grip_wrap(m, 104)
    _sockets(m, sockets, colors, 0.021)
    _gem_setting(m, 0.33, 0.02, gem)
    # the head: the shaft splits into three tines curling up round a glowing seed
    top = np.array(path[-1])
    oc = top + (0, 0.1, 0)
    for a in np.linspace(0, 2 * math.pi, 3, endpoint=False) + 0.3:
        o = np.array([math.cos(a), 0, math.sin(a)])
        pts = [top - (0, 0.02, 0) + o * 0.006, top + (0, 0.03, 0) + o * 0.02, oc - (0, 0.03, 0) + o * 0.034,
               oc + (0, 0.02, 0) + o * 0.03, oc + (0, 0.055, 0) + o * 0.012, oc + (0, 0.07, 0) - o * 0.002]
        m.tube(wood, pts, [0.011, 0.01, 0.008, 0.006, 0.004, 0.0015], sides=6)
    m.ellipsoid(orb, 0.026, 0.028, 0.026, segs=10, rings=6, m=T(*oc))
    # two leaves sprouting from the fork, out to the sides
    for sd in (1, -1):
        base = top + (0, 0.025, 0) + np.array([0, 0, sd * 0.012])
        pts = [(0, 0), (0.012, 0.02), (0.016, 0.05), (0.0, 0.075), (-0.012, 0.045), (-0.008, 0.02)]
        mm = np.eye(4)
        z = np.array([0, 0.25, sd]); z /= np.linalg.norm(z)
        yv = np.array([0.15, 0.45, sd * 0.9]); yv -= z * np.dot(z, yv); yv /= np.linalg.norm(yv)
        xv = np.cross(yv, z)
        mm[:3, 0], mm[:3, 1], mm[:3, 2], mm[:3, 3] = z, yv, np.cross(z, yv), base
        m.slab(leaf, pts, 0.002, mm, front_uv='planar')
        m.tube(wood, [base, base + yv * 0.04], [0.0025, 0.0012], sides=4)   # the leaf's rib


def staff_bone(m, sockets, colors, gem):
    bone = _bone_mat('bone', 111)
    bone_dk = _mat('bone_dark', ['#9a8a6a', '#8a7a5c', '#aa9a7a'], [40, 35, 25], 112, rough=0.85)
    eye = _glow('skull_eyes', '#cc8cff', 113, amt=1.2)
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
    _sockets(m, sockets, colors, 0.021)
    _gem_setting(m, 0.33, 0.021, gem)
    # the skull: cranium, brow, cheekbones, a jaw, two curling horns; glowing eyes
    sk = np.array([0.0, 0.43, 0.0])
    m.ellipsoid(bone, 0.04, 0.042, 0.043, segs=12, rings=7, m=T(*sk))
    m.ellipsoid(bone, 0.034, 0.026, 0.032, segs=10, rings=5, m=T(*(sk + (0.02, -0.024, 0))))      # face
    m.tube(bone, [sk + (0.036, 0.004, -0.03), sk + (0.044, 0.006, 0), sk + (0.036, 0.004, 0.03)], [0.007, 0.008, 0.007],
           sides=6)                                                                                  # brow ridge
    for sd in (-1, 1):
        e = sk + (0.036, -0.008, sd * 0.016)
        m.ellipsoid(bone_dk, 0.008, 0.009, 0.009, segs=8, rings=4, m=T(*e))
        m.ellipsoid(eye, 0.004, 0.005, 0.005, segs=6, rings=4, m=T(*(e + (0.006, 0, 0))))
        hp = [sk + (0.0, 0.026, sd * 0.032), sk + (-0.012, 0.05, sd * 0.05), sk + (-0.035, 0.056, sd * 0.052),
              sk + (-0.046, 0.04, sd * 0.045), sk + (-0.04, 0.026, sd * 0.04)]
        m.tube(bone_dk, hp, [0.011, 0.009, 0.007, 0.005, 0.0015], sides=7)
    m.tube(bone_dk, [sk + (0.03, -0.038, -0.018), sk + (0.046, -0.04, 0), sk + (0.03, -0.038, 0.018)],
           [0.006, 0.007, 0.006], sides=6)                                                           # jaw / teeth row
    m.tube(bone, [(0, 0.36, 0), sk - (0, 0.03, 0)], [0.019, 0.016], sides=9)


def staff_crystal(m, sockets, colors, gem):
    steel = _steel('staff_steel', 121, light='#c8ccd8', mid='#a8acbc', dark='#7a7e8e')
    crystal = Material('staff_crystal', _soft_img(['#a8d8ff', '#d8f0ff', '#78b0e8'], 122, 6),
                       emissive=(0.35, 0.6, 0.9), emissive_tex=True, rough=0.08)
    m.tube(steel, [(0, -0.85, 0), (0, 0.4, 0)], [0.019, 0.0175], sides=10)
    for y in (-0.45, -0.2, 0.36):
        m.lathe(steel, [(0.019, y - 0.008), (0.024, y - 0.004), (0.024, y + 0.004), (0.019, y + 0.008)], 10,
                cap_bottom=False, cap_top=False)
    _grip_wrap(m, 124)
    _sockets(m, sockets, colors, 0.019)
    _gem_setting(m, 0.33, 0.019, gem)
    # four prongs gripping a long crystal point
    base = np.array([0, 0.4, 0])
    m.lathe(steel, [(0.018, 0.0), (0.026, 0.012), (0.02, 0.022)], 10, T(*base), cap_bottom=False)
    for a in np.linspace(0, 2 * math.pi, 4, endpoint=False) + math.pi / 4:
        o = np.array([math.cos(a), 0, math.sin(a)])
        m.tube(steel, [base + (0, 0.01, 0) + o * 0.02, base + (0, 0.04, 0) + o * 0.026, base + (0, 0.07, 0) + o * 0.02,
                       base + (0, 0.08, 0) + o * 0.014], [0.004, 0.0035, 0.003, 0.0012], sides=5)
    m.tube(crystal, [base + (0, 0.01, 0), base + (0, 0.04, 0), base + (0, 0.12, 0), base + (0, 0.2, 0)],
           [0.012, 0.022, 0.018, 0.0], sides=6)


def staff_storm(m, sockets, colors, gem):
    iron = _mat('storm_iron', ['#3a3e4a', '#464a58', '#30343e', '#525868'], [40, 30, 20, 10], 131, rough=0.55,
                metal=0.6)
    copper = _mat('copper', ['#c06a3a', '#d88048', '#9a5028', '#e89a60'], [40, 30, 20, 10], 132, size=4, rough=0.35,
                  metal=0.8)
    orb = _glow('storm_orb', '#78a8ff', 133, amt=1.0)
    m.tube(iron, [(0, -0.85, 0), (0, 0.42, 0)], [0.018, 0.017], sides=10)
    _grip_wrap(m, 134)
    _sockets(m, sockets, colors, 0.018)
    _gem_setting(m, 0.3, 0.018, gem)
    hel = []
    for k in range(80):                                 # a copper coil below the head
        t = k / 79
        a = 2 * math.pi * 11 * t
        hel.append((0.0215 * math.cos(a), 0.34 + 0.07 * t, 0.0215 * math.sin(a)))
    m.tube(copper, hel, [0.0032] * 80, sides=5)
    # the crescent cradle and the orb
    oc = np.array([0, 0.5, 0])
    m.lathe(iron, [(0.017, 0.41), (0.024, 0.43), (0.014, 0.45)], 10, cap_bottom=False)
    for sd in (1, -1):
        pts = [(0, 0.44, sd * 0.01), (0, 0.46, sd * 0.03), (0, 0.5, sd * 0.042), (0, 0.54, sd * 0.034),
               (0, 0.565, sd * 0.018)]
        m.tube(copper, pts, [0.006, 0.0055, 0.005, 0.0035, 0.0012], sides=6)
    m.ellipsoid(orb, 0.024, 0.024, 0.024, segs=10, rings=6, m=T(*oc))
    m.tube(copper, [(0.0, 0.53, 0.0), (0.0, 0.6, 0.0)], [0.003, 0.0004], sides=4)   # a lightning rod tip


STAFFS = {'ash': staff_ash, 'bone': staff_bone, 'crystal': staff_crystal, 'storm': staff_storm}


def staff(kind, sockets='cases', colors=('firebolt', 'frost', 'arcane'), gem='ruby'):
    m = Mesh('Staff', outline=H.OUT, smooth=False)
    STAFFS[kind](m, sockets, colors, gem)
    root = Node('Staff')
    root.add(Node('Body', m))
    return root


def hand(style, mirror=False):
    H.CLASSES['_arc'] = HANDS[style]
    return H.hand('_arc', mirror)


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else '/tmp/arc_models'
    os.makedirs(out, exist_ok=True)
    for s in HANDS:
        write_glb(os.path.join(out, f'arc_{s}_r.glb'), hand(s, True), [], smooth_tex=True)
        write_glb(os.path.join(out, f'arc_{s}_l.glb'), hand(s, False), [], smooth_tex=True)
        print('hand', s)
    for k in STAFFS:
        write_glb(os.path.join(out, f'staff_{k}.glb'), staff(k), [], smooth_tex=True)
        print('staff', k)
    for st in ('collars', 'wraps'):
        write_glb(os.path.join(out, f'staff_ash_{st}.glb'), staff('ash', st), [], smooth_tex=True)


if __name__ == '__main__':
    main()
