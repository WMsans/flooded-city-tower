#!/usr/bin/env bash
# tools/perf/fly.sh <label> [--no_cel ...]: flies the fixed route at 2560x1440 without vsync and reports frame times.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="$ROOT/tools/perf/out/$1"; shift
mkdir -p "$OUT"; touch "$ROOT/tools/perf/out/.gdignore"
STAGE="$(mktemp -d)"; trap 'rm -rf "$STAGE"' EXIT
for f in "$ROOT"/* "$ROOT"/.godot; do ln -s "$f" "$STAGE/$(basename "$f")"; done
cat > "$STAGE/override.cfg" <<CFG
[application]
config/name="FCTPlayground"
[display]
window/vsync/vsync_mode=${VSYNC:-0}
window/size/viewport_width=2560
window/size/viewport_height=1440
window/stretch/mode="viewport"
window/stretch/aspect="keep"
CFG
${WRAP:-} timeout 300 "${GODOT:-godot}" --path "$STAGE" --script res://tools/perf/fly.gd -- --out="$OUT" "$@" > "$OUT/godot.log" 2>&1
grep -E '^FLY|SCRIPT ERROR|Using Device' "$OUT/godot.log" || true
python3 "$ROOT/tools/perf/report.py" "$OUT/frames.csv"
