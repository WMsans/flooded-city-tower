#!/usr/bin/env bash
# tests/run.sh [name...]: runs tests/test_<name>.gd headless, all of them when none is named. Non-zero on any failure.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
GODOT="${GODOT:-godot}"
LIMIT="${LIMIT:-600}" # seconds a test may take
CACHE="$ROOT/.godot/global_script_class_cache.cfg"
# A new class_name is unknown until the class cache is rebuilt.
if [ ! -f "$CACHE" ] || [ -n "$(find "$ROOT/game" "$ROOT/tests" "$ROOT/addons" -name '*.gd' -newer "$CACHE" -print -quit)" ]; then
	"$GODOT" --headless --path "$ROOT" --editor --quit > /dev/null 2>&1 || true
fi
if [ $# -eq 0 ]; then
	for f in "$ROOT"/tests/test_*.gd; do n="$(basename "$f" .gd)"; set -- "$@" "${n#test_}"; done
fi
bad=0
for n in "$@"; do
	echo "== $n"
	out="$(mktemp)"
	perl -e 'alarm shift; exec @ARGV' "$LIMIT" "$GODOT" --headless --path "$ROOT" --script "res://tests/test_$n.gd" 2>&1 | tee "$out"
	# Godot exits 0 on a script error, so the output is what decides.
	if ! grep -q '^0 failed$' "$out" || grep -qE 'SCRIPT ERROR|Parse Error|^ERROR:' "$out"; then
		echo "== $n FAILED"; bad=1
	fi
	rm -f "$out"
done
exit $bad
