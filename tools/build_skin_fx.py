"""Skin FX art (Gemini prompts 427-443) -> BugRestorers/Resources/UIArt.
Run from the repo root:  python3 -I tools/build_skin_fx.py

  art/raw/fx_<skin id>_bit.png   painted particle on solid magenta #FF00FF -> soft alpha key, despill, crop, <= 256 px
  art/raw/fx_<skin id>_aura.png  glow on solid BLACK                       -> alpha = brightness (additive look), <= 512 px

The game picks them up automatically (SkinFX.fxArt): bits replace the tinted kit sparkle in the skin's bite / trail /
feast particles, the aura sits behind the bug in the showcase, pedestals and reveal (drawn with .screen).
Missing files are skipped; the game falls back to the art-only motion."""
import glob, os
import numpy as np
from PIL import Image

RAW = "art/raw"
OUT = "BugRestorers/Resources/UIArt"


def crop_save(rgba, name, maxside):
    a = rgba[..., 3]
    ys, xs = np.nonzero(a > 10)
    if len(ys) == 0:
        print("empty", name); return
    pad = 4
    y0, y1 = max(ys.min() - pad, 0), min(ys.max() + pad + 1, a.shape[0])
    x0, x1 = max(xs.min() - pad, 0), min(xs.max() + pad + 1, a.shape[1])
    im = Image.fromarray(rgba[y0:y1, x0:x1].astype(np.uint8), "RGBA")
    s = maxside / max(im.size)
    if s < 1:
        im = im.resize((max(1, round(im.size[0] * s)), max(1, round(im.size[1] * s))), Image.LANCZOS)
    im.save(f"{OUT}/{name}.png", optimize=True)
    print(name, im.size)


def bit(path, name):
    a = np.asarray(Image.open(path).convert("RGB")).astype(float)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.clip((np.minimum(r, b) - g - 40) / 140, 0, 1)          # 1 = pure magenta
    al = 1 - mag
    # despill: pull magenta out of soft edge pixels
    sp = np.clip(np.minimum(r, b) - g, 0, 255)
    soft = al < 0.98
    a[..., 0] = np.where(soft, r - sp * 0.6, r)
    a[..., 2] = np.where(soft, b - sp * 0.9, b)
    crop_save(np.dstack([np.clip(a, 0, 255), al * 255]), name, 256)


def aura(path, name):
    a = np.asarray(Image.open(path).convert("RGB")).astype(float)
    al = a.max(axis=2) / 255.0                                       # black = transparent, light = opaque
    al = np.clip((al - 0.04) / 0.96, 0, 1)
    rgb = np.where(al[..., None] > 0.004, a / np.maximum(al[..., None], 0.004), 0)   # un-premultiply
    crop_save(np.dstack([np.clip(rgb, 0, 255), al * 255]), name, 512)


os.makedirs(OUT, exist_ok=True)
for p in sorted(glob.glob(f"{RAW}/fx_*_bit.png")):
    bit(p, os.path.splitext(os.path.basename(p))[0])
for p in sorted(glob.glob(f"{RAW}/fx_*_aura.png")):
    aura(p, os.path.splitext(os.path.basename(p))[0])
