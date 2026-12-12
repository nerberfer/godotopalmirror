"""Combo timing sounds for MeleeCombo: the cue tap, the on-beat confirm, the miss thud. Kept soft
and short (Drayton: the first, metallic versions were too ding-y to hear every swing). The tap
and the confirm are Shepard tones, one file per scale step (combo_tick_0..4, combo_on_beat_0..4):
played in turn and wrapping round, they seem to rise forever.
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


SCALE = [0, 2, 4, 7, 9]           # pentatonic steps (semitones) within an octave
BASE = 330.0                      # Hz of step 0's middle octave
CENTRE = 880.0                    # Hz where the Shepard loudness bell peaks
SIGMA = 1.1                       # its width, in octaves


def shepard_partials(step):
    """(freq, gain) for one note of a Shepard tone: the note in several octaves, loudest near
    CENTRE and fading to nothing at the ends. Stepping through SCALE and wrapping round sounds
    like it rises forever: the top octave fades out as the bottom one fades in."""
    f0 = BASE * 2 ** (SCALE[step] / 12.0)
    out = []
    for k in range(-3, 4):
        f = f0 * 2 ** k
        if 60 < f < 9000:
            g = np.exp(-(np.log2(f / CENTRE) ** 2) / (2 * SIGMA ** 2))
            out.append((f, g))
    return out


def tick(step):
    # soft woody tap: the Shepard note, very short, with a short noise body and almost no ring
    n = int(SR * 0.06)
    t = np.arange(n) / SR
    x = sum(g * np.sin(2 * np.pi * f * t) for f, g in shepard_partials(step))
    x *= env(n, 0.001, 0.010)
    k = 6
    body = np.convolve(rng.standard_normal(n), np.ones(k) / k, mode="same") * env(n, 0.0005, 0.006) * 0.5
    return x + body


def on_beat(step):
    # muted tock: the same note, a little longer and rounder
    n = int(SR * 0.09)
    t = np.arange(n) / SR
    x = sum(g * np.sin(2 * np.pi * f * t) for f, g in shepard_partials(step))
    x *= env(n, 0.0015, 0.018)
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
for st in range(len(SCALE)):
    save(out + "/combo_tick_%d.wav" % st, tick(st), 0.7)
    save(out + "/combo_on_beat_%d.wav" % st, on_beat(st), 0.7)
save(out + "/combo_miss.wav", miss(), 0.8)
print("ok")
