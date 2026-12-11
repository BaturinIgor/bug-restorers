#!/usr/bin/env python3
"""Six promo formats from one slowed CI recording (PromoClock scale S) of a painting's four levels.

    python3 tools/promo/formats.py RAW_DIR PAINTING OUT_DIR [--formats last,asmr,quiz,timelapse,fact,beforeafter]

RAW_DIR is a clone of a promo-raw-<run> branch (screen_1080.mp4[.part_*], events.jsonl, record_start.txt).
The video/event offset is found automatically by matching board activity to the logged bites.
Each format writes OUT_DIR/<painting>_<format>.json (edit.py spec) and .mp4 (mastered: loudness + limiter).
"""
import json, os, subprocess, sys, textwrap
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, '..', '..'))
sys.path.insert(0, HERE)
import cards, edit  # noqa: E402

GOLD = '0xF2C76B'
MASK = 'drawbox=x=0:y=0:w=1080:h=372:color=0x160e09@1:t=fill'
CROP_Y = 110
SPECIES = {'ant': 'Ant', 'longhorn': 'Longhorn', 'bee': 'Bee', 'ladybug': 'Ladybug', 'caterpillar': 'Caterpillar',
           'snail': 'Snail', 'spider': 'Spider', 'beetle': 'Beetle', 'dragonfly': 'Dragonfly', 'moth': 'Moth'}


def meta(pid):
    for p in json.load(open(os.path.join(ROOT, 'BugRestorers/Resources/paintings.json'))):
        if p['id'] == pid:
            return p
    raise SystemExit(f'unknown painting {pid}')


def load(raw):
    src = edit.source(raw)
    rec0 = float(open(os.path.join(raw, 'record_start.txt')).read().strip()) - 2.0
    ev = [json.loads(l) for l in open(os.path.join(raw, 'events.jsonl')) if l.strip()]
    scale = next((e.get('scale', 1) for e in ev if e['ev'] == 'start'), 1)
    for e in ev:
        e['rt'] = e['t'] - rec0
    return src, ev, float(scale)


def activity(src, a, dur):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-ss', f'{a:.2f}', '-t', f'{dur:.2f}', '-i', src, '-vf',
                          'fps=10,crop=1080:1100:0:400,scale=135:138,format=gray', '-f', 'rawvideo', '-'],
                         capture_output=True).stdout
    h = 138
    x = np.frombuffer(raw, np.uint8).reshape(-1, h, 135).astype(float)
    return np.abs(np.diff(x, axis=0)).max(axis=(1, 2)) > 40   # 10 fps: frame i covers a + i/10


def cuts(src, a, dur):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-ss', f'{a:.2f}', '-t', f'{dur:.2f}', '-i', src, '-vf',
                          'fps=10,crop=1080:1100:0:400,scale=54:55,format=gray', '-f', 'rawvideo', '-'],
                         capture_output=True).stdout
    x = np.frombuffer(raw, np.uint8).reshape(-1, 55, 54).astype(float)
    return np.abs(np.diff(x, axis=0)).mean(axis=(1, 2))


def marker_track(src):
    """Per-frame colour of the sync marker square (top-left, inside the masked band): 'm', 'c', 'y' or '-'."""
    cache = src + '.marker.txt'
    if os.path.exists(cache):
        return list(open(cache).read())
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', src, '-vf', 'crop=24:24:58:184,scale=1:1,format=rgb24',
                          '-f', 'rawvideo', '-'], capture_output=True).stdout
    px = np.frombuffer(raw, np.uint8).reshape(-1, 3).astype(int)
    out = []
    for r, g, b in px:
        if r > 200 and b > 200 and g < 90: out.append('m')
        elif g > 200 and b > 200 and r < 90: out.append('c')
        elif r > 200 and g > 200 and b < 90: out.append('y')
        else: out.append('-')
    open(cache, 'w').write(''.join(out))
    return out


def marker_sync(src, ev):
    """Video time of every level_start and move, from the marker: magenta runs = level starts, colour flips = taps."""
    tr = marker_track(src)
    fps = 30.0
    starts, taps = [], []
    prev = '-'
    for i, c in enumerate(tr):
        if c == 'm' and prev != 'm': starts.append(i / fps)
        if c in 'cy' and prev != c: taps.append(i / fps)
        prev = c
    ls = [e for e in ev if e['ev'] == 'level_start']
    mv = [e for e in ev if e['ev'] == 'move']
    if len(starts) != len(ls) or len(taps) != len(mv):
        print(f'  marker mismatch: {len(starts)}/{len(ls)} starts, {len(taps)}/{len(mv)} taps')
        return None
    vt = {}
    for e, t in zip(ls, starts): vt[f"{e['t']:.3f}"] = t
    for e, t in zip(mv, taps): vt[f"{e['t']:.3f}"] = t
    return vt


def hud(src, t):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-ss', f'{max(0, t):.2f}', '-i', src, '-frames:v', '1', '-vf',
                          'crop=1080:300:0:2000,scale=108:30,format=gray', '-f', 'rawvideo', '-'],
                         capture_output=True).stdout
    return np.frombuffer(raw, np.uint8).astype(float) if len(raw) == 108 * 30 else np.zeros(108 * 30)


def find_offset(src, ev, scale, lo=-80.0, hi=5.0):
    """Offset (video time = event time + offset) that best lines up board activity with the logged bites."""
    moves = [e for e in ev if e['ev'] == 'move' and e.get('cells')]
    t0 = moves[0]['rt'] + lo - 2; t1 = moves[min(len(moves) - 1, 40)]['rt'] + hi + 4
    t0 = max(0.0, t0)
    act = activity(src, t0, t1 - t0)
    best = (-1, 0.0)
    for off in np.arange(lo, hi, 0.1):
        pred = np.zeros_like(act, dtype=bool)
        for m in moves[:41]:
            s = int((m['rt'] + off + m['eat'][0] * scale - t0) * 10)
            e = int((m['rt'] + off + m['eat_done'] * scale - t0) * 10)
            if 0 <= s < len(pred):
                pred[s:max(s + 1, min(len(pred), e))] = True
        score = (act & pred).sum() / max(1, pred.sum()) - 0.5 * (pred & ~act).sum() / max(1, pred.sum())
        if score > best[0]:
            best = (score, float(off))
    return round(best[1], 2), best[0]


class Rec:
    def __init__(self, raw, pid):
        self.raw = raw
        self.src, ev, self.S = load(raw)
        self.pid = pid
        starts = [e for e in ev if e['ev'] == 'level_start' and e.get('painting') == pid]
        self.levels = [e['level'] for e in starts]
        # The recorder's clock drifts (frames are dropped while the screen is static), so each level gets its own
        # offset: a coarse global search, then a fine one on that level's bites only.
        self.vmap = marker_sync(self.src, ev)
        self.off, self.fit = (0.0, 1.0) if self.vmap else \
            find_offset(self.src, [e for e in ev if e.get('level') in self.levels], self.S)
        # Per level: the level screen appearing is a hard cut on the board. The recorder loses time only while the
        # screen is static, so each level's cut lies at most (logged gap) after the previous level's cut: take the
        # latest such cut. The first level is anchored on its bites.
        if self.vmap:
            for e in ev:
                e['vt'] = self.vmap.get(f"{e['t']:.3f}")
            # events without a marker (select, won...) take their level's offset from the nearest synced event
            for lv in self.levels:
                anchor = next(e for e in ev if e['ev'] == 'level_start' and e.get('level') == lv)
                self.loff = getattr(self, 'loff', {}); self.loff[lv] = anchor['vt'] - anchor['rt']
            for e in ev:
                if e['vt'] is None:
                    e['vt'] = e['rt'] + self.loff.get(e.get('level'), self.off)
            self.ev = ev
            self.start = {e['level']: e['vt'] for e in starts}
            return
        if self.fit >= 0.8:
            # Good global fit: the clock did not drift here; only refine each level within +-1.5 s.
            self.loff = {lv: find_offset(self.src, [e for e in ev if e.get('level') == lv], self.S,
                                         self.off - 1.5, self.off + 1.5)[0] for lv in self.levels}
            for e in ev:
                e['vt'] = e['rt'] + self.loff.get(e.get('level'), self.off)
            self.ev = ev
            self.start = {e['level']: e['vt'] for e in starts}
            return
        mv0 = [e for e in ev if e['ev'] == 'move' and e.get('level') in self.levels]
        self.ev_mid = mv0[len(mv0) // 2]['rt'] + self.off + 0.3   # surely a game frame (a bite in progress)
        self.loff = {}
        prev = None
        for lv in self.levels:
            lvev = [e for e in ev if e.get('level') == lv]
            ls = next(e['rt'] for e in lvev if e['ev'] == 'level_start')
            a = max(0.0, ls - 75); d = cuts(self.src, a, 105)
            cands = sorted({round(a + i / 10 - ls, 1) for i in np.argsort(-d)[:10] if d[i] > 40})
            if prev is None:
                # First level: the earliest cut after which the game HUD (bug bar at the bottom) is on screen.
                ref = hud(self.src, self.ev_mid)
                ok = [c for c in cands if np.abs(hud(self.src, ls + c + 0.8) - ref).mean() < 30]
                pick = min(ok) if ok else self.off
            else:
                pls, pv = prev
                ok = [c for c in cands if ls + c <= pv + (ls - pls) + 0.6 and ls + c > pv + 5]
                pick = max(ok) if ok else self.off
            self.loff[lv] = pick
            prev = (ls, ls + pick)
        for e in ev:
            e['vt'] = e['rt'] + self.loff.get(e.get('level'), self.off)
        self.ev = ev
        self.start = {e['level']: e['vt'] for e in starts}

    def moves(self, lv):
        return [e for e in self.ev if e['ev'] == 'move' and e.get('level') == lv and e.get('cells')]

    def won(self, lv):
        return any(e['ev'] == 'won' and e.get('level') == lv for e in self.ev)


def seg(a, b, speed, texts=(), **kw):
    d = dict(a=a, b=b, speed=speed, crop_y=CROP_Y, vf=MASK, texts=list(texts))
    d.update(kw)
    return d


def label(t):
    return {'text': t, 'from': 0, 'to': -0.001, 'y': 295, 'size': 56, 'box': False, 'color': GOLD, 'fade': 0.001}


def play_level(r, lv, active, idle, texts=(), tail_final=0.75, first_pad=0.6, **kw):
    """Segments for one level: bites at `active` speed, waiting between moves at `idle` speed."""
    S = r.S; out = []; dur = 0.0
    mv = r.moves(lv)
    cur = max(mv[0]['vt'] - 1.6 - first_pad * S, r.start[lv] + 1.9)
    for m in mv:
        a = m['vt'] - 1.6
        if (a - cur) / idle < 0.1:   # too short to show at idle speed: fold it into the bite
            a = cur
        if a - cur > 0.05:
            out.append(seg(cur, a, idle, texts, **kw)); dur += (a - cur) / idle
        b = m['vt'] + m['eat_done'] * S + (tail_final if m.get('final') else 0.35) * S
        out.append(seg(a, b, active, texts, **kw)); dur += (b - a) / active
        cur = b
    return out, dur


def fit(segs, target, cap):
    """Speed the video segments up (at most `cap` times) so their total length is about `target` seconds."""
    d = sum((g['b'] - g['a']) / g['speed'] for g in segs if 'file' not in g)
    f = min(cap, d / target) if d > target else 1.0
    for g in segs:
        if 'file' not in g:
            g['speed'] *= f
    return segs, d / f


def card(kind, pid, out_dir, *args, texts=(), stingers=()):
    path = os.path.join(out_dir, f'_{pid}_{kind}_{"_".join(map(str, args))}.mp4')
    if not os.path.exists(path):
        if kind == 'map':
            cards.map_clip(pid, args[0], path, args[1])
        else:
            cards.full_clip(pid, path, args[0])
    return {'file': path, 'texts': list(texts), 'stingers': [list(s) for s in stingers]}


def end_card(m, pid, out_dir, line2, line3, sec=3.4):
    title = f"{m['titleEn']}  -  {m['author']}, {m['year']}"
    tsize = 54 if len(title) <= 34 else max(36, int(54 * 34 / len(title)))
    return card('full', pid, out_dir, sec, stingers=[('fanfare', 0.0, 0.8)], texts=[
        {'text': title, 'from': 0.2, 'to': -0.01, 'y': 1255, 'size': tsize, 'box': False, 'font': 'title'},
        {'text': line2, 'from': 0.5, 'to': -0.01, 'y': 1330, 'size': 62},
        {'text': line3, 'from': 0.8, 'to': -0.01, 'y': 1412, 'size': 50, 'box': False, 'color': GOLD},
        {'text': 'Bug Restorers  -  free on iPhone & iPad', 'from': 1.2, 'to': -0.01, 'y': 1490, 'size': 44,
         'box': False}])


def spec(r, segs, gtexts=(), music=0.24):
    return dict(offset=r.off, level_offsets=r.loff, vt_map=r.vmap or {}, time_scale=r.S, music_volume=music, segments=segs, global_texts=list(gtexts))


# ---------- the six formats ----------

def f_last(r, m, od):
    lv = r.levels[-1]; S = r.S
    gp, d = play_level(r, lv, S, 6 * S)
    gp, d = fit(gp, 15.5, 1.6)
    c = card('map', r.pid, od, 3, 1.8, stingers=[('sparkle', 0.05, 0.6)])
    return spec(r, [c] + gp + [end_card(m, r.pid, od, 'Did you get it in time?', 'Tell us in the comments')], [
        {'text': "Name this painting\nbefore the bugs finish", 'from': 0, 'to': 4.6, 'y': 215, 'size': 72, 'fade': 0.01},
        {'text': 'LAST PIECE', 'from': 4.6, 'to': 1.8 + d, 'y': 295, 'size': 56, 'box': False, 'color': GOLD,
         'fade': 0.01}])


def f_asmr(r, m, od):
    S = r.S
    allm = sorted((mv for lv in r.levels for mv in r.moves(lv)), key=lambda x: -x['cells'])[:4]
    allm.sort(key=lambda x: x['vt'])
    zoom = [135, 380, 810, 1440]  # source px (before crop): board fills the frame
    segs = []
    for mv in allm:
        a = max(mv['vt'] - 0.15 * S, r.start[mv['level']] + 1.9); b = mv['vt'] + mv['eat_done'] * S + 0.3 * S
        segs.append(dict(a=a, b=b, speed=S * 0.85, zoom=zoom, texts=[]))
    return spec(r, segs + [end_card(m, r.pid, od, 'Which bite was the best?', 'Sound on for the crunch')], [
        {'text': 'SOUND ON', 'from': 0, 'to': 2.5, 'y': 170, 'size': 64, 'box': False, 'color': GOLD, 'fade': 0.01},
        {'text': 'the most satisfying bites', 'from': 0, 'to': 2.5, 'y': 250, 'size': 52, 'box': False,
         'fade': 0.01}], music=0.12)


def f_quiz(r, m, od):
    S = r.S
    cands = [(mv, lv) for lv in r.levels for i, mv in enumerate(r.moves(lv)) if i > 0]
    mv, lv = max(cands, key=lambda x: x[0]['cells'])
    sel = mv['vt'] - 0.45 * S
    frz = sel - 0.25
    name = SPECIES.get(mv['species'], mv['species'].title())
    q = [{'text': "Which bug clears\nthe most?", 'from': 0, 'to': -0.001, 'y': 140, 'size': 64, 'box': False,
          'fade': 0.01}]
    cd = [dict(seg(frz, frz + 0.1, 1, q + [{'text': n, 'from': 0, 'to': -0.001, 'y': 1450, 'size': 150,
                                                         'box': False, 'color': GOLD, 'fade': 0.001}]), sfx=False, hold=1.0)
          for n in ('3', '2', '1')]
    lead = dict(seg(frz - 0.6 * S, frz, S, q), sfx=False)
    b = mv['vt'] + mv['eat_done'] * S + 0.5 * S
    ans = seg(sel, b, S, [{'text': f'{name}! {mv["cells"]} cells', 'from': 0.15, 'to': -0.001, 'y': 160,
                          'size': 76, 'box': False, 'color': GOLD, 'fade': 0.05}])
    return spec(r, [lead] + cd + [ans, end_card(m, r.pid, od, 'Did you guess right?', 'Comment your pick')])


def f_timelapse(r, m, od):
    S = r.S
    segs = []
    for i, lv in enumerate(r.levels):
        gp, d = play_level(r, lv, 3.2 * S, 12 * S, first_pad=0.2, tail_final=0.5)
        segs += gp
        if i < 3:
            segs.append(card('map', r.pid, od, i + 1, 0.6, stingers=[('sparkle', 0.05, 0.6)]))
    fit(segs, 12.5, 4.0)
    return spec(r, segs + [end_card(m, r.pid, od, 'Restored by hungry bugs', 'Which painting next?')], [
        {'text': f"Restoring\n{m['titleEn']}\nin 15 seconds", 'from': 0, 'to': 3.0, 'y': 140, 'size': 62,
         'box': False, 'fade': 0.01}])


def f_fact(r, m, od):
    S = r.S
    fact = textwrap.fill(m['factEn'], 26)
    lines = fact.count('\n') + 1
    segs = []; t = 0.0
    for lv in r.levels[2:]:
        gp, d = play_level(r, lv, 2.0 * S, 8 * S)
        segs += gp
    segs, t = fit(segs, 15.5, 3.0)
    return spec(r, segs + [end_card(m, r.pid, od, 'Did you know that?', 'Guess the painting first next time')], [
        {'text': 'Did you know?', 'from': 0, 'to': t, 'y': 120, 'size': 58, 'box': False, 'color': GOLD, 'fade': 0.01},
        {'text': fact, 'from': 0, 'to': t, 'y': 200, 'size': 46 if lines <= 3 else 40, 'box': False, 'fade': 0.01}])


def f_beforeafter(r, m, od):
    S = r.S; lv = r.levels[-1]
    mv = r.moves(lv)
    t0 = r.start[lv] + 2.0
    before = dict(seg(t0, t0 + 0.1, 1, [{'text': 'BEFORE', 'from': 0, 'to': -0.001, 'y': 230, 'size': 90,
                                                      'box': False, 'fade': 0.001}]), sfx=False, hold=1.3)
    gp, d = play_level(r, lv, 6 * S, 20 * S, first_pad=0.1, tail_final=0.4)
    after = card('full', r.pid, od, 2.6, stingers=[('fanfare', 0.0, 0.8)], texts=[
        {'text': 'AFTER', 'from': 0, 'to': -0.01, 'y': 120, 'size': 90, 'box': False, 'fade': 0.001},
        {'text': m['titleEn'], 'from': 0.3, 'to': -0.01, 'y': 1270, 'size': 56, 'box': False, 'font': 'title'},
        {'text': 'Bug Restorers  -  free on iPhone & iPad', 'from': 0.6, 'to': -0.01, 'y': 1360, 'size': 44,
         'box': False}])
    return spec(r, [before] + gp + [after], music=0.2)


FORMATS = {'last': f_last, 'asmr': f_asmr, 'quiz': f_quiz, 'timelapse': f_timelapse, 'fact': f_fact,
           'beforeafter': f_beforeafter}


def master(raw_mp4, out):
    tmp = out + '.wav'
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', raw_mp4, '-vn', '-ar', '48000', tmp], check=True)
    r = subprocess.run(['ffmpeg', '-hide_banner', '-i', tmp, '-af', 'loudnorm=I=-14:TP=-1.5:print_format=json',
                        '-f', 'null', '-'], capture_output=True, text=True).stderr
    j = json.loads(r[r.rindex('{'):r.rindex('}') + 1])
    af = (f"loudnorm=I=-14:TP=-1.5:measured_I={j['input_i']}:measured_TP={j['input_tp']}:"
          f"measured_LRA={j['input_lra']}:measured_thresh={j['input_thresh']}:offset={j['target_offset']}:"
          "linear=true,alimiter=limit=0.6:level=false:attack=1:release=50,lowpass=f=16000")
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', tmp, '-af', af, '-ar', '48000', tmp + '2.wav'], check=True)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', raw_mp4, '-i', tmp + '2.wav', '-map', '0:v', '-map', '1:a',
                    '-c:v', 'copy', '-c:a', 'aac', '-b:a', '192k', '-movflags', '+faststart', out], check=True)
    for f in (tmp, tmp + '2.wav'):
        os.remove(f)


def main():
    raw, pid, od = sys.argv[1:4]
    fm = sys.argv[sys.argv.index('--formats') + 1].split(',') if '--formats' in sys.argv else list(FORMATS)
    os.makedirs(od, exist_ok=True)
    r = Rec(raw, pid)
    print(f'{pid}: offset {r.off} (fit {r.fit:.2f}), per level {r.loff}, scale {r.S}')
    if len(r.levels) < 4 or not all(r.won(lv) for lv in r.levels):
        print('  warning: not all four levels won')
    m = meta(pid)
    for f in fm:
        sp = FORMATS[f](r, m, od)
        base = os.path.join(od, f'{pid}_{f}')
        json.dump(sp, open(base + '.json', 'w'), indent=1)
        edit.main(raw, base + '.json', base + '_raw.mp4')
        master(base + '_raw.mp4', base + '.mp4')
        os.remove(base + '_raw.mp4')
        dur = float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0',
                                    base + '.mp4'], capture_output=True, text=True).stdout)
        print(f'  {f}: {dur:.1f} s')


if __name__ == '__main__':
    main()
