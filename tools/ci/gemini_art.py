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
        if r0:
            return [(name, SWAP, [r0], r0)]
    files = [latest(a[:-4]) for a in attach]
    ref = files[0] if files and "master" in (attach[0] if attach else "") and "_master" not in stem else None
    return [(name, prompt, [f for f in files if f], ref)]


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
    for n in ids(spec):
        if n not in doc:
            print(f"#{n}: no prompt (skipped or missing)"); continue
        for out, prompt, files, ref in jobs_for(doc[n]):
            if len(files) < len(doc[n]["attach"]) and "<поза>" not in doc[n]["name"]:
                print(f"#{n} {out}: missing attachment {doc[n]['attach']}"); report.append({"n": n, "file": out, "error": "missing attachment"}); continue
            print(f"#{n} {out} <- {[os.path.basename(f) for f in files]}")
            if dry:
                continue
            p, img, note = prompt, None, ""
            for attempt in range(4):
                try:
                    img = call(model, p, files, key)
                except urllib.error.HTTPError as e:
                    msg = e.read().decode()[:600]
                    note = f"HTTP {e.code}: {msg}"; print("  ", note)
                    if e.code == 404 and FALLBACK:
                        model = FALLBACK.pop(0); print("  trying", model); continue
                    if e.code in (429, 500, 503):
                        time.sleep(20 * (attempt + 1)); continue
                    break
                except Exception as e:
                    note = repr(e)[:600]; print("  ", note); time.sleep(5); continue
                if ref is not None:   # reject copies of the reference pose
                    diff = int((mask(img) ^ mask(ref)).sum())
                    if diff < 900:
                        note = f"copy of reference (diff {diff}), retry"; print("  ", note); p = prompt + STRONGER; img = None; continue
                    note = f"diff {diff}"
                break
            if img is None:
                report.append({"n": n, "file": out, "error": note or "failed"}); print("  FAILED", note); continue
            path = free_name(out)
            img.save(path, optimize=True)
            report.append({"n": n, "file": os.path.basename(path), "model": model, "note": note})
            print("  saved", os.path.basename(path), note)
            time.sleep(2)
    json.dump(report, open(os.path.join(ROOT, "art", "gen_report.json"), "w"), indent=1, ensure_ascii=False)
    print("done:", sum(1 for r in report if "error" not in r), "saved,", sum(1 for r in report if "error" in r), "failed")


if __name__ == "__main__":
    main()
