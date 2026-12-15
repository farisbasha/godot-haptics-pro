@tool
class_name HapticGamepadBackend
extends HapticSegmentBackend
## Desktop / console: routes effects to Input.start_joy_vibration when enabled and a joypad is connected.
## Sharpness mixes the motors: crisp -> weak (high-frequency) motor, dull -> strong motor.

var enabled := false
var device := 0


func get_name() -> String:
	return "gamepad"


func _has_pad() -> bool:
	return enabled and Input.get_connected_joypads().has(device)


func get_capabilities() -> Dictionary:
	var pad := _has_pad()
	return {"has_vibrator": pad, "amplitude_control": pad, "transients": pad, "continuous": pad, "patterns": pad,
			"gamepad": pad}


func is_supported() -> bool:
	return _has_pad()


static func motor_mix(amplitude: float, sharpness: float) -> Vector2:
	var a := clampf(amplitude, 0.0, 1.0)
	var s := clampf(sharpness, 0.0, 1.0)
	# x = weak motor, y = strong motor; both get a share so mid sharpness drives both.
	return Vector2(a * clampf(0.25 + s, 0.0, 1.0), a * clampf(1.25 - s, 0.0, 1.0))


func _pulse(duration_ms: int, amplitude: float, sharpness: float) -> bool:
	if not _has_pad() or duration_ms <= 0 or amplitude <= 0.0:
		return false
	var m := motor_mix(amplitude, sharpness)
	# Gamepad motors need ~40 ms to spin up; shorter pulses are not felt.
	Input.start_joy_vibration(device, m.x, m.y, maxf(duration_ms, 40) / 1000.0)
	return true


func stop() -> void:
	super.stop()
	if enabled:
		Input.stop_joy_vibration(device)
