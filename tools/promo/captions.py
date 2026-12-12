#!/usr/bin/env python3
"""captions.csv for a folder of promo videos named <painting>_<format>.mp4.   python3 captions.py DIR"""
import csv, glob, json, os, subprocess, sys
ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
meta = {p['id']: p for p in json.load(open(os.path.join(ROOT, 'BugRestorers/Resources/paintings.json')))}
CAP = {
    'last': ("Name it before the bugs finish 🎨🐛", "Name this painting before the bugs finish 🎨"),
    'asmr': ("The crunchiest restoration you'll hear today 🔊🐛", "Most satisfying painting restoration 🔊"),
    'quiz': ("Which bug would you pick? 🐞🐝🐜", "Which bug clears the most? 🧠"),
    'timelapse': ("{t} restored by hungry bugs in 15 seconds ✨", "Restoring {t} in 15 seconds ✨"),
    'fact': ("{f} 🎨", "Did you know this about {t}? 🎨"),
    'beforeafter': ("Before ➡️ after 🐛✨", "Before and after: {t} ✨"),
}
TAGS = {'last': '#guessthepainting #arttok #cozygames #puzzlegame #art',
        'asmr': '#oddlysatisfying #asmr #satisfying #cozygames #arttok',
        'quiz': '#puzzle #braintest #cozygames #arttok #puzzlegame',
        'timelapse': '#satisfying #restoration #arttok #cozygames #timelapse',
        'fact': '#arthistory #arttok #didyouknow #cozygames #art',
        'beforeafter': '#beforeandafter #satisfying #oddlysatisfying #arttok #cozygames'}
d = sys.argv[1]
rows = []
for f in sorted(glob.glob(os.path.join(d, '*.mp4'))):
    b = os.path.basename(f)[:-4]
    k = next((x for x in CAP if b.endswith('_' + x)), None)
    if not k:
        continue
    m = meta[b[:-len(k) - 1]]
    dur = float(subprocess.run(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', f],
                               capture_output=True, text=True).stdout)
    c, yt = CAP[k]
    rows.append(dict(file=os.path.basename(f), painting=m['titleEn'], format=k, seconds=round(dur, 1),
                     caption=c.format(t=m['titleEn'], f=m['factEn']) + ' | Bug Restorers, cozy art puzzle',
                     hashtags=TAGS[k], youtube_title=yt.format(t=m['titleEn']) + ' #shorts',
                     pinned_comment='Bug Restorers is free on iPhone & iPad, link in bio 🐛',
                     music_credit='Music: YannZ, CC BY 4.0'))
with open(os.path.join(d, 'captions.csv'), 'w', newline='') as o:
    w = csv.DictWriter(o, fieldnames=list(rows[0])); w.writeheader(); w.writerows(rows)
print(len(rows), 'rows')
