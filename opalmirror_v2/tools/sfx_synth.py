#!/usr/bin/env python3
"""Synthesises Opal Mirror's sound effects into assets/audio/sfx/.

Every sound is built from scratch (filtered noise, sine partials, envelopes), so
there's nothing to license, and anything can be retuned here and regenerated:

    python3 tools/sfx_synth.py          (needs numpy and scipy)

Each sound gets a few variants (name_1.wav, name_2.wav ...) with randomised
details, so repeated hits don't sound identical. Seeds are fixed, so running it
again gives the same files. The game picks a variant and nudges its pitch
(scripts/Audio/sfx.gd); the dungeon reverb is added live on the SFX bus, so
these are kept dry.
"""
import os
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "audio", "sfx")
rng = np.random.default_rng(7)


# ---------------- building blocks ----------------

def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def noise(n):
    return rng.standard_normal(n)


def filt(x, kind, freq, order=2):
    sos = signal.butter(order, freq, btype=kind, fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def svf_bandpass(x, fc, q):
    """Band-pass whose centre frequency moves over time (fc: array, one value per sample)."""
    y = np.zeros_like(x)
    low = band = 0.0
    damp = 1.0 / q
    for i in range(len(x)):
        f = 2.0 * np.sin(np.pi * min(fc[i], SR * 0.2) / SR)
        high = x[i] - low - damp * band
        band += f * high
        low += f * band
        y[i] = band
    return y


def exp_env(t, tau):
    return np.exp(-t / tau)


def sweep_sine(t, f0, f1, tau):
    """A sine whose pitch glides exponentially from f0 to f1 (a drum-like thump)."""
    f = f1 + (f0 - f1) * np.exp(-t / tau)
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def place(dst, src, at):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += src[:n]


def fade_out(x, dur=0.01):
    n = min(int(dur * SR), len(x))
    x[-n:] *= np.linspace(1, 0, n)
    return x


def finish(x, peak=0.89, drive=1.0):
    if drive > 1.0:
        x = np.tanh(x * drive) / np.tanh(drive)
    m = np.max(np.abs(x))
    if m > 0:
        x = x / m * peak
    return x


def save(name, x):
    os.makedirs(OUT, exist_ok=True)
    data = np.clip(x, -1, 1)
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (data * 32767).astype(np.int16))


# ---------------- whooshes ----------------

def whoosh(dur, f_lo, f_peak, f_end, peak_at, body=0.35, q=1.3, pan=None, dark=4500):
    """Air cut by a blade: band-passed noise whose pitch rises to the fastest moment and
    falls away (a little doppler), loudest at `peak_at` (0..1 of the duration).
    pan: None for mono, or (start, end) in -1..1 for a stereo file that travels."""
    t = t_axis(dur)
    u = t / dur
    rise = np.clip(u / peak_at, 0, 1)
    fall = np.clip((u - peak_at) / (1 - peak_at), 0, 1)
    fc = np.where(u < peak_at, f_lo + (f_peak - f_lo) * rise ** 1.6,
                  f_peak + (f_end - f_peak) * (1 - (1 - fall) ** 2))
    n = noise(len(t))
    air = svf_bandpass(n, fc, q)
    low = svf_bandpass(noise(len(t)), fc * 0.42, 0.9) * body
    env = np.where(u < peak_at, rise ** 2.2, np.exp(-fall * 4.5))
    x = (air + low) * env
    # a breath of high air on top at the fastest point
    hiss = filt(noise(len(t)), "highpass", 4500) * np.exp(-((u - peak_at) / 0.12) ** 2) * 0.12
    x = filt(x + hiss, "lowpass", dark)            # heavier blades sound darker
    x = fade_out(x, 0.02)
    x = finish(x, 0.8)
    if pan is None:
        return x
    p = np.linspace(pan[0], pan[1], len(t))      # travels from one side to the other
    ang = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(ang), x * np.sin(ang)], axis=1)


# ---------------- impacts ----------------

def flesh_hit(heavy=False):
    """A blade biting into a body: a crack, a low thump, a wet squelch, a little bone crunch."""
    dur = 0.55 if heavy else 0.38
    t = t_axis(dur)
    x = np.zeros(len(t))
    # crack: the first few milliseconds
    crack = filt(noise(len(t)), "highpass", 2500) * exp_env(t, 0.004)
    x += crack * (0.55 if heavy else 0.5)
    # thump: body mass
    f0, f1 = (85, 34) if heavy else (105, 46)
    thump = sweep_sine(t, f0, f1, 0.03) * exp_env(t, 0.09 if heavy else 0.055)
    thump += sweep_sine(t, f0 * 2.1, f1 * 2.0, 0.02) * exp_env(t, 0.03) * 0.3
    x += thump * (1.0 if heavy else 0.85)
    # squelch: wet, uneven, with a formant that wanders
    form = rng.uniform(550, 900)
    wet = filt(noise(len(t)), "bandpass", [form * 0.55, form * 2.2])
    # irregular wobble (smoothed random, not a sine: a sine buzzes like a motor)
    wob = filt(noise(len(t)), "lowpass", rng.uniform(25, 40))
    wobble = 0.5 + 0.5 * np.clip(wob / (np.max(np.abs(wob)) + 1e-9) * 1.6, -1, 1)
    wet *= wobble * (1 - np.exp(-t / 0.004)) * exp_env(t, 0.11 if heavy else 0.07)
    x += wet * (0.7 if heavy else 0.55)
    # a second smaller splash as it tears out
    tail = filt(noise(int(0.12 * SR)), "bandpass", [700, 2600]) * exp_env(t_axis(0.12), 0.03)
    place(x, tail * 0.3, rng.uniform(0.035, 0.06))
    # crunch: a scatter of tiny bony clicks
    clicks = int(rng.integers(10, 16) if heavy else rng.integers(4, 8))
    for _ in range(clicks):
        c = filt(noise(int(0.004 * SR)), "bandpass", [1400, 4200]) * np.hanning(int(0.004 * SR))
        place(x, c * rng.uniform(0.25, 0.6), rng.uniform(0.002, 0.07 if heavy else 0.04))
    # a low body that rings on the heavy one
    if heavy:
        x += np.sin(2 * np.pi * 160 * t) * exp_env(t, 0.06) * 0.25
    return finish(fade_out(x, 0.03), 0.89, drive=1.8)


def crit_sting():
    """A thin metallic shing that sits on top of a critical hit."""
    t = t_axis(0.5)
    x = np.zeros(len(t))
    base = rng.uniform(1900, 2300)
    for r, a, tau in [(1.0, 0.6, 0.18), (1.47, 0.4, 0.12), (2.21, 0.35, 0.09), (3.03, 0.25, 0.06)]:
        x += np.sin(2 * np.pi * base * r * t + rng.uniform(0, 6)) * a * exp_env(t, tau)
    x *= 1 - np.exp(-t / 0.002)
    x += filt(noise(len(t)), "highpass", 6000) * exp_env(t, 0.01) * 0.3
    return finish(fade_out(x, 0.05), 0.7)


def clang_stone():
    """Steel glancing off stone: a hard strike, inharmonic ringing that dies quickly, grit."""
    dur = 0.55
    t = t_axis(dur)
    x = np.zeros(len(t))
    x += filt(noise(len(t)), "highpass", 1500) * exp_env(t, 0.006) * 0.8
    f0 = rng.uniform(720, 900)
    for r, a, tau in [(1.0, 0.7, 0.15), (1.58, 0.5, 0.11), (2.33, 0.45, 0.08),
                      (3.11, 0.3, 0.06), (4.19, 0.25, 0.04), (5.62, 0.18, 0.03)]:
        f = f0 * r * rng.uniform(0.985, 1.015)
        beat = 1 + 0.15 * np.sin(2 * np.pi * rng.uniform(4, 9) * t)     # a little shimmer
        x += np.sin(2 * np.pi * f * t + rng.uniform(0, 6)) * a * exp_env(t, tau) * beat
    # stone: a dull knock and crumbling grit
    x += sweep_sine(t, 180, 110, 0.02) * exp_env(t, 0.04) * 0.6
    grit = filt(noise(len(t)), "bandpass", [600, 3500]) * exp_env(t, 0.05)
    grit *= (rng.random(len(t)) < 0.25)
    x += filt(grit, "lowpass", 5000) * 0.5
    return finish(fade_out(x, 0.05), 0.89, drive=1.4)


def spatter():
    """Blood landing on stone a moment after a hit: a patter of small wet ticks."""
    dur = 0.4
    t = t_axis(dur)
    x = np.zeros(len(t))
    n = int(rng.integers(7, 12))
    times = np.sort(rng.uniform(0.0, 0.3, n))
    for i, at in enumerate(times):
        ln = int(rng.uniform(0.004, 0.012) * SR)
        f = rng.uniform(900, 2600)
        tick = filt(noise(ln), "bandpass", [f * 0.6, f * 1.6]) * exp_env(np.arange(ln) / SR, ln / SR / 3)
        place(x, tick * rng.uniform(0.3, 1.0) * (1 - i / (n + 2)), at)
    return finish(fade_out(x, 0.02), 0.6)


# ---------------- write everything ----------------

def main():
    # player swings (stereo, they travel with the blade)
    for i in range(3):
        save(f"whoosh_rl_{i + 1}", whoosh(0.27 * rng.uniform(0.92, 1.08), 320, rng.uniform(1250, 1550), 520, 0.55, pan=(0.8, -0.8), dark=4200))
        save(f"whoosh_lr_{i + 1}", whoosh(0.27 * rng.uniform(0.92, 1.08), 320, rng.uniform(1250, 1550), 520, 0.55, pan=(-0.8, 0.8), dark=4200))
        save(f"whoosh_c_{i + 1}", whoosh(0.27 * rng.uniform(0.92, 1.08), 320, rng.uniform(1200, 1500), 500, 0.55, dark=4200))
        save(f"whoosh_heavy_{i + 1}", whoosh(0.38 * rng.uniform(0.95, 1.05), 170, rng.uniform(800, 950), 300, 0.6, body=0.7, q=1.1, dark=2600))
    for i in range(5):
        save(f"hit_flesh_{i + 1}", flesh_hit(False))
    for i in range(3):
        save(f"hit_heavy_{i + 1}", flesh_hit(True))
    for i in range(2):
        save(f"hit_crit_{i + 1}", crit_sting())
    for i in range(3):
        save(f"clang_stone_{i + 1}", clang_stone())
    for i in range(3):
        save(f"spatter_{i + 1}", spatter())
    print("wrote", len(os.listdir(OUT)), "files to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
