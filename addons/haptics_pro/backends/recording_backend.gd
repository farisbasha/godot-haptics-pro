@tool
class_name HapticRecordingBackend
extends HapticBackend
## Test / debug backend: records every call instead of vibrating. Useful in your own unit tests:
##   var rec := HapticRecordingBackend.new(); HapticsPro.set_backend(rec); ...; assert(rec.calls[0][0] == "impact")

var calls: Array = []
var caps: Dictionary = {"has_vibrator": true, "amplitude_control": true, "transients": true, "continuous": true,
		"patterns": true, "native_patterns": true}
var semantics: PackedStringArray = PackedStringArray(["selection", "notify", "impact"])
var supported := true


func get_name() -> String:
	return "recording"


func get_capabilities() -> Dictionary:
	return caps


func is_supported() -> bool:
	return supported


func has_semantic(kind: String) -> bool:
	return semantics.has(kind)


func prepare() -> void:
	calls.append(["prepare"])


func impact(style: int, intensity: float) -> bool:
	calls.append(["impact", style, intensity])
	return true


func selection() -> bool:
	calls.append(["selection"])
	return true


func notify(type: int) -> bool:
	calls.append(["notify", type])
	return true


func transient(intensity: float, sharpness: float) -> bool:
	calls.append(["transient", intensity, sharpness])
	return true


func continuous(duration: float, intensity: float, sharpness: float) -> bool:
	calls.append(["continuous", duration, intensity, sharpness])
	return true


func play_pattern(pattern: HapticPattern) -> bool:
	calls.append(["pattern", pattern])
	return true


func play_ahap(data: Dictionary, pattern: HapticPattern) -> bool:
	calls.append(["ahap", data, pattern])
	return true


func stop() -> void:
	calls.append(["stop"])


func clear() -> void:
	calls.clear()


func last() -> Array:
	return calls[-1] if not calls.is_empty() else []
