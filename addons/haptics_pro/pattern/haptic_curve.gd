@tool
class_name HapticCurve
extends Resource
## A parameter curve (AHAP ParameterCurve semantics). INTENSITY multiplies (0..1) the intensity of continuous
## events active inside the curve's span; SHARPNESS adds an offset (-1..1). Points: x = time relative to
## `time`, y = value. Linear interpolation.

enum Parameter { INTENSITY = 0, SHARPNESS = 1 }

@export var parameter: Parameter = Parameter.INTENSITY
@export_range(0.0, 60.0, 0.001, "suffix:s") var time: float = 0.0
@export var points: PackedVector2Array = PackedVector2Array()


static func make(p_parameter: int, p_time: float, p_points: Array) -> HapticCurve:
	var c := HapticCurve.new()
	c.parameter = p_parameter
	c.time = maxf(p_time, 0.0)
	var pts := PackedVector2Array()
	for p in p_points:
		pts.append(Vector2(p.x, p.y))
	c.points = pts
	c.normalize()
	return c


func normalize() -> void:
	var arr: Array = Array(points)
	arr.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out := PackedVector2Array()
	var lo := 0.0 if parameter == Parameter.INTENSITY else -1.0
	for p: Vector2 in arr:
		out.append(Vector2(maxf(p.x, 0.0), clampf(p.y, lo, 1.0)))
	points = out


func get_start() -> float:
	return time + (points[0].x if points.size() > 0 else 0.0)


func get_end() -> float:
	return time + (points[points.size() - 1].x if points.size() > 0 else 0.0)


## True when absolute time `t` is inside the curve span.
func covers(t: float) -> bool:
	return points.size() > 0 and t >= get_start() - 0.000001 and t <= get_end() + 0.000001


## Value at absolute time `t` (caller checks covers()).
func sample(t: float) -> float:
	if points.is_empty():
		return 1.0 if parameter == Parameter.INTENSITY else 0.0
	var local := t - time
	if local <= points[0].x:
		return points[0].y
	for i in range(1, points.size()):
		var a := points[i - 1]
		var b := points[i]
		if local <= b.x:
			if b.x - a.x <= 0.0:
				return b.y
			return lerpf(a.y, b.y, (local - a.x) / (b.x - a.x))
	return points[points.size() - 1].y


func to_dict() -> Dictionary:
	var pts := []
	for p in points:
		pts.append({"time": snappedf(p.x, 0.0001), "value": snappedf(p.y, 0.0001)})
	return {
		"parameter": "intensity" if parameter == Parameter.INTENSITY else "sharpness",
		"time": snappedf(time, 0.0001),
		"points": pts,
	}


static func from_dict(d: Dictionary) -> HapticCurve:
	var param_name := str(d.get("parameter", "intensity")).to_lower()
	var param := Parameter.INTENSITY
	if param_name == "sharpness":
		param = Parameter.SHARPNESS
	elif param_name != "intensity":
		return null
	var pts := []
	var raw: Variant = d.get("points", [])
	if raw is Array:
		for p in raw:
			if p is Dictionary:
				pts.append(Vector2(HapticEvent._num(p.get("time", 0.0), 0.0), HapticEvent._num(p.get("value", 0.0), 0.0)))
	if pts.is_empty():
		return null
	return make(param, HapticEvent._num(d.get("time", 0.0), 0.0), pts)


func duplicate_curve() -> HapticCurve:
	var c := HapticCurve.new()
	c.parameter = parameter
	c.time = time
	c.points = points.duplicate()
	return c
