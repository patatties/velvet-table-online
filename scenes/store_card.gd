extends Button
## Een item in het schap: icoon, naam, klasse, prijs en status. Puur weergave; het scherm bepaalt wat een klik doet.

const UiTheme = preload("res://game/ui_theme.gd")
const L = preload("store_logic.gd")
const Icons = preload("store_icons.gd")

const H := 112.0
const TIER_COLORS := {"house": Color(0.62, 0.66, 0.60), "classic": Color(0.80, 0.60, 0.42), "fine": Color(0.80, 0.84, 0.86),
	"luxury": UiTheme.GOLD, "signature": Color(0.55, 0.88, 0.70)}

var item := {}
var status := ""                # tekst rechtsonder ("" = nog te koop)
var _status: Label
var _price: HBoxContainer

static func tier_color(it: Dictionary) -> Color:
	return TIER_COLORS.get(it.get("tier", ""), UiTheme.CREAM)

func setup(it: Dictionary) -> void:
	item = it
	toggle_mode = true
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(0, H)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	clip_contents = true
	var tc := tier_color(it)
	for st in [["normal", Color(UiTheme.INK, 0.94), Color(UiTheme.GOLD_DIM, 0.7), 1], ["hover", UiTheme.BUTTON_HOVER, UiTheme.GOLD, 1],
			["pressed", UiTheme.EMERALD, UiTheme.GOLD_BRIGHT, 2], ["hover_pressed", UiTheme.EMERALD, UiTheme.GOLD_BRIGHT, 2]]:
		add_theme_stylebox_override(st[0], UiTheme.box(st[1], st[2], st[3], 8, 0))
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for s in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, 10)
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 7)
	add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	top.add_child(Icons.new(it.get("kind", ""), 32, tc))
	var tier := UiTheme.label(L.tier_name(it), 14, tc)
	tier.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tier.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	top.add_child(tier)
	var n := UiTheme.label(L.name_of(it), 16)
	n.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.max_lines_visible = 2
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.add_theme_constant_override("line_spacing", -4)
	v.add_child(n)
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(foot)
	_price = HBoxContainer.new()
	_price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_price.add_theme_constant_override("separation", 5)
	_price.add_child(Icons.new("laurel", 17))
	_price.add_child(UiTheme.label(L.num(L.price(it)), 16, UiTheme.GOLD_BRIGHT))
	foot.add_child(_price)
	_status = UiTheme.label("", 14, UiTheme.GOLD_DIM)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.clip_text = true
	foot.add_child(_status)

## Prijs alleen bij wat je nog niet hebt; `strong` = in gebruik.
func set_status(text: String, owned: bool, strong: bool, fits: bool) -> void:
	status = text
	_status.text = text
	_status.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT if strong else Color(0.72, 0.70, 0.60))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if owned else HORIZONTAL_ALIGNMENT_RIGHT
	_price.visible = not owned
	get_child(0).modulate.a = 1.0 if fits else 0.55
