"""Sand Scarab v2: the concept-art beetle, built so that from the art's side camera it covers the drawing,
textured by projecting the art onto it.

Only the near half is built (everything at z >= 0). After projection it is mirrored, so the far side
carries the same painting. Wings, legs and horns are separate nodes, hinged where they meet the body,
so the game's animations (fly, dive_windup, dive, stunned) are just rotations. The model's origin is
on the floor under the beetle as drawn; the game lifts flying enemies itself.
"""
import math
import os

import numpy as np

from art_project import ArtProjector
from glb_kit import Anim, Material, Mesh, Node, PX_PER_M, T, paint_noise, to_img
from sandstone_enemies import _tube_into, wave

OUTLINE = 0.006          # a small beetle: a thin line, or the spikes turn into black blobs

HERE = os.path.dirname(os.path.abspath(__file__))


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    """0 -> 1 -> 0 over [a, b]."""
    return math.sin(math.pi * min(max((t - a) / (b - a), 0.0), 1.0))


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def keep_half(mesh):
    """Only the triangles on the near side (z >= 0)."""
    out = Mesh(mesh.name, mesh.outline, mesh.smooth)
    for mat, (pos, uv) in mesh.groups.items():
        for i in range(0, len(pos), 3):
            if (pos[i][2] + pos[i + 1][2] + pos[i + 2][2]) / 3 >= -1e-6:
                out.tri(mat, pos[i], pos[i + 1], pos[i + 2], uv[i], uv[i + 1], uv[i + 2])
    return out


def mirrored(mesh, name=None, into=None):
    """The mesh reflected through z = 0 (same UVs, winding flipped so it still faces out)."""
    out = into or Mesh(name or mesh.name, mesh.outline, mesh.smooth)
    f = lambda p: np.array([p[0], p[1], -p[2]])
    for mat, (pos, uv) in list(mesh.groups.items()):
        for i in range(0, len(pos), 3):
            out.tri(mat, f(pos[i]), f(pos[i + 2]), f(pos[i + 1]), uv[i], uv[i + 2], uv[i + 1])
    return out


def ear_clip(pts):
    """Triangulate a simple polygon (list of 2D points). Returns index triples."""
    P = np.asarray(pts, float)
    idx = list(range(len(P)))
    area = sum(P[i][0] * P[(i + 1) % len(P)][1] - P[(i + 1) % len(P)][0] * P[i][1] for i in range(len(P)))
    if area < 0:
        idx.reverse()
    cross = lambda o, a, b: (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    def inside(p, a, b, c):
        return cross(a, b, p) >= 0 and cross(b, c, p) >= 0 and cross(c, a, p) >= 0
    tris = []
    guard = 0
    while len(idx) > 3 and guard < 10000:
        guard += 1
        for k in range(len(idx)):
            i0, i1, i2 = idx[k - 1], idx[k], idx[(k + 1) % len(idx)]
            a, b, c = P[i0], P[i1], P[i2]
            if cross(a, b, c) <= 1e-9:
                continue
            if any(inside(P[j], a, b, c) for j in idx if j not in (i0, i1, i2)):
                continue
            tris.append((i0, i1, i2)); idx.pop(k)
            break
        else:
            break
    if len(idx) == 3:
        tris.append(tuple(idx))
    return tris


def subdivide(tris_xyz, n=2):
    out = tris_xyz
    for _ in range(n):
        nxt = []
        for a, b, c in out:
            ab, bc, ca = (a + b) / 2, (b + c) / 2, (c + a) / 2
            nxt += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
        out = nxt
    return out


def sand_scarab():
    A = ArtProjector(os.path.join(HERE, 'art', 'scarab_concept.png'), px_per_m=1150.0, cx=850.0, ground=700.0,
                     pitch=5.0, crop=(40, 20, 1500, 760), down=4, colors=48, bg_tol=60, delight=0.5)
    W = A.w
    R = lambda px: px / A.k

    def tile(name, box):
        m_ = Material(name, A.tile(box))
        m_.tw, m_.th = m_.tw * PX_PER_M / (A.k / A.down), m_.th * PX_PER_M / (A.k / A.down)
        return m_
    body_t = tile('scarab_body', (680, 320, 760, 370))
    shell_t = tile('scarab_shell', (880, 140, 960, 190))
    # thin parts are mostly seen edge-on, so their sides get plain painted colours from the art rather than a cut tile
    leg_t = Material('scarab_leg', to_img(paint_noise(8, 8, ['#1e3f3c', '#142826', '#2a5550', '#3a2030'], [50, 25, 18, 7], 82)))
    horn_t = Material('scarab_horn', to_img(paint_noise(8, 8, ['#24504c', '#173634', '#2f6a64', '#2a4a48'], [50, 25, 18, 7], 83)))
    wing_t = Material('scarab_wing', to_img(paint_noise(8, 8, ['#8a3a1e', '#5a2a24', '#c0582a', '#3a1a1a'], [40, 30, 20, 10], 84)))
    eye_m = Material('scarab_eye', to_img(paint_noise(4, 4, ['#ffb040', '#ff8a20', '#ffd070'], [50, 30, 20], 81)),
                     emissive=(1.0, 0.55, 0.15), emissive_tex=True, rough=0.3)

    # ------------------------------------------------------------------ body (thorax, abdomen, head, spikes, eyes)
    body = Mesh('Body', OUTLINE, smooth=True)
    abd_c, abd_r = (690, 410), (175, 118, 0.15)
    tho_c, tho_r = (915, 215), (195, 128, 0.2)
    hed_c, hed_r = (1060, 372), (105, 85, 0.13)
    for (cx, cy), (rx, ry, rz), mat in ((abd_c, abd_r, body_t), (tho_c, tho_r, shell_t), (hed_c, hed_r, shell_t)):
        body.ellipsoid(mat, R(rx), R(ry), rz, segs=16, rings=10, m=T(*W(cx, cy, 0)))

    def on_thorax(a, zf):
        c = W(*tho_c, 0)
        s = math.sqrt(max(1 - zf * zf, 0))
        p = c + np.array([R(tho_r[0]) * math.cos(a) * s, R(tho_r[1]) * math.sin(a) * s, tho_r[2] * zf])
        n = (p - c) / np.array([R(tho_r[0]) ** 2, R(tho_r[1]) ** 2, tho_r[2] ** 2])
        return p, n / np.linalg.norm(n)
    rng = np.random.default_rng(5)
    for zf, angs in ((0.0, np.linspace(0.35, 2.75, 13)), (0.5, np.linspace(0.5, 2.5, 9)), (0.82, np.linspace(0.8, 2.2, 5))):
        for a in angs:
            p, n = on_thorax(a, zf)
            L = R(rng.uniform(55, 85))
            mid = p + n * L * 0.5 + np.array([-0.15 * L, 0, 0])
            tip = p + n * L + np.array([-0.4 * L, 0, 0])
            _tube_into([body], lambda i: 0, horn_t, np.array([p - n * 0.01, mid, tip]), np.array([R(13), R(7), R(1)]), sides=5)
    eyes = Mesh('Eyes')
    for ex, ey, er in ((1000, 372, 20), (1048, 397, 19), (1128, 374, 17)):
        u, v = (ex - hed_c[0]) / hed_r[0], (ey - hed_c[1]) / hed_r[1]
        ez = hed_r[2] * math.sqrt(max(1 - u * u - v * v, 0.05)) * 0.92
        eyes.ellipsoid(eye_m, R(er), R(er), R(er) * 0.7, segs=8, rings=5, m=T(*W(ex, ey, ez)))

    # ------------------------------------------------------------------ wings (flat, raised and swept back, angled outward)
    def wing(name, outline_px, hinge_px, z0):
        """The root sits on the body's surface; the membrane angles out quickly near the root (to clear the
        body) and then more gently toward the tip."""
        hx = A.wx(hinge_px[0])
        out_z = lambda d: 1.1 * min(d, 0.2) + 0.3 * max(d - 0.2, 0)
        pts = [W(px, py, 0) for px, py in outline_px]
        tris = [(np.array(pts[i]), np.array(pts[j]), np.array(pts[k])) for i, j, k in ear_clip([(p[0], p[1]) for p in pts])]
        m_ = Mesh(name, smooth=False)
        for a, b, c in subdivide(tris, 2):
            q = []
            for p in (a, b, c):
                z = z0 + out_z(max(hx - p[0], 0))
                q.append(np.array([p[0], A.wy(A.screen(np.array([p[0], p[1], 0]))[1], z), z]))
            n = np.cross(q[1] - q[0], q[2] - q[0])
            if n[2] < 0:
                q[1], q[2] = q[2], q[1]
            m_.ptri(wing_t, *q)                               # front only: the back copies it after projection
        return m_, W(*hinge_px, z0)
    upper_px = [(735, 120), (600, 104), (470, 100), (330, 120), (200, 160), (110, 215), (100, 224), (240, 216), (420, 196),
                (600, 190), (722, 205)]
    lower_px = [(782, 182), (640, 186), (500, 200), (380, 242), (262, 322), (160, 420), (70, 552), (200, 520), (340, 470),
                (470, 430), (545, 398), (642, 330), (762, 300)]
    def surface_z(px, py):                     # how far the body's surface stands out (z) at an art pixel
        best = 0.0
        for (cx, cy), (rx, ry, rz) in ((abd_c, abd_r), (tho_c, tho_r), (hed_c, hed_r)):
            u, v = (px - cx) / rx, (py - cy) / ry
            best = max(best, rz * math.sqrt(max(1 - u * u - v * v, 0.0)))
        return best
    hu, hl = (742, 170), (772, 236)
    wing_u, hinge_u = wing('WingUpper', upper_px, hu, surface_z(*hu) - 0.01)
    wing_l, hinge_l = wing('WingLower', lower_px, hl, surface_z(*hl) - 0.01)

    # ------------------------------------------------------------------ legs, horns, palps (tubes along the drawn lines)
    def limb(name, mat, ctrl, radii, zs, outline=OUTLINE, sides=8):
        pts = np.array([W(px, py, z) for (px, py), z in zip(ctrl, zs)])
        m_ = Mesh(name, outline, smooth=True)
        _tube_into([m_], lambda i: 0, mat, pts, np.array([R(r) for r in radii]), sides=sides)
        return m_, pts[0]
    # legs in three pieces (thigh, shin, foot) hinged at the knee and ankle, so they can dangle and swing
    leg_defs = {
        'LegBack': ([(600, 440), (520, 490), (440, 570), (380, 635), (300, 648), (200, 650), (90, 650)],
                    [20, 18, 14, 12, 10, 9, 5], [0.12, 0.18, 0.25, 0.3, 0.34, 0.38, 0.42], (2, 4)),
        'LegMid': ([(850, 400), (860, 470), (880, 560), (905, 640), (950, 690), (1000, 700), (1040, 690)],
                   [20, 17, 14, 12, 10, 8, 4], [0.14, 0.2, 0.26, 0.3, 0.33, 0.36, 0.38], (2, 4)),
        'LegFront': ([(1110, 440), (1170, 520), (1220, 590), (1270, 640), (1340, 650), (1420, 640)],
                     [18, 15, 12, 10, 8, 4], [0.12, 0.2, 0.27, 0.32, 0.36, 0.4], (2, 4)),
    }
    legs = {}
    leg_chain = {}                                    # leg -> [thigh, shin, foot] part names
    for nm, (ctrl, radii, zs, (k1, k2)) in leg_defs.items():
        names = [nm, nm + 'Knee', nm + 'Foot']
        for seg, (i0, i1) in zip(names, ((0, k1), (k1, k2), (k2, len(ctrl) - 1))):
            m_, o = limb(seg, leg_t, ctrl[i0:i1 + 1], radii[i0:i1 + 1], zs[i0:i1 + 1])
            if i0 > 0:                                # a knuckle where it meets the piece before
                m_.ellipsoid(leg_t, R(radii[i0]) * 1.15, R(radii[i0]) * 1.15, R(radii[i0]) * 1.15, segs=8, rings=5, m=T(*o))
            legs[seg] = (m_, o)
        leg_chain[nm] = names
    horns = {
        'Horn': limb('Horn', horn_t, [(1110, 265), (1190, 238), (1290, 245), (1380, 290), (1435, 370), (1450, 450), (1440, 525)],
                     [38, 34, 30, 25, 18, 11, 3], [0.1, 0.12, 0.15, 0.18, 0.2, 0.21, 0.2], sides=10),
        'Tusk': limb('Tusk', horn_t, [(880, 320), (900, 400), (935, 480), (990, 570)], [26, 20, 12, 3], [0.2, 0.22, 0.24, 0.25]),
        'Palp': limb('Palp', leg_t, [(1135, 405), (1190, 388), (1235, 395), (1245, 435)], [7, 6, 5, 3], [0.14, 0.15, 0.16, 0.16],
                     outline=0.0, sides=5),
    }

    # ------------------------------------------------------------------ project the art, then mirror to the far side
    P0 = W(850, 330, 0)                                   # the body's pivot: everything hangs off it
    half_body = keep_half(body)
    parts = [(half_body, P0, set()), (eyes, P0, {eye_m}), (wing_u, hinge_u, set()), (wing_l, hinge_l, set())]
    names = ['Body', 'Eyes', 'WingUpper', 'WingLower']
    for nm, (m_, o) in list(legs.items()) + list(horns.items()):
        parts.append((m_, o, set())); names.append(nm)
    done = dict(zip(names, A.project(parts)))
    for nm, m_ in done.items():
        m_.smooth = nm not in ('WingUpper', 'WingLower', 'Eyes')
    for nm in ('WingUpper', 'WingLower'):                 # a back face with the same painting (thin membrane)
        m_ = done[nm]
        for mat, (pos, uv) in list(m_.groups.items()):
            for i in range(0, len(pos), 3):
                d = np.array([0, 0, -0.003])
                m_.tri(mat, pos[i] + d, pos[i + 2] + d, pos[i + 1] + d, uv[i], uv[i + 2], uv[i + 1])
    mirrored(done['Body'], into=done['Body'])
    mirrored(done['Eyes'], into=done['Eyes'])

    root = Node('SandScarab')
    bod = Node('Body', done['Body'], t=P0)
    root.add(bod)
    bod.add(Node('Eyes', done['Eyes']))
    origins = {'WingUpper': hinge_u, 'WingLower': hinge_l}
    origins.update({nm: o for nm, (_m, o) in list(legs.items()) + list(horns.items())})
    sides = {}
    parent_of = {}
    for chain in leg_chain.values():
        for p_, c_ in zip(chain, chain[1:]):
            parent_of[c_] = p_
    made = {}
    flip = lambda v: np.array([v[0], v[1], -v[2]])
    for nm, o in origins.items():
        par = parent_of.get(nm)
        po = origins[par] if par else P0
        near = Node(nm + 'R', done[nm], t=o - po)
        far = Node(nm + 'L', mirrored(done[nm], nm + 'L'), t=flip(o) - (flip(po) if par else P0))
        if par:
            made[par][0].add(near); made[par][1].add(far)
        else:
            bod.add(near, far)
        made[nm] = (near, far)
        sides[nm] = (near.name, far.name)

    # ------------------------------------------------------------------ animation helpers
    # near side (+z) and far side (-z) mirror each other: rotations about x and y flip sign on the far side
    def pair(out, nm, rx=0.0, ry=0.0, rz=0.0, t=(0, 0, 0)):
        n_, f_ = sides[nm]
        out[n_] = {'r': (rx, ry, rz), 't': tuple(t)}
        out[f_] = {'r': (-rx, -ry, rz), 't': (t[0], t[1], -t[2])}

    def wings(out, flap, spread, sweep=0.0, droop=0.0):
        """flap: + is wings up. spread: + is out to the side. sweep: + folds them back along the body."""
        pair(out, 'WingUpper', rx=-flap * 0.9 - droop, ry=spread * 0.8 - sweep, rz=-sweep * 0.3)
        pair(out, 'WingLower', rx=-flap - droop, ry=spread - sweep, rz=-sweep * 0.3)

    # (hip rx, hip rz, knee rz, ankle rz) per leg; rz + swings a backward-pointing piece down, a forward one up
    LEG_POSES = {
        'stand': {'LegBack': (0, 0, 0, 0), 'LegMid': (0, 0, 0, 0), 'LegFront': (0, 0, 0, 0)},
        'fly': {'LegBack': (22, -22, 55, 35), 'LegMid': (28, -12, -25, -55), 'LegFront': (24, -8, -35, -50)},
        'trail': {'LegBack': (18, -8, 15, 10), 'LegMid': (24, -40, -10, -20), 'LegFront': (20, -60, -20, -20)},
        'reach': {'LegBack': (10, -30, 40, 20), 'LegMid': (16, 25, 10, -10), 'LegFront': (12, 30, 15, 10)},
        'curl': {'LegBack': (60, -50, 130, 110), 'LegMid': (65, -35, -110, -120), 'LegFront': (60, -30, -115, -115)},
    }

    def legs_pose(out, a, b=None, k=0.0, t=0.0, sway=1.0, flail=0.0):
        """Blend two poses (k from a to b) and add a loose, lagging sway: each piece follows the one above it a
        little late, so the legs hang and swing rather than move as rigid sticks."""
        b = b or a
        for i, nm in enumerate(('LegBack', 'LegMid', 'LegFront')):
            pa, pb = LEG_POSES[a][nm], LEG_POSES[b][nm]
            hx, hz, kz, az = [pa[j] + (pb[j] - pa[j]) * k for j in range(4)]
            ph = i * 1.3
            sw = lambda amp, lag, per=1.0: amp * wave(t, per, ph - lag)
            fl = lambda amp, per, lag: flail * amp * wave(t, per, ph * 2.1 - lag)
            pair(out, nm, rx=hx + sw(4 * sway, 0) + fl(12, 1 / 3, 0), rz=hz + sw(6 * sway, 0) + fl(25, 0.25, 0))
            pair(out, nm + 'Knee', rz=kz + sw(12 * sway, 0.9) + fl(40, 0.25, 0.8))
            pair(out, nm + 'Foot', rz=az + sw(20 * sway, 1.8) + fl(50, 0.25, 1.6))

    def jaws(out, open_, t=0.0, chew=0.0):
        """open_: + spreads the horns apart, - pinches them together."""
        pair(out, 'Horn', ry=-14 * open_ - 4 * chew * wave(t, 0.3), rz=4 * open_)
        pair(out, 'Tusk', ry=-10 * open_, rz=-6 * open_)
        pair(out, 'Palp', rz=12 * wave(t, 0.5) * (0.4 + chew))

    # ------------------------------------------------------------------ animations (names as the game uses them)
    def fly(t):                     # 0.5 s loop: fast wing beats, legs folded, a light bob
        out = {}
        beat = wave(t, 0.125)       # 8 beats a second
        wings(out, flap=38 * beat, spread=40)
        legs_pose(out, 'fly', t=t * 2.0)               # (fly loops every 0.5 s: two sways per loop keeps it seamless)
        jaws(out, 0.15 * wave(t, 0.5), t, chew=0.5)
        out['Body'] = {'t': (0, 0.03 * wave(t, 0.5, 1.0) - 0.012 * beat, 0), 'r': (2 * wave(t, 0.5), 0, 3 * wave(t, 0.5, 0.6))}
        return out

    def dive_windup(t):             # 0.9 s: rears back and up, wings wide and beating hard, horns gape, then tips forward
        out = {}
        rear = ramp(t, 0.0, 0.6)
        tip = ramp(t, 0.72, 0.9)
        rate = 0.125 - 0.03 * rear
        wings(out, flap=(38 + 22 * rear) * wave(t, rate), spread=40 + 25 * rear * (1 - tip), sweep=20 * tip)
        legs_pose(out, 'fly', 'reach', k=rear * (1 - tip), t=t, sway=1.0 - 0.6 * rear)   # legs reach out, ready to grab
        jaws(out, 1.2 * rear * (1 - 0.3 * tip), t)
        out['Body'] = {'t': (-0.22 * rear * (1 - tip) + 0.05 * tip, 0.2 * rear * (1 - 0.5 * tip), 0),
                       'r': (0, 0, 28 * rear * (1 - tip) - 22 * tip)}
        return out

    def dive(t):                    # 0.3 s loop: nose down, wings swept back and buzzing, horns open in front
        out = {}
        wings(out, flap=12 * wave(t, 0.05), spread=10, sweep=45)
        legs_pose(out, 'trail', t=t / 0.3, sway=0.5)        # streaming back in the rush of air
        jaws(out, 1.0 + 0.15 * wave(t, 0.15), t)
        out['Body'] = {'r': (3 * wave(t, 0.3), 0, -32), 't': (0, 0.01 * wave(t, 0.15), 0)}
        return out

    def stunned(t):                 # 1.0 s loop: rolled over, wobbling, wings fluttering limp, legs twitching
        out = {}
        wings(out, flap=10 * wave(t, 0.33) + 6 * wave(t, 0.11), spread=20 + 8 * wave(t, 1.0), droop=25)
        legs_pose(out, 'fly', 'stand', k=0.4, t=t, sway=0.5, flail=1.0)      # kicking and flailing
        jaws(out, -0.4 + 0.5 * wave(t, 1.0, 0.5), t)
        out['Body'] = {'r': (32 + 10 * wave(t, 1.0), 0, 8 * wave(t, 1.0, 1.2)), 't': (0, -0.08 + 0.03 * wave(t, 0.5), 0)}
        return out

    # Death (Drayton, Dec 20 2026): it drops, lands on its back and curls its legs in with a last twitch, like a real
    # dead beetle; it stays there. The game drops the model to the floor while this plays (it may die in the air).
    body_y = [p_[1] for pos, _uv in done['Body'].groups.values() for p_ in np.asarray(pos, float).reshape(-1, 3)]
    on_back = max(body_y) + 0.01                 # rolled over, the shell's top is the lowest point: lift it to the floor

    def die(t):                     # 1.7 s: wings fold, it rolls onto its back with a hop, rocks, legs curl and twitch
        out = {}
        fold = ramp(t, 0.0, 0.25)
        wings(out, flap=14 * wave(t, 0.09) * (1 - fold), spread=40 * (1 - fold) - 12 * fold, sweep=70 * fold, droop=20 * fold)
        roll = ramp(t, 0.12, 0.5)
        rock = 14 * math.sin(math.pi * ramp(t, 0.5, 0.75)) * (1 - ramp(t, 0.75, 1.1))     # rocks once on its shell
        hop = 0.22 * math.sin(math.pi * ramp(t, 0.1, 0.52))
        curl = ramp(t, 0.3, 0.8)
        twitch = bump(t, 0.75, 1.0) + 0.6 * bump(t, 1.05, 1.25) + 0.3 * bump(t, 1.3, 1.45)
        legs_pose(out, 'fly', 'curl', k=curl, t=t * 3.0, sway=0.0, flail=0.45 * twitch)
        jaws(out, 0.8 * bump(t, 0.0, 0.35) - 0.3 * ramp(t, 0.4, 1.0), t)
        out['Body'] = {'r': (180 * roll + rock, 0, 6 * math.sin(math.pi * roll)),
                       't': (0, (on_back - P0[1]) * roll + hop, 0)}
        return out

    return root, [Anim('fly', 0.5, fly, fps=48), Anim('dive_windup', 0.9, dive_windup, fps=48), Anim('dive', 0.3, dive, fps=60),
                  Anim('stunned', 1.0, stunned, fps=48), Anim('die', 1.7, die, fps=48)]
