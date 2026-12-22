"""Three directions for the merchant (Dec 22 2026), for Drayton to pick from: a the Pack Peddler, b the Stall Keeper, c the
Mirror Trader. `python3 merchant_concepts.py OUT_DIR [a b c]` writes merchant_<a|b|c>.glb there (not the game's assets)."""
import os
import sys
from concurrent.futures import ProcessPoolExecutor

from merchant_kit import *
from glb_kit import Node, write_glb
from chest_rig import mirror, opal
import glb_kit

DOMAIN_ALL = ((-1.6, -0.1, -1.2), (1.6, 2.8, 1.2))
sculpt_kit.DOMAIN = DOMAIN_ALL


def cut_floor(s):
    y = s.lo[1] + s.vox * np.arange(s.n[1])
    s.acc = np.minimum(s.acc, (y - 0.004)[None, :, None].astype(np.float32))


def hem(s, y0, h, seed, c=(0, 0)):
    """A ragged hem: the cloth ends at an uneven height."""
    ax = [s.lo[i] + s.vox * np.arange(s.n[i]) for i in range(3)]
    j = np.nonzero(ax[1] < y0 + 2 * h)[0]
    X, Z = np.meshgrid(ax[0], ax[2], indexing='ij')
    th = np.arctan2(X - c[0], Z - c[1])
    r = np.random.default_rng(seed).uniform(0, 6, 3)
    e = y0 + h * (0.5 * np.sin(7 * th + r[0]) + 0.35 * np.sin(17 * th + r[1]) + 0.25 * np.sin(31 * th + r[2]))
    for q in j:
        s.acc[:, q, :] = np.minimum(s.acc[:, q, :], (ax[1][q] - e).astype(np.float32))


# ============================================================================================ a: the Pack Peddler
def peddler():
    g = Goods()
    s = Sculpt(0.0125, (-0.95, -0.05, -0.75), (0.95, 2.05, 0.95), ('Robe', 'Hood'))
    # bent under the load: hips back, chest and head thrust forward
    s.limb('Robe', [(0, 0.1, 0.02, 0.4), (0, 0.55, 0.0, 0.33), (0, 0.95, 0.03, 0.29), (0, 1.22, 0.13, 0.27)], 0.1)
    s.blob('Robe', (0, 0.12, 0.02), (0.5, 0.3, 0.46), k=0.12)
    s.blob('Robe', (0, 1.28, 0.1), (0.4, 0.2, 0.26), rotx(18), 0.1)
    pleat(s, (0, 0.02), -0.05, 1.15, 13, 0.085, 3)
    s.blob('Robe', (0, 1.36, 0.17), (0.36, 0.13, 0.3), rotx(24), 0.03)                        # the hood's mantle over the shoulders
    cave, R, at = hood(s, (0, 1.5, 0.36), 14, 0, 1.08, 0.2)
    caves = [sleeve(s, 'Robe', (0.33, 1.24, 0.14), (0.56, 0.98, 0.18), (0.62, 1.06, 0.5), 0.125, 0.115, 0.2, 1),
             sleeve(s, 'Robe', (-0.33, 1.24, 0.14), (-0.5, 0.9, 0.2), (-0.32, 0.92, 0.56), 0.125, 0.11, 0.2, 2)]
    hem(s, 0.05, 0.035, 5)
    blobcut(s, *cave, k=0.02)
    for c in caves:
        blobcut(s, *c, k=0.015)
    cut_floor(s)
    inside = [in_cave(c) for c in [cave] + caves]

    def zones(p, n):
        trim = (p[:, 1] < 0.17 + 0.012 * np.sin(p[:, 0] * 30)) & (p[:, 1] > 0.115)
        patch = (np.abs(p[:, 0] - 0.2) < 0.075) & (np.abs(p[:, 1] - 0.5) < 0.085) & (p[:, 2] > 0.1)
        dark = np.any([f(p) for f in inside], 0)
        return [('gold', trim), ('patch', patch), ('mud', muddy(p)), ('black', dark)]
    robe = finish(s, 'Robe', 17000, 74, OUTLINE, ramps=dict(skin=PURPLE, gold=GOLDC, patch=RED, black=BLACK, mud=MUD), low=True, lift=1.2, zones=zones)[0]
    root = Node('Merchant'); body = root.add(Node('Body'))
    body.add(Node('Robe', robe), Node('Eyes', eyes('Eyes', lambda x, y, z: at(x, y - 0.005, 0.08), 0.052, 0.02, slant=-12)))
    body.add(Node('HandL', hand('HandL', (0.625, 1.03, 0.6), (0.03, 0.12, 1), (0, 1, 0.1), 1, (62, 66, 70, 76), 1.25, 0.6, 0.9)))
    body.add(Node('HandR', hand('HandR', (-0.3, 0.9, 0.63), (0.25, 0.1, 1), (0.1, -1, 0.15), -1, (16, 10, 14, 26), 1.25, 1.5, -0.2)))
    m = Mesh('Goods', OUTLINE)
    g.coins(m, (-0.255, 0.915, 0.77), 5, 0.035, 4)
    # the staff and its lantern
    sx, sz = 0.64, 0.71
    m.tube(g.wood.mid, [(sx + 0.03, 0.0, sz + 0.03), (sx, 0.6, sz), (sx + 0.015, 1.1, sz), (sx - 0.01, 1.6, sz + 0.01), (sx + 0.02, 1.95, sz),
                        (sx + 0.1, 2.12, sz + 0.02), (sx + 0.22, 2.13, sz + 0.04), (sx + 0.29, 2.05, sz + 0.05)],
           [0.026, 0.025, 0.023, 0.026, 0.024, 0.022, 0.018, 0.012], 7)
    torus(m, g.brass, (sx + 0.22, 2.09, sz + 0.04), (0, 0, 1), 0.026, 0.006, 10, 5)
    lx, ly, lz = sx + 0.22, 2.075, sz + 0.04
    g.lantern(m, (lx, ly, lz), 1.25)
    # the pack: a chest of drawers on a carrying frame, wares lashed all over it
    X = T(0, 1.32, -0.42) @ Rx(-7)
    B = lambda t, x, y, z, b=0.01: block(m, t, x, y, z, b, m=X)
    w, h, d = 0.44, 0.52, 0.2
    B(g.wood, (-w, w), (-h, h), (-d, d), 0.012)
    for x in (-w, w):
        for z in (-d, d):
            B(g.pale, (x - 0.03, x + 0.03), (-h - 0.14, h + 0.12), (z - 0.03, z + 0.03))
    for y in (-h, 0.0, h):
        B(g.pale, (-w - 0.05, w + 0.05), (y - 0.026, y + 0.026), (d - 0.005, d + 0.04))
        B(g.pale, (-w - 0.05, w + 0.05), (y - 0.026, y + 0.026), (-d - 0.04, -d + 0.005))
        for sx_ in (-1, 1):
            B(g.pale, (sx_ * (w + 0.018) - 0.02, sx_ * (w + 0.018) + 0.02), (y - 0.026, y + 0.026), (-d, d))
    for sd in (-1, 1):                                                                      # small drawers down each side, seen past the shoulders
        for r in range(4):
            y0 = -h + 0.05 + r * 0.245
            y0 += 0.02 if r > 1 else 0
            B(g.pale, (sd * (w + 0.012) - 0.012, sd * (w + 0.012) + 0.012), (y0, y0 + 0.19), (-d + 0.045, d - 0.045), 0.006)
            stud(m, g.brass, xf(X, [(sd * (w + 0.026), y0 + 0.095, 0)])[0], (sd, 0, 0), 0.018, 0.02)
        for r in range(2):                                                                 # and in front, above the shoulders
            for c in range(2):
                x0 = sd * (0.06 + c * 0.17) if sd > 0 else sd * (0.06 + c * 0.17) - 0.14
                y0 = 0.05 + r * 0.22
                B(g.pale, (x0, x0 + 0.14), (y0, y0 + 0.18), (d - 0.004, d + 0.014), 0.006)
                stud(m, g.brass, xf(X, [(x0 + 0.07, y0 + 0.09, d + 0.014)])[0], (0, 0, 1), 0.015, 0.018)
    top = xf(X, [(0, h + 0.03, 0)])[0]
    g.bedroll(m, (0, top[1] + 0.15, top[2] + 0.04), 1.06, 0.135)
    g.scroll(m, (-0.36, top[1] + 0.31, top[2] + 0.02), (0.1, top[1] + 0.3, top[2] + 0.07), 0.03)
    g.scroll(m, (-0.2, top[1] + 0.3, top[2] - 0.05), (0.26, top[1] + 0.31, top[2] - 0.03), 0.026)
    # weapons standing in the pack behind the roll
    weapon(m, 'hatchet', T(-0.32, 2.3, -0.56) @ Rz(16) @ Ry(180) @ S(1.25)); weapon(m, 'sickle', T(0.02, 2.24, -0.6) @ Rz(-4) @ S(1.25))
    weapon(m, 'spear', T(0.34, 2.32, -0.56) @ Rz(-15) @ S(1.25)); 
    # hung down the sides
    for x, y, z, r, kind in ((0.6, 1.62, -0.36, 0.09, 0), (0.62, 1.3, -0.3, 0.07, 1), (-0.6, 1.66, -0.36, 0.085, 2), (-0.64, 1.3, -0.34, 0.1, 0)):
        g.rope_(m, [(x * 0.86, y + 0.28, z), (x * 0.98, y + 0.24, z), (x, y + r * 0.8, z)], 0.008)
        if kind == 0:
            g.pouch_(m, (x, y, z), r, seed=int(x * 10))
        else:
            g.potion(m, (x, y - 0.12, z), 'red' if kind == 1 else 'blue', 1.35)
    stock('props/pot_flask_a', T(-0.63, 0.78, -0.4) @ S(0.62), m, paint=g.clay)
    g.rope_(m, [(-0.5, 1.2, -0.4), (-0.61, 1.17, -0.4), (-0.63, 1.03, -0.4)], 0.008)
    # shoulder straps, belt and purses
    for sd in (-1, 1):
        pts = []
        for a, b, c in ((0.2, 1.62, -0.2), (0.24, 1.52, 0.02), (0.27, 1.46, 0.22), (0.27, 1.3, 0.36), (0.26, 1.12, 0.34), (0.3, 0.98, 0.2)):
            pts.append((sd * a, b, c))
        m.tube(g.leather, pts, [0.026] * 6, 5)
    ring = [(0.335 * math.sin(a), 0.9 + 0.02 * math.cos(a) - 0.03, 0.03 + 0.335 * math.cos(a)) for a in np.linspace(0, math.tau, 21)]
    m.tube(g.rope, ring, [0.02] * 21, 6)
    g.pouch_(m, (0.14, 0.74, 0.37), 0.085, seed=1); g.pouch_(m, (-0.1, 0.77, 0.38), 0.065, g.leather, 2)
    g.potion(m, (0.01, 0.72, 0.42), 'violet', 0.9)
    body.add(Node('Goods', m))
    return root


# ============================================================================================ b: the Stall Keeper
def keeper():
    g = Goods()
    s = Sculpt(0.0125, (-0.85, -0.05, -0.75), (0.85, 1.95, 0.75), ('Robe', 'Hood'))
    s.limb('Robe', [(0, 0.1, -0.32, 0.36), (0, 0.4, -0.32, 0.33), (0, 0.8, -0.32, 0.31), (0, 1.15, -0.24, 0.28), (0, 1.3, -0.14, 0.24)], 0.1)
    s.blob('Robe', (0, 1.3, -0.17), (0.42, 0.18, 0.25), rotx(18), 0.1)
    pleat(s, (0, -0.3), -0.05, 1.2, 13, 0.075, 8)
    s.blob('Robe', (0, 1.4, -0.12), (0.36, 0.13, 0.29), rotx(20), 0.03)
    cave, R, at = hood(s, (0, 1.55, 0.06), 10, 8, 1.1, 0.12, 0.12)
    cut_floor(s)
    caves = [sleeve(s, 'Robe', (0.35, 1.26, -0.12), (0.57, 1.02, 0.02), (0.44, 1.0, 0.33), 0.12, 0.105, 0.07, 3),
             sleeve(s, 'Robe', (-0.35, 1.26, -0.12), (-0.57, 1.02, 0.02), (-0.44, 1.0, 0.33), 0.12, 0.105, 0.07, 4)]
    blobcut(s, *cave, k=0.02)
    for c in caves:
        blobcut(s, *c, k=0.015)
    inside = [in_cave(c) for c in [cave] + caves]

    def zones(p, n):
        v = np.abs(p[:, 0]) * 0.9
        stole = (np.abs(np.abs(p[:, 0]) - 0.13 - 0.05 * np.clip(p[:, 1] - 1.0, 0, 1)) < 0.045) & (p[:, 2] > -0.15) & (p[:, 1] < 1.36)
        dark = np.any([f(p) for f in inside], 0)
        return [('gold', stole), ('black', dark)]
    robe = finish(s, 'Robe', 13000, 74, OUTLINE, ramps=dict(skin=PURPLE, gold=GOLDC, black=BLACK), low=False, lift=0.9, zones=zones)[0]
    root = Node('Merchant'); body = root.add(Node('Body'))
    body.add(Node('Robe', robe))
    # a carved mask with a long nose and a sly smile
    f = Sculpt(0.006, (-0.2, 1.25, -0.05), (0.24, 1.85, 0.55), ('Mask',))
    A = lambda x, y, z: at(x, y, z)
    f.blob('Mask', A(0, -0.01, 0.0), (0.112, 0.165, 0.125), R, 0.02)
    f.limb('Mask', [(*A(-0.09, 0.055, 0.1), 0.018), (*A(-0.035, 0.05, 0.128), 0.022), (*A(0, 0.03, 0.135), 0.02), (*A(0.035, 0.05, 0.128), 0.022), (*A(0.09, 0.055, 0.1), 0.018)], 0.015)
    f.limb('Mask', [(*A(0, 0.045, 0.12), 0.02), (*A(0, 0.0, 0.19), 0.026), (*A(0, -0.045, 0.235), 0.024), (*A(0, -0.085, 0.235), 0.011)], 0.012)
    for sd in (-1, 1):
        f.blob('Mask', A(sd * 0.066, -0.035, 0.1), (0.035, 0.026, 0.026), R, 0.015)
        blobcut(f, A(sd * 0.05, 0.02, 0.125), (0.032, 0.013, 0.05), R @ rotz(sd * -14), 0.005)
    f.blob('Mask', A(0, -0.135, 0.09), (0.04, 0.032, 0.04), R, 0.02)
    f.carve([A(x, -0.088 + 9 * x * x * 0.9, 0.128 - 5 * x * x) for x in np.linspace(-0.066, 0.066, 9)], 0.007, 0.004)
    f.acc = np.where(np.arange(f.n[2])[None, None, :] * f.vox + f.lo[2] > -0.02, f.acc, -0.1).astype(np.float32)
    mz = lambda p, n: [('red', (np.linalg.norm((p - A(0, 0.1, 0.1)) @ R / (0.028, 0.035, 0.09), axis=1) < 1)),
                       ('red', np.min([np.linalg.norm((p - A(sd * 0.072, -0.04, 0.11)) @ R / (0.02, 0.018, 0.09), axis=1) for sd in (-1, 1)], 0) < 1)]
    mask = finish(f, 'Mask', 4500, 150, OUTLINE, ramps=dict(skin=BONE, red=RED), low=False, lift=1.4, zones=mz)[0]
    body.add(Node('Mask', mask), Node('Eyes', eyes('Eyes', lambda x, y, z: at(x, 0.02, 0.098), 0.05, 0.016, slant=-14)))
    body.add(Node('HandL', hand('HandL', (0.42, 0.985, 0.43), (-0.12, -0.05, 1), (0, 1, 0.05), 1, (20, 16, 18, 24), 1.25, 1.5, 0.1)))
    body.add(Node('HandR', hand('HandR', (-0.42, 1.0, 0.43), (0.2, 0.18, 1), (0.05, 1, -0.2), -1, (20, 52, 66, 72), 1.25, 1.0, 0.3)))
    m = Mesh('Stall', OUTLINE)
    # the counter: planks on two crates, a cloth thrown over it
    for sd in (-1, 1):
        block(m, g.wood, (sd * 0.72 - 0.27, sd * 0.72 + 0.27), (0.0, 0.84), (-0.02, 0.56), 0.014)
        for y in (0.06, 0.42, 0.78):
            block(m, g.pale, (sd * 0.72 - 0.29, sd * 0.72 + 0.29), (y - 0.035, y + 0.035), (0.55, 0.58), 0.007)
        for x in (-0.255, 0.255):
            block(m, g.pale, (sd * 0.72 + x - 0.035, sd * 0.72 + x + 0.035), (0, 0.84), (0.575, 0.6), 0.007)
        for z in (0.0, 0.54):
            block(m, g.pale, (sd * 0.995 - 0.012, sd * 0.995 + 0.012), (0, 0.84), (z - 0.03, z + 0.03), 0.007)
    for i in range(4):
        block(m, g.wood, (-1.1 - 0.02 * (i % 2), 1.1 + 0.025 * ((i + 1) % 2)), (0.84, 0.885), (-0.06 + i * 0.172, 0.105 + i * 0.172), 0.008)
    # the awning, sagging between four poles
    ph = {(-1, 1): 2.3, (1, 1): 2.22, (-1, -1): 2.62, (1, -1): 2.54}
    for (sx, sz), h in ph.items():
        z = 0.6 if sz > 0 else -0.62
        m.tube(g.pale.mid, [(sx * 1.13, 0, z), (sx * 1.12, h * 0.5, z + 0.01), (sx * 1.1, h + 0.1, z)], [0.032, 0.029, 0.026], 6)
        m.lathe(g.brass.mid, [(0.03, 0), (0.042, 0.03), (0.02, 0.06), (0.001, 0.08)], 7, T(sx * 1.1, h + 0.09, z))
        g.rope_(m, [(sx * 1.1 + 0.04 * math.cos(a), h - 0.02 + 0.005 * a, z + 0.04 * math.sin(a)) for a in np.linspace(0, 12, 15)], 0.009)
    c = Sculpt(0.0125, (-1.3, 0.35, -0.8), (1.3, 2.8, 0.95), ('Awn',))
    top = lambda u, v: (2.6 - 0.08 * u) * (1 - v) + (2.28 - 0.08 * u) * v
    def awn(u, v):
        sag = 0.13 * np.sin(math.pi * u) * (0.35 + 0.65 * np.sin(math.pi * np.clip(v, 0, 1)))
        rip = 0.012 * np.sin(u * 44) * (0.4 + v)
        return (-1.16 + 2.32 * u, top(u, v) - sag + rip, -0.66 + 1.34 * v)
    def drop(u, v):                                                                   # the scalloped front edge
        x, y, z = awn(u, np.ones_like(u))
        L = 0.1 + 0.11 * np.abs(np.sin(u * math.pi * 8)) ** 0.7
        return (x, y - v * L, z + 0.035 * np.sin(v * 2.2) + 0.012 * np.sin(u * 60) * v)
    sheet(c, 'Awn', awn, 0.017, 300, 190); sheet(c, 'Awn', drop, 0.017, 420, 40)
    def runner(u, v):                                                                 # the cloth on the counter, hanging in front
        L = 0.68 + 0.52; q = v * L
        x = (u - 0.5) * 0.84
        y = np.where(q < 0.64, 0.905, 0.905 - (q - 0.64))
        z = np.where(q < 0.64, -0.0 + q, 0.64 + 0.03 * np.sin(u * 24) * np.clip((q - 0.64) * 3, 0, 1) + 0.012)
        y = y - 0.05 * np.abs(np.sin(u * math.pi * 5)) * (v > 0.98)
        return (x, y, z)
    sheet(c, 'Awn', runner, 0.016, 160, 220)
    def az(p, n):
        low = p[:, 1] < 1.3
        u = (p[:, 0] + 1.16) / 2.32
        stripe = (np.floor(u * 8).astype(int) % 2 == 0) & ~low
        e = (~low & (p[:, 2] > 0.69) & (p[:, 1] > top(u, 1) - 0.17 - 0.13 * np.sin(math.pi * np.clip(u, 0, 1)) * 0.35) & (p[:, 1] < top(u, 1) - 0.12 - 0.045 * np.sin(math.pi * np.clip(u, 0, 1))))
        border = low & ((np.abs(p[:, 0]) > 0.35) & (np.abs(p[:, 0]) < 0.385) | (p[:, 1] < 0.5) & (p[:, 1] > 0.46))
        dia = low & (np.abs(np.abs(p[:, 0]) / 0.12 + np.abs(p[:, 1] - 0.68) / 0.12 - 1) < 0.2)
        return [('tan', stripe), ('plum', low), ('gold', e | border | dia)]
    cl = finish(c, 'Cloth', 15000, 60, OUTLINE, ramps=dict(skin=RED, tan=BONE, plum=PLUM, gold=GOLDC), low=False, lift=1.6, zones=az)[0]
    root.add(Node('Cloth', cl))
    # wares on the counter
    y = 0.888
    stock('weapons/head_maul', T(-0.98, y + 0.09, 0.3) @ Rz(-90) @ Ry(20) @ S(1.1), m)
    stock('weapons/head_hatchet', T(-0.66, y + 0.02, 0.5) @ Ry(25) @ Rx(-90) @ S(1.3), m)
    for i, (x, z, col, k) in enumerate(((0.62, 0.1, 'red', 1.3), (0.77, 0.14, 'blue', 1.45), (0.92, 0.08, 'green', 1.2), (0.71, 0.3, 'violet', 1.05), (0.88, 0.27, 'red', 1.15))):
        g.potion(m, (x, y, z), col, k)
    for x, z, col in ((-0.13, 0.4, 'green'), (0.0, 0.46, 'blue'), (0.13, 0.4, 'violet')):
        m.lathe(g.gold.mid, [(0.045, 0), (0.05, 0.01), (0.03, 0.026)], 10, T(x, 0.92, z))
        g.gem(m, (x, 0.985, z), col, 0.044, x * 9)
    g.coins(m, (0.68, y, 0.5), 26, 0.12, 3); g.pouch_(m, (0.95, y + 0.08, 0.47), 0.085, seed=3)
    g.scroll(m, (-1.04, y + 0.03, 0.05), (-0.7, y + 0.03, 0.12), 0.03); g.scroll(m, (-1.02, y + 0.03, 0.13), (-0.68, y + 0.03, 0.19), 0.03)
    g.scroll(m, (-1.0, y + 0.08, 0.09), (-0.7, y + 0.08, 0.15), 0.03)
    # hung from the front edge and the poles
    g.lantern(m, (1.0, 2.14, 0.7), 1.2); g.lantern(m, (-1.0, 2.2, 0.7), 0.95)
    m.tube(g.pale.lo, [(-1.12, 2.12, -0.58), (1.12, 2.08, -0.58)], [0.018, 0.018], 6)
    for i, (hd, x) in enumerate((('sickle', -0.8), ('pick', -0.42), ('hatchet', 0.44), ('spear', 0.8))):
        weapon(m, hd, T(x, 1.74 - 0.03 * i, -0.56) @ Rz((4, -5, 3, -3)[i]) @ S(1.15))
        g.rope_(m, [(x, 1.82, -0.56), (x, 2.1, -0.58)], 0.007)
    stock('props/pot_jar_a', T(-1.32, 0, 0.35) @ S(0.55), m, paint=g.clay); stock('props/pot_urn_b', T(1.38, 0, 0.3) @ S(0.5), m, paint=g.clay)
    body.add(Node('Stall', m))
    return root


# ============================================================================================ c: the Mirror Trader
def trader():
    g = Goods()
    s = Sculpt(0.0125, (-1.35, -0.05, -0.6), (1.35, 2.5, 0.8), ('Robe', 'Hood', 'Cloak'))
    s.limb('Robe', [(0, 0.05, -0.02, 0.24), (0, 0.6, -0.02, 0.185), (0, 1.15, 0.0, 0.17), (0, 1.55, -0.02, 0.2)], 0.08)
    s.blob('Robe', (0, 0.08, 0.0), (0.33, 0.3, 0.3), k=0.1)
    pleat(s, (0, 0), -0.05, 1.5, 9, 0.07, 21)
    # the cloak: held wide open, its lining facing you, the hem trailing
    def cloak(u, v):
        a = (u - 0.5) * 2                                                     # -1..1 across
        A = np.abs(a)
        arm = np.interp(A, [0, 0.2, 0.55, 1.0], [1.78, 1.72, 1.6, 1.68])       # its top edge along the arms
        low = np.interp(A, [0, 0.5, 0.8, 1.0], [0.03, 0.06, 0.22, 0.42]) + 0.05 * np.sin(A * 23) * np.clip(A * 2, 0, 1)
        wide = np.interp(v, [0, 0.35, 1], [1.0, 1.0, 0.86])
        x = np.sign(a) * np.interp(A, [0, 0.2, 0.6, 1], [0, 0.27, 0.74, 1.06]) * wide
        z = np.interp(A, [0, 0.2, 0.6, 1], [-0.26, -0.2, 0.02, 0.3]) + 0.05 * np.sin(a * 26 + 1) * (0.25 + v) + 0.05 * v * np.sin(a * 9)
        return (x, arm + (low - arm) * v, z)
    sheet(s, 'Cloak', cloak, 0.022, 420, 320, 0.02)
    for sd in (-1, 1):                                                        # the arms that hold it
        s.limb('Cloak', [(sd * 0.2, 1.72, -0.06, 0.13), (sd * 0.6, 1.58, 0.06, 0.1), (sd * 0.95, 1.67, 0.3, 0.07)], 0.05)
    s.blob('Robe', (0, 1.72, -0.03), (0.33, 0.15, 0.24), rotx(10), 0.05)
    cave, R, at = hood(s, (0, 2.0, 0.12), 6, 0, 1.12, 0.14, 0.02)
    blobcut(s, *cave, k=0.02)
    cut_floor(s)
    ic = in_cave(cave)

    def zones(p, n):
        A = np.abs(p[:, 0])
        narrow = np.interp((1.68 - p[:, 1]) / 1.26, [0.35, 1], [1.0, 0.86])
        back = np.interp(A / narrow, [0, 0.27, 0.74, 1.06], [-0.26, -0.2, 0.02, 0.3]) + 0.03
        lining = (p[:, 1] < 1.62) & (A > 0.22) & (n[:, 2] - n[:, 0] * np.sign(p[:, 0]) * 0.4 > 0.05)
        lining &= (np.abs(p[:, 2] - back) < 0.17) & ((A > 0.36) | (p[:, 1] > 0.5))
        rim = 1.06 * narrow                                                    # the cloak's front edge
        edge = lining & (np.abs(A - rim + 0.05) < 0.018)
        clasp = (p[:, 1] < 0.12) & (p[:, 1] > 0.07) & (A < 0.4) & (p[:, 2] > 0)
        return [('lining', lining), ('gold', edge | clasp), ('mud', muddy(p, 0.24)), ('black', ic(p))]
    ramps = dict(skin=PURPLE, lining=RED, gold=GOLDC, black=BLACK, mud=MUD)
    robe = finish(s, 'Robe', 21000, 68, OUTLINE, ramps=ramps, low=True, lift=1.1, zones=zones)[0]
    root = Node('Merchant'); body = root.add(Node('Body'))
    body.add(Node('Robe', robe))
    # the face: an oval opal mirror in a gold frame, cracked across
    m = Mesh('Face', OUTLINE)
    fire = Tone('m_opal', opal(5, 48), glow=0.9, hi=1.15, lo=0.8)
    fc = np.array(at(0, -0.01, 0.13)); nz = R @ np.array((0, 0, 1.0))
    ux, uy = R @ np.array((1.0, 0, 0)), R @ np.array((0, 1.0, 0))
    disc(m, g.gold, fc, nz, 0.112, 0.142, 0.03, 24, 1.42)
    rng = np.random.default_rng(3)
    N = 24
    P = lambda a, r: np.array((math.sin(a) * 0.118 * r, math.cos(a) * 0.118 * 1.42 * r))
    hub = np.array((0.028, 0.045))
    cuts = [0, 3, 7, 10, 14, 19, 21]                                          # shards from the crack's middle, each tilted a little
    for i, c0 in enumerate(cuts):
        c1 = cuts[(i + 1) % len(cuts)] + (N if i == len(cuts) - 1 else 0)
        tilt = rng.normal(0, 0.08, 2); lift = rng.uniform(0.0, 0.006)
        pts = [hub] + [P(math.tau * k / N, 1) for k in range(c0, c1 + 1)]
        cen = np.mean(pts, 0)
        pts = [cen + (p - cen) * 0.955 for p in pts]
        w = [fc + ux * p[0] + uy * p[1] + nz * (0.012 + lift + (p - cen) @ tilt) for p in pts]
        t = (fire.mid, fire.hi, fire.lo)[i % 3]
        for k in range(1, len(w) - 1):
            uv = lambda q: (q[0] * 3.2 + i * 0.23, -q[1] * 3.2 + i * 0.31)
            a, b, c_ = w[0], w[k], w[k + 1]
            if np.dot(np.cross(b - a, c_ - a), nz) < 0:
                m.tri(t, a, c_, b, uv(pts[0]), uv(pts[k + 1]), uv(pts[k]))
            else:
                m.tri(t, a, b, c_, uv(pts[0]), uv(pts[k]), uv(pts[k + 1]))
    for a in range(0, 360, 45):                                                # points round the frame
        d = np.array((math.sin(math.radians(a)), math.cos(math.radians(a)) * 1.42))
        p = fc + ux * d[0] * 0.138 + uy * d[1] * 0.138 + nz * 0.012
        stud(m, g.gold, p + nz * 0.014, nz, 0.013, 0.012)
    body.add(Node('Face', m))
    body.add(Node('HandL', hand('HandL', (0.98, 1.68, 0.36), (0.5, 0.35, 0.75), (0.3, 0.7, -0.6), 1, (52, 60, 66, 70), 1.3, 0.8, 0.8)))
    body.add(Node('HandR', hand('HandR', (-0.98, 1.68, 0.36), (-0.5, 0.35, 0.75), (-0.3, 0.7, -0.6), -1, (52, 60, 66, 70), 1.3, 0.8, 0.8)))
    # the lining's wares, hung in rows
    w = Mesh('Goods', OUTLINE)
    def on(x, y, off=0.05):
        p, n = s.hit((x, y, 1.6), (0, 0, -1), 3.0)
        return p + (0, 0, off), n
    def hung(x, y, off=0.05):
        p, n = on(x, y, off)
        q, _ = on(x, y + 0.1, 0.02)
        g.rope_(w, [q, p], 0.007)
        stud(w, g.brass, q, n, 0.016, 0.012)
        return p, math.degrees(math.atan2(n[0], n[2]))
    for hd, x, y, r in (('sickle', 0.5, 1.12, 8), ('hatchet', 0.8, 1.13, -4), ('pick', -0.52, 1.13, -6), ('spear', -0.8, 1.1, 4)):
        p, yaw = hung(x, y + 0.26, 0.06)
        weapon(w, hd, T(p[0], p[1] - 0.26, p[2]) @ Ry(yaw) @ Rz(r) @ S(1.1))
    for x, y, col, k in ((0.4, 0.66, 'red', 1.3), (0.62, 0.62, 'green', 1.25), (0.84, 0.74, 'blue', 1.2), (-0.4, 0.64, 'violet', 1.3), (-0.62, 0.6, 'red', 1.2)):
        p, _ = hung(x, y - 0.04, 0.08)
        g.potion(w, (p[0], p[1] - 0.22 * k * 0.8, p[2]), col, k)
    p, _ = hung(-0.84, 0.7, 0.09); g.pouch_(w, p - (0, 0.09, 0), 0.075, seed=2)
    # a chain of office, a belt with purses, the lantern at the hip
    chain = [(0.17 * math.sin(a) * 1.35, 1.62 - 0.3 * (1 + math.cos(a)) * 0.5, 0.17 + 0.06 * (1 + math.cos(a)) * 0.5 - 0.03) for a in np.linspace(-2.6, 2.6, 15)]
    for i in range(14):
        a, b = np.array(chain[i]), np.array(chain[i + 1])
        torus(w, g.gold, (a + b) / 2, (0.3 * (i % 2), 0, 1), 0.02, 0.0065, 8, 4)
    g.gem(w, (0, 1.27, 0.25), 'blue', 0.05)
    w.tube(g.leather, [(0.205 * math.sin(a), 0.98, 0.205 * math.cos(a)) for a in np.linspace(0, math.tau, 21)], [0.024] * 21, 5)
    disc(w, g.brass, (0, 0.98, 0.225), (0, 0, 1), 0.022, 0.05, 0.015, 10)
    g.pouch_(w, (0.12, 0.87, 0.25), 0.065, seed=1); g.lantern(w, (-0.13, 0.95, 0.27), 0.9)
    body.add(Node('Goods', w))
    return root


ALL = dict(a=peddler, b=keeper, c=trader)


def write(a):
    k, out = a
    r = ALL[k]()
    p = os.path.join(out, 'merchant_%s.glb' % k)
    write_glb(p, r, mip=True)
    return p


if __name__ == '__main__':
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    with ProcessPoolExecutor(3) as ex:
        for p in ex.map(write, [(k, out) for k in sys.argv[2:] or ALL]):
            print(p, os.path.getsize(p) // 1024, 'KB')
