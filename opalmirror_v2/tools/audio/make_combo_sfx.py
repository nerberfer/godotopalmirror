"""Combo timing sounds for MeleeCombo: the cue tap, the on-beat confirm, the miss thud and the
Encore cue. Kept soft and short (Drayton: the first, metallic versions were too ding-y to hear
every swing). All struck percussion (noise through a few resonant modes), not synth beeps.
The cue tap is a Shepard climb (Drayton, Dec 15 2026, second try): combo_tick_0..5 step up a
whole tone each, every note stacked in octaves under a fixed bell-shaped loudness curve, so the
sixth step wraps to the first and the climb seems to keep rising through a long string. The
first try (Dec 12) used pentatonic steps on both the tap and the confirm and was heard going up
and down; this one keeps even steps, only on the tap, in the wood-block timbre.
combo_encore_cue marks the click moment of an Encore-able finisher: a different sound, a rising
two-strike lift with a breath of air under it, saying "move now".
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


TICK_STEPS = 6          # whole tones: six to the octave
TICK_BASE = 220.0       # lowest octave of step 0
TICK_CENTRE = 1100.0    # loudest pitch of the bell curve (about the old tap's pitch)
TICK_SPREAD = 1.1       # bell width in octaves


def shepard_modes(step, octaves=5, decay=0.03):
    """One note as struck modes an octave apart, weighted by a fixed curve over log pitch."""
    modes = []
    f0 = TICK_BASE * 2 ** (step / TICK_STEPS)
    for k in range(octaves):
        f = f0 * 2 ** k
        g = np.exp(-0.5 * (np.log2(f / TICK_CENTRE) / TICK_SPREAD) ** 2)
        modes.append((f, decay * (1100 / f) ** 0.3, g))
    return modes


def tick(step):
    # a pitched wood tap: the Shepard note plus a faint dry click on top
    x = struck(0.11, shepard_modes(step), 0.0012)
    click = struck(0.03, [(4800, 0.003, 1.0)], 0.0006)
    x[:len(click)] += click * 0.15 * np.max(np.abs(x)) / max(np.max(np.abs(click)), 1e-9)
    return x


def encore_cue():
    # two quick strikes rising a fourth (lower, then higher and longer) over soft rising air
    n = int(SR * 0.32)
    out = np.zeros(n)
    a = struck(0.12, shepard_modes(1, decay=0.035), 0.0012)
    b = struck(0.24, shepard_modes(6, decay=0.07), 0.0012) * 1.25   # a fourth up: 5 semitones
    gap = int(SR * 0.065)
    out[:len(a)] += a * 0.7
    out[gap:gap + len(b)] += b[:n - gap]
    # air: noise through a resonator gliding up, swelling into the second strike
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    f = 900 + 2600 * np.clip(t / 0.2, 0, 1)
    air = np.zeros(n)
    y1 = y2 = 0.0
    r = 0.985
    for i in range(n):
        th = 2 * np.pi * f[i] / SR
        v = noise[i] + 2 * r * np.cos(th) * y1 - r * r * y2
        air[i] = v
        y2, y1 = y1, v
    swell = np.clip(t / 0.08, 0, 1) * np.exp(-np.clip(t - 0.08, 0, None) / 0.07)
    air = air / np.max(np.abs(air)) * swell
    return out / np.max(np.abs(out)) + air * 0.18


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
for i in range(TICK_STEPS):
    save(out + "/combo_tick_%d.wav" % i, tick(i), 0.7)
save(out + "/combo_encore_cue.wav", encore_cue(), 0.75)
save(out + "/combo_on_beat.wav", on_beat(), 0.7)
save(out + "/combo_miss.wav", miss(), 0.8)
print("ok")
