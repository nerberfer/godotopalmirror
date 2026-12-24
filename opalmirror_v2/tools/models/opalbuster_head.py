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


DARK = 1.0                      # its crystal's violet, as bright as the Wisp's (below 1: duller and darker)


def materials():
    bone = Material('obh_bone', tile([(52, 38, 36), (84, 64, 56), (118, 94, 80), (148, 124, 104)], 3,
                                     grain=1.0, spread=3.0), rough=0.6)
    return dict(bone=bone, quartz=amethyst_kit.quartz_mat('ob_quartz', 8.0, DARK), dark=amethyst_kit.quartz_mat('ob_quartz_dark', 0.6, DARK))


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
