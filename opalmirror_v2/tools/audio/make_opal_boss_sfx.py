"""The Opalbuster boss's own sounds (the rest are the Opalbuster's, make_opal_sfx.py).
Run: python3 make_opal_boss_sfx.py

  wall_ring   a crystal wall humming up before its beam (0.95 s): a deep glass bowl swelling, a fifth added as it peaks. The game
              pitches it by the beam's height (AbWallRing.HUMS): low = jump, high = slide.
"""
import numpy as np

from make_enemy_sfx import SR, _norm, _soft, _write


def wall_ring(length=0.95):
    t = np.arange(int(SR * length)) / SR
    u = t / length
    x = np.zeros_like(t)
    for k, a in ((1, 1.0), (2.0, 0.5), (2.99, 0.3), (4.02, 0.16)):
        for d in (-0.7, 0.7):                              # each partial a beating pair: glass, not an organ
            x += a * np.sin(2 * np.pi * (220 * k + d * k) * t)
    x += 0.6 * np.sin(2 * np.pi * 330 * t) * np.clip((u - 0.45) / 0.4, 0, 1)
    trem = 1 - 0.35 * (0.5 + 0.5 * np.sin(2 * np.pi * (6 * t + 9 * t * t))) * u
    return _soft(_norm(x) * trem * (0.1 + 0.9 * u ** 1.4), 2600) * np.minimum(1, t / 0.02) * np.minimum(1, (length - t) / 0.03)


if __name__ == "__main__":
    _write("wall_ring", wall_ring())
