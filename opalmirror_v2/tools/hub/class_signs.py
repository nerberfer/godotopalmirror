"""The class symbols on the hub's boss pedestals (HubSeals): shield, barbed hook, crystal star, 30x30 each, side by side in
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
# grappler: one great barbed hook, its line knotted through the eye
im,d=new()
L=(186,240,112,255); M=(112,182,66,255); D=(60,114,46,255); R=(236,206,130,255); Q=(170,130,70,255)
def disc(x,y,w,c): d.ellipse([x-w,y-w,x+w,y+w],fill=c)
P=[]
for k in range(12): P.append((19.5,8+k*0.75))
for k in range(41):
    a=math.radians(k*4.6); P.append((12.5+7*math.cos(a),17+8.2*math.sin(a)))
n=len(P)
for q,(x,y) in enumerate(P): disc(x+0.4,y+0.4,2.7-1.0*max(0,q/n-0.6)/0.4,D)
for q,(x,y) in enumerate(P): disc(x,y,2.2-1.0*max(0,q/n-0.6)/0.4,M)
for q,(x,y) in enumerate(P): disc(x-0.9,y-0.5,0.8,L)
d.polygon([(5.5,8),(2,18),(9,17)],fill=M); d.polygon([(5.5,8),(2,18),(5,17)],fill=L)
d.polygon([(6,14),(12,17),(7,20)],fill=M)
d.ellipse([15,2,24,10],outline=M,width=2); d.arc([15,2,23,9],150,300,fill=L)
for k,(x,y) in enumerate(((19,5),(21,4),(23,3),(25,2),(27,1))): d.rectangle([x,y,x+1,y+1],fill=R if k%2 else Q)
for k,(x,y) in enumerate(((18,7),(16,9),(15,11),(14,13))): d.rectangle([x,y,x+1,y+1],fill=R if k%2 else Q)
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
