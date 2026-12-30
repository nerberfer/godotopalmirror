"""The opal pool's chests: the lid, the reel's tick, and a chime for each rarity (scripts/UI/opal_reel.gd).

    python3 tools/audio/make_opal_chest_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/ui/opal_*.wav. The tick is a short wooden tap, dull enough to hear thirty times in five seconds. The chimes are the
same struck glass on one chord: a rarer part adds higher notes, a longer ring and, from Epic up, a low swell under it.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio", "sfx", "ui")
rng = np.random.default_rng(7)


def save(name, x, peak):
    x = x / np.max(np.abs(x)) * peak
    n = int(SR * 0.01)
    x[-n:] *= np.linspace(1, 0, n)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def soft(x, k):
    """A gentle low-pass: a running mean of k samples, twice."""
    w = np.ones(k) / k
    return np.convolve(np.convolve(x, w, "same"), w, "same")


def struck(freq, length, ring, partials):
    t = np.arange(int(SR * length)) / SR
    x = sum(a * np.sin(2 * np.pi * freq * m * t + i) * np.exp(-t / (ring * d)) for i, (m, a, d) in enumerate(partials))
    return x * np.minimum(t / 0.002, 1.0)


WOOD = [(1.0, 1.0, 1.0), (2.41, 0.5, 0.6), (4.1, 0.22, 0.35)]
GLASS = [(1.0, 1.0, 1.0), (2.0, 0.22, 0.6), (2.76, 0.3, 0.45), (5.4, 0.1, 0.2)]


def tick():
    x = struck(620, 0.07, 0.011, WOOD)
    n = int(SR * 0.004)
    x[:n] += soft(rng.uniform(-1, 1, n), 6) * 1.2
    return x


def lid():
    t = np.arange(int(SR * 0.8)) / SR
    x = soft(rng.uniform(-1, 1, t.size), 24) * np.exp(-((t - 0.28) / 0.2) ** 2) * 1.6      # water drawn off it
    for at, f in [(0.0, 150), (0.09, 205), (0.42, 120)]:
        hit = struck(f, 0.3, 0.05, WOOD)
        i = int(at * SR)
        x[i:i + hit.size] += hit[:x.size - i] * 0.7
    return x


def reveal(r):
    notes = [293.66, 440.0, 587.33, 739.99, 880.0, 1174.66, 1479.98][: 2 + r + (r == 4)]
    x = np.zeros(int(SR * (1.0 + 0.45 * r)))
    for i, f in enumerate(notes):
        at = int(SR * i * 0.055)
        n = struck(f, (x.size - at) / SR, 0.16 + 0.13 * r, GLASS)
        x[at:at + n.size] += n * 0.8 ** i
    if r >= 3:
        t = np.arange(x.size) / SR
        x += (np.sin(2 * np.pi * 73.42 * t) + 0.5 * np.sin(2 * np.pi * 110.0 * t)) * np.minimum(t / 0.05, 1) * np.exp(-t / 0.6) * 0.35 * (r - 1)
    return x


if __name__ == "__main__":
    save("opal_reel_tick", tick(), 0.6)
    save("opal_chest_open", lid(), 0.7)
    for r in range(1, 5):
        save("opal_reveal_%d" % r, reveal(r), 0.7)
