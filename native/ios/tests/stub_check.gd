extends SceneTree
## Haptics Pro for Godot: headless check of the HapticsProIOS macOS stub (run inside the demo project):
##   tools/godot.sh --script <repo>/native/ios/tests/stub_check.gd
## Expects: the extension loads, the class exists with bridge v1, every call is a safe no-op, and NO engine
## singleton is registered (so HapticsPro picks the desktop backend). Exit code = number of failures.

var failures := 0


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		failures += 1
		printerr("  FAIL ", what)


func _initialize() -> void:
	print("stub_check: Godot ", Engine.get_version_info().string, " on ", OS.get_name())
	check(ClassDB.class_exists("HapticsProIOS"), "class HapticsProIOS registered")
	check(not Engine.has_singleton("HapticsProIOS"), "no HapticsProIOS singleton off iOS")
	var n: Object = ClassDB.instantiate("HapticsProIOS") if ClassDB.class_exists("HapticsProIOS") else null
	check(n != null, "instantiate")
	if n != null:
		check(int(n.call("bridge_version")) == 1, "bridge_version() == 1")
		check(not bool(n.call("is_supported")), "is_supported() false")
		check(not bool(n.call("has_core_haptics")), "has_core_haptics() false")
		var caps: Dictionary = n.call("get_capabilities")
		for k in ["core_haptics", "has_vibrator", "amplitude_control", "sharpness", "ahap", "native_patterns", "os_version"]:
			check(caps.has(k), "capabilities has " + k)
		check(not bool(caps.get("core_haptics", true)), "capabilities core_haptics false")
		check(str(n.call("get_info")).begins_with("HapticsProIOS"), "get_info: " + str(n.call("get_info")))
		check(n.has_signal("haptics_error") and n.has_signal("engine_reset"), "signals declared")
		n.call("prepare")
		n.call("impact", 99, NAN)
		n.call("impact", -1, 2.0)
		n.call("selection")
		n.call("notify", 7)
		n.call("transient", INF, -INF)
		n.call("continuous", 1e9, 0.5, 0.5)
		n.call("play_pattern", PackedFloat32Array([0.0, 1.0, 0.5]))
		check(not bool(n.call("play_ahap", "{ not json")), "play_ahap false on stub")
		n.call("stop")
		check(true, "junk calls did not crash")
		n.free()
	var hp: Node = root.get_node_or_null("HapticsPro")
	if hp != null:
		check(hp.call("get_backend_name") != "ios_native", "HapticsPro backend = " + str(hp.call("get_backend_name")))
	else:
		print("  (HapticsPro autoload not present in --script mode; skipped backend check)")
	print("stub_check: ", failures, " failure(s)")
	quit(failures)
