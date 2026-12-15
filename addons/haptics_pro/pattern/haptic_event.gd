@tool
class_name HapticEvent
extends Resource
## One event of a HapticPattern: a transient tap or a continuous buzz. Times in seconds, values 0..1.

enum Type { TRANSIENT = 0, CONTINUOUS = 1 }

const TRANSIENT_LENGTH := 0.02
const MAX_DURATION := 30.0
const MIN_DURATION := 0.01

@export var type: Type = Type.TRANSIENT
@export_range(0.0, 60.0, 0.001, "suffix:s") var time: float = 0.0
@export_range(0.0, 1.0, 0.01) var intensity: float = 1.0
@export_range(0.0, 1.0, 0.01) var sharpness: float = 0.5
@export_range(0.0, 30.0, 0.001, "suffix:s") var duration: float = 0.0
@export_range(0.0, 30.0, 0.001, "suffix:s") var attack: float = 0.0
@export_range(0.0, 30.0, 0.001, "suffix:s") var release: float = 0.0


static func make_transient(p_time: float, p_intensity: float = 1.0, p_sharpness: float = 0.5) -> HapticEvent:
	var e := HapticEvent.new()
	e.type = Type.TRANSIENT
	e.time = maxf(p_time, 0.0)
	e.intensity = clampf(p_intensity, 0.0, 1.0)
	e.sharpness = clampf(p_sharpness, 0.0, 1.0)
	return e


static func make_continuous(p_time: float, p_duration: float, p_intensity: float = 1.0, p_sharpness: float = 0.5,
		p_attack: float = 0.0, p_release: float = 0.0) -> HapticEvent:
	var e := HapticEvent.new()
	e.type = Type.CONTINUOUS
	e.time = maxf(p_time, 0.0)
	e.duration = clampf(p_duration, MIN_DURATION, MAX_DURATION)
	e.intensity = clampf(p_intensity, 0.0, 1.0)
	e.sharpness = clampf(p_sharpness, 0.0, 1.0)
	e.attack = maxf(p_attack, 0.0)
	e.release = maxf(p_release, 0.0)
	return e


func is_transient() -> bool:
	return type == Type.TRANSIENT


func get_length() -> float:
	return TRANSIENT_LENGTH if type == Type.TRANSIENT else duration


func get_end() -> float:
	return time + get_length()


func to_dict() -> Dictionary:
	var d := {
		"time": snappedf(time, 0.0001),
		"type": "transient" if type == Type.TRANSIENT else "continuous",
		"intensity": snappedf(intensity, 0.0001),
		"sharpness": snappedf(sharpness, 0.0001),
	}
	if type == Type.CONTINUOUS:
		d["duration"] = snappedf(duration, 0.0001)
		if attack > 0.0:
			d["attack"] = snappedf(attack, 0.0001)
		if release > 0.0:
			d["release"] = snappedf(release, 0.0001)
	return d


## Returns null when the dictionary is not a valid event.
static func from_dict(d: Dictionary) -> HapticEvent:
	var t := str(d.get("type", "transient")).to_lower()
	var tm := _num(d.get("time", 0.0), 0.0)
	var inten := _num(d.get("intensity", 1.0), 1.0)
	var sharp := _num(d.get("sharpness", 0.5), 0.5)
	if t == "transient":
		return make_transient(tm, inten, sharp)
	if t == "continuous":
		return make_continuous(tm, _num(d.get("duration", 0.1), 0.1), inten, sharp,
				_num(d.get("attack", 0.0), 0.0), _num(d.get("release", 0.0), 0.0))
	return null


func duplicate_event() -> HapticEvent:
	var e := HapticEvent.new()
	e.type = type
	e.time = time
	e.intensity = intensity
	e.sharpness = sharpness
	e.duration = duration
	e.attack = attack
	e.release = release
	return e


static func _num(v: Variant, fallback: float) -> float:
	if v is float or v is int:
		return float(v)
	return fallback
