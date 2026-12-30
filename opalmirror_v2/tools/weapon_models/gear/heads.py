"""The five weapon heads in the three looks, after real arms of the 13th to 15th centuries (Drayton, Dec 30 2026: "less
cartoony/fantasy and more medieval and dungeony", then "more detail on them"): C a peasant's rusted iron (Common), A a
soldier's steel (Uncommon, Rare), B a knight's blackened steel, engraved and inlaid with brass (Epic, Legendary). build.py
exports them. Gems are not baked in: `setting` leaves a socket (Mesh.sockets) that the game fills."""
from kit import *

def setting(me, style, r, m):
    """Where a gem goes: which model of gems.glb, its radius, and its place (+Y outward)."""
    if not hasattr(me, 'sockets'): me.sockets = []
    me.sockets.append((style, r * 1.25, m))
def draw_setting(me, style, kind, r, m):
    """A stone in a bezel, the metal rubbed over its edge; the crude one is held by bent nails."""
    if style == 'C':
        gem(me, kind, r, m)
        for a in (35, 125, 215, 305):
            q = lambda k, y: (math.cos(math.radians(a)) * k * r, y * r, math.sin(math.radians(a)) * k * r); me.tube(IRON(), [q(1.25, -.3), q(1.2, .25), q(.95, .46), q(.74, .5)], [r * .17, r * .17, r * .15, r * .07], 5, m)
    else:
        rim_of(me, STEEL() if style == 'A' else BRASS(), kind, r, m, 1.24, .20); gem(me, kind, r, M(m, T(0, r * .02, 0)))
        sh = cut(kind); L = LineString(np.vstack([sh, sh[:1]])); n = 8 if style == 'A' else 16
        if style == 'B': rim_of(me, BLACK(), kind, r, m, 1.56, .06)
        for i in range(n):                             # notches worked over the stone; beading round the finer one
            p = np.array(L.interpolate(i / n, True).coords[0]) * (1.10 if style == 'A' else 1.40); me.ellipsoid(STEEL() if style == 'A' else BRASS(), r * .12, r * .10, r * .12, 5, 3, M(m, T(p[0] * r, r * (.19 if style == 'A' else .08), p[1] * r)))
def sides(me, style, r, x, y, z):
    for q, s in ((FZ, 1), (BZ, -1)): setting(me, style, r, M(T(x, y, z * s), q))

# ---------------------------------------------------------------- fittings
def band(me, mt, r, y, w=.005, t=.0022, segs=14): lathe(me, mt, [(r - .002, y - w), (r + t * .6, y - w), (r + t, y - w * .5), (r + t, y + w * .5), (r + t * .6, y + w), (r - .002, y + w)], segs)
def strap(me, mt, r, y0, y1, w=.0095, nails=3, tip=True, rm=None):
    """Langets: iron straps down two sides of the shaft, riveted through it, their ends drawn to a leaf."""
    for s in (1, -1):
        z = r + .0010; bbox(me, mt, (w, y1 - y0, .0036), M(T(0, (y0 + y1) / 2, s * z)), .28)
        if tip: me.loft(mt, np.array([(1, -.0017), (1, .0017), (-1, .0017), (-1, -.0017)]), [(0, w * .30, 1), (.005, w * .62, 1), (.010, w * .30, 1), (.018, w * .04, .4)], M(T(0, y0 + .001, s * z), Rx(180)))
        for i in range(nails): y = y0 + .008 + i * (y1 - y0 - .020) / max(nails - 1, 1); stud(me, rm or mt, (0, y, s * (r + .0024)), .0038, 'z', s, .62)
def eye(x, prof): p = np.array(prof); return np.interp(x, p[:, 0], p[:, 1])
def soft(d, w=.005): return np.sqrt(np.clip(1 - (1 - np.clip(d / w, 0, 1)) ** 2, .02, 1))
def off(E, d): return np.array(E.parallel_offset(d, 'left').segmentize(.006).coords)
def cusped(p, q, n, h, side=1):
    """An edge from p to q cut into n hollow scoops meeting in points, as Gothic smiths and masons did."""
    p, q = np.array(p, float), np.array(q, float); d = q - p; nn = np.array([-d[1], d[0]]) / np.linalg.norm(d) * side; t = np.linspace(0, 1, n * 8 + 1); return [tuple(p + d * u + nn * h * abs(math.sin(PI * u * n))) for u in t]
def foil(x, y, r, n, turn=90.): return unary_union([Point(x + r * .92 * math.cos(math.radians(turn + 360 * k / n)), y + r * .92 * math.sin(math.radians(turn + 360 * k / n))).buffer(r) for k in range(n)]).buffer(r * .12)
def mark(x, y, s, k=0):
    """A smith's punch mark."""
    q = [[[(0, -1), (0, 1)], [(-.7, .35), (.7, .35)], [(-.45, -.45), (.45, -.45)]], [[(-.7, -1), (0, 1), (.7, -1)], [(-.4, -.2), (.4, -.2)], [(0, 1), (0, 1.5)]]][k]; return shapely.MultiLineString([[(x + a * s, y + b * s) for a, b in l] for l in q])

# ------------------------------------------------------------------ hatchet
def hatchet(style):
    me = new()
    if style == 'C':                                   # a woodcutter's axe, long out in the wet
        edge = cr([(.158, -.040), (.176, .004), (.183, .050), (.178, .096), (.162, .132)], 12)
        for i, k in ((7, .002), (15, .0055), (16, .003), (24, .0015), (33, .0040), (41, .002)): edge[i, 0] -= k
        pl = shape([(-.034, .099), (-.028, .096), (.0, .098), (.05, .096), (.11, .108), (.162, .132)], edge[::-1], [(.158, -.040), (.120, -.004), (.080, .026), (.036, .040)], [(.036, .040), (.016, .041), (.004, .030), (-.010, .042), (-.028, .045), (-.034, .042)]); E = LineString(edge)
        T_ = [(-.034, .0185), (-.026, .0190), (-.016, .0205), (.006, .0215), (.026, .0165), (.05, .0095), (.15, .0055)]; seam = cr([(.052, .097), (.049, .082), (.054, .068), (.050, .054), (.053, .036)], 6); crack = np.array([(.1660, .0890), (.150, .086), (.141, .089), (.129, .084), (.120, .0855)])
        def paint(s, X, Y, D):
            s.forge(.42, .42, 1.2, 1.7, 9, 120, '#2b2520'); ground(s, dist(E, X, Y), .010, '#8b867e', .5); engraved(s, dist(seam, X, Y), .0013, .5); engraved(s, dist(crack, X, Y), .0010 + .0008 * (X > .15), .7); arris(s, D, .0016, .35); s.lay('#3a2116', np.clip(1 - np.abs(X - .034) / .012, 0, 1) * .4, .95, .05)      # rust creeps out of the eye
        plate(me, 'c_axe', pl, lambda x, y, d: np.minimum(eye(x, T_), dist(E, x, y) * .30 + .0004) * soft(d, .004), paint, base='#5d564d', seed=21, ridges=(.0034,), rough=.72, met=.3)
        for s in (1, -1):                              # lashed under the eye, crossing
            for z in (1, -1): me.tube(CORD(), cr([(-.017 * s, .034, z * .010), (0, .012, z * .0190), (.017 * s, -.012, z * .010)], 5), [.0026] * 11, 5)
        helix(me, CORD(), -.026, -.010, .0186, .0026, 3.2); helix(me, CORD(), .026, .036, .0190, .0026, 2.1); tails(me, CORD(), -.022, .0188, .046, .0021, -.5); stud(me, IRON(), (.004, .054, .0205), .0046, 'z', 1, .5, 6); sides(me, 'C', .0085, .056, .072, .0092)
    if style == 'A':                                   # a bearded fighting axe
        edge = cr([(.168, -.078), (.192, -.034), (.204, .022), (.202, .080), (.184, .140)], 14)
        pl = shape([(-.030, .101), (-.020, .098)], [(-.020, .098), (-.010, .101), (.001, .114), (.012, .101), (.024, .099)], [(.024, .099), (.05, .102), (.12, .116), (.184, .140)], edge[::-1], [(.168, -.078), (.140, -.060)], [(.140, -.060), (.128, -.020), (.098, .022), (.054, .042), (.026, .043)], [(.026, .043), (.012, .041), (.001, .026), (-.010, .041), (-.020, .044)], [(-.020, .044), (-.030, .041)]); E = LineString(edge)
        T_ = [(-.030, .0180), (-.024, .0185), (-.016, .0205), (.004, .0212), (.022, .0155), (.034, .0100), (.05, .0078), (.15, .0046)]
        def paint(s, X, Y, D):
            e = dist(E, X, Y); s.forge(.45, .10, .7, 1.2, 9, 300); ground(s, e, .016, '#bcbfc5', .10)
            for x in (.036, .041, .046): engraved(s, np.abs(X - x - .0012 * np.sin((Y - .07) * 60)), .0016, .55)          # filed across the neck
            q = [p for p, t in along(LineString(edge), .0066, .05, .95, .0215)]; punched(s, X, Y, q, .0011, .4); engraved(s, np.where(e > .018, np.abs(e - .0245), 1), .0010, .3)
            for a, b in ((.082, .078), (.103, .078)): s.H -= .30 * np.clip(1.3 - np.maximum(np.abs(X - a), np.abs(Y - b)) / .0062, 0, .3) / .3; s.lay(.7, (np.maximum(np.abs(X - a), np.abs(Y - b)) < .0062) * .8, .8); engraved(s, dist(mark(a, b, .0042, int(a > .09)), X, Y), .0013, .5)
            arris(s, D)
        plate(me, 'a_axe', pl, lambda x, y, d: np.minimum(eye(x, T_), dist(E, x, y) * .26 + .0002) * soft(d, .004), paint, base='#7e8187', seed=2, ridges=(.0034,), pts=[off(E, .016)])
        strap(me, DARK(), .0172, -.096, .040, .0100, 4, True, STEEL()); band(me, DARK(), .0172, -.014, .006, .0032); band(me, DARK(), .0172, -.074, .005, .0040); sides(me, 'A', .0092, .001, .072, .0205)
    if style == 'B':                                   # a knight's axe: hammer behind, spike above, a pierced blade
        edge = cr([(.150, -.066), (.180, -.032), (.200, .016), (.204, .058), (.196, .104), (.168, .166)], 14); c = np.array([.120, .053])
        pl = shape([(-.022, .084), (.02, .083), (.052, .081)], cusped((.052, .081), (.128, .106), 3, .0072, -1), [(.128, .106), (.146, .130), (.168, .166)], edge[::-1], [(.150, -.066), (.138, -.028), (.126, .000)], cusped((.126, .000), (.052, .026), 3, .0072, -1), [(.052, .026), (.02, .026), (-.022, .026)]); E = LineString(edge)
        pl = pl.difference(foil(*c, .0062, 4, 45)).difference(foil(.150, .101, .0036, 3, -90)).difference(foil(.147, .004, .0036, 3, 90)); T_ = [(-.022, .0160), (.0, .0180), (.024, .0135), (.05, .0070), (.15, .0046)]; vv = [vine(cr([(.050, .054 + k * .012), (.080, .054 + k * .017), (.110, .054 + k * .030), (.138, .054 + k * .034)], 8), .013, .022) for k in (1, -1)]; lz = along(LineString(edge), .0088, .05, .95, .0215)
        def paint(s, X, Y, D):
            e = dist(E, X, Y); s.forge(.62, .04, .35, .8, 9, 220, '#1d1d22'); ground(s, e, .013, '#c3c6cc', .05); inlaid(s, np.abs(e - .0166), .0014); inlaid(s, np.abs(e - .0264), .0014)
            z = np.minimum.reduce([np.abs((X - p[0]) * t[0] + (Y - p[1]) * t[1]) / 1.0 + np.abs(-(X - p[0]) * t[1] + (Y - p[1]) * t[0]) / 1.0 for p, t in lz]); engraved(s, np.abs(z - .0036), .0010, .4); s.lay('#94763d', (z < .0017) * .9, .35, .6, .1)      # lozenges between the lines
            r = np.hypot(X - c[0], Y - c[1]); inlaid(s, np.abs(r - .0172), .0016); engraved(s, np.abs(r - .0194), .0008); 
            for v in vv: engraved(s, np.where((e > .028) & (r > .020), dist(v, X, Y), 1), .0012, .4)
            arris(s, D, .0014, .7)
        plate(me, 'b_axe', pl, lambda x, y, d: np.minimum(eye(x, T_), dist(E, x, y) * .27 + .0002) * soft(d, .004), paint, base='#4b4d54', seed=11, rough=.42, met=.5, ridges=(.0034,), pts=[off(E, .013)], step=.0021, inner=3.4)
        bbox(me, BLACK(), (.037, .060, .038), T(-.002, .055, 0), .16)
        for y in (.0275, .0825): bbox(me, BRASS(), (.041, .0040, .042), T(-.002, y, 0), .3)
        X90 = lambda x: M(T(x, .055, 0), Rz(90)); fluted(me, BLACK(), [(.0165, 0), (.0115, .008), (.0110, .016), (.0150, .024)], 8, .07, 0, 24, 5, X90(-.018)); bbox(me, BRASS(), (.0036, .036, .036), T(-.0425, .055, 0), .2); bbox(me, STEEL(), (.020, .040, .038), T(-.054, .055, 0), .16)
        for a in (-1, 1):
            for b in (-1, 1): point(me, STEEL(), (-.063, .055 + a * .0092, b * .0088), (-.0715, .055 + a * .0092, b * .0088), .0118, 4)
        fluted(me, BLACK(), [(.0195, -.036), (.0195, .024)], 8, .06, 7, 32, 16); [band(me, BRASS(), .0200, y, .0028, .0026, 16) for y in (-.037, .023)]; ring(me, WIRE(), .0206, .0018, -.031); ring(me, WIRE(), .0206, .0018, .0175)
        lathe(me, BLACK(), [(.0185, .084), (.0205, .089), (.0180, .096), (.0190, .104), (.0110, .112), (.0135, .117), (.0100, .122)], 8); ring(me, WIRE(), .0128, .0016, .1175, seg=14); point(me, STEEL(), (0, .118, 0), (0, .200, 0), .0098, 4, .18, 1.08)
        strap(me, BLACK(), .0172, -.140, -.034, .0108, 4, True, BRASS()); sides(me, 'B', .0088, 0, .055, .0184)
    return me

# ------------------------------------------------------------------ sickle (its real size)
def sickle(style):
    me = new(); C = [(-.003, .012), (-.018, .040), (-.021, .075), (-.004, .113), (.030, .152), (.080, .191), (.132, .211)]
    wl, wr = {'C': ([.006, .009, .011, .012, .010, .007, .001], [.007, .012, .015, .016, .014, .009, .0005]), 'A': ([.008, .011, .013, .013, .011, .007, .0005], [.009, .014, .018, .020, .017, .010, .0]), 'B': ([.009, .013, .014, .014, .012, .008, .0005], [.010, .017, .020, .022, .018, .010, .0])}[style]
    L, R, c = ribbon(C, wl, wr); tn = np.gradient(c, axis=0); tn /= np.linalg.norm(tn, axis=1)[:, None]; nl = np.c_[-tn[:, 1], tn[:, 0]]
    if style == 'C':
        for i, k in ((22, .002), (33, .0045), (34, .002), (48, .003), (57, .002), (66, .0015)): R[i] += nl[i] * k
    if style == 'B':
        for a in range(3):                             # the back cut into cusps by the haft
            for i in range(10): L[16 + a * 10 + i] -= nl[16 + a * 10 + i] * .0034 * abs(math.sin(PI * i / 10))
    pl = Polygon(np.vstack([L, R[::-1]])).buffer(0); pl = pl if pl.geom_type == 'Polygon' else max(pl.geoms, key=lambda g: g.area); E = LineString(R[12:]); SP = LineString(L)
    base, seed, gw = {'C': ('#5d564d', 24, .008), 'A': ('#7e8187', 4, .0115), 'B': ('#4b4d54', 13, .011)}[style]
    def h(x, y, d):                                    # a stout back, ground hollow to the edge
        e = dist(E, x, y); s = dist(SP, x, y); return np.minimum(np.where(s < .0052, .0066, .0040), e * .28 + .0002) * soft(d, .003)
    def paint(s, X, Y, D):
        e = dist(E, X, Y); b = dist(SP, X, Y)
        if style == 'C': s.forge(.40, .45, 1.2, 1.5, 8, 120, '#2b2520', 1.2)
        if style == 'A': s.forge(.45, .10, .7, 1.1, 8, 300, ang=1.2)
        if style == 'B': s.forge(.62, .04, .35, .8, 8, 220, '#1d1d22', 1.2)
        engraved(s, np.abs(b - .0060), .0014, .45); ground(s, e, gw, {'C': '#8b867e', 'A': '#bcbfc5', 'B': '#c3c6cc'}[style], {'C': .5, 'A': .1, 'B': .05}[style], 1.0)
        t = [(p, p + np.array([-g[1], g[0]]) * .0050 + g * .0026) for p, g in along(E, .0026, .06, .93)]; engraved(s, dist(shapely.multilinestrings(t), X, Y), .0008, .28 if style != 'C' else .16)      # toothed along the edge with a chisel, as reaping hooks are
        if style == 'A': engraved(s, dist(mark(-.0105, .098, .0042, 1), X, Y), .0013, .5); q = [p for p, g in along(LineString(c[30:-18]), .0070)]; punched(s, X, Y, q, .0011, .4)
        if style == 'B': inlaid(s, np.where((Y > .050) & (X < .10), np.abs(b - .0030), 1), .0015); engraved(s, np.where(e > gw + .0015, dist(vine(LineString(c[46:-16] + nl[46:-16] * -.0005), .010, .017), X, Y), 1), .0011, .4)
        arris(s, D, .0014, .35 if style == 'C' else .65)
    plate(me, style.lower() + '_sick', pl, h, paint, base=base, seed=seed, step=.0028 if style != 'B' else .0020, inner=2.2 if style != 'B' else 3.4, rough={'C': .72, 'A': .5, 'B': .42}[style], met={'C': .3}.get(style, .5))
    if style == 'C': lathe(me, IRON(), [(.0125, -.014), (.0148, -.012), (.0148, .010), (.0115, .013), (.008, .028), (.0001, .030)], 12); helix(me, CORD(), -.011, .007, .0158, .0023, 3.8); tails(me, CORD(), -.008, .0156, .040, .0019, .7); stud(me, IRON(), (-.004, .022, .0072), .0030, 'z', 1, .6, 6)
    if style == 'A':
        lathe(me, DARK(), [(.0130, -.016), (.0152, -.013), (.0146, -.004), (.0162, -.001), (.0146, .002), (.0146, .008), (.0170, .012), (.0152, .018), (.0100, .032), (.0001, .036)], 14); ring(me, IRONWIRE(), .0150, .0016, -.009); ring(me, IRONWIRE(), .0150, .0016, .005)
        for s in (1, -1): stud(me, STEEL(), (-.010, .032, .0060 * s), .0034, 'z', s, .6)
    if style == 'B':
        fluted(me, BLACK(), [(.0140, -.026), (.0150, -.010), (.0145, .008)], 8, .07, 8, 32, 10); lathe(me, BLACK(), [(.0145, .008), (.0180, .014), (.0165, .020), (.0110, .032), (.0001, .040)], 8); [band(me, BRASS(), .0148, y, .0026, .0026, 16) for y in (-.026, .008)]; ring(me, WIRE(), .0166, .0016, .0185)
        for s in (1, -1): stud(me, BRASS(), (-.011, .036, .0060 * s), .0034, 'z', s, .6)
    sides(me, style, .0074, -.0165, .060, .0050); return me

# ------------------------------------------------------------------ war pick
def beak(me, mt, pts, rad, n=8):
    """A four-sided spike along a curve, one arris up."""
    p = cr([(x, y, 0) for x, y in pts], n); me.tube(mt, p, np.interp(np.linspace(0, 1, len(p)), np.linspace(0, 1, len(rad)), rad), 4)
def pick(style):
    me = new(); X90 = lambda x, y=.077: M(T(x, y, 0), Rz(90))
    if style == 'C':                                   # a quarryman's pick, cut down
        beak(me, IRON(), [(.0, .076), (.06, .088), (.13, .092), (.19, .084), (.234, .066)], [.0190, .0165, .0125, .0080, .0012]); bbox(me, IRON(), (.046, .050, .046), T(0, .074, 0), .2); bbox(me, IRON(), (.012, .040, .040), T(.026, .078, 0), .25)
        bbox(me, IRON(), (.054, .030, .030), T(-.045, .074, 0), .16); lathe(me, IRON(), [(.0150, 0), (.0205, .006), (.0215, .012), (.0185, .017), (.0001, .0185)], 9, X90(-.070, .074))        # the poll mushroomed by years of blows
        point(me, IRON(), (.004, .105, 0), (.007, .176, 0), .0055, 4); helix(me, CORD(), .018, .046, .0192, .0028, 5); tails(me, CORD(), .024, .0195, .05, .0021, -.6)
        for s in (1, -1):
            for z in (1, -1): me.tube(CORD(), cr([(-.018 * s, .040, z * .012), (0, .016, z * .0200), (.016 * s, -.010, z * .011)], 5), [.0025] * 11, 5)
        helix(me, CORD(), -.022, -.008, .0184, .0025, 2.8); stud(me, IRON(), (-.046, .074, .0152), .0045, 'z', 1, .5, 6); sides(me, 'C', .0088, 0, .075, .0232)
    if style == 'A':                                   # a horseman's pick
        beak(me, STEEL(), [(.018, .082), (.06, .089), (.13, .093), (.19, .085), (.236, .066)], [.0165, .0150, .0115, .0072, .0004]); bbox(me, DARK(), (.037, .052, .038), T(0, .076, 0), .18); bbox(me, DARK(), (.007, .040, .040), M(T(.022, .082, 0), Rz(8)), .24); bbox(me, STEEL(), (.005, .034, .034), M(T(.030, .0835, 0), Rz(8)), .24)
        lathe(me, DARK(), [(.0150, 0), (.0105, .006), (.0095, .014), (.0125, .018), (.0095, .022), (.0130, .032)], 8, X90(-.016)); ring(me, IRONWIRE(), .0100, .0018, 0, X90(-.027)); bbox(me, STEEL(), (.026, .037, .037), T(-.061, .077, 0), .16); bbox(me, DARK(), (.0040, .040, .040), T(-.0495, .077, 0), .2)
        for z in (-1, 1):
            for y in (-1, 1): point(me, STEEL(), (-.072, .077 + y * .0088, z * .0088), (-.086, .077 + y * .0088, z * .0088), .0115, 4)
        for s in (1, -1): bbox(me, DARK(), (.018, .012, .005), T(0, .044, s * .0185), .25)
        lathe(me, DARK(), [(.0185, -.016), (.0208, -.012), (.0192, -.006), (.0192, .004), (.0212, .008), (.0192, .012), (.0182, .052)], 8); lathe(me, DARK(), [(.0180, .100), (.0195, .106), (.0170, .112), (.0105, .116), (.0125, .120), (.0095, .124)], 8); point(me, STEEL(), (0, .120, 0), (0, .186, 0), .0088, 4, .15, 1.06)
        strap(me, DARK(), .0172, -.112, -.010, .0100, 3, True, STEEL()); band(me, DARK(), .0172, -.062, .005, .0042); sides(me, 'A', .0092, 0, .077, .0190)
    if style == 'B':                                   # the same arm made for a lord
        beak(me, BLACK(), [(.018, .082), (.05, .088), (.12, .094), (.186, .086), (.236, .064)], [.0172, .0165, .0125, .0078, .0004]); beak(me, STEEL(), [(.166, .0905), (.190, .0850), (.214, .0755), (.2375, .0635)], [.0099, .0080, .0050, .0004], 5); bbox(me, BLACK(), (.040, .052, .040), T(0, .076, 0), .22)
        for y in (.0495, .1025): bbox(me, BRASS(), (.0445, .0040, .0445), T(0, y, 0), .3)
        q = M(T(.030, .0835, 0), Rz(-82)); fluted(me, BLACK(), [(.0215, -.010), (.0190, .002), (.0178, .012)], 4, .10, 0, 24, 5, M(q, Ry(45))); dags(me, BRASS(), .0168, .010, .013, 8, .0020, 1, .004) if False else None
        for x, r in ((.0235, .0195), (.0420, .0172)): bbox(me, BRASS(), (.0034, r * 1.72, r * 1.72), M(T(x, .0845 if x < .03 else .0868, 0), Rz(9)), .2)
        fluted(me, BLACK(), [(.0170, 0), (.0115, .008), (.0105, .016), (.0150, .026)], 8, .08, 0, 32, 5, X90(-.018)); ring(me, WIRE(), .0118, .0018, 0, X90(-.032)); bbox(me, BRASS(), (.004, .038, .038), T(-.046, .077, 0), .2); bbox(me, STEEL(), (.024, .041, .041), T(-.060, .077, 0), .22)
        for y, z in ((-1, -1), (-1, 1), (1, -1), (1, 1), (0, 0)): point(me, STEEL(), (-.0705, .077 + y * .0112, z * .0112), (-.086 if y else -.090, .077 + y * .0112, z * .0112), .0088, 4)
        fluted(me, BLACK(), [(.0195, -.040), (.0195, .024)], 8, .06, 7, 32, 16); lathe(me, BLACK(), [(.0190, .024), (.0215, .034), (.0195, .048)], 8); [band(me, BRASS(), .0200, y, .0028, .0026, 16) for y in (-.041, .024)]; ring(me, WIRE(), .0206, .0018, -.035); ring(me, WIRE(), .0206, .0018, .018)
        lathe(me, BLACK(), [(.0185, .104), (.0205, .109), (.0165, .114), (.0110, .118), (.0135, .123), (.0100, .127)], 8); ring(me, WIRE(), .0128, .0016, .1235, seg=14); point(me, STEEL(), (0, .124, 0), (0, .190, 0), .0094, 4, .18, 1.08)
        strap(me, BLACK(), .0172, -.140, -.038, .0108, 4, True, BRASS()); sides(me, 'B', .0092, 0, .076, .0198)
    return me

# ------------------------------------------------------------------ mace
def mace(style):
    me = new()
    if style == 'C':                                   # a knotty cudgel, banded and driven full of nails
        rg = np.random.default_rng(8); prof = np.array([(-.012, .0185), (.03, .0195), (.08, .0225), (.13, .0290), (.17, .0345), (.21, .0385), (.25, .0410), (.29, .0415), (.32, .0400), (.345, .0350), (.358, .0250), (.362, .0001)]); knots = [(.105, 1.0, .007), (.190, 3.6, .006), (.268, 5.2, .007), (.140, 4.6, .005), (.060, 2.6, .004)]
        def rad(y, a): return np.interp(y, *prof.T) * (1 + .035 * math.sin(3 * a + y * 14) + .03 * math.sin(2 * a - y * 23)) + sum(k * math.exp(-((y - ky) / .016) ** 2 - (((a - ka + PI) % (2 * PI) - PI) / .45) ** 2) for ky, ka, k in knots)
        revolve(me, DRIFT(), np.unique(np.r_[np.linspace(-.012, .32, 24), .335, .345, .353, .358, .362]), rad, 16)
        for y, q in ((.158, .0365), (.330, .0430)):
            lathe(me, IRON(), [(q - .006, y - .011), (q + .0014, y - .010), (q + .0024, y + .009), (q - .006, y + .011)], 16)
            for k in range(6): a = k * PI / 3 + .3; stud(me, IRON(), (math.cos(a) * (q + .0016), y, math.sin(a) * (q + .0016)), .0042, 'x', 1, .6, 6) if False else me.ellipsoid(IRON(), .0040, .0040, .0040, 6, 4, T(math.cos(a) * (q + .0014), y, math.sin(a) * (q + .0014)))
        for k in range(4):                             # iron straps joining the bands
            a = k * PI / 2 + PI / 4; me.tube(IRON(), [(math.cos(a) * (rad(y, a) + .0008), y, math.sin(a) * (rad(y, a) + .0008)) for y in np.linspace(.160, .328, 8)], [.0034] * 8, 4)
        for row, y in enumerate((.184, .212, .240, .268, .298)):                   # each driven through from the far side
            for k in range(6):
                a = 2 * PI * (k + .5 * (row % 2)) / 6 + rg.normal(0, .13); d = np.array([math.cos(a), rg.normal(.05, .16), math.sin(a)]); q = rad(y, a); p = np.array([math.cos(a) * q, y + rg.normal(0, .003), math.sin(a) * q])
                if abs(math.cos(a)) < .35 and abs(y - .212) < .016: continue
                point(me, IRON(), p - d * .004, p + d * rg.uniform(.013, .022), .0036, 4)
        point(me, IRON(), (0, .355, 0), (.002, .388, 0), .0050, 4); helix(me, CORD(), .034, .062, [.0205, .0222], .0026, 5.4); tails(me, CORD(), .040, .0212, .05, .0021, -.5); sides(me, 'C', .0088, 0, .212, .0385)
    else:                                              # flanges on an iron tube
        n, S_ = (7, 'a') if style == 'A' else (8, 'b'); mt = DARK() if style == 'A' else BLACK()
        if style == 'A':
            lathe(me, mt, [(.0195, -.020), (.0218, -.016), (.0200, -.008), (.0188, .0), (.0185, .040), (.0212, .046), (.0212, .052), (.0185, .058), (.0185, .136), (.0232, .146), (.0238, .152), (.0205, .160), (.0180, .170), (.0180, .345), (.0222, .351), (.0222, .356), (.0150, .363), (.0110, .368), (.0130, .374), (.0085, .384), (.0001, .389)], 16); [ring(me, IRONWIRE(), R, .0020, y) for y, R in ((.041, .0196), (.057, .0196), (.140, .0212), (.3455, .0196))]
            F = shape([(.010, .172), (.024, .180)], cusped((.024, .180), (.050, .222), 2, .0050, 1), [(.050, .222), (.0685, .252)], [(.0685, .252), (.050, .286)], cusped((.050, .286), (.026, .328), 2, .0050, 1), [(.026, .328), (.010, .336)]).difference(Point(.0375, .252).buffer(.0056))
        else:
            fluted(me, mt, [(.0195, -.020), (.0190, .068)], 8, .06, 7, 32, 20); lathe(me, mt, [(.0185, .068), (.0190, .090), (.0190, .128), (.0205, .138), (.0250, .147), (.0250, .152), (.0205, .160), (.0180, .170), (.0180, .335), (.0232, .343), (.0232, .348), (.0150, .354), (.0110, .359), (.0145, .368), (.0110, .378), (.0040, .387), (.0001, .390)], 8)
            [band(me, BRASS(), R, y, .0028, .0026, 16) for y, R in ((-.021, .0200), (.070, .0195), (.1495, .0238), (.3455, .0222))]; [ring(me, WIRE(), R, .0019, y) for y, R in ((-.014, .0205), (.076, .0200), (.142, .0225), (.1575, .0225), (.3385, .0212))]
            F = shape([(.010, .170), (.024, .174)], cusped((.024, .174), (.050, .220), 2, .0070, 1), cusped((.050, .220), (.0735, .250), 1, -.0050, 1), cusped((.0735, .250), (.050, .280), 1, -.0050, 1), cusped((.050, .280), (.024, .334), 2, .0070, 1), [(.024, .334), (.010, .338)]).difference(foil(.0400, .250, .0044, 3, 0))
        def paint(s, X, Y, D):
            if style == 'A': s.forge(.42, .10, .7, 1.0, 9, 300, ang=1.3); ground(s, np.where(X > .024, D, 1), .0052, '#b6b9bf', .12, 0); engraved(s, np.where(X > .024, np.abs(D - .0080), 1), .0011, .4)
            else: s.forge(.6, .04, .35, .7, 9, 220, '#1d1d22', 1.3); ground(s, np.where(X > .024, D, 1), .0038, '#c0c3c9', .05, 0); inlaid(s, np.where(X > .024, np.abs(D - .0062), 1), .0013)
            arris(s, D, .0012, .6)
        for k in range(n): plate(me, S_ + '_fl', F, lambda x, y, d: np.minimum(.0044, .0010 + d * .5), paint, M(Ry(360 / n * (k + .5))), base='#777a80' if style == 'A' else '#4b4d54', seed=6 if style == 'A' else 15, res=1500, step=.0042 if style == 'A' else .0024, inner=3 if style == 'A' else 4.5)
        strap(me, mt, .0182, -.112 if style == 'A' else -.128, -.012, .0115, 3 if style == 'A' else 4, True, STEEL() if style == 'A' else BRASS()); sides(me, style, .0092, 0, .108 if style == 'B' else .098, .0188)
    return me

# ------------------------------------------------------------------ spear
def spear(style):
    me = new(); mir = lambda p: [(-x, y) for x, y in p][::-1]
    e = {'C': [(.009, .112), (.024, .140), (.029, .178), (.025, .222), (.014, .278), (.0, .326)], 'A': [(.009, .112), (.021, .130), (.0275, .152), (.024, .200), (.016, .262), (.0, .334)]}.get(style)
    if style == 'C':
        r = cr(e, 9); q = r.copy(); w = r.copy()
        for i, k in ((9, .0016), (16, .0040), (17, .002), (28, .0024), (37, .0014)): q[i, 0] -= k
        for i, k in ((12, .0018), (22, .0034), (31, .0016)): w[i, 0] -= k
        pl = Polygon(np.vstack([q, w[::-1] * (-1, 1)])).buffer(0)
    elif style == 'A': pl = shape(e, mir(e))
    else:                                              # a partisan's broad base, cusped, with slots beside the rib
        c = [cr([(.011, .116), (.020, .122)], 2), cusped((.020, .122), (.041, .146), 2, .0045, -1), cr([(.041, .146), (.033, .176), (.028, .200), (.018, .262), (.0, .338)], 8)]; r = np.vstack(c); pl = Polygon(np.vstack([r, r[::-1] * (-1, 1)])).buffer(0)
        for s in (1, -1): pl = pl.difference(foil(s * .0165, .156, .0030, 3, 90)).difference(LineString([(s * .0125, .176), (s * .0110, .200)]).buffer(.0019))
    base, seed, gw = {'C': ('#5d564d', 26, .006), 'A': ('#7e8187', 8, .0080), 'B': ('#4b4d54', 17, .0070)}[style]
    def h(x, y, d):                                    # a midrib running out to the point
        rib = np.where(np.abs(x) < .0055, np.interp(y, [.11, .32], [.0108, .0016]) * np.sqrt(np.clip(1 - (x / .006) ** 2, 0, 1)), 0); return np.maximum(np.minimum(.0046, d * .38 + .0002), np.minimum(rib, d * .9 + .0004))
    def paint(s, X, Y, D):
        a = np.abs(X)
        if style == 'C': s.forge(.42, .45, 1.2, 1.5, 8, 120, '#2b2520', 1.4)
        if style == 'A': s.forge(.42, .10, .7, 1.0, 8, 300, ang=1.4)
        if style == 'B': s.forge(.6, .04, .35, .7, 8, 220, '#1d1d22', 1.4)
        ground(s, D, gw, {'C': '#8b867e', 'A': '#bcbfc5', 'B': '#c3c6cc'}[style], {'C': .5, 'A': .1, 'B': .05}[style], 0); engraved(s, np.where(Y < .30, np.abs(a - .0058), 1), .0015, .55); s.lay(1.35, np.clip(1 - a / .0016, 0, 1) * (Y < .315) * .6, .3)
        if style == 'A':
            for y in (.128, .133, .138): engraved(s, np.where(a < .0055, np.abs(Y - y), 1), .0013, .5)
            punched(s, X, Y, [(k * .0105, y) for y in np.arange(.150, .215, .0070) for k in (1, -1)], .0010, .4)
        if style == 'B':
            inlaid(s, np.where((D > gw + .001) & (a > .008), np.abs(D - gw - .0022), 1), .0012); engraved(s, np.where((D > gw + .004) & (a > .0075), dist(shapely.MultiLineString([l for k in (1, -1) for l in vine(cr([(k * .012, .208), (k * .0105, .235), (k * .008, .262)], 8), .007, .013).geoms]), X, Y), 1), .0009, .35)
            for y in np.arange(.126, .20, .0080): engraved(s, np.where(a < .0055, np.abs(Y - y - a * .8), 1), .0010, .4)
        arris(s, D, .0012, .3 if style == 'C' else .5)
    plate(me, style.lower() + '_sp', pl, h, paint, base=base, seed=seed, step=.0026, ridges=(gw,), rough={'C': .72, 'A': .5, 'B': .42}[style], met={'C': .3}.get(style, .5), pts=[np.c_[np.full(40, s * .0055), np.linspace(.12, .31, 40)] for s in (-1, 0, 1)])
    if style in 'AB':                                  # lugs, to stop what it goes into
        W = shape([(.0, .058), (.026, .054), (.050, .046)], [(.050, .046), (.055, .058), (.050, .070)], [(.050, .070), (.028, .076), (.0, .084)]) if style == 'A' else shape([(.0, .064), (.024, .062)], cusped((.024, .062), (.062, .100), 2, .0060, -1), [(.062, .100), (.046, .092), (.026, .088), (.0, .096)]); W = W.union(shapely.affinity.scale(W, -1, 1, origin=(0, 0)))
        if style == 'A': W = W.difference(Point(.040, .061).buffer(.0036)).difference(Point(-.040, .061).buffer(.0036))
        def lug(s, X, Y, D): s.forge(.45, .08, .6, .9, 8, 260, '#25252a' if style == 'A' else '#1d1d22'); ground(s, np.where(np.abs(X) > .019, D, 1), .0034, '#b6b9bf', .1); arris(s, D, .0012, .6); style == 'B' and inlaid(s, np.where(np.abs(X) > .019, np.abs(D - .0056), 1), .0011)
        plate(me, style.lower() + '_lug', W, lambda x, y, d: np.minimum(.0054, .001 + d * .5), lug, base=base, seed=seed + 1, step=.0034)
    if style == 'C': lathe(me, IRON(), [(.0185, -.016), (.0205, -.012), (.0195, .0), (.0168, .06), (.0132, .105), (.0085, .135), (.0001, .145)], 12); me.tube(IRON(), [(.0055, y, .0190 - .0062 * (y + .01) / .1) for y in (-.012, .02, .05, .08)], [.0010, .0012, .0012, .0004], 4); helix(me, CORD(), -.040, -.016, .0180, .0026, 4.6); tails(me, CORD(), -.034, .0184, .055, .0021, -.5); [stud(me, IRON(), (0, .014, s * .0186), .0042, 'z', s, .6, 6) for s in (1, -1)]
    if style == 'A': lathe(me, DARK(), [(.0185, -.018), (.0212, -.014), (.0195, -.008), (.0188, .012), (.0208, .017), (.0208, .021), (.0180, .026), (.0172, .040), (.0195, .044), (.0165, .049), (.0160, .088), (.0185, .092), (.0150, .097), (.0130, .110), (.0085, .135), (.0001, .145)], 14); [ring(me, IRONWIRE(), R, .0017, y) for y, R in ((.013, .0190), (.025, .0185), (.0975, .0150))]; strap(me, DARK(), .0168, -.128, -.010, .0098, 4, True, STEEL())
    if style == 'B':
        fluted(me, BLACK(), [(.0192, -.026), (.0178, .040)], 8, .07, 7, 32, 16); lathe(me, BLACK(), [(.0172, .040), (.0182, .048), (.0172, .084), (.0150, .096), (.0165, .102), (.0130, .108), (.0120, .122), (.0085, .138), (.0001, .148)], 8); [band(me, BRASS(), R, y, .0026, .0025, 16) for y, R in ((-.027, .0196), (.040, .0178), (.103, .0142))]; [ring(me, WIRE(), R, .0017, y) for y, R in ((-.021, .0200), (.0345, .0186), (.0975, .0152))]
        strap(me, BLACK(), .0168, -.156, -.026, .0104, 5, True, BRASS())
    sides(me, style, .0080, 0, {'C': .056, 'A': .070, 'B': .066}[style], {'C': .0168, 'A': .0170, 'B': .0170}[style]); return me
