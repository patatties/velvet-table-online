extends SceneTree
## Driver (door test_cinematic gestart, headless): de tafel verlaten direct na een bordkaart. Wat er dan nog gepland stond
## (kaarten bekijken, wegkijken, teleurstelling) mag niet meer bij de verwijderde tafel aankloppen. Exitcode 0 = goed, 2 = fout.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const ScriptErrors = preload("res://tests/script_errors.gd")
const TABLES := 5

var _left := 0

class Caller:
	extends RefCounted
	var style := 2
	func decide(_hand, _i: int) -> Dictionary:
		return {"action": "call"}

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 5
	var watch := ScriptErrors.new()
	OS.add_logger(watch)
	create_timer(120.0).timeout.connect(func():
		print("VERTREK TIMEOUT ", _left)
		quit(3))
	await process_frame
	for s in TABLES:
		Session.rng_seed = s + 1
		var scn = load("res://scenes/table.tscn").instantiate()
		root.add_child(scn)
		var c = scn.ctrl
		for i in c.bots:
			c.bots[i] = Caller.new()
		c.turn_started.connect(func(_seat: int, human: bool, _s: float):
			if human:
				c.submit_human.call_deferred({"action": "call"}))
		var dealt := [false]
		c.board_dealt.connect(func(_p, _c): dealt[0] = true)
		while not dealt[0]:
			await process_frame
		scn.queue_free()
		_left += 1
		await process_frame
	await create_timer(4.5).timeout          # langer dan de langste geplande blik
	var bad := watch.take()
	print("VERTREK %s tafels=%d fouten=%d\n  %s" % ["OK" if bad.is_empty() else "FOUT", _left, bad.size(), "\n  ".join(bad)])
	quit(0 if bad.is_empty() else 2)
