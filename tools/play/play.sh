#!/usr/bin/env bash
# tools/play/play.sh <script> [--seed N]: plays tools/play/scripts/<script>.gd (or a path to a .gd) in the real game,
# rendered in a window that never takes focus (niri: app-id FCTPlayground, open-focused false), and prints the path of
# its report. Exits 0 when the play finished, 1 when it timed out or died.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
GODOT="${GODOT:-godot}"
LIMIT="${LIMIT:-600}" # seconds a play may take
[ $# -ge 1 ] || { echo "usage: $0 <script> [--seed N]" >&2; exit 2; }
SCRIPT="$1"; shift
SEED=7
while [ $# -gt 0 ]; do
	case "$1" in --seed) SEED="$2"; shift 2 ;; *) echo "unknown argument $1" >&2; exit 2 ;; esac
done
case "$SCRIPT" in
	*.gd) SRC="$(realpath "$SCRIPT")" ;;
	*) SRC="$ROOT/tools/play/scripts/$SCRIPT.gd" ;;
esac
[ -f "$SRC" ] || { echo "no such script: $SRC" >&2; exit 2; }
case "$SRC" in "$ROOT"/*) RES="res://${SRC#"$ROOT"/}" ;; *) echo "the script must be inside the project" >&2; exit 2 ;; esac
NAME="$(basename "$SRC" .gd)"
OUT="$ROOT/tools/play/out/$NAME/$(date +%Y%m%d-%H%M%S)-$$"
mkdir -p "$OUT"
touch "$ROOT/tools/play/out/.gdignore" # screenshots are output, not game assets: the editor must not import them

# A new class_name is unknown until the class cache is rebuilt (as tests/run.sh).
CACHE="$ROOT/.godot/global_script_class_cache.cfg"
if [ ! -f "$CACHE" ] || [ -n "$(find "$ROOT/game" "$ROOT/tools" "$ROOT/addons" -name '*.gd' -newer "$CACHE" -print -quit)" ]; then
	"$GODOT" --headless --path "$ROOT" --editor --quit > /dev/null 2>&1 || true
fi

# The game under another name and its own window settings, without touching the project: a folder of links to it,
# plus an override.cfg that only this run reads.
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/fct-play.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
for f in "$ROOT"/* "$ROOT"/.godot; do ln -s "$f" "$STAGE/$(basename "$f")"; done
cat > "$STAGE/override.cfg" <<'CFG'
[application]
config/name="FCTPlayground"
run/max_fps=120
[display]
window/vsync/vsync_mode=0
window/size/viewport_width=1280
window/size/viewport_height=720
window/stretch/mode="viewport"
window/stretch/aspect="keep"
CFG

perl -e 'alarm shift; exec @ARGV' "$LIMIT" "$GODOT" --path "$STAGE" --fixed-fps 60 --script "$RES" \
	-- --out="$OUT" --seed="$SEED" > "$OUT/godot.log" 2>&1
code=$?
ok=0
grep -q '^PLAY DONE' "$OUT/godot.log" && ok=1
if [ $ok -eq 0 ] && ! grep -q '^PLAY ABORTED' "$OUT/godot.log"; then
	printf '\n## Did not finish\n\nGodot exited with %s (timeout after %ss is 142). Tail of godot.log:\n\n```\n%s\n```\n' \
		"$code" "$LIMIT" "$(tail -n 30 "$OUT/godot.log")" >> "$OUT/report.md"
fi
errs="$(grep -E 'SCRIPT ERROR|^ERROR:' "$OUT/godot.log" | sort | uniq -c | sort -rn | head -n 40)"
if [ -n "$errs" ]; then
	printf '\n## Engine errors (godot.log, counted)\n\n```\n%s\n```\n' "$errs" >> "$OUT/report.md"
fi
grep -E '^PLAY (DONE|ABORTED)' "$OUT/godot.log" || true
echo "$OUT/report.md"
[ $ok -eq 1 ]
