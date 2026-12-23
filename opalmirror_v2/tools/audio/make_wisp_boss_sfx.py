"""The Unbroken Wisp's sounds (floor 6 boss, Drayton's pick Dec 23 2026: break its rings). Deep glass bowls (55 to 660 Hz, soft), like the
Crystal Wisp's: Drayton found the first, high ones of that enemy too sharp. Writes audio/sfx/enemy/:

  ring_low, ring_high, ring_gate   the three wind-ups, 1.4 s, each cut in so that it ends as the ring leaves (AbWispRing): the low ring's
              note bends DOWN (jump), the high one's UP (slide), as every enemy's do; the upright one's stays put and beats faster
  ring_fly    a ring in the air (1.2 s)
  ring_stop   a ring struck still: a big bowl hit and choked. ring_start: one turning again
  ring_spent, wisp_crash (it lands at 0.6 s, the rings after it), wisp_rise

    python3 tools/audio/make_wisp_boss_sfx.py        (needs numpy and scipy)"""
import numpy as np

from make_enemy_sfx import SR, _band, _hum, _norm, _ping, _soft, _write, smooth

BOWL = ((1.0, 1.0), (2.76, 0.32), (5.4, 0.1))


def axis(length):
    t = np.arange(int(SR * length)) / SR
    return t, t / length


def wind(f, beat, seed, lift):
    """A bowl rubbed louder and louder: its note f(u), beating `beat` (from, to) times a second, let go with a rush of air."""
    t, u = axis(1.4)
    rng = np.random.default_rng(seed)
    rate = beat[0] + (beat[1] - beat[0]) * u ** 1.5
    am = 0.62 + 0.38 * np.sin(2 * np.pi * np.cumsum(rate) / SR)
    x = _hum(f(u), t, BOWL) * am * (0.12 + 0.88 * u ** 1.3)
    x += 0.4 * _hum(f(u) * 0.5, t) * u
    x += 1.6 * _band(rng.standard_normal(t.size), 0.04 + lift * u, 0.01) * u ** 1.5 * am
    x += 2.4 * _band(rng.standard_normal(t.size), 0.13, 0.02) * np.exp(-((t - 1.31) / 0.06) ** 2)
    return _soft(x * np.minimum(1, t / 0.04) * np.minimum(1, (1.4 - t) / 0.02), 2400)


def ring_low():
    return wind(lambda u: 210 - 110 * u ** 1.2, (3, 9), 1, 0.03)


def ring_high():
    return wind(lambda u: 220 + 230 * u ** 1.4, (4, 13), 2, 0.12)


def ring_gate():
    a = wind(lambda u: 165 + 0 * u, (2, 20), 3, 0.06)
    t, u = axis(1.4)
    return _soft(_norm(a) + 0.35 * _hum(247.5, t, BOWL) * u ** 2 * np.minimum(1, (1.4 - t) / 0.02), 2400)


def ring_fly():
    t, u = axis(1.2)
    rng = np.random.default_rng(4)
    am = 0.6 + 0.4 * np.sin(2 * np.pi * 13 * t)
    x = (0.5 * _hum(196, t, BOWL) + 1.5 * _band(rng.standard_normal(t.size), 0.09, 0.01)) * am
    return _soft(x * np.minimum(1, t / 0.05) * np.minimum(1, (1.2 - t) / 0.4), 2200)


def ring_stop():
    t, u = axis(1.1)
    rng = np.random.default_rng(5)
    x = 1.2 * np.sin(2 * np.pi * np.cumsum(60 + 60 * np.exp(-t * 18)) / SR) * np.exp(-t * 9)
    for f, a, d in ((131, 1.0, 0.3), (361, 0.6, 0.18), (523, 0.35, 0.12), (660, 0.2, 0.08)):
        _ping(x, 0.0, f, d, a)
    x += 2.2 * _band(rng.standard_normal(t.size), 0.14, 0.02) * np.exp(-t * 26)
    grind = _band(rng.standard_normal(t.size), 0.05, 0.01) * np.exp(-t * 5) * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(26 * np.exp(-t * 3)) / SR))
    return _soft((x + 1.4 * grind) * np.minimum(1, (1.1 - t) / 0.1), 2600)


def ring_start():
    t, u = axis(0.8)
    am = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(3 + 12 * u) / SR)
    x = _hum(120 + 90 * smooth(t, 0, 0.6), t, BOWL) * am * smooth(t, 0, 0.2)
    _ping(x, 0.45, 330, 0.2, 0.6)
    return _soft(x * np.minimum(1, (0.8 - t) / 0.25), 2200)


def ring_spent():
    t, u = axis(1.5)
    rng = np.random.default_rng(6)
    x = _hum(190 - 95 * smooth(t, 0, 1.2), t, BOWL) * (0.6 + 0.4 * np.sin(2 * np.pi * np.cumsum(9 - 6 * u) / SR)) * np.exp(-t * 1.4)
    x += 1.2 * _band(rng.standard_normal(t.size), 0.05, 0.01) * smooth(t, 0.1, 0.5) * (1 - smooth(t, 0.7, 1.4))
    return _soft(x * np.minimum(1, t / 0.05) * np.minimum(1, (1.5 - t) / 0.3), 1800)


def wisp_crash():
    t, u = axis(2.4)
    rng = np.random.default_rng(7)
    x = _hum(260 - 170 * smooth(t, 0.15, 0.6), t, BOWL) * smooth(t, 0, 0.04) * (1 - smooth(t, 0.5, 0.62)) * 0.7
    v = np.maximum(t - 0.6, 0)
    on = t >= 0.6
    x += on * 2.0 * np.sin(2 * np.pi * np.cumsum(42 + 50 * np.exp(-v * 14)) / SR) * np.exp(-v * 6)
    x += on * 3.0 * _band(rng.standard_normal(t.size), 0.12, 0.01) * np.exp(-v * 11)
    for k, f in enumerate((98, 147, 110)):                          # the rings, dropped like great coins: quicker and quicker, then still
        at, gap = 0.66 + 0.07 * k, 0.24 + 0.04 * k
        while gap > 0.03 and at < 2.2:
            _ping(x, at, f * 2.0, 0.12, 0.5 * gap / 0.24)
            _ping(x, at, f * 5.1, 0.05, 0.2 * gap / 0.24)
            at += gap
            gap *= 0.78
    for _ in range(16):
        _ping(x, 0.6 + rng.exponential(0.25), rng.uniform(300, 660), 0.06, rng.uniform(0.08, 0.25))
    return _soft(x * np.minimum(1, (2.4 - t) / 0.2), 2600)


def wisp_rise():
    t, u = axis(1.5)
    x = _hum(82 + 110 * smooth(t, 0.2, 1.2), t, BOWL) * smooth(t, 0, 0.9) * (0.6 + 0.4 * np.sin(2 * np.pi * np.cumsum(2 + 9 * u) / SR))
    for k, f in enumerate((165, 330, 247)):                         # the rings starting, one after another
        _ping(x, 0.4 + 0.3 * k, f, 0.35, 0.8)
    return _soft(x * np.minimum(1, (1.5 - t) / 0.2), 2200)


if __name__ == '__main__':
    for fn in (ring_low, ring_high, ring_gate, ring_fly, ring_stop, ring_start, ring_spent, wisp_crash, wisp_rise):
        _write(fn.__name__, fn())
