"""Geodeback in 3D (Drayton, Dec 20 2026: a full redesign, "cracked geode tortoise" picked from three blockouts):
a great tortoise whose shell is stone plates over a glowing amethyst heart, with a geode cracked open on top.

    python3 tools/models/geodeback_rig.py [out_dir]        (needs numpy, Pillow, scipy and scikit-image)

Writes geodeback.glb (default: assets/models/enemies/). Colours are the old sprite's (`assets/sprites/geodeback.png`).
~2.6 m across the shell and ~2.8 m tall to the crystal tips (the scene scales it by 0.85).

Built from parts:
    Flesh         one smooth skinned mesh (marching cubes over a blend of capsules and blobs): a long S-curved neck
                  with vertebra knobs and sinews, four elephantine legs with toes, a stub of a tail. Scaled skin in the
                  drawing's greens, toes in its horn; the neck out of the shell is grey, veined violet.
    Face          the head on a finer grid (face_volume; Drayton, Dec 20 2026, picked the "crystal-ridden husk" head on
                  today's body): a bare bone skull, long snout ending in a hooked beak, crown ridge, cheekbones, deep
                  dark eye sockets with pinpoint glints and dark nostril holes (on Head)
    JawMesh       the hanging lower jaw with its rami, on Jaw (never name a mesh like a bone: it takes the bone's place)
    Core          the heart: the shell's dome under the plates, violet and glowing, so it shows in the cracks
    Plate0..7Mesh the plates (Drayton: "i want the player to have to hit the plates to expose and deal damage to the
                  actual enemy"): a Voronoi split of the dome into ~50 plates, lifted and shrunk so the cracks glow,
                  in 8 wedges round the shell (Plate0 over the neck, counting round toward +x), one mesh a wedge on
                  its own bone, so the game (PlateShell) can knock a wedge off
    Heart0..7Mesh a cluster of amethyst points under each wedge, on its bone, taller than the plates: the game shows
                  them only once that wedge breaks, and grows them out by scaling the bone
    Geode         the crater on top: a dark violet bowl that glows from inside
    Crystal0..8   the amethyst points standing out of it, each on its own bone so they can flare, shiver and sink
    HeadBits      the pinpoint eyes deep in the sockets, the upper bone teeth and three amethyst points breaking out of
                  the back of the skull, on Head; JawBits the lower teeth, on Jaw
All are skinned to one skeleton:
    Body                where the shell is and how it leans (everything but the feet hangs off it)
      Shell             the shell itself (it squashes and lifts on its own when the legs push)
        Crystal0..8
        Plate0..7       never keyed by a clip, so the game can pose them
      Neck > Neck2 > Head > Jaw   the neck pulls into the shell when it withdraws; Neck2 is its upper bend
      HipFR, HipFL, HipBR, HipBL    the top of each leg
      Tail
    FootFR, FootFL, FootBR, FootBL  the feet, under the root, so they stay planted while the body moves over them

The model faces +Z with its origin on the floor. Clips (game names in brackets): idle [walk while standing], walk,
stomp [stomp], withdraw [withdraw], spin [spin], emerge [emerge], roar [roar], stunned, die.
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy import ndimage
from skimage import measure

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import glb_kit
from glb_kit import Anim, Material, Mesh, Node, Rx, Ry, Rz, mat_to_quat, write_glb

glb_kit.PX_PER_M = 80.0       # finer texels than the default 40, drawn smooth (Drayton, Dec 20 2026: the speckled
                              # 40 px/m tiles read as pixelated noise all over it); the glb's textures are filtered

HERE = os.path.dirname(os.path.abspath(__file__))
OUTLINE = 0.02                # hull outline, metres (the game draws its own 1 px line and hides this one)
VOX = 0.045                   # the flesh is wrapped at this many metres a cell
VOX_FACE = 0.02               # the face, wrapped finer so the beak, brows and eye sockets keep their shape
SEED = 5

# ---- the drawing's colours
def hexc(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

STONE = [hexc(c) for c in ('342f3d', '4f474c', '6b5e5a', '867669', 'a28e78')]   # dark crack .. sunlit top
CRACK = hexc('18182f')
SKIN = [hexc(c) for c in ('102033', '283840', '3f514e', '576a5c', '6e836a', '869c78')]
HORN = [hexc(c) for c in ('726558', '988870', 'beab88')]
AMETHYST = [hexc(c) for c in ('180b25', '28123c', '4c3573', '775c94', 'a183b5', 'f6d2f7')]
EYE_PINK = hexc('f6c8ff')
BONE = [hexc(c) for c in ('2a2628', '4e474a', '7a7072', 'a39a96')]   # ash-grey bone: warm light turned the first, paler one peach
ASH = [hexc(c) for c in ('2e2a2c', '48403f', '645a55', '7e726a')]         # the neck: ashen skin, violet veins
VEIN = hexc('3b1450')

# ---- the body, in metres
SHELL_C = np.array([0.0, 1.28, -0.12])     # the dome's middle
SHELL_R = np.array([1.32, 1.22, 1.58])     # its radii: across, up, front to back
SHELL_FLOOR = 0.66                         # the dome is cut flat here (the underside, the plastron)
GEODE_DIR = np.array([0.0, 0.86, 0.36])    # where the geode opens: on top, tipped toward the front like the drawing
GEODE_R = 0.62                             # its rim's radius
CRYSTALS = 9
PLATES = 8                     # plate wedges round the shell, each on its own bone
# the face (Drayton, Dec 20 2026: "the geodeback face needs work"; it was an egg with a cone for a beak and two pale
# dots): a broad, heavy snapping-turtle head, wrapped on its own finer grid (`face_volume`)
# the head (Drayton, Dec 20 2026: the tortoise felt "very out of theme with the game and a bit childish. i want it to
# be terrifying"; of three directions he picked the crystal-ridden husk's head, "but use the current body design"):
# a bare skull thrust out from under the shell's front lip on a short, thick neck (Drayton, Dec 21 2026: the long
# neck made it feel "like you have to stand inside it's head to hit it"), the jaw hanging open, empty sockets with a
# violet pinpoint deep in each, crystals pushing out of the back of the skull. The skull is modelled level (the *0
# points, as in the blockout) and then carried to its place by `head_xf`: scaled HEAD_SCALE and turned HEAD_PITCH
# snout-down about HEAD_AT0, and moved to HEAD_AT.
NECK_PTS = [np.array(p_) for p_ in ((0.0, 0.95, 0.5), (0.0, 1.0, 0.88), (0.0, 1.04, 1.14), (0.0, 1.06, 1.32))]
NECK_RAD = (0.27, 0.25, 0.23, 0.21)
NECK2_AT = NECK_PTS[1]                         # the neck's middle bone
HEAD_AT0 = np.array([0.0, 0.9, 1.98])          # the back of the skull as modelled
HEAD_AT = np.array([0.0, 1.06, 1.3])           # the Head bone: the back of the skull, where it is
HEAD_PITCH = 10.0                              # degrees the skull is tipped snout-down
HEAD_SCALE = 0.8
SKULL_C0 = np.array([0.0, 0.84, 2.2])
SKULL_R = np.array([0.36, 0.3, 0.42])
SOCKETS0 = [np.array([s * 0.2, 0.92, 2.42]) for s in (1, -1)]
NOSTRILS0 = [np.array([s * 0.05, 0.76, 2.86]) for s in (1, -1)]
_HR = np.array([[1, 0, 0], [0, math.cos(math.radians(HEAD_PITCH)), -math.sin(math.radians(HEAD_PITCH))],
                [0, math.sin(math.radians(HEAD_PITCH)), math.cos(math.radians(HEAD_PITCH))]])


def head_xf(p, vec=False):
    """A point (or, vec=True, a direction) of the level skull as modelled, carried to where the skull is."""
    p = np.asarray(p, float)
    return p @ _HR.T if vec else (p - HEAD_AT0) @ _HR.T * HEAD_SCALE + HEAD_AT


JAW_HINGE = head_xf([0.0, 0.66, 2.08])
EYES = [head_xf([s * 0.172, 0.915, 2.335]) for s in (1, -1)]   # the pinpoints, deep in the sockets
EYE_R = 0.04 * HEAD_SCALE
LEGS = {
    'FR': ((0.9, 0.98, 0.62), (1.08, 0.0, 0.82), 0.3, 0.34),
    'FL': ((-0.9, 0.98, 0.62), (-1.08, 0.0, 0.82), 0.3, 0.34),
    'BR': ((0.88, 0.92, -0.98), (1.0, 0.0, -1.08), 0.28, 0.31),
    'BL': ((-0.88, 0.92, -0.98), (-1.0, 0.0, -1.08), 0.28, 0.31),
}
TAIL = ((0.0, 0.66, -1.5), (0.0, 0.32, -1.98))
BODY_J = np.array([0.0, 1.0, 0.0])

def norm(v):
    v = np.asarray(v, float)
    return v / max(np.linalg.norm(v), 1e-9)


def ease(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def ramp(t, a, b):
    return ease((t - a) / (b - a))


def bump(t, a, b):
    if t <= a or t >= b:
        return 0.0
    return math.sin(math.pi * (t - a) / (b - a)) ** 2


def wave(t, period, phase=0.0):
    return math.sin(math.tau * (t / period) + phase)


def sstep(x, a, b):
    x = np.clip((np.asarray(x, float) - a) / (b - a), 0, 1)
    return x * x * (3 - 2 * x)


def basis_from_y(d):
    """A 4x4 that turns +Y onto direction d."""
    y = norm(d)
    a = np.array([1.0, 0, 0]) if abs(y[0]) < 0.9 else np.array([0, 0, 1.0])
    x = norm(np.cross(a, y))
    z = np.cross(x, y)
    m = np.eye(4)
    m[:3, 0], m[:3, 1], m[:3, 2] = x, y, z
    return m


def at(m, p):
    m = m.copy()
    m[:3, 3] = p
    return m


# ===================================================================== textures
# Smooth, finely drawn tiles (filtered in game): soft value noise mapped onto the drawing's palettes, with drawn detail
# (scale seams, hairline cracks, horn streaks) instead of the old random speckle of single texels.
def smooth_noise(h, w, cy, cx, seed, octaves=3):
    """Tileable value noise 0..1 on an h x w tile: cy x cx random values, upsampled smoothly with wrap, octaves
    doubling the detail at half the weight."""
    rng = np.random.default_rng(seed)
    out = np.zeros((h, w))
    amp, tot = 1.0, 0.0
    for o in range(octaves):
        gy, gx = cy * 2 ** o, cx * 2 ** o
        if gy > h or gx > w:
            break
        g = rng.random((gy, gx))
        up = ndimage.zoom(g, (h / gy, w / gx), order=3, mode='grid-wrap', grid_mode=True)[:h, :w]
        out += up * amp
        tot += amp
        amp *= 0.5
    out /= tot
    return (out - out.min()) / (np.ptp(out) + 1e-9)


def palette_map(t, cols):
    """0..1 -> a colour blended smoothly along a palette, darkest first."""
    cols = np.asarray(cols, float)
    n = len(cols) - 1
    x = np.clip(t, 0, 1) * n
    i = np.minimum(x.astype(int), n - 1)
    f = (x - i)[..., None]
    return cols[i] * (1 - f) + cols[i + 1] * f


def img(a):
    a = np.clip(np.round(a), 0, 255).astype(np.uint8)
    return Image.fromarray(np.dstack([a, np.full(a.shape[:2], 255, np.uint8)]), 'RGBA')


def scale_tile(size=64, seed=3):
    """The drawing's leg skin: rounded scales, domed (lit in the middle, shading off to soft dark seams), each a
    slightly different green, with a faint mottle over all."""
    rng = np.random.default_rng(seed)
    pts = []
    for gy in range(4):
        for gx in range(4):
            pts.append(((gx + 0.5 * (gy % 2) + rng.uniform(-0.15, 0.15)) * size / 4,
                        (gy + rng.uniform(-0.15, 0.15)) * size / 4))
    pts = np.array(pts)
    tone = rng.uniform(-0.06, 0.06, len(pts))
    yy, xx = np.mgrid[0:size, 0:size] + 0.5
    d, who = [], []
    for ox in (-size, 0, size):                      # wrap so the tile repeats without a seam
        for oy in (-size, 0, size):
            d.append(np.hypot(xx[..., None] - pts[:, 0] - ox, yy[..., None] - pts[:, 1] - oy))
    d = np.concatenate(d, 2)
    order = np.argsort(d, 2)
    ds = np.take_along_axis(d, order, 2)
    near = order[..., 0] % len(pts)
    edge = ds[..., 1] - ds[..., 0]                   # 0 on a seam
    dome = 1 - np.clip(ds[..., 0] / (size / 4 * 0.75), 0, 1)
    t = 0.38 + 0.34 * dome + tone[near] + 0.08 * (smooth_noise(size, size, 4, 4, seed + 1) - 0.5)
    t = t - 0.34 * (1 - sstep(edge, 0.0, size / 24))  # soft dark seams
    return palette_map(t, SKIN)


def crack_mask(size, n, seed, step=2.0, length=(14, 40)):
    """Hairline cracks: n wandering, forking lines (1 = crack), wrapped so the tile repeats."""
    from PIL import ImageDraw
    rng = np.random.default_rng(seed)
    m = Image.new('L', (size, size), 0)
    dr = ImageDraw.Draw(m)
    for _ in range(n):
        p = rng.uniform(0, size, 2)
        a = rng.uniform(0, math.tau)
        for k in range(int(rng.uniform(*length))):
            a += rng.normal(0, 0.45)
            q = p + step * np.array([math.cos(a), math.sin(a)])
            for ox in (-size, 0, size):
                for oy in (-size, 0, size):
                    dr.line([p[0] + ox, p[1] + oy, q[0] + ox, q[1] + oy], fill=255, width=1)
            p = q
            if rng.random() < 0.05:                     # a short branch
                b, r = a + rng.choice([-1, 1]) * 0.9, p.copy()
                for _k in range(int(rng.uniform(3, 8))):
                    b += rng.normal(0, 0.4)
                    r2 = r + step * np.array([math.cos(b), math.sin(b)])
                    for ox in (-size, 0, size):
                        for oy in (-size, 0, size):
                            dr.line([r[0] + ox, r[1] + oy, r2[0] + ox, r2[1] + oy], fill=180, width=1)
                    r = r2
    return np.asarray(m, float) / 255


def stone_tile(size, seed, light=0):
    """Boulder skin: weathered stone in the drawing's browns, broad soft mottling over a finer grain, pitted, with
    hairline cracks (a pale lip beside each) and a few tiny amethyst glints (the geode showing through)."""
    lo, hi = [(0.08, 0.55), (0.22, 0.72), (0.36, 0.92)][light]
    broad = smooth_noise(size, size, 3, 3, seed, 2)
    grain = smooth_noise(size, size, 12, 12, seed + 1, 3)
    t = lo + (hi - lo) * (0.5 * broad + 0.5 * grain)
    col = palette_map(t, STONE)
    pits = smooth_noise(size, size, 24, 24, seed + 2, 1)
    col *= (1 - 0.22 * sstep(pits, 0.72, 0.9))[..., None]
    cr = crack_mask(size, max(3, size // 16), seed + 3)
    lip = np.roll(np.roll(cr, 1, 0), 1, 1) * (1 - cr)
    col = col * (1 - 0.55 * cr)[..., None] + np.array(CRACK, float) * 0.0
    col = col + (np.array(STONE[4], float) - col) * (0.25 * lip)[..., None]
    rng = np.random.default_rng(seed + 4)
    glint = (rng.random((size, size)) < 0.0035) & (cr < 0.1)
    col[glint] = np.array(AMETHYST[4], float)
    return col


def horn_tile(size=64, seed=4, cols=None):
    """The toenails (and, darker, the beak): horn with long soft streaks along it and darker growth bands across."""
    streak = smooth_noise(size, size, 2, 16, seed, 3)          # stretched: long along v
    band = smooth_noise(size, size, 4, 1, seed + 1, 2)
    t = 0.08 + 0.55 * streak - 0.12 * sstep(band, 0.6, 0.85)
    return palette_map(t, cols or HORN)


def glow_tile(cols, size, seed, veins=True):
    """The heart and the geode's bowl: violet that glows, mottled, with brighter veins running through."""
    t = 0.2 + 0.6 * smooth_noise(size, size, 3, 3, seed, 3)
    if veins:
        v = smooth_noise(size, size, 4, 4, seed + 1, 2)
        t = t + 0.45 * (1 - sstep(np.abs(v - 0.5), 0.0, 0.05))
    return palette_map(t, cols)


def crystal_tex():
    """An amethyst point: deep at the root, lighter up the faces, a pale glint near the tip, a darker edge down
    each face; smooth, so the faces read as glassy."""
    h, w = 64, 16
    t = np.linspace(0, 1, h)[::-1, None] + np.zeros((1, w))
    across = np.abs(np.linspace(-1, 1, w))[None, :]
    c = np.array(AMETHYST, float)
    col = palette_map(0.35 + 0.5 * t - 0.25 * across ** 3, c[1:6])
    gl = np.exp(-((t - 0.85) / 0.05) ** 2) * np.exp(-((np.linspace(-1, 1, w)[None, :] + 0.4) / 0.2) ** 2)
    return col + (c[5] - col) * np.clip(gl, 0, 1)[..., None]


def bone_tex(seed=5, size=64):
    """The skull: old bone, mottled and stained, with hairline cracks."""
    t = 0.3 + 0.55 * smooth_noise(size, size, 3, 3, seed, 3)
    col = palette_map(t, BONE)
    cr = crack_mask(size, 6, seed + 2)
    return col * (1 - 0.6 * cr)[..., None]


def veined_tex(seed=7, size=64):
    """The neck: ashen skin with dark violet veins running through it (the geode in its blood)."""
    t = 0.15 + 0.6 * smooth_noise(size, size, 4, 4, seed, 3)
    col = palette_map(t, ASH)
    v = smooth_noise(size, size, 5, 5, seed + 1, 2)
    line = 1 - sstep(np.abs(v - 0.5), 0.0, 0.035)
    return col + (np.array(VEIN, float) - col) * (0.85 * line)[..., None]


def eye_tex():
    """The glowing eye: hot pink fading to a deeper rim."""
    h = w = 16
    v = np.linspace(0, 1, h)[:, None] + np.zeros((1, w))
    rim = np.array(hexc('a13cc8'), float)
    return rim + (np.array(EYE_PINK, float) - rim) * np.sin(v * math.pi)[..., None] ** 0.6


# ===================================================================== geometry helpers
class Builder:
    """Collects triangles for one skinned mesh, each vertex bound to one bone (rigid parts)."""

    def __init__(self, name, outline=OUTLINE):
        self.mesh = Mesh(name, outline, smooth=False)
        self.bone_of = {}                               # rounded position -> bone index

    def bind(self, before, bone):
        """Every vertex added since `before` (a count per material) goes with `bone`."""
        for mat, (pos, _) in self.mesh.groups.items():
            for p in pos[before.get(mat, 0):]:
                self.bone_of[tuple(np.round(p, 5))] = bone

    def mark(self):
        return {m: len(g[0]) for m, g in self.mesh.groups.items()}


def spike(mesh, mat, base, d, r, h, sides=4):
    """A tooth or a broken point standing on `base` along `d`."""
    m = at(basis_from_y(norm(np.asarray(d, float))), np.asarray(base, float))
    mesh.lathe(mat, [(r, -0.03), (r * 0.62, h * 0.45), (r * 0.25, h * 0.8), (0.0, h)], sides, m, cap_bottom=True,
               cap_top=False)


def crystal(mesh, mat, base, d, r, length, twist):
    """A six-sided amethyst point standing on `base` along `d`."""
    m = at(basis_from_y(d) @ Ry(twist), base)
    mesh.lathe(mat, [(r * 0.85, -0.12), (r, 0.0), (r * 0.92, length * 0.68), (0.0, length)], 6, m, cap_bottom=True,
               cap_top=False)


def neck_at(t):
    """The point t (0 .. 1, by length) along the neck's centre line, and its radius."""
    seg = [np.linalg.norm(NECK_PTS[i + 1] - NECK_PTS[i]) for i in range(len(NECK_PTS) - 1)]
    d = t * sum(seg)
    for i, L in enumerate(seg):
        if d <= L or i == len(seg) - 1:
            u = min(d / L, 1.0)
            return NECK_PTS[i] * (1 - u) + NECK_PTS[i + 1] * u, NECK_RAD[i] * (1 - u) + NECK_RAD[i + 1] * u
        d -= L


def neck_param(q):
    """How far along the neck (0 .. 1, by length) the point nearest q lies."""
    seg = [np.linalg.norm(NECK_PTS[i + 1] - NECK_PTS[i]) for i in range(len(NECK_PTS) - 1)]
    best, bt, acc = 1e9, 0.0, 0.0
    for i, L in enumerate(seg):
        a_, b_ = NECK_PTS[i], NECK_PTS[i + 1]
        u = float(np.clip((q - a_) @ (b_ - a_) / (L * L), 0, 1))
        d = np.linalg.norm(q - (a_ + u * (b_ - a_)))
        if d < best:
            best, bt = d, (acc + u * L) / sum(seg)
        acc += L
    return bt


def flesh_volume():
    """Signed blob field of the flesh on a grid: > 0.5 inside. Returns (field, origin, per-part owner masks)."""
    lo = np.array([-1.8, -0.05, -2.1])
    hi = np.array([1.8, 1.6, 2.0])
    n = np.ceil((hi - lo) / VOX).astype(int) + 1
    xs = [lo[i] + VOX * np.arange(n[i]) for i in range(3)]
    X, Y, Z = np.meshgrid(*xs, indexing='ij')
    P = np.stack([X, Y, Z], -1)

    def capsule(a, b, ra, rb):
        a, b = np.asarray(a, float), np.asarray(b, float)
        ab = b - a
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
        d = np.linalg.norm(P - a - t[..., None] * ab, axis=-1)
        return (ra + (rb - ra) * t) - d                   # > 0 inside

    def blob(c, r):
        return (1.0 - np.linalg.norm((P - c) / r, axis=-1)) * r.min()

    parts = {}
    # the short, thick neck (the head is its own finer mesh, `face_volume`; the neck reaches into it): capsules, a
    # row of vertebrae standing up along its top, sinews down its sides and folds of hide round it
    neck = None
    for i in range(len(NECK_PTS) - 1):
        c_ = capsule(NECK_PTS[i], NECK_PTS[i + 1], NECK_RAD[i], NECK_RAD[i + 1])
        neck = c_ if neck is None else np.maximum(neck, c_)
    for t_ in np.linspace(0.3, 0.95, 4):
        q, r_ = neck_at(t_)
        neck = np.maximum(neck, blob(q + [0, r_ * 0.95, 0], np.array([0.06, 0.07, 0.05])))
        for sg in (1, -1):
            q2, _ = neck_at(min(t_ + 0.15, 1.0))
            neck = np.maximum(neck, capsule(q + [sg * r_ * 0.85, -0.03, 0], q2 + [sg * r_ * 0.8, -0.08, 0], 0.045, 0.035))
    for t_ in (0.45, 0.7):                                # loose folds of hide
        q, r_ = neck_at(t_)
        for a in np.linspace(0, math.tau, 10, endpoint=False):
            neck = np.maximum(neck, blob(q + np.array([math.cos(a) * r_ * 0.95, math.sin(a) * r_ * 0.9, 0]),
                                         np.array([0.07, 0.07, 0.045])))
    parts['neck'] = neck
    for k, (hip, foot, rh, rf) in LEGS.items():
        hip, foot = np.array(hip), np.array(foot)
        knee = hip * 0.45 + foot * 0.55 + np.array([np.sign(hip[0]) * 0.12, 0, 0])   # bowed out like the drawing
        leg = np.maximum(capsule(hip, knee, rh, rh * 1.05), capsule(knee, foot + [0, 0.2, 0], rh * 1.05, rf))
        pad = capsule(foot + [0, 0.02, 0], foot + [0, 0.22, 0], rf * 1.05, rf * 1.02)   # a round elephant foot
        # Drayton, Dec 21 2026: the body "feels too smooth": the legs are armoured in raised, uneven scutes, with
        # a row of bony spurs down the outside and a spur at the elbow
        lr = np.random.default_rng(41 + list(LEGS).index(k))
        bumps = leg
        for t_ in np.linspace(0.12, 0.9, 7):
            ax = hip + (knee - hip) * min(t_ * 2, 1) if t_ < 0.5 else knee + (foot + [0, 0.2, 0] - knee) * (t_ * 2 - 1)
            ra = rh * (1.02 + 0.06 * math.sin(math.pi * t_))
            for j_ in range(9):
                a = math.tau * (j_ + 0.5 * (int(t_ * 10) % 2)) / 9 + lr.uniform(-0.15, 0.15)
                d_ = np.array([math.cos(a), 0.0, math.sin(a)])
                c = ax + d_ * ra * 1.0 + [0, lr.uniform(-0.03, 0.03), 0]
                bumps = np.maximum(bumps, blob(c, np.array([0.13, 0.1, 0.13]) * lr.uniform(0.8, 1.15)))
        out = np.array([np.sign(hip[0]), 0, 0])
        for t_ in (0.25, 0.45, 0.65):                    # spurs down the outside
            ax = hip + (knee - hip) * min(t_ * 2, 1) if t_ < 0.5 else knee + (foot - knee) * (t_ * 2 - 1)
            bumps = np.maximum(bumps, capsule(ax + out * rh * 0.8, ax + out * (rh + 0.13) + [0, -0.06, 0], 0.07, 0.015))
        bumps = np.maximum(bumps, capsule(knee + out * rh * 0.9, knee + out * (rh + 0.2) + [0, 0.05, -0.08], 0.08, 0.015))
        parts['leg' + k] = np.maximum(bumps, pad)
        fwd = norm(foot - hip * [1, 0, 1] + [0, 0, 0.6])
        for i, s in enumerate((-1, 0, 1)):               # three blunt toes along the front of the foot
            side = np.cross([0, 1, 0], fwd)
            c = foot + fwd * rf * 0.92 + side * s * rf * 0.55 + [0, 0.07, 0]
            parts['toe%s%d' % (k, i)] = blob(c, np.array([0.08, 0.07, 0.08]))
    parts['tail'] = capsule(*TAIL, 0.17, 0.03)
    # a smooth union (soft maximum), so the parts flow into each other
    k = 0.06
    acc = np.full(X.shape, -1.0)
    for v in parts.values():
        h = np.clip(0.5 + 0.5 * (v - acc) / k, 0, 1)
        acc = acc * (1 - h) + v * h + k * h * (1 - h)
    acc = np.where(P[..., 1] < 0.0, -1.0, acc)            # flat on the floor
    return acc, lo, parts, P


def face_volume(lower):
    """The skull on a finer grid (VOX_FACE), like flesh_volume: lower=False the skull (cranium, a long snout to a
    hooked beak, a ridge down the crown, brow overhangs and cheekbones, deep eye sockets and nostril holes carved in);
    lower=True the jaw alone, hanging open (on the Jaw bone, its own mesh so the mouth can open cleanly)."""
    lo = np.array([-0.5, 0.18, 1.72])
    hi = np.array([0.5, 1.28, 3.12])
    n = np.ceil((hi - lo) / VOX_FACE).astype(int) + 1
    xs = [lo[i] + VOX_FACE * np.arange(n[i]) for i in range(3)]
    X, Y, Z = np.meshgrid(*xs, indexing='ij')
    P = np.stack([X, Y, Z], -1)

    def capsule(a, b, ra, rb):
        a, b = np.asarray(a, float), np.asarray(b, float)
        ab = b - a
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
        return (ra + (rb - ra) * t) - np.linalg.norm(P - a - t[..., None] * ab, axis=-1)

    def blob(c, r):
        r = np.asarray(r, float)
        return (1.0 - np.linalg.norm((P - c) / r, axis=-1)) * r.min()

    parts = {}
    if lower:
        # the jaw: a bony bar hanging open from the hinge to the chin, its two rami back to the skull's sides
        parts['jaw'] = capsule([0, 0.56, 2.15], [0, 0.3, 2.8], 0.12, 0.05)
        for sg in (1, -1):
            parts['ramus%d' % sg] = capsule([sg * 0.22, 0.66, 2.0], [sg * 0.06, 0.32, 2.75], 0.05, 0.03)
    else:
        parts['skull'] = blob(SKULL_C0, SKULL_R)
        parts['snout'] = capsule([0, 0.8, 2.3], [0, 0.62, 2.95], 0.22, 0.06)
        parts['beak'] = capsule([0, 0.64, 2.92], [0, 0.42, 3.0], 0.08, 0.015)              # the hook
        parts['ridge'] = capsule([0, 1.12, 1.95], [0, 1.0, 2.55], 0.08, 0.05)              # down the crown
        for sg in (1, -1):
            parts['brow%d' % sg] = capsule([sg * 0.08, 1.06, 2.5], [sg * 0.34, 1.0, 2.25], 0.07, 0.05)
            parts['cheek%d' % sg] = capsule([sg * 0.3, 0.86, 2.0], [sg * 0.24, 0.7, 2.55], 0.06, 0.04)
    k = 0.035
    acc = np.full(X.shape, -1.0)
    for v in parts.values():
        h = np.clip(0.5 + 0.5 * (v - acc) / k, 0, 1)
        acc = acc * (1 - h) + v * h + k * h * (1 - h)
    if not lower:
        for c in SOCKETS0:                                # the empty eye sockets
            acc = np.minimum(acc, -blob(c, [0.11, 0.1, 0.12]))
        for q in NOSTRILS0:
            acc = np.minimum(acc, np.linalg.norm(P - q, axis=-1) - 0.03)
    edge = np.zeros(X.shape, bool)                        # closed at the grid's walls
    edge[[0, -1], :, :] = edge[:, [0, -1], :] = edge[:, :, [0, -1]] = True
    acc = np.where(edge, -1.0, acc)
    return acc, lo, parts


# ===================================================================== the tortoise
def geodeback():
    rng = np.random.default_rng(SEED)

    # ---- materials
    m_skin = Material('geo_skin', img(scale_tile()), rough=0.9)
    m_horn = Material('geo_horn', img(horn_tile()), rough=0.6)
    m_bone = Material('geo_bone', img(bone_tex()), rough=0.7)
    m_neck = Material('geo_neck', img(veined_tex()), rough=0.85)
    m_void = Material('geo_void', img(np.full((4, 4, 3), hexc('0a0410'), float)), rough=1.0,   # sockets and nostrils:
                      emissive=(0.05, 0.01, 0.09))                                              # dark, a violet glow deep in
    m_core = Material('geo_core', img(glow_tile(AMETHYST[1:5], 64, 6)), rough=0.6,    # the glowing heart
                      emissive=(0.5, 0.32, 0.7), emissive_tex=True)
    m_rock = [Material('geo_rock%d' % i, img(stone_tile(128, 30 + i, i)), rough=0.95) for i in range(3)]
    m_bowl = Material('geo_bowl', img(glow_tile(AMETHYST[:4], 64, 8)), rough=0.6,
                      emissive=(0.7, 0.45, 1.0), emissive_tex=True)
    m_crys = Material('geo_crystal', img(crystal_tex()), rough=0.25, emissive=(0.9, 0.7, 1.0), emissive_tex=True)
    m_eye = Material('geo_eye', img(eye_tex()), rough=0.3,
                     emissive=(1.0, 0.5, 1.0), emissive_tex=True)

    # ---- skeleton
    root = Node('Geodeback')
    body = root.add(Node('Body', t=BODY_J))
    shell = body.add(Node('Shell'))
    neck = body.add(Node('Neck', t=NECK_PTS[0] - BODY_J))
    neck2 = neck.add(Node('Neck2', t=NECK2_AT - NECK_PTS[0]))
    head = neck2.add(Node('Head', t=HEAD_AT - NECK2_AT))
    jaw = head.add(Node('Jaw', t=JAW_HINGE - HEAD_AT))
    tail = body.add(Node('Tail', t=np.array(TAIL[0]) - BODY_J))
    hips, feet = {}, {}
    for k, (hip, foot, _, _) in LEGS.items():
        hips[k] = body.add(Node('Hip' + k, t=np.array(hip) - BODY_J))
    for k, (hip, foot, _, _) in LEGS.items():
        feet[k] = root.add(Node('Foot' + k, t=np.array(foot, float)))
    gpos = SHELL_C + norm(GEODE_DIR / SHELL_R) * 0 + 0                      # placeholder, set below
    # the geode's middle on the dome: along GEODE_DIR from the dome's centre, onto its surface
    gd = norm(GEODE_DIR)
    s = 1.0 / np.linalg.norm(gd / SHELL_R)
    gpos = SHELL_C + gd * s
    gnrm = norm(gd / SHELL_R ** 2)                                           # the dome's normal there
    crystals = []
    crys_specs = []
    for i in range(CRYSTALS):
        if i == 0:
            off, lean, length, r = np.zeros(3), 0.0, 0.95, 0.18
        else:
            a = math.tau * (i - 1) / (CRYSTALS - 1) + rng.uniform(-0.25, 0.25)
            rad = GEODE_R * rng.uniform(0.38, 0.62)
            tx = norm(np.cross(gnrm, [0, 0, 1.0]))
            ty = np.cross(gnrm, tx)
            off = (math.cos(a) * tx + math.sin(a) * ty) * rad
            lean = 0.55
            length = rng.uniform(0.5, 0.8)
            r = rng.uniform(0.11, 0.15)
        base = gpos + off - gnrm * 0.12
        d = norm(gnrm + norm(off) * lean if np.linalg.norm(off) > 0 else gnrm)
        d = norm(d + rng.normal(0, 0.08, 3))
        crys_specs.append((base, d, r, length))
        crystals.append(shell.add(Node('Crystal%d' % i, t=base - BODY_J)))
    # ---- the shell's plates: a Voronoi split of the dome round seeds spread evenly over it (a Fibonacci spiral, and
    # a ring of bigger ones round the rim like the drawing's skirt of stones), none where the geode opens. The plates
    # fall into PLATES wedges round the shell, Plate0 over the neck and counting round toward +x; each wedge is on
    # its own bone, so the game can knock it off and bare the heart underneath
    seeds = []
    for i in range(40):
        y_ = 1 - 2 * (i + 0.5) / 40
        r_ = math.sqrt(max(1 - y_ * y_, 0))
        th = math.pi * (3 - math.sqrt(5)) * i
        p = SHELL_C + np.array([r_ * math.cos(th), y_, r_ * math.sin(th)]) * SHELL_R
        if p[1] < SHELL_FLOOR + 0.05 or np.linalg.norm(p - gpos) < GEODE_R * 1.15:
            continue
        seeds.append(norm(p - SHELL_C))
    for i in range(12):
        a = math.tau * i / 12 + 0.1
        p = np.array([SHELL_C[0] + math.cos(a) * SHELL_R[0] * 0.98, SHELL_FLOOR + 0.12,
                      SHELL_C[2] + math.sin(a) * SHELL_R[2] * 0.98])
        seeds.append(norm(p - SHELL_C))
    rings_, segs_ = 18, 40
    noise = np.random.default_rng(11)
    grid = {}
    for i in range(rings_ + 1):
        phi = math.pi / 2 * (1 - i / rings_ * 1.25)                   # from the top down past the equator
        for j in range(segs_):
            th = math.tau * j / segs_
            d = np.array([math.cos(phi) * math.cos(th), math.sin(phi), math.cos(phi) * math.sin(th)])
            p = SHELL_C + d * SHELL_R
            p[1] = max(p[1], SHELL_FLOOR - 0.02)
            grid[i, j] = p + norm(d / SHELL_R) * noise.normal(0, 0.025)
    plate_tris = {}
    for i in range(rings_):
        for j in range(segs_):
            a_, b_, c_, d_ = grid[i, j], grid[i, (j + 1) % segs_], grid[i + 1, (j + 1) % segs_], grid[i + 1, j]
            for tri_ in ((a_, b_, c_), (a_, c_, d_)):
                cen = sum(tri_) / 3
                if np.linalg.norm(cen - gpos) < GEODE_R * 0.95 or cen[1] < SHELL_FLOOR:
                    continue
                dn = norm(cen - SHELL_C)
                k = int(np.argmax([dn @ sd for sd in seeds]))
                plate_tris.setdefault(k, []).append(tri_)
    sections = [[] for _ in range(PLATES)]
    for k, tl in sorted(plate_tris.items()):
        c = np.array([q for tri_ in tl for q in tri_]).mean(0)
        a = math.atan2(c[0] - SHELL_C[0], c[2] - SHELL_C[2])             # 0 over the neck
        sections[int(round(a / math.tau * PLATES)) % PLATES].append((c, tl))
    plates = []
    for si, sec in enumerate(sections):
        c = np.mean([c_ for c_, _ in sec], 0)
        plates.append(shell.add(Node('Plate%d' % si, t=c - BODY_J)))
    order = [body, shell, neck, neck2, head, jaw, tail] + [hips[k] for k in LEGS] + [feet[k] for k in LEGS] + crystals + plates
    jid = {nd.name: i for i, nd in enumerate(order)}
    meshes = []

    # ---- the flesh: one smooth skin over every soft part
    field, lo, parts, P = flesh_volume()
    v, f, _, _ = measure.marching_cubes(ndimage.gaussian_filter(field, 0.6), 0.0, spacing=(VOX,) * 3)
    v = v + lo
    a, b, c = v[f[:, 0]], v[f[:, 1]], v[f[:, 2]]
    fn = np.cross(b - a, c - a)
    cen = (a + b + c) / 3
    if np.einsum('ij,ij->i', cen - cen.mean(0), fn).sum() < 0:
        f = f[:, ::-1]
    # which part each vertex belongs to: the part with the deepest field there
    names = list(parts)
    idx = np.clip(np.round((v - lo) / VOX).astype(int), 0, np.array(field.shape) - 1)
    stack = np.stack([parts[nm][idx[:, 0], idx[:, 1], idx[:, 2]] for nm in names], 1)
    owner = np.array(names)[stack.argmax(1)]
    flesh = Mesh('Flesh', OUTLINE, smooth=True)
    for tri_ in f:
        pa, pb, pc = v[tri_]
        o = [owner[i] for i in tri_]
        mid = (pa + pb + pc) / 3
        if all(x.startswith('toe') for x in o):
            mat = m_horn
        elif o.count('neck') >= 2 and mid[2] > 0.9:
            mat = m_neck                                  # the long neck out of the shell: ashen and veined
        else:
            mat = m_skin
        flesh.ptri(mat, pa, pb, pc)
    vb = v.copy()

    def flesh_weights(p):
        """(n,3) -> (n, bones)"""
        wt = np.zeros((len(p), len(order)))
        ii = np.clip(np.round((p - lo) / VOX).astype(int), 0, np.array(field.shape) - 1)
        st = np.stack([parts[nm][ii[:, 0], ii[:, 1], ii[:, 2]] for nm in names], 1)
        own = np.array(names)[st.argmax(1)]
        for n_, (q, o) in enumerate(zip(p, own)):
            if o == 'neck':
                t = neck_param(q)                         # Neck at its base, Neck2 in the middle, Head at the skull
                w2 = float(sstep(t, 0.1, 0.42))
                wh = float(sstep(t, 0.62, 0.95))
                wt[n_, jid['Neck']] = 1 - w2
                wt[n_, jid['Neck2']] = w2 * (1 - wh)
                wt[n_, jid['Head']] = w2 * wh
            elif o == 'tail':
                wt[n_, jid['Tail']] = 1
            else:                                         # a leg, its foot or a toe: the hip at the top, the foot below
                k = o[3:5] if o.startswith('leg') else o[3:5]
                hip, foot = np.array(LEGS[k][0]), np.array(LEGS[k][1])
                t = float(np.clip((hip[1] - q[1]) / (hip[1] - foot[1]), 0, 1))
                fw = float(sstep(t, 0.35, 0.85))
                wt[n_, jid['Foot' + k]] = fw
                wt[n_, jid['Hip' + k]] = 1 - fw
        return wt

    def binder(pos):
        wt = flesh_weights(pos)
        top = np.argsort(-wt, axis=1)[:, :4]
        return top, np.take_along_axis(wt, top, 1)
    flesh.binder = binder
    meshes.append(('Flesh', flesh))

    # ---- the face: the head and the lower beak, each its own smooth mesh on a finer grid
    for lower in (False, True):
        fv, flo, fparts = face_volume(lower)
        v2, f2, _, _ = measure.marching_cubes(ndimage.gaussian_filter(fv, 0.7), 0.0, spacing=(VOX_FACE,) * 3)
        v2 = v2 + flo                                     # (the level skull as modelled; carried below)
        a2, b2, c2 = v2[f2[:, 0]], v2[f2[:, 1]], v2[f2[:, 2]]
        if np.einsum('ij,ij->i', (a2 + b2 + c2) / 3 - v2.mean(0), np.cross(b2 - a2, c2 - a2)).sum() < 0:
            f2 = f2[:, ::-1]
        fn_ = list(fparts)
        ii = np.clip(np.round((v2 - flo) / VOX_FACE).astype(int), 0, np.array(fv.shape) - 1)
        own2 = np.array(fn_)[np.stack([fparts[k_][ii[:, 0], ii[:, 1], ii[:, 2]] for k_ in fn_], 1).argmax(1)]
        fm = Mesh('JawMesh' if lower else 'Face', OUTLINE, smooth=True)
        for tri_ in f2:
            pa, pb, pc = v2[tri_]
            mid = (pa + pb + pc) / 3
            nz = norm(np.cross(pb - pa, pc - pa))
            o = [own2[i] for i in tri_]
            if lower:
                mat = m_bone
            elif min(np.linalg.norm(mid - q) for q in NOSTRILS0) < 0.036:
                mat = m_void
            elif min(np.linalg.norm((mid - c) / [0.11, 0.1, 0.12]) for c in SOCKETS0) < 1.15:
                mat = m_void                                               # the inside of the sockets
            else:
                mat = m_bone
            fm.ptri(mat, head_xf(pa), head_xf(pb), head_xf(pc))

        def fbinder(pos, lower=lower):
            j = np.zeros((len(pos), 4), int)
            w = np.zeros((len(pos), 4))
            j[:, 0], j[:, 1] = jid['Head'], jid['Jaw']
            if lower:
                w[:, 1] = 1.0
            else:
                w[:, 0] = 1.0
            return j, w
        fm.binder = fbinder
        meshes.append((fm.name, fm))

    # ---- the rigid parts: the shell's core, the boulders, the geode, the crystals, the horns and the eyes
    def rigid(name, build, bone_of_point, outline=OUTLINE, smooth=False):
        m = Mesh(name, outline, smooth=smooth)
        build(m)

        def binder_(pos):
            j = np.zeros((len(pos), 4), int)
            w = np.zeros((len(pos), 4))
            for n_, q in enumerate(pos):
                j[n_, 0] = jid[bone_of_point(q)]
                w[n_, 0] = 1.0
            return j, w
        m.binder = binder_
        meshes.append((name, m))

    # Drayton, Dec 21 2026: "the purple inside is mostly just a flat textured surface and the overall body shape
    # just feels too smooth". The heart is now a druse (a crust of crystal points, faceted, in three shades), and
    # each plate is a rough slab: stepped growth rings like a tortoise scute, a lumpy face and a chipped rim.
    m_druse = [Material('geo_druse%d' % i, img(np.full((4, 4, 3), hexc(c_), float)), rough=0.3,
                        emissive=e_) for i, (c_, e_) in enumerate((('3a1d57', (0.16, 0.06, 0.26)),
                                                                   ('7b4fb0', (0.42, 0.22, 0.62)),
                                                                   ('d9b4f2', (0.85, 0.6, 1.0))))]

    def subdivide(tl):
        out = []
        for a_, b_, c_ in tl:
            ab, bc, ca = (a_ + b_) / 2, (b_ + c_) / 2, (c_ + a_) / 2
            out += [(a_, ab, ca), (ab, b_, bc), (ca, bc, c_), (ab, bc, ca)]
        return out

    WAVES = [(norm(np.random.default_rng(70 + i).normal(0, 1, 3)), 6 + 5 * i, np.random.default_rng(80 + i).uniform(0, 6))
             for i in range(5)]

    def lumps(v_):
        return sum(math.sin(d_ @ v_ * f_ + ph_) / (1 + 0.6 * i) for i, (d_, f_, ph_) in enumerate(WAVES)) / 2.3

    def plate_point(v_, c, nrm, span):
        """Where a point of the dome's plate grid sits on its slab: pulled toward the plate's middle (a crack round
        it, wider in places: a chipped rim), lifted off the heart, and raised in stepped growth rings toward a
        low peak, with lumps over it."""
        r_ = min(np.linalg.norm(v_ - c) / span, 1.0)
        shrink = 0.86 + 0.05 * lumps(v_ * 2.3)
        q = c + (v_ - c) * shrink
        ring = math.floor((1 - r_) * 3.2) / 3.2                      # three steps up to the middle
        h = 0.055 + 0.08 * ring + 0.03 * (1 - r_) ** 2 + 0.025 * lumps(v_ * 1.7) - 0.035 * max(r_ - 0.85, 0) / 0.15
        return q + nrm * h

    def druse(m):
        """A crust of crystal points over the heart: cells spread over the dome (a Fibonacci sphere), each a
        faceted pyramid whose faces take the dark, middle or bright shade by how they face the light, so it
        glints like the inside of a geode."""
        dr = np.random.default_rng(57)
        rr = SHELL_R * 0.93
        n_ = 520
        for i in range(n_):
            y_ = 1 - 2 * (i + 0.5) / n_
            r_ = math.sqrt(max(1 - y_ * y_, 0))
            th = math.pi * (3 - math.sqrt(5)) * i
            d0 = np.array([r_ * math.cos(th), y_, r_ * math.sin(th)])
            base = SHELL_C + d0 * rr
            if base[1] < SHELL_FLOOR + 0.03:
                continue
            nrm = norm(d0 / rr)
            ax = norm(nrm + dr.normal(0, 0.25, 3))
            tx = norm(np.cross(ax, [0, 1.0, 0]) if abs(ax[1]) < 0.95 else np.cross(ax, [1.0, 0, 0]))
            ty = np.cross(ax, tx)
            rad = dr.uniform(0.06, 0.09)
            hgt = dr.uniform(0.04, 0.085)
            k_ = int(dr.integers(4, 7))
            tw = dr.uniform(0, math.tau)
            ring = [base + (math.cos(tw + math.tau * j / k_) * tx + math.sin(tw + math.tau * j / k_) * ty) * rad
                    - nrm * 0.02 for j in range(k_)]
            tip = base + ax * hgt
            for j in range(k_):
                a_, b_ = ring[j], ring[(j + 1) % k_]
                fn = norm(np.cross(b_ - a_, tip - a_))
                lit = fn @ norm(np.array([0.35, 1.0, 0.45]))
                shade = 2 if lit > 0.75 else 1 if lit > 0.2 else 0
                m.ptri(m_druse[shade], a_, b_, tip)

    # ---- the rigid parts: the heart, the plates, the geode, the crystals, the horns and the eyes
    def build_core(m):
        # the heart: the dome, cut flat underneath, just inside the plates so it glows in the cracks between them
        rr = SHELL_R * 0.97
        prof = []
        for i in range(9):
            phi = math.radians(90 - 90 * i / 8)          # from the top down to the cut
            prof.append((max(math.cos(phi), 1e-3), math.sin(phi)))
        ycut = (SHELL_FLOOR - SHELL_C[1]) / rr[1]
        prof = [(r_, y_) for r_, y_ in prof if y_ >= ycut] + [(math.sqrt(max(1 - ycut * ycut, 0)), ycut)]
        prof = prof[::-1]
        lv = [(y_ * rr[1], r_ * rr[0], r_ * rr[2]) for r_, y_ in prof]
        ang = np.linspace(0, math.tau, 16, endpoint=False)
        circle = np.c_[np.cos(ang), -np.sin(ang)]
        m.loft(m_core, circle, [(y_ * 0.95, a_ * 0.95, b_ * 0.95) for y_, a_, b_ in lv], at(np.eye(4), SHELL_C),
               cap_bottom=True, cap_top=True)
        druse(m)
    rigid('Core', build_core, lambda q: 'Shell')

    # the plastron (the belly, seen when it lies flipped on its back in the boss fight): stone slabs over the heart's
    # flat underside, shrunk apart so the violet glows in wide cracks, with a hole in the middle where the heart shows
    # bare, the soft spot to hit. Legs, neck and tail come out through it.
    def build_plastron(m):
        y0 = SHELL_FLOOR - 0.035
        k_ = math.sqrt(max(1 - ((SHELL_FLOOR - SHELL_C[1]) / SHELL_R[1]) ** 2, 0))
        rx, rz = SHELL_R[0] * k_ * 0.99, SHELL_R[2] * k_ * 0.99
        pr = np.random.default_rng(31)
        seeds2 = [np.array([math.cos(a) * rx * 0.72, math.sin(a) * rz * 0.72]) for a in
                  np.linspace(0, math.tau, 10, endpoint=False) + 0.2] + \
                 [np.array([math.cos(a) * rx * 0.4, math.sin(a) * rz * 0.42]) for a in
                  np.linspace(0, math.tau, 5, endpoint=False)]
        seeds2 = [s_ + pr.normal(0, 0.06, 2) for s_ in seeds2]
        cells = {}
        n_ = 26
        for i in range(n_):
            for j in range(n_):
                q = [np.array([-1 + 2 * (i + a) / n_, -1 + 2 * (j + b) / n_]) for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))]
                for tri_ in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                    cen = sum(tri_) / 3
                    if cen @ cen > 0.97 or (cen[0] / 0.3) ** 2 + (cen[1] / 0.26) ** 2 < 1:
                        continue                                               # off the rim, or the bare heart
                    pts = [np.array([t_[0] * rx, t_[1] * rz]) for t_ in tri_]
                    c2 = np.array([cen[0] * rx, cen[1] * rz])
                    k2 = int(np.argmin([np.linalg.norm(c2 - s_) for s_ in seeds2]))
                    cells.setdefault(k2, []).append(pts)
        for k2, tl in cells.items():
            c = np.mean([q for t_ in tl for q in t_], 0)
            mat = m_rock[1 if k2 % 3 else 0]
            for t_ in tl:
                q = [c + (v_ - c) * 0.86 for v_ in t_]
                a3 = [np.array([v_[0], y0 - 0.05 * (1 - (v_[0] / rx) ** 2 - (v_[1] / rz) ** 2), v_[1] + SHELL_C[2]])
                      for v_ in q]
                m.ptri(mat, a3[0], a3[1], a3[2])                               # facing down (up when flipped)
        # the bare heart in the middle swells out a little, glowing (only just: upright it mustn't show under the
        # shell between the legs)
        m.ellipsoid(m_core, 0.3 * rx, 0.03, 0.26 * rz, 10, 4, at(np.eye(4), np.array([0, y0 + 0.02, SHELL_C[2]])))
        # and a crust of crystal points over the heart's underside, pointing down: in the bare middle they stand
        # proud (the soft spot glitters), elsewhere they only show in the cracks
        for i in range(260):
            a_, rad_ = pr.uniform(0, math.tau), math.sqrt(pr.uniform(0, 1)) * 0.96
            x_, z_ = math.cos(a_) * rad_ * rx, math.sin(a_) * rad_ * rz
            mid_ = (x_ / (0.3 * rx)) ** 2 + (z_ / (0.26 * rz)) ** 2 < 1
            base = np.array([x_, (y0 + 0.03) if mid_ else (SHELL_FLOOR + 0.01), z_ + SHELL_C[2]])
            ax = norm(np.array([0, -1.0, 0]) + pr.normal(0, 0.3, 3))
            tx = norm(np.cross(ax, [1.0, 0, 0]))
            ty = np.cross(ax, tx)
            r2, h2, k_ = pr.uniform(0.04, 0.07), pr.uniform(0.05, 0.09) if mid_ else 0.04, int(pr.integers(4, 7))
            tw = pr.uniform(0, math.tau)
            ring = [base + (math.cos(tw + math.tau * j / k_) * tx + math.sin(tw + math.tau * j / k_) * ty) * r2
                    for j in range(k_)]
            tip = base + ax * h2
            for j in range(k_):
                fn = norm(np.cross(ring[(j + 1) % k_] - ring[j], tip - ring[j]))
                lit = fn @ norm(np.array([0.35, -1.0, 0.45]))            # (lit as it lies on its back)
                m.ptri(m_druse[2 if lit > 0.75 else 1 if lit > 0.2 else 0], ring[j], ring[(j + 1) % k_], tip)
    rigid('Plastron', build_plastron, lambda q: 'Shell')

    # under each plate, a cluster of amethyst points (Heart<i>Mesh, on the plate's bone): they stand taller than the
    # plate, so the game keeps them hidden until that plate breaks off (PlateShell), and the bare patch then bristles
    # with glowing crystal like the inside of a geode
    for si, sec in enumerate(sections):
        def build_heart(m, sec=sec, si=si):
            hr = np.random.default_rng(23 + si)
            for c, _ in sec:
                d0 = norm((c - SHELL_C) / SHELL_R)
                n0 = norm(d0 / SHELL_R)
                tx = norm(np.cross(n0, [0, 1.0, 0.0]) if abs(n0[1]) < 0.95 else np.cross(n0, [1.0, 0, 0]))
                ty = np.cross(n0, tx)
                for k_ in range(4):
                    a = math.tau * k_ / 4 + hr.uniform(0, 1.2)
                    off = (math.cos(a) * tx + math.sin(a) * ty) * (0.0 if k_ == 0 else hr.uniform(0.12, 0.26))
                    base = SHELL_C + (d0 * SHELL_R + off) * 0.96
                    if base[1] < SHELL_FLOOR + 0.06:
                        continue
                    dd = norm(n0 + hr.normal(0, 0.3, 3))
                    big = k_ == 0
                    crystal(m, m_crys, base, dd, hr.uniform(0.07, 0.09) if big else hr.uniform(0.045, 0.06),
                            hr.uniform(0.3, 0.38) if big else hr.uniform(0.14, 0.22), hr.uniform(0, 60))
        rigid('Heart%dMesh' % si, build_heart, lambda q, si=si: 'Plate%d' % si)

    # the plates: each lifted a little and shrunk toward its own middle, with walls down to the heart, so the glow
    # shows in the cracks; one mesh a wedge, on that wedge's bone
    for si, sec in enumerate(sections):
        def build_plates(m, sec=sec):
            def pm(mat, q, nrm, c):
                """One plate's face, textured as one piece: projected along the plate's own normal, so the stone
                runs on across its triangles (per-face projection broke it into patches), offset per plate."""
                tx = norm(np.cross(nrm, [0, 1.0, 0]) if abs(nrm[1]) < 0.95 else np.cross(nrm, [1.0, 0, 0]))
                ty = np.cross(nrm, tx)
                k = glb_kit.PX_PER_M
                off = (c @ [3.1, 1.7, 2.3]) % 1.0
                uv = [((v_ @ tx) * k / mat.tw + off, -(v_ @ ty) * k / mat.th + off * 0.7) for v_ in q]
                m.tri(mat, *q, *uv)
            for c, tl in sec:
                nrm = norm((c - SHELL_C) / SHELL_R ** 2)
                lit = 2 if nrm[1] > 0.55 else 1 if nrm[1] > 0.0 else 0     # the tops catch the light, as drawn
                tl = subdivide(subdivide(tl))
                span = max(np.linalg.norm(v_ - c) for t_ in tl for v_ in t_) + 1e-6
                place = lambda v_, c=c, nrm=nrm, span=span: plate_point(v_, c, nrm, span)
                for tri_ in tl:
                    pm(m_rock[lit], [place(v_) for v_ in tri_], nrm, c)
                edges = {}                                                  # the plate's rim: edges used once
                for tri_ in tl:
                    for e0, e1 in ((0, 1), (1, 2), (2, 0)):
                        key = (tuple(np.round(tri_[e0], 5)), tuple(np.round(tri_[e1], 5)))
                        rev = (key[1], key[0])
                        if rev in edges:
                            del edges[rev]
                        else:
                            edges[key] = (tri_[e0], tri_[e1])
                for v0, v1 in edges.values():
                    t0, t1 = place(v0), place(v1)
                    b0, b1 = t0 - nrm * 0.16, t1 - nrm * 0.16
                    m.ptri(m_rock[0], t0, b1, t1)       # (walls: per face; they are short and dark)
                    m.ptri(m_rock[0], t0, b0, b1)
        rigid('Plate%dMesh' % si, build_plates, lambda q, si=si: 'Plate%d' % si)   # (flat: rough, faceted stone)

    def build_geode(m):
        # the bowl: a shallow dish set into the dome, glowing violet from inside
        mm = at(basis_from_y(gnrm), gpos)
        prof = [(GEODE_R * 1.02, 0.02), (GEODE_R * 0.9, -0.08), (GEODE_R * 0.6, -0.17), (0.001, -0.2)]
        m.lathe(m_bowl, [(r_, y_) for r_, y_ in prof], 12, mm, cap_bottom=False, cap_top=False)
    rigid('Geode', build_geode, lambda q: 'Shell')

    for i, (base, d, r, length) in enumerate(crys_specs):
        def build_crystal(m, base=base, d=d, r=r, length=length, i=i):
            crystal(m, m_crys, base, d, r, length, 17 * i)
            if i:                                   # a few small points clustered at each one's foot
                for k_ in range(2):
                    dd = norm(d + rng.normal(0, 0.45, 3))
                    crystal(m, m_crys, base + rng.normal(0, 0.06, 3), dd, r * 0.5, length * 0.38, 40 * k_)
        rigid('Crystal%dMesh' % i, build_crystal, lambda q, i=i: 'Crystal%d' % i)
    def build_head_bits(m):
        hb = np.random.default_rng(13)
        for e in EYES:                                    # a violet pinpoint deep in each socket
            m.ellipsoid(m_eye, EYE_R, EYE_R, EYE_R, 8, 5, at(np.eye(4), e))
        for t_ in np.linspace(0.1, 0.9, 6):               # bone teeth down the upper jaw
            for sg in (1, -1):
                z = 2.35 + 0.55 * t_
                x = sg * (0.17 * (1 - t_) + 0.04)
                spike(m, m_bone, head_xf((x, 0.6 - 0.18 * t_ + 0.02, z)), head_xf((0, -1, 0.1), True),
                      0.025 * HEAD_SCALE, 0.11 * HEAD_SCALE)
        for j, d in enumerate(((0.3, 0.8, -0.6), (-0.3, 0.8, -0.6), (0, 1, -0.3))):   # out of the back of the skull
            crystal(m, m_crys, head_xf(np.array([0, 0.92, 2.1]) + hb.normal(0, 0.02, 3)), head_xf(norm(np.array(d)), True),
                    0.045 * HEAD_SCALE, (0.32 - 0.04 * j) * HEAD_SCALE, j * 20)

    def build_jaw_bits(m):
        for t_ in np.linspace(0.1, 0.9, 6):               # bone teeth up the lower jaw
            for sg in (1, -1):
                z = 2.35 + 0.55 * t_
                x = sg * (0.17 * (1 - t_) + 0.04) * 0.9
                spike(m, m_bone, head_xf((x, 0.5 - 0.3 * t_, z - 0.05)), head_xf((0, 1, 0.3), True),
                      0.022 * HEAD_SCALE, 0.09 * HEAD_SCALE)
    rigid('JawBits', build_jaw_bits, lambda q: 'Jaw')
    rigid('HeadBits', build_head_bits, lambda q: 'Head')

    for name, m in meshes:
        root.add(Node(name, m, skin=order))

    # ================================================================= posing
    rest = {nd.name: nd.t.copy() for nd in order}
    rot = lambda r: (Rz(r[2]) @ Ry(r[1]) @ Rx(r[0]))[:3, :3]
    Q = lambda r: mat_to_quat(rot(r))
    ZERO = (0.0, 0.0, 0.0)

    def pose(t=ZERO, r=ZERO, shell_t=ZERO, shell_r=ZERO, squash=0.0, neck=ZERO, neck_r=ZERO, head_r=ZERO, mouth=0.0,
             tuck=0.0, feet=None, glow=None, tail_r=ZERO, spin=0.0, carry=0.0, sway=ZERO):
        """t, r: the body's move and lean (r degrees: rx + tips the front down, ry turns, rz rolls). shell_*: the
        shell's own lift and tilt on the body; squash + flattens it. neck: the neck's move (z + reaches out);
        head_r its turn. mouth 0 shut .. 1 wide. tuck 0 .. 1: head, legs and tail drawn into the shell. feet: per
        leg (x, y, z) offsets of the planted foot. glow: per crystal (or one for all) a scale on its size (1 at
        rest). spin: degrees about the vertical, for the shell spin. carry 0 .. 1: the feet leave the floor and go
        with their hips (flipped on its back the legs stick up, and `feet` waves them in the body's frame)."""
        feet = feet or {}
        out = {}
        Rb = rot((r[0], r[1] + spin, r[2]))
        tk = min(max(tuck, 0.0), 1.0)
        cy = min(max(carry, 0.0), 1.0)
        origin = BODY_J + np.array(t, float) + np.array([0, -0.48 * tk * (1 - cy), 0])   # tucked, the shell sits on the floor
        out['Body'] = {'T': origin, 'Q': mat_to_quat(Rb)}
        out['Shell'] = {'T': rest['Shell'] + np.array(shell_t, float), 'Q': Q(shell_r),
                        's': (1 + 0.5 * squash, 1 - squash, 1 + 0.5 * squash)}
        ins = 1 - 0.8 * tk                                                  # what is tucked in shrinks into the shell
        out['Neck'] = {'T': rest['Neck'] + np.array(neck, float) + np.array([0, 0.05, -0.55]) * tk,
                       'Q': Q(neck_r), 's': (ins,) * 3}
        # the long neck takes part of the head's turn in its middle (an S, not a stiff pole), plus its own `sway`
        out['Neck2'] = {'Q': Q((0.35 * head_r[0] + sway[0], 0.4 * head_r[1] + sway[1], sway[2]))}
        out['Head'] = {'Q': Q((0.65 * head_r[0] - 0.6 * sway[0], 0.6 * head_r[1] - 0.6 * sway[1], head_r[2]))}
        out['Jaw'] = {'Q': Q((24 * min(max(mouth, 0), 1), 0, 0))}
        out['Tail'] = {'T': rest['Tail'] + np.array([0, 0.1, 0.3]) * tk, 'Q': Q(tail_r), 's': (ins,) * 3}
        for k in LEGS:
            hip = rest['Hip' + k]
            out['Hip' + k] = {'T': hip + np.array([-np.sign(hip[0]) * 0.25, 0.05, -np.sign(hip[2]) * 0.1]) * tk,
                              's': (ins,) * 3}
            f = np.array(feet.get(k, ZERO), float)
            planted = rest['Foot' + k] + f
            if cy > 0:                                                     # carried with the body, waved in its frame
                held = origin + Rb @ (rest['Foot' + k] - BODY_J + f)
                planted = planted * (1 - cy) + held * cy                                                     # the foot follows its hip into the shell
                hip_w = origin + Rb @ out['Hip' + k]['T'] + np.array([0, -0.15, 0])
                planted = planted * (1 - tk) + hip_w * tk
            out['Foot' + k] = {'T': planted, 'Q': mat_to_quat(Rb) if tk > 0 or cy > 0.5 else (0, 0, 0, 1.0),
                               's': (1 - 0.75 * tk,) * 3}
        if glow is None:
            glow = 1.0
        for i in range(CRYSTALS):
            g = glow[i] if isinstance(glow, (list, tuple)) else glow
            out['Crystal%d' % i] = {'s': (g, g, g)}
        return out

    # ---- clips
    def idle(t):                    # 3.2 s loop: slow breaths, the head looking about, the crystals faintly pulsing
        b = wave(t, 3.2)
        look = wave(t, 6.4, 0.7) if False else math.sin(math.tau * t / 3.2 + 0.7)
        return pose(t=(0, 0.015 * b, 0), shell_t=(0, 0.012 * b, 0), squash=-0.006 * b,
                    neck=(0, 0.01 * b, 0.03 + 0.02 * b), head_r=(-3 * b, 10 * look, 0),
                    glow=[1 + 0.03 * wave(t, 3.2, i) for i in range(CRYSTALS)])

    def step(u, stride, lift):
        """A foot over one cycle: planted for the first 3/4 and drifting back, lifted and carried forward in the
        last quarter (a heavy, slow gait). Returns (y, z)."""
        u %= 1.0
        if u < 0.75:
            return 0.0, stride * (0.5 - u / 0.75)
        v = (u - 0.75) / 0.25
        return lift * math.sin(math.pi * v), stride * (-0.5 + ease(v))

    def walk(t):                    # 1.2 s loop: a lumbering four-beat walk, the shell rocking over each step
        u = t / 1.2
        ph = math.tau * u
        feet = {}
        for k, off in (('FR', 0.0), ('BL', 0.25), ('FL', 0.5), ('BR', 0.75)):
            y_, z_ = step(u + off, 0.75, 0.2)
            feet[k] = (0, y_, z_)
        return pose(t=(0.03 * math.sin(ph), 0.025 * abs(math.sin(2 * ph)), 0.0),
                    r=(1.0 * math.sin(2 * ph), 0, 2.2 * math.sin(ph)), shell_r=(0, 0, 0.8 * math.sin(ph + 0.6)),
                    neck=(0.03 * math.sin(ph), 0, 0.05 + 0.03 * math.sin(2 * ph)),
                    head_r=(2 * math.sin(2 * ph + 0.5), -5 * math.sin(ph), 0), feet=feet,
                    tail_r=(0, 12 * math.sin(ph), 0))

    def stomp(t):                   # strike at 1.0 s: rears back on its hind legs, front feet high, and crashes down
        rear = ramp(t, 0.05, 0.85)
        hang = 0.06 * wave(t, 0.12) * rear * (1 - ramp(t, 0.85, 0.9))
        drop = ramp(t, 0.86, 1.0)
        rise = rear * (1 - drop)
        hit = bump(t, 0.98, 1.22)
        settle = ramp(t, 1.25, 1.8)
        lift = rise * 0.55
        return pose(t=(0, 0.32 * rise - 0.1 * hit, -0.12 * rise + 0.08 * hit),
                    r=(-18 * rise + 4 * hit, 0, hang * 20), squash=0.08 * hit - 0.03 * rise,
                    neck=(0, 0.1 * rise - 0.06 * hit, 0.1 * rise), head_r=(-14 * rise + 10 * hit, 0, 0),
                    mouth=0.6 * rise * (1 - drop) + 0.4 * hit,
                    feet={'FR': (0.05 * rise, lift + 0.04 * hit * 0, 0.15 * rise),
                          'FL': (-0.05 * rise, lift, 0.15 * rise)},
                    glow=1 + 0.18 * rise + 0.25 * hit - 0.05 * settle * 0)

    def withdraw(t):                # 1.0 s, tucked by 1.0: head, legs and tail pulled in, the shell dropping onto the floor
        k = ramp(t, 0.1, 0.9)
        k = k ** 1.4
        jolt = bump(t, 0.85, 1.0)
        return pose(t=(0, -0.04 * jolt, 0), squash=0.05 * jolt, tuck=k, glow=1 + 0.1 * k)

    def emerge(t):                  # 0.6 s: dazed, it pushes its head and legs back out
        k = 1 - ramp(t, 0.0, 0.5)
        wob = wave(t, 0.3) * (1 - k)
        return pose(tuck=k, r=(0, 0, 3 * wob), head_r=(6, 12 * wob, 0), neck=(0, -0.05 * (1 - k), 0))

    def spin(t):                    # 0.5 s loop: tucked in and whirling, wobbling a little on its rim
        a = 360 * t / 0.5
        return pose(tuck=1.0, spin=-a, r=(2.5 * math.sin(math.radians(a * 2)), 0, 2.5 * math.cos(math.radians(a * 2))),
                    glow=1.12)

    def roar(t):                    # strike at 1.0 s: braces, throws its head up and bellows; the geode swells and
        #                             the crystals push out as the spikes come up from the ground
        brace = ramp(t, 0.0, 0.35)
        up = ramp(t, 0.25, 0.8)
        out_ = ramp(t, 0.92, 1.02) * (1 - ramp(t, 1.5, 1.9))
        shake = wave(t, 0.07) * up * (1 - ramp(t, 1.4, 1.6))
        return pose(t=(0, -0.08 * brace + 0.05 * up, -0.05 * brace), r=(-5 * up + 3 * out_, 0, 1.2 * shake),
                    squash=0.05 * brace - 0.04 * up, shell_t=(0, 0.04 * out_, 0),
                    neck=(0, 0.18 * up, 0.12 * up - 0.06 * out_), head_r=(-32 * up + 18 * out_, 0, 2 * shake),
                    mouth=max(up, out_),
                    feet={'FR': (0.18 * brace, 0, 0.1 * brace), 'FL': (-0.18 * brace, 0, 0.1 * brace)},
                    glow=1 + 0.12 * up + 0.35 * out_ + 0.03 * shake)

    def stunned(t):                 # 1.4 s loop: sagging on its legs, head lolling, the crystals dull and shivering
        a = math.tau * t / 1.4
        return pose(t=(0, -0.12, 0), r=(4, 0, 3 * math.sin(a)), neck=(0, -0.1, -0.05),
                    head_r=(18 + 4 * math.cos(a), 14 * math.sin(a), 6 * math.sin(a)), mouth=0.2,
                    glow=[0.92 + 0.03 * wave(t, 0.09, i) for i in range(CRYSTALS)])

    def die(t):                     # 3.0 s: a last bellow, its legs buckle and it drops onto its plastron, the head
        #                             sags out onto the floor, then the crystals sink into the geode one by one and
        #                             it lies still (the game then crumbles it, a group of boulders at a time)
        gasp = bump(t, 0.0, 0.5)
        k = min(max((t - 0.35) / 0.35, 0.0), 1.0)
        drop = k * k
        hit = bump(t, 0.68, 0.9)
        sag = ramp(t, 0.8, 1.6)
        roll = ramp(t, 0.7, 1.3)
        glow = []
        for i in range(CRYSTALS):
            s0 = 1.3 + 0.13 * ((i * 5) % CRYSTALS)
            glow.append(1.0 + 0.1 * gasp - 0.85 * ramp(t, s0, s0 + 0.35))
        feet = {k_: (0.12 * np.sign(LEGS[k_][1][0]) * drop, 0, 0.05 * drop) for k_ in LEGS}
        return pose(t=(0.03 * roll, -0.36 * drop - 0.03 * hit, 0), r=(5 * drop - 6 * gasp, 0, 6 * roll),
                    squash=0.06 * hit, neck=(0, -0.28 * sag + 0.08 * gasp, 0.12 * sag),
                    head_r=(-25 * gasp + 32 * sag, -14 * sag, 10 * sag), mouth=0.8 * gasp + 0.3 * sag,
                    feet=feet, glow=glow, tail_r=(20 * sag, 0, 0))

    # ---- the boss fight's shell phase and flip
    FLIP_Y = 0.3                    # the body's lift on its back, resting on the geode's rim...
    FLIP_NECK = 25                  # on its back the neck bends this far (degrees) back toward the belly, so the head
    #                                 lifts off the floor instead of driving into it
    FLIP_TIP = -26                  # ...tipped so the belly faces you (it turns to face you as it lands)

    def shell(t):                   # 2.0 s loop: shut in its shell and still, the heart breathing in the cracks
        b = wave(t, 2.0)
        return pose(tuck=1.0, squash=0.01 * b, glow=1.04 + 0.04 * b)

    def shell_shake(t):             # 0.3 s loop: about to burst out (the shell phase running out)
        a = math.tau * t / 0.3
        return pose(tuck=1.0, t=(0.015 * math.sin(a * 2), 0.01 * abs(math.sin(a)), 0),
                    r=(1.8 * math.sin(a), 0, 2.2 * math.cos(a)), glow=1.18 + 0.06 * math.sin(a * 2))

    def legs_pedal(t, period, amp=1.0, phase0=0.0):
        out_ = {}
        for i, k_ in enumerate(('FR', 'BL', 'FL', 'BR')):
            ph = math.tau * t / period + i * 1.7 + phase0
            out_[k_] = (0.08 * amp * math.sin(ph * 0.5), 0.2 * amp * math.sin(ph), 0.28 * amp * math.cos(ph))
        return out_

    def flip(t):                    # 1.3 s: the last plate goes; it pops up out of the floor, turns over in the air
        #                             and crashes onto its back, then its legs and head come out kicking
        crouch = ramp(t, 0.0, 0.18) * (1 - ramp(t, 0.18, 0.24))
        up = ramp(t, 0.2, 0.78)
        k = ease(up)
        h = 0.52 + (FLIP_Y + 1.0 - 0.52) * k + 1.7 * math.sin(math.pi * k) - 0.06 * crouch
        land = bump(t, 0.76, 0.98)
        cy = ramp(t, 0.18, 0.3)
        tk = 1 - ramp(t, 0.82, 1.2)
        kick = ramp(t, 0.95, 1.3)
        roll = 180 * k + 8 * land
        ty = h - 1.0 + 0.48 * tk * (1 - cy) + (-0.05 * land)
        return pose(t=(0.15 * math.sin(math.pi * k), ty, 0), r=(10 * math.sin(math.pi * k) + FLIP_TIP * k, 0, roll),
                    squash=0.1 * land - 0.04 * crouch, tuck=tk, carry=cy,
                    feet=legs_pedal(t, 0.5, kick), neck=(0, 0, 0.1 * kick), neck_r=(FLIP_NECK * ramp(t, 0.3, 0.75), 0, 0),
                    head_r=(-20 * kick, 25 * kick * math.sin(t * 14), 0), mouth=0.7 * kick + 0.5 * land,
                    glow=1.2 - 0.85 * ramp(t, 0.4, 0.78), tail_r=(0, 20 * kick * math.sin(t * 12), 0))

    def flipped(t):                 # 1.0 s loop: helpless on its back, rocking, legs pedalling the air, bellowing
        a = math.tau * t / 1.0
        return pose(t=(0.04 * math.sin(a), FLIP_Y + 0.02 * abs(math.sin(a)), 0), r=(FLIP_TIP + 3 * math.sin(2 * a), 0, 180 + 7 * math.sin(a)),
                    carry=1.0, feet=legs_pedal(t, 0.5), neck=(0.05 * math.sin(a), 0, 0.12), neck_r=(FLIP_NECK + 5 * math.sin(2 * a), 0, 0),
                    head_r=(-22 + 8 * math.sin(2 * a), 28 * math.sin(a), 6 * math.sin(a)),
                    mouth=0.45 + 0.35 * math.sin(2 * a), glow=0.35, tail_r=(0, 25 * math.sin(2 * a), 0))

    def right(t):                   # 1.3 s: rocks harder and harder, heaves itself over and lands on its feet
        rock = ramp(t, 0.0, 0.55)
        heave = ease(ramp(t, 0.55, 0.98))
        sw = math.sin(math.tau * t / 0.42) * (8 + 18 * rock) * (1 - ramp(t, 0.5, 0.6))
        roll = 180 + sw + 180 * heave
        h = FLIP_Y * (1 - heave) + 0.9 * math.sin(math.pi * heave)
        land = bump(t, 0.96, 1.16)
        cy = 1 - ramp(t, 0.9, 1.0)
        tk = bump(t, 0.6, 0.95) * 0.8
        grow = ramp(t, 0.98, 1.3)
        return pose(t=(0, h - 0.06 * land, 0), r=(FLIP_TIP * (1 - heave), 0, roll), squash=0.08 * land, tuck=tk, carry=cy,
                    feet=legs_pedal(t, 0.4, 1 - ramp(t, 0.55, 0.7)), head_r=(-15 * (1 - heave), 0, 0),
                    neck_r=(FLIP_NECK * (1 - heave), 0, 0),
                    mouth=0.6 * (1 - heave) + 0.5 * land, glow=0.35 + 0.65 * grow + 0.2 * bump(t, 1.0, 1.3))

    def die_flipped(t):             # 2.6 s: dying on its back: the kicking slows and stops, the legs fold in, the head
        #                             sags out to the floor and the heart in its belly goes dark
        slow = 1 - ramp(t, 0.0, 1.2)
        fold = ramp(t, 0.8, 1.8)
        a = math.tau * t * (1.0 * slow + 0.3)
        return pose(t=(0, FLIP_Y - 0.06 * fold, 0), r=(FLIP_TIP, 0, 180 + 7 * math.sin(a) * slow + 4 * fold),
                    carry=1.0, tuck=0.55 * fold, feet=legs_pedal(t, 0.5, slow),
                    neck=(0, 0, 0.12 + 0.1 * fold), neck_r=(FLIP_NECK - 25 * fold, 0, 0), head_r=(-22 * slow + 30 * fold, 20 * math.sin(a) * slow, 10 * fold),
                    mouth=0.4 * slow + 0.3 * fold, glow=0.35 * (1 - ramp(t, 1.2, 2.2)) + 0.05)

    clips = [('idle', 3.2, idle), ('walk', 1.2, walk), ('stomp', 1.9, stomp), ('withdraw', 1.0, withdraw),
             ('emerge', 0.6, emerge), ('spin', 0.5, spin), ('roar', 1.9, roar), ('stunned', 1.4, stunned),
             ('die', 3.0, die), ('shell', 2.0, shell), ('shell_shake', 0.3, shell_shake), ('flip', 1.3, flip),
             ('flipped', 1.0, flipped), ('right', 1.3, right), ('die_flipped', 2.6, die_flipped)]
    anims = [Anim(nm, ln, fn, fps=30) for nm, ln, fn in clips]
    tris = sum(sum(len(g[0]) for g in m.groups.values()) // 3 for _, m in meshes)
    return root, anims, tris


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = geodeback()
    path = os.path.join(out, 'geodeback.glb')
    J = write_glb(path, root, anims, smooth_tex=True, indexed=True)
    print(f'geodeback.glb  nodes={len(J["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
