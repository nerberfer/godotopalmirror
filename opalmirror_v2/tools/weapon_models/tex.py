# Prepare per-part textures from the levelled reference (rot.png).
from PIL import Image, ImageDraw; import numpy as np, cv2, json
r = np.array(Image.open('rot.png').convert('RGB'))
rm = np.array(Image.open('rotmask.png')) > 0
P = json.load(open('parts.json'))
H, W = r.shape[:2]
def fill_outside(img, keep):
    # bleed object colours outward so edge texels never pick up the paper
    m = (~keep).astype(np.uint8) * 255
    return cv2.inpaint(img, m, 6, cv2.INPAINT_TELEA)
# head: blade polygon + lathe/box silhouettes
keep = Image.new('L', (W, H), 0); d = ImageDraw.Draw(keep)
d.polygon([tuple(p) for p in P['blade_main']], fill=255)
E, Ep = P['edge'], P['edge_in']
d.polygon([tuple(p) for p in E] + [tuple(p) for p in Ep[::-1]], fill=255)
d.rectangle([1255, 430, 1420, 545], fill=255)
for x0, x1, prof in [(1150, 1255, 'collar'), (1420, 1490, 'poll')]:
    pr = P[prof]
    for x in range(x0, x1):
        rr = np.interp(x, [a for a, b in pr], [b for a, b in pr])
        d.line([(x, 505 - rr), (x, 505 + rr)], fill=255)
keep = np.array(keep) > 0
keep = cv2.erode(keep.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
x0, y0, x1, y1 = P['head_crop']
img = fill_outside(r.copy(), keep)[y0:y1, x0:x1]
Image.fromarray(img).resize(((x1 - x0) // 2, (y1 - y0) // 2), Image.BOX).save('tex_head.png')
# haft: segmented handle mask
keep = cv2.erode(rm.astype(np.uint8), np.ones((5, 5), np.uint8)) > 0
keep[:, 1160:] = False
x0, y0, x1, y1 = P['haft_crop']
img = fill_outside(r.copy(), keep)[y0:y1, x0:x1]
Image.fromarray(img).resize(((x1 - x0) // 2, (y1 - y0) // 2), Image.BOX).save('tex_haft.png')
# tassel: cut-out with alpha (dark ribbon pixels only)
x0, y0, x1, y1 = P['tassel_crop']
c = r[y0:y1, x0:x1].astype(np.float32)
a = ((c.mean(2) < 120) & (np.abs(c - [65, 63, 45]).max(2) > 12)).astype(np.uint8) * 255
a = cv2.morphologyEx(a, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
rgba = np.dstack([r[y0:y1, x0:x1], a])
Image.fromarray(rgba).resize(((x1 - x0) // 2, (y1 - y0) // 2), Image.BOX).save('tex_tassel.png')
print('ok')
