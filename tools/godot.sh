#!/bin/sh
# Runs headless Godot on the demo project under the shared machine lock.
# Usage: tools/godot.sh [--godot /path/to/Godot] <godot args...>
# Default binary: /Applications/Godot.app (4.7.2). Godot 4.3 check: --godot /Volumes/Workspace/GameDev/toolchains/godot-4.3/Godot.app/Contents/MacOS/Godot
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
if [ "${1:-}" = "--godot" ]; then GODOT="$2"; shift 2; fi
LOCK=/Volumes/Workspace/GameDev/work/tilt-flask/godot.lock
if [ -z "${HP_LOCKED:-}" ] && [ -x /usr/bin/lockf ] && [ -d "$(dirname "$LOCK")" ]; then
	exec /usr/bin/lockf -k -t 3600 "$LOCK" "$GODOT" --headless --path "$ROOT/demo" "$@"
fi
exec "$GODOT" --headless --path "$ROOT/demo" "$@"
