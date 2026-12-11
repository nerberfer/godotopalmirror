import sys
from PIL import Image, ImageDraw, ImageFont
prefix, names, out, cols = sys.argv[1], sys.argv[2].split(','), sys.argv[3], int(sys.argv[4])
labels = sys.argv[5].split('|') if len(sys.argv) > 5 else names
ims = [Image.open(f'{prefix}_{n}.png').convert('RGB') for n in names]
w, h = ims[0].size
rows = (len(ims) + cols - 1) // cols
sheet = Image.new('RGB', (cols * w, rows * (h + 26)), (20, 18, 18))
d = ImageDraw.Draw(sheet)
try:
    f = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', 17)
except Exception:
    f = ImageFont.load_default()
for i, (im, lab) in enumerate(zip(ims, labels)):
    x, y = (i % cols) * w, (i // cols) * (h + 26)
    sheet.paste(im, (x, y + 26))
    d.text((x + 8, y + 4), lab, fill=(235, 225, 205), font=f)
sheet.save(out)
