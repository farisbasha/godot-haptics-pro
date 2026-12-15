<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset=".github/assets/banner-dark.png">
    <source media="(prefers-color-scheme: light)" srcset=".github/assets/banner-light.png">
    <img alt="Haptics Pro for Godot" src=".github/assets/banner-light.png">
  </picture>
</p>

# Haptics Pro for Godot

All-in-one haptics for Godot 4.3+ (developed on 4.7.2): one GDScript API for iOS (UIKit feedback generators,
Core Haptics, AHAP), Android (VibrationEffect one-shot, waveform, composition primitives, predefined effects),
the web (Vibration API) and desktop (optional gamepad rumble).

> **Alpha, work in progress.** The GDScript API, pattern format, presets, converters, web and desktop backends are
> done and tested on Godot 4.3 and 4.7.2. The Android plugin is built and unit-tested; the iOS native layer is
> built and simulator-tested. Not yet on the Asset Library, and not yet tested on real devices. APIs may still change.

| Platform | Backend | Status |
| --- | --- | --- |
| Android | `HapticsProAndroid` plugin (VibrationEffect one-shot, waveform, composition primitives, predefined effects, View haptics; fallbacks down to API 21) | Built + 18 JVM tests; device testing next |
| iOS | `HapticsProIOS` GDExtension (UIKit feedback generators, Core Haptics, AHAP) | Built (godot-cpp 4.3, loads on 4.3 and 4.7) + 62 unit checks + simulator harness; device testing next |
| Web | Vibration API (`navigator.vibrate`) | Done (browsers without it are a no-op) |
| Desktop | Optional gamepad rumble, otherwise no-op | Done |

**iOS notes:** set the iOS minimum deployment target to 13.0 or higher (Godot 4.3 defaults to 12.0). The iOS library is
static and carries its own godot-cpp, so it can't be exported next to another static haptics GDExtension in the same app.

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

Full contract: `API.md` (kept with the project plan during development).

## Layout

| Path | What |
|---|---|
| `addons/haptics_pro/` | The addon: copy into your project and enable "Haptics Pro" in Project Settings > Plugins. |
| `addons/haptics_pro/constants.gd` | Every brand-specific name (autoload, native singleton names, format id). |
| `demo/` | Demo Godot project (uses `../addons` via symlink; `tools/link_addon.sh` recreates it, or copies on systems without symlinks). |
| `tests/` | Headless tests: `tools/test.sh` (unit tests, compile check, demo layout check). |

## Pattern format

```json
{ "format": "haptics_pro.pattern", "version": 1, "name": "hit",
  "events": [ { "time": 0.0, "type": "transient", "intensity": 1.0, "sharpness": 0.4 },
              { "time": 0.02, "type": "continuous", "duration": 0.3, "intensity": 0.7, "sharpness": 0.1, "release": 0.2 } ],
  "curves": [ { "parameter": "intensity", "time": 0.02, "points": [ { "time": 0, "value": 1 }, { "time": 0.3, "value": 0 } ] } ] }
```

## Brand assets

Logo "Transient" (one sharp hit that decays). `.github/assets/`: banner light/dark, marks, `social-preview.png`
(upload it under the repository's Settings > Social preview once the repo exists). Addon icon: `addons/haptics_pro/icon.png`
(128 px, Asset Library); editor icon: `addons/haptics_pro/icon_editor.svg`.

## Credits

Prior art studied (MIT): [kyoz/godot-haptics](https://github.com/kyoz/godot-haptics) and
[toniqat/godot-haptics](https://github.com/toniqat/godot-haptics) (the fork that extended it to the full
UIFeedbackGenerator surface). No code was copied; their API shape (light/medium/heavy, generator caching, prepare)
informed ours.

## License

MIT
