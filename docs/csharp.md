# Using Haptics Pro from C#

Haptics Pro is a GDScript autoload (`addons/haptics_pro/haptics_pro.gd`). In a Godot .NET project you reach it
through the scene tree: `GetNode("/root/HapticsPro")`, then `Call(...)` with the GDScript method names (snake_case)
and `Connect(...)` for signals. Nothing else is needed: the autoload runs the native iOS / Android plugins for you.

The method names, signatures, enum values and signals below were checked against the source,
`addons/haptics_pro/haptics_pro.gd`, and [API.md](API.md) section 1.

> **Verification status:** read against the GDScript source only. The C# files in `examples/csharp/` were not
> compiled in CI or on a .NET build of Godot by the author; if something does not compile for you on Godot 4.3+,
> please open an issue with the compiler message.

## Setup

1. Install the addon and enable **Haptics Pro** under **Project > Project Settings > Plugins** (this adds the
   `HapticsPro` autoload). It works the same in a .NET project.
2. Copy `examples/csharp/HapticsProCs.cs` (the typed wrapper) into your project. Optional:
   `examples/csharp/HapticsExample.cs` shows it in use.

## Quick start

```csharp
using Godot;

public partial class Player : Node
{
	private Node _haptics;

	public override void _Ready()
	{
		_haptics = GetNode("/root/HapticsPro");

		_haptics.Call("set_intensity_scale", 0.8f);
		_haptics.Connect("pattern_finished", Callable.From((string name) => GD.Print("finished: ", name)));
	}

	public void OnHit()
	{
		_haptics.Call("impact", 2, 0.8f);      // style (HEAVY = 2), intensity 0..1
		_haptics.Call("selection");
		_haptics.Call("play_preset", "heartbeat");
	}
}
```

## Things that differ from GDScript

- **Enums are plain ints.** `HapticsPro.ImpactStyle.HEAVY` is not visible from C#; pass the number.
  `ImpactStyle`: `LIGHT = 0, MEDIUM = 1, HEAVY = 2, SOFT = 3, RIGID = 4`.
  `NotifyType`: `SUCCESS = 0, WARNING = 1, ERROR = 2`. The wrapper has matching C# enums.
- **Arguments are Variants.** Pass `float` for intensity / sharpness / seconds and `int` for style, type, device.
  Omitted trailing arguments use the GDScript defaults (`Call("impact")` = medium, full intensity).
- **Return values are Variants too.** Play calls return `bool`: `_haptics.Call("impact", 1, 1.0f).AsBool()` is
  `true` when a backend took the effect and `false` when it was dropped (disabled, rate-limited, unsupported).
  `capabilities` returns a dictionary: `.AsGodotDictionary()`; `list_presets` returns `.AsStringArray()`.
- **Signals:** `played(kind, detail)`, `dropped(kind, reason)`, `pattern_finished(name)`, `backend_changed(name)`,
  `native_error(message)`. Connect with `Connect("pattern_finished", Callable.From((string name) => ...))`. The
  handler's parameter types must match the signal's.
- **Not available:** the autoload is created at runtime, so there is no generated `HapticsPro` C# type and no
  `Autoload` static. `GetNodeOrNull("/root/HapticsPro")` returns `null` when the plugin is not enabled; the
  wrapper's `HapticsProCs.Get(node)` does the same and returns `null`.

## Method reference (C# `Call` names)

| Call | Arguments | Returns |
|---|---|---|
| `impact` | `int style = 1, float intensity = 1.0` | bool |
| `selection` | none | bool |
| `notify` | `int type` | bool |
| `transient` | `float intensity = 1.0, float sharpness = 0.5` | bool |
| `continuous` | `float duration_seconds, float intensity = 1.0, float sharpness = 0.5` | bool |
| `play_pattern` | a `HapticPattern` resource, a pattern Dictionary or a JSON string | bool |
| `play_preset` | `string name` (see [PRESETS.md](PRESETS.md)) | bool |
| `play_ahap` | `string path` (`res://...ahap`) | bool |
| `stop_all`, `prepare` | none | void |
| `set_enabled` / `is_enabled` | `bool` / none | void / bool |
| `set_intensity_scale` / `get_intensity_scale` | `float 0..1` / none | void / float |
| `set_rate_limit` | `int global_ms, int same_effect_ms` | void |
| `set_gamepad_rumble` | `bool on, int device = 0` | void |
| `set_handheld_fallback` | `bool on` | void |
| `is_supported`, `get_backend_name`, `capabilities`, `list_presets` | none | bool / String / Dictionary / PackedStringArray |

## Typed wrapper

[`examples/csharp/HapticsProCs.cs`](../examples/csharp/HapticsProCs.cs) wraps all of the above:

```csharp
var haptics = HapticsProCs.Get(this);               // null when the addon is not enabled
haptics?.Impact(HapticsProCs.ImpactStyle.Heavy, 0.8f);
haptics?.Notify(HapticsProCs.NotifyType.Success);
haptics?.PlayPreset("heartbeat");
haptics?.SetIntensityScale(0.8f);
haptics?.OnPatternFinished(name => GD.Print("finished: ", name));
GD.Print(haptics?.Capabilities());
```

Example script: [`examples/csharp/HapticsExample.cs`](../examples/csharp/HapticsExample.cs).

## Calling from a thread

Like the GDScript API, call haptics from the main thread (for example inside `_Process`, input handlers or
signals). From a worker thread use `CallDeferred`.
