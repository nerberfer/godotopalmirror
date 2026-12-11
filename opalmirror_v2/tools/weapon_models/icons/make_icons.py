# Pixelates the head renders from render_heads.gd into the 20x20 inventory icons
# (assets/weapons/icons/head_<type>.png): crop, optional tilt, fit inside 18x18, hard alpha,
# a small palette, a little extra contrast, and a 1 px black outline like the other icons.
#   python3 tools/weapon_models/icons/make_icons.py   (run from opalmirror_v2/)
from PIL import Image, ImageEnhance, ImageFilter

SIZE, INNER = 20, 18
# degrees to turn each render (counter-clockwise) so long, thin heads use the square
TILT = {"hatchet": 0, "maul": 0, "sickle": 0, "spear": -40, "pick": 30}
# fraction of the render's height to drop at the bottom (the socket stem eats the space)
CROP_BOTTOM = {"maul": 0.3, "pick": 0.25, "spear": 0.15}
# thicken thin shapes by a pixel so they don't vanish to 1-px lines
DILATE = {"sickle", "spear", "pick"}
COLORS = 12


def make(t):
    im = Image.open("/tmp/head_render_%s.png" % t).convert("RGBA")
    im = im.crop(im.getbbox())
    if CROP_BOTTOM.get(t):
        im = im.crop((0, 0, im.size[0], int(im.size[1] * (1.0 - CROP_BOTTOM[t]))))
        im = im.crop(im.getbbox())
    if TILT[t]:
        im = im.rotate(TILT[t], resample=Image.BICUBIC, expand=True)
        im = im.crop(im.getbbox())
    w, h = im.size
    k = INNER / max(w, h)
    small = im.resize((max(1, round(w * k)), max(1, round(h * k))), Image.LANCZOS)
    rgb = ImageEnhance.Contrast(ImageEnhance.Brightness(small.convert("RGB")).enhance(1.1)).enhance(1.3)
    a = small.getchannel("A").point(lambda v: 255 if v >= 80 else 0)
    if t in DILATE:
        a = a.filter(ImageFilter.MaxFilter(3)).point(lambda v: 255 if v > 0 else 0)
        rgb = Image.composite(rgb, rgb.filter(ImageFilter.MaxFilter(3)), small.getchannel("A").point(lambda v: 255 if v >= 80 else 0))
    q = rgb.quantize(COLORS, method=Image.MEDIANCUT).convert("RGB")
    body = Image.new("RGBA", small.size)
    body.paste(q, (0, 0), a)
    out = Image.new("RGBA", (SIZE, SIZE))
    ox, oy = (SIZE - small.size[0]) // 2, (SIZE - small.size[1]) // 2
    out.paste(body, (ox, oy), body)
    # 1 px black outline round the shape (4-neighbourhood)
    px = out.load()
    solid = {(x, y) for x in range(SIZE) for y in range(SIZE) if px[x, y][3] > 0}
    for x, y in [(x, y) for x in range(SIZE) for y in range(SIZE) if (x, y) not in solid]:
        if any((x + dx, y + dy) in solid for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
            px[x, y] = (0, 0, 0, 255)
    out.save("assets/weapons/icons/head_%s.png" % t)


for t in TILT:
    make(t)
print("icons written")
