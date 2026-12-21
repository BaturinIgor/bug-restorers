#!/usr/bin/env python3
"""Cuts the screen recording of CI mode `motion` into storyboard sheets (contact sheets of frames).

    python3 tools/motion_sheets.py --video motion.mp4 --perf motion_1.json --video-start <epoch> --out <dir>
    python3 tools/motion_sheets.py --selftest

The app writes the wall-clock start of every scenario step into its result (PerfProbe, `segments[].epoch`);
the CI job notes when the recording started. A clip is "step + offset, duration, frames per second"; every
clip becomes one JPEG sheet in <dir>/sheets, frames in reading order with the time printed by the file name
table in <dir>/SHEETS.md. A small copy of the whole video goes to <dir>/motion_small.mp4.
"""

import argparse
import json
import os
import subprocess
import sys

# (sheet, step, offset from the step's start in seconds, duration, fps, columns, what the reviewer looks at)
CLIPS = [
    ("reward_flight", "reward_flight", 0.3, 3.0, 8, 6, "полёт наград в счётчики шапки: старт, дуга, приземление, подскок счётчика"),
    ("golden_hall_open", "golden_hall", -0.2, 3.0, 8, 6, "открытие Золотого зала: появление, посетители"),
    ("golden_hall_idle", "golden_hall", 3.0, 4.5, 4, 6, "Золотой зал в покое: посетители, пылинки, блики"),
    ("level_regular_moves", "level_regular", 1.5, 6.0, 6, 6, "обычный уровень: выбор жука, поедание, комбо"),
    ("level_mech_moves", "level_mech", 1.5, 6.0, 6, 6, "уровень с замками и смолой: ходы"),
    ("boss_start", "level_boss", -0.3, 4.5, 8, 6, "вход на босса: переход, рамка, плашка"),
    ("boss_moves", "level_boss", 6.0, 6.0, 6, 6, "босс: ходы"),
    ("win_regular_reveal", "win_regular", -3.0, 4.5, 8, 6, "последний укус, раскрытие фрагмента, выход экрана победы"),
    ("win_regular", "win_regular", 0.0, 6.0, 6, 6, "экран победы: звёзды, монеты, кнопки"),
    ("win_mech", "win_mech", -3.0, 9.0, 4, 6, "победа (уровень с механиками): раскрытие и экран победы"),
    ("win_boss_reveal", "win_boss", -3.0, 4.5, 8, 6, "победа над боссом: раскрытие"),
    ("win_boss", "win_boss", 0.0, 6.0, 6, 6, "победа над боссом: экран победы"),
    ("pack_open", "pack_open", -0.2, 4.5, 8, 6, "экран пака: появление (само раскрытие требует нажатия, см. отчёт)"),
    ("album", "album", -0.2, 3.0, 8, 6, "альбом: переход на вкладку"),
    ("shop", "shop", -0.2, 3.0, 8, 6, "магазин: переход на вкладку"),
    ("greenhouse", "greenhouse", -0.2, 4.5, 8, 6, "теплица: открытие, растения"),
    ("events", "events", -0.2, 3.0, 8, 6, "ивенты: переход на вкладку"),
]
FRAME_WIDTH = 236


def plan(segments, video_start, video_length=None):
    """[(sheet, start in the video, duration, fps, columns, rows, note)] for the steps present in the result.
    Popups after wins (popup_*) get a sheet each."""
    by_name = {}
    for s in segments:
        by_name.setdefault(s["name"], s)
    clips = list(CLIPS)
    for s in segments:
        if s["name"].startswith("popup_"):
            clips.append((s["name"], s["name"], -0.3, 4.5, 8, 6, "окно после победы: появление"))
    out = []
    for sheet, step, offset, duration, fps, cols, note in clips:
        seg = by_name.get(step)
        if not seg:
            continue
        start = seg["epoch"] - video_start + offset
        if start < 0:
            duration += start
            start = 0
        if video_length is not None:
            duration = min(duration, video_length - start)
        if duration <= 0.3:
            continue
        frames = max(1, int(round(duration * fps)))
        rows = (frames + cols - 1) // cols
        out.append((sheet, round(start, 2), round(duration, 2), fps, cols, rows, note))
    return out


def video_length(path):
    try:
        r = subprocess.run(["ffprobe", "-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", path],
                           capture_output=True, text=True, timeout=60)
        return float(r.stdout.strip())
    except Exception:
        return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--video")
    ap.add_argument("--perf")
    ap.add_argument("--video-start", type=float)
    ap.add_argument("--out")
    ap.add_argument("--selftest", action="store_true")
    a = ap.parse_args()
    if a.selftest:
        segs = [{"name": "reward_flight", "epoch": 110.0}, {"name": "win_boss", "epoch": 200.0},
                {"name": "popup_boss_painting_complete", "epoch": 209.5}]
        p = plan(segs, 100.0, video_length=111.0)
        names = [c[0] for c in p]
        assert names == ["reward_flight", "win_boss_reveal", "win_boss", "popup_boss_painting_complete"], names
        assert p[0][1] == 10.3 and p[0][2] == 3.0 and p[0][5] == 4, p[0]
        assert p[-1][2] == 1.8, p[-1]          # cut at the end of the video
        print("selftest ok")
        return
    with open(a.perf, encoding="utf-8") as f:
        result = json.load(f)
    sheets = os.path.join(a.out, "sheets")
    os.makedirs(sheets, exist_ok=True)
    length = video_length(a.video)
    rows_md = ["# Раскадровки движения", "",
               f"Запись автосценария (`-perf -motion`), длина {length or '?'} с. Кадры идут слева направо, сверху вниз.", "",
               "| Лист | Что смотреть | Секунда записи | Длина, с | Кадров в секунду |", "|---|---|---|---|---|"]
    made = 0
    for sheet, start, duration, fps, cols, rows, note in plan(result.get("segments", []), a.video_start, length):
        target = os.path.join(sheets, f"{sheet}.jpg")
        vf = f"fps={fps},scale={FRAME_WIDTH}:-2,tile={cols}x{rows}:padding=6:margin=6:color=0x202020"
        cmd = ["ffmpeg", "-y", "-loglevel", "error", "-ss", str(start), "-t", str(duration), "-i", a.video,
               "-vf", vf, "-frames:v", "1", "-q:v", "4", target]
        r = subprocess.run(cmd, capture_output=True, text=True)
        if r.returncode != 0 or not os.path.exists(target):
            print(f"{sheet}: ffmpeg failed: {r.stderr.strip()[:300]}", file=sys.stderr)
            continue
        made += 1
        rows_md.append(f"| [{sheet}](sheets/{sheet}.jpg) | {note} | {start} | {duration} | {fps} |")
    with open(os.path.join(a.out, "SHEETS.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(rows_md) + "\n")
    small = os.path.join(a.out, "motion_small.mp4")
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", a.video, "-vf", "fps=30,scale=360:-2",
                    "-c:v", "libx264", "-crf", "30", "-preset", "veryfast", "-an", small], capture_output=True)
    print(f"{made} sheets")
    if made == 0:
        sys.exit(1)


if __name__ == "__main__":
    main()
