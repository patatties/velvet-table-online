extends Control
## tr("Play on LAN"): naam, Tafel hosten / Tafels zoeken / Verbinden met IP, en de wachtkamer.
## Zelfde stijl als het hoofdmenu. Gaat naar de tafelscene zodra de host het spel start.

const Fade = preload("res://game/fade.gd")
const SceneSwitch = preload("res://game/scene_switch.gd")
const UiTheme = preload("res://game/ui_theme.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const Protocol = preload("res://net/protocol.gd")
const NetSession = preload("res://net/net_session.gd")
const Enet = preload("res://net/enet_transport.gd")
const Paths = preload("res://game/paths.gd")
const Roster = preload("res://game/store/roster.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const BankNote = preload("res://game/store/bank_note.gd")
const ChipStack = preload("res://game/chip_stack.gd")

signal back

const STACKS := [500, 1000, 2000, 5000, 10000]
## Keuzes voor oplopende blinds (aantal handen per niveau; 0 = uit).
const BLIND_EVERY := [0, 5, 8, 12]
const RECENT_MAX := 5

var _home: Control
var _host_box: Control
var _browse_box: Control
var _lobby_box: Control
var _status: Label
var _name_edit: LineEdit
var _ip_edit: LineEdit
var _table_name: LineEdit
var _max_opt: OptionButton
var _stack_opt: OptionButton
var _bots_slider: HSlider
var _bots_label: Label
var _host_info: Label
var _list: ItemList
var _browse_status: Label
var _lobbies: Array = []
var _finder = null
var _lobby_title: Label
var _lobby_addr: Label
var _players: Label
var _lobby_status: Label
var _lobby_stack: OptionButton
var _lobby_bots: HSlider
var _lobby_bots_label: Label
var _lobby_skill: OptionButton
var _lobby_blinds: OptionButton
var _skill_opt: OptionButton
var _blinds_opt: OptionButton
var _recent_row: Control
var _recent_opt: OptionButton
var _recents: Array = []
var _start_btn: Button
var _host_controls: Control
var _host_skill_desc: Label
var _lobby_skill_desc: Label
var _switching := false
var before_table := Callable()     # (dan, te laat): main.gd, wacht op het menupersonage

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_home()
	_build_host()
	_build_browse()
	_build_lobby()
	resized.connect(_fit_visible)
	show_home()

# ------------------------------------------------------------------ hulpjes (zoals het hoofdmenu)

func _column() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	return v

func _title(parent: Control, text: String, size := 44) -> Label:
	var t := UiTheme.heading(text, size, UiTheme.GOLD, 700)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(t)
	return t

func _btn(parent: Control, text: String, cb: Callable, w := 340) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, 48)
	b.add_theme_font_size_override("font_size", 20)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _row(parent: Control, caption: String, cap_w := 210) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var l := UiTheme.label(caption, 17, UiTheme.CREAM)
	l.custom_minimum_size.x = cap_w
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	parent.add_child(h)
	return h

func _panel(parent: Control) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.glass_panel(0.94, 18))
	parent.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	return v

func _rule(parent: Control) -> void:
	var line := HSeparator.new()
	parent.add_child(line)

func _overline(text: String) -> Label:
	var l := UiTheme.overline(text, 15, UiTheme.GOLD_SOFT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _buttons(parent: Control) -> HBoxContainer:
	var bx := HBoxContainer.new()
	bx.add_theme_constant_override("separation", 14)
	bx.alignment = BoxContainer.ALIGNMENT_CENTER
	parent.add_child(bx)
	return bx

func _show(box: Control) -> void:
	for b in [_home, _host_box, _browse_box, _lobby_box]:
		b.visible = (b == box)
	if box != _browse_box and _finder != null:
		_finder.stop_discovery()
		_finder = null
	_fit_visible.call_deferred()

## Past het geopende paneel binnen 720p en kleinere vensters, net als het instellingenscherm in het hoofdmenu.
func _fit_visible() -> void:
	for b in [_home, _host_box, _browse_box, _lobby_box]:
		if b == null:
			continue
		var ms: Vector2 = b.get_combined_minimum_size()
		var s := minf(1.0, minf((size.y - 16.0) / maxf(ms.y, 1.0), (size.x - 24.0) / maxf(ms.x, 1.0)))
		b.pivot_offset = b.size * 0.5 if b.size.x > 1.0 and b.size.y > 1.0 else ms * 0.5
		b.scale = Vector2(s, s)

func _player_name() -> String:
	var n := Protocol.clean_name(_name_edit.text)
	Settings.player_name = n
	Settings.save_settings()
	return n

# ------------------------------------------------------------------ laatst bezochte tafels (lokaal, per speler)

static func recents_file() -> String:
	return Paths.config_file().get_base_dir().path_join("lan_recent.cfg")

## Lijst met {address, name}, nieuwste eerst. Leeg bij ontbrekend of kapot bestand.
static func load_recents() -> Array:
	var out: Array = []
	var cfg := ConfigFile.new()
	if cfg.load(recents_file()) != OK:
		return out
	for i in RECENT_MAX:
		var a := str(cfg.get_value("recent", "a%d" % i, ""))
		if a == "" or Protocol.parse_address(a).is_empty():
			continue
		out.append({"address": a, "name": str(cfg.get_value("recent", "n%d" % i, "")).left(40)})
	return out

static func save_recents(list: Array) -> void:
	var cfg := ConfigFile.new()
	for i in mini(list.size(), RECENT_MAX):
		cfg.set_value("recent", "a%d" % i, str(list[i].get("address", "")))
		cfg.set_value("recent", "n%d" % i, str(list[i].get("name", "")))
	cfg.save(recents_file())

## Zet een adres vooraan in de lijst (dedupe op adres, hooguit RECENT_MAX). Geeft de nieuwe lijst terug.
static func push_recent(list: Array, address: String, table_name := "") -> Array:
	var addr := address.strip_edges()
	if Protocol.parse_address(addr).is_empty():
		return list.duplicate()
	var out: Array = [{"address": addr, "name": table_name.left(40)}]
	for e in list:
		if e is Dictionary and str(e.get("address", "")) != addr:
			out.append({"address": str(e.get("address", "")), "name": str(e.get("name", "")).left(40)})
	return out.slice(0, RECENT_MAX)

# ------------------------------------------------------------------ startscherm

func _build_home() -> void:
	_home = _column()
	_home.add_child(_overline(tr("Local network")))
	_title(_home, tr("Play on LAN"), 42)
	var sub := UiTheme.label(tr("Host a table or join friends on your local network."), 17, UiTheme.GOLD_SOFT)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_home.add_child(sub)
	var v := _panel(_home)
	var r := _row(v, tr("Your name"))
	_name_edit = LineEdit.new()
	_name_edit.max_length = Protocol.MAX_NAME
	_name_edit.text = Session.player_name if Session.player_name != "" else Settings.player_name
	_name_edit.placeholder_text = tr("Player")
	_name_edit.custom_minimum_size.x = 300
	_name_edit.add_theme_font_size_override("font_size", 18)
	_name_edit.text_changed.connect(func(_t): Settings.player_name = Protocol.clean_text(_name_edit.text, Protocol.MAX_NAME))
	_name_edit.focus_exited.connect(func(): Settings.save_settings())
	r.add_child(_name_edit)
	var note := BankNote.new()
	v.add_child(note)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(actions)
	var host_btn := _btn(actions, tr("Host a Table"), func(): _show(_host_box), 240)
	UiTheme.primary_button(host_btn)
	var find_btn := _btn(actions, tr("Find Tables"), _open_browse, 240)
	UiTheme.ghost_button(find_btn)
	note.gate = [host_btn, find_btn]
	_rule(v)
	var r2 := _row(v, tr("Connect to IP"))
	_ip_edit = LineEdit.new()
	_ip_edit.placeholder_text = "192.168.1.20:%d" % Protocol.DEFAULT_PORT
	_ip_edit.text = Settings.last_address
	_ip_edit.custom_minimum_size.x = 260
	_ip_edit.add_theme_font_size_override("font_size", 18)
	_ip_edit.text_submitted.connect(func(_t): _join_ip())
	r2.add_child(_ip_edit)
	var join_btn := _btn(r2, tr("Connect"), _join_ip, 150)
	UiTheme.ghost_button(join_btn)
	note.gate.append(join_btn)
	note.refresh()
	_recent_row = _row(v, tr("Recent tables"))
	_recent_opt = OptionButton.new()
	_recent_opt.custom_minimum_size.x = 280
	_recent_row.add_child(_recent_opt)
	_recent_opt.item_selected.connect(func(i): _ip_edit.text = str(_recents[i]["address"]) if i >= 0 and i < _recents.size() else "")
	var recent_btn := _btn(_recent_row, tr("Connect"), _join_recent, 150)
	UiTheme.ghost_button(recent_btn)
	_recents = load_recents()
	_refresh_recents()
	_status = UiTheme.label("", 17, UiTheme.TEXT_DIM)
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 620
	_home.add_child(_status)
	var bx := _buttons(_home)
	var back_btn := _btn(bx, tr("Back"), func(): back.emit(), 220)
	UiTheme.ghost_button(back_btn)

func show_home(message := "") -> void:
	_status.text = message
	_show(_home)

func _join_ip() -> void:
	var addr := _ip_edit.text.strip_edges()
	if Protocol.parse_address(addr).is_empty():
		_status.text = tr("Enter an IP address, optionally with a port (e.g. 192.168.1.20:%d).") % Protocol.DEFAULT_PORT
		return
	Settings.last_address = addr
	_remember_host(addr)
	_join(addr)

func _join_recent() -> void:
	var i := _recent_opt.selected
	if i < 0 or i >= _recents.size():
		_status.text = tr("Select a recent table first.")
		return
	var addr: String = _recents[i]["address"]
	_ip_edit.text = addr
	Settings.last_address = addr
	_join(addr)

func _refresh_recents() -> void:
	_recent_row.visible = not _recents.is_empty()
	_recent_opt.clear()
	for e in _recents:
		var label := str(e["address"])
		if str(e.get("name", "")) != "":
			label = "%s  (%s)" % [label, e["name"]]
		_recent_opt.add_item(label)
	if not _recents.is_empty() and _recent_opt.selected < 0:
		_recent_opt.select(0)

func _remember_host(addr: String, table_name := "") -> void:
	_recents = push_recent(_recents, addr, table_name)
	save_recents(_recents)
	_refresh_recents()

func _join(addr: String, table_name := "") -> void:
	if Roster.counts() and Roster.current().chips() == 0:
		return                # Enter in het adresveld; de knoppen zijn al uit
	var err := NetSession.join_table(get_tree(), addr, _player_name())
	if err != "":
		_status.text = err
		return
	if table_name != "":
		_remember_host(addr, table_name)
	open_lobby()

# ------------------------------------------------------------------ hosten

func _build_host() -> void:
	_host_box = _column()
	_host_box.add_child(_overline(tr("Local network")))
	_title(_host_box, tr("Host a Table"), 42)
	var v := _panel(_host_box)
	var r1 := _row(v, tr("Table name"))
	_table_name = LineEdit.new()
	_table_name.max_length = 40
	_table_name.custom_minimum_size.x = 280
	r1.add_child(_table_name)
	var r2 := _row(v, tr("Number of seats"))
	_max_opt = OptionButton.new()
	for k in range(2, Protocol.MAX_SEATS + 1):
		_max_opt.add_item(str(k))
	_max_opt.select(Protocol.MAX_SEATS - 2)
	_max_opt.custom_minimum_size.x = 280
	r2.add_child(_max_opt)
	var r3 := _row(v, tr("Starting stack"))
	_stack_opt = _stack_option(r3)
	var note := BankNote.new(func(): return STACKS[_stack_opt.selected])
	v.add_child(note)
	_stack_opt.item_selected.connect(func(_i): note.refresh())
	var r4 := _row(v, tr("Bots (empty seats)"))
	_bots_slider = HSlider.new()
	_bots_slider.min_value = 0
	_bots_slider.max_value = 5
	_bots_slider.step = 1
	_bots_slider.value = 0
	_bots_slider.custom_minimum_size = Vector2(240, 28)
	_bots_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r4.add_child(_bots_slider)
	_bots_label = UiTheme.label("0", 22, UiTheme.GOLD)
	r4.add_child(_bots_label)
	_bots_slider.value_changed.connect(func(x): _bots_label.text = str(int(x)))
	var r5 := _row(v, tr("Bot skill"))
	_skill_opt = _skill_option(r5, clampi(Settings.last_level, 0, 2))
	_host_skill_desc = UiTheme.label(Settings.skill_desc(_skill_opt.selected), 15, UiTheme.TEXT_DIM)
	_host_skill_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_skill_desc.custom_minimum_size.x = 560
	v.add_child(_host_skill_desc)
	_skill_opt.item_selected.connect(func(i): _host_skill_desc.text = Settings.skill_desc(i))
	var r6 := _row(v, tr("Blinds increase"))
	_blinds_opt = _blinds_option(r6, 0)
	_host_info = UiTheme.label(tr("Other players find the table via 'Find Tables' or connect to your IP address."), 15, UiTheme.TEXT_DIM)
	_host_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_host_info.custom_minimum_size.x = 560
	v.add_child(_host_info)
	var bx := _buttons(_host_box)
	UiTheme.ghost_button(_btn(bx, tr("Back"), func(): _show(_home), 220))
	UiTheme.primary_button(_btn(bx, tr("Open Table"), _host_open, 220))
	_host_box.visibility_changed.connect(func():
		if _host_box.visible and _table_name.text == "":
			_table_name.text = tr("%s's Table") % Protocol.clean_name(_name_edit.text))

func _stack_option(parent: Control) -> OptionButton:
	var o := OptionButton.new()
	for s in STACKS:
		var keep: int = Session.start_stack
		Session.start_stack = s
		var b := Session.blinds()
		Session.start_stack = keep
		o.add_item(tr("%s  (blinds %d/%d)") % [ChipStack.format_amount(s), b.x, b.y])
	o.select(1)
	o.custom_minimum_size.x = 280
	parent.add_child(o)
	return o

func _skill_option(parent: Control, selected := 1) -> OptionButton:
	var o := OptionButton.new()
	for n in [tr("Relaxed"), tr("Normal"), tr("Sharp")]:
		o.add_item(n)
	o.select(clampi(selected, 0, 2))
	o.custom_minimum_size.x = 300
	o.tooltip_text = tr("How tough the other players play: Relaxed makes few bluffs and pays little attention, Sharp bluffs and pressures more")
	parent.add_child(o)
	return o

func _blinds_option(parent: Control, selected := 0) -> OptionButton:
	var o := OptionButton.new()
	o.add_item(tr("Off"))
	for v in BLIND_EVERY:
		if v > 0:
			o.add_item(tr("Every %d hands") % v)
	o.select(clampi(selected, 0, BLIND_EVERY.size() - 1))
	o.custom_minimum_size.x = 300
	o.tooltip_text = tr("Tournament style: the blinds double after every level")
	parent.add_child(o)
	return o

func _blind_every_name(hands: int) -> String:
	return tr("Off") if hands <= 0 else tr("Every %d hands") % hands

func _level_name(level: int) -> String:
	return [tr("Relaxed"), tr("Normal"), tr("Sharp")][clampi(level, 0, 2)]

func _host_open() -> void:
	var cfg := {"name": _table_name.text, "max_players": _max_opt.selected + 2, "stack": STACKS[_stack_opt.selected],
		"bots": int(_bots_slider.value), "level": _skill_opt.selected, "blind_every": BLIND_EVERY[_blinds_opt.selected],
		"player_name": _player_name(), "port": Session.net_port, "bind": Session.net_bind}
	var err := NetSession.host_table(get_tree(), cfg)
	if err != "":
		show_home(err)
		return
	open_lobby()

# ------------------------------------------------------------------ tafels zoeken

func _build_browse() -> void:
	_browse_box = _column()
	_browse_box.add_child(_overline(tr("Local network")))
	_title(_browse_box, tr("Tables on the Network"), 42)
	var v := _panel(_browse_box)
	_list = ItemList.new()
	_list.custom_minimum_size = Vector2(640, 260)
	_list.item_activated.connect(func(_i): _join_selected())
	v.add_child(_list)
	_browse_status = UiTheme.label("", 17, UiTheme.GOLD_SOFT)
	_browse_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_browse_status.custom_minimum_size.x = 640
	v.add_child(_browse_status)
	var bx := _buttons(_browse_box)
	UiTheme.ghost_button(_btn(bx, tr("Back"), func(): _show(_home), 220))
	UiTheme.primary_button(_btn(bx, tr("Join"), _join_selected, 220))

func _open_browse() -> void:
	_show(_browse_box)
	_finder = Enet.new()
	_finder.bind_address = Session.net_bind
	_finder.lobbies_updated.connect(_on_lobbies)
	_finder.list_lobbies()
	_browse_status.text = tr("Searching for tables on the network...") if _finder.last_error == "" else _finder.last_error
	_on_lobbies([])

func _on_lobbies(list: Array) -> void:
	_lobbies = list
	_list.clear()
	for l in list:
		var line := tr("%s   %d/%d players   blinds %d/%d%s") % [l["name"], l["players"], l["max"], l["sb"], l["bb"], tr("   (in progress)") if l["started"] else ""]
		if not l["compatible"]:
			line += tr("   -- different version (protocol %d, you %d)") % [l["proto"], Protocol.PROTO]
		_list.add_item(line)
	if list.is_empty() and _finder != null and _finder.last_error == "":
		_browse_status.text = tr("Searching for tables on the network... (nothing found yet)")
	elif not list.is_empty():
		_browse_status.text = tr("%d table(s) found. Select one and click Join.") % list.size()

func _join_selected() -> void:
	var sel := _list.get_selected_items()
	if sel.is_empty() or sel[0] >= _lobbies.size():
		_browse_status.text = tr("Select a table first.")
		return
	var l: Dictionary = _lobbies[sel[0]]
	if not l["compatible"]:
		_browse_status.text = tr("This table runs a different version of Velvet Table (protocol %d, you %d). Update to join.") % [l["proto"], Protocol.PROTO]
		return
	_join(l["id"], str(l.get("name", "")))

# ------------------------------------------------------------------ wachtkamer

func _build_lobby() -> void:
	_lobby_box = _column()
	_lobby_box.add_child(_overline(tr("Local network")))
	_lobby_title = _title(_lobby_box, tr("Waiting Room"), 42)
	var v := _panel(_lobby_box)
	_lobby_addr = UiTheme.label("", 17, UiTheme.GOLD_SOFT)
	v.add_child(_lobby_addr)
	_players = UiTheme.label("", 20)
	_players.custom_minimum_size = Vector2(560, 150)
	v.add_child(_players)
	_host_controls = VBoxContainer.new()
	_host_controls.add_theme_constant_override("separation", 12)
	v.add_child(_host_controls)
	var r1 := _row(_host_controls, tr("Starting stack"))
	_lobby_stack = _stack_option(r1)
	_lobby_stack.item_selected.connect(func(_i): _push_settings())
	var r2 := _row(_host_controls, tr("Bots (empty seats)"))
	_lobby_bots = HSlider.new()
	_lobby_bots.min_value = 0
	_lobby_bots.max_value = 5
	_lobby_bots.step = 1
	_lobby_bots.custom_minimum_size = Vector2(240, 28)
	_lobby_bots.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r2.add_child(_lobby_bots)
	_lobby_bots_label = UiTheme.label("0", 22, UiTheme.GOLD)
	r2.add_child(_lobby_bots_label)
	_lobby_bots.drag_ended.connect(func(_c): _push_settings())
	_lobby_bots.value_changed.connect(func(x): _lobby_bots_label.text = str(int(x)))
	var r3 := _row(_host_controls, tr("Bot skill"))
	_lobby_skill = _skill_option(r3, 1)
	_lobby_skill.item_selected.connect(func(_i): _push_settings())
	_lobby_skill_desc = UiTheme.label(Settings.skill_desc(_lobby_skill.selected), 15, UiTheme.TEXT_DIM)
	_lobby_skill_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_skill_desc.custom_minimum_size.x = 560
	_host_controls.add_child(_lobby_skill_desc)
	_lobby_skill.item_selected.connect(func(i): _lobby_skill_desc.text = Settings.skill_desc(i))
	var r4 := _row(_host_controls, tr("Blinds increase"))
	_lobby_blinds = _blinds_option(r4, 0)
	_lobby_blinds.item_selected.connect(func(_i): _push_settings())
	_lobby_status = UiTheme.label("", 18, UiTheme.CREAM)
	_lobby_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_lobby_status.custom_minimum_size.x = 560
	v.add_child(_lobby_status)
	var bx := _buttons(_lobby_box)
	UiTheme.ghost_button(_btn(bx, tr("Leave"), _leave_lobby, 220))
	_start_btn = _btn(bx, tr("Start"), _start_game, 220)
	UiTheme.primary_button(_start_btn)

func open_lobby() -> void:
	_show(_lobby_box)
	var net = NetSession.current
	if net == null:
		show_home(tr("No connection."))
		return
	if not net.changed.is_connected(_refresh_lobby):
		net.changed.connect(_refresh_lobby)
	if net.is_host():
		_lobby_stack.select(maxi(0, STACKS.find(net.host.start_stack)))
		_lobby_bots.value = net.host.num_bots
		_lobby_bots_label.text = str(net.host.num_bots)
		_lobby_skill.select(clampi(net.host.bot_level, 0, 2))
		if _lobby_skill_desc != null:
			_lobby_skill_desc.text = Settings.skill_desc(_lobby_skill.selected)
		_lobby_blinds.select(maxi(0, BLIND_EVERY.find(net.host.blind_every)))
		_refresh_lobby()

func _push_settings() -> void:
	var net = NetSession.current
	if net != null and net.is_host():
		net.host.set_settings(STACKS[_lobby_stack.selected], int(_lobby_bots.value), _lobby_skill.selected, BLIND_EVERY[_lobby_blinds.selected])

## Hoeveel bots er bij de start bij komen, volgens het lobby-bericht: op de vrije stoelen, hooguit wat de host instelde.
static func bots_to_come(lob: Dictionary) -> int:
	if lob.get("started", false):
		return 0
	return clampi(int(lob.get("max", 0)) - lob.get("players", []).size(), 0, int(lob.get("bots", 0)))

func _refresh_lobby() -> void:
	var net = NetSession.current
	if net == null or not _lobby_box.visible:
		return
	var c = net.client
	if c.status == "closed":
		var why: String = c.closed_reason
		net.shutdown()
		show_home(why)
		return
	var lob: Dictionary = c.lobby
	_lobby_title.text = lob.get("name", tr("Waiting Room"))
	var host: bool = net.is_host()
	_host_controls.visible = host
	_start_btn.visible = host
	if host:
		_lobby_addr.text = tr("Others connect with: %s:%d  (or via 'Find Tables')") % [Enet.local_address() if net.bind_address == "*" else net.bind_address, net.port]
		_start_btn.disabled = not net.host.can_start()
		_lobby_bots.max_value = maxi(0, net.host.max_players - net.host.human_count())
	else:
		_lobby_addr.text = ""
		if not lob.is_empty():
			var line := tr("Blinds %d/%d, starting stack %s") % [lob.get("sb", 0), lob.get("bb", 0), ChipStack.format_amount(lob.get("stack", 0))]
			if lob.has("level"):
				line += tr("\nBot skill: %s") % _level_name(int(lob["level"]))
			if int(lob.get("blind_every", 0)) > 0:
				line += tr("\nBlinds increase: %s") % _blind_every_name(int(lob["blind_every"]))
			_lobby_addr.text = line
	var lines: PackedStringArray = []
	var old_host := false      # host van voor de balansen: geeft iedereen de volle startstack
	for p in lob.get("players", []):
		var tag := ""
		if p["kind"] == "bot":
			tag = tr("  (bot)")
		elif not p["conn"]:
			tag = tr("  (disconnected)")
		if p["seat"] == c.seat:
			tag += tr("  - you")
		if p["stack"] < lob.get("stack", 0) and not lob.get("started", false):
			tag += tr("  (sits down with %s)") % ChipStack.format_amount(p["stack"])
		elif p["seat"] == c.seat and Roster.counts() and p["stack"] > Bankroll.buy_in(p["stack"]) and not lob.get("started", false):
			old_host = true
		lines.append(tr("Seat %d:  %s%s") % [p["seat"] + 1, p["name"], tag])
	var extra := bots_to_come(lob)
	if extra > 0:
		lines.append(tr("+ %d bot(s) added at the start") % extra)
	_players.text = "\n".join(lines)
	match c.status:
		"connecting": _lobby_status.text = tr("Connecting...")
		"waiting": _lobby_status.text = tr("Ready to start.") if host else tr("Waiting for the host to start the game...")
		"reconnecting": _lobby_status.text = tr("Connection lost, reconnecting...")
		"playing": _lobby_status.text = tr("The game is starting.")
	if old_host:
		_lobby_status.text += " " + tr("This host gives everyone the full stack. The house lends you what you are short and takes it back at the end.")
	if host and not net.host.can_start():
		_lobby_status.text = tr("Waiting for a second player, or add a bot.")

func _start_game() -> void:
	var net = NetSession.current
	if net != null and net.is_host():
		if not net.host.start_game():
			_lobby_status.text = tr("At least 2 players (or bots) are needed.")

func _leave_lobby() -> void:
	if NetSession.current != null:
		NetSession.current.shutdown()
	show_home(tr("You left the table."))

func _process(_dt: float) -> void:
	if _finder != null:
		_finder.poll(_dt)
	var net = NetSession.current
	if net != null and _lobby_box.visible and not _switching:
		if net.client.started:
			_switching = true
			if before_table.is_valid():
				before_table.call(_to_table, func():
					_switching = false
					Bankroll._leave_net(net.client, true)      # hij zat al aan tafel
					net.shutdown()
					show_home(tr("Your character is still loading. Please try again.")))
			else:
				_to_table()
		elif net.client.status == "closed":
			_refresh_lobby()

func _to_table() -> void:
	var tree := get_tree()
	Fade.out_then(tree, SceneSwitch.go.bind(tree, SceneSwitch.TABLE))
