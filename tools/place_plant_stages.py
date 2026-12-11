"""Put 4 cut plant stages on one square canvas, bottom-anchored, true relative scale, 384px.
usage: place_plant_stages.py <cutdir> <outdir> id1 id2 ..."""
import sys
from PIL import Image
src,out,ids=sys.argv[1],sys.argv[2],sys.argv[3:]
for p in ids:
    ims=[Image.open(f'{src}/gh_{p}_{i}.png').convert('RGBA') for i in range(1,5)]
    side=max(max(im.size) for im in ims)+4
    for i,im in enumerate(ims,1):
        c=Image.new('RGBA',(side,side),(0,0,0,0)); c.alpha_composite(im,((side-im.width)//2,side-im.height-1))
        c.resize((384,384),Image.LANCZOS).save(f'{out}/gh_{p}_{i}.png')
