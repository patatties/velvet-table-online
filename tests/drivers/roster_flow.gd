extends SceneTree
## Driver voor test_roster (headless, VT_ROSTER_FILE gezet): de echte tafel, sessie na sessie, met een speler die
## willekeurig callt, all-in gaat of foldt. Meldt elke vastgelegde stand, zodat de test het proces op elk moment mag afbreken:
##   PLAN <balans> <aan tafel>    komt er nu aan: het proces kan weg zijn voor of nadat dit op schijf staat
##   START <balans> <aan tafel>   na het aanschuiven      HAND <balans> <aan tafel>   na een hand
##   QUIT <balans> <stack>        midden in een hand; daarna sluit het spel gewoon af (-- --quit-after-turns N)
## Met --scene de hele tafelscene (zwaar om te laden), anders alleen de TableController, aangesloten zoals game.gd het doet.

const Session = preload("res://game/session.gd")
const Roster = preload("res://game/store/roster.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const TableController = preload("res://game/table_controller.gd")

var _turns := 0
var _quit_at := -1
var _scn
var _c
var _whole := false
var _rng := RandomNumberGenerator.new()

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var i := args.find("--quit-after-turns")
	_quit_at = int(args[i + 1]) if i >= 0 else -1
	_rng.seed = int(args[args.find("--rng") + 1]) if args.has("--rng") else 1
	create_timer(150.0).timeout.connect(func(): quit(3))      # nooit achterblijven als de test zelf wordt afgebroken
	_whole = args.has("--scene")
	Session.test_mode = true
	Session.fast = true
	Session.num_bots = 3
	Session.start_stack = 2000
	_session()

func _session() -> void:
	await process_frame
	var r = Roster.current()
	if r.broke():
		print("PLAN %d 0" % Roster.START_CHIPS)
		r.refill()
	if _scn != null:
		_scn.queue_free()
		await process_frame
	var before: int = r.chips()
	if _whole:
		_scn = load("res://scenes/table.tscn").instantiate()
		root.add_child(_scn)
		_c = _scn.ctrl
	else:
		_c = TableController.new()
		_scn = _c
		_c.num_bots = 3
		_c.speed = 25.0
		_c.start_stack = Session.start_stack
		_c.human_stack = Bankroll.sit(Session.start_stack)
		_c.setup()
		_c.hand_finished.connect(func(_x): print("PLAN %d %d" % [r.chips(), _c.table.seats[0].stack]))   # voor follow: nog niet vastgelegd
		Bankroll.follow(_c)
		root.add_child(_c)
		_c.start()
	if r.chips() + r.at_table() != before or r.at_table() != mini(before, 2000):
		print("FOUT aanschuiven: %d -> %d + %d" % [before, r.chips(), r.at_table()])
	_say("START", r)
	var c = _c
	c.turn_started.connect(_on_turn)
	c.hand_finished.connect(func(_x): _say("HAND", r))
	c.session_finished.connect(func(_s):
		_say("EINDE", r)
		_session.call_deferred())

func _say(what: String, r) -> void:
	print("%s %d %d" % [what, r.chips(), r.at_table()])

func _on_turn(_seat: int, is_human: bool, _secs: float) -> void:
	if not is_human:
		return
	_turns += 1
	await process_frame
	var c = _c
	if _turns == _quit_at:
		print("QUIT %d %d" % [Roster.current().chips(), c.table.seats[0].stack])
		quit(0)
		return
	var lg: Dictionary = c.hand.legal_actions(0)
	var x := _rng.randf()
	if x < 0.12 and (lg["can_raise"] or lg["can_call"]):
		c.submit_human({"action": "allin"})
	elif lg["can_check"]:
		c.submit_human({"action": "check"})
	elif x < 0.75 and lg["can_call"]:
		c.submit_human({"action": "call"})
	else:
		c.submit_human({"action": "fold"})
