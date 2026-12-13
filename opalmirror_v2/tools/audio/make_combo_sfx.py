"""Combo timing sounds for MeleeCombo: the cue tap, the on-beat confirm, the miss thud. Kept soft
and short (Drayton: the first, metallic versions were too ding-y to hear every swing). Both are
struck percussion (noise through a few resonant modes) at one steady pitch: a melodic climb
(plain, then Shepard tones) read as going up and down and sounded too arcade-like.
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


def resonate(x, freq, decay):
    """Ring an excitation through a two-pole resonator (a struck mode of a wood block)."""
    r = np.exp(-1.0 / (decay * SR))
    th = 2 * np.pi * freq / SR
    a1, a2 = -2 * r * np.cos(th), r * r
    y = np.zeros_like(x)
    y1 = y2 = 0.0
    for n in range(len(x)):
        v = x[n] - a1 * y1 - a2 * y2
        y[n] = v
        y2, y1 = y1, v
    return y


def struck(length, modes, hit_len=0.0015):
    """A short noise strike ringing a few inharmonic modes: natural, not a synth beep."""
    n = int(SR * length)
    hit = rng.standard_normal(n) * env(n, 0.0002, hit_len)
    out = sum(g * resonate(hit, f, d) for f, d, g in modes)
    return out * env(n, 0.0005, length / 3)


def tick():
    # dry wood-block tap, one steady pitch
    return struck(0.07, [(1150, 0.012, 1.0), (3100, 0.006, 0.35), (5200, 0.003, 0.15)])


def on_beat():
    # soft, thicker knock: lower and a touch longer, like a padded block
    return struck(0.1, [(520, 0.02, 1.0), (1330, 0.01, 0.4), (2600, 0.005, 0.12)], 0.002)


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
