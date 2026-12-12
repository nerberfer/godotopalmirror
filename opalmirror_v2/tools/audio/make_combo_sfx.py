"""Combo timing sounds for MeleeCombo: the cue tap, the on-beat confirm, the miss thud. Kept soft
and short (Drayton: the first, metallic versions were too ding-y to hear every swing).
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
    # soft woody tap (was a metallic tick, too ding-y): a low knock with a short noise body and
    # almost no ring
    n = int(SR * 0.06)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 900 * t) + 0.35 * np.sin(2 * np.pi * 1450 * t)
    x *= env(n, 0.001, 0.009)
    k = 6
    body = np.convolve(rng.standard_normal(n), np.ones(k) / k, mode="same") * env(n, 0.0005, 0.006) * 0.6
    return x + body


def on_beat():
    # muted tock (was a bright ting): a rounded, lower double tap that confirms without ringing
    n = int(SR * 0.09)
    t = np.arange(n) / SR
    x = np.sin(2 * np.pi * 660 * t) + 0.4 * np.sin(2 * np.pi * 990 * t) + 0.12 * np.sin(2 * np.pi * 1980 * t)
    x *= env(n, 0.0015, 0.016)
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
