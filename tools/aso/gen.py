import json, glob, re, collections, sys
sys.path.insert(0, "tools/aso"); sys.path.insert(0, "tools/aso")
from idx import IDX, weight
D = {}
for f in glob.glob("aso_in/collect_*.json"): D.update(json.load(open(f)))
SEEDS = json.load(open("tools/aso/seeds.json"))
META = json.load(open("aso_in/asc_meta.json"))
LI = {l: i for i, l in enumerate(SEEDS["langs"])}
def seedlang(L):
    b = L.split("-")[0]
    return {"en": "en", "no": "nb", "zh": L if L in ("zh-Hans", "zh-Hant") else None}.get(b, b) if b != "zh" else L
PUNCT = re.compile(r"[:\-–—|·()&+•/,!?®™'\"\[\]]|\d{3,}")
STOP = set("""a an the for of and or to in on with by my your app apps free game games de la le les des du et en un une el los las del y con para por o da do das dos e um uma der die das und für mit von zu im ein eine il lo gli di e per con een het van voor met en na w z i dla ve ile için och för med av på til og af ja ilman の と に を で が 的 和 游戏 遊戲 免费 免費 무료 게임 ゲーム 無料 アプリ ฟรี เกม gratis gratuit kostenlos gratuito darmowe ücretsiz бесплатно игра игры безкоштовно гра ігри لعبة مجانا di yang dan untuk miễn phí trò chơi percuma permainan""".split())
BAD = set("dosaro jotvero selvia tidewell hebdalo nidl pokii dosely brisa menolens menoflow petal perla softa artio funia ozempic wegovy mounjaro zepbound rybelsus saxenda flo noom calm headspace todoist ticktick routinery habitica microsoft google garmin".split())
def is_query(h): return not PUNCT.search(h) and len(h.split()) <= 5
SKIP_SEEDS = {SEEDS["concepts"][k][i] for k in ("connect", "museum") for i in range(len(SEEDS["langs"]))}
def phrases(app, L):
    sl = seedlang(L); out = collections.Counter()
    if not sl: return out
    for c, locs in IDX.items():
        if c not in D or L not in locs: continue
        h = D[c]["hints"].get(app, {}); w = weight(c)
        for seed, hs in h.items():
            if seed in SKIP_SEEDS: continue
            # which language is this seed?
            lang = "en" if any(SEEDS["concepts"][k][0] == seed for k in SEEDS["concepts"]) or seed in sum([a.get("extra_en", []) for a in SEEDS["apps"].values()], []) else D[c]["lang"]
            if lang != sl and not (sl.startswith("zh") and lang == sl): continue
            for pos, x in enumerate(hs):
                x = x.lower().strip()
                if is_query(x): out[x] += w / (pos + 1)
                else:
                    parts = re.split(r"\s*:\s*|\s+[-–—|·]\s+", x, maxsplit=1)
                    if len(parts) == 2 and parts[1]: out[re.sub(r"[()&+•/,!?®™'\"\[\]]", " ", parts[1]).strip()] += 0.3 * w / (pos + 1)
    return out
def words(text, cjk):
    if cjk: return [w for w in re.split(r"[\s,]+", text) if w]
    return [w for w in re.findall(r"[^\W\d_]+(?:-\w+)?", text.lower()) if w not in STOP and len(w) > 1]
def keywords(app, L, exclude, maxlen=100):
    cjk = L in ("ja", "ko", "zh-Hans", "zh-Hant", "th")
    sc = collections.Counter(); div = collections.defaultdict(set)
    for p, s in phrases(app, L).items():
        for w in (words(p, cjk) if not cjk else [p.replace(" ", "")] + p.split()):
            sc[w] += s; div[w].add(p)
    seedw = set()
    for k in SEEDS["concepts"].values():
        for t in k: seedw.update(t.lower().split())
    for w in list(sc):
        if (len(div[w]) < 2 and w not in seedw) or (not cjk and len(w) < 3): del sc[w]
    ex = {e.lower() for e in exclude}; exs = {e.rstrip("s") for e in ex}
    picked, ln = [], 0
    for w, s in sc.most_common():
        if w in ex or w.rstrip("s") in exs or w in BAD or w in STOP: continue
        if any(w.rstrip("s") == p.rstrip("s") for p in picked): continue
        if cjk and any(w in p or p in w for p in picked): continue
        add = len(w) + (1 if picked else 0)
        if ln + add > maxlen: continue
        picked.append(w); ln += add
    return ",".join(picked), sc
if __name__ == "__main__":
    app, L = sys.argv[1], sys.argv[2]
    ph = phrases(app, L)
    print([ (p, round(s,2)) for p, s in ph.most_common(25)])
    print(keywords(app, L, [])[0])
