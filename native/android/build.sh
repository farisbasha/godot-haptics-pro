#!/bin/sh
# Builds the HapticsProAndroid plugin v2 AARs (debug + release) and copies them to
# addons/haptics_pro/android/bin/haptics_pro-{debug,release}.aar, after running the JVM unit tests.
#
# Usage: native/android/build.sh [--no-tests] [--no-lock] [--clean]
# Env:   JAVA_HOME (default Homebrew openjdk@17), ANDROID_HOME / ANDROID_SDK_ROOT (default ~/Library/Android/sdk),
#        GRADLE_USER_HOME (default /Volumes/Workspace/Offload/gradle-home when present, else Gradle's default).
# Toolchain (pinned): Gradle 8.13 wrapper (sha256-checked), AGP 8.7.2, Kotlin 1.9.24, compileSdk 35, minSdk 21,
#        compileOnly org.godotengine:godot:4.3.0.stable.
set -eu
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
TESTS=1
USE_LOCK=1
CLEAN=0
for a in "$@"; do
	case "$a" in
		--no-tests) TESTS=0 ;;
		--no-lock) USE_LOCK=0 ;;
		--clean) CLEAN=1 ;;
		*) echo "unknown option: $a" >&2; exit 2 ;;
	esac
done

if [ -z "${JAVA_HOME:-}" ] && [ -d /opt/homebrew/opt/openjdk@17 ]; then JAVA_HOME=/opt/homebrew/opt/openjdk@17; fi
export JAVA_HOME
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
[ -d "$SDK" ] || { echo "Android SDK not found at $SDK (set ANDROID_HOME)" >&2; exit 1; }
echo "sdk.dir=$SDK" > "$HERE/local.properties"
if [ -z "${GRADLE_USER_HOME:-}" ] && [ -d /Volumes/Workspace/Offload/gradle-home ]; then
	GRADLE_USER_HOME=/Volumes/Workspace/Offload/gradle-home
fi
[ -n "${GRADLE_USER_HOME:-}" ] && export GRADLE_USER_HOME

# Machine-wide heavy-build lock (a directory). Wait while another heavy build holds it.
# Optional machine-wide build lock (a directory path); set HAPTICS_BUILD_LOCK to share a lock with other builds.
LOCK="${HAPTICS_BUILD_LOCK:-}"
HAVE_LOCK=0
release_lock() {
	if [ "$HAVE_LOCK" = 1 ]; then python3 -c "import os; os.rmdir('$LOCK')" 2>/dev/null || true; HAVE_LOCK=0; fi
}
stop_daemons() { (cd "$HERE" && ./gradlew --stop >/dev/null 2>&1) || true; }
cleanup() { stop_daemons; release_lock; }
if [ "$USE_LOCK" = 1 ] && [ -n "$LOCK" ] && [ -d "$(dirname "$LOCK")" ]; then
	n=0
	until mkdir "$LOCK" 2>/dev/null; do
		[ $((n % 12)) = 0 ] && echo "waiting for heavy-build lock $LOCK ..."
		n=$((n + 1)); sleep 10
	done
	HAVE_LOCK=1
fi
trap cleanup EXIT INT TERM

TASKS=""
[ "$CLEAN" = 1 ] && TASKS="clean"
[ "$TESTS" = 1 ] && TASKS="$TASKS :plugin:testDebugUnitTest"
TASKS="$TASKS :plugin:copyAarsToAddon"
cd "$HERE"
# shellcheck disable=SC2086
./gradlew --no-daemon --max-workers=2 --console=plain $TASKS

ls -l "$ROOT/addons/haptics_pro/android/bin/"
