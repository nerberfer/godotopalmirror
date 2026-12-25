"""What the three enemies of floors 5 and 6 share: the Crystal Wisp's crystal, on the Opalbuster and the Geodeback too.

Drayton, Dec 21 2026: the Wisp's "style contrasts the other 2 pretty heavily"; of three directions he picked giving them its
crystal, violet and not grey, because grey "makes them all look bulwark" (the elite trait's iron plates). So: every
crystal glows pink at the root and fades to violet amethyst (`quartz_mat`, `point`; colours in wisp_concepts.PAL), and on
living skin that light soaks into the body round its foot (`soak`), so a crystal looks grown there and not stuck on.
"""
import numpy as np
from PIL import Image
from scipy import ndimage
from scipy.spatial import cKDTree

from glb_kit import Material
from sculpt_kit import relief
from wisp_body import COL, GLO, SHADES, quartz, quartz_texture
from wisp_concepts import hexc

TEXELS = 55.0                                                               # a metre, on a body bigger than the Wisp
SOAK = [hexc(c) for c in ('5a1c53', '8a3a7c', 'c25a9c', 'ff96c8')]          # the light in the skin, outermost first
SOAK_AT = (0.34, 0.5, 0.68, 0.88)                                           # how strong it has to be for each
SOAK_GLOW = (0.22, 0.4, 0.6, 0.8)                                           # and how much each shines in the dark


def quartz_mat(name, glow, dark=1.0, cols=None, glows=None):
    """The Wisp's crystal; `glow`: how many texels up from the root it still glows (TEXELS to the metre); `dark` below 1:
    its violet duller and that much darker, the glow as it is. `cols`, `glows`: other colours than the Wisp's, by name."""
    cols = {**COL, **(cols or {})}
    if dark < 1:
        for n in SHADES:
            c = np.array(hexc(cols[n]), float)
            cols[n] = '%02x%02x%02x' % tuple(int(v) for v in (c.mean() * 0.35 + c * 0.65) * dark)
    tex, lit = quartz_texture(glow, cols, {**GLO, **(glows or {})})
    m = Material(name, tex=tex, rough=0.35, emissive=(1.0, 1.0, 1.0))
    m.emissive_img = lit
    return m


def point(mesh, mat, base, d, r, length, seed):
    """One crystal of radius `r` standing on `base` along `d`."""
    seed = int(seed)
    quartz(mesh, mat, length, r, d, base, (0, 0, 0), n=5 + seed % 2, tip=0.45, rr=seed * 0.7, base_tip=0.1, seed=seed % 97,
           texels=TEXELS)


def soak(m, s, roots, reach, folds=(), stone=None, tones=SOAK, shines=SOAK_GLOW, keep=False):
    """Light from the crystals' roots soaking into the sculpted skin `m` (from sculpt_kit.finish) round them, in steps and
    further along its cracks. `roots`: [(where, radius)]; `stone`: fn(points) -> which are on stone;
    `tones`, `shines`: other colours for the light than SOAK's. `keep`: the skin already glows in places; leave them."""
    mat = next(iter(m.groups))
    has = ~np.isnan(m.where[..., 0])
    p = m.where[has].astype(float)
    at, r = np.array([q for q, _ in roots], float), np.array([q for _, q in roots], float)
    d, i = cKDTree(at).query(p, k=min(6, len(at)))
    g = (1 - (d - r[i] * 0.9) / (reach + 0.8 * r[i])).max(1)
    _, crack = relief(p, stone(p) if stone else np.zeros(len(p), bool), True, folds, cell=s.stone_cell)
    g += 0.38 * crack * (g > -0.25) + np.random.default_rng(3).normal(0, 0.05, len(p))
    level = np.digitize(g, SOAK_AT)
    col = np.asarray(mat.tex.convert('RGB')).astype(float)
    glow = np.zeros_like(col)
    c, e = col[has], np.zeros((len(p), 3))
    if keep:
        e = np.asarray(mat.emissive_img.convert('RGB')).astype(float)[has]
        level[e.max(1) > 60] = 0
    lum = c @ np.array([0.3, 0.59, 0.11]) / 255
    for k, (tone, shine) in enumerate(zip(tones, shines), 1):
        on = level == k
        c[on] = tone * (0.75 + 0.5 * np.clip(lum[on][:, None] * 3, 0, 0.6))          # the skin's own relief shows through
        e[on] = c[on] * shine
    col[has], glow[has] = c, e
    ix = ndimage.distance_transform_edt(~has, return_distances=False, return_indices=True)
    out = lambda a: Image.fromarray(np.clip(a, 0, 255)[ix[0], ix[1]].astype(np.uint8))
    mat.tex, mat.emissive, mat.emissive_img = out(col), (1.0, 1.0, 1.0), out(glow)
