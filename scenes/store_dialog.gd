extends ColorRect
## Vensters over de store: kopen bevestigen, meteen gebruiken, en een plek op het emotewiel kiezen.
## Enter = de hoofdknop, Esc = niets doen. Bij het wiel: pijlen of 1-8.

const UiTheme = preload("res://game/ui_theme.gd")
const Items = preload("res://game/store/item_catalog.gd")
const L = preload("store_logic.gd")
const Icons = preload("store_icons.gd")

const WHEEL_COLS := 4

var screen
var mode := ""                   # "confirm", "bought", "wheel" of "" (dicht)
var item_id := ""
var place := 0                   # gekozen plek op het wiel
var _box: PanelContainer
var _v: VBoxContainer
var _places: Array = []
var _primary := Callable()

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	color = Color(0.003, 0.012, 0.009, 0.62)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	var c := CenterContainer.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(c)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_box = PanelContainer.new()
	var sb := UiTheme.glow_box(Color(UiTheme.PANEL, 0.985), UiTheme.GOLD_DIM, Color(0, 0, 0, 0.6), 18, 1, 12, 26)
	sb.content_margin_bottom = 24
	_box.add_theme_stylebox_override("panel", sb)
	c.add_child(_box)

func close() -> void:
	visible = false
	mode = ""
	item_id = ""
	_primary = Callable()

func key(code: int, echo := false) -> bool:
	match code:
		KEY_ESCAPE:
			if not echo:
				close()
		KEY_ENTER, KEY_KP_ENTER:
			if not echo and _primary.is_valid():
				_primary.call()
		KEY_LEFT: _mark(place - 1)
		KEY_RIGHT: _mark(place + 1)
		KEY_UP: _mark(place - WHEEL_COLS)
		KEY_DOWN: _mark(place + WHEEL_COLS)
		_:
			if mode == "wheel" and code >= KEY_1 and code < KEY_1 + _places.size():
				_put(code - KEY_1)
	return true                      # zolang er een venster openstaat gaat er niets naar het schap

func _start(p_mode: String, id: String, title: String) -> Dictionary:
	mode = p_mode
	item_id = id
	_primary = Callable()
	_places = []
	if _v != null:
		_box.remove_child(_v)
		_v.queue_free()
	_v = VBoxContainer.new()
	_v.custom_minimum_size.x = 400
	_v.add_theme_constant_override("separation", 12)
	_box.add_child(_v)
	_v.add_child(_mid(UiTheme.heading(title, 30, UiTheme.GOLD_BRIGHT)))
	visible = true
	return Items.by_id(id)

static func _mid(l: Label) -> Label:
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _note(t: String) -> void:
	if t == "":
		return
	var l := _mid(UiTheme.label(t, 15, UiTheme.GOLD))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_v.add_child(l)

func _buttons(no: String, yes := "", cb := Callable()) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_v.add_child(h)
	var b: Button = screen.small(Button.new(), 18)
	b.text = no
	b.pressed.connect(close)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size.y = 44
	h.add_child(b)
	_primary = close
	if yes != "":
		var y: Button = screen.small(Button.new(), 18)
		y.text = yes
		y.pressed.connect(cb)
		y.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UiTheme.tint_button(y, UiTheme.EMERALD, UiTheme.EMERALD_HOVER, UiTheme.GOLD)
		h.add_child(y)
		_primary = cb

func _amount(p: Control, caption: String, n: int, strong := false) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 7)
	p.add_child(h)
	var l := UiTheme.label(caption, 17, UiTheme.CREAM if strong else Color(UiTheme.CREAM, 0.8))
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	h.add_child(Icons.new("laurel", 20))
	h.add_child(UiTheme.label(L.num(n), 20, UiTheme.GOLD_BRIGHT if strong else UiTheme.CREAM))

# ------------------------------------------------------------------ kopen

func confirm(id: String) -> void:
	var it := Items.by_id(id)
	if it.is_empty() or screen.profile.owns(id):
		return
	var p := L.price(it)
	if p > screen.profile.balance():
		screen.toast(screen.need_text(id))
		return
	_start("confirm", id, tr("Buy this?"))
	_v.add_child(_mid(UiTheme.label(L.name_of(it), 21)))
	_v.add_child(_mid(UiTheme.label("%s, %s" % [L.kind_name(it), L.tier_name(it)], 15, Color(UiTheme.CREAM, 0.8))))
	var why := L.misfit(screen.trying, it)
	if why != "":
		_note(tr("Your current character can't wear this.") + " " + L.misfit_text(why))
	elif not screen.stage.visible_on(it["kind"]):
		_note(L.unseen_text(it["kind"]))
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UiTheme.box(UiTheme.INK, Color(UiTheme.GOLD_DIM, 0.6), 1, 8, 16))
	_v.add_child(box)
	var v := VBoxContainer.new()
	box.add_child(v)
	_amount(v, tr("You have"), screen.profile.balance())
	_amount(v, tr("Price"), p)
	v.add_child(HSeparator.new())
	_amount(v, tr("You keep"), screen.profile.balance() - p, true)
	_buttons(tr("Cancel"), tr("Buy"), _do_buy)

func _do_buy() -> void:
	if mode != "confirm":
		return
	var id := item_id
	if screen.buy(id) == OK:
		_bought(id)
	else:
		close()

func _bought(id: String) -> void:
	var it := _start("bought", id, tr("It's yours"))
	_v.add_child(_mid(UiTheme.label(L.name_of(it), 20)))
	match it.get("kind", ""):
		"trick", "emote":
			_buttons(tr("Later"), tr("Put on emote wheel"), func(): wheel(id))
		"celebration":
			_buttons(tr("Later"), tr("Use when I win"), func():
				close()
				screen.use_celebration(id))
		_:
			var why := L.misfit(screen.saved, it)
			if why == "":
				_buttons(tr("Later"), tr("Wear now"), func():
					close()
					screen.wear(id))
			else:
				_note(L.misfit_text(why))
				_buttons(tr("Close"))

# ------------------------------------------------------------------ emotewiel

func wheel(id: String) -> void:
	var it := Items.by_id(id)
	if it.is_empty() or not screen.profile.owns(id):
		return
	_start("wheel", id, tr("Choose a place on your wheel"))
	_v.add_child(_mid(UiTheme.label(L.name_of(it), 19)))
	var g := GridContainer.new()
	g.columns = WHEEL_COLS
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	_v.add_child(g)
	var lo: Array = screen.profile.loadout()
	for i in lo.size():
		var b: Button = screen.small(Button.new(), 15)
		var at := Items.by_id(str(lo[i]))
		b.text = "%d\n%s" % [i + 1, L.name_of(at) if not at.is_empty() else tr("Empty")]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(126, 66)
		b.pressed.connect(_put.bind(i))
		g.add_child(b)
		_places.append(b)
	if not lo.has("") and not lo.has(id):
		_note(tr("A move that is already there leaves the wheel, but stays yours."))
	_buttons(tr("Cancel"))
	_primary = func(): _put(place)
	_mark(maxi(lo.find(id) if lo.has(id) else lo.find(""), 0))

func _mark(i: int) -> void:
	if mode != "wheel" or i < 0 or i >= _places.size():
		return
	place = i
	for k in _places.size():
		_places[k].set_pressed_no_signal(k == i)

func _put(i: int) -> void:
	var id := item_id
	close()
	screen.put_on_wheel(i, id)
