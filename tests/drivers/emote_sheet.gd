extends SceneTree
## Beeldreeksen van emotes op vier lichamen (Rocketbox m/v, creator-MetaHuman m/v), zittend of staand: een rij per lichaam.
##   godot --path . --fixed-fps 60 --windowed --position 10000,10000 --audio-driver Dummy --script tests/drivers/emote_sheet.gd \
##     -- --out map --emotes wave,hush|social|win|all [--pose seated|standing] [--bodies rbm,rbf,mhm,mhf] [--frames 6] [--level 1]
##     [--from 0 --to 1] [--angle 25] [--zoom 1.0] [--hat]
## De tafel is een simpele plaat met rand op de echte maten (table_dims.gd).

const App = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Studio = preload("res://game/avatar/avatar_studio.gd")
const Creator = preload("res://game/avatar/creator_catalog.gd")
const Dims = preload("res://game/table_dims.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const T = preload("res://tests/test_hands.gd")

var opt := {"out": "", "emotes": "all", "pose": "seated", "bodies": "rbm,rbf,mhm,mhf", "frames": "6", "level": "1", "from": "0", "to": "1", "angle": "25", "zoom": "1", "hat": ""}

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	for k in a.size():
		if a[k].begins_with("--") and opt.has(a[k].substr(2)):
			opt[a[k].substr(2)] = a[k + 1] if k + 1 < a.size() and not a[k + 1].begins_with("--") else "1"
	_run.call_deferred()

static func look(body: String):
	var f := body.ends_with("f")
	var app = App.preset_for_model(2 if f else 9)
	if body.begins_with("mh"):
		app.face = Creator.pack(Creator.unpack(Creator.default_face(0 if f else 3)))
	return app

func _table() -> Node3D:
	var n := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.03, 0.2, 0.12)
	mat.roughness = 0.95
	var felt := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.8, 0.04, 0.9)
	felt.mesh = bm
	felt.material_override = mat
	felt.position = Vector3(0, Dims.TOP_Y - 0.02, -Dims.SEAT_RIM - 0.45)
	n.add_child(felt)
	var rail := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = Dims.RAIL_R
	cm.height = 1.8
	rail.mesh = cm
	rail.scale = Vector3(Dims.RAIL_FLAT, 1, 1)
	rail.rotation.z = PI * 0.5
	rail.position = Vector3(0, Dims.RAIL_Y, -Dims.SEAT_RIM)
	var lm := StandardMaterial3D.new()
	lm.albedo_color = Color(0.16, 0.07, 0.04)
	lm.roughness = 0.5
	rail.material_override = lm
	n.add_child(rail)
	var chips := ChipStack.new(false)
	chips.set_amount(1000)
	chips.position = T.STACK
	n.add_child(chips)
	return n

func _run() -> void:
	var Social = load("res://game/avatar/avatar_social.gd")
	var sit: bool = opt["pose"] == "seated"
	var studio := Studio.new()
	root.add_child(studio)
	studio.build()
	var list: Array = []
	for d in Social.EMOTES:
		var g: String = "social" if d["e"] in range(200, 300) else ("win" if d["e"] in range(300, 400) else "")
		if d["key"] in opt["emotes"].split(",") or g == opt["emotes"] or (opt["emotes"] == "all" and g != ""):
			list.append(d)
	var n := int(opt["frames"])
	var W := 1920 / n
	var H := W
	var bodies: PackedStringArray = opt["bodies"].split(",")
	root.size = Vector2i(640, 640)
	var sheets := {}
	for d in list:
		sheets[d["key"]] = Image.create(W * n, H * bodies.size(), false, Image.FORMAT_RGB8)
	for bi in bodies.size():
		var seat := Node3D.new()
		studio.turntable.add_child(seat)
		var a := Actor.new()
		seat.add_child(a)
		a.setup(Builder.new().build(look(bodies[bi])), sit, 7)
		if sit:
			seat.add_child(_table())
			var rim := PackedFloat32Array()
			for k in 13:
				rim.append(Dims.SEAT_RIM)
			a.set_rim(rim)
			a.cards_local = T.CARDS
			a.stack_local = T.STACK
			a.stack_cols = T.cols()
		if opt["hat"] != "":
			_test_hat(a)
		var tgt := Vector3(0, 1.12, -0.2) if sit else Vector3(0, 1.28, 0)
		var dist := 2.0 if sit else 2.75
		var ang := deg_to_rad(float(opt["angle"]))
		studio.camera.fov = 30.0 / float(opt["zoom"])
		studio.camera.position = tgt + Vector3(sin(ang) * dist, 0.28, -cos(ang) * dist)
		studio.camera.look_at(tgt, Vector3.UP)
		a.set_rest_gaze(studio.camera.global_position)
		for k in 100:
			await process_frame
		for d in list:
			a.play_emote(d["e"], int(opt["level"]))
			var secs: float = d["secs"] + 0.5
			var t0: float = secs * float(opt["from"])
			var t1: float = secs * float(opt["to"])
			var f := 0
			var real := -1.0
			for k in int(6.5 * 60):
				var t := k / 60.0
				if f < n and t >= t0 + (t1 - t0) * (f + 0.5) / n:
					await RenderingServer.frame_post_draw
					var im := root.get_texture().get_image()
					im.convert(Image.FORMAT_RGB8)
					im.resize(W, H, Image.INTERPOLATE_LANCZOS)
					sheets[d["key"]].blit_rect(im, Rect2i(0, 0, W, H), Vector2i(f * W, bi * H))
					f += 1
				await process_frame
				if real < 0.0 and not a.has_meta(Social.META):
					real = t
				if f >= n and real >= 0.0 and t > real + 1.2:
					break
			print("%s %s: %.2f s (opgegeven %.2f)" % [bodies[bi], d["key"], real, d["secs"]])
		seat.queue_free()
		await process_frame
	DirAccess.make_dir_recursive_absolute(opt["out"])
	for k in sheets:
		sheets[k].save_png("%s/%s_%s%s.png" % [opt["out"], k, opt["pose"], "_hoed" if opt["hat"] != "" else ""])
	quit()

## Proefhoed om "hoed afnemen" te bekijken zonder pakket P4.
func _test_hat(a) -> void:
	var h := Node3D.new()
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.12, 0.1, 0.09)
	for c in [[0.15, 0.15, 0.008, 0.0], [0.095, 0.105, 0.11, 0.055]]:
		var m := MeshInstance3D.new()
		var cy := CylinderMesh.new()
		cy.top_radius = c[0]
		cy.bottom_radius = c[1]
		cy.height = c[2]
		m.mesh = cy
		m.position.y = c[3]
		m.material_override = mat
		h.add_child(m)
	h.position = Vector3(0, 0.085, 0.07)
	h.set_meta("wear_slot", "hat")
	a.rig.head_holder.add_child(h)
