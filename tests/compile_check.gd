extends SceneTree
## Loads every script of the addon (and demo) and fails if any does not compile.

func _initialize() -> void:
	var failed := 0
	var files := _scan("res://addons/haptics_pro") + _scan("res://tests") + _scan_top("res://")
	for f in files:
		var s: Script = load(f)
		if s == null or not s.can_instantiate() and not f.ends_with("plugin.gd") and not f.ends_with("export_plugin.gd"):
			failed += 1
			printerr("COMPILE FAIL ", f)
	print("compile_check: %d scripts, %d failed" % [files.size(), failed])
	quit(1 if failed > 0 else 0)


func _scan_top(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + f)
	return out


func _scan(dir: String) -> PackedStringArray:
	var out := PackedStringArray()
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_scan(dir.path_join(d)))
	return out
