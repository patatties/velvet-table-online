extends SceneTree
## Driver: een echte LAN-tafel in beeld, met de gewone schermen (hoofdmenu -> wachtkamer -> tafel). Elk proces is een speler.
## De gewone opties na -- gelden (--host/--join, --name, --port, --bind 127.0.0.1, --test ...). Extra:
##   --out MAP      schermbeelden (elke --every s, op de wandklok, dus bij alle processen tegelijk) en opdrachten
##   --policy P     wat de eigen stoel doet via de knoppen van de HUD: safe | call | fold | allin | manual
##   --plan "3:allin;4:call;5:wait 2,esc"   opdrachten per hand
##   --lobby-bots N --stack S (alleen host), --need N: start zodra er N mensen in de wachtkamer zitten
## Opdrachten tijdens het spel: schrijf ze in MAP/<naam>.cmd (een per regel; zie _do).
## Elke regel "EV" in de uitvoer: wandklok (ms), wie, hand, wat. Stoelen zijn echte stoelnummers, dus vergelijkbaar.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const NetSession = preload("res://net/net_session.gd")
const Protocol = preload("res://net/protocol.gd")

var me := "?"
var out_dir := ""
var every := 0.0
var policy := "call"
var plan := {}
var need := 2
var lobby_bots := 0
var find := false            # meedoen via "Find Tables" in plaats van het IP-adres
var _scn
var _ctrl
var _view
var _hud
var _last := {}
var _cmds: Array = []
var _started := false
var _next_shot := 0
var _cmd_t := 0.0
var _wait_until := 0
var _act_at := 0
var _shown := false
var _file: FileAccess

func _arg(name: String, dflt: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(name)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else dflt

func _initialize() -> void:
	me = _arg("--name", "?")
	out_dir = _arg("--out", "")
	if out_dir != "":
		_file = FileAccess.open(out_dir.path_join(me + ".ev"), FileAccess.WRITE)      # stdout raakt onder Windows regels kwijt
	every = float(_arg("--every", "0"))
	policy = _arg("--policy", "safe")
	need = int(_arg("--need", "2"))
	lobby_bots = int(_arg("--lobby-bots", "0"))
	find = OS.get_cmdline_user_args().has("--find")
	for part in _arg("--plan", "").split(";", false):
		plan[int(part.get_slice(":", 0))] = part.substr(part.find(":") + 1)
	await process_frame
	change_scene_to_file("res://scenes/main.tscn")

func _ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)

func ev(what: String, data = "") -> void:
	var l := "EV %d %s h%d %s %s" % [_ms(), me, _ctrl.hands_played if is_instance_valid(_ctrl) else 0, what, data if data is String else JSON.stringify(data)]
	print(l)
	if _file != null:
		_file.store_line(l)
		_file.flush()

## Alleen loggen als de waarde verandert.
func watch(key: String, v) -> void:
	if _last.get(key) != v or not _last.has(key):
		_last[key] = v
		ev(key, str(v))

func _r(i: int) -> int:
	return _ctrl.table.r(i) if i >= 0 else -1

func _by_real(d: Dictionary) -> Dictionary:
	var out := {}
	var keys: Array = d.keys().map(func(k): return _r(k))
	keys.sort()
	for k in keys:
		out[k] = d[_ctrl.table.d(k)]
	return out

func _list_real(a: Array) -> Array:
	var out: Array = []
	for k in a.size():
		out.append(a[_ctrl.table.d(k)] if _ctrl.table.d(k) < a.size() else null)
	return out

func _hook() -> void:
	_shown = false
	ev("tafel", {"stoel": _ctrl.table.my_seat, "namen": _list_real(_ctrl.table.seats.map(func(s): return s.name))})
	_ctrl.hand_started.connect(func(_h):
		_shown = false
		ev("hand", {"knop": _r(_ctrl.table.button), "stacks": _list_real(_ctrl.disp_stack), "in": _list_real(_ctrl.table.seats.map(func(s): return int(s.in_hand)))})
		if plan.has(_ctrl.hands_played):
			for c in (plan[_ctrl.hands_played] as String).split(","):
				_cmds.append(c.strip_edges())
			plan.erase(_ctrl.hands_played))
	_ctrl.action_taken.connect(func(s, e): ev("act", "%d %s %d" % [_r(s), e["t"], e["amount"]]))
	_ctrl.board_dealt.connect(func(p, c): ev("bord", "%d %s" % [p, str(c)]))
	_ctrl.turn_started.connect(func(s, h, secs):
		ev("beurt", "%d%s %.0f" % [_r(s), " (ik)" if h else "", secs])
		if h:
			_act_at = Time.get_ticks_msec() + 1200)
	_ctrl.showdown.connect(func(h):
		_shown = true
		ev("handen", str(_by_real(h))))
	_ctrl.hand_finished.connect(func(res):
		var p: Array = _list_real(res["payouts"])
		ev("uitslag", {"pay": p, "won": _list_real(res["won"]), "stacks": _list_real(_ctrl.disp_stack), "bord": res["board"], "naam": _by_real(res["descriptions"])}))
	_ctrl.log_line.connect(func(t): ev("log", t))
	_ctrl.invalid_action.connect(func(t): ev("ongeldig", t))
	_ctrl.session_finished.connect(func(s): ev("einde", s))

func _process(dt: float) -> bool:
	var s = current_scene
	if s != _scn:
		_scn = s
		_ctrl = null
		_view = null
		_hud = null
		if s != null:
			ev("scene", s.scene_file_path)
	if s == null:
		return false
	_lobby()
	if s.get("hud") != null and _ctrl == null:
		_ctrl = s.ctrl
		_view = s.view
		_hud = s.hud
		_hook()
	if is_instance_valid(_ctrl) and is_instance_valid(_view) and _hud != null and is_instance_valid(_hud):
		_look()
		_play()
	_cmd_t += dt
	if _cmd_t > 0.25:
		_cmd_t = 0.0
		_read_cmds()
	if not _cmds.is_empty() and Time.get_ticks_msec() >= _wait_until:
		_do(_cmds.pop_front())
	if every > 0.0 and out_dir != "" and DisplayServer.get_name() != "headless":
		var slot := int(_ms() / (every * 1000.0))
		if _next_shot == 0:
			_next_shot = slot + 1
		if slot >= _next_shot:
			_next_shot = slot + 1
			_shoot("%d" % int(slot * every * 10.0))
	return false

## Wachtkamer via de echte knoppen.
func _lobby() -> void:
	var lan = _scn.get("_lan")
	if lan == null:
		return
	var net = NetSession.current
	watch("status", net.client.status if net != null and net.client != null else "geen")
	watch("home", lan._status.text if lan.visible else "-")
	if find and net == null and not _started and lan.visible == false:
		_started = true
		_scn._show(lan)
		lan._open_browse()
		return
	if find and _started and net == null and lan._finder != null and not lan._lobbies.is_empty():
		ev("gevonden", lan._list.get_item_text(0))
		find = false
		lan._list.select(0)
		lan._join_selected()
	if net == null or not lan._lobby_box.visible:
		return
	watch("wachtkamer", lan._players.text.replace("\n", " | ") + " :: " + lan._lobby_status.text)
	if net.is_host() and not _started:
		if lobby_bots > 0 and net.host.num_bots != lobby_bots:
			lan._lobby_stack.select(maxi(0, lan.STACKS.find(Session.start_stack)))
			lan._lobby_bots.value = lobby_bots
			lan._push_settings()
		net.host.record = true
		if net.host.human_count() >= need:
			_started = true
			create_timer(3.0).timeout.connect(func(): lan._start_btn.pressed.emit())

## Wat er echt op tafel te zien is.
func _look() -> void:
	watch("status", _ctrl.client.status)
	watch("open", _view.board_open)
	if not _shown:
		for i in _view.seats.size():
			for c in _view.seats[i]["cards"]:
				if i != 0 and is_instance_valid(c) and c.card >= 0:
					watch("LEK", "stoel %d kaart %d" % [_r(i), c.card])
	if not _view.runout.texts.is_empty():
		watch("kans", "%d open: %s" % [_view.board_open, str(_by_real(_view.runout.texts))])
	var rw = _view.reward
	watch("moment", "%s w%d l%d uit%s" % ["terug" if rw.closing else "loopt", _r(rw.plan["winner"]), _r(rw.plan["loser"]), str(rw.plan["busts"].map(func(i): return _r(i)))] if rw.running else "-")
	watch("shot", "%s stoel %d" % [_view.cinema._kind, _r(_view.cinema.shot_seat)] if _view.cinema.active else "-")
	watch("overzicht", _view.overview)
	watch("banner", _hud.banner_title.text + " / " + _hud.banner_sub.text if _hud.banner.visible else "-")
	watch("eindscherm", (_hud.end_label.text + " / " + _hud.end_info.text).replace("\n", " | ") if _hud.end_panel.visible else "-")
	watch("menu", _hud.flow.state)
	var q: int = _ctrl.client.queue.size()
	if q > 6:
		watch("achter", q)
	elif q == 0 and _last.has("achter"):
		_last.erase("achter")

## De eigen beurt, via de knoppen van de HUD.
func _play() -> void:
	if policy == "manual" or not _hud._human_turn or not _hud.action_panel.visible or _hud.flow.is_open() or Time.get_ticks_msec() < _act_at:
		return
	_act_at = Time.get_ticks_msec() + 600
	match policy:
		"allin": _hud._on_allin()
		"fold": _hud._on_fold()
		"safe":          # goedkoop meegaan, grote inzetten folden
			if int(_hud._lg.get("to_call", 0)) > 40:
				_hud._on_fold()
			else:
				_hud._on_call()
		_: _hud._on_call()

func _read_cmds() -> void:
	var p := out_dir.path_join(me + ".cmd")
	if out_dir == "" or not FileAccess.file_exists(p):
		return
	var t := FileAccess.get_file_as_string(p)
	DirAccess.remove_absolute(p)
	for l in t.split("\n", false):
		_cmds.append(l.strip_edges())

func _key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()      # alleen in dit venster, niet naar het bureaublad
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		root.push_input(e)

func _do(cmd: String) -> void:
	ev("opdracht", cmd)
	var p := cmd.split(" ", false)
	var arg := p[1] if p.size() > 1 else ""
	var net = NetSession.current
	match p[0]:
		"wait": _wait_until = Time.get_ticks_msec() + int(float(arg) * 1000.0)
		"call", "fold", "allin", "manual", "safe": policy = p[0]
		"esc": _key(KEY_ESCAPE)
		"key": _key(OS.find_keycode_from_string(arg))
		"leavemenu": _hud.btn_leave_menu.pressed.emit()
		"leavego": _hud.btn_leave_go.pressed.emit()
		"mainmenu": _hud.menu_requested.emit()
		"close": _hud.on_close_request()
		"pre": _hud.pre_buttons[int(arg)].pressed.emit()
		"press": {"call": _hud._on_call, "fold": _hud._on_fold, "allin": _hud._on_allin, "raise": _hud._on_raise}[arg].call()
		"drop": net.client.simulate_drop()
		"stack":         # alleen host, tussen twee handen: stack STOEL BEDRAG
			var t = net.host.table
			net.host.expected_total += int(p[2]) - t.seats[int(arg)].stack
			t.seats[int(arg)].stack = int(p[2])
		"maxhands": net.host.max_hands = int(arg)
		"turntime": net.host.turn_time = float(arg)
		"shot": _shoot(arg)
		"freeze": OS.delay_msec(int(float(arg) * 1000.0))      # dit proces hangt even (netwerk en beeld)
		"quit": quit(0)
		"kill": OS.kill(OS.get_process_id())
		_: ev("ONBEKEND", cmd)

func _shoot(tag: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.resize(960, 540, Image.INTERPOLATE_BILINEAR)
	DirAccess.make_dir_recursive_absolute(out_dir)
	img.save_jpg(out_dir.path_join("%s_%s.jpg" % [tag, me]), 0.85)
