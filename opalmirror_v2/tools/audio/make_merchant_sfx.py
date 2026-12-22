"""The merchant's cloak (Dec 22 2026), timed to the clips in tools/models/merchant_rig.py: python3 tools/audio/make_merchant_sfx.py

  merchant_open   a soft gather, then heavy cloth thrown open (it snaps out at 0.72 s), the flasks and blades in the lining
                  swinging together, and a low bowl note from the mirror
  merchant_close  the cloth drawn round again, softer, and the wares settling
"""
import os

import make_enemy_sfx as fx
import numpy as np

fx.OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "audio", "sfx", "world")
SR = fx.SR


def cloth(t, at, rise, fall, rng, fc):
    """A sweep of heavy cloth, loudest at `at`, with the flutter of its folds."""
    env = np.where(t < at, np.exp(-(((t - at) / rise) ** 2)), np.exp(-(t - at) / fall))
    flutter = 1 + 0.45 * np.sin(2 * np.pi * (17 * t + 5 * t * t)) * np.exp(-np.abs(t - at) / 0.25)
    n = rng.normal(0, 1, t.size)
    return (fx._soft(n, fc) - fx._soft(n, fc * 0.12)) * env * flutter


def clink(x, rng, first, last, n, amp):
    """Glass and iron knocking together, low enough not to ring sharp."""
    for at in np.sort(first + (last - first) * rng.random(n) ** 1.6):
        f = rng.choice([620.0, 780.0, 930.0, 1180.0]) * rng.uniform(0.97, 1.03)
        fx._ping(x, at, f, rng.uniform(0.05, 0.12), amp * rng.uniform(0.4, 1.0) * (1 - 0.6 * (at - first) / (last - first)), ((1.0, 1.0), (2.76, 0.4), (5.4, 0.12)))


def merchant_open():
    rng = np.random.default_rng(5)
    t = np.arange(int(2.0 * SR)) / SR
    x = 0.5 * cloth(t, 0.22, 0.12, 0.12, rng, 900) + 2.6 * cloth(t, 0.72, 0.13, 0.13, rng, 2100)
    x += np.where(t > 0.72, np.sin(2 * np.pi * 70 * t) * np.exp(-(t - 0.72) / 0.07), 0) * 0.5
    clink(x, rng, 0.76, 1.6, 11, 0.16)
    fx._ping(x, 0.7, 196.0, 0.5, 0.2)
    fx._ping(x, 0.78, 294.0, 0.45, 0.12)
    return x * (1 - fx.smooth(t, 1.7, 2.0))


def merchant_close():
    rng = np.random.default_rng(8)
    t = np.arange(int(1.3 * SR)) / SR
    x = 1.8 * cloth(t, 0.55, 0.2, 0.16, rng, 1300)
    clink(x, rng, 0.35, 0.85, 6, 0.09)
    return x * (1 - fx.smooth(t, 1.05, 1.3))


if __name__ == "__main__":
    fx._write("merchant_open", merchant_open())
    fx._write("merchant_close", merchant_close())
