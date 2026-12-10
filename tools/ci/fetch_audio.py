#!/usr/bin/env python3
"""Downloads free (CC0 / free-commercial) audio packs and OFL fonts for review. Runs in CI (open internet).
Output: <out>/<pack>/... plus <out>/<pack>/SOURCE.txt (url + license lines scraped from the page)."""
import json, os, re, sys, zipfile, io, urllib.request, urllib.parse, http.cookiejar

OUT = sys.argv[1]
jar = http.cookiejar.CookieJar()
op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
op.addheaders = [("User-Agent", "Mozilla/5.0 (asset-fetch)")]

import time
T0 = time.time()
BUDGET = 13 * 60  # stop starting new downloads after 13 min so the job always pushes what it has

def get(url, data=None, headers=None):
    if time.time() - T0 > BUDGET:
        raise RuntimeError("time budget exhausted")
    req = urllib.request.Request(url, data=data, headers=headers or {})
    with op.open(req, timeout=45) as r:
        return r.read()

def save_zip_or_file(name, blob, dest):
    os.makedirs(dest, exist_ok=True)
    if blob[:2] == b"PK":
        zipfile.ZipFile(io.BytesIO(blob)).extractall(dest)
    else:
        open(os.path.join(dest, name), "wb").write(blob)

def license_lines(html):
    t = re.sub(r"<[^>]+>", " ", html)
    t = re.sub(r"\s+", " ", t)
    hits = [m.group(0) for m in re.finditer(r".{0,160}(licen[cs]e|CC0|Creative Commons|commercial|royalty|attribution|credit).{0,160}", t, re.I)]
    return "\n".join(dict.fromkeys(hits[:12]))

def kenney(slug):
    url = f"https://kenney.nl/assets/{slug}"
    html = get(url).decode("utf-8", "ignore")
    z = [urllib.parse.urljoin(url, u) for u in re.findall(r'(?:href|data-url|data-href)="([^"]+?\.zip[^"]*)"', html)]
    if not z:
        z = [urllib.parse.urljoin(url, u) for u in re.findall(r'["\'](\S+?\.zip)["\']', html)]
    if not z:
        # zip sits next to the preview image: media/pages/assets/<slug>/<hash>/kenney_<slug>.zip
        dirs = dict.fromkeys(re.findall(r"https://kenney\.nl/media/pages/assets/%s/[^/'\"]+/" % re.escape(slug), html))
        for d in dirs:
            for nm in (f"kenney_{slug}.zip", f"kenney_{slug.replace('-', '')}.zip", f"kenney_{slug.replace('-', '_')}.zip"):
                try:
                    blob = get(d + nm)
                    if blob[:2] == b"PK":
                        z = [d + nm]; break
                except Exception:
                    pass
            if z: break
    if not z:
        os.makedirs(os.path.join(OUT, "_debug"), exist_ok=True)
        open(os.path.join(OUT, "_debug", slug + ".html"), "w").write(html)
    dest = os.path.join(OUT, "kenney_" + slug)
    if not z:
        print("no zip for", slug); return
    save_zip_or_file("pack.zip", get(z[0]), dest)
    open(os.path.join(dest, "SOURCE.txt"), "w").write(f"{url}\nLicense: CC0 (Kenney)\n{license_lines(html)}\n")
    print("ok", slug)

def itch(page, tag):
    html = get(page).decode("utf-8", "ignore")
    dest = os.path.join(OUT, "itch_" + tag)
    os.makedirs(dest, exist_ok=True)
    open(os.path.join(dest, "SOURCE.txt"), "w").write(f"{page}\n{license_lines(html)}\n")
    csrf = re.search(r'name="csrf_token" value="([^"]+)"', html) or re.search(r'csrf_token":"([^"]+)"', html)
    # free download: POST <page>/download_url -> {"url": ".../download/<key>"}
    data = urllib.parse.urlencode({"csrf_token": csrf.group(1) if csrf else ""}).encode()
    try:
        raw = get(page.rstrip("/") + "/download_url", data, {"X-Requested-With": "XMLHttpRequest"})
        print("itch download_url resp", tag, raw[:300])
        j = json.loads(raw)
        dl_page = j["url"]
    except Exception as e:
        print("itch no download_url", tag, e); return
    dhtml = get(dl_page).decode("utf-8", "ignore")
    ids = re.findall(r'data-upload_id="(\d+)"', dhtml)
    csrf2 = re.search(r'csrf_token":"([^"]+)"', dhtml) or re.search(r'name="csrf_token" value="([^"]+)"', dhtml)
    key = urllib.parse.unquote(dl_page.rstrip("/").split("/")[-1])
    base = page.split("//")[1].split("/")[0]
    game = page.rstrip("/")
    for uid in ids[:4]:
        try:
            rawf = get(f"{game}/file/{uid}?" + urllib.parse.urlencode({"key": key, "source": "game_download"}),
                                urllib.parse.urlencode({"csrf_token": csrf2.group(1) if csrf2 else ""}).encode(),
                                {"X-Requested-With": "XMLHttpRequest"})
            print("itch file resp", tag, uid, rawf[:300])
            fj = json.loads(rawf)
            blob = get(fj["url"])
            save_zip_or_file(f"upload_{uid}.bin", blob, dest)
            print("ok", tag, uid, len(blob))
        except Exception as e:
            print("itch file fail", tag, uid, e)

OK_LIC = re.compile(r"\b(CC0|CC-BY [34]\.0|OGA-BY [34]\.0)\b")
BAD_LIC = re.compile(r"(GPL|BY-SA|NC)")

def oga_license(html):
    m = re.search(r"License\(s\):(.*?)(Collections:|Favorites:|File\(s\))", re.sub(r"<[^>]+>", " ", html), re.S)
    return re.sub(r"\s+", " ", m.group(1)).replace("&nbsp;", " ").strip() if m else ""

def oga(page, tag, max_mb=25):
    html = get(page).decode("utf-8", "ignore")
    lic = oga_license(html)
    title = re.search(r"<title>(.*?)</title>", html, re.S)
    author = re.search(r"Author:.*?<a[^>]*>([^<]+)</a>", html, re.S)
    # accept only if at least one permissive license is offered (dual-licensed pages list several)
    if not OK_LIC.search(lic):
        print("skip license", tag, repr(lic)); return
    dest = os.path.join(OUT, "oga_" + tag)
    os.makedirs(dest, exist_ok=True)
    open(os.path.join(dest, "SOURCE.txt"), "w").write(
        f"{page}\nTitle: {title.group(1).strip() if title else ''}\nAuthor: {author.group(1).strip() if author else ''}\n"
        f"License(s): {lic}\n{license_lines(html)}\n")
    files = list(dict.fromkeys(re.findall(r'https://opengameart\.org/sites/default/files/[^"\'\s>]+', html)))
    files = [f for f in files if re.search(r"\.(zip|ogg|mp3|wav|flac)$", f, re.I)]
    stems = {}
    for f in files:  # one format per stem: ogg > mp3 > flac > wav > zip
        st = re.sub(r"\.(zip|ogg|mp3|wav|flac)$", "", f.split("/")[-1], flags=re.I)
        rank = {"ogg": 0, "mp3": 1, "flac": 2, "wav": 3, "zip": 4}[f.rsplit(".", 1)[1].lower()]
        if st not in stems or rank < stems[st][0]:
            stems[st] = (rank, f)
    for _, f in list(stems.values())[:14]:
        try:
            blob = get(f)
            if len(blob) > max_mb * 1e6:
                print("skip big", f, len(blob)); continue
            save_zip_or_file(urllib.parse.unquote(f.split("/")[-1]), blob, dest); print("ok", tag, f)
        except Exception as e:
            print("fail file", f, e)

def oga_search(keys, art_type, n=3):
    """art_type 13 = sound effect, 12 = music. Follows top n results (license-filtered in oga())."""
    url = "https://opengameart.org/art-search-advanced?" + urllib.parse.urlencode(
        {"keys": keys, "field_art_type_tid[]": art_type, "sort_by": "count", "sort_order": "DESC",
         "field_art_licenses_tid[]": "4"})  # 4 = CC0
    html = get(url).decode("utf-8", "ignore")
    links = list(dict.fromkeys(re.findall(r'href="(/content/[a-z0-9\-]+)"', html)))[:n]
    print("search", keys, links)
    for l in links:
        try:
            oga("https://opengameart.org" + l, "s_" + l.split("/")[-1][:40])
        except Exception as e:
            print("FAIL", l, e)

def gh_clone(repo, tag):
    dest = os.path.join(OUT, "gh_" + tag)
    r = os.system(f"git clone -q --depth 1 https://github.com/{repo}.git '{dest}' && rm -rf '{dest}/.git'")
    if r == 0:
        open(os.path.join(dest, "SOURCE.txt"), "a").write(f"https://github.com/{repo}\nLicense: CC0 (Kenney asset mirror)\n")
        print("ok gh", repo)
    else:
        print("fail gh", repo)

def font(url, name):
    dest = os.path.join(OUT, "fonts"); os.makedirs(dest, exist_ok=True)
    open(os.path.join(dest, name), "wb").write(get(url)); print("ok font", name)

O = "https://opengameart.org/content/"
JOBS = [lambda: oga(O + "indie-meditations-free-music-pack", "indie_meditations"),
        lambda: oga(O + "51-ui-sound-effects-buttons-switches-and-clicks", "ui51")]
for slug in ["interface-sounds", "54-casino-sound-effects-cards-dice-chips", "multiple-dice-rolling", "5-dice-rolling",
             "2-dice-roll-29-throws", "50-rpg-sound-effects", "music-jingles", "impact-sounds", "ui-audio",
             "cc0-sound-effects", "sound-items", "wintery-loop", "short-loop-winter-theme", "snow-theme", "four-winter",
             "happy-synths-loop-with-slight-christmas-feeling", "pleasant-creek", "calm-bgm", "rpg-piano-music",
             "happy-clappy-loop", "happy-adventure-loop", "happy-menu-song", "flowerbed-fields-loop", "game-music-3",
             "magic-sfx-sample", "level-up-sound-effects", "8-wet-squish-slurp-impacts", "inventory-sound-effects",
             "100-cc0-sfx", "won-orchestral-winning-jingle", "sound-effects-pack", "cute-sounds"]:
    JOBS.append(lambda slug=slug: oga(O + slug, slug.replace("-", "_")[:40]))
for keys, t in [("music box", 12), ("cozy", 12), ("relaxing piano", 12), ("puzzle", 12), ("christmas", 12),
                ("romantic", 12), ("magic", 12), ("dig", 13), ("shovel", 13), ("chime", 13), ("coin", 13),
                ("page turn", 13), ("pop", 13), ("whoosh", 13), ("bells", 13), ("sparkle", 13), ("stamp", 13),
                ("jingle", 13)]:
    JOBS.append(lambda keys=keys, t=t: oga_search(keys, t))
for repo, tag in [("Calinou/kenney-interface-sounds", "kenney_interface"), ("Calinou/kenney-ui-audio", "kenney_ui_audio"),
                  ("Calinou/kenney-impact-sounds", "kenney_impact"), ("Calinou/kenney-music-jingles", "kenney_jingles"),
                  ("Calinou/kenney-casino-audio", "kenney_casino"), ("Calinou/kenney-rpg-audio", "kenney_rpg"),
                  ("Calinou/kenney-digital-audio", "kenney_digital")]:
    JOBS.append(lambda repo=repo, tag=tag: gh_clone(repo, tag))
for fn in [("rubik/Rubik%5Bwght%5D.ttf", "Rubik.ttf"), ("nunito/Nunito%5Bwght%5D.ttf", "Nunito.ttf"),
           ("balsamiqsans/BalsamiqSans-Bold.ttf", "BalsamiqSans-Bold.ttf")]:
    JOBS.append(lambda fn=fn: font("https://github.com/google/fonts/raw/main/ofl/" + fn[0], fn[1]))
for job in JOBS:
    try:
        print(f"[{time.time() - T0:5.0f}s]", flush=True)
        job()
    except Exception as e:
        print("FAIL", e)
