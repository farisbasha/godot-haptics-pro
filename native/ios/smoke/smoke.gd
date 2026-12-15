extends Node
## Haptics Pro for Godot: exercises every HapticsProIOS call (directly and through HapticsPro), prints capabilities,
## then quits. Lines start with "HPSMOKE" so run_sim.sh can grep them. Exit code = number of failures.

var failures := 0
var errors: Array[String] = []


func check(cond: bool, what: String) -> void:
	if not cond:
		failures += 1
	print("HPSMOKE ", "ok   " if cond else "FAIL ", what)


func _ready() -> void:
	print("HPSMOKE start Godot ", Engine.get_version_info().string, " ", OS.get_name(), " ", OS.get_model_name())
	check(Engine.has_singleton("HapticsProIOS"), "singleton HapticsProIOS registered")
	if not Engine.has_singleton("HapticsProIOS"):
		_finish()
		return
	var n: Object = Engine.get_singleton("HapticsProIOS")
	n.connect("haptics_error", func(m: String) -> void: errors.append(m), CONNECT_DEFERRED)
	check(int(n.call("bridge_version")) == 1, "bridge_version 1")
	print("HPSMOKE info ", n.call("get_info"))
	print("HPSMOKE native caps ", n.call("get_capabilities"))
	print("HPSMOKE is_supported=", n.call("is_supported"), " has_core_haptics=", n.call("has_core_haptics"))
	var caps: Dictionary = n.call("get_capabilities")
	check(caps.get("core_haptics") == n.call("has_core_haptics"), "caps core_haptics matches has_core_haptics")
	check(caps.get("has_vibrator") == n.call("is_supported"), "caps has_vibrator matches is_supported")
	check(str(caps.get("os_version", "")) != "", "caps os_version set")

	# Normal + hostile values: none may crash.
	n.call("prepare")
	for s in range(-1, 6):
		n.call("impact", s, 0.7)
	n.call("impact", 1, NAN)
	n.call("selection")
	for t in range(-1, 4):
		n.call("notify", t)
	n.call("transient", 1.0, 0.5)
	n.call("transient", INF, NAN)
	n.call("continuous", 0.2, 0.8, 0.3)
	n.call("continuous", 1e9, -1.0, 2.0)
	n.call("play_pattern", PackedFloat32Array([0.0, 1.0, 0.5, 0.0, 0.1, 0.6, 0.2, 0.3]))
	n.call("play_pattern", PackedFloat32Array([NAN, 5.0, -3.0]))
	n.call("play_pattern", PackedFloat32Array())
	var core := bool(n.call("has_core_haptics"))
	var good := HapticAhap.to_ahap_json(HapticsPro.get_preset("heartbeat"))
	check(bool(n.call("play_ahap", good)) == core, "play_ahap(valid) == has_core_haptics")
	check(not bool(n.call("play_ahap", "{ not json")), "play_ahap(invalid) false")
	n.call("stop")

	# Through the GDScript singleton.
	print("HPSMOKE backend ", HapticsPro.get_backend_name())
	print("HPSMOKE capabilities ", HapticsPro.capabilities())
	check(HapticsPro.get_backend_name() == "ios_native", "HapticsPro backend ios_native")
	check(int(HapticsPro.capabilities().get("bridge_version", 0)) == 1, "capabilities bridge_version 1")
	HapticsPro.set_rate_limit(0, 0)
	HapticsPro.prepare()
	HapticsPro.impact(HapticsPro.ImpactStyle.HEAVY, 0.9)
	HapticsPro.selection()
	HapticsPro.notify(HapticsPro.NotifyType.SUCCESS)
	HapticsPro.transient(0.8, 0.9)
	HapticsPro.continuous(0.3, 0.5, 0.5)
	for p in HapticsPro.list_presets():
		HapticsPro.play_preset(p)
	HapticsPro.stop_all()
	await get_tree().create_timer(1.0).timeout
	_finish()


func _finish() -> void:
	print("HPSMOKE haptics_error count=", errors.size(), " ", errors)
	print("HPSMOKE done failures=", failures)
	get_tree().quit(failures)
