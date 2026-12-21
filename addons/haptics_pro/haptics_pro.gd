extends Node
## Haptics Pro for Godot: the `HapticsPro` autoload. One semantic API over iOS (Core Haptics / UIKit),
## Android (VibrationEffect), web (Vibration API), mobile fallback (Input.vibrate_handheld) and gamepad rumble.
## Contract: docs/API.md. Every play call returns true when handed to a backend, false when dropped.

signal played(kind: String, detail: String)
signal dropped(kind: String, reason: String)
signal pattern_finished(name: String)
signal backend_changed(name: String)
signal native_error(message: String)

enum ImpactStyle { LIGHT = 0, MEDIUM = 1, HEAVY = 2, SOFT = 3, RIGID = 4 }
enum NotifyType { SUCCESS = 0, WARNING = 1, ERROR = 2 }

const C := preload("res://addons/haptics_pro/constants.gd")

## Use native semantic calls (UIKit impact/notify, Android predefined/view haptics) for presets that have one.
var use_native_hints := true

var _backend: HapticBackend
var _enabled := true
var _scale := 1.0
var _limiter := HapticRateLimiter.new()
var _custom_presets: Dictionary = {}
var _preset_cache: Dictionary = {}
var _gamepad_rumble := false
var _gamepad_device := 0
var _handheld_fallback := true
var _generation := 0
## Tests set this to drive the rate limiter clock; -1 = real time.
var now_ms_override := -1


func _ready() -> void:
	if _backend == null:
		detect_backend()


# ---------------------------------------------------------------- backend selection

## Picks the best backend for this platform (docs/API.md section 4 detection order).
func detect_backend() -> void:
	var b: HapticBackend
	if Engine.has_singleton(C.IOS_SINGLETON):
		b = HapticIOSBackend.new(Engine.get_singleton(C.IOS_SINGLETON))
	elif Engine.has_singleton(C.ANDROID_SINGLETON):
		b = HapticAndroidBackend.new(Engine.get_singleton(C.ANDROID_SINGLETON))
	elif OS.has_feature("web") and ClassDB.class_exists("JavaScriptBridge"):
		b = HapticWebBackend.new()
	elif OS.has_feature("mobile") and _handheld_fallback:
		b = HapticHandheldBackend.new()
	elif not OS.has_feature("mobile") and not OS.has_feature("web"):
		var g := HapticGamepadBackend.new()
		g.enabled = _gamepad_rumble
		g.device = _gamepad_device
		b = g
	else:
		b = HapticNullBackend.new()
	set_backend(b)


func set_backend(backend: HapticBackend) -> void:
	if _backend and _backend.error.is_connected(_on_backend_error):
		_backend.error.disconnect(_on_backend_error)
	_backend = backend if backend else HapticNullBackend.new()
	_backend.host = self
	_backend.intensity_scale = _scale
	_backend.error.connect(_on_backend_error)
	backend_changed.emit(_backend.get_name())


func get_backend() -> HapticBackend:
	return _backend


func get_backend_name() -> String:
	return _backend.get_name() if _backend else "none"


func _on_backend_error(msg: String) -> void:
	native_error.emit(msg)


# ---------------------------------------------------------------- policy

func set_enabled(on: bool) -> void:
	_enabled = on
	if not on:
		stop_all()


func is_enabled() -> bool:
	return _enabled


func set_intensity_scale(scale: float) -> void:
	_scale = clampf(scale, 0.0, 1.0)
	if _backend:
		_backend.intensity_scale = _scale


func get_intensity_scale() -> float:
	return _scale


func set_rate_limit(global_ms: int, same_effect_ms: int) -> void:
	_limiter.configure(global_ms, same_effect_ms)


func reset_rate_limit() -> void:
	_limiter.reset()


func set_gamepad_rumble(on: bool, device: int = 0) -> void:
	_gamepad_rumble = on
	_gamepad_device = device
	if _backend is HapticGamepadBackend:
		_backend.enabled = on
		_backend.device = device


func set_handheld_fallback(on: bool) -> void:
	_handheld_fallback = on


# ---------------------------------------------------------------- introspection

func is_supported() -> bool:
	return _backend != null and _backend.is_supported()


func capabilities() -> Dictionary:
	var caps := {
		"platform": _platform(),
		"backend": get_backend_name(),
		"bridge_version": 0,
		"has_vibrator": false,
		"amplitude_control": false,
		"sharpness": false,
		"transients": false,
		"continuous": false,
		"patterns": false,
		"native_patterns": false,
		"ahap": false,
		"core_haptics": false,
		"composition": false,
		"primitives": PackedStringArray(),
		"predefined": false,
		"gamepad": false,
		"native_info": "",
	}
	if _backend:
		var b := _backend.get_capabilities()
		for k in b:
			caps[k] = b[k]
	return caps


func _platform() -> String:
	if OS.has_feature("web"):
		return "web"
	if OS.has_feature("ios"):
		return "ios"
	if OS.has_feature("android"):
		return "android"
	return "desktop"


func list_presets() -> PackedStringArray:
	var out := PackedStringArray(HapticPresets.NAMES)
	for k in _custom_presets:
		if not out.has(k):
			out.append(k)
	return out


func get_preset(name: String) -> HapticPattern:
	if _custom_presets.has(name):
		return _custom_presets[name]
	if not _preset_cache.has(name):
		var p := HapticPresets.build(name)
		if p == null:
			return null
		_preset_cache[name] = p
	return _preset_cache[name]


func register_preset(name: String, pattern: HapticPattern) -> void:
	if pattern:
		_custom_presets[name] = pattern
	else:
		_custom_presets.erase(name)


# ---------------------------------------------------------------- effects

func impact(style: int = ImpactStyle.MEDIUM, intensity: float = 1.0) -> bool:
	style = clampi(style, 0, 4)
	if not _gate("impact", "impact:%d" % style):
		return false
	return _done("impact", str(style), _backend.impact(style, clampf(intensity, 0.0, 1.0) * _scale))


func selection() -> bool:
	if not _gate("selection", "selection"):
		return false
	# Selection has no intensity parameter natively; a zero scale already returned from _gate().
	return _done("selection", "", _backend.selection())


func notify(type: int) -> bool:
	type = clampi(type, 0, 2)
	if not _gate("notify", "notify:%d" % type):
		return false
	return _done("notify", str(type), _backend.notify(type))


func transient(intensity: float = 1.0, sharpness: float = 0.5) -> bool:
	if not _gate("transient", "transient"):
		return false
	return _done("transient", "", _backend.transient(clampf(intensity, 0.0, 1.0) * _scale, clampf(sharpness, 0.0, 1.0)))


func continuous(duration: float, intensity: float = 1.0, sharpness: float = 0.5) -> bool:
	if not _gate("continuous", "continuous"):
		return false
	var d := clampf(duration, HapticEvent.MIN_DURATION, HapticEvent.MAX_DURATION)
	return _done("continuous", "", _backend.continuous(d, clampf(intensity, 0.0, 1.0) * _scale, clampf(sharpness, 0.0, 1.0)))


## `pattern`: HapticPattern, pattern Dictionary or JSON String.
func play_pattern(pattern: Variant) -> bool:
	var p := _to_pattern(pattern)
	if p == null or p.is_empty():
		dropped.emit("pattern", "invalid")
		return false
	if not _gate("pattern", "pattern:" + p.name):
		return false
	return _play_pattern_now(p, "pattern")


func play_preset(name: String) -> bool:
	var p := get_preset(name)
	if p == null:
		dropped.emit("preset", "invalid")
		return false
	if not _gate("preset", "preset:" + name):
		return false
	if use_native_hints and not _custom_presets.has(name):
		var h := HapticPresets.hint(name)
		if not h.is_empty() and _backend.has_semantic(h[0]):
			var ok := false
			match h[0]:
				"selection":
					ok = _backend.selection()
				"impact":
					ok = _backend.impact(h[1], _scale)
				"notify":
					ok = _backend.notify(h[1])
			if ok:
				return _done("preset", name, true)
	return _play_pattern_now(p, "preset")


## AHAP file (res://, user:// or absolute path). Native on iOS with Core Haptics; converted elsewhere.
func play_ahap(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		dropped.emit("ahap", "invalid")
		return false
	return play_ahap_string(f.get_as_text(), path.get_file().get_basename())


func play_ahap_string(text: String, name: String = "ahap") -> bool:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		dropped.emit("ahap", "invalid")
		return false
	var pattern := HapticAhap.from_ahap(json.data, name)
	if pattern == null or pattern.is_empty():
		dropped.emit("ahap", "invalid")
		return false
	if not _gate("ahap", "ahap:" + name):
		return false
	var scaled_data := HapticAhap.scale_ahap(json.data, _scale)
	var scaled_pattern := pattern.scaled(_scale)
	if _backend.play_ahap(scaled_data, scaled_pattern):
		_finish_later(scaled_pattern)
		return _done("ahap", name, true)
	return _play_scaled(scaled_pattern, "ahap")


func stop_all() -> void:
	_generation += 1
	if _backend:
		_backend.stop()


func prepare() -> void:
	if _backend:
		_backend.prepare()


# ---------------------------------------------------------------- internals

func _now() -> int:
	return now_ms_override if now_ms_override >= 0 else Time.get_ticks_msec()


func _gate(kind: String, key: String) -> bool:
	if not _enabled:
		dropped.emit(kind, "disabled")
		return false
	if _scale <= 0.0:
		dropped.emit(kind, "disabled")
		return false
	if _backend == null or not _backend.is_supported():
		dropped.emit(kind, "unsupported")
		return false
	if not _limiter.allow(key, _now()):
		dropped.emit(kind, "rate_limited")
		return false
	return true


func _done(kind: String, detail: String, ok: bool) -> bool:
	if ok:
		played.emit(kind, detail)
	else:
		dropped.emit(kind, "unsupported")
	return ok


func _play_pattern_now(p: HapticPattern, kind: String) -> bool:
	return _play_scaled(p.scaled(_scale), kind)


func _play_scaled(scaled: HapticPattern, kind: String) -> bool:
	var ok := _backend.play_pattern(scaled)
	if not ok and _backend.has_semantic("impact"):
		ok = _schedule_impacts(scaled)
	if ok:
		_finish_later(scaled)
	return _done(kind, scaled.name, ok)


## Fallback for backends with impacts but no pattern engine (e.g. iPhone without Core Haptics).
func _schedule_impacts(p: HapticPattern) -> bool:
	var gen := _generation
	var any := false
	for e in p.events:
		if e.intensity <= 0.0:
			continue
		var style := ImpactStyle.SOFT if e.sharpness < 0.3 else (ImpactStyle.MEDIUM if e.sharpness < 0.7 else ImpactStyle.RIGID)
		any = true
		if e.time <= 0.0:
			_backend.impact(style, e.intensity)
		elif is_inside_tree():
			get_tree().create_timer(e.time, true, false, true).timeout.connect(
				func() -> void:
					if gen == _generation and _enabled:
						_backend.impact(style, e.intensity))
	return any


func _finish_later(p: HapticPattern) -> void:
	if not is_inside_tree():
		return
	var gen := _generation
	var n := p.name
	get_tree().create_timer(maxf(p.get_duration(), 0.001), true, false, true).timeout.connect(
		func() -> void:
			if gen == _generation:
				pattern_finished.emit(n))


func _to_pattern(v: Variant) -> HapticPattern:
	if v is HapticPattern:
		return v
	if v is Dictionary:
		return HapticPattern.from_dict(v)
	if v is String:
		return HapticPattern.from_json(v)
	return null
