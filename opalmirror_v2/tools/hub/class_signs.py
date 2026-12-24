"""The class symbols on the hub's boss pedestals (HubSeals): shield, three-pronged claw, crystal star, 30x30 each, side by side in
ItemDB.CLASSES' order. Usage: python3 tools/hub/class_signs.py   (writes assets/textures/hub/class_signs.png)"""
import os
from PIL import Image, ImageDraw
import math
S = 30
sheet = Image.new('RGBA', (S * 3, S))
def out(im):   # dark line round it
    o=im.copy(); px=im.load(); q=o.load()
    for x in range(S):
        for y in range(S):
            if px[x,y][3]==0 and any(0<=x+a<S and 0<=y+b<S and px[x+a,y+b][3] for a,b in((1,0),(-1,0),(0,1),(0,-1))): q[x,y]=(18,12,16,255)
    return o
def new(): im=Image.new('RGBA',(S,S)); return im,ImageDraw.Draw(im)
# guardian: a kite shield, halved light and dark, a boss and a pale cross
im,d=new()
d.polygon([(4,4),(15,2),(25,4),(25,14),(21,22),(15,28),(8,22),(4,14)],fill=(214,74,52,255))
d.polygon([(15,2),(25,4),(25,14),(21,22),(15,28)],fill=(150,38,34,255))
d.line([(4,4),(15,2),(25,4)],fill=(255,150,110,255)); d.line([(4,4),(4,14),(8,22),(15,28)],fill=(255,150,110,255))
d.rectangle([13,4,16,25],fill=(255,226,170,255)); d.rectangle([6,10,23,13],fill=(255,226,170,255))
d.rectangle([16,4,16,25],fill=(206,160,104,255)); d.rectangle([6,13,23,13],fill=(206,160,104,255))
d.ellipse([11,8,18,15],fill=(255,244,206,255),outline=(150,100,64,255))
sheet.paste(out(im), (0 * S, 0))
# grappler: three claws gripping down out of a banded knuckle, drawn 8 times as big and sampled
K = 8
big = Image.new('RGBA', (S * K, S * K))
bd = ImageDraw.Draw(big)
PALE, LIT, MID, DARK, BAND = (244, 255, 214, 255), (198, 246, 122, 255), (120, 194, 70, 255), (58, 120, 48, 255), (240, 210, 136, 255)

def poly(pts, c):
    bd.polygon([(x * K, y * K) for x, y in pts], fill=c)

def blade(p, wide, one, other):      # tapering along a bezier, split down its middle into two shades
    mid, a, b = [], [], []
    for k in range(41):
        t = k / 40; u = 1 - t
        mid.append(tuple(u**3 * p[0][i] + 3 * u * u * t * p[1][i] + 3 * u * t * t * p[2][i] + t**3 * p[3][i] for i in (0, 1)))
    for k, (x, y) in enumerate(mid):
        q, r = mid[min(k + 1, 40)], mid[max(k - 1, 0)]
        dx, dy = q[0] - r[0], q[1] - r[1]
        n = math.hypot(dx, dy) or 1
        w = wide * (1 - (k / 40) ** 1.6) + 0.25
        a.append((x - dy / n * w, y + dx / n * w))
        b.append((x + dy / n * w, y - dx / n * w))
    poly(a + mid[::-1], one)
    poly(b + mid[::-1], other)

left = [(10, 8), (2, 9), (1, 18), (8, 26)]
blade(left, 2.7, MID, LIT)
blade([(30 - x, y) for x, y in left], 2.7, MID, DARK)
poly([(15, 8), (11.6, 9), (12, 18), (15, 29)], LIT)
poly([(15, 8), (18.4, 9), (18, 18), (15, 29)], MID)
poly([(7, 5), (15, 2), (15, 11), (8, 11)], PALE)
poly([(23, 5), (15, 2), (15, 11), (22, 11)], LIT)
poly([(7.6, 7.4), (22.4, 7.4), (22.4, 9.2), (7.6, 9.2)], BAND)
im, d = new()
for x in range(S):
    for y in range(S):
        im.putpixel((x, y), big.getpixel((x * K + K // 2, y * K + K // 2)))
sheet.paste(out(im), (1 * S, 0))
# arcanist: a crystal star, faceted, sparks round it
im,d=new()
c=(14.5,14.5)
for k in range(4):
    a=math.pi/2*k-math.pi/2
    tip=(c[0]+13.5*math.cos(a),c[1]+13.5*math.sin(a))
    for sg,col in((-1,(214,170,255,255)),(1,(122,70,196,255))):
        b=(c[0]+5.2*math.cos(a+sg*math.pi/4),c[1]+5.2*math.sin(a+sg*math.pi/4))
        d.polygon([c,tip,b],fill=col)
d.polygon([(14.5,9.5),(19.5,14.5),(14.5,19.5),(9.5,14.5)],fill=(246,232,255,255))
d.polygon([(14.5,14.5),(19.5,14.5),(14.5,19.5)],fill=(190,140,250,255))
for x,y in((5,5),(24,5),(5,24),(24,24)): d.rectangle([x-1,y,x+1,y],fill=(230,200,255,255)); d.rectangle([x,y-1,x,y+1],fill=(230,200,255,255))
sheet.paste(out(im), (2 * S, 0))

sheet.save(os.path.join(os.path.dirname(__file__), '../../assets/textures/hub/class_signs.png'))
