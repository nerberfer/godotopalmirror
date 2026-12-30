"""Kit for held gear: painted plates (blades), turned parts, wraps, gems. Metres, +Y up the haft, blade toward +X.
A surface (Srf) is painted as colour, relief in mm, roughness and metal together, so what is cut in is also dark, dull and
catches the light. Needs numpy, scipy, shapely, Pillow."""
import sys, os, math
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'models'))
import numpy as np, shapely
from PIL import Image, ImageDraw
from shapely.geometry import Polygon, LineString, Point
from shapely.ops import unary_union
from scipy.ndimage import gaussian_filter, distance_transform_edt
from scipy.spatial import Delaunay, cKDTree
import glb_kit
from glb_kit import Material, Mesh, Node, T, S, Rx, Ry, Rz, M, xf, write_glb, to_img
PX = glb_kit.PX_PER_M = 1400.0        # texels a metre on turned parts; plates have their own
PI = math.pi
def rgb(h): h = h.lstrip('#'); return np.array([int(h[i:i+2], 16) for i in (0, 2, 4)], float)
def mix(a, b, t): t = np.clip(t, 0, 1)[..., None]; return np.asarray(a, float) * (1 - t) + np.asarray(b, float) * t
def fbm(h, w, seed, feat=12, an=(1, 1), wrap=True, oct=3):
    r = np.random.default_rng(seed); out = np.zeros((h, w)); amp = 1
    for o in range(oct):
        n = gaussian_filter(r.normal(size=(h, w)), (feat * an[0] / 2 ** o, feat * an[1] / 2 ** o), mode='wrap' if wrap else 'reflect')
        out += amp * n / (n.std() + 1e-9); amp *= .55
    return out / out.std()
def cover(f, frac, soft=.5):
    """The highest `frac` of a noise field, 0..1, with an edge `soft` wide."""
    return np.clip((f - np.quantile(f, 1 - min(max(frac, 0), 1))) / soft + .5, 0, 1)

# ---------- surfaces
class Srf:
    def __init__(s, h, w, base, seed, px=PX, rough=.5, metal=.4, wrap=True):
        s.hw = (h, w); s.u = px / 1000; s.seed = seed; s.wrap = wrap; s.c = np.ones((h, w, 3)) * rgb(base); s.H = np.zeros((h, w)); s.r = np.full((h, w), float(rough)); s.m = np.full((h, w), float(metal))
    def n(s, i, mm, an=(1, 1), oct=3): return fbm(*s.hw, s.seed * 97 + i, max(mm * s.u, .6), an, s.wrap, oct)
    def tone(s, f): s.c = s.c * (1 + f)[..., None]
    def lay(s, col, k, rough=None, metal=None, up=0.):
        """Colour (or the colour under it, scaled, if a number) over the share k; up: mm it stands proud."""
        k = np.clip(k, 0, 1); s.c = mix(s.c, rgb(col) if isinstance(col, str) else (s.c * col if np.isscalar(col) else col), k); s.H = s.H + up * k
        if rough is not None: s.r = s.r * (1 - k) + rough * k
        if metal is not None: s.m = s.m * (1 - k) + metal * k
    def cells(s, mm, i=0):
        """Distance (in cells) to the nearest and next nearest of points strewn mm apart, and which it is."""
        h, w = s.hw; q = mm * s.u; ny, nx = max(int(round(h / q)), 1), max(int(round(w / q)), 1); g = np.random.default_rng(s.seed * 31 + i)
        y, x = np.mgrid[0:ny, 0:nx]; p = np.c_[((y + g.uniform(.1, .9, y.shape)) * h / ny).ravel(), ((x + g.uniform(.1, .9, x.shape)) * w / nx).ravel()]
        Y, X = np.mgrid[0:h, 0:w]; d, j = cKDTree(p, boxsize=(h, w) if s.wrap else None).query(np.c_[Y.ravel() + .5 * (not s.wrap), X.ravel()] % ((h, w) if s.wrap else (1e9, 1e9)), k=2); return d[:, 0].reshape(h, w) / q, d[:, 1].reshape(h, w) / q, j[:, 0].reshape(h, w)
    def lines(s, n, length, ang=0., spread=.2, i=0, width=1):
        """Scratches: n strokes about ang (rad from the x axis), 0..1."""
        h, w = s.hw; im = Image.new('L', (w * 2, h * 2)); d = ImageDraw.Draw(im); g = np.random.default_rng(s.seed * 13 + i)
        for _ in range(n):
            x, y = g.uniform(0, w * 2), g.uniform(0, h * 2); a = ang + g.normal(0, spread); L = length * s.u * g.uniform(.3, 1.4); dx, dy = math.cos(a) * L, math.sin(a) * L; v = int(g.uniform(70, 255)); b = g.normal(0, .06) * L
            for ox in ((-2 * w, 0, 2 * w) if s.wrap else (0,)):
                for oy in ((-2 * h, 0, 2 * h) if s.wrap else (0,)): d.line([(x - dx + ox, y - dy + oy), (x + ox - dy / L * b, y + oy + dx / L * b), (x + dx + ox, y + dy + oy)], fill=v, width=width)
        return np.asarray(im.resize((w, h), Image.BOX), float) / 255
    # -- iron and steel
    def forge(s, scale=.5, rust=.15, pits=.3, hammer=1., marks=9., scr=260, dark='#25252a', ang=.3):
        """Hammered, scaled, pitted, rusted, scratched: in that order, as it happened."""
        g = np.random.default_rng(s.seed); d1, d2, j = s.cells(marks); s.H += hammer * .42 * d1 ** 2; s.tone(g.uniform(-.09, .09, j.max() + 1)[j] * min(hammer, 1) + .05 * s.n(0, 10) + .03 * s.n(1, .8))
        k = cover(s.n(2, 5, oct=5) + .5 * s.n(3, 14), scale, .55); s.lay(dark, k * .52, .70, .28, .06)                                            # what is left of the black forge scale
        s.lay(.80, cover(s.n(2, 5, oct=5) + .5 * s.n(3, 14), scale + .035, .2) * (1 - k) * .6)
        z = cover(s.n(4, 7), .45, 1.2); p = cover(s.n(5, .55, oct=2), .10 * pits, .5) * z; s.lay('#17110e', p * .75, .9, .1, -.22); q = cover(s.n(6, 1.3, oct=2), .07 * pits, .4) * z; s.lay('#2a1b13', q * .7, .92, .1, -.26)
        if rust > 0:
            f = s.n(7, 6, oct=5) + .55 * s.n(8, 1.4); a = cover(f, rust * 1.35, .9); b = cover(f, rust * .55, .7); t = s.n(9, .7, oct=2)
            s.lay(mix(np.ones((*s.hw, 3)) * rgb('#4a2f21'), rgb('#6c452b'), .4 + .3 * t), a * .8, .92, .06, .04); s.lay(mix(np.ones((*s.hw, 3)) * rgb('#2f1c14'), rgb('#4f2e1e'), .35 + .35 * t), b * .85, .97, .0, .12); s.H += b * .06 * t
        l = s.lines(int(scr * s.hw[0] * s.hw[1] / 65536), 9, ang, .5, 1); s.c = s.c * (1 + .55 * l)[..., None] + 14 * l[..., None]; s.r -= .12 * l; s.H -= .05 * l; return s
    def finish(s, depth=1.7, ao=.55):
        """Grime in what is low, wear on what is high; then the three maps."""
        H = s.H; mode = 'wrap' if s.wrap else 'nearest'; lo = H - gaussian_filter(H, 1.6 * s.u, mode=mode); lo2 = H - gaussian_filter(H, .6 * s.u, mode=mode)
        c = s.c * (1 + np.clip(lo * ao * 3 + lo2 * ao * 4, -.55, .28))[..., None]; r = np.clip(s.r - np.clip(lo * .5, -.2, .12), .12, 1)
        gx, gy = (np.gradient(H, axis=1), np.gradient(H, axis=0)) if not s.wrap else ((np.roll(H, -1, 1) - np.roll(H, 1, 1)) / 2, (np.roll(H, -1, 0) - np.roll(H, 1, 0)) / 2)
        n = np.dstack([-gx * s.u * depth, gy * s.u * depth, np.ones(s.hw)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
        return [_jpg(a) for a in (c, np.dstack([np.full(s.hw, 255.), r * 255, np.clip(s.m, 0, 1) * 255]), n * 127.5 + 127.5)]
def _jpg(a): im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGB'); im.as_jpeg = True; return im
def dressed(name, s, shared=False, em=0., depth=1.7, ao=.55):
    c, orm, nrm = s.finish(depth, ao); m = Material(name, c, rough=float(s.r.mean()), metal=float(s.m.mean())); m.orm_img, m.normal_img, m.shared = orm, nrm, shared
    if em: m.emissive = (em,) * 3; m.emissive_tex = True
    return m

# ---------- the tiled materials (256 px = 18 cm), exported once in materials.glb and shared by every part, by name
_m = {}; SHARED = {}
def tiled(fn):
    SHARED[fn.__name__] = fn
    def get():
        if fn.__name__ not in _m: _m[fn.__name__] = dressed('fine_' + fn.__name__.lower(), fn(), True)
        return _m[fn.__name__]
    get.__name__ = fn.__name__; return get
def _t(base, seed, rough=.5, metal=.4, h=256, w=256): return Srf(h, w, base, seed, PX, rough, metal)
@tiled
def STEEL(): return _t('#8d9096', 3, .34, .55).forge(.16, .05, .3, .7, 8, 420)
@tiled
def DARK(): return _t('#66686d', 5, .42, .5).forge(.50, .10, .5, 1., 8, 300)
@tiled
def PLATE():
    """Armour, scoured with sand and vinegar."""
    return _t('#83868c', 13, .42, .5).forge(.22, .05, .14, .8, 11, 420)
@tiled
def DARKPLATE(): return _t('#54575d', 15, .48, .5).forge(.42, .06, .2, .8, 11, 320)
@tiled
def BLACK(): return _t('#47494f', 7, .40, .5).forge(.62, .04, .3, .7, 8, 260, '#1d1d22')
@tiled
def IRON(): return _t('#575149', 9, .70, .3).forge(.45, .55, 1.1, 1.5, 8, 120, '#2b2520')
@tiled
def BRASS():
    s = _t('#8a6d38', 11, .38, .55); s.forge(.0, 0, .5, .5, 6, 300, '#33260f'); k = cover(s.n(20, 4, oct=5), .42, .9); s.lay('#3f351d', k * .7, .75, .2, .02); s.lay('#3c4a38', cover(s.n(21, 3, oct=4), .08, .5) * .6, .9, .05); return s
def _wood(base, dark, seed, rough=.72, split=5, dirt=.35):
    """Split along the grain and shaved with a knife: rings, pores, long checks."""
    s = _t(base, seed, rough, 0.); h, w = s.hw; Y, X = np.mgrid[0:h, 0:w]; x = X + 5 * s.n(1, 9, (3, 1)) + 1.6 * s.n(2, 3, (5, 1)); g = .5 + .5 * np.sin(x * 2 * PI * 18 / w); g2 = s.n(3, .5, (16, 1), 2)
    s.lay(dark, .75 * g ** 2 * np.clip(.75 + .4 * s.n(4, 10, (2, 1)), 0, 1), None, None, -.09); s.tone(.10 * g2 + .07 * s.n(5, 8)); s.H += .05 * g2
    f = fbm(h, w, seed + 60, 26, (3, 1), True, 1); s.H += .28 * np.abs(f % .9 - .45); s.lay('#19110b', s.lines(split, 34, PI / 2, .03, 6, 3) ** .6 * .9, .9, 0, -.5); s.lay('#19110b', s.lines(130, 5, PI / 2, .04, 7) * .6, .85, 0, -.12)
    s.lay('#1b140e', cover(s.n(8, 9, oct=5), dirt, 1.3) * .5, .85); return s
@tiled
def ASH(): return _wood('#6b5945', '#3b2a1e', 31)
@tiled
def BOGOAK(): return _wood('#493a2f', '#1f1611', 33, .55, 3, .3)
@tiled
def DRIFT(): return _wood('#6d6152', '#352a20', 35, .85, 16, .5)
def _hide(base, seed, rough=.62):
    s = _t(base, seed, rough, 0.); d1, d2, j = s.cells(1.7); e = np.clip((d2 - d1) * 3, 0, 1); s.H += .13 * e; s.lay(.6, 1 - e, .85); a1, a2, _ = s.cells(7, 1); s.lay(.6, np.clip(1 - (a2 - a1) * 9, 0, 1) * cover(s.n(9, 9), .45, 1.) * .7, .9, 0, -.12)
    s.tone(.12 * s.n(1, 7) + .05 * s.n(2, .7)); s.lay(1.5, cover(s.n(3, 6, oct=5), .22, 1.) * .45, .45); s.lay('#140e0a', cover(s.n(4, 8), .3, 1.4) * .45); return s
@tiled
def LEATHER(): return _hide('#473226', 41)
@tiled
def BLACKLEATHER(): return _hide('#33261d', 47, .55)
def _strip(base, seed, rough, woven=False):
    """A strip wound round a grip: v runs 0..1 across it, its edges rubbed and dark."""
    s = _t(base, seed, rough, 0., 64, 512); h, w = s.hw; Y, X = np.mgrid[0:h, 0:w]; v = (Y + .5) / h
    if woven: s.H += .10 * np.sin(X * 2 * PI / 4) * np.sin(Y * 2 * PI / 6.4) + .05 * s.n(1, .6); s.tone(.13 * np.sin(X * 2 * PI / 4) * np.sin(Y * 2 * PI / 6.4) + .10 * s.n(2, 5)); s.lay('#1d1712', cover(s.n(3, 6, oct=5), .35, 1.) * .55); s.lay(.4, s.lines(26, 6, 0, .5, 3) * .8, None, None, -.2)
    else:
        d1, d2, j = s.cells(2.0); e = np.clip((d2 - d1) * 3, 0, 1); s.H += .10 * e; s.lay(.65, 1 - e, .85); s.tone(.13 * s.n(1, 8) + .05 * s.n(2, .7)); s.lay(.45, s.lines(70, 3.5, PI / 2, .35, 3) * .9, .9, 0, -.22); s.lay(1.45, np.exp(-((v - .55) / .22) ** 2) * cover(s.n(4, 6), .55, 1.2) * .45, .42)
    k = np.clip((v - .80) / .20, 0, 1) + np.clip((.10 - v) / .10, 0, 1); s.lay('#0f0a07', k * .75, .9, 0, -.25); s.lay(1.5, np.exp(-((v - .14) / .05) ** 2) * .6, .5); return s
@tiled
def STRIP(): return _strip('#4a3427', 43, .6)
@tiled
def BLACKSTRIP(): return _strip('#362820', 45, .55)
@tiled
def RAG(): return _strip('#6a5d49', 49, .95, True)
def _twist(base, seed, rough, metal, dark, n=20):
    s = _t(base, seed, rough, metal, 128, 128); h, w = s.hw; Y, X = np.mgrid[0:h, 0:w]; q = np.abs(np.sin((X + Y) * PI * n / 128)); s.H += .55 * q; s.lay(dark, (1 - q) ** 1.5 * .95, .9); s.tone(.10 * s.n(1, 4) + .08 * s.n(2, .7)); return s
@tiled
def CORD(): return _twist('#83705a', 51, .95, 0, '#1f1710')
@tiled
def WIRE(): return _twist('#8f7140', 53, .38, .6, '#1e160a', 24)
@tiled
def IRONWIRE(): return _twist('#777a80', 55, .4, .55, '#17171a', 24)
def _bone(seed):
    s = _t('#968c76', seed, .55, 0.); s.tone(.07 * s.n(1, 9) + .05 * s.n(2, .8, (6, 1))); s.lay('#5c472f', cover(s.n(3, 9, oct=5), .30, 1.3) * .65); s.lay('#2f2115', s.lines(60, 14, PI / 2, .05, 4) * .85, .8, 0, -.2); s.lay('#2f2115', cover(s.n(5, .5, (3, 1), 1), .025, .4) * .7, .85, 0, -.2); return s
@tiled
def BONE(): return _bone(21)
@tiled
def CARVEDBONE():
    """Ring and dot between cut lines, black with old wax: what every medieval bone handle has on it. Repeats every 45.7 mm."""
    s = _bone(23); h, w = s.hw; Y, X = np.mgrid[0:h, 0:w] + .5; y = Y % 64; ink = np.zeros((h, w))
    for a in (3, 7, 57, 61): ink = np.maximum(ink, np.clip(1.4 - np.abs(y - a), 0, 1))
    for oy, ox in ((22, 0), (43, 14.2)):
        x = (X + ox) % 28.444 - 14.222; d = np.hypot(x, y - oy); ink = np.maximum(ink, np.maximum(np.clip(1.5 - np.abs(d - 8), 0, 1), np.maximum(np.clip(1.4 - np.abs(d - 4.4), 0, 1) * .9, np.clip(2.6 - d, 0, 1))))
    s.lay('#20160e', ink * .9, .85, 0, -.45); return s
@tiled
def CARVEDOAK():
    """Bog oak cut in a lozenge net, a brass pin where the cuts cross."""
    s = _wood('#4d3d31', '#241a14', 37, .55, 2, .2); h, w = s.hw; Y, X = np.mgrid[0:h, 0:w] + .5; p = 256 / 12; a = np.abs(((X + Y * .5) / p) % 1 - .5) * p; b = np.abs(((X - Y * .5) / p) % 1 - .5) * p; d = np.minimum(p / 2 - a, p / 2 - b) * .9; s.H += np.clip(d / 6, 0, 1) * .55; s.lay('#100b08', np.clip(1.7 - d, 0, 1) * .9, .9, 0, -.3); return s
@tiled
def QUARTZ():
    """Smoky and flawed: clouds, and a few planes where it has cracked inside."""
    s = _t('#64798a', 71, .14, .1); s.lay('#1c2832', cover(s.n(1, 13, (2.5, 1)), .5, 2.2) * .8); d1, d2, j = s.cells(30, 2); g = np.random.default_rng(3).uniform(-.22, .22, j.max() + 1); s.tone(g[j]); s.H += .9 * d1 * (.5 + g[j]); s.lay('#a9bbc2', np.clip(1 - (d2 - d1) * 16, 0, 1) * .35, .3)
    s.lay('#c3d0d4', np.clip(1 - np.abs(s.n(4, 8, (1.6, 1), 4)) * 11, 0, 1) * cover(s.n(5, 12), .4, 1) * .5, .4); s.lay('#d5dfe0', s.lines(46, 5, PI / 2, .5, 3) * .4, .3); return s

# ---------- curves
def cr(pts, n=10):
    p = np.asarray(pts, float)
    if len(p) < 3: return p
    q = np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(q) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = q[i - 1:i + 3]; out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.vstack([out, p[-1]])
def shape(*chunks, holes=()):
    """Outline of smooth chunks meeting at corners."""
    p = Polygon(np.vstack([cr(c) for c in chunks])).buffer(0)
    p = max(p.geoms, key=lambda g: g.area) if p.geom_type != 'Polygon' else p
    for h in holes: p = p.difference(h)
    return p if p.geom_type == 'Polygon' else max(p.geoms, key=lambda g: g.area)
def ribbon(center, wl, wr, n=14):
    """Outline along a centre line; wl/wr widths to its left and right at the control points."""
    c = cr(center, n); t = np.gradient(c, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]; nl = np.c_[-t[:, 1], t[:, 0]]
    k = np.linspace(0, 1, len(c)); kk = np.linspace(0, 1, len(wl))
    from scipy.interpolate import PchipInterpolator as P
    L = c + nl * P(kk, wl)(k)[:, None]; R = c - nl * P(kk, wr)(k)[:, None]
    return L, R, c
def dist(line, x, y): return shapely.distance(line if hasattr(line, 'geom_type') else LineString(line), shapely.points(np.asarray(x), np.asarray(y)))
def resamp(ring, step):
    """Points every `step` along a ring, its corners kept."""
    p = np.asarray(ring.coords)[:-1]; p = p[np.linalg.norm(p - np.roll(p, 1, 0), axis=1) > 1e-6]; u = p - np.roll(p, 1, 0); v = np.roll(p, -1, 0) - p
    turn = np.abs(np.arctan2(u[:, 0] * v[:, 1] - u[:, 1] * v[:, 0], (u * v).sum(1))); c = np.flatnonzero(turn > math.radians(24))
    if len(c) < 1: L = ring.length; n = max(int(L / step), 6); return np.array([ring.interpolate(i / n, True).coords[0] for i in range(n)])
    out = []; n = len(p)
    for i, s in enumerate(c):
        e = c[(i + 1) % len(c)]; e = e if e > s else e + n; seg = p[np.arange(s, e + 1) % n]; l = LineString(seg); m = max(int(round(l.length / step)), 1); out += [l.interpolate(j / m, True).coords[0] for j in range(m)]
    return np.array(out)

# ---------- painted plate
def plate(me, name, poly, h, paint, m=np.eye(4), base='#73767c', seed=1, res=1600, step=.0032, inner=2.2, ridges=(), rough=.5, met=.45, pts=None, depth=1.7):
    """A flat piece from its outline: h(x, y, d) half its thickness, d in from the edge; paint(s, X, Y, D) works its surface."""
    x0, y0, x1, y1 = poly.bounds; x0 -= .004; y0 -= .004; x1 += .004; y1 += .004
    W, H = int((x1 - x0) * res) + 1, int((y1 - y0) * res) + 1; key = (name, W, H)
    X, Y = np.meshgrid(x0 + (np.arange(W) + .5) / res, y1 - (np.arange(H) + .5) / res)
    if key not in _m:
        inside = shapely.contains_xy(poly, X, Y); D = dist(poly.boundary, X, Y) * inside; s = Srf(H, W, base, seed, res, rough, met, False); paint(s, X, Y, D)
        ix = distance_transform_edt(~inside, return_indices=True)[1]
        for a in 'cHrm': setattr(s, a, getattr(s, a)[ix[0], ix[1]])
        _m[key] = dressed('fine_' + name, s, depth=depth)
    mt = _m[key]
    rings = [resamp(r, step * 1.45) for r in [poly.exterior, *poly.interiors]]; keep = list(rings); lines = [np.asarray(q) for q in (pts or [])]
    for d in ridges:
        g = poly.buffer(-d)
        for p in getattr(g, 'geoms', [g]):
            if not p.is_empty: lines += [resamp(q, step * 1.45) for q in [p.exterior, *p.interiors]]
    lines = [q[shapely.contains_xy(poly.buffer(-step * .45), q[:, 0], q[:, 1])] for q in lines]
    step *= 1.45; s = step * inner; gx, gy = np.meshgrid(np.arange(x0, x1, s), np.arange(y0, y1, s * .866)); gx = gx + (np.arange(gx.shape[0]) % 2)[:, None] * s / 2
    g = np.c_[gx.ravel(), gy.ravel()]; g = g[shapely.contains_xy(poly.buffer(-s * .55), g[:, 0], g[:, 1])]
    fixed = np.vstack(lines) if lines else np.zeros((0, 2))
    if len(fixed) and len(g): g = g[cKDTree(fixed).query(g)[0] > s * .55]
    P = np.vstack(keep + [fixed, g]); tr = Delaunay(P).simplices; c = P[tr].mean(1); tr = tr[shapely.contains_xy(poly, c[:, 0], c[:, 1])]; a = P[tr]
    ar = (a[:, 1, 0] - a[:, 0, 0]) * (a[:, 2, 1] - a[:, 0, 1]) - (a[:, 1, 1] - a[:, 0, 1]) * (a[:, 2, 0] - a[:, 0, 0]); tr = tr[np.abs(ar) > 1e-10]; ar = ar[np.abs(ar) > 1e-10]; tr[ar < 0] = tr[ar < 0][:, ::-1]
    hz = np.maximum(h(P[:, 0], P[:, 1], dist(poly.boundary, P[:, 0], P[:, 1])), 0.0002); uv = np.c_[(P[:, 0] - x0) * res / W, (y1 - P[:, 1]) * res / H]
    F = xf(m, np.c_[P, hz]); B = xf(m, np.c_[P, -hz]); gr = me._g(mt)
    for side, q in ((F, tr), (B, tr[:, ::-1])): gr[0].extend(side[q.ravel()]); gr[1].extend(uv[q.ravel()])
    k = 0
    for r in rings:
        n = len(r); ccw = shapely.is_ccw(shapely.linearrings(r)); solid_left = ccw if r is rings[0] else not ccw
        for i in range(n):
            a, b = k + i, k + (i + 1) % n
            if not solid_left: a, b = b, a
            me.quad(mt, B[a], B[b], F[b], F[a], uv[a], uv[b], uv[b] + (.004, .004), uv[a] + (.004, .004))
        k += n
    return mt
def ground(s, e, w, col='#b4b7bd', rust=.15, ang=0.):
    """The edge, whetted by hand: stone marks across it, a crisp shoulder where the grind stops, stains and nicks."""
    ww = w * (1 + .09 * s.n(30, 9) + .05 * s.n(31, 2)); k = np.clip((ww - e) / .0009, 0, 1); q = np.clip(1 - e / ww, 0, 1); s.H *= 1 - .8 * k; s.lay(col, k * .86, .26, .65); s.c *= (1 - k * (.26 - .40 * q ** 1.5))[..., None]
    l = s.lines(int(1500 * s.hw[0] * s.hw[1] / 65536), 3.5, ang, .22, 40); s.c *= (1 + (l - .12) * k * .45)[..., None]; s.r += .16 * k * l; s.H -= .05 * k * l; b = np.exp(-((e - ww) / .0009) ** 2); s.lay(.55, b * .8, None, None, -.10)
    if rust: s.lay('#5b3a26', cover(s.n(33, 4, oct=5), rust, .8) * k * .75, .9, .05)
    s.lay('#e9ebee', np.clip(1 - e / .0011, 0, 1) * .55, .2, .7)
def arris(s, D, w=.0018, k=.6):
    """Corners rubbed bright by years of handling."""
    s.lay(1.7, np.clip(1 - D / w, 0, 1) * np.clip(.55 + .45 * s.n(35, 4), 0, 1) * k, .3)
def engraved(s, d, w, deep=.4): k = np.clip((w / 2 - d) / .0005 + .5, 0, 1); s.lay('#0f0d0c', k * .8, .85, .1, -deep); return k
def inlaid(s, d, w, col='#94763d', worn=.25):
    """Brass beaten into a cut groove, standing a hair proud, lost in places."""
    engraved(s, d, w + .0012, .30); k = np.clip((w / 2 - d) / .0005 + .5, 0, 1) * (1 - cover(s.n(37, 5, oct=5), worn, .25)); s.lay(col, k * .95, .32, .65, .42); s.tone(.10 * s.n(38, 1) * k)
def punched(s, X, Y, pts, r, deep=.5):
    d = cKDTree(np.asarray(pts)).query(np.c_[X.ravel(), Y.ravel()])[0].reshape(X.shape); k = np.clip(1 - (d / r) ** 2, 0, 1); s.H -= deep * k; s.lay('#141110', np.clip(k * 1.6, 0, 1) * .75, .85, .15); s.lay(1.35, np.clip(1 - np.abs(d - r * 1.25) / (r * .3), 0, 1) * .5)
def along(line, step, a=.03, b=.97, off=0.):
    """Points and headings every `step` along a line."""
    L = line if hasattr(line, 'length') else LineString(line); n = max(int(L.length * (b - a) / step), 1); out = []
    for i in range(n + 1): u = L.length * (a + (b - a) * i / n); p = np.array(L.interpolate(u).coords[0]); t = np.array(L.interpolate(u + 2e-4).coords[0]) - np.array(L.interpolate(max(u - 2e-4, 0)).coords[0]); t /= np.linalg.norm(t); out.append((p + np.array([-t[1], t[0]]) * off, t))
    return out
def vine(line, size, step, seed=1):
    """A scrolling stem with leaves, as cut by an engraver: lines."""
    out = []; pts = along(line, .002); L = sum(np.linalg.norm(b[0] - a[0]) for a, b in zip(pts, pts[1:])); q = []; s = 0
    for i, (p, t) in enumerate(pts): s = L * i / (len(pts) - 1); n = np.array([-t[1], t[0]]); q.append(p + n * size * .38 * math.sin(2 * PI * s / step))
    out.append(LineString(q))
    for i, (p, t) in enumerate(along(line, step / 2, .04, .96)):
        n = np.array([-t[1], t[0]]) * (1 if i % 2 else -1); a = np.linspace(0, 1.55 * PI, 15); r = size * .40 * (1 - a / (2.1 * PI)); c = p + n * size * .10; out.append(LineString([c + r_ * (np.cos(x) * -n + np.sin(x) * t) for x, r_ in zip(a, r)]))
        for g in (.5, .9): out.append(LineString([p + t * size * .2 * g, p + t * size * (.2 + .22) * g + n * -size * .34 * g]))
    return shapely.MultiLineString(out)

# ---------- round parts
def revolve(me, mt, ys, R, segs, m=np.eye(4), vs=1.):
    """R(y, a): the radius at height y on the way round."""
    aa = np.linspace(0, 2 * PI, segs + 1); ring = [xf(m, [(math.cos(a) * R(y, a), y, math.sin(a) * R(y, a)) for a in aa[:-1]]) for y in ys]; rr = [np.mean([R(y, a) for a in aa[:4]]) for y in ys]; L = np.r_[0, np.cumsum(np.hypot(np.diff(rr), np.diff(ys)))]; U = max(rr) * 2 * PI * PX / mt.tw
    for i in range(len(ys) - 1):
        for k in range(segs):
            j = (k + 1) % segs; u0, u1, v0, v1 = k / segs * U, (k + 1) / segs * U, -L[i] * PX / mt.th * vs, -L[i + 1] * PX / mt.th * vs; A, B, C_, D_ = ring[i][k], ring[i + 1][k], ring[i + 1][j], ring[i][j]
            if rr[i] < 2e-4: me.tri(mt, A, B, C_, (u0, v0), (u0, v1), (u1, v1))
            elif rr[i + 1] < 2e-4: me.tri(mt, A, B, D_, (u0, v0), (u0, v1), (u1, v0))
            else: me.quad(mt, A, B, C_, D_, (u0, v0), (u0, v1), (u1, v1), (u1, v0))
def lathe(me, mt, prof, segs=16, m=np.eye(4)):
    """prof: (radius, y) from one end to the other."""
    p = [(max(r, 1e-4), y) for r, y in prof]; p = p if p[-1][1] >= p[0][1] else p[::-1]; ys = np.array([y for _, y in p], float); ys = ys + np.arange(len(ys)) * 1e-7; rs = np.array([r for r, _ in p]); revolve(me, mt, ys, lambda y, a: rs[np.argmin(np.abs(ys - y))], segs, m)
def fluted(me, mt, prof, lobes, depth, twist=0., segs=None, rows=10, m=np.eye(4), sharp=False):
    """A turned part chiselled into lobes, straight or winding (twist: turns a metre)."""
    p = np.array([(y, r) for r, y in prof]); ys = np.unique(np.r_[p[:, 0], np.linspace(p[0, 0], p[-1, 0], rows)]); f = (lambda q: abs((q / PI) % 2 - 1) * 2 - 1) if sharp else np.cos
    revolve(me, mt, ys, lambda y, a: np.interp(y, p[:, 0], p[:, 1]) * (1 + depth * f(lobes * a + twist * 2 * PI * (y - p[0, 0]))), segs or lobes * 4, m)
def ring(me, mt, R, r, y=0., m=np.eye(4), seg=20, sides=6):
    a = np.linspace(0, 2 * PI, seg + 1); me.tube(mt, np.c_[np.cos(a) * R, np.full(seg + 1, y), np.sin(a) * R], [r] * (seg + 1), sides, m)
def helix(me, mt, y0, y1, R, r, turns, m=np.eye(4), sides=5, ph=0):
    n = int(abs(turns) * 11) + 2; a = np.linspace(0, turns * 2 * PI, n) + ph; Rr = R if np.isscalar(R) else np.interp(np.linspace(0, 1, n), np.linspace(0, 1, len(R)), R); me.tube(mt, np.c_[np.cos(a) * Rr, np.linspace(y0, y1, n), np.sin(a) * Rr], [r] * n, sides, m)
def wrap(me, mt, y0, y1, R, pitch, lap=.0015, segs=14, rag=0.):
    """A strip wound up a grip, each turn lying over the last. R: radius at y. rag: how unevenly."""
    g = np.random.default_rng(int(abs(y1) * 1e4) + 7); R = R if callable(R) else (lambda y, r=R: r); turns = int(math.ceil((y1 - y0) / pitch)) + 1; F = [(0, .55), (.07, 1), (.5, .72), (1, .0)]; jit = g.normal(0, rag, (turns + 2, len(F))); jr = 1 + g.normal(0, rag * 1.6, (turns + 2, segs + 1))
    for t in range(turns):
        P = np.zeros((len(F), segs + 1, 3))
        for i, (f, l) in enumerate(F):
            for k in range(segs + 1):
                q = k / segs; tt = t + q; ff = f + (jit[t][i] * (1 - q) + jit[t + 1][i] * q) * (0 < i < 3); y = min(max(y0 + (tt - 1 + ff) * pitch, y0), y1); a = q * 2 * PI; r = R(y) + lap * l * (jr[t][k] if k < segs else jr[t + 1][0]); P[i, k] = (math.cos(a) * r, y, math.sin(a) * r)
        for i in range(len(F) - 1):
            for k in range(segs):
                q = [P[i, k], P[i + 1, k], P[i + 1, k + 1], P[i, k + 1]]
                if max(p[1] for p in q) - min(p[1] for p in q) < 1e-5: continue
                C = 2 * PI * R(y0) * PX / mt.tw; u0, u1 = (t + k / segs) * C, (t + (k + 1) / segs) * C; v0, v1 = 1 - F[i][0], 1 - F[i + 1][0]; me.quad(mt, *q, (u0, v0), (u0, v1), (u1, v1), (u1, v0))
        if t:                                           # the edge of this turn, standing on the one before
            for k in range(segs):
                b = [P[0, k] * (1, 1, 1), P[0, k + 1] * (1, 1, 1)]
                if b[0][1] <= y0 + 1e-6: continue
                c = [np.array([math.cos(x) * R(p[1]), p[1] - 1e-5, math.sin(x) * R(p[1])]) for x, p in ((k / segs * 2 * PI, b[0]), ((k + 1) / segs * 2 * PI, b[1]))]; me.quad(mt, c[0], b[0], b[1], c[1], (0, .97), (0, 1), (.03, 1), (.03, .97))
def knot(me, mt, y, R, h=.006, r=.0017, bights=5):
    """A Turk's head: a cord plaited round a shaft."""
    n = 46; t = np.linspace(0, 2 * PI, n + 1)
    me.tube(mt, np.c_[np.cos(2 * t) * (R + r * (.5 + .5 * np.cos(bights * 2 * t))), y + h * np.sin(bights * t), np.sin(2 * t) * (R + r * (.5 + .5 * np.cos(bights * 2 * t)))], [r] * (n + 1), 5)
def tails(me, mt, y, R, L=.05, r=.0019, a=0.):
    """The two loose ends of a thong."""
    for s, l in ((1, 1.), (-1, .74)):
        b = a + s * .28; u = np.array([math.cos(b), 0, math.sin(b)]); v = np.array([-math.sin(a), 0, math.cos(a)]) * s; me.tube(mt, cr([u * R + [0, y, 0], u * (R + .004) + [0, y - L * .22 * l, 0] + v * .002, u * (R + .003) + [0, y - L * .62 * l, 0] + v * .006, u * (R + .005) + [0, y - L * l, 0] + v * .005], 4), [r] * 11 + [r * .8, r * .5], 4)
def stud(me, mt, p, r, axis='z', s=1, h=.7, sides=8):
    m = M(T(*p), {'z': Rx(90 * s), 'y': np.eye(4), 'x': Rz(-90 * s)}[axis]); lathe(me, mt, [(r, -r * .4), (r, r * .1), (r * .72, r * h * .75), (0, r * h * 1.05)], sides, m)
def bbox(me, mt, size, m=np.eye(4), b=.12):
    """A block with cut corners along Y and a bevelled top and bottom."""
    x, y, z = np.array(size) / 2; c = b * min(size); sh = [(x, -z + c), (x, z - c), (x - c, z), (-x + c, z), (-x, z - c), (-x, -z + c), (-x + c, -z), (x - c, -z)]
    kx, kz = (x - c) / x, (z - c) / z; me.loft(mt, sh, [(-y, kx, kz), (-y + c, 1, 1), (y - c, 1, 1), (y, kx, kz)], m)
def point(me, mt, base, tip, r, sides=6, waist=.0, grow=1.0):
    """A spike from base to tip."""
    base, tip = np.array(base, float), np.array(tip, float); d = tip - base; L = np.linalg.norm(d); d /= L
    up = np.array([1, 0, 0]) if abs(d[1]) > .9 else np.array([0, 1, 0]); u = np.cross(up, d); u /= np.linalg.norm(u); mm = np.eye(4); mm[:3, 0] = u; mm[:3, 1] = d; mm[:3, 2] = np.cross(u, d); mm[:3, 3] = base
    a = np.linspace(0, 2 * PI, sides, endpoint=False); sh = np.c_[np.cos(a), np.sin(a)]
    me.loft(mt, sh, [(0, r, r), (L * waist, r * grow, r * grow)], mm, top_peak=(0, L, 0)) if waist > 0 else me.loft(mt, sh, [(0, r, r), (L * .5, r * .52, r * .52)], mm, top_peak=(0, L, 0))
def dags(me, mt, R, y, h, n, t=.0014, s=1, base=.005):
    """An iron collar cut into points (s: 1 upward, -1 down)."""
    k = n * 2; a = np.linspace(0, 2 * PI, k + 1); lo = y - s * base; q = lambda i, r, yy: (math.cos(a[i]) * r, yy, math.sin(a[i]) * r)
    for i in range(k):
        y0, y1 = (y + s * h * (i % 2), y + s * h * ((i + 1) % 2)); o = [q(i, R + t, lo), q(i, R + t * (1 - .5 * (i % 2)), y0), q(i + 1, R + t * (1 - .5 * ((i + 1) % 2)), y1), q(i + 1, R + t, lo)]; e = [q(i, R - .001, y0), q(i + 1, R - .001, y1)]; f = [q(i, R - .001, lo), q(i + 1, R - .001, lo)]
        w = [o, [o[1], e[0], e[1], o[2]], [f[0], o[0], o[3], f[1]]]
        for v in w: v = v if s > 0 else v[::-1]; me.quad(mt, *v, *[(math.atan2(p[2], p[0]) / (2 * PI) * 2 * PI * R * PX / mt.tw if abs(i - k + 1) > 0 else 0, -p[1] * PX / mt.th) for p in v])

# ---------- gems: smooth polished stones, a shape each, dark and deep
GEM = {'ruby': '#7c121c', 'sapphire': '#234083', 'emerald': '#176038', 'amethyst': '#5a3078', 'topaz': '#8e6018', 'malachite': '#1c5a46'}
def cut(kind):
    t = np.linspace(0, 2 * PI, 20, endpoint=False); c, s = np.cos(t), np.sin(t); p = lambda q, n: np.sign(q) * np.abs(q) ** n
    if kind == 'sapphire': return np.c_[c * .84, s * 1.12]                       # oval
    if kind == 'emerald': return np.c_[p(c, .45) * .80, p(s, .45) * .98]         # table
    if kind == 'amethyst': return np.c_[c * .86 * (1 - .32 * s), s * 1.12]       # drop
    if kind == 'topaz': return np.c_[p(c, 1.35) * 1.0, p(s, 1.35) * 1.14]        # lozenge
    return np.c_[c, s]                                                           # round
def gem(me, kind, r, m=np.eye(4), em=.10):
    """Faces +Y of m."""
    sh = cut(kind)[::-1]; c = rgb(GEM[kind])
    def f():
        y, x = np.mgrid[-1:1:96j, -1:1:96j]; d = np.hypot(x, y)
        if kind == 'malachite': return mix(np.ones((96, 96, 3)) * rgb('#0e3026'), rgb('#2c6e54'), .5 + .5 * np.sin((np.hypot(x + .5, y - .6) + .05 * fbm(96, 96, 5, 14)) * 22))
        a = np.ones((96, 96, 3)) * c * (.30 + 1.15 * np.clip(.10 + .9 * (x * .5 + y * .5 + .30) * (d < 1.1), 0, 1) ** 1.4)[..., None] * (1 + .10 * fbm(96, 96, 6, 9))[..., None]      # light gathers on the far side of a dome
        a = mix(a, a * .35, np.clip(d - .72, 0, .3) * 3); return mix(a, rgb('#f0e6d8'), np.exp(-(((x + .34) / .16) ** 2 + ((y + .40) / .10) ** 2)) * .55)
    mt = _m.setdefault('gem_' + kind, None) or Material('fine_gem_' + kind, to_img(np.clip(f(), 0, 255).astype(np.uint8)), rough=.14, emissive=(em,) * 3, emissive_tex=True); _m['gem_' + kind] = mt
    top = (.42, .20) if kind == 'emerald' else (.62, .52); lv = [(1, 0), (.96, top[1] * .5), (.84, top[1]), (.62, top[0] * .84), (.34, top[0] * .97), (1e-3, top[0])]
    if kind == 'emerald': lv = [(1, 0), (.96, .22), (.70, .40), (.35, .41), (1e-3, .41)]
    for (r0, y0), (r1, y1) in zip(lv, lv[1:]):
        for i in range(len(sh)):
            a, b = sh[i], sh[(i + 1) % len(sh)]; P = [p * q for p, q in ((a, r0), (b, r0), (b, r1), (a, r1))]
            V = xf(m, [(p[0] * r, y * r, p[1] * r) for p, y in zip(P, (y0, y0, y1, y1))]); U = [(.5 + p[0] * .43, .5 + p[1] * .43) for p in P]; o = (0, 1, 2, 3) if sh[0][0] * sh[1][1] < sh[0][1] * sh[1][0] else (3, 2, 1, 0); me.quad(mt, *[V[j] for j in o], *[U[j] for j in o])
def rim_of(me, mt, kind, r, m, w=1.22, h=.28, depth=.5):
    """A collar in the gem's own shape."""
    sh = cut(kind) * r; me.loft(mt, sh, [(-depth * r, w, w), (h * r * .6, w, w), (h * r, w * .95, w * .95), (h * r, 1.0, 1.0), (0, .97, .97)], m, cap_bottom=False, cap_top=False)
def claws(me, mt, kind, r, m, n=4, th=.13, ph=.5):
    sh = cut(kind); L = LineString(np.vstack([sh, sh[:1]]))
    for i in range(n):
        p = np.array(L.interpolate((i + ph) / n, True).coords[0]); q = lambda k, y: (p[0] * k * r, y * r, p[1] * k * r)
        me.tube(mt, [q(1.25, -.3), q(1.22, .1), q(1.05, .36), q(.8, .44)], [th * r, th * r * 1.1, th * r, th * r * .55], 6, m)
FZ = Rx(90); BZ = M(Ry(180), Rx(90))      # +Y of a part turned to face +Z / -Z
def new(): m = Mesh('Body', 0.0); m.crease = math.cos(math.radians(32)); return m
