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
SLOW="balance sweep" # whole nights in real time, and the behaviour sweep: run them by name
EXTRA=() # what follows `--` goes to every test
names=()
while [ $# -gt 0 ]; do
	if [ "$1" = "--" ]; then shift; EXTRA=("$@"); break; fi
	names+=("$1"); shift
done
set -- ${names[@]+"${names[@]}"}
if [ $# -eq 0 ]; then
	for f in "$ROOT"/tests/test_*.gd; do n="$(basename "$f" .gd)"; n="${n#test_}"; case " $SLOW " in *" $n "*) ;; *) set -- "$@" "$n" ;; esac; done
fi
bad=0
for n in "$@"; do
	echo "== $n"
	out="$(mktemp)"
	perl -e 'alarm shift; exec @ARGV' "$LIMIT" "$GODOT" --headless --path "$ROOT" --script "res://tests/test_$n.gd" -- ${EXTRA[@]+"${EXTRA[@]}"} 2>&1 | tee "$out"
	# Godot exits 0 on a script error, so the output is what decides.
	if ! grep -q '^0 failed$' "$out" || grep -qE 'SCRIPT ERROR|Parse Error|^ERROR:' "$out"; then
		echo "== $n FAILED"; bad=1
	fi
	rm -f "$out"
done
exit $bad
