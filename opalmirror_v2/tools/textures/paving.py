"""The ruins' ground, seen from above (shaders/world/ruin_ground.gdshader), drawn in code: 1024 px = 16 m, tiling (assets/textures/ruin).

    python3 tools/textures/paving.py [out folder]

ground_Paving.png  small worn stones in wandering rows, some split, sunk or gone
ground_Slabs.png   big flags, cracked across, their corners broken off
ground_Cobble.png  rounded river stones, for the Grotto

Not colour but data: R height (0 the bottom of a joint, 1 the floor's own level), G a number for each stone, B wear and grain.
"""
import sys
import numpy as np
from PIL import Image
sys.path.insert(0, __file__.rsplit("/", 1)[0])
from geode import noise

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures/ruin"
N = 1024


def smooth(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def cuts(rng, lo, hi, n=N):
    """Where rows or stones end round a tile n long, each lo..hi."""
    at = [0.0]
    while at[-1] < n:
        at.append(at[-1] + rng.uniform(lo, hi))
    at = np.array(at)
    return at / at[-1] * n


def laid(rng, rows, long, wander, joint, bevel, split, gone, tilt):
    """Stones laid in rows. rows, long: their size range (px)."""
    yy, xx = np.mgrid[0:N, 0:N].astype(float)
    slow = (noise(N, 5, rng) - 0.5) * wander * 2, (noise(N, 7, rng) - 0.5) * wander * 2
    rough = (noise(N, 90, rng) - 0.5) * 5 + (noise(N, 220, rng) - 0.5) * 3
    y = (yy + slow[0] + rough * 0.6) % N
    x = (xx + slow[1] + np.roll(rough, 77, 1) * 0.6) % N
    ry = cuts(rng, *rows)
    row = np.clip(np.searchsorted(ry, y, "right") - 1, 0, len(ry) - 2)
    h = np.zeros((N, N))
    num = np.zeros((N, N))
    chips = noise(N, 60, rng)
    for r in range(len(ry) - 1):
        m = row == r
        cx = cuts(rng, *long)
        off = rng.uniform(0, N)
        xs = (x[m] - off) % N
        ys = y[m]
        i = np.clip(np.searchsorted(cx, xs, "right") - 1, 0, len(cx) - 2)
        k = len(cx) - 1
        a, b = cx[i], cx[i + 1]
        # some are cracked across, on the slant
        lean = rng.uniform(-0.5, 0.5, k)[i]
        crack = np.where(rng.random(k) < split, rng.uniform(0.3, 0.7, k), -9)[i]
        cut = a + (b - a) * crack + (ys - ry[r]) * lean + (chips[m] - 0.5) * 9
        side = np.where((crack > 0) & (xs > cut), 1, 0)
        d = np.minimum(np.minimum(xs - a, b - xs), np.minimum(ys - ry[r], ry[r + 1] - ys))
        dx, dy = np.minimum(xs - a, b - xs), np.minimum(ys - ry[r], ry[r + 1] - ys)
        round_ = rng.uniform(3, 11, k)[i]                       # (corners worn off)
        corner = round_ - np.hypot(np.maximum(round_ - dx, 0), np.maximum(round_ - dy, 0))
        d = np.where((dx < round_) & (dy < round_), corner, d)
        d = np.where(crack > 0, np.minimum(d, np.abs(xs - cut) + joint * 0.55), d)
        d = d + (chips[m] - 0.55) * bevel * 1.1
        key = i * 2 + side
        level = rng.uniform(0.62, 1.0, k * 2) ** 0.8
        level[rng.random(k * 2) < 0.12] -= 0.28                     # sunk
        lv = level[key]
        gx, gy = rng.normal(0, tilt, k * 2)[key], rng.normal(0, tilt, k * 2)[key]
        top = lv + gx * (xs - (a + b) / 2) / (b - a) + gy * (ys - ry[r]) / (ry[r + 1] - ry[r])
        out = np.where(d > joint, top - (1 - smooth(joint, joint + bevel, d)) * 0.32, 0.0)
        lost = (rng.random(k * 2) < gone)[key]
        out = np.where(lost, 0.0, out)
        h[m] = out
        num[m] = np.where(lost, 0.5, rng.random(k * 2)[key])
    return h, num


def finish(name, rng, h, num, pits=0.09):
    grain = 0.45 * noise(N, 110, rng) + 0.35 * noise(N, 300, rng) + 0.2 * rng.random((N, N))
    big = noise(N, 26, rng)
    hollow = smooth(0.62, 0.95, noise(N, 70, rng))
    up = h > 0.02
    bed = 0.10 + 0.16 * noise(N, 150, rng) + 0.22 * smooth(0.72, 0.8, noise(N, 120, rng))      # (grit and broken bits in the joints)
    h = np.where(up, h - (grain - 0.5) * pits - hollow * 0.10 - (big - 0.5) * 0.08, bed)
    h = np.maximum(h, bed)
    wear = 0.55 * grain + 0.45 * big
    img = np.stack([np.clip(h, 0, 1), num, (wear - wear.min()) / (wear.max() - wear.min())], -1)
    Image.fromarray((img * 255).round().astype(np.uint8)).save(f"{OUT}/ground_{name}.png")


def cobbles(rng, size=17.0, joint=0.55, big=0.05):
    """River stones, close-set: the nearest of jittered points, each a dome of its own size, a few of them broad and flat."""
    g = int(round(N / size))
    size = N / g
    px, py = rng.uniform(0.12, 0.88, (g, g)), rng.uniform(0.12, 0.88, (g, g))
    grow = rng.uniform(-0.2, 0.2, (g, g))
    broad = rng.random((g, g)) < big
    grow[broad] += 0.5
    yy, xx = np.mgrid[0:N, 0:N].astype(float)
    wob = (noise(N, 70, rng) - 0.5) * 5
    xx, yy = (xx + wob) % N, (yy + np.roll(wob, 200, 0)) % N
    ix, iy = (xx // size).astype(int), (yy // size).astype(int)
    best, second = np.full((N, N), 1e9), np.full((N, N), 1e9)
    who = np.zeros((N, N), int)
    offx, offy = np.zeros((N, N)), np.zeros((N, N))
    for dy in range(-3, 4):
        for dx in range(-3, 4):
            cx, cy = ix + dx, iy + dy
            j, i = cy % g, cx % g
            ox, oy = (xx - (cx + px[j, i]) * size) / size, (yy - (cy + py[j, i]) * size) / size
            d = np.hypot(ox, oy * 1.22) - grow[j, i]
            nearer = d < best
            second = np.where(nearer, best, np.minimum(second, d))
            who = np.where(nearer, j * g + i, who)
            offx, offy = np.where(nearer, ox, offx), np.where(nearer, oy, offy)
            best = np.where(nearer, d, best)
    edge = (second - best) * size * 0.5
    r = rng.random(g * g)
    level = rng.uniform(0.62, 0.95, g * g)
    level[rng.random(g * g) < 0.12] -= 0.22
    level[broad.ravel()] = 0.98
    dome = np.sqrt(smooth(joint, joint + 6.5, edge))
    tip = rng.normal(0, 0.1, (2, g * g))
    lean = tip[0][who] * offx + tip[1][who] * offy
    h = np.where(edge > joint, level[who] + lean - (1 - dome) * 0.6, 0.0)
    h[(rng.random(g * g) < 0.05)[who]] = 0.0
    return h, r[who]


if __name__ == "__main__":
    rng = np.random.default_rng(11)
    finish("Paving", rng, *laid(rng, (19, 40), (24, 74), 26, 1.5, 6.0, 0.16, 0.05, 0.10))
    rng = np.random.default_rng(23)
    finish("Slabs", rng, *laid(rng, (74, 132), (96, 210), 7, 1.8, 6.0, 0.5, 0.0, 0.07), pits=0.07)
    rng = np.random.default_rng(37)
    finish("Cobble", rng, *cobbles(rng), pits=0.16)
