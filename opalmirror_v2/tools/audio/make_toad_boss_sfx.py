"""The Gulping Mossback's own sounds (the Grotto floors' Toad boss). A toad's voice (make_enemy_sfx.py: knocks from the throat ringing in its
sac), far bigger and lower. Run: python3 make_toad_boss_sfx.py [name ...]

  mossback_gulp    the gulp's wind-up (1.2 s): a long breath drawn down a wet well, and a hum under it, the one that climbs in the reel.
  mossback_regulp  the second gulp's (0.6 s): the same, snatched.
  mossback_dart    a tongue firing dead straight (0.35 s): a deep pop and a crack.
  mossback_caught  it slaps round you (0.4 s).
  mossback_reel    the pull (4.6 s, played from where its top falls on the full light, 0.9 s before the end): swallows that quicken under a hum
                   that climbs an octave and a half, then holds, wavering: now.
  mossback_ripe    the light full (0.5 s): one clear struck note on top of it.
  mossback_smash   your blow in its jaws (0.9 s): a crack of bone, a gong of a throat, a yelp.
  mossback_chomp   the jaws shutting on you, and two chews (1.0 s).    mossback_spit   you, leaving (0.6 s).
  mossback_cheek   the lash's wind-up (1.2 s): a cheek filling, skin creaking tighter and higher like a balloon.
  mossback_lash    the lash (0.7 s): a lip pop and a long whip of air crossing.
  mossback_claw    the claw's wind-up (1.2 s): a low growl, and the arm coming down.
  mossback_strain  the tongue drawn tight while it holds you (2.3 s).
  mossback_lunge   the leaping bite's wind-up (1.2 s): a growl that climbs as it squats back, and a breath drawn.
  mossback_fling   leaving the floor (0.6 s).    mossback_land   landing (0.8 s).
  mossback_hurt_0, _1, mossback_death (2.6 s: it bursts at 2.5, in the model's clip).
"""
import sys

import numpy as np

from make_enemy_sfx import SR, _band, _croak, _drip, _knocks, _norm, _put, _sac, _smash, _soft, _sweep, _write, smooth


def _time(length):
    return np.arange(int(SR * length)) / SR


def _ends(x, t, a=0.01, b=0.04):
    return x * np.minimum(1, t / a) * np.minimum(1, np.maximum(t[-1] - t, 0) / b)


def _voice(rate, size, rng, breath=0.02, press=2.2):
    """The boss's throat: knocks at `rate` a second in a sac of `size` Hz."""
    return np.tanh(press * _norm(_sac(_knocks(rate, rng, 0.2) + rng.standard_normal(rate.size) * breath, size)))


def _hum(f):
    return _sweep(f) + 0.5 * _sweep(2 * f) + 0.28 * _sweep(3.01 * f) + 0.12 * _sweep(5 * f)


HUM = 110.0
def mossback_gulp(length=1.2, seed=201):
    t = _time(length)
    u = t / length
    rng = np.random.default_rng(seed)
    air = _norm(_band(rng.standard_normal(t.size), 0.03 + 0.16 * u ** 1.6, 0.012)) * (0.15 + 0.85 * u ** 1.4)
    gurgle = _voice(9 + 16 * u, 88 + 50 * u, rng) * (0.55 + 0.2 * u)
    out = 0.9 * air + gurgle + 0.5 * _norm(_hum(np.full(t.size, HUM))) * smooth(u, 0.35, 1.0)
    for k in np.arange(0.15, length - 0.12, 0.11):
        _put(out, k, _drip(180 + 160 * k / length, 420 + 300 * k / length, 0.07), 0.3)
    return _ends(out, t, 0.04, 0.02)


def mossback_regulp():
    return mossback_gulp(0.6, 202)


def mossback_dart(length=0.35):
    t = _time(length)
    rng = np.random.default_rng(203)
    out = np.zeros(t.size)
    _put(out, 0, _drip(110, 900, 0.09), 1.2)
    crack = _band(rng.standard_normal(t.size), 0.35, 0.03) * np.exp(-np.maximum(t - 0.05, 0) * 45) * (t > 0.05)
    return _ends(out + 1.5 * crack + 0.5 * _sweep(70 + 90 * np.exp(-t * 30)) * np.exp(-t * 14), t, 0.002)


def mossback_caught(length=0.4):
    t = _time(length)
    rng = np.random.default_rng(204)
    slap = _soft(rng.standard_normal(t.size), 2600) * np.exp(-t * 38)
    peel = _norm(_sac(_knocks(130 - 200 * t, rng, 0.5), 300 + 260 * t)) * np.exp(-t * 9) * 0.5
    return _ends(_norm(slap) + peel + 0.8 * _sweep(120 - 120 * t) * np.exp(-t * 18), t, 0.002)


def mossback_strain(length=2.3):
    """The tongue drawn tight: a wet rope creaking, higher and rougher as it goes. The pull cuts it off."""
    t = _time(length)
    rng = np.random.default_rng(217)
    up = t / length
    ticks = np.clip(np.sin(2 * np.pi * np.cumsum(9 + 17 * up) / SR), 0, 1) ** 3               # it gives in little slips
    creak = np.tanh(2.2 * _sweep(70 + 55 * up + 5 * np.sin(2 * np.pi * 5 * t))) * (0.35 + 0.65 * ticks)
    skin = _norm(_soft(rng.standard_normal(t.size), 1400)) * ticks
    out = (0.8 * creak + 0.35 * skin) * (0.35 + 0.65 * up) * np.clip(t / 0.25, 0, 1)
    return _ends(out, t, 0.01, 0.1)


REEL, TOP = 4.6, 3.7
def mossback_reel(length=REEL):
    t = _time(length)
    u = np.minimum(t / TOP, 1)
    rng = np.random.default_rng(205)
    f = HUM * 2 ** (1.5 * u ** 1.5)
    held = smooth(t, TOP, TOP + 0.05)
    hum = _norm(_hum(f)) * (0.25 + 0.75 * u ** 1.3) * (1 - 0.45 * held * (0.5 + 0.5 * np.sin(2 * np.pi * 11 * t)))
    out = 0.85 * hum + 0.35 * _voice(10 + 26 * u ** 1.5, 95 + 60 * u, rng) * (0.5 + 0.5 * u)
    k = 0.05
    while k < length - 0.25:                                                      # swallows, closer and closer
        p = min(k / TOP, 1.0)
        _put(out, k, _norm(_croak(0.16, 30, 60, 120 + 40 * p, 90, rng, 0.25)), 0.55)
        _put(out, k + 0.05, _drip(160, 420 + 200 * p, 0.08), 0.35)
        k += 0.62 - 0.36 * p
    return _ends(out, t, 0.02, 0.12)


def mossback_ripe(length=0.5):
    t = _time(length)
    f = HUM * 2 ** 2.5
    return _ends(sum(a * np.sin(2 * np.pi * f * k * t) * np.exp(-t * d) for k, a, d in ((1, 1, 7), (2, 0.6, 10), (2.98, 0.35, 14), (5.4, 0.15, 22))), t, 0.003)


def mossback_smash(length=0.9):
    t = _time(length)
    rng = np.random.default_rng(206)
    out = np.zeros(t.size)
    _smash(out, 0.0, 1.0, 95, rng)
    crack = _band(rng.standard_normal(t.size), 0.45, 0.06) * np.exp(-t * 60) * 2.0
    gong = (_sweep(HUM * 2 ** 1.5 * (1 - 0.35 * t)) + 0.5 * _sweep(HUM * 5.9 * (1 - 0.3 * t))) * np.exp(-t * 7) * 0.7
    out += crack + gong
    _put(out, 0.07, _norm(_croak(0.5, 95, 34, 420, 150, rng, 0.35)), 0.9)
    return _ends(out, t, 0.002, 0.1)


def mossback_chomp(length=1.0):
    t = _time(length)
    rng = np.random.default_rng(207)
    out = np.zeros(t.size)
    for at, amp, f in ((0.0, 1.2, 80), (0.34, 0.7, 95), (0.61, 0.75, 90)):         # (the clip's jaws meet at 0.1, 0.44, 0.71; it starts at 0.1)
        _smash(out, at, amp, f, rng)
        _put(out, at + 0.02, _norm(_soft(rng.standard_normal(int(SR * 0.16)), 1400)) * np.exp(-_time(0.16) * 20), amp * 0.8)
        _put(out, at + 0.1, _norm(_croak(0.18, 22, 34, 100, 85, rng, 0.2)), 0.45)
    return _ends(out, t, 0.002, 0.08)


def mossback_spit(length=0.6):
    t = _time(length)
    rng = np.random.default_rng(208)
    out = np.zeros(t.size)
    _put(out, 0, _norm(_croak(0.24, 60, 120, 130, 420, rng, 0.4)), 1.0)
    out += _norm(_band(rng.standard_normal(t.size), 0.08 + 0.2 * np.exp(-t * 9), 0.02)) * np.exp(-t * 7) * 0.9 + _sweep(90 + 60 * np.exp(-t * 20)) * np.exp(-t * 13)
    return _ends(out, t, 0.003, 0.08)


def mossback_cheek(length=1.2):
    t = _time(length)
    u = t / length
    rng = np.random.default_rng(209)
    f = 190 * 2 ** (1.5 * u ** 1.3)
    rub = np.maximum(0, np.sin(2 * np.pi * np.cumsum(13 + 30 * u) / SR)) ** 2                                  # skin creeping over itself
    creak = np.tanh(2.5 * (_sweep(f) + 0.6 * _sweep(1.52 * f) + 0.4 * _sweep(2.7 * f))) * rub
    puff = _norm(_band(rng.standard_normal(t.size), 0.05 + 0.1 * u, 0.02)) * 0.5
    grunt = np.zeros(t.size)
    _put(grunt, 0.02, _norm(_croak(0.3, 26, 40, 110, 95, rng)), 0.8)
    return _ends(_soft(creak, 3200) * (0.3 + 0.7 * u) + puff * (0.4 + 0.6 * u) + grunt, t, 0.01, 0.02)


def mossback_lash(length=0.7):
    t = _time(length)
    rng = np.random.default_rng(210)
    out = np.zeros(t.size)
    _put(out, 0, _drip(140, 1000, 0.08), 1.1)
    hump = np.exp(-((t - 0.37) / 0.13) ** 2)
    whip = _norm(_band(rng.standard_normal(t.size), 0.05 + 0.26 * hump, 0.015)) * (0.15 + hump)
    return _ends(out + 1.3 * whip + 0.35 * _sweep(150 + 170 * hump) * hump, t, 0.002, 0.1)


def mossback_claw(length=1.2):
    t = _time(length)
    u = t / length
    rng = np.random.default_rng(211)
    growl = _voice(17 + 8 * u, 92 - 14 * u, rng, 0.03) * smooth(u, 0, 0.12) * (1 - smooth(u, 0.78, 0.9))
    air = _norm(_band(rng.standard_normal(t.size), 0.05 + 0.2 * smooth(u, 0.8, 1), 0.02)) * smooth(u, 0.8, 1.0)
    return _ends(growl + 0.9 * air, t, 0.02, 0.01)


def mossback_lunge(length=1.2):
    t = _time(length)
    rng = np.random.default_rng(212)
    u = t / length
    growl = _voice(26 + 34 * u ** 2, 96 + 60 * u, rng, 0.05, 3.0) * smooth(t, 0.05, 0.3) * (1 - smooth(t, 1.0, 1.1)) * (0.5 + 0.5 * u)
    creak = _norm(_band(rng.standard_normal(t.size), 0.05 + 0.1 * u, 0.012)) * smooth(u, 0.5, 0.95) * (1 - smooth(t, 1.1, 1.18))      # drawing breath
    return _ends(growl + 0.5 * creak, t, 0.02, 0.02)


def mossback_fling(length=0.6):
    t = _time(length)
    rng = np.random.default_rng(213)
    out = _sweep(60 + 150 * np.exp(-t * 18)) * np.exp(-t * 11) * 1.2 + _norm(_band(rng.standard_normal(t.size), 0.05 + 0.16 * np.sin(np.pi * t / length), 0.015)) * np.sin(np.pi * np.minimum(t / length, 1)) ** 0.7
    _put(out, 0, _norm(_croak(0.3, 60, 90, 200, 330, rng, 0.3)), 0.7)
    return _ends(out, t, 0.003, 0.08)


def mossback_land(length=0.8):
    t = _time(length)
    rng = np.random.default_rng(214)
    out = np.zeros(t.size)
    _smash(out, 0, 1.0, 62, rng)
    out += _norm(_soft(rng.standard_normal(t.size), 900)) * np.exp(-t * 16) * 0.8
    _put(out, 0.05, _norm(_croak(0.3, 40, 26, 130, 85, rng, 0.2)), 0.6)
    return _ends(out, t, 0.002, 0.1)


def _hurt(seed, a, b, ln):
    t = _time(ln + 0.05)
    out = np.zeros(t.size)
    _put(out, 0, _norm(_croak(ln, a, b, 210, 120, np.random.default_rng(seed), 0.25)))
    return _ends(out, t, 0.003)


def mossback_death(length=3.3):
    t = _time(length)
    rng = np.random.default_rng(217)
    out = np.zeros(t.size)
    _put(out, 0.0, _norm(_croak(0.6, 80, 22, 330, 90, rng, 0.35)), 1.0)
    _smash(out, 0.5, 1.0, 60, rng)
    n = int(1.7 * SR)
    u = np.linspace(0, 1, n)
    _put(out, 0.8, _voice(8 + 46 * u ** 2, 80 + 150 * u ** 2, rng) * (0.2 + 0.7 * u ** 1.5) * np.minimum(1, (1 - u) / 0.02), 0.9)
    _smash(out, 2.5, 1.2, 80, rng)
    w = _time(length - 2.5)
    _put(out, 2.5, _norm(_band(rng.standard_normal(w.size), 0.04 + 0.25 * np.exp(-w * 8), 0.015)) * np.exp(-w * 6), 1.3)
    for k in np.arange(2.6, 3.15, 0.06):
        _put(out, k, _drip(rng.uniform(150, 420), rng.uniform(500, 1100), 0.06), 0.35)
    return _ends(out, t, 0.003, 0.15)


SOUNDS = {f.__name__: f for f in (mossback_gulp, mossback_regulp, mossback_dart, mossback_caught, mossback_reel, mossback_ripe, mossback_smash, mossback_chomp,
                                  mossback_spit, mossback_strain, mossback_cheek, mossback_lash, mossback_claw, mossback_lunge, mossback_fling, mossback_land, mossback_death)}
SOUNDS["mossback_hurt_0"] = lambda: _hurt(215, 46, 30, 0.3)
SOUNDS["mossback_hurt_1"] = lambda: _hurt(216, 38, 52, 0.26)


if __name__ == "__main__":
    for name in sys.argv[1:] or SOUNDS:
        _write(name, SOUNDS[name]())
