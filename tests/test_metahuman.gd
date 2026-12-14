extends "case_base.gd"
## Tests voor de MetaHuman-proef: botnamen (Rocketbox -> UE5), twist-hoek, en de terugval naar Rocketbox als de
## MetaHuman-assets (buiten git, res://assets_private/metahuman/) ontbreken. Met assets wordt ook het rig gebouwd.

const MhRig = preload("res://game/avatar/metahuman_rig.gd")
const MhCatalog = preload("res://game/avatar/metahuman_catalog.gd")
const MhBuilder = preload("res://game/avatar/metahuman_avatar_builder.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")

func test_bone_names() -> void:
	var r = MhRig.new()
	assert_eq(r._bn("Bip01 Pelvis"), "pelvis")
	assert_eq(r._bn("Bip01 Head"), "head")
	assert_eq(r._bn("Bip01 L UpperArm"), "upperarm_l")
	assert_eq(r._bn("Bip01 R Forearm"), "lowerarm_r")
	assert_eq(r._bn("Bip01 R Finger12"), "index_03_r")
	assert_eq(r._bn("Bip01 L Finger0"), "thumb_01_l")
	assert_eq(r._bn("Bip01 L Toe0"), "ball_l")

func test_twist_angle() -> void:
	var ax := Vector3(1, 0, 0)
	assert_true(absf(MhRig.twist_angle(Quaternion(ax, 0.7), ax) - 0.7) < 1e-4, "zuivere twist")
	# swing om een loodrechte as telt niet mee
	var q := Quaternion(Vector3(0, 1, 0), 0.5) * Quaternion(ax, -0.4)
	assert_true(absf(MhRig.twist_angle(q, ax) + 0.4) < 0.05, "twist met swing: %f" % MhRig.twist_angle(q, ax))
	assert_true(absf(MhRig.twist_angle(Quaternion.IDENTITY, ax)) < 1e-6)

func test_attribution_present() -> void:
	assert_true(MhCatalog.ATTRIBUTION.size() >= 2, "Unreal-attributieregels")
	assert_true(MhCatalog.scene_path("x").begins_with("res://assets_private/metahuman/"))

func test_missing_assets_fall_back() -> void:
	assert_eq(MhCatalog.available("bestaat_niet"), false)
	assert_eq(MhBuilder.new().build_id(null, "bestaat_niet"), null, "geen assets -> null (tafel kiest Rocketbox)")

func test_rig_with_assets_if_present() -> void:
	var id := MhCatalog.first_available()
	if id == "":
		assert_true(true, "geen MetaHuman-assets aanwezig: overgeslagen")
		return
	var av: Node3D = MhBuilder.new().build_id(null, id)
	assert_true(av != null, "MetaHuman %s bouwt" % id)
	var a := Actor.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(a)
	a.setup(av, true, 7)
	for i in 10:
		a._update(0.05)
		a.rig.sync(0.05)
	var head: Vector3 = a.rig.bone_root_pos("Bip01 Head")
	assert_gt(head.y, 0.9, "hoofd zittend boven de zitting")
	assert_true(head.y < 1.5, "hoofd zittend niet staand")
	root.remove_child(a)
	a.free()

func test_hybrid_missing_assets_fall_back() -> void:
	var b = MhBuilder.new()
	assert_eq(b.build_for_table(null, "bestaat_niet", ""), null, "geen MetaHuman-assets -> null")
	assert_eq(b.build_for_table(null, "bestaat_niet", "bm01"), null, "hybride zonder assets -> null")

func test_hybrid_if_present() -> void:
	var id := MhCatalog.first_available()
	if id == "" or String(MhCatalog.entry(id).get("body", "")) == "":
		assert_true(true, "geen MetaHuman-assets met Rocketbox-lichaam: overgeslagen")
		return
	var av: Node3D = MhBuilder.new().build_for_table(null, id, "")
	assert_true(av != null, "hybride %s bouwt" % id)
	var sk: Skeleton3D = av.find_child("Skeleton3D", true, false)
	assert_true(sk != null and sk.find_bone("Bip01 Head") >= 0, "Rocketbox-skelet")
	var a := Actor.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(a)
	a.setup(av, true, 7)
	for i in 10:
		a._update(0.05)
		a.rig.sync(0.05)
	var head: Vector3 = a.rig.bone_root_pos("Bip01 Head")
	assert_gt(head.y, 0.9, "hoofd zittend boven de zitting")
	assert_true(head.y < 1.5, "hoofd zittend niet staand")
	root.remove_child(a)
	a.free()
