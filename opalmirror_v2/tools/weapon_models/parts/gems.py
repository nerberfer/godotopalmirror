"""The 19 named gems (assets/models/parts/<id>.glb), as they lie about, at the merchant's and in the menus. The small stones set in a
weapon are still gear/build.py's gems.glb.
Each piece of stone is a distance field: marching cubes, thinned out, unwrapped, then painted texel by texel from where the texel is
in the stone (hollows dark, edges worn, thin parts lit through). Modelled facing +Z, +Y up, radius about 1; the node `Gem` turns that
to face +Y like gems.glb's loose_<gem>. Glowing pieces are named fx_<shader> (shaders/parts/<shader>.gdshader) and carry a painted
texture too, so they still look right without it.
  pip install numpy scipy shapely Pillow scikit-image xatlas fast-simplification
  python3 tools/weapon_models/parts/gems.py [id ...]      (none = all; OUT=<folder> writes somewhere else; DRAFT=1: a quick look)"""
import sys, os, math
from concurrent.futures import ProcessPoolExecutor
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, os.path.join(HERE, '..', 'gear')); sys.path.insert(0, os.path.join(HERE, '..', '..', 'models'))
import numpy as np, xatlas, fast_simplification
from PIL import Image
from scipy.ndimage import gaussian_filter, map_coordinates, distance_transform_edt
from skimage.measure import marching_cubes
from glb_kit import Material, Mesh, Node, Anim, write_glb, mat_to_quat, Rx, Ry, Rz
OUT = os.environ.get('OUT') or os.path.join(HERE, '..', '..', '..', 'assets', 'models', 'parts')
PI = math.pi
DRAFT = bool(os.environ.get('DRAFT'))        # a quick look: coarser fields, half-size paint
def V(*a): return np.array(a, float)
def rgb(h): h = h.lstrip('#'); return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float) / 255
def ss(a, b, x): t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)
def mix(a, b, t): t = np.asarray(t)[..., None]; return a * (1 - t) + b * t
def ramp(t, *cols):
    """Colours evenly along t 0..1."""
    c = np.array([rgb(k) for k in cols]); x = np.linspace(0, 1, len(c)); return np.stack([np.interp(t, x, c[:, i]) for i in range(3)], -1)

# ---------- noise through space
def noise(P, f=1., seed=0):
    q = np.asarray(P, float) * f + seed * 17.31 + 50; i = np.floor(q).astype(np.int64); r = q - i; r = r * r * (3 - 2 * r); out = 0.
    for c in range(8):
        o = np.array([c & 1, c >> 1 & 1, c >> 2 & 1]); h = i + o; k = (h[..., 0] * 374761393 + h[..., 1] * 668265263 + h[..., 2] * 2147483647 + seed * 974711) & 0xffffffff
        k = ((k ^ (k >> 13)) * 1274126177) & 0xffffffff; k = (k ^ (k >> 16)) & 0xffff; out = out + k / 65535. * np.prod(np.where(o == 1, r, 1 - r), -1)
    return out
def fbm(P, f=1., seed=0, o=3): return sum(noise(P, f * 2.1 ** i, seed + i) * .5 ** i for i in range(o)) / sum(.5 ** i for i in range(o))

# ---------- distance fields: functions of (n, 3) points
def smin(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return b * (1 - h) + a * h - k * h * (1 - h)
def smax(a, b, k): return -smin(-a, -b, k)
def join(fs, k=0.):
    d = fs[0]
    for f in fs[1:]: d = smin(d, f, k) if k else np.minimum(d, f)
    return d
def L(p): return np.sqrt((p * p).sum(-1))
def ball(P, c, r): return L(P - c) - r
def egg(P, c, r): r = np.asarray(r, float); q = (P - c) / r; k = L(q); return (k - 1) * r.min()
def cone(P, a, b, ra, rb):
    """A round tapered rod."""
    a, b = V(*a), V(*b); ab = b - a; t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1); return L(P - a - t[:, None] * ab) - (ra + (rb - ra) * t)
def rod(P, pts, rs, k=0.): return join([cone(P, a, b, r, s) for a, b, r, s in zip(pts, pts[1:], rs, rs[1:])], k)
def curve(pts, n=8, closed=False):
    p = np.asarray(pts, float); q = np.vstack([p[-1:], p, p[:2]]) if closed else np.vstack([2 * p[0] - p[1], p, 2 * p[-1] - p[-2]]); out = []
    for i in range(1, len(q) - 2):
        for t in np.linspace(0, 1, n, endpoint=False):
            a, b, c, d = q[i - 1:i + 3]; out.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    return np.array(out) if closed else np.vstack([out, p[-1:]])
def outline(P, poly):
    """How far outside a flat outline (negative inside), whatever the depth."""
    p = P[:, :2]; v = np.asarray(poly, float); d = np.full(len(p), 1e9); s = np.ones(len(p))
    for a, b in zip(v, np.roll(v, -1, 0)):
        e = b - a; w = p - a; t = np.clip((w @ e) / (e @ e), 0, 1); q = w - t[:, None] * e; d = np.minimum(d, (q * q).sum(1))
        c1, c2, c3 = p[:, 1] >= a[1], p[:, 1] < b[1], e[0] * w[:, 1] > e[1] * w[:, 0]; s = np.where((c1 & c2 & c3) | (~c1 & ~c2 & ~c3), -s, s)
    return s * np.sqrt(d)
def pillow(P, d, w, h): return (np.hypot(np.maximum(d + w, 0) / w, P[:, 2] / h) - 1) * min(w, h)              # a polished dome on both sides
def bevel(P, d, slope, h): z = np.abs(P[:, 2]); return np.maximum((d + z * slope) / math.hypot(1, slope), z - h)    # ground flat, both sides
def planes(P, ns, ds): return np.max(P @ np.asarray(ns, float).T - np.asarray(ds, float), axis=1)
def turn(P, m, c=(0, 0, 0)): return (P - np.asarray(c, float)) @ np.asarray(m)[:3, :3]              # into the frame of a piece turned by m about c
def crystal(P, a, b, r, n=6, tip=.35, back=0., ph=0., flat=1.):
    """A pointed crystal from a to b."""
    a, b = V(*a), V(*b); ax = b - a; H = np.linalg.norm(ax); ax = ax / H; u = np.cross(ax, V(0, 0, 1) if abs(ax[2]) < .9 else V(1, 0, 0)); u /= np.linalg.norm(u); w = np.cross(ax, u); q = P - a; x, y, z = q @ u, q @ ax, (q @ w) / flat
    k = np.arange(n) * 2 * PI / n + ph; e = np.max(np.outer(x, np.cos(k)) + np.outer(z, np.sin(k)), 1); T = tip * H; s = r / T; up = (e + (y - H) * s) / math.hypot(1, s)
    d = np.maximum(e - r, up); return np.maximum(d, (e - r - (y - 0) * (r / back)) / math.hypot(1, r / back) if back else -y)
def cells(P, base, pts, move, gap):
    """A stone broken along the borders of cells round pts, each piece moved by move(point): distance, piece, whether on a break."""
    pts = np.asarray(pts, float); best = np.full(len(P), 1e9); who = np.zeros(len(P), int); brk = np.zeros(len(P), bool)
    for i, c in enumerate(pts):
        q = P - move(c); o = np.delete(pts, i, 0); n = o - c; l = np.linalg.norm(n, axis=1); f = np.max((q @ n.T - ((o * o).sum(1) - c @ c) / 2) / l, 1) + gap; b = base(q); d = np.maximum(b, f)
        k = d < best; best = np.where(k, d, best); who = np.where(k, i, who); brk = np.where(k, f > b, brk)
    return best, who, brk

# ---------- a painted piece
class At:
    """What the painter knows of each texel: P where, N which way it faces, low 0..1 in a hollow, edge 0..1 on a corner, thin 0..1."""
def piece(name, mat, f, paint, lo=(-1.3,) * 3, hi=(1.3,) * 3, tris=6000, tex=512, res=112, crease=38, pivot=(0, 0, 0), outer=True):
    """paint(at) -> dict(c, r rough, m metal, e glow colour). pivot: the point it turns about."""
    if DRAFT: tex, res = tex // 2, int(res * .7)
    lo, hi = V(*lo), V(*hi); step = (hi - lo).max() / res; n = np.ceil((hi - lo) / step).astype(int) + 1; ax = [lo[i] + step * np.arange(n[i]) for i in range(3)]; G = np.stack(np.meshgrid(*ax, indexing='ij'), -1).reshape(-1, 3)
    D = np.concatenate([f(g) for g in np.array_split(G, max(len(G) // 200000, 1))]).reshape(n); D[[0, -1]] = np.maximum(D[[0, -1]], step); D[:, [0, -1]] = np.maximum(D[:, [0, -1]], step); D[:, :, [0, -1]] = np.maximum(D[:, :, [0, -1]], step)
    v, t, _, _ = marching_cubes(np.clip(D, -3 * step, 3 * step), 0.); v = lo + v * step; t = t[:, ::-1]
    if len(t) > tris: v, t = fast_simplification.simplify(v.astype(np.float32), t.astype(np.int32), target_count=tris, agg=3)
    a = v[t]; fn = np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]); ok = np.linalg.norm(fn, axis=1) > 1e-10; t = t[ok]; fn = fn[ok]
    if (np.einsum('ij,ij->i', v[t[:, 0]], fn)).sum() < 0: t = t[:, ::-1]; fn = -fn             # outward
    vm, ix, uv = xatlas.parametrize(v.astype(np.float32), t.astype(np.uint32)); W = tex; v2 = v[vm]
    pos = np.zeros((W, W, 3)); hit = np.zeros((W, W), bool); px = uv * W - .5
    for tr in ix:
        p = px[tr]; x0, y0 = np.maximum(np.floor(p.min(0)).astype(int), 0); x1, y1 = np.minimum(np.ceil(p.max(0)).astype(int) + 1, W); d = (p[1, 0] - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (p[1, 1] - p[0, 1])
        if abs(d) < 1e-9: continue
        Y, X = np.mgrid[y0:y1, x0:x1]; b1 = ((X - p[0, 0]) * (p[2, 1] - p[0, 1]) - (p[2, 0] - p[0, 0]) * (Y - p[0, 1])) / d; b2 = ((p[1, 0] - p[0, 0]) * (Y - p[0, 1]) - (X - p[0, 0]) * (p[1, 1] - p[0, 1])) / d; b0 = 1 - b1 - b2; k = (b0 > -.02) & (b1 > -.02) & (b2 > -.02)
        pos[Y[k], X[k]] = b0[k, None] * v2[tr[0]] + b1[k, None] * v2[tr[1]] + b2[k, None] * v2[tr[2]]; hit[Y[k], X[k]] = True
    q = At(); q.P = pos[hit]; occ = (D < 0).astype(float); at = lambda A: map_coordinates(A, ((q.P - lo) / step).T, order=1, mode='nearest'); h = 1.5 * step; I = np.eye(3) * h
    g = np.stack([np.concatenate([f(s + e) - f(s - e) for s in np.array_split(q.P, max(len(q.P) // 200000, 1))]) for e in I], -1); q.N = g / np.maximum(L(g), 1e-9)[:, None]
    s1 = at(gaussian_filter(occ, .045 / step)) - .5; s2 = at(gaussian_filter(occ, .11 / step)) - .5; q.low = np.clip(s1 * 2.2 + s2 * 2.2, 0, 1); q.edge = np.clip(-s1 * 3.2 - .15, 0, 1); q.thin = np.clip(1 - at(gaussian_filter(occ, .28 / step, mode='constant')) * 2.1, 0, 1)
    o = paint(q); near = distance_transform_edt(~hit, return_indices=True)[1]
    def img(k, dflt):
        A = np.zeros((W, W, 3)); A[hit] = np.broadcast_to(np.asarray(o.get(k, dflt), float) if not np.isscalar(o.get(k, dflt)) else np.full(3, float(o.get(k, dflt))), (hit.sum(), 3)); A = A[near[0], near[1]]; i = Image.fromarray((np.clip(A, 0, 1) * 255).astype(np.uint8), 'RGB'); i.as_jpeg = True; return i
    r = np.broadcast_to(o.get('r', .2), len(q.P)); m = np.broadcast_to(o.get('m', 0.), len(q.P)); o['orm'] = np.stack([np.ones(len(r)), r, m], -1)
    mt = Material(mat, img('c', .5), rough=float(r.mean()), metal=float(m.mean())); mt.orm_img = img('orm', 1.)
    if 'e' in o: mt.emissive = (float(o.get('glow', 1.)),) * 3; mt.emissive_img = img('e', 0.)
    me = Mesh(name, 0.); me.crease = math.cos(math.radians(crease)); P2 = v2 - V(*pivot); gr = me._g(mt); gr[0].extend(P2[ix.ravel()]); gr[1].extend(uv[ix.ravel()]); return Node(name, me, t=pivot)

# ---------- paints
STONE = {'ruby': ('#1d0308', '#560a16', '#9c1626', '#d8453c'), 'malachite': ('#07201a', '#124234', '#2c7358', '#7fbf96'), 'sapphire': ('#060f2a', '#152c63', '#2a55a8', '#86b4e6'),
         'topaz': ('#2a1503', '#6a3d0a', '#b87a18', '#f2cd66'), 'amethyst': ('#160722', '#3a1a58', '#6c3a98', '#b78ade'), 'emerald': ('#03190f', '#0b4428', '#1c7c4a', '#79cf94')}
def stone(q, kind, seed=1, lit=.18, light=0., facets=False):
    """A dark stone with light gathering in it low on the far side, clouds, a flaw or two, and rubbed edges."""
    P, N = q.P, q.N; t = .30 + .20 * (P @ V(.45, -.62, 0)) + .20 * q.thin + .26 * (fbm(P, 2.6, seed) - .5) * 2 + light
    if facets: t = t + .15 * (N @ V(.55, -.5, .25)) + .10 * np.sin(N @ V(7.1, 4.3, 5.7) * 1.7 + seed)
    t = t - .34 * q.low; c = ramp(np.clip(t, 0, 1), *STONE[kind]); n = fbm(P + .3 * fbm(P, 2, seed + 5)[:, None], 3.1, seed + 9, 2); fl = np.clip(1 - np.abs(n - .5) * 60, 0, 1) * ss(.45, .7, noise(P, 2.3, seed + 3))
    c = mix(c, rgb(STONE[kind][3]), fl * .30); c = mix(c, rgb(STONE[kind][3]), q.edge * (.35 + .5 * noise(P, 9, seed)) * .75); gr = ss(.50, .78, fbm(P, 4.5, seed + 20) + .5 * q.low); c = c * (1 - .38 * gr)[:, None]; return dict(c=c, r=np.clip(.17 + .25 * q.low + .22 * q.edge + .1 * fl + .30 * gr, 0, 1), e=c * lit)
def bands(q, d, seed=1, n=9., lit=.12):
    """Malachite: rings of light and dark green round whatever d measures from."""
    w = d * n + 1.5 * fbm(q.P, 1.9, seed); w = w + .32 * np.sin(w * 2.3 + seed); k = .5 + .5 * np.sin(w * 2 * PI); k = .75 * ss(.1, .9, k) + .25 * (.5 + .5 * np.sin(w * 2 * PI * 3.1 + 1)); k = k * (.72 + .5 * noise(q.P, 3, seed + 4)); c = ramp(np.clip(.10 + .72 * k + .12 * q.thin - .5 * q.low, 0, 1), '#061c17', '#0f3a2e', '#24664d', '#4f9c78', '#93cfa6'); c = mix(c, rgb('#a9d8b4'), q.edge * .35); return dict(c=c, r=.18 + .3 * q.low, e=c * lit)
def metal(q, *cols, seed=3, rust=0.):
    t = .5 + .9 * (fbm(q.P, 7, seed) - .5) - .7 * q.low + .55 * q.edge; c = ramp(np.clip(t, 0, 1), *cols); r = .42 + .3 * (fbm(q.P, 9, seed + 2) - .5) + .25 * q.low - .12 * q.edge
    if rust: k = ss(1 - rust, 1.1 - rust, fbm(q.P, 5, seed + 7) + .25 * q.low); c = mix(c, ramp(noise(q.P, 16, seed), '#2c170f', '#6b3d22'), k); r = r * (1 - k) + .92 * k; return dict(c=c, r=r, m=.6 * (1 - k))
    return dict(c=c, r=r, m=np.full(len(t), .6))
IRON = ('#0e0d10', '#2c2b30', '#4d4c53', '#8f8f98'); STEEL = ('#25262b', '#5c5e66', '#9a9da6', '#dfe2e8'); COPPER = ('#22100a', '#6a3118', '#b5663a', '#efb080')
def over(a, b, k):
    """b painted over a where k."""
    o = {}
    n = len(a['c'])
    for x, w in (('c', 3), ('e', 3), ('r', 1), ('m', 1)):
        A, B = (np.broadcast_to(np.asarray(s.get(x, 0.), float), (n, 3) if w == 3 else (n,)) for s in (a, b)); o[x] = mix(A, B, k) if w == 3 else A * (1 - k) + B * k
    o['glow'] = max(a.get('glow', 1.), b.get('glow', 1.)); return o
def plain(c, r=.5, e=0.): c = np.asarray(c, float); return dict(c=c, r=r, e=c * e)

# ---------- the stones, by id
def heart2(k=1.):
    a = np.linspace(0, 2 * PI, 26, endpoint=False); return np.c_[16 * np.sin(a) ** 3, 13 * np.cos(a) - 5 * np.cos(2 * a) - 2 * np.cos(3 * a) - np.cos(4 * a) + 2] / 16.5 * k
def spin(name, secs, axis=2, sign=1, steps=0):
    def f(t):
        k = t / secs
        if steps: k = (math.floor(k * steps + 1e-6) + min((k * steps + 1e-6) % 1 / .22, 1) ** .5) / steps
        r = [0, 0, 0]; r[axis] = 360 * k * sign; return {name: {'r': r}}
    return f
def idle(secs, *fs, fps=12):
    def f(t):
        o = {}
        for g in fs: o.update(g(t))
        return o
    return [Anim('idle', secs, f, fps)]

def furnace_heart():
    """An arched furnace door cut in ruby, its bars, and the fire behind them."""
    door = np.vstack([curve([(-.86, -.92), (-.90, -.1), (-.80, .42), (-.46, .88), (0, 1.04), (.46, .88), (.80, .42), (.90, -.1), (.86, -.92)], 8), [(.62, -1.04), (-.62, -1.04)]]); inn = np.vstack([curve([(-.56, -.60), (-.58, .02), (-.48, .36), (0, .70), (.48, .36), (.58, .02), (.56, -.60)], 8)])
    def f(P):
        d = pillow(P, outline(P, door), .42, .56); z = np.abs(P[:, 2]); hole = np.maximum(outline(P, inn), .20 - z); bars = np.min(np.abs(P[:, :1] - V(-.29, 0, .29)), 1) - .062; bars = np.maximum(np.minimum(bars, np.abs(P[:, 1] + .02) - .06), z - .43); return smax(d, -smax(hole, -bars, .03), .03)
    def p(q):
        o = stone(q, 'ruby', 2); z = np.abs(q.P[:, 2]); k = ss(.02, -.06, outline(q.P, inn)) * ss(.33, .22, z); h = ramp(np.clip(1.05 - .75 * (q.P[:, 1] + .6) + .5 * (fbm(q.P, 4, 3) - .5), 0, 1), '#6a0d10', '#c2320f', '#f58a24', '#ffd98a'); return over(o, dict(c=h * .8, e=h, r=.6), k)
    return [piece('Stone', 'fine_furnace_heart', f, p)], []

def tongue(P, pts, r, squash=1., n=7): c = curve(pts, n); s = np.linspace(0, 1, len(c)); return rod(P * V(1, 1, 1 / squash), c * V(1, 1, 1 / squash), r * (1 - s) ** .75 * (1 - .35 * np.exp(-s * 6)) + .012)
def wildfire():
    """A ruby grown into flames, charred at the root, hot at the tips."""
    T = [([(0, -.75, 0), (-.16, -.2, .06), (.12, .35, .04), (-.02, .80, 0), (.12, 1.18, 0)], .44), ([(-.25, -.75, .1), (-.58, -.25, .12), (-.46, .18, .08), (-.68, .62, .0)], .34), ([(.25, -.75, .08), (.62, -.32, .10), (.50, .05, .1), (.80, .46, 0)], .33),
         ([(.1, -.7, -.2), (.34, -.1, -.24), (.26, .4, -.2), (.46, .86, -.12)], .30), ([(-.1, -.7, .3), (-.28, -.3, .40), (-.16, .02, .34), (-.30, .36, .24)], .24), ([(.1, -.7, .3), (.30, -.4, .42), (.20, -.14, .36), (.34, .12, .28)], .20), ([(-.1, -.7, -.3), (-.30, -.2, -.36), (-.22, .2, -.28), (-.36, .52, -.18)], .26)]
    coal = [(V(-.35, -.82, .1), .34), (V(.05, -.88, .22), .36), (V(.40, -.80, .0), .32), (V(0, -.84, -.24), .36)]
    lump = lambda P: join([planes(P - c, D8[i % 3], np.full(len(D8[0]), r)) for i, (c, r) in enumerate(coal)], .03)
    fl = lambda P: join([tongue(P, a, r) for a, r in T], .07)
    def p(q):
        h = q.P[:, 1] + .35 * (fbm(q.P, 3, 4) - .5) + .3 * q.thin; o = stone(q, 'ruby', 3, .3, .05); t = np.clip((h + .3) / 1.6, 0, 1); hot = ramp(t, '#4a0810', '#9a1a18', '#d8481a', '#f79a34', '#ffdf92'); hot = hot * (1 - .55 * q.low)[:, None]; o = over(o, dict(c=hot, e=hot * .85, r=.22), .75 * ss(-.25, .35, h))
        cr = ss(.05, .0, np.abs(fbm(q.P, 4.5, 8, 2) - .5)); char = ramp(np.clip(.4 + .8 * (fbm(q.P, 8, 5) - .5) + .4 * q.edge - .5 * q.low, 0, 1), '#070606', '#1d1a1a', '#4a4442'); em = ramp(cr, '#1a0503', '#c23c0c', '#ffa23c'); k = ss(.03, -.02, lump(q.P)); return over(over(o, dict(c=char, r=.9), k), dict(c=em, e=em, r=.8), k * cr)
    return [piece('Stone', 'fine_wildfire', lambda P: smin(fl(P), lump(P), .03), p, tris=8000)], []
def rnd_planes(n, seed): g = np.random.default_rng(seed); k = np.arange(n) + .5; a = np.arccos(1 - 2 * k / n); b = PI * (1 + 5 ** .5) * k + seed; v = np.c_[np.cos(b) * np.sin(a), np.cos(a), np.sin(b) * np.sin(a)] + g.normal(0, .13, (n, 3)); return v / np.linalg.norm(v, axis=1)[:, None]
D8 = [rnd_planes(13, s) for s in (1, 2, 3)]

def conflagration():
    """A burning star: a crust of char over a molten heart, and a wheel of flames going round it."""
    g = rnd_planes(20, 4); crust = lambda P: cells(P, lambda q: ball(q, 0, .60), g * .6, lambda c: c * .05, .045)
    def pc(q):
        t = .4 + .9 * (fbm(q.P, 6, 5) - .5) + .5 * q.edge; o = plain(ramp(np.clip(t, 0, 1), '#0a0607', '#2a1516', '#5a2a26'), .8); r = L(q.P); h = ramp(ss(.60, .48, r), '#1a0503', '#d8480f', '#ffb048'); return over(o, dict(c=h, e=h, r=.7), ss(.60, .50, r))
    core = piece('Crust', 'fine_conflagration', lambda P: crust(P)[0], pc, (-.75,) * 3, (.75,) * 3, 4500, 384)
    molten = piece('Molten', 'fx_conflagration_core', lambda P: ball(P, 0, .53), lambda q: plain(ramp(fbm(q.P, 5, 2), '#c2320f', '#f58a24', '#ffe09a'), .8, 1.), (-.6,) * 3, (.6,) * 3, 900, 128, 40)
    def wheel(n, r0, r1, w, ph, bend, zz):
        T = []
        for i in range(n):
            a = 2 * PI * i / n + ph; k = 1 + .16 * math.sin(i * 2.4 + 1); pol = lambda r, d: (math.cos(a + d) * r, math.sin(a + d) * r, zz * math.sin(i * 1.9 + r * 3)); m = (r0 + r1 * k) / 2; T.append(([pol(r0, 0), pol(m * .92, .20 * bend), pol(m * 1.12, .52 * bend), pol(r1 * k, .62 * bend)], w))
        return lambda P: join([tongue(P, a, r, .8, 5) for a, r in T], .05)
    def pf(q): r = L(q.P[:, :2]); h = ramp(np.clip((1.30 - r) / .75 + .3 * (fbm(q.P, 4, 3) - .5), 0, 1), '#6a0c12', '#b0230f', '#ee7a1e', '#ffd27a'); return plain(h, .4, .9)
    wh = piece('Wheel', 'fx_conflagration', wheel(9, .62, 1.18, .235, 0, 1, .10), pf, (-1.42, -1.42, -.45), (1.42, 1.42, .45), 6500, 384, 128)
    return [core, molten, wh], idle(9, spin('Wheel', 9), spin('Crust', 9, 1, -1))

LUMPS = [((-.28, -.18, .1), .56), ((.34, -.38, .16), .47), ((-.02, .38, -.05), .44), ((-.58, .30, .0), .30), ((-.62, -.52, .05), .32), ((.12, -.05, .42), .36), ((.05, -.20, -.42), .42), ((.40, .12, -.12), .34), ((-.18, -.70, .02), .30)]
def blight():
    """Malachite as it grows, in blisters; the last one is already leaving for the next stone."""
    bud = [((.52, .44, .06), .13), ((.68, .62, .08), .075), ((.86, .82, .08), .23)]; B = LUMPS + [bud[2]]; f = lambda P: smin(join([ball(P, V(*c), r) for c, r in LUMPS], .045), rod(P, [V(*b[0]) for b in bud], [b[1] for b in bud], .08), .06)
    def p(q):
        D = np.stack([ball(q.P, V(*c), r) for c, r in B]); i = D.argmin(0); c = np.array([V(*b[0]) for b in B])[i]; r = np.array([b[1] for b in B])[i]; ax = V(-.28, .42, .86); return bands(q, np.arccos(np.clip(((q.P - c) / np.maximum(L(q.P - c), 1e-6)[:, None]) @ ax, -1, 1)) * (.35 + .65 * r), 3, 5.6)
    return [piece('Stone', 'fine_blight', f, p, tris=6500, crease=50)], []

def plague_heart():
    """A sick heart of malachite, swollen with blisters about to go."""
    body = lambda P: join([egg(P, V(-.20, .18, 0), (.62, .60, .50)), egg(P, V(.34, .22, .02), (.50, .52, .44)), cone(P, (-.05, 0, .04), (.16, -.88, .02), .56, .14)], .16)
    pipes = lambda P: join([rod(P, curve([(-.12, .5, 0), (-.10, .84, 0), (.14, 1.08, 0), (.42, .98, -.02)], 5), np.linspace(.21, .17, 16)), rod(P, [(.36, .5, -.1), (.50, .82, -.14), (.72, .94, -.14)], [.17, .14, .12]), rod(P, [(-.5, .5, 0), (-.66, .84, 0)], [.16, .12])], .05)
    bore = lambda P: join([cone(P, (.36, .99, -.02), (.62, .92, -.02), .10, .11), cone(P, (.64, .91, -.14), (.9, 1.0, -.14), .06, .07), cone(P, (-.63, .78, 0), (-.72, .98, 0), .06, .07)])
    Z = [(-.42, .18, .20), (.10, -.02, .17), (.44, .30, .15), (-.18, -.34, .14), (-.02, .42, .12), (.28, -.40, .11), (-.62, -.08, .12), (.62, .04, .11), (-.30, .52, .09), (.07, -.66, .08)]; S = []
    for s in (1, -1):
        for x, y, r in Z:
            x2 = x if s > 0 else x * .9 + .04; zz = np.linspace(.75, 0, 60); d = smin(body(np.c_[np.full(60, x2), np.full(60, y), zz * s]), np.full(60, 9.), .01); k = np.argmax(d < 0); S.append((V(x2, y, s * (zz[k] - r * .25)), r))
    boil = lambda P: join([ball(P, c, r) for c, r in S]); rim = lambda P: join([ball(P, c, r * 1.22) for c, r in S]); f = lambda P: smin(smax(smin(body(P), pipes(P), .10), -bore(P), .03), smin(boil(P), np.maximum(rim(P), -1 + 0 * P[:, 0] + rim(P)) + .035, .02), .05)
    def p(q):
        vein = ss(.045, .0, np.abs(fbm(q.P, 2.6, 6, 2) - .5)); o = bands(q, L((q.P - V(-.2, .5, .5)) * V(1, .8, .7)), 5, 5.5); o = over(o, plain(ramp(vein, '#1a1a12', '#2b2716'), .5), vein * .8); b = boil(q.P); k = ss(.035, -.005, b); i = np.stack([L(q.P - c) / r for c, r in S]).argmin(0); c = np.array([s[0] for s in S])[i]; d = L(q.P[:, :2] - c[:, :2]) / np.array([s[1] for s in S])[i]
        pus = ramp(np.clip(1.05 - .75 * d - .3 * q.low + .4 * (noise(q.P, 9, 2) - .5), 0, 1), '#3c380f', '#77731c', '#b3ac42', '#ded693'); o = over(o, plain(ramp(noise(q.P, 12, 3), '#2a1a16', '#4e2f24'), .6), ss(.14, .03, b) * (1 - k) * .75); o = over(o, plain(pus, .12, .42), k); return over(o, plain(ramp(q.low, '#1c0f10', '#060304'), .9), ss(.03, -.01, bore(q.P)))
    return [piece('Stone', 'fine_plague_heart', f, p, tris=8500, crease=50)], []

def bottomless():
    """A malachite well: terraces going down to nothing, the rim being dragged in after them."""
    ang = lambda P: np.arctan2(P[:, 1], P[:, 0])
    def f(P):
        r = np.hypot(P[:, 0], P[:, 1]); a = ang(P); z = np.abs(P[:, 2]); s = ((a * 9 / (2 * PI) - r * 1.1) % 1); s = np.where(s < .84, (s / .84) ** 1.5, (1 - s) / .16); R = .94 + .30 * s; d = (np.hypot(np.maximum(r - R + .5, 0) / .5, z / .46) - 1) * .40; st = np.floor(z / .115) * .115; st = st + .115 * ss(.55, 1, (z - st) / .115); return smax(d, (.36 + 1.05 * st - r) * .75, .03)
    def p(q):
        r = np.hypot(q.P[:, 0], q.P[:, 1]); a = ang(q.P); o = bands(q, r * .9, 7, 5.5); k = ss(.85, .40, r); h = ramp(k, '#0a2a1c', '#2f8f4a', '#b6f07a'); o['c'] = o['c'] * (1 - .55 * k)[:, None]; o['e'] = o['e'] + h * (k ** 2 * (.25 + .75 * q.low))[:, None] * .7; return o
    well = piece('Stone', 'fine_bottomless', f, p, (-1.4, -1.4, -.6), (1.4, 1.4, .6), 8000, 512, 128); void = piece('Void', 'fx_bottomless', lambda P: np.maximum(np.hypot(P[:, 0], P[:, 1]) - .47, np.abs(P[:, 2]) - .05), lambda q: plain(ramp(np.clip(np.hypot(q.P[:, 0], q.P[:, 1]) / .47, 0, 1) ** 2, '#000000', '#06140c', '#3fae58'), .9, 1.), (-.5, -.5, -.1), (.5, .5, .1), 400, 128, 60)
    g = lambda c, s: piece(f'Crumb{s}', 'fine_bottomless_crumb%d' % s, lambda P: planes(P - V(*c), D8[s % 3], np.full(13, .09 + .02 * s)), lambda q: bands(q, q.P[:, 0] + q.P[:, 1], s, 7), V(*c) - .2, V(*c) + .2, 60, 64, 24, 20)
    orbit = Node('Falling'); orbit.add(g((.66, .10, .30), 0), g((-.42, .46, .34), 1), g((-.20, -.60, -.32), 2), g((.40, -.36, .20), 0 + 3)); return [well, void, orbit], idle(5, spin('Falling', 5, 2, -1))

def avalanche():
    """A mountain in a sapphire, its snow letting go down one side."""
    K = [((-.06, 1.12), 1.75, 5), ((-.66, .52), 1.65, 8), ((.56, .66), 1.9, 11)]
    def peak(P, x, y, w, seed): g = np.random.default_rng(seed); a = np.arange(7) * 2 * PI / 7 + g.uniform(-.3, .3, 7); s = w * g.uniform(.72, 1.2, 7); n = np.c_[np.cos(a) * s, np.ones(7), np.sin(a) * s * 1.25]; l = np.linalg.norm(n, axis=1); return planes(P - V(x, y, 0), n / l[:, None], np.zeros(7))
    n = rnd_planes(12, 6); n[:, 1] = -np.abs(n[:, 1]) * .8 - .12; n /= np.linalg.norm(n, axis=1)[:, None]; root = lambda P: planes(P - V(0, -.3, 0), n, np.full(12, .62) + .12 * np.abs(n[:, 0]))
    SN = [((.42, .02, .50), .21), ((.62, -.26, .52), .25), ((.36, -.44, .60), .17), ((.86, -.48, .30), .20), ((.60, -.72, .42), .15), ((.88, -.10, .12), .15), ((-.45, -.1, -.55), .2), ((-.62, -.4, -.45), .24), ((-.3, -.5, -.6), .16)]
    rock = lambda P: smax(join([peak(P, x, y, w, s) for (x, y), w, s in K]) + .035 * (fbm(P, 5, 3) - .5), root(P), .01); snow = lambda P: join([planes(P - V(*c), D8[i % 3], np.full(13, r)) for i, (c, r) in enumerate(SN)], .02)
    def p(q):
        o = stone(q, 'sapphire', 4, .2, .02, True); k = ss(-.02, .10, q.P[:, 1] - .30 - .55 * (fbm(q.P, 3.4, 5) - .5) - .25 * (q.N[:, 0] > 0) * (q.P[:, 1] < .55)) * ss(.05, .35, q.N[:, 1]); k = np.maximum(k * .85, ss(.03, 0, snow(q.P))); s = ramp(np.clip(.5 + .5 * q.N[:, 1] - .5 * q.low + .5 * (fbm(q.P, 7, 2) - .5), 0, 1), '#38568f', '#7fa3d2', '#c9dcee', '#eef4f8'); return over(o, plain(s, .55, .15), k)
    return [piece('Stone', 'fine_avalanche', lambda P: np.minimum(rock(P), snow(P)), p, tris=5000, crease=24)], []

def shatter():
    """A sapphire the moment it goes: whole outside, frost on every break."""
    a = np.arange(8) * PI / 4 + PI / 8; n = np.vstack([np.c_[np.cos(a), np.sin(a), 0 * a]] + [np.c_[np.cos(a + s * PI / 8) * .72, np.sin(a + s * PI / 8) * .72, 0 * a + s * .69] for s in (1, -1)] + [[(0, 0, 1), (0, 0, -1)]]); d = np.r_[np.full(8, .80), np.full(16, .76), .52, .52]; base = lambda P: planes(P * V(1.08, .86, 1), n, d)
    g = np.random.default_rng(12); pts = np.vstack([[(.06, .02, .1)], np.c_[np.cos(np.arange(9) * 2 * PI / 9 + .2) * .62, np.sin(np.arange(9) * 2 * PI / 9 + .2) * .72, g.uniform(-.3, .3, 9)], g.uniform(-.38, .38, (5, 3))]); mv = lambda c: c * V(.24, .24, .35) * (.35 + L(c)); F = lambda P: cells(P, base, pts, mv, .022)
    def p(q): o = stone(q, 'sapphire', 5, .22, .04, True); _, w, b = F(q.P - q.N * .004); fr = ramp(np.clip(.62 + .9 * (fbm(q.P, 6, 6) - .5) - .7 * q.low + .4 * q.edge + .06 * np.sin(w * 2.7), 0, 1), '#2e5596', '#86b0dc', '#cfe4f2', '#ffffff'); return over(o, plain(fr, .6, .28), b * 1.)
    return [piece('Stone', 'fine_shatter', lambda P: F(P)[0], p, (-1.4,) * 3, (1.4,) * 3, tris=6000, res=136, crease=22)], []

def absolute_zero():
    """A snowflake of hard ice round a star that is colder still, splinters hanging between its arms."""
    def arm(P):
        a = np.arctan2(P[:, 0], P[:, 1]); s = np.round(a / (PI / 3)) * (PI / 3); x = P[:, 0] * np.cos(s) - P[:, 1] * np.sin(s); y = P[:, 0] * np.sin(s) + P[:, 1] * np.cos(s); q = np.c_[np.abs(x), y, P[:, 2]]
        return join([crystal(q, (0, .1, 0), (0, 1.22, 0), .125, 4, .28, ph=0, flat=1.1), crystal(q, (0, .50, 0), (.36, .80, 0), .075, 4, .5), crystal(q, (0, .76, 0), (.24, .98, 0), .055, 4, .5)])
    hexa = lambda P: planes(P, np.vstack([[(math.cos(k * PI / 3) * .8, math.sin(k * PI / 3) * .8, s * .6) for k in range(6)] for s in (1, -1)]), np.full(12, .33))
    def pi_(q): o = stone(q, 'sapphire', 6, .3, .12, True); r = L(q.P); k = np.clip(ss(.55, 1.2, r) * .75 + .5 * q.edge + .5 * (fbm(q.P, 6, 4) - .5), 0, 1); return over(o, plain(ramp(noise(q.P, 9, 3), '#a9cdea', '#f3fbff'), .4, .35), k)
    fl = piece('Flake', 'fine_absolute_zero', lambda P: arm(P), pi_, (-1.3, -1.3, -.25), (1.3, 1.3, .25), 5500, 512, 144, 24); star = piece('Star', 'fx_absolute_zero', hexa, lambda q: plain(ramp(np.clip(.5 + .5 * q.N[:, 1], 0, 1), '#3f8fd8', '#a8e2ff', '#ffffff'), .1, .9), (-.6,) * 3, (.6,) * 3, 200, 128, 80, 20)
    A = [(k + .5) * PI / 3 for k in range(6)]; sh = lambda P: join([crystal(P, (math.cos(a) * .66, math.sin(a) * .66, 0), (math.cos(a) * 1.04, math.sin(a) * 1.04, 0), .085, 4, .45, .14) for a in map(lambda x: x + PI / 6, A)])
    hl = piece('Halo', 'fx_absolute_zero_halo', sh, lambda q: plain(ramp(ss(.6, 1., L(q.P)), '#4a94dc', '#9ad4fa', '#e6f8ff'), .2, .8), (-1.1, -1.1, -.15), (1.1, 1.1, .15), 500, 128, 128, 20); fl.add(star, hl)
    def breathe(t): k = 1 + .10 * math.sin(t / 24 * 12 * PI); return {'Halo': {'s': [k, k, 1]}}
    return [fl], idle(24, spin('Flake', 24), breathe)

BOLT = np.array([(.10, 1.18), (-.66, .02), (-.16, .10), (-.44, -.42), (-.10, -.36), (-.30, -1.22), (.62, .00), (.16, -.02), (.52, .46), (.14, .42), (.44, 1.10)])
def storm_herald():
    """Topaz cut as the bolt."""
    return [piece('Stone', 'fine_storm_herald', lambda P: bevel(P, outline(P, BOLT), .62, .30), lambda q: stone(q, 'topaz', 7, .34, .12, True), (-.9, -1.35, -.45), (.9, 1.35, .45), 3000, 512, 144, 22)], []

def live_current():
    """A topaz wound in copper: something is running through it."""
    n = np.arange(6) * PI / 3; core = lambda P: np.maximum(planes(P, np.c_[np.cos(n), 0 * n, np.sin(n)], np.full(6, .45)), planes(P, np.vstack([np.c_[np.cos(n + .5) * .72, 0 * n + s * .69, np.sin(n + .5) * .72] for s in (1, -1)]), np.full(12, .72)))
    a = np.linspace(0, 2 * PI * 5.5, 5 * 26); y = np.linspace(-.58, .58, len(a)); H = np.c_[np.cos(a) * .55, y, np.sin(a) * .55]
    def coil(P): t = np.arctan2(P[:, 2], P[:, 0]); k = np.round((P[:, 1] + .58) / 1.16 * 3.5 - t / (2 * PI)); yy = (k + t / (2 * PI)) / 3.5 * 1.16 - .58; r = np.hypot(P[:, 0], P[:, 2]); d = np.hypot(r - .53, (P[:, 1] - yy)) - .058; return np.maximum(d, np.abs(P[:, 1]) - .60)
    ends = lambda P: join([join([np.maximum(np.hypot(P[:, 0], P[:, 2]) - .40, np.abs(s * P[:, 1] - .80) - .085), ball(P, V(0, s * 1.16, 0), .15), cone(P, (0, s * .8, 0), (0, s * 1.16, 0), .09, .07), rod(P, curve([(.52 * x, s * .58, 0), (.70 * x, s * .74, 0), (.52 * x, s * .92, 0), (.12 * x, s * 1.0, 0)], 5), [.06] * 16)]) for s, x in ((1, -1), (-1, 1))]); cu = lambda P: np.minimum(coil(P), ends(P))
    def p(q): o = stone(q, 'topaz', 8, .5, .16, True); g = ss(.55, 1, fbm(q.P * V(1, .4, 1), 5, 3)); o['e'] = o['e'] + ramp(g, '#6a3a06', '#ffd060') * .55; c = metal(q, *COPPER, seed=4); v = ss(.58, .72, fbm(q.P, 4, 9) + .3 * q.low); c = over(c, plain(ramp(noise(q.P, 14, 2), '#1f4a40', '#4f8a72'), .9), v * .55); return over(o, c, ss(.03, .005, cu(q.P)))
    return [piece('Stone', 'fine_live_current', lambda P: np.minimum(core(P), cu(P)), p, (-.8, -1.4, -.8), (.8, 1.4, .8), 9000, 512, 150, 34)], []

def overcharge():
    """A topaz too full to hold it: spikes on every side, and arcs that never stop finding the next one."""
    n = rnd_planes(16, 9); n = n / np.linalg.norm(n, axis=1)[:, None]; g = np.random.default_rng(5); ln = g.uniform(.95, 1.28, 16); sp = lambda P: join([crystal(P, a * .15, a * l, .165, 5, .72, ph=i) for i, (a, l) in enumerate(zip(n, ln))])
    def p(q): o = stone(q, 'topaz', 9, .3, -.02, True); r = L(q.P); k = ss(.78, .36, r); h = ramp(k, '#7a4408', '#ffb52e', '#fff3c0'); o['e'] = o['e'] + h * (k * .95)[:, None]; o['c'] = mix(o['c'], h, k * .7); return over(o, plain(ramp(ss(.9, 1.2, r), '#ffcf5a', '#fffbe0'), .2, .5), ss(.98, 1.22, r) * .6)
    out = [piece('Stone', 'fine_overcharge', sp, p, (-1.35,) * 3, (1.35,) * 3, 4000, 512, 120, 22)]; arcs = []; order = [(0, 3), (5, 8), (10, 13), (2, 7), (6, 11), (9, 14), (1, 4), (12, 15)]
    def zig(a, b, s):
        g = np.random.default_rng(s); t = np.linspace(0, 1, 9); u = (a + b) / 2; u = u / max(np.linalg.norm(u), .2); p = a[None] * (1 - t[:, None]) + b[None] * t[:, None] + u * (np.sin(t * PI) * .20)[:, None] + g.normal(0, .075, (9, 3)) * np.sin(t * PI)[:, None] ** .5; p[0], p[-1] = a, b; return p
    for i in range(8):
        a = n[order[i][0]] * ln[order[i][0]] * .97; c = np.argsort(-(n @ n[order[i][0]]))[1 + i % 3]; b = n[c] * ln[c] * .97; z = zig(a, b, i + 20); m = z.mean(0); arcs.append(f'Arc{i}'); lo, hi = z.min(0) - .08, z.max(0) + .08; rs = .034 + .012 * np.sin(np.arange(9) * 2.1)
        out.append(piece(f'Arc{i}', 'fx_overcharge', lambda P, z=z, rs=rs: rod(P, z, rs), lambda q: plain(np.ones((len(q.P), 3)) * rgb('#fff2b0'), .5, 1.), lo, hi, 260, 64, 64, 60, m))
    def flick(t): k = int(round(t * 24)); return {a: {'s': [1. if (k // 3 * 7 + i * 5) % 11 < 6 else .001] * 3} for i, a in enumerate(arcs)}
    return out, [Anim('idle', 33 * 3 / 24, flick, 24)]

def marked_prey():
    """The hunter's eye: once it is on you it stays."""
    e = np.vstack([curve([(-1.22, -.10), (-.62, .46), (0, .66), (.62, .50), (1.22, .10)], 9)[:-1], curve([(1.22, .10), (.62, -.46), (0, -.66), (-.62, -.50), (-1.22, -.10)], 9)[:-1]])[::-1]
    slit = lambda P: (np.abs(P[:, 0]) / .13 + np.abs(P[:, 1]) / .46 - 1) * .11; r2 = lambda P: np.hypot(P[:, 0], P[:, 1])
    def f(P): d = pillow(P, outline(P, e), .62, .52); z = np.abs(P[:, 2]); d = smax(d, -np.maximum(np.abs(r2(P) - .50) - .035, .30 - z), .02); d = smax(d, -np.maximum(slit(P), .34 - z), .02); a = np.arctan2(P[:, 1], P[:, 0]) / (PI / 2); m = np.abs(a - np.round(a)) * r2(P) * PI / 2; return smax(d, -np.maximum(np.maximum(m - .03, np.abs(r2(P) - .60) - .10), .2 - z), .02)
    def p(q): o = stone(q, 'amethyst', 10, .2); r = r2(q.P); a = np.arctan2(q.P[:, 1], q.P[:, 0]); ir = np.clip(.45 + .5 * noise(np.c_[np.cos(a) * 7, np.sin(a) * 7, r * 2], 1, 3) + .35 * ss(.18, .46, r) - .8 * q.low, 0, 1); i = ramp(ir, *STONE['amethyst'][1:], '#cfa6e2'); o = over(o, plain(i, .15, .35), ss(.49, .45, r)); return over(o, plain(np.ones((len(r), 3)) * rgb('#0b0312'), .3), ss(.02, -.01, slit(q.P)))
    return [piece('Stone', 'fine_marked_prey', f, p, (-1.35, -.8, -.65), (1.35, .8, .65), 6000, 512, 140, 40)], []

def executioner():
    """An amethyst guillotine: the stone is the blade's weight, the steel is what falls."""
    body = np.array([(-.74, .74), (-.74, -.98), (.74, -.30), (.74, .74)]); edge = lambda P: (P[:, 1] + .98 - (P[:, 0] + .74) * (.68 / 1.48)) * .909
    def blade(P): z = np.abs(P[:, 2]); e = edge(P); return np.maximum(np.maximum(np.abs(P[:, 0]) - .78, z - .035 - .30 * np.clip(e, 0, .30)), np.maximum(-e, e - .62))
    stone_ = lambda P: np.maximum(bevel(P, outline(P, body), .8, .40), .42 + .06 * np.sin(P[:, 0] * 9) * 0 - edge(P)); beam = lambda P: np.maximum(np.maximum(np.abs(P[:, 0]) - .92, np.abs(P[:, 1] - .82) - .16), np.maximum(np.abs(P[:, 2]) - .34, (np.abs(P[:, 0]) + np.abs(P[:, 1] - .82) + np.abs(P[:, 2]) - 1.28) * .577)); ring = lambda P: np.hypot(np.hypot(P[:, 0], P[:, 1] - 1.08) - .17, P[:, 2]) - .06
    pins = lambda P: join([ball(np.c_[P[:, :2], np.abs(P[:, 2])], V(x, .82, .33), .075) for x in (-.62, 0, .62)]); strap = lambda P: np.maximum(np.maximum(np.abs(np.abs(P[:, 0]) - .66) - .10, np.abs(P[:, 2]) - .30), np.maximum(P[:, 1] - .7, .12 - edge(P) + 0 * P[:, 0])); iron = lambda P: join([beam(P), ring(P), pins(P), strap(P)])
    def p(q):
        o = stone(q, 'amethyst', 11, .22, .05, True); s = metal(q, *STEEL, seed=5); e = edge(q.P); s = over(s, dict(c=np.ones((len(e), 3)) * rgb('#e6e9f0'), r=.2, m=.7), ss(.10, .06, e + .02 * noise(q.P, 12, 4)) * .8); st = ss(.62, .75, fbm(q.P, 4, 12)) * ss(.0, .2, e); s = over(s, plain(ramp(noise(q.P, 10, 1), '#25101c', '#3f1c28'), .7), st * .8); o = over(o, s, ss(.012, .0, blade(q.P)) * (stone_(q.P) > .004)); return over(o, metal(q, *IRON, seed=6, rust=.42), ss(.02, .004, iron(q.P)))
    return [piece('Stone', 'fine_executioner', lambda P: join([stone_(P), blade(P), iron(P)]), p, (-1.05, -1.15, -.55), (1.05, 1.4, .55), 7000, 512, 140, 26)], []

def kill_window():
    """A dial with one bright second on it, and the hand that is always just leaving it."""
    A = [PI / 2 - k * PI / 6 for k in range(12)]; tick = lambda P, ks: join([crystal(P, (math.cos(A[k]) * .70, math.sin(A[k]) * .70, 0), (math.cos(A[k]) * (1.26 if k % 3 == 0 else 1.05), math.sin(A[k]) * (1.26 if k % 3 == 0 else 1.05), 0), .135 if k % 3 == 0 else .105, 4, .62, .14, flat=1.2) for k in ks])
    band = lambda P: (np.hypot(np.hypot(P[:, 0], P[:, 1]) - .72, P[:, 2]) - .075)
    def p(q): o = stone(q, 'amethyst', 12, .28, .08, True); return over(o, metal(q, *STEEL, seed=7), ss(.02, .004, band(q.P)))
    dial = piece('Dial', 'fine_kill_window', lambda P: np.minimum(tick(P, range(2, 12)), band(P)), p, (-1.35, -1.35, -.3), (1.35, 1.35, .3), 6000, 512, 150, 24)
    sec = piece('Second', 'fx_kill_window', lambda P: np.minimum(tick(P, (0, 1)), np.maximum(np.maximum(np.hypot(P[:, 0], P[:, 1]) - .66, np.abs(P[:, 2]) - .02), np.maximum(-P[:, 0], -(P[:, 1] - P[:, 0] * .577) * .866))), lambda q: plain(ramp(np.clip(L(q.P) / 1.25, 0, 1), '#8a4ad0', '#d8a4ff', '#fdf2ff'), .2, .95), (-.2, -.1, -.3), (.95, 1.35, .3), 900, 128, 90, 24)
    hand = lambda P: join([np.maximum(crystal(P, (0, -.30, 0), (0, 1.02, 0), .095, 4, .42, .1, flat=.8), -9 + 0 * P[:, 0]), crystal(P, (-.24, .14, 0), (.24, .14, 0), .05, 4, .3, .1), ball(P, V(0, -.34, 0), .085)]); boss = lambda P: egg(P, V(0, 0, 0), (.19, .19, .24))
    hd = piece('Hand', 'fine_kill_window_hand', lambda P: np.minimum(hand(P), boss(P)), lambda q: over(metal(q, *STEEL, seed=8), stone(q, 'amethyst', 3, .35, .2), ss(.02, 0, boss(q.P))), (-.32, -.5, -.3), (.32, 1.05, .3), 1500, 256, 120, 26); return [dial, sec, hd], idle(12, spin('Hand', 12, 2, -1, 12), fps=24)

def prism():
    """White light goes in; every status comes out, and goes round it."""
    a = V(PI / 2, PI / 2 + 2 * PI / 3, PI / 2 - 2 * PI / 3); n = -np.c_[np.cos(a), np.sin(a), 0 * a]; body = lambda P: np.maximum(np.maximum(planes(P + V(0, .06, 0), n, np.full(3, .54)), np.abs(P[:, 2]) - .44), (planes(P + V(0, .06, 0), n, np.zeros(3)) + np.abs(P[:, 2]) - .92) * .707)
    cr = lambda P: planes(P + V(0, .06, 0), -n, np.full(3, 1.01))
    pr = piece('Prism', 'fx_prism', lambda P: np.maximum(body(P), cr(P)), lambda q: plain(np.clip(.45 + .55 * np.cos(2 * PI * (q.P[:, 1:2] * .7 + q.P[:, :1] * .35 + V(0, .33, .67))), 0, 1) * .8 + .15, .06, .5), (-1.1, -1, -.55), (1.1, 1.1, .55), 900, 256, 120, 20)
    COL = [('#5a1404', '#e8661a', '#ffd08a'), ('#123a10', '#5cb43a', '#d6f59a'), ('#123a78', '#58b0f0', '#e4f8ff'), ('#6a4404', '#f0b428', '#fff4b0'), ('#4a2a80', '#c08af0', '#fbeaff'), ('#3a0410', '#a81c34', '#f07a80')]; ring = Node('Ring'); tilt = Node('Tilt', r=(66, 0, -14)); tilt.add(ring)
    for i, c in enumerate(COL):
        b = i * PI / 3; o = V(math.cos(b) * 1.14, math.sin(b) * 1.14, 0); d = V(-math.sin(b), math.cos(b), 0); ring.add(piece(f'Shard{i}', f'fine_prism_{i}', lambda P, o=o, d=d, i=i: crystal(P, o - d * .28, o + d * .33, .13, 5, .6, .16, i), lambda q, c=c, o=o: plain(ramp(np.clip(.45 + .30 * q.N[:, 1] + .2 * q.N[:, 0] + .4 * q.edge + .6 * (fbm(q.P, 5, 2) - .5), 0, 1), *c), .15, .75), o - .36, o + .36, 90, 64, 48, 20))
    return [pr, tilt], idle(8, spin('Ring', 8), lambda t: {'Prism': {'t': (0, .035 * math.sin(t / 8 * 4 * PI), 0)}})

def hemorrhage():
    """An emerald that won't stop running."""
    c = lambda s: [(-.80 * s, .36 * s), (-.80 * s, .78 * s), (-.58 * s, .98 * s), (.58 * s, .98 * s), (.80 * s, .78 * s), (.80 * s, .36 * s)]; body = np.array(c(1.) + [(.80, -.20), (-.80, -.20)]); DR = [(-.60, -.62, .15), (-.20, -.95, .17), (.22, -.42, .14), (.60, -.74, .15)]
    def f(P): d = outline(P, body); s = bevel(P, d, .75, .36); st = np.maximum(outline(P, body * V(.62, .62) + V(0, .15)), .30 - np.abs(P[:, 2])); s = smax(s, -(st), .02); r = join([join([cone(P, (x, .05, 0), (x, y, 0), r * 1.15, r * .72), ball(P * V(1, .8, 1), V(x, y * .8, 0), r)], .08) for x, y, r in DR], .07); return smin(smin(s, r, .13), rod(P, [(-.20, -1.18, 0), (-.20, -1.36, 0)], [.035, .13], .05), .02)
    return [piece('Stone', 'fine_hemorrhage', f, lambda q: over(stone(q, 'emerald', 29, .22, 0, True), stone(q, 'emerald', 29, .24, .05), ss(-.12, -.24, q.P[:, 1])), (-1, -1.6, -.55), (1, 1.1, .55), 6000, 512, 144, 34)], []

def blood_frenzy():
    """Torn open by three claws, and wet inside."""
    o_ = np.array([(-.46, 1.16), (.06, 1.02), (.40, 1.24), (.74, .86), (.84, .40), (1.0, .10), (.82, -.46), (.56, -.84), (.24, -1.26), (-.20, -1.02), (-.60, -.98), (-.78, -.48), (-1.0, -.10), (-.88, .42), (-.86, .86)])[::-1]
    G = [curve([(-.78 + s, .92 - abs(s) * .3), (-.38 + s, .32), (-.10 + s, -.30), (.02 + s, -1.02 + abs(s) * .3)], 5) for s in (-.12, .38, .88)]
    def gash(P): z = np.abs(P[:, 2]); q = []; w = (.10, .15, .11); return join([rod(np.c_[P[:, :2], np.maximum(.42 - z, 0) * .42], np.c_[g, 0 * g[:, :1]], w[i] * np.sin(np.linspace(.12, .97, len(g)) * PI) ** .7) for i, g in enumerate(G)])
    stone_ = lambda P: bevel(P, outline(P, o_), .72, .42) + .02 * (fbm(P, 5, 3) - .5); dr = lambda P: join([rod(np.c_[P[:, :2], np.abs(P[:, 2])], [(x, y, .30), (x + .02, y - l, .33), (x + .02, y - l - .05, .32)], [.03, .05, .075]) for x, y, l in ((.08, -.52, .30), (.52, -.38, .42), (-.30, -.45, .22))], .03); f = lambda P: np.minimum(smax(stone_(P), -gash(P), .025), dr(P))
    def p(q): o = stone(q, 'emerald', 14, .22, .04, True); k = np.maximum(ss(.05, .0, gash(q.P)), ss(.03, 0, dr(q.P))); b = ramp(np.clip(.55 - .5 * q.low + .7 * (fbm(q.P, 6, 4) - .5) + .6 * q.edge, 0, 1), '#1c0206', '#5a0812', '#a0141e', '#d8504a'); return over(o, plain(b, .10, .3), k)
    return [piece('Stone', 'fine_blood_frenzy', f, p, (-1.2, -1.35, -.55), (1.2, 1.35, .55), 8000, 512, 140, 26)], []

def bursting_heart():
    """An emerald heart coming apart round the red one beating in it."""
    h = heart2()[::-1]; base = lambda P: bevel(P, outline(P, h), .72, .50); g = np.random.default_rng(21); pts = np.vstack([np.c_[np.cos(t := np.arange(9) * 2 * PI / 9 + .35) * .72, np.sin(t) * .68 + .02, .26 * (-1.) ** np.arange(9)], [(0.05, .1, .5), (0, .05, -.5), (-.35, .2, .45), (.35, .15, -.45), (.32, -.2, .45), (-.3, -.25, -.45)]]); mv = lambda c: c * V(.38, .38, .75); core2 = heart2(.62)[::-1]; core = lambda P: pillow(P, outline(P, core2), .34, .36)
    ball2 = lambda q: egg(q, V(0, .06, 0), (.52, .50, .32)); hollow = lambda q: np.maximum(base(q), -ball2(q)); F = lambda P: cells(P, hollow, pts, mv, .03)
    def p(q): o = stone(q, 'emerald', 15, .28, .08, True); _, w, b = F(q.P - q.N * .004); r = L(q.P); k = b * ss(1.05, .45, r); c = ramp(k, '#0b4428', '#6a1018', '#d8503a'); return over(o, plain(c, .25, .6), k * .85)
    sh = piece('Shell', 'fine_bursting_heart', lambda P: F(P)[0], p, (-1.5, -1.5, -1), (1.5, 1.4, 1), 6500, 512, 120, 22); co = piece('Heart', 'fx_bursting_heart', core, lambda q: plain(ramp(np.clip(.4 + .5 * q.thin + .5 * (fbm(q.P, 5, 2) - .5), 0, 1), '#220207', '#680a14', '#b03428'), .15, .8), (-.75, -.85, -.45), (.75, .65, .45), 1500, 256, 80, 50)
    def beat(t): u = t % 1.2; k = math.exp(-((u - .15) / .07) ** 2) + .65 * math.exp(-((u - .42) / .08) ** 2); s = 1 + .16 * k; e = 1 + .07 * (math.exp(-((u - .20) / .08) ** 2) + .65 * math.exp(-((u - .47) / .10) ** 2)); return {'Heart': {'s': [s] * 3}, 'Shell': {'s': [e] * 3}}
    return [sh, co], idle(1.2, beat, fps=24)

GEMS = [furnace_heart, wildfire, conflagration, blight, plague_heart, bottomless, avalanche, shatter, absolute_zero, storm_herald, live_current, overcharge, marked_prey, executioner, kill_window, prism, hemorrhage, blood_frenzy, bursting_heart]
def job(fn):
    name = fn.__name__; root = Node(name); gem = root.add(Node('Gem')); gem.r = mat_to_quat(Rx(-90)[:3, :3]); parts, anims = fn(); gem.add(*parts); path = os.path.join(OUT, name + '.glb')
    if not os.path.exists(path + '.import') and not os.environ.get('OUT'):               # new: its pictures stay inside the file (the editor fills in the rest)
        open(path + '.import', 'w').write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\n' + 'gltf/embedded_image_handling=3\ngltf/texture_map_mode=1\n')
    write_glb(path, root, anims, smooth_tex=True, indexed=True); print(name, os.path.getsize(path) // 1024, 'KB', flush=True)
if __name__ == '__main__':
    todo = [g for g in GEMS if not sys.argv[1:] or g.__name__ in sys.argv[1:]]
    with ProcessPoolExecutor(4) as ex: list(ex.map(job, todo))
