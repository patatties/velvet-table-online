extends Button
## Een item in het schap: plaatje (store_thumbs.gd; tot dat er is het getekende icoon), naam, klasse, prijs en status. Puur weergave; het scherm bepaalt wat een klik doet.

const UiTheme = preload("res://game/ui_theme.gd")
const L = preload("store_logic.gd")
const Icons = preload("store_icons.gd")
const Thumbs = preload("store_thumbs.gd")

const H := 140.0
const PIC_H := 74.0
## Klasse-kleuren (B54): "Classic" is de gewone huisklasse en mag niet overheersen; alleen luxury/signature springen eruit.
const TIER_COLORS := {"house": Color(0.70, 0.72, 0.68), "classic": Color(0.74, 0.68, 0.58), "fine": Color(0.78, 0.82, 0.84),
	"luxury": UiTheme.GOLD, "signature": Color(0.55, 0.88, 0.70)}

var item := {}
var status := ""                # tekst rechtsonder ("" = nog te koop)
var _status: Label
var _price: HBoxContainer
var _tier: Label
var _icon: Control
var _pic: TextureRect
var _arrows: Control
static var _glow: GradientTexture2D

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
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	for s in [["offset_left", 3.0], ["offset_top", 3.0], ["offset_right", -3.0], ["offset_bottom", -5.0]]:
		v.set(s[0], s[1])
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(v)
	# etalage: zacht licht achter het stuk, zodat ook zwart leesbaar blijft
	var back := TextureRect.new()
	back.texture = _backdrop()
	back.custom_minimum_size.y = PIC_H
	back.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(back)
	_icon = Icons.new(it.get("kind", ""), 48, tc)
	back.add_child(_icon)
	_icon.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_pic = TextureRect.new()
	_pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	back.add_child(_pic)
	_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var way: String = {"nod": "updown", "shake": "leftright"}.get(L.data(it).get("emote", ""), "")
	if way != "":                             # op een stilstaand beeld is een knik niet te zien
		_arrows = Icons.new(way, 26, UiTheme.GOLD_BRIGHT)
		_pic.add_child(_arrows)
		_arrows.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
		_arrows.position.x -= 12
	# itemnaam: 16 px, mag over twee regels lopen en wordt dan netjes met een ellips afgekapt (B54)
	var n := UiTheme.label(L.name_of(it), 16)
	n.size_flags_vertical = Control.SIZE_EXPAND_FILL
	n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.max_lines_visible = 2
	n.clip_text = true
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	n.custom_minimum_size.y = 36
	n.add_theme_constant_override("line_spacing", -4)
	tooltip_text = L.name_of(it)
	v.add_child(_inset(n))
	var foot := HBoxContainer.new()
	foot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_inset(foot))
	_price = HBoxContainer.new()
	_price.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_price.add_theme_constant_override("separation", 5)
	_price.add_child(Icons.new("laurel", 17))
	_price.add_child(UiTheme.label(L.num(L.price(it)), 18, UiTheme.GOLD_BRIGHT))
	foot.add_child(_price)
	_status = UiTheme.label("", 15, UiTheme.GOLD_SOFT)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.visible = false
	foot.add_child(_status)
	_tier = UiTheme.label(L.tier_name(it), 15, tc)
	foot.add_child(_tier)
	refresh_pic()

static func _inset(c: Control) -> MarginContainer:
	var m := MarginContainer.new()
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.size_flags_vertical = c.size_flags_vertical
	for s in ["left", "right"]:
		m.add_theme_constant_override("margin_" + s, 7)
	m.add_child(c)
	return m

static func _backdrop() -> Texture2D:
	if _glow == null:
		var g := Gradient.new()
		g.set_color(0, Color(0.42, 0.37, 0.31))
		g.set_color(1, Color(0.1, 0.095, 0.085))
		_glow = GradientTexture2D.new()
		_glow.gradient = g
		_glow.fill = GradientTexture2D.FILL_RADIAL
		_glow.fill_from = Vector2(0.5, 0.45)
		_glow.fill_to = Vector2(1.05, 0.95)
		_glow.width = 180
		_glow.height = 100
	return _glow

## Het plaatje is er (of nog niet).
func refresh_pic() -> void:
	_pic.texture = Thumbs.pic(item.get("id", ""))
	_icon.visible = _pic.texture == null
	if _arrows != null:
		_arrows.visible = _pic.texture != null

## Prijs alleen bij wat je nog niet hebt; `strong` = in gebruik. De klasse staat alleen rechtsonder als er
## geen status is (anders past het niet naast de prijs en werd de tekst afgekapt, B54).
func set_status(text: String, owned: bool, strong: bool, fits: bool) -> void:
	status = text
	_status.text = text
	_status.visible = text != ""
	_status.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT if strong else UiTheme.GOLD_SOFT)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_price.visible = not owned
	_tier.visible = text == ""            # rechtsonder: prijs + klasse, of de status als je het al hebt
	get_child(0).modulate.a = 1.0 if fits else 0.55
