"""Crystal Wisp in 3D: the Reliquary eye (Drayton picked it, Dec 20 2026, from the three directions in
`wisp_concepts.py`; the first pass, a plain cage round the core, "looked very basic and uninteresting").

    python3 tools/models/wisp_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes crystal_wisp.glb (default: assets/models/enemies/). The geometry is `wisp_concepts.concept_a()`: a pink
core with an eye in it, held in a gyroscope of two crystal rings that turn opposite ways, the sprite's two pink
side shards riding on the rings, a crown of spires, four shoulder clusters, a keel, and three braided ribbon tails.
Every crystal facet is bevelled and the facets that face the core glow pink. Sprite size and place (origin = the
hover origin, core 0.885 m up), facing +Z.

Nodes:
    Body                    everything (bob, tilt)
      Core                  the pink orb
      Eye > Iris, Pupil     the eye (turn Eye to look; scale Pupil to narrow or dilate it)
      Crown > Spire0..3     the spires on top
      Plate0..3             shoulder clusters: front-left, front-right, back-right, back-left
      Keel                  the point under the core
      Gyro0/1 > Spin0/1 > Ring0/1, Shard0/1    the tilted rings (Gyro: tilt, Spin: turn) and their riders
                            (Shard0 and Shard2 on the outer ring, Shard1 on the inner; no clip keys the shards:
                            the game hides them as the Shard volley fires them and grows them back)
      T0_0..4, T1_.., T2_.. the three tail chains (`EnemyModel.drag_prefix = "T"`)
Clips (Dec 20 2026; the attack timings are AbSightLance, AbRingSaw, AbShardVolley, AbGrounded and AbBlink's):
    float        4 s loop
    charge_bolt  1 s (a bolt leaves at FIRE 0.55 s; kept for reference, no attack uses it now)
    sight        2.9 s, the Sight lance: the rings swing upright round the eye into a gunsight and spin up, slow
                 and stop dead at LANCE_LOCK 0.9 s (the start of the sweep locks, a click), tremble, fire at LANCE_FIRE
                 1.2 s and hold the beam, turning slowly, while it sweeps LANCE_SWEEP 1.4 s; 2.9 s in all
    ring_throw   1.6 s, the Ring saw: the outer ring tips flat and is drawn back to the side, spinning up, and
                 is flung at RING_THROW 1.2 s (the game hides it then and flies its own copy)
    volley       2.2 s, the Shard volley: rings half upright and whirling, the eye narrowing, a recoil at each
                 shot (VOLLEY_SHOTS 1.2, 1.6, 2.0 s)
    open         1 s loop, the Exposed pose (also the volley's regrow)
    grounded     2.4 s, knocked out of the air by an air strike: it tumbles onto its side (0-0.35 s), lies
                 dazed with the rings slack on the floor, then rights itself (GROUND_RIGHT 1.9 s on)
    blink_out    0.35 s: the eye shuts, the rings fold flat into the body; blink_in 0.4 s: the reverse
    die          1.6 s
Every clip keys the same channels on every rigid node (`full`), so no pose is left behind by the last clip.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, write_glb
from wisp_concepts import az, chain_sway, concept_a, merge, qaxis, qmul

FIRE = 0.55
LANCE_LOCK, LANCE_FIRE, LANCE_SWEEP = 0.9, 1.2, 1.4
SIGHT_LEN = LANCE_FIRE + LANCE_SWEEP + 0.3
RING_THROW = 1.2
VOLLEY_SHOTS = (1.2, 1.6, 2.0)
GROUND_LEN, GROUND_RIGHT = 2.4, 1.9
RIGID = ['Body', 'Core', 'Eye', 'Iris', 'Pupil', 'Crown', 'Spire0', 'Spire1', 'Spire2', 'Spire3', 'Plate0',
         'Plate1', 'Plate2', 'Plate3', 'Keel', 'Gyro0', 'Gyro1', 'Spin0', 'Spin1']
PLATE_AZ = [-50, 50, 130, -130]
SPIRES = [(0, 0), (-120, 22), (120, 22), (180, 30)]      # each spire's lean: azimuth, degrees from upright


def ramp(t, a, b):
    return min(1.0, max(0.0, (t - a) / (b - a)))


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a))


def plates(open_, drop=0.0, tilt=0.0):
    """The shoulders swing out from the core (open_ 0..1, in metres x 0.12), dropping and tipping as they go."""
    o = {}
    for i, a in enumerate(PLATE_AZ):
        out = az(a, 1.0, 0.0)
        o['Plate%d' % i] = {'t': tuple(out * 0.12 * open_ + np.array([0, -drop * (1 + 0.4 * (i % 2)), 0])),
                            'Q': qaxis(np.cross([0, 1, 0], out), 25 * open_ + tilt)}
    return o


def spires(lift, splay=0.0):
    o = {'Crown': {'t': (0, 0.12 * lift, 0)}}
    for i, (a, lean) in enumerate(SPIRES):
        if lean:
            out = az(a, 1.0, 0.0)
            o['Spire%d' % i] = {'Q': qaxis(np.cross([0, 1, 0], out), 18 * splay)}
    return o


def tails(t, period, amp, lean=0.0):
    o = {}
    for i in range(3):
        o.update(chain_sway('T%d' % i, 5, t, period, amp, phase=i * 0.8, lean=lean))
    return o


def eye(look_x=0.0, look_y=0.0, pupil=1.0, iris=1.0):
    """pupil: the slit's width (1 rest, < 1 narrowed, > 1 dilated)."""
    return {'Eye': {'r': (look_y, look_x, 0)}, 'Pupil': {'s': (pupil, 1.0, 1.0)}, 'Iris': {'s': (iris, iris, 1.0)}}


def full(o):
    """Key every channel of every rigid node (rest where the pose leaves it alone)."""
    for n in RIGID:
        d = o.setdefault(n, {})
        if 'T' not in d:
            d.setdefault('t', (0, 0, 0))
        if 'Q' not in d:
            d.setdefault('r', (0, 0, 0))
        d.setdefault('s', (1, 1, 1))
    return o


def slerp(a, b, k):
    a, b = np.asarray(a, float), np.asarray(b, float)
    if np.dot(a, b) < 0:
        b = -b
    d = min(1.0, float(np.dot(a, b)))
    if d > 0.9995:
        q = a + (b - a) * k
    else:
        th = math.acos(d)
        q = (math.sin((1 - k) * th) * a + math.sin(k * th) * b) / math.sin(th)
    return q / np.linalg.norm(q)


def find(nd, name):
    if nd.name == name:
        return nd
    for c in nd.children:
        f = find(c, name)
        if f is not None:
            return f
    return None


def spin_table(w, length, fps=600):
    """Integrate an angular speed w(t) (deg/s) into a lookup: angle(t)."""
    n = int(length * fps) + 1
    ts = np.linspace(0, length, n)
    ang = np.concatenate([[0.0], np.cumsum([w(t) / fps for t in ts[:-1]])])
    return lambda t: float(np.interp(t, ts, ang))


def build():
    root, anims = concept_a()
    rest = {n: find(root, n).r for n in ('Gyro0', 'Gyro1')}
    UP = qaxis((1, 0, 0), 90)               # a ring stood upright facing +Z (a sight round the eye)
    FLAT = np.array([0.0, 0.0, 0.0, 1.0])   # a ring lying flat

    def gyro(i, k, to):
        return slerp(rest['Gyro%d' % i], to, k)

    # the Sight lance's spin: up to 1080 deg/s, slowing to a dead stop at LANCE_LOCK with the shards level (the
    # rings read as a sight), still until LANCE_FIRE, then turning again
    def w_sight(t):
        return 1080 * ease(ramp(t, 0.0, 0.45)) * (1 - ramp(t, 0.5, LANCE_LOCK)) + 240 * ramp(t, LANCE_FIRE, LANCE_FIRE + 0.4)
    raw = spin_table(w_sight, SIGHT_LEN)
    fix = -(raw(LANCE_LOCK) % 180)

    def sight_spin(t):
        return raw(t) + fix * ramp(t, 0.0, LANCE_LOCK)

    def float_(t):                  # 4 s loop: a slow bob, the rings turning a full circle each way, the eye looking about
        L = 4.0
        u = t / L
        bob = 0.05 * math.sin(math.tau * 2 * u)
        o = {'Body': {'t': (0, bob, 0), 'r': (2.5 * math.sin(math.tau * u), 0, 3 * math.sin(math.tau * 2 * u + 0.5))},
             'Spin0': {'r': (0, 360 * u, 0)}, 'Spin1': {'r': (0, -360 * u, 0)},
             'Core': {'s': (1 + 0.05 * math.sin(math.tau * 4 * u),) * 3}}
        breathe = 0.15 + 0.15 * math.sin(math.tau * 2 * u)
        return merge(o, eye(10 * math.sin(math.tau * u), 5 * math.sin(math.tau * 2 * u)), plates(breathe),
                     spires(0.1 * math.sin(math.tau * 2 * u + 1)), tails(t, L / 2.5, 1.0))

    def charge_bolt(t):             # the bolt leaves at FIRE: the rings spin up and swing upright to face you like a
        #                             sight, the eye narrows to a slit, the cage flares and the core swells; it spits
        #                             the bolt with a recoil and settles
        ch = ease(ramp(t, 0.0, FIRE - 0.05))
        fire = ramp(t, FIRE, FIRE + 0.05)
        settle = ease(ramp(t, FIRE + 0.1, 1.0))
        pre = ch * (1 - fire)
        recoil = fire * (1 - settle)
        spin = 90 * t + 900 * ch * ch + 300 * fire          # degrees: winding up, still turning after the shot
        tr = 0.008 * math.sin(t * 80) * pre
        o = {'Body': {'t': (tr, 0.02 * pre, -0.05 * pre - 0.12 * recoil), 'r': (-6 * pre + 12 * recoil, 0, 0)},
             'Spin0': {'r': (0, spin, 0)}, 'Spin1': {'r': (0, -spin, 0)},
             'Gyro0': {'r': (26 * pre, 0, -18 * pre)}, 'Gyro1': {'r': (-30 * pre, 0, 24 * pre)},
             'Core': {'s': (1 + 0.25 * pre - 0.15 * recoil,) * 3}}
        return merge(o, eye(pupil=1 - 0.65 * pre + 0.6 * recoil, iris=1 + 0.15 * pre), plates(0.7 * pre + 0.3 * recoil),
                     spires(0.6 * pre, splay=pre), tails(t, 0.6, 0.6 + 0.8 * pre, lean=-8 * pre + 14 * recoil))

    def open_(t):                   # 1 s loop: the Exposed pose: shoulders and spires splayed, the rings slowed and
        #                             tipped back, the eye wide and the core bare and throbbing
        tr = 0.01 * math.sin(t * 55)
        o = {'Body': {'t': (tr, -0.04, 0), 'r': (8, 0, 0)},
             'Spin0': {'r': (0, 60 * t, 0)}, 'Spin1': {'r': (0, -60 * t, 0)},
             'Gyro0': {'r': (18, 0, 0)}, 'Gyro1': {'r': (-18, 0, 0)},
             'Core': {'s': (1.15 + 0.08 * math.sin(math.tau * 3 * t),) * 3}}
        return merge(o, eye(6 * math.sin(math.tau * t), -4, pupil=1.8, iris=1.15), plates(1.0, drop=0.02),
                     spires(0.9, splay=1.0), tails(t, 0.5, 1.4))

    def die(t):                     # 1.6 s: the eye flickers and its pupil swallows the iris, the rings grind to a stop
        #                             and fall slack off their tilt, the cage loosens and sags, the tails go limp;
        #                             the game drops it and crumbles the pieces
        stop = ease(ramp(t, 0.0, 0.9))
        spin = 90 * (t - 0.5 * t * stop)
        flick = 1.0 if (math.sin(t * 45) > -0.2 or t < 0.25) else 0.5
        dil = 1 + 2.5 * ease(ramp(t, 0.2, 1.0))
        dim = (1 - 0.7 * ease(ramp(t, 0.6, 1.4))) * flick
        loose = ease(ramp(t, 0.3, 1.4))
        sh = 0.02 * math.sin(t * 70) * (1 - ramp(t, 0.4, 0.8))
        o = {'Body': {'t': (sh, -0.06 * loose, 0), 'r': (16 * loose, 0, -10 * loose)},
             'Spin0': {'r': (0, spin, 0)}, 'Spin1': {'r': (0, -spin, 0)},
             'Gyro0': {'t': (0.04 * loose, -0.25 * loose, 0), 'r': (-40 * loose, 0, 25 * loose)},
             'Gyro1': {'t': (-0.05 * loose, -0.3 * loose, 0), 'r': (35 * loose, 0, -30 * loose)},
             'Core': {'s': (max(0.05, dim),) * 3}}
        limp = {}
        for i in range(3):
            for k in range(5):
                limp['T%d_%d' % (i, k)] = {'Q': qaxis((1, 0, 0), -12 * loose + (6 + 2 * k) * math.sin(t * 8 - k + i) * (1 - loose))}
        return merge(o, eye(0, -10 * loose, pupil=dil, iris=max(0.05, dim)), plates(0.5 * loose, drop=0.12 * loose,
                     tilt=30 * loose), spires(-0.1 * loose, splay=1.4 * loose), limp)


    def sight(t):                   # the Sight lance (AbSightLance): the rings swing upright round the eye like a gunsight
        #                             and spin up, then slow to a dead stop at LANCE_LOCK (the aim locks, a click: they
        #                             jolt a size bigger), hold trembling, and the beam fires at LANCE_FIRE and sweeps
        end = LANCE_FIRE + LANCE_SWEEP
        up = ease(ramp(t, 0.0, 0.55)) * (1 - ease(ramp(t, end, SIGHT_LEN)))
        lock = 1.0 if LANCE_LOCK <= t < LANCE_FIRE else 0.0
        click = bump(t, LANCE_LOCK, LANCE_LOCK + 0.1)
        fire = ramp(t, LANCE_FIRE, LANCE_FIRE + 0.04) * (1 - ease(ramp(t, end, SIGHT_LEN)))
        recoil = fire * (0.5 + 0.5 * (1 - ease(ramp(t, LANCE_FIRE + 0.08, LANCE_FIRE + 0.4))))   # held while it sweeps
        pre = ease(ramp(t, 0.0, LANCE_FIRE)) * (1 - ramp(t, LANCE_FIRE, LANCE_FIRE + 0.04))
        tr = 0.006 * math.sin(t * 95) * lock + 0.004 * math.sin(t * 70) * fire
        sp = sight_spin(t)
        o = {'Body': {'t': (tr, 0.02 * pre, -0.04 * pre - 0.14 * recoil), 'r': (-4 * pre + 12 * recoil, 0, 0)},
             'Gyro0': {'Q': gyro(0, up, UP), 's': (1 + 0.08 * click,) * 3},
             'Gyro1': {'Q': gyro(1, up, UP), 's': (1 + 0.08 * click,) * 3},
             'Spin0': {'r': (0, sp, 0)}, 'Spin1': {'r': (0, -sp, 0)},
             'Core': {'s': (1 + 0.25 * pre + 0.1 * lock - 0.2 * recoil,) * 3}}
        return full(merge(o, eye(pupil=1 - 0.7 * pre + 0.8 * recoil, iris=1 + 0.18 * pre), plates(0.5 * pre + 0.4 * recoil),
                          spires(0.5 * pre, splay=0.6 * pre), tails(t, 0.6, 0.5 + 0.6 * pre, lean=-6 * pre + 16 * recoil)))

    w_ring = spin_table(lambda t: 120 + 1500 * ease(ramp(t, 0.2, RING_THROW)), 1.6)

    def ring_throw(t):              # the Ring saw (AbRingSaw): the outer ring tips flat and is drawn back to its right,
        #                             whirling faster and faster, the body turning with it; flung forward at RING_THROW
        flat = ease(ramp(t, 0.0, 0.45))
        draw = ease(ramp(t, 0.15, 1.0))
        throw = ease(ramp(t, 1.0, RING_THROW))
        gone = ramp(t, RING_THROW, 1.6)
        back = draw * (1 - throw)
        recoil = throw * (1 - ease(ramp(t, RING_THROW + 0.1, 1.6)))
        o = {'Body': {'t': (0.04 * back, 0, -0.06 * back + 0.08 * recoil), 'r': (-5 * back + 8 * recoil, -22 * back + 14 * recoil, 6 * back)},
             'Gyro0': {'Q': gyro(0, flat * (1 - gone), FLAT),
                       't': tuple(np.array([0.32, -0.02, -0.22]) * back + np.array([0.0, -0.08, 0.7]) * throw * (1 - gone)),
                       's': (1 + 0.15 * draw * (1 - gone),) * 3},
             'Spin0': {'r': (0, w_ring(t), 0)}, 'Spin1': {'r': (0, -90 * t, 0)},
             'Core': {'s': (1 + 0.15 * back,) * 3}}
        return full(merge(o, eye(look_x=-12 * back, pupil=1 - 0.5 * back, iris=1.1), plates(0.3 * back + 0.5 * recoil),
                          spires(0.3 * back), tails(t, 0.7, 0.6 + 0.5 * back, lean=-8 * back + 12 * recoil)))

    w_vol = spin_table(lambda t: 200 + 1300 * ease(ramp(t, 0.0, VOLLEY_SHOTS[0])), 2.2)

    def volley(t):                  # the Shard volley (AbShardVolley): the rings half rise and whirl, the eye narrows, and
        #                             each shard leaves with a recoil (the game hides it as it fires)
        up = 0.55 * ease(ramp(t, 0.0, 0.6)) * (1 - ease(ramp(t, 2.05, 2.2)))
        ch = ease(ramp(t, 0.0, VOLLEY_SHOTS[0]))
        kick = sum(math.exp(-(t - s) / 0.09) for s in VOLLEY_SHOTS if t >= s)
        tr = 0.006 * math.sin(t * 70) * ch
        o = {'Body': {'t': (tr, 0.02 * ch, -0.03 * ch - 0.09 * kick), 'r': (-4 * ch + 9 * kick, 0, 0)},
             'Gyro0': {'Q': gyro(0, up, UP)}, 'Gyro1': {'Q': gyro(1, up, UP)},
             'Spin0': {'r': (0, w_vol(t), 0)}, 'Spin1': {'r': (0, -w_vol(t), 0)},
             'Core': {'s': (1 + 0.2 * ch - 0.1 * kick,) * 3}}
        return full(merge(o, eye(pupil=1 - 0.6 * ch + 0.4 * kick, iris=1 + 0.12 * ch), plates(0.4 * ch + 0.3 * kick),
                          spires(0.4 * ch, splay=0.5 * ch), tails(t, 0.55, 0.6 + 0.6 * ch, lean=-5 * ch + 10 * kick)))

    def grounded(t):                # knocked out of the air (AbGrounded): it tumbles onto its side, lies dazed with the rings
        #                             slack on the floor and the eye rolling, twitches, then rights itself from GROUND_RIGHT
        fall = ease(ramp(t, 0.0, 0.35))
        right = ease(ramp(t, GROUND_RIGHT + 0.15, GROUND_LEN))
        down = fall * (1 - right)
        bounce = bump(t, 0.3, 0.5) * 0.06
        strain = bump(t, GROUND_RIGHT - 0.1, GROUND_RIGHT + 0.3)
        twitch = bump(t, 1.05, 1.2) + bump(t, 1.5, 1.62)
        sh = 0.012 * math.sin(t * 80) * (twitch + strain)
        spin = 60 * t * (1 - down) + 15 * math.sin(t * 3)
        o = {'Body': {'t': (sh + 0.08 * down, -0.52 * down + bounce - 0.1 * strain, 0),
                      'r': (18 * down - 10 * strain, 8 * math.sin(t * 1.3) * down, 68 * down - 12 * strain)},
             'Gyro0': {'Q': gyro(0, 0.75 * down, FLAT), 't': (0.06 * down, -0.12 * down, 0.05 * down)},
             'Gyro1': {'Q': gyro(1, 0.6 * down, qaxis((0, 0, 1), 20)), 't': (-0.05 * down, -0.06 * down, -0.04 * down)},
             'Spin0': {'r': (0, spin, 0)}, 'Spin1': {'r': (0, -spin, 0)},
             'Core': {'s': (1 - 0.15 * down + 0.08 * math.sin(t * 7) * down,) * 3}}
        dazed = down * (1 - strain)
        limp = {}
        for i in range(3):
            for k in range(5):
                limp['T%d_%d' % (i, k)] = {'Q': qmul(qaxis((0, 0, 1), (-25 + 12 * i) * down),
                                                     qaxis((1, 0, 0), -10 * down + (5 + 2 * k) * math.sin(t * 5 - k + i) * (0.3 + strain)))}
        return full(merge(o, eye(look_x=25 * math.sin(t * 2.2) * dazed, look_y=10 * math.sin(t * 3.1) * dazed,
                                 pupil=1 + 0.9 * dazed, iris=1 - 0.1 * dazed),
                          plates(0.4 * down, drop=0.05 * down, tilt=20 * down), spires(-0.05 * down, splay=0.8 * down), limp))

    def fold(k, t):                 # blink_out / blink_in: k 0 open .. 1 folded: the eye shut to a line, the rings tipped flat
        #                             and drawn in tight, the shoulders and crown pulled in, the tails drawn up
        o = {'Body': {'s': (1 - 0.1 * k, 1 + 0.08 * k, 1 - 0.1 * k)},
             'Gyro0': {'Q': gyro(0, k, FLAT), 's': (1 - 0.55 * k,) * 3},
             'Gyro1': {'Q': gyro(1, k, FLAT), 's': (1 - 0.5 * k,) * 3},
             'Spin0': {'r': (0, 200 * t + 400 * k, 0)}, 'Spin1': {'r': (0, -200 * t - 400 * k, 0)},
             'Core': {'s': (1 + 0.2 * k,) * 3}}
        e = eye(pupil=1 - 0.5 * k, iris=1.0)
        e['Iris']['s'] = (1.0, max(0.06, 1 - k), 1.0)
        e['Pupil']['s'] = (1 - 0.5 * k, max(0.06, 1 - k), 1.0)
        return full(merge(o, e, plates(-0.6 * k), spires(-0.5 * k), tails(t, 0.5, 0.5, lean=-25 * k)))

    def blink_out(t):
        return fold(ease(ramp(t, 0.0, 0.3)), t)

    def blink_in(t):
        k = 1 - ease(ramp(t, 0.0, 0.3))
        o = fold(k, t)
        o['Body']['s'] = tuple(np.array(o['Body']['s']) * (1 + 0.08 * bump(t, 0.2, 0.4)))     # a pop as it opens
        return o

    clips = [('float', 4.0, float_), ('charge_bolt', 1.0, charge_bolt), ('sight', SIGHT_LEN, sight),
             ('ring_throw', 1.6, ring_throw), ('volley', 2.2, volley), ('open', 1.0, open_),
             ('grounded', GROUND_LEN, grounded), ('blink_out', 0.35, blink_out), ('blink_in', 0.4, blink_in),
             ('die', 1.6, die)]
    return root, [Anim(n, L, (lambda f: lambda t: full(f(t)))(f), fps=30) for n, L, f in clips]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..',
                                                             'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = build()
    path = os.path.join(out, 'crystal_wisp.glb')
    write_glb(path, root, anims)
    print('wrote', path)


if __name__ == '__main__':
    main()
