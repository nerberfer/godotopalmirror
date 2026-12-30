"""The named armour and boots (notes/parts.md): assets/models/parts/<id>.glb, one look an effect, out of the held gear's materials.
Laid out like the plain ones (tools/models/wares_rig.py): hung from its origin, front +Z, metres; armour on its bar, boots a pair
tied by their tops. Each body is one volume (hands.Vol) painted in 3D, so no seam shows; plates, straps and bands are laid on its
surface (`loop`, `front`). Meshes named Fx* carry one see-through or shining material, fx_<name> (shaders/parts/<name>.gdshader).
  python3 tools/weapon_models/parts/wear.py [id ...]     (none = all; about a minute; then item_pictures.gd and --import)"""
import sys, os
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', 'gear'))
from concurrent.futures import ProcessPoolExecutor
from kit import *
import kit, hands
from hands import Vol, Srf3, smax, pn, stitched, facing, rivet, thin_and_unwrap, texels, measure, WOOL, FRIEZE, LINEN, TRIM
from glb_kit import Anim, quat, mat_to_quat
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', 'assets', 'models', 'parts') + os.sep
DEN = 950.                       # texels a metre on a body
unit = lambda a: np.asarray(a, float) / np.linalg.norm(a)

# ================================================================ surfaces
def noise(P, mm, seed=1):
    """Smooth noise in space, about one unit strong."""
    g = gaussian_filter(np.random.default_rng(seed).normal(size=(32,) * 3), 1., mode='wrap'); g /= g.std(); P = np.asarray(P, float)
    return hands.map_coordinates(g, (P.reshape(-1, 3) / (mm / 1000) * 1.6).T % 32, order=1, mode='grid-wrap').reshape(P.shape[:-1])
def seal(v, k=.6): v.H = gaussian_filter(v.H, k); v.soft = gaussian_filter(v.H, 4.); v.g = np.gradient(gaussian_filter(v.H, 1.5)); return v
def normal(v, p): p = np.atleast_2d(p); n = -np.stack([v.at(g, p) for g in v.g], 1); return n / np.maximum(np.linalg.norm(n, axis=1), 1e-9)[:, None]
def hit(v, o, d, far=.5):
    """Where a ray first meets the body, and which way it faces there."""
    o, d = np.asarray(o, float), unit(d); t = np.arange(0, far, v.vox / 3); a = v.at(v.H, o + d * t[:, None]) > 0; p = o + d * t[np.argmax(a)] if a.any() else o; return p, normal(v, p)[0]
def front(v, x, y, s=1): return hit(v, (x, y, .3 * s), (0, 0, -s))
def scoop(v, c, r, k=.006, p=2.):
    """A hollow; painted black (v.dark)."""
    d = (1 - pn(p, *[(v.G[..., i] - c[i]) / r[i] for i in range(3)])) * min(r); v.H = -smax(-v.H, d.astype(np.float32), k); v.dark = getattr(v, 'dark', []) + [(np.array(c, float), np.array(r, float), p)]
def bake(me, name, v, tris, base, rough, paint, den=DEN, metal=0., seed=61, glow=None, depth=1.6, keep=None):
    """The body's mesh and its picture. glow(s): how much of its own light each spot gives, with its colour (h, w, 3), 0..255."""
    H = v.H if keep is None else np.minimum(v.H, keep); H = np.pad(H, 1, constant_values=-.02)
    V, F, _, _ = measure.marching_cubes(H, 0, spacing=(v.vox,) * 3); V = V + v.lo - v.vox; A, B, C = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    if np.einsum('ij,ij->i', A, np.cross(B, C)).sum() < 0: F = F[:, ::-1]
    V, F, uv = thin_and_unwrap(V, F, tris); side, where = texels(V, F, uv, den); s = Srf3(side, where, base, seed, den, rough, False, v); s.m[:] = metal; s.N = normal(v, s.P); paint(s)
    for c, r, p in getattr(v, 'dark', []): s.lay('#0b0807', s.full(np.clip((1.12 - pn(p, *[(s.P[:, i] - c[i]) / r[i] for i in range(3)])) * 9, 0, 1)), .95, 0)
    em = glow(s) if glow else None; s.fill(); mt = dressed('fine_' + name, s, depth=depth, ao=.4)
    if em is not None:
        ix = distance_transform_edt(~s.ok, return_indices=True)[1]; mt.emissive = (1.6,) * 3; mt.emissive_img = kit._jpg(em[ix[0], ix[1]])
    g = me._g(mt); g[0].extend(V[F].reshape(-1, 3)); g[1].extend(uv.reshape(-1, 2)); return mt
def worn(s, v, hi=1.45, lo='#120c08', k=.7):
    """Rubbed on what stands out, dark in what is sunk."""
    b = s.full((v.at(v.H, s.P) - v.at(v.soft, s.P)) / .0022); s.lay(hi, np.clip(b * .6 - .12 + .16 * s.n(3, 22), 0, 1) * k, None); s.lay(lo, np.clip(-b * .9 + .12 * s.n(4, 16), 0, 1) * .8, .92)
def hide(s, v, grain=3.2):
    d1, d2, j = s.cells(grain); e = np.clip((d2 - d1) * 3, 0, 1); m = .35 + .65 * cover(s.n(9, 40), .5, 1.2); s.H += .10 * e * m; s.lay(.74, (1 - e) * m * .8, .8); s.tone(.08 * s.n(1, 55) + .07 * s.n(2, 5)); worn(s, v, 1.3)
    s.lay(1.5, cover(s.n(5, 26, oct=4), .14, .8) * .4, .5); s.lay('#241710', cover(s.n(8, 38), .28, 1.4) * .55, .85); s.lay(.5, s.lines(int(s.hw[0] * s.hw[1] / 5200), 14, .9, .8, 6) * .7, None, None, -.2)
def steel(s, v, scale=.3, rust=.10, dark='#25252a', scr=300, marks=15.):
    s.forge(scale, rust, .3, .9, marks, scr, dark); worn(s, v, 1.35, '#141318', .6)
def cloth(s, v, thread=2.6):
    """Coarse weave with its stains."""
    P = s.P; a = np.arctan2(P[:, 0], P[:, 2]) * .15; w = s.full(np.sin(a / thread * 1000 * PI) * np.sin(P[:, 1] / thread * 1000 * PI)); s.H += .08 * w; s.tone(.09 * w + .13 * s.n(1, 50) + .08 * s.n(2, 6)); worn(s, v, 1.3, '#17110c', .5); s.lay('#2b2016', cover(s.n(8, 34, oct=4), .30, 1.3) * .55, .95)
def mail(s, u, w, r=.0105, col='#7b7d84', rust=.08):
    """Riveted rings in rows, on the coordinates u round and w down (metres)."""
    h = np.zeros(len(s.P)); lit = np.zeros(len(s.P))
    for row in range(2):
        x = ((u / r + .5 * row) % 1 - .5) * 2; y = ((w / r + .5 * row) % 1 - .5) * 2; q = np.hypot(x, y); k = np.clip(1 - np.abs(q - .78) / .30, 0, 1); z = k ** .5 * (.72 + .28 * np.sin(np.arctan2(y, x) + row * PI)); h = np.maximum(h, z); lit = np.maximum(lit, k ** .5)
    s.H += s.full(h) * 1.1; s.lay(col, s.full(lit) * .95, .40, .55); s.tone(.13 * s.n(1, 40) + .06 * s.n(3, 4)); s.lay('#4a2f21', cover(s.n(2, 22, oct=4), rust, .8) * .6, .9, .1); s.lay('#0d0c0e', cover(s.n(6, 45), .25, 1.4) * .4)
def around(P): return np.arctan2(P[:, 0], P[:, 2]) * .155, P[:, 1]
def sleeved(P):
    """The same on a body with sleeves: the coordinates run round and down each sleeve."""
    u, w = around(P); sd = np.sign(P[:, 0]); q = P - np.stack([sd * .150, np.full(len(P), -.085), 0 * sd], 1); d = np.stack([sd * .62, np.full(len(P), -.785), 0 * sd], 1); l = (q * d).sum(1); o = q - l[:, None] * d; k = np.abs(P[:, 0]) > .165 - .12 * np.clip(P[:, 1] + .13, -.2, .05)
    k &= P[:, 1] > -.27; e = np.stack([sd * .785, np.full(len(P), .62), 0 * sd], 1); return np.where(k, np.arctan2(o[:, 2], (o * e).sum(1)) * .055, u), np.where(k, -l, w)

def _own(fn):
    def get():
        if fn.__name__ not in kit._m: kit._m[fn.__name__] = dressed('fine_wear_' + fn.__name__.lower(), fn())
        return kit._m[fn.__name__]
    return get
@_own
def GAMB(): return hands._weave('#7b7048', 185, 30, deep=.16)
@_own
def RED(): return hands._weave('#6b2a22', 186, 40, deep=.14)

# ================================================================ pieces laid on
def solid(me, mt, g, th, uv=None, back=None, out=None):
    """A grid of points as a sheet th thick (a number, or one a point); its face toward out (one direction, or one a point)."""
    g = np.asarray(g, float); flip = out is not None and (np.cross(np.gradient(g, axis=1), np.gradient(g, axis=0)) * out).sum() < 0; g = g[:, ::-1] if flip else g; uv = (lambda i, k, f=uv: f(i, 1 - k)) if flip and uv else uv; R, C = g.shape[:2]; n = np.cross(np.gradient(g, axis=1), np.gradient(g, axis=0)); n /= np.maximum(np.linalg.norm(n, axis=2), 1e-9)[..., None]; b = g - n * (th if np.isscalar(th) else np.asarray(th)[..., None])
    lu = np.r_[0, np.cumsum(np.linalg.norm(np.diff(g[R // 2], axis=0), axis=1))]; lv = np.r_[0, np.cumsum(np.linalg.norm(np.diff(g[:, C // 2], axis=0), axis=1))]; U = lambda i, k: uv(i / (R - 1), k / (C - 1)) if uv else (lu[k] * PX / mt.tw, lv[i] * PX / mt.th)
    for i in range(R - 1):
        for k in range(C - 1): q = [(i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k)][::-1]; me.quad(mt, *[g[a] for a in q][::-1], *[U(*a) for a in q][::-1]); me.quad(back or mt, *[b[a] for a in q], *[U(*a) for a in q])
    e = [(0, k) for k in range(C)] + [(i, C - 1) for i in range(1, R)] + [(R - 1, k) for k in range(C - 2, -1, -1)] + [(i, 0) for i in range(R - 2, 0, -1)]
    for p, q in zip(e, e[1:] + e[:1]):
        if np.linalg.norm(g[p] - g[q]) > 1e-6: me.quad(mt, g[q], g[p], b[p], b[q], U(*q), U(*p), U(*p), U(*q))
def strip(me, mt, path, nrm, wid, th=.003, uv=None, cup=0., cols=2, n=6):
    """A strap or tail along a path, facing nrm (one, or one a point), wid wide at each point; cup: its edges bent back."""
    k = len(path); P = cr(path, n); t = np.linspace(0, 1, len(P)); N = np.asarray(nrm, float); N = np.repeat(N[None], k, 0) if N.ndim == 1 else N; N = np.stack([np.interp(t, np.linspace(0, 1, k), N[:, i]) for i in range(3)], 1); W = np.interp(t, np.linspace(0, 1, len(wid)), wid); T_ = np.gradient(P, axis=0); S_ = np.cross(N, T_); S_ /= np.linalg.norm(S_, axis=1)[:, None]; N = np.cross(T_, S_); N /= np.linalg.norm(N, axis=1)[:, None]
    x = np.linspace(-1, 1, cols + 1); solid(me, mt, [[p + s * w / 2 * a - m * cup * w * a * a for a in x] for p, s, w, m in zip(P, S_, W, N)], th, uv, None, N[:, None]); return P
def ringof(v, c, n, up, a, off=0., far=.32, smooth=2):
    """The body's outline in the plane through c across n, at the angles a from `up`, `off` along n."""
    n = unit(n); e1 = unit(np.asarray(up, float) - n * np.dot(up, n)); e2 = np.cross(n, e1); d = np.cos(a)[:, None] * e1 + np.sin(a)[:, None] * e2; r = np.arange(far, .004, -v.vox / 2); o = np.asarray(c, float) + n * off; q = v.at(v.H, (o + d[:, None] * r[None, :, None]).reshape(-1, 3)).reshape(len(a), -1) > 0; R = r[np.argmax(q, 1)]; ok = q.any(1); R = np.interp(np.arange(len(a)), np.flatnonzero(ok), R[ok]) if ok.any() else R * 0
    full = abs(abs(a[-1] - a[0]) - 2 * PI) < 1e-6
    for _ in range(smooth): R = np.convolve(np.r_[R[-3:-1], R, R[1:3]] if full else np.r_[R[:1], R[:1], R, R[-1:], R[-1:]], [.1, .2, .4, .2, .1], 'valid')
    return o, d, R
def loop(me, mt, v, c, n, w, lift=(.003, .003), up=(0, 0, 1), arc=(0, 2 * PI), segs=40, th=.004, tilt=None, bulge=.001, far=.32, wave=None, rows=3):
    """A band, or a plate, lying on the body round c, w wide along n. lift: how proud its first and last edge stand;
    arc: which part of the way round; wave(a): its far edge moved along n."""
    a = np.linspace(*arc, segs + 1); g = []
    for i in range(rows + 1):
        t = i / rows; o, d, R = ringof(v, c, n, up, a, (t - .5) * w, far); l = lift[0] + (lift[1] - lift[0]) * t + bulge * math.sin(PI * t); m = np.array([wave(x) for x in a]) * t if wave else np.zeros(len(a)); g.append(o + d * (R + l)[:, None] + unit(n) * m[:, None])
    solid(me, mt, g, th, None, None, d[None]); return g
def rod(me, mt, pts, r, sides=6, n=6): P = cr(pts, n); me.tube(mt, P, np.interp(np.linspace(0, 1, len(P)), np.linspace(0, 1, len(np.atleast_1d(r))), np.atleast_1d(r)), sides); return P
def hoop(me, mt, c, n, R, r, segs=20, sides=6): lathe_ring(me, mt, facing(np.asarray(c, float), np.asarray(n, float), (.1, .2, .97)), R, r, segs, sides)
def lathe_ring(me, mt, m, R, r, segs, sides): kit.ring(me, mt, R, r, 0., m, segs, sides)
def buckle(me, mt, p, n, w=.034, h=.030, r=.0032): m = facing(p + n * .004, n, (0, 1, 0)); q = [(-w / 2, 0, -h / 2), (w / 2, 0, -h / 2), (w / 2, 0, h / 2), (-w / 2, 0, h / 2), (-w / 2, 0, -h / 2)]; me.tube(mt, q, [r] * 5, 6, m); me.tube(mt, [(0, .001, h / 2), (0, .003, -h / 2 - .003)], [r * .8, r * .5], 5, m)
def lay(me, other, m=np.eye(4)):
    """Another mesh, placed."""
    for mt, (p, uv) in other.groups.items():
        g = me._g(mt); p = xf(m, p); uv = np.asarray(uv)
        if np.linalg.det(np.asarray(m)[:3, :3]) < 0: p, uv = p.reshape(-1, 3, 3)[:, ::-1].reshape(-1, 3), uv.reshape(-1, 3, 2)[:, ::-1].reshape(-1, 2)      # mirrored
        g[0].extend(p); g[1].extend(uv)
def place(p, y, z): """A frame at p, its +Y along y and its +Z toward z."""; y = unit(y); x = unit(np.cross(y, z)); m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, y, np.cross(x, y), p; return m
def flatmat(name, col, glow=0.): m = Material(name, None, tuple(c / 255 for c in rgb(col)) + (1.,)); m.emissive = tuple(glow * c / 255 for c in rgb(col)) if glow else None; return m
def turn(m): return mat_to_quat(np.asarray(m)[:3, :3])

# ================================================================ armour
YS = [-.50, -.44, -.38, -.31, -.24, -.16, -.10, -.04]
FIT = {'coat': ([.176, .168, .154, .142, .154, .170, .164, .150], [.108, .102, .092, .084, .094, .104, .094, .080]), 'plate': ([.170, .158, .140, .130, .152, .168, .160, .146], [.104, .098, .086, .080, .100, .114, .100, .080])}
def torso(fit='coat', hem=-.45, sleeve=.115, disp=None, p=2.3, cuff=.050, vox=.0032):
    """A body to wear, empty: open at the neck, the cuffs and the hem."""
    v = Vol((-.30, -.52, -.17), (.30, .03, .19), vox); x, y, z = (v.G[..., i] for i in range(3)); Y = v.ax[1][None, :, None]; RX, RZ = (np.interp(Y, YS, q) for q in FIT[fit]); H = (1 - pn(p, x / RX, z / RZ)) * np.minimum(RX, RZ); H = -smax(-H, y + .052 + .30 * np.maximum(np.abs(x) - .05, 0) ** 1.15, .03)
    for sd in (-1, 1):
        H = v.limb([(sd * .055, -.047, -.006, .034), (sd * .135, -.082, 0, .048)], .03, H.astype(np.float32))
        if sleeve: e = np.array([sd * .150, -.085, 0]) + np.array([sd * .62, -.785, 0]) * sleeve; H = v.limb([(sd * .145, -.085, 0, .054), (*e, cuff)], .02, H)
    if disp: H = H + disp(v.G) * np.clip(1 - np.abs(H) / .03, 0, 1)
    H = np.minimum(H, y - hem); v.H = H.astype(np.float32)
    for sd in (-1, 1) if sleeve else ():
        d = np.array([sd * .62, -.785, 0]); e = np.array([sd * .150, -.085, 0]) + d * sleeve; v.H = np.minimum(v.H, np.where((sd * x > .12), (e - v.G) @ d.astype(np.float32), 1).astype(np.float32)); scoop(v, e + d * .004, (cuff * .84,) * 3)
    scoop(v, (0, .004, .016), (.072, .066, .072)); scoop(v, (0, hem - .004, 0), (np.interp(hem, YS, FIT[fit][0]) * .78, .036, np.interp(hem, YS, FIT[fit][1]) * .74)); return seal(v)
def folds(k=.004, seed=3):
    """Cloth: soft folds hanging from the shoulders, gathered at the belt."""
    def f(P): a = np.arctan2(P[..., 0], P[..., 2]); y = P[..., 1]; g = np.exp(-((y + .31) / .06) ** 2); low = np.clip((-.31 - y) / .14, 0, 1); return k * (1.1 * np.sin(a * 11 + 2.2 * np.sin(a * 3) + 6 * y) * (g * .8 + low * 1.2) + .9 * noise(P * (1, .45, 1), 60, seed))
    return f
def hanger(me): me.tube(ASH(), [(-.105, -.030, 0), (.105, -.030, 0)], [.009] * 2, 8); me.tube(CORD(), [(-.075, -.024, 0), (-.012, .024, 0), (0, .030, 0), (.012, .024, 0), (.075, -.024, 0)], [.0045] * 5, 6)
def belt(me, v, y=-.306, w=.032, mt=None, bk=None, tail=True):
    mt = mt or BLACKSTRIP(); loop(me, mt, v, (0, y, 0), (0, 1, 0), w, (.0062, .0062), segs=60); p, n = front(v, -.018, y); buckle(me, bk or BRASS(), p + n * .004, n, .036, w * 1.35)
    if tail: q, m = front(v, .030, y); strip(me, mt, [q + m * .007, q + m * .010 + (.016, -.012, 0), q + m * .008 + (.024, -.060, 0), q + m * .012 + (.026, -.105, 0)], m, [w * .8, w * .8, w * .8, w * .55], .003)
def collar(me, v, mt, r=.006, c=(0, -.036, .014), n=(0, .93, .36), R=(.074, .070)): a = np.linspace(0, 2 * PI, 33); e1, e2 = np.array([1., 0, 0]), unit(np.cross(unit(n), (1, 0, 0))); me.tube(mt, [np.array(c) + e1 * math.cos(q) * R[0] + e2 * math.sin(q) * R[1] + (0, .022 * abs(math.cos(q)) ** 2, 0) for q in a], [r] * 33, 7)

def ghost_step():
    """Uncommon, leather. You are half gone already: below the belt the jerkin is only long torn tails, bleaching to nothing."""
    me = new(); v = torso(hem=-.365, disp=folds(.003)); k = None
    def fade(P): return np.clip((-.24 - P[:, 1]) / .26 + .20 * noise(P, 46, 5), 0, 1)
    def paint(s):
        hide(s, v); P = s.P
        for x in (-.074, .074): d = np.where((np.abs(P[:, 1] + .19) < .13), np.abs(P[:, 0] - x - .10 * (P[:, 1] + .19) * np.sign(x)), 9); stitched(s, d * .55, P[:, 1], .0016, .011, '#a08a63', .9)
        s.lay('#8d9395', s.full(fade(P)) * .62, .85)
    bake(me, 'ghost_step', v, 5200, '#6d472c', .62, paint); belt(me, v, -.312, mt=BLACKSTRIP()); hanger(me)
    s = Srf(700, 128, '#6d472c', 7, 1900, .7, 0., False); Y, X = np.mgrid[0:700, 0:128] / np.array([700, 128])[:, None, None]; s.tone(.14 * s.n(1, 14, (4, 1)) + .08 * s.n(2, 2)); s.lay('#22160f', s.lines(60, 22, PI / 2, .1, 5, 2) * .8, .9, 0, -.3); t = np.clip(Y * 1.15 + .12 * s.n(6, 14), 0, 1); s.lay('#8f979b', t ** 1.7 * .95, .9); s.lay('#d6dee2', np.clip(t - .72, 0, 1) * 2.0, .9); k = dressed('fine_ghost_tail', s); g = np.random.default_rng(4)
    for ly, (m, L, w) in enumerate(((11, .150, .088), (10, .235, .070))):
        for i in range(m):
            a = 2 * PI * (i + .5 * ly) / m + g.uniform(-.08, .08); o, d, R = ringof(v, (0, -.330, 0), (0, 1, 0), (0, 0, 1), np.array([a, a + .01]), 0); n = d[0] * (1, 1, 1); p = o + n * (R[0] - .003 - .003 * ly); l = L * g.uniform(.72, 1.18); sw = np.cross((0, 1, 0), n) * g.uniform(-.022, .022)
            for h in (-1, 1): q = np.cross((0, 1, 0), n) * h * w * .20; strip(me, k, [p + q, p + q * 1.1 + n * .010 + (0, -l * .35, 0) + sw * .3, p + q * 1.25 + n * .020 + (0, -l * .7, 0) + sw * h, p + q * 1.5 + n * .017 + (0, -l * (1 if h > 0 else .78), 0) + sw * 2.2 * h], n, [w * .56, w * .50, w * .34, .002], .0025, lambda a_, b_: (b_, a_ * .98 + .01), .10)
    return Node('ghost_step', me), ()

def plated(v, me, lames=((-.330, .046), (-.366, .046), (-.402, .048)), mt=None, flare=.010, shoulders=3, trim=None):
    """The rest of a cuirass: the skirt of lames, and a pauldron of lames on each shoulder."""
    mt = mt or DARKPLATE()
    for i, (y, w) in enumerate(lames): loop(me, mt, v, (0, y, 0), (0, -1, 0), w, (.002 + .002 * i, .006 + flare * (.5 + .3 * i)), segs=40, th=.004, wave=lambda a: .010 * math.cos(a) ** 8 * (math.cos(a) > 0)); trim and loop(me, trim, v, (0, y - w * .46, 0), (0, -1, 0), .0055, (.0065 + .002 * i + flare * (.5 + .3 * i),) * 2, segs=40, wave=lambda a: .010 * math.cos(a) ** 8 * (math.cos(a) > 0), rows=2)
    for sd in (-1, 1): pauldron(me, mt, sd, shoulders, trim)
def dome(c, r, f0, f1, sd, k0=0., k1=0., z=1.25, rows=5, cols=14, dag=0.):
    """Part of an egg-shaped shell over a shoulder: from f0 to f1 degrees out from straight up, k0..k1 proud."""
    g = []
    for i in range(rows + 1):
        t = i / rows; q = []
        for x in np.linspace(-z, z, cols + 1): f = math.radians(f0 + (f1 - f0) * t + dag * math.cos(x) * t); u = np.array([sd * math.sin(f) * math.cos(x), math.cos(f) * math.cos(x), math.sin(x)]); q.append(np.array(c) * (sd, 1, 1) + u * (np.array(r) + k0 + (k1 - k0) * t))
        g.append(q)
    return np.array(g)
def pauldron(me, mt, sd, n=3, trim=None, c=(.142, -.098, 0), r=(.070, .066, .084), first=None, dag=6.):
    for i in range(n):
        k = .0045 * (n - i); f0, f1 = (-38, 34) if i == 0 else (18 + 30 * (i - 1), 60 + 30 * (i - 1)); g = dome(c, r, f0, f1, sd, k - .003, k + .003, dag=dag); solid(me, (first or PLATE()) if i == 0 else mt, g, .0035, out=np.array([sd, .6, 0]))
        if trim: rod(me, trim, g[-1], .0026, 5, 1)
def keel(P): return .013 * np.exp(-(np.abs(P[..., 0]) / .022)) * np.clip((P[..., 1] + .30) / .10, 0, 1) * np.clip((-.07 - P[..., 1]) / .05, 0, 1) * (P[..., 2] > 0)
def sword(L=.16, broken=True, seed=1, w=.030):
    """Its hilt up +Y, the blade down from the guard at the origin."""
    me = new(); g = np.random.default_rng(seed); tip = [(w * .42, -L), (w * .10, -L - .020 * g.uniform(.4, 1)), (-w * .12, -L + .008), (-w * .40, -L - .012)] if broken else [(0, -L - .02)]; poly = Polygon([(w / 2, 0), *tip, (-w / 2, 0)])
    def paint(s, X, Y, D): s.forge(.3, .22, .5, .4, 9, 380, ang=1.4); ground(s, D, .0055, rust=.2, ang=0.); engraved(s, np.where(Y < -.01, np.abs(X), 1), .0050, .5); arris(s, D)
    plate(me, 'ls_sword%d' % seed, poly, lambda x, y, d: .0008 + np.minimum(d, .010) * .34, paint, res=1100, step=.006, ridges=(.005,), seed=20 + seed); bbox(me, BLACK(), (.094 - .006 * (seed % 3), .011, .013), T(0, .004, 0)); me.tube(BRASS() if seed % 2 else BLACK(), [(-.047, .004, 0), (-.052, -.004, 0)], [.008, .006], 6); me.tube(BRASS() if seed % 2 else BLACK(), [(.047, .004, 0), (.052, -.004, 0)], [.008, .006], 6)
    lathe(me, BLACKLEATHER(), [(.0085, .009), (.0100, .038), (.0080, .070)], 9); lathe(me, BRASS() if seed % 2 else DARK(), [(.004, .068), (.014, .076), (.016, .085), (.011, .094), (0, .097)], 10); return me
def last_stand():
    """Legendary, plate. Run through and burst open over the heart, and still standing: its pieces hang in their places round
    a heart of gold fire, drawing breath, the swords that should have killed it still in its back."""
    me = new(); v = torso('plate', hem=-.425, sleeve=0, disp=keel, vox=.0030); G = v.G; heart = np.array([.022, -.165, .085]); sd = np.array([(.052, -.108, .10), (.088, -.158, .09), (.070, -.222, .10), (.006, -.236, .115), (-.040, -.196, .11), (-.030, -.128, .11), (.020, -.165, .12)]); mid = np.r_[sd[:6], [heart]]
    q = G[..., :3] - heart; ang = np.arctan2(q[..., 1], q[..., 0]); rim = .070 + .016 * np.sin(ang * 3 + 1) + .012 * np.sin(ang * 7) + .008 * np.sin(ang * 13 + 2); hole = rim - np.hypot(q[..., 0], q[..., 1]) - 3 * np.maximum(.02 - G[..., 2], 0); whole = v.H.copy()
    dd = np.stack([np.linalg.norm(G - p, axis=-1) for p in sd[:6]], -1); near = np.argmin(dd, -1); srt = np.sort(dd, -1); gap = (srt[..., 1] - srt[..., 0]) / 2 - .0022; shell = np.minimum(whole, .010 - whole)
    v.H = -np.maximum(-whole, np.minimum(hole, .085 - np.linalg.norm((G - heart) * (1, 1, .8), axis=-1) + .012)); seal(v, .4)
    cr_ = []; g = np.random.default_rng(12)                                      # the cracks run on from the hole
    for i in range(9):
        a = 2 * PI * i / 9 + g.uniform(-.25, .25); p = heart[:2] + .072 * np.array([math.cos(a), math.sin(a)]); L = [p]
        for k in range(int(g.integers(4, 9))): a += g.normal(0, .42); p = p + .017 * np.array([math.cos(a), math.sin(a)]); L.append(p)
        cr_.append(L); k = len(L) // 2; b = a + 1.; cr_.append([L[k], L[k] + .016 * np.array([math.cos(b), math.sin(b)]), L[k] + .030 * np.array([math.cos(b + .4), math.sin(b + .4)])])
    def crack(P):
        d = np.full(len(P), 9.)
        for L in cr_: d = np.minimum(d, dist(LineString(L), P[:, 0], P[:, 1]))
        return np.where(P[:, 2] > .0, d, 9.)
    def paint(s):
        steel(s, v, .50, .05); d = s.full(crack(s.P)); s.lay('#0c0a09', np.clip(1.3 - d / .0035, 0, 1), .8, .1, -.6); inside = s.full(np.clip(np.where(v.at(whole, s.P) > .0045, 1., 0.), 0, 1)); s.lay('#2a1a0c', inside * .95, .9, .1); X, Y = s.full(s.P[:, 0]), s.full(s.P[:, 1]); s.lay('#141114', np.clip(1.2 - np.abs(np.abs(X) - .118 - .1 * (Y + .16)) / .0022, 0, 1) * (Y > -.27) * (Y < -.09) * .7, .8, .2, -.4)
    def glow(s): d = s.full(crack(s.P)); far = s.full(np.linalg.norm(s.P - heart, axis=1)); k = np.clip(1.25 - d / .0024, 0, 1) * np.clip(1.5 - far / .15, 0, 1); inside = s.full((v.at(whole, s.P) > .0045) * 1.); h = np.clip(1.15 - far / .115, 0, 1); return mix(np.zeros((*s.hw, 3)), rgb('#ffb648'), np.clip(k + inside * h * .55 + .10 * np.exp(-(d / .010) ** 2) * (far < .17), 0, 1))
    bake(me, 'last_stand', v, 6500, '#5c5e66', .44, paint, 880, .5, 13, glow); plated(v, me, trim=BRASS()); collar(me, v, BRASS(), .0065, (0, -.044, .016), (0, .90, .42)); hanger(me); nodes, rest = [], []
    for i in range(6):                                                          # what was struck out of it, hanging just off its place
        w = Vol(sd[i] - .062, sd[i] + .062, .0022); P = w.G.reshape(-1, 3); w.H = np.minimum(np.minimum(v.at(shell, P), v.at(gap, P)), np.where(v.at(near.astype(float), P).round() == i, 1, -.01)).reshape(w.sh); w.H = np.minimum(w.H, v.at(hole, P).reshape(w.sh) + .006).astype(np.float32)
        if (w.H > 0).sum() < 60: continue
        seal(w, .5); b = new(); w.lo = w.lo - sd[i]; w.G = w.G - sd[i].astype(np.float32)
        def pp(s): steel(s, w, .50, .05, marks=11); s.lay('#d9a24a', s.full(np.clip(1.4 - np.abs(w.at(w.H, s.P)) * 0 - 9, 0, 1)), .5)
        bake(b, 'last_stand_%d' % i, w, 420, '#63656d', .42, pp, 1100, .5, 30 + i); b.name = 'Shard%d' % i; out = unit((sd[i] - heart) * (1.0, 1.0, .2) + (0, 0, .030)); p = sd[i] + out * .030 + (0, 0, .014); n = Node(b.name, b, tuple(p)); n.r = quat(*(np.random.default_rng(i).uniform(-14, 14, 3))); nodes.append(n); rest.append((b.name, out, np.random.default_rng(i + 9).uniform(-1, 1, 3)))
    core = new(); core.name = 'FxHeart'; m = flatmat('fx_last_stand', '#ffc060', 1.); core.ellipsoid(m, .030, .036, .028, 20, 12); fx = Node('FxHeart', core, tuple(heart - (0, 0, .018))); nodes.append(fx)
    for i, (x, a, y, L, z) in enumerate(((-.120, 34, -.050, .15, -.030), (-.050, 13, -.028, .20, -.066), (.030, -8, -.034, .20, -.070), (.088, -24, -.038, .18, -.060), (.150, -47, -.072, .13, -.024))): lay(me, sword(.12, True, i + 1), T(x, y + .045, z) @ Rz(a) @ Rx(-14) @ Ry((-20, 25, -30, 15, 30)[i]) @ S(1.12))
    for i, (x, y, r) in enumerate(((-.082, -.275, 20), (.100, -.250, -24))):                 # two of the points came out in front
        p, n = front(v, x, y); b = new(); poly = Polygon([(-.014, 0), (.014, 0), (.012, .045), (0, .082), (-.013, .043)])
        def paint(s, X, Y, D): s.forge(.3, .25, .5, .4, 9, 380, ang=1.4); ground(s, D, .005, rust=.2)
        plate(b, 'ls_tip', poly, lambda x, y, d: .0008 + np.minimum(d, .010) * .34, paint, res=1100, step=.006, ridges=(.005,)); lay(me, b, place(p - n * .012, unit(n + (.0, -.32, 0)), (math.sin(r), 0, .3)))
    def idle(t):
        k = .5 - .5 * math.cos(t / 4. * 2 * PI); o = {'FxHeart': {'s': (1 + .10 * (max(math.sin(t * 2 * PI / 1.), 0) ** 6 + .6 * max(math.sin(t * 2 * PI / 1. - .9), 0) ** 6),) * 3}}
        for nm, d, ax in rest: o[nm] = {'t': tuple(d * (-.016 * k) + np.array([0, .003 * math.sin(t / 4 * 2 * PI + ax[0] * 6), 0])), 'r': tuple(ax * 9 * math.sin(t / 4 * 2 * PI + ax[1] * 3))}
        return o
    return Node('last_stand', me), [Anim('idle', 4., idle, 15)], nodes

def slipstream():
    """Uncommon, gambeson. The wind is still in it: quilted in lines that stream back from the breast, padded capes swept
    off the shoulders, two sashes blown out behind."""
    me = new(); v = torso(hem=-.445, disp=folds(.0025))
    def flow(P): x, y, z = P.T; a = np.arctan2(np.abs(x), z); return (y - .30 * np.sin(np.clip(a, 0, 2.6) * .62) * .55) / .030
    def paint(s):
        cloth(s, v); f = flow(s.P) % 1; d = np.abs(f - .5) * 2; s.H += s.full((1 - d ** 3) * 2.2); s.lay('#1a150c', s.full(np.clip((d - .86) / .12, 0, 1)) * .85, .95); u, w = around(s.P); s.lay('#b5a777', s.full((d > .93) * ((u / .008) % 1 < .55)) * .8, .8, 0, .3); s.lay('#3a2a1a', s.full(np.clip((-.428 - s.P[:, 1]) / .003, 0, 1)) * .9, .7)
    bake(me, 'slipstream', v, 5200, '#7b7048', .9, paint); belt(me, v, tail=False); hanger(me); q = LINEN
    for sd in (-1, 1):                                                       # capes, one over the next, blown back
        for i in range(3):
            g = dome((.142, -.098, 0), (.066, .060, .082), -34, 52 + 17 * i, sd, .013 - .004 * i, .017 - .003 * i, z=1.3, rows=8, cols=14); t = np.linspace(0, 1, 9)[:, None]; x = np.linspace(-1, 1, 15)[None]; bk = np.clip(-x * .9 + .25, 0, 1.15) * t ** 1.4; g = g + np.stack([sd * .030 * bk, .016 * bk, -(.050 + .020 * i) * bk], -1); solid(me, (GAMB, q, GAMB)[i](), g, .0055, out=np.array([sd, .6, 0])); rod(me, BLACKSTRIP(), g[-1], .0034, 5, 1)
    o = front(v, .115, -.306)[0] * (1, 1, .55)
    for i, (dy, L, m) in enumerate(((0, .235, RED), (-.034, .180, RED))): strip(me, m(), [o + (0, dy * .3, 0), o + (.040, .010 + dy, -.030), o + (.100, -.018 + dy, -.075), o + (.150, .022 + dy * 1.2, -.118), o + (.175, .002 + dy, -L * .82)], (.75, .1, .66), [.022, .030, .036, .034, .004], .0022, cup=.1, n=7)
    p = o + (.008, 0, 0); lathe(me, RED(), [(.0, -.016), (.013, -.009), (.015, 0), (.013, .009), (0, .016)], 9, facing(p, np.array([1., .2, .3]))); return Node('slipstream', me), ()

def ironhand(sd, seed, curl=1., vox=.0021):
    """A gauntlet lying palm down on the xz.. plane: fingers along +X (sd 1), the back toward +Z, thumb up."""
    v = Vol((-.085, -.062, -.035), (.115, .070, .042), vox); H = np.full(v.sh, -.03, np.float32); H = v.blob((-.006, 0, .004), (.044, .038, .0165), .01, H); H = v.limb([(-.080, 0, 0, .030), (-.040, 0, .002, .027)], .012, H)
    for i in range(4):
        y = .0275 - .0183 * i; L = (.90, 1.04, 1., .82)[i]; pts = [(.026, y, .008, .0104), (.026 + .032 * L, y * 1.02, .013 * curl, .0100), (.026 + .056 * L, y * 1.0, .003, .0092), (.026 + .072 * L, y * .98, -.014, .0080)]; F = v.limb(pts, .003); H = np.maximum(H, smax(H, F, .003))
        for k in range(2): F = v.blob(np.array(pts[k][:3]) + (0, 0, .0035), (.0098, .0104, .0090), .004); H = np.maximum(H, F)
    H = np.maximum(H, v.limb([(-.030, .030, .004, .0135), (.004, .050, .010, .0118), (.030, .056, .004, .0092)], .004)); v.H = H; seal(v, .5); me = new()
    def paint(s): steel(s, v, .62, .10, '#1d1d22', marks=9); x = s.full(s.P[:, 0]); [s.lay('#0c0b0d', np.clip(1.3 - np.abs(x - q - .004 * np.sin(s.full(s.P[:, 1]) * 170)) / .0016, 0, 1) * .85, .8, .2, -.5) for q in (-.046, -.030, .012, .044, .060, .078)]
    bake(me, 'steady_hand%d' % seed, v, 1700, '#6b6d74', .42, paint, 1100, .5, 40 + seed); lathe(me, DARKPLATE(), [(.036, -.092), (.043, -.090), (.034, -.062), (.0325, -.045), (.030, -.044)][::-1], 16, Rz(-90)); kit.ring(me, BRASS(), .0425, .0028, -.090, Rz(-90), 18, 5); return me
def steady_hands():
    """Uncommon, chain. Two iron hands clasp each other over the belly, and don't let go."""
    me = new(); v = torso(hem=-.455, disp=folds(.0035, 5), sleeve=.125)
    def paint(s): u, w = sleeved(s.P); mail(s, u, w); worn(s, v, 1.2, '#0d0c0e', .4)
    bake(me, 'steady_hands', v, 5200, '#19181b', .5, paint, 880); loop(me, LEATHER(), v, (0, -.300, 0), (0, 1, 0), .058, (.0055, .0055), segs=60)
    for y in (-.276, -.324): loop(me, BLACKLEATHER(), v, (0, y, 0), (0, 1, 0), .006, (.0085, .0085), segs=60, rows=2)
    p, n = front(v, 0, -.296); a, b = ironhand(1, 1), ironhand(1, 2, .8); z = p[2]; lay(me, b, T(.046, -.302, z + .026) @ Ry(13) @ S(-1.12, 1.12, 1.12)); lay(me, a, T(-.040, -.292, z + .044) @ Ry(-13) @ S(1.12))
    collar(me, v, BLACKLEATHER(), .0055, (0, -.036, .014)); hanger(me); return Node('steady_hands', me), ()

def grit():
    """Uncommon, plate. Made to be slid on: great skid plates over the hips, scoured by the ground in long gouges, sand still
    caked in its edges."""
    me = new(); v = torso('plate', hem=-.425, sleeve=0, disp=keel, vox=.0032)
    def paint(s):
        steel(s, v, .22, .07); X, Y = s.full(s.P[:, 0]), s.full(s.P[:, 1]); g = np.random.default_rng(3); q = X * .34 + Y; d = np.full(s.hw, 9.)
        for i in range(26): c = g.uniform(-.42, -.12); a = g.uniform(-.2, .05); L = g.uniform(.04, .12); d = np.minimum(d, np.where(np.abs(X - a - L) < L, np.abs(q + .12 * X * g.uniform(-.2, .2) - c) / g.uniform(.5, 1.4), 9))
        s.lay('#c3c6ca', np.clip(1.3 - d / .0016, 0, 1) * .85, .28, .7, -.5); s.lay('#8c7450', np.clip((-.345 - Y) / .07 + .30 * s.n(12, 24), 0, 1) * .9, .97, 0, .5)
    bake(me, 'grit', v, 5200, '#868a92', .42, paint, metal=.5); plated(v, me, mt=PLATE(), flare=.006); collar(me, v, BRASS(), .0055, (0, -.044, .016), (0, .90, .42)); hanger(me)
    def pp(k):
        s = Srf(420, 420, '#80848b', 9 + k, 1700, .4, .5, False); Y, X = np.mgrid[0:420, 0:420] / 420.; s.forge(.18, .05, .3, .9, 13, 420); g = np.random.default_rng(k)
        for i in range(30): c, a, L = g.uniform(.05, 1.2), g.uniform(-.2, .7), g.uniform(.12, .5); d = np.where((X > a) & (X < a + L), np.abs(Y + .38 * X - c), 9); s.lay('#cfd2d5', np.clip(1.3 - d / g.uniform(.003, .009), 0, 1) * .85, .25, .7, -.5)
        s.lay('#8c7450', np.clip((Y - .84) / .12 + .28 * s.n(12, 12), 0, 1) * .92, .97, 0, .6); s.lay('#1a1613', np.clip(1.2 - np.minimum(np.minimum(X, 1 - X), Y) / .02, 0, 1) * .6, .8); return dressed('fine_grit_skid%d' % k, s)
    for sd in (-1, 1):
        for k in range(2):
            g = []
            for i in range(9):
                t = i / 8; w = math.radians(52 - 6 * k) * (1 - .10 * t ** 2) * math.sqrt(max(1 - max(t - .62, 0) ** 2 / .20, .02)); row = []
                for x in np.linspace(-1, 1, 13): a = x * w; r = .150 + .020 * (1 - k) + .035 * t - .030 * max(t - .72, 0) + .010 * abs(x) ** 3; row.append((sd * (r * math.cos(a) + .012), -.330 - .055 * k - (.120 + .010 * k) * t, r * .92 * math.sin(a) + .006))
                g.append(row)
            solid(me, pp(k), g, .006, lambda a, b: (b, a), DARKPLATE(), np.array([sd, .2, 0]))
            for x in (2, 6, 10): q = np.array(g[1][x]); rivet(me, BRASS(), q, unit(q * (1, 0, 1)), .0068)
        for z in (-.045, .045): strip(me, BLACKSTRIP(), [(sd * .142, -.285, z), (sd * .168, -.310, z), (sd * .176, -.345, z)], (sd, .3, 0), [.022] * 3, .004)
    return Node('grit', me), ()

STONES = {'ruby': '#c02a22', 'malachite': '#3aa86a', 'sapphire': '#3a78d8', 'topaz': '#e0b030', 'amethyst': '#9a58d0', 'emerald': '#d0487a'}
def reprisal():
    """Rare, chain. Touch it and it answers: a briar of iron thorns grown round the mail, and on the brass gorget a stone for
    each of the six statuses it throws back."""
    me = new(); v = torso(hem=-.455, disp=folds(.0035, 6), sleeve=.105)
    def paint(s): u, w = sleeved(s.P); mail(s, u, w, col='#5e5f66', rust=.06); worn(s, v, 1.2, '#0d0c0e', .4)
    bake(me, 'reprisal', v, 4800, '#151417', .5, paint, 880); belt(me, v, mt=BLACKLEATHER(), tail=False); hanger(me); g = np.random.default_rng(8)
    def briar(pts, r, step, size):
        P = rod(me, BLACK(), pts, r, 6, 6); L = np.r_[0, np.cumsum(np.linalg.norm(np.diff(P, axis=0), axis=1))]
        for i, l in enumerate(np.arange(step * .5, L[-1], step)):
            p = np.array([np.interp(l, L, P[:, k]) for k in range(3)]); t = unit(np.array([np.interp(l + .004, L, P[:, k]) for k in range(3)]) - p); o = unit(p * (1, 0, 1.5) + (0, (.05, -.04)[i % 2], 0)); o = unit(o - t * (o @ t) + t * g.uniform(-.5, .5) + np.cross(t, o) * (.7 if i % 3 == 0 else -.6 if i % 3 == 1 else 0)); q = size * g.uniform(.75, 1.2); point(me, STEEL() if i % 4 == 0 else DARK(), p - o * .002, p + o * q, r * 1.05, 5)
    for a0, y0, y1, turns in ((2.5, -.415, -.150, 1.55), (-.7, -.420, -.165, 1.35)):              # up round the body
        pts = []
        for t in np.linspace(0, 1, 26): a = a0 + turns * 2 * PI * t; o, d, R = ringof(v, (0, y0 + (y1 - y0) * t + .010 * math.sin(t * 19), 0), (0, 1, 0), (0, 0, 1), np.array([a, a + .01]), far=.19); pts.append(o + d[0] * (min(R[0], .175) + .009))
        briar(pts, .0072, .030, .036)
    for sd in (-1, 1): briar([(sd * .070, -.035, -.050), (sd * .120, -.030, -.040), (sd * .175, -.052, -.030), (sd * .210, -.085, .000), (sd * .195, -.090, .045), (sd * .140, -.050, .058), (sd * .080, -.050, .070)], .0085, .024, .055)
    s = []; aa = np.linspace(-2.25, 2.25, 31)                                 # the gorget
    for t in np.linspace(0, 1, 6): s.append([(math.sin(a) * (.078 + .040 * t + .006 * math.cos(a)), -.030 - .020 * t - (.018 + .050 * t) * max(math.cos(a), 0) ** 1.3 - .012 * t, .010 + math.cos(a) * (.072 + .040 * t) + .010 * t) for a in aa])
    solid(me, BRASS(), s, .004, None, BLACK(), np.array([0, .3, 1.])); rod(me, BRASS(), s[0], .0048, 6, 1); rod(me, BLACK(), s[-1], .0040, 6, 1); s = np.array(s)
    for i, k in enumerate(STONES):
        c = 5 + 4 * i; p = s[3, c]; n = unit(np.cross(s[3, c + 1] - s[3, c - 1], s[4, c] - s[2, c])); n = n if n[2] > 0 else -n; m = facing(p + n * .002, n, (0, 1, 0)); stone(me, k, .0130, m)
    return Node('reprisal', me), ()
def stone(me, k, r, m, glow=.55):
    """A polished stone in a claw rim, in its status's colour."""
    c = rgb(STONES[k]); y, x = np.mgrid[-1:1:48j, -1:1:48j]; d = np.hypot(x, y); a = np.ones((48, 48, 3)) * c * (.45 + .9 * np.clip(.3 + x * .5 + y * .5, 0, 1))[..., None]; a = mix(a, a * .4, np.clip(d - .72, 0, .3) * 3); a = mix(a, rgb('#fff4e4'), np.exp(-(((x + .34) / .16) ** 2 + ((y + .40) / .10) ** 2)) * .7); mt = kit._m.setdefault('wear_' + k, None) or Material('fine_stone_' + k, to_img(np.clip(a, 0, 255).astype(np.uint8)), rough=.15, emissive=(glow,) * 3, emissive_tex=True); kit._m['wear_' + k] = mt
    lv = [(1, 0), (.95, .28), (.78, .52), (.45, .68), (1e-3, .74)]; t = np.linspace(0, 2 * PI, 15)[::-1]
    for (r0, y0), (r1, y1) in zip(lv, lv[1:]):
        for b, e in zip(t, t[1:]): P = [(math.cos(b) * r0, y0, math.sin(b) * r0), (math.cos(e) * r0, y0, math.sin(e) * r0), (math.cos(e) * r1, y1, math.sin(e) * r1), (math.cos(b) * r1, y1, math.sin(b) * r1)]; me.quad(mt, *xf(m, np.array(P) * r), *[(.5 + p[0] * .45, .5 + p[2] * .45) for p in P])
    lathe(me, BRASS(), [(r * 1.30, -r * .4), (r * 1.34, r * .15), (r * 1.16, r * .34), (r * 1.0, r * .30)], 14, m)

def quill(L, w, seed, k=.5):
    """A blade shaped like a feather, its root at the origin, its point up +Y; and its whetted edge alone, to shine."""
    poly = shape([(-.0060, 0), (-w * .24, L * .10), (-w * .30, L * .55), (-w * .34, L)], [(-w * .34, L), (w * .12, L * .87), (w * .42, L * .70), (w * .36, L * .42), (w * .20, L * .14), (.0060, 0)]); me = new()      # a straight back, one curved edge
    def paint(s, X, Y, D):
        s.forge(.12, .0, .3, .5, 9, 420, '#1c1c21', 1.5); e = np.where(X > w * (.02 + .12 * Y / L), D, 9.); ground(s, e, w * .24, '#ced3d8', 0, .0); engraved(s, np.where((Y < L * .72) & (Y > L * .08), np.abs(X + w * .12), 1), .0034, .6); arris(s, D)
    plate(me, 're_quill%d' % seed, poly, lambda x, y, d: .0007 + np.minimum(d, w * .2) * .22, paint, res=1150, step=.0055, ridges=(w * .17,), seed=50 + seed, base='#7a7d84', met=.55); e = new(); e.name = 'FxEdge'; mt = flatmat('fx_razors_edge', '#a8ffc7'); q = resamp(poly.exterior, .006); c = np.array([0, L * .45]); l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(np.vstack([q, q[:1]]), axis=0), axis=1))]
    for i in range(len(q)):
        a, b = q[i], q[(i + 1) % len(q)]
        if min(a[1], b[1]) < L * .14 or min(a[0] - w * (.02 + .12 * a[1] / L), b[0] - w * (.02 + .12 * b[1] / L)) < 0: continue
        ia, ib = [p + unit(c * (0, 1) + (0, p[1] * .6 - L * .2) - p) * .0056 for p in (a, b)]
        for z in (1, -1): h0, h1 = .0011 * z, .0022 * z; Q = [(*a, h0), (*b, h0), (*ib, h1), (*ia, h1)]; Q = Q if (np.cross(np.array(Q[1]) - Q[0], np.array(Q[2]) - Q[0])[2] > 0) == (z > 0) else Q[::-1]; U = [(p[1] / L, 0 if j in ((0, 1) if Q[0][0] == a[0] and Q[0][1] == a[1] else (2, 3)) else 1) for j, p in enumerate(Q)]; e.quad(mt, *Q, *U)
    return me, e
def razors_edge():
    """Epic, leather. A coat of knives: wings of feathered blades at the shoulders and hips, that lift and settle, every edge
    whetted till it shines in the counter's pale green."""
    me = new(); v = torso(hem=-.395, disp=folds(.003, 9), sleeve=.050, cuff=.054)
    def paint(s):
        hide(s, v, 3.); P = s.P; d = np.abs(np.abs(P[:, 0]) - .060 - .16 * np.clip(P[:, 1] + .30, 0, 1)); stitched(s, np.where(P[:, 1] < -.07, d * .6, 9), P[:, 1], .0015, .010, '#8c9096', .9); q = (np.abs(P[:, 0]) / .055 + np.floor(P[:, 1] / .020) * .5) % 1
    bake(me, 'razors_edge', v, 4600, '#3a2f2b', .5, paint); belt(me, v, mt=BLACKLEATHER(), bk=STEEL(), tail=False); collar(me, v, BLACKLEATHER(), .006, (0, -.038, .015)); hanger(me); nodes = []; rest = {}
    sizes = {i: quill(L, w, i) for i, (L, w) in enumerate(((.205, .040), (.165, .036), (.120, .032)))}
    for i, t in enumerate(np.linspace(-1.25, 1.25, 9)):                       # and a gorget of them, points down
        q, n = front(v, .098 * math.sin(t), -.074 - .040 * math.cos(t) ** 2); d = unit((math.sin(t) * .9, -1, 0)); g_ = place(q + n * (.007 + .003 * (i % 2)), unit(d - n * (d @ n) + n * .06), n) @ S((-1 if t < 0 else 1) * .92, .80 if abs(t) > .4 else .95, 1.); lay(me, sizes[2][0], g_); e = new(); e.name = 'FxSkirtG%d' % i; lay(e, sizes[2][1], g_); nodes.append(Node(e.name, e))
    def group(name, at, blades):
        b, e = new(), new(); b.name = name; e.name = 'FxEdge' + name
        for k, m in blades: lay(b, sizes[k][0], m); lay(e, sizes[k][1], m)
        n = Node(name, b, tuple(at)); n.add(Node(e.name, e)); nodes.append(n)
    for sd in (-1, 1):
        nm = 'LR'[sd > 0]
        for row, (k, cnt, a0, a1, off, dz) in enumerate(((0, 6, 8, 118, .020, 0), (1, 5, 16, 104, .012, .013), (2, 4, 22, 88, .004, .025))):      # the wing: three rows, longest behind
            B = []
            for i in range(cnt): a = math.radians(a0 + (a1 - a0) * i / (cnt - 1)); y = np.array([sd * math.sin(a), math.cos(a), -.30 + .10 * row]); B.append((k, place(unit(y) * off + (0, 0, -.004 * i), y, (sd * .25, .1, 1))))
            group('Wing%s%d' % (nm, row), (sd * .150, -.080, -.022 + dz), B); rest['Wing%s%d' % (nm, row)] = (sd, row)
        for i, t in enumerate(np.linspace(.35, 2.75, 7)):                     # the skirt of blades
            o, d, R = ringof(v, (0, -.322, 0), (0, 1, 0), (0, 0, 1), np.array([sd * t, sd * t + .01])); n = d[0]; k = 1 if i % 2 else 0; g = place(o + n * (R[0] + .006 + .004 * (i % 2)), unit(n * .20 + (0, -1, 0)), n); lay(me, sizes[k][0], g @ S(.95)); e = new(); e.name = 'FxSkirt%s%d' % (nm, i); lay(e, sizes[k][1], g @ S(.95)); nodes.append(Node(e.name, e))
        q = np.array([sd * .150, -.080, 0]); lathe(me, DARK(), [(.030, -.012), (.032, .004), (.022, .014), (.008, .019), (0, .020)], 12, facing(q + (sd * .008, .002, .030), np.array([sd * .55, .2, .85]))); kit.ring(me, STEEL(), .029, .0035, .004, facing(q + (sd * .008, .002, .030), np.array([sd * .55, .2, .85])), 16, 5)
    def idle(t):
        o = {}
        for nm, (sd, row) in rest.items(): k = math.sin(t / 5 * 2 * PI - row * .55); f = max(math.sin(t / 5 * 2 * PI - 2.2), 0) ** 10; o[nm] = {'r': (0, sd * (3 + row) * k, sd * ((4.5 + 1.5 * row) * k + 5 * f))}
        return o
    return Node('razors_edge', me), [Anim('idle', 5., idle, 15)], merged(nodes, 'FxSkirt')
def merged(nodes, start):
    """Still nodes of the same kind as one."""
    a = [n for n in nodes if n.name.startswith(start)]; m = new(); m.name = start; [lay(m, n.mesh) for n in a]; return [n for n in nodes if n not in a] + [Node(start, m)]

# ================================================================ boots
def lastv(point_=0., curl=0., top=(.056, .049), foot=1., fold=.0018, vox=.0022):
    """One boot, toe to +Z, its top at 0 and its sole at -.305. point_: how far its toe is drawn out, curl: and up."""
    v = Vol((-.078, -.330, -.092), (.078, .012, .185 + point_), vox); H = np.full(v.sh, -.03, np.float32); x, y, z = (v.G[..., i] for i in range(3))
    H = v.limb([(0, .02, -.012, top[0]), (0, -.09, -.012, top[1]), (0, -.19, -.006, .0405), (0, -.250, .000, .0430)], .02, H); F = v.limb([(0, -.262, -.006, .0415), (0, -.272, .055, .0385 * foot), (0, -.281, .112, .0345 * foot), (0, -.289, .148, .0230)], .012)
    if point_: F = np.maximum(F, v.limb([(0, -.283, .120, .029), (0, -.288 + curl * .15, .150 + point_ * .4, .0165), (0, -.292 + curl, .150 + point_, .0050)], .012))
    H = smax(H, F, .022); H = H + fold * np.sin(y * 330 + 1.2 * np.sin(x * 60) + z * 60) * np.exp(-((y + .215 - .35 * (z - .02)) / .030) ** 2) * np.clip(1 - np.abs(H) / .02, 0, 1); H = np.minimum(np.minimum(H, y + .305), -y); v.H = H; scoop(v, (0, .004, -.012), (top[0] * .86, .070, top[0] * .86), .002); return seal(v)
def footprint(v, grow=0., y=-.300):
    """The sole's outline from above: a Polygon in x, z."""
    X, Z = np.meshgrid(v.ax[0], v.ax[2], indexing='ij'); q = v.at(v.H, np.stack([X, np.full(X.shape, y), Z], -1).reshape(-1, 3)).reshape(X.shape); L = [k for k in measure.find_contours(np.pad(q, 1, constant_values=-1), 0)]; k = max(L, key=len) - 1; return Polygon(k * v.vox + (v.lo[0], v.lo[2])).buffer(grow + .006).buffer(-.006).simplify(.0006)
def slab(me, mt, poly, y0, y1, b=.0018, m=np.eye(4)): r = resamp(poly.exterior, .012); i = resamp(poly.buffer(-b).exterior, .012); c = r.mean(0); k = 1 - b / .04; me.loft(mt, r - c, [(y0, k, k), (y0 + b, 1, 1), (y1 - b, 1, 1), (y1, k, k)], m @ T(c[0], 0, c[1]))
def heelpart(poly, z=.004): return poly.intersection(shapely.box(-1, -1, 1, z))
def soled(me, v, mt=None, th=.012, heel=.012): p = footprint(v, .004); slab(me, mt or BLACKLEATHER(), p, -.303 - th, -.299); heel and slab(me, mt or BLACKLEATHER(), heelpart(p), -.303 - th - heel, -.302 - th)
def stitchwork(s, v, thread='#a08a63', cuff=-.040, vamp=True):
    P = s.P; x, y, z = P.T; back = np.where((z < -.02) & (y > -.27), np.abs(x), 9.); stitched(s, back * .6, y, .0014, .010, thread, .8)
    if vamp: d = np.abs(z - .030 + (y + .245) * .75) * .8; d = np.where((y < -.222) & (z > -.02), d, 9.); stitched(s, d * .7, np.abs(x) + y * .2, .0015, .0095, thread, .9)
    if cuff: k = s.full(np.exp(-((y - cuff) / .0016) ** 2)); s.H -= .5 * k; s.lay('#120c08', k * .8, .9)
def pair(name, b, parts=(), anim=None, length=4., side=False):
    """Two of a boot, tied by their tops. parts: (name, mesh, where) moving on their own, a node each a boot; anim(t, name, turn): its motion.
    side: seen from the side, for what streams out behind."""
    me = new(); turn_ = (Ry(76) @ Rx(3), Ry(84) @ Rx(6)) if side else (Ry(40) @ Rx(4), Ry(56) @ Rx(9)); at = (T(-.062, -.026, -.066) @ turn_[0], T(.050, -.052, .066) @ turn_[1]) if side else (T(-.066, -.028, -.012) @ turn_[0], T(.070, -.050, .022) @ turn_[1]); nodes = []
    for i, X in enumerate(at):
        lay(me, b, X)
        for nm, q, w in parts: nd = Node('%s%s' % (nm, 'AB'[i]), clone(q, '%s%s' % (nm, 'AB'[i]))); W = X @ T(*w); nd.t = W[:3, 3]; nd.r = mat_to_quat(W[:3, :3]); nodes.append(nd)
    g, h = [xf(X, [(0, -.055, .0)])[0] for X in at], [xf(X, [(0, .006, .010)])[0] for X in at]; me.tube(CORD(), cr([g[0], h[0], (-.008, .030, .0), (.004, .032, .0), h[1], g[1]], 6), [.0034] * 31, 6); an = ()
    if anim: an = [Anim('idle', length, lambda t: {'%s%s' % (nm, 'AB'[i]): anim(t, nm, i, turn_[i]) for nm, _, _ in parts for i in (0, 1) if anim(t, nm, i, turn_[i])}, 15)]
    return Node(name, me), an, nodes
def clone(m, name): o = Mesh(name, 0.); o.crease = m.crease; o.groups = m.groups; return o
def strap(me, v, y, w=.018, mt=None, bk=None, tilt=0., side=-1, lift=.0035):
    loop(me, mt or BLACKSTRIP(), v, (0, y, -.008), (0, 1, tilt), w, (lift, lift), segs=30, far=.10); p, n = hit(v, (side * .1, y, .010), (-side, 0, -.12)); buckle(me, bk or BRASS(), p + n * (lift - .001), n, w * 1.25, w * 1.35, .0026)

def earthshaker():
    """Uncommon, marathon. Boots shod in stone: a cracked slab of the floor under each, hooped in iron."""
    b = new(); v = lastv(foot=1.12)
    def paint(s): hide(s, v); stitchwork(s, v); y = s.full(s.P[:, 1]); s.lay('#6b6040', np.clip((-.262 - y) / .03 + .25 * s.n(12, 20), 0, 1) * .6, .95)
    bake(b, 'earthshaker', v, 2300, '#4d5230', .66, paint); [strap(b, v, y, .021, LEATHER(), IRON()) for y in (-.062, -.118, -.172)]; fp = footprint(v, .016); w = Vol((-.085, -.385, -.10), (.085, -.285, .20), .0024); X, Y, Z = (w.G[..., i] for i in range(3)); d = shapely.distance(fp.boundary, shapely.points(X[:, 0], Z[:, 0])) * np.where(shapely.contains_xy(fp, X[:, 0], Z[:, 0]), 1, -1); H = np.minimum(np.minimum(d[:, None], Y + .372), -.302 - Y); g = np.random.default_rng(5); H = H - .0040 * np.maximum(noise(w.G, 30, 4), 0) - .0005 * noise(w.G, 11, 7); cracks = []
    for i in range(9): z0 = g.uniform(-.07, .17); a = g.uniform(-.6, .6); cracks.append((z0, a, g.uniform(0, 6)))
    cr2 = np.min([np.abs((Z - z0) * math.cos(a) + (Y + .337) * math.sin(a) * 1.8 + .004 * np.sin(Y * 190 + f) + .003 * np.sin(X * 120 + f)) for z0, a, f in cracks], 0); H = H - np.clip(1 - cr2 / .0030, 0, 1) * .006; w.H = H.astype(np.float32); seal(w, .5)
    def stone_(s): d1, d2, j = s.cells(16); s.tone(np.random.default_rng(2).uniform(-.16, .16, j.max() + 1)[j] + .10 * s.n(1, 14) + .09 * s.n(2, 2.4)); worn(s, w, 1.2, '#1a1714', .5); s.lay('#46502e', cover(s.n(5, 16, oct=4), .16, .8) * .55, .95); s.H += .15 * s.n(6, 3); s.lay('#2a2622', cover(s.n(7, 1.6, oct=2), .06, .4) * .8, None, None, -.3)
    bake(b, 'earthshaker_slab', w, 1500, '#6d6a62', .93, stone_, 900); r = resamp(fp.buffer(-.001).exterior, .010); kit_ring = [(x, -.322, z) for x, z in r] + [(r[0][0], -.322, r[0][1])]; g2 = [[np.array(p) + (0, h, 0) for p in kit_ring] for h in (-.008, 0, .008)]; c = np.array([(x * .02, 0, 0) for x in (0, 1, 0)]); solid(b, IRON(), [[p + unit(p * (1, 0, 0) + (0, 0, (p[2] - .04) * .4)) * (.0025 + (.0018 if k == 1 else 0)) for p in q] for k, q in enumerate(g2)], .003, out=np.array([[(p[0], 0, p[2] - .04) for p in kit_ring]]))
    for x, z in r[::3]: n = unit((x, 0, (z - .04) * .4)); rivet(b, DARK(), np.array([x, -.322, z]) + n * .0035, n, .0052)
    return pair('earthshaker', b)
def ground_skimmer():
    """Uncommon, runner. Shod like a sledge: a pair of long iron-edged runners under each, curled up before the toe."""
    b = new(); v = lastv(point_=.012)
    def paint(s): hide(s, v); stitchwork(s, v)
    bake(b, 'ground_skimmer', v, 2300, '#6b4329', .62, paint); soled(b, v, th=.008, heel=0); [strap(b, v, y, .016) for y in (-.075, -.180)]
    for sd in (-1, 1):
        x = sd * .027; path = [(x, -.352, -.118), (x, -.356, -.06), (x, -.356, .06), (x, -.353, .150), (x, -.336, .196), (x, -.300, .222), (x, -.262, .214), (x, -.250, .186), (x, -.268, .172)]; strip(b, ASH(), path, [(1, 0, 0)] * 9, [.014, .017, .017, .017, .017, .016, .014, .012, .008], .011, n=6); P = cr(path[:-2], 6); t = np.gradient(P, axis=0); q = P + np.cross(unit((1, 0, 0)), t) / np.linalg.norm(t, axis=1)[:, None] * -.0090 * -1 - (sd * 0 + .0055, 0, 0); b.tube(STEEL(), q, [.0052] * len(q), 6)
        for z in (-.048, .030, .105): bbox(b, BOGOAK(), (.013, .032, .020), T(x - .0055, -.327, z)); rivet(b, BRASS(), np.array([x + (.001 if sd > 0 else -.012), -.329, z]), np.array([sd, 0, 0.]), .0050)
    for z in (-.048, .105): b.tube(IRON(), [(-.032, -.336, z), (.032, -.336, z)], [.0045] * 2, 6)
    return pair('ground_skimmer', b)
FEATHER = {}
def plume(L, w, seed, col='#c9ccd2', tip='#6d7486'):
    """A feather, its quill at the origin, its tip up +Y, bowed a little toward +Z."""
    k = (L, w, seed, col)
    if k in FEATHER: return FEATHER[k]
    s = Srf(384, 96, col, 60 + seed, 1500, .75, 0., False); Y, X = np.mgrid[0:384, 0:96]; x = X / 95 * 2 - 1; y = 1 - Y / 383; b = np.sin((y * 34 + np.abs(x) * 5.5) * 2 * PI); s.H += .18 * b; s.tone(.09 * b + .08 * s.n(1, 9)); s.lay(tip, np.clip((y - .62) / .30 + .12 * s.n(2, 7), 0, 1) * .85); s.lay('#8d8a80', np.clip((.16 - y) / .10, 0, 1) * .6); s.lay('#efe9d8', np.clip(1.3 - np.abs(x) / .055, 0, 1), .5, 0, .6); s.lay('#3a3a44', np.clip(np.abs(x) - .86, 0, 1) * 3 * .5); mt = dressed('fine_wear_plume%d' % seed, s); me = new(); t = np.linspace(0, 1, 11); W = w * np.interp(t, [0, .10, .22, .55, .82, .95, 1], [.12, .20, .78, 1., .80, .42, .04]); solid(me, mt, [[(a * q / 2, L * y, .14 * L * y ** 2 - .006 * abs(a)) for a in np.linspace(-1, 1, 5)] for y, q in zip(t, W)], .0016, lambda i, j: (j, 1 - i), out=np.array([0, 0, 1.])); FEATHER[k] = me; return me
def stomp():
    """Uncommon, feather. Cart springs: bowed laths of steel under each sole, clamped to an iron stamp that comes down first."""
    b = new(); v = lastv()
    def paint(s): hide(s, v); stitchwork(s, v, '#b8b8ae')
    bake(b, 'stomp', v, 2300, '#465069', .64, paint); soled(b, v, DARK(), th=.007, heel=0); strap(b, v, -.090, .017); strap(b, v, -.186, .017)
    for i, (h, y) in enumerate(((.112, 0), (.082, -.0085), (.054, -.017))):
        zz = np.linspace(-1, 1, 7); strip(b, (STEEL(), PLATE(), STEEL())[i], [(0, -.368 + .054 * (q * h / .112) ** 2 + y, .038 + q * h) for q in zz], [(0, -1, 0)] * 7, [.034, .040, .042, .042, .042, .040, .034], .0062, n=3)
    for z in (-.074, .150): kit.ring(b, DARK(), .0075, .0040, 0, T(0, -.314, z) @ Rz(90), 12, 5); b.tube(DARK(), [(-.024, -.314, z), (.024, -.314, z)], [.0065] * 2, 8)
    bbox(b, IRON(), (.056, .040, .030), T(0, -.376, .038)); lathe(b, IRON(), [(.030, .004), (.034, -.006), (.034, -.016), (.026, -.021)][::-1], 10, T(0, -.397, .038))
    for a in range(5): q = 2 * PI * a / 5; point(b, STEEL(), (.020 * math.cos(q), -.416, .038 + .020 * math.sin(q)), (.021 * math.cos(q), -.434, .038 + .021 * math.sin(q)), .0065, 5)
    for sd in (-1, 1):
        for i, (L, a) in enumerate(((.085, 28), (.066, 52))): p, n = hit(v, (sd * .1, -.186, -.012), (-sd, 0, 0)); d = np.array([sd * .30, math.cos(math.radians(a)), -math.sin(math.radians(a))]); lay(b, plume(.085, .024, 1), place(p + n * .004, unit(d), (sd, .2, -.1)) @ S(L / .085))
    return pair('stomp', b)

def fin(L, h, seed):
    """A swept brass fin, its root along the bottom edge, blown back toward -X."""
    poly = shape([(0, 0), (-L * .45, h * .62), (-L, h)], [(-L, h), (-L * .62, h * .28), (-L * .42, 0)], [(-L * .42, 0), (-L * .2, -h * .05), (0, 0)]); me = new()
    def paint(s, X, Y, D): s.forge(.0, 0, .5, .6, 7, 380, '#33260f'); s.lay('#3f351d', cover(s.n(20, 5, oct=5), .30, .9) * .6, .7); q = poly.buffer(-.0062); q = max(getattr(q, 'geoms', [q]), key=lambda g: g.area); k = shapely.contains_xy(q, X, Y) * 1.; s.lay('#4f93a8', k, .22, .1, -.35); s.tone(k * .22 * s.n(24, 5)); s.lay('#a9e2ea', k * cover(s.n(25, 4), .16, .8) * .7); s.lay('#17120c', np.exp(-((dist(q.boundary, X, Y)) / .0010) ** 2) * .85, .8); arris(s, D)
    plate(me, 'dd_fin%d' % seed, poly, lambda x, y, d: .0008 + np.minimum(d, .006) * .40, paint, res=1300, step=.005, seed=70 + seed, base='#9a7a3e', met=.5, rough=.36); return me
def double_dash():
    """Rare, runner. Everything twice: two brass fins swept back at each heel, two chevrons down each side, in movement's opal blue."""
    b = new(); v = lastv(point_=.020)
    def paint(s): hide(s, v); stitchwork(s, v)
    bake(b, 'double_dash', v, 2300, '#5a3622', .60, paint); soled(b, v, th=.010, heel=.012); f = fin(.125, .072, 1); f2 = fin(.095, .056, 2); c = fin(.050, .030, 3)
    for y in (-.012, -.150): loop(b, BRASS(), v, (0, y, -.010), (0, 1, 0), .010, (.003, .003), segs=26, far=.10)
    for sd in (-1, 1):
        fr = lambda p, tilt: place(p, unit((sd * .16, math.cos(tilt), math.sin(tilt))), (sd, 0, 0)) if sd > 0 else place(p, unit((sd * .16, math.cos(tilt), math.sin(tilt))), (sd, 0, 0)) @ np.diag([-1., 1, 1, 1])
        for m, y, z, t in ((f, -.205, .020, .10), (f2, -.262, .030, .05)): p, n = hit(v, (sd * .1, y, z), (-sd, 0, 0)); X = place(p + n * .0035, unit((sd * .20, 1, t)), (sd, 0, 0)); X = X if X[2, 0] > 0 else X @ np.diag([-1., 1, 1, 1]); lay(b, m, X)
        for i, z in enumerate((.018, -.010)):
            y0 = -.082
            for up in (1, -1): q = [hit(v, (sd * .1, y0 + up * t * .030, z - t * .026), (-sd, 0, 0)) for t in (0, .5, 1)]; strip(b, BRASS(), [p + n * .0042 for p, n in q], [n for p, n in q], [.0125, .0120, .0045], .004, n=3); strip(b, enamel(), [p + n * .0050 for p, n in q], [n for p, n in q], [.0062, .0058, .001], .002, n=3)
    return pair('double_dash', b, side=True)
@_own
def ENAMEL(): s = kit._t('#5fa3b8', 188, .2, .1); s.tone(.16 * s.n(1, 7)); s.lay('#c4eef2', cover(s.n(2, 6), .16, .8) * .6); return s
def enamel(): return ENAMEL()
def air_jump():
    """Rare, feather. The wings have grown in: three rows of real feathers at each ankle, out of a brass root."""
    b = new(); v = lastv()
    def paint(s): hide(s, v); stitchwork(s, v, '#c8c8c0'); y = s.full(s.P[:, 1]); s.lay('#8ea0bc', np.clip((y + .055) / .02, 0, 1) * .45)
    bake(b, 'air_jump', v, 2300, '#4a5878', .62, paint); soled(b, v, th=.009, heel=.010); loop(b, BRASS(), v, (0, -.176, -.008), (0, 1, .12), .011, (.003, .003), segs=28, far=.10)
    for sd in (-1, 1):
        p, n = hit(v, (sd * .1, -.190, -.010), (-sd, 0, 0))
        for row, (cnt, L0, L1, w, a0, a1, off) in enumerate(((6, .205, .115, .036, 4, 84, .002), (5, .135, .080, .032, 10, 78, .008), (4, .078, .052, .028, 16, 72, .013))):
            for i in range(cnt): t = i / (cnt - 1); a = math.radians(a0 + (a1 - a0) * t); L = L0 + (L1 - L0) * t; d = unit((sd * (.34 - .10 * row), math.cos(a), -math.sin(a))); lay(b, plume(.16, .036, 1 + row, ('#c3c7cf', '#d4d7dc', '#dfe0e0')[row], ('#5b6b8c', '#8b9ab6', '#b6bfd0')[row]), place(p + n * (off + .0010 * i) + (0, .018 * math.cos(a) * .4, -.018 * math.sin(a) * .4), d, (sd, .15, .1)) @ S(w / .036, L / .16, L / .16))
        lathe(b, BRASS(), [(.020, -.004), (.021, .008), (.015, .013)], 12, facing(p + n * .010, n)); stone(b, 'sapphire', .0115, facing(p + n * .022, n), .4)
    return pair('air_jump', b)
def wheel(R=.052):
    """A flywheel in the xy plane, its spokes blown round: it looks as if it turned."""
    me = new(); kit.ring(me, BRASS(), R, .0062, 0, FZ, 30, 7); kit.ring(me, DARK(), R - .0078, .0024, 0, FZ, 26, 5)
    for i in range(6):
        a = 2 * PI * i / 6; P = [np.array([math.cos(a + 1.15 * t ** 1.3) * R * t, math.sin(a + 1.15 * t ** 1.3) * R * t, 0]) for t in np.linspace(.16, .97, 6)]; rod(me, BRASS(), P, [.0062, .0046, .0034, .0046], 6, 3); q = P[3]
    for i in range(18): a = 2 * PI * i / 18; c, s_ = math.cos(a), math.sin(a); bbox(me, BRASS(), (.010, .010, .009), T(c * (R + .0065), s_ * (R + .0065), 0) @ Rz(math.degrees(a) + 18))
    lathe(me, DARK(), [(.013, -.008), (.0145, .0), (.012, .009), (.006, .012), (0, .013)], 12, FZ); return me
def perpetual_motion():
    """Rare, pacer. Sandals with a brass flywheel at each ankle, spokes bent by a turn that never stops."""
    b = new(); v = lastv(top=(.049, .045), fold=0., foot=1.04); p = footprint(v, .005); slab(b, LEATHER(), p, -.312, -.301); slab(b, BLACKLEATHER(), p.buffer(.001), -.321, -.311); slab(b, BRASS(), p.buffer(.0022), -.3145, -.3105, .0008); slab(b, BLACKLEATHER(), heelpart(p), -.333, -.320); lt = LEATHER()
    for y, w, t in ((-.020, .020, 0), (-.075, .014, .0), (-.130, .014, .0), (-.186, .018, .1)): loop(b, lt, v, (0, y, -.010), (0, 1, t), w, (.002, .002), segs=28, th=.0042, far=.10)
    for z, w, t in ((.040, .020, -.35), (.085, .017, -.15), (.120, .015, .05)): loop(b, lt, v, (0, -.300, z), (0, t, 1), w, (.002, .0025), up=(0, 1, 0), arc=(-1.62, 1.62), segs=24, th=.0042, far=.12)
    loop(b, lt, v, (0, -.245, -.005), (0, .8, -.62), .017, (.002, .002), segs=28, th=.0042, far=.10)
    for a in (0, PI):                                                         # down the shin and the heel
        q = [hit(v, (0, y, .1 if a == 0 else -.1), (0, 0, -1 if a == 0 else 1)) for y in ((-.012, -.08, -.15, -.215, -.245) if a == 0 else (-.012, -.08, -.15, -.22, -.29))]; strip(b, lt, [c + n * .0045 for c, n in q], [n for c, n in q], [.015] * 5, .0042, n=4)
    q = [hit(v, (0, .0, z), (0, -1, 0)) if z > .06 else hit(v, (0, -.225, .15), (0, 0, -1)) for z in (.05, .075, .10, .125)]; strip(b, lt, [c + n * .004 for c, n in q], [n for c, n in q], [.013] * 4, .0042, n=4); w = wheel()
    for sd in (-1, 1): c, n = hit(v, (sd * .1, -.190, -.004), (-sd, 0, 0)); X = place(c + n * .0125, (0, 1, 0), (sd, 0, 0)); lay(b, w, X if sd > 0 else X @ np.diag([-1., 1, 1, 1]))
    return pair('perpetual_motion', b)
def talon(L, w, seed):
    """A swept blade: root at the origin, running back along -X and hooking up, its lower edge ground."""
    poly = shape([(.012, .004), (-L * .30, w * .55), (-L * .70, w * .95), (-L, w * 2.1)], [(-L, w * 2.1), (-L * .78, w * .25), (-L * .42, -w * .42), (.010, -w * .34)], [(.010, -w * .34), (.018, -.002), (.012, .004)]); me = new()
    def paint(s, X, Y, D): s.forge(.30, .05, .5, .6, 9, 420, ang=.2); low = np.where(Y < np.interp(-X, [0, L * .4, L * .75, L], [-w * .05, w * .10, w * .62, w * 2.1]), D, 9.); ground(s, low, w * .34, '#c3c8ce', .04); inlaid(s, np.where((X < -L * .06) & (X > -L * .55), np.abs(Y - np.interp(-X, [0, L * .3, L * .7], [-w * .02, w * .30, w * .66])), 1), .0022); arris(s, D)
    plate(me, 'bl_talon%d' % seed, poly, lambda x, y, d: .0009 + np.minimum(d, w * .3) * .26, paint, res=1250, step=.0055, ridges=(w * .24,), seed=80 + seed, base='#7d8087'); return me
def blitz():
    """Rare, wind. Bladed for the pass: swept steel at heel and ankle, and brass lightning struck down the side."""
    b = new(); v = lastv(point_=.030, curl=.010); bolt = LineString([(.012, -.030), (-.010, -.072), (.010, -.080), (-.014, -.128), (.006, -.136), (-.018, -.182)])
    def paint(s): hide(s, v); stitchwork(s, v, '#9fb6ae', None); P = s.P; d = np.where(np.abs(P[:, 0]) > .012, dist(bolt, P[:, 2] + .010, P[:, 1]), 9); d = s.full(d); s.lay('#120f0c', np.clip(1.4 - d / .0052, 0, 1), .8, 0, -.4); s.lay('#b0904a', np.clip(1.3 - d / .0034, 0, 1), .34, .6, .5)
    bake(b, 'blitz', v, 2300, '#27504c', .58, paint); soled(b, v, DARK(), th=.009, heel=.012); blades = [talon(.190, .038, 1), talon(.150, .031, 2), talon(.105, .024, 3)]
    for y in (-.008, -.200): loop(b, DARK(), v, (0, y, -.008), (0, 1, .0), .012, (.003, .003), segs=26, far=.10)
    g = [[(lambda c, n: c + n * (.0035 + .002 * (abs(x) < .1)))(*hit(v, (.1 * math.sin(x), y, .1 * math.cos(x) - .006), (-math.sin(x), 0, -math.cos(x)))) for x in np.linspace(-.85, .85, 9) * (1 - .35 * abs(k - 3) / 3)] for k, y in enumerate(np.linspace(-.022, -.192, 7))]; solid(b, PLATE(), g, .0035, out=np.array([0, 0, 1.])); rod(b, STEEL(), [np.array(r[4]) + (0, 0, .002) for r in g], .0032, 6, 3)      # the greave
    for sd in (-1, 1):
        for m, y, z, t, o in ((blades[0], -.205, -.004, .28, .010), (blades[1], -.246, .004, .24, .007), (blades[2], -.284, .012, .20, .005)): p, n = hit(v, (sd * .1, y, z), (-sd, 0, 0)); X = place(p + n * (o - .003), unit((sd * t, 1, 0)), (sd, 0, 0)); X = X if X[2, 0] > 0 else X @ np.diag([-1., 1, 1, 1]); lay(b, m, X); rivet(b, BRASS(), p + n * (o + .002), n, .0060)
    return pair('blitz', b, side=True)

def ribbonfx(name, mt, path, w, up=(0, 1, 0), n=8):
    """A ribbon of light along a path: u along it, v across."""
    P = cr(path, n); t = np.gradient(P, axis=0); s = np.cross(t, up); s /= np.linalg.norm(s, axis=1)[:, None]; k = np.linspace(0, 1, len(P)); W = np.interp(k, np.linspace(0, 1, len(w)), w)[:, None]; A, B = P + s * W / 2, P - s * W / 2; m = new()
    for i in range(len(P) - 1):
        q = [A[i], B[i], B[i + 1], A[i + 1]]; u = [(k[i], 0), (k[i], 1), (k[i + 1], 1), (k[i + 1], 0)]; m.quad(mt, *q, *u); m.quad(mt, *q[::-1], *u[::-1])
    return m
def wake():
    """Epic, climber. What you pass through stays lit: wraps come loose and stream behind, and light runs off the heels in a wake."""
    b = new(); v = lastv(top=(.054, .049)); g = np.random.default_rng(6)
    def paint(s):
        P = s.P; s.tone(.10 * s.n(1, 30)); w = s.full(np.where(P[:, 1] > -.235, P[:, 1] + .10 * P[:, 2] * np.sign(P[:, 0]) * .8 + .05 * P[:, 0], P[:, 2] * .8 + .12 * P[:, 1])); q = (w / .0195 + .06 * s.n(2, 22)) % 1; s.H += 2.0 * q ** .8; s.lay('#17120d', np.clip(1.25 - np.minimum(q, 1 - q) / .06, 0, 1) * .85, .95); y = s.full(P[:, 1] / .0032 * PI); s.H += .1 * np.sin(y); s.tone(.06 * np.sin(y)); worn(s, v, 1.3, '#17110c', .5); s.lay('#3a2c1f', cover(s.n(8, 26, oct=4), .34, 1.3) * .6); s.lay('#7fd6d0', np.clip((-.268 - s.full(P[:, 1])) / .03 + .3 * s.n(12, 14), 0, 1) * np.clip((.06 - s.full(P[:, 2])) / .08, 0, 1) * .5)
    def glow(s): P = s.P; k = np.clip((-.262 - P[:, 1]) / .035 + .4 * noise(P, 13, 3), 0, 1) * np.clip((.075 - P[:, 2]) / .10, 0, 1); return mix(np.zeros((*s.hw, 3)), rgb('#3fb7b0'), s.full(k) * .75)
    bake(b, 'wake', v, 2500, '#8a7a5c', .92, paint, glow=glow); soled(b, v, th=.008, heel=0)
    for z in (-.055, .0, .06, .115):
        for sd in (-1, 1): point(b, IRON(), (sd * .022, -.309, z), (sd * .024, -.340, z + .006), .0080, 5)
    for i, (y, x, L, dy, w) in enumerate(((-.026, -.030, .200, -.030, .022), (-.070, .034, .165, -.050, .020), (-.112, -.034, .235, -.036, .024), (-.160, .028, .190, -.040, .022), (-.205, -.026, .210, -.022, .020))):      # loose ends, streaming
        p, n = hit(v, (x * 2, y, -.09), (-x * 1.2, 0, .08)); sg = np.sign(x); strip(b, LINENSTRIP(), [p + n * .001 + (0, .002, .012), p + n * .008 + (0, .004, -.010), p + (x * .4, dy * .15 + .010, -L * .38), p + (x * .7, dy * .75, -L * .70), p + (x * .5, dy * .7 + .012, -L)], [n, n, (sg, .25, 0), (sg, -.25, 0), (sg, .3, 0)], [w, w, w * .9, w * .7, .003], .0018, lambda a, c: (a * 1.4, .05 + .9 * c), n=7)
    mt = flatmat('fx_wake', '#8fe9e0'); parts = []
    fx = new(); fx.name = 'FxWake'
    for x, dx, L, w, y in ((0, .0, .235, .085, -.316), (-.020, -.055, .190, .040, -.304), (.020, .050, .205, .040, -.306)): lay(fx, ribbonfx('w', mt, [(x * .6, y, .055), (x, y, -.02), (x + dx * .3, y + .004, -.02 - L * .33), (x + dx * .7, y + .020, -.02 - L * .66), (x + dx, y + .012, -.02 - L)], [w * .7, w, w * 1.1, w * .8, w * .35]))
    for x, y, L in ((-.034, -.268, .185), (.034, -.262, .160)): lay(fx, ribbonfx('w', mt, [(x, y, .02), (x * 1.25, y, -.045), (x * 1.4, y + .012, -.045 - L * .4), (x * 1.1, y - .006, -.045 - L * .75), (x * 1.3, y + .016, -.045 - L)], [.020, .034, .030, .022, .004], (1, 0, 0)))
    return pair('wake', b, [('FxWake', fx, (0, 0, 0))], side=True)
def LINENSTRIP(): return hands.LINENSTRIP()

def shellof(v, mt, tris, k=1.):
    """The body's skin alone, for a ghost: u how far back it is, v how high."""
    V, F, _, _ = measure.marching_cubes(np.pad(v.H, 1, constant_values=-.02), 0, spacing=(v.vox,) * 3); V = V + v.lo - v.vox; V, F, uv = thin_and_unwrap(V, F, tris); a = V[F]; m = Mesh('Fx', 0., smooth=True); n = np.cross(a[:, 1] - a[:, 0], a[:, 2] - a[:, 0]); flip = (a.mean(1) - V.mean(0)) * n; F = F if flip.sum() > 0 else F[:, ::-1]; a = V[F].reshape(-1, 3); lo, hi = v.lo[2], v.ax[2][-1]; m.groups[mt] = [list(a), [((p[2] - lo) / (hi - lo), (p[1] + .305) / .305) for p in a]]; return m
def phantom():
    """Legendary, wind. Nobody is standing in them. Black sabatons drawn to a point, pale fire where the legs should be, and
    the places they have just left still hanging in the air behind."""
    b = new(); v = lastv(point_=.075, curl=.030, top=(.057, .047), fold=.0)
    def plates(P): return (np.where(P[:, 1] > -.225, -(P[:, 1]) + .10 * np.cos(np.arctan2(P[:, 0], P[:, 2] + .01)) * .12, .225 + (P[:, 2] - .010) * 1.0 + (P[:, 1] + .27) * .5)) / .0315
    def paint(s):
        steel(s, v, .60, 0, '#121217'); q = s.full(plates(s.P)); f = q % 1; s.H += 1.8 * f; k = np.clip(1.3 - np.minimum(f, 1 - f) / .055, 0, 1); s.lay('#08090c', k * .9, .8, .1); s.lay('#7fa7a4', np.exp(-((f - .84) / .035) ** 2) * .55, .3, .5); x = s.full(np.abs(s.P[:, 0])); s.lay('#8fb5b0', np.clip(1.2 - x / .0022, 0, 1) * (s.full(s.P[:, 2]) > .0) * .6, .3)
    def glow(s): P = s.P; f = plates(P) % 1; k = np.clip(1.25 - np.minimum(f, 1 - f) / .05, 0, 1) * np.clip(.5 + .5 * noise(P, 30, 4), 0, 1) * np.clip((.10 - P[:, 2]) / .12 + .15, .10, 1); return mix(np.zeros((*s.hw, 3)), rgb('#58d8cc'), s.full(k) * .9)
    bake(b, 'phantom', v, 3000, '#33373d', .40, paint, 900, .55, 77, glow); p = footprint(v, .002); slab(b, BLACK(), p, -.312, -.301); aa = np.linspace(0, 2 * PI, 31)
    for y, w in ((-.010, .016),): loop(b, IRONTRIM(), v, (0, y, -.012), (0, 1, 0), w, (.003, .006), segs=30, far=.10)
    for sd in (-1, 1):                                                       # a swept spur of black iron each side
        p, n = hit(v, (sd * .1, -.205, -.006), (-sd, 0, 0)); X = place(p + n * .006, unit((sd * .22, 1, 0)), (sd, 0, 0)); X = X if X[2, 0] > 0 else X @ np.diag([-1., 1, 1, 1]); lay(b, darkfin(), X); lathe(b, IRONTRIM(), [(.017, -.002), (.018, .006), (.010, .011), (0, .012)], 12, facing(p + n * .004, n))
    fire = new(); m1 = flatmat('fx_phantom', '#a8f4e8'); g = np.random.default_rng(3)
    for ring_, (cnt, r, h) in enumerate(((7, .036, .085), (5, .020, .125))):
        for i in range(cnt):
            a = 2 * PI * (i + .4 * ring_) / cnt; o = np.array([math.cos(a) * r, -.030, math.sin(a) * r - .012]); l = h * g.uniform(.75, 1.25); P = cr([o, o * (1.12, 1, 1.12) + (0, .030, 0), o * (.95, 1, .95) + (0, .030 + l * .45, -.010), o * (.6, 1, .6) + (0, .030 + l, -.034)], 5); R = np.interp(np.linspace(0, 1, len(P)), [0, .3, .7, 1], [.013, .017, .010, .0]); t0 = np.linspace(0, 1, 8)
            c = 7; e1, e2 = np.array([1., 0, 0]), np.array([0, 0, 1.])
            for k in range(len(P) - 1):
                for j in range(c): q = [P[kk] + R[kk] * (math.cos(2 * PI * jj / c) * e1 + math.sin(2 * PI * jj / c) * e2) for kk, jj in ((k, j), (k + 1, j), (k + 1, j + 1), (k, j + 1))]; fire.quad(m1, *q, *[(2 + i / cnt, kk / (len(P) - 1)) for kk in (k, k + 1, k + 1, k)])
    parts = [('FxFire', fire, (0, 0, 0))]; m2 = flatmat('fx_phantom', '#a8f4e8'); gh = shellof(v, m1, 900)
    for i, (z, k) in enumerate(((-.075, 1), (-.150, 2))):
        e = new(); e.smooth = True; e.crease = 0.; e.groups = {m1: [gh.groups[m1][0], [(u[0], u[1] + 10 * k) for u in gh.groups[m1][1]]]}; parts.append(('FxGhost%d' % k, e, (0, .002 * k, z)))
    def anim(t, nm, i, X):
        if nm == 'FxFire': return None
        k = int(nm[-1]); X = X[:3, :3]; q = (t / 3. + .5 * i) % 1; s_ = math.sin(PI * q) ** 2; return {'t': tuple(X @ np.array([0, .004 * k * math.sin(2 * PI * q), (.075 * k) * .55 * (1 - s_) - .012 * k * s_]))}
    return pair('phantom', b, parts, anim, 3., True)
@_own
def TARN(): s = kit._t('#6d8a88', 189, .34, .55); s.forge(.40, 0, .4, .7, 7, 300, '#1b2424'); return s
def IRONTRIM(): return TARN()
def darkfin():
    L, h = .135, .075; poly = shape([(.010, .0), (-L * .4, h * .55), (-L, h * 1.2)], [(-L, h * 1.2), (-L * .60, h * .30), (-L * .30, h * .02), (0, -.014)], [(0, -.014), (.012, -.008), (.010, 0)]); me = new()
    def paint(s, X, Y, D): s.forge(.62, 0, .4, .6, 8, 380, '#121217'); ground(s, D, .0050, '#8fb5b0', 0); arris(s, D)
    plate(me, 'ph_fin', poly, lambda x, y, d: .0009 + np.minimum(d, .008) * .34, paint, res=1250, step=.0055, ridges=(.005,), seed=91, base='#3a3e44'); return me

# ================================================================ the list
PARTS = [ghost_step, slipstream, steady_hands, grit, reprisal, razors_edge, last_stand, earthshaker, ground_skimmer, stomp, double_dash, air_jump, perpetual_motion, blitz, wake, phantom]
def write(part):
    name = part.__name__; got = part(); body, anims = got[0], got[1]; root = Node(name); body.name = 'Body'; body.mesh.name = 'Body'; root.add(body); [root.add(n) for n in (got[2] if len(got) > 2 else ())]; f = OUT + name + '.glb'
    if not os.path.exists(f + '.import'): open(f + '.import', 'w').write('[remap]\n\nimporter="scene"\nimporter_version=1\ntype="PackedScene"\n\n[params]\n\ngltf/embedded_image_handling=3\ngltf/texture_map_mode=1\n')
    write_glb(f, root, list(anims), smooth_tex=True, indexed=True); print(name, os.path.getsize(f) // 1024, 'KB', sum(len(p) // 3 for p, _ in body.mesh.groups.values()), flush=True)
if __name__ == '__main__':
    todo = [p for p in PARTS if not sys.argv[1:] or p.__name__ in sys.argv[1:]]
    with ProcessPoolExecutor(4) as ex: list(ex.map(write, todo))
