extends CanvasLayer
## Naam en bedrag in beeld tijdens het filmische all-in-shot ("Isa" / "All-in 920"), in de serif van de huisstijl op een
## zachte donkere gloed.

const UiTheme = preload("ui_theme.gd")
const ChipStack = preload("chip_stack.gd")

const GLOW := Vector2(620, 250)      # de gloed achter de tekst loopt naar alle kanten uit tot niets

var _box: VBoxContainer
var _all: Control
var _fade: Tween

## `shift`: waar hij in beeld staat (-1..1); de tekst hoort onder hem.
func show_text(who: String, amount: int, shift := 0.0) -> void:
	_all = Control.new()
	_all.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_all.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_all)
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.add_theme_constant_override("separation", -10)
	_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.anchor_left = 0.5 + shift * 0.5
	_box.anchor_right = _box.anchor_left
	_box.offset_top = -64
	_box.offset_bottom = -64
	_all.add_child(_box)
	for l: Label in [UiTheme.heading(who, 44, UiTheme.CREAM, 600), UiTheme.heading(tr("All-in %s") % ChipStack.format_amount(amount), 60, UiTheme.GOLD_BRIGHT, 700)]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.30))
		l.add_theme_constant_override("shadow_outline_size", 14)
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 2)
		_box.add_child(l)
	var glow := TextureRect.new()
	glow.texture = _glow()
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	glow.anchor_left = _box.anchor_left
	glow.anchor_right = _box.anchor_left
	var w := maxf(GLOW.x, _box.get_combined_minimum_size().x * 1.9)
	glow.offset_left = -w * 0.5
	glow.offset_right = w * 0.5
	glow.offset_top = -64 - _box.get_combined_minimum_size().y * 0.5 - GLOW.y * 0.5
	glow.offset_bottom = glow.offset_top + GLOW.y
	_all.add_child(glow)
	_all.move_child(glow, 0)
	_all.modulate.a = 0.0
	_fade = create_tween()
	_fade.tween_property(_all, "modulate:a", 1.0, 0.35).set_delay(0.45)

## Tekent de tekst onzichtbaar zwak, om letters en gloed klaar te hebben (Cinematic.warm_up). `names`: alle namen aan tafel.
func warm(names: String) -> void:
	show_text(names, 1234567890)
	_fade.kill()
	_all.modulate.a = 0.004

static var _glow_tex: GradientTexture2D      # een keer maken, dat kost een paar ms

static func _glow() -> GradientTexture2D:
	if _glow_tex != null:
		return _glow_tex
	var g := Gradient.new()
	g.interpolation_mode = Gradient.GRADIENT_INTERPOLATE_CUBIC
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	g.colors = PackedColorArray([Color(0.01, 0.02, 0.018, 0.62), Color(0.01, 0.02, 0.018, 0.40), Color(0.01, 0.02, 0.018, 0.0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	_glow_tex = t
	return t

func fade_out() -> void:
	var t := create_tween()
	t.tween_property(_all, "modulate:a", 0.0, 0.2)
	t.tween_callback(queue_free)
