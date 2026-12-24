"""Stone and rags for the ruins' upper halves (RuinHeights), drawn in code (assets/textures/ruin).

    python3 tools/textures/heights.py [out folder]

wall_Slab.png, wall_Slab_n.png   256 px = 4 m, tiling: plain weathered stone without joints (the joints are real, in the mesh)
wall_Ashlar.png, wall_Ashlar_n.png  256 px = 4 m, tiling: big squared blocks in courses, for the walls below
rags.png                         256 px: four ragged strips side by side, hanging from the top edge
floor_Cobble.png, floor_Cobble_n.png  256 px = 4 m, tiling: worn cobbles, for the Grotto's floors
"""
import sys
import numpy as np
from PIL import Image
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from geode import noise

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures/ruin"


def slab(rng, n=256):
    big, mid, fine = noise(n, 4, rng), noise(n, 16, rng), noise(n, 64, rng)
    grain = rng.random((n, n))
    bed = noise(n, 8, rng)                                   # faint bedding, bent a little
    yy = np.arange(n)[:, None] + (bed - 0.5) * 22
    lines = 0.5 + 0.5 * np.sin(yy * 2 * np.pi / n * 24)
    pits = np.clip((noise(n, 85, rng) - 0.8) * 6, 0, 1)
    crack = np.zeros((n, n))                                 # a few hairline cracks, wandering
    for _ in range(6):
        p, turn = rng.random(2) * n, rng.random() * 6.3
        for _ in range(rng.integers(30, 80)):
            crack[int(p[1]) % n, int(p[0]) % n] = 1
            turn += rng.normal(0, 0.35)
            p = p + [np.cos(turn), np.sin(turn)]
    h = 0.26 * big + 0.24 * mid + 0.26 * fine + 0.06 * lines + 0.2 * grain - 0.35 * pits - 0.5 * crack
    v = 0.5 + (h - h.mean()) * 0.62
    v = np.round(np.clip(v, 0, 1) * 14) / 14
    warm = np.array([1.0, 0.93, 0.82])
    stain = np.clip((noise(n, 5, rng) - 0.55) * 3, 0, 1)[..., None] * 0.25
    rgb = v[..., None] * warm * (1 - stain * np.array([0.7, 0.85, 1.0])) * 235 * 0.86
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(f"{OUT}/wall_Slab.png")
    bump(h, "wall_Slab_n")


def ashlar(rng, n=256):
    """Courses of big worn blocks, each its own shade, deep dark joints between them."""
    stone = 0.3 * noise(n, 6, rng) + 0.35 * noise(n, 24, rng) + 0.2 * noise(n, 85, rng) + 0.15 * rng.random((n, n))
    rows = np.cumsum([0, 44, 52, 40, 46, 38, 36])
    wob = (noise(n, 12, rng) - 0.5) * 3.2
    yy, xx = np.mgrid[0:n, 0:n].astype(float)
    yy, xx = (yy + wob) % n, (xx + np.roll(wob, 60, 0)) % n
    edge = np.full((n, n), 99.0)
    tone = np.zeros((n, n))
    tilt = np.zeros((n, n))
    for a, b in zip(rows, rows[1:]):
        w = rng.uniform(52, 104, 3)
        w = np.cumsum(w / w.sum() * n)
        off = rng.uniform(0, n)
        xs = (xx - off) % n
        for lo, hi in zip([0, *w[:-1]], w):
            m = (yy >= a) & (yy < b) & (xs >= lo) & (xs < hi)
            d = np.minimum(np.minimum(yy - a, b - yy), np.minimum(xs - lo, hi - xs))
            edge[m] = d[m]
            tone[m] = rng.uniform(-0.1, 0.1)
            tilt[m] = ((xs - lo) / (hi - lo) * rng.uniform(-1, 1) + (yy - a) / (b - a) * rng.uniform(-1, 1))[m]
    worn = edge + (noise(n, 28, rng) - 0.5) * 3.5
    face = np.clip(worn / 4.0, 0, 1) ** 0.6
    h = face * 1.0 + stone * 0.75 + tilt * 0.25
    v = 0.47 + (stone - stone.mean()) * 0.75 + tone
    v *= 0.5 + 0.5 * np.clip((worn - 0.4) / 2.2, 0, 1)
    v = np.where((worn > 2.0) & (worn < 3.6) & (yy % n > 0), v * 1.1, v)
    v = np.round(np.clip(v, 0, 1) * 16) / 16
    stain = np.clip((noise(n, 5, rng) - 0.5) * 3, 0, 1)[..., None] * 0.22
    rgb = v[..., None] * np.array([1.0, 0.93, 0.82]) * (1 - stain * np.array([0.7, 0.85, 1.0])) * 215
    Image.fromarray(np.clip(rgb, 0, 255).astype(np.uint8)).save(f"{OUT}/wall_Ashlar.png")
    bump(h * 0.8, "wall_Ashlar_n")


def bump(h, name):
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * 2.2
    gy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * 2.2
    nrm = np.dstack([-gx, gy, np.ones_like(h)])
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    Image.fromarray(((nrm * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/{name}.png")


def rags(rng, n=256):
    im = np.zeros((n, n, 4))
    w = n // 4
    for k in range(4):
        for _ in range(15):
            x = rng.uniform(6, w - 6)
            length = rng.uniform(0.25, 1.0) * n * (1 - 0.5 * abs(x / w - 0.5))
            wide = rng.uniform(1.5, 6.5)
            tone = rng.uniform(0.45, 1.0)
            drift = rng.uniform(-0.03, 0.03)
            for y in range(int(length)):
                t = y / length
                half = wide * (1 - t) ** 0.6 * 0.5 + 0.4
                if rng.random() < 0.02:
                    wide *= 0.8
                cx = x + drift * y + np.sin(y * 0.09 + x) * 0.8
                a, b = int(max(cx - half, 1)), int(min(cx + half + 1, w - 1))
                c = np.array([66, 50, 36]) * tone * (0.75 + 0.35 * rng.random()) * (1.1 - 0.4 * t)
                im[y, k * w + a:k * w + b, :3] = c
                im[y, k * w + a:k * w + b, 3] = 255
        im[:5, k * w + 5:k * w + w - 5, :3] = np.array([50, 38, 28])
        im[:5, k * w + 5:k * w + w - 5, 3] = 255
    bare = im[..., 3] == 0
    im[bare, :3] = [46, 35, 25]
    Image.fromarray(im.astype(np.uint8)).save(f"{OUT}/rags.png")


def cobble(rng, n=256, count=150):
    p = []
    while len(p) < count:                                    # stones' middles, kept apart (and a few squeezed in)
        q = rng.random(2) * n
        if all(np.hypot((q[0] - a + n / 2) % n - n / 2, (q[1] - b + n / 2) % n - n / 2) > 15 for a, b in p) or rng.random() < 0.004:
            p.append(tuple(q))
    yy, xx = np.mgrid[0:n, 0:n]
    near, second = np.full((n, n), 1e9), np.full((n, n), 1e9)
    which = np.zeros((n, n), int)
    for k, (px, py) in enumerate(p):
        d = np.hypot((xx - px + n / 2) % n - n / 2, (yy - py + n / 2) % n - n / 2)
        closer = d < near
        second = np.where(closer, near, np.minimum(second, d))
        near = np.where(closer, d, near)
        which = np.where(closer, k, which)
    edge = np.clip((second - near) / 9, 0, 1)
    h = np.sqrt(edge) + 0.12 * noise(n, 30, rng)
    gy, gx = np.gradient(h * 5)
    nm = np.dstack([-gx, gy, np.ones((n, n))])
    nm /= np.linalg.norm(nm, axis=2, keepdims=True)
    tone = rng.random(count)[which]
    g = (0.32 + 0.2 * tone + 0.12 * noise(n, 40, rng)) * np.where(edge < 0.16, 0.25, 1)
    Image.fromarray(np.clip(np.dstack([g * 150, g * 165, g * 150]), 0, 255).astype(np.uint8)).save(f"{OUT}/floor_Cobble.png")
    Image.fromarray(((nm * 0.5 + 0.5) * 255).astype(np.uint8)).save(f"{OUT}/floor_Cobble_n.png")


if __name__ == "__main__":
    cobble(np.random.default_rng(3))
    slab(np.random.default_rng(3))
    ashlar(np.random.default_rng(5))
    rags(np.random.default_rng(8))
