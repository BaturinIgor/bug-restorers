"""Gold star fills cut from the exact inner shape of each socket of ui_win_banner (so a won star matches its socket).
Writes UIArt/ui_win_star_fill_{0,1,2}.png + prints their frames (x, y, w, h as fractions of the banner)."""
from PIL import Image, ImageFilter
import numpy as np
from scipy import ndimage
D='BugRestorers/Resources/UIArt/'
B=np.asarray(Image.open(D+'ui_win_banner.png').convert('RGBA')).astype(float)
H,W=B.shape[:2]
r,g,b,a=[B[:,:,i] for i in range(4)]
brown=(a>200)&(r>70)&(r<190)&(g>35)&(g<125)&(b<80)&(r-g>25)
dark=(a>200)&(r<200)&(g<140)&(b<90)&(r-g>15)   # inner bevel shadow + brown
for i,(bx,by,bw) in enumerate([(0.297,0.347,0.17),(0.5,0.247,0.225),(0.703,0.347,0.17)]):
    cx0,cy0=bx*W,by*H; R=bw*W*0.6
    x0,x1,y0,y1=int(cx0-R),int(cx0+R),int(cy0-R),int(cy0+R)
    sub=ndimage.binary_opening(brown[y0:y1,x0:x1],iterations=2)
    l,n=ndimage.label(sub); k=l[int(cy0)-y0,int(cx0)-x0]
    if k==0: k=np.argmax(ndimage.sum(sub,l,range(1,n+1)))+1
    core=ndimage.binary_fill_holes(l==k)
    # grow through the dark inner bevel (stop at the gold rim), max 4 px
    m=core.copy(); d=dark[y0:y1,x0:x1]
    for _ in range(4): m=m|(ndimage.binary_dilation(m)&d)
    m=ndimage.binary_fill_holes(m)
    ys,xs=np.nonzero(m); Y0,Y1,X0,X1=ys.min()-2,ys.max()+3,xs.min()-2,xs.max()+3
    m=m[Y0:Y1,X0:X1]; h,w=m.shape
    # 4x supersampled soft alpha
    A=Image.fromarray((m*255).astype(np.uint8)).resize((w*4,h*4),Image.BICUBIC).filter(ImageFilter.GaussianBlur(2.2))
    A=np.asarray(A).astype(float)/255; A=np.clip((A-0.5)*3+0.5,0,1)
    W4,H4=w*4,h*4
    yy,xx=np.mgrid[0:H4,0:W4]/np.array([H4,W4])[:,None,None]
    # distance to edge for bevel
    dist=ndimage.distance_transform_edt(A>0.5); dn=np.clip(dist/(0.16*min(W4,H4)),0,1)
    top=np.array([255,240,110.]); bot=np.array([255,170,0.])
    t=np.clip(yy*1.0,0,1)[...,None]
    col=top*(1-t)+bot*t
    rim=(1-dn)[...,None]
    col=col*(1-0.12*rim)+np.array([200,110,10.])*0.0
    # light edge on upper-left, darker lower-right
    edge=np.clip(1-dist/6,0,1)
    gy,gx=np.gradient(ndimage.gaussian_filter(A,3))
    lit=np.clip(-(gx+gy)*40,-1,1)
    col=col+(edge*lit)[...,None]*np.array([60,50,30.])
    # gloss blob
    gl=np.exp(-(((xx-0.40)/0.20)**2+((yy-0.36)/0.13)**2))*0.85*(dn>0.15)
    col=col*(1-gl[...,None])+255*gl[...,None]
    ring=np.exp(-((dist-5)/2.5)**2)*0.55
    col=col*(1-ring[...,None])+np.array([255,252,220.])*ring[...,None]
    img=np.dstack([np.clip(col,0,255),A*255]).astype(np.uint8)
    Image.fromarray(img,'RGBA').save(D+f'ui_win_star_fill_{i}.png')
    print(i,round((x0+X0)/W,4),round((y0+Y0)/H,4),round(w/W,4),round(h/H,4))
