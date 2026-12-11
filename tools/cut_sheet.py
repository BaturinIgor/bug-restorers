"""Cut magenta icon sheet by connected components (any grid). usage: cut_sheet.py sheet.png outdir name1,name2,... [max=256]"""
import sys,numpy as np
from PIL import Image
from scipy import ndimage
src,out,names=sys.argv[1],sys.argv[2],sys.argv[3].split(','); MX=int(sys.argv[4]) if len(sys.argv)>4 else 256
a=np.asarray(Image.open(src).convert('RGB')).astype(float); r,g,b=a[...,0],a[...,1],a[...,2]
mg=np.minimum(r,b)-g
import os
STRICT=os.environ.get('KEY_STRICT')=='1'  # purple/violet subjects: only near-pure magenta is background
bg=((mg>150)&(r>215)&(b>215)) if STRICT else ((mg>60)&(r>140)&(b>140))
fg=ndimage.binary_opening(~bg,iterations=2)
grp=ndimage.binary_dilation(fg,iterations=10)
lab,n=ndimage.label(grp); s=ndimage.sum(fg,lab,range(1,n+1))
idx=[i+1 for i in np.argsort(s)[::-1][:len(names)]]
objs=ndimage.find_objects(lab)
cents=[((objs[i-1][0].start+objs[i-1][0].stop)/2,(objs[i-1][1].start+objs[i-1][1].stop)/2,i) for i in idx]
cents.sort(); rows=[];
for c in cents:
    if rows and abs(c[0]-rows[-1][0][0])<a.shape[0]*0.12: rows[-1].append(c)
    else: rows.append([c])
order=[c[2] for row in rows for c in sorted(row,key=lambda t:t[1])]
if os.environ.get('ONE_ROW')=='1': order=[c[2] for c in sorted(cents,key=lambda t:t[1])]
for i,nm in zip(order,names):
    sl=objs[i-1]; m=(lab[sl]==i)&fg[sl]
    sub=a[sl].copy(); mgs=mg[sl]
    al=np.where(m,np.clip(((200-mgs)/50) if STRICT else ((90-mgs)/60),0,1),0)
    al=ndimage.gaussian_filter(al,0.7)
    spill=(sub[...,0]+sub[...,2])/2-sub[...,1]; e=(al<0.99)&(spill>25)
    sub[...,0]=np.where(e,np.minimum(sub[...,0],sub[...,1]+50),sub[...,0]); sub[...,2]=np.where(e,np.minimum(sub[...,2],sub[...,1]+40),sub[...,2])
    im=Image.fromarray(np.dstack([sub.clip(0,255),al*255]).astype(np.uint8))
    bb=im.getbbox(); im=im.crop(bb); im.thumbnail((MX,MX),Image.LANCZOS); im.save(f'{out}/{nm}.png')
print('cut',len(order),'of',len(names))
