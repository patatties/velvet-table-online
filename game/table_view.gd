extends Node3D
## 3D-presentatie van de tafel: ovale pokertafel, 6 stoelen, kaarten, fiches, avatars, camera's en licht.
## Luistert naar de signalen van de TableController en animeert met Tweens.

const CardNode = preload("card_node.gd")
const ChipStack = preload("chip_stack.gd")

const A := 2.55          # halve breedte van de tafel (x)
const B := 1.40          # halve diepte (z)
const TOP_Y := 0.902     # bovenkant van het vilt
const SLOT_COUNT := 6
const SLOTS_FOR := {1: [0], 2: [0, 3], 3: [0, 2, 4], 4: [0, 1, 3, 5], 5: [0, 1, 2, 4, 5], 6: [0, 1, 2, 3, 4, 5]}
const DECK_POS := Vector3(1.6, TOP_Y + 0.02, 0.0)
const POT_POS := Vector3(0.0, TOP_Y, -0.38)
const BOARD_Z := 0.1
const SEAT_CAM_POS := Vector3(0.0, 2.0, 3.05)
const SEAT_CAM_TARGET := Vector3(0.0, 0.75, -0.4)
const OVERVIEW_POS := Vector3(0.0, 4.1, 3.4)
const OVERVIEW_TARGET := Vector3(0.0, 0.75, 0.1)
const AVATAR_COLORS := [Color(0.30, 0.34, 0.52), Color(0.52, 0.28, 0.26), Color(0.26, 0.45, 0.38), Color(0.55, 0.45, 0.24), Color(0.42, 0.28, 0.50), Color(0.30, 0.42, 0.52)]

var ctrl
var camera: Camera3D
var overview := false
var seats: Array = []          # per stoel: Dictionary met nodes en posities
var board_cards: Array = []
var pot_stack
var dealer_button: Node3D
var _cam_tween: Tween
var _felt_mat: StandardMaterial3D
var _turn_seat := -1

func spd() -> float:
	return ctrl.speed if ctrl != null else 1.0

func _tween() -> Tween:
	var t := create_tween()
	t.set_speed_scale(spd())
	return t

# ------------------------------------------------------------------ opbouw

func setup(controller) -> void:
	ctrl = controller
	_build_environment()
	_build_table()
	_build_seats()
	_build_camera()
	pot_stack = ChipStack.new(true)
	pot_stack.position = POT_POS
	add_child(pot_stack)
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
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _build_environment() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.015, 0.012, 0.014)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.32, 0.26, 0.22)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 1.6
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_light_color = Color(0.05, 0.035, 0.03)
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	# warme spot boven de tafel
	var spot := SpotLight3D.new()
	spot.position = Vector3(0, 3.7, 0.3)
	spot.rotation_degrees = Vector3(-90, 0, 0)
	spot.light_color = Color(1.0, 0.82, 0.6)
	spot.light_energy = 6.5
	spot.spot_range = 7.0
	spot.spot_angle = 62.0
	spot.spot_attenuation = 0.7
	spot.shadow_enabled = true
	add_child(spot)
	# zachte vullamp zodat de avatars niet zwart zijn
	var fill := OmniLight3D.new()
	fill.position = Vector3(0, 2.6, 2.8)
	fill.light_color = Color(0.75, 0.62, 0.55)
	fill.light_energy = 0.9
	fill.omni_range = 7.0
	add_child(fill)
	# vloer
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(24, 24)
	floor_mi.mesh = pm
	floor_mi.material_override = _mat(Color(0.12, 0.05, 0.06), 0.9)
	add_child(floor_mi)

func _oval_tube(a: float, b: float, r: float, y: float, segs := 120, sides := 14) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs + 1:
		var t := TAU * i / segs
		var c := Vector3(a * sin(t), y, b * cos(t))
		var out := Vector3(b * sin(t), 0, a * cos(t)).normalized()
		for j in sides + 1:
			var phi := TAU * j / sides
			var n := out * cos(phi) + Vector3.UP * sin(phi)
			st.set_normal(n)
			st.set_uv(Vector2(float(i) / segs * 10.0, float(j) / sides))
			st.add_vertex(c + n * r)
	for i in segs:
		for j in sides:
			var p := i * (sides + 1) + j
			var q := (i + 1) * (sides + 1) + j
			st.add_index(p)
			st.add_index(p + 1)
			st.add_index(q)
			st.add_index(p + 1)
			st.add_index(q + 1)
			st.add_index(q)
	return st.commit()

func _add_mesh(mesh: Mesh, mat: Material, pos := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.scale = scl
	add_child(mi)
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
	var wood := _mat(Color(0.13, 0.065, 0.04), 0.45)
	var leather := _mat(Color(0.075, 0.035, 0.03), 0.55)
	leather.cull_mode = BaseMaterial3D.CULL_DISABLED
	var brass := _mat(Color(0.86, 0.66, 0.3), 0.28, 1.0)
	brass.cull_mode = BaseMaterial3D.CULL_DISABLED
	_felt_mat = _mat(Color(0.02, 0.17, 0.09), 1.0)
	_felt_mat.rim_enabled = true
	_felt_mat.rim = 0.35
	_felt_mat.rim_tint = 0.6
	var noise := FastNoiseLite.new()
	noise.frequency = 0.9
	var nt := NoiseTexture2D.new()
	nt.noise = noise
	nt.as_normal_map = true
	nt.seamless = true
	nt.width = 256
	nt.height = 256
	_felt_mat.normal_enabled = true
	_felt_mat.normal_texture = nt
	_felt_mat.normal_scale = 0.35
	_felt_mat.uv1_triplanar = true
	_felt_mat.uv1_scale = Vector3(2.5, 2.5, 2.5)
	# houten zijkant en voet
	_add_mesh(_cyl(1.0, 0.1), wood, Vector3(0, 0.82, 0), Vector3(A + 0.1, 1, B + 0.1))
	_add_mesh(_cyl(0.45, 0.78), wood, Vector3(0, 0.45, 0))
	_add_mesh(_cyl(1.0, 0.04), wood, Vector3(0, 0.02, 0), Vector3(1.2, 1, 0.8))
	# vilt
	_add_mesh(_cyl(1.0, 0.04), _felt_mat, Vector3(0, 0.88, 0), Vector3(A - 0.09, 1, B - 0.09))
	# leren rand + messing
	_add_mesh(_oval_tube(A, B, 0.1, 0.9), leather)
	_add_mesh(_oval_tube(A - 0.1, B - 0.1, 0.014, 0.904), brass)
	_add_mesh(_oval_tube(A + 0.095, B + 0.095, 0.012, 0.87), brass)
	# gouden wedlijn op het vilt
	var line := _mat(Color(0.8, 0.62, 0.25), 0.4, 0.8)
	line.cull_mode = BaseMaterial3D.CULL_DISABLED
	_add_mesh(_oval_tube(A * 0.62, B * 0.6, 0.0035, TOP_Y + 0.001, 120, 5), line)
	# logo op het vilt
	var logo := Label3D.new()
	logo.text = "VELVET TABLE"
	logo.font_size = 96
	logo.pixel_size = 0.0035
	logo.modulate = Color(0.55, 0.42, 0.17)
	logo.outline_size = 0
	logo.rotation_degrees = Vector3(-90, 0, 0)
	logo.position = Vector3(0, TOP_Y + 0.002, -0.78)
	logo.shaded = true
	add_child(logo)
	# dealerstapel
	var deck := _add_mesh(BoxMesh.new(), _mat(Color(0.5, 0.07, 0.13), 0.5), DECK_POS - Vector3(0, 0.005, 0), Vector3(0.1, 0.03, 0.14))
	deck.name = "Deck"

func _seat_pos(f: float, theta: float, y := TOP_Y) -> Vector3:
	return Vector3(A * f * sin(theta), y, B * f * cos(theta))

func _build_seats() -> void:
	var n: int = ctrl.table.seats.size()
	var slots: Array = SLOTS_FOR[clampi(n, 1, 6)]
	var chair_mat := _mat(Color(0.20, 0.05, 0.08), 0.5)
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
		# stoel + avatar
		var root := Node3D.new()
		root.position = _seat_pos(1.36, theta, 0.0)
		root.rotation.y = yaw
		add_child(root)
		d["root"] = root
		var seat_box := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.55, 0.07, 0.55)
		seat_box.mesh = bm
		seat_box.material_override = chair_mat
		seat_box.position = Vector3(0, 0.5, 0.08)
		root.add_child(seat_box)
		var back := MeshInstance3D.new()
		var bm2 := BoxMesh.new()
		bm2.size = Vector3(0.55, 0.62, 0.07)
		back.mesh = bm2
		back.material_override = chair_mat
		back.position = Vector3(0, 0.82, 0.36)
		root.add_child(back)
		var post := MeshInstance3D.new()
		post.mesh = _cyl(0.05, 0.5)
		post.material_override = _mat(Color(0.05, 0.04, 0.04), 0.4, 0.6)
		post.position = Vector3(0, 0.25, 0.08)
		root.add_child(post)
		var avatar := Node3D.new()
		root.add_child(avatar)
		var body_mat := _mat(AVATAR_COLORS[slots[i] % AVATAR_COLORS.size()], 0.7)
		var body := MeshInstance3D.new()
		var cap := CapsuleMesh.new()
		cap.radius = 0.2
		cap.height = 0.95
		body.mesh = cap
		body.material_override = body_mat
		body.position = Vector3(0, 0.95, 0.0)
		avatar.add_child(body)
		var head := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.125
		sm.height = 0.25
		head.mesh = sm
		head.material_override = _mat(Color(0.78, 0.62, 0.52), 0.6)
		head.position = Vector3(0, 1.5, -0.01)
		avatar.add_child(head)
		d["avatar"] = avatar
		d["body_mat"] = body_mat
		# naam + stack
		var lbl := Label3D.new()
		lbl.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		lbl.no_depth_test = true
		lbl.pixel_size = 0.0034
		lbl.font_size = 40
		lbl.outline_size = 12
		lbl.modulate = Color(0.95, 0.9, 0.78)
		lbl.position = Vector3(0, 1.85, 0)
		root.add_child(lbl)
		d["label"] = lbl
		# fiches
		var st := ChipStack.new(false)
		st.position = d["stack_pos"]
		add_child(st)
		d["stack"] = st
		var bt := ChipStack.new(true)
		bt.position = d["bet_pos"]
		add_child(bt)
		d["bet"] = bt
		d["cards"] = []
		d["action"] = ""
		d["folded"] = false
		seats.append(d)
	# dealer button
	dealer_button = Node3D.new()
	var puck := MeshInstance3D.new()
	puck.mesh = _cyl(0.04, 0.012)
	puck.material_override = _mat(Color(0.95, 0.93, 0.85), 0.35)
	dealer_button.add_child(puck)
	var dl := Label3D.new()
	dl.text = "D"
	dl.font_size = 64
	dl.pixel_size = 0.0009
	dl.modulate = Color(0.1, 0.05, 0.05)
	dl.outline_size = 0
	dl.rotation_degrees = Vector3(-90, 0, 0)
	dl.position = Vector3(0, 0.0075, 0)
	dealer_button.add_child(dl)
	dealer_button.position = seats[0]["button_pos"] + Vector3(0, 0.006, 0)
	dealer_button.visible = false
	add_child(dealer_button)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.fov = 58.0
	camera.near = 0.05
	camera.far = 60.0
	add_child(camera)
	camera.global_transform = _cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET)
	camera.current = true

func _cam_transform(pos: Vector3, target: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)

func toggle_camera() -> void:
	overview = not overview
	var target := _cam_transform(OVERVIEW_POS, OVERVIEW_TARGET) if overview else _cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET)
	if _cam_tween:
		_cam_tween.kill()
	_cam_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	_cam_tween.tween_property(camera, "global_transform", target, 0.7)
	if overview:
		_cam_flags(true)
	else:
		_cam_tween.tween_callback(func(): _cam_flags(false))

func set_camera(is_overview: bool, instant := false) -> void:
	if overview == is_overview:
		return
	if instant:
		overview = is_overview
		camera.global_transform = _cam_transform(OVERVIEW_POS, OVERVIEW_TARGET) if overview else _cam_transform(SEAT_CAM_POS, SEAT_CAM_TARGET)
		_cam_flags(overview)
	else:
		toggle_camera()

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
	d["label"].visible = i != 0 or overview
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
	add_child(n)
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
		"allin": d["action"] = "ALL-IN"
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

func _on_turn_started(seat: int, _is_human: bool, _secs: float) -> void:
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
	for i in hands:
		for c in seats[i]["cards"]:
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
		add_child(chips)
		var t := _tween()
		t.tween_property(chips, "position", seats[i]["stack_pos"], 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
		t.tween_callback(chips.queue_free)
		seats[i]["action"] = "wint %d" % payouts[i]
	for i in seats.size():
		_refresh_seat(i)
		if payouts[i] > 0:
			seats[i]["label"].modulate = Color(1.0, 0.85, 0.3)

func _cam_flags(is_overview: bool) -> void:
	seats[0]["root"].visible = is_overview
	seats[0]["avatar"].visible = is_overview
	seats[0]["label"].visible = is_overview
