"""3D shields for the first-person view. The face and rim are built straight from their sprites
(assets/weapons/face_*, rim_*, back_*): every opaque pixel becomes a block of a curved slab, so the model shows the
sprite art exactly, with depth (the face bowed like a real heater shield; the rim proud of it). The inside, which
you see while blocking, is drawn like the hands (hands_rig.py): finely painted, filtered textures (materials named
fine_*, which the game filters) and modelled straps, rivets, a leather-wrapped grip and a quilted arm pad in the
gauntlet's red gambeson, instead of the back_* sprite (Drayton, Dec 21 2026: the pixel back clashed with the hands). Each emblem is a modelled relief on the face: a ram's head (bash), crossed
blades (parry), a mirror (reflect) and a tower (bulwark). The game stacks the three parts for the equipped items.

Run: python3 shield_rig.py [OUT_DIR]   (writes the parts: shield_face_*, shield_rim_*, shield_emblem_*)"""
import math
import os
import sys

import numpy as np
from PIL import Image

import glb_kit
from glb_kit import Material, Mesh, Node, T, write_glb, paint_noise, to_img, hexc
import hands_rig as HR                  # the hands' texture painters (it sets its own texel density; reset below)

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


# ------------------------------------------------------------------ the inside, in the hands' style
FINE = 960.0                 # texels per metre on the inside, as on the hands
GRIP_X = 0.085               # the grip's posts, either side of the middle
STRAP_Y = (GRIP_Y, (30.24 - 44.5) * PX)   # the two straps (rows 22-27 and 42-47 of the back sprites)
STRAP_X = 0.16               # each strap's half length
STRAP_W = 6 * PX             # its width


class _Fine:
    """Sets glb_kit's texel density to FINE while the inside is built (tube/ptri UVs use it)."""
    def __enter__(self):
        self.old = glb_kit.PX_PER_M; glb_kit.PX_PER_M = FINE
    def __exit__(self, *a):
        glb_kit.PX_PER_M = self.old


def zb(x, y):
    """The inside surface of the face."""
    return float(bow(x, y, W_HALF)) - T_FACE


def _edge_dist(mask, steps=12):
    """Distance in sprite px from each opaque pixel to the outline (city-block, good enough for shading)."""
    d = np.zeros(mask.shape); cur = mask.copy()
    for k in range(steps):
        d += cur
        p = np.pad(cur, 1)
        cur = cur & p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:]
    return d


def _fine_field(img):
    """The face's shape at texture resolution: (x, y) in metres for each texel, the edge distance (px, smooth)."""
    a = np.asarray(img)[:, :, 3] > 100
    H, W = a.shape
    tw, th = int(round(W * PX * FINE)), int(round(H * PX * FINE))
    d = Image.fromarray((np.clip(_edge_dist(a), 0, 12) * 20).astype(np.uint8)).resize((tw, th), Image.BILINEAR)
    d = np.asarray(d, float) / 20.0
    jj, ii = np.mgrid[0:th, 0:tw] + 0.5
    xs = (ii / tw * W - W / 2.0) * PX
    ys = (H * 0.42 - jj / th * H) * PX
    return xs, ys, d, (tw, th)


def _inside_tex(face, img):
    """The painted inside of a face, in the hands' manner: soft noise ramps and grain, darker toward the rim."""
    xs, ys, d, (tw, th) = _fine_field(img)
    seed = {'oak': 61, 'iron': 62, 'hide': 63, 'crystal': 64}[face]
    rng = np.random.default_rng(seed)
    if face == 'oak':
        # vertical planks: wavy grain streaks, each board its own tone, dark seams and a few knots
        n = HR._fbm(th, tw, seed, feat=10, aniso=(0.25, 6.0))
        board = np.floor((xs + 0.4) / 0.092).astype(int)
        tone = np.array([0.92, 1.04, 0.97, 1.08, 0.9, 1.0, 1.05, 0.95, 1.0])[board % 9]
        col = HR._ramp(n, ['#2a1a12', '#3e281a', '#4e3220', '#5e3e28']) * tone[..., None]
        fx = ((xs + 0.4) / 0.092) % 1.0
        seam = np.clip(1 - np.minimum(fx, 1 - fx) * 0.092 / 0.0035, 0, 1)
        col = col * (1 - 0.75 * seam[..., None])
        for _ in range(4):
            kx, ky = rng.uniform(-0.2, 0.2), rng.uniform(-0.25, 0.2)
            r = np.hypot((xs - kx) * 1.6, ys - ky)
            k = np.clip(1 - r / 0.014, 0, 1) ** 0.7
            ring = 0.5 + 0.5 * np.cos(r * 900)
            col = col * (1 - k[..., None] * (0.5 + 0.2 * ring[..., None]))
        rough, metal = 0.85, 0.0
    elif face == 'iron':
        n = HR._fbm(th, tw, seed, feat=14, aniso=(0.35, 4.0))
        col = HR._ramp(n, ['#24262e', '#30323c', '#3c3e4a', '#4a4c58'])
        g = HR._fbm(th, tw, seed + 3, feat=16)
        k = np.clip((g - 0.7) / 0.2, 0, 1)[..., None] * 0.6               # rust and grime blotches
        col = col * (1 - k) + HR.hexc('#3a2a22') * k
        for _ in range(26):                                                # fine bright scratches
            y0, x0 = rng.integers(0, th), rng.integers(0, tw); L = rng.integers(10, 30); sl = rng.uniform(-0.4, 0.4)
            for i in range(L):
                yy, xx = int(y0 + i * sl) % th, (x0 + i) % tw
                col[yy, xx] = col[yy, xx] * 0.5 + HR.hexc('#7a7e8c') * 0.5
        rough, metal = 0.5, 0.6
    elif face == 'hide':
        # rawhide stretched over a frame: mottled, darker in creases, laced round the edge
        n = HR._fbm(th, tw, seed, feat=12)
        col = HR._ramp(n, ['#3a2618', '#4a3020', '#5a3c26', '#6a4a30'])
        cr = HR._fbm(th, tw, seed + 7, feat=5)
        crease = np.clip(1 - np.abs(cr - 0.5) / 0.03, 0, 1)
        col = col * (1 - 0.3 * crease[..., None])
        lace = np.clip(1 - np.abs(d - 1.6) / 0.45, 0, 1)                   # lacing 1.6 sprite px inside the edge
        along = (np.arctan2(ys + 0.05, xs) * 26) % 1.0
        stitch = lace * (along < 0.55)
        col = col * (1 - stitch[..., None]) + HR.hexc('#c8b48a') * stitch[..., None] * 0.85
        rough, metal = 0.9, 0.0
    else:   # crystal: deep blue glassy slab, its facet ridges as the sprite has them (a centre line and a chevron)
        n = HR._fbm(th, tw, seed, feat=18)
        col = HR._ramp(n, ['#14244a', '#1c3264', '#28447e', '#365a9a'])
        side = np.where(xs < 0, 0.85, 1.05)
        col = col * side[..., None]
        ridge = np.minimum(np.abs(xs), np.abs(ys - (-0.06 + 0.35 * np.abs(xs))))
        r = np.clip(1 - ridge / 0.004, 0, 1)
        col = col * (1 - r[..., None]) + HR.hexc('#8ab4e8') * r[..., None]
        vein = np.clip(1 - np.abs(HR._fbm(th, tw, seed + 9, feat=8) - 0.5) / 0.015, 0, 1) * 0.35
        col = col * (1 - vein[..., None]) + HR.hexc('#a8d0f8') * vein[..., None]
        rough, metal = 0.3, 0.2
    # the rim's shadow, a dark worn border (as the sprite's back had) and a little wear on everything
    shade = 0.62 + 0.38 * np.clip(d / 4.0, 0, 1)
    col = col * shade[..., None]
    border = np.clip((1.45 - d) / 0.3, 0, 1)[..., None]
    col = col * (1 - border) + HR.hexc('#140e0c') * border
    col = HR._grain(col, seed, 3)
    return Material('fine_inside_' + face, to_img(col.astype(np.uint8)), rough=rough, metal=metal)


def _inside(mesh, mat, img):
    """The inside surface: each opaque pixel's back face (as before), UV'd onto the fine painted texture."""
    a = np.asarray(img)[:, :, 3] > 100
    H, W = a.shape
    cx, cy = W / 2.0, H * 0.42
    for j in range(H):
        for i in range(W):
            if not a[j, i]:
                continue
            xs = ((i - cx) * PX, (i + 1 - cx) * PX); ys = ((cy - j) * PX, (cy - j - 1) * PX)
            c = [(xs[0], ys[0]), (xs[1], ys[0]), (xs[1], ys[1]), (xs[0], ys[1])]
            uv = [(i / W, j / H), ((i + 1) / W, j / H), ((i + 1) / W, (j + 1) / H), (i / W, (j + 1) / H)]
            B = [np.array([x, y, zb(x, y)]) for x, y in c]
            mesh.quad(mat, B[0], B[1], B[2], B[3], uv[0], uv[1], uv[2], uv[3])


def _ribbon(mesh, mat, x0, x1, y, w, lift, thick, n=14, edge=None):
    """A flat band laid across the inside (following its bow) from x0 to x1, centred on row y: its outer face,
    two long edges and the ends. UVs at the fine density, so it shows its texture at the hands' scale."""
    xs = np.linspace(x0, x1, n + 1)
    edge = edge or mat
    def P(x, yy, h):
        return np.array([x, yy, zb(x, yy) - lift - h])
    for k in range(n):
        xa, xb = xs[k], xs[k + 1]
        ua, ub = (xa - x0) * FINE / mat.tw, (xb - x0) * FINE / mat.tw
        v0, v1 = 0.0, w * FINE / mat.th
        t = [P(xa, y + w / 2, thick), P(xb, y + w / 2, thick), P(xb, y - w / 2, thick), P(xa, y - w / 2, thick)]
        mesh.quad(mat, t[0], t[1], t[2], t[3], (ua, v0), (ub, v0), (ub, v1), (ua, v1))
        for yy in (y + w / 2, y - w / 2):
            q = [P(xa, yy, 0), P(xb, yy, 0), P(xb, yy, thick), P(xa, yy, thick)]
            if yy < y:
                q = q[::-1]
            mesh.ppoly(edge, q)
    for x in (x0, x1):
        q = [P(x, y + w / 2, 0), P(x, y + w / 2, thick), P(x, y - w / 2, thick), P(x, y - w / 2, 0)]
        mesh.ppoly(edge, q if x == x0 else q[::-1])


def _pillow(mesh, mat, x0, x1, y, w, lift, thick, nx=18, ny=6):
    """A padded cushion on the inside: puffed up in the middle, pressed flat at its edges (no sides needed)."""
    us, vs = np.linspace(-1, 1, nx + 1), np.linspace(-1, 1, ny + 1)
    def P(u, v):
        x, yy = (x0 + x1) / 2 + u * (x1 - x0) / 2, y + v * w / 2
        h = thick * max(0.0, 1 - abs(u) ** 6) ** 0.5 * max(0.0, 1 - abs(v) ** 3) ** 0.5
        return np.array([x, yy, zb(x, yy) - lift - h])
    UV = lambda u, v: ((u + 1) / 2 * (x1 - x0) * FINE / mat.tw, (1 - v) / 2 * w * FINE / mat.th)
    for i in range(nx):
        for j in range(ny):
            a, b = us[i], us[i + 1]; c, e = vs[j + 1], vs[j]
            mesh.quad(mat, P(a, c), P(b, c), P(b, e), P(a, e), UV(a, c), UV(b, c), UV(b, e), UV(a, e))


def _stitched_leather(name, seed, base, dark, w_m, l_m):
    """A strap's leather: mottled, with a row of stitches along each edge (texture laid along the strap)."""
    tw, th = int(l_m * FINE), int(w_m * FINE)
    n = HR._fbm(th, tw, seed, feat=6, aniso=(4.0, 0.5))
    a = HR._ramp(n, [dark, base, '#5a3e2e'])
    yy, xx = np.mgrid[0:th, 0:tw] + 0.5
    for ey in (th * 0.16, th * 0.84):
        on = (np.abs(yy - ey) < 0.9) & (((xx / 7.0) % 1.0) < 0.6)
        a[on] = a[on] * 0.3 + HR.hexc('#c8b48a') * 0.55
    edge = np.clip(1 - np.minimum(yy, th - yy) / 2.0, 0, 1)
    a = a * (1 - 0.45 * edge[..., None])
    return Material(name, to_img(HR._grain(a, seed, 3).astype(np.uint8)), rough=0.8)


def _rivet(mesh, mat, x, y, lift, r=0.0065, h=0.0045):
    """A domed rivet head standing on the inside."""
    m = np.eye(4); m[:3, 0], m[:3, 1], m[:3, 2], m[:3, 3] = (1, 0, 0), (0, 0, -1), (0, 1, 0), (x, y, zb(x, y) - lift)
    prof = [(r, 0.0)] + [(r * math.cos(t), h * math.sin(t)) for t in np.linspace(0.3, math.pi / 2 * 0.95, 4)]
    mesh.lathe(mat, prof, 8, m, cap_bottom=False, top_peak=(0, h, 0))


def face_part(face):
    """The body of the shield (front art and edges as sprite blocks), its inside drawn like the hands, and the
    fittings on the inside: the hand grip on the upper strap, a quilted arm pad under the lower strap."""
    face_img = load('face_' + face)
    f_m = Material('shield_face_' + face, face_img, rough=0.8)
    body = Mesh('Face')
    extrude(body, f_m, face_img, lambda x, y: bow(x, y, W_HALF) + T_FACE, lambda x, y: bow(x, y, W_HALF) - T_FACE)
    inside = Mesh('Inside')
    fit = Mesh('Fittings', outline=0.003)
    with _Fine():
        _inside(inside, _inside_tex(face, face_img), face_img)
        leather = _stitched_leather('fine_strap', 71, '#4a3226', '#2a1c16', STRAP_W, 2 * STRAP_X)
        edge = HR._mat('fine_strap_edge', ['#2a1c16', '#34241c'], [60, 40], 72, size=4, rough=0.85)
        brass = HR._mat('fine_brass', ['#b8944e', '#d4b062', '#8a6c38', '#e4c478'], [45, 25, 20, 10], 14, size=8,
                        rough=0.3, metal=0.8)
        iron = HR._steel('fine_iron', 73, size=8, light='#8a8e9c', mid='#6e7282', dark='#50525e')
        wrap = HR._bands('fine_grip_wrap', ['#3a2a26', '#3a2a26', '#2a1e1a', '#4a362e', '#4a362e', '#2a1e1a'], 74)
        pad = HR._quilt('fine_arm_pad', '#5e2224', '#3a1416', 75, size=6)
        # the two straps (enarmes), riveted at both ends with brass
        for sy in STRAP_Y:
            _ribbon(fit, leather, -STRAP_X, STRAP_X, sy, STRAP_W, 0.0, 0.0045, edge=edge)
            for sx in (-STRAP_X + 0.014, STRAP_X - 0.014):
                for dy in (-STRAP_W * 0.25, STRAP_W * 0.25):
                    _rivet(fit, brass, sx, sy + dy, 0.0045, r=0.0048, h=0.0035)
        # the lower strap rides on a quilted pad, where the forearm rests (the gauntlet's red gambeson)
        py = STRAP_Y[1]
        _pillow(fit, pad, -STRAP_X + 0.02, STRAP_X - 0.02, py, STRAP_W * 2.3, 0.0045, 0.014)
        _ribbon(fit, leather, -0.05, 0.05, py, STRAP_W, 0.017, 0.003, edge=edge)
        bx = 0.055                                                          # its buckle and the strap's tail
        m = np.eye(4); m[:3, 3] = (bx, py, zb(bx, py) - 0.021)
        fit.box(brass, (0.012, STRAP_W + 0.008, 0.004), m)
        _ribbon(fit, leather, bx + 0.004, bx + 0.045, py, STRAP_W * 0.8, 0.017, 0.003, n=4, edge=edge)
        # the hand grip: a leather-wrapped bar on two iron posts over the upper strap, brass caps at its ends
        gy, gz, gx = GRIP_Y, GRIP_Z, GRIP_X
        fit.tube(wrap, [(-gx - 0.012, gy, gz), (gx + 0.012, gy, gz)], [0.019, 0.019], sides=10)
        for sx in (-1, 1):
            x = sx * (gx + 0.012)
            fit.tube(brass, [(x, gy, gz), (x + sx * 0.008, gy, gz)], [0.021, 0.017], sides=10)
            bz = zb(sx * gx, gy) - 0.0045
            fit.tube(iron, [(sx * gx, gy, bz), (sx * gx, gy, gz)], [0.012, 0.009], sides=6)
            m = np.eye(4); m[:3, 3] = (sx * gx, gy, bz - 0.001)
            fit.box(iron, (0.03, STRAP_W + 0.004, 0.003), m)                # its foot plate on the strap
            _rivet(fit, iron, sx * gx, gy, 0.0075, r=0.005, h=0.003)
    root = Node('ShieldFace')
    root.add(Node('Face', body), Node('Inside', inside), Node('Fittings', fit))
    return root


def _rim_inside(rim, img):
    """The rim's inside face: worn metal in the rim's own colour, softly brushed along its length, catching light
    along its middle and darkening to a fine dark border at both edges (so the band reads, not its pixel steps)."""
    xs, ys, d, (tw, th) = _fine_field(img)
    a = np.asarray(img).astype(float)
    mean = a[a[:, :, 3] > 100][:, :3].mean(0)
    seed = 81 + RIMS.index(rim)
    n = HR._fbm(th, tw, seed, feat=12, aniso=(0.5, 2.0))
    col = mean[None, None] * (0.72 + 0.5 * n)[..., None]
    g = HR._fbm(th, tw, seed + 4, feat=14)
    k = np.clip((g - 0.72) / 0.18, 0, 1)[..., None] * 0.5                 # grime
    col = col * (1 - k) + mean * 0.4 * k
    # the band's own edges: the outer edge from the distance field, the inner one where the rim's pixels end
    inner = np.asarray(Image.fromarray(((np.asarray(img)[:, :, 3] > 100) * 255).astype(np.uint8)).resize(
        (tw, th), Image.BILINEAR), float) / 255.0
    lip = np.clip((1.45 - d) / 0.3, 0, 1) + np.clip((0.75 - inner) / 0.25, 0, 1)
    lit = np.clip(np.minimum(d - 1.0, 1.0), 0, 1) * 0.12
    col = col * (1 + lit[..., None])
    col = col * (1 - np.clip(lip, 0, 1)[..., None]) + HR.hexc('#141014') * np.clip(lip, 0, 1)[..., None]
    col = HR._grain(col, seed, 3)[:, ::-1]                       # mirrored, like the back UVs (seen from behind)
    return Material('fine_rim_' + rim, to_img(np.clip(col, 0, 255).astype(np.uint8)), rough=0.45,
                    metal={'bronze': 0.75}.get(rim, 0.6))


def rim_part(rim):
    rim_img = load('rim_' + rim)
    r_m = Material('shield_rim_' + rim, rim_img, rough=0.5, metal=0.3)
    rim_m = Mesh('Rim')
    with _Fine():
        b_m = _rim_inside(rim, rim_img)
    extrude(rim_m, r_m, rim_img, lambda x, y: bow(x, y, W_HALF) + T_FACE + 0.012,
            lambda x, y: bow(x, y, W_HALF) - T_FACE - 0.004, back_mat=b_m)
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
