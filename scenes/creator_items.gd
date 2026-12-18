extends VBoxContainer
## Items uit de store (ItemCatalog) om te passen in het avatarscherm: per soort een kop en een raster met knoppen. Wat de speler
## niet heeft, toont een slot en de prijs; passen mag, opslaan regelt avatar_screen.gd. Een nieuw item in de catalogus verschijnt
## hier vanzelf; een soort zonder items blijft weg.

const UiTheme = preload("res://game/ui_theme.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const ChipStack = preload("res://game/chip_stack.gd")

## item = {} is "niets".
signal picked(kind: String, item: Dictionary)

const KIND_NAMES := {"glasses": {"desc": "Glasses"}, "hat": {"desc": "Hat"}, "earrings": {"desc": "Earrings"}, "necklace": {"desc": "Necklace"},
	"watch": {"desc": "Watch"}, "ring": {"desc": "Ring"}, "bracelet": {"desc": "Bracelet"}, "brooch": {"desc": "Brooch"}, "gloves": {"desc": "Gloves"},
	"card_guard": {"desc": "Card guard"}, "outfit": {"desc": "Clothing"}, "pattern": {"desc": "Pattern"}}

## Namen tot deze lengte passen op een regel; langere krijgen een hogere knop.
const SHORT := 14

var kinds: Array = []
var none_text := ""                  # knop voor "niets"
var accept := Callable()             # (item) -> bool: mag dit item erbij staan
var blocked := {}                    # soort -> true: hier niet te kiezen (het model heeft al een bril)
var _fit := "?"
var _buttons := {}                   # soort -> Array[Button], meta "item"

func setup(p_kinds: Array, p_none: String) -> void:
	kinds = p_kinds
	none_text = p_none
	add_theme_constant_override("separation", 5)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL

## fit: "m" | "f"; worn: soort -> id van wat nu gedragen wordt ("" = niets).
func sync(fit: String, worn: Dictionary) -> void:
	if fit != _fit:
		_fit = fit
		_fill()
	var p = Profile.current()
	for k in _buttons:
		for b: Button in _buttons[k]:
			var it: Dictionary = b.get_meta("item")
			b.set_pressed_no_signal(it.get("id", "") == worn.get(k, ""))
			b.disabled = blocked.has(k)
			if it.is_empty():
				continue
			var have: bool = p.owns(it["id"])
			(b.get_meta("lock") as Control).visible = not have
			var l: Label = b.get_meta("price")
			l.text = (tr("Yours") if have else tr("%s Laurels") % ChipStack.format_amount(int(it["price"])))
			l.add_theme_color_override("font_color", UiTheme.GOLD_SOFT if have else UiTheme.GOLD_BRIGHT)

func refill() -> void:
	_fit = "?"

func _fill() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	_buttons.clear()
	for k in kinds:
		var list: Array = Items.slot_items(k, _fit).filter(func(it): return not accept.is_valid() or accept.call(it))
		if list.is_empty():
			continue
		add_child(UiTheme.label(tr(KIND_NAMES[k]["desc"]), 15, UiTheme.GOLD))
		var g := GridContainer.new()
		g.columns = 3
		g.add_theme_constant_override("h_separation", 5)
		g.add_theme_constant_override("v_separation", 5)
		add_child(g)
		_buttons[k] = []
		for it in [{}] + list:
			var b := _button(it)
			b.pressed.connect(func(): picked.emit(k, it))
			g.add_child(b)
			_buttons[k].append(b)

func _button(it: Dictionary) -> Button:
	var b := Button.new()
	b.toggle_mode = true
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 46 if it.is_empty() or (tr(it["name"]) as String).length() <= SHORT else 62)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.set_meta("item", it)
	for st in [["normal", UiTheme.GOLD_DIM, 1, UiTheme.INK], ["hover", UiTheme.GOLD, 1, UiTheme.BUTTON_HOVER], ["pressed", UiTheme.GOLD, 2, UiTheme.EMERALD],
			["hover_pressed", UiTheme.GOLD_BRIGHT, 2, UiTheme.EMERALD], ["disabled", Color(0.25, 0.2, 0.12), 1, UiTheme.INK]]:
		b.add_theme_stylebox_override(st[0], UiTheme.box(st[3], st[1], st[2], 6, 4))
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 0)
	v.offset_left = 7
	v.offset_right = -7
	b.add_child(v)
	var n := UiTheme.label(none_text if it.is_empty() else tr(it["name"]), 15)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART      # lange namen over twee regels, nooit afgekapt
	n.add_theme_constant_override("line_spacing", -4)
	n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(n)
	if it.is_empty():
		return b
	b.tooltip_text = "%s\n%s" % [tr(it["name"]), tr(it["desc"])]
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 4)
	v.add_child(row)
	var lock := Lock.new()
	row.add_child(lock)
	var l := UiTheme.label("", 15, UiTheme.GOLD_SOFT)
	row.add_child(l)
	b.set_meta("lock", lock)
	b.set_meta("price", l)
	return b

## Klein hangslot, getekend (het lettertype heeft er geen).
class Lock extends Control:
	func _init() -> void:
		custom_minimum_size = Vector2(10, 12)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		draw_arc(Vector2(5, 5), 2.9, PI, TAU, 12, UiTheme.GOLD_BRIGHT, 1.3, true)
		draw_rect(Rect2(1, 5, 8, 6), UiTheme.GOLD_BRIGHT)
