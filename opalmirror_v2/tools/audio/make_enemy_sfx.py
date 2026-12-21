"""Enemy tell sounds for the enemy rework (Drayton, Dec 2026).

    python3 tools/audio/make_enemy_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/enemy/*.wav, peaking at -3 dBFS like the Forge's files.
  scarab_buzz  the Scarab's dive wind-up (WIND_QUICK 0.9 s): wings rev up, the pitch and
               loudness climb to the moment it dives, so you can hear which one is coming.
  sand_blast   the Sand Sentry's Sandblast (WIND_STD 1.2 s wind-up, then the blast): a hiss of
               sand that climbs and thickens, then a hard, gritty burst.
  toad_slurp   the Toad Leaper's tongue wind-up (WIND_STD 1.2 s): wet bubbling that speeds up and
               rises, ending on a sharp smack as the tongue fires.
  toad_tongue  the tongue firing: a wet whip crack (0.4 s).
  toad_spring  the first hop leaving the ground: a rising grunt, a thump and a rush of air (0.5 s).
  toad_croak   the Toad Leaper's hop wind-up (WIND_STD 1.2 s): three low croaks, each higher and
               closer together, the last swelling into the leap.
  toad_swish   the Toad Leaper's swipe wind-up (WIND_STD 1.2 s): a low rustle drawing back, then a
               fast airy swish as the sweep comes.
  sentry_bolt_charge  the Sand Sentry's bolt wind-up (WIND_STD 1.2 s; Drayton, Dec 14 2026: it needed
               more wind-up): grit sucked in toward the eye, a rising whine that tightens and cuts
               off as the bolt fires.
  sentry_beam_charge  the Sand Sentry's beam wind-up (1.6 s): a low hum that swells and brightens
               with the eye's glow, a fast tremolo in the last third, cut as the arc releases.
  spore_web  the Spore Puffer's web, spit and spun (2.4 s, SporeWeb's timeline; Drayton, Dec 20 2026): a
               gurgle swelling, three wet pops as the pods leave the mouth, a silky whirr of plucks while
               the tentacles spin it, a creaking draw-back to the kick.
  web_launch   the kick sending the web off: a whip crack, a whoosh and a taut thrum (0.5 s).
  web_snap     the web snapped by a dash, a swing or a wall: a bright glassy pop with a sparkle (0.35 s).
  sand_wave_charge  the Dune Burrower rearing up for its Sand Wave (WIND_STD 1.2 s; Dec 20 2026): a deep
               groan under a hiss of sand pouring off it, both climbing, cut as the head comes down.
  sand_wave_slam    the head slamming into the sand and the wave rolling away (1.3 s): a heavy thud, then a
               gritty rumble that rolls off and fades.
  puffer_swell a dead Spore Puffer swelling to burst (1.7 s, DIE_SWELL to DIE_POP in spore_rig.py; Drayton,
               Dec 20 2026: make it obvious it died so you can get away): a stretching, rising groan of skin, a
               wet throb quickening with the model's (3 to 16 a second) and a hiss of gas building to the burst.
  wisp_sight   the Crystal Wisp's Sight lance wind-up (WIND_STD 1.2 s; Dec 20 2026): its rings whirring up
               round the eye, a glassy tone climbing with the spin, slowing to a hard click at 0.9 s as the
               aim locks, then a thin trembling whine held to the shot.
  wisp_lance   the lance firing: a bright crack and a falling glassy sizzle (0.6 s).
  wisp_ring_charge  the Ring saw wind-up (1.2 s): the outer ring spun up flat, a whirr speeding up under a
               rising ring tone, swept off with a whoosh as it is flung.
  wisp_ring_whirr   the thrown ring in flight (1 s, loops seamlessly): a buzzing glassy hum.
  wisp_ring_catch   the ring docking back round the eye: a double glass clink (0.35 s).
  wisp_volley_charge  the Shard volley wind-up (1.2 s): tinkling chimes gathering, faster and higher.
  wisp_shard   one shard leaving (0.3 s): a sharp zip and ting.
  wisp_regrow  the shards growing back while its cage is open (2.4 s): soft crystalline crackles and
               tinkles, rising and settling.
  wisp_grounded  knocked out of the air by an air strike: a glassy clatter onto the floor (0.7 s).
  wisp_blink   the eye shutting and the wisp folding away: a shimmering inhale (0.4 s).
  wisp_glint   the glint where it will reappear: a bright high chime with a sparkle (0.6 s).
  vine_whip_low  the Vine Lasher coiling for its low sweep (WIND_STD 1.2 s; Dec 20 2026): a woody creak that
               bends DOWN as the stalk winds low to one side, under a dry leafy rustle, swelling into the swing.
  vine_whip_high the Lasher rearing for the high snap (WIND_QUICK 0.9 s): the same creak bending UP, tighter,
               over a rising hiss, so the pitch says where the trap will come (low: jump, high: duck).
  vine_chomp     the trap biting into the floor (0.7 s): a hard woody clack of the jaws, a dull earthy thud and
               soil pattering down.
  opal_slam_cue  the Opalbuster raising its club for the Rampage's overhead slam (WIND_STD 1.2 s; Dec 20 2026): a
               grunt that swells under a crystal grinding, ringing partials climbing as the club goes up.
  opal_low_cue   the Rampage's low sweep wind-up (WIND_QUICK 0.9 s): a heavy scrape whose ring bends DOWN as the
               club drops to the floor (the Vine Lasher's rule: down = low, jump it).
  opal_high_cue  the Rampage's haymaker wind-up (WIND_QUICK 0.9 s): the ring bends UP over a rising whistle of air
               (up = high, duck under it).
  opal_wreck     the Wrecker charge's wind-up (WIND_HEAVY 2.0 s), the first combo breaker's sound: a rough bellow,
               two hoof scrapes, and under them a dissonant crystal drone (a beating tritone) swelling to a shriek
               as it launches. Breakers keep that drone so they read apart from every other cue.
  opal_pillar    a thrown crystal growing into a pillar where it lands (0.6 s): a fast glassy crackle, a cluster of
               chimes and a thud.
  opal_crash     the Wrecker slamming into a wall or pillar (0.9 s): a heavy crunch and shattering crystal.
  geo_ring_low   the Elder Geodeback's shell-phase rings (AbShellPhase; Dec 20 2026), each 2.4 s and played from its
  geo_ring_high  end back as long as that wind-up runs (1.2-2.4 s), so every one climbs to its release. low (jump):
  geo_ring_wall  stone grinding round faster and faster, its ring bending DOWN; high (duck): a crystal hum and gathering
               chimes bending UP (the Lasher's rule); wall (dash): a deep rumble swelling under spreading crackles and a
               quickening heartbeat thud, no pitch bend.
  geo_plate_hit  a hit wearing down a Geodeback shell plate (PlateShell; Drayton, Dec 21 2026: hitting the shell
               "doesn't feel heavy or impactful enough"): a deep stone thump with a short crunch and a grit tail.
  geo_stone_fall one stone of a plate cracking off and tumbling away (0.7 s): a sharp crack, then clattering bounces.
"""
import math
import os
import wave

import numpy as np

SR = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "audio", "sfx", "enemy")


def _write(name: str, x: np.ndarray) -> None:
    x = x / max(np.max(np.abs(x)), 1e-9) * 10 ** (-3 / 20)
    data = (x * 32767).astype(np.int16)
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())
    print("wrote", os.path.normpath(path))


def scarab_buzz(length: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(7)
    # buzzing body: a few harmonics of a climbing fundamental (130 -> 290 Hz)
    f0 = 130 + 160 * u ** 1.6
    ph = 2 * np.pi * np.cumsum(f0) / SR
    tone = sum(np.sin(k * ph) / k ** 1.1 for k in range(1, 9))
    # wing beats: amplitude flutter speeding up (35 -> 75 Hz)
    fw = 35 + 40 * u
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(fw) / SR) ** 2
    noise = rng.standard_normal(t.size)
    noise = np.convolve(noise, np.ones(6) / 6, mode="same") * 0.25
    env = (0.15 + 0.85 * u ** 1.3) * np.minimum(1.0, (length - t) / 0.03)   # swell, then cut as it dives
    env *= np.minimum(1.0, t / 0.04)
    return (tone + noise) * flutter * env


def sand_blast(windup: float = 1.2, tail: float = 0.55) -> np.ndarray:
    n_w = int(SR * windup)
    n_t = int(SR * tail)
    rng = np.random.default_rng(11)
    t = np.arange(n_w) / SR
    u = t / windup
    noise = rng.standard_normal(n_w)
    # hiss: noise through a rising band (a crude moving one-pole high/low pair)
    out = np.zeros(n_w)
    lo = hi = 0.0
    for i in range(n_w):
        a_lo = 0.08 + 0.35 * u[i]           # brighter as it builds
        lo += a_lo * (noise[i] - lo)
        hi += 0.02 * (lo - hi)
        out[i] = lo - hi
    grit = (rng.random(n_w) < 0.002 + 0.02 * u) * rng.standard_normal(n_w) * 1.5
    swell = (0.1 + 0.9 * u ** 2) * np.minimum(1.0, t / 0.05)
    wind = (out + grit * 0.3) * swell * 0.7
    # the blast: a low thump and a wash of grit, decaying
    tt = np.arange(n_t) / SR
    thump = np.sin(2 * np.pi * (70 - 30 * tt / tail) * tt) * np.exp(-tt * 9)
    wash = rng.standard_normal(n_t)
    wash = np.convolve(wash, np.ones(3) / 3, mode="same") * np.exp(-tt * 6)
    burst = thump * 1.4 + wash * 0.9
    return np.concatenate([wind, burst])


def toad_slurp(length: float = 1.2) -> np.ndarray:
    """Tongue wind-up. Measured Dec 18 2026: the first version sat 16 dB under the croak (sparse
    blips, energy under 600 Hz), so it was lost at the toad's 5 m. Now a wet inward gulp: a
    pulsed, band-passed hiss that rises (the breath drawn in) under denser, brighter bubbles,
    swelling to the moment the tongue fires (toad_tongue plays there)."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(23)
    out = np.zeros(t.size)
    k = 0.0
    while k < length - 0.06:
        uu = k / length
        n0 = int(k * SR)
        n = int(SR * 0.06)
        tt = np.arange(n) / SR
        f = 420 + 900 * uu + rng.uniform(-80, 80)
        blip = np.sin(2 * np.pi * (f + 1600 * tt) * tt) * np.exp(-tt * 55) * (0.65 + 0.35 * uu)
        m = max(0, min(n, t.size - n0))
        out[n0:n0 + m] += blip[:m]
        k += 0.075 - 0.045 * uu + rng.uniform(0, 0.012)
    # the breath: noise through a band that climbs 700 -> 2400 Hz, fluttering faster as it builds
    noise = rng.standard_normal(t.size)
    fc = 700 + 1700 * u ** 1.5
    ph = 2 * np.pi * np.cumsum(fc) / SR
    lp = np.convolve(noise, np.ones(48) / 48, mode="same")          # slow part of the noise
    hiss = lp * np.sin(ph) * 6.0                                      # shifted up to the band
    flutter = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(14 + 22 * u) / SR)
    hiss *= flutter * (0.5 + 0.5 * u ** 1.3)
    env = np.minimum(1.0, t / 0.04) * np.minimum(1.0, (length - t) / 0.03)
    return (out * 0.8 + hiss) * env


def toad_tongue(length: float = 0.4) -> np.ndarray:
    """The tongue firing: a wet whip. A fast falling chirp (the tongue leaving), a sharp crack
    and a short sticky tail."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(29)
    f = 2600 * np.exp(-t * 14) + 320
    chirp = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 11)
    crack = rng.standard_normal(t.size) * np.exp(-t * 90) * 1.4
    wet = np.convolve(rng.standard_normal(t.size), np.ones(12) / 12, mode="same")
    wet *= np.exp(-t * 9) * (0.5 + 0.5 * np.sin(2 * np.pi * 38 * t)) * 1.2
    env = np.minimum(1.0, t / 0.003) * np.minimum(1.0, (length - t) / 0.05)
    return (chirp + crack + wet) * env


def toad_spring(length: float = 0.5) -> np.ndarray:
    """The hop leaving the ground: a short grunt jumping up in pitch, a thump from the legs and a
    rush of air as it goes up."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(37)
    f0 = 150 + 260 * np.minimum(1.0, t / 0.12)
    ph = 2 * np.pi * np.cumsum(f0) / SR
    grunt = sum(np.sin(k * ph) / k for k in range(1, 9)) * np.exp(-t * 12)
    grunt *= 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 34 * t))
    thump = np.sin(2 * np.pi * (90 * np.exp(-t * 20) + 45) * t) * np.exp(-t * 26) * 1.2
    air = np.convolve(rng.standard_normal(t.size), np.ones(6) / 6, mode="same")
    air *= smooth(t, 0.02, 0.16) * np.exp(-np.maximum(t - 0.16, 0) * 9) * 0.9
    env = np.minimum(1.0, t / 0.004) * np.minimum(1.0, (length - t) / 0.06)
    return (grunt + thump + air) * env


def toad_croak(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    out = np.zeros(t.size)
    rng = np.random.default_rng(31)
    # three croaks: a buzzy low tone with a fast pulse, each higher and the gaps shorter
    starts = [0.0, 0.42, 0.74]
    lens = [0.3, 0.26, 0.46]
    for i, (s0, ln) in enumerate(zip(starts, lens)):
        n0 = int(s0 * SR)
        n = int(ln * SR)
        tt = np.arange(n) / SR
        f0 = 85 + 25 * i + 40 * (tt / ln) * (i == 2)
        ph = 2 * np.pi * np.cumsum(f0) / SR
        # harmonics up to ~2 kHz with a throaty peak near 700 Hz: the low tone alone (85-135 Hz)
        # measured 14 dB quieter to the ear in the first croak than in the last
        tone = sum(np.sin(k * ph) / k * (1.0 + 3.0 * np.exp(-((k * (85 + 25 * i) - 700) / 350) ** 2))
                   for k in range(1, 17))
        pulse = 0.5 + 0.5 * np.sign(np.sin(2 * np.pi * 28 * tt))
        env = np.minimum(1.0, tt / 0.02) * np.minimum(1.0, (ln - tt) / 0.05)
        env *= 0.8 + 0.2 * i
        out[n0:n0 + n] += tone * (0.6 + 0.4 * pulse) * env
    out += np.convolve(rng.standard_normal(t.size), np.ones(8) / 8, mode="same") * 0.05
    return out


def toad_swish(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(41)
    noise = rng.standard_normal(t.size)
    # draw back: a low, slow rustle
    rustle = np.convolve(noise, np.ones(60) / 60, mode="same") * (0.5 + 0.5 * np.sin(2 * np.pi * 9 * t) ** 2)
    rustle *= np.minimum(1.0, t / 0.08) * (1.0 - smooth(u, 0.75, 0.85)) * 2.0
    # the swish: band-passed noise sweeping up fast over the last 0.2 s
    sw = np.zeros(t.size)
    lo = hi = 0.0
    for i in range(t.size):
        if u[i] < 0.8:
            continue
        k = (u[i] - 0.8) / 0.2
        a = 0.05 + 0.5 * k
        lo += a * (noise[i] - lo)
        hi += 0.03 * (lo - hi)
        sw[i] = (lo - hi) * np.sin(np.pi * k) * 1.8
    return rustle + sw


def sentry_bolt_charge(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(23)
    # rising whine (420 -> 1250 Hz), thin and a little reedy
    f0 = 420 + 830 * u ** 1.8
    ph = 2 * np.pi * np.cumsum(f0) / SR
    whine = np.sin(ph) + 0.35 * np.sin(2 * ph) + 0.15 * np.sin(3 * ph)
    # grit: sparse clicks getting denser, like sand drawn into the eye
    clicks = (rng.random(t.size) < (0.002 + 0.02 * u ** 2)).astype(float)
    clicks = np.convolve(clicks * rng.standard_normal(t.size), np.exp(-np.arange(60) / 8.0), mode="same")
    env = (0.1 + 0.9 * u ** 1.5) * np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.02)
    return (0.6 * whine * (0.3 + 0.7 * u) + 0.5 * clicks) * env


def sentry_beam_charge(length: float = 1.6) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(29)
    # low hum that brightens: fundamental 90 -> 150 Hz, upper harmonics fade in
    f0 = 90 + 60 * u
    ph = 2 * np.pi * np.cumsum(f0) / SR
    hum = sum(np.sin(k * ph) * (u ** (0.4 * (k - 1))) / k for k in range(1, 8))
    # a fast tremolo in the last third (12 -> 30 Hz) says "about to release"
    ft = 12 + 18 * smooth(u, 0.6, 1.0)
    trem = 1.0 - 0.45 * smooth(u, 0.6, 0.75) * (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(ft) / SR))
    hiss = np.convolve(rng.standard_normal(t.size), np.ones(3) / 3, mode="same") * 0.12 * u
    env = (0.2 + 0.8 * u ** 1.2) * np.minimum(1.0, t / 0.08) * np.minimum(1.0, (length - t) / 0.02)
    return (hum * trem + hiss) * env


def spore_web(length: float = 2.4) -> np.ndarray:
    """The whole spin, timed to SporeWeb's timeline: a gurgle swelling (0-0.45 s), three wet pops as the pods
    leave the mouth (SPIT_AT 0.45, 0.65, 0.85), a silky whirr of threads being drawn (SPIN 1.1-2.1, plucks speeding
    up and rising), then a creaking draw-back (2.1-2.4), cut as the kick sends it (web_launch)."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(31)
    x = np.zeros(t.size)

    def put(at, y):
        i0 = int(at * SR)
        n = min(y.size, t.size - i0)
        x[i0:i0 + n] += y[:n]

    # gurgle: a low throat tone wobbling, swelling into the spits and gone by the spinning
    f0 = 85 + 40 * smooth(t, 0.0, 0.9)
    ph = 2 * np.pi * np.cumsum(f0) / SR
    gurgle = (np.sin(ph) + 0.4 * np.sin(2 * ph)) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t)) * 0.6
    gurgle *= smooth(t, 0.0, 0.2) * (1 - smooth(t, 0.9, 1.3))
    # bubbles over the gurgle
    nxt = 0.05
    while nxt < 0.9:
        n = int(SR * 0.05)
        tt = np.arange(n) / SR
        f = (300 + 400 * nxt + rng.uniform(-60, 60)) * (1 + 1.8 * tt / 0.05)
        put(nxt, np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.012) * 0.6)
        nxt += rng.uniform(0.04, 0.09)
    # three wet pops, each a little higher
    for j, at in enumerate((0.45, 0.65, 0.85)):
        n = int(SR * 0.12)
        tt = np.arange(n) / SR
        f = (190 + 50 * j) * (1 + 3.5 * tt / 0.12)
        pop = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-tt / 0.03)
        slap = rng.standard_normal(n) * np.exp(-tt / 0.006) * 0.4
        put(at, (pop + slap) * 0.8)
    # spinning: silky plucks speeding up (8 -> 30 a second) and rising, over a soft airy whirr
    nxt = 1.1
    while nxt < 2.1:
        k = (nxt - 1.1) / 1.0
        n = int(SR * 0.04)
        tt = np.arange(n) / SR
        f = 900 + 900 * k + rng.uniform(-80, 80)
        put(nxt, np.sin(2 * np.pi * f * tt) * np.exp(-tt / 0.008) * (0.6 + 0.2 * k))
        nxt += 1.0 / (8 + 22 * k) * rng.uniform(0.8, 1.2)
    air = np.convolve(rng.standard_normal(t.size), np.ones(6) / 6, mode="same")
    whirr = air * (0.6 + 0.4 * np.sin(2 * np.pi * (4 + 6 * smooth(t, 1.1, 2.1)) * t))
    whirr *= smooth(t, 1.0, 1.2) * (1 - smooth(t, 2.05, 2.2)) * 0.55
    # the draw-back: a stretching creak rising in pitch to the kick
    fc = 140 + 260 * smooth(t, 2.05, 2.4)
    creak = np.sign(np.sin(2 * np.pi * np.cumsum(fc) / SR)) * (0.5 + 0.5 * np.sin(2 * np.pi * 37 * t))
    creak = np.convolve(creak, np.ones(8) / 8, mode="same") * smooth(t, 2.0, 2.25) * 0.6
    env = np.minimum(1.0, (length - t) / 0.02)
    return (x + gurgle + whirr + creak) * env


def web_launch(length: float = 0.5) -> np.ndarray:
    """The kick: a wet tentacle whip crack, then the web whooshing off with a low taut thrum."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(32)
    crack = rng.standard_normal(t.size) * np.exp(-t / 0.01)
    crack = np.convolve(crack, np.ones(3) / 3, mode="same")
    f = 320 * (1 - 0.5 * smooth(t, 0.0, 0.3))
    thwip = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.06) * 0.7
    thrum = np.sin(2 * np.pi * 110 * t) * (0.5 + 0.5 * np.sin(2 * np.pi * 18 * t)) * np.exp(-t / 0.18) * 0.5
    air = np.convolve(rng.standard_normal(t.size), np.ones(3) / 3, mode="same")
    whoosh = air * np.exp(-((t - 0.1) / 0.1) ** 2) * 0.55
    env = np.minimum(1.0, (length - t) / 0.05)
    return (crack * 0.8 + thwip + thrum + whoosh) * env


def web_snap(length: float = 0.35) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(33)
    # glassy pop: a quick bright tap plus two ringing partials, then a sparkle of high blips
    click = rng.standard_normal(t.size) * np.exp(-t / 0.004)
    ring = sum(np.sin(2 * np.pi * f * t) * np.exp(-t / d) * a
               for f, d, a in ((1320, 0.09, 0.6), (2190, 0.06, 0.4), (3460, 0.04, 0.25)))
    spark = np.zeros(t.size)
    for at in (0.03, 0.06, 0.09, 0.13):
        i0 = int(at * SR)
        n = int(SR * 0.04)
        tt = np.arange(n) / SR
        spark[i0:i0 + n] += np.sin(2 * np.pi * rng.uniform(3000, 4800) * tt) * np.exp(-tt / 0.008) * 0.25
    return click * 0.5 + ring + spark


def _band(noise: np.ndarray, a_lo, a_hi) -> np.ndarray:
    """Noise through a one-pole low-pass (a_lo, per sample or fixed) minus a slower one (a_hi): a rough band."""
    a_lo = np.broadcast_to(np.asarray(a_lo, float), noise.shape)
    out = np.zeros_like(noise)
    lo = hi = 0.0
    for i in range(noise.size):
        lo += a_lo[i] * (noise[i] - lo)
        hi += a_hi * (lo - hi)
        out[i] = lo - hi
    return out


def sand_wave_charge(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(23)
    # a groan: a low fundamental bending up (55 -> 95 Hz), a few rough harmonics, wobbling
    f0 = 55 + 40 * u ** 1.4 + 3 * np.sin(2 * np.pi * 6 * t)
    ph = 2 * np.pi * np.cumsum(f0) / SR
    groan = sum(np.sin(k * ph + 0.3 * k) / k ** 0.9 for k in range(1, 7))
    groan *= 0.8 + 0.2 * np.sin(2 * np.pi * 9 * t)
    # sand pouring off it: a hiss band brightening as it rears
    hiss = _band(rng.standard_normal(t.size), 0.05 + 0.3 * u, 0.02)
    grit = (rng.random(t.size) < 0.003 + 0.02 * u) * rng.standard_normal(t.size)
    env = (0.25 + 0.75 * u ** 1.5) * np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.03)
    return (groan * 0.55 + hiss * 1.6 + grit * 0.4) * env


def sand_wave_slam(length: float = 1.3) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(29)
    thud = np.sin(2 * np.pi * (62 - 28 * np.minimum(t / 0.3, 1.0)) * t) * np.exp(-t * 11)
    crack = _band(rng.standard_normal(t.size), 0.5, 0.05) * np.exp(-t * 30)
    # the wave rolling off: a gritty rumble, rough at first, thinning and fading
    rumble = _band(rng.standard_normal(t.size), 0.04, 0.004) * 6.0
    rumble *= (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 7 * t))) * np.minimum(1.0, t / 0.06) * np.exp(-t * 2.2)
    hiss = _band(rng.standard_normal(t.size), 0.25, 0.03) * np.exp(-t * 3.0) * 0.8
    tail = np.minimum(1.0, (length - t) / 0.1)
    return (thud * 1.5 + crack * 0.8 + rumble + hiss) * tail


def puffer_swell(length: float = 1.7) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(34)
    k = smooth(t, 0.0, length)
    # the throb: the model's beat, 3 -> 16 a second
    beat = 0.5 + 0.5 * np.sin(2 * np.pi * (3 * t + 6.5 * t * t / length))
    # stretching skin: a buzzy groan rising from 70 to 260 Hz, rough like a balloon being rubbed
    f = 70 + 190 * k ** 1.5
    ph = 2 * np.pi * np.cumsum(f) / SR
    groan = np.tanh(2.5 * (np.sin(ph) + 0.5 * np.sin(2 * ph + 0.3)))
    groan *= 0.5 + 0.5 * np.sin(2 * np.pi * 31 * t)                # the creak's grain
    groan = np.convolve(groan, np.ones(5) / 5, mode="same") * (0.35 + 0.65 * beat) * (0.4 + 0.6 * k)
    # wet bubbling in time with the throb
    bub = np.zeros(t.size)
    nxt = 0.02
    while nxt < length - 0.05:
        n = int(SR * 0.04)
        tt = np.arange(n) / SR
        ff = (250 + 500 * nxt / length + rng.uniform(-50, 50)) * (1 + 2.0 * tt / 0.04)
        i0 = int(nxt * SR)
        m = min(n, t.size - i0)
        bub[i0:i0 + m] += (np.sin(2 * np.pi * np.cumsum(ff) / SR) * np.exp(-tt / 0.01))[:m] * 0.5
        nxt += 1.0 / (6 + 18 * nxt / length) * rng.uniform(0.7, 1.2)
    # gas hissing out, building to the burst
    hiss = rng.standard_normal(t.size)
    hiss = hiss - np.convolve(hiss, np.ones(4) / 4, mode="same")          # bright
    hiss *= smooth(t, 0.3, length) ** 1.5 * (0.6 + 0.4 * beat) * 0.6
    env = smooth(t, 0.0, 0.08) * np.minimum(1.0, (length - t) / 0.015)
    return (groan * 0.8 + bub + hiss) * env


def _creak(t: np.ndarray, rate: np.ndarray, body: np.ndarray, rng) -> np.ndarray:
    """Stick-slip friction: clicks at `rate` per second, each ringing a woody resonance at `body` Hz."""
    ph = np.cumsum(rate) / SR
    clicks = np.diff(np.floor(ph), prepend=0.0) * (0.6 + 0.4 * rng.random(t.size))
    out = np.zeros(t.size)
    y1 = y2 = 0.0
    for i in range(t.size):                      # a two-pole resonator whose pitch follows `body`
        w = 2 * np.pi * body[i] / SR
        r = 0.985
        y = clicks[i] + 2 * r * np.cos(w) * y1 - r * r * y2
        y2, y1 = y1, y
        out[i] = y
    return out / (np.max(np.abs(out)) + 1e-9)


def vine_whip_low(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(53)
    creak = _creak(t, 38 - 14 * u, 520 - 300 * u ** 1.3, rng)                 # bends down as it coils low
    rustle = _band(rng.standard_normal(t.size), 0.12, 0.02) * (0.6 + 0.4 * np.sin(2 * np.pi * 11 * t) ** 2)
    swish = _band(rng.standard_normal(t.size), 0.04 + 0.12 * smooth(u, 0.8, 1.0), 0.01) * smooth(u, 0.78, 0.98) * 2.5
    env = (0.35 + 0.65 * u) * np.minimum(1.0, t / 0.06) * np.minimum(1.0, (length - t) / 0.02)
    return (creak * 0.8 + rustle * 1.4 + swish) * env


def vine_whip_high(length: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(59)
    creak = _creak(t, 30 + 40 * u, 320 + 620 * u ** 1.2, rng)                 # bends up, tightening, as it rears
    hiss = _band(rng.standard_normal(t.size), 0.08 + 0.4 * u, 0.03) * (0.3 + 0.7 * u ** 1.5) * 1.6
    rustle = _band(rng.standard_normal(t.size), 0.15, 0.03) * (1.0 - u) * 0.8
    env = (0.4 + 0.6 * u) * np.minimum(1.0, t / 0.04) * np.minimum(1.0, (length - t) / 0.02)
    return (creak * 0.8 + hiss + rustle) * env


def vine_whip_low_q() -> np.ndarray:
    """vine_whip_low at the second wind-up's length (the High-low whip can come high first)."""
    return vine_whip_low(0.9)


def vine_whip_high_l() -> np.ndarray:
    """vine_whip_high at the first wind-up's length."""
    return vine_whip_high(1.2)


def vine_chomp(length: float = 0.7) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(61)
    clack = sum(np.sin(2 * np.pi * f * t) * np.exp(-t * d) for f, d in ((870, 55), (1430, 70), (2310, 90)))
    clack += _band(rng.standard_normal(t.size), 0.45, 0.08) * np.exp(-t * 80) * 1.5
    thud = np.sin(2 * np.pi * (85 - 35 * np.minimum(t / 0.2, 1.0)) * t) * np.exp(-t * 14) * 1.6
    soil = (rng.random(t.size) < 0.004 * np.exp(-t * 4)) * rng.standard_normal(t.size)
    soil = np.convolve(soil, np.exp(-np.arange(120) / 25.0), mode="same") * 0.5
    crumble = _band(rng.standard_normal(t.size), 0.1, 0.01) * np.exp(-t * 5) * 1.2
    return (clack * 0.9 + thud + soil + crumble) * np.minimum(1.0, (length - t) / 0.05)


def _ring(t: np.ndarray, freqs, decay: float, bend=None) -> np.ndarray:
    """Inharmonic crystal partials, each decaying; `bend` (array, ratio over time) glides them all."""
    b = np.ones(t.size) if bend is None else bend
    out = np.zeros(t.size)
    for i, f in enumerate(freqs):
        out += np.sin(2 * np.pi * np.cumsum(f * b) / SR + i) / (1 + 0.4 * i)
    return out * np.exp(-t * decay)


def _grunt(t: np.ndarray, f0: np.ndarray, rng) -> np.ndarray:
    """A rough throaty voice: a buzzy low fundamental through two loose formants."""
    ph = 2 * np.pi * np.cumsum(f0 * (1 + 0.02 * rng.standard_normal(t.size).cumsum() / np.sqrt(t.size))) / SR
    buzz = np.tanh(3.0 * (np.sin(ph) + 0.6 * np.sin(2 * ph + 0.4) + 0.3 * np.sin(3 * ph + 1.1)))
    rough = _band(rng.standard_normal(t.size), 0.08, 0.01) * 0.6
    return np.convolve(buzz + rough, np.ones(9) / 9, mode="same")


def opal_slam_cue(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(71)
    grunt = _grunt(t, 70 + 30 * u ** 1.5, rng) * smooth(u, 0.0, 0.3) * (0.5 + 0.5 * u)
    grind = _band(rng.standard_normal(t.size), 0.06 + 0.25 * u, 0.02) * (0.5 + 0.5 * np.sin(2 * np.pi * 13 * t) ** 2)
    ring = _ring(t, (1310, 1975, 2830, 3620), 0.0, 1.0 + 0.35 * u ** 1.3) * (0.15 + 0.5 * u ** 2)
    whomp = _band(rng.standard_normal(t.size), 0.03 + 0.1 * u, 0.008) * smooth(u, 0.75, 0.98) * 3.0
    env = np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.02)
    return (grunt * 0.7 + grind * 1.2 + ring * 0.25 + whomp) * env


def opal_low_cue(length: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(73)
    scrape = _creak(t, 46 - 18 * u, 640 - 380 * u ** 1.2, rng)                # bends down as the club drops low
    grind = _band(rng.standard_normal(t.size), 0.05 + 0.04 * (1 - u), 0.01) * 1.4
    ring = _ring(t, (1180, 1760, 2550), 0.0, 1.15 - 0.4 * u) * 0.25
    grunt = _grunt(t, 95 - 25 * u, rng) * 0.35
    env = (0.4 + 0.6 * u) * np.minimum(1.0, t / 0.04) * np.minimum(1.0, (length - t) / 0.02)
    return (scrape * 0.8 + grind + ring + grunt) * env


def opal_high_cue(length: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(79)
    scrape = _creak(t, 30 + 40 * u, 380 + 720 * u ** 1.2, rng)                 # bends up as the club rears high
    whistle = _band(rng.standard_normal(t.size), 0.1 + 0.45 * u, 0.04) * (0.25 + 0.75 * u ** 1.5) * 1.5
    ring = _ring(t, (1180, 1760, 2550), 0.0, 0.85 + 0.5 * u) * 0.25
    env = (0.4 + 0.6 * u) * np.minimum(1.0, t / 0.04) * np.minimum(1.0, (length - t) / 0.02)
    return (scrape * 0.8 + whistle + ring) * env


def opal_wreck(length: float = 2.0) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(83)
    # the bellow: 0 - 0.8 s, a rough roar that rises and falls
    roar = _grunt(t, 62 + 38 * np.sin(np.pi * np.clip(t / 0.8, 0, 1)), rng)
    roar *= smooth(t, 0.0, 0.12) * (1 - smooth(t, 0.6, 0.85)) * 1.1
    roar += _band(rng.standard_normal(t.size), 0.2, 0.03) * smooth(t, 0.05, 0.2) * (1 - smooth(t, 0.55, 0.8)) * 0.8
    # two hoof scrapes
    scr = np.zeros(t.size)
    for a in (1.05, 1.45):
        m = (t > a) & (t < a + 0.28)
        k = np.clip((t - a) / 0.28, 0, 1)
        scr += _band(rng.standard_normal(t.size), 0.35, 0.05) * m * np.sin(np.pi * k) * (1.2 - 0.6 * k)
    # the breaker drone: a tritone pair beating, swelling through the wind-up, rising into a shriek at the launch
    rise = 1.0 + 0.25 * smooth(u, 0.85, 1.0)
    drone = (np.sin(2 * np.pi * np.cumsum(220 * rise) / SR) + np.sin(2 * np.pi * np.cumsum(311.1 * rise) / SR)
             + 0.5 * np.sin(2 * np.pi * np.cumsum(466.2 * rise) / SR))
    drone *= (0.5 + 0.5 * np.sin(2 * np.pi * (4 + 10 * u) * t)) * (0.15 + 0.85 * u ** 1.6)
    shriek = _ring(t, (1660, 2350, 3320), 0.0, 1.0 + 0.4 * smooth(u, 0.8, 1.0)) * smooth(u, 0.8, 0.98) * 0.6
    env = np.minimum(1.0, t / 0.03) * np.minimum(1.0, (length - t) / 0.02)
    return (roar * 0.9 + scr * 0.9 + drone * 0.45 + shriek) * env


def opal_pillar(length: float = 0.6) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(89)
    crackle = (rng.random(t.size) < 0.03 * np.exp(-t * 6)) * rng.standard_normal(t.size)
    crackle = np.convolve(crackle, np.exp(-np.arange(60) / 8.0), mode="same")
    chimes = sum(_ring(t - d, (f, f * 1.51, f * 2.37), 7.0) * (t > d) for d, f in ((0.02, 1480), (0.07, 1760), (0.12, 2090)))
    thud = np.sin(2 * np.pi * (90 - 40 * np.minimum(t / 0.2, 1.0)) * t) * np.exp(-t * 16) * 1.4
    return (crackle * 0.8 + chimes * 0.35 + thud) * np.minimum(1.0, (length - t) / 0.05)


def opal_crash(length: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(97)
    thud = np.sin(2 * np.pi * (70 - 30 * np.minimum(t / 0.25, 1.0)) * t) * np.exp(-t * 9) * 1.6
    crunch = _band(rng.standard_normal(t.size), 0.4, 0.04) * np.exp(-t * 14) * 1.6
    shards = (rng.random(t.size) < 0.012 * np.exp(-t * 3.5)) * rng.standard_normal(t.size)
    shards = np.convolve(shards, np.exp(-np.arange(200) / 30.0) * np.sin(np.arange(200) * 0.45), mode="same")
    ring = _ring(t, (1390, 2080, 2950, 4110), 4.5) * 0.3
    return (thud + crunch + shards * 0.6 + ring) * np.minimum(1.0, (length - t) / 0.05)
def vine_latch(length: float = 1.2) -> np.ndarray:
    """The Latch's wind-up: a vine coils back like a snake, a dry seed-pod rattle speeding up under a rising hiss."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(67)
    rate = 14 + 46 * u ** 1.6                                                   # rattles faster as it cocks
    ph = np.cumsum(rate) / SR
    beat = np.sin(np.pi * (ph % 1.0)) ** 6
    rattle = _band(rng.standard_normal(t.size), 0.3, 0.12) * beat * 1.6
    creak = _creak(t, 22 + 20 * u, 380 + 260 * u, rng)
    hiss = _band(rng.standard_normal(t.size), 0.1 + 0.35 * u, 0.04) * u ** 1.8 * 1.4
    env = (0.35 + 0.65 * u) * np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.02)
    return (rattle + creak * 0.5 + hiss) * env


def smooth(x: np.ndarray, a: float, b: float) -> np.ndarray:
    y = np.clip((x - a) / (b - a), 0.0, 1.0)
    return y * y * (3 - 2 * y)


# ---------------------------------------------------------------- Crystal Wisp (Dec 20 2026)
# Crystal Wisp (Drayton, Dec 20 2026: the first set, glassy partials from 1-5 kHz, a 1.9 kHz whine and sparkles, was
# "a bit too high pitched and annoying"). Now it is a deep glass bowl: low harmonic partials (fundamentals 55-660 Hz),
# soft hums and airy low noise, everything through a gentle low-pass (_soft) so nothing rings above ~3 kHz.
BOWL = ((1.0, 1.0), (2.0, 0.22), (3.0, 0.07))


def _glass(t, f, decay, parts=BOWL):
    """A struck bowl tone: a few partials, the higher ones dying sooner."""
    return sum(a * np.sin(2 * np.pi * f * m * t) * np.exp(-t / (decay / m ** 0.5)) for m, a in parts)


def _ping(x, at, f, decay, amp=1.0, parts=BOWL):
    i0 = int(at * SR)
    if i0 >= x.size:
        return
    tt = np.arange(x.size - i0) / SR
    x[i0:] += _glass(tt, f, decay, parts) * amp * np.minimum(1.0, tt / 0.003)


def _soft(x, fc=2600.0, passes=2):
    """A gentle low-pass: a one-pole filter run `passes` times."""
    from scipy.signal import lfilter
    a = 1.0 - math.exp(-2 * math.pi * fc / SR)
    for _ in range(passes):
        x = lfilter([a], [1.0, a - 1.0], x)
    return x


def _hum(f, t, parts=((1.0, 1.0), (2.0, 0.35), (3.0, 0.12))):
    """A steady or gliding tone with a few harmonics (f per sample or fixed)."""
    ph = 2 * np.pi * np.cumsum(np.broadcast_to(np.asarray(f, float), t.shape)) / SR
    return sum(a * np.sin(m * ph) for m, a in parts)


def wisp_sight(length: float = 1.2, lock: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(41)
    spin = np.where(t < lock, 4 + 18 * smooth(t, 0.0, 0.45) * (1 - smooth(t, 0.5, lock)), 0.0)   # flutter of the rings
    am = 0.55 + 0.45 * np.abs(np.sin(2 * np.pi * np.cumsum(spin) / SR))
    whirr = _hum(150 + 90 * smooth(t, 0.0, lock), t) * am * (t < lock) * (0.3 + 0.7 * smooth(t, 0.0, 0.5))
    air = _band(rng.standard_normal(t.size), 0.08, 0.01) * (spin / 22) * 0.9
    x = whirr * 0.6 + air
    # the lock: a soft knock and a low bowl note
    i0 = int(lock * SR)
    x[i0:i0 + 600] += _soft(rng.standard_normal(600), 900) * np.exp(-np.arange(600) / 120) * 3.0
    _ping(x, lock, 330, 0.3, 0.9)
    # held: a low throb that swells to the shot
    held = _hum(110, t) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t)) * (t >= lock) * (0.3 + 0.7 * smooth(t, lock, length)) * 0.6
    env = np.minimum(1.0, t / 0.03) * np.minimum(1.0, (length - t) / 0.01)
    return _soft((x + held) * env)


def wisp_lance(length: float = 1.6) -> np.ndarray:
    """The beam: a soft ignition, then a low buzzing hum held while it sweeps (Sight lance SWEEP 1.4 s), fading out."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(42)
    thump = np.sin(2 * np.pi * (120 - 50 * smooth(t, 0, 0.15)) * t) * np.exp(-t / 0.08)
    swell = _band(rng.standard_normal(t.size), 0.12, 0.02) * np.exp(-t / 0.12)
    vib = 1 + 0.01 * np.sin(2 * np.pi * 5 * t)
    buzz = (_hum(98 * vib, t, ((1, 1.0), (2, 0.6), (3, 0.4), (4, 0.25), (5, 0.12)))
            + 0.6 * _hum(147.5 * vib, t)) * (0.75 + 0.25 * np.sin(2 * np.pi * 11 * t))
    hiss = _band(rng.standard_normal(t.size), 0.15, 0.03)
    body = (buzz * 0.5 + hiss * 0.5) * smooth(t, 0.0, 0.06) * np.minimum(1.0, (length - t) / 0.25)
    x = thump * 1.2 + swell * 1.0 + body
    _ping(x, 0.0, 262, 0.35, 0.6)
    return _soft(x, 2200)


def wisp_ring_charge(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(43)
    u = t / length
    rate = 3 + 14 * u ** 1.5
    am = 0.4 + 0.6 * np.abs(np.sin(2 * np.pi * np.cumsum(rate) / SR))
    tone = _hum(110 + 110 * u ** 1.3, t)
    air = _band(rng.standard_normal(t.size), 0.06 + 0.08 * u, 0.01) * am
    whoosh = _band(rng.standard_normal(t.size), 0.12, 0.02) * np.exp(-((t - length + 0.08) / 0.07) ** 2) * 2.0
    env = (0.2 + 0.8 * u ** 1.2) * np.minimum(1.0, t / 0.04) * np.minimum(1.0, (length - t) / 0.02)
    return _soft((tone * am * 0.6 + air * 1.2 + whoosh) * env)


def wisp_ring_whirr(length: float = 1.0) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(44)
    am = 0.55 + 0.45 * np.abs(np.sin(2 * np.pi * 12 * t))           # 12 Hz: whole cycles in 1 s, loops cleanly
    tone = _hum(165, t) + 0.5 * _hum(82.5, t)                        # whole cycles in 1 s too
    noise = rng.standard_normal(t.size)
    noise = _band(np.concatenate([noise, noise]), 0.08, 0.01)[t.size:]   # settled, so it wraps smoothly
    x = (tone * 0.45 + noise * 1.4) * am
    y = _soft(np.concatenate([x, x]))[t.size:]                       # filter settled over one loop, so it wraps
    return y


def wisp_ring_catch(length: float = 0.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    x = np.zeros(t.size)
    rng = np.random.default_rng(45)
    x += _soft(rng.standard_normal(t.size), 700) * np.exp(-t / 0.01) * 3.0     # a soft clonk
    _ping(x, 0.0, 196, 0.2, 1.0)
    _ping(x, 0.05, 294, 0.16, 0.6)
    return _soft(x)


def wisp_volley_charge(length: float = 1.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(46)
    x = np.zeros(t.size)
    at = 0.0
    while at < length - 0.05:
        u = at / length
        _ping(x, at, rng.uniform(250, 290) * (1 + 0.5 * u), 0.08, 0.3 + 0.5 * u)
        at += 0.2 - 0.12 * u + rng.uniform(-0.01, 0.01)
    hum = _hum(130 + 100 * smooth(t, 0, length), t) * smooth(t, 0, length) * 0.4
    env = np.minimum(1.0, (length - t) / 0.01)
    return _soft((x + hum) * env)


def wisp_shard(length: float = 0.3) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(47)
    whoosh = _band(rng.standard_normal(t.size), 0.1 * (1 - 0.6 * smooth(t, 0.0, 0.2)) + 0.02, 0.01) * np.exp(-t / 0.07)
    x = whoosh * 2.0
    _ping(x, 0.0, 440, 0.1, 0.5)
    return _soft(x)


def wisp_regrow(length: float = 2.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(48)
    x = np.zeros(t.size)
    at = 0.02
    while at < length - 0.1:                                       # soft crystal creaks as they grow
        u = at / length
        _ping(x, at, rng.uniform(300, 500) * (0.9 + 0.2 * u), 0.03, rng.uniform(0.08, 0.2) * (1 - 0.4 * u))
        at += rng.uniform(0.04, 0.1)
    shimmer = _hum(196 + 50 * smooth(t, 0, length), t) * (0.5 + 0.5 * np.sin(2 * np.pi * 4 * t)) * 0.15
    for k, at in enumerate((0.8, 1.6, 2.3)):                        # a bowl note as each shard is whole again
        _ping(x, at, (392, 440, 494)[k], 0.3, 0.7)
    env = smooth(t, 0.0, 0.1) * np.minimum(1.0, (length - t) / 0.05)
    return _soft((x + shimmer) * env)


def wisp_grounded(length: float = 0.7) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(49)
    thud = np.sin(2 * np.pi * (110 - 55 * smooth(t, 0, 0.2)) * t) * np.exp(-t / 0.1)
    x = thud * 1.4
    for at in (0.0, 0.06, 0.13, 0.22, 0.34):
        _ping(x, at, rng.uniform(300, 650), 0.07, rng.uniform(0.2, 0.45))
    x += _band(rng.standard_normal(t.size), 0.12, 0.02) * np.exp(-t / 0.06) * 2.0
    return _soft(x * np.minimum(1.0, (length - t) / 0.05))


def wisp_blink(length: float = 0.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(50)
    sh = _hum(180 + 260 * smooth(t, 0, length), t) * (0.6 + 0.4 * np.sin(2 * np.pi * 16 * t))
    air = _band(rng.standard_normal(t.size), 0.05 + 0.1 * smooth(t, 0, length), 0.01) * smooth(t, 0, length)
    env = smooth(t, 0.0, 0.1) * np.minimum(1.0, (length - t) / 0.03)
    return _soft((sh * 0.4 + air * 1.6) * env)


def wisp_glint(length: float = 0.7) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    x = np.zeros(t.size)
    _ping(x, 0.0, 659, 0.35, 1.0)
    _ping(x, 0.07, 988, 0.2, 0.25)
    return _soft(x * np.minimum(1.0, (length - t) / 0.05))

# ---------------------------------------------------------------- Elder Geodeback shell phase (Dec 20 2026)
def geo_ring_low(length: float = 2.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(61)
    rate = 2.5 + 11 * u ** 1.6                                   # the shell spinning faster
    am = 0.45 + 0.55 * np.abs(np.sin(np.pi * np.cumsum(rate) / SR))
    grind = _band(rng.standard_normal(t.size), 0.03 + 0.05 * u, 0.004) * 5.0 * am
    grit = (rng.random(t.size) < 0.004 + 0.02 * u) * rng.standard_normal(t.size) * 0.5
    ring = _hum(240 - 120 * u ** 1.3, t, ((1, 1.0), (2.4, 0.4), (3.9, 0.2))) * 0.35 * u   # bending down: jump
    env = (0.25 + 0.75 * u ** 1.4) * np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.02)
    return _soft((grind + grit + ring) * env, 3200)


def geo_ring_high(length: float = 2.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(62)
    x = np.zeros(t.size)
    at = 0.0
    while at < length - 0.05:                                     # chimes gathering, quicker and higher
        v = at / length
        _ping(x, at, rng.uniform(300, 340) * (1 + 0.8 * v), 0.1, 0.25 + 0.5 * v)
        at += 0.26 - 0.18 * v + rng.uniform(-0.01, 0.01)
    hum = _hum(140 + 190 * u ** 1.3, t) * (0.2 + 0.8 * u ** 1.2) * (0.8 + 0.2 * np.sin(2 * np.pi * 7 * t))   # bending up: duck
    air = _band(rng.standard_normal(t.size), 0.1 + 0.1 * u, 0.02) * u ** 2 * 0.8
    env = np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.02)
    return _soft((x + hum * 0.5 + air) * env)


def geo_ring_wall(length: float = 2.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(63)
    rumble = _band(rng.standard_normal(t.size), 0.02, 0.002) * 9.0 * (0.2 + 0.8 * u ** 1.3)
    crack = (rng.random(t.size) < 0.002 + 0.03 * u ** 1.5) * rng.standard_normal(t.size)
    crack = _band(crack, 0.5, 0.05) * 3.0
    x = rumble + crack
    at, gap = 0.0, 0.7
    while at < length - 0.05:                                     # a heartbeat thud, quickening (no pitch bend)
        i0 = int(at * SR)
        tt = np.arange(t.size - i0) / SR
        x[i0:] += np.sin(2 * np.pi * 55 * tt) * np.exp(-tt / 0.09) * (0.6 + 0.8 * at / length)
        at += gap
        gap = max(0.22, gap * 0.82)
    env = np.minimum(1.0, t / 0.05) * np.minimum(1.0, (length - t) / 0.02)
    return _soft(x * env, 2400)


def geo_plate_hit(length: float = 0.5) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(64)
    thump = np.sin(2 * np.pi * (95 - 45 * np.minimum(t / 0.12, 1.0)) * t) * np.exp(-t * 14) * 2.2
    body = _band(rng.standard_normal(t.size), 0.05, 0.006) * np.exp(-t * 18) * 6.0
    crunch = _band(rng.standard_normal(t.size), 0.35, 0.05) * np.exp(-t * 30) * 1.4
    grit = (rng.random(t.size) < 0.01 * np.exp(-t * 7)) * rng.standard_normal(t.size)
    grit = _band(grit, 0.45, 0.06) * 2.0
    x = thump + body + crunch + grit
    return _soft(x * np.minimum(1.0, t / 0.002) * np.minimum(1.0, (length - t) / 0.03), 5000)


def geo_stone_fall(length: float = 0.7) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(65)
    x = _band(rng.standard_normal(t.size), 0.5, 0.06) * np.exp(-t * 40) * 1.6          # the crack
    x += np.sin(2 * np.pi * 120 * t) * np.exp(-t * 22) * 0.8
    at, amp = 0.16, 0.8
    while at < length - 0.06:                                     # bounces, closer and quieter
        i0 = int(at * SR)
        tt = np.arange(t.size - i0) / SR
        x[i0:] += (_band(rng.standard_normal(tt.size), 0.25, 0.03) * 1.2 + np.sin(2 * np.pi * rng.uniform(140, 220) * tt)) \
            * np.exp(-tt * 45) * amp
        at += rng.uniform(0.07, 0.13) * (1.2 - at / length)
        amp *= 0.72
    return _soft(x * np.minimum(1.0, t / 0.002) * np.minimum(1.0, (length - t) / 0.03), 4500)


GEO = ("geo_ring_low", "geo_ring_high", "geo_ring_wall", "geo_plate_hit", "geo_stone_fall")


WISP = ("wisp_sight", "wisp_lance", "wisp_ring_charge", "wisp_ring_whirr", "wisp_ring_catch", "wisp_volley_charge",
        "wisp_shard", "wisp_regrow", "wisp_grounded", "wisp_blink", "wisp_glint")


if __name__ == "__main__":
    import sys
    only = sys.argv[1:]
    if only:                     # e.g. toad_slurp toad_croak: write just these
        os.makedirs(OUT, exist_ok=True)
        for name in only:
            _write(name, globals()[name]())
        sys.exit(0)
    os.makedirs(OUT, exist_ok=True)
    _write("scarab_buzz", scarab_buzz())
    for name in ("spore_web", "web_launch", "web_snap", "puffer_swell", "sand_wave_charge", "sand_wave_slam",
                 "vine_whip_low", "vine_whip_high", "vine_whip_low_q", "vine_whip_high_l", "vine_chomp", "vine_latch",
                 "opal_slam_cue", "opal_low_cue", "opal_high_cue", "opal_wreck", "opal_pillar", "opal_crash") + WISP + GEO:
        _write(name, globals()[name]())
    _write("sand_blast", sand_blast())
    # Keep the composite for Sand Sweep. The Sentry plays the two parts separately
    # because a combo hold or stagger can cancel its wind-up.
    with wave.open(os.path.join(OUT, "sand_blast.wav"), "rb") as source:
        params = source.getparams()
        charge = np.frombuffer(source.readframes(int(SR * 1.2)), dtype="<i2").copy()
        slam = source.readframes(source.getnframes())
    fade = int(SR * 0.025)
    charge[-fade:] = (charge[-fade:] * (np.arange(fade, 0, -1) / fade)).astype("<i2")
    for name, data in [("sentry_ring_charge", charge.tobytes()), ("sentry_ring_slam", slam)]:
        with wave.open(os.path.join(OUT, name + ".wav"), "wb") as output:
            output.setparams(params)
            output.writeframes(data)
