"""Coins: picked up, dropped on the floor, and a handful at once (Drayton, Dec 31 2026: "coins need audio and a visual rework").

    python3 tools/audio/make_coin_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/pickup/*.wav, peaking at -3 dBFS.
  coin_0..3       one coin landing on the others in a leather purse (0.3 s): two or three quick contacts, each a small thick
                  disc ringing on its own uneven modes, every mode split in two so it shimmers. Short and low for a coin: many
                  play in a row, and Drayton finds bright bell tones "too ding-y".
  coin_drop_0..2  one hitting stone (0.32 s): a hard click, a knock from the slab, the coin's ring chattering out.
  coins_gain      a handful poured into the purse (0.75 s): salvage.
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio", "sfx", "pickup")
rng = np.random.default_rng(31)
# a free disc's modes over its lowest: [ratio, loudness, how long it rings]
DISC = [(1.0, 1.0, 1.0), (1.73, 0.75, 0.8), (2.33, 0.5, 0.62), (3.91, 0.26, 0.4), (4.61, 0.16, 0.3)]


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


def disc(freq, ring, bright=1.0, length=0.3):
    t = np.arange(int(SR * length)) / SR
    x = np.zeros(t.size)
    for i, (m, a, d) in enumerate(DISC):
        f = freq * m * rng.uniform(0.985, 1.015)
        for split in (-1, 1):
            x += a * bright ** i * np.sin(2 * np.pi * f * (1 + split * 0.0035) * t + rng.uniform(0, 6)) * np.exp(-t / (ring * d))
    return x * np.minimum(t / 0.0006, 1)


def put(x, at, y, vol):
    i = int(at * SR)
    y = y[:x.size - i]
    x[i:i + y.size] += y * vol


def click(vol, lo=2500, hi=9000, ms=3):
    n = int(SR * 0.03)
    return band(n, lo, hi) * np.exp(-np.arange(n) / (SR * ms / 1000)) * vol


def leather(length=0.12):
    n = int(SR * length)
    t = np.arange(n) / SR
    return band(n, 120, 700) * np.exp(-t / 0.025) * np.minimum(t / 0.003, 1)


def pickup(freq, gaps):
    x = np.zeros(int(SR * 0.3))
    put(x, 0.0, leather(), 0.7)
    at = 0.0
    for i, g in enumerate(gaps):
        at += g
        vol = [0.75, 1.0, 0.45][i]
        put(x, at, disc(freq * [1.0, 1.19, 1.07][i], 0.05, 0.85), 0.32 * vol)
        put(x, at, click(0.55), vol)
    return x


def drop(freq, chatter):
    x = np.zeros(int(SR * 0.32))
    t = np.arange(int(SR * 0.1)) / SR
    put(x, 0.0, np.sin(2 * np.pi * 330 * t * (1 - t)) * np.exp(-t / 0.014), 0.9)
    at, vol = 0.0, 1.0
    for i in range(6):
        put(x, at, disc(freq * (1 + 0.02 * i), 0.055, 0.9), 0.3 * vol)
        put(x, at, click(0.7, 1800, 8000, 2.5), vol)
        at += chatter * 0.72 ** i
        vol *= 0.52
    return x


def handful():
    x = np.zeros(int(SR * 0.75))
    put(x, 0.0, leather(0.3), 0.8)
    for i in range(13):
        at = 0.42 * (i / 12) ** 0.85 + rng.uniform(0, 0.018)
        vol = rng.uniform(0.5, 1.0) * (1 - 0.35 * i / 12)
        put(x, at, disc(rng.uniform(1750, 2700), rng.uniform(0.04, 0.075), 0.85), 0.24 * vol)
        put(x, at, click(0.4), vol)
    put(x, 0.44, leather(0.2), 1.0)
    return x


if __name__ == "__main__":
    for i, (f, gaps) in enumerate([(1980, (0.0, 0.034)), (2090, (0.0, 0.027, 0.045)), (1890, (0.0, 0.041)), (2160, (0.0, 0.03, 0.038))]):
        save("coin_%d" % i, pickup(f, gaps))
    for i, (f, c) in enumerate([(2250, 0.07), (2420, 0.058), (2120, 0.08)]):
        save("coin_drop_%d" % i, drop(f, c))
    save("coins_gain", handful())
