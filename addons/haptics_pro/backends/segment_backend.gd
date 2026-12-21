@tool
class_name HapticSegmentBackend
extends HapticBackend
## Base for backends without native pattern playback: plays the waveform segments of a pattern with
## SceneTree timers (docs/API.md section 5.2). Subclasses implement _pulse(duration_ms, amplitude_0_1, sharpness).

var _generation := 0


func _pulse(duration_ms: int, amplitude: float, sharpness: float) -> bool:
	return false


func _segment_opts() -> Dictionary:
	return {"amplitude_control": true}


func transient(intensity: float, sharpness: float) -> bool:
	return _pulse(HapticAndroidConverter.transient_ms(sharpness), intensity, sharpness)


func continuous(duration: float, intensity: float, sharpness: float) -> bool:
	return _pulse(int(round(duration * 1000.0)), intensity, sharpness)


func impact(style: int, intensity: float) -> bool:
	var spec: Array = IMPACT_PULSES.get(style, IMPACT_PULSES[1])
	return _pulse(spec[0], intensity * spec[1], spec[2])


func selection() -> bool:
	return _pulse(8, 0.45 * intensity_scale, 0.9)


func notify(type: int) -> bool:
	return play_pattern(HapticPresets.notify_pattern(type).scaled(intensity_scale))


func play_pattern(pattern: HapticPattern) -> bool:
	var segs := HapticAndroidConverter.to_segments(pattern, _segment_opts())
	if segs.is_empty():
		return false
	_generation += 1
	var gen := _generation
	var ok := false
	for s in segs:
		if s.amplitude <= 0:
			continue
		if s.start_ms == 0:
			ok = _pulse(s.duration_ms, s.amplitude / 255.0, s.sharpness) or ok
		elif host and host.is_inside_tree():
			ok = true
			var tm := host.get_tree().create_timer(s.start_ms / 1000.0, true, false, true)
			tm.timeout.connect(_on_step.bind(gen, s.duration_ms, s.amplitude / 255.0, s.sharpness))
	return ok


func _on_step(gen: int, duration_ms: int, amplitude: float, sharpness: float) -> void:
	if gen == _generation:
		_pulse(duration_ms, amplitude, sharpness)


func stop() -> void:
	_generation += 1


## style -> [ms, amplitude factor, sharpness] (LIGHT, MEDIUM, HEAVY, SOFT, RIGID).
const IMPACT_PULSES := {
	0: [12, 0.45, 0.7],
	1: [18, 0.7, 0.5],
	2: [28, 1.0, 0.3],
	3: [16, 0.4, 0.1],
	4: [10, 0.9, 1.0],
}
