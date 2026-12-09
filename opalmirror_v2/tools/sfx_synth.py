#!/usr/bin/env python3
"""Builds Opal Mirror's sound effects into assets/audio/sfx/.

    python3 tools/sfx_synth.py          (needs numpy and scipy)

Sounds are layered the way the Opal Mirror Sound Forge does it: one or two Kenney CC0
recordings (tools/refs/kenney, copied from the Forge), usually slowed for weight, plus a
little synthesis for sub body or air. Then a lowpass, a touch of drive, a light bitcrush
for grit, and a level match. The dungeon reverb is added live on the SFX bus in Godot,
so files are kept dry.

House rules (from playtesting):
  * No sibilance: everything is lowpassed (2-5 kHz), and the bitcrush is filtered after
    crushing, because crushing is what makes fizz. The Kenney blade recordings
    (knifeSlice) are 50% hiss, so they're not used.
  * Nothing bell-like or ringing: no metal, bell, glass or plate recordings, no pure
    sine partials that hang on. Stone is a dull knock with crumbling grit.
  * No peaking: every file peaks at -3 dBFS through a soft limiter; loudness between
    sounds is set in scripts/Audio/sfx.gd.

Each sound gets a few variants (name_1.wav ...). Seeds are fixed, so a re-run gives the
same files.
"""
import os
import numpy as np
from scipy import signal
from scipy.io import wavfile

SR = 44100
HERE = os.path.dirname(os.path.abspath(__file__))
REFS = os.path.join(HERE, "refs", "kenney")
OUT = os.path.join(HERE, "..", "assets", "audio", "sfx")
rng = np.random.default_rng(11)
_cache = {}


# ---------------- recordings ----------------

def ref(name, rate=1.0, start=0.0, length=None):
    """A Kenney recording (e.g. "impact-sounds/footstep_concrete_000"), mono, played at
    `rate` (0.8 = slower and lower, the Forge's "speed")."""
    if name not in _cache:
        sr, x = wavfile.read(os.path.join(REFS, name + ".wav"))
        x = x.astype(np.float64)
        if x.ndim == 2:
            x = x.mean(axis=1)
        x /= 32768.0 if np.max(np.abs(x)) > 1.5 else 1.0
        _cache[name] = x
    x = _cache[name]
    if start > 0.0:
        x = x[int(start * SR):]
    if length is not None:
        x = x[:int(length * SR)]
        x = fade(x, 0.0, min(0.02, length * 0.3))
    if abs(rate - 1.0) > 1e-3:
        n = int(len(x) / rate)
        x = np.interp(np.arange(n) * rate, np.arange(len(x)), x)
    return x


def pick(prefix, count, i):
    return f"{prefix}{i % count:03d}" if "impact-sounds" in prefix else f"{prefix}{i % count}"


# ---------------- synthesis bits ----------------

def t_axis(dur):
    return np.arange(int(dur * SR)) / SR


def noise(n, color="white"):
    w = rng.standard_normal(n)
    if color == "brown":
        w = np.cumsum(w)
        w = signal.sosfilt(signal.butter(1, 20, "highpass", fs=SR, output="sos"), w)
    elif color == "pink":
        w = signal.lfilter([0.049922035, -0.095993537, 0.050612699, -0.004408786],
                           [1, -2.494956002, 2.017265875, -0.522189400], w)
    return w / (np.max(np.abs(w)) + 1e-12)


def filt(x, kind, freq, order=2):
    return signal.sosfilt(signal.butter(order, freq, btype=kind, fs=SR, output="sos"), x)


def sweep_lowpass(x, f0, f1):
    """Lowpass whose cutoff glides from f0 to f1 (the Forge's sweeping filter)."""
    out = np.zeros_like(x)
    blk = 256
    zi = None
    for i in range(0, len(x), blk):
        u = i / max(len(x) - 1, 1)
        fc = f0 * (f1 / f0) ** u
        sos = signal.butter(2, min(fc, SR * 0.45), "lowpass", fs=SR, output="sos")
        if zi is None:
            zi = signal.sosfilt_zi(sos) * 0.0
        out[i:i + blk], zi = signal.sosfilt(sos, x[i:i + blk], zi=zi)
    return out


def sub(dur, f0, f1, tau, glide=0.04):
    """A short sine thump gliding down in pitch: body and weight, no ring (it dies fast)."""
    t = t_axis(dur)
    f = f1 + (f0 - f1) * np.exp(-t / glide)
    x = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)
    return x * (1 - np.exp(-t / 0.002))


def crumble(dur, density=0.3, lp=900):
    """Stone grit: sparse low noise bursts, falling off. Dull, not crackly."""
    t = t_axis(dur)
    n = noise(len(t), "brown") * (rng.random(len(t)) < density)
    n = filt(n, "lowpass", lp) * np.exp(-t / (dur * 0.3))
    return n / (np.max(np.abs(n)) + 1e-12)


def air(dur, f0, f1, f_end, peak_at, q=1.1):
    """Moving air: band-passed noise sweeping up to the fastest point and back down."""
    t = t_axis(dur)
    u = t / dur
    fc = np.where(u < peak_at, f0 + (f1 - f0) * (u / peak_at) ** 1.5,
                  f1 + (f_end - f1) * ((u - peak_at) / (1 - peak_at)))
    w = rng.standard_normal(len(t))
    y = np.zeros(len(t))
    low = band = 0.0
    damp = 1.0 / q
    for i in range(len(t)):
        f = 2.0 * np.sin(np.pi * min(fc[i], SR * 0.2) / SR)
        high = w[i] - low - damp * band
        band += f * high
        low += f * band
        y[i] = band
    env = np.where(u < peak_at, (u / peak_at) ** 2, np.exp(-(u - peak_at) / (1 - peak_at) * 4.0))
    return y * env / (np.max(np.abs(y * env)) + 1e-12)


# ---------------- mixing / mastering ----------------

def place(dst, src, at=0.0, gain=1.0):
    i = int(at * SR)
    n = min(len(src), len(dst) - i)
    if n > 0:
        dst[i:i + n] += src[:n] * gain
    return dst


def fade(x, fin=0.0, fout=0.01):
    x = x.copy()
    if fin > 0:
        n = min(int(fin * SR), len(x))
        x[:n] *= np.linspace(0, 1, n)
    if fout > 0:
        n = min(int(fout * SR), len(x))
        x[-n:] *= np.linspace(1, 0, n)
    return x


def master(x, lp=3000, lp_end=None, drive=0.0, bits=10, down=2, peak=0.7):
    """Forge chain: filter -> drive -> bitcrush, then (our addition) a lowpass after the
    crush to remove its fizz, a high-pass for rumble, and a soft limit to -3 dBFS."""
    x = filt(x, "highpass", 35)
    x = sweep_lowpass(x, lp, lp_end) if lp_end else filt(x, "lowpass", lp)
    x /= np.max(np.abs(x)) + 1e-12
    if drive > 0:
        k = 1.0 + drive * 6.0
        x = np.tanh(x * k) / np.tanh(k)
    if bits:
        held = np.repeat(x[::down], down)[:len(x)] if down > 1 else x
        q = 2 ** (bits - 1)
        x = np.round(held * q) / q
        x = filt(x, "lowpass", min(lp * 1.6, 5500), order=4)   # keep the grit, lose the fizz
    x = fade(x, 0.0, 0.015)
    x /= np.max(np.abs(x)) + 1e-12
    x = np.tanh(x * 1.2) / np.tanh(1.2)                          # soft limit
    return x * peak


def save(name, x):
    os.makedirs(OUT, exist_ok=True)
    data = np.clip(x, -1, 1)
    wavfile.write(os.path.join(OUT, name + ".wav"), SR, (data * 32767).astype(np.int16))


def stereo(x, p0, p1):
    p = np.linspace(p0, p1, len(x))
    a = (p + 1) * np.pi / 4
    return np.stack([x * np.cos(a), x * np.sin(a)], axis=1)


def r(a, b):
    return float(rng.uniform(a, b))


CONC = "impact-sounds/footstep_concrete_"
RPGF = "rpg-audio/footstep0"
SOFTH = "impact-sounds/impactSoft_heavy_"
SOFTM = "impact-sounds/impactSoft_medium_"
PUNCHM = "impact-sounds/impactPunch_medium_"
PUNCHH = "impact-sounds/impactPunch_heavy_"
WOODH = "impact-sounds/impactWood_heavy_"


# ---------------- movement ----------------

def footstep(i):
    x = np.zeros(int(0.3 * SR))
    place(x, ref(pick(CONC, 5, i), r(0.8, 0.9)), 0, 1.0)
    place(x, ref(pick(RPGF, 10, i * 3 + 1), r(0.75, 0.85)), 0.004, 0.45)
    place(x, sub(0.12, 90, 45, 0.03), 0, 0.3)
    return master(x, lp=3000)


def jump(i):
    x = np.zeros(int(0.4 * SR))
    place(x, ref(pick(CONC, 5, i + 2), r(0.85, 0.95)), 0, 0.8)             # push off
    place(x, ref(f"rpg-audio/cloth{2 + i % 2}", r(1.0, 1.1), length=0.3), 0.01, 0.6)
    place(x, sub(0.1, 110, 60, 0.025), 0, 0.2)
    return master(x, lp=2800)


def land_light(i):
    x = np.zeros(int(0.35 * SR))
    place(x, ref(pick(CONC, 5, i), r(0.8, 0.88)), 0, 1.0)
    place(x, ref(pick(CONC, 5, i + 3), r(0.75, 0.85)), r(0.025, 0.045), 0.75)  # second foot
    place(x, ref(pick(RPGF, 10, i * 2), 0.75), 0.005, 0.35)
    place(x, sub(0.15, 85, 40, 0.04), 0, 0.35)
    return master(x, lp=2600)


def land_heavy(i):
    x = np.zeros(int(0.7 * SR))
    place(x, ref(pick(SOFTH, 5, i), r(0.72, 0.8)), 0, 1.0)
    place(x, ref(pick(CONC, 5, i + 1), 0.7), 0, 0.8)
    place(x, ref(pick(CONC, 5, i + 4), 0.75), 0.03, 0.6)
    place(x, ref("rpg-audio/cloth3", 0.8, length=0.35), 0, 0.3)
    place(x, sub(0.3, 65, 30, 0.08), 0, 0.6)
    place(x, crumble(0.45, 0.25, 800), 0.02, 0.22)
    return master(x, lp=2200, drive=0.2)


def meteor_land(i):
    x = np.zeros(int(1.0 * SR))
    place(x, ref(pick(SOFTH, 5, i + 2), r(0.58, 0.64)), 0, 1.0)
    place(x, ref(pick(PUNCHH, 5, i), r(0.62, 0.68)), 0, 0.7)
    place(x, ref(pick(CONC, 5, i), 0.6), 0.01, 0.6)
    place(x, sub(0.5, 55, 24, 0.14, glide=0.06), 0, 0.85)
    place(x, crumble(0.8, 0.3, 700), 0.04, 0.35)
    return master(x, lp=1600, drive=0.3)


def dash(i):
    d = 0.42
    x = np.zeros(int(d * SR))
    place(x, ref("rpg-audio/cloth3", r(1.1, 1.2)), 0, 0.7)
    place(x, air(0.32, 300, r(1100, 1300), 450, 0.3), 0, 0.55)
    place(x, sub(0.25, 60, 110, 0.08, glide=0.1), 0, 0.2)
    return master(x, lp=2300)


def air_jump(i):
    x = np.zeros(int(0.45 * SR))
    place(x, ref("rpg-audio/cloth1", r(1.05, 1.15), length=0.3), 0, 0.6)
    place(x, ref(pick(SOFTM, 5, i), r(0.68, 0.75)), 0, 0.8)                 # a soft whump
    place(x, air(0.25, 250, 800, 300, 0.25), 0, 0.35)
    return master(x, lp=2200)


def wall_jump(i):
    x = np.zeros(int(0.45 * SR))
    place(x, ref(pick(CONC, 5, i + 1), r(0.72, 0.8)), 0, 1.0)              # boot on stone
    place(x, ref(pick(SOFTM, 5, i + 2), r(0.8, 0.88)), 0, 0.6)
    place(x, ref("rpg-audio/cloth2", r(1.0, 1.1), length=0.3), 0.02, 0.4)
    place(x, sub(0.14, 95, 45, 0.035), 0, 0.35)
    return master(x, lp=2600)


def slide(i):
    """A one-shot: the drop into the slide, then gritty scraping that fades out."""
    d = 0.9
    t = t_axis(d)
    x = np.zeros(len(t))
    place(x, ref(pick(CONC, 5, i), 0.8), 0, 0.6)
    place(x, ref("rpg-audio/cloth1", r(0.78, 0.85)), 0, 0.5)
    scrape = filt(noise(len(t), "brown"), "bandpass", [180, 900])
    grain = filt(rng.standard_normal(len(t)), "lowpass", 35)
    grain = 0.55 + 0.45 * np.clip(grain / (np.max(np.abs(grain)) + 1e-12) * 1.8, -1, 1)
    env = (1 - np.exp(-t / 0.03)) * np.clip((d - t) / (d * 0.55), 0, 1) ** 1.5
    place(x, scrape / (np.max(np.abs(scrape)) + 1e-12) * grain * env, 0, 0.7)
    return master(x, lp=1800)


def mantle(i):
    x = np.zeros(int(0.5 * SR))
    place(x, ref("rpg-audio/dropLeather", r(0.85, 0.95)), 0, 0.7)          # hands on the lip
    place(x, ref("rpg-audio/cloth2", r(0.9, 1.0), length=0.3), 0.05, 0.5)
    place(x, ref(pick(CONC, 5, i + 2), 0.8), r(0.17, 0.2), 0.7)             # boot onto the ledge
    return master(x, lp=2600)


def wall_bonk(i):
    """You slam into a wall: a dull body thud on stone, a little grit."""
    x = np.zeros(int(0.55 * SR))
    place(x, ref(pick(PUNCHH, 5, i + 1), r(0.82, 0.9)), 0, 0.8)
    place(x, ref(pick(CONC, 5, i), 0.7), 0, 0.9)
    place(x, ref(pick(WOODH, 3, i), 0.6), 0, 0.35)
    place(x, sub(0.2, 75, 35, 0.05), 0, 0.5)
    place(x, crumble(0.35, 0.2, 700), 0.01, 0.2)
    return master(x, lp=1800, drive=0.25)


# ---------------- combat ----------------

def glance_stone(i):
    """Steel glancing off stone, kept dull: a hard knock and grit, nothing that rings."""
    x = np.zeros(int(0.5 * SR))
    place(x, ref(pick(WOODH, 3, i), r(0.72, 0.8)), 0, 0.8)
    place(x, ref(pick(CONC, 5, i + 2), 0.7), 0, 0.9)
    place(x, ref("rpg-audio/chop", r(0.72, 0.8)), 0, 0.45)
    place(x, sub(0.12, 130, 60, 0.03), 0, 0.35)
    place(x, crumble(0.3, 0.25, 1100), 0.01, 0.3)
    return master(x, lp=2200)


def hit_flesh(i):
    """The Forge's "Sword hit - flesh": punch + chop + sub, filter closing, driven."""
    x = np.zeros(int(0.45 * SR))
    place(x, ref(pick(PUNCHM, 5, i), r(0.76, 0.84)), 0, 1.0)
    place(x, ref("rpg-audio/chop", r(0.66, 0.74)), 0, 0.7)
    place(x, sub(0.25, 110, 40, 0.06), 0, 0.5)
    return master(x, lp=4500, lp_end=1200, drive=0.3, bits=9)


def hit_heavy(i):
    x = np.zeros(int(0.6 * SR))
    place(x, ref(pick(PUNCHH, 5, i), r(0.72, 0.78)), 0, 1.0)
    place(x, ref("rpg-audio/chop", r(0.58, 0.64)), 0, 0.6)
    place(x, ref(pick(SOFTH, 5, i + 1), 0.8), 0, 0.5)
    place(x, sub(0.35, 85, 30, 0.09), 0, 0.6)
    return master(x, lp=3500, lp_end=900, drive=0.35, bits=9)


def hit_crit(i):
    """Sits under a critical hit: a deep boom, no metallic ring."""
    x = np.zeros(int(0.6 * SR))
    place(x, ref(pick(SOFTH, 5, i + 3), r(0.52, 0.58)), 0, 1.0)
    place(x, sub(0.45, 58, 26, 0.12, glide=0.05), 0, 0.8)
    return master(x, lp=900, drive=0.2)


def whoosh(heavy, pan=None):
    d = 0.4 if heavy else 0.3
    x = np.zeros(int(d * SR))
    if heavy:
        place(x, air(d, 160, r(650, 750), 240, 0.6), 0, 1.0)
        place(x, ref("rpg-audio/cloth3", r(0.75, 0.82)), 0.03, 0.4)
        y = master(x, lp=1500, bits=None)
    else:
        place(x, air(d, 260, r(1000, 1200), 420, 0.55), 0, 1.0)
        place(x, ref("rpg-audio/cloth3", r(1.25, 1.35)), 0.02, 0.35)
        y = master(x, lp=2400, bits=None)
    return y if pan is None else stereo(y, pan[0], pan[1])


def spatter(i):
    d = 0.4
    x = np.zeros(int(d * SR))
    times = np.sort(rng.uniform(0.0, 0.3, int(rng.integers(7, 12))))
    for k, at in enumerate(times):
        ln = int(r(0.004, 0.012) * SR)
        f = r(500, 1400)
        tick = filt(rng.standard_normal(ln), "bandpass", [f * 0.6, f * 1.5]) * np.exp(-np.arange(ln) / (ln / 3))
        place(x, tick, at, r(0.3, 1.0) * (1 - k / (len(times) + 2)))
    return master(x, lp=1800, bits=None, peak=0.5)


# ---------------- write everything ----------------

def main():
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".wav"):
            os.remove(os.path.join(OUT, f))
    plan = {
        "footstep": (footstep, 6), "jump": (jump, 3), "land_light": (land_light, 3),
        "land_heavy": (land_heavy, 3), "meteor_land": (meteor_land, 2), "dash": (dash, 3),
        "air_jump": (air_jump, 3), "wall_jump": (wall_jump, 3), "slide": (slide, 2),
        "mantle": (mantle, 2), "wall_bonk": (wall_bonk, 3),
        "glance_stone": (glance_stone, 3), "hit_flesh": (hit_flesh, 5), "hit_heavy": (hit_heavy, 3),
        "hit_crit": (hit_crit, 2), "spatter": (spatter, 3),
    }
    for name, (fn, n) in plan.items():
        for i in range(n):
            save(f"{name}_{i + 1}", fn(i))
    for i in range(3):
        save(f"whoosh_rl_{i + 1}", whoosh(False, (0.8, -0.8)))
        save(f"whoosh_lr_{i + 1}", whoosh(False, (-0.8, 0.8)))
        save(f"whoosh_c_{i + 1}", whoosh(False))
        save(f"whoosh_heavy_{i + 1}", whoosh(True))
    print("wrote", len([f for f in os.listdir(OUT) if f.endswith(".wav")]), "files to", os.path.normpath(OUT))


if __name__ == "__main__":
    main()
