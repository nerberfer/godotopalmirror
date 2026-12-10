# Turn ambientCG photo textures into pixel-art game textures at a fixed texel density,
# one set per theme. Each theme picks its sources and a palette mood.
#   python3 make_tex.py
import os
import numpy as np
from PIL import Image, ImageEnhance

PX_PER_M = 64
SIZE_M = {'Bricks106A': 2.0, 'Bricks113A': 2.0, 'PavingStones142': 2.0, 'Tiles139': 2.0, 'Rock063': 2.0}
# theme -> {surface: source}, plus a tint (multiplied), saturation and darkness
THEMES = {
    'sandstone': {'wall': 'Bricks106A', 'floor': 'PavingStones142', 'rock': 'Rock063', 'tint': (1.08, 0.94, 0.74), 'sat': 0.8, 'gain': 0.9},
    'crypt':     {'wall': 'Bricks113A', 'floor': 'Tiles139',        'rock': 'Rock063', 'tint': (0.82, 0.86, 0.95), 'sat': 0.35, 'gain': 0.7},
    'amethyst':  {'wall': 'Bricks113A', 'floor': 'PavingStones142', 'rock': 'Rock063', 'tint': (0.9, 0.78, 1.08), 'sat': 0.6, 'gain': 0.75},
}

def pixelate(src, tint, sat, gain, colours=28):
    im = Image.open(f'raw/{src}/{src}_1K-JPG_Color.jpg').convert('RGB')
    n = int(SIZE_M[src] * PX_PER_M)
    im = im.resize((n, n), Image.BOX)
    im = ImageEnhance.Color(im).enhance(sat)
    im = ImageEnhance.Contrast(im).enhance(1.15)
    a = np.asarray(im).astype(np.float32) * np.array(tint) * gain
    im = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    return im.quantize(colours, dither=Image.Dither.NONE).convert('RGB')     # a limited palette: reads as pixel art

os.makedirs('out', exist_ok=True)
for theme, t in THEMES.items():
    for surf in ('wall', 'floor', 'rock'):
        pixelate(t[surf], t['tint'], t['sat'], t['gain']).save(f'out/{theme}_{surf}.png')
print('done')
