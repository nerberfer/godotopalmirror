"""The Thorn Hydra's sounds (a Grotto floor boss; the Vine Lasher's, grown up: make_enemy_sfx.py).
Run: python3 make_hydra_sfx.py [name ...]

Each head winds up in its own voice, so a phrase can be heard (all 1.2 s, ending as the strike starts):
  hydra_low     the Plough: a deep trunk creak bending DOWN over soil dragged along = jump (the Vine Lasher's rule).
  hydra_high    the Crest: a creak bending UP into a shrill hiss = duck.
  hydra_fang    the Fang: a seed-pod rattle speeding up, a growl opening under it = dash.
  hydra_wall    both together: ropes hauled taut, thorn after thorn snapping into place, one straight held note = dash.
  hydra_stick   a head driven into the floor (0.8 s).
  hydra_cut     a neck cut through (0.9 s): a wet chop, fibres tearing, a shriek cut off.
  hydra_grow    a head growing back (1.3 s): wet swelling, then a pop as the jaws split.
  hydra_bloom   the bulb falls open (1.8 s): five heavy leaves peeling back, a warm chord opening out.
  hydra_shut    it closes (1.0 s): the leaves dragged up and in, clapping to.
  hydra_part    the curtain of thorns parting round you as you dash through (0.4 s).
  hydra_roar    three throats at once (1.8 s), before the hedge.
  hydra_hedge   thorns bursting up in a ring (1.6 s).
  hydra_hum     the taut neck, sap running up it (2 s, loops): a plucked-string drone, a fifth over it. Something to jump on.
  hydra_snap    it lets go with you on it (1.1 s): a great string twanging, a rush of air, an opal ring.
  hydra_death   (2.6 s) three voices failing one after another, and the whole weight coming down.
"""
import sys

import numpy as np

from make_enemy_sfx import SR, _band, _creak, _norm, _smash, _soft, _sweep, _throat, _write, smooth


def _t(length):
    return np.arange(int(SR * length)) / SR


def _in_out(t, length, a=0.05, b=0.02):
    return np.minimum(1, t / a) * np.minimum(1, (length - t) / b)


def hydra_low(length=1.2):
    t = _t(length); u = t / length
    rng = np.random.default_rng(201)
    creak = _creak(t, 30 - 13 * u, 400 - 260 * u ** 1.2, rng)
    groan = _norm(_throat(92 - 40 * u ** 1.3, rng))
    drag = _norm(_band(rng.standard_normal(t.size), 0.14, 0.015)) * (0.5 + 0.5 * np.sin(2 * np.pi * (4 + 5 * u) * t) ** 2)
    return (0.8 * creak + 0.75 * groan + 0.7 * drag) * (0.3 + 0.7 * u) * _in_out(t, length)


def hydra_high(length=1.2):
    t = _t(length); u = t / length
    rng = np.random.default_rng(202)
    creak = _creak(t, 26 + 44 * u, 420 + 760 * u ** 1.2, rng)
    voice = _norm(_soft(np.tanh(1.6 * _sweep(260 + 420 * u ** 1.5 + 9 * np.sin(2 * np.pi * 23 * t))), 2400))
    hiss = _norm(_band(rng.standard_normal(t.size), 0.12 + 0.45 * u, 0.05)) * u ** 1.4
    return (0.85 * creak + 0.5 * voice * (0.3 + 0.7 * u) + 0.6 * hiss) * (0.3 + 0.7 * u) * _in_out(t, length)


def hydra_fang(length=1.2):
    t = _t(length); u = t / length
    rng = np.random.default_rng(203)
    beat = np.sin(np.pi * (np.cumsum(11 + 44 * u ** 1.5) / SR % 1.0)) ** 6
    rattle = _norm(_band(rng.standard_normal(t.size), 0.28, 0.1) * beat)
    growl = _norm(_throat(74 + 26 * u, rng)) * (0.6 + 0.4 * _sweep(29 + 12 * u))
    gape = _norm(_band(rng.standard_normal(t.size), 0.05 + 0.25 * u ** 2, 0.03)) * u ** 2
    return (0.95 * rattle + 0.8 * growl * (0.25 + 0.75 * u) + 0.4 * gape) * (0.35 + 0.65 * u) * _in_out(t, length)


def hydra_wall(length=1.2):
    t = _t(length); u = t / length
    rng = np.random.default_rng(204)
    ropes = _creak(t, np.full(t.size, 46.0), 300 + 60 * np.sin(2 * np.pi * 3 * t), rng) + 0.7 * _creak(t, np.full(t.size, 33.0), np.full(t.size, 640.0), rng)
    note = _norm(np.tanh(1.8 * (_sweep(np.full(t.size, 146.8)) + 0.7 * _sweep(np.full(t.size, 220.0)) + 0.3 * _sweep(np.full(t.size, 293.7)))))
    x = 0.7 * _norm(ropes) + 0.55 * _soft(note, 2200) * u * (0.8 + 0.2 * _sweep(np.full(t.size, 9.0)))
    for i in range(13):                                  # thorns snapping out, one after another
        at = int((0.1 + 0.078 * i) * SR)
        w = np.arange(max(x.size - at, 0)) / SR
        x[at:] += (0.35 + 0.03 * i) * (np.sin(2 * np.pi * (900 + 90 * (i % 4)) * w) + rng.standard_normal(w.size) * 0.8) * np.exp(-w * 130)
    return x * (0.35 + 0.65 * u) * _in_out(t, length)


def hydra_stick(length=0.8):
    t = _t(length)
    rng = np.random.default_rng(205)
    x = 1.7 * _sweep(105 - 60 * np.minimum(t / 0.16, 1)) * np.exp(-t * 12)
    x += 1.5 * _band(rng.standard_normal(t.size), 0.3, 0.03) * np.exp(-t * 20)
    x += 0.8 * _norm(_band(rng.standard_normal(t.size), 0.1, 0.01)) * np.exp(-t * 6) * (0.6 + 0.4 * rng.random(t.size))
    for f, d in ((640, 60), (1010, 80)):
        x += 0.5 * np.sin(2 * np.pi * f * t) * np.exp(-t * d)
    x += 0.4 * _creak(t, 40 - 25 * t / length, 520 - 200 * t / length, rng) * np.exp(-((t - 0.3) / 0.15) ** 2)
    return x * np.minimum(1, (length - t) / 0.08)


def hydra_cut(length=0.9):
    t = _t(length)
    rng = np.random.default_rng(206)
    chop = 1.6 * _sweep(150 + 300 * np.exp(-t * 60)) * np.exp(-t * 20) + 2.0 * _band(rng.standard_normal(t.size), 0.4, 0.05) * np.exp(-t * 45)
    tear = _creak(t, 170 - 120 * t / length, 900 - 500 * t / length, rng) * np.exp(-((t - 0.13) / 0.1) ** 2)
    shriek = _soft(np.tanh(2 * _sweep(880 - 900 * np.minimum(t, 0.35))), 3000) * np.minimum(1, t / 0.01) * np.clip((0.34 - t) / 0.12, 0, 1)
    wet = _norm(_band(rng.standard_normal(t.size), 0.06 + 0.1 * np.sin(np.pi * t / length), 0.02)) * (0.5 + 0.5 * _sweep(17 - 9 * t)) * np.exp(-((t - 0.45) / 0.22) ** 2)
    return (chop + 0.9 * tear + 0.55 * shriek + 0.8 * wet) * np.minimum(1, (length - t) / 0.08)


def hydra_grow(length=1.3):
    t = _t(length); u = t / length
    rng = np.random.default_rng(207)
    swell = _norm(_band(rng.standard_normal(t.size), 0.04 + 0.12 * u, 0.015)) * (0.5 + 0.5 * _sweep(8 + 16 * u)) * u * (u < 0.8)
    creak = _creak(t, 14 + 40 * u, 260 + 420 * u, rng) * (u < 0.82) * u
    w = np.maximum(t - 0.8 * length, 0)
    pop = (t > 0.8 * length) * (_sweep(300 + 500 * np.exp(-w * 50)) * np.exp(-w * 26) * 1.4 + _band(rng.standard_normal(t.size), 0.4, 0.05) * np.exp(-w * 40))
    return (swell + 0.7 * creak + pop) * _in_out(t, length, 0.08, 0.05)


def _chord(t, notes, rng):
    return sum(_sweep(np.full(t.size, f * d)) for f in notes for d in (0.997, 1.003)) / len(notes)


def hydra_bloom(length=1.8):
    t = _t(length)
    rng = np.random.default_rng(208)
    x = np.zeros(t.size)
    for i, at in enumerate((0.0, 0.1, 0.19, 0.27, 0.36)):
        w = np.maximum(t - at, 0)
        on = t >= at
        x += on * (0.8 * _band(rng.standard_normal(t.size), 0.16, 0.02) * np.exp(-w * 9) + 0.9 * np.sin(2 * np.pi * (96 - 6 * i) * w) * np.exp(-w * 13))
    x = _norm(x) + 0.5 * _creak(t, 60 - 40 * np.minimum(t / 0.6, 1), 700 - 420 * np.minimum(t / 0.6, 1), rng) * np.exp(-((t - 0.2) / 0.2) ** 2)
    k = smooth(t, 0.2, 0.7) * np.exp(-np.maximum(t - 0.7, 0) * 2.2)
    return (x + 0.85 * _soft(_chord(t, (146.8, 220.0, 293.7, 370.0, 440.0), rng), 2600) * k) * np.minimum(1, (length - t) / 0.3)


def hydra_shut(length=1.0):
    t = _t(length); u = t / length
    rng = np.random.default_rng(209)
    drag = _norm(_band(rng.standard_normal(t.size), 0.06 + 0.16 * u, 0.02)) * u * (0.6 + 0.4 * _sweep(12 + 14 * u))
    creak = _creak(t, 24 + 50 * u, 300 + 380 * u, rng) * u
    growl = _norm(_throat(60 + 40 * u, rng)) * u
    return (0.8 * drag + 0.7 * creak + 0.8 * growl) * _in_out(t, length, 0.06, 0.03)


def hydra_part(length=0.4):
    t = _t(length)
    rng = np.random.default_rng(210)
    x = _band(rng.standard_normal(t.size), 0.15 + 0.3 * np.exp(-t * 10), 0.05) * np.exp(-t * 11) * 1.5
    for f, a in ((587.3, 0.35), (880.0, 0.25), (1174.7, 0.12)):
        x += a * np.sin(2 * np.pi * f * t) * np.exp(-t * 10) * np.minimum(1, t / 0.01)
    return x * np.minimum(1, (length - t) / 0.06)


def hydra_roar(length=1.8):
    t = _t(length); u = t / length
    rng = np.random.default_rng(211)
    env = smooth(u, 0.0, 0.25) * (1 - smooth(u, 0.75, 1.0))
    x = np.zeros(t.size)
    for f, at, k in ((70, 0.0, 1.0), (104, 0.12, 0.8), (155, 0.22, 0.6)):
        x += k * _norm(_throat(f * (1 + 0.35 * np.sin(np.pi * np.clip(u * 1.1 - at, 0, 1))), rng)) * (t > at)
    x += 0.7 * _norm(_band(rng.standard_normal(t.size), 0.12 + 0.2 * np.sin(np.pi * u), 0.03)) * (0.7 + 0.3 * _sweep(np.full(t.size, 27.0)))
    return x * env


def hydra_hedge(length=1.6):
    t = _t(length)
    rng = np.random.default_rng(212)
    x = 0.9 * _norm(_band(rng.standard_normal(t.size), 0.08, 0.008)) * smooth(t, 0, 0.1) * np.exp(-np.maximum(t - 0.5, 0) * 3.2)
    x += 0.6 * _creak(t, 90 - 50 * t / length, 380 + 420 * smooth(t, 0, 0.7), rng) * np.exp(-((t - 0.4) / 0.35) ** 2)
    for i in range(15):
        at = 0.04 + 0.052 * i + rng.uniform(0, 0.02)
        w = np.maximum(t - at, 0)
        x += (t > at) * 0.6 * (np.sin(2 * np.pi * rng.uniform(90, 170) * w) * np.exp(-w * 22) + 0.9 * rng.standard_normal(t.size) * np.exp(-w * 150))
    return x * np.minimum(1, (length - t) / 0.3)


def hydra_hum(length=2.0):
    """Loops: every tone fits it a whole number of times."""
    t = _t(length)
    x = np.zeros(t.size)
    for f, a in ((110.0, 1.0), (165.0, 0.7), (220.0, 0.5), (330.0, 0.35), (440.0, 0.2), (660.0, 0.12)):
        x += a * np.sin(2 * np.pi * f * t + f) * (1 + 0.35 * np.sin(2 * np.pi * (round(f / 55) % 4 + 1) * t))
    return np.tanh(0.9 * x) * (0.8 + 0.2 * np.sin(2 * np.pi * 2 * t))


def hydra_snap(length=1.1):
    t = _t(length)
    rng = np.random.default_rng(214)
    f = 110 * (1 + 1.5 * np.exp(-t * 9)) * (1 + 0.05 * np.exp(-t * 5) * np.sin(2 * np.pi * 24 * t))
    twang = sum(_sweep(f * k) * np.exp(-t * (4 + 2 * k)) / k ** 0.7 for k in range(1, 8))
    rush = _norm(_band(rng.standard_normal(t.size), 0.1 + 0.3 * np.sin(np.pi * np.minimum(t / 0.7, 1)), 0.03)) * np.sin(np.pi * np.minimum(t / 0.8, 1))
    ring = sum(a * np.sin(2 * np.pi * g * t) for g, a in ((587.3, 1), (880.0, 0.7), (1174.7, 0.4))) * np.exp(-t * 4) * np.minimum(1, t / 0.02)
    return (_norm(twang) + 0.6 * rush + 0.3 * ring) * np.minimum(1, (length - t) / 0.15)


def hydra_death(length=2.6):
    t = _t(length)
    rng = np.random.default_rng(215)
    x = np.zeros(t.size)
    for f, at, ln in ((150, 0.0, 0.9), (112, 0.3, 1.1), (78, 0.65, 1.4)):
        w = np.clip((t - at) / ln, 0, 1)
        x += _norm(_throat(f * (1.25 - 0.75 * w), rng)) * np.sin(np.pi * w) ** 0.6
    x += 0.4 * _creak(t, 50 - 34 * t / length, 620 - 380 * t / length, rng) * np.exp(-((t - 0.9) / 0.6) ** 2)
    for at, amp, f in ((0.95, 1.0, 80), (1.12, 0.8, 95), (1.4, 1.3, 58)):
        _smash(x, at, amp, f, rng)
    return x * np.minimum(1, (length - t) / 0.4)


SOUNDS = {k: v for k, v in list(globals().items()) if k.startswith('hydra_')}

if __name__ == "__main__":
    for name in sys.argv[1:] or SOUNDS:
        _write(name, SOUNDS[name]())
