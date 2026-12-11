"""ui_win_star_fill_N v2: the real ui_star_gold art (colour + gloss of build 66), fitted (scale/rotation/offset)
over each socket's inner star and clipped to that exact shape, with a thin warm edge."""
from PIL import Image, ImageFilter
import numpy as np, json
from scipy import ndimage
D='BugRestorers/Resources/UIArt/'
fit=json.load(open('/tmp/fit.json'))       # from the IoU fit: (cx, cy, star width, rot) as banner fractions
fr=[(0.2305,0.217,0.1328,0.2429),(0.4115,0.0896,0.1771,0.3019),(0.6367,0.217,0.1328,0.2429)]
B=Image.open(D+'ui_win_banner.png'); W,H=B.size
S=Image.open(D+'ui_star_gold.png').convert('RGBA')
for i,((x,y,w,h),(cx,cy,sw,rot)) in enumerate(zip(fr,fit)):
    old=Image.open(f'/tmp/oldfill_{i}.png').convert('RGBA')        # mask source (v1 fill, 4x)
    A=np.asarray(old)[:,:,3].astype(float)/255
    Hh,Ww=A.shape; k=Ww/(w*W)                                      # supersample factor
    size=int(round(sw*W*1.16*k))
    st=S.resize((size,int(size*S.height/S.width)),Image.LANCZOS).rotate(-rot,expand=True,resample=Image.BICUBIC)
    canvas=Image.new('RGBA',(Ww,Hh),(0,0,0,0))
    px=(cx*W-x*W)*k-st.width/2; py=(cy*H-y*H)*k-st.height/2
    canvas.alpha_composite(st,(int(round(px)),int(round(py))))
    C=np.asarray(canvas).astype(float)
    # fill any uncovered pixel inside the mask with the nearest star colour
    cov=C[:,:,3]>200
    idx=ndimage.distance_transform_edt(~cov,return_distances=False,return_indices=True)
    rgb=C[:,:,:3][idx[0],idx[1]]
    dist=ndimage.distance_transform_edt(A>0.5)
    edge=np.exp(-(dist/(2.2*k/4*2))**2)*0.45
    rgb=rgb*(1-edge[...,None])+np.array([200,110,20.])*edge[...,None]
    out=np.dstack([np.clip(rgb,0,255),A*255]).astype(np.uint8)
    Image.fromarray(out,'RGBA').save(D+f'ui_win_star_fill_{i}.png')
print('ok')
