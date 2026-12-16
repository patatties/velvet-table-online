extends SceneTree
## Driver (door test_cinematic gestart, headless): geen enkele tekst in het spel valt terug op het standaardlettertype van
## Godot. Kijkt naar alles wat in beeld komt: hoofdmenu, aankomst, all-in-shot, runout, grote winst, uitschakeling en het
## eindscherm, met jou een keer als winnaar en een keer als verliezer. Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")

class Caller:
	extends RefCounted
	var style := 2
	func decide(hand, i: int) -> Dictionary:
		return {"action": "allin" if hand.legal_actions(i).get("can_raise", false) else "call"}

var _bad := {}
var _seen := {}
var _ends := {}

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	create_timer(170.0).timeout.connect(func():
		print("LETTERS TIMEOUT ", _ends)
		quit(3))
	node_added.connect(func(n: Node):
		if n is Control or n is Label3D:
			_look.call_deferred(n))
	await process_frame
	Settings.cinematic = true
	var menu = load("res://scenes/main.tscn").instantiate()
	root.add_child(menu)
	await create_timer(0.5).timeout
	menu.queue_free()
	for s in range(1, 12):
		if _ends.size() < 2:
			await _table(s)
	for t in ["Welcome to the table", "Click or press any key to skip", "All-in 1,000"]:
		if not _seen.has(t):
			_bad["niet gezien: " + t] = true
	if _ends.size() < 2:
		_bad["niet als winnaar en als verliezer geeindigd"] = true
	print("LETTERS %s teksten=%d afloop=%s fouten=%d\n  %s" % ["OK" if _bad.is_empty() else "FOUT", _seen.size(), str(_ends.keys()), _bad.size(), "\n  ".join(_bad.keys())])
	quit(0 if _bad.is_empty() else 2)

func _look(n) -> void:
	if not is_instance_valid(n) or not n.is_inside_tree():
		return
	if n is Label3D:
		if n.font == null:
			_bad["Label3D %s" % n.text] = true
		return
	if not (n is Label or n is Button or n is LineEdit or n is RichTextLabel):
		return
	var f: Font = n.get_theme_font("normal_font" if n is RichTextLabel else "font")
	_seen[n.text] = true
	if f == null or f == ThemeDB.fallback_font or f == ThemeDB.get_default_theme().default_font:
		_bad["%s '%s' (%s)" % [n.get_class(), n.text, n.get_parent().name]] = true

func _table(s: int) -> void:
	Session.num_bots = 1
	Session.start_stack = 1000
	Session.rng_seed = s
	Session.arrive = _ends.is_empty()
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	var c = scn.ctrl
	for i in c.bots:
		c.bots[i] = Caller.new()
	c.turn_started.connect(func(seat: int, human: bool, _s: float):
		if human:
			await create_timer(0.2).timeout
			if c.hand != null and not c.hand.is_over() and c.hand.current == seat:
				c.submit_human(Caller.new().decide(c.hand, seat)))
	var over := [""]
	c.hand_finished.connect(func(r: Dictionary): over[0] = "gelijk" if c.disp_stack[0] > 0 and c.disp_stack[1] > 0 else ("winnaar" if c.disp_stack[0] > 0 else "uitgeschakeld"))
	if not _seen.has("All-in 1,000"):
		while c.hand == null:      # zonder lopende hand weigert het spel het shot
			await process_frame
		c.disp_bet[1] = 1000
		scn.view.cinema._last_end_ms = -1000000
		scn.view.cinema.request_allin(1)
		if not scn.view.cinema.active:
			_bad["het all-in-shot startte niet"] = true
		for k in 3:
			await process_frame
		scn.view.cinema.abort(true)
	while over[0] == "":
		await process_frame
	if over[0] != "gelijk" and not _ends.has(over[0]):
		_ends[over[0]] = true
		var t0 := create_timer(25.0)
		while t0.time_left > 0.0 and not scn.hud.end_panel.visible:
			await process_frame
		await create_timer(0.5).timeout
	await create_timer(3.5).timeout      # lopende gebaren-timers van de director kijken nog naar deze tafel
	scn.queue_free()
	await process_frame
