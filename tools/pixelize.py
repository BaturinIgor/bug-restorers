#!/usr/bin/env python3
"""Pixelize a real painting image into a paintings.json entry (20x20, palette <= 16;
"Masterpiece of the week" ids masterpiece_1..4 are 30x30).

    python3 -I tools/pixelize.py --image /tmp/dl/starry.jpg --id starry_night
    python3 -I tools/pixelize.py --dir /tmp/dl            # every <id>.jpg/.png in the folder
    python3 -I tools/pixelize.py --download /tmp/fresh_empty_dir   # try Wikimedia Commons, then pixelize
    python3 -I tools/pixelize.py --list                  # write tools/paintings_to_download.txt (129 files)

Steps: centre-crop to square (keeps the middle of the painting), box-downsample to 20x20,
saturation x1.15, contrast x1.05, median-cut quantization to <= 16 colours.
Metadata comes from painting_meta.py; the entry replaces the one with the same id and gets
"placeholder": false. Requires Pillow. Run with `python3 -I` when reading downloaded files.

Note: on the original build machine upload.wikimedia.org was blocked by the network proxy,
so every entry in paintings.json is still a procedural placeholder.
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from painting_meta import PAINTINGS, MASTERPIECES, MASTERPIECE_HALL, MASTERPIECE_SIZE, meta_dict  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(HERE), 'BugRestorers', 'Resources', 'paintings.json')
N = 20
META = {row[0]: row for row in PAINTINGS + MASTERPIECES}


def pixelize(path, size=N, colors=16, saturation=1.15, contrast=1.05):
    from PIL import Image, ImageEnhance
    im = Image.open(path).convert('RGB')
    w, h = im.size
    s = min(w, h)
    im = im.crop(((w - s) // 2, (h - s) // 2, (w - s) // 2 + s, (h - s) // 2 + s))
    im = im.resize((size, size), Image.BOX)
    im = ImageEnhance.Color(im).enhance(saturation)
    im = ImageEnhance.Contrast(im).enhance(contrast)
    q = im.quantize(colors=colors, method=Image.Quantize.MEDIANCUT)
    raw = q.getpalette()[:3 * colors]
    idx = list(q.getdata())
    used = sorted(set(idx), key=lambda i: -idx.count(i))
    remap = {old: new for new, old in enumerate(used)}
    palette = ['#%02X%02X%02X' % tuple(raw[3 * i:3 * i + 3]) for i in used]
    return palette, [remap[i] for i in idx]


def size_for(pid):
    return MASTERPIECE_SIZE if META[pid][6] == MASTERPIECE_HALL else N


def entry_for(pid, path):
    n = size_for(pid)
    palette, pixels = pixelize(path, size=n)
    e = meta_dict(META[pid])
    e.update({'width': n, 'height': n, 'palette': palette, 'pixels': pixels, 'placeholder': False})
    return e


def merge(entries_new):
    with open(OUT, encoding='utf-8') as f:
        cur = json.load(f)
    byid = {e['id']: e for e in entries_new}
    out = [byid.get(e['id'], e) for e in cur]
    known = {e['id'] for e in cur}
    out += [e for e in entries_new if e['id'] not in known]  # ids missing from the file are appended
    rows = ['  ' + json.dumps(e, ensure_ascii=False, separators=(',', ':')) for e in out]
    with open(OUT, 'w', encoding='utf-8') as f:
        f.write('[\n' + ',\n'.join(rows) + '\n]\n')
    print('updated %d entries in %s' % (len(entries_new), OUT))


def download(dest, only=None, force_search=False):
    """Fetch 400px thumbnails via Special:FilePath into an EMPTY directory. Returns {id: path}."""
    os.makedirs(dest, exist_ok=True)
    if os.listdir(dest):
        raise SystemExit('download dir must be empty: %s' % dest)
    got = {}
    for row in PAINTINGS + MASTERPIECES:
        pid, wiki = row[0], row[-1]
        if only and pid not in only:
            continue
        url = commons_url(wiki, 1280)
        if force_search:
            url = commons_search(META[pid], pid) or url
        path = os.path.join(dest, pid + '.img')
        for attempt in range(5):
            if attempt >= 1 and url.startswith('https://commons.wikimedia.org/wiki/Special:FilePath'):
                # file name moved or the thumbnail failed: search Commons by title + author
                found = commons_search(META[pid], pid)
                if found:
                    url = found
                else:
                    print('skip %s: not found on Commons' % pid); break
            try:
                req = urllib.request.Request(url, headers={
                    'User-Agent': 'BugRestorersArtFetcher/1.0 (https://baturinigor.github.io/bug-restorers/)'})
                with urllib.request.urlopen(req, timeout=60) as r, open(path, 'wb') as f:
                    f.write(r.read())
                got[pid] = path
                break
            except Exception as ex:  # network blocked, missing file, rate limit
                if '429' in str(ex) and attempt < 4:
                    time.sleep(10 * (attempt + 1)); continue
                if ('404' in str(ex) or '422' in str(ex)) and attempt == 0:
                    continue   # -> search
                print('skip %s: %s' % (pid, ex)); break
        time.sleep(1.0)
    return got


UA = {'User-Agent': 'BugRestorersArtFetcher/1.0 (https://baturinigor.github.io/bug-restorers/)'}


# Search words for files whose plain title + author finds a museum photo, a label or nothing.
QUERY_OVERRIDE = {
    'golden_autumn': 'Levitan Golden Autumn 1895 painting',
    'siberian_crane': 'Mansur Siberian crane Jahangir painting',
    'durer_self_portrait': 'Albrecht Durer Selbstbildnis im Pelzrock 1500',
    'ardabil_carpet': 'Ardabil Carpet Victoria Albert',
    'mansur_zebra': 'Mansur zebra 1621 painting',
    'thousand_li': 'Wang Ximeng Thousand Li Rivers Mountains',
}
# Photos of galleries, labels or installations instead of the artwork itself.
BAD_WORDS = ('exhibition', 'installation', 'label', 'visitor', 'wall', 'room', 'interior', 'sign', 'plaque', 'museum view')


def commons_search(row, pid=None):
    """Best Commons file for a META row (title + author): thumbnail URL (>= 900 px tall for long scrolls) or None."""
    title, author = row[1], row[3] if len(row) > 3 else ''
    q = QUERY_OVERRIDE.get(pid) or '%s %s' % (title, author.split(',')[0])
    params = urllib.parse.urlencode({
        'action': 'query', 'format': 'json', 'generator': 'search', 'gsrnamespace': 6, 'gsrlimit': 8,
        'gsrsearch': q + ' filetype:bitmap', 'prop': 'imageinfo', 'iiprop': 'url|size|mime', 'iiurlwidth': 1280})
    try:
        req = urllib.request.Request('https://commons.wikimedia.org/w/api.php?' + params, headers=UA)
        with urllib.request.urlopen(req, timeout=30) as r:
            pages = json.load(r).get('query', {}).get('pages', {})
    except Exception as ex:
        print('search failed %s: %s' % (title, ex)); return None
    best = None
    for p in sorted(pages.values(), key=lambda p: p.get('index', 99)):
        ii = (p.get('imageinfo') or [{}])[0]
        if ii.get('mime') not in ('image/jpeg', 'image/png', 'image/tiff'): continue
        w, h = ii.get('width', 0), ii.get('height', 0)
        if min(w, h) < 500: continue
        if any(b in p.get('title', '').lower() for b in BAD_WORDS): continue
        best = ii.get('thumburl') or ii.get('url')
        if h and w / h > 1.6:   # long scroll: ask for a thumbnail tall enough for a sharp centre square
            best = thumb_for(p.get('title'), min(12000, int(1000 * w / h))) or best
        print('search %s -> %s' % (pid or title, p.get('title')))
        break
    return best


def thumb_for(file_title, width):
    params = urllib.parse.urlencode({'action': 'query', 'format': 'json', 'titles': file_title, 'prop': 'imageinfo',
                                     'iiprop': 'url', 'iiurlwidth': width})
    try:
        req = urllib.request.Request('https://commons.wikimedia.org/w/api.php?' + params, headers=UA)
        with urllib.request.urlopen(req, timeout=30) as r:
            pages = json.load(r).get('query', {}).get('pages', {})
        for p in pages.values():
            return (p.get('imageinfo') or [{}])[0].get('thumburl')
    except Exception as ex:
        print('thumb failed %s: %s' % (file_title, ex))
    return None


LIST_OUT = os.path.join(HERE, 'paintings_to_download.txt')
PRIORITY = 13   # paintings 1-13 cover levels 1-52: the minimum for the soft launch (round-3 panel)


def commons_url(wiki, width=None):
    url = 'https://commons.wikimedia.org/wiki/Special:FilePath/%s' % urllib.parse.quote(wiki)
    return url + ('?width=%d' % width if width else '')


def write_list(path=LIST_OUT):
    """Tab-separated list of every painting to fetch: priority, #, levels, id, Russian title, author,
    Wikimedia Commons file name, download URL (full size; add ?width=800 for a smaller file)."""
    rows = ['# Bug Restorers: paintings to download from Wikimedia Commons (generated by `pixelize.py --list`).',
            '# Save each file as <id>.jpg (or .png) into ONE empty folder, then: python3 -I tools/pixelize.py --dir <folder>',
            '# priority: A = levels 1-52 + the 4 "Masterpiece of the week" paintings (minimum for the soft launch), B = the rest.',
            '# The file names come from painting_meta.py (`wiki`); if a link 404s, search the title on commons.wikimedia.org',
            '# and save the found file under the same <id>.',
            '\t'.join(['priority', 'n', 'levels', 'id', 'title_ru', 'author', 'commons_file', 'url'])]
    for k, row in enumerate(PAINTINGS):
        pid, wiki = row[0], row[-1]
        rows.append('\t'.join(['A' if k < PRIORITY else 'B', str(k + 1), '%d-%d' % (4 * k + 1, 4 * k + 4), pid, row[2],
                               row[3], wiki, commons_url(wiki)]))
    for k, row in enumerate(MASTERPIECES):
        pid, wiki = row[0], row[-1]
        rows.append('\t'.join(['A', 'M%d' % (k + 1), 'event', pid, row[2], row[3], wiki, commons_url(wiki)]))
    with open(path, 'w', encoding='utf-8') as f:
        f.write('\n'.join(rows) + '\n')
    print('wrote %d paintings to %s' % (len(PAINTINGS) + len(MASTERPIECES), path))


def main(argv):
    def arg(name):
        return argv[argv.index(name) + 1] if name in argv else None
    if arg('--image'):
        merge([entry_for(arg('--id'), arg('--image'))])
    elif arg('--dir'):
        d = arg('--dir')
        es = []
        for fn in sorted(os.listdir(d)):
            pid = os.path.splitext(fn)[0]
            if pid in META:
                es.append(entry_for(pid, os.path.join(d, fn)))
        merge(es)
    elif '--list' in argv:
        write_list()
    elif arg('--download'):
        only = set(arg('--only').split(',')) if arg('--only') else None
        got = download(arg('--download'), only=only, force_search='--search' in argv)
        merge([entry_for(pid, p) for pid, p in got.items()])
    else:
        print(__doc__)


if __name__ == '__main__':
    main(sys.argv[1:])
