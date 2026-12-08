import sys
from PIL import Image
import numpy as np
from scipy import ndimage
im=np.array(Image.open(sys.argv[1]).convert('RGB')).astype(int)
r,g,b=im[...,0],im[...,1],im[...,2]
bg=(r>170)&(b>170)&(g<110)&(np.abs(r-b)<90)
# keep largest component of foreground
fg=~bg; lab,n=ndimage.label(fg); sizes=ndimage.sum(fg,lab,range(1,n+1))
OPT=sys.argv[4:]  # --largest: keep only biggest piece (drops bubbles/crumbs); --glass: fill enclosed holes as glass (longhorn glasses, bee wings)
keep=np.isin(lab,[int(np.argmax(sizes))+1] if '--largest' in OPT else [i+1 for i,s in enumerate(sizes) if s>2000])
holes=(ndimage.binary_fill_holes(keep)&~keep) if '--glass' in OPT else np.zeros_like(keep)
keep=keep|holes
# despill: magenta fringe -> reduce
a=keep.astype(float)
a=ndimage.gaussian_filter(a,0.7)
out=im.copy().astype(float)
spill=(out[...,0]+out[...,2])/2-out[...,1]
edge=(a<0.99)&(a>0)
out[...,0]=np.where(edge&(spill>40),np.minimum(out[...,0],out[...,1]+60),out[...,0])
out[...,2]=np.where(edge&(spill>40),np.minimum(out[...,2],out[...,1]+40),out[...,2])
# recolor magenta remnants inside the object (e.g. see-through glasses) to a cool glint
rem=holes|(a>0.5)&(out[...,0]-out[...,1]>28)&(out[...,2]-out[...,1]>28)&(out[...,2]>110)
lum=(out[...,0]+out[...,1]+out[...,2])/3
for ch,base in ((0,190),(1,225),(2,240)): out[...,ch]=np.where(rem,base*0.6+lum*0.4,out[...,ch])
print('recolored px',int(rem.sum()))
rgba=np.dstack([out.clip(0,255).astype(np.uint8),(a*255).astype(np.uint8)])
ys,xs=np.where(keep); pad=8
crop=rgba[max(ys.min()-pad,0):ys.max()+pad,max(xs.min()-pad,0):xs.max()+pad]
Image.fromarray(crop).save(sys.argv[2])
c=Image.fromarray(crop); bgc=Image.new('RGBA',c.size,(43,29,26,255)); bgc.alpha_composite(c); bgc.convert('RGB').save(sys.argv[3])
print(crop.shape,'components',n)
