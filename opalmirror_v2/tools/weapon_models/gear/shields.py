"""The Guardian's shield: a face, a rim and an emblem, each a part of its own, in the three looks of heads.py. The faces after
13th to 15th century shields and the doors and windows of the same years: planks under strap iron, painted boards, riveted
sheet, boiled leather, leaded glass. x to the right, y up, z out of the front, metres; the hand is on the grip at GRIP."""
from kit import *
import kit
from kit import _m
from heads import foil, cusped, mark, setting
import hands
from hands import sheet, Vol, bake, facing, rivet, GAMBESON
BULGE, W_HALF, T_ = .045, .2756, .011                    # how it bows, as the old shields did, so the game's poses fit
GRIP = (.049, -.004); STRAPS = (.049, -.1228); STRAP_W = .046
def bow(x, y): u = np.clip(np.asarray(x) / W_HALF, -1, 1); return BULGE * (1 - u * u) * (.75 + .25 * np.clip(np.asarray(y) / .3 + .5, 0, 1))
zf = lambda x, y: bow(x, y) + T_
zb = lambda x, y: bow(x, y) - T_
_r = [(0., .2165), (.075, .2130), (.150, .2040), (.196, .1960)]; _s = [(.196, .1960), (.2085, .1700), (.2120, .1000), (.2110, .0200), (.2020, -.0700), (.1740, -.1630), (.1200, -.2420), (.0560, -.2980), (0., -.3270)]
SHAPE = shape(_r, _s, [(-x, y) for x, y in _s[::-1]], [(-x, y) for x, y in _r[::-1]]); SHAPE = shapely.geometry.polygon.orient(SHAPE)

# ---------------------------------------------------------------- painting a whole face
def panel(me, name, z, paint, front=True, res=1150, base='#5d4c3b', seed=1, rough=.7, met=0., inset=0., depth=1.9):
    """The front or the back of the shield, bowed, with its own painted surface."""
    poly = SHAPE.buffer(-inset); x0, y0, x1, y1 = poly.bounds; x0 -= .004; y0 -= .004; x1 += .004; y1 += .004; Wd, Hh = int((x1 - x0) * res), int((y1 - y0) * res); X, Y = np.meshgrid(x0 + (np.arange(Wd) + .5) / res, y1 - (np.arange(Hh) + .5) / res)
    s = Srf(Hh, Wd, base, seed, res, rough, met, False); s.X, s.Y = X, Y; s.D = sdp(poly, X, Y); paint(s)
    if not front:
        for a in 'cHrm': setattr(s, a, getattr(s, a)[:, ::-1])
    mt = dressed('fine_' + name, s, depth=depth); rg = resamp(poly.exterior, .011); g = .021; gx, gy = np.meshgrid(np.arange(x0, x1, g), np.arange(y0, y1, g * .866)); gx = gx + (np.arange(gx.shape[0]) % 2)[:, None] * g / 2; q = np.c_[gx.ravel(), gy.ravel()]; q = q[shapely.contains_xy(poly.buffer(-g * .5), q[:, 0], q[:, 1])]
    P = np.vstack([rg, q]); t = Delaunay(P).simplices; c = P[t].mean(1); t = t[shapely.contains_xy(poly, c[:, 0], c[:, 1])]; a = P[t]; ar = (a[:, 1, 0] - a[:, 0, 0]) * (a[:, 2, 1] - a[:, 0, 1]) - (a[:, 1, 1] - a[:, 0, 1]) * (a[:, 2, 0] - a[:, 0, 0]); t = t[np.abs(ar) > 1e-9]; ar = ar[np.abs(ar) > 1e-9]; t[(ar < 0) == front] = t[(ar < 0) == front][:, ::-1]
    V = np.c_[P, z(P[:, 0], P[:, 1])]; u = (P[:, 0] - x0) * res / Wd; uv = np.c_[u if front else 1 - u, (y1 - P[:, 1]) * res / Hh]; gr = me._g(mt); gr[0].extend(V[t.ravel()]); gr[1].extend(uv[t.ravel()]); return mt
def sdp(poly, X, Y):
    """How far inside a shape (negative outside)."""
    return dist(poly.boundary, X, Y) * np.where(shapely.contains_xy(poly, X, Y), 1, -1)
def like(s, base, seed, rough, met): t = Srf(*s.hw, base, seed, s.u * 1000, rough, met, False); return t
def over(s, t, d, up=1.6, bev=.0022, shade=.6):
    """Lays surface t on s where d (metres inside its outline) is positive: it stands `up` mm proud, edges rubbed, a shadow round it."""
    k = np.clip(d / .0007 + .5, 0, 1); s.lay('#0b0806', np.exp(-np.clip(-d, 0, 1) / .0030) * (1 - k) * shade); b = np.sqrt(np.clip(d / bev, 0, 1)); s.H = s.H * (1 - k) + (t.H * .8 + up * b + s.H.mean()) * k; s.r = s.r * (1 - k) + t.r * k; s.m = s.m * (1 - k) + t.m * k; c = t.c * (1 + .45 * np.clip(1 - np.abs(d - .0008) / .0010, 0, 1) - .30 * np.clip(1 - np.abs(d - bev - .0008) / .0014, 0, 1))[..., None]; s.c = mix(s.c, c, k)
def iron(s, style, seed): t = like(s, *{'C': ('#5a564f', seed, .70, .3), 'A': ('#70747b', seed, .42, .5), 'B': ('#47494f', seed, .42, .5)}[style]); return t.forge(*{'C': (.45, .30, 1.1, 1.5, 11, 120, '#2b2520'), 'A': (.30, .035, .3, .9, 11, 300), 'B': (.62, .03, .3, .7, 11, 220, '#1d1d22')}[style])
def grain(s, dark, split=6, ox=0., cut=.35, dirt=.35, k=1.):
    """Wood, its grain running down the shield."""
    X = (s.X + ox) * 1000; n = s.n; x = X + 4.5 * n(1, 9, (4, 1)) + 1.2 * n(2, 3, (6, 1)); g = .5 + .5 * np.sin(x * 2 * PI / 7.4); g2 = n(3, .5, (18, 1), 2); s.lay(dark, .72 * g ** 2 * np.clip(.75 + .4 * n(4, 12, (2, 1)), 0, 1) * k); s.tone(.10 * g2 + .08 * n(5, 10)); s.H += -.10 * g ** 2 + .06 * g2
    q = s.hw[0] * s.hw[1] / 65536; s.lay('#120b07', s.lines(int(split * q), 42, PI / 2, .025, 6, 3) ** .6 * .9, .9, 0, -.6); s.lay('#19110b', s.lines(int(70 * q), 6, PI / 2, .04, 7) * .6, .85, 0, -.14); s.lay('#1b140e', cover(n(8, 12, oct=5), dirt, 1.3) * .5, .85)
    c = s.lines(int(cut * q * 3), 34, .7, .35, 9, 2); s.lay('#0f0a06', c * .8, .9, 0, -.9 * cut); s.lay(1.5, np.roll(c, 2, 0) * .35)                             # sword cuts
def boards(s, xs, dark, **k):
    grain(s, dark, **k); e = np.full(s.hw, 9.); j = np.zeros(s.hw, int)
    for x in xs: d = s.X - x - .0016 * np.sin(s.Y * 23 + x * 90); e = np.minimum(e, np.abs(d)); j += d > 0
    s.tone(np.random.default_rng(s.seed).uniform(-.20, .16, len(xs) + 1)[j]); s.H += .9 * np.sqrt(np.clip(e / .012, 0, 1)); s.lay('#070403', np.clip(1.5 - e / .0011, 0, 1), .95, 0, -2.2); s.lay(1.4, np.clip(1 - np.abs(e - .0030) / .0014, 0, 1) * .4)
def nails(s, pts, r=.0042, col=None, up=1.4):
    """Heads of nails, hammered in, streaked with rust below."""
    P = np.asarray(pts, float); d, i = cKDTree(P).query(np.c_[s.X.ravel(), s.Y.ravel()]); d = d.reshape(s.hw); i = i.reshape(s.hw); dy = P[i, 1] - s.Y; dx = np.abs(s.X - P[i, 0]); s.lay('#3a2013', np.exp(-(dx / .0030) ** 2) * np.clip(1 - dy / .030, 0, 1) * (dy > 0) * .5); s.lay('#0b0806', np.exp(-np.clip(d - r, 0, 1) / .0018) * .6 * (d > r)); k = np.clip((r - d) / .0006 + .5, 0, 1); s.H += k * up * np.sqrt(np.clip(1 - (d / r) ** 2, 0, 1)); s.lay(col or '#4d4a48', k * .9, .45, .5)
    s.lay(1.6, k * np.clip(1 - np.hypot(s.X - P[i, 0] + r * .3, s.Y - P[i, 1] - r * .35) / (r * .5), 0, 1) * .5)
def around(gap, inset): rg = SHAPE.buffer(-inset).exterior; n = int(rg.length / gap); return [rg.interpolate(i / n, True).coords[0] for i in range(n)]
def scroll(x, y, r, a0, turn, w=1.55): a = np.linspace(0, w * 2 * PI * .62, 26); q = r * (1 - .72 * a / a[-1]); c = np.array([x, y]) + r * np.array([math.cos(a0 + PI), math.sin(a0 + PI)]) * -1; return [tuple(np.array([x, y]) - r * np.array([math.cos(a0), math.sin(a0)]) + q[i] * np.array([math.cos(a0 + turn * a[i]), math.sin(a0 + turn * a[i])])) for i in range(26)]
def hinge(y, w, reach):
    """Strap iron as on a church door: a bar, a pair of scrolls sprung from it on each side, a leaf at each end."""
    p = [LineString([(-reach, y), (reach, y)]).buffer(w)]
    for s in (1, -1):
        p.append(foil(s * (reach + .006), y, .0072, 3, 90 - s * 90))
        for x, r in ((.058, .024), (.122, .021)):
            for u in (1, -1): a = np.linspace(0, 1, 30); th = -u * PI / 2 + u * a * 3.9; q = r * (1 - .60 * a); c = np.array([x, y + u * (r + w * .3)]); L = [(s * (c[0] + k * math.cos(t)), c[1] + k * math.sin(t)) for k, t in zip(q, th)]; p.append(LineString(L).buffer(w * .42)); p.append(Point(L[-1]).buffer(w * .72))
    return unary_union(p)

# ---------------------------------------------------------------- the faces
def oak(s, st):
    X, Y = s.X, s.Y
    if st == 'C':                                        # split boards, never planed
        s.c[:] = rgb('#5b4c3d'); boards(s, (-.128, -.040, .046, .136), '#2c2119', split=16, cut=1.2, dirt=.5)
        for y, sk in ((.128, .012), (-.098, -.016)): d = .0150 - np.abs(Y - y - sk * X / .2 - .0010 * s.n(30, 12)); over(s, iron(s, 'C', 31 + int(y > 0)), d, 1.5); nails(s, [(x, y + sk * x / .2) for x in (-.172, -.084, .004, .092, .176)], .0056, '#46362c')
        nails(s, [(x, y) for x in (-.105, .070, .160) for y in (.045, -.190)], .0036, '#3c2f27')
    if st == 'A':                                        # painted with its owner's colours, long ago
        s.c[:] = rgb('#604a35'); boards(s, (-.105, .0, .105), '#33241a', split=5, cut=1.0); H0 = s.H.copy(); b = Y - X * .86 - .030; col = np.where((np.abs(b) < .052)[..., None], rgb('#8f8264'), rgb('#5e1f1a')); col = col * (1 + .07 * s.n(20, 6) + .05 * s.n(21, .8))[..., None]; e = np.abs(np.abs(b) - .052); col = np.where((e < .0035)[..., None], rgb('#211712'), col)
        wear = cover(s.n(22, 7, oct=5) + .7 * s.n(23, 1.5, (5, 1)) - .7 * np.clip(s.D / .05, 0, 1) - .35 * (H0 - H0.mean()), .72, .35) * cover(H0 + .2 * s.n(24, 3), .90, .3); s.lay(col, wear * .88, .60, 0, .10)
        for y in (.140, -.120): over(s, iron(s, 'A', 33 + int(y > 0)), .0125 - np.abs(Y - y), 1.6); nails(s, [(x, y) for x in np.linspace(-.180, .180, 8)], .0046, '#7c7e84')
    if st == 'B':                                        # black oak under wrought scrolls
        s.c[:] = rgb('#3a2d25'); boards(s, (-.140, -.070, .0, .070, .140), '#17100c', split=3, cut=.5, dirt=.25); d = sdp(hinge(.122, .0085, .165), X, Y); d = np.maximum(d, sdp(hinge(-.085, .0085, .140), X, Y)); over(s, iron(s, 'B', 35), d, 2.0, .0030, .8); nails(s, [(x, y) for y, r in ((.122, .150), (-.085, .128)) for x in np.linspace(-r, r, 7)], .0044, '#8f7238')
        nails(s, [(x, y) for x in (-.105, -.035, .035, .105) for y in (.030, .180, -.180)] + [(-.035, -.245), (.035, -.245)], .0040, '#7d6535')
def plates(s, st):
    X, Y = s.X, s.Y
    if st == 'C':                                        # sheet iron pieced together, holed and patched
        t = iron(s, 'C', 41); s.c, s.H, s.r, s.m = t.c, t.H, t.r, t.m; d1, d2, j = s.cells(60, 3); s.H += 2.2 * np.clip(d1, 0, 1) ** 2; sm = lambda a, b: LineString([a, b]); seams = [sm((-.25, .070), (.25, .094)), sm((.022, .094), (-.012, -.40))]; pts = []
        for l in seams: d = dist(l, X, Y); s.lay('#0c0806', np.clip(1.4 - d / .0012, 0, 1), .95, 0, -1.4); q = [p for p, g in along(l, .036, .04, .96, .0085)]; pts += q
        for x, y, w, h, a in ((-.118, -.060, .036, .030, .15), (.112, .150, .030, .022, -.2)): q = shapely.affinity.rotate(shapely.box(x - w, y - h, x + w, y + h), a, use_radians=True); over(s, iron(s, 'C', 43 + int(x > 0)), sdp(q, X, Y), 1.6); pts += list(shapely.affinity.scale(q, .74, .70).exterior.coords)[:4]
        g = dist(LineString([(.060, -.020), (.098, -.054), (.122, -.090)]), X, Y); s.lay('#050302', np.clip(1.6 - g / (.0022 + .0010 * s.n(28, 5)), 0, 1), .95, 0, -2.4); nails(s, pts, .0046, '#4a3a30')
    if st == 'A':                                        # a ridged steel pavise with a riveted cross
        t = iron(s, 'A', 45); s.c, s.H, s.r, s.m = t.c * 1.12, t.H, t.r, t.m; s.H += 5 * np.exp(-np.abs(X) / .030); d = np.maximum(.0165 - np.abs(X) * 1., .0165 - np.abs(Y - .070)); u = like(s, '#83868c', 46, .40, .5).forge(.25, .06, .2, .8, 11, 380); over(s, u, d, 1.9); engraved(s, np.where(d > 0, np.abs(d - .0045), 1), .0012, .4); e = s.D; engraved(s, np.abs(e - .036), .0016, .5); engraved(s, np.abs(e - .041), .0010, .4)
        nails(s, [(0, y) for y in np.arange(-.250, .20, .046)] + [(x, .070) for x in np.linspace(-.165, .165, 8)], .0048, '#8b8d92')
    if st == 'B':                                        # blackened, a flowered cross let in with brass, the quarters engraved
        t = iron(s, 'B', 47); s.c, s.H, s.r, s.m = t.c, t.H, t.r, t.m; s.H += 5 * np.exp(-np.abs(X) / .030); e = s.D; [inlaid(s, np.abs(e - a), .0024) for a in (.036, .046)]; z = [LineString([(0, -.205), (0, .150)]).buffer(.0105), LineString([(-.120, .050), (.120, .050)]).buffer(.0105)] + [foil(x, y, .0135, 3, a) for x, y, a in ((0, .160, 90), (0, -.216, -90), (.130, .050, 0), (-.130, .050, 180))]; d = sdp(unary_union(z), X, Y); s.H += 1.2 * np.clip(d / .002, 0, 1); inlaid(s, np.abs(d - .0036), .0022); engraved(s, np.where(d < 0, np.abs(d + .0030), 1), .0011, .5)
        g = [vine(cr([(k * .034, y0), (k * .066, y0 + h * .4), (k * .118, y0 + h)], 10), .026, .044) for k in (1, -1) for y0, h in ((.078, .072), (.022, -.140))]; dd = np.min([dist(v, X, Y) for v in g], 0); engraved(s, np.where((d < -.006) & (e > .050), dd, 1), .0017, .5)
        q = [p for p in around(.0115, .041)]; punched(s, X, Y, q, .0016, .5)
def hide(s, st):
    X, Y = s.X, s.Y
    def skin(base, k=1.):
        s.c[:] = rgb(base); d1, d2, j = s.cells(1.9); q = np.clip((d2 - d1) * 3, 0, 1); s.H += .12 * q; s.lay(.7, 1 - q, .85); a1, a2, _ = s.cells(26, 1); s.lay('#120b07', np.clip(1 - (a2 - a1) * 16, 0, 1) * cover(s.n(9, 26), .5, 1.) * .7 * k, .9, 0, -.3); s.tone(.15 * s.n(1, 22) + .05 * s.n(2, .9)); s.lay(1.45, cover(s.n(3, 14, oct=5), .22, 1.) * .5, .42); s.lay('#140d09', cover(s.n(4, 16), .32, 1.4) * .5); c = s.lines(9, 40, .6, .4, 9, 2); s.lay(1.7, c * .5, None, None, -.5)
    if st == 'C':                                        # rawhide with the hair still on it in places
        skin('#6e5a42', 1.2); h = cover(s.n(20, 30) + .25 * s.n(21, 4), .42, .25); f = s.lines(int(1700 * s.hw[0] * s.hw[1] / 65536), 9, PI / 2 - .25, .28, 22); s.lay('#33241a', h * (.55 + .45 * f), .95); s.H += h * (.5 + .7 * f); s.lay(1.7, h * f * .35)
        for a, b in (((-.21, .050), (.10, .22)), ((.030, -.31), (.205, .010))): d = dist(LineString([a, b]), X, Y); s.lay('#0b0705', np.clip(1.6 - d / .0014, 0, 1), .9, 0, -1.2); st_ = shapely.MultiLineString([[tuple(p + np.array([-g[1], g[0]]) * .0085 + g * .003), tuple(p - np.array([-g[1], g[0]]) * .0085 - g * .003)] for p, g in along(LineString([a, b]), .0135)]); q = dist(st_, X, Y); k = np.clip(1.4 - q / .0015, 0, 1); s.lay('#a08d68', k, .8, 0, 1.0)
        for p in around(.040, .030)[::1]: pass
        q = dist(shapely.MultiLineString([[tuple(np.array(p) * .885 + (0, -.004)), tuple(np.array(p) * .99)] for p in around(.034, .012)]), X, Y); k = np.clip(1.5 - q / .0017, 0, 1); s.lay('#8f7d5c', k, .8, 0, 1.2); s.lay('#0b0705', np.clip(1 - np.abs(q - .0032) / .0014, 0, 1) * .5)
    if st == 'A':                                        # boiled leather, studded
        skin('#4d3626'); e = s.D; [engraved(s, np.abs(e - a), .0018, .8) for a in (.030, .036, .062)]; p = .052; a = np.abs(((X + Y) / p + .5) % 1 - .5) * p; b = np.abs(((X - Y) / p + .5) % 1 - .5) * p; d = np.minimum(a, b) * .9; w = e > .066; s.lay('#100906', np.clip(1.5 - d / .0012, 0, 1) * w * .8, .9, 0, -.9); s.H += w * .8 * np.clip(d / .010, 0, 1)
        q = np.array([(i * p / 2, j * p / 2) for i in range(-9, 10) for j in range(-14, 10) if (i + j) % 2 == 0]); q = q[sdp(SHAPE, q[:, 0], q[:, 1]) > .072]; nails(s, q, .0056, '#6f7177', 2.2); nails(s, around(.024, .049), .0040, '#6f7177', 1.6)
    if st == 'B':                                        # black cuir bouilli, tooled all over
        skin('#2f241d', .6); e = s.D; [engraved(s, np.abs(e - a), .0018, .9) for a in (.030, .056)]; w = np.abs(e - .043) < .012; rg = SHAPE.buffer(-.043).exterior; wv = dist(vine(rg, .021, .046), X, Y); engraved(s, np.where(w, wv, 1), .0016, .9); c = np.array([0, -.010]); R_ = np.hypot(X - c[0], Y - c[1]); T = np.arctan2(Y - c[1], X - c[0]); inn = e > .060
        for r in (.052, .060, .112, .120): engraved(s, np.where(inn, np.abs(R_ - r), 1), .0018, .9)
        g = np.abs((T * 16 / (2 * PI)) % 1 - .5); pet = (R_ - .066) / .040; f = np.where((pet > 0) & (pet < 1), np.abs(g - .5 * np.sqrt(np.clip(1 - pet ** 2, 0, 1))) * R_ * .39, 1); engraved(s, np.where(inn, f, 1), .0016, .9); k = inn & (R_ > .124); a = np.abs(((X + Y) / .022) % 1 - .5) * .022; b = np.abs(((X - Y) / .022) % 1 - .5) * .022; engraved(s, np.where(k, np.minimum(a, b), 1), .0013, .7)
        q = [(c[0] + .086 * math.cos(t), c[1] + .086 * math.sin(t)) for t in np.arange(16) * PI / 8]; nails(s, q, .0042, '#8f7238', 1.8); nails(s, around(.046, .043), .0048, '#8f7238', 2.0)
def glass(s, st):
    X, Y = s.X, s.Y; h, w = s.hw; t = iron(s, st, 61); lead = like(s, '#4a4b4e', 62, .62, .35); lead.tone(.12 * lead.n(1, 3) + .06 * lead.n(2, .8)); lead.H += .10 * lead.n(3, 3); g = np.random.default_rng(6)
    if st == 'C': d1, d2, j = s.cells(82, 5); d = .0046 - (d2 - d1) * .5 * .082; tint = ['#4a5a66', '#3d4a55', '#5a6a70', '#46505a']                       # shards, leaded as they came
    if st == 'A': p = .078; u, v = X / p + Y / (p * 1.45), X / p - Y / (p * 1.45); j = np.floor(u).astype(int) * 57 + np.floor(v).astype(int) + 900; d = .0042 - np.minimum(np.abs((u + .5) % 1 - .5), np.abs((v + .5) % 1 - .5)) * p * .82; tint = ['#4b6474', '#3e5464', '#5a7480', '#46606a']      # quarrels, as in any chapel window
    if st == 'B':                                        # tracery: a rose over four lancets, the ground between in grisaille quarrels
        c1 = .066; R_ = np.hypot(X, Y - c1); T = np.arctan2(Y - c1, X); k = np.round(T / (PI / 4)) * PI / 4; pr = np.hypot(X - .074 * np.cos(k), Y - c1 - .074 * np.sin(k)); ros = R_ < .114; inr = R_ < .034; pet = pr < .0265
        xc = (np.floor(X / .086) + .5) * .086; lx = np.abs(X - xc); top = np.where(np.abs(xc) < .05, -.062, -.030); hw = .034; arch = np.where(Y > top, np.hypot(lx + hw * .8, Y - top) - hw * 1.8, lx - hw); lan = (arch < 0) & (Y < .02) & ~(R_ < .120)
        p = .040; u, v = X / p + Y / (p * 1.35), X / p - Y / (p * 1.35); q = np.minimum(np.abs((u + .5) % 1 - .5), np.abs((v + .5) % 1 - .5)) * p * .80; cell = np.floor(u).astype(int) * 57 + np.floor(v).astype(int) + 2000; bord = lan & (arch > -.0085); bar = np.abs((Y + .5) / .070 % 1 - .5) * .070
        e = np.where(ros, np.minimum.reduce([.114 - R_, np.abs(R_ - .034), np.where(inr, 1, np.abs(pr - .0265))]), np.minimum(np.abs(arch), 1)); d = .0048 - np.where(~ros & (Y > .02), 1, e); d = np.maximum(d, .0048 - np.abs(R_ - .114)); fine = np.where(ros, 1, np.where(bord, np.minimum(np.abs(arch + .0085), np.abs((Y + .5) / .026 % 1 - .5) * .026), np.where(lan, np.minimum(q, np.abs(arch + .0085)), q))); thin = .0014 - fine; d2_ = .0026 - np.where(lan, bar, 1)
        j = np.where(ros, np.where(inr, 1, np.where(pet, 10 + (np.round(T / (PI / 4)).astype(int) % 8), 30)), np.where(bord, 100 + np.floor((Y + .5) / .026 + .5).astype(int), np.where(lan, cell, cell + 6000)))
    if st == 'B':
        n = j.max() + 1; pick = lambda *c: np.array([rgb(x) for x in c])[g.integers(0, len(c), n)]; pal = pick('#46504a', '#3d4743', '#525a4e', '#414b4c'); a = pick('#27375a', '#2c4064', '#223052', '#31466a'); pal[j[lan].min():6000] = a[j[lan].min():6000]; pal[100:200] = pick('#5e1c1f', '#4c171b', '#6a2422')[100:200]; pal[10:18] = np.array([rgb('#5e1c1f'), rgb('#27375a')] * 4); pal[30] = rgb('#3a4a3c'); pal[1] = rgb('#80602a'); pal = pal * g.uniform(.80, 1.20, (n, 1))
    else: j = j - j.min(); n = j.max() + 1; pal = np.array([rgb(c) for c in tint])[g.integers(0, 4, n)] * g.uniform(.75, 1.25, (n, 1))
    s.c = pal[j].astype(float); s.r[:] = .13; s.m[:] = .08; sx, sy = g.normal(0, 26, n), g.normal(0, 26, n); s.H = (X * sx[j] + Y * sy[j]) + .16 * s.n(1, 9) + .05 * s.n(2, 3); s.H -= gaussian_filter(s.H, 40); s.tone(.13 * s.n(3, 14) + .06 * s.n(4, 2)); s.lay('#0d1013', cover(s.n(5, 20), .35, 1.5) * .5); s.lay('#a9b8bb', cover(s.n(6, 1.0, oct=2), .012, .4) * .6, .3); s.lay('#0c0a08', np.exp(-np.clip(-d, 0, 1) / .0060) * .7, .5)
    cr_ = s.lines(7, 60, .9, .8, 15, 1); s.lay('#c5d0d0', cr_ * .5, .4, 0, -.2); st == 'B' and (over(s, lead, thin, .9, .0012, .7), over(s, t, d2_, 1.3, .0016, .8)); over(s, lead if st != 'B' else t, d, 1.9, .0030, .9)
    if st == 'C': [over(s, iron(s, 'C', 63 + i), .0145 - np.abs(dist(LineString(q), X, Y)), 2.2) for i, q in enumerate((((-.24, .19), (.17, -.22)), ((.24, .19), (-.17, -.22))))]; nails(s, [(u * x, .19 - (.24 - x) * 1.0) for u in (1, -1) for x in (.17, .10, .035)], .0058, '#46362c')
    if st == 'A': [over(s, iron(s, 'A', 65 + i), .0065 - np.abs(Y - y), 1.8) for i, y in enumerate((.112, -.044, -.200))]; q = [(x * .039, y * .0566) for x in range(-6, 7) for y in range(-7, 5) if (x + y) % 2 == 0]; nails(s, q, .0050, '#5c5d61', 1.4)
    if st == 'B': nails(s, [(.114 * math.cos(a), .066 + .114 * math.sin(a)) for a in np.arange(8) * PI / 4 + PI / 8], .0052, '#8f7238', 1.8)
FACE = {'oak': oak, 'iron': plates, 'hide': hide, 'crystal': glass}

def back(s, kind, st):
    """What its bearer sees."""
    X, Y = s.X, s.Y; dk = {'C': 0, 'A': 1, 'B': 2}[st]
    if kind == 'oak' or kind == 'crystal' and False:
        s.c[:] = rgb(('#52443a', '#594533', '#382b23')[dk]); boards(s, ((-.128, -.040, .046, .136), (-.105, 0, .105), (-.140, -.070, 0, .070, .140))[dk], ('#271d16', '#2f2118', '#17100c')[dk], split=(12, 5, 3)[dk], cut=.15, dirt=.45)
        for y in (.150, -.205): t = like(s, ('#4c3d31', '#4b3827', '#30241c')[dk], 71 + int(y > 0), .75, 0.); t.X, t.Y = Y * .9, X; grain(t, '#1c130d', split=1, cut=0); over(s, t, .0170 - np.abs(Y - y), 5., .0045); nails(s, [(x, y) for x in np.linspace(-.150, .150, 6) if abs(x) < .02 + (.19 if y > 0 else .12)], .0042, ('#46362c', '#6f7177', '#7d6535')[dk])
    if kind == 'iron': t = iron(s, st, 73); s.c, s.H, s.r, s.m = t.c * .85, t.H, t.r, t.m; d = np.maximum(.0135 - np.abs(X), .0135 - np.abs(Y - .125)); over(s, iron(s, st, 74), d, 2.4, .003); nails(s, [(0, y) for y in np.arange(-.27, .20, .052)] + [(x, .125) for x in np.linspace(-.17, .17, 8)], .0044, ('#46362c', '#8b8d92', '#8f7238')[dk]); nails(s, around(.052, .034), .0038, ('#46362c', '#8b8d92', '#8f7238')[dk])
    if kind == 'hide':                                   # linen glued over boards, the hide's edge turned in and tacked
        s.c[:] = rgb(('#6b5f4d', '#6e624e', '#54493a')[dk]); q = np.sin(X * 2 * PI * 420) * np.sin(Y * 2 * PI * 420); s.H += .10 * q; s.tone(.12 * q + .12 * s.n(1, 22) + .05 * s.n(2, 1.2)); s.lay('#19110c', cover(s.n(3, 16, oct=6), .40, 2.0) * .36, .95); s.lay('#19110c', np.exp(-s.D / .035) * .35); f = np.abs(s.n(4, 46, (2, 1), 2)); s.H += .5 * np.clip(1 - f * 6, 0, 1); t = like(s, ('#5e4c38', '#4a3426', '#2c211a')[dk], 76, .7, 0.); t.tone(.12 * t.n(1, 12) + .06 * t.n(2, .9)); over(s, t, .036 + .006 * s.n(7, 26) - s.D, 1.6); nails(s, around(.034, .026), .0036, ('#46362c', '#6f7177', '#7d6535')[dk])
    if kind == 'crystal': FACE['crystal'](s, st); s.c *= .62
def leather_strip(me, y, x0, x1, w, lift, mt, th=.0040, n=14):
    """A strap across the inside, following its curve."""
    xs = np.linspace(x0, x1, n)[::-1]; g = [[(x, y + v * w / 2, float(zb(x, y)) - lift - h) for x in xs] for v, h in ((-1, 0), (-.93, th), (0, th * 1.15), (.93, th), (1, 0))]; sheet(me, mt, np.array(g), out=(0, 0, -1)); return lambda x: float(zb(x, y)) - lift - th
@tiled
def QUILT():
    """Undyed linen quilted in rows over tow, greasy with use."""
    s = hands._weave('#6b5e4a', 86, 48, deep=.10); X = np.mgrid[0:256, 0:256][1]; Y = np.mgrid[0:256, 0:256][0]; q = np.abs(np.sin(X * PI * 8 / 256)); s.H += 1.5 * q ** .6; s.lay('#19120d', np.clip(1 - q * 5, 0, 1) * .9, .95); s.lay('#a08c68', np.clip(1 - q * 7, 0, 1) * (((Y / 6) % 1) < .55) * .8, None, None, .25); s.H += .25 * q * s.n(9, 5); s.lay('#241a12', cover(s.n(10, 8, oct=5), .35, 1.6) * .32, .9); return s
def face(kind, st):
    f, fit = new(), new(); f.name, fit.name = 'Face', 'Fittings'; mt = {'C': IRON, 'A': DARK, 'B': BLACK}[st](); nail = {'C': IRON, 'A': STEEL, 'B': BRASS}[st](); lt = LEATHER() if st != 'B' else BLACKLEATHER(); look = {'C': 'rough', 'A': 'steel', 'B': 'relic'}[st]; i = 'CAB'.index(st)
    panel(f, f'{kind}_{look}', zf, lambda s: FACE[kind](s, st), seed=101 + i * 7 + len(kind), rough={'oak': .72, 'iron': .5, 'hide': .62, 'crystal': .15}[kind]); panel(f, f'{kind}_{look}_in', zb, lambda s: back(s, kind, st), False, 1000, seed=201 + i * 7 + len(kind), rough=.75)
    rg = resamp(SHAPE.exterior, .011); em = {'oak': [DRIFT, ASH, BOGOAK][i], 'iron': [IRON, DARK, BLACK][i], 'hide': [LEATHER, LEATHER, BLACKLEATHER][i], 'crystal': [IRON, DARK, BLACK][i]}[kind](); n = len(rg); L = 0
    for k in range(n): a, b = rg[k], rg[(k + 1) % n]; l = np.linalg.norm(b - a); u0, u1 = L * PX / em.tw, (L + l) * PX / em.tw; L += l; f.quad(em, (*a, zb(*a)), (*b, zb(*b)), (*b, zf(*b)), (*a, zf(*a)), (u0, 0), (u1, 0), (u1, 2 * T_ * PX / em.th), (u0, 2 * T_ * PX / em.th))
    # the straps, riveted through; the pad for the forearm; the grip
    rv = lambda x, y, z, r=.0046: rivet(fit, nail, (x, y, z), (0, 0, -1), r, .8)
    for y in STRAPS:
        z = leather_strip(fit, y, -.160, .160, STRAP_W, .0010, lt)
        for x in (-.147, .147): [rv(x, y + d, z(x)) for d in (-.012, .012)]
    y = STRAPS[1]; w = STRAP_W * 2.3; xs, ys = np.linspace(.140, -.140, 23), w / 2 * np.sin(np.linspace(-PI / 2, PI / 2, 11)); g = [[(x, y + v, float(zb(x, y)) - .0050 - .0165 * (max(1 - (v / (w / 2)) ** 4, 0) * max(1 - (x / .140) ** 8, 0)) ** .5) for x in xs] for v in ys]; sheet(fit, [QUILT, QUILT, GAMBESON][i](), np.array(g), out=(0, 0, -1))
    xs = np.linspace(.052, -.052, 8); z0 = lambda x: float(zb(x, y)) - .0215; sheet(fit, lt, np.array([[(x, y + v * STRAP_W / 2, z0(x) - h) for x in xs] for v, h in ((-1, -.002), (-.92, .0026), (0, .0032), (.92, .0026), (1, -.002))]), out=(0, 0, -1)); [rv(x, y + d, z0(x) - .0026, .0036) for x in (-.044, .044) for d in (-.013, .013)]
    q = [(-.012, 0, -.027), (.012, 0, -.027), (.012, 0, .027), (-.012, 0, .027), (-.012, 0, -.027)]; m = facing(np.array([.012, y, z0(.012) - .0036]), np.array([0, 0, -1.]), (0, 1., 0)); fit.tube(mt, q, [.0026] * 5, 6, m); fit.tube(mt, [(-.012, .0010, 0), (.015, .0018, 0)], [.0020, .0014], 5, m)
    gy, gz = GRIP; m = M(T(0, gy, gz), Rz(-90)); lathe(fit, [DRIFT, ASH, BOGOAK][i](), [(.0150, -.100), (.0165, -.085), (.0175, 0), (.0165, .085), (.0150, .100)], 12, m); wrap(fit, [RAG, STRIP, BLACKSTRIP][i](), -.080, .080, lambda t: .0172, .0150, .0020, 14, .05 if st == 'C' else .02, m) if False else wrap(hands._Placed(fit, m), [RAG, STRIP, BLACKSTRIP][i](), -.080, .080, lambda t: .0172, .0150, .0020, 14, .05 if st == 'C' else .02)
    for sx in (1, -1):
        ring(fit, CORD() if st == 'C' else mt, .0195, .0024, sx * .081, m, 16, 5); lathe(fit, mt, [(.0165, sx * .094), (.0205, sx * .097), (.0210, sx * .103), (.0140, sx * .107), (.0001, sx * .108)], 12, m); x = sx * .088; bz = float(zb(x, gy)) - .0050; fit.tube(mt, [(x, gy, gz), (x, gy, (gz + bz) / 2), (x, gy, bz)], [.0085, .0068, .0095], 8); bbox(fit, mt, (.034, STRAP_W + .006, .0044), T(x, gy, bz - .0005), .3); [rv(x + a, gy + b, bz - .0024, .0034) for a in (-.011, .011) for b in (-.019, .019)]
    b = new(); b.name = 'Boss'; Z = float(zf(0, .026)) - .002; q = M(T(0, .026, Z), Rx(90)); lathe(b, mt, [(.0300, -.003), (.0300, .0028), (.0275, .0044), (.0200, .0052), (.0165, .0120), (.0120, .0150), (.0001, .0155)], 18, q); [rivet(b, nail, (.0238 * math.cos(a), .026 + .0238 * math.sin(a), Z + .0046), (0, 0, 1), .0030) for a in np.arange(6) * PI / 3]; setting(b, st, .0100, M(q, T(0, .0142, 0)) if False else M(T(0, .026, Z + .0145), Rx(90)))
    r = Node(f'shield_face_{kind}_{look}'); r.add(Node('Face', f), Node('Fittings', fit)); bn = Node('Boss', b); r.add(bn); r.sockets = b.sockets; r.at = bn; return r

# ---------------------------------------------------------------- the rims
@tiled
def ETCHED():
    """A band of blackened steel, a running vine cut in it between brass lines; v across."""
    s = kit._t('#4b4d54', 95, .42, .5, 72, 576).forge(.55, .04, .25, .6, 9, 220, '#1d1d22'); Y, X = np.mgrid[0:72, 0:576] + .5; x, y = X / 1400, (Y - 36) / 1400; [inlaid(s, np.abs(np.abs(y) - .0195), .0026)]; a = np.arange(-1, 4) if False else None; w = np.sin(x * 2 * PI / .0514) * .0065; engraved(s, np.abs(y - w), .0016, .6)
    for k in range(-1, 18): c = (k + .5) * .0257 + .0; sg = 1 if k % 2 else -1; t = np.hypot(x - c, y - sg * .0035); engraved(s, np.where(np.abs(y) < .016, np.abs(t - .0062), 1), .0014, .5); s.lay('#94763d', np.clip(1.6 - t / .0017, 0, 1) * .9, .35, .6, .3)
    return s
def rim(kind, st):
    r, bits = new(), new(); r.name, bits.name = 'Rim', 'RimBits'; i = 'CAB'.index(st); look = ('rough', 'steel', 'relic')[i]; o = resamp(SHAPE.exterior, .0105); n = len(o); tn = np.roll(o, -1, 0) - np.roll(o, 1, 0); nr = np.c_[tn[:, 1], -tn[:, 0]] / np.linalg.norm(tn, axis=1)[:, None]; L0 = SHAPE.exterior.length; L = np.r_[0, np.cumsum(np.linalg.norm(np.roll(o, -1, 0) - o, axis=1))]; g = np.random.default_rng(5 + i)
    mt = {'bronze': [BRONZE, BRONZE, BRASS], 'iron': [IRON, DARK, BLACK], 'spiked': [IRON, DARK, BLACK], 'wide': [IRON, PLATE, ETCHED]}[kind][i](); nail = [IRON, STEEL, BRASS][i](); w = {'bronze': .016, 'iron': .021, 'spiked': .022, 'wide': .037}[kind]
    inner = {}
    def off(k, d):
        c = o[k] + nr[k] * d
        if d > -.0035: return c
        r_ = round(d, 4); e = inner.get(r_) or inner.setdefault(r_, SHAPE.buffer(r_).exterior); p = e.interpolate(e.project(Point(c))); return np.array([p.x, p.y])
    def sweep(me, m, pr, wob=0., v01=False):
        l = np.r_[0, np.cumsum([math.dist(a, b) for a, b in zip(pr, pr[1:])])]; P = lambda k, q: (lambda c, z: (c[0], c[1], float(bow(*c)) + z))(off(k % n, q[0] + wob * math.sin(k % n * 1.9) * (q[0] < -.004)), q[1] + wob * .5 * math.sin(k % n * 2.7 + 1) * (abs(q[1]) > T_))
        for k in range(n):
            for a in range(len(pr) - 1): u0, u1 = L[k] * PX / m.tw, L[k + 1] * PX / m.tw; v0, v1 = (l[a] * PX / m.th, l[a + 1] * PX / m.th) if not v01 else (a / (len(pr) - 1), (a + 1) / (len(pr) - 1)); me.quad(m, P(k, pr[a]), P(k, pr[a + 1]), P(k + 1, pr[a + 1]), P(k + 1, pr[a]), (u0, v0), (u0, v1), (u1, v1), (u1, v0))
    t = T_
    a = np.linspace(PI / 2 + .35, -PI / 2 - .35, 11)
    if kind == 'bronze' and st == 'C': sweep(r, mt, [(-w, t)] + [(-.006 + .0135 * math.cos(x), (t + .0040) * math.sin(x)) for x in a] + [(-w, -t)], .0010)
    elif kind == 'bronze' and st == 'A': sweep(r, mt, [(-w - .004, t - .0005), (-w - .0025, t + .0026), (-.0085, t + .0030), (-.0070, t + .0050), (-.0020, t + .0066), (.0040, t + .0036), (.0078, .0055), (.0088, 0), (.0070, -.0070), (.0010, -t - .0036), (-.0060, -t - .0030), (-w, -t - .0010), (-w - .001, -t + .0005)])
    elif kind == 'bronze':                               # a twisted cable of brass in a black channel
        a = np.linspace(PI / 2 + .5, -PI / 2 - .5, 13); sweep(r, CABLE(), [(-.0045 + .0128 * math.cos(x), (t + .0036) * math.sin(x)) for x in a], 0, True)
        sweep(r, BLACK(), [(-w - .005, t - .0005), (-w - .0035, t + .0022), (-.006, t + .0022), (-.004, 0), (-.006, -t - .0022), (-w - .0035, -t - .0022), (-w - .005, -t + .0005)])
    elif kind == 'wide' and st == 'B': sweep(r, mt, [(-w, t), (-w + .0015, t + .0040), (-.0035, t + .0040)], 0, True); sweep(r, BLACK(), [(-.0035, t + .0040), (.0055, t + .0015), (.0065, 0), (.0055, -t - .0015), (-.0035, -t - .0038), (-w * .7, -t - .0032), (-w * .7 - .001, -t)])
    else: sweep(r, mt, [(-w, t - .0005), (-w + .0018, t + .0036), (-w * .5, t + .0042), (-.003, t + .0040), (.0045, t + .0010), (.0062, 0), (.0045, -t - .0010), (-.003, -t - .0036), (-w * .8, -t - .0030), (-w * .8 - .0015, -t)], .0012 if st == 'C' else 0)
    def at(l, d, side=1): k = np.searchsorted(L, l % L[-1], 'right') - 1; f = (l % L[-1] - L[k]) / (L[k + 1] - L[k]); a, b = k % n, (k + 1) % n; q = o[a] * (1 - f) + o[b] * f; m = nr[a] * (1 - f) + nr[b] * f; c = q + m * d; c = np.array((lambda e: e.interpolate(e.project(Point(c))).coords[0])(SHAPE.buffer(round(d, 4)).exterior)) if d < -.004 else c; return np.array([c[0], c[1], float(bow(*c)) + side * t]), m
    def studs(step, d, rad, h=.7, jit=0., back_=True):
        for l in np.arange(step / 2, L[-1] - step * .3, L[-1] / round(L[-1] / step)):
            for side in ((1, -1) if back_ else (1,)): p, _ = at(l + g.normal(0, jit), d, side); rivet(bits, nail, p + (0, 0, side * .0036), (0, 0, side), rad, h)
    if kind == 'bronze': studs(.075 if st == 'C' else .042, {'C': -.0125, 'A': -.0140, 'B': -.0165}[st], .0040 if st == 'C' else .0034, .7, .006 if st == 'C' else 0)
    if kind == 'iron':
        studs(.050, -.0110, .0046 if st != 'C' else .0050, .8, .004 if st == 'C' else 0)
        for l in [l for l in (np.arange(L[-1] / 18, L[-1], L[-1] / 9) if st != 'B' else np.arange(L[-1] / 26, L[-1], L[-1] / 13)) if min(math.dist(at(l, 0)[0][:2], c) for c in ((.200, .194), (-.200, .194), (0, -.327))) > .030]: q = [at(l, d, s)[0] + (0, 0, s * h) for d, s, h in ((-w - .0015, 1, .0010), (-w + .001, 1, .0052), (-.004, 1, .0056), (.0050, 1, -.0080 if False else -.004), (.0072, 1, -t), (.0050, -1, -.004), (-.004, -1, .0050), (-w * .8, -1, .0040))]; b = [np.array(p) + np.r_[(lambda m: (-m[1], m[0]))(at(l, 0)[1]), 0] * .0125 for p in q]; a = [np.array(p) - np.r_[(lambda m: (-m[1], m[0]))(at(l, 0)[1]), 0] * .0125 for p in q]; sheet(bits, nail if st == 'B' else mt, np.array([a, q, b]))      # clamps over the joints
    if kind == 'spiked':
        studs(.050, -.0125, .0040, .7, .004 if st == 'C' else 0); m_ = [IRON, STEEL, BLACK][i]()
        for l in np.arange(L[-1] / 26, L[-1], L[-1] / 13): p, m = at(l + (g.normal(0, .008) if st == 'C' else 0), .004); p = p - (0, 0, t); d = np.r_[m, g.normal(0, .16) if st == 'C' else 0]; d /= np.linalg.norm(d); tip = p + d * (g.uniform(.030, .046) if st == 'C' else .040); point(bits, m_, p, tip, .0068 if st == 'C' else .0092, 4, .16 if st != 'C' else 0, 1.0); st != 'C' and lathe(bits, nail, [(.0125, -.002), (.0125, .0028), (.0095, .0050)], 10, facing(p, d))
    if kind == 'wide': studs(.036 if st != 'B' else .058, -.0095 if st != 'B' else -.0180, .0042 if st != 'B' else .0036, .75, .003 if st == 'C' else 0); st != 'B' and studs(.036, -.0290, .0036, .7, .003 if st == 'C' else 0, False)
    q = Node(f'shield_rim_{kind}_{look}'); q.add(Node('Rim', r)); bits.groups and q.add(Node('RimBits', bits)); return q
@tiled
def CABLE():
    """Strands of brass laid up into a cable; v goes round it."""
    s = kit._t('#8a6d38', 96, .34, .75, 80, 256).forge(0, 0, .3, .4, 9, 260, '#2b1f12'); Y, X = np.mgrid[0:80, 0:256] + .5; p = (X * 16 / 256 + Y / 80 * 2.2) % 1; q = np.sqrt(np.clip(1 - (2 * p - 1) ** 2, 0, 1)); s.H += 2.2 * q; s.lay('#140d06', np.clip(1 - q * 2.2, 0, 1) * .95, .9, 0); s.lay('#2f2613', cover(s.n(20, 5, oct=5), .30, 1.2) * .5, .7); s.lay(1.35, np.clip(q - .86, 0, 1) * 4); return s
@tiled
def BRONZE():
    s = kit._t('#7a6040', 97, .45, .5).forge(0, 0, .7, .9, 9, 240, '#2b1f12'); s.lay('#33280f' if False else '#2f2616', cover(s.n(20, 5, oct=5), .46, .9) * .65, .75, .2, .02); s.lay('#3f5a4a', cover(s.n(21, 4, oct=4), .16, .5) * .7, .92, .05, .05); return s

# ---------------------------------------------------------------- the emblems, riveted to the middle of the face
MT = {'C': ('#575149', .70, .32), 'A': ('#7e8187', .45, .5), 'B': ('#4b4d54', .42, .5)}
def cast(me, name, v, tris, st, seed, extra=None, den=1500):
    """A forged piece out of one volume."""
    c, r, m = MT[st]
    def paint(s):
        s.m[:] = m; s.forge(*{'C': (.42, .26, 1.0, 1.3, 9, 90, '#2b2520'), 'A': (.30, .035, .4, .8, 9, 200), 'B': (.60, .03, .3, .6, 9, 160, '#1d1d22')}[st]); b = s.full((v.at(v.H, s.P) - v.at(v.soft, s.P)) / .001); s.lay(1.75, np.clip(b * .45 - .12, 0, 1) * .8, .3); s.lay('#0c0907', np.clip(-b * .7, 0, 1) * .85, .9); extra and extra(s)
    bake(me, name, v, tris, c, seed, r, paint, den, False)
def ram(me, st):
    v = Vol((-.112, -.085, -.004), (.112, .100, .075), .00155); Z = float(zf(0, .02)) ; a = np.full(v.sh, -.03, np.float32); b = lambda c, r, k=.010: v.blob(c, r, k, a_[0]); a_ = [a]
    for c, r in (((0, .040, .016), (.031, .026, .024)), ((0, .012, .024), (.023, .034, .024)), ((0, -.030, .032), (.0155, .026, .0195)), ((0, -.052, .034), (.0165, .013, .0165)), ((.019, .020, .018), (.011, .014, .014)), ((-.019, .020, .018), (.011, .014, .014))): a_[0] = b(c, r)
    a = a_[0]; horns = []
    for s in (1, -1):                                    # brow, ear, then the horn: ridged, curling twice
        a = v.limb([(s * .008, .030, .042, .0062), (s * .021, .026, .034, .0058), (s * .027, .016, .024, .0040)], .005, a); a = v.limb([(s * .030, .022, .014, .0065), (s * .050, .010, .017, .0060), (s * .060, -.002, .016, .0022)], .004, a)
        n = 92; t = np.linspace(0, 1, n); th = PI * .80 - t * 2 * PI * 1.42; q = .0415 * (1 - .70 * t); cx, cy = .0600, .0290; h = np.c_[s * (cx + q * np.cos(th)), cy + q * np.sin(th) * 1.05, .017 + .026 * t ** 1.2]; rr = .0135 * (1 - .74 * t) * (1 + .085 * np.sign(np.sin(t * 2 * PI * 21))); horns.append(h); H = v.limb([(*p, r) for p, r in zip(h, rr)], .0016); a = np.maximum(a, H); a = v.limb([(s * .010, .050, .020, .0150), (*h[2], .0125)], .008, a)
        a = -v.limb([(s * .0165, .0135, .0410, .0036), (s * .0205, .0120, .0365, .0030)], .002, -a) if False else a; e = v.blob((s * .0185, .0165, .0345), (.0052, .0040, .0048), .001); a = np.maximum(a, e); q_ = np.full(v.sh, -.03, np.float32); q_ = v.limb([(s * .0055, -.0560, .0490, .0022), (s * .0110, -.0500, .0460, .0020)], .001, q_); a = -hands.smax(-a, q_, .0015)
    q_ = np.full(v.sh, -.03, np.float32); q_ = v.limb([(-.0130, -.0615, .0390, .0016), (0, -.0590, .0510, .0016), (.0130, -.0615, .0390, .0016)], .001, q_); a = -hands.smax(-a, q_, .0015); v.H = gaussian_filter(a, .5); v.soft = gaussian_filter(a, 5.)
    def more(s):                                         # curled wool on the brow
        P = s.P; hh = np.vstack(horns); d, k = cKDTree(hh).query(P); on = np.clip((.0165 - d) / .002, 0, 1) * np.clip((k % 92 - 5) / 4, 0, 1) * ((np.abs(P[:, 0]) > .030) | (P[:, 1] > .052)); w = np.abs(np.sin((k % 92) / 91 * PI * 24)); s.H += s.full(on * 2.0 * w ** .5); s.lay('#0b0806', s.full(on * np.clip(1 - w * 2.4, 0, 1)) * .85, .9); s.lay(1.35, s.full(on * np.clip(w - .8, 0, 1) * 3) * .5)
        for sg in (1, -1):
            q = P - (sg * .0205, .0150, .036); e = np.sqrt((q[:, 0] / 1.) ** 2 + (q[:, 1] * 1.45 - q[:, 0] * sg * .3) ** 2 + (q[:, 2] * .6) ** 2); s.lay('#070504', s.full(np.clip(1 - np.abs(e - .0052) / .0026, 0, 1)) * .95, .9); s.H += s.full(1.8 * np.sqrt(np.clip(1 - (e / .0048) ** 2, 0, 1)) - 1.2 * np.clip(1 - np.abs(e - .0060) / .0022, 0, 1)); s.lay('#070504', s.full(np.clip(1.6 - np.hypot(q[:, 0] / .0014, q[:, 1] / .0009), 0, 1)) * .9)      # eye
            q = np.hypot((P[:, 0] - sg * (.0082 + .25 * (P[:, 1] + .055))) / .8, (P[:, 1] + .0535) / 1.5); s.lay('#060403', s.full(np.clip(1.5 - q / .0021, 0, 1) * (P[:, 2] > .030)) * .95, .95); s.H -= s.full(1.6 * np.clip(1.5 - q / .0021, 0, 1) * (P[:, 2] > .030))      # nostril
            for i_ in range(3): q = np.abs(P[:, 0] - sg * (.0085 + i_ * .0030) - sg * .10 * (P[:, 1] + .02)); l = np.clip(1 - q / .0007, 0, 1) * np.clip((.004 - np.abs(P[:, 1] + .018 + i_ * .004)) / .004 + 1.6, 0, 1) * (P[:, 2] > .03); s.lay('#0b0806', s.full(l) * .7); s.H -= s.full(l * .5)      # the skin's folds along the nose
        q = np.abs(P[:, 1] + .0610 - 1.2 * np.abs(P[:, 0]) * .3); l = np.clip(1.3 - q / .0011, 0, 1) * (P[:, 2] > .028) * (np.abs(P[:, 0]) < .0135); s.lay('#060403', s.full(l) * .95); s.H -= s.full(l * 1.2)
        m = np.clip((P[:, 1] - .030) / .006, 0, 1) * (np.abs(P[:, 0]) < .028) * (P[:, 2] > .018); c = np.array([(x, y) for x in np.arange(-.026, .027, .0088) for y in np.arange(.034, .068, .0088)]); c = c + np.random.default_rng(4).normal(0, .0011, c.shape); d, k = cKDTree(c).query(P[:, :2]); s.H += s.full(m * .9 * np.sin(d * 2 * PI / .0030 + np.arctan2(P[:, 1] - c[k, 1], P[:, 0] - c[k, 0]))); s.lay('#0c0907', s.full(m * np.clip(-np.sin(d * 2 * PI / .0030 + np.arctan2(P[:, 1] - c[k, 1], P[:, 0] - c[k, 0])), 0, 1)) * .5)
    tmp = new(); cast(tmp, 'ram_' + st.lower(), v, 5200, st, 121, more); lift(me, tmp, Z - .004)
    if st == 'B':
        for s in (1, -1): t = .075; th = PI * .80 - t * 2 * PI * 1.42; q = .0415 * (1 - .70 * t); ring(me, BRASS(), .0135, .0022, 0, facing(np.array([s * (.060 + q * math.cos(th)), .029 + q * math.sin(th) * 1.05, .0185 + Z - .004]), np.array([s * math.sin(th), -math.cos(th), .15])), 16, 6)
    setting(me, st, .0095, M(T(0, .0470, Z + .0355), Rx(72)))
def lift(me, src, z):
    for mt, g in src.groups.items(): q = me._g(mt); q[0].extend(list(np.asarray(g[0], float) + (0, 0, z))); q[1].extend(g[1])
def daggers(me, st):
    """Two arming swords crossed behind a boss."""
    Z = float(zf(0, 0)); b = new(); bl = {'C': '#5d564d', 'A': '#8a8d93', 'B': '#6b6d74'}[st]; k = {'C': 1., 'A': 1., 'B': 1.}[st]; mt = {'C': IRON, 'A': DARK, 'B': BLACK}[st](); fit = {'C': IRON, 'A': STEEL, 'B': BRASS}[st]()
    P = shape([(-.0125, -.030), (.0125, -.030)], [(.0125, -.030), (.0112, .060), (.0092, .150), (0, .190)], [(0, .190), (-.0092, .150), (-.0112, .060), (-.0125, -.030)])
    def paint(s, X, Y, D):
        s.forge(*{'C': (.40, .42, 1.1, 1.2, 9, 160, '#2b2520'), 'A': (.18, .06, .3, .7, 9, 380), 'B': (.40, .04, .2, .6, 9, 300)}[st], ang=1.4); ground(s, D, .0040, '#b6b9bf' if st != 'C' else '#8b867e', .4 if st == 'C' else .08, 0); f = np.where(Y < .115, np.abs(X), 1); s.H -= .55 * np.clip(1 - (f / .0036) ** 2, 0, 1); s.lay('#15110f', np.clip(1 - np.abs(f - .0036) / .0009, 0, 1) * .7, .8); st == 'B' and inlaid(s, np.where(Y < .115, dist(mark(0, .02, .003, 0), X, Y) if False else np.abs(np.abs(X) - .0056), 1), .0010)
    for a, z in ((38, .0155), (-38, .0075)):
        m = M(T(0, .018, Z + z), Rz(a)); plate(me, 'sword_' + st.lower(), P, lambda x, y, d: np.minimum(.0034, .0004 + d * .5), paint, m, base=bl, seed=131, res=1500, step=.0045, inner=2.6, rough=.4)
        g = M(m, T(0, -.030, 0)); bbox(me, fit, (.074, .0092, .0110), g, .25); [me.ellipsoid(fit, .0066, .0066, .0066, 8, 6, M(g, T(x, 0, 0))) for x in (-.038, .038)]; q = M(g, T(0, -.030, 0)); lathe(me, BOGOAK(), [(.0070, -.028), (.0084, 0), (.0072, .028)], 10, q); wrap(hands._Placed(me, q), {'C': RAG, 'A': STRIP, 'B': BLACKSTRIP}[st](), -.027, .027, lambda t: .0080, .0085, .0014, 10, .03); lathe(me, fit, [(.0001, -.0165), (.0060, -.0160), (.0125, -.0085), (.0130, -.002), (.0085, .0050), (.0070, .0070)], 12, M(q, T(0, -.034, 0)))
    q = M(T(0, .018, Z), Rx(90)); lathe(me, mt, [(.0400, -.004), (.0400, .0030), (.0370, .0050), (.0300, .0190), (.0240, .0245), (.0130, .0275), (.0001, .0280)], 20, q); st != 'C' and ring(me, fit, .0385, .0024, .0050, q, 24, 6); [rivet(me, fit, (.0335 * math.cos(a), .018 + .0335 * math.sin(a), Z + .0125), (math.cos(a) * .6, math.sin(a) * .6, 1), .0034) for a in np.arange(8) * PI / 4 + PI / 8]; setting(me, st, .0110, M(T(0, .018, Z + .0268), Rx(90)))
def looking(me, st):
    """A round of polished steel in a riveted ring."""
    Z = float(zf(0, 0)); mt = {'C': IRON, 'A': DARK, 'B': BLACK}[st](); fit = {'C': IRON, 'A': STEEL, 'B': BRASS}[st](); q = M(T(0, .0, Z - .003), Rx(90)); R = .070; k = 'mirror_' + st.lower()
    s = Srf(300, 300, {'C': '#83827f', 'A': '#a3a8ae', 'B': '#9ba1aa'}[st], 141, 2000, {'C': .34, 'A': .13, 'B': .10}[st], .85, False); Y, X = np.mgrid[0:300, 0:300] / 150 - 1; r = np.hypot(X, Y); a = np.arctan2(Y, X); s.tone(.10 * np.sin(a * 2 + .9) + .05 * np.sin(a * 5) + .05 * s.n(1, 18)); s.lay('#d5dade', np.exp(-((Y - X * .6 + .22) / .16) ** 2) * .45); s.lay('#c3c8cd', np.exp(-((Y - X * .6 - .22) / .06) ** 2) * .35); s.lay('#2b2a2b', np.clip((r - .72) / .30, 0, 1) ** 2 * .75, .5); l = s.lines(260 if st == 'C' else 90, 9, .4, 1.5, 3); s.c *= (1 + .4 * l)[..., None]; s.r += .2 * l
    if st == 'C': s.lay('#1c1512', cover(s.n(4, 7, oct=5) + .8 * r, .34, .5) * .75, .85, .2)
    if st == 'A': s.lay('#2a2624', cover(s.n(4, 5, oct=5) + 1.6 * r, .14, .6) * .6, .8, .3)
    if st == 'B': engraved(s, np.abs(r - .86) * .07, .0010, .4); engraved(s, np.abs((a * 24 / PI) % 1 - .5) * .010 + (np.abs(r - .915) > .035) * 1., .0011, .4)
    m = dressed('fine_' + k, s); n = 40
    for i in range(6):
        r0, r1 = R * math.sin(i / 6 * PI / 2), R * math.sin((i + 1) / 6 * PI / 2); h = lambda r: .0150 * (1 - (r / R) ** 2) + .0100
        for j in range(n): A, B = 2 * PI * j / n, 2 * PI * (j + 1) / n; p = [(r0, A), (r1, A), (r1, B), (r0, B)]; V = [(r * math.cos(x), r * math.sin(x), Z + h(r)) for r, x in p]; U = [(.5 + r / R * .5 * math.cos(x), .5 - r / R * .5 * math.sin(x)) for r, x in p]; me.tri(m, V[0], V[1], V[2], U[0], U[1], U[2]) if i == 0 else me.quad(m, *V, *U)
    lathe(me, mt, [(.0900, -.004), (.0905, .0050), (.0870, .0095), (.0830, .0125), (.0760, .0150), (.0700, .0160), (.0680, .0120)], 36, q)
    if st == 'C': [me.tube(IRON(), [(math.cos(a) * .0790, math.sin(a) * .0790, Z + .008), (math.cos(a) * .0760, math.sin(a) * .0760, Z + .0165), (math.cos(a) * .0640, math.sin(a) * .0640, Z + .0170)], [.0042, .0040, .0020], 5) for a in np.arange(6) * PI / 3 + .3]
    else:
        ring(me, fit, .0705, .0024, .0165, q, 40, 6); ring(me, fit, .0880, .0024, .0092, q, 40, 6) if st == 'A' else ring(me, WIRE(), .0880, .0030, .0092, q, 40, 6)
        for a in np.arange(12) * PI / 6: rivet(me, fit, (.0795 * math.cos(a), .0795 * math.sin(a), Z + .0108), (0, 0, 1), .0042 if a % (PI / 2) > .01 or st == 'A' else .0050)
    if st == 'B':                                        # leaves at the four quarters
        F = foil(0, .100, .0110, 3, 90).union(shapely.box(-.009, .080, .009, .098)); pt = lambda s, X, Y, D: (s.forge(.55, .04, .3, .6, 9, 200, '#1d1d22'), inlaid(s, np.abs(D - .0036), .0015), arris(s, D, .0013, .7)); [plate(me, 'leaf_b', F, lambda x, y, d: np.minimum(.0050, .001 + d * .6), pt, M(T(0, 0, Z + .0010), Rz(a)), base='#4b4d54', seed=143, res=1500, step=.0036) for a in (0, 90, 180, 270)]
    setting(me, st, .0092, M(T(0, .0795, Z + .0120), Rx(90)))
def castle(me, st):
    """A tower beaten up out of a plate, as on a town's seal."""
    Z = float(zf(0, 0)); w = .058; bat = lambda x0, x1, y, n, h: [(x0 + (x1 - x0) * (i + (j > 1)) / n if False else 0, 0) for i in range(0) for j in range(0)]
    def merlons(x0, x1, y, n, h): return unary_union([shapely.box(x0 + (x1 - x0) * (2 * i) / (2 * n - 1), y - .001, x0 + (x1 - x0) * (2 * i + 1) / (2 * n - 1), y + h) for i in range(n)])
    body = unary_union([shapely.box(-.042, -.066, .042, .034), merlons(-.042, .042, .034, 4, .011), shapely.box(-.019, .030, .019, .078), merlons(-.024, .024, .084, 3, .013), shapely.box(-.024, .076, .024, .0845)] + [u for s in (1, -1) for u in (shapely.box(min(s * .036, s * .064), -.066, max(s * .036, s * .064), .046), shapely.box(min(s * .032, s * .068), .044, max(s * .032, s * .068), .0535), merlons(min(s * .032, s * .068), max(s * .032, s * .068), .053, 3, .013))] + [shapely.box(-.074, -.080, .074, -.064)])
    gate = shapely.box(-.0165, -.066, .0165, -.030).union(Point(0, -.030).buffer(.0165)); win = [LineString([(s * .050, .006), (s * .050, .024)]).buffer(.0036) for s in (1, -1)] + [LineString([(0, .050), (0, .064)]).buffer(.0036)]
    def paint(s, X, Y, D):
        s.forge(*{'C': (.42, .24, 1.0, 1.4, 9, 140, '#2b2520'), 'A': (.30, .035, .3, .8, 9, 300), 'B': (.60, .05, .3, .6, 9, 220, '#1d1d22')}[st]); cy = .0096; row = np.floor((Y + .2) / cy); fx = ((X + .2) / .0205 + .5 * (row % 2)) % 1; e = np.minimum(np.abs((Y + .2) / cy % 1 - .5) * -cy + cy / 2, (.5 - np.abs(fx - .5)) * .0205); tw = (np.abs(X) > .036) & (Y > -.064); ct = (np.abs(X) < .019) & (Y > .030); s.H += 3.2 * tw * np.sqrt(np.clip(1 - ((np.abs(X) - .050) / .0165) ** 2, 0, 1)) + 3.2 * ct * np.sqrt(np.clip(1 - (X / .0205) ** 2, 0, 1)); j = (row * 37 + np.floor((X + .2) / .0205 + .5 * (row % 2))).astype(int); s.tone(np.random.default_rng(3).uniform(-.16, .12, 900)[j % 900]); e = e + .0004 * s.n(40, 2); s.H += .55 * np.clip(e / .0012, 0, 1); s.lay('#0b0806', np.clip(1.25 - e / .0008, 0, 1) * .62, .9); s.lay('#0b0806', cover(s.n(41, 16), .4, 1.4) * .45)
        for y0, y1 in ((.0445, .0530), (.0765, .0842), (-.0795, -.0645)): b = np.minimum(Y - y0, y1 - Y); k = (b > 0) & ((np.abs(X) > .031) if y0 < .06 and y0 > 0 else True); s.H = np.where(k, 3.6 + .8 * np.clip(b / .002, 0, 1), s.H); s.lay(1.25, np.clip(1 - np.abs(b - .0012) / .001, 0, 1) * k * .5); st == 'B' and inlaid(s, np.where(k, np.abs(b - (y1 - y0) / 2), 1), .0022)
        for q in [gate] + win: d = sdp(q, X, Y); s.H = np.where(d > 0, -2.4, s.H); s.lay('#080504', np.clip(d / .0006 + .5, 0, 1) * .92, .9, .1); s.lay(1.5, np.clip(1 - np.abs(d + .0018) / .0014, 0, 1) * .6); st == 'B' and inlaid(s, np.abs(d + .0030), .0016)
        d = sdp(gate, X, Y); bars = np.minimum(np.abs((X / .0082 + .5) % 1 - .5) * .0082, np.abs((Y / .0100) % 1 - .5) * .0100); k = (d > .001) * np.clip(1.6 - bars / .0010, 0, 1); s.H += 1.6 * k; s.lay('#5d5e63' if st != 'C' else '#5a3a28', k * .9, .5, .4); arris(s, D, .0014, .8)
    plate(me, 'castle_' + st.lower(), body, lambda x, y, d: np.minimum(.0105, .0040 + d * .9), paint, M(T(0, 0, Z + .0005), S(1.18, 1.18, 1)), base=MT[st][0], seed=151, res=1500, step=.0050, inner=2.6, rough=MT[st][1], met=MT[st][2], depth=1.5)
    fit = {'C': IRON, 'A': STEEL, 'B': BRASS}[st](); [rivet(me, fit, (x * 1.18, -.0722 * 1.18, Z + .0105), (0, 0, 1), .0044) for x in (-.066, -.022, .022, .066)]; setting(me, st, .0092, M(T(0, -.004 * 1.18, Z + .0108), Rx(90)))
EMBLEM = {'bash': ram, 'parry': daggers, 'reflect': looking, 'bulwark': castle}
def emblem(kind, st):
    me = new(); me.name = 'Emblem'; EMBLEM[kind](me, st); k = {'bash': 1.22, 'parry': 1.20, 'reflect': 1.08, 'bulwark': 1.12}[kind]; Z = float(zf(0, 0)); at = lambda v: np.asarray(v, float) * k + (0, 0, Z * (1 - k))     # big enough to read from the hand
    for g in me.groups.values(): g[0][:] = list(at(np.array(g[0])))
    me.sockets = [(n, r * k, M(T(*at(np.asarray(m)[:3, 3])), np.block([[np.asarray(m)[:3, :3], np.zeros((3, 1))], [np.zeros((1, 3)), np.ones((1, 1))]]))) for n, r, m in me.sockets]
    r = Node(f'shield_emblem_{kind}'); r.add(Node('Emblem', me)); r.sockets = me.sockets; return r
