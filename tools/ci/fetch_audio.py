#!/usr/bin/env python3
"""Downloads free (CC0 / free-commercial) audio packs and OFL fonts for review. Runs in CI (open internet).
Output: <out>/<pack>/... plus <out>/<pack>/SOURCE.txt (url + license lines scraped from the page)."""
import json, os, re, sys, zipfile, io, urllib.request, urllib.parse, http.cookiejar

OUT = sys.argv[1]
jar = http.cookiejar.CookieJar()
op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(jar))
op.addheaders = [("User-Agent", "Mozilla/5.0 (asset-fetch)")]

def get(url, data=None, headers=None):
    req = urllib.request.Request(url, data=data, headers=headers or {})
    with op.open(req, timeout=120) as r:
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

def oga(page, tag):
    html = get(page).decode("utf-8", "ignore")
    dest = os.path.join(OUT, "oga_" + tag)
    os.makedirs(dest, exist_ok=True)
    open(os.path.join(dest, "SOURCE.txt"), "w").write(f"{page}\n{license_lines(html)}\n")
    for f in dict.fromkeys(re.findall(r'https://opengameart\.org/sites/default/files/[^"\']+', html)):
        if re.search(r"\.(zip|ogg|mp3|wav)$", f, re.I):
            save_zip_or_file(urllib.parse.unquote(f.split("/")[-1]), get(f), dest); print("ok", tag, f)

def font(url, name):
    dest = os.path.join(OUT, "fonts"); os.makedirs(dest, exist_ok=True)
    open(os.path.join(dest, name), "wb").write(get(url)); print("ok font", name)

for job in [lambda: kenney("interface-sounds"), lambda: kenney("ui-audio"), lambda: kenney("impact-sounds"),
            lambda: kenney("digital-audio"), lambda: kenney("music-jingles"),
            lambda: itch("https://fablefly-music.itch.io/sunny-stroll", "sunny_stroll"),
            lambda: itch("https://fablefly-music.itch.io/lily-paddling-down-the-stream", "lily_paddling"),
            lambda: itch("https://sunixdev.itch.io/casual-music-pack", "casual_music_pack"),
            lambda: oga("https://opengameart.org/content/indie-meditations-free-music-pack", "indie_meditations"),
            lambda: oga("https://opengameart.org/content/51-ui-sound-effects-buttons-switches-and-clicks", "ui51"),
            lambda: font("https://github.com/google/fonts/raw/main/ofl/rubik/Rubik%5Bwght%5D.ttf", "Rubik.ttf"),
            lambda: font("https://github.com/google/fonts/raw/main/ofl/nunito/Nunito%5Bwght%5D.ttf", "Nunito.ttf"),
            lambda: font("https://github.com/google/fonts/raw/main/ofl/balsamiqsans/BalsamiqSans-Bold.ttf", "BalsamiqSans-Bold.ttf")]:
    try:
        job()
    except Exception as e:
        print("FAIL", e)
