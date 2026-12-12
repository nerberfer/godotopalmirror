"""Enemy tell sounds for the enemy rework (Drayton, Dec 2026).

    python3 tools/audio/make_enemy_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/enemy/*.wav, peaking at -3 dBFS like the Forge's files.
  scarab_buzz  the Scarab's dive wind-up (WIND_QUICK 0.9 s): wings rev up, the pitch and
               loudness climb to the moment it dives, so you can hear which one is coming.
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


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    _write("scarab_buzz", scarab_buzz())
