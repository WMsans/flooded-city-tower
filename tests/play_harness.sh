#!/usr/bin/env bash
# tests/play_harness.sh: the playground's runner must not call a crashed play a pass, and verbs must survive parts that
# vanish under them. Runs two plays (rendered, background window, ~30 s).
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
bad=0
out="$("$ROOT/tools/play/play.sh" "$ROOT/tests/play/crash.gd")"; code=$?
report="$(echo "$out" | tail -n 1)"
[ $code -ne 0 ] && echo "  ok   a crashed play exits non-zero" || { echo "  FAIL a crashed play exits 0"; bad=1; }
grep -q "Aborted" "$report" && echo "  ok   its report says it aborted" || { echo "  FAIL its report does not say it aborted"; bad=1; }
grep -q "never reached" "$report" && { echo "  FAIL it went on after the error"; bad=1; } || echo "  ok   it stopped at the error"
out="$("$ROOT/tools/play/play.sh" "$ROOT/tests/play/freed_mid_verb.gd")"; code=$?
report="$(echo "$out" | tail -n 1)"
grep -q "^PLAY DONE 2 ok 0 failed" <<< "$out" && [ $code -eq 0 ] && echo "  ok   verbs refuse parts freed mid-verb" \
	|| { echo "  FAIL freed mid-verb: $(echo "$out" | head -n 1), exit $code"; bad=1; }
echo "$bad failed"
exit $bad
