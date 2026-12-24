"""The Opal Mirror, the exit to the next floor: an oval of opal glass in a ring of cut stone, on a stepped plinth.

Run: python3 mirror_rig.py [OUT.glb]   -> assets/models/props/opal_mirror.glb

Nodes: Frame (rim and plinth), Opals (the crystals and set stones, which light up with the glass) and Glass, whose
material "glass" has its UV in metres from the glass's centre: the game draws it with opal_glass.gdshader.
Metres, +Y up, front +Z (the back is finished too), origin on the floor. Stone and crystals share chest_rig's kit.
"""
import math
import os
import sys

import numpy as np
from scipy.ndimage import gaussian_filter

import chest_rig as C
from chest_rig import OPAL_FIRE, Tone, crystals, face, flat, hexa
from glb_kit import Material, Mesh, Node, to_img, write_glb

OUT = os.path.join(C.OUT, 'opal_mirror.glb')
MID = np.array((0.0, 1.62))      # the glass's centre
RX, RY = 0.66, 1.08              # and its half size
OUTLINE = 0.012


def stone(cols, seed, n=64):
    """Worn stone: soft blotches with grit in them. Tileable."""
    rng = np.random.default_rng(seed)
    dark, mid, light, hi = C.ramp(*cols)
    g = gaussian_filter(rng.normal(size=(n, n)), 2.2, mode='wrap')
    f = rng.normal(size=(n, n)) * 0.45 + g / g.std()
    return np.where((f > 1.5)[..., None], hi, np.where((f > 0.55)[..., None], light, np.where((f < -0.9)[..., None], dark, mid)))


GLASS = Material('glass', to_img(np.full((4, 4, 3), 90, np.uint8)))
FIRE = [flat('mr_fire%d' % i, c, 0.45) for i, c in enumerate(OPAL_FIRE)]
STONE = Tone('mr_stone', stone(('#3b3540', '#5b525c', '#746a70', '#948a8a'), 4), hi=1.3, lo=0.62)
DARK = Tone('mr_dark_stone', stone(('#2a252e', '#443d46', '#5b525c', '#746a70'), 8), hi=1.3, lo=0.62)


def rim(a, out=0.0):
    """The point at angle a (radians) on the glass's edge, moved straight out from it."""
    c, s = math.cos(a), math.sin(a)
    d = np.array((c / RX, s / RY))
    return MID + (RX * c, RY * s) + d / np.linalg.norm(d) * out


def pane(mesh, z=0.012, n=52):
    """The glass, front and back, tucked a little way under the rim."""
    e = [rim(2 * math.pi * i / n, 0.02) for i in range(n)]
    for i in range(n):
        tri = [MID, e[i], e[(i + 1) % n]]
        for s in (1, -1):
            t = tri[::s]
            mesh.tri(GLASS, *[np.array((*p, s * z)) for p in t], *[tuple(p - MID) for p in t])


def gem(mesh, at, z, w, h):
    """A diamond of opal set in the front and the back."""
    x, y = at
    for s in (1, -1):
        q = [np.array(p) for p in ((x, y + h, s * z), (x + w, y, s * z), (x, y - h, s * z), (x - w, y, s * z))]
        for i in range(4):
            face(mesh, FIRE[(0, 1, 4, 3)[i]], [q[i], q[(i + 1) % 4], np.array((x, y, s * (z + w * .7)))], np.array((x, y, 0)))


def stone_rim(frame, opal, n=22):
    """A ring of cut blocks, each a touch out of line, a tall keystone at the top and an opal in every other one.
    A thin dark collar holds the glass."""
    rng = np.random.default_rng(4)
    m = 52
    collar = [(0.0, 0.02), (0.0, 0.07), (0.05, 0.08), (0.05, -0.08), (0.0, -0.07), (0.0, -0.02)]
    at = lambda i, k: np.array((*rim(2 * math.pi * i / m, collar[k][0]), collar[k][1]))
    for i in range(m):
        for k in range(len(collar) - 1):
            q = [at(i, k), at(i, k + 1), at(i + 1, k + 1), at(i + 1, k)]
            mid = (*rim(2 * math.pi * (i + .5) / m, 0.03), 0.0)
            face(frame, DARK.mid, q, np.array(mid))
    for i in range(n):
        key = i == 0                                           # (blocks are counted from the top)
        a0, a1 = (math.pi / 2 + 2 * math.pi * (i + e) / n for e in (-.47, .47))
        out = 0.24 + rng.uniform(-.02, .02) + (0.09 if key else 0.0)
        z = 0.13 + rng.uniform(-.012, .012) + (0.015 if key else 0.0)
        hexa(frame, STONE, {(q, j, k): (*rim(a, o), s) for q, a in enumerate((a0, a1))
                            for j, o in enumerate((0.035, out)) for k, s in enumerate((-z, z))}, 0.022)
        if i % 2 == 0 and i != n // 2:
            gem(opal, rim((a0 + a1) / 2, 0.15 if key else 0.14), z - .004, *((.05, .08) if key else (.03, .045)))


# ------------------------------------------------------------------ the plinth
def drum(mesh, tone, y0, y1, rx, rz, b=0.03):
    """An eight-sided step with a worn top edge."""
    A = np.radians(np.arange(8) * 45 + 22.5)
    ring = lambda k, y: [np.array((rx * k * math.cos(a), y, rz * k * math.sin(a))) for a in A]
    lo, mid, top = ring(1, y0), ring(1, y1 - b), ring(1 - b / rx, y1)
    c = np.array((0, (y0 + y1) / 2, 0))
    for i in range(8):
        j = (i + 1) % 8
        face(mesh, tone.mid, [lo[i], lo[j], mid[j], mid[i]], c)
        face(mesh, tone.hi, [mid[i], mid[j], top[j], top[i]], c)
    face(mesh, tone.mid, top, c)


def build():
    root = Node('Mirror')
    frame, opal, glass = Mesh('Frame', outline=OUTLINE), Mesh('Opals', outline=OUTLINE), Mesh('Glass')
    pane(glass)
    stone_rim(frame, opal)
    drum(frame, STONE, 0, .13, .74, .42)
    drum(frame, STONE, .13, .25, .56, .31)
    drum(frame, STONE, .25, .40, .40, .24)
    for at, out, n, size, seed in (((.62, .16, .16), (.6, 1, .5), 6, .34, 3), ((-.58, .15, .1), (-.7, 1, .4), 5, .26, 5),
                                   ((-.45, .16, -.2), (-.5, 1, -.5), 5, .28, 7),
                                   ((-.76, 2.24, .08), (-1, .8, .4), 5, .24, 8), ((.86, 1.3, .08), (1, .3, .4), 5, .2, 9)):
        crystals(opal, FIRE, at, out, n, size, seed)
    root.add(Node('Frame', frame), Node('Opals', opal), Node('Glass', glass))
    return root


if __name__ == '__main__':
    path = sys.argv[1] if len(sys.argv) > 1 else OUT
    write_glb(path, build(), indexed=True)
    print(os.path.getsize(path) // 1024, 'KB')
