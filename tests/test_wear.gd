extends "case_base.gd"
## Accessoires: elk item bouwt en zit op elk lichaam, niets steekt door een hoed, het blijft binnen het budget, en een
## kaartbeschermer ligt alleen op dichte kaarten.

const Items = preload("res://game/store/item_catalog.gd")
const App = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const RbCat = preload("res://game/avatar/rocketbox_catalog.gd")
const Wear = preload("res://game/avatar/wear/wear.gd")
const Hat = preload("res://game/avatar/wear/wear_hat.gd")
const Fit = preload("res://game/avatar/wear/wear_fit.gd")
const Geo = preload("res://game/avatar/wear/wear_geo.gd")
const Guards = preload("res://game/avatar/wear/card_guards.gd")
const BotWear = preload("res://game/avatar/wear/bot_wear.gd")
const Dims = preload("res://game/table_dims.gd")

const MAX_TRIS := 45000              # alles tegelijk, inclusief fijne handschoenen op een MetaHuman
const MAX_LO := 12000

## De twaalf Rocketbox-lichamen en, als de bestanden er zijn, de zes gezichten op hun eigen lichaam.
func _people() -> Array:
	var out: Array = []
	for i in 12:
		if RbCat.available(i):
			var a = App.new()
			a.model = i
			out.append(a)
	if Builder.creator_available():
		for i in Cat.FACES.size():
			var a = App.new()
			a.face = Cat.default_face(i)
			out.append(a)
	return out

func _who(a) -> String:
	return "gezicht %d" % Cat.unpack(a.face)["a"] if a.has_face() else "model %d" % a.model

func _look(id: String) -> Array:
	var it: Dictionary = Items.by_id(id)
	return [it["kind"], it["data"]["look"]]

func test_elk_item_past_op_elk_lichaam() -> void:
	var items := Items.ITEMS.filter(func(it): return it["n"] < 300 and it["data"].has("look") and it["kind"] != "card_guard")
	assert_true(items.size() >= 25, "genoeg items")
	for a in _people():
		var root: Node3D = Builder.new().build(a)
		var rig = root.get_meta("rig")
		var skel: Skeleton3D = rig.skel
		var hidden := 0
		for it in items:
			# de zes gezichten delen twee lichamen: alles onder de kin hoeft maar een keer per lichaam
			if a.has_face() and not Cat.unpack(a.face)["a"] in [0, 3] and not it["kind"] in ["glasses", "hat", "earrings"]:
				continue
			var mi: MeshInstance3D = Wear.put(root, {it["kind"]: it["data"]["look"]})
			var what: String = it["id"] + " op " + _who(a)
			if mi == null:
				hidden += 1
				assert_true(it["kind"] in ["necklace", "earrings", "brooch"], what + " ontbreekt")
				continue
			assert_true(mi.mesh.get_surface_count() <= 2, what + ": tekenopdrachten")
			var ar: Array = mi.mesh.surface_get_arrays(0)
			var v: PackedVector3Array = ar[Mesh.ARRAY_VERTEX]
			var box := AABB(v[0], Vector3.ZERO)
			var fine := true
			for p in v:
				fine = fine and p.is_finite()
				box = box.expand(p)
			assert_true(fine, what + ": geldige punten")
			var near: String = {"glasses": "Bip01 Head", "hat": "Bip01 Head", "earrings": "Bip01 Head", "necklace": "Bip01 Neck", "brooch": "Bip01 Neck",
				"watch": "Bip01 L Hand", "ring": "Bip01 R Hand", "bracelet": "Bip01 R Hand", "gloves": "Bip01 Neck"}[it["kind"]]
			var at: Vector3 = skel.get_bone_global_rest(rig._bi(near)).origin
			var reach: float = {"hat": 0.42, "glasses": 0.25, "necklace": 0.26, "brooch": 0.3, "earrings": 0.25, "gloves": 1.4}.get(it["kind"], 0.16)
			assert_true(box.get_center().distance_to(at) < reach, what + ": op zijn plek (%.2f m)" % box.get_center().distance_to(at))
			var we: PackedFloat32Array = ar[Mesh.ARRAY_WEIGHTS]
			var sum := 0.0
			for k in 4:
				sum += we[k]
			assert_true(absf(sum - 1.0) < 0.02, what + ": gewichten")
			mi.free()
		assert_true(hidden <= 5 + 4 + 3, _who(a) + ": te veel items onzichtbaar (%d)" % hidden)
		root.free()

func test_budget_met_alles_aan() -> void:
	for a in _people():
		for e in [["glasses", "shades_pilot"], ["hat", "hat_fedora"], ["earrings", "ear_emerald"], ["necklace", "necklace_riviere"], ["watch", "watch_gold"], ["ring", "ring_emerald"],
				["bracelet", "bracelet_tennis"], ["brooch", "brooch_star"], ["gloves", "gloves_black"]]:
			assert_true(a.set_extra(e[0], Items.by_id(e[1])["n"]), e[1])
		var root: Node3D = Builder.new().build(a)
		var mi: MeshInstance3D = root.get_meta("rig").skel.get_node_or_null("Wear")
		assert_true(mi != null, _who(a) + " draagt iets")
		if mi != null:
			var hi := 0
			var lo := 0
			for s in mi.mesh.get_surface_count():
				hi += mi.mesh.surface_get_array_index_len(s) / 3
				var l: Dictionary = RenderingServer.mesh_get_surface(mi.mesh.get_rid(), s)
				var lods: Array = l.get("lods", [])
				lo += (lods[-1]["index_data"].size() / (2 if l["vertex_count"] <= 65536 else 4) if not lods.is_empty() else l["index_count"]) / 3
			assert_true(mi.mesh.get_surface_count() <= 2, "hooguit twee tekenopdrachten")
			assert_true(hi < MAX_TRIS, "%s: %d driehoeken" % [_who(a), hi])
			if DisplayServer.get_name() != "headless":
				assert_true(lo < MAX_LO, "%s: %d driehoeken op afstand" % [_who(a), lo])
		# tweede keer uit de voorraad: zelfde mesh
		var again: Node3D = Builder.new().build(a)
		assert_true(again.get_meta("rig").skel.get_node("Wear").mesh == mi.mesh, "mesh gedeeld")
		again.free()
		root.free()

## De plaatsing volgt de vormschuiven: bij een smal en een breed hoofd zit alles op een andere plek, maar nog steeds op het lijf.
func test_volgt_de_schuiven() -> void:
	if not Builder.creator_available():
		assert_true(true, "geen MetaHuman-assets aanwezig: overgeslagen")
		return
	for i in [0, 3]:
		var wide: Array = []
		for v in [0, 100]:
			var a = App.new()
			var f: Dictionary = Cat.unpack(Cat.default_face(i))
			for k in ["nose_width", "nose_length", "nose_bridge", "ear_size", "face_width", "height", "shoulders"]:
				f[k] = v
			a.face = Cat.clean(Cat.pack(f))
			var root: Node3D = Builder.new().build(a)
			for e in [["glasses", "classic"], ["earrings", "pearl_stud"], ["hat", "fedora"], ["brooch", "star"], ["watch", "steel"]]:
				var mi: MeshInstance3D = Wear.put(root, {e[0]: e[1]})
				assert_true(mi != null, "%s bij stand %d" % [e[0], v])
				if mi == null:
					continue
				if e[0] in ["glasses", "earrings"]:
					wide.append(mi.mesh.get_aabb().size.x)
				mi.free()
			root.free()
		assert_true(wide.size() == 4 and wide[3] > wide[1] + 0.004, "oorbellen staan verder uit elkaar: %s" % [wide])
		assert_true(wide.size() == 4 and wide[2] > wide[0] + 0.002, "poten van de bril staan wijder: %s" % [wide])

func test_geen_haar_door_de_hoed() -> void:
	var k := 0
	for a in _people():
		k += 1
		for look in [["fedora", "tophat"][k % 2]]:
			var root: Node3D = Builder.new().build(a)
			var rig = root.get_meta("rig")
			var f0 := Fit.new(rig)
			var h: Dictionary = Hat.hat(Geo.new(), f0, look)
			Wear.put(root, {"hat": look})
			var f1 := Fit.new(rig)
			var inv: Transform3D = (h["xf"] as Transform3D).affine_inverse()
			var bad := 0
			for m: MeshInstance3D in rig.skel.find_children("*", "MeshInstance3D", true, false):
				if not m.name in ["Hair", "Head"]:
					continue
				for s in m.mesh.get_surface_count():
					for p: Vector3 in f1.surface(m, s)[0]:
						var q := inv * p
						if q.y > 0.012 and Vector2(q.x, q.z).length() > Fit.ring_at(h["r"], atan2(q.x, q.z)) + 0.002:
							bad += 1
			assert_eq(bad, 0, "%s met %s: punten buiten de hoed" % [_who(a), look])
			root.free()

func test_zonder_accessoires_verandert_er_niets() -> void:
	var a = App.new()
	a.model = 3
	var root: Node3D = Builder.new().build(a)
	if root.has_meta("rig") and "skel" in root.get_meta("rig"):
		assert_true(root.get_meta("rig").skel.get_node_or_null("Wear") == null)
	a.accessories = ["bril"]
	assert_eq(Wear.looks(a), {}, "de huisbril blijft de bestaande bril")
	root.free()

func test_lan_en_bots() -> void:
	var a = App.new()
	a.set_extra("hat", Items.by_id("hat_fedora")["n"])
	a.set_extra("card_guard", Items.by_id("guard_coin")["n"])
	var b = App.from_wire(bytes_to_var(var_to_bytes(a.to_wire())))
	assert_eq(Wear.looks(b), {"hat": "fedora"})
	assert_eq(Wear.look_of(b, "card_guard"), "coin")
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var worn := 0
	var n := 0
	for k in 10:
		for nm in BotWear.STYLE:
			var p = BotWear.dress(App.preset_by_name(nm), rng)
			n += 1
			for slot in Items.SLOTS:
				if Wear.look_of(p, slot) != "":
					worn += 1
					break
	assert_true(worn > n * 0.5 and worn < n, "bots dragen af en toe iets: %d van %d" % [worn, n])
	for nm in BotWear.STYLE:
		assert_true(App.preset_by_name(nm) != null, nm + " bestaat")
		for id in BotWear.STYLE[nm]:
			assert_true(not Items.by_id(id).is_empty(), id + " bestaat")

func test_kaartbeschermer_alleen_op_dichte_kaarten() -> void:
	var y := Dims.TOP_Y
	var cards: Array = []
	for r in 2:
		var c := Node3D.new()
		c.position = Vector3(-0.026 + 0.052 * r, y + 0.002 + 0.002 * r, 0)
		c.rotation.z = PI
		cards.append(c)
	var d := {"cards": cards, "folded": false, "card_pos": [Vector3(-0.026, y, 0), Vector3(0.026, y, 0)]}
	assert_true(Guards.covers(d, false), "dicht op tafel")
	assert_true(not Guards.covers(d, true), "showdown")
	cards[0].rotation.x = -0.5
	cards[0].position.y += 0.012
	assert_true(Guards.covers(d, false), "blijft liggen bij het kijken")
	cards[1].rotation.z = 0.0
	assert_true(not Guards.covers(d, false), "open kaart")
	cards[1].rotation.z = PI
	cards[1].position.x += 0.1
	assert_true(not Guards.covers(d, false), "nog onderweg")
	cards[1].position.x -= 0.1
	d["folded"] = true
	assert_true(not Guards.covers(d, false), "gefold")
	d["folded"] = false
	d["cards"] = []
	assert_true(not Guards.covers(d, false), "geen kaarten")
	for c in cards:
		c.free()
	for it in Items.of_kind("card_guard"):
		if it["data"].has("look"):
			var g := Guards.make(it["data"]["look"])
			var b := g.mesh.get_aabb()
			assert_true(b.position.y > -0.001 and b.size.y < 0.022 and maxf(b.size.x, b.size.z) < 0.046, "%s: maat %s" % [it["id"], b])
			# vrij van de vergrote open kaarten in het bovenaanzicht, hoe de stoel ook staat
			var far := (Guards.HOME - Vector2(0, 0.135)).length() - maxf(b.size.x, b.size.z) * 0.5
			assert_true(far > 0.108, it["id"] + ": ernaast is echt ernaast")
			g.free()

## Stuk voor stuk passen (de store bewaart de losse stukken van het laatste lichaam) geeft precies hetzelfde als alles tegelijk.
func test_stuk_voor_stuk_is_gelijk() -> void:
	var b = Builder.new()
	for a in [_people()[0], _people()[-1]]:
		var ap = a.duplicate_app()
		for id in ["glasses_tortoise", "ring_emerald", "gloves_white", "hat_top"]:     # handschoenen na de ring: die moet dan ruimer
			var it: Dictionary = Items.by_id(id)
			ap.set_extra(it["kind"], it["n"])
			Wear._made.clear()
			var n: Node3D = b.build(ap)
			var step: Dictionary = n.get_meta("wear_made")
			Wear._made.clear()
			Wear._parts_body = ""
			var n2: Node3D = b.build(ap)
			var all: Dictionary = n2.get_meta("wear_made")
			for m in ["mesh", "hat"]:
				assert_true((step[m] == null) == (all[m] == null), "%s %s" % [id, m])
				if step[m] != null and all[m] != null:
					assert_eq(hash(step[m].surface_get_arrays(0)), hash(all[m].surface_get_arrays(0)), "%s %s" % [id, m])
			n.free()
			n2.free()
