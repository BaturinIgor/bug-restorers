#!/usr/bin/env python3
"""Generates bug poses and skins with the Gemini image API (prompts from docs/12-gemini-art-prompts.md).
Runs in GitHub Actions (.github/workflows/art.yml); needs env GEMINI_API_KEY. Writes new PNGs to art/raw
(never overwrites: an existing name gets _v2, _v3...) and a report art/gen_report.json.

  python3 tools/ci/gemini_art.py 18,29-39,81-82 [--model gemini-3.1-flash-image] [--dry]

Rules learned by hand (memory): a pose that comes back as a copy of the master is retried with a stronger
prompt; run_1 is made from run_0 with "swap the legs"; skin poses attach the base pose frame + skin master."""
import base64, json, os, re, sys, time, urllib.request, urllib.error
import numpy as np
from PIL import Image
from io import BytesIO

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DOC = os.path.join(ROOT, "docs", "12-gemini-art-prompts.md")
RAW = os.path.join(ROOT, "art", "raw")
MODEL = "gemini-3.1-flash-image"
FALLBACK = ["gemini-3.1-flash-image-preview", "gemini-2.5-flash-image"]
SKIN_POSES = ["idle_1", "run_0", "run_1", "bite_0", "bite_1", "bite_2", "happy", "sleep"]
SKIN_BASE = {"leg_clockwork_longhorn": "longhorn", "leg_crystal_dragonfly": "bee", "leg_phoenix_caterpillar": "caterpillar",
             "leg_faberge_scarab": "scarab", "myth_leonardo": "ladybug", "leg_starry_ant": "ant"}
SWAP = ("Edit the attached character. Keep exactly the same design, colors, proportions, outline thickness, size and the "
        "position of the body center. Swap the legs: every leg that is forward now goes back and every leg that is back "
        "now goes forward, like the next step of a walk cycle. Antennae swing the other way. Keep everything else identical, "
        "every small detail (antenna tips, glasses, accessories, number of legs, spots, stripes).\n"
        "BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on the "
        "background. Do not use pink or purple colors inside the character.")
STRONGER = ("\nIMPORTANT: the previous attempt returned the original pose unchanged. The new pose must be clearly different "
            "from the attached image: move the legs, the head and the antennae a lot.")


def parse_doc():
    text = open(DOC, encoding="utf-8").read()
    out = {}
    for m in re.finditer(r"^### (\d+)\. (.+?)\n(.*?)(?=^### |\Z)", text, re.S | re.M):
        n, title, body = int(m.group(1)), m.group(2), m.group(3)
        if "НЕ НУЖНО" in title:
            continue
        name = re.search(r"Сохрани как: `([^`]+)`", body)
        prompt = re.search(r"```\n(.*?)\n```", body, re.S)
        attach = re.findall(r"прикрепи ([a-z0-9_]+\.png)", title)
        if name and prompt:
            out[n] = {"n": n, "title": title, "name": name.group(1), "prompt": prompt.group(1), "attach": attach}
    return out


def ids(spec):
    res = []
    for part in spec.split(","):
        if "-" in part:
            a, b = part.split("-"); res += list(range(int(a), int(b) + 1))
        elif part.strip():
            res.append(int(part))
    return res


def latest(base):
    """Newest accepted file for a name without extension (base.png or base_vN.png)."""
    c = [f for f in os.listdir(RAW) if f == base + ".png" or re.fullmatch(re.escape(base) + r"_v\d+\.png", f)]
    if not c:
        return None
    c.sort(key=lambda f: int(re.search(r"_v(\d+)\.png$", f).group(1)) if "_v" in f[len(base):] else 1)
    return os.path.join(RAW, c[-1])


def free_name(fn):
    base = fn[:-4]; p = os.path.join(RAW, fn); k = 2
    while os.path.exists(p):
        p = os.path.join(RAW, f"{base}_v{k}.png"); k += 1
    return p


def mask(path_or_img):
    im = path_or_img if isinstance(path_or_img, Image.Image) else Image.open(path_or_img)
    a = np.asarray(im.convert("RGB").resize((256, 256))).astype(int)
    return ~((a[..., 0] > 150) & (a[..., 2] > 150) & (a[..., 1] < 130))


def call(model, prompt, images, key):
    parts = []
    for p in images:
        parts.append({"inline_data": {"mime_type": "image/png", "data": base64.b64encode(open(p, "rb").read()).decode()}})
    parts.append({"text": prompt})
    body = {"contents": [{"role": "user", "parts": parts}],
            "generationConfig": {"responseModalities": ["IMAGE"], "imageConfig": {"aspectRatio": "1:1"}}}
    url = f"https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent"
    req = urllib.request.Request(url, data=json.dumps(body).encode(), method="POST",
                                 headers={"Content-Type": "application/json", "x-goog-api-key": key})
    with urllib.request.urlopen(req, timeout=180) as r:
        res = json.load(r)
    for c in res.get("candidates", []):
        for part in c.get("content", {}).get("parts", []):
            d = part.get("inlineData") or part.get("inline_data")
            if d and d.get("data"):
                return Image.open(BytesIO(base64.b64decode(d["data"]))).convert("RGB")
    raise RuntimeError("no image in response: " + json.dumps(res)[:400])


def jobs_for(entry):
    """Expands one doc entry into concrete jobs: (out file name, prompt, attachments, reference for the copy check)."""
    name, prompt, attach = entry["name"], entry["prompt"], entry["attach"]
    if "<поза>" in name:   # skin poses: one job per base pose
        skin = name.split("_<")[0]; base = SKIN_BASE[skin]
        res = []
        for pose in SKIN_POSES:
            frame, master = latest(f"{base}_{pose}"), latest(f"{skin}_master")
            if frame and master:
                res.append((f"{skin}_{pose}.png", prompt, [frame, master], None))
        return res
    stem = name[:-4]
    if stem.endswith("_run_1"):  # opposite step from run_0 (attaching the master gives a copy of the master)
        r0 = latest(stem[:-1] + "0")
        return [(name, SWAP, [r0], r0)] if r0 else [(name, None, [], None)]   # None prompt = wait for run_0
    files = [latest(a[:-4]) for a in attach]
    ref = files[0] if files and "master" in (attach[0] if attach else "") and "_master" not in stem else None
    return [(name, prompt, [f for f in files if f], ref)]


def part_for(path):
    """Attachment as JPEG q92 (magenta background survives, ~5x smaller than PNG: keeps a batch under 20 MB)."""
    buf = BytesIO(); Image.open(path).convert("RGB").save(buf, "JPEG", quality=92)
    return {"inline_data": {"mime_type": "image/jpeg", "data": base64.b64encode(buf.getvalue()).decode()}}


def api(method, path, key, body=None, timeout=120):
    req = urllib.request.Request("https://generativelanguage.googleapis.com/v1beta/" + path, method=method,
                                 data=json.dumps(body).encode() if body is not None else None,
                                 headers={"Content-Type": "application/json", "x-goog-api-key": key})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.load(r)


def image_of(resp):
    for c in (resp or {}).get("candidates", []):
        for part in c.get("content", {}).get("parts", []):
            d = part.get("inlineData") or part.get("inline_data")
            if d and d.get("data"):
                return Image.open(BytesIO(base64.b64decode(d["data"]))).convert("RGB")
    return None


def run_batch(model, jobs, key):
    """jobs: list of (key, prompt, files). Returns {key: Image or error string}. Batch API = half price."""
    reqs = [{"request": {"contents": [{"role": "user", "parts": [part_for(f) for f in files] + [{"text": prompt}]}],
                         "generationConfig": {"responseModalities": ["IMAGE"], "imageConfig": {"aspectRatio": "1:1"}}},
             "metadata": {"key": k}} for k, prompt, files in jobs]
    op = api("POST", f"models/{model}:batchGenerateContent", key,
             {"batch": {"display_name": f"bugs-{int(time.time())}", "input_config": {"requests": {"requests": reqs}}}}, timeout=300)
    name = op.get("name") or op.get("metadata", {}).get("name")
    print("batch", name, "with", len(jobs), "requests")
    t0 = time.time()
    while True:
        time.sleep(30)
        b = api("GET", name, key)
        state = b.get("state") or b.get("metadata", {}).get("state", "")
        print(f"  {int(time.time() - t0)}s {state}")
        if state.endswith(("SUCCEEDED", "FAILED", "CANCELLED", "EXPIRED")):
            break
        if time.time() - t0 > 100 * 60:
            return {k: "batch still running after 100 min: " + name for k, _, _ in jobs}
    out = {}
    holder = b.get("response") or b.get("dest") or b.get("metadata", {}).get("output") or {}
    inl = holder.get("inlinedResponses") or {}
    items = inl.get("inlinedResponses", inl) if isinstance(inl, dict) else inl
    for i, it in enumerate(items or []):
        k = (it.get("metadata") or {}).get("key") or (jobs[i][0] if i < len(jobs) else str(i))
        img = image_of(it.get("response"))
        out[k] = img if img is not None else ("error: " + json.dumps(it.get("error") or it)[:300])
    for k, _, _ in jobs:
        out.setdefault(k, f"no result (batch {state})")
    return out


def list_image_models(key):
    """Image-capable models this key can use (names without the models/ prefix), best first."""
    try:
        req = urllib.request.Request("https://generativelanguage.googleapis.com/v1beta/models?pageSize=200",
                                     headers={"x-goog-api-key": key})
        with urllib.request.urlopen(req, timeout=60) as r:
            ms = json.load(r).get("models", [])
    except urllib.error.HTTPError as e:
        print("ListModels HTTP", e.code, e.read().decode()[:500]); return []
    names = [m["name"].split("/", 1)[1] for m in ms if "image" in m["name"] and "generateContent" in m.get("supportedGenerationMethods", [])]
    print("image models:", names)
    pref = ["gemini-3.1-flash-image", "gemini-3-pro-image", "gemini-2.5-flash-image"]
    return sorted(names, key=lambda n: next((i for i, p in enumerate(pref) if n.startswith(p)), 9))


CARD_STYLE = ("Edit the attached character. Keep the same species, body shape, proportions, pose, view, size, position, "
              "thick dark-brown outline and cute cozy cartoon style, so it reads as the same family of characters. "
              "Turn it into a collectible card character called \"{name}\" from the {set} collection: main body colour {c1}, "
              "secondary colour {c2}{pattern}{acc}{glow}. Add one or two small themed details that fit the name. {rar} "
              "Big glossy friendly eyes, no text, no letters.\n"
              "BACKGROUND: solid flat pure magenta #FF00FF everywhere behind the subject. No gradient, no floor, no shadow on "
              "the background. Do not use pink or purple colors inside the character.")
PATTERN = {"stripes": ", with stripes", "zigzag": ", with a zigzag pattern", "stars": ", with little star marks",
           "dots": ", with polka dots", "spots": ", with round spots", "none": ""}
ACC = {"flower": ", wearing a small flower", "glasses": ", wearing round glasses", "crown": ", wearing a tiny golden crown",
       "bow": ", wearing a ribbon bow", "hat": ", wearing a small hat", "horn": ", with a small decorative horn", "none": ""}
RARITY = {1: "Simple and sweet.", 2: "A bit more detailed.", 3: "Rare: finer details and a subtle sheen.",
          4: "Epic: ornate details and a soft glow.", 5: "Legendary: luxurious gold trims, sparkles and a radiant aura."}


def card_jobs(only=None):
    """One edit per collection card (cards_bugs.json), from the species master. Output card_<id>.png."""
    d = json.load(open(os.path.join(ROOT, "BugRestorers", "Resources", "cards_bugs.json"), encoding="utf-8"))
    sets = {x["id"]: x.get("nameEn", x["id"]) for x in d["sets"]}
    res = []
    for c in d["cards"]:
        if only and c["id"] not in only:
            continue
        master = latest(f"{c['species']}_master")
        if not master:
            continue
        a = c["art"]
        prompt = CARD_STYLE.format(name=c["nameEn"], set=sets.get(c["setId"], "weekly special"), c1=a["shell"], c2=a["shell2"],
                                   pattern=PATTERN.get(a["pattern"], ""), acc=ACC.get(a["accessory"], ""),
                                   glow=", softly glowing" if a.get("glow") else "", rar=RARITY.get(c["rarity"], ""))
        res.append((f"card_{c['id']}.png", prompt, [master], None))
    return res


def main():
    spec = sys.argv[1]
    model = sys.argv[sys.argv.index("--model") + 1] if "--model" in sys.argv else MODEL
    dry = "--dry" in sys.argv
    key = os.environ.get("GEMINI_API_KEY", "")
    if not key and not dry:
        sys.exit("GEMINI_API_KEY is not set (add it in GitHub: Settings > Secrets and variables > Actions)")
    doc = parse_doc(); report = []
    if not dry:
        avail = list_image_models(key)
        if avail and model not in avail:
            print(f"model {model} not available, using {avail[0]}"); model = avail[0]
    cards = spec.startswith("cards")
    card_only = set(spec.split(":", 1)[1].split(",")) if cards and ":" in spec else None
    wanted = [] if cards else [n for n in ids(spec) if n in doc]
    done, strong = set(), set()
    # Rounds: every job whose inputs exist goes into one batch; jobs that need a frame made in this run
    # (run_1 from run_0, skin poses from skin masters) and rejected copies go into the next round.
    for rnd in range(5):
        jobs, meta = [], {}
        if cards:
            for out, prompt, files, ref in card_jobs(card_only):
                if out not in done:
                    jobs.append((out, prompt, files)); meta[out] = (0, None)
        for n in wanted:
            for out, prompt, files, ref in jobs_for(doc[n]):
                if out in done or prompt is None:
                    continue
                if not files or (len(files) < len(doc[n]["attach"]) and "<поза>" not in doc[n]["name"]):
                    continue
                p = prompt + (STRONGER if out in strong else "")
                jobs.append((out, p, files)); meta[out] = (n, ref)
        if not jobs:
            break
        print(f"round {rnd + 1}: {len(jobs)} jobs: {[j[0] for j in jobs]}")
        if dry:
            done.update(j[0] for j in jobs); continue
        try:
            res = run_batch(model, jobs, key)
        except urllib.error.HTTPError as e:
            msg = e.read().decode()[:800]; print("batch HTTP", e.code, msg)
            report.append({"error": f"batch HTTP {e.code}: {msg}"}); break
        for out, r in res.items():
            n, ref = meta[out]
            if isinstance(r, str):
                print("  FAILED", out, r); report.append({"n": n, "file": out, "error": r}); done.add(out); continue
            note = ""
            if ref is not None:
                diff = int((mask(r) ^ mask(ref)).sum())
                note = f"diff {diff}"
                if diff < 900 and out not in strong:
                    print("  copy of reference, retry next round:", out, note); strong.add(out); continue
            path = free_name(out); r.save(path, optimize=True); done.add(out)
            report.append({"n": n, "file": os.path.basename(path), "model": model, "note": note})
            print("  saved", os.path.basename(path), note)
    json.dump(report, open(os.path.join(ROOT, "art", "gen_report.json"), "w"), indent=1, ensure_ascii=False)
    print("done:", sum(1 for r in report if "error" not in r), "saved,", sum(1 for r in report if "error" in r), "failed")


if __name__ == "__main__":
    main()
