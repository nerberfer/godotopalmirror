"""Combo timing sounds for MeleeCombo: the cue tick, the on-beat click, the miss thud.
Mono 16-bit 44.1 kHz, like the rest of audio/sfx. Usage: python3 make_combo_sfx.py <out_dir>"""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(7)


def env(n, attack, decay):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / decay)


def save(path, x, peak=0.8):
    x = x / max(np.max(np.abs(x)), 1e-9) * peak
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())


def tick():
    # soft metallic tick: a few inharmonic partials, very short, plus a tiny noise transient
    n = int(SR * 0.09)
    t = np.arange(n) / SR
    x = sum(a * np.sin(2 * np.pi * f * t) for f, a in [(2350, 1.0), (3710, 0.45), (5230, 0.2)])
    x *= env(n, 0.0015, 0.018)
    click = rng.standard_normal(n) * env(n, 0.0003, 0.002) * 0.25
    return x + click


def on_beat():
    # crisp bright ting: two clean partials, quick attack, short ring
    n = int(SR * 0.22)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 1760 * t) + 0.55 * np.sin(2 * np.pi * 2640 * t) + 0.2 * np.sin(2 * np.pi * 3520 * t)
    x *= env(n, 0.002, 0.055)
    return x


def miss():
    # dull muted thud: a low sine falling in pitch, under soft low-passed noise
    n = int(SR * 0.14)
    t = np.arange(n) / SR
    f = 150 * np.exp(-t / 0.08) + 70
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) * env(n, 0.003, 0.045)
    noise = rng.standard_normal(n)
    k = 40
    noise = np.convolve(noise, np.ones(k) / k, mode="same") * env(n, 0.001, 0.02) * 1.5
    return body + noise


out = sys.argv[1]
save(out + "/combo_tick.wav", tick(), 0.7)
save(out + "/combo_on_beat.wav", on_beat(), 0.7)
save(out + "/combo_miss.wav", miss(), 0.8)
print("ok")
