"""Cut a 4x4 Gemini icon sheet on magenta into separate transparent icons.
python3 -I cut_grid.py sheet.png outdir name1,name2,...(4 per row) [--fill name,name]"""
import sys,numpy as np
from PIL import Image
from scipy import ndimage
a=np.asarray(Image.open(sys.argv[1]).convert('RGB')).astype(float)
names=sys.argv[3].split(",");H,W=a.shape[:2]; ROWS=(len(names)+3)//4  # 4 columns, rows from the name count
r,g,b=a[...,0],a[...,1],a[...,2]
bg=(r>150)&(b>150)&(g<130)
# magenta-ness 0..1 for soft edges/glows
mag=np.clip((np.minimum(r,b)-g-40)/120,0,1)
fg=~bg
for k,nm in enumerate(names):
    cy,cx=divmod(k,4);y0,y1,x0,x1=cy*H//ROWS,(cy+1)*H//ROWS,cx*W//4,(cx+1)*W//4
    m=ndimage.binary_opening(fg[y0:y1,x0:x1],iterations=1)
    lab,n=ndimage.label(m);sz=ndimage.sum(m,lab,range(1,n+1))
    keep=np.isin(lab,[i+1 for i,s in enumerate(sz) if s>120])
    # --fill name,name: purple/pink objects whose body reads as magenta -> fill enclosed holes as solid
    if '--fill' in sys.argv and nm in sys.argv[sys.argv.index('--fill')+1].split(','):
        keep=ndimage.binary_fill_holes(keep)
        a[y0:y1,x0:x1][keep&~fg[y0:y1,x0:x1]]=a[y0:y1,x0:x1][keep&~fg[y0:y1,x0:x1]]*[0.62,0.5,0.78]
    al=1-mag[y0:y1,x0:x1]; al[ndimage.binary_erosion(keep,iterations=3)]=1; al[~ndimage.binary_dilation(keep,iterations=2)]=0
    al=ndimage.gaussian_filter(al,0.6)
    rgb=a[y0:y1,x0:x1].copy()
    # despill: pull magenta out of semi-transparent pixels
    sp=np.minimum(rgb[...,0],rgb[...,2])-rgb[...,1]; fix=(sp>30)&(al<0.9)
    rgb[...,0]=np.where(fix,rgb[...,1]+ (rgb[...,0]-rgb[...,1])*0.3,rgb[...,0]); rgb[...,2]=np.where(fix,rgb[...,1]+(rgb[...,2]-rgb[...,1])*0.3,rgb[...,2])
    out=np.dstack([np.clip(rgb,0,255),al*255]).astype(np.uint8)
    ys,xs=np.nonzero(al>0.05); out=out[max(ys.min()-6,0):ys.max()+7,max(xs.min()-6,0):xs.max()+7]
    Image.fromarray(out).save(f"{sys.argv[2]}/{nm}.png")
print('ok')
