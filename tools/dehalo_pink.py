"""Fade light pink glow (R high, G mid/high, B above G) left around warm-coloured plants after the magenta key.
usage: dehalo_pink.py file.png ..."""
import sys, numpy as np
from PIL import Image
for f in sys.argv[1:]:
    a=np.asarray(Image.open(f).convert('RGBA')).astype(float)
    R,G,B,A=a[...,0],a[...,1],a[...,2],a[...,3]
    # pink/peach glow: bright red channel, G well below R, B close to G (petals have B far below G)
    halo=(R>195)&(G>115)&(R-G>45)&(G-B<42)
    k=np.where(halo,np.clip((42-(G-B))/22,0.35,1),0)
    A[:]=A*(1-k)
    A[A<14]=0
    Image.fromarray(a.astype(np.uint8)).save(f)
