"""Spore Puffer in 3D, built from the sprite's own art (frame 0 of `assets/sprites/spore_puffer.png`).

    python3 tools/models/spore_rig.py [out_dir]        (needs numpy, Pillow and scipy)

Writes spore_puffer.glb (default: assets/models/enemies/).

The sprite is a front view: a round, spiked spore head with a band of three glowing eyes, floating over a skirt
of long hanging tentacles with hooked, lime-green tips. The model keeps the sprite's size and place (pixel_size
0.022, the quad's middle 0.7 m above the enemy's origin, which floats at hover height):
    - the head is an ellipsoid painted from the drawing: from the front it is the sprite (the art projected
      straight on), round the back it is the same skin with the eye band painted out, and the drawn baked light is
      partly taken out so the room's lights shade it instead
    - the drawing's spikes become a crown of green cones (a pole spike and two rings round the top)
    - the three eyes are balls set into the drawn eye band, each with a glowing green pupil that can dilate
    - underneath, a puckered mouth between the tentacles, where a spore pod swells before it is spat out
      (the game launches the pod from Enemy.center(), right below the mouth)
    - eight tentacles, an inner ring of pale ones and an outer ring of dark teal ones that splay wider (the sprite's
      pale front and dark outer tentacles), each a tube on a chain of six joints ending in a lime hooked tip

It is one skinned mesh on a skeleton:
    Body                the whole creature, at the head's centre (bob, tilt)
      Head              the head (swells and squeezes)
        Mouth           the mouth under the head (dilates)
        Pod             the spore pod (kept inside the head, drawn down into the mouth to fire)
        Pupil0..2       the pupils (dilate)
      T<i>_0 .. T<i>_5  each tentacle's joints, root to tip (i: 0-3 inner, 4-7 outer)

The model faces +Z with its origin at the enemy's origin. Clips (game names in brackets): float [float],
charge_spore [charge_spore] (the pod leaves at 1.0 s), stunned [stunned], die (the death clip), spin_web [the Web state's charge_spore]
(the spore web spun between three spat pods and kicked at 2.4 s).
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, write_glb

HERE = os.path.dirname(os.path.abspath(__file__))
SPRITE = os.path.join(HERE, '..', '..', 'assets', 'sprites', 'spore_puffer.png')
FW, FH = 72, 112              # one frame of the sheet
M_PER_PX = 0.022              # the sprite's pixel_size in the scene
QUAD_Y = 0.7                  # the sprite quad's middle, above the enemy's origin
CX = 36.0                     # sprite x at the model's x = 0
HEAD_PX = (36.0, 27.0)        # the head's middle in the drawing
HEAD_R_PX = (23.0, 20.5)      # its radii (inside the outline): across, up
DEPTH = 0.97                  # the head's depth as a share of its width
OUTLINE = 0.018               # hull outline, metres
EYES_PX = [(28.5, 38.5), (36.5, 38.5), (44.5, 38.5)]
EYE_R = 0.072
PUPIL_R = 0.03
EYE_BAND = (22, 33, 52, 44)   # x0, y0, x1, y1: the eye band, painted out on the back
SPIKE_GREENS = {(0x61, 0x9d, 0x3b), (0x6a, 0x9e, 0x5a), (0x7e, 0xc1, 0x46)}
DELIGHT = 0.55                # how much of the drawing's baked light is taken out of the head skin
TEX_W, TEX_H = 160, 80        # the head skin (longitude x latitude), about one texel per sprite pixel
MOUTH_R = 0.12                # the mouth's ring
POD_R = 0.2                   # the spore pod (the flying pod in spore_cloud.gd is 0.22)
SEGS = [0.0, 0.17, 0.34, 0.51, 0.68, 0.85]   # where each tentacle's joints sit along it (0 root, 1 tip)
FLARE_W = [0.6, 0.2, 0.1, 0.05, 0.05, 0.0]   # a flare swings the tentacle out from its root
CURL_W = [0.05, 0.1, 0.15, 0.2, 0.25, 0.25]  # a curl bends it more toward the tip
TIP_FROM = 0.86               # the lime tip and its hook start here

GLOW_GREEN = (0.55, 1.0, 0.38)
# the spore web while it is spun (SporeWeb: CORNERS, HOLD_SPREAD, HOLD_UP, HOLD_AHEAD, SPIT_AT, SPIN_FROM, SPIN_TO,
# KICK_AT): its pods' rest corners (x right as the web travels, so mirrored here), its hub's height, and the timeline
WEB_CORNERS = [(-1.9, -0.9), (1.9, -0.9), (0.0, 1.4)]
WEB_HUB_Y = (-0.9 - 0.9 + 1.4) / 3.0 - 0.15
WEB_SPREAD, WEB_UP, WEB_AHEAD = 0.6, 0.42, 1.3
WEB_SPIT_AT = (0.45, 0.65, 0.85)
WEB_SPIN_FROM, WEB_SPIN_TO, WEB_KICK_AT = 1.1, 2.1, 2.4
# the death clip's timeline (the scene's EnemyModel death_thud, death_cue_at and death_pop mirror it): it hits the
# floor at DIE_LAND, lies still, starts swelling at DIE_SWELL and bursts at DIE_POP
DIE_LAND, DIE_SWELL, DIE_POP = 0.45, 1.7, 3.4


def px_to_m(x, y):
    return np.array([(x - CX) * M_PER_PX, QUAD_Y + (FH / 2 - y) * M_PER_PX])


HC = np.array([0.0, px_to_m(*HEAD_PX)[1], 0.0])          # head centre
RX, RY = HEAD_R_PX[0] * M_PER_PX, HEAD_R_PX[1] * M_PER_PX
RZ = RX * DEPTH


def hexc(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], float)


def ramp(t, a, b):
    return min(1.0, max(0.0, (t - a) / (b - a)))


def ease(x):
    x = min(1.0, max(0.0, x))
    return x * x * (3 - 2 * x)


def bump(t, a, b):
    """0 -> 1 -> 0 over [a, b]."""
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a))


def qaxis(axis, deg):
    axis = np.asarray(axis, float)
    n = np.linalg.norm(axis)
    if n < 1e-9 or abs(deg) < 1e-9:
        return np.array([0.0, 0.0, 0.0, 1.0])
    axis = axis / n
    h = math.radians(deg) / 2
    return np.array([*(axis * math.sin(h)), math.cos(h)])


def qmul(a, b):
    x1, y1, z1, w1 = a
    x2, y2, z2, w2 = b
    return np.array([w1 * x2 + x1 * w2 + y1 * z2 - z1 * y2, w1 * y2 - x1 * z2 + y1 * w2 + z1 * x2,
                     w1 * z2 + x1 * y2 - y1 * x2 + z1 * w2, w1 * w2 - x1 * x2 - y1 * y2 - z1 * z2])


# ===================================================================== the drawing
def load_frame():
    im = Image.open(SPRITE).convert('RGBA').crop((0, 0, FW, FH))
    return np.array(im).astype(float)


def head_sources(a):
    """The head skin as two images in sprite space: the front (the drawing, spikes painted out, light partly taken
    out) and the back (the same, with the eye band painted out too)."""
    rgb, alpha = a[:, :, :3], a[:, :, 3]
    yy, xx = np.mgrid[0:FH, 0:FW]
    inside = ((xx - HEAD_PX[0]) / (HEAD_R_PX[0] - 1)) ** 2 + ((yy - HEAD_PX[1]) / (HEAD_R_PX[1] - 1)) ** 2 <= 1.0
    black = rgb.sum(2) < 30
    green = np.zeros((FH, FW), bool)
    for c in SPIKE_GREENS:
        green |= np.all(np.abs(rgb - np.array(c)) < 4, axis=2)
    good = inside & (alpha > 0) & ~black & ~green & (yy < HEAD_PX[1] + HEAD_R_PX[1] - 3)
    # the eyes' own black outline is part of the band: keep it (it isn't the head's outline)
    band = (xx >= EYE_BAND[0]) & (xx < EYE_BAND[2]) & (yy >= EYE_BAND[1]) & (yy < EYE_BAND[3])
    good |= band & inside & black

    def fill(img, ok):
        _, (iy, ix) = ndimage.distance_transform_edt(~ok, return_indices=True)
        return img[iy, ix]

    front = fill(rgb, good)
    # take some of the drawn light out: the skin's brightness, blurred wide, against its average
    lum = front @ np.array([0.3, 0.55, 0.15])
    skin = good & ~band & (lum > 70)
    w = ndimage.gaussian_filter(skin.astype(float), 5)
    s = ndimage.gaussian_filter(np.where(skin, lum, 0.0), 5) / np.maximum(w, 1e-3)
    target = np.median(lum[skin])
    k = np.clip((target / np.maximum(s, 1.0)) ** DELIGHT, 0.75, 1.35)
    front = np.clip(front * k[:, :, None], 0, 255)
    # the back: the eye band painted over with the skin just above it, flipped
    back = front.copy()
    x0, y0, x1, y1 = EYE_BAND
    h = y1 - y0
    back[y0:y1, x0:x1] = front[y0 - h:y0, x0:x1][::-1]
    return front, back


def head_texture(front, back):
    """Longitude x latitude skin for the head ellipsoid: u = 0.5 faces +Z, v = 0 at the top."""
    tex = np.zeros((TEX_H, TEX_W, 3))
    th0 = math.radians(52)
    for j in range(TEX_H):
        phi = (j + 0.5) / TEX_H * math.pi
        for i in range(TEX_W):
            az = ((i + 0.5) / TEX_W - 0.5) * math.tau
            d = np.array([math.sin(phi) * math.sin(az), math.cos(phi), math.sin(phi) * math.cos(az)])
            src = front if d[2] >= 0 else back
            th = math.acos(min(1.0, abs(d[2])))
            # straight-on projection for the face, easing out to the rim so the edge isn't one smeared pixel
            rho = math.sin(th) if th < th0 else math.sin(th0) + (0.88 - math.sin(th0)) * (th - th0) / (math.pi / 2 - th0)
            s = math.hypot(d[0], d[1])
            ux, uy = (d[0] / s, d[1] / s) if s > 1e-6 else (0.0, 0.0)
            x = HEAD_PX[0] + rho * (HEAD_R_PX[0] - 0.5) * ux
            y = HEAD_PX[1] - rho * (HEAD_R_PX[1] - 0.5) * uy
            tex[j, i] = src[int(np.clip(round(y - 0.5), 0, FH - 1)), int(np.clip(round(x - 0.5), 0, FW - 1))]
    # the underside round the mouth: darker, folded skin
    for j in range(TEX_H):
        phi = (j + 0.5) / TEX_H * math.pi
        k = ramp(math.degrees(phi), 150, 172)
        tex[j] = tex[j] * (1 - 0.45 * k) + hexc('1f4247') * 0.45 * k
    return Image.fromarray(np.dstack([tex, np.full((TEX_H, TEX_W), 255.0)]).astype(np.uint8), 'RGBA')


def tentacle_texture(pale, seed):
    """16 (round) x 64 (along) pixels: the sprite's tentacle colours with a lit stripe and a dark stripe down it
    (as drawn), uneven rings, and the lime hooked tip."""
    rng = np.random.default_rng(seed)
    if pale:
        cols = [hexc(c) for c in ('adbdad', '8d9f95', '6d807d', '4c6265')]
    else:
        cols = [hexc(c) for c in ('3d6c65', '2e5756', '1f4247', '112d38')]
    W, H = 16, 64
    t = np.zeros((H, W, 3))
    ring = np.zeros(H)
    for y in range(H):
        if rng.random() < 0.18:
            ring[y] = 1
    for y in range(H):
        for x in range(W):
            u = x / W
            band = 0 if 0.05 <= u < 0.3 else (1 if (u < 0.05 or 0.3 <= u < 0.55 or u >= 0.92) else 2)
            if 0.7 <= u < 0.85:
                band = 3
            band = min(3, band + int(ring[y] and rng.random() < 0.7))
            t[y, x] = cols[band]
    tip0 = int(TIP_FROM * H)
    lime, lime_d, deep = hexc('7ec146'), hexc('265424'), hexc('083019')
    for y in range(tip0 - 3, H):
        k = (y - (tip0 - 3)) / (H - tip0 + 3)
        for x in range(W):
            u = x / W
            c = lime if (0.0 <= u < 0.45 and k > 0.15) else lime_d
            if k < 0.2:                                   # a ragged edge where the green starts
                c = c if rng.random() < k * 5 else t[y, x]
            if y >= H - 2:
                c = deep
            t[y, x] = c
    return Image.fromarray(np.dstack([t, np.full((H, W), 255.0)]).astype(np.uint8), 'RGBA')


def solid_texture(hexes):
    """A tiny strip of flat colours, one per texel column (u = (i + 0.5) / n)."""
    cols = [hexc(h) for h in hexes]
    t = np.array([cols], float)
    return Image.fromarray(np.dstack([t, np.full((1, len(cols)), 255.0)]).astype(np.uint8), 'RGBA')


# ===================================================================== geometry
class Builder:
    """Triangles into one Mesh, with each vertex's joints and weights remembered for the binder."""

    def __init__(self, mesh):
        self.mesh = mesh
        self.tag_p, self.tag_j, self.tag_w = [], [], []

    def tri(self, mat, a, b, c, ua, ub, uc, ja, jb, jc, outward_from=None):
        a, b, c = (np.asarray(p, float) for p in (a, b, c))
        if outward_from is not None:
            n = np.cross(b - a, c - a)
            if np.dot(n, (a + b + c) / 3 - np.asarray(outward_from, float)) < 0:
                b, c, ub, uc, jb, jc = c, b, uc, ub, jc, jb
        self.mesh.tri(mat, a, b, c, ua, ub, uc)
        for p, jw in ((a, ja), (b, jb), (c, jc)):
            self.tag_p.append(p)
            js = list(jw.keys())[:4]
            ws = [jw[k] for k in js]
            self.tag_j.append(js + [0] * (4 - len(js)))
            self.tag_w.append(ws + [0.0] * (4 - len(ws)))

    def binder(self):
        P = np.array(self.tag_p)
        J = np.array(self.tag_j, int)
        W = np.array(self.tag_w, float)
        tree = cKDTree(P)

        def bind(pos):
            _, i = tree.query(pos)
            return J[i], W[i]
        return bind


def ellipsoid_point(phi, az, rx=RX, ry=RY, rz=RZ, c=HC):
    return c + np.array([rx * math.sin(phi) * math.sin(az), ry * math.cos(phi), rz * math.sin(phi) * math.cos(az)])


def build_head(B, mat, j_head):
    """The head ellipsoid, UVs matching head_texture()."""
    na, nr = 48, 24
    jw = {j_head: 1.0}
    for r in range(nr):
        p0, p1 = r / nr * math.pi, (r + 1) / nr * math.pi
        for k in range(na):
            a0, a1 = (k / na - 0.5) * math.tau, ((k + 1) / na - 0.5) * math.tau
            u0, u1 = k / na, (k + 1) / na
            v0, v1 = r / nr, (r + 1) / nr
            A, Bp = ellipsoid_point(p0, a0), ellipsoid_point(p0, a1)
            C, D = ellipsoid_point(p1, a1), ellipsoid_point(p1, a0)
            if r > 0:
                B.tri(mat, A, Bp, C, (u0, v0), (u1, v0), (u1, v1), jw, jw, jw, outward_from=HC)
            if r < nr - 1:
                B.tri(mat, A, C, D, (u0, v0), (u1, v1), (u0, v1), jw, jw, jw, outward_from=HC)


def surface_normal(p):
    d = (p - HC) / np.array([RX * RX, RY * RY, RZ * RZ])
    return d / np.linalg.norm(d)


def cone(B, mat, base, axis, r, length, jw, sides=5, twist=0.0, u_side=0.25, u_tip=0.75):
    """A spike: a pointed cone from base along axis (its foot sunk a little into whatever it stands on)."""
    axis = np.asarray(axis, float) / np.linalg.norm(axis)
    side = np.cross(axis, [0.3, 1.0, 0.2]); side /= np.linalg.norm(side)
    up = np.cross(axis, side)
    base = np.asarray(base, float) - axis * r * 0.6
    tip = base + axis * (length + r * 0.6)
    ring = [base + r * (math.cos(twist + k * math.tau / sides) * side + math.sin(twist + k * math.tau / sides) * up)
            for k in range(sides)]
    for k in range(sides):
        a, b = ring[k], ring[(k + 1) % sides]
        lit = k % 2 == 0
        u = (u_tip if lit else u_side, 0.5)
        B.tri(mat, a, b, tip, u, u, u, jw, jw, jw, outward_from=base)


def sphere(B, mat, c, r, jw, uv_fn, segs=10, rings=6, squash=(1.0, 1.0, 1.0)):
    c = np.asarray(c, float)
    sq = np.asarray(squash, float)

    def pt(phi, az):
        return c + r * sq * np.array([math.sin(phi) * math.sin(az), math.cos(phi), math.sin(phi) * math.cos(az)])
    for i in range(rings):
        p0, p1 = i / rings * math.pi, (i + 1) / rings * math.pi
        for k in range(segs):
            a0, a1 = k / segs * math.tau, (k + 1) / segs * math.tau
            A, Bp, C, D = pt(p0, a0), pt(p0, a1), pt(p1, a1), pt(p1, a0)
            if i > 0:
                B.tri(mat, A, Bp, C, uv_fn(A), uv_fn(Bp), uv_fn(C), jw, jw, jw, outward_from=c)
            if i < rings - 1:
                B.tri(mat, A, C, D, uv_fn(A), uv_fn(C), uv_fn(D), jw, jw, jw, outward_from=c)


def torus(B, mat, c, R, r, jw, uv, segs=14, sides=6):
    c = np.asarray(c, float)
    for k in range(segs):
        for s in range(sides):
            pts = []
            for kk, ss in ((k, s), (k + 1, s), (k + 1, s + 1), (k, s + 1)):
                a, b = kk / segs * math.tau, ss / sides * math.tau
                rr = R + r * math.cos(b)
                pts.append(c + np.array([rr * math.cos(a), r * math.sin(b), rr * math.sin(a)]))
            ctr = c + np.array([R * math.cos((k + 0.5) / segs * math.tau), 0, R * math.sin((k + 0.5) / segs * math.tau)])
            u = uv(s / sides)
            B.tri(mat, pts[0], pts[1], pts[2], u, u, u, jw, jw, jw, outward_from=ctr)
            B.tri(mat, pts[0], pts[2], pts[3], u, u, u, jw, jw, jw, outward_from=ctr)


# ===================================================================== the tentacles
def tentacle_specs():
    """(azimuth, outer?, length, seed) for the eight tentacles. Azimuth 0 faces +Z (the front)."""
    specs = []
    for k, deg in enumerate((22, -24, 158, -156)):          # the pale pairs, front and back (the drawing's middle ones)
        specs.append((math.radians(deg), False, 1.36 + 0.05 * ((k * 7) % 3), 11 + k))
    for k, deg in enumerate((68, -70, 112, -110)):          # the dark ones at the sides, splaying wider
        specs.append((math.radians(deg), True, 1.4 + 0.04 * ((k * 5) % 3), 31 + k))
    return specs


def tentacle_path(az, outer, length, seed):
    """Rest path: (s -> point), hanging from the head's underside, splaying out, kinked like the drawing,
    the tip hooking outward."""
    rng = np.random.default_rng(seed)
    phi = math.radians(127 if outer else 151)
    root = ellipsoid_point(phi, az, RX * 0.92, RY * 0.92, RZ * 0.92)
    out_dir = np.array([math.sin(az), 0.0, math.cos(az)])
    side_dir = np.array([math.cos(az), 0.0, -math.sin(az)])
    spread = 0.3 if outer else 0.1
    k1, k2 = rng.uniform(0.6, 1.0), rng.uniform(0, math.tau)
    kinks = rng.uniform(-1, 1, 3)

    def at(s):
        out = spread * s ** 0.8 - (0.0 if outer else 0.05 * math.sin(math.pi * s))
        out += 0.035 * kinks[0] * math.sin(math.tau * 1.3 * s + k2)
        side = 0.05 * kinks[1] * math.sin(math.tau * k1 * s + k2) + 0.03 * kinks[2] * math.sin(math.tau * 2.2 * s)
        y = -length * s
        if s > TIP_FROM:                     # the hooked foot
            h = (s - TIP_FROM) / (1 - TIP_FROM)
            out += 0.13 * h
            y += length * (s - TIP_FROM) * 0.65 * h + 0.03 * h * h
        return root + out_dir * out + side_dir * side + np.array([0.0, y, 0.0])
    return at, out_dir, side_dir


def tentacle_radius(s, outer):
    r0 = 0.07 if outer else 0.064
    r = r0 * (1 - s) + 0.028 * s
    if s < 0.06:                             # a swelling where it leaves the head
        r *= 1 + 0.35 * (1 - s / 0.06)
    if s > 0.9:
        r *= max(0.25, 1 - (s - 0.9) / 0.1 * 0.75)
    return r


def joint_weights(s, chain, body):
    """Blend between neighbouring joints round each joint's pivot."""
    n = len(SEGS)
    k = max(i for i in range(n) if SEGS[i] <= s + 1e-9)
    if k == n - 1:
        f = (s - SEGS[k]) / (1 - SEGS[k])
        return {chain[k]: 1.0} if f >= 0.5 else {chain[k]: 0.5 + f, chain[k - 1]: 0.5 - f}
    f = (s - SEGS[k]) / (SEGS[k + 1] - SEGS[k])
    prev = chain[k - 1] if k > 0 else body
    if f < 0.5:
        return {chain[k]: 0.5 + f, prev: 0.5 - f}
    return {chain[k]: 1.5 - f, chain[k + 1]: f - 0.5}


def build_tentacle(B, mat, at, outer, chain, body, side_dir, claw_mat):
    n_len, sides = 34, 7
    ss = np.linspace(0, 1, n_len + 1)
    pts = [at(s) for s in ss]
    frames = []
    for i, s in enumerate(ss):
        t = pts[min(i + 1, n_len)] - pts[max(i - 1, 0)]
        t /= np.linalg.norm(t)
        a = side_dir - t * np.dot(side_dir, t); a /= np.linalg.norm(a)
        b = np.cross(t, a)
        frames.append((a, b))
    rings = []
    for i, s in enumerate(ss):
        a, b = frames[i]
        r = tentacle_radius(s, outer)
        rings.append([pts[i] + r * (math.cos(k * math.tau / sides) * a + math.sin(k * math.tau / sides) * b)
                      for k in range(sides + 1)])
    for i in range(n_len):
        j0, j1 = joint_weights(ss[i], chain, body), joint_weights(ss[i + 1], chain, body)
        v0, v1 = ss[i], ss[i + 1]
        for k in range(sides):
            u0, u1 = k / sides, (k + 1) / sides
            A, Bq, C, D = rings[i][k], rings[i][k + 1], rings[i + 1][k + 1], rings[i + 1][k]
            ref = (pts[i] + pts[i + 1]) / 2
            B.tri(mat, A, Bq, C, (u0, v0), (u1, v0), (u1, v1), j0, j0, j1, outward_from=ref)
            B.tri(mat, A, C, D, (u0, v0), (u1, v1), (u0, v1), j0, j1, j1, outward_from=ref)
    # the tip's two small claws, spread to each side of the hook
    jt = {chain[-1]: 1.0}
    s0 = 0.93
    base = at(s0)
    t = at(0.985) - base; t /= np.linalg.norm(t)
    for sgn in (-1, 1):
        axis = t * 0.6 + side_dir * sgn * 0.8 + np.array([0, -0.25, 0])
        cone(B, claw_mat, base, axis, 0.016, 0.07, jt, sides=4)


# ===================================================================== the model
def spore_puffer():
    a = load_frame()
    front, back = head_sources(a)
    skin = head_texture(front, back)
    m_head = Material('spore_head', tex=skin)
    m_tent_p = Material('tentacle_pale', tex=tentacle_texture(True, 3))
    m_tent_d = Material('tentacle_dark', tex=tentacle_texture(False, 4))
    m_spike = Material('spike', tex=solid_texture(['3f7a2c', '619d3b', '7ec146', '9ad35e']))
    m_claw = Material('claw', tex=solid_texture(['265424', '3f7a2c', '7ec146', '7ec146']))
    m_lip = Material('lip', tex=solid_texture(['112d38', '1f4247', '2e5756', '4a645b']))
    m_maw = Material('maw', color=(0.2, 0.34, 0.16, 1.0), emissive=(0.38, 0.7, 0.26))
    m_pod = Material('pod', color=(0.35, 0.5, 0.25, 1.0), emissive=(0.5, 0.82, 0.32))
    m_pupil = Material('pupil', color=(0.5, 0.95, 0.4, 1.0), emissive=GLOW_GREEN)
    # the eyeballs: the drawing's own eyes, projected straight on
    eye_img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), 'RGBA')
    m_eye = Material('eye', tex=eye_img)

    mesh = Mesh('SporePuffer', outline=OUTLINE, smooth=True)
    B = Builder(mesh)

    # ---- skeleton
    root = Node('SporePuffer')
    body = root.add(Node('Body', t=HC))
    head = body.add(Node('Head'))
    mouth_at = np.array([0.0, -RY * 0.97, 0.0])
    mouth = head.add(Node('Mouth', t=mouth_at))
    pod = head.add(Node('Pod'))                     # tucked up inside the head at rest
    order = [body, head, mouth, pod]
    eye_c = []
    pupils = []
    for i, (ex, ey) in enumerate(EYES_PX):
        x, y = px_to_m(ex, ey)
        yy = y - HC[1]
        z = RZ * math.sqrt(max(0.0, 1 - (x / RX) ** 2 - (yy / RY) ** 2))
        sp = HC + np.array([x, yy, z])
        n = surface_normal(sp)
        c = sp - n * EYE_R * 0.32
        eye_c.append((c, n))
        pupils.append(head.add(Node('Pupil%d' % i, t=c + n * EYE_R * 0.86 - HC)))
    order += pupils
    specs = tentacle_specs()
    chains, paths = [], []
    for ti, (az, outer, length, seed) in enumerate(specs):
        at, out_dir, side_dir = tentacle_path(az, outer, length, seed)
        paths.append((at, out_dir, side_dir, outer))
        parent, prev = body, HC
        chain = []
        for k, s in enumerate(SEGS):
            p = at(s)
            nd = parent.add(Node('T%d_%d' % (ti, k), t=p - prev))
            chain.append(nd)
            parent, prev = nd, p
        chains.append(chain)
        order += chain
    J = {nd.name: i for i, nd in enumerate(order)}

    # ---- the head
    build_head(B, m_head, J['Head'])
    # spikes: one at the top, a ring of six and a ring of nine below it (the drawing's silhouette shows five)
    jh = {J['Head']: 1.0}
    spikes = [(0.0, 0.0, 1.15)]
    spikes += [(36.0, math.radians(60 * k + 30), 1.0) for k in range(6)]
    spikes += [(70.0, math.radians(40 * k + 10), 0.9) for k in range(9)]
    for deg, az, size in spikes:
        p = ellipsoid_point(math.radians(deg), az)
        n = surface_normal(p)
        cone(B, m_spike, p, n + np.array([0, 0.25, 0]) * (deg > 0), 0.05 * size, 0.1 * size, jh, sides=5,
             twist=az, u_side=0.375, u_tip=0.625)
    # the eyes
    for i, (c, n) in enumerate(eye_c):
        def uv_eye(p):
            sx, sy = p[0] / M_PER_PX + CX, FH / 2 - (p[1] - QUAD_Y) / M_PER_PX
            return ((sx) / FW, (sy) / FH)
        sphere(B, m_eye, c, EYE_R, jh, uv_eye, segs=12, rings=8)
        jp = {J['Pupil%d' % i]: 1.0}
        pc = c + n * EYE_R * 0.86
        sphere(B, m_pupil, pc, PUPIL_R, jp, lambda p: (0.5, 0.5), segs=8, rings=5, squash=(1.0, 1.0, 0.6))
    # the mouth: a puckered lip round a glowing maw
    jm = {J['Mouth']: 1.0}
    mc = HC + mouth_at
    torus(B, m_lip, mc, MOUTH_R, 0.04, jm, lambda f: ((0.5 + 3 * abs(math.cos(f * math.tau)) // 1) / 4, 0.5))
    for k in range(5):                         # puckers round the lip
        az = k * math.tau / 5
        p = mc + np.array([MOUTH_R * math.cos(az), -0.01, MOUTH_R * math.sin(az)])
        sphere(B, m_lip, p, 0.045, jm, lambda q: (0.625, 0.5), segs=6, rings=4)
    ring = [mc + np.array([MOUTH_R * math.cos(k * math.tau / 14), 0.025, MOUTH_R * math.sin(k * math.tau / 14)])
            for k in range(14)]
    deep = mc + np.array([0, 0.09, 0])
    for k in range(14):                        # the maw: a glowing funnel up into the head
        B.tri(m_maw, ring[k], ring[(k + 1) % 14], deep, (0.5, 0.5), (0.5, 0.5), (0.5, 0.5), jm, jm, jm,
              outward_from=mc + np.array([0, 0.4, 0]))
    # the pod
    pc = HC.copy()
    sphere(B, m_pod, pc, POD_R, {J['Pod']: 1.0}, lambda p: (0.5, 0.5), segs=12, rings=7)
    for k in range(6):                         # knobbly
        az = k * math.tau / 6
        p = pc + POD_R * 0.85 * np.array([math.cos(az), 0.3 * (-1) ** k, math.sin(az)])
        sphere(B, m_pod, p, 0.06, {J['Pod']: 1.0}, lambda q: (0.5, 0.5), segs=6, rings=4)

    # ---- the tentacles
    for ti, ((at, out_dir, side_dir, outer), chain) in enumerate(zip(paths, chains)):
        build_tentacle(B, m_tent_d if outer else m_tent_p, at, outer, [J[nd.name] for nd in chain], J['Body'],
                       side_dir, m_claw)

    mesh.binder = B.binder()
    root.add(Node('SporePufferMesh', mesh, skin=order))
    tris = len(B.tag_p) // 3

    # ===================================================================== animation
    specs_dir = [(p[1], p[2], p[3]) for p in paths]       # out_dir, side_dir, outer

    def tentacles(t, flare=0.0, curl=0.0, sway=1.0, period=2.4, limp=0.0, trail=None, speed=1.0):
        """Each joint turns about the tentacle's side axis (outward + / inward -) and its outward axis (sideways),
        a travelling wave running down it."""
        out = {}
        for ti, (o_dir, s_dir, outer) in enumerate(specs_dir):
            ph = ti * 1.7
            for k in range(len(SEGS)):
                depth = k / (len(SEGS) - 1)
                w = math.tau * t / period * speed - 1.1 * k + ph
                bend = flare * FLARE_W[k] - curl * CURL_W[k]       # totals: flare and curl are the tip's turn
                wob = math.sin(w) + 0.35 * math.sin(2 * w + ti)          # a second, faster ripple so it never swings stiffly
                bend += sway * (4.0 + 9.0 * depth) * wob * (1 - limp)
                lat = sway * (3.5 + 7.0 * depth) * (math.sin(w + 1.3 + ti) + 0.3 * math.sin(2 * w + 2.1 * ti)) * (1 - limp)
                lat += limp * 2.0 * math.sin(math.tau * t / 1.2 + ti + k)
                # outward swing = turning about the side axis so the lower end moves along out_dir
                q = qmul(qaxis(s_dir, -bend), qaxis(o_dir, lat))
                if trail is not None:
                    q = qmul(qaxis(np.cross([0, 1, 0], trail), trail_amt(k)), q)
                out['T%d_%d' % (ti, k)] = {'Q': q}
        return out

    def trail_amt(k):
        return 0.0

    def merge(*ds):
        o = {}
        for d in ds:
            for k, v in d.items():
                o.setdefault(k, {}).update(v)
        return o

    def pod_hidden():
        return {'Pod': {'s': (0.4, 0.4, 0.4)}}

    def float_(t):                  # 2.4 s loop: a slow jellyfish pulse: the head bobs up as the tentacles push in
        L = 2.4
        u = (t % L) / L
        push = math.sin(math.tau * u)                       # + : tentacles drawn in, head lifting
        bob = 0.045 * math.sin(math.tau * u - 0.6)
        breath = 0.025 * math.sin(math.tau * u * 2 + 0.4)
        look = 4.0 * math.sin(math.tau * t / L)
        o = {'Body': {'t': (0, bob, 0), 'Q': qmul(qaxis((0, 1, 0), look), qaxis((1, 0, 0), 2.5 * math.sin(math.tau * u + 1.0)))},
             'Head': {'s': (1 + breath, 1 - breath * 0.6, 1 + breath)},
             'Mouth': {'s': (1 + 0.08 * push, 1, 1 + 0.08 * push)}}
        for i in range(3):
            o['Pupil%d' % i] = {'s': (1, 1, 1)}
        return merge(o, pod_hidden(), tentacles(t, flare=-9 * push, curl=6 * math.sin(math.tau * u - 0.9), sway=1.0, period=L))

    def charge_spore(t):            # pod leaves at 1.0 s: it swells and throbs, the tentacles open out and up like an umbrella
        #                             to bare the glowing mouth, the pod drawn down into it and the mouth tipped toward you;
        #                             then the tentacles snap shut and the head squeezes to spit it
        swell = ease(ramp(t, 0.0, 0.85))
        throb = bump(t, 0.25, 0.5) * 0.4 + bump(t, 0.5, 0.7) * 0.6 + bump(t, 0.7, 0.88) * 0.9
        hold = ramp(t, 0.8, 0.95) * (1 - ramp(t, 0.98, 1.0))
        spit = ramp(t, 0.98, 1.04)
        settle = ease(ramp(t, 1.1, 1.6))
        pre = swell * (1 - spit)
        squeeze = spit * (1 - settle)
        tremble = 0.01 * math.sin(t * 90) * hold
        sc = 1 + 0.12 * pre + 0.03 * throb * (1 - spit) - 0.14 * squeeze
        sy = 1 + 0.1 * pre + 0.03 * throb * (1 - spit) - 0.22 * squeeze
        tip = -14 * pre - 6 * squeeze + 0 * settle                       # mouth turned toward the player (+Z)
        o = {'Body': {'t': (tremble, -0.08 * pre + 0.16 * squeeze, -0.05 * pre - 0.12 * squeeze),
                      'Q': qaxis((1, 0, 0), tip)},
             'Head': {'s': (sc, sy, sc)},
             'Mouth': {'s': (1 + 0.9 * pre - 0.5 * squeeze, 1 + 0.3 * pre, 1 + 0.9 * pre - 0.5 * squeeze)},
             'Pod': {'t': (0, -RY * 0.92 * ease(ramp(t, 0.15, 0.9)) * (1 - spit), 0),
                     's': tuple([0.4 + 0.6 * ease(ramp(t, 0.1, 0.9)) * (1 - spit) + 0.001] * 3)}}
        for i in range(3):
            d = 1 + 0.5 * pre + 0.2 * throb
            o['Pupil%d' % i] = {'s': (d, d, 1)}
        return merge(o, tentacles(t, flare=32 * pre - 22 * squeeze, curl=-26 * pre + 18 * squeeze,
                                  sway=0.4 + 0.6 * settle + 0.8 * hold, period=0.5 if hold else 2.4))

    def stunned(t):                 # 1.2 s loop: sagging and lolling, tentacles limp, the eyes shrunk to pinpricks
        a = math.tau * t / 1.2
        o = {'Body': {'t': (0.03 * math.sin(a), -0.14 + 0.02 * math.sin(2 * a), 0.02 * math.cos(a)),
                      'Q': qmul(qaxis((0, 0, 1), 12 * math.sin(a)), qaxis((1, 0, 0), 10 + 4 * math.cos(a)))},
             'Head': {'s': (1.03, 0.95, 1.03)},
             'Mouth': {'s': (0.8, 1, 0.8)}}
        for i in range(3):
            o['Pupil%d' % i] = {'s': (0.45, 0.45, 1)}
        return merge(o, pod_hidden(), tentacles(t, flare=-5, curl=-4, sway=0.3, limp=0.6, period=1.2))

    # ---- the spore web (SporeWeb / AbSporeWeb; the times match SporeWeb's SPIT_AT .. KICK_AT): it spits three pods
    #      one after another, they hover apart in front of it, the two front tentacles whirl round between them spinning
    #      the web, then every tentacle draws back and whips forward to kick the web at you
    roots = [np.asarray(p[0](0.0)) for p in paths]
    rest_dir = [(np.asarray(p[0](0.97)) - roots[i]) for i, p in enumerate(paths)]
    hub = np.array([0.0, WEB_UP + WEB_HUB_Y * WEB_SPREAD, WEB_AHEAD])      # the web's hub, in the model's frame
    pods = [np.array([-c[0] * WEB_SPREAD, WEB_UP + c[1] * WEB_SPREAD, WEB_AHEAD]) for c in WEB_CORNERS]

    def aim(ti, target, w):
        """Turn tentacle ti at its root so it points at target (a share w of the way)."""
        a = rest_dir[ti] / np.linalg.norm(rest_dir[ti])
        b = np.asarray(target, float) - roots[ti]
        b /= np.linalg.norm(b)
        ang = math.degrees(math.acos(max(-1.0, min(1.0, float(np.dot(a, b))))))
        return qaxis(np.cross(a, b), ang * w)

    def spin_web(t):
        spits = [bump(t, s - 0.16, s + 0.1) for s in WEB_SPIT_AT]           # a squeeze for each pod
        squeeze = max(spits)
        nxt = next((s for s in WEB_SPIT_AT if t < s + 0.02), None)          # the pod being pushed into the mouth
        pod_k = ease(ramp(t, nxt - 0.2, nxt - 0.02)) if nxt is not None else 0.0
        swell = ease(ramp(t, 0.0, 0.35)) * (1 - ease(ramp(t, 0.9, 1.1)))
        spin = ease(ramp(t, 0.95, 1.2)) * (1 - ease(ramp(t, WEB_SPIN_TO - 0.05, WEB_SPIN_TO + 0.1)))
        coil = ease(ramp(t, WEB_SPIN_TO, WEB_KICK_AT - 0.1))
        kick = ease(ramp(t, WEB_KICK_AT - 0.1, WEB_KICK_AT))
        settle = ease(ramp(t, WEB_KICK_AT + 0.1, 3.0))
        lean = -8 * coil * (1 - kick) + 14 * kick * (1 - settle)          # leans back to wind up, forward with the kick
        o = {'Body': {'t': (0, 0.05 * squeeze - 0.06 * coil * (1 - kick) + 0.05 * kick * (1 - settle),
                            -0.12 * coil * (1 - kick) + 0.1 * kick * (1 - settle)),
                      'Q': qaxis((1, 0, 0), -6 * swell + 4 * spin + lean)},
             'Head': {'s': (1 + 0.06 * swell - 0.1 * squeeze, 1 + 0.05 * swell - 0.14 * squeeze, 1 + 0.06 * swell - 0.1 * squeeze)},
             'Mouth': {'s': (1 + 0.5 * swell + 0.5 * pod_k - 0.3 * squeeze, 1, 1 + 0.5 * swell + 0.5 * pod_k - 0.3 * squeeze)},
             'Pod': {'t': (0, -RY * 0.92 * pod_k, 0), 's': tuple([0.4 + 0.45 * pod_k + 0.001] * 3)}}
        for i in range(3):
            d = 1 + 0.3 * swell + 0.4 * spin + 0.3 * coil
            o['Pupil%d' % i] = {'s': (d, d, 1)}
        base = tentacles(t, flare=14 * swell, curl=-8 * swell + 10 * coil, sway=0.5 + 0.3 * spin, period=1.2)
        # the two front tentacles whirl round the hub, opposite each other, the circle widening as the web grows
        grow = ease(ramp(t, WEB_SPIN_FROM, WEB_SPIN_TO))
        r = (0.2 + 0.6 * grow) * WEB_SPREAD * 1.9
        th = math.tau * 2.2 * t
        right, up = np.array([1.0, 0, 0]), np.array([0, 1.0, 0])
        targets = {0: hub + r * (math.cos(th) * right + math.sin(th) * up),
                   1: hub - r * (math.cos(th) * right + math.sin(th) * up)}
        # the front-side ones reach toward the two low pods, the rest lean in a little
        targets[4] = pods[0]
        targets[5] = pods[1]
        pitch = 45 * coil * (1 - kick) - 80 * kick * (1 - settle)          # + draws the tips back, - whips them forward
        for ti in range(len(paths)):
            key = 'T%d_0' % ti
            q = base[key]['Q']
            if ti in targets:
                q = qmul(aim(ti, targets[ti], spin * (0.9 if ti < 2 else 0.6)), q)
            else:
                q = qmul(aim(ti, hub, spin * 0.25), q)
            q = qmul(qaxis((1, 0, 0), pitch), q)
            base[key] = {'Q': q}
        return merge(o, base)


    def die(t):                     # 3.6 s (Drayton, Dec 20 2026: "on death it needs to be more obvious that it died so
        #                             the player can get away... it falls to the floor and takes a bit longer before
        #                             exploding"): a spasm, it drops like a stone (EnemyModel death_fall "drop" brings
        #                             the origin to the floor, and the clip lowers the head onto it), the tentacles
        #                             trailing up as it falls then slapping out flat round it; it lies limp, eyes dark,
        #                             a twitch or two; then from DIE_SWELL it bloats and throbs, faster and faster
        #                             (puffer_swell), the eyes bulging at the end, and bursts at DIE_POP s (the game
        #                             hides the model there and leaves its spore cloud)
        spasm = bump(t, 0.0, 0.3)
        drop = ease(ramp(t, 0.05, DIE_LAND))
        impact = bump(t, DIE_LAND - 0.03, DIE_LAND + 0.3)
        bloat = ease(ramp(t, DIE_SWELL, DIE_POP - 0.05))
        # the throb quickens from 3 to 16 a second (the phase is the rate's integral)
        u = max(t - DIE_SWELL, 0.0)
        span = DIE_POP - DIE_SWELL
        beat = 0.5 + 0.5 * math.sin(math.tau * (3 * u + 6.5 * u * u / span))
        tremble = (0.004 + 0.02 * bloat) * math.sin(t * 95) * (1 if t > DIE_SWELL else 0.3 * spasm)
        sc = 1 + 0.08 * spasm + 0.12 * impact + 0.42 * bloat + 0.06 * bloat * beat
        sy = 1 - 0.1 * spasm - 0.05 * drop - 0.16 * impact + 0.34 * bloat + 0.05 * bloat * beat
        # lying: the head's underside rests on the floor however squashed or swollen it is
        rest_y = RY * sy + 0.03 - HC[1]
        o = {'Body': {'t': (tremble, rest_y * drop, 0.5 * tremble),
                      'Q': qmul(qaxis((0, 0, 1), 3 * drop * math.sin(t * 1.3)), qaxis((1, 0, 0), -6 * spasm + 3 * drop))},
             'Head': {'s': (sc, sy, sc)},
             'Mouth': {'s': (1 + 0.6 * spasm + 0.6 * bloat, 1 + 0.2 * bloat, 1 + 0.6 * spasm + 0.6 * bloat)}}
        for i in range(3):
            d = max(1 - 0.85 * ramp(t, 0.0, 0.4), 0.15) + 1.1 * ease(ramp(t, DIE_POP - 0.6, DIE_POP - 0.05))
            o['Pupil%d' % i] = {'s': (d, d, 1)}
        # the tentacles: trailing up as it falls, slapped out flat on landing, limp, twitching as it swells
        fall = drop * (1 - ease(ramp(t, DIE_LAND - 0.05, DIE_LAND + 0.1)))
        lie = ease(ramp(t, DIE_LAND - 0.1, DIE_LAND + 0.12))
        twitch = sum(bump(t, a, a + 0.25) for a in (0.9, 1.45)) * 0.6 + bloat * (0.4 + 0.6 * beat)
        base = {}
        for ti, (o_dir, s_dir, outer) in enumerate(specs_dir):
            root = (76 if outer else 84) * lie + 35 * fall
            for k in range(len(SEGS)):
                depth = k / (len(SEGS) - 1)
                bend = root if k == 0 else 14 * fall * (1 - 0.5 * depth) - 1.5 * lie
                bend += 2.5 * impact * math.sin(t * 40 + ti) * depth
                lat = twitch * (2 + 5 * depth) * math.sin(t * 7 + ti * 1.9 + k)
                bend += 0.4 * twitch * (1 + 3 * depth) * math.sin(t * 5 + ti)
                base['T%d_%d' % (ti, k)] = {'Q': qmul(qaxis(s_dir, -bend), qaxis(o_dir, lat))}
        return merge(o, pod_hidden(), base)

    clips = [('float', 2.4, float_), ('charge_spore', 1.6, charge_spore), ('stunned', 1.2, stunned), ('die', DIE_POP + 0.2, die),
             ('spin_web', 3.0, spin_web)]
    anims = [Anim(nm, ln, fn, fps=30) for nm, ln, fn in clips]
    return root, anims, tris


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = spore_puffer()
    path = os.path.join(out, 'spore_puffer.glb')
    J = write_glb(path, root, anims, indexed=True)
    print(f'spore_puffer.glb  nodes={len(J["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
