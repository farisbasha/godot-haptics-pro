@tool
@icon("res://addons/haptics_pro/icon_editor.svg")
class_name HapticPattern
extends Resource
## A portable haptic pattern: timed transient / continuous events plus optional parameter curves.
## Serializes to the "haptics_pro.pattern" JSON format (see docs/API.md section 2).

const C := preload("res://addons/haptics_pro/constants.gd")

@export var name: String = ""
@export var events: Array[HapticEvent] = []
@export var curves: Array[HapticCurve] = []


func add_transient(time: float, intensity: float = 1.0, sharpness: float = 0.5) -> HapticPattern:
	events.append(HapticEvent.make_transient(time, intensity, sharpness))
	return self


func add_continuous(time: float, duration: float, intensity: float = 1.0, sharpness: float = 0.5,
		attack: float = 0.0, release: float = 0.0) -> HapticPattern:
	events.append(HapticEvent.make_continuous(time, duration, intensity, sharpness, attack, release))
	return self


func add_curve(parameter: int, time: float, points: Array) -> HapticPattern:
	curves.append(HapticCurve.make(parameter, time, points))
	return self


func sort_events() -> void:
	events.sort_custom(func(a: HapticEvent, b: HapticEvent) -> bool: return a.time < b.time)


func is_empty() -> bool:
	return events.is_empty()


func get_duration() -> float:
	var d := 0.0
	for e in events:
		d = maxf(d, e.get_end())
	return d


## True when a plain event list (no curves, attack or release) describes this pattern exactly.
func is_simple() -> bool:
	if not curves.is_empty():
		return false
	for e in events:
		if e.attack > 0.0 or e.release > 0.0:
			return false
	return true


## Intensity multiplier at absolute time t from INTENSITY curves (product of covering curves).
func intensity_multiplier(t: float) -> float:
	var m := 1.0
	for c in curves:
		if c.parameter == HapticCurve.Parameter.INTENSITY and c.covers(t):
			m *= c.sample(t)
	return clampf(m, 0.0, 1.0)


func sharpness_offset(t: float) -> float:
	var o := 0.0
	for c in curves:
		if c.parameter == HapticCurve.Parameter.SHARPNESS and c.covers(t):
			o += c.sample(t)
	return o


## Deep copy with every event intensity multiplied by `scale` (sharpness and curves unchanged).
func scaled(scale: float) -> HapticPattern:
	var p := HapticPattern.new()
	p.name = name
	var s := clampf(scale, 0.0, 1.0)
	for e in events:
		var ne := e.duplicate_event()
		ne.intensity = clampf(e.intensity * s, 0.0, 1.0)
		p.events.append(ne)
	for c in curves:
		p.curves.append(c.duplicate_curve())
	return p


## Flat (time, intensity, sharpness, duration) quadruples for the iOS bridge play_pattern().
func to_quadruples() -> PackedFloat32Array:
	sort_events()
	var out := PackedFloat32Array()
	for e in events:
		out.append(e.time)
		out.append(e.intensity)
		out.append(e.sharpness)
		out.append(0.0 if e.is_transient() else e.duration)
	return out


func to_dict() -> Dictionary:
	sort_events()
	var ev := []
	for e in events:
		ev.append(e.to_dict())
	var d := {
		"format": C.PATTERN_FORMAT,
		"version": C.PATTERN_FORMAT_VERSION,
		"name": name,
		"events": ev,
	}
	if not curves.is_empty():
		var cv := []
		for c in curves:
			cv.append(c.to_dict())
		d["curves"] = cv
	return d


func to_json(indent: String = "  ") -> String:
	return JSON.stringify(to_dict(), indent, false)


## Builds a pattern from a dictionary. Returns null if there is no usable "events" array.
static func from_dict(d: Dictionary) -> HapticPattern:
	var raw_events: Variant = d.get("events", null)
	if not raw_events is Array:
		return null
	var p := HapticPattern.new()
	p.name = str(d.get("name", ""))
	for re in raw_events:
		if re is Dictionary:
			var e := HapticEvent.from_dict(re)
			if e:
				p.events.append(e)
	var raw_curves: Variant = d.get("curves", [])
	if raw_curves is Array:
		for rc in raw_curves:
			if rc is Dictionary:
				var c := HapticCurve.from_dict(rc)
				if c:
					p.curves.append(c)
	p.sort_events()
	return p


static func from_json(text: String) -> HapticPattern:
	var json := JSON.new()
	if json.parse(text) != OK:
		push_warning("HapticPattern: JSON parse error at line %d: %s" % [json.get_error_line(), json.get_error_message()])
		return null
	if not json.data is Dictionary:
		return null
	return from_dict(json.data)


static func load_file(path: String) -> HapticPattern:
	if path.ends_with(".tres") or path.ends_with(".res"):
		var r := load(path)
		return r as HapticPattern
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_warning("HapticPattern: cannot open %s" % path)
		return null
	return from_json(f.get_as_text())


func save_json(path: String) -> Error:
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f == null:
		return FileAccess.get_open_error()
	f.store_string(to_json())
	return OK
