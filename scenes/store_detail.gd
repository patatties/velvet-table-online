extends PanelContainer
## Rechterkolom van de store: het gekozen item met wat je ermee kunt doen, en bij een truc de oefenplek.
## Wordt bij elke wijziging opnieuw opgebouwd. primary() en secondary() zijn de acties achter Enter en spatie.

const UiTheme = preload("res://game/ui_theme.gd")
const Items = preload("res://game/store/item_catalog.gd")
const L = preload("store_logic.gd")
const Card = preload("store_card.gd")
const Icons = preload("store_icons.gd")

var screen
var _v: VBoxContainer
var _primary := Callable()
var _secondary := Callable()
var _action := ""                   # R2-105: wat Enter nu doet, uitgeschreven bij de selectie

func _ready() -> void:
	var sb: StyleBoxFlat = screen.panel_box()
	sb.content_margin_left = 15
	add_theme_stylebox_override("panel", sb)
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)
	_v = VBoxContainer.new()
	_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_v.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_v.add_theme_constant_override("separation", 8)
	sc.add_child(_v)
	_v.minimum_size_changed.connect(_shrink, CONNECT_DEFERRED)

var _max_h := 0.0
var _top := 0.0

## Niet hoger dan nodig: eronder blijft het personage vrij te zien. Staat het paneel korter dan de ruimte,
## dan staat het verticaal gecentreerd (B52: geen groot leeg vlak bovenaan).
func fit(w: float, max_h: float, top := 0.0) -> void:
	_max_h = max_h
	_top = top
	size.x = w
	_shrink()

func _shrink() -> void:
	size.y = minf(_max_h, _v.get_combined_minimum_size().y + get_theme_stylebox("panel").get_minimum_size().y)
	position.y = _top + maxf(0.0, (_max_h - size.y) * 0.5)

func primary() -> void:
	if _primary.is_valid():
		_primary.call()

func secondary() -> void:
	if _secondary.is_valid():
		_secondary.call()

func show_item(it: Dictionary) -> void:
	_primary = Callable()
	_secondary = Callable()
	_action = ""
	for c in _v.get_children():
		_v.remove_child(c)
		c.queue_free()
	if it.is_empty() or screen.profile == null:
		_intro()
		return
	var id: String = it["id"]
	var own: bool = screen.profile.owns(id)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_v.add_child(head)
	head.add_child(Icons.new(str(it.get("kind", "")), 38, Card.tier_color(it)))
	var cap := VBoxContainer.new()
	cap.add_theme_constant_override("separation", -2)
	head.add_child(cap)
	cap.add_child(UiTheme.label(L.kind_name(it), 16, Color(UiTheme.CREAM, 0.8)))
	cap.add_child(UiTheme.label(L.tier_name(it), 16, Card.tier_color(it)))
	var n := UiTheme.heading(L.name_of(it), 28, UiTheme.GOLD_BRIGHT)
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.add_theme_constant_override("line_spacing", -6)
	_v.add_child(n)
	_text(L.text(it, "desc"))
	if not own:
		_price_row(L.price(it), screen.profile.balance())
	if L.is_move(it):
		_move(it, id, own)
	else:
		_wearable(it, id, own)
	_enter_hint()

## R2-105: één regel die zegt wat Enter doet bij deze selectie (passen is altijd vrij; kopen noemt bedrag en rest).
func _enter_hint() -> void:
	if _action != "":
		_text(tr("Enter: %s") % _action, 15, UiTheme.GOLD_SOFT)

func _intro() -> void:
	_v.add_child(UiTheme.heading(tr("Have a look around"), 28, UiTheme.GOLD_BRIGHT))
	_text(tr("Choose anything to try it on for free. Nothing changes on your character until you wear something that is yours."), 17)
	_text(tr("You earn Laurels by playing hands. They are only for this store and can't be bought."), 17)
	_v.add_child(HSeparator.new())
	for r in [[tr("Drag"), tr("Turn your character")], [tr("Mouse wheel"), tr("Zoom")], [tr("Arrow keys"), tr("Browse")], [tr("Enter"), tr("Do the highlighted action")],
			[tr("Space"), tr("Play a move again")], [tr("Page Up/Down"), tr("Department")], [tr("Esc"), tr("Back")]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 10)
		_v.add_child(h)
		var k := UiTheme.label(r[0], 16, UiTheme.GOLD)
		k.custom_minimum_size.x = 116
		h.add_child(k)
		h.add_child(UiTheme.label(r[1], 16, Color(UiTheme.CREAM, 0.9)))

# ------------------------------------------------------------------ bouwstenen

func _text(t: String, px := 17, col := UiTheme.CREAM) -> void:
	if t == "":
		return
	var l := UiTheme.label(t, px, col)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_v.add_child(l)

func _price_row(p: int, balance := -1) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	_v.add_child(h)
	h.add_child(Icons.new("laurel", 26))
	h.add_child(UiTheme.label(L.num(p), 24, UiTheme.GOLD_BRIGHT))
	h.add_child(UiTheme.label(tr("Laurels"), 16, Color(UiTheme.CREAM, 0.8)))
	if balance >= 0 and p > balance:
		# R2-104: tekort direct bij het geselecteerde product
		var short := UiTheme.label(tr("· %s short") % L.num(p - balance), 17, UiTheme.GOLD_BRIGHT)
		short.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		short.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		short.clip_text = true
		h.add_child(short)

func _button(t: String, cb: Callable, main := false) -> Button:
	var b: Button = screen.small(Button.new(), 18 if main else 16)
	b.text = t
	b.pressed.connect(cb)
	if main:
		b.custom_minimum_size.y = 42
		UiTheme.tint_button(b, UiTheme.EMERALD, UiTheme.EMERALD_HOVER, UiTheme.GOLD)
		_primary = cb
		_action = t
	_v.add_child(b)
	return b

func _buy_button(id: String, can_wear := true) -> void:
	var p: int = L.price(Items.by_id(id))
	var bal: int = screen.profile.balance()
	if p > bal:
		var short_n := p - bal
		_text(tr("Still %s short.") % L.num(short_n), 17, UiTheme.GOLD_BRIGHT)
		if can_wear:
			_text(tr("You can try it on for free, for as long as you like."), 16, Color(UiTheme.CREAM, 0.75))
		_primary = func():
			screen._preview()
			screen.toast(screen.need_text(id))
		_action = tr("Try on (free) · %s short") % L.num(short_n)
		return
	# R2-105: bedrag én wat er overblijft vóór de bevestiging; de bevestiging herhaalt hetzelfde
	_button(tr("Buy %s → %s left") % [L.num(p), L.num(bal - p)], func(): screen.dialog.confirm(id), true)

# ------------------------------------------------------------------ wat je draagt

func _wearable(it: Dictionary, id: String, own: bool) -> void:
	var why: String = L.misfit(screen.saved, it)
	var fits_now: bool = L.misfit(screen.trying, it) == ""
	if not fits_now:
		_text(L.misfit_text(L.misfit(screen.trying, it)), 16, UiTheme.GOLD)
	elif not screen.stage.visible_on(it["kind"]):
		_text(L.unseen_text(it["kind"]), 16, UiTheme.GOLD)
	if not own:
		_buy_button(id, fits_now)
	elif L.wears(screen.saved, it):
		_text(tr("You are wearing this."), 16, UiTheme.GOLD_BRIGHT)
		if L.can_remove(it):
			_button(tr("Take off"), func(): screen.wear(id, false), true)
	elif why == "":
		_button(tr("Wear"), func(): screen.wear(id), true)
	elif fits_now:            # past alleen bij iets anders dat je nu ook past (patroon op een outfit)
		_text(tr("To wear this, first wear the outfit you are trying on."), 16, UiTheme.GOLD)

# ------------------------------------------------------------------ wat je kunt

func _move(it: Dictionary, id: String, own: bool) -> void:
	var exists := L.emote_of(it) >= 0
	if not exists:
		_text(tr("There is no preview of this move yet."), 16, UiTheme.GOLD)
	var lv: int = screen.profile.mastery(id) if own else 1
	_secondary = func(): screen.demo(lv)
	if not own:
		_buy_button(id, exists)
	elif it["kind"] == "celebration":
		if screen.profile.celebration() == id:
			_text(tr("This plays when you win a big pot."), 16, UiTheme.GOLD_BRIGHT)
			_button(tr("Stop using"), func(): screen.use_celebration(""), true)
		else:
			_button(tr("Use when I win"), func(): screen.use_celebration(id), true)
	else:
		var at: int = screen.profile.loadout().find(id)
		if at >= 0:
			_text(tr("On your emote wheel, place %d.") % (at + 1), 16, UiTheme.GOLD_BRIGHT)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", 6)
			_v.add_child(h)
			for q in [[tr("Move"), func(): screen.dialog.wheel(id)], [tr("Take off wheel"), func(): screen.profile.set_loadout(at, "")]]:
				var b: Button = screen.small(Button.new(), 16)
				b.text = q[0]
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.pressed.connect(q[1])
				h.add_child(b)
			_primary = func(): screen.dialog.wheel(id)
			_action = tr("Move")
		else:
			_button(tr("Put on emote wheel"), func(): screen.dialog.wheel(id), true)
	if it["kind"] == "trick":
		_practice(id, own, lv, exists)
	elif exists:
		_button(tr("Show again"), _secondary, true)

func _practice(id: String, own: bool, lv: int, exists: bool) -> void:
	_v.add_child(HSeparator.new())
	_v.add_child(UiTheme.heading(tr("Practice corner"), 22))
	_text(tr("Watch it at each level:"), 16, Color(UiTheme.CREAM, 0.85))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	_v.add_child(h)
	for k in L.LEVEL_NAMES.size():
		var b: Button = screen.small(Button.new(), 15)
		b.text = L.level_name(k + 1)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = not exists
		b.pressed.connect(screen.demo.bind(k + 1))
		h.add_child(b)
	if not own:
		_text(tr("Once this trick is yours you start as a beginner, and get better by doing it."), 16, Color(UiTheme.CREAM, 0.8))
		return
	var p := L.practice(screen.profile, id)
	_text(tr("Your level: %d of 3, %s") % [lv, L.level_name(lv)], 16, UiTheme.GOLD_BRIGHT)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	bar.min_value = p["from"]
	bar.max_value = p["next"] if p["next"] > 0 else p["from"] + 1
	bar.value = p["uses"] if p["next"] > 0 else p["from"] + 1
	_v.add_child(bar)
	_text(tr("%d of %d times for level %d") % [p["uses"], p["next"], lv + 1] if p["next"] > 0 else tr("You have mastered this trick."),
		15, Color(UiTheme.CREAM, 0.85))
	var busy: bool = screen.practising == id
	var b2 := _button(tr("Practising...") if busy else tr("Practise"), screen.practise, exists and not busy)
	b2.disabled = busy or not exists
	if p["next"] > 0:
		_text(tr("Practice counted today: %d of %d") % [p["today"], p["per_day"]], 16, Color(UiTheme.CREAM, 0.85))
		_text(tr("That was enough for today. You can keep going for fun, and using it at the table still counts.") if p["today"] >= p["per_day"]
			else tr("Using it at the table counts too."), 15, Color(UiTheme.CREAM, 0.65))
