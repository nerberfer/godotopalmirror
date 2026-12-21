"""The Opalbuster's face: a stone plate for a forehead (Drayton, Dec 21 2026).

Drayton found the drawing's face unreadable on the model and picked the "stone face plate" mockup, read the way the
drawing has it: the lit bulb under the crown is the forehead, the eyes sit under its lower corners and the mouth below
them. This paints that face over the head's 2x paint (`opalbuster_rig.HI`) as a height map plus materials, shaded in the
drawing's own colour ramps, and returns the colours and the extra height the rig adds to the head's front.

Coordinates are pixels of the 2x head paint (the drawing's pixels times two). Mockups: /mnt/project-files/opalbuster-3d/
v7_face_options.png (option D) and v9_face_plate.png (this one).
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

PLUM = [(12, 6, 14), (23, 10, 18), (35, 16, 28), (49, 32, 45), (73, 40, 68), (88, 49, 83), (101, 59, 96),
        (124, 74, 115), (144, 87, 136), (165, 101, 155), (193, 119, 182), (204, 128, 193), (225, 157, 218)]
BONE = [(35, 16, 28), (73, 40, 68), (101, 72, 92), (124, 92, 110), (143, 108, 124), (168, 144, 152), (196, 176, 180),
        (222, 206, 206)]
DEEP = [(1, 0, 1), (12, 5, 9), (23, 10, 18), (35, 16, 28)]
GLOW = [(126, 52, 83), (203, 95, 140), (240, 117, 171), (255, 131, 196), (255, 190, 225)]
SKIN, TOOTH, DARK, EYE = 1, 3, 4, 5                     # materials (0 keeps the drawing)
RAMPS = {SKIN: PLUM, TOOTH: BONE, DARK: DEEP, EYE: GLOW}
INK = (23, 10, 18)

FX = 273.5                    # the face's middle column
FACE_TOP = 132                # rows above stay the crown
EYE_Y = 167.0                 # under the plate's lower corners
EYE_DX = 9.5
MOUTH_Y = 179.5               # the jaw's top edge runs along it (opalbuster_rig POLYS 'Jaw')
MOUTH_H = 6.0
RISE = 7.0                    # px over which the plate swells out of the skull
HEIGHT_K = 0.5                # the height map's scale in the rig's units (drawing pixels in depth)


class Face:
    def __init__(s, hi_front, head_px):
        s.src = hi_front
        s.hh, s.ww = hi_front.shape[:2]
        s.yy, s.xx = np.mgrid[0:s.hh, 0:s.ww].astype(np.float32)
        s.mask = ndimage.gaussian_filter(np.kron(head_px.astype(np.float32), np.ones((2, 2))), 0.7) > 0.5
        s.H = np.zeros((s.hh, s.ww), np.float32)
        s.M = np.zeros((s.hh, s.ww), np.int8)

    def ell(s, cx, cy, rx, ry, rot=0.0):
        a = np.radians(rot)
        dx, dy = s.xx + 0.5 - cx, s.yy + 0.5 - cy
        u, v = dx * np.cos(a) + dy * np.sin(a), -dx * np.sin(a) + dy * np.cos(a)
        return (u / rx) ** 2 + (v / ry) ** 2

    def dome(s, cx, cy, rx, ry, h, rot=0.0, mat=None):
        d = s.ell(cx, cy, rx, ry, rot)
        s.H += h * np.sqrt(np.clip(1 - d, 0, 1))
        if mat is not None:
            s.M[d < 1] = mat
        return d < 1

    def poly(s, pts, mat=None, add=None):
        im = Image.new('L', (s.ww, s.hh), 0)
        ImageDraw.Draw(im).polygon([(float(x), float(y)) for x, y in pts], fill=255)
        inside = np.asarray(im) > 0
        if mat is not None:
            s.M[inside] = mat
        if add is not None:
            s.H[inside] += add
        return inside

    def render(s, seed=3):
        """Shade every painted material in its ramp, lit from the upper left like the drawing, with ambient occlusion,
        a little grain, and dark ink lines where the surface breaks sharply."""
        H = ndimage.gaussian_filter(s.H, 0.6)
        gy, gx = np.gradient(H)
        n = np.dstack([-gx, -gy, np.ones_like(H)])
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        L = np.array([-0.45, -0.6, 0.66])
        L /= np.linalg.norm(L)
        dif = np.clip(n @ L, 0, 1)
        ao = np.clip((ndimage.gaussian_filter(H, 4) - H) * 0.12, 0, 0.45)
        noise = ndimage.gaussian_filter(np.random.default_rng(seed).random((s.hh, s.ww)), 0.8) - 0.5
        v = np.clip(0.02 + 0.8 * dif - 1.3 * ao + 0.22 * noise, 0, 0.999)
        out = s.src.copy()
        for k, ramp in RAMPS.items():
            sel = (s.M == k) & s.mask
            r = np.array(ramp)
            out[sel] = r[(v[sel] * len(r)).astype(int)]
        edge = np.hypot(gx, gy) > 1.6
        mb = (s.M != ndimage.grey_erosion(s.M, 3)) | (s.M != ndimage.grey_dilation(s.M, 3))
        low = H < ndimage.grey_dilation(H, 3) - 1.2
        out[(edge & low | mb & low) & (s.M > 0) & (s.M != EYE) & s.mask] = INK
        return out


def stone_plate(f):
    """A rounded stone plate where the drawing's lit bulb is, domed like it, its lower edge two brow arches that
    overhang glowing eyes; a short flat nose, a toothed mouth and a square jaw below."""
    xx, yy = f.xx, f.yy
    # the face under the crown: plum skin, domed. Its top follows the crown's ragged edge, not a straight row, and
    # swells in over a few rows, so the crown sits on the skull instead of on a shelf
    rng = np.random.default_rng(7)
    jag = ndimage.gaussian_filter1d(rng.normal(0, 1, f.ww), 1.5)
    top = FACE_TOP + 2.5 * jag / (np.abs(jag).max() + 1e-6) + 2.0 * np.abs(xx[0] + .5 - FX) / 28
    below = yy - top[None, :]
    sel = f.mask & (below >= 0)
    f.M[sel] = SKIN
    f.H += 3 * np.clip(1 - ((xx + .5 - 272.0) / 24) ** 2, 0, 1) * np.clip(below / 6, 0, 1) * sel
    pts = [(FX + 17.5 * np.cos(a), 150 + 17 * np.sin(a)) for a in np.linspace(np.pi * 1.08, np.pi * 1.92, 13)]
    pts += [(FX + 18, 152), (FX + 15.5, 160), (FX + 9, 161.5), (FX + 3, 160), (FX, 163.5),
            (FX - 3, 160), (FX - 9, 161.5), (FX - 15.5, 160), (FX - 18, 152)]
    pl = f.poly(pts) & sel
    # it grows out of the skull (Drayton, Dec 21 2026: a raised slab with a cliff all round "looks weird and
    # separated"): it swells up from the skin over RISE px at its top and sides, from under the crown, and only its
    # lower edge stays a sharp brow over the eyes
    inside = ndimage.distance_transform_edt(pl)
    lower = np.clip((yy - 154) / 6, 0, 1)                               # 0 on the upper part, 1 along the brow
    rise = np.clip(inside / (RISE * (1 - lower) + 1.5 * lower), 0, 1) * np.clip(below / RISE, 0, 1)
    rise = rise * rise * (3 - 2 * rise)
    d = np.hypot((xx + .5 - FX) / 18, (yy + .5 - 150) / 16)
    lift = (3.5 + 3.0 * np.clip(1 - d * d, 0, 1)
            + np.clip(1.6 - np.abs(xx + .5 - FX) * 0.16, 0, 1.6)        # a low ridge down its middle
            + np.clip((yy - 150) / 12, 0, 1) * 1.5)                     # a thick brow edge
    f.H += np.where(pl, lift * rise, 0)
    f.poly([(FX + 2, 136), (FX + 5, 143), (FX + 3, 149), (FX + 7, 156)], add=-1.8)   # cracks
    f.poly([(FX - 10, 140), (FX - 7, 146), (FX - 9, 151)], add=-1.2)
    for sd in (-1, 1):                                                  # eyes deep in under the plate's corners
        f.dome(FX + sd * EYE_DX, EYE_Y, 5.8, 3.6, -5.5, rot=sd * 12, mat=DARK)
        f.M[f.ell(FX + sd * (EYE_DX - 0.3), EYE_Y + 0.6, 2.4, 1.7) < 1] = EYE
    f.dome(FX, 172.5, 5, 3, 2)                                          # a short flat nose
    for sd in (-1, 1):
        f.dome(FX + sd * 2.3, 173.5, 1.4, 1.0, -2.5, mat=DARK)
    # a broad square jaw (Drayton, Dec 21 2026: "the jaw needs work"; a round chin bulged out like a lip): a flat
    # front and a lower lip ledge under the teeth
    f.dome(FX, MOUTH_Y + 12, 17, 8, 2.0)
    f.dome(FX, MOUTH_Y + 7.6, 13, 1.8, 1.2)
    # the mouth: tall enough that the half on the jaw still shows over its rounded top
    f.dome(FX, MOUTH_Y + 0.5, 14.5, MOUTH_H, -3.5, mat=DARK)
    rng = np.random.default_rng(4)
    for tx in np.arange(FX - 11, FX + 12, 3.4):                         # uneven teeth, longer toward the corners
        ln = rng.uniform(2.6, 4.6) * (1.4 if abs(tx - FX) > 7 else 1)
        t = f.poly([(tx - 1.3, MOUTH_Y - 5.2), (tx + 1.3, MOUTH_Y - 5.2), (tx, MOUTH_Y - 5.2 + ln)], mat=TOOTH)
        f.H[t] += 1.5
    for tx in np.arange(FX - 9, FX + 10, 4.0):
        t = f.poly([(tx - 1.2, MOUTH_Y + 5.8), (tx + 1.2, MOUTH_Y + 5.8), (tx, MOUTH_Y + 5.8 - rng.uniform(2.0, 3.6))],
                   mat=TOOTH)
        f.H[t] += 1.5


def paint(hi_front, head_px):
    """(colours, painted, height): the face's colours over `hi_front` (the head's 2x front paint), where it painted,
    and the height it adds to the head's front, in the rig's depth units."""
    f = Face(hi_front, head_px)
    stone_plate(f)
    painted = (f.M > 0) & f.mask
    return f.render(), painted, np.where(f.mask, f.H, 0).astype(np.float32) * HEIGHT_K
