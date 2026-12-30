"""The eight named pommels (notes/parts.md): each looks like what it does, and the rarer the more so.
  python3 tools/weapon_models/parts/pommels.py [id ...]     writes assets/models/parts/<id>.glb
Origin where it meets the end of the shaft, hanging down -Y, front +Z. They are seen lying about, at the merchant's and in menus
(collar up), so each has to read from the front. Pieces that turn are nodes of their own, moved by `idle`; pieces drawn by a
shader are meshes of their own where they shine or are see-through, so they get no black line."""
from shafts import *
from glb_kit import Anim

@own
def HORN():
    """Horn, scraped and oiled: dark at the root, honey where it is thin, its fibres running down it."""
    s = tile('#5d4630', 121, .38, 0.); g2 = s.n(1, .6, (14, 1), 2); s.tone(.13 * g2 + .10 * s.n(2, 9, (2, 1))); s.lay('#1e140d', cover(s.n(3, 9, (2.4, 1), 4), .42, 1.2) * .8); s.lay('#a8875a', cover(s.n(4, 8, (3, 1), 4), .22, 1.) * .6); s.H += .10 * g2; s.lay('#120c08', s.lines(60, 12, PI / 2, .05, 4) * .8, .8, 0, -.2); return s
@own
def IVORY(): s = tile('#b3a78c', 123, .42, 0.); s.tone(.06 * s.n(1, 8)); s.lay('#5e4b34', cover(s.n(3, 7, oct=5), .28, 1.2) * .6); s.lay('#3a2a1c', s.lines(40, 8, PI / 2, .3, 4) * .7, .8, 0, -.15); return s
@own
def GILT():
    """Gold leaf on bronze, rubbed dull. Nearly plain: marks on it smear into wood grain along thin rods."""
    s = tile('#ae863a', 125, .36, .5); s.tone(.05 * s.n(2, 22) + .03 * s.n(1, .7)); s.lay('#5a3f1c', cover(s.n(3, 12), .22, 1.) * .5, .6, .3); return s
@own
def GREENGLASS():
    s = tile('#1f4a3a', 127, .12, .05); s.lay('#0c2119', cover(s.n(1, 12), .5, 1.6) * .8); s.lay('#4d8f70', cover(s.n(2, 7, oct=4), .2, .8) * .5); s.lay('#bfe0cd', cover(s.n(3, .8, oct=1), .02, .3) * .6); return s
@own
def ENAMEL():
    """Blue enamel in patches, chipped to the bronze."""
    s = tile('#24507e', 129, .22, .05); s.tone(.16 * s.n(1, 6)); s.lay('#5f9cc4', cover(s.n(2, 6, oct=4), .24, .9) * .6); s.lay('#5d4526', cover(s.n(3, 4, oct=5), .10, .25), .6, .4, -.3); return s
@own
def VELVET():
    """Old theatre velvet: wine, bald on its folds, dusty in them."""
    s = tile('#58121d', 131, .92, 0.); s.tone(.10 * s.n(1, 1, (4, 1), 2) + .10 * s.n(2, 9)); s.lay('#260509', cover(s.n(3, 8, (3, 1)), .4, 1.4) * .75); s.lay('#8c3036', cover(s.n(4, 6, (4, 1), 4), .18, .8) * .5); return s
def enamel(name, col, seed):
    def f(): s = tile(col, seed, .25, .05); s.tone(.18 * s.n(1, 5)); s.lay('#3a2a18', cover(s.n(3, 3, oct=5), .10, .3), .6, .4, -.2); return s
    f.__name__ = name; return own(f)
STATUS = [enamel('en_burn', '#b8562a', 141), enamel('en_poison', '#4d8a3c', 142), enamel('en_chill', '#5a9cc0', 143), enamel('en_shock', '#c9a23a', 144)]
R0 = .0185                      # the collar that takes the end of the shaft

def socket(me, mt, fit, y=-.012):
    """The collar, from the shaft down to y."""
    lathe(me, mt, [(R0 * .92, .004), (R0 * 1.02, .003), (R0 * 1.02, -.001), (R0 * .90, -.003), (R0 * .84, y)], 18); ring(me, fit, R0 * .99, .0022, 0, seg=22)
def fxmesh(name, crease=32): m = Mesh(name, 0.); m.crease = math.cos(math.radians(crease)); return m
def fxmat(name, col): return Material('fx_' + name, color=(*col, 1), rough=.3, emissive=tuple(c * .4 for c in col))

# ---------- Uncommon
def overkill(r):
    """Iron. What a kill has to spare goes into the next: a spike driven clean through an iron ball and out the other side."""
    me = new(); r.add(Node('Body', me)); socket(me, DARK(), STEEL()); c = -.038; R = .0290; m = M(T(0, c, 0), Rz(28))
    revolve(me, IRON(), R * -np.cos(np.linspace(0, PI, 17)) + c, lambda y, a: max(R * math.sqrt(max(1 - ((y - c) / R) ** 2, 0)) * (1 + .03 * math.sin(3 * a + 60 * y)), 1e-4), 22)
    lathe(me, STEEL(), [(.0082, -.040), (.0082, 0), (.0082, .030), (.0104, .038), (.0001, .064)], 4, M(m, Rz(-90))); lathe(me, STEEL(), [(.0, -.0485), (.0115, -.0475), (.0145, -.0445), (.0120, -.0405), (.0084, -.0380), (.0084, -.02)], 8, M(m, Rz(-90)))
    for i in range(7):                                 # the iron torn open where it came out
        a = i * 2 * PI / 7; k = 1 + .25 * (i % 3); m2 = M(m, Rx(math.degrees(a)), T(R * .88, .0105, 0), Rz(-52)); fin(me, IRON(), [(-.0066, -.005), (.0066, -.005), (.0054, .006 * k), (.0002, .0150 * k), (-.0050, .005 * k)], .0030, M(m2, Ry(90)), .6)
    for i in range(3): a = .5 + i * .55; me.tube(BLACK(), [xf(m, [(R * 1.004 * math.cos(q) , R * 1.004 * math.sin(q) * math.cos(a), R * 1.004 * math.sin(q) * math.sin(a))])[0] for q in np.linspace(.42, 1.0 + .15 * i, 6)], [.0013, .0012, .0011, .0009, .0006, .0002], 4)
    band(me, STEEL(), R * .62, c + R * .82, .0022, .0020, 18)
def long_stride(r):
    """Horn. Milestones give your legs back: a stag's cloven hoof."""
    me = new(); r.add(Node('Body', me)); socket(me, DARK(), STEEL(), -.010); band(me, DARK(), .0165, -.013, .004, .0026, 18)
    for i in range(22): a = i * 2 * PI / 22; k = 1 + .3 * math.sin(i * 2.4); me.tube(LEATHER(), [(math.cos(a) * .0150, -.013, math.sin(a) * .0150), (math.cos(a) * .0195, -.021, math.sin(a) * .0195), (math.cos(a) * .0205, -.021 - .011 * k, math.sin(a) * .0205)], [.0030, .0026, .0003], 4)
    lathe(me, LEATHER(), [(.0145, -.012), (.0172, -.024), (.0150, -.034)], 16)
    for s in (1, -1):                                  # two toes, long and pointed, a cleft between
        n = 12; t = np.linspace(0, 2 * PI, n, endpoint=False); x = np.cos(t); z = np.sin(t); sh = np.c_[np.where(x * s < 0, x * .45, x), z * 1.12]
        me.loft(HORN(), sh, [(-.020, .0135, .0145, s * .0030, 0), (-.034, .0150, .0170, s * .0050, .002), (-.050, .0162, .0205, s * .0066, .0060), (-.062, .0160, .0225, s * .0072, .0100), (-.0655, .0140, .0200, s * .0070, .0108)][::-1])
        me.ellipsoid(HORN(), .0052, .0085, .0060, 8, 6, M(T(s * .0095, -.036, -.0175), Rx(-28)))          # the dew claws behind
        for y in (-.036, -.044, -.052): q = np.interp(-y, [.034, .05, .062], [.0150, .0162, .0160]); zz = np.interp(-y, [.034, .05, .062], [.0170, .0205, .0225]) * 1.12; oz = np.interp(-y, [.034, .05, .062], [.002, .006, .010]); a = np.linspace(-.15 * PI, .47 * PI, 9); me.tube(HORN(), np.c_[s * (np.cos(a) * q + np.interp(-y, [.034, .05], [.005, .0066])), 0 * a + y, np.sin(a) * zz + oz], [.0007] * 9, 4)
    for mt, (ps, _) in me.groups.items(): ps[:] = list(xf(Ry(62), np.array(ps)))                      # its side to the front

# ---------- Rare
def domino(r):
    """Iron. The dead knock over the living: bone dominoes round an iron drum, caught as one goes down on the next."""
    me = new(); r.add(Node('Body', me)); socket(me, DARK(), STEEL(), -.012); lathe(me, DARK(), [(.0145, -.010), (.0300, -.0125), (.0315, -.0150), (.0300, -.0175), (.0120, -.0185)], 24); lathe(me, DARK(), [(.0105, -.018), (.0095, -.050)], 14)
    lathe(me, DARK(), [(.0100, -.0485), (.0300, -.0500), (.0318, -.0530), (.0300, -.0560), (.0160, -.0590), (.0001, -.0620)], 24); n = 9
    for i in range(n):
        u = i / (n - 1); a = 100 - i * 360 / n; lean = 34 * max(1 - u * 1.25, 0) ** .8; h = .0300; m = M(Ry(a), T(0, -.0498, .0225), Rz(-lean), T(0, h / 2 * (1 - .10 * lean / 34), 0)); bbox(me, IVORY(), (.0150, h * .96, .0060), M(m), .22)
        for s in (1,):
            bbox(me, BLACK(), (.0118, .0012, .0008), M(m, T(0, 0, s * .0030)), .1)
            for (px, py) in [[(0, .5)], [(-.5, .75), (.5, .25)], [(-.5, .8), (0, .5), (.5, .2)], [(-.5, .8), (.5, .8), (-.5, .2), (.5, .2)]][i % 4] + [(p[0], p[1] - 1) for p in [[(-.5, .75), (.5, .25)], [(0, .5)], [(-.5, .8), (.5, .8), (-.5, .2), (.5, .2)], [(-.5, .8), (0, .5), (.5, .2)]][i % 4]]: me.ellipsoid(BLACK(), .0014, .0014, .0007, 7, 4, M(m, T(px * .0076, py * .0118, s * .0031)))
def skyfall(r):
    """Horn. A killing blow from the air shakes the ground: a winged spike of horn coming straight down, the shock already rolling out round its point."""
    me = new(); r.add(Node('Body', me)); socket(me, DARK(), GILT(), -.010); fluted(me, HORN(), [(.0112, -.006), (.0150, -.018), (.0158, -.030), (.0128, -.045), (.0078, -.060), (.0030, -.074), (.0002, -.0815)][::-1], 6, .10, 7., 36, 26)
    band(me, GILT(), .0148, -.0165, .0028, .0024, 20)
    for s in (0, 180):                                 # wings thrown up by the fall, blue under horn
        for i, (out, ln, y, mt) in enumerate(((22, .056, -.034, HORN), (37, .060, -.036, ENAMEL), (52, .057, -.039, HORN), (67, .049, -.041, ENAMEL), (83, .037, -.043, HORN))): fin(me, mt(), feather(ln, .0088), .0034, M(Ry(s), T(.0085, y, .0045 - .0028 * i), Rz(-out)), .4)
    for i, R in enumerate((.0105, .0205, .0310)): ring(me, ENAMEL() if i == 1 else GILT(), R, .0024 - .0004 * i, -.0790 + .0030 * i, seg=40)             # the shock, ring outside ring
    for i in range(4): a = i * PI / 2 + PI / 4; me.tube(GILT(), [(math.cos(a) * .0030, -.0720, math.sin(a) * .0030), (math.cos(a) * .0105, -.0790, math.sin(a) * .0105), (math.cos(a) * .0310, -.0730, math.sin(a) * .0310)], [.0013, .0012, .0011], 5)
def crescendo(r):
    """Horn. Milestones sound your gems' statuses round you: a hunting horn curled on itself, swelling to its bell, a band for each."""
    me = new(); r.add(Node('Body', me)); socket(me, DARK(), GILT(), -.010); n = 44; u = np.linspace(0, 1, n); a = PI * .5 + u * 2 * PI * 1.32; Rr = .0125 + .0085 * u; x = np.cos(a) * Rr; y = -.0335 + np.sin(a) * Rr; z = -.010 + .024 * u; w = .0036 + .0068 * u ** 1.5
    e = np.array([math.cos(a[-1] + PI / 2), math.sin(a[-1] + PI / 2), .35]); e /= np.linalg.norm(e); q = np.c_[x, y, z]; ext = [q[-1] + e * d for d in (.006, .013, .019, .0235)]; path = np.vstack([q, ext]); rad = np.r_[w, .0122, .0150, .0190, .0235]
    me.tube(HORN(), path, rad, 18); t = lambda i: (path[min(i + 1, len(path) - 1)] - path[max(i - 1, 0)]); fr = lambda i: _frame(path[i], t(i))
    for k, i in enumerate((12, 21, 30, 38)): ring(me, GILT(), rad[i] * 1.02, .0014, -.0032, fr(i), 18, 5); ring(me, GILT(), rad[i] * 1.02, .0014, .0032, fr(i), 18, 5); lathe(me, STATUS[k](), [(rad[i] * .98, -.0030), (rad[i] * 1.10, -.0024), (rad[i] * 1.10, .0024), (rad[i] * .98, .0030)], 18, fr(i))
    m = fr(len(path) - 1); ring(me, GILT(), .0238, .0024, 0, m, 26, 6); lathe(me, BLACK(), [(.0001, -.012), (.0110, -.010), (.0175, -.0045), (.0228, .0008)], 20, m); [me.ellipsoid(GILT(), .0022, .0022, .0022, 6, 4, M(m, Ry(k * 45), T(.0238, .0018, 0))) for k in range(8)]
    lathe(me, GILT(), [(.0030, -.004), (.0050, -.003), (.0062, .004), (.0040, .005)], 12, _frame(path[0], -t(0))); me.tube(GILT(), [(0, -.006, 0), (0, -.014, -.004), (path[4])], [.0085, .0070, .0050], 10); me.tube(GILT(), [(0, -.010, 0), (path[34] * .5 + (0, -.006, 0)), tuple(path[34])], [.0050, .0036, .0040], 8)
def _frame(p, d):
    d = np.asarray(d, float) / np.linalg.norm(d); up = np.array([0, 0, 1.]) if abs(d[2]) < .9 else np.array([1., 0, 0]); u = np.cross(up, d); u /= np.linalg.norm(u); m = np.eye(4); m[:3, 0] = u; m[:3, 1] = d; m[:3, 2] = np.cross(u, d); m[:3, 3] = p; return m
def lucky_seven(r):
    """Glass. Every seventh kill pays out: a die of bottle glass that can only roll one number, held by its corners in gold."""
    me = new(); r.add(Node('Body', me)); socket(me, BLACK(), GILT(), -.012); c = .0205; tip = M(T(0, -.046, 0), Rx(math.degrees(math.atan(1 / math.sqrt(2)))), Rz(45)) ; h = c * .92
    g = np.linspace(-1, 1, 7)
    for m in (np.eye(4), Rx(180), Rx(90), Rx(-90), Rz(90), Rz(-90)):                          # a cube, its edges worn round
        f = M(tip, m); q = [[None] * 7 for _ in g]
        for i, x in enumerate(g):
            for j, z in enumerate(g): p = np.array([x, 1., z]); e = np.clip(np.abs(p) - .80, 0, .2) / .2; k = np.linalg.norm(e); p2 = np.sign(p) * (np.minimum(np.abs(p), .80) + .2 * e / max(k, 1)); q[i][j] = xf(f, [p2 * h])[0]
        for i in range(6):
            for j in range(6): uv = lambda a, b: (a / 6 * .2, b / 6 * .2); me.quad(GREENGLASS(), q[i][j], q[i][j + 1], q[i + 1][j + 1], q[i + 1][j], uv(i, j), uv(i, j + 1), uv(i + 1, j + 1), uv(i + 1, j))
        for x, z in ((-.46, -.5), (-.46, 0), (-.46, .5), (0, 0), (.46, -.5), (.46, 0), (.46, .5)): me.ellipsoid(GILT(), .0030, .0014, .0030, 10, 5, M(f, T(x * h, h * 1.0, z * h)))
    for sx in (1, -1):                                 # gold claws on every corner
        for sy in (1, -1):
            for sz in (1, -1): d = np.array([sx, sy, sz]) / math.sqrt(3); p = xf(tip, [d * h * 1.57])[0]; o = xf(tip, [(0, 0, 0)])[0]; mm = _frame(p, p - o); lathe(me, GILT(), [(.0070, -.0052), (.0060, -.0012), (.0034, .0020), (.0001, .0034)], 3 * 4, mm)
    lathe(me, GILT(), [(.0120, -.008), (.0085, -.0125), (.0100, -.0165)], 12)

# ---------- Epic
def curtain_call(r):
    """Glass. Every kill raises the house until the combo ends: a stage in a lamp, wine velvet drawn back from the light behind it."""
    me = new(); r.add(Node('Body', me)); socket(me, BLACK(), GILT(), -.010); top, bot, R = -.016, -.064, .0265
    lathe(me, BLACK(), [(.0140, -.008), (.0240, -.0110), (R + .0010, -.0150), (R + .0010, -.0185), (.010, -.0190)], 28); ring(me, GILT(), R + .0014, .0019, -.0166, seg=30); lathe(me, BLACK(), [(.010, bot + .003), (R - .002, bot + .002), (R + .0012, bot - .001), (R + .0012, bot - .0045), (.0180, bot - .0090), (.0070, bot - .0125), (.0001, bot - .0150)], 28); ring(me, GILT(), R + .0014, .0019, bot - .0028, seg=30); me.ellipsoid(GILT(), .0046, .0050, .0046, 10, 6, T(0, bot - .0165, 0))
    n = 72; rows = 18                                  # the curtains: open at the front, gathered at the waist
    def pt(t, v, off=0.): gap = 1.02 * math.sin(PI * min(max(v * .92 + .04, 0), 1)) ** .55 * (1 if v < .62 else 1 - .72 * ((v - .62) / .38) ** 1.4) + .04; a = PI / 2 + gap + (2 * PI - 2 * gap) * t; g = 1 - .10 * math.exp(-((v - .62) / .14) ** 2); rr = (R - .0022) * g + .0017 * math.cos(30 * PI * t) + off; return (math.cos(a) * rr, top + (bot + .002 - top) * v, math.sin(a) * rr)
    for off, flip in ((0., 0), (-.0016, 1)):
        for i in range(rows):
            for k in range(n):
                t0, t1, v0, v1 = k / n, (k + 1) / n, i / rows, (i + 1) / rows; q = [(pt(t0, v0, off), (t0 * 3, v0 * .5)), (pt(t1, v0, off), (t1 * 3, v0 * .5)), (pt(t1, v1, off), (t1 * 3, v1 * .5)), (pt(t0, v1, off), (t0 * 3, v1 * .5))]; q = q[::-1] if flip else q; me.quad(VELVET(), *[p for p, _ in q], *[p for _, p in q])
    for t in (0, 1): e = [np.array(pt(t, v, .0004)) for v in np.linspace(0, 1, 20)]; me.tube(GILT(), e, [.0011] * 20, 5)                                      # gold braid down each edge
    for s in (0, 1):                                   # tied back
        p = np.array(pt(.10 if s == 0 else .90, .62, .002)); me.tube(GILT(), cr([np.array(pt(abs(s - .0), .60, .0010)), np.array(pt(abs(s - .06), .63, .0024)), np.array(pt(abs(s - .13), .60, .0024)), np.array(pt(abs(s - .20), .55, .0010))], 5), [.0019] * 16, 6); k = np.array(pt(abs(s - .05), .64, .0030)); lathe(me, GILT(), [(.0010, 0), (.0024, -.0030), (.0016, -.0044), (.0030, -.0120), (.0001, -.0124)], 8, T(*k))
    for i in range(7): a = PI / 2 + (i - 3) * .30; x, z = math.cos(a) * (R - .0002), math.sin(a) * (R - .0002); me.tube(GILT(), cr([(math.cos(a - .15) * (R + .0006), top - .0020, math.sin(a - .15) * (R + .0006)), (x * 1.03, top - .0075, z * 1.03), (math.cos(a + .15) * (R + .0006), top - .0020, math.sin(a + .15) * (R + .0006))], 5), [.0012] * 11, 5)      # the pelmet
    fx = fxmesh('Lamp'); r.add(Node('Lamp', fx)); FX = fxmat('curtain_call', (.95, .62, .25)); pr = cr([(.0002, -.0225), (.0070, -.0212), (.0118, -.0150), (.0112, -.0060), (.0066, .0060), (.0028, .0160), (.0002, .0228)], 5)      # a flame as tall as the stage
    for (r0, y0), (r1, y1) in zip(pr, pr[1:]):
        for k in range(24): q = lambda rr, y, k: (math.cos(k * PI / 12) * rr + .0034 * math.sin(y * 190 + .6), (top + bot) / 2 + y, math.sin(k * PI / 12) * rr * .8); v0, v1 = .5 - y0 / .045, .5 - y1 / .045; fx.quad(FX, q(r0, y0, k), q(r1, y1, k), q(r1, y1, k + 1), q(r0, y0, k + 1), (k / 24, v0), (k / 24, v1), ((k + 1) / 24, v1), ((k + 1) / 24, v0))
    for i in range(5): a = PI / 2 + (i - 2) * .36; me.ellipsoid(GILT(), .0024, .0030, .0014, 8, 5, M(T(math.cos(a) * (R - .0030), bot + .0036, math.sin(a) * (R - .0030)), Ry(90 - math.degrees(a))))                          # footlights

# ---------- Legendary
def hand(me, mt, m, k=1., curl=0.):
    """A small open hand on its arm, raised: palm toward -Z of m."""
    me.tube(mt, xf(m, cr([(0, 0, 0), (0, .010 * k, .0012 * k), (0, .0190 * k, 0)], 4)), np.interp(np.linspace(0, 1, 9), [0, .6, 1], [.0036, .0028, .0023]) * k, 8); ring(me, mt, .0034 * k, .0009 * k, .0125 * k, m, 12, 4)
    me.ellipsoid(mt, .0042 * k, .0052 * k, .0020 * k, 10, 6, M(m, T(0, .0235 * k, 0)))
    for x, ln, s in ((-.0032, .0078, -9), (-.0011, .0095, -3), (.0011, .0091, 3), (.0032, .0072, 10)): a = math.radians(s); me.tube(mt, xf(m, cr([(x * k, .0265 * k, 0), ((x + math.sin(a) * ln * .5) * k, (.0268 + ln * .5) * k, -.0006 * k), ((x + math.sin(a) * ln) * k, (.0265 + ln) * k, -(.0024 + curl) * k)], 3)), np.linspace(.00125, .00080, 7) * k, 6)
    me.tube(mt, xf(m, [(-.0030 * k, .0215 * k, 0), (-.0066 * k, .0252 * k, -.0010 * k), (-.0080 * k, .0290 * k, -.0018 * k)]), [.0016 * k, .0013 * k, .0008 * k], 6)
def standing_ovation(r):
    """Glass. Past twenty the whole house is on its feet: golden hands raised in two rings round a star of white opal, crowned with
    rays. The rays and the outer hands turn against each other, the star turns and breathes."""
    me = new(); r.add(Node('Body', me)); socket(me, BLACK(), GILT(), -.010); G = GILT(); cy = -.0475
    lathe(me, G, [(.0145, -.0075), (.0185, -.0095), (.0120, -.0125), (.0060, -.0150), (.0001, -.0165)], 20)
    lathe(me, BLACK(), [(.0001, -.0985), (.0050, -.0965), (.0085, -.0920), (.0190, -.0865), (.0250, -.0790), (.0262, -.0745), (.0225, -.0735), (.0001, -.0760)], 28); ring(me, G, .0252, .0021, -.0745, seg=30); ring(me, G, .0200, .0014, -.0866, seg=26); me.ellipsoid(G, .0048, .0056, .0048, 10, 6, T(0, -.0995, 0))
    for i in range(12): a = i * 30; bbox(me, G, (.0026, .0080, .0014), M(Ry(a), T(0, -.0808, .0232), Rx(38)), .3)
    for i in range(6): hand(me, G, M(Ry(i * 60 + 30), T(0, -.0755, .0170), Rx(9)), .92 + .10 * (i % 2))
    crowd = new(); crowd.name = 'Crowd'; r.add(Node('Crowd', crowd)); 
    for i in range(9): hand(crowd, G, M(Ry(i * 40), T(0, -.0755, .0235), Rx(24 + 4 * (i % 2))), 1.04 + .14 * (i % 3 == 0))
    ring(crowd, G, .0232, .0017, -.0748, seg=28)
    rays = new(); rays.name = 'Rays'; r.add(Node('Rays', rays, t=(0, cy, 0)))                                                                        # a standing halo behind the star
    ring(rays, G, .0290, .0014, 0, Rx(90), 36, 6)
    for i in range(20): a = i * 18; l = (.0190, .0080, .0125, .0080)[i % 4]; rr = .0290; lathe(rays, G, [(.0018, 0), (.0027, l * .25), (.0001, l)], 4, M(Rz(a), T(0, rr, 0)))
    star = fxmesh('Star', 12); r.add(Node('Star', star, t=(0, cy, 0))); FX = fxmat('standing_ovation', (.95, .90, .82)); p = (1 + 5 ** .5) / 2
    v = np.array([[-1, p, 0], [1, p, 0], [-1, -p, 0], [1, -p, 0], [0, -1, p], [0, 1, p], [0, -1, -p], [0, 1, -p], [p, 0, -1], [p, 0, 1], [-p, 0, -1], [-p, 0, 1]], float); v /= np.linalg.norm(v[0]); F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    for i, (a, b, c) in enumerate(F):                  # a star cut from one stone: a low point on every face of a twenty-sided one. UV: x which point, y root to tip
        A, B, C = v[a] * .0130, v[b] * .0130, v[c] * .0130; top_ = (A + B + C) / np.linalg.norm(A + B + C) * (.0262 if i % 2 else .0222)
        for X, Y in ((A, B), (B, C), (C, A)): star.tri(FX, X, Y, top_, (i / 20 + .001, 0), (i / 20 + .049, 0), (i / 20 + .025, 1))
    def idle(t): u = t / 12.; return {'Star': {'r': (0, 360 * u * 2, 0), 't': (0, .0012 * math.sin(2 * PI * u * 3), 0)}, 'Rays': {'r': (0, 0, 360 / 5 * u)}, 'Crowd': {'r': (0, -120 * u, 0), 't': (0, .0011 * abs(math.sin(2 * PI * u * 6)), 0)}}
    return [Anim('idle', 12., idle, 12)]

POMMELS = {f.__name__: f for f in (overkill, long_stride, domino, skyfall, crescendo, lucky_seven, curtain_call, standing_ovation)}
def job(name): r = Node(name); save(name, r, POMMELS[name](r) or ())
if __name__ == '__main__':
    with ProcessPoolExecutor(4) as e: list(e.map(job, sys.argv[1:] or POMMELS))
