"""The ten named shafts (notes/parts.md): each looks like what it does, and the rarer the more so. Uncommon keep the plain
shaft's wood, bone and iron in a new shape, Rare add a material of their own, Epic glows and moves, Legendary more of both.
  python3 tools/weapon_models/parts/shafts.py [id ...]     writes assets/models/parts/<id>.glb
A file holds a shaft per weapon family: nodes maul, short, sickle, spear (build.py POOLS), origin at the head, down -Y.
What tells a shaft apart sits between the hand and the head (`main`); the sickle has no room there, so it wears it on its butt
(`tail`). Seen from the hand, the screen runs along X. A mesh whose first material is an fx_ one gets no black line."""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'gear'))
from concurrent.futures import ProcessPoolExecutor
from kit import *
from heads import band
from build import POOLS, LONG
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'assets', 'models', 'parts') + os.sep
STUB = '[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\ngltf/embedded_image_handling=3\ngltf/texture_map_mode=1\n'

def save(name, root, anims=()):
    if not os.path.exists(OUT + name + '.glb.import'): open(OUT + name + '.glb.import', 'w').write(STUB)
    write_glb(OUT + name + '.glb', root, list(anims), smooth_tex=True, indexed=True)
    def tris(n): return (sum(len(p) // 3 for p, _ in n.mesh.groups.values()) if n.mesh else 0) + sum(tris(c) for c in n.children)
    print(name, os.path.getsize(OUT + name + '.glb') // 1024, 'KB', [(c.name, tris(c)) for c in root.children] or tris(root), flush=True)

# ---------- materials of these parts alone (each is stored in the files that use it)
_own = {}
def own(fn):
    def get():
        if fn.__name__ not in _own: _own[fn.__name__] = dressed('part_' + fn.__name__.lower(), fn())
        return _own[fn.__name__]
    return get
def tile(base, seed, rough=.5, metal=.4, h=256, w=256): return Srf(h, w, base, seed, PX, rough, metal)
@own
def METEOR():
    """Iron that fell: a black crust thumbprinted by the air, still showing fire where it split."""
    s = tile('#5a4c43', 101, .66, .35); d1, d2, j = s.cells(13); s.H += 2.6 * np.clip(d1, 0, 1) ** 2; s.tone(.16 * s.n(1, 5) + .06 * s.n(9, 1)); s.lay('#1c1714', cover(s.n(2, 6, oct=5), .45, .9) * .65, .9, .1)
    c = np.abs(s.n(3, 9, oct=4)); k = np.clip(1 - c * 6, 0, 1) * cover(s.n(4, 14), .8, .8); s.lay('#8a3d1c', np.clip(1 - c * 3.2, 0, 1) * cover(s.n(4, 14), .6, .8) * .8, .6, .2); s.lay('#f0a04a', k, .5, .1, -.4); return s
@own
def BURNT():
    """Iron drawn through the fire: straw, bronze, purple and blue run along it."""
    s = tile('#7d6654', 103, .40, .5); t = s.n(1, 11, (1.6, 1)); s.lay('#c98044', cover(t, .55, 1.) * .8, .35, .5); s.lay('#6a4256', cover(t, .30, .7) * .75, .35, .5); s.lay('#3c4c6c', cover(t, .14, .5) * .8, .35, .5); s.lay('#1b1614', cover(s.n(2, 5, oct=5), .25, .8) * .6, .8); return s
@own
def LEAD():
    s = tile('#5b5d63', 105, .62, .35); s.forge(.12, 0, .5, 1.6, 9, 260, '#2c2d31'); s.lay('#8d8f94', cover(s.n(22, 6, oct=4), .22, .8) * .45, .5); return s
@own
def MERCURY():
    """Quicksilver: it has no colour but the room's, so dark and light stand in bands along it, as on anything polished round."""
    s = tile('#8b96a4', 107, .08, .1); Y, X = np.mgrid[0:256, 0:256]; q = np.sin((X + 7 * s.n(1, 9)) / 256 * 2 * PI * 4); s.lay('#161b24', np.clip(q * 3 - .7, 0, 1) * .95); s.lay('#ffffff', np.clip(-q * 3 - 1.2, 0, 1)); s.lay('#5f7288', np.clip(1 - np.abs(q) * 3, 0, 1) * .5); return s
@own
def SKYSTONE():
    """Pale crystal, clear as a cold morning, white where it frays."""
    s = tile('#86b4c8', 109, .25, .05); s.lay('#4f86a4', cover(s.n(1, 10, (3, 1)), .4, 1.6) * .6); s.lay('#e6f1f2', cover(s.n(2, 5, (6, 1), 4), .35, 1.) * .7, .5); s.lay('#f6fbfb', s.lines(60, 9, PI / 2, .08, 3) * .5); return s

# ---------- the common shaft
class P:
    """One family's shaft, measured."""
    def __init__(s, pool, q=1.0):
        L, grip, gl, r = POOLS[pool]; L += .036 if pool == 'sickle' and q == 1 else 0; s.pool, s.L, s.grip, s.gl, s.r = pool, L * q, grip * q, gl, r; s.g0, s.g1 = -s.grip - gl, -s.grip + gl
        s.main = None if pool == 'sickle' else (s.g1 + .012, {'short': -.088, 'spear': -.040, 'maul': -.022}[pool]); s.tail = (-s.L + .016, s.g0 - .010)
        s.zones = [z for z in (s.main, s.tail) if z and z[1] - z[0] > (.10 if s.main else 0)]
        s.k = {'sickle': .82}.get(pool, 1.0)          # its pieces are smaller by this
def eye_wedge(me, mt, p, iron=False):
    """The short shafts go on up through the head's eye."""
    if p.pool == 'short':
        r = p.r; lathe(me, mt, [(r * .99, -.003), (r * .97, .098), (r * .90, .107), (r * .5, .1095), (.0001, .110)], 8 if iron else 14)
        if not iron: bbox(me, DARK(), (.023, .008, .0040), M(T(0, .1090, 0), Ry(12)))
def grip(me, p, style='A', cap=True):
    """Where the hand goes: a thong wound tight; and the butt."""
    top = p.r * 1.07; sw = lambda y: top * (1 + .05 * math.sin(PI * (y - p.g0) / (p.g1 - p.g0))); wrap(me, STRIP() if style == 'A' else BLACKSTRIP(), p.g0, p.g1, sw, .0132, .0018, 14, .02)
    if style == 'B': helix(me, WIRE(), p.g0, p.g1, [sw(y) + .0010 for y in np.linspace(p.g0, p.g1, 40)], .0010, p.gl * 2 / .0132 * -.5, sides=4)
    for y in (p.g0, p.g1): knot(me, LEATHER() if style == 'A' else WIRE(), y, top * 1.02, .0044, .0017)
    if cap: L, r, mt = p.L, p.r, DARK() if style == 'A' else BRASS(); lathe(me, mt, [(.0001, -L - .021), (r * .55, -L - .020), (r * .80, -L - .015), (r * 1.02, -L - .012), (r * 1.30, -L - .004), (r * 1.30, -L + .004), (r * 1.10, -L + .009), (r * 1.16, -L + .014), (r * 1.02, -L + .018)], 14)
def stave(me, mt, p, f=None, rows=60, segs=16):
    """Shaved wood; f(y, a) carves it (times the radius)."""
    f = f or (lambda y, a: 1.); revolve(me, mt, np.linspace(-p.L, 0, rows), lambda y, a: p.r * (1 + .022 * abs(math.cos(4 * a))) * f(y, a), segs)
def inside(y, z, soft=.02):
    """1 in the zone, easing to 0 at its ends."""
    k = min(max((y - z[0]) / soft, 0), 1) * min(max((z[1] - y) / soft, 0), 1); return k * k * (3 - 2 * k)
def collar(me, mt, y, r, h=.0045): lathe(me, mt, [(r * .9, y - h * 1.5), (r * 1.16, y - h), (r * 1.06, y - h * .4), (r * 1.22, y), (r * 1.06, y + h * .4), (r * 1.16, y + h), (r * .9, y + h * 1.5)], 14)
def at(a, y, r): return M(Ry(-math.degrees(a)), T(r, y, 0))        # +X of the part points out of the shaft at angle a
def fin(me, mt, outline, t, m, edge=.35):
    """A flat piece in the XY plane, t thick in the middle, ground thin at its rim."""
    o = np.asarray(outline, float); c = o.mean(0); n = len(o); F, B = [], []
    ins = c + (o - c) * .55
    for z in (1, -1):
        O = xf(m, np.c_[o, np.full(n, z * t * edge * .5)]); I = xf(m, np.c_[ins, np.full(n, z * t * .5)]); C = xf(m, [[*c, z * t * .5]])[0]; uv = lambda q: (q[0] * PX / 256 / 1, -q[1] * PX / 256)
        for i in range(n):
            j = (i + 1) % n; q = [(O[i], o[i]), (O[j], o[j]), (I[j], ins[j]), (I[i], ins[i])]; q = q if z > 0 else q[::-1]; me.quad(mt, *[a for a, _ in q], *[uv(b) for _, b in q]); tr = [(C, c), (I[i], ins[i]), (I[j], ins[j])]; tr = tr if z > 0 else tr[::-1]; me.tri(mt, *[a for a, _ in tr], *[uv(b) for _, b in tr])
        (F if z > 0 else B).extend(O)
    for i in range(n): j = (i + 1) % n; me.quad(mt, B[i], B[j], F[j], F[i], (0, 0), (.02, 0), (.02, .02), (0, .02))

# ---------- Uncommon
def undertow(me, p):
    """Long Shaft. Slide strikes pull enemies toward you: a current cut into the wood, winding down to the hand, and gaff hooks that drag back."""
    f = lambda y, a: 1.
    stave(me, ASH(), p, f, 30); eye_wedge(me, ASH(), p); grip(me, p); r = p.r
    for z in p.zones:
        n = 3 if z[1] - z[0] > .17 else 2; u = np.linspace(0, 1, 90); t = 2 * PI * (z[1] - z[0]) / .062 * (1 - (1 - u) ** 1.7)             # the current: slow at the head, faster and faster to the hand
        for ph in (0, PI): me.tube(BOGOAK(), np.c_[np.cos(-t[::-1] + ph) * r * 1.02, z[0] + (z[1] - z[0]) * (1 - u[::-1]), np.sin(-t[::-1] + ph) * r * 1.02], .0024 + .0014 * u, 5)
        for i in range(n):
            y = z[0] + (z[1] - z[0]) * (i + .62) / n; k = p.k * (1.05 + .14 * i); s = (1 if i % 2 else -1); band(me, DARK(), r * 1.10, y, .0055, .0026)
            m = at(0 if s > 0 else PI, y, 0); me.tube(DARK(), cr([(r * .9, -.002, 0), (r + .012 * k, .007 * k, 0), (r + .023 * k, .001 * k, 0), (r + .025 * k, -.016 * k, 0), (r + .018 * k, -.034 * k, 0)], 6), np.interp(np.linspace(0, 1, 25), [0, .5, .8, 1], [.0046, .0040, .0026, .0002]) * k, 7, m); stud(me, STEEL(), (0, y, r * 1.22), .0032)
def piercing_dash(me, p):
    """Long Shaft. Dash strikes go on into the next enemy: one broadhead behind another, both threaded on the shaft."""
    stave(me, ASH(), p, lambda y, a: .92, 30); eye_wedge(me, ASH(), p); grip(me, p, cap=False); r = p.r
    lathe(me, DARK(), [(r * .95, -p.L + .016), (r * 1.2, -p.L + .012), (r * 1.05, -p.L + .004), (r * .9, -p.L), (r * .45, -p.L - .030), (.0001, -p.L - .058)], 4); band(me, STEEL(), r, -p.L + .018, .003, .0026)
    for z in p.zones:
        n = 2; h = min((z[1] - z[0]) / n * .92, .092) * (1 if p.main else .95); w = min(h * .46, .034) * p.k
        for i in range(n):
            y = z[0] + .004 + (z[1] - z[0]) * i / n; o = [(-.004, h), (.004, h), (w * .42 + .004, h * .52), (w + .006, .0), (w * .45 + r * .3, h * .17), (r * .7, h * .10), (-r * .7, h * .10), (-w * .45 - r * .3, h * .17), (-w - .006, 0), (-w * .42 - .004, h * .52)]
            pl = Polygon(o)
            def paint(s, X, Y, D): s.forge(.16, .05, .3, .7, 8, 420); ground(s, D, .0045, '#b4b7bd', .15); arris(s, D)
            for a in (0, 90): plate(me, f'broadhead_{p.pool}', pl, lambda x, y, d: np.minimum(.0042, .0006 + d * .55), paint, M(T(0, y, 0), Ry(a)), base='#8d9096', seed=61, res=1100, step=.005)
            lathe(me, DARK(), [(r * .9, y + h * .06), (r * 1.14, y + h * .10), (r * 1.08, y + h * .45), (r * .92, y + h * .70)], 12); band(me, DARK(), r * 1.1, y + h * .14, .004, .0026)
def afterimage(me, p):
    """Bone Shaft. Timed dash strikes land again: the bone has a second one beside it, thinner, a step behind."""
    r = p.r; W = DARK(); z = p.main or p.tail; a, b = z
    solid = [(-p.L, a), (b, 0)] if p.main else [(-p.L, a), (b, 0)]
    for y0, y1 in solid:
        if y1 - y0 > .004: revolve(me, BONE(), np.linspace(y0, y1, 8), lambda y, t: r * (1 + .05 * math.cos(2 * t + .6)), 16)
    u = np.linspace(0, 1, 17); bow = np.sin(PI * u) ** .7; y = a - .006 + (b - a + .012) * u; k = p.k
    me.tube(BONE(), np.c_[-.0045 - .0085 * bow * k, y, 0 * u], r * (.80 - .22 * bow + .05 * np.cos(u * 2 * PI)), 12)
    lag = u ** 1.0; me.tube(BONE(), np.c_[.0045 + .0185 * bow * k, y, .003 * bow], r * (.70 - .36 * bow), 10)                # the ghost: thinner, bowed further out
    for yy, s in ((a, 1), (b, -1)): dags(me, W, r * 1.12, yy, .012, 7, .0018, s, .008); collar(me, W, yy - s * .008, r * 1.02)
    if p.main and p.tail[1] - p.tail[0] > .1: c = sum(p.tail) / 2; w = .0228; revolve(me, CARVEDBONE(), [c - w, c - w + .001, c, c + w - .001, c + w], lambda y, t: r * 1.02 + (.001 if abs(y - c) < w - .0005 else -.0004), 16)
    eye_wedge(me, ASH(), p); grip(me, p)
def riptide(me, p):
    """Ash Shaft. A slide strike runs on into a dash strike: two laths that cross and carry each other up, ending in a breaking wave."""
    r = p.r; cuts = sorted(p.zones); ys = [-p.L] + [v for z in cuts for v in z] + [0]
    for y0, y1 in zip(ys[::2], ys[1::2]):
        if y1 - y0 > .003: revolve(me, ASH(), np.linspace(y0, y1, 6), lambda y, a: r * (1 + .022 * abs(math.cos(4 * a))), 16)
    for a, b in cuts:
        n = max(int((b - a) / .0052), 14); u = np.linspace(0, 1, n); turns = max((b - a) / .115, .75); R = (.0062 + .0062 * np.sin(PI * u) ** .6) * p.k
        for ph in (0, PI):
            t = u * turns * 2 * PI + ph; me.tube(ASH(), np.c_[np.cos(t) * R, a - .008 + (b - a + .016) * u, np.sin(t) * R], r * (.60 - .10 * np.sin(PI * u)), 9)
        for y in (a, b): helix(me, CORD(), y - .007, y + .007, r * 1.10, .0021, 3.5)
        for s in (1, -1):                              # the crest curls over, forward
            k = p.k * (1 if s > 0 else .8); y = b - .012 - (0 if s > 0 else .030); me.tube(ASH(), cr([(s * r * .6, y - .030, 0), (s * (r + .009 * k), y - .010, 0), (s * (r + .020 * k), y + .008 * k, 0), (s * (r + .029 * k), y + .008 * k, 0), (s * (r + .030 * k), y - .002 * k, 0), (s * (r + .024 * k), y - .004 * k, 0)], 6), np.interp(np.linspace(0, 1, 31), [0, .35, .75, 1], [.0055, .0062, .0036, .0010]) * k, 8)
    eye_wedge(me, ASH(), p); grip(me, p)

# ---------- Rare
def ironbar(me, p, mt=None, k=1.0): lathe(me, mt or DARK(), [(p.r * k, -p.L), (p.r * .96 * k, -p.L * .5), (p.r * k, 0)], 8)
def meteor_strike(me, p):
    """Iron Shaft. Slam the ground from above: a fallen star caught in the shaft on its way to the head, its fire swept back behind it."""
    ironbar(me, p); eye_wedge(me, DARK(), p, True); grip(me, p); r = p.r
    for z in p.zones[:1]:
        h = z[1] - z[0]; R = min(.032, h * .25) * p.k; c = z[1] - R * 1.05; g = np.random.default_rng(4); lump = lambda y, a: R * math.sqrt(max(1 - ((y - c) / (R * 1.12)) ** 2, 0)) * (1 + .10 * math.sin(3 * a + 40 * y) + .07 * math.sin(5 * a - 90 * y + 1)); revolve(me, METEOR(), c + R * 1.12 * -np.cos(np.linspace(.0, PI, 15)), lambda y, a: max(lump(y, a), 1e-4), 20)
        l = min(h - R * 1.7, .120); y1 = c - R * .55; tail = lambda y: r * .98 + (R * .99 - r * .98) * max((y - (y1 - l)) / l, 0) ** 1.7          # its fire, beaten in iron: one body, folded and torn into points
        revolve(me, BURNT(), np.linspace(y1 - l, y1 + R * .25, 26), lambda y, a: tail(min(y, y1)) * (1 + .13 * math.cos(6 * a + 24 * y)), 36)
        for i in range(6):
            a = (2 * PI * i - 24 * (y1 - l * .1)) / 6; k = 1 if i % 2 else .7; ya, yb = y1 - l * .10, y1 - l * (.42 + .26 * k); n = 9; u = np.linspace(0, 1, n); yy = ya + (yb - ya) * u; aa = (2 * PI * i - 24 * yy) / 6; rr = np.array([tail(q) for q in yy]) + .002 + .011 * u ** 1.6 * k; me.tube(BURNT(), np.c_[np.cos(aa) * rr, yy, np.sin(aa) * rr], np.interp(u, [0, .35, 1], [.0055, .0060, .0002]), 6)
        collar(me, DARK(), z[0] + .006, r * 1.02)
def great_weight(me, p):
    """Iron Shaft. Slower and far heavier: a bar as thick as the eye will take, a merchant's weights stacked on it, the biggest by the head."""
    r = p.r; ironbar(me, p, None, 1.0); eye_wedge(me, DARK(), p, True); grip(me, p, cap=False)
    for z in p.zones:
        a, b = z; n = 4 if b - a > .15 else 3; w = np.linspace(.72, 1.18, n); w = w / w.sum() * (b - a) * .94; y = a
        for i in range(n):
            R = (.0235 + .0125 * i / (n - 1)) * (p.k if p.main else .80); h = w[i] * .90; mt = LEAD() if i % 2 == 0 else BRASS(); c = min(.0035, h * .2)
            lathe(me, mt, [(r * .9, y), (R - c, y), (R, y + c), (R, y + h * .34), (R * .93, y + h * .38), (R * .93, y + h * .62), (R, y + h * .66), (R, y + h - c), (R - c, y + h), (r * .9, y + h)], 8 if i % 2 == 0 else 20)
            for q in range(4): stud(me, DARK(), tuple(xf(Ry(90 * q + 22.5), [(0, y + h * .5, R * .90)])[0]), .0036, 'z', 1, .5) if q == 0 else None
            y += w[i]
        band(me, DARK(), r, b - .001, .004, .004)
    L = p.L; lathe(me, LEAD(), [(.0001, -L - .030), (r * 1.1, -L - .029), (r * 1.60, -L - .020), (r * 1.60, -L - .002), (r * 1.2, -L + .006), (r * .9, -L + .008)], 8); band(me, BRASS(), r * 1.60, -L - .011, .0035, .0016, 8)
def quicksilver(me, p):
    """Bone Shaft. A faster beat for lighter hits: bone pared thin and bored through, quicksilver running round it and gathering in drops."""
    r = p.r; hole = lambda y, a: 1 - sum(inside(y, z, .012) * (.26 + .20 * abs(math.cos(a + 46 * (y - z[0]))) ** 3) for z in p.zones)
    revolve(me, BONE(), np.linspace(-p.L, 0, 100), lambda y, a: r * hole(y, a), 20); eye_wedge(me, ASH(), p); grip(me, p, cap=False)
    for a, b in p.zones:
        n = int((b - a) / .0030); y = np.linspace(a + .004, b - .004, n); u = np.linspace(0, 1, n); t = -46 * (y - a) ; w = .0036 + .0021 * np.sin(u * 23) ** 4 + .0016 * u; R = r * .66 + .0052 * np.sin(PI * u) ** .3
        for ph in (0, PI): me.tube(MERCURY(), np.c_[np.cos(t + ph) * R, y, np.sin(t + ph) * R], w * np.clip(np.minimum(u, 1 - u) * 14, .25, 1), 9)
        for i, q in enumerate(np.linspace(.12, .90, 6)): j = int(q * n); d = 1.0 + .5 * (i % 2); me.ellipsoid(MERCURY(), .0050 * d, .0062 * d, .0050 * d, 10, 7, T(math.cos(t[j]) * (R[j] + .004), y[j], math.sin(t[j]) * (R[j] + .004)))
        for yy, s in ((a, 1), (b, -1)): dags(me, STEEL(), r * 1.0, yy - s * .001, .013, 6, .0018, s, .006)
    L = p.L; lathe(me, STEEL(), [(r * .9, -L + .014), (r * 1.18, -L + .010), (r * 1.18, -L + .002), (r * .7, -L - .002)], 14); lathe(me, MERCURY(), [(.0001, -L - .030), (r * .62, -L - .027), (r * .92, -L - .018), (r * .80, -L - .008), (r * .50, -L)], 16)
def feather(l, w): t = np.linspace(0, 1, 9); R = np.c_[w * np.sin(PI * t ** .72) * (.55 + .45 * t) + .0008, l * t]; Lh = np.c_[-w * .62 * np.sin(PI * t ** .8) - .0008, l * t]; return np.vstack([R, Lh[::-1][1:-1]])
def updraft(me, p):
    """Crystal Shaft. Hits in the air bounce you up: wings of pale crystal, tier over tier, lifting toward the head."""
    r = p.r; lathe(me, QUARTZ(), [(r * .93, -p.L), (r * .98, p.g1), (r, -.03), (r * .96, 0)], 6); eye_wedge(me, QUARTZ(), p, True); grip(me, p)
    for a, b in p.zones:
        n = 3 if b - a > .15 else 2; l = min((b - a) / n * 1.45, .092) * p.k
        for i in range(n):
            y = a + .008 + (b - a - l) * i / max(n - 1, 1); kk = .80 + .20 * i / max(n - 1, 1); dags(me, STEEL(), r * 1.02, y + .004, .010, 6, .0020, 1, .007); band(me, STEEL(), r * 1.02, y - .002, .003, .0036)
            for s in (0, 180):
                for j, (out, ln, yaw) in enumerate(((30, 1.0, 0), (19, .92, 26), (19, .92, -26), (10, .74, 52), (10, .74, -52))): fin(me, SKYSTONE(), feather(l * kk * ln, .0105 * kk * p.k), .0030, M(Ry(s + yaw), T(r * .92, y, 0), Rz(-out), Rx(-10 if yaw > 0 else 10 if yaw < 0 else 0)), .25)

# ---------- Epic
def shard(me, mt, l, w, t, m, u0, back=.18):
    """A crystal blade, root at the origin, its point up +Y and swept over +X. UV: u is which blade (0..1, a fifth each), v runs root to point."""
    mid = [(0, 0), (w * .30, l * .30), (w * .62, l * .62), (w * 1.15, l)]; wd = [w * .42, w * .56, w * .40, 0]; R = []
    for (x, y), d, v in zip(mid, wd, (0, .3, .62, 1.)): R.append((xf(m, [(x + d, y - d * back, 0), (x, y, t * (d / w) * 1.3), (x - d, y + d * back, 0), (x, y, -t * (d / w) * 1.3)]), v))
    for (A, v0), (B, v1) in zip(R, R[1:]):
        for i in range(4):
            j = (i + 1) % 4; us = [u0 + .2 * e for e in ((1, .5), (.5, 0), (0, .5), (.5, 1))[i]]; a, b, c, d = A[i], A[j], B[j], B[i]; q = [(a, us[0], v0), (b, us[1], v0), (c, us[1], v1), (d, us[0], v1)][::-1]; me.quad(mt, *[x[0] for x in q], *[(x[1], x[2]) for x in q])
def blade_rush(me, p):
    """Crystal Shaft. Each dash strike cuts deeper than the last, five times over: five blades of crystal, each longer than the one
    before, and a light that runs up them in turn."""
    r = p.r; FX = _own.setdefault('fx', Material('fx_blade_rush', color=(.30, .55, .80, 1), rough=.2, emissive=(.1, .25, .4)))
    lathe(me, QUARTZ(), [(r * .93, -p.L), (r * .98, p.g1), (r, -.03), (r * .96, 0)], 6); eye_wedge(me, QUARTZ(), p, True); grip(me, p, 'B')
    for a, b in p.zones:
        H = b - a; lg = np.linspace(.45, 1.0, 5) * max(min(H * .52, .086), .064); ys = a + .006 + (H - lg[-1] * .80 - .006) * np.linspace(0, 1, 5) ** .95
        for i in range(5):
            s = 0 if i % 2 == 0 else 180; k = lg[i]; m = M(Ry(s), T(r * .72, ys[i], 0), Rz(-24)); shard(me, FX, k, k * .31, k * .17, m, i * .2)
            o = M(Ry(s), T(r * .80, ys[i] + .002, 0), Rz(-24)); bbox(me, BLACK(), (k * .30, .010, k * .20), o, .3); bbox(me, BRASS(), (k * .33, .0030, k * .23), M(o, T(0, .0052, 0)), .3)
            H > .13 and band(me, BLACK(), r * 1.0, ys[i], .0045, .0024)
        for a3 in (90, 270): me.tube(BLACK(), xf(Ry(a3), [(r * 1.0, a, 0), (r * 1.0, b, 0)]), [.0034, .0034], 5)
        band(me, BRASS(), r, b, .005, .003)

# ---------- Legendary
def refrain(me, p):
    """Crystal Shaft. A movement strike comes back three times: the shaft is a bell post, and three crescents turn round it one
    behind another, dash, jump and slide each in its own colour, going faint and lighting up again in turn."""
    r = p.r; FX = _own.setdefault('refrain', Material('fx_refrain', color=(.55, .75, .80, 1), rough=.2, emissive=(.2, .4, .45)))
    lathe(me, QUARTZ(), [(r * .93, -p.L), (r * .98, p.g1), (r, -.03), (r * .96, 0)], 6); eye_wedge(me, QUARTZ(), p, True); grip(me, p, 'B')
    for a, b in p.zones:
        H = b - a; k = p.k * (1 if p.main else .8)
        for y in (a + .004, b - .004): band(me, BLACK(), r * 1.04, y, .0050, .0034); band(me, BRASS(), r * 1.10, y, .0020, .0036)          # the posts they turn between
        for q in (45, 165, 285): me.tube(WIRE(), xf(Ry(q), [(r * 1.16, a, 0), (r * 1.16, b, 0)]), [.0011, .0011], 5)                                         # strings, a chord of three
    li = new(); li.name = f'light_{p.pool}'
    for a, b in p.zones:
        H = b - a; k = p.k * (1 if p.main else .8)
        for i in range(3):                             # three crescent blades stood up round the shaft like the ribs of a bell, horns in, each a little less than the one before
            q_ = (1.0, .84, .69)[i]; h = min(H * .47, .084) * q_; out = (r + .041 * k * q_); n = 28; V = []
            for j in range(n + 1):
                u = j / n; t = (u - .5) * math.radians(172); s = math.sin(PI * u) ** .8; y = (a + b) / 2 + h * math.sin(t); x = r * 1.12 + (out - r * 1.12) * math.cos(t); nx, ny = math.cos(t), math.sin(t) * .6
                V.append([(x + nx * d, y + ny * d, z) for d, z in ((.0062 * s * k, 0), (-.0015 * s, .0022 * s + .0001), (-.0125 * s * k * q_, 0), (-.0015 * s, -.0022 * s - .0001))])
            for j in range(n):
                for e in range(4):
                    f = (e + 1) % 4; U = lambda jj, ee: ((i + .04 + .92 * jj / n) / 3, (0., .45, 1., .45)[ee]); q = [(V[j][e], U(j, e)), (V[j + 1][e], U(j + 1, e)), (V[j + 1][f], U(j + 1, f)), (V[j][f], U(j, f))][::-1]; li.quad(FX, *[x for x, _ in q], *[x for _, x in q])
    return li

SHAFTS = {'undertow': (undertow, LONG), 'piercing_dash': (piercing_dash, LONG), 'afterimage': (afterimage, 1.), 'riptide': (riptide, 1.), 'meteor_strike': (meteor_strike, 1.), 'great_weight': (great_weight, 1.),
          'quicksilver': (quicksilver, 1.), 'updraft': (updraft, 1.), 'blade_rush': (blade_rush, 1.), 'refrain': (refrain, 1.)}
def job(name):
    fn, q = SHAFTS[name]; root = Node(name)
    for pool in ('maul', 'short', 'sickle', 'spear'):
        me = new(); me.name = pool; n = root.add(Node(pool, me))
        light = fn(me, P(pool, q))                     # (a glow that moves is a mesh of its own, without the black line)
        if light is not None: n.add(Node(light.name, light))
    save(name, root)
if __name__ == '__main__':
    with ProcessPoolExecutor(4) as e: list(e.map(job, sys.argv[1:] or SHAFTS))
