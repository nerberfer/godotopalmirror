# Prop textures from ambientCG photo textures, pixelated at the walls' 64 px per metre.
# bone.png: Travertine009, blurred (2.5 px at 1K), 8 colours, a little washed toward pale dry bone.
#   python3 prop_tex.py <Travertine009_1K-JPG_Color.jpg> bone.png 2.5 -0.2 8
# clay.png: Clay001 (fired terracotta), its own colour, variation lifted, 8 colours.
#   python3 prop_tex.py <Clay001_1K-JPG_Color.jpg> clay.png 1.5 -2.0 8 own
# Args: source, out, blur (px at 1K), wash (0 keeps the variation, 1 flattens it, below 0
# strengthens it), colours, and the base colour: "r,g,b", or "own" for the photo's own
# (default: pale dry bone).
import sys
from PIL import Image, ImageEnhance, ImageFilter
import numpy as np
src, out, blur, wash, colours = sys.argv[1], sys.argv[2], float(sys.argv[3]), float(sys.argv[4]), int(sys.argv[5])
im = Image.open(src).convert('RGB').filter(ImageFilter.GaussianBlur(blur))
im = im.resize((64, 64), Image.BOX)                       # 64 px per metre over its 1 m
im = ImageEnhance.Color(im).enhance(0.55)
im = ImageEnhance.Contrast(im).enhance(1.0)
a = np.asarray(im).astype(np.float32)
mean = a.mean(axis=(0, 1))
base_arg = sys.argv[6] if len(sys.argv) > 6 else '205,192,165'   # pale dry bone
base = mean if base_arg == 'own' else np.array([float(v) for v in base_arg.split(',')], np.float32)
a = (a - mean) * (1 - wash) + base                        # the variation, scaled, round the base colour
Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).quantize(colours, dither=Image.Dither.NONE).convert('RGB').save(out)
# wood.png: Wood049 (grey weathered timber), its own colour, variation lifted, 8 colours.
#   python3 prop_tex.py <Wood049_1K-PNG_Color.png> wood.png 1.5 -0.5 8 own
# fern_leaf/fern_leaf_<colour>.png (the greens for tools/kit/fern_build.py, one per fern species):
#   LeafSet022 (ambientCG), cropped to leaf surface beside a midrib, away from the edge:
#   PIL: Image.open('LeafSet022_1K-JPG_Color.jpg').crop((850, 140, 890, 290)).save('leaf_crop.png')
#   python3 prop_tex.py leaf_crop.png fern_leaf/fern_leaf_moss.png 0.8 0.0 8 96,124,74    (broad)
#   python3 prop_tex.py leaf_crop.png fern_leaf/fern_leaf_sage.png 0.8 0.0 8 106,134,96   (sword)
#   python3 prop_tex.py leaf_crop.png fern_leaf/fern_leaf_jade.png 0.8 0.0 8 84,128,94    (lacy)
#   python3 prop_tex.py leaf_crop.png fern_leaf/fern_leaf_olive.png 0.8 0.0 8 108,116,84  (plume; greyed:
#     Noah, 2026-12-15: 112,122,68 read too bright and yellow, and torchlight warms it further)
#   python3 prop_tex.py leaf_crop.png fern_leaf/fern_leaf_pine.png 0.8 0.0 8 70,106,86    (lady)
