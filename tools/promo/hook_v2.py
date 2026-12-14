#!/usr/bin/env python3
"""Hook v2: re-cut a finished promo short so the first second stops the scroll.

    python3 tools/promo/hook_v2.py IN.mp4 OUT.mp4 FORMAT "Painting title"

Changes (Dec 14 2026, after the first 2.5 days: viewers left at 0:01, avg view 2.3 s):
- 'last' loses its 1.8 s static map card, so the video opens on gameplay;
- a big hook line sits on the top band from frame 0 (old small title hidden under it);
- a 0.5 s punch-in zoom gives motion on the very first frames;
- the end-card line "free on iPhone & iPad" is replaced with "free on iPhone" (v1 is iPhone-only).
"""
import os, subprocess, sys

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
FONT = os.path.join(ROOT, 'BugRestorers/Resources/Fonts/Nunito-Black.ttf')
BG = '0x160D07'
GOLD = '0xF2C76B'

HOOKS = {
    'last': ("GUESS THE PAINTING", "before the bugs finish"),
    'asmr': ("TURN SOUND ON", "bugs eating a masterpiece"),
    'quiz': ("WHICH BUG WINS?", "comment before the answer"),
    'timelapse': ("BUGS RESTORE", "{title} in 15 s"),
    'beforeafter': ("BUGS ATE THIS", "painting clean. Wait for it"),
    'fact': ("GUESS THE PAINTING", "then read the fact"),
}
SKIP = {'last': 1.8}
# (end-card CTA line y, seconds before the end when it is on screen)
CTA = {'beforeafter': (1360, 2.0)}
CTA_DEFAULT = (1490, 2.2)


def esc(s):
    return s.replace('\\', '\\\\').replace(':', '\\:').replace("'", "’").replace('%', '\\%')


def dur(p):
    return float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', p],
                                capture_output=True, text=True).stdout)


def fit(text, base, maxw=1000):
    # Nunito Black is ~0.62 em per char in caps, ~0.55 in lower case
    k = 0.64 if text.isupper() else 0.54
    return int(min(base, maxw / (k * max(1, len(text)))))


def build(inp, out, fmt, title):
    skip = SKIP.get(fmt, 0.0)
    d = dur(inp) - skip
    h1, h2 = HOOKS[fmt]
    h2 = h2.format(title=title)
    hold = min(3.2, d - 4)
    s1, s2 = fit(h1, 118), fit(h2, 64)
    cy, back = CTA.get(fmt, CTA_DEFAULT)
    vf = [
        # punch-in: 1.14x -> 1.0x over the first 0.5 s
        "scale=w='trunc(1080*(1+0.14*max(0,1-t/0.5))/2)*2':h='trunc(1920*(1+0.14*max(0,1-t/0.5))/2)*2':eval=frame",
        "crop=1080:1920:(iw-1080)/2:(ih-1920)/2",
        f"drawbox=x=0:y=0:w=1080:h=400:color={BG}:t=fill:enable='lt(t,{hold})'",
        f"drawtext=fontfile='{FONT}':text='{esc(h1)}':fontsize={s1}:fontcolor={GOLD}:x=(w-text_w)/2:y=95:"
        f"borderw=8:bordercolor=black:enable='lt(t,{hold})'",
        f"drawtext=fontfile='{FONT}':text='{esc(h2)}':fontsize={s2}:fontcolor=white:x=(w-text_w)/2:"
        f"y={95 + int(s1 * 1.15)}:borderw=6:bordercolor=black:enable='lt(t,{hold})'",
        f"drawbox=x=0:y={cy - 14}:w=1080:h=78:color={BG}:t=fill:enable='gt(t,{d - back:.2f})'",
        f"drawtext=fontfile='{FONT}':text='Bug Restorers  -  free on iPhone':fontsize=44:fontcolor=white:"
        f"x=(w-text_w)/2:y={cy}:borderw=7:bordercolor=black@0.9:enable='gt(t,{d - back:.2f})'",
    ]
    cmd = ['ffmpeg', '-v', 'error', '-y', '-ss', f'{skip}', '-i', inp, '-vf', ','.join(vf),
           '-c:v', 'libx264', '-preset', 'medium', '-crf', '19', '-pix_fmt', 'yuv420p', '-r', '30',
           '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', out]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        print(r.stderr[-2000:]); raise SystemExit('ffmpeg failed')


if __name__ == '__main__':
    build(*sys.argv[1:5])
