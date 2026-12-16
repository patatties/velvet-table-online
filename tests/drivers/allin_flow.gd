extends SceneTree
## Driver (door test_allin gestart, headless): de regie van een all-in. Speelt vaste verlopen met bots die een script
## volgen en kijkt elk frame naar wat er echt op tafel ligt:
##  - duel: eigen all-in op de flop, gecalld; drie: preflop all-in met drie spelers; zijpot: een korte all-in, de
##    andere twee kunnen nog inzetten (handen blijven dicht tot de river).
##  - slot: de tegenstander sluit de ronde met een kleinere all-in: eerst zijn gezicht in beeld, dan pas de handen.
## Opties na --: --case duel|drie|zijpot|slot  --geen-shots  --ff (versneld: --speed 14). Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Equity = preload("res://core/equity.gd")

class Script_bot:
	extends RefCounted
	var style := 2
	var plan: Callable
	func decide(hand, i: int) -> Dictionary:
		return plan.call(hand, i)

var _case := "duel"
var _ctrl
var _view
var _hud
var _errors: Array = []
var _n := {"straat_dicht": 0, "kans": 0, "geveegd": 0, "los": 0}
var _since := {}          # stoel -> sinds wanneer (ms) zijn inzet stil op zijn plek ligt, met het bedrag
var _runout := false
var _last_shares := {}
var _push_y: Array = []
var _allin_ms := 0
var _eyes := {}
var _banner := ""
var _opened_ms := 0
var _cards_ms: Array = []
var _open := 0
var _order: Array = []
var _shots := 0
var _shot_open := false

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.find("--case") >= 0:
		_case = a[a.find("--case") + 1]
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.cinematic_off = a.find("--geen-shots") >= 0
	Session.num_bots = {"duel": 1, "drie": 2, "zijpot": 3, "slot": 1}[_case]
	Session.start_stack = 1000
	Session.rng_seed = 21
	Engine.max_fps = 60
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	if scn.ctrl == null:
		await process_frame
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	_ctrl.max_hands = 1
	if a.find("--ff") >= 0:
		_ctrl.speed = 3.5
	if _case in ["zijpot", "slot"]:
		_ctrl.table.seats[1].stack = 120
		_ctrl.expected_total = _ctrl.table.total_chips()
	for s in _ctrl.bots:
		var b := Script_bot.new()
		b.plan = _bot
		_ctrl.bots[s] = b
	_ctrl.turn_started.connect(func(seat: int, human: bool, _s: float):
		if human:
			await create_timer(0.4).timeout
			if _ctrl.hand != null and not _ctrl.hand.is_over() and _ctrl.hand.current == seat:
				_ctrl.submit_human(_me(_ctrl.hand)))
	_ctrl.action_taken.connect(func(s: int, e: Dictionary):
		if s == 0 and e["t"] == "allin":
			_allin_ms = Time.get_ticks_msec())
	_ctrl.bets_swept.connect(_on_swept)
	_view.cinema.state_changed.connect(func(on: bool):
		if on and _view.cinema._kind == "allin":
			_shots += 1
			_shot_open = true
		elif not on:
			_shot_open = false)
	_ctrl.showdown.connect(func(h):
		if _shot_open:
			_fail("handen open terwijl het all-in-shot nog loopt")
		_order.append("handen%d" % h.size()))
	_ctrl.board_dealt.connect(func(p, _c): _order.append("straat%d" % p))
	_ctrl.hand_finished.connect(func(_r):
		_order.append("uitslag")
		create_timer(1.5).timeout.connect(_finish))
	create_timer(70.0).timeout.connect(func():
		print("ALLIN TIMEOUT ", _order)
		quit(3))

func _easy(h, i: int) -> Dictionary:
	return {"action": "check" if h.legal_actions(i)["can_check"] else "call"}

func _bot(h, i: int) -> Dictionary:
	if _case == "zijpot" and i == 1 and h.board.is_empty():
		return {"action": "allin"}
	if _case == "slot" and h.board.size() >= 3 and _ctrl.disp_bet[0] > 0:
		return {"action": "allin"}
	return _easy(h, i)

func _me(h) -> Dictionary:
	if _case in ["duel", "slot"] and h.board.size() >= 3 or _case == "drie":
		return {"action": "allin"}
	return _easy(h, 0)

func _fail(m: String) -> void:
	if _errors.size() < 20:
		_errors.append(m)

func _up(c) -> bool:
	return is_instance_valid(c) and c.card >= 0 and c.is_visible_in_tree() and c.global_transform.basis.y.y > 0.0

func _live() -> Array:
	var out: Array = []
	for i in _view.seats.size():
		if not _view.seats[i]["folded"] and not _view.seats[i]["cards"].is_empty():
			out.append(i)
	return out

func _process(_dt: float) -> bool:
	if _view == null or not is_instance_valid(_view) or _ctrl.hand == null or _errors.size() > 15:
		return false
	var now := Time.get_ticks_msec()
	var spd: float = _view.spd()
	# fiches die stil voor de speler liggen, met hun bedrag
	for i in _view.seats.size():
		var d: Dictionary = _view.seats[i]
		var lying: bool = int(_ctrl.disp_bet[i]) > 0 and d["bet"].amount == int(_ctrl.disp_bet[i]) and d["bet"].position.distance_to(d["bet_pos"]) < 0.004 \
				and not d.has("hold") and d["bet"].show_label and not d["bet"].label_muted
		if not lying:
			_since.erase(i)
		elif not _since.has(i):
			_since[i] = now
	var open := 0
	for c in _view.board_cards:
		if _up(c):
			open += 1
	var all_up := true
	for i in _live():
		for c in _view.seats[i]["cards"]:
			all_up = all_up and _up(c)
	if open > _open:
		_cards_ms.append(now)
		if _runout and not all_up:
			_fail("bordkaart %d open terwijl er nog handen dicht liggen" % open)
		if _runout:
			_n["straat_dicht"] += 1
		if _case == "zijpot" and _view.runout.active:
			_fail("handen open terwijl er nog ingezet kan worden")
		_open = open
	if all_up and _opened_ms == 0 and _order.has("handen%d" % _live().size()):
		_opened_ms = now
	_runout = _runout or (_case != "zijpot" and _allin_ms > 0 and _ctrl.hand.is_over())
	# winstkans: alleen met alle handen open, en precies die bij de kaarten die open liggen
	var sh: Dictionary = _view.runout.shares
	if not sh.is_empty() and sh != _last_shares:
		_last_shares = sh.duplicate()
		_n["kans"] += 1
		if not all_up:
			_fail("winstkans terwijl er nog een hand dicht ligt")
		var hands := {}
		for i in _live():
			hands[i] = _ctrl.table.seats[i].hole
		var want := Equity.compute(hands, _ctrl.hand.board.slice(0, open))
		for i in want:
			if absf(want[i] - sh.get(i, -1.0)) > 1e-6:
				_fail("winstkans van stoel %d is %.3f, hoort bij %d kaarten %.3f te zijn" % [i, sh.get(i, -1.0), open, want[i]])
		var shown := 0
		for i in sh:
			if _view.runout._labels.has(i) and _view.runout._labels[i].is_visible_in_tree():
				shown += 1
		if shown != sh.size():
			_fail("winstkans staat bij %d van %d naamplaatjes" % [shown, sh.size()])
	# eigen all-in: de stapel schuift over het vilt, iedereen kijkt, het bedrag komt groot in beeld
	if _allin_ms > 0 and now - _allin_ms < int(2600.0 / spd):
		if _view.seats[0].has("push_node") and is_instance_valid(_view.seats[0]["push_node"]):
			_push_y.append((_view.seats[0]["push_node"] as Node3D).position)
			if _view.moment.box.visible:
				_fail("bedrag in beeld voordat de fiches liggen")
		elif _view.own_gesture() and _view.seats[0]["bet"].amount > 0:
			var at: Vector3 = _view.seats[0]["bet"].position      # in de eigen handen (OwnBody)
			if _push_y.is_empty() or at.distance_to(_push_y[-1]) > 0.002:
				_push_y.append(at)
		if _view.moment.box.visible:
			_banner = _view.moment.amount_l.text
		for i in range(1, _view.seats.size()):
			var g = _view.director.actor(i).gaze_target()
			if g != null and g.distance_to(_view.ship.to_global(_view.SEAT_CAM_POS)) < 0.35:
				_eyes[i] = true
	return false

func _on_swept() -> void:
	if _view.spd() > 1.6:
		return
	var now := Time.get_ticks_msec()
	for i in _view.seats.size():
		# de controller heeft disp_bet al geleegd; wat er vorig frame lag staat in _since
		if int(_ctrl.hand.start_stacks[i]) <= 0 or _view.seats[i]["bet"].amount <= 0:
			continue
		_n["geveegd"] += 1
		if not _since.has(i) or now - int(_since[i]) < int(450.0 / _view.spd()):
			_fail("inzet van stoel %d lag maar %d ms voor het vegen" % [i, now - int(_since.get(i, now))])

func _finish() -> void:
	if _case == "slot" and _view.cinema.enabled() and _shots != 1:
		_fail("%d all-in-shots, verwacht 1" % _shots)
	var want: Array = {"duel": ["straat2", "handen2", "straat3", "straat4", "uitslag"],
		"slot": ["straat2", "handen2", "straat3", "straat4", "uitslag"],
		"drie": ["handen3", "straat2", "straat3", "straat4", "uitslag"],
		"zijpot": ["straat2", "straat3", "straat4", "handen4", "uitslag"]}[_case]
	if _order != want:
		_fail("volgorde %s, verwacht %s" % [str(_order), str(want)])
	if _case != "zijpot":
		if _n["kans"] < (4 if _case == "drie" else 3):
			_fail("winstkans %d keer bijgewerkt" % _n["kans"])
		if not _view.runout.shares.is_empty():
			_fail("winstkans blijft staan na de uitslag")
		# versneld duurt dit maar een paar beelden (op een drukke pc soms nog minder): alleen op gewoon tempo tellen
		if _view.spd() < 1.6 and (_push_y.size() < 8 or (_push_y[0] as Vector3).distance_to(_push_y[-1]) < 0.15):
			_fail("eigen stapel schoof niet zichtbaar (%d beelden)" % _push_y.size())
		if _banner == "":
			_fail("geen bedrag in beeld")
		if _view.spd() < 1.6 and _eyes.size() < _view.seats.size() - 1:
			_fail("%d van %d tegenstanders keken naar de speler" % [_eyes.size(), _view.seats.size() - 1])
		if _view.spd() < 1.6:
			for k in range(1, _cards_ms.size()):
				if _cards_ms[k] - _cards_ms[k - 1] > 400 and _cards_ms[k] - _cards_ms[k - 1] < 1500:
					_fail("te weinig adem tussen twee straten: %d ms" % (_cards_ms[k] - _cards_ms[k - 1]))
	if _view.spd() < 1.6 and _n["geveegd"] == 0:
		_fail("geen geveegde inzet gezien")
	print("ALLIN %s %s volgorde=%s gezien=%s bedrag=%s blikken=%d shots=%d fouten=%d %s" % ["OK" if _errors.is_empty() else "FOUT", _case, str(_order), str(_n), _banner, _eyes.size(), _shots, _errors.size(), "\n  ".join(_errors)])
	quit(0 if _errors.is_empty() else 2)
