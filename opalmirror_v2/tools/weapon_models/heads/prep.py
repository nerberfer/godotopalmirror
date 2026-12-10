from PIL import Image, ImageDraw; import numpy as np, json
R = {"spear": (300, 1000), "sickle": (200, 500), "maul": (200, 1000), "pick": (200, 1100)}
out = {}
tiles = []
for n, (a, b) in R.items():
    im = Image.open(f'{n}_ref.png').convert('RGB'); A = np.asarray(im).astype(float)
    bg = np.median(np.concatenate([A[:20].reshape(-1, 3), A[-20:].reshape(-1, 3)]), 0)
    m = np.abs(A - bg).max(2) > 45
    pts = []
    for x in range(a, b, 8):
        ys = np.nonzero(m[30:-30, x])[0]
        if len(ys): pts.append((x, ys.min() + 30))
    p = np.array(pts, float); k = np.polyfit(p[:, 0], p[:, 1], 1)
    ang = np.degrees(np.arctan(k[0]))
    r = im.rotate(ang, resample=Image.NEAREST, expand=True, fillcolor=tuple(int(c) for c in bg))
    r.save(f'{n}_rot.png'); out[n] = {"angle": ang, "bg": [int(c) for c in bg], "size": r.size}
    t = r.copy(); d = ImageDraw.Draw(t)
    for x in range(0, r.size[0], 100): d.line([(x, 0), (x, r.size[1])], fill=(0, 140, 255)); d.text((x + 3, 3), str(x), fill=(255, 0, 0))
    for y in range(0, r.size[1], 100): d.line([(0, y), (r.size[0], y)], fill=(0, 140, 255)); d.text((3, y + 3), str(y), fill=(255, 0, 0))
    tiles.append(t.resize((t.size[0] // 2, t.size[1] // 2)))
json.dump(out, open('rot.json', 'w'), indent=1); print(out)
W = max(t.size[0] for t in tiles); H = sum(t.size[1] for t in tiles)
s = Image.new('RGB', (W, H), (40, 40, 40)); y = 0
for t in tiles: s.paste(t, (0, y)); y += t.size[1]
s.save('overview.png')
