"""Vine Lasher design directions (Dec 20 2026; Drayton: the first 3D pass is "kind of just a boring piranha plant",
and the whip only reached close, so stepping away beat it).

    python3 tools/models/vine_concepts.py OUT_DIR [a b c]

Writes vine_lasher_<a|b|c>.glb: today's flytrap (vine_rig.py) with each direction's parts added, for comparison
renders only (static: the new parts hang off the Root joint or the joint they sit on). All three share broad
serrated leaves round the base, moss on the mound and glowing pods, the detail the first pass lacked.

    a  Thorn hydra: two long whip vines (about 5 m) coil on the floor round it, barbed with hooked thorns and leaf
       tufts, each ending in a spiked seed flail. The vines do the lashing at range; the trap bites up close.
    b  Strangler bloom: a ruff of curling petals flares behind the trap, a creeper spirals up the stalk and glowing
       seed lanterns hang under the head. The stalk uncoils to lunge the head far out.
    c  Root warden: a web of roots spreads across the floor about 4.5 m round it, arching out of the soil in places,
       studded with glowing fungus caps. Attacks rise out of the roots anywhere in that web.
"""
import math
import os
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Material, write_glb
import vine_rig as V
from rig_shapes import cone, hexc, solid_texture, sphere
from vine_rig import leaf, leaf_texture, mini_trap, moss


# ===================================================================== textures
def petal_texture(w=16, h=48):
    """A petal: the maw's deep pink at its foot, warming to coral, cream at the frilled tip, darker veins."""
    stops = [(0.0, '3a1222'), (0.25, '501c2f'), (0.55, '99454f'), (0.8, 'd07a6a'), (1.0, 'e0d6bd')]
    t = np.zeros((h, w, 3))
    for y in range(h):
        v = y / (h - 1)
        for i in range(len(stops) - 1):
            if stops[i][0] <= v <= stops[i + 1][0]:
                f = (v - stops[i][0]) / (stops[i + 1][0] - stops[i][0])
                base = hexc(stops[i][1]) * (1 - f) + hexc(stops[i + 1][1]) * f
        for x in range(w):
            d = abs((x + 0.5) / w - 0.5) * 2
            c = base * (0.82 + 0.18 * (1 - d))
            if (x % 4 == 1) and v < 0.85:
                c = c * 0.78                                     # veins
            t[h - 1 - y, x] = c
    return Image.fromarray(np.dstack([t, np.full((h, w), 255.0)]).astype(np.uint8), 'RGBA')


# ===================================================================== parts
def tube(B, mat, pts, r0, r1, jw, sides=7, n=None):
    at = V.curve(pts)
    n = n or max(8, int(sum(np.linalg.norm(np.diff(np.array(pts), axis=0), axis=1)) * 10))
    V.build_tube(B, mat, at, lambda s: r0 + (r1 - r0) * s, [0.0], [list(jw)[0]], None, n_len=n, sides=sides)
    return at


def glow_pod(B, m_glow, m_husk, c, r, jw):
    sphere(B, m_glow, c, r, jw, lambda p: (0.6, 0.5), segs=8, rings=6, squash=(0.85, 1.15, 0.85))
    for k in range(4):                                        # a husk of four sepals cupping it from above
        a = k * math.tau / 4 + 0.4
        out = np.array([math.cos(a), -0.4, math.sin(a)])
        cone(B, m_husk, np.asarray(c) + np.array([0, r * 0.6, 0]), out + np.array([0, 1.4, 0]) * -0.2,
             r * 0.55, r * 1.3, jw, sides=4, twist=a, u_side=0.375, u_tip=0.875)


# ===================================================================== the directions
def shared(B, J, ctx, mats, seed=0):
    jr = {J['Root']: 1.0}
    rng = np.random.default_rng(seed)
    # broad leaves round the base, between the root legs
    for k, az in enumerate((10, 105, 180, 250, 320)):
        a = math.radians(az + rng.uniform(-12, 12))
        out = np.array([math.sin(a), 0.0, math.cos(a)])
        leaf(B, mats['leaf'], out * 0.35 + np.array([0, 0.3, 0]), out + np.array([0, 0.25, 0]),
             rng.uniform(1.0, 1.3), rng.uniform(0.28, 0.36), jr, lift=0.45, droop=0.75, twist=rng.uniform(-0.3, 0.3))
    moss(B, mats['moss'], (0, 0, 0), V.MOUND[0], V.MOUND[2], V.MOUND[1], jr, seed=seed + 3)
    # a few leaves up the stalk
    at = ctx['stalk_at']
    for k, s in enumerate((0.3, 0.52, 0.7)):
        p = at(s)
        a = k * 2.3 + 0.6
        out = np.array([math.sin(a), 0.35, math.cos(a)])
        j = J['S%d' % min(4, int(s / 0.21))]
        leaf(B, mats['leaf'], p, out, 0.55, 0.16, {j: 1.0}, lift=0.5, droop=0.9)


def concept_a(B, J, ctx, mats):
    """Thorn hydra: two long barbed whip vines from the mound, one coiled on the floor, one raised to strike."""
    shared(B, J, ctx, mats, 1)
    jr = {J['Root']: 1.0}
    rng = np.random.default_rng(21)
    vines = [
        # raised: rears up beside the trap and arcs out over the floor in front (a strike coming)
        [(0.55, 0.25, 0.1), (1.0, 0.9, 0.2), (1.3, 2.4, 0.4), (1.1, 3.3, 1.2), (0.6, 3.2, 2.4), (0.2, 2.2, 3.4),
         (0.0, 1.1, 4.0)],
        # coiled on the floor to the other side
        [(-0.55, 0.22, 0.2), (-1.3, 0.12, 0.7), (-2.2, 0.1, 0.4), (-2.6, 0.1, -0.6), (-1.9, 0.1, -1.4),
         (-1.1, 0.12, -0.9), (-1.5, 0.15, -0.1), (-2.2, 0.35, 0.3)],
    ]
    for vi, pts in enumerate(vines):
        at = tube(B, mats['vine'], pts, 0.11, 0.045, jr, sides=8)
        L = sum(np.linalg.norm(np.diff(np.array(pts), axis=0), axis=1))
        n = int(L / 0.28)
        for k in range(n):                                    # hooked thorns, pointing back toward the root
            s = (k + 0.5) / n
            p = at(s)
            t = at(min(1, s + 0.01)) - at(max(0, s - 0.01))
            t /= np.linalg.norm(t)
            a = k * 2.1 + vi
            side = np.cross(t, [0, 1.0, 0])
            side /= max(np.linalg.norm(side), 1e-6)
            up = np.cross(side, t)
            out = math.cos(a) * side + math.sin(a) * up
            r = 0.11 + (0.045 - 0.11) * s
            cone(B, mats['thorn'], p + out * r * 0.8, out - t * 0.6, 0.035, 0.13 + 0.05 * (1 - s), jr, sides=4,
                 twist=k, u_side=0.375, u_tip=0.875)
            if k % 4 == 2:                                    # leaf tufts
                leaf(B, mats['leaf'], p + out * r, out + t * 0.8, 0.38, 0.12, jr, lift=0.4, droop=0.8)
        # a snapping head at the tip: the whips are lesser traps
        tip = at(1.0)
        tdir = at(1.0) - at(0.96)
        mini_trap(B, ctx, tip - tdir / np.linalg.norm(tdir) * 0.05, tdir, 0.42, jr, open_deg=24 if vi == 0 else 8)


def concept_b(B, J, ctx, mats):
    """Strangler bloom: a ruff of petals behind the trap, a creeper spiralling up the stalk, glowing lanterns."""
    shared(B, J, ctx, mats, 2)
    pitch = ctx['pitch']
    jh = {J['Head']: 1.0}
    hinge = V.H + pitch @ np.array([0, 0.0, -0.05])
    fwd = pitch @ np.array([0, 0, 1.0])
    for k in range(6):                                        # a bloom: big petals cupping the trap from behind
        a = (k + 0.25) / 6 * math.tau
        radial = pitch @ np.array([math.cos(a), math.sin(a), 0.0])
        out = radial * 0.75 + fwd * 0.25
        leaf(B, mats['petal'], hinge + radial * 0.3 - fwd * 0.15, out, 1.25, 0.42, jh,
             lift=0.0, droop=-0.9, curl=0.45, up=fwd * -1.0, frill=0.2)
    # a creeper spiralling up the stalk, bound joint by joint
    at = ctx['stalk_at']
    pts = []
    for i in range(48):
        s = 0.04 + 0.9 * i / 47
        p = at(s)
        r = V.STALK_R[0] + (V.STALK_R[1] - V.STALK_R[0]) * s ** 0.8 + 0.03
        a = s * 4.5 * math.tau
        pts.append(p + r * np.array([math.cos(a), 0.0, math.sin(a)]))
    for i in range(len(pts) - 1):
        s = 0.04 + 0.9 * i / 47
        j = {J['S%d' % min(4, int(s / 0.21))]: 1.0}
        V.build_tube(B, mats['vine'], V.curve([pts[i], pts[i + 1]]), lambda _s: 0.035, [0.0], [list(j)[0]], None,
                     n_len=1, sides=5)
        if i % 6 == 3:
            o = pts[i] - at(s)
            leaf(B, mats['leaf'], pts[i], o + np.array([0, 0.4, 0]), 0.3, 0.1, j, lift=0.4, droop=0.8)
    # lanterns hanging under the head on threads
    for k, (x, z, drop) in enumerate(((-0.45, 0.25, 0.7), (0.15, 0.45, 0.95), (0.55, 0.1, 0.6))):
        top = V.H + pitch @ np.array([x, -0.25, z])
        c = top - np.array([0, drop, 0])
        tube(B, mats['vine'], [top, (top + c) / 2 + np.array([0.04, 0, 0]), c + np.array([0, 0.14, 0])], 0.018, 0.014,
             jh, sides=4, n=6)
        glow_pod(B, mats['glow'], mats['husk'], c, 0.12, jh)


def concept_c(B, J, ctx, mats):
    """Root warden: a web of roots across the floor round it, arching out of the soil, with glowing caps."""
    shared(B, J, ctx, mats, 3)
    jr = {J['Root']: 1.0}
    rng = np.random.default_rng(31)
    for k in range(9):
        a0 = k / 9 * math.tau + rng.uniform(-0.2, 0.2)
        R = rng.uniform(3.6, 4.8)
        pts = [np.array([math.sin(a0) * 0.6, 0.12, math.cos(a0) * 0.6])]
        a = a0
        for i in range(1, 6):
            a += rng.uniform(-0.35, 0.35)
            r = 0.6 + (R - 0.6) * i / 5
            y = 0.04
            if i == 3 and k % 3 == 0:
                y = 0.55                                      # an arch out of the soil
            pts.append(np.array([math.sin(a) * r, y, math.cos(a) * r]))
        at = tube(B, mats['root'], pts, 0.12, 0.03, jr, sides=6)
        for b in range(2):                                    # side roots
            s = rng.uniform(0.3, 0.75)
            p = at(s)
            d = np.cross(at(s + 0.01) - at(s - 0.01), [0, 1.0, 0])
            d = d / np.linalg.norm(d) * (1 if b else -1)
            q = p + d * rng.uniform(0.6, 1.1) + (p / np.linalg.norm(p)) * 0.4
            q[1] = 0.03
            tube(B, mats['root'], [p, (p + q) / 2 + np.array([0, 0.05, 0]), q], 0.06, 0.02, jr, sides=5, n=8)
        for f in range(3):                                    # glowing fungus caps along it
            s = 0.3 + 0.25 * f + rng.uniform(-0.05, 0.05)
            p = at(s) + np.array([0, 0.06, 0])
            sphere(B, mats['glow'], p + np.array([0, 0.06, 0]), rng.uniform(0.08, 0.13), jr, lambda q: (0.6, 0.5),
                   segs=8, rings=4, squash=(1.0, 0.45, 1.0))
            V.build_tube(B, mats['husk'], V.curve([p - np.array([0, 0.05, 0]), p + np.array([0, 0.05, 0])]),
                         lambda _s: 0.025, [0.0], [J['Root']], None, n_len=2, sides=5)
    # it grows out of an old carcass: a spine across the mound, ribs arching over it, some broken
    spine = [np.array([x, 0.12 + 0.05 * math.sin(x * 2), -0.15 + 0.1 * x]) for x in np.linspace(-1.9, 1.9, 9)]
    tube(B, mats['bone'], spine, 0.09, 0.07, jr, sides=7)
    for k, x in enumerate(np.linspace(-1.4, 1.3, 6)):
        for side in (1, -1):
            if (k + (side > 0)) % 4 == 3:
                continue                                      # a missing rib
            h = 1.5 - 0.35 * abs(x)
            L = 1.0 if (k * 3 + side) % 5 else 0.55            # broken ones stop short
            pts = [np.array([x, 0.15, -0.15 + 0.1 * x]), np.array([x + 0.05, h * 0.75, side * 0.75]),
                   np.array([x + 0.1, h, side * 1.15]), np.array([x + 0.12, h * 0.55, side * 1.45]),
                   np.array([x + 0.14, 0.05, side * 1.5])]
            n = 2 + int(3 * L)
            tube(B, mats['bone'], pts[:n], 0.07, 0.04, jr, sides=6)
    # the skull, half sunk at one end
    sk = np.array([2.2, 0.25, 0.0])
    sphere(B, mats['bone'], sk, 0.42, jr, lambda q: (0.6, 0.5), segs=10, rings=7, squash=(1.3, 0.8, 0.9))
    for side in (1, -1):
        sphere(B, mats['husk'], sk + np.array([0.25, 0.12, side * 0.22]), 0.11, jr, lambda q: (0.1, 0.5), segs=6, rings=4)
        cone(B, mats['bone'], sk + np.array([-0.1, 0.25, side * 0.3]), np.array([-0.6, 0.9, side * 0.5]), 0.08, 0.6, jr,
             sides=5, u_side=0.375, u_tip=0.875)
    # mossy stones half-buried at the mound's edge
    for k in range(5):
        a = k * 1.3 + 0.3
        c = np.array([math.sin(a) * 1.0, 0.05, math.cos(a) * 0.95])
        sphere(B, mats['stone'], c, rng.uniform(0.18, 0.28), jr, lambda q: (rng.uniform(0.1, 0.9), 0.5), segs=6,
               rings=4, squash=(1.2, 0.7, 1.0))


def build(variant, out):
    mats = dict(
        leaf=Material('leaf', tex=leaf_texture(seed=1), double=True),
        petal=Material('petal', tex=petal_texture(), double=True),
        moss=Material('moss', tex=solid_texture(['3e4318', '515122', '616328', '80853e'])),
        vine=Material('whip_vine', tex=V.bark_texture(11)),
        root=Material('root', tex=V.bark_texture(13, light='6b5a3e', mid=('4e4230', '3c3326'), dark='2a231a')),
        thorn=Material('thorn', tex=solid_texture(['3a2c22', '5a4632', 'c8bb9d', 'e0d6bd'])),
        pod=Material('pod', tex=solid_texture(['3e4318', '515122', '616328', '80853e'])),
        husk=Material('husk', tex=solid_texture(['2e3620', '3e4318', '515122', '616328'])),
        bone=Material('bone', tex=solid_texture(['7d735f', '9f947f', 'c8bb9d', 'e0d6bd'])),
        stone=Material('stone', tex=solid_texture(['3a3a40', '4e4e56', '626268', '58683a'])),
        glow=Material('glow', tex=solid_texture(['6a9a2a', '8fc040', 'b8e060', 'd8f080']), emissive=(0.55, 0.55, 0.55),
                      emissive_tex=True),
    )
    fn = {'a': concept_a, 'b': concept_b, 'c': concept_c}[variant]
    root, anims, tris = V.vine_lasher(lambda B, J, ctx: fn(B, J, ctx, mats))
    path = os.path.join(out, 'vine_lasher_%s.glb' % variant)
    write_glb(path, root, [a for a in anims if a.name in ('idle', 'whip_r')], indexed=True)
    print(path, os.path.getsize(path) // 1024, 'KB')


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    for v in (sys.argv[2:] or ['a', 'b', 'c']):
        build(v, out)
