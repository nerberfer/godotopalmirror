"""The Sporemother's sounds (floor 4 boss, Drayton's pick Dec 22 2026: carry her spores and throw them back). Wet, low and breathy, from the
same tools as make_enemy_sfx.py; writes audio/sfx/enemy/:

  mother_drop   umbrella drop wind-up, 1.82 s: skin creaking open, a groan that climbs and cuts off as she lets go at 1.6, then the fall
  mother_line   pod line wind-up, 1.35 s: a breath in, a long gurgling breath out, a bite on the end
  mother_land, mother_ring, mother_sag, mother_swell (0.75 s, bursts at its end), mother_pop, mother_fill
  pod_pop, spore_stick (the game raises it a semitone for each one you carry), spore_tick, spore_overripe, spore_throw, spore_swallow

    python3 tools/audio/make_puffer_boss_sfx.py        (needs numpy and scipy)"""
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


def mother_line():
    t, _, out = axis(1.35)
    rng = np.random.default_rng(32)
    out += 0.6 * breath(t, smooth(t, 0, 0.14) * (1 - smooth(t, 0.17, 0.22)), 0.06 + 0.5 * t, rng)
    a = smooth(t, 0.22, 0.34) * (1 - smooth(t, 1.15, 1.25))
    out += 0.9 * breath(t, a, 0.16 - 0.06 * smooth(t, 0.3, 1.2), rng, 0.75)
    out += 0.6 * _throat(np.interp(t, (0, 0.3, 1.2), (70, 92, 58)), rng) * a
    for k in range(8):                                 # the rows leaving her mouth
        _put(out, 0.32 + 0.1 * k, _drip(230 + 24 * k, 520 + 40 * k, 0.07), 0.4)
    out += 0.7 * breath(t, smooth(t, 1.24, 1.35), 0.3 + 0 * t, rng)
    return _soft(out, 3600, 1)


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


def pod_pop():
    t, _, out = axis(0.28)
    rng = np.random.default_rng(39)
    out += 0.8 * breath(t, np.exp(-t * 32), 0.4 * np.exp(-t * 20) + 0.05, rng) + _sweep(210 * np.exp(-t * 14) + 70) * np.exp(-t * 20)
    _put(out, 0.02, _drip(320, 760, 0.06), 0.4)
    return out * np.minimum(1, t / 0.001)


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
    for f in (mother_drop, mother_line, mother_land, mother_ring, mother_sag, mother_swell, mother_pop, mother_fill, pod_pop, spore_stick, spore_tick,
              spore_overripe, spore_throw, spore_swallow):
        _write(f.__name__, f())
