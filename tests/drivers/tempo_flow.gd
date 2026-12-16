extends SceneTree
## Driver: meet het tempo van een tafel in echte tijd, met een vaste seed (dus voor en na een wijziging dezelfde handen).
## De eigen stoel speelt het brein van een bot, met vaste bedenktijd, via de controller (geen invoer naar het bureaublad).
##   godot --path . --audio-driver Dummy --script tests/drivers/tempo_flow.gd -- --data-dir MAP --out BESTAND [opties]
## Opties: --res 960x540 --seed 25 --bots 5 --hands 12 --stack 1000 --short "1:30,3:40" (stoel:fiches bij het begin)
##   --me bot|fold|call|allin (eigen spel) --shots MAP --shot-every S (schermbeelden) --speed-index 0..2 (Game speed)
## Uitvoer per regel: "T <ms> <soort> <json>"; tests/drivers/tempo_report.js telt het op.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const Bot = preload("res://core/bot.gd")
const Voices = preload("res://game/table_voices.gd")

var _ctrl
var _view
var _hud
var _file: FileAccess
var _t0 := 0
var _me
var _mode := "bot"
var _hands := 12
var _shots := ""
var _every := 0.0
var _next := 0.0
var _last := {}
var _cam := Transform3D()
var _off := {}               # stoel -> [plek t.o.v. het hoofd, zichtbaar sinds]
var _frames := 0

func _arg(name: String, dflt: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(name)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else dflt

func _initialize() -> void:
	_file = FileAccess.open(_arg("--out", "tempo.txt"), FileAccess.WRITE)
	var r := _arg("--res", "960x540").split("x")
	Session.window_size = Vector2i(int(r[0]), int(r[1]))
	Session.rng_seed = int(_arg("--seed", "25"))
	Session.num_bots = int(_arg("--bots", "5"))
	Session.start_stack = int(_arg("--stack", "1000"))
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Voices.force = true        # stemmen lopen op de dummy-driver mee: het spel wacht erop, net als echt
	_hands = int(_arg("--hands", "12"))
	_mode = _arg("--me", "bot")
	_shots = _arg("--shots", "")
	_every = float(_arg("--shot-every", "0"))
	seed(Session.rng_seed)
	Settings.load_settings()
	Settings.tempo_index = int(_arg("--speed-index", "1"))
	Settings.apply_test_mode(true)
	create_timer(60.0 * _hands + 60.0).timeout.connect(func(): _ev("TIMEOUT"); quit(3))
	var rr := RandomNumberGenerator.new()
	rr.seed = Session.rng_seed * 7 + 5
	_me = Bot.new(0, rr, "")
	await process_frame            # vanaf hier zit de wortel in de boom
	_t0 = Time.get_ticks_msec()
	node_added.connect(func(n):    # de controller komt in de boom vlak voor hij begint te delen
		if _ctrl == null and n.name == "TableController":
			_hook(n))
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_position(Vector2i(-12000, -12000))
	DisplayServer.window_set_size(Session.window_size)
	_view = scn.view
	_hud = scn.hud

func _hook(ctrl) -> void:
	_ctrl = ctrl
	_ctrl.max_hands = _hands
	for part in _arg("--short", "").split(",", false):
		var s: int = int(part.get_slice(":", 0))
		_ctrl.expected_total += int(part.get_slice(":", 1)) - _ctrl.table.seats[s].stack
		_ctrl.table.seats[s].stack = int(part.get_slice(":", 1))
	_ctrl.hand_started.connect(func(h): _ev("hand", {"stacks": h.start_stacks, "bb": _ctrl.big_blind}))
	_ctrl.turn_started.connect(func(s, human, _x):
		_ev("beurt", {"s": s, "ik": human})
		if human:
			_play())
	_ctrl.action_taken.connect(func(s, e): _ev("doet", {"s": s, "a": e["t"], "n": e.get("amount", 0), "pot": _ctrl.pot_display_total(), "over": _ctrl.disp_stack[s]}))
	_ctrl.board_dealt.connect(func(p, _c): _ev("bord", {"fase": p}))
	_ctrl.showdown.connect(func(h): _ev("open", {"n": h.size()}))
	_ctrl.hand_finished.connect(func(res): _ev("uitslag", {"pay": res["payouts"], "showdown": res.get("showdown", false), "weg": _ctrl.own_folded()}))
	_ctrl.session_finished.connect(func(_s):
		_ev("einde", {"beelden": _frames})
		await create_timer(1.0).timeout
		quit(0))

func _ev(kind: String, data := {}) -> void:
	_file.store_line("T %d %s %s" % [Time.get_ticks_msec() - _t0, kind, JSON.stringify(data)])
	_file.flush()

func _watch(key: String, v) -> void:
	if _last.get(key) != v:
		_last[key] = v
		_ev(key, {"is": v})

func _play() -> void:
	var h = _ctrl.hand
	var lg: Dictionary = h.legal_actions(0)
	var c: Dictionary = _me.decide(h, 0)
	match _mode:
		"fold": c = {"action": "check" if lg["can_check"] else "fold"}
		"call": c = {"action": "check" if lg["can_check"] else "call"}
		"allin": c = {"action": "allin"}
	if not _ctrl._legal(0, c):
		c = {"action": "check" if lg["can_check"] else "fold"}
	await create_timer(1.0 if h.board.is_empty() else 1.6).timeout
	if _ctrl._awaiting_human:
		_ctrl.submit_human(c)

func _process(dt: float) -> bool:
	if _view == null or not is_instance_valid(_view) or _view.plates == null:
		return false
	_frames += 1
	_watch("shot", _view.cinema._kind if _view.cinema.active else "")
	_watch("banner", (_hud.banner_title.text + " / " + _hud.banner_sub.text) if _hud.banner.visible else "")
	_watch("uitbetalen", _view.win_chips.busy())
	_watch("moment", _view.reward.running)
	_jumps(dt)
	if _every > 0.0 and (Time.get_ticks_msec() - _t0) / 1000.0 >= _next:
		_next += _every
		_shoot()
	return false

## Naamplaatjes: verspringen ten opzichte van het eigen hoofd terwijl de camera stilstaat. "sprong": meer dan 12 px in een
## beeld; "verhuist": een andere plek, meer dan 40 px verder dan waar het een halve seconde stond.
func _jumps(dt: float) -> void:
	var cam: Camera3D = _view.camera
	var ct := cam.global_transform
	var still: bool = ct.origin.distance_to(_cam.origin) < 0.02 and ct.basis.get_euler().distance_to(_cam.basis.get_euler()) < 0.004 and not _view.cinema.active
	_cam = ct
	var vp := cam.get_viewport().get_visible_rect().size
	for i in _view.plates.plates.size():
		var p: Dictionary = _view.plates.plates[i]
		var h: Control = p["holder"]
		if not h.visible or not p.has("head") or cam.is_position_behind(p["head"]) or not still:
			_off.erase(i)
			continue
		var hs := cam.unproject_position(p["head"])
		if hs.x < 0.0 or hs.x > vp.x:
			_off.erase(i)
			continue
		var at: Vector2 = h.position + Vector2((p["panel"] as Control).position.x, 0.0)      # op het scherm, en ...
		var off := at - hs                                                             # ... ten opzichte van het hoofd
		if not _off.has(i):
			_off[i] = {"nu": off, "at": at, "rust": at, "los": off, "t": 0.0}
			continue
		var o: Dictionary = _off[i]
		var d: float = minf(off.distance_to(o["nu"]), at.distance_to(o["at"]))
		if d > 12.0 and h.modulate.a > 0.25:
			_ev("sprong", {"s": i, "px": int(d), "dt": snappedf(dt, 0.001), "boven": _view.overview})
		o["t"] = 0.0 if at.distance_to(o["at"]) > 1.5 else float(o["t"]) + dt
		o["nu"] = off
		o["at"] = at
		if o["t"] > 0.4:
			if minf(at.distance_to(o["rust"]), off.distance_to(o["los"])) > 40.0:      # meeschuiven met het hoofd is geen verhuizing
				_ev("verhuist", {"s": i, "px": int(minf(at.distance_to(o["rust"]), off.distance_to(o["los"]))), "van": [int(o["rust"].x), int(o["rust"].y)], "naar": [int(at.x), int(at.y)], "hoofd": [int(hs.x), int(hs.y)], "boven": _view.overview})
			o["rust"] = at
			o["los"] = off

func _shoot() -> void:
	await RenderingServer.frame_post_draw
	var t := Time.get_ticks_msec() - _t0
	var img := root.get_texture().get_image()
	img.save_jpg(_shots.path_join("%07d.jpg" % t), 0.88)
