extends "case_base.gd"
## Je eigen personage: vanuit je ogen alleen armen, en die komen uit de eigen huid van elk model; handen met de huidkleur
## van het gezicht; onderarmen niet in de leren rand.

const OwnBody = preload("res://game/own_body.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const SkinMatch = preload("res://game/avatar/skin_match.gd")
const T = preload("test_hands.gd")
const Dims = preload("res://game/table_dims.gd")
const NEEDS_TREE := true

func test_armen_uit_elk_model() -> void:
	for i in Catalog.count():
		var inst: Node = load(Catalog.scene_path(i)).instantiate()
		var sk: Skeleton3D = inst.get_node("Skeleton3D")
		var body: MeshInstance3D = sk.get_node("Body")
		var id: String = Catalog.entry(i)["id"]
		var cut = OwnBody.cut_arms(body.mesh, body.skin, sk)
		assert_eq(cut.size(), 2, id + " heeft twee armen")
		var all: int = body.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
		for c in cut:
			var arms: int = c[0].surface_get_arrays(0)[Mesh.ARRAY_INDEX].size()
			assert_true(arms > all * 0.08 and arms < all * 0.45, "%s %s: %d van %d" % [id, c[2], arms, all])
		var head: MeshInstance3D = sk.get_node("Head")
		assert_true(OwnBody.cut_arms(head.mesh, head.skin, sk).is_empty(), id + ": geen hoofd of haar")
		inst.free()

func test_armbotten_ook_met_andere_namen() -> void:
	var sk := Skeleton3D.new()
	for n in ["spine_03", "clavicle_l", "upperarm_l", "lowerarm_l", "hand_l", "index_01_l", "head"]:
		sk.add_bone(n)
	for k in range(1, 6):
		sk.set_bone_parent(k, k - 1)
	sk.set_bone_parent(6, 0)
	assert_true(OwnBody.is_arm_bone(sk, 5) and OwnBody.is_arm_bone(sk, 2), "hand en bovenarm")
	assert_true(not OwnBody.is_arm_bone(sk, 1) and not OwnBody.is_arm_bone(sk, 6), "sleutelbeen en hoofd niet")
	sk.free()

func test_elk_model_heeft_huidkleur() -> void:
	for i in Catalog.count():
		var id: String = Catalog.entry(i)["id"]
		assert_true(SkinMatch.DATA.has(id), id + ": draai tools/match_skin.gd -- --write")

## Huidpunten van de onderarmen (niet de hand) in de leren rand: {"n", "raak", "max" (m)} over `secs` seconden rust.
static func rail_hits(a, secs: float) -> Dictionary:
	var out := {"n": 0, "raak": 0, "max": 0.0}
	var body: MeshInstance3D = a.rig.skel.get_node("Body")
	var sk: Skeleton3D = a.rig.skel
	var arr := body.mesh.surface_get_arrays(0)
	var pos: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES]
	var w: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS]
	var per := bones.size() / pos.size()
	var pts := {"R": [], "L": []}
	for v in pos.size():
		for k in per:
			if w[v * per + k] > 0.6:
				var b := bones[v * per + k]
				var nm := OwnBody._bone_of(body.skin, sk, b)
				for s in pts:
					if v % 3 == 0 and nm >= 0 and sk.get_bone_name(nm) == "Bip01 %s Forearm" % s:
						pts[s].append([nm, body.skin.get_bind_pose(b) * pos[v]])
	for f in int(secs * 60.0):
		a._update(1.0 / 60.0)
		if f % 30 != 0 or f < 120:
			continue
		a.rig.sync()
		var base: Transform3D = a.global_transform.affine_inverse() * sk.global_transform
		for s in pts:
			var deep := 0.0
			for p in pts[s]:
				var q: Vector3 = base * sk.get_bone_global_pose(p[0]) * p[1]
				var u: float = -q.z - a.rim_at(q.x)
				if absf(u) < Dims.RAIL_R and q.y > 0.67:
					deep = maxf(deep, Dims.RAIL_Y + Dims.RAIL_FLAT * sqrt(Dims.RAIL_R * Dims.RAIL_R - u * u) - q.y)
			out["n"] += 1
			out["raak"] += 1 if deep > 0.01 else 0
			out["max"] = maxf(out["max"], deep)
	return out

func test_onderarmen_boven_de_leren_rand() -> void:
	var t = T.new()
	for id in ["bf04", "bf01", "bm05"]:
		for kind in ["rail", "cards"]:
			var a = t._actor(Catalog.index_of(id), 11)
			a.rest_kind = kind
			a._rest_next = 1.0e9
			var r := rail_hits(a, 20.0)
			assert_true(r["raak"] < r["n"] * 0.05 and r["max"] < 0.03, "%s %s: %d van %d, %.0f mm" % [id, kind, r["raak"], r["n"], r["max"] * 1000.0])
			t._free(a)

## Net genoeg van TableView voor OwnBody.
class View extends Node3D:
	class Cinema:
		var active := false
	const SEAT_CAM_POS := Vector3(0, 1.25, 0.9)
	var seats: Array = []
	var rig := Node3D.new()
	var debug_pose = null
	var overview := false
	var cinema := Cinema.new()
	var camera = null
	var camera_mode := ""
	var changes := 0
	var back := 0.2
	func seat_cam_back() -> float:
		return back
	func own_body_changed() -> void:
		changes += 1

func _vis(a, name: String) -> bool:
	return (a.rig.skel.get_node(name) as Node3D).visible

func test_wat_je_van_jezelf_ziet() -> void:
	var t = T.new()
	var a = t._actor(Catalog.index_of("bm05"), 3)
	var v := View.new()
	a.get_parent().add_child(v)
	v.add_child(v.rig)
	a.reparent(v)
	v.seats = [{"root": v, "actor": a, "avatar": a}]
	v.rig.position = v.SEAT_CAM_POS + Vector3(0, 0, 0.4)      # stoelcamera, iets teruggeschoven
	var o := OwnBody.new()
	v.add_child(o)
	o.setup(v)
	assert_true(not o.full() and not _vis(a, "Body") and not _vis(a, "Head"), "vanuit je ogen geen romp, hoofd of haar")
	assert_true(not _vis(a, "OwnArmR") and not _vis(a, "OwnArmL") and not o.busy(), "handen in rust: buiten beeld")
	a.gw_r = 0.5
	o.refresh()
	assert_true(_vis(a, "OwnArmR") and not _vis(a, "OwnArmL") and o.busy(), "alleen de arm die iets doet")
	v.back = 0.9
	o.refresh()
	assert_true(_vis(a, "OwnArmR"), "tijdens een gebaar wisselt het niet")
	a.gw_r = 0.0
	o.refresh()
	a.gw_r = 0.5
	o.refresh()
	assert_true(not _vis(a, "OwnArmR") and not _vis(a, "Body") and not o.hands_seen(), "camera ver weg: geen uitgerekte arm")
	v.back = 0.2
	o.refresh()
	assert_true(not _vis(a, "OwnArmR"), "en ook niet halverwege alsnog")
	a.gw_r = 0.0
	o.refresh()
	a.gw_r = 0.5
	o.refresh()
	assert_true(_vis(a, "OwnArmR"), "weer dichtbij: arm bij het volgende gebaar")
	v.rig.position = Vector3(0, 2.8, 1.5)
	v.overview = true
	o.refresh()
	assert_true(o.full() and _vis(a, "Body") and _vis(a, "Head") and not _vis(a, "OwnArmR"), "bovenaanzicht: helemaal")
	assert_true((a.rig.skel.get_node("Body") as GeometryInstance3D).transparency == 0.0, "niet doorzichtig")
	for k in 120:
		o._process(1.0 / 60.0)
	assert_true(a.recline < 0.01, "bovenaanzicht: eigen personage blijft rechtop (niet achterover achter de stoelrug)")
	assert_true(_vis(a, "Body") and _vis(a, "Head"), "bovenaanzicht: lichaam blijft zichtbaar")
	v.rig.position = v.SEAT_CAM_POS
	v.overview = false
	o.refresh()
	assert_true(not o.full() and not _vis(a, "Head"), "terug in je eigen ogen")
	v.get_parent().remove_child(v)
	v.free()

## Elke camerastand geeft de juiste laag: overview/orbit/compass (ook de zuidelijke stand, dicht bij de eigen stoel)
## tonen het volledige personage; first_person alleen de armen; dynamic de afstandslogica.
func test_eigen_avatar_per_camerastand() -> void:
	var t = T.new()
	var a = t._actor(Catalog.index_of("bm05"), 3)
	var v := View.new()
	a.get_parent().add_child(v)
	v.add_child(v.rig)
	a.reparent(v)
	v.seats = [{"root": v, "actor": a, "avatar": a}]
	var o := OwnBody.new()
	v.add_child(o)
	o.setup(v)
	# camera precies op de eigen ogen: de afstandslogica zou FP kiezen, de camerastand bepaalt het
	v.rig.position = v.SEAT_CAM_POS
	for m in ["overview", "orbit", "west", "east", "north", "south"]:
		v.camera_mode = m
		v.overview = (m == "overview")
		o.refresh()
		assert_true(o.full() and _vis(a, "Body") and _vis(a, "Head") and not _vis(a, "OwnArmR"), "%s: eigen avatar zichtbaar (FULL)" % m)
		assert_true(not a.unseen and not a.first_person, "%s: lichaam niet verborgen" % m)
	v.camera_mode = "first_person"
	v.overview = false
	o.refresh()
	assert_true(not o.full() and not _vis(a, "Body") and not _vis(a, "Head"), "first_person: lichaam verborgen (alleen armen)")
	assert_true(a.first_person and a.unseen, "first_person: actor onzichtbaar voor zichzelf")
	assert_true(o._near() and o.hands_seen(), "first_person: armen mogen in beeld komen bij een gebaar")
	# dynamic: afstandslogica blijft
	v.camera_mode = "dynamic"
	v.rig.position = v.SEAT_CAM_POS
	o.refresh()
	assert_true(not o.full() and not _vis(a, "Body"), "dynamic dichtbij: FP")
	v.rig.position = v.SEAT_CAM_POS + Vector3(0, 0, 0.4)
	o.refresh()
	assert_true(not o.full(), "dynamic iets terug (0,4 m): nog FP")
	v.rig.position = Vector3(0, 2.9, 3.1)
	o.refresh()
	assert_true(o.full() and _vis(a, "Body"), "dynamic ver weg: FULL")
	# en de echte TableView verbindt de stand met own_body.refresh (opnemen in _refresh)
	var src := FileAccess.get_file_as_string("res://game/table_view.gd")
	assert_true(src.contains("own_body.refresh()") and src.contains("camera_mode_changed.emit"), "set_camera_mode werkt own_body bij")
	v.get_parent().remove_child(v)
	v.free()

## Een arm komt en gaat vloeiend, en is bij een shot of het bovenaanzicht meteen weg.
func test_arm_vervaagt_in_plaats_van_aan_uit() -> void:
	var t = T.new()
	var a = t._actor(Catalog.index_of("bm05"), 3)
	var v := View.new()
	a.get_parent().add_child(v)
	v.add_child(v.rig)
	a.reparent(v)
	v.seats = [{"root": v, "actor": a, "avatar": a}]
	v.rig.position = v.SEAT_CAM_POS
	var o := OwnBody.new()
	v.add_child(o)
	o.setup(v)
	var arm := a.rig.skel.get_node("OwnArmR") as GeometryInstance3D
	a.gw_r = 0.5
	var last := 1.0
	for k in 14:
		o._show_arms(1.0 / 60.0)
		assert_true(last - arm.transparency < 0.2 and arm.transparency <= last, "in kleine stapjes zichtbaar")
		last = arm.transparency
	assert_eq(arm.transparency, 0.0, "daarna helemaal dicht")
	a.gw_r = 0.0
	o._show_arms(1.0 / 60.0)
	assert_true(arm.visible and arm.transparency > 0.0, "gaat ook vloeiend weg")
	for k in 14:
		o._show_arms(1.0 / 60.0)
	assert_true(not arm.visible, "en is dan uit")
	a.gw_r = 0.5
	for k in 14:
		o._show_arms(1.0 / 60.0)
	v.cinema.active = true
	o._show_arms(1.0 / 60.0)
	assert_true(not arm.visible, "bij een shot meteen weg")
	v.get_parent().remove_child(v)
	v.free()

## Staat de stoelcamera ver achter de speler, dan loopt de bovenarm door tot onder de beeldrand; dichtbij verandert er niets.
func test_arm_loopt_door_tot_onder_beeld() -> void:
	var Fit = load("res://game/own_arm_fit.gd")
	var t := tan(deg_to_rad(63.0) * 0.5)
	var end: Vector3 = Fit.UNDER
	assert_true(Fit.below(Vector3(0.2, -0.5, -0.3), end, t) == 0.0, "schouder al uit beeld: niets doen")
	var s := Vector3(0.2, -0.2, -0.95)
	var e := Vector3(0.3, -0.3, -1.2)
	var s2: Vector3 = s.lerp(end, Fit.below(s, end, t))
	assert_true(s2.y < s2.z * t * 1.1, "schouder komt onder de beeldrand: %s" % s2)
	var m: Transform3D = Fit.stretch(s, s2, e)
	assert_true((m * e).distance_to(e) < 0.001 and (m * s).distance_to(s2) < 0.001, "elleboog blijft, schouder verhuist")
	assert_true(absf((m.basis * (e - s).cross(Vector3.UP).normalized()).length() - 1.0) < 0.01, "de arm wordt niet dikker of dunner")
	assert_true((Fit.fold(s, Vector3.DOWN) * (s + Vector3(0.05, -0.45, 0))).distance_to(s + Vector3(0.05, 0, 0)) < 0.001, "de zoom vouwt in")

## Handel je terwijl je nog in je kaarten kijkt, dan gaat de arm die niet meedoet uit beeld.
func test_andere_arm_blijft_niet_hangen() -> void:
	var t = T.new()
	var a = t._actor(Catalog.index_of("bm05"), 3)
	a.first_person = true
	a.gw_l = 1.0
	a.gw_r = 1.0
	a.gesture_bet(Vector3(0.17, 0.755, -0.4), Vector3(-0.03, 0.755, -0.55))
	if a._w_tween != null:
		a._w_tween.custom_step(0.5)
	assert_true(a.gw_l < 0.01 and a.gw_r > 0.9, "links weg, rechts bezig: %.2f %.2f" % [a.gw_l, a.gw_r])
	a.queue_free()

## In de stoelcamera zie je je eigen lijf niet: zolang de handen rusten is de houding om de paar beelden genoeg, maar
## een gebaar krijgt elk beeld en de tijd loopt niet achter.
func test_ongezien_lijf_rekent_minder_vaak() -> void:
	var t = T.new()
	var a = t._actor(0)
	a.unseen = true
	var dt := 1.0 / 120.0
	var t0: float = a._t
	var steps := 0
	for k in 40:
		var b: float = a._t
		a._process(dt)
		steps += 1 if a._t > b else 0
	assert_eq(steps, 40 / a.UNSEEN_EVERY, "in rust om de paar beelden")
	assert_true(absf(a._t - t0 - 40 * dt) < 0.001, "de tijd loopt gewoon door")
	a.gw_r = 0.5
	for k in 5:
		var b: float = a._t
		a._process(dt)
		assert_true(a._t > b, "bij een gebaar elk beeld")
	a.free()

func test_eigen_personage_harkt_de_pot_niet() -> void:
	# van achter de eigen ogen stak zijn elleboog als een stomp voor de camera; de fiches schuiven dan gewoon naar de stapel
	var dir = load("res://game/avatar/avatar_director.gd").new()
	assert_true(not dir.wants_rake(0, 500), "stoel 0 harkt niet")
	if dir is Node:
		dir.free()

class NearBody extends Node:
	func hands_seen() -> bool:
		return true

func test_eigen_fiches_schuiven_zonder_arm() -> void:
	# kloppen en folden mag je zien; bij inzetten stak de elleboog voor de camera, over de fiches heen
	var v = load("res://game/table_view.gd").new()
	var nb := NearBody.new()
	v.own_body = nb
	for k in ["call", "bet", "raise", "allin", "post_sb", "post_bb"]:
		assert_true(not v.own_gesture(k), k + ": geen eigen arm")
	nb.free()
	v.free()

## Wat je om pols en vingers draagt zit ook aan je eigen armen. Sieraden gebruiken vrije kanalen (CUSTOM0/1) in het net: zonder
## het goede formaat weigert Godot dat oppervlak en is het horloge vanuit je eigen ogen weg.
func test_sieraden_zitten_aan_je_eigen_armen() -> void:
	const App = preload("res://game/avatar/avatar_appearance.gd")
	const Cat = preload("res://game/avatar/creator_catalog.gd")
	const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
	for face in [-1, 0, 3]:
		var a = App.presets()[0]
		if face >= 0:
			a.face = Cat.default_face(face)
			a.frame = Cat.frame_of(a.face)
		a.set_extra("watch", 142)
		a.set_extra("ring", 152)
		var n: Node3D = Builder.new().build(a)
		(Engine.get_main_loop() as SceneTree).root.add_child(n)
		var worn := 0
		for m in n.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			var sk := mi.get_node_or_null(mi.skeleton) as Skeleton3D
			if sk == null or mi.skin == null or not mi.mesh is ArrayMesh:
				continue
			for c in OwnBody.cut_arms(mi.mesh, mi.skin, sk):
				var what := "gezicht %d, %s %s" % [face, mi.name, c[2]]
				assert_eq(c[0].get_surface_count(), (c[1] as Array).size(), what + ": elk oppervlak kwam mee")
				for k in mini(c[0].get_surface_count(), (c[1] as Array).size()):
					var was: int = mi.mesh.surface_get_format(c[1][k]) & OwnBody.CUSTOM_FORMAT
					assert_eq(c[0].surface_get_format(k) & OwnBody.CUSTOM_FORMAT, was, what + ": zelfde kanalen")
					worn += 1 if was != 0 else 0
		assert_true(worn > 0, "gezicht %d: horloge of ring aan de eigen armen" % face)
		n.free()

## Weglopen van tafel: alle haarkaarten lossen mee op, ook het losse haar van een gemaakt personage.
func test_haar_lost_op_bij_weglopen() -> void:
	const App = preload("res://game/avatar/avatar_appearance.gd")
	const Cat = preload("res://game/avatar/creator_catalog.gd")
	const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
	for s in ["rocketbox_hair", "rocketbox_hair_fringe", "metahuman_hair", "metahuman_hair_fringe"]:
		var code: String = load("res://game/shaders/%s.gdshader" % s).code
		if s.begins_with("metahuman"):
			code += FileAccess.get_file_as_string("res://game/shaders/metahuman_hair.gdshaderinc")
		assert_true(code.contains("instance uniform float gone"), s + ": kent gone")
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-bestanden: los haar overgeslagen")
		return
	var a = App.presets()[0]
	a.face = Cat.default_face(0)
	a.frame = Cat.frame_of(a.face)
	var n: Node3D = Builder.new().build(a)
	(Engine.get_main_loop() as SceneTree).root.add_child(n)
	preload("res://game/avatar/avatar_leave.gd").fade(n, 1.0)
	var hair: GeometryInstance3D = n.find_children("Hair", "MeshInstance3D", true, false)[0]
	assert_eq(hair.get_instance_shader_parameter("gone"), 1.0, "los haar is weg aan het eind van het weglopen")
	n.free()
