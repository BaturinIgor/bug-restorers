"""Raw Gemini frames (art/raw, magenta bg, 1024x1024) -> in-game sprites (BugRestorers/Resources/Sprites).
Run from the repo root:  python3 -I tools/build_game_sprites.py art/raw BugRestorers/Resources/Sprites
For every <id>_master.png: poses idle_1 run_0 run_1 bite_0..2 happy sleep are aligned to the master
(body-band XOR, +-24 px), keyed (largest piece, eroded 2 px, blur 0.8, magenta despill), then all frames of
one id share ONE square crop centred on the master body -> frames stay pixel-aligned, anchor = image centre.
icon gets its own tight square crop. Output: <id>_<pose>.png, SIZE px; sprites.json lists ids and poses.
--glass ids (longhorn, bee): enclosed holes filled as light-blue glass."""
import sys,os,glob,json,numpy as np
from PIL import Image
from scipy import ndimage
RAW,OUT=sys.argv[1],sys.argv[2]; SIZE=256
POSES=["idle_1","run_0","run_1","bite_0","bite_1","bite_2","happy","sleep",
       "talk","wow","think","point","sad","hit","defeat","look","clap","walk_0","walk_1"]  # bugs + curator/villains/visitors
GLASS=("longhorn","bee")
# frames waiting for a Gemini redo (bad artefacts) -> left out until replaced
SKIP={"longhorn_run_1"}
def latest(base):
    c=sorted(glob.glob(f"{RAW}/{base}.png")+glob.glob(f"{RAW}/{base}_v*.png")); return c[-1] if c else None
def key(p,glass):
    a=np.asarray(Image.open(p).convert("RGB").resize((1024,1024))).astype(float)
    r,g,b=a[...,0],a[...,1],a[...,2]
    bg=(r>150)&(b>150)&(g<130)
    fg=~bg; lab,n=ndimage.label(fg)
    if n==0: return a,fg
    sizes=ndimage.sum(fg,lab,range(1,n+1)); m=lab==(int(np.argmax(sizes))+1)
    if glass:
        holes=ndimage.binary_fill_holes(m)&~m
        # only round lens-like holes (glasses, wing cells); elongated gaps between legs stay transparent
        hl,hn=ndimage.label(holes); keep=np.zeros_like(holes)
        for i,sl in enumerate(ndimage.find_objects(hl)):
            h,w=sl[0].stop-sl[0].start,sl[1].stop-sl[1].start; area=(hl[sl]==i+1).sum()
            if 300<area<20000 and 0.6<w/max(h,1)<1.7 and area/(w*h)>0.6: keep|=hl==i+1
        a[keep]=[200,228,240]; m=m|keep
    m=ndimage.binary_erosion(ndimage.binary_opening(m,iterations=2),iterations=2)
    return a,m
def rgba(a,m):
    al=ndimage.gaussian_filter(m.astype(float),0.8)
    out=a.copy(); spill=(out[...,0]+out[...,2])/2-out[...,1]; e=(al<0.99)&(spill>30)
    out[...,0]=np.where(e,np.minimum(out[...,0],out[...,1]+50),out[...,0])
    out[...,2]=np.where(e,np.minimum(out[...,2],out[...,1]+40),out[...,2])
    return Image.fromarray(np.dstack([out.clip(0,255),al*255]).astype(np.uint8))
def shift(m,ref,cy):
    best,bd=1e18,(0,0); y0,y1=cy-160,cy+160
    for dy in range(-24,25,2):
        for dx in range(-24,25,2):
            s=(np.roll(np.roll(m,dy,0),dx,1)[y0:y1]^ref).sum()
            if s<best: best,bd=s,(dy,dx)
    return bd
manifest={}
os.makedirs(OUT,exist_ok=True)
for mp in sorted(glob.glob(f"{RAW}/*_master.png")):
    sid=os.path.basename(mp)[:-len("_master.png")]
    glass=any(sid.endswith(g) or sid==g for g in GLASS)
    a0,m0=key(mp,glass)
    ys,xs=np.nonzero(m0); cy,cx=int(ys.mean()),int(xs.mean()); ref=m0[cy-160:cy+160]
    frames={"master":(a0,m0)}
    for pose in POSES:
        p=latest(f"{sid}_{pose}")
        if not p or f"{sid}_{pose}" in SKIP: continue
        a,m=key(p,glass); dy,dx=shift(m,ref,cy)
        frames[pose]=(np.roll(np.roll(a,dy,0),dx,1),np.roll(np.roll(m,dy,0),dx,1))
    union=np.zeros_like(m0)
    for a,m in frames.values(): union|=m
    ys,xs=np.nonzero(union); half=int(max(cy-ys.min(),ys.max()-cy,cx-xs.min(),xs.max()-cx))+12
    box=(cx-half,cy-half,cx+half,cy+half)
    for pose,(a,m) in frames.items():
        rgba(a,m).crop(box).resize((SIZE,SIZE),Image.LANCZOS).save(f"{OUT}/{sid}_{pose}.png",optimize=True)
    ip=latest(f"{sid}_icon")
    if ip:
        a,m=key(ip,glass); ys,xs=np.nonzero(m); c=((ys.min()+ys.max())//2,(xs.min()+xs.max())//2)
        h=max(ys.max()-ys.min(),xs.max()-xs.min())//2+12
        rgba(a,m).crop((c[1]-h,c[0]-h,c[1]+h,c[0]+h)).resize((SIZE,SIZE),Image.LANCZOS).save(f"{OUT}/{sid}_icon.png",optimize=True)
    manifest[sid]=sorted(list(frames)+(["icon"] if ip else []))
    print(sid,manifest[sid])
json.dump(manifest,open(f"{OUT}/sprites.json","w"),indent=1,sort_keys=True)
