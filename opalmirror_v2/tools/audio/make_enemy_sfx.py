"""Enemy tell sounds for the enemy rework (Drayton, Dec 2026).

    python3 tools/audio/make_enemy_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/enemy/*.wav, peaking at -3 dBFS like the Forge's files.
  scarab_buzz  the Scarab's dive wind-up (WIND_QUICK 0.9 s): wings rev up, the pitch and
               loudness climb to the moment it dives, so you can hear which one is coming.
  sand_blast   the Sand Sentry's Sandblast (WIND_STD 1.2 s wind-up, then the blast): a hiss of
               sand that climbs and thickens, then a hard, gritty burst.
  toad_slurp   the Toad Leaper's tongue wind-up (WIND_STD 1.2 s): wet bubbling that speeds up and
               rises, ending on a sharp smack as the tongue fires.
  toad_tongue  the tongue firing: a wet whip crack (0.4 s).
  toad_spring  the first hop leaving the ground: a rising grunt, a thump and a rush of air (0.5 s).
  toad_croak   the Toad Leaper's hop wind-up (WIND_STD 1.2 s): three low croaks, each higher and
               closer together, the last swelling into the leap.
  toad_swish   the Toad Leaper's swipe wind-up (WIND_STD 1.2 s): a low rustle drawing back, then a
               fast airy swish as the sweep comes.
  sentry_bolt_charge  the Sand Sentry's bolt wind-up (WIND_STD 1.2 s; Drayton, Dec 14 2026: it needed
               more wind-up): grit sucked in toward the eye, a rising whine that tightens and cuts
               off as the bolt fires.
  sentry_beam_charge  the Sand Sentry's beam wind-up (1.6 s): a low hum that swells and brightens
               with the eye's glow, a fast tremolo in the last third, cut as the arc releases.
  spore_seekers  the Spore Puffer's seeker wind-up (WIND_STD 1.2 s; Drayton, Dec 20 2026): a wet
               gurgle that inflates, bubbles speeding up, under a rising airy whistle, cut as it spits.
  seeker_launch  the seekers leaving the mouth: three soft wet pops and an airy fwip (0.45 s).
  seeker_pop   a seeker popped by a dash, a swing or a wall: a bright glassy pop with a sparkle (0.35 s).
"""
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio", "sfx", "enemy")


def _write(name: str, x: np.ndarray) -> None:
    x = x / max(np.max(np.abs(x)), 1e-9) * 10 ** (-3 / 20)
    data = (x * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("wrote", os.path.normpath(path))


def scarab_buzz(length: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(7)
    # buzzing body: a few harmonics of a climbing fundamental (130 -> 290 Hz)
    f0 = 130 + 160 * u ** 1.6
    ph = 2 * np.pi * np.cumsum(f0) / SR
    tone = sum(np.sin(k * ph) / k ** 1.1 for k in range(1, 9))
    # wing beats: amplitude flutter speeding up (35 -> 75 Hz)
    fw = 35 + 40 * u
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(fw) / SR) ** 2
    noise = rng.standard_normal(t.size)
    noise = np.convolve(noise, np.ones(6) / 6, mode="same") * 0.25
    env = (0.15 + 0.85 * u ** 1.3) * np.minimum(1.0, (length - t) / 0.03)   # swell, then cut as it dives
    env *= np.minimum(1.0, t / 0.04)
    return (tone + noise) * flutter * env


def sand_blast(windup: float = 1.2, tail: float = 0.55) -> np.ndarray:
    n_w = int(SR * windup)
    n_t = int(SR * tail)
    rng = np.random.default_rng(11)
    t = np.arange(n_w) / SR
    u = t / windup
    noise = rng.standard_normal(n_w)
    # hiss: noise through a rising band (a crude moving one-pole high/low pair)
    out = np.zeros(n_w)
    lo = hi = 0.0
    for i in range(n_w):
        a_lo = 0.08 + 0.35 * u[i]           # brighter as it builds
        lo += a_lo * (noise[i] - lo)
        hi += 0.02 * (lo - hi)
        out[i] = lo - hi
    grit = (rng.random(n_w) < 0.002 + 0.02 * u) * rng.standard_normal(n_w) * 1.5
    swell = (0.1 + 0.9 * u ** 2) * np.minimum(1.0, t / 0.05)
    wind = (out + grit * 0.3) * swell * 0.7
    # the blast: a low thump and a wash of grit, decaying
    tt = np.arange(n_t) / SR
    thump = np.sin(2 * np.pi * (70 - 30 * tt / tail) * tt) * np.exp(-tt * 9)
    wash = rng.standard_normal(n_t)
    wash = np.convolve(wash, np.ones(3) / 3, mode="same") * np.exp(-tt * 6)
    burst = thump * 1.4 + wash * 0.9
    return np.concatenate([wind, burst])


def toad_slurp(length: float = 1.2) -> np.ndarray:
    """Tongue wind-up. Measured Dec 18 2026: the first version sat 16 dB under the croak (sparse
    blips, energy under 600 Hz), so it was lost at the toad's 5 m. Now a wet inward gulp: a
    pulsed, band-passed hiss that rises (the breath drawn in) under denser, brighter bubbles,
    swelling to the moment the tongue fires (toad_tongue plays there)."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(23)
    out = np.zeros(t.size)
    k = 0.0
    while k < length - 0.06:
        uu = k / length
        n0 = int(k * SR)
        n = int(SR * 0.06)
        tt = np.arange(n) / SR
        f = 420 + 900 * uu + rng.uniform(-80, 80)
        blip = np.sin(2 * np.pi * (f + 1600 * tt) * tt) * np.exp(-tt * 55) * (0.65 + 0.35 * uu)
        m = max(0, min(n, t.size - n0))
        out[n0:n0 + m] += blip[:m]
        k += 0.075 - 0.045 * uu + rng.uniform(0, 0.012)
    # the breath: noise through a band that climbs 700 -> 2400 Hz, fluttering faster as it builds
    noise = rng.standard_normal(t.size)
    fc = 700 + 1700 * u ** 1.5
    ph = 2 * np.pi * np.cumsum(fc) / SR
    lp = np.convolve(noise, np.ones(48) / 48, mode="same")          # slow part of the noise
    hiss = lp * np.sin(ph) * 6.0                                      # shifted up to the band
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(14 + 22 * u) / SR)
    hiss *= flutter * (0.5 + 0.5 * u ** 1.3)
    env = np.minimum(1.0, t / 0.04) * np.minimum(1.0, (length - t) / 0.03)
    return (out * 0.8 + hiss) * env


def toad_tongue(length: float = 0.4) -> np.ndarray:
    """The tongue firing: a wet whip. A fast falling chirp (the tongue leaving), a sharp crack
    and a short sticky tail."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(29)
    f = 2600 * np.exp(-t * 14) + 320
    chirp = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11)
    crack = rng.standard_normal(t.size) * np.exp(-t * 90) * 1.4
    wet = np.convolve(rng.standard_normal(t.size), np.ones(12) / 12, mode="same")
    wet *= np.exp(-t * 9) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) * 1.2
    env = np.minimum(1.0, t / 0.003) * np.minimum(1.0, (length - t) / 0.05)
    return (chirp + crack + wet) * env


def toad_spring(length: float = 0.5) -> np.ndarray:
    """The hop leaving the ground: a short grunt jumping up in pitch, a thump from the legs and a
    rush of air as it goes up."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(37)
    f0 = 150 + 260 * np.minimum(1.0, t / 0.12)
    ph = 2 * np.pi * np.cumsum(f0) / SR
    grunt = sum(np.sin(k * ph) / k for k in range(1, 9)) * np.exp(-t * 12)
    grunt *= 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 34 * t))
    thump = np.sin(2 * np.pi * (90 * np.exp(-t * 20) + 45) * t) * np.exp(-t * 26) * 1.2
    air = np.convolve(rng.standard_normal(t.size), np.ones(6) / 6, mode="same")
    air *= smooth(t, 0.02, 0.16) * np.exp(-np.maximum(t - 0.16, 0) * 9) * 0.9
    env = np.minimum(1.0, t / 0.004) * np.minimum(1.0, (length - t) / 0.06)
    return (grunt + thump + air) * env


def toad_croak(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    out = np.zeros(t.size)
    rng = np.random.default_rng(31)
    # three croaks: a buzzy low tone with a fast pulse, each higher and the gaps shorter
    starts = [0.0, 0.42, 0.74]
    lens = [0.3, 0.26, 0.46]
    for i, (s0, ln) in enumerate(zip(starts, lens)):
        n0 = int(s0 * SR)
        n = int(ln * SR)
        tt = np.arange(n) / SR
        f0 = 85 + 25 * i + 40 * (tt / ln) * (i == 2)
        ph = 2 * np.pi * np.cumsum(f0) / SR
        # harmonics up to ~2 kHz with a throaty peak near 700 Hz: the low tone alone (85-135 Hz)
        # measured 14 dB quieter to the ear in the first croak than in the last
        tone = sum(np.sin(k * ph) / k * (1.0 + 3.0 * np.exp(-((k * (85 + 25 * i) - 700) / 350) ** 2))
                   for k in range(1, 17))
        pulse = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 28 * tt))
        env = np.minimum(1.0, tt / 0.02) * np.minimum(1.0, (ln - tt) / 0.05)
        env *= 0.8 + 0.2 * i
        out[n0:n0 + n] += tone * (0.6 + 0.4 * pulse) * env
    out += np.convolve(rng.standard_normal(t.size), np.ones(8) / 8, mode="same") * 0.05
    return out


def toad_swish(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(41)
    noise = rng.standard_normal(t.size)
    # draw back: a low, slow rustle
    rustle = np.convolve(noise, np.ones(60) / 60, mode="same") * (0.5 + 0.5 * np.sin(2 * np.pi * 9 * t) ** 2)
    rustle *= np.minimum(1.0, t / 0.08) * (1.0 - smooth(u, 0.75, 0.85)) * 2.0
    # the swish: band-passed noise sweeping up fast over the last 0.2 s
    sw = np.zeros(t.size)
    lo = hi = 0.0
    for i in range(t.size):
        if u[i] < 0.8:
            continue
        k = (u[i] - 0.8) / 0.2
        a = 0.05 + 0.5 * k
        lo += a * (noise[i] - lo)
        hi += 0.03 * (lo - hi)
        sw[i] = (lo - hi) * np.sin(np.pi * k) * 1.8
    return rustle + sw


def sentry_bolt_charge(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(23)
    # rising whine (420 -> 1250 Hz), thin and a little reedy
    f0 = 420 + 830 * u ** 1.8
    ph = 2 * np.pi * np.cumsum(f0) / SR
    whine = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)
    # grit: sparse clicks getting denser, like sand drawn into the eye
    clicks = (rng.random(t.size) < (0.002 + 0.02 * u ** 2)).astype(float)
    clicks = np.convolve(clicks * rng.standard_normal(t.size), np.exp(-np.arange(60) / 8.0), mode="same")
    env = (0.1 + 0.9 * u ** 1.5) * np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.02)
    return (0.6 * whine * (0.3 + 0.7 * u) + 0.5 * clicks) * env


def sentry_beam_charge(length: float = 1.6) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(29)
    # low hum that brightens: fundamental 90 -> 150 Hz, upper harmonics fade in
    f0 = 90 + 60 * u
    ph = 2 * np.pi * np.cumsum(f0) / SR
    hum = sum(np.sin(k * ph) * (u ** (0.4 * (k - 1))) / k for k in range(1, 8))
    # a fast tremolo in the last third (12 -> 30 Hz) says "about to release"
    ft = 12 + 18 * smooth(u, 0.6, 1.0)
    trem = 1.0 - 0.45 * smooth(u, 0.6, 0.75) * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(ft) / SR))
    hiss = np.convolve(rng.standard_normal(t.size), np.ones(3) / 3, mode="same") * 0.12 * u
    env = (0.2 + 0.8 * u ** 1.2) * np.minimum(1.0, t / 0.08) * np.minimum(1.0, (length - t) / 0.02)
    return (hum * trem + hiss) * env


def spore_seekers(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(31)
    x = np.zeros(t.size)
    # bubbles: short decaying sine blips with rising pitch, coming faster (6 -> 26 a second)
    rate = 6 + 20 * u ** 1.4
    nxt = 0.0
    while nxt < length - 0.03:
        i0 = int(nxt * SR)
        k = nxt / length
        n = int(SR * 0.05)
        tt = np.arange(n) / SR
        f = (300 + 500 * k + rng.uniform(-60, 60)) * (1 + 1.8 * tt / 0.05)   # each blip chirps up (wet)
        blip = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.012) * (0.4 + 0.6 * k)
        x[i0:i0 + n] += blip[: max(0, min(n, t.size - i0))]
        nxt += 1.0 / np.interp(nxt, t, rate) * rng.uniform(0.7, 1.3)
    # gurgle: low throat tone wobbling, swelling
    f0 = 85 + 40 * u
    ph = 2 * np.pi * np.cumsum(f0) / SR
    gurgle = (np.sin(ph) + 0.4 * np.sin(2 * ph)) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t)) * 0.35
    # airy whistle rising 500 -> 1500 Hz: band-limited noise times a tone
    fw = 500 + 1000 * u ** 1.5
    wh = np.sin(2 * np.pi * np.cumsum(fw) / SR)
    air = np.convolve(rng.standard_normal(t.size), np.ones(4) / 4, mode="same")
    whistle = (wh * 0.6 + air * 0.25) * smooth(u, 0.2, 1.0) * 0.45
    env = np.minimum(1.0, t / 0.06) * np.minimum(1.0, (length - t) / 0.02) * (0.35 + 0.65 * u)
    return (x + gurgle + whistle) * env


def seeker_launch(length: float = 0.45) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(32)
    x = np.zeros(t.size)
    for j, at in enumerate((0.0, 0.07, 0.14)):          # three pods, one after another
        i0 = int(at * SR)
        n = int(SR * 0.08)
        tt = np.arange(n) / SR
        f = (220 + 60 * j) * (1 + 3.0 * tt / 0.08)
        pop = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.02)
        x[i0:i0 + n] += pop
    air = np.convolve(rng.standard_normal(t.size), np.ones(3) / 3, mode="same")
    fwip = air * np.exp(-((t - 0.12) / 0.09) ** 2) * 0.5
    env = np.minimum(1.0, (length - t) / 0.05)
    return (x + fwip) * env


def seeker_pop(length: float = 0.35) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(33)
    # glassy pop: a quick bright tap plus two ringing partials, then a sparkle of high blips
    click = rng.standard_normal(t.size) * np.exp(-t / 0.004)
    ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / d) * a
               for f, d, a in ((1320, 0.09, 0.6), (2190, 0.06, 0.4), (3460, 0.04, 0.25)))
    spark = np.zeros(t.size)
    for at in (0.03, 0.06, 0.09, 0.13):
        i0 = int(at * SR)
        n = int(SR * 0.04)
        tt = np.arange(n) / SR
        spark[i0:i0 + n] += np.sin(2 * np.pi * rng.uniform(3000, 4800) * tt) * np.exp(-tt / 0.008) * 0.25
    return click * 0.5 + ring + spark


def smooth(x: np.ndarray, a: float, b: float) -> np.ndarray:
    y = np.clip((x - a) / (b - a), 0.0, 1.0)
    return y * y * (3 - 2 * y)


if __name__ == "__main__":
    import sys
    only = sys.argv[1:]
    if only:                     # e.g. toad_slurp toad_croak: write just these
        os.makedirs(OUT, exist_ok=True)
        for name in only:
            _write(name, globals()[name]())
        sys.exit(0)
    os.makedirs(OUT, exist_ok=True)
    _write("scarab_buzz", scarab_buzz())
    for name in ("spore_seekers", "seeker_launch", "seeker_pop"):
        _write(name, globals()[name]())
    _write("sand_blast", sand_blast())
    # Keep the composite for Sand Sweep. The Sentry plays the two parts separately
    # because a combo hold or stagger can cancel its wind-up.
    with wave.open(os.path.join(OUT, "sand_blast.wav"), "rb") as source:
        params = source.getparams()
        charge = np.frombuffer(source.readframes(int(SR * 1.2)), dtype="<i2").copy()
        slam = source.readframes(source.getnframes())
    fade = int(SR * 0.025)
    charge[-fade:] = (charge[-fade:] * (np.arange(fade, 0, -1) / fade)).astype("<i2")
    for name, data in [("sentry_ring_charge", charge.tobytes()), ("sentry_ring_slam", slam)]:
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as output:
            output.setparams(params)
            output.writeframes(data)
