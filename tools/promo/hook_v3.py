#!/usr/bin/env python3
"""Hook v3: re-cut a finished v1 promo short after the Dec 17 expert review.

    python3 tools/promo/hook_v3.py IN.mp4 OUT.mp4 FORMAT "Painting title" [seed]

What changes vs v2 (see /mnt/project-files/game-lessons/promo-expert-review-dec17.md):
- opens on gameplay (intro cards skipped), 0.5 s punch-in zoom;
- 9-13 s total: first 1.5 s and last 2 s of gameplay at 1x, the middle sped up (max 3x);
- hook text sits on a semi-transparent strip, not an opaque box;
- 'last' gets A / B / C options (two famous distractors) for easy comments;
- the end card is cut to 1.2 s of the restored painting, all its text covered (CTA lives in the caption),
  so the video loops back to the start;
- ASMR crunch +3 dB.
"""
import os, random, subprocess, sys
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
FONT = os.path.join(ROOT, 'BugRestorers/Resources/Fonts/Nunito-Black.ttf')
BG = '0x160D07'
GOLD = '0xF2C76B'

FAMOUS = ["Mona Lisa", "The Starry Night", "The Scream", "Girl with a Pearl Earring", "The Great Wave",
          "The Kiss", "The Last Supper", "Sunflowers", "The Night Watch", "Las Meninas",
          "The Birth of Venus", "American Gothic", "The Son of Man", "Water Lilies"]

HOOKS = {
    'last': ("NAME IT BEFORE 50%", "A, B or C? Don't scroll"),
    'beforeafter': ("BUGS ATE {UP}", "wait for it..."),
    'timelapse': ("POV: YOU HIRED BUGS", "to restore {title}"),
    'asmr': ("TURN SOUND ON", "bugs crunching {title}"),
}
TARGET = 12.0   # total length goal, seconds
END = 1.2       # seconds of the restored painting kept at the end


def esc(s):
    return s.replace('\\', '\\\\').replace(':', '\\:').replace("'", "’").replace(',', '\\,')


def dur(p):
    return float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', p],
                                capture_output=True, text=True).stdout)


def hud_track(p, fps=10):
    """Std-dev of the bottom HUD band per frame: >25 = gameplay, ~0 = cards."""
    w, h = 108, 192
    r = subprocess.run(['ffmpeg', '-v', 'error', '-i', p, '-vf', f'fps={fps},scale={w}:{h}', '-f', 'rawvideo',
                        '-pix_fmt', 'gray', '-'], capture_output=True)
    a = np.frombuffer(r.stdout, np.uint8).reshape(-1, h, w)
    return a[:, 165:188, :].std(axis=(1, 2)) > 25


def fit(text, base, maxw=980):
    k = 0.64 if text.isupper() else 0.54
    return int(min(base, maxw / (k * max(1, len(text)))))


def atempo(k):
    parts = []
    while k > 2.0:
        parts.append('atempo=2.0'); k /= 2.0
    parts.append(f'atempo={k:.4f}')
    return ','.join(parts)


def build(inp, out, fmt, title, seed=0):
    g = hud_track(inp)
    idx = np.nonzero(g)[0]
    g0 = idx[0] / 10.0 if fmt == 'last' else 0.0
    g1 = (idx[-1] + 1) / 10.0
    total = dur(inp)
    e0 = min(g1 + 0.3, total - END)          # end card painting, after the fade
    L = g1 - g0
    a_len, c_len = 1.5, 2.0
    mid = max(0.0, L - a_len - c_len)
    want_mid = max(0.5, TARGET - END - a_len - c_len)
    k = min(3.0, max(1.0, mid / want_mid)) if mid > 0 else 1.0

    segs = [(g0, g0 + a_len, 1.0), (g0 + a_len, g1 - c_len, k), (g1 - c_len, g1, 1.0), (e0, e0 + END, 1.0)]
    segs = [s for s in segs if s[1] - s[0] > 0.05]
    parts, n = [], 0
    for i, (s, e, sp) in enumerate(segs):
        parts.append(f"[0:v]trim={s:.3f}:{e:.3f},setpts=(PTS-STARTPTS)/{sp:.4f}[v{i}]")
        parts.append(f"[0:a]atrim={s:.3f}:{e:.3f},asetpts=PTS-STARTPTS,{atempo(sp)}[a{i}]")
        n += 1
    cat_in = ''.join(f'[v{i}][a{i}]' for i in range(n))
    parts.append(f"{cat_in}concat=n={n}:v=1:a=1[vc][ac]")
    out_len = sum((e - s) / sp for s, e, sp in segs)
    card_t = out_len - END

    h1, h2 = HOOKS[fmt]
    short = title if len(title) <= 16 else 'THIS PAINTING'
    h1 = h1.format(UP=short.upper(), title=title)
    h2 = h2.format(title=title)
    s1, s2 = fit(h1, 112), fit(h2, 62)
    hold = 3.0 if fmt == 'last' else card_t
    vf = [
        "scale=w='trunc(1080*(1+0.14*max(0,1-t/0.5))/2)*2':h='trunc(1920*(1+0.14*max(0,1-t/0.5))/2)*2':eval=frame",
        "crop=1080:1920:(iw-1080)/2:(ih-1920)/2",
        # hide the old title band (same colour as the game background), then a semi-transparent strip
        f"drawbox=x=0:y=0:w=1080:h=372:color={BG}:t=fill:enable='lt(t,{card_t:.2f})'",
        f"drawbox=x=30:y=70:w=1020:h=270:color=black@0.45:t=fill:enable='lt(t,{hold:.2f})'",
        f"drawtext=expansion=none:fontfile='{FONT}':text='{esc(h1)}':fontsize={s1}:fontcolor={GOLD}:x=(w-text_w)/2:y=100:"
        f"borderw=7:bordercolor=black:enable='lt(t,{hold:.2f})'",
        f"drawtext=expansion=none:fontfile='{FONT}':text='{esc(h2)}':fontsize={s2}:fontcolor=white:x=(w-text_w)/2:"
        f"y={100 + int(s1 * 1.2)}:borderw=5:bordercolor=black:enable='lt(t,{hold:.2f})'",
    ]
    if fmt == 'last':
        rnd = random.Random(f'{title}-{seed}')
        opts = rnd.sample([f for f in FAMOUS if f.lower() != title.lower()], 2) + [title]
        rnd.shuffle(opts)
        lines = [f"{'ABC'[i]})  {o}" for i, o in enumerate(opts)]
        fs = min(fit(max(lines, key=len), 60, 900), 60)
        vf.append(f"drawbox=x=30:y=50:w=1020:h=300:color=black@0.45:t=fill:enable='between(t,{hold:.2f},{card_t:.2f})'")
        for i, ln in enumerate(lines):
            vf.append(f"drawtext=expansion=none:fontfile='{FONT}':text='{esc(ln)}':fontsize={fs}:fontcolor=white:"
                      f"x=90:y={80 + i * int(fs * 1.45)}:borderw=5:bordercolor=black:"
                      f"enable='between(t,{hold:.2f},{card_t:.2f})'")
    # end card: keep only the painting (cover every text line under it)
    vf.append(f"drawbox=x=0:y=1235:w=1080:h=685:color={BG}:t=fill:enable='gte(t,{card_t:.2f})'")
    parts.append(f"[vc]{','.join(vf)}[vo]")
    af = 'volume=3dB,alimiter=limit=0.95' if fmt == 'asmr' else 'anull'
    parts.append(f"[ac]{af}[ao]")
    cmd = ['ffmpeg', '-v', 'error', '-y', '-i', inp, '-filter_complex', ';'.join(parts), '-map', '[vo]', '-map', '[ao]',
           '-c:v', 'libx264', '-preset', 'medium', '-crf', '19', '-pix_fmt', 'yuv420p', '-r', '30',
           '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', out]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        print(r.stderr[-3000:]); raise SystemExit('ffmpeg failed')
    return round(out_len, 1), round(k, 2)


if __name__ == '__main__':
    a = sys.argv[1:]
    print(build(a[0], a[1], a[2], a[3], int(a[4]) if len(a) > 4 else 0))
