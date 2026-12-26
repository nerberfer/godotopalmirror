# usage: far.py name out  -> assets/textures/far/<out>.jpg + <out>_deep.png
import os, sys, numpy as np
from PIL import Image
n,o=sys.argv[1:3]; d=os.path.dirname(os.path.abspath(__file__))+'/../../../assets/textures/far/'
os.makedirs(d,exist_ok=True)
Image.open('/tmp/noah/%s_colour.png'%n).convert('RGB').save(d+o+'.jpg',quality=93,subsampling=0)
a=np.asarray(Image.open('/tmp/noah/%s_depth.png'%n).convert('L'))[1::2,1::2].astype(np.float32)/255
v=np.where(a<=.04045,a/12.92,((a+.055)/1.055)**2.4); z=4/np.maximum(v,.008)-4
e=np.clip(np.log2(np.clip(z,2,512)/2)/8,0,1); Image.fromarray((e*255+.5).astype(np.uint8)).save(d+o+'_deep.png')
print(o,z.min(),np.median(z),z.max(),os.path.getsize(d+o+'.jpg')//1024,'KB')
