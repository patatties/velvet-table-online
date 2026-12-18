extends Button
## Schakelaar met zichtbare stand (On/Off) en een eigen vorm voor "tijdelijk niet beschikbaar" (review VT-107).
## Een gewone CheckButton toonde bij uit bijna alleen een grijs puntje, waardoor uit en ontoegankelijk op elkaar leken.
## Deze knop toont altijd een omtrek en de tekst On of Off, zodat de stand ook zonder kleur te lezen is.

const UiTheme = preload("res://game/ui_theme.gd")

var _on := false
var _unavailable := false
var _reason := ""

func _init() -> void:
	toggle_mode = true
	focus_mode = Control.FOCUS_ALL
	custom_minimum_size = Vector2(112, 34)
	add_theme_font_override("font", UiTheme.ui_font(600))
	add_theme_font_size_override("font_size", 16)
	toggled.connect(_on_toggled)

func _ready() -> void:
	_apply()

## Zet de beginstand en optioneel de callback bij wisselen.
func setup(value: bool, on_change := Callable()) -> void:
	_on = value
	set_pressed_no_signal(value)
	_apply()
	if on_change.is_valid():
		toggled.connect(on_change)

func value() -> bool:
	return _on

func set_value(v: bool) -> void:
	_on = v
	set_pressed_no_signal(v)
	_apply()

## Tijdelijk niet te bedienen: eigen grijze vorm met omtrek plus uitleg (tooltip en focus-toelichting).
func set_unavailable(reason := "") -> void:
	_unavailable = reason != ""
	_reason = reason
	disabled = _unavailable
	if _unavailable:
		tooltip_text = reason
	else:
		tooltip_text = ""
	_apply()

func _on_toggled(on: bool) -> void:
	_on = on
	_apply()

func _apply() -> void:
	if _unavailable:
		# ook zonder kleur te onderscheiden van gewoon uit: korte toevoeging plus grijze vorm en uitleg
		text = (tr("On") if _on else tr("Off")) + " · " + tr("n/a")
		add_theme_color_override("font_color", Color(0.72, 0.72, 0.68, 0.95))
		add_theme_color_override("font_disabled_color", Color(0.72, 0.72, 0.68, 0.95))
		add_theme_color_override("font_hover_color", Color(0.72, 0.72, 0.68, 0.95))
		add_theme_color_override("font_pressed_color", Color(0.72, 0.72, 0.68, 0.95))
		var off := UiTheme.box(Color(0.06, 0.065, 0.06, 0.78), Color(0.48, 0.48, 0.45, 0.75), 1, 8, 8)
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			add_theme_stylebox_override(st, off)
		return
	# altijd een zichtbare omlijning; aan is een gevulde smaragdgroene knop met gouden rand en de tekst "On"
	text = tr("On") if _on else tr("Off")
	if _on:
		add_theme_color_override("font_color", Color(1.0, 0.92, 0.70))
		add_theme_color_override("font_hover_color", Color(1.0, 0.96, 0.82))
		add_theme_color_override("font_pressed_color", Color(1.0, 0.92, 0.70))
		add_theme_stylebox_override("normal", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.95), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.22), 6, 2, 8, 8))
		add_theme_stylebox_override("hover", UiTheme.glow_box(UiTheme.EMERALD_HOVER, UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 8, 2, 8, 8))
		add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.EMERALD, UiTheme.GOLD_BRIGHT, 2, 8, 8))
		add_theme_stylebox_override("hover_pressed", UiTheme.box(UiTheme.EMERALD_HOVER, UiTheme.GOLD_BRIGHT, 2, 8, 8))
		add_theme_stylebox_override("focus", _focus_box())
	else:
		add_theme_color_override("font_color", Color(0.88, 0.86, 0.78))
		add_theme_color_override("font_hover_color", Color(1, 0.95, 0.78))
		add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
		var box := UiTheme.box(Color(0.020, 0.044, 0.036, 0.82), Color(UiTheme.GOLD_SOFT, 0.75), 1, 8, 8)
		add_theme_stylebox_override("normal", box)
		add_theme_stylebox_override("hover", UiTheme.glow_box(Color(0.045, 0.105, 0.082, 0.94), UiTheme.GOLD, Color(0.95, 0.72, 0.3, 0.14), 6, 1, 8, 8))
		add_theme_stylebox_override("pressed", UiTheme.box(Color(UiTheme.EMERALD, 0.95), UiTheme.GOLD_BRIGHT, 2, 8, 8))
		add_theme_stylebox_override("hover_pressed", UiTheme.box(UiTheme.EMERALD_HOVER, UiTheme.GOLD_BRIGHT, 2, 8, 8))
		add_theme_stylebox_override("focus", _focus_box())

func _focus_box() -> StyleBoxFlat:
	var f := StyleBoxFlat.new()
	f.bg_color = Color(0, 0, 0, 0)
	f.border_color = UiTheme.GOLD_BRIGHT
	f.set_border_width_all(2)
	f.set_corner_radius_all(10)
	f.set_expand_margin_all(3.0)
	f.anti_aliasing = true
	f.draw_center = false
	return f
