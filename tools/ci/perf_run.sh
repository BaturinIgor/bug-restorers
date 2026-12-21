#!/bin/bash
# CI modes `perf` and `motion` of .github/workflows/ios.yml: runs the app's own scenario (launch argument
# -perf, BugRestorers/App/PerfProbe.swift) on a booted simulator and collects what it wrote.
#
#   perf_run.sh perf     one check run (screenshots of every screen + `sample` call graphs, not counted), then
#                        PERF_ROUNDS (3) runs of every variant in PERF_VARIANTS, interleaved, each on a fresh
#                        install; tools/perf_report.py turns the JSONs into REPORT.md (medians).
#   perf_run.sh motion   one run with -motion under `simctl io recordVideo`; tools/motion_sheets.py cuts the
#                        video into storyboard sheets.
#
# Needs: PERF_SIM (simulator udid), PERF_APP (path of the Release .app), BUNDLE_ID, RUNNER_TEMP.
# Output: $RUNNER_TEMP/perf-out (pushed to branch perf-results / motion-frames by the workflow).
set -uo pipefail

MODE=${1:-perf}
SIM=${PERF_SIM:?PERF_SIM is not set}
APP=${PERF_APP:?PERF_APP is not set}
BID=${BUNDLE_ID:?BUNDLE_ID is not set}
ROUNDS=${PERF_ROUNDS:-3}
VARIANTS=${PERF_VARIANTS:-"base nojuice mute nosound nodecor"}
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
OUT="${RUNNER_TEMP:-/tmp}/perf-out"
rm -rf "$OUT"
mkdir -p "$OUT/runs" "$OUT/shots" "$OUT/samples"
STAMP="${RUNNER_TEMP:-/tmp}/perf-start.stamp"
touch "$STAMP"

xcrun simctl boot "$SIM" 2>/dev/null || true
xcrun simctl bootstatus "$SIM" -b
xcrun simctl list devices | grep "$SIM" || true

# Screens worth a call graph in the check run (seconds to sample).
sample_seconds() {
  case "$1" in
    home|golden_hall|album|shop|greenhouse|events|pack_open) echo 6 ;;
    level_*) echo 8 ;;
    win_*) echo 4 ;;
    home_end) echo 5 ;;
    *) echo 0 ;;
  esac
}

# run_once <name> <watch 0|1> <launch args...>: fresh install, one scenario, result -> $OUT/runs/<name>.json
run_once() {
  local name=$1 watch=$2
  shift 2
  xcrun simctl terminate "$SIM" "$BID" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$SIM" "$BID" >/dev/null 2>&1 || true
  xcrun simctl install "$SIM" "$APP" || { echo "::error::install failed"; return 1; }
  local line pid data dir deadline last="" now n=0 secs
  line=$(xcrun simctl launch "$SIM" "$BID" -perf "$@") || { echo "::error::launch failed"; return 1; }
  pid=${line##*: }
  data=$(xcrun simctl get_app_container "$SIM" "$BID" data)
  dir="$data/Documents/perf"
  echo "== $name: pid $pid, args: -perf $*"
  deadline=$((SECONDS + 660))
  while [ ! -f "$dir/done.txt" ]; do
    if [ $SECONDS -ge $deadline ]; then echo "::warning::$name: no result after 660 s"; break; fi
    if ! kill -0 "$pid" 2>/dev/null; then echo "::warning::$name: the app is gone (crash?)"; break; fi
    if [ "$watch" = 1 ]; then
      now=$(cat "$dir/now.txt" 2>/dev/null || true)
      if [ -n "$now" ] && [ "$now" != "$last" ]; then
        last=$now
        n=$((n + 1))
        sleep 2.5
        xcrun simctl io "$SIM" screenshot --type=jpeg "$OUT/shots/$(printf %02d "$n")_$now.jpg" >/dev/null 2>&1 \
          && sips -Z 1100 "$OUT/shots/$(printf %02d "$n")_$now.jpg" >/dev/null 2>&1
        secs=$(sample_seconds "$now")
        if [ "$secs" != 0 ] && [ ! -f "$OUT/samples/$now.sample.txt" ]; then
          sample "$pid" "$secs" 1 -file "$OUT/samples/$now.raw.txt" >/dev/null 2>&1 \
            || echo "::warning::sample failed on $now"
          if [ -f "$OUT/samples/$now.raw.txt" ]; then
            # Drop the binary image list, demangle Swift names.
            sed '/^Binary Images:/,$d' "$OUT/samples/$now.raw.txt" | xcrun swift-demangle --simplified \
              > "$OUT/samples/$now.sample.txt" 2>/dev/null || cp "$OUT/samples/$now.raw.txt" "$OUT/samples/$now.sample.txt"
            rm -f "$OUT/samples/$now.raw.txt"
          fi
        fi
        continue
      fi
    fi
    sleep 1
  done
  sleep 1
  if [ -f "$dir/perf.json" ]; then cp "$dir/perf.json" "$OUT/runs/$name.json"; else echo "::warning::$name: no perf.json"; fi
  xcrun simctl terminate "$SIM" "$BID" >/dev/null 2>&1 || true
  python3 - "$OUT/runs/$name.json" <<'PY' || true
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception as e:
    print("   no readable result:", e); sys.exit(0)
seg = {s["name"]: s for s in d.get("segments", [])}
def cpu(n):
    s = seg.get(n)
    return "-" if not s else str((s.get("steady") or s).get("cpu"))
print("   finished=%s total=%ss levels=%s home=%s%% hall=%s%% boss=%s%% notes=%s" % (
    d.get("finished"), d.get("totalSeconds"), [(l["level"], l["won"], l["stars"]) for l in d.get("levels", [])],
    cpu("home"), cpu("golden_hall"), cpu("level_boss"), d.get("notes")))
PY
}

# Results so far -> branch perf-results, folder wip/ (the job log cannot be read while the job runs, and a full
# perf run takes over an hour: the check run is worth seeing after its first minutes).
publish_wip() {
  [ -n "${PERF_PUSH_URL:-}" ] || return 0
  local tmp="${RUNNER_TEMP:-/tmp}/perf-wip"
  rm -rf "$tmp"
  git clone -q --depth 1 --branch perf-results "$PERF_PUSH_URL" "$tmp" 2>/dev/null || { mkdir -p "$tmp" && git -C "$tmp" init -q -b perf-results; }
  rm -rf "$tmp/wip" && mkdir -p "$tmp/wip" && cp -R "$OUT/." "$tmp/wip/"
  ( cd "$tmp" && git add -A && git -c user.name=ci -c user.email=ci@users.noreply.github.com commit -qm "wip: $1 (${GITHUB_SHA:-})" \
      && git push -q "$PERF_PUSH_URL" HEAD:perf-results ) >/dev/null 2>&1 || echo "::warning::wip push failed"
}

flags_for() {
  case "$1" in
    base) ;;
    *) echo "-$1" ;;
  esac
}

collect_crashes() {
  mkdir -p "$OUT/crashes"
  find ~/Library/Logs/DiagnosticReports -name 'BugRestorers*' -newer "$STAMP" -exec cp {} "$OUT/crashes/" \; 2>/dev/null || true
  rmdir "$OUT/crashes" 2>/dev/null || true
}

if [ "$MODE" = perf ]; then
  # Check run: proves every step shows the screen it claims (screenshots) and says whose code keeps the main
  # thread busy (call graphs). `sample` suspends the process, so this run is never part of the medians.
  # shellcheck disable=SC2046
  run_once check_0 1
  python3 "$ROOT/tools/perf_report.py" "$OUT" > "$OUT/REPORT.md" 2>&1 || true
  publish_wip "check run"
  if ! grep -q '"finished": *true' "$OUT/runs/check_0.json" 2>/dev/null; then
    # A scenario that does not reach its end would burn the whole job limit: stop here with the evidence.
    echo "::error::the check run did not finish the scenario; see wip/ in branch perf-results"
    collect_crashes
    exit 1
  fi
  for round in $(seq 1 "$ROUNDS"); do
    for v in $VARIANTS; do
      # shellcheck disable=SC2046
      run_once "${v}_${round}" 0 $(flags_for "$v")
    done
    [ "$round" = 1 ] && publish_wip "round 1"
  done
  collect_crashes
  python3 "$ROOT/tools/perf_report.py" "$OUT" --sha "${GITHUB_SHA:-}" --run "${GITHUB_RUN_NUMBER:-}" \
    --json "$OUT/summary.json" > "$OUT/REPORT.md"
  cat "$OUT/REPORT.md"
  [ -n "${GITHUB_STEP_SUMMARY:-}" ] && head -c 900000 "$OUT/REPORT.md" >> "$GITHUB_STEP_SUMMARY"
  ls "$OUT/runs" | wc -l
  # At least the base variant must have produced numbers.
  ls "$OUT/runs"/base_*.json >/dev/null 2>&1 || { echo "::error::no base results"; exit 1; }
else
  command -v ffmpeg >/dev/null || brew install ffmpeg >/dev/null 2>&1 || echo "::warning::ffmpeg is not available"
  xcrun simctl terminate "$SIM" "$BID" >/dev/null 2>&1 || true
  xcrun simctl uninstall "$SIM" "$BID" >/dev/null 2>&1 || true
  VIDEO="${RUNNER_TEMP:-/tmp}/motion_full.mp4"
  rm -f "$VIDEO"
  xcrun simctl io "$SIM" recordVideo --codec=h264 --force "$VIDEO" 2> "$OUT/record.log" &
  REC=$!
  for _ in $(seq 1 40); do grep -q "Recording started" "$OUT/record.log" 2>/dev/null && break; sleep 0.5; done
  VSTART=$(python3 -c 'import time; print("%.3f" % time.time())')
  echo "recording started at $VSTART"
  run_once motion_1 0 -motion
  sleep 1
  VEND=$(python3 -c 'import time; print("%.3f" % time.time())')
  kill -INT "$REC" 2>/dev/null || true
  wait "$REC" 2>/dev/null || true
  collect_crashes
  ls -la "$VIDEO" || echo "::warning::no video"
  if [ -f "$VIDEO" ] && command -v ffmpeg >/dev/null; then
    python3 "$ROOT/tools/motion_sheets.py" --video "$VIDEO" --perf "$OUT/runs/motion_1.json" \
      --video-start "$VSTART" --video-end "$VEND" --out "$OUT" || echo "::warning::storyboards failed"
  fi
  ls "$OUT"
  ls "$OUT"/sheets/*.jpg >/dev/null 2>&1 || { echo "::error::no storyboard sheets"; exit 1; }
fi
