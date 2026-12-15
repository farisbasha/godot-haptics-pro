#!/bin/sh
# Import, compile-check and run the unit tests headless. Exit code != 0 on any failure.
# Usage: tools/test.sh [--godot /path/to/Godot]
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
LOCK=/Volumes/Workspace/GameDev/work/tilt-flask/godot.lock
# Take the shared Godot lock once for the whole run.
if [ -z "${HP_LOCKED:-}" ] && [ -x /usr/bin/lockf ] && [ -d "$(dirname "$LOCK")" ]; then
	HP_LOCKED=1 exec /usr/bin/lockf -k -t 3600 "$LOCK" "$0" "$@"
fi
export HP_LOCKED=1
LOG="${TMPDIR:-/tmp}/haptics_pro_test.log"
"$ROOT/tools/godot.sh" "$@" --import > "$LOG" 2>&1 || true
"$ROOT/tools/godot.sh" "$@" --script res://tests/compile_check.gd >> "$LOG" 2>&1
"$ROOT/tools/godot.sh" "$@" --script res://tests/run_tests.gd >> "$LOG" 2>&1 || { cat "$LOG"; exit 1; }
"$ROOT/tools/godot.sh" "$@" --script res://tests/layout_check.gd >> "$LOG" 2>&1 || { cat "$LOG"; exit 1; }
if grep -nE "SCRIPT ERROR|Parse Error|^ERROR:" "$LOG"; then echo "errors in log: $LOG"; exit 1; fi
grep -E "compile_check|Results|layout " "$LOG"
