"""The guiding wind's breeze (GuideWind; Drayton, Dec 29 2026: "a light wind sound as well"): one soft seamless loop. The game swells it
with each gust and moves it past you along the way, so nothing restarts. Noise shaped in the spectrum of the whole loop, which makes the
ends meet. Mostly low air (120 to 700 Hz) with two faint, wandering breaths above it; no whistle.
Mono 16-bit 44.1 kHz. Usage: python3 make_guide_wind.py <out_dir>"""
import sys, wave
import numpy as np

SR = 44100
SECS = 9
N = SR * SECS
rng = np.random.default_rng(29)


def band(lo, hi, slope):
    """Looping noise between lo and hi Hz, soft-edged (an octave each side), falling `slope` dB an octave."""
    f = np.fft.rfftfreq(N, 1 / SR)
    f[0] = 1.0
    o = np.log2(f)
    edge = lambda x: 0.5 - 0.5 * np.cos(np.pi * np.clip(x, 0, 1))
    mag = edge(o - np.log2(lo) + 1) * edge(np.log2(hi) - o + 1) * 10 ** (-slope * (o - np.log2(lo)) / 20)
    x = np.fft.irfft(mag * np.exp(2j * np.pi * rng.random(len(f))), N)
    return x / np.sqrt(np.mean(x ** 2))


def wander(cycles, depth):
    """A slow swell that also loops: whole cycles in the loop."""
    t = np.arange(N) / N
    x = sum(np.sin(2 * np.pi * (c * t + rng.random())) for c in cycles) / len(cycles)
    return 10 ** (depth * x / 20)


out = band(120, 700, 4.0) * wander([1, 2, 5], 3.0)
out += band(500, 1100, 3.0) * wander([2, 3, 7], 7.0) * 0.32
out += band(1800, 4200, 5.0) * wander([1, 4, 6], 7.0) * 0.07
out = out / np.max(np.abs(out)) * 0.7
with wave.open(sys.argv[1] + "/guide_wind.wav", "wb") as w:
    w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
    w.writeframes((out * 32767).astype(np.int16).tobytes())
