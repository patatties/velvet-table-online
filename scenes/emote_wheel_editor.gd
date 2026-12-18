extends HBoxContainer
## Wielbewerker: welke truc of emote op welke plek van het emotewiel zit, en welk winstmoment na een grote pot speelt.
## Herbruikbaar (store, instellingen): `add_child(EmoteWheelEditor.new())`. Werkt direct op Profile.current() en slaat
## meteen op. Na een aankoop: refresh().
##   previewed(e)   de speler koos een beweging: laat hem zien op het personage (wire-nummer voor play_emote)
##   changed()      wiel of winstmoment is anders

const UiTheme = preload("res://game/ui_theme.gd")
const Dial = preload("res://game/emote_dial.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

signal previewed(e: int)
signal changed

const KINDS := ["trick", "emote"]

var dial: Dial
var slot := 0                    # plek die gevuld wordt
var _moves: VBoxContainer
var _wins: VBoxContainer
var _clear: Button

func _init(p_radius := 170.0) -> void:
	name = "EmoteWheelEditor"
	add_theme_constant_override("separation", 22)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 8)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(left)
	dial = Dial.new(p_radius)
	dial.empty_text = tr("Empty")
	dial.slot_pressed.connect(pick)
	dial.slot_hovered.connect(func(_i): _center())
	left.add_child(dial)
	_clear = Button.new()
	_clear.text = tr("Empty this spot")
	_clear.add_theme_font_size_override("font_size", 15)
	_clear.focus_mode = Control.FOCUS_NONE
	_clear.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_clear.pressed.connect(func(): assign(""))
	left.add_child(_clear)
	var right := ScrollContainer.new()
	right.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.custom_minimum_size = Vector2(270, p_radius * 2.0 + 40.0)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(right)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 4)
	right.add_child(v)
	v.add_child(UiTheme.heading(tr("Your moves"), 18, UiTheme.GOLD))
	_moves = VBoxContainer.new()
	_moves.add_theme_constant_override("separation", 3)
	v.add_child(_moves)
	v.add_child(UiTheme.heading(tr("After a big win"), 18, UiTheme.GOLD))
	_wins = VBoxContainer.new()
	_wins.add_theme_constant_override("separation", 3)
	v.add_child(_wins)
	refresh()

func refresh() -> void:
	var p := Profile.current()
	dial.slots = p.loadout()
	dial.picked = slot
	for box in [_moves, _wins]:
		for c in box.get_children():
			box.remove_child(c)
			c.queue_free()
	for id in owned(KINDS):
		var on: bool = dial.slots[slot] == id
		var lv: int = p.mastery(id)
		_moves.add_child(_row(Dial.slot_name(id) + (tr("  (level %d)") % lv if lv > 1 else ""), on, assign.bind(id)))
	_wins.add_child(_row(tr("Nothing"), p.celebration() == "", celebrate.bind("")))
	for id in owned(["celebration"]):
		_wins.add_child(_row(Dial.slot_name(id), p.celebration() == id, celebrate.bind(id)))
	_clear.disabled = dial.slots[slot] == ""
	_center()

## Eigen items van deze soorten, in de volgorde van de catalogus.
static func owned(kinds: Array) -> Array:
	var p := Profile.current()
	var out: Array = []
	for k in kinds:
		out.append_array(Items.of_kind(k).filter(func(it): return p.owns(it["id"])).map(func(it): return it["id"]))
	return out

func _row(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.toggle_mode = true
	b.button_pressed = on
	b.custom_minimum_size = Vector2(0, 30)
	b.add_theme_font_size_override("font_size", 15)
	b.pressed.connect(cb)
	return b

func _center() -> void:
	var i := dial.hot if dial.hot >= 0 else slot
	dial.center_text = Dial.slot_name(dial.slots[i]) if dial.slots[i] != "" else tr("Empty")
	dial.center_sub = tr("Spot %d") % (i + 1)
	dial.queue_redraw()

func pick(i: int) -> void:
	slot = i
	if dial.slots[i] != "":
		_preview(dial.slots[i])
	refresh()

## Zet `id` op de gekozen plek; stond hij al ergens anders, dan wisselen die twee plekken.
func assign(id: String) -> void:
	var p := Profile.current()
	var l: Array = p.loadout()
	var was: int = l.find(id) if id != "" else -1
	if was >= 0 and was != slot:
		p.set_loadout(was, l[slot])
	p.set_loadout(slot, id)
	if id != "":
		_preview(id)
	refresh()
	changed.emit()

func celebrate(id: String) -> void:
	Profile.current().set_celebration(id)
	if id != "":
		_preview(id)
	refresh()
	changed.emit()

func _preview(id: String) -> void:
	var e := Social.emote_index(Items.by_id(id).get("data", {}).get("emote", ""))
	if e >= 0:
		previewed.emit(e)
