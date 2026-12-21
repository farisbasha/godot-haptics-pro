@tool
class_name HapticIOSBackend
extends HapticBackend
## Wraps the HapticsProIOS GDExtension singleton (docs/API.md 4.1 + 4.2). Simple patterns go through
## play_pattern(quadruples); patterns with curves / attack / release go through play_ahap(json).

var native: Object
var _caps: Dictionary = {}


func _init(p_native: Object) -> void:
	native = p_native
	if native.has_signal("haptics_error"):
		native.connect("haptics_error", func(msg: String) -> void: error.emit(msg), CONNECT_DEFERRED)
	if native.has_signal("engine_reset"):
		native.connect("engine_reset", prepare, CONNECT_DEFERRED)


func get_name() -> String:
	return "ios_native"


func _core() -> bool:
	return native.has_method("has_core_haptics") and bool(native.call("has_core_haptics"))


func get_capabilities() -> Dictionary:
	if _caps.is_empty():
		var c: Variant = native.call("get_capabilities") if native.has_method("get_capabilities") else {}
		_caps = c if c is Dictionary else {}
		var core := _core()
		var base := {"has_vibrator": is_supported(), "core_haptics": core, "sharpness": core, "amplitude_control": true,
				"transients": true, "continuous": core, "patterns": true, "native_patterns": core, "ahap": core}
		for k in _caps:
			base[k] = _caps[k]
		_caps = base
		_caps["bridge_version"] = int(native.call("bridge_version")) if native.has_method("bridge_version") else 0
		_caps["native_info"] = str(native.call("get_info")) if native.has_method("get_info") else ""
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
	if not _core():
		return false
	native.call("continuous", duration, intensity, sharpness)
	return true


func play_pattern(pattern: HapticPattern) -> bool:
	if not _core():
		return false  # HapticsPro falls back to scheduled impacts
	if pattern.is_simple():
		native.call("play_pattern", pattern.to_quadruples())
		return true
	return bool(native.call("play_ahap", HapticAhap.to_ahap_json(pattern)))


func play_ahap(data: Dictionary, pattern: HapticPattern) -> bool:
	if not _core():
		return false
	return bool(native.call("play_ahap", JSON.stringify(data)))


func stop() -> void:
	native.call("stop")
