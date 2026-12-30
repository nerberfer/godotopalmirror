"""The hands that hold the gear, one pair a class, in its materials: a sculpted glove (one volume, painted in 3D: seams,
creases, wear) and what is riveted, laced or wound on it. Guardian: a knight's gauntlet of overlapping steel lames.
Arcanist: a scholar's fingerless glove over bare fingers, linen strips, a wool robe. Grappler: a climber's leather glove
with iron over the knuckles and a splinted bracer.
Hand space (the game's poses are made for it): the grip runs along +Y through the origin, thumb end up;
the back of the hand is +X, the knuckles +Z, the forearm runs off along ARM_D. Built as a left hand; mirrored for the right."""
from kit import *
import kit
from sculpt_kit import thin_and_unwrap, texels
from skimage import measure
from scipy.ndimage import map_coordinates
import glb_kit
RG = .0165                                                               # the radius of what the fist holds, round +Y
ARM_D = np.array([.18, -.42, -1.]) / np.linalg.norm([.18, -.42, -1.])     # the forearm's way out (Offhand3D.ARM_AXIS)
WRIST, WRIST_CUT = np.array([.03, -.006, -.04]), .012
# each finger: its knuckle, its three bones, how far the first is bent (deg), how it slants across the grip (deg: they all
# point at the root of the thumb), and how thick it is at the knuckle, the middle joint, the last joint and the tip (radius)
FIST = (((.0325, .0300, .0210), (.045, .029, .025), 66, 15, (.0108, .0104, .0092, .0076)), ((.0355, .0095, .0240), (.048, .032, .026), 68, 12, (.0110, .0106, .0094, .0078)),
        ((.0335, -.0105, .0205), (.045, .030, .025), 69, 8, (.0104, .0101, .0090, .0076)), ((.0290, -.0290, .0135), (.037, .023, .022), 62, 3, (.0095, .0091, .0082, .0070)))
DEN = 2600                                    # texels a metre on the glove

# ---------------------------------------------------------------- the skeleton
def joints():
    out = []
    for m, lens, a0, slant, w in FIST:
        q = math.radians(slant); step = lambda a: np.array([-math.sin(a), math.sin(q) * math.cos(a), math.cos(q) * math.cos(a)]); a = math.radians(a0); p = [np.array(m)]; p.append(p[0] + step(a) * lens[0])
        for k in (1, 2):                                                   # each bone closes until the finger lies on the grip
            R = RG + (w[k] + w[k + 1]) / 2 * .90 if k == 1 else RG + w[3] * .80; near = lambda a: min(math.hypot(*(p[-1] + step(a) * lens[k] * t)[[0, 2]]) for t in np.linspace((0, .4, .7)[k], 1, 9))
            top = a + math.radians(100)
            while near(a) > R and a < top: a += .01
            p.append(p[-1] + step(a) * lens[k])
        out.append((p, w[0], w))
    out.append(([np.array(q) for q in ((.0230, .0170, -.0400), (.0085, .0375, -.0335), (-.0225, .0360, -.0270), (-.0415, .0240, -.0030))], .0125, (.0150, .0128, .0122, .0106)))
    return out
J = joints()
D = np.asarray(ARM_D, float); W0 = np.asarray(WRIST, float); _v = np.cross(np.cross(D, (0, 1., 0)), D); BACK = _v / np.linalg.norm(_v) * (1 if _v[0] > 0 else -1); SIDE = np.cross(BACK, D)
ARM = np.eye(4); ARM[:3, 0], ARM[:3, 1], ARM[:3, 2] = BACK, D, SIDE          # +Y down the arm, +X its back; from the wrist
WARM = M(T(*W0), ARM)                         # the same, for what sits on the fist
def oval(rb, rs): return lambda a: rb * rs / np.sqrt((rs * np.cos(a)) ** 2 + (rb * np.sin(a)) ** 2)
def out_of(j, p):
    """Which way is outward from finger j at p."""
    o = np.array([p[0], 0, p[2]]); o /= np.linalg.norm(o)
    if j == 4: o = o * .75 + np.array([0, .66, 0]); return o / np.linalg.norm(o)
    n = np.cross(J[j][0][1] - J[j][0][0], J[j][0][2] - J[j][0][1]); n /= np.linalg.norm(n); o = o - n * (o @ n); return o / np.linalg.norm(o)
def frame(j, k):
    """Bone k of finger j: along it, outward, sideways."""
    a, b = J[j][0][k], J[j][0][k + 1]; u = (b - a) / np.linalg.norm(b - a); o = out_of(j, (a + b) / 2); o = o - u * (o @ u); o /= np.linalg.norm(o); return u, o, np.cross(u, o)
def girth(j, l):
    """How thick finger j is l metres along it (radius)."""
    p, _, w = J[j]; return float(np.interp(l, np.r_[0, np.cumsum([np.linalg.norm(b - a) for a, b in zip(p, p[1:])])], w))
def place(P):
    """Where on the hand each point is: the finger (4: the thumb), how far along it (0..3, in joints), the angle round it from
    its back, and how far off its skin."""
    P = np.asarray(P, float); n = len(P); best = np.full(n, 9.); F = np.full(n, -1); S_ = np.zeros(n); A = np.zeros(n)
    for j, (p, _, w) in enumerate(J):
        for k in range(3):
            a, b = p[k], p[k + 1]; ab = b - a; t = np.clip((P - a) @ ab / (ab @ ab), 0, 1); q = P - a - t[:, None] * ab; d = np.linalg.norm(q, axis=1) - (w[k] + (w[k + 1] - w[k]) * t); m = d < best
            u, o, s = frame(j, k); best[m], F[m], S_[m], A[m] = d[m], j, k + t[m], np.arctan2(q[m] @ s, q[m] @ o)
    return F, S_, A, best

# ---------------------------------------------------------------- the sculpt
LO, HI_, VOX = np.array([-.062, -.068, -.085]), np.array([.082, .078, .078]), .00115
def smax(a, b, k): h = np.clip(.5 + .5 * (b - a) / k, 0, 1); return a * (1 - h) + b * h + k * h * (1 - h)
class Vol:
    def __init__(s, lo=LO, hi=HI_, vox=VOX): s.lo, s.vox = np.array(lo), vox; s.ax = [np.arange(l, h, vox) for l, h in zip(lo, hi)]; s.G = np.stack(np.meshgrid(*s.ax, indexing='ij'), -1).astype(np.float32); s.sh = s.G.shape[:3]
    def limb(s, pts, k=.004, acc=None):
        acc = np.full(s.sh, -.03, np.float32) if acc is None else acc
        for p, q in zip(pts, pts[1:]):
            a, b, ra, rb = np.array(p[:3], float), np.array(q[:3], float), p[3], q[3]; m = max(ra, rb) + .02; sl = tuple(slice(max(int((min(a[i], b[i]) - m - s.lo[i]) / s.vox), 0), max(int((max(a[i], b[i]) + m - s.lo[i]) / s.vox), 1)) for i in range(3)); P = s.G[sl]
            t = np.clip((P - a) @ (b - a) / ((b - a) @ (b - a) + 1e-12), 0, 1); acc[sl] = smax(acc[sl], ra + (rb - ra) * t - np.linalg.norm(P - a - t[..., None] * (b - a), axis=-1), k)
        return acc
    def blob(s, c, r, k=.008, acc=None): q = (s.G - np.array(c)) / np.array(r); n = np.linalg.norm(q, axis=-1); d = (1 - n) * min(r); return d if acc is None else smax(acc, d, k)
    def at(s, grid, P): return map_coordinates(grid, ((np.asarray(P) - s.lo) / s.vox).T, order=1, mode='nearest')
def pn(p, *q): return sum(np.abs(x) ** p for x in q) ** (1 / p)
def egg(v, c, m, r, k=.008, acc=None, p=2.):
    """A blob in a frame of its own (m: three directions, r: how far along each)."""
    q = v.G - np.asarray(c, np.float32); d = (1 - pn(p, *[(q @ np.asarray(e, np.float32)) / x for e, x in zip(m, r)])) * min(r); return d if acc is None else smax(acc, d, k)
def digit(v, j, knob=1.):
    """A finger: its three bones flattened where they lie against the next, thinner between the joints, a bony corner where it
    bends, a full pad at the end."""
    p, _, w = J[j]; acc = np.full(v.sh, -.03, np.float32); fr = [frame(j, k) for k in range(3)]
    lo, hi = np.min(p, 0) - .022, np.max(p, 0) + .022; sl = tuple(slice(max(int((lo[i] - v.lo[i]) / v.vox), 0), max(int((hi[i] - v.lo[i]) / v.vox), 1)) for i in range(3)); G = v.G[sl]; F = np.full(G.shape[:3], -.03, np.float32); q_ = 2.7 if j < 4 else 2.4
    for k in range(3):
        a, b = p[k], p[k + 1]; u, o, s = fr[k]; L = np.linalg.norm(b - a); r0, r1 = w[k], w[k + 1]
        if k == 2: L -= r1 * .85
        Q = G - a; x = Q @ u; t = np.clip(x / L, 0, 1); n = Q @ o; c = Q @ s; r = r0 + (r1 - r0) * t
        if k < 2: r = r * (1 - (.035, .035)[k] * np.sin(PI * t) ** 1.5)                    # the waist between two joints
        else: r = r * (1 - .05 * np.sin(PI * np.clip(t / .5, 0, 1)) + .05 * np.sin(PI * np.clip((t - .35) / .65, 0, 1)))
        n = n - (.0006 if k < 2 else -.0008 * np.sin(PI * t)); n = np.where(n < 0, n / 1.04, n / (1. if k < 2 else 1 - .10 * t))
        F = smax(F, r - pn(q_, n, c, x - t * L), .0022)
    for k, (up, wd, ln, lift) in ((1, (1.03, .97, .94, .0014)), (2, (.99, .95, .90, .0003))):                       # the corner of a bent joint
        o = fr[k - 1][1] + fr[k][1]; o /= np.linalg.norm(o); s = fr[k][2]; bend = np.linalg.norm(fr[k][0] - fr[k - 1][0]); r = w[k]; c = p[k] + o * lift * knob * bend; Q = G - c; F = smax(F, (1 - pn(3., (Q @ o) / (r * up), (Q @ s) / (r * wd), (Q @ np.cross(o, s)) / (r * ln))) * r * ln, .006)
    acc[sl] = F; return acc
def sculpt(thick, knob=1.):
    """The gloved hand. thick(F, S): how thick the glove is there."""
    if J is JO: return sculpt_open(thick, knob)
    v = Vol(); G = v.G; palm = np.full(v.sh, -.03, np.float32); at = lambda b, s, d: W0 + BACK * b + SIDE * s + D * d
    for (p, _, w), y0, r0 in zip(J[:4], (.0125, .0030, -.0065, -.0155), (.0140, .0145, .0140, .0130)):                # the bones of the back of the hand, the skin drawn over the knuckles
        c = np.array([.0335, y0, -.0340]); m = p[0]; h = c * .45 + m * .55 + (.0012, 0, 0); palm = v.limb([(*c, r0), (*h, r0 * .5 + w[0] * .5), (*(m - (.0020, 0, .0020)), w[0] * 1.0)], .008, palm)
    palm = v.blob((.0320, .0000, -.0080), (.0150, .0330, .0330), .010, palm)
    palm = v.limb([(.0290, .0290, .0060, .0100), (.0230, .0330, -.0140, .0095), (.0150, .0330, -.0300, .0120)], .010, palm)                      # the web to the thumb
    palm = v.limb([(.0250, .0080, -.0420, .0165), (.0110, .0240, -.0350, .0165), (.0080, .0340, -.0340, .0130)], .008, palm)                       # the ball of the thumb
    palm = v.limb([(.0240, -.0170, -.0400, .0170), (.0170, -.0250, -.0260, .0160), (.0230, -.0310, -.0040, .0125)], .010, palm)                  # the heel under the little finger
    palm = egg(v, at(-.0010, 0, .002), (BACK, SIDE, D), (.0265, .0330, .0300), .012, palm, 2.2)                          # the wrist, round, so the cuff turns on it
    H = palm.copy(); fing = np.full(v.sh, -.03, np.float32); X = G[..., 0]; tip = np.linalg.norm(G - J[4][0][3], axis=-1)
    for j, (p, _, w) in enumerate(J):
        F = digit(v, j, knob)
        if j < 4: o = out_of(j, p[0]) + np.array([.35, 0, .1]); o /= np.linalg.norm(o); F = v.blob(p[0] + o * .0026 * knob, (w[0] * .92,) * 3, .006, F); k = .0012 + .0065 * np.clip((X - .006) / .014, 0, 1)
        else: k = .0012 + .0110 * np.clip((tip - .036) / .022, 0, 1)
        H = np.maximum(H, smax(palm, F, k)); fing = np.maximum(fing, F)
    v.own = fing - palm; H = np.minimum(H, np.hypot(X, G[..., 2]) - RG + .0018)                       # room for what it holds
    Fg, Sg, Ag, _ = place(v.G.reshape(-1, 3)); Fg[(v.own.ravel() < -.0004) & (Sg > 1)] = -1; near = np.abs(H) < .012; t = np.zeros(H.size, np.float32); n = near.ravel(); t[n] = thick(Fg[n], Sg[n]); H = H + t.reshape(H.shape); v.H = gaussian_filter(H, .7); v.soft = gaussian_filter(H, 4.); return v
def skin_mesh(v, tris, cut=True):
    b = np.minimum(v.H, WRIST_CUT + .006 - (v.G - W0) @ D) if cut else v.H; V, F, _, _ = measure.marching_cubes(b, 0, spacing=(v.vox,) * 3); V = V + v.lo; A, B, C = V[F[:, 0]], V[F[:, 1]], V[F[:, 2]]
    if np.einsum('ij,ij->i', A, np.cross(B, C)).sum() < 0: F = F[:, ::-1]
    return thin_and_unwrap(V, F, tris)

# ---------------------------------------------------------------- its paint, worked out in 3D so no seam shows
class Srf3(Srf):
    def __init__(s, side, where, base, seed, den, rough, on_hand=True, v=None):
        super().__init__(side, side, base, seed, den, rough, 0., False); ok = np.isfinite(where[..., 0]); s.ok = ok; s.P = where[ok]; s.den = den
        if on_hand: s.F, s.S, s.A, s.off = place(s.P)
        if hasattr(v, 'own'): k = (v.at(v.own, s.P) < -.0004) & (s.S > 1); s.F[k], s.S[k] = -1, 0       # the palm, where a fingertip rests on it
    def full(s, v): a = np.zeros(s.hw); a[s.ok] = v; return a
    def n(s, i, mm, an=None, oct=3):
        out = 0; amp = 1
        for o in range(oct):
            g = np.random.default_rng(s.seed * 97 + i * 13 + o).normal(size=(48,) * 3); g = gaussian_filter(g, 1., mode='wrap'); g /= g.std(); out = out + amp * map_coordinates(g, (s.P / (mm / 1000 / 2 ** o) * 1.6).T % 48, order=1, mode='grid-wrap'); amp *= .55
        return s.full(out / out.std())
    def cells(s, mm, i=0):
        q = mm / 1000; g = np.random.default_rng(s.seed * 31 + i); lo = s.P.min(0) - q; n = np.ceil((s.P.max(0) - lo) / q).astype(int) + 2; I = np.unique(np.floor((s.P - lo) / q).astype(int), axis=0); I = np.unique((I[:, None] + np.stack(np.meshgrid(*[(-1, 0, 1)] * 3, indexing='ij'), -1).reshape(-1, 3)).reshape(-1, 3), axis=0)
        p = lo + (I + g.uniform(.1, .9, I.shape)) * q; d, j = cKDTree(p).query(s.P, k=2); return s.full(d[:, 0] / q), s.full(d[:, 1] / q), s.full(j[:, 0]).astype(int)
    def line(s, pts):
        """Distance to a line and how far along it, for each texel."""
        best = np.full(len(s.P), 9.); L = np.zeros(len(s.P)); l = 0
        for a, b in zip(pts, pts[1:]): ab = b - a; m = np.linalg.norm(ab); t = np.clip((s.P - a) @ ab / m ** 2, 0, 1); d = np.linalg.norm(s.P - a - t[:, None] * ab, axis=1); k = d < best; best[k] = d[k]; L[k] = l + t[k] * m; l += m
        return best, L
    def fill(s):
        ix = distance_transform_edt(~s.ok, return_indices=True)[1]
        for a in 'cHrm': setattr(s, a, getattr(s, a)[ix[0], ix[1]])
def stitched(s, d, L, w=.0011, pitch=.0040, thread='#8d7a58', gut=.45):
    """A sewn seam: the leather drawn down into a furrow, a thread over it at every stitch."""
    g = s.full(np.exp(-(d / .0016) ** 2)); s.H -= gut * g; s.lay('#120c08', g * .7, .9); t = s.full((d < w) * np.clip(1.25 - np.abs((L / pitch) % 1 - .5) * 3.4, 0, 1)); s.lay(thread, t * .95, .8, 0, .5)
def leather(s, v, base2=1.5):
    d1, d2, j = s.cells(1.15); e = np.clip((d2 - d1) * 3, 0, 1); m = .35 + .65 * cover(s.n(9, 13), .5, 1.2); s.H += .055 * e * m; s.lay(.80, (1 - e) * m, .8); s.tone(.11 * s.n(1, 16) + .05 * s.n(2, 1.6))
    b = s.full((v.at(v.H, s.P) - v.at(v.soft, s.P)) / .001); s.lay(base2, np.clip(b * .50 - .10 + .14 * s.n(3, 8), 0, 1) * .8, .40); s.lay('#120b07', np.clip(-b * .85 + .10 * s.n(4, 6), 0, 1) * .85, .92)
    f = s.full(np.where(s.F >= 0, s.S, -1)); near = np.zeros(s.hw)                              # folds where it bends
    for c in (1, 2): near = np.maximum(near, np.exp(-((f - c) / .13) ** 2) * (f > 0))
    q = np.sin(f * 52 + .8 * s.n(6, 9)); s.H += near * .20 * q; s.lay('#160e09', near * np.clip(-q, 0, 1) * .5, .9)
    s.lay('#241710', cover(s.n(8, 11), .25, 1.3) * .5, .85)
def seams(s, stop=2.7, thread='#8d7a58'):
    for sg in (1, -1):                                                 # down both sides of every finger
        a = np.where((s.F >= 0) & (s.S < stop) & (s.S > np.where(s.F == 4, 1.05, .30)), np.abs(s.A - sg * 1.45) * .0100, 9.); L = s.S * .035; stitched(s, a, L, thread=thread)
def onback(v, ys, zs):
    """Points on the back of the hand."""
    out = []
    for y, z in zip(ys, zs): x = np.arange(.08, .02, -.0004); a = v.at(v.H, np.c_[x, np.full(len(x), y), np.full(len(x), z)]); i = np.argmax(a > 0); out.append(np.array([x[i], y, z]))
    return cr(out, 6)
def points(s, v, thread='#8d7a58', width=.0012):
    """The three rows of stitching on the back of every glove since the Middle Ages."""
    for y0, y1 in ((.0165, .0225), (.0010, .0010), (-.0150, -.0235)): d, L = s.line(onback(v, np.linspace(y0, y1, 6), np.linspace(-.034, .012, 6))); s.H += s.full(np.exp(-((d - .0026) / .0012) ** 2)) * .45; stitched(s, d, L, width, .0042, thread)
def flesh(s, v, m):
    """Bare fingers: m 1 where the glove has ended."""
    F, S_, A = s.F, s.S, s.A; t = .5 + .5 * np.tanh(s.n(11, 9) * .6); c = mix(np.ones((*s.hw, 3)) * rgb('#7b5e50'), rgb('#917264'), t); red = np.zeros(s.hw)
    for k in (1, 2, 3): red += s.full(np.exp(-((S_ - k) / .22) ** 2) * (np.abs(A) < 1.4))
    c = mix(c, rgb('#80503f'), red * .5); s.c = mix(s.c, c, m); s.r = s.r * (1 - m) + .55 * m; d1, d2, _ = s.cells(1.2, 5); s.H += m * .04 * np.clip((d2 - d1) * 3, 0, 1)
    for k in (1, 2): r = s.full(np.exp(-((S_ - k) / .10) ** 2) * (np.abs(A) < 1.2)); w = np.sin(s.full(S_) * 78 + 1.2 * s.n(12, 6)); s.H += m * r * .30 * w; s.lay(.6, m * r * np.clip(-w, 0, 1) * .8)
    s.lay('#3a261b', cover(s.n(13, 8), .32, 1.2) * m * .5, .7); b = s.full((v.at(v.H, s.P) - v.at(v.soft, s.P)) / .001); s.lay('#24150f', np.clip(-b * .7, 0, 1) * m * .7)
    u = (S_ - 2.71) / .18; w = A / .47; q = np.where((F >= 0) & (S_ > 2.2), np.maximum(np.abs(u) ** 3 + np.abs(w) ** 3, 0) ** (1 / 3), 9.); k = s.full(np.clip((1 - q) / .10, 0, 1)); edge = s.full(np.exp(-((q - 1.06) / .09) ** 2)); s.lay('#84695a', k * .75, .40, 0, .16); s.lay('#2e1c13', edge * .60, .8, 0, -.30); s.lay('#97836e', k * s.full(np.clip((u - .62) / .2, 0, 1)) * .8)
def bake(me, name, v, tris, base, seed, rough, paint, den=DEN, on_hand=True):
    V, F, uv = skin_mesh(v, tris, on_hand); side, where = texels(V, F, uv, den); s = Srf3(side, where, base, seed, den, rough, on_hand, v); paint(s); s.fill(); mt = dressed('fine_' + name, s, depth=1.5, ao=.35); g = me._g(mt); g[0].extend(V[F].reshape(-1, 3)); g[1].extend(uv.reshape(-1, 2)); return mt

# ---------------------------------------------------------------- cloth and mail, shared like the rest
def _weave(base, seed, n, rough=.95, deep=.22, hw=(256, 256)):
    s = kit._t(base, seed, rough, 0., *hw); Y, X = np.mgrid[0:hw[0], 0:hw[1]]; w = np.sin(X * 2 * PI * n / 256) * np.sin(Y * 2 * PI * n / 256); s.H += deep * w + .05 * s.n(1, .7); s.tone(.16 * w + .10 * s.n(2, 9) + .06 * s.n(3, .8, (4, 1))); s.lay('#17110e', cover(s.n(4, 9, oct=5), .30, 1.3) * .5); return s
@tiled
def WOOL(): return _weave('#40323c', 81, 40)
@tiled
def FRIEZE(): return _weave('#453a31', 82, 34)
@tiled
def LINEN(): return _weave('#857964', 83, 58, deep=.12)
@tiled
def LINENSTRIP():
    s = _weave('#857964', 84, 48, deep=.12, hw=(64, 512)); Y = (np.mgrid[0:64, 0:512][0] + .5) / 64; k = np.clip((Y - .84) / .16, 0, 1) + np.clip((.08 - Y) / .08, 0, 1); s.lay('#17100b', k * .7, .95, 0, -.25); f = s.lines(60, 5, .1, .4, 4); s.lay(.5, f * .7, None, None, -.15); s.lay('#3c2a1d', cover(s.n(7, 7, oct=5), .28, 1.) * .55); return s
@tiled
def GAMBESON():
    """Quilted in rows, stuffed with tow, sweated through."""
    s = _weave('#5a2f2a', 85, 48, deep=.10); X = np.mgrid[0:256, 0:256][1]; q = np.abs(np.sin(X * PI * 8 / 256)); s.H += 1.5 * q ** .6; s.lay('#160c0a', np.clip(1 - q * 5, 0, 1) * .9, .95); Y = np.mgrid[0:256, 0:256][0]; s.lay('#8a7458', (np.clip(1 - q * 7, 0, 1)) * (((Y / 6) % 1) < .55) * .8, None, None, .25); s.H += .25 * q * s.n(9, 5); return s
@tiled
def MAIL():
    """Riveted rings, each through four others."""
    s = kit._t('#17171a', 86, .5, .4); n = 32; Y, X = np.mgrid[0:256, 0:256] + .5; h = np.zeros((256, 256)); lit = np.zeros((256, 256))
    for row in range(2):
        for ox in (0, .5):
            u = (X / n * 2 + (.5 if row else 0) + ox * 2) % 1 if False else ((X / 16 + .5 * row) % 1 - .5) * 16; w = ((Y / 16 + .5 * row) % 1 - .5) * 16; r = np.hypot(u, w); k = np.clip(1 - np.abs(r - 6.6) / 2.1, 0, 1); z = k ** .5 * (.75 + .25 * np.sin(np.arctan2(w, u) + row * PI)); m = z > h; h = np.where(m, z, h); lit = np.maximum(lit, k ** .5)
    s.H += h * 1.3; s.lay('#75777d', lit, .42, .55); s.tone(.10 * s.n(1, 8)); s.lay('#4a2f21', cover(s.n(2, 7, oct=5), .16, .8) * .7, .9, .1); return s
@tiled
def TRIM():
    """Tablet-woven braid: a row of lozenges between two borders."""
    s = _weave('#4d3a1f', 87, 60, deep=.10, hw=(48, 192)); Y, X = np.mgrid[0:48, 0:192] + .5; z = np.abs((X % 24) - 12) + np.abs(Y - 24) * .9; k = np.clip(1.5 - np.abs(z - 10), 0, 1) + np.clip(4 - z, 0, 1); s.lay('#937b48', k * .85, .6, .2, .3); b = np.clip(1.6 - np.abs(np.abs(Y - 24) - 18.5), 0, 1); s.lay('#937b48', b * .85, .6, .2, .3); s.lay('#1a120c', np.clip(np.abs(Y - 24) - 21, 0, 1) * .8); return s

# ---------------------------------------------------------------- fittings
def limb(me, mt, y0, y1, rb, rs, folds=0., seed=1, n=10, segs=18, m=ARM, wave=0., flare=0., f=None):
    """A sleeve or bracer down the arm: rb by rs across (each one number, or one at either end), with soft folds."""
    g = np.random.default_rng(seed); fa, fw, fs, fp = g.uniform(0, 2 * PI, 6), g.uniform(.22, .5, 6), g.uniform(-3, 3, 6), g.uniform(0, 6, 6); e = lambda v, t: v if np.isscalar(v) else np.interp(t, np.linspace(0, 1, len(v)), v)
    def R(y, a):
        t = (y - y0) / (y1 - y0); r = oval(e(rb, t), e(rs, t))(a); k = 1.
        for i in range(6): da = math.atan2(math.sin(a - fa[i] - fs[i] * (y - y0)), math.cos(a - fa[i] - fs[i] * (y - y0))); k += folds * math.exp(-(da / fw[i]) ** 2) * (.6 + .4 * math.sin(fp[i] + 26 * y))
        return r * k * (1 + wave * math.sin(y * 95 + 2 * math.sin(a))) + (f(t, a) if f else 0)
    revolve(me, mt, np.linspace(y0, y1, n + 1), R, segs, m); return R
def hoop(me, mt, y, rb, rs, w=.004, t=.0018, m=ARM, segs=18, vs=1.):
    o = oval(rb, rs); pr = [(y - w, -.002), (y - w, t * .7), (y - w * .5, t), (y + w * .5, t), (y + w, t * .7), (y + w, -.002)]; ys = np.array([p[0] for p in pr]) + np.arange(6) * 1e-7; revolve(me, mt, ys, lambda q, a: o(a) + pr[int(np.argmin(np.abs(ys - q)))][1], segs, m, vs)
def snug(me, v, mt, y, w, lift, segs=24, vs=1.):
    """A band round the wrist, lying on the glove wherever that is."""
    P = xf(WARM, [(0, y, 0)])[0]; r = np.arange(.058, .012, -.0004); aa = np.linspace(0, 2 * PI, segs + 1); Rr = []
    for a in aa: q = v.at(v.H, P + (WARM[:3, :3] @ np.array([math.cos(a), 0, math.sin(a)])) * r[:, None]); Rr.append(r[np.argmax(q > 0)])
    Rr = np.array(Rr); Rr = (np.roll(Rr[:-1], 1) + 2 * Rr[:-1] + np.roll(Rr[:-1], -1)) / 4; Rr = np.r_[Rr, Rr[:1]] + lift; pr = [(-w, -.004), (-w, -.0005), (-w * .5, 0), (w * .5, 0), (w, -.0005), (w, -.004)]; ys = np.array([y + p[0] for p in pr]) + np.arange(6) * 1e-7
    revolve(me, mt, ys, lambda t, a: np.interp(a, aa, Rr) + pr[int(np.argmin(np.abs(ys - t)))][1], segs, WARM, vs); return lambda a: np.interp(a % (2 * PI), aa, Rr)
def cord(me, mt, y, rb, rs, r, m=ARM, segs=20): a = np.linspace(0, 2 * PI, segs + 1); R = oval(rb, rs)(a); me.tube(mt, np.c_[np.cos(a) * R, np.full(segs + 1, y), np.sin(a) * R], [r] * (segs + 1), 5, m)
def on_arm(y, a, rb, rs, lift=0., m=ARM): R = oval(rb, rs)(a) + lift; return xf(m, [(math.cos(a) * R, y, math.sin(a) * R)])[0], ARM[:3, :3] @ np.array([math.cos(a), 0, math.sin(a)])
def facing(p, n, up=D):
    """A frame at p with +Y along n."""
    n = n / np.linalg.norm(n); x = np.cross(n, up); x /= np.linalg.norm(x); m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = x, n, np.cross(x, n), p; return m
def rivet(me, mt, p, n, r=.0032, h=.7): lathe(me, mt, [(r, -r * .3), (r, r * .15), (r * .7, r * h * .8), (0, r * h * 1.1)], 7, facing(np.asarray(p), np.asarray(n)))
def buckle(me, mt, lt, y, a, rb, rs, w=.011, fr=ARM):
    """An iron buckle lying on its strap, and the strap's loose end."""
    p, n = on_arm(y, a, rb, rs, .0030, fr); m = facing(p, n); q = [(-w * .62, 0, -w), (w * .62, 0, -w), (w * .62, 0, w), (-w * .62, 0, w), (-w * .62, 0, -w)]; me.tube(mt, q, [.0016] * 5, 5, m); me.tube(mt, [(-w * .6, .0008, 0), (w * .75, .0014, 0)], [.0013, .0009], 4, m)
    k = 1 if a > 0 else -1; e = [on_arm(y + .0015 * i, a + k * (.16 + .20 * i), rb, rs, .0028 + .0012 * (i == 3), fr)[0] for i in range(4)]; me.tube(lt, e, [.0036, .0036, .0034, .0020], 4)
def path(j):
    """Finger j's bone as a smooth line: points and outward directions, evenly spaced."""
    p = J[j][0]; q = [p[0]]
    for a, b, c in zip(p, p[1:], p[2:]):                       # corners cut a little, as flesh does
        L = min(np.linalg.norm(b - a), np.linalg.norm(c - b)) * .16; u, w = (a - b) / np.linalg.norm(a - b), (c - b) / np.linalg.norm(c - b); q += [b + u * L, b + u * L * .35 + w * L * .35, b + w * L]
    q = np.array(q + [p[-1]]); l = np.r_[0, np.cumsum(np.linalg.norm(np.diff(q, axis=0), axis=1))]; return np.stack([np.interp(np.linspace(0, l[-1], 61), l, q[:, i]) for i in range(3)], 1), l[-1]
def reach(v, c, d, far):
    """How far from c the glove's skin is, going along d."""
    r = np.arange(.001, max(far, .003), .0003); a = v.at(v.H, c + d * r[:, None]) < 0; return 0. if a[0] else r[np.argmax(a)] if a.any() else far
def lame(me, mt, j, l0, l1, r0, r1, lift=(.0008, .0024), arc=1.9, segs=10, ridge=0., rows=4, tip=False, dag=0., gap=False, skin=None, most=1.3):
    """One plate of a finger, bent over its back from l0 to l1 (metres along it), its far edge standing over the next; on the
    glove itself (skin), wherever that bulges past r0..r1 (at most that many times it)."""
    P, L = path(j); at = lambda l: np.array([np.interp(l / L * 60, np.arange(61), P[:, i]) for i in range(3)]) + (max(l - L, 0) + min(l, 0)) * (lambda u: u / np.linalg.norm(u))(P[-1] - P[-2] if l > L else P[1] - P[0]); a = np.linspace(-arc, arc, segs + 1); g = []
    for i in range(rows + 2):
        t = min(i / rows, 1); t = .0070 / (l1 - l0) if gap and i == 1 else t; l = l0 + (l1 - l0) * t; k = r0 + (r1 - r0) * t; h = lift[0] + (lift[1] - lift[0]) * t
        if tip: q = math.sqrt(max(1 - max(t - .35, 0) ** 2 / .43, .02)); k *= q; h *= q
        if i == rows + 1: h -= .0016 if not tip else .0
        o = []
        for x in a: ll = l + (dag * math.cos(x * PI / 2 / arc) * t if dag else 0); c = at(ll); u = at(ll + .001) - at(ll - .001); u /= np.linalg.norm(u); n = out_of(j, c); n = n - u * (n @ u); n /= np.linalg.norm(n); s = np.cross(u, n); rr = k / pn(2.5, math.cos(x), math.sin(x)); rr = rr if skin is None else max(rr, reach(skin, c, math.cos(x) * n + math.sin(x) * s, rr * (most if abs(x) < 1.2 else 1 + (most - 1) * .3))); rr += h + ridge * math.exp(-(x / .30) ** 2); o.append(c + (math.cos(x) * n + math.sin(x) * s * .97) * rr)
        g.append(o)
    m = (l0 + l1) / 2; u = at(m + .001) - at(m - .001); m = out_of(j, at(m)); m = m - u * (m @ u) / (u @ u); sheet(me, mt, g[1:-1] if gap else g[:-1], out=m); gap and sheet(me, BLACKLEATHER(), g[:2], out=m); tip or sheet(me, BLACK(), [[p + (q - p) * k for p, q in zip(g[-2], g[-1])] for k in (0, 1.7)])       # its edge, dark over the next
def sheet(me, mt, g, uv=None, out=None):
    """A grid of points as a plate: its face (outward), and its edges turned in."""
    g = np.asarray(g); R, C = g.shape[:2]; lu = np.r_[0, np.cumsum(np.linalg.norm(np.diff(g[R // 2], axis=0), axis=1))]; lv = np.r_[0, np.cumsum(np.linalg.norm(np.diff(g[:, C // 2], axis=0), axis=1))]; U = lambda i, k: uv(i / (R - 1), k / (C - 1)) if uv else (lu[k] * PX / mt.tw, lv[i] * PX / mt.th); mid = g.mean((0, 1)); nn = np.cross(g[R // 2, C // 2 + 1] - g[R // 2, C // 2 - 1], g[-1, C // 2] - g[0, C // 2]); fl = nn @ (g[R // 2, C // 2] - g[[0, -1]][:, [0, -1]].mean((0, 1)) if out is None else np.asarray(out, float)) < 0
    for i in range(R - 1):
        for k in range(C - 1): q = [(i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k)]; q = q[::-1] if fl else q; me.quad(mt, *[g[a, b] for a, b in q], *[U(a, b) for a, b in q])
def splint(me, mt, rm, y0, y1, a, rb, rs, w=.0060, n=3):
    """An iron strip riveted down a bracer."""
    g = []
    for x, h in ((-1, .0002), (-.82, .0020), (0, .0030), (.82, .0020), (1, .0002)):
        g.append([on_arm(y, a + x * w / rb, np.interp(t, (0, 1), rb if not np.isscalar(rb) else (rb, rb)), np.interp(t, (0, 1), rs if not np.isscalar(rs) else (rs, rs)), h * (1 if 0 < t < 1 else .1))[0] for t, y in zip((0, .03, .5, .97, 1), (y0, y0 + .003, (y0 + y1) / 2, y1 - .003, y1))]) if np.isscalar(rb) else None
    sheet(me, mt, g)
    for i in range(n): p, q = on_arm(y0 + .010 + (y1 - y0 - .020) * i / (n - 1), a, rb, rs, .0026); rivet(me, rm, p, q, .0030)

# ---------------------------------------------------------------- the back plate of a gauntlet, painted
def backplate(me, v, name, mt_paint, y_of, b0, b1, lift, res=1900, cols=30, rows=9, base='#7e8187', seed=91, rough=.45, met=.5, edge=.0055):
    """A plate over the back of the hand: a height field seen from the grip's axis. y_of(t): its half-widths (thumb side, little side)
    at t from wrist to knuckles; lift(y, t): how proud it stands (flutes); b0, b1(y): its near and far edges, deg round the grip."""
    if J is JO: return openplate(me, v, name, mt_paint, y_of, b1, lift, res, cols, rows, base, seed, rough, met)
    def R(y, b): r = np.arange(.082, .03, -.0005); a = v.at(v.soft, np.c_[np.cos(b) * r, np.full(len(r), y), np.sin(b) * r]) > -.0005; return r[np.argmax(a)] if a.any() or abs(y) < .004 else R(y * .93, b) - .0012
    g = np.zeros((rows + 1, cols + 1, 3))
    for i in range(rows + 1):
        t = i / rows; hi, lo = y_of(t)
        for k in range(cols + 1):
            u = k / cols; y = -lo + (hi + lo) * u; b = math.radians(b0 + (b1(y) - b0) * t); e = min(u, 1 - u) * (hi + lo); r = R(np.clip(y, -.040, .042), b) + lift(y, t) - .010 * (1 - math.sqrt(max(1 - max(1 - e / .012, 0) ** 2, 0))); g[i, k] = (math.cos(b) * r, y, math.sin(b) * r)
    w = np.linalg.norm(np.diff(g[-1], axis=0), axis=1).sum(); h = np.linalg.norm(np.diff(g[:, cols // 2], axis=0), axis=1).sum(); Wd, Hh = int(w * res), int(h * res); s = Srf(Hh, Wd, base, seed, res, rough, met, False); Y, X = np.mgrid[0:Hh, 0:Wd] + .5; mt_paint(s, X / res, Y / res, w, h); mt = dressed('fine_' + name, s)
    sheet(me, mt, g, uv=lambda a, b: (b, a)); return g

# ---------------------------------------------------------------- the open hand: on a ledge, or ready to throw
CX = .043
OPEN = ((.031, .0225, (.064, .038, .030), (30, 40, 30), .004), (.009, .0235, (.071, .045, .031), (26, 42, 32), .0), (-.013, .0222, (.066, .042, .030), (30, 46, 34), -.003), (-.033, .0192, (.052, .031, .027), (38, 50, 38), -.007))
KZ = (.040, .043, .041, .034)

# ---------------------------------------------------------------- the open hand
def chain(y, z0, lens, bends, spread, x0):
    p = np.array([x0, y, z0]); out = [p]; a = 0.
    for L, b in zip(lens, bends): a += math.radians(b); d = np.array([-math.sin(a), spread, math.cos(a)]); p = p + d / np.linalg.norm(d) * L; out.append(p)
    return out
THUMB = [np.array(p) for p in ((CX - .004, .032, -.038), (CX - .012, .058, -.012), (CX - .022, .066, .016), (CX - .034, .062, .038))]
JO = [(chain(y, z, l, b, s, CX + .004), w / 2 * .95, tuple(w / 2 * .95 * q for q in (1., .97, .86, .72))) for (y, w, l, b, s), z in zip(OPEN, KZ)] + [(THUMB, .0125, (.0145, .0125, .0115, .0088))]
class spread_hand:
    """hands.py's tools (which finger, how far along, which way is out) on the open hand."""
    def __enter__(s): g = globals(); s.old = g['J'], g['out_of']; g['J'] = JO; g['out_of'] = lambda j, p: np.array([.86, 0, .51]) if j < 4 else np.array([.55, .83, 0.])
    def __exit__(s, *a): globals().update(J=s.old[0], out_of=s.old[1])
def sculpt_open(thick, knob=1.):
    v = Vol((-.060, -.070, -.112), (.086, .092, .160), .0014); palm = np.full(v.sh, -.03, np.float32); w = lambda o, t, d: W0 + BACK * o + SIDE * t + D * d
    for j, (y0, r0) in enumerate(((.018, .0135), (.007, .0145), (-.005, .0140), (-.017, .0125))): m = JO[j][0][0]; c = np.array([CX - .003, y0, -.040]); palm = v.limb([(*c, r0), (*((c + m) / 2 + (.0010, 0, 0)), r0 * .98), (*(m - (.0040, 0, .002)), JO[j][1] * 1.04)], .010, palm)
    palm = v.blob((CX - .012, .024, -.014), (.015, .019, .030), .012, palm); palm = v.blob((CX - .010, -.026, -.014), (.014, .015, .032), .012, palm); palm = v.blob((CX - .008, .0, .018), (.013, .038, .020), .010, palm)
    palm = v.limb([(CX - .009, .012, -.044, .0180), (CX - .013, .036, -.028, .0165), (CX - .012, .052, -.016, .0130)], .010, palm)                   # the ball of the thumb
    palm = egg(v, W0, (BACK, SIDE, D), (.0265, .0330, .0300), .012, palm, 2.2)
    for y in (-.011, .011): palm = v.limb([(*w(0, y, -.012), .0210), (*w(0, y, .024), .0210), (*w(0, y * 1.2, .075), .0235)], .012, palm)
    H = palm.copy(); fing = np.full(v.sh, -.03, np.float32)
    for j, (p, _, g) in enumerate(JO):
        F = digit(v, j, knob); F = v.blob(p[0] + out_of(j, p[0]) * .0022, (g[0] * .86 * knob,) * 3, .008, F) if j < 4 else F; H = np.maximum(H, smax(palm, F, .008 if j < 4 else .012)); fing = np.maximum(fing, F)
    v.own = fing - palm; Fg, Sg, Ag, _ = place(v.G.reshape(-1, 3)); Fg[(v.own.ravel() < -.0004) & (Sg > 1)] = -1; near = (np.abs(H) < .012).ravel(); t = np.zeros(H.size, np.float32); t[near] = thick(Fg[near], Sg[near]); H = np.minimum(H + t.reshape(H.shape), .060 - (v.G - W0) @ D); v.H = gaussian_filter(H, .7); v.soft = gaussian_filter(H, 3.5); return v
def back_of(v, y, z): x = np.arange(.0855, .02, -.0004); a = v.at(v.H, np.c_[x, np.full(len(x), y), np.full(len(x), z)]); return x[np.argmax(a > 0)]
def openplate(me, v, name, mt_paint, y_of, b1, lift, res, cols, rows, base, seed, rough, met, z0=-.040, z1=.034):
    """backplate on the open hand: from the wrist (z0) to the knuckles (z1, scalloped as b1 is)."""
    g = np.zeros((rows + 1, cols + 1, 3)); m = b1(0.)
    for i in range(rows + 1):
        t = i / rows; hi, lo = y_of(t)
        for k in range(cols + 1): u = k / cols; y = -lo + (hi + lo) * u; e = min(u, 1 - u) * (hi + lo); z = z0 + (z1 + (b1(y) - m) * .0008 - 3.2 * min(y + .008, 0) ** 2 * 3 - z0) * t; g[i, k] = (back_of(v, np.clip(y, -.034, .036), z) + lift(y, t) - .012 * (1 - math.sqrt(max(1 - max(1 - e / .013, 0) ** 2, 0))), y, z)
    w = np.linalg.norm(np.diff(g[-1], axis=0), axis=1).sum(); h = np.linalg.norm(np.diff(g[:, cols // 2], axis=0), axis=1).sum(); Wd, Hh = int(w * res), int(h * res); s = Srf(Hh, Wd, base, seed, res, rough, met, False); Y, X = np.mgrid[0:Hh, 0:Wd] + .5; mt_paint(s, X / res, Y / res, w, h); sheet(me, dressed('fine_' + name, s), g, uv=lambda a, b: (b, a), out=(1, 0, 0)); return g

# ================================================================ the three
def cuffplate(me, f):
    """The bell: fluted from the wrist, a cut line down every hollow, a brass border with an engraved wave."""
    ys = np.linspace(.010, .118, 13); N = 72; aa = np.linspace(-PI, PI, N + 1); g = np.array([xf(ARM, [(math.cos(a) * f(y, a), y, math.sin(a) * f(y, a)) for a in aa]) for y in ys]); Wd, Hh, res = 720, 200, 1700; s = Srf(Hh, Wd, '#7e8187', 93, res, .46, .5, False); Y, X = (np.mgrid[0:Hh, 0:Wd] + .5); y = .010 + .108 * Y / Hh; a = -PI + 2 * PI * X / Wd
    s.forge(.24, .05, .15, .9, 11, 400); d = np.abs((a * 6 / PI + .0) % 1 - .5); d = .5 - d; engraved(s, np.where((y > .034) & (y < .096), d * .030, 1), .0012, .5); s.lay(1.35, np.clip(1 - np.abs(d - .5) / .10, 0, 1) * (y > .034) * (y < .096) * .5, .3)
    for q in (.0955, .1005): inlaid(s, np.abs(y - q), .0014)
    engraved(s, np.abs(y - .1075 - .0024 * np.sin(a * 26)), .0013, .4); s.lay('#8a7038', np.clip(1 - np.abs(y - .1085) / .0070, 0, 1) ** .3 * (np.abs(y - .1085) < .0068) * .0); mt = dressed('fine_g_bell', s); sheet(me, mt, g, uv=lambda i, k: (k, i))
def guardian(fist, fore):
    """A knight's gauntlet: every finger in overlapping lames, a spiked gadling on each knuckle, a fluted back, a bell cuff edged in brass."""
    v = sculpt(lambda F, S_: -.0010 - .0034 * (F < 4) * np.exp(-((S_ - 1) / .30) ** 2), .7); st, dk, br = PLATE(), DARKPLATE(), BRASS()
    def paint(s): leather(s, v, 1.4); seams(s)
    bake(fist, 'g_glove', v, 3600, '#33261d', 61, .6, paint, 2000)
    for j in range(4):
        r = J[j][1]; L = path(j)[1]; b0, b1, _ = [np.linalg.norm(q - p) for p, q in zip(J[j][0], J[j][0][1:])]; c = np.array([-.002, b0 * .40, b0 - .0105, b0 + .0085, b0 + b1 * .66, b0 + b1 + .0045, L + .002]); g = lambda l: girth(j, max(l, 0)); bump = lambda l: .0015 * math.exp(-((l - b0) / .010) ** 2)
        for i in range(len(c) - 1): lame(fist, dk if i % 2 else st, j, c[i] - .003, c[i + 1] + .0014, g(c[i]) * 1.01, g(c[i + 1]) * 1.01, (.0002 + bump(c[i]), .0028 + bump(c[i + 1])), 1.85 if i < 5 else 2.15, 12, .0016 if i < 5 else .0008, 4 if i < 5 else 7, i == len(c) - 2, .0020, i > 0, v, 1.45)
        p = J[j][0][0]; o = out_of(j, p); q = (lambda z: z / np.linalg.norm(z))(o + np.array([.35, 0, 0])); lame(fist, dk, j, -.012, .012, r * .98, r * 1.06, (.0012, .0040), 1.15, 10, .0016, 4, False, .003)
        P = p + q * (r * 1.05 + .0040); lathe(fist, br, [(.0062, -.003), (.0062, .0008), (.0046, .0016)], 8, facing(P, q)); point(fist, st, P + q * .0008, P + q * .0080, .0044, 4)
    L = path(4)[1]; c = np.r_[np.linspace(.010, L - .024, 5), L + .002]; g = lambda l: girth(4, max(l, 0))
    for i in range(5): t = i / 4; lame(fist, dk if i == 2 else st, 4, c[i] - (.003 if J is not JO else .006), c[i + 1] + .0012, g(c[i]) * 1.03, g(c[i + 1]) * 1.02, (.0002, .0030 if J is not JO else .0014), 1.7, 12, .0016, 4 if i < 4 else 7, i == 4, .002, i > 0, v, 1.6)
    ks = [J[j][0][0][1] for j in range(4)]
    def flutes(y, t): return .0040 + .0016 * max(abs(math.sin((y + .046) / .092 * PI * 7)), .25) * math.sin(PI * min(max(t * 1.1, 0), 1)) ** .5
    def pp(s, X, Y, w, h):
        s.forge(.24, .05, .15, .8, 11, 400); e = np.minimum.reduce([X, w - X, Y, h - Y]); q = np.minimum(h - Y, np.minimum(X, w - X)); inlaid(s, np.abs(q - .0045), .0034); engraved(s, np.abs(q - .0082), .0011, .4)
        for x in np.linspace(.012, w - .012, 9): d = np.abs(X - x - (X - w / 2) * 0) ; engraved(s, np.where(q > .012, d, 1), .0010, .35)
        punched(s, X, Y, [(x, h - .0112) for x in np.arange(.010, w - .008, .0052)], .0011, .4); arris(s, e, .0014, .7)
    g = backplate(fist, v, 'g_back', pp, lambda t: (.034 + .012 * t, .033 + .011 * t), -46, lambda y: 13 + 3.5 * math.cos((y - .010) / .0225 * 2 * PI), flutes)
    for k in (3, 10, 20, 27): p = g[1, k]; rivet(fist, br, p, (1, 0, -.35), .0030)
    for i, (y, a, b) in enumerate(((-.012, 0, 0), (-.002, 0, 0), (.008, 0, 0))): snug(fist, v, dk if i % 2 else st, y, .0062, (.0010, .0022, .0034)[i])
    # the bell of the cuff
    bell = lambda y: np.interp(y, (.012, .024, .040, .062, .088, .118), (.0340, .0348, .0380, .0460, .0570, .0690)); f = lambda y, a: (bell(y) * (1 + .15 * math.sin(a) ** 2)) * (1 + (.055 * min(max((y - .030) / .03, 0), 1)) * (abs(math.sin(a * 6)) ** .7 - .6)); cuffplate(fore, f)
    revolve(fore, BLACK(), np.linspace(.030, .1175, 5)[::-1], lambda y, a: f(y, a) - .0012, 24, ARM); w = lambda y, l: (lambda a: f(y, a) + l)
    for y, h, mt in ((.1015, .0030, br), (.1175, .0034, br), (.0300, .0024, br)): a = np.linspace(0, 2 * PI, 49); fore.tube(mt, xf(ARM, np.c_[np.cos(a) * [f(y, x) for x in a], np.full(49, y), np.sin(a) * [f(y, x) for x in a]]), [h * .6] * 49, 6)
    for k in range(16): a = 2 * PI * k / 16 + PI / 12; R = f(.1095, a); p = xf(ARM, [(math.cos(a) * R, .1095, math.sin(a) * R)])[0]; rivet(fore, br, p, ARM[:3, :3] @ np.array([math.cos(a), -.35, math.sin(a)]), .0028)
    buckle(fore, IRON(), BLACKLEATHER(), .020, .85, .0352, .0402, .0080); hoop(fore, BLACKLEATHER(), .020, .0348, .0400, .0050, .0014, segs=22)
    # mail, a vambrace of two plates strapped over quilting
    limb(fore, MAIL(), .092, .190, .0480, .0520, .02, 3, 5, 22); y0, y1 = .165, .400; F = limb(fore, st, y0, y1, (.0530, .0590, .0620), (.0560, .0610, .0630), 0, 1, 8, 28, f=lambda t, a: .0035 * math.exp(-(a / .16) ** 2) + .0010 * math.sin(PI * t))
    for y, a, b in ((y0, .0540, .0570), (y1, .0632, .0642)): cord(fore, br, y, a, b, .0026)
    for y, a, b in ((.205, .0560, .0585), (.345, .0615, .0635)): hoop(fore, LEATHER(), y, a, b, .0070, .0018, segs=24); buckle(fore, IRON(), LEATHER(), y, .75, a + .001, b + .001, .0095)
    for s in (1, -1):
        for y in np.linspace(y0 + .014, y1 - .014, 7): t = (y - y0) / (y1 - y0); p, n = on_arm(y, s * 1.62, np.interp(t, (0, .5, 1), (.0530, .0590, .0620)), np.interp(t, (0, .5, 1), (.0560, .0610, .0630)), .0002); rivet(fore, br, p, n, .0030)
    limb(fore, GAMBESON(), y1 - .02, 1.1, (.0600, .0700, .0740), (.0610, .0700, .0740), .06, 5, 16, 24, wave=.02)

def arcanist(fist, fore):
    """A scholar's fingerless glove, sewn with waxed thread, over cold bare fingers; a ring of office; linen strips; a wool robe."""
    cut = lambda F: np.where(F == 4, 1.55, 1.18); v = sculpt(lambda F, S_: np.where((F < 0) | (S_ < cut(F)), .0014, 0.) + np.where((F >= 0) & (np.abs(S_ - cut(F) + .04) < .05), .0010, 0.))
    def paint(s):
        g = s.full(((s.F < 0) | (s.S < cut(s.F))) * 1.); bare = s.ok * (1 - g); leather(s, v, 1.45); points(s, v); seams(s, 1.0); e = np.where(s.F >= 0, np.abs(s.S - cut(s.F) + .09) * .035, 9.); stitched(s, e, s.A * .0105, pitch=.0036); s.lay('#0f0a08', s.full(np.where(s.F >= 0, np.exp(-((s.S - cut(s.F)) / .035) ** 2), 0)) * .7, .9); H, r = s.H.copy(), s.r.copy(); s.H = s.H * g; flesh(s, v, bare)
    bake(fist, 'a_glove', v, 6400, '#4a2c34', 71, .62, paint)
    p, r, _ = J[2]; u = (p[1] - p[0]) / np.linalg.norm(p[1] - p[0]); c = p[0] + (p[1] - p[0]) * .60; o = out_of(2, c); o = o - u * (o @ u); o /= np.linalg.norm(o); m = facing(c, u, o); lathe(fist, BRASS(), [(r * .98, -.0030), (r * 1.16, -.0026), (r * 1.20, 0), (r * 1.16, .0026), (r * .98, .0030)], 18, m)
    q = facing(c + o * (r * 1.16 + .0008), o, u); rim_of(fist, BRASS(), 'sapphire', .0058, q, 1.30, .22); t = _opal(); lathe(fist, t, [(.0060, 0), (.0056, .0014), (.0040, .0028), (.0020, .0034), (.0001, .0036)], 14, q)
    snug(fist, v, CORD(), -.0062, .0024, .0022); snug(fist, v, CORD(), -.0010, .0024, .0022)
    # the cuff laces up the back
    f = lambda t, a: .0010 * math.sin(7 * a) * t; limb(fore, LEATHERDYED(), .004, .070, (.0310, .0372, .0455), (.0382, .0432, .0500), .02, 7, 6, 24, f=f); cord(fore, BLACKLEATHER(), .0695, .0457, .0502, .0021)
    for k in range(5):
        y = .014 + k * .011; a, b = np.interp(y, (.004, .037, .070), (.0310, .0372, .0455)), np.interp(y, (.004, .037, .070), (.0382, .0432, .0500))
        for s in (1, -1): p0, n0 = on_arm(y, s * .26, a, b, .0004); rivet(fore, BRASS(), p0, n0, .0024, .5); p1, _ = on_arm(y + .0055, 0, a, b, .0030); p2, _ = on_arm(y + .011, -s * .26, a, b, .0014); k < 4 and fore.tube(CORD(), [p0, p1, p2], [.0014] * 3, 5)
    for s in (1, -1): p0, _ = on_arm(.058, s * .26, .0436, .0486, .001); p1, _ = on_arm(.066, s * .10, .0450, .0496, .004); p2, _ = on_arm(.086, s * .30, .0470, .0516, .003); p3, _ = on_arm(.104, s * .22, .0474, .0520, .0035); fore.tube(CORD(), cr([p0, p1, p2, p3], 4), [.0014] * 13, 5)
    e = M(ARM, S(1, 1, 1.12)); wrap(fore_m(fore, e), LINENSTRIP(), .064, .235, lambda y: .0460 + .014 * (y - .064), .0190, .0022, 18, .10)
    # the robe: a wide sleeve turned back, with a braid
    rb, rs = (.0720, .0700, .0740), (.0760, .0730, .0760); f = lambda t, a: .0; R = limb(fore, WOOL(), .170, 1.1, (.0760, .0690, .0720, .0740, .0750), (.0800, .0730, .0740, .0750, .0760), .10, 9, 26, 30, wave=.015)
    revolve(fore, WOOL(), np.linspace(.172, .30, 4)[::-1], lambda y, a: R(y, a) - .0030, 24, ARM); cu = lambda y, a: R(y, a) + .0046 + .0010 * math.sin(5 * a); ys = np.linspace(.166, .232, 4); revolve(fore, WOOL(), np.r_[.1655, ys], lambda y, a: cu(y, a) - (.006 if y < .1658 else 0), 30, ARM); revolve(fore, WOOL(), [.232, .2335], lambda y, a: cu(y, a) - (.004 if y > .2325 else 0), 30, ARM)
    braid(fore, TRIM(), .180, .214, lambda y, a: cu(y, a) + .0010, 30)

def grappler(fist, fore):
    """A climber's glove, patched and scuffed: iron over the knuckles, straps at the wrist, a bracer of iron splints on leather."""
    v = sculpt(lambda F, S_: np.full(F.shape, .0014)); ir, dk = IRON(), DARK()
    def paint(s):
        leather(s, v, 1.6); seams(s, 2.75, '#7a6a4e'); points(s, v, '#7a6a4e'); k = s.full(np.where((s.F >= 0) & (np.abs(s.A) > 1.55) & (s.S > .3), 1., 0)); s.lay('#241912', k * .6, .75)       # a harder palm, sewn on
        for j, a, b in ((0, 1.12, 1.88), (2, 1.15, 1.9), (4, 1.2, 2.0)): q = np.where(s.F == j, np.maximum(np.maximum(a - s.S, s.S - b) * .036, (np.abs(s.A) - 1.1) * .010), 9.); m = s.full((q < 0) * 1.); s.lay('#5d4630', m * .75, .7, 0, .45); stitched(s, np.abs(q + .0020), (s.S * .036 + s.A * .010), .0008, .0034, '#9a865f', .2)       # patches
    bake(fist, 'r_glove', v, 6200, '#453022', 75, .66, paint)
    for j in range(4): r = girth(j, .021); lame(fist, ir, j, .011, .031, r * 1.10, r * 1.08, (.0012, .0018), 1.15, 8, .0006, 3, False, .003); P, L = path(j); c = P[int(21 / 1000 / L * 60)]; o = out_of(j, c); [rivet(fist, STEEL(), c + o * (r * 1.06 + .0012) * math.cos(a) + np.array([0, 1, 0]) * (r * 1.06 + .0012) * math.sin(a), o * math.cos(a) + np.array([0, 1, 0]) * math.sin(a), .0024) for a in (-.75, .75)]
    def pp(s, X, Y, w, h):
        s.forge(.42, .34, .9, 1.5, 8, 140, '#2b2520'); e = np.minimum.reduce([X, w - X, Y, h - Y]); engraved(s, np.abs(e - .0040), .0014, .5); arris(s, e, .0016, .6); engraved(s, dist(shapely.MultiLineString([[(w * .5 - .006, h * .5 - .005), (w * .5 + .006, h * .5 + .005)], [(w * .5 - .006, h * .5 + .005), (w * .5 + .006, h * .5 - .005)]]), X, Y), .0016, .5)
    for i, (b0, b1, hw) in enumerate(((-38, -21, .036), (-18, 0, .040), (3, 20, .044))):
        g = backplate(fist, v, f'r_back{i}', pp, lambda t: (hw, hw * .97), b0, lambda y: b1, lambda y, t: .0024 + .0012 * math.sin(PI * t), cols=14, rows=4, base='#575149', seed=95 + i, rough=.68, met=.32)
        for k in (2, 12): rivet(fist, STEEL(), g[2, k], (1, 0, -.2 + .3 * i), .0032)
    q = snug(fist, v, BLACKLEATHER(), -.004, .0068, .0022); [buckle(fist, ir, BLACKLEATHER(), -.004, a, q(a), q(a), .0085, WARM) for a in (.9, -2.2)]
    # the bracer
    limb(fore, LEATHER(), .006, .300, (.0325, .0425, .0545, .0600), (.0395, .0475, .0565, .0600), .015, 13, 12, 26); cord(fore, BLACKLEATHER(), .007, .0328, .0398, .0026); cord(fore, BLACKLEATHER(), .299, .0602, .0602, .0028); prof = lambda y: (np.interp(y, (.006, .104, .202, .300), (.0325, .0425, .0545, .0600)), np.interp(y, (.006, .104, .202, .300), (.0395, .0475, .0565, .0600)))
    for a in np.linspace(-1.75, 1.75, 6):
        g = []
        for x, h in ((-1, .0), (-.84, .0024), (0, .0034), (.84, .0024), (1, .0)):
            g.append([on_arm(y, a + x * .0066 / prof(y)[0], *prof(y), h * k)[0] for y, k in ((.022, 0), (.026, 1), (.10, 1), (.18, 1), (.276, 1), (.280, 0))])
        sheet(fore, ir, np.array(g))
        for y in (.034, .104, .174, .268): p, n = on_arm(y, a, *prof(y), .0030); rivet(fore, STEEL(), p, n, .0032)
    for y in (.068, .140, .222): a, b = prof(y); hoop(fore, BLACKLEATHER(), y, a + .0030, b + .0030, .0064, .0018, segs=24); buckle(fore, ir, BLACKLEATHER(), y, .30, a + .004, b + .004, .0092)
    limb(fore, FRIEZE(), .285, 1.1, (.0660, .0720, .0740), (.0660, .0720, .0740), .10, 15, 20, 26, wave=.02); cord(fore, FRIEZE(), .286, .0680, .0680, .0075)

@tiled
def LEATHERDYED(): return kit._hide('#4a2c34', 45, .6)
def _opal():
    _m = kit._m
    if 'opal' not in _m:
        s = Srf(96, 96, '#8f95a0', 88, 5000, .12, 0., False); a = s.n(1, 3); b = s.n(2, 3); s.lay('#4f8f86', np.clip(a, 0, 1) * .8); s.lay('#a0607a', np.clip(b, 0, 1) * .7); s.lay('#c9a35c', np.clip(-a * b, 0, 1) * .5); m = Material('fine_opal', to_img(np.clip(s.c, 0, 255).astype(np.uint8)), rough=.12, emissive=(.18,) * 3, emissive_tex=True); _m['opal'] = m
    return _m['opal']
class _Placed:
    """A mesh seen through a matrix, for parts that are built round +Y."""
    def __init__(s, me, m): s.me, s.m = me, m
    def quad(s, mt, a, b, c, d, *uv): s.me.quad(mt, *xf(s.m, [a, b, c, d]), *uv)
    def tube(s, mt, pts, rad, sides=6, m=np.eye(4)): s.me.tube(mt, pts, rad, sides, s.m @ m)
fore_m = _Placed
def fist_m(me): return me
def braid(me, mt, y0, y1, R, segs):
    a = np.linspace(0, 2 * PI, segs + 1); n = 11
    for i in range(segs): q = [(y0, i), (y1, i), (y1, i + 1), (y0, i + 1)]; me.quad(mt, *xf(ARM, [(math.cos(a[k]) * R(y, a[k]), y, math.sin(a[k]) * R(y, a[k])) for y, k in q]), *[(k / segs * n / 2, 0. if y == y0 else 1.) for y, k in q])

def hand(cls, right=True, opened=False):
    if opened:
        with spread_hand(): return hand(cls, right)
    fist, fore = new(), new(); fist.name, fore.name = 'Fist', 'Forearm'; fist.crease = fore.crease = math.cos(math.radians(50)); arm_in_fist = M(T(*W0)); ff = new()
    {'guardian': guardian, 'arcanist': arcanist, 'grappler': grappler}[cls](_Fist(fist), fore)
    root = Node('HandR' if right else 'HandL'); wr = W0 * ((-1, 1, 1) if right else (1, 1, 1))
    if right: [mirror(m) for m in (fist, fore)]
    root.add(Node('Fist', fist), Node('Forearm', fore, t=tuple(wr))); return root
class _Fist:
    """The fist's mesh."""
    def __init__(s, me): s.me = me
    def _g(s, mt): return s.me._g(mt)
    def quad(s, *a): s.me.quad(*a)
    def tri(s, *a): s.me.tri(*a)
    def tube(s, mt, pts, rad, sides=6, m=np.eye(4)): s.me.tube(mt, pts, rad, sides, m)
    def loft(s, *a, **k): s.me.loft(*a, **k)
def mirror(me):
    for g in me.groups.values():
        P = np.asarray(g[0], float) * (-1, 1, 1); U = np.asarray(g[1], float); P = P.reshape(-1, 3, 3)[:, [0, 2, 1]]; U = U.reshape(-1, 3, 2)[:, [0, 2, 1]]; g[0][:] = list(P.reshape(-1, 3)); g[1][:] = list(U.reshape(-1, 2))
