"""Enemy tell sounds for the enemy rework (Drayton, Dec 2026).

    python3 tools/audio/make_enemy_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/enemy/*.wav, peaking at -3 dBFS like the Forge's files.
  scarab_buzz  the Scarab's dive wind-up (WIND_QUICK 0.9 s): wings rev up, the pitch and
               loudness climb to the moment it dives, so you can hear which one is coming.
  sand_blast   the Sand Sentry's Sandblast (WIND_STD 1.2 s wind-up, then the blast): a hiss of
               sand that climbs and thickens, then a hard, gritty burst.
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


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    _write("scarab_buzz", scarab_buzz())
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
