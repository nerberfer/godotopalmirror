"""The Opalbuster's sounds (Drayton, Dec 21 2026: "the sounds are part of what make it feel so cartoonish").

    python3 tools/audio/make_opal_sfx.py [name ...]      (from opalmirror_v2/; no names: all of them)

Writes audio/sfx/enemy/opal_*.wav. What made the first set (make_enemy_sfx.py) cartoony, measured: thin whistly
tones (spectral centroid 4-8 kHz), clean sine partials gliding up and down like a slide whistle, thuds made of a sine
whose pitch drops (a "boing"), a kazoo-like buzz for the voice, and nothing at all for its footsteps or its pain. So
these are built as a big animal: a voice from an irregular glottal pulse with period doubling (the growl), jitter
and shimmer, through low formants (a big throat) and breath noise, driven into saturation; impacts are filtered noise
bursts with a short sub thump, not pitched sines; crystal is short, dull, crunching clinks low in the spectrum. The
cues keep their tells: the low sweep's darkens and drops (jump), the haymaker's brightens and rises (duck), and the
Wrecker keeps the breakers' beating tritone drone, an octave lower and rougher.

Levels: each sound that replaces an old one is matched to the old one's A-weighted loudness (so the game's volume
settings still hold), soft-limited under -1 dBFS; new ones are set against those (see LEVELS).
"""
import math
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio", "sfx", "enemy")
TAU = 2 * math.pi


# ---------------------------------------------------------------- building blocks
def smooth(x, a, b):
    y = np.clip((np.asarray(x, float) - a) / (b - a), 0.0, 1.0)
    return y * y * (3 - 2 * y)


def times(length):
    return np.arange(int(SR * length)) / SR


def slow_noise(n, rate, rng):
    """Smooth random wander, about `rate` changes a second, -1..1."""
    k = max(2, int(n / SR * rate) + 2)
    pts = rng.uniform(-1, 1, k)
    return np.interp(np.linspace(0, k - 1, n), np.arange(k), pts)


def bandpass(x, lo, hi, order=2):
    sos = signal.butter(order, [lo, hi], btype="band", fs=SR, output="sos")
    return signal.sosfilt(sos, x)


def lowpass(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, btype="low", fs=SR, output="sos"), x)


def highpass(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, btype="high", fs=SR, output="sos"), x)


def sweep_lowpass(x, fc, chunk=512):
    """A one-pole-pair low-pass whose cutoff follows the array `fc` (Hz): for darkening or opening a sound."""
    out = np.zeros_like(x)
    z = None
    for i in range(0, x.size, chunk):
        f = float(np.clip(fc[min(i + chunk // 2, x.size - 1)], 40, SR * 0.45))
        sos = signal.butter(2, f, btype="low", fs=SR, output="sos")
        if z is None:
            z = signal.sosfilt_zi(sos) * 0.0
        out[i:i + chunk], z = signal.sosfilt(sos, x[i:i + chunk], zi=z)
    return out


def formants(x, freqs, qs=(5.0, 6.0, 7.0), gains=(1.0, 0.7, 0.35)):
    """The source through a throat: parallel resonances (peaking band-passes) at `freqs`."""
    out = np.zeros_like(x)
    for f, q, g in zip(freqs, qs, gains):
        b, a = signal.iirpeak(f, q, fs=SR)
        out += g * signal.lfilter(b, a, x)
    return out


def glottal(f0, rng, jitter=0.04, shimmer=0.35, sub=0.5, open_q=0.35):
    """A rough voice source: one sharp asymmetric pulse a cycle at f0 (array, Hz), wandering in pitch (jitter) and
    strength (shimmer), every other pulse weakened by `sub` (period doubling: the growl's rattle under the note)."""
    n = f0.size
    f = f0 * (1 + jitter * slow_noise(n, 30, rng) + 0.5 * jitter * rng.standard_normal(n) * 0.05)
    ph = np.cumsum(f) / SR
    cyc = np.floor(ph).astype(int)
    frac = ph - cyc
    # Rosenberg-like pulse: opens over open_q of the cycle, snaps shut (the snap is the buzz)
    k = np.clip(frac / open_q, 0, 1)
    pulse = np.where(frac < open_q, 0.5 - 0.5 * np.cos(np.pi * k), np.cos(0.5 * np.pi * np.clip((frac - open_q) / 0.12, 0, 1)))
    amp_c = 1 + shimmer * rng.uniform(-1, 1, cyc.max() + 2)
    amp_c[1::2] *= (1 - sub)
    src = np.diff(pulse * amp_c[cyc], prepend=0.0)            # the flow's derivative: what a voice radiates
    return src / (np.max(np.abs(src)) + 1e-9)


def voice(t, f0, vowel, rng, breath=0.35, drive=2.5, sub=0.5, jitter=0.04, size=0.72):
    """A creature voice. vowel: (F1, F2, F3) of a human vowel; `size` scales them down for a bigger throat."""
    src = glottal(f0, rng, jitter=jitter, sub=sub)
    noise = rng.standard_normal(t.size) * breath
    v = formants(src + noise * 0.6, [f * size for f in vowel])
    v += 0.5 * lowpass(src, 220)                               # chest
    v = np.tanh(drive * v / (np.max(np.abs(v)) + 1e-9))
    return v


def thump(t, at, f=48.0, decay=14.0, amp=1.0):
    """A body hitting the floor: a sub thump that barely bends, and the low rumble of the impact."""
    u = np.clip(t - at, 0, None)
    on = t >= at
    sub = np.sin(TAU * (f * u - 4.0 * u * u)) * np.exp(-u * decay) * on
    att = np.minimum(1.0, u / 0.004)
    return amp * sub * att


def burst(t, at, lo, hi, decay, rng, amp=1.0):
    """A noise burst in a band, struck at `at` and dying away: the meat of an impact, scrape grains, crunches."""
    u = np.clip(t - at, 0, None)
    env = (t >= at) * np.minimum(1.0, u / 0.003) * np.exp(-u * decay)
    return amp * bandpass(rng.standard_normal(t.size), lo, hi) * env


def crunch(t, at, rng, length=0.18, density=900, lo=500, hi=3200, amp=1.0):
    """Stone or crystal breaking: a fast scatter of tiny clicks, each ringing a dull, low, short resonance."""
    out = np.zeros(t.size)
    i0, n = int(at * SR), int(length * SR)
    if i0 >= t.size:
        return out
    seg = min(n, t.size - i0)
    p = density / SR * np.exp(-np.arange(seg) / (seg * 0.35))
    clicks = (rng.random(seg) < p) * rng.standard_normal(seg)
    out[i0:i0 + seg] = clicks
    return amp * bandpass(out, lo, hi)


def clink(t, at, f, rng, decay=28.0, amp=1.0):
    """A dull crystal knock: a few inharmonic partials over f (low, 500-1600 Hz), dying fast."""
    u = np.clip(t - at, 0, None)
    on = t >= at
    out = np.zeros(t.size)
    for r, g in ((1.0, 1.0), (1.47, 0.5), (2.09, 0.25), (2.76, 0.12)):
        out += g * np.sin(TAU * f * r * u + rng.uniform(0, TAU)) * np.exp(-u * decay * (0.8 + 0.4 * r))
    return amp * out * on * np.minimum(1.0, u / 0.002)


def grind(t, rng, rate, body, amp=1.0):
    """Stone dragged on stone: dense grit (grains at `rate` a second) through a low resonant band at `body` Hz."""
    ph = np.cumsum(rate) / SR
    grains = np.diff(np.floor(ph), prepend=0.0) * rng.uniform(0.3, 1.0, t.size)
    g = grains + 0.15 * rng.standard_normal(t.size)
    return amp * sweep_lowpass(highpass(g, 60), body)


def whoosh(t, at, length, rng, lo=120, hi=900, amp=1.0):
    """A huge limb moving air: low band noise swelling and passing."""
    u = (t - at) / length
    env = np.sin(np.pi * np.clip(u, 0, 1)) ** 2
    return amp * bandpass(rng.standard_normal(t.size), lo, hi) * env


def env_edges(t, length, a=0.01, r=0.03):
    return np.minimum(1.0, t / a) * np.minimum(1.0, np.maximum(length - t, 0) / r)


# vowels (F1, F2, F3), human; `voice(size=)` lowers them
AH, UH, OH, AA, ER = (730, 1090, 2440), (640, 1190, 2390), (570, 840, 2410), (660, 1700, 2400), (490, 1350, 1690)


# ---------------------------------------------------------------- the sounds
def opal_slam_cue(length=1.2):
    """The Rampage's overhead slam wind-up: a low growl swelling with the effort of lifting the club, the stone of
    its shoulder grinding, a sharp snort of breath at the top, then the club coming down (a rush of air)."""
    t = times(length)
    u = t / length
    rng = np.random.default_rng(301)
    v = voice(t, 52 + 22 * u ** 1.4, UH, rng, sub=0.6, drive=2.2) * smooth(u, 0.0, 0.25) * (0.45 + 0.55 * u)
    g = grind(t, rng, 70 + 60 * u, 300 + 500 * u, amp=0.7) * (1 - smooth(u, 0.75, 0.9))
    snort = burst(t, 0.8, 250, 1400, 9.0, rng, 0.8)
    air = whoosh(t, 0.86, 0.34, rng, 90, 700, 1.1)
    return (v + g * 1.2 + snort + air) * env_edges(t, length)


def opal_low_cue(length=0.9):
    """The low sweep's wind-up (jump it): the growl falls and darkens as the club drops and drags along the floor:
    a heavy grinding scrape whose brightness closes down (down = low)."""
    t = times(length)
    u = t / length
    rng = np.random.default_rng(303)
    v = voice(t, 70 - 22 * u, OH, rng, sub=0.65, drive=2.6)
    v = sweep_lowpass(v, 2400 - 1900 * u) * (0.6 + 0.4 * u)
    drag = grind(t, rng, 140 - 60 * u, 1500 - 1150 * u ** 0.8, amp=1.2) * smooth(u, 0.15, 0.4)
    knock = sum(burst(t, a, 60, 300, 22.0, rng, 0.8) for a in (0.28, 0.52, 0.71))
    return (v * 0.9 + drag + knock) * env_edges(t, length)


def opal_high_cue(length=0.9):
    """The haymaker's wind-up (duck it): a snarl climbing and opening up, the club rearing back through the air
    (brightening, up = high), ending on a bark as it swings."""
    t = times(length)
    u = t / length
    rng = np.random.default_rng(307)
    v = voice(t, 58 + 40 * u ** 1.3, AA, rng, sub=0.45, drive=3.0)
    v = sweep_lowpass(v, 500 + 3200 * u ** 1.2) * (0.5 + 0.5 * u)
    air = bandpass(rng.standard_normal(t.size), 150, 1600) * (0.15 + 0.85 * u ** 2)
    air = sweep_lowpass(air, 300 + 2000 * u ** 1.5)
    bark = voice(t, np.full(t.size, 92.0), AH, rng, sub=0.3, drive=4.0) * smooth(u, 0.82, 0.9)
    return (v + air * 0.9 + bark * 0.8) * env_edges(t, length)


def opal_wreck(length=1.75):
    """The Wrecker charge (a combo breaker, WIND_HEAVY 1.75 s): a huge bellow, two heavy stamps and scrapes of its foot,
    and under it all the breakers' drone (a beating tritone, here low and rough) swelling into a second roar as it
    launches."""
    t = times(length)
    u = t / length
    rng = np.random.default_rng(311)
    f0 = 64 + 34 * np.sin(np.pi * np.clip(t / 0.9, 0, 1)) ** 0.7
    roar = voice(t, f0, AH, rng, breath=0.55, sub=0.7, drive=4.0, size=0.68)
    roar *= smooth(t, 0.0, 0.08) * (1 - smooth(t, 0.65, 0.95))
    stamps = sum(thump(t, a, 44, 11, 1.4) + burst(t, a, 80, 600, 18, rng, 0.8) +
                 grind(t, rng, np.full(t.size, 220.0), np.full(t.size, 1400.0), 0.9) * ((t > a + 0.03) & (t < a + 0.3)) *
                 np.sin(np.pi * np.clip((t - a - 0.03) / 0.27, 0, 1)) for a in (0.5 * length, 0.7 * length))   # with the clip, played to the length
    rise = 1.0 + 0.2 * smooth(u, 0.85, 1.0)
    drone = np.zeros(t.size)
    for f, g in ((110.0, 1.0), (155.56, 0.9), (233.08, 0.45)):    # tritone stack, beating
        ph = np.cumsum(f * rise) / SR
        drone += g * (2 * (ph % 1.0) - 1)                          # saw: rough, not a clean tone
    drone = lowpass(drone, 900) * (0.5 + 0.5 * np.sin(TAU * (3 + 8 * u) * t)) * (0.1 + 0.9 * u ** 1.6)
    roar2 = voice(t, 70 + 30 * smooth(u, 0.8, 1.0), AA, rng, breath=0.6, sub=0.6, drive=4.5, size=0.68)
    roar2 *= smooth(u, 0.78, 0.97)
    return (roar * 1.0 + stamps + drone * 0.5 + roar2 * 0.9) * env_edges(t, length)


def opal_throw_cue(length=1.2):
    """The Crystal Toss wind-up (WIND_STD; release at the end, opalbuster_rig THROW_AT): a grunt as it stoops, the
    clubs biting the floor (DIG 0.42 s) and stone tearing as it rips the crystal up, a straining growl hauling it
    overhead, and a roar and rush of air as it hurls."""
    t = times(length)
    u = t / length
    rng = np.random.default_rng(313)
    grunt = voice(t, 62 - 8 * u, UH, rng, sub=0.6, drive=2.2) * np.sin(np.pi * np.clip(t / 0.3, 0, 1)) * 0.7
    dig = thump(t, 0.42, 52, 16, 1.2) + burst(t, 0.42, 120, 900, 16, rng, 1.0) + crunch(t, 0.42, rng, 0.2, 1400, 400, 2600, 1.2)
    rip = crunch(t, 0.5, rng, 0.25, 2200, 300, 2200, 1.4) + burst(t, 0.5, 300, 1800, 10, rng, 0.5)
    rip += sum(clink(t, 0.52 + d, f, rng, 30, 0.25) for d, f in ((0.0, 640), (0.05, 820), (0.1, 560)))
    strain = voice(t, 60 + 35 * smooth(u, 0.45, 0.9), ER, rng, sub=0.55, drive=3.0) * smooth(t, 0.55, 0.7) * (1 - smooth(t, 1.0, 1.08))
    roar = voice(t, np.full(t.size, 88.0), AH, rng, breath=0.5, sub=0.5, drive=4.5) * smooth(t, 1.0, 1.1)
    air = whoosh(t, 0.95, 0.3, rng, 100, 800, 1.2)
    return (grunt + dig + rip + strain * 0.9 + roar + air) * env_edges(t, length, r=0.02)


def opal_crash(length=0.9):
    """The Wrecker slamming into a wall or pillar: a huge body thump, stone breaking, crystal shattering (dull and
    heavy, not tinkling), and a pained grunt."""
    t = times(length)
    rng = np.random.default_rng(317)
    hit = thump(t, 0.0, 40, 8, 2.0) + burst(t, 0.0, 50, 400, 9, rng, 1.6) + burst(t, 0.0, 400, 2500, 22, rng, 0.9)
    stone = crunch(t, 0.01, rng, 0.45, 2600, 250, 2400, 1.8)
    glass = sum(clink(t, a, f, rng, 18, 0.35) for a, f in ((0.02, 980), (0.05, 1240), (0.08, 760), (0.13, 1460), (0.2, 900)))
    grunt = voice(t, 75 - 20 * t, UH, rng, sub=0.6, drive=3.0) * smooth(t, 0.12, 0.18) * (1 - smooth(t, 0.45, 0.7)) * 0.7
    return (hit + stone + glass + grunt) * env_edges(t, length, 0.001)


def opal_pillar(length=0.7):
    """A thrown crystal growing into a pillar: a deep stone thud, the crystal splitting up out of the floor (a dense
    crackle that rises), a few low glassy knocks."""
    t = times(length)
    rng = np.random.default_rng(319)
    hit = thump(t, 0.0, 55, 14, 1.4) + burst(t, 0.0, 70, 500, 14, rng, 1.0)
    grow = crunch(t, 0.03, rng, 0.4, 1800, 350, 2600, 1.5)
    grow += bandpass(rng.standard_normal(t.size), 200, 1200) * smooth(t, 0.02, 0.15) * (1 - smooth(t, 0.3, 0.5)) * 0.3
    glass = sum(clink(t, a, f, rng, 14, 0.3) for a, f in ((0.08, 700), (0.16, 880), (0.26, 1050)))
    return (hit + grow + glass) * env_edges(t, length, 0.001)


def opal_hurt(variant=0, length=0.45):
    """Hit: a short pained snarl, a few pitches so it doesn't repeat (played at most every HURT_GAP s)."""
    t = times(length)
    rng = np.random.default_rng(331 + variant)
    f0 = (78, 92, 70)[variant] * (1 + 0.25 * np.exp(-t * 10)) - 14 * t
    v = voice(t, f0, (AH, AA, UH)[variant], rng, breath=0.5, sub=0.55, drive=3.5)
    return v * np.minimum(1.0, t / 0.01) * np.exp(-np.maximum(t - 0.12, 0) * 9) * env_edges(t, length, 0.005)


def opal_death(length=1.6):
    """Death: a long bellow that cracks and chokes off into a rattle, the breath going out of it."""
    t = times(length)
    u = t / length
    rng = np.random.default_rng(337)
    f0 = 86 - 40 * u ** 0.8
    v = voice(t, f0, AH, rng, breath=0.6, sub=0.5 + 0.4 * u.mean(), drive=4.0, jitter=0.06)
    v = sweep_lowpass(v, 3200 - 2600 * u) * (1 - smooth(u, 0.55, 0.8))
    rattle = voice(t, 34 - 8 * u, OH, rng, breath=0.8, sub=0.85, drive=2.0, jitter=0.12) * smooth(u, 0.5, 0.6) * (1 - smooth(u, 0.85, 1.0)) * 0.6
    exhale = bandpass(rng.standard_normal(t.size), 150, 900) * smooth(u, 0.7, 0.8) * (1 - smooth(u, 0.9, 1.0)) * 0.25
    return (v + rattle + exhale) * env_edges(t, length)


def opal_growl(variant=0, length=1.6):
    """While it hunts you: a low rumbling growl now and then, a breath in and a long rattling growl out."""
    t = times(length)
    u = t / length
    rng = np.random.default_rng(341 + variant)
    inhale = bandpass(rng.standard_normal(t.size), 300, 1600) * np.sin(np.pi * np.clip(t / 0.35, 0, 1)) ** 2 * 0.35
    f0 = (44, 50)[variant] + 6 * np.sin(TAU * 0.7 * t) + 4 * slow_noise(t.size, 3, rng)
    g = voice(t, f0, (OH, UH)[variant], rng, breath=0.45, sub=0.8, drive=2.4, jitter=0.07)
    g = lowpass(g, 1500) * smooth(t, 0.3, 0.5) * (1 - smooth(u, 0.75, 1.0))
    return (inhale + g) * env_edges(t, length)


def opal_step(variant=0, length=0.4):
    """A foot coming down: a heavy dull thump and a scuff of grit."""
    t = times(length)
    rng = np.random.default_rng(351 + variant)
    return (thump(t, 0.0, 46 + 4 * variant, 16, 0.9) + burst(t, 0.0, 80, 500, 18, rng, 1.6) +
            burst(t, 0.0, 250, 1100, 30, rng, 0.7) +                  # the floor's knock: what small speakers carry
            crunch(t, 0.01, rng, 0.1, 900, 700, 3500, 0.5) +            # grit under the sole
            burst(t, 0.015, 900, 3500, 30, rng, 0.25)) * env_edges(t, length, 0.001)


def opal_knuckle(variant=0, length=0.4):
    """A club coming down on its fist: a thump and the crystals crunching into the floor."""
    t = times(length)
    rng = np.random.default_rng(361 + variant)
    return (thump(t, 0.0, 52, 18, 0.8) + burst(t, 0.0, 80, 500, 20, rng, 1.3) +
            burst(t, 0.0, 300, 1300, 32, rng, 0.6) +
            crunch(t, 0.005, rng, 0.12, 1600, 450, 2800, 1.6) +
            clink(t, 0.01, 640 + 90 * variant, rng, 36, 0.18)) * env_edges(t, length, 0.001)


# ---------------------------------------------------------------- levels
def a_weighted_db(x):
    """A-weighted RMS level in dB of a mono signal (-1..1)."""
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(x.size, 1 / SR)
    f2 = f ** 2
    ra = (12194 ** 2 * f2 ** 2) / ((f2 + 20.6 ** 2) * np.sqrt((f2 + 107.7 ** 2) * (f2 + 737.9 ** 2)) * (f2 + 12194 ** 2) + 1e-30)
    y = np.fft.irfft(X * ra * 10 ** (2.0 / 20), n=x.size)
    return 20 * np.log10(np.sqrt(np.mean(y ** 2)) + 1e-12)


def read_wav(path):
    with wave.open(path, "rb") as w:
        return np.frombuffer(w.readframes(w.getnframes()), dtype="<i2").astype(float) / 32767


# The old files' A-weighted levels (measured from make_enemy_sfx.py's versions, Dec 21 2026), kept so a replaced sound
# sits where the game's volumes expect it; the new sounds are set against them by ear-free rules: a hit a little
# under a wind-up cue, footsteps well under it (they repeat), the growl quieter still (it's ambience).
LEVELS = {"opal_slam_cue": -22.7, "opal_low_cue": -18.8, "opal_high_cue": -20.0, "opal_wreck": -20.3,
          "opal_pillar": -24.5, "opal_crash": -27.9, "opal_throw_cue": -21.0,
          "opal_hurt": -21.5, "opal_death": -24.0, "opal_growl": -27.0, "opal_step": -28.0, "opal_knuckle": -28.0}


def write(name, x):
    x = x - np.mean(x)
    x = highpass(x, 28)                                           # nothing under hearing to eat headroom
    x = x / (np.max(np.abs(x)) + 1e-9)
    target = LEVELS[name.rstrip("0123456789").rstrip("_")]
    gain = 10 ** ((target - a_weighted_db(x)) / 20)
    for _ in range(8):                                            # the limiter changes the level: settle on the target
        y = x * gain
        a = np.abs(y)                                             # soft knee from 0.6 up to a ceiling at -1 dBFS
        y = np.where(a < 0.6, y, np.sign(y) * (0.6 + 0.29 * np.tanh((a - 0.6) / 0.29)))
        err = target - a_weighted_db(y)
        if abs(err) < 0.2:
            break
        gain *= 10 ** (err / 20)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((y * 32767).astype("<i2").tobytes())
    print(f"wrote {name:16s} A {a_weighted_db(y):6.1f} dB  peak {20 * np.log10(np.max(np.abs(y))):5.1f} dBFS")


SINGLE = ("opal_slam_cue", "opal_low_cue", "opal_high_cue", "opal_wreck", "opal_throw_cue", "opal_crash",
          "opal_pillar", "opal_death")
VARIANTS = {"opal_hurt": 3, "opal_growl": 2, "opal_step": 3, "opal_knuckle": 3}


if __name__ == "__main__":
    only = set(sys.argv[1:])
    os.makedirs(OUT, exist_ok=True)
    for name in SINGLE:
        if not only or name in only:
            write(name, globals()[name]())
    for name, n in VARIANTS.items():
        if not only or name in only:
            for i in range(n):
                write(f"{name}_{i}", globals()[name](i))
