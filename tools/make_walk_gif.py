"""Build a test walk-cycle GIF from Gemini raw frames (magenta bg, 1024x1024, same framing).
Cycle: step A, master (raised = bounce), step B, master.  Run from art/:
  python3 -I ../tools/make_walk_gif.py ant            -> anim/ant_run_test.gif
Uses raw/<sp>_run_0[_vN].png, raw/<sp>_run_1[_vN].png (latest _vN wins), raw/<sp>_master.png.
Body alignment: brute-force dx,dy (+-20px) minimising XOR of the body band vs master.
Edges: mask eroded 2px + gaussian 0.8 -> no magenta fringe. Preview bg = (43,29,26)."""
import sys,glob,numpy as np
from PIL import Image
from scipy import ndimage
sp=sys.argv[1]; BOUNCE=10; MS=120
def latest(n): return sorted(glob.glob(f'raw/{n}.png')+glob.glob(f'raw/{n}_v*.png'))[-1]
def load(p):
    a=np.asarray(Image.open(p).convert('RGB')).astype(int)
    m=~((a[...,0]>150)&(a[...,2]>150)&(a[...,1]<130)); return a,m
ref=load(f'raw/{sp}_master.png')[1][300:620,120:880]
def frame(p,extra=0,align=True):
    a,m=load(p); dy=dx=0
    if align:
        best=1e18
        for y in range(-20,21,2):
            for x in range(-20,21,2):
                s=(m[300+y:620+y,120+x:880+x]^ref).sum()
                if s<best: best,dy,dx=s,y,x
    m=ndimage.binary_erosion(ndimage.binary_opening(m,iterations=2),iterations=2)
    al=np.zeros((1024,1024,4),np.uint8); al[...,:3]=a; al[...,3]=(ndimage.gaussian_filter(m.astype(float),0.8)*255).astype(np.uint8)
    img=Image.fromarray(al).transform((1024,1024),Image.AFFINE,(1,0,dx,0,1,dy+extra))
    bg=Image.new('RGBA',(1024,1024),(43,29,26,255)); bg.alpha_composite(img)
    return bg.convert('RGB').crop((100,100,940,900)).resize((420,400),Image.LANCZOS)
A=frame(f'raw/{sp}_run_0.png'); B=frame(f'raw/{sp}_run_1.png'); M=frame(f'raw/{sp}_master.png',BOUNCE,False)
A.save(f'anim/{sp}_run_test.gif',save_all=True,append_images=[M,B,M],duration=MS,loop=0); print('ok')
