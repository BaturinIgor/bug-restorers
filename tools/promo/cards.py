#!/usr/bin/env python3
"""Card clips for promo edits, drawn from the game's own painting asset (Resources/Paintings/<id>.jpg).

    python3 tools/promo/cards.py map  PAINTING K OUT.mp4 [SECONDS]   # 2x2 map, quarters 1..K restored, K pops in
    python3 tools/promo/cards.py full PAINTING OUT.mp4 [SECONDS]     # the whole painting, slow push-in

Quarters follow the game: fragment 0 = top-left, 1 = top-right, 2 = bottom-left, 3 = bottom-right
(ArtImages.region(fragment:split: 2)). Text is added later by edit.py.
"""
import os, subprocess, sys, tempfile
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
W, H, FPS = 1080, 1920, 30
BG = (22, 14, 9)
GOLD = (214, 168, 74)
FONT = os.path.join(ROOT, 'BugRestorers/Resources/Fonts/Nunito-Black.ttf')


def painting(pid):
    return Image.open(os.path.join(ROOT, f'BugRestorers/Resources/Paintings/{pid}.jpg')).convert('RGB')


def background():
    bg = Image.new('RGB', (W, H), BG)
    glow = Image.new('L', (W, H), 0)
    ImageDraw.Draw(glow).ellipse([W * 0.05, H * 0.18, W * 0.95, H * 0.62], fill=90)
    glow = glow.filter(ImageFilter.GaussianBlur(160))
    warm = Image.new('RGB', (W, H), (92, 58, 30))
    return Image.composite(warm, bg, glow)


def encode(frames, out):
    d = tempfile.mkdtemp()
    for i, f in enumerate(frames):
        f.save(os.path.join(d, f'{i:04d}.png'))
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-framerate', str(FPS), '-i', os.path.join(d, '%04d.png'),
                    '-c:v', 'libx264', '-crf', '14', '-pix_fmt', 'yuv420p', out], check=True)


def map_clip(pid, k, out, seconds=0.8):
    art = painting(pid)
    S = 860; gap = 10; q = (S - gap) // 2
    x0, y0 = (W - S) // 2, 470
    quarters = []
    for j in range(4):
        cx, cy = j % 2, j // 2
        tile = art.crop((cx * art.width // 2, cy * art.height // 2, (cx + 1) * art.width // 2, (cy + 1) * art.height // 2))
        quarters.append(tile.resize((q, q), Image.LANCZOS))
    font = ImageFont.truetype(FONT, 150)
    hidden = Image.new('RGB', (q, q), (44, 31, 22))
    hd = ImageDraw.Draw(hidden)
    for s in range(-q, q, 36):
        hd.line([(s, 0), (s + q, q)], fill=(52, 37, 27), width=12)
    hd.text((q / 2, q / 2), '?', font=font, fill=(110, 84, 58), anchor='mm')
    base = background()
    frames = []
    n = int(seconds * FPS)
    for i in range(n):
        im = base.copy(); d = ImageDraw.Draw(im)
        d.rounded_rectangle([x0 - 18, y0 - 18, x0 + S + 18, y0 + S + 18], 22, fill=(58, 38, 22), outline=GOLD, width=6)
        for j in range(4):
            px, py = x0 + (j % 2) * (q + gap), y0 + (j // 2) * (q + gap)
            if j < k - 1:
                im.paste(quarters[j], (px, py))
            elif j == k - 1:
                p = min(1.0, i / 6)                          # pop-in over 0.2 s
                sc = 0.82 + 0.18 * (1 - (1 - p) ** 3)
                t = quarters[j].resize((int(q * sc), int(q * sc)), Image.LANCZOS)
                im.paste(hidden, (px, py))
                im.paste(t, (px + (q - t.width) // 2, py + (q - t.height) // 2))
                if i < 8:                                    # gold flash
                    fl = Image.new('RGB', (q, q), (255, 236, 180))
                    reg = im.crop((px, py, px + q, py + q))
                    im.paste(Image.blend(reg, fl, 0.55 * (1 - i / 8)), (px, py))
                d.rectangle([px - 3, py - 3, px + q + 3, py + q + 3], outline=(255, 222, 140), width=5)
            else:
                im.paste(hidden, (px, py))
        frames.append(im)
    encode(frames, out)


def full_clip(pid, out, seconds=2.6):
    art = painting(pid)
    base = background()
    frames = []
    n = int(seconds * FPS)
    for i in range(n):
        z = 1.0 + 0.06 * i / max(1, n - 1)
        S = int(960 * z)
        im = base.copy()
        t = art.resize((S, S), Image.LANCZOS)
        x, y = (W - S) // 2, 240 + (960 - S) // 2
        ImageDraw.Draw(im).rectangle([x - 12, y - 12, x + S + 12, y + S + 12], fill=GOLD)
        im.paste(t, (x, y))
        if i < 7:
            im = Image.blend(im, Image.new('RGB', (W, H), (255, 245, 220)), 0.6 * (1 - i / 7))
        frames.append(im)
    encode(frames, out)


if __name__ == '__main__':
    kind = sys.argv[1]
    if kind == 'map':
        map_clip(sys.argv[2], int(sys.argv[3]), sys.argv[4], float(sys.argv[5]) if len(sys.argv) > 5 else 0.8)
    else:
        full_clip(sys.argv[2], sys.argv[3], float(sys.argv[4]) if len(sys.argv) > 4 else 2.6)
