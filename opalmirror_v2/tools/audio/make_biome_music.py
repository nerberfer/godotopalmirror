"""Music 2.1: per-biome pieces in sections (Dec 22 2026). Placeholder material for Sandstone Halls.

    python3 tools/audio/make_biome_music.py [out_dir]       # default audio/music/v21/sandstone
    python3 tools/audio/make_biome_music.py combo [out_dir] # only the combo stems, beside the rest

Plan: project doc "music-2.1-plan". Synth-first after the Witch Bolt research (one hybrid synth,
few characterful voices, long drones, space): a morphing wavetable pad, a plucked string model,
a filtered saw lead, a sub drone and soft synth hand drums. No orchestral samples.

Tuned against three Witch Bolt tracks (Amaymon: Gatekeeper, The Hidden Counsel, Watchtower;
measured Dec 22 2026, notes in the project doc): about 70% of their energy sits under 150 Hz
(a D1/D2 sub and a slow bass pulse), almost nothing above 1 kHz (95% rolloff 430-585 Hz), very
few onsets (0.2-0.4 a second), 14-17 dB between quiet and loud passages, sections that enter
and drop out whole, D minor with both C and C# (an A major turn).

Sandstone Halls: D minor (aeolian, C# on the A chord), 70 bpm, dark and low.
  explore  24 bars, slow harmony (Dm, Bb, Gm, A, six bars each), as five synced stems:
           x_base (sub drone, dark pads; the Gm block thins to drone alone), x_motif (sparse
           muted plucks), and three flow layers that sustained movement brings in: x_flow1 (the
           bass pulse), x_flow2 (a slow muted arpeggio), x_flow3 (muffled low drums)
  fight    8 bars, one chord a bar, as two synced stems: f_base (pad, bass ostinato, drums) and
           f_flow (a lead figure and heavier drums, from movement in the fight)
  combo    16 bars (the fight's chords twice) as six stems the player's combo brings in over the fight:
           c_hand (hand drum), c_low (low string), c_arp (plucked arpeggio), c_war (war drums),
           c_horn (a horn line), c_choir. Each is set by loudness against f_base (COMBO_DB)
  resolve  2 bars, fight back to Dm, played once when a fight ends
  stingers mirror (the exit mirror wakes), chest, vault; ornament notes (finishers, Encore)
Loops are seamless (tails folded onto the start), stems share one gain so the game sums them,
and section.json tells the game the tempo, bar length and chords.
"""
import os, sys, json, subprocess, tempfile, wave
import numpy as np
from scipy.signal import lfilter, oaconvolve

SR = 44100
BPM = 70.0
BEAT = 60.0 / BPM
BAR = 4 * BEAT
rng = np.random.default_rng(21)
SCALE = [2, 4, 5, 7, 9, 10, 0]                     # D aeolian pitch classes (C# only on A)
TOP = 2400                                          # master lowpass: the references are dark


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)


# ---------------- DSP ----------------

def fft_filter(x, lo=None, hi=None, order=2):
    f = np.fft.rfftfreq(x.shape[-1], 1 / SR)
    g = np.ones_like(f)
    if hi:
        g /= np.sqrt(1 + (f / hi) ** (2 * order))
    if lo:
        g *= 1 - 1 / np.sqrt(1 + (f / lo) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x, axis=-1) * g, x.shape[-1], axis=-1)


def biquad_lp(fc, q=0.7):
    w = 2 * np.pi * min(fc, SR * 0.45) / SR
    c, s = np.cos(w), np.sin(w)
    a = s / (2 * q)
    b = np.array([(1 - c) / 2, 1 - c, (1 - c) / 2])
    aa = np.array([1 + a, -2 * c, 1 - a])
    return b / aa[0], aa / aa[0]


def tv_lowpass(x, fc, q=0.7, block=512):
    y = np.empty_like(x)
    zi = np.zeros(2)
    for i in range(0, len(x), block):
        b, a = biquad_lp(float(fc[min(i, len(fc) - 1)]), q)
        y[i:i + block], zi = lfilter(b, a, x[i:i + block], zi=zi)
    return y


def saw(freq, n, phase=0.0):
    dt = np.broadcast_to(np.asarray(freq, float) / SR, (n,))
    t = (phase + np.cumsum(dt) - dt[0]) % 1.0
    y = 2 * t - 1
    m = t < dt
    x = t[m] / dt[m]
    y[m] -= x + x - x * x - 1
    m = t > 1 - dt
    x = (t[m] - 1) / dt[m]
    y[m] -= x * x + x + x + 1
    return y


def env(n, a, r, hold, curve=2.0):
    t = np.arange(n) / SR
    e = (1 - np.cos(np.pi * np.clip(t / max(a, 1e-4), 0, 1))) / 2
    return e * (1 - np.clip((t - hold) / max(r, 1e-4), 0, 1)) ** curve


def reverb_ir(seconds, t60_low, t60_high, pre=0.03):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = np.zeros((2, n + int(pre * SR)))
    for c in range(2):
        noise = rng.normal(0, 1, n)
        body = fft_filter(noise, hi=1500) * np.exp(-6.9 * t / t60_low) \
            + fft_filter(noise, lo=1500) * np.exp(-6.9 * t / t60_high) * 0.5
        ir[c, int(pre * SR):] = body * np.clip(t / 0.06, 0, 1)
    return ir / np.sqrt(np.sum(ir ** 2) / 2)


IR = None


def space(x, wet, length):
    """Stereo reverb send; the tail stays in the buffer (folded later for loops)."""
    global IR
    if IR is None:
        IR = reverb_ir(5.0, 4.5, 1.6)
    w = np.stack([oaconvolve(x.mean(0), IR[c])[:x.shape[1]] for c in range(2)])
    low = fft_filter(w, hi=200, order=4)
    w = w - low + low.mean(0)                      # the tail stays mono under 200 Hz: no hollow sub
    return x + w * wet


class Track:
    """A stereo buffer `length` s long with `tail` s of overrun, folded onto the start for loops."""

    def __init__(self, length, tail=8.0):
        self.L = int(round(length * SR))
        self.buf = np.zeros((2, self.L + int(tail * SR)))

    def put(self, sig, t, pan=0.0, gain=1.0):
        s = int(round(t * SR)) % self.L
        a = (pan + 1) * np.pi / 4
        e = min(self.buf.shape[1], s + len(sig))
        self.buf[0, s:e] += sig[:e - s] * np.cos(a) * gain
        self.buf[1, s:e] += sig[:e - s] * np.sin(a) * gain

    def loop(self):
        out = self.buf[:, :self.L].copy()
        tail = self.buf[:, self.L:]
        k = min(tail.shape[1], self.L)
        out[:, :k] += tail[:, :k]
        return out

    def once(self):
        return self.buf


# ---------------- voices (synth-first) ----------------

def pad_note(m, dur, bright=0.5, a=2.5, r=3.5):
    """A morphing wavetable-like pad: additive partials whose spectral tilt and a moving formant
    drift over the note, two voices a few cents apart."""
    n = int((dur + r) * SR)
    t = np.arange(n) / SR
    f = mtof(m)
    out = np.zeros(n)
    morph = 0.5 + 0.5 * np.sin(2 * np.pi * t / (dur + r) + rng.uniform(0, 6))
    centre = 2.0 + 5.0 * morph * bright
    for v, det in enumerate((-4, 4)):
        fv = f * 2 ** (det / 1200)
        for k in range(1, 26):
            if fv * k > 2600:
                break
            amp = np.exp(-k / (1.2 + 4 * bright)) * (0.6 + 0.4 * np.exp(-((k - centre) ** 2) / 6))
            out += amp * np.sin(2 * np.pi * fv * k * t + rng.uniform(0, 6))
    return out * env(n, a, r, dur) * 0.25


def pluck(m, dur=2.5, bright=0.5, damp=0.996):
    """Plucked string model (Karplus-Strong), tuned exactly by resampling."""
    f = mtof(m)
    P = max(2, int(round(SR / f)))
    n = int(dur * SR * (P * f / SR)) + P + 2
    y = np.zeros(n)
    exc = rng.uniform(-1, 1, P * 4)
    y[:P] = fft_filter(exc, hi=500 + 4000 * bright)[:P]
    for i in range(P + 1, n, P):
        e = min(i + P, n)
        y[i:e] = damp * 0.5 * (y[i - P:e - P] + y[i - P - 1:e - P - 1])
    ratio = P * f / SR
    out = np.interp(np.arange(int(n / ratio)) * ratio, np.arange(n), y)[:int(dur * SR)]
    out = np.pad(out, (0, max(0, int(dur * SR) - len(out))))
    t = np.arange(len(out)) / SR
    return out / (np.max(np.abs(out)) + 1e-9) * np.clip((dur - t) / 0.3, 0, 1)


def lead_note(m, dur, cutoff=1400, vib=0.004):
    n = int((dur + 0.6) * SR)
    t = np.arange(n) / SR
    fm = mtof(m) * (1 + vib * np.sin(2 * np.pi * 5.0 * t) * np.clip((t - 0.3) / 0.6, 0, 1))
    y = 0.6 * saw(fm, n, rng.random()) + 0.4 * saw(fm * 1.003, n, rng.random())
    y = tv_lowpass(y, np.full(n, cutoff) * (0.6 + 0.4 * np.clip(t / 0.15, 0, 1)), 0.9)
    return y * env(n, 0.08, 0.5, dur) * 0.5


def drum(f0, f1, decay, noise, lp, n=None):
    n = n or int((decay * 5 + 0.05) * SR)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.03)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay)
    skin = fft_filter(rng.normal(0, 1, n), hi=lp) * np.exp(-t / 0.03) * noise
    return (body + skin) * np.clip(t / 0.002, 0, 1)


def bass_note(m, dur, cutoff=320, sub=0.6):
    """The pulse voice: a soft saw and a sine an octave down, lowpassed, a slow swell and a long
    decay. Its harmonics carry it on small speakers; the sub gives the references' weight."""
    n = int((dur + 1.2) * SR)
    t = np.arange(n) / SR
    f = mtof(m)
    y = 0.55 * saw(f, n, rng.random()) + 0.45 * saw(f * 1.004, n, rng.random()) + sub * np.sin(2 * np.pi * f / 2 * t)
    y = tv_lowpass(y, cutoff * (0.55 + 0.45 * np.exp(-t / 0.5)), 0.8)
    return y * env(n, 0.04, 1.2, dur, 1.5) * 0.9


def sub_drone(m, n, length):
    """A held root at sub and bass octaves, the lowpass breathing twice a loop."""
    t = np.arange(n) / SR
    f = mtof(m)
    y = 0.7 * np.sin(2 * np.pi * f / 2 * t) + 0.45 * np.sin(2 * np.pi * f * t) \
        + 0.25 * saw(f * 1.002, n) + 0.18 * saw(mtof(m + 7) * 0.998, n)
    return tv_lowpass(y, 180 + 110 * (0.5 + 0.5 * np.sin(2 * np.pi * t * 2 / length)), 0.8)


# ---------------- Sandstone Halls ----------------

# explore: six bars each (bass root for the pulse, pad voicing low and close)
EXPLORE = [("Dm", 38, [50, 57, 62, 65]), ("Bb", 34, [46, 53, 58, 62]),
           ("Gm", 31, [43, 50, 55, 58]), ("A", 33, [45, 52, 57, 61])]
X_BARS_PER_CHORD = 6
THIN_BLOCK = 2                       # the Gm block drops the pads: drone and motif alone
# fight: one chord a bar
FIGHT = [("Dm", 38), ("Dm", 38), ("Bb", 34), ("A", 33), ("Dm", 38), ("Gm", 31), ("Bb", 34), ("A", 33)]
CHORD_PCS = {"Dm": [2, 5, 9], "Bb": [10, 2, 5], "Gm": [7, 10, 2], "A": [9, 1, 4], "C": [0, 4, 7]}


def chord_tones(name, lo, hi):
    return [m for m in range(lo, hi + 1) if m % 12 in CHORD_PCS[name]]


def explore_stems():
    length = len(EXPLORE) * X_BARS_PER_CHORD * BAR
    st = {k: Track(length) for k in ["x_base", "x_motif", "x_flow1", "x_flow2", "x_flow3"]}
    n = int((length + 6) * SR)
    st["x_base"].put(sub_drone(38, n, length) * 0.42, 0.0)
    for i, (name, root, voicing) in enumerate(EXPLORE):
        t0 = i * X_BARS_PER_CHORD * BAR
        dur = X_BARS_PER_CHORD * BAR
        if i == THIN_BLOCK:
            # a held fifth high over the drone instead of the chord: the quiet passage
            st["x_base"].put(pad_note(62, dur, bright=0.1, a=4.0, r=4.0), t0, pan=-0.3, gain=0.22)
            st["x_base"].put(pad_note(69, dur, bright=0.1, a=5.0, r=4.0), t0 + 1.5, pan=0.3, gain=0.16)
            continue
        for k, m in enumerate(voicing):
            st["x_base"].put(pad_note(m, dur, bright=0.22, a=3.0, r=4.0), t0 - 1.0, pan=-0.6 + 0.4 * k, gain=0.5)
    # motif: a few muted plucks, two bars of notes then four of space
    motif = [(0, 0), (1.5, 2), (3.0, 1), (5.0, 2), (6.5, 0)]
    for i, (name, root, voicing) in enumerate(EXPLORE):
        tones = chord_tones(name, 57, 74)
        t0 = i * X_BARS_PER_CHORD * BAR + BAR
        for k, (beat, idx) in enumerate(motif):
            m = tones[min(idx + (i % 2), len(tones) - 1)]
            st["x_motif"].put(pluck(m, 3.5, 0.18, 0.997), t0 + beat * BEAT, pan=0.3 * np.sin(k), gain=0.6 - 0.05 * k)
    for b in range(len(EXPLORE) * X_BARS_PER_CHORD):
        name, root, _ = EXPLORE[b // X_BARS_PER_CHORD]
        t0 = b * BAR
        # flow 1: the bass pulse (root long on 1, octave short on the and of 3), the references' core
        st["x_flow1"].put(bass_note(root, 2.0 * BEAT), t0, gain=0.7)
        st["x_flow1"].put(bass_note(root + 12, 0.8 * BEAT, 260, 0.2), t0 + 2.5 * BEAT, gain=0.4)
        # flow 2: a slow muted arpeggio, quarter notes up the chord, dark
        tones = chord_tones(name, 55, 72)
        for q, j in enumerate([0, 1, 2, 1] if b % 2 == 0 else [0, 2, 3, 2]):
            st["x_flow2"].put(pluck(tones[j % len(tones)], 1.6, 0.12, 0.995), t0 + q * BEAT,
                              pan=0.45 * np.sin(q + b), gain=0.4 if q else 0.5)
        # flow 3: muffled low drums only, a heartbeat figure
        for beat, f0, v in [(0, 85, 1.0), (0.5, 85, 0.45), (2, 110, 0.6), (3.5, 95, 0.4)]:
            st["x_flow3"].put(drum(f0, f0 * 0.62, 0.28, 0.15, 350) * v, t0 + beat * BEAT + rng.normal(0, 0.004),
                              pan=-0.15 if f0 < 100 else 0.2)
    sends = {"x_base": 0.5, "x_motif": 0.65, "x_flow1": 0.25, "x_flow2": 0.5, "x_flow3": 0.3}
    out = {}
    for k, tr in st.items():
        tr.buf = space(tr.buf, sends[k], length)
        out[k] = tr.loop()
    return out, length


def fight_stems():
    length = len(FIGHT) * BAR
    st = {"f_base": Track(length), "f_flow": Track(length)}
    n = int((length + 6) * SR)
    st["f_base"].put(sub_drone(38, n, length) * 0.3, 0.0)
    for b, (name, root) in enumerate(FIGHT):
        t0 = b * BAR
        for k, m in enumerate(chord_tones(name, 50, 66)[:4]):
            st["f_base"].put(pad_note(m, BAR, bright=0.3, a=0.5, r=1.2), t0, pan=-0.5 + 0.33 * k, gain=0.4)
        # the pulse doubles up: root on 1 and 2.5, octave on 2, fifth on 3.5
        for beat, iv, d, v in [(0, 0, 1.2, 1.0), (1.5, 0, 0.4, 0.6), (2, 12, 0.4, 0.5), (2.5, 0, 0.8, 0.8), (3.5, 7, 0.4, 0.55)]:
            st["f_base"].put(bass_note(root + iv, d * BEAT, 380, 0.5 if iv == 0 else 0.15) * v, t0 + beat * BEAT)
        for beat, kind, v in [(0, "kick", 1.0), (1, "low", 0.5), (2, "kick", 0.8), (2.5, "low", 0.45), (3, "low", 0.6)]:
            d = drum(75, 42, 0.35, 0.1, 300) if kind == "kick" else drum(105, 66, 0.25, 0.15, 450)
            st["f_base"].put(d * v, t0 + beat * BEAT + rng.normal(0, 0.003), pan=-0.1)
        # flow in a fight: a low saw lead figure, muted, and a second drum line
        tones = chord_tones(name, 57, 72)
        for k, (beat, j, dur) in enumerate([(0, 2, 0.9), (1, 1, 0.45), (1.5, 0, 0.45), (2, 1, 1.4), (3.5, 3, 0.45)]):
            st["f_flow"].put(lead_note(tones[min(j + b % 2, len(tones) - 1)], dur * BEAT, 850), t0 + beat * BEAT, pan=0.2, gain=0.6)
        for e in range(8):
            if e % 2:
                st["f_flow"].put(drum(130, 90, 0.12, 0.2, 600) * 0.35, t0 + e * BEAT / 2, pan=0.3)
            elif e % 4 == 2:
                st["f_flow"].put(drum(90, 55, 0.22, 0.15, 400) * 0.7, t0 + e * BEAT / 2, pan=-0.3)
    out = {}
    for k, tr in st.items():
        tr.buf = space(tr.buf, 0.35, length)
        out[k] = tr.loop()
    return out, length


# the combo's stems: loudness (A-weighted RMS) against the fight's f_base, in dB. Together they should lift the
# fight without burying enemy cues; the top is opener than the rest of the piece so they are heard
COMBO_DB = {"c_hand": -5, "c_low": 0, "c_arp": 0, "c_war": -5, "c_horn": 0, "c_choir": -1}
COMBO_TOP = 3800


def choir_note(m, dur, a=0.7, r=1.6):
    """Voices on "ah": saws through formants, a few singers a little apart."""
    n = int((dur + r) * SR)
    t = np.arange(n) / SR
    y = np.zeros(n)
    for det in (-9, -3, 4, 10):
        vib = 1 + 0.004 * np.sin(2 * np.pi * rng.uniform(4.6, 5.6) * t + rng.uniform(0, 6))
        y += saw(mtof(m) * 2 ** (det / 1200) * vib, n, rng.random())
    out = sum(fft_filter(y, lo=f / 1.18, hi=f * 1.18, order=2) * g for f, g in [(640, 1.0), (1080, 0.6), (2500, 0.2)])
    return (out + 0.25 * fft_filter(y, hi=500)) * env(n, a, r, dur) * 0.3


def combo_stems():
    chords = FIGHT * 2
    length = len(chords) * BAR
    st = {k: Track(length) for k in COMBO_DB}
    # the horn's line, a phrase over eight bars, answered higher the second time: (beat, chord tone, beats)
    horn = [[(0, 2, 3), (3, 3, 1)], [(0, 2, 2), (2, 1, 2)], [(0, 1, 3), (3, 2, 1)], [(0, 1, 4)],
            [(0, 2, 2), (2, 3, 2)], [(0, 3, 3), (3, 2, 1)], [(0, 2, 2), (2, 1, 2)], [(0, 1, 3.5)]]
    for b, (name, root) in enumerate(chords):
        t0 = b * BAR
        second = b >= len(FIGHT)
        last = b % 4 == 3
        # hand drum: running eighths with a lilt, low on 1 and the and of 2, a run into every fifth bar
        for e in range(8):
            low = e in (0, 3)
            v = [1.0, 0.35, 0.55, 0.85, 0.4, 0.6, 0.7, 0.45][e]
            d = drum(150, 98, 0.16, 0.25, 900) if low else drum(265, 205, 0.07, 0.6, 2600)
            st["c_hand"].put(d * v, t0 + e * BEAT / 2 + rng.normal(0, 0.004), pan=-0.2 if low else 0.25)
        if last:
            for e in (6.5, 7.5):
                st["c_hand"].put(drum(265, 205, 0.07, 0.6, 2600) * 0.5, t0 + e * BEAT / 2, pan=0.35)
        # low string: galloping eighths on the root, up to the fifth and octave
        for e, iv in enumerate([0, 0, 12, 0, 0, 7, 12, 7 if not last else 11 if name == "A" else 10]):
            m = root + 12 + iv
            if m % 12 not in SCALE and m % 12 not in CHORD_PCS[name]:
                m = root + 12
            st["c_low"].put(pluck(m, 1.0, 0.35, 0.994) * (1.0 if e % 4 == 0 else 0.65), t0 + e * BEAT / 2, pan=-0.12)
        # arpeggio: eighths over an octave and a half, turning round every other bar
        tones = chord_tones(name, 62, 82)
        order = [0, 1, 2, 3, 4, 3, 2, 1] if b % 2 == 0 else [4, 3, 2, 1, 2, 3, 4, 5]
        for e, j in enumerate(order):
            st["c_arp"].put(pluck(tones[min(j, len(tones) - 1)], 1.8, 0.4, 0.996) * (0.8 if e % 2 else 1.0),
                            t0 + e * BEAT / 2, pan=0.5 * np.sin(e * 0.8 + b), gain=0.5)
        # war drums: heavy on 1 and 3 with a skin crack on 2 and 4, a roll into every fifth bar
        for beat, kind, v in [(0, 0, 1.0), (0.75, 0, 0.45), (1, 1, 0.8), (2, 0, 0.9), (2.5, 0, 0.55), (3, 1, 0.85)]:
            d = drum(92, 48, 0.4, 0.35, 700) if kind == 0 else drum(190, 120, 0.13, 1.1, 2200)
            st["c_war"].put(d * v, t0 + beat * BEAT + rng.normal(0, 0.003), pan=0.1 if kind else -0.1)
        if last:
            for q in range(4):
                st["c_war"].put(drum(140, 85, 0.18, 0.5, 1100) * (0.35 + 0.15 * q), t0 + (3 + q / 4) * BEAT, pan=-0.4 + 0.25 * q)
        # horn: long tones a fifth apart from the arpeggio's register
        tones = chord_tones(name, 53, 77)
        for beat, j, dur in horn[b % 8]:
            m = tones[min(j + (1 if second else 0), len(tones) - 1)]
            st["c_horn"].put(lead_note(m, dur * BEAT * 0.92, 1500, 0.003), t0 + beat * BEAT, pan=-0.25, gain=0.6)
            st["c_horn"].put(lead_note(m - 12, dur * BEAT * 0.92, 900, 0.002), t0 + beat * BEAT, pan=0.2, gain=0.35)
        # choir: the chord held, opening out in the second half
        for k, m in enumerate(chord_tones(name, 57, 74)[:4 if second else 3]):
            st["c_choir"].put(choir_note(m, BAR * 0.95), t0, pan=-0.6 + 0.4 * k)
    out = {}
    for k, tr in st.items():
        tr.buf = space(tr.buf, {"c_hand": 0.2, "c_low": 0.2, "c_arp": 0.4, "c_war": 0.35}.get(k, 0.5), length)
        out[k] = fft_filter(tr.loop(), lo=35, hi=COMBO_TOP)
    return out, length


def a_rms(x):
    """A-weighted RMS in dB: raw levels hear low sounds louder than ears do."""
    f = np.maximum(np.fft.rfftfreq(x.shape[-1], 1 / SR), 1e-3) ** 2
    w = 12194 ** 2 * f ** 2 / ((f + 20.6 ** 2) * np.sqrt((f + 107.7 ** 2) * (f + 737.9 ** 2)) * (f + 12194 ** 2)) * 1.2589
    y = np.fft.irfft(np.fft.rfft(x, axis=-1) * w, x.shape[-1], axis=-1)
    return 20 * np.log10(np.sqrt(np.mean(y ** 2)) + 1e-12)


def read_ogg(path):
    raw = subprocess.run(["ffmpeg", "-v", "error", "-i", path, "-f", "f32le", "-ac", "2", "-ar", str(SR), "-"], capture_output=True, check=True).stdout
    return np.frombuffer(raw, np.float32).reshape(-1, 2).T.astype(float)


def write_combo(out):
    ref = a_rms(read_ogg(f"{out}/f_base.ogg"))
    st, length = combo_stems()
    for k, x in st.items():
        y = x * 10 ** ((ref + COMBO_DB[k] - a_rms(x)) / 20)
        ogg(f"{out}/{k}.ogg", y)
        print(k, "peak %.2f" % np.abs(y).max(), "rms %.1f" % (20 * np.log10(np.sqrt(np.mean(y ** 2)))))
    data = json.load(open(f"{out}/section.json"))
    data["combo"] = dict(length=length, bars=len(FIGHT) * 2, stems=list(st))
    json.dump(data, open(f"{out}/section.json", "w"), indent=1)


def resolve_clip():
    """Two bars from the fight back home: A to Dm, a pad swell, a plucked fall, one low drum."""
    tr = Track(2 * BAR, tail=6.0)
    for k, m in enumerate(chord_tones("A", 52, 64)[:3]):
        tr.put(pad_note(m, BAR, 0.25, 0.2, 1.0), 0, pan=-0.4 + 0.4 * k, gain=0.45)
    tr.put(bass_note(33, BAR * 0.9), 0)
    for k, m in enumerate(chord_tones("Dm", 50, 65)[:4]):
        tr.put(pad_note(m, BAR * 1.5, 0.2, 0.6, 3.0), BAR, pan=-0.5 + 0.33 * k, gain=0.45)
    tr.put(bass_note(38, BAR * 1.5), BAR)
    for k, m in enumerate([69, 67, 65, 64, 62, 61]):
        tr.put(pluck(m, 2.5, 0.2), k * BEAT * 0.5, pan=0.3, gain=0.5)
    tr.put(drum(75, 42, 0.5, 0.1, 300), BAR, gain=0.9)
    tr.buf = space(tr.buf, 0.5, 2 * BAR)
    return tr.once()


def stingers():
    out = {}
    # the mirror wakes: a low swell rising into a plucked Dm chord over the sub
    tr = Track(5.0, tail=6.0)
    for k, m in enumerate([50, 57, 62, 65, 69]):
        tr.put(pad_note(m, 2.0, 0.3, 1.6, 2.5), 0, pan=-0.6 + 0.3 * k, gain=0.35)
        tr.put(pluck(m + 12, 3.5, 0.22), 1.8 + k * 0.08, pan=-0.5 + 0.25 * k, gain=0.35)
    tr.put(bass_note(38, 3.0), 1.8, gain=0.8)
    tr.buf = space(tr.buf, 0.6, 5.0)
    out["mirror"] = tr.once()
    # chest: a quick plucked rise
    tr = Track(3.0, tail=4.0)
    for k, m in enumerate([62, 65, 69, 74]):
        tr.put(pluck(m, 2.2, 0.22), k * 0.09, pan=-0.3 + 0.2 * k, gain=0.5)
    tr.buf = space(tr.buf, 0.5, 3.0)
    out["chest"] = tr.once()
    # vault: lower and longer, the leading tone C# into D over a held bass
    tr = Track(4.0, tail=5.0)
    for k, m in enumerate([57, 61, 62, 65, 69]):
        tr.put(pluck(m, 3.0, 0.2), k * 0.22, pan=-0.2 + 0.1 * k, gain=0.5)
    tr.put(bass_note(38, 2.5), 0.66, gain=0.8)
    tr.put(pad_note(50, 2.5, 0.2, 0.8, 2.0), 0.9, gain=0.4)
    tr.buf = space(tr.buf, 0.6, 4.0)
    out["vault"] = tr.once()
    return out


def ornament_notes():
    out = {}
    for m in range(60, 87):
        if m % 12 in SCALE:
            x = pluck(m, 2.4, 0.2)
            tr = Track(2.4, tail=3.0)
            tr.put(x, 0)
            tr.buf = space(tr.buf, 0.5, 2.4)
            out[m] = tr.once()
    return out


# ---------------- export ----------------

def ogg(path, x, q=4):
    tmp = tempfile.mktemp(suffix=".wav")
    pcm = (np.clip(x, -1, 1).T * 32767).astype(np.int16)
    with wave.open(tmp, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), path], check=True)
    os.remove(tmp)


def main(out):
    os.makedirs(out, exist_ok=True)
    xs, xlen = explore_stems()
    fs, flen = fight_stems()
    # one gain for everything: the explore base at about -26 dBFS RMS
    base_rms = np.sqrt(np.mean(xs["x_base"] ** 2))
    g = 10 ** (-26 / 20) / base_rms
    files = {}
    for k, x in {**xs, **fs}.items():
        y = fft_filter(x, lo=25, hi=TOP) * g
        ogg(f"{out}/{k}.ogg", y)
        files[k] = round(20 * np.log10(np.sqrt(np.mean(y ** 2)) + 1e-12), 1)
    ogg(f"{out}/resolve.ogg", fft_filter(resolve_clip(), lo=25, hi=TOP) * g)
    for k, x in stingers().items():
        ogg(f"{out}/stinger_{k}.ogg", fft_filter(x, lo=25, hi=TOP) * g)
    for m, x in ornament_notes().items():
        ogg(f"{out}/note_{m}.ogg", fft_filter(x, hi=TOP) * g * 0.5)
    data = dict(biome="sandstone", bpm=BPM, beat=BEAT, bar=BAR, mode="D minor",
                explore=dict(length=xlen, bars=len(EXPLORE) * X_BARS_PER_CHORD, stems=list(xs),
                             chords=[[c[0], X_BARS_PER_CHORD] for c in EXPLORE]),
                fight=dict(length=flen, bars=len(FIGHT), stems=list(fs), chords=[[c[0], 1] for c in FIGHT]),
                resolve=dict(length=2 * BAR), chord_pcs=CHORD_PCS,
                notes=sorted(int(m) for m in range(60, 87) if m % 12 in SCALE), rms_dbfs=files)
    json.dump(data, open(f"{out}/section.json", "w"), indent=1)
    print(json.dumps(files))
    write_combo(out)


if __name__ == "__main__":
    if sys.argv[1:2] == ["combo"]:
        write_combo(sys.argv[2] if len(sys.argv) > 2 else "audio/music/v21/sandstone")
        sys.exit()
    main(sys.argv[1] if len(sys.argv) > 1 else "audio/music/v21/sandstone")
