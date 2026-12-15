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

func test_coverage_mipmaps_houden_dunne_haren() -> void:
	# 64x64 met verticale lijnen van 1 texel (dekking 1/8): gewone mipmaps middelen ze weg onder de scissor-drempel
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for x in range(0, 64, 8):
		for y in 64:
			img.set_pixel(x, y, Color(0.1, 0.07, 0.05, 1.0))
	var Imp = load("res://tools/import_metahuman.gd")
	var thr := 0.35
	var t: PortableCompressedTexture2D = Imp._coverage_texture(img, thr)
	assert_eq(t.get_size(), Vector2(64, 64))
	var full: Image = t.get_image()
	assert_true(full.has_mipmaps(), "eigen mipmaps bewaard")
	if full.is_compressed():                      # de import bewaart ze als BC7
		assert_eq(full.decompress(), OK)
	full.convert(Image.FORMAT_RGBA8)
	var naive := img.duplicate() as Image
	naive.generate_mipmaps()
	var lvl := 3                                   # 8x8: elke texel middelt één haar over 8 kolommen
	var ofs := full.get_mipmap_offset(lvl)
	var b := full.get_data().slice(ofs, ofs + 8 * 8 * 4)
	var nb := naive.get_data().slice(naive.get_mipmap_offset(lvl), naive.get_mipmap_offset(lvl) + 8 * 8 * 4)
	assert_gt(Imp._coverage(b, thr), Imp._coverage(nb, thr), "dekking blijft beter staan dan met gewone mipmaps")
	assert_gt(Imp._coverage(b, thr), 0.05, "haren niet verdwenen op mip 3")

func test_naam_hoort_bij_de_metahuman() -> void:
	var id := MhCatalog.first_available()
	var names := ["Isa", "Elena", "Bruno", "Victor"]
	MhCatalog.seat_name_first(names, 0, "bestaat_niet")
	assert_eq(names, ["Isa", "Elena", "Bruno", "Victor"], "onbekend personage: namen ongemoeid")
	MhCatalog.seat_name_first(names, -2, id)
	assert_eq(names, ["Isa", "Elena", "Bruno", "Victor"], "geen MetaHuman-stoel: namen ongemoeid")
	if id != "mh01":
		return
	MhCatalog.seat_name_first(names, 0, id)
	assert_eq(names, ["Victor", "Elena", "Bruno", "Isa"], "de man heet Victor (en krijgt dus een mannenstem)")
	var taken := ["Isa", "Elena", "Bruno"]
	MhCatalog.seat_name_first(taken, 0, id)
	assert_eq(taken[0], "Bruno", "Victor is de speler zelf: een andere mannennaam")

func test_hybride_gezicht_en_manchet() -> void:
	var id := MhCatalog.first_available()
	if id == "" or String(MhCatalog.entry(id).get("body", "")) == "":
		return
	var av: Node3D = MhBuilder.new().build_for_table(null, id, "")
	var a := Actor.new()
	var root := (Engine.get_main_loop() as SceneTree).root
	root.add_child(a)
	a.setup(av, true, 7)
	var rig = a.rig
	var head := av.find_child("Head", true, false) as MeshInstance3D
	assert_true(head != null and (head.layers & MhBuilder.FACE_LAYER) != 0, "gezicht op de gezichtslichtlaag")
	assert_true((head.layers & Actor.AVATAR_LAYER) != 0, "en nog op de personagelaag (tafellicht)")
	# geen enkele Rocketbox-mesh mag het gezichtslicht vangen
	var body := 0
	for n in av.find_children("*", "MeshInstance3D", true, false):
		if n.name.begins_with("Body") and (n.layers & MhBuilder.FACE_LAYER) != 0:
			body += 1
	assert_eq(body, 0, "lijf vangt het gezichtslicht niet")
	# knipperen: ooglid dicht en oogbol iets terug, en weer precies op zijn plek als het oog open is
	var ei: int = rig.skel.find_bone("Bip01 LEye")
	rig.set_lids(0.0)
	assert_gt(rig.face.get_blend_shape_value(rig._bs["EyeBlinkLeft"]), 0.95, "ooglid dicht")
	assert_gt(rig.skel.get_bone_pose_position(ei).distance_to(rig.skel.get_bone_rest(ei).origin), 0.001, "oogbol terug")
	rig.set_eye_dir(0.0, 0.0)
	rig.set_lids(0.86)
	assert_true(rig.skel.get_bone_pose_position(ei).distance_to(rig.skel.get_bone_rest(ei).origin) < 1e-5, "oogbol op zijn plek")
	# praten: de kaak van het MetaHuman-gezicht beweegt
	rig.set_jaw(0.2)
	assert_gt(rig.face.get_blend_shape_value(rig._bs["JawOpen"]), 0.15, "kaak volgt de stem")
	# LOD's van het hoofd blijven na het overzetten bestaan
	var lods := 0
	for s in head.mesh.get_surface_count():
		lods += RenderingServer.mesh_get_surface(head.mesh.get_rid(), s).get("lods", []).size()
	assert_gt(lods, 0, "hoofd heeft LOD's")
	root.remove_child(a)
	a.free()

func test_beurtgloed_gelijk_aan_rocketbox() -> void:
	var id := MhCatalog.first_available()
	if id == "" or String(MhCatalog.entry(id).get("body", "")) == "":
		return
	var App = load("res://game/avatar/avatar_appearance.gd")
	var RbB = load("res://game/avatar/rocketbox_avatar_builder.gd")
	var root := (Engine.get_main_loop() as SceneTree).root
	var seen := []
	for av in [MhBuilder.new().build_for_table(null, id, ""), RbB.new().build(App.preset_by_name("Victor"))]:
		var a := Actor.new()
		root.add_child(a)
		a.setup(av, true, 7)
		a.set_active(true)
		for i in 80:
			a._update(0.05)
		assert_gt(a.rig.cloth_mats.size(), 0, "kleding met beurtgloed")
		var m: ShaderMaterial = a.rig.cloth_mats[0]
		var on := float(m.get_shader_parameter("glow"))
		seen.append([snappedf(on, 0.01), m.get_shader_parameter("glow_color"), m.shader.code.contains("rocketbox_common")])
		a.set_active(false)
		for i in 80:
			a._update(0.05)
		assert_true(float(m.get_shader_parameter("glow")) < 0.005, "gloed weg als hij niet aan de beurt is")
		root.remove_child(a)
		a.free()
	assert_eq(seen[0], seen[1], "MH01 aan zet gloeit even sterk en in dezelfde kleur als een Rocketbox-speler")
	assert_gt(seen[0][0], 0.45, "gloed aan")
