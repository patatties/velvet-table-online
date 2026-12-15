extends "case_base.gd"
## Vormschuiven, make-up, lengte en schouders van de character creator: neutraal verandert niets, uitersten blijven heel
## (ronde ogen, dichte oogleden, geen scheuren), en de willekeurige gezichten zijn geloofwaardig.

const Cat = preload("res://game/avatar/creator_catalog.gd")
const Head = preload("res://game/avatar/creator_head.gd")
const Shape = preload("res://game/avatar/creator_shape.gd")
const Body = preload("res://game/avatar/creator_body.gd")
const Random = preload("res://game/avatar/creator_random.gd")
const Makeup = preload("res://game/avatar/creator_makeup.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const Dims = preload("res://game/table_dims.gd")
const Lab = preload("hands_lab.gd")

func _skip() -> bool:
	if Builder.creator_available():
		return false
	assert_true(true, "geen MetaHuman-bestanden: overgeslagen")
	return true

func _f(i: int, set := {}) -> Dictionary:
	var f := Cat.unpack(Cat.default_face(i))
	for k in set:
		f[k] = set[k]
	return f

func _look(f: Dictionary):
	var a = App.preset_for_model(6)
	a.face = Cat.clean(Cat.pack(f))
	assert_eq(a.face.is_empty(), false, "geldig gezicht")
	return a

func test_neutraal_is_precies_het_gemengde_hoofd() -> void:
	if _skip():
		return
	for i in Cat.FACES.size():
		var f := _f(i, {"b": (i + 2) % 6, "eyes": 40, "nose": 70, "mouth": 10, "jaw": 55, "head": 30})
		assert_eq(Shape.active(f), false)
		var m: Dictionary = Head.blend(f)
		assert_eq(m.has("pos0"), false, "schuiven doen niet mee")
		var a := Head.data("face_" + Cat.FACES[i]["id"])
		var b := Head.data("face_" + Cat.FACES[f["b"]]["id"])
		assert_true(m["pos"] == Head._mix3(a["pos"], b["pos"], Head._weights(Head.data("topo"), f)), "punten gelijk: " + Cat.FACES[i]["id"])
		assert_true(m["nrm"] == Head._mix3(a["nrm"], b["nrm"], Head._weights(Head.data("topo"), f)), "normalen gelijk")
	# ook de brongegevens mogen nooit veranderen door een bewerkt hoofd
	var before: PackedVector3Array = Head.data("face_vivian")["pos"].duplicate()
	var ext := _f(0)
	for k in Cat.SHAPE_KEYS:
		ext[k] = 100
	Head.blend(ext)
	assert_true(Head.data("face_vivian")["pos"] == before, "bron onaangetast")

func test_neutraal_materiaal_zonder_makeup() -> void:
	if _skip():
		return
	for lite in [false, true]:
		var d: Dictionary = Builder._face_mats(_f(0), lite)
		assert_eq(d["head"].get_shader_parameter("mk_part"), null, "huidshader zonder make-up")
		assert_eq(d["hair"].get_shader_parameter("streak"), null, "geen highlights")
		assert_eq(d.has("eye2"), false, "een oogkleur")
		var e: Dictionary = Builder._face_mats(_f(0, {"lip_color": 4, "eye_color2": 6, "highlight": 40, "highlight_color": 7, "age": 50}), lite)
		assert_eq(e["head"].get_shader_parameter("mk_part"), 1)
		assert_true(e["head"].get_shader_parameter("mk_age_normal") != null, "plooien")
		assert_true(e.has("eye2"))
		assert_eq(e["hair"].get_shader_parameter("streak"), 0.4)
		assert_eq(Builder._body_skin_mat(_f(0, {"lip_color": 4}), e["head"], lite).get_shader_parameter("mk_part"), 0, "geen lippenstift op de armen")

func _tri_ok(m0: Dictionary, m1: Dictionary, ix: PackedInt32Array, what: String) -> void:
	var flips := 0
	var a: PackedVector3Array = m0["pos"]
	var b: PackedVector3Array = m1["pos"]
	for q in range(0, ix.size(), 3):
		var n0 := (a[ix[q + 1]] - a[ix[q]]).cross(a[ix[q + 2]] - a[ix[q]])
		var n1 := (b[ix[q + 1]] - b[ix[q]]).cross(b[ix[q + 2]] - b[ix[q]])
		flips += int(n0.length() > 1e-8 and n0.dot(n1) < 0.0)
	assert_true(flips < 25, "%s: %d omgeklapte driehoeken" % [what, flips])

func test_elke_schuif_blijft_heel() -> void:
	if _skip():
		return
	var d := Shape.fields()
	var weld: PackedInt32Array = d["weld"]
	var ix: PackedInt32Array = d["index"]
	for i in [1, 4]:
		var m0: Dictionary = Head.blend(_f(i), false)
		for k in Cat.SHAPE_KEYS:
			for v in [0, 100]:
				var what := "%s %d op %s" % [k, v, Cat.FACES[i]["id"]]
				var m1: Dictionary = Head.blend(_f(i, {k: v}), false)
				var worst := 0.0
				var gap := 0.0
				var bad := false
				for p in m0["pos"].size():
					var u: Vector3 = m1["pos"][p]
					worst = maxf(worst, u.distance_to(m0["pos"][p]))
					bad = bad or not u.is_finite() or not (m1["nrm"][p] as Vector3).is_finite()
				for p in weld.size():
					gap = maxf(gap, (m1["pos"][p] - m1["pos"][weld[p]]).distance_to(m0["pos"][p] - m0["pos"][weld[p]]))
				assert_eq(bad, false, what)
				assert_true(worst > 0.0015 and worst < 0.014, "%s verschuift %.1f mm" % [what, worst * 1000.0])
				assert_true(gap < 0.0004, "%s: naad open %.2f mm" % [what, gap * 1000.0])
				_tri_ok(m0, m1, ix, what)

func test_knipperen_sluit_nog_net_zo() -> void:
	if _skip():
		return
	var t := Head.data("topo")
	var uv: PackedVector2Array = t["surf"][0]["uv"]
	for i in [0, 4]:
		var base: Dictionary = Head.blend(_f(i))
		for set in [{"eye_size": 100}, {"eye_size": 0}, {"eye_tilt": 100, "eye_space": 0}, {"eye_tilt": 0, "eye_space": 100, "face_width": 100}]:
			var m: Dictionary = Head.blend(_f(i, set))
			var k := 1.0 + Shape.EYE_SIZE * Shape.amount(set, "eye_size")
			var worst := 0.0
			for nm in ["EyeBlinkLeft", "EyeWideLeft"]:
				for p in uv.size():
					if uv[p].x > 0.565 and uv[p].x < 0.672 and uv[p].y > 0.352 and uv[p].y < 0.405:      # ooglid links
						var r0: float = (base["pos"][p] + base["shapes"][nm][0][p] - base["eyes"][0]).length()
						var r1: float = (m["pos"][p] + m["shapes"][nm][0][p] - m["eyes"][0]).length()
						worst = maxf(worst, absf(r1 / k - r0))
			assert_true(worst < 0.0007, "%s: ooglid %.2f mm anders tegen de bol" % [set, worst * 1000.0])
			# de bol zelf: rond, en precies om het oogbot
			for s in t["surf"]:
				if s["name"] == "eyeLeft":
					var off := 0.0
					for j in s["n"]:
						var r0: float = (base["pos"][s["base"] + j] - base["eyes"][0]).length()
						off = maxf(off, absf((m["pos"][s["base"] + j] - m["eyes"][0]).length() - r0 * k))
					assert_true(off < 0.00002, "%s: oogbol vervormd %.3f mm" % [set, off * 1000.0])

func test_alle_uitdrukkingen_blijven() -> void:
	if _skip():
		return
	var f := _f(3)
	for k in Cat.SHAPE_KEYS:
		f[k] = 100
	var n: Node3D = Builder.new().build(_look(f))
	var rig = n.get_meta("rig")
	for sh in Cat.SHAPES:
		assert_true(rig.face.find_blend_shape_by_name(sh) >= 0, "uitdrukking " + sh)
	n.free()

func test_lengte_en_schouders() -> void:
	if _skip() or not Body.available("m", 1):
		return
	for i in [0, 3]:
		var got := {}
		for q in [["n", {}], ["lang", {"height": 100}], ["kort", {"height": 0}], ["breed", {"shoulders": 100}], ["smal", {"shoulders": 0}]]:
			var n: Node3D = Builder.new().build(_look(_f(i, q[1])))
			var sk: Skeleton3D = n.find_child("Skeleton3D", true, false)
			got[q[0]] = [sk.get_bone_global_rest(sk.find_bone("head")).origin.y, absf(sk.get_bone_global_rest(sk.find_bone("upperarm_l")).origin.x),
				sk.get_bone_global_rest(sk.find_bone("hand_l")).origin.distance_to(sk.get_bone_global_rest(sk.find_bone("upperarm_l")).origin),
				sk.get_node("Outfit").mesh.get_aabb().size.x]
			n.free()
		assert_true(absf(got["lang"][0] / got["n"][0] - 1.0 - Body.TALL) < 0.001, "langer")
		assert_true(absf(got["kort"][0] / got["n"][0] - 1.0 + Body.TALL) < 0.001, "korter")
		assert_true(absf(got["breed"][1] - got["n"][1] - Body.SHOULDER) < 0.0001, "breder")
		assert_true(absf(got["smal"][1] - got["n"][1] + Body.SHOULDER) < 0.0001, "smaller")
		assert_true(absf(got["breed"][2] - got["n"][2]) < 0.0001, "arm even lang")
		assert_true(i == 0 or (got["breed"][3] > got["n"][3] and got["n"][3] > got["smal"][3]), "mouwen schuiven mee")

func test_handen_op_tafel_bij_elke_lengte() -> void:
	if _skip() or not Body.available("m", 1):
		return
	for q in [[0, 0, 0], [0, 100, 100], [3, 0, 0], [3, 100, 100]]:
		var a = Actor.new()
		a.setup(Builder.new().build(_look(_f(q[0], {"height": q[1], "shoulders": q[2]}))), true, 7)
		var rim := PackedFloat32Array()
		for k in 13:
			rim.append(Dims.SEAT_RIM)
		a.set_rim(rim)
		a.set_cards(Vector3(0.0, 0.76, -0.43))
		var lab := Lab.new()
		lab.setup(a)
		for kind in ["rail", "fold", "cards"]:
			a._switch_rest(kind)
			a._rest_next = 1e9
			for s in 180:
				a._update(1.0 / 60.0)
				a.rig.sync(1.0 / 60.0)
				if s > 120 and s % 10 == 0:
					lab.contacts()
		var mean: float = lab.res["diep_som"] / maxf(lab.res["n"], 1.0) * 1000.0
		assert_true(mean < 10.0, "%s: handen gemiddeld %.1f mm in het blad (diepst %.1f)" % [q, mean, lab.res["diep_max"] * 1000.0])
		a.mocap._exit_tree()
		a.free()

func test_willekeurig_is_geloofwaardig() -> void:
	var extreme := 0
	var men_painted := 0
	var young_grey := 0
	var fems := 0
	for s in 400:
		var rng := RandomNumberGenerator.new()
		rng.seed = s
		var a := Cat.random_face(rng)
		assert_true(Cat.clean(a) == a, "geldig bij seed %d" % s)
		var f := Cat.unpack(a)
		for k in Cat.SHAPE_KEYS:
			extreme += int(f[k] < 10 or f[k] > 90)
		var fem: bool = Cat.FACES[f["a"]]["frame"] == "f"
		fems += int(fem)
		men_painted += int(not fem and (f["lip_color"] > 0 or f["shadow"] > 0 or f["nails"] > 0))
		young_grey += int(f["hair_color"] >= 9 and f["age"] < 30 and Cat.FACES[f["a"]]["id"] != "walter")
		assert_true(not fem or (f["beard"] == 0 and f["moustache"] == 0), "geen baard op een vrouwengezicht")
	assert_eq(extreme, 0, "geen uiterste vormen")
	assert_eq(men_painted, 0)
	assert_eq(young_grey, 0, "grijs hoort bij de leeftijd")
	assert_true(fems > 120 and fems < 280, "mannen en vrouwen")

func test_sectie_verandert_alleen_zichzelf() -> void:
	var all := []
	for s in Random.SECTIONS:
		all.append_array(s["fields"])
	for p in Cat.PARAMS:
		assert_eq(all.count(p[0]), 1, "veld %s in precies een sectie" % p[0])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var from := Cat.random_face(rng)
	for s in Random.SECTIONS:
		for k in 20:
			var to := Random.section(rng, s["id"], from)
			assert_true(Cat.clean(to) == to, "geldig")
			for i in Cat.PARAMS.size():
				if to[i + 1] != from[i + 1]:
					assert_true((s["fields"] as Array).has(Cat.PARAMS[i][0]), "%s raakt %s" % [s["id"], Cat.PARAMS[i][0]])
			assert_eq(Cat.frame_of(to), Cat.frame_of(from), "zelfde geslacht")
