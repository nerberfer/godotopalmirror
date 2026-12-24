"""The workbench (Dec 23 2026): python3 tools/audio/make_workbench_sfx.py

  workbench_make  two hammer taps on the bench, then the status taking hold: a low shimmer that rises and settles
"""
import os

import make_enemy_sfx as fx
import numpy as np

fx.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "audio", "sfx", "world")
SR = fx.SR


def workbench_make():
    rng = np.random.default_rng(4)
    t = np.arange(int(1.7 * SR)) / SR
    x = np.zeros(t.size)
    for at, f, amp in ((0.0, 540.0, 0.45), (0.17, 610.0, 0.6)):
        x += np.where(t >= at, np.sin(2 * np.pi * 110 * (t - at)) * np.exp(-(t - at) / 0.045), 0) * amp * 1.4
        hit = fx._soft(rng.normal(0, 1, t.size), 1600) * np.where(t >= at, np.exp(-(t - at) / 0.018), 0)
        x += hit * amp * 2.0
        fx._ping(x, at, f, 0.1, amp * 0.4, ((1.0, 1.0), (2.76, 0.4)))
    for i, f in enumerate((294.0, 392.0, 440.0, 587.0)):
        fx._ping(x, 0.3 + 0.07 * i, f, 0.42, 0.24 - 0.03 * i)
    return x * (1 - fx.smooth(t, 1.35, 1.7))


if __name__ == "__main__":
    fx._write("workbench_make", workbench_make())
