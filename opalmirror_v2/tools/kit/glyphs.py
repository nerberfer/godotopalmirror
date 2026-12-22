# The signs carved into Sandstone's monuments: small ones for lines of writing and big emblems, all drawn as flat
# outlines (shapely): what is cut into the stone. Signs fit -1..1 both ways; emblems about -1.6..1.6 by -1.5..1.5.
#   python3 glyphs.py <out.png>     draws them all, to look at before carving
import math
from shapely.geometry import LineString, Polygon, Point, box
from shapely.ops import unary_union
from shapely import affinity

W = 0.075                                   # half a line's width


def ln(pts, w=W, end='flat'):
    return LineString(pts).buffer(w, cap_style=end, join_style='mitre', mitre_limit=2.0, quad_segs=3)


def taper(pts, w0, w1):
    """A stroke that narrows from half-width w0 to w1 along its points."""
    left, right = [], []
    for i, (x, y) in enumerate(pts):
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1]) or 1.0
        nx, ny = -(b[1] - a[1]) / d, (b[0] - a[0]) / d
        w = w0 + (w1 - w0) * i / (len(pts) - 1)
        left.append((x + nx * w, y + ny * w)); right.append((x - nx * w, y - ny * w))
    return Polygon(left + right[::-1]).buffer(0)


def curve(p0, p1, p2, p3, n=10):
    return [tuple((1 - t) ** 3 * p0[i] + 3 * (1 - t) ** 2 * t * p1[i] + 3 * (1 - t) * t * t * p2[i] + t ** 3 * p3[i] for i in (0, 1))
            for t in (k / n for k in range(n + 1))]


def disc(x, y, r, n=20):
    return Polygon([(x + math.cos(math.tau * k / n) * r, y + math.sin(math.tau * k / n) * r) for k in range(n)])


def ring(x, y, r, w, n=24):
    return disc(x, y, r + w, n).difference(disc(x, y, r - w, n))


def oval(x, y, a, b, n=20):
    return affinity.scale(disc(x, y, 1.0, n), a, b, origin=(x, y))


def both(g):
    return unary_union([g, affinity.scale(g, -1, 1, origin=(0, 0))])


def turned(g, deg, x=0, y=0):
    return affinity.rotate(g, deg, origin=(x, y))


def put(sign, x, y, s, deg=0):
    return affinity.translate(affinity.rotate(affinity.scale(sign, s, s, origin=(0, 0)), deg, origin=(0, 0)), x, y)


def worn(g, rr, share, size=0.4):
    """Rubbed away in patches: about `share` of the area it covers is gone, in blots `size` across."""
    x0, y0, x1, y1 = g.bounds
    n = int(share * (x1 - x0) * (y1 - y0) / (size * size * 0.8))
    blots = []
    for _ in range(n):
        x, y, r = rr.uniform(x0, x1), rr.uniform(y0, y1), size * rr.uniform(0.3, 0.8)
        blots.append(Polygon([(x + math.cos(math.tau * k / 9) * r * rr.uniform(0.6, 1.3), y + math.sin(math.tau * k / 9) * r * rr.uniform(0.6, 1.3)) for k in range(9)]).buffer(0))
    return g.difference(unary_union(blots)) if blots else g


def outline(g, w):
    return g.difference(g.buffer(-w, join_style='mitre'))


# ---------------- the signs ----------------

def gem(x, y, a, b):
    """A cut opal: a long six-sided stone."""
    return Polygon([(x, y + b), (x + a, y + b * 0.42), (x + a, y - b * 0.42), (x, y - b), (x - a, y - b * 0.42), (x - a, y + b * 0.42)])


def cut_gem(x, y, a, b, w):
    """The same drawn in lines: its edge, its table, and the facets between."""
    table = gem(x, y, a * 0.45, b * 0.5)
    facets = [ln([p, q], w * 0.35) for p, q in zip(gem(x, y, a * 0.9, b * 0.9).exterior.coords, table.exterior.coords)]
    return unary_union([outline(gem(x, y, a, b), w), outline(table, w * 0.7)] + facets)


def s_opal():
    return cut_gem(0, 0, 0.62, 0.98, 0.09)


def s_sun():
    rays = [Polygon([(-0.1, 0.62), (0.1, 0.62), (0, 1.0)]) if k % 2 == 0 else box(-0.045, 0.62, 0.045, 0.86) for k in range(12)]
    return unary_union([disc(0, 0, 0.34), ring(0, 0, 0.5, 0.05)] + [turned(r, 30 * k) for k, r in enumerate(rays)])


def almond(a, b, n=9):
    up = [(-a + 2 * a * k / n, max(math.sin(math.pi * k / n), 0.0) ** 0.85 * b) for k in range(n + 1)]
    return Polygon(up + [(x, -y * 0.75) for x, y in up[-2:0:-1]])


def s_eye():
    lid = almond(0.86, 0.46).difference(almond(0.66, 0.31))
    brow = taper(curve((-0.95, 0.42), (-0.5, 0.86), (0.4, 0.88), (0.98, 0.5)), 0.05, 0.1)
    tail = taper(curve((0.12, -0.3), (0.2, -0.6), (0.5, -0.85), (0.86, -0.62), 9), 0.09, 0.03)
    tear = taper([(-0.3, -0.28), (-0.34, -0.6), (-0.42, -0.92)], 0.1, 0.03)
    return unary_union([lid, brow, tail, tear, disc(0, 0.02, 0.2, 12)])


def s_dunes():
    out = []
    for k, y in enumerate((0.55, 0.0, -0.55)):
        x0 = -1.0 if k % 2 == 0 else -0.8
        pts = []
        for j in range(3 if k % 2 == 0 else 2):                  # wind-blown crests: a long back and a short face
            x = x0 + j * 0.667
            pts += curve((x, y - 0.14), (x + 0.3, y - 0.12), (x + 0.42, y + 0.1), (x + 0.5, y + 0.2), 4)[(1 if j else 0):] + [(x + 0.667, y - 0.14)]
        out.append(ln(pts, 0.06))
    return unary_union(out)


def scarab(detail=1.0):
    body = oval(0, -0.18, 0.44, 0.6, 22).difference(box(-1, 0.16, 1, 1))
    wings = unary_union([box(-0.03, -1, 0.03, 0.1)])
    chest = oval(0, 0.12, 0.42, 0.3, 18).intersection(box(-1, 0.22, 1, 1))
    head = oval(0, 0.5, 0.2, 0.13, 12)
    horn = both(taper(curve((0.12, 0.55), (0.3, 0.7), (0.3, 0.88), (0.12, 0.98), 5), 0.06, 0.02))
    legs = both(unary_union([
        ln([(0.36, 0.3), (0.68, 0.46), (0.74, 0.84)], 0.05), ln([(0.42, -0.1), (0.8, -0.06), (0.98, -0.3)], 0.05),
        ln([(0.34, -0.5), (0.66, -0.62), (0.7, -0.98)], 0.05)]))
    return unary_union([body.difference(wings), chest, head, horn, legs])


def s_scarab():
    return scarab()


def spiral(r0, r1, turns, a0, n=30):
    return [(math.cos(a0 + math.tau * turns * k / n) * (r0 + (r1 - r0) * k / n), math.sin(a0 + math.tau * turns * k / n) * (r0 + (r1 - r0) * k / n)) for k in range(n + 1)]


def s_worm():
    """A burrower rearing out of the sand."""
    path = curve((-0.75, -0.62), (-0.7, 0.75), (0.1, 0.95), (0.2, 0.1), 14)
    body = taper(path, 0.3, 0.14)
    gaps = []
    for k in range(2, 13, 2):
        (x, y), (x2, y2) = path[k], path[k + 1]
        d = math.hypot(x2 - x, y2 - y); nx, ny = -(y2 - y) / d, (x2 - x) / d
        gaps.append(ln([(x + nx * 0.34, y + ny * 0.34), (x - nx * 0.34, y - ny * 0.34)], 0.035))
    jaw = [taper(curve((0.2 + sd * 0.08, 0.06), (0.2 + sd * 0.42, 0.0), (0.2 + sd * 0.42, -0.36), (0.2 + sd * 0.1, -0.44), 7), 0.1, 0.02) for sd in (-1, 1)]
    sand = ln([(-1.0, -0.78), (-0.6, -0.68), (-0.2, -0.8), (0.2, -0.68), (0.6, -0.8), (0.98, -0.7)], 0.055)
    return unary_union([body.difference(unary_union(gaps)), sand] + jaw)


def s_mirror():
    crack = ln([(-0.3, 0.62), (-0.04, 0.42), (0.02, 0.2), (0.24, 0.06)], 0.035)
    rim = oval(0, 0.36, 0.52, 0.64, 22).difference(oval(0, 0.36, 0.41, 0.53, 22))
    return unary_union([crack, rim, box(-0.07, -1.0, 0.07, -0.34), box(-0.3, -0.52, 0.3, -0.42), box(-0.17, -1.0, 0.17, -0.88)])


def s_gate():
    def arch(a, h):
        return Polygon([(-a, -0.95)] + [(-a * math.cos(math.pi * k / 10), h + a * math.sin(math.pi * k / 10)) for k in range(11)] + [(a, -0.95)])
    return unary_union([arch(0.72, 0.2).difference(arch(0.56, 0.2)), arch(0.36, 0.0), box(-0.95, -0.95, -0.6, -0.8), box(0.6, -0.95, 0.95, -0.8)])


def s_blade():
    edge = curve((-0.12, 0.05), (-0.62, 0.35), (-0.4, 0.98), (0.42, 0.92), 9)
    back = curve((0.42, 0.92), (0.0, 0.7), (0.02, 0.4), (0.12, 0.05), 9)
    return unary_union([Polygon(edge + back[1:]), box(-0.24, -0.1, 0.24, 0.0), box(-0.07, -0.85, 0.07, -0.16), disc(0, -0.88, 0.13, 10)])


def s_moon():
    return unary_union([disc(0, 0.0, 0.72, 26).difference(disc(0.0, 0.3, 0.62, 24)), disc(0, 0.42, 0.2, 12)])


def s_jar():
    body = Polygon(curve((-0.2, 0.42), (-0.85, 0.2), (-0.55, -0.7), (-0.2, -0.9), 9) + [(x, y) for x, y in curve((0.2, -0.9), (0.55, -0.7), (0.85, 0.2), (0.2, 0.42), 9)])
    return unary_union([body.difference(box(-1, 0.02, 1, 0.1)).difference(box(-1, -0.22, 1, -0.16)), box(-0.32, 0.54, 0.32, 0.68),
                        both(ln(curve((0.2, 0.74), (0.24, 0.9), (0.1, 0.95), (0.0, 1.0), 4), 0.045))])


def s_sentry():
    """A Sand Sentry: stacked stones, a slit of an eye, sand at its foot."""
    return unary_union([Polygon([(-0.34, 0.95), (0.3, 0.98), (0.42, 0.55), (-0.4, 0.5)]).difference(box(-0.2, 0.68, 0.24, 0.77)),
                        Polygon([(-0.5, 0.4), (0.52, 0.45), (0.46, -0.05), (-0.42, -0.02)]), Polygon([(-0.36, -0.12), (0.4, -0.15), (0.6, -0.6), (-0.58, -0.6)]),
                        ln([(-0.95, -0.82), (-0.45, -0.7), (0.0, -0.84), (0.45, -0.7), (0.95, -0.82)], 0.05)])


SIGNS = {'opal': s_opal, 'sun': s_sun, 'eye': s_eye, 'dunes': s_dunes, 'scarab': s_scarab, 'worm': s_worm, 'mirror': s_mirror,
         'gate': s_gate, 'blade': s_blade, 'moon': s_moon, 'jar': s_jar, 'sentry': s_sentry}


# ---------------- the emblems: about -1.6..1.6 across and -1.5..1.5 up ----------------

def e_queen():
    """The winged scarab, holding up an opal."""
    wing = []
    for tier, (r0, r1, n, a0, a1) in enumerate(((0.5, 0.86, 5, -8, 40), (0.92, 1.28, 7, -14, 40), (1.34, 1.72, 9, -20, 38))):
        for k in range(n):
            a = math.radians(a0 + (a1 - a0) * (k + 0.5) / n)
            h = math.radians((a1 - a0) / n) * 0.38
            tip = r1 + (0.06 if tier == 2 else 0.0)
            pts = [(math.cos(a - h) * r0, math.sin(a - h) * r0), (math.cos(a - h) * r1, math.sin(a - h) * r1), (math.cos(a) * tip, math.sin(a) * tip),
                   (math.cos(a + h) * r1, math.sin(a + h) * r1), (math.cos(a + h) * r0, math.sin(a + h) * r0)]
            wing.append(affinity.translate(Polygon(pts), 0.0, -0.32))
    lead = affinity.translate(taper([(math.cos(math.radians(a)) * r, math.sin(math.radians(a)) * r) for a, r in ((52, 0.42), (50, 0.8), (47, 1.2), (45, 1.6), (39, 1.86))], 0.05, 0.08), 0, -0.32)
    bug = affinity.translate(affinity.scale(scarab(), 0.72, 0.8, origin=(0, 0)), 0, -0.42)
    wings = both(unary_union(wing + [lead])).difference(bug.buffer(0.07, quad_segs=2)).difference(oval(0, -0.4, 0.42, 0.62, 16))
    return unary_union([wings, bug, cut_gem(0, 0.92, 0.46, 0.66, 0.08).difference(bug.buffer(0.05))])


def e_eye():
    """The Sentry's eye with the sun behind it."""
    iris = disc(0, 0.06, 0.16, 12)
    lid = almond(1.18, 0.66, 13).difference(almond(1.0, 0.5, 13))
    ball = ring(0, 0.06, 0.4, 0.05, 20)
    rays = []
    for k in range(13):
        a = math.radians(12 + 156 * k / 12)
        r0 = 1.0 + 0.2 * abs(math.cos(a)); L = 0.52 if k % 2 == 0 else 0.3
        ray = Polygon([(r0, -0.075), (r0 + L, 0), (r0, 0.075)]) if k % 2 == 0 else box(r0, -0.04, r0 + L, 0.04)
        rays.append(turned(ray, math.degrees(a)))
    tail = taper(curve((0.22, -0.5), (0.3, -0.95), (0.75, -1.3), (1.2, -0.95), 12), 0.11, 0.03)
    curl = taper(curve((1.2, -0.95), (1.32, -0.8), (1.12, -0.66), (1.02, -0.8), 6), 0.035, 0.03)
    tear = taper([(-0.35, -0.52), (-0.4, -0.95), (-0.52, -1.45)], 0.14, 0.03)
    return unary_union([lid, ball, iris] + rays + [tail, curl, tear])


def e_mirror():
    """The Opal Mirror, cracked, on its stand."""
    glass = oval(0, 0.42, 0.52, 0.76, 24)
    cracks = unary_union([ln(p, 0.03) for p in ([(0.08, 0.5), (0.3, 0.72), (0.34, 1.0), (0.5, 1.2)], [(0.08, 0.5), (-0.2, 0.66), (-0.3, 0.98), (-0.6, 1.1)],
                                                 [(0.08, 0.5), (0.02, 0.16), (0.2, -0.1), (0.16, -0.4)], [(0.08, 0.5), (0.36, 0.42), (0.7, 0.36)], [(0.02, 0.16), (-0.3, 0.06), (-0.6, 0.1)])])
    rim = oval(0, 0.42, 0.74, 0.98, 28).difference(oval(0, 0.42, 0.61, 0.85, 28))
    beads = [disc(math.cos(a) * 0.9, 0.42 + math.sin(a) * 1.14, 0.06, 8) for a in (math.tau * k / 18 for k in range(18)) if math.sin(a) > -0.8]
    foot = unary_union([Polygon([(-0.12, -0.62), (0.12, -0.62), (0.2, -1.05), (-0.2, -1.05)]), box(-0.55, -1.22, 0.55, -1.12), box(-0.8, -1.42, 0.8, -1.29)])
    arms = both(taper(curve((0.22, -0.9), (0.9, -0.95), (1.25, -0.4), (1.1, 0.2), 12), 0.07, 0.05))
    hand = both(unary_union([taper([(1.1, 0.2), (1.1 + dx, 0.2 + dy)], 0.05, 0.02) for dx, dy in ((-0.1, 0.34), (0.08, 0.38), (0.24, 0.3))]))
    return unary_union([cracks.intersection(glass), rim] + beads + [foot, arms.difference(foot.buffer(0.05)), hand])


def e_worm():
    """The burrower, coiled round the opal, its mouth open over the sand."""
    path = spiral(0.5, 1.22, 1.45, math.radians(-70), 40)
    body = taper(path, 0.07, 0.24)
    gaps = []
    for k in range(3, 39, 2):
        (x, y), (x2, y2) = path[k], path[k + 1]
        d = math.hypot(x2 - x, y2 - y); nx, ny = -(y2 - y) / d, (x2 - x) / d
        w = 0.09 + 0.17 * k / 40                                 # (no wider than the body is here: the next coil is close)
        gaps.append(ln([(x + nx * w, y + ny * w), (x + (x2 - x) * 0.45, y + (y2 - y) * 0.45), (x - nx * w, y - ny * w)], 0.028))
    body = body.difference(unary_union(gaps))
    (x, y), (x0, y0) = path[-1], path[-2]
    a = math.atan2(y - y0, x - x0)
    jaw = []
    for sd in (-1, 1):
        hook = curve((0, 0.1 * sd), (0.16, 0.42 * sd), (0.5, 0.5 * sd), (0.66, 0.16 * sd), 8)
        jaw.append(taper(hook, 0.12, 0.02))
        jaw += [Polygon([(u, v * sd), (u + 0.12, v * sd), (u + 0.08, (v - 0.14) * sd)]) for u, v in ((0.2, 0.24), (0.36, 0.28))]
    jaw = affinity.translate(turned(unary_union(jaw), math.degrees(a)), x + math.cos(a) * 0.07, y + math.sin(a) * 0.07)
    stone = cut_gem(0.02, 0.02, 0.24, 0.36, 0.055)
    sand = [ln(p, 0.05) for p in ([(-1.6 + 0.4 * k, -1.42 + (0.07 if k % 2 else -0.07)) for k in range(9)],)]
    return unary_union([body, jaw, stone] + sand)


EMBLEMS = [e_queen, e_eye, e_mirror, e_worm]


if __name__ == '__main__':
    import sys
    from PIL import Image, ImageDraw
    S = 150
    im = Image.new('RGB', (S * 12, S * 2 + 560), (205, 150, 96)); d = ImageDraw.Draw(im)
    def draw(sign, cx, cy, s):
        for p in sorted(getattr(sign, 'geoms', [sign]), key=lambda p: -Polygon(p.exterior).area):
            d.polygon([(cx + x * s, cy - y * s) for x, y in p.exterior.coords], fill=(92, 58, 38))
            for h in p.interiors:
                d.polygon([(cx + x * s, cy - y * s) for x, y in h.coords], fill=(205, 150, 96))
    for k, fn in enumerate(SIGNS.values()):
        draw(fn(), S * 2 * (k % 6) + S, S * (k // 6) + S // 2, 62)
    for k, fn in enumerate(EMBLEMS):
        draw(fn(), 225 + 450 * k, S * 2 + 280, 125)
    im.save(sys.argv[1])
