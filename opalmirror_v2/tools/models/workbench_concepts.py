"""Three designs for the workbench that moves a status from an old item to a better one (Drayton, Dec 23 2026: "give me
some workbench mockups first though so i can okay the design").

Run: python3 workbench_concepts.py OUT_DIR   -> workbench_bench.glb, workbench_crucible.glb, workbench_arch.glb

bench: an oak bench with a vise, a brass-ringed plate and a vein of opal between them. crucible: an anvil under a
hanging pot of melted opal. arch: a stone table with two opal bowls joined by an arch of set stones.
Metres, +Y up, front +Z, origin on the floor. Empty nodes "Old" and "New" mark where the two items lie.
"""
import math
import os
import sys

import numpy as np

import chest_rig as C
import mirror_rig as R
from chest_rig import Tone, block, crystals, disc, face, flat, hexa, metal, spike, stud, torus, wood
from glb_kit import M, Mesh, Node, Rx, Ry, Rz, T, write_glb

OUTLINE = 0.012
OAK = Tone('wb_oak', wood(('#24180f', '#46311f', '#5b432c', '#745a3e'), 3))
PLANK = Tone('wb_plank', wood(('#2e2015', '#5a4029', '#6f5237', '#8c6d4b'), 6))
IRON = Tone('wb_iron', metal(('#222027', '#403d46', '#5c5864', '#85808e'), 11), hi=1.25, lo=0.6)
BRASS = Tone('wb_brass', metal(('#33270f', '#79622f', '#9b8148', '#c4a868'), 13, wear=0.3), hi=1.25, lo=0.6)
OPAL = Tone('wb_opal', C.opal(5), glow=0.75, hi=1.15, lo=0.8)
LEATHER = Tone('wb_leather', metal(('#2a1712', '#54302a', '#6a4036', '#85574a'), 5))
WAX = flat('wb_wax', '#d8c79c', 0.25)
FLAME = flat('wb_flame', '#ffc25a', 1.6)
DARK = flat('wb_dark', '#120e14')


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


# ------------------------------------------------------------------ 1. the bench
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


# ------------------------------------------------------------------ 2. the crucible
def crucible():
    b, s = Mesh('Body', outline=OUTLINE), Mesh('Bits', outline=OUTLINE)
    R.drum(b, R.STONE, 0, 0.13, 1.02, 0.66)
    R.drum(b, R.DARK, 0.13, 0.24, 0.86, 0.52)
    ax = 0.16
    # a block of stone under the anvil, bound in iron
    block(b, R.STONE, (ax - 0.33, ax + 0.33), (0.24, 0.56), (-0.24, 0.24), 0.03)
    block(b, IRON, (ax - 0.345, ax + 0.345), (0.33, 0.39), (-0.255, 0.255), 0.009)
    for x in (-0.25, 0, 0.25):
        stud(s, IRON, (ax + x, 0.36, 0.255), (0, 0, 1), 0.02)
    # the anvil
    def taper(y0, y1, a, c):
        k = {(i, j, q): (ax + (i * 2 - 1) * (a, c)[j][0], (y0, y1)[j], (q * 2 - 1) * (a, c)[j][1]) for i in (0, 1) for j in (0, 1) for q in (0, 1)}
        hexa(b, IRON, k, 0.012)
    taper(0.56, 0.64, (0.29, 0.20), (0.27, 0.18))
    taper(0.63, 0.75, (0.22, 0.14), (0.14, 0.09))
    taper(0.74, 0.84, (0.14, 0.09), (0.28, 0.14))
    taper(0.83, 0.97, (0.32, 0.15), (0.34, 0.16))
    b.tube(IRON.mid, [(ax + 0.30, 0.90, 0), (ax + 0.46, 0.905, 0), (ax + 0.58, 0.925, 0), (ax + 0.70, 0.96, 0)], [0.10, 0.085, 0.055, 0.012], 8)
    # opal in a crack down its front, and a dish let into its face
    crack = [(0.10, 0.975), (0.05, 0.90), (0.09, 0.84), (0.02, 0.76), (0.05, 0.69), (-0.02, 0.60), (0.01, 0.55)]
    zf = [0.162, 0.158, 0.146, 0.10, 0.128, 0.19, 0.21]
    s.tube(OPAL.mid, [(ax + x, y, z) for (x, y), z in zip(crack, zf)], [0.016, 0.022, 0.018, 0.022, 0.018, 0.02, 0.006], 5)
    disc(b, BRASS, (ax, 0.97, 0), (0, 1, 0), 0.11, 0.145, 0.02, 14)
    disc(s, OPAL, (ax, 0.97, 0), (0, 1, 0), 0.0, 0.115, 0.012, 14)
    # the gallows
    px = -0.62
    for i, (y0, y1, w) in enumerate(((0.24, 0.62, 0.15), (0.62, 1.02, 0.13), (1.02, 1.46, 0.12), (1.46, 1.92, 0.11), (1.92, 2.04, 0.14))):
        block(b, R.STONE if i != 4 else R.DARK, (px - w, px + w), (y0, y1), (-0.18 - w, -0.18 + w), 0.022)
    b.tube(IRON.mid, [(px, 1.98, -0.16), (px + 0.3, 2.16, -0.10), (px + 0.58, 2.17, -0.04), (ax, 2.08, 0)], [0.045, 0.04, 0.035, 0.028], 6)
    b.tube(IRON.mid, [(px + 0.1, 1.68, -0.16), (px + 0.28, 1.80, -0.12), (px + 0.42, 2.13, -0.06)], [0.028, 0.025, 0.02], 5)
    for i in range(5):                                          # chain
        torus(s, IRON, (ax, 2.04 - 0.055 * i, 0), (1, 0, 0) if i % 2 else (0, 0, 1), 0.033, 0.009, 8, 4)
    # the pot, its bail and spout
    c = T(ax, 0.18, 0)
    b.lathe(IRON.mid, [(0.05, 1.18), (0.13, 1.20), (0.19, 1.28), (0.20, 1.37), (0.175, 1.44)], 12, c, cap_top=False)
    disc(b, BRASS, (ax, 1.62, 0), (0, 1, 0), 0.155, 0.205, 0.03, 14)
    disc(s, OPAL, (ax, 1.618, 0), (0, 1, 0), 0.0, 0.165, 0.014, 14)
    disc(b, BRASS, (ax, 1.49, 0), (0, 1, 0), 0.185, 0.208, 0.03, 14)
    torus(b, IRON, (ax, 1.62, 0), (0, 0, 1), 0.185, 0.012, 12, 5, 0, 180)
    s.tube(OPAL.mid, [(ax, 1.38, 0), (ax + 0.004, 1.25, 0), (ax - 0.002, 1.02, 0), (ax, 0.98, 0)], [0.03, 0.013, 0.014, 0.034], 6)
    # hammer leaning, a bucket, crystals
    hammer(b, M(T(0.62, 0.13, 0.40), Ry(-20), Rx(-22), Rz(-8)), 0.52)
    crystals(s, R.FIRE, (-0.72, 0.22, 0.22), (-0.4, 1, 0.6), 6, 0.27, 3)
    crystals(s, R.FIRE, (0.84, 0.15, -0.22), (0.7, 1, -0.2), 5, 0.24, 5)
    return finish('Crucible', b, s, (ax - 0.05, 1.64, 0.02), (ax, 1.0, 0.02))


# ------------------------------------------------------------------ 3. the arch
def arch():
    b, s = Mesh('Body', outline=OUTLINE), Mesh('Bits', outline=OUTLINE)
    rng = np.random.default_rng(4)
    H, X = 0.92, 0.56
    R.drum(b, R.STONE, 0, 0.12, 1.08, 0.56)
    for sx in (1, -1):                                          # two piers of laid blocks
        ys = [0.12, 0.36, 0.60, 0.78]
        for i in range(3):
            w, d = 0.23 + (0.03 if i == 0 else 0) + rng.uniform(-.008, .008), 0.25 + rng.uniform(-.01, .01)
            block(b, R.STONE if i % 2 == 0 else R.DARK, (sx * X - w, sx * X + w), (ys[i], ys[i + 1]), (-d, d), 0.02)
        for q in (1, -1):
            R.gem(s, (sx * X, 0.48), 0.262, 0.05, 0.08)
    block(b, R.DARK, (-X + 0.2, X - 0.2), (0.12, 0.62), (-0.20, -0.04), 0.02)
    # the slab in three stones
    for x0, x1 in ((-0.90, -0.26), (-0.255, 0.255), (0.26, 0.90)):
        block(b, R.STONE, (x0, x1), (0.78, H + rng.uniform(-.003, .003)), (-0.36, 0.36), 0.024)
    for sx in (1, -1):                                          # the bowls
        at = (sx * X, H, 0.06)
        disc(b, R.DARK, at, (0, 1, 0), 0.19, 0.27, 0.055, 16)
        disc(b, BRASS, (sx * X, H + 0.05, 0.06), (0, 1, 0), 0.185, 0.21, 0.014, 16)
        disc(s, OPAL, at, (0, 1, 0), 0.0, 0.2, 0.022, 16)
    # a channel between them
    block(b, BRASS, (-0.34, 0.34), (H - 0.01, H + 0.012), (0.02, 0.10), 0.004)
    block(s, OPAL, (-0.36, 0.36), (H - 0.01, H + 0.019), (0.035, 0.085), 0.004)
    # the arch, from bowl to bowl, a set stone in each block
    n, zc = 11, -0.24
    cen = np.array((0.0, H + 0.04))
    for i in range(n):
        a0, a1 = (math.pi * (i + e) / n for e in (0.02, 0.98))
        key = i == n // 2
        ro = 0.80 + rng.uniform(-.012, .012) + (0.07 if key else 0)
        z = 0.095 + rng.uniform(-.008, .008) + (0.02 if key else 0)
        p = lambda a, r: cen + np.array((math.cos(a), math.sin(a) * 1.12)) * r
        hexa(b, R.STONE if not key else R.DARK, {(q, j, k): (*p(a, r), zc + w) for q, a in enumerate((a0, a1)) for j, r in enumerate((0.58, ro))
                                                 for k, w in enumerate((-z, z))}, 0.02)
        g = p((a0 + a1) / 2, 0.70)
        w, h = (0.055, 0.085) if key else (0.032, 0.046)
        q4 = [np.array(v) for v in ((g[0], g[1] + h, zc + z - .004), (g[0] + w, g[1], zc + z - .004), (g[0], g[1] - h, zc + z - .004), (g[0] - w, g[1], zc + z - .004))]
        for k in range(4):
            face(s, R.FIRE[(0, 1, 4, 3)[k]], [q4[k], q4[(k + 1) % 4], np.array((*g, zc + z + w * .7))], np.array((*g, zc)))
    candle(s, -0.18, H, 0.24, 0.12)
    candle(s, 0.20, H, 0.25, 0.08)
    hammer(s, M(T(0.13, H + 0.028, -0.02), Ry(12), Rz(90), Ry(90)), 0.24)
    for at, out, k, size, seed in (((.86, .12, .3), (.6, 1, .5), 6, .28, 3), ((-.88, .12, -.1), (-.7, 1, .2), 5, .24, 5)):
        crystals(s, R.FIRE, at, out, k, size, seed)
    return finish('Arch', b, s, (-X, H + 0.05, 0.06), (X, H + 0.05, 0.06))


if __name__ == '__main__':
    for name, fn in (('bench', bench), ('crucible', crucible), ('arch', arch)):
        path = os.path.join(sys.argv[1], 'workbench_%s.glb' % name)
        write_glb(path, fn(), indexed=True)
        print(name, os.path.getsize(path) // 1024, 'KB')
