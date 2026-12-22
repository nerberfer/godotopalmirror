"""Crystal Wisp in 3D: the Reliquary eye (Drayton picked it, Dec 20 2026, from the three directions in
`wisp_concepts.py`; the first pass, a plain cage round the core, "looked very basic and uninteresting").

    python3 tools/models/wisp_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes crystal_wisp.glb (default: assets/models/enemies/). The geometry is `wisp_body.build_body()`: a pink
core with an eye in it, held in a gyroscope of two crystal rings that turn opposite ways, the sprite's two pink
side shards riding on the rings, a crown of spires, four shoulder clusters, a keel, and three braided ribbon tails.
Every crystal facet is bevelled and the facets that face the core glow pink. Sprite size and place (origin = the
hover origin, core 0.885 m up), facing +Z.

Nodes:
    Body                    everything (bob, tilt)
      Core                  the pink orb
      Eye > Iris, Pupil, Glint   the eye (turn Eye to look; scale Pupil to narrow or dilate it)
      LidU, LidL            its crystal lids, hinged at the core
      Crown > Spire0..3     the spires on top
      Plate0..3             shoulder clusters: front-left, front-right, back-right, back-left
      Keel                  the point under the core
      Gyro0/1 > Spin0/1 > Ring0/1, Shard0/1    the tilted rings (Gyro: tilt, Spin: turn) and their riders
                            (Shard0 and Shard2 on the outer ring, Shard1 on the inner; no clip keys the shards:
                            the game hides them as the Shard volley fires them and grows them back)
      T0_0..8, T1_.., T2_.. the three tail chains (`EnemyModel.drag_prefix = "T"`)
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
from glb_kit import Anim, quat, write_glb
from wisp_body import TAIL_JOINTS, build_body
from wisp_concepts import az, merge, qaxis, qmul

FIRE = 0.55
LANCE_LOCK, LANCE_FIRE, LANCE_SWEEP = 0.9, 1.2, 1.4
SIGHT_LEN = LANCE_FIRE + LANCE_SWEEP + 0.3
RING_THROW = 1.2
VOLLEY_SHOTS = (1.2, 1.6, 2.0)
GROUND_LEN, GROUND_RIGHT = 2.4, 1.9
RIGID = ['Body', 'Core', 'Eye', 'Iris', 'Pupil', 'Glint', 'LidU', 'LidL', 'Crown', 'Spire0', 'Spire1', 'Spire2', 'Spire3', 'Plate0',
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


def plates(open_, drop=0.0, tilt=0.0, breath=None):
    """The shoulders swing out from the core (open_ 0..1, in metres x 0.12), dropping and tipping as they go. breath: a
    phase; each shoulder then breathes a little after the one before it."""
    o = {}
    for i, a in enumerate(PLATE_AZ):
        out = az(a, 1.0, 0.0)
        k = open_ + (0.0 if breath is None else 0.13 * math.sin(breath - 0.75 * i))
        o['Plate%d' % i] = {'t': tuple(out * 0.12 * k + np.array([0, -drop * (1 + 0.4 * (i % 2)), 0])),
                            'Q': qaxis(np.cross([0, 1, 0], out), 25 * k + tilt)}
    return o


def spires(lift, splay=0.0):
    o = {'Crown': {'t': (0, 0.12 * lift, 0)}}
    for i, (a, lean) in enumerate(SPIRES):
        if lean:
            out = az(a, 1.0, 0.0)
            o['Spire%d' % i] = {'Q': qaxis(np.cross([0, 1, 0], out), 18 * splay)}
    return o


def tails(t, period, amp, lean=0.0, swing=0.0):
    """A wave running down each tail (give a loop a whole number of periods). lean (back +) and swing (sideways): degrees
    a fifth of the tail, or functions of time, which reach each joint a little later than the one above it."""
    o = {}
    fl = lean if callable(lean) else (lambda _t: lean)
    fs = swing if callable(swing) else (lambda _t: swing)
    f = 5.0 / TAIL_JOINTS
    for i in range(3):
        for k in range(TAIL_JOINTS):
            d = k / (TAIL_JOINTS - 1)
            w = math.tau * t / period - 3.8 * d + 0.9 * i
            side = amp * f * (3 + 11 * d) * (math.sin(w) + 0.28 * math.sin(2 * w + 0.7 + i))
            back = amp * f * (3 + 6 * d) * math.sin(w + 1.4)
            late = t - 0.035 * k - 0.02 * i
            o['T%d_%d' % (i, k)] = {'Q': qmul(qaxis((0, 0, 1), side + f * fs(late)), qaxis((1, 0, 0), back + f * fl(late)))}
    return o


def ring_out(t, at, decay, freq):
    """A struck thing settling: 1 at `at`, swinging through 0 and dying away."""
    return 0.0 if t < at else math.exp(-(t - at) / decay) * math.cos(math.tau * freq * (t - at))


def darts(t, keys, length):
    """An eye's look: it rests on each (time, x, y) and darts to the next in 0.09 s. Loops."""
    prev = keys[-1]
    x, y = prev[1], prev[2]
    for at, kx, ky in keys:
        k = ease(ramp(t, at, at + 0.09))
        x, y = x + (kx - x) * k, y + (ky - y) * k
    return x, y


def smoothly(t, keys, length, width=0.35):
    """The same look, averaged over `width` seconds either side: how the body turns after the eye."""
    n = 14
    pts = [darts((t - width * 1.2 + (j / (n - 1) * 2 - 1) * width) % length, keys, length) for j in range(n)]
    return sum(p[0] for p in pts) / n, sum(p[1] for p in pts) / n


def eye(look_x=0.0, look_y=0.0, pupil=1.0, iris=1.0, shut=0.0):
    """pupil: the slit's width (1 rest, < 1 narrowed, > 1 dilated). shut: the lids, 0 rest, 1 closed, < 0 wide. The lids
    follow the look a little."""
    return {'Eye': {'r': (look_y, look_x, 0)}, 'Pupil': {'s': (pupil, 1.0, 1.0)}, 'Iris': {'s': (iris, iris, 1.0)},
            'LidU': {'r': (44 * shut + 0.5 * look_y, 0.35 * look_x, 0)}, 'LidL': {'r': (-13 * shut + 0.3 * look_y, 0.35 * look_x, 0)}}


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


def turn_by(q, p):
    a = np.asarray(q[:3], float)
    return p + 2 * np.cross(a, np.cross(a, p) + q[3] * p)


def lay_tails(o, chains, body_at, k, floor=0.03):
    """Tails that would hang through the floor (y 0) lie on it instead: from root to tip, a joint whose bone would end
    under it is turned up until it doesn't. k: how much of that to apply (0 in the air, 1 down)."""
    if k <= 0.0:
        return
    b = o['Body']
    qb = quat(*b['r'])
    for i, bones in enumerate(chains):                 # bones: each joint's own offset, then the last one's to the tip
        p = body_at + np.array(b['t'], float) + turn_by(qb, bones[0])
        w_old, w_new = qb, qb                          # the parent's turn in the world, before and after
        for j in range(len(bones) - 1):
            key = 'T%d_%d' % (i, j)
            g = qmul(w_old, o[key]['Q'])
            v = turn_by(g, bones[j + 1])
            L, low, fixed = np.linalg.norm(v), floor + (0.05 * (1 - j / len(bones))), g
            if p[1] + v[1] < low:
                rise = max(-0.95, min(0.95, (low - p[1]) / L))
                h = np.array([v[0], 0.0, v[2]]) / L + 0.6 * np.array([1.0, 0.0, 0.5 - 0.5 * i])   # it spills away from the body
                aim = h / np.linalg.norm(h) * math.sqrt(1 - rise * rise) + np.array([0.0, rise, 0.0])
                turn = math.degrees(math.acos(max(-1.0, min(1.0, float(aim @ v) / L))))
                fixed = qmul(qaxis(np.cross(v, aim), turn * k), g)
                v = turn_by(fixed, bones[j + 1])
            p = p + v
            o[key]['Q'] = qmul(w_new * np.array([-1, -1, -1, 1]), fixed)
            w_old, w_new = g, fixed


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
    root = build_body()
    rest = {n: find(root, n).r for n in ('Gyro0', 'Gyro1')}
    chains = []
    for i in range(3):
        bones = [np.array(find(root, 'T%d_%d' % (i, k)).t, float) for k in range(TAIL_JOINTS)]
        chains.append(bones + [bones[-1]])
    body_at = np.array(find(root, 'Body').t, float)
    UP = qaxis((1, 0, 0), 90)               # a ring stood upright facing +Z (a sight round the eye)
    FLAT = np.array([0.0, 0.0, 0.0, 1.0])   # a ring lying flat

    def gyro(i, k, to, wob=(0.0, 0.0)):
        """Ring i's tilt, k of the way from rest to `to`, rocked by wob degrees about x and z."""
        q = slerp(rest['Gyro%d' % i], to, k)
        return qmul(qmul(qaxis((1, 0, 0), wob[0]), qaxis((0, 0, 1), wob[1])), q) if wob != (0.0, 0.0) else q

    # the Sight lance's spin: up to 1080 deg/s, slowing to a dead stop at LANCE_LOCK with the shards level (the
    # rings read as a sight), still until LANCE_FIRE, then turning again
    def w_sight(t):
        return 1080 * ease(ramp(t, 0.0, 0.45)) * (1 - ramp(t, 0.5, LANCE_LOCK)) + 240 * ramp(t, LANCE_FIRE, LANCE_FIRE + 0.4)
    raw = spin_table(w_sight, SIGHT_LEN)
    fix = -(raw(LANCE_LOCK) % 180)

    def sight_spin(t):
        return raw(t) + fix * ramp(t, 0.0, LANCE_LOCK)

    LOOKS = [(0.55, 17, 3), (1.35, -15, -5), (1.95, -8, 6), (2.9, 9, -3), (3.45, 0, 0)]

    def float_(t):                  # 4 s loop: it hangs on a slow figure of eight, leaning into it; the eye darts about, blinks
        #                             as it goes, and the body turns after it; the rings turn a full circle each way,
        #                             surging and rocking, the crown and shoulders breathe one after another
        L = 4.0
        w = math.tau * t / L
        x, y = darts(t, LOOKS, L)
        bx, by = smoothly(t, LOOKS, L)
        blink = bump(t, 0.5, 0.68) + bump(t, 2.84, 3.02) + 0.8 * bump(t, 3.06, 3.2)
        o = {'Body': {'t': (0.045 * math.sin(w), 0.05 * math.sin(2 * w), 0.02 * math.cos(w)),
                      'r': (3 * math.sin(2 * w - 0.9) + 0.4 * by, 0.55 * bx, -5 * math.cos(w - 0.5) + 1.2 * math.sin(3 * w))},
             'Spin0': {'r': (0, 360 * t / L + 16 * math.sin(2 * w), 0)}, 'Spin1': {'r': (0, -360 * t / L + 14 * math.sin(2 * w + 1.9), 0)},
             'Gyro0': {'Q': gyro(0, 0, UP, (6 * math.sin(w + 0.4), 5 * math.sin(w - 1.0)))},
             'Gyro1': {'Q': gyro(1, 0, UP, (6 * math.sin(w + 2.4), 6 * math.sin(w + 1.1)))},
             'Core': {'s': (1 + 0.035 * math.sin(4 * w),) * 3}}
        return merge(o, eye(x - 0.3 * bx, y - 0.3 * by, pupil=1 + 0.18 * math.sin(2 * w + 1), shut=0.1 + 0.07 * math.sin(2 * w) + 0.9 * blink),
                     plates(0.15, breath=2 * w), spires(0.12 * math.sin(2 * w - 1.0), splay=0.16 + 0.16 * math.sin(2 * w - 1.5)),
                     tails(t, L / 2, 1.0, lean=lambda u: 3 * math.sin(math.tau * u / L * 2), swing=lambda u: 5 * math.cos(math.tau * u / L - 0.5)))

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
                     spires(0.6 * pre, splay=pre), tails(t, 0.6, 0.5 + 0.4 * pre, lean=-8 * pre + 14 * recoil))

    def open_(t):                   # 1 s loop: the Exposed pose: spent and wide open. It heaves for breath, shoulders and
        #                             spires splayed, the rings slack and rolling, the eye staring wide and rolling, the core throbbing
        w = math.tau * t
        heave = math.sin(w)
        tr = 0.008 * math.sin(w * 9)
        o = {'Body': {'t': (tr + 0.015 * math.sin(w + 1), -0.06 + 0.035 * heave, 0), 'r': (10 + 5 * math.sin(w - 0.7), 0, 4 * math.sin(w + 1.2))},
             'Spin0': {'r': (0, 24 * math.sin(w), 0)}, 'Spin1': {'r': (0, 24 * math.sin(w + 2), 0)},
             'Gyro0': {'Q': gyro(0, 0.35, FLAT, (9 * math.sin(w - 0.6), 9 * math.cos(w - 0.6))), 't': (0, -0.05 + 0.015 * math.sin(w - 1.2), 0)},
             'Gyro1': {'Q': gyro(1, 0.35, FLAT, (10 * math.cos(w - 0.9), 10 * math.sin(w - 0.9))), 't': (0, -0.07 + 0.015 * math.sin(w - 1.6), 0)},
             'Core': {'s': (1.12 + 0.07 * math.sin(2 * w),) * 3}}
        return merge(o, eye(9 * math.sin(w + 0.5), -5 + 5 * math.cos(w + 0.5), pupil=1.75 + 0.15 * math.sin(2 * w), iris=1.12, shut=-0.34 + 0.08 * heave),
                     plates(0.95, drop=0.03, breath=w), spires(0.8 + 0.12 * math.sin(w - 0.8), splay=1.0 + 0.2 * math.sin(w - 1.1)),
                     tails(t, 1.0, 0.75, lean=lambda u: 4 * math.sin(math.tau * u)))

    def die(t):                     # 1.6 s: the eye flickers and its pupil swallows the iris, the rings grind to a stop
        #                             and fall slack off their tilt, the cage loosens and sags, the tails go limp;
        #                             the game drops it and crumbles the pieces
        stop = ease(ramp(t, 0.0, 0.9))
        spin = 90 * (t - 0.5 * t * stop)
        flick = 1.0 if (math.sin(t * 45) > -0.2 or t < 0.25) else 0.5
        dil = 1 + 2.5 * ease(ramp(t, 0.2, 1.0))
        dim = (1 - 0.45 * ease(ramp(t, 0.6, 1.4))) * (0.75 + 0.25 * flick)
        loose = ease(ramp(t, 0.3, 1.4))
        sh = 0.02 * math.sin(t * 70) * (1 - ramp(t, 0.4, 0.8))
        o = {'Body': {'t': (sh, -0.06 * loose, 0), 'r': (16 * loose, 0, -10 * loose)},
             'Spin0': {'r': (0, spin, 0)}, 'Spin1': {'r': (0, -spin, 0)},
             'Gyro0': {'t': (0.04 * loose, -0.25 * loose, 0), 'r': (-40 * loose, 0, 25 * loose)},
             'Gyro1': {'t': (-0.05 * loose, -0.3 * loose, 0), 'r': (35 * loose, 0, -30 * loose)},
             'Core': {'s': (max(0.05, dim),) * 3}}
        limp = tails(t, 0.8, 1.0 - 0.75 * loose, lean=lambda u: -9 * ease(ramp(u, 0.3, 1.4)) + 10 * bump(u, 0.0, 0.35))
        return merge(o, eye(0, -10 * loose, pupil=dil, iris=1.0, shut=0.1 - 0.45 * bump(t, 0.0, 0.5) + 0.62 * ease(ramp(t, 0.55, 1.5)) + 0.3 * (1 - flick) * (t < 0.9)), plates(0.5 * loose, drop=0.12 * loose,
                     tilt=30 * loose), spires(-0.1 * loose, splay=1.4 * loose), limp)


    def sight(t):                   # the Sight lance (AbSightLance): it draws back and squints while the rings swing upright round
        #                             the eye like a gunsight and spin up, then slow to a dead stop at LANCE_LOCK (the aim locks,
        #                             a click: they jolt a size bigger); it holds trembling, and at LANCE_FIRE the beam bursts out,
        #                             kicks it back, and it strains against the beam while it sweeps
        end = LANCE_FIRE + LANCE_SWEEP
        rest_ = 1 - ease(ramp(t, end, SIGHT_LEN))
        up = ease(ramp(t, 0.06, 0.6)) * rest_
        lock = 1.0 if LANCE_LOCK <= t < LANCE_FIRE else 0.0
        click = bump(t, LANCE_LOCK, LANCE_LOCK + 0.1)
        dip = bump(t, 0.0, 0.4)

        def recoil(u):              # the kick, then held against the beam, giving way a little and pushing back
            on = ramp(u, LANCE_FIRE, LANCE_FIRE + 0.04) * (1 - ease(ramp(u, end, SIGHT_LEN)))
            return on * (0.5 + 0.55 * math.exp(-max(0.0, u - LANCE_FIRE - 0.05) / 0.14) + 0.12 * math.sin((u - LANCE_FIRE) * 7.5))
        r = recoil(t)
        fire = min(1.0, 2 * r)
        pre = ease(ramp(t, 0.0, LANCE_FIRE)) * (1 - ramp(t, LANCE_FIRE, LANCE_FIRE + 0.04))
        tr = 0.006 * math.sin(t * 95) * lock + 0.005 * math.sin(t * 70) * fire
        sp = sight_spin(t)
        wob = 2.5 * math.sin(t * 31) * fire
        o = {'Body': {'t': (tr, 0.02 * pre - 0.05 * dip, -0.07 * pre - 0.15 * r), 'r': (-7 * pre + 6 * dip + 13 * r, 0, 2.5 * math.sin(t * 9) * fire)},
             'Gyro0': {'Q': gyro(0, up, UP, (wob, 0.0)), 's': (1 + 0.08 * click + 0.03 * fire,) * 3},
             'Gyro1': {'Q': gyro(1, up, UP, (-wob, 0.0)), 's': (1 + 0.08 * click + 0.03 * fire,) * 3},
             'Spin0': {'r': (0, sp, 0)}, 'Spin1': {'r': (0, -sp, 0)},
             'Core': {'s': (1 + 0.2 * pre + 0.08 * lock - 0.12 * r,) * 3}}
        burst = math.exp(-max(0.0, t - LANCE_FIRE) / 0.1) if t >= LANCE_FIRE else 0.0
        return full(merge(o, eye(pupil=1 - 0.7 * pre + 0.8 * r, iris=1 + 0.1 * pre, shut=0.1 * rest_ + 0.36 * pre + 0.12 * lock - 0.45 * burst + 0.1 * fire),
                          plates(0.5 * pre + 0.55 * r, breath=t * 9), spires(0.5 * pre + 0.2 * r, splay=0.6 * pre + 0.9 * r),
                          tails(t, 0.7, 0.6 + 0.35 * pre, lean=lambda u: -7 * ease(ramp(u, 0.1, LANCE_FIRE)) * (1 - ramp(u, LANCE_FIRE, LANCE_FIRE + 0.05)) + 17 * recoil(u))))

    w_ring = spin_table(lambda t: 120 + 1500 * ease(ramp(t, 0.2, RING_THROW)), 1.6)

    def ring_throw(t):              # the Ring saw (AbRingSaw): the body turns away first, the outer ring tips flat and is drawn back
        #                             after it to its right, whirling faster and faster; the body whips round and flings it at
        #                             RING_THROW, swings past and settles
        flat = ease(ramp(t, 0.0, 0.45))
        turn = ease(ramp(t, 0.05, 0.75)) + 0.12 * ramp(t, 0.75, 1.0)      # still winding at the top
        draw = ease(ramp(t, 0.18, 1.02))
        whip = ramp(t, 0.98, RING_THROW) ** 2
        throw = ramp(t, 1.03, RING_THROW) ** 1.6
        gone = ramp(t, RING_THROW, 1.6)
        back = draw * (1 - throw)

        def yaw(u):
            wind = ease(ramp(u, 0.05, 0.75)) + 0.12 * ramp(u, 0.75, 1.0)
            return -27 * wind * (1 - ramp(u, 0.98, RING_THROW) ** 2) + 24 * ring_out(u, RING_THROW, 0.13, 1.3)
        follow = ring_out(t, RING_THROW, 0.15, 1.2)
        o = {'Body': {'t': (0.06 * turn * (1 - whip), -0.03 * back, -0.08 * back + 0.13 * follow),
                      'r': (-6 * turn * (1 - whip) + 13 * follow, yaw(t), 9 * turn * (1 - whip) - 7 * follow)},
             'Gyro0': {'Q': gyro(0, flat * (1 - gone), FLAT, (5 * math.sin(t * 23) * back, 0.0)),
                       't': tuple(np.array([0.32, -0.02, -0.22]) * back + np.array([0.0, -0.08, 0.7]) * throw * (1 - gone)),
                       's': (1 + 0.15 * draw * (1 - gone),) * 3},
             'Gyro1': {'Q': gyro(1, 0, UP, (-8 * back + 12 * follow, 10 * back))},
             'Spin0': {'r': (0, w_ring(t), 0)}, 'Spin1': {'r': (0, -90 * t - 60 * draw, 0)},
             'Core': {'s': (1 + 0.15 * back,) * 3}}
        return full(merge(o, eye(look_x=-0.75 * yaw(t), pupil=1 - 0.5 * back, iris=1.08, shut=0.1 + 0.3 * back - 0.35 * max(0.0, follow)),
                          plates(0.3 * back + 0.5 * max(0.0, follow), breath=t * 6), spires(0.3 * back, splay=0.3 * back + 0.5 * follow),
                          tails(t, 0.8, 0.7, lean=lambda u: 12 * ring_out(u, RING_THROW, 0.16, 1.2) - 6 * ease(ramp(u, 0.1, 0.9)) * (1 - ramp(u, 1.0, RING_THROW)),
                                swing=lambda u: (yaw(u) - yaw(u - 0.12)) * 0.9)))

    w_vol = spin_table(lambda t: 200 + 1300 * ease(ramp(t, 0.0, VOLLEY_SHOTS[0])), 2.2)

    def volley(t):                  # the Shard volley (AbShardVolley): the rings half rise and whirl, the eye narrows, and each
        #                             shard leaves with a kick that twists it, a different way each time (the game hides it as it fires)
        up = 0.55 * ease(ramp(t, 0.0, 0.6)) * (1 - ease(ramp(t, 2.05, 2.2)))
        ch = ease(ramp(t, 0.0, VOLLEY_SHOTS[0]))

        def kick(u, sides=(1, 1, 1)):
            return sum(sd * math.exp(-(u - s) / 0.1) for s, sd in zip(VOLLEY_SHOTS, sides) if u >= s)
        k, tw = kick(t), kick(t, (1, -1, 0.7))
        draw = sum(bump(t, s - 0.2, s + 0.02) for s in VOLLEY_SHOTS)             # a pull forward before each
        tr = 0.006 * math.sin(t * 70) * ch
        o = {'Body': {'t': (tr - 0.03 * tw, 0.02 * ch, -0.03 * ch + 0.04 * draw - 0.12 * k), 'r': (-4 * ch - 5 * draw + 13 * k, 14 * tw, -6 * tw)},
             'Gyro0': {'Q': gyro(0, up, UP, (9 * k, 0.0))}, 'Gyro1': {'Q': gyro(1, up, UP, (-9 * k, 0.0))},
             'Spin0': {'r': (0, w_vol(t), 0)}, 'Spin1': {'r': (0, -w_vol(t), 0)},
             'Core': {'s': (1 + 0.2 * ch - 0.1 * k,) * 3}}
        return full(merge(o, eye(look_x=-9 * tw, pupil=1 - 0.6 * ch + 0.4 * k, iris=1 + 0.08 * ch, shut=0.1 + 0.3 * ch - 0.5 * k),
                          plates(0.4 * ch + 0.4 * k, breath=t * 8), spires(0.4 * ch + 0.3 * k, splay=0.5 * ch + 0.5 * k),
                          tails(t, 0.7, 0.6 + 0.3 * ch, lean=lambda u: -5 * ease(ramp(u, 0.0, VOLLEY_SHOTS[0])) + 13 * kick(u),
                                swing=lambda u: -9 * kick(u, (1, -1, 0.7)))))

    def grounded(t):                # knocked out of the air (AbGrounded): it tumbles onto its side and bounces, the rings clatter
        #                             down after it, rocking faster and lower like dropped coins; it lies dazed, breathing, the
        #                             eye rolling under drooping lids, heaves itself half up at 1.2 s and flops back, then
        #                             rights itself from GROUND_RIGHT
        fall = ramp(t, 0.0, 0.3) ** 1.7
        right = ease(ramp(t, GROUND_RIGHT + 0.12, GROUND_LEN))
        down = fall * (1 - right)
        bounce = 0.11 * bump(t, 0.3, 0.52) + 0.035 * bump(t, 0.52, 0.66)
        tryup = ease(ramp(t, 1.12, 1.38)) * (1 - ramp(t, 1.42, 1.56) ** 2)
        flop = ring_out(t, 1.56, 0.12, 4.0)
        strain = bump(t, GROUND_RIGHT - 0.12, GROUND_RIGHT + 0.3)
        sh = 0.012 * math.sin(t * 80) * (0.8 * tryup + strain)
        breath = math.sin(t * 5.2) * down

        def coin(at, tilt):         # a dropped ring: rocks round its rim, ever lower and quicker, then lies still
            u = max(0.0, t - at)
            a = tilt * math.exp(-u / 0.38) * min(1.0, u / 0.05) * (1 - right)
            ph = math.tau * (2.2 * u + 1.6 * u * u)
            return (a * math.sin(ph) + 5 * tryup, a * math.cos(ph))
        roll = 68 * down - 22 * tryup - 14 * strain + 7 * ring_out(t, 0.3, 0.12, 3.5) + 6 * flop
        o = {'Body': {'t': (sh + 0.08 * down, -0.36 * down + bounce + 0.05 * tryup - 0.08 * strain + 0.012 * breath, 0),
                      'r': (18 * down - 10 * strain - 8 * tryup, 10 * math.sin(t * 1.3) * down + 9 * tryup, roll)},
             'Gyro0': {'Q': gyro(0, 0.75 * down, FLAT, coin(0.32, 24)), 't': (0.06 * down, -0.12 * down + 0.5 * bounce, 0.05 * down)},
             'Gyro1': {'Q': gyro(1, 0.6 * down, qaxis((0, 0, 1), 20), coin(0.4, 20)), 't': (-0.05 * down, -0.06 * down + 0.4 * bounce, -0.04 * down)},
             'Spin0': {'r': (0, 60 * t * (1 - down) + 80 * (1 - math.exp(-t / 0.5)), 0)},
             'Spin1': {'r': (0, -60 * t * (1 - down) - 70 * (1 - math.exp(-t / 0.5)), 0)},
             'Core': {'s': (1 - 0.13 * down + 0.05 * breath + 0.1 * tryup,) * 3}}
        dazed = down * (1 - strain) * (1 - 0.6 * tryup)
        hit = max(0.0, ring_out(t, 0.3, 0.14, 1.5))
        limp = {}
        for i in range(3):
            for k in range(TAIL_JOINTS):
                u = t - 0.03 * k
                fl = ramp(u, 0.0, 0.3) ** 1.7 * (1 - ease(ramp(u, GROUND_RIGHT + 0.12, GROUND_LEN)))
                lash = 9 * math.sin(math.tau * 1.9 * t - 0.55 * k + i) * (bump(t, 1.05, 1.6) + bump(t, GROUND_RIGHT - 0.15, GROUND_LEN))
                lap = (2.0 + 0.35 * k) * math.sin(t * 4.4 - 0.55 * k + 1.3 * i)
                limp['T%d_%d' % (i, k)] = {'Q': qmul(qaxis((0, 0, 1), (-14 + 7 * i) * fl + lash + 0.5 * lap),
                                                     qaxis((1, 0, 0), -5.5 * fl + lap - 9 * (ring_out(u, 0.3, 0.12, 2.5) if u > 0.3 else 0.0)))}
        lay_tails({**o, **limp}, chains, body_at, ease(ramp(t, 0.12, 0.34)) * (1 - ease(ramp(t, GROUND_RIGHT + 0.1, GROUND_RIGHT + 0.42))))
        return full(merge(o, eye(look_x=24 * math.sin(t * 5.4) * dazed, look_y=13 * math.cos(t * 5.4) * dazed, pupil=1 + 0.9 * dazed,
                                 iris=1 - 0.05 * dazed, shut=0.1 + 0.32 * dazed + 0.3 * strain + 0.5 * hit + 0.5 * bump(t, 0.85, 1.05) + 0.6 * flop * (flop > 0)),
                          plates(0.4 * down + 0.2 * tryup + 0.25 * hit, drop=0.05 * down, tilt=20 * down, breath=t * 5.2),
                          spires(-0.05 * down, splay=0.8 * down + 0.6 * hit), limp))

    def fold(k, t, d=1.0):          # blink_out / blink_in: k 0 open .. 1 folded: the lids snap shut, the rings tip flat and draw in
        #                             tight, the shoulders and crown pull in after them, the tails are drawn up
        late = ease(ramp(k, 0.25, 1.0))
        o = {'Body': {'s': (1 - 0.12 * late, 1 + 0.12 * late, 1 - 0.12 * late), 't': (0, 0.05 * late, 0), 'r': (0, 70 * late * d, 0)},
             'Gyro0': {'Q': gyro(0, k, FLAT), 's': (1 - 0.55 * k,) * 3},
             'Gyro1': {'Q': gyro(1, k, FLAT), 's': (1 - 0.5 * k,) * 3},
             'Spin0': {'r': (0, 200 * t + 400 * k, 0)}, 'Spin1': {'r': (0, -200 * t - 400 * k, 0)},
             'Core': {'s': (1 + 0.15 * k,) * 3}}
        return full(merge(o, eye(pupil=1 - 0.5 * k, shut=0.1 + 0.9 * min(1.0, 2 * k)), plates(-0.5 * late), spires(-0.5 * late),
                          tails(t, 0.8, 0.5, lean=lambda u: -22 * late, swing=lambda u: 6 * late * d)))

    def blink_out(t):
        return fold(ease(ramp(t, 0.0, 0.3)), t)

    def blink_in(t):
        k = 1 - ease(ramp(t, 0.0, 0.3))
        o = fold(k, t, -1.0)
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
