"""What the Opalbuster's body and face share: bone and crystal materials, faceted crystals, teeth and tusks.
(The face itself was sculpted here until Dec 21 2026; it is `opalbuster_face` now.)

Crystals are the Crystal Wisp's quartz (`amethyst_kit`), sharp, uneven and leaning (`prism`, `cluster`): they must not "read
more like a brain than like crystals".
"""
import math
import numpy as np
from scipy import ndimage
from glb_kit import Material
from PIL import Image

import amethyst_kit


def tile(cols, seed, size=64, grain=1.2, spread=2.2):
    """A small seamless noise texture quantised to the colours `cols`."""
    rng = np.random.default_rng(seed)
    n = sum(ndimage.gaussian_filter(rng.random((size, size)), s, mode='wrap') * w for s, w in ((grain * 0.6, 0.8), (grain * 1.6, 1.0), (3.0, 0.7)))
    n = (n - n.mean()) / (n.std() + 1e-6)
    v = np.clip(0.5 + n / (2 * spread), 0, 0.999)
    c = np.array(cols)
    return Image.fromarray(c[(v * len(c)).astype(int)].astype(np.uint8))




# his own crystal: the Wisp's, smoky and nearly black, with little light in its foot (Drayton, Dec 24 2026: he looked "a little
# cartoonish"; the plain one is twice as bright as the toad or the burrower); and his teeth, the same crystal old and stained
SMOKE = dict(s0='0a0712', s1='130d22', s2='1f1536', s3='30214f', s4='3f2c60', s5='553d79', s6='725897', s7='a083b8',
             g0='3a1230', g1='6a2048', g2='b04478', g3='e88cb8')
TOOTH = dict(s0='1c1216', s1='2c1e22', s2='443236', s3='604a4a', s4='7e6660', s5='9a8278', s6='b49c8e', s7='cdb8a6',
             g0='2a0c12', g1='3c1218', g2='521a20', g3='6a2628')
SMOKE_GLOW = dict(g0='5a1636', g1='8e2a56', g2='d05c92', g3='f0a0c4')


def materials():
    """`shard`, `shard_dark`: the crystal he hammers at you, which is the game's ThrownAmethyst and stays the bright one."""
    q = amethyst_kit.quartz_mat
    return dict(quartz=q('ob_quartz', 4.0, cols=SMOKE, glows=SMOKE_GLOW), dark=q('ob_quartz_dark', 0.6, cols=SMOKE, glows=SMOKE_GLOW),
                tooth=q('ob_tooth', 3.0, cols=TOOTH, glows=SMOKE_GLOW), shard=q('ob_shard', 8.0), shard_dark=q('ob_shard_dark', 0.6))


def rotx(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[1, 0, 0], [0, c, -s_], [0, s_, c]])


def roty(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[c, 0, s_], [0, 1, 0], [-s_, 0, c]])


def rotz(deg):
    a = math.radians(deg); c, s_ = math.cos(a), math.sin(a)
    return np.array([[c, -s_, 0], [s_, c, 0], [0, 0, 1]])


def prism(m, mats, base, axis, r, length, rng):
    """One crystal in the Wisp's quartz."""
    amethyst_kit.point(m, mats['quartz'], base, axis, r * 1.15, length * 1.18, rng.integers(1000))


def cluster(m, mats, spots, seed, small=3):
    """spots: (base, direction, radius, length) per crystal; `small` little ones gather at each base."""
    rng = np.random.default_rng(seed)
    for base, d, r, L in spots:
        d = np.asarray(d, float); d /= np.linalg.norm(d)
        prism(m, mats, base, d, r, L, rng)
        for _ in range(small):
            d2 = d + rng.normal(0, 0.35, 3); d2 /= np.linalg.norm(d2)
            prism(m, mats, np.asarray(base) + rng.normal(0, r * 0.7, 3), d2, r * rng.uniform(0.35, 0.55),
                  L * rng.uniform(0.35, 0.5), rng)


def _at(p, R=np.eye(3)):
    m = np.eye(4); m[:3, :3] = R; m[:3, 3] = p
    return m


def _basis_y(d):
    d = np.asarray(d, float); d /= np.linalg.norm(d)
    a = np.array([1.0, 0, 0]) if abs(d[0]) < 0.9 else np.array([0, 0, 1.0])
    x = np.cross(d, a); x /= np.linalg.norm(x)
    return np.stack([x, d, np.cross(x, d)], 1)


def _spike(mesh, mat, base, d, r, h, sides=5):
    mesh.lathe(mat, [(r, -0.01), (r * 0.8, h * 0.5), (r * 0.35, h * 0.9), (0.0, h)], sides,
               _at(np.asarray(base, float), _basis_y(d)), cap_bottom=True, cap_top=False)


def _horn(mesh, mat, base, d, r, h, curl=(0, 0, 0), n=6, sides=7):
    """A curved tusk: a tube of shrinking rings bending by `curl` along its length."""
    d = np.asarray(d, float); d /= np.linalg.norm(d)
    pts, p, dd = [], np.asarray(base, float), d.copy()
    for i in range(n + 1):
        pts.append(p.copy())
        dd = dd + np.asarray(curl) / n; dd /= np.linalg.norm(dd)
        p = p + dd * h / n
    mesh.tube(mat, pts, [r * (1 - i / n) ** 0.8 + 0.002 for i in range(n + 1)], sides=sides)
