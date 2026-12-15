@tool
class_name HapticWebBackend
extends HapticBackend
## Browser Vibration API (navigator.vibrate): on/off only, no amplitude. Not available in iOS Safari.

var _has: int = -1


## navigator.vibrate list: vibrate, pause, vibrate, ... (on/off only).
static func vibrate_list(pattern: HapticPattern, threshold: float = 0.15) -> PackedInt64Array:
	var onoff := HapticAndroidConverter.to_onoff(pattern, threshold)  # off, on, off, on ...
	if onoff.is_empty():
		return onoff
	if onoff[0] == 0:
		return onoff.slice(1)
	var out := PackedInt64Array([0])  # zero-length vibration so the leading gap becomes a pause
	out.append_array(onoff)
	return out


func get_name() -> String:
	return "web"


func _available() -> bool:
	if _has < 0:
		var r: Variant = JavaScriptBridge.eval("('vibrate' in navigator) ? 1 : 0", true)
		_has = 1 if (r is int or r is float) and int(r) == 1 else 0
	return _has == 1


func get_capabilities() -> Dictionary:
	var a := _available()
	return {"has_vibrator": a, "transients": a, "continuous": a, "patterns": a}


func is_supported() -> bool:
	return _available()


func _vibrate(list: PackedInt64Array) -> bool:
	if not _available() or list.is_empty():
		return false
	var parts := PackedStringArray()
	for v in list:
		parts.append(str(v))
	JavaScriptBridge.eval("navigator.vibrate([%s])" % ",".join(parts), true)
	return true


func impact(style: int, intensity: float) -> bool:
	return _vibrate(PackedInt64Array([int(round(10.0 + 25.0 * intensity))]))


func selection() -> bool:
	return _vibrate(PackedInt64Array([8]))


func notify(type: int) -> bool:
	return play_pattern(HapticPresets.notify_pattern(type).scaled(intensity_scale))


func transient(intensity: float, sharpness: float) -> bool:
	return _vibrate(PackedInt64Array([HapticAndroidConverter.transient_ms(sharpness)]))


func continuous(duration: float, intensity: float, sharpness: float) -> bool:
	return _vibrate(PackedInt64Array([int(round(duration * 1000.0))]))


func play_pattern(pattern: HapticPattern) -> bool:
	return _vibrate(vibrate_list(pattern))


func stop() -> void:
	if _available():
		JavaScriptBridge.eval("navigator.vibrate(0)", true)
