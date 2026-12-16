extends SceneTree
## Driver (test_bankroll_sessions, headless): echt weg van tafel (change_scene) op allerlei momenten: eigen beurt, een bot die nadenkt,
## dealen, all-in-runout, uitbetaling, het moment na een grote pot. Wat er dan nog wachtte mag niet meer bij de tafel aankloppen, en
## balans + tafel moet kloppen met wat er voor de speler stond. VT_ROSTER_FILE verplicht. Exitcode 0 = goed, 2 = fout.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Roster = preload("res://game/store/roster.gd")
const ScriptErrors = preload("res://tests/script_errors.gd")
## [wachten op dit signaal, zoveel seconden erna weg]
const WHEN := [["turn_started", 0.0], ["turn_started", 0.35], ["action_taken", 0.1], ["bets_swept", 0.05], ["board_dealt", 0.6],
	["showdown", 0.5], ["hand_finished", 0.05], ["hand_finished", 1.0], ["hand_finished", 2.2], ["hand_finished", 4.0]]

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
	Session.num_bots = 3
	Session.paced = true
	Session.speed_override = 3.0            # vlotter, maar wel met wachten op stem en gebaar
	var watch := ScriptErrors.new()
	OS.add_logger(watch)
	create_timer(400.0).timeout.connect(func():
		print("VERTREK TIMEOUT")
		quit(3))
	await process_frame
	var empty := PackedScene.new()
	empty.pack(Node.new())
	var wrong := 0
	for k in WHEN.size():
		var r = Roster.current()
		if r.broke():
			r.refill()
		Session.rng_seed = k + 3
		change_scene_to_file("res://scenes/table.tscn")
		await process_frame
		await process_frame
		var scn = current_scene
		var c = scn.ctrl
		for i in c.bots:
			c.bots[i] = Caller.new()
		var allin: bool = k % 2 == 1
		var hit := [false]
		var began := Time.get_ticks_msec()
		# de speler doet mee; bij het wachten op de eigen beurt blijft hij stil
		c.turn_started.connect(func(_s: int, human: bool, _t: float):
			if human and WHEN[k][0] != "turn_started":
				c.submit_human.call_deferred({"action": "allin" if allin else ("check" if c.hand.legal_actions(c.human_seat)["can_check"] else "call")}))
		var n: int = c.get_signal_list().filter(func(s): return s["name"] == WHEN[k][0])[0]["args"].size()
		var on := func(): hit[0] = WHEN[k][0] != "turn_started" or c._awaiting_human
		c.connect(WHEN[k][0], (func(): on.call.call_deferred()).unbind(n) if n > 0 else on)
		while not hit[0] and not c.finished:
			await process_frame
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < WHEN[k][1] * 1000.0:
			await process_frame
		var want: int = r.chips() + (c.table.seats[0].stack if r.at_table() > 0 else 0)
		print("WEG %s hand %d na %d ms" % [WHEN[k], c.hands_played, Time.get_ticks_msec() - began])
		change_scene_to_packed(empty)
		for i in 4:
			await process_frame
		if r.chips() != want or r.at_table() != 0:
			wrong += 1
			print("FICHES %s: %d + %d, verwacht %d" % [WHEN[k], r.chips(), r.at_table(), want])
	await create_timer(5.0).timeout
	var bad := watch.take()
	print("VERTREK %s fouten=%d fiches fout=%d\n  %s" % ["OK" if bad.is_empty() and wrong == 0 else "FOUT", bad.size(), wrong, "\n  ".join(bad)])
	quit(0 if bad.is_empty() and wrong == 0 else 2)
