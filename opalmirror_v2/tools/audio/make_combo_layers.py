"""Combo layers for the dungeon synth bed (music 2.0, Dec 21 2026) and demo fights.

    python3 tools/audio/make_combo_layers.py stems <dir>     # bed, open bed and the six stems (.npy)
    python3 tools/audio/make_combo_layers.py demo <dir>      # renders the demo fights from the stems

The system (Noah, Dec 21: options 2 + 3, with 4 as the finisher; the swing-following clock is out
for now, the bed sets the tempo):
  2. stems: six layers as long as the bed, from the same chord table (make_dungeon_synth.CHORDS),
     all playing silently in sync with it. A combo's rung fades one in, starting on the bed's next
     beat. Rungs: 1 pulse drum, 2 bass ostinato, 3 counter-arpeggio, 4 war drums, 5 horn line,
     6 full choir.
  3. hit notes: each combo hit plays a harp note in the bed's current chord, climbing the chord
     as the combo grows. The rhythm is the player's.
  4. finisher: from rung 8 the bed crossfades to its open version (brighter pads, full arpeggio,
     choir), then settles back once the combo ends.
Between combos: rungs 1-2 hold while the fight lasts, the rest fade 2 beats after the last hit;
a combo that starts within 6 s of the last hit keeps the old rung minus one.
"""
import sys, os, importlib.util
import numpy as np
from scipy.signal import oaconvolve

HERE = os.path.dirname(os.path.abspath(__file__))
spec = importlib.util.spec_from_file_location("ds", os.path.join(HERE, "make_dungeon_synth.py"))
ds = importlib.util.module_from_spec(spec)
sys.argv, _argv = [sys.argv[0]], sys.argv
spec.loader.exec_module(ds)
sys.argv = _argv
sys.path.insert(0, HERE)
import sampler
SAMPLES = sampler.available()   # real instruments (VCSL / VSCO 2 CE, CC0) when the libraries are present

SR, BEAT, BAR, L, N, T = ds.SR, ds.BEAT, ds.BAR, ds.L, ds.N, ds.T
rng = np.random.default_rng(23)
STEMS = ["pulse", "bass", "carp", "war", "horn", "choir"]
STEM_FROM = {"pulse": 1, "bass": 2, "carp": 3, "war": 4, "horn": 5, "choir": 6}
OPEN_FROM = 8
# stem level against the bed's average RMS (dB)
STEM_REL = {"pulse": -8, "bass": -7, "carp": -10, "war": -6, "horn": -7, "choir": -5}  # v2: all lower, sparser
ROOTS = {"Gm": 43, "Eb": 39, "Cm9": 36, "Cm": 36, "Dsus": 38, "Bb": 46, "F": 41, "Ab": 44}


def chord_at_time(t):
    return ds.chord_at(int((t % ds.LOOP_S) // BAR))


# ---------------- instruments ----------------

def drum(f0, f1, decay, noise_amt, noise_lp, n=None):
    n = n or int((decay * 5 + 0.05) * SR)
    t = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-t / 0.035)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / decay)
    skin = ds.fft_filter(rng.normal(0, 1, n), hi=noise_lp) * np.exp(-t / 0.04) * noise_amt
    return (body + skin) * np.clip(t / 0.002, 0, 1)


def harp(f, dur=3.0, bright=0.6):
    """Karplus-Strong string, tuned exactly by resampling."""
    P = max(2, int(round(SR / f)))
    n = int(dur * SR * (P * f / SR)) + P
    y = np.zeros(n)
    exc = rng.uniform(-1, 1, P)
    exc = ds.fft_filter(np.tile(exc, 4), hi=600 + 5000 * bright)[:P]
    y[:P] = exc
    damp = 0.996
    for i in range(P + 1, n, P):
        e = min(i + P, n)
        y[i:e] = damp * 0.5 * (y[i - P:e - P] + y[i - P - 1:e - P - 1])
    ratio = P * f / SR                      # >1 when P was rounded up: speed back up to pitch
    out = np.interp(np.arange(int(n / ratio)) * ratio, np.arange(n), y)
    m = int(dur * SR)
    out = out[:m] if len(out) >= m else np.pad(out, (0, m - len(out)))
    t = np.arange(m) / SR
    return out * np.clip((dur - t) / 0.3, 0, 1) / (np.max(np.abs(out)) + 1e-9)


def saw_note(f, dur, a, r, voices=3, cents=8, vib=0.0):
    n = int((dur + r) * SR)
    tt = np.arange(n) / SR
    fm = f * (1 + vib * np.sin(2 * np.pi * 5.0 * tt) * np.clip((tt - 0.4) / 0.5, 0, 1))
    y = sum(ds.saw(fm * 2 ** ((v - (voices - 1) / 2) * cents / 1200), n, rng.random())
            for v in range(voices)) / voices
    return y * ds.ar_env(n, a, r, dur)


# ---------------- stems (each a seamless loop as long as the bed) ----------------

def stem_pulse():
    b = ds.bus()
    if SAMPLES:                                     # orchestral bass drum, soft, cut short (dry-ish)
        dr = sampler.drums()
        for bar in range(ds.BARS):
            ds.place(b, dr.hit("bass_soft", 2.4, 0.9), bar * BAR * SR, 0.0)
            ds.place(b, dr.hit("frame_low_muted", 1.2, 0.5) * 0.4, (bar * BAR + 2 * BEAT) * SR, 0.1)
        for c in range(2):
            b[c] = ds.fft_filter(b[c], hi=600)
        return b, 0.25
    for bar in range(ds.BARS):
        for beat, acc in [(0, 1.0), (2, 0.45)]:          # v2: no off-beat ghost
            t0 = bar * BAR + beat * BEAT
            ds.place(b, drum(95, 46, 0.32, 0.12, 380) * acc, t0 * SR, 0.0)
    for c in range(2):
        b[c] = ds.fft_filter(b[c], hi=220)
    return b, 0.25


def stem_bass():
    b = ds.bus()
    if SAMPLES:                                     # timpani on root and fifth
        tp = sampler.timpani()
        for bar in range(ds.BARS):
            r = ROOTS[ds.chord_at(bar)[1]]
            r = r + 12 if r < 38 else r
            pat = [(0, 0, 1.0), (2, 7, 0.7)] + ([(3.5, 12, 0.45)] if bar % 2 and r + 12 <= 57 else [])
            for beat, iv, v in pat:
                ds.place(b, tp.note(r + iv, 1.8, 0.6) * v, (bar * BAR + beat * BEAT) * SR, -0.1)
        for c in range(2):
            b[c] = ds.fft_filter(b[c], lo=40, hi=900)
        return b, 0.25
    for bar in range(ds.BARS):
        r = ROOTS[ds.chord_at(bar)[1]]
        pat = [(0, 0, 1.0), (2, 7, 0.75)] + ([(3.5, 12, 0.5)] if bar % 2 else [])  # v2: was 8 eighths
        for beat, iv, v in pat:
            t0 = bar * BAR + beat * BEAT
            f = ds.mtof(r + iv)
            n = int(1.2 * SR)
            tt = np.arange(n) / SR
            sig = (ds.saw(f, n, rng.random()) + 0.8 * np.sin(2 * np.pi * f * tt)) \
                * np.exp(-tt / 0.45) * np.clip(tt / 0.008, 0, 1) * v
            ds.place(b, sig, t0 * SR, 0.0)
    for c in range(2):
        b[c] = ds.fft_filter(b[c], lo=45, hi=420)
    return b, 0.2


SCALE_PCS = {7, 9, 10, 0, 2, 3, 5}                   # G Aeolian


def stem_carp():
    """v4 counter-melody (was a counter-arpeggio, which doubled the bed's arpeggio in role and
    rhythm: Phillips' rule against the same motion in two layers). A bowed psaltery line: a long
    note on beat 1 and a passing note on beat 4 of every bar, moving by step through the chord
    tones, falling for two bars then rising for two. Plucked psaltery or synth without samples."""
    b = ds.bus()
    low = ds.bus()                                   # v5: the grounding string line, filtered apart
    bowed = sampler.psaltery_bowed() if SAMPLES else None
    cello = sampler.double_bass_arco() if SAMPLES and os.path.isdir(sampler.DBASS) else None
    prev, direction = 76, -1
    for bar in range(ds.BARS):
        name, notes = ds.chord_at(bar)[1], ds.chord_at(bar)[2]
        pcs = {n % 12 for n in notes}
        if bar % 2 == 0:
            direction = -direction
        tones = [m for m in range(70, 83) if m % 12 in pcs and m != prev]
        ahead = [m for m in tones if (m - prev) * direction > 0] or tones
        target = min(ahead, key=lambda m: abs(m - prev))
        scale = SCALE_PCS | ({8} if name == "Ab" else set())
        scale -= ({9} if name == "Ab" else set())
        nxt_pcs = {n % 12 for n in ds.chord_at(bar + 1)[2]} if bar + 1 < ds.BARS else pcs
        step = target + direction
        while step % 12 not in scale:
            step += direction
        passing = step if 70 <= step <= 84 else target
        for beat, m, dur, v in [(0, target, 2.6 * BEAT, 1.0), (3, passing, 0.9 * BEAT, 0.6)]:
            t0 = bar * BAR + beat * BEAT
            if bowed:
                sig = bowed.note(m, dur, 0.5)
                sig = sig * np.clip(np.arange(len(sig)) / (0.12 * SR), 0, 1) * v
            else:
                sig = ds.pluck(ds.mtof(m), 0.5, int((dur + 0.5) * SR)) * v
            ds.place(b, sig * 0.7, t0 * SR, 0.35)       # v5: psaltery 3 dB down
        if cello is not None:
            # the harmony, in the same layer as its melody (Phillips): a chord tone about a tenth
            # and an octave below the psaltery, held for the bar with a slow bow swell
            cands = [m for m in range(45, 61) if m % 12 in pcs]
            cm = min(cands, key=lambda m: (abs(m - (target - 15)), m))
            sig = cello.note(cm, BAR * 0.98, 0.6)
            sig = sig * np.clip(np.arange(len(sig)) / (0.4 * SR), 0, 1)
            ds.place(low, sig * 0.9, bar * BAR * SR, -0.3)
        prev = target
    for c in range(2):
        b[c] = ds.fft_filter(b[c], lo=500, hi=2300)      # v5: was 3000; less of the buzz
        low[c] = ds.fft_filter(low[c], lo=60, hi=1400)
    return b + low, 0.6


def stem_war():
    """War drums: two toms in a driving figure, a triplet roll into every fourth bar."""
    b = ds.bus()
    if SAMPLES:                                     # frame drums and a mallet tom
        dr = sampler.drums()
        low = lambda: dr.hit("frame_low", 1.6, 0.6)
        high = lambda: dr.hit("tom", 1.4, 0.6) * 0.8
    else:
        low = lambda: drum(105, 66, 0.22, 0.45, 900)
        high = lambda: drum(150, 98, 0.18, 0.45, 1300)
    figure = [(0, low, 1.0), (1.5, low, 0.7), (2, low, 0.9), (3.5, high, 0.5)]   # v2: was 7 hits a bar
    for bar in range(ds.BARS):
        hits = figure if bar % 8 != 7 else figure[:3] + [(3 + k / 3, high if k % 2 else low, 0.5 + k * 0.1)
                                                         for k in range(3)]
        for beat, fn, v in hits:
            ds.place(b, fn() * v, (bar * BAR + beat * BEAT + rng.normal(0, 0.004)) * SR,
                     -0.25 if fn is low else 0.25)
    for c in range(2):
        b[c] = ds.fft_filter(b[c], lo=55, hi=1100)
    return b, 0.3


def stem_horn():
    """Horn line: two-bar notes from the chord, moving by the smallest step (voice leading)."""
    b = ds.bus()
    hn = sampler.f_horn() if SAMPLES else None
    lo, hi = (50, 62) if hn else (55, 70)          # the sampled horn sits lower, where it is noble
    prev = 57 if hn else 62
    for bar in range(0, ds.BARS, 2):
        notes = ds.chord_at(bar)[2]
        cands = sorted({n % 12 + 12 * o for n in notes for o in range(3, 6)})
        cands = [c for c in cands if lo <= c <= hi]
        step = [c for c in cands if c != prev] or cands
        nxt = min(step, key=lambda c: (abs(c - prev), c))
        sig = hn.note(nxt, 2 * BAR - 0.1, 0.9) if hn else saw_note(ds.mtof(nxt), 2 * BAR - 0.1, 0.35, 0.9, vib=0.003)
        if hn:                                      # swell in, as a held horn would
            sig = sig * np.clip(np.arange(len(sig)) / (0.35 * SR), 0, 1)
        ds.place(b, sig, bar * BAR * SR, 0.2)
        prev = nxt
    for c in range(2):
        b[c] = ds.tv_lowpass(b[c], np.full(N, 1300.0), 0.9)
        b[c] = ds.fft_filter(b[c], lo=230)
    return b, 0.6


def stem_choir():
    ds.rng = np.random.default_rng(31)
    saved = list(ds.LV["choir"])
    ds.LV["choir"] = [1.0] * 8
    try:
        b = ds.choir_layer()
    finally:
        ds.LV["choir"] = saved
    for c in range(2):
        b[c] = ds.fft_filter(b[c], lo=380)
    return b, 0.0  # the choir layer already carries its own resonance; reverb added below lightly


def render_stems(d):
    os.makedirs(d, exist_ok=True)
    ds.rng = np.random.default_rng(ds.SEED)
    ir = ds.reverb_ir()
    bed = ds.render_premaster(False)
    np.save(f"{d}/bed.npy", bed.astype(np.float32))
    bed_rms = np.sqrt(np.mean(bed ** 2))
    opn = ds.render_premaster(True)
    # the open bed sits a little louder than the bed (it should lift, not jump)
    opn *= bed_rms / np.sqrt(np.mean(opn ** 2)) * 10 ** (2.5 / 20)
    np.save(f"{d}/open.npy", opn.astype(np.float32))
    for name, fn in zip(STEMS, [stem_pulse, stem_bass, stem_carp, stem_war, stem_horn, stem_choir]):
        print("stem", name)
        dry, send = fn()
        send = max(send, 0.35)
        wet = np.stack([oaconvolve(dry[c], ir[c])[:N] for c in range(2)])
        s = ds.fold(dry + wet * send * 0.6)
        s *= bed_rms / np.sqrt(np.mean(s ** 2)) * 10 ** (STEM_REL[name] / 20)
        np.save(f"{d}/{name}.npy", s.astype(np.float32))
    np.save(f"{d}/bed_rms.npy", np.array([bed_rms]))


# ---------------- tension drums (v4) ----------------
# A second ladder, driven by danger rather than skill: it climbs with time spent in a fight and
# with damage taken, and it uses the low, dark drums (bass drum, timpani, rolls) so it never
# doubles the combo ladder's frame drums and tom.
TENSION = ["t1", "t2", "t3", "t4"]
TENSION_REL = {"t1": -11, "t2": -10, "t3": -12, "t4": -9}


def tension_t1():
    """Heartbeat: a muted low frame drum, da-dum, on beat 1 of every bar."""
    b = ds.bus()
    dr = sampler.drums()
    for bar in range(ds.BARS):
        ds.place(b, dr.hit("frame_low_muted", 1.0, 0.4), bar * BAR * SR, -0.05)
        ds.place(b, dr.hit("frame_low_muted", 1.0, 0.4) * 0.7, (bar * BAR + 0.5 * BEAT) * SR, -0.05)
    for c in range(2):
        b[c] = ds.fft_filter(b[c], hi=350)
    return b, 0.2


def tension_t2():
    """Swells: a bass drum roll rising into every fourth bar, landing on a timpani root."""
    b = ds.bus()
    dr, tp = sampler.drums(), sampler.timpani()
    roll = dr.hit("bass_cresc")
    pk = int(np.argmax(np.abs(roll)))
    sw = int(1.9 * BAR * SR)
    seg = roll[max(0, pk - sw):pk + int(0.15 * SR)]
    seg = seg * np.clip(np.arange(len(seg)) / (0.6 * SR), 0, 1)
    for bar in range(3, ds.BARS, 4):
        land = (bar + 1) * BAR
        ds.place(b, seg, land * SR - (len(seg) - int(0.15 * SR)), 0.0)
        r = ROOTS[ds.chord_at((bar + 1) % ds.BARS)[1]]
        r = r + 12 if r < 38 else r
        ds.place(b, tp.note(r, 2.5, 0.8), land * SR, 0.0)
    for c in range(2):
        b[c] = ds.fft_filter(b[c], hi=700)
    return b, 0.3


def tension_t3():
    """Drive: soft eighths on the small frame drum, accents in a 3+3+2 grouping."""
    b = ds.bus()
    dr = sampler.drums()
    acc = [1.0, 0.45, 0.5, 0.9, 0.45, 0.5, 0.85, 0.5]
    for bar in range(ds.BARS):
        for i, v in enumerate(acc):
            t0 = bar * BAR + i * BEAT / 2 + rng.normal(0, 0.004)
            ds.place(b, dr.hit("frame_small", 0.8, 0.3) * v, t0 * SR, 0.3 if i % 2 else -0.3)
    for c in range(2):
        b[c] = ds.fft_filter(b[c], lo=90, hi=1600)
    return b, 0.25


def tension_t4():
    """Siege: bass drum thuds on beats 2 and 4 (the pulse owns 1 and 3) and a mallet-tom roll
    into every second bar."""
    b = ds.bus()
    dr = sampler.drums()
    for bar in range(ds.BARS):
        for beat, v in [(1, 0.8), (3, 1.0)]:
            ds.place(b, dr.hit("bass", 1.6, 0.6) * v, (bar * BAR + beat * BEAT) * SR, 0.0)
        if bar % 2 == 1:
            r = dr.hit("tom_roll")
            seg = r[:int(1.0 * BAR * SR)] * np.linspace(0.2, 1.0, int(1.0 * BAR * SR))[:len(r)]
            ds.place(b, seg * 0.7, (bar * BAR) * SR, -0.2)
    for c in range(2):
        b[c] = ds.fft_filter(b[c], lo=40, hi=1200)
    return b, 0.3


def ending_tag(t_bed):
    """A one-bar cadence for the end of a fight, in the chord that is sounding: a timpani root,
    a slow harp roll and a held horn, with a soft bass drum. In game: one per chord, pre-rendered."""
    name, notes = chord_at_time(t_bed)[1], chord_at_time(t_bed)[2]
    out = np.zeros(int(6 * SR))
    tp, hn, dr = sampler.timpani(), sampler.f_horn(), sampler.drums()
    r = ROOTS[name]
    r = r + 12 if r < 38 else r
    def put(sig, t, g):
        s0 = int(t * SR); out[s0:s0 + len(sig)] += sig[:len(out) - s0] * g
    put(tp.note(r, 3.5, 1.5), 0, 0.9)
    put(dr.hit("bass_soft", 3.0, 1.5), 0, 0.5)
    pcs = sorted({n % 12 for n in notes})
    chord = [m for m in range(50, 76) if m % 12 in pcs]
    for k, m in enumerate(chord[:6]):
        put(HARP.note(m, 4.0, 1.0), k * 0.07, 0.45)
    hm = min([m for m in range(50, 63) if m % 12 == r % 12])
    h = hn.note(hm, BAR, 1.2)
    put(h * np.clip(np.arange(len(h)) / (0.3 * SR), 0, 1), 0.05, 0.5)
    return out


# ---------------- the combo system, simulated ----------------

KEEP_TIME, LIVE_BEATS, FADE_IN, FADE_OUT, HOLD_OUT = 6.0, 2.0, 0.5, 3.0, 4.0
OPEN_IN, OPEN_OUT = 1.5, 6.0
DUCK_DB_PER_LAYER = 0.6
BED_DBFS = -23.0                    # v1 demos sat about 3 dB louder
LINGER_STEP, LINGER_MAX = 20.0, 2   # v4 tension: +1 every 20 s in a fight, at most 2 from time alone
HURT_WINDOW, HURT_MAX = 12.0, 2     # ...+1 for each hit taken in the last 12 s, at most 2
TENSION_IN, TENSION_OUT = 0.8, 5.0
TAG_FADE = 1.5                      # everything fades this fast under the ending tag


def _slew(q, up_t, dn_t, ctl):
    s = np.zeros(len(q)); up, dn = 1 / (up_t * ctl), 1 / (dn_t * ctl)
    for i in range(1, len(q)):
        s[i] = min(s[i - 1] + up, q[i]) if q[i] > s[i - 1] else max(s[i - 1] - dn, q[i])
    return s


def _quantise(g, times, start, unit, ctl):
    """Hold each rise back to the bed's next beat (unit=BEAT) or bar (unit=BAR)."""
    q = g.copy()
    for i in range(1, len(g)):
        if g[i] > g[i - 1]:
            nb = np.ceil((start + times[i]) / unit - 1e-9) * unit - start
            q[i:min(len(g), int(nb * ctl))] = 0.0
    return q


def simulate(combos, fight, dur, start, damage=()):
    """combos: hit times per combo (demo seconds); fight: (alert, end); damage: times the player
    is hit. Returns per-sample gains, the combo hits as (time, rung, finisher), the tension level
    over time and the ending tag's time."""
    ctl = 200
    n = int(dur * ctl)
    times = np.arange(n) / ctl
    f0, f1 = fight
    tag_t = np.ceil((start + f1) / (2 * BEAT)) * 2 * BEAT - start   # the tag lands on the next half bar (at most 1.8 s)
    tgt = {k: np.zeros(n) for k in STEMS + ["open"] + TENSION}
    hits, rung, last, events = [], 0, -1e9, []
    for combo in combos:
        kept = max(rung - 1, 0) if combo[0] - last < KEEP_TIME else 0
        for k, th in enumerate(combo):
            rung = kept + k + 1
            hits.append((th, rung, rung == OPEN_FROM or (rung > OPEN_FROM and k == len(combo) - 1)))
            events.append((th, rung))
        last = combo[-1]
        events.append((last + LIVE_BEATS * BEAT, -1))
    level = np.zeros(n)
    for i, t in enumerate(times):
        ended, cur = True, 0
        for te, r in events:
            if te > t:
                break
            ended = r == -1
            if r > 0:
                cur = r
        in_fight = f0 <= t < tag_t
        for k in STEMS:
            on = (not ended and cur >= STEM_FROM[k]) or (in_fight and STEM_FROM[k] <= 2 and cur >= STEM_FROM[k])
            tgt[k][i] = 1.0 if (on and t < tag_t) else 0.0
        tgt["open"][i] = 1.0 if (not ended and cur >= OPEN_FROM and t < tag_t) else 0.0
        if in_fight:
            lv = min(LINGER_MAX, int((t - f0) // LINGER_STEP)) + min(HURT_MAX, sum(1 for d in damage if t - HURT_WINDOW < d <= t))
            level[i] = min(4, lv)
            for j, k in enumerate(TENSION):
                tgt[k][i] = 1.0 if level[i] >= j + 1 else 0.0
    gains = {}
    t_s = np.arange(int(dur * SR)) / SR
    for k, g in tgt.items():
        tension = k in TENSION
        q = _quantise(g, times, start, BAR if tension else BEAT, ctl)
        up = OPEN_IN if k == "open" else (TENSION_IN if tension else FADE_IN)
        dn = OPEN_OUT if k == "open" else (TENSION_OUT if tension else (HOLD_OUT if STEM_FROM.get(k, 9) <= 2 else FADE_OUT))
        s = _slew(q, up, dn, ctl)
        after = times >= tag_t                                  # under the tag: a quick, even fade
        if after.any():
            i0 = int(np.argmax(after))
            s[i0:] = np.maximum(0, s[i0] - (times[i0:] - tag_t) / TAG_FADE) if s[i0] > 0 else 0
        gains[k] = np.interp(t_s, times, (1 - np.cos(np.pi * s)) / 2)
    return gains, hits, level, tag_t


HARP = sampler.folk_harp() if SAMPLES else None


def hit_note(t_bed, rung, finisher):
    """v2: each hit strums a soft three-note chord in the bed's current harmony. The voicing climbs
    one chord tone every two rungs from about D3, so it rises slowly and tops out around D5 after
    about 16 rungs instead of running off the top by rung 8."""
    pcs = sorted({n % 12 for n in chord_at_time(t_bed)[2]})
    tones = [m for m in range(48, 80) if m % 12 in pcs]
    lo = next(i for i, m in enumerate(tones) if m >= 50)
    top = max(i for i, m in enumerate(tones) if m <= 74) - 2
    base = min(lo + (rung - 1) // 2, top)
    chord = tones[base:base + 3]
    if finisher:                                      # the finisher adds the root an octave down
        root = next(m for m in range(36, 48) if m % 12 == ROOTS[chord_at_time(t_bed)[1]] % 12)
        chord = [root] + chord
    sig = np.zeros(int(3.0 * SR))
    for k, m in enumerate(chord):                     # a soft strum, low to high
        h = HARP.note(m, 2.6, 0.5) if HARP else harp(ds.mtof(m), 2.8, 0.3)
        h = h * (0.8 if m < 48 else 0.6)
        s0 = int(k * 0.018 * SR)
        sig[s0:s0 + len(h)] += h[:len(sig) - s0]
    sig = ds.fft_filter(sig, hi=2600)
    return sig * (0.85 if not finisher else 1.0)


def loop_slice(a, start, dur):
    s = int(start * SR)
    idx = (np.arange(int(dur * SR)) + s) % a.shape[1]
    return a[:, idx].astype(np.float64)


def demo(d, name, start, dur, combos, fight, damage=(), hit_db=-7):
    bed, opn = loop_slice(np.load(f"{d}/bed.npy"), start, dur), loop_slice(np.load(f"{d}/open.npy"), start, dur)
    bed_rms = float(np.load(f"{d}/bed_rms.npy")[0])
    gains, hits, level, tag_t = simulate(combos, fight, dur, start, damage)
    g = gains["open"]
    layers = sum(gains[k] for k in STEMS) + 0.7 * sum(gains[k] for k in TENSION)
    duck = 10 ** (-DUCK_DB_PER_LAYER * layers / 20)
    mix = (bed * np.sqrt(1 - g) + opn * np.sqrt(g)) * duck
    for k in STEMS + TENSION:
        mix += loop_slice(np.load(f"{d}/{k}.npy"), start, dur) * gains[k]
    ir = ds.reverb_ir(5.0, 5.0, 2.0)
    hb = np.zeros((2, mix.shape[1] + 6 * SR))
    for th, rung, fin in hits:
        sig = hit_note(start + th, rung, fin)
        s = int(th * SR)
        hb[:, s:s + len(sig)] += sig * 0.5
    hb = hb[:, :mix.shape[1]]
    hb *= bed_rms * 10 ** (hit_db / 20) / (np.sqrt(np.mean(hb[:, hb.any(0)] ** 2)) + 1e-9) * 0.6
    if tag_t < dur:                                       # the ending tag
        tg = ending_tag(start + tag_t)
        tg *= bed_rms * 10 ** (-3 / 20) / (np.sqrt(np.mean(tg[:int(2 * SR)] ** 2)) + 1e-9)
        s0 = int(tag_t * SR)
        e = min(hb.shape[1], s0 + len(tg))
        hb[:, s0:e] += tg[:e - s0]
    hw = np.stack([oaconvolve(hb[c], ir[c])[:hb.shape[1]] for c in range(2)])
    mix += hb + hw * 0.35
    t = np.arange(mix.shape[1]) / SR
    mix *= np.clip(t / 1.5, 0, 1) * np.clip((dur - t) / 4.0, 0, 1)
    gain = 10 ** (BED_DBFS / 20) / bed_rms
    lim = 10 ** (-3 / 20)
    out = ds.tape_master(mix, gain=1.0)
    out = lim * np.tanh(out * gain / lim)
    path = f"{d}/{name}.wav"
    ds.write_wav(path, out)
    # cue sheet: when each layer crosses half level, the tension level's steps, the tag
    cues = []
    for k in STEMS + ["open"] + TENSION:
        a = gains[k] > 0.5
        for i in np.flatnonzero(np.diff(a.astype(int))):
            cues.append(((i + 1) / SR, ("+" if a[i + 1] else "-") + k))
    for t_, c in sorted(cues):
        pass
    print(path, "| tag at %.1f s | max tension %d" % (tag_t, level.max()))
    print("   ", " ".join(f"{t_:.0f}{c}" for t_, c in sorted(cues)))


def pace(t0, count, gap, jitter=0.05):
    return [t0 + i * gap + rng.normal(0, jitter) * (i > 0) for i in range(count)]


def render_v4_stems(d):
    """Only what v4 changed: the counter-melody (stem 3) and the four tension layers."""
    ds.rng = np.random.default_rng(ds.SEED)
    ir = ds.reverb_ir()
    bed_rms = float(np.load(f"{d}/bed_rms.npy")[0])
    rels = dict(STEM_REL, **TENSION_REL)
    for name, fn in [("carp", stem_carp), ("t1", tension_t1), ("t2", tension_t2), ("t3", tension_t3), ("t4", tension_t4)]:
        print("stem", name)
        dry, send = fn()
        wet = np.stack([oaconvolve(dry[c], ir[c])[:N] for c in range(2)])
        st = ds.fold(dry + wet * max(send, 0.35) * 0.6)
        st *= bed_rms / np.sqrt(np.mean(st ** 2)) * 10 ** (rels[name] / 20)
        np.save(f"{d}/{name}.npy", st.astype(np.float32))


# ---------------- export for the game (music 2.0) ----------------
GAME_DIR = "audio/music/v2"
LAYERS = ["bed", "open"] + STEMS + TENSION          # the order of the synced streams in game


def _tape(x):
    """The bed's tape master without its saturation: the same periodic wow on every stem (so they
    stay sample-aligned) and the same band limits. Linear, so the game can sum the stems."""
    n = x.shape[1]
    t = np.arange(n) / SR
    d = (0.0009 * np.sin(2 * np.pi * round(0.4 * n / SR) * t * SR / n)
         + 0.00012 * np.sin(2 * np.pi * round(5.5 * n / SR) * t * SR / n)) * SR + 0.002 * SR
    idx = (np.arange(n) - d) % n
    ext = np.arange(n + 1)
    out = np.empty_like(x)
    for c in range(2):
        out[c] = ds.fft_filter(np.interp(idx, ext, np.append(x[c], x[c, 0])), lo=30, hi=8500)
    return out


def _ogg(path, x, q=4):
    import subprocess, tempfile
    tmp = tempfile.mktemp(suffix=".wav")
    ds.write_wav(tmp, x if x.ndim == 2 else np.stack([x, x]))
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", tmp, "-c:a", "libvorbis", "-q:a", str(q), path], check=True)
    os.remove(tmp)


def export_game(d, out):
    """Writes the game's music 2.0 files into `out` (the repo's audio/music/v2):
    layer_<name>.ogg   12 loops, all exactly the bed's length, one shared gain, in sync
    harp_<midi>.ogg    one harp note per MIDI note 36-84, reverb baked in (hit chords, flourish)
    tag_<chord>.ogg    the end-of-fight cadence for each chord in the table
    layers.json        bpm, loop length, the chord per bar, each chord's pitch classes and root,
                       and the levels and timings the game mirrors (combo_layers.gd)"""
    import json
    os.makedirs(out, exist_ok=True)
    bed_rms = float(np.load(f"{d}/bed_rms.npy")[0])
    gain = 10 ** (BED_DBFS / 20) / bed_rms
    peak = 0.0
    for name in LAYERS:
        x = _tape(np.load(f"{d}/{name}.npy").astype(np.float64)) * gain
        peak = max(peak, float(np.max(np.abs(x))))
        _ogg(f"{out}/layer_{name}.ogg", x)
        print("layer", name, "peak %.1f dBFS" % (20 * np.log10(np.max(np.abs(x)))))
    ir = ds.reverb_ir(5.0, 5.0, 2.0)
    # harp notes: the demo's hit chords, one note at a time, scaled so a three-note chord sits where
    # the demo put it (its RMS about BED_DBFS - 7 dB - 4.4 dB)
    probe = sum(np.pad(HARP.note(m, 2.6, 0.5) * 0.6, (int(k * 0.018 * SR), 0))[:int(3.0 * SR)]
                for k, m in enumerate([55, 58, 62]))
    probe = ds.fft_filter(probe, hi=2600)
    k_note = 10 ** ((BED_DBFS - 7 - 4.4) / 20) / np.sqrt(np.mean(probe[:int(2 * SR)] ** 2)) * 0.6
    for m in range(36, 85):
        x = ds.fft_filter(HARP.note(m, 2.6, 0.5), hi=2600)
        x = np.pad(x, (0, int(2.5 * SR)))
        st = np.stack([x, x])
        wet = np.stack([oaconvolve(x, ir[c])[:len(x)] for c in range(2)])
        y = (st + wet * 0.35) * k_note
        y *= np.clip((len(x) - np.arange(len(x))) / (1.0 * SR), 0, 1)
        _ogg(f"{out}/harp_{m}.ogg", y)
    # end-of-fight tags, one per chord
    chords = {}
    for bar, name, notes in ds.CHORDS:
        if name in chords:
            continue
        chords[name] = dict(pcs=sorted({n % 12 for n in notes}), root=ROOTS[name])
        tg = ending_tag(bar * BAR + 0.1)
        tg *= bed_rms * 10 ** (-3 / 20) / (np.sqrt(np.mean(tg[:int(2 * SR)] ** 2)) + 1e-9) * gain
        st = np.stack([tg, tg])
        wet = np.stack([oaconvolve(tg, ir[c])[:len(tg)] for c in range(2)])
        y = st + wet * 0.35
        y *= np.clip((len(tg) - np.arange(len(tg))) / (1.5 * SR), 0, 1)
        _ogg(f"{out}/tag_{name}.ogg", y)
    bars = [ds.chord_at(b)[1] for b in range(ds.BARS)]
    data = dict(bpm=ds.BPM, beat=BEAT, bar=BAR, bars=ds.BARS, loop=L / SR, layers=LAYERS,
                chord_by_bar=bars, chords=chords,
                stem_from=STEM_FROM, open_from=OPEN_FROM,
                peak_dbfs=round(20 * np.log10(peak), 2))
    json.dump(data, open(f"{out}/layers.json", "w"), indent=1)
    print("layers.json written; loudest layer peak %.1f dBFS" % (20 * np.log10(peak)))


if __name__ == "__main__":
    mode, d = sys.argv[1], sys.argv[2]
    if mode == "stems":
        render_stems(d)
        render_v4_stems(d)
    elif mode == "stems4":
        render_v4_stems(d)
    elif mode == "export":
        export_game(d, sys.argv[3] if len(sys.argv) > 3 else GAME_DIR)
    else:
        tag = sys.argv[3] if len(sys.argv) > 3 else "v5"
        # 7: hatchet in the quiet opening; alerted at 8 s, hit three times, fight over at 44 s
        c1 = [pace(10, 3, 1.37), pace(17.5, 5, 1.37), pace(29, 8, 1.37)]
        demo(d, f"combo_demo_7_hatchet_{tag}", 0.0, 72.0, c1, (8.0, 44.0), damage=[15.0, 24.0, 36.5])
        # 8: sickle in the melody section; broken combos, five hits taken, one long combo
        c2 = [pace(6, 2, 1.06), pace(10, 3, 1.06), pace(20, 2, 1.06), pace(29, 11, 1.06), pace(46, 4, 1.06)]
        demo(d, f"combo_demo_8_sickle_{tag}", 32 * BAR, 75.0, c2, (4.0, 54.0), damage=[8.0, 9.5, 22.0, 25.0, 41.0])
        # 9: attrition: a long, scrappy fight (short combos, many hits taken) from phrase 3
        c3 = [pace(8, 2, 1.37), pace(18, 3, 1.37), pace(31, 2, 1.37), pace(44, 4, 1.37), pace(60, 2, 1.37), pace(71, 3, 1.37)]
        demo(d, f"combo_demo_9_attrition_{tag}", 16 * BAR, 100.0, c3, (5.0, 84.0),
             damage=[12.0, 16.0, 27.0, 29.5, 38.0, 41.0, 52.0, 55.0, 57.0, 66.0, 69.0, 76.0])
