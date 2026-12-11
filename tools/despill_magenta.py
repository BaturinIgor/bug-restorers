"""Remove leftover pink/magenta glow from cut sprites (NOT for purple/violet subjects).
usage: despill_magenta.py file.png ..."""
import sys, numpy as np
from PIL import Image
for f in sys.argv[1:]:
    a=np.asarray(Image.open(f).convert('RGBA')).astype(float)
    R,G,B,A=a[...,0],a[...,1],a[...,2],a[...,3]
    m=np.minimum(R,B)-G
    k=np.clip((m-18)/55,0,1)
    A[:]=A*(1-k)
    R[:]=np.clip(R-np.maximum(m,0)*0.9,0,255); B[:]=np.clip(B-np.maximum(m,0)*0.9,0,255)
    A[A<12]=0
    Image.fromarray(a.astype(np.uint8)).save(f)
