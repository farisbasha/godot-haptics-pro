# HapticsProIOS: native iOS bridge (GDExtension)

Sources of `addons/haptics_pro/ios/` (bridge v1). Game code never calls it directly: the `HapticsPro` autoload
detects it with `Engine.has_singleton("HapticsProIOS")`.

| File | What |
|---|---|
| `src/haptics_pro_ios.h/.cpp` | Godot class `HapticsProIOS` (godot-cpp): bound methods, signals `haptics_error`, `engine_reset` |
| `src/register_types.cpp` | entry symbol `haptics_pro_library_init`; registers the class, and the engine singleton on iOS only |
| `src/hp_bridge.h/.m` | C facade + Objective-C bridge: UIKit feedback generators, `CHHapticEngine` lifecycle, players |
| `src/hp_patterns.h/.m` | pure Core Haptics conversion: quadruples -> `CHHapticPattern`, AHAP JSON sanitising, clamps |
| `tests/test_patterns.m`, `tests/run_tests.sh` | unit tests for `hp_patterns` (macOS host, optional iOS simulator) |
| `tests/stub_check.gd` | headless check of the macOS stub (run with `tools/godot.sh --script`) |
| `tests/sim_app/` | native iOS simulator harness for the bridge (no Godot) |
| `smoke/` | tiny Godot project + `run_sim.sh`: device link check, simulator harness, unit tests |

## Behaviour
- Every call is non-blocking and safe from any thread. UIKit generators and the `CHHapticEngine` are touched on the
  main thread only (calls from other threads are dispatched there).
- Generators are created lazily and re-prepared after every effect; `prepare()` warms all of them and starts the
  engine asynchronously.
- `CHHapticEngine`: created lazily, `playsHapticsOnly` (never touches Godot's audio session), auto shutdown on.
  Stopped / reset handlers mark it stopped and it restarts before the next effect; a reset also emits `engine_reset`.
  The engine is stopped when the app goes to the background and restarted on foreground if it was in use.
- Running pattern players are tracked until they end, so `stop()` cuts patterns, continuous buzzes and AHAP.
- No Core Haptics (old iPhones, iPad): `transient` falls back to a UIKit impact (sharpness < 0.3 soft, < 0.7 medium,
  else rigid); `continuous` / `play_pattern` do nothing and `play_ahap` returns false.
- Inputs are clamped defensively (NaN / inf / out of range); bad AHAP returns false and emits `haptics_error`.
  AHAP audio events and `Audio*` parameters are removed before playback.

## Building
Needs macOS with full Xcode (iOS SDK), git and uv.

```bash
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer native/ios/build.sh          # all: ios + macos + unit tests
native/ios/build.sh ios | macos | test
```
- godot-cpp `godot-4.3-stable` (the oldest supported Godot). The GDExtension API is forward compatible, so the same
  binaries load on 4.3 through 4.7+. Trimmed with `build_profile.json`, `optimize=size`.
- iOS: per target (`template_debug`, `template_release`) a static archive of our objects + godot-cpp for device
  (arm64) and simulator (arm64 + x86_64), wrapped as one `.xcframework`. Minimum iOS 13. The objects carry
  auto-link entries for UIKit and CoreHaptics, so the exported Xcode project needs no edits.
- macOS: universal stub `.dylib` (ad-hoc signed).
- Work files go to `$HP_WORK` (default `build/native-ios`, git-ignored). `HAPTICS_BUILD_LOCK=<dir>` makes the build wait
  for and hold a shared lock directory.

Verification without a device (Core Haptics does not vibrate in the simulator, but every call must run and the
capabilities must be right):

```bash
HP_SIM_UDID=<simulator udid> GODOT=<Godot binary> native/ios/smoke/run_sim.sh
```
1. exports `smoke/` with Godot and builds it for iOS devices (unsigned): the xcframework links into a real Godot
   iOS project, the entry symbol is present, CoreHaptics + UIKit are linked;
2. runs the native bridge harness in the simulator (all calls, hostile values, background threads, app
   background / foreground);
3. runs the unit tests on the host and in the simulator;
4. `HP_SIM_GODOT=1` also runs the Godot smoke app in the simulator. Official export templates (checked: 4.7.2) ship
   an x86_64-only simulator `libgodot`, and iOS 26 simulator runtimes cannot run x86_64 apps, so this needs a custom
   template with an arm64 simulator slice. The Godot path is otherwise verified on a device.

## Limitations
- The library is static and contains its own godot-cpp. Do not export it to iOS together with another static
  godot-cpp extension: the two godot-cpp copies would collide when linked.

## Credits
API shape informed by [kyoz/godot-haptics](https://github.com/kyoz/godot-haptics) (MIT) and
[toniqat/godot-haptics](https://github.com/toniqat/godot-haptics) (MIT). No code copied. godot-cpp is MIT
(Godot Engine contributors).
