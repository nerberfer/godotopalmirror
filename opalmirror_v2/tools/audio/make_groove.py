"""The combo beat (Drayton, Dec 18 2026): a pulse-free music bed and the drum sounds a string
plays over it (scripts/Audio/combo_groove.gd).

    python3 tools/audio/make_groove.py audio/sfx/combat audio/music

(add a third argument, layers, to write only groove_pluck/tom/stab.wav, or fight, to write only
fight_low.wav and fight_high.wav: convert those to .ogg like the bed)
Writes groove_kick/snare/hat/crash/bass/pluck/tom/stab.wav into the first folder and dungeon_bed.wav into the
second (convert it: ffmpeg -i dungeon_bed.wav -c:a libvorbis -q:a 5 dungeon_bed.ogg, then delete
the wav). The bed is in G Phrygian (minor with a flat second), a held root drone under slow
square-wave chords of uneven length and a sparse low melody: no drums, so no bar to feel. Its
chords, in order, are BED_CHORDS below; combo_groove.gd carries the same table (root and top note
of each chord, start time) so the bass follows the harmony. Everything past the loop's end
(reverb, echoes, fading notes) is folded back onto its start, so it loops without a seam.
"""
import sys, wave
import numpy as np

SR = 44100
rng = np.random.default_rng(11)


def env(n, a, d):
    t = np.arange(n) / SR
    return np.clip(t / max(a, 1e-4), 0, 1) * np.exp(-t / d)


def save(path, x, peak=0.8):
    x = x / max(np.max(np.abs(x)), 1e-9) * peak
    with wave.open(path, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print(path, round(len(x) / SR, 2), "s")


def lowpass(x, fc, order=2):
    """Zero-phase Butterworth-shaped low-pass in the frequency domain (treats x as periodic)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    return np.fft.irfft(np.fft.rfft(x) / np.sqrt(1 + (f / fc) ** (2 * order)), len(x))


def highpass(x, fc, order=2):
    return x - lowpass(x, fc, order)


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def pulse(f, n, duty=0.25):
    ph = (f * np.arange(n) / SR) % 1.0
    return np.where(ph < duty, 1.0, -1.0) - (2 * duty - 1)


# ---------------- drums ----------------

def kick():
    n = int(SR * 0.3); t = np.arange(n) / SR
    f = 48 + 90 * np.exp(-t / 0.035)
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.001, 0.11)


def snare():
    n = int(SR * 0.22)
    nz = lowpass(rng.standard_normal(n), 5000) * env(n, 0.001, 0.05)
    body = np.sin(2 * np.pi * 180 * np.arange(n) / SR) * env(n, 0.001, 0.035)
    return 0.6 * nz + 0.5 * body


def hat():
    n = int(SR * 0.05)
    nz = np.diff(np.diff(rng.standard_normal(n + 2)))
    return nz * env(n, 0.0005, 0.012)


def crash():
    n = int(SR * 1.6)
    return lowpass(np.diff(rng.standard_normal(n + 1)), 9000) * env(n, 0.002, 0.45)


def bass():
    # one note at A2 (110 Hz); the game pitches it to the chord (pitch_scale)
    n = int(SR * 0.7); t = np.arange(n) / SR
    return lowpass(pulse(110.0, n, 0.5), 500) * np.clip(t / 0.004, 0, 1) * np.exp(-t / 0.3)


# Later layers (long strings). Their own noise source, so adding them leaves the sounds above
# byte for byte the same.
rng2 = np.random.default_rng(23)


def pluck():
    # a short square-wave pluck at A4 (440 Hz), pitched in game to the bed's chord: the arpeggio
    n = int(SR * 0.28); t = np.arange(n) / SR
    return lowpass(pulse(440.0, n, 0.25), 2600) * np.clip(t / 0.002, 0, 1) * np.exp(-t / 0.07)


def tom():
    # a low tom with a falling pitch, pitched in game: the pickup into the next tick
    n = int(SR * 0.28); t = np.arange(n) / SR
    f = 110 + 60 * np.exp(-t / 0.05)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * env(n, 0.002, 0.09)
    skin = lowpass(rng2.standard_normal(n), 1800) * env(n, 0.001, 0.02)
    return body + 0.25 * skin


def stab():
    # a held root-and-fifth on soft square waves at A3 (220 Hz), pitched in game to the chord's root
    n = int(SR * 0.9); t = np.arange(n) / SR
    x = pulse(220.0, n, 0.5) + pulse(220.5, n, 0.25) + 0.8 * pulse(330.0, n, 0.5)
    return lowpass(x, 1500) * np.clip(t / 0.01, 0, 1) * np.exp(-t / 0.35)


# ---------------- the bed ----------------

PHRYGIAN = [0, 1, 3, 5, 7, 8, 10]
ROOT = 43                                   # G2
BED_CHORDS = [(0, 10.0), (1, 6.5), (0, 8.0), (3, 7.5), (4, 6.0), (1, 5.5)]   # i bII i iv v(dim) bII
BED_PASSES = 2                              # the chord round plays twice in one loop (87 s)
MEL = [(7, 2.4), (8, 1.6), (7, 3.0), (None, 4), (3, 2.0), (1, 1.4), (0, 4.0), (None, 6),
       (5, 2.2), (3, 1.8), (1, 1.2), (3, 3.5), (None, 5), (10, 2.0), (8, 1.6), (7, 4.0), (None, 6)]
TAIL = 12.0                                 # s rendered past the loop, then folded onto its start


def triad(deg):
    return [PHRYGIAN[(deg + k) % 7] + 12 * ((deg + k) // 7) for k in (0, 2, 4)]


def pad_voice(f, dur):
    n = int(SR * dur); t = np.arange(n) / SR
    x = lowpass(pulse(f, n, 0.25) + 0.7 * pulse(f * 1.004, n, 0.5), 900)
    return x * np.minimum(1, np.minimum(t / 3.0, (dur - t) / 3.5)).clip(0) ** 1.5


def lead(f, dur):
    n = int(SR * (dur + 0.2)); t = np.arange(n) / SR
    return lowpass(pulse(f, n, 0.125), 1400) * np.clip(t / 0.05, 0, 1) * np.exp(-t / (dur * 0.8))


def put(buf, t, s, g=1.0):
    i = int(t * SR); s = s[:max(0, len(buf) - i)]; buf[i:i + len(s)] += g * s


def bed():
    loop = sum(d for _, d in BED_CHORDS) * BED_PASSES
    L = int(SR * loop)
    N = L + int(SR * TAIL)
    buf = np.zeros(N)
    t = 0.0
    for _ in range(BED_PASSES):
        for deg, dur in BED_CHORDS:
            for s in triad(deg):
                put(buf, t, pad_voice(mtof(ROOT + 12 + s), dur + 3.5), 0.05)
            t += dur
    mel = np.zeros(N); t = 4.0; j = 0
    while t < loop - 5.0:
        s, d = MEL[j % len(MEL)]
        if s is not None:
            put(mel, t, lead(mtof(ROOT + 24 + s), d), 0.05)
        t += d; j += 1
    k = int(0.42 * SR)                      # echoes
    for i in range(1, 6):
        buf[i * k:] += mel[:N - i * k] * 0.45 ** i
    buf += mel
    # the held root: a whole number of cycles in the loop (and of its slow breathing), so it has no seam
    f = round(mtof(ROOT) * loop) / loop
    tt = np.arange(L) / SR
    dr = np.sin(2 * np.pi * f * tt) + 0.25 * np.sin(2 * np.pi * round(f * 1.5 * loop) / loop * tt)
    sq = np.where((f * tt) % 1.0 < 0.5, 1.0, -1.0)
    dr += 0.35 * lowpass(sq, 300)
    dr *= 1 + 0.25 * np.sin(2 * np.pi * round(0.09 * loop) / loop * tt)
    buf[:L] += 0.16 * dr
    buf[:L] += lowpass(rng.standard_normal(L), 250) * 0.03          # low air
    # reverb, then fold everything past the loop back onto its start
    rn = int(SR * 3.5)
    ir = rng.standard_normal(rn) * np.exp(-np.arange(rn) / SR / (3.5 / 6))
    M = 2 ** int(np.ceil(np.log2(N + rn)))
    wet = np.fft.irfft(np.fft.rfft(buf, M) * np.fft.rfft(ir, M))[:N + rn]
    wet = lowpass(np.pad(wet, (0, M - len(wet))), 3000)[:N + rn]
    x = np.pad(buf, (0, rn)) + 0.4 * wet / np.max(np.abs(wet)) * np.max(np.abs(buf))
    out = x[:L].copy()
    rest = x[L:]
    out[:len(rest)] += rest
    t = 0.0
    print("loop", loop, "s; chord starts:", end=" ")
    for deg, dur in BED_CHORDS:
        c = triad(deg); print((t, c[0], c[2]), end=" "); t += dur
    print()
    return out


# ---------------- the fight layers ----------------
# Two pulse-free loops as long as the bed, played in step with it and faded in by the fight
# (ComboGroove): `low` when enemies notice you, `high` as the fight heats up. They follow the
# bed's chord roots. No pitch sweeps (Drayton: those read as sci-fi). Their own noise source.
rng3 = np.random.default_rng(5)


def swell(n, rate, lo, hi):
    """A slow random swell between lo and hi that ends where it starts (so a loop has no seam)."""
    k = max(3, int(n / SR * rate) + 2)
    pts = rng3.uniform(lo, hi, k); pts[-1] = pts[0]
    x = np.linspace(0, k - 1, n, endpoint=False)
    i = np.minimum(x.astype(int), k - 2); u = x - i; u = u * u * (3 - 2 * u)
    return pts[i] * (1 - u) + pts[i + 1] * u


def fight():
    loop = sum(d for _, d in BED_CHORDS) * BED_PASSES
    L = int(SR * loop)
    FADE = 2.0                               # s each chord's notes take to come and go
    low = np.zeros(L); high = np.zeros(L)
    t0 = 0.0
    for _ in range(BED_PASSES):
        for deg, dur in BED_CHORDS:
            m = int(SR * (dur + FADE)); k = np.arange(m)
            e = np.clip(k / SR / FADE, 0, 1) * np.clip((m - k) / SR / FADE, 0, 1)
            root = ROOT + PHRYGIAN[deg]
            # low: a sub root under the drone, a thick square on the root, a grinding flat second
            lo = np.sin(2 * np.pi * mtof(root - 12) * k / SR)
            lo += 0.5 * lowpass(pulse(mtof(root), m, 0.5) + pulse(mtof(root) * 1.006, m, 0.25), 260)
            lo += 0.28 * lowpass(pulse(mtof(root + 13), m, 0.25), 700) * swell(m, 0.35, 0.2, 1.0)
            # high: a held fifth two octaves up and a tritone over it, each swelling on its own
            hi = lowpass(pulse(mtof(root + 31), m, 0.25) + pulse(mtof(root + 31) * 1.004, m, 0.5), 1500) * swell(m, 0.5, 0.25, 1.0)
            hi += 0.8 * lowpass(pulse(mtof(root + 37), m, 0.125), 1800) * swell(m, 0.4, 0.0, 1.0)
            idx = (int(t0 * SR) + k) % L     # the last chord's tail wraps onto the loop's start
            np.add.at(low, idx, lo * e); np.add.at(high, idx, hi * e)
            t0 += dur
    low += 3.6 * lowpass(rng3.standard_normal(L), 120) * swell(L, 0.3, 0.3, 1.0)        # rumble
    wind = lowpass(rng3.standard_normal(L), 1400) - lowpass(rng3.standard_normal(L), 400)
    high += 0.5 * wind / np.max(np.abs(wind)) * np.max(np.abs(high)) * swell(L, 0.45, 0.1, 1.0)
    return low, high


if __name__ == "__main__":
    sfx, music = sys.argv[1], sys.argv[2]
    if len(sys.argv) > 3 and sys.argv[3] == "fight":       # only the fight layers
        lo, hi = fight()
        save(f"{music}/fight_low.wav", lo, 0.7)
        save(f"{music}/fight_high.wav", hi, 0.7)
        sys.exit(0)
    if len(sys.argv) > 3 and sys.argv[3] == "layers":      # only the later layers
        save(f"{sfx}/groove_pluck.wav", pluck())
        save(f"{sfx}/groove_tom.wav", tom())
        save(f"{sfx}/groove_stab.wav", stab())
        sys.exit(0)
    save(f"{sfx}/groove_kick.wav", kick())
    save(f"{sfx}/groove_snare.wav", snare())
    save(f"{sfx}/groove_hat.wav", hat())
    save(f"{sfx}/groove_crash.wav", crash())
    save(f"{sfx}/groove_bass.wav", bass())
    save(f"{music}/dungeon_bed.wav", bed(), 0.7)
    save(f"{sfx}/groove_pluck.wav", pluck())
    save(f"{sfx}/groove_tom.wav", tom())
    save(f"{sfx}/groove_stab.wav", stab())
    lo, hi = fight()
    save(f"{music}/fight_low.wav", lo, 0.7)
    save(f"{music}/fight_high.wav", hi, 0.7)
    lo, hi = fight()
    save(f"{music}/fight_low.wav", lo, 0.7)
    save(f"{music}/fight_high.wav", hi, 0.7)
