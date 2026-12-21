@tool
class_name HapticAndroidConverter
extends RefCounted
## Pure-GDScript conversion of a HapticPattern into Android VibrationEffect inputs (docs/API.md section 5).
## No engine or device calls: unit-testable headless. The same segments also drive the scheduled backends
## (Input.vibrate_handheld, gamepad rumble, web navigator.vibrate).

enum Primitive { CLICK = 1, THUD = 2, SPIN = 3, QUICK_RISE = 4, SLOW_RISE = 5, QUICK_FALL = 6, TICK = 7, LOW_TICK = 8 }

const PRIMITIVE_NAMES := {1: "click", 2: "thud", 3: "spin", 4: "quick_rise", 5: "slow_rise", 6: "quick_fall", 7: "tick", 8: "low_tick"}
## Estimated primitive lengths in ms, used when the device cannot report them (API < 31).
const PRIMITIVE_DURATION_MS := {1: 12, 2: 50, 3: 70, 4: 150, 5: 500, 6: 100, 7: 5, 8: 10}

const DEFAULT_OPTS := {
	"step_ms": 20,
	"amplitude_control": true,
	"onoff_threshold": 0.15,
	"min_amplitude": 1,
}


static func transient_ms(sharpness: float) -> int:
	return int(round(10.0 + 20.0 * (1.0 - clampf(sharpness, 0.0, 1.0))))


static func primitive_name(id: int) -> String:
	return PRIMITIVE_NAMES.get(id, "unknown")


static func primitive_names(ids: Variant) -> PackedStringArray:
	var out := PackedStringArray()
	if ids is PackedInt32Array or ids is PackedInt64Array or ids is Array:
		for id in ids:
			out.append(primitive_name(int(id)))
	return out


## Primitive for one transient, per docs/API.md table (before support fallbacks).
static func transient_primitive(intensity: float, sharpness: float) -> int:
	if sharpness < 0.3:
		return Primitive.THUD if intensity >= 0.6 else Primitive.LOW_TICK
	return Primitive.CLICK if intensity >= 0.5 else Primitive.TICK


static func _merge_opts(opts: Dictionary) -> Dictionary:
	var o := DEFAULT_OPTS.duplicate()
	for k in opts:
		o[k] = opts[k]
	return o


## Amplitude 0..1 (before 255 scaling) of event e at absolute time t (seconds), with curves and envelope.
static func _event_level(pattern: HapticPattern, e: HapticEvent, t: float) -> float:
	if e.is_transient():
		var end := e.time + transient_ms(e.sharpness) / 1000.0
		return e.intensity if t >= e.time and t < end else 0.0
	var start := e.time
	var stop := e.time + e.duration
	if t < start or t >= stop:
		return 0.0
	var env := 1.0
	if e.attack > 0.0 and t - start < e.attack:
		env = minf(env, (t - start) / e.attack)
	if e.release > 0.0 and stop - t < e.release:
		env = minf(env, (stop - t) / e.release)
	return clampf(e.intensity * env * pattern.intensity_multiplier(t), 0.0, 1.0)


static func _event_sharpness(pattern: HapticPattern, e: HapticEvent, t: float) -> float:
	if e.is_transient():
		return e.sharpness
	return clampf(e.sharpness + pattern.sharpness_offset(t), 0.0, 1.0)


## Timeline segments: Array of Dictionary {start_ms, duration_ms, amplitude (0..255), sharpness (0..1)}.
## Includes zero-amplitude gaps, merged, without a trailing gap.
static func to_segments(pattern: HapticPattern, opts: Dictionary = {}) -> Array:
	var o := _merge_opts(opts)
	var step: int = maxi(int(o.step_ms), 1)
	var bounds := {0: true}
	var needs_steps := not pattern.curves.is_empty()
	for e in pattern.events:
		var s := int(round(e.time * 1000.0))
		bounds[s] = true
		if e.is_transient():
			bounds[s + transient_ms(e.sharpness)] = true
		else:
			var end := int(round((e.time + e.duration) * 1000.0))
			bounds[end] = true
			if needs_steps or e.attack > 0.0 or e.release > 0.0:
				var t := s + step
				while t < end:
					bounds[t] = true
					t += step
	for c in pattern.curves:
		if c.points.size() > 0:
			bounds[int(round(c.get_start() * 1000.0))] = true
			bounds[int(round(c.get_end() * 1000.0))] = true
	var keys: Array = bounds.keys()
	keys.sort()
	var amp_control: bool = o.amplitude_control
	var threshold := int(round(float(o.onoff_threshold) * 255.0))
	var min_amp: int = clampi(int(o.min_amplitude), 1, 255)
	var segs: Array = []
	for i in range(keys.size() - 1):
		var a: int = keys[i]
		var b: int = keys[i + 1]
		if b <= a:
			continue
		var mid := (a + b) * 0.5 / 1000.0
		var level := 0.0
		var sharp := 0.5
		for e in pattern.events:
			var l := _event_level(pattern, e, mid)
			if l > level:
				level = l
				sharp = _event_sharpness(pattern, e, mid)
		var amp := int(round(level * 255.0))
		if amp_control:
			if amp > 0:
				amp = clampi(amp, min_amp, 255)
		else:
			amp = 255 if amp >= maxi(threshold, 1) else 0
		if amp == 0:
			sharp = 0.0
		if not segs.is_empty() and segs[-1].amplitude == amp and is_equal_approx(segs[-1].sharpness, sharp):
			segs[-1].duration_ms += b - a
		else:
			segs.append({"start_ms": a, "duration_ms": b - a, "amplitude": amp, "sharpness": sharp})
	while not segs.is_empty() and segs[-1].amplitude == 0:
		segs.pop_back()
	return segs


## VibrationEffect.createWaveform(timings, amplitudes, -1) inputs.
static func to_waveform(pattern: HapticPattern, opts: Dictionary = {}) -> Dictionary:
	var timings := PackedInt64Array()
	var amps := PackedInt32Array()
	var last_amp := -1
	for s in to_segments(pattern, opts):
		# Segments differing only by sharpness collapse here (Android has no sharpness).
		if s.amplitude == last_amp and timings.size() > 0:
			timings[timings.size() - 1] += s.duration_ms
		else:
			timings.append(s.duration_ms)
			amps.append(s.amplitude)
			last_amp = s.amplitude
	return {"timings": timings, "amplitudes": amps}


## Legacy Vibrator.vibrate(long[] pattern, -1) input: alternating off/on durations, starting with off.
static func to_onoff(pattern: HapticPattern, threshold: float = 0.15) -> PackedInt64Array:
	var wf := to_waveform(pattern, {"amplitude_control": false, "onoff_threshold": threshold})
	var out := PackedInt64Array()
	var want_on := false
	for i in wf.timings.size():
		var on: bool = wf.amplitudes[i] > 0
		if on != want_on:
			out.append(0)
			want_on = not want_on
		out.append(wf.timings[i])
		want_on = not want_on
	return out


## Last-resort one-shot: whole pattern as one buzz at its peak amplitude.
static func to_oneshot(pattern: HapticPattern) -> Dictionary:
	var peak := 0
	for s in to_segments(pattern):
		peak = maxi(peak, s.amplitude)
	return {"duration_ms": maxi(int(round(pattern.get_duration() * 1000.0)), 1), "amplitude": peak}


## Composition inputs {primitives, scales, start_ms}, or {} when the pattern is not representable with the
## supported primitives. `supported` = list of primitive ids, or null for "all".
static func to_composition(pattern: HapticPattern, supported: Variant = null) -> Dictionary:
	var prims := PackedInt32Array()
	var scales := PackedFloat32Array()
	var starts := PackedInt32Array()
	pattern.sort_events()
	for e in pattern.events:
		if e.intensity < 0.01:
			continue
		var id := 0
		if e.is_transient():
			id = transient_primitive(e.intensity, e.sharpness)
			if not _supports(supported, id):
				id = Primitive.CLICK if id == Primitive.THUD else (Primitive.TICK if id == Primitive.LOW_TICK else 0)
		else:
			if e.duration > 0.5:
				return {}
			var a := _event_level(pattern, e, e.time + e.duration * 0.1) / maxf(e.intensity, 0.0001)
			var b := _event_level(pattern, e, e.time + e.duration * 0.9) / maxf(e.intensity, 0.0001)
			if b - a > 0.3:
				id = Primitive.QUICK_RISE if e.duration <= 0.15 else Primitive.SLOW_RISE
			elif a - b > 0.3:
				id = Primitive.QUICK_FALL
			else:
				return {}
		if id == 0 or not _supports(supported, id):
			return {}
		prims.append(id)
		scales.append(clampf(e.intensity, 0.0, 1.0))
		starts.append(int(round(e.time * 1000.0)))
	if prims.is_empty():
		return {}
	return {"primitives": prims, "scales": scales, "start_ms": starts}


## Delays for VibrationEffect.Composition.addPrimitive(id, scale, delay) from absolute starts, using the
## estimate table (natives use getPrimitiveDurations when available).
static func composition_delays(comp: Dictionary, durations: Dictionary = PRIMITIVE_DURATION_MS) -> PackedInt32Array:
	var out := PackedInt32Array()
	var prev_end := 0
	for i in comp.primitives.size():
		var start: int = comp.start_ms[i]
		out.append(maxi(start - prev_end, 0))
		prev_end = maxi(start, prev_end) + int(durations.get(comp.primitives[i], 0))
	return out


## "composition" | "waveform" | "oneshot" | "none" for the given (merged) capabilities.
static func choose_strategy(pattern: HapticPattern, caps: Dictionary) -> String:
	if pattern == null or pattern.is_empty() or not caps.get("has_vibrator", false):
		return "none"
	if caps.get("composition", false):
		var ids: Variant = caps.get("primitive_ids", null)
		if not to_composition(pattern, ids).is_empty():
			return "composition"
	if caps.get("native_patterns", true):
		return "waveform"
	return "oneshot"


static func _supports(supported: Variant, id: int) -> bool:
	if supported == null:
		return true
	for s in supported:
		if int(s) == id:
			return true
	return false
