"""The Grappler's left arm: an open climbing glove (skinned, it closes through its "grip" animation) under a windlass strapped
to the forearm, a hemp rope wound on its drum; and the hooks it throws, each in the three looks of heads.py. Same hand space as
hands.py; the hooks are docked over the back of the hand (HOOK), each a file of its own."""
from kit import *
import kit
from kit import _m
from heads import setting, band, cusped, foil
import hands, glb_kit
from hands import *
from hands import _Placed
from staffs import put, COPPER
EYE = np.array([.074582, -.000165, -.028321])            # where the rope leaves the docked hook (the game's rope is set to it)
HOOK = M(T(*(EYE + (0, 0, .0096))), np.array([[0, 0, 1., 0], [1., 0, 0, 0], [0, 1., 0, 0], [0, 0, 0, 1.]]), S(.8, .8, .8))       # hooks: +Y forward, X across the hand, +Z off it
def glove(me):
    with spread_hand():
        v = sculpt(lambda F, S_: np.full(F.shape, .0012)); ir = IRON(); V, F, uv = skin_mesh(v, 6600, False); side, where = hands.texels(V, F, uv, 2300); s = Srf3(side, where, '#453022', 76, 2300, .66, v=v)
        leather(s, v, 1.6); seams(s, 2.75, '#7a6a4e'); points(s, v, '#7a6a4e'); k = s.full(np.where((s.F >= 0) & (np.abs(s.A) > 1.55) & (s.S > .3), 1., 0)); s.lay('#241912', k * .6, .75); pal = s.full(np.clip((CX - .006 - s.P[:, 0]) / .004, 0, 1) * (s.F < 0)); s.lay('#241912', pal * .55, .78)
        for j, a, b in ((1, 1.12, 1.88), (3, 1.15, 1.9), (4, 1.2, 2.0)): q = np.where(s.F == j, np.maximum(np.maximum(a - s.S, s.S - b) * .036, (np.abs(s.A) - 1.1) * .010), 9.); m = s.full((q < 0) * 1.); s.lay('#5d4630', m * .75, .7, 0, .45); stitched(s, np.abs(q + .0020), (s.S * .036 + s.A * .010), .0008, .0034, '#9a865f', .2)
        s.fill(); mt = dressed('fine_l_glove', s, depth=1.5, ao=.35); g = me._g(mt); g[0].extend(V[F].reshape(-1, 3)); g[1].extend(uv.reshape(-1, 2))
        for j in range(4): r = JO[j][1]; lame(me, ir, j, .014, .038, r * 1.12, r * 1.06, (.0014, .0020), 1.15, 8, .0006, 3, False, .003); P, L = path(j); c = P[int(25 / 1000 / L * 60)]; u = P[30] - P[20]; u /= np.linalg.norm(u); o = np.array([1., 0, 0]); o = o - u * (o @ u); o /= np.linalg.norm(o); [rivet(me, STEEL(), c + (o * math.cos(a) + np.array([0, 1, 0]) * math.sin(a)) * (r * 1.09 + .0014), o * math.cos(a) + np.array([0, 1, 0]) * math.sin(a), .0025) for a in (-.75, .75)]
        def pp(s, X, Y, w, h): s.forge(.42, .30, .9, 1.5, 8, 140, '#2b2520'); e = np.minimum.reduce([X, w - X, Y, h - Y]); engraved(s, np.abs(e - .0042), .0015, .5); arris(s, e, .0016, .6)
        for i, (z0, z1, h) in enumerate(((-.040, -.017, .0300), (-.020, .008, .0370), (.005, .033, .0420))):
            n, R_ = 14, 4; g = np.zeros((R_ + 1, n + 1, 3))
            for a in range(R_ + 1):
                for b in range(n + 1): t, u = a / R_, b / n; y = -h * .98 + h * 1.96 * u; e = min(u, 1 - u) * 2 * h; z = z0 + (z1 - z0) * t - (.010 * (2 * u - 1) ** 2 if i == 2 else .004 * (2 * u - 1) ** 2); g[a, b] = (back_of(v, np.clip(y, -.034, .036), z) + .0024 + .0014 * math.sin(PI * t) - .012 * (1 - math.sqrt(max(1 - max(1 - e / .013, 0) ** 2, 0))), y, z)
            w, hh = np.linalg.norm(np.diff(g[2], axis=0), axis=1).sum(), np.linalg.norm(np.diff(g[:, 7], axis=0), axis=1).sum(); s = Srf(int(hh * 1900), int(w * 1900), '#575149', 95 + i, 1900, .68, .32, False); Y, X = np.mgrid[0:s.hw[0], 0:s.hw[1]] + .5; pp(s, X / 1900, Y / 1900, w, hh); sheet(me, dressed(f'fine_l_back{i}', s), g, uv=lambda a, b: (b, a), out=(1, 0, 0))
            for b in (2, 12): rivet(me, STEEL(), g[2, b] + (.0004, 0, 0), (1, .3 * (b - 7) / 5, 0), .0033)
        x = back_of(v, 0, -.024); bbox(me, DARK(), (.0100, .0180, .0150), T(x + .0060, 0, -.030), .2); [bbox(me, DARK(), (.0085, .0040, .0120), T(x + .0125, s * .0072, -.030), .25) for s in (1, -1)]        # the cradle the hook sits in
    return v

# ---------------------------------------------------------------- the windlass
def gear(me):
    A = lambda y, r=0., a=0.: xf(WARM, [(math.cos(a) * r, y, math.sin(a) * r)])[0]; N = lambda a: WARM[:3, :3] @ np.array([math.cos(a), 0, math.sin(a)]); q = _Placed(me, WARM); ir, dk, st = IRON(), DARK(), STEEL()
    lathe(me, ir, [(.0400, .040), (.0465, .042), (.0510, .046), (.0525, .054), (.0510, .062), (.0480, .065), (.0380, .065)], 28, WARM); [rivet(me, st, A(.054, .0520, a), N(a), .0036) for a in np.arange(10) * PI / 5 + .3]
    lathe(me, BOGOAK(), [(.0360, .062), (.0365, .195)], 18, WARM); g = np.random.default_rng(6); n = 15; k = n * 16      # the drum, rope laid on it by hand
    t = np.linspace(0, 1, k + 1); a = t * 2 * PI * n; y = .0745 + .108 * t + .0010 * np.sin(a * .37); r = .0405 + .0005 * np.sin(a * .23 + 1); me.tube(CORD(), xf(WARM, np.c_[np.cos(a) * r, y, np.sin(a) * r]), [.0040] * (k + 1), 6)
    a = np.linspace(.4, .4 + 2 * PI * 4.4, 72); r = .0472; me.tube(CORD(), xf(WARM, np.c_[np.cos(a) * r, np.linspace(.098, .128, 72) + .002 * np.sin(a * .5), np.sin(a) * r]), [.0040] * 72, 6)      # a second lay begun
    def wheel(y, R, teeth, seed):
        p = []
        for i in range(teeth): a0, a1 = 2 * PI * i / teeth, 2 * PI * (i + 1) / teeth; p += [(R * math.cos(a0), R * math.sin(a0)), (R * .885 * math.cos(a0 + .02), R * .885 * math.sin(a0 + .02)), (R * .94 * math.cos((a0 + a1) / 2), R * .94 * math.sin((a0 + a1) / 2))]
        P = shapely.Polygon(p).difference(Point(0, 0).buffer(.0350)); plate(me, 'ratchet', P, lambda x, y, d: np.minimum(.0026, .0008 + d), lambda s, X, Y, D: (s.forge(.40, .22, .7, 1.1, 8, 200), arris(s, D, .0013, .8), engraved(s, np.abs(np.hypot(X, Y) - .0445), .0014, .5)), M(WARM, T(0, y, 0), Rx(90)), base='#66686d', seed=191, res=1500, step=.0046, inner=2.4)
    wheel(.1885, .0570, 20, 0); lathe(me, dk, [(.0360, .0660), (.0500, .0665), (.0500, .0705), (.0360, .0710)], 26, WARM)
    lathe(me, ir, [(.0460, .1960), (.0560, .1975), (.0590, .2050), (.0590, .2180), (.0560, .2240), (.0480, .2250)], 28, WARM); [rivet(me, st, A(.2115, .0586, a), N(a), .0040) for a in np.arange(12) * PI / 6 + .1]
    for a in (.62, 2.05, 3.55, 5.15):                    # straps from ring to ring, over the rope
        m = M(WARM, Ry(-math.degrees(a))); gr = [[xf(m, [(r + h, y, w)])[0] for y, r in ((.044, .0535), (.052, .0560), (.064, .0570), (.128, .0585), (.194, .0600), (.208, .0618), (.219, .0618))] for w, h in ((-.0056, -.0022), (-.0050, 0), (0, .0006), (.0050, 0), (.0056, -.0022))]; sheet(me, ir, np.array(gr), out=N(a)); [rivet(me, st, A(y, r, a), N(a), .0036) for y, r in ((.054, .0566), (.212, .0620))]
    a = -.35; m = M(WARM, Ry(-math.degrees(a))); bbox(me, dk, (.0050, .0300, .0062), M(m, T(.0625, .2010, 0), Rz(16)), .2); rivet(me, st, A(.2110, .0640, a), N(a), .0034); me.tube(ir, cr(xf(m, [(.0600, .2180, .004), (.0690, .2140, .003), (.0660, .1980, .001), (.0640, .1900, 0)]), 6), [.0013] * 19, 4)       # the pawl and its spring
    c = -1.30; m = M(WARM, Ry(-math.degrees(c)), T(.0510, .0540, 0), Rz(-90)); lathe(me, ir, [(.0185, -.004), (.0185, .0040), (.0165, .0065), (.0120, .0080), (.0001, .0082)], 16, m); [rivet(me, st, xf(m, [(.0148 * math.cos(x), .0062, .0148 * math.sin(x))])[0], N(c), .0022) for x in np.arange(6) * PI / 3]; setting(me, 'A', .0092, M(m, T(0, .0085, 0)))      # a boss, for the gem
    c = 1.75; m = M(WARM, Ry(-math.degrees(c))); lathe(me, dk, [(.0110, .050), (.0110, .062), (.0070, .064), (.0070, .073), (.0001, .0735)], 12, M(m, T(0, .1300, 0), Rz(-90))); bbox(me, dk, (.0052, .0640, .0110), M(m, T(.0705, .1040, 0)), .2); lathe(me, DRIFT(), [(.0001, .0), (.0062, .001), (.0078, .008), (.0064, .020), (.0080, .028), (.0001, .031)], 12, M(m, T(.0730, .0780, 0), Rz(-90))); rivet(me, st, xf(m, [(.0735, .1300, 0)])[0], N(c), .0042)       # the crank, folded forward
    p = [A(.080, .0445, .05), A(.056, .0600, .0), A(.046, .0610, 0), np.array([.0725, 0, -.052]), EYE + (0, 0, -.004)]; me.tube(CORD(), cr(p, 6), [.0026] * 25, 6); m = facing(A(.050, .0600, 0), D, BACK); ring(me, ir, .0062, .0020, 0, m, 14, 6)      # the rope, led through a ring to the hook's eye
    # the cuff: thick leather, its edge torn; straps, a chain that was never taken off
    s = 30; tear = .010 + .016 * g.random(s + 1); tear[1::2] *= .35; tear[-1] = tear[0]; pr = lambda y: np.interp(y, (.218, .25, .29, .335), (.0560, .0600, .0665, .0750)); C = [[xf(WARM, [(math.cos(x) * rr, yy, math.sin(x) * rr)])[0] for x, rr, yy in [(x, (pr(y) if y < .33 else pr(.335 + tear[i])) * (1 + .025 * math.sin(3 * x + y * 40)), y if y < .33 else .325 + tear[i]) for i, x in enumerate(np.linspace(0, 2 * PI, s + 1))]] for y in (.218, .235, .255, .280, .305, .335)]; sheet(me, LEATHER(), np.array(C), out=N(PI)); C2 = [[p + (W0 + D * ((p - W0) @ D) - p) * .03 for p in r] for r in C[-2:]]; sheet(me, BLACKLEATHER(), np.array(C2), out=N(0))
    for y in (.240, .292): R_ = pr(y) + .0022; hoop(me, BLACKLEATHER(), y, R_, R_, .0068, .0020, WARM, 26); buckle(me, ir, BLACKLEATHER(), y, -.40, R_ + .0012, R_ + .0012, .0098, WARM)
    for x in np.linspace(-1.2, 1.9, 5): m_ = [[on_arm(y, x + w * .0062 / .06, pr(y), pr(y), h * k, WARM)[0] for y, k in ((.250, 0), (.253, 1), (.268, 1), (.282, 1), (.285, 0))] for w, h in ((-1, .0), (-.84, .0024), (0, .0034), (.84, .0024), (1, .0))]; sheet(me, ir, np.array(m_), out=N(x)); [rivet(me, st, *(lambda p: (p, N(x)))(on_arm(y, x, pr(y), pr(y), .0034, WARM)[0]), .0028) for y in (.256, .279)]
    ca, cb = A(.246, .063, PI - .5), A(.322, .073, PI + .6); n = 11; P = [ca + (cb - ca) * t - BACK * .28 * t * (1 - t) for t in np.linspace(0, 1, n + 1)]
    for i in range(n): p0, p1 = P[i], P[i + 1]; d = p1 - p0; L = np.linalg.norm(d); d /= L; u = np.cross(d, SIDE if i % 2 else BACK); u /= np.linalg.norm(u); c = (p0 + p1) / 2; me.tube(ir, [c + d * L * .66 * math.cos(x) + u * L * .38 * math.sin(x) for x in np.linspace(0, 2 * PI, 13)], [.0021] * 13, 5)
    limb(me, LEATHER(), .300, .500, (.0610, .0660, .0690), (.0610, .0660, .0690), .02, 16, 7, 24, WARM); limb(me, FRIEZE(), .480, 1.1, (.0740, .0760, .0770), (.0740, .0760, .0770), .10, 17, 14, 24, WARM, wave=.02)

# ---------------------------------------------------------------- its bones: open, then closed on the rope
def turn(a, b): a = a / np.linalg.norm(a); b = b / np.linalg.norm(b); v = np.cross(a, b); s = np.linalg.norm(v); k = v / max(s, 1e-9); K = np.array([[0, -k[2], k[1]], [k[2], 0, -k[0]], [-k[1], k[0], 0]]); t = math.atan2(s, a @ b); return np.eye(3) + math.sin(t) * K + (1 - math.cos(t)) * K @ K
# the open hand closed on the rope: each finger's height, width, bones, where it starts (deg, radius), how far out it wraps, its slant
ROPE = .027
FINGERS = ((.0325, .0215, (.065, .038, .030), 30, .050, .039, -.0015), (.0100, .0225, (.072, .045, .031), 26, .053, .040, 0.), (-.0125, .0210, (.067, .042, .030), 33, .050, .039, .001), (-.0330, .0178, (.053, .030, .027), 46, .046, .035, .0025))
def _wrap(p0, L, R):
    """Where a bone L long from p0 ends (its angle round the grip), at radius R."""
    r0 = math.hypot(p0[0], p0[2]); return math.atan2(p0[2], p0[0]) + math.acos(max(-1., min(1., (r0 * r0 + R * R - L * L) / (2 * r0 * R))))
def rig():
    fist = []
    for y, wy, lens, a0, r0, R, dy in FINGERS:
        a0 = math.radians(a0); p = [np.array([r0 * math.cos(a0), y, r0 * math.sin(a0)])]
        for k, L in enumerate(lens): rr = R - .003 * (k == 2); a = min(_wrap(p[-1], L, rr), math.radians(300)); p.append(np.array([rr * math.cos(a), y + dy * (k + 1), rr * math.sin(a)]))
        fist.append(p)
    fist.append([np.array(p) for p in ((ROPE + .016, .03, -.04), (.012, .05, -.046), (-.016, .053, -.036), (-.037, .047, -.013))]); root = Node('GripRoot'); jo = [root]; posed, ch, lq = [], [], {}
    for c, ((op, r, _), fp) in enumerate(zip(JO, fist)):
        parent, head, R0 = root, np.zeros(3), np.eye(3); q = [op[0]]
        for k in range(3): nd = Node(f'G{c}_{k}', t=tuple(op[k] - head)); parent.add(nd); jo.append(nd); R1 = turn(op[k + 1] - op[k], fp[k + 1] - fp[k]); lq[nd.name] = np.asarray(glb_kit.mat_to_quat(R0.T @ R1), float); q.append(q[-1] + R1 @ (op[k + 1] - op[k])); parent, head, R0 = nd, op[k], R1
        ch.append((op, r * 1.05 if c < 4 else .016)); posed.append(q)
    ramp = lambda x: np.clip((x + .008) / .016, 0, 1)
    def binder(P):
        P = np.asarray(P, float); n = len(P); J_ = np.zeros((n, 4), int); W = np.zeros((n, 4)); W[:, 0] = 1; best = np.full(n, np.inf)
        for c, (op, rc) in enumerate(ch):
            sd, ss, acc = [], [], 0.
            for k in range(3): ab = op[k + 1] - op[k]; L = np.linalg.norm(ab); tr = (P - op[k]) @ ab / L ** 2; t = np.clip(tr, 0, 1); sd.append(np.linalg.norm(P - op[k] - np.outer(t, ab), axis=1)); ss.append(acc + (tr if k == 0 else t) * L); acc += L
            sd, ss = np.array(sd), np.array(ss); kk = sd.argmin(0); d, s = sd[kk, np.arange(n)], ss[kk, np.arange(n)]; take = (d < rc * 1.7) & (d < best); best[take] = d[take]; L0 = np.linalg.norm(op[1] - op[0]); L1 = L0 + np.linalg.norm(op[2] - op[1]); w = np.stack([1 - ramp(s), ramp(s) * (1 - ramp(s - L0)), ramp(s - L0) * (1 - ramp(s - L1)), ramp(s - L1)], 1); J_[take] = (0, 1 + c * 3, 2 + c * 3, 3 + c * 3); W[take] = w[take]
        return J_, W
    def grip(t):
        out = {}
        for nm, q in lq.items(): q = -q if q[3] < 0 else q; a = 2 * math.acos(min(1., q[3])); out[nm] = {'Q': (0., 0., 0., 1.) if a < 1e-6 else tuple(np.r_[q[:3] / math.sin(a / 2) * math.sin(a * t / 2), math.cos(a * t / 2)])}
        return out
    ring_ = np.array([p for q in posed[:4] for p in q[1:]]); return root, jo, binder, glb_kit.Anim('grip', 1., grip, fps=24), np.array([ring_[:, 0].mean(), .044, ring_[:, 2].mean()])
def arm():
    gl, ge = new(), new(); gl.name, ge.name = 'Glove', 'Fist'; gl.crease = ge.crease = math.cos(math.radians(50)); glove(gl); gear(ge); root = Node('HandL'); rt, jo, binder, anim, eye = rig(); gl.binder = binder
    root.add(Node('Fist', ge), rt, Node('Glove', gl, skin=jo), Node('RopeEye', t=tuple(EYE)), Node('RopeEyeGrip', t=tuple(eye)), Node('HookEye', t=tuple(EYE))); root.sockets = ge.sockets; return root, [anim]

# ---------------------------------------------------------------- the hooks (+Y the way they fly)
MTS = {'C': (IRON, IRON, IRONWIRE), 'A': (DARK, STEEL, STEEL), 'B': (BLACK, BRASS, WIRE)}
def stem(me, st, L):
    """The eye the rope is tied to, and the shank."""
    mt, fit, wire = [m() for m in MTS[st]]; me.tube(mt, [(0, -.012 + .0078 * math.cos(a), .0078 * math.sin(a)) for a in np.linspace(0, 2 * PI, 17)], [.0026] * 17, 6)
    if st == 'C': fluted(me, mt, [(.0062, -.004), (.0050, .008), (.0050, L)], 4, .12, 1.2, 16, 14, sharp=True); helix(me, wire, .004, .018, .0062, .0014, 6); tails(me, wire, .005, .0062, .016, .0010, .9)
    if st == 'A': lathe(me, mt, [(.0066, -.004), (.0074, .002), (.0074, .010), (.0050, .013), (.0047, L)], 8); [lathe(me, fit, [(.0046, y - .0022), (.0066, y - .0014), (.0066, y + .0014), (.0046, y + .0022)], 14) for y in (.018, .027, .036)]
    if st == 'B': lathe(me, mt, [(.0066, -.004), (.0076, .002), (.0076, .010), (.0050, .013)], 16); fluted(me, mt, [(.0052, .012), (.0056, .024), (.0050, L)], 6, .10, .5, 24, 10); [ring(me, fit, r, .0016, y, seg=16) for r, y in ((.0076, .002), (.0076, .0095), (.0056, .015), (.0054, .040))]
    return mt, fit, wire
def work(st, line=None, bright=.0026):
    """How a small blade is finished in each look."""
    def f(s, X, Y, D):
        s.forge(*{'C': (.42, .28, 1.0, 1.3, 8, 160, '#2b2520'), 'A': (.24, .04, .3, .8, 8, 360), 'B': (.55, .03, .25, .6, 8, 240, '#1d1d22')}[st]); ground(s, D, bright, '#b2b5bb' if st != 'C' else '#8b8379', .3 if st == 'C' else .05, 0)
        if line is not None and st != 'C': d = line(X, Y); (inlaid if st == 'B' else engraved)(s, d, .0014 if st == 'B' else .0013)
    return f
BASE = {'C': '#5a544c', 'A': '#84878d', 'B': '#4b4d54'}
def blade(me, name, st, poly, thick, m, line=None, seed=1, step=.0034, bright=.0026): plate(me, f'{name}_{st.lower()}', poly, lambda x, y, d: np.minimum(thick, .0005 + d * .8), work(st, line, bright), m, base=BASE[st], seed=seed, res=2100, step=step, inner=2.4, rough={'C': .66, 'A': .42, 'B': .42}[st])
def hub(me, st, y, mt, fit): lathe(me, mt, [(.0001, -.0095), (.0120, -.0090), (.0142, -.0060), (.0142, .0060), (.0120, .0090), (.0001, .0095)], 8 if st == 'C' else 18, M(T(0, y, 0), Rx(90))); [rivet(me, fit, (0, y, s * .0092), (0, 0, s), .0060, .8) for s in (1, -1)]; st == 'B' and ring(me, fit, .0118, .0014, .0088, M(T(0, y, 0), Rx(90)), 20, 5)
def claw(me, st):
    mt, fit, wire = stem(me, st, .046); hub(me, st, .053, mt, fit); a = np.radians(np.linspace(196, -34, 26)); c = np.array([.0395, .0560]); r = .0350; t = np.linspace(0, 1, 26); w = .0128 * (np.sin(np.pi * np.clip(.10 + t * .90, 0, 1)) ** .62) * (1 - t * .42) + .0002; w[-1] = .0002
    mid = c + np.c_[np.cos(a) * r, np.sin(a) * r * 1.12]; n = np.c_[np.cos(a), np.sin(a)]; out_, inn = mid + n * (w * .52)[:, None], mid - n * (w * .48)[:, None]
    if st == 'C':                                        # butcher's hooks, bent from bar
        for s in (1, -1): p = [(.004 * s, .050, 0)] + [(s * x, y + (.003 if s < 0 else 0), .001 * math.sin(i)) for i, (x, y) in enumerate(mid[1:])]; me.tube(mt, p, np.interp(np.linspace(0, 1, len(p)), [0, .55, .85, 1], [.0072, .0062, .0040, .0004]), 6)
        helix(me, wire, .0445, .0500, .0082, .0015, 4); return
    P = shapely.Polygon(np.vstack([out_, inn[::-1]])).buffer(0)
    if st == 'B': tg = np.gradient(mid, axis=0); tg /= np.linalg.norm(tg, axis=1)[:, None]; P = P.union(unary_union([shapely.Polygon([out_[i - 1] - n[i] * .002, out_[i] + n[i] * .0072 - tg[i] * .0062, out_[i + 1] + (out_[i + 2] - out_[i + 1]) * .3 - n[i] * .002]) for i in (8, 12, 16)])).buffer(0)
    L = LineString(mid[2:22] + n[2:22] * .0012)
    for s in (1, -1): blade(me, 'claw', st, P, .0040, M(S(s, 1, 1)) if s > 0 else Ry(180), lambda X, Y: dist(L, X, Y), 201); rivet(me, fit, (s * .0115, .0625, .0042), (0, 0, 1), .0026); rivet(me, fit, (s * .0115, .0625, -.0042), (0, 0, -1), .0026)
def harpoon(me, st):
    mt, fit, wire = stem(me, st, .062); y = .062; L = LineString([(0, y + .006), (0, y + .058)])
    if st == 'C': p = [(-.0030, 0), (-.0150, -.0120), (-.0165, -.0060), (-.0090, .020), (-.0105, .030), (-.0070, .050), (.0005, .084), (.0060, .052), (.0100, .032), (.0085, .018), (.0170, -.0040), (.0150, -.0110), (.0030, 0)]
    if st == 'A': p = [(-.0036, -.002), (-.0110, .008), (-.0185, .026), (-.0170, .042), (-.0090, .066), (0, .090), (.0090, .066), (.0170, .042), (.0185, .026), (.0110, .008), (.0036, -.002)]
    if st == 'B': p = [(-.0036, -.002), (-.0100, .006), (-.0220, .000), (-.0195, .022), (-.0130, .034), (-.0155, .044), (-.0080, .068), (0, .096), (.0080, .068), (.0155, .044), (.0130, .034), (.0195, .022), (.0220, .000), (.0100, .006), (.0036, -.002)]
    q = np.array(p) + (0, y); P = shapely.Polygon(q)
    if st == 'B': P = P.difference(unary_union([foil(s * .0080, y + .017, .0030, 3, 90) for s in (1, -1)]))
    plate(me, f'harpoon_{st.lower()}', P, lambda x, yy, d: np.minimum(.0052 if st != 'C' else .0040, .0005 + d * .58), work(st, lambda X, Y: dist(L, X, Y), .0030), base=BASE[st], seed=203, res=2100, step=.0036, inner=2.4, rough=.45 if st != 'C' else .66)
    lathe(me, mt, [(.0050, .044), (.0078, .048), (.0078, .056), (.0060, .066), (.0040, .074), (.0001, .076)], 8 if st == 'C' else 16); st == 'C' and helix(me, wire, .046, .060, .0086, .0014, 6)
    if st == 'A':
        for s in (1, -1): blade(me, 'toggle', st, shape([(0, 0), (.0100, -.0080), (.0165, -.0250)], [(.0165, -.0250), (.0040, -.0150), (-.0020, -.0040), (0, 0)]), .0022, M(T(s * .0060, .068, .0), Ry(0 if s > 0 else 180)), None, 205, .0030, .0018); rivet(me, fit, (s * .0072, .0655, .0044), (0, 0, 1), .0026)
    if st == 'B': [ring(me, fit, r, .0015, yy, seg=16) for r, yy in ((.0078, .0485), (.0078, .0555))]
def snare(me, st):
    mt, fit, wire = stem(me, st, .054); y = .058; w = .0190; lathe(me, mt, [(.0048, .046), (.0080, .050), (.0085, .058), (.0060, .064), (.0001, .066)], 8 if st == 'C' else 14)
    for s in (1, -1):
        if st == 'C': p = cr([(0, y - .002, 0), (s * .010, y + .003, 0), (s * .0185, y + .016, .001), (s * .0165, y + .040, -.001), (s * .0190, y + .078 + .006 * s, 0)], 6); me.tube(mt, p, np.interp(np.linspace(0, 1, len(p)), [0, .7, 1], [.0058, .0046, .0004]), 5); point(me, mt, (s * .0178, y + .058, 0), (s * .0060, y + .044, 0), .0030, 4)
        else:
            P = [(.0, .000), (.0080, -.0010), (.0190, .0060), (.0245, .0200), (.0232, .0480), (.0205, .0860), (.0165, .0700), (.0075, .0580), (.0160, .0600), (.0172, .0450), (.0170, .0220), (.0120, .0130), (.0, .0110)]
            if st == 'B': P = P[:4] + [(.0310, .0170), (.0240, .0290)] + P[4:5] + [(.0290, .0470), (.0226, .0580)] + P[5:]
            blade(me, 'tine', st, shapely.Polygon(np.array(P) + (0, y)).buffer(0), .0058, np.eye(4) if s > 0 else Ry(180), lambda X, Y: dist(LineString(np.array([(.010, .005), (.0195, .0130), (.0207, .0220), (.0200, .0500)]) + (0, y)), X, Y), 207)
            rivet(me, fit, (s * .0085, y + .0060, .0044), (0, 0, 1), .0028); lathe(me, fit, [(.0045, -.0030), (.0056, -.0020), (.0056, .0020), (.0045, .0030)], 10, T(s * .0205, y + .034, 0)) if False else None
    me.tube(fit, [(.0190, y + .034, .0036), (-.0150, y + .025, .0036)], [.0024, .0020], 6); rivet(me, fit, (.0190, y + .034, .0040), (0, 0, 1), .0040); a = np.linspace(0, 2 * PI * 3, 34); me.tube(wire, np.c_[.0190 + .0050 * np.cos(a), y + .034 + .0050 * np.sin(a), .0060 + .0040 * a / a[-1]], [.0010] * 34, 4)       # the catch and its spring
def grapnel(me, st):
    mt, fit, wire = stem(me, st, .072); y = .086; lathe(me, mt, [(.0050, .066), (.0072, .072), (.0102, .080), (.0102, .090), (.0070, .097), (.0040, .102), (.0001, .108)], 8 if st == 'C' else 16); st == 'B' and [ring(me, fit, r, .0016, q, seg=18) for r, q in ((.0074, .072), (.0104, .0905))]; st == 'C' and helix(me, wire, .072, .084, .0098, .0015, 5)
    for k, a in enumerate((35, 145, -35, -145)):
        low = a < 0; t = math.radians(a if not low else (-12 if a > -90 else -168)); d = np.array([math.cos(t), 0, math.sin(t)]); f = .92 if low else 1.; g = .004 * (k % 3) * (st == 'C'); p = cr([d * .004 + (0, y, 0), d * .018 * f + (0, y + .010, 0), d * .036 * f + (0, y + .004, 0), d * .046 * f + (0, y - .014 - g, 0), d * .043 * f + (0, y - .034 - g, 0)], 7); n = len(p)
        me.tube(mt, p, np.interp(np.linspace(0, 1, n), [0, .6, 1], [.0062, .0050, .0036]) if st != 'C' else np.interp(np.linspace(0, 1, n), [0, .7, 1], [.0058, .0046, .0004]), 6 if st != 'B' else 5)
        if st != 'C':                                    # a fluke on every tine
            u = p[-1] - p[-3]; u /= np.linalg.norm(u); e = p[-1]; h = ((-.011, .0038), (-.0100, .0086), (-.0040, .0076), (.006, .0050), (.022, .0002)) if st == 'A' else ((-.007, .0040), (-.0130, .0098), (-.0040, .0074), (.004, .0040), (.024, .0002)); me.tube(STEEL() if st == 'A' else mt, [e + u * x for x, _ in h], [r for _, r in h], 4); c = p[int(n * .35)]; q = p[int(n * .35) + 1] - c; ring(me, fit, .0060, .0016, 0, facing(c, q / np.linalg.norm(q)), 12, 5)
HOOKS = {'claw': claw, 'harpoon': harpoon, 'snare': snare, 'grapnel': grapnel}
def hook(kind, st): t = new(); HOOKS[kind](t, st); me = new(); put(me, t, HOOK); me.name = 'Hook'; r = Node(f'Hook_{kind}'); r.add(Node('Hook', me)); return r
