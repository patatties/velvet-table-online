extends SceneTree
## Driver (gestart door test_tricks, headless): fichetrucs in een echte partij. De bots beginnen steeds een truc; hun beurt,
## inzet, check of fold breekt hem af. Telkens moet de fiche meteen weg zijn, en geen truc mag fiches in het spel veranderen.
## Exitcode 0 = goed, 2 = fout.

const Session = preload("res://game/session.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const T = preload("res://tests/test_tricks.gd")
const KEYS := ["chip", "chip_shuffle", "chip", "chip_flip", "chip_spin", "chip", "chip_cut", "chip_pass", "chip", "chip_toss", "chip_vanish"]
const SECS := 115.0             # ruime marge: onder volle CPU-druk lopen minder beelden per seconde

var _ctrl
var _view
var _errors := {}
var _cut := {"beurt": 0, "handeling": 0}
var _began := 0
var _ended := 0
var _total := 0
var _gap := 0.0
var _turn := -1
var _due: Array = []             # [soort, stoel, beeld, was met een truc bezig]
var _orphan := {}                # stoel -> beelden dat er een fiche zonder truc is
var _was := {}

func _initialize() -> void:
	Session.rng_seed = 9
	Session.num_bots = 5
	Session.start_stack = 1000
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.autoplay = 500
	Session.paced = true
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	_ctrl = scn.ctrl
	_view = scn.view
	for i in [2, 4]:             # naast Rocketbox ook MetaHuman-gezichten aan tafel
		var ap = _ctrl.appearances[i].duplicate_app()
		ap.face = Cat.default_face(3 if i == 2 else 0)
		ap.frame = Cat.FACES[3 if i == 2 else 0]["frame"]
		_ctrl.appearances[i] = ap
		_ctrl.appearance_changed.emit(i)
	_ctrl.turn_started.connect(func(s, _h, _t): _turn = s; _due.append(["beurt", s, 0, _was.get(s, false)]))
	_ctrl.action_taken.connect(_on_action)
	_ctrl.hand_finished.connect(func(_r):
		var now: int = _ctrl.table.total_chips()
		if _total > 0 and now != _total:
			_errors["fiches in het spel veranderd"] = now - _total
		_total = now)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < SECS * 1000.0:
		await process_frame
		_frame()
	print("TRICKS begonnen=%d afgemaakt=%d afgebroken=%s grootste ruimte vingerrol=%.1f mm handen=%d" % [_began, _ended, _cut, _gap * 1000.0, _ctrl.hands_played])
	if _began < 15 or _cut["beurt"] < 3 or _cut["handeling"] < 3 or _ended < 2:
		_errors["te weinig gezien"] = 1
	if _gap > 0.006:
		_errors["fiche van de vingerrol los van de hand"] = 1
	print("TRICKS OK" if _errors.is_empty() else "TRICKS FOUT %s" % _errors)
	quit(0 if _errors.is_empty() else 2)

func _actor(i: int):
	var a = _view.seats[i]["actor"]
	return a if is_instance_valid(a) and _view.seats[i]["avatar"].visible else null

func _on_action(s: int, e: Dictionary) -> void:
	_turn = -1
	if s > 0 and not str(e["t"]).begins_with("post_"):
		_due.append(["handeling", s, 0, _was.get(s, false)])

func _frame() -> void:
	for d in _due:
		d[2] += 1
		if d[2] == 2 and d[1] > 0:
			if d[3]:
				_cut[d[0]] += 1
			var a = _actor(d[1])
			if a != null and a.has_meta(Social.META):
				_errors["truc loopt door na %s" % d[0]] = d[1]
			if a != null and _chips(a) > 0:
				_errors["fiche blijft in de hand na %s" % d[0]] = d[1]
			if d[0] == "beurt" and a != null and _turn == d[1] and randf() < 0.7:
				_go(a, d[1])         # een truc tijdens de eigen beurt: de inzet, check of fold zelf breekt hem af
	_due = _due.filter(func(d): return d[2] < 2)
	for i in range(1, _view.seats.size()):
		var a = _actor(i)
		if a == null:
			_was.erase(i)
			continue
		var on: bool = a.has_meta(Social.META)
		var p = a.get_node_or_null("TrickPlayer")
		_orphan[i] = _orphan.get(i, 0) + 1 if _chips(a) > 0 and not on else 0
		if _orphan[i] > 1:
			_errors["fiche zonder truc"] = i
		if a._chip != null:
			_errors["oude vingerrol"] = i
		if on and p != null and p.running() and p.key == "chip" and not p.fail and p.t > 0.0 and p.chips[0].visible and not T.popped(p):
			var g := T.gap(p, p.chips[0])
			if g > 0.006:
				print("TRICKS los: stoel %d niveau %d t=%.2f/%.2f ruimte %.1f mm w=%.2f fiche %s pols %s doel %s rust_vast=%s" % [i, p.level, p.t, p.dur, g * 1000.0, p._w, p.chips[0].transform.origin, p.hand["R"].out(Vector3.ZERO), a.hand_r, a._rest_saved])
			_gap = maxf(_gap, g)
		if _was.get(i, false) and not on and p != null and p.t >= p.dur - 0.05:
			_ended += 1
		_was[i] = on
		if not on and i != _turn and not a.hands_busy() and _due.is_empty() and randf() < 0.02:
			_go(a, i)

func _go(a, i: int) -> void:
	_view.director.on_emote(i, Social.emote_index(KEYS[_began % KEYS.size()]), 1 + _began % 3)
	if a.has_meta(Social.META):
		_began += 1
		_was[i] = true

## Fiches van trucs die nog aan het personage hangen.
func _chips(a) -> int:
	var n := 0
	for c in a.get_children():
		if c is Node3D and String(c.name).contains("TrickChips") and not c.is_queued_for_deletion():
			n += 1
	return n
