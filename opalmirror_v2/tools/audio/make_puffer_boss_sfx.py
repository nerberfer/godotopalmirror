"""The Sporemother's sounds (floor 4 boss, Drayton's pick Dec 22 2026: carry her spores and throw them back). Wet, low and breathy, from the
same tools as make_enemy_sfx.py; writes audio/sfx/enemy/:

  mother_drop   umbrella drop wind-up, 1.82 s: skin creaking open, a groan that climbs and cuts off as she lets go at 1.6, then the fall
  mother_cap    the cap's wind-up, 1.1 s to the throw: it climbs and whirrs. cap_whirr as it flies, cap_break
  mother_wave   the floor thorns' wind-up, 1.1 s to the slam: it sinks and crackles. mother_wave_go as they leave
  mother_land, mother_ring, mother_sag, mother_swell (0.75 s, bursts at its end), mother_pop, mother_fill
  spore_stick (the game raises it a semitone for each one you carry), spore_tick, spore_overripe, spore_throw, spore_swallow

    python3 tools/audio/make_puffer_boss_sfx.py [name ...]        (needs numpy and scipy)"""
import sys

import numpy as np

from make_enemy_sfx import SR, _band, _drip, _norm, _put, _soft, _sweep, _throat, _write, smooth


def axis(length):
    t = np.arange(int(SR * length)) / SR
    return t, t / length, np.zeros_like(t)


def breath(t, env, lo, rng, wet=0.0):
    """Air through a big throat: noise in a band that follows `lo`, broken into a gurgle by `wet`."""
    x = _band(rng.standard_normal(t.size), lo, 0.012)
    g = 1 - wet * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(19 + 9 * np.sin(2 * np.pi * 1.7 * t)) / SR))
    return _norm(x) * env * g


def bubbles(out, a, b, n, rng, amp, f=(140, 520)):
    for _ in range(n):
        f0 = rng.uniform(*f)
        _put(out, rng.uniform(a, b), _drip(f0, f0 * rng.uniform(1.6, 2.6), rng.uniform(0.03, 0.09)), amp * rng.uniform(0.4, 1))


def splat(out, at, amp, f, rng):
    """Something wet and heavy hitting the floor."""
    i = int(at * SR)
    u = np.arange(out.size - i) / SR
    out[i:] += amp * (_sweep(f * (0.45 + 0.55 * np.exp(-u * 14))) * np.exp(-u * 9)
                      + 0.8 * _norm(_band(rng.standard_normal(u.size), 0.25 * np.exp(-u * 8) + 0.03, 0.02)) * np.exp(-u * 13))


def mother_drop():
    t, _, out = axis(1.82)
    rng = np.random.default_rng(31)
    creak = _throat(38 + 55 * smooth(t, 0.2, 1.6) ** 1.4, rng) * (0.25 + 0.75 * smooth(t, 0.1, 1.5))
    out += 0.8 * creak * (1 - smooth(t, 1.56, 1.62)) * smooth(t, 0, 0.15)
    out += 0.45 * breath(t, smooth(t, 0.25, 0.8) * (1 - smooth(t, 1.0, 1.5)), 0.07 + 0.1 * smooth(t, 0.3, 0.9), rng)       # the umbrella filling
    out += 0.9 * breath(t, smooth(t, 1.58, 1.8), 0.05 + 0.3 * smooth(t, 1.6, 1.82), rng)                                   # the fall
    bubbles(out, 0.1, 1.4, 12, rng, 0.2)
    return _soft(out, 3600, 1)


def _chop(t, hz, rng, dark=0.2):
    """Something wide turning: air cut `hz` times a second (an array), a low thud in each cut."""
    ph = np.cumsum(hz) / SR
    k = 0.5 + 0.5 * np.cos(2 * np.pi * ph)
    return breath(t, k ** 3, dark + 0.25 * k, rng) + 0.5 * _sweep(70 + 2.2 * hz + 30 * k) * k ** 2


def mother_cap():
    """1.1 s, thrown at its end: a high creak of growing flesh, and the cap turning faster and faster over her."""
    t, u, out = axis(1.25)
    rng = np.random.default_rng(51)
    on = 1 - smooth(t, 1.1, 1.22)
    out += 0.8 * _chop(t, 4 + 20 * smooth(t, 0.1, 1.1) ** 1.5, rng) * smooth(t, 0.1, 0.8) * on
    out += 0.4 * _throat(120 + 170 * smooth(t, 0.0, 1.0) ** 1.5, rng) * smooth(t, 0, 0.1) * (1 - smooth(t, 0.7, 1.05))
    out += 0.35 * _sweep(300 + 560 * smooth(t, 0.2, 1.1) ** 2) * smooth(t, 0.4, 1.05) * on                    # climbing: it goes high
    out += 0.7 * breath(t, np.exp(-((t - 1.12) / 0.05) ** 2), 0.4 + 0 * t, rng)
    return _soft(out, 5200, 1)


def cap_whirr():
    """The cap in the air."""
    t, _, out = axis(1.7)
    rng = np.random.default_rng(52)
    out += _chop(t, 23 + 0 * t, rng, 0.25) * smooth(t, 0, 0.05) * (1 - smooth(t, 1.1, 1.7))
    out += 0.16 * _sweep(620 + 25 * np.sin(2 * np.pi * 23 * t)) * smooth(t, 0, 0.1) * (1 - smooth(t, 0.9, 1.6))
    return out


def cap_break():
    t, _, out = axis(0.6)
    rng = np.random.default_rng(53)
    splat(out, 0.0, 0.8, 150, rng)
    for k in range(7):                                 # tough flesh tearing
        _put(out, 0.01 + 0.035 * k, _norm(rng.standard_normal(500)) * np.exp(-np.arange(500) / 90), 0.4 * (1 - k / 9))
    bubbles(out, 0.05, 0.4, 8, rng, 0.3)
    return _soft(out, 4600, 1)


def mother_wave():
    """1.1 s, slammed down at its end: a gulp down, a growl sinking as she draws up, and the floor starting to crackle."""
    t, _, out = axis(1.25)
    rng = np.random.default_rng(54)
    on = 1 - smooth(t, 1.0, 1.1)
    out += 0.9 * _throat(96 - 52 * smooth(t, 0.05, 1.0), rng) * smooth(t, 0, 0.12) * on                       # sinking: it goes low
    out += 0.5 * _sweep(74 - 30 * smooth(t, 0.1, 1.0)) * smooth(t, 0.1, 0.6) * on
    for k in range(16):
        x = 0.35 + 0.72 * (k / 16) ** 0.7
        _put(out, x, _norm(rng.standard_normal(420)) * np.exp(-np.arange(420) / 60), 0.1 + 0.25 * k / 16)
    out += 0.6 * breath(t, smooth(t, 0.95, 1.1) * (1 - smooth(t, 1.1, 1.2)), 0.2 + 0 * t, rng)
    return _soft(out, 3400, 1)


def mother_wave_go():
    """The slap of all her tentacles, and thorns tearing off through the floor."""
    t, _, out = axis(1.0)
    rng = np.random.default_rng(55)
    splat(out, 0.0, 1.0, 88, rng)
    for k in range(26):
        x = 0.03 + 0.032 * k
        _put(out, x, _norm(rng.standard_normal(700)) * np.exp(-np.arange(700) / 110), 0.5 * (1 - k / 30))
        _put(out, x, _drip(90 + rng.uniform(0, 50), 230 + 8 * k, 0.05), 0.35 * (1 - k / 30))
    return _soft(out, 4200, 1)


def mother_land():
    t, _, out = axis(1.0)
    rng = np.random.default_rng(33)
    splat(out, 0.0, 1.0, 78, rng)
    out += 0.4 * _throat(80 - 30 * t, rng) * np.exp(-t * 6)
    bubbles(out, 0.05, 0.6, 12, rng, 0.25)
    return out


def mother_ring():
    t, _, out = axis(0.9)
    rng = np.random.default_rng(34)
    splat(out, 0.0, 0.7, 95, rng)
    for k in range(14):                                # the mushrooms coming up one after another
        _put(out, 0.02 + 0.045 * k, _drip(130 + rng.uniform(0, 60), 330 + 14 * k, 0.07), 0.55 * (1 - k / 18))
    return out + 0.3 * breath(t, np.exp(-t * 4), 0.1 + 0 * t, rng)


def mother_sag():
    t, _, out = axis(4.0)
    rng = np.random.default_rng(35)
    out += 0.7 * _throat(74 * np.exp(-t * 0.9) + 26, rng) * smooth(t, 0, 0.08) * np.exp(-t * 2.6)
    splat(out, 0.6, 0.4, 70, rng)
    u = np.maximum(t - 0.7, 0)                         # panting, as the clip does
    s = np.sin(2 * np.pi * (1.75 * u - 0.09 * u * u)) * np.minimum(u / 0.3, 1)
    out += 0.5 * breath(t, np.maximum(-s, 0) ** 1.5, 0.09 + 0 * t, rng, 0.4) * (1 - 0.2 * u)
    out += 0.3 * breath(t, np.maximum(s, 0) ** 1.5, 0.2 + 0 * t, rng) * (1 - 0.2 * u)
    return out * (1 - smooth(t, 3.6, 4.0))


def mother_swell():
    t, u, out = axis(0.75)
    rng = np.random.default_rng(36)
    throb = 0.55 + 0.45 * np.sin(2 * np.pi * (5 * t + 6 * t * t))
    out += _throat(60 + 130 * u ** 2, rng) * (0.3 + 0.7 * u) * throb
    out += 0.35 * _sweep(240 + 520 * u ** 2) * u ** 2 * throb                                        # the skin drum tight
    bubbles(out, 0.05, 0.7, 14, rng, 0.35)
    return out * smooth(t, 0, 0.03) * (1 - smooth(t, 0.735, 0.75))


def mother_pop():
    t, _, out = axis(1.7)
    rng = np.random.default_rng(37)
    splat(out, 0.0, 1.0, 120, rng)
    out += 0.8 * breath(t, np.exp(-t * 5), 0.45 * np.exp(-t * 4) + 0.04, rng)
    out += 0.45 * breath(t, smooth(t, 0.05, 0.12) * (1 - smooth(t, 0.15, 1.5)), 0.2 - 0.1 * t, rng, 0.6)    # the air going out of her
    splat(out, 0.4, 0.7, 62, rng)
    bubbles(out, 0.02, 1.1, 26, rng, 0.35, (180, 760))
    return out


def mother_fill():
    t, u, out = axis(1.3)
    rng = np.random.default_rng(38)
    pull = np.abs(np.sin(np.pi * np.minimum(t / 0.29, 3))) ** 0.7 * (t < 0.87)
    out += 0.7 * breath(t, pull * (0.5 + 0.5 * u), 0.06 + 0.12 * u, rng, 0.3)
    a = smooth(t, 0.76, 0.86) * (1 - smooth(t, 1.05, 1.3))
    return _soft(out + 0.9 * _throat(110 - 45 * smooth(t, 0.8, 1.3), rng) * a + 0.4 * breath(t, a, 0.2 + 0 * t, rng, 0.7), 3600, 1)



def spore_stick():
    t, _, out = axis(0.22)
    out += _sweep(330 - 110 * np.exp(-t * 60)) * np.exp(-t * 17) + 0.35 * _sweep(660 - 200 * np.exp(-t * 60)) * np.exp(-t * 26)
    out += 0.35 * breath(t, np.exp(-t * 60), 0.3 + 0 * t, np.random.default_rng(40))
    return out * np.minimum(1, t / 0.002)


def spore_tick():
    t, _, out = axis(0.09)
    return (_sweep(440 + 0 * t) * np.exp(-t * 60) + 0.5 * _sweep(180 + 0 * t) * np.exp(-t * 40)) * np.minimum(1, t / 0.001)


def spore_overripe():
    t, _, out = axis(0.9)
    rng = np.random.default_rng(41)
    for k in range(5):
        splat(out, 0.035 * k, 0.6, 150 - 12 * k, rng)
    out += 0.5 * breath(t, np.exp(-t * 4), 0.15 + 0 * t, rng, 0.5)
    return out


def spore_throw():
    t, _, out = axis(0.4)
    rng = np.random.default_rng(42)
    out += breath(t, smooth(t, 0, 0.06) * np.exp(-t * 10), 0.35 * np.exp(-t * 5) + 0.03, rng)
    _put(out, 0.0, _drip(160, 420, 0.1), 0.7)
    return out


def spore_swallow():
    t, _, out = axis(0.3)
    rng = np.random.default_rng(43)
    out += _sweep(120 + 90 * np.exp(-t * 25)) * np.exp(-t * 13) + 0.5 * breath(t, np.exp(-t * 35), 0.15 + 0 * t, rng)
    _put(out, 0.05, _drip(200, 480, 0.09), 0.5)
    return out * np.minimum(1, t / 0.002)


if __name__ == "__main__":
    ALL = (mother_drop, mother_cap, cap_whirr, cap_break, mother_wave, mother_wave_go, mother_land, mother_ring, mother_sag, mother_swell, mother_pop,
           mother_fill, spore_stick, spore_tick, spore_overripe, spore_throw, spore_swallow)
    for f in ALL:
        if len(sys.argv) < 2 or f.__name__ in sys.argv[1:]:
            _write(f.__name__, f())
