@tool
class_name HapticAndroidBackend
extends HapticBackend
## Wraps the HapticsProAndroid plugin v2 singleton (docs/API.md 4.1 + 4.3). Patterns: composition when every
## primitive is supported, else waveform, else one-shot. Conversion happens in GDScript.

var native: Object
var _caps: Dictionary = {}


func _init(p_native: Object) -> void:
	native = p_native
	if native.has_signal("haptics_error"):
		native.connect("haptics_error", func(msg: String) -> void: error.emit(msg), CONNECT_DEFERRED)


func get_name() -> String:
	return "android_native"


func get_capabilities() -> Dictionary:
	if _caps.is_empty():
		# Android plugin methods are not visible to has_method() (Godot 4.3-4.7); bridge v1 always has these.
		var c: Variant = native.call("get_capabilities")
		var raw: Dictionary = c if c is Dictionary else {}
		var has_vib := is_supported()
		_caps = {"has_vibrator": has_vib, "transients": has_vib, "continuous": has_vib, "patterns": has_vib,
				"native_patterns": has_vib}
		for k in raw:
			_caps[k] = raw[k]
		var ids: Variant = raw.get("primitives", PackedInt32Array())
		_caps["primitive_ids"] = ids
		_caps["primitives"] = HapticAndroidConverter.primitive_names(ids)
		_caps["bridge_version"] = int(native.call("bridge_version"))
		_caps["native_info"] = str(native.call("get_info"))
	return _caps


func is_supported() -> bool:
	return bool(native.call("is_supported"))


func has_semantic(kind: String) -> bool:
	return kind in ["selection", "notify", "impact"]


func prepare() -> void:
	native.call("prepare")


func impact(style: int, intensity: float) -> bool:
	native.call("impact", style, intensity)
	return true


func selection() -> bool:
	native.call("selection")
	return true


func notify(type: int) -> bool:
	native.call("notify", type)
	return true


func transient(intensity: float, sharpness: float) -> bool:
	native.call("transient", intensity, sharpness)
	return true


func continuous(duration: float, intensity: float, sharpness: float) -> bool:
	native.call("continuous", duration, intensity, sharpness)
	return true


func play_pattern(pattern: HapticPattern) -> bool:
	var caps := get_capabilities()
	var opts := {"amplitude_control": caps.get("amplitude_control", true)}
	match HapticAndroidConverter.choose_strategy(pattern, caps):
		"composition":
			var comp := HapticAndroidConverter.to_composition(pattern, caps.get("primitive_ids", null))
			if bool(native.call("play_composition", comp.primitives, comp.scales, comp.start_ms)):
				return true
			var wf := HapticAndroidConverter.to_waveform(pattern, opts)
			native.call("vibrate_waveform", wf.timings, wf.amplitudes, -1)
			return true
		"waveform":
			var wf2 := HapticAndroidConverter.to_waveform(pattern, opts)
			if wf2.timings.is_empty():
				return false
			native.call("vibrate_waveform", wf2.timings, wf2.amplitudes, -1)
			return true
		"oneshot":
			var one := HapticAndroidConverter.to_oneshot(pattern)
			native.call("vibrate_oneshot", one.duration_ms, one.amplitude)
			return true
	return false


func stop() -> void:
	native.call("stop")
