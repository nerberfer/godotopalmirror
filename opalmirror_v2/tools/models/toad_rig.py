"""Toad Leaper in 3D (Grotto, floor 2+): a hulking, warty cave toad with a huge mouth, built from the
look of the old sprite (`assets/sprites/toad_leaper.png`). There's no concept painting for it yet, so
it's textured with hand-painted mottled tiles in the sprite's greens instead of a projection.

    python3 tools/models/toad_rig.py [out_dir]

Writes toad_leaper.glb (default: assets/models/enemies/). The model faces +Z, its origin is on the floor
under the body, and its own left is +X. Rigid parts hinged where they meet (like the scarab):

    Body (hips) -> Head (skull, eyes, upper teeth), Jaw (lower teeth, tongue) -> ThroatPivot -> Throat,
                   ArmL/R -> ForeL/R -> HandL/R, ThighL/R -> ShinL/R -> FootL/R

ThroatPivot is never animated: the game swells it while the toad is Exposed (its throat sac is the
weak spot), on top of whatever the clips do to Throat. Clips (game names in brackets): idle, walk,
tongue [tongue], hop_windup [charge_windup], hop_air [charge], land [land], swipe [swipe], stunned.
The mouth's middle sits about TONGUE_Y above the floor and TONGUE_Z in front, where AbTongue's
tongue starts.
"""
import math
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from glb_kit import Anim, Material, Mesh, Node, M, PX_PER_M, Rx, T, hexc, to_img, write_glb
from sandstone_enemies import TAU, wave

OUTLINE = 0.016
TONGUE_Y = 1.6
TONGUE_Z = 0.45


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def bump(t, a, b):
    """0 -> 1 -> 0 between a and b (a smooth hump)."""
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a)) ** 2


# ===================================================================== textures
def _tile_noise(w, h, seed, waves=7, lo=1, hi=4):
    """Smooth tileable noise in 0..1 (a sum of whole-number-frequency waves, so it wraps)."""
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:h, 0:w]
    n = np.zeros((h, w))
    for _ in range(waves):
        fx, fy = rng.integers(lo, hi + 1), rng.integers(-hi, hi + 1)
        n += math.pow(abs(fx) + abs(fy), -0.6) * np.cos(TAU * (fx * x / w + fy * y / h) + rng.uniform(0, TAU))
    n -= n.min()
    return n / max(n.max(), 1e-9)


def mottle(w, h, bands, seed, warts=None, wart_n=0, speck=0.08):
    """Mottled skin: tileable noise cut into colour bands (dark to light), a little per-pixel speckle,
    and optional warts (a light dot with a dark rim)."""
    rng = np.random.default_rng(seed)
    n = _tile_noise(w, h, seed) * 0.75 + _tile_noise(w, h, seed + 7, lo=3, hi=7) * 0.25
    n = n + rng.normal(0, speck, (h, w))
    pal = np.array([hexc(c) for c in bands])
    idx = np.clip((n * len(bands)).astype(int), 0, len(bands) - 1)
    a = pal[idx]
    if warts:
        light, rim = hexc(warts[0]), hexc(warts[1])
        for _ in range(wart_n):
            cx, cy, r = rng.integers(0, w), rng.integers(0, h), rng.choice([1, 1, 2])
            for dy in range(-r - 1, r + 2):
                for dx in range(-r - 1, r + 2):
                    d = math.hypot(dx, dy)
                    if d <= r - 0.3:
                        a[(cy + dy) % h, (cx + dx) % w] = light
                    elif d <= r + 0.8 and dy >= 0:
                        a[(cy + dy) % h, (cx + dx) % w] = rim
    return to_img(a)


def materials():
    back = Material('toad_back', mottle(32, 32, ['#17220f', '#22301a', '#2e3d24', '#3c4e2c', '#4a5f33'], 11,
                                         warts=('#7d8a42', '#141d0c'), wart_n=9))
    skin = Material('toad_skin', mottle(32, 32, ['#1d2a14', '#2a3a1f', '#38492a', '#465a32', '#566b3a'], 12,
                                         warts=('#8a9446', '#18220f'), wart_n=5))
    belly = Material('toad_belly', mottle(32, 32, ['#3f4a26', '#4f5c2d', '#626d35', '#77803d', '#878c44'], 13))
    limb = Material('toad_limb', mottle(16, 16, ['#1f2c15', '#2d3e20', '#3d502b', '#506637'], 14,
                                         warts=('#7d8a42', '#141d0c'), wart_n=2))
    wart = Material('toad_wart', mottle(8, 8, ['#55663a', '#6b7a40', '#86904a', '#a0a352'], 15, speck=0.15))
    mouth = Material('toad_mouth', mottle(16, 16, ['#070a05', '#0d0806', '#180c0a', '#24100d'], 16), rough=0.5)
    tongue = Material('toad_tongue', mottle(16, 16, ['#4a1a1c', '#5e2426', '#743032', '#8a3c3a'], 17), rough=0.4)
    teeth = Material('toad_teeth', mottle(8, 8, ['#a9a382', '#c4bf98', '#d8d2ab'], 18), rough=0.6)
    eye = Material('toad_eye', mottle(8, 8, ['#c9a226', '#ddb92e', '#f0d24a'], 19), emissive=(0.55, 0.42, 0.08),
                   emissive_tex=True, rough=0.25)
    pupil = Material('toad_pupil', to_img(np.full((4, 4, 3), hexc('#050403'))), rough=0.2)
    sac = Material('toad_sac', mottle(16, 16, ['#8a8a3c', '#a09d46', '#b6ad52', '#c7bb62'], 20), rough=0.45)
    return dict(back=back, skin=skin, belly=belly, limb=limb, wart=wart, mouth=mouth, tongue=tongue, teeth=teeth,
                eye=eye, pupil=pupil, sac=sac)


# ===================================================================== mesh helpers
def shifted(mesh, by):
    """Move every vertex (so a part built in model space hangs off its own pivot)."""
    by = np.asarray(by, float)
    for mat, (pos, uv) in mesh.groups.items():
        mesh.groups[mat][0] = [np.asarray(p, float) + by for p in pos]
    return mesh


def planar_uv(mesh):
    """Re-map every triangle's UVs flat from its main facing axis, at the shared texel density. The ellipsoids'
    own wrap-around UVs pinch into stripes near the poles; this keeps the mottling round everywhere."""
    for mat, (pos, uv) in mesh.groups.items():
        new = []
        for i in range(0, len(pos), 3):
            a, b, c = pos[i], pos[i + 1], pos[i + 2]
            ax = int(np.argmax(np.abs(np.cross(b - a, c - a))))
            j, k = [(2, 1), (0, 2), (0, 1)][ax]
            new += [(p[j] * PX_PER_M / mat.tw, -p[k] * PX_PER_M / mat.th) for p in (a, b, c)]
        mesh.groups[mat][1] = new
    return mesh


def mirrored_x(mesh, name):
    """The mesh reflected through x = 0, winding flipped so it still faces out."""
    out = Mesh(name, mesh.outline, mesh.smooth)
    f = lambda p: np.array([-p[0], p[1], p[2]])
    for mat, (pos, uv) in mesh.groups.items():
        for i in range(0, len(pos), 3):
            out.tri(mat, f(pos[i]), f(pos[i + 2]), f(pos[i + 1]), uv[i], uv[i + 2], uv[i + 1])
    return out


def ell(mesh, mat, c, r, m=np.eye(4), segs=14, rings=9):
    """An ellipsoid with radii r at c, turned by m about its own centre."""
    mesh.ellipsoid(mat, r[0], r[1], r[2], segs=segs, rings=rings, m=M(T(*c), m))


def tube(mesh, mat, pts, radii, sides=8):
    pts = np.asarray(pts, float)
    mesh.tube(mat, pts, radii, sides=sides)


def surface_pt(c, r, rot, u, v):
    """A point on an ellipsoid's surface (u around, v from -1 bottom to 1 top) and its normal."""
    s = math.sqrt(max(1 - v * v, 0))
    local = np.array([r[0] * s * math.cos(u), r[1] * v, r[2] * s * math.sin(u)])
    nrm = local / np.square(np.asarray(r, float))
    R = rot[:3, :3]
    p = np.asarray(c) + R @ local
    n = R @ nrm
    return p, n / np.linalg.norm(n)


# ===================================================================== the toad
def toad_leaper():
    mt = materials()

    # pivots (model space, metres)
    HIP = np.array([0.0, 0.8, -0.25])          # Body
    HINGE = np.array([0.0, 1.5, 0.02])         # Head and Jaw turn here (the corners of the mouth, at the back)
    THROAT = np.array([0.0, 1.17, 0.42])
    SHOULDER = np.array([0.6, 1.3, 0.3])
    ELBOW = np.array([0.94, 0.78, 0.5])
    WRIST = np.array([0.9, 0.15, 0.78])
    HIP_L = np.array([0.55, 0.72, -0.6])
    KNEE = np.array([1.0, 0.55, -0.05])
    ANKLE = np.array([0.92, 0.17, -0.62])

    # ------------------------------------------------------------------ body: a hunched, warty pear
    body = Mesh('Body', OUTLINE, smooth=True)
    tilt = Rx(-22)
    torso_c, torso_r = (0.0, 1.02, -0.2), (0.8, 0.68, 0.92)
    ell(body, mt['back'], torso_c, torso_r, tilt, segs=18, rings=12)
    hump_c, hump_r = (0.0, 1.38, -0.42), (0.62, 0.42, 0.6)
    ell(body, mt['back'], hump_c, hump_r, Rx(-10), segs=16, rings=10)
    ell(body, mt['belly'], (0.0, 0.86, 0.22), (0.64, 0.56, 0.5), Rx(-15), segs=16, rings=10)
    for sx in (1, -1):                                         # shoulders and haunches
        ell(body, mt['skin'], (0.56 * sx, 1.28, 0.28), (0.32, 0.3, 0.32), segs=12, rings=8)
        ell(body, mt['back'], (0.52 * sx, 0.78, -0.58), (0.36, 0.36, 0.42), segs=12, rings=8)
    rng = np.random.default_rng(3)                              # warts on the back and hump
    for c, r, rot in ((torso_c, torso_r, tilt), (hump_c, hump_r, Rx(-10))):
        for _ in range(26):
            u = rng.uniform(0, TAU); v = rng.uniform(0.15, 0.95)
            p, n = surface_pt(c, r, rot, u, v)
            if n[2] > 0.75:                                     # not on the face side
                continue
            body.rock(mt['wart'], rng.uniform(0.035, 0.075), int(rng.integers(1e6)), m=M(T(*(p + n * 0.01))), squash=0.6)
    # inside of the mouth: a dark cavity behind the lips, seen when the jaws part
    ell(body, mt['mouth'], (0.0, 1.5, 0.28), (0.54, 0.2, 0.42), segs=14, rings=8)

    # ------------------------------------------------------------------ head: wide flat skull, bulging eyes, upper teeth
    head = Mesh('Head', OUTLINE, smooth=True)
    skull_c, skull_r = (0.0, 1.72, 0.38), (0.66, 0.28, 0.6)
    ell(head, mt['skin'], skull_c, skull_r, Rx(-6), segs=18, rings=10)
    ell(head, mt['back'], (0.0, 1.8, 0.05), (0.55, 0.26, 0.42), segs=14, rings=8)       # back of the skull into the hump
    ell(head, mt['mouth'], (0.0, 1.52, 0.4), (0.6, 0.1, 0.54), segs=16, rings=6)      # roof of the mouth
    eyes = []
    for sx in (1, -1):
        ec = np.array([0.36 * sx, 1.95, 0.46])
        ell(head, mt['skin'], ec + [0, -0.04, -0.06], (0.19, 0.15, 0.19), segs=12, rings=8)   # the socket bulge
        ell(head, mt["eye"], ec, (0.12, 0.12, 0.12), segs=12, rings=8)
        ell(head, mt['pupil'], ec + [0.02 * sx, 0.0, 0.105], (0.07, 0.03, 0.03), segs=8, rings=5)  # a level slit
        ell(head, mt['skin'], ec + [0, 0.06, -0.02], (0.16, 0.08, 0.17), Rx(-12), segs=12, rings=6)  # heavy lid
        eyes.append(ec)
    for sx in (1, -1):                                         # nostrils
        ell(head, mt['mouth'], (0.1 * sx, 1.84, 0.93), (0.03, 0.02, 0.02), segs=6, rings=4)
    for k in range(17):                                        # upper teeth round the front of the lip
        a = math.radians(14 + k * (152 / 16))
        x, z = 0.58 * math.cos(a), 0.4 + 0.52 * math.sin(a)
        L = 0.09 + 0.07 * (1 - abs(math.cos(a))) + (0.04 if k % 3 == 1 else 0)
        base = np.array([x, 1.5, z])
        tube(head, mt['teeth'], [base + [0, 0.02, 0], base + [0, -L * 0.55, 0.01], base + [0, -L, 0.02]],
             [0.03, 0.02, 0.0], sides=5)

    # ------------------------------------------------------------------ jaw: lower lip, teeth, tongue
    jaw = Mesh('Jaw', OUTLINE, smooth=True)
    ell(jaw, mt['skin'], (0.0, 1.33, 0.4), (0.64, 0.2, 0.6), Rx(4), segs=18, rings=10)
    ell(jaw, mt['mouth'], (0.0, 1.47, 0.4), (0.57, 0.05, 0.53), segs=16, rings=6)     # floor of the mouth
    ell(jaw, mt['tongue'], (0.0, 1.5, 0.3), (0.22, 0.07, 0.36), segs=12, rings=6)
    for k in range(15):
        a = math.radians(18 + k * (144 / 14))
        x, z = 0.56 * math.cos(a), 0.4 + 0.5 * math.sin(a)
        L = 0.07 + 0.05 * (1 - abs(math.cos(a))) + (0.03 if k % 3 == 2 else 0)
        base = np.array([x, 1.47, z])
        tube(jaw, mt['teeth'], [base + [0, -0.02, 0], base + [0, L * 0.55, 0.01], base + [0, L, 0.02]],
             [0.026, 0.017, 0.0], sides=5)

    # ------------------------------------------------------------------ throat sac (the weak spot)
    throat = Mesh('Throat', OUTLINE, smooth=True)
    ell(throat, mt['sac'], THROAT, (0.46, 0.26, 0.4), segs=16, rings=10)

    # ------------------------------------------------------------------ limbs (built on the left, +X; mirrored for the right)
    arm = Mesh('ArmL', OUTLINE, smooth=True)
    tube(arm, mt['skin'], [SHOULDER, (SHOULDER + ELBOW) / 2 + [0.04, 0, 0], ELBOW], [0.22, 0.2, 0.16], sides=10)
    ell(arm, mt['skin'], ELBOW, (0.16, 0.16, 0.16), segs=10, rings=6)
    fore = Mesh('ForeL', OUTLINE, smooth=True)
    tube(fore, mt['limb'], [ELBOW, ELBOW + (WRIST - ELBOW) * 0.4 + [0.04, 0, 0], WRIST], [0.16, 0.19, 0.11], sides=10)
    hand = Mesh('HandL', OUTLINE, smooth=True)
    palm = WRIST + [0.0, -0.08, 0.12]
    ell(hand, mt['limb'], palm, (0.15, 0.07, 0.15), segs=10, rings=6)
    for ang in (-35, -5, 25):                                  # three thick fingers, splayed forward
        d = np.array([math.sin(math.radians(ang)), 0, math.cos(math.radians(ang))])
        p0 = palm + d * 0.08
        tube(hand, mt['limb'], [p0 + [0, 0.02, 0], p0 + d * 0.14 + [0, -0.02, 0], p0 + d * 0.24 + [0, -0.06, 0]],
             [0.05, 0.04, 0.035], sides=6)
        ell(hand, mt['wart'], p0 + d * 0.25 + [0, -0.06, 0], (0.045, 0.035, 0.045), segs=6, rings=4)   # toe pad

    thigh = Mesh('ThighL', OUTLINE, smooth=True)
    tube(thigh, mt['back'], [HIP_L, (HIP_L + KNEE) / 2 + [0.06, 0.06, 0], KNEE], [0.3, 0.3, 0.17], sides=10)
    ell(thigh, mt['skin'], KNEE, (0.17, 0.17, 0.17), segs=10, rings=6)
    shin = Mesh('ShinL', OUTLINE, smooth=True)
    tube(shin, mt['limb'], [KNEE, (KNEE + ANKLE) / 2 + [0.05, 0, 0], ANKLE], [0.16, 0.15, 0.1], sides=10)
    foot = Mesh('FootL', OUTLINE, smooth=True)
    heel = ANKLE + [0.0, -0.1, 0.05]
    ell(foot, mt['limb'], heel, (0.12, 0.07, 0.14), segs=10, rings=6)
    for ang in (-20, 5, 30):                                   # long webbed toes, pointing forward
        d = np.array([math.sin(math.radians(ang)) + 0.15, 0, math.cos(math.radians(ang))])
        d /= np.linalg.norm(d)
        tube(foot, mt['limb'], [heel, heel + d * 0.22 + [0, -0.03, 0], heel + d * 0.4 + [0, -0.07, 0]],
             [0.05, 0.035, 0.025], sides=6)
        ell(foot, mt['wart'], heel + d * 0.41 + [0, -0.07, 0], (0.04, 0.03, 0.04), segs=6, rings=4)

    for m_ in (body, head, jaw, throat, arm, fore, hand, thigh, shin, foot):
        planar_uv(m_)

    # ------------------------------------------------------------------ nodes
    root = Node('ToadLeaper')
    bod = Node('Body', shifted(body, -HIP), t=HIP)
    root.add(bod)
    bod.add(Node('Head', shifted(head, -HINGE), t=HINGE - HIP))
    jw = Node('Jaw', shifted(jaw, -HINGE), t=HINGE - HIP)
    bod.add(jw)
    tp = Node('ThroatPivot', t=THROAT - HINGE)
    jw.add(tp)
    tp.add(Node('Throat', shifted(throat, -THROAT)))
    chains = (('Arm', arm, SHOULDER, None), ('Fore', fore, ELBOW, 'Arm'), ('Hand', hand, WRIST, 'Fore'),
              ('Thigh', thigh, HIP_L, None), ('Shin', shin, KNEE, 'Thigh'), ('Foot', foot, ANKLE, 'Shin'))
    piv = {nm: p for nm, _m, p, _par in chains}
    flip = np.array([-1.0, 1.0, 1.0])
    made = {}
    for nm, mesh, p, par in chains:
        left = shifted(mesh, -p)
        right = mirrored_x(left, nm + 'R')
        left.name = nm + 'L'
        for side, m_, sign in (('L', left, 1.0), ('R', right, -1.0)):
            pp = piv[par] if par else HIP
            here = p * (flip if sign < 0 else 1.0)
            there = pp * (flip if (sign < 0 and par) else 1.0)
            nd = Node(nm + side, m_, t=here - there)
            (made[par + side] if par else bod).add(nd)
            made[nm + side] = nd

    # ------------------------------------------------------------------ pose helpers
    def side(out, nm, rx=0.0, ry=0.0, rz=0.0, t=(0, 0, 0), mirror=True, which='LR'):
        """Pose one limb piece on both sides; the right mirrors the left (ry, rz and x flip)."""
        if 'L' in which:
            out[nm + 'L'] = {'r': (rx, ry, rz), 't': tuple(t)}
        if 'R' in which:
            out[nm + 'R'] = {'r': (rx, -ry, -rz), 't': (-t[0], t[1], t[2])} if mirror else {'r': (rx, ry, rz), 't': tuple(t)}

    def limb(out, s, arm=(0, 0, 0), fore=(0, 0, 0), hand=(0, 0, 0), thigh=(0, 0, 0), shin=(0, 0, 0), foot=(0, 0, 0)):
        """Rotations (rx, ry, rz) for one side's pieces. s: 'L' or 'R' (R is mirrored)."""
        for nm, r in (('Arm', arm), ('Fore', fore), ('Hand', hand), ('Thigh', thigh), ('Shin', shin), ('Foot', foot)):
            if s == 'L':
                out[nm + 'L'] = {'r': tuple(r)}
            else:
                out[nm + 'R'] = {'r': (r[0], -r[1], -r[2])}

    def mouth(out, open_, lift=None, t=0.0, quiver=0.0):
        """open_: degrees between the lips (the jaw drops two thirds, the head lifts the rest)."""
        lift = open_ / 3.0 if lift is None else lift
        out['Head'] = {'r': (-lift + quiver * wave(t, 0.09), 0, 0)}
        out['Jaw'] = {'r': (open_ - lift + quiver * wave(t, 0.07, 1.0), 0, 0)}

    def throat(out, s):
        out['Throat'] = {'s': (1 + 0.8 * (s - 1), s, 1 + 0.9 * (s - 1))}

    def body(out, t=(0, 0, 0), r=(0, 0, 0)):
        out['Body'] = {'t': tuple(t), 'r': tuple(r)}

    def planted(out, drop, lean=0.0):
        """Keep the hands and feet near the floor when the body sinks by `drop` m (bend the elbows and knees)."""
        b = drop * 60 + lean
        for s in 'LR':
            limb(out, s, arm=(-b * 0.5, 0, -drop * 25), fore=(b * 0.9, 0, drop * 30), hand=(-b * 0.4, 0, 0),
                 thigh=(drop * 30, 0, drop * 30), shin=(-drop * 50, 0, -drop * 20), foot=(drop * 20, 0, 0))

    # ------------------------------------------------------------------ clips
    def idle(t):                    # 2.0 s loop: slow heavy breathing, throat pulsing, mouth hanging open
        out = {}
        br = wave(t, 2.0)
        body(out, t=(0, 0.025 * br, 0), r=(-1.5 * br, 0, 0))
        planted(out, -0.025 * br)
        mouth(out, 30 + 4 * wave(t, 2.0, 0.8), lift=12)
        throat(out, 1.0 + 0.1 * wave(t, 1.0, 0.5))
        return out

    def walk(t):                    # 0.9 s loop: a heavy knuckle-walk, arms in turn, the haunches shoving after
        out = {}
        ph = TAU * t / 0.9
        body(out, t=(0.04 * math.sin(ph), 0.04 * abs(math.sin(ph)), 0.03 * math.cos(2 * ph)),
             r=(2 * math.cos(2 * ph), 4 * math.sin(ph), 5 * math.sin(ph)))
        for s, off in (('L', 0.0), ('R', math.pi)):
            a = math.sin(ph + off)                      # + : this arm reaches forward, lifted
            lift = max(0.0, a)
            leg = math.sin(ph + off + 2.2)
            limb(out, s, arm=(-22 * a - 10 * lift, 0, 6 * lift), fore=(18 * lift - 8 * a, 0, -4 * lift), hand=(10 * a, 0, 0),
                 thigh=(-14 * leg, 0, 4 * max(0.0, leg)), shin=(10 * max(0.0, leg), 0, 0), foot=(8 * leg, 0, 0))
        mouth(out, 30 + 5 * abs(math.sin(ph)), lift=12)
        throat(out, 1.0 + 0.06 * math.sin(2 * ph))
        return out

    def tongue(t):                  # strike at 1.0 s: rear back, swell the throat, gape, then lunge the head out
        out = {}
        rear = ramp(t, 0.0, 0.85)
        snap = ramp(t, 0.92, 1.02)
        hold = ramp(t, 1.02, 1.4)
        swell = rear * (1 - snap)
        body(out, t=(0, 0.06 * rear - 0.04 * snap, -0.14 * rear + 0.3 * snap),
             r=(-14 * rear + 22 * snap - 3 * hold, 0, 0))
        planted(out, -0.06 * rear + 0.06 * snap, lean=12 * rear - 22 * snap)
        open_ = 30 + 18 * rear + 34 * snap - 6 * hold
        mouth(out, open_, lift=open_ * 0.42, t=t, quiver=2.0 * rear * (1 - snap) + 1.5 * hold)
        pulses = 0.12 * wave(t, 0.28) * rear * (1 - snap)
        throat(out, 1.0 + 0.7 * swell + pulses - 0.25 * snap)
        return out

    def hop_windup(t):              # strike (launch) at 1.0 s: two croaks, sink deep, then spring
        out = {}
        sink = ramp(t, 0.05, 0.8)
        spring = ramp(t, 0.86, 1.0)
        drop = 0.28 * sink * (1 - spring) - 0.12 * spring
        body(out, t=(0, -drop, -0.08 * sink + 0.1 * spring), r=(8 * sink - 26 * spring, 0, 0))
        planted(out, drop, lean=-10 * spring)
        for s in 'LR':                                 # the hind legs coil, then kick straight
            limb(out, s, arm=(-8 * sink - 40 * spring, 0, -6 * sink), fore=(30 * drop * 3, 0, 0), hand=(0, 0, 0),
                 thigh=(-18 * sink + 70 * spring, 0, 18 * sink), shin=(-25 * sink + 60 * spring, 0, -8 * sink),
                 foot=(10 * sink + 40 * spring, 0, 0))
        croak = bump(t, 0.1, 0.4) + bump(t, 0.45, 0.75)
        throat(out, 1.0 + 0.65 * croak)
        mouth(out, 22 + 10 * croak + 24 * spring)
        return out

    def hop_air(t):                 # 0.6 s loop: stretched out, legs trailing, arms reaching, mouth wide
        out = {}
        f = wave(t, 0.6)
        body(out, t=(0, 0.05, 0), r=(-12 + 3 * f, 0, 2 * wave(t, 0.6, 1.2)))
        for s, ph in (('L', 0.0), ('R', 0.6)):
            g = wave(t, 0.6, ph)
            limb(out, s, arm=(-38 + 6 * g, 0, 16), fore=(12 + 8 * g, 0, -6), hand=(-10, 0, 0),
                 thigh=(70 + 5 * g, 0, -6), shin=(75 + 6 * g, 0, 0), foot=(50, 0, 0))
        mouth(out, 50 + 6 * f)
        throat(out, 0.9)
        return out

    def land(t):                    # 0.7 s: a heavy splat, bounces back up
        out = {}
        hit = ramp(t, 0.0, 0.08)
        rise = ramp(t, 0.12, 0.6)
        drop = 0.3 * hit * (1 - rise)
        body(out, t=(0, -drop, 0.05 * hit * (1 - rise)), r=(10 * hit * (1 - rise), 0, 0))
        for s in 'LR':
            limb(out, s, arm=(-18 * (1 - rise), 0, -22 * hit * (1 - rise)), fore=(20 * hit * (1 - rise), 0, 18 * hit * (1 - rise)),
                 thigh=(10 * drop * 3, 0, 26 * drop * 3), shin=(-50 * drop, 0, 0), foot=(12 * drop * 3, 0, 0))
        mouth(out, 45 * (1 - hit) + 14 * hit + 16 * rise)
        throat(out, 1.0 - 0.2 * hit * (1 - rise))
        return out

    def swipe(t):                   # strike at 1.2 s: its left arm (your right) cocks up and back, then rakes
        out = {}                     # low across to your left over 0.4 s, and carries through
        cock = ramp(t, 0.0, 0.9)
        sweep = ramp(t, 1.2, 1.6)
        settle = ramp(t, 1.65, 2.0)
        body(out, t=(0, -0.1 * cock - 0.06 * sweep * (1 - settle), 0.1 * sweep), r=(8 * cock + 8 * sweep, 28 * cock - 58 * sweep + 12 * settle,
                                                        -6 * cock + 10 * sweep - 4 * settle))
        planted(out, 0.08 * cock * (1 - sweep))
        # left arm, held low: rx -55 points it ahead and down, ry swings it from your right (+X) across to your left
        reach = cock * (1 - 0.3 * settle)
        out['ArmL'] = {'r': (-55 * reach, 100 * cock - 165 * sweep + 25 * settle, 8 * cock * (1 - sweep))}
        out['ForeL'] = {'r': (-8 * cock + 8 * sweep, 0, -12 * cock + 12 * sweep)}
        out['HandL'] = {'r': (10 * cock, 0, 0)}
        limb(out, 'R', arm=(-10 * cock, 0, -10 * cock), thigh=(-10 * cock, 0, 6 * cock))
        mouth(out, 30 + 10 * cock + 8 * sweep - 10 * settle, t=t, quiver=1.5 * cock * (1 - sweep))
        throat(out, 1.0 + 0.15 * cock)
        return out

    def stunned(t):                 # 1.2 s loop: slumped, head lolling, jaw hanging, arms splayed
        out = {}
        w = wave(t, 1.2)
        body(out, t=(0, -0.14, 0.04), r=(12 + 2 * w, 5 * wave(t, 1.2, 1.3), 6 * w))
        planted(out, 0.14, lean=-8)
        for s in 'LR':
            limb(out, s, arm=(-10, 0, -18), fore=(8, 0, 22))
        out['Head'] = {'r': (-8 + 4 * w, 0, 7 * wave(t, 1.2, 0.4))}
        out['Jaw'] = {'r': (32 + 4 * wave(t, 0.6), 0, -4 * w)}
        throat(out, 0.85 + 0.05 * w)
        return out

    anims = [Anim('idle', 2.0, idle, fps=30), Anim('walk', 0.9, walk, fps=30), Anim('tongue', 1.6, tongue, fps=30),
             Anim('hop_windup', 1.1, hop_windup, fps=30), Anim('hop_air', 0.6, hop_air, fps=30),
             Anim('land', 0.7, land, fps=30), Anim('swipe', 2.0, swipe, fps=30), Anim('stunned', 1.2, stunned, fps=30)]
    return root, anims


def main():
    here = os.path.dirname(os.path.abspath(__file__))
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(here, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims = toad_leaper()
    J = write_glb(os.path.join(out, 'toad_leaper.glb'), root, anims, indexed=True)
    tris = sum(J['accessors'][p['attributes']['POSITION']]['count'] for m in J['meshes'] for p in m['primitives']) // 3
    print(f'toad_leaper.glb  nodes={len(J["nodes"])}  verts/3~{tris}  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
