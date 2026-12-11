import sys, numpy as np
from PIL import Image
from scipy import ndimage
mode=sys.argv[1]
for f in sys.argv[2:]:
    a=np.asarray(Image.open(f).convert('RGBA')).astype(float)
    R,G,B,A=a[...,0],a[...,1],a[...,2],a[...,3]
    halo=(R>190)&(B>150)&(G<145)&(R-G>70)
    if mode=='warm':
        halo|=(R>225)&(G>150)&(B>120)&(R-G>25)&(G>B-10)
    halo=ndimage.binary_opening(halo,iterations=1)
    lab,n=ndimage.label(ndimage.binary_dilation(halo,iterations=3)|(A<20)); outside=np.unique(lab[A<20]); kill=halo&np.isin(lab,outside[outside>0])
    A2=A.copy(); A2[kill]=0
    edge=ndimage.binary_dilation(kill,iterations=1)&~kill; A2[edge]*=0.5
    keep=A2>20; lab,n=ndimage.label(keep)
    if n>1:
        sz=ndimage.sum(keep,lab,range(1,n+1)); big=np.isin(lab,1+np.where(sz>=sz.max()*0.01)[0]); A2[~big]=0
    a[...,3]=A2; Image.fromarray(a.astype(np.uint8)).save(f)
