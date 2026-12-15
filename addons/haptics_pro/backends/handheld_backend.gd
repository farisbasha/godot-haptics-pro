@tool
class_name HapticHandheldBackend
extends HapticSegmentBackend
## Mobile without the native plugin: Input.vibrate_handheld(duration_ms, amplitude). No sharpness; amplitude
## only where the OS supports it (Android API 26+).


func get_name() -> String:
	return "handheld"


func get_capabilities() -> Dictionary:
	return {"has_vibrator": true, "amplitude_control": OS.get_name() == "Android", "transients": true,
			"continuous": true, "patterns": true}


func is_supported() -> bool:
	return true


func _pulse(duration_ms: int, amplitude: float, sharpness: float) -> bool:
	if duration_ms <= 0 or amplitude <= 0.0:
		return false
	Input.vibrate_handheld(duration_ms, clampf(amplitude, 0.01, 1.0))
	return true


func stop() -> void:
	super.stop()
	Input.vibrate_handheld(1, 0.01)
