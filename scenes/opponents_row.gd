extends VBoxContainer
## "At the table": de tegenstanders van de nieuwe sessie met portret en naam, per stoel een slotje en een wisselknop,
## een duidelijke "Reroll unlocked"-knop en een lege stoel die "Add bot" aanbiedt (review VT-098 en VT-099).
## Alleen de rij kaarten en de knoppen; de sectiekop en de tafelplattegrond staan in het menu zelf.
## Sinds rec-ui (B48/B50): grotere letters (minimaal 15 px), een getekend plus-icoon op de lege stoel en grotere
## Lock/Swap-knoppen met een duidelijke uitgeschakelde stand.

const UiTheme = preload("res://game/ui_theme.gd")
const Lineup = preload("res://game/lineup.gd")
const Glyph = preload("res://game/ui/glyph.gd")

signal count_requested(n: int)
signal lineup_changed

const CARD := Vector2(100, 96)
const EMPTY_TEXT := "Add bot"
const LAN_TEXT := "LAN player slot"
var names: Array = []
var locked: Array = []
var reserved_from := Lineup.MAX      # stoelen hiervandaan zijn voor LAN-spelers (andere tekst, niet klikbaar)
var _n := 3
var _cards: Array = []
var _prev: Array = []
var _top_restore: Button
var _top_reroll: Button

func _init(count := 3) -> void:
	_n = count
	add_theme_constant_override("separation", 6)
	_ensure_slots()

func _ensure_slots() -> void:
	if locked.size() < Lineup.MAX:
		while locked.size() < Lineup.MAX:
			locked.append(false)
	if names.size() < Lineup.MAX:
		var pool := Lineup.pick(names)
		var k := 0
		while names.size() < Lineup.MAX and k < pool.size():
			if not names.has(pool[k]):
				names.append(pool[k])
			k += 1
		while names.size() < Lineup.MAX:
			names.append("")

func _ready() -> void:
	_ensure_slots()
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	_top_restore = _small(top, tr("Restore lineup"), func(): restore(), tr("Put back the lineup from before the last change"))
	_top_restore.visible = false
	_top_reroll = _small(top, tr("Reroll unlocked"), func(): reshuffle(),
		tr("Pick new opponents for every seat that is not locked. Locked seats keep their character."))
	_top_reroll.custom_minimum_size.x = 160
	add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(row)
	for i in Lineup.MAX:
		var p := PanelContainer.new()
		p.custom_minimum_size.x = CARD.x + 2
		p.add_theme_stylebox_override("panel", _card_style(false))
		row.add_child(p)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		p.add_child(v)
		var holder := Control.new()
		holder.custom_minimum_size = CARD
		holder.clip_contents = true
		v.add_child(holder)
		var pic := TextureRect.new()
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(pic)
		# lege stoel: zichtbare actie "Add bot" (of "LAN player slot"), met plus-icoon en duidelijke hover/vorm (B48)
		var add := Button.new()
		add.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		add.focus_mode = Control.FOCUS_ALL
		add.text = tr(EMPTY_TEXT)
		add.add_theme_font_size_override("font_size", 16)
		add.add_theme_font_override("font", UiTheme.ui_font(600))
		var add_n: StyleBoxFlat = UiTheme.glow_box(Color(UiTheme.PANEL_SOLID, 0.62), Color(UiTheme.GOLD_SOFT, 0.7), Color(0, 0, 0, 0.18), 3, 1, 8, 6)
		add_n.content_margin_top = 26
		add.add_theme_stylebox_override("normal", add_n)
		var add_h: StyleBoxFlat = UiTheme.glow_box(Color(UiTheme.BUTTON_HOVER, 0.95), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.22), 8, 1, 8, 6)
		add_h.content_margin_top = 26
		add.add_theme_stylebox_override("hover", add_h)
		var add_p: StyleBoxFlat = UiTheme.box(Color(UiTheme.EMERALD, 0.95), UiTheme.GOLD_BRIGHT, 2, 8, 6)
		add_p.content_margin_top = 26
		add.add_theme_stylebox_override("pressed", add_p)
		add.add_theme_color_override("font_color", UiTheme.GOLD_SOFT)
		add.add_theme_color_override("font_hover_color", UiTheme.GOLD_BRIGHT)
		add.pressed.connect(func(): _on_empty_clicked(i))
		holder.add_child(add)
		var plus := Glyph.new("plus", 20.0, UiTheme.GOLD_SOFT)
		plus.position = Vector2(CARD.x * 0.5 - 10.0, 14.0)
		add.add_child(plus)
		var nm := UiTheme.label("", 16, UiTheme.CREAM)
		nm.add_theme_font_override("font", UiTheme.ui_font(500))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.clip_text = true
		nm.custom_minimum_size.x = CARD.x
		v.add_child(nm)
		var ctrl := HBoxContainer.new()
		ctrl.add_theme_constant_override("separation", 2)
		ctrl.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(ctrl)
		var lock_btn := _small(ctrl, tr("Lock"), Callable(), tr("Keep this opponent when the others are rerolled"), 26)
		lock_btn.toggle_mode = true
		lock_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lock_btn.add_theme_font_size_override("font_size", 15)
		lock_btn.toggled.connect(func(on: bool): _on_lock(i, on))
		var swap_btn := _small(ctrl, tr("Swap"), func(): swap_seat(i), tr("Replace only this opponent with someone new"), 26)
		swap_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		swap_btn.add_theme_font_size_override("font_size", 15)
		_cards.append({"box": p, "pic": pic, "name": nm, "add": add, "lock": lock_btn, "swap": swap_btn, "plus": plus})
	_ensure_slots()
	_refresh()

func _small(parent: Control, text: String, cb: Callable, tip := "", h := 30.0) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_size_override("font_size", 15)
	b.custom_minimum_size = Vector2(0, h)
	if cb.is_valid():
		b.pressed.connect(cb)
	UiTheme.ghost_button(b)
	# smalle binnenmarge: "Locked" en "Swap" passen naast elkaar in een kaart van 106 px
	for st in ["normal", "hover", "pressed"]:
		if b.has_theme_stylebox_override(st):
			var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
			sb.content_margin_left = 3
			sb.content_margin_right = 3
			sb.content_margin_top = 2
			sb.content_margin_bottom = 2
			b.add_theme_stylebox_override(st, sb)
	parent.add_child(b)
	return b

func _card_style(active_lock: bool) -> StyleBoxFlat:
	var sb := UiTheme.glow_box(Color(UiTheme.INK, 0.92), UiTheme.GOLD_BRIGHT if active_lock else Color(UiTheme.GOLD_DIM, 0.75), Color(0, 0, 0, 0.35), 6, 1, 10, 3)
	sb.content_margin_left = 2
	sb.content_margin_right = 2
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	return sb

func _on_empty_clicked(i: int) -> void:
	if i >= reserved_from or i >= Lineup.MAX:
		return
	count_requested.emit(mini(i + 1, Lineup.MAX))

func _on_lock(i: int, on: bool) -> void:
	if i >= 0 and i < locked.size():
		locked[i] = on
	_refresh()
	lineup_changed.emit()

## Nieuwe tegenstanders voor elke stoel die niet vaststaat; vaste stoelen houden naam en plek (VT-099).
func reshuffle() -> void:
	var before := names.duplicate()
	names = reshuffle_names(names, _n, locked)
	_remember(before)
	_refresh()
	lineup_changed.emit()

## Eén stoel vervangen door een andere tegenstander (los van de rest).
func swap_seat(i: int) -> void:
	if i < 0 or i >= _n or i >= names.size() or (i < locked.size() and locked[i]):
		return
	var before := names.duplicate()
	var pool := Lineup.pick(names)
	for cand in pool:
		if not names.has(cand):
			names[i] = cand
			break
	_remember(before)
	_refresh()
	lineup_changed.emit()

## Laatst gekozen opstelling terugzetten.
func restore() -> void:
	if _prev.is_empty():
		return
	names = _prev.duplicate()
	_prev = []
	_refresh()
	lineup_changed.emit()

func can_restore() -> bool:
	return not _prev.is_empty()

func _remember(before: Array) -> void:
	if before != names:
		_prev = before
	if _top_restore != null:
		_top_restore.visible = not _prev.is_empty()

## Zuivere hulpfunctie (testbaar): nieuwe namen voor niet-vaste stoelen, vaste stoelen blijven staan.
static func reshuffle_names(current: Array, count: int, p_locked: Array) -> Array:
	var keep := {}
	var used := {}
	for i in Lineup.MAX:
		var is_locked: bool = i < p_locked.size() and bool(p_locked[i])
		if i < count and is_locked and i < current.size() and str(current[i]) != "":
			keep[i] = str(current[i])
			used[str(current[i])] = true
	var pool := Lineup.pick(current)
	var out: Array = []
	for i in Lineup.MAX:
		if keep.has(i):
			out.append(keep[i])
			continue
		var pick := ""
		for cand in pool:
			if not used.has(str(cand)):
				pick = str(cand)
				break
		if pick == "":
			for cand in Lineup.pick(used.keys()):
				if not used.has(str(cand)):
					pick = str(cand)
					break
		out.append(pick)
		if pick != "":
			used[pick] = true
	return out

## Het menu gaat open: kan de speler intussen een andere look hebben? Dan mag die niet ook als bot aan tafel.
func reopen() -> void:
	_ensure_slots()
	var ok := Lineup.pick()
	names = Lineup.seat_names(names, ok, Lineup.MAX)
	_refresh()
	lineup_changed.emit()

func set_count(n: int) -> void:
	_n = clampi(n, 1, Lineup.MAX)
	_ensure_slots()
	_refresh()
	lineup_changed.emit()

func set_locked(i: int, on: bool) -> void:
	if i >= 0 and i < locked.size():
		locked[i] = on
	_refresh()
	lineup_changed.emit()

## Lege plaatsen blijven als lege stoel staan, zodat het paneel niet verspringt met de schuif.
func _refresh() -> void:
	if _top_restore != null:
		_top_restore.visible = not _prev.is_empty()
	for i in _cards.size():
		var c: Dictionary = _cards[i]
		var on: bool = i < _n and i < names.size()
		var add: Button = c["add"]
		var reserved: bool = i >= reserved_from
		add.visible = not on
		add.disabled = reserved
		add.text = tr(LAN_TEXT) if reserved else tr(EMPTY_TEXT)
		add.tooltip_text = tr("Reserved for a player on your local network") if reserved else tr("Add one opponent and move the bot slider")
		add.mouse_filter = Control.MOUSE_FILTER_IGNORE if reserved else Control.MOUSE_FILTER_STOP
		if c.has("plus"):
			c["plus"].visible = not on and not reserved
			c["plus"].modulate = Color(1, 1, 1, 0.35) if reserved else Color(1, 1, 1, 1)
		c["pic"].visible = on
		c["name"].visible = on
		c["lock"].visible = on
		c["swap"].visible = on
		if on:
			c["name"].text = str(names[i])
			c["pic"].texture = Lineup.portrait(str(names[i]))
			var is_locked: bool = i < locked.size() and bool(locked[i])
			c["lock"].set_pressed_no_signal(is_locked)
			c["lock"].text = tr("Locked") if is_locked else tr("Lock")
			c["swap"].disabled = is_locked
			c["swap"].tooltip_text = tr("Unlock this opponent first") if is_locked else tr("Replace only this opponent with someone new")
			c["box"].add_theme_stylebox_override("panel", _card_style(is_locked))
			c["box"].modulate.a = 1.0
		else:
			c["name"].text = ""
			c["pic"].texture = null
			c["box"].add_theme_stylebox_override("panel", _card_style(false))
			c["box"].modulate.a = 0.72 if not reserved else 0.6
