extends Control
## Alle personages van de speler bij elkaar: elk met een eigen fichebalans. Vanuit het hoofdmenu (Choose Character).
## Kiezen (wisselen), aanpassen in de creator, hernoemen, verwijderen of een nieuw personage maken.
## Zelfde glas en knoppen als de rest van de menu's (game/ui_theme.gd). main.gd kent alleen setup(), open(), back en edit.

signal back
## Het gekozen personage is al actief in de roster: open de creator (true) of de basiskeuze (false).
signal edit(creator: bool)

const UiTheme = preload("res://game/ui_theme.gd")
const Roster = preload("res://game/store/roster.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")

const ROW_H := 66.0
const LIST_MAX_H := 372.0

var _panel: PanelContainer
var _list: VBoxContainer
var _scroll: ScrollContainer
var _empty: Label
var _new_btn: Button
var _creator_btn: Button
var _confirm: VBoxContainer
var _confirm_text: Label
var _confirm_del: Button
var _del_id := ""
var _renaming := ""             # id van het personage dat hernoemd wordt, "" = geen
var _rename_edit: LineEdit
var _rows := {}                 # id -> HBoxContainer
var _roster

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_roster = Roster.current()
	_roster.changed.connect(refresh)
	visibility_changed.connect(_on_visibility)
	_build()
	refresh()

func _on_visibility() -> void:
	if is_inside_tree():
		get_viewport().disable_3d = is_visible_in_tree()

func _exit_tree() -> void:
	get_viewport().disable_3d = false

## Bij openen: opnieuw opbouwen (personages en balansen kunnen intussen veranderd zijn).
func open() -> void:
	_renaming = ""
	_close_confirm()
	refresh()

# ------------------------------------------------------------------ opbouw

func _build() -> void:
	var shade := ColorRect.new()
	shade.color = Color(0.004, 0.014, 0.011, 0.78)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	var col := VBoxContainer.new()
	col.set_anchors_preset(Control.PRESET_CENTER)
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.add_theme_constant_override("separation", 12)
	add_child(col)
	var over := UiTheme.overline(tr("Your characters"), 13, UiTheme.GOLD_SOFT)
	over.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(over)
	var title := UiTheme.heading(tr("Choose Character"), 46, UiTheme.GOLD, 700)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(title)
	_panel = PanelContainer.new()
	_panel.add_theme_stylebox_override("panel", UiTheme.glass_panel(0.95, 18))
	col.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)
	var hint := UiTheme.label(tr("Every character has their own chips. Pick who sits down at the table."), 15, UiTheme.TEXT_DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.custom_minimum_size = Vector2(760, 0)
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	_scroll.add_child(_list)
	_empty = UiTheme.label("", 17, UiTheme.TEXT_DIM)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_empty)
	# bevestiging bij verwijderen
	_confirm = VBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 14)
	_confirm.visible = false
	box.add_child(_confirm)
	_confirm_text = UiTheme.label("", 18)
	_confirm_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_confirm_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_confirm.add_child(_confirm_text)
	var cr := HBoxContainer.new()
	cr.add_theme_constant_override("separation", 10)
	cr.alignment = BoxContainer.ALIGNMENT_CENTER
	_confirm.add_child(cr)
	var keep := _button(cr, tr("Keep"), func(): _close_confirm(), 200.0, 46.0, 18)
	UiTheme.ghost_button(keep)
	_confirm_del = _button(cr, tr("Delete"), _do_delete, 200.0, 46.0, 18)
	UiTheme.tint_button(_confirm_del, UiTheme.DANGER, UiTheme.DANGER_HOVER, Color(0.75, 0.3, 0.28))
	# knoppen onder het paneel
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_child(bar)
	_new_btn = _button(bar, tr("New Character"), _create, 190.0, 46.0, 17)
	UiTheme.ghost_button(_new_btn)
	_creator_btn = _button(bar, tr("Character Creator"), _customize_active, 190.0, 46.0, 17)
	UiTheme.ghost_button(_creator_btn)
	var back_btn := _button(bar, tr("Back"), func(): back.emit(), 190.0, 46.0, 17)
	UiTheme.ghost_button(back_btn)

func _button(parent: Control, text: String, cb: Callable, w := 0.0, h := 40.0, fsize := 16) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", fsize)
	b.custom_minimum_size = Vector2(w, h)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

# ------------------------------------------------------------------ lijst

func refresh() -> void:
	if _list == null or not is_visible_in_tree():
		return
	var ids: Array = _roster.ids()
	var active: String = _roster.active_id()
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	_rows.clear()
	_empty.visible = ids.is_empty()
	_empty.text = tr("No characters yet. Make one.") if ids.is_empty() else ""
	var n := 0
	for id in ids:
		if id == _renaming:
			_list.add_child(_rename_row(id))
		else:
			_list.add_child(_row(id, id == active))
		n += 1
	_new_btn.disabled = n >= Roster.MAX
	_new_btn.tooltip_text = tr("You can have up to %d characters") % Roster.MAX if _new_btn.disabled else ""
	_scroll.visible = not ids.is_empty()
	var h := minf(LIST_MAX_H, maxf(ROW_H, n * (ROW_H + 8.0)))
	_scroll.custom_minimum_size.y = h

## Eén regel: beginletter, naam, fiches en wat knoppen. Het actieve personage staat er verlicht bij.
func _row(id: String, active: bool) -> Control:
	var look = _roster.look(id)
	var p := PanelContainer.new()
	var border := UiTheme.GOLD if active else Color(UiTheme.GOLD_DIM, 0.55)
	var bg := Color(UiTheme.EMERALD, 0.22) if active else Color(UiTheme.PANEL_SOLID, 0.85)
	p.add_theme_stylebox_override("panel", UiTheme.box(bg, border, 1, 12, 10))
	p.custom_minimum_size.y = ROW_H
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(h)
	# beginletter in een rond schild
	var badge := PanelContainer.new()
	badge.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.EMERALD, 0.5), border, 1, 22, 0))
	badge.custom_minimum_size = Vector2(44, 44)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(badge)
	var ch := UiTheme.heading(String(look.name).left(1).to_upper(), 22, UiTheme.GOLD_BRIGHT, 700)
	ch.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ch.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(ch)
	h.add_child(badge)
	# naam en stand
	var tv := VBoxContainer.new()
	tv.add_theme_constant_override("separation", -2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(tv)
	var nm := UiTheme.heading(look.name, 26, UiTheme.GOLD_BRIGHT if active else UiTheme.CREAM, 600)
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	tv.add_child(nm)
	tv.add_child(_standing(id))
	# knoppen
	var bp := HBoxContainer.new()
	bp.add_theme_constant_override("separation", 6)
	bp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(bp)
	if active:
		var cur := _button(bp, tr("Selected"), func(): pass, 104.0, 36.0, 15)
		cur.disabled = true
		UiTheme.primary_button(cur)
	else:
		var pick := _button(bp, tr("Select"), _pick.bind(id), 104.0, 36.0, 15)
		UiTheme.primary_button(pick)
	var ed := _button(bp, tr("Customize"), _customize.bind(id), 112.0, 36.0, 15)
	UiTheme.ghost_button(ed)
	var rn := _button(bp, tr("Rename"), _open_rename.bind(id), 92.0, 36.0, 15)
	UiTheme.ghost_button(rn)
	var dl := _button(bp, tr("Delete"), _ask_delete.bind(id), 88.0, 36.0, 15)
	UiTheme.ghost_button(dl)
	dl.disabled = not _roster.can_remove(id)
	dl.tooltip_text = tr("You always keep at least one character") if dl.disabled else ""
	_rows[id] = p
	return p

## De fichebalans en statistiek van dit personage; aan tafel staat erbij hoeveel er daar ligt.
func _standing(id: String) -> Label:
	var have: int = _roster.chips(id)
	var away: int = _roster.at_table(id)
	var txt := tr("%s chips") % ChipStack.format_amount(have)
	if away > 0:
		txt = tr("%s chips, %s at a table") % [ChipStack.format_amount(have), ChipStack.format_amount(away)]
	if _roster.broke(id):
		txt += "  -  " + tr("out of chips")
	var st: Dictionary = _roster.stats(id)
	if int(st.get("hands", 0)) > 0:
		txt += "  -  " + (tr("%d hands") % int(st.get("hands", 0)))
	var l := UiTheme.label(txt, 16, UiTheme.GOLD_BRIGHT if _roster.broke(id) else UiTheme.CREAM)
	l.clip_text = true
	return l

# ------------------------------------------------------------------ hernoemen

func _rename_row(id: String) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL_SOLID, 0.85), UiTheme.GOLD, 1, 12, 10))
	p.custom_minimum_size.y = ROW_H
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(h)
	_rename_edit = LineEdit.new()
	_rename_edit.max_length = AvatarAppearance.MAX_NAME
	_rename_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rename_edit.add_theme_font_size_override("font_size", 19)
	_rename_edit.text = _roster.name_of(id)
	_rename_edit.text_submitted.connect(func(_t): _do_rename(id))
	h.add_child(_rename_edit)
	var ok := _button(h, tr("Save"), _do_rename.bind(id), 110.0, 36.0, 15)
	UiTheme.primary_button(ok)
	var no := _button(h, tr("Cancel"), _close_extra, 110.0, 36.0, 15)
	UiTheme.ghost_button(no)
	_rename_edit.call_deferred("grab_focus")
	_rename_edit.call_deferred("select_all")
	return p

func _open_rename(id: String) -> void:
	_close_confirm()
	_renaming = id
	refresh()

func _do_rename(id: String) -> void:
	if _rename_edit == null:
		return
	_roster.rename(id, _rename_edit.text)
	_renaming = ""
	refresh()

func _close_extra() -> void:
	_renaming = ""
	_close_confirm()
	refresh()

# ------------------------------------------------------------------ verwijderen

func _ask_delete(id: String) -> void:
	_del_id = id
	_renaming = ""
	var n: int = _roster.chips(id)
	_confirm_text.text = (tr("Delete %s?") % _roster.name_of(id)) + "\n" + (tr("This also removes the %s chips.\nIt cannot be undone.") % ChipStack.format_amount(n) if n > 0 else tr("It cannot be undone."))
	_scroll.visible = false
	_empty.visible = false
	_confirm.visible = true
	refresh.call_deferred()

func _close_confirm() -> void:
	_del_id = ""
	if _confirm != null:
		_confirm.visible = false
	if _scroll != null:
		_scroll.visible = not _roster.ids().is_empty()

func _do_delete() -> void:
	var id := _del_id
	_close_confirm()
	if id != "":
		_roster.remove(id)
	refresh()

# ------------------------------------------------------------------ kiezen en aanpassen

func _pick(id: String) -> void:
	_roster.select(id)
	refresh()

## Dit personage wordt het actieve en gaat de creator in.
func _customize(id: String) -> void:
	if _roster.active_id() != id:
		_roster.select(id)
	edit.emit(true)

func _customize_active() -> void:
	edit.emit(true)

## Nieuw personage: staat er meteen (een basisgezicht dat nog niet in gebruik is); de speler kiest daarna het uiterlijk.
func _create() -> void:
	var id: String = _roster.create()
	if id == "":
		return
	edit.emit(false)
