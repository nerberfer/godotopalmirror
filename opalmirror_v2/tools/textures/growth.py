"""The Grotto's growth, drawn in code (assets/textures/growth): moss, creepers, hanging vines and the noise that places them.

    python3 tools/textures/growth.py [out folder]

moss.png      256 px = 4 m, like the stone: tufts in five greens
patches.png   256 px = 16 m, data: where moss sits (R wide patches, G their ragged edge, B where creepers grow);
              each channel evenly spread over 0..1, so a threshold of 0.4 covers 40%
creeper.png   512 px = 8 m: stems and leaves; alpha says how thick the growth has to be before that part shows
vines.png     four hanging strands side by side, 32 px each, 128 px long
All tile (vines.png doesn't need to). Shaders: shaders/world/overgrown.gdshader, hanging_vine.gdshader.
"""
import math, random, sys
import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures/growth"
GREENS = np.array([[24, 38, 14], [36, 56, 18], [54, 78, 24], [78, 106, 33], [108, 134, 46]])


def noise(n, cells, rng):
    """Smooth value noise, n x n, `cells` across, tiling."""
    g = rng.random((cells, cells))
    t = np.arange(n) * cells / n
    i = t.astype(int)
    f = t - i
    f = f * f * (3 - 2 * f)
    a, b = i % cells, (i + 1) % cells
    fy, fx = f[:, None], f[None, :]
    return (g[np.ix_(a, a)] * (1 - fy) + g[np.ix_(b, a)] * fy) * (1 - fx) + (g[np.ix_(a, b)] * (1 - fy) + g[np.ix_(b, b)] * fy) * fx


def fbm(n, cells, octaves, rng):
    return sum(noise(n, cells * 2 ** o, rng) * 0.55 ** o for o in range(octaves))


def even(a):
    """Spread the values evenly over 0..1."""
    r = np.empty(a.size)
    r[np.argsort(a, axis=None)] = np.linspace(0, 1, a.size)
    return r.reshape(a.shape)


def moss(rng):
    n = 256
    h = fbm(n, 6, 2, rng) * 0.7
    yy, xx = np.mgrid[0:n, 0:n]
    # tufts: small domes, lit from above, dark where they meet
    tuft = np.zeros((n, n))
    for _ in range(2600):
        cx, cy, r = rng.random() * n, rng.random() * n, 2.0 + rng.random() * 3.5
        x0, y0 = int(cx) - 6, int(cy) - 6
        ix, iy = np.arange(x0, x0 + 13), np.arange(y0, y0 + 13)
        dx, dy = (ix - cx)[None, :], (iy - cy)[:, None]
        d = np.sqrt(dx * dx + dy * dy) / r
        v = np.where(d < 1, 0.5 - 0.4 * d * d - 0.28 * dy / r, -1) + rng.random() * 0.12
        ref = tuft[np.ix_(iy % n, ix % n)]
        tuft[np.ix_(iy % n, ix % n)] = np.where(d < 1, v, ref)
    v = even(tuft + h * 0.75 + rng.random((n, n)) * 0.1)
    idx = np.digitize(v, [0.13, 0.42, 0.75, 0.94])
    return Image.fromarray(GREENS[idx].astype(np.uint8))


def patches(rng):
    a = np.stack([even(fbm(256, 5, 3, rng)), even(fbm(256, 32, 3, rng)), even(fbm(256, 4, 3, rng))], -1)
    return Image.fromarray((a * 255).astype(np.uint8))


LEAF = ["..11..", ".1221.", "122331", "123321", ".1221.", "..11.."]
LEAF_S = [".11.", "1231", "1221", ".11."]


def put_leaf(px, x, y, tone, alpha, small, flip):
    art = LEAF_S if small else LEAF
    n = len(art)
    for j, row in enumerate(art):
        for i, c in enumerate(row[::-1] if flip else row):
            if c == ".":
                continue
            col = GREENS[min(4, max(0, int(c) - 1 + tone))]
            px[(y + j - n // 2) % px.shape[0], (x + i - n // 2) % px.shape[1]] = (*col, alpha)


def creeper(r):
    n = 512
    px = np.zeros((n, n, 4), np.uint8)
    px[..., :3] = GREENS[1]
    bark = [(38, 28, 16), (62, 46, 26), (88, 66, 38)]
    leaves = []

    def stem(x, y, ang, length, width, first):
        waves = [(r.uniform(0.3, 1.0) * 20, r.randint(1, 2), r.random() * 6.3), (r.uniform(0.4, 1) * 6, r.randint(3, 6), r.random() * 6.3)]
        for t in range(length):
            if first:                                    # (up the whole tile, joining itself)
                cx = x + sum(a * math.sin(6.2832 * k * t / n + p) for a, k, p in waves)
                cy = -t
            else:
                ang += r.gauss(0, 0.06) + (-1.57 - ang) * 0.012
                x += math.cos(ang)
                y += math.sin(ang)
                cx, cy = x, y
            w = max(1, round(width * (1 if first else 1 - 0.7 * t / length)))
            for i in range(w):
                c = 1 if w == 1 else (2 if i == 0 and w > 2 else (0 if i == w - 1 else 1))
                px[int(cy) % n, int(cx + i - w / 2) % n] = (*bark[c], 90)
            if r.random() < (0.10 if first else 0.26):
                leaves.append((int(cx + r.gauss(0, 7)), int(cy + r.gauss(0, 5))))
            if first and r.random() < 0.022:
                stem(cx, cy, -1.57 + r.choice([-1, 1]) * r.uniform(0.7, 1.4), r.randint(40, 130), max(1, width - 1), False)

    for k in range(11):
        stem((k + r.uniform(0.1, 0.9)) * n / 11, 0, -1.57, n, r.choice([2, 2, 3, 4, 5]), True)
    # leaves gather where there are already leaves
    for x, y in list(leaves):
        if r.random() < 0.3:
            for _ in range(r.randint(3, 9)):
                leaves.append((int(x + r.gauss(0, 11)), int(y + r.gauss(0, 11))))
    r.shuffle(leaves)
    for x, y in leaves:
        put_leaf(px, x, y, r.choice([0, 1, 1, 1, 2]), r.randint(110, 255), r.random() < 0.4, r.random() < 0.5)
    return Image.fromarray(px)


def vines(r):
    w, h = 32, 128
    px = np.zeros((h, w * 4, 4), np.uint8)
    px[..., :3] = GREENS[1]
    for k in range(4):
        cell = np.zeros((h, w, 4), np.uint8)
        cell[..., :3] = GREENS[1]
        end = [124, 100, 118, 84][k]
        p = r.random() * 6
        for y in range(end):
            x = 16 + 3 * math.sin(y * 0.07 + p) + 1.2 * math.sin(y * 0.21 + p)
            cell[y, int(x)] = (*GREENS[0], 255)
            if y % 128 < end * 0.5:
                cell[y, int(x) + 1] = (*GREENS[1], 255)
        y = 2
        while y < end:
            x = 16 + 3 * math.sin(y * 0.07 + p) + 1.2 * math.sin(y * 0.21 + p)
            side = r.choice([-1, 1])
            thin = 1 - 0.55 * y / end
            lx = int(np.clip(x + side * r.uniform(2, 9) * thin, 4, w - 5))
            put_leaf(cell, lx, min(max(y, 3), h - 4), r.choice([0, 1, 1, 2]), 255, r.random() > thin, r.random() < 0.5)
            y += r.randint(1, 3)
        px[:, k * w:(k + 1) * w] = cell
    return Image.fromarray(px)


rng = np.random.default_rng(7)
moss(rng).save(f"{OUT}/moss.png")
patches(rng).save(f"{OUT}/patches.png")
creeper(random.Random(4)).save(f"{OUT}/creeper.png")
vines(random.Random(9)).save(f"{OUT}/vines.png")
