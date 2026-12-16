extends RefCounted
## Huisstijl "Emerald Salon": groenzwarte vlakken, smaragd voor wat gekozen of actief is, goud voor randen en bedragen.
## Rood is alleen voor gevaar (all-in, tijd op). Koppen in Cormorant Garamond, interface in Jost (beide OFL, assets/fonts).

const Mats = preload("materials.gd")
const Settings = preload("settings.gd")

const HUD_RATIOS := [16.0 / 9.0, 21.0 / 9.0, 100.0]

## Veilig vlak voor de HUD: gecentreerd, op ultrawide niet breder dan 16:9 (of 21:9 / alles, instelling hud_width).
static func safe_rect(vp: Vector2) -> Rect2:
	var ratio: float = HUD_RATIOS[clampi(Settings.hud_width, 0, HUD_RATIOS.size() - 1)]
	var w := minf(vp.x, vp.y * ratio)
	return Rect2(Vector2((vp.x - w) * 0.5, 0.0), Vector2(w, vp.y))

const GOLD := Color(0.86, 0.68, 0.30)
const GOLD_DIM := Color(0.55, 0.43, 0.2)
const GOLD_BRIGHT := Color(1.0, 0.86, 0.5)
const CREAM := Color(0.95, 0.91, 0.80)
const INK := Color(0.025, 0.055, 0.045)
const PANEL := Color(0.022, 0.050, 0.041, 0.88)       # paneel over het 3D-beeld
const BUTTON := Color(0.034, 0.082, 0.066, 0.94)
const BUTTON_HOVER := Color(0.060, 0.155, 0.120, 0.97)
const EMERALD := Color(0.050, 0.300, 0.210)            # gekozen, ingedrukt, hoofdactie
const EMERALD_HOVER := Color(0.070, 0.380, 0.270)
const DANGER := Color(0.470, 0.065, 0.075)             # all-in en tijd op
const DANGER_HOVER := Color(0.600, 0.095, 0.100)
const NEUTRAL := Color(0.105, 0.112, 0.110)            # fold: grijs, geen goud
const NEUTRAL_HOVER := Color(0.185, 0.195, 0.190)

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
	s.anti_aliasing = true
	return s

## Paneel/knop met zachte schaduw of gloed eromheen.
static func glow_box(bg: Color, border: Color, glow: Color, glow_size: int, bw := 1, radius := 6, pad := 10) -> StyleBoxFlat:
	var s := box(bg, border, bw, radius, pad)
	s.shadow_color = glow
	s.shadow_size = glow_size
	return s

static func heading_font(weight := 600) -> Font:
	return Mats.heading(weight)

static func ui_font(weight := 400) -> Font:
	return Mats.ui(weight)

static func make() -> Theme:
	var t := Theme.new()
	t.default_font = Mats.ui(400)
	t.default_font_size = 20
	t.set_font("font", "Button", Mats.ui(500))
	t.set_font("font", "OptionButton", Mats.ui(450))
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", Color(1, 0.95, 0.78))
	t.set_color("font_pressed_color", "Button", GOLD_BRIGHT)
	t.set_color("font_hover_pressed_color", "Button", GOLD_BRIGHT)
	t.set_color("font_disabled_color", "Button", Color(0.55, 0.5, 0.45, 0.7))
	t.set_color("font_focus_color", "Button", CREAM)
	t.set_stylebox("normal", "Button", glow_box(BUTTON, GOLD_DIM, Color(0, 0, 0, 0.35), 4, 1, 7, 16))
	t.set_stylebox("hover", "Button", glow_box(BUTTON_HOVER, GOLD, Color(0.95, 0.72, 0.3, 0.22), 9, 1, 7, 16))
	t.set_stylebox("pressed", "Button", glow_box(EMERALD, GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 6, 1, 7, 16))
	t.set_stylebox("hover_pressed", "Button", glow_box(EMERALD, GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 6, 1, 7, 16))
	t.set_stylebox("disabled", "Button", box(Color(0.045, 0.062, 0.056, 0.7), Color(0.22, 0.25, 0.22, 0.7), 1, 7, 16))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_stylebox("panel", "PanelContainer", glow_box(PANEL, Color(GOLD_DIM, 0.85), Color(0, 0, 0, 0.4), 10, 1, 10, 14))
	t.set_stylebox("normal", "OptionButton", glow_box(BUTTON, GOLD_DIM, Color(0, 0, 0, 0.3), 3, 1, 6, 12))
	t.set_stylebox("hover", "OptionButton", glow_box(BUTTON_HOVER, GOLD, Color(0.95, 0.72, 0.3, 0.18), 7, 1, 6, 12))
	t.set_stylebox("pressed", "OptionButton", box(EMERALD, GOLD, 1, 6, 12))
	t.set_stylebox("focus", "OptionButton", StyleBoxEmpty.new())
	t.set_color("font_color", "OptionButton", CREAM)
	t.set_stylebox("panel", "PopupMenu", box(Color(0.026, 0.060, 0.049, 0.98), GOLD_DIM, 1, 4, 6))
	t.set_stylebox("hover", "PopupMenu", box(EMERALD, GOLD_DIM, 0, 3, 6))
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_font("font", "PopupMenu", Mats.ui(400))
	t.set_font("font", "TooltipLabel", Mats.ui(400))
	t.set_font_size("font_size", "TooltipLabel", 15)
	t.set_color("font_color", "TooltipLabel", CREAM)
	t.set_stylebox("panel", "TooltipPanel", glow_box(Color(PANEL, 0.96), GOLD_DIM, Color(0, 0, 0, 0.5), 6, 1, 5, 9))
	# schuifbalk
	t.set_stylebox("slider", "HSlider", _track(Color(0.06, 0.13, 0.105), GOLD_DIM))
	t.set_stylebox("grabber_area", "HSlider", _track(GOLD_DIM, GOLD_DIM))
	t.set_stylebox("grabber_area_highlight", "HSlider", _track(GOLD, GOLD))
	var grab := _dot(GOLD, 14)
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", _dot(Color(1, 0.9, 0.55), 15))
	t.set_icon("grabber_disabled", "HSlider", _dot(Color(0.4, 0.35, 0.3), 14))
	t.set_constant("center_grabber", "HSlider", 0)
	t.set_stylebox("background", "ProgressBar", box(Color(0.045, 0.10, 0.08), GOLD_DIM, 1, 4, 0))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, GOLD, 0, 4, 0))
	t.set_color("font_color", "ProgressBar", Color(0, 0, 0, 0))
	t.set_stylebox("normal", "LineEdit", box(Color(0.034, 0.078, 0.063), GOLD_DIM, 1, 4, 8))
	t.set_color("default_color", "RichTextLabel", CREAM)
	t.set_font("normal_font", "RichTextLabel", Mats.ui(400))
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

## Gewone tekst in Jost. Het lettertype staat er zelf op: wat buiten een boom met dit thema hangt (ondertitels in een eigen
## CanvasLayer, de overslaan-hint) viel anders terug op het standaardlettertype van Godot.
static func label(text: String, size := 20, col := CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Mats.ui(400))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	return l

## Eigen kleur voor een actieknop: normaal, hover en ingedrukt (uitgeschakeld blijft het thema).
static func tint_button(b: Button, bg: Color, hover: Color, border: Color) -> void:
	b.add_theme_stylebox_override("normal", glow_box(Color(bg, 0.96), border, Color(0, 0, 0, 0.35), 4, 1, 7, 12))
	b.add_theme_stylebox_override("hover", glow_box(Color(hover, 0.98), border.lightened(0.25), Color(border, 0.22), 8, 1, 7, 12))
	b.add_theme_stylebox_override("pressed", glow_box(hover.lightened(0.08), border.lightened(0.4), Color(border, 0.3), 6, 1, 7, 12))

## Kop in de serif van de huisstijl.
static func heading(text: String, size := 28, col := GOLD, weight := 600) -> Label:
	var l := label(text, size, col)
	l.add_theme_font_override("font", Mats.heading(weight))
	return l

static func _track(bg: Color, border: Color) -> StyleBoxFlat:
	var s := box(bg, border, 1, 4, 0)
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s
