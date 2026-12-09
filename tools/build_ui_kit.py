"""UI kit v2 (Gemini prompts 202-225, art/raw/ui_*.png on magenta) -> BugRestorers/Resources/UIArt.
Run from the repo root:  python3 -I tools/build_ui_kit.py
Soft alpha from "magenta-ness" (keeps glows), despill on edges, tight crop. Sheets are split into
connected pieces (small bits like sparkles merge into their neighbour), ordered row by row.
Also prints 9-slice insets (cap sizes in px of the saved image) for stretchable pieces -> UIKitArt.swift."""
import os, json, numpy as np
from PIL import Image
from scipy import ndimage

RAW = "art/raw"; OUT = "BugRestorers/Resources/UIArt"
os.makedirs(OUT, exist_ok=True)

SINGLE = {  # name -> max side of the saved png
    "ui_panel_popup": 512, "ui_panel_small": 384, "ui_ribbon_title": 768, "ui_btn_green": 512, "ui_btn_blue": 512,
    "ui_btn_orange": 512, "ui_btn_gray": 512, "ui_top_bar_slot": 512, "ui_tabbar": 1024, "ui_win_banner": 768,
    "ui_sunburst": 512, "ui_fail_banner": 768, "ui_play_plaque": 768, "ui_reward_tile": 256, "ui_location_card": 768,
}
SHEETS = {  # name -> piece names in reading order (rows top to bottom, left to right)
    "ui_btn_round_sheet": ["ui_round_close", "ui_round_gold", "ui_round_play", "ui_round_back"],
    "ui_tab_icons": ["ic_museum", "ic_map", "ic_album", "ic_shop", "ic_settings", "ic_trophy", "ic_calendar", "ic_beetle",
                     "ic_home", "ic_play", "ic_lock", "ic_check", "ic_music", "ic_sound", "ic_vibration", "ic_language"],
    "ui_toggles": ["ui_toggle_on", "ui_toggle_off"],
    "ui_stars": ["ui_star_gold", "ui_star_empty", "ui_star_silver"],
    "ui_difficulty_badges": ["ui_diff_normal", "ui_diff_hard", "ui_diff_very_hard"],
    "ui_progress_bar": ["ui_progress_track", "ui_progress_fill"],
    "ui_streak_icons": ["ui_streak_1", "ui_streak_2", "ui_streak_3"],
    "ui_badges_misc": ["ui_badge_dot", "ui_badge_new", "ui_badge_check", "ui_badge_clock",
                       "ui_badge_bow", "ui_badge_key", "ui_badge_lock", "ui_badge_sparkle"],
}


def load(name):
    return np.asarray(Image.open(f"{RAW}/{name}.png").convert("RGB")).astype(float)


def keyed(a, glass_window=False):
    r, g, b = a[..., 0], a[..., 1], a[..., 2]
    mag = np.clip((np.minimum(r, b) - g - 40) / 140, 0, 1)        # 1 = pure magenta
    solid = mag < 0.5
    solid = ndimage.binary_opening(solid, iterations=1)
    al = 1 - mag
    core = ndimage.binary_erosion(solid, iterations=3)
    al[core] = 1
    al[~ndimage.binary_dilation(solid, iterations=2) & (mag > 0.85)] = 0
    al = ndimage.gaussian_filter(al, 0.6)
    rgb = a.copy()
    # despill: pull the magenta out of soft pixels (glows become warm/neutral instead of pink)
    sp = np.minimum(rgb[..., 0], rgb[..., 2]) - rgb[..., 1]
    fix = (sp > 25) & (al < 0.97)
    k = np.clip(sp / 255, 0, 1)
    rgb[..., 0] = np.where(fix, rgb[..., 0] - (rgb[..., 0] - rgb[..., 1]) * 0.55 * k * 2, rgb[..., 0])
    rgb[..., 2] = np.where(fix, rgb[..., 2] - (rgb[..., 2] - rgb[..., 1]) * 0.85 * k * 2, rgb[..., 2])
    # pinkish glass (lamp chimney) inside solid parts -> neutral glass
    pink = core & (rgb[..., 0] > 170) & (rgb[..., 2] > 150) & (rgb[..., 1] < rgb[..., 2] - 25)
    lum = rgb[pink].mean(axis=1, keepdims=True) if pink.any() else None
    if lum is not None:
        rgb[pink] = np.clip(np.hstack([lum + 10, lum + 5, lum - 10]), 0, 255)
    return np.clip(rgb, 0, 255), np.clip(al, 0, 1), solid


def save(rgb, al, box, name, maxside):
    y0, y1, x0, x1 = box
    out = np.dstack([rgb[y0:y1, x0:x1], al[y0:y1, x0:x1] * 255]).astype(np.uint8)
    im = Image.fromarray(out, "RGBA")
    s = maxside / max(im.size)
    if s < 1:
        im = im.resize((max(1, round(im.size[0] * s)), max(1, round(im.size[1] * s))), Image.LANCZOS)
    im.save(f"{OUT}/{name}.png", optimize=True)
    return im.size


def bbox(mask, pad, shape):
    ys, xs = np.nonzero(mask)
    return (max(ys.min() - pad, 0), min(ys.max() + pad + 1, shape[0]), max(xs.min() - pad, 0), min(xs.max() + pad + 1, shape[1]))


report = {}
for name, side in SINGLE.items():
    if not os.path.exists(f"{RAW}/{name}.png"):
        print("missing", name); continue
    a = load(name); rgb, al, solid = keyed(a)
    box = bbox(al > 0.04, 4, al.shape)
    report[name] = save(rgb, al, box, name, side)

for sheet, names in SHEETS.items():
    if not os.path.exists(f"{RAW}/{sheet}.png"):
        print("missing", sheet); continue
    a = load(sheet); rgb, al, solid = keyed(a)
    vis = al > 0.08
    # merge glows/sparkles into their piece: dilate generously, label, drop dust
    grown = ndimage.binary_dilation(vis, iterations=max(6, a.shape[1] // 90))
    lab, n = ndimage.label(grown)
    sizes = ndimage.sum(vis, lab, range(1, n + 1))
    comps = [i + 1 for i, s in enumerate(sizes) if s > 0.15 * sizes.max()]
    if len(comps) != len(names):
        print(f"WARN {sheet}: {len(comps)} pieces, expected {len(names)}")
    boxes = []
    for c in comps:
        m = vis & (lab == c)
        ys, xs = np.nonzero(m); boxes.append(((ys.min() + ys.max()) / 2, (xs.min() + xs.max()) / 2, c))
    # reading order: cluster by row (centre y within 12% of height)
    boxes.sort(key=lambda t: t[0])
    rows, cur = [], []
    for t in boxes:
        if cur and abs(t[0] - cur[0][0]) > a.shape[0] * 0.12:
            rows.append(cur); cur = []
        cur.append(t)
    if cur: rows.append(cur)
    ordered = [t for row in rows for t in sorted(row, key=lambda t: t[1])]
    for nm, (_, _, c) in zip(names, ordered):
        m = vis & (lab == c)
        alc = np.where(lab == c, al, 0)
        report[nm] = save(rgb, alc, bbox(m, 4, al.shape), nm, 256 if sheet != "ui_progress_bar" else 768)

# wallpaper: full square, tiled in code
Image.open(f"{RAW}/ui_wallpaper.png").convert("RGB").resize((512, 512), Image.LANCZOS).save(f"{OUT}/ui_wallpaper.jpg", quality=85)
json.dump({k: list(v) for k, v in sorted(report.items())}, open(f"{OUT}/uikit.json", "w"), indent=1)
for k, v in sorted(report.items()):
    print(k, v)

# glows / glass that read pink after keying -> warm gold (sunburst, candle) or clear glass (oil lamp chimney)
for n in ["ui_sunburst", "ui_streak_1", "ui_streak_2"]:
    p = f"{OUT}/{n}.png"; a = np.asarray(Image.open(p)).astype(float)
    r, g, b = a[..., 0], a[..., 1], a[..., 2]; pink = (b > g + 3) & (r > g + 3); lum = (r + g + b) / 3
    if n == "ui_sunburst":   # whole burst to a gold ramp by luminance (outlines stay dark)
        pink = np.ones_like(pink); lum = np.maximum(r, np.maximum(g, b)) * 0.9
    if n == "ui_streak_2":
        a[pink, 0] = lum[pink] + 12; a[pink, 1] = lum[pink] + 6; a[pink, 2] = lum[pink] - 6
    else:
        a[pink, 0] = np.minimum(255, lum[pink] * 1.18 + 30); a[pink, 1] = lum[pink] + 10; a[pink, 2] = lum[pink] * 0.55
    Image.fromarray(np.clip(a, 0, 255).astype(np.uint8), "RGBA").save(p, optimize=True)
