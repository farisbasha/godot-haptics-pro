#!/usr/bin/env bash
# Builds and runs the hp_patterns unit tests (tests/test_patterns.m) on the macOS host, and additionally in an iOS
# simulator when HP_SIM_UDID is set (booted simulator UDID; the binary runs via `simctl spawn`).
# Environment: DEVELOPER_DIR (Xcode), HP_WORK (build dir, default <repo>/build/native-ios).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
SRC="$HERE/../src"
WORK="${HP_WORK:-$(cd "$HERE/../../.." && pwd)/build/native-ios}/tests"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"
mkdir -p "$WORK"
FLAGS=(-fobjc-arc -fmodules -Wall -Werror -I"$SRC" "$HERE/test_patterns.m" "$SRC/hp_patterns.m"
	-framework Foundation -framework CoreHaptics)

xcrun --sdk macosx clang -mmacosx-version-min=11.0 "${FLAGS[@]}" -o "$WORK/test_patterns_macos"
echo "== macOS host"
"$WORK/test_patterns_macos"

if [[ -n "${HP_SIM_UDID:-}" ]]; then
	xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=13.0 "${FLAGS[@]}" \
		-o "$WORK/test_patterns_sim"
	echo "== iOS simulator $HP_SIM_UDID"
	xcrun simctl spawn "$HP_SIM_UDID" "$WORK/test_patterns_sim"
fi
