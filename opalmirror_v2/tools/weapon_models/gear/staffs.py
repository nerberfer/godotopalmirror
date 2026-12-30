"""The Arcanist's staffs: ash, crystal, bone, storm, each in the three looks of heads.py. The hand is at y = 0 on the shaft,
the head up at +Y; built facing +X, then turned to look at the player's eye (FACE). What glows is painted in grey and named
fine_glow_*, with the staff's own colour on it: the game puts the spell's colour there instead."""
from kit import *
import kit
from kit import _m
from heads import foil, setting, band
import hafts, hands
from hands import Vol, bake, smax, facing, rivet
FACE = -1.6; BUTT = -.85; R = .0200

def put(me, src, m):
    """Another mesh, moved (mirrored if m says so)."""
    m = np.asarray(m, float); fl = np.linalg.det(m[:3, :3]) < 0
    for mt, g in src.groups.items():
        P = xf(m, np.asarray(g[0], float)); U = np.asarray(g[1], float)
        if fl: i = np.arange(len(P)).reshape(-1, 3)[:, ::-1].ravel(); P, U = P[i], U[i]
        q = me._g(mt); q[0].extend(P); q[1].extend(U)
    for n, r, s in getattr(src, 'sockets', []): me.sockets = getattr(me, 'sockets', []) + [(n, r, M(m, s))]
def carve(name, v, tris, base, seed, rough, paint, den=1500):
    t = new(); v.soft = gaussian_filter(v.H, 5.); bake(t, name, v, tris, base, seed, rough, paint, den, False); return t
def worn(s, v, hi=1.6, k=1.): b = s.full((v.at(v.H, s.P) - v.at(v.soft, s.P)) / .001); s.lay(hi, np.clip(b * .45 - .12, 0, 1) * .7 * k); s.lay('#0f0a07', np.clip(-b * .7, 0, 1) * .85, .92); return b
def glow(name, col, f, em=.55, n=80, rough=.35):
    """A thing that gives off light: f(x, y) in 0..1 how bright."""
    def make():
        y, x = np.mgrid[0:1:n * 1j, 0:1:n * 1j]; a = np.clip(f(x, y), .02, 1) * 255; m = Material('fine_glow_' + name, to_img(np.repeat(a[..., None], 3, 2).astype(np.uint8)), color=(*(rgb(col) / 255) ** 2.2, 1), emissive=tuple((rgb(col) / 255) ** 2.2 * em), emissive_tex=True, rough=rough); return m
    if name not in _m: _m[name] = make()
    return _m[name]
def cracks(seed, cell=9, dark=.10, w=5.):
    def f(x, y): n = len(x); s = Srf(n, n, '#808080', seed, 1000, wrap=True); d1, d2, j = s.cells(cell); return dark + .95 * np.clip(1 - (d2 - d1) * w, 0, 1) ** 1.2 + .22 * cover(s.n(3, 12), .3, 1.)
    return f
def clouds(seed): return lambda x, y: .58 + .18 * fbm(len(x), len(x), seed, 14, (1, 2.2), oct=4) + .30 * np.exp(-((y - .32) / .16) ** 2) - .25 * np.clip(y - .70, 0, 1) / .3
@tiled
def COPPER(): s = kit._t('#7d5038', 99, .42, .6).forge(0, 0, .4, .6, 9, 240, '#241510'); s.lay('#2b1a13', cover(s.n(20, 5, oct=5), .45, .9) * .7, .7, .3); s.lay('#46645a', cover(s.n(21, 4, oct=4), .15, .5) * .75, .92, .05, .06); return s
@tiled
def CHAR():
    """Wood burnt to charcoal: cracked across in blocks, a bloom of ash on it."""
    s = kit._t('#1f1a17', 98, .9, 0.); d1, d2, j = s.cells(5.5); q = np.clip((d2 - d1) * 3.2, 0, 1); s.H += .7 * q; s.lay('#070504', (1 - q) * .9, .95); s.tone(.35 * s.n(2, 9) + .10 * s.n(3, .8, (5, 1))); s.lay('#6b655e', cover(s.n(4, 7, oct=5), .16, .9) * q * .55, .95); s.lay(1.7, s.lines(500, 3, PI / 2, .05, 5) * q * .5, .6); return s
def coal(me, c, r, seed, squash=.85, col='#ff7f2c'): me.rock(glow('coal', col, cracks(5, 8, .20, 3.6), 1.5, 96, .9), r, seed, T(*c), squash)
def orb(me, name, c, r, col, seed, seg=14): me.ellipsoid(glow(name, col, clouds(seed), .50), r, r, r, seg, 9, T(*c))

def shaft(me, st, kind, top, r=R):
    """The game's own shafts, longer: down to the butt, the fist at y = 0."""
    t = new(); hafts.haft(t, st, kind, top - BUTT, top, .085, r); put(me, t, T(0, top, 0))
def bezel(me, st, y, r, wide=.0165):
    """The socket for the off-hand gem, on a collar round the shaft."""
    mt, fit = {'A': (DARK, STEEL), 'B': (BLACK, BRASS), 'C': (IRON, IRON)}[st]; band(me, mt(), r, y, wide * .72, .0026, 18); st != 'C' and [ring(me, fit(), r + .0016, .0016, y + s * wide * .72, seg=20) for s in (1, -1)]
    lathe(me, mt(), [(wide * .86, -.004), (wide * .86, .0020), (wide * .70, .0040), (.0001, .0042)], 16, M(T(r + .0018, y, 0), Rz(-90))); setting(me, st, .0098, M(T(r + .0050, y, 0), Rz(-90)))

# ---------------------------------------------------------------- ash: a live coal in what is left of the wood
def ash(me, st):
    c = np.array([0, .478, 0])
    if st == 'C':                                        # the shaft's own top, split and burnt to claws
        v = Vol((-.060, .300, -.060), (.060, .560, .060), .0014); a = v.limb([(0, .300, 0, .0200), (.001, .350, 0, .0205), (0, .400, .001, .0225), (0, .432, 0, .0190)], .004); g = np.random.default_rng(4)
        for k in range(5):
            t = k * 2 * PI / 5 + .35 + g.normal(0, .12); u, w = np.array([math.cos(t), 0, math.sin(t)]), np.array([-math.sin(t), 0, math.cos(t)]); h = g.uniform(.85, 1.15); p = [(.012, .405, 0, .0105), (.030, .432, .002, .0088), (.0405, .462, -.003, .0074), (.0370, .492 * 1, .004, .0060), (.0250, .492 + .024 * h, .001, .0042), (.0120, .492 + .036 * h, -.003, .0016)]; a = v.limb([(*(u * x + w * (z + g.normal(0, .0015)) + (0, y, 0)), r * g.uniform(.9, 1.12)) for x, y, z, r in p], .005, a)
            if k in (0, 2, 3): q = u * .0400 + (0, .455 + .012 * k * .5, 0); a = v.limb([(*q, .0050), (*(q + u * .012 + w * .004 + (0, .010, 0)), .0030), (*(q + u * .016 + w * .010 + (0, .020, 0)), .0008)], .003, a)
        v.H = gaussian_filter(a, .5)
        def paint(s):
            y = s.P[:, 1]; b = s.full(np.clip((y - .335) / .030, 0, 1)) + .30 * s.n(20, 9) ; b = np.clip((b - .35) / .4, 0, 1); s.tone(.10 * s.n(1, 10) + .08 * s.n(2, 1.2)); t = np.arctan2(s.P[:, 2], s.P[:, 0]); gr = s.full(np.abs(np.sin(t * 9 + 40 * y)) ** 6); s.lay('#2a1f17', gr * .6 * (1 - b)); d1, d2, j = s.cells(6.); q = np.clip((d2 - d1) * 3.2, 0, 1); s.lay('#1c1714', b * .97, .95); s.H += .9 * q * b; s.lay('#050403', (1 - q) * b * .95); s.lay('#756e66', cover(s.n(4, 7, oct=4), .20, .9) * q * b * .6, .95); worn(s, v, 1.9, .7)
        put(me, carve('ember_c', v, 3600, '#6a5c4a', 161, .85, paint), np.eye(4)); fire = glow('crack', '#ff6a1e', lambda x, y: .75 + .25 * np.sin(y * 9 + 4 * x), .9, 16)
        for k in range(9): t = 2.4 * k + .3; y = .385 + .0075 * k; q = lambda t, y: (math.cos(t) * .0212, y, math.sin(t) * .0212); me.tube(fire, [q(t, y), q(t + .10, y + .009), q(t - .04, y + .017), q(t + .12, y + .027)], [.0008, .0022, .0018, .0006], 4)
        wrap(me, RAG(), .352, .378, lambda y: .0222, .0130, .0022, 14, .12); helix(me, IRONWIRE(), .356, .374, .0252, .0015, 4); tails(me, CORD(), .354, .0245, .040, .0018, 1.2)
        for q, r, sd in (((.004, .474, .004), .0225, 110), ((-.012, .489, -.008), .0150, 7), ((.010, .494, -.006), .0125, 9)): coal(me, q, r, sd)
        bezel(me, st, .325, .0205); shaft(me, st, 'ash', .345)
    if st == 'A':                                        # an iron cresset, as on a castle wall
        lathe(me, DARK(), [(.0195, .350), (.0232, .354), (.0232, .376), (.0215, .382), (.0215, .404), (.0262, .409), (.0262, .416), (.0200, .421), (.0001, .422)], 18); dags(me, DARK(), .0212, .352, .016, 9, .0016, -1, .004); [stud(me, STEEL(), (math.cos(t) * .0232, .365, math.sin(t) * .0232), .0032) if False else rivet(me, STEEL(), (math.cos(t) * .0230, .365, math.sin(t) * .0230), (math.cos(t), 0, math.sin(t)), .0034) for t in np.arange(6) * PI / 3 + .2]
        rad = lambda y: float(np.interp(y, [.412, .432, .458, .486, .512, .530], [.0230, .0345, .0400, .0400, .0430, .0520]))
        for k in range(7):
            t = k * 2 * PI / 7 + .22; e = lambda r, y, w: [(math.cos(t) * r - math.sin(t) * w, y, math.sin(t) * r + math.cos(t) * w)][0]; ys = [.412, .424, .438, .458, .478, .498, .514, .526]
            g = [[e(rad(y) + (.0022 if abs(w) < .9 else 0), y, w * (.0052 if y < .51 else .0062)) for y in ys] for w in (-1, -.8, .8, 1)]; hands.sheet(me, DARK(), np.array(g), out=(math.cos(t), 0, math.sin(t))); g = [[e(rad(y) - .0006, y, w * .0052) for y in ys] for w in (-1, 1)]; hands.sheet(me, DARK(), np.array(g), out=(-math.cos(t), 0, -math.sin(t))); point(me, DARK(), e(rad(.524), .522, 0), e(.0600, .556, 0), .0058, 4)
        for y in (.440, .492): r = rad(y) + .0018; lathe(me, DARK(), [(r, y - .0050), (r + .0026, y - .0040), (r + .0026, y + .0040), (r, y + .0050), (r - .0030, y + .0040), (r - .0030, y - .0040), (r, y - .0050)], 28); [rivet(me, STEEL(), (math.cos(t) * (r + .0026), y, math.sin(t) * (r + .0026)), (math.cos(t), 0, math.sin(t)), .0030) for t in np.arange(7) * 2 * PI / 7 + .22]
        for q, r, sd in (((.002, .462, .002), .0270, 110), ((-.016, .488, .010), .0190, 7), ((.014, .492, -.012), .0180, 9), ((.006, .508, .010), .0140, 12)): coal(me, q, r, sd)
        [me.rock(CHAR(), .012, 20 + k, T(math.cos(t) * .026, .438 + .016 * (k % 3), math.sin(t) * .026), .8) for k, t in enumerate(np.arange(7) * 2 * PI / 7 + .7)]
        lathe(me, CHAR(), [(.0204, .338), (.0208, .356)], 14); bezel(me, st, .305, .0205); shaft(me, st, 'ash', .345)
    if st == 'B':                                        # a censer: a little gothic lantern of black iron, coals behind its windows
        n = 6; w = .0205; ap = w / 2 / math.tan(PI / n) * 2 * .5; W2 = .0208; H0, H1 = .428, .498; ap = W2 / math.tan(PI / n)
        lathe(me, BLACK(), [(.0195, .345), (.0240, .350), (.0240, .358), (.0205, .364), (.0205, .388), (.0250, .392), (.0250, .398), (.0190, .403), (.0230, .412), (.0400, .421), (.0440, .425), (.0440, .431), (.0380, .434), (.0001, .434)], 24); [ring(me, BRASS(), r, .0019, y, seg=24) for r, y in ((.0240, .354), (.0252, .395), (.0444, .428))]; lathe(me, CARVEDOAK(), [(.0207, .364), (.0212, .366), (.0212, .386), (.0207, .388)], 18)
        fr = shapely.box(-W2, 0, W2, H1 - H0); win = shape([(-.0152, .0065), (.0152, .0065)], [(.0152, .0065), (.0152, .036), (.0095, .0495), (0, .0585)], [(0, .0585), (-.0095, .0495), (-.0152, .036), (-.0152, .0065)]); mull = shapely.box(-.0013, 0, .0013, .036); tr = win.difference(unary_union([mull, LineString([(-.0152, .0310), (-.0076, .0395), (0, .0330), (.0076, .0395), (.0152, .0310)]).buffer(.0012), foil(0, .0470, .0058, 4, 45).boundary.buffer(.0009)])); panel = fr.difference(tr)
        if panel.geom_type != 'Polygon': panel = max(panel.geoms, key=lambda q: q.area)
        def paint(s, X, Y, D): s.forge(.55, .04, .25, .6, 9, 200, '#1d1d22'); d = np.where(shapely.contains_xy(win, X, Y), 9, dist(win.boundary, X, Y)); inlaid(s, np.abs(d - .0030), .0013); arris(s, D, .0010, .7)
        for k in range(n): t = k * 2 * PI / n + PI / n; put_ = M(T(0, H0, 0), Ry(-math.degrees(t)), T(ap, 0, 0), Ry(90)); plate(me, 'censer', panel, lambda x, y, d: np.full(np.shape(x), .0016), paint, put_, base='#4b4d54', seed=165, res=2000, step=.0034, inner=2.6)
        for k in range(n):                               # a buttress on each corner, with its pinnacle
            t = k * 2 * PI / n; q = np.array([math.cos(t), 0, math.sin(t)]) * (W2 / math.sin(PI / n) + .0004); m = M(T(*q), Ry(-math.degrees(t))); bbox(me, BLACK(), (.0066, H1 - H0 + .004, .0060), M(m, T(0, (H0 + H1) / 2, 0)), .2); point(me, BLACK(), q + (0, H1, 0), q * 1.02 + (0, H1 + .0230, 0), .0046, 4); me.ellipsoid(BRASS(), .0024, .0028, .0024, 6, 4, T(*(q * 1.02 + (0, H1 + .0235, 0)))); [me.ellipsoid(BRASS(), .0020, .0020, .0020, 5, 3, T(*(q * 1.10 + (0, y, 0)))) for y in (H0 + .006, H1 - .006)]
        lathe(me, BLACK(), [(.0435, H1 - .003), (.0445, H1 + .001), (.0400, H1 + .005), (.0300, H1 + .016), (.0180, H1 + .036), (.0095, H1 + .052), (.0080, H1 + .056)], 6, M(Ry(0))); lathe(me, BRASS(), [(.0080, H1 + .054), (.0112, H1 + .057), (.0080, H1 + .060), (.0040, H1 + .063), (.0062, H1 + .068), (.0040, H1 + .073), (.0001, H1 + .084)], 12)
        for k in range(n):                               # crockets climbing the ridges
            t = k * 2 * PI / n; [me.ellipsoid(BRASS(), .0026, .0032, .0026, 6, 4, T(math.cos(t) * (r + .0012), H1 + y, math.sin(t) * (r + .0012))) for r, y in ((.0350, .0100), (.0240, .0255), (.0135, .0440))]
        for q, r, sd in (((0, .454, 0), .0320, 110), ((.004, .480, -.004), .0250, 7)): coal(me, q, r, sd)
        bezel(me, st, .312, .0205); shaft(me, st, 'ash', .345)
        c = np.array([0, .466, 0])
    return c

# ---------------------------------------------------------------- crystal: points broken out of the rock
def points(me, name, col, base, tip, r, seed, cut=1.):
    """A quartz point: six sides, never equal, and a slanting roof."""
    g = np.random.default_rng(seed); base, tip = np.array(base, float), np.array(tip, float); d = tip - base; L = np.linalg.norm(d); d /= L; m = facing(base, d, (.3, .1, .9)); a = np.arange(6) * PI / 3 + g.uniform(0, 1); q = r * g.uniform(.80, 1.16, 6); ap = np.array([g.normal(0, r * .22), L, g.normal(0, r * .22)]); mt = quartz(name, col)
    lv = [(0, .86), (L * .35, 1.0), (L * g.uniform(.70, .76), .93)]; P = [[(math.cos(t) * k * w, y - (0 if i < 2 else g.uniform(0, .16) * r * 3), math.sin(t) * k * w) for t, k in zip(a, q)] for i, (y, w) in enumerate(lv)]; P = [xf(m, np.array(x)) for x in P]; top = xf(m, np.array([ap]))[0]; o = xf(m, np.zeros((1, 3)))[0]
    flip = np.dot(np.cross(P[1][1] - P[1][0], P[2][0] - P[1][0]), P[1][0] - o - d * ((P[1][0] - o) @ d)) < 0
    def f(v, u): v, u = (v[::-1], u[::-1]) if flip else (v, u); me.quad(mt, *v, *u) if len(v) == 4 else me.tri(mt, *v, *u)
    for i in range(6):
        k = (i + 1) % 6; u0, u1 = (i % 3) / 3 + .01, (i % 3 + 1) / 3 - .01; vy = [.98, .62, .28]
        for l in (0, 1): f([P[l][i], P[l][k], P[l + 1][k], P[l + 1][i]], [(u0, vy[l]), (u1, vy[l]), (u1, vy[l + 1]), (u0, vy[l + 1])])
        f([P[2][i], P[2][k], top], [(u0, .27), (u1, .27), ((u0 + u1) / 2, .02)])
def quartz(name, col):
    def f(x, y):
        n = len(x); s = Srf(n, n, '#808080', 7, 1000, wrap=True); d1, d2, j = s.cells(26, 1); g = np.random.default_rng(3).uniform(-.10, .16, j.max() + 1)[j]; face = np.array([-.10, .12, 0.])[np.clip((x * 3).astype(int), 0, 2)]
        return .34 + .30 * (1 - y) + face + g + .10 * s.n(1, 10, (2, 1)) + .40 * np.clip(1 - (d2 - d1) * 14, 0, 1) * (y < .8) + .30 * np.clip(1 - np.abs(s.n(4, 9, (1.6, 1), 3)) * 9, 0, 1) - .22 * cover(s.n(5, 9), .35, 1.) * (y > .5) + .22 * np.exp(-np.minimum(x * 3 % 1, 1 - x * 3 % 1) / .05)
    return glow(name, col, f, .34, 96, .10)
@tiled
def GANGUE():
    """The rock the crystals grew on."""
    s = kit._t('#5a554f', 94, .9, 0.); s.tone(.16 * s.n(1, 8) + .08 * s.n(2, 1.4)); d1, d2, j = s.cells(7); s.H += 1.2 * np.clip((d2 - d1) * 2, 0, 1); s.lay('#17130f', np.clip(1 - (d2 - d1) * 5, 0, 1) * .8); s.lay('#a7a9a6', cover(s.n(3, 1.4, oct=2), .08, .4) * .8, .3); return s
def crystal(me, st):
    col = '#8fc4e6'; g = np.random.default_rng(12); y0 = {'C': .405, 'A': .412, 'B': .420}[st]
    def cluster(big, shards):
        points(me, 'crystal', col, (0, y0 - .010, 0), (.003, y0 + big[0], -.002), big[1], 3)
        for i, (t, L, lean, r) in enumerate(shards): o = np.array([math.cos(t), 0, math.sin(t)]); d = o * lean + (0, 1, 0); d /= np.linalg.norm(d); b = np.array([0, y0 - .008, 0]) + o * .012; points(me, 'crystal', col, b, b + d * L, r, 20 + i)
    if st == 'C':                                        # jammed into the split end, bound with rawhide
        cluster((.150, .0175), ((.4, .105, .42, .0125), (1.7, .080, .62, .0110), (2.7, .118, .30, .0115), (3.9, .070, .75, .0105), (4.9, .096, .48, .0120), (5.6, .050, .95, .0085), (1.1, .046, 1.0, .0080)))
        [me.rock(GANGUE(), .0155, 30 + k, T(math.cos(t) * .0160, y0 + .003, math.sin(t) * .0160), .7) for k, t in enumerate(np.arange(6) * PI / 3)]
        for k in range(4): t = k * PI / 2 + .5; u = np.array([math.cos(t), 0, math.sin(t)]); w = np.array([-u[2], 0, u[0]]); me.tube(DRIFT(), cr([u * .012 + (0, .335, 0), u * .0195 + (0, .372, 0), u * .0275 + (0, .402, 0), u * .0315 + w * .003 + (0, .430 + .008 * (k % 2), 0)], 5), np.interp(np.linspace(0, 1, 16), [0, .6, 1], [.0110, .0092, .0042]), 6)
        wrap(me, RAG(), .352, .384, lambda y: .0252 + (y - .352) * .10, .0150, .0024, 14, .14); helix(me, CORD(), .354, .382, [.0285, .0300], .0019, 5); helix(me, CORD(), .392, .402, .0325, .0018, 2); tails(me, CORD(), .356, .0280, .050, .0019, .4); shaft(me, st, 'crystal' if False else 'ash', .350); bezel(me, st, .318, .0205)
    if st == 'A':                                        # a steel cup, its rim cut to claws
        cluster((.172, .0180), ((.4, .118, .34, .0122), (1.5, .092, .50, .0110), (2.6, .126, .28, .0118), (3.7, .086, .55, .0108), (4.7, .110, .40, .0118), (5.7, .066, .72, .0092), (1.0, .056, .80, .0085), (3.1, .056, .85, .0085)))
        fluted(me, DARK(), [(.0195, .356), (.0225, .362), (.0235, .380), (.0320, .396), (.0385, .410), (.0390, .416)], 8, .05, 0, 40, 9); lathe(me, DARK(), [(.0390, .414), (.0410, .417), (.0390, .421), (.0330, .419), (.0001, .414)], 28); ring(me, STEEL(), .0236, .0022, .378, seg=22)
        for k in range(8): t = k * PI / 4 + .2; u = np.array([math.cos(t), 0, math.sin(t)]); me.tube(DARK(), cr([u * .0395 + (0, .414, 0), u * .0440 + (0, .430, 0), u * .0400 + (0, .448, 0), u * .0330 + (0, .458, 0)], 5), np.interp(np.linspace(0, 1, 16), [0, .5, 1], [.0046, .0038, .0008]), 5); rivet(me, STEEL(), u * .0412 + (0, .417, 0), u, .0030)
        [me.rock(GANGUE(), .0130, 30 + k, T(math.cos(t) * .0240, y0 + .004, math.sin(t) * .0240), .6) for k, t in enumerate(np.arange(7) * 2 * PI / 7)]; shaft(me, st, 'crystal', .362); bezel(me, st, .318, .0205)
    if st == 'B':                                        # set like a relic: a crown of lilies, a brass girdle, pinnacles
        cluster((.196, .0205), ((.0, .112, .24, .0112), (1.05, .092, .34, .0104), (2.1, .118, .22, .0112), (3.14, .092, .34, .0104), (4.2, .112, .24, .0112), (5.25, .092, .34, .0104)))
        lathe(me, BLACK(), [(.0195, .352), (.0245, .357), (.0245, .366), (.0205, .371), (.0205, .384), (.0270, .392), (.0375, .404), (.0430, .409), (.0430, .420), (.0390, .424), (.0001, .420)], 32); [ring(me, BRASS() if y != .4145 else WIRE(), r, q, y, seg=32) for r, y, q in ((.0246, .3615, .0020), (.0432, .4095, .0019), (.0432, .4200, .0019))]
        [me.ellipsoid(BRASS(), .0030, .0030, .0030, 6, 4, T(math.cos(t) * .0434, .4147, math.sin(t) * .0434)) for t in np.arange(20) * PI / 10]
        L = unary_union([foil(0, .0270, .0070, 3, 90), shapely.box(-.0030, 0, .0030, .024), Point(0, .0115).buffer(.0052), shapely.box(-.0085, -.002, .0085, .0045)]); pt = lambda s, X, Y, D: (s.forge(.50, .04, .25, .6, 9, 200, '#1d1d22'), inlaid(s, np.abs(D - .0026), .0012), arris(s, D, .0011, .8))
        for k in range(8): t = k * PI / 4 + PI / 8; plate(me, 'lily', L, lambda x, y, d: np.minimum(.0030, .0008 + d * .7), pt, M(Ry(-math.degrees(t)), T(.0418, .421, 0), Rz(-12), Ry(90)), base='#4b4d54', seed=167, res=2000, step=.0032, inner=2.6)
        m = facing(np.array([0, .478, 0]), np.array([.02, 1, -.01])); ring(me, BRASS(), .0205, .0026, 0, m, 24, 6); [me.tube(BRASS(), cr([(math.cos(t) * .0400, .420, math.sin(t) * .0400), (math.cos(t) * .0360, .446, math.sin(t) * .0360), (math.cos(t) * .0215, .477, math.sin(t) * .0215)], 5), [.0022] * 11, 5) for t in np.arange(4) * PI / 2 + .0]
        [me.rock(GANGUE(), .0120, 30 + k, T(math.cos(t) * .0260, y0 + .002, math.sin(t) * .0260), .5) for k, t in enumerate(np.arange(7) * 2 * PI / 7)]; shaft(me, st, 'crystal', .358); bezel(me, st, .318, .0205)
    return np.array([0, .500, 0])

# ---------------------------------------------------------------- bone: a spine, and a jaw closed round a light
def bonework(s, v, extra=None):
    s.tone(.10 * s.n(1, 9) + .05 * s.n(2, 1.)); s.lay('#4a3c2c', cover(s.n(3, 14, oct=5), .42, 1.6) * .75); s.lay('#2a1f16', cover(s.n(5, .7, oct=1), .035, .4) * cover(s.n(6, 10), .3, .8) * .7, .9, 0, -.25); l = s.lines(int(110 * s.hw[0] * s.hw[1] / 65536), 11, PI / 2, .5, 4); s.lay('#2a1d12', l * .5, .85, 0, -.15); worn(s, v, 1.35, .8); extra and extra(s)
def vertebra():
    v = Vol((-.044, -.020, -.040), (.034, .022, .040), .0012); a = v.limb([(0, -.0135, 0, .0225), (0, -.0105, 0, .0232)], .002); a = v.limb([(0, .0105, 0, .0232), (0, .0135, 0, .0225)], .002, a); a = v.limb([(0, -.010, 0, .0200), (0, .010, 0, .0200)], .006, a); a = v.limb([(-.016, .002, 0, .0085), (-.028, -.004, 0, .0060), (-.040, -.012, 0, .0036)], .005, a)
    for s in (1, -1): a = v.limb([(-.010, .003, s * .014, .0075), (-.013, .001, s * .025, .0052), (-.016, -.003, s * .0355, .0040)], .005, a); a = v.limb([(-.016, .004, s * .010, .0050), (-.018, .0150, s * .011, .0034)], .004, a)
    v.H = gaussian_filter(np.maximum(np.minimum(a, .0155 - np.abs(v.G[..., 1])), -.03) if False else a, .5); return carve('vertebra', v, 440, '#7d7768', 171, .62, lambda s: bonework(s, v), 1300)
def jaw(st):
    """Half of a lower jaw standing on its chin, the teeth turned inward; the other half is its mirror."""
    v = Vol((-.022, .350, -.012), (.024, .585, .098), .0014); g = np.random.default_rng(8); p = [(0, .372, .004, .0135), (0, .386, .025, .0120), (0, .410, .0435, .0112), (0, .444, .0545, .0118), (0, .478, .0580, .0132), (0, .508, .0555, .0145), (0, .530, .0500, .0120)]; smooth = lambda p, n=5: np.c_[cr([x[:3] for x in p], n), np.interp(np.linspace(0, len(p) - 1, (len(p) - 1) * n + 1), np.arange(len(p)), [x[3] for x in p])]; a = v.limb(smooth(p), .0008); a = v.limb(smooth([(0, .515, .0600, .0110), (0, .538, .0640, .0085), (0, .560, .0600, .0062), (0, .580, .0470, .0016)]), .0012, a); a = v.limb(smooth([(0, .522, .0480, .0095), (0, .541, .0385, .0060), (0, .549, .0300, .0052), (0, .552, .0270, .0040)]), .0012, a)      # the hinge and the hook behind it
    a = v.limb(smooth([(0, .505, .0660, .0070), (0, .488, .0700, .0050), (0, .478, .0705, .0030)]), .004, a); a = np.minimum(a, .0072 - .10 * np.abs(v.G[..., 1] - .372) * 0 - np.abs(v.G[..., 0])); q = cr([np.array(x[:3]) for x in p], 12); c = np.array([0, .470, 0]); miss = {'C': (2, 6), 'A': (), 'B': ()}[st]; fang = []
    for k in range(8):
        i = int(len(q) * (.09 + .092 * k)); o = q[i]; u = c - o; u[0] = 0; u /= np.linalg.norm(u); big = 1.55 if k == 1 else 1.0 - .02 * k
        if k in miss: a = -v.limb([(*(o + u * .012), .0042), (*(o + u * .004), .0030)], .002, -a); continue
        b = o + u * .0080; e = b + u * .0190 * big + (g.normal(0, .0008), .0060 * (k < 2), 0); r_ = .0040 if k < 2 else .0052; a = v.limb([(*b, r_ * 1.10), (*(b + u * .008 * big), r_), (*(b + u * .012 * big), r_ * .8), (*e, .0010 if k < 5 else .0024)], .0010, a); fang.append((b, e))
    v.H = gaussian_filter(a, .45); T_ = cKDTree(np.vstack([np.linspace(b, e, 8) for b, e in fang])); C = LineString(q[:, 1:])
    def more(s):
        d, _ = T_.query(s.P); out_ = shapely.distance(C, shapely.points(s.P[:, 1], s.P[:, 2])); on = np.clip((.0062 - d) / .0012, 0, 1) * np.clip((out_ - .0125) / .0012, 0, 1); s.lay('#bdb193', s.full(on) * .9, .30); r = np.linalg.norm(s.P - c, axis=1); s.lay('#4b3018', s.full(on * np.clip(1 - np.abs(shapely.distance(C, shapely.points(s.P[:, 1], s.P[:, 2])) - .0135) / .003, 0, 1)) * .85); s.lay('#3a2716', s.full(np.clip(1 - np.abs(out_ - .0118) / .0018, 0, 1) * (d < .0075)) * .8, .9)
        if st == 'B':                                    # cut all along with a running vine and lines, waxed black
            L = shapely.line_locate_point(C, shapely.points(s.P[:, 1], s.P[:, 2])); side = np.abs(s.P[:, 0]) > .0060; e = shapely.distance(C, shapely.points(s.P[:, 1], s.P[:, 2])); sg = np.sign((s.P[:, 1] - .47) * 0 + np.linalg.norm(s.P - c, axis=1) - np.interp(L, shapely.line_locate_point(C, shapely.points(q[:, 1], q[:, 2])), np.linalg.norm(q - c, axis=1))) * e; lv = np.abs(sg - .0042 * np.sin(L * 2 * PI / .020)); ink = np.maximum.reduce([np.clip(1.5 - np.abs(np.abs(sg) - .0072) / .0006, 0, 1), np.clip(1.6 - lv / .0007, 0, 1), np.clip(1.6 - np.hypot((L % .010) - .005, sg + .0036 * np.sin(L * 2 * PI / .020)) / .0009, 0, 1)]) * side * (L > .02) * (L < .165); s.lay('#1d140d', s.full(ink) * .92, .85, 0, -.45)
    return carve('jaw_' + st.lower(), v, 2300, {'C': '#767061', 'A': '#87816f', 'B': '#7e7661'}[st], 173, .55, lambda s: bonework(s, v, more), 1500), fang
def bone(me, st):
    mt, fit = {'A': (DARK, STEEL), 'B': (BLACK, BRASS), 'C': (IRON, IRON)}[st]; vt = vertebra(); shaft(me, st, 'ash', .360, .0185)
    for i, y in enumerate((.118, .160, .202, .244, .286)): put(me, vt, M(T(0, y, 0), Ry(180 * 0 + (6, -5, 3, -7, 4)[i] * (1 if st == 'C' else .3)), S(1.0 - .02 * i, 1.12, 1.0 - .02 * i)))
    for y in (-.160, -.210): put(me, vt, M(T(0, y, 0), Ry(5), S(.98, 1.12, .98)))
    for y in ((.139, .181, .223, .265)): lathe(me, {'C': CORD, 'A': LEATHER, 'B': BRASS}[st](), [(.0195, y - .0040), (.0215, y - .0020), (.0215, y + .0020), (.0195, y + .0040)], 14)
    j, fang = jaw(st); put(me, j, np.eye(4)); put(me, j, S(1, 1, -1))
    if st == 'C':                                        # tied on with gut and wire
        wrap(me, RAG(), .332, .366, lambda y: .0215, .0140, .0024, 14, .14); helix(me, CORD(), .336, .362, .0245, .0019, 5); [me.tube(CORD(), cr([(s * .0165, .350, -.010), (s * .0185, .378, -.004), (0, .396, s * .018), (-s * .0185, .378, .006), (-s * .0165, .350, .010)], 6), [.0019] * 25, 5) for s in (1, -1)]; tails(me, CORD(), .338, .0235, .050, .0019, .8)
    else:
        lathe(me, mt(), [(.0190, .328), (.0240, .332), (.0240, .345), (.0215, .349), (.0225, .362), (.0265, .370), (.0265, .378), (.0225, .381), (.0190, .378)], 24); [ring(me, fit(), r, .0019, y, seg=24) for r, y in ((.0242, .3385), (.0267, .374))]; [rivet(me, fit(), (math.cos(t) * .0240, .3385, math.sin(t) * .0240), (math.cos(t), 0, math.sin(t)), .0028) for t in np.arange(8) * PI / 4 + .39] if st == 'A' else dags(me, BRASS(), .0252, .381, .012, 10, .0016, 1, .003)
        for s in (1, -1):                                # straps over the chin, a cap on the horn
            for y, z, a in ((.408, .0420, 33), (.500, .0535, -14)): m = M(T(0, y, s * z), Rx(s * (90 - a) - (90 if s > 0 else -90) * 1)); lathe(me, mt(), [(.0120, -.0050), (.0152, -.0040), (.0152, .0040), (.0120, .0050)], 14, M(m, S(1, 1, 1))); [ring(me, fit(), .0150, .0012, q, m, 14, 5) for q in (-.0042, .0042)]
            point(me, fit(), (0, .5600, s * .0600), (0, .5930, s * .0360), .0072, 6)
    c = np.array([0, .470, 0])
    if st == 'C': me.rock(glow('marrow', '#a884d8', cracks(9, 12, .30, 3.), .55, 80, .8), .0250, 14, T(*c), .95); [me.tube(IRONWIRE(), cr([(s * .001, .388, s * .004), (s * .016, .440, s * .016), (s * .0255, .470, s * .006), (s * .012, .495, -s * .008), (-s * .004, .499, -s * .004)], 6), [.0015] * 25, 4) for s in (1, -1)]; me.tube(IRONWIRE(), [(math.cos(t) * .0262, .468 + .006 * math.sin(t * 2), math.sin(t) * .0262) for t in np.linspace(0, 2 * PI, 25)], [.0015] * 25, 4)
    else:
        orb(me, 'marrow_b', c, .0245, '#a884d8', 15, 18); ring(me, fit(), .0246, .0020, c[1], seg=28); st == 'B' and [ring(me, BRASS(), .0247, .0016, 0, M(T(*c), Ry(a), Rx(90)), 28, 5) for a in (0, 60, 120)]
        lathe(me, fit(), [(.0060, .378), (.0040, .400), (.0050, .420), (.0110, .436), (.0190, .450), (.0180, .4515), (.0090, .440), (.0001, .438)], 14); st == 'B' and lathe(me, BRASS(), [(.0050, .4935), (.0062, .497), (.0030, .501), (.0042, .506), (.0001, .516)], 10); st == 'A' and [me.tube(STEEL(), cr([(math.cos(t) * .0185, .450, math.sin(t) * .0185), (math.cos(t) * .0262, .468, math.sin(t) * .0262), (math.cos(t) * .0190, .489, math.sin(t) * .0190)], 5), [.0020] * 11, 5) for t in np.arange(3) * 2 * PI / 3 + .5]
    bezel(me, st, .308, .0200, .0150); return c

# ---------------------------------------------------------------- storm: a fork beaten to the shape of lightning
def bolt(me, name, st, pts, w, seg, m):
    """A bar drawn out and bent sharp at every turn, both edges ground."""
    p = np.array(pts, float); n = len(p); d = np.diff(p, axis=0); d /= np.linalg.norm(d, axis=1)[:, None]; nn = np.c_[-d[:, 1], d[:, 0]]; mit = [nn[0]] + [(a + b) / (1 + a @ b) for a, b in zip(nn, nn[1:])] + [nn[-1]]; W_ = [w * (1 - .45 * k / (n - 1)) for k in range(n)]; W_[-1] = .0002; poly = shapely.Polygon(np.vstack([p + np.array(mit) * np.array(W_)[:, None], (p - np.array(mit) * np.array(W_)[:, None])[::-1]])).buffer(0)
    if poly.geom_type != 'Polygon': poly = max(poly.geoms, key=lambda q: q.area)
    if st == 'B': poly = unary_union([poly] + [shapely.Polygon([p[k] - d[k - 1] * .010 + nn[k - 1] * W_[k] * .8, p[k] + d[k - 1] * .024, p[k] - d[k - 1] * .010 - nn[k - 1] * W_[k] * .8]) for k in (1, 3)]).buffer(0)
    if poly.geom_type != 'Polygon': poly = max(poly.geoms, key=lambda q: q.area)
    L = LineString(p)
    def paint(s, X, Y, D):
        s.forge(*{'C': (.42, .28, 1.0, 1.4, 9, 140, '#2b2520'), 'A': (.25, .04, .4, .8, 9, 320), 'B': (.55, .04, .25, .6, 9, 220, '#1d1d22')}[st]); ground(s, D, .0024, '#a9acb2' if st != 'C' else '#857d73', .3 if st == 'C' else .05, 0); st == 'B' and inlaid(s, dist(L, X, Y), .0015); st == 'A' and engraved(s, dist(L, X, Y), .0014, .5)
    plate(me, name, poly, lambda x, y, d: np.minimum(.0046, .0006 + d * .85), paint, m, base={'C': '#5a544c', 'A': '#7f8288', 'B': '#4b4d54'}[st], seed=181, res=1800, step=.0036, inner=2.4, rough=.45)
def storm(me, st):
    c = np.array([0, .512, 0]); mt, fit, wire = {'A': (DARK, STEEL, COPPER), 'B': (BLACK, BRASS, WIRE), 'C': (IRON, IRON, COPPER)}[st]; Z = M(Ry(-90)); shaft(me, st, 'iron', .345, .0185)
    lathe(me, mt(), [(.0180, .332), (.0225, .337), (.0225, .346), (.0195, .350), (.0190, .400), (.0235, .406), (.0290, .414), (.0290, .424), (.0230, .432), (.0150, .438), (.0110, .446), (.0060, .470), (.0050, .484), (.0001, .486)], 8 if st == 'C' else 22)
    helix(me, wire(), .354, .396, .0215, .0024 if st != 'C' else .0028, 10 if st != 'C' else 7, sides=5)
    if st == 'C': helix(me, wire(), .360, .388, .0245, .0024, 3.4, ph=1.); tails(me, wire(), .356, .0240, .036, .0020, 1.0)
    P = {'C': [(.012, .418), (.034, .452), (.029, .478), (.047, .505), (.036, .536), (.050, .572), (.046, .598)], 'A': [(.014, .412), (.047, .444), (.034, .474), (.062, .505), (.043, .544), (.066, .612)], 'B': [(.014, .412), (.048, .444), (.035, .474), (.064, .505), (.044, .546), (.068, .626)]}[st]
    if st == 'C':
        for s in (1, -1): q = np.array([(0, y + (.008 if s < 0 else 0) * (y > .5), s * z) for z, y in P]); q[1:-1, 0] += (.004, -.003, .004, -.002, .003); [me.tube(IRON(), [a - (b - a) * .06, a * .5 + b * .5, b + (b - a) * .04], [r0, (r0 + r1) / 2 * .94, r1], 5) for a, b, r0, r1 in zip(q, q[1:], (.0082, .0074, .0068, .0060, .0050, .0036), (.0076, .0068, .0062, .0052, .0036, .0004))]; helix(me, COPPER(), 0, .018, .0084, .0017, 4, facing(q[1] * .7 + q[2] * .3, q[2] - q[1])); me.tube(COPPER(), cr([(0, .396, s * .021), (.010, .420, s * .030), (.004, .445, s * .040)], 5), [.0022] * 11, 5)
        me.rock(glow('fulgur', '#7fa6e8', cracks(11, 10, .30, 3.2), .60, 80, .8), .0255, 23, T(*c), 1.05); me.tube(COPPER(), cr([(.004, .470, 0), (.024, .490, .008), (.0255, .514, -.006), (.012, .536, -.012), (-.010, .536, .010), (-.0255, .514, .008), (-.022, .490, -.008), (-.004, .470, 0)], 5), [.0018] * 36, 5)
    else:
        for s in (1, -1): bolt(me, 'bolt_' + st.lower(), st, P, .0118, 0, M(Ry(-90 * s)))
        for s in (1, -1): me.tube(wire(), cr([(.006, .394, s * .0205), (.012, .414, s * .0320), (.008, .434, s * .0360), (.0050, .446, s * .0370)], 5), [.0021] * 16, 5); helix(me, wire(), 0, .012, .0098, .0016, 3, facing(np.array([0, .440, s * .0330]), np.array([0, .036, s * .028])))
        orb(me, 'storm', c, .0250, '#7fa6e8', 25, 18); lathe(me, fit(), [(.0050, .478), (.0130, .484), (.0205, .496), (.0195, .4975), (.0100, .488), (.0001, .486)], 16); st == 'B' and [ring(me, BRASS(), .0252, .0017, 0, M(T(*c), q), 28, 5) for q in (np.eye(4), Rx(90))]
        for s in (1, -1): me.tube(fit(), [(0, .512, s * .024), (0, .512, s * .054)], [.0026, .0030], 6)
        [rivet(me, fit(), (math.cos(t) * .0290, .419, math.sin(t) * .0290), (math.cos(t), 0, math.sin(t)), .0032) for t in np.arange(8) * PI / 4]; st == 'B' and ring(me, BRASS(), .0236, .0019, .4065, seg=22)
        ring(me, fit(), .0226, .0019, .3415, seg=22)
    bezel(me, st, .304, .0190); return c
STAFF = {'ash': ash, 'crystal': crystal, 'bone': bone, 'storm': storm}
def staff(kind, st):
    t = new(); c = STAFF[kind](t, st); m = Ry(-math.degrees(FACE)); me = new(); put(me, t, m); me.name = 'Body'; r = Node('Staff'); r.add(Node('Body', me), Node('Tip', t=tuple(xf(m, np.array([c]))[0]))); r.sockets = getattr(me, 'sockets', []); return r
