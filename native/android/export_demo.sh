#!/bin/sh
# Verifies the Android packaging end to end: copies demo/ + addons/ to a scratch dir (the repo stays clean),
# writes a Gradle-build Android export preset, installs the Android build template and exports a debug APK.
# Then checks the APK for the plugin v2 meta-data, the VIBRATE permission and the plugin class.
#
# Usage: native/android/export_demo.sh [--release] [--godot <bin>] [--out <dir>]
# Needs: built AARs (native/android/build.sh), Godot export templates for the editor version,
#        editor settings with Android SDK + debug keystore. Runs under the shared Godot lock and the heavy-build lock.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
OUT="${OUT:-/Volumes/Workspace/Scratch/haptics-pro-android-export}"
MODE=debug
while [ $# -gt 0 ]; do
	case "$1" in
		--release) MODE=release ;;
		--godot) GODOT="$2"; shift ;;
		--out) OUT="$2"; shift ;;
		*) echo "unknown option: $1" >&2; exit 2 ;;
	esac
	shift
done
[ -f "$ROOT/addons/haptics_pro/android/bin/haptics_pro-$MODE.aar" ] || { echo "AAR missing: run native/android/build.sh" >&2; exit 1; }
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
JAVA_HOME="${JAVA_HOME:-/opt/homebrew/opt/openjdk@17}"
export JAVA_HOME ANDROID_HOME="$SDK"
if [ -z "${GRADLE_USER_HOME:-}" ] && [ -d /Volumes/Workspace/Offload/gradle-home ]; then
	export GRADLE_USER_HOME=/Volumes/Workspace/Offload/gradle-home
fi

PROJ="$OUT/project"
mkdir -p "$PROJ"
# fresh copy of sources; keep android/build (template) and .godot between runs
rsync -a --delete --exclude .godot --exclude android --exclude export_presets.cfg --exclude build \
	"$ROOT/demo/" "$PROJ/" --copy-links
rsync -a --delete "$ROOT/addons/" "$PROJ/addons/"
rm -f "$PROJ/tests" 2>/dev/null || true
# Android export needs ETC2/ASTC import; add it to the scratch copy if the demo does not set it.
if ! grep -q "import_etc2_astc" "$PROJ/project.godot"; then
	printf '\ntextures/vram_compression/import_etc2_astc=true\n' >> "$PROJ/project.godot"
fi
cat > "$PROJ/export_presets.cfg" <<PRESET
[preset.0]

name="Android"
platform="Android"
runnable=true
export_filter="all_resources"
include_filter=""
exclude_filter="tests/*"
export_path="build/haptics_pro_demo-$MODE.apk"

[preset.0.options]

gradle_build/use_gradle_build=true
gradle_build/export_format=0
gradle_build/min_sdk=""
gradle_build/target_sdk=""
architectures/armeabi-v7a=false
architectures/arm64-v8a=true
architectures/x86=false
architectures/x86_64=false
version/code=1
version/name="0.1.0"
package/unique_name="com.hapticspro.demo"
package/name="Haptics Pro Demo"
package/signed=true
permissions/vibrate=false
PRESET
mkdir -p "$PROJ/build"

# Optional machine-wide build lock (a directory path); set HAPTICS_BUILD_LOCK to share a lock with other builds.
LOCK="${HAPTICS_BUILD_LOCK:-}"
HAVE_LOCK=0
cleanup() {
	if [ -d "$PROJ/android/build" ]; then (cd "$PROJ/android/build" && ./gradlew --stop >/dev/null 2>&1) || true; fi
	if [ "$HAVE_LOCK" = 1 ]; then python3 -c "import os; os.rmdir('$LOCK')" 2>/dev/null || true; fi
}
trap cleanup EXIT INT TERM
if [ -n "$LOCK" ] && [ -d "$(dirname "$LOCK")" ]; then
	until mkdir "$LOCK" 2>/dev/null; do echo "waiting for heavy-build lock ..."; sleep 15; done
	HAVE_LOCK=1
fi

run_godot() {
	if [ -x /usr/bin/lockf ] && [ -d /Volumes/Workspace/GameDev/work/tilt-flask ]; then
		/usr/bin/lockf -k -t 3600 /Volumes/Workspace/GameDev/work/tilt-flask/godot.lock "$GODOT" --headless --path "$PROJ" "$@"
	else
		"$GODOT" --headless --path "$PROJ" "$@"
	fi
}
run_godot --import >/dev/null 2>&1 || true
# --install-android-build-template only acts together with an --export-* command.
INSTALL=""
[ -f "$PROJ/android/build/build.gradle" ] || INSTALL="--install-android-build-template"
APK="$PROJ/build/haptics_pro_demo-$MODE.apk"
rm -f "$APK"
# shellcheck disable=SC2086
run_godot $INSTALL "--export-$MODE" Android "$APK"
[ -f "$APK" ] || { echo "export failed: no APK" >&2; exit 1; }

AAPT="$(ls -d "$SDK"/build-tools/*/aapt 2>/dev/null | sort -V | tail -1)"
echo "== APK: $APK ($(du -h "$APK" | cut -f1))"
"$AAPT" dump xmltree "$APK" AndroidManifest.xml | grep -E "VIBRATE|plugin.v2.HapticsProAndroid|com.hapticspro.godot" || { echo "manifest check FAILED" >&2; exit 1; }
DEX="$(ls -d "$SDK"/build-tools/*/dexdump 2>/dev/null | sort -V | tail -1)"
TMP="$OUT/dexcheck"; rm -rf "$TMP"; mkdir -p "$TMP"; (cd "$TMP" && unzip -q -o "$APK" 'classes*.dex')
for d in "$TMP"/classes*.dex; do "$DEX" "$d" 2>/dev/null | grep -m1 "Lcom/hapticspro/godot/HapticsProAndroid;" && FOUND=1 || true; done
[ "${FOUND:-0}" = 1 ] || { echo "plugin class missing from dex" >&2; exit 1; }
echo "export check OK"
