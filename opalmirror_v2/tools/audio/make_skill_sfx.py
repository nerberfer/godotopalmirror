"""The skill tree's sounds: a learned path lighting up node by node (Drayton, Dec 23 2026: "they should light up and
make a sound one at a time until they reach the final node. bigger nodes should have unique sounds that feel
satisfying too").

    python3 tools/audio/make_skill_sfx.py [name ...]      (from opalmirror_v2/; no names: all of them)

Writes audio/sfx/ui/skill_*.wav. Everything is in G, the music's key, on notes its scale has (G Bb C D F), so a path
can climb under the music. Struck wood, stone and dark metal, no thin high tones and no glides (Drayton found those
cartoony or arcady before). skill_node is recorded at G2 and played up to two octaves higher (SkillTreeView._play_node).

  skill_node     a small node: a wooden bar with a felt knock
  skill_notable  a singing bowl over a soft thump, root and fifth
  skill_key      a keystone: a stone block dropping home, a low gong and a dark chord swelling out of it
  skill_wild     a Wildcard: a handful of dice, then four struck cups running up
  skill_fusion   two low strikes a third apart, then both ringing together as one chord, crackling
  skill_undo     two damped knocks going down
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio", "sfx", "ui")
TAU = 2 * np.pi
G2 = 97.999
PEAK = 10 ** (-3 / 20)


def note(semis):
    return G2 * 2 ** (semis / 12)


def times(length):
    return np.arange(int(SR * length)) / SR


def struck(t, at, f, partials, amp=1.0, attack=0.002):
    """Resonances (ratio, strength, decay a second) over f, struck at `at`."""
    u = np.clip(t - at, 0, None)
    out = sum(g * np.sin(TAU * f * r * u) * np.exp(-u * d) for r, g, d in partials)
    return amp * out * np.minimum(1.0, u / attack)


def knock(t, at, lo, hi, decay, rng, amp=1.0):
    u = np.clip(t - at, 0, None)
    sos = signal.butter(2, [lo, hi], btype="band", fs=SR, output="sos")
    n = signal.sosfilt(sos, rng.standard_normal(t.size))
    return amp * n / np.std(n) * 0.3 * (t >= at) * np.minimum(1.0, u / 0.001) * np.exp(-u * decay)


def swell(t, at, f, rise, decay, amp=1.0):
    """A dark held tone: two slightly detuned voices of a few soft harmonics, fading in and out."""
    u = np.clip(t - at, 0, None)
    env = (1 - np.exp(-u / rise)) * np.exp(-u * decay)
    out = np.zeros(t.size)
    for det in (0.9975, 1.0025):
        for h, g in ((1, 1.0), (2, 0.35), (3, 0.16), (4, 0.06)):
            out += g * np.sin(TAU * f * det * h * u)
    return amp * out * env


BAR = ((1.0, 1.0, 3.2), (2.0, 0.16, 5.0), (3.93, 0.3, 11.0), (9.2, 0.07, 24.0))                       # a wooden bar
BOWL = ((1.0, 1.0, 2.6), (1.004, 0.6, 2.4), (2.71, 0.4, 4.0), (5.15, 0.14, 7.0))                      # a singing bowl
GONG = ((1.0, 1.0, 1.3), (1.006, 0.7, 1.2), (1.48, 0.45, 1.8), (2.02, 0.5, 2.0), (2.74, 0.3, 2.8), (3.76, 0.16, 4.0))
CUP = ((1.0, 1.0, 6.0), (2.32, 0.35, 9.0), (4.25, 0.1, 16.0))


def skill_node():
    t = times(1.7)
    rng = np.random.default_rng(1)
    return struck(t, 0, G2, BAR, attack=0.004) + knock(t, 0, 180, 800, 55, rng, 0.45)


def skill_notable():
    t = times(1.6)
    rng = np.random.default_rng(2)
    return (struck(t, 0, note(12), BOWL) + struck(t, 0.02, note(19), BOWL, 0.6) + struck(t, 0, note(24), BAR, 0.35)
            + struck(t, 0, 62, ((1, 1, 14),), 0.9) + knock(t, 0, 150, 1100, 45, rng, 0.6))


def skill_key():
    t = times(2.8)
    rng = np.random.default_rng(3)
    stone = struck(t, 0, 46, ((1, 1.0, 9), (1.9, 0.5, 14)), 1.0) + knock(t, 0, 90, 700, 20, rng, 1.5) + knock(t, 0.055, 300, 1800, 38, rng, 0.5)
    chord = sum(swell(t, 0.05, note(s), 0.16, 1.5, a) for s, a in ((12, 0.6), (19, 0.5), (24, 0.42), (27, 0.32)))
    return stone + struck(t, 0.02, G2, GONG, 0.6) + struck(t, 0.02, note(12), BOWL, 0.8) + chord


def skill_wild():
    t = times(2.2)
    rng = np.random.default_rng(4)
    dice = sum(knock(t, a, 500, 2600, 70, rng, g) for a, g in ((0, 0.8), (0.045, 0.5), (0.08, 0.7), (0.125, 0.45), (0.15, 0.35)))
    run = sum(struck(t, 0.1 + 0.085 * i, note(s), CUP, 0.6 + 0.1 * i) for i, s in enumerate((12, 19, 22, 24)))
    return (dice + run + struck(t, 0.355, note(12), BOWL, 0.8) + struck(t, 0.355, note(31), BOWL, 0.25)
            + struck(t, 0.355, 55, ((1, 1, 10),), 1.1) + struck(t, 0, 70, ((1, 1, 20),), 0.6))


def skill_fusion():
    t = times(2.6)
    rng = np.random.default_rng(5)
    two = struck(t, 0, note(15), BOWL, 0.7) + struck(t, 0.17, note(19), BOWL, 0.7)
    two += knock(t, 0, 150, 900, 40, rng, 0.6) + knock(t, 0.17, 150, 900, 40, rng, 0.6)
    one = sum(swell(t, 0.36, note(s), 0.06, 1.7, a) for s, a in ((0, 0.4), (12, 0.45), (15, 0.28), (19, 0.28)))
    one += struck(t, 0.36, G2, GONG, 0.7) + struck(t, 0.36, 49, ((1, 1, 8),), 0.9) + knock(t, 0.36, 100, 900, 22, rng, 1.0)
    grains = (rng.random(t.size) < 220 / SR * np.exp(-np.clip(t - 0.36, 0, None) * 3.0) * (t > 0.36)) * rng.standard_normal(t.size)
    crackle = signal.sosfilt(signal.butter(2, [700, 3200], btype="band", fs=SR, output="sos"), grains)
    return two + one + crackle * 1.6


def skill_undo():
    t = times(0.5)
    rng = np.random.default_rng(6)
    damped = tuple((r, g, d * 5.0) for r, g, d in BAR)
    return (struck(t, 0, note(19), damped, 0.8) + struck(t, 0.085, note(12), damped, 1.0)
            + knock(t, 0, 150, 700, 60, rng, 0.35) + knock(t, 0.085, 120, 550, 50, rng, 0.45))


SOUNDS = {f.__name__: f for f in (skill_node, skill_notable, skill_key, skill_wild, skill_fusion, skill_undo)}


def save(name, x):
    x = x * np.minimum(1.0, (x.size - np.arange(x.size)) / (0.06 * SR))      # no click at the end
    x = np.tanh(1.1 * x / np.max(np.abs(x)))
    x = x / np.max(np.abs(x)) * PEAK
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())


if __name__ == "__main__":
    for n in sys.argv[1:] or SOUNDS:
        save(n, SOUNDS[n]())
        print(n)
