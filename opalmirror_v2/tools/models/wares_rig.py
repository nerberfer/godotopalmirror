"""The items that had only an icon, as 3D models (Dec 22 2026, for the merchant's cloak, which shows what he is really selling):
gems, body armour, boots, chains, gloves, scrolls, flasks and the healing draught. Weapon heads, shafts, shield parts, staffs and
hooks already have models of their own (scripts/World/ware_model.gd picks between them).

Run: python3 wares_rig.py [out.glb]   -> assets/models/props/wares.glb (about 20 s; needs numpy, scipy, scikit-image, bpy)

One node per item, named like its icon in assets/weapons/icons (<kind>_<type>), coloured from it, plus `potion`. Each hangs down
from its origin, its front +Z. Metres, about life size."""
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import glb_kit
from chest_rig import spike
from merchant_kit import *
from glb_kit import Node, write_glb

glb_kit.PX_PER_M = 110.0                                                    # small things, seen close
OUT = os.path.join(ASSETS, 'props', 'wares.glb')
STEEL = ramp('#14151b', '#24262e', '#3a3d48', '#555965', '#737784', '#9196a4', '#b0b5c2', '#d0d5e0', '#f2f5fb')
G = Goods()
OUTLINE = 0                                                                 # the game draws the line (Outline.apply)


def shades(name, cols, glow=0.0):
    return [flat('%s%d' % (name, i), c, glow) for i, c in enumerate(cols)]


def ramp_of(dark, light, n=9):
    a, b = (np.array(ramp(c)[0], float) for c in (dark, light))
    return [tuple(int(v) for v in a + (b - a) * (i / (n - 1)) ** 1.15) for i in range(n)]


# ===================================================================== gems: brilliant cut, in a brass claw
GEMS = dict(ruby=('#ffb4ac', '#e06a70', '#b03a48', '#7c1c34', '#48081e'), sapphire=('#c4d4ff', '#7a96e0', '#4666bc', '#28408c', '#0e1c58'),
            emerald=('#c0ffc8', '#66bc80', '#3a8a5c', '#1f5c44', '#063028'), topaz=('#fff0a0', '#e0bc58', '#b08c38', '#7c5c20', '#48300e'),
            amethyst=('#f0c8ff', '#b080d0', '#8450a8', '#54307c', '#2c1050'), opal=('#eefcf4', '#b4d8dc', '#7ea4bc', '#54749c', '#24406c'),
            malachite=('#88e8b4', '#3cb07c', '#1e8054', '#0e543a', '#043024'))


def gem(k):
    m = Mesh('gem_' + k, OUTLINE)
    c = shades('w_gem_%s' % k, GEMS[k], 0.08)
    n, rnd = 8, np.random.default_rng(4)
    ring = lambda r, y, o=0.0: [np.array((r * math.sin(math.tau * (i + o) / n), y, r * 0.72 * math.cos(math.tau * (i + o) / n))) for i in range(n)]
    mid = np.array((0, -0.12, 0))
    top, up, girdle, low = ring(0.045, -0.052), ring(0.076, -0.072, 0.5), ring(0.092, -0.105), ring(0.056, -0.165, 0.5)
    tip = np.array((0, -0.215, 0))
    lit = lambda p: int(np.clip(2.1 - 2.3 * ((p - mid) / np.linalg.norm(p - mid) @ (-0.5, 0.75, 0.43)) + rnd.uniform(-0.8, 0.8), 0, 4))

    def f(*p):
        face(m, c[lit(np.mean(p, 0))], p, mid)
    f(*top)
    for i in range(n):
        j = (i + 1) % n
        f(top[i], top[j], up[i]); f(up[i], up[j], top[j]); f(up[i], girdle[i], girdle[j]); f(up[i], up[j], girdle[j])
        f(girdle[i], girdle[j], low[i]); f(low[i], low[j], girdle[j]); f(low[i], low[j], tip)
    if k == 'malachite':                                                    # banded, not clear
        for y, r in ((-0.09, 0.0862), (-0.128, 0.0795), (-0.15, 0.0668)):
            m.lathe(c[4], [(r, y - 0.004), (r * 1.01, y + 0.004)], 8, S(1.02, 1, 0.75), cap_bottom=False, cap_top=False)
    m.lathe(G.brass.mid, [(0.05, -0.058), (0.05, -0.046), (0.02, -0.03), (0.012, -0.012)], 8, S(1, 1, 0.74))
    for i in range(4):
        a = math.tau * (i + 0.5) / 4
        P = lambda r, y: (r * math.sin(a), y, r * 0.74 * math.cos(a))
        m.tube(G.brass.hi, [P(0.046, -0.05), P(0.082, -0.074), P(0.097, -0.106), P(0.09, -0.124)], [0.007, 0.007, 0.006, 0.004], 5)
    torus(m, G.brass, (0, -0.005, 0), (0, 0, 1), 0.012, 0.004, 8, 5)
    return m


# ===================================================================== flasks and the healing draught
GLASS = ('#54707c', '#8ca4ae', '#b4c8d0', '#e8f6fa')


def bottle(name, prof, fill, liquid, segs=12, sq=1.0, cork=0.02, band=None):
    """prof: (radius, y) from the bottom up; the liquid stands up to `fill`."""
    m = Mesh(name, OUTLINE)
    glass = Tone('w_glass', metal(GLASS, 9, wear=0.1), hi=1.15)
    wet = Tone('w_' + name, metal(liquid, 9, wear=0.25), glow=0.12)
    X = S(1, 1, sq)
    r_at = lambda y: float(np.interp(y, [p[1] for p in prof], [p[0] for p in prof]))
    low = [p for p in prof if p[1] < fill] + [(r_at(fill), fill)]
    k = max(1, len(low) // 2)
    m.lathe(wet.lo, low[:k + 1], segs, X, cap_top=False)
    m.lathe(wet.mid, low[k:], segs, X, cap_bottom=False, cap_top=False)
    m.lathe(wet.hi, [(r_at(fill), fill), (r_at(fill + 0.012), fill + 0.012)], segs, X, cap_bottom=False, cap_top=False)
    m.lathe(glass.mid, [(r_at(fill + 0.012), fill + 0.012)] + [p for p in prof if p[1] > fill + 0.012], segs, X, cap_bottom=False)
    y, r = prof[-1][1], prof[-1][0]
    m.lathe(glass.hi, [(r * 1.35, y - 0.012), (r * 1.4, y - 0.004), (r * 1.3, y)], segs, X)
    m.cork = Mesh(name + '_cork', OUTLINE)
    m.cork.lathe(G.wood.mid, [(cork * 0.85, y - 0.002), (cork, y + 0.022), (cork * 0.95, y + 0.03)], 8, X)
    # a streak of light on the shoulder
    s = [(-0.62 * r_at(q) * 1.03, q, 0.8 * r_at(q) * sq * 1.03) for q in np.linspace(prof[1][1] + 0.03, fill + 0.02, 4)]
    m.tube(flat('w_shine', '#e8f4f8', 0.15), s, [0.002, 0.005, 0.005, 0.002], 4)
    return m


def flask(k):
    if k == 'potion':                                                       # a dose of healing: the pickup's sprite
        return bottle('potion', [(0.03, -0.25), (0.066, -0.236), (0.083, -0.2), (0.078, -0.162), (0.05, -0.125), (0.024, -0.106), (0.022, -0.055)], -0.15, ('#8c1a28', '#cc3038', '#f47868', '#ffc4b4'), cork=0.024)
    name = 'flask_' + k
    if k == 'tonic':
        return bottle(name, [(0.03, -0.25), (0.062, -0.236), (0.078, -0.2), (0.072, -0.162), (0.042, -0.128), (0.02, -0.108), (0.019, -0.05)], -0.195, ('#8c1a28', '#cc2c3c', '#f05060', '#ffc4b4'), cork=0.02)
    if k == 'deep':
        m = bottle(name, [(0.075, -0.25), (0.09, -0.238), (0.092, -0.15), (0.074, -0.115), (0.03, -0.09), (0.027, -0.05)], -0.14, ('#54185c', '#8c2c94', '#c050c8', '#f0a8f4'), segs=8, sq=0.72, cork=0.03)
        return m
    if k == 'quick':                                                        # a slim vial in gold rings
        m = bottle(name, [(0.02, -0.26), (0.036, -0.245), (0.036, -0.06), (0.024, -0.045), (0.022, -0.03)], -0.075, ('#3c6ca4', '#6ca4dc', '#a0d0f4', '#e0f4ff'), cork=0.022)
        for y in (-0.215, -0.15, -0.085):
            torus(m, G.gold, (0, y, 0), (0, 1, 0.001), 0.038, 0.006, 12, 5)
        return m
    m = Mesh(name, OUTLINE)                                                 # draught: a clay jug
    clay = Tone('w_jug', np.asarray(tile([(140, 88, 58), (168, 108, 74), (188, 124, 86), (206, 146, 104)], 5, 32, spread=3.0))[..., :3].astype(float))
    m.lathe(clay.lo, [(0.055, -0.25), (0.078, -0.232)], 12)
    m.lathe(clay.mid, [(0.078, -0.232), (0.088, -0.18), (0.084, -0.14), (0.06, -0.105), (0.03, -0.085), (0.027, -0.05)], 12, cap_bottom=False)
    m.lathe(clay.hi, [(0.036, -0.06), (0.036, -0.045)], 10)
    m.lathe(flat('w_jugband', '#62b848', 0.25), [(0.0885, -0.196), (0.0905, -0.18), (0.0885, -0.162)], 12, cap_bottom=False, cap_top=False)
    m.cork = Mesh(name + '_cork', OUTLINE)
    m.cork.lathe(G.wood.mid, [(0.024, -0.047), (0.026, -0.02)], 8)
    m.tube(clay.mid, [(0.07, -0.115, 0), (0.115, -0.115, 0), (0.125, -0.15, 0), (0.115, -0.185, 0), (0.082, -0.195, 0)], [0.011] * 5, 6)
    return m


# ===================================================================== scrolls: a roll of parchment, its spell caught in an orb
SCROLLS = dict(firebolt=('#7c2408', '#c84814', '#f47828', '#ffd890'), frost=('#1c4c74', '#4084b4', '#70b4e0', '#d8f4ff'), spark=('#483878', '#7868b4', '#a498e0', '#ece4ff'),
               stone=('#5c4020', '#8c6838', '#b89058', '#f0d8a0'), ward=('#6c5c14', '#a89434', '#d8c454', '#fff8b0'), blink=('#145c50', '#2c9880', '#60d0ac', '#d4ffe8'))


def scroll(k):
    m = Mesh('scroll_' + k, OUTLINE)
    paper = Tone('w_paper', np.asarray(tile([(132, 112, 82), (166, 146, 110), (194, 174, 136), (214, 196, 158)], 7, 32, spread=3.0))[..., :3].astype(float))
    c = np.array((0, -0.16, 0))
    d = np.array((math.sin(math.radians(24)), math.cos(math.radians(24)), 0))
    X = T(*c) @ Rz(-24)
    m.lathe(paper.mid, [(0.04, -0.135), (0.043, -0.06), (0.041, 0.06), (0.04, 0.135)], 12, X, cap_top=False, cap_bottom=False)
    for e in (-1, 1):
        m.lathe(paper.hi, [(0.047, e * 0.125 - 0.018), (0.05, e * 0.125), (0.047, e * 0.125 + 0.018)], 12, X)              # the wound ends, their edges furled
        m.lathe(G.wood.lo, [(0.016, e * 0.155 - 0.014), (0.018, e * 0.155 + 0.014)], 8, X)
        m.lathe(G.wood.mid, [(0.045, e * 0.04 - 0.006), (0.046, e * 0.04 + 0.006)], 12, X)
    P = lambda x, y, z: tuple(xf(X, [(x, y, z)])[0])
    o = shades('w_orb_' + k, SCROLLS[k], 0.12)
    at = np.array(P(0, 0, 0.04))
    n, rings = 10, 7
    q = lambda i, j: at + 0.05 * np.array((math.sin(math.pi * i / rings) * math.sin(math.tau * j / n), math.cos(math.pi * i / rings), math.sin(math.pi * i / rings) * math.cos(math.tau * j / n)))
    for i in range(rings):
        for j in range(n):
            p = [q(i, j), q(i, j + 1), q(i + 1, j + 1), q(i + 1, j)]
            p = p[1:] if i == 0 else (p[:3] if i == rings - 1 else p)
            w = ((np.mean(p, 0) - at) / 0.05) @ (-0.45, 0.6, 0.66)
            face(m, o[int(np.clip(1.2 + 2.3 * w, 0, 3))], p, at)
    torus(m, G.brass, at + (0, 0, 0.004), (0, 0, 1), 0.052, 0.007, 14, 5)
    return m


# ===================================================================== the grapple's chains, coiled
def chain(k):
    m = Mesh('chain_' + k, OUTLINE)
    if k == 'spring':
        t = np.linspace(0, 1, 82)
        m.tube(G.brass.mid, [(0.065 * math.cos(a * math.tau * 8), -0.03 - 0.22 * a, 0.065 * math.sin(a * math.tau * 8)) for a in t], [0.0105] * 82, 6)
        for y in (-0.03, -0.25):
            m.lathe(G.iron.mid, [(0.03, y - 0.01), (0.078, y - 0.008), (0.078, y + 0.008), (0.03, y + 0.01)], 12)
        torus(m, G.iron, (0, -0.008, 0), (0, 0, 1), 0.018, 0.006, 8, 5)
        return m
    if k == 'rope':
        cord = Tone('w_cord', np.asarray(tile([(120, 88, 46), (156, 120, 66), (186, 148, 88), (214, 182, 120)], 2, 32, spread=3.0))[..., :3].astype(float))
        for i, (R, z, y) in enumerate(((0.115, 0.012, 0), (0.093, 0.02, 0.003), (0.112, 0.036, -0.005), (0.09, 0.045, 0.004), (0.104, 0.06, -0.002))):
            torus(m, cord, (0, -0.135 + y, z), (0.04 * (i % 2), 0.05 * (i % 3 - 1), 1), R, 0.0135, 20, 6)
        for a in (0.2, 2.4, 4.4):                                             # bound in three places
            d = np.array((math.sin(a), math.cos(a), 0))
            torus(m, G.wood, (d[0] * 0.103, -0.135 + d[1] * 0.103, 0.036), (d[1], -d[0], 0), 0.036, 0.007, 10, 5)
        return m
    iron = G.iron if k == 'iron' else Tone('w_dark', metal(('#1c1822', '#3a3444', '#5c5468', '#8c849c'), 5))
    loops = ((0.105, 0.0, 12), (0.1, 0.036, 12)) if k == 'iron' else ((0.115, 0.0, 16), (0.085, 0.006, 12), (0.112, 0.034, 16), (0.082, 0.038, 12))
    r = 0.028 if k == 'iron' else 0.022
    for R, z, n in loops:
        for i in range(n):
            a = math.tau * (i + 0.5 * (z > 0.01)) / n
            d, t = np.array((math.sin(a), math.cos(a), 0)), np.array((math.cos(a), -math.sin(a), 0))
            nrm = np.array((0, 0, 1.0)) if i % 2 else d
            at = np.array((0, -0.135, z + 0.01)) + d * R
            side = np.cross(nrm, t)
            L, w, th = math.pi * R / n * 1.38, r * 0.62, r * 0.26
            pts = [at + t * L * math.cos(q) + side * w * math.sin(q) for q in np.linspace(0, math.tau, 8)]
            for p0, p1 in zip(pts, pts[1:]):
                m.tube(iron.hi if (p0 + p1)[1] / 2 > at[1] + 0.004 else iron.mid, [p0, p1], [th] * 2, 4)
    return m


# ===================================================================== worn things, sculpted
def plain(p, stone, fine=True, folds=(), scale=1.0):
    n = sculpt_kit._smooth_noise(np.asarray(p, float), 0.05, 5) * 0.0012
    return n, np.clip(sculpt_kit._smooth_noise(np.asarray(p, float), 0.09, 8) - 1.2, 0, 1) * 0.3


sculpt_kit.relief = plain
band = lambda v, a, b: (v > a) & (v < b)


def armor(k):
    """A cuirass, jack or hauberk hung by its shoulders."""
    s = Sculpt(0.0062, (-0.31, -0.5, -0.19), (0.31, 0.06, 0.19), ('Body',))
    plate = k == 'plate'
    s.blob('Body', (0, -0.15, 0), (0.165, 0.15, 0.095), k=0.03)
    s.blob('Body', (0, -0.315, -0.002), (0.135 if plate else 0.152, 0.15, 0.085), k=0.05)
    for sd in (-1, 1):
        s.limb('Body', [(sd * 0.06, -0.035, -0.005, 0.034), (sd * 0.14, -0.07, 0, 0.052)], 0.03)
        if plate:
            for i in range(3):                                                 # lames of the pauldron
                s.blob('Body', (sd * (0.165 + 0.018 * i), -0.062 - 0.036 * i, 0), (0.072 - 0.008 * i, 0.034, 0.08 - 0.006 * i), rotz(sd * -28), 0.004)
        else:
            s.limb('Body', [(sd * 0.14, -0.075, 0, 0.057), (sd * 0.205, -0.155, 0.004, 0.052)], 0.02)
    if plate:
        s.blob('Body', (0, -0.165, 0.038), (0.138, 0.115, 0.066), k=0.012)       # the breastplate, keeled down the middle
        s.limb('Body', [(0, -0.075, 0.066, 0.012), (0, -0.17, 0.096, 0.014), (0, -0.265, 0.066, 0.01)], 0.03)
        for y in (-0.31, -0.355, -0.4):
            s.limb('Body', [(-0.105, y, 0.045, 0.02), (0, y - 0.012, 0.075, 0.022), (0.105, y, 0.045, 0.02)], 0.006)
    else:
        for x in ((-0.09, -0.03, 0.03, 0.09) if k == 'gambeson' else (-0.07, 0.05)):                                      # seams, or folds
            s.carve([(x * w, y, 0.13) for y, w in ((-0.08, 0.9), (-0.2, 1), (-0.3, 0.95), (-0.42, 1.1))], 0.034, 0.012)
    holes = [((0, 0.005, 0.012), (0.066, 0.062, 0.062)), ((0, -0.49, 0), (0.13, 0.06, 0.07))]
    if not plate:
        holes += [((sd * 0.238, -0.198, 0.004), (0.04, 0.045, 0.045)) for sd in (-1, 1)]
    for c, r in holes:
        blobcut(s, c, r, k=0.008)
    cut = lambda p: np.any([np.linalg.norm((p - np.array(c)) / (np.array(r) * 1.1), axis=1) < 1 for c, r in holes], 0)
    ramps = dict(chain=dict(skin=ramp_of('#101218', '#6c717e'), alt=ramp_of('#1c1f28', '#8f95a3'), trim=TAN), gambeson=dict(skin=ramp_of('#22200f', '#b8b078'), alt=ramp_of('#16150a', '#8c8658'), trim=TAN),
                 leather=dict(skin=ramp_of('#24110a', '#b07848'), alt=ramp_of('#180b06', '#7c5030'), trim=ramp_of('#140c08', '#6c4c34')), plate=dict(skin=STEEL, alt=STEEL[2:] + STEEL[-2:], trim=GOLDC))[k]

    def zones(p, n):
        x, y, z = p.T
        belt = band(y, -0.325, -0.288) & (np.abs(x) < 0.17)
        if k == 'chain':                                                       # rings, a row dark, a row light
            alt = (np.sin(x * 330 + math.pi * (np.floor(y * 75) % 2)) > 0.1)
            hem = band(y, -0.455, -0.43) | False
        elif k == 'gambeson':
            alt = np.abs(((x + y) * 17) % 1 - 0.5) > 0.42
            alt |= np.abs(((x - y) * 17) % 1 - 0.5) > 0.42
            hem = y < -0.43
        elif k == 'leather':
            alt = (np.abs(np.abs(x) - 0.072) < 0.006) | (y < -0.415)
            hem = np.zeros(len(p), bool)
        else:
            alt = (n[:, 1] > 0.55)
            belt = np.zeros(len(p), bool)
            hem = (np.abs(x) < 0.1) & (np.linalg.norm((p - (0, 0.005, 0.012)) / (0.09, 0.085, 0.085), axis=1) < 1) | (y < -0.428)
        return [('alt', alt), ('trim', belt | hem), ('black', cut(p))]
    m = finish(s, 'armor_' + k, 2600, 150, OUTLINE, ramps=dict(ramps, black=BLACK), low=False, lift=1.15, zones=zones)[0]
    if plate:                                                               # the blue star on its breast
        for q in range(4):
            a = math.pi / 2 * q
            d, t = np.array((math.sin(a), math.cos(a), 0)), np.array((math.cos(a), -math.sin(a), 0))
            c = np.array((0, -0.165, s.hit((0, -0.165, 0.5), (0, 0, -1), 1.0)[0][2] + 0.014))
            for e in (-1, 1):
                face(m, flat('w_star%d' % (e > 0), '#7ce8ff' if e > 0 else '#c8f8ff', 1.0), [c, c + d * (0.05 if q % 2 else 0.062) - (0, 0, 0.012), c + (d + e * t) * 0.013 - (0, 0, 0.004)], c - (0, 0, 1))
    else:
        disc(m, G.brass, s.hit((0, -0.306, 0.5), (0, 0, -1), 1.0)[0], (0, 0, 1), 0.012, 0.024, 0.008, 8)
    # the bar it hangs from
    m.tube(G.wood.mid, [(-0.1, -0.03, 0), (0.1, -0.03, 0)], [0.009] * 2, 6)
    G.rope_(m, [(-0.07, -0.028, 0), (0, 0.03, 0), (0.07, -0.028, 0)], 0.005)
    return m


BOOTS = dict(climber=('#2c2418', '#b09868', None), feather=('#24304c', '#90a8d8', '#f4f6ff'), marathon=('#10260c', '#4c9434', '#e8f0d8'), pacer=('#5c3c10', '#ecc470', '#fff8e4'),
             runner=('#241408', '#8c5c34', '#e0d0b0'), wind=('#0c3434', '#64b8b0', '#e8ffff'))


def boots(k):
    """A pair, tied together by their tops."""
    dark, light, trim = BOOTS[k]
    out = Mesh('boots_' + k, OUTLINE)
    s = Sculpt(0.0052, (-0.1, -0.36, -0.12), (0.1, 0.03, 0.24), ('Body',))
    s.limb('Body', [(0, -0.01, -0.012, 0.056), (0, -0.12, -0.008, 0.048), (0, -0.21, -0.002, 0.044), (0, -0.262, 0.006, 0.046)], 0.02)
    s.limb('Body', [(0, -0.268, 0.0, 0.043), (0, -0.276, 0.07, 0.041), (0, -0.284, 0.125, 0.035)], 0.03)
    s.blob('Body', (0, -0.31, 0.055), (0.048, 0.013, 0.118), k=0.004)          # the sole
    for y, z in ((-0.205, 0.038), (-0.23, 0.045)):                            # creases at the ankle
        s.carve([(-0.05, y + 0.012, z - 0.03), (0, y, z + 0.008), (0.05, y + 0.012, z - 0.03)], 0.006, 0.008)
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (0.0 - y)[None, :, None].astype(np.float32))
    blobcut(s, (0, 0.005, -0.012), (0.044, 0.05, 0.044), k=0.004)
    ramps = dict(skin=ramp_of(dark, light), trim=ramp_of('#4c4c54', trim) if trim else ramp_of('#20180e', '#7c6844'), sole=ramp('#0e0a08', '#17110d', '#201812', '#2a2018', '#352920', '#40332a', '#4c3e34', '#5a4a3e', '#6a584a'), black=BLACK)

    def zones(p, n):
        x, yy, z = p.T
        cuffs = band(yy, -0.045, -0.022) | band(yy, -0.125, -0.105)
        return [('trim', cuffs), ('sole', yy < -0.297), ('black', np.linalg.norm((p - (0, 0.005, -0.012)) / (0.047, 0.056, 0.047), axis=1) < 1)]
    one = finish(s, 'b', 1300, 190, 0, ramps=ramps, low=False, lift=1.1, zones=zones)[0]
    if k == 'climber':
        for z in (-0.03, 0.02, 0.08, 0.13):
            for sd in (-1, 1):
                spike(one, [G.iron.hi, G.iron.mid], (sd * 0.026, -0.315, z), (sd * 0.028, -0.35, z + 0.006), 0.009, 4)
    if k in ('feather', 'pacer'):                                           # a wing at the ankle
        wing = Tone('w_wing', np.full((8, 8, 3), 236.0) * ((0.95, 0.98, 1.0) if k == 'feather' else (1.0, 0.97, 0.86)), glow=0.15)
        for sd in (-1, 1):
            for i in range(4):
                a = math.radians(22 + 24 * i)
                d = np.array((0, math.sin(a), -math.cos(a))); u = np.array((0, d[2], -d[1]))
                b, L = np.array((sd * (0.05 + 0.003 * i), -0.2 + 0.012 * i, -0.012)), 0.1 - 0.012 * abs(i - 1)
                q = [b - u * 0.008, b + d * L * 0.6 - u * 0.014, b + d * L + (sd * 0.012, 0, 0), b + d * L * 0.6 + u * 0.01, b + u * 0.008]
                for e in (-1, 1):
                    face(one, (wing.mid, wing.hi)[i % 2], [v + (e * 0.003, 0, 0) for v in q], b - (e, 0, 0))
    if k == 'wind':                                                         # three gusts off the heel
        gust = flat('w_gust', '#b8f4f4', 0.5)
        for y0, L in ((-0.17, 0.075), (-0.215, 0.1), (-0.26, 0.07)):
            one.tube(gust, [(0, y0, -0.045), (0.004, y0 + 0.006, -0.045 - L * 0.6), (0, y0 + 0.02, -0.045 - L)], [0.008, 0.006, 0.0], 5)
    for X in (T(-0.062, -0.03, 0.0) @ Ry(48) @ Rx(6), T(0.07, -0.05, 0.025) @ Ry(62) @ Rx(12)):
        for mat, (p, uv) in one.groups.items():
            g = out._g(mat)
            g[0].extend(xf(X, p)); g[1].extend(uv)
    G.rope_(out, [(-0.062, -0.045, 0.04), (-0.03, -0.012, 0.02), (0, 0.01, 0.01), (0.035, -0.02, 0.03), (0.07, -0.065, 0.065)], 0.0055)
    return out


def glove(k):
    """A gauntlet hung by its cuff, the back of the hand showing."""
    s = Sculpt(0.0045, (-0.13, -0.33, -0.09), (0.13, 0.03, 0.1), ('Body',))
    s.limb('Body', [(0, -0.005, 0, 0.056), (0, -0.07, 0, 0.044), (0, -0.12, 0.002, 0.038)], 0.015)
    s.blob('Body', (0, -0.16, 0.004), (0.05, 0.052, 0.027), k=0.02)
    for i in range(4):
        x = (i - 1.5) * 0.0245
        L = (0.92, 1.05, 1.0, 0.8)[i]
        s.limb('Body', [(x, -0.185, 0.008, 0.0145), (x * 1.12, -0.185 - 0.045 * L, 0.014, 0.0135), (x * 1.15, -0.185 - 0.08 * L, 0.004, 0.012), (x * 1.13, -0.185 - 0.105 * L, -0.012, 0.0105)], 0.004)
    s.limb('Body', [(-0.036, -0.14, 0.008, 0.018), (-0.068, -0.172, 0.016, 0.015), (-0.074, -0.208, 0.016, 0.0125)], 0.01)
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (0.0 - y)[None, :, None].astype(np.float32))
    blobcut(s, (0, 0.01, 0), (0.044, 0.06, 0.044), k=0.004)
    hand_, cuff = ramp_of('#14141c', '#6c6c80'), ramp_of('#24140a', '#a06c40')
    if k == 'cling':
        hand_, cuff = ramp_of('#141018', '#5c5468'), ramp_of('#120e18', '#544a60')

    def zones(p, n):
        x, yy, z = p.T
        tips = (yy < -0.262) & (np.abs(x) < 0.07) if k == 'cling' else np.zeros(len(p), bool)
        return [('cuff', yy > -0.112), ('trim', band(yy, -0.028, -0.01) | band(yy, -0.116, -0.1)), ('tips', tips), ('black', np.linalg.norm((p - (0, 0.01, 0)) / (0.047, 0.065, 0.047), axis=1) < 1)]
    m = finish(s, 'glove_' + k, 2200, 190, OUTLINE, ramps=dict(skin=hand_, cuff=cuff, trim=ramp_of('#1c1008', '#6c4828') if k != 'cling' else ramp_of('#1c1826', '#8078a0'), tips=STEEL[2:] + STEEL[-2:], black=BLACK), low=False, lift=1.15, zones=zones)[0]
    steel = Tone('w_steel', metal(('#3c404c', '#747a8a', '#a8aebc', '#e4e8f0'), 5))
    if k == 'leather':
        disc(m, G.brass, (0, -0.108, 0.04), (0, 0, 1), 0.01, 0.02, 0.008, 8)
    if k == 'cling':
        for i in range(4):
            x = (i - 1.5) * 0.0277
            L = (0.92, 1.05, 1.0, 0.8)[i]
            spike(m, [steel.hi, steel.mid], (x, -0.185 - 0.1 * L, -0.008), (x, -0.185 - 0.136 * L, -0.024), 0.009, 5)
    if k == 'slam':                                                         # a steel bar over the knuckles
        block(m, steel, (-0.056, 0.056), (-0.198, -0.15), (0.014, 0.04), 0.006)
        for i in range(4):
            spike(m, [steel.hi, steel.mid], ((i - 1.5) * 0.026, -0.174, 0.036), ((i - 1.5) * 0.026, -0.176, 0.06), 0.011, 4)
    if k == 'twin':                                                         # its two spools
        for sd in (-1, 1):
            X = T(sd * 0.06, -0.075, 0.006) @ Rz(90)
            m.lathe(G.brass.mid, [(0.03, -0.017), (0.03, -0.01), (0.017, -0.008), (0.017, 0.008), (0.03, 0.01), (0.03, 0.017)], 10, X)
    torus(m, G.brass, (0, 0.006, -0.046), (0, 0, 1), 0.012, 0.004, 8, 5)
    return m


JOBS = ([(gem, k) for k in GEMS] + [(flask, k) for k in ('potion', 'tonic', 'deep', 'draught', 'quick')] + [(scroll, k) for k in SCROLLS]
        + [(chain, k) for k in ('iron', 'long', 'rope', 'spring')] + [(armor, k) for k in ('gambeson', 'leather', 'chain', 'plate')] + [(boots, k) for k in BOOTS]
        + [(glove, k) for k in ('leather', 'twin', 'slam', 'cling')])


def run(job):
    return job[0](job[1])


def build():
    root, seen = Node('Wares'), {}
    with ProcessPoolExecutor(min(4, os.cpu_count() or 1)) as ex:
        for m in ex.map(run, JOBS):
            nd = root.add(Node(m.name, m))
            if getattr(m, 'cork', None):                                    # (out while you drink)
                nd.add(Node(m.cork.name, m.cork))
            for q in [m] + [c.mesh for c in nd.children]:
                g = {}
                for mat, v in q.groups.items():                             # one copy of each shared material
                    key = (mat.name, mat.tex.tobytes() if mat.tex else None)
                    g[seen.setdefault(key, mat)] = v
                q.groups = g
    return root


if __name__ == '__main__':
    out = sys.argv[1] if len(sys.argv) > 1 else OUT
    J = write_glb(out, build(), [], indexed=True, mip=True)
    tri = sum(J['accessors'][p['indices']]['count'] // 3 for m in J['meshes'] for p in m['primitives'] if J['materials'][p['material']]['name'] != 'outline')
    print(out, os.path.getsize(out) // 1024, 'KB,', tri, 'triangles,', len(JOBS), 'items')
