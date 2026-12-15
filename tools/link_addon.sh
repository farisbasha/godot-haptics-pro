#!/bin/sh
# (Re)creates demo/addons and demo/tests links to the repo copies. Use --copy where symlinks are unavailable.
set -eu
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
for d in addons tests; do
	if [ -L "$ROOT/demo/$d" ]; then unlink "$ROOT/demo/$d"; fi
	if [ "${1:-}" = "--copy" ]; then
		cp -R "$ROOT/$d" "$ROOT/demo/$d"
	else
		ln -s "../$d" "$ROOT/demo/$d"
	fi
done
echo "demo links ok"
