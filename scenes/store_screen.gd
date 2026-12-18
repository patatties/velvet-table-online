extends Control
## De store (vanuit het hoofdmenu): items bekijken, passen, kopen en meteen gebruiken, en trucs oefenen.
## Alles komt uit ItemCatalog en Profile: een nieuw item verschijnt vanzelf. Regels staan in store_logic.gd, het personage
## in store_stage.gd, kopen en het wiel in store_dialog.gd, de rechterkolom in store_detail.gd.
##
## Passen gebeurt op een kopie (`trying`). Alleen "Wear" op een eigen item schrijft naar avatar.cfg, en dan alleen dat item.
##
## Voor andere pakketten: zet een paneel in goals_slot() (node "GoalsSlot") of wheel_slot() (node "WheelSlot"). Zodra er een
## Control in zit, verschijnt bovenin vanzelf een tab. Een paneel met `func open()` krijgt die aanroep als zijn tab opengaat.

const UiTheme = preload("res://game/ui_theme.gd")
const GameLog = preload("res://game/game_log.gd")
const Audio = preload("res://game/audio.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Profile = preload("res://game/store/profile.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const L = preload("store_logic.gd")
const Card = preload("store_card.gd")
const Icons = preload("store_icons.gd")
const Stage = preload("store_stage.gd")
const Detail = preload("store_detail.gd")
const Thumbs = preload("store_thumbs.gd")
const Dialog = preload("store_dialog.gd")

signal back

const TOP := 62.0                  # onder de bovenbalk
const EDGE := 12.0
const DETAIL_W := 320.0
const DEPT_W := 148.0
const CARD_W := 150.0
const KEY_PAUSE := 0.14            # met de pijlen doorlopen: pas passen als je even stilstaat
const FILTER_H := 34.0             # hoogte van de filterrij boven het schap (B51: vaste maat voor hele rijen)

var profile
var saved                          # het personage zoals opgeslagen
var trying                         # idem met wat je past; wordt nooit als geheel opgeslagen
var selected := ""                 # id van het gekozen item
var opts := {"dept": "all", "mine": false, "fits": false, "afford": false, "down": false}
var stage: Control
var detail: Control
var dialog: Control
var thumbs: Node
var cards: Array = []
var page := "shop"
var practising := ""               # truc die nu geoefend wordt

var _shop: Control
var _left: PanelContainer
var _depts: VBoxContainer
var _grid: GridContainer
var _scroll: ScrollContainer
var _empty: Label
var _balance: Label
var _pages := {}                   # pagina -> Control
var _tabs := {}                    # pagina -> Button
var _mine: Button
var _fits: Button
var _afford: Button
var _sort: Button
var _seat_toggle: Button
var _fit_panel: PanelContainer
var _fit_posture := "social"          # R2-108: zittende passtand (zithouding)
var _fit_seated := false
var _fit_strip: PanelContainer
var _fit_text: Label
var _toast: Label
var _toast_tween: Tween
var _preview_in := -1.0
var _fit_btns := {}                  # houding -> knoppen (voor de actieve stand)

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	resized.connect(_layout)
	visibility_changed.connect(func():
		if not is_visible_in_tree():
			close())
	set_process(false)

func _exit_tree() -> void:
	close()

# ------------------------------------------------------------------ open en dicht

func open() -> void:
	close()
	profile = Profile.current()
	profile.changed.connect(_refresh)
	saved = AvatarStore.load_current().duplicate_app()
	trying = saved.duplicate_app()
	selected = ""
	opts = {"dept": "all", "mine": false, "fits": false, "afford": false, "down": false}
	if stage == null:
		stage = Stage.new()
		add_child(stage)
		move_child(stage, 0)
		stage.move_done.connect(_on_move_done)
	get_viewport().disable_3d = true        # het jachtdek van het menu staat erachter en hoeft nu niet getekend
	stage.set_running(true)
	stage.fit_seated = _fit_seated
	if _fit_seated:
		stage.set_fit_posture(_fit_posture)
	stage.show_look(trying, _page_view())
	thumbs.open(saved)
	set_process(true)
	_mine.set_pressed_no_signal(false)
	_fits.set_pressed_no_signal(false)
	_afford.set_pressed_no_signal(false)
	if _seat_toggle != null:
		_seat_toggle.set_pressed_no_signal(_fit_seated)
	_sort.set_pressed_no_signal(false)
	_sort.text = tr("Low first")
	_sync_fit_buttons()
	_toast.visible = false
	show_page("shop")
	_layout()
	_fill()

func close() -> void:
	if profile == null:
		return
	profile.changed.disconnect(_refresh)
	profile = null
	practising = ""
	_preview_in = -1.0
	dialog.close()
	stage.set_running(false)
	thumbs.close()
	if is_inside_tree():
		get_viewport().disable_3d = false
	trying = null
	saved = null
	set_process(false)

func goals_slot() -> Control:
	return _pages["goals"]

func wheel_slot() -> Control:
	return _pages["wheel"]

func show_page(p: String) -> void:
	if not _pages.has(p) or (p != "shop" and _pages[p].get_child_count() == 0):
		p = "shop"
	var was := page
	page = p
	for k in _pages:
		_pages[k].visible = k == p
		_tabs[k].set_pressed_no_signal(k == p)
	if p != "shop":
		practising = ""
		for c in _pages[p].get_children():
			if c.has_method("open"):
				c.open()
	_sync_fit_buttons()
	_layout()
	if stage != null and trying != null and p != was:
		stage.stop()
		stage.show_look(trying, _page_view())
	if p == "shop" and p != was:
		_want_pics()

## Eigenschap van het paneel op de open pagina (StorePages), of `fallback`.
func _page_prop(prop: String, fallback):
	var c: Node = _pages[page].get_child(0) if page != "shop" and _pages[page].get_child_count() > 0 else null
	var v = c.get(prop) if c != null else null
	return v if v != null else fallback

## Camerastand bij de open pagina; terug op het schap die van het gekozen item.
func _page_view() -> String:
	if page != "shop":
		return _page_prop("view", "figure")
	if _fit_seated:
		return "fit"
	var it := Items.by_id(selected)
	return L.view_of(it) if not it.is_empty() else "figure"

## Beweging laten zien op het personage (wielbewerker); alleen kijken, telt niet als oefening.
func preview_move(e: int) -> void:
	if profile == null or stage == null:
		return
	practising = ""
	stage.play(e, maxi(1, profile.emote_level(e)))

# ------------------------------------------------------------------ opbouw

func _build() -> void:
	_shop = Control.new()
	_shop.name = "Shop"
	_shop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_shop)
	_shop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_pages["shop"] = _shop
	for p in [["goals", "GoalsSlot"], ["wheel", "WheelSlot"]]:
		var slot := MarginContainer.new()
		slot.name = p[1]
		for s in ["left", "right", "bottom"]:
			slot.add_theme_constant_override("margin_" + s, int(EDGE))
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot.visible = false
		add_child(slot)
		slot.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		slot.offset_top = TOP
		_pages[p[0]] = slot
	_build_top()
	_build_left()
	detail = Detail.new()
	detail.screen = self
	_shop.add_child(detail)
	_build_strips()
	thumbs = Thumbs.new()
	thumbs.made.connect(func(id):
		var i := index_of(id)
		if i >= 0:
			cards[i].refresh_pic()
			if id == selected:
				_reveal.call_deferred())      # R2-106: ook als het plaatje later binnenkomt blijft de gekozen tegel heel in beeld
	add_child(thumbs)
	dialog = Dialog.new()
	dialog.screen = self
	add_child(dialog)
	for p in ["goals", "wheel"]:
		_pages[p].child_order_changed.connect(_update_tabs)
	_update_tabs()

static func panel_box() -> StyleBoxFlat:
	return UiTheme.glow_box(Color(UiTheme.PANEL, 0.92), Color(UiTheme.GOLD_DIM, 0.85), Color(0, 0, 0, 0.4), 8, 1, 10, 12)

## Lage knop zonder toetsenbordfocus: de pijlen horen bij het schap.
static func small(b: Button, px := 16) -> Button:
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", px)
	for st in [["normal", UiTheme.INK, UiTheme.GOLD_DIM, 1], ["hover", UiTheme.BUTTON_HOVER, UiTheme.GOLD, 1], ["pressed", UiTheme.EMERALD, UiTheme.GOLD, 1],
			["hover_pressed", UiTheme.EMERALD_HOVER, UiTheme.GOLD_BRIGHT, 1], ["disabled", Color(0.045, 0.062, 0.056, 0.7), Color(0.22, 0.25, 0.22, 0.7), 1]]:
		b.add_theme_stylebox_override(st[0], UiTheme.box(st[1], st[2], st[3], 6, 9))
	return b

## Bovenbalk (B55): hoger en prominenter (Laurels-saldo groter), tabs van gelijke hoogte en duidelijke actieve tab.
func _build_top() -> void:
	var bar := PanelContainer.new()
	var sb := panel_box()
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	bar.add_theme_stylebox_override("panel", sb)
	add_child(bar)
	bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	bar.offset_left = EDGE
	bar.offset_right = -EDGE
	bar.offset_top = 8
	bar.offset_bottom = TOP - 8
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	bar.add_child(h)
	var bk := small(Button.new(), 17)
	bk.text = tr("Back")
	bk.custom_minimum_size = Vector2(84, 36)
	bk.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bk.pressed.connect(func(): back.emit())
	h.add_child(bk)
	var t := UiTheme.heading(tr("Store"), 30)
	t.custom_minimum_size.x = 96
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(t)
	for p in [["shop", tr("Browse")], ["goals", tr("Daily goals")], ["wheel", tr("Emote wheel")]]:
		var b := small(Button.new(), 16)
		b.text = p[1]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 36)          # alle tabs even hoog
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		b.add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
		b.add_theme_color_override("font_hover_pressed_color", UiTheme.GOLD_BRIGHT)
		b.add_theme_stylebox_override("pressed", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.96), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.25), 6, 2, 6, 5))
		b.add_theme_stylebox_override("hover_pressed", UiTheme.glow_box(Color(UiTheme.EMERALD_HOVER, 0.98), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 8, 2, 6, 5))
		var k: String = p[0]
		b.pressed.connect(func(): show_page(k))
		h.add_child(b)
		_tabs[k] = b
	# R2-108: zittende passtand aan/uit (rail, kaartpaar en fiches; drie zitstanden, kaartkijken en één korte inzet)
	_seat_toggle = small(Button.new(), 16)
	_seat_toggle.text = tr("Fit at table")
	_seat_toggle.tooltip_text = tr("Try clothes and accessories sitting at the table, with the rail, your cards and chips, the same way you wear them in a game.")
	_seat_toggle.toggle_mode = true
	_seat_toggle.custom_minimum_size = Vector2(0, 36)
	_seat_toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_seat_toggle.add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
	_seat_toggle.add_theme_color_override("font_hover_pressed_color", UiTheme.GOLD_BRIGHT)
	_seat_toggle.add_theme_stylebox_override("pressed", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.96), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.25), 6, 2, 6, 5))
	_seat_toggle.add_theme_stylebox_override("hover_pressed", UiTheme.glow_box(Color(UiTheme.EMERALD_HOVER, 0.98), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.3), 8, 2, 6, 5))
	_seat_toggle.toggled.connect(set_fit_seated)
	h.add_child(_seat_toggle)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(gap)
	h.add_child(Icons.new("laurel", 34, UiTheme.GOLD))
	_balance = UiTheme.label("", 27, UiTheme.GOLD_BRIGHT)
	_balance.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(_balance)
	var unit := UiTheme.label(tr("Laurels"), 19, UiTheme.GOLD_SOFT)      # voluit: dit zijn geen tafelfiches
	unit.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	unit.tooltip_text = tr("Laurels are for the store only. Your table chips are separate.")
	unit.mouse_filter = Control.MOUSE_FILTER_STOP
	h.add_child(unit)

## Een tab is er pas als er iets in zit; met alleen het schap zijn er geen tabs nodig.
func _update_tabs() -> void:
	if not is_inside_tree():              # het scherm wordt opgeruimd
		return
	var n := 0
	for p in ["goals", "wheel"]:
		var on: bool = _pages[p].get_child_count() > 0
		_tabs[p].visible = on
		n += 1 if on else 0
		if not on and page == p:
			show_page("shop")
	_tabs["shop"].visible = n > 0

func _build_left() -> void:
	_left = PanelContainer.new()
	_left.add_theme_stylebox_override("panel", panel_box())
	_shop.add_child(_left)
	_left.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	_left.add_child(h)
	# categoriekolom (B53): vaste rijhoogte, duidelijke actieve categorie en een eigen scrollbalk bij lange lijsten
	var dept_scroll := ScrollContainer.new()
	dept_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dept_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	dept_scroll.custom_minimum_size.x = DEPT_W + 12
	dept_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	h.add_child(dept_scroll)
	_depts = VBoxContainer.new()
	_depts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_depts.add_theme_constant_override("separation", 4)
	dept_scroll.add_child(_depts)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 8)
	h.add_child(v)
	var f := HBoxContainer.new()
	f.add_theme_constant_override("separation", 6)
	f.custom_minimum_size.y = FILTER_H
	v.add_child(f)
	_mine = _filter(f, tr("Mine"), tr("Only what you already have"), "mine")
	_fits = _filter(f, tr("Fits me"), tr("Only what your character can wear"), "fits")
	_afford = _filter(f, tr("Affordable"), tr("Only what you can pay for now with your Laurels"), "afford")
	# R2-104: sorteren als compacte schakelknop, zodat de filters "Mine / Fits me / Affordable" op één rij passen
	_sort = small(Button.new(), 16)
	_sort.text = tr("Low first")
	_sort.tooltip_text = tr("Price: low first. Press again for high first.")
	_sort.toggle_mode = true
	_sort.custom_minimum_size.y = FILTER_H
	_sort.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_sort.add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
	_sort.add_theme_color_override("font_hover_pressed_color", UiTheme.GOLD_BRIGHT)
	_sort.add_theme_stylebox_override("pressed", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.95), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.22), 5, 2, 6, 9))
	_sort.add_theme_stylebox_override("hover_pressed", UiTheme.glow_box(Color(UiTheme.EMERALD_HOVER, 0.98), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.28), 6, 2, 6, 9))
	_sort.toggled.connect(func(on: bool):
		set_option("down", on)
		_sort.text = tr("High first") if on else tr("Low first"))
	f.add_child(_sort)
	_build_fit_controls(v)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.size_flags_vertical = Control.SIZE_FILL
	_scroll.clip_contents = true
	v.add_child(_scroll)
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v): _want_pics())
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_right", 10)
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(pad)
	_grid = GridContainer.new()
	_grid.add_theme_constant_override("h_separation", 8)
	_grid.add_theme_constant_override("v_separation", 8)
	pad.add_child(_grid)
	_empty = UiTheme.label("", 16, Color(UiTheme.CREAM, 0.85))
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.visible = false
	v.add_child(_empty)

func _filter(p: Control, caption: String, tip: String, opt: String) -> Button:
	var b := small(Button.new(), 16)
	b.text = caption
	b.tooltip_text = tip
	b.toggle_mode = true
	b.custom_minimum_size.y = FILTER_H
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
	b.add_theme_color_override("font_hover_pressed_color", UiTheme.GOLD_BRIGHT)
	b.add_theme_stylebox_override("pressed", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.95), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.22), 5, 2, 6, 9))
	b.add_theme_stylebox_override("hover_pressed", UiTheme.glow_box(Color(UiTheme.EMERALD_HOVER, 0.98), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.28), 6, 2, 6, 9))
	b.toggled.connect(func(on): set_option(opt, on))
	p.add_child(b)
	return b

## R2-108: knoppen voor de zittende passtand (drie zitstanden, kaartkijken, korte inzet), boven het schap.
func _build_fit_controls(parent: Control) -> void:
	_fit_panel = PanelContainer.new()
	_fit_panel.name = "FitControls"
	var sb := UiTheme.box(Color(UiTheme.PANEL_SOLID, 0.8), Color(UiTheme.GOLD_DIM, 0.65), 1, 8, 8)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	_fit_panel.add_theme_stylebox_override("panel", sb)
	_fit_panel.visible = false
	parent.add_child(_fit_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	_fit_panel.add_child(v)
	var r1 := HBoxContainer.new()
	r1.add_theme_constant_override("separation", 4)
	v.add_child(r1)
	for row in [[tr("Reclining"), "recline", tr("Reclining")], [tr("One arm"), "social", tr("One arm on the table")], [tr("Attentive"), "attentive", tr("Attentive")]]:
		var b := small(Button.new(), 15)
		b.text = row[0]
		b.tooltip_text = row[2]
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(0, 30)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
		b.add_theme_color_override("font_hover_pressed_color", UiTheme.GOLD_BRIGHT)
		b.add_theme_stylebox_override("pressed", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.95), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.22), 5, 2, 6, 6))
		b.add_theme_stylebox_override("hover_pressed", UiTheme.glow_box(Color(UiTheme.EMERALD_HOVER, 0.98), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.28), 6, 2, 6, 6))
		var pid: String = row[1]
		b.pressed.connect(func(): set_fit_posture(pid))
		r1.add_child(b)
		if not _fit_btns.has(pid):
			_fit_btns[pid] = []
		_fit_btns[pid].append(b)
	var r2 := HBoxContainer.new()
	r2.add_theme_constant_override("separation", 4)
	v.add_child(r2)
	var peek := small(Button.new(), 15)
	peek.text = tr("Look at cards")
	peek.tooltip_text = tr("Pick up the corner of your cards and look, just like at the table.")
	peek.custom_minimum_size = Vector2(0, 30)
	peek.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	peek.clip_text = true
	peek.pressed.connect(func(): stage.peek_cards())
	r2.add_child(peek)
	var bet := small(Button.new(), 15)
	bet.text = tr("Place a bet")
	bet.tooltip_text = tr("Make one short betting move with the clothes you are trying on.")
	bet.custom_minimum_size = Vector2(0, 30)
	bet.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bet.clip_text = true
	bet.pressed.connect(func(): stage.bet_once())
	r2.add_child(bet)
	_sync_fit_buttons()

func _sync_fit_buttons() -> void:
	if _fit_panel == null:
		return
	for pid in _fit_btns:
		for b in _fit_btns[pid]:
			b.set_pressed_no_signal(String(pid) == _fit_posture)
	_fit_panel.visible = _fit_seated and page == "shop"

## R2-108: zittende passtand aan of uit (rail, kaartpaar, fiches en het echte personage in de gekozen kleding).
func set_fit_seated(on: bool) -> void:
	_fit_seated = on
	if _seat_toggle != null:
		_seat_toggle.set_pressed_no_signal(on)
	if stage != null:
		stage.fit_seated = on
		stage.set_fit_posture(_fit_posture)
		if profile != null and trying != null:
			stage.show_look(trying, _page_view())
	_sync_fit_buttons()
	_layout()

func set_fit_posture(pid: String) -> void:
	_fit_posture = pid
	if stage != null:
		stage.set_fit_posture(pid)
	_sync_fit_buttons()

func _build_strips() -> void:
	# boven het personage: wat je past. Onder: melding.
	_fit_strip = PanelContainer.new()
	_fit_strip.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL, 0.85), Color(UiTheme.GOLD_DIM, 0.7), 1, 8, 10))
	_shop.add_child(_fit_strip)
	var v := HBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	_fit_strip.add_child(v)
	_fit_text = UiTheme.label("", 16)
	_fit_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_fit_text.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	v.add_child(_fit_text)
	var b := small(Button.new(), 16)
	b.text = tr("Back to my look")
	b.pressed.connect(undo_fitting)
	v.add_child(b)
	_toast = UiTheme.label("", 17, UiTheme.GOLD_BRIGHT)
	_toast.add_theme_stylebox_override("normal", UiTheme.box(Color(UiTheme.PANEL, 0.94), UiTheme.GOLD_DIM, 1, 8, 14))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.visible = false
	_shop.add_child(_toast)

func _layout() -> void:
	if detail == null:
		return
	var cols := 2 if size.x < 1150.0 else (3 if size.x < 2200.0 else 4)
	_grid.columns = cols
	var lw := 48.0 + DEPT_W + cols * CARD_W + (cols - 1) * 8 + 20.0
	_left.offset_left = EDGE
	_left.offset_right = EDGE + lw
	_left.offset_top = TOP
	_left.offset_bottom = -EDGE
	# Schap (B51): de zichtbare hoogte is precies een heel aantal rijen (geen halve rij onderaan);
	# de rest scrollt met de zichtbare scrollbalk. In de zittende passtand komen de passtandknoppen erboven.
	var extra := 0.0
	if _fit_panel != null and _fit_panel.visible:
		extra = _fit_panel.get_combined_minimum_size().y + 8.0
	var avail_h := size.y - TOP - EDGE - 14.0 - FILTER_H - 8.0 - extra
	var row_h := Card.H + 8.0
	var rows := maxi(1, int(floor((avail_h + 8.0) / row_h)))
	_scroll.custom_minimum_size.y = rows * row_h - 8.0
	detail.position = Vector2(size.x - EDGE - DETAIL_W, TOP)
	detail.fit(DETAIL_W, size.y - TOP - EDGE, TOP)
	var free := Rect2(EDGE + lw, TOP, size.x - lw - DETAIL_W - EDGE * 2, size.y - TOP - EDGE)
	if stage != null:
		stage.free_area = free
		if page != "shop":                      # tabblad met een paneel links
			var left: float = EDGE * 2 + _page_prop("panel_w", 0.0)
			stage.free_area = Rect2(left, TOP, size.x - left, size.y - TOP - EDGE)
	var w := minf(free.size.x - 16, 400)
	_fit_strip.position = Vector2(free.get_center().x - w * 0.5, TOP)
	_fit_strip.size = Vector2(w, 0)
	_toast.position = Vector2(free.get_center().x - w * 0.5, size.y - 84)
	_toast.size = Vector2(w, 62)

# ------------------------------------------------------------------ schap

func set_option(opt: String, v) -> void:
	opts[opt] = v
	_fill()

func _fill() -> void:
	if profile == null:
		return
	for c in _depts.get_children():
		_depts.remove_child(c)
		c.queue_free()
	_mine.set_pressed_no_signal(opts.get("mine", false))
	_fits.set_pressed_no_signal(opts.get("fits", false))
	_afford.set_pressed_no_signal(opts.get("afford", false))
	_sort.set_pressed_no_signal(opts.get("down", false))
	_sort.text = tr("High first") if opts.get("down", false) else tr("Low first")
	for d in L.departments(Items.ITEMS):
		var b := small(Button.new(), 16)
		b.text = tr(d["desc"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.custom_minimum_size.y = 34                 # gelijke rijhoogte (B53)
		b.clip_text = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.set_pressed_no_signal(opts["dept"] == d["id"])
		# actieve categorie: smaragd met dubbele gouden rand en lichte tekst (duidelijker dan alleen een tint)
		b.add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
		b.add_theme_color_override("font_hover_pressed_color", UiTheme.GOLD_BRIGHT)
		b.add_theme_stylebox_override("pressed", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.96), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.22), 5, 2, 6, 7))
		b.add_theme_stylebox_override("hover_pressed", UiTheme.glow_box(Color(UiTheme.EMERALD_HOVER, 0.98), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.28), 6, 2, 6, 7))
		var id: String = d["id"]
		b.pressed.connect(func(): set_option("dept", id))
		_depts.add_child(b)
	for c in cards:
		_grid.remove_child(c)
		c.queue_free()
	cards = []
	for it in L.pick(Items.ITEMS, opts, profile, saved):
		var c := Card.new()
		c.setup(it)
		var id: String = it["id"]
		c.pressed.connect(func(): select(id))
		_grid.add_child(c)
		cards.append(c)
	_empty.visible = cards.is_empty()
	_scroll.visible = not cards.is_empty()
	if cards.is_empty():
		if opts["dept"] == L.PRACTICE:
			_empty.text = tr("You have no tricks yet. Once you own one, you can practise it here.")
		elif opts.get("afford", false):
			# R2-104: uitleg hoe je de eerste Laurels verdient, zonder verplicht aankoopvenster
			_empty.text = tr("Nothing here is affordable with %s Laurels yet. You earn Laurels by playing hands: every hand you are dealt, every showdown, every pot you win and every opponent you knocked out adds to your balance. Filter on All to see everything you can try on freely.") % L.num(profile.balance())
		else:
			_empty.text = tr("Nothing here with these filters.")
	_scroll.scroll_vertical = 0
	_refresh()
	_want_pics()

## Plaatjes voor de kaarten in beeld, en alvast een paar rijen verder.
func _want_pics() -> void:
	await get_tree().process_frame          # het raster moet eerst zijn plek hebben
	if profile == null or page != "shop":
		return
	var top: float = _scroll.scroll_vertical
	var now := []
	var soon := []
	for c in cards:
		var y: float = c.position.y
		if y + c.size.y > top and y < top + _scroll.size.y:
			now.append(c.item)
		elif y >= top + _scroll.size.y and y < top + _scroll.size.y * 1.6:
			soon.append(c.item)
	thumbs.want(now + soon)

func index_of(id: String) -> int:
	for i in cards.size():
		if cards[i].item["id"] == id:
			return i
	return -1

## Status op de kaart: [tekst, in gebruik].
func _status(it: Dictionary) -> Array:
	var id: String = it["id"]
	var own: bool = profile.owns(id)
	var plain := tr("Yours") if own else ""
	if L.is_move(it):
		if not own:
			return ["", false]
		if it["kind"] == "celebration":
			return [tr("In use"), true] if profile.celebration() == id else [plain, false]
		if opts["dept"] == L.PRACTICE:
			return [tr("Level %d of 3") % profile.mastery(id), profile.mastery(id) > 1]
		return [tr("On your wheel"), true] if profile.loadout().has(id) else [plain, false]
	if L.wears(saved, it):
		return [tr("Wearing"), true]
	if L.wears(trying, it):
		return [tr("Trying on"), true]
	return [plain, false]

func _refresh() -> void:
	if profile == null:
		return
	_balance.text = L.num(profile.balance())
	for c in cards:
		var s := _status(c.item)
		c.set_status(s[0], profile.owns(c.item["id"]), s[1], L.misfit(saved, c.item) == "")
		c.set_pressed_no_signal(c.item["id"] == selected)
	_fit_strip.visible = trying.key() != saved.key()
	if _fit_strip.visible:
		var worn := Items.worn(saved)
		var names := Items.worn(trying).filter(func(id): return not worn.has(id)).map(func(id): return L.name_of(Items.by_id(id)))
		if names.size() > 1:
			_fit_text.text = tr("Trying on %d items") % names.size()
		else:
			_fit_text.text = tr("Trying on: %s") % names[0] if not names.is_empty() else tr("Trying a different look")
		_fit_text.tooltip_text = ", ".join(names)
		_fit_text.mouse_filter = Control.MOUSE_FILTER_STOP
	detail.show_item(Items.by_id(selected))

# ------------------------------------------------------------------ kiezen en passen

## Kiest een item en past het. `wait`: met de pijlen, dan even wachten of je doorloopt.
func select(id: String, wait := false) -> void:
	if profile == null or Items.by_id(id).is_empty():
		return
	selected = id
	practising = ""
	if wait:
		_preview_in = KEY_PAUSE
	else:
		_preview()
	_refresh()
	_reveal.call_deferred()

## Kiest een item van buiten de store (avatarscherm): het schap loopt er ook naartoe.
func go_to(id: String) -> void:
	select(id)
	await get_tree().process_frame       # het raster moet eerst zijn plek hebben
	_reveal()

## R2-106: de gekozen tegel (met titel en prijs) helemaal in het schapvlak zetten, ook na pijlen of een laag plaatje.
func _reveal() -> void:
	if profile == null or page != "shop" or _scroll == null:
		return
	var i := index_of(selected)
	if i >= 0 and i < cards.size():
		_scroll.ensure_control_visible(cards[i])

func _preview() -> void:
	_preview_in = -1.0
	var it := Items.by_id(selected)
	if it.is_empty() or trying == null:
		return
	if L.is_move(it):
		demo(profile.mastery(selected) if profile.owns(selected) else 1)
		return
	stage.stop()
	if L.misfit(trying, it) == "":
		L.apply(trying, it)
		stage.show_look(trying, L.view_of(it))
	else:                                  # niet te passen: in elk geval weg van de vorige plek
		stage.show_look(trying, "figure")

## Speelt de beweging van het gekozen item op dit niveau (alleen kijken, telt niet als oefening).
func demo(level: int) -> void:
	var was := practising
	practising = ""
	var it := Items.by_id(selected)
	if it.is_empty():
		return
	stage.show_look(trying, L.view_of(it))
	stage.play(L.emote_of(it), level)
	if was != "":
		detail.show_item(it)

func undo_fitting() -> void:
	trying = saved.duplicate_app()
	practising = ""
	stage.show_look(trying, "figure")
	_refresh()

# ------------------------------------------------------------------ kopen en gebruiken

## Koopt het item (na de bevestiging). Geeft de uitkomst van Profile.buy().
func buy(id: String) -> int:
	var r: int = profile.buy(id)
	match r:
		OK:
			GameLog.info("store: gekocht %s, saldo %d" % [id, profile.balance()])
			Audio.play("chip_stack", -4.0)
		Profile.TOO_EXPENSIVE:
			toast(need_text(id))
		Profile.OWNED:
			toast(tr("You already have this."))
		_:
			toast(tr("This item is not available."))
	return r

func need_text(id: String) -> String:
	return tr("You need %s more Laurels.") % L.num(L.price(Items.by_id(id)) - profile.balance())

## Doet een eigen item echt aan (of uit) en bewaart dat. De rest van wat je past blijft passen.
func wear(id: String, on := true) -> bool:
	var it := Items.by_id(id)
	if it.is_empty() or not profile.owns(id):
		return false
	var look = saved.duplicate_app()
	if on and L.misfit(look, it) != "":
		toast(L.misfit_text(L.misfit(look, it)))
		return false
	if not (L.apply(look, it) if on else L.remove(look, it)):
		toast(L.misfit_text("unknown") if on else tr("This can't be taken off."))
		return false
	if not AvatarStore.save(look):
		toast(tr("Your character could not be saved."))
		return false
	AvatarStore.override = null
	saved = look
	if on:
		L.apply(trying, it)
	elif L.wears(trying, it):
		L.remove(trying, it)
	stage.show_look(trying, L.view_of(it))
	toast((tr("You are wearing: %s") if on else tr("Taken off: %s")) % L.name_of(it))
	_refresh()
	return true

func put_on_wheel(i: int, id: String) -> bool:
	var ok: bool = L.put_on_wheel(profile, i, id)
	if ok:
		toast(tr("%s is on your wheel, place %d.") % [L.name_of(Items.by_id(id)), i + 1])
	return ok

func use_celebration(id: String) -> bool:
	var ok: bool = profile.set_celebration(id)
	if ok:
		toast(tr("This plays when you win a big pot.") if id != "" else tr("No winning moment chosen."))
	return ok

# ------------------------------------------------------------------ oefenen

func practise() -> void:
	var it := Items.by_id(selected)
	if it.is_empty() or not profile.owns(selected) or practising != "":
		return
	stage.show_look(trying, L.view_of(it))
	if stage.play(L.emote_of(it), profile.mastery(selected)):
		practising = selected
	detail.show_item(it)

## Een truc telt pas als hij helemaal gedaan is.
func _on_move_done() -> void:
	var id := practising
	practising = ""
	if id == "" or profile == null:
		return
	var was: int = profile.mastery(id)
	var counted: bool = profile.add_use(id, true)
	var lv: int = profile.mastery(id)
	if lv > was:
		Audio.event("win", -4.0)
		toast(tr("%s: you are now at level %d, %s.") % [L.name_of(Items.by_id(id)), lv, L.level_name(lv)])
	elif not counted and Profile.counts():
		toast(tr("Nicely done. Practice for today is complete, so this one didn't count."))
	detail.show_item(Items.by_id(selected))

# ------------------------------------------------------------------ meldingen, toetsen

func toast(t: String) -> void:
	if t == "":
		return
	_toast.text = t
	_toast.visible = true
	_toast.modulate.a = 1.0
	if _toast_tween != null:
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(3.2)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.4)
	_toast_tween.tween_callback(_toast.hide)

func _process(dt: float) -> void:
	if _preview_in >= 0.0:
		_preview_in -= dt
		if _preview_in < 0.0:
			_preview()
			_refresh()

func _unhandled_key_input(ev: InputEvent) -> void:
	if profile == null or not is_visible_in_tree() or not (ev is InputEventKey) or not ev.pressed:
		return
	if key(ev.keycode, ev.echo) and is_inside_tree():
		get_viewport().set_input_as_handled()

## Verwerkt een toets; true = gebruikt.
func key(code: int, echo := false) -> bool:
	if dialog.visible:
		return dialog.key(code, echo)
	if code == KEY_ESCAPE:
		if not echo:
			if page != "shop":
				show_page("shop")
			else:
				back.emit()
		return true
	if page != "shop":
		return false
	match code:
		KEY_LEFT: _step(-1)
		KEY_RIGHT: _step(1)
		KEY_UP: _step(-_grid.columns)
		KEY_DOWN: _step(_grid.columns)
		KEY_HOME: _go(0)
		KEY_END: _go(cards.size() - 1)
		KEY_PAGEUP: _step_department(-1)
		KEY_PAGEDOWN: _step_department(1)
		KEY_Q: stage.turn(-0.12)
		KEY_E: stage.turn(0.12)
		KEY_EQUAL, KEY_PLUS, KEY_KP_ADD: stage.zoom_by(0.9)
		KEY_MINUS, KEY_KP_SUBTRACT: stage.zoom_by(1.0 / 0.9)
		KEY_ENTER, KEY_KP_ENTER:
			if not echo:
				if _preview_in >= 0.0:         # meteen na een pijl: eerst het item zelf laten zien
					_preview()
				detail.primary()
		KEY_SPACE:
			if not echo:
				detail.secondary()
		_: return false
	return true

func _step(d: int) -> void:
	var i := index_of(selected)
	if i < 0:
		_go(0)
	elif i + d >= 0 and i + d < cards.size():
		_go(i + d)
	elif d > 1 and i / _grid.columns < (cards.size() - 1) / _grid.columns:      # laatste rij is korter
		_go(cards.size() - 1)

func _go(i: int) -> void:
	if i < 0 or i >= cards.size():
		return
	select(cards[i].item["id"], true)
	_scroll.ensure_control_visible(cards[i])
	_reveal.call_deferred()

func _step_department(d: int) -> void:
	var list := L.departments(Items.ITEMS).map(func(x): return x["id"])
	if not list.is_empty():
		set_option("dept", list[posmod(list.find(opts["dept"]) + d, list.size())])

# ------------------------------------------------------------------ testmodus

## --screen store met --screenshot: scherm opslaan en afsluiten.
func screenshot_and_quit(path: String) -> void:
	await get_tree().create_timer(2.6).timeout
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		get_viewport().get_texture().get_image().save_png(path)
	get_tree().quit(0)
