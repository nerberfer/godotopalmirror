"""Dried blood for the ruins (RuinIrons.blood), drawn in code at 64 px a metre (assets/textures/ruin).

    python3 tools/textures/blood.py [out folder]

blood_smear.png  192 x 64: dragged off to the right, in strands that thin out
blood_pool.png   96 x 96: a blot with drops round it
blood_drip.png   64 x 128: a splash at the top with runs down the wall
"""
import sys
import numpy as np
from PIL import Image

OUT = sys.argv[1] if len(sys.argv) > 1 else "assets/textures/ruin"
rng = np.random.default_rng(5)


def blur(a, k):
    for axis in (0, 1):
        a = np.apply_along_axis(lambda v: np.convolve(np.pad(v, k, mode="wrap"), np.ones(2 * k + 1) / (2 * k + 1), "valid"), axis, a)
    return a


def noise(h, w, k):
    a = blur(blur(rng.random((h, w)), k), k)
    return (a - a.min()) / (a.max() - a.min())


def save(name, thick):
    """thick: how much lies there; nothing at or below 0."""
    h, w = thick.shape
    mottle = noise(h, w, 2)
    dark = thick > 0.28
    img = np.zeros((h, w, 4), np.uint8)
    img[..., 3] = (thick > 0) * 255
    img[..., :3] = (92, 16, 9)
    img[dark, :3] = (58, 9, 6)
    img[dark & (mottle > 0.6), :3] = (36, 6, 5)
    img[~dark & (mottle > 0.68), :3] = (58, 9, 6)
    Image.fromarray(img).save(f"{OUT}/blood_{name}.png")


def smear(h=64, w=192):
    y = np.arange(h)[:, None] / h
    x = np.arange(w)[None] / w
    mid = 0.5 + 0.12 * np.sin(x * 5 + 1) * x
    wide = 0.36 * (1 - x) ** 0.6 * (0.55 + 0.45 * np.sin(np.clip(x * 9, 0, 1.57)))
    strands = np.repeat(rng.random((h, 1)), w, 1) * 0.55 + 0.45 * np.repeat(np.repeat(rng.random((h, w // 16)), 16, 1), 1, 0)
    m = (1 - np.abs(y - mid) / np.maximum(wide, 0.01)) - strands * (0.35 + x) + noise(h, w, 3) * 0.25 - 0.12
    return m - np.clip(0.16 + 2.0 * (y - 0.5) ** 2 - x - 0.12 * noise(h, w, 4), 0, 1) * 9        # (its near end rounded off)


def pool(n=96):
    y, x = np.mgrid[:n, :n] / n - 0.5
    m = 0.27 - np.hypot(x, y * 1.25) + (noise(n, n, 7) - 0.5) * 0.34
    for _ in range(16):
        a, d = rng.random() * 6.28, rng.uniform(0.28, 0.45)
        m = np.maximum(m, rng.uniform(0.008, 0.03) - np.hypot(x - np.cos(a) * d, y - np.sin(a) * d))
    return m * 2


def drip(h=128, w=64):
    y, x = np.mgrid[:h, :w] / 64.0
    x = x - 0.5
    m = 0.24 - np.hypot(x * 0.9, (y - 0.38) * 1.1) + (noise(h, w, 5) - 0.5) * 0.42
    for _ in range(9):
        cx = rng.uniform(-0.3, 0.3)
        long = rng.uniform(0.5, 1.75) * (1 - abs(cx))
        t = rng.uniform(0.012, 0.034)
        run = t * (1.15 - 0.6 * (y - 0.35) / long) - np.abs(x - cx - 0.012 * np.round(np.sin(y * 7 + cx * 9))) + 0.009 * (y > long + 0.17)
        m = np.maximum(m, np.where((y > 0.35) & (y < long + 0.25), run, -1) * 6)
    for _ in range(22):
        m = np.maximum(m, rng.uniform(0.006, 0.022) - np.hypot(x - rng.uniform(-0.45, 0.45), y - rng.uniform(0.05, 0.8)))
    return m * 1.5


save("smear", smear())
save("pool", pool())
save("drip", drip())
