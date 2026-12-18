"""Hook inventory icons (assets/weapons/icons/hook_<type>.png, 20x20), after the 3D hooks on the launcher
(tools/models/hook_options.py): coloured and angled (Drayton, Dec 18 2026: style D of four; the claw narrower than
the first try), a rusty shaft with a cable eye, a brass fitting and bright steel edges, a black outline.
Placed pixel by pixel on the 20x20 grid (a pixelated render of the models came out messy), mirrored across the shaft.
  python3 tools/weapon_models/icons/make_hook_icons.py   (run from opalmirror_v2/)"""
from PIL import Image

SIZE = 20
STEEL = [(32, 35, 49), (68, 70, 86), (109, 114, 130), (150, 153, 164), (205, 208, 218)]
IRON = [(38, 24, 20), (78, 44, 30), (116, 62, 36), (150, 84, 44), (188, 116, 62)]
BRASS = [(70, 48, 20), (128, 96, 40), (176, 138, 62), (212, 176, 90), (240, 214, 140)]
RAMP = {"I": IRON, "B": BRASS, "S": STEEL}


def mirror(pts):
    """Across the shaft's own line (x + y = 20)."""
    return [(20 - y, 20 - x) for x, y in pts]


def row(y, x0, x1):
    return [(x, y) for x in range(x0, x1 + 1)]


def stem(g, top_y, band=(12, 13)):
    """The cable eye and a three-wide shaft up to row top_y; a brass band on the band rows."""
    for q in row(15, 2, 4) + row(16, 1, 4) + [(1, 17), (3, 17)] + row(18, 1, 3):
        g[q] = "I"
    for y in range(14, top_y - 1, -1):
        for q in row(y, 19 - y, 21 - y):
            g[q] = "B" if band and y in band else "I"


def put(g, pts, m, sym=True):
    for q in pts + (mirror(pts) if sym else []):
        g[q] = m


def claw():
    g = {}
    stem(g, 11)
    cres = [(x, y) for x in range(1, 19) for y in range(1, 19)
            if (x - 7.0) ** 2 + (y - 7.6) ** 2 <= 3.75 ** 2 and (x - 7.9) ** 2 + (y - 9.1) ** 2 > 3.25 ** 2 and x + y < 19]
    put(g, cres, "S")
    put(g, [(10, 7), (10, 8), (11, 7), (11, 8)], "S")       # each claw's root runs into the hub (Drayton: not detached)
    put(g, row(9, 10, 11) + row(10, 9, 11), "B", sym=False)
    return g


def harpoon():
    g = {}
    stem(g, 10)
    w = {16: 0, 15: 0, 14: 1, 13: 1, 12: 2, 11: 2, 10: 3, 9: 3, 8: 4, 7: 4, 6: 4, 5: 3, 4: 2}
    for x in range(1, 19):
        for y in range(1, 19):
            a, p = x - y, x + y - 20
            if a in w and abs(p) <= w[a]:
                g[(x, y)] = "S"
    put(g, row(9, 6, 11) + row(8, 9, 11), "S")
    return g


def snare():
    g = {}
    stem(g, 12, band=None)
    put(g, row(11, 8, 10) + row(10, 9, 11), "B", sym=False)
    put(g, [(8, 10), (8, 9), (7, 9), (8, 8), (9, 8), (9, 7), (10, 7), (10, 6), (11, 6), (11, 5), (12, 5), (12, 4), (13, 4),
            (13, 3), (14, 3)], "I")
    put(g, [(14, 2), (15, 2), (15, 1), (16, 1)], "S")
    put(g, [(11, 7), (12, 8), (13, 9)], "S", sym=False)
    return g


def grapnel():
    g = {}
    stem(g, 6)
    put(g, row(5, 14, 16) + row(4, 15, 17) + row(3, 15, 17), "B", sym=False)
    put(g, row(2, 9, 14) + row(3, 7, 14) + [(7, 4), (8, 4)], "I")
    put(g, [(7, 5), (8, 5), (7, 6)], "S")
    return g


SHAPES = {"claw": claw, "harpoon": harpoon, "snare": snare, "grapnel": grapnel}


def grid(kind):
    return SHAPES[kind]()


def icon(kind):
    g = grid(kind)
    out = Image.new("RGBA", (SIZE, SIZE))
    px = out.load()
    for (x, y), m in g.items():
        ramp = RAMP[m]
        up = (x, y - 1) not in g; left = (x - 1, y) not in g
        down = (x, y + 1) not in g; right = (x + 1, y) not in g
        c = ramp[3] if m == "S" else ramp[2]
        if up or left:
            c = ramp[4]
        elif down or right:
            c = ramp[1]
        px[x, y] = c + (255,)
    for x in range(SIZE):
        for y in range(SIZE):
            if (x, y) not in g and any((x + dx, y + dy) in g for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = (0, 0, 0, 255)
    return out


if __name__ == "__main__":
    for k in SHAPES:
        icon(k).save("assets/weapons/icons/hook_%s.png" % k)
