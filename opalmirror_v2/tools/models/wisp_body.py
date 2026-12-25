"""The Crystal Wisp's model (Dec 21 2026): the Reliquary eye of `wisp_concepts.concept_a()`, refined. Drayton likes that
design better than the original drawing, so its parts, places and joint names stay; what changed is how they are made:

    - crystals are quartz: each facet is textured, glowing pink where it grows out of the core and fading to violet
      toward the tip, with growth lines and a few cracks (`quartz`); every cluster has crystals of several sizes
    - the eye has a dished iris cut in spokes, a dark rim, a slit pupil and a glint, between two crystal lids (`LidU`,
      `LidL`, hinged at the core): the upper one dips in the middle like a brow. They give it its expression
    - the back shoulders sweep back and up and the crown has a back spire, so it isn't thin from the side
    - three tails of different lengths, nine joints each, growing out of the keel's glow to dark curling tips
The two rings are Drayton's smooth bands and the three pink shards are as they were.
"""
import math

import numpy as np
from PIL import Image
from scipy.spatial import ConvexHull

from glb_kit import Material, Mesh, Node
from wisp_concepts import (CORE_Y, LIGHT, OUTLINE, PAL, PINK, SLATE, _tri_out, az, gem, group, hexc, orient, pal_textures, part,
                           prism, shard, skinned_strip, uv)

C = np.array([0, CORE_Y, 0])
TAIL_JOINTS = 9
TAIL_LEN = (0.98, 0.84, 1.14)
TEXELS = 90.0                                # quartz texels a metre
TW, TH = 24, 56                              # one shade's tile: across, along
SHADES = ['s0', 's1', 's2', 's3', 's4', 's5', 's6', 's7']
GLOWS = ['g0', 'g1', 'g2', 'g3']
COL = {n: c for n, c, _ in PAL}
GLO = {n: g for n, _, g in PAL}


def quartz_texture(glow=7.5, col_=COL, glo_=GLO):
    """One tile per violet shade, side by side: v 0 (top) is the crystal's root, glowing pink for about `glow` texels,
    dithered into the shade. `col_`, `glo_`: the colours and their light, by name."""
    rng = np.random.default_rng(4)
    col, glo = np.zeros((TH, TW * len(SHADES), 3)), np.zeros((TH, TW * len(SHADES), 3))
    bayer = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]]) / 16.0
    lines = rng.integers(-1, 2, TW) * (rng.random(TW) < 0.45)                 # growth lines run along the crystal
    for i in range(len(SHADES)):
        cracks = [(rng.integers(12, TH - 6), rng.integers(0, TW), rng.choice([-1, 1])) for _ in range(5)]
        for y in range(TH):
            for x in range(TW):
                near = 1.0 - (y + 1.5 * math.sin(x * 1.1 + i)) / glow          # 1 at the root, 0 about 0.08 m up
                g = near * 2.9 + (bayer[y % 4, x % 4] - 0.5) * 0.7
                if g > 0.35:
                    n = GLOWS[int(np.clip(g, 0, 3))]
                    lit = 0.6 + 0.4 * i / (len(SHADES) - 1)                  # facets turned away glow less
                    col[y, TW * i + x] = hexc(col_[n]) * lit
                    glo[y, TW * i + x] = hexc(glo_[n]) * (0.25 + 0.5 * max(0.0, near))
                else:
                    k = i + (lines[x] if (y // 7 + x) % 3 else 0)
                    col[y, TW * i + x] = hexc(col_[SHADES[int(np.clip(k, 0, len(SHADES) - 1))]])
        for cy, cx, d in cracks:
            for j in range(rng.integers(3, 6)):
                y, x = cy + j, cx + d * (j // 2)
                if 0 <= x < TW and y < TH:
                    col[y, TW * i + x] = hexc(col_[SHADES[max(0, i - 2) if j % 2 else min(len(SHADES) - 1, i + 2)]])
    a = np.full((TH, TW * len(SHADES), 1), 255.0)
    return tuple(Image.fromarray(np.concatenate([t, a], 2).astype(np.uint8), 'RGBA') for t in (col, glo))


def tail_texture():
    """16 across, 96 along: glowing where it leaves the keel, violet with pale edges, dark and speckled at the tip."""
    W, Hh = 16, 96
    cols = [hexc(c) for c in ('162a59', '261c61', '3b2a74', '57468f', '7a66ac', '9a84c8', 'bda9e2', 'e0d2f6')]
    pink = [hexc(COL[n]) for n in ('g0', 'g1', 'g2', 'g3')]
    rng = np.random.default_rng(8)
    t, g = np.zeros((Hh, W, 3)), np.zeros((Hh, W, 3))
    for j in range(Hh):
        s = j / (Hh - 1)
        for i in range(W):
            edge = abs(i / (W - 1) - 0.5) * 2
            fold = math.sin(i * 1.25 + 0.6 * math.sin(j * 0.13))               # long folds that run down the ribbon
            lvl = 4.6 - 3.4 * s + 2.2 * edge ** 3 + 0.9 * fold + rng.uniform(-0.3, 0.3)
            c = cols[int(np.clip(round(lvl), 0, 7))]
            e = c * (0.16 + 0.1 * edge)
            hot = 0.85 - s / 0.17 + 0.12 * fold
            if hot > 0.12:
                c = pink[int(np.clip(hot * 3.6, 0, 3))]
                e = c * 0.6 * min(1.0, hot + 0.2)
            elif s > 0.35 and rng.random() < 0.035:                            # motes
                c = cols[7]
                e = c * 0.8
            t[j, i], g[j, i] = c, e
    a = np.full((Hh, W, 1), 255.0)
    return tuple(Image.fromarray(np.concatenate([x, a], 2).clip(0, 255).astype(np.uint8), 'RGBA') for x in (t, g))


def quartz(mesh, mat, L, r, axis, base, at, n=6, tip=0.36, rr=0.0, base_tip=0.15, seed=0, lift=0, squash=1.0,
           texels=TEXELS):
    """A quartz point of length L growing from `base` along `axis`, every facet bevelled with a paler rim."""
    raw = prism(L, r, n=n, tip=tip, rr=rr, base_tip=base_tip)
    raw[:, 2] *= squash
    rng = np.random.default_rng(100 + seed)
    top = raw[:, 1] > L * 0.99
    raw[top] += np.array([rng.uniform(-0.3, 0.3) * r, 0, rng.uniform(-0.3, 0.3) * r])        # the point sits off centre
    column = (raw[:, 1] > L * 0.3) & ~top
    raw[column, 1] += rng.uniform(-0.09, 0.09, column.sum()) * L                             # and its facets start unevenly
    pts = orient(raw, axis, np.asarray(base, float) - np.asarray(at, float))
    hull = ConvexHull(pts)
    mid = pts.mean(0)
    foot = np.asarray(base, float) - np.asarray(at, float)
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    facets = {}
    for k, simplex in enumerate(hull.simplices):
        facets.setdefault(tuple(np.round(hull.equations[k], 4)), set()).update(simplex.tolist())
    for key, ix in facets.items():
        nrm = np.array(key[:3])
        across = np.cross(axis, nrm)
        across = across / np.linalg.norm(across) if np.linalg.norm(across) > 1e-6 else np.array([1.0, 0, 0])
        lit = 0.5 + 0.5 * float(nrm @ LIGHT) + 0.08 * math.sin(seed * 7.1 + round(float(nrm[0]) * 4) * 1.7)
        i = int(np.clip(round(1 + lit * 5.2) + lift, 0, 6))

        def at_uv(p, shade):
            u = TW / 2 + float((p - mid) @ across) * texels
            v = max(0.0, float((p - foot) @ axis)) * texels
            return ((TW * shade + min(TW - 0.6, max(0.6, u))) / (TW * len(SHADES)), min(TH - 0.6, v + 0.5) / TH)
        P = pts[list(ix)]
        c = P.mean(0)
        e1 = (P[0] - c) / np.linalg.norm(P[0] - c)
        P = P[np.argsort([math.atan2((p - c) @ np.cross(nrm, e1), (p - c) @ e1) for p in P])]
        m = len(P)
        reach = min(np.linalg.norm(np.cross(P[(q + 1) % m] - P[q], c - P[q])) / max(1e-9, np.linalg.norm(P[(q + 1) % m] - P[q]))
                    for q in range(m))                                        # the middle to the nearest edge
        inner = P + (c - P) * min(0.3, 0.007 / max(1e-6, reach))
        for q in range(m):                                                    # the rim, one shade paler
            q2 = (q + 1) % m
            j = min(7, i + 1)
            _tri_uv(mesh, mat, P[q], P[q2], inner[q2], at_uv(P[q], j), at_uv(P[q2], j), at_uv(inner[q2], j), mid)
            _tri_uv(mesh, mat, P[q], inner[q2], inner[q], at_uv(P[q], j), at_uv(inner[q2], j), at_uv(inner[q], j), mid)
        for q in range(1, m - 1):
            _tri_uv(mesh, mat, inner[0], inner[q], inner[q + 1], at_uv(inner[0], i), at_uv(inner[q], i), at_uv(inner[q + 1], i), mid)


def _tri_uv(mesh, mat, a, b, c, ua, ub, uc, centre):
    if np.dot(np.cross(b - a, c - a), (a + b + c) / 3 - centre) < 0:
        b, c, ub, uc = c, b, uc, ub
    mesh.tri(mat, a, b, c, ua, ub, uc)


def lid(mesh, mat, upper):
    """A crystal eyelid: a faceted crescent round the core, deep in the middle and running out to the eye's corners. The
    upper one's edge dips in the middle, like a brow."""
    A = np.linspace(-66, 66, 7)
    rows = [0.0, 0.42, 1.0]
    rng = np.random.default_rng(3 if upper else 6)

    def edge(a):
        k = abs(a) / 66
        return 27 + 7 * k if upper else -(40 - 22 * k * k)

    def pt(a, f, r):
        deep = (46 if upper else 26) * (1 - (abs(a) / 66) ** 1.6) + 4
        e = math.radians(edge(a) + (deep if upper else -deep) * f)
        b = math.radians(a)
        return np.array([math.cos(e) * math.sin(b), math.sin(e), math.cos(e) * math.cos(b)]) * r
    R = 0.187 + 0.012 * rng.random((3, 7)) + np.array([0.012 if upper else 0.0, 0.006, -0.01])[:, None]
    shades = ['s2', 's3', 's4', 's5'] if upper else ['s1', 's2', 's3']
    zero = np.zeros(3)
    for j in range(2):
        for k in range(6):
            q = [pt(A[k], rows[j], R[j, k]), pt(A[k + 1], rows[j], R[j, k + 1]), pt(A[k + 1], rows[j + 1], R[j + 1, k + 1]),
                 pt(A[k], rows[j + 1], R[j + 1, k])]
            for tri in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                n = np.cross(tri[1] - tri[0], tri[2] - tri[0])
                n = n / np.linalg.norm(n)
                n = n if n @ tri[0] > 0 else -n
                _tri_out(mesh, mat, *tri, uv(shades[int(np.clip(round((0.5 + 0.5 * float(n @ LIGHT)) * len(shades) - 0.5), 0, len(shades) - 1))]), zero)
                inner = [p * 0.9 for p in tri]                                 # its inside, lit by the core
                mesh.tri(mat, inner[0], inner[2], inner[1], *(uv('g0'),) * 3)
                mesh.tri(mat, inner[0], inner[1], inner[2], *(uv('g0'),) * 3)
    for k in range(6):                                                         # the thick edge over the eye
        a, b = pt(A[k], 0, R[0, k]), pt(A[k + 1], 0, R[0, k + 1])
        ref = pt((A[k] + A[k + 1]) / 2, 0.6, 0.18)
        for tri in ((a, b, b * 0.9), (a, b * 0.9, a * 0.9)):
            _tri_out(mesh, mat, *tri, uv('g1' if upper else 'g0'), ref)


def build_body():
    img, glow = pal_textures()
    m_gem = Material('wisp_gem', tex=img, rough=0.45, emissive=(1.0, 1.0, 1.0))
    m_gem.emissive_img = glow
    qi, qg = quartz_texture()
    m_quartz = Material('wisp_quartz', tex=qi, rough=0.35, emissive=(1.0, 1.0, 1.0))
    m_quartz.emissive_img = qg
    ti, tg = tail_texture()
    m_tail = Material('wisp_tail', tex=ti, emissive=(1.0, 1.0, 1.0))
    m_tail.emissive_img = tg

    root = Node('CrystalWisp')
    body = group(root, 'Body', C)

    # ---- the core and its eye
    def core(m, at):
        pts = [az(a + 22.5 * (i % 2), 0.135 * math.sin(p), 0.135 * math.cos(p)) for i, p in enumerate(np.linspace(0.5, 2.64, 5))
               for a in range(0, 360, 45)] + [(0, 0.142, 0), (0, -0.142, 0)]
        gem(m, m_gem, np.array(pts) + C, ramp=['g0', 'g1', 'g1', 'g2'], at=at, bevel=0.22, rim_up=1)
    part(body, 'Core', C, core, outline=0.0)
    eye = group(body, 'Eye', C)

    def iris(m, at):
        n = 20
        ring = [(0.106, 0.088), (0.104, 0.134), (0.091, 0.146), (0.056, 0.142), (0.0, 0.137)]     # radius, depth: a dish
        tone = [('v2', 'v2'), ('p0', 'p0'), ('g1', 'g2'), ('g3', 'g2')]
        for k in range(n):
            a0, a1 = k / n * math.tau, (k + 1) / n * math.tau
            for j in range(4):
                (r0, z0), (r1, z1) = ring[j], ring[j + 1]
                p = [np.array([r * math.sin(a), r * math.cos(a), z]) for r, z, a in
                     ((r0, z0, a0), (r0, z0, a1), (r1, z1, a1), (r1, z1, a0))]
                c = uv(tone[j][(k + (j == 3)) % 2 if j < 3 else (0 if (k * 7) % 5 else 1)])
                _tri_out(m, m_gem, p[0], p[1], p[2], c, np.array([0, 0, 0.0]))
                _tri_out(m, m_gem, p[0], p[2], p[3], c, np.array([0, 0, 0.0]))
    part(eye, 'Iris', C, iris, outline=0.0)

    def pupil(m, at):
        pts = np.array([(0, 0.078, 0.146), (0, -0.078, 0.146), (0.024, 0.008, 0.144), (-0.024, 0.008, 0.144),
                        (0.02, -0.02, 0.144), (-0.02, -0.02, 0.144), (0, 0.05, 0.156), (0, -0.05, 0.156), (0.009, 0, 0.157),
                        (-0.009, 0, 0.157)]) + C
        gem(m, m_gem, pts, ramp=['v0', 'v1'], at=at, bevel=0.2)
    part(eye, 'Pupil', C, pupil, outline=0.0)

    def glint(m, at):
        for x, y, s in ((-0.034, 0.012, 0.013), (0.03, -0.034, 0.007)):
            p = [np.array([x + dx * s, y + dy * s, 0.1585]) for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            for tri in ((p[0], p[1], p[2]), (p[0], p[2], p[3])):
                m.tri(m_gem, *tri, *(uv('g4'),) * 3)
    part(eye, 'Glint', C, glint, outline=0.0)
    part(body, 'LidU', C, lambda m, at: lid(m, m_gem, True))
    part(body, 'LidL', C, lambda m, at: lid(m, m_gem, False))

    # ---- the crown: four spires, each with small crystals at its foot
    crown = group(body, 'Crown', C + np.array([0, 0.2, 0]))
    for i, (lean_az, lean, L, r, small) in enumerate([
            (0, 0, 0.47, 0.092, [(35, 26, 0.17, 0.036), (-60, 34, 0.13, 0.03)]),
            (-112, 21, 0.33, 0.07, [(-80, 44, 0.17, 0.036), (-150, 38, 0.12, 0.028)]),
            (118, 27, 0.27, 0.074, [(82, 50, 0.14, 0.034), (100, 62, 0.1, 0.024)]),
            (178, 36, 0.34, 0.062, [(150, 56, 0.17, 0.034), (212, 52, 0.13, 0.03)])]):
        def lean_axis(a, l):
            return np.array([0, 1.0, 0]) if l == 0 else az(a, math.sin(math.radians(l)), math.cos(math.radians(l)))
        base = C + np.array([0, 0.17, 0]) + az(lean_az, 0.07 if lean else 0, 0)

        def spire(m, at, axis=lean_axis(lean_az, lean), base=base, L=L, r=r, i=i, small=small):
            quartz(m, m_quartz, L, r, axis, base, at, n=6 if i % 2 == 0 else 5, tip=0.4, rr=0.3 * i, seed=i)
            for k, (a, l, sl, sr) in enumerate(small):
                quartz(m, m_quartz, sl, sr, lean_axis(a, l), base + az(a, 0.055, -0.015), at, n=5, tip=0.42, rr=k,
                       seed=40 + 3 * i + k, lift=1)
        part(crown, 'Spire%d' % i, base, spire)

    # ---- the shoulders: the front pair short and broad, the back pair long, swept back and up
    for i, a in enumerate([-50, 50, 130, -130]):
        out, turn = az(a, 1.0, 0.0), az(a + 90, 1.0, 0.0) * (1 if i % 2 else -1)
        back = i >= 2
        base = C + az(a, 0.19, -0.04)

        def shoulder(m, at, out=out, turn=turn, base=base, i=i, back=back):
            j = 1.0 + 0.06 * (-1) ** i                                          # never a perfect mirror
            up = np.array([0, 1.0, 0])
            quartz(m, m_quartz, (0.35 if back else 0.27) * j, 0.072, out + up * (0.42 if back else 0.1), base, at, n=5, tip=0.38,
                   rr=0.4 + i, base_tip=0.2, seed=10 + i)
            quartz(m, m_quartz, 0.18 * j, 0.047, out * 0.8 - up * 0.62 + turn * 0.3, base - up * 0.055, at, n=5, tip=0.42, rr=1.1,
                   seed=20 + i, lift=-1)
            quartz(m, m_quartz, 0.15 / j, 0.036, out * 0.7 + up * 0.75 - turn * 0.35, base + up * 0.045, at, n=5, tip=0.45,
                   rr=0.6, seed=26 + i, lift=1)
        part(body, 'Plate%d' % i, base, shoulder)

    def keel(m, at):
        down = np.array([0, -1.0, 0])
        quartz(m, m_quartz, 0.27, 0.1, down, C + down * 0.1, at, n=5, tip=0.6, rr=0.2, base_tip=0.1, seed=30, lift=-1)
        for k, (a, L, r) in enumerate(((30, 0.15, 0.04), (155, 0.18, 0.044), (265, 0.13, 0.036))):
            quartz(m, m_quartz, L, r, down + az(a, 0.55, 0), C + down * 0.11 + az(a, 0.05, 0), at, n=5, tip=0.5, rr=k, seed=31 + k,
                   lift=-1)
    part(body, 'Keel', C + np.array([0, -0.22, 0]), keel)

    # ---- the gyroscope, as Drayton approved it (Dec 20 2026: smooth unbroken bands, two flush studs each)
    def ring_mesh(m, at, R, segs, w, seed, studs):
        prof = [(1.0, -0.45, 's3'), (1.0, 0.45, 's5'), (0.55, 1.0, 's6'), (-0.55, 1.0, 's4'),
                (-1.0, 0.45, 'g1'), (-1.0, -0.45, 's2'), (-0.55, -1.0, 's1'), (0.55, -1.0, 's2')]
        n = len(prof)

        def ptat(a, j):
            dr, dy = prof[j % n][0] * w, prof[j % n][1] * w
            return np.array([(R + dr) * math.sin(a), dy, (R + dr) * math.cos(a)])
        for k in range(segs):
            a0, a1 = k / segs * math.tau, (k + 1) / segs * math.tau
            mid = np.array([R * math.sin((a0 + a1) / 2), 0, R * math.cos((a0 + a1) / 2)])
            for j in range(n):
                col = uv(prof[j][2])
                p00, p01, p10, p11 = ptat(a0, j), ptat(a0, j + 1), ptat(a1, j), ptat(a1, j + 1)
                _tri_out(m, m_gem, p00, p10, p11, col, mid)
                _tri_out(m, m_gem, p00, p11, p01, col, mid)
        for d in studs:
            out, tng = az(d, 1.0, 0.0), az(d + 90, 1.0, 0.0)
            c, s_, up = at + out * (R + w * 0.95), w * 0.85, np.array([0, 1.0, 0])
            gem(m, m_gem, [c + out * s_ * 0.9, c - out * s_ * 0.4, c + tng * s_ * 1.3, c - tng * s_ * 1.3, c + up * s_, c - up * s_],
                ramp=PINK, at=at, bevel=0.3, seed=seed + int(d))
    for i, (R, tilt, roll) in enumerate([(0.56, 64, 18), (0.47, -60, -24)]):
        spin = group(group(body, 'Gyro%d' % i, C, r=(tilt, 0, roll)), 'Spin%d' % i, C)
        mm = Mesh('Ring%dMesh' % i, outline=OUTLINE)
        ring_mesh(mm, C, R, 72 if i == 0 else 64, 0.019, 50 + 20 * i, (0, 180) if i == 0 else (30, 150))
        nd = Node('Ring%d' % i, mm)
        nd.world = C
        spin.add(nd)
        for k, side in ([(0, 1), (2, -1)] if i == 0 else [(1, -1)]):
            def rider(m, at, k=k, side=side):
                gem(m, m_gem, orient(shard(0.32, 0.09, rr=k), [-0.3 * side, 1, 0.2], at), ramp=PINK, at=at, seed=60 + k)
            part(spin, 'Shard%d' % k, C + np.array([R * side, 0, 0]), rider)

    # ---- the tails, braided out of the keel
    for i in range(3):
        ph = i * math.tau / 3
        ctrl = []
        for s in np.linspace(0, 1, 9):
            rr = 0.035 + 0.1 * min(1.0, s / 0.3) * (1 - 0.35 * s)
            ang = ph + 2.6 * s
            ctrl.append(np.array([0.09 * math.sin(2.6 * s * math.pi + 1.0 * i) * s ** 0.5 + rr * math.cos(ang),
                                  CORE_Y - 0.2 - TAIL_LEN[i] * s, -0.14 * s * s + rr * math.sin(ang)]))
        big = (1.0, 0.86, 1.1)[i]
        node, _ = skinned_strip('Tail%d' % i, m_tail, ctrl,
                                lambda s, big=big: big * (0.02 + 0.062 * min(1.0, s / 0.2) ** 0.8) * (1 - s) ** 0.75 + 0.004,
                                lambda s: 0.02 * (1 - s) + 0.004, 0.9, TAIL_JOINTS, body, 'T%d' % i, round_bend=True)
        root.add(node)
    return root
