"""The Sporemother, a Grotto boss: the Spore Puffer grown old and huge (its sculpt, `spore_body.py`, and its rig, `spore_rig.py`).

    python3 tools/models/spore_boss_rig.py [out_dir]        (needs what spore_rig.py needs)

Writes puffer_boss.glb (default: assets/models/enemies/). What makes her herself: darker, sicklier skin, a crown of long thorns, spores
glowing in her pores and swelling out of her back, a brow pressed down over her eyes, and a ragged skin between her tentacles that opens
like an umbrella.

Clips: float, spin_web, stunned and die are the puffer's own, with her scowl. Hers:
    drop     the umbrella drop: opens at 0.4 .. 1.0, falls from 1.6, lands at 1.82, her ring leaves at 2.37 (AbPufferDrop)
    cap      sways a toadstool cap up to speed over her head and flings it at 1.1 (AbPufferThrow)
    wave     draws up and slaps every tentacle down at 1.1: thorns along the floor (AbPufferThrow)
    sag      spent: sinks onto her tentacles and pants (AbPufferSag)
    pop      swells, bursts at 0.75 and is on the floor at 1.15; popped (loop) lies there; fill gets her up again (AbPufferPop)
"""
import math
import os
import sys

import numpy as np

import spore_body as sb
import spore_rig as sr
from clip_kit import Curves, jolt
from glb_kit import Material, write_glb
from spore_rig import C, CURL_W, DEPTH, FLARE_W, N, RY, bump, ease, qaxis, qmul, ramp

LAND, RING = 1.82, 2.37
BURST, DOWN = 0.75, 1.15
CLOSED = 14                   # degrees her lids hang lower than the puffer's

# ===================================================================== her body
SKIN = sb.hx('0b191e 12272b 1b3737 274944 365b4f 496d59 61805f 80966c a3ad7d ccc993')
sb.RAMPS.update(skin=SKIN, hi1=SKIN[1:] + SKIN[-1:], hi2=SKIN[2:] + SKIN[-1:] * 2, hi3=SKIN[3:] + SKIN[-1:] * 3, low=SKIN[:1] + SKIN[:-1],
                spot=sb.hx('050d12 08151b 0c1e25 11282e 173338 1e3e40 274b49 325951 40685a 527a65'),
                sock=sb.hx('0a1418 0f1d20 15282a 1c3334 243f3d 2e4b45 3a584e 486657 587461 6a836c'),
                lips=sb.hx('07090d 0c1216 131c1e 1c2828 283632 36463c 465847 596d52 71855f 8c9c70'))
sb.PALE = sb.hx('141f24 1f2d30 2b3c3d 394c4a 4a5e57 5d7164 728572 8a9980 a3ad8f bcc0a0')
sb.TEAL = sb.hx('040c12 07141b 0b1e26 112932 18353d 214248 2b5052 375f5b 456e64 567e6e')
CROWN = [(deg, az, ln * (1.75 if deg < 45 else 1.45), ()) for deg, az, ln, _ in sb.THORNS]
sb.THORNS = CROWN + [(18, 60, 0.3, ()), (19, -65, 0.33, ()), (48, 120, 0.3, ()), (47, -125, 0.32, ()), (80, 100, 0.26, ()), (81, -104, 0.27, ()),
                       (12, 100, 0.13, ()), (22, -20, 0.12, ()), (30, 130, 0.13, ()), (52, 105, 0.12, ()), (50, -108, 0.13, ()), (55, 165, 0.14, ())]

_parts, _tentacles = sb.parts, sb.tentacles


def glow_mat():
    y, x = np.mgrid[0:16, 0:16]
    d = np.hypot(x - 5.5, y - 5.5) / 10
    from PIL import Image
    r = np.array(sb.hx('e4f7a8 b4e468 82c044 578f38 33602f 1e4029'))
    img = Image.fromarray(r[np.clip((d * 5.5).astype(int), 0, 5)].astype(np.uint8))
    m = Material('puffer_boil', img, rough=0.35, emissive=(0.62, 0.62, 0.62), emissive_tex=True)
    return m


def parts(B, jt):
    """Spores glowing down in her pores, and clusters of boils swelling out of her crown and back."""
    _parts(B, jt)
    m, jh = glow_mat(), {jt['Head']: 1.0}
    uv = lambda p: (min(max(0.5 + 0.48 * p[0], 0.02), 0.98), min(max(0.5 - 0.48 * p[1], 0.02), 0.98))
    for i, (p, r) in enumerate(sb.PITS):
        if i % 3 != 2:
            n = (p - C) / np.linalg.norm(p - C)
            sb.ball(B, m, p + n * r * 0.02, r * 0.72, np.eye(3), jh, uv, 8, 6)
    rng = np.random.default_rng(21)
    fang = Material('puffer_fang', sb.strip('5a5a3a 8f8a5c c0b884 e8e2b8'), rough=0.55)
    for i, (p, d) in enumerate(sb.ring(sb.MOUTH + sb.MOUTH_AX * 0.004, sb.MOUTH_AX, 0.1, 9)):              # long ones crossing over her mouth
        sb.thorn(B, fang, p, -d * 0.6 + sb.MOUTH_AX * 0.8 + rng.normal(0, 0.14, 3), 0.019, rng.uniform(0.09, 0.14), {jt['Mouth']: 1.0},
                 curl=-d * 0.9, n=4)
    for deg, az in ((40, 42), (46, -38), (74, 150), (70, -165), (30, -150), (82, -80), (80, 72)):
        a, b = math.radians(deg), math.radians(az)
        d = np.array((math.sin(a) * math.sin(b), math.cos(a), math.sin(a) * math.cos(b)))
        e1 = np.cross(d, (0.2, 1, 0.3)); e1 /= np.linalg.norm(e1)
        e2 = np.cross(d, e1)
        for k in range(5):
            w, o = math.tau * k / 4 + rng.uniform(0, 0.8), (0 if k == 4 else rng.uniform(0.07, 0.1))
            q = d + (math.cos(w) * e1 + math.sin(w) * e2) * o / 0.47
            q /= np.linalg.norm(q)
            r = rng.uniform(0.062, 0.078) if k == 4 else rng.uniform(0.03, 0.055)
            sb.ball(B, m, C + q * np.array(sb.R) * (1.0 if k == 4 else 0.985), r, np.eye(3), jh, uv, 9, 7)


def web_skin():
    """The skin between her tentacles, across by down: thin and dark, veined, a pale torn hem."""
    from PIL import Image
    from scipy import ndimage
    rng = np.random.default_rng(14)
    y, x = np.mgrid[0:48, 0:48]
    u, v = (x + 0.5) / 48, (y + 0.5) / 48
    r = np.array(sb.hx('08161b 0d2226 143034 1d4040 2a524a 3e6a55 5f8a5c 93b56a'))
    n = ndimage.gaussian_filter(rng.random((48, 48)), 1.6)
    val = 2.0 + 14 * (n - n.mean()) + 1.6 * np.abs(2 * u - 1) ** 3
    for k in range(5):                                 # veins fanning down it, forking
        c = 0.5 + (k - 2) * 0.17 * (0.6 + 0.7 * v) + 0.025 * np.sin(9 * v + 2 * k)
        val += 2.0 * (np.abs(u - c) < 0.016) + 1.3 * ((np.abs(u - c - 0.09 * np.clip(v - 0.5, 0, 1)) < 0.014) & (v > 0.5))
    val += 3.4 * np.clip((v - 0.9) / 0.08, 0, 1)
    return Image.fromarray(r[np.clip(np.round(val + rng.normal(0, 0.3, u.shape)), 0, 7).astype(int)].astype(np.uint8))


def tentacles(B, sps, chains, body_):
    """Hers, and the skin stretched from each to the next (not across her face)."""
    _tentacles(B, sps, chains, body_)
    m = Material('puffer_web', web_skin(), rough=0.8)
    order = sorted(range(len(sps)), key=lambda i: math.atan2(sps[i].out[0], sps[i].out[2]) % math.tau)
    rng = np.random.default_rng(8)
    rows, cols = 9, 8
    for a, b in zip(order, order[1:]):
        A, Bb = sps[a], sps[b]
        tear = rng.uniform(-0.05, 0.05, cols + 1)
        tear[1:-1:2] -= 0.055                          # torn into points
        P, W = {}, {}
        for i in range(rows + 1):
            for k in range(cols + 1):
                s = k / cols
                hem = 0.36 + 0.24 * abs(2 * s - 1) ** 1.6 + (tear[k] if 0 < k < cols else 0.0)
                u = 0.02 + (hem - 0.02) * i / rows
                p = A.at(u) * (1 - s) + Bb.at(u) * s
                mid = (A.out + Bb.out) / np.linalg.norm(A.out + Bb.out)
                P[i, k] = p + mid * 0.05 * math.sin(math.pi * s) * (1 - 0.5 * i / rows)
                w = {}
                for sp, ch, share in ((A, chains[a], 1 - s), (Bb, chains[b], s)):
                    for j, x in sp.weights(u, ch, body_).items():
                        w[j] = w.get(j, 0.0) + x * share
                top = sorted(w.items(), key=lambda e: -e[1])[:4]
                t = sum(x for _, x in top)
                W[i, k] = {j: x / t for j, x in top}
        for i in range(rows):
            for k in range(cols):
                q = [(i, k), (i, k + 1), (i + 1, k + 1), (i + 1, k)]
                for tri in ((0, 1, 2), (0, 2, 3)):
                    pts, js = [P[q[e]] for e in tri], [W[q[e]] for e in tri]
                    uv = [(q[e][1] / cols * 0.96 + 0.02, q[e][0] / rows * 0.96 + 0.02) for e in tri]
                    out = np.array((*(sum(pts) / 3 - C)[[0]], 0, *(sum(pts) / 3 - C)[[2]]))
                    out /= np.linalg.norm(out)
                    for sg in (1, -1):                 # both sides, a hair apart
                        B.tri(m, *[p + out * 0.005 * sg for p in pts], *uv, *js, outward_from=sum(pts) / 3 - out * sg)


sb.parts, sb.tentacles = parts, tentacles


# ===================================================================== her clips
def clips_of(kit):
    specs, phase, face, head, pod, merge = kit.specs, kit.phase, kit.face, kit.head, kit.pod, kit.merge
    turn = lambda q, v: v + 2 * np.cross(q[:3], np.cross(q[:3], v) + q[3] * v)
    rest_on = lambda sy: RY * sy + 0.03 - C[1]                               # the Body's move that rests her underside on the floor

    def splayed(y, sx, sy, tilt=0.0, reach=0.12):
        """Every tentacle solved flat on the floor from root to tip with the body moved by y: each joint's (outward, sideways)."""
        out = []
        for ti, sp in enumerate(specs):
            q0 = qaxis((1, 0, 0), tilt)
            P = [sp.at(u) for u in sb.SEG] + [sp.at(1.0)]
            at, bends = C + (0, y, 0) + turn(q0, (P[0] - C) * (sx, sy, sx)), []
            for k in range(N):
                l = 8 * math.sin(4.6 * DEPTH[k] + phase[ti])
                low = max(sp.radius(sb.SEG[k]) + 0.012, at[1] - 0.12)
                tries = []
                for b in np.arange(-70, 116, 1.5):
                    q = qmul(q0, qmul(qaxis(sp.side, -b), qaxis(sp.out, l)))
                    d = turn(q, P[k + 1] - P[k])
                    tries.append((abs(at[1] + d[1] - low) - reach * (d @ sp.out) + 0.0002 * abs(b), b, q, d))
                _, b, q0, d = min(tries, key=lambda e: e[0])
                at = at + d
                bends.append((b, l))
            out.append(bends)
        return out

    REST = dict(x=0, y=0, z=0, pitch=0, roll=0, sx=1, sy=1, cheeks=1, mouth=1, lid=0, brow=0, flare=0, curl=0, pupil=1, sway=1, lie=0, look=0, dead=0)

    def play(curves, t, flat=None, idle_at=0.0, shake=0.0, late=0.22, extra=None):
        """Her pose at t: the keyed channels over the float's own drift, the tentacles catching up from root to tip."""
        q = {c: float(v[0]) for c, v in curves(t).items()}
        chan = lambda c, at: float(curves(max(at, 0.0))[c][0])
        y, pitch, roll, sq, fn = kit.idle(idle_at + t)
        w = q['sway']

        def bend(ti, k, d):
            at = t - late * d - 0.03 * (0.5 + 0.5 * math.sin(2.3 * phase[ti]))
            b, l = fn(ti, k, d)
            b = w * b + (1.0 if specs[ti].outer else 0.9) * chan('flare', at) * FLARE_W[k] + chan('curl', at) * CURL_W[k]
            l = w * l + shake * 130 * d * math.sin(t * 83 + phase[ti])
            if flat is not None:
                f = min(max(chan('lie', t - 0.35 * late * d), 0.0), 1.0)
                b, l = b + (flat[ti][k][0] - b) * f, l + (flat[ti][k][1] - l) * f
            if extra:
                eb, el = extra(ti, k, d)
                b, l = b + eb, l + el
            return b, l
        dead = q['dead']
        rolls = [((i - 1) * 9 * dead + 5 * dead * math.sin(3 * t + 2 * i), q['look'] - 24 * dead) for i in range(3)]
        lids = [q['lid'] - 30 + (10 * (i == 0) - 14 * (i == 2)) * dead for i in range(3)]
        o = merge({'Body': {'t': (q['x'] + shake * math.sin(t * 91), w * y + q['y'], q['z']),
                            'Q': qmul(qaxis((1, 0, 0), w * pitch + q['pitch']), qaxis((0, 0, 1), w * roll + q['roll']))}},
                  face(lids, brow=q['brow'], cheeks=q['cheeks'], mouth=q['mouth'], pupil=q['pupil'], rolls=rolls), pod(0),
                  head(q['sx'] - w * sq, q['sy'] + 0.8 * w * sq))
        return kit.tentacles_too(o, bend)

    # ---- the umbrella drop: she draws in tight, throws every tentacle open over your head and holds there straining, looking down at you;
    #      hitches up, falls with them streaming over her, and splats, her skin spread over the floor. A heave sends the ring
    drop_y = rest_on(0.62)
    drop_flat = splayed(drop_y, 1.28, 0.62)
    drop_c = Curves(REST, [
        (0.0, {}, 'ease'),
        (0.3, dict(y=-0.12, sx=0.9, sy=0.94, flare=-22, curl=26, lid=20, brow=0.012, mouth=0.8, cheeks=0.9, sway=0.6), 'flow'),
        (0.7, dict(y=0.05, pitch=20, sx=1.07, sy=1.0, flare=88, curl=-18, lid=-6, mouth=1.5, look=16, sway=0.4), 'flow'),
        (1.02, dict(y=0.08, pitch=28, sx=1.1, sy=0.98, flare=112, curl=-46, mouth=1.7, look=22, sway=0.35), 'ease'),
        (1.42, dict(y=0.11, pitch=31, sx=1.13, sy=0.96, flare=120, curl=-58, brow=0.024, pupil=0.7), 'ease'),
        (1.6, dict(y=0.3, pitch=22, sx=0.98, sy=1.12, flare=92, curl=-24, mouth=1.2, sway=0.1), 'ease'),
        (1.74, dict(y=0.12, pitch=6, sx=0.88, sy=1.2, flare=128, curl=26, mouth=2.0, lid=-10), 'flow'),
        (LAND, dict(y=drop_y, pitch=0, sx=1.28, sy=0.62, lie=1, flare=80, curl=0, cheeks=1.35, mouth=1.6, lid=40, brow=0.03, look=0, sway=0), 'snap'),
        (2.02, dict(y=rest_on(0.8), sx=1.14, sy=0.8, cheeks=1.1, lid=16, mouth=1.2), 'ease'),
        (2.24, dict(y=rest_on(0.95), sx=1.02, sy=0.95, cheeks=1.45, mouth=0.8, lid=24), 'ease'),
        (RING, dict(y=rest_on(0.66), sx=1.24, sy=0.66, cheeks=0.8, mouth=2.0, lid=44), 'snap'),
        (2.62, dict(y=rest_on(0.86), sx=1.06, sy=0.88, cheeks=1.0, mouth=1.1, lid=10, brow=0.01, lie=0.9), 'flow'),
        (2.95, dict(y=-0.2, sx=0.95, sy=1.06, lie=0.1, flare=-12, curl=20, lid=4, sway=0.6), 'flow'),
        (3.3, {**REST}, 'ease')], hits=(LAND, RING), lag=dict(brow=0.03, lid=0.02, look=0.04))

    def drop(t):
        def hit(ti, k, d):                             # the slap runs out along them, and again with the ring
            u = [t - at - 0.1 * d for at in (LAND, RING)]
            return sum(-13 * a * d * math.exp(-x / 0.1) * math.sin(math.tau * 5 * x) for x, a in zip(u, (1, 0.7)) if x > 0), 0.0
        o = play(drop_c, t, drop_flat, shake=0.006 * ramp(t, 1.0, 1.5) * (t < 1.6), extra=hit)
        k = jolt(t, LAND, 0.16) + jolt(t, RING, 0.09)
        o['Head']['s'] = tuple(np.array(o['Head']['s']) * (1 + 0.5 * k, 1 - k, 1 + 0.5 * k))
        return o

    # ---- the cap: she sinks and sways round under it as it grows, faster and faster, her tentacles thrown up after its spin, leans far back
    #      with it, and whips her whole head forward: it goes at 1.1. Her tentacles follow through after it
    cap_c = Curves(REST, [
        (0.0, {}, 'ease'),
        (0.22, dict(y=-0.16, pitch=8, sx=1.1, sy=0.88, flare=-16, curl=26, lid=20, mouth=0.75, sway=0.6), 'ease'),
        (0.55, dict(y=-0.04, z=-0.05, pitch=-10, sx=0.98, sy=1.04, flare=36, curl=-24, lid=-4, mouth=1.3, look=-10, sway=0.3), 'flow'),
        (0.86, dict(y=0.02, z=-0.2, pitch=-27, sx=0.94, sy=1.1, flare=64, curl=-40, mouth=1.6, look=-14, brow=0.02), 'ease'),
        (0.98, dict(z=-0.24, pitch=-31, sx=0.95, sy=1.09, flare=68, curl=-44), 'ease'),
        (1.1, dict(y=-0.08, z=0.26, pitch=27, sx=1.08, sy=0.92, flare=20, curl=30, mouth=2.1, lid=26, brow=0.034, look=0, sway=0), 'snap'),
        (1.26, dict(y=-0.1, z=0.2, pitch=33, sx=1.04, sy=0.95, flare=-28, curl=44, mouth=1.7, lid=14), 'out'),
        (1.5, dict(y=-0.03, z=0.06, pitch=8, sx=0.98, sy=1.03, flare=8, curl=-8, mouth=1.1, lid=4, brow=0.01, sway=0.6), 'flow'),
        (1.85, {**REST}, 'ease')], hits=(1.1,), lag=dict(brow=0.03, look=0.05))

    def cap(t):
        k, a = ramp(t, 0.15, 0.7) * (1 - ramp(t, 0.96, 1.08)), math.tau * (0.6 * t + 1.5 * t * t)          # round and round under it

        def whirl(ti, j, d):
            return k * 9 * d * math.sin(a - phase[ti] - 2 * d), k * 26 * d * math.sin(a - phase[ti] - 2.5 * d)
        o = play(cap_c, t, extra=whirl)
        o['Body']['t'] = tuple(np.array(o['Body']['t']) + (0.07 * k * math.sin(a), 0, 0.05 * k * math.cos(a)))
        o['Body']['Q'] = qmul(qaxis((0, 0, 1), -6 * k * math.sin(a)), np.asarray(o['Body']['Q'], float))
        return o

    # ---- the thorns: she hauls herself up tall and thin with every tentacle gathered in under her, hangs there a moment, then slaps them all
    #      down on the floor at once (1.1) and bears down on them as it tears away; peels herself off again
    wave_y = rest_on(0.8)
    wave_flat = splayed(wave_y, 1.16, 0.8, 8)
    wave_c = Curves(REST, [
        (0.0, {}, 'ease'),
        (0.18, dict(y=-0.1, sx=1.08, sy=0.92, lid=24, brow=0.02, mouth=0.7, flare=18, curl=-10, sway=0.6), 'ease'),
        (0.62, dict(y=0.24, z=-0.06, pitch=-12, sx=0.88, sy=1.16, lid=0, flare=-6, curl=52, mouth=1.2, cheeks=1.35, look=14, sway=0.25), 'flow'),
        (0.86, dict(y=0.32, z=-0.08, pitch=-16, sx=0.85, sy=1.2, flare=26, curl=70, cheeks=1.5, look=18), 'ease'),
        (0.96, dict(y=0.33, pitch=-14, sx=0.86, sy=1.19, flare=70, curl=20), 'flow'),
        (1.1, dict(y=wave_y, z=0.1, pitch=14, sx=1.16, sy=0.8, lie=1, flare=80, curl=0, cheeks=1.1, mouth=2.0, lid=36, brow=0.034, look=0, sway=0), 'snap'),
        (1.24, dict(y=rest_on(0.92), pitch=10, sx=1.08, sy=0.9, mouth=1.6), 'ease'),
        (1.42, dict(y=rest_on(0.84), pitch=13, sx=1.12, sy=0.84, mouth=1.9, lid=26), 'ease'),
        (1.7, dict(y=-0.14, z=0.02, pitch=2, sx=0.96, sy=1.05, lie=0.1, flare=-10, curl=18, mouth=1.0, lid=6, brow=0.01, sway=0.6), 'flow'),
        (2.05, {**REST}, 'ease')], hits=(1.1,), lag=dict(brow=0.03, lid=0.02, look=0.05))

    def wave(t):
        def slap(ti, k, d):                            # it runs out along them and their ends jump
            u = t - 1.1 - 0.09 * d
            return (-17 * d * math.exp(-u / 0.1) * math.sin(math.tau * 5 * u) if u > 0 else 0.0), 0.0
        o = play(wave_c, t, wave_flat, late=0.12, shake=0.004 * ramp(t, 0.6, 1.0) * (t < 1.0), extra=slap)
        k = jolt(t, 1.1, 0.12)
        o['Head']['s'] = tuple(np.array(o['Head']['s']) * (1 + 0.5 * k, 1 - k, 1 + 0.5 * k))
        return o

    # ---- spent: she sinks down onto her own tentacles, her head lolling at your height, and pants: deep and quick at first, slower as she gets
    #      her breath back
    sag_y = -0.5
    sag_flat = splayed(sag_y, 1.03, 0.92, 9)
    sag_c = Curves(REST, [
        (0.0, {}, 'ease'),
        (0.22, dict(y=0.05, pitch=-8, sx=1.06, sy=1.06, lid=6, mouth=1.4, flare=20, curl=-20, sway=0.6), 'flow'),
        (0.62, dict(y=sag_y - 0.09, pitch=17, roll=-4, sx=1.1, sy=0.84, lie=1, lid=38, brow=0.01, mouth=1.5, flare=60, sway=0.1), 'ease'),
        (0.95, dict(y=sag_y + 0.02, pitch=9, roll=-6, sx=1.03, sy=0.92, lid=28), 'ease'),
        (2.2, dict(roll=5, pitch=12), 'ease'),
        (3.5, dict(roll=-3, pitch=7, lid=20), 'ease'),
        (4.4, dict(roll=0, pitch=4, lid=10, mouth=1.2), 'ease'),
        (5.0, dict(lid=4), 'ease')], lag=dict(lid=0.05, roll=0.05))

    def sag(t):
        o = play(sag_c, t, sag_flat)
        u = max(t - 0.7, 0.0)
        br = math.sin(math.tau * (1.75 * u - 0.09 * u * u)) * min(u / 0.3, 1.0) * (1 - 0.1 * u)
        return breathe(o, br, 0.05)

    def breathe(o, br, k):
        o['Head']['s'] = tuple(np.array(o['Head']['s']) * (1 + k * br, 1 + 0.7 * k * br, 1 + k * br))
        o['Body']['t'] = tuple(np.array(o['Body']['t']) + (0, 0.5 * k * br, 0))
        o['Mouth']['s'] = tuple(np.array(o['Mouth']['s']) * (1 - 0.22 * br))
        for c in ('CheekR', 'CheekL'):
            o[c]['s'] = tuple(np.array(o[c]['s']) * (1 + 1.6 * k * br))
        return o

    # ---- fed too many: she blows up tight as a drum, eyes starting out of her head, bursts, and what is left drops, an empty sack
    sack_y = rest_on(0.5)
    sack_flat = splayed(sack_y, 1.2, 0.5, 5)
    SACK = dict(x=0, y=sack_y, z=0, pitch=6, roll=5, sx=1.2, sy=0.5, cheeks=0.75, mouth=1.55, lid=50, brow=0.02, flare=40, curl=0, pupil=0.4, sway=0,
                lie=1, look=0, dead=1)
    pop_c = Curves(REST, [
        (0.0, {}, 'ease'),
        (0.12, dict(y=-0.08, sx=0.9, sy=0.9, lid=46, mouth=0.6, flare=-26, curl=36, sway=0.2), 'ease'),
        (0.4, dict(y=0.08, sx=1.26, sy=1.24, cheeks=1.6, mouth=1.1, lid=-6, flare=52, curl=-10, pupil=0.5), 'flow'),
        (0.68, dict(y=0.16, pitch=-12, sx=1.52, sy=1.46, cheeks=1.95, mouth=0.7, lid=-16, flare=86, curl=20, pupil=0.35), 'ease'),
        (BURST, dict(y=0.17, pitch=-14, sx=1.6, sy=1.52, flare=92, curl=30), 'ease'),
        (0.82, dict(y=0.1, pitch=10, roll=-14, sx=0.8, sy=0.86, cheeks=0.7, mouth=2.4, lid=20, flare=120, curl=40, dead=1), 'out'),
        (DOWN, dict({**SACK}, sx=1.32, sy=0.38, y=rest_on(0.38)), 'snap'),
        (1.36, {**SACK}, 'ease')], hits=(BURST, DOWN))

    def pop(t):
        throb = ramp(t, 0.15, 0.6) * (t < BURST)
        o = play(pop_c, t, sack_flat, shake=0.022 * throb + 0.004 * (t < 0.12))
        k = 0.035 * throb * math.sin(math.tau * (5 * t + 6 * t * t)) + jolt(t, DOWN, -0.12)
        o['Head']['s'] = tuple(np.array(o['Head']['s']) * (1 + k, 1 + k, 1 + k))
        return o

    still = Curves(REST, [(0.0, {**SACK}, 'ease'), (1.0, {}, 'ease')])

    def popped(t):                                     # 2.0 s loop: what is left of her heaves for breath, and her tips twitch
        a = math.tau * t / 2.0

        def twitch(ti, k, d):
            return 2.5 * d * max(math.sin(2 * a - 4 * d + phase[ti]), 0), (1 + 5 * d) * math.sin(a - 4 * d + phase[ti])
        o = play(still, 0.5, sack_flat, extra=twitch)
        o['Body']['Q'] = qmul(qaxis((0, 0, 1), 5 + 3 * math.sin(a)), qaxis((1, 0, 0), 6 + 2 * math.cos(a)))
        for i in range(3):                             # each eye wanders by itself
            o[f'Eye{i}'] = {'Q': qmul(qaxis((0, 1, 0), 15 * math.cos(a + 2.1 * i)), qaxis((1, 0, 0), 11 * math.sin(a + 2.1 * i)))}
        return breathe(o, math.sin(2 * a), 0.075)

    fill_c = Curves(REST, [
        (0.0, {**SACK}, 'ease'),
        (0.22, dict(y=rest_on(0.78), sx=1.16, sy=0.78, cheeks=1.3, mouth=0.7, lid=30, dead=0.4, roll=0), 'flow'),
        (0.36, dict(y=rest_on(0.7), sx=1.1, sy=0.72, cheeks=1.0, mouth=1.3), 'flow'),
        (0.62, dict(y=rest_on(1.12), sx=1.2, sy=1.12, cheeks=1.6, mouth=0.7, lid=0, dead=0, pitch=-6, pupil=1), 'flow'),
        (0.86, dict(y=0.05, pitch=-14, sx=1.1, sy=1.14, cheeks=1.2, mouth=2.1, lid=-14, lie=0.1, flare=46, curl=-20, brow=0.03, sway=0.4), 'ease'),
        (1.3, {**REST}, 'ease')])

    def fill(t):
        return play(fill_c, t, sack_flat, shake=0.006 * bump(t, 0.6, 1.1))

    def scowl(fn, close=CLOSED):
        def out(t):
            o = fn(t)
            for i in range(3):
                l = o[f'Lid{i}']
                l['Q'] = qmul(qaxis(kit.lid_ax[i], close), np.asarray(l['Q'], float))
            y = np.asarray(o['Brow']['t'], float)
            o['Brow']['t'] = tuple(y + (0, -0.016, 0.008))
            return o
        return out
    clips = {nm: (ln, fn) for nm, ln, fn in kit.clips}
    old = [(nm, clips[nm][0], scowl(clips[nm][1], c)) for nm, c in (('float', CLOSED), ('stunned', 0), ('die', 0), ('spin_web', CLOSED))]
    return old + [('drop', 3.3, scowl(drop)), ('cap', 1.85, scowl(cap)), ('wave', 2.05, scowl(wave)), ('sag', 5.0, scowl(sag, 4)), ('pop', 1.36, scowl(pop, 0)), ('popped', 2.0, scowl(popped, 0)),
                  ('fill', 1.3, scowl(fill))]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(sr.HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = sr.spore_puffer(clips_of)
    path = os.path.join(out, 'puffer_boss.glb')
    write_glb(path, root, anims, indexed=True)
    print(f'puffer_boss.glb  tris={tris}  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
