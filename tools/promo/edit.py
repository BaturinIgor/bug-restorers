#!/usr/bin/env python3
"""Cuts a promo short (1080x1920, 30 fps) from a CI `promo` recording (branch promo-raw).

    python3 tools/promo/edit.py RAW_DIR SPEC.json OUT.mp4

RAW_DIR: screen_1080.mp4 (or its .part_* pieces), events.jsonl, record_start.txt.
SPEC: {"offset": -14.05,               # event wall-clock -> video time (check with scene cuts)
       "segments": [{"a": 75.3, "b": 81.8, "speed": 2.0, "crop_y": 200, "sfx": true,
                     "texts": [{"text": "...", "from": 0, "to": 2.8, "y": 340, "size": 76, "font": "title"}]}],
       "music_volume": 0.22}
Text times are seconds of the OUTPUT segment; negative = from the segment end. Sounds are the game's own
synthesized SFX (sfx.py) laid on the logged moves that fall inside a segment, plus the game's main music
(YannZ "Indie Meditations", CC BY 4.0 - credit in the caption).
"""
import json, os, subprocess, sys, wave, glob
import numpy as np
sys.path.insert(0, os.path.dirname(__file__))
import sfx

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
FONTS = {'body': os.path.join(ROOT, 'BugRestorers/Resources/Fonts/Nunito-Black.ttf'),
         'title': os.path.join(ROOT, 'BugRestorers/Resources/Fonts/YesevaOne-Regular.ttf')}
MUSIC = os.path.join(ROOT, 'BugRestorers/Resources/Audio/music_main.m4a')
W, H, FPS = 1080, 1920, 30


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode:
        print(r.stderr[-3000:]); raise SystemExit('ffmpeg failed')
    return r.stdout


def source(raw):
    p = os.path.join(raw, 'screen_1080.mp4')
    if not os.path.exists(p):
        with open(p, 'wb') as o:
            for q in sorted(glob.glob(p + '.part_*')):
                o.write(open(q, 'rb').read())
    return p


def esc(s):
    return s.replace('\\', '\\\\').replace(':', '\\:').replace("'", "’").replace('%', '\\%')


def drawtext(t, seg_start, seg_dur):
    t0 = t.get('from', 0); t1 = t.get('to', seg_dur)
    t0 = seg_start + (t0 if t0 >= 0 else seg_dur + t0)
    t1 = seg_start + (t1 if t1 >= 0 else seg_dur + t1)
    size = t.get('size', 72); font = FONTS[t.get('font', 'body')]
    fade = t.get('fade', 0.12)
    out = []
    for i, line in enumerate(t['text'].split('\n')):
        y = t['y'] + i * int(size * 1.22)
        alpha = f"if(lt(t,{t0}+{fade}),(t-{t0})/{fade},if(gt(t,{t1}-{fade}),({t1}-t)/{fade},1))"
        f = (f"drawtext=fontfile='{font}':text='{esc(line)}':fontsize={size}:fontcolor={t.get('color', 'white')}:"
             f"x=(w-text_w)/2:y={y}:enable='between(t,{t0:.3f},{t1:.3f})':alpha='{alpha}':"
             f"borderw={t.get('border', 7)}:bordercolor=black@0.9")
        if t.get('box', True):
            f += f":box=1:boxcolor={t.get('boxcolor', 'black@0.5')}:boxborderw={t.get('pad', 20)}"
        out.append(f)
    return out


def main(raw, spec_path, out):
    spec = json.load(open(spec_path))
    src = source(raw)
    rec0 = float(open(os.path.join(raw, 'record_start.txt')).read().strip()) - 2.0
    off = spec.get('offset', 0.0)
    ev = [json.loads(l) for l in open(os.path.join(raw, 'events.jsonl')) if l.strip()]
    lo = {int(k): v for k, v in spec.get('level_offsets', {}).items()}   # the recorder's clock drifts per level
    vmap = spec.get('vt_map', {})   # exact video times from the recording's sync marker (formats.py)
    for e in ev:
        e['vt'] = vmap.get(f"{e['t']:.3f}", e['t'] - rec0 + lo.get(e.get('level'), off))
    moves = [e for e in ev if e['ev'] == 'move']
    TS = spec.get('time_scale', 1.0)  # PromoClock scale of the recording (eat offsets are in game time)

    tmp = os.path.splitext(out)[0] + '_parts'; os.makedirs(tmp, exist_ok=True)
    files, timeline, t = [], [], 0.0
    for k, s in enumerate(spec['segments']):
        f = os.path.join(tmp, f'{k:02d}.mp4')
        extra = s.get('vf', '')
        if 'file' in s:
            run(['ffmpeg', '-v', 'error', '-y', '-i', s['file'], '-an', '-vf', f'fps={FPS},scale={W}:{H},setsar=1',
                 '-c:v', 'libx264', '-preset', 'medium', '-crf', '14', '-pix_fmt', 'yuv420p', f])
            dur = float(run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f]))
            timeline.append(dict(s, a=0, b=0, start=t, dur=dur, sfx=False))
            files.append(f); t += dur
            continue
        hold = s.get('hold')
        vf = ((f"trim=end_frame=1,setpts=PTS-STARTPTS,tpad=stop_mode=clone:stop_duration={hold},fps={FPS}," if hold
               else f"setpts=(PTS-STARTPTS)/{s.get('speed', 1)},fps={FPS},")
              + (f"crop={s['zoom'][2]}:{s['zoom'][3]}:{s['zoom'][0]}:{s['zoom'][1]},scale={W}:{H}:flags=lanczos,"
                 if 'zoom' in s else f"crop={W}:{H}:0:{s.get('crop_y', 200)},")
              + "setsar=1" + (',' + extra if extra else ''))
        run(['ffmpeg', '-v', 'error', '-y', '-ss', f"{s['a']:.3f}", '-t', f"{(0.1 if hold else s['b'] - s['a']):.3f}", '-i', src, '-vf', vf,
             *(['-t', f'{hold:.3f}'] if hold else []), '-an', '-c:v', 'libx264', '-preset', 'medium',
             '-crf', '14', '-pix_fmt', 'yuv420p', f])
        dur = float(run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f]))
        timeline.append(dict(s, start=t, dur=dur))
        files.append(f); t += dur
    total = t
    lst = os.path.join(tmp, 'list.txt')
    open(lst, 'w').write(''.join(f"file '{os.path.abspath(f)}'\n" for f in files))
    joined = os.path.join(tmp, 'joined.mp4')
    run(['ffmpeg', '-v', 'error', '-y', '-f', 'concat', '-safe', '0', '-i', lst, '-c', 'copy', joined])

    # Game SFX on the moves inside each segment.
    sr = sfx.SR
    mix = np.zeros(int((total + 2) * sr))

    def put(x, at, vol):
        i = int(at * sr)
        if 0 <= i < len(mix):
            j = min(len(mix), i + len(x)); mix[i:j] += x[:j - i] * vol
    wh, ch, sp = sfx.whoosh(), sfx.chomp(), sfx.sparkle()
    crunch = [sfx.crunch(i) for i in range(16)]
    for seg in timeline:
        speed = seg.get('speed', 1)
        def at(vt): return seg['start'] + (vt - seg['a']) / speed
        if seg.get('sfx', True):
            for m in moves:
                if not (seg['a'] - 0.3 <= m['vt'] <= seg['b']):
                    continue
                put(wh, at(m['vt']), 0.22)
                for i, e in enumerate(m.get('eat', [])):
                    tt = at(m['vt'] + e * TS)
                    if tt > seg['start'] + seg['dur']: break
                    put(crunch[min(i, 15)], tt, 0.55)
                    if i % 2 == 0: put(ch, tt, 0.28)
                    if i % 3 == 2: put(sp, tt, 0.18)
                if m.get('final'):
                    tt = at(m['vt'] + m.get('eat_done', 1.0) * TS)
                    if tt < seg['start'] + seg['dur']: put(sfx.win(), tt, 0.6)
        for name, rel, vol in seg.get('stingers', []):
            put(getattr(sfx, name)(), seg['start'] + rel, vol)
    pk = max(1e-3, float(np.max(np.abs(mix))))
    pcm = (mix[:int((total + 0.05) * sr)] / pk * 0.9 * 32767).astype(np.int16)
    sfx_wav = os.path.join(tmp, 'sfx.wav')
    with wave.open(sfx_wav, 'wb') as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(pcm.tobytes())

    filters = []
    for seg in timeline:
        for d in seg.get('draw', []):
            filters.append(d)
        for tx in seg.get('texts', []):
            filters += drawtext(tx, seg['start'], seg['dur'])
    for tx in spec.get('global_texts', []):
        filters += drawtext(tx, 0, total)
    vf = ','.join(filters) if filters else 'null'
    mv = spec.get('music_volume', 0.22)
    run(['ffmpeg', '-v', 'error', '-y', '-i', joined, '-i', sfx_wav, '-stream_loop', '-1', '-i', MUSIC,
         '-filter_complex',
         f"[0:v]{vf}[v];[2:a]volume={mv},afade=t=in:d=0.2,afade=t=out:st={total - 0.6:.2f}:d=0.6[m];"
         f"[1:a][m]amix=inputs=2:duration=first:normalize=0,loudnorm=I=-14:TP=-1.5:LRA=11[a]",
         '-map', '[v]', '-map', '[a]', '-c:v', 'libx264', '-preset', 'slow', '-crf', '17', '-pix_fmt', 'yuv420p',
         '-r', str(FPS), '-c:a', 'aac', '-b:a', '192k', '-ar', '48000', '-movflags', '+faststart', '-t', f'{total:.3f}', out])
    json.dump([{k: v for k, v in s.items() if k not in ('texts', 'draw')} for s in timeline],
              open(out + '.timeline.json', 'w'), indent=1)
    print(f'{out}: {total:.2f} s')


if __name__ == '__main__':
    main(*sys.argv[1:4])
