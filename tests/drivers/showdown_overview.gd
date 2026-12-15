extends SceneTree
## Driver (wordt door test_autoplay gestart, headless): met "Cinematic camera shots" UIT moet de camera bij elke showdown
## toch naar het bovenaanzicht gaan (TableView.auto_overview("showdown")). Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")

var _view
var _showdowns := 0
var _errors: Array = []

func _initialize() -> void:
	Session.fast = true
	Session.autoplay = 14
	Session.rng_seed = 5
	Session.num_bots = 3
	Session.start_stack = 100
	Session.test_mode = true
	Session.cinematic_off = true
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	var ctrl = scn.ctrl
	_view = scn.view
	if _view.cinema.enabled():
		_errors.append("cinematic hoort uit te staan in deze test")
	ctrl.showdown.connect(func(_h):
		_showdowns += 1
		if not _view.overview:
			_errors.append("showdown %d zonder bovenaanzicht" % _showdowns))
	ctrl.session_finished.connect(func(_s):
		if _showdowns == 0:
			_errors.append("geen enkele showdown gezien")
		if _errors.is_empty():
			print("SHOWDOWNOVERVIEW OK showdowns=%d" % _showdowns)
			quit(0)
		else:
			print("SHOWDOWNOVERVIEW FOUT: %s" % str(_errors))
			quit(2))
	create_timer(90.0).timeout.connect(func():
		print("SHOWDOWNOVERVIEW TIMEOUT")
		quit(3))
