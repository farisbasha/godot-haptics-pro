#!/usr/bin/env bash
# Haptics Pro for Godot: builds the HapticsProIOS GDExtension and installs it into addons/haptics_pro/ios/bin/:
#   libhaptics_pro.ios.template_debug.xcframework    iOS static library (our code + godot-cpp merged):
#   libhaptics_pro.ios.template_release.xcframework    device arm64 + simulator arm64/x86_64 slices
#   libhaptics_pro.macos.dylib                       macOS universal stub (editor / headless: loads, no singleton)
#
# Usage: native/ios/build.sh [all|ios|macos|test]      (default: all = ios + macos + test)
#   test = the godot-free unit tests for the pattern / AHAP conversion (tests/run_tests.sh), host macOS.
#
# Needs macOS with full Xcode (iOS SDK), git and uv (for scons). Environment:
#   DEVELOPER_DIR    Xcode to use (default: xcode-select's). Never changes the system selection.
#   HP_WORK          work dir for the godot-cpp clone, objects, scons venv, tmp (default: <repo>/build/native-ios)
#   HAPTICS_BUILD_LOCK    optional lock DIRECTORY shared with other heavy builds: waits while it exists, removes it after
#   HP_JOBS          scons -j (default 4)
#   HP_TARGETS       godot-cpp targets (default "template_debug template_release")
#   GODOT_CPP_REF    godot-cpp tag (default godot-4.3-stable: the oldest supported Godot; the GDExtension API is
#                    forward compatible, so one binary loads on 4.3 .. 4.7+)
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
REPO="$(cd "$HERE/../.." && pwd)"
BIN="$REPO/addons/haptics_pro/ios/bin"
WORK="${HP_WORK:-$REPO/build/native-ios}"
JOBS="${HP_JOBS:-4}"
TARGETS="${HP_TARGETS:-template_debug template_release}"
GODOT_CPP_REF="${GODOT_CPP_REF:-godot-4.3-stable}"
IOS_MIN="13.0"  # Core Haptics + impactOccurredWithIntensity need iOS 13
WHAT="${1:-all}"

export DEVELOPER_DIR="${DEVELOPER_DIR:-$(xcode-select -p)}"
export TMPDIR="$WORK/tmp"
export UV_CACHE_DIR="$WORK/.uvcache"
mkdir -p "$WORK" "$TMPDIR" "$BIN"

# ---- optional shared heavy-build lock (a directory; mkdir is atomic)
GOT_LOCK=""
release_lock() {
	if [[ -n "$GOT_LOCK" ]]; then
		python3 -c 'import os, sys; os.rmdir(sys.argv[1])' "$HAPTICS_BUILD_LOCK" 2>/dev/null || true
		GOT_LOCK=""
	fi
}
trap release_lock EXIT INT TERM
if [[ -n "${HAPTICS_BUILD_LOCK:-}" && "$WHAT" != "test" ]]; then
	until mkdir "$HAPTICS_BUILD_LOCK" 2>/dev/null; do
		echo "waiting for heavy-build lock $HAPTICS_BUILD_LOCK ..."
		sleep 20
	done
	GOT_LOCK=1
fi

if [[ "$WHAT" == "test" ]]; then
	exec "$HERE/tests/run_tests.sh"
fi

# ---- toolchain: godot-cpp checkout + scons venv
if [[ ! -d "$WORK/godot-cpp" ]]; then
	git clone --depth 1 --branch "$GODOT_CPP_REF" https://github.com/godotengine/godot-cpp.git "$WORK/godot-cpp"
fi
if [[ ! -x "$WORK/venv/bin/scons" ]]; then
	uv venv -q "$WORK/venv" && uv pip install -q --python "$WORK/venv/bin/python" scons
fi
SCONS="$WORK/venv/bin/scons"
TOOLCHAIN="$DEVELOPER_DIR/Toolchains/XcodeDefault.xctoolchain"

# Sources are mirrored into the work dir so .o / .sconsign files never land in the repo.
SRC="$WORK/build_src"
rm -rf "$SRC" && mkdir -p "$SRC"
cp -R "$HERE/src" "$HERE/SConstruct" "$HERE/build_profile.json" "$SRC/"
OUT="$WORK/out"
COMMON=(-C "$SRC" -j"$JOBS" godot_cpp="$WORK/godot-cpp" build_profile="$SRC/build_profile.json"
	debug_symbols=no optimize=size out="$OUT")

if [[ "$WHAT" == "ios" || "$WHAT" == "all" ]]; then
	DEVICE_SDK="$(xcrun --sdk iphoneos --show-sdk-path)"
	SIM_SDK="$(xcrun --sdk iphonesimulator --show-sdk-path)"
	for T in $TARGETS; do
		"$SCONS" "${COMMON[@]}" target="$T" platform=ios arch=arm64 ios_simulator=no ios_min_version="$IOS_MIN" \
			IOS_TOOLCHAIN_PATH="$TOOLCHAIN" IOS_SDK_PATH="$DEVICE_SDK"
		"$SCONS" "${COMMON[@]}" target="$T" platform=ios arch=universal ios_simulator=yes ios_min_version="$IOS_MIN" \
			IOS_TOOLCHAIN_PATH="$TOOLCHAIN" IOS_SDK_PATH="$SIM_SDK"
		# One static archive per slice = our objects + godot-cpp, so the .gdextension needs no [dependencies].
		mkdir -p "$OUT/device-$T" "$OUT/simulator-$T"
		DEV_A="$OUT/device-$T/libhaptics_pro.a"
		SIM_A="$OUT/simulator-$T/libhaptics_pro.a"
		xcrun libtool -static -o "$DEV_A" "$OUT/libhaptics_pro_objs.ios.$T.arm64.a" \
			"$WORK/godot-cpp/bin/libgodot-cpp.ios.$T.arm64.a"
		xcrun libtool -static -o "$SIM_A" "$OUT/libhaptics_pro_objs.ios.$T.universal.simulator.a" \
			"$WORK/godot-cpp/bin/libgodot-cpp.ios.$T.universal.simulator.a"
		xcrun strip -S -x "$DEV_A" "$SIM_A" 2>/dev/null || true
		XCF="$BIN/libhaptics_pro.ios.$T.xcframework"
		rm -rf "$XCF"
		xcodebuild -create-xcframework -library "$DEV_A" -library "$SIM_A" -output "$XCF" >/dev/null
		echo "built $XCF"
	done
fi

if [[ "$WHAT" == "macos" || "$WHAT" == "all" ]]; then
	"$SCONS" "${COMMON[@]}" target=template_release platform=macos arch=universal macos_deployment_target=10.13
	cp "$OUT/libhaptics_pro.macos.template_release.dylib" "$BIN/libhaptics_pro.macos.dylib"
	xcrun strip -x "$BIN/libhaptics_pro.macos.dylib"
	codesign --force --sign - "$BIN/libhaptics_pro.macos.dylib" >/dev/null 2>&1 || true
	echo "built $BIN/libhaptics_pro.macos.dylib"
fi

if [[ "$WHAT" == "all" ]]; then
	release_lock
	"$HERE/tests/run_tests.sh"
fi
du -sh "$BIN"/* 2>/dev/null || true
