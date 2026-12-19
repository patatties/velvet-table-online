extends RefCounted
## PKR-stijl voor de tafel-HUD: zwarte glaspanelen, zilveren bevels/randen, witte kleine-caps labels en teal accenten.
## Eigen stijl en eigen tekeningen; geen externe assets of logo's. Alle maten zijn virtuele ontwerppixels (1080p-basis).

const Mats = preload("res://game/materials.gd")

const GLASS := Color(0.012, 0.014, 0.016, 0.84)
const GLASS_DEEP := Color(0.006, 0.007, 0.009, 0.94)
const GLASS_SOFT := Color(0.020, 0.024, 0.027, 0.72)
const SILVER := Color(0.78, 0.81, 0.84)
const SILVER_BRIGHT := Color(0.95, 0.97, 0.99)
const SILVER_DIM := Color(0.45, 0.49, 0.53)
const SILVER_EDGE := Color(0.62, 0.66, 0.70, 0.78)
const WHITE := Color(0.96, 0.97, 0.98)
const MUTED := Color(0.68, 0.72, 0.76)
const TEAL := Color(0.09, 0.52, 0.49)
const TEAL_DARK := Color(0.035, 0.20, 0.19)
const TEAL_FELT := Color(0.075, 0.36, 0.34)
const TEAL_FELT_DARK := Color(0.045, 0.25, 0.24)
const TEAL_BRIGHT := Color(0.28, 0.88, 0.82)
const GREEN := Color(0.36, 0.88, 0.42)
const GREEN_DARK := Color(0.09, 0.30, 0.14)
const RED := Color(0.86, 0.28, 0.26)
const GOLD_WIN := Color(1.0, 0.84, 0.42)

## Donker glaspaneel met dunne zilveren rand en zachte schaduw.
static func glass(alpha := 0.84, radius := 6, pad_x := 10, pad_y := 8, border := SILVER_EDGE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(GLASS.r, GLASS.g, GLASS.b, alpha)
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 8
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.anti_aliasing = true
	return s

## Zilveren bevel-rand voor een paneel dat nadruk krijgt (bv. actieve speler of actiebalk).
static func bevel(radius := 6, width := 1, col := SILVER_BRIGHT) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.draw_center = false
	s.border_color = col
	s.set_border_width_all(width)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s

## Teal vlak van het boardpaneel: zilveren rand, zachte binnenrand, donkere buitenrand.
static func board_box() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = TEAL_FELT
	s.border_color = SILVER_BRIGHT
	s.set_border_width_all(2)
	s.set_corner_radius_all(8)
	s.shadow_color = Color(0, 0, 0, 0.55)
	s.shadow_size = 10
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 6
	s.content_margin_bottom = 6
	s.anti_aliasing = true
	return s

## Knop: donker glas, zilveren rand; hover lichter, ingedrukt teal.
static func button_box(bg := GLASS, border := SILVER_EDGE, radius := 5, pad_x := 12, pad_y := 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	s.shadow_color = Color(0, 0, 0, 0.35)
	s.shadow_size = 4
	s.anti_aliasing = true
	return s

static func button_hover_box(radius := 5, pad_x := 12, pad_y := 6) -> StyleBoxFlat:
	return button_box(Color(0.06, 0.09, 0.10, 0.95), SILVER_BRIGHT, radius, pad_x, pad_y)

static func button_pressed_box(radius := 5, pad_x := 12, pad_y := 6) -> StyleBoxFlat:
	return button_box(Color(TEAL_DARK, 0.97), TEAL_BRIGHT, radius, pad_x, pad_y)

static func button_disabled_box(radius := 5, pad_x := 12, pad_y := 6) -> StyleBoxFlat:
	return button_box(Color(0.03, 0.035, 0.04, 0.55), Color(SILVER_DIM, 0.45), radius, pad_x, pad_y)

## Ronde knop (emotes, oog, camera, dood).

static func round_box(d := 40.0, bg := GLASS, border := SILVER_EDGE) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(int(d * 0.5))
	s.shadow_color = Color(0, 0, 0, 0.4)
	s.shadow_size = 5
	s.anti_aliasing = true
	return s

## Kleine-caps label: Jost met iets meer letterspatiëring.
static func caps_font(weight := 600, spacing := 1.0) -> Font:
	var fv := FontVariation.new()
	fv.base_font = Mats.ui(weight)
	fv.spacing_glyph = spacing
	return fv

static func label(text: String, size := 12, col := WHITE, weight := 500, upper := false, spacing := 0.6) -> Label:
	var l := Label.new()
	l.text = text.to_upper() if upper else text
	var fv := caps_font(weight, spacing)
	l.add_theme_font_override("font", fv)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Donkere pill (SHOW MENU, LEAVE TABLE, tab).
static func pill_box(bg := GLASS, border := SILVER_EDGE, radius := 13, pad_x := 14, pad_y := 5) -> StyleBoxFlat:
	var s := button_box(bg, border, radius, pad_x, pad_y)
	s.shadow_size = 5
	return s
