from PIL import Image; import numpy as np, cv2
im=np.array(Image.open('hatchet_ref.png').convert('RGB')).astype(np.float32)
lum=im.mean(2)
dark=lum<135
sh=np.abs(im-np.array([65,63,45])).max(2)<13
m=(dark&~sh).astype(np.uint8)*255
m[:30]=0;m[-30:]=0;m[:,:40]=0;m[:,-90:]=0
m=cv2.morphologyEx(m,cv2.MORPH_OPEN,np.ones((3,3),np.uint8))
n,lab,st,_=cv2.connectedComponentsWithStats(m)
big=1+np.argmax(st[1:,4]); m=(lab==big).astype(np.uint8)*255
m=cv2.morphologyEx(m,cv2.MORPH_CLOSE,np.ones((9,9),np.uint8))
# fill holes
ff=m.copy(); h,w=m.shape; cv2.floodFill(ff,np.zeros((h+2,w+2),np.uint8),(0,0),255); m=m|(255-ff)
cv2.imwrite('mask.png',m)
