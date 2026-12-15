extends CanvasLayer
## Naam en bedrag in beeld tijdens het filmische all-in-shot ("Isa" / "ALL-IN 920").

const UiTheme = preload("ui_theme.gd")
const ChipStack = preload("chip_stack.gd")

var _box: VBoxContainer

func show_text(who: String, amount: int) -> void:
	_box = VBoxContainer.new()
	_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_box.alignment = BoxContainer.ALIGNMENT_END
	_box.add_theme_constant_override("separation", -6)
	_box.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_box.offset_top = -92
	_box.offset_bottom = -92
	add_child(_box)
	for l: Label in [UiTheme.label(who, 46, UiTheme.GOLD_BRIGHT), UiTheme.label(tr("All-in %s") % ChipStack.format_amount(amount), 34, Color(1, 1, 1, 0.96))]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.85))
		l.add_theme_constant_override("shadow_outline_size", 8)
		l.add_theme_constant_override("shadow_offset_y", 2)
		_box.add_child(l)
	_box.modulate.a = 0.0
	create_tween().tween_property(_box, "modulate:a", 1.0, 0.35).set_delay(0.45)

func fade_out() -> void:
	var t := create_tween()
	t.tween_property(_box, "modulate:a", 0.0, 0.2)
	t.tween_callback(queue_free)
