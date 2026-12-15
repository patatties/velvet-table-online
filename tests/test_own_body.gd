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
