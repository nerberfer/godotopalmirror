# Prop textures from ambientCG photo textures, pixelated at the walls' 64 px per metre.
# bone.png: Travertine009, blurred (2.5 px at 1K), 8 colours, a little washed toward pale dry bone.
#   python3 prop_tex.py <Travertine009_1K-JPG_Color.jpg> bone.png 2.5 -0.2 8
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
bone = np.array([205, 192, 165], np.float32)              # pale dry bone
a = (a - mean) * (1 - wash) + bone                        # keep the bands, at reduced strength, round a pale bone colour
Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)).quantize(colours, dither=Image.Dither.NONE).convert('RGB').save(out)
