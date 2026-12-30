"""The shafts: five kinds (ItemDB.HAFTS) in the three looks of heads.py, from y=0 down to -L with the hand at -grip."""
from kit import *
from heads import band

def haft(me, style, kind, L, grip, gl=.075, r=.0165, through=False):
    """A shaft from y=0 down to -L, the hand at -grip. through: it carries on up through the head's eye, wedged on top."""
    g0, g1 = -grip - gl, -grip + gl; mt, fit, wood, wire, rm = {'A': (DARK, DARK, ASH, IRONWIRE, STEEL), 'B': (BLACK, BRASS, BOGOAK, WIRE, BRASS), 'C': (IRON, IRON, DRIFT, CORD, IRON)}[style]; mt, fit, wood, wire, rm = mt(), fit(), wood(), wire(), rm(); g = np.random.default_rng(9)
    if kind in ('ash', 'long'):                        # cleft wood shaved with a knife: flats, knots, never quite straight
        kn = [(-L * .22, 1.2, .0030), (-L * .40, 4.0, .0022), (-L * .93, 2.4, .0022)] if style == 'C' else []
        ov = lambda y, a: r * (1 + .07 * abs(y + L * .45) / L) * (1 + .022 * abs(math.cos(4 * a + (0 if style != 'C' else 6 * y)))) + (.0008 * math.sin(y * 34) if style == 'C' else .0003 * math.sin(y * 34)) + sum(k * math.exp(-((y - ky) / .010) ** 2 - (((a - ka + PI) % (2 * PI) - PI) / .55) ** 2) for ky, ka, k in kn)
        revolve(me, wood, np.linspace(-L, 0, 30), ov, 16)
        free = -g1 - .02
        if style == 'A' and free > .12:                # grooves cut round it where the hand slides up
            for y in (g1 + .022, g1 + .030, g1 + .038): ring(me, wood, r * 1.03, .0016, y, seg=16, sides=5)
        if style == 'B' and free > .10: lathe(me, CARVEDOAK(), [(r * 1.01, g1 + .014), (r * 1.07, g1 + .017), (r * 1.07, g1 + min(free * .62, .16)), (r * 1.01, g1 + min(free * .62, .16) + .003)], 16); [ring(me, wire, r * 1.06, .0015, y, seg=16) for y in (g1 + .014, g1 + min(free * .62, .16) + .004)]
        if kind == 'long':                             # bound where a long shaft would split
            for y in np.linspace(min(g1 + .035, -.012), -.035, max(2, int((L - grip) / .11))):
                band(me, mt, r * 1.03, y, .009, .0024)
                for a in range(4): b = a * PI / 2; me.ellipsoid(rm, .0032, .0032, .0032, 6, 4, T(math.cos(b) * (r * 1.03 + .0020), y, math.sin(b) * (r * 1.03 + .0020)))
            if style != 'B': helix(me, wire, g1 + .060, g1 + .085, r * 1.05, .0018, 6)
    if kind == 'bone':                                 # a shank bone over an oak core, carved, capped with iron
        t = g1 - .004; b = [(.0, 1.10), (.06, 1.02), (.25, .94), (.5, .90), (.75, .96), (.94, 1.06), (1, 1.12)]; q = lambda y: float(np.interp((y - t) / (-.004 - t), *np.array(b).T)) * r
        revolve(me, BONE(), t + (-.004 - t) * np.linspace(0, 1, 14), lambda y, a: q(y) * (1 + .05 * math.cos(2 * a + .6)), 16); lathe(me, BONE(), [(r * (1.0 if u < .5 else .95), -L + (g0 + L + .004) * u) for u in (0, .5, 1)], 14)
        free = -t; n = 1 if free < .09 else 2
        for i in range(n): c = t + free * (i + 1) / (n + 1) if n > 1 else t + free * .5; w = min(.0457 / 2, free * .3); revolve(me, CARVEDBONE(), [c - w, c - w + .001, c, c + w - .001, c + w], lambda y, a: q(y) * (1 + .05 * math.cos(2 * a + .6)) + (.0010 if abs(y - c) < w - .0005 else -.0004), 16, vs=1.) if style != 'C' or i == 0 else None
        for y, s in ((-.012, -1), (g1 + .010, 1)): dags(me, fit, r * 1.10, y, .010, 7, .0018, s, .008); band(me, mt, r * 1.14, y - s * .006, .0030, .0022)
        lathe(me, wood, [(r * .92, g0), (r * .92, g1)], 12)
    if kind == 'iron':                                 # an iron bar, beaten eight-sided, twisted hot in the middle
        a0, a1 = min(g1 + .020, -.0205), -.018; m0, m1 = (a0 + (a1 - a0) * .28, a0 + (a1 - a0) * .72); lathe(me, mt, [(r * 1.0, -L), (r * .96, m0)], 8); lathe(me, mt, [(r * .96, m1), (r * 1.0, 0)], 8); fluted(me, mt, [(r * .96, m0), (r * .96, m1)], 4, .12, 9 if style != 'C' else 6, 16, max(int((m1 - m0) / .006), 6), sharp=True)
        for y in (m0, m1): lathe(me, fit, [(r * .95, y - .008), (r * 1.14, y - .006), (r * 1.05, y - .002), (r * 1.22, y), (r * 1.05, y + .002), (r * 1.14, y + .006), (r * .95, y + .008)], 14)
        band(me, fit, r * .98, g1 + .014, .004, .0028, 14)
    if kind == 'crystal':                              # a rod of smoky quartz, held in riveted iron straps
        lathe(me, QUARTZ(), [(r * .93, -L), (r * .98, g1), (r * 1.0, -.03), (r * .96, 0)], 6); ys = np.linspace(g1 + .012, -.014, 3 if L > 1 else max(2, int((L - grip) / .10) + 1))
        for k in range(3):
            a = 2 * PI * k / 3 + .5; c, s = math.cos(a), math.sin(a); me.tube(mt, [(c * r * .99, g1 + .004, s * r * .99), (c * r * 1.01, -.008, s * r * 1.01)], [.0034, .0034], 4)
            for y in ys: me.ellipsoid(rm, .0032, .0032, .0032, 6, 4, T(c * (r + .0032), y, s * (r + .0032)))
        for i, y in enumerate(ys): band(me, fit, r * .99, y, .0065, .0028); i and dags(me, mt, r * 1.0, y - .006, .009, 6, .0016, -1, .002); i < len(ys) - 1 and dags(me, mt, r * 1.0, y + .006, .009, 6, .0016, 1, .002)
    if through:
        lathe(me, mt if kind == 'iron' else wood, [(r * .99, -.003), (r * .97, .098), (r * .90, .107), (r * .5, .1095), (.0001, .110)], 8 if kind == 'iron' else 14)
        if kind != 'iron': bbox(me, mt, (.023, .008, .0040), M(T(0, .1090, 0), Ry(12))); bbox(me, mt, (.0036, .006, .015), M(T(.003, .1090, 0), Ry(12)))
    top = r * 1.07; sw = lambda y: top * (1 + .05 * math.sin(PI * (y - g0) / (g1 - g0)))
    if style == 'C':                                   # sacking and twine
        wrap(me, RAG(), g0, g1, sw, .021, .0024, 14, .10)
        for y in (g0 + .006, g1 - .006, -grip + .012): helix(me, CORD(), y - .006, y + .006, top * 1.13, .0019, 3)
        tails(me, CORD(), g0 + .004, top * 1.12, .042, .0019, .6)
        revolve(me, wood, [-L - .005, -L - .004, -L + .002, -L + .012], lambda y, a: .0001 if y < -L - .0045 else r * (.86 if y < -L - .003 else 1.09) * (1 + .03 * math.sin(5 * a)), 14); band(me, mt, r * 1.06, -L + .018, .008, .0024); me.ellipsoid(IRON(), .0036, .0036, .0036, 6, 4, T(0, -L + .018, r * 1.06 + .0020))
    else:                                              # a leather thong wound tight, knots at its ends
        wrap(me, STRIP() if style == 'A' else BLACKSTRIP(), g0, g1, sw, .0132, .0018, 14, .02)
        if style == 'B': helix(me, WIRE(), g0, g1, [sw(y) + .0010 for y in np.linspace(g0, g1, 40)], .0010, gl * 2 / .0132 * -.5, sides=4)
        for y in (g0, g1): knot(me, LEATHER() if style == 'A' else WIRE(), y, top * 1.02, .0044, .0017 if style == 'A' else .0014)
        if style == 'A': tails(me, LEATHER(), g0 - .003, top * 1.04, .046, .0020, .6)
        if style == 'A': lathe(me, mt, [(.0001, -L - .021), (r * .55, -L - .020), (r * .80, -L - .015), (r * 1.02, -L - .012), (r * 1.30, -L - .004), (r * 1.30, -L + .004), (r * 1.10, -L + .009), (r * 1.16, -L + .014), (r * 1.02, -L + .018)], 14); me.ellipsoid(rm, .0046, .0030, .0046, 8, 4, T(0, -L - .0215, 0))
        if style == 'B':
            fluted(me, mt, [(r * .45, -L - .026), (r * 1.05, -L - .020), (r * 1.42, -L - .006), (r * 1.30, -L + .004), (r * 1.10, -L + .010)], 8, .06, 0, 32, 8); lathe(me, BRASS(), [(.0001, -L - .034), (r * .30, -L - .032), (r * .38, -L - .028), (r * .30, -L - .024)], 10); ring(me, WIRE(), r * 1.18, .0017, -L + .009, seg=16); band(me, BRASS(), r * 1.08, -L + .015, .0030, .0022)
