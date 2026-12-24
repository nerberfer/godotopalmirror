"""The workbench that moves a status from an old item to a better one: an oak bench with a vise for the old item, a
brass-ringed plate for the new one, a vein of opal between them, and a tool wall behind (Drayton, Dec 23 2026, picked over
an anvil under a pot of melted opal and a stone table with two opal bowls).

Run: python3 workbench_rig.py   -> assets/models/props/workbench.glb
Metres, +Y up, front +Z, origin on the floor. Empty nodes "Old" and "New" mark where the two items lie.
"""
import math
import os

import numpy as np

import chest_rig as C
import mirror_rig as R
from chest_rig import Tone, block, crystals, disc, flat, hexa, metal, spike, stud, wood
from glb_kit import M, Mesh, Node, Ry, Rz, T, write_glb

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'assets', 'models', 'props', 'workbench.glb')
OUTLINE = 0.012
OAK = Tone('wb_oak', wood(('#24180f', '#46311f', '#5b432c', '#745a3e'), 3))
PLANK = Tone('wb_plank', wood(('#2e2015', '#5a4029', '#6f5237', '#8c6d4b'), 6))
IRON = Tone('wb_iron', metal(('#222027', '#403d46', '#5c5864', '#85808e'), 11), hi=1.25, lo=0.6)
BRASS = Tone('wb_brass', metal(('#33270f', '#79622f', '#9b8148', '#c4a868'), 13, wear=0.3), hi=1.25, lo=0.6)
OPAL = Tone('wb_opal', C.opal(5), glow=0.75, hi=1.15, lo=0.8)
WAX = flat('wb_wax', '#d8c79c', 0.25)
FLAME = flat('wb_flame', '#ffc25a', 1.6)


def rod(mesh, tone, a, b, r, sides=6):
    mesh.tube(tone.mid, [np.asarray(a, float), np.asarray(b, float)], [r, r], sides)


def candle(mesh, x, y, z, h):
    disc(mesh, BRASS, (x, y, z), (0, 1, 0), 0.0, 0.055, 0.014, 9)
    mesh.lathe(WAX, [(0.026, y + 0.01), (0.024, y + h)], 7, T(x, 0, z))
    spike(mesh, [FLAME], (x, y + h + 0.004, z), (x, y + h + 0.095, z), 0.022, 5, waist=0.35)


def hammer(mesh, m, L=0.30):
    block(mesh, OAK, (-0.013, 0.013), (0, L), (-0.011, 0.011), 0.005, m=m)
    block(mesh, IRON, (-0.075, 0.05), (L - 0.02, L + 0.042), (-0.028, 0.028), 0.009, m=m)
    block(mesh, IRON, (0.05, 0.092), (L, L + 0.022), (-0.024, 0.024), 0.008, m=m)


def finish(name, body, bits, old, new):
    root = Node(name)
    root.add(Node('Body', body), Node('Bits', bits), Node('Old', t=old), Node('New', t=new))
    return root


def bench():
    rng = np.random.default_rng(2)
    b, s = Mesh('Body', outline=OUTLINE), Mesh('Bits', outline=OUTLINE)
    W, D, H = 0.92, 0.40, 0.94
    for sx in (1, -1):
        for sz in (1, -1):
            lean = lambda p, sx=sx, sz=sz: p + np.array((sx * 0.06 * (1 - p[1] / H), 0, sz * 0.03 * (1 - p[1] / H)))
            block(b, OAK, sorted((sx * (W - 0.24), sx * (W - 0.09))), (0, H - 0.1), sorted((sz * (D - 0.17), sz * (D - 0.04))), 0.014, lean)
            block(b, IRON, sorted((sx * (W - 0.255), sx * (W - 0.075))), (0.0, 0.08), sorted((sz * (D - 0.185), sz * (D - 0.025))), 0.01, lean)
        block(b, OAK, sorted((sx * (W - 0.20), sx * (W - 0.12))), (0.2, 0.29), (-D + 0.1, D - 0.1), 0.01)
    block(b, OAK, (-W + 0.1, W - 0.1), (H - 0.19, H - 0.09), (D - 0.15, D - 0.08), 0.012)
    for i in range(3):                                          # the shelf, and what lies on it
        z = -0.27 + 0.18 * i
        block(b, PLANK, (-W + 0.14, W - 0.14), (0.29, 0.325), (z, z + 0.172), 0.008)
    for i, (x, z, a) in enumerate(((-0.42, 0.02, 8), (-0.25, 0.03, -5), (-0.34, 0.02, 4))):     # ingots
        block(s, BRASS if i == 2 else IRON, (-0.07, 0.07), (0, 0.055), (-0.13, 0.13), 0.014, m=M(T(x, 0.325 + (0.056 if i == 2 else 0), z), Ry(a)))
    block(s, OAK, (0.12, 0.52), (0.325, 0.53), (-0.15, 0.15), 0.012)                            # a crate of rough opal
    block(s, IRON, (0.11, 0.53), (0.40, 0.435), (-0.16, 0.16), 0.008)
    crystals(s, R.FIRE, (0.32, 0.52, 0.02), (0, 1, 0.15), 8, 0.17, 4)
    zs = np.linspace(-D, D, 5)
    for i in range(4):                                          # the top: worn planks
        e = rng.uniform(-0.025, 0.025, 2)
        block(b, PLANK, (-W - 0.02 + e[0], W + 0.02 + e[1]), (H - 0.09, H + rng.uniform(-0.004, 0.004)), (zs[i] + 0.002, zs[i + 1] - 0.002), 0.012)
    for sx in (1, -1):
        x = sorted((sx * (W - 0.13), sx * (W - 0.06)))
        block(b, IRON, x, (H - 0.1, H + 0.014), (-D - 0.014, D + 0.014), 0.008)
        for z in (-0.3, -0.1, 0.1, 0.3):
            stud(s, IRON, (np.mean(x), H + 0.014, z), (0, 1, 0))
        for y in (H - 0.045,):
            stud(s, IRON, (np.mean(x), y, D + 0.014), (0, 0, 1))
    # the tool wall
    for sx in (1, -1):
        block(b, OAK, sorted((sx * (W - 0.18), sx * (W - 0.08))), (H, H + 0.92), (-D, -D + 0.09), 0.012)
        spike(b, [IRON.hi, IRON.mid, IRON.lo], (sx * (W - 0.13), H + 0.91, -D + 0.045), (sx * (W - 0.13), H + 1.0, -D + 0.045), 0.045, 4, math.pi / 4, 0.25)
    for i, y in enumerate((0.20, 0.42, 0.64)):
        block(b, PLANK, (-W + 0.09, W - 0.09), (H + y, H + y + 0.19), (-D + 0.02, -D + 0.055), 0.009)
    z = -D + 0.075
    block(b, OAK, (-W + 0.05, W - 0.05), (H + 0.84, H + 0.90), (-D - 0.01, -D + 0.15), 0.01)
    hammer(s, M(T(-0.56, H + 0.70, z + 0.02), Rz(180)), 0.34)
    for sx in (1, -1):                                          # tongs
        s.tube(IRON.mid, [(-0.27 + sx * 0.05, H + 0.30, z), (-0.27 + sx * 0.012, H + 0.58, z), (-0.27 - sx * 0.035, H + 0.66, z), (-0.27 - sx * 0.005, H + 0.74, z)], [0.011, 0.013, 0.012, 0.008], 5)
    disc(s, IRON, (-0.27, H + 0.59, z + 0.006), (0, 0, 1), 0, 0.022, 0.016, 7)
    for i, (x, L) in enumerate(((0.26, 0.30), (0.35, 0.25), (0.44, 0.33), (0.53, 0.22))):      # files and chisels
        block(s, BRASS if i % 2 else OAK, (x - 0.017, x + 0.017), (H + 0.62, H + 0.75), (z - 0.012, z + 0.022), 0.006)
        block(s, IRON, (x - 0.012, x + 0.012), (H + 0.62 - L, H + 0.62), (z - 0.003, z + 0.011), 0.004)
    # a round mirror to work by
    disc(b, BRASS, (0.0, H + 0.52, z - 0.01), (0, 0, 1), 0.13, 0.175, 0.03, 16)
    disc(s, OPAL, (0.0, H + 0.52, z - 0.012), (0, 0, 1), 0.0, 0.135, 0.012, 16)
    # the vein: from the vise to the plate
    P = [(-0.40, 0.05), (-0.22, 0.12), (-0.05, 0.02), (0.14, 0.09), (0.30, 0.05)]
    for (x0, z0), (x1, z1) in zip(P, P[1:]):
        for tone, w, y in ((BRASS, 0.032, 0.012), (OPAL, 0.018, 0.02)):
            c = {(i, j, k): ((x0, x1)[i], H - 0.01 + j * (y + 0.01), (z0, z1)[i] + (k * 2 - 1) * w) for i in (0, 1) for j in (0, 1) for k in (0, 1)}
            hexa(s, tone, c, 0.003)
    # vise (the old item)
    vx = -0.48
    block(b, IRON, (vx - 0.13, vx + 0.13), (H, H + 0.045), (-0.14, 0.22), 0.012)
    for zz in ((-0.12, -0.05), (0.13, 0.20)):
        block(b, IRON, (vx - 0.10, vx + 0.10), (H + 0.04, H + 0.17), zz, 0.012)
        block(b, BRASS, (vx - 0.105, vx + 0.105), (H + 0.13, H + 0.18), zz, 0.008)
    rod(b, IRON, (vx, H + 0.085, 0.2), (vx, H + 0.085, 0.45), 0.02, 7)
    rod(b, BRASS, (vx - 0.1, H + 0.085, 0.43), (vx + 0.1, H + 0.085, 0.43), 0.011)
    # plate (the new one)
    disc(b, BRASS, (0.48, H, 0.05), (0, 1, 0), 0.15, 0.21, 0.035, 18)
    disc(s, OPAL, (0.48, H, 0.05), (0, 1, 0), 0.0, 0.16, 0.018, 18)
    for a in range(4):
        t = math.radians(45 + 90 * a)
        stud(s, BRASS, (0.48 + 0.18 * math.cos(t), H + 0.035, 0.05 + 0.18 * math.sin(t)), (0, 1, 0), 0.02, 0.018)
    candle(s, -0.74, H + 0.014, -0.24, 0.17)
    candle(s, -0.66, H, -0.29, 0.10)
    candle(s, 0.76, H + 0.014, -0.25, 0.13)
    return finish('Bench', b, s, (vx, H + 0.20, 0.04), (0.48, H + 0.05, 0.05))


if __name__ == '__main__':
    write_glb(OUT, bench(), indexed=True)
    print(OUT, os.path.getsize(OUT) // 1024, 'KB')
