"""Dungeon synth bed, draft 1 (music 2.0 pass, Dec 21 2026).

    python3 tools/audio/make_dungeon_synth.py <out.wav> [seed]

Modern dungeon synth in the vein of Witch Bolt / Bellkeeper: shifting drones, expansive string-
machine pads, muted evolving arpeggios, a sparse flute-like melody and a formant choir, wrapped in
a long dark reverb, tape wow and hiss. G minor (Aeolian, with a borrowed Ab for colour), 66 bpm,
64 bars (about 3 min 53 s) in eight 8-bar phrases that build and settle:

    P1 drone + atmosphere       P5 melody enters
    P2 pads arrive              P6 peak: melody, brightest arp
    P3 muted arp, sparse        P7 choir swells, arp thins and closes
    P4 arp fills and opens      P8 drone and pads, resolving back into P1

Stereo, 16-bit, 44.1 kHz, peak -3 dBFS. Everything past the loop's end (releases, echoes, reverb)
is folded back onto its start, and every slow modulation completes whole cycles per loop, so the
file loops without a seam. The chord table (CHORDS, by bar) is what any combat layer would read.
"""
import sys, os, wave
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import numpy as np
from scipy.signal import lfilter, oaconvolve

SR = 44100
BPM = 66.0
BEAT = 60.0 / BPM
BAR = 4 * BEAT
BARS = 64
L = int(round(BARS * BAR * SR))          # loop length in samples
TAIL = int(18 * SR)                      # rendered past the end, then folded onto the start
N = L + TAIL
SEED = int(sys.argv[2]) if len(sys.argv) > 2 else 7
rng = np.random.default_rng(SEED)
T = np.arange(N, dtype=np.float64) / SR
LOOP_S = L / SR

# ---------------- harmony ----------------
# (bar, pad voicing as MIDI notes). Progression A (bars 0-31), progression B (bars 32-63).
CHORDS = [
    (0, "Gm", [55, 58, 62, 67]), (4, "Eb", [51, 55, 58, 62]), (8, "Cm9", [51, 55, 60, 62]),
    (12, "Dsus", [50, 55, 57, 62]), (16, "Gm", [55, 58, 62, 67]), (20, "Bb", [50, 53, 58, 62]),
    (24, "F", [53, 57, 60, 65]), (28, "Dsus", [50, 55, 57, 62]),
    (32, "Eb", [51, 55, 58, 62]), (36, "Bb", [50, 53, 58, 62]), (40, "Cm", [51, 55, 60, 63]),
    (44, "Gm", [55, 58, 62, 67]), (48, "Ab", [51, 56, 60, 63]), (52, "Eb", [51, 55, 58, 62]),
    (56, "Cm", [51, 55, 60, 63]), (60, "Dsus", [50, 55, 57, 62]),
]
# drone root per 8-bar phrase (MIDI): shifts under the harmony
DRONE = [31, 36, 31, 38, 39, 36, 32, 38]  # G1 C2 G1 D2 Eb2 C2 Ab1 D2

# section levels per phrase (P1..P8), smoothly interpolated and periodic
LV = {
    "drone": [1.0, 1.0, 0.95, 0.9, 0.85, 0.85, 0.9, 1.0],
    "pad":   [0.12, 0.7, 0.8, 0.85, 1.0, 1.0, 0.9, 0.55],
    "arp":   [0.0, 0.0, 0.55, 0.85, 0.9, 1.0, 0.55, 0.0],
    "choir": [0.0, 0.0, 0.0, 0.0, 0.25, 0.55, 1.0, 0.35],
    "wind":  [1.0, 0.8, 0.6, 0.5, 0.45, 0.5, 0.75, 1.0],
    "padcut": [420, 750, 850, 1000, 1200, 1400, 1150, 650],   # v2: darker, dreamier
    "arpcut": [0.3, 0.3, 0.35, 0.6, 0.75, 1.0, 0.5, 0.3],
}


def mtof(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def curve(vals, t):
    """Periodic per-phrase curve, cosine-eased between phrase centres."""
    u = t / (8 * BAR) - 0.5
    i = np.floor(u).astype(int)
    f = u - i
    s = (1 - np.cos(np.pi * f)) / 2
    v = np.asarray(vals, dtype=np.float64)
    return v[i % 8] * (1 - s) + v[(i + 1) % 8] * s


def lfo(cycles, t, phase=0.0):
    """Sine LFO completing a whole number of cycles per loop."""
    return np.sin(2 * np.pi * cycles * t / LOOP_S + phase)


def chord_at(bar):
    c = CHORDS[0]
    for ch in CHORDS:
        if ch[0] <= bar:
            c = ch
    return c


# ---------------- oscillators and filters ----------------

def saw(freq, n, phase0=0.0):
    """PolyBLEP sawtooth; freq may be a scalar or an array of length n."""
    dt = np.broadcast_to(np.asarray(freq, dtype=np.float64) / SR, (n,))
    t = (phase0 + np.cumsum(dt) - dt[0]) % 1.0
    y = 2 * t - 1
    m = t < dt
    x = t[m] / dt[m]
    y[m] -= x + x - x * x - 1
    m = t > 1 - dt
    x = (t[m] - 1) / dt[m]
    y[m] -= x * x + x + x + 1
    return y


def biquad(kind, fc, q):
    w = 2 * np.pi * min(fc, SR * 0.45) / SR
    c, s = np.cos(w), np.sin(w)
    a = s / (2 * q)
    if kind == "lp":
        b = [(1 - c) / 2, 1 - c, (1 - c) / 2]
    elif kind == "hp":
        b = [(1 + c) / 2, -(1 + c), (1 + c) / 2]
    else:  # bandpass, 0 dB peak
        b = [a, 0, -a]
    aa = [1 + a, -2 * c, 1 - a]
    return np.array(b) / aa[0], np.array(aa) / aa[0]


def tv_lowpass(x, fc, q=0.8, block=1024):
    """Lowpass whose cutoff follows the array fc (sampled once per block)."""
    y = np.empty_like(x)
    zi = np.zeros(2)
    for i in range(0, len(x), block):
        b, a = biquad("lp", fc[i], q)
        y[i:i + block], zi = lfilter(b, a, x[i:i + block], zi=zi)
    return y


def fft_filter(x, lo=None, hi=None, order=2):
    """Zero-phase, circular (seamless on a loop) low/high-pass, Butterworth magnitude."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    g = np.ones_like(f)
    if hi:
        g /= np.sqrt(1 + (f / hi) ** (2 * order))
    if lo:
        g *= 1 - 1 / np.sqrt(1 + (f / lo) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(x) * g, len(x))


def ar_env(n, a, r, hold):
    t = np.arange(n) / SR
    e = np.clip(t / a, 0, 1)
    e = (1 - np.cos(np.pi * e)) / 2
    rel = np.clip((t - hold) / r, 0, 1)
    return e * (1 - rel) ** 2


def pan_gains(p):
    """p in -1..1, equal power."""
    a = (p + 1) * np.pi / 4
    return np.cos(a), np.sin(a)


def place(bus, sig, start, pan=0.0):
    """Add sig at start (s, seconds*SR); a negative start wraps its head to the loop's end."""
    s = int(start)
    if s < 0:
        place(bus, sig[:-s], L + s, pan)
        sig, s = sig[-s:], 0
    if s >= N:
        return
    e = min(N, s + len(sig))
    gl, gr = pan_gains(pan)
    bus[0, s:e] += sig[:e - s] * gl
    bus[1, s:e] += sig[:e - s] * gr


def bus():
    return np.zeros((2, N))


# ---------------- voices ----------------

def drone_layer():
    b = bus()
    seg = 8 * BAR
    for p, root in enumerate(DRONE):
        start = p * seg - 4.0
        n = int((seg + 10.0) * SR)
        env = ar_env(n, 6.0, 6.0, seg + 4.0)
        for k, (interval, lvl) in enumerate([(0, 1.0), (7, 0.55), (12, 0.4), (19, 0.12)]):
            f = mtof(root + interval)
            for v in range(3):
                det = 2 ** ((v - 1) * 7 / 1200)
                sig = saw(f * det, n, rng.random()) * env * lvl
                place(b, sig, start * SR, (v - 1) * 0.5)
        # sub sine
        tt = np.arange(n) / SR
        place(b, np.sin(2 * np.pi * mtof(root) * tt) * env * 0.8, start * SR)
    fc = 260 + 220 * (0.5 + 0.5 * lfo(3, T)) + 150 * (0.5 + 0.5 * lfo(7, T, 1.0))
    for c in range(2):
        b[c] = tv_lowpass(b[c], fc, 0.9)
    return b * curve(LV["drone"], T)


def pad_layer():
    b = bus()
    for idx, (bar, _, notes) in enumerate(CHORDS):
        start = bar * BAR - 1.5
        hold = 4 * BAR + 1.5
        n = int((hold + 5.0) * SR)
        env = ar_env(n, 3.0, 4.5, hold)
        for note in notes:
            f = mtof(note)
            for v in range(6):
                cents = (v - 2.5) / 2.5 * 11 + rng.normal(0, 1.5)
                sig = saw(f * 2 ** (cents / 1200), n, rng.random()) * env
                place(b, sig, start * SR, (v - 2.5) / 2.5 * 0.8)
    fc = curve(LV["padcut"], T) * (1 + 0.15 * lfo(5, T))
    for c in range(2):
        b[c] = tv_lowpass(b[c], fc, 0.6)
        b[c] = fft_filter(b[c], lo=170)          # v2: leave the low end to the drone and bass
    # string-machine chorus
    out = np.empty_like(b)
    for c, ph in enumerate([0.0, 2.1]):
        d = (0.012 + 0.004 * np.sin(2 * np.pi * 0.33 * T + ph)) * SR
        idx = np.arange(N) - d
        out[c] = b[c] + 0.7 * np.interp(idx, np.arange(N), b[c], left=0)
    return out * curve(LV["pad"], T) * 0.09


PATTERNS = {
    "sparse": [0, -1, 2, -1, 4, -1, 3, -1],
    "roll":   [0, 2, 1, 3, 2, 4, 3, 1],
    "wave":   [0, 1, 2, 3, 4, 3, 2, 1],
    "climb":  [0, 2, 4, 5, 4, 2, 1, 3],
}
ARP_PLAN = ["", "", "sparse", "roll", "roll", "climb", "wave", ""]
ARP_DROP = [0, 0, 0.15, 0.05, 0.0, 0.0, 0.35, 0]


def arp_notes(notes):
    pcs = sorted({n % 12 for n in notes})
    out = []
    m = 62
    while len(out) < 6:
        if m % 12 in pcs:
            out.append(m)
        m += 1
    return out


def pluck(f, bright, n):
    t = np.arange(n) / SR
    y = np.zeros(n)
    for k in range(1, 8):
        if f * k > 7000:
            break
        amp = (bright ** (k - 1)) / k ** 0.6
        y += amp * np.sin(2 * np.pi * f * k * t) * np.exp(-t / (0.55 / k ** 0.8))
    att = np.clip(t / 0.004, 0, 1)
    return y * att


def arp_layer():
    b = bus()
    step = BEAT / 2
    for bar in range(BARS):
        p = bar // 8
        pat = ARP_PLAN[p]
        if not pat:
            continue
        notes = arp_notes(chord_at(bar)[2])
        seq = PATTERNS[pat]
        # evolve: every second bar of a phrase the pattern rotates by one
        rot = (bar % 8) // 2
        for i in range(8):
            j = seq[(i + rot) % 8]
            if j < 0 or rng.random() < ARP_DROP[p]:
                continue
            t0 = bar * BAR + i * step + rng.normal(0, 0.006)
            pos = t0 / LOOP_S
            bright = 0.25 + 0.45 * float(curve(LV["arpcut"], np.array([t0]))[0])
            vel = (0.95 if i % 4 == 0 else 0.7) * rng.uniform(0.85, 1.0)
            n = int(1.4 * SR)
            sig = pluck(mtof(notes[j % len(notes)]), bright, n) * vel
            place(b, sig, t0 * SR, 0.45 * np.sin(2 * np.pi * pos * 13 + i))
    # muted: gentle lowpass
    for c in range(2):
        b[c] = fft_filter(b[c], hi=2600)
    # ping-pong dotted-eighth delay
    d = int(0.75 * BEAT * SR)
    wet = bus()
    for k in range(1, 7):
        g = 0.42 ** k
        c = (k - 1) % 2
        src = b[0] + b[1]
        wet[c, k * d:] += src[:N - k * d] * g
    for c in range(2):
        wet[c] = fft_filter(wet[c], hi=1800)
    return (b + 0.6 * wet) * curve(LV["arp"], T) * 0.22


# melody: (bar, beat, beats, midi); flute-like, P5-P7
MELODY = [
    (32, 0, 2, 70), (32, 2, 2, 67), (33, 0, 4, 75), (34, 0, 2, 74), (34, 2, 1, 72), (34, 3, 1, 70), (35, 0, 4, 70),
    (36, 0, 3, 74), (36, 3, 1, 77), (37, 0, 4, 74), (38, 0, 2, 72), (38, 2, 2, 70), (39, 0, 4, 72),
    (40, 0, 2, 75), (40, 2, 2, 74), (41, 0, 4, 72), (42, 0, 3, 79), (42, 3, 1, 77), (43, 0, 4, 75),
    (44, 0, 2, 74), (44, 2, 2, 70), (45, 0, 4, 67), (46, 0, 2, 69), (46, 2, 2, 70), (47, 0, 6, 67),
    (49, 0, 4, 72), (50, 0, 2, 75), (50, 2, 2, 72), (51, 0, 4, 68), (52, 0, 8, 67),
]


def flute(f, n, dur):
    t = np.arange(n) / SR
    vib = 1 + (0.0045 * np.clip((t - 0.35) / 0.6, 0, 1)) * np.sin(2 * np.pi * 4.8 * t)
    ph = 2 * np.pi * np.cumsum(f * vib) / SR
    y = np.sin(ph) + 0.18 * np.sin(2 * ph) + 0.06 * np.sin(3 * ph)
    breath = fft_filter(rng.normal(0, 1, n), lo=900, hi=3000) * 0.05
    env = np.clip(t / 0.09, 0, 1) * np.clip((dur + 0.35 - t) / 0.35, 0, 1)
    return (y + breath) * env


def melody_layer():
    """The melody: a sampled baroque alto recorder (VCSL, CC0) when the libraries are present,
    else the synth flute."""
    b = bus()
    rec = None
    try:
        import sampler
        if sampler.available():
            rec = sampler.alto_recorder(vibrato=True)
    except ImportError:
        pass
    for bar, beat, beats, m in MELODY:
        t0 = bar * BAR + beat * BEAT
        dur = beats * BEAT * 0.97
        if rec is not None:
            sig = rec.note(m, dur, release=0.35) * 0.75
        else:
            sig = flute(mtof(m), int((dur + 0.4) * SR), dur)
        place(b, sig, t0 * SR, -0.15)
    for c in range(2):
        b[c] = fft_filter(b[c], hi=3200)
    return b * 0.16


def choir_layer():
    src = bus()
    for bar, _, notes in CHORDS:
        start = bar * BAR - 2.0
        hold = 4 * BAR + 2.0
        n = int((hold + 5.0) * SR)
        env = ar_env(n, 3.5, 4.5, hold)
        tt = np.arange(n) / SR
        for note in notes[1:]:
            f = mtof(note + 12 if note < 58 else note)
            for v in range(3):
                vib = 1 + 0.004 * np.sin(2 * np.pi * (5.1 + v * 0.3) * tt + rng.random() * 6)
                sig = saw(f * 2 ** ((v - 1) * 9 / 1200) * vib, n, rng.random()) * env
                place(src, sig, start * SR, (v - 1) * 0.7)
    out = bus()
    for fc, q, g in [(650, 6, 1.0), (1080, 7, 0.55), (2650, 9, 0.18)]:  # "ah"
        b_, a_ = biquad("bp", fc, q)
        for c in range(2):
            out[c] += lfilter(b_, a_, src[c]) * g
    return out * curve(LV["choir"], T) * 0.11


def atmos_layer():
    b = bus()
    for c in range(2):
        hiss = fft_filter(rng.normal(0, 1, N), lo=400, hi=7000) * 0.004
        w = rng.normal(0, 1, N)
        fc = 420 + 260 * lfo(4, T, c) + 120 * lfo(9, T, 2 + c)
        wind = np.empty(N)
        zi = np.zeros(2)
        for i in range(0, N, 1024):
            b_, a_ = biquad("bp", fc[i], 2.2)
            wind[i:i + 1024], zi = lfilter(b_, a_, w[i:i + 1024], zi=zi)
        wind *= (0.55 + 0.45 * (0.5 + 0.5 * lfo(6, T, 0.7 + c))) * 0.05 * curve(LV["wind"], T)
        rumble = fft_filter(rng.normal(0, 1, N), hi=90, order=3) * 0.25 * (0.6 + 0.4 * lfo(2, T, c))
        b[c] = hiss + wind + rumble
    return b


# ---------------- space and master ----------------

def reverb_ir(seconds=8.0, t60_low=7.0, t60_high=2.4, pre=0.04):
    n = int(seconds * SR)
    t = np.arange(n) / SR
    ir = np.zeros((2, n + int(pre * SR)))
    for c in range(2):
        noise = rng.normal(0, 1, n)
        low = fft_filter(noise, hi=1400) * np.exp(-6.9 * t / t60_low)
        high = fft_filter(noise, lo=1400) * np.exp(-6.9 * t / t60_high) * 0.6
        body = (low + high) * np.clip(t / 0.08, 0, 1)
        ir[c, int(pre * SR):] = body
        for k in range(8):  # early reflections
            ir[c, int((pre * 0.4 + rng.uniform(0.005, 0.07)) * SR)] += rng.uniform(-0.5, 0.5)
    return ir / np.sqrt(np.sum(ir ** 2) / 2)


# the "open" bed (combo finisher): the same notes, brighter and fuller, so a crossfade to it reads
# as the music waking up. Same seed, so every voice lines up with the normal bed sample for sample.
OPEN_LV = {
    "padcut": [1300, 1450, 1550, 1650, 1750, 1850, 1650, 1400],
    "arpcut": [1.0] * 8,
    "arp": [0.9, 0.9, 1.0, 1.0, 1.0, 1.0, 1.0, 0.9],
    "drone": [1.0] * 8,
    "choir": [0.5, 0.5, 0.5, 0.5, 0.6, 0.8, 1.0, 0.6],
}
OPEN_ARP = ["roll", "roll", "roll", "climb", "climb", "climb", "wave", "roll"]


def render_premaster(open_bed=False):
    """The bed, folded into a seamless loop, before the tape master. open_bed renders the finisher."""
    global rng
    rng = np.random.default_rng(SEED)
    saved = (dict(LV), list(ARP_PLAN), list(ARP_DROP))
    if open_bed:
        LV.update(OPEN_LV)
        ARP_PLAN[:] = OPEN_ARP
        ARP_DROP[:] = [0.0] * 8
    try:
        # layer gains (balanced by measured RMS per phrase: the mix builds from about -16 dB in P1
        # to -9 dB at the P6-P7 peak and settles back before the loop)
        print("drone"); dr = drone_layer() * 0.176
        print("pad"); pd = pad_layer() * 0.85
        print("arp"); ar = arp_layer() * 1.4
        print("melody"); ml = melody_layer() * 1.5
        print("choir"); ch = choir_layer() * 4.0
        print("atmos"); at = atmos_layer() * 1.1   # v2: hiss, wind, rumble down ~7 dB
    finally:
        LV.clear(); LV.update(saved[0]); ARP_PLAN[:] = saved[1]; ARP_DROP[:] = saved[2]

    dry = dr + pd + ar + ml + ch + at
    send = dr * 0.25 + pd * 0.55 + ar * 0.7 + ml * 0.75 + ch * 0.8
    wet_mix = 0.32 if open_bed else 0.42   # v2: drier, more space between layers
    print("reverb")
    ir = reverb_ir()
    wet = np.stack([oaconvolve(send[c], ir[c])[:N] for c in range(2)])
    return fold(dry + wet * wet_mix)


def fold(mix):
    """Fold everything past the loop's end back onto its start: a seamless loop."""
    out = mix[:, :L].copy()
    out[:, :TAIL] += mix[:, L:L + TAIL]
    return out


DRIVE = 0.9   # v2: was 1.4; less tape squash, so quieter overall and more dynamic


def tape_master(out, gain=None):
    """Wow and flutter (periodic), saturation, band limits, peak -3 dBFS. A fixed gain (instead of
    normalising) keeps several files at one level, e.g. a bed and its open version."""
    out = out.copy()
    n = out.shape[1]
    t = np.arange(n) / SR
    d = (0.0009 * np.sin(2 * np.pi * round(0.4 * n / SR) * t * SR / n)
         + 0.00012 * np.sin(2 * np.pi * round(5.5 * n / SR) * t * SR / n)) * SR + 0.002 * SR
    idx = (np.arange(n) - d) % n
    ext = np.arange(n + 1)
    for c in range(2):
        out[c] = np.interp(idx, ext, np.append(out[c], out[c, 0]))
        out[c] = fft_filter(out[c], lo=30, hi=8500)
    g = gain if gain is not None else 0.75 / np.max(np.abs(out))
    out = np.tanh(DRIVE * out * g) / np.tanh(DRIVE)
    if gain is None:
        out *= 10 ** (-3 / 20) / np.max(np.abs(out))
    return out


def write_wav(path, out):
    pcm = (np.clip(out, -1, 1).T * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes(pcm.tobytes())


def main(out_path):
    out = tape_master(render_premaster())
    rms = 20 * np.log10(np.sqrt(np.mean(out ** 2)))
    seam = np.max(np.abs(out[:, 0] - out[:, -1]))
    print(f"{out_path}: {L / SR:.1f} s, RMS {rms:.1f} dBFS, seam step {seam:.4f}")
    write_wav(out_path, out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "dungeon_synth.wav")
