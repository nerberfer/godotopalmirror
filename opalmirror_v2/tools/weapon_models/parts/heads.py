"""The eleven named weapon heads (Drayton, Dec 30 2026: "visuals that represent the effect in some way and the higher rarity
ones should look cooler and cooler"). Laid out like ../gear/heads.py's: origin where the head meets the shaft, blade toward
+X, nodes Head, blade_a, blade_b (the ends of the edge) and gem_<look>_<n>. Extra nodes move in the `idle` animation;
materials fx_<name> get shaders/parts/<name>.gdshader in the game.
  python3 tools/weapon_models/parts/heads.py [id ...]      -> assets/models/parts/<id>.glb, then --import"""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'gear'))
from kit import *
from kit import _m
from glb_kit import mat_to_quat, Anim
import heads as G, hafts, staffs
from heads import setting, sides, band, strap, eye, soft, off, cusped, foil, mark, beak
from hands import Vol
from scipy.ndimage import gaussian_filter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'assets', 'models', 'parts') + os.sep
SHAPE = {'A': 'steel', 'B': 'relic', 'C': 'rough'}
STEEL_BASE, RELIC_BASE = '#7e8187', '#4b4d54'

def fx(name, col, em=.8):
    """What a shader draws in the game; elsewhere a plain lit colour."""
    k = 'fx_' + name
    if k not in _m: c = (rgb(col) / 255) ** 2.2; _m[k] = Material(k, Image.new('RGBA', (8, 8), (255, 255, 255, 255)), color=(*c, 1), emissive=tuple(c * em), rough=.3)
    return _m[k]
def sheet(me, mt, name, poly, h, m=np.eye(4), step=.0032, inner=2.2, pts=None):
    """A plate in a material of its own, UV 0..1 over its bounds."""
    x0, y0, x1, y1 = poly.bounds; W, H = int((x1 - x0 + .008) * 1600) + 1, int((y1 - y0 + .008) * 1600) + 1; _m[(name, W, H)] = mt; plate(me, name, poly, h, None, m, step=step, inner=inner, pts=pts)
def ball(me, mt, r, m=np.eye(4), segs=28, rings=18):
    q = lambda i, j: (r * math.sin(PI * j / rings) * math.cos(2 * PI * i / segs), r * math.cos(PI * j / rings), -r * math.sin(PI * j / rings) * math.sin(2 * PI * i / segs))
    for j in range(rings):
        for i in range(segs):
            c = [(i, j), (i, j + 1), (i + 1, j + 1), (i + 1, j)]; V = xf(m, [q(*k) for k in c]); U = [(a / segs, b / rings) for a, b in c]
            me.tri(mt, V[0], V[1], V[2], U[0], U[1], U[2]) if j < rings - 1 else None; me.tri(mt, V[0], V[2], V[3], U[0], U[2], U[3]) if j else None
            if j == rings - 1: me.tri(mt, V[0], V[1], V[3], U[0], U[1], U[3])
def part(name, me, m=(0, 0, 0)): me.name = name; return Node(name, me, t=m)

# ------------------------------------------------------------------ hatchets
def full_strength():
    """Whole and hale: the blade is one great heart, point at the shaft, both lobes ground sharp."""
    me = new(); edge = cr([(.118, -.048), (.158, -.050), (.190, -.026), (.202, .010), (.194, .038), (.174, .0535)], 10); up = np.array([(x, .107 - y) for x, y in edge])[::-1]; E = LineString(np.vstack([edge, up]))
    pl = shape([(-.030, .101), (-.020, .098)], [(-.020, .098), (-.010, .101), (.001, .114), (.012, .101), (.024, .099)], [(.024, .099), (.050, .104), (.082, .128), (.118, .155)], up[::-1], edge[::-1], [(.118, -.048), (.082, -.021), (.050, .003), (.024, .008)], [(.024, .008), (.022, .040), (.012, .041), (.001, .026), (-.010, .041), (-.020, .044)], [(-.020, .044), (-.030, .041)])
    T_ = [(-.030, .0180), (-.024, .0185), (-.016, .0205), (.004, .0212), (.022, .0155), (.034, .0105), (.05, .0082), (.15, .0052)]
    def heart(k, cx=.108, cy=.0535):
        t = np.linspace(0, 2 * PI, 60, endpoint=False); return Polygon(np.c_[cx + k * (13 * np.cos(t) - 5 * np.cos(2 * t) - 2 * np.cos(3 * t) - np.cos(4 * t)) / 16, cy + k * np.sin(t) ** 3])
    def paint(s, X, Y, D):
        e = dist(E, X, Y); s.forge(.45, .10, .7, 1.2, 9, 300); ground(s, e, .017, '#bcbfc5', .10); engraved(s, np.where(e > .018, np.abs(e - .0225), 1), .0013, .4)
        for x in (.036, .041, .046): engraved(s, np.abs(X - x), .0016, .55)
        arris(s, D)
    plate(me, 'full_strength', pl, lambda x, y, d: np.minimum(eye(x, T_), dist(E, x, y) * .26 + .0002) * soft(d, .004), paint, base=STEEL_BASE, seed=2, ridges=(.0034,), pts=[off(E, -.017), off(E, .017)])
    H = heart(.032, .104); B = H.boundary                      # and a second one, proud of it, polished by the thumb
    def shine(s, X, Y, D): s.forge(.06, .03, .2, .5, 9, 420); s.lay('#c4c7cd', np.full(s.hw, .55), .24, .7); engraved(s, np.abs(D - .0036), .0010, .35); arris(s, D, .0016, .9)
    plate(me, 'full_strength_in', H, lambda x, y, d: .0060 + .0060 * np.sqrt(np.clip(d / .020, 0, 1)), shine, base='#a3a6ac', seed=3)
    strap(me, DARK(), .0172, -.096, .040, .0100, 4, True, STEEL()); band(me, DARK(), .0172, -.014, .006, .0032); band(me, DARK(), .0172, -.074, .005, .0040); sides(me, 'A', .0092, .001, .072, .0205)
    return [part('Head', me)], me.sockets, ((.158, -.050), (.158, .157)), ()

def mirror_twin():
    """A knight's axe whose other blade is its reflection: the same shape in looking-glass, hung in the air behind it."""
    me = new(); edge = cr([(.140, -.062), (.174, -.030), (.196, .016), (.201, .058), (.193, .104), (.160, .164)], 14); E = LineString(edge)
    body = lambda x0: shape([(x0, .083), (.040, .082), (.052, .081)], cusped((.052, .081), (.122, .108), 3, .0072, -1), [(.122, .108), (.140, .130), (.160, .164)], edge[::-1], [(.140, -.062), (.132, -.028), (.120, .000)], cusped((.120, .000), (.052, .026), 3, .0072, -1), [(.052, .026), (.040, .025), (x0, .026)])
    cut_ = lambda p: p.difference(foil(.147, .101, .0040, 3, -90)).difference(foil(.144, .004, .0040, 3, 90)).difference(foil(.112, .053, .0070, 4, 45)); pl = cut_(body(-.022)); T_ = [(-.022, .0160), (.0, .0180), (.024, .0135), (.05, .0070), (.15, .0046)]; vv = [vine(cr([(.050, .054 + k * .012), (.080, .054 + k * .017), (.110, .054 + k * .030), (.138, .054 + k * .034)], 8), .013, .022) for k in (1, -1)]
    def paint(s, X, Y, D):
        e = dist(E, X, Y); s.forge(.62, .04, .35, .8, 9, 220, '#1d1d22'); ground(s, e, .013, '#c3c6cc', .05); inlaid(s, np.abs(e - .0166), .0014); inlaid(s, np.abs(e - .0250), .0014); r = np.hypot(X - .112, Y - .053); inlaid(s, np.abs(r - .0185), .0016)
        for v in vv: engraved(s, np.where((e > .027) & (r > .021), dist(v, X, Y), 1), .0012, .4)
        arris(s, D, .0014, .7)
    plate(me, 'mirror_twin', pl, lambda x, y, d: np.minimum(eye(x, T_), dist(E, x, y) * .27 + .0002) * soft(d, .004), paint, base=RELIC_BASE, seed=11, rough=.42, met=.5, ridges=(.0034,), pts=[off(E, .013)], step=.0021, inner=3.4)
    bbox(me, BLACK(), (.040, .060, .038), T(-.002, .055, 0), .16); [bbox(me, BRASS(), (.044, .0040, .042), T(-.002, y, 0), .3) for y in (.0275, .0825)]
    for y in (.036, .074): beak(me, BRASS(), [(-.018, y), (-.030, y + (y - .055) * .25), (-.040, y + (y - .055) * .9)], [.0052, .0040, .0008], 5)      # prongs that hold nothing
    lathe(me, BLACK(), [(.0185, .084), (.0205, .089), (.0180, .096), (.0190, .104), (.0110, .112), (.0135, .117), (.0100, .122)], 8); ring(me, WIRE(), .0128, .0016, .1175, seg=14); point(me, STEEL(), (0, .118, 0), (0, .176, 0), .0098, 4, .18, 1.08)
    fluted(me, BLACK(), [(.0195, -.036), (.0195, .024)], 8, .06, 7, 32, 16); [band(me, BRASS(), .0200, y, .0028, .0026, 16) for y in (-.037, .023)]; ring(me, WIRE(), .0206, .0018, -.031); ring(me, WIRE(), .0206, .0018, .0175); strap(me, BLACK(), .0172, -.140, -.034, .0108, 4, True, BRASS()); sides(me, 'B', .0088, 0, .055, .0184)
    g = fx('mirror_twin', '#b8cbd8', .55); tw = new(); P = shapely.affinity.scale(cut_(body(.050)).intersection(shapely.box(.050, -.2, .3, .3)), -.92, .92, origin=(0, .053)); P = P if P.geom_type == 'Polygon' else max(P.geoms, key=lambda q: q.area); Em = shapely.affinity.scale(E, -.92, .92, origin=(0, .053))
    sheet(tw, g, 'mirror_twin_g', P, lambda x, y, d: np.minimum(.0052, np.minimum(dist(Em, x, y) * .30, d * .8) + .0004)); out = [part('Head', me), part('Twin', tw)]
    for i, (x, y, r, a) in enumerate(((-.036, .104, .0130, 20), (-.034, .004, .0115, 65), (-.050, .118, .0080, 40))): sh = new(); q = Polygon([(r * math.cos(t), r * k * math.sin(t)) for t, k in ((.2, 1), (1.9, 1.3), (3.4, .7), (4.9, 1.2))]); sheet(sh, g, f'mirror_twin_{i}', shapely.affinity.rotate(q, a, origin=(0, 0)), lambda x, y, d: np.minimum(.0022, d * .5 + .0003)); out.append(part(f'Shard{i}', sh, (x, y, 0)))
    def idle(t):
        u = 2 * PI * t / 6; d = {'Twin': {'t': (-.0045 + .0045 * math.cos(u), .0025 * math.sin(u), 0), 'r': (0, 5 * math.sin(u), .8 * math.sin(u))}}
        for i in range(3): d[f'Shard{i}'] = {'t': (.002 * math.sin(u + i * 2), .004 * math.sin(u + 1 + i * 2), 0), 'r': (0, 60 * t if i == 0 else -60 * t if i == 1 else 60 * t, 0)}
        return d
    return out, me.sockets, ((.158, -.048), (.180, .140)), [Anim('idle', 6, idle)]

# ------------------------------------------------------------------ sickles
CURVE = [(-.003, .012), (-.018, .040), (-.021, .075), (-.004, .113), (.030, .152), (.080, .191), (.132, .211)]
def reaper(wl, wr):
    L, R, c = ribbon(CURVE, wl, wr); tn = np.gradient(c, axis=0); tn /= np.linalg.norm(tn, axis=1)[:, None]; nl = np.c_[-tn[:, 1], tn[:, 0]]; return L, R, c, nl
def hull(L, R): p = Polygon(np.vstack([L, R[::-1]])).buffer(0); return p if p.geom_type == 'Polygon' else max(p.geoms, key=lambda g: g.area)
def collector():
    """A reaping hook with one stone let into it for each status, and a hook along its back for every one it took."""
    me = new(); L, R, c, nl = reaper([.009, .012, .0145, .0145, .012, .008, .0005], [.009, .014, .018, .020, .017, .010, .0]); L = L.copy()
    for k in range(6):                                 # thorns, leaning toward the point
        a = 18 + k * 9; w = 7; L[a:a + w] += nl[a:a + w] * (.0125 * (np.arange(w) / (w - 1)) ** 1.6)[:, None]
    pl = hull(L, R); E = LineString(R[12:]); SP = LineString(ribbon(CURVE, [.009, .012, .0145, .0145, .012, .008, .0005], [.001] * 7)[0])
    at = [c[i] + nl[i] * .0030 for i in (23, 32, 41, 50, 58, 66)]
    def h(x, y, d): e = dist(E, x, y); s = dist(SP, x, y); return np.minimum(np.where(s < .0058, .0066, .0044), e * .28 + .0002) * soft(d, .003)
    def paint(s, X, Y, D):
        e = dist(E, X, Y); s.forge(.45, .10, .7, 1.1, 8, 300, ang=1.2); ground(s, e, .0100, '#bcbfc5', .1, 1.0); t = [(p, p + np.array([-g[1], g[0]]) * .0050 + g * .0026) for p, g in along(E, .0026, .06, .93)]; engraved(s, dist(shapely.multilinestrings(t), X, Y), .0008, .28)
        for p in at: engraved(s, np.abs(np.hypot(X - p[0], Y - p[1]) - .0088), .0010, .4)
        arris(s, D, .0014, .65)
    plate(me, 'collector', pl, h, paint, base=STEEL_BASE, seed=4, step=.0026)
    for p, k in zip(at, ('ruby', 'malachite', 'sapphire', 'topaz', 'amethyst', 'emerald')):
        for z, f in ((1, FZ), (-1, BZ)): m = M(T(p[0], p[1], z * .0040), f); rim_of(me, STEEL(), k, .0052, m, 1.30, .30); gem(me, k, .0052, m)
    lathe(me, DARK(), [(.0130, -.016), (.0152, -.013), (.0146, -.004), (.0162, -.001), (.0146, .002), (.0146, .008), (.0170, .012), (.0152, .018), (.0100, .032), (.0001, .036)], 14); ring(me, IRONWIRE(), .0150, .0016, -.009); ring(me, IRONWIRE(), .0150, .0016, .005); sides(me, 'A', .0070, -.0100, .0300, .0082)
    return [part('Head', me)], me.sockets, ((.098, .189), (.001, .052)), ()

def loosed_edge():
    """The edge has come off the blade: a crescent of light rides ahead of the black iron, and slivers of it keep flying off."""
    me = new(); wl = [.009, .013, .015, .015, .013, .009, .0005]; L, R, c, nl = reaper(wl, [.006, .006, .006, .006, .005, .003, .0]); L = L.copy()
    for a in range(5): i = np.arange(9); L[14 + a * 10 + i] -= nl[14 + a * 10 + i] * (.0058 * np.sin(PI * i / 9))[:, None]
    pl = hull(L, R); SP = LineString(L); E = LineString(R)
    def paint(s, X, Y, D):
        s.forge(.62, .04, .35, .8, 8, 220, '#1d1d22', 1.2); inlaid(s, np.abs(D - .0040), .0013); engraved(s, np.where(D > .0055, dist(vine(LineString(c[16:-16] + nl[16:-16] * .0045), .008, .015), X, Y), 1), .0011, .4); e = dist(E, X, Y); s.lay('#a9c9d6', np.clip(1 - e / .0030, 0, 1) * .55, .3); arris(s, D, .0014, .65)
    plate(me, 'loosed_edge', pl, lambda x, y, d: .0056 * soft(d, .0035), paint, base=RELIC_BASE, seed=13, step=.0021, inner=3, rough=.42, met=.5)
    fluted(me, BLACK(), [(.0140, -.026), (.0150, -.010), (.0145, .008)], 8, .07, 8, 32, 10); lathe(me, BLACK(), [(.0145, .008), (.0180, .014), (.0165, .020), (.0110, .032), (.0001, .040)], 8); [band(me, BRASS(), .0148, y, .0026, .0026, 16) for y in (-.026, .008)]; ring(me, WIRE(), .0166, .0016, .0185); sides(me, 'B', .0074, -.0165, .060, .0058)
    g = fx('loosed_edge', '#bfeaf2', 1.2); out = [part('Head', me)]; mid = np.array([.026, .100]); way = np.array([.80, -.60])
    def sliver(name, i0, i1, gap, w):                  # lens-shaped along the old edge
        k = np.linspace(0, 1, i1 - i0); a = c[i0:i1] - nl[i0:i1] * (.0060 + gap); b = a - nl[i0:i1] * (w * np.sin(PI * k) ** .7)[:, None]; e = new(); P = hull(a - mid, b - mid); sheet(e, g, name, P, lambda x, y, d: np.minimum(.0026, d * .45 + .0002), step=.0026); return part(name, e, (*mid, 0))
    out += [sliver('Edge', 9, 84, .0040, .0125), sliver('Loose0', 24, 70, .0190, .0050), sliver('Loose1', 24, 70, .0190, .0050)]
    def idle(t):
        u = 2 * PI * t / 3; d = {'Edge': {'t': (*(way * .0016 * (1 - math.cos(u))), 0)}}
        for i in range(2): k = (t / 3 + i / 2) % 1; s = max(math.sin(PI * k), .02); d[f'Loose{i}'] = {'t': (*(way * (-.012 + .030 * k)), 0), 's': (s, s, s)}
        return d
    return out, me.sockets, ((.098, .189), (.001, .052)), [Anim('idle', 3, idle)]

def still_life():
    """One swing caught as it happens: the iron blade, and behind it every place it has just been, hanging in the air as
    blades of dusk-coloured glass, fanned out from a stopped clock."""
    me = new(); wl = [.009, .014, .017, .017, .014, .009, .0005]; L, R, c, nl = reaper(wl, [.009, .013, .016, .017, .014, .008, .0]); pl = hull(L, R); E = LineString(R[12:]); C0 = (-.004, .022)
    def paint(s, X, Y, D):
        e = dist(E, X, Y); s.forge(.62, .04, .35, .8, 8, 220, '#1d1d22', 1.2); ground(s, e, .0085, '#c6c3d2', .05); inlaid(s, np.abs(e - .0112), .0013); r = np.hypot(X - C0[0], Y - C0[1])
        for k in range(5): engraved(s, np.where((e > .0135) & (D > .003), np.abs(r - (.070 + .030 * k)), 1), .0012, .45)          # the arcs it is swung along
        arris(s, D, .0014, .65)
    plate(me, 'still_life', pl, lambda x, y, d: np.minimum(.0060, dist(E, x, y) * .28 + .0002) * soft(d, .0035), paint, base=RELIC_BASE, seed=31, step=.0023, inner=3, rough=.42, met=.5)
    fluted(me, BLACK(), [(.0140, -.026), (.0150, -.010), (.0145, .004)], 8, .07, 8, 32, 10); [band(me, BRASS(), .0148, y, .0026, .0026, 16) for y in (-.026, .004)]; ring(me, WIRE(), .0156, .0016, -.018)
    for z in (1, -1):                                  # the clock, a face each side, its one hand stopped
        f = M(T(C0[0], C0[1], z * .0090), FZ if z > 0 else BZ); lathe(me, BLACK(), [(.0245, -.0060), (.0245, .0004), (.0225, .0018), (.0205, .0010), (.0001, .0010)], 24, f); lathe(me, BRASS(), [(.0252, -.0014), (.0262, .0004), (.0246, .0026), (.0230, .0020), (.0226, .0008)], 24, f)
        for k in range(12): a = k * PI / 6; bbox(me, BRASS(), (.0014 if k % 3 else .0024, .0040, .0012), M(T(C0[0] + .0196 * math.cos(a), C0[1] + .0196 * math.sin(a), z * .0104), Rz(math.degrees(a) - 90)), .2)
    sides(me, 'B', .0074, C0[0], C0[1], .0100)
    g = fx('still_life', '#a99be0', .9); out = [part('Head', me)]; Q = np.array(C0); N = 4
    for i in range(N):
        k = 1.0 - .045 * i; w = 1 - .07 * i; b = new(); lo = 13; a1 = (c[lo:] - nl[lo:] * np.interp(np.arange(len(c) - lo), [0, 6, len(c) - lo - 30, len(c) - lo - 1], [0, .012, .009, 0])[:, None] * w - Q) * k; b1 = (c[lo:] + nl[lo:] * np.interp(np.arange(len(c) - lo), [0, 6, len(c) - lo - 20, len(c) - lo - 1], [0, .012, .010, 0])[:, None] * w - Q) * k
        P = hull(b1, a1); sheet(b, g, f'still_{i}', P, lambda x, y, d: np.minimum(.0030, d * .42 + .0002), step=.0030); out.append(part(f'Still{i}', b, (*C0, -.0004 * i)))
    def idle(t):                                       # the blades hang open (as in its picture), close, and open out one behind another
        d = {}
        for i in range(N):
            u = 1 - np.clip((t - 1.0 - .10 * (N - i)) / .7, 0, 1) + np.clip((t - 2.3 - .18 * i) / .9, 0, 1); u = u * u * (3 - 2 * u); d[f'Still{i}'] = {'r': (0, 0, (5 + 17.0 * (i + 1)) * (.22 + .78 * u))}
        return d
    return out, me.sockets, ((.098, .189), (.001, .052)), [Anim('idle', 6.4, idle)]

# ------------------------------------------------------------------ maces
def opening_act():
    """The player's two masks in iron, back to back between the flanges: one laughs, the other weeps, the stone in its mouth."""
    me = new(); mt = DARK(); c = .254; v = Vol((-.050, c - .066, -.056), (.050, c + .070, .056), .0012); G_ = v.G - np.array([0, c, 0], np.float32); holes = np.full(v.sh, -.03, np.float32); a = v.blob((0, c, 0), (.0370, .0540, .0400), .008)
    a = v.limb([(0, c + .040, 0, .0320), (0, c + .050, 0, .0240)], .010, a)
    for z in (1, -1):                                  # z = -1, the side you see: it laughs
        up = -z; q = lambda x, y, d, r: (x, c + y, z * d, r)
        a = v.limb([q(0, .020, .0360, .0055), q(0, .004, .0420, .0062), q(0, -.0015, .0425, .0070)], .005, a)
        for s in (1, -1):
            a = v.limb([q(s * .0040, .0220 + (0 if up > 0 else .006), .0350, .0050), q(s * .0150, .0290 + (.001 if up > 0 else -.001), .0310, .0056), q(s * .0290, .0200 + (0 if up > 0 else -.004), .0190, .0045)], .004, a)      # brows
            a = v.limb([q(s * .0190, -.0040 if up > 0 else -.0100, .0300, .0090), q(s * .0235, -.0110 if up > 0 else -.0200, .0250, .0070)], .006, a)                                                                              # cheeks
        a = v.limb([q(-.0080, -.0440, .0190, .0100), q(.0080, -.0440, .0190, .0100)], .008, a)
        for s in (1, -1):
            e = v.limb([q(s * .0070, .0105 if up > 0 else .0150, .0380, .0034), q(s * .0145, .0165 if up > 0 else .0135, .0350, .0050), q(s * .0235, .0095 if up > 0 else .0060, .0270, .0030)], .002); holes = np.maximum(holes, e); a = -smax_(-a, e, .0012)       # eyes
        m_ = v.blob((0, c - .0235, z * .0360), (.0130, .0125, .0190), .003); d = .010 * up
        for s in (1, -1): m_ = v.limb([q(s * .006, -.0235, .0340, .0085), q(s * .0165, -.0235 + d * .75, .0290, .0050), q(s * .0220, -.0235 + d * 1.35, .0250, .0020)], .003, m_)
        holes = np.maximum(holes, m_); a = -smax_(-a, m_, .0018)
    v.H = gaussian_filter(a, .5)
    def paint(s): s.forge(.30, .05, .4, .7, 9, 260); staffs.worn(s, v, 1.75, 1.); s.lay('#0b0908', s.full(np.clip(v.at(holes, s.P) / .0010 + 1.2, 0, 1)) * .92, .95)
    staffs.put(me, staffs.carve('opening_act', v, 6000, '#74777d', 27, .46, paint, 1400), np.eye(4))
    lathe(me, mt, [(.0195, -.020), (.0218, -.016), (.0200, -.008), (.0188, .0), (.0185, .040), (.0212, .046), (.0212, .052), (.0185, .058), (.0185, .136), (.0232, .146), (.0238, .152), (.0205, .160), (.0180, .170), (.0180, .220)], 16); lathe(me, mt, [(.0200, .322), (.0250, .333), (.0240, .341), (.0150, .350), (.0110, .357), (.0140, .364), (.0085, .380), (.0001, .389)], 16); [ring(me, IRONWIRE(), R, .0020, y) for y, R in ((.041, .0196), (.057, .0196), (.140, .0212), (.3340, .0250))]
    F = shape([(.010, .172), (.026, .180)], cusped((.026, .180), (.052, .222), 2, .0050, 1), [(.052, .222), (.0705, .252)], [(.0705, .252), (.052, .286)], cusped((.052, .286), (.028, .328), 2, .0050, 1), [(.028, .328), (.010, .336)]).difference(Point(.0480, .252).buffer(.0050))
    def flange(s, X, Y, D): s.forge(.42, .10, .7, 1.0, 9, 300, ang=1.3); ground(s, np.where(X > .024, D, 1), .0052, '#b6b9bf', .12, 0); engraved(s, np.where(X > .024, np.abs(D - .0080), 1), .0011, .4); arris(s, D, .0012, .6)
    for k in (-26, 0, 26, 154, 180, 206): plate(me, 'opening_act_fl', F, lambda x, y, d: np.minimum(.0044, .0010 + d * .5), flange, M(Ry(k)), base='#777a80', seed=6, res=1500, step=.0042, inner=3)
    strap(me, mt, .0182, -.112, -.012, .0115, 3, True, STEEL())
    for q, s in ((FZ, 1), (BZ, -1)): setting(me, 'A', .0076, M(T(0, c - .0225, s * .0275), q))
    return [part('Head', me)], me.sockets, ((0, .288), (0, .387)), ()

def moon():
    if 'moon' not in _m:
        h, w = 256, 512; g = np.random.default_rng(12); Y, X = np.mgrid[0:h, 0:w]; la, lo = PI * (Y + .5) / h, 2 * PI * (X + .5) / w; P = np.dstack([np.sin(la) * np.cos(lo), np.cos(la), np.sin(la) * np.sin(lo)]); from scipy.ndimage import map_coordinates
        def n(f, sd): q = gaussian_filter(np.random.default_rng(sd).normal(size=(32,) * 3), 1, mode='wrap'); q /= q.std(); return map_coordinates(q, [(P[..., i] * f + 40) % 32 for i in range(3)], order=1, mode='grid-wrap')
        v = .80 + .05 * n(9, 3) + .035 * n(20, 4); v -= .30 * np.clip(n(2.6, 5) + .35 * n(7, 6) - .25, 0, 1)
        for i in range(70):
            c = g.normal(size=3); c /= np.linalg.norm(c); r = .035 + .16 * g.random() ** 4; d = np.arccos(np.clip(P @ c, -1, 1)) / r; v += np.where(d < 1, -.13 * (1 - d ** 4), 0) + .15 * np.exp(-((d - 1.05) / .16) ** 2)
        a = mix(np.ones((h, w, 3)) * rgb('#2a333f'), rgb('#cfc9b8'), np.clip(v, 0, 1)); _m['moon'] = Material('fine_moon', to_img(np.clip(a, 0, 255).astype(np.uint8)), emissive=(.24,) * 3, emissive_tex=True, rough=.9)
    return _m['moon']
def full_moon():
    """The moon in black iron claws, and a crescent blade that goes round and round it."""
    me = new(); c = .262; mt = BLACK(); fluted(me, mt, [(.0195, -.020), (.0190, .068)], 8, .06, 7, 32, 20); lathe(me, mt, [(.0185, .068), (.0190, .090), (.0190, .128), (.0205, .138), (.0250, .150), (.0265, .160), (.0240, .172), (.0300, .186), (.0360, .200), (.0330, .206), (.0001, .207)], 16)
    [band(me, BRASS(), R, y, .0028, .0026, 16) for y, R in ((-.021, .0200), (.070, .0195), (.160, .0255), (.199, .0350))]; [ring(me, WIRE(), R, .0019, y) for y, R in ((-.014, .0205), (.076, .0200), (.150, .0252), (.172, .0245))]
    for k in range(4):
        a = k * PI / 2 + PI / 4; q = [(math.cos(a) * r, y, math.sin(a) * r) for r, y in ((.030, .196), (.0465, .216), (.0570, .244), (.0570, .272), (.0480, .298))]; me.tube(mt, cr(q, 5), np.interp(np.linspace(0, 1, 21), [0, .4, 1], [.0072, .0056, .0008]), 5); me.ellipsoid(BRASS(), .0050, .0050, .0050, 7, 5, T(*(np.array(q[1]) * (1.10, 1, 1.10))))
    strap(me, mt, .0182, -.128, -.012, .0115, 4, True, BRASS()); sides(me, 'B', .0092, 0, .108, .0188)
    mo = new(); ball(mo, moon(), .0500); bl = new(); O = Point(0, 0).buffer(.0850, 48); I = Point(.0125, 0).buffer(.0695, 48); W = O.difference(I); E = O.exterior
    def paint(s, X, Y, D): s.forge(.45, .03, .3, .7, 9, 260, '#1d1d22'); ground(s, dist(E, X, Y), .0075, '#d4dae4', .02); inlaid(s, np.abs(dist(E, X, Y) - .0100), .0012); arris(s, D, .0012, .7)
    plate(bl, 'full_moon', W, lambda x, y, d: np.minimum(.0030, d * .40 + .0003), paint, Rx(90), base='#6a6d75', seed=15, res=1500, step=.0032, inner=3); g = fx('full_moon', '#dfe8ff', 1.1); a = np.linspace(PI * .45, PI * 1.55, 40); bl.tube(g, np.c_[np.cos(a) * .0852, np.zeros(40), np.sin(a) * .0852], .0019 * np.sin(np.linspace(0, PI, 40)) ** .5 + .0002, 5)
    tilt = Node('Tilt', t=(0, c, 0), r=(38, 0, 22)); tilt.add(part('Sweep', bl)); return [part('Head', me), part('Moon', mo, (0, c, 0)), tilt], me.sockets, ((0, .288), (0, .387)), [Anim('idle', 24, lambda t: {'Moon': {'r': (0, 15 * t, 0)}, 'Sweep': {'r': (0, -60 * t, 0)}}, 10)]

# ------------------------------------------------------------------ spears
def wind_shear():
    """A point forged with a twist, like a gust going up, over two feathered vanes."""
    me = new(); prof = [(.0110, .104), (.0190, .118), (.0265, .140), (.0280, .165), (.0240, .205), (.0165, .255), (.0080, .300), (.0002, .338)]; p = np.array([(y, r) for r, y in prof]); ys = np.linspace(.104, .338, 46)
    f = lambda y, a: max(math.cos(1.5 * (((a - 5.2 * PI * (y - .104) / .234 * .62) + PI / 3) % (2 * PI / 3) - PI / 3)), .02)
    revolve(me, STEEL(), ys, lambda y, a: np.interp(y, *p.T) * (.30 + .70 * (1 - math.sqrt(1 - f(y, a) ** 6 * .999))), 48)
    lathe(me, DARK(), [(.0185, -.018), (.0212, -.014), (.0195, -.008), (.0188, .012), (.0208, .017), (.0208, .021), (.0180, .026), (.0172, .040), (.0195, .044), (.0165, .049), (.0160, .088), (.0185, .092), (.0150, .097), (.0130, .110), (.0001, .118)], 14); [ring(me, IRONWIRE(), R, .0017, y) for y, R in ((.013, .0190), (.025, .0185), (.0975, .0150))]; strap(me, DARK(), .0168, -.128, -.010, .0098, 4, True, STEEL())
    top = cr([(.0, .060), (.022, .064), (.044, .080), (.062, .112)], 6); low = [(.062, .112), (.060, .094), (.052, .086), (.054, .074), (.043, .068), (.044, .056), (.032, .053), (.031, .042), (.016, .044), (.0, .040)]; W = Polygon(np.vstack([top, low[1:]])); W = W.union(shapely.affinity.scale(W, -1, 1, origin=(0, 0))).buffer(0)
    q = shapely.MultiLineString([[(k * a, b), (k * c_, d)] for k in (1, -1) for a, b, c_, d in ((.024, .060, .032, .054), (.034, .068, .044, .069), (.045, .078, .053, .086))])
    def paint(s, X, Y, D): s.forge(.45, .08, .6, .9, 8, 260); ground(s, np.where(np.abs(X) > .019, D, 1), .0034, '#b6b9bf', .1); engraved(s, dist(q, X, Y), .0015, .5); arris(s, D, .0012, .6)
    plate(me, 'wind_shear', W, lambda x, y, d: np.minimum(.0050, .0008 + d * .5), paint, base=STEEL_BASE, seed=9, step=.0030); sides(me, 'A', .0080, 0, .070, .0170)
    return [part('Head', me)], me.sockets, ((0, .330), (0, .303)), ()

def momentum_edge():
    """Three barbs swept back by its own speed, the steel run blue and violet with the heat of it."""
    me = new(); r = [(.0, .338), (.013, .284), (.026, .236), (.0300, .214), (.0165, .226), (.0130, .232), (.024, .196), (.0375, .168), (.0430, .150), (.0240, .166), (.0160, .174), (.028, .142), (.0470, .106), (.0545, .082), (.0300, .102), (.0140, .118), (.0110, .104)]; pl = Polygon(np.vstack([r, np.array(r)[::-1] * (-1, 1)])).buffer(-.0006).buffer(.0006)
    hot = ['#b9bbbf', '#8f8260', '#6d5a58', '#50486c', '#35507e', '#3f6c86', '#6d7a82']
    def h(x, y, d): rib = np.where(np.abs(x) < .0060, np.interp(y, [.10, .32], [.0105, .0016]) * np.sqrt(np.clip(1 - (x / .0064) ** 2, 0, 1)), 0); return np.maximum(np.minimum(.0044, d * .42 + .0002), np.minimum(rib, d * .9 + .0004))
    def paint(s, X, Y, D):
        s.forge(.25, .03, .5, .8, 8, 260, ang=1.4); ground(s, D, .0062, '#c2c5cb', .03, 0); a = np.abs(X); u = np.select([Y - a * -.9 > .262, Y + a * .9 > .196], [(.338 - Y) / .118, (.262 - Y - a * .2) / .100], (.200 - Y - a * .2) / .105); u = np.clip((.345 - (Y + a * .25)) / .235 + .035 * s.n(50, 7), 0, 1) * 6; i = np.clip(u.astype(int), 0, 5); C = np.array([rgb(k) for k in hot]); col = C[i] + (C[i + 1] - C[i]) * (u - i)[..., None]; s.lay(col, .62 + .12 * s.n(51, 9) - .35 * np.clip(1 - D / .0030, 0, 1), .26, .6)
        engraved(s, np.where(Y < .30, np.abs(a - .0062), 1), .0014, .5); arris(s, D, .0010, .7)
    plate(me, 'momentum_edge', pl, h, paint, base='#8b8e94', seed=18, step=.0024, ridges=(.0060,), rough=.3, met=.6, pts=[np.c_[np.full(40, s * .0060), np.linspace(.11, .30, 40)] for s in (-1, 0, 1)])
    lathe(me, DARK(), [(.0185, -.018), (.0212, -.014), (.0195, -.008), (.0188, .012), (.0208, .017), (.0208, .021), (.0180, .026), (.0172, .040), (.0195, .044), (.0165, .049), (.0160, .080), (.0180, .084), (.0145, .090), (.0125, .104), (.0085, .130), (.0001, .140)], 14); [ring(me, IRONWIRE(), R, .0017, y) for y, R in ((.013, .0190), (.025, .0185), (.0895, .0148))]; strap(me, DARK(), .0168, -.128, -.010, .0098, 4, True, STEEL()); sides(me, 'A', .0080, 0, .066, .0170)
    return [part('Head', me)], me.sockets, ((0, .330), (0, .303)), ()

# ------------------------------------------------------------------ war picks
def variety_show():
    """A tool for every trick: a beak before, and behind it a hook, a hammer and a barb, no two alike; a crescent on top."""
    me = new(); beak(me, STEEL(), [(.018, .082), (.06, .089), (.13, .093), (.19, .085), (.236, .066)], [.0165, .0150, .0115, .0072, .0004]); bbox(me, DARK(), (.040, .058, .040), T(0, .076, 0), .18); bbox(me, DARK(), (.007, .040, .040), M(T(.022, .082, 0), Rz(8)), .24); bbox(me, STEEL(), (.005, .034, .034), M(T(.030, .0835, 0), Rz(8)), .24)
    beak(me, STEEL(), [(-.014, .092), (-.036, .108), (-.062, .128), (-.078, .152), (-.070, .172), (-.056, .170)], [.0095, .0085, .0070, .0056, .0036, .0004], 6)                  # the hook
    X90 = lambda x, y=.077: M(T(x, y, 0), Rz(90)); lathe(me, DARK(), [(.0125, 0), (.0088, .008), (.0088, .034), (.0120, .040)], 8, X90(-.018)); bbox(me, STEEL(), (.026, .031, .031), T(-.069, .077, 0), .2); bbox(me, DARK(), (.0040, .034, .034), T(-.0560, .077, 0), .2)
    beak(me, STEEL(), [(-.014, .060), (-.036, .046), (-.060, .026), (-.088, -.004)], [.0095, .0080, .0062, .0004], 6)                                                                  # the barb
    for p, q in (((-.050, .034), (-.046, .058)), ((-.066, .019), (-.064, .042))): point(me, STEEL(), (*p, 0), (*q, 0), .0046, 4)
    C = Point(0, .150).buffer(.030, 24).difference(Point(0, .163).buffer(.0265, 24)); C = C.union(shapely.box(-.006, .112, .006, .128))
    def paint(s, X, Y, D): s.forge(.42, .10, .7, 1.0, 9, 300); ground(s, np.where(Y > .134, np.abs(np.hypot(X, Y - .163) - .0265), 1), .0050, '#b9bcc2', .1); arris(s, D, .0012, .6)
    plate(me, 'variety_show', C, lambda x, y, d: np.minimum(.0046, .0006 + d * .55), paint, base=STEEL_BASE, seed=22, step=.0026)
    lathe(me, DARK(), [(.0185, -.016), (.0208, -.012), (.0192, -.006), (.0192, .004), (.0212, .008), (.0192, .012), (.0182, .052)], 8); lathe(me, DARK(), [(.0180, .102), (.0195, .107), (.0150, .113), (.0100, .117), (.0120, .121), (.0070, .125)], 8); strap(me, DARK(), .0172, -.112, -.010, .0100, 3, True, STEEL()); band(me, DARK(), .0172, -.062, .005, .0042); sides(me, 'A', .0092, 0, .077, .0200)
    return [part('Head', me)], me.sockets, ((-.086, .062), (.234, .068)), ()

def killer_instinct():
    """A raven's skull that has learned to like it: the stone looks out of its eyes, the beak is shod in steel, its kills cut along it."""
    me = new(); v = Vol((-.066, .020, -.040), (.205, .140, .040), .0013); a = v.blob((-.004, .084, 0), (.0370, .0305, .0275), .008); a = v.limb([(.012, .090, 0, .0225), (.042, .092, 0, .0168), (.090, .0950, 0, .0125), (.140, .0915, 0, .0096), (.186, .0800, 0, .0070)], .007, a)
    for s in (1, -1): a = v.limb([(-.014, .066, s * .0170, .0085), (.030, .064, s * .0120, .0060), (.080, .0670, s * .0060, .0052)], .004, a); a = v.limb([(-.010, .098, s * .0165, .0080), (.020, .1025, s * .0150, .0070), (.044, .0990, s * .0080, .0050)], .004, a)      # cheek bones, brows
    a = v.limb([(.070, .0665, 0, .0062), (.110, .0670, 0, .0052), (.140, .0650, 0, .0030)], .004, a); a = v.limb([(-.030, .088, 0, .0120), (-.050, .096, 0, .0070), (-.062, .102, 0, .0030)], .006, a)
    for s in (1, -1): a = -smax_(-a, v.blob((.0205, .0850, s * .0270), (.0128, .0118, .0130)), .003); a = -smax_(-a, v.limb([(.066, .0960, s * .0128, .0032), (.086, .0955, s * .0122, .0020)], .002), .002)      # eyes, nostrils
    X, Y, Z = np.moveaxis(v.G, -1, 0); v.H = gaussian_filter(a, .6)
    cuts = [LineString([(x, .0985 + .003 * (i % 2)), (x - .004, .0855)]) for i, x in enumerate((.098, .1045, .111, .1175))] + [LineString([(.093, .0885), (.122, .0965)])]
    def paint(s):
        staffs.bonework(s, v); x, y = s.P[:, 0], s.P[:, 1]; e = np.minimum(np.linalg.norm((s.P - (.0205, .0850, .022)) / 1, axis=1), np.linalg.norm(s.P - (.0205, .0850, -.022), axis=1)); s.lay('#120c09', s.full(np.clip((.0155 - e) / .005, 0, 1)) * .9, .9)
        for l in cuts: s.lay('#1a0e0a', s.full((dist(l, x, y) < .0010) & (y > .08)) * .95, .9, 0, -.6)
        s.lay('#5a4632', s.full(np.clip((x - .13) / .05, 0, 1)) * .4)
    staffs.put(me, staffs.carve('killer_instinct', v, 6500, '#8d8570', 173, .6, paint, 1500), np.eye(4))
    beak(me, STEEL(), [(.142, .0915), (.170, .0855), (.200, .0785), (.222, .0700), (.2375, .0560)], [.0128, .0112, .0088, .0052, .0004], 6); q = M(T(.144, .0912, 0), Rz(-101)); lathe(me, DARK(), [(.0128, -.004), (.0150, -.003), (.0150, .004), (.0130, .005)], 14, q); [stud(me, STEEL(), (.1445, .0912, s * .0146), .0030, 'z', s, .6) for s in (1, -1)]
    for i, (x0, y0, x1, y1, r) in enumerate(((-.030, .104, -.074, .142, .0062), (-.036, .092, -.092, .112, .0068), (-.034, .076, -.086, .078, .0062), (-.028, .062, -.070, .046, .0052))): beak(me, DARK(), [(x0, y0), ((x0 + x1) / 2, (y0 + y1) / 2 + .006), (x1, y1)], [r, r * .72, .0004], 5)      # hackles
    lathe(me, DARK(), [(.0185, -.016), (.0208, -.012), (.0192, -.006), (.0192, .004), (.0212, .008), (.0192, .012), (.0186, .058)], 12); helix(me, STRIP(), .018, .050, .0205, .0034, 4.2); tails(me, STRIP(), .022, .0215, .050, .0024, -.6); strap(me, DARK(), .0172, -.112, -.010, .0100, 3, True, STEEL()); band(me, DARK(), .0172, -.062, .005, .0042)
    for q, s in ((FZ, 1), (BZ, -1)): setting(me, 'A', .0072, M(T(.0205, .0850, s * .0165), q))
    return [part('Head', me)], me.sockets, ((-.086, .062), (.234, .060)), ()
def smax_(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return a * (1 - h) + b * h + k * h * (1 - h)

ALL = dict(full_strength=full_strength, mirror_twin=mirror_twin, collector=collector, loosed_edge=loosed_edge, still_life=still_life, opening_act=opening_act, full_moon=full_moon, wind_shear=wind_shear, momentum_edge=momentum_edge, variety_show=variety_show, killer_instinct=killer_instinct)
def job(id_):
    nodes, socks, (a, b), anims = ALL[id_](); r = Node(id_); r.add(*nodes)
    for i, (st, rad, m) in enumerate(socks): m = np.asarray(m, float); n = r.add(Node(f'gem_{SHAPE[st]}_{i}', t=tuple(m[:3, 3]), s=(rad,) * 3)); n.r = mat_to_quat(m[:3, :3])
    r.add(Node('blade_a', t=(*a, 0)), Node('blade_b', t=(*b, 0))); p = OUT + id_ + '.glb'
    if not os.path.exists(p + '.import'): open(p + '.import', 'w').write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\ngltf/embedded_image_handling=3\ngltf/texture_map_mode=1\n')
    write_glb(p, r, list(anims), smooth_tex=True, indexed=True); print(id_, os.path.getsize(p) // 1024, 'KB', [(n.name, sum(len(q) // 3 for q, _ in n.mesh.groups.values())) for n in r.children if n.mesh], flush=True)
if __name__ == '__main__':
    from concurrent.futures import ProcessPoolExecutor
    ids = [i for i in ALL if not sys.argv[1:] or i in sys.argv[1:]]
    with ProcessPoolExecutor(4) as ex: list(ex.map(job, ids))
