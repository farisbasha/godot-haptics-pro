extends Control
## Haptics Pro demo: every effect and preset, a pattern editor with preview, and a capability readout.
## Built in code so it stays readable in diffs. Layout: one scrolling column of cards, flow grids for buttons,
## safe-area margins, nothing with a fixed width, so it fits phones in portrait and landscape.

const C := preload("res://addons/haptics_pro/constants.gd")

var _scroll: ScrollContainer
var _margin: MarginContainer
var _status: Label
var _caps_label: Label
var _backend_chip: Label
var _impact_intensity: HSlider
var _tr_intensity: HSlider
var _tr_sharpness: HSlider
var _cont_duration: HSlider
var _timeline: PatternTimeline
var _ev_intensity: HSlider
var _ev_sharpness: HSlider
var _ev_duration: HSlider
var _json_box: TextEdit
var _syncing := false


func _ready() -> void:
	theme = DemoTheme.build()
	var bg := ColorRect.new()
	bg.color = DemoTheme.BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	_scroll = ScrollContainer.new()
	_scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_margin = MarginContainer.new()
	_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 18)
	_margin.add_child(col)

	_build_header(col)
	_build_settings(col)
	_build_effects(col)
	_build_presets(col)
	_build_editor(col)
	_build_caps(col)

	get_viewport().size_changed.connect(_apply_safe_area)
	_apply_safe_area()
	HapticsPro.played.connect(func(k: String, d: String) -> void: _set_status("played  %s %s" % [k, d], DemoTheme.GOOD))
	HapticsPro.dropped.connect(func(k: String, r: String) -> void: _set_status("dropped  %s (%s)" % [k, r], DemoTheme.WARN))
	HapticsPro.native_error.connect(func(m: String) -> void: _set_status("native error: " + m, DemoTheme.BAD))
	HapticsPro.backend_changed.connect(func(_n: String) -> void: _refresh_caps())
	HapticsPro.prepare()
	_refresh_caps()
	_load_preset_into_editor("heartbeat")


# ------------------------------------------------------------------ layout helpers

func _apply_safe_area() -> void:
	var vp := get_viewport_rect().size
	var safe := Rect2(Vector2.ZERO, vp)
	if OS.has_feature("mobile"):
		var win := DisplayServer.window_get_size()
		var s := DisplayServer.get_display_safe_area()
		if win.x > 0 and win.y > 0:
			var k := vp / Vector2(win)
			safe = Rect2(Vector2(s.position) * k, Vector2(s.size) * k)
	var side := clampf(vp.x * 0.04, 14.0, 48.0)
	_margin.add_theme_constant_override("margin_left", int(maxf(side, safe.position.x + 8)))
	_margin.add_theme_constant_override("margin_right", int(maxf(side, vp.x - safe.end.x + 8)))
	_margin.add_theme_constant_override("margin_top", int(maxf(20.0, safe.position.y + 8)))
	_margin.add_theme_constant_override("margin_bottom", int(maxf(28.0, vp.y - safe.end.y + 12)))


func _card(parent: Control, title: String, subtitle: String = "") -> VBoxContainer:
	var panel := PanelContainer.new()
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 26)
	v.add_child(t)
	if subtitle != "":
		var s := _muted(subtitle)
		v.add_child(s)
	return v


func _muted(text: String, size: int = 17) -> Label:
	var s := Label.new()
	s.text = text
	s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	s.add_theme_color_override("font_color", DemoTheme.MUTED)
	s.add_theme_font_size_override("font_size", size)
	return s


func _flow(parent: Control) -> HFlowContainer:
	var f := HFlowContainer.new()
	f.add_theme_constant_override("h_separation", 10)
	f.add_theme_constant_override("v_separation", 10)
	parent.add_child(f)
	return f


func _button(parent: Control, text: String, cb: Callable, accent: Color = Color.TRANSPARENT) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(112, 56)
	b.focus_mode = Control.FOCUS_NONE
	if accent.a > 0.0:
		b.add_theme_stylebox_override("normal", DemoTheme.box(Color(accent, 0.16), 12, Color(accent, 0.7), 12))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _slider(parent: Control, label: String, min_v: float, max_v: float, value: float, step: float = 0.01) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var l := Label.new()
	l.text = label
	l.custom_minimum_size = Vector2(118, 0)
	l.add_theme_color_override("font_color", DemoTheme.MUTED)
	l.add_theme_font_size_override("font_size", 18)
	row.add_child(l)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = value
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(80, 32)
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var v := Label.new()
	v.custom_minimum_size = Vector2(64, 0)
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_theme_font_size_override("font_size", 18)
	row.add_child(v)
	var upd := func(x: float) -> void: v.text = ("%.2f" % x)
	upd.call(value)
	s.value_changed.connect(upd)
	return s


func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


# ------------------------------------------------------------------ sections

func _build_header(col: VBoxContainer) -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	col.add_child(v)
	var mark := TextureRect.new()
	mark.texture = load("res://ui/mark.svg")
	mark.custom_minimum_size = Vector2(72, 72)
	mark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mark.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mark.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	v.add_child(mark)
	var kicker := Label.new()
	kicker.text = "GODOT 4  ·  iOS  ·  ANDROID  ·  WEB"
	kicker.add_theme_color_override("font_color", DemoTheme.ACCENT)
	kicker.add_theme_font_size_override("font_size", 15)
	v.add_child(kicker)
	var title := Label.new()
	title.text = C.DISPLAY_NAME
	title.add_theme_font_size_override("font_size", 40)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title)
	v.add_child(_muted("One API for taps, buzzes, patterns and AHAP files. Touch anything to feel it.", 18))
	var row := HFlowContainer.new()
	row.add_theme_constant_override("h_separation", 10)
	v.add_child(row)
	_backend_chip = Label.new()
	_backend_chip.add_theme_stylebox_override("normal", DemoTheme.box(Color(DemoTheme.ACCENT_2, 0.15), 18, Color(DemoTheme.ACCENT_2, 0.6), 8))
	_backend_chip.add_theme_font_size_override("font_size", 16)
	row.add_child(_backend_chip)
	_status = Label.new()
	_status.text = "ready"
	_status.add_theme_font_size_override("font_size", 16)
	_status.add_theme_color_override("font_color", DemoTheme.MUTED)
	_status.add_theme_stylebox_override("normal", DemoTheme.box(Color(1, 1, 1, 0.04), 18, DemoTheme.LINE, 8))
	row.add_child(_status)


func _build_settings(col: VBoxContainer) -> void:
	var v := _card(col, "Global", "Player settings live here: an on/off switch and a strength scale applied to every effect.")
	var en := CheckButton.new()
	en.text = "Haptics enabled"
	en.button_pressed = HapticsPro.is_enabled()
	en.focus_mode = Control.FOCUS_NONE
	en.toggled.connect(HapticsPro.set_enabled)
	v.add_child(en)
	var sc := _slider(v, "Strength", 0.0, 1.0, HapticsPro.get_intensity_scale())
	sc.value_changed.connect(HapticsPro.set_intensity_scale)
	if not OS.has_feature("mobile") and not OS.has_feature("web"):
		var pad := CheckButton.new()
		pad.text = "Gamepad rumble"
		pad.focus_mode = Control.FOCUS_NONE
		pad.toggled.connect(func(on: bool) -> void:
			HapticsPro.set_gamepad_rumble(on, 0)
			_refresh_caps())
		v.add_child(pad)


func _build_effects(col: VBoxContainer) -> void:
	var v := _card(col, "Effects", "Semantic calls map to the native feel on each platform.")
	v.add_child(_muted("Impact", 18))
	var f := _flow(v)
	for i in ["Light", "Medium", "Heavy", "Soft", "Rigid"].size():
		var style := i
		_button(f, ["Light", "Medium", "Heavy", "Soft", "Rigid"][i], func() -> void: HapticsPro.impact(style, _impact_intensity.value))
	_impact_intensity = _slider(v, "Intensity", 0.05, 1.0, 1.0)

	v.add_child(_muted("Selection and notifications", 18))
	var f2 := _flow(v)
	_button(f2, "Selection", func() -> void: HapticsPro.selection())
	_button(f2, "Success", func() -> void: HapticsPro.notify(HapticsPro.NotifyType.SUCCESS), DemoTheme.GOOD)
	_button(f2, "Warning", func() -> void: HapticsPro.notify(HapticsPro.NotifyType.WARNING), DemoTheme.WARN)
	_button(f2, "Error", func() -> void: HapticsPro.notify(HapticsPro.NotifyType.ERROR), DemoTheme.BAD)

	v.add_child(_muted("Transient and continuous", 18))
	_tr_intensity = _slider(v, "Intensity", 0.05, 1.0, 0.9)
	_tr_sharpness = _slider(v, "Sharpness", 0.0, 1.0, 0.5)
	_cont_duration = _slider(v, "Duration", 0.05, 1.5, 0.4)
	var f3 := _flow(v)
	_button(f3, "Transient", func() -> void: HapticsPro.transient(_tr_intensity.value, _tr_sharpness.value), DemoTheme.ACCENT)
	_button(f3, "Continuous", func() -> void: HapticsPro.continuous(_cont_duration.value, _tr_intensity.value, _tr_sharpness.value), DemoTheme.ACCENT)
	_button(f3, "Stop all", func() -> void: HapticsPro.stop_all())


func _build_presets(col: VBoxContainer) -> void:
	var v := _card(col, "Presets", "Tap to play. Long names are patterns, the rest use native semantics where the device has them.")
	var f := _flow(v)
	for n in HapticsPro.list_presets():
		var name: String = n
		_button(f, name, func() -> void:
			HapticsPro.play_preset(name)
			_load_preset_into_editor(name))


func _build_editor(col: VBoxContainer) -> void:
	var v := _card(col, "Pattern editor", "Tap the timeline to add an event, drag to move it. Height = intensity, colour = sharpness (orange crisp, blue round).")
	var mode := _flow(v)
	var group := ButtonGroup.new()
	for i in 2:
		var b := Button.new()
		b.text = ["Add transient", "Add continuous"][i]
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = i == 0
		b.custom_minimum_size = Vector2(150, 52)
		b.focus_mode = Control.FOCUS_NONE
		var m := i
		b.pressed.connect(func() -> void: _timeline.add_mode = m)
		mode.add_child(b)
	_timeline = PatternTimeline.new()
	v.add_child(_timeline)
	_ev_intensity = _slider(v, "Intensity", 0.0, 1.0, 1.0)
	_ev_sharpness = _slider(v, "Sharpness", 0.0, 1.0, 0.5)
	_ev_duration = _slider(v, "Duration", 0.01, 1.5, 0.25)
	for s in [_ev_intensity, _ev_sharpness, _ev_duration]:
		s.value_changed.connect(func(_x: float) -> void: _edit_selected())
	_timeline.selection_changed.connect(_on_select)
	_timeline.pattern_edited.connect(_update_json)
	_on_select(-1)
	var f := _flow(v)
	_button(f, "Play", _play_editor, DemoTheme.GOOD)
	_button(f, "Delete event", func() -> void: _timeline.delete_selected())
	_button(f, "Clear", func() -> void:
		_timeline.set_pattern(HapticPattern.new())
		_update_json())
	_button(f, "Export AHAP", func() -> void:
		_json_box.text = HapticAhap.to_ahap_json(_timeline.pattern)
		_set_status("AHAP shown below", DemoTheme.ACCENT_2))
	_json_box = TextEdit.new()
	_json_box.custom_minimum_size = Vector2(0, 150)
	_json_box.editable = false
	_json_box.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_json_box.add_theme_font_size_override("font_size", 14)
	v.add_child(_json_box)


func _build_caps(col: VBoxContainer) -> void:
	var v := _card(col, "Device capabilities", "What this device and backend can do (HapticsPro.capabilities()).")
	_caps_label = Label.new()
	_caps_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caps_label.add_theme_font_size_override("font_size", 17)
	v.add_child(_caps_label)
	var f := _flow(v)
	_button(f, "Refresh", _refresh_caps)
	_button(f, "Prepare", func() -> void: HapticsPro.prepare())
	var foot := _muted("%s %s · MIT" % [C.DISPLAY_NAME, C.VERSION], 15)
	foot.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(foot)


# ------------------------------------------------------------------ editor logic

func _load_preset_into_editor(name: String) -> void:
	var p := HapticsPro.get_preset(name)
	if p == null or _timeline == null:
		return
	_timeline.set_pattern(HapticPattern.from_dict(p.to_dict()))
	_update_json()


func _on_select(index: int) -> void:
	var e := _timeline.selected_event()
	_syncing = true
	for s in [_ev_intensity, _ev_sharpness, _ev_duration]:
		s.editable = e != null
		s.modulate.a = 1.0 if e != null else 0.45
	if e:
		_ev_intensity.value = e.intensity
		_ev_sharpness.value = e.sharpness
		_ev_duration.value = e.duration if not e.is_transient() else 0.01
		_ev_duration.editable = not e.is_transient()
	_syncing = false


func _edit_selected() -> void:
	var e := _timeline.selected_event()
	if _syncing or e == null:
		return
	e.intensity = _ev_intensity.value
	e.sharpness = _ev_sharpness.value
	if not e.is_transient():
		e.duration = _ev_duration.value
	_timeline.queue_redraw()
	_update_json()


func _update_json() -> void:
	if _json_box:
		_json_box.text = _timeline.pattern.to_json("  ")


func _play_editor() -> void:
	if HapticsPro.play_pattern(_timeline.pattern):
		_timeline.play_animation()


func _refresh_caps() -> void:
	if _caps_label == null:
		return
	var caps: Dictionary = HapticsPro.capabilities()
	_backend_chip.text = "%s  ·  %s" % [caps.platform, caps.backend]
	var lines := PackedStringArray()
	var keys := caps.keys()
	keys.sort()
	for k in keys:
		var val: Variant = caps[k]
		var shown := str(val)
		if val is bool:
			shown = "yes" if val else "no"
		elif val is PackedStringArray:
			shown = ", ".join(val) if not val.is_empty() else "—"
		elif shown == "":
			shown = "—"
		lines.append("%s:  %s" % [k, shown])
	_caps_label.text = "\n".join(lines)
