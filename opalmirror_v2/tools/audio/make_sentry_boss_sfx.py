"""The Unblinking Sentry's own sounds (the sandstone floors' boss; the rest it shares with the Sand Sentry, make_enemy_sfx.py).
Run: python3 make_sentry_boss_sfx.py [name ...]

  eye_call_high/mid/low   an eye blazing up in the call before a volley (0.34 s): one stone-bell note each, a fifth apart,
                          so the order can be heard as a little tune: high = slide, middle = dash, low = jump.
  eye_wind_high/mid/low   the same eye winding up its shot (1.3 s, played from its end back): the call's note swelling, bending UP
                          for the high arc and DOWN for the floor arc (the Vine Lasher's rule), straight for the bolt.
  eye_strain    an eye you dodged, straining half shut (0.35 s): a wet squeeze and a creak.
  eye_shut      an eye shut for good (0.6 s): stone lids clapping to over a cut-off shriek.
  eye_open      an eye flying open again (0.5 s): a sticky crack and a rising gasp.
  eye_sweep_charge  the tower wringing itself round (2.0 s): stone grinding on stone, climbing, under a choir of its three notes.
  eye_sweep     its stare turning like a lighthouse (6.5 s, stopped when it ends): a low roar that throbs.
  sentry_draw   it draws in air for the gust (1.6 s): a wide hoarse breath, rising and tightening to nothing just before it lets go.
  sentry_gust   the gust (1.3 s): a deep thump and a wall of air tearing past.
  sentry_wind   the wind after it (3.0 s, loops): airy gusts over a low hollow tone, under the eyes' own notes.
  sentry_blinded    all eyes shut (1.4 s): a long groan falling off, then blocks dropping.
"""
import sys

import numpy as np

from make_enemy_sfx import SR, _band, _norm, _smash, _soft, _sweep, _throat, _write, smooth

NOTE = {"high": 587.3, "mid": 392.0, "low": 196.0}
BEND = {"high": 1.5, "mid": 1.0, "low": 0.62}


def _time(length):
    return np.arange(int(SR * length)) / SR


def _bell(f, t):
    """A struck stone bowl; f may move."""
    f = np.broadcast_to(f, t.shape)
    return sum(a * _sweep(f * k) for k, a in ((1, 1.0), (2.01, 0.45), (2.98, 0.28), (5.4, 0.1)))


def eye_call(which, length=0.34):
    t = _time(length)
    rng = np.random.default_rng(101)
    f = NOTE[which]
    x = _norm(_bell(f, t)) * np.exp(-t * 9) + 0.25 * _band(rng.standard_normal(t.size), 0.35, 0.05) * np.exp(-t * 60)
    if which == "low":                      # laptop speakers lose the bottom: a knock carries it
        x += 0.5 * np.sin(2 * np.pi * 98 * t) * np.exp(-t * 14)
    return x * np.minimum(1, t / 0.004) * np.minimum(1, (length - t) / 0.05)


def eye_wind(which, length=1.3):
    t = _time(length)
    u = t / length
    rng = np.random.default_rng(102)
    f = NOTE[which] * BEND[which] ** (u ** 2)
    trem = 1 - 0.4 * smooth(u, 0.55, 0.8) * (0.5 + 0.5 * _sweep(10 + 16 * u))
    hiss = _band(rng.standard_normal(t.size), 0.06 + 0.22 * u ** 2, 0.03)
    x = _norm(np.tanh(1.4 * _bell(f, t))) * trem + 0.7 * hiss * u
    return x * (0.12 + 0.88 * u ** 1.6) * np.minimum(1, t / 0.05) * np.minimum(1, (length - t) / 0.02)


def eye_strain(length=0.35):
    t = _time(length)
    rng = np.random.default_rng(103)
    squeeze = _band(rng.standard_normal(t.size), 0.05 + 0.2 * np.sin(np.pi * t / length), 0.02) * (0.6 + 0.4 * _sweep(34 + 60 * t))
    creak = _norm(_throat(210 + 260 * t / length, rng))
    return (0.9 * _norm(squeeze) + 0.8 * creak) * np.minimum(1, t / 0.012) * np.exp(-t * 6) * np.minimum(1, (length - t) / 0.05)


def eye_shut(length=0.6):
    t = _time(length)
    rng = np.random.default_rng(104)
    shriek = np.tanh(2 * _sweep(980 - 2600 * t * (t < 0.12) - 312 * (t >= 0.12))) * np.minimum(1, t / 0.005) * np.clip((0.12 - t) / 0.04, 0, 1)
    x = _soft(shriek, 3200) * 0.6
    for at, amp, f in ((0.09, 1.0, 175), (0.13, 0.7, 120)):
        _smash(x, at, amp, f, rng)
    return x * np.minimum(1, (length - t) / 0.08)


def eye_open(length=0.5):
    t = _time(length)
    rng = np.random.default_rng(105)
    crack = _band(rng.standard_normal(t.size), 0.4, 0.05) * (np.exp(-t * 70) + 0.7 * np.exp(-np.maximum(t - 0.05, 0) * 80) * (t > 0.05))
    gasp = _band(rng.standard_normal(t.size), 0.06 + 0.3 * t / length, 0.03) * np.minimum(1, t / 0.12) * np.exp(-t * 4)
    voice = _norm(_throat(120 + 300 * (t / length) ** 0.7, rng)) * np.minimum(1, t / 0.05) * np.exp(-t * 6)
    return (1.4 * crack + 1.2 * gasp + 0.7 * voice) * np.minimum(1, (length - t) / 0.06)


def eye_sweep_charge(length=2.0):
    t = _time(length)
    u = t / length
    rng = np.random.default_rng(106)
    grind = _band(rng.standard_normal(t.size), 0.05 + 0.12 * u, 0.012) * (0.55 + 0.45 * _sweep(9 + 26 * u ** 1.5))
    choir = sum(_bell(NOTE[n] / 2 * (1 + 0.5 * u ** 2), t) for n in NOTE)
    groan = _norm(_throat(52 + 40 * u, rng))
    x = 1.1 * _norm(grind) + 0.55 * _norm(choir) * u ** 1.5 + 0.7 * groan
    return x * (0.15 + 0.85 * u ** 1.3) * np.minimum(1, t / 0.08) * np.minimum(1, (length - t) / 0.03)


def eye_sweep(length=6.5):
    t = _time(length)
    rng = np.random.default_rng(107)
    throb = 0.7 + 0.3 * np.sin(2 * np.pi * 4.6 * t)
    roar = _norm(np.tanh(2 * (_sweep(np.full_like(t, 98.0)) + 0.6 * _sweep(np.full_like(t, 147.7)) + 0.4 * _sweep(np.full_like(t, 233.0)))))
    sear = _norm(_band(rng.standard_normal(t.size), 0.14, 0.02))
    return _soft((0.6 * roar + 0.7 * sear) * throb, 3200) * np.minimum(1, t / 0.12) * np.minimum(1, (length - t) / 0.5)


def sentry_blinded(length=1.4):
    t = _time(length)
    rng = np.random.default_rng(108)
    x = 0.9 * _norm(_throat(150 - 95 * np.clip(t / 0.9, 0, 1), rng)) * np.minimum(1, t / 0.03) * np.clip((1.1 - t) / 0.6, 0, 1)
    for at, amp, f in ((0.5, 0.9, 82), (0.6, 0.6, 118), (0.74, 0.45, 140)):       # the slump clip's landing
        _smash(x, at, amp, f, rng)
    return x * np.minimum(1, (length - t) / 0.2)


def sentry_draw(length=1.6):
    t = _time(length)
    u = t / length
    rng = np.random.default_rng(109)
    breath = _norm(_band(rng.standard_normal(t.size), 0.05 + 0.3 * u ** 1.4, 0.02))
    rasp = _norm(_throat(70 + 120 * u ** 1.5, rng)) * (0.6 + 0.4 * _sweep(13 + 12 * u))
    return (1.0 * breath + 0.55 * rasp) * u ** 0.8 * np.minimum(1, t / 0.1) * np.clip((length - 0.05 - t) / 0.08, 0, 1)


def sentry_gust(length=1.3):
    t = _time(length)
    rng = np.random.default_rng(110)
    thump = np.sin(2 * np.pi * (95 * t - 38 * t * t)) * np.exp(-t * 9)
    air = _norm(_band(rng.standard_normal(t.size), 0.05 + 0.4 * np.exp(-t * 3.5), 0.012)) * np.minimum(1, t / 0.02) * np.exp(-t * 2.4)
    roar = _norm(_throat(120 - 50 * t / length, rng)) * np.minimum(1, t / 0.02) * np.exp(-t * 4)
    return (1.1 * thump + 1.0 * air + 0.7 * roar) * np.minimum(1, (length - t) / 0.2)


def sentry_wind(length=3.0):
    """Loops: its last third of a second is faded into its first."""
    n, lap = int(SR * length), int(SR * 0.35)
    t = np.arange(n + lap) / SR
    rng = np.random.default_rng(111)
    gusts = 0.65 + 0.2 * np.sin(2 * np.pi * t * 2 / length) + 0.15 * np.sin(2 * np.pi * t * 5 / length + 1)
    air = _norm(_band(rng.standard_normal(t.size), 0.07 + 0.09 * gusts, 0.02)) * gusts
    hollow = _norm(_soft(rng.standard_normal(t.size) * 1.0, 260))
    x = air + 0.5 * hollow * gusts
    k = np.linspace(0, 1, lap)
    x[:lap] = x[:lap] * np.sqrt(k) + x[n:] * np.sqrt(1 - k)
    return x[:n]


SOUNDS = {**{f"eye_call_{n}": (lambda n=n: eye_call(n)) for n in NOTE}, **{f"eye_wind_{n}": (lambda n=n: eye_wind(n)) for n in NOTE},
          "eye_strain": eye_strain, "eye_shut": eye_shut, "eye_open": eye_open, "eye_sweep_charge": eye_sweep_charge, "eye_sweep": eye_sweep,
          "sentry_draw": sentry_draw, "sentry_gust": sentry_gust, "sentry_wind": sentry_wind, "sentry_blinded": sentry_blinded}


if __name__ == "__main__":
    for name in sys.argv[1:] or SOUNDS:
        _write(name, SOUNDS[name]())
