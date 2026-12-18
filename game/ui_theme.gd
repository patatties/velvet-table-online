extends RefCounted
## Huisstijl "Emerald Salon": groenzwarte vlakken, smaragd voor wat gekozen of actief is, goud voor randen en bedragen.
## Rood is alleen voor gevaar (all-in, tijd op). Koppen in Cormorant Garamond, interface in Jost (beide OFL, assets/fonts).
## Sinds ux-2027: rustiger glas-panelen, een duidelijke goudgerande focus-ring voor toetsenbordnavigatie en
## primaire/secondaire knopstijlen, zodat elk scherm dezelfde moderne hiërarchie heeft.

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
const GOLD_SOFT := Color(0.72, 0.60, 0.38)
const CREAM := Color(0.95, 0.91, 0.80)
const INK := Color(0.025, 0.055, 0.045)
const PANEL := Color(0.022, 0.050, 0.041, 0.88)       # paneel over het 3D-beeld
const PANEL_SOLID := Color(0.018, 0.042, 0.034, 0.97)
const BUTTON := Color(0.034, 0.082, 0.066, 0.94)
const BUTTON_HOVER := Color(0.060, 0.155, 0.120, 0.97)
const EMERALD := Color(0.050, 0.300, 0.210)            # gekozen, ingedrukt, hoofdactie
const EMERALD_HOVER := Color(0.070, 0.380, 0.270)
const DANGER := Color(0.470, 0.065, 0.075)             # all-in en tijd op
const DANGER_HOVER := Color(0.600, 0.095, 0.100)
const NEUTRAL := Color(0.105, 0.112, 0.110)            # fold: grijs, geen goud
const NEUTRAL_HOVER := Color(0.185, 0.195, 0.190)
const TEXT_DIM := Color(0.78, 0.76, 0.68)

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

## Rond pilletje (bedrag, status, teller): weinig hoogte, veel padding opzij.
static func pill(bg: Color, border: Color, radius := 14, pad_x := 16) -> StyleBoxFlat:
	var s := box(bg, border, 1, radius, pad_x)
	s.content_margin_top = 3
	s.content_margin_bottom = 4
	return s

## Doorzichtig glas-paneel voor menu's: weinig ruis, één gouden hairline, zachte schaduw.
static func glass_panel(alpha := 0.92, radius := 16) -> StyleBoxFlat:
	var s := glow_box(Color(PANEL, alpha), Color(GOLD_DIM, 0.55), Color(0, 0, 0, 0.5), 22, 1, radius, 26)
	s.border_width_top = 1
	s.border_color = Color(GOLD_DIM, 0.5)
	return s

static func heading_font(weight := 600) -> Font:
	return Mats.heading(weight)

static func ui_font(weight := 400) -> Font:
	return Mats.ui(weight)

static func make() -> Theme:
	var t := Theme.new()
	t.default_font = Mats.ui(400)
	t.default_font_size = 19
	t.set_font("font", "Button", Mats.ui(500))
	t.set_font("font", "OptionButton", Mats.ui(450))
	t.set_color("font_color", "Label", CREAM)
	t.set_color("font_color", "Button", CREAM)
	t.set_color("font_hover_color", "Button", Color(1, 0.95, 0.78))
	t.set_color("font_pressed_color", "Button", GOLD_BRIGHT)
	t.set_color("font_hover_pressed_color", "Button", GOLD_BRIGHT)
	t.set_color("font_disabled_color", "Button", Color(0.66, 0.62, 0.52, 0.92))
	t.set_color("font_focus_color", "Button", Color(1, 0.95, 0.78))
	t.set_stylebox("normal", "Button", glow_box(BUTTON, Color(GOLD_DIM, 0.7), Color(0, 0, 0, 0.35), 5, 1, 8, 18))
	t.set_stylebox("hover", "Button", glow_box(BUTTON_HOVER, GOLD, Color(0.95, 0.72, 0.3, 0.20), 10, 1, 8, 18))
	t.set_stylebox("pressed", "Button", glow_box(EMERALD, GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 6, 1, 8, 18))
	t.set_stylebox("hover_pressed", "Button", glow_box(EMERALD, GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 6, 1, 8, 18))
	t.set_stylebox("disabled", "Button", box(Color(0.045, 0.062, 0.056, 0.55), Color(0.22, 0.25, 0.22, 0.5), 1, 8, 18))
	var focus := StyleBoxFlat.new()
	focus.bg_color = Color(0, 0, 0, 0)
	focus.border_color = GOLD_BRIGHT
	focus.set_border_width_all(2)
	focus.set_corner_radius_all(10)
	focus.set_expand_margin_all(3.0)
	focus.anti_aliasing = true
	focus.draw_center = false
	t.set_stylebox("focus", "Button", focus)
	t.set_stylebox("panel", "PanelContainer", glass_panel(0.90, 16))
	t.set_stylebox("normal", "OptionButton", glow_box(BUTTON, Color(GOLD_DIM, 0.7), Color(0, 0, 0, 0.3), 4, 1, 8, 14))
	t.set_stylebox("hover", "OptionButton", glow_box(BUTTON_HOVER, GOLD, Color(0.95, 0.72, 0.3, 0.18), 8, 1, 8, 14))
	t.set_stylebox("pressed", "OptionButton", box(EMERALD, GOLD, 1, 8, 14))
	t.set_stylebox("disabled", "OptionButton", box(Color(0.045, 0.062, 0.056, 0.55), Color(0.22, 0.25, 0.22, 0.5), 1, 8, 14))
	t.set_stylebox("focus", "OptionButton", focus)
	t.set_color("font_color", "OptionButton", CREAM)
	t.set_color("font_hover_color", "OptionButton", Color(1, 0.95, 0.78))
	t.set_color("font_pressed_color", "OptionButton", GOLD_BRIGHT)
	t.set_stylebox("panel", "PopupMenu", glow_box(Color(0.022, 0.048, 0.040, 0.99), Color(GOLD_DIM, 0.85), Color(0, 0, 0, 0.5), 12, 1, 8, 10))
	t.set_stylebox("hover", "PopupMenu", box(EMERALD, Color(GOLD_DIM, 0.8), 1, 5, 8))
	t.set_stylebox("separator", "PopupMenu", box(Color(GOLD_DIM, 0.35), Color(GOLD_DIM, 0.35), 0, 0, 0))
	t.set_color("font_color", "PopupMenu", CREAM)
	t.set_color("font_hover_color", "PopupMenu", GOLD_BRIGHT)
	t.set_font("font", "PopupMenu", Mats.ui(400))
	t.set_font_size("font_size", "PopupMenu", 17)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_constant("item_start_padding", "PopupMenu", 10)
	t.set_constant("item_end_padding", "PopupMenu", 14)
	t.set_font("font", "TooltipLabel", Mats.ui(400))
	t.set_font_size("font_size", "TooltipLabel", 15)
	t.set_color("font_color", "TooltipLabel", CREAM)
	t.set_stylebox("panel", "TooltipPanel", glow_box(Color(PANEL, 0.97), GOLD_DIM, Color(0, 0, 0, 0.5), 8, 1, 6, 10))
	# schuifbalk: dunne baan, gouden vulling en een ronde knop
	t.set_stylebox("slider", "HSlider", _track(Color(0.045, 0.095, 0.076), Color(GOLD_DIM, 0.55)))
	t.set_stylebox("grabber_area", "HSlider", _track(GOLD_DIM, GOLD_DIM))
	t.set_stylebox("grabber_area_highlight", "HSlider", _track(GOLD, GOLD))
	var grab := _dot(GOLD, 9)
	t.set_icon("grabber", "HSlider", grab)
	t.set_icon("grabber_highlight", "HSlider", _dot(Color(1, 0.9, 0.55), 10))
	t.set_icon("grabber_disabled", "HSlider", _dot(Color(0.4, 0.35, 0.3), 9))
	t.set_constant("center_grabber", "HSlider", 0)
	t.set_stylebox("background", "ProgressBar", box(Color(0.045, 0.10, 0.08), Color(GOLD_DIM, 0.6), 1, 4, 0))
	t.set_stylebox("fill", "ProgressBar", box(GOLD, GOLD, 0, 4, 0))
	t.set_color("font_color", "ProgressBar", Color(0, 0, 0, 0))
	t.set_stylebox("normal", "LineEdit", box(Color(0.026, 0.060, 0.049, 0.96), Color(GOLD_DIM, 0.6), 1, 8, 12))
	t.set_stylebox("focus", "LineEdit", box(Color(0.026, 0.060, 0.049, 0.98), GOLD, 1, 8, 12))
	t.set_color("font_color", "LineEdit", CREAM)
	t.set_color("font_placeholder_color", "LineEdit", Color(0.62, 0.62, 0.55, 0.75))
	t.set_color("caret_color", "LineEdit", GOLD_BRIGHT)
	t.set_color("selection_color", "LineEdit", Color(EMERALD, 0.7))
	t.set_stylebox("separator", "HSeparator", _rule(Color(GOLD_DIM, 0.35)))
	t.set_constant("separation", "HSeparator", 10)
	t.set_color("font_color", "CheckButton", CREAM)
	t.set_color("font_hover_color", "CheckButton", Color(1, 0.95, 0.78))
	t.set_color("font_pressed_color", "CheckButton", CREAM)
	t.set_stylebox("focus", "CheckButton", focus)
	t.set_stylebox("normal", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("hover_pressed", "CheckButton", StyleBoxEmpty.new())
	t.set_stylebox("separator", "ItemList", StyleBoxEmpty.new())
	t.set_stylebox("panel", "ItemList", box(Color(0.016, 0.038, 0.031, 0.9), Color(GOLD_DIM, 0.45), 1, 8, 8))
	t.set_stylebox("selected", "ItemList", box(Color(EMERALD, 0.9), GOLD, 1, 5, 6))
	t.set_stylebox("selected_focus", "ItemList", box(Color(EMERALD, 0.95), GOLD_BRIGHT, 1, 5, 6))
	t.set_stylebox("hovered", "ItemList", box(Color(BUTTON_HOVER, 0.9), Color(GOLD_DIM, 0.6), 0, 5, 6))
	t.set_color("font_color", "ItemList", CREAM)
	t.set_color("font_selected_color", "ItemList", GOLD_BRIGHT)
	t.set_font("font", "ItemList", Mats.ui(400))
	t.set_font_size("font_size", "ItemList", 17)
	t.set_constant("v_separation", "ItemList", 10)
	t.set_color("default_color", "RichTextLabel", CREAM)
	t.set_font("normal_font", "RichTextLabel", Mats.ui(400))
	# scrollbalken (Store, Settings, creator): smalle donkere baan met een gouden greep, duidelijker zichtbaar dan de grijze standaard
	for bar in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", bar, box(Color(0.012, 0.030, 0.024, 0.9), Color(GOLD_DIM, 0.45), 1, 4, 3))
		t.set_stylebox("scroll_focus", bar, box(Color(0.012, 0.030, 0.024, 0.95), GOLD, 1, 4, 3))
		t.set_stylebox("grabber", bar, box(Color(0.55, 0.43, 0.2, 0.9), Color(GOLD_DIM, 0.6), 1, 4, 3))
		t.set_stylebox("grabber_highlight", bar, box(GOLD, GOLD_BRIGHT, 1, 4, 3))
		t.set_stylebox("grabber_pressed", bar, box(GOLD_BRIGHT, GOLD_BRIGHT, 1, 4, 3))
	return t

static func _rule(col: Color) -> StyleBoxLine:
	var s := StyleBoxLine.new()
	s.color = col
	s.thickness = 1
	return s

static func _dot(col: Color, radius: int) -> ImageTexture:
	var size := radius + 1
	var img := Image.create(size * 2, size * 2, false, Image.FORMAT_RGBA8)
	var c := Vector2(size - 0.5, size - 0.5)
	for y in size * 2:
		for x in size * 2:
			var d := Vector2(x, y).distance_to(c)
			if d <= size - 1.5:
				img.set_pixel(x, y, col)
			elif d <= size - 0.5:
				img.set_pixel(x, y, Color(col.r, col.g, col.b, size - 0.5 - d))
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

## Kleine kapitalen-regel: label in Jost 600 met iets meer letterspatiëring (sectiekoppen, tellers).
## Sinds rec-ui (B36): minimaal 15 px, anders zijn de sectiekoppen op 1080p/1440p niet leesbaar.
static func overline(text: String, size := 15, col := GOLD_SOFT) -> Label:
	var l := label(text.to_upper(), size, col)
	l.add_theme_font_override("font", Mats.ui(600))
	l.add_theme_constant_override("outline_size", 0)
	return l

## Eigen kleur voor een actieknop: normaal, hover en ingedrukt (uitgeschakeld blijft het thema).
static func tint_button(b: Button, bg: Color, hover: Color, border: Color) -> void:
	b.add_theme_stylebox_override("normal", glow_box(Color(bg, 0.96), border, Color(0, 0, 0, 0.35), 4, 1, 8, 14))
	b.add_theme_stylebox_override("hover", glow_box(Color(hover, 0.98), border.lightened(0.25), Color(border, 0.22), 8, 1, 8, 14))
	b.add_theme_stylebox_override("pressed", glow_box(hover.lightened(0.08), border.lightened(0.4), Color(border, 0.3), 6, 1, 8, 14))

## Primaire actie (Play, Start, Resume): smaragd met goud, groter lettertype en een warme gloed.
static func primary_button(b: Button) -> void:
	b.add_theme_font_override("font", Mats.ui(600))
	b.add_theme_color_override("font_color", Color(1.0, 0.96, 0.85))
	b.add_theme_color_override("font_hover_color", Color(1, 0.98, 0.9))
	b.add_theme_stylebox_override("normal", glow_box(Color(0.040, 0.255, 0.178, 0.98), GOLD, Color(0.95, 0.72, 0.3, 0.20), 10, 1, 10, 20))
	b.add_theme_stylebox_override("hover", glow_box(Color(0.062, 0.360, 0.252, 1.0), GOLD_BRIGHT, Color(0.95, 0.76, 0.34, 0.34), 16, 1, 10, 20))
	b.add_theme_stylebox_override("pressed", glow_box(Color(0.030, 0.210, 0.148, 1.0), GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 8, 1, 10, 20))

## Secundaire actie: rustig donker glas met een gouden hairline; hover licht op.
static func ghost_button(b: Button) -> void:
	b.add_theme_font_override("font", Mats.ui(500))
	b.add_theme_color_override("font_color", Color(0.88, 0.86, 0.78))
	b.add_theme_color_override("font_hover_color", Color(1, 0.95, 0.78))
	b.add_theme_stylebox_override("normal", box(Color(0.020, 0.044, 0.036, 0.72), Color(GOLD_DIM, 0.42), 1, 9, 16))
	b.add_theme_stylebox_override("hover", glow_box(Color(0.045, 0.105, 0.082, 0.92), Color(GOLD, 0.85), Color(0.95, 0.72, 0.3, 0.14), 7, 1, 9, 16))
	b.add_theme_stylebox_override("pressed", box(Color(EMERALD, 0.95), GOLD, 1, 9, 16))

## Kop in de serif van de huisstijl.
static func heading(text: String, size := 28, col := GOLD, weight := 600) -> Label:
	var l := label(text, size, col)
	l.add_theme_font_override("font", Mats.heading(weight))
	return l

static func _track(bg: Color, border: Color) -> StyleBoxFlat:
	var s := box(bg, border, 1, 3, 0)
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	return s
