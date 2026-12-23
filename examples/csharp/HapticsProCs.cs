using Godot;

/// <summary>
/// Typed C# wrapper around the HapticsPro GDScript autoload.
/// Copy this file into your Godot .NET project (Godot 4.3+, addon enabled). Every call is forwarded to the
/// autoload with GodotObject.Call, so the method names and arguments below match docs/API.md exactly.
/// Play methods return true when a backend took the effect and false when it was dropped
/// (disabled, rate-limited, unsupported, bad input), like the GDScript API.
/// </summary>
public sealed class HapticsProCs
{
	// Same values as HapticsPro.ImpactStyle (UIImpactFeedbackStyle order).
	public enum ImpactStyle { Light = 0, Medium = 1, Heavy = 2, Soft = 3, Rigid = 4 }

	// Same values as HapticsPro.NotifyType (UINotificationFeedbackType order).
	public enum NotifyType { Success = 0, Warning = 1, Error = 2 }

	private readonly Node _node;

	private HapticsProCs(Node node) => _node = node;

	/// <summary>The wrapper for the autoload, or null when the addon is not enabled.</summary>
	public static HapticsProCs Get(Node anyNodeInTree)
	{
		var node = anyNodeInTree.GetNodeOrNull("/root/HapticsPro");
		return node == null ? null : new HapticsProCs(node);
	}

	/// <summary>The underlying autoload node, for anything not wrapped here.</summary>
	public Node Node => _node;

	// ---- effects
	public bool Impact(ImpactStyle style = ImpactStyle.Medium, float intensity = 1.0f)
		=> _node.Call("impact", (int)style, intensity).AsBool();

	public bool Selection() => _node.Call("selection").AsBool();

	public bool Notify(NotifyType type) => _node.Call("notify", (int)type).AsBool();

	public bool Transient(float intensity = 1.0f, float sharpness = 0.5f)
		=> _node.Call("transient", intensity, sharpness).AsBool();

	public bool Continuous(float durationSeconds, float intensity = 1.0f, float sharpness = 0.5f)
		=> _node.Call("continuous", durationSeconds, intensity, sharpness).AsBool();

	/// <summary>Plays a pattern given as JSON text (the haptics_pro.pattern format, see docs/API.md section 2).</summary>
	public bool PlayPatternJson(string json) => _node.Call("play_pattern", json).AsBool();

	/// <summary>Plays a pattern given as a HapticPattern resource, or a pattern Dictionary.</summary>
	public bool PlayPattern(Variant patternResourceOrDictionary)
		=> _node.Call("play_pattern", patternResourceOrDictionary).AsBool();

	public bool PlayPreset(string name) => _node.Call("play_preset", name).AsBool();

	public bool PlayAhap(string resPath) => _node.Call("play_ahap", resPath).AsBool();

	public void StopAll() => _node.Call("stop_all");

	public void Prepare() => _node.Call("prepare");

	// ---- policy
	public void SetEnabled(bool on) => _node.Call("set_enabled", on);

	public bool IsEnabled() => _node.Call("is_enabled").AsBool();

	public void SetIntensityScale(float scale) => _node.Call("set_intensity_scale", scale);

	public float GetIntensityScale() => (float)_node.Call("get_intensity_scale").AsDouble();

	/// <summary>Milliseconds: minimum gap between any two effects, and between the same effect. 0 disables.</summary>
	public void SetRateLimit(int globalMs, int sameEffectMs) => _node.Call("set_rate_limit", globalMs, sameEffectMs);

	public void SetGamepadRumble(bool on, int device = 0) => _node.Call("set_gamepad_rumble", on, device);

	public void SetHandheldFallback(bool on) => _node.Call("set_handheld_fallback", on);

	// ---- introspection
	public bool IsSupported() => _node.Call("is_supported").AsBool();

	public string GetBackendName() => _node.Call("get_backend_name").AsString();

	/// <summary>Keys are listed in docs/API.md (platform, backend, has_vibrator, amplitude_control, ...).</summary>
	public Godot.Collections.Dictionary Capabilities() => _node.Call("capabilities").AsGodotDictionary();

	public string[] ListPresets() => _node.Call("list_presets").AsStringArray();

	// ---- signals (the autoload emits them; handlers run on the main thread)
	// played(kind: String, detail: String)
	public void OnPlayed(System.Action<string, string> handler) => _node.Connect("played", Callable.From(handler));

	// dropped(kind: String, reason: String)
	public void OnDropped(System.Action<string, string> handler) => _node.Connect("dropped", Callable.From(handler));

	// pattern_finished(name: String)
	public void OnPatternFinished(System.Action<string> handler) => _node.Connect("pattern_finished", Callable.From(handler));

	// backend_changed(name: String)
	public void OnBackendChanged(System.Action<string> handler) => _node.Connect("backend_changed", Callable.From(handler));

	// native_error(message: String)
	public void OnNativeError(System.Action<string> handler) => _node.Connect("native_error", Callable.From(handler));
}
