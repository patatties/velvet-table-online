extends SceneTree
## Als hands_lab_run.gd, maar voor zelfgemaakte personages (MetaHuman-lichaam): per gezicht, outfit en bouw de handen in rust
## en bij elk gebaar, gemeten aan de echte huid. Zonder de MetaHuman-bestanden doet hij niets.
##   godot_console --headless --path . --script tests/drivers/hands_creator_run.gd -- [seconden] [gezicht:outfit:bouw ...]
const T = preload("res://tests/test_hands.gd")
const Lab = preload("res://tests/hands_lab.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const CreatorBuilder = preload("res://game/avatar/creator_avatar_builder.gd")

class People extends "res://tests/test_hands.gd":
	var look := [3, 1, 50]
	func _actor(_model: int, seed_value := 7):
		var f: Dictionary = Cat.unpack(Cat.default_face(look[0]))
		f["outfit"] = look[1]
		f["build"] = look[2]
		var app = AvatarAppearance.preset_for_model(6)
		app.face = Cat.pack(f)
		var a := Actor.new()
		(Engine.get_main_loop() as SceneTree).root.add_child(a)
		var n: Node3D = CreatorBuilder.new().build(app)
		assert(n.get_meta("creator_body", false))
		if not n.get_meta("creator_body", false):
			push_error("geen MetaHuman-lichaam: %s" % [look])
		a.setup(n, true, seed_value)
		var rim := PackedFloat32Array()
		for k in 13:
			rim.append(Dims.SEAT_RIM)
		a.set_rim(rim)
		a.set_process(false)
		a.cards_local = CARDS
		a.stack_local = STACK
		a.stack_cols = cols()
		return a

	## Per houding en gebaar de diepste en gemiddelde diepte: [naam, {R, L: [gem, max]}].
	func per_stand() -> Array:
		var out := []
		var a = _actor(0)
		var lab := Lab.new()
		lab.setup(a)
		for s in ["rail", "fold", "cards", "mocap"] + GESTURES:
			var g: bool = s in GESTURES
			a._switch_rest(s if not g else "rail")
			a._rest_next = 1.0e9
			for i in 120:
				step(a)
			if g:
				start(a, s)
			var d := {"R": [0.0, 0.0], "L": [0.0, 0.0]}
			var n := 0
			while (n < 240) if not g else ((a._g_tween != null and a._g_tween.is_valid() or n < 30) and n < 600):
				step(a)
				if n % 4 == 0:
					var c: Dictionary = lab.contacts(cols() if not g else [])
					for k in d:
						d[k][0] += c[k]
						d[k][1] = maxf(d[k][1], c[k])
				n += 1
			for k in d:
				d[k][0] /= ceilf(n / 4.0)
			out.append([s, d])
		_free(a)
		return out

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var secs := float(args[0]) if args.size() > 0 else 60.0
	await process_frame
	if not load("res://game/avatar/creator_body.gd").available("m", 1):
		print("geen MetaHuman-lichamen")
		quit()
		return
	var line = load("res://tests/drivers/hands_lab_run.gd")
	var t := People.new()
	for w in (args.slice(1) if args.size() > 1 else ["3:1:50", "3:1:100", "1:1:50"]):
		t.look = [int(w.get_slice(":", 0)), int(w.get_slice(":", 1)), int(w.get_slice(":", 2))]
		for e in t.per_stand():
			print("%s %-8s diepte in mm  R gem %4.1f max %4.1f   L gem %4.1f max %4.1f" % [w, e[0], e[1]["R"][0] * 1000.0, e[1]["R"][1] * 1000.0,
				e[1]["L"][0] * 1000.0, e[1]["L"][1] * 1000.0])
		if secs > 0.0:
			print(w, " rust    ", line._line(t.run_rest(0, secs)))
			print(w, " gebaren ", line._line(t.run_gestures(0)))
	quit()
