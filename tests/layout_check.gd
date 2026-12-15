extends SceneTree
## Headless clipping check for the demo: at several phone / tablet / desktop sizes, every visible Control
## must sit horizontally inside the viewport (the page scrolls vertically only), and text must not overflow
## its control. Exit 1 on any violation.

const SIZES := [Vector2i(720, 1280), Vector2i(1280, 720), Vector2i(1170, 2532), Vector2i(2532, 1170), Vector2i(1920, 1080)]

var failed := 0


func _initialize() -> void:
	await process_frame
	for sz in SIZES:
		root.size = sz
		var main: Control = load("res://main.tscn").instantiate()
		root.add_child(main)
		if OS.get_environment("HP_SELFTEST") == "1":
			var wide := Label.new()
			wide.text = "HP_SELFTEST deliberately wide label ".repeat(20)
			main.add_child(wide)
		for i in 4:
			await process_frame
		var vp := main.get_viewport_rect().size
		var count := _check(main, vp, "%dx%d" % [sz.x, sz.y])
		print("layout %dx%d (viewport %s): %d controls checked" % [sz.x, sz.y, vp, count])
		main.queue_free()
		await process_frame
	print("Layout results: %d problems" % failed)
	quit(1 if failed > 0 else 0)


func _check(node: Node, vp: Vector2, tag: String) -> int:
	var n := 0
	if node is Control and node.is_visible_in_tree():
		var c: Control = node
		var r := c.get_global_rect()
		n += 1
		if r.position.x < -0.5 or r.end.x > vp.x + 0.5:
			failed += 1
			printerr("CLIP %s: %s x %.0f..%.0f outside 0..%.0f" % [tag, c.get_path(), r.position.x, r.end.x, vp.x])
		if c.size.x + 0.5 < c.get_combined_minimum_size().x:
			failed += 1
			printerr("SQUEEZE %s: %s width %.0f < min %.0f" % [tag, c.get_path(), c.size.x, c.get_combined_minimum_size().x])
		if c is Label and c.autowrap_mode == TextServer.AUTOWRAP_OFF and c.clip_text == false:
			var w := c.get_theme_font("font").get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x
			for line in c.text.split("\n"):
				w = maxf(0.0, c.get_theme_font("font").get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, c.get_theme_font_size("font_size")).x)
				if w > c.size.x + 1.0:
					failed += 1
					printerr("TEXT %s: %s '%s' needs %.0f px, has %.0f" % [tag, c.get_path(), line, w, c.size.x])
	for ch in node.get_children():
		n += _check(ch, vp, tag)
	return n
