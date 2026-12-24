"""The dune bowl's sliding sand (Dec 22 2026), a quiet loop: python3 tools/audio/make_sand_flow.py

  sand_flow   a dry hiss with a low rush under it, swelling slowly. It joins up with itself (its import loops it).
"""
import os

import make_enemy_sfx as fx
import numpy as np

fx.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "audio", "sfx", "world")
SR = fx.SR
LONG, JOIN = 7.0, 1.0


def main():
    rng = np.random.default_rng(22)
    n = int((LONG + JOIN) * SR)
    t = np.arange(n) / SR
    white = rng.normal(0, 1, n)
    hiss = fx._soft(white, 5200.0) - fx._soft(white, 1500.0)
    low = fx._soft(rng.normal(0, 1, n), 420.0)
    grains = fx._soft(rng.normal(0, 1, n) * (rng.random(n) < 0.004), 3800.0)
    x = hiss * (0.5 + 0.16 * np.sin(2 * np.pi * t * 2 / LONG)) + low * 2.2 * (0.7 + 0.3 * np.sin(2 * np.pi * t * 3 / LONG + 1.0)) + grains * 3.0
    j = int(JOIN * SR)                            # the end fades over into the start, evenly loud
    k = np.linspace(0, np.pi / 2, j)
    x[:j] = x[:j] * np.sin(k) + x[-j:] * np.cos(k)
    fx._write("sand_flow", x[:-j])


if __name__ == "__main__":
    main()
