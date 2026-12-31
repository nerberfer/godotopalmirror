"""Coins: picked up, dropped on the floor, and a handful at once (Drayton, Dec 31 2026: "coins need audio and a visual rework").

    python3 tools/audio/make_coin_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/pickup/*.wav, peaking at -3 dBFS. Every coin is a tap on wood with a trace of metal over it, as if laid on a
counter: Drayton picked that over a cloth purse, a soft note and a thin tink (Dec 31 2026), and didn't love the first set, coins
clinking in a leather purse.
  coin_0..3       one picked up (0.22 s); many play in a row.
  coin_drop_0..2  one hitting the floor (0.22 s): the same, lower.
  coins_gain      a handful set down (0.75 s): salvage.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio", "sfx", "pickup")
rng = np.random.default_rng(31)
WOOD = [(1.0, 1.0, 1.0), (2.41, 0.5, 0.6), (4.1, 0.25, 0.35)]       # [ratio, loudness, how long it rings]
METAL = [(1.0, 1.0, 1.0), (1.6, 0.5, 0.6)]


def save(name, x):
    x = x - np.mean(x)
    n = int(SR * 0.02)
    x[-n:] *= np.linspace(1, 0, n)
    x = x / np.max(np.abs(x)) * 10 ** (-3 / 20)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(SR)
        f.writeframes((x * 32767).astype("<i2").tobytes())


def band(n, lo, hi):
    """Noise between two frequencies."""
    s = np.fft.rfft(rng.uniform(-1, 1, n))
    f = np.fft.rfftfreq(n, 1 / SR)
    s *= np.exp(-(np.maximum(lo - f, 0) / (lo * 0.3)) ** 2 - (np.maximum(f - hi, 0) / (hi * 0.3)) ** 2)
    x = np.fft.irfft(s, n)
    return x / np.max(np.abs(x))


def struck(freq, ring, length, partials):
    t = np.arange(int(SR * length)) / SR
    x = sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t / (ring * d)) for m, a, d in partials)
    return x * np.minimum(t / 0.0015, 1)


def put(x, at, y, vol):
    i = int(at * SR)
    y = y[:x.size - i]
    x[i:i + y.size] += y * vol


def click(vol, lo=1500, hi=5000, ms=1.5):
    n = int(SR * 0.03)
    return band(n, lo, hi) * np.exp(-np.arange(n) / (SR * ms / 1000)) * vol


def tap(freq):
    x = np.zeros(int(SR * 0.22))
    put(x, 0.0, struck(freq, 0.017, 0.15, WOOD), 0.9)
    put(x, 0.0, struck(freq * 5.3, 0.02, 0.1, METAL), 0.14)
    put(x, 0.0, click(0.25), 1.0)
    return x


def handful():
    x = np.zeros(int(SR * 0.75))
    for i in range(9):
        put(x, 0.45 * (i / 8) ** 0.85 + rng.uniform(0, 0.015), tap(rng.uniform(385, 490)), rng.uniform(0.55, 1.0) * (1 - 0.3 * i / 8))
    return x


if __name__ == "__main__":
    for i, f in enumerate([430, 465, 405, 450]):
        save("coin_%d" % i, tap(f))
    for i, f in enumerate([344, 372, 324]):
        save("coin_drop_%d" % i, tap(f))
    save("coins_gain", handful())
