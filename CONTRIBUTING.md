# Contributing to Haptics Pro for Godot

Thanks for helping. The most useful things right now:

1. **Real-device reports.** The Android plugin and the iOS GDExtension are built and tested in unit tests and the
   iOS simulator, but not yet on real phones. Run the demo on your phone and open an issue with the
   "Device report" template: phone model, OS version, Godot version, and which buttons in the demo felt right, weak or
   did nothing.
2. **Good first issues:** https://github.com/farisbasha/godot-haptics-pro/labels/good%20first%20issue
3. Bug reports with a minimal project, and pull requests.

## Repository layout

| Path | What |
|---|---|
| `addons/haptics_pro/` | The addon users copy into their project (GDScript core, backends, converters, presets, prebuilt native libraries). |
| `demo/` | Demo project. `demo/addons` and `demo/tests` are symlinks to the repo copies (`tools/link_addon.sh` recreates them; `--copy` on systems without symlinks). |
| `tests/` | Headless GDScript tests run by `tools/test.sh`. |
| `native/android/` | Kotlin sources of the `HapticsProAndroid` plugin (Android plugin v2 AAR). |
| `native/ios/` | C++/Objective-C sources of the `HapticsProIOS` GDExtension (see `native/ios/README.md`). |

## GDScript changes (any OS)

You need Godot 4.3 or newer. Run the same checks as CI:

```sh
tools/link_addon.sh                 # once, recreates the demo symlinks
GODOT=/path/to/Godot tools/test.sh  # import, compile check, unit tests, demo layout check
```

`tools/test.sh` fails on any `SCRIPT ERROR`, parse error or `ERROR:` line in the log. CI runs it on Godot 4.3,
4.7.2 and 4.8. Please keep the addon working on 4.3 (no newer-only APIs without a version check), use static typing,
and follow the official GDScript style guide.

New behaviour needs a test in `tests/run_tests.gd`: add a `func test_<name>() -> bool:` and use the `eq(...)` helpers
already in that file. The `recording` backend (`addons/haptics_pro/backends/recording_backend.gd`) records what a
backend was asked to play, so most logic can be tested headless without a phone.

## Android plugin

Needs JDK 17 and the Android SDK (compileSdk 35). The Gradle wrapper is pinned and checksum-verified.

```sh
ANDROID_HOME=/path/to/android/sdk native/android/build.sh   # JVM unit tests, then debug + release AARs
native/android/build.sh --no-tests                          # AARs only
```

The AARs are copied to `addons/haptics_pro/android/bin/`. `native/android/export_demo.sh` exports the demo as an APK
for testing on a phone.

## iOS GDExtension

Needs macOS with full Xcode (iOS SDK), git and [uv](https://docs.astral.sh/uv/).

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer native/ios/build.sh   # ios + macos stub + unit tests
native/ios/build.sh test                                                     # unit tests only
```

Builds use godot-cpp `godot-4.3-stable`, so the same binaries load on Godot 4.3 and newer (the GDExtension API is forward compatible). See
`native/ios/README.md` for the simulator harness (`native/ios/smoke/run_sim.sh`).

If you change native code, commit the rebuilt binaries in `addons/haptics_pro/` in the same pull request, and say
which machine and toolchain built them.

## Pull requests

- One topic per pull request, with a short description of what changed and how you tested it.
- Update `CHANGELOG.md` under the unreleased version.
- By contributing you agree that your work is released under the MIT license of this repository.
