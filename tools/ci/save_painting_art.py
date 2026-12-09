#!/usr/bin/env python3
"""Saves the real painting images next to the pixel data: centre square crop (the same crop as
pixelize.py, so board cells line up with the picture), 768 px, JPEG q82 -> BugRestorers/Resources/Paintings/<id>.jpg.
Usage: python3 -I tools/ci/save_painting_art.py <download dir>"""
import os, sys
from PIL import Image
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "BugRestorers", "Resources", "Paintings")
os.makedirs(OUT, exist_ok=True)
src = sys.argv[1]; n = 0
for fn in sorted(os.listdir(src)):
    pid = os.path.splitext(fn)[0]
    try:
        im = Image.open(os.path.join(src, fn)).convert("RGB")
    except Exception as e:
        print("skip", fn, e); continue
    w, h = im.size; s = min(w, h)
    im = im.crop(((w - s) // 2, (h - s) // 2, (w - s) // 2 + s, (h - s) // 2 + s)).resize((768, 768), Image.LANCZOS)
    im.save(os.path.join(OUT, pid + ".jpg"), quality=82, optimize=True, progressive=True)
    n += 1
print("saved", n, "paintings to", OUT)
