"""Clip kit: poses keyed over time with overlap, for the enemy rigs (the rules are in the enemy animation skill).

    q = Curves(rest, keys, hits, lag)       q(t) -> {channel: value}, every channel its own curve
    jolt(t, at, strength)                   a blow's shudder: a quick swing that dies away from the moment of contact
"""
import math

import numpy as np

TAU = math.tau
FPS = 30                      # keys a second: blows at 0.9 and 1.2 s fall on a frame (at 24 they landed a frame late)
LAG_FADE = 0.2                # the lag fades out this long before a blow and back in after it: contacts stay on their frame


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def vec(v):
    return np.atleast_1d(np.asarray(v, float))


def jolt(t, at, k):
    """A blow's shudder, `k` strong: a quick swing that dies away, from the moment of contact."""
    u = t - at
    return k * math.exp(-u / 0.13) * math.sin(TAU * 4.5 * u) if u > 0 else 0.0


class Curves:
    """q(t) from keys [(time, pose, curve)]. A pose names only the channels that move; the rest carries over from the pose
    before. curve 'ease' (comes to rest at the pose), 'flow' (passes through it: a breakdown in the middle of a move, no
    stop), 'snap' (accelerating: a blow), 'out' (fast then settling) or 'hold'. `hits`: times when a blow or a contact
    lands, where every channel is exactly on its key. `lag`: {channel: seconds it runs behind the keys}."""
    def __init__(s, rest, keys, hits=(), lag=()):
        s.rest, s.lag = rest, dict(lag)
        s.T = [k[0] for k in keys]
        s.C = [k[2] for k in keys]
        s.full, cur = [], {c: vec(v) for c, v in rest.items()}
        for _, pose, _c in keys:
            cur = {**cur, **{c: vec(v) for c, v in pose.items()}}
            s.full.append(cur)
        s.hits = tuple(hits) + (s.T[-1],)

    def slope(s, c, i):
        """The speed through key i: only where the move flows on through it, and never past the key's own value."""
        T, full = s.T, s.full
        if i <= 0 or i >= len(T) - 1 or s.C[i] != 'flow':
            return 0.0 * full[i][c]
        a = (full[i][c] - full[i - 1][c]) / (T[i] - T[i - 1])
        b = (full[i + 1][c] - full[i][c]) / (T[i + 1] - T[i])
        return np.where(a * b > 0, 2 * a * b / np.where(a + b == 0, 1, a + b), 0.0)

    def value(s, c, t):
        T, full = s.T, s.full
        if t <= T[0]:
            return full[0][c]
        if t >= T[-1]:
            return full[-1][c]
        i = next(n for n in range(1, len(T)) if t <= T[n])
        a, b, dt = full[i - 1][c], full[i][c], T[i] - T[i - 1]
        x = (t - T[i - 1]) / dt
        if s.C[i] == 'snap':
            return a + (b - a) * x * x
        if s.C[i] == 'out':
            return a + (b - a) * (1 - (1 - x) ** 2)
        if s.C[i] == 'hold':
            return a
        x2, x3 = x * x, x * x * x
        return ((2 * x3 - 3 * x2 + 1) * a + (x3 - 2 * x2 + x) * dt * s.slope(c, i - 1) +
                (3 * x2 - 2 * x3) * b + (x3 - x2) * dt * s.slope(c, i))

    def __call__(s, t):
        w = min(ease(abs(t - h) / LAG_FADE) for h in s.hits)
        return {c: s.value(c, t - s.lag.get(c, 0.0) * w) for c in s.rest}
