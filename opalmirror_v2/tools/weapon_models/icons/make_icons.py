# Weapon head inventory icons (assets/weapons/icons/head_<type>.png, 20x20), in the flat
# steel style of the other icons with a black outline.
#   hatchet, maul, sickle: silhouettes from the 3D head renders (run render_heads.gd first),
#     shaded flat; hatchet upright (A), maul and sickle angled (B).
#   spear, pick: hand-drawn shapes made to read at 20 px (the models shrink to lines), angled.
#   python3 tools/weapon_models/icons/make_icons.py   (run from opalmirror_v2/)
from PIL import Image, ImageFilter, ImageDraw, ImageEnhance

TYPES = ["hatchet", "maul", "sickle", "spear", "pick"]
SIZE, INNER = 20, 18
STEEL = [(32, 35, 49), (68, 70, 86), (109, 114, 130), (150, 153, 164), (205, 208, 218)]
WOOD = [(40, 26, 20), (86, 58, 38), (122, 86, 54), (160, 118, 76), (196, 156, 104)]
CROP_BOTTOM = {"maul": 0.3, "pick": 0.25, "spear": 0.15}
THIN = {"sickle", "spear", "pick"}
CLOSE = set()   # (the maul notches stay: closing them looked worse)
UPRIGHT_TILT = {"hatchet": 0, "maul": 0, "sickle": 0, "spear": 0, "pick": 0}
DIAG_TILT = {"hatchet": -20, "maul": -45, "sickle": -10, "spear": -45, "pick": 35}
HANDLE_TILT = {"hatchet": -30, "maul": -45, "sickle": -25, "spear": -45, "pick": -40}


def load(t):
    im = Image.open("/tmp/head_render_%s.png" % t).convert("RGBA")
    im = im.crop(im.getbbox())
    if CROP_BOTTOM.get(t):
        im = im.crop((0, 0, im.size[0], int(im.size[1] * (1.0 - CROP_BOTTOM[t]))))
        im = im.crop(im.getbbox())
    return im


def with_handle(im):
    """Head render plus a wooden handle stub below it (separate mask)."""
    w, h = im.size
    hw = max(int(w * 0.09), 6) if w < h else max(int(h * 0.12), 6)
    hl = int(h * 0.55)
    out = Image.new("RGBA", (w, h + hl))
    handle = Image.new("L", out.size)
    cx = w // 2
    d = ImageDraw.Draw(handle)
    d.rectangle((cx - hw // 2, h - 4, cx + hw // 2, h + hl), fill=255)
    out.paste(im, (0, 0), im)
    return out, handle


def transform(layers, tilt):
    """Crop, tilt and fit a list of same-size images into INNER px."""
    box = None
    for l in layers:
        b = (l.getchannel("A") if l.mode == "RGBA" else l).getbbox()
        box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
    layers = [l.crop(box) for l in layers]
    if tilt:
        layers = [l.rotate(tilt, resample=Image.BICUBIC, expand=True) for l in layers]
        box = None
        for l in layers:
            b = (l.getchannel("A") if l.mode == "RGBA" else l).getbbox()
            if b:
                box = b if box is None else (min(box[0], b[0]), min(box[1], b[1]), max(box[2], b[2]), max(box[3], b[3]))
        layers = [l.crop(box) for l in layers]
    w, h = layers[0].size
    k = INNER / max(w, h)
    size = (max(1, round(w * k)), max(1, round(h * k)))
    return [l.resize(size, Image.LANCZOS) for l in layers]


def fill_holes(m):
    """Fill transparent pixels the outside can't reach (see-through gaps inside a shape)."""
    w, h = m.size
    px = m.load()
    seen = set()
    stack = [(x, y) for x in range(w) for y in (0, h - 1)] + [(x, y) for y in range(h) for x in (0, w - 1)]
    while stack:
        x, y = stack.pop()
        if (x, y) in seen or not (0 <= x < w and 0 <= y < h) or px[x, y]:
            continue
        seen.add((x, y))
        stack += [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    for y in range(h):
        for x in range(w):
            if not px[x, y] and (x, y) not in seen:
                px[x, y] = 255
    return m


def mask_of(img_a, thin):
    m = img_a.point(lambda v: 255 if v >= 90 else 0)
    if thin:
        m = m.filter(ImageFilter.MaxFilter(3)).point(lambda v: 255 if v > 0 else 0)
    return fill_holes(m)


def shade(lum, mask, ramp, out_px, ox, oy):
    """Flat 3-tone fill from luminance + light rim top-left, dark rim bottom-right."""
    w, h = mask.size
    mp, lp = mask.load(), lum.load()
    vals = [lp[x, y] for x in range(w) for y in range(h) if mp[x, y]]
    if not vals:
        return
    lo, hi = min(vals), max(vals)
    for y in range(h):
        for x in range(w):
            if not mp[x, y]:
                continue
            f = (lp[x, y] - lo) / max(hi - lo, 1)
            c = ramp[1 + min(int(f * 3), 2)]
            up = y == 0 or not mp[x, y - 1]
            left = x == 0 or not mp[x - 1, y]
            down = y == h - 1 or not mp[x, y + 1]
            right = x == w - 1 or not mp[x + 1, y]
            if up or left:
                c = ramp[4] if f > 0.25 else ramp[3]
            elif down or right:
                c = ramp[0]
            out_px[ox + x, oy + y] = c + (255,)


def outline(img):
    px = img.load()
    solid = {(x, y) for x in range(SIZE) for y in range(SIZE) if px[x, y][3] > 0}
    for x in range(SIZE):
        for y in range(SIZE):
            if (x, y) in solid:
                continue
            if any((x + dx, y + dy) in solid for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x, y] = (0, 0, 0, 255)
    return img


def style_clean(t, tilt, handle=False):
    im = load(t)
    if handle:
        im, hmask = with_handle(im)
        head_s, hm_s = transform([im, hmask], tilt)
    else:
        head_s, = transform([im], tilt)
        hm_s = None
    out = Image.new("RGBA", (SIZE, SIZE))
    ox, oy = (SIZE - head_s.size[0]) // 2, (SIZE - head_s.size[1]) // 2
    lum = head_s.convert("L").filter(ImageFilter.GaussianBlur(0.6))
    if hm_s is not None:
        hmask = hm_s.point(lambda v: 255 if v >= 100 else 0)
        hmask = hmask.filter(ImageFilter.MaxFilter(3)) if True else hmask
        shade(lum, hmask, WOOD, out.load(), ox, oy)
    m = mask_of(head_s.getchannel("A"), t in THIN)
    if t in CLOSE:
        # close the 1-px notches where the spikes meet the faces (grow, then shrink back)
        m = m.filter(ImageFilter.MaxFilter(3)).filter(ImageFilter.MinFilter(3))
        m = fill_holes(m)
    shade(lum, m, STEEL, out.load(), ox, oy)
    return outline(out)


def style_render(t, tilt):
    im = load(t)
    s, = transform([im], tilt)
    rgb = s.convert("RGB").filter(ImageFilter.GaussianBlur(0.7))
    rgb = ImageEnhance.Contrast(rgb).enhance(1.4)
    q = rgb.quantize(5, method=Image.MEDIANCUT).convert("RGB")
    m = mask_of(s.getchannel("A"), t in THIN)
    out = Image.new("RGBA", (SIZE, SIZE))
    body = Image.new("RGBA", s.size)
    body.paste(q, (0, 0), m)
    out.paste(body, ((SIZE - s.size[0]) // 2, (SIZE - s.size[1]) // 2), body)
    return outline(out)


S = 400   # drawing canvas


def canvas():
    a = Image.new("L", (S, S), 0)      # shape mask
    l = Image.new("L", (S, S), 0)      # light map (0 dark .. 255 light)
    return a, l, ImageDraw.Draw(a), ImageDraw.Draw(l)


def spear(kind):
    a, l, da, dl = canvas()
    cx = S // 2
    if kind == "pointy":     # long and narrow, widest low down, a needle tip (like the in-game head)
        blade = [(cx, 6), (cx + 30, 110), (cx + 58, 205), (cx + 44, 248), (cx + 14, 272), (cx - 14, 272), (cx - 44, 248), (cx - 58, 205), (cx - 30, 110)]
        da.polygon(blade, fill=255)
        dl.polygon([p for p in blade if p[0] <= cx] + [(cx, 270)], fill=230)
        dl.polygon([p for p in blade if p[0] >= cx] + [(cx, 270)], fill=110)
        dl.line([(cx, 16), (cx, 262)], fill=255, width=8)
        da.rectangle((cx - 16, 266, cx + 16, 360), fill=255)
        dl.rectangle((cx - 16, 266, cx + 16, 360), fill=120)
        da.rectangle((cx - 24, 292, cx + 24, 310), fill=255)
        dl.rectangle((cx - 24, 292, cx + 24, 310), fill=200)
        return a, l
    if kind == "leaf":
        blade = [(cx, 20), (cx + 70, 150), (cx + 52, 230), (cx + 16, 262), (cx - 16, 262), (cx - 52, 230), (cx - 70, 150)]
    else:   # winged: narrower leaf with two lugs below it
        blade = [(cx, 20), (cx + 52, 140), (cx + 36, 220), (cx + 14, 250), (cx - 14, 250), (cx - 36, 220), (cx - 52, 140)]
    da.polygon(blade, fill=255)
    # ridge: left half light, right half darker
    dl.polygon([p for p in blade if p[0] <= cx] + [(cx, 262)], fill=230)
    dl.polygon([p for p in blade if p[0] >= cx] + [(cx, 262)], fill=110)
    dl.line([(cx, 30), (cx, 250)], fill=255, width=10)
    if kind == "winged":
        for sx in (-1, 1):
            lug = [(cx + sx * 14, 262), (cx + sx * 62, 248), (cx + sx * 54, 276), (cx + sx * 14, 286)]
            da.polygon(lug, fill=255)
            dl.polygon(lug, fill=170)
    # socket (ferrule) with a collar ring
    da.rectangle((cx - 18, 260, cx + 18, 380), fill=255)
    dl.rectangle((cx - 18, 260, cx + 18, 380), fill=120)
    da.rectangle((cx - 26, 300, cx + 26, 318), fill=255)
    dl.rectangle((cx - 26, 300, cx + 26, 318), fill=200)
    return a, l


def pick(kind):
    a, l, da, dl = canvas()
    cy = 150
    if kind == "straight":
        spike = [(196, cy - 30), (385, cy + 4), (196, cy + 32)]           # long tapered spike right
        back = [(170, cy - 22), (60, cy - 14), (52, cy + 10), (170, cy + 24)]   # short blunt back
    else:   # curved: classic pickaxe, both ends curving down
        spike = [(196, cy - 26), (300, cy - 10), (385, cy + 40), (300, cy + 10), (196, cy + 26)]
        back = [(170, cy - 24), (90, cy - 14), (30, cy + 30), (100, cy + 12), (170, cy + 22)]
    da.polygon(spike, fill=255)
    da.polygon(back, fill=255)
    dl.polygon(spike, fill=150)
    dl.polygon(back, fill=130)
    # top edges lit
    dl.line([spike[0], spike[1]], fill=240, width=12)
    dl.line([back[0], back[1]], fill=220, width=12)
    # socket block in the middle and a handle stub below it
    da.rectangle((154, cy - 46, 212, cy + 50), fill=255)
    dl.rectangle((154, cy - 46, 212, cy + 50), fill=200)
    da.rectangle((168, cy + 50, 198, cy + 150), fill=255)       # short metal socket stub, just a head
    dl.rectangle((168, cy + 50, 198, cy + 150), fill=110)
    return a, l


def to_icon(a, l, tilt, handle_from=None):
    """handle_from: y in canvas below which the shape is wood (the pick's handle stub)."""
    rgba = Image.merge("RGBA", (l, l, l, a))
    wood = None
    if handle_from is not None:
        wood = Image.new("L", (S, S), 0)
        wood.paste(a.crop((0, handle_from, S, S)), (0, handle_from))
    layers = [rgba] + ([wood] if wood else [])
    box = rgba.getchannel("A").getbbox()
    layers = [x.crop(box) for x in layers]
    if tilt:
        layers = [x.rotate(tilt, resample=Image.BICUBIC, expand=True) for x in layers]
        box = layers[0].getchannel("A").getbbox()
        layers = [x.crop(box) for x in layers]
    w, h = layers[0].size
    k = INNER / max(w, h)
    size = (max(1, round(w * k)), max(1, round(h * k)))
    layers = [x.resize(size, Image.LANCZOS) for x in layers]
    out = Image.new("RGBA", (SIZE, SIZE))
    ox, oy = (SIZE - size[0]) // 2, (SIZE - size[1]) // 2
    lum = layers[0].getchannel("R")
    mask = layers[0].getchannel("A").point(lambda v: 255 if v >= 90 else 0)
    if wood is not None:
        wm = layers[1].point(lambda v: 255 if v >= 90 else 0)
        steel_m = Image.composite(Image.new("L", size, 0), mask, wm)
        shade(lum, wm, WOOD, out.load(), ox, oy)
        shade(lum, steel_m, STEEL, out.load(), ox, oy)
    else:
        shade(lum, mask, STEEL, out.load(), ox, oy)
    return outline(out)




FINAL = {
    "hatchet": lambda: style_clean("hatchet", UPRIGHT_TILT["hatchet"]),
    "maul": lambda: style_clean("maul", DIAG_TILT["maul"]),
    "sickle": lambda: style_clean("sickle", DIAG_TILT["sickle"]),
    "spear": lambda: to_icon(*spear("pointy"), -45),
    "pick": lambda: to_icon(*pick("straight"), -35),
}
for t, fn in FINAL.items():
    fn().save("assets/weapons/icons/head_%s.png" % t)
print("icons written")
