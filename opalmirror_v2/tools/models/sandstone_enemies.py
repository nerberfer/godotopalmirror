"""3D test versions of the three Sandstone Halls enemies (floors 1-2):
Sand Sentry, Dune Burrower and Scarab Swarmer.

    python3 tools/models/sandstone_enemies.py [out_dir]

Writes sand_sentry.glb, dune_burrower.glb and sand_scarab.glb (default: assets/models/enemies/).
Colours are taken from the existing sprites so the models sit in the same palette.
Each model faces +Z; Godot's forward is -Z, so the enemy scene turns the model 180°.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from art_project import ArtProjector
from glb_kit import (mat_to_quat, Anim, Material, Mesh, Node, M, Rx, Ry, Rz, S, T, hexc, paint_noise, to_img,
                     write_glb, PX_PER_M)

OUTLINE = 0.018          # ~ two thirds of a texel at 40 px/m
TAU = 2 * math.pi


def wave(t, period, phase=0.0):
    return math.sin(TAU * t / period + phase)


# ===================================================================== textures
def stone_tile(base, dark, light, deep, seed, w=32, h=32, cracks=2):
    a = paint_noise(w, h, [base, dark, light, deep], [70, 18, 9, 3], seed)
    rng = np.random.default_rng(seed + 1)
    for _ in range(cracks):                         # wandering hairline cracks (wrap = tileable)
        x, y = rng.integers(0, w), rng.integers(0, h)
        for _ in range(rng.integers(6, 12)):
            a[y % h, x % w] = hexc('#181819')
            x += rng.integers(-1, 2); y += 1
    return to_img(a)


def band_tile(rows, w, seed, speck=None):
    """Horizontal bands (one colour per row) with optional speckle colours per row."""
    rng = np.random.default_rng(seed)
    a = np.zeros((len(rows), w, 3), np.uint8)
    for y, c in enumerate(rows):
        a[y, :] = hexc(c)
        if speck and speck.get(c):
            m = rng.random(w) < 0.25
            a[y, m] = hexc(speck[c])
    return a


def wing_tex(seed):
    w, h = 24, 48
    img = Image.new('RGBA', (w, h))
    d = ImageDraw.Draw(img)
    grad = ['#3a5a2a', '#549f49', '#6a8d3f', '#a05f26', '#c13b1c', '#de5825']
    for y in range(h):
        c = grad[min(len(grad) - 1, int(y / h * len(grad)))]
        d.line([(0, y), (w, y)], fill=c)
    rng = np.random.default_rng(seed)
    for x in (5, 11, 17):                     # veins from the root (top) outward
        xx = x
        for y in range(h):
            img.putpixel((int(xx) % w, y), (20, 29, 19, 255))
            xx += rng.uniform(-0.25, 0.35)
    for y in (14, 30):
        d.line([(0, y), (w, y + 2)], fill=(20, 29, 19, 255))
    return img


def membrane_tex():
    a = paint_noise(16, 32, ['#827b6a', '#6e6758', '#9a927e'], [60, 25, 15], 7)
    a[:, ::5] = hexc('#3a3630')
    return to_img(a)


def flat(c):
    return to_img(np.full((4, 4, 3), hexc(c), np.uint8))


# ===================================================================== Sand Sentry (v1: obelisk)
def sand_sentry_obelisk():
    stone = Material('sentry_stone', stone_tile('#5d5854', '#4c453b', '#80715d', '#312d28', 11))
    base_stone = Material('sentry_base', stone_tile('#4c453b', '#312d28', '#5d5854', '#22272e', 12, cracks=1))
    rim = Material('sentry_eye_rim', to_img(paint_noise(8, 8, ['#80715d', '#b2a182', '#5d5854'], [60, 25, 15], 3)))
    socket = Material('sentry_socket', flat('#181819'), rough=1.0)
    glow = Material('sentry_glow', flat('#6b9058'), emissive=(0.42, 0.95, 0.38), unlit=True)
    core = Material('sentry_core', flat('#e6ffd2'), emissive=(0.9, 1.0, 0.82), unlit=True)

    root = Node('SandSentry')
    # --- base: a stepped plinth that stays on the ground
    base = Mesh('Base', OUTLINE)
    sq = np.array([[1, 1], [1, -1], [-1, -1], [-1, 1]], float) * 0.5
    base.loft(base_stone, sq, [(0.0, 1.25, 0.95), (0.14, 1.2, 0.9), (0.14, 1.0, 0.75), (0.26, 0.96, 0.72)])
    rng = np.random.default_rng(4)
    for i, (x, z) in enumerate([(-0.75, 0.35), (0.7, -0.3), (0.55, 0.55)]):   # loose chips
        base.rock(base_stone, 0.12, 20 + i, T(x, 0.05, z))
    root.add(Node('Base', base))

    # --- the floating obelisk
    body = Node('Body', t=(0, 0.36, 0))
    root.add(body)
    ob = Mesh('Obelisk', OUTLINE)
    # chamfered rectangle footprint
    c = 0.18
    shape = np.array([[1, -1 + c], [1, 1 - c], [1 - c, 1], [-1 + c, 1], [-1, 1 - c], [-1, -1 + c], [-1 + c, -1], [1 - c, -1]])
    jag = np.array([0.0, -0.12, 0.05, -0.2, 0.08, -0.05, 0.12, -0.15])   # broken top
    ob.loft(stone, shape, [(0.0, 0.40, 0.29), (0.9, 0.38, 0.27), (1.7, 0.35, 0.25), (2.05, 0.33, 0.235, 0, 0, jag)],
            top_peak=(0.05, 1.98, -0.02))
    body.add(Node('ObeliskMesh', ob))

    # --- eye on the front face (+Z); the face leans back slightly, so tilt the parts to match
    lean = math.degrees(math.atan2(0.29 - 0.25, 1.7)) * 0.9
    face_z = 0.29 * 0.95 - 0.004
    eye = Node('Eye', t=(0, 1.3, face_z - 0.03), r=(-lean, 0, 0))
    body.add(eye)
    em = Mesh('EyeParts', OUTLINE * 0.6)
    almond = [(math.cos(a) * 0.3, math.sin(a) * 0.14 * (1 if math.sin(a) >= 0 else 1)) for a in np.linspace(0, TAU, 12, endpoint=False)]
    almond = [(x, y * (1 - 0.35 * (abs(x) / 0.3) ** 2)) for x, y in almond]
    em.slab(rim, almond, 0.07, front_uv='planar')
    octo = [(math.cos(a) * 0.12, math.sin(a) * 0.12) for a in np.linspace(TAU / 16, TAU + TAU / 16, 8, endpoint=False)]
    em.slab(socket, octo, 0.085, back=False)
    eye.add(Node('EyeMesh', em))
    pupil = Node('Pupil', t=(0, 0, 0.085))
    eye.add(pupil)
    pm = Mesh('PupilMesh')
    pm.slab(glow, [(math.cos(a) * 0.07, math.sin(a) * 0.07) for a in np.linspace(0, TAU, 8, endpoint=False)], 0.012, back=False)
    pm.slab(core, [(math.cos(a) * 0.025 - 0.01, math.sin(a) * 0.025 + 0.01) for a in np.linspace(0, TAU, 6, endpoint=False)], 0.02, back=False)
    pupil.add(Node('PupilMeshNode', pm))

    # --- glyphs: little raised runes that glow, lower on the front face
    gm = Mesh('Glyphs')
    rng = np.random.default_rng(9)
    x = -0.26
    while x < 0.22:
        for _ in range(rng.integers(2, 4)):
            w_, h_ = rng.choice([0.025, 0.05]), rng.choice([0.025, 0.05, 0.075])
            ox, oy = rng.uniform(0, 0.05), rng.uniform(0, 0.1)
            gm.slab(glow, [(x + ox, 0.32 + oy), (x + ox + w_, 0.32 + oy), (x + ox + w_, 0.32 + oy + h_), (x + ox, 0.32 + oy + h_)],
                    0.012, M(T(0, 0, 0.29 * 0.99 + 0.002), Rx(-lean)), back=False)
        x += 0.1
    body.add(Node('Glyphs', gm))

    # --- three pebbles circling the obelisk (new for 3D; easy to delete)
    orbit = Node('Orbit', t=(0, 0.75, 0))
    body.add(orbit)
    for i in range(3):
        a = TAU * i / 3
        pr = Mesh(f'Pebble{i}', OUTLINE * 0.7)
        pr.rock(stone, 0.09, 40 + i)
        orbit.add(Node(f'Pebble{i}', pr, t=(math.cos(a) * 0.62, 0.15 * math.sin(a * 2), math.sin(a) * 0.62)))

    def idle(t):
        return {'Body': {'t': (0, 0.06 * wave(t, 2.0), 0)},
                'Orbit': {'r': (0, -360 * t / 4.0, 0)},
                'Pupil': {'s': (1 + 0.12 * wave(t, 1.0),) * 3}}

    def charge_bolt(t):           # 1.0 s: eye swells, obelisk rocks back, then snaps forward on the shot
        k = min(t / 0.7, 1.0)
        snap = max(0.0, (t - 0.7) / 0.3)
        lean_ = -7 * k + 11 * math.sin(math.pi * snap) if t > 0.7 else -7 * k
        sc = 1 + 0.9 * k if t <= 0.7 else 1.9 - 1.0 * snap
        return {'Body': {'r': (lean_, 0, 0), 't': (0, 0.1 * k * (1 - snap), 0)},
                'Pupil': {'s': (sc, sc, 1)},
                'Orbit': {'r': (0, -360 * t / 4.0 - 200 * k, 0)}}

    anims = [Anim('idle', 4.0, idle), Anim('charge_bolt', 1.0, charge_bolt)]
    return root, anims


# ===================================================================== Sand Sentry (v2: first try at the concept art)
def sand_sentry_v2():
    """A leaning stack of cracked red-purple blocks held together by dark flesh, with four
    bloodshot eyes that weep down onto a pile of rubble."""
    stone = Material('sentry2_stone', stone_tile('#5e3446', '#46283e', '#8a4448', '#2e1c30', 31, cracks=4))
    stone_lit = Material('sentry2_stone_warm', stone_tile('#7e3e46', '#5e3446', '#a04e4a', '#3a2238', 32, cracks=3))
    rubble = Material('sentry2_rubble', stone_tile('#6a4456', '#4e3048', '#8a5260', '#2e1c30', 33, cracks=2))
    flesh = Material('sentry2_flesh', to_img(paint_noise(16, 16, ['#3a2535', '#2a1a28', '#4e3445', '#1a0f18'], [45, 30, 15, 10], 34, cluster=2)), rough=0.7)
    sclera = Material('sentry2_sclera', to_img(paint_noise(8, 8, ['#c8705e', '#a8463c', '#e09078'], [50, 30, 20], 35)), rough=0.3)
    iris = Material('sentry2_iris', to_img(paint_noise(8, 8, ['#c0302a', '#9a2020', '#e04a3a'], [50, 30, 20], 36)),
                    emissive=(0.55, 0.08, 0.05), emissive_tex=True, rough=0.3)
    ring = Material('sentry2_iris_ring', flat('#5a0e10'), rough=0.4)
    pupil = Material('sentry2_pupil', flat('#120406'), rough=0.2)
    shine = Material('sentry2_shine', flat('#ffd0c0'), unlit=True)
    blood = Material('sentry2_blood', to_img(paint_noise(4, 8, ['#c0302a', '#a02020', '#e04a3a'], [55, 30, 15], 37)),
                     emissive=(0.25, 0.03, 0.02), emissive_tex=True, rough=0.25)

    pool_mat = Material('sentry2_pool', to_img(paint_noise(8, 8, ['#7a1a1e', '#5a1218', '#9a2626'], [55, 30, 15], 39)), rough=0.2)
    root = Node('SandSentry')

    # --- ground: rubble pile and a pool of blood (static)
    gm = Mesh('Rubble', OUTLINE)
    rng = np.random.default_rng(38)
    for i in range(22):
        a = rng.uniform(0, TAU); d = rng.uniform(0.45, 1.0)
        s_ = rng.uniform(0.18, 0.36)
        h_ = s_ * rng.uniform(0.8, 1.8) * (1.3 - 0.6 * d)
        gm.box((rubble, stone, stone_lit)[i % 3], (s_, h_, s_ * rng.uniform(0.8, 1.2)),
               M(T(math.cos(a) * d, h_ / 2 - 0.03, math.sin(a) * d * 0.8), Ry(rng.uniform(0, 90)), Rz(rng.uniform(-12, 12))))
    for i in range(9):
        a = rng.uniform(0, TAU); d = rng.uniform(0.9, 1.5)
        gm.rock(rubble, rng.uniform(0.05, 0.1), 80 + i, T(math.cos(a) * d, 0.03, math.sin(a) * d))
    gm.box(stone_lit, (0.6, 0.6, 0.6), M(T(0.5, 0.3, 0.15), Ry(14)))        # big block, lower right
    gm.box(stone, (0.5, 0.42, 0.5), M(T(-0.5, 0.21, 0.1), Ry(-20)))         # lower left
    root.add(Node('Rubble', gm))
    pool = Mesh('Pool')
    pts = [(math.cos(a) * r, math.sin(a) * r * 0.55) for a, r in
           zip(np.linspace(0, TAU, 14, endpoint=False), rng.uniform(0.35, 0.75, 14))]
    pool.slab(pool_mat, pts, 0.0, M(T(0.05, 0.012, 0.75), Rx(-90)), back=False, front_uv='planar')
    root.add(Node('Pool', pool))

    # --- the living core: a lumpy column of dark flesh the blocks are stuck to
    core = Node('Core')
    root.add(core)
    cm = Mesh('CoreMesh', OUTLINE)
    cm.lathe(flesh, [(0.42, 0.1), (0.36, 0.5), (0.4, 0.85), (0.33, 1.2), (0.37, 1.5), (0.3, 1.85), (0.22, 2.1)], 9,
             m=T(0, 0, -0.04))
    for i, (x, y, z, r) in enumerate([(0.2, 0.95, 0.22, 0.16), (-0.2, 1.45, 0.24, 0.14), (0.1, 1.75, 0.2, 0.15)]):
        cm.rock(flesh, r, 90 + i, T(x, y, z), squash=1.0)
    core.add(Node('CoreMesh', cm))

    # --- the blocks (each its own node, so they can shift and grind)
    for nm, size, pos, rot, mat in (
            ('BlockTop', (0.95, 0.8, 0.85), (0.06, 2.25, -0.04), (3, 16, 4), stone_lit),
            ('BlockLeft', (0.66, 0.68, 0.66), (-0.42, 1.3, 0.0), (0, -12, -7), stone),
            ('BlockRight', (0.5, 0.42, 0.52), (0.46, 1.5, -0.04), (0, 22, 5), stone_lit)):
        bm = Mesh(nm, OUTLINE)
        bm.box(mat, size)
        core.add(Node(nm, bm, t=pos, r=rot))

    # --- eyes: socket of flesh, red eyeball, iris, pupil, glint. Each eye looks around on its own.
    eyes = [('Eye0', (0.14, 2.0, 0.36), 0.2), ('Eye1', (-0.08, 1.64, 0.3), 0.18),
            ('Eye2', (0.25, 1.17, 0.33), 0.17), ('Eye3', (-0.02, 0.74, 0.36), 0.22)]
    for nm, pos, r in eyes:
        socket = Mesh(nm + 'Socket', OUTLINE * 0.7)
        socket.lathe(flesh, [(r * 1.45, -0.55 * r), (r * 1.35, 0.15 * r), (r * 1.08, 0.5 * r)], 8, m=Rx(90),
                     cap_bottom=False, cap_top=False)
        socket.ellipsoid(flesh, r * 1.3, r * 0.45, r * 0.7, segs=7, rings=3, m=T(0, r * 0.85, -r * 0.1))   # heavy upper lid
        core.add(Node(nm + 'Socket', socket, t=pos))
        eye = Node(nm, t=pos)
        core.add(eye)
        em = Mesh(nm + 'Ball')
        em.ellipsoid(sclera, r, r, r, segs=8, rings=6, m=Rx(90))
        disc = lambda rad, n=10: [(math.cos(a) * rad, math.sin(a) * rad) for a in np.linspace(0, TAU, n, endpoint=False)]
        em.slab(ring, disc(r * 0.72), 0.0, T(0, 0, r * 0.93), back=False)
        em.slab(iris, disc(r * 0.6), 0.0, T(0, 0, r * 0.97), back=False, front_uv='planar')
        em.slab(pupil, disc(r * 0.3, 8), 0.0, T(0, 0, r * 1.0), back=False)
        em.slab(shine, disc(r * 0.09, 5), 0.0, T(-r * 0.22, r * 0.22, r * 1.01), back=False)
        eye.add(Node(nm + 'Ball', em))

    # --- blood running from the eyes
    drips = Node('Drips')
    core.add(drips)
    dm = Mesh('DripMesh')
    for (x, y0, y1, z, w) in ((0.2, 1.86, 1.38, 0.44, 0.03), (0.1, 1.86, 1.62, 0.45, 0.022), (-0.04, 1.52, 0.86, 0.4, 0.028),
                              (0.3, 1.04, 0.72, 0.42, 0.025), (0.02, 0.5, 0.02, 0.5, 0.034), (0.09, 0.52, 0.32, 0.49, 0.02)):
        dm.box(blood, (w, y0 - y1, 0.02), T(x, (y0 + y1) / 2, z))
        dm.box(blood, (w * 1.6, w * 1.4, 0.026), T(x, y1, z))          # bead at the end of each run
    drips.add(Node('DripMesh', dm))

    # --- loose chips floating around the column
    debris = Node('Debris', t=(0, 1.3, 0))
    core.add(debris)
    for i in range(5):
        a = TAU * i / 5 + 0.4
        pm_ = Mesh(f'Chip{i}', OUTLINE * 0.5)
        pm_.box(rubble, (0.06, 0.06, 0.06), M(Ry(i * 33), Rx(i * 21)))
        debris.add(Node(f'Chip{i}', pm_, t=(math.cos(a) * (0.75 + 0.1 * (i % 2)), 0.5 * math.sin(i * 1.7), math.sin(a) * 0.7)))

    rest_rot = {'BlockTop': (3, 16, 4), 'BlockLeft': (0, -12, -7), 'BlockRight': (0, 22, 5)}

    def idle(t):
        out = {'Debris': {'r': (0, 360 * t / 4.0, 0)}}
        for i, (nm, _, _) in enumerate(eyes):          # each eye glances around on its own rhythm
            out[nm] = {'r': (9 * wave(t, 4.0 / (1 + i % 2), i * 1.3), 18 * wave(t, 4.0 / (1 + (i + 1) % 2), i * 2.1), 0)}
        for i, nm in enumerate(rest_rot):                # blocks grind slightly against the flesh
            out[nm] = {'t': (0, 0.02 * wave(t, 2.0, i * 1.9), 0), 'r': (0, 2.5 * wave(t, 4.0, i), 0)}
        out['Core'] = {'s': (1 + 0.015 * wave(t, 1.0), 1, 1 + 0.015 * wave(t, 1.0))}   # breathing
        return out

    def charge_bolt(t):           # 1.0 s: every eye snaps to the player and swells, blocks shudder, then fire
        k = min(t / 0.7, 1.0)
        fire = max(0.0, (t - 0.7) / 0.3)
        sw = 1 + 0.3 * k - 0.3 * fire
        out = {'Debris': {'r': (0, 360 * t / 4.0 + 150 * k, 0)}}
        for nm, _, _ in eyes:
            out[nm] = {'s': (sw, sw, sw)}
        for i, nm in enumerate(rest_rot):
            j = 0.03 * k * (1 - fire)
            out[nm] = {'t': (j * wave(t, 0.08, i), j * wave(t, 0.1, i + 1), 0)}
        out['Core'] = {'r': (-6 * k + 14 * math.sin(math.pi * fire), 0, 0)}
        return out

    return root, [Anim('idle', 4.0, idle), Anim('charge_bolt', 1.0, charge_bolt)]


# ===================================================================== Sand Sentry (v3: textured from the concept art)
ART = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'art', 'sand_sentry_concept.png')
ART_PX_PER_M = 265.0          # concept art pixels per metre (the tower is ~690 px tall = 2.6 m)
ART_CX, ART_GROUND = 770.0, 735.0
ART_PITCH = 8.0               # the art looks down on the tower slightly
ART_DOWN = 4                  # the art's own pixels are ~4-5 image px; texture is stored at 1/4
ART_CROP = (276, 28, 1236, 764)


def _art_texture():
    """The concept art, cropped, brought down to its own pixel size and reduced to a small palette.
    The beige background (and its soft edge) is replaced by the nearest tower colour, so faces that
    reach a little past the painted silhouette never show beige."""
    full = Image.open(ART).convert('RGB').crop(ART_CROP)
    w, h = full.width // ART_DOWN, full.height // ART_DOWN
    bg = np.array([185, 174, 154])
    fa = np.asarray(full).astype(np.int32)
    is_bg = np.abs(fa - bg).sum(2) < 70                       # generous: also eats the blended edge pixels
    # a texel is background if most of its block is background
    blk = is_bg[:h * ART_DOWN, :w * ART_DOWN].reshape(h, ART_DOWN, w, ART_DOWN).mean((1, 3)) > 0.3
    small = full.resize((w, h), Image.BOX)
    small = small.quantize(40, method=Image.Quantize.MEDIANCUT, dither=Image.Dither.NONE).convert('RGB')
    a = np.asarray(small).astype(np.int32).copy()
    fill = blk.copy()
    while fill.any():                                         # grow the tower's colours outward, one texel a step
        pa = np.pad(a, ((1, 1), (1, 1), (0, 0)), mode='edge')
        pf = np.pad(fill, 1, mode='constant', constant_values=True)
        got = np.zeros_like(fill)
        new = a.copy()
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0), (1, 1), (-1, -1), (1, -1), (-1, 1)):
            nb = pa[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]; nf = pf[1 + dy:1 + dy + h, 1 + dx:1 + dx + w]
            take = fill & ~nf & ~got
            new[take] = nb[take]; got |= take
        if not got.any():
            break
        a = new; fill &= ~got
    return Image.fromarray(a.astype(np.uint8), 'RGB').convert('RGBA'), (w, h)


def crack_seams(cells, L, cuts, rot, rng, mat, keep=0.5):
    """Natural cracks on a shard block's outer faces: some of the seams between shards (not all, so it never reads as
    a grid), each drawn as a thin jagged dark line, wider in the middle, with now and then a hairline branching off.
    Each line goes into one of the two shards it runs between, so it falls with that piece. L: the lattice corners
    (model space), rot: the block's rotation."""
    for ax in range(3):
        for side in (0, cuts[ax]):
            nrm = np.zeros(3); nrm[ax] = 1.0 if side else -1.0
            nrm = rot @ nrm
            a1, a2 = [a for a in range(3) if a != ax]
            for along, across in ((a1, a2), (a2, a1)):
                # seams running along `along`, at the inner cut lines of `across`
                for j in range(1, cuts[across]):
                    for i in range(cuts[along]):
                        if rng.random() > keep:
                            continue
                        def idx(i_, j_):
                            q = [0, 0, 0]; q[ax] = side; q[along] = i_; q[across] = j_
                            return tuple(q)
                        p0, p1 = L[idx(i, j)], L[idx(i + 1, j)]
                        ci = [0, 0, 0]; ci[ax] = min(side, cuts[ax] - 1); ci[along] = i
                        ci[across] = j - (1 if rng.random() < 0.5 else 0)
                        _crack_line(cells[tuple(ci)], mat, p0, p1, nrm, rng, branch=True)


def _crack_line(mesh, mat, p0, p1, nrm, rng, branch=False, w=0.016):
    d = p1 - p0
    ln = np.linalg.norm(d)
    if ln < 0.02:
        return
    perp = np.cross(nrm, d / ln)
    n = max(3, int(ln / 0.06))
    pts = []
    for k in range(n + 1):
        t = k / n
        j = 0.0 if k in (0, n) else rng.uniform(-0.035, 0.035)
        pts.append(p0 + d * t + perp * j)
    for k in range(n):
        t = (k + 0.5) / n
        hw = w * (0.45 + 0.9 * math.sin(math.pi * t)) * rng.uniform(0.7, 1.2)
        a, b = pts[k], pts[k + 1]
        off = nrm * 0.004
        mesh.ppoly(mat, [a - perp * hw + off, b - perp * hw + off, b + perp * hw + off, a + perp * hw + off][::-1]
                   if np.dot(np.cross(b - a, perp), nrm) < 0 else
                   [a - perp * hw + off, b - perp * hw + off, b + perp * hw + off, a + perp * hw + off])
        if branch and 0 < k < n - 1 and rng.random() < 0.22:
            ang = rng.choice([-1, 1]) * rng.uniform(0.5, 1.1)
            dirb = (d / ln) * math.cos(ang) + perp * math.sin(ang)
            _crack_line(mesh, mat, pts[k + 1], pts[k + 1] + dirb * rng.uniform(0.06, 0.14), nrm, rng, w=w * 0.5)


def _art_tile(box):
    """A small tile cut straight from the art (image px box), for faces the art doesn't show."""
    im = Image.open(ART).convert('RGB').crop(box)
    im = im.resize((max(4, im.width // ART_DOWN), max(4, im.height // ART_DOWN)), Image.BOX)
    return im.quantize(16, dither=Image.Dither.NONE).convert('RGBA')


def _chunk(mesh, mat, w, h, m, seed):
    """A rubble block: chamfered, slightly tapered, with a broken uneven top (not a clean box)."""
    rng = np.random.default_rng(seed)
    c = 0.22
    shape = np.array([[1, -1 + c], [1, 1 - c], [1 - c, 1], [-1 + c, 1], [-1, 1 - c], [-1, -1 + c], [-1 + c, -1], [1 - c, -1]]) * 0.5
    jag = rng.uniform(-0.12, 0.0, 8) * h
    mesh.loft(mat, shape, [(0.0, w, w), (h * 0.8, w * 0.97, w * 0.97), (h, w * 0.8, w * 0.8, 0, 0, jag)], m,
              top_peak=(rng.uniform(-0.05, 0.05) * w, h * 0.97, 0))


# The Sentry in the game is sentry_rig.py now (Dec 21 2026); this one was drawn from the art, detailed only in front.
def sand_sentry():
    """Built to the concept art's silhouette; every face the art shows is textured with the art itself."""
    tex, (tw, th) = _art_texture()
    art = Material('sentry_art', tex, rough=0.9)
    sp, cp = math.sin(math.radians(ART_PITCH)), math.cos(math.radians(ART_PITCH))
    view = np.array([0.0, sp, cp])                       # toward the art's camera

    def art_uv(p):
        px = ART_CX + p[0] * ART_PX_PER_M
        py = ART_GROUND - (p[1] * cp - p[2] * sp) * ART_PX_PER_M
        return ((px - ART_CROP[0]) / (ART_CROP[2] - ART_CROP[0]), (py - ART_CROP[1]) / (ART_CROP[3] - ART_CROP[1]))

    def wy(py, z=0.0):                                     # world y for an art row at depth z
        return ((ART_GROUND - py) / ART_PX_PER_M + z * sp) / cp

    def wx(px):
        return (px - ART_CX) / ART_PX_PER_M

    stone_side = Material('sentry_stone_side', _art_tile((642, 100, 706, 228)))
    stone_red = Material('sentry_stone_red', _art_tile((722, 80, 794, 144)))
    crack = Material('sentry_crack', flat('#1c1418'), rough=1.0)
    flesh = Material('sentry_flesh', _art_tile((664, 600, 728, 664)), rough=0.7)
    rubble_t = Material('sentry_rubble', _art_tile((546, 600, 598, 700)))
    pool_m = Material('sentry_pool', to_img(paint_noise(16, 16, ['#8a2a26', '#6a1c22', '#b8402e', '#4a141c'], [45, 30, 15, 10], 52, cluster=2)), rough=0.25)

    def finish(mesh, origin=(0, 0, 0), keep=()):
        """Re-texture every triangle that faces the art's camera with the art, then move to the node origin."""
        out = Mesh(mesh.name, mesh.outline)
        o = np.asarray(origin, float)
        for mat, (pos, uv) in mesh.groups.items():
            P = np.asarray(pos, float).reshape(-1, 3, 3); U = np.asarray(uv, float).reshape(-1, 3, 2)
            for tri, tuv in zip(P, U):
                n = np.cross(tri[1] - tri[0], tri[2] - tri[0]); n /= np.linalg.norm(n)
                if mat not in keep and np.dot(n, view) > 0.1:
                    out.tri(art, *(tri - o), *[art_uv(q) for q in tri])
                else:
                    out.tri(mat, *(tri - o), *map(tuple, tuv))
        return out

    YAW = 23.6                    # every block in the art is turned the same way: left face and front face show
    OL = 0.0                     # the art has its own dark edges, so no extra outline
    root = Node('SandSentry')

    # --- rubble around the base, each block placed on its column of the art: (left px, right px, top px, z)
    rb = Mesh('Rubble', OL)
    for x0, x1, top, z, mat in ((480, 548, 650, 0.25, rubble_t), (540, 602, 568, 0.15, rubble_t), (598, 648, 592, 0.42, stone_side),
                                (648, 700, 602, 0.5, stone_side), (700, 742, 650, 0.62, rubble_t), (742, 790, 690, 0.66, rubble_t),
                                (788, 838, 640, 0.56, stone_side), (830, 882, 598, 0.46, stone_side), (930, 1002, 572, 0.1, stone_red),
                                (995, 1048, 676, 0.2, stone_red), (1040, 1080, 708, 0.3, rubble_t), (430, 490, 705, 0.3, rubble_t)):
        w = (x1 - x0) / ART_PX_PER_M / (math.cos(math.radians(YAW)) + math.sin(math.radians(YAW)))
        h = wy(top, z)
        _chunk(rb, mat, w, h, M(T(wx((x0 + x1) / 2), -0.02, z), Ry(YAW)), seed=int(x0))
    rb.box(stone_red, (0.44, 0.74, 0.44), M(T(wx(890), 0.37, 0.05), Ry(YAW)))           # lower-right block
    rng = np.random.default_rng(51)
    for i in range(10):                                                                  # small chips on the ground
        a = rng.uniform(0, TAU); d = rng.uniform(1.0, 1.7)
        rb.rock(rubble_t, rng.uniform(0.04, 0.08), 300 + i, T(math.cos(a) * d, 0.02, math.sin(a) * d * 0.7))
    root.add(Node('Rubble', finish(rb)))

    pool = Mesh('Pool')
    pts = [(math.cos(a) * r * 1.45, math.sin(a) * r * 0.32) for a, r in
           zip(np.linspace(0, TAU, 16, endpoint=False), rng.uniform(0.75, 1.0, 16))]
    pool.slab(pool_m, pts, 0.0, M(T(0.0, 0.01, 0.55), Rx(-90)), back=False, front_uv='planar')
    root.add(Node('Pool', pool))

    # --- flesh core: a lumpy column behind the eyes
    core = Node('Core')
    root.add(core)
    cm = Mesh('CoreMesh', OL)
    cm.lathe(flesh, [(0.46, 0.0), (0.44, 0.35), (0.4, 0.75), (0.36, 1.1), (0.38, 1.4), (0.33, 1.75), (0.28, 2.0)], 10,
             m=T(wx(765), 0, -0.08))
    for i, (px, py, r) in enumerate([(690, 330, 0.16), (840, 330, 0.12), (700, 560, 0.18), (830, 480, 0.12), (790, 640, 0.17)]):
        cm.rock(flesh, r, 310 + i, T(wx(px), wy(py, 0.15), 0.18), squash=1.0)
    core.add(Node('CoreMesh', finish(cm)))

    # --- the three blocks of the stack (own nodes, so they can shift). Each block is built from shards (uneven cuts,
    # a hairline crack between them) so the death can break it apart piece by piece; whole, it reads as one block.
    block_at = {}                                          # name -> (centre, size), for the death
    shards = []                                            # (block, shard name, centre in model space, size)
    for bi, (nm, (x0, x1, y0, y1), size, z, mat, cuts) in enumerate((
            ('BlockTop', (632, 905, 47, 275), (0.78, 0.76, 0.78), 0.0, stone_red, (4, 3, 3)),
            ('BlockLeft', (600, 745, 340, 520), (0.4, 0.68, 0.47), 0.0, stone_side, (3, 4, 2)),
            ('BlockRight', (785, 895, 378, 525), (0.4, 0.56, 0.36), -0.02, stone_red, (3, 3, 2)))):
        cx = wx((x0 + x1) / 2); cy = wy((y0 + y1) / 2, z)
        c = np.array([cx, cy, z])
        bnode = Node(nm, t=(cx, cy, z))
        core.add(bnode)
        block_at[nm] = (c, size)
        crng = np.random.default_rng(70 + bi)
        edges = []
        for n_, sz_ in zip(cuts, size):                    # uneven cut positions along each axis
            w_ = np.full(n_, 1.0 / n_) + crng.uniform(-0.12, 0.12, n_) / n_
            w_ /= w_.sum()
            edges.append(np.concatenate([[0.0], np.cumsum(w_)]) * sz_ - sz_ / 2)
        ry = Ry(YAW)[:3, :3]
        # a lattice of corners through the cuts, the inner ones pushed about: each shard is the uneven six-sided cell
        # between eight of them. Corners on the block's faces only slide along that face, so the block keeps its flat
        # sides, and the shards meet with no gap: alive it reads as one block (Drayton, Dec 20 2026: the cell seams
        # looked like a grid; the pieces should be more crumbly and the cracks like natural cracks in stone). The
        # block is outlined as one (its Shell, never drawn itself), and only some seams show, as drawn cracks.
        L = np.zeros((cuts[0] + 1, cuts[1] + 1, cuts[2] + 1, 3))
        for ix in range(cuts[0] + 1):
            for iy in range(cuts[1] + 1):
                for iz in range(cuts[2] + 1):
                    q = np.array([edges[0][ix], edges[1][iy], edges[2][iz]])
                    for ax, (i_, n_) in enumerate(((ix, cuts[0]), (iy, cuts[1]), (iz, cuts[2]))):
                        if 0 < i_ < n_:
                            q[ax] += crng.uniform(-0.36, 0.36) * size[ax] / n_
                    L[ix, iy, iz] = q
        Lw = np.einsum('ij,abcj->abci', ry, L) + c          # the lattice in model space
        cells = {}
        for ix in range(cuts[0]):
            for iy in range(cuts[1]):
                for iz in range(cuts[2]):
                    cells[(ix, iy, iz)] = Mesh(f'{nm}{len(cells)}', OL)
        crack_seams(cells, Lw, cuts, ry, crng, crack)
        k = 0
        for ix in range(cuts[0]):
            for iy in range(cuts[1]):
                for iz in range(cuts[2]):
                    cell = np.array([L[ix + dx, iy + dy, iz + dz] for dx in (0, 1) for dy in (0, 1) for dz in (0, 1)])
                    world = np.array([Lw[ix + dx, iy + dy, iz + dz] for dx in (0, 1) for dy in (0, 1) for dz in (0, 1)])
                    sc = world.mean(axis=0)
                    sm = cells[(ix, iy, iz)]
                    for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
                        sm.ppoly(mat, [world[i] for i in f])
                    bnode.add(Node(f'{nm}{k}', finish(sm, sc, keep=(crack,)), t=tuple(sc - c)))
                    shards.append((nm, f'{nm}{k}', sc, cell.max(axis=0) - cell.min(axis=0)))
                    k += 1
        # the whole block, for its outline only (EnemyModel hides its surface and drops it at death)
        sh = Mesh(f'Shell{nm}', OL)
        h = np.array(size) / 2
        box = np.array([[sx_ * h[0], sy_ * h[1], sz_ * h[2]] for sx_ in (-1, 1) for sy_ in (-1, 1) for sz_ in (-1, 1)])
        for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)):
            sh.ppoly(mat, [c + ry @ box[i] for i in f])
        bnode.add(Node(f'Shell{nm}', finish(sh, c), t=(0, 0, 0)))

    # --- eyes: spheres textured with the art's eyes, so they can roll and look around
    eyes = [('Eye0', 810, 180, 0.2, 0.3), ('Eye1', 763, 314, 0.17, 0.32), ('Eye2', 835, 440, 0.17, 0.3), ('Eye3', 750, 553, 0.19, 0.36)]
    eye_at = {}
    for nm, px, py, r, z in eyes:
        c = (wx(px), wy(py, z), z)
        eye_at[nm] = (np.array(c), r)
        em = Mesh(nm, 0.0)
        em.ellipsoid(flesh, r, r, r * 0.8, segs=10, rings=7, m=M(T(*c), Rx(90)))
        core.add(Node(nm, finish(em, c), t=c))

    # --- a few loose chips drifting around, like the specks in the art
    debris = Node('Debris', t=(0, 1.4, 0))
    core.add(debris)
    chip_y = []
    for i, (px, py) in enumerate([(540, 520), (915, 370), (1010, 600), (520, 610), (925, 345)]):
        chip_y.append(wy(py))
        ch = Mesh(f'Chip{i}', 0.0)
        ch.box(rubble_t, (0.05, 0.05, 0.05), M(Ry(i * 37), Rx(i * 23)))
        debris.add(Node(f'Chip{i}', ch, t=(wx(px), wy(py) - 1.4, 0.1 * (i % 3))))

    blocks = ('BlockTop', 'BlockLeft', 'BlockRight')

    def idle(t):
        out = {'Debris': {'r': (0, 25 * wave(t, 4.0), 0), 't': (0, 0.04 * wave(t, 2.0), 0)}}
        for i, (nm, *_rest) in enumerate(eyes):            # each eye glances around on its own rhythm
            out[nm] = {'r': (7 * wave(t, 4.0 / (1 + i % 2), i * 1.3), 12 * wave(t, 4.0 / (1 + (i + 1) % 2), i * 2.1), 0)}
        for i, nm in enumerate(blocks):                    # blocks grind slightly against the flesh
            out[nm] = {'t': (0, 0.015 * wave(t, 2.0, i * 1.9), 0), 'r': (0, 1.5 * wave(t, 4.0, i), 0)}
        out['Core'] = {'s': (1 + 0.012 * wave(t, 1.0), 1, 1 + 0.012 * wave(t, 1.0))}   # breathing
        return out

    def _ease(x):
        x = min(max(x, 0.0), 1.0)
        return x * x * (3 - 2 * x)

    def _ramp(t, a, b):
        return _ease((t - a) / (b - a))

    def charge_bolt(t):           # 1.0 s: every eye swells and stares, blocks shudder, then a kick back as it fires
        k = _ramp(t, 0.0, 0.7)
        fire = _ramp(t, 0.7, 0.78)
        rec = _ramp(t, 0.78, 1.0)
        kick = fire * (1 - rec)
        sw = 1 + 0.45 * k * (1 - fire) + 0.15 * kick
        out = {'Debris': {'r': (0, 120 * k, 0), 't': (0, 0.15 * k * (1 - rec), 0)}}
        for nm, *_rest in eyes:
            out[nm] = {'s': (sw, sw, sw)}
        for i, nm in enumerate(blocks):
            j = 0.05 * k * (1 - fire)
            out[nm] = {'t': (j * wave(t, 0.06, i), j * wave(t, 0.08, i + 1), 0.08 * kick)}
        out['Core'] = {'r': (-8 * k * (1 - fire) + 14 * kick, 0, 0), 's': (1 + 0.04 * k * (1 - fire), 1 - 0.05 * kick, 1 + 0.04 * k * (1 - fire))}
        return out

    def laser(t):                 # 2.4 s: leans back, the top eye swells huge, holds the beam with a rumble, then settles
        aim = _ramp(t, 0.0, 1.1)
        beam = _ramp(t, 1.1, 1.2) * (1 - _ramp(t, 1.9, 2.2))
        rel = _ramp(t, 1.9, 2.4)
        out = {'Debris': {'r': (0, 200 * t, 0), 't': (0, 0.25 * aim * (1 - rel), 0)}}
        big = 1 + 0.8 * aim * (1 - rel) + 0.12 * beam * wave(t, 0.1)
        out['Eye0'] = {'s': (big, big, big * (1 + 0.3 * beam))}
        for nm, *_rest in eyes[1:]:
            sq = 1 - 0.6 * aim * (1 - rel)            # the other eyes squint shut while the top one charges
            out[nm] = {'s': (1, sq, 1)}
        rumble = 0.02 * beam
        for i, nm in enumerate(blocks):
            out[nm] = {'t': (rumble * wave(t, 0.05, i), rumble * wave(t, 0.07, i + 2), 0), 'r': (0, 0, 3 * aim * (1 - rel) * (1, -1, 1)[i])}
        out['Core'] = {'r': (-12 * aim * (1 - rel) + 4 * beam, 0, 0)}
        return out

    def shockwave(t):             # 1.3 s: lifts off the ground and spreads its blocks, then slams down (the ring goes out on impact)
        up = _ramp(t, 0.0, 0.7)
        slam = _ramp(t, 0.78, 0.86)
        rec = _ramp(t, 0.95, 1.3)
        h = 0.7 * up * (1 - slam)
        squash = slam * (1 - rec)
        out = {'Core': {'t': (0, h, 0), 's': (1 + 0.12 * squash, 1 - 0.18 * squash + 0.05 * up * (1 - slam), 1 + 0.12 * squash),
                        'r': (6 * up * (1 - slam), 0, 0)}}
        spread = up * (1 - slam)
        for i, (nm, d) in enumerate(zip(blocks, ((0, 0.12, 0), (-0.14, 0.04, 0), (0.14, 0.04, 0)))):
            out[nm] = {'t': (d[0] * spread, d[1] * spread - 0.04 * squash, 0), 'r': ((8, -10, 10)[i] * spread, 0, (0, 12, -12)[i] * spread)}
        for nm, *_rest in eyes:
            s = 1 + 0.2 * up * (1 - slam) - 0.2 * squash
            out[nm] = {'s': (s, s, s)}
        out['Debris'] = {'t': (0, 0.4 * spread, 0), 'r': (0, 90 * t, 0)}
        return out

    def stunned(t):               # 2.0 s loop: blocks sag and wobble, eyes roll and droop half shut
        out = {'Core': {'r': (4 * wave(t, 2.0), 0, 7 * wave(t, 2.0, 1.2)), 's': (1.02, 0.95, 1.02)}}
        for i, nm in enumerate(blocks):
            out[nm] = {'t': (0.03 * wave(t, 1.0, i), -0.05, 0), 'r': (0, 0, (8, 14, -14)[i] + 5 * wave(t, 1.0, i * 2))}
        for i, (nm, *_rest) in enumerate(eyes):
            out[nm] = {'s': (1, 0.45, 1), 'r': (25 * wave(t, 1.0, i), 40 * wave(t, 2.0, i * 1.7), 0)}
        out['Debris'] = {'t': (0, -0.25, 0), 'r': (0, 15 * wave(t, 2.0), 0)}
        return out

    # Death (Drayton, Dec 20 2026: toppling the tower was arcadey and silly; then "should be scarier with more
    # crumbling of individual blocks"). It convulses and every eye snaps open and stares; then the blocks crumble a
    # shard at a time, top first, each one trembling loose before it drops and tumbles to the floor, while the bared
    # flesh core spasms and the eyes roll; last the core slumps and the eyes gutter shut. The game then crumbles what
    # is left into sand (EnemyModel death_end "sand"). The heavy version (a finisher or Flawless kill) blasts the
    # shards outward at once. +Z faces the player.
    axis = np.array([wx(765), 0.0, -0.08])                 # the flesh column's centre line
    order = sorted(range(len(shards)), key=lambda i: -(shards[i][2][1] + 0.6 * np.linalg.norm((shards[i][2] - axis)[[0, 2]])))
    G = 9.8

    def die_with(heavy):
        srng = np.random.default_rng(90 if heavy else 91)
        plan = {}
        for rank, i in enumerate(order):
            blk, sn, sc, ssz = shards[i]
            out_ = (sc - axis) * np.array([1, 0, 1])
            out_ = out_ / max(np.linalg.norm(out_), 1e-6)
            side = np.array([-out_[2], 0, out_[0]]) * srng.uniform(-0.3, 0.3)
            if heavy:
                t0 = 0.04 + 0.12 * rank / len(order) + srng.uniform(0, 0.04)
                push = srng.uniform(0.5, 1.5)
                up = srng.uniform(1.0, 3.0)                # thrown: an upward kick (m/s)
                spin = srng.uniform(-420, 420, 3)
            else:
                t0 = 0.45 + 1.45 * rank / len(order) + srng.uniform(-0.06, 0.06)
                push = srng.uniform(0.12, 0.45)
                up = srng.uniform(0.0, 0.5)
                spin = srng.uniform(-160, 160, 3)
            rest_y = min(ssz) / 2 - 0.01
            h = sc[1] - rest_y
            tf = (up + math.sqrt(up * up + 2 * G * max(h, 0.0))) / G       # time to the floor
            plan[sn] = (blk, t0, tf, h, up, (out_ + side) * push, spin)

        def fn(t):
            out = {}
            jolt = 1 - _ramp(t, 0.0, 0.4)
            shiver = 0.03 * math.sin(t * 83) * jolt
            slump = _ramp(t, *((0.25, 0.9) if heavy else (1.7, 2.35)))
            # the bared core: irregular heaving spasms while it's being stripped, then it slumps
            spasm = 0.0 if heavy else (0.05 * max(math.sin(t * 9.0), 0) ** 3 + 0.03 * max(math.sin(t * 14.0 + 1), 0) ** 4) \
                * _ramp(t, 0.5, 0.8) * (1 - slump)
            sy = 1 - 0.62 * slump
            out['Core'] = {'t': (shiver, 0, 0.5 * shiver), 'r': (0, 0, 2 * slump)}
            out['CoreMesh'] = {'s': (1 + 0.25 * slump + spasm, sy - 0.5 * spasm, 1 + 0.25 * slump + spasm)}
            for nm in blocks:
                out[nm] = {'t': (0.01 * math.sin(t * 61 + len(nm)) * jolt, 0, 0), 'r': (0, 0, 0)}
            for sn, (blk, t0, tf, h, up, drift, spin) in plan.items():
                if t < t0:                                  # cracking loose: a tremble that grows
                    tr = 0.0 if heavy else 0.012 * _ramp(t, t0 - 0.3, t0)
                    out[sn] = {'t': (tr * math.sin(t * 97 + t0 * 50), tr * math.sin(t * 71 + t0 * 30), 0), 'r': (0, 0, 0)}
                    continue
                u = t - t0
                if u < tf:
                    k = u / tf
                    dy = up * u - 0.5 * G * u * u
                    d = drift * k
                    r = spin * k
                else:                                        # down: one small bounce, then still
                    b = min((u - tf) / 0.2, 1.0)
                    dy = -h + 0.04 * math.sin(math.pi * b) * (0.4 if not heavy else 1.0)
                    d = drift * (1 + 0.1 * b)
                    r = spin * (1 + 0.05 * b)
                out[sn] = {'t': (d[0], max(dy, -h), d[2]), 'r': tuple(r)}
            for i, (nm, *_rest) in enumerate(eyes):
                c, r = eye_at[nm]
                # wide open and staring, then rolling wildly as it's stripped, then guttering shut
                stare = _ramp(t, 0.0, 0.12) * (1 - _ramp(t, 0.35, 0.6))
                shut = _ramp(t, *((0.3, 0.7) if heavy else (1.8, 2.3)))
                flick = 0.5 + 0.5 * math.cos(t * (38 + 9 * i))
                open_ = (1 + 0.35 * stare) * (1 - shut) * (1 if shut <= 0 else 0.6 + 0.4 * flick) + 0.08 * shut
                roll = (1 - stare) * (1 - shut) * _ramp(t, 0.3, 0.6)
                rx = 40 * roll * math.sin(t * (5.3 + i)) + 35 * shut
                ry_ = 55 * roll * math.sin(t * (3.7 + 1.3 * i) + i)
                # the top eye sat in the top block: with the block gone it sags down onto the flesh
                sag = 0.28 * _ramp(t, *((0.15, 0.35) if heavy else (0.95, 1.3))) if i == 0 else 0.0
                out[nm] = {'t': (0, -(c[1] - r * 0.6) * (1 - sy) * 0.9 - sag, 0.05 * slump),
                           's': (1 + 0.2 * stare, max(open_, 0.08), 1 + 0.2 * stare), 'r': (rx, ry_, 0)}
            for i, y in enumerate(chip_y):
                d = min(max(t / (0.25 + 0.06 * i) if heavy else (t - 0.05 * i) / 0.5, 0.0), 1.0)
                fly = (0.5 + 0.2 * i) * d if heavy else 0.0
                ang = i * 1.9
                out[f'Chip{i}'] = {'t': (math.cos(ang) * fly, -(y - 0.03) * d * d, math.sin(ang) * fly),
                                   'r': (200 * d, 90 * d, 0)}
            out['Debris'] = {'r': (0, 0, 0)}
            return out
        return fn

    return root, [Anim('idle', 4.0, idle), Anim('charge_bolt', 1.0, charge_bolt), Anim('laser', 2.4, laser),
                  Anim('shockwave', 1.3, shockwave), Anim('stunned', 2.0, stunned),
                  Anim('die', 2.6, die_with(False), fps=30), Anim('die_heavy', 1.4, die_with(True), fps=30)]


# ===================================================================== Dune Burrower (v1: from the sprite)
def dune_burrower_v1():
    plate_rows = ['#b2a182', '#91836d', '#815631', '#815631', '#815631', '#815631', '#604630', '#604630',
                  '#4c2e21', '#4c2e21', '#2a1810', '#0d0809']
    a = band_tile(plate_rows, 32, 5, speck={'#815631': '#604630', '#604630': '#4c2e21'})
    rng = np.random.default_rng(6)
    for x in rng.choice(32, 5, replace=False):          # plate seams
        a[2:10, x] = hexc('#4c2e21')
    plate = Material('burrower_plate', to_img(a))
    crown = Material('burrower_crown', to_img(paint_noise(16, 16, ['#7a3a22', '#5a2a1a', '#a0522d', '#3a1a10'], [55, 25, 12, 8], 8)))
    maw = Material('burrower_maw', to_img(paint_noise(8, 8, ['#6a1018', '#3a0a10', '#8a1a22'], [50, 35, 15], 2)), rough=0.5)
    throat = Material('burrower_throat', flat('#1a0508'), rough=1.0)
    tooth = Material('burrower_tooth', flat('#e8e0d0'), rough=0.6)
    bone = Material('burrower_bone', to_img(paint_noise(8, 8, ['#b2a182', '#91836d', '#d0c4a8'], [55, 30, 15], 3)))
    limb = Material('burrower_limb', to_img(paint_noise(8, 8, ['#815631', '#604630', '#4c2e21'], [50, 35, 15], 4)))
    rubble = Material('burrower_rubble', stone_tile('#564d59', '#3c3d4d', '#737184', '#89777f', 13, cracks=1))

    root = Node('DuneBurrower')
    rm = Mesh('Rubble', OUTLINE)
    for i, (x, z, r) in enumerate([(-0.55, 0.2, 0.2), (0.5, 0.3, 0.24), (0.2, -0.5, 0.18), (-0.35, -0.4, 0.15),
                                   (0.05, 0.55, 0.12), (0.6, -0.15, 0.12)]):
        rm.rock(rubble, r, 60 + i, T(x, r * 0.35, z))
    # a low crater ring of sand-stone around the hole
    rm.lathe(rubble, [(0.62, 0.0), (0.5, 0.12), (0.4, 0.06)], 9, cap_bottom=False, cap_top=False)
    root.add(Node('Rubble', rm))

    SEG_H = 12 / PX_PER_M          # one plate texture tall (0.3 m)
    radii = [0.36, 0.35, 0.34, 0.32, 0.31, 0.29]
    parent = root
    segs = []
    for i, r in enumerate(radii):
        sm = Mesh(f'Seg{i}', OUTLINE)
        # each plate flares at the top so the segments read as overlapping rings
        sm.lathe(plate, [(r * 0.86, 0.0), (r * 0.95, SEG_H * 0.55), (r * 1.06, SEG_H * 0.9), (r * 0.9, SEG_H)], 7,
                 cap_bottom=i == 0, cap_top=False, m=Ry(i * 23))
        node = Node(f'Seg{i}', sm, t=(0, -0.12 if i == 0 else SEG_H * 0.92, 0), r=(-4 if i else -6, 0, 3 if i % 2 else -2))
        parent.add(node); parent = node; segs.append(node)
        if i in (1, 3):                 # pairs of jointed claws
            for side in (-1, 1):
                lm = Mesh(f'Claw{i}{"LR"[side > 0]}', OUTLINE * 0.7)
                lm.tube(limb, [[0, 0, 0], [side * 0.22, 0.12, 0.02], [side * 0.36, 0.02, 0.06], [side * 0.46, 0.12, 0.08]],
                        [0.055, 0.045, 0.035, 0.0], 4)
                lm.tube(limb, [[side * 0.36, 0.02, 0.06], [side * 0.43, -0.06, 0.1]], [0.03, 0.0], 4)
                node.add(Node(f'Claw{i}{"LR"[side > 0]}', lm, t=(side * r * 0.85, SEG_H * 0.5, 0.02)))

    head = Node('Head', t=(0, SEG_H * 0.95, 0.04), r=(28, 0, 0))
    parent.add(head)
    hm = Mesh('HeadMesh', OUTLINE)
    hm.ellipsoid(crown, 0.3, 0.28, 0.26, segs=8, rings=5, m=T(0, 0.22, -0.02))
    # crown of five big spikes, fanned behind the mouth like the sprite's frill
    for k, (ang, ln) in enumerate([(90, 0.55), (35, 0.42), (145, 0.42), (-5, 0.32), (185, 0.32)]):
        a = math.radians(ang)
        d = np.array([math.cos(a), math.sin(a), -0.55]); d /= np.linalg.norm(d)
        base_c = np.array([0, 0.24, -0.05]) + d * 0.18
        side_ = np.cross(d, [0, 0, 1.0]); side_ /= np.linalg.norm(side_)
        thick = np.cross(d, side_)
        tip = base_c + d * ln
        b = [base_c + side_ * 0.12, base_c + thick * 0.05, base_c - side_ * 0.12, base_c - thick * 0.05]
        for q in range(4):
            hm.ptri(crown, b[q], b[(q + 1) % 4], tip)
    head.add(Node('HeadMesh', hm))

    mouth = Node('Maw', t=(0, 0.22, 0.2))
    head.add(mouth)
    mm = Mesh('MawMesh', OUTLINE * 0.6)
    mm.lathe(maw, [(0.21, 0.0), (0.2, 0.07), (0.15, 0.09)], 8, m=Rx(90), cap_bottom=False, cap_top=False)
    mm.lathe(throat, [(0.155, 0.085), (0.0, 0.02)], 8, m=Rx(90), cap_bottom=False, cap_top=False)
    for k in range(10):               # a ring of teeth pointing into the throat
        a = TAU * k / 10
        u = np.array([math.cos(a), math.sin(a), 0.0])
        base_c = u * 0.165 + np.array([0, 0, 0.085])
        tip = u * 0.07 + np.array([0, 0, 0.06])
        t1 = np.cross(u, [0, 0, 1.0]) * 0.035
        mm.ptri(tooth, base_c + t1, base_c - t1, tip)
        mm.ptri(tooth, base_c - t1, base_c + t1 + [0, 0, -0.02], tip)
    mouth.add(Node('MawMesh', mm))

    for side in (-1, 1):              # pale mandible arms that hug the mouth
        mn = Mesh(f'Mandible{"LR"[side > 0]}', OUTLINE * 0.7)
        mn.tube(bone, [[0, 0, 0], [side * 0.1, -0.12, 0.1], [side * 0.06, -0.3, 0.2], [side * -0.04, -0.36, 0.28]],
                [0.045, 0.04, 0.03, 0.0], 4)
        head.add(Node(f'Mandible{"LR"[side > 0]}', mn, t=(side * 0.24, 0.16, 0.12)))

    def idle(t):
        out = {}
        for i in range(len(radii)):
            out[f'Seg{i}'] = {'r': (2.5 * wave(t, 1.6, -i * 0.7), 0, 5 * wave(t, 1.6, -i * 0.6))}
        out['Head'] = {'r': (3 * wave(t, 1.6, -4.5), 8 * wave(t, 3.2), 0)}
        out['Maw'] = {'s': (1 + 0.06 * wave(t, 0.8),) * 3}
        for side in 'LR':
            out[f'Mandible{side}'] = {'r': (0, 0, (8 if side == 'L' else -8) * wave(t, 0.8))}
        return out

    def bite(t):                      # 0.8 s: rear back with the mouth wide, then snap forward
        out = {}
        if t < 0.45:
            k = t / 0.45; lean, open_ = -6 * k, 1 + 0.45 * k
        else:
            k = min((t - 0.45) / 0.15, 1.0); back = max(0.0, (t - 0.6) / 0.2)
            lean, open_ = -6 + 16 * k - 10 * back, 1.45 - 0.75 * k + 0.3 * back
        for i in range(len(radii)):
            out[f'Seg{i}'] = {'r': (lean * (0.4 + 0.15 * i), 0, 0)}
        out['Maw'] = {'s': (open_, open_, 1)}
        for side in 'LR':
            out[f'Mandible{side}'] = {'r': (0, 0, (1 if side == 'L' else -1) * 25 * (open_ - 1))}
        return out

    return root, [Anim('idle', 3.2, idle), Anim('bite', 0.8, bite)]


# ===================================================================== Dune Burrower (v2: textured from the concept art)
def _tube_rings(path, radii, sides):
    """Rings of a tube along a polyline, with one continuous (parallel-transported) frame."""
    path = np.asarray(path, float); n = len(path)
    t = np.gradient(path, axis=0); t /= np.linalg.norm(t, axis=1)[:, None]
    u = np.cross(t[0], [0, 0, 1.0]) if abs(t[0][2]) < 0.9 else np.cross(t[0], [0, 1.0, 0])
    u /= np.linalg.norm(u)
    rings, L = [], [0.0]
    for i in range(n):
        if i:
            L.append(L[-1] + np.linalg.norm(path[i] - path[i - 1]))
            u = u - t[i] * np.dot(u, t[i]); u /= np.linalg.norm(u)
        v = np.cross(t[i], u)
        rings.append([path[i] + radii[i] * (math.cos(a) * u + math.sin(a) * v)
                      for a in np.linspace(0, TAU, sides, endpoint=False)])
    return rings, L


def _tube_into(meshes, seg_of, mat, path, radii, sides=10, cap_start=True, cap_end=True):
    """Build a tube; segment i (path[i] -> path[i+1]) goes into meshes[seg_of(i)]."""
    rings, L = _tube_rings(path, radii, sides)
    circ = TAU * max(radii)
    for i in range(len(path) - 1):
        targets = [seg_of(i)]
        if i + 1 < len(path) - 1 and seg_of(i + 1) != seg_of(i):
            targets.append(seg_of(i + 1))      # the last span before a joint is copied into the next piece, so bends don't crack
        v0, v1 = -L[i] * PX_PER_M / mat.th, -L[i + 1] * PX_PER_M / mat.th
        for m in (meshes[k] for k in targets):
            for s in range(sides):
                s2 = (s + 1) % sides
                u0 = s / sides * circ * PX_PER_M / mat.tw; u1 = (s + 1) / sides * circ * PX_PER_M / mat.tw
                m.quad(mat, rings[i][s], rings[i][s2], rings[i + 1][s2], rings[i + 1][s], (u0, v0), (u1, v0), (u1, v1), (u0, v1))
    if cap_start:
        c = np.asarray(path[0], float)
        for s in range(sides):
            meshes[seg_of(0)].ptri(mat, c, rings[0][(s + 1) % sides], rings[0][s])
    if cap_end:
        c = np.asarray(path[-1], float)
        for s in range(sides):
            meshes[seg_of(len(path) - 2)].ptri(mat, c, rings[-1][s], rings[-1][(s + 1) % sides])


def _smooth(pts, n=4):
    """Catmull-Rom through control points, n samples per span."""
    pts = np.asarray(pts, float)
    P = np.vstack([pts[0] * 2 - pts[1], pts, pts[-1] * 2 - pts[-2]])
    out = []
    for i in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[i - 1], P[i], P[i + 1], P[i + 2]
        for k in range(n):
            s = k / n
            out.append(0.5 * ((2 * p1) + (-p0 + p2) * s + (2 * p0 - 5 * p1 + 4 * p2 - p3) * s * s + (-p0 + 3 * p1 - 3 * p2 + p3) * s ** 3))
    out.append(pts[-1])
    return np.array(out)


def dune_burrower_v2():
    """A huge coiled worm, built along the body line of the concept art and textured with the art.
    The art is a side view: the model's +Z side is that view (the head points to -X)."""
    here = os.path.dirname(os.path.abspath(__file__))
    A = ArtProjector(os.path.join(here, 'art', 'dune_burrower_concept.png'), px_per_m=240.0, cx=800.0, ground=660.0,
                     pitch=6.0, crop=(60, 20, 1500, 720), down=4)
    hide = A.material
    body_t = Material('burrower_body', A.tile((940, 600, 1004, 640)))
    dark_t = Material('burrower_dark', A.tile((1000, 380, 1100, 460)))
    for m_ in (body_t, dark_t):                  # tiles keep the art's own density (60 texels/m), not the default 40
        m_.tw, m_.th = m_.tw * PX_PER_M / (A.k / A.down), m_.th * PX_PER_M / (A.k / A.down)
    hook_t = Material('burrower_hook', A.tile((440, 160, 470, 260)))
    shadow = Material('burrower_shadow', to_img(paint_noise(8, 8, ['#3a2e3e', '#2e2434', '#4a3a48'], [60, 25, 15], 61)), rough=1.0)
    W = A.w
    R = lambda px: px / A.k                     # art pixels -> metres

    # ---- the long body: tail, along the ground in front, up the right side, over the top and back down
    body_ctrl = [(170, 606, 0.2, 4), (230, 614, 0.25, 9), (320, 626, 0.3, 20), (420, 622, 0.38, 30), (520, 614, 0.45, 48),
                 (650, 598, 0.5, 64), (800, 598, 0.5, 66), (950, 598, 0.5, 66), (1100, 596, 0.48, 64), (1250, 584, 0.38, 62),
                 (1318, 530, 0.2, 66), (1325, 450, -0.05, 64), (1300, 360, -0.32, 66), (1240, 290, -0.56, 68),
                 (1150, 268, -0.72, 66), (1060, 270, -0.8, 64), (975, 295, -0.8, 62), (915, 350, -0.72, 60),
                 (880, 440, -0.65, 58), (865, 560, -0.6, 58), (860, 662, -0.6, 58)]
    pts = _smooth([W(px, py, z) for px, py, z, _ in body_ctrl], 3)
    rad = np.interp(np.linspace(0, len(body_ctrl) - 1, len(pts)), range(len(body_ctrl)), [R(r) for *_, r in body_ctrl])
    body = Mesh('Body')
    _tube_into([body], lambda i: 0, body_t, pts, rad, sides=12, cap_start=False)
    # an inner turn of the coil (fills the dark ring in the art) and the hump behind the neck
    cen = np.array([1070.0, 420.0])
    ring_ctrl = []
    for k, ang in enumerate(np.linspace(-80, 250, 12)):
        a_ = math.radians(ang)
        ring_ctrl.append((cen[0] + math.cos(a_) * 105, cen[1] - math.sin(a_) * 105, -1.15 + 0.1 * math.sin(a_), 62))
    ring_ctrl = [(1110, 662, -1.15, 62)] + ring_ctrl + [(985, 662, -1.2, 62)]
    rp = _smooth([W(px, py, z) for px, py, z, _ in ring_ctrl], 3)
    _tube_into([body], lambda i: 0, body_t, rp, np.full(len(rp), R(62)), sides=10, cap_start=False, cap_end=False)
    body.ellipsoid(body_t, R(130), R(110), 0.45, segs=10, rings=5, m=T(*W(645, 590, -0.1)))
    body.slab(dark_t, [(math.cos(a_) * R(70), math.sin(a_) * R(70)) for a_ in np.linspace(0, TAU, 10, endpoint=False)], 0.0,
              T(*W(1070, 420, -1.25)), back=True, front_uv='planar', side_mat=body_t)
    # shadow puddle under it all, like the art's dark smear
    for x0, x1, zc, dz in ((300, 1460, 0.45, 0.12), (700, 1380, -0.3, 0.4)):
        p0, p1 = W(x0, 660), W(x1, 660)
        n = 12
        ring = [((p0[0] + p1[0]) / 2 + math.cos(a) * (p1[0] - p0[0]) / 2, (math.sin(a) * dz)) for a in np.linspace(0, TAU, n, endpoint=False)]
        body.slab(shadow, ring, 0.0, M(T(0, 0.008, zc), Rx(-90)), back=False, front_uv='planar')

    # ---- the neck: rises out of the hump left of centre, arches over to the left, head hangs down
    neck_ctrl = [(610, 655, 0.15, 70), (660, 560, 0.12, 96), (740, 470, 0.08, 92), (800, 360, 0.05, 90), (795, 250, 0.05, 90),
                 (765, 165, 0.05, 90), (715, 110, 0.05, 90), (645, 85, 0.05, 90), (570, 97, 0.1, 90), (512, 135, 0.3, 90),
                 (490, 165, 0.55, 90)]
    npts = _smooth([W(px, py, z) for px, py, z, _ in neck_ctrl], 3)
    nrad = np.interp(np.linspace(0, len(neck_ctrl) - 1, len(npts)), range(len(neck_ctrl)), [R(r) for *_, r in neck_ctrl])
    # joints: which control point each moving piece starts at
    joints = [('Neck0', 2), ('Neck1', 4), ('Neck2', 6), ('Head', 8)]
    piece_meshes = [Mesh('NeckBase')] + [Mesh(nm) for nm, _ in joints]
    starts = [0] + [ci * 3 for _, ci in joints]

    def seg_of(i):
        k = 0
        for j, s in enumerate(starts):
            if i >= s:
                k = j
        return k
    _tube_into(piece_meshes, seg_of, body_t, npts, nrad, sides=12, cap_start=False, cap_end=False)

    # mouth: a dark disc closing the head end
    head_end = npts[-1]

    # ---- hooks around the mouth, traced from the three hooked mandibles in the art
    hooks = [('HookL', [(488, 150, 0.12), (458, 190, 0.13), (448, 240, 0.13), (455, 292, 0.12), (480, 322, 0.1), (498, 318, 0.09)], 20),
             ('HookM', [(520, 165, 0.02), (520, 225, 0.03), (545, 278, 0.04), (590, 298, 0.04), (635, 288, 0.03), (660, 250, 0.02), (668, 215, 0.0)], 18),
             ('HookR', [(600, 150, -0.12), (660, 168, -0.14), (690, 215, -0.15), (688, 265, -0.14), (665, 300, -0.12), (640, 310, -0.1)], 16)]
    hook_meshes = []
    for nm, ctrl, r0 in hooks:
        hp = _smooth([W(*c) for c in ctrl], 3)
        hr = np.linspace(R(r0), R(5), len(hp))
        hm = Mesh(nm)
        _tube_into([hm], lambda i: 0, hook_t, hp, hr, sides=6, cap_end=False)
        hook_meshes.append((nm, hm, hp[0]))

    # ---- blood hanging from the hooks (thin strands, as painted)
    drips = Mesh('Drips')
    for px, y0, y1, wpx, z in ((487, 318, 525, 6, 0.15), (548, 300, 432, 5, 0.04), (604, 300, 342, 4, 0.03), (628, 298, 335, 4, 0.03),
                               (700, 190, 272, 4, -0.05), (590, 160, 215, 4, 0.03), (470, 300, 400, 5, 0.17)):
        a, b = W(px, y0, z), W(px, y1, z)
        drips.box(body_t, (R(wpx), a[1] - b[1], 0.02), T(a[0], (a[1] + b[1]) / 2, z))

    # ---- project the art onto everything at once (so hidden parts know they're hidden)
    origins = {'Neck0': npts[starts[1]], 'Neck1': npts[starts[2]], 'Neck2': npts[starts[3]], 'Head': npts[starts[4]]}
    parts = [(body, (0, 0, 0), {shadow}), (piece_meshes[0], (0, 0, 0), set())]
    for (nm, _), pm in zip(joints, piece_meshes[1:]):
        parts.append((pm, origins[nm], set()))
    # (the hooks and drips are added after the maw, growing out of its lip)
    done = A.project(parts)

    # ---- make it shorter: squeeze the tail and pull the coil in toward the neck. This runs after the
    # projection, so the art stays stuck to the same parts of the body.
    x_tail, x_coil = A.wx(560), A.wx(870)

    def squeeze(x):
        if x < x_tail:
            return x_tail + (x - x_tail) * 0.4
        if x > x_coil:
            return x_coil + (x - x_coil) * 0.68
        return x
    for mat, g in done[0].groups.items():
        g[0] = [np.array([squeeze(p[0]), p[1], p[2]]) for p in g[0]]

    # ---- the maw: a big round lamprey mouth on the head end, rings of teeth spiralling into a red throat
    lip_m = Material('burrower_lip', to_img(paint_noise(8, 8, ['#8a3a2a', '#6a2a22', '#a8503a', '#4a1a18'], [45, 30, 15, 10], 71)), rough=0.6)
    gullet_m = Material('burrower_gullet', to_img(paint_noise(8, 8, ['#4a1010', '#2a0808', '#6a1818'], [45, 40, 15], 72)),
                        emissive=(0.3, 0.03, 0.02), emissive_tex=True, rough=0.4)
    tooth_m = Material('burrower_teeth', to_img(paint_noise(4, 4, ['#d8c8a8', '#bfae8c', '#e8dcc0'], [50, 30, 20], 73)), rough=0.5)
    end_dir = npts[-1] - npts[-2]; end_dir /= np.linalg.norm(end_dir)
    yv = end_dir                                     # the mouth faces straight out of the end of the neck
    xv = np.cross([0, 0, 1.0], yv); xv /= np.linalg.norm(xv); zv = np.cross(xv, yv)
    maw_rot = np.c_[xv, yv, zv]                            # local +Y = the way the mouth faces
    maw_pos = npts[-1]
    re = R(90)                                             # the neck's radius at the end
    # the neck's own skin carries on and flares into the lip, then rolls over into the mouth
    lip = Mesh('MawLip', OUTLINE)
    lip.lathe(body_t, [(re * 0.99, -0.14), (re * 1.0, -0.04), (re * 1.06, 0.04), (re * 1.12, 0.1)], 12, cap_bottom=False, cap_top=False)
    lip.lathe(lip_m, [(re * 1.12, 0.1), (re * 1.1, 0.145), (re * 1.0, 0.165), (re * 0.9, 0.15)], 12, cap_bottom=False, cap_top=False)
    throat = Mesh('Throat')
    throat.lathe(gullet_m, [(re * 0.92, 0.152), (re * 0.72, 0.06), (re * 0.45, -0.06), (re * 0.18, -0.16), (0.001, -0.2)], 12,
                 cap_bottom=False, cap_top=False)
    rings = []
    for ri, (rr, yy, n_, ln) in enumerate(((re * 0.86, 0.14, 16, 0.1), (re * 0.64, 0.05, 13, 0.085), (re * 0.42, -0.04, 10, 0.07))):
        tm = Mesh(f'Teeth{ri}')
        for k in range(n_):
            a0 = TAU * (k + 0.5 * ri) / n_
            u = np.array([math.cos(a0), 0, math.sin(a0)]); side = np.array([-u[2], 0, u[0]])
            b = u * rr + [0, yy, 0]
            tip = u * (rr - ln) + [0, yy + ln * 0.6, 0]
            w_ = TAU * rr / n_ * 0.42
            b1, b2, b3 = b + side * w_, b - side * w_, b - u * 0.02 - [0, 0.03, 0]
            tm.ptri(tooth_m, b1, b2, tip); tm.ptri(tooth_m, b2, b3, tip); tm.ptri(tooth_m, b3, b1, tip)
        rings.append(tm)

    root = Node('DuneBurrower')
    root.add(Node('Body', done[0]))
    base = Node('NeckBase', done[1]); root.add(base)
    parent, prev_o = base, np.zeros(3)
    nodes = {}
    for k, (nm, _) in enumerate(joints):
        o = origins[nm]
        nd = Node(nm, done[2 + k], t=o - prev_o)
        parent.add(nd); nodes[nm] = nd
        parent, prev_o = nd, o
    head = nodes['Head']
    maw = Node('Maw', lip, t=maw_pos - origins['Head'])
    maw.r = mat_to_quat(maw_rot)
    head.add(maw)
    gape_n = Node('Gape', throat)                 # only the inside opens and closes; the lip stays on the neck
    maw.add(gape_n)
    for ri, tm in enumerate(rings):
        gape_n.add(Node(f'Teeth{ri}', tm))
    # three hooked mandibles growing out of the lip's lower edge, curving out, forward and back in
    blood = Material('burrower_blood', to_img(paint_noise(4, 8, ['#8a1a1e', '#6a1218', '#b02a26'], [50, 35, 15], 74)), rough=0.3)
    for (nm, *_r), ang, ln in zip(hooks, (35, 90, 145), (1.0, 1.15, 1.0)):
        a_ = math.radians(ang)
        u = np.array([math.cos(a_), 0, math.sin(a_)])
        root_p = u * re * 1.08 + [0, 0.1, 0]
        hm = Mesh(nm, OUTLINE * 0.6)
        ctrl = [np.zeros(3), u * 0.12 * ln + [0, 0.1 * ln, 0], u * 0.18 * ln + [0, 0.26 * ln, 0],
                u * 0.1 * ln + [0, 0.4 * ln, 0], u * -0.02 * ln + [0, 0.42 * ln, 0]]
        hp = _smooth(ctrl, 3)
        _tube_into([hm], lambda i: 0, hook_t, hp, np.linspace(0.06, 0.012, len(hp)), sides=6, cap_end=False)
        tip = hp[-1]
        hm.box(blood, (0.018, 0.012, 0.018), T(*(tip + [0, -0.006, 0])))
        maw.add(Node(nm, hm, t=root_p))

    neck = [nm for nm, _ in joints]

    def idle(t):                    # 4 s: the neck sways and breathes, the hooks flex
        out = {}
        for i, nm in enumerate(neck):
            out[nm] = {'r': (2.5 * wave(t, 4.0, -i * 0.6), 3 * wave(t, 4.0, -i * 0.5 + 1), 2.5 * wave(t, 2.0, -i * 0.7))}
        for i, (nm, *_r) in enumerate(hooks):
            out[nm] = {'r': (0, 0, 7 * wave(t, 1.0, i * 1.1))}
        out['Body'] = {'s': (1, 1 + 0.015 * wave(t, 2.0), 1 + 0.015 * wave(t, 2.0))}
        out['Gape'] = {'s': (1 + 0.05 * wave(t, 1.0), 1, 1 + 0.05 * wave(t, 1.0))}
        for ri in range(3):                         # the tooth rings grind round in opposite directions
            out[f'Teeth{ri}'] = {'r': (0, (1, -1, 1)[ri] * 90 * t / 4.0, 0)}
        return out

    def bite(t):                    # 0.8 s: rears up and back with the hooks spread, then slams down-forward (-X)
        if t < 0.45:
            k = t / 0.45; back, spread = k, k
        else:
            k = min((t - 0.45) / 0.12, 1.0); rec = max(0.0, (t - 0.6) / 0.2)
            back = 1 - 2.2 * k + 1.2 * rec; spread = 1 - 1.6 * k + 0.6 * rec
        out = {}
        for i, nm in enumerate(neck):
            out[nm] = {'r': (0, 0, -9 * back * (0.6 + 0.2 * i))}       # -Z roll lifts the head up and back
        for i, (nm, *_r) in enumerate(hooks):
            out[nm] = {'r': (0, 0, (1, -1, -1)[i] * 22 * spread)}
        gape = 1 + 0.12 * max(spread, -0.4)             # the throat and teeth gape on the wind-up and clamp on the hit
        out['Gape'] = {'s': (gape, 1, gape)}
        out['Maw'] = {'s': (1 + 0.08 * max(spread, 0), 1, 1 + 0.08 * max(spread, 0))}   # the lip stretches a little
        for ri in range(3):
            out[f'Teeth{ri}'] = {'r': (0, (1, -1, 1)[ri] * 120 * t, 0)}
        return out

    # ---- dirt that bursts up where the head goes in / comes out (hidden at rest)
    dirt_m = Material('burrower_dirt', to_img(paint_noise(8, 8, ['#6a4a3a', '#4a3428', '#8a6448', '#3a2820'], [45, 30, 15, 10], 75)))
    dm_ = Mesh('Dirt', OUTLINE * 0.6)
    rng = np.random.default_rng(76)
    for i in range(14):
        a_ = TAU * i / 14 + rng.uniform(-0.2, 0.2); d_ = rng.uniform(0.35, 0.75)
        dm_.rock(dirt_m, rng.uniform(0.08, 0.16), 400 + i, T(math.cos(a_) * d_, rng.uniform(0.0, 0.25), math.sin(a_) * d_), squash=0.8)
    dm_.lathe(dirt_m, [(0.85, 0.0), (0.6, 0.18), (0.4, 0.08)], 12, cap_bottom=False, cap_top=False)    # a raised rim
    dig = np.array([A.wx(470), 0.0, 0.35])
    root.add(Node('Dirt', dm_, t=dig, s=(0.001, 0.001, 0.001)))
    top = ('Body', 'NeckBase')
    ease = lambda x: x * x * (3 - 2 * x)

    def burrow(t):                  # 1.4 s: rears up, dives head first, the whole body pours into the ground
        out = {}
        up = ease(min(t / 0.3, 1.0))
        dive = ease(min(max(t - 0.25, 0.0) / 0.55, 1.0))
        sink = ease(min(max(t - 0.4, 0.0) / 1.0, 1.0))
        for i, nm in enumerate(neck):
            out[nm] = {'r': (0, 0, -8 * up * (1 - dive) + 22 * dive * (0.5 + 0.25 * i))}
        for nm in top:
            out[nm] = {'t': (0.25 * sink, -3.4 * sink, 0)}
        burst = min(max(t - 0.45, 0.0) / 0.25, 1.0)
        settle = max(t - 0.9, 0.0) / 0.5
        s_ = max(0.001, burst * (1 - 0.35 * min(settle, 1.0)))
        out['Dirt'] = {'s': (1000 * s_, 1000 * s_ * (1 + 0.6 * (1 - min(settle, 1.0))), 1000 * s_)}
        out['Gape'] = {'s': (1 - 0.3 * dive, 1, 1 - 0.3 * dive)}
        return out

    def erupt(t):                   # 1.0 s: dirt bursts, it shoots up out of the ground mouth-first and lands in its coil
        out = {}
        rise = ease(min(t / 0.55, 1.0))
        over = math.sin(math.pi * min(max(t - 0.45, 0.0) / 0.4, 1.0))
        for nm in top:
            out[nm] = {'t': (0.25 * (1 - rise), -3.4 * (1 - rise) + 0.25 * over, 0)}
        for i, nm in enumerate(neck):
            out[nm] = {'r': (0, 0, -14 * over * (0.5 + 0.2 * i) + 18 * (1 - rise))}
        burst = min(t / 0.15, 1.0); fade = max(t - 0.5, 0.0) / 0.5
        s_ = max(0.001, burst * (1 - min(fade, 1.0)))
        out['Dirt'] = {'s': (1000 * s_, 1000 * s_ * 1.5, 1000 * s_)}
        out['Gape'] = {'s': (1 + 0.15 * over, 1, 1 + 0.15 * over)}
        return out

    return root, [Anim('idle', 4.0, idle), Anim('bite', 0.8, bite), Anim('burrow', 1.4, burrow), Anim('erupt', 1.0, erupt)]


# ===================================================================== Scarab Swarmer
def sand_scarab():
    shell_rows = ['#141d13', '#225755', '#225755', '#2f6e6a', '#225755', '#141d13', '#672f21', '#a13a27',
                  '#c13b1c', '#a13a27', '#672f21', '#141d13']
    a = band_tile(shell_rows, 16, 21, speck={'#225755': '#141d13', '#a13a27': '#de5825'})
    shell = Material('scarab_shell', to_img(a), rough=0.45)
    thorax = Material('scarab_thorax', to_img(paint_noise(16, 16, ['#225755', '#141d13', '#2f6e6a', '#de5825'], [55, 25, 14, 6], 22)), rough=0.5)
    leg = Material('scarab_leg', to_img(paint_noise(8, 8, ['#141d13', '#225755', '#1e3a2a'], [50, 25, 25], 23)))
    horn_rows = ['#c13b1c', '#de5825', '#a13a27', '#de5825', '#f0a040', '#de5825']
    horn = Material('scarab_horn', to_img(band_tile(horn_rows, 8, 24)))
    wing = Material('scarab_wing', wing_tex(25), double=True)
    membrane = Material('scarab_membrane', membrane_tex(), double=True)
    eye = Material('scarab_eye', flat('#de5825'), emissive=(1.0, 0.45, 0.15), unlit=True)

    root = Node('SandScarab')
    body = Node('Body', t=(0, 0.85, 0))
    root.add(body)

    bm = Mesh('BodyMesh', OUTLINE)
    # abdomen: an egg along -Z, rings around its length so the shell rows become stripes
    bm.ellipsoid(shell, 0.3, 0.45, 0.24, segs=8, rings=6, m=M(T(0, 0.02, -0.2), Rx(90)))
    bm.ellipsoid(thorax, 0.19, 0.17, 0.16, segs=7, rings=4, m=T(0, 0.05, 0.15))
    bm.ellipsoid(thorax, 0.13, 0.11, 0.12, segs=6, rings=4, m=T(0, 0.02, 0.32))
    rng = np.random.default_rng(3)
    for k in range(7):                                  # spiny ridge on the back, like the sprite's bristles
        z = -0.42 + k * 0.1
        bm.tube(horn, [[0, 0.17 + 0.04 * math.sin(k), z], [rng.uniform(-0.03, 0.03), 0.27, z - 0.02]], [0.025, 0.0], 3)
    for side in (-1, 1):
        bm.ellipsoid(eye, 0.035, 0.035, 0.035, segs=5, rings=3, m=T(side * 0.09, 0.07, 0.42))
    body.add(Node('BodyMesh', bm))

    for side in (-1, 1):                                 # long curved horns / antennae
        hn = Mesh(f'Horn{"LR"[side > 0]}', OUTLINE * 0.6)
        pts = [[0, 0, 0], [side * 0.06, 0.1, 0.06], [side * 0.12, 0.22, 0.16], [side * 0.15, 0.28, 0.29],
               [side * 0.12, 0.25, 0.39], [side * 0.07, 0.17, 0.42]]
        hn.tube(horn, pts, [0.03, 0.027, 0.023, 0.018, 0.012, 0.0], 4)
        body.add(Node(f'Horn{"LR"[side > 0]}', hn, t=(side * 0.06, 0.08, 0.38)))

    for k, z in enumerate((0.22, 0.12, 0.02)):           # six legs, three per side
        for side in (-1, 1):
            nm = f'Leg{k}{"LR"[side > 0]}'
            lg = Mesh(nm, OUTLINE * 0.6)
            sp = (k - 1) * 0.12
            lg.tube(leg, [[0, 0, 0], [side * 0.2, 0.08, sp * 0.6], [side * 0.32, -0.22, sp], [side * 0.36, -0.42, sp * 1.3]],
                    [0.022, 0.019, 0.015, 0.0], 4)
            body.add(Node(nm, lg, t=(side * 0.12, -0.04, z)))

    # wings: a coloured upper pair and a grey membrane pair, hinged at the thorax
    for side in (-1, 1):
        for kind, mat, size, yaw in (('Wing', wing, (0.5, 0.95), 14), ('Membrane', membrane, (0.42, 0.85), 30)):
            nm = f'{kind}{"LR"[side > 0]}'
            wm = Mesh(nm)
            w_, l_ = size
            outline_pts = [(0, 0), (w_ * 0.5, -0.05), (w_, -l_ * 0.45), (w_ * 0.8, -l_), (w_ * 0.35, -l_ * 0.85), (0.02, -l_ * 0.3)]
            if side < 0:
                outline_pts = [(-x, y) for x, y in outline_pts][::-1]
            wm.slab(mat, outline_pts, 0.0, M(Rx(90)), back=False)      # lie flat, pointing back (-Z)
            hinge = Node(nm, wm, t=(side * 0.08, 0.16 + (0.02 if kind == 'Wing' else 0.0), 0.12),
                         r=(28, side * yaw, side * 30))
            body.add(hinge)

    def fly(t):                     # 0.5 s loop, wings beat 6 times
        out = {'Body': {'t': (0, 0.05 * wave(t, 0.5), 0), 'r': (3 * wave(t, 0.5, 1.0), 0, 2 * wave(t, 0.5, 2.0))}}
        for side, sg in (('L', -1), ('R', 1)):
            out[f'Wing{side}'] = {'r': (0, 0, sg * 40 * wave(t, 0.5 / 6))}
            out[f'Membrane{side}'] = {'r': (0, 0, sg * 50 * wave(t, 0.5 / 6, 0.8))}
            for k in range(3):
                out[f'Leg{k}{side}'] = {'r': (6 * wave(t, 0.5, k), 0, sg * 6 * wave(t, 0.5, k + 1))}
            out[f'Horn{side}'] = {'r': (4 * wave(t, 0.25, 0.5), 0, 0)}
        return out

    def dive_windup(t):            # 0.6 s: rears up nose-high, wings flare and buzz faster
        k = min(t / 0.6, 1.0)
        out = {'Body': {'t': (0, 0.25 * k, -0.15 * k), 'r': (-35 * k, 0, 0)}}
        for side, sg in (('L', -1), ('R', 1)):
            out[f'Wing{side}'] = {'r': (0, sg * 20 * k, sg * (35 * k + 25 * wave(t, 0.06)))}
            out[f'Membrane{side}'] = {'r': (0, sg * 25 * k, sg * (40 * k + 30 * wave(t, 0.06, 0.8)))}
            for i in range(3):
                out[f'Leg{i}{side}'] = {'r': (40 * k, 0, sg * 10 * k)}
            out[f'Horn{side}'] = {'r': (-15 * k, 0, 0)}
        return out

    return root, [Anim('fly', 0.5, fly, fps=48), Anim('dive_windup', 0.6, dive_windup, fps=48)]


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    from burrower_rig import dune_burrower          # v4: the rigged one (imports helpers from this file)
    from scarab_rig import sand_scarab as sand_scarab_art     # v2: from the concept art
    for name, fn in (('sand_sentry_v3', sand_sentry), ('sand_sentry_obelisk', sand_sentry_obelisk), ('dune_burrower', dune_burrower),
                     ('sand_scarab', sand_scarab_art), ('sand_scarab_v1', sand_scarab)):
        root, anims = fn()
        J = write_glb(os.path.join(out, name + '.glb'), root, anims,
                      outline_color=(0.1, 0.05, 0.08) if name == 'sand_sentry_v3' else (0.0, 0.0, 0.0),
                      **({'indexed': True, 'mip': True} if name == 'dune_burrower' else {}))
        tris = sum(J['accessors'][p['attributes']['POSITION']]['count'] for m in J['meshes'] for p in m['primitives']) // 3
        print(f'{name}.glb  nodes={len(J["nodes"])}  tris={tris} (incl. outline)  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
