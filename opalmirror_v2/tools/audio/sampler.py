"""A small sampler over the CC0 instrument libraries (music 2.0, Dec 21 2026).

Libraries (CC0 1.0, no credit required), cloned outside the repo; point OM_SAMPLES at their parent:
    git clone --depth 1 https://github.com/sgossner/VCSL          (Versilian Community Sample Library)
    git clone --depth 1 https://github.com/sgossner/VSCO-2-CE     (VS Chamber Orchestra 2, Community Ed.)
Only rendered music goes into the game; the samples themselves stay out of the repo.

Pitch: VCSL's pitched instruments are named an octave below their sounding pitch (Folk Harp
"A#2" sounds A#3, MIDI 58), checked by measuring each file. Several VSCO horn files are named in
the wrong octave, so the horn uses a measured table. Timpani files are named by drum, not note,
so they use measured pitches too.
"""
import os, re, glob
import numpy as np
import soundfile as sf

SR = 44100
ROOT = os.environ.get("OM_SAMPLES", "/home/claude/libs")
VCSL = os.path.join(ROOT, "VCSL")
VSCO = os.path.join(ROOT, "VSCO-2-CE")
PC = {"C": 0, "C#": 1, "D": 2, "D#": 3, "E": 4, "F": 5, "F#": 6, "G": 7, "G#": 8, "A": 9, "A#": 10, "B": 11}
_cache = {}


def available():
    return os.path.isdir(VCSL) and os.path.isdir(VSCO)


def load(path):
    """Mono float at 44.1 kHz, leading silence trimmed (2 ms kept), peak 1."""
    if path in _cache:
        return _cache[path]
    x, sr = sf.read(path, dtype="float64", always_2d=True)
    x = x.mean(1)
    if sr != SR:
        n = int(len(x) * SR / sr)
        x = np.interp(np.arange(n) * sr / SR, np.arange(len(x)), x)
    pk = np.max(np.abs(x)) + 1e-12
    on = np.argmax(np.abs(x) > 0.02 * pk)
    x = x[max(0, on - int(0.002 * SR)):] / pk
    _cache[path] = x
    return x


def name_midi(fname, offset=12):
    m = re.search(r"_([A-G]#?)(-?\d)_", fname)
    return 12 * (int(m.group(2)) + 1) + PC[m.group(1)] + offset


class Inst:
    """Pitched multisample: {midi: [paths]} (paths are round-robins / velocity layers)."""

    def __init__(self, table, sustain=False, max_shift=6):
        self.table = {m: sorted(ps) for m, ps in table.items() if ps}
        self.keys = np.array(sorted(self.table))
        self.sustain = sustain
        self.max_shift = max_shift
        self.rr = 0

    def note(self, midi, dur=None, release=0.25, layer=None, rng=None):
        src = int(self.keys[np.argmin(np.abs(self.keys - midi))])
        ps = self.table[src]
        if layer is not None:
            p = ps[min(layer, len(ps) - 1)]
        else:
            p = ps[self.rr % len(ps)]
            self.rr += 1
        x = load(p)
        ratio = 2 ** ((midi - src) / 12)
        y = np.interp(np.arange(0, len(x) - 1, ratio), np.arange(len(x)), x)
        if dur is not None:
            n = int((dur + release) * SR)
            if len(y) < n and self.sustain:            # hold: loop the steady middle with crossfades
                a, b = int(len(y) * 0.35), int(len(y) * 0.8)
                seg = y[a:b]
                xf = int(0.08 * SR)
                while len(y) < n:
                    w = np.linspace(0, 1, xf)
                    y = np.concatenate([y[:-xf], y[-xf:] * (1 - w) + seg[:xf] * w, seg[xf:]])
            y = y[:n] if len(y) >= n else np.pad(y, (0, n - len(y)))
            t = np.arange(len(y)) / SR
            y = y * np.clip((dur + release - t) / release, 0, 1)
        return y


class Hits:
    """Unpitched one-shots: named groups of round-robin files."""

    def __init__(self, groups):
        self.groups = {k: sorted(v) for k, v in groups.items()}
        self.rr = {k: 0 for k in groups}

    def hit(self, name, length=None, fade=0.4):
        ps = self.groups[name]
        x = load(ps[self.rr[name] % len(ps)])
        self.rr[name] += 1
        if length is not None:
            n = int(length * SR)
            x = x[:n] if len(x) >= n else np.pad(x, (0, n - len(x)))
            t = np.arange(len(x)) / SR
            x = x * np.clip((length - t) / fade, 0, 1)
        return x


def _named(pattern, offset=12):
    table = {}
    for p in glob.glob(pattern):
        table.setdefault(name_midi(os.path.basename(p), offset), []).append(p)
    return table


def folk_harp():
    d = f"{VCSL}/Chordophones/Composite Chordophones/Folk Harp"
    return Inst(_named(f"{d}/EWHarp_Normal_*_v2_RR1.wav"))


def psaltery_pluck():
    d = f"{VCSL}/Chordophones/Zithers/Psaltery, Bowed and Plucked/Pluck"
    return Inst(_named(f"{d}/*.wav"))


def alto_recorder(vibrato=True):
    d = f"{VCSL}/Aerophones/Edge-blown Aerophones/Baroque Alto Recorder/{'SusVib' if vibrato else 'Sustain'}"
    return Inst(_named(f"{d}/*.wav"), sustain=True)


# measured sounding pitch of each VSCO horn sustain (the file names' octaves are unreliable)
HORN = {50: "D2", 53: "F2", 55: "G1", 57: "A2", 58: "A#1", 60: "C3"}


def f_horn():
    d = f"{VSCO}/Brass/F Horn/sus"
    table = {m: glob.glob(f"{d}/MOHorn_sus_{n}_v2_1.wav") + glob.glob(f"{d}/MOHorn_sus_{n}_v3_1.wav")
             for m, n in HORN.items()}
    return Inst(table, sustain=True)


# measured pitch of each VCSL timpani tuning (files are named by drum and tuning, not by note)
TIMPANI = {38: "1B", 40: "1C", 42: "1D", 43: "5A", 45: "2B", 46: "1A", 48: "3B", 49: "6F", 50: "6E",
           51: "6D", 53: "8A", 56: "8B", 57: "6J"}


def timpani():
    d = f"{VCSL}/Membranophones/Struck Membranophones/Timpani 2/Hit"
    table = {m: glob.glob(f"{d}/Timpani{n}_hit_v3_rr*_main.wav") for m, n in TIMPANI.items()}
    return Inst(table, max_shift=2)


def drums():
    m = f"{VCSL}/Membranophones/Struck Membranophones"
    return Hits({
        "bass_soft": glob.glob(f"{m}/Bass Drum 2/bassdrum_hit_mp*.wav") + glob.glob(f"{m}/Bass Drum 2/bassdrum_hit_pp*.wav"),
        "bass": glob.glob(f"{m}/Bass Drum 2/bassdrum_hit_mf*.wav"),
        "frame_low": glob.glob(f"{m}/Frame Drum/HDrumL_Hit_v*_rr*_Sum.wav"),
        "frame_low_muted": glob.glob(f"{m}/Frame Drum/HDrumL_HitMuted_v*_rr*_Sum.wav"),
        "frame_small": glob.glob(f"{m}/Frame Drum/HDrumS_HitMuted_v*_rr*_Sum.wav"),
        "tom": glob.glob(f"{m}/Tom 1/Mallet/TomH_HitM_v*_rr*_Mid.wav"),
        "tom_roll": glob.glob(f"{m}/Tom 1/Mallet/TomH_RollM_v*_rr*_Mid.wav"),
        "bass_cresc": glob.glob(f"{m}/Bass Drum 2/bassdrum_cresc_short.wav"),
    })


DBASS = os.path.join(ROOT, "dbass")    # D. Smolken double bass, CC0 (github.com/smpldsnds/sfzinstruments-dsmolken-double-bass)


def double_bass_arco():
    """Bowed double bass; names are sounding pitch (arco_g3 = G3, MIDI 55). Played high, in the
    cello's lower register, it stands in for a cello (no CC0 cello is reachable from here)."""
    table = {}
    for p in glob.glob(f"{DBASS}/arco/arco_*_mf_down.ogg"):
        m = re.match(r"arco_([a-g])(b?)(\d)_", os.path.basename(p))
        pc = PC[m.group(1).upper()] - (1 if m.group(2) else 0)
        table.setdefault(12 * (int(m.group(3)) + 1) + pc, []).append(p)
    return Inst(table, sustain=True)


def psaltery_bowed():
    d = f"{VCSL}/Chordophones/Zithers/Psaltery, Bowed and Plucked/LongBow"
    return Inst(_named(f"{d}/*.wav"), sustain=True)
