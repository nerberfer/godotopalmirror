"""Geodeback in 3D (Drayton, Dec 20 2026: a full redesign, "cracked geode tortoise" picked from three blockouts):
a great tortoise whose shell is stone plates over a glowing amethyst heart, with a geode cracked open on top.

    python3 tools/models/geodeback_rig.py [out_dir]        (needs numpy, Pillow, scipy, scikit-image, bpy)

Writes geodeback.glb (default: assets/models/enemies/). Colours are the old sprite's (`assets/sprites/geodeback.png`).
~2.6 m across the shell and ~2.8 m tall to the crystal tips (the scene scales it by 0.85).

Built from parts:
    Flesh         neck, tail and legs, one sculpted skin (geodeback_body.py)
    LegStones     the stones on the outside of the legs; LegCrystals the points at the elbows and knees
    Face          the head on a finer grid (face_volume): an old alligator snapper's head gone to stone, wedge-shaped,
                  basalt plates and a crest over the skull, heavy brow ridges over small sockets, a keeled hooked beak
                  of dark horn, glowing cracks round the amethyst (on Head)
    JawMesh       the deep lower jaw, on Jaw (never name a mesh like a bone: it takes the bone's place)
    Core          the heart: the shell's dome under the plates, violet and glowing, so it shows in the cracks
    Plate0..7Mesh the plates (Drayton: "i want the player to have to hit the plates to expose and deal damage to the
                  actual enemy"): a Voronoi split of the dome into ~50 plates, lifted and shrunk so the cracks glow,
                  in 8 wedges round the shell (Plate0 over the neck, counting round toward +x), one mesh a wedge on
                  its own bone, so the game (PlateShell) can knock a wedge off
    Heart0..7Mesh a cluster of amethyst points under each wedge, on its bone, taller than the plates: the game shows
                  them only once that wedge breaks, and grows them out by scaling the bone
    Geode         the hole burst open on top: its bed of small points, the slabs shoved up round it, crystals in the seams
    Crystal0..8   the amethyst points standing out of it, each on its own bone so they can flare, shiver and sink
    HeadBits      the slit eyes, the amethyst bursting out of the skull and the spines on the brows and cheeks, on
                  Head; JawBits the spines under the jaw, on Jaw
All are skinned to one skeleton:
    Body                where the shell is and how it leans (everything but the feet hangs off it)
      Shell             the shell itself (it squashes and lifts on its own when the legs push)
        Crystal0..8
        Plate0..7       never keyed by a clip, so the game can pose them
      Neck > Neck2 > Head > Jaw   the neck pulls into the shell when it withdraws; Neck2 is its upper bend
      HipFR, HipFL, HipBR, HipBL    the upper legs
      ShinFR .. ShinBL              the lower legs, each with Spur<leg>, its crystals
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
import geodeback_body
import glb_kit
from glb_kit import Anim, Material, Mesh, Node, Rx, Ry, Rz, mat_to_quat, write_glb

# Drayton, Dec 21 2026, from the part-by-part mockups (`geodeback_mockups.py`): "surface B ... makes the enemy feel
# much more in line with the style": pixel texels like the other enemies (glb_kit's 40 px/m, crisp), painted the
# way the sprites are (clustered cells, a dark pixel line low and right, a lit one high and left), never single-texel
# noise (the first pixel textures, Dec 20, read as speckle)

HERE = os.path.dirname(os.path.abspath(__file__))
OUTLINE = 0.02                # hull outline, metres (the game draws its own 1 px line and hides this one)
VOX = 0.045                   # the flesh is wrapped at this many metres a cell
VOX_FACE = 0.02               # the face, wrapped finer so the beak, brows and eye sockets keep their shape
SEED = 5

# ---- colours: black basalt (Drayton, Dec 21 2026, "for color i like black basalt", option B of the colour mockup):
# near-black stone and skin, magenta crystal glowing in the cracks, a pale ash beak and toenails so the face reads
def hexc(h):
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

# Drayton, Dec 21 2026: "the color scheme should allow the legs and heads to be distinguished from the shell better": the
# shell a step nearer black, everything alive cool slate. Of ash, plum, umber and slate, slate stood out from the shell,
# the floor and the walls alike in the Amethyst rooms' warm pink light, which turns greys brown
LIMB = [hexc(c) for c in ('1d2831', '3a4c59', '50687a', '6b8391', '859cab')]                    # the stones on the legs
HIDE = [hexc(c) for c in ('0f151b', '1c2730', '2d3e4a', '415564', '577082', '728b9b', '90a7b4', 'b0c1c9')]   # neck, tail, legs
CLAW = [hexc(c) for c in ('2b2629', '4e474a', '7d7274', 'aa9ea0', 'c4b8b4')]                               # claws: pale worn horn
STONE = [hexc(c) for c in ('08070b', '121016', '1b1921', '27242e', '343039')]   # the shell: dark crack .. lit top
CRACK = hexc('060509')
FACE = [hexc(c) for c in ('1d2831', '344655', '4c6373', '6b8292', '899fae', 'a8bbc7')]   # the head: a shade paler
FACE_HORN = [hexc(c) for c in ('2b2629', '4a4347', '6d6366', '918589')]                 # its beak: old bone
SKIN = [hexc(c) for c in ('0f0d13', '1b1820', '28242d', '36313c', '46404d', '5a5262')]
HORN = [hexc(c) for c in ('3a3438', '5e5559', '857a7c', 'aa9ea0')]               # beak and toenails: ash bone
AMETHYST = [hexc(c) for c in ('2a0420', '4e0a3c', '8a1a68', 'c93a98', 'f06cc4', 'ffd0f0')]   # magenta crystal
GLOW = (1.0, 0.25, 0.75)                                                           # its emissive colour
EYE_PINK = hexc('ffd0f0')
BONE = [hexc(c) for c in ('2a2628', '4e474a', '7a7072', 'a39a96')]   # (the old skull's; kept for the mockups)
ASH = [hexc(c) for c in ('2e2a2c', '48403f', '645a55', '7e726a')]
VEIN = hexc('3b1450')

# ---- the body, in metres
# Drayton, Dec 21 2026: "can we change the shape of the shell to be more turtle like too. i feel like it is
# contributing to the strangeness": the dome used to stand on its middle 0.6 m above the rim, so it bulged out past
# the rim like a boulder. Now it is a carapace: widest at the rim, lower and longer, rising to a low crown.
SHELL_C = np.array([0.0, 0.8, -0.12])      # the dome's middle (just above the rim: widest there)
SHELL_R = np.array([1.32, 1.12, 1.68])     # its radii: across, up, front to back
SHELL_FLOOR = 0.66                         # the dome is cut flat here (the underside, the plastron)
# Drayton, Dec 21 2026: "add spots in the shell that make the head and legs look more natural. then it will read
# more as a turtle": the shell's rim arches up over the neck, each leg and the tail like a tortoise's carapace, and
# stays low only along the sides between the legs (the bridge). (angle from the front round toward +x, degrees;
# height of the arch's top above SHELL_FLOOR; half-width, degrees)
ARCHES = ((0.0, 0.6, 30.0), (50.0, 0.62, 30.0), (-50.0, 0.62, 30.0), (134.0, 0.56, 28.0), (-134.0, 0.56, 28.0),
          (180.0, 0.26, 22.0))


def rim_y(p):
    """How low the shell comes down at a point's bearing round the shell (its rim, with the openings)."""
    a = math.degrees(math.atan2(p[0] - SHELL_C[0], p[2] - SHELL_C[2]))
    h = 0.0
    for c, ht, w in ARCHES:
        d = abs((a - c + 180.0) % 360.0 - 180.0)
        if d < w:
            h = max(h, ht * math.cos(math.pi / 2 * d / w) ** 1.2)
    return SHELL_FLOOR + h


GEODE_DIR = np.array([0.0, 1.0, 0.1])      # where the geode opens: on the crown, between the vertebral scutes
CRYSTALS = 9
# the crown's points: where each stands (across, along, metres from the crown's middle), which way it leans, its length and
# radius. Uneven on purpose, one great point and the rest thrown out round it, most of them backward
CROWN = ((-0.04, -0.08, -0.14, -0.24, 1.02, 0.2), (0.24, 0.17, 0.5, 0.42, 0.7, 0.14), (-0.28, 0.12, -0.7, 0.3, 0.6, 0.13),
         (0.26, -0.28, 0.55, -0.6, 0.66, 0.135), (-0.2, -0.36, -0.4, -0.85, 0.82, 0.15), (0.0, 0.38, 0.05, 0.95, 0.42, 0.1),
         (0.46, -0.05, 1.15, -0.05, 0.46, 0.1), (-0.48, -0.14, -1.25, -0.1, 0.38, 0.09), (0.08, -0.56, 0.15, -1.3, 0.46, 0.1))


def crown_r(a):
    """How far the crown's hole reaches at bearing a: broken wide open, longer behind and on its left."""
    return 0.5 + 0.09 * math.sin(2 * a + 0.8) + 0.07 * math.sin(3 * a + 2.1) + 0.05 * math.sin(7 * a) - 0.06 * math.cos(a)


def on_dome(x, z, lift=0.0):
    """The point of the shell's dome over (x, z), and its normal there."""
    u, w = (x - SHELL_C[0]) / SHELL_R[0], (z - SHELL_C[2]) / SHELL_R[2]
    p = SHELL_C + SHELL_R * [u, math.sqrt(max(1 - u * u - w * w, 0)), w]
    n = (p - SHELL_C) / SHELL_R ** 2
    n = n / np.linalg.norm(n)
    return p + n * lift, n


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
HEAD_AT = np.array([0.0, 1.04, 1.12])          # the Head bone: the back of the head, where it is (its tip 2.24 out)
HEAD_PITCH = 10.0                              # degrees the skull is tipped snout-down
HEAD_SCALE = 1.1                               # (the turtle head is shorter than the skull was, so bigger: the
                                               # drawing's head is big for its body)
# the head (Drayton, Dec 21 2026: "forget about the picture and design the head like you think it should look to be
# most fitting with the theme of the game, not cartoonish, scary, and profressional"; it replaces the drawing's round
# turtle head): an old alligator snapper's head gone to stone. Low and wedge-shaped, broad over the jaw muscles and
# narrowing to a heavy hooked beak of dark horn worn pale along its cutting edge; basalt plates over the skull with a
# crest down the middle; small eyes sunk under heavy brow ridges; knobs and spines along the jaws and brows; amethyst
# bursting out of the back of the skull on one side, through cracks that glow. The lower jaw is deep and heavy, its own
# mesh on Jaw, shut at rest.
HEAD_C0 = np.array([0.0, 0.92, 2.32])          # the middle of the head as modelled
SOCKETS0 = [HEAD_C0 + [s * 0.205, 0.0, 0.27] for s in (1, -1)]
SOCKET_R = np.array([0.074, 0.04, 0.066])
NOSTRILS0 = [HEAD_C0 + [s * 0.035, -0.052, 0.49] for s in (1, -1)]
# amethyst through the skull, as modelled: (root, direction, radius, length); a cluster bursting out behind the left
# brow and a lone shard out of the right one
HEAD_CRYSTALS = [((-0.15, 0.13, -0.1), (-0.45, 1.0, -0.45), 0.085, 0.52),
                 ((-0.05, 0.16, -0.2), (-0.1, 1.0, -0.7), 0.06, 0.36),
                 ((-0.25, 0.07, -0.02), (-1.0, 0.8, -0.15), 0.055, 0.3),
                 ((-0.1, 0.13, 0.05), (-0.25, 1.0, 0.3), 0.04, 0.2),
                 ((-0.22, 0.05, -0.2), (-0.8, 0.6, -0.6), 0.045, 0.24),
                 ((0.19, 0.11, 0.04), (0.6, 1.0, -0.35), 0.045, 0.24)]
# the glowing cracks they opened, as modelled polylines over the skull
HEAD_CRACKS = [((-0.15, 0.15, -0.1), (-0.08, 0.17, 0.0), (-0.1, 0.16, 0.1), (-0.06, 0.14, 0.18)),
               ((-0.15, 0.15, -0.1), (-0.25, 0.1, -0.16), (-0.31, 0.0, -0.1)),
               ((-0.05, 0.18, -0.2), (0.05, 0.18, -0.16), (0.12, 0.16, -0.05), (0.19, 0.12, 0.04)),
               ((-0.25, 0.07, -0.02), (-0.28, 0.0, 0.1), (-0.3, -0.06, 0.12))]


def eye_dir(s):
    """Which way the eye on side s (1 right, -1 left) looks, as modelled: out to its side and forward."""
    d = np.array([s * 0.7, 0.05, 0.7])
    return d / np.linalg.norm(d)


def tomium_y(z):
    """The upper jaw's cutting edge, as modelled: its height at z (along the gape and the beak)."""
    return HEAD_C0[1] - 0.165 - 0.035 * np.clip((z - HEAD_C0[2]) / 0.55, 0, 1)
_HR = np.array([[1, 0, 0], [0, math.cos(math.radians(HEAD_PITCH)), -math.sin(math.radians(HEAD_PITCH))],
                [0, math.sin(math.radians(HEAD_PITCH)), math.cos(math.radians(HEAD_PITCH))]])


def head_xf(p, vec=False):
    """A point (or, vec=True, a direction) of the level skull as modelled, carried to where the skull is."""
    p = np.asarray(p, float)
    return p @ _HR.T if vec else (p - HEAD_AT0) @ _HR.T * HEAD_SCALE + HEAD_AT


def seg_dist(q, a, b):
    """Distance from q to the segment a-b."""
    a, b = np.asarray(a, float), np.asarray(b, float)
    t = float(np.clip((q - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1))
    return float(np.linalg.norm(q - a - t * (b - a)))


JAW_HINGE = head_xf(HEAD_C0 + [0.0, -0.12, 0.0])
EYES = [head_xf(c - eye_dir(s) * 0.004) for s, c in zip((1, -1), SOCKETS0)]   # the eyes, sunk in their sockets
EYE_R = 0.03 * HEAD_SCALE
LEGS = geodeback_body.LEGS                      # hip, knee, foot of each
TAIL = geodeback_body.TAIL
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
    rim = np.array(hexc('c93a98'), float)
    return rim + (np.array(EYE_PINK, float) - rim) * np.sin(v * math.pi)[..., None] ** 0.6


# ---- pixel-art tiles (the game's look; the smooth tiles above are kept for geodeback_mockups.py's option A)
def cell_labels(size, pts, stretch=1.0):
    """Which of the seed points `pts` ((n, 2) x, y in pixels) each pixel of a wrapping size x size tile is nearest,
    and its offset from that seed; stretch > 1 makes the cells long across x."""
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    best = np.full((size, size), 1e9)
    lab = np.zeros((size, size), int)
    off = np.zeros((size, size, 2))
    for i, (px, py) in enumerate(pts):
        dx = (xx - px + size / 2) % size - size / 2
        dy = (yy - py + size / 2) % size - size / 2
        d = dy * dy + (dx / stretch) ** 2
        m = d < best
        best[m] = d[m]
        lab[m] = i
        off[m] = np.stack([dx, dy], -1)[m]
    return lab, off


def edges_of(lab):
    """Pixels whose neighbour below or to the right is another cell (the dark line), and above or to the left (lit)."""
    dn = (np.roll(lab, -1, 0) != lab) | (np.roll(lab, -1, 1) != lab)
    up = (np.roll(lab, 1, 0) != lab) | (np.roll(lab, 1, 1) != lab)
    return dn, up & ~dn


def pix_scales(cols, size=64, rows=10, seed=3, stretch=1.25):
    """Scaled hide drawn like the sprites' legs: rows of rounded scales on a staggered grid, each one flat shade with
    a lit cap high on the left, a dark pixel line along its lower right and a lit one along its upper left."""
    rng = np.random.default_rng(seed)
    per = max(3, int(round(rows / stretch)))
    pts = []
    for gy in range(rows):
        for gx in range(per):
            pts.append(((gx + 0.5 * (gy % 2) + rng.uniform(-0.22, 0.22)) * size / per,
                        (gy + rng.uniform(-0.2, 0.2)) * size / rows))
    lab, off = cell_labels(size, np.array(pts), stretch)
    k = len(cols)
    base = rng.choice([k // 2 - 1, k // 2, k // 2], len(pts))
    idx = base[lab]
    r = size / rows
    cap = (off[..., 1] < -0.1 * r) & (off[..., 0] < 0.15 * r) & (off[..., 0] > -0.55 * r * stretch)
    idx = np.where(cap, idx + 1, idx)
    dn, up = edges_of(lab)
    idx = np.where(up, np.maximum(idx, base[lab] + 1), idx)
    idx = np.where(dn, 0, idx)
    return np.array(cols, float)[np.clip(idx, 0, k - 1)]


def pix_stone(cols, size=64, seed=30, light=1):
    """Basalt drawn in pixels: broad flat patches in two neighbouring shades (lighter on the lit stones, `light` 0 ..
    2), a dark line low and right along some patch edges, cracks one pixel wide with a lit lip above them, a few dark
    pits. (The heart shows in the real cracks; the magenta texels once dotted in here read as stray pixels.)"""
    rng = np.random.default_rng(seed)
    n = 26
    lab, off = cell_labels(size, rng.uniform(0, size, (n, 2)))
    lo = light + 1                                        # the patches' darker shade
    tone = lo + (rng.random(n) < 0.5)
    idx = tone[lab]
    dn, up = edges_of(lab)
    keep = rng.random(n) < 0.55                           # only some patches are outlined: stone, not tiles
    idx = np.where(dn & keep[lab], lo - 1, idx)
    idx = np.where(up & keep[lab], np.minimum(tone[lab] + 1, len(cols) - 1), idx)
    cr = crack_mask(size, 3, seed + 3, step=2.0, length=(8, 18)) > 0.5
    lip = np.roll(np.roll(cr, -1, 0), 0, 1) & ~cr          # the pixel above a crack catches the light
    idx = np.where(lip, np.minimum(idx + 1, len(cols) - 1), idx)
    idx = np.where(cr, 0, idx)
    col = np.array(cols, float)[np.clip(idx, 0, len(cols) - 1)]
    for _ in range(5):                                    # pits: 2x2 dark
        y, x = rng.integers(0, size, 2)
        col[y:y + 2, x:x + 2] = cols[0]
    return col


def pix_horn(cols, size=32, seed=4):
    """Beak and toenail horn: growth bands across it, two to four pixels tall, alternating shades with a darker line
    under every other one, their edges wandering a pixel up and down."""
    rng = np.random.default_rng(seed)
    rows = np.zeros(size, int)
    y, i = 0, 0
    while y < size:
        h = int(rng.integers(2, 5))
        rows[y:y + h] = i
        y, i = y + h, i + 1
    wob = np.round(np.sin(np.arange(size) / size * math.tau * 2 + rng.uniform(0, 6)) * 0.8).astype(int)
    band = rows[(np.arange(size)[:, None] + wob[None, :]) % size]
    k = len(cols)
    tone = np.where(np.arange(band.max() + 1) % 2, k - 1, k - 2)
    idx = tone[band]
    under = (np.roll(band, -1, 0) != band) & (band % 2 == 1)
    idx = np.where(under, k - 3, idx)
    return np.array(cols, float)[np.clip(idx, 0, k - 1)]


def pix_glow(cols, size=32, seed=8):
    """The heart and the geode's bowl in pixels: crystal shades in flat cells, a bright line along each upper left."""
    rng = np.random.default_rng(seed)
    lab, _ = cell_labels(size, rng.uniform(0, size, (16, 2)))
    k = len(cols)
    tone = rng.integers(0, k - 1, 16)
    dn, up = edges_of(lab)
    idx = np.where(up, k - 1, np.where(dn, 0, tone[lab]))
    return np.array(cols, float)[idx]


def pix_crystal():
    """A crystal point in pixels: deep at the root, lighter up the faces, a lit edge down one side and a dark one
    down the other."""
    h, w = 24, 8
    t = np.linspace(0, 1, h)[::-1, None] + np.zeros((1, w))
    across = np.abs(np.linspace(-1, 1, w))[None, :]
    c = AMETHYST[1:]
    q = np.clip((0.15 + 0.75 * t - 0.3 * across) * (len(c) - 1), 0, len(c) - 1).astype(int)
    q[:, 1] = np.minimum(q[:, 1] + 1, len(c) - 1)
    q[:, -1] = np.maximum(q[:, -1] - 1, 0)
    return np.array(c, float)[q]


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


def leg_crystals():
    """Crystals growing out of each elbow and knee (Drayton, Dec 21 2026, legs option D of the mockups): a great point
    raked back, two lesser ones and a few splinters at their foot. A list of (leg, base, direction, radius, length)."""
    out_ = []
    for k, (hip, knee, foot) in LEGS.items():
        out = np.array([np.sign(hip[0]), 0.0, 0.0])
        lr = np.random.default_rng(61 + list(LEGS).index(k))
        front = k[0] == 'F'
        sc = 1.0 if front else 0.75
        root = knee + out * 0.12 + [0, 0.05, -0.06 if front else 0.08]
        for j, (up, back, r_, ln) in enumerate(((0.75, -0.75, 0.085, 0.52), (0.25, -0.5, 0.06, 0.34), (1.2, -0.2, 0.055, 0.3),
                                                (0.1, 0.3, 0.035, 0.18), (0.6, 0.5, 0.035, 0.16))):
            d = norm(out + np.array([0, up, back if front else -0.4 * back]) + lr.normal(0, 0.12, 3))
            at_ = root + np.array([0, 0.05 * (up - 0.5), 0.09 * (back + 0.2)]) + lr.normal(0, 0.015, 3)
            out_.append((k, at_, d, r_ * sc, ln * sc * lr.uniform(0.85, 1.15)))
    return out_


def face_volume(lower):
    """The head on a finer grid (VOX_FACE), like flesh_volume: lower=False the head (a low wedge of a skull, jaw
    muscles, crest, brow ridges, knobs, snout and the hooked upper beak; eye sockets, nostrils and the gape carved in);
    lower=True the deep lower jaw alone, shut (on the Jaw bone, its own mesh so the mouth opens cleanly).
    Returns (field, origin, parts)."""
    lo = np.array([-0.5, 0.42, 1.72])
    hi = np.array([0.5, 1.24, 3.04])
    n = np.ceil((hi - lo) / VOX_FACE).astype(int) + 1
    xs = [lo[i] + VOX_FACE * np.arange(n[i]) for i in range(3)]
    X, Y, Z = np.meshgrid(*xs, indexing='ij')
    P = np.stack([X, Y, Z], -1)

    def capsule(a, b, ra, rb, sx=1.0):
        """(sx > 1: narrower across, so the beak is a keel, not a tube)"""
        a, b = np.asarray(a, float), np.asarray(b, float)
        ab = b - a
        t = np.clip(((P - a) @ ab) / (ab @ ab), 0, 1)
        d = P - a - t[..., None] * ab
        d[..., 0] *= sx
        return (ra + (rb - ra) * t) - np.linalg.norm(d, axis=-1)

    def blob(c, r):
        r = np.asarray(r, float)
        return (1.0 - np.linalg.norm((P - c) / r, axis=-1)) * r.min()

    c = HEAD_C0
    rng = np.random.default_rng(71 if lower else 70)
    parts = {}
    if lower:
        # a deep, heavy jaw: two rami from the hinge, a floor between them, the chin turning up behind the hook
        for sg in (1, -1):
            parts['jaw_r%d' % sg] = capsule(c + [sg * 0.21, -0.17, -0.03], c + [sg * 0.05, -0.245, 0.47], 0.085, 0.045)
            # a row of knobs along the bottom of each side, like the old snapper's
            for k in range(4):
                u = 0.12 + 0.22 * k
                q = c + [sg * (0.2 - 0.15 * u), -0.17 - 0.075 * u, -0.03 + 0.53 * u]
                r = 0.085 - 0.04 * u
                parts['jaw_k%d%d' % (sg, k)] = blob(q + [sg * r * 0.55, -r * 0.75, 0], [0.032, 0.03, 0.04])
        parts['jaw_floor'] = blob(c + [0, -0.235, 0.22], [0.18, 0.08, 0.28])
        parts['jaw_chin'] = capsule(c + [0, -0.27, 0.4], c + [0, -0.225, 0.53], 0.055, 0.02)
    else:
        parts['cranium'] = blob(c + [0, 0.0, -0.06], [0.3, 0.19, 0.38])
        parts['crest'] = capsule(c + [0, 0.16, -0.32], c + [0, 0.1, 0.26], 0.04, 0.028)
        for sg in (1, -1):
            # the jaw muscles: the head is widest here, behind the eyes
            parts['cheek%d' % sg] = blob(c + [sg * 0.21, -0.07, -0.04], [0.19, 0.18, 0.25])
            # the brow ridge: a heavy bar from the temple forward over the eye, down toward the snout
            parts['brow%d' % sg] = capsule(c + [sg * 0.28, 0.08, 0.06], c + [sg * 0.1, 0.05, 0.38], 0.055, 0.035)
        # the snout: broad and flat, wider than it is tall (Drayton, Dec 21 2026: a round snout between two side
        # lobes, ending in a long pale hook, read as "balls and a dick")
        parts['snout'] = blob(c + [0, -0.07, 0.2], [0.26, 0.12, 0.25])
        # the upper beak: one hard-edged wedge, a V seen from above and from the front, a roof ridge along the top,
        # its front curling steeply down into a short hooked point just past the lower jaw
        L = P - c
        z, y, ax = L[..., 2], L[..., 1], np.abs(L[..., 0])
        t = np.clip((z - 0.2) / 0.4, 0, 1)
        top = 0.04 - 0.3 * np.clip(z - 0.25, 0, 0.25) - 1.15 * np.clip(z - 0.5, 0, None) - 0.4 * ax
        bot = tomium_y(z + c[2]) - c[1] - 0.065 * np.clip((z - 0.46) / 0.12, 0, 1) ** 1.5
        s_ = np.clip((y - bot) / np.maximum(top - bot, 0.02), 0, 1)
        hw = (0.28 * (1 - t) ** 1.3 + 0.035 * t) * (0.55 + 0.45 * s_)
        front = 0.6 + 0.12 * (y + 0.1)
        parts['beak'] = np.minimum.reduce([hw - ax, top - y, y - bot, front - z, z - 0.12]) * 0.8
        parts['throat'] = blob(c + [0, -0.19, -0.08], [0.24, 0.12, 0.28])
        # knobs over the skull and down the cheeks: rough, not a smooth dome
        for k in range(26):
            th = rng.uniform(-math.pi, math.pi)
            ph = rng.uniform(-0.2, 1.0)
            d = np.array([math.sin(th) * math.cos(ph * 0.9), math.sin(ph * 0.9) * 0.9 + 0.1, math.cos(th) * math.cos(ph)])
            q = c + [0, -0.02, -0.06] + d * [0.31, 0.19, 0.36]
            if q[2] > c[2] + 0.3 or q[2] < c[2] - 0.32:
                continue
            r = rng.uniform(0.022, 0.04)
            parts['knob%d' % k] = blob(q, [r, r * 0.8, r * 1.2])
    k = 0.03
    acc = np.full(X.shape, -1.0)
    for v in parts.values():
        h = np.clip(0.5 + 0.5 * (v - acc) / k, 0, 1)
        acc = acc * (1 - h) + v * h + k * h * (1 - h)
    if not lower:
        for q in SOCKETS0:                                # the eye sockets under the brow
            acc = np.minimum(acc, -blob(q, SOCKET_R))
        for q in NOSTRILS0:
            acc = np.minimum(acc, np.linalg.norm(P - q, axis=-1) - 0.016)
        # the upper jaw hollowed underneath, so the lower jaw sits up inside it, and the gape cut along each side
        acc = np.minimum(acc, -capsule(c + [0, -0.215, 0.12], c + [0, -0.235, 0.54], 0.11, 0.035))
        for sg in (1, -1):
            acc = np.minimum(acc, -capsule(c + [sg * 0.27, -0.175, -0.12], c + [sg * 0.1, -0.2, 0.42], 0.016, 0.012))
    edge = np.zeros(X.shape, bool)                        # closed at the grid's walls
    edge[[0, -1], :, :] = edge[:, [0, -1], :] = edge[:, :, [0, -1]] = True
    acc = np.where(edge, -1.0, acc)
    return acc, lo, parts


# ===================================================================== the tortoise
def geodeback():
    rng = np.random.default_rng(SEED)

    # ---- materials (pixel tiles, black basalt)
    m_skin = Material('geo_skin', img(pix_scales(FACE, 64, 9, 3, 1.0)), rough=0.9)
    m_brow = Material('geo_brow', img(pix_scales(FACE[1:5], 32, 6, 9, 1.6)), rough=0.9)   # the brow band: darker
    m_horn = Material('geo_horn', img(pix_horn(HORN)), rough=0.6)
    m_beak = Material('geo_beak', img(pix_horn(FACE_HORN, seed=6)), rough=0.45)               # the beak's dark horn
    m_void = Material('geo_void', img(np.full((4, 4, 3), hexc('0a0308'), float)), rough=1.0,   # eye sockets and
                      emissive=(0.07, 0.01, 0.05))                                              # nostrils: a glow deep in
    m_mouth = Material('geo_mouth', img(pix_glow([hexc('140409'), hexc('2a0a1c'), hexc('4e0a3c')], 16, 12)),
                       rough=0.8, emissive=(0.25, 0.05, 0.18), emissive_tex=True)              # inside the beak
    m_core = Material('geo_core', img(pix_glow(AMETHYST[1:5], 32, 6)), rough=0.6,       # the glowing heart
                      emissive=tuple(0.6 * g for g in GLOW), emissive_tex=True)
    m_rock = [Material('geo_rock%d' % i, img(pix_stone(STONE, 64, 30 + i, i)), rough=0.95) for i in range(3)]
    m_limb = [Material('geo_limb%d' % i, img(pix_stone(LIMB, 64, 40 + i, i)), rough=0.95) for i in range(3)]   # the leg stones
    m_skull = Material('geo_skull', img(pix_stone(FACE[:5], 64, 37, 1)), rough=0.95)
    m_crys = Material('geo_crystal', img(pix_crystal()), rough=0.25, emissive=(1.0, 0.5, 0.85), emissive_tex=True)
    m_eye = Material('geo_eye', img(eye_tex()), rough=0.3,
                     emissive=(1.0, 0.5, 0.9), emissive_tex=True)

    # ---- skeleton
    root = Node('Geodeback')
    body = root.add(Node('Body', t=BODY_J))
    shell = body.add(Node('Shell'))
    neck = body.add(Node('Neck', t=NECK_PTS[0] - BODY_J))
    neck2 = neck.add(Node('Neck2', t=NECK2_AT - NECK_PTS[0]))
    head = neck2.add(Node('Head', t=HEAD_AT - NECK2_AT))
    jaw = head.add(Node('Jaw', t=JAW_HINGE - HEAD_AT))
    tail = body.add(Node('Tail', t=np.array(TAIL[0]) - BODY_J))
    hips, shins, spurs, feet = {}, {}, {}, {}
    for k, (hip, knee, foot) in LEGS.items():
        hips[k] = body.add(Node('Hip' + k, t=hip - BODY_J))
        shins[k] = body.add(Node('Shin' + k, t=knee - BODY_J))
        spurs[k] = shins[k].add(Node('Spur' + k))                         # its crystals, drawn in when it hides
        feet[k] = root.add(Node('Foot' + k, t=foot.copy()))
    gpos = SHELL_C + norm(GEODE_DIR / SHELL_R) * 0 + 0                      # placeholder, set below
    # the geode's middle on the dome: along GEODE_DIR from the dome's centre, onto its surface
    gd = norm(GEODE_DIR)
    s = 1.0 / np.linalg.norm(gd / SHELL_R)
    gpos = SHELL_C + gd * s
    crystals = []
    crys_specs = []
    for i, (x_, z_, lx, lz, length, r) in enumerate(CROWN):
        p_, n_ = on_dome(gpos[0] + x_, gpos[2] + z_)
        base = p_ - n_ * 0.12
        crys_specs.append((base, norm([lx, 1.0, lz]), r, length))
        crystals.append(shell.add(Node('Crystal%d' % i, t=base - BODY_J)))
    # ---- the shell's plates: a Voronoi split of the dome round seeds spread evenly over it (a Fibonacci spiral, and
    # a ring of bigger ones round the rim like the drawing's skirt of stones), none where the geode opens. The plates
    # fall into PLATES wedges round the shell, Plate0 over the neck and counting round toward +x; each wedge is on
    # its own bone, so the game can knock it off and bare the heart underneath
    # the seeds are laid out like a turtle's scutes: a row of vertebrals down the middle (one before the geode, two
    # behind it), four costals up each flank, and a ring of 24 marginals round the rim. keel[k]: how much the scute
    # rises to a ridge in its middle (the vertebrals and costals carry the snapper's three keels of knobs)
    seeds, keel = [], []

    def seed_at(th_deg, el_deg):
        th, el = math.radians(th_deg), math.radians(el_deg)
        return norm(np.array([math.sin(th) * math.cos(el), math.sin(el), math.cos(th) * math.cos(el)]))
    for th_, el_ in ((0, 48), (180, 52), (180, 24)):
        seeds.append(seed_at(th_, el_))
        keel.append(1.0)
    for sg in (1, -1):
        for th_, el_ in ((38, 34), (72, 40), (108, 40), (142, 34)):
            seeds.append(seed_at(sg * th_, el_))
            keel.append(0.7)
    for i in range(24):
        a = math.tau * i / 24                       # (one over the neck: the nuchal, one over the tail)
        p = np.array([SHELL_C[0] + math.sin(a) * SHELL_R[0] * 0.98, 0.0, SHELL_C[2] + math.cos(a) * SHELL_R[2] * 0.98])
        p[1] = rim_y(p) + 0.1
        seeds.append(norm(p - SHELL_C))
        keel.append(0.0)
    # broken, not cut (the seams used to run dead straight, one down the middle of each flank): the scutes a little out
    # of true, and the ground they are drawn on warped, so every seam wanders
    jit = np.random.default_rng(19)
    seeds = [norm(sd + jit.normal(0, 0.05 if kl_ else 0.02, 3)) for sd, kl_ in zip(seeds, keel)]
    WARP = [(jit.normal(0, 1, 3) * f_, jit.uniform(0, math.tau), jit.normal(0, 1, 3) * a_)
            for f_, a_ in ((3.5, 0.035), (3.5, 0.035), (8, 0.02), (8, 0.02), (17, 0.011), (17, 0.011))]

    def warp(d_):
        return d_ + sum(math.sin(w_ @ d_ + ph_) * am_ for w_, ph_, am_ in WARP)
    rings_, segs_ = 42, 80
    noise = np.random.default_rng(11)
    grid = {}
    for i in range(rings_ + 1):
        phi = math.pi / 2 * (1 - i / rings_ * 1.4)                    # from the top down past the equator
        for j in range(segs_):
            th = math.tau * j / segs_
            d = np.array([math.cos(phi) * math.cos(th), math.sin(phi), math.cos(phi) * math.sin(th)])
            p = SHELL_C + d * SHELL_R
            p[1] = max(p[1], rim_y(p) - 0.02)
            grid[i, j] = p + norm(d / SHELL_R) * noise.normal(0, 0.012)
    plate_tris = {}
    for i in range(rings_):
        for j in range(segs_):
            a_, b_, c_, d_ = grid[i, j], grid[i, (j + 1) % segs_], grid[i + 1, (j + 1) % segs_], grid[i + 1, j]
            for tri_ in ((a_, b_, c_), (a_, c_, d_)):
                cen = sum(tri_) / 3
                off_ = cen - gpos
                if math.hypot(off_[0], off_[2]) < crown_r(math.atan2(off_[0], off_[2])) or cen[1] < rim_y(cen):
                    continue
                dn = norm(cen - SHELL_C)
                dw = warp(dn)
                k = int(np.argmax([dw @ sd for sd in seeds]))
                plate_tris.setdefault(k, []).append(tri_)
    # no scrap of one scute stranded inside another: a triangle with two neighbours in the same other scute joins it
    key = lambda q: tuple(np.round(q, 5))
    owner = {tuple(key(q) for q in tri_): k for k, tl in plate_tris.items() for tri_ in tl}
    shape_ = {tuple(key(q) for q in tri_): tri_ for tl in plate_tris.values() for tri_ in tl}
    by_edge = {}
    for t_ in owner:
        for e_ in ((t_[0], t_[1]), (t_[1], t_[2]), (t_[2], t_[0])):
            by_edge.setdefault(frozenset(e_), []).append(t_)
    for _ in range(8):
        for t_ in list(owner):
            near = [owner[o] for e_ in ((t_[0], t_[1]), (t_[1], t_[2]), (t_[2], t_[0])) for o in by_edge[frozenset(e_)] if o != t_]
            for k in set(near):
                if k != owner[t_] and near.count(k) >= 2:
                    owner[t_] = k
    plate_tris = {}
    for t_, k in owner.items():
        plate_tris.setdefault(k, []).append(shape_[t_])
    # the seams follow the grid's triangles in a saw's teeth: ease each border into a line, leaving it a little ragged
    owners = {}
    for k, tl in plate_tris.items():
        for tri_ in tl:
            for e0, e1 in ((0, 1), (1, 2), (2, 0)):
                owners.setdefault(frozenset((key(tri_[e0]), key(tri_[e1]))), []).append(k)
    nxt = {}
    for e_, ks in owners.items():
        if len(e_) == 2 and (len(ks) == 1 or ks[0] != ks[1]):
            a_, b_ = e_
            nxt.setdefault(a_, set()).add(b_)
            nxt.setdefault(b_, set()).add(a_)
    where_ = {q: np.array(q) for q in nxt}
    for _ in range(3):
        where_ = {q: 0.45 * where_[q] + 0.55 * np.mean([where_[o] for o in sorted(nxt[q])], 0) if len(nxt[q]) == 2 else where_[q]
                  for q in nxt}
    plate_tris = {k: [tuple(where_.get(key(q), q) for q in tri_) for tri_ in tl] for k, tl in plate_tris.items()}
    sections = [[] for _ in range(PLATES)]
    for k, tl in sorted(plate_tris.items()):
        c = np.array([q for tri_ in tl for q in tri_]).mean(0)
        a = math.atan2(c[0] - SHELL_C[0], c[2] - SHELL_C[2])             # 0 over the neck
        sections[int(round(a / math.tau * PLATES)) % PLATES].append((c, tl, keel[k]))
    plates = []
    for si, sec in enumerate(sections):
        c = np.mean([c_ for c_, _, _ in sec], 0)
        plates.append(shell.add(Node('Plate%d' % si, t=c - BODY_J)))
    order = [body, shell, neck, neck2, head, jaw, tail] + [d_[k] for d_ in (hips, shins, spurs, feet) for k in LEGS] + crystals + plates
    jid = {nd.name: i for i, nd in enumerate(order)}
    meshes = []

    # ---- the flesh: neck, tail and legs, sculpted (geodeback_body.py)
    flesh, _, body_s = geodeback_body.flesh([nd.name for nd in order], OUTLINE, NECK_PTS, NECK_RAD, HIDE, CLAW)
    meshes.append(('Flesh', flesh))
    lc = Mesh('LegCrystals', OUTLINE, smooth=False)
    leg_of = {}
    for k, base, d, r_, ln in leg_crystals():
        before = len(lc.groups[m_crys][0]) if m_crys in lc.groups else 0
        crystal(lc, m_crys, base, d, r_, ln, float(np.degrees(math.atan2(d[0], d[2]))))
        for q in lc.groups[m_crys][0][before:]:
            leg_of[tuple(np.round(q, 5))] = jid['Spur' + k]

    def lc_binder(pos):
        j = np.zeros((len(pos), 4), int)
        w = np.zeros((len(pos), 4))
        j[:, 0] = [leg_of.get(tuple(np.round(q, 5))) or leg_of[min(leg_of, key=lambda o: np.linalg.norm(q - o))] for q in pos]
        w[:, 0] = 1.0
        return j, w
    lc.binder = lc_binder
    meshes.append(('LegCrystals', lc))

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
        c0 = HEAD_C0
        cracks = [[np.array(q_) + c0 for q_ in cr] for cr in HEAD_CRACKS]
        roots = [np.array(r_[0]) + c0 for r_ in HEAD_CRYSTALS]
        gapes = [(c0 + [sg * 0.27, -0.175, -0.12], c0 + [sg * 0.1, -0.2, 0.42]) for sg in (1, -1)]
        for tri_ in f2:
            pa, pb, pc = v2[tri_]
            mid = (pa + pb + pc) / 3
            nz = norm(np.cross(pb - pa, pc - pa))
            o = [own2[i] for i in tri_]
            horn = sum(x.startswith(('beak', 'jaw_chin')) for x in o) >= 2 or mid[2] > c0[2] + 0.5
            # the cutting edges and the hook's point are worn pale; the rest of the horn is dark
            worn = tomium_y(mid[2]) - 0.02 < mid[1] < tomium_y(mid[2]) + 0.018 and mid[2] < c0[2] + 0.5
            if lower:
                uu = np.clip((mid[2] - c0[2] + 0.03) / 0.5, 0, 1)
                if nz[1] > 0.45 and mid[2] < c0[2] + 0.5 and abs(mid[0]) < 0.21 - 0.16 * uu - 0.04:
                    mat = m_mouth                                          # the inside of the mouth
                elif mid[2] > c0[2] + 0.36:
                    mat = m_beak                                           # the lower beak
                else:
                    mat = m_skin
            elif min(np.linalg.norm(mid - q) for q in NOSTRILS0) < 0.024:
                mat = m_void
            elif min(np.linalg.norm((mid - q) / SOCKET_R) for q in SOCKETS0) < 1.15:
                mat = m_void                                               # the inside of the sockets
            elif any(seg_dist(mid, a_, b_) < 0.024 for a_, b_ in gapes):
                mat = m_void                                               # the gape
            elif nz[1] < -0.3 and c0[2] + 0.1 < mid[2] < c0[2] + 0.56 and mid[1] < c0[1] - 0.13:
                mat = m_mouth                                              # the roof of the mouth, under the beak
            elif any(seg_dist(mid, cr[q_], cr[q_ + 1]) < 0.013 for cr in cracks for q_ in range(len(cr) - 1)) or \
                    min(np.linalg.norm(mid - r_) for r_ in roots) < 0.06:
                mat = m_core                                               # cracks glowing round the crystals
            elif horn and mid[2] > c0[2] + 0.36:
                mat = m_horn if worn else m_beak
            elif mid[1] < tomium_y(mid[2]) + 0.025 and mid[2] > c0[2] + 0.1:
                mat = m_beak                                               # the horn lip along the gape
            elif nz[1] > 0.4 and mid[1] > c0[1] + 0.02 and mid[2] < c0[2] + 0.4:
                mat = m_skull                                              # basalt plates over the skull
            elif any(x.startswith('brow') for x in o):
                mat = m_brow
            else:
                mat = m_skin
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
                        emissive=e_) for i, (c_, e_) in enumerate((('4e0a3c', (0.26, 0.05, 0.18)),
                                                                   ('a02478', (0.62, 0.15, 0.45)),
                                                                   ('f6a8de', (1.0, 0.55, 0.85))))]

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

    def plate_point(v_, c, nrm, span, kl=0.0):
        """Where a point of the dome's plate grid sits on its scute: pulled toward the scute's middle (a narrow
        groove round it, a little wider in places: a chipped rim), lifted off the heart, and raised in stepped growth
        rings toward a low peak, with a few lumps over it. kl: the keel's knob in the middle (vertebrals and costals);
        0 is a marginal, which flares out over the legs a little, like a carapace's rim."""
        r_ = min(np.linalg.norm(v_ - c) / span, 1.0)
        shrink = 1.0 - (0.05 + 0.02 * lumps(v_ * 2.3)) / span
        q = c + (v_ - c) * shrink
        st = (1 - r_) * 3.2                                           # three steps up to the middle, their edges worn
        ring = (math.floor(st) + float(sstep(st % 1.0, 0.62, 1.0))) / 3.2
        h = 0.05 + 0.05 * ring + 0.02 * (1 - r_) ** 2 + 0.012 * lumps(v_ * 1.7) - 0.03 * max(r_ - 0.85, 0) / 0.15
        h += kl * 0.13 * max(1 - r_ / 0.4, 0) ** 1.5                  # a keel knob rising in the middle
        if kl == 0.0:                                                 # the marginals: the rim flares out
            out = np.array([q[0] - SHELL_C[0], 0.0, q[2] - SHELL_C[2]])
            low = float(np.clip(1 - (q[1] - rim_y(q)) / 0.45, 0, 1))
            q = q + norm(out) * 0.07 * low
        return q + nrm * h

    def druse(m):
        """A crust of crystal points over the heart: cells spread over the dome (a Fibonacci sphere), each a
        faceted pyramid whose faces take the dark, middle or bright shade by how they face the light, so it
        glints like the inside of a geode."""
        dr = np.random.default_rng(57)
        rr = SHELL_R * 0.91
        n_ = 520
        for i in range(n_):
            y_ = 1 - 2 * (i + 0.5) / n_
            r_ = math.sqrt(max(1 - y_ * y_, 0))
            th = math.pi * (3 - math.sqrt(5)) * i
            d0 = np.array([r_ * math.cos(th), y_, r_ * math.sin(th)])
            base = SHELL_C + d0 * rr
            if base[1] < rim_y(base) + 0.09:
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
    def dome_tris(scale, below=0.0, rings=24, segs=48):
        """The dome at `scale` of the shell's radii as triangles (outward), cut along the rim (`rim_y` + below)."""
        rr = SHELL_R * scale
        pts = {}
        for i in range(rings + 1):
            phi = math.pi / 2 * (1 - i / rings * 1.4)
            for j in range(segs):
                th = math.tau * j / segs
                d = np.array([math.cos(phi) * math.cos(th), math.sin(phi), math.cos(phi) * math.sin(th)])
                q = SHELL_C + d * rr
                q[1] = max(q[1], rim_y(q) + below - 0.02)
                pts[i, j] = q
        out = []
        for i in range(rings):
            for j in range(segs):
                a_, b_, c_, d_ = pts[i, j], pts[i, (j + 1) % segs], pts[i + 1, (j + 1) % segs], pts[i + 1, j]
                for tri_ in ((a_, c_, b_), (a_, d_, c_)):
                    if any(q[1] > rim_y(q) + below - 0.019 for q in tri_):               # (down to a clean edge)
                        out.append(tri_)
        return out

    m_lining = Material('geo_lining', img(np.full((4, 4, 3), hexc('08070b'), float)), rough=1.0)

    def build_core(m):
        # the heart: the dome, just inside the plates so it glows in the cracks between them, cut along the rim
        # with its openings; inside it a dark lining (seen through the openings for the head and legs: the hollow
        # of the shell, not the far side's backfaces), and a crust of crystal points over it (the druse)
        for a_, b_, c_ in dome_tris(0.92, 0.07):
            if np.dot(np.cross(b_ - a_, c_ - a_), (a_ + b_ + c_) / 3 - SHELL_C) < 0:
                a_, c_ = c_, a_
            m.ptri(m_core, a_, b_, c_)
        for a_, b_, c_ in dome_tris(0.88, 0.0):
            if np.dot(np.cross(b_ - a_, c_ - a_), (a_ + b_ + c_) / 3 - SHELL_C) > 0:
                a_, c_ = c_, a_
            m.ptri(m_lining, a_, b_, c_)
        druse(m)
    rigid('Core', build_core, lambda q: 'Shell')

    # the plastron (the belly, seen when it lies flipped on its back in the boss fight): stone slabs over the heart's
    # flat underside, shrunk apart so the violet glows in wide cracks, with a hole in the middle where the heart shows
    # bare, the soft spot to hit. Legs, neck and tail come out through it.
    def build_plastron(m):
        y0 = SHELL_FLOOR - 0.035
        m.lathe(m_lining, [(1.0, -0.05), (1.0, 0.04), (0.001, 0.05)], 24, at(np.diag([SHELL_R[0] * 0.64, 1.0, SHELL_R[2] * 0.66, 1.0]),
                np.array([0, SHELL_FLOOR, SHELL_C[2]])), cap_bottom=False, cap_top=False)   # shut in dark stone from the sides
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

        def to_disc(q):
            """The square grid drawn into the belly's outline: a disc, cut back where a limb comes out."""
            q = np.array([q[0] * math.sqrt(1 - q[1] ** 2 / 2), q[1] * math.sqrt(1 - q[0] ** 2 / 2)]) * 0.98
            open_ = (rim_y(np.array([q[0] * rx, 0.0, q[1] * rz + SHELL_C[2]])) - SHELL_FLOOR) / 0.6 if q @ q > 1e-6 else 0
            return q * (1 - 0.24 * min(open_, 1) * (q @ q))
        for i in range(n_):
            for j in range(n_):
                q = [to_disc((-1 + 2 * (i + a) / n_, -1 + 2 * (j + b) / n_)) for a, b in ((0, 0), (1, 0), (1, 1), (0, 1))]
                for tri_ in ((q[0], q[1], q[2]), (q[0], q[2], q[3])):
                    cen = sum(tri_) / 3
                    if (cen[0] / 0.3) ** 2 + (cen[1] / 0.26) ** 2 < 1:
                        continue                                               # the bare heart
                    pts = [np.array([t_[0] * rx, t_[1] * rz]) for t_ in tri_]
                    c2 = np.array([cen[0] * rx, cen[1] * rz])
                    k2 = int(np.argmin([np.linalg.norm(c2 - s_) for s_ in seeds2]))
                    cells.setdefault(k2, []).append(pts)
        for k2, tl in cells.items():
            c = np.mean([q for t_ in tl for q in t_], 0)
            mat = m_rock[1 if k2 % 3 else 0]
            for t_ in tl:
                rim_ = (c[0] / rx) ** 2 + (c[1] / rz) ** 2 > 0.4             # the outer slabs close up: no glow at the edge
                q = [c + (v_ - c) * (1.03 if rim_ else 0.86) for v_ in t_]
                a3 = [np.array([v_[0], y0 - 0.05 * (1 - (v_[0] / rx) ** 2 - (v_[1] / rz) ** 2), v_[1] + SHELL_C[2]])
                      for v_ in q]
                m.ptri(mat, a3[0], a3[1], a3[2])                               # facing down (up when flipped)
        # the bare heart in the middle swells out a little, glowing (only just: upright it mustn't show under the
        # shell between the legs)
        m.ellipsoid(m_core, 0.3 * rx, 0.03, 0.26 * rz, 10, 4, at(np.eye(4), np.array([0, y0 + 0.02, SHELL_C[2]])))
        # and a crust of crystal points over the heart's underside, pointing down: in the bare middle they stand
        # proud (the soft spot glitters), elsewhere they only show in the cracks
        for i in range(260):
            a_, rad_ = pr.uniform(0, math.tau), math.sqrt(pr.uniform(0, 1)) * 0.55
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
            for c, _, _ in sec:
                d0 = norm((c - SHELL_C) / SHELL_R)
                n0 = norm(d0 / SHELL_R)
                tx = norm(np.cross(n0, [0, 1.0, 0.0]) if abs(n0[1]) < 0.95 else np.cross(n0, [1.0, 0, 0]))
                ty = np.cross(n0, tx)
                for k_ in range(4):
                    a = math.tau * k_ / 4 + hr.uniform(0, 1.2)
                    off = (math.cos(a) * tx + math.sin(a) * ty) * (0.0 if k_ == 0 else hr.uniform(0.12, 0.26))
                    base = SHELL_C + (d0 * SHELL_R + off) * 0.96
                    if base[1] < rim_y(base) + 0.06:
                        continue
                    dd = norm(n0 + hr.normal(0, 0.3, 3))
                    big = k_ == 0
                    crystal(m, m_crys, base, dd, hr.uniform(0.07, 0.09) if big else hr.uniform(0.045, 0.06),
                            hr.uniform(0.3, 0.38) if big else hr.uniform(0.14, 0.22), hr.uniform(0, 60))
        rigid('Heart%dMesh' % si, build_heart, lambda q, si=si: 'Plate%d' % si)

    # the plates: each lifted a little and shrunk toward its own middle, with walls down to the heart, so the glow
    # shows in the cracks. Each stone is its own mesh, Plate<i>S<k> on its wedge's bone (Drayton, Dec 21 2026: "the
    # shell should slowly crumble away as each section is hit"): PlateShell knocks them off one by one as the wedge
    # wears down, S0 first. The stones of a wedge are numbered from its edges in (by distance from the wedge's
    # middle), so it crumbles from the edges toward the last stone over its heart.
    def pm(m, mat, q, nrm, c):
        """One plate's face, textured as one piece: projected along the plate's own normal, so the stone runs on
        across its triangles (per-face projection broke it into patches), offset per plate."""
        tx = norm(np.cross(nrm, [0, 1.0, 0]) if abs(nrm[1]) < 0.95 else np.cross(nrm, [1.0, 0, 0]))
        ty = np.cross(nrm, tx)
        k = glb_kit.PX_PER_M
        off = (c @ [3.1, 1.7, 2.3]) % 1.0
        uv = [((v_ @ tx) * k / mat.tw + off, -(v_ @ ty) * k / mat.th + off * 0.7) for v_ in q]
        m.tri(mat, *q, *uv)

    def build_stone(m, c, tl, kl=0.0):
        nrm = norm((c - SHELL_C) / SHELL_R ** 2)
        lit = 2 if nrm[1] > 0.55 else 1 if nrm[1] > 0.0 else 0             # the tops catch the light, as drawn
        tl = subdivide(tl)
        span = max(np.linalg.norm(v_ - c) for t_ in tl for v_ in t_) + 1e-6
        place = lambda v_: plate_point(v_, c, nrm, span, kl)
        for tri_ in tl:
            q = [place(v_) for v_ in tri_]
            if np.cross(q[1] - q[0], q[2] - q[0]) @ nrm < 0:                # (a corner eased past its neighbour)
                q = [q[0], q[2], q[1]]
            pm(m, m_rock[lit], q, nrm, c)
        edges = {}                                                          # the plate's rim: edges used once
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
            m.ptri(m_rock[0], t0, b1, t1)               # (walls: per face; they are short and dark)
            m.ptri(m_rock[0], t0, b0, b1)

    # the stones on the legs, cut like the shell's: a flat worn top, bevelled, standing a little off the hide
    def build_scutes(m):
        sr = np.random.default_rng(47)
        for k in LEGS:
            for bone, c, d, rim in geodeback_body.scutes(body_s, k):
                top = [c + (q - c) * 0.74 + d * (0.062 + sr.uniform(0, 0.02)) for q in rim]
                mid = c + d * (0.085 + sr.uniform(0, 0.02))
                foot_ = [q - d * 0.05 for q in rim]
                edge = [q + d * 0.038 for q in rim]
                before = {mt: len(g[0]) for mt, g in m.groups.items()}
                n_ = len(rim)
                for i in range(n_):
                    j = (i + 1) % n_
                    up_ = norm(np.cross(top[j] - top[i], mid - top[i]))
                    for tri_, mt in (((top[i], top[j], mid), 2 if up_[1] > 0.35 else 1), ((edge[i], edge[j], top[j]), 1),
                                     ((edge[i], top[j], top[i]), 1), ((foot_[i], foot_[j], edge[j]), 0), ((foot_[i], edge[j], edge[i]), 0)):
                        nn = norm(np.cross(tri_[1] - tri_[0], tri_[2] - tri_[0]))
                        if nn @ ((tri_[0] + tri_[1] + tri_[2]) / 3 - (c - d * 0.1)) < 0:
                            tri_, nn = (tri_[0], tri_[2], tri_[1]), -nn
                        pm(m, m_limb[mt], tri_, d if mt else nn, c)
                for mt, g in m.groups.items():
                    for q in g[0][before.get(mt, 0):]:
                        scute_of[tuple(np.round(q, 5))] = bone
    scute_of = {}
    rigid('LegStones', build_scutes, lambda q: scute_of.get(tuple(np.round(q, 5))) or
          scute_of[min(scute_of, key=lambda o: np.linalg.norm(q - o))])

    stone_counts = []
    for si, sec in enumerate(sections):
        mid = np.mean([c_ for c_, _, _ in sec], 0)
        ordered = sorted(sec, key=lambda e: -np.linalg.norm(e[0] - mid))
        stone_counts.append(len(ordered))
        for k_, (c, tl, kl) in enumerate(ordered):
            rigid('Plate%dS%d' % (si, k_), lambda m, c=c, tl=tl, kl=kl: build_stone(m, c, tl, kl),
                  lambda q, si=si: 'Plate%d' % si)      # (flat: rough, faceted stone)
    print('stones per plate', stone_counts)

    def rubble(m, base, up, face, size, seed):
        """A slab of the shell broken loose: an angular plate standing on `base` along `up`, its flat side to `face`."""
        r_ = np.random.default_rng(seed)
        up, w_ = norm(up), None
        w_ = norm(np.cross(up, face))
        f_ = np.cross(w_, up)
        wd, ht, th = size
        out2 = [(-0.5 * wd, -0.14), (0.5 * wd, -0.14), (0.52 * wd, ht * r_.uniform(0.2, 0.5)),
                (0.22 * wd, ht * r_.uniform(0.6, 0.85)), (r_.uniform(-0.25, 0.05) * wd, ht), (-0.5 * wd, ht * r_.uniform(0.3, 0.7))]
        if seed % 2:
            out2 = [(-x_, y_) for x_, y_ in out2][::-1]
            out2 = out2[-2:] + out2[:-2]
        a_ = [base + w_ * x_ + up * y_ - f_ * th / 2 for x_, y_ in out2]
        b_ = [base + w_ * x_ * 0.86 + up * (y_ * 0.93) + f_ * th / 2 for x_, y_ in out2]
        ca, cb = np.mean(a_, 0), np.mean(b_, 0)
        for i_ in range(6):
            j_ = (i_ + 1) % 6
            pm(m, m_rock[1], [a_[j_], a_[i_], ca], -f_, ca)
            pm(m, m_rock[2], [b_[i_], b_[j_], cb], f_, cb)
            side = norm(np.cross(a_[j_] - a_[i_], b_[i_] - a_[i_]))
            pm(m, m_rock[2 if side[1] > 0.3 else 0], [a_[i_], a_[j_], b_[j_]], side, ca)
            pm(m, m_rock[2 if side[1] > 0.3 else 0], [a_[i_], b_[j_], b_[i_]], side, ca)

    def build_geode(m):
        # the crown: a hole burst open from inside. A bed of crystal points crowds it up to its edge, all thrown
        # outward, slabs of the broken shell stand up round it, shoved aside, and a few points have come up through the
        # seams further down
        gr = np.random.default_rng(91)
        placed = []
        for i in range(400):
            a = gr.uniform(0, math.tau)
            rr = crown_r(a) * math.sqrt(gr.uniform(0.02, 1.0))
            x_, z_ = math.sin(a) * rr, math.cos(a) * rr
            if any(math.hypot(x_ - q[0], z_ - q[1]) < 0.095 for q in placed):
                continue
            placed.append((x_, z_))
            p_, n_ = on_dome(gpos[0] + x_, gpos[2] + z_)
            t_ = rr / crown_r(a)
            d = norm(n_ + np.array([math.sin(a), 0, math.cos(a)]) * 0.9 * t_ + gr.normal(0, 0.16, 3))
            crystal(m, m_crys, p_ - n_ * 0.1, d, gr.uniform(0.045, 0.075), gr.uniform(0.16, 0.34), gr.uniform(0, 60))
        n_slabs = 11
        for i in range(n_slabs):
            a = math.tau * (i + gr.uniform(-0.3, 0.3)) / n_slabs
            if i in (3, 8):
                continue                                                     # gaps, where the seams run in
            rr = crown_r(a) + 0.05
            p_, n_ = on_dome(gpos[0] + math.sin(a) * rr, gpos[2] + math.cos(a) * rr)
            o_ = np.array([math.sin(a), 0, math.cos(a)])
            rubble(m, p_, n_ + o_ * gr.uniform(0.35, 1.1) + gr.normal(0, 0.12, 3), o_ + gr.normal(0, 0.2, 3),
                   (gr.uniform(0.28, 0.46), gr.uniform(0.24, 0.42), gr.uniform(0.08, 0.13)), 300 + i)
        for x_, z_, ln in ((-0.62, -0.62, 0.3), (-0.74, -0.7, 0.2), (0.7, 0.32, 0.26), (0.8, 0.25, 0.16), (0.3, -0.98, 0.26),
                           (-0.75, 0.42, 0.18)):
            p_, n_ = on_dome(gpos[0] + x_, gpos[2] + z_)
            for j in range(3):
                crystal(m, m_crys, p_ + gr.normal(0, 0.035, 3), norm(n_ + gr.normal(0, 0.35, 3)), 0.05 - 0.012 * j,
                        ln * (1.35 - 0.35 * j), 20 * j)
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
        c = HEAD_C0
        hs = HEAD_SCALE
        for s_, e in zip((1, -1), EYES):                  # narrow glowing eyes sunk under the brow, slanted in a scowl
            look = np.eye(4)
            look[:3, :3] = _HR @ Ry(s_ * 45.0)[:3, :3] @ Rz(-s_ * 20.0)[:3, :3]   # out to its side, low at the front
            m.ellipsoid(m_eye, EYE_R * 2.1, EYE_R * 0.62, EYE_R * 0.95, 10, 5, at(look, e))
        for j_, (off, d, r_, ln) in enumerate(HEAD_CRYSTALS):  # amethyst bursting out of the skull
            crystal(m, m_crys, head_xf(c + np.array(off) - norm(np.array(d)) * 0.03), head_xf(norm(np.array(d)), True),
                    r_ * hs, ln * hs, j_ * 25)
        # spines: along the brow ridges, pointing back, and down the cheeks over the gape
        for sg in (1, -1):
            for k_ in range(3):
                u = 0.15 + 0.3 * k_
                base = c + np.array([sg * (0.28 - 0.18 * u), 0.08 - 0.02 * u + 0.045, 0.06 + 0.36 * u])
                spike(m, m_beak, head_xf(base), head_xf(norm(np.array([sg * 0.45, 1.0, -0.9])), True),
                      0.018 * hs, (0.07 - 0.02 * k_) * hs, 5)
            for k_ in range(4):
                u = k_ / 3
                base = c + np.array([sg * (0.33 - 0.06 * u), -0.1 + 0.02 * u, -0.16 + 0.26 * u])
                spike(m, m_beak, head_xf(base), head_xf(norm(np.array([sg * 1.0, -0.35, -0.6])), True),
                      0.016 * hs, 0.05 * hs, 5)

    rigid('HeadBits', build_head_bits, lambda q: 'Head')

    def build_jaw_bits(m):
        c = HEAD_C0
        for sg in (1, -1):                                # a beard of short spines under the jaw
            for k_ in range(3):
                u = 0.2 + 0.25 * k_
                q = c + np.array([sg * (0.2 - 0.15 * u), -0.17 - 0.075 * u, -0.03 + 0.53 * u])
                r = 0.085 - 0.04 * u
                spike(m, m_beak, head_xf(q + [sg * r * 0.35, -r * 1.05, 0]),
                      head_xf(norm(np.array([sg * 0.4, -1.0, -0.5])), True), 0.016 * HEAD_SCALE, 0.055 * HEAD_SCALE, 5)

    rigid('JawBits', build_jaw_bits, lambda q: 'Jaw')

    for name, m in meshes:
        root.add(Node(name, m, skin=order))

    # ================================================================= posing
    rest = {nd.name: nd.t.copy() for nd in order}
    rot = lambda r: (Rz(r[2]) @ Ry(r[1]) @ Rx(r[0]))[:3, :3]
    Q = lambda r: mat_to_quat(rot(r))
    ZERO = (0.0, 0.0, 0.0)

    TUCK = 0.56                     # how far the body drops when it hides: its belly rests on the floor
    UNDER = [head_xf(HEAD_C0 + np.array(q_)) - HEAD_AT for q_ in ((0, -0.27, 0.53), (0, -0.33, 0.3), (0.21, -0.3, 0.05), (-0.21, -0.3, 0.05),
                                                                  (0.3, -0.12, 0.0), (-0.3, -0.12, 0.0))]   # the head's underside
    BONES = {}
    for k, (hip, knee, foot) in LEGS.items():                              # each leg at rest, in the body's frame
        ank = foot + [0, geodeback_body.ANKLE, 0]
        u1, u2, line = norm(knee - hip), norm(ank - knee), norm(ank - hip)
        pole = knee - hip - line * ((knee - hip) @ line)                   # which way its knee stands out
        BONES[k] = (np.linalg.norm(knee - hip), np.linalg.norm(ank - knee), u1, u2, norm(pole))

    def frame(d, side):
        x_ = norm(side - d * (side @ d))
        return np.stack([x_, d, np.cross(x_, d)], 1)

    def reach(k, h, a, scale):
        """A leg from the hip at h to the ankle at a (the body's frame): how its upper and lower bones turn, and where
        its knee is. The knee keeps standing out the way it does at rest; past its full length the leg stretches."""
        l1, l2, u1, u2, pole = BONES[k]
        l1, l2 = l1 * scale, l2 * scale
        v = a - h
        d = max(np.linalg.norm(v), 1e-4)
        ax = v / d
        full = (l1 + l2) * 0.985
        if d > full:
            l1, l2 = l1 * d / full, l2 * d / full
        d_ = max(d, abs(l1 - l2) * 1.05)
        c_ = np.clip((l1 * l1 + d_ * d_ - l2 * l2) / (2 * l1 * d_), -1, 1)
        kn = h + ax * l1 * c_ + norm(pole - ax * (pole @ ax)) * l1 * math.sqrt(1 - c_ * c_)
        n0, n1 = np.cross(u1, u2), np.cross(norm(kn - h), norm(a - kn))
        if n1 @ n0 < 0 or np.linalg.norm(n1) < 1e-3:
            n1 = np.cross(pole, ax)
            n1 = n1 if n1 @ n0 > 0 else -n1
        return (frame(norm(kn - h), n1) @ frame(u1, n0).T, frame(norm(a - kn), n1) @ frame(u2, n0).T, kn)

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
        origin = BODY_J + np.array(t, float) + np.array([0, -TUCK * tk * (1 - cy), 0])   # tucked, the shell sits on the floor
        out['Body'] = {'T': origin, 'Q': mat_to_quat(Rb)}
        out['Shell'] = {'T': rest['Shell'] + np.array(shell_t, float), 'Q': Q(shell_r),
                        's': (1 + 0.5 * squash, 1 - squash, 1 + 0.5 * squash)}
        # tucked in, the head, legs and tail draw back into the shell's openings (Drayton, Dec 21 2026: they used
        # to shrink to a fifth, so in the shell roll the legs were thin sticks poking through the floor); the legs
        # fold up under their hips and fill their openings, only a little smaller
        ins = 1 - 0.45 * tk
        ins_leg = 1 - 0.2 * tk
        out['Neck'] = {'T': rest['Neck'] + np.array(neck, float) + np.array([0, 0.04, -0.5]) * tk,
                       'Q': Q(neck_r), 's': (ins,) * 3}
        # the long neck takes part of the head's turn in its middle (an S, not a stiff pole), plus its own `sway`
        out['Neck2'] = {'Q': Q((0.35 * head_r[0] + sway[0], 0.4 * head_r[1] + sway[1], sway[2]))}
        out['Head'] = {'Q': Q((0.65 * head_r[0] - 0.6 * sway[0], 0.6 * head_r[1] - 0.6 * sway[1], head_r[2]))}
        if cy == 0 and tk == 0:                                            # the head comes to rest on the floor, never in it
            for tip_ in (0.55, 0.0):
                Rn = Rb @ rot(neck_r)
                R2 = Rn @ rot((0.35 * head_r[0] + sway[0], 0.4 * head_r[1] + sway[1], sway[2]))
                turn = (0.65 * head_r[0] - 0.6 * sway[0], 0.6 * head_r[1] - 0.6 * sway[1], head_r[2])
                R3 = R2 @ rot(turn)
                at_ = origin + Rb @ out['Neck']['T'] + Rn @ rest['Neck2'] + R2 @ rest['Head']
                low = min((at_ + R3 @ q_)[1] for q_ in UNDER) - 0.07 * min(max(mouth, 0), 1) - 0.03
                if low < 0 and tip_:                                       # first the snout tips up, and then the neck lifts
                    head_r = (head_r[0] + math.degrees(low / 0.9) * tip_, head_r[1], head_r[2])
                elif low < 0:
                    out['Neck']['T'] = out['Neck']['T'] + Rb.T @ np.array([0, -low, 0])
            out['Neck2'] = {'Q': mat_to_quat(rot((0.35 * head_r[0] + sway[0], 0.4 * head_r[1] + sway[1], sway[2])))}
            out['Head'] = {'Q': mat_to_quat(rot((0.65 * head_r[0] - 0.6 * sway[0], 0.6 * head_r[1] - 0.6 * sway[1], head_r[2])))}
        out['Jaw'] = {'Q': Q((24 * min(max(mouth, 0), 1), 0, 0))}
        out['Tail'] = {'T': rest['Tail'] + np.array([0, 0.1, 0.3]) * tk, 'Q': Q(tail_r), 's': (ins,) * 3}
        for k in LEGS:
            hip = rest['Hip' + k]
            sx, sz = np.sign(hip[0]), np.sign(hip[2])
            hip_l = hip + np.array([-sx * 0.12, 0.1, -sz * 0.05]) * tk
            f = np.array(feet.get(k, ZERO), float)                         # x, y, z and, if given, how far the toes droop
            droop = f[3] if len(f) > 3 else 0.0
            f = f[:3]
            planted = rest['Foot' + k] + f
            Rf = rot((droop * (1 - tk), 0, 0))
            if cy == 0:                                                    # it rolls over its claws (or its heel), not into the floor
                roll_ = math.radians(droop)
                planted[1] += max(0.0, 0.46 * math.sin(roll_), 0.2 * math.sin(-roll_)) * (1 - ramp(planted[1], 0.25, 0.5))
            if cy > 0:                                                     # carried with the body, waved in its frame
                held = origin + Rb @ (rest['Foot' + k] - BODY_J + f)
                planted = planted * (1 - cy) + held * cy
            if tk > 0 or cy > 0.5:
                Rf = Rb @ Rf
            if tk > 0:                                                     # the foot folds up under its hip
                hip_w = origin + Rb @ (hip_l + np.array([-sx * 0.02, -0.24, sz * 0.16]))
                planted = planted * (1 - tk) + hip_w * tk
            sl = 1 - 0.2 * tk
            ankle = (Rb.T @ (planted + Rf @ np.array([0, geodeback_body.ANKLE * sl, 0]) - origin))   # in the body's frame
            r1, r2, knee_l = reach(k, hip_l, ankle, sl)
            out['Hip' + k] = {'T': hip_l, 'Q': mat_to_quat(r1), 's': (sl,) * 3}
            out['Shin' + k] = {'T': knee_l, 'Q': mat_to_quat(r2), 's': (sl,) * 3}
            sp = 1 - 0.9 * ease(tk * 1.6)
            out['Spur' + k] = {'s': (sp,) * 3}
            out['Foot' + k] = {'T': planted, 'Q': mat_to_quat(Rf), 's': (sl,) * 3}
        if glow is None:
            glow = 1.0
        for i in range(CRYSTALS):
            g = glow[i] if isinstance(glow, (list, tuple)) else glow
            out['Crystal%d' % i] = {'s': (g, g, g)}
        return out

    # ---- clips
    def idle(t):                    # 6.4 s loop: it breathes, leans its weight over one side and then the other, looks
        #                             slowly about, tastes the air, and once drags a forefoot back to a better place
        T = 6.4
        a = math.tau * t / T
        br = math.sin(4 * a)                                              # four breaths
        lean = math.sin(a - 0.4)
        look = math.tanh(1.7 * math.sin(a - 1.0)) + 0.18 * math.sin(3 * a)
        sniff = bump(t, 1.2, 1.75) + bump(t, 1.65, 2.2) + 0.8 * bump(t, 4.9, 5.7)
        lift = bump(t, 3.0, 3.9)
        slip = ease(ramp(t, 3.1, 3.75)) - ease(ramp(t, 4.3, 6.2))         # set down ahead, then eased back under it
        return dict(t=(0.055 * lean, 0.014 * br - 0.02 * abs(lean) - 0.02 * lift, 0.02 * math.sin(2 * a + 0.5)),
                    r=(0.8 * math.sin(2 * a) - 1.0 * lift, 1.4 * math.sin(a - 1.3), -1.7 * lean + 1.2 * lift),
                    shell_t=(0, 0.014 * math.sin(4 * a - 0.5), 0), squash=-0.012 * math.sin(4 * a - 0.5),
                    neck=(0.03 * look, 0.02 * math.sin(4 * a - 1.0) + 0.05 * sniff, 0.04 + 0.03 * math.sin(2 * a - 0.8) + 0.05 * sniff),
                    head_r=(-3 * br * 0.5 + 4 * math.sin(2 * a - 1.4) - 9 * sniff, 19 * look, 4 * math.sin(a - 1.9)),
                    mouth=0.22 * sniff + 0.05 * max(math.sin(4 * a - 1.2), 0), sway=(2 * math.sin(2 * a), 5 * math.sin(a - 0.6), 0),
                    feet={'FR': (0.03 * slip, 0.1 * lift, 0.13 * slip, 26 * lift)},
                    tail_r=(3 * math.sin(2 * a), 14 * math.sin(2 * a - 1.0), 0),
                    glow=[1 + 0.035 * math.sin(4 * a - 0.7 * i) for i in range(CRYSTALS)])

    def step(u, stride, lift):
        """A foot over one cycle: planted for the first 3/4 and drifting back, then rolled up off its claws, swung forward
        high and early, and set down flat and hard. Returns (y, z, droop)."""
        u %= 1.0
        if u < 0.75:
            return 0.0, stride * (0.5 - u / 0.75), 26 * ramp(u, 0.68, 0.75) ** 2
        v = (u - 0.75) / 0.25
        fwd = v * v * (3 - 2 * v)
        return lift * math.sin(math.pi * v ** 0.8), stride * (-0.5 + fwd), 26 * (1 - ramp(v, 0.0, 0.55)) + 16 * bump(v, 0.0, 0.7) - 12 * bump(v, 0.55, 1.0)

    def walk(t):                    # 1.2 s loop: a heavy four-beat walk, a hind foot and then the forefoot of the same
        #                             side. The weight swings over the standing side, the shoulders turn to reach, the
        #                             empty corner sags until its foot lands, and the head swims against it all
        u = t / 1.2
        ph = math.tau * u
        feet = {}
        for k, off in (('BL', 0.75), ('FL', 0.5), ('BR', 0.25), ('FR', 0.0)):
            y_, z_, dr = step(u + off, 0.9, 0.24 if k[0] == 'F' else 0.17)
            out_ = math.sin(math.pi * min(max(((u + off) % 1.0 - 0.75) / 0.25, 0), 1))
            feet[k] = (0.07 * out_ * np.sign(LEGS[k][2][0]), y_, z_, dr)
        thud = lambda x: x / 0.04 * math.exp(1 - x / 0.04)                 # each foot's weight coming down: quick on, slow off
        land = sum(thud((u - q) % 1.0) * (1 if i % 2 else 0.7) for i, q in enumerate((0.25, 0.5, 0.75, 1.0)))
        return dict(t=(0.075 * math.sin(ph - 0.2), -0.03 - 0.028 * land + 0.012 * math.sin(2 * ph), 0.03 * math.sin(2 * ph - 0.6)),
                    r=(1.6 * math.sin(2 * ph + 2.2) + 0.8 * land, 4.5 * math.sin(ph - 0.95), 3.2 * math.sin(ph - 0.45)),
                    shell_r=(0.8 * math.sin(2 * ph + 1.4), 0, 1.4 * math.sin(ph - 1.1)), shell_t=(0, -0.012 * land, 0),
                    neck=(0.03 * math.sin(ph - 1.4), 0.02 * math.sin(2 * ph - 0.4), 0.06 + 0.05 * math.sin(2 * ph - 1.5)),
                    head_r=(3.5 * math.sin(2 * ph - 2.0), -9 * math.sin(ph - 1.5), -4 * math.sin(ph - 0.9)),
                    sway=(0, 5 * math.sin(ph - 0.2), 0), mouth=0.1 + 0.07 * math.sin(2 * ph - 2.4), feet=feet,
                    tail_r=(4 * math.sin(2 * ph - 1), -16 * math.sin(ph - 1.8), 0))

    def stomp(t):                   # strike at 1.0 s (Drayton, Dec 21 2026: "very stiff ... especially the stomp"):
        #                             it dips its front and gathers itself, rears up on its hind legs pawing the
        #                             air with the head thrown back, hangs, and crashes down; the head whips down
        #                             after the body and the shell bounces on it (the follow-through layer), the
        #                             front feet land spread, then it shakes itself off
        load = bump(t, 0.0, 0.36)                                # the dip before the rear
        rear = ease(ramp(t, 0.24, 0.8))
        hang = ramp(t, 0.8, 0.9)
        k = min(max((t - 0.9) / 0.1, 0.0), 1.0)
        drop = k * k                                             # it falls, faster and faster
        up = rear * (1 - drop)
        hit = bump(t, 1.0, 1.28)
        after = ramp(t, 1.0, 1.9)
        shake = math.sin(math.tau * (t - 1.2) / 0.32) * bump(t, 1.18, 1.85) if t > 1.2 else 0.0
        paw = math.sin(math.tau * (t - 0.4) / 0.36) * rear * (1 - hang)
        lift = 0.6 * up
        return dict(t=(0, -0.07 * load + 0.34 * up + 0.025 * hang * (1 - drop) - 0.08 * hit, -0.06 * load - 0.14 * up + 0.08 * hit),
                    r=(7 * load - 24 * up - 2 * hang * (1 - drop) + 5 * hit, 0, 2.5 * paw + 2 * shake),
                    squash=0.06 * load - 0.04 * up + 0.1 * hit,
                    neck=(0, 0.12 * up - 0.05 * hit - 0.04 * load, -0.06 * load + 0.12 * up + 0.04 * hit),
                    head_r=(14 * load - 26 * up + 14 * hit, 6 * shake, 9 * shake),
                    mouth=0.25 * load + 0.85 * up * (1 - drop * 0.6) + 0.3 * hit + 0.45 * bump(t, 1.2, 1.7),
                    feet={'FR': (0.05 * up + 0.1 * hit, lift + 0.12 * max(paw, 0), 0.18 * up + 0.04 * hit, 38 * up + 14 * paw),
                          'FL': (-0.05 * up - 0.1 * hit, lift + 0.12 * max(-paw, 0), 0.18 * up + 0.04 * hit, 30 * up - 14 * paw),
                          'BR': (0, 0, 0.06 * up), 'BL': (0, 0, 0.06 * up)},
                    tail_r=(22 * up + 10 * hit, 8 * shake, 0),
                    glow=1 + 0.12 * load + 0.22 * up + 0.4 * hit - 0.1 * after)

    def withdraw(t):                # 1.0 s, tucked by 1.0: a flinch, then head, legs and tail haul in and the shell
        #                             drops onto the floor with a thud (the follow-through layer bounces it)
        flinch = bump(t, 0.0, 0.22)
        k = ease(ramp(t, 0.12, 0.85))
        return dict(t=(0, 0.04 * flinch, -0.03 * flinch), r=(-4 * flinch, 0, 0), squash=-0.03 * flinch,
                    neck=(0, 0.03 * flinch, -0.12 * flinch), head_r=(-10 * flinch, 0, 0), mouth=0.5 * flinch,
                    tuck=k, glow=1 + 0.1 * k + 0.08 * bump(t, 0.85, 1.0))

    def emerge(t):                  # 0.6 s: dazed, it shoves its head and legs back out, overshooting, and shakes
        k = 1 - ease(ramp(t, 0.0, 0.42))
        push = bump(t, 0.25, 0.6)
        wob = wave(t, 0.3) * (1 - k)
        return dict(tuck=k, t=(0, 0.05 * push, 0), r=(-3 * push, 0, 3 * wob), squash=-0.04 * push,
                    head_r=(6 - 12 * push, 14 * wob, 4 * wob), neck=(0, 0.04 * push, 0.08 * push), mouth=0.6 * push)

    def spin(t):                    # 0.5 s loop: tucked in and whirling, wobbling a little on its rim
        a = 360 * t / 0.5
        return dict(tuck=1.0, spin=-a, r=(2.5 * math.sin(math.radians(a * 2)), 0, 2.5 * math.cos(math.radians(a * 2))),
                    glow=1.12)

    def roar(t):                    # strike at 1.0 s: drops its head and braces, then throws its head up and
        #                             bellows, the shell heaving; at 1.0 it slams its head and forefeet down as
        #                             the crystals push out and the spikes come up from the ground
        dip = bump(t, 0.0, 0.45)
        brace = ramp(t, 0.0, 0.35)
        up = ease(ramp(t, 0.3, 0.82))
        out_ = ramp(t, 0.92, 1.0) * (1 - ramp(t, 1.45, 1.9))
        shake = wave(t, 0.07) * up * (1 - ramp(t, 0.9, 1.0))
        heave = math.sin(math.tau * t / 0.5) * up * (1 - out_)
        return dict(t=(0, -0.08 * brace + 0.06 * up - 0.06 * out_, -0.05 * brace),
                    r=(6 * dip - 7 * up + 8 * out_, 0, 1.2 * shake), squash=0.05 * brace - 0.05 * up + 0.08 * out_,
                    shell_t=(0, 0.02 * heave + 0.04 * out_, 0), shell_r=(2 * heave, 0, 0),
                    neck=(0, -0.06 * dip + 0.2 * up - 0.08 * out_, -0.04 * dip + 0.12 * up - 0.02 * out_),
                    head_r=(22 * dip - 36 * up + 30 * out_, 0, 3 * shake), mouth=max(up, out_ * 0.8),
                    feet={'FR': (0.18 * brace, 0.12 * bump(t, 0.75, 1.0), 0.1 * brace, 20 * bump(t, 0.75, 0.97)),
                          'FL': (-0.18 * brace, 0.12 * bump(t, 0.75, 1.0), 0.1 * brace, 20 * bump(t, 0.75, 0.97))},
                    tail_r=(-10 * up, 0, 0),
                    glow=1 + 0.12 * up + 0.4 * out_ + 0.03 * shake)

    def stunned(t):                 # 1.8 s loop: reeling. Its weight rolls round over legs spread to hold it up, hips
        #                             first, then the shell, and the head hangs and swings after them; as it tips
        #                             furthest to its left that arm gives, slides out and is dragged back under it
        T = 1.8
        a = math.tau * t / T
        give = bump(t, 0.95, 1.6)
        slide = ramp(t, 1.0, 1.25) - ramp(t, 1.3, 1.75)
        return dict(t=(0.12 * math.sin(a), -0.17 + 0.03 * math.cos(2 * a) - 0.05 * give, 0.05 * math.cos(a)),
                    r=(6 + 2.5 * math.cos(a - 0.5) + 2 * give, 3 * math.cos(a - 0.4), -5.5 * math.sin(a - 0.45) + 3 * give),
                    shell_r=(1.5 * math.cos(a - 1.1), 0, -2.0 * math.sin(a - 1.1)),
                    neck=(0.05 * math.sin(a - 1.0), -0.09, 0.0 + 0.04 * math.cos(a - 1.2)), neck_r=(4, 0, 0),
                    head_r=(10 + 6 * math.cos(2 * a - 1.6), 21 * math.sin(a - 1.35), 13 * math.sin(a - 1.7)),
                    sway=(0, 7 * math.sin(a - 0.9), 0), mouth=0.4 + 0.2 * math.sin(a - 2.2),
                    feet={'FR': (0.16, 0, 0.06), 'FL': (-0.14 - 0.14 * slide, 0.035 * bump(t, 1.35, 1.7), 0.02 + 0.08 * slide, 8 * bump(t, 1.35, 1.7)),
                          'BR': (0.1, 0, -0.06), 'BL': (-0.1, 0, -0.03)},
                    tail_r=(-6, 16 * math.sin(a - 2.0), 0),
                    glow=[0.92 + 0.03 * wave(t, 0.09, i) for i in range(CRYSTALS)])

    def die(t):                     # 3.0 s: a last bellow; its left arm goes, then the right, and the front of the shell
        #                             crashes down (0.75); the hind legs hold a moment longer, shake and slide out, and
        #                             the shell rocks to rest. The head slaps the floor, lifts once more as the crown
        #                             goes out point by point, and falls (the game then crumbles it, stone by stone)
        gasp = bump(t, 0.0, 0.55)
        k = min(max((t - 0.4) / 0.35, 0.0), 1.0)
        front = k * k                                                     # the front falls, faster and faster
        left = ramp(t, 0.36, 0.62)
        h = min(max((t - 1.0) / 0.3, 0.0), 1.0)
        hind = h * h
        shudder = math.sin(math.tau * t / 0.11) * bump(t, 0.72, 1.05)
        hit = bump(t, 0.74, 0.94) + 0.7 * bump(t, 1.29, 1.48)
        rock = math.exp(-max(t - 1.3, 0) * 2.4) * math.sin(math.tau * (t - 1.3) / 0.62) if t > 1.3 else 0.0
        n = min(max((t - 0.72) / 0.26, 0.0), 1.0)
        down = n * n                                                      # the head, a beat after the shell
        slap = bump(t, 0.98, 1.22)
        last = ramp(t, 1.55, 2.05) * (1 - ramp(t, 2.25, 2.47) ** 2)       # it lifts its head once more
        tremble = math.sin(math.tau * t / 0.13) * last
        glow = []
        for i in range(CRYSTALS):
            s0 = 1.35 + 0.15 * ((i * 5) % CRYSTALS)
            glow.append(1.0 + 0.1 * gasp + 0.1 * bump(t, s0 - 0.14, s0 + 0.05) - 0.85 * ramp(t, s0, s0 + 0.3))
        slide = ramp(t, 0.5, 0.95)
        late = ramp(t, 1.0, 1.5)
        return dict(t=(-0.05 * left - 0.02 * rock, 0.05 * gasp - 0.32 * front - 0.16 * hind - 0.02 * hit, 0.1 * front - 0.04 * hind),
                    r=(-9 * gasp + 13 * front - 11.5 * hind + 1.2 * shudder, 4 * left, 6 * left * (1 - 0.35 * hind) + 5 * rock + 1.5 * shudder),
                    squash=0.07 * hit, shell_r=(0, 0, 1.5 * rock),
                    neck=(-0.03 * down, 0.1 * gasp - 0.15 * down + 0.1 * last, 0.06 * gasp + 0.14 * down),
                    neck_r=(4 * down - 6 * last, 0, 0),
                    head_r=(-28 * gasp - 6 * down + 14 * down * hind - 7 * slap - 13 * last + 1.5 * tremble, -16 * down + 9 * last, 13 * down - 9 * last),
                    mouth=0.9 * gasp + 0.2 * down + 0.35 * last,
                    feet={'FL': (-0.34 * slide, 0, 0.16 * slide), 'FR': (0.28 * ramp(t, 0.58, 1.05), 0, 0.2 * ramp(t, 0.58, 1.05)),
                          'BL': (-0.2 * late, 0, -0.16 * late), 'BR': (0.26 * late, 0, -0.1 * late)},
                    glow=glow, tail_r=(14 * front - 6 * hind + 10 * slap, 12 * rock + 10 * late, 0))

    # ---- the boss fight's shell phase and flip
    FLIP_Y = -0.2                   # the body's lift on its back, resting on the geode's rim (the dome is lower now)...
    FLIP_NECK = 25                  # on its back the neck bends this far (degrees) back toward the belly, so the head
    #                                 lifts off the floor instead of driving into it
    FLIP_TIP = -26                  # ...tipped so the belly faces you (it turns to face you as it lands)

    def shell(t):                   # 2.0 s loop: shut in its shell and still, the heart breathing in the cracks
        b = wave(t, 2.0)
        return dict(tuck=1.0, squash=0.01 * b, glow=1.04 + 0.04 * b)

    def shell_shake(t):             # 0.3 s loop: about to burst out (the shell phase running out)
        a = math.tau * t / 0.3
        return dict(tuck=1.0, t=(0.015 * math.sin(a * 2), 0.01 * abs(math.sin(a)), 0),
                    r=(1.8 * math.sin(a), 0, 2.2 * math.cos(a)), glow=1.18 + 0.06 * math.sin(a * 2))

    def legs_pedal(t, period, amp=1.0, phase0=0.0):
        out_ = {}
        for i, k_ in enumerate(('FR', 'BL', 'FL', 'BR')):
            ph = math.tau * t / period + i * 1.7 + phase0
            out_[k_] = (0.08 * amp * math.sin(ph * 0.5), 0.2 * amp * math.sin(ph), 0.28 * amp * math.cos(ph), 28 * amp * math.sin(ph - 0.9))
        return out_

    def flip(t):                    # 1.3 s: the last plate goes; it pops up out of the floor, turns over in the air
        #                             and crashes onto its back, then its legs and head come out kicking
        crouch = ramp(t, 0.0, 0.18) * (1 - ramp(t, 0.18, 0.24))
        up = ramp(t, 0.2, 0.78)
        k = ease(up)
        h = 1 - TUCK + (FLIP_Y + TUCK) * k + 1.7 * math.sin(math.pi * k) - 0.06 * crouch
        land = bump(t, 0.76, 0.98)
        cy = ramp(t, 0.18, 0.3)
        tk = 1 - ramp(t, 0.82, 1.2)
        kick = ramp(t, 0.95, 1.3)
        roll = 180 * k + 8 * land
        ty = h - 1.0 + TUCK * tk * (1 - cy) + (-0.05 * land)
        return dict(t=(0.15 * math.sin(math.pi * k), ty, 0), r=(10 * math.sin(math.pi * k) + FLIP_TIP * k, 0, roll),
                    squash=0.1 * land - 0.04 * crouch, tuck=tk, carry=cy,
                    feet=legs_pedal(t, 0.5, kick), neck=(0, 0, 0.1 * kick), neck_r=(FLIP_NECK * ramp(t, 0.3, 0.75), 0, 0),
                    head_r=(-20 * kick, 25 * kick * math.sin(t * 14), 0), mouth=0.7 * kick + 0.5 * land,
                    glow=1.2 - 0.85 * ramp(t, 0.4, 0.78), tail_r=(0, 20 * kick * math.sin(t * 12), 0))

    def flipped(t):                 # 1.0 s loop: helpless on its back, rocking, legs pedalling the air, bellowing
        a = math.tau * t / 1.0
        return dict(t=(0.04 * math.sin(a), FLIP_Y + 0.02 * abs(math.sin(a)), 0), r=(FLIP_TIP + 3 * math.sin(2 * a), 0, 180 + 7 * math.sin(a)),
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
        return dict(t=(0, h - 0.06 * land, 0), r=(FLIP_TIP * (1 - heave), 0, roll), squash=0.08 * land, tuck=tk, carry=cy,
                    feet=legs_pedal(t, 0.4, 1 - ramp(t, 0.55, 0.7)), head_r=(-15 * (1 - heave), 0, 0),
                    neck_r=(FLIP_NECK * (1 - heave), 0, 0),
                    mouth=0.6 * (1 - heave) + 0.5 * land, glow=0.35 + 0.65 * grow + 0.2 * bump(t, 1.0, 1.3))

    def die_flipped(t):             # 2.6 s: dying on its back: the kicking slows and stops, the legs fold in, the head
        #                             sags out to the floor and the heart in its belly goes dark
        slow = 1 - ramp(t, 0.0, 1.3)
        fold = ramp(t, 0.8, 2.5)
        jerk = bump(t, 1.72, 2.02) + 0.6 * bump(t, 2.1, 2.36)            # two last kicks of one leg
        legs = legs_pedal(t, 0.5, slow)
        legs['FR'] = tuple(np.array(legs['FR']) + np.array([0.05, 0.22, 0.12, -20]) * jerk)
        a = math.tau * t * (1.0 * slow + 0.3)
        return dict(t=(0, FLIP_Y - 0.06 * fold, 0), r=(FLIP_TIP, 0, 180 + 7 * math.sin(a) * slow + 4 * fold + 1.5 * jerk),
                    carry=1.0, tuck=0.5 * fold, feet=legs,
                    neck=(0, 0, 0.12 + 0.1 * fold), neck_r=(FLIP_NECK - 25 * fold, 0, 0), head_r=(-22 * slow + 30 * fold, 20 * math.sin(a) * slow, 10 * fold),
                    mouth=0.4 * slow + 0.3 * fold, glow=0.35 * (1 - ramp(t, 1.2, 2.2)) + 0.05)

    # ---- follow-through (Drayton, Dec 21 2026: the animations were "very stiff through most attacks"): every
    # clip runs through springs driven by its own body motion, so the shell keeps moving a moment after the body
    # stops (it bounces and squashes on a landing), the head and neck lag and whip, and the tail swings with a roll
    LOOPS = {'idle', 'walk', 'spin', 'stunned', 'shell', 'shell_shake', 'flipped'}

    def follow(kwfn, length, loop):
        dt = 1 / 240.0
        cycles = 3 if loop else 1
        n = int(round(length * cycles / dt)) + 1

        def sig(t):
            kw = kwfn(t % length if loop else min(t, length))
            tv = kw.get('t', ZERO)
            tk, cy = min(max(kw.get('tuck', 0.0), 0.0), 1.0), min(max(kw.get('carry', 0.0), 0.0), 1.0)
            rv = kw.get('r', ZERO)
            return np.array([tv[1] - TUCK * tk * (1 - cy), rv[0], rv[2]])
        xs = np.array([sig(i * dt) for i in range(n)])
        acc = np.gradient(np.gradient(xs, dt, axis=0), dt, axis=0)
        # springs: [shell bounce (m), head lag on the vertical (m), pitch lag (deg), roll lag (deg)]
        w = np.array([2 * math.pi * 2.6, 2 * math.pi * 1.7, 2 * math.pi * 2.0, 2 * math.pi * 1.6])
        z = np.array([0.32, 0.26, 0.3, 0.28])
        drive = np.c_[acc[:, 0], acc[:, 0], acc[:, 1], acc[:, 2]]
        pos, vel = np.zeros(4), np.zeros(4)
        hist = np.zeros((n, 4))
        for i in range(n):
            a_ = -w * w * pos - 2 * z * w * vel - drive[i]
            vel += a_ * dt
            pos += vel * dt
            hist[i] = pos
        start = (cycles - 1) * length

        def fn(t):
            kw = dict(kwfn(t))
            i = min(int(round((start + t) / dt)), n - 1)
            sb, sh, sp, sr = hist[i]
            sb = float(np.clip(sb, -0.2, 0.2))
            sh = float(np.clip(sh, -0.3, 0.3))
            st = kw.get('shell_t', ZERO)
            kw['shell_t'] = (st[0], st[1] + 0.3 * sb, st[2])
            kw['squash'] = float(np.clip(kw.get('squash', 0.0) - 0.45 * sb, -0.12, 0.16))
            nk = kw.get('neck', ZERO)
            kw['neck'] = (nk[0], nk[1] + 0.25 * sh, nk[2])
            hr = kw.get('head_r', ZERO)
            kw['head_r'] = (hr[0] - 70 * sh + 0.5 * sp, hr[1], hr[2] + 0.6 * sr)
            sr_ = kw.get('shell_r', ZERO)
            kw['shell_r'] = (sr_[0] + 0.15 * sp, sr_[1], sr_[2] + 0.2 * sr)
            tr = kw.get('tail_r', ZERO)
            kw['tail_r'] = (tr[0] + 40 * sb, tr[1] + 1.2 * sr, tr[2])
            return pose(**kw)
        return fn

    clips = [('idle', 6.4, idle), ('walk', 1.2, walk), ('stomp', 1.9, stomp), ('withdraw', 1.0, withdraw),
             ('emerge', 0.6, emerge), ('spin', 0.5, spin), ('roar', 1.9, roar), ('stunned', 1.8, stunned),
             ('die', 3.0, die), ('shell', 2.0, shell), ('shell_shake', 0.3, shell_shake), ('flip', 1.3, flip),
             ('flipped', 1.0, flipped), ('right', 1.3, right), ('die_flipped', 2.6, die_flipped)]
    anims = [Anim(nm, ln, follow(fn, ln, nm in LOOPS), fps=30) for nm, ln, fn in clips]
    tris = sum(sum(len(g[0]) for g in m.groups.values()) // 3 for _, m in meshes)
    return root, anims, tris


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, '..', '..', 'assets', 'models', 'enemies')
    os.makedirs(out, exist_ok=True)
    root, anims, tris = geodeback()
    path = os.path.join(out, 'geodeback.glb')
    J = write_glb(path, root, anims, indexed=True)
    print(f'geodeback.glb  nodes={len(J["nodes"])}  tris={tris}  {os.path.getsize(path) // 1024} KB  anims={[a.name for a in anims]}')


if __name__ == '__main__':
    main()
