class_name PatternTimeline
extends Control
## Visual pattern editor. Tap empty space to add an event (transient or continuous, by `add_mode`), tap an
## event to select it, drag it to move it. The playhead animates while the pattern plays.

signal selection_changed(index: int)
signal pattern_edited

const LENGTH := 2.0  # seconds shown
const PAD := 18.0

var pattern := HapticPattern.new()
var add_mode := HapticEvent.Type.TRANSIENT
var selected := -1
var playhead := -1.0
var _dragging := false


func _init() -> void:
	custom_minimum_size = Vector2(0, 220)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func selected_event() -> HapticEvent:
	return pattern.events[selected] if selected >= 0 and selected < pattern.events.size() else null


func delete_selected() -> void:
	if selected_event():
		pattern.events.remove_at(selected)
		selected = -1
		selection_changed.emit(-1)
		pattern_edited.emit()
		queue_redraw()


func set_pattern(p: HapticPattern) -> void:
	pattern = p
	selected = -1
	selection_changed.emit(-1)
	queue_redraw()


func play_animation() -> void:
	var tw := create_tween()
	playhead = 0.0
	tw.tween_property(self, "playhead", minf(pattern.get_duration(), LENGTH), maxf(pattern.get_duration(), 0.05))
	tw.tween_callback(func() -> void: playhead = -1.0; queue_redraw())


func _process(_delta: float) -> void:
	if playhead >= 0.0:
		queue_redraw()


func _x(t: float) -> float:
	return PAD + (size.x - PAD * 2.0) * clampf(t / LENGTH, 0.0, 1.0)


func _t(x: float) -> float:
	return clampf((x - PAD) / maxf(size.x - PAD * 2.0, 1.0) * LENGTH, 0.0, LENGTH)


func _y(intensity: float) -> float:
	return size.y - PAD - (size.y - PAD * 2.0 - 14.0) * intensity


func _draw() -> void:
	draw_style_box(DemoTheme.box(Color("0f1219"), 14, DemoTheme.LINE), Rect2(Vector2.ZERO, size))
	var font := get_theme_default_font()
	for i in 9:
		var t := LENGTH * i / 8.0
		var x := _x(t)
		draw_line(Vector2(x, PAD), Vector2(x, size.y - PAD), Color(DemoTheme.LINE, 0.6), 1.0)
		if i % 2 == 0:
			draw_string(font, Vector2(x + 4, size.y - 4), "%.1fs" % t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, DemoTheme.MUTED)
	# intensity curve preview (sampled envelope from the Android converter)
	var segs := HapticAndroidConverter.to_segments(pattern, {"step_ms": 20})
	var poly := PackedVector2Array([Vector2(_x(0), _y(0))])
	for s in segs:
		var a: float = s.amplitude / 255.0
		poly.append(Vector2(_x(s.start_ms / 1000.0), _y(a)))
		poly.append(Vector2(_x((s.start_ms + s.duration_ms) / 1000.0), _y(a)))
	poly.append(Vector2(_x(LENGTH), _y(0)))
	if poly.size() > 2:
		draw_polyline(poly, Color(DemoTheme.ACCENT_2, 0.55), 2.0, true)
	for i in pattern.events.size():
		var e: HapticEvent = pattern.events[i]
		var col := DemoTheme.ACCENT.lerp(DemoTheme.ACCENT_2, 1.0 - e.sharpness)
		var x := _x(e.time)
		var y := _y(e.intensity)
		if e.is_transient():
			draw_line(Vector2(x, _y(0)), Vector2(x, y), col, 4.0, true)
			draw_circle(Vector2(x, y), 9.0, col)
		else:
			var r := Rect2(Vector2(x, y), Vector2(maxf(_x(e.time + e.duration) - x, 6.0), _y(0) - y))
			draw_style_box(DemoTheme.box(Color(col, 0.35), 6, col, 0), r)
		if i == selected:
			draw_arc(Vector2(x, y), 15.0, 0, TAU, 32, Color.WHITE, 2.0, true)
	if playhead >= 0.0:
		var px := _x(playhead)
		draw_line(Vector2(px, PAD * 0.5), Vector2(px, size.y - PAD * 0.5), DemoTheme.GOOD, 2.0)


func _hit(pos: Vector2) -> int:
	var best := -1
	var best_d := 28.0
	for i in pattern.events.size():
		var e: HapticEvent = pattern.events[i]
		var d := pos.distance_to(Vector2(_x(e.time), _y(e.intensity)))
		if not e.is_transient() and pos.x >= _x(e.time) and pos.x <= _x(e.time + e.duration) and pos.y >= _y(e.intensity):
			d = 0.0
		if d < best_d:
			best_d = d
			best = i
	return best


func _gui_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed:
			var hit := _hit(ev.position)
			if hit < 0:
				var t := snappedf(_t(ev.position.x), 0.01)
				var inten := clampf(1.0 - (ev.position.y - PAD) / maxf(size.y - PAD * 2.0, 1.0), 0.1, 1.0)
				if add_mode == HapticEvent.Type.TRANSIENT:
					pattern.add_transient(t, inten, 0.6)
				else:
					pattern.add_continuous(t, 0.25, inten, 0.3)
				hit = pattern.events.size() - 1
				pattern_edited.emit()
			selected = hit
			_dragging = true
			selection_changed.emit(selected)
			queue_redraw()
		else:
			if _dragging and selected >= 0:
				var keep: HapticEvent = pattern.events[selected]
				pattern.sort_events()
				selected = pattern.events.find(keep)
				selection_changed.emit(selected)
				queue_redraw()
			_dragging = false
		accept_event()
	elif ev is InputEventMouseMotion and _dragging and selected >= 0:
		var e: HapticEvent = pattern.events[selected]
		e.time = snappedf(_t(ev.position.x), 0.01)
		e.intensity = clampf(1.0 - (ev.position.y - PAD) / maxf(size.y - PAD * 2.0, 1.0), 0.05, 1.0)
		pattern_edited.emit()
		queue_redraw()
		accept_event()
