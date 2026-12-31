"""Enemy tell sounds for the enemy rework (Drayton, Dec 2026).

    python3 tools/audio/make_enemy_sfx.py      (from opalmirror_v2/)

Writes audio/sfx/enemy/*.wav, peaking at -3 dBFS like the Forge's files.
  scarab_buzz  the Scarab's dive wind-up (WIND_QUICK 0.9 s): wings rev up, the pitch and
               loudness climb to the moment it dives, so you can hear which one is coming.
  scarab_wings its wings in flight (1 s, loops seamlessly; Drayton, Dec 21 2026: only the wind-up had a sound).
  scarab_ram   the dive leaving (0.7 s): the wings scream and fall away in pitch as it goes past.
  scarab_crash the dive ploughing to a stop (0.7 s): a shell clack, legs scrabbling, wings slapping out of time.
  scarab_hurt_0..2  a hit: chitin cracking and a short, dry shriek.
  sunroller_ram, _shear, _slam (1.2 s)  the Scarab Queen's three pass wind-ups (AbSunPass): a deep wing-buzz revving up; legs
               drawn along each other like a blade; heavy wing beats hauling it up. sunroller_pass, _thud: going by, landing.
  sunroller_roll (2 s), _bat, sunball_hit, sunball_burst  its ball (AbSunBall): packed, batted, struck, broken.
  sunroller_hurt_0..1, sunroller_death  the Swarmer's, slower and lower.
  scarab_death (1.5 s): a rattling shriek running down, its shell clacking on the floor at 0.5 s (DIE_LAND in
               scarab_rig.py), then the last ticks of its legs.
  sand_blast   the Sand Sentry's Sandblast (WIND_STD 1.2 s wind-up, then the blast): a hiss of
               sand that climbs and thickens, then a hard, gritty burst.
  The Toad Leaper's voice (Drayton, Dec 21 2026: the first set was "not very toad like"): knocks from
  the throat ringing in its sac, as a real toad calls.
  toad_slurp   his tongue wind-up (WIND_STD 1.2 s): one long wet rattle that quickens and opens up, cut
               off as the tongue fires.
  toad_tongue  the tongue firing: a lip pop, a wet slap and a sticky peel (0.4 s).
  toad_croak   his hop wind-up (WIND_STD 1.2 s): two big croaks and a short higher one into the leap.
  toad_spring  the first hop leaving the ground: a short croak, a thump and a rush of air (0.5 s).
  toad_swish   his swipe wind-up (WIND_STD 1.2 s): a low growl drawing back, then a fast airy swish.
  toad_leap    his bark as the swipe lands or he jumps up to you (0.55 s).
  sentry_bolt_charge  the Sand Sentry's bolt wind-up (WIND_STD 1.2 s; Drayton, Dec 14 2026: it needed
               more wind-up): grit sucked in toward the eye, a rising whine that tightens and cuts
               off as the bolt fires.
  sentry_beam_charge  the Sand Sentry's beam wind-up (1.6 s): a low hum that swells and brightens
               with the eye's glow, a fast tremolo in the last third, cut as the arc releases.
  sentry_spit  the bolt leaving its eye (0.45 s; Dec 21 2026): a wet pop and a hot rush falling away.
  sentry_gaze  the arc let go (0.9 s): a crack as the lids fly open, then a searing roar that sinks as it spreads.
  sentry_hurt_0..2  hit (0.4 s): a crack of stone over a short groan from deep in the tower.
  sentry_death  its death (2.2 s, sentry_rig.py's `die`): a long groan sinking, then blocks smashing one after another.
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
  opal_wreck     the Wrecker charge's wind-up (WIND_HEAVY 1.75 s), the first combo breaker's sound: a rough bellow,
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
  gate_open      the boss pit's portcullises rising (2.9 s; written to audio/sfx/world/): a clank, a chain ratcheting
               over a stone grind, a heavy clunk as they lock.
  gate_shut      the same gates slamming down for the boss fight (1.3 s; audio/sfx/world/): the chain running out,
               then iron on stone (PitGate.DROP_TIME 0.4 s), a second bounce and a dull ring.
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
    path = os.path.join(OUT if not name.startswith("gate_") else os.path.join(OUT, "..", "world"), name + ".wav")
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


def _wings(t: np.ndarray, f0: np.ndarray, beat: np.ndarray, rng) -> np.ndarray:
    """A buzz: a rich tone at `f0` gated by the wings at `beat` Hz, with a papery edge."""
    ph = 2 * np.pi * np.cumsum(f0) / SR
    tone = sum(np.sin(k * ph + 0.7 * k * k) / k ** 0.9 for k in range(1, 12))
    gate = 0.45 + 0.55 * np.sin(np.pi * np.cumsum(beat) / SR) ** 2
    paper = np.diff(rng.standard_normal(t.size + 1)) * 0.35
    return (tone + paper * gate ** 3) * gate


def _shell(out: np.ndarray, at: float, amp: float, rng, size: float = 1.0) -> None:
    """A knock on hard hollow shell: a few short, dry modes under a click."""
    n = int(SR * 0.12)
    t = np.arange(n) / SR
    y = sum(a * np.sin(2 * np.pi * f / size * rng.uniform(0.94, 1.06) * t) * np.exp(-t / d) for f, a, d in
            ((340, 0.9, 0.022), (910, 0.8, 0.014), (1730, 0.6, 0.009), (3100, 0.35, 0.005)))
    _put(out, at, y + rng.standard_normal(n) * np.exp(-t / 0.0025) * 0.7, amp)


def _shriek(out: np.ndarray, at: float, ln: float, f0: float, f1: float, amp: float, rng, rate: float = 90.0) -> None:
    """An insect's voice: hard parts rasped together, a train of tiny clicks ringing high."""
    n = int(SR * ln)
    t = np.arange(n) / SR
    u = t / ln
    f = f0 + (f1 - f0) * u
    ph = 2 * np.pi * np.cumsum(f) / SR
    teeth = (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(rate * (1 - 0.45 * u)) / SR)) ** 4
    y = (np.sin(ph) + 0.5 * np.sin(2.31 * ph) + 0.3 * np.sin(3.9 * ph) + 0.35 * rng.standard_normal(n)) * teeth
    _put(out, at, y * np.minimum(1, t / 0.006) * (1 - u) ** 1.2, amp)


def scarab_wings(length: float = 1.0) -> np.ndarray:
    # whole numbers of every wave in the second, so it loops without a seam
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(21)
    f = 128 + 6 * np.sin(2 * np.pi * 2 * t) + 3 * np.sin(2 * np.pi * 5 * t)
    x = _wings(t, f, 2.0 * np.full(t.size, 24.0), rng)
    return x * (0.85 + 0.15 * np.sin(2 * np.pi * 2 * t + 1.0))


def scarab_ram(length: float = 0.7) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(22)
    u = t / length
    x = _wings(t, 330 - 170 * np.clip((u - 0.25) / 0.6, 0, 1) ** 0.7 + 60 * np.clip(u / 0.2, 0, 1), 95 - 45 * u, rng)
    wind = np.convolve(rng.standard_normal(t.size), np.ones(9) / 9, mode="same") * 5.0
    env = np.minimum(1, t / 0.05) * np.exp(-np.clip(t - 0.22, 0, None) / 0.16)
    return (0.8 * x + wind * np.exp(-((u - 0.3) / 0.22) ** 2)) * env * np.clip((length - t) / 0.05, 0, 1)


def scarab_crash(length: float = 0.7) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(23)
    x = np.sin(2 * np.pi * (95 - 60 * np.clip(t / 0.12, 0, 1)) * t) * np.exp(-t / 0.06) * 1.6
    grit = np.convolve(rng.standard_normal(t.size), np.ones(4) / 4, mode="same")
    x += grit * np.exp(-t / 0.13) * (0.6 + 0.4 * np.sin(2 * np.pi * 31 * t)) * 1.2
    _shell(x, 0.0, 1.3, rng, 1.3)
    at = 0.05
    while at < 0.52:                                                              # legs scrabbling, slower and slower
        _shell(x, at, 0.75 * (1 - at) ** 2 * rng.uniform(0.5, 1), rng, rng.uniform(0.55, 0.9))
        at += rng.uniform(0.022, 0.05) * (1 + 1.6 * at)
    for a, k in ((0.13, 0.5), (0.24, 0.42), (0.38, 0.3), (0.5, 0.2)):              # wings slapping out of time
        n = int(SR * 0.075)
        s = np.arange(n) / SR
        _put(x, a, _wings(s, np.full(n, 150.0 - 90 * a), np.full(n, 60.0), rng) * np.sin(np.pi * s / 0.075), k)
    return x * np.clip((length - t) / 0.08, 0, 1)


def _scarab_hurt(seed: int, f: float) -> np.ndarray:
    rng = np.random.default_rng(seed)
    x = np.zeros(int(SR * 0.28))
    _shell(x, 0.0, 1.2, rng, 0.9)
    _shell(x, 0.018, 0.7, rng, 0.65)
    _shriek(x, 0.012, 0.2, f, f * 0.7, 0.6, rng, 120)
    return x


def scarab_hurt_0() -> np.ndarray:
    return _scarab_hurt(31, 2100)


def scarab_hurt_1() -> np.ndarray:
    return _scarab_hurt(32, 2450)


def scarab_hurt_2() -> np.ndarray:
    return _scarab_hurt(33, 1850)


def scarab_death(length: float = 1.5) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(24)
    x = np.zeros(t.size)
    _shell(x, 0.0, 1.0, rng, 1.0)
    _shriek(x, 0.01, 0.6, 2500, 900, 0.8, rng, 95)
    n = int(SR * 0.45)
    s = np.arange(n) / SR
    _put(x, 0.0, _wings(s, 210 - 240 * s, 90 - 130 * s, rng) * np.exp(-s / 0.2), 0.3)
    m = int(SR * 0.2)
    s = np.arange(m) / SR
    _put(x, 0.5, np.sin(2 * np.pi * (80 - 120 * s) * s) * np.exp(-s / 0.05), 1.0)
    for a, k, z in ((0.5, 1.3, 1.5), (0.56, 0.7, 1.2), (0.68, 0.5, 1.35), (0.8, 0.3, 1.4)):       # rocking on its shell
        _shell(x, a, k, rng, z)
    for a in (0.86, 0.9, 0.93, 1.1, 1.13, 1.18, 1.38):                              # the legs' last ticks
        _shell(x, a, rng.uniform(0.14, 0.26), rng, 0.55)
    _shriek(x, 1.08, 0.2, 1000, 700, 0.12, rng, 40)
    return x * np.clip((length - t) / 0.06, 0, 1)


# --- the Scarab Queen (the Scarab floor boss): the Swarmer's sounds, a great deal bigger and lower
def _low(x: np.ndarray, n: int) -> np.ndarray:
    return np.convolve(x, np.ones(n) / n, mode="same")


def _slowed(x: np.ndarray, k: float) -> np.ndarray:
    """Played k times slower: lower and longer, a bigger beetle's."""
    return np.interp(np.arange(0, x.size - 1, 1 / k), np.arange(x.size), x)


def sunroller_ram(length: float = 1.2) -> np.ndarray:
    """A deep wing-buzz revving up, with a growl under it that breaks off as it goes."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(41)
    x = _wings(t, 62 + 105 * u ** 1.8, 26 + 34 * u, rng)
    x += 0.6 * np.sin(2 * np.pi * np.cumsum(41 + 20 * u) / SR) * (0.6 + 0.4 * np.sin(2 * np.pi * 23 * t))
    return x * (0.2 + 0.8 * u ** 1.2) * np.minimum(1, t / 0.05) * np.clip((length - t) / 0.03, 0, 1)


def sunroller_shear(length: float = 1.2) -> np.ndarray:
    """Hooked legs drawn along each other like a blade on a stone, twice, the second higher; a thin steady ring grows out of it."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(42)
    x = np.zeros(t.size)
    noise = np.diff(rng.standard_normal(t.size + 1))
    for a, ln, f in ((0.02, 0.42, 1500.0), (0.44, 0.7, 2100.0)):
        k = np.clip((t - a) / ln, 0, 1)
        env = np.sin(np.pi * k) ** 0.7 * ((t > a) & (t < a + ln))
        ph = 2 * np.pi * np.cumsum(f * (1 + 0.55 * k)) / SR
        rasp = (0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(70 + 60 * k) / SR)) ** 2
        x += (0.5 * np.sin(ph) + 0.3 * np.sin(1.507 * ph) + 0.55 * noise) * env * (0.35 + 0.65 * rasp)
    x += 0.35 * np.sin(2 * np.pi * 2350 * t) * u ** 2 * (0.8 + 0.2 * np.sin(2 * np.pi * 12 * t))
    return x * np.clip((length - t) / 0.03, 0, 1)


def sunroller_slam(length: float = 1.2) -> np.ndarray:
    """Great wings labouring: five heavy beats, each quicker, hauling a weight upward; the last cuts out before the drop."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(43)
    x = np.zeros(t.size)
    at, gap, i = 0.0, 0.29, 0
    while at < length - 0.16:
        n = int(SR * 0.2)
        s = np.arange(n) / SR
        air = _low(rng.standard_normal(n), 14) * 5
        y = (np.sin(2 * np.pi * (70 + 14 * i + 40 * s) * s) + 0.9 * air) * np.sin(np.pi * np.clip(s / 0.2, 0, 1)) ** 1.5
        _put(x, at, y, 0.6 + 0.12 * i)
        at += gap
        gap *= 0.84
        i += 1
    u = t / length
    x += 0.22 * _wings(t, 90 + 90 * u, 30 + 20 * u, rng) * u
    return x * np.clip((length - t) / 0.05, 0, 1)


def sunroller_pass(length: float = 0.8) -> np.ndarray:
    return _slowed(scarab_ram(0.55), 1.5)[:int(SR * length)]


def sunroller_thud(length: float = 0.8) -> np.ndarray:
    """A great weight on sand: a deep knock, shell clattering, grit falling back."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(44)
    x = 1.9 * np.sin(2 * np.pi * (74 * t - 38 * t * t)) * np.exp(-t / 0.1)
    x += _low(rng.standard_normal(t.size), 6) * 2.2 * np.exp(-t / 0.09)
    for a, k in ((0.0, 1.0), (0.05, 0.6), (0.13, 0.4), (0.2, 0.25)):
        _shell(x, a, k, rng, 2.2)
    x += _low(rng.standard_normal(t.size), 3) * 0.35 * np.exp(-((t - 0.32) / 0.13) ** 2)
    return x * np.clip((length - t) / 0.08, 0, 1)


def sunroller_roll(length: float = 2.0) -> np.ndarray:
    """Sand packed round and round by legs: grinding that turns quicker and lower as the ball grows, and a hot hum waking in it."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(45)
    turn = np.sin(2 * np.pi * np.cumsum(2.2 + 2.0 * u) / SR)
    grit = _low(rng.standard_normal(t.size), 4) * 2.0 * (0.35 + 0.65 * np.clip(turn, 0, 1) ** 1.5)
    x = grit * (0.5 + 0.5 * u) + 0.55 * np.sin(2 * np.pi * np.cumsum(120 - 45 * u) / SR) * (0.3 + 0.7 * np.clip(turn, 0, 1)) * u
    x += 0.4 * u ** 2 * (np.sin(2 * np.pi * 220 * t) + 0.5 * np.sin(2 * np.pi * 331 * t)) * (0.8 + 0.2 * np.sin(2 * np.pi * 9 * t))
    at = 0.05
    while at < length - 0.2:
        _shell(x, at, rng.uniform(0.1, 0.25), rng, 0.9)
        at += rng.uniform(0.07, 0.14)
    return x * np.minimum(1, t / 0.08) * np.clip((length - t) / 0.06, 0, 1)


def sunroller_bat(length: float = 0.5) -> np.ndarray:
    """Shovel into packed sand: a dull whump, a crack of shell, a lick of flame."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(46)
    x = 1.6 * np.sin(2 * np.pi * (120 * t - 90 * t * t)) * np.exp(-t / 0.07)
    x += _low(rng.standard_normal(t.size), 5) * 1.6 * np.exp(-t / 0.05)
    _shell(x, 0.0, 1.0, rng, 1.6)
    x += _low(rng.standard_normal(t.size), 8) * 2.0 * np.exp(-((t - 0.16) / 0.09) ** 2) * (0.6 + 0.4 * np.sin(2 * np.pi * 37 * t))
    return x * np.clip((length - t) / 0.06, 0, 1)


def sunball_hit(length: float = 0.45) -> np.ndarray:
    """Your weapon into the ball: a heavy crunch of sand with a warm ring in it."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(47)
    x = 1.5 * np.sin(2 * np.pi * (165 * t - 170 * t * t)) * np.exp(-t / 0.055)
    x += np.diff(rng.standard_normal(t.size + 1)) * 0.9 * np.exp(-t / 0.018) + _low(rng.standard_normal(t.size), 4) * 1.5 * np.exp(-t / 0.06)
    for f, k in ((392, 0.5), (587, 0.32), (1046, 0.14)):
        x += k * np.sin(2 * np.pi * f * t) * np.exp(-t / 0.13)
    return x * np.clip((length - t) / 0.06, 0, 1)


def sunball_burst(length: float = 1.1) -> np.ndarray:
    """It breaks: a hot boom, then sand raining down."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(48)
    x = 2.0 * np.sin(2 * np.pi * (88 * t - 40 * t * t)) * np.exp(-t / 0.14)
    x += _low(rng.standard_normal(t.size), 7) * 3.2 * np.exp(-t / 0.12)
    x += np.diff(rng.standard_normal(t.size + 1)) * 0.7 * np.exp(-t / 0.03)
    x += _low(rng.standard_normal(t.size), 2) * 0.4 * np.exp(-((t - 0.45) / 0.2) ** 2) * (0.5 + 0.5 * rng.random(t.size))
    return x * np.clip((length - t) / 0.1, 0, 1)


def sunroller_hurt_0() -> np.ndarray:
    return _slowed(_scarab_hurt(51, 1500), 1.7)


def sunroller_hurt_1() -> np.ndarray:
    return _slowed(_scarab_hurt(52, 1750), 1.6)


def sunroller_death() -> np.ndarray:
    return _slowed(scarab_death(), 1.65)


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


# ---- the Toad Leaper's voice (Drayton, Dec 21 2026: the first sounds were "not very toad like"). A real toad's call is
# a train of short knocks from its throat, 20 to 60 a second, each ringing in the air of its throat sac. So every sound he
# makes with his mouth is that: `_knocks` through `_sac`.
def _knocks(rate: np.ndarray, rng, rough: float = 0.12) -> np.ndarray:
    """One click for each turn of `rate` (Hz, a value a sample), none quite as loud or on time as the last."""
    ph = np.cumsum(rate) / SR
    at = np.searchsorted(ph, np.arange(1, int(ph[-1]) + 1) + rng.normal(0, rough * 0.3, int(ph[-1])))
    x = np.zeros(rate.size)
    at = at[(at > 0) & (at < rate.size)]
    x[at] = 1.0 + rng.normal(0, rough, at.size)
    return x


def _sac(x: np.ndarray, size: np.ndarray, rings=((1.0, 1.0, 9.0), (2.35, 0.75, 11.0), (4.3, 0.45, 12.0), (7.6, 0.16, 10.0))) -> np.ndarray:
    """`x` ringing in a throat whose lowest note is `size` Hz (a value a sample: a sac filling up falls, a mouth opening
    rises). `rings`: (times that note, loudness, how long it rings)."""
    out = np.zeros(x.size)
    for mult, amp, q in rings:
        f = np.minimum(size * mult, SR * 0.4)
        r = np.exp(-np.pi * f / q / SR)
        c = 2 * r * np.cos(2 * np.pi * f / SR)
        y1 = y2 = 0.0
        y = np.empty(x.size)
        for i, (xi, ci, ri) in enumerate(zip(x.tolist(), c.tolist(), (r * r).tolist())):
            y0 = xi + ci * y1 - ri * y2
            y[i] = y0
            y2, y1 = y1, y0
        out += amp * y * np.sin(2 * np.pi * f / SR)
    return out


def _croak(ln: float, r0: float, r1: float, f0: float, f1: float, rng, breath: float = 0.05) -> np.ndarray:
    """One croak, `ln` s: knocks speeding up from r0 to r1 a second in a throat going from f0 to f1 Hz. It swells and is cut
    off short, as the sac snaps shut."""
    t = np.arange(int(SR * ln)) / SR
    u = t / ln
    x = _knocks(r0 + (r1 - r0) * u ** 2.2, rng)
    x += rng.standard_normal(t.size) * breath * 0.12 * (0.3 + 0.7 * u)
    y = np.tanh(_norm(_sac(x, f0 + (f1 - f0) * u ** 1.8)) * 2.6)                      # pressed, so the ring carries between knocks
    return y * (0.35 + 0.65 * smooth(u, 0.0, 0.6)) * np.minimum(1.0, t / 0.008) * np.minimum(1.0, (ln - t) / 0.035)


def _put(out: np.ndarray, at: float, y: np.ndarray, amp: float = 1.0) -> None:
    n = int(at * SR)
    m = min(y.size, out.size - n)
    out[n:n + m] += amp * y[:m]


def _norm(y: np.ndarray) -> np.ndarray:
    return y / max(np.max(np.abs(y)), 1e-9)


def _drip(f0: float, f1: float, ln: float) -> np.ndarray:
    """A bubble of spit bursting: a short sine that jumps up."""
    t = np.arange(int(SR * ln)) / SR
    return np.sin(2 * np.pi * np.cumsum(f0 + (f1 - f0) * (t / ln) ** 2) / SR) * np.exp(-t * 4 / ln) * np.minimum(1, t / 0.002)


def toad_slurp(length: float = 1.2) -> np.ndarray:
    """Tongue wind-up: a long throaty rattle that quickens and opens up with his mouth, thick with spit, and stops dead as
    the tongue fires (toad_tongue plays there). One rising note, so it isn't taken for the hop's separate croaks."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(23)
    out = _norm(_sac(_knocks(17 + 30 * u ** 1.6, rng, 0.2) + rng.standard_normal(t.size) * 0.016 * u, 190 + 210 * smooth(u, 0.1, 0.95)))
    out = np.tanh(out * 2.0) * (0.4 + 0.6 * u)
    k = 0.12
    while k < length - 0.09:
        uu = k / length
        _put(out, k, _drip(420 + 500 * uu + rng.uniform(-90, 90), 900 + 900 * uu, rng.uniform(0.03, 0.055)), 0.16 + 0.16 * uu)
        k += rng.uniform(0.05, 0.13) * (1.2 - 0.6 * uu)
    return out * np.minimum(1.0, t / 0.02) * np.minimum(1.0, (length - t) / 0.025)


def toad_tongue(length: float = 0.4) -> np.ndarray:
    """The tongue firing: lips popping apart, a wet slap, and a sticky peel."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(29)
    out = np.zeros(t.size)
    _put(out, 0.0, _drip(230, 1250, 0.075), 1.0)                                       # the pop
    slap = rng.standard_normal(t.size) * np.exp(-np.maximum(t - 0.035, 0) * 55) * (t > 0.035)
    out += _norm(np.convolve(slap, np.ones(9) / 9, mode="same")) * 0.9
    peel = _sac(_knocks(150 - 230 * np.minimum(t, 0.4), rng, 0.5), 520 + 500 * t)
    out += _norm(peel) * 0.45 * smooth(t, 0.06, 0.1) * np.exp(-np.maximum(t - 0.1, 0) * 11)
    return out * np.minimum(1.0, t / 0.002) * np.minimum(1.0, (length - t) / 0.05)


def toad_spring(length: float = 0.5) -> np.ndarray:
    """The hop leaving the ground: the air knocked out of him in one short croak, his legs' thump, and a rush of air."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(37)
    out = np.zeros(t.size)
    _put(out, 0.0, _norm(_croak(0.17, 48, 95, 210, 430, rng, 0.2)), 0.9)
    out += np.sin(2 * np.pi * (45 * t + 90 / 20 * (1 - np.exp(-t * 20)))) * np.exp(-t * 22) * 0.9
    air = np.convolve(rng.standard_normal(t.size), np.ones(8) / 8, mode="same")
    out += _norm(air) * smooth(t, 0.03, 0.18) * np.exp(-np.maximum(t - 0.18, 0) * 10) * 0.45
    return out * np.minimum(1.0, t / 0.004) * np.minimum(1.0, (length - t) / 0.06)


def toad_croak(length: float = 1.2) -> np.ndarray:
    """Hop wind-up: two big croaks as his throat fills in the clip (0.36 and 0.77 s), then a short tight one, higher, that
    runs into the leap."""
    out = np.zeros(int(SR * length))
    rng = np.random.default_rng(31)
    for at, ln, r0, r1, f0, f1, amp in ((0.03, 0.38, 24, 52, 165, 290, 0.8), (0.47, 0.36, 28, 60, 180, 330, 0.9),
                                        (0.9, 0.29, 38, 84, 220, 440, 1.0)):
        _put(out, at, _norm(_croak(ln, r0, r1, f0, f1, rng)), amp)
    return out


def toad_swish(length: float = 1.2) -> np.ndarray:
    """Swipe wind-up: a slow low growl in his throat as the arm goes up, then the arm's rush of air as the rake comes."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(41)
    growl = _norm(_sac(_knocks(15 + 9 * np.sin(np.pi * np.minimum(u / 0.8, 1)), rng, 0.3) + rng.standard_normal(t.size) * 0.012,
                       150 + 45 * np.sin(np.pi * np.minimum(u / 0.8, 1))))
    growl *= smooth(u, 0.0, 0.15) * (1 - smooth(u, 0.72, 0.84)) * 0.85
    noise = np.convolve(rng.standard_normal(t.size), np.ones(4) / 4, mode="same")
    sw = _norm(noise - np.convolve(noise, np.ones(40) / 40, mode="same"))
    return growl + sw * np.sin(np.pi * np.clip((u - 0.8) / 0.2, 0, 1)) ** 1.5


def toad_leap(length: float = 0.55) -> np.ndarray:
    """His bark: the swipe landing, and the jump that takes him up to you. One croak with the mouth open, and air."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(47)
    out = np.zeros(t.size)
    _put(out, 0.0, _norm(_croak(0.24, 40, 70, 260, 400, rng, 0.3)), 1.0)
    air = np.convolve(rng.standard_normal(t.size), np.ones(6) / 6, mode="same")
    out += _norm(air) * smooth(t, 0.0, 0.08) * np.exp(-np.maximum(t - 0.08, 0) * 11) * 0.5
    return out * np.minimum(1.0, t / 0.004) * np.minimum(1.0, (length - t) / 0.06)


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


# The Opalbuster's sounds moved to make_opal_sfx.py (Dec 21 2026).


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


def gate_open(length: float = 2.9) -> np.ndarray:
    """The boss pit's portcullises rising (PitGate, RISE_TIME 2.4 s): an iron clank as they jerk free, a chain
    ratcheting over a stone grind, and a heavy clunk as they lock. Low and dull, not ringing."""
    rng = np.random.default_rng(61)
    n = int(SR * length)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    grind = np.convolve(noise, np.ones(90) / 90, "same")
    grind /= np.abs(grind).max()
    env = np.clip((t - 0.2) / 0.3, 0, 1) * np.clip((2.4 - t) / 0.15, 0, 1)
    x = grind * env * (0.4 + 0.15 * np.sin(2 * np.pi * 7.0 * t))

    def knock(at, amp, parts, decay, grit):
        i = int(at * SR)
        u = t[: n - i]
        k = sum(a * np.sin(2 * np.pi * f * u) for f, a in parts) * np.exp(-u / decay)
        x[i:] += amp * (k + grit * noise[i:] * np.exp(-u / 0.012))

    iron = ((92, 1.0), (163, 0.7), (287, 0.5), (431, 0.35), (702, 0.2))
    knock(0.0, 0.7, iron, 0.16, 0.5)
    at = 0.32
    while at < 2.3:                                        # the chain, link by link
        f = rng.uniform(0.9, 1.1)
        knock(at, 0.22, ((310 * f, 1.0), (523 * f, 0.6), (880 * f, 0.3)), 0.035, 0.6)
        at += 0.115
    knock(2.4, 1.0, ((58, 1.2),) + iron, 0.2, 0.5)
    return x * np.clip((length - t) / 0.1, 0, 1)


def gate_shut(length: float = 1.3) -> np.ndarray:
    """The boss pit's portcullises slamming down (PitGate.slam, DROP_TIME 0.4 s): the chain runs out faster and
    faster, then a heavy slam of iron on stone, a small bounce and a dull ring dying away."""
    rng = np.random.default_rng(67)
    n = int(SR * length)
    t = np.arange(n) / SR
    noise = rng.standard_normal(n)
    grind = np.convolve(noise, np.ones(60) / 60, "same")
    grind /= np.abs(grind).max()
    x = grind * np.clip(t / 0.4, 0, 1) ** 2 * (t < 0.4) * 0.35

    def knock(at, amp, parts, decay, grit):
        i = int(at * SR)
        u = t[: n - i]
        k = sum(a * np.sin(2 * np.pi * f * u) for f, a in parts) * np.exp(-u / decay)
        x[i:] += amp * (k + grit * noise[i:] * np.exp(-u / 0.018))

    iron = ((92, 1.0), (163, 0.7), (287, 0.5), (431, 0.35), (702, 0.2))
    at, gap = 0.02, 0.07
    while at < 0.38:                                       # the chain running out
        f = rng.uniform(0.9, 1.1)
        knock(at, 0.16, ((310 * f, 1.0), (523 * f, 0.6), (880 * f, 0.3)), 0.03, 0.6)
        at += gap
        gap = max(gap * 0.78, 0.022)
    knock(0.4, 1.3, ((44, 1.6), (58, 1.4)) + iron, 0.2, 0.9)
    knock(0.52, 0.35, iron, 0.12, 0.5)
    x += 0.5 * grind * np.exp(-np.clip(t - 0.4, 0, None) / 0.16) * (t >= 0.4)      # grit shaken loose
    return x * np.clip((length - t) / 0.1, 0, 1)


def _sweep(f):
    return np.sin(2 * np.pi * np.cumsum(f) / SR)


def _throat(f, rng):
    """A stony groan: a rough low buzz whose pitch wavers, through a dull filter."""
    f = f * (1 + 0.03 * np.interp(np.arange(f.size), np.linspace(0, f.size, 24), rng.uniform(-1, 1, 24)))
    ph = 2 * np.pi * np.cumsum(f) / SR
    x = sum(np.sin(k * ph + k) / k ** 0.8 for k in range(1, 9)) * (0.7 + 0.3 * np.sin(ph / 2))
    return _soft(np.tanh(1.5 * x), 750)


def _smash(x, at, amp, f, rng):
    """A block landing: a thud, a crunch, then clattering bits."""
    i = int(at * SR)
    u = np.arange(x.size - i) / SR
    x[i:] += amp * (np.sin(2 * np.pi * (f * u - f * 0.6 * u * u)) * np.exp(-u * 16)
                    + 1.3 * _band(rng.standard_normal(u.size), 0.22, 0.02) * np.exp(-u * 22))
    for _ in range(5):
        j = i + int(rng.uniform(0.05, 0.4) * SR)
        if j < x.size - 400:
            w = np.arange(x.size - j) / SR
            x[j:] += amp * 0.25 * np.sin(2 * np.pi * rng.uniform(260, 620) * w) * np.exp(-w * 90)


def sentry_spit(length: float = 0.45) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(71)
    pop = _sweep(170 + 520 * np.exp(-t * 45)) * np.exp(-t * 26)
    rush = _band(rng.standard_normal(t.size), 0.08 + 0.3 * np.exp(-t * 9), 0.02) * np.minimum(1, t / 0.012) * np.exp(-t * 8)
    return _soft((pop + 1.6 * rush) * np.minimum(1, (length - t) / 0.04), 4000)


def sentry_gaze(length: float = 0.9) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(72)
    crack = _band(rng.standard_normal(t.size), 0.4, 0.05) * np.exp(-t * 55) * 1.6
    f = 95 + 170 * np.exp(-t * 4)
    roar = np.tanh(2 * (_sweep(f) + 0.6 * _sweep(f * 1.507))) * 0.6
    sear = _band(rng.standard_normal(t.size), 0.05 + 0.25 * np.exp(-t * 3), 0.015) * (0.8 + 0.2 * np.sin(2 * np.pi * 23 * t))
    return _soft(crack + (roar + 1.5 * sear) * np.minimum(1, t / 0.015) * np.exp(-t * 3.2) * np.minimum(1, (length - t) / 0.1), 3600)


def sentry_hurt(variant: int = 0, length: float = 0.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(73 + variant)
    groan = _throat((88, 74, 101)[variant] - 40 * t, rng) * np.minimum(1, t / 0.03) * np.exp(-t * 7)
    x = groan / np.abs(groan).max()
    _smash(x, 0.0, 0.7, (150, 125, 170)[variant], rng)
    return x * np.minimum(1, (length - t) / 0.05)


def sentry_death(length: float = 2.2) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(79)
    groan = _throat(96 - 34 * np.clip(t / 1.3, 0, 1), rng) * np.minimum(1, t / 0.06) * np.clip((1.5 - t) / 0.7, 0, 1)
    x = groan / np.abs(groan).max() * 0.8
    for at, amp, f in LANDINGS:
        _smash(x, at, amp, f, rng)
    return x * np.minimum(1, (length - t) / 0.2)


# when the blocks land in `die` (sentry_rig.py: FALLS plus `landing`), how loud, how deep
LANDINGS = ((0.26, 0.5, 120), (0.77, 0.7, 105), (1.0, 0.6, 115), (1.1, 1.0, 62))
SENTRY = ("sentry_spit", "sentry_gaze", "sentry_hurt_0", "sentry_hurt_1", "sentry_hurt_2", "sentry_death")
sentry_hurt_0, sentry_hurt_1, sentry_hurt_2 = (lambda: sentry_hurt(0)), (lambda: sentry_hurt(1)), (lambda: sentry_hurt(2))


SCARAB = ("scarab_buzz", "scarab_wings", "scarab_ram", "scarab_crash", "scarab_hurt_0", "scarab_hurt_1", "scarab_hurt_2",
          "scarab_death")


SUNROLLER = ("sunroller_ram", "sunroller_shear", "sunroller_slam", "sunroller_pass", "sunroller_thud", "sunroller_roll", "sunroller_bat",
             "sunball_hit", "sunball_burst", "sunroller_hurt_0", "sunroller_hurt_1", "sunroller_death")


TOAD = ("toad_slurp", "toad_tongue", "toad_spring", "toad_croak", "toad_swish", "toad_leap")


GEO = ("geo_ring_low", "geo_ring_high", "geo_ring_wall", "geo_plate_hit", "geo_stone_fall")


WISP = ("wisp_sight", "wisp_lance", "wisp_ring_charge", "wisp_ring_whirr", "wisp_ring_catch", "wisp_volley_charge",
        "wisp_shard", "wisp_regrow", "wisp_grounded", "wisp_blink", "wisp_glint")


def _maw(f, rng, wet=0.35):
    """The Elder Burrower's voice: a huge throat, two rough low tones beating, with sand rattling in it."""
    f = f * (1 + 0.04 * np.interp(np.arange(f.size), np.linspace(0, f.size, 30), rng.uniform(-1, 1, 30)))
    a = np.cumsum(f) / SR * 2 * np.pi
    x = sum((np.sin(k * a + k) + 0.7 * np.sin(k * a * 1.013)) / k ** 0.75 for k in range(1, 10))
    rattle = 0.6 + 0.4 * np.sign(np.sin(a * 0.5)) * np.abs(np.sin(a * 0.5)) ** 0.4
    return _soft(np.tanh(0.9 * x) * rattle, 1500) + wet * _band(rng.standard_normal(f.size), 0.12, 0.02) * rattle


def _edges(t, length, a=0.02, b=0.06):
    return np.minimum(1, t / a) * np.minimum(1, (length - t) / b)


def elder_scythe_high(length: float = 1.2) -> np.ndarray:
    """Coiling up over its shoulder: the groan climbs, plates creak taut."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(81)
    creak = _band(rng.standard_normal(t.size), 0.5, 0.1) * (np.sin(2 * np.pi * np.cumsum(9 + 26 * u) / SR) > 0.86)
    return (_maw(62 + 95 * u ** 1.6, rng) + 1.1 * creak * u) * (0.3 + 0.7 * u) * _edges(t, length)


def elder_scythe_low(length: float = 1.2) -> np.ndarray:
    """Flattening itself on the sand: the groan sinks, sand hisses louder under it."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(82)
    hiss = _band(rng.standard_normal(t.size), 0.08 + 0.2 * u, 0.015)
    return (_maw(96 - 52 * u, rng, 0.1) * (1 - 0.3 * u) + 2.4 * hiss * u ** 1.3) * (0.45 + 0.55 * u) * _edges(t, length)


def elder_swing(length: float = 0.95) -> np.ndarray:
    """Tons of worm going by: a wide rush that peaks as it passes."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(83)
    pass_ = np.exp(-((t - 0.45) / 0.17) ** 2)
    rush = _band(rng.standard_normal(t.size), 0.03 + 0.2 * pass_, 0.008) * pass_
    return (1.6 * rush + 0.35 * _sweep(48 + 30 * pass_) * pass_) * _edges(t, length)


def elder_hauled(length: float = 0.8) -> np.ndarray:
    """Wrenched up out of the ground: a crack, a shriek that breaks, sand falling off it."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(84)
    x = _maw(150 + 190 * np.exp(-((t - 0.12) / 0.12) ** 2) - 60 * t, rng, 0.5) * np.exp(-t * 4.2)
    _smash(x, 0.0, 0.8, 120, rng)
    return (x + 0.7 * _band(rng.standard_normal(t.size), 0.3, 0.05) * np.exp(-t * 5)) * _edges(t, length, 0.004)


def elder_beach(length: float = 1.9) -> np.ndarray:
    """Dragged right out: a long failing shriek and the whole of it coming down at 0.75 s."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(85)
    f = 130 + 230 * np.exp(-((t - 0.3) / 0.22) ** 2) - 45 * np.clip(t - 0.6, 0, 1)
    x = _maw(f, rng, 0.5) * np.clip((1.5 - t) / 0.9, 0, 1) * 0.8
    for at, amp, tone in ((0.0, 0.7, 110), (0.75, 1.3, 58), (0.93, 0.8, 74), (1.1, 0.5, 90)):
        _smash(x, at, amp, tone, rng)
    return x * _edges(t, length, 0.004, 0.2)


def elder_dive(length: float = 1.5) -> np.ndarray:
    """Pouring back into the floor: gulps of sand, sinking away."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(86)
    gulp = np.abs(np.sin(2 * np.pi * 3.2 * t)) ** 0.6
    sand = _band(rng.standard_normal(t.size), 0.12, 0.015) * gulp * np.exp(-((t - 0.75) / 0.5) ** 2)
    return (2.0 * sand + 0.5 * _maw(84 - 34 * t, rng, 0.1) * np.exp(-t * 2)) * _edges(t, length, 0.03, 0.25)


def elder_rumble(length: float = 0.75) -> np.ndarray:
    """The ground swelling under you, faster and harder right up to the leap (AbHunt.SWELL, AbBurrow.RUMBLE)."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(87)
    knock = 0.5 + 0.5 * np.sin(2 * np.pi * np.cumsum(12 + 30 * u) / SR)
    return (_sweep(44 + 50 * u ** 2) + 0.4 * _sweep(91 + 100 * u ** 2)
            + 7 * _band(rng.standard_normal(t.size), 0.05 + 0.1 * u, 0.006)) * knock * (0.25 + 0.75 * u ** 1.3) * _edges(t, length, 0.02, 0.012)


def elder_leap(length: float = 1.1) -> np.ndarray:
    """Out of the floor: the burst, a roar that goes over your head, and in again at 0.5 s."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(88)
    x = _maw(105 + 120 * np.exp(-((t - 0.18) / 0.15) ** 2) - 50 * t, rng, 0.5) * np.clip((0.75 - t) / 0.5, 0, 1)
    x = x + 1.4 * _band(rng.standard_normal(t.size), 0.3, 0.02) * np.exp(-t * 9)
    _smash(x, 0.0, 1.2, 80, rng)
    _smash(x, 0.5, 0.6, 66, rng)
    return x * _edges(t, length, 0.003, 0.12)


def elder_death(length: float = 2.4) -> np.ndarray:
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(89)
    x = _maw(170 * np.exp(-t * 0.75) + 40, rng, 0.5) * np.minimum(1, t / 0.05) * np.clip((2.0 - t) / 1.2, 0, 1)
    for at, amp, tone in ((0.55, 0.9, 62), (0.85, 0.5, 80)):
        _smash(x, at, amp, tone, rng)
    return x * _edges(t, length, 0.01, 0.3)


ELDER = ("elder_scythe_high", "elder_scythe_low", "elder_swing", "elder_hauled", "elder_beach", "elder_dive", "elder_rumble",
         "elder_leap", "elder_death")


# ---------------------------------------------------------------- the attacks only the hook gets you out of (Dec 31 2026)
def sinkhole(length: float = 3.8) -> np.ndarray:
    """Sand running down a hole: it starts at 1 s, circles faster and faster round you over a low moan, cut at the eruption."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(131)
    turn = 0.55 + 0.45 * np.sin(2 * np.pi * np.cumsum(1.2 + 5.5 * u ** 2) / SR)
    sand = _band(rng.standard_normal(t.size), 0.12 + 0.25 * u, 0.02) * 2.2 * turn
    grit = (rng.random(t.size) < 0.002 + 0.012 * u) * rng.standard_normal(t.size) * 0.7
    moan = _hum(62 - 22 * u + 2 * np.sin(2 * np.pi * 3 * t), t, ((1, 1.0), (2, 0.6), (3, 0.35), (4, 0.2))) * 0.45
    env = (0.15 + 0.85 * smooth(t, 0.7, 2.6)) * _edges(t, length, 0.05, 0.03)
    return _soft((sand + grit + moan * smooth(t, 0.8, 1.8)) * env, 5000)


def spore_flood(length: float = 2.4) -> np.ndarray:
    """One huge breath in: a creaking swell of skin rising, wet bubbles coming quicker, and a hiss that opens up to the surge."""
    t = np.arange(int(SR * length)) / SR
    u = t / length
    rng = np.random.default_rng(132)
    skin = _hum(70 + 95 * u ** 1.6 + 5 * np.sin(2 * np.pi * 5 * t), t, ((1, 1.0), (2, 0.5), (3, 0.3), (5, 0.12)))
    skin *= 0.7 + 0.3 * np.sin(2 * np.pi * np.cumsum(7 + 14 * u) / SR)
    air = _band(rng.standard_normal(t.size), 0.08 + 0.35 * u ** 2, 0.02) * 3.0 * (0.15 + 0.85 * u ** 2)
    x = skin * 0.5 + air
    at = 0.1
    while at < length - 0.1:
        n = int(SR * 0.07)
        tt = np.arange(n) / SR
        f = (220 + 260 * at / length + rng.uniform(-40, 40)) * (1 + 1.5 * tt / 0.07)
        i0 = int(at * SR)
        x[i0:i0 + n] += np.sin(2 * np.pi * np.cumsum(f) / SR)[:t.size - i0] * np.exp(-tt / 0.02)[:t.size - i0] * 0.7
        at += rng.uniform(0.05, 0.1) + 0.14 * (1 - at / length)
    return _soft(x * (0.25 + 0.75 * u ** 1.2) * _edges(t, length, 0.05, 0.03), 4200)


def quake_charge(length: float = 2.4) -> np.ndarray:
    """A bellow deep in the shell (to 1.2 s), then stone grinding upward as it rears, held off by a breath before the slam."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(133)
    roar = _maw(58 + 22 * np.sin(np.pi * np.clip(t / 1.2, 0, 1)), rng) * smooth(t, 0.0, 0.25) * (1 - smooth(t, 0.95, 1.3))
    u = np.clip((t - 1.1) / (length - 1.1), 0, 1)
    grind = _band(rng.standard_normal(t.size), 0.04 + 0.08 * u, 0.005) * 5.0 * (0.4 + 0.6 * np.abs(np.sin(np.pi * np.cumsum(6 + 16 * u) / SR)))
    rise = _hum(48 + 60 * u ** 1.5, t) * 0.5
    x = roar / np.max(np.abs(roar)) + (grind + rise) * u ** 0.8 * (1 - smooth(t, length - 0.14, length - 0.05))
    return _soft(x * _edges(t, length, 0.03, 0.03), 3200)


def quake_roll(length: float = 3.2) -> np.ndarray:
    """The slam, then the rings going out: thuds 0.28 s apart (Quake.GAP) with crystal cracking on each, further and further off."""
    t = np.arange(int(SR * length)) / SR
    rng = np.random.default_rng(134)
    x = np.zeros(t.size)
    for k in range(8):
        i0 = int(k * 0.28 * SR)
        tt = t[:t.size - i0]
        a = 1.5 if k == 0 else 0.85 * 0.9 ** k
        x[i0:] += a * np.sin(2 * np.pi * np.cumsum(38 + 60 * np.exp(-tt / 0.05)) / SR) * np.exp(-tt / (0.3 if k == 0 else 0.13))
        crack = (rng.random(tt.size) < 0.05 * np.exp(-tt / 0.05)) * rng.standard_normal(tt.size)
        x[i0:] += crack * a * 0.8
    x += _band(rng.standard_normal(t.size), 0.05, 0.004) * 3.5 * np.exp(-t / 1.1)
    return _soft(x * _edges(t, length, 0.002, 0.6), 3600)


HOOK_ONLY = ("sinkhole", "spore_flood", "quake_charge", "quake_roll")


if __name__ == "__main__":
    import sys
    only = sys.argv[1:]
    if only:                     # e.g. toad_slurp toad_croak: write just these
        os.makedirs(OUT, exist_ok=True)
        for name in only:
            _write(name, globals()[name]())
        sys.exit(0)
    os.makedirs(OUT, exist_ok=True)
    for name in ("spore_web", "web_launch", "web_snap", "puffer_swell", "sand_wave_charge", "sand_wave_slam",
                 "vine_whip_low", "vine_whip_high", "vine_whip_low_q", "vine_whip_high_l", "vine_chomp", "vine_latch") + SCARAB + SUNROLLER + TOAD + WISP + GEO + SENTRY + ELDER + HOOK_ONLY:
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
