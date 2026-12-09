"""Wheel art (prompts 200-201) -> BugRestorers/Resources/UIArt: ui_wheel_disc (512), ui_wheel_pointer, ui_wheel_stand.
Run from repo root: python3 -I tools/cut_wheel.py art/raw BugRestorers/Resources/UIArt"""
import sys,numpy as np
from PIL import Image
from scipy import ndimage
RAW,OUT=sys.argv[1],sys.argv[2]
def keyed(p):
    a=np.asarray(Image.open(p).convert("RGB")).astype(float)
    bg=(a[...,0]>150)&(a[...,2]>150)&(a[...,1]<130)
    m=ndimage.binary_erosion(~bg,iterations=1)
    lab,n=ndimage.label(m); return a,m,lab,n
def save(a,m,box,name,size):
    al=ndimage.gaussian_filter(m.astype(float),0.8)
    out=a.copy(); spill=(out[...,0]+out[...,2])/2-out[...,1]; e=(al<0.99)&(spill>30)
    out[...,0]=np.where(e,np.minimum(out[...,0],out[...,1]+50),out[...,0]); out[...,2]=np.where(e,np.minimum(out[...,2],out[...,1]+40),out[...,2])
    im=Image.fromarray(np.dstack([out.clip(0,255),al*255]).astype(np.uint8)).crop(box)
    im.thumbnail((size,size),Image.LANCZOS); im.save(f"{OUT}/{name}.png",optimize=True); print(name,im.size)
a,m,lab,n=keyed(f"{RAW}/wheel_disc.png")
sizes=ndimage.sum(m,lab,range(1,n+1)); big=lab==(int(np.argmax(sizes))+1)
ys,xs=np.nonzero(big); cy,cx=(ys.min()+ys.max())//2,(xs.min()+xs.max())//2; h=max(ys.max()-ys.min(),xs.max()-xs.min())//2+2
save(a,big,(cx-h,cy-h,cx+h,cy+h),"ui_wheel_disc",512)
a,m,lab,n=keyed(f"{RAW}/wheel_pointer_stand.png")
sizes=ndimage.sum(m,lab,range(1,n+1)); order=np.argsort(sizes)[::-1][:2]
parts=[]
for k in order:
    pm=lab==(k+1); ys,xs=np.nonzero(pm); parts.append((xs.min(),pm,(xs.min()-4,ys.min()-4,xs.max()+5,ys.max()+5)))
parts.sort(key=lambda t:t[0])
save(a,parts[0][1],parts[0][2],"ui_wheel_pointer",256)
save(a,parts[1][1],parts[1][2],"ui_wheel_stand",512)
