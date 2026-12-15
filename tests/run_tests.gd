extends SceneTree
## Headless unit tests for Haptics Pro. No external framework.
##   tools/test.sh            (lock + import + compile check + this)
##   godot --headless --path demo --script res://tests/run_tests.gd
## Exit code 1 on any failure.

const HapticsProScript := preload("res://addons/haptics_pro/haptics_pro.gd")

var passed := 0
var failed := 0
var _current := ""


func _initialize() -> void:
	await process_frame
	var names: Array = []
	for m in get_method_list():
		if str(m.name).begins_with("test_"):
			names.append(str(m.name))
	names.sort()
	if OS.get_environment("HP_SELFTEST") == "1":
		eq(1, 2, "HP_SELFTEST deliberate failure (runner must exit 1)")
	for t in names:
		_current = t
		var before := failed
		var r: Variant = await call(t)
		if r != true:
			failed += 1
			printerr("FAIL %s: did not finish (runtime error?)" % t)
		elif failed == before:
			print("  ok  ", t)
	print("Results: %d passed, %d failed (%d tests)" % [passed, failed, names.size()])
	quit(1 if failed > 0 else 0)


# ------------------------------------------------------------------ helpers

func ok(cond: bool, label: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
		printerr("FAIL %s: %s" % [_current, label])


func eq(actual: Variant, expected: Variant, label: String) -> void:
	if actual == expected:
		passed += 1
	else:
		failed += 1
		printerr("FAIL %s: %s — expected %s, got %s" % [_current, label, expected, actual])


func near(actual: float, expected: float, label: String, eps: float = 0.0011) -> void:
	ok(absf(actual - expected) <= eps, "%s — expected %.4f, got %.4f" % [label, expected, actual])


func make_hp() -> Array:
	var hp: Node = HapticsProScript.new()
	root.add_child(hp)
	var rec := HapticRecordingBackend.new()
	hp.set_backend(rec)
	hp.set_rate_limit(0, 0)
	return [hp, rec]


func free_hp(hp: Node) -> void:
	hp.queue_free()


# ------------------------------------------------------------------ pattern format

func test_pattern_json_roundtrip() -> bool:
	var p := HapticPattern.new()
	p.name = "rt"
	p.add_continuous(0.1, 0.3, 0.8, 0.3, 0.05, 0.1).add_transient(0.0, 1.0, 0.5)
	p.add_curve(HapticCurve.Parameter.INTENSITY, 0.1, [Vector2(0, 1), Vector2(0.3, 0)])
	var text := p.to_json()
	var q := HapticPattern.from_json(text)
	ok(q != null, "parses")
	eq(q.name, "rt", "name")
	eq(q.events.size(), 2, "events")
	eq(q.events[0].type, HapticEvent.Type.TRANSIENT, "sorted by time")
	near(q.events[1].duration, 0.3, "duration")
	near(q.events[1].attack, 0.05, "attack")
	near(q.events[1].release, 0.1, "release")
	eq(q.curves.size(), 1, "curves")
	eq(q.curves[0].points.size(), 2, "curve points")
	eq(JSON.parse_string(q.to_json()), JSON.parse_string(text), "stable second roundtrip")
	var d: Dictionary = JSON.parse_string(text)
	eq(d.format, "haptics_pro.pattern", "format id")
	eq(int(d.version), 1, "version")
	return true


func test_pattern_clamps_and_defaults() -> bool:
	var q := HapticPattern.from_dict({"events": [
		{"time": -1, "type": "transient", "intensity": 3, "sharpness": -2},
		{"time": 0.5, "type": "continuous", "duration": 99},
		{"time": 0.2, "type": "laser"},
		{"type": "continuous", "duration": 0},
	], "extra": "ignored"})
	eq(q.events.size(), 3, "unknown type dropped")
	near(q.events[0].time, 0.0, "time clamped")
	near(q.events[0].intensity, 1.0, "intensity clamped")
	near(q.events[0].sharpness, 0.0, "sharpness clamped")
	near(q.events[1].duration, 0.01, "min duration")
	near(q.events[2].duration, 30.0, "max duration")
	near(q.events[2].intensity, 1.0, "default intensity")
	near(q.events[2].sharpness, 0.5, "default sharpness")
	ok(HapticPattern.from_json("{nope") == null, "bad json -> null")
	ok(HapticPattern.from_dict({"name": "x"}) == null, "no events -> null")
	return true


func test_pattern_duration_and_scale() -> bool:
	var p := HapticPattern.new().add_transient(0.5).add_continuous(0.1, 0.2)
	near(p.get_duration(), 0.52, "duration incl. transient length")
	var s := p.scaled(0.5)
	near(s.events[0].intensity, 0.5, "scaled copy")
	near(p.events[0].intensity, 1.0, "original untouched")
	var q := p.to_quadruples()
	eq(q.size(), 8, "quadruples")
	near(q[0], 0.1, "quad sorted time")
	near(q[3], 0.2, "continuous duration")
	near(q[7], 0.0, "transient duration 0")
	return true


func test_curve_sampling() -> bool:
	var c := HapticCurve.make(HapticCurve.Parameter.INTENSITY, 1.0, [Vector2(0.5, 0.0), Vector2(0, 1)])
	near(c.points[0].x, 0.0, "points sorted")
	near(c.sample(1.25), 0.5, "midpoint")
	ok(c.covers(1.0) and c.covers(1.5) and not c.covers(1.6) and not c.covers(0.9), "span")
	var p := HapticPattern.new().add_continuous(0.0, 2.0)
	p.curves.append(c)
	near(p.intensity_multiplier(0.5), 1.0, "outside span no effect")
	near(p.intensity_multiplier(1.5), 0.0, "end value")
	return true


func test_resource_save_load() -> bool:
	var p := HapticPresets.build("charge")
	var path := "user://hp_test_pattern.tres"
	eq(ResourceSaver.save(p, path), OK, "save tres")
	var q := HapticPattern.load_file(path)
	ok(q != null, "load tres")
	eq(q.events.size(), p.events.size(), "events survive")
	eq(q.curves.size(), 2, "curves survive")
	var jpath := "user://hp_test_pattern.haptic.json"
	eq(p.save_json(jpath), OK, "save json")
	eq(HapticPattern.load_file(jpath).curves.size(), 2, "load json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(jpath))
	return true


# ------------------------------------------------------------------ presets

func test_presets_all_build() -> bool:
	for n in HapticPresets.NAMES:
		var p := HapticPresets.build(n)
		ok(p != null and not p.is_empty(), "preset %s builds" % n)
		ok(p.get_duration() < 2.0, "preset %s short" % n)
		ok(not HapticAndroidConverter.to_waveform(p).timings.is_empty(), "preset %s has waveform" % n)
		var back := HapticPattern.from_json(p.to_json())
		eq(back.events.size(), p.events.size(), "preset %s json roundtrip" % n)
	for req in ["pop", "tap", "thud", "purr", "heartbeat", "success", "warning", "error", "double", "rumble"]:
		ok(HapticPresets.has(req), "required preset " + req)
	ok(HapticPresets.build("nope") == null, "unknown preset")
	return true


# ------------------------------------------------------------------ android conversion

func test_waveform_transients() -> bool:
	var p := HapticPattern.new().add_transient(0.0, 1.0, 1.0).add_transient(0.1, 0.5, 0.0)
	var wf := HapticAndroidConverter.to_waveform(p)
	# 10 ms @255, 90 ms off, 30 ms @128
	eq(wf.timings, PackedInt64Array([10, 90, 30]), "timings")
	eq(wf.amplitudes, PackedInt32Array([255, 0, 128]), "amplitudes")
	return true


func test_waveform_leading_gap_and_continuous() -> bool:
	var p := HapticPattern.new().add_continuous(0.05, 0.2, 0.4)
	var wf := HapticAndroidConverter.to_waveform(p)
	eq(wf.timings, PackedInt64Array([50, 200]), "leading off gap")
	eq(wf.amplitudes, PackedInt32Array([0, 102]), "amp")
	return true


func test_waveform_overlap_takes_max() -> bool:
	var p := HapticPattern.new().add_continuous(0.0, 0.1, 0.4).add_transient(0.02, 1.0, 1.0)
	var wf := HapticAndroidConverter.to_waveform(p)
	eq(wf.timings, PackedInt64Array([20, 10, 70]), "segments")
	eq(wf.amplitudes, PackedInt32Array([102, 255, 102]), "max")
	return true


func test_waveform_curve_ramp() -> bool:
	var p := HapticPresets.build("ramp_up")
	var wf := HapticAndroidConverter.to_waveform(p, {"step_ms": 100})
	eq(wf.timings.size(), 4, "4 steps of 100 ms")
	var total := 0
	for t in wf.timings:
		total += t
	eq(total, 400, "total length")
	ok(wf.amplitudes[0] < wf.amplitudes[1] and wf.amplitudes[1] < wf.amplitudes[2] and wf.amplitudes[2] < wf.amplitudes[3], "rising")
	eq(wf.amplitudes[0], 32, "first step = 255 * 0.125")
	return true


func test_waveform_attack_release() -> bool:
	var p := HapticPattern.new().add_continuous(0.0, 0.1, 1.0, 0.5, 0.04, 0.04)
	var wf := HapticAndroidConverter.to_waveform(p, {"step_ms": 20})
	eq(wf.timings, PackedInt64Array([20, 20, 20, 20, 20]), "steps")
	eq(wf.amplitudes, PackedInt32Array([64, 191, 255, 191, 64]), "envelope")
	return true


func test_waveform_no_amplitude_control() -> bool:
	var p := HapticPattern.new().add_transient(0.0, 0.1, 1.0).add_transient(0.05, 0.6, 1.0)
	var wf := HapticAndroidConverter.to_waveform(p, {"amplitude_control": false})
	eq(wf.timings, PackedInt64Array([50, 10]), "faint dropped, merged into gap")
	eq(wf.amplitudes, PackedInt32Array([0, 255]), "on/off")
	var onoff := HapticAndroidConverter.to_onoff(p)
	eq(onoff, PackedInt64Array([50, 10]), "legacy off,on")
	var p2 := HapticPattern.new().add_transient(0.0, 1.0, 1.0)
	eq(HapticAndroidConverter.to_onoff(p2), PackedInt64Array([0, 10]), "starts with zero off")
	eq(HapticWebBackend.vibrate_list(p2), PackedInt64Array([10]), "web list starts on")
	eq(HapticWebBackend.vibrate_list(p), PackedInt64Array([0, 50, 10]), "web leading pause")
	return true


func test_composition() -> bool:
	var p := HapticPresets.build("error")
	var comp := HapticAndroidConverter.to_composition(p)
	eq(comp.primitives, PackedInt32Array([2, 2, 2]), "thud x3")
	eq(comp.start_ms, PackedInt32Array([0, 80, 160]), "starts")
	eq(HapticAndroidConverter.composition_delays(comp), PackedInt32Array([0, 30, 30]), "delays minus thud length")
	var no_thud := HapticAndroidConverter.to_composition(p, [1, 7])
	eq(no_thud.primitives, PackedInt32Array([1, 1, 1]), "thud falls back to click")
	ok(HapticAndroidConverter.to_composition(p, [7]).is_empty(), "nothing usable -> empty")
	var rise := HapticAndroidConverter.to_composition(HapticPresets.build("ramp_up"))
	eq(rise.primitives, PackedInt32Array([5]), "0.4 s rise -> SLOW_RISE")
	ok(HapticAndroidConverter.to_composition(HapticPresets.build("buzz")).is_empty(), "flat buzz not composable")
	ok(HapticAndroidConverter.to_composition(HapticPresets.build("purr")).is_empty(), "long purr not composable")
	eq(HapticAndroidConverter.transient_primitive(0.3, 0.1), 8, "soft weak -> LOW_TICK")
	eq(HapticAndroidConverter.transient_primitive(0.3, 0.9), 7, "weak crisp -> TICK")
	return true


func test_strategy_choice() -> bool:
	var tap := HapticPresets.build("double")
	var buzz := HapticPresets.build("buzz")
	var full := {"has_vibrator": true, "composition": true, "primitive_ids": PackedInt32Array([1, 2, 7, 8])}
	eq(HapticAndroidConverter.choose_strategy(tap, full), "composition", "composable")
	eq(HapticAndroidConverter.choose_strategy(buzz, full), "waveform", "not composable")
	eq(HapticAndroidConverter.choose_strategy(tap, {"has_vibrator": true}), "waveform", "no composition")
	eq(HapticAndroidConverter.choose_strategy(tap, {"has_vibrator": true, "native_patterns": false}), "oneshot", "last resort")
	eq(HapticAndroidConverter.choose_strategy(tap, {"has_vibrator": false}), "none", "no vibrator")
	var one := HapticAndroidConverter.to_oneshot(tap)
	eq(one.duration_ms, 110, "oneshot length")
	eq(one.amplitude, 230, "oneshot peak")
	eq(HapticAndroidConverter.primitive_names(PackedInt32Array([1, 8])), PackedStringArray(["click", "low_tick"]), "names")
	return true


# ------------------------------------------------------------------ AHAP

const SAMPLE_AHAP := """{
 "Version": 1.0,
 "Metadata": {"Project": "x"},
 "Pattern": [
  {"Event": {"Time": 0.0, "EventType": "HapticTransient", "EventParameters": [
    {"ParameterID": "HapticIntensity", "ParameterValue": 0.8},
    {"ParameterID": "HapticSharpness", "ParameterValue": 0.4}]}},
  {"Event": {"Time": 0.1, "EventType": "HapticContinuous", "EventDuration": 0.5, "EventParameters": [
    {"ParameterID": "HapticSharpness", "ParameterValue": 0.2},
    {"ParameterID": "AttackTime", "ParameterValue": 0.1}]}},
  {"Event": {"Time": 0.0, "EventType": "AudioCustom", "EventWaveformPath": "boom.wav"}},
  {"ParameterCurve": {"ParameterID": "HapticIntensityControl", "Time": 0.1, "ParameterCurveControlPoints": [
    {"Time": 0.0, "ParameterValue": 1.0}, {"Time": 0.5, "ParameterValue": 0.2}]}},
  {"Parameter": {"ParameterID": "HapticSharpnessControl", "Time": 0.3, "ParameterValue": 0.3}}
 ]
}"""


func test_ahap_import() -> bool:
	var p := HapticAhap.from_ahap(SAMPLE_AHAP, "sample")
	ok(p != null, "parsed")
	eq(p.events.size(), 2, "audio ignored")
	near(p.events[0].intensity, 0.8, "transient intensity")
	near(p.events[0].sharpness, 0.4, "transient sharpness")
	eq(p.events[1].type, HapticEvent.Type.CONTINUOUS, "continuous")
	near(p.events[1].duration, 0.5, "duration")
	near(p.events[1].intensity, 1.0, "default intensity")
	near(p.events[1].attack, 0.1, "attack")
	eq(p.curves.size(), 2, "curve + held parameter")
	eq(p.curves[1].parameter, HapticCurve.Parameter.SHARPNESS, "held sharpness")
	near(p.curves[1].get_end(), 0.6, "held until pattern end")
	ok(HapticAhap.from_ahap("{\"x\":1}") == null, "not ahap -> null")
	return true


func test_ahap_export_roundtrip() -> bool:
	var p := HapticPresets.build("explosion")
	var data := HapticAhap.to_ahap(p)
	near(float(data.Version), 1.0, "version")
	var kinds := []
	for item in data.Pattern:
		kinds.append(item.keys()[0])
	eq(kinds, ["Event", "Event", "ParameterCurve"], "items")
	var cont: Dictionary = data.Pattern[1].Event
	eq(cont.EventType, "HapticContinuous", "continuous type")
	var ids := []
	for prm in cont.EventParameters:
		ids.append(prm.ParameterID)
	eq(ids, ["HapticIntensity", "HapticSharpness", "ReleaseTime"], "params (no zero attack)")
	var back := HapticAhap.from_ahap(HapticAhap.to_ahap_json(p))
	eq(back.events.size(), p.events.size(), "events back")
	near(back.events[1].release, p.events[1].release, "release back")
	eq(back.curves[0].points.size(), 3, "curve back")
	return true


func test_ahap_scale() -> bool:
	var data: Dictionary = JSON.parse_string(SAMPLE_AHAP)
	var s := HapticAhap.scale_ahap(data, 0.5)
	eq(s.Pattern.size(), 4, "audio stripped")
	near(s.Pattern[0].Event.EventParameters[0].ParameterValue, 0.4, "scaled intensity")
	var added: Array = s.Pattern[1].Event.EventParameters
	near(added[added.size() - 1].ParameterValue, 0.5, "missing intensity added at scale")
	near(data.Pattern[0].Event.EventParameters[0].ParameterValue, 0.8, "input untouched")
	return true


# ------------------------------------------------------------------ rate limiter

func test_rate_limiter() -> bool:
	var rl := HapticRateLimiter.new()
	rl.configure(16, 40)
	ok(rl.allow("a", 1000), "first")
	ok(not rl.allow("b", 1010), "global window")
	ok(rl.allow("b", 1020), "after global window")
	ok(not rl.allow("a", 1030), "same key window")
	ok(rl.allow("a", 1045), "after same window")
	rl.configure(0, 0)
	ok(rl.allow("a", 1045) and rl.allow("a", 1045), "disabled")
	return true


# ------------------------------------------------------------------ singleton

func test_singleton_scale_and_enable() -> bool:
	var pair := make_hp()
	var hp: Node = pair[0]
	var rec: HapticRecordingBackend = pair[1]
	ok(hp.impact(hp.ImpactStyle.HEAVY, 0.8), "impact plays")
	eq(rec.last()[0], "impact", "recorded")
	eq(rec.last()[1], 2, "style")
	near(rec.last()[2], 0.8, "intensity")
	hp.set_intensity_scale(0.5)
	hp.transient(1.0, 0.9)
	near(rec.last()[1], 0.5, "scaled")
	near(rec.last()[2], 0.9, "sharpness unscaled")
	hp.continuous(99.0, 2.0, 0.3)
	near(rec.last()[1], 30.0, "duration clamped")
	near(rec.last()[2], 0.5, "intensity clamped then scaled")
	eq(rec.intensity_scale, 0.5, "backend sees scale")
	hp.set_intensity_scale(5.0)
	near(hp.get_intensity_scale(), 1.0, "scale clamp")
	var drops := []
	hp.dropped.connect(func(k: String, r: String) -> void: drops.append([k, r]))
	rec.clear()
	hp.set_enabled(false)
	ok(not hp.selection(), "disabled drops")
	eq(drops[-1], ["selection", "disabled"], "drop reason")
	eq(rec.calls, [["stop"]], "disable stops, nothing played")
	hp.set_enabled(true)
	hp.set_intensity_scale(0.0)
	ok(not hp.impact(), "zero scale drops")
	hp.set_intensity_scale(1.0)
	rec.supported = false
	ok(not hp.impact(), "unsupported drops")
	eq(drops[-1][1], "unsupported", "unsupported reason")
	free_hp(hp)
	return true


func test_singleton_rate_limit() -> bool:
	var pair := make_hp()
	var hp: Node = pair[0]
	var rec: HapticRecordingBackend = pair[1]
	hp.set_rate_limit(16, 40)
	hp.now_ms_override = 5000
	ok(hp.impact(), "first")
	hp.now_ms_override = 5005
	ok(not hp.selection(), "global window")
	hp.now_ms_override = 5020
	ok(hp.selection(), "other effect ok")
	ok(not hp.selection(), "same instant")
	hp.now_ms_override = 5030
	ok(not hp.impact(), "same effect within 40 ms")
	hp.now_ms_override = 5041
	ok(hp.impact(), "after 40 ms")
	eq(rec.calls.size(), 3, "three played")
	free_hp(hp)
	return true


func test_singleton_presets_and_hints() -> bool:
	var pair := make_hp()
	var hp: Node = pair[0]
	var rec: HapticRecordingBackend = pair[1]
	hp.play_preset("success")
	eq(rec.last(), ["notify", 0], "success hint -> notify")
	hp.play_preset("tick")
	eq(rec.last(), ["selection"], "tick hint -> selection")
	hp.play_preset("thud")
	eq(rec.last()[0], "impact", "thud hint -> impact")
	eq(rec.last()[1], 2, "heavy")
	hp.play_preset("heartbeat")
	eq(rec.last()[0], "pattern", "no hint -> pattern")
	eq(rec.last()[1].events.size(), 4, "heartbeat events")
	hp.use_native_hints = false
	hp.play_preset("success")
	eq(rec.last()[0], "pattern", "hints off -> pattern")
	rec.semantics = PackedStringArray()
	hp.use_native_hints = true
	hp.play_preset("pop")
	eq(rec.last()[0], "pattern", "backend without semantics -> pattern")
	ok(not hp.play_preset("nope"), "unknown preset")
	var custom := HapticPattern.new().add_transient(0.0, 0.3)
	hp.register_preset("mine", custom)
	ok(hp.list_presets().has("mine"), "listed")
	hp.set_intensity_scale(0.5)
	hp.play_preset("mine")
	near(rec.last()[1].events[0].intensity, 0.15, "custom preset scaled")
	near(custom.events[0].intensity, 0.3, "registered pattern untouched")
	free_hp(hp)
	return true


func test_singleton_pattern_inputs() -> bool:
	var pair := make_hp()
	var hp: Node = pair[0]
	var rec: HapticRecordingBackend = pair[1]
	ok(hp.play_pattern({"events": [{"time": 0, "type": "transient"}]}), "dictionary")
	ok(hp.play_pattern(HapticPresets.build("buzz").to_json()), "json string")
	ok(not hp.play_pattern("garbage"), "bad string")
	ok(not hp.play_pattern({"events": []}), "empty")
	ok(not hp.play_pattern(42), "wrong type")
	eq(rec.calls.size(), 2, "two played")
	free_hp(hp)
	return true


func test_singleton_ahap() -> bool:
	var pair := make_hp()
	var hp: Node = pair[0]
	var rec: HapticRecordingBackend = pair[1]
	var path := "user://hp_test.ahap"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(SAMPLE_AHAP)
	f.close()
	hp.set_intensity_scale(0.5)
	ok(hp.play_ahap(path), "plays")
	var call: Array = rec.last()
	eq(call[0], "ahap", "ahap path")
	near(call[1].Pattern[0].Event.EventParameters[0].ParameterValue, 0.4, "ahap scaled")
	near(call[2].events[0].intensity, 0.4, "pattern scaled")
	ok(not hp.play_ahap("user://missing.ahap"), "missing file")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	free_hp(hp)
	return true


func test_singleton_signals_and_finish() -> bool:
	var pair := make_hp()
	var hp: Node = pair[0]
	var got := []
	hp.played.connect(func(k: String, d: String) -> void: got.append(k + ":" + d))
	var finished := []
	hp.pattern_finished.connect(func(n: String) -> void: finished.append(n))
	hp.play_preset("double")
	hp.notify(hp.NotifyType.WARNING)
	eq(got, ["preset:double", "notify:1"], "played signals")
	await create_timer(0.3).timeout
	eq(finished, ["double"], "pattern_finished")
	hp.play_preset("rumble")
	hp.stop_all()
	await create_timer(0.6).timeout
	eq(finished, ["double"], "stop_all cancels finish")
	free_hp(hp)
	return true


func test_singleton_capabilities_and_detect() -> bool:
	var pair := make_hp()
	var hp: Node = pair[0]
	var caps: Dictionary = hp.capabilities()
	for k in ["platform", "backend", "bridge_version", "has_vibrator", "amplitude_control", "sharpness", "transients",
			"continuous", "patterns", "native_patterns", "ahap", "core_haptics", "composition", "primitives",
			"predefined", "gamepad", "native_info"]:
		ok(caps.has(k), "caps key " + k)
	eq(caps.backend, "recording", "backend name")
	eq(caps.platform, "desktop", "headless desktop")
	hp.detect_backend()
	eq(hp.get_backend_name(), "gamepad", "desktop -> gamepad backend")
	ok(not hp.is_supported(), "no pad -> unsupported")
	ok(not hp.impact(), "plays nothing")
	free_hp(hp)
	return true


func test_fallback_scheduled_impacts() -> bool:
	# A backend with impacts but no pattern engine (iPhone without Core Haptics).
	var pair := make_hp()
	var hp: Node = pair[0]
	var rec := NoPatternBackend.new()
	hp.set_backend(rec)
	ok(hp.play_preset("triple"), "falls back")
	eq(rec.calls.size(), 1, "first impact immediate")
	await create_timer(0.3).timeout
	eq(rec.calls.size(), 3, "rest scheduled")
	eq(rec.calls[0][1], hp.ImpactStyle.RIGID, "sharpness 0.7 -> rigid")
	free_hp(hp)
	return true


func test_segment_backend_scale() -> bool:
	var b := ProbeSegmentBackend.new()
	b.intensity_scale = 0.5
	b.selection()
	near(b.pulses[0][1], 0.225, "selection scaled")
	b.notify(0)
	ok(b.pulses.size() >= 2, "notify first pulse immediate")
	near(b.pulses[1][1], 0.3, "notify scaled (0.6 * 0.5)", 0.005)
	eq(HapticGamepadBackend.motor_mix(1.0, 1.0), Vector2(1.0, 0.25), "crisp -> weak motor")
	eq(HapticGamepadBackend.motor_mix(1.0, 0.0), Vector2(0.25, 1.0), "dull -> strong motor")
	return true


class NoPatternBackend:
	extends HapticRecordingBackend

	func play_pattern(pattern: HapticPattern) -> bool:
		return false


class ProbeSegmentBackend:
	extends HapticSegmentBackend
	var pulses := []

	func _pulse(duration_ms: int, amplitude: float, sharpness: float) -> bool:
		pulses.append([duration_ms, amplitude, sharpness])
		return true
