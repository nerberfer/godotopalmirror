# Calm, neutral pixel textures: no colour grading beyond a slight desaturation, fine detail
# smoothed away inside the stones, few tones, and each image covering more ground so the
# stones are big and a repeat holds few of them.
from PIL import Image, ImageFilter, ImageEnhance, ImageDraw
PX_PER_M = 64
# id -> (metres the image covers in game, kind)
PICKS = {
    'Bricks096': (3.6, 'wall'), 'Bricks100': (3.6, 'wall'), 'Bricks089': (6.0, 'wall'),
    'PavingStones128': (4.0, 'floor'), 'Tiles142': (4.0, 'floor'), 'Tiles074': (8.0, 'floor'),
    'Rock030': (4.0, 'rock'), 'Rock035': (4.0, 'rock'),
}
SOFT = {'Bricks096': 3}
def calm(sid, metres):
    im = Image.open(f'raw/{sid}/{sid}_1K-JPG_Color.jpg').convert('RGB')
    im = im.filter(ImageFilter.MedianFilter(SOFT.get(sid, 7))).filter(ImageFilter.SMOOTH_MORE)   # wipe out pebbly micro-detail
    n = int(metres * PX_PER_M)
    im = im.resize((n, n), Image.BOX)
    im = ImageEnhance.Color(im).enhance(0.8)
    im = ImageEnhance.Contrast(im).enhance(0.92)
    return im.quantize(16, dither=Image.Dither.NONE).convert('RGB')
T = 300
s = Image.new('RGB', (4 * (T + 10) + 10, 2 * (T + 40) + 10), (14, 13, 13)); d = ImageDraw.Draw(s)
for i, (sid, (m, kind)) in enumerate(PICKS.items()):
    t = calm(sid, m); t.save(f'out/calm_{sid}.png')
    tiled = Image.new('RGB', (t.width * 3, t.height * 3))
    for a in range(3):
        for b in range(3):
            tiled.paste(t, (a * t.width, b * t.height))
    x, y = 10 + (i % 4) * (T + 10), 10 + (i // 4) * (T + 40)
    s.paste(tiled.resize((T, T), Image.NEAREST), (x, y))
    d.text((x, y + T + 4), f'{sid}  ({kind}, one repeat = {m:g} m)', fill=(230, 210, 170))
    d.text((x, y + T + 18), f'shown: 3 x 3 repeats = {m * 3:g} m across', fill=(150, 150, 150))
s.save('Calm texture candidates.png'); print(s.size)
