extends Control
## Het personage in het hoofdmenu: het actieve personage levend in 3D op het dek (MenuFigure) en rechtsonder zijn naam en
## fichebalans, met wisselen, nieuw, hernoemen, verwijderen, "Choose Character" en "Character Creator".
## main.gd hoeft alleen setup(backdrop), het signaal edit en show()/hide() te kennen.

signal edit(presets: bool)        # true = Choose Character, false = Character Creator

const UiTheme = preload("res://game/ui_theme.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Roster = preload("res://game/store/roster.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const BankNote = preload("res://game/store/bank_note.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const MenuFigure = preload("res://game/menu_figure.gd")
const NetSession = preload("res://net/net_session.gd")

## Sinds rec-ui (B39): smalle kaart rechtsonder, vrij van het personage en boven de versietekst.
const CARD_W := 296.0

var figure                        # MenuFigure, of null zonder 3D
var _roster
var _opened := false               # avatarscherm is open geweest
var _hold := false
var _card: PanelContainer
var _main: Control
var _name: Label
var _chips: Label
var _free: Button
var _tabs: HBoxContainer
var _new: Button
var _delete: Button
var _prev: Button
var _next: Button
var _name_row: Control
var _rename_row: Control
var _edit: LineEdit
var _confirm: Control
var _confirm_text: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if NetSession.current == null:
		Bankroll.leave()             # vangnet: terug in het menu zit niemand meer aan een eigen tafel
	_roster = Roster.current()
	_roster.changed.connect(refresh)
	_build()
	resized.connect(_place)
	visibility_changed.connect(_on_visible)
	refresh()

## backdrop: MenuBackdrop, of null (headless): dan alleen de kaart. screen: AvatarScreen.
func setup(backdrop, screen) -> void:
	if backdrop != null:
		figure = MenuFigure.new()
		# het avatarscherm maakt na de eerste keer openen nog even portretten, ook als de speler al terug is
		figure.elsewhere = func() -> bool: return _opened and DisplayServer.get_name() != "headless" and screen._portraits.size() < App.presets().size()
		figure.setup(backdrop)
		figure.hold = _hold
		refresh()

func _on_visible() -> void:
	if is_visible_in_tree():
		_close_extra()
		hold(false)
		refresh()

## Geen nieuw personage meer bouwen: het menu gaat naar iets anders. Vanzelf voorbij als het menu weer te zien is.
func hold(on := true) -> void:
	_hold = on
	if figure != null:
		figure.hold = on

## De 3D van het menu (het personage op het dek) alleen tonen als het hoofdmenu zelf in beeld is: achter New Session,
## Settings of het LAN-scherm staat anders een halve figuur achter het glas.
func show_figure(on: bool) -> void:
	if figure != null:
		figure.visible = on

## Het avatarscherm gaat zelf personages bouwen.
func opened() -> void:
	_opened = true

# ------------------------------------------------------------------ opbouw

func _build() -> void:
	_card = PanelContainer.new()
	_card.name = "CharacterCard"
	_card.custom_minimum_size.x = CARD_W
	add_child(_card)
	var stack := VBoxContainer.new()
	_card.add_child(stack)
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 6)
	stack.add_child(_main)
	# naam met pijlen
	_name_row = HBoxContainer.new()
	_main.add_child(_name_row)
	_prev = _small(_name_row, "<", func(): _step(-1), tr("Previous character"))
	_name = UiTheme.heading("", 32, UiTheme.GOLD_BRIGHT)
	_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_name.clip_text = true
	_name.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_name_row.add_child(_name)
	_next = _small(_name_row, ">", func(): _step(1), tr("Next character"))
	_rename_row = HBoxContainer.new()
	_rename_row.add_theme_constant_override("separation", 8)
	_rename_row.visible = false
	_main.add_child(_rename_row)
	_edit = LineEdit.new()
	_edit.max_length = App.MAX_NAME
	_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_edit.text_submitted.connect(func(_t): _rename())
	_rename_row.add_child(_edit)
	_small(_rename_row, tr("Save"), _rename)
	_small(_rename_row, tr("Cancel"), _close_extra)
	_chips = UiTheme.label("", 23, UiTheme.CREAM)
	_chips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_main.add_child(_chips)
	_free = BankNote.free_button()
	_main.add_child(_free)
	# alle personages naast elkaar: een klik is wisselen
	_tabs = HBoxContainer.new()
	_tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	_tabs.add_theme_constant_override("separation", 4)
	_main.add_child(_tabs)
	# Choose Character en Character Creator staan in het hoofdmenu zelf; hier alleen wat met dit personage te maken heeft.
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 8)
	_main.add_child(r2)
	_new = _wide(r2, tr("New Character"), _create, 15, 32)
	_wide(r2, tr("Rename"), _open_rename, 15, 32)
	_delete = _wide(r2, tr("Delete"), _ask_delete, 15, 32)
	# verwijderen bevestigen
	_confirm = VBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 14)
	_confirm.visible = false
	stack.add_child(_confirm)
	_confirm_text = UiTheme.label("", 18)
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm.add_child(_confirm_text)
	var r3 := HBoxContainer.new()
	r3.add_theme_constant_override("separation", 8)
	_confirm.add_child(r3)
	_wide(r3, tr("Keep"), _close_extra)
	var del := _wide(r3, tr("Delete"), _do_delete)
	UiTheme.tint_button(del, UiTheme.DANGER, UiTheme.DANGER_HOVER, Color(0.75, 0.3, 0.28))

func _small(parent: Control, text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 18)
	b.custom_minimum_size = Vector2(44, 38)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _wide(parent: Control, text: String, cb: Callable, font := 18, h := 40) -> Button:
	var b := _small(parent, text, cb)
	b.add_theme_font_size_override("font_size", font)
	b.custom_minimum_size.y = h
	b.custom_minimum_size.x = 0
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for st in ["normal", "hover", "pressed"]:
		var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
		sb.content_margin_left = 6
		sb.content_margin_right = 6
		b.add_theme_stylebox_override(st, sb)
	return b

## Rechtsonder in het 16:9-vlak, tegen de rechterrand (B39): het personage staat rechts van het midden en
## blijft zo vrij; de kaart eindigt boven de versietekst.
func _place() -> void:
	var r := UiTheme.safe_rect(size)
	var s := _card.get_combined_minimum_size()
	_card.size = s
	_card.position = Vector2(r.position.x + r.size.x - s.x - 12.0, r.end.y - s.y - 46.0)

# ------------------------------------------------------------------ tonen

func refresh() -> void:
	if _card == null or not is_visible_in_tree():
		return
	var id: String = _roster.active_id()
	var look = AvatarStore.load_current()
	_name.text = look.name
	var have: int = _roster.chips(id)
	var away: int = _roster.at_table(id)
	_free.visible = Roster.counts() and _roster.broke(id)
	if away > 0:
		_chips.text = tr("%s chips, %s at a table") % [ChipStack.format_amount(have), ChipStack.format_amount(away)]
	else:
		_chips.text = tr("%s chips") % ChipStack.format_amount(have)
	if _roster.unsaved():
		_chips.text += "\n" + tr("Not saved yet, trying again...")
	var list: Array = _roster.ids()
	_prev.visible = list.size() > 1
	_next.visible = list.size() > 1
	_new.disabled = list.size() >= Roster.MAX
	_new.tooltip_text = tr("You can have up to %d characters") % Roster.MAX if _new.disabled else ""
	_delete.disabled = not _roster.can_remove(id)
	_delete.tooltip_text = tr("You always keep at least one character") if list.size() == 1 else ""
	_tabs.visible = list.size() > 1
	for c in _tabs.get_children():
		_tabs.remove_child(c)
		c.queue_free()
	for cid in list:
		var who: String = _roster.name_of(cid)
		var b := _small(_tabs, who.left(1).to_upper(), func(): _pick(cid),
			"%s\n%s" % [who, tr("%s chips") % ChipStack.format_amount(_roster.chips(cid))])
		b.toggle_mode = true
		b.set_pressed_no_signal(cid == id)
		b.custom_minimum_size = Vector2(32, 30)
		b.add_theme_font_size_override("font_size", 16)
		for st in ["normal", "hover", "pressed", "hover_pressed"]:
			var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
			sb.content_margin_left = 4
			sb.content_margin_right = 4
			b.add_theme_stylebox_override(st, sb)
	if figure != null:
		figure.show_look(look)
	_place.call_deferred()

func _step(d: int) -> void:
	var list: Array = _roster.ids()
	_pick(list[posmod(list.find(_roster.active_id()) + d, list.size())])

func _pick(id: String) -> void:
	_close_extra()
	if not _roster.select(id) or id == "":
		return
	refresh()                        # ook als hij al actief was (stand van de knoppen)

# ------------------------------------------------------------------ nieuw, hernoemen, verwijderen

## Nieuw personage: staat er meteen (een gezicht dat nog niet in gebruik is); daarna kiest de speler zijn uiterlijk.
func _create() -> void:
	_close_extra()
	hold()                           # het avatarscherm gaat toch meteen open
	if _roster.create() != "":
		edit.emit(true)
	else:
		hold(false)

## Voor het profielvak in het hoofdmenu: nieuw personage en meteen de creator in.
func create_new() -> void:
	_create()

func _open_rename() -> void:
	_close_extra()
	_edit.text = _name.text
	_name_row.visible = false
	_rename_row.visible = true
	_edit.grab_focus()
	_edit.select_all()
	_place.call_deferred()

func _rename() -> void:
	if _roster.rename(_roster.active_id(), _edit.text):
		_close_extra()

func _ask_delete() -> void:
	_close_extra()
	if not _roster.can_remove(_roster.active_id()):
		return
	var n: int = _roster.chips()
	_confirm_text.text = (tr("Delete %s?") % _name.text) + "\n" + (tr("This also removes the %s chips.\nIt cannot be undone.") % ChipStack.format_amount(n) if n > 0 else tr("It cannot be undone."))
	_main.visible = false
	_confirm.visible = true
	_place.call_deferred()

func _do_delete() -> void:
	_roster.remove(_roster.active_id())
	_close_extra()

func _close_extra() -> void:
	_main.visible = true
	_confirm.visible = false
	_name_row.visible = true
	_rename_row.visible = false
	_place.call_deferred()
