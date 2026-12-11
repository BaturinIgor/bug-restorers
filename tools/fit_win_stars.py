#!/usr/bin/env python3
"""Fit the original ui_star_gold (pixels untouched) over the three sockets of ui_win_banner.

Finds each socket's brown inner star (colour mask + connected components), then searches centre / side / turn
so the star's alpha best matches that shape grown by a few px (no brown left showing, the gold rim visible
around it). Prints the values used in WinView.winBanner and writes a preview (banner, banner + stars, full).
Star placement matches SwiftUI: a square frame of side `size * W`, aspect-fit (256x251), rotationEffect
clockwise, centred at (x * W, y * H).

usage: python3 tools/fit_win_stars.py [preview.png]
"""
import sys
import numpy as np
from PIL import Image
from scipy import ndimage as nd

A = 'BugRestorers/Resources/UIArt/'
banner = Image.open(A + 'ui_win_banner.png').convert('RGBA')
star = Image.open(A + 'ui_star_gold.png').convert('RGBA')
W, H = banner.size
b = np.array(banner).astype(int)
r, g, bl, a = b[..., 0], b[..., 1], b[..., 2], b[..., 3]
top = np.zeros((H, W), bool)
top[: H // 2] = True
brown = (a > 200) & (r > 70) & (r < 190) & (g > 35) & (g < 120) & (bl < 80) & (r - g > 25) & (g - bl > 8) & top
lab, n = nd.label(brown)
sizes = nd.sum(brown, lab, range(1, n + 1))
masks = [nd.binary_fill_holes(lab == i) for i in np.argsort(sizes)[::-1][:3] + 1]
masks.sort(key=lambda m: np.nonzero(m)[1].mean())


def render(x, y, s, rot):
    side = s * W
    S = star.resize((max(1, round(side)), max(1, round(side * star.height / star.width))), Image.LANCZOS)
    S = S.rotate(-rot, resample=Image.BICUBIC, expand=True)
    c = Image.new('RGBA', (W, H), (0, 0, 0, 0))
    c.alpha_composite(S, (round(x * W - S.width / 2), round(y * H - S.height / 2)))
    return c


def score(m, x, y, s, rot, grow):
    c = np.array(render(x, y, s, rot))[..., 3] > 128
    t = nd.binary_dilation(m, iterations=grow)
    return (c & t).sum() / (c | t).sum()


def fit(m, grow):
    ys, xs = np.nonzero(m)
    best = (0, xs.mean() / W, ys.mean() / H, (xs.max() - xs.min()) / W * 1.06, 0.0)
    for step in (0.004, 0.002, 0.001):
        for _ in range(3):
            _, x0, y0, s0, r0 = best
            for dx in (-step, 0, step):
                for dy in (-2 * step, -step, 0, step, 2 * step):
                    for ds in (0.98, 1.0, 1.02):
                        for dr in (-1.5, 0, 1.5):
                            sc = score(m, x0 + dx, y0 + dy, s0 * ds, r0 + dr, grow)
                            if sc > best[0]:
                                best = (sc, x0 + dx, y0 + dy, s0 * ds, r0 + dr)
    return best


res = []
for k, m in enumerate(masks):
    sc, x, y, s, rot = fit(m, 4 if k == 1 else 3)
    res.append((x, y, s, rot))
    print(f'({x:.4f}, {y:.4f}, {s:.4f}, {rot:.1f})  IoU {sc:.3f}')

if len(sys.argv) > 1:
    bg = (42, 18, 44, 255)
    base = Image.new('RGBA', (W, H), bg)
    base.alpha_composite(banner)
    comp = base.copy()
    for p in res:
        comp.alpha_composite(render(*p))
    crop = (120, 0, 648, 230)
    fh = int(H * 792 / W)
    out = Image.new('RGBA', (792, 355 * 2 + fh), bg)
    out.alpha_composite(base.crop(crop).resize((792, 345)), (0, 0))
    out.alpha_composite(comp.crop(crop).resize((792, 345)), (0, 355))
    out.alpha_composite(comp.resize((792, fh)), (0, 710))
    out.convert('RGB').save(sys.argv[1])
