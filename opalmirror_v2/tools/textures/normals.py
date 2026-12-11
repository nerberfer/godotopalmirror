# Stone normal maps for the game textures: the ambientCG NormalGL map of each stone, with
# fine grain smoothed away like the colour maps, reduced to the same 256 px (4 m) grid so
# every stone's bevel lines up with its colour pixels.
import numpy as np, sys, os
from PIL import Image, ImageFilter
OUT = sys.argv[1]
SETS = {'wall': ['Bricks076A', 'Bricks100', 'Bricks095', 'Bricks083'], 'rock': ['Rock030'],
        'floor': ['Ground103', 'Ground102', 'Rock062', 'Ground107', 'Ground110', 'Ground081', 'Ground104', 'Ground065']}
STRENGTH = {'wall': 1.6, 'rock': 0.8, 'floor': 1.0}     # >1 deepens the joints a little at this low resolution
for kind, ids in SETS.items():
    for sid in ids:
        im = Image.open(f'raw/{sid}/{sid}_1K-JPG_NormalGL.jpg').convert('RGB').filter(ImageFilter.MedianFilter(7 if sid.startswith('Rock') else 5))
        im = im.resize((256, 256), Image.BOX)
        n = np.asarray(im).astype(float) / 127.5 - 1.0
        n[..., :2] *= STRENGTH[kind]
        n /= np.linalg.norm(n, axis=2, keepdims=True)
        Image.fromarray(((n + 1.0) * 127.5).clip(0, 255).astype(np.uint8)).save(f'{OUT}/{kind}_{sid}_n.png')
        print(kind, sid)
