@tool
class_name HapticRateLimiter
extends RefCounted
## Drops effects that arrive too fast: any effect within `global_ms` of the last accepted one, or the same
## effect key within `same_effect_ms`. Time is injected so it is testable.

var global_ms := 16
var same_effect_ms := 40
var _last_any := -1000000
var _last_by_key: Dictionary = {}


func configure(p_global_ms: int, p_same_effect_ms: int) -> void:
	global_ms = maxi(p_global_ms, 0)
	same_effect_ms = maxi(p_same_effect_ms, 0)


## Returns true (and records the effect) if it may play at `now_ms`.
func allow(key: String, now_ms: int) -> bool:
	if global_ms > 0 and now_ms - _last_any < global_ms:
		return false
	if same_effect_ms > 0 and now_ms - int(_last_by_key.get(key, -1000000)) < same_effect_ms:
		return false
	_last_any = now_ms
	_last_by_key[key] = now_ms
	if _last_by_key.size() > 256:
		_last_by_key.clear()
		_last_by_key[key] = now_ms
	return true


func reset() -> void:
	_last_any = -1000000
	_last_by_key.clear()
