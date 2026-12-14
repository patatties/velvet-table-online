extends Node3D
## 3D-presentatie van de tafel op het jachtdek: ovale pokertafel, 6 stoelen, kaarten, fiches, avatars, camera's en licht.
## Luistert naar de signalen van de TableController en animeert met Tweens.

const CardNode = preload("card_node.gd")
const CardArt = preload("card_art.gd")
const ChipStack = preload("chip_stack.gd")
const Yacht = preload("yacht.gd")
const Mats = preload("materials.gd")
const MeshUtil = preload("mesh_util.gd")
const Graphics = preload("graphics.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")
const Cinematic = preload("cinematic.gd")

const A := 2.55          # halve breedte van de tafel (x)
const B := 1.40          # halve diepte (z)
const TOP_Y := 0.902     # bovenkant van het vilt
const SLOT_COUNT := 6
const SLOTS_FOR := {1: [0], 2: [0, 3], 3: [0, 2, 4], 4: [0, 1, 3, 5], 5: [0, 1, 2, 4, 5], 6: [0, 1, 2, 3, 4, 5]}
const DECK_POS := Vector3(1.6, TOP_Y + 0.02, 0.0)
const POT_POS := Vector3(0.0, TOP_Y, -0.38)
const BOARD_Z := 0.1
const SEAT_CAM_POS := Vector3(0.0, 1.86, 3.2)
const SEAT_CAM_TARGET := Vector3(0.0, 0.86, -0.55)
const OVERVIEW_POS := Vector3(0.0, 4.1, 3.4)
const OVERVIEW_TARGET := Vector3(0.0, 0.75, 0.1)
const AVATAR_COLORS := [Color(0.16, 0.19, 0.30), Color(0.34, 0.14, 0.14), Color(0.13, 0.27, 0.22), Color(0.30, 0.24, 0.12), Color(0.24, 0.14, 0.30), Color(0.14, 0.22, 0.30)]
const SKIN_COLORS := [Color(0.78, 0.60, 0.50), Color(0.55, 0.38, 0.28), Color(0.86, 0.70, 0.60), Color(0.42, 0.28, 0.2), Color(0.72, 0.55, 0.42), Color(0.9, 0.75, 0.65)]

var ctrl
var camera: Camera3D
var rig: Node3D
var ship: Node3D
var yacht
var cinema
var overview := false
var seats: Array = []          # per stoel: Dictionary met nodes en posities
var board_cards: Array = []
var pot_stack
var dealer_button: Node3D
var _cam_tween: Tween
var _turn_seat := -1
var _t := 0.0
var _look := Vector2.ZERO
var _look_target := Vector2.ZERO
var _looking := false

func spd() -> float:
	return ctrl.speed if ctrl != null else 1.0

func _tween() -> Tween:
	var t := create_tween()
	t.set_speed_scale(spd())
	return t

# ------------------------------------------------------------------ opbouw

func setup(controller) -> void:
	ctrl = controller
	yacht = Yacht.new()
	yacht.name = "Yacht"
	add_child(yacht)
	yacht.build()
	ship = yacht.ship
	yacht.sway_on = Settings.ship_sway and not Session.no_sway
	yacht.tod_rate = 0.0 if Session.freeze_time else Settings.time_rate()
	yacht.set_time(Session.time_override if Session.time_override >= 0.0 else Settings.start_time())
	CardArt.ensure(self)
	_build_table()
	_build_seats()
	_build_camera()
	Graphics.apply(Session.quality if Session.quality >= 0 else Settings.quality_index, yacht, get_viewport())
	cinema = Cinematic.new()
	cinema.name = "Cinematic"
	add_child(cinema)
	cinema.setup(self)
	pot_stack = ChipStack.new(true)
	pot_stack.position = POT_POS
	ship.add_child(pot_stack)
	ctrl.hand_started.connect(_on_hand_started)
	ctrl.action_taken.connect(_on_action)
	ctrl.bets_swept.connect(_on_swept)
	ctrl.board_dealt.connect(_on_board)
	ctrl.turn_started.connect(_on_turn_started)
	ctrl.turn_ended.connect(_on_turn_ended)
	ctrl.showdown.connect(_on_showdown)
	ctrl.hand_finished.connect(_on_hand_finished)
	for i in seats.size():
		_refresh_seat(i)

func _mat(col: Color, rough := 0.6, metal := 0.0) -> StandardMaterial3D:
	return Mats.std(col, rough, metal)

func _add_mesh(mesh: Mesh, mat: Material, pos := Vector3.ZERO, scl := Vector3.ONE, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	(parent if parent != null else ship).add_child(mi)
	return mi

func _cyl(radius: float, height: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = radius
	c.bottom_radius = radius
	c.height = height
	c.radial_segments = 64
	c.rings = 1
	return c

func _build_table() -> void:
	var wood := Mats.wood(Color(0.06, 0.025, 0.015), Color(0.20, 0.09, 0.045), 0, 50.0, 2.5)
	var wood_v := Mats.wood(Color(0.06, 0.025, 0.015), Color(0.20, 0.09, 0.045), 1, 45.0, 3.0)
	wood_v.set_shader_parameter("clearcoat_amount", 0.5)
	wood_v.set_shader_parameter("roughness_base", 0.5)
	var leather := Mats.leather(Color(0.085, 0.04, 0.032), true)
	var brass := Mats.brass()
	var felt := Mats.felt()
	# houten zijkant (gelakt) en sierlijke voet
	_add_mesh(_cyl(1.0, 0.1), wood, Vector3(0, 0.82, 0), Vector3(A + 0.1, 1, B + 0.1))
	var ped := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.62, 0.0), Vector2(0.62, 0.015), Vector2(0.58, 0.05), Vector2(0.58, 0.05), Vector2(0.30, 0.10),
		Vector2(0.30, 0.10), Vector2(0.22, 0.22), Vector2(0.22, 0.22), Vector2(0.19, 0.5), Vector2(0.19, 0.5), Vector2(0.25, 0.7),
		Vector2(0.25, 0.7), Vector2(0.45, 0.78), Vector2(0.45, 0.78), Vector2(0.45, 0.82), Vector2(0.0, 0.82)])
	_add_mesh(MeshUtil.lathe(ped, 64), wood_v, Vector3(0, 0.0, 0))
	_add_mesh(MeshUtil.lathe(PackedVector2Array([Vector2(0.2, 0.0), Vector2(0.2, 0.0), Vector2(0.235, 0.0), Vector2(0.235, 0.04), Vector2(0.2, 0.04)]), 48), brass, Vector3(0, 0.34, 0))
	_add_mesh(_cyl(1.0, 0.02), brass, Vector3(0, 0.012, 0), Vector3(0.64, 1, 0.64))
	# vilt
	_add_mesh(_cyl(1.0, 0.04), felt, Vector3(0, 0.88, 0), Vector3(A - 0.09, 1, B - 0.09))
	# leren rand met stiknaden + messing biezen
	_add_mesh(MeshUtil.oval_tube(A, B, 0.1, 0.9, 200, 20, 10.0, 0.85), leather)
	_add_mesh(MeshUtil.oval_tube(A - 0.1, B - 0.1, 0.014, 0.904, 200, 10), brass)
	_add_mesh(MeshUtil.oval_tube(A + 0.095, B + 0.095, 0.012, 0.87, 200, 10), brass)
	# gouden wedlijn op het vilt
	var line := _mat(Color(0.8, 0.62, 0.25), 0.4, 0.8)
	line.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh(MeshUtil.oval_tube(A * 0.62, B * 0.6, 0.0035, TOP_Y + 0.001, 160, 5), line)
	# logo op het vilt
	var logo := Label3D.new()
	logo.text = "VELVET TABLE"
	logo.font = Mats.serif_bold()
	logo.font_size = 96
	logo.pixel_size = 0.0034
	logo.modulate = Color(0.62, 0.48, 0.2)
	logo.outline_size = 0
	logo.rotation_degrees = Vector3(-90, 0, 0)
	logo.position = Vector3(0, TOP_Y + 0.002, -0.78)
	logo.shaded = true
	ship.add_child(logo)
	# dealerstapel
	var deck := _add_mesh(MeshUtil.rounded_box(Vector3(0.1, 0.03, 0.14), 0.004, 2), _mat(Color(0.45, 0.05, 0.1), 0.45), DECK_POS - Vector3(0, 0.005, 0))
	deck.name = "Deck"

func _seat_pos(f: float, theta: float, y := TOP_Y) -> Vector3:
	return Vector3(A * f * sin(theta), y, B * f * cos(theta))

func _build_seats() -> void:
	var n: int = ctrl.table.seats.size()
	var slots: Array = SLOTS_FOR[clampi(n, 1, 6)]
	var chair_mat := Mats.leather(Color(0.17, 0.045, 0.06), true, false)
	chair_mat.set_shader_parameter("stitch_v", Vector2(0.12, 0.88))
	chair_mat.set_shader_parameter("stitch_density", 14.0)
	var post_mat := _mat(Color(0.05, 0.04, 0.04), 0.35, 0.7)
	for i in n:
		var theta: float = TAU * slots[i] / SLOT_COUNT
		var out := _seat_pos(1.0, theta, 0.0).normalized()
		var yaw := atan2(out.x, out.z)
		var right := Vector3(out.z, 0, -out.x)
		var d := {}
		d["theta"] = theta
		d["yaw"] = yaw
		d["right"] = right
		d["card_pos"] = [_seat_pos(0.8, theta) - right * 0.08, _seat_pos(0.8, theta) + right * 0.08]
		d["stack_pos"] = _seat_pos(0.66, theta) + right * 0.42
		d["bet_pos"] = _seat_pos(0.52, theta) - right * 0.12
		d["button_pos"] = _seat_pos(0.58, theta) - right * 0.5
		var root := Node3D.new()
		root.position = _seat_pos(1.36, theta, 0.0)
		root.rotation.y = yaw
		ship.add_child(root)
		d["root"] = root
		# stoel: gestoffeerde zitting en rug (leer met naden), messing voet
		_add_mesh(MeshUtil.rounded_box(Vector3(0.6, 0.11, 0.58), 0.04, 5), chair_mat, Vector3(0, 0.5, 0.08), Vector3.ONE, root)
		var back := _add_mesh(MeshUtil.rounded_box(Vector3(0.58, 0.66, 0.11), 0.05, 5), chair_mat, Vector3(0, 0.88, 0.36), Vector3.ONE, root)
		back.rotation_degrees.x = 7.0
		_add_mesh(_cyl(0.035, 0.45), post_mat, Vector3(0, 0.25, 0.08), Vector3.ONE, root)
		_add_mesh(MeshUtil.lathe(PackedVector2Array([Vector2(0, 0), Vector2(0.28, 0), Vector2(0.28, 0.012), Vector2(0.28, 0.012), Vector2(0.06, 0.04), Vector2(0.06, 0.04), Vector2(0, 0.04)]), 32), Mats.brass(), Vector3(0, 0.0, 0.08), Vector3.ONE, root)
		for sx in [-1.0, 1.0]:
			_add_mesh(MeshUtil.rounded_box(Vector3(0.07, 0.05, 0.5), 0.02, 3), chair_mat, Vector3(sx * 0.32, 0.72, 0.1), Vector3.ONE, root)
		# speler: jasje met schouders, hoofd en armen op de rand van de tafel
		var avatar := Node3D.new()
		root.add_child(avatar)
		var cloth := Mats.std(AVATAR_COLORS[slots[i] % AVATAR_COLORS.size()], 0.75)
		cloth.rim_enabled = true
		cloth.rim = 0.2
		cloth.rim_tint = 0.5
		var skin := _mat(SKIN_COLORS[slots[i] % SKIN_COLORS.size()], 0.55)
		var tp := PackedVector2Array([Vector2(0.0, 0.55), Vector2(0.20, 0.56), Vector2(0.23, 0.80), Vector2(0.215, 1.05), Vector2(0.235, 1.26),
			Vector2(0.20, 1.38), Vector2(0.09, 1.43), Vector2(0.06, 1.47), Vector2(0.0, 1.47)])
		_add_mesh(MeshUtil.lathe(tp, 32), cloth, Vector3(0, 0, 0.02), Vector3(1.0, 1.0, 0.72), avatar)
		var head := _add_mesh(_sphere(0.115, 1.12), skin, Vector3(0, 1.6, -0.01), Vector3.ONE, avatar)
		head.rotation_degrees.x = 6
		var hair := _add_mesh(_sphere(0.122, 1.0), Mats.std(Color(0.08, 0.05, 0.04).lerp(Color(0.3, 0.2, 0.1), (i % 3) * 0.3), 0.6), Vector3(0, 1.64, 0.015), Vector3(1.0, 0.85, 1.0), avatar)
		hair.rotation_degrees.x = -8
		for sx in [-1.0, 1.0]:
			var sh := Vector3(sx * 0.25, 1.28, 0.0)
			var hand := Vector3(sx * 0.19, 0.99, -0.56)
			var arm := _add_mesh(_capsule(0.055, 0.7), cloth, (sh + hand) * 0.5, Vector3.ONE, avatar)
			arm.transform.basis = Basis.looking_at(hand - sh, Vector3.UP) * Basis(Vector3.RIGHT, -PI * 0.5)
			_add_mesh(_sphere(0.05, 1.0), skin, hand, Vector3.ONE, avatar)
		d["avatar"] = avatar
		d["body_mat"] = cloth
		# naam + stack
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.font = Mats.serif_bold()
		lbl.pixel_size = 0.0034
		lbl.font_size = 40
		lbl.outline_size = 8
		lbl.outline_modulate = Color(0.02, 0.01, 0.01, 0.85)
		lbl.modulate = Color(0.95, 0.9, 0.78)
		lbl.position = Vector3(0, 1.95, 0)
		root.add_child(lbl)
		d["label"] = lbl
		# fiches
		var st := ChipStack.new(false)
		st.position = d["stack_pos"]
		ship.add_child(st)
		d["stack"] = st
		var bt := ChipStack.new(true)
		bt.position = d["bet_pos"]
		ship.add_child(bt)
		d["bet"] = bt
		d["cards"] = []
		d["action"] = ""
		d["folded"] = false
		seats.append(d)
	# dealer button
	dealer_button = Node3D.new()
	var puck := MeshInstance3D.new()
	puck.mesh = MeshUtil.lathe(PackedVector2Array([Vector2(0.0, -0.006), Vector2(0.04, -0.006), Vector2(0.04, 0.002), Vector2(0.036, 0.006), Vector2(0, 0.006)]), 32)
	puck.material_override = _mat(Color(0.95, 0.93, 0.85), 0.3)
	dealer_button.add_child(puck)
	var dl := Label3D.new()
	dl.text = "D"
	dl.font = Mats.serif_bold()
	dl.font_size = 64
	dl.pixel_size = 0.0009
	dl.modulate = Color(0.1, 0.05, 0.05)
	dl.outline_size = 0
	dl.rotation_degrees = Vector3(-90, 0, 0)
	dl.position = Vector3(0, 0.0075, 0)
	dealer_button.add_child(dl)
	dealer_button.position = seats[0]["button_pos"] + Vector3(0, 0.006, 0)
	dealer_button.visible = false
	ship.add_child(dealer_button)

func _sphere(r: float, yscale: float) -> SphereMesh:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0 * yscale
	s.radial_segments = 32
	s.rings = 16
	return s

func _capsule(r: float, h: float) -> CapsuleMesh:
	var c := CapsuleMesh.new()
	c.radius = r
	c.height = h
	c.radial_segments = 16
	c.rings = 6
	return c

# ------------------------------------------------------------------ camera's

func _build_camera() -> void:
	rig = Node3D.new()
	rig.name = "CameraRig"
	ship.add_child(rig)
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.05
	camera.far = 9000.0
	rig.add_child(camera)
	rig.transform = _cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET)
	camera.current = true

func _cam_transform(pos: Vector3, target: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)

var debug_pose = null   # Transform3D voor testmodus (--view low)

func base_transform() -> Transform3D:
	if debug_pose != null:
		return debug_pose
	return _cam_transform(OVERVIEW_POS, OVERVIEW_TARGET) if overview else _cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET)

func toggle_camera() -> void:
	if cinema != null and cinema.active:
		cinema.abort(true)
	overview = not overview
	_look_target = Vector2.ZERO
	var target := base_transform()
	if _cam_tween:
		_cam_tween.kill()
	var cur := rig.transform
	_cam_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_method(func(w: float): rig.transform = cur.interpolate_with(target, w), 0.0, 1.0, 0.7)
	if overview:
		_cam_flags(true)
	else:
		_cam_tween.tween_callback(func(): _cam_flags(false))

func set_camera(is_overview: bool, instant := false) -> void:
	if overview == is_overview:
		return
	if instant:
		overview = is_overview
		rig.transform = base_transform()
		_cam_flags(overview)
	else:
		toggle_camera()

func show_human_avatar(on: bool) -> void:
	_cam_flags(on)

func _process(delta: float) -> void:
	_t += delta
	if not _looking:
		_look_target = _look_target.lerp(Vector2.ZERO, 1.0 - exp(-1.3 * delta))
	_look = _look.lerp(_look_target, 1.0 - exp(-14.0 * delta))
	var calm := 0.0 if (cinema != null and cinema.active) else 1.0
	var breathe := 1.0 if (Settings.breathing and not Session.no_sway) else 0.0
	var amp := calm * breathe * (0.35 if overview else 1.0)
	var off := Vector3(sin(_t * 0.83) * 0.004, sin(_t * 1.21 + 0.8) * 0.005 + sin(_t * 0.37) * 0.003, sin(_t * 0.61 + 2.0) * 0.004) * amp
	var rot := Vector3(sin(_t * 0.67 + 1.0) * 0.0013 * amp + _look.y * calm, sin(_t * 0.49) * 0.0017 * amp + _look.x * calm, sin(_t * 0.41) * 0.0009 * amp)
	camera.transform = Transform3D(Basis.from_euler(rot), off)

func _unhandled_input(event: InputEvent) -> void:
	if overview or (cinema != null and cinema.active):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_looking = event.pressed
		if not Session.no_input_capture and not Session.test_mode and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if event.pressed else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _looking:
		_look_target.x = clampf(_look_target.x - event.relative.x * 0.0022, -0.62, 0.62)
		_look_target.y = clampf(_look_target.y - event.relative.y * 0.0022, -0.32, 0.38)

# ------------------------------------------------------------------ labels

func _refresh_seat(i: int) -> void:
	var d: Dictionary = seats[i]
	var stack: int = ctrl.disp_stack[i]
	var txt: String = "%s\n%s" % [ctrl.seat_name(i), ChipStack.format_amount(stack)]
	if d["action"] != "":
		txt += "\n" + d["action"]
	elif stack == 0 and ctrl.hand == null:
		txt += "\n"
	d["label"].text = txt
	d["stack"].set_amount(stack)
	var out_of_game: bool = stack == 0 and d["cards"].is_empty()
	d["label"].modulate = Color(0.5, 0.48, 0.45) if (out_of_game or d["folded"]) else (Color(1.0, 0.82, 0.35) if i == _turn_seat else Color(0.95, 0.9, 0.78))
	d["avatar"].visible = (i != 0 or overview) and not out_of_game
	d["label"].visible = (i != 0 or overview) and ctrl.seat_name(i) != ""      # lege netwerkstoel: geen label
	d["root"].visible = i != 0 or overview

# ------------------------------------------------------------------ signalen

func _clear_hand() -> void:
	for d in seats:
		for c in d["cards"]:
			c.queue_free()
		d["cards"] = []
		d["action"] = ""
		d["folded"] = false
		d["bet"].set_amount(0)
	for c in board_cards:
		c.queue_free()
	board_cards = []
	pot_stack.set_amount(0)

func _make_card(c: int) -> Node3D:
	var n := CardNode.new()
	n.set_card(c)
	n.position = DECK_POS + Vector3(0, 0.03, 0)
	n.rotation = Vector3(0, randf_range(-0.5, 0.5), PI)
	ship.add_child(n)
	return n

func _on_hand_started(hand) -> void:
	_clear_hand()
	_turn_seat = -1
	var n := seats.size()
	dealer_button.visible = true
	var tw := _tween()
	tw.tween_property(dealer_button, "position", seats[hand.button]["button_pos"] + Vector3(0, 0.006, 0), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	var delay := 0.1
	for r in 2:
		for k in n:
			var i: int = (hand.button + 1 + k) % n
			var s = hand.seats[i]
			if not s.in_hand:
				continue
			var d: Dictionary = seats[i]
			var card := _make_card(s.hole[r])
			d["cards"].append(card)
			var dest: Vector3 = d["card_pos"][r] + Vector3(0, 0.002 * r, 0)
			var t := _tween()
			t.tween_interval(delay)
			t.tween_property(card, "position", dest, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.parallel().tween_property(card, "rotation:y", d["yaw"] + (0.06 if r == 0 else -0.06), 0.35)
			if i == 0:
				t.tween_interval(0.15)
				t.tween_property(card, "rotation:z", 0.0, 0.3)
			delay += 0.12
	for i in n:
		_refresh_seat(i)

func _on_action(seat: int, entry: Dictionary) -> void:
	var d: Dictionary = seats[seat]
	match entry["t"]:
		"post_sb": d["action"] = "small blind"
		"post_bb": d["action"] = "big blind"
		"fold": d["action"] = "fold"
		"check": d["action"] = "check"
		"call": d["action"] = "call %d" % entry["amount"]
		"bet": d["action"] = "bet %d" % entry["to"]
		"raise": d["action"] = "raise %d" % entry["to"]
		"allin":
			d["action"] = "ALL-IN"
			cinema.request_allin(seat)
	if entry["t"] == "fold":
		d["folded"] = true
		for c in d["cards"]:
			var t := _tween()
			t.tween_property(c, "position", DECK_POS + Vector3(0, 0.03, 0), 0.4).set_trans(Tween.TRANS_QUAD)
			t.tween_callback(func(): c.visible = false)
	var bet: int = ctrl.disp_bet[seat]
	if bet != d["bet"].amount:
		d["bet"].set_amount(bet)
		d["bet"].position = d["stack_pos"]
		var t2 := _tween()
		t2.tween_property(d["bet"], "position", d["bet_pos"], 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_refresh_seat(seat)

func _on_swept() -> void:
	for i in seats.size():
		seats[i]["action"] = ""
		var bs = seats[i]["bet"]
		if bs.amount > 0:
			var t := _tween()
			t.tween_property(bs, "position", POT_POS, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
			t.tween_callback(func():
				bs.set_amount(0)
				bs.position = seats[i]["bet_pos"]
				pot_stack.set_amount(ctrl.disp_pot))
	if ctrl.disp_pot > 0 and pot_stack.amount == 0:
		pot_stack.set_amount(ctrl.disp_pot)
	for i in seats.size():
		_refresh_seat(i)

func _on_board(_phase: int, cards: Array) -> void:
	var delay := 0.0
	for c in cards:
		var idx := board_cards.size()
		var card := _make_card(c)
		board_cards.append(card)
		var dest := Vector3((idx - 2) * 0.2, TOP_Y + 0.002, BOARD_Z)
		var t := _tween()
		t.tween_interval(delay)
		t.tween_property(card, "position", dest, 0.4).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(card, "rotation:y", 0.0, 0.4)
		t.tween_property(card, "rotation:z", 0.0, 0.3)
		delay += 0.2

func _on_turn_started(seat: int, is_human: bool, _secs: float) -> void:
	if is_human and cinema.active:
		cinema.abort(true)
	_turn_seat = seat
	_refresh_seat(seat)
	var mat: StandardMaterial3D = seats[seat]["body_mat"]
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.4, 0.1)
	mat.emission_energy_multiplier = 0.6

func _on_turn_ended(seat: int) -> void:
	_turn_seat = -1
	var mat: StandardMaterial3D = seats[seat]["body_mat"]
	mat.emission_enabled = false
	_refresh_seat(seat)

func _on_showdown(hands: Dictionary) -> void:
	if ctrl.pot_display_total() >= ctrl.big_blind * 6:
		cinema.request_showdown()
	for i in hands:
		var cards: Array = seats[i]["cards"]
		for k in cards.size():
			var c = cards[k]
			# netwerk: kaarten van anderen zijn tot de showdown onbekend (-1); nu pas het echte gezicht
			if c.card < 0 and k < hands[i].size():
				c.set_card(hands[i][k])
			var t := _tween()
			t.tween_property(c, "rotation:z", 0.0, 0.4)

func _on_hand_finished(result: Dictionary) -> void:
	var payouts: Array = result["payouts"]
	var total := 0
	for p in payouts:
		total += p
	pot_stack.set_amount(0)
	for i in payouts.size():
		if payouts[i] <= 0:
			continue
		var chips := ChipStack.new(true)
		chips.set_amount(payouts[i])
		chips.position = POT_POS
		ship.add_child(chips)
		var t := _tween()
		t.tween_property(chips, "position", seats[i]["stack_pos"], 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		t.tween_callback(chips.queue_free)
		seats[i]["action"] = "wint %d" % payouts[i]
	for i in seats.size():
		_refresh_seat(i)
		if payouts[i] > 0:
			seats[i]["label"].modulate = Color(1.0, 0.85, 0.3)
	var best := 0
	for i in payouts.size():
		if payouts[i] > payouts[best]:
			best = i
	if payouts[best] > 0:
		cinema.request_win(best, payouts[best])

func _cam_flags(is_overview: bool) -> void:
	seats[0]["root"].visible = is_overview
	seats[0]["avatar"].visible = is_overview
	seats[0]["label"].visible = is_overview

func yacht_quality() -> int:
	return Graphics.current
