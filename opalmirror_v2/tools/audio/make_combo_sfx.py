"""Combo timing sounds for MeleeCombo: the cue tap, the on-beat confirm and the miss thud. Kept soft and short (Drayton: the first, metallic versions were too ding-y to hear
every swing). All struck percussion (noise through a few resonant modes), not synth beeps.
The cue tap is a Shepard climb (Drayton, Dec 15 2026, second try): combo_tick_0..11 step up a
half step each, every note stacked in octaves under a fixed bell-shaped loudness curve, so the
twelfth step wraps to the first and the climb seems to keep rising through a long string. The
first try (Dec 12) used pentatonic steps on both the tap and the confirm and was heard going up
and down; this one keeps even steps, only on the tap, in the wood-block timbre.
glance_thunk replaces the flesh hit sound on a Glance (the ticks still climb).\nAn Encore-able finisher plays combo_encore_0..11 instead: a "ba-ding" on the same note the climb
was due to play (a short tap, then the same note again, longer and ringing), so the climb stays
unbroken but the finisher is told apart (Drayton, Dec 15 2026). A first Encore cue (two strikes
rising a fourth over air) was dropped as confusing.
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


TICK_STEPS = 12         # half steps: twelve to the octave (six whole tones looped too soon: heard as a drop)
TICK_BASE = 55.0        # lowest octave of step 0 (far below the bell, so it fades in unheard)
TICK_OCTAVES = 8        # 55 Hz .. ~14 kHz
TICK_CENTRE = 900.0     # loudest pitch of the bell curve (about the old tap's pitch)
TICK_SPREAD = 1.5       # bell width in octaves (wide, so no one octave stands out to follow down)


def shepard_modes(step, octaves=TICK_OCTAVES, decay=0.03):
    """One note as struck modes an octave apart, weighted by a fixed curve over log pitch.
    Every mode rings for the same time, so the curve holds as the note decays."""
    modes = []
    f0 = TICK_BASE * 2 ** (step / TICK_STEPS)
    for k in range(octaves):
        f = f0 * 2 ** k
        if f > SR * 0.4:
            break
        g = np.exp(-0.5 * (np.log2(f / TICK_CENTRE) / TICK_SPREAD) ** 2)
        modes.append((f, decay, g))
    return modes


def shepard_struck(length, modes, hit_len=0.0012):
    """Like struck(), but each mode is scaled to its own peak first: a resonator rings louder the
    lower and longer it is, which made the bottom octave dominate and the climb drop an octave
    at the wrap (Drayton: after the 6th tap it reset instead of rising)."""
    n = int(SR * length)
    hit = rng.standard_normal(n) * env(n, 0.0002, hit_len)
    out = np.zeros(n)
    for f, d, g in modes:
        y = resonate(hit, f, d)
        out += g * y / max(np.max(np.abs(y)), 1e-9)
    return out * env(n, 0.0005, length / 3)


def tick(step):
    # a pitched wood tap: the Shepard note plus a faint dry click on top
    x = shepard_struck(0.11, shepard_modes(step))
    click = struck(0.03, [(4800, 0.003, 1.0)], 0.0006)
    x[:len(click)] += click * 0.15 * np.max(np.abs(x)) / max(np.max(np.abs(click)), 1e-9)
    return x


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


def glance_thunk():
    # a Glance (MeleeCombo grade 0; Drayton, Dec 17 2026: "more of a thunk"): the blade bounces off
    # instead of cutting. A hollow, heavy wooden knock (low struck modes, a dull body that sags a
    # little in pitch) under a short muffled scrape; lower and longer than the miss thud, no ring.
    n = int(SR * 0.2)
    t = np.arange(n) / SR
    knock = struck(0.2, [(190, 0.035, 1.0), (430, 0.018, 0.55), (980, 0.008, 0.2)], 0.003)
    knock = knock / np.max(np.abs(knock))
    f = 120 * np.exp(-t / 0.05) + 85
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.002, 0.06)
    k = 24
    scrape = np.convolve(rng.standard_normal(n), np.ones(k) / k, mode="same") * env(n, 0.001, 0.035) * 2.5
    return knock * 0.9 + body * 0.8 + scrape


out = sys.argv[1]
def encore(step):
    # "ba-ding": a quick soft tap, then the same note struck again, ringing longer
    a = shepard_struck(0.08, shepard_modes(step))
    b = shepard_struck(0.3, shepard_modes(step, decay=0.09))
    gap = int(SR * 0.075)
    out = np.zeros(gap + len(b))
    out[:len(a)] += a / np.max(np.abs(a)) * 0.55
    out[gap:] += b / np.max(np.abs(b))
    return out


for i in range(TICK_STEPS):
    save(out + "/combo_tick_%d.wav" % i, tick(i), 0.7)
for i in range(TICK_STEPS):
    save(out + "/combo_encore_%d.wav" % i, encore(i), 0.75)
save(out + "/combo_on_beat.wav", on_beat(), 0.7)
save(out + "/combo_miss.wav", miss(), 0.8)
save(out + "/glance_thunk.wav", glance_thunk(), 0.85)


def over():
    # the combo is lost (Drayton, Dec 27 2026: a soft falling note): one mellow hollow note sliding down a fifth, D to G
    # (the dungeon music's key), slowing as it settles, with a little breath on top
    n = int(SR * 0.6)
    t = np.arange(n) / SR
    f = 196.0 * 2 ** (7 / 12 * np.exp(-t / 0.09))
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = (np.sin(ph) + 0.35 * np.sin(2 * ph) * np.exp(-t / 0.12) + 0.12 * np.sin(3 * ph) * np.exp(-t / 0.06)) * env(n, 0.012, 0.17)
    air = np.convolve(rng.standard_normal(n), np.ones(12) / 12, mode="same") * env(n, 0.02, 0.07) * 0.35
    return (body + air) * np.clip((0.6 - t) / 0.08, 0, 1)


save(out + "/combo_over.wav", over(), 0.75)


def heart():
    # the combo timer's last seconds (Drayton, Dec 28 2026): one heartbeat, da-dum, two soft skin thuds that sag in pitch, the second lower
    n = int(SR * 0.42)
    x = np.zeros(n)
    for at, f0, g in [(0.0, 88.0, 1.0), (0.15, 70.0, 0.75)]:
        m = n - int(SR * at)
        t = np.arange(m) / SR
        f = f0 * (0.62 + 0.75 * np.exp(-t / 0.035))
        ph = 2 * np.pi * np.cumsum(f) / SR
        thud = (np.sin(ph) + 0.4 * np.sin(2 * ph) * np.exp(-t / 0.05) + 0.18 * np.sin(3 * ph) * np.exp(-t / 0.03)) * env(m, 0.004, 0.07)
        skin = np.convolve(rng.standard_normal(m), np.ones(30) / 30, mode="same") * env(m, 0.001, 0.012) * 1.6
        x[n - m:] += (thud + skin) * g
    return x * np.clip((n / SR - np.arange(n) / SR) / 0.06, 0, 1)


save(out + "/combo_heart.wav", heart(), 0.85)


def flawless():
    # a Flawless hit's own note (Drayton, Dec 28 2026; second try, "a more subtle noise in general"), C5, pitched and stacked in octaves by
    # Sfx.flawless: a felt mallet on a wooden bar with a little air. It swells in instead of striking, nearly a pure tone, and is gone in half a second
    n = int(SR * 0.7)
    t = np.arange(n) / SR
    f = 523.25
    x = sum(g * np.sin(2 * np.pi * f * r * t + p) * env(n, a, d) for r, g, d, a, p in [
        (1.0, 1.0, 0.17, 0.014, 0.0), (1.004, 0.35, 0.22, 0.02, 1.0), (2.0, 0.09, 0.07, 0.01, 0.7)])
    air = np.convolve(rng.standard_normal(n), np.ones(24) / 24, mode="same") * env(n, 0.01, 0.04) * 0.25
    return (x + air) * np.clip((0.7 - t) / 0.2, 0, 1)


save(out + "/flawless.wav", flawless(), 0.7)
print("ok")
