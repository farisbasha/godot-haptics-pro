class_name DemoTheme
extends RefCounted
## Code-built theme for the demo: deep ink background, glass cards, warm accent.

const BG := Color("0b0d12")
const CARD := Color("151924")
const CARD_HI := Color("1c2130")
const LINE := Color("2a3142")
const TEXT := Color("e9ecf3")
const MUTED := Color("8a93a8")
const ACCENT := Color("ff7a45")
const ACCENT_2 := Color("6fb6ec")  # brand blue (logo "Transient")
const GOOD := Color("4fd1a5")
const WARN := Color("ffc857")
const BAD := Color("ff5d73")


static func box(color: Color, radius: int = 14, border: Color = Color.TRANSPARENT, pad: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	if border.a > 0.0:
		s.set_border_width_all(1)
		s.border_color = border
	s.anti_aliasing = true
	return s


static func build() -> Theme:
	var t := Theme.new()
	t.default_font_size = 22
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_color", "Button", TEXT)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_focus_color", "Button", Color.WHITE)
	t.set_stylebox("normal", "Button", box(CARD_HI, 12, LINE, 12))
	t.set_stylebox("hover", "Button", box(CARD_HI.lightened(0.08), 12, ACCENT.darkened(0.3), 12))
	t.set_stylebox("pressed", "Button", box(ACCENT.darkened(0.25), 12, ACCENT, 12))
	t.set_stylebox("focus", "Button", box(Color.TRANSPARENT, 12, ACCENT_2, 12))
	t.set_stylebox("disabled", "Button", box(CARD, 12, LINE, 12))
	t.set_stylebox("panel", "PanelContainer", box(CARD, 20, LINE, 18))
	t.set_stylebox("slider", "HSlider", box(LINE, 6, Color.TRANSPARENT, 3))
	t.set_stylebox("grabber_area", "HSlider", box(ACCENT, 6, Color.TRANSPARENT, 3))
	t.set_stylebox("grabber_area_highlight", "HSlider", box(ACCENT.lightened(0.15), 6, Color.TRANSPARENT, 3))
	t.set_icon("grabber", "HSlider", _dot(22, Color.WHITE))
	t.set_icon("grabber_highlight", "HSlider", _dot(24, Color.WHITE))
	t.set_stylebox("normal", "OptionButton", box(CARD_HI, 12, LINE, 12))
	t.set_stylebox("hover", "OptionButton", box(CARD_HI.lightened(0.08), 12, ACCENT.darkened(0.3), 12))
	t.set_stylebox("pressed", "OptionButton", box(CARD_HI, 12, ACCENT, 12))
	t.set_color("font_color", "CheckButton", TEXT)
	t.set_stylebox("normal", "TextEdit", box(Color("0f1219"), 10, LINE, 10))
	t.set_color("font_color", "TextEdit", MUTED)
	return t


static func _dot(size: int, color: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var r := size * 0.5
	for y in size:
		for x in size:
			var d := Vector2(x + 0.5 - r, y + 0.5 - r).length()
			img.set_pixel(x, y, Color(color, clampf(r - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)
