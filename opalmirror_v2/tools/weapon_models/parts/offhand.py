"""The named off-hand parts: shield faces, grapple chains and staffs, a model each (assets/models/parts/<id>.glb).
What a part does is what it looks like; the rarer, the further it leaves the plain part (Drayton, Dec 30 2026).
Laid out as the plain ones: a face has Face, Fittings and Boss (gear/shields.py), a staff Body and Tip (gear/staffs.py),
a chain hangs down from its origin, front +Z (tools/models/wares_rig.py). Moving pieces are nodes of their own, moved by
"idle", which loops. fx_<id> materials are drawn by shaders/parts/<id>.gdshader
(a mesh whose first material is one gets no outline: solid parts go in first).
  python3 tools/weapon_models/parts/offhand.py [id ...]     (none = all)"""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'gear'))
from concurrent.futures import ProcessPoolExecutor
from kit import *
import kit, shields, staffs, hands, heads
from kit import _m
from glb_kit import mat_to_quat, Anim
from shields import SHAPE, bow, zf, zb, iron, nails, over, boards, sdp, like, BRONZE, T_
from staffs import put, glow, cracks, clouds, coal, orb, points, bezel, shaft, facing, rivet, FACE, GANGUE, COPPER, carve, worn
from hands import Vol
from heads import foil, setting
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'assets', 'models', 'parts') + os.sep
GEMS = {'A': 'steel', 'B': 'relic', 'C': 'rough'}

def write(name, root, anims=()):
    if not os.path.exists(OUT + name + '.glb.import'):       # new: its pictures stay inside the file (the editor fills in the rest)
        open(OUT + name + '.glb.import', 'w').write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\n' + 'gltf/embedded_image_handling=3\ngltf/texture_map_mode=1\n')
    write_glb(OUT + name + '.glb', root, list(anims), smooth_tex=True, indexed=True); print(name, os.path.getsize(OUT + name + '.glb') // 1024, 'KB', flush=True)
def sockets(r, S_):
    for i, (shape_, rad, m) in enumerate(S_): m = np.asarray(m, float); n = r.add(Node(f'gem_{GEMS[shape_]}_{i}', t=tuple(m[:3, 3]), s=(rad,) * 3)); n.r = mat_to_quat(m[:3, :3])
def fx(name, col, em=1.):
    """Light drawn by the part's own shader (this plain glow stands in for it)."""
    k = 'fx_' + name
    if k not in _m: _m[k] = Material(k, None, color=(*(rgb(col) / 255) ** 2.2, 1), emissive=tuple((rgb(col) / 255) ** 2.2 * em), rough=.5)
    return _m[k]
def piece(name, at=(0, 0, 0)): me = new(); me.name = name; return Node(name, me, t=tuple(at))
def turn(axis, deg):
    """A rotation as a quaternion, for keys that go all the way round."""
    a = math.radians(deg) / 2; u = np.asarray(axis, float); u = u / np.linalg.norm(u); return (*(u * math.sin(a)), math.cos(a))
def wave(t, T, ph=0.): return math.sin(2 * PI * (t / T + ph))

# ================================================================ shield faces
def face(kind, st, paint):
    """A plain face's build with another front: its straps, grip and boss stay as they are."""
    old = shields.FACE[kind]; seen = []; shields.FACE[kind] = lambda s, st_: (seen.append(1), paint(s) if len(seen) == 1 else old(s, st_))
    try: r = shields.face(kind, st)
    finally: shields.FACE[kind] = old
    return r
def onto(me, src, lift=0.):
    """A flat piece laid on the bowed front."""
    for mt, g in src.groups.items(): P = np.asarray(g[0], float); q = me._g(mt); q[0].extend(P + np.c_[np.zeros((len(P), 2)), zf(P[:, 0], P[:, 1]) + lift]); q[1].extend(g[1])
def laid(me, name, poly, thick, paint, lift=0., bev=.004, **k):
    t = new(); plate(t, name, poly, lambda x, y, d: np.minimum(thick, .0004 + d * thick / bev), paint, **k); onto(me, t, lift)
def on(x, y, up=0.): return np.array([x, y, float(zf(x, y)) + up])
def top(x): return float(np.interp(abs(x), [p[0] for p in shields._r], [p[1] for p in shields._r]))
def forged(st, rub=.0014, seed=0):
    def f(s, X, Y, D): s.forge(*{'C': (.42, .30, 1.0, 1.4, 9, 140, '#2b2520'), 'A': (.30, .05, .4, .9, 9, 300), 'B': (.58, .04, .3, .7, 9, 220, '#1d1d22')}[st]); arris(s, D, rub, .8)
    return f

def bastion():
    """A castle gate: heavy planks, battlements along the top, and the bar dropped across it."""
    def gate(s):
        X, Y = s.X, s.Y; s.c[:] = rgb('#5d4733'); boards(s, (-.150, -.075, .0, .075, .150), '#2f2118', split=7, cut=.8, dirt=.4)
        for y in (.045, -.130, -.235): over(s, iron(s, 'A', 311 + int(y * 100) % 7), .0125 - np.abs(Y - y), 1.8); nails(s, [(x, y) for x in np.arange(-.1875, .19, .0375)], .0052, '#7c7e84', 2.)
        nails(s, [(x, y) for x in np.arange(-.1875, .19, .0375) for y in (.000, -.042, -.085, -.178)], .0040, '#6a6c72')
    r = face('oak', 'A', gate); f = r.children[0].mesh; w = .056
    for i, x in enumerate((-.158, -.079, 0, .079, .158)):       # the merlons: oak, capped with iron
        y = top(x); z0, z1 = float(zb(x, y)), float(zf(x, y)); m = M(T(x, 0, (z0 + z1) / 2), Rz(-x * 32)); d = z1 - z0
        bbox(f, ASH(), (w, .100, d + .012), M(T(0, y + .002, 0), m), .10); bbox(f, DARK(), (w + .006, .013, d + .020), M(T(0, y + .050, 0), m), .22); bbox(f, DARK(), (w + .004, .010, d + .017), M(T(0, y - .040, 0), m), .2)
        for s in (1, -1): [rivet(f, STEEL(), (x + a, y - .040, (z0 + z1) / 2 + s * (d / 2 + .0085)), (0, 0, s), .0036) for a in (-.018, .018)]
    y = .118; z = float(zf(0, y)) + .017; bbox(f, BOGOAK(), (.500, .034, .026), T(0, y, z), .14)                                  # the bar, in its hooks
    for s in (1, -1):
        bbox(f, DARK(), (.012, .038, .030), T(s * .2465, y, z), .2)
        x = s * .125; b = float(zf(x, y)); q = [(x, y + .030, b + .002), (x, y - .024, b + .002), (x, y - .026, z + .012), (x, y - .018, z + .0195), (x, y + .012, z + .0205)]
        for a, c in zip(q, q[1:]): a, c = np.array(a), np.array(c); m = facing((a + c) / 2, c - a, (1., 0, 0)); bbox(f, DARK(), (.0075, np.linalg.norm(c - a) + .006, .022), m, .2)
        rivet(f, STEEL(), (x, y + .025, b + .0055), (0, 0, 1), .0048); rivet(f, STEEL(), (x, y, z + .0235), (0, 0, 1), .0048)
    return r, ()

def iron_colossus():
    """Held from behind by something far bigger: an iron hand, its fingers over the top, drumming."""
    def hull(s):
        X, Y = s.X, s.Y; t = iron(s, 'B', 321); s.c, s.H, s.r, s.m = t.c, t.H, t.r, t.m; s.H += 4 * np.exp(-np.abs(X) / .04)
        for y in (.075, -.060, -.175): d = Y - y - .10 * np.abs(X); s.lay('#0a0807', np.clip(1.5 - np.abs(d) / .0013, 0, 1), .95, 0, -1.8); s.H += 1.6 * np.exp(-np.clip(d, 0, 1) / .010) * (d > 0); nails(s, [(x, y + .10 * abs(x) + .014) for x in np.arange(-.18, .181, .045)], .0060, '#5b5d63', 2.4)
    r = face('iron', 'B', hull); f = r.children[0].mesh; light = fx('iron_colossus', '#ffb850', 1.6); bl, br = BLACK(), BRASS()
    F = SHAPE.buffer(-.043).difference(SHAPE.buffer(-.088)).difference(shapely.box(-.3, .13, .3, .3))                                   # a second plate over the first
    laid(f, 'colossus_frame', F, .0085, forged('B', .0022), .004, .005, base='#4b4d54', seed=323, res=1100, step=.0058, inner=2.4)
    [rivet(f, br, on(*p, .0120), (0, 0, 1), .0074, .8) for p in [SHAPE.buffer(-.0655).exterior.interpolate(i / 22, True).coords[0] for i in range(22)] if p[1] < .118]
    g = SHAPE.buffer(-.0905).exterior; n = 90; q = [g.interpolate(i / n, True).coords[0] for i in range(n + 1)]; q = [p for p in q[n // 2:] + q[1:n // 2 + 1] if p[1] < .104]; k = int(np.argmax([math.dist(a, b) for a, b in zip(q, q[1:])])); q = q[k + 1:] + q[:k + 1] if math.dist(q[k], q[k + 1]) > .05 else q
    f.tube(light, [on(*p, .0008) for p in q], [.0030] * len(q), 5)
    # ---- the hand
    sh = np.array([(math.copysign(abs(math.cos(a)) ** .45, math.cos(a)), math.copysign(abs(math.sin(a)) ** .45, math.sin(a))) for a in np.linspace(0, 2 * PI, 16, endpoint=False)])
    def bone(me, a, b, w, d, tip=False, at=(0, 0, 0)):
        a, b = np.array(a, float) - at, np.array(b, float) - at; u = b - a; L = np.linalg.norm(u); m = facing(a, u, np.cross(u, (1., 0, 0))); w, d = w / 2, d / 2
        if abs(m[0, 0]) < .5: m = M(m, Ry(90))
        lv = [(.004, w * .86, d * .80), (.009, w, d * .98), (L * .30, w * .95, d * .92), (L * .55, w * .90, d * .88), (L - .016, w * .96, d * .98), (L - .012, w * 1.06, d * 1.10), (L - .005, w * 1.04, d * 1.06), (L - .002, w * .84, d * .8)]
        if tip: lv = [(.004, w * .86, d * .80), (.009, w, d * .98), (L * .4, w * .94, d * .90), (L * .75, w * .80, d * .74), (L * .95, w * .56, d * .50), (L, w * .30, d * .28)]
        me.loft(bl, sh, lv, m)
        for s in (1, -1): p = xf(m, [(s * w * .55, L * .30, 0)])[0]
        return m, L
    def joint(me, p, w, at=(0, 0, 0)): m = M(T(*(np.array(p) - at)), Rz(90)); lathe(me, light, [(.0001, -w * .46), (.0116, -w * .455), (.0116, w * .455), (.0001, w * .46)], 14, m); me.ellipsoid(bl, w * .30, .0185, .0185, 10, 6, T(*(np.array(p) - at))); [lathe(me, br, [(.0130, s * w * .44), (.0148, s * w * .455), (.0120, s * w * .52), (.0001, s * w * .53)][::s], 14, m) for s in (1, -1)]
    parts, keys = [], []
    def finger(i, x, w, d, reach):
        y = top(x); b, z = float(zb(x, y)), float(zf(x, y)); P = [(x, y - .085, b - .034), (x, y + .028, b - .032), (x * 1.0, y + .032, z + .034), (x, y - .040 * reach, z + .037), (x, y - .098 * reach, z + .012)]
        bone(f, P[0], P[1], w, d); a = piece(f'Finger{i}a', P[1]); c = piece(f'Finger{i}b', np.subtract(P[2], P[1])); e = piece(f'Finger{i}c', np.subtract(P[3], P[2]))
        bone(a.mesh, P[1], P[2], w * .97, d, at=P[1]); joint(a.mesh, P[1], w, P[1]); bone(c.mesh, P[2], P[3], w * .94, d * .96, at=P[2]); joint(c.mesh, P[2], w * .97, P[2]); bone(e.mesh, P[3], P[4], w * .90, d * .90, True, P[3]); joint(e.mesh, P[3], w * .92, P[3])
        a.add(c); c.add(e); parts.append(a); keys.append((c.name, e.name, i))
    for i, (x, w, rch) in enumerate(((.1230, .058, .92), (.0420, .064, 1.08), (-.0400, .064, 1.12), (-.1190, .056, .90))): finger(i, x, w, .040, rch)
    bbox(f, bl, (.300, .040, .030), T(0, .128, float(zb(0, .13)) - .036), .3); [rivet(f, br, (x, .128, float(zb(0, .13)) - .0515), (0, 0, -1), .0070) for x in (-.081, 0, .081)]
    # the thumb, round the side
    x, y = -.212, .030; b, z = float(zb(x, y)), float(zf(x, y)); P = [(-.140, .122, b - .040), (-.234, .066, b - .026), (-.238, .046, z + .030), (-.176, .014, z + .040), (-.134, -.002, z + .030)]
    for k, (a, c) in enumerate(zip(P, P[1:])):
        a, c = np.array(a), np.array(c); u = c - a; L = np.linalg.norm(u); v = np.cross(u, (0, 1., 0)); m = facing(a, u, v); m = M(m, Ry(0)); w, d = .046, .036; lv = [(.007, .82, .80), (.011, 1, .98), (L * .5, .92, .90), (L - .012, 1.04, 1.06), (L - .005, .84, .8)] if k < 3 else [(.007, .82, .8), (.012, 1, .98), (L * .6, .82, .8), (L, .32, .3)]
        ax = np.abs(m[1, 0]) > .5; f.loft(bl, sh, [(q, p * (w if ax else d) / 2, r_ * (d if ax else w) / 2) for q, p, r_ in lv], m)
        f.ellipsoid(bl, .0205, .0195, .0205, 10, 6, T(*a))
        if k: v = np.cross(u / L, np.cross(u, (0, 1., 0))); v /= np.linalg.norm(v); mm = facing(a, v, u); lathe(f, light, [(.0001, -.021), (.0118, -.0208), (.0118, .0208), (.0001, .021)], 14, mm); [lathe(f, br, [(.0120, s * .0200), (.0138, s * .021), (.0110, s * .0240), (.0001, s * .0245)][::s], 14, mm) for s in (1, -1)]
    r.add(*parts); LEN = 5.
    def idle(t):
        o = {}
        for c, e, i in keys: u = np.clip((t - .5 - .34 * i) / .85, 0, 1); a = math.sin(PI * u ** .7) ** 2 if u < 1 else 0.; o[c] = {'r': (-17 * a, 0, 0)}; o[e] = {'r': (-9 * a, 0, 0)}
        return o
    return r, (Anim('idle', LEN, idle),)

def aegis_strike():
    """Rams of bronze driven out from the middle, all the way round."""
    def skin(s):
        X, Y = s.X, s.Y; s.c[:] = rgb('#4d3626'); d1, d2, j = s.cells(1.9); q = np.clip((d2 - d1) * 3, 0, 1); s.H += .12 * q; s.lay(.7, 1 - q, .85); s.tone(.15 * s.n(1, 22) + .05 * s.n(2, .9)); s.lay(1.45, cover(s.n(3, 14, oct=5), .22, 1.) * .5, .42); s.lay('#140d09', cover(s.n(4, 16), .32, 1.4) * .5); c = s.lines(9, 40, .6, .4, 9, 2); s.lay(1.7, c * .5, None, None, -.5)
        R_ = np.hypot(X, Y + .010); [engraved(s, np.abs(R_ - r), .0022, .9) for r in np.arange(.095, .33, .0125)]; s.H += .9 * np.abs(np.sin((R_ - .095) * PI / .0125)) * (R_ > .095)                     # the blow, rippling out through the hide
    r = face('hide', 'A', skin); f = r.children[0].mesh; mt, nail = BRONZE(), BRASS(); c = np.array([0, -.010]); E_ = SHAPE.exterior
    a = np.linspace(0, 2 * PI, 73); f.tube(mt, [on(c[0] + .104 * math.cos(x), c[1] + .104 * math.sin(x), .0035) for x in a], [.0082] * 73, 6)
    for k in range(8):
        t = PI / 2 + k * PI / 4; d = np.array([math.cos(t), math.sin(t)]); e = np.array(LineString([c, c + d * .6]).intersection(E_).coords[0]); L = np.linalg.norm(e - c); q = [c + d * x for x in np.linspace(.100, L + .004, 8)]; big = 1.12 if k % 2 == 0 else 1.
        P = [on(*(p if SHAPE.contains(Point(p)) else e), .0045 + .004 * i / 7) + (0, 0, 0) for i, p in enumerate(q)]; f.tube(mt, P, np.linspace(.0165, .0105, 8), 4)
        [rivet(f, nail, on(*(c + d * x), .0155 - (x - .10) * .02), (0, 0, 1), .0052) for x in np.arange(.125, L - .030, .030)]
        o = np.array([*(e - d * .006), float(zf(*(e * .97))) + .004]); m = M(facing(o, np.array([*d, .18]), np.array([0, 0, 1.])), S(big))      # the ram's head, clear of the rim
        lathe(f, mt, [(.0120, -.012), (.0150, -.006), (.0150, .002), (.0125, .005), (.0125, .010), (.0205, .015), (.0225, .020), (.0225, .031), (.0195, .036), (.0090, .0385), (.0001, .039)], 8, m); ring(f, nail, .0150, .0022, -.002, m, 16, 5); ring(f, nail, .0228, .0018, .0255, m, 16, 5)
    return r, ()

def retribution():
    """The pane has taken every blow and kept it: burst into shards that hang in its own light, points turned outward."""
    ground_ = lambda s: (lambda t: (setattr(s, 'c', t.c), setattr(s, 'H', t.H), setattr(s, 'r', t.r), setattr(s, 'm', t.m)))(iron(s, 'B', 341))
    r = face('crystal', 'B', ground_); f = r.children[0].mesh; light = fx('retribution', '#8fe8c4', 1.2); col = '#5f9f90'
    pane = SHAPE.buffer(-.030); t = new(); plate(t, 'tmp', pane, lambda x, y, d: np.full(np.shape(x), .0006), lambda *a: None, base='#808080', res=300, step=.012); tmt = next(iter(t.groups)); t.groups = {light: t.groups[tmt]}; q = f._g(light); P = np.asarray(t.groups[light][0], float); P = P + np.c_[np.zeros((len(P), 2)), zf(P[:, 0], P[:, 1]) + .0010]; q[0].extend(P); q[1].extend(np.c_[P[:, 0] / .5 + .5, .5 - P[:, 1] / .6])
    g = np.random.default_rng(17); n = 11; ang = np.sort(np.arange(n) * 2 * PI / n + g.normal(0, .13, n)); hit = np.array((0, -.010)); rings_ = [np.zeros(n), .078 + g.normal(0, .010, n), .158 + g.normal(0, .016, n), np.full(n, .6)]; at = lambda i, k: hit + (rings_[int(i)][k % 11] * (1 - i % 1) + rings_[min(int(i) + 1, 3)][k % 11] * (i % 1)) * np.array((math.cos(ang[k % 11]), math.sin(ang[k % 11]))); shards, keys = [], []; cells = []
    for k in range(n):                                       # cracks out from one blow, and rings across them, as glass breaks
        for i in (1, 2):
            q = [at(i, k), at(i + 1, k), at(i + 1, k + 1), at(i, k + 1)]; cells += [q] if g.random() < .45 or i == 1 else [[q[0], q[1], (q[1] + q[2]) / 2 + g.normal(0, .02, 2), (q[0] + q[3]) / 2], [(q[0] + q[3]) / 2, (q[1] + q[2]) / 2 + g.normal(0, .001, 2), q[2], q[3]]]
    cells += [[at(1, k) for k in range(n)]]
    for i, c in enumerate(cells):
        p = Polygon(c).buffer(0).intersection(pane).buffer(-.0026, join_style=2)
        if p.is_empty or p.geom_type != 'Polygon' or p.area < .0004: continue
        o = np.array(p.centroid.coords[0]); far = np.linalg.norm(o - (0, -.01)); n = piece(f'Shard{i}'); hue = g.uniform(-1, 1)
        def glass(s, X, Y, D, hue=hue, o=o):
            s.c[:] = mix(rgb('#1c2a2c'), rgb('#37505a'), np.full(s.hw, .5 + .5 * hue)); s.r[:] = .10; s.m[:] = .08; s.tone(.16 * s.n(1, 14) + .06 * s.n(2, 3) + 2.2 * ((X - o[0]) * hue + (Y - o[1]))); s.H += .25 * s.n(3, 10); s.lay('#7fc4ac', np.clip(1 - D / .0040, 0, 1) ** 1.5 * .7, .2); s.lay('#d6f7ea', s.lines(9, 26, hue * 2, .5, 5) * .5, .3, 0, -.2); s.lay('#0c1214', cover(s.n(5, 18), .4, 1.4) * .55); s.lay('#9fc9bd', np.clip(1 - np.abs(s.n(4, 11, oct=4)) * 14, 0, 1) * .22)
        u = (o - hit) / max(far, 1e-6); laid(n.mesh, f'shard{i}', p, .0030 + .020 * far, glass, .0040 + .040 * far, .006, base='#3f6d70', seed=350 + i, res=1100, step=.0065, inner=2.2, rough=.1); P_ = n.mesh.groups[next(iter(n.mesh.groups))][0]; P_[:] = [v + (0, 0, float(((v[:2] - o) @ u) * (.05 + .8 * far))) for v in map(np.asarray, P_)]; shards.append(n); keys.append((n.name, np.array([*(o - (0, -.01)), .05 + far * .4]) * .055, g.uniform(-.08, .08)))
    for i, (x, y, tx, ty, tz, rad) in enumerate(((-.170, .165, -.222, .262, .060, .0165), (.170, .165, .222, .262, .060, .0165), (-.120, .188, -.140, .258, .040, .0105), (.120, .188, .140, .258, .040, .0105), (-.198, .060, -.268, .098, .050, .0125), (.198, .060, .268, .098, .050, .0125), (-.196, -.040, -.262, -.050, .058, .0145), (.196, -.040, .262, -.050, .058, .0145), (-.150, -.190, -.206, -.246, .054, .0130), (.150, -.190, .206, -.246, .054, .0130), (-.060, .200, -.064, .240, .030, .0085), (.060, .200, .064, .240, .030, .0085), (0., -.285, 0., -.366, .050, .0150))):
        points(f, 'retort', col, (x, y, float(zf(x, y)) - .010), (tx, ty, float(zf(x, y)) + tz), rad, 40 + i)
    for q in [[at(1, k) for k in range(12)]] + [[at(1, k), at(1.5, k), at(2, k), at(2.45, k)] for k in range(11)]:      # the same cracks, seen from inside
        L = LineString(q).intersection(SHAPE.buffer(-.024)); L = max(getattr(L, 'geoms', [L]), key=lambda x: x.length); p = np.array([L.interpolate(u, normalized=True).coords[0] for u in np.linspace(0, 1, 34 if len(q) > 5 else 9)]); f.tube(light, np.c_[p, zb(p[:, 0], p[:, 1]) + .0002], [.0022] * len(p), 5)
    r.add(*shards); T0 = 4.
    def idle(t):
        o = {}
        for n, d, ph in keys: k = .5 - .5 * math.cos(2 * PI * (t / T0 + ph)); o[n] = {'t': tuple(d * k ** 1.5)}
        return o
    return r, (Anim('idle', T0, idle, 12),)

# ================================================================ chains, coiled as the grapple carries them
def link(me, mt, at, along_, side, L, W, th, sides=6):
    """A forged link: half its length, half its width, the bar's radius."""
    u = np.asarray(along_, float); u = u / np.linalg.norm(u); v = np.asarray(side, float); v = v - u * (v @ u); v /= np.linalg.norm(v); a = np.linspace(0, 2 * PI, 17); P = np.array([(W * math.cos(x), math.copysign(L - W, math.sin(x)) + W * math.sin(x)) for x in a]); P[[0, 8, 16], 1] = 0
    me.tube(mt, np.asarray(at) + P[:, :1] * v + P[:, 1:] * u, [th] * 17, sides)
def run(me, mt, pts, L, W, th, start=0):
    """Links along a line, each turned a quarter from the last."""
    c = LineString(pts); n = max(int(round(c.length / (2 * (L - th) * .98))), 1); P = [np.array(c.interpolate((i + .5) / n, normalized=True).coords[0]) for i in range(n)]
    for i, p in enumerate(P):
        a = np.array(c.interpolate(i / n, normalized=True).coords[0]); b = np.array(c.interpolate((i + 1) / n, normalized=True).coords[0]); u = b - a; s = np.cross(u, (0, 0, 1.)); s = np.array((1., 0, 0)) if np.linalg.norm(s) < 1e-6 else s; s = s if (i + start) % 2 else np.cross(u, s); link(me, mt, p, u, s, L, W, th)
def loop(R, z, c=(0, -.135), ph=0., tilt=0.): a = np.linspace(0, 2 * PI, 60) + ph; return np.c_[c[0] + R * np.sin(a), c[1] + R * np.cos(a), z + tilt * np.sin(a)]
def coil(me, mt, loops, L, W, th, c=(0, -.135)): [run(me, mt, loop(R, z, c, .4 * i, .008 * (-1) ** i), L, W, th, i) for i, (R, z) in enumerate(loops)]
def chain_root(me): me.name = 'Chain'; r = Node('root'); r.add(Node('Chain', me)); return r
def band_arc(me, mt, m, R, w, t, a0, a1, n=20):
    """A flat band bent round +Y of m, open between its ends."""
    a = np.linspace(a0, a1, n + 1); pr = [(R, -w * .82), (R + t * .7, -w), (R + t, -w * .7), (R + t, w * .7), (R + t * .7, w), (R, w * .82), (R, -w * .82)]; P = [xf(m, [(math.cos(x) * r_, y, math.sin(x) * r_) for r_, y in pr]) for x in a]; l = np.r_[0, np.cumsum([math.dist(p, q) for p, q in zip(pr, pr[1:])])] * PX
    for i in range(n):
        for k in range(6): u0, u1 = a[i] * R * PX / mt.tw, a[i + 1] * R * PX / mt.tw; v0, v1 = l[k] / mt.th, l[k + 1] / mt.th; me.quad(mt, P[i][k], P[i][k + 1], P[i + 1][k + 1], P[i + 1][k], (u0, v0), (u0, v1), (u1, v1), (u1, v0))
    for e, o in ((0, 1), (-1, -1)): p = P[e][:6][::o]; [me.tri(mt, p[0], p[k], p[k + 1], (0, 0), (.02, 0), (.02, .02)) for k in range(1, 5)]

def swing_weight():
    """A hemp coil, and at its end the knot sailors tie round a stone to make a rope fly."""
    me = new(); c = CORD()
    for i, (R, z, y) in enumerate(((.112, .008, 0), (.092, .018, .003), (.114, .032, -.004), (.090, .043, .004), (.104, .056, -.002))): p = loop(R, z, (0, -.120 + y), i, .005 * (-1) ** i); me.tube(c, p, [.0118] * len(p), 8)
    for a in (.3, 2.2, 4.3): d = np.array((math.sin(a), math.cos(a), 0)); m = facing(np.array((0, -.120, .032)) + d * .101, np.cross(d, (0, 0, 1.)), d); me.loft(LEATHER(), np.array([(math.cos(x), math.sin(x)) for x in np.linspace(0, 2 * PI, 14, endpoint=False)]), [(-.013, .0225, .0385), (-.011, .0255, .0415), (.011, .0255, .0415), (.013, .0225, .0385)], m)
    b = np.array((0, -.335, .034)); R = .049; r_ = .0098
    p = cr([(.070, -.205, .058), (.040, -.236, .060), (.008, -.258, .046), (0, -.285, .036), (0, -.300, .034)], 8); me.tube(c, p, [.0112] * len(p), 8); me.ellipsoid(BLACKLEATHER(), R * .93, R * .93, R * .93, 14, 9, T(*b))
    for k, q in enumerate((np.eye(4), Rx(90), Rz(90))):       # three bundles of four turns, each over the last
        for j in range(4): h = (j - 1.5) * r_ * 1.95; ring(me, c, math.sqrt(R * R - h * h) + .0012 * k, r_, h, M(T(*b), Ry(24), Rx(14), q), 22, 6)
    lathe(me, DARK(), [(.0125, -.010), (.0175, -.008), (.0180, .004), (.0150, .009), (.0125, .010)], 12, T(0, -.281, .036)); [rivet(me, STEEL(), (math.cos(x) * .0175, -.283, .036 + math.sin(x) * .0175), (math.cos(x), 0, math.sin(x)), .0030) for x in np.arange(6) * PI / 3]
    return chain_root(me), ()

def chain_gang():
    """One chain, and shackles for everyone else."""
    me = new(); ir, bz = IRON(), BRONZE(); coil(me, ir, ((.104, .002), (.100, .034)), .0225, .0125, .0050, (0, -.115))
    for i, (x, h, a, tw) in enumerate(((-.098, .030, 14, 25), (-.034, .072, 4, -35), (.036, .040, -5, 30), (.100, .066, -13, -20))):
        y0 = -.115 - math.sqrt(max(.102 ** 2 - x * x, 0)) ; o = np.array((x, y0 - .004, .020)); e = o + (math.sin(math.radians(a)) * -h * .6, -h, .006 * (-1) ** i); run(me, ir, [o, e], .0150, .0085, .0034, i)
        m = M(T(*(e - (0, .041, 0))), Rz(a * .6), Ry(tw), Rx(90)); band_arc(me, bz, m, .0290, .0125, .0055, math.radians(-75), math.radians(255)); ring(me, bz, .0060, .0024, 0, M(m, T(0, 0, -.0405), Rx(90), Rz(90)), 12, 5)
        for s in (1, -1): q = math.radians(-75 if s < 0 else 255); u = np.array([math.cos(q), 0, math.sin(q)]); bbox(me, bz, (.0165, .0230, .0052), M(m, T(*(u * .0375)), Ry(-math.degrees(q))), .2)
        rivet(me, BRASS(), xf(m, [(.0345, 0, 0)])[0], m[:3, 0], .0048); rivet(me, BRASS(), xf(m, [(-.0345, 0, 0)])[0], -m[:3, 0], .0048); me.tube(ir, xf(m, [(-.0080, .003, -.0375), (.0080, .003, -.0375)]), [.0030, .0030], 6)
    return chain_root(me), ()

def blood():
    if 'blood' not in _m: _m['blood'] = Material('part_blood', None, color=(.016, .0022, .0020, 1), rough=.22, metal=0.)
    return _m['blood']
def meat_hook():
    """What the butcher hangs a carcass from. It has not been cleaned."""
    me = new(); bl = BLACK(); coil(me, bl, ((.108, .0), (.078, .010), (.104, .034)), .0205, .0098, .0040, (0, -.112)); r = chain_root(me); keys = []
    def hang(name, x, k, ph, z):
        y0 = -.112 - math.sqrt(.106 ** 2 - x * x) + .004; n = piece(name, (x, y0, z)); h = n.mesh; q = [(0, -.034, 0), (.001, -.060, 0), (.002, -.092, 0), (-.008, -.122, 0), (-.012, -.150, 0), (.010, -.182, 0), (.045, -.186, 0), (.070, -.160, 0), (.070, -.128, 0), (.058, -.104, 0)]; q = np.array(q) * (k, k, k); P = cr(q, 7); u = np.linspace(0, 1, len(P)); R = np.interp(u, [0, .15, .45, .72, .90, 1], [.0078, .0072, .0098, .0100, .0062, .0003]) * k ** .6
        h.tube(bl, P, R, 8); i0 = int(len(P) * .83); h.tube(STEEL(), P[i0:], R[i0:] + .0004, 8); link(h, bl, (0, -.024 * k, 0), (0, 1., 0), (1., 0, 0), .0165, .0092, .0040)
        [ring(h, BRASS(), .0088 * k ** .6, .0020, 0, facing(P[j], P[j + 1] - P[j], np.array((0, 0, 1.))), 14, 5) for j in (3, 6)]
        g = P[int(len(P) * .62)]                                                       # a barb, so nothing slides back off
        j = int(len(P) * .90); d = P[j] - P[j + 1]; d /= np.linalg.norm(d); point(h, STEEL(), P[j], P[j] + np.array((-.022 * k, 0, 0)) + d * .020 * k, .0050 * k, 5)
        a, b = int(len(P) * .56), int(len(P) * .86); w = [R[i] + .0011 * math.sin(PI * (i - a) / (b - a)) ** .5 for i in range(a, b + 1)]; h.tube(blood(), P[a:b + 1] - (0, .0009, 0), w, 8); lo = P[np.argmin(P[:, 1])]
        [h.tube(blood(), [lo + (dx * k, -.006, dz), lo + (dx * k, -.013, dz), lo + (dx * k, -.013 - l * k, dz), lo + (dx * k, -.016 - l * k, dz)], [.0040, .0024, .0030, .0006], 6) for dx, l, dz in ((-.013, .010, .001), (.006, .020, 0), (.018, .006, -.001))]
        r.add(n); keys.append((name, k, ph)); return n, lo + (.006 * k, -.030 * k, 0)
    n, lo = hang('Hook', .0, 1.12, 0., .020); hang('HookL', -.076, .62, .22, .006); hang('HookR', .078, .54, .61, .036)
    d = piece('Drop', lo); lathe(d.mesh, blood(), [(.0001, .010), (.0016, .005), (.0040, -.001), (.0046, -.005), (.0034, -.0088), (.0001, -.0104)], 10); n.add(d); T0 = 6.
    def idle(t):
        o = {nm: {'r': (0, 5 * wave(t, T0, ph + .3), (4.5 + 2 * (1 - k)) * wave(t, T0 / (1 if k > 1 else 2), ph))} for nm, k, ph in keys}; u = (t % 3.) / 3.; g = np.clip(u / .62, 0, 1); fall = np.clip((u - .66) / .20, 0, 1); s = max(.02, g ** .7) if u < .86 else .02; o['Drop'] = {'t': (0, -.13 * fall ** 2 if u < .87 else 0., 0), 's': (s, s, s)}; return o
    return r, (Anim('idle', T0, idle, 24),)

def rubble():
    if 'rubble' not in _m: s = Srf(128, 128, '#8b7355', 361, PX, .92, 0.); s.tone(.16 * s.n(1, 9) + .10 * s.n(2, 1.6)); s.lay('#3a2c1f', cover(s.n(3, 5, oct=5), .30, 1.) * .6); s.H += .5 * s.n(4, 3); _m['rubble'] = dressed('fine_rubble', s)
    return _m['rubble']
def wrecking_ball():
    """A ball that has been through walls and brought them along, white hot where it is split."""
    me = new(); ir = IRON(); coil(me, ir, ((.076, .004), (.073, .048)), .0310, .0185, .0078, (0, -.090)); r = chain_root(me); light = fx('wrecking_ball', '#ffb850', 1.6)
    y0 = -.158; n = piece('Swing', (0, y0, .026)); h = n.mesh; run(h, ir, [(0, .006, 0), (0, -.058, 0)], .0230, .0140, .0062); C = np.array((0, -.158, 0)); R = .092
    b = piece('Ball', C); B = b.mesh; bl = BLACK(); p = (1 + 5 ** .5) / 2; V = np.array([[-1, p, 0], [1, p, 0], [-1, -p, 0], [1, -p, 0], [0, -1, p], [0, 1, p], [0, -1, -p], [0, 1, -p], [p, 0, -1], [p, 0, 1], [-p, 0, -1], [-p, 0, 1]], float); V /= np.linalg.norm(V[0])
    F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]; g = np.random.default_rng(6); nn = lambda v: v / np.linalg.norm(v)
    for i, f in enumerate(F):                                # its shell, split into plates that no longer meet
        T3 = V[list(f)]; c = nn(T3.mean(0)); lift = g.uniform(-.0015, .0035); N = 5; gap = g.uniform(.085, .15); G = {}
        for a in range(N + 1):
            for d in range(N + 1 - a): w = np.array((a, d, N - a - d)) / N; edge = min(w) * N; q = nn(w @ T3 * (1 - gap) + c * gap); G[a, d] = (q * (R + lift - (.0055 if edge < .5 else 0)), q)
        for a in range(N):
            for d in range(N - a):
                for tri in ([(a, d), (a + 1, d), (a, d + 1)],) + (([(a + 1, d), (a + 1, d + 1), (a, d + 1)],) if a + d < N - 1 else ()): X = [G[t][0] for t in tri]; X = X if np.dot(np.cross(X[1] - X[0], X[2] - X[0]), c) > 0 else X[::-1]; B.ptri(bl, *X)
        rim_ = [(a, 0) for a in range(N)] + [(N - k, k) for k in range(N)] + [(0, N - k) for k in range(N)]
        for s, e in zip(rim_, rim_[1:] + rim_[:1]): X = [G[s][0], G[e][0], G[e][1] * (R - .016), G[s][1] * (R - .016)]; X = X if np.dot(np.cross(X[1] - X[0], X[2] - X[0]), X[0] - c * R) > 0 else X[::-1]; B.ptri(bl, X[0], X[1], X[2]); B.ptri(bl, X[0], X[2], X[3])
        m = facing(c * (R + lift - .003), c, np.array((.3, .8, .5))); lathe(B, bl, [(.0170, .0), (.0170, .0035), (.0140, .0060), (.0060, .0150), (.0001, .0185)], 4, m)
    B.ellipsoid(light, R - .010, R - .010, R - .010, 24, 14); lathe(h, bl, [(.0001, -.022), (.0260, -.020), (.0290, -.012), (.0240, .000), (.0130, .006), (.0110, .012), (.0001, .014)], 12, T(0, C[1] + R - .002, 0)); link(h, ir, (0, C[1] + R + .018, 0), (0, 1., 0), (1., 0, 0), .0170, .0110, .0052)
    o = piece('Rubble', C)                                    # bits of the last wall, still going round with it
    for i in range(7):
        a = i * 2 * PI / 7 + g.uniform(-.25, .25); q = np.array((math.cos(a) * .131, g.uniform(-.014, .014), math.sin(a) * .131)); k = g.uniform(.75, 1.25); m = M(T(*q), Ry(g.uniform(0, 180)), Rx(g.uniform(0, 90)))
        bbox(o.mesh, rubble(), (.036 * k, .017 * k, .021 * k), m, .16) if i % 2 == 0 else o.mesh.rock(rubble(), .0135 * k, 60 + i, m, .8)
    tilt = Node('Orbit', t=tuple(C), r=(16, 0, -14)); o.t = np.zeros(3); tilt.add(o); n.add(b, tilt); r.add(n); T0 = 12.
    return r, (Anim('idle', T0, lambda t: {'Swing': {'r': (0, 0, 7 * wave(t, T0 / 4))}, 'Ball': {'Q': turn((0, 1, 0), 360 * t / T0)}, 'Rubble': {'Q': turn((0, 1, 0), -720 * t / T0)}}, 24),)

# ================================================================ staffs
def staff_root(me, tip, *moving):
    """The body turned to the player as the plain ones are; what moves stands in a frame turned the same way."""
    m = Ry(-math.degrees(FACE)); b = new(); put(b, me, m); b.name = 'Body'; r = Node('Staff'); r.add(Node('Body', b), Node('Tip', t=tuple(xf(m, np.array([tip], float))[0]))); r.sockets = getattr(b, 'sockets', [])
    if moving: h = Node('Head', r=(0, -math.degrees(FACE), 0)); h.add(*moving); r.add(h)
    return r
def smooth(p, n=6): p = np.asarray(p, float); return cr(p[:, :3], n), np.interp(np.linspace(0, len(p) - 1, (len(p) - 1) * n + 1), np.arange(len(p)), p[:, 3])

def open_channel():
    """The ash split down its heart and wedged open, the fire standing in the gap."""
    me = new(); wood, dk = ASH(), DARK()
    for s in (1, -1):
        P, R = smooth([(0, .335, s * .0080, .0120), (0, .368, s * .0130, .0132), (0, .400, s * .0235, .0128), (0, .440, s * .0305, .0118), (0, .485, s * .0300, .0112), (0, .525, s * .0250, .0102), (0, .560, s * .0265, .0090), (0, .592, s * .0375, .0068), (0, .612, s * .0480, .0036)], 5); me.tube(wood, P, R, 9)
        q = P[8:-9] - np.c_[np.zeros((len(P) - 17, 2)), s * R[8:-9] * .62]; me.tube(CHAR_(), q, R[8:-9] * .62, 6)       # the inside, burnt
        P2 = P[-4]; ring(me, STEEL(), .0072, .0018, 0, facing(P[-6], P[-5] - P[-6], np.array((1., 0, 0))), 14, 5)
    for i, (y, r_) in enumerate(((.410, .0125), (.440, .0150), (.472, .0160), (.503, .0140), (.530, .0105), (.552, .0070))): coal(me, (.001 * (-1) ** i, y, .001 * (-1) ** i), r_, 200 + i, 1.05)
    lathe(me, dk, [(.0200, .334), (.0242, .338), (.0242, .356), (.0215, .361)], 20); [rivet(me, STEEL(), (math.cos(t) * .0240, .347, math.sin(t) * .0240), (math.cos(t), 0, math.sin(t)), .0032) for t in np.arange(8) * PI / 4]
    for y, z, w in ((.388, .0190, .0150), (.538, .0250, .0125)):                     # iron staples that keep it from closing, or splitting further
        P = cr([(.0, y, -z - w), (.0125, y, -z - w * .6), (.0150, y, -z * .4), (.0150, y, z * .4), (.0125, y, z + w * .6), (.0, y, z + w), (-.0125, y, z + w * .6), (-.0150, y, z * .4), (-.0150, y, -z * .4), (-.0125, y, -z - w * .6), (.0, y, -z - w)], 4); me.tube(dk, P, [.0034] * len(P), 6)
    wrap(me, STRIP(), .238, .288, lambda y: .0202, .0125, .0018, 14, .02); shaft(me, 'A', 'ash', .345); bezel(me, 'A', .312, .0205)
    return staff_root(me, (0, .475, 0)), ()
def CHAR_(): return staffs.CHAR()

def skull(me):
    """A small skull, its face +X."""
    c = np.array((0, .418, 0)); v = Vol((-.044, .366, -.036), (.046, .462, .036), .0012); a = v.blob((-.004, .430, 0), (.0350, .0290, .0275), .006, np.full(v.sh, -.03, np.float32)); a = v.blob((.012, .426, 0), (.0230, .0230, .0235), .010, a); a = v.limb([(.016, .404, 0, .0150), (.020, .390, 0, .0125), (.018, .379, 0, .0110)], .008, a)
    for s in (1, -1): a = v.limb([(.027, .4165, s * .0170, .0056), (.014, .412, s * .0235, .0048), (-.004, .413, s * .0250, .0036)], .004, a); a = v.limb([(.031, .4335, s * .0050, .0046), (.028, .4355, s * .0175, .0046)], .004, a); a = v.limb([(-.002, .402, s * .0190, .0050), (.010, .381, s * .0140, .0050)], .005, a)
    cut_ = np.full(v.sh, -.03, np.float32)
    for s in (1, -1): cut_ = v.blob((.0330, .4235, s * .0115), (.0125, .0078, .0074), .002, cut_)
    cut_ = v.limb([(.0360, .4120, 0, .0026), (.0340, .4050, .0028, .0024)], .001, cut_); cut_ = v.limb([(.0360, .4120, 0, .0026), (.0340, .4050, -.0028, .0024)], .001, cut_); a = -hands.smax(-a, cut_, .0016); v.H = gaussian_filter(a, .5)
    def more(s):
        P = s.P; tz = np.abs(((P[:, 2] / .0052) + .5) % 1 - .5) * .0052; f = (P[:, 0] > .018) * (np.abs(P[:, 2]) < .0140); k = np.clip(1.4 - np.abs(P[:, 1] - .3905) / .0009, 0, 1) * f; g = np.clip(1.3 - tz / .0007, 0, 1) * (np.abs(P[:, 1] - .3905) < .0070) * f; s.lay('#120c08', s.full(np.maximum(k, g)) * .95, .95); s.H -= s.full(np.maximum(k, g)) * .9
        d = np.min([np.linalg.norm((P - (.030, .4235, q * .0115)) / (1.4, 1., 1.), axis=1) for q in (1, -1)], 0); s.lay('#0d0806', s.full(np.clip(1.35 - d / .0082, 0, 1)) * .95, .95); w = np.abs(s.full(np.sin(P[:, 1] * 900 + 3 * np.sin(P[:, 2] * 400)) * .0016 + P[:, 2])); s.lay('#2a1d12', np.clip(1.2 - w / .0007, 0, 1) * s.full((P[:, 1] > .436) * 1.) * .7, .9)
    put(me, carve('finale_skull', v, 3000, '#8d8672', 371, .55, lambda s: staffs.bonework(s, v, more), 1500), np.eye(4))
def grand_finale():
    """A skull, and three last lights thrown up over it on its own finger bones."""
    me = new(); skull(me); bz, br, bn = BLACK(), BRASS(), BONE(); lights = []
    for i, p in enumerate(([(-.018, .362, .002, .0068), (-.031, .400, .001, .0060), (-.036, .444, 0, .0056), (-.026, .492, 0, .0050), (-.010, .536, 0, .0044)], [(-.010, .362, .014, .0068), (-.014, .392, .034, .0060), (-.012, .430, .050, .0056), (-.006, .470, .060, .0050), (.0, .503, .063, .0044)], [(-.010, .362, -.014, .0068), (-.014, .392, -.034, .0060), (-.012, .430, -.050, .0056), (-.006, .470, -.060, .0050), (.0, .503, -.063, .0044)])):
        P, R = smooth(p, 8); u = np.linspace(0, len(p) - 1, len(P)); R = R * (.80 + .55 * np.abs(np.cos(PI * u)) ** 5); me.tube(bn, P, R, 9)                                    # a knuckle at every joint
        d = P[-1] - P[-4]; d /= np.linalg.norm(d); r_ = .0195 if i == 0 else .0165; o = P[-1] + d * (r_ + .003); m = facing(P[-1], d, np.array((1., 0, 0))); lathe(me, br, [(.0046, -.006), (.0074, -.003), (.0066, .001), (.0110, .004), (.0001, .0045)], 12, m); [me.tube(bn, cr([P[-1] + e * .006 + d * .002, o + e * r_ * 1.10 - d * r_ * .3, o + e * r_ * .80 + d * r_ * .85, o + e * r_ * .30 + d * r_ * 1.45], 5), np.interp(np.linspace(0, 1, 16), [0, .6, 1], [.0032, .0026, .0004]), 6) for e in [m[:3, 0] * math.cos(t) + m[:3, 2] * math.sin(t) for t in np.arange(3) * 2 * PI / 3 + .5]]
        orb(me, 'finale', o, r_, '#a884d8', 15 + i, 16)
    for s in (1, -1): me.ellipsoid(glow('finale_eye', '#a884d8', lambda x, y: np.ones_like(x) * .9, .8, 8), .0034, .0034, .0034, 8, 6, T(.0255, .4230, s * .0112))
    lathe(me, bz, [(.0190, .328), (.0240, .332), (.0240, .345), (.0215, .349), (.0235, .358), (.0270, .364), (.0270, .372), (.0200, .376), (.0001, .376)], 24); [ring(me, br, r_, .0020, y, seg=24) for r_, y in ((.0243, .3385), (.0272, .368))]; dags(me, br, .0262, .372, .012, 12, .0016, 1, .003)
    vt = staffs.vertebra(); [put(me, vt, M(T(0, y, 0), Ry(4 * (-1) ** i), S(.98 - .02 * i, 1.12, .98 - .02 * i))) for i, y in enumerate((.118, .160, .202, .244))]; [lathe(me, BRONZE(), [(.0195, y - .004), (.0215, y - .002), (.0215, y + .002), (.0195, y + .004)], 14) for y in (.139, .181, .223)]; shaft(me, 'A', 'ash', .345, .0185); bezel(me, 'A', .300, .0200, .0150)
    return staff_root(me, (0, .505, 0)), ()

def arcane_weave():
    """Light and wire on a loom that never stops: a spindle of crystal turning in its own web."""
    me = new(); y0, y1 = .404, .590; bk, br = BLACK(), BRASS(); lathe(me, bk, [(.0195, .350), (.0245, .355), (.0245, .364), (.0205, .369), (.0205, .380), (.0260, .387), (.0320, .396), (.0325, .404), (.0270, .409), (.0001, .406)], 28); [ring(me, br, r_, .0020, y, seg=28) for r_, y in ((.0247, .3595), (.0328, .400))]
    lathe(me, bk, [(.0001, .584), (.0130, .585), (.0150, .589), (.0140, .594), (.0070, .598), (.0050, .606), (.0066, .612), (.0040, .620), (.0001, .640)], 16); ring(me, br, .0150, .0017, .589, seg=20); lathe(me, br, [(.0052, .604), (.0082, .609), (.0052, .614)], 12)
    rad = lambda u: .0095 + (.0375 - .0095) * math.sin(PI * min(max(u * .93 + .10, 0), 1)) ** .75 if u < .97 else .0125
    def strands(name, n, turns, ph, mats, r_, out_):
        nd = piece(name, (0, 0, 0))
        for k in range(n):
            a = ph + 2 * PI * k / n; N = 44; P = [(math.cos(a + turns * 2 * PI * u) * (rad(u) + out_ * math.cos(2 * PI * u * 6)), y0 + (y1 - y0 - .002) * u, math.sin(a + turns * 2 * PI * u) * (rad(u) + out_ * math.cos(2 * PI * u * 6))) for u in np.linspace(0, 1, N)]; nd.mesh.tube(mats[k % len(mats)], P, [r_[k % len(r_)]] * N, 5)
        return nd
    th = glow('thread', '#b48cf0', lambda x, y: .62 + .38 * np.sin(y * 2 * PI * 2), .9, 32); wa = strands('WeaveA', 6, .55, 0., (br, th), (.0025, .0017), .0020); wb = strands('WeaveB', 6, -.55, .5, (STEEL(), th), (.0025, .0017), -.0020)
    s = piece('Spindle', (0, .496, 0)); points(s.mesh, 'crystal_w', '#b9a4ec', (0, -.004, 0), (0, .060, 0), .0150, 3); points(s.mesh, 'crystal_w', '#b9a4ec', (0, .004, 0), (0, -.062, 0), .0150, 5); lathe(s.mesh, br, [(.0140, -.004), (.0172, -.002), (.0172, .002), (.0140, .004)], 14)
    for k in range(5): t = k * 2 * PI / 5; u = np.array((math.cos(t), 0, math.sin(t))); point(me, bk, u * .0310 + (0, .400, 0), u * .0440 + (0, .432, 0), .0048, 4)       # the loom's pegs
    helix(me, WIRE(), .371, .379, .0218, .0016, 3); shaft(me, 'B', 'crystal', .358); bezel(me, 'B', .318, .0205); T0 = 8.
    return staff_root(me, (0, .496, 0), wa, wb, s), (Anim('idle', T0, lambda t: {'WeaveA': {'Q': turn((0, 1, 0), 120 * t / T0)}, 'WeaveB': {'Q': turn((0, 1, 0), -120 * t / T0)}, 'Spindle': {'Q': turn((0, 1, 0), -360 * t / T0), 't': (0, .004 * wave(t, T0 / 2), 0)}}, 12),)

def twin_cast():
    """One rod that became two: twin horns wound round each other, twin storms circling between them."""
    me = new(); bk, br, wr = BLACK(), BRASS(), WIRE(); c = np.array((0, .545, 0)); gl = lambda: glow('twin', '#7fa6e8', lambda x, y: .75 + .25 * np.sin(y * 9 + 4 * x), 1.1, 16)
    for s in (1, -1):
        P = [(s * math.sin(a) * r_, y, s * math.cos(a) * r_) for a, r_, y in zip(np.linspace(-2 * PI, 0, 13), np.interp(np.linspace(0, 1, 13), [0, .2, .8, 1], [.0105, .0150, .0185, .0300]), np.linspace(.350, .478, 13))]; P = np.vstack([cr(P, 4), cr([P[-1], (0, .496, s * .0500), (0, .522, s * .0635)], 4)[1:]]); u = np.linspace(0, 1, len(P)); me.tube(bk, P, np.interp(u, [0, .5, 1], [.0118, .0108, .0098]), 7)
        me.tube(gl(), P[4:] + np.cross(np.gradient(P, axis=0)[4:] / np.linalg.norm(np.gradient(P, axis=0)[4:], axis=1)[:, None], np.tile((0, 0, 1.), (len(P) - 4, 1))) * .0096, [.0024] * (len(P) - 4), 4)            # the charge running up it
        staffs.bolt(me, 'twin_bolt', 'B', [(.0590, .505), (.0760, .546), (.0600, .572), (.0800, .606), (.0600, .640), (.0660, .690)], .0110, 0, M(Ry(-90 * s))); m = facing(np.array((0, .516, s * .0610)), np.array((0, 1, s * .35)), np.array((1., 0, 0))); lathe(me, br, [(.0100, -.0070), (.0138, -.0040), (.0138, .0040), (.0100, .0070)], 14, m)
        point(me, bk, (0, .500, s * .0530), (0, .478, s * .0900), .0075, 4); point(me, br, (0, .480, s * .0865), (0, .4735, s * .0980), .0030, 4)            # a spur, low on each
    lathe(me, bk, [(.0180, .328), (.0235, .333), (.0235, .344), (.0200, .349), (.0230, .356), (.0262, .361), (.0262, .369), (.0180, .374), (.0001, .374)], 24); [ring(me, br, r_, .0020, y, seg=24) for r_, y in ((.0237, .3385), (.0264, .365))]; dags(me, br, .0225, .334, .013, 10, .0016, -1, .003)
    pair, keys = piece('Pair', c), []
    for s in (1, -1): orb(pair.mesh, f'twin_orb', (0, 0, s * .0305), .0185, '#7fa6e8', 25, 16); ring(pair.mesh, br, .0188, .0016, 0, M(T(0, 0, s * .0305), Rx(35 * s)), 24, 5); ring(pair.mesh, br, .0188, .0016, 0, M(T(0, 0, s * .0305), Rx(90 + 35 * s)), 24, 5)
    g = np.random.default_rng(4)
    for i in range(3):                                        # what jumps between them, never the same twice running
        a = piece(f'Arc{i}'); z = np.linspace(-.0135, .0135, 6); q = np.c_[g.uniform(-.004, .004, 6), g.uniform(-.0085, .0085, 6), z]; q[[0, -1], :2] *= .3; a.mesh.tube(gl(), q, [.0013, .0021, .0017, .0021, .0017, .0012], 4); k = i * 2 + 1; a.mesh.tube(gl(), [q[2], q[2] + (0, .011 * (-1) ** i, .003), q[2] + (.002, .019 * (-1) ** i, .001)], [.0015, .0012, .0003], 4); pair.add(a); keys.append(a.name)
    hoop_ = piece('Hoop', c); R = .0510; ring(hoop_.mesh, bk, R, .0024, 0, Rz(90), 44, 5); [me_.ellipsoid(br, .0042, .0042, .0042, 8, 6, T(0, math.sin(t) * R, math.cos(t) * R)) for me_ in (hoop_.mesh,) for t in np.arange(4) * PI / 2]; T0 = 6.
    shaft(me, 'B', 'iron', .345, .0185); bezel(me, 'B', .300, .0190)
    def idle(t):
        o = {'Pair': {'Q': turn((1, 0, 0), 360 * t / T0 * 2)}, 'Hoop': {'Q': turn((0, 1, 0), -360 * t / T0)}}; i = int(t * 6) % 6
        for k, n in enumerate(keys): v = 1. if i in ((0, 3), (1,), (4,))[k] else .02; o[n] = {'s': (v, v, 1.)}
        return o
    return staff_root(me, tuple(c), pair, hoop_), (Anim('idle', T0, idle, 24),)

def black_cord():
    if 'black_cord' not in _m: _m['black_cord'] = dressed('fine_black_cord', kit._twist('#4a424c', 371, .92, 0, '#0c0a0d'))
    return _m['black_cord']
def hangman():
    """A black rope with light shut between its strands, and the noose at its end drawn tight round what it caught: a ghost of a flame."""
    me = new(); c = black_cord(); light = fx('hangman', '#a8d4f0', 1.5); C = (0, -.098)
    def twist(m_, p, R, turns, sides=6):                      # the rope, and a thread of light in the groove between its two strands
        p = np.asarray(p, float); n = len(p); t = np.gradient(p, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; u = np.cross(t, (0, 0, 1.)); bad = np.linalg.norm(u, axis=1) < .2; u[bad] = np.cross(t[bad], (1., 0, 0)); u /= np.linalg.norm(u, axis=1)[:, None]; v = np.cross(t, u)
        a = np.linspace(0, turns * 2 * PI, n)[:, None]
        for ph in (0, PI): m_.tube(c, p + (u * np.cos(a + ph) + v * np.sin(a + ph)) * R * .46, [R * .66] * n, sides)
        for ph in (PI / 2, -PI / 2): m_.tube(light, p + (u * np.cos(a + ph) + v * np.sin(a + ph)) * R * .74, [R * .20] * n, 4)
    fine = lambda R, z, ph, tl: (lambda a: np.c_[C[0] + R * np.sin(a), C[1] + R * np.cos(a), z + tl * np.sin(a)])(np.linspace(0, 2 * PI, 91) + ph)
    for i, (R, z) in enumerate(((.096, .004), (.076, .018), (.097, .034), (.074, .048))): twist(me, fine(R, z, i, .006 * (-1) ** i), .0125, 9)
    for a in (.5, 2.64, 4.7): d = np.array((math.sin(a), math.cos(a), 0)); m = facing(np.array((*C, .026)) + d * .086, np.cross(d, (0, 0, 1.)), d); [ring(me, DARK(), .034, .0042, y, m, 16, 6) for y in (-.007, .007)]
    r = chain_root(me); T0 = 6.; y0 = -.196
    n = piece('Noose', (0, y0, .030)); h = n.mesh
    twist(h, cr([(0, .006, 0), (.003, -.012, .002), (0, -.030, 0)], 8), .0115, 1.4)
    for i in range(7): ring(h, c, .0200 - .0004 * i, .0072, -.034 - .0125 * i, Rz(5), 20, 7)          # the hangman's knot: seven turns
    for i in range(6): ring(h, light, .0228 - .0004 * i, .0018, -.0402 - .0125 * i, Rz(5), 20, 4)
    lathe(h, c, [(.0001, -.122), (.0180, -.120), (.0180, -.030), (.0001, -.028)], 12)
    a = np.linspace(0, 2 * PI, 81); w = .060 * np.sin(a) * (1 - .30 * np.cos(a)); L = np.c_[w, -.117 - .060 * (1 - np.cos(a)), .006 * np.sin(a)]; twist(h, L, .0110, 8)
    f = piece('Flame', (0, -.182, 0)); q = np.linspace(0, 1, 10); prof = [(max(.0290 * math.sin(PI * min(x * 1.12, 1) ** .62) if x < .89 else .0001, .0001), -.030 + .074 * x) for x in q]; lathe(f.mesh, fx('hangman', '#a8d4f0', 1.5), prof, 14)
    n.add(f); r.add(n)
    def idle(t):
        b = .5 + .5 * wave(t, T0 / 3); return {'Noose': {'r': (3 * wave(t, T0, .2), 9 * wave(t, T0, .1), 6 * wave(t, T0 / 2))}, 'Flame': {'t': (0, .004 * wave(t, T0 / 3, .3), 0), 's': (1 - .10 * b, .94 + .16 * b, 1 - .10 * b)}}
    return r, (Anim('idle', T0, idle, 24),)

PARTS = {f.__name__: f for f in (bastion, aegis_strike, retribution, iron_colossus, swing_weight, chain_gang, meat_hook, wrecking_ball, hangman, open_channel, grand_finale, arcane_weave, twin_cast)}
def job(name):
    r, anims = PARTS[name](); sockets(getattr(r, 'at', r), getattr(r, 'sockets', [])); r.name = name; write(name, r, anims)
if __name__ == '__main__':
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(4) as p: list(p.map(job, sys.argv[1:] or PARTS))
