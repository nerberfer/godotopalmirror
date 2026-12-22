"""The Unblinking Sentry, the sandstone floors' boss: the Sand Sentry (sentry_rig.py, sentry_body.py) grown into a ruined
obelisk, with a broken spire for a crown and two slabs heaved up like shoulders, plus the clips its fight needs.
Run: python3 sentry_boss_rig.py [out.glb]

Its own clips: gaze_low (the floor arc: fires at 0.9), gust (draws in air, blows at 1.6), wring and sweep (the sweeping stare; the storeys' turning against each
other is the game's, SentryEyes.twist), slump, blind and wake (all eyes shut: AbBlinded). The lids of shut, straining and
staring eyes are the game's too (SentryEyes)."""
import math
import os
import sys

import numpy as np

import sentry_body as sb
import sentry_rig as sr
from glb_kit import Anim, write_glb
from sentry_rig import JOINTS, OUTWARD, lids, pose, shudder, smooth, track

# Changed before anything is built: the shapes and the death read these tables.
sb.kit.DOMAIN = ((-1.7, -0.1, -1.7), (1.7, 3.7, 1.7))
sb.BLOCKS.update({
    'BlockCrown': ((0.03, 3.04, -0.05), (0.6, 0.94, 0.58), (6, -4), 31),
    'BlockHornLeft': ((-0.55, 1.78, -0.12), (0.36, 0.98, 0.42), (-6, 17), 32),
    'BlockHornRight': ((0.54, 1.62, -0.16), (0.36, 0.78, 0.4), (8, -21), 33),
})
sb.SHAPE.update({'BlockCrown': dict(taper=0.06, cut=((0.75, 1.0, 0.35), 0.4)), 'BlockHornLeft': dict(taper=0.03, cut=((-0.7, 0.8, 0.4), 0.45)),
                 'BlockHornRight': dict(taper=0.03, cut=((0.8, 0.9, -0.4), 0.38))})
for nm, r in (('Eye1', 0.13), ('Eye3', 0.155)):            # which eye blazes tells you the dodge, so none is as small as the floor Sentry's
    sb.EYES[nm] = (sb.EYES[nm][0], r, *sb.EYES[nm][2:])
sb.EYES['Eye0'] = ((0.14, 2.1, 0.30), *sb.EYES['Eye0'][1:])     # the floor Sentry's sits a touch higher and its cracks glow (Dec 22 2026); not asked for here
sb.CRACK_GLOW = 0
sb.EYE_GLOW = (1.3, 0.62, 0.42)      # and they burn brighter: the pit is darker than the halls
sb.GRIPPED += ('BlockHornLeft', 'BlockHornRight')
sr.CARRY['J4'] += ('BlockCrown',)
sr.CARRY['J3'] += ('BlockHornLeft', 'BlockHornRight')
sr.PIECES.update({'BlockCrown': 15, 'BlockHornLeft': 11, 'BlockHornRight': 10})
sb.TRIS['BlockCrown'] = 5000
OUTWARD.update({'BlockHornLeft': (-1, 0.5, -0.2), 'BlockHornRight': (1, 0.5, -0.2), 'BlockCrown': (0, 0.8, 0)})
sr.FALLS.update({'BlockCrown': (0.2, (0.5, 0.3, -1.0), (-80, 25, 30)), 'BlockHornLeft': (0.34, (-1.5, 0.5, -0.3), (10, 30, 98)),
                 'BlockHornRight': (0.16, (1.5, 0.5, -0.4), (20, -20, -94))})
sr.FALLS_HEAVY.update({'BlockCrown': (0.04, (0.5, 1.8, -2.4), (-120, 25, 30)), 'BlockHornLeft': (0.03, (-2.4, 1.7, -1.4), (10, 30, 110)),
                       'BlockHornRight': (0.05, (2.4, 1.5, -1.6), (20, -20, -104))})
REST = (0, 0, 0)
SLOW = math.sqrt(1.4)            # it stands 1.4 times the floor Sentry's size (sentry_boss.tscn): its blocks fall for longer


def spread(out, apart, turn=0.0):
    """The blocks stand off the flesh by `apart` metres."""
    for n, (nm, d) in enumerate(OUTWARD.items()):
        if nm != 'BlockTop':
            out[nm] = {'t': tuple(apart * np.array(d)), 'r': (0, 0, turn * math.sin(n * 2.1))}


def gaze_low(t):                 # 1.5 s, fires at 0.9: hunches down on its foot with the lowest eye screwed shut, then heaves up off it
    keys = lambda a, tw, c: [(0, REST, ''), (0.12, (-2, 0, 0), 'ease'), (0.5, (a, tw, 0), 'ease'), (0.82, (a * 1.15, tw * 1.3, 0), 'ease'),
                             (0.9, (c, 0, 0), 'blow'), (1.0, (c * 1.25, 0, 0), 'out'), (1.2, (c, 0, 0), 'ease'), (1.5, REST, 'ease')]
    out = pose(t, 0.9, {'J1': keys(-7, 6, 9), 'J2': keys(12, -9, -9), 'J3': keys(12, 8, -9), 'J4': keys(10, -7, -7)},
               [(0, (0,), ''), (0.5, (-0.05,), 'ease'), (0.82, (-0.065,), 'ease'), (0.9, (0.035,), 'blow'), (1.2, (0.02,), 'ease'), (1.5, (0,), 'ease')])
    strain = smooth((t - 0.35) / 0.45) * (t < 0.9)
    for n, j in enumerate(JOINTS):
        x, y, z = out[j]['r']
        out[j]['r'] = (x + shudder(t, 0.92, 1.8), y, z + strain * 0.9 * math.sin(math.tau * 9 * t + n * 1.3))
    k = float(track(t, [(0, (0,), ''), (0.5, (1,), 'ease'), (0.82, (1,), 'ease'), (0.9, (-0.6,), 'blow'), (1.2, (-0.3,), 'ease'), (1.5, (0,), 'ease')])[0])
    for nm in ('BlockLow', 'BlockHeel'):                                          # the foot's stones are squeezed out as it sinks
        out[nm] = {'t': tuple(0.07 * k * np.array(OUTWARD[nm])), 'r': (0, 0, -6 * k * OUTWARD[nm][0])}
    low = [(0, (0,), ''), (0.35, (1,), 'ease'), (0.83, (1,), 'ease'), (0.9, (-1,), 'blow'), (1.2, (-1,), 'ease'), (1.5, (0,), 'ease')]
    lids(out, '3', float(track(t, low)[0]))
    for i, d in (('2', 0.05), ('1', 0.1), ('0', 0.15)):
        lids(out, i, 0.7 * smooth((t - d - 0.1) / 0.3) * (1 - smooth((t - 0.9 - d) / 0.15)))
    return out


def gust(t):                     # 2.1 s, blows at 1.6: rocks back swelling with air, eyes screwed shut, then throws itself open at you
    keys = lambda a, tw, c: [(0, REST, ''), (0.16, (3, 0, 0), 'ease'), (0.9, (-a, tw, 0), 'ease'), (1.45, (-a * 1.3, tw * 1.3, 0), 'ease'),
                             (1.6, (c, 0, 0), 'blow'), (1.7, (c * 1.2, 0, 0), 'out'), (2.1, REST, 'ease')]
    out = pose(t, 1.6, {'J1': keys(4, 3, 6), 'J2': keys(6, -5, 8), 'J3': keys(7, 5, 8), 'J4': keys(8, -4, 7)},
               [(0, (0,), ''), (0.16, (-0.03,), 'ease'), (0.9, (0.04,), 'ease'), (1.45, (0.06,), 'ease'), (1.6, (-0.05,), 'blow'), (2.1, (0,), 'ease')])
    full = smooth((t - 0.9) / 0.5) * (t < 1.6)
    for n, j in enumerate(JOINTS):
        x, y, z = out[j]['r']
        out[j]['r'] = (x + shudder(t, 1.62, 2.0 + 0.5 * n), y, z + full * 1.0 * math.sin(math.tau * 10 * t + n * 1.3))
    spread(out, float(track(t, [(0, (0,), ''), (0.16, (-0.02,), 'ease'), (1.45, (0.05,), 'ease'), (1.6, (0.14,), 'blow'), (2.1, (0,), 'ease')])[0]))
    lids(out, '01234', float(track(t, [(0, (0,), ''), (0.4, (1,), 'ease'), (1.48, (1,), 'ease'), (1.6, (-1,), 'blow'), (1.8, (-1,), 'ease'), (2.1, (0,), 'ease')])[0]))
    return out


TALL = {'J1': (0, 0, 0), 'J2': (-3, 0, 0), 'J3': (-4, 0, 0), 'J4': (-3, 0, 0)}    # how it stands while it sweeps


def wring(t):                    # 2.0 s, lets go at 2.0: sinks and strains against its own turning, then stretches up tall, blocks lifting off it
    keys = lambda tall, a, z: [(0, REST, ''), (0.2, (-2, 0, 0), 'ease'), (0.9, (a, 0, z), 'ease'), (1.7, (a * 1.25, 0, -z), 'ease'), (2.0, tall, 'blow')]
    out = pose(t, 2.0, {'J1': keys(TALL['J1'], 3, 2), 'J2': keys(TALL['J2'], 7, -3), 'J3': keys(TALL['J3'], 8, 3), 'J4': keys(TALL['J4'], 9, -4)},
               [(0, (0,), ''), (0.9, (-0.04,), 'ease'), (1.7, (-0.055,), 'ease'), (2.0, (0.05,), 'blow')])
    strain = smooth((t - 0.6) / 1.0) * (1 - smooth((t - 1.75) / 0.25))
    for n, j in enumerate(JOINTS):
        x, y, z = out[j]['r']
        out[j]['r'] = (x, y, z + strain * 1.1 * math.sin(math.tau * 8 * t + n * 1.3))
    spread(out, float(track(t, [(0, (0,), ''), (0.9, (-0.015,), 'ease'), (1.7, (-0.02,), 'ease'), (2.0, (0.07,), 'blow')])[0]))
    return out


def sweep(t):                    # 1.0 s loop: tall and loose, humming with it
    w = lambda per, ph=0.0: math.sin(math.tau * t / per + ph)
    out = {j: {'r': (r[0] + 0.7 * w(0.5, n), 0, 1.6 * w(1.0, -n * 0.8)), 't': (0, 0.05 + 0.006 * w(0.5, n), 0)} for n, (j, r) in enumerate(TALL.items())}
    for n, (nm, d) in enumerate(OUTWARD.items()):
        if nm != 'BlockTop':
            out[nm] = {'t': tuple((0.07 + 0.012 * w(0.5, n * 1.7)) * np.array(d)), 'r': (1.5 * w(1.0, n), 0, 1.5 * w(0.5, n * 2.3))}
    return out


# hung open: each storey slides off the one under it, the head lolling
HUNG = {'J1': ((3, 0, 7), (0, -0.04, 0)), 'J2': ((8, 6, -19), (0.03, -0.09, 0)), 'J3': ((9, -8, 22), (-0.03, -0.09, 0)), 'J4': ((17, 10, -30), (0.02, -0.07, 0))}
LOOSE = 0.12


def slump(t):                    # 0.7 s: jolts upright, blind, then everything lets go and drops
    out = {}
    for n, (j, (r, at)) in enumerate(HUNG.items()):
        u = t - 0.03 * n
        back = (-5, 0, 3 - 6 * (n % 2))
        out[j] = {'r': tuple(track(u, [(0, REST, ''), (0.16, back, 'out'), (0.26, tuple(np.array(back) * 1.15), 'ease'), (0.5, r, 'blow'), (0.58, tuple(0.9 * np.array(r)), 'out'), (0.7 - 0.03 * n, r, 'ease')])),
                  't': tuple(track(u, [(0, REST, ''), (0.16, (0, 0.03, 0), 'out'), (0.26, (0, 0.03, 0), 'ease'), (0.5, at, 'blow'), (0.7 - 0.03 * n, at, 'ease')]))}
    k = float(track(t, [(0, (0,), ''), (0.26, (0.02,), 'ease'), (0.52, (LOOSE,), 'blow'), (0.6, (LOOSE * 0.85,), 'out'), (0.7, (LOOSE,), 'ease')])[0])
    for nm, d in OUTWARD.items():
        if nm != 'BlockTop':
            out[nm] = {'t': tuple(k * (np.array(d) + (0, -0.55, 0))), 'r': (0, 0, -100 * k * d[0])}
    lids(out, '01234', smooth(t / 0.12))
    return out


def blind(t):                    # 2.4 s loop: heaving for breath, the storeys grinding on each other, eyes squeezed shut
    w = lambda ph, per=2.4: math.sin(math.tau * t / per - ph)
    out = {}
    for n, (j, (r, at)) in enumerate(HUNG.items()):
        out[j] = {'r': (r[0] + 2.0 * (w(0.5 * n) + math.sin(0.5 * n)), r[1] + 2.5 * (w(0.5 * n + 0.6) + math.sin(0.5 * n + 0.6)), r[2] + 2.2 * (w(0.5 * n + 0.3) + math.sin(0.5 * n + 0.3))),
                  't': (at[0], at[1] + 0.012 * w(0.4 * n, 1.2) + 0.012 * math.sin(0.4 * n), at[2])}
    for n, (nm, d) in enumerate(OUTWARD.items()):
        if nm != 'BlockTop':
            k = LOOSE + 0.02 * (w(n, 1.2) + math.sin(n))
            out[nm] = {'t': tuple(k * (np.array(d) + (0, -0.55, 0))), 'r': (0, 0, -100 * k * d[0])}
    lids(out, '01234', 1.0)
    return out


def wake(t):                     # 1.1 s, lands at 0.8: drags itself together and up, stretches tall with every eye flying open, slams shut
    out = {}
    for n, (j, (r, at)) in enumerate(HUNG.items()):
        u = t - 0.03 * n * min(abs(t - 0.8) / 0.12, 1.0) * (t > 0.05)
        tw = (6, -9, 9, -12)[n]
        out[j] = {'r': tuple(track(u, [(0, r, ''), (0.1, tuple(1.08 * np.array(r)), 'ease'), (0.5, (-4, tw, 0), 'ease'), (0.69, (-6, tw * 1.25, 0), 'ease'), (0.8, (3, 0, 0), 'blow'), (1.1, REST, 'ease')])),
                  't': tuple(track(u, [(0, at, ''), (0.1, tuple(1.1 * np.array(at)), 'ease'), (0.5, (0, 0.06, 0), 'ease'), (0.69, (0, 0.075, 0), 'ease'), (0.8, (0, -0.07, 0), 'blow'), (1.1, REST, 'ease')]))}
    k = float(track(t, [(0, (LOOSE,), ''), (0.5, (0.1,), 'ease'), (0.69, (0.13,), 'ease'), (0.8, (-0.03,), 'blow'), (1.1, (0,), 'ease')])[0])
    sag = 1 - smooth((t - 0.1) / 0.35)
    for nm, d in OUTWARD.items():
        if nm != 'BlockTop':
            out[nm] = {'t': tuple(k * (np.array(d) + (0, -0.55 * sag, 0))), 'r': (0, 0, -100 * k * d[0] * sag)}
    lids(out, '01234', float(track(t, [(0, (1,), ''), (0.3, (1,), 'ease'), (0.42, (-1,), 'blow'), (0.72, (-1,), 'ease'), (0.8, (0.9,), 'blow'), (1.1, (0,), 'ease')])[0]))
    return out


def slowed(name, length, fn):
    return name, length * SLOW, lambda t: fn(t / SLOW)


CLIPS = [c for c in sr.CLIPS if c[0] in ('idle', 'charge_bolt', 'laser', 'stunned')] + [
    ('gaze_low', 1.5, gaze_low), ('gust', 2.1, gust), ('wring', 2.0, wring), ('sweep', 1.0, sweep), ('slump', 0.7, slump), ('blind', 2.4, blind), ('wake', 1.1, wake),
    slowed('die', 2.6, sr.dying(sr.fold_up, sr.FALLS, 0.75)), slowed('die_heavy', 1.4, sr.dying(sr.thrown_back, sr.FALLS_HEAVY, 0.4, True))]


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'enemies', 'sentry_boss.glb')
    root = sr.build()
    root.name = 'SentryBoss'
    write_glb(out, root, [Anim(n, ln, fn, fps=30) for n, ln, fn in CLIPS], indexed=True)
    print('wrote', out)


if __name__ == '__main__':
    main()
