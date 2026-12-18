extends Control
## Emotewiel aan tafel (G of E): acht plekken uit Profile.loadout(), de vijf stemmingen eronder, en emotes van anderen uitzetten.
##   - kort op G/E: open of dicht; klikken of de toetsen 6 7 8 9 0 - = Backspace (of het numerieke blok) spelen een plek;
##   - G/E vasthouden, een richting kiezen (muis of pijltjes) en loslaten: meteen spelen, wiel weer dicht;
##   - 1-5: stemming.
## Staat rechtsboven onder de iconen, dus nooit over de actieknoppen of kaarten. Begint je beurt, dan gaat hij dicht; alle
## actietoetsen blijven ook met het wiel open gewoon werken (HUD).

const UiTheme = preload("ui_theme.gd")
const Dial = preload("emote_dial.gd")
const Social = preload("avatar/avatar_social.gd")
const EmotePlay = preload("avatar/emote_play.gd")
const Items = preload("store/item_catalog.gd")
const Profile = preload("store/profile.gd")
const Settings = preload("settings.gd")

signal emote_chosen(e: int)
signal mood_chosen(m: int)

const KEYS := [KEY_6, KEY_7, KEY_8, KEY_9, KEY_0, KEY_MINUS, KEY_EQUAL, KEY_BACKSPACE]
const HINTS := ["6", "7", "8", "9", "0", "-", "=", "Bksp"]
const PAD := [KEY_KP_8, KEY_KP_9, KEY_KP_6, KEY_KP_3, KEY_KP_2, KEY_KP_1, KEY_KP_4, KEY_KP_7]      # zelfde plek als in het wiel
const ARROWS := {KEY_UP: Vector2.UP, KEY_DOWN: Vector2.DOWN, KEY_LEFT: Vector2.LEFT, KEY_RIGHT: Vector2.RIGHT}
const TAP := 0.25                # korter vasthouden is een tik (wiel blijft open)
const PULL := 36.0               # zoveel muisbeweging is een richting
const WIDTH := 282.0
const MARGIN := 18.0
const TOP := 68.0

var dial: Dial
var header: Label               # R2-005: korte kop boven de opties
var others := Callable()         # () -> namen van de andere spelers aan tafel
var _mood_box: GridContainer
var _mute_box: VBoxContainer
var _mute_btn: Button
var _held := 0                   # toets die ingedrukt is (0 = geen)
var _held_at := 0.0
var _pull := Vector2.ZERO
var _arrows := {}
var _cool_until := 0.0
var _cool_len := 1.0

func _init() -> void:
	name = "EmoteWheel"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -MARGIN - WIDTH
	offset_right = -MARGIN
	offset_top = TOP
	offset_bottom = TOP + 400
	visible = false
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.add_theme_constant_override("separation", 8)
	add_child(v)
	header = UiTheme.label(tr("Reactions"), 12, UiTheme.GOLD)
	header.name = "WheelHeader"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(header)
	dial = Dial.new(WIDTH * 0.5 - 4.0)
	dial.hints = HINTS
	dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	dial.slot_pressed.connect(play_slot)
	dial.slot_hovered.connect(func(_i): _refresh_center())
	v.add_child(dial)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.glow_box(Color(0.016, 0.038, 0.031, 0.86), Color(UiTheme.GOLD_DIM, 0.55), Color(0, 0, 0, 0.38), 10, 1, 12, 8))
	v.add_child(panel)
	var inner := VBoxContainer.new()
	panel.add_child(inner)
	_mood_box = GridContainer.new()
	_mood_box.columns = 3
	_mood_box.add_theme_constant_override("h_separation", 4)
	_mood_box.add_theme_constant_override("v_separation", 4)
	inner.add_child(_mood_box)
	for m in Social.MOOD_COUNT:
		var b := _button("%d  %s" % [m + 1, Social.mood_names()[m]])
		b.set_meta("mood", m)
		b.pressed.connect(func():
			mood_chosen.emit(m)
			_refresh_moods())
		_mood_box.add_child(b)
	_mute_btn = _button(tr("Mute..."))
	_mute_btn.tooltip_text = tr("Hide the emotes of other players")
	_mute_btn.pressed.connect(show_mutes.bind(true))
	_mood_box.add_child(_mute_btn)
	# A29: duidelijke sluitknop in het wiel (net als G/E/Esc)
	var close_b := _button("✕  " + tr("Close"))
	close_b.tooltip_text = tr("Close the emote wheel (G or Esc)")
	close_b.pressed.connect(func(): visible = false)
	_mood_box.add_child(close_b)
	_mute_box = VBoxContainer.new()
	_mute_box.add_theme_constant_override("separation", 2)
	_mute_box.visible = false
	inner.add_child(_mute_box)
	_fit()
	visibility_changed.connect(func():
		if visible:
			refresh()
		else:
			_held = 0
			show_mutes(false))

func _fit() -> void:
	# A29: past altijd binnen het venster (veiligheidsmarge onderaan)
	var h := (get_child(0) as Control).get_combined_minimum_size().y
	var parent_h: float = (get_parent() as Control).size.y if get_parent() is Control and (get_parent() as Control).size.y > 0.0 else 720.0
	h = minf(h, maxf(120.0, parent_h - TOP - MARGIN))
	offset_top = TOP
	offset_bottom = TOP + h
	if anchor_left > 0.5:
		offset_left = -MARGIN - WIDTH
		offset_right = -MARGIN

## R2-005: zet het wiel langs de vrije rand (standaard rechts) maar aan de andere kant als daar een speler in beeld
## verdwijnt: de ontvanger moet zichtbaar blijven. `faces` zijn gezichtsrechthoeken in dezelfde coördinaten.
func place(parent_size: Vector2, faces: Array) -> void:
	if parent_size.x < 10.0:
		return
	_fit()
	var content_h: float = minf((get_child(0) as Control).get_combined_minimum_size().y, maxf(120.0, parent_size.y - TOP - MARGIN))
	var right_x: float = parent_size.x - MARGIN - WIDTH
	var left_x: float = MARGIN
	var r_rect := Rect2(right_x, TOP, WIDTH, content_h)
	var l_rect := Rect2(left_x, TOP, WIDTH, content_h)
	var r_cost := 0.0
	var l_cost := 0.0
	for f in faces:
		var fr: Rect2 = f
		r_cost += r_rect.intersection(fr).get_area()
		l_cost += l_rect.intersection(fr).get_area()
	var x: float = left_x if l_cost + 1.0 < r_cost else right_x
	set_anchors_preset(Control.PRESET_TOP_LEFT)
	offset_left = x
	offset_right = x + WIDTH
	offset_top = TOP
	offset_bottom = TOP + content_h
	# korte doelnaam boven de opties (de kop van het wiel): R2-005
	if header != null:
		header.text = tr("Reactions")

func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_stylebox_override("focus", UiTheme.box(Color(0, 0, 0, 0), UiTheme.GOLD_BRIGHT, 2, 10, 4))
	b.custom_minimum_size = Vector2(86, 26)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 11)
	# R2-027: hover is alleen een omtrek (geen tweede groene vulling); de gekozen stand heeft een vaste vulling en vinkje.
	b.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.BUTTON, Color(UiTheme.GOLD_DIM, 0.6), 1, 5, 4))
	b.add_theme_stylebox_override("hover", UiTheme.box(Color(UiTheme.BUTTON, 0.35), UiTheme.GOLD_BRIGHT, 1, 5, 4))
	b.add_theme_stylebox_override("pressed", UiTheme.box(UiTheme.EMERALD, UiTheme.GOLD_BRIGHT, 1, 5, 4))
	b.add_theme_stylebox_override("hover_pressed", UiTheme.box(UiTheme.EMERALD, UiTheme.GOLD_BRIGHT, 1, 5, 4))
	b.add_theme_stylebox_override("disabled", UiTheme.box(Color(UiTheme.BUTTON, 0.5), Color(UiTheme.GOLD_DIM, 0.35), 1, 5, 4))
	return b

# ------------------------------------------------------------------ inhoud

func refresh() -> void:
	# R2-011: vul lege wielplekken met eigen, beschikbare reacties zodat er geen onbenoemde lege taartpunten staan
	# (favorieten bewerken kan nog steeds leegte maken, dan blijft de plek duidelijk leeg).
	var slots: Array = Profile.current().loadout()
	var used := {}
	for s in slots:
		if str(s) != "":
			used[str(s)] = true
	var pool: Array = []
	for it in Items.of_kind("emote") + Items.of_kind("trick"):
		var id: String = str(it.get("id", ""))
		if id != "" and not used.has(id) and Profile.current().owns(id):
			pool.append(id)
	for i in mini(5, slots.size()):
		if str(slots[i]) == "" and not pool.is_empty():
			slots[i] = pool.pop_front()
	# R2-011: aan tafel alleen de gevulde vakken als gelijke sectoren (standaard 5); lege plekken horen in de bewerker.
	var last := -1
	for i in slots.size():
		if str(slots[i]) != "":
			last = i
	dial.shown = clampi(last + 1, 1, slots.size())
	dial.slots = slots
	if dial.empty_text == "":
		dial.empty_text = "—"
	_refresh_moods()
	_refresh_center()
	dial.queue_redraw()

## R2-027: de gekozen stemming is zichtbaar als vaste groene vulling met vinkje; hover is alleen een omtrek.
func _refresh_moods() -> void:
	var sel: int = clampi(int(Settings.mood), 0, Social.MOOD_COUNT - 1)
	var kids: Array = _mood_box.get_children()
	var m := 0
	for c in kids:
		var b := c as Button
		if b == null or c == _mute_btn or not b.has_meta("mood"):
			continue
		var idx: int = int(b.get_meta("mood"))
		var base: String = "%d  %s" % [idx + 1, Social.mood_names()[idx]]
		b.text = ("✓  " + base) if idx == sel else base
		b.add_theme_stylebox_override("normal", UiTheme.box(UiTheme.EMERALD if idx == sel else UiTheme.BUTTON, UiTheme.GOLD_BRIGHT if idx == sel else Color(UiTheme.GOLD_DIM, 0.6), 1, 5, 4))
		b.add_theme_stylebox_override("hover", UiTheme.box(UiTheme.EMERALD if idx == sel else Color(UiTheme.BUTTON, 0.35), UiTheme.GOLD_BRIGHT, 1, 5, 4))
		m += 1

func _refresh_center() -> void:
	var i := dial.hot
	if i >= 0 and dial.slots[i] != "":
		var lv: int = Profile.current().mastery(dial.slots[i])
		dial.center_text = Dial.slot_name(dial.slots[i])
		dial.center_sub = tr("Level %d") % lv if lv > 1 else ""
	else:
		dial.center_text = tr("Emotes")
		dial.center_sub = tr("G: close") if _held == 0 else ""
	dial.queue_redraw()

## Wire-nummer van plek i, of -1 (leeg of onbekend).
func emote_at(i: int) -> int:
	var id: String = dial.slots[i] if i >= 0 and i < mini(dial.slots.size(), dial.shown) else ""
	return Social.emote_index(Items.by_id(id).get("data", {}).get("emote", "")) if id != "" else -1

## Speelt plek i, als er niet net een emote was. true = gespeeld.
func play_slot(i: int) -> bool:
	var e := emote_at(i)
	if e < 0 or cooling():
		return false
	cool(e)
	emote_chosen.emit(e)
	return true

func cooling() -> bool:
	return _now() < _cool_until

## Wachttijd na emote e: tot hij klaar is, met een korte adempauze erna.
func cool(e: int) -> void:
	_cool_len = float(Social.emote(e).get("secs", 1.0)) + 0.6
	_cool_until = _now() + _cool_len

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _process(_dt: float) -> void:
	if visible:
		dial.set_cool(clampf((_cool_until - _now()) / _cool_len, 0.0, 1.0))

# ------------------------------------------------------------------ toetsen

## Toets ingedrukt (door de HUD gemeld). true = hier afgehandeld.
func key(code: int) -> bool:
	if code in [KEY_G, KEY_E]:
		if visible:
			visible = false
		else:
			visible = true
			_held = code
			_held_at = _now()
			_pull = Vector2.ZERO
			_arrows = {}
			_refresh_center()
		return true
	if not visible:
		return false
	if code >= KEY_1 and code <= KEY_5:
		mood_chosen.emit(code - KEY_1)
		return true
	var i := KEYS.find(code)
	if i < 0:
		i = PAD.find(code)
	if i >= 0:
		play_slot(i)
		return true
	return false

## Eigen beurt: weg ermee, ook halverwege het kiezen.
func close() -> void:
	visible = false

func _input(event: InputEvent) -> void:
	if _held == 0 or not visible:
		return
	if event is InputEventMouseMotion:
		_pull += event.relative
		var over := dial.slot_at(dial.get_global_transform_with_canvas().affine_inverse() * event.position)
		if over >= 0:
			dial._set_hot(over)
		elif _pull.length() > PULL:
			dial._set_hot(Dial.slot_of(_pull, dial.shown))
			_pull = _pull.limit_length(PULL * 2.5)       # van richting wisselen kan snel
	elif event is InputEventKey and ARROWS.has(event.keycode):
		if event.pressed:
			_arrows[event.keycode] = true
		else:
			_arrows.erase(event.keycode)
		var d := Vector2.ZERO
		for k in _arrows:
			d += ARROWS[k]
		if event.pressed and d != Vector2.ZERO:
			dial._set_hot(Dial.slot_of(d, dial.shown))
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.keycode == _held and not event.pressed:
		_release()

func _release() -> void:
	_held = 0
	var chosen := dial.hot
	if _now() - _held_at < TAP or chosen < 0:
		_refresh_center()          # een tik, of niets gekozen: het wiel blijft open om te klikken
		return
	play_slot(chosen)
	visible = false

# ------------------------------------------------------------------ emotes van anderen uitzetten

func show_mutes(on: bool) -> void:
	dial.visible = not on            # de lijst komt op de plek van het wiel, zodat hij nooit tot de actieknoppen reikt
	_mood_box.visible = not on
	_mute_box.visible = on
	for c in _mute_box.get_children():
		_mute_box.remove_child(c)
		c.queue_free()
	if on:
		_mute_box.add_child(_toggle(tr("Hide everyone's emotes"), Settings.mute_emotes, func(x):
			Settings.mute_emotes = x
			Settings.save_settings()
			show_mutes(true)))
		var names: Array = others.call() if others.is_valid() else []
		for n in names:
			var b := _toggle(tr("Hide emotes of %s") % n, EmotePlay.muted.has(n), func(x): EmotePlay.set_muted(n, x))
			b.disabled = Settings.mute_emotes
			_mute_box.add_child(b)
		var back := _button(tr("Back"))
		back.pressed.connect(show_mutes.bind(false))
		_mute_box.add_child(back)
	_fit()

func _toggle(text: String, on: bool, cb: Callable) -> CheckButton:
	var c := CheckButton.new()
	c.text = text
	c.button_pressed = on
	c.focus_mode = Control.FOCUS_NONE
	c.clip_text = true
	c.custom_minimum_size = Vector2(WIDTH - 20.0, 24)
	c.add_theme_font_size_override("font_size", 12)
	c.toggled.connect(cb)
	return c
