"""Cut a Gemini card portrait (character on magenta with glow/sparkles) to transparent PNG.
Background = magenta-ish region connected to the border; the glow halo fades out softly,
enclosed pink parts (wings) stay. Loose sparkles are dropped.
usage: cut_portrait.py in.png out.png [max_side=512]"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage

src, dst = sys.argv[1], sys.argv[2]
maxs = int(sys.argv[3]) if len(sys.argv) > 3 else 512
im = np.array(Image.open(src).convert('RGB')).astype(float)
r, g, b = im[..., 0], im[..., 1], im[..., 2]
m = np.minimum(r, b) - g                       # magenta-ness
lab, n = ndimage.label(m > 18)
border = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))) - {0}
R = np.isin(lab, list(border))                 # background + outer glow
a = np.where(R, np.clip((75 - m) / 55, 0, 1) ** 1.5, 1.0)
# enclosed magenta pockets: round ones are glasses lenses -> glass tint, the rest -> holes
glass = np.zeros_like(R)
pl, pn = ndimage.label((m > 60) & ~R)
for i, sl in enumerate(ndimage.find_objects(pl)):
    pk = pl[sl] == i + 1; area = pk.sum()
    if area < 30: continue
    h, w = pk.shape
    if 300 < area < 20000 and 0.6 < w / h < 1.7 and area / (w * h) > 0.6:
        glass[sl] |= pk
    else:
        a[sl] = np.where(pk, np.clip((75 - m[sl]) / 55, 0, 1), a[sl])
solid = a > 0.6
lab, n = ndimage.label(solid)
sizes = ndimage.sum(solid, lab, range(1, n + 1))
body = np.isin(lab, [i + 1 for i, s in enumerate(sizes) if s > sizes.max() * 0.02])
near = ndimage.binary_dilation(body, iterations=5)
a = np.where(body, a, np.where(near & R, np.minimum(a, 0.35), 0))
a = ndimage.gaussian_filter(a, 0.6)
out = im.copy()
# unmix magenta from the semi-transparent halo / fringe
spill = (r + b) / 2 - g
fix = (a < 0.98) & (spill > 20)
out[..., 0] = np.where(fix, np.minimum(r, g + 30), r)
out[..., 2] = np.where(fix, np.minimum(b, g + 15), b)
lum = (r + g + b) / 3
for ch, base in ((0, 190), (1, 222), (2, 240)):
    out[..., ch] = np.where(glass, base * 0.75 + lum * 0.25, out[..., ch])
rgba = np.dstack([out.clip(0, 255).astype(np.uint8), (a.clip(0, 1) * 255).astype(np.uint8)])
ys, xs = np.where(a > 0.05); pad = 6
crop = Image.fromarray(rgba[max(ys.min()-pad, 0):ys.max()+pad, max(xs.min()-pad, 0):xs.max()+pad])
crop.thumbnail((maxs, maxs), Image.LANCZOS)
crop.save(dst, optimize=True)
print(dst, crop.size)
