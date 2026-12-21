@tool
class_name HapticAhap
extends RefCounted
## Pattern <-> AHAP (Apple Haptic and Audio Pattern) conversion in pure GDScript (docs/API.md section 6).

const C := preload("res://addons/haptics_pro/constants.gd")


static func _param(id: String, value: float) -> Dictionary:
	return {"ParameterID": id, "ParameterValue": snappedf(value, 0.0001)}


static func to_ahap(pattern: HapticPattern) -> Dictionary:
	pattern.sort_events()
	var items := []
	for e in pattern.events:
		var params := [_param("HapticIntensity", e.intensity), _param("HapticSharpness", e.sharpness)]
		var ev := {"Time": snappedf(e.time, 0.0001)}
		if e.is_transient():
			ev["EventType"] = "HapticTransient"
		else:
			ev["EventType"] = "HapticContinuous"
			ev["EventDuration"] = snappedf(e.duration, 0.0001)
			if e.attack > 0.0:
				params.append(_param("AttackTime", e.attack))
			if e.release > 0.0:
				params.append(_param("ReleaseTime", e.release))
		ev["EventParameters"] = params
		items.append({"Event": ev})
	for c in pattern.curves:
		var pts := []
		for p in c.points:
			pts.append({"Time": snappedf(p.x, 0.0001), "ParameterValue": snappedf(p.y, 0.0001)})
		items.append({"ParameterCurve": {
			"ParameterID": "HapticIntensityControl" if c.parameter == HapticCurve.Parameter.INTENSITY else "HapticSharpnessControl",
			"Time": snappedf(c.time, 0.0001),
			"ParameterCurveControlPoints": pts,
		}})
	return {
		"Version": 1.0,
		"Metadata": {"Project": C.PLUGIN_NAME, "Created": pattern.name if pattern.name != "" else "pattern"},
		"Pattern": items,
	}


static func to_ahap_json(pattern: HapticPattern) -> String:
	return JSON.stringify(to_ahap(pattern))


static func _parse(source: Variant) -> Variant:
	if source is Dictionary:
		return source
	if source is String:
		var json := JSON.new()
		if json.parse(source) != OK:
			push_warning("HapticAhap: JSON parse error at line %d: %s" % [json.get_error_line(), json.get_error_message()])
			return null
		return json.data
	return null


static func _num(v: Variant, fallback: float) -> float:
	return float(v) if (v is float or v is int) else fallback


static func _params(list: Variant) -> Dictionary:
	var out := {}
	if list is Array:
		for p in list:
			if p is Dictionary and p.has("ParameterID"):
				out[str(p.ParameterID)] = _num(p.get("ParameterValue", 0.0), 0.0)
	return out


## AHAP text or parsed Dictionary -> HapticPattern. Audio events and unknown keys are ignored. Null on error.
static func from_ahap(source: Variant, name: String = "") -> HapticPattern:
	var data: Variant = _parse(source)
	if not data is Dictionary or not data.get("Pattern", null) is Array:
		push_warning("HapticAhap: not an AHAP document (missing Pattern array)")
		return null
	var p := HapticPattern.new()
	p.name = name
	var held := []  # dynamic single parameters: [time, parameter, value]
	for item in data.Pattern:
		if not item is Dictionary:
			continue
		if item.has("Event") and item.Event is Dictionary:
			var ev: Dictionary = item.Event
			var params := _params(ev.get("EventParameters", []))
			var t := _num(ev.get("Time", 0.0), 0.0)
			var inten: float = params.get("HapticIntensity", 1.0)
			var sharp: float = params.get("HapticSharpness", 0.5)
			match str(ev.get("EventType", "")):
				"HapticTransient":
					p.add_transient(t, inten, sharp)
				"HapticContinuous":
					p.add_continuous(t, _num(ev.get("EventDuration", 0.1), 0.1), inten, sharp,
							params.get("AttackTime", 0.0), params.get("ReleaseTime", 0.0))
		elif item.has("ParameterCurve") and item.ParameterCurve is Dictionary:
			var pc: Dictionary = item.ParameterCurve
			var which := _curve_param(str(pc.get("ParameterID", "")))
			if which < 0:
				continue
			var pts := []
			var raw: Variant = pc.get("ParameterCurveControlPoints", [])
			if raw is Array:
				for cp in raw:
					if cp is Dictionary:
						pts.append(Vector2(_num(cp.get("Time", 0.0), 0.0), _num(cp.get("ParameterValue", 0.0), 0.0)))
			if not pts.is_empty():
				p.add_curve(which, _num(pc.get("Time", 0.0), 0.0), pts)
		elif item.has("Parameter") and item.Parameter is Dictionary:
			var dp: Dictionary = item.Parameter
			var which2 := _curve_param(str(dp.get("ParameterID", "")))
			if which2 >= 0:
				held.append([_num(dp.get("Time", 0.0), 0.0), which2, _num(dp.get("ParameterValue", 0.0), 0.0)])
	p.sort_events()
	if not held.is_empty():
		held.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var end := maxf(p.get_duration(), 0.0)
		for i in held.size():
			var nxt := end
			for j in range(i + 1, held.size()):
				if held[j][1] == held[i][1]:
					nxt = held[j][0]
					break
			var span := maxf(nxt - held[i][0], 0.0)
			if span > 0.0:
				p.add_curve(held[i][1], held[i][0], [Vector2(0, held[i][2]), Vector2(span, held[i][2])])
	return p


static func _curve_param(id: String) -> int:
	if id == "HapticIntensityControl":
		return HapticCurve.Parameter.INTENSITY
	if id == "HapticSharpnessControl":
		return HapticCurve.Parameter.SHARPNESS
	return -1


## Copy of an AHAP dictionary with every HapticIntensity multiplied by `scale` and (optionally) audio
## events removed. Used before handing raw AHAP files to iOS.
static func scale_ahap(data: Dictionary, scale: float, strip_audio: bool = true) -> Dictionary:
	var out: Dictionary = data.duplicate(true)
	var s := clampf(scale, 0.0, 1.0)
	var items := []
	for item in out.get("Pattern", []):
		if item is Dictionary and item.has("Event") and item.Event is Dictionary:
			var ev: Dictionary = item.Event
			var et := str(ev.get("EventType", ""))
			if strip_audio and et.begins_with("Audio"):
				continue
			var params: Variant = ev.get("EventParameters", [])
			var has_intensity := false
			if params is Array:
				for prm in params:
					if prm is Dictionary and prm.get("ParameterID", "") == "HapticIntensity":
						prm.ParameterValue = clampf(_num(prm.get("ParameterValue", 1.0), 1.0) * s, 0.0, 1.0)
						has_intensity = true
			if not has_intensity and et.begins_with("Haptic") and params is Array:
				params.append(_param("HapticIntensity", s))
		items.append(item)
	out["Pattern"] = items
	return out
