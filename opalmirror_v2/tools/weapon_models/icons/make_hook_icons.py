"""Hook inventory icons (assets/weapons/icons/hook_<type>.png, 20x20), after the 3D hooks on the launcher
(tools/models/hook_options.py): coloured and angled like the head icons (Drayton, Dec 18 2026: style D of four).
Each icon is a few signed-distance shapes (capsules, arcs, polygons) sampled 4x4 per pixel, shaded by the surface
normal with light from the top left, and given a black outline. Drayton, Dec 18 2026: the first, hand-placed
version looked sloppy in game (thin one-pixel lines, a long striped shaft, small heads), so the heads are bigger
and bolder, the shaft shorter and two pixels wide.
  python3 tools/weapon_models/icons/make_hook_icons.py   (run from opalmirror_v2/)
  python3 tools/weapon_models/icons/make_hook_icons.py --sheet out.png other_icon.png ...   (preview sheet)"""
import math, sys
import numpy as np
from PIL import Image

SIZE = 20
STEEL = [(32, 35, 49), (68, 70, 86), (109, 114, 130), (150, 153, 164), (205, 208, 218)]
IRON = [(38, 24, 20), (78, 44, 30), (116, 62, 36), (150, 84, 44), (188, 116, 62)]
BRASS = [(70, 48, 20), (128, 96, 40), (176, 138, 62), (212, 176, 90), (240, 214, 140)]
RAMP = {"S": STEEL, "I": IRON, "B": BRASS}
F = np.array([1.0, -1.0]) / math.sqrt(2)      # along the shaft, toward the head (up-right)
S1 = np.array([-1.0, -1.0]) / math.sqrt(2)    # one side of the shaft (up-left)
S2 = -S1
LIGHT = np.array([-0.55, -0.83])


def v(*a):
    return np.array(a, float)


def capsule(a, b, r0, r1=None):
    r1 = r0 if r1 is None else r1
    def f(p):
        pa, ba = p - a, b - a
        h = np.clip((pa @ ba) / (ba @ ba), 0, 1)
        return np.linalg.norm(pa - np.outer(h, ba), axis=1) - (r0 + (r1 - r0) * h)
    return f


def circle(c, r):
    return lambda p: np.linalg.norm(p - c, axis=1) - r


def ring(c, r, w):
    return lambda p: np.abs(np.linalg.norm(p - c, axis=1) - r) - w


def arc(c, r, a0, a1, w0, w1):
    """An arc from angle a0 to a1 (radians, screen y down), half-width tapering w0 -> w1, round ends."""
    n = 40
    pts = [c + r * v(math.cos(a0 + (a1 - a0) * k / n), math.sin(a0 + (a1 - a0) * k / n)) for k in range(n + 1)]
    segs = [capsule(pts[k], pts[k + 1], w0 + (w1 - w0) * k / n, w0 + (w1 - w0) * (k + 1) / n) for k in range(n)]
    return lambda p: np.min([s(p) for s in segs], axis=0)


def poly(pts):
    pts = [np.asarray(q, float) for q in pts]
    def f(p):
        d = np.full(len(p), 1e9); sgn = np.ones(len(p))
        for i in range(len(pts)):
            a, b = pts[i], pts[i - 1]
            e, w = b - a, p - a
            h = np.clip((w @ e) / max(e @ e, 1e-9), 0, 1)
            d = np.minimum(d, np.linalg.norm(w - np.outer(h, e), axis=1))
            c1 = (p[:, 1] >= a[1]); c2 = (p[:, 1] < b[1]); c3 = e[0] * w[:, 1] > e[1] * w[:, 0]
            flip = (c1 & c2 & c3) | (~c1 & ~c2 & ~c3)
            sgn[flip] *= -1
        return sgn * d
    return f


def leaf(base, tip, wmax, at=0.4, n=16):
    """A pointed leaf from base to tip, widest (half-width wmax) at `at` of its length."""
    d = tip - base; L = np.linalg.norm(d); f = d / L; s = v(-f[1], f[0])
    side = []
    for k in range(n + 1):
        t = k / n
        w = wmax * (math.sin(math.pi / 2 * t / at) if t < at else math.cos(math.pi / 2 * (t - at) / (1 - at)) ** 0.8)
        side.append((t, max(w, 0.0)))
    a = [base + f * L * t + s * w for t, w in side]
    b = [base + f * L * t - s * w for t, w in reversed(side)]
    return poly(a + b)


def stem(head, collar=None):
    """Cable eye and shaft up to `head`; a brass collar `collar` px below the head."""
    parts = [("I", ring(v(3.5, 16.5), 1.55, 0.55)), ("I", capsule(v(4.7, 15.3), head, 0.95))]
    if collar is not None:
        c = head - F * collar
        parts.append(("B", capsule(c - S1 * 1.2, c + S1 * 1.2, 0.85)))
    return parts


def mirror(p_fn, about):
    """Mirror across the shaft's line through `about`."""
    def f(p):
        q = p - about
        q = q - 2 * np.outer(q @ S1, S1)
        return p_fn(q + about)
    return f


def claw():
    hub = v(10.4, 9.6)
    parts = stem(hub, collar=1.9)
    R = 3.4
    c = hub + S1 * R + F * 0.6
    a_hub = math.atan2(*(hub - c)[::-1])
    tine = arc(c, R, a_hub, a_hub - math.radians(215), 1.35, 0.45)
    parts += [("S", tine), ("S", mirror(tine, hub)), ("S", circle(hub, 1.8)), ("B", circle(hub, 0.8))]
    return parts


def harpoon():
    """The Whaler: a leaf blade whose back corners hook back as barbs."""
    base = v(8.0, 12.0)
    parts = stem(base + F * 0.5, collar=1.4)
    side = [(11.3, 0.0), (9.0, 1.7), (6.6, 2.7), (4.2, 3.1), (2.2, 3.0), (0.2, 3.5), (1.5, 1.4), (0.2, 0.9)]
    pts = [base + F * t + S1 * w for t, w in side] + [base + F * t - S1 * w for t, w in reversed(side[1:])]
    parts.append(("S", poly(pts)))
    return parts


def snare():
    crotch = v(8.6, 11.4)
    parts = stem(crotch, collar=None)
    for s in (S1, S2):
        a = crotch + s * 2.3
        t = a + F * 7.6
        parts.append(("S", capsule(a, t - F * 0.5, 0.95)))
        parts.append(("S", poly([t - F * 1.8 + s * 1.0, t - F * 1.8 - s * 1.7, t + F * 1.4])))
    parts.append(("B", capsule(crotch + S1 * 2.4, crotch - S1 * 2.4, 1.05)))
    return parts


def grapnel():
    """The Anchor: four tines like the 3D hook: a deep U of two arms from the crown, curving back toward the rope
    with a fluke on each, and a smaller hook branching off the outside of each arm, curling back the same way (Drayton, Dec 18
    2026: the first tries read as a pickaxe; no crossbar stock by the eye; the extra hooks set apart, one coming
    from each main arm)."""
    crown = v(13.0, 7.0)
    parts = stem(crown - F * 0.6, collar=None)
    R = 4.2
    c = crown - F * R
    a_f = math.atan2(F[1], F[0])
    sweep = math.radians(100)
    branch = []
    for sgn in (1, -1):
        a_end = a_f + sgn * sweep
        parts.append(("S", arc(c, R, a_f, a_end, 1.0, 0.75)))
        e = c + R * v(math.cos(a_end), math.sin(a_end))
        tang = v(-math.sin(a_end), math.cos(a_end)) * sgn       # along the arm, onward
        out = (e - c) / R
        parts.append(("S", poly([e - tang * 0.6 + out * 1.9, e - tang * 0.6 - out * 0.9, e + tang * 1.7 + out * 0.9])))
        if sgn == -1:
            continue
        # the branch: from a little before halfway along the arm, out and tipped TILT down toward the rope, then curling
        # back toward the rope like the main arm (Drayton: a touch higher and angled down a touch more)
        ab = a_f + sgn * sweep * 0.42
        b = c + R * v(math.cos(ab), math.sin(ab))
        d = (b - c) / R
        b = b + v(0, -0.8)                                       # set a little higher on the arm
        d = d * math.cos(math.radians(15)) - F * math.sin(math.radians(15))
        tip = b + d * 1.8
        branch.append(("S", capsule(b, tip, 0.75, 0.68)))
        n = v(-d[1], d[0])
        if n @ F > 0:
            n = -n
        r = 1.4
        cc = tip + n * r
        a0 = math.atan2(*(tip - cc)[::-1])
        turn = 1 if v(-math.sin(a0), math.cos(a0)) @ d > 0 else -1
        branch.append(("S", arc(cc, r, a0, a0 + turn * math.radians(160), 0.68, 0.35)))
    # the upper-left small hook is the right one mirrored across the shaft (Drayton, Dec 18 2026: match the right one)
    parts += branch + [(pal, mirror(fn, crown)) for pal, fn in branch]
    parts.append(("S", circle(crown, 1.25)))
    return parts


SHAPES = {"claw": claw, "harpoon": harpoon, "snare": snare, "grapnel": grapnel}

# Hand touch-ups after shading, (x, y) -> (palette, index). The grapnel's small hooks are one pixel thick, so their
# sampled normals come out uneven (dark and bright pixels mixed along them); Drayton (Dec 18 2026): make the shading
# consistent. Lit where they leave the arm, mid along them, dark only at the tip.
TOUCH = {"grapnel": {(15, 8): ("S", 4), (15, 9): ("S", 3), (16, 9): ("S", 3), (16, 10): ("S", 3), (16, 11): ("S", 1),
                     # the upper-left hook is the right one mirrored across the shaft, pixel for pixel: same shading
                     (11, 4): ("S", 4), (10, 4): ("S", 3), (10, 3): ("S", 3), (9, 3): ("S", 3), (8, 3): ("S", 1)}}


def icon(kind):
    parts = SHAPES[kind]()
    ss = 4
    g = (np.arange(SIZE * ss) + 0.5) / ss
    X, Y = np.meshgrid(g, g)
    P = np.stack([X.ravel(), Y.ravel()], 1)
    D = np.stack([f(P) for _, f in parts], 0)       # parts later in the list sit on top
    inside = D < 0
    top = np.full(len(P), -1)
    for i in range(len(parts)):
        top[inside[i]] = i
    cov = (top >= 0).reshape(SIZE, ss, SIZE, ss).mean((1, 3))
    C = (np.arange(SIZE) + 0.5)
    PX, PY = np.meshgrid(C, C)
    Pc = np.stack([PX.ravel(), PY.ravel()], 1)
    dmin = lambda q: np.min(np.stack([f(q) for _, f in parts], 0), 0)
    d0 = dmin(Pc)
    e = 0.35
    gx = dmin(Pc + [e, 0]) - dmin(Pc - [e, 0]); gy = dmin(Pc + [0, e]) - dmin(Pc - [0, e])
    n = np.stack([gx, gy], 1); n /= np.linalg.norm(n, axis=1, keepdims=True) + 1e-9
    Dc = np.stack([f(Pc) for _, f in parts], 0)
    owner = np.full(len(Pc), -1)
    for i in range(len(parts)):
        owner[Dc[i] < 0.0] = i
    sub = top.reshape(SIZE, ss, SIZE, ss).transpose(0, 2, 1, 3).reshape(SIZE * SIZE, -1)
    out = Image.new("RGBA", (SIZE, SIZE))
    px = out.load()
    filled = cov.ravel() >= 0.5
    for k in range(SIZE * SIZE):
        if not filled[k]:
            continue
        o = owner[k]
        if o < 0:
            vals = sub[k][sub[k] >= 0]; o = np.bincount(vals).argmax()
        ramp = RAMP[parts[o][0]]
        sh = float(n[k] @ LIGHT)
        if d0[k] < -1.3:
            idx = 3 if parts[o][0] == "S" else 2
        elif sh > 0.35:
            idx = 4
        elif sh < -0.35:
            idx = 1
        else:
            idx = 3 if parts[o][0] == "S" else 2
        px[k % SIZE, k // SIZE] = ramp[idx] + (255,)
    for (x, y), (pal, idx) in TOUCH.get(kind, {}).items():
        px[x, y] = RAMP[pal][idx] + (255,)
    body = {(x, y) for x in range(SIZE) for y in range(SIZE) if px[x, y][3] > 0}
    for x in range(SIZE):
        for y in range(SIZE):
            if (x, y) not in body and any((x + dx, y + dy) in body
                                        for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = (0, 0, 0, 255)
    return out


if __name__ == "__main__":
    if len(sys.argv) > 2 and sys.argv[1] == "--sheet":
        ims = [icon(k) for k in SHAPES] + [Image.open(o).convert("RGBA") for o in sys.argv[3:]]
        sheet = Image.new("RGBA", (len(ims) * 220, 280), (24, 22, 30, 255))
        for i, im in enumerate(ims):
            sheet.alpha_composite(im.resize((200, 200), Image.NEAREST), (i * 220 + 10, 10))
            sheet.alpha_composite(im, (i * 220 + 90, 240))
        sheet.save(sys.argv[2])
    else:
        for k in SHAPES:
            icon(k).save("assets/weapons/icons/hook_%s.png" % k)
