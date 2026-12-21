# Haptics Pro for Godot — API contract (v1)

Status: **alpha, v1**. This is the contract between the GDScript layer and the native iOS and Android plugins.
Changing anything in section 4 needs a bump of `BRIDGE_VERSION` and a CHANGELOG entry.

Naming:

| Thing | Value |
|---|---|
| Repo / project | `godot-haptics-pro` |
| Display name | Haptics Pro for Godot |
| Addon folder | `res://addons/haptics_pro/` |
| plugin.cfg name | Haptics Pro |
| Autoload singleton (GDScript) | `HapticsPro` |
| iOS GDExtension class + engine singleton | `HapticsProIOS` |
| Android plugin v2 singleton (`getPluginName()`) | `HapticsProAndroid` |
| Pattern file format id | `haptics_pro.pattern` |

All of these live in ONE file: `addons/haptics_pro/constants.gd` (`HapticsProConstants`). Renaming = edit that
file + rename the addon folder + `plugin.cfg` + the native class names.

Target: Godot **4.7.2** and newer; the GDScript layer also loads on **4.3** (checked headless). No
typed Dictionaries or other post-4.3 syntax in the addon.

---

## 1. GDScript singleton `HapticsPro`

Autoload added by the editor plugin (`addons/haptics_pro/haptics_pro.gd`, extends `Node`). Every play call
returns `bool`: `true` = handed to a backend, `false` = dropped (disabled, rate-limited, unsupported, bad input).

### Enums

```gdscript
enum ImpactStyle { LIGHT = 0, MEDIUM = 1, HEAVY = 2, SOFT = 3, RIGID = 4 }   # UIImpactFeedbackStyle order
enum NotifyType  { SUCCESS = 0, WARNING = 1, ERROR = 2 }                      # UINotificationFeedbackType order
```

### Effects

| Method | Meaning |
|---|---|
| `impact(style: int = ImpactStyle.MEDIUM, intensity: float = 1.0) -> bool` | A physical hit. intensity 0..1. |
| `selection() -> bool` | Picker / slider tick. |
| `notify(type: int) -> bool` | Success / warning / error. |
| `transient(intensity: float = 1.0, sharpness: float = 0.5) -> bool` | One short tap. sharpness 0 = round/dull, 1 = crisp. |
| `continuous(duration: float, intensity: float = 1.0, sharpness: float = 0.5) -> bool` | Sustained buzz, seconds (clamped 0.01..30). |
| `play_pattern(pattern) -> bool` | `HapticPattern` resource, pattern `Dictionary`, or JSON `String`. |
| `play_preset(name: String) -> bool` | Built-in or registered preset (section 3). |
| `play_ahap(path: String) -> bool` | AHAP file. iOS with Core Haptics: played natively (audio events stripped, intensity scaled). Elsewhere: imported to a pattern and played through the normal pattern path. |
| `stop_all() -> void` | Stops native patterns, scheduled steps and gamepad rumble. |
| `prepare() -> void` | Warms generators / engine (call a beat before feedback is likely). |

### Policy (lives only in GDScript; natives receive final values)

| Method | Default |
|---|---|
| `set_enabled(on: bool)` / `is_enabled() -> bool` | `true` (persisted only if the game saves it) |
| `set_intensity_scale(scale: float)` / `get_intensity_scale() -> float` | `1.0`, clamped 0..1. Multiplies every intensity / amplitude; sharpness untouched. |
| `set_rate_limit(global_ms: int, same_effect_ms: int)` | `16`, `40`. Any effect within `global_ms` of the last played effect is dropped; the same effect key (e.g. `impact:2`, `preset:pop`, `selection`) within `same_effect_ms` is dropped. `0` disables. `stop_all()` is never limited. Patterns/presets/notify use the same limiter. |
| `set_gamepad_rumble(on: bool, device: int = 0)` | `false`. Desktop: route effects to `Input.start_joy_vibration`. |
| `set_handheld_fallback(on: bool)` | `true`. Mobile without native plugin: use `Input.vibrate_handheld`. |

### Introspection

| Method | Returns |
|---|---|
| `is_supported() -> bool` | A backend that can actually produce haptics is active. |
| `capabilities() -> Dictionary` | Keys below (always all present). |
| `get_backend_name() -> String` | `ios_native`, `android_native`, `web`, `gamepad`, `handheld`, `none`, or a test backend name. |
| `list_presets() -> PackedStringArray`, `get_preset(name) -> HapticPattern`, `register_preset(name, pattern) -> void` | |
| `set_backend(backend: HapticBackend)` | Swap the backend (tests, custom platforms). |

`capabilities()` keys:

```
platform: String            "ios" | "android" | "web" | "desktop"
backend: String             same as get_backend_name()
bridge_version: int         native bridge version, 0 if no native plugin
has_vibrator: bool
amplitude_control: bool     intensity is real (not on/off)
sharpness: bool             sharpness is real (iOS Core Haptics only)
transients: bool
continuous: bool
patterns: bool              timed patterns supported (natively or scheduled)
native_patterns: bool       sample-accurate native pattern playback (Core Haptics / VibrationEffect)
ahap: bool                  native AHAP playback
core_haptics: bool          iOS only
composition: bool           Android 30+ composition API usable
primitives: PackedStringArray  supported Android primitive names ("click","thud",...)
predefined: bool            Android 29+ predefined effects
gamepad: bool               a joypad is connected and rumble routing is on
native_info: String         get_info() of the native bridge ("" if none)
```

### Signals

```gdscript
signal played(kind: String, detail: String)      # kind: impact|selection|notify|transient|continuous|pattern|preset|ahap
signal dropped(kind: String, reason: String)     # reason: disabled|rate_limited|unsupported|invalid
signal pattern_finished(name: String)            # after the pattern's duration (not emitted if stop_all() cut it)
signal backend_changed(name: String)
signal native_error(message: String)             # forwarded from native "haptics_error"
```

---

## 2. Portable pattern format

### JSON (`*.haptic.json`, or any JSON with the header)

```json
{
  "format": "haptics_pro.pattern",
  "version": 1,
  "name": "heartbeat",
  "events": [
    { "time": 0.0,  "type": "transient",  "intensity": 1.0, "sharpness": 0.3 },
    { "time": 0.15, "type": "continuous", "duration": 0.25, "intensity": 0.8, "sharpness": 0.2,
      "attack": 0.0, "release": 0.1 }
  ],
  "curves": [
    { "parameter": "intensity", "time": 0.15,
      "points": [ { "time": 0.0, "value": 1.0 }, { "time": 0.25, "value": 0.0 } ] }
  ]
}
```

Rules:
- `time`, `duration`, `attack`, `release` in **seconds**; all clamped `>= 0`; continuous `duration` 0.01..30.
- `intensity`, `sharpness` 0..1 (clamped). Missing keys: intensity 1.0, sharpness 0.5, attack/release 0.
- `type`: `"transient"` | `"continuous"`.
- Curves follow AHAP semantics: `parameter: "intensity"` = multiplier 0..1 on every continuous event active at that
  time; `parameter: "sharpness"` = offset -1..1 added to sharpness. Point times are relative to the curve's `time`;
  linear interpolation; before the first point / after the last point the curve holds the end values only within
  its span (outside its span it does nothing).
- Events are sorted by time on load. Unknown keys are ignored (forward compatible). Pattern duration =
  max(event.time + (duration or transient length 0.02)).

### Resource

`HapticPattern` (`addons/haptics_pro/pattern/haptic_pattern.gd`, `Resource`): `name: String`,
`events: Array[HapticEvent]`, `curves: Array[HapticCurve]`, `get_duration()`, `to_dict()`, `from_dict()`,
`to_json()`, `from_json()`, `scaled(intensity_scale) -> HapticPattern` (copy).
`HapticEvent`: `type` (`TRANSIENT=0`, `CONTINUOUS=1`), `time`, `intensity`, `sharpness`, `duration`, `attack`, `release`.
`HapticCurve`: `parameter` (`INTENSITY=0`, `SHARPNESS=1`), `time`, `points: PackedVector2Array` (x = time, y = value).
Saving as `.tres` works too.

---

## 3. Presets

Each preset is a pattern; some carry a **semantic hint** that is used instead when the backend supports it
natively (better platform feel): `selection`, `notify:<type>`, `impact:<style>`.

| Name | Shape | Native hint |
|---|---|---|
| `tick` | transient 0.45 / sharp 0.9 | `selection` |
| `tap` | transient 0.7 / 0.6 | `impact:LIGHT` |
| `pop` | transient 1.0 / 0.75 | `impact:MEDIUM` |
| `click` | transient 0.9 / 1.0 | `impact:RIGID` |
| `thud` | transient 1.0 / 0.1 + 0.08 s continuous tail 0.6 / 0.1 | `impact:HEAVY` |
| `soft` | transient 0.6 / 0.15 | `impact:SOFT` |
| `double` | two transients 0.9 / 0.7, 0.09 s apart | |
| `triple` | three transients 0.85 / 0.7, 0.08 s apart | |
| `purr` | 0.6 s continuous 0.45 / 0.1, gentle intensity wobble curve | |
| `rumble` | 0.5 s continuous 1.0 / 0.05, decaying curve | |
| `buzz` | 0.25 s continuous 0.8 / 0.8 | |
| `heartbeat` | lub (1.0/0.3) + dub (0.7/0.2) at 0.16 s, twice, 0.8 s period | |
| `success` | two rising transients 0.6 -> 1.0 | `notify:SUCCESS` |
| `warning` | two even transients 0.9, 0.15 s apart | `notify:WARNING` |
| `error` | three fast heavy transients | `notify:ERROR` |
| `ramp_up` | 0.4 s continuous with intensity curve 0 -> 1 | |
| `ramp_down` | 0.4 s continuous with curve 1 -> 0 | |
| `explosion` | heavy transient + 0.7 s decaying rumble | |
| `coin` | two crisp transients 0.6 / 1.0, 0.06 s apart | |
| `land` | transient 0.9 / 0.2 + short 0.05 s tail | |
| `charge` | 0.8 s continuous, rising intensity + sharpness curves, crisp transient at end | |

`play_preset(name)` -> hint if `HapticsPro.use_native_hints` (default `true`) and the backend has the semantic call;
otherwise the pattern.

---

## 4. Native bridge contract (BRIDGE_VERSION = 1)

GDScript **never references native classes by identifier**; it only does
`Engine.has_singleton(name)` / `Engine.get_singleton(name)` (singleton name = class name on iOS, `getPluginName()`
on Android). Optional extras are detected with `has_method()`.

Detection order in `HapticsPro._ready()`:
1. `Engine.has_singleton("HapticsProIOS")` -> `IOSBackend`
2. `Engine.has_singleton("HapticsProAndroid")` -> `AndroidBackend`
3. `OS.has_feature("web")` and `JavaScriptBridge` available -> `WebBackend` (navigator.vibrate)
4. `OS.has_feature("mobile")` and handheld fallback on -> `HandheldBackend` (`Input.vibrate_handheld(ms, amplitude)`)
5. desktop -> `GamepadBackend` (no-op unless `set_gamepad_rumble(true)` and a joypad is connected)
6. otherwise `NullBackend`.

If a native singleton reports `bridge_version() > 1` GDScript still uses only v1 calls. If it reports
`is_supported() == false` (e.g. iPad without Taptic Engine), the backend stays active but `is_supported()` is false
and play calls return `false` with reason `unsupported`.

All values arriving at a native method are already scaled, clamped and rate-limited. Natives must still clamp
(defensive) and must never crash on out-of-range values. Natives must be callable from the main thread and must not
block (dispatch work as needed). Native signals may fire on any thread; GDScript connects them with
`CONNECT_DEFERRED`.

### 4.1 Shared core — SAME names and argument order on iOS and Android

Types are given as Godot / Kotlin. Android: annotate each with `@UsedByGodot`; use only these JNI-safe types:
`Boolean`, `Int`, `Float`, `String`, `IntArray` (= PackedInt32Array), `LongArray` (= PackedInt64Array),
`FloatArray` (= PackedFloat32Array), `org.godotengine.godot.Dictionary` (return). No `Long`/`Double` scalars.

| Method | Godot signature | Kotlin signature | Notes |
|---|---|---|---|
| `bridge_version` | `() -> int` | `fun bridge_version(): Int` | return `1` |
| `get_info` | `() -> String` | `fun get_info(): String` | free text: OS version, device, engine state |
| `is_supported` | `() -> bool` | `fun is_supported(): Boolean` | iOS: Core Haptics hw capability OR iPhone idiom; Android: `vibrator.hasVibrator()` |
| `get_capabilities` | `() -> Dictionary` | `fun get_capabilities(): Dictionary` | keys in 4.4 |
| `prepare` | `() -> void` | `fun prepare()` | iOS: prepare generators + start CHHapticEngine; Android: cache Vibrator, query primitive support |
| `impact` | `(style: int, intensity: float) -> void` | `fun impact(style: Int, intensity: Float)` | style 0..4 (LIGHT, MEDIUM, HEAVY, SOFT, RIGID) |
| `selection` | `() -> void` | `fun selection()` | |
| `notify` | `(type: int) -> void` | `fun notify(type: Int)` | 0 SUCCESS, 1 WARNING, 2 ERROR |
| `transient` | `(intensity: float, sharpness: float) -> void` | `fun transient(intensity: Float, sharpness: Float)` | |
| `continuous` | `(duration: float, intensity: float, sharpness: float) -> void` | `fun continuous(duration: Float, intensity: Float, sharpness: Float)` | duration in **seconds** |
| `stop` | `() -> void` | `fun stop()` | iOS: stop running pattern players; Android: `vibrator.cancel()` |

Signal (both): `haptics_error(message: String)`. Android: declare via `getPluginSignals()` ->
`SignalInfo("haptics_error", String::class.java)`, emit with `emitSignal("haptics_error", msg)`. iOS:
`ADD_SIGNAL(MethodInfo("haptics_error", PropertyInfo(Variant::STRING, "message")))`.

Kotlin note: `notify` collides with `java.lang.Object.notify()` (final, no args). A Kotlin `fun notify(type: Int)`
is a legal overload; if the compiler or the Godot JNI lookup ever complains, it gets renamed to `notify_type` on
BOTH sides with a `BRIDGE_VERSION` bump. GDScript `HapticsPro.notify` is unaffected either way.

Kotlin is required for the Android plugin: `transient` is a reserved word in Java, so a Java class cannot declare that method.

### 4.2 iOS extras (`HapticsProIOS`)

| Method | Signature | Notes |
|---|---|---|
| `play_pattern` | `(events: PackedFloat32Array) -> void` | Flat quadruples `(time_s, intensity, sharpness, duration_s)`; duration 0 = transient, > 0 = continuous. One `CHHapticPattern`. Same as tilt-flask `TapticNative.play_pattern`. Used for patterns without curves/attack/release. |
| `play_ahap` | `(json: String) -> bool` | AHAP JSON text; false on parse/engine error (also emit `haptics_error`). Used for every pattern with curves/attack/release (GDScript converts, section 6) and for `HapticsPro.play_ahap`. |
| `has_core_haptics` | `() -> bool` | `CHHapticEngine.capabilitiesForHardware().supportsHaptics` |

Optional signal: `engine_reset()` when CHHapticEngine resets (GDScript re-prepares on it).

Fallback inside native when Core Haptics is missing (old iPhones, iPad): `transient` -> `UIImpactFeedbackGenerator`
with style picked from sharpness (< 0.3 SOFT, < 0.7 MEDIUM, else RIGID) and `impactOccurredWithIntensity`;
`continuous` -> nothing (return silently). `play_pattern`/`play_ahap` -> false/no-op; GDScript then uses its
scheduler with `impact` calls (capabilities `native_patterns == false`).

Packaging (iOS): `addons/haptics_pro/ios/haptics_pro.gdextension`, `entry_symbol = "haptics_pro_library_init"`,
`compatibility_minimum = "4.3"`, `ios.debug` / `ios.release` -> `bin/libhaptics_pro.ios.template_{debug,release}.xcframework`,
plus a **macOS stub** library (`macos.debug`/`macos.release`, `is_supported() == false`) so the editor does not
print "no library for this platform". Register at `MODULE_INITIALIZATION_LEVEL_SCENE`:
`ClassDB::register_class<HapticsProIOS>()`, then `Engine::get_singleton()->register_singleton("HapticsProIOS", instance)`;
unregister + `memdelete` on deinit. Link `CoreHaptics.framework` (weak) + UIKit. Generators and engine are touched on
the main thread only.

### 4.3 Android extras (`HapticsProAndroid`)

| Method | Signature (Godot / Kotlin) | Notes |
|---|---|---|
| `vibrate_oneshot` | `(duration_ms: int, amplitude: int)` / `(Int, Int)` | amplitude 1..255, or -1 = default. API < 26: legacy `vibrate(ms)`. |
| `vibrate_waveform` | `(timings_ms: PackedInt64Array, amplitudes: PackedInt32Array, repeat: int)` / `(LongArray, IntArray, Int)` | `VibrationEffect.createWaveform`. If `!hasAmplitudeControl()`, any amplitude > 0 becomes DEFAULT_AMPLITUDE. API < 26: legacy `vibrate(long[] pattern, repeat)` built from the on/off segments. |
| `play_composition` | `(primitives: PackedInt32Array, scales: PackedFloat32Array, start_ms: PackedInt32Array) -> bool` / `(IntArray, FloatArray, IntArray): Boolean` | IDs are `VibrationEffect.Composition.PRIMITIVE_*` values. `start_ms` = absolute start time; native computes each `delay = start - (prev_start + prev_primitive_duration)` (API 31 `getPrimitiveDurations`, else the table in 5.2), clamped >= 0. Returns false (and plays nothing) if API < 30 or any primitive unsupported. |
| `play_predefined` | `(effect_id: int) -> bool` / `(Int): Boolean` | `VibrationEffect.createPredefined` (API 29+): 0 CLICK, 1 DOUBLE_CLICK, 2 TICK, 5 HEAVY_CLICK. |
| `perform_view_haptic` | `(constant: int) -> bool` / `(Int): Boolean` | `HapticFeedbackConstants.*` on the Godot view (`view.performHapticFeedback`); respects the user's system touch-feedback setting. |

Native semantic mapping (exact tuning lives in the Android plugin; document changes here). `i` = intensity:

| Call | API 30+ composition (primitive supported) | API 29 predefined | API 26 amplitude one-shot | legacy |
|---|---|---|---|---|
| `impact LIGHT` | TICK, scale i | EFFECT_TICK | 12 ms, 255·0.45·i | 12 ms |
| `impact MEDIUM` | CLICK, scale i·0.8 | EFFECT_CLICK | 18 ms, 255·0.7·i | 18 ms |
| `impact HEAVY` | THUD (else CLICK), scale i | EFFECT_HEAVY_CLICK | 28 ms, 255·i | 28 ms |
| `impact SOFT` | LOW_TICK (else TICK), scale i | EFFECT_TICK | 16 ms, 255·0.4·i | 14 ms |
| `impact RIGID` | CLICK, scale i | EFFECT_CLICK | 10 ms, 255·0.9·i | 10 ms |
| `selection` | `perform_view_haptic(CLOCK_TICK=4)` first; else TICK 0.5 | EFFECT_TICK | 8 ms, 110 | 8 ms |
| `notify SUCCESS` | CLICK 0.6, CLICK 1.0 @ 90 ms (or view CONFIRM=16 on API 30+) | DOUBLE_CLICK | waveform | waveform |
| `notify WARNING` | CLICK 0.9 @0, CLICK 0.9 @150 ms | DOUBLE_CLICK | waveform | waveform |
| `notify ERROR` | THUD/CLICK ×3 @ 0/80/160 ms (or view REJECT=17) | HEAVY_CLICK | waveform | waveform |
| `transient` | sharpness < 0.3: THUD if i ≥ 0.6 else LOW_TICK; else CLICK if i ≥ 0.5 else TICK; scale i | CLICK/TICK by i | 10 + 20·(1-sharpness) ms, 255·i | same ms |
| `continuous` | one-shot `duration·1000` ms, amplitude round(255·i) | ← | ← | ms only |

Packaging (Android): Android plugin v2. AARs at `addons/haptics_pro/android/bin/haptics_pro-debug.aar` and
`haptics_pro-release.aar`; Kotlin class `com.hapticspro.godot.HapticsProAndroid : GodotPlugin`, registered with
`<meta-data android:name="org.godotengine.plugin.v2.HapticsProAndroid" android:value="com.hapticspro.godot.HapticsProAndroid"/>`.
The `EditorExportPlugin` (shipped in `addons/haptics_pro/export/android_export_plugin.gd`) returns those AAR paths
from `_get_android_libraries`, and the VIBRATE permission from `_get_android_manifest_element_contents`. Godot
dependency: `compileOnly "org.godotengine:godot:4.3.0.stable"` (min supported).

### 4.4 `get_capabilities()` keys from natives

Natives return only what they know; GDScript merges into the full dict (section 1) with defaults `false` / `0` / `""`.

- iOS: `core_haptics: bool`, `has_vibrator: bool` (= is_supported), `amplitude_control: bool` (= core_haptics, or iOS 13+ impact intensity), `sharpness: bool` (= core_haptics), `ahap: bool`, `native_patterns: bool`, `os_version: String`.
- Android: `has_vibrator`, `amplitude_control` (`hasAmplitudeControl()`), `composition: bool` (API 30+), `primitives: PackedInt32Array` (supported IDs from `areAllPrimitivesSupported` per id), `predefined: bool` (API 29+), `api_level: int`, `vibrator_count: int` (VibratorManager ids, API 31+), `native_patterns: true` (waveform).

GDScript converts Android primitive IDs to names in `capabilities().primitives`.

---

## 5. Pattern -> Android mapping (pure GDScript, `addons/haptics_pro/convert/android_converter.gd`)

### 5.1 Strategy choice (GDScript, per pattern)
1. **Composition** if `composition` and the pattern is composition-representable and every needed primitive is
   supported: all events are transients, or continuous events ≤ 0.5 s whose intensity curve clearly rises
   (-> `QUICK_RISE` if ≤ 0.15 s else `SLOW_RISE`) or falls (-> `QUICK_FALL`). Transient -> primitive per the
   `transient` row above; scale = intensity. Output `primitives`, `scales`, `start_ms` (round(time·1000)).
2. **Waveform** (`vibrate_waveform`) otherwise when `has_vibrator`.
3. **One-shot** (`vibrate_oneshot(total_ms, max_amp)`) as last resort when waveform fails.

### 5.2 Waveform rules (`to_waveform(pattern, opts) -> {timings: PackedInt64Array, amplitudes: PackedInt32Array}`)
- Timeline in ms. Transient = pulse of `transient_ms = round(10 + 20·(1 - sharpness))` (10..30 ms) at
  amplitude `round(255·intensity)`.
- Continuous = `[time, time + duration]`; amplitude = `255·intensity·curve_multiplier(t)` with linear attack
  ramp over `attack` and release ramp over `release`. Ramps/curves are sampled every `step_ms` (default 20 ms).
- Overlaps: amplitude = max of active events.
- Segment boundaries = event starts/ends + sample steps; adjacent equal amplitudes merge; zero-length segments drop.
- Timings start with the leading off gap (`0` amplitude) when the first event is not at 0 (Android waveform
  timing/amplitude arrays are parallel; amplitude 0 = off).
- Non-zero amplitudes are clamped to 1..255. `min_amplitude` option (default 1) lifts faint segments.
- No amplitude control: amplitude -> 255 if ≥ `onoff_threshold·255` (default 0.15) else 0, then merge.
- Primitive duration estimates (when API 31 query is missing): CLICK 12, THUD 50, SPIN 70, QUICK_RISE 150,
  SLOW_RISE 500, QUICK_FALL 100, TICK 5, LOW_TICK 10 ms.

Primitive IDs: CLICK 1, THUD 2, SPIN 3, QUICK_RISE 4, SLOW_RISE 5, QUICK_FALL 6, TICK 7, LOW_TICK 8.

The same waveform segments drive the **scheduled** backends (handheld `Input.vibrate_handheld`, gamepad
`Input.start_joy_vibration`, web `navigator.vibrate` on/off list).

## 6. Pattern <-> AHAP mapping (`addons/haptics_pro/convert/ahap.gd`)

Pattern -> AHAP (`to_ahap(pattern) -> Dictionary`, `to_ahap_json`):

```json
{ "Version": 1.0, "Metadata": { "Project": "Haptics Pro", "Created": "<name>" }, "Pattern": [
  { "Event": { "Time": 0.0, "EventType": "HapticTransient", "EventParameters": [
      { "ParameterID": "HapticIntensity", "ParameterValue": 1.0 },
      { "ParameterID": "HapticSharpness", "ParameterValue": 0.5 } ] } },
  { "Event": { "Time": 0.1, "EventType": "HapticContinuous", "EventDuration": 0.3, "EventParameters": [
      { "ParameterID": "HapticIntensity", "ParameterValue": 0.8 },
      { "ParameterID": "HapticSharpness", "ParameterValue": 0.3 },
      { "ParameterID": "AttackTime", "ParameterValue": 0.05 },
      { "ParameterID": "ReleaseTime", "ParameterValue": 0.1 } ] } },
  { "ParameterCurve": { "ParameterID": "HapticIntensityControl", "Time": 0.1, "ParameterCurveControlPoints": [
      { "Time": 0.0, "ParameterValue": 1.0 }, { "Time": 0.3, "ParameterValue": 0.0 } ] } } ] }
```

- intensity curve <-> `HapticIntensityControl`; sharpness curve <-> `HapticSharpnessControl`.
- AttackTime/ReleaseTime only written when > 0.
- Global intensity scale is applied to `HapticIntensity` values before sending (curves are multipliers, unchanged).

AHAP -> pattern (`from_ahap(text_or_dict) -> HapticPattern`): reads `HapticTransient` / `HapticContinuous` events,
`ParameterCurve` (intensity/sharpness control), and single `Parameter` entries (`HapticIntensityControl` at a time ->
a one-point-held curve until the next one). Ignores `AudioCustom`, `AudioContinuous`, `DecayTime`, `SustainFlag`
and unknown keys; missing parameters default to intensity 1.0, sharpness 0.5. Parse errors -> `null` +
`push_warning`.

`HapticsPro.play_ahap(path)` on iOS: parse the JSON, multiply every `HapticIntensity` by the scale, drop audio
events, `JSON.stringify`, call `play_ahap(json)`.

## 7. Web and desktop

- **Web**: `JavaScriptBridge.eval("navigator.vibrate && navigator.vibrate([...])")` with an on/off ms list from the
  waveform (no amplitude; on/off threshold 0.15). `impact` -> one pulse `round(10 + 25·i)` ms; `selection` -> 8 ms;
  notify -> on/off lists. `stop` -> `navigator.vibrate(0)`. iOS Safari has no Vibration API: `has_vibrator`
  reported from `"vibrate" in navigator`.
- **Desktop**: gamepad rumble when enabled: per waveform segment `Input.start_joy_vibration(device, weak, strong, sec)`
  with `weak = a·sharpness_mix`, `strong = a·(1 - sharpness_mix)` (a = amplitude/255). Otherwise no-op
  (`is_supported() == false`, calls return false with reason `unsupported`).
- **Mobile without the native plugin**: `Input.vibrate_handheld(duration_ms, amplitude)` per waveform segment
  (amplitude -1..1 argument exists in 4.3+).

