#!/usr/bin/env bash
# Haptics Pro for Godot: iOS verification without a device. Exit code 0 = all passed.
#   1. Godot export of native/ios/smoke (HapticsPro + the xcframework) built for iOS DEVICE (arm64, unsigned):
#      proves the static library links into a real Godot iOS project (entry symbol, UIKit / CoreHaptics autolink).
#   2. Native simulator harness (tests/sim_app, no Godot): every bridge call, threads, background / foreground.
#   3. Unit tests (tests/test_patterns.m) on the host and inside the simulator.
#   4. Optional (HP_SIM_GODOT=1): the Godot smoke app itself in the simulator. Needs an export template whose
#      simulator libgodot has the simulator's arch: official templates (checked 4.7.2) are x86_64-only, and iOS 26
#      simulator runtimes cannot run x86_64 apps, so this is off by default.
# Core Haptics does not vibrate in the simulator; the calls must run without crashing and report capabilities right.
# Environment: DEVELOPER_DIR, GODOT (default /Applications/Godot.app), HP_WORK (default <repo>/build/native-ios),
#   HP_SIM_UDID (default: first available "iPhone 17 Pro"), GODOT_LOCK (optional lockf file for Godot runs),
#   HP_SIM_ARCH (Godot sim app arch, default arm64).
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
NATIVE="$(cd "$HERE/.." && pwd)"
REPO="$(cd "$HERE/../../.." && pwd)"
WORK="${HP_WORK:-$REPO/build/native-ios}/smoke"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
export DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"
UDID="${HP_SIM_UDID:-$(xcrun simctl list devices available | awk -F'[()]' '/iPhone 17 Pro \(/{print $2; exit}')}"
[[ -n "$UDID" ]] || { echo "no simulator found; set HP_SIM_UDID"; exit 2; }
mkdir -p "$WORK"

run_godot() {
	if [[ -n "${GODOT_LOCK:-}" ]]; then
		/usr/bin/lockf -k -t 3600 "$GODOT_LOCK" "$GODOT" "$@"
	else
		"$GODOT" "$@"
	fi
}
# perl alarm = portable timeout (macOS has no timeout(1)).
with_timeout() { perl -e 'alarm shift; exec @ARGV' "$@"; }

# ---- 1. Godot export + device link
echo "== 1. Godot iOS export + device build (link check)"
rm -rf "$WORK/xcode" && mkdir -p "$WORK/xcode"
run_godot --headless --path "$HERE" --import > "$WORK/import.log" 2>&1 || true
run_godot --headless --path "$HERE" --export-debug "iOS" "$WORK/xcode/HPSmoke.xcodeproj" > "$WORK/export.log" 2>&1 \
	|| { grep -E "ERROR" "$WORK/export.log" | head -20; exit 1; }
xcodebuild -project "$WORK/xcode/HPSmoke.xcodeproj" -scheme HPSmoke -configuration Debug -sdk iphoneos \
	-destination "generic/platform=iOS" -derivedDataPath "$WORK/dd-device" CODE_SIGNING_ALLOWED=NO build \
	> "$WORK/xcodebuild-device.log" 2>&1 \
	|| { grep -E "error:|Undefined|referenced from" "$WORK/xcodebuild-device.log" | head -30; exit 1; }
DEV_BIN="$(find "$WORK/dd-device/Build/Products/Debug-iphoneos" -maxdepth 2 -path '*.app/HPSmoke' | head -1)"
# Captured first: grep -q on a pipe would SIGPIPE nm under pipefail.
SYMS="$(nm "$DEV_BIN" 2>/dev/null)"
LIBS="$(otool -L "$DEV_BIN")"
grep -q " T _haptics_pro_library_init" <<<"$SYMS" || { echo "entry symbol missing in app"; exit 1; }
grep -q "CoreHaptics.framework" <<<"$LIBS" || { echo "CoreHaptics not linked"; exit 1; }
grep -q "UIKit.framework" <<<"$LIBS" || { echo "UIKit not linked"; exit 1; }
echo "device app links: entry symbol present, CoreHaptics + UIKit linked"

# ---- 2. native harness in the simulator
echo "== 2. native bridge harness in simulator $UDID"
APP="$WORK/HPSimHarness.app"
rm -rf "$APP" && mkdir -p "$APP"
cp "$NATIVE/tests/sim_app/Info.plist" "$APP/Info.plist"
xcrun --sdk iphonesimulator clang -arch arm64 -mios-simulator-version-min=13.0 -fobjc-arc -fmodules -Wall -Werror \
	-I"$NATIVE/src" "$NATIVE/tests/sim_app/main.m" "$NATIVE/src/hp_bridge.m" "$NATIVE/src/hp_patterns.m" \
	-o "$APP/HPSimHarness"
codesign --force --sign - "$APP" >/dev/null 2>&1
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b > /dev/null
xcrun simctl install "$UDID" "$APP"
with_timeout 120 xcrun simctl launch --console-pty --terminate-running-process "$UDID" org.hapticspro.simharness \
	> "$WORK/harness.log" 2>&1 || true
grep -a "HPSIM" "$WORK/harness.log" || true
grep -aq "HPSIM done failures=0" <"$WORK/harness.log" || { echo "harness FAILED (log: $WORK/harness.log)"; exit 1; }

# ---- 3. unit tests (host + simulator)
echo "== 3. unit tests"
HP_SIM_UDID="$UDID" "$NATIVE/tests/run_tests.sh"

# ---- 4. optional: Godot smoke app in the simulator
if [[ "${HP_SIM_GODOT:-0}" == "1" ]]; then
	echo "== 4. Godot smoke app in simulator"
	SIM_ARCH="${HP_SIM_ARCH:-arm64}"
	xcodebuild -project "$WORK/xcode/HPSmoke.xcodeproj" -scheme HPSmoke -configuration Debug -sdk iphonesimulator \
		-destination "id=$UDID" -derivedDataPath "$WORK/dd-sim" CODE_SIGNING_ALLOWED=NO ARCHS="$SIM_ARCH" \
		ONLY_ACTIVE_ARCH=NO build > "$WORK/xcodebuild-sim.log" 2>&1 \
		|| { grep -E "error:|Undefined" "$WORK/xcodebuild-sim.log" | head -20; exit 1; }
	GAPP="$(find "$WORK/dd-sim/Build/Products/Debug-iphonesimulator" -maxdepth 1 -name '*.app' | head -1)"
	xcrun simctl install "$UDID" "$GAPP"
	with_timeout 120 xcrun simctl launch --console-pty --terminate-running-process "$UDID" org.hapticspro.smoke \
		> "$WORK/godot-sim.log" 2>&1 || true
	grep -a "HPSMOKE\|SCRIPT ERROR" "$WORK/godot-sim.log" || true
	grep -aq "HPSMOKE done failures=0" "$WORK/godot-sim.log" || { echo "Godot smoke FAILED"; exit 1; }
fi
echo "iOS verification PASSED (simulator $UDID)"
