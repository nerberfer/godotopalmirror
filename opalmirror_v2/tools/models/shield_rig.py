"""3D shields for the first-person view. The face and rim are built straight from their sprites
(assets/weapons/face_*, rim_*, back_*): every opaque pixel becomes a block of a curved slab, so the model shows the
sprite art exactly, with depth (the face bowed like a real heater shield, its inside showing the straps and bolts,
with a hand grip; the rim proud of it). Each emblem is a modelled relief on the face: a ram's head (bash), crossed
blades (parry), a mirror (reflect) and a tower (bulwark). The game stacks the three parts for the equipped items.

Run: python3 shield_rig.py [OUT_DIR]   (writes the parts: shield_face_*, shield_rim_*, shield_emblem_*)"""
import math
import os
import sys

import numpy as np
from PIL import Image

import glb_kit
from glb_kit import Material, Mesh, Node, T, write_glb, paint_noise, to_img, hexc

HERE = os.path.dirname(os.path.abspath(__file__))
ART = os.path.join(HERE, '..', '..', 'assets', 'weapons')
glb_kit.PX_PER_M = 100.0     # finer texels for the 3D emblems
PX = 0.62 / 72              # metres per sprite pixel: the shield is ~0.62 m tall
BULGE = 0.045               # how far the middle of the face bows out
EMBLEM_SCALE = 1.3
GRIP_Y, GRIP_Z = 0.049, -0.004   # the hand grip's axis (runs along X) over the upper strap, on the inside


def load(name):
    return Image.open(os.path.join(ART, name + '.png')).convert('RGBA')


def bow(x, y, w_half):
    """Height of the shield's front surface at (x, y): bowed across, flatter toward the point."""
    u = np.clip(x / w_half, -1.0, 1.0)
    return BULGE * (1.0 - u * u) * (0.75 + 0.25 * np.clip(y / 0.3 + 0.5, 0.0, 1.0))


def extrude(mesh, mat, img, front, back, mask=None, back_mat=None, back_img_w=None, side_mat=None):
    """Every opaque pixel of img -> a block between back(x, y) and front(x, y) (functions of metres).
    Front UVs are the sprite itself; the back shows back_mat's sprite mirrored (seen from behind) if given;
    sides take the colour of their own pixel."""
    a = np.asarray(img)[:, :, 3] > 100
    if mask is not None:
        a &= mask
    H, W = a.shape
    cx, cy = W / 2.0, H * 0.42
    X = lambda i: (i - cx) * PX
    Y = lambda j: (cy - j) * PX
    side_mat = side_mat or mat
    for j in range(H):
        for i in range(W):
            if not a[j, i]:
                continue
            xs = (X(i), X(i + 1)); ys = (Y(j), Y(j + 1))
            c = [(xs[0], ys[0]), (xs[1], ys[0]), (xs[1], ys[1]), (xs[0], ys[1])]      # tl tr br bl (seen from front)
            uv = [(i / W, j / H), ((i + 1) / W, j / H), ((i + 1) / W, (j + 1) / H), (i / W, (j + 1) / H)]
            F = [np.array([x, y, front(x, y)]) for x, y in c]
            B = [np.array([x, y, back(x, y)]) for x, y in c]
            mesh.quad(mat, F[3], F[2], F[1], F[0], uv[3], uv[2], uv[1], uv[0])
            if back_mat is not None:
                buv = [(1 - u, v) for u, v in uv]
                mesh.quad(back_mat, B[0], B[1], B[2], B[3], buv[0], buv[1], buv[2], buv[3])
            mid = ((i + 0.5) / W, (j + 0.5) / H)
            for (di, dj, k0, k1) in ((0, -1, 0, 1), (1, 0, 1, 2), (0, 1, 2, 3), (-1, 0, 3, 0)):
                ni, nj = i + di, j + dj
                if 0 <= ni < W and 0 <= nj < H and a[nj, ni]:
                    continue
                mesh.quad(side_mat, F[k0], B[k0], B[k1], F[k1], mid, mid, mid, mid)
    return a


T_FACE = 0.011
W_HALF = 64 / 2 * PX                      # every face sprite is 64 px wide


def zf(x, y):
    """The front surface of the face."""
    return float(bow(x, y, W_HALF)) + T_FACE


def face_part(face):
    """The body of the shield (front art, inside with straps and bolts) and the hand grip on the inside."""
    face_img = load('face_' + face)
    back_img = load('back_' + face)
    back_img.alpha_composite(load('back_bolts'))
    f_m = Material('shield_face_' + face, face_img, rough=0.8)
    b_m = Material('shield_back_' + face, back_img, rough=0.9)
    body = Mesh('Face')
    extrude(body, f_m, face_img, lambda x, y: bow(x, y, W_HALF) + T_FACE, lambda x, y: bow(x, y, W_HALF) - T_FACE,
            back_mat=b_m)
    # the hand grip: a leather-wrapped bar standing off the upper strap, on two iron posts
    grip_m = Material('shield_grip', Image.fromarray(np.array(
        [[[74, 50, 40, 255] if (i + j) % 4 < 2 else [96, 64, 48, 255] for i in range(8)] for j in range(8)], np.uint8)),
        rough=0.85)
    post_m = Material('shield_post', Image.fromarray(np.full((4, 4, 4), [90, 90, 100, 255], np.uint8)), rough=0.4,
                      metal=0.6)
    grip = Mesh('Grip', outline=0.003)
    gy, gz, gx = GRIP_Y, GRIP_Z, 0.085
    grip.tube(grip_m, [(-gx - 0.012, gy, gz), (gx + 0.012, gy, gz)], [0.019, 0.019], sides=8)
    for sx in (-gx, gx):
        bz = bow(sx, gy, W_HALF) - T_FACE
        grip.box(post_m, (0.022, 0.026, bz - gz + 0.01), T(sx, gy, (bz + gz) / 2))
    root = Node('ShieldFace')
    root.add(Node('Face', body), Node('Grip', grip))
    return root


def rim_part(rim):
    rim_img = load('rim_' + rim)
    r_m = Material('shield_rim_' + rim, rim_img, rough=0.5, metal=0.3)
    rim_m = Mesh('Rim')
    extrude(rim_m, r_m, rim_img, lambda x, y: bow(x, y, W_HALF) + T_FACE + 0.012,
            lambda x, y: bow(x, y, W_HALF) - T_FACE - 0.004, back_mat=r_m)
    root = Node('ShieldRim')
    root.add(Node('Rim', rim_m))
    return root


def emblem_part(emblem):
    emb = Mesh('Emblem', outline=0.0035)
    EMBLEMS[emblem](emb, lambda x, y: zf(x * EMBLEM_SCALE, y * EMBLEM_SCALE))
    for pos, _uv in emb.groups.values():                # built small, then spread over the face (depth kept)
        for k in range(len(pos)):
            pos[k] = np.asarray(pos[k], float) * np.array([EMBLEM_SCALE, EMBLEM_SCALE, 1.0])
    root = Node('ShieldEmblem')
    root.add(Node('Emblem', emb))
    return root


def shield(face, rim, emblem):
    """A whole shield in one model (for previews)."""
    root = Node('Shield')
    root.add(face_part(face), rim_part(rim), emblem_part(emblem))
    return root


# ------------------------------------------------------------------ emblems: real 3D reliefs, one per shield move
def _m(name, cols, weights, seed, size=8, **kw):
    return Material(name, to_img(paint_noise(size, size, cols, weights, seed)), **kw)


def _stripes(name, cols, **kw):
    a = np.array([[hexc(cols[j % len(cols)])] * 4 for j in range(8)], np.uint8)
    return Material(name, to_img(a), **kw)


def _face_m(x, y, z):
    """Local frame on the shield front: +Y of the frame points out of the face (for lathes)."""
    m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = (1, 0, 0), (0, 0, 1), (0, -1, 0), (x, y, z)
    return m


def _dome(mesh, mat, x, y, z, r, h, segs=12):
    prof = [(r * math.cos(t), h * math.sin(t)) for t in np.linspace(0, math.pi / 2 * 0.97, 5)]
    mesh.lathe(mat, prof, segs, _face_m(x, y, z), cap_bottom=False, top_peak=(0, h, 0))


def em_ram(mesh, zf):
    """Ram: a bronze ram's head with ridged horns curling out to either side."""
    bronze = _m('ram_bronze', ['#b8843e', '#c8984a', '#9a6c30', '#d8b060'], [40, 25, 20, 15], 51, rough=0.4, metal=0.6)
    ridges = _stripes('ram_horn', ['#c8984a', '#c8984a', '#8a6028', '#d8b060'], rough=0.45, metal=0.5)
    eye = Material('ram_eye', to_img(np.full((2, 2, 3), [255, 90, 40], np.uint8)), emissive=(1.0, 0.35, 0.1))
    cy = 0.02
    _dome(mesh, bronze, 0, cy, zf(0, cy) - 0.004, 0.042, 0.026)                         # brow boss
    mesh.ellipsoid(bronze, 0.026, 0.055, 0.02, segs=8, rings=5, m=T(0, cy - 0.055, zf(0, cy - 0.055) + 0.008))  # snout
    for s in (-1, 1):
        mesh.rock(eye, 0.0065, 3, T(s * 0.02, cy - 0.012, zf(0, cy) + 0.02), squash=1.0)
        c = np.array([s * 0.07, cy - 0.01])
        path, rad = [], []
        for k in range(22):
            t = k / 21
            a = math.radians(110 - 400 * t) if s > 0 else math.radians(70 + 400 * t)
            r = 0.052 * (1 - 0.62 * t)
            p = c + r * np.array([math.cos(a), math.sin(a)])
            path.append((p[0], p[1], zf(p[0], p[1]) + 0.012 + 0.012 * (1 - t)))
            rad.append(0.017 * (1 - 0.65 * t))
        mesh.tube(ridges, path, rad, sides=6)


def em_duelist(mesh, zf):
    """Duelist: two slender blades crossed point-up behind a small steel boss."""
    steel = _m('duel_steel', ['#c4c8d4', '#aeb2c0', '#d8dce6'], [50, 30, 20], 52, rough=0.25, metal=0.8)
    dark = _m('duel_hilt', ['#3a2a24', '#4a342a'], [60, 40], 53)
    gold = _m('duel_gold', ['#d4a84a', '#e8c464', '#a07c30'], [50, 30, 20], 54, rough=0.3, metal=0.8)
    for s in (-1, 1):
        ang = math.radians(s * 34)
        d = np.array([math.sin(-ang), math.cos(ang)])          # along the blade, toward the point (up)
        n = np.array([d[1], -d[0]])
        g = np.array([0.0, -0.02]) - d * 0.1                   # the guard
        lift = 0.016 if s > 0 else 0.008
        P = lambda q, h=0.0: (q[0], q[1], zf(q[0], q[1]) + lift + h)
        mesh.tube(steel, [P(g), P(g + d * 0.2), P(g + d * 0.3)], [0.011, 0.009, 0.0005], sides=4)   # diamond blade
        mesh.tube(gold, [P(g - n * 0.042), P(g + n * 0.042)], [0.007, 0.007], sides=6)               # cross-guard
        mesh.tube(dark, [P(g), P(g - d * 0.055)], [0.008, 0.008], sides=6)                            # grip
        mesh.rock(gold, 0.012, 7 + s, T(*P(g - d * 0.065)), squash=1.0)                               # pommel
    _dome(mesh, steel, 0, -0.02, zf(0, -0.02) + 0.012, 0.03, 0.018)
    _dome(mesh, gold, 0, -0.02, zf(0, -0.02) + 0.028, 0.011, 0.008, segs=8)


def em_mirror(mesh, zf):
    """Mirror: a polished convex disc that catches the light, in a silver bezel set with opals."""
    W = 16
    tex = np.zeros((W, W, 3), np.uint8)
    for j in range(W):
        for i in range(W):
            u, v = (i + 0.5) / W * 2 - 1, (j + 0.5) / W * 2 - 1
            band = abs((u + v) * 0.7 + 0.25)
            k = 1.0 - 0.35 * (u * u + v * v)
            col = np.array([150, 170, 200]) * k
            if band < 0.18:
                col = np.array([235, 245, 255])
            elif band < 0.32:
                col = np.array([200, 215, 235])
            tex[j, i] = np.clip(col, 0, 255)
    glass = Material('mirror_glass', to_img(tex), emissive=(0.22, 0.26, 0.32), emissive_tex=True, rough=0.1, metal=0.3)
    silver = _m('mirror_silver', ['#c0c4cc', '#a8acb8', '#d4d8e0'], [50, 30, 20], 55, rough=0.3, metal=0.8)
    opal = Material('mirror_opal', to_img(paint_noise(4, 4, ['#e8d8f8', '#a8e8e0', '#f8c8d8'], [40, 30, 30], 56)),
                    emissive=(0.3, 0.3, 0.35), emissive_tex=True, rough=0.2)
    cx, cy, R, H, N = 0.0, 0.0, 0.07, 0.016, 20
    z0 = zf(cx, cy) + 0.006
    rings = [(r, H * (1 - r * r)) for r in (1.0, 0.75, 0.45, 0.0)]
    pts = lambda r, h: [(cx + R * r * math.cos(2 * math.pi * k / N), cy + R * r * math.sin(2 * math.pi * k / N),
                         z0 + h) for k in range(N)]
    uvf = lambda p: (((p[0] - cx) / R + 1) / 2, (1 - (p[1] - cy) / R) / 2)
    for (r0, h0), (r1, h1) in zip(rings, rings[1:]):
        A, B = pts(r0, h0), pts(r1, h1)
        for k in range(N):
            k2 = (k + 1) % N
            if r1 == 0.0:
                mesh.tri(glass, A[k], A[k2], B[0], uvf(A[k]), uvf(A[k2]), uvf(B[0]))
            else:
                mesh.quad(glass, A[k], A[k2], B[k2], B[k], uvf(A[k]), uvf(A[k2]), uvf(B[k2]), uvf(B[k]))
    ring = [(cx + (R + 0.006) * math.cos(a), cy + (R + 0.006) * math.sin(a), z0 + 0.002)
            for a in np.linspace(0, 2 * math.pi, 25)]
    mesh.tube(silver, ring, [0.011] * len(ring), sides=6)
    for a in np.linspace(math.pi / 2, math.pi / 2 + 2 * math.pi, 6, endpoint=False):
        mesh.rock(opal, 0.0105, int(a * 7), T(cx + (R + 0.006) * math.cos(a), cy + (R + 0.006) * math.sin(a), z0 + 0.012),
                  squash=1.0)


def em_tower(mesh, zf):
    """Tower: a raised iron keep with battlements, flanking turrets and a dark gate."""
    W = 8
    t = np.zeros((W, W, 3), np.uint8)
    for j in range(W):
        for i in range(W):
            mortar = j % 4 == 3 or (i + (4 if (j // 4) % 2 else 0)) % 8 == 7
            t[j, i] = hexc('#3c3e4a') if mortar else hexc(['#7c7e8c', '#868896', '#70727e'][(i * 7 + j * 3) % 3])
    stone = Material('tower_iron', to_img(t), rough=0.55, metal=0.4)
    dark = _m('tower_gate', ['#141218', '#1c1820'], [60, 40], 57)
    gold = _m('tower_brass', ['#b8944e', '#d4b062'], [60, 40], 58, rough=0.35, metal=0.7)
    cy = -0.02
    Z = lambda x, y: zf(x, y)
    def block(x, y, w, h, d, mat=stone):
        mesh.box(mat, (w, h, d), T(x, y, Z(x, y) + d / 2 - 0.004))
    block(0, cy, 0.1, 0.13, 0.026)                                       # the keep
    for x in (-0.034, 0.0, 0.034):
        block(x, cy + 0.077, 0.022, 0.024, 0.026)                         # merlons
    for s in (-1, 1):
        block(s * 0.07, cy + 0.01, 0.042, 0.19, 0.034)                    # turrets
        block(s * 0.07, cy + 0.113, 0.05, 0.018, 0.038)                   # turret parapet
        block(s * 0.07, cy + 0.04, 0.012, 0.03, 0.038, dark)              # arrow slit
    block(0, cy - 0.04, 0.036, 0.05, 0.03, dark)                          # the gate
    gx, gy = 0.0, cy - 0.015
    arch = [(gx + 0.018 * math.cos(a), gy + 0.018 * math.sin(a), Z(gx, gy) + 0.0265) for a in np.linspace(0, math.pi, 7)]
    mesh.ppoly(dark, [(gx, gy, arch[0][2])] + arch)                     # its round top
    mesh.tube(gold, [(-0.1, cy - 0.072, Z(0, cy) + 0.02), (0.1, cy - 0.072, Z(0, cy) + 0.02)], [0.006, 0.006], sides=6)


EMBLEMS = {'bash': em_ram, 'parry': em_duelist, 'reflect': em_mirror, 'bulwark': em_tower}


FACES = ('oak', 'iron', 'hide', 'crystal')
RIMS = ('bronze', 'iron', 'spiked', 'wide')
EMBLEM_TYPES = ('bash', 'parry', 'reflect', 'bulwark')


def main():
    """Writes the parts the game puts together (shield_face_*, shield_rim_*, shield_emblem_*)."""
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'shield')
    os.makedirs(out, exist_ok=True)
    for f in FACES:
        write_glb(os.path.join(out, f'shield_face_{f}.glb'), face_part(f), [])
    for r in RIMS:
        write_glb(os.path.join(out, f'shield_rim_{r}.glb'), rim_part(r), [])
    for e in EMBLEM_TYPES:
        write_glb(os.path.join(out, f'shield_emblem_{e}.glb'), emblem_part(e), [])
    print(len(FACES) + len(RIMS) + len(EMBLEM_TYPES), 'parts')


if __name__ == '__main__':
    main()
