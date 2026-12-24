"""The Amethyst Caverns' crystal, drawn in code (assets/textures/geode).

    python3 tools/textures/geode.py [out folder]

crust.png   256 px = 4 m, like the stone: crystal points packed together, seen end on. R how lit each facet is, G where a
            root shows its glow
split.png   512 px = 16 m, data: R where the stone has split open (evenly spread over 0..1, so a threshold of 0.3 opens
            30%; its slopes carry the agate rings), G fine grain
Both tile. Shaders: shaders/world/geode.gdshader, crystal.gdshader.
"""
import sys
import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures/geode"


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


def even(a):
    """Spread the values evenly over 0..1."""
    r = np.empty(a.size)
    r[np.argsort(a, axis=None)] = np.linspace(0, 1, a.size)
    return r.reshape(a.shape)


def crust(rng, n=256, count=210):
    p = rng.random((count, 2)) * n
    size = rng.random(count) * 7
    yy, xx = np.mgrid[0:n, 0:n]
    near = np.full((n, n), 1e9)
    second = near.copy()
    who = np.zeros((n, n), int)
    for k in range(count):
        dx, dy = (xx - p[k, 0] + n / 2) % n - n / 2, (yy - p[k, 1] + n / 2) % n - n / 2
        d = np.hypot(dx, dy) - size[k]
        closer = d < near
        second = np.where(closer, near, np.minimum(second, d))
        near = np.where(closer, d, near)
        who = np.where(closer, k, who)
    dx, dy = (xx - p[who][..., 0] + n / 2) % n - n / 2, (yy - p[who][..., 1] + n / 2) % n - n / 2
    turn = rng.random(count)[who] * 2 * np.pi
    facing = (np.floor((np.arctan2(dy, dx) - turn) / (np.pi / 3)) + 0.5) * np.pi / 3 + turn      # six faces to a point
    lit = 0.5 - 0.38 * np.sin(facing) - 0.16 * np.cos(facing) + (rng.random(count)[who] - 0.5) * 0.25
    joint = second - near
    lit = np.where(joint < 1.1, lit * 0.55, lit)
    lit = np.where(np.hypot(dx, dy) < 1.3, 1.15, lit)
    lit = np.round(np.clip(lit, 0, 1.1) * 6) / 6
    root = np.clip(1 - joint / 3, 0, 1) * (rng.random(count)[who] > 0.55)
    out = np.dstack([lit * 230, root * 255, np.zeros((n, n))])
    return Image.fromarray(np.clip(out, 0, 255).astype(np.uint8))


def split(rng, n=512):
    a = even(noise(n, 4, rng) + 0.45 * noise(n, 9, rng) + 0.12 * noise(n, 22, rng))
    b = even(noise(n, 40, rng) + 0.55 * noise(n, 80, rng) + 0.3 * noise(n, 160, rng))
    return Image.fromarray((np.dstack([a, b, np.zeros((n, n))]) * 255).astype(np.uint8))


rng = np.random.default_rng(5)
crust(rng).save(f"{OUT}/crust.png")
split(rng).save(f"{OUT}/split.png")
