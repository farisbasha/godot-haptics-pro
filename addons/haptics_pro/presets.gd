@tool
class_name HapticPresets
extends RefCounted
## Built-in presets (docs/API.md section 3). Each is a HapticPattern; some carry a semantic hint used instead when the
## backend has a native call for it (e.g. "notify:0" -> UINotificationFeedbackGenerator success).

const NAMES := ["tick", "tap", "pop", "click", "thud", "soft", "double", "triple", "purr", "rumble", "buzz",
		"heartbeat", "success", "warning", "error", "ramp_up", "ramp_down", "explosion", "coin", "land", "charge"]

## preset -> [kind, arg]
const HINTS := {
	"tick": ["selection", 0],
	"tap": ["impact", 0],
	"pop": ["impact", 1],
	"click": ["impact", 4],
	"thud": ["impact", 2],
	"soft": ["impact", 3],
	"success": ["notify", 0],
	"warning": ["notify", 1],
	"error": ["notify", 2],
}


static func has(name: String) -> bool:
	return NAMES.has(name)


static func hint(name: String) -> Array:
	return HINTS.get(name, [])


static func notify_pattern(type: int) -> HapticPattern:
	match type:
		0:
			return build("success")
		1:
			return build("warning")
	return build("error")


static func build(name: String) -> HapticPattern:
	var p := HapticPattern.new()
	p.name = name
	match name:
		"tick":
			p.add_transient(0.0, 0.45, 0.9)
		"tap":
			p.add_transient(0.0, 0.7, 0.6)
		"pop":
			p.add_transient(0.0, 1.0, 0.75)
		"click":
			p.add_transient(0.0, 0.9, 1.0)
		"thud":
			p.add_transient(0.0, 1.0, 0.1)
			p.add_continuous(0.0, 0.08, 0.6, 0.1, 0.0, 0.06)
		"soft":
			p.add_transient(0.0, 0.6, 0.15)
		"double":
			p.add_transient(0.0, 0.9, 0.7).add_transient(0.09, 0.9, 0.7)
		"triple":
			p.add_transient(0.0, 0.85, 0.7).add_transient(0.08, 0.85, 0.7).add_transient(0.16, 0.85, 0.7)
		"purr":
			p.add_continuous(0.0, 0.6, 0.45, 0.1, 0.05, 0.1)
			p.add_curve(HapticCurve.Parameter.INTENSITY, 0.0, [Vector2(0.0, 0.7), Vector2(0.15, 1.0),
					Vector2(0.3, 0.7), Vector2(0.45, 1.0), Vector2(0.6, 0.7)])
		"rumble":
			p.add_continuous(0.0, 0.5, 1.0, 0.05)
			p.add_curve(HapticCurve.Parameter.INTENSITY, 0.0, [Vector2(0.0, 1.0), Vector2(0.5, 0.2)])
		"buzz":
			p.add_continuous(0.0, 0.25, 0.8, 0.8)
		"heartbeat":
			for beat in 2:
				var t := beat * 0.8
				p.add_transient(t, 1.0, 0.3).add_transient(t + 0.16, 0.7, 0.2)
		"success":
			p.add_transient(0.0, 0.6, 0.6).add_transient(0.1, 1.0, 0.8)
		"warning":
			p.add_transient(0.0, 0.9, 0.5).add_transient(0.15, 0.9, 0.5)
		"error":
			p.add_transient(0.0, 1.0, 0.2).add_transient(0.08, 1.0, 0.2).add_transient(0.16, 1.0, 0.2)
		"ramp_up":
			p.add_continuous(0.0, 0.4, 1.0, 0.5)
			p.add_curve(HapticCurve.Parameter.INTENSITY, 0.0, [Vector2(0.0, 0.0), Vector2(0.4, 1.0)])
		"ramp_down":
			p.add_continuous(0.0, 0.4, 1.0, 0.5)
			p.add_curve(HapticCurve.Parameter.INTENSITY, 0.0, [Vector2(0.0, 1.0), Vector2(0.4, 0.0)])
		"explosion":
			p.add_transient(0.0, 1.0, 0.4)
			p.add_continuous(0.02, 0.7, 1.0, 0.1, 0.0, 0.3)
			p.add_curve(HapticCurve.Parameter.INTENSITY, 0.02, [Vector2(0.0, 1.0), Vector2(0.2, 0.6), Vector2(0.7, 0.0)])
		"coin":
			p.add_transient(0.0, 0.6, 1.0).add_transient(0.06, 1.0, 1.0)
		"land":
			p.add_transient(0.0, 0.9, 0.2)
			p.add_continuous(0.0, 0.05, 0.5, 0.1, 0.0, 0.04)
		"charge":
			p.add_continuous(0.0, 0.8, 1.0, 0.2)
			p.add_curve(HapticCurve.Parameter.INTENSITY, 0.0, [Vector2(0.0, 0.1), Vector2(0.8, 1.0)])
			p.add_curve(HapticCurve.Parameter.SHARPNESS, 0.0, [Vector2(0.0, 0.0), Vector2(0.8, 0.6)])
			p.add_transient(0.8, 1.0, 1.0)
		_:
			return null
	return p
