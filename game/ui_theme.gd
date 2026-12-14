extends RefCounted
## Huisstijl: donker, goud-accent. Gebruikt het standaardfont van Godot (zie work\notes\licenses.md).

const GOLD := Color(0.86, 0.68, 0.30)
const GOLD_DIM := Color(0.55, 0.43, 0.2)
const CREAM := Color(0.95, 0.91, 0.80)
const INK := Color(0.06, 0.045, 0.05)
const PANEL := Color(0.075, 0.055, 0.06, 0.9)
const WINE := Color(0.32, 0.06, 0.11)

static func box(bg: Color, border: Color, bw := 1, radius := 6, pad := 10) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad
	s.content_margin_right = pad
	s.content_margin_top = pad * 0.6
	s.content_margin_bottom = pad * 0.6
	return s

static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 20
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", Color(1, 0.95, 0.75))
	t.set_color("font_pressed_color", "Button", GOLD)
	t.set_color("font_disabled_color", "Button", Color(0.5, 0.46, 0.42))
	t.set_color("font_focus_color", "Button", CREAM)
	t.set_stylebox("normal", "Button", box(Color(0.12, 0.09, 0.09, 0.95), GOLD_DIM, 1, 6, 16))
	t.set_stylebox("hover", "Button", box(Color(0.20, 0.13, 0.12, 0.98), GOLD, 2, 6, 16))
	t.set_stylebox("pressed", "Button", box(Color(0.30, 0.08, 0.12, 1.0), GOLD, 2, 6, 16))
	t.set_stylebox("disabled", "Button", box(Color(0.08, 0.07, 0.07, 0.8), Color(0.25, 0.22, 0.2), 1, 6, 16))
	t.set_stylebox("focus", "Button", box(Color(0, 0, 0, 0), GOLD, 2, 6, 16))
	t.set_stylebox("panel", "PanelContainer", box(PANEL, GOLD_DIM, 1, 10, 14))
	t.set_stylebox("normal", "OptionButton", box(Color(0.12, 0.09, 0.09, 0.95), GOLD_DIM, 1, 6, 12))
	t.set_stylebox("hover", "OptionButton", box(Color(0.20, 0.13, 0.12, 0.98), GOLD, 1, 6, 12))
	t.set_stylebox("pressed", "OptionButton", box(Color(0.30, 0.08, 0.12, 1.0), GOLD, 1, 6, 12))
	t.set_stylebox("focus", "OptionButton", box(Color(0, 0, 0, 0), GOLD, 2, 6, 12))
	t.set_color("font_color", "OptionButton", CREAM)
	t.set_stylebox("panel", "PopupMenu", box(Color(0.08, 0.06, 0.07, 0.98), GOLD_DIM, 1, 4, 6))
	t.set_stylebox("hover", "PopupMenu", box(Color(0.3, 0.1, 0.14), GOLD_DIM, 0, 3, 6))
	t.set_color("font_color", "PopupMenu", CREAM)
	# schuifbalk
	t.set_stylebox("slider", "HSlider", _track(Color(0.16, 0.12, 0.12), GOLD_DIM))
	t.set_stylebox("grabber_area", "HSlider", _track(GOLD_DIM, GOLD_DIM))
	t.set_stylebox("grabber_area_highlight", "HSlider", _track(GOLD, GOLD))
	var grab := _dot(GOLD, 14)
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", _dot(Color(1, 0.9, 0.55), 15))
	t.set_icon("grabber_disabled", "HSlider", _dot(Color(0.4, 0.35, 0.3), 14))
	t.set_constant("center_grabber", "HSlider", 0)
	t.set_stylebox("background", "ProgressBar", box(Color(0.12, 0.09, 0.09), GOLD_DIM, 1, 4, 0))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, GOLD, 0, 4, 0))
	t.set_color("font_color", "ProgressBar", Color(0, 0, 0, 0))
	t.set_stylebox("normal", "LineEdit", box(Color(0.1, 0.08, 0.08), GOLD_DIM, 1, 4, 8))
	t.set_color("default_color", "RichTextLabel", CREAM)
	return t

static func _dot(col: Color, size: int) -> ImageTexture:
	var img := Image.create(size * 2, size * 2, false, Image.FORMAT_RGBA8)
	var c := Vector2(size - 0.5, size - 0.5)
	for y in size * 2:
		for x in size * 2:
			var d := Vector2(x, y).distance_to(c)
			if d <= size - 1.0:
				img.set_pixel(x, y, col)
			elif d <= size:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, size - d))
	return ImageTexture.create_from_image(img)

static func label(text: String, size := 20, col := CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

static func _track(bg: Color, border: Color) -> StyleBoxFlat:
	var s := box(bg, border, 1, 4, 0)
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s
