#!/usr/bin/env python3
"""Turns the PerfProbe results of CI mode `perf` into a Markdown report.

    python3 tools/perf_report.py <dir> [--sha SHA] [--run N] [--json out.json]
    python3 tools/perf_report.py --selftest

<dir>/runs/<variant>_<round>.json   one PerfProbe result per run (BugRestorers/App/PerfProbe.swift)
<dir>/samples/<screen>.sample.txt   optional `sample` call graphs of the check run (who burns the main thread)

Simulator CPU readings wander by several points between runs, so every number in the tables is the MEDIAN of
the rounds of one variant on one commit; the spread (min..max) is printed next to the CPU of the base variant
and a difference between variants is only marked as real when it is larger than that spread.
"""

import argparse
import datetime
import glob
import json
import os
import re
import statistics
import sys

VARIANT_ORDER = ["base", "nojuice", "mute", "nosound", "nodecor"]
VARIANT_NOTE = {
    "base": "как в магазине",
    "nojuice": "без эффектов «живой игры» (LiveJuice)",
    "mute": "звук и музыка выключены в настройках, аудиодвижок работает",
    "nosound": "звук выключен и аудиодвижок остановлен",
    "nodecor": "декор на паузе (как на горячем телефоне)",
}

# Budget for the SIMULATOR on a CI Mac (see reports/perf_r14.md for the reasoning). CPU: percent of one core,
# steady state of the screen. `open_ms`: the longest frame while the screen opens.
IDLE = ("home", "home_end", "golden_hall", "album", "shop", "greenhouse", "events", "pack_open")
BUDGET = {
    "idle_cpu": 12.0,      # a screen nobody touches
    "play_cpu": 35.0,      # a level being played by the bot (one move every ~2 s)
    "win_cpu": 45.0,       # win screen, reward popups: short celebrations
    "fps": 57.0,           # steady state, display at 60 Hz
    "freeze_ms": 100.0,    # no frame longer than this outside a screen opening
    "open_ms": 250.0,      # a screen may open with one long frame, not longer than this
    "mem_mb": 450.0,
}


def kind(name):
    if name in IDLE:
        return "idle"
    if name.startswith("level_"):
        return "play"
    if name.startswith("win_") or name.startswith("popup_") or name == "reward_flight":
        return "win"
    return "other"


def med(xs):
    xs = [x for x in xs if x is not None]
    return statistics.median(xs) if xs else None


def fmt(x, digits=1):
    if x is None:
        return "–"
    if digits == 0:
        return str(int(round(x)))
    return f"{x:.{digits}f}"


def load_runs(root):
    """{variant: [run dict, ...]} from <root>/runs/*.json; the check run (`check_*.json`) is kept apart."""
    runs, check = {}, []
    for path in sorted(glob.glob(os.path.join(root, "runs", "*.json"))):
        name = os.path.splitext(os.path.basename(path))[0]
        try:
            with open(path, encoding="utf-8") as f:
                data = json.load(f)
        except (OSError, ValueError) as e:
            print(f"skip {path}: {e}", file=sys.stderr)
            continue
        data["_file"] = name
        variant = name.rsplit("_", 1)[0]
        if variant == "check":
            check.append(data)
        else:
            runs.setdefault(variant, []).append(data)
    return runs, check


def valid(run):
    """A run counts when the scenario finished, the app stayed active and the bot won every level."""
    if not run.get("finished"):
        return False, "сценарий не дошёл до конца"
    if run.get("inactiveSamples", 0) > 0:
        return False, f"приложение было неактивно {run['inactiveSamples']} с (системное окно?)"
    levels = run.get("levels", [])
    if len(levels) < 3 or not all(l.get("won") for l in levels):
        return False, "бот не прошёл все уровни"
    if any(n == "timeout" for n in run.get("notes", [])):
        return False, "таймаут"
    return True, ""


def seg_value(seg, key):
    """Steady-state value of a screen; the whole screen when it is shorter than its opening window."""
    steady = seg.get("steady", {})
    use = steady if steady.get("wall", 0) >= 1.0 else seg
    if key in ("fps", "cpu", "cpuMain"):
        return use.get(key)
    if key == "openMs":
        return seg.get("enter", {}).get("maxFrameMs")
    if key == "steadyMaxMs":
        return steady.get("maxFrameMs") if steady.get("wall", 0) >= 1.0 else seg.get("maxFrameMs")
    if key == "steadyHitch33":
        return steady.get("hitch33") if steady.get("wall", 0) >= 1.0 else seg.get("hitch33")
    if key == "steadyHitch100":
        return steady.get("hitch100") if steady.get("wall", 0) >= 1.0 else seg.get("hitch100")
    return seg.get(key)


KEYS = ["wall", "fps", "cpu", "cpuMain", "cpuPeak", "memMB", "memMaxMB", "hitch33", "hitch100", "dropped",
        "maxFrameMs", "openMs", "steadyMaxMs", "steadyHitch33", "steadyHitch100", "threads"]


def summarize(runs):
    """{variant: {"order": [names], "seg": {name: {key: median, key+"_min", key+"_max", "n"}}}}"""
    out = {}
    for variant, lst in runs.items():
        good = [r for r in lst if valid(r)[0]]
        order, per = [], {}
        for r in good:
            for seg in r.get("segments", []):
                name = seg["name"]
                if name not in per:
                    per[name] = {k: [] for k in KEYS}
                    order.append(name)
                for k in KEYS:
                    v = seg_value(seg, k)
                    if v is not None:
                        per[name][k].append(v)
        seg = {}
        for name, cols in per.items():
            row = {"n": len(cols["cpu"])}
            for k, xs in cols.items():
                row[k] = med(xs)
                row[k + "_min"] = min(xs) if xs else None
                row[k + "_max"] = max(xs) if xs else None
            seg[name] = row
        out[variant] = {"order": order, "seg": seg, "runs": len(lst), "good": len(good)}
    return out


def budget_for(name):
    k = kind(name)
    if k == "idle":
        return BUDGET["idle_cpu"]
    if k == "play":
        return BUDGET["play_cpu"]
    if k == "win":
        return BUDGET["win_cpu"]
    return None


def table_variant(summary, variant):
    s = summary[variant]
    lines = ["| Экран | fps | кадры > 33 мс | кадры > 100 мс | самый длинный кадр, мс | открытие: самый длинный кадр, мс "
             "| CPU %, медиана (мин–макс) | главный поток % | пик CPU за 1 с | память, МБ |",
             "|---|---|---|---|---|---|---|---|---|---|"]
    for name in s["order"]:
        r = s["seg"][name]
        cpu = f"**{fmt(r['cpu'])}** ({fmt(r['cpu_min'])}–{fmt(r['cpu_max'])})"
        lines.append(f"| {name} | {fmt(r['fps'])} | {fmt(r['steadyHitch33'], 0)} | {fmt(r['steadyHitch100'], 0)} "
                     f"| {fmt(r['steadyMaxMs'], 0)} | {fmt(r['openMs'], 0)} | {cpu} | {fmt(r['cpuMain'])} "
                     f"| {fmt(r['cpuPeak'], 0)} | {fmt(r['memMB'], 0)} |")
    return "\n".join(lines)


def table_compare(summary, key="cpu", title="CPU %"):
    variants = [v for v in VARIANT_ORDER if v in summary] + [v for v in summary if v not in VARIANT_ORDER]
    if "base" not in summary:
        return ""
    base = summary["base"]
    others = [v for v in variants if v != "base"]
    head = f"| Экран | base {title} (разброс) | " + " | ".join(f"{v}" for v in others) + " |"
    lines = [head, "|---|---|" + "---|" * len(others)]
    for name in base["order"]:
        b = base["seg"][name]
        spread = (b[key + "_max"] - b[key + "_min"]) if b[key + "_max"] is not None else 0
        cells = []
        for v in others:
            r = summary[v]["seg"].get(name)
            if not r or r[key] is None or b[key] is None:
                cells.append("–")
                continue
            d = r[key] - b[key]
            vs = (r[key + "_max"] - r[key + "_min"]) if r[key + "_max"] is not None else 0
            noise = max(spread, vs, 1.0)
            mark = "**" if abs(d) > noise else ""
            cells.append(f"{fmt(r[key])} ({mark}{d:+.1f}{mark})")
        lines.append(f"| {name} | {fmt(b[key])} (±{fmt(spread / 2)}) | " + " | ".join(cells) + " |")
    return "\n".join(lines)


def budget_lines(summary):
    if "base" not in summary:
        return []
    s = summary["base"]
    rows = []
    for name in s["order"]:
        r = s["seg"][name]
        limit = budget_for(name)
        problems = []
        if limit is not None and r["cpu"] is not None and r["cpu"] > limit:
            problems.append(f"CPU {fmt(r['cpu'])}% > {fmt(limit, 0)}%")
        if kind(name) != "other" and r["fps"] is not None and r["fps"] < BUDGET["fps"]:
            problems.append(f"fps {fmt(r['fps'])} < {fmt(BUDGET['fps'], 0)}")
        if kind(name) != "other" and r["steadyMaxMs"] is not None and r["steadyMaxMs"] > BUDGET["freeze_ms"]:
            problems.append(f"подвисание {fmt(r['steadyMaxMs'], 0)} мс в покое экрана")
        if kind(name) != "other" and r["openMs"] is not None and r["openMs"] > BUDGET["open_ms"]:
            problems.append(f"открытие {fmt(r['openMs'], 0)} мс > {fmt(BUDGET['open_ms'], 0)} мс")
        if r["memMaxMB"] is not None and r["memMaxMB"] > BUDGET["mem_mb"]:
            problems.append(f"память {fmt(r['memMaxMB'], 0)} МБ > {fmt(BUDGET['mem_mb'], 0)} МБ")
        rows.append((name, limit, r["cpu"], problems))
    return rows


# ---- `sample` call graphs -------------------------------------------------------------------------------

IDLE_LEAVES = ("mach_msg2_trap", "mach_msg_trap", "__psynch_cvwait", "__workq_kernreturn", "kevent_id", "kevent64",
               "kevent", "__semwait_signal", "semaphore_wait_trap", "semaphore_timedwait_trap", "__ulock_wait",
               "__ulock_wait2", "__select", "read", "__psynch_mutexwait", "start_wqthread", "_dispatch_sig_thread",
               "__sigsuspend_nocancel", "mach_msg2_internal", "__accept", "__recvfrom", "poll")
FRAME = re.compile(r"^(?P<lead>[\s+!:|]*?)(?P<count>\d+)\s+(?P<sym>.+?)\s+\(in (?P<mod>[^)]+)\)")
THREAD = re.compile(r"^\s+(?P<count>\d+)\s+Thread_(?P<id>\S+)(?P<rest>.*)$")


# A waiting leaf under one of these frames is not rest: the main thread is blocked until the renderer answers.
WAIT_MARKERS = (("wait_image_queue", "RenderBox ждёт свободную поверхность: слой Canvas/эффектов перерисовывается "
                                     "быстрее, чем отрисовка забирает кадры"),
                ("MTLSimDriver", "ждёт Metal симулятора (XPC к видеокарте хоста)"),
                ("waitUntilScheduled", "ждёт Metal симулятора (XPC к видеокарте хоста)"),
                ("waitUntilCompleted", "ждёт Metal симулятора (XPC к видеокарте хоста)"),
                ("IOSurface", "ждёт IOSurface (XPC)"),
                ("CA::Transaction::commit", "ждёт сервер отрисовки (commit CoreAnimation)"),
                ("xpc_connection_send_message_with_reply_sync", "ждёт ответа XPC"))
# What the system was doing in a busy sample: the first match, looked up from the leaf towards the root.
SYSTEM_MARKERS = (("MTLSimDriver", "Metal симулятора"),
                  ("TextureCache", "RenderBox: перевод картинок в текстуры"),
                  ("RBMakeCachedImageTexture", "RenderBox: перевод картинок в текстуры"),
                  ("RB::", "RenderBox: Canvas и эффекты SwiftUI"), ("RBLayer", "RenderBox: Canvas и эффекты SwiftUI"),
                  ("SKView", "SpriteKit"), ("SKScene", "SpriteKit"), ("SKC", "SpriteKit"), ("CI::", "CoreImage: фильтры"),
                  ("JSONDecoder", "разбор JSON"), ("Decodable.init", "разбор JSON"),
                  ("DisplayList.ViewUpdater", "SwiftUI: обновление слоёв из DisplayList"),
                  ("LayoutDescriptor", "SwiftUI: описание типов для сравнения (первый показ)"),
                  ("sizeThatFits", "SwiftUI: раскладка"), ("placeSubviews", "SwiftUI: раскладка"),
                  ("LayoutEngine", "SwiftUI: раскладка"),
                  ("makeElements", "SwiftUI: сборка списков видов"), ("applyNodes", "SwiftUI: сборка списков видов"),
                  ("AG::Graph", "SwiftUI: пересчёт графа (тело видов, анимации)"),
                  ("AGGraph", "SwiftUI: пересчёт графа (тело видов, анимации)"),
                  ("CA::Layer", "CoreAnimation: commit слоёв"), ("CA::Transaction", "CoreAnimation: commit слоёв"),
                  ("CGContext", "CoreGraphics: растеризация"), ("ImageIO", "декодирование картинок"))


def sample_start(text):
    """Epoch of the report's `Date/Time` line (the start of sampling), or None."""
    m = re.search(r"^Date/Time:\s+(\d{4}-\d\d-\d\d \d\d:\d\d:\d\d(?:\.\d+)?) ([+-]\d{4})", text, re.M)
    if not m:
        return None
    stamp = m.group(1) if "." in m.group(1) else m.group(1) + ".0"
    return datetime.datetime.strptime(stamp + " " + m.group(2), "%Y-%m-%d %H:%M:%S.%f %z").timestamp()


def parse_sample(text, app="BugRestorers"):
    """Main-thread samples of a `sample` report, each put into one of three bins: rest (the run loop sleeps),
    waiting (blocked until the renderer answers) and busy. A busy sample goes to the deepest frame of the app
    on its stack (the app code responsible, including what the system does under it); with no app frame, to
    the kind of system work."""
    lines = text.splitlines()
    try:
        start = next(i for i, l in enumerate(lines) if l.startswith("Call graph:"))
    except StopIteration:
        return None
    main_total = 0
    in_main = False
    nodes = []          # (depth, count, sym, mod) in file order, main thread only
    for l in lines[start + 1:]:
        if not l.strip():
            if in_main:
                break
            continue
        if l.startswith("Total number in stack") or l.startswith("Sort by top of stack"):
            break
        t = THREAD.match(l)
        if t and "Thread_" in l and "(in " not in l:
            if in_main:
                break
            # The main thread is the first one; `sample` names it either way.
            in_main = True
            main_total = int(t.group("count"))
            continue
        if not in_main:
            continue
        m = FRAME.match(l)
        if not m:
            continue
        nodes.append((len(m.group("lead")), int(m.group("count")), m.group("sym").strip(), m.group("mod")))
    if not nodes or main_total == 0:
        return None
    by_app, by_wait, by_app_only = {}, {}, {}
    idle = 0
    stack = []          # (depth, count, sym, mod, children_sum_holder, owner)

    def mark(table, chain):
        for frame in reversed(chain):
            for needle, label in table:
                if needle in frame:
                    return label
        return None

    def close(entry):
        nonlocal idle
        depth, count, sym, mod, kids, owner = entry
        own = count - kids[0]
        if own <= 0:
            return
        chain = [f"{e[2]} ({e[3]})" for e in stack] + [f"{sym} ({mod})"]
        if sym in IDLE_LEAVES:
            wait = mark(WAIT_MARKERS, chain)
            if wait:
                by_wait[wait] = by_wait.get(wait, 0) + own
            else:
                idle += own
            return
        if owner:
            by_app_only[owner] = by_app_only.get(owner, 0) + own
        key = owner or f"(система) {mark(SYSTEM_MARKERS, chain) or mod}"
        by_app[key] = by_app.get(key, 0) + own

    for depth, count, sym, mod in nodes:
        while stack and stack[-1][0] >= depth:
            close(stack.pop())
        owner = stack[-1][5] if stack else None
        if mod == app and sym != "main" and "$main" not in sym and "deduplicated_symbol" not in sym \
                and not sym.startswith("???"):
            owner = sym
        if stack:
            stack[-1][4][0] += count
        stack.append((depth, count, sym, mod, [0], owner))
    while stack:
        close(stack.pop())
    busy = sum(by_app.values())
    waiting = sum(by_wait.values())
    order = lambda d: sorted(d.items(), key=lambda kv: -kv[1])
    return {"total": main_total, "busy": busy, "idle": idle, "waiting": waiting,
            "app": order(by_app), "wait": order(by_wait), "appOnly": order(by_app_only)}


def short_symbol(sym, limit=110):
    sym = re.sub(r"\s+\+\s+\d+$", "", sym)
    sym = sym.replace("BugRestorers.", "")
    return sym if len(sym) <= limit else sym[:limit - 1] + "…"


def sample_screens(start, seconds, check):
    """Which screens of the check run a sampling window covers: [(name, share)], biggest first. `sample` needs
    3 to 20 s to attach, so the window is found from its own clock, not from when it was asked for."""
    if start is None or not check:
        return []
    segs = check.get("segments", [])
    out = []
    for i, seg in enumerate(segs):
        s0 = seg.get("epoch")
        if s0 is None:
            continue
        s1 = segs[i + 1]["epoch"] if i + 1 < len(segs) and segs[i + 1].get("epoch") else s0 + (seg.get("wall") or 0)
        cover = min(s1, start + seconds) - max(s0, start)
        if cover > 0:
            out.append((seg["name"], cover / seconds))
    left = 1 - sum(share for _, share in out)
    if left > 0.05 and segs and start + seconds > segs[-1].get("epoch", 0):
        out.append(("после сценария (главная, зонд остановлен)", left))
    return sorted(out, key=lambda kv: -kv[1])


def sample_section(root, checks=()):
    files = sorted(glob.glob(os.path.join(root, "samples", "*.sample.txt")))
    if not files:
        return ""
    out = ["## Кто занимает главный поток (`sample`, контрольный прогон base)", "",
           "Выборки стека главного потока. Каждая выборка попадает в одну из трёх корзин: покой (цикл событий "
           "спит), ожидание (главный поток заблокирован, пока не ответит отрисовка) и работа. Работа записана на "
           "самую глубокую функцию игры в стеке (вместе с тем, что система делает внутри неё), а где кода игры в "
           "стеке нет, на вид системной работы. Экран определён по часам самого `sample` (ему нужно от 3 до 20 с, "
           "чтобы подключиться). Это один прогон, и `sample` сам тормозит приложение: порядок величин, не точные доли.", ""]
    parsed = []
    for path in files:
        with open(path, encoding="utf-8", errors="replace") as f:
            text = f.read()
        parsed.append((sample_start(text) or 0, path, text))
    for start, path, text in sorted(parsed):
        asked = os.path.basename(path).replace(".sample.txt", "")
        seconds = float((re.search(r"\.(\d+)s$", asked) or re.search(r"()$", asked)).group(1) or 6)
        res = parse_sample(text)
        # `check_1_win_boss.8s` belongs to the run `check_1`; older files carry no run name.
        check = next((c for c in checks if asked.startswith(c.get("_file", "?") + "_")), checks[0] if checks else None)
        screens = sample_screens(start or None, seconds, check)
        where = ", ".join(f"{n} {share * 100:.0f}%" for n, share in screens if share >= 0.1) or f"{asked} (по имени файла)"
        if not res:
            out.append(f"### {where}\n\nне разобрано (`{os.path.basename(path)}`)\n")
            continue
        total = res["total"]
        pct = lambda n: f"{n * 100 / max(1, total):.0f}%"
        out.append(f"### {where}")
        out.append("")
        out.append(f"Файл `{os.path.basename(path)}`, {total} выборок: покой {pct(res['idle'])}, "
                   f"ожидание отрисовки {pct(res['waiting'])}, работа {pct(res['busy'])}.")
        out.append("")
        out.append("| Доля всех выборок | Что это |")
        out.append("|---|---|")
        for label, n in res["wait"]:
            if n * 100 / total >= 1:
                out.append(f"| {n * 100 / total:.0f}% | ожидание: {label} |")
        shown = 0
        for sym, n in res["app"]:
            if n * 100 / total < 0.5 or shown >= 12:
                break
            out.append(f"| {n * 100 / total:.1f}% | `{short_symbol(sym)}` |")
            shown += 1
        out.append("")
    return "\n".join(out)


# ---- report ---------------------------------------------------------------------------------------------

def report(root, sha="", run=""):
    runs, check = load_runs(root)
    summary = summarize(runs)
    any_run = next((r for lst in runs.values() for r in lst), check[0] if check else None)
    out = ["# Замер производительности «Жуки-реставраторы»", ""]
    if any_run:
        out.append(f"Коммит `{sha[:7] or '?'}`, прогон CI {run or '?'}. Симулятор: {any_run.get('deviceName', '?')} "
                   f"({any_run.get('device', '?')}), iOS {any_run.get('os', '?')}, экран {any_run.get('screen', '?')} "
                   f"{any_run.get('screenHz', '?')} Гц, сборка {'Debug' if any_run.get('debug') else 'Release'}.")
        out.append("")
    out.append("Каждое число: медиана прогонов одного варианта на одном коммите. CPU: проценты одного ядра, "
               "установившийся режим экрана (первые 2 с после открытия считаются отдельно, колонка «открытие»).")
    out.append("")
    out.append("| Вариант | Что выключено | Прогонов засчитано |")
    out.append("|---|---|---|")
    for v in [v for v in VARIANT_ORDER if v in summary] + [v for v in summary if v not in VARIANT_ORDER]:
        s = summary[v]
        out.append(f"| {v} | {VARIANT_NOTE.get(v, '')} | {s['good']} из {s['runs']} |")
    out.append("")
    bad = []
    for v, lst in runs.items():
        for r in lst:
            ok, why = valid(r)
            if not ok:
                bad.append(f"- `{r['_file']}`: {why}; заметки: {', '.join(r.get('notes', [])) or 'нет'}")
    if bad:
        out += ["**Не засчитаны:**", ""] + bad + [""]

    if "base" in summary and summary["base"]["good"] > 0:
        out += ["## По экранам, вариант base", "", table_variant(summary, "base"), ""]
        out += ["## Сравнение вариантов: CPU %", "",
                "В скобках разница с base в процентных пунктах; жирным, когда она больше разброса между прогонами.", "",
                table_compare(summary, "cpu", "CPU %"), ""]
        out += ["## Сравнение вариантов: главный поток %", "", table_compare(summary, "cpuMain", "главный поток %"), ""]
        rows = budget_lines(summary)
        out += ["## Бюджет (симулятор)", "",
                f"Покой экрана ≤ {fmt(BUDGET['idle_cpu'], 0)}% CPU, игра ≤ {fmt(BUDGET['play_cpu'], 0)}%, "
                f"победа и окна наград ≤ {fmt(BUDGET['win_cpu'], 0)}%, fps ≥ {fmt(BUDGET['fps'], 0)}, "
                f"кадр в покое экрана ≤ {fmt(BUDGET['freeze_ms'], 0)} мс, открытие экрана ≤ {fmt(BUDGET['open_ms'], 0)} мс, "
                f"память ≤ {fmt(BUDGET['mem_mb'], 0)} МБ.", "",
                "| Экран | Бюджет CPU | CPU base | Итог |", "|---|---|---|---|"]
        for name, limit, cpu, problems in rows:
            verdict = "в бюджете" if not problems else "**вне бюджета:** " + "; ".join(problems)
            out.append(f"| {name} | {fmt(limit, 0) if limit is not None else '–'} | {fmt(cpu)} | {verdict} |")
        out.append("")
        worst = []
        for r in runs.get("base", []):
            for w in r.get("worstFrames", []):
                worst.append((w["ms"], w["segment"], w["t"], r["_file"]))
        worst.sort(reverse=True)
        if worst:
            out += ["## Самые длинные остановки главного потока (base, все прогоны)", "",
                    "| мс | экран | секунда сценария | прогон |", "|---|---|---|---|"]
            for ms, seg, t, f in worst[:12]:
                out.append(f"| {fmt(ms, 0)} | {seg} | {fmt(t)} | {f} |")
            out.append("")
        lv = [r.get("levels", []) for r in runs.get("base", []) if valid(r)[0]]
        if lv:
            out += ["## Уровни бота (base, первый засчитанный прогон)", "",
                    "| уровень | ходов | par | звёзды | секунд | по сохранённому решению |", "|---|---|---|---|---|---|"]
            for l in lv[0]:
                out.append(f"| {l.get('level')} ({l.get('tag')}) | {l.get('moves')} | {l.get('par')} | {l.get('stars')} "
                           f"| {fmt(l.get('seconds'))} | {'нет' if l.get('offScript') else 'да'} |")
            out.append("")
    for v in [v for v in VARIANT_ORDER if v in summary and v != "base"]:
        if summary[v]["good"] > 0:
            out += [f"## По экранам, вариант {v}", "", table_variant(summary, v), ""]
    samples = sample_section(root, check)
    if samples:
        out += [samples, ""]
    return "\n".join(out), summary


def selftest():
    def seg(name, cpu, fps=60.0, wall=10.0):
        w = {"wall": wall, "frames": int(wall * fps), "fps": fps, "hitch33": 0, "hitch100": 0, "dropped": 0,
             "maxFrameMs": 17.0, "cpu": cpu, "cpuMain": cpu * 0.8}
        d = dict(w)
        d.update({"name": name, "enter": dict(w, wall=2.0, maxFrameMs=120.0), "steady": w, "cpuPeak": cpu + 3,
                  "memMB": 200.0, "memMaxMB": 210.0, "threads": 12})
        return d
    def run(cpus, finished=True):
        return {"finished": finished, "inactiveSamples": 0, "notes": [],
                "levels": [{"won": True}] * 3, "segments": [seg("home", cpus[0]), seg("level_boss", cpus[1])]}
    runs = {"base": [run((10, 30)), run((14, 28)), run((30, 31)), run((99, 99), finished=False)],
            "nodecor": [run((4, 29)), run((5, 30)), run((6, 27))]}
    for v, lst in runs.items():
        for i, r in enumerate(lst):
            r["_file"] = f"{v}_{i + 1}"
    s = summarize(runs)
    assert s["base"]["good"] == 3 and s["base"]["runs"] == 4, s["base"]
    assert s["base"]["seg"]["home"]["cpu"] == 14, s["base"]["seg"]["home"]
    assert s["nodecor"]["seg"]["home"]["cpu"] == 5
    assert s["base"]["seg"]["home"]["openMs"] == 120.0
    rows = dict((r[0], r[3]) for r in budget_lines(s))
    assert rows["home"] and "CPU" in rows["home"][0], rows
    assert not rows["level_boss"], rows
    table = table_compare(s)
    assert "(-9.0)" in table and "**" not in table.split("\n")[2], table   # 20-point spread hides a 9-point gain
    text = """Call graph:
    1000 Thread_1   DispatchQueue_1: com.apple.main-thread  (serial)
    + 1000 start  (in dyld) + 1  [0x1]
    +   1000 main  (in BugRestorers) + 1  [0x2]
    +     700 mach_msg2_trap  (in libsystem_kernel.dylib) + 8  [0x3]
    +     300 closure #1 in VisitorsLayer.body.getter  (in BugRestorers) + 4  [0x4]
    +       250 CGContextDrawImage  (in CoreGraphics) + 4  [0x5]
    +       50 BugSprites.draw  (in BugRestorers) + 4  [0x6]
    900 Thread_2
    + 900 start_wqthread  (in libsystem_pthread.dylib) + 8  [0x7]

Total number in stack (recursive counted multiple, when >=5):
"""
    res = parse_sample(text)
    assert res and res["total"] == 1000 and res["idle"] == 700 and res["busy"] == 300, res
    assert res["app"][0] == ("closure #1 in VisitorsLayer.body.getter", 250), res["app"]
    assert ("BugSprites.draw", 50) in res["app"], res["app"]
    text2 = """Date/Time:       2026-12-21 22:07:39.693 +0000
Call graph:
    100 Thread_1: Main Thread   DispatchQueue_<multiple>
    + 100 start  (in dyld) + 1  [0x1]
    +   40 CFRunLoopRun  (in CoreFoundation) + 1  [0x2]
    +   ! 40 mach_msg2_trap  (in libsystem_kernel.dylib) + 8  [0x3]
    +   35 -[_MTLCommandBuffer waitUntilScheduled]  (in Metal) + 1  [0x4]
    +   ! 35 mach_msg2_trap  (in libsystem_kernel.dylib) + 8  [0x5]
    +   25 AG::Graph::UpdateStack::update()  (in AttributeGraph) + 1  [0x6]
    +     25 swift_conformsToProtocol  (in libswiftCore.dylib) + 1  [0x7]
"""
    res = parse_sample(text2)
    assert res["idle"] == 40 and res["waiting"] == 35 and res["busy"] == 25, res
    assert res["app"][0][0].startswith("(система) SwiftUI: пересчёт графа"), res["app"]
    t0 = sample_start(text2)
    assert abs(t0 - 1797890859.693) < 0.01, t0
    chk = {"segments": [{"name": "home", "epoch": t0 - 20, "wall": 18}, {"name": "golden_hall", "epoch": t0 - 2, "wall": 20}]}
    assert sample_screens(t0, 6, chk)[0] == ("golden_hall", 1.0), sample_screens(t0, 6, chk)
    print("selftest ok")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("root", nargs="?")
    ap.add_argument("--sha", default="")
    ap.add_argument("--run", default="")
    ap.add_argument("--json", default="")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        selftest()
        return
    if not a.root:
        ap.error("directory with runs/ is required")
    text, summary = report(a.root, a.sha, a.run)
    print(text)
    if a.json:
        with open(a.json, "w", encoding="utf-8") as f:
            json.dump(summary, f, ensure_ascii=False, indent=1)


if __name__ == "__main__":
    main()
