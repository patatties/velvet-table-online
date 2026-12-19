extends SceneTree
## Vaste avatarbeelden voor WP3 (PKR-houdingen/acties), op de echte tafel met vaste seed.
## Draaien (zichtbaar maar op onzichtbare desktop via work/tools/run_hidden.ps1):
##   godot --path . --windowed --position 10000,10000 --audio-driver Dummy --fixed-fps 60 \
##     --script tests/drivers/pkr_motion_shots.gd -- --out <map>
## Maakt: rust.png, check-close.png, bet.png, fold.png, reveal.png, drink.png, peek.png

const Session = preload("res://game/session.gd")
const Dims = preload("res://game/table_dims.gd")

var opt := {"out": "../pkr_avatar_shots"}
var _cam: Camera3D
var _view
var _dir

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for k in args.size():
		if args[k].begins_with("--") and opt.has(args[k].substr(2)):
			opt[args[k].substr(2)] = args[k + 1] if k + 1 < args.size() and not args[k + 1].begins_with("--") else "1"
	_run.call_deferred()

func _frame(n := 1) -> void:
	for i in n:
		await process_frame

func _noop() -> void:
	pass

func _shoot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	if img == null:
		print("SHOT FAIL ", name, " (geen beeld)")
		return
	img.save_png(String(opt["out"]).path_join(name + ".png"))
	print("SHOT ", name, ".png")

func _look(from_local: Vector3, at_local: Vector3, root_node: Node3D, fov := 34.0) -> void:
	var p: Vector3 = root_node.to_global(from_local)
	var t: Vector3 = root_node.to_global(at_local)
	_cam.position = p
	_cam.look_at(t, Vector3.UP)
	_cam.fov = fov

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(String(opt["out"]).simplify_path())
	Session.rng_seed = 12
	Session.num_bots = 5
	Session.start_stack = 1000
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.autoplay = 0
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	root.size = Vector2i(1920, 1080)
	_view = scn.view
	_dir = _view.director
	_dir.set_quiet(true)
	await create_timer(2.6).timeout
	# eigen camera voor de beelden; gameplay/controller staat stil, actoren blijven ademen
	if _view.ctrl != null and _view.ctrl is Node:
		(_view.ctrl as Node).set_process(false)
	_dir.set_quiet(true)
	# HUD/naamplaten weg voor schone avatar-beelden
	for c in scn.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false
	if _view.get("plates") != null and is_instance_valid(_view.plates):
		_view.plates.visible = false
	_cam = Camera3D.new()
	_cam.fov = 34.0
	_cam.near = 0.05
	root.add_child(_cam)
	_cam.current = true
	# stoel 2 (rechtsvoor, duidelijk in beeld)
	var seat: int = 2
	var d: Dictionary = _view.seats[seat]
	var sr: Node3D = d["root"]
	var a = d["actor"]
	var cards_l: Vector3 = (d["card_pos"][0] + d["card_pos"][1]) * 0.5
	var cards_local: Vector3 = sr.to_local(_view.ship.to_global(cards_l))
	var stack_local: Vector3 = sr.to_local(_view.ship.to_global(d["stack_pos"]))
	var bet_local: Vector3 = sr.to_local(_view.ship.to_global(d["bet_pos"]))
	var pot_local: Vector3 = sr.to_local(_view.ship.to_global(_view.POT_POS))
	var opp_local: Vector3 = Vector3(0.35, 1.05, -0.05)
	a.cards_local = cards_local
	a.stack_local = stack_local
	a.set_quiet(true)
	await _frame(45)

	# 1) rust: rusthouding, handen op de rand, rechtop/licht voorover
	_look(Vector3(-0.85, 1.22, -1.35), Vector3(0.0, 0.93, -0.30), sr)
	await _frame(20)
	await _shoot("rust")

	# 2) check: close-up van de tikken op het vilt (2e tik ~0,37 s na start)
	_look(Vector3(0.02, 1.42, -0.92), Vector3(0.05, 0.82, -0.34), sr, 30.0)
	a.set_turn_focus(true)
	await _frame(30)
	a.gesture_check()
	await _frame(21)
	await _shoot("check-close")
	await _frame(70)
	var knocks_done: bool = a._g_tween == null or not a._g_tween.is_valid()

	# 3) bet: fiches van eigen stapel naar voren duwen
	_look(Vector3(-1.05, 1.28, -1.05), Vector3(0.04, 0.90, -0.42), sr)
	await _frame(10)
	a.gesture_bet(stack_local, bet_local)
	await _frame(42)
	await _shoot("bet")
	await _frame(90)

	# 4) fold: kaarten plat wegschuiven, terugleunen
	_look(Vector3(0.95, 1.20, -1.10), Vector3(0.0, 0.90, -0.42), sr)
	await _frame(10)
	a.gesture_fold(cards_local)
	await _frame(26)
	await _shoot("fold")
	await _frame(110)

	# 5) reveal: kaarten tonen, dan naar pot/tegenstander kijken (gematigd)
	_look(Vector3(-0.62, 1.32, -1.32), Vector3(0.0, 0.98, -0.26), sr)
	await _frame(10)
	a.set_turn_focus(false)
	a.gesture_reveal(cards_local, pot_local, opp_local)
	await _frame(20)
	await _shoot("reveal")
	await _frame(110)

	# 6) peek: hand afschermen, kaarthoekje liften
	_look(Vector3(0.48, 1.02, -1.02), Vector3(0.0, 0.90, -0.34), sr, 30.0)
	await _frame(10)
	a.gesture_peek(cards_local)
	await _frame(46)
	await _shoot("peek")
	await _frame(110)

	# 7) drink: glas naar de lip en terug (glas-fix fix-r091)
	_look(Vector3(-0.35, 1.30, -1.05), Vector3(0.12, 1.00, 0.04), sr)
	await _frame(10)
	var ok_drink: bool = a.gesture_drink()
	print("SHOT drink ", "ok" if ok_drink else "GEEN GLAS")
	if ok_drink:
		await _frame(140)
		await _shoot("drink")
		await _frame(180)
	else:
		# zonder glas toch een beeld van de tafel/actor
		await _shoot("drink")
	print("SHOTS OK check_done=", knocks_done, " drink=", ok_drink)
	quit(0)
