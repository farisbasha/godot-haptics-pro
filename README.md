<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.png">
    <source media="(prefers-color-scheme: light)" srcset=".github/assets/banner-light.png">
    <img alt="Haptics Pro for Godot" src=".github/assets/banner-light.png">
  </picture>
</p>

# Haptics Pro for Godot

**One GDScript API for haptics and vibration on iOS, Android, the web and gamepads, in Godot 4.3+.**
Call `HapticsPro.impact()` or play a portable pattern, and each platform gets its best native feel: Core Haptics and
AHAP on iPhone, `VibrationEffect` waveforms and composition primitives on Android, the Vibration API in browsers, and
rumble on desktop gamepads.

[![CI](https://github.com/farisbasha/godot-haptics-pro/actions/workflows/ci.yml/badge.svg)](https://github.com/farisbasha/godot-haptics-pro/actions/workflows/ci.yml)
![Godot 4.3+](https://img.shields.io/badge/Godot-4.3%2B-478cbf?logo=godotengine&logoColor=white)
![Platforms](https://img.shields.io/badge/platforms-iOS%20%7C%20Android%20%7C%20Web%20%7C%20Desktop-555)
![Status: alpha](https://img.shields.io/badge/status-alpha-orange)
[![License: MIT](https://img.shields.io/badge/license-MIT-green)](LICENSE)

> **Alpha, work in progress.** The GDScript API, pattern format, presets, converters, web and desktop backends are
> done and tested headless on Godot 4.3, 4.7.2 and 4.8 (CI). The Android plugin is built and unit-tested; the iOS
> native layer is built and simulator-tested. Neither has been tested on real devices yet, and APIs may still change.
> Device reports are very welcome: see [Testing on a real phone](docs/TESTING_ON_DEVICE.md) (iPhone and Android,
> about 20 minutes) and [CONTRIBUTING.md](CONTRIBUTING.md).

## Install (30 seconds)

1. Download this repository as a ZIP (**Code > Download ZIP**; the ZIP holds just the addon, README and license) and copy
   `addons/haptics_pro/` into your project's `addons/` folder.
2. Enable **Haptics Pro** in **Project > Project Settings > Plugins**. This adds the `HapticsPro` autoload.
3. Call it from any script:

```gdscript
func _on_hit() -> void:
	HapticsPro.impact(HapticsPro.ImpactStyle.HEAVY)
```

Platform setup:
- **Android:** install the Android build template (**Project > Install Android Build Template**) and turn on
  **Use Gradle Build** in your Android export preset (needed for any Android plugin). The addon adds the `VIBRATE`
  permission for you.
- **iOS:** set the minimum iOS version to 13.0 or higher in the export preset (Godot 4.3 defaults to 12.0).
- **Web and desktop:** nothing to set up. Desktop rumble is off until you call `HapticsPro.set_gamepad_rumble(true)`.

| Platform | Backend | Status |
| --- | --- | --- |
| Android | `HapticsProAndroid` plugin (VibrationEffect one-shot, waveform, composition primitives, predefined effects, View haptics; fallbacks down to API 21) | Built + 18 JVM tests; device testing next |
| iOS | `HapticsProIOS` GDExtension (UIKit feedback generators, Core Haptics, AHAP) | Built (godot-cpp 4.3, loads on 4.3 and 4.7) + 62 unit checks + simulator harness; device testing next |
| Web | Vibration API (`navigator.vibrate`) | Done (browsers without it are a no-op) |
| Desktop | Optional gamepad rumble, otherwise no-op | Done |

**iOS notes:** the iOS library is static and carries its own godot-cpp, so it can't be exported next to another
static haptics GDExtension in the same app.

## API at a glance

```gdscript
HapticsPro.impact(HapticsPro.ImpactStyle.HEAVY, 0.8)
HapticsPro.selection()
HapticsPro.notify(HapticsPro.NotifyType.SUCCESS)
HapticsPro.transient(1.0, 0.9)          # intensity, sharpness
HapticsPro.continuous(0.4, 0.7, 0.2)    # seconds, intensity, sharpness
HapticsPro.play_preset("heartbeat")
HapticsPro.play_pattern(load("res://haptics/boss_hit.tres"))
HapticsPro.play_ahap("res://haptics/rain.ahap")
HapticsPro.set_intensity_scale(settings.haptics_strength)
```

Signals: `played`, `dropped`, `pattern_finished`, `backend_changed`, `native_error`. Every play call returns `true`
when a backend took it and `false` when it was dropped (disabled, rate-limited, unsupported). `HapticsPro.capabilities()`
says what the current device can do, and `HapticsPro.list_presets()` lists the 21 built-in presets. Full reference: [docs/API.md](docs/API.md). The [preset gallery](docs/PRESETS.md) (contributed by @sapeyasapeya-create) describes what each of the 21 presets feels like.

**Using C#?** The autoload works from a Godot .NET project too: see [docs/csharp.md](docs/csharp.md) and the copy-paste
wrapper and example in [`examples/csharp/`](examples/csharp/).

## Layout

| Path | What |
|---|---|
| `addons/haptics_pro/` | The addon: copy into your project and enable "Haptics Pro" in Project Settings > Plugins. |
| `addons/haptics_pro/constants.gd` | Every brand-specific name (autoload, native singleton names, format id). |
| `demo/` | Demo Godot project (uses `../addons` via symlink; `tools/link_addon.sh` recreates it, or copies on systems without symlinks). |
| `tests/` | Headless tests: `tools/test.sh` (unit tests, compile check, demo layout check). |
| `native/android/`, `native/ios/` | Sources and build scripts of the native plugins (see [CONTRIBUTING.md](CONTRIBUTING.md)). |

## Pattern format

```json
{ "format": "haptics_pro.pattern", "version": 1, "name": "hit",
  "events": [ { "time": 0.0, "type": "transient", "intensity": 1.0, "sharpness": 0.4 },
              { "time": 0.02, "type": "continuous", "duration": 0.3, "intensity": 0.7, "sharpness": 0.1, "release": 0.2 } ],
  "curves": [ { "parameter": "intensity", "time": 0.02, "points": [ { "time": 0, "value": 1 }, { "time": 0.3, "value": 0 } ] } ] }
```

## Brand assets

Logo "Transient" (one sharp hit that decays). `.github/assets/`: banner light/dark, marks, `social-preview.png`. Addon icon: `addons/haptics_pro/icon.png`
(128 px, Asset Library); editor icon: `addons/haptics_pro/icon_editor.svg`.

## Credits

Prior art studied (MIT): [kyoz/godot-haptics](https://github.com/kyoz/godot-haptics) and
[toniqat/godot-haptics](https://github.com/toniqat/godot-haptics) (the fork that extended it to the full
UIFeedbackGenerator surface). No code was copied; their API shape (light/medium/heavy, generator caching, prepare)
informed ours.

## Contributing

Bug reports, real-device test reports and pull requests are welcome. Start with
[CONTRIBUTING.md](CONTRIBUTING.md) and the [good first issues](https://github.com/farisbasha/godot-haptics-pro/labels/good%20first%20issue).

## License

MIT
