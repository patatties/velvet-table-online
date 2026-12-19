extends "case_base.gd"
## Review camera/licht/locatie (VT-083 t/m VT-094): kadrering met uiterste rusthoudingen, vlag/boeien uit de
## hoofdsilhouetten, zon/reflectie, skyline en baai, kozijnkruis, plint/strijklicht, stofdeeltjes en tafelstijl.

const TableView = preload("res://game/table_view.gd")
const SeatCam = preload("res://game/seat_cam.gd")
const Stages = preload("res://game/stages.gd")
const Graphics = preload("res://game/graphics.gd")
const YachtDressing = preload("res://game/env/yacht_dressing.gd")
const YachtScript = preload("res://game/yacht.gd")

func _run(script: String) -> Dictionary:
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", script], out, true)
	return {"code": code, "text": "\n".join(out)}

func test_kadrering_uiterste_rusthoudingen() -> void:
	var r := _run("res://tests/drivers/review_camera_flow.gd")
	assert_eq(r["code"], 0, "exitcode van review_camera_flow: " + r["text"].right(1500))
	assert_true(r["text"].contains("REVIEWCAM OK"), "uiterste rusthoudingen in beeld: " + r["text"].right(1500))
	for line in r["text"].split("\n"):
		if line.contains("SCRIPT ERROR") or line.contains("Parse Error"):
			assert_true(false, "fout in uitvoer: " + line)

func test_attn_points_en_fit_back() -> void:
	var tf := Transform3D(Basis.IDENTITY, Vector3(0, 0, 0))
	var pts := TableView.attn_points(tf)
	assert_true(pts.size() >= 10, "hoofd, achterover, zijwaarts, schouders en handen")
	var xs := []
	for p in pts.slice(0, 8):
		xs.append((p[0] as Vector3).x)
	assert_true(xs.min() <= -0.2 and xs.max() >= 0.2, "breedste schouders meegenomen")
	assert_true(SeatCam.FIT_EDGE <= 0.88, "ruimte aan de rand gereserveerd")
	assert_true(SeatCam.FIT_MAX >= 1.2, "verder terugschuiven mogelijk")
	var eye := Vector3(0, 1.3, 1.0)
	var back := Vector3(0, 0.3, 0.95).normalized()
	var heads := [Vector3(-1.4, 1.35, 0.2), Vector3(1.4, 1.35, 0.2)]
	var b := SeatCam.fit_back(heads, eye, back, 1.0)
	assert_true(b > 0.0 and b <= SeatCam.FIT_MAX, "schuift terug binnen de grens (%.2f)" % b)
	var b2 := SeatCam.fit_back(heads, eye, back, 1.0, 0.92)
	assert_true(b2 <= b, "ruimere rand (0,92) schuift niet verder terug dan 0,86")

func test_vlag_en_reddingsboeien_vrij_van_hoofden() -> void:
	assert_true(YachtDressing.FLAG_X >= 5.0, "vlaggenmast in de vrije strook rechts")
	assert_true(YachtDressing.FLAG_TOP_Y >= 2.4, "vlaggenlijn boven de hoofden")
	assert_true(YachtDressing.SIGNAL_TOP_Y >= 2.0, "signaallijn boven de hoofden")
	var tree := Engine.get_main_loop() as SceneTree
	var y = Stages.make("yacht")
	tree.root.add_child(y)
	y.build()
	var flag: Node3D = y.dressing.get_node_or_null("Flag")
	assert_true(flag != null and flag.position.x >= 4.5 and flag.position.y >= 1.9, "vlag hoog en rechts")
	var bl: Node3D = y.dressing.get_node_or_null("LifebuoyPort")
	var br: Node3D = y.dressing.get_node_or_null("LifebuoyStarboard")
	assert_true(bl != null and bl.position.x <= -4.0, "eerste boei aan de buitenzijde")
	assert_true(br != null and br.position.x >= 5.0, "tweede boei buiten de hoofdgroep")
	tree.root.remove_child(y)
	y.free()

func test_zon_en_dekreflectie() -> void:
	assert_true(YachtScript.SUN_AZIMUTH_DEG >= 30.0, "zon verder naar stuurboord gedraaid")
	var tree := Engine.get_main_loop() as SceneTree
	var y = Stages.make("yacht")
	tree.root.add_child(y)
	y.build()
	assert_true(y.ship.get_node_or_null("DeckBounce") != null, "brede zachte dekreflectie aanwezig")
	for t in [0.0, 0.35, 0.7, 1.0]:
		y.set_time(t)
		assert_true(y.elev_deg <= YachtScript.E_START + 0.01 and y.elev_deg >= YachtScript.E_END - 0.01, "zoncyclus t=%.2f" % t)
	tree.root.remove_child(y)
	y.free()

func test_skyline_en_baai_verschillen() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var p = Stages.make("penthouse")
	tree.root.add_child(p)
	p.build()
	var max_h := 0.0
	var towers := 0
	for c in p.world.get_children():
		if c is MeshInstance3D and String(c.name).begins_with("Tower"):
			towers += 1
			var box: AABB = (c as MeshInstance3D).mesh.get_aabb()
			max_h = maxf(max_h, box.size.y)
	assert_true(towers >= 60, "penthouse heeft een brede skyline")
	assert_true(max_h <= 55.0, "penthouse-torens laag genoeg voor daken onder ooghoogte (max %.1f m)" % max_h)
	var sh: Shader = load("res://game/shaders/city.gdshader")
	var src := sh.code
	assert_true(src.contains("dark_zone") and src.contains("dark_bay"), "grote donkere zones per verdieping")
	assert_true(src.contains("far_start") and src.contains("haze"), "contrast zakt met de afstand")
	tree.root.remove_child(p)
	p.free()
	var m = Stages.make("montecarlo")
	tree.root.add_child(m)
	m.build()
	var names := {}
	for c in m.world.get_children():
		var nm := String(c.name)
		names[nm] = true
		for want in ["BayWater", "Quay", "QuayLamp", "Boat", "MastLight", "Sail", "CoastBlock"]:
			if nm.begins_with(want):
				names[want] = true
	for want in ["BayWater", "Quay", "QuayLamp", "Boat", "MastLight", "Sail", "CoastBlock"]:
		assert_true(names.has(want), "salon-uitzicht heeft %s" % want)
	assert_true(not names.has("RivieraBlock"), "geen dicht gebouwenraster meer in de salon")
	var water: MeshInstance3D = m.world.get_node_or_null("BayWater")
	assert_true(water != null and water.position.y > -4.0, "baaiwater zichtbaar boven de vensterbank")
	tree.root.remove_child(m)
	m.free()

func test_salon_kozijnkruis_en_achterwand() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var m = Stages.make("montecarlo")
	tree.root.add_child(m)
	m.build()
	var src := FileAccess.get_file_as_string("res://game/env/monte_carlo.gd")
	assert_true(src.contains("mullion") and src.contains("wy0 + 1.55"), "kozijnkruis uit de middenas en hoog")
	assert_true(src.contains("mc_plinth") and src.contains("strijklicht"), "plint en zacht strijklicht op de achterwand")
	var plinth := 0
	var wash := 0
	for c in m.ship.get_children():
		if c is OmniLight3D and (c as OmniLight3D).light_energy <= 0.5 and (c as OmniLight3D).position.z < -3.0:
			wash += 1
		if c is MeshInstance3D and (c as MeshInstance3D).material_override is StandardMaterial3D:
			var sm := (c as MeshInstance3D).material_override as StandardMaterial3D
			if sm.albedo_color.is_equal_approx(Color(0.84, 0.76, 0.6)):
				plinth += 1
	assert_true(plinth >= 2, "plint en panelen onder de ramen")
	assert_true(wash >= 3, "strijklichten langs de achterwand")
	tree.root.remove_child(m)
	m.free()

func test_stofdeeltjes_buiten_de_speelbaan_en_optioneel() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var old_q := Graphics.current
	for id in Stages.ids():
		var st = Stages.make(id)
		tree.root.add_child(st)
		st.build()
		var dust := []
		for c in st.world.get_children():
			if c is GPUParticles3D and String(c.name) == "Dust":
				dust.append(c)
		assert_true(dust.size() >= 1, "%s heeft stofdeeltjes" % id)
		for d in dust:
			var dp: Vector3 = (d as GPUParticles3D).position
			assert_true(dp.z <= -1.5 or dp.y >= 2.2, "%s: stof achter de spelers of hoog (%.1f, %.1f, %.1f)" % [id, dp.x, dp.y, dp.z])
		Graphics.current = 2
		st._process(0.016)
		assert_true((dust[0] as GPUParticles3D).visible, "%s: stof zichtbaar bij Hoog" % id)
		Graphics.current = 1
		st._process(0.016)
		assert_true(not (dust[0] as GPUParticles3D).visible, "%s: stof uit bij minder effecten" % id)
		tree.root.remove_child(st)
		st.free()
	Graphics.current = old_q

func test_tafelstijl_per_locatie() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var rails := {}
	for id in Stages.ids():
		var st = Stages.make(id)
		tree.root.add_child(st)
		st.build()
		assert_true(st.has_method("table_style"), "%s heeft table_style" % id)
		var style: Dictionary = st.table_style()
		assert_true(style.has("rail"), "%s: eigen randmateriaal" % id)
		if id == "terrace":
			# WP4: de nieuwe standaardstage heeft een eigen teal vilt (PKR-terras); de drie bestaande stages niet
			assert_true(style.has("felt_color"), "%s: terrace heeft eigen viltkleur" % id)
		else:
			assert_true(not style.has("felt_color"), "%s: leesbaar vilt blijft gelijk" % id)
		rails[id] = style["rail"]
		tree.root.remove_child(st)
		st.free()
	assert_true(rails["yacht"] != rails["penthouse"] and rails["penthouse"] != rails["montecarlo"] and rails["yacht"] != rails["montecarlo"], "drie verschillende tafelranden")
	assert_true(rails["terrace"] != rails["yacht"] and rails["terrace"] != rails["penthouse"] and rails["terrace"] != rails["montecarlo"], "terras heeft een eigen rand")

func test_geen_locatietitel_in_de_build() -> void:
	var hud_src := FileAccess.get_file_as_string("res://game/hud.gd")
	var tv_src := FileAccess.get_file_as_string("res://game/table_view.gd")
	for title in Stages.titles():
		assert_true(not hud_src.contains(title), "hud toont geen locatietitel (%s)" % title)
		assert_true(not tv_src.contains(title), "tafel toont geen locatietitel (%s)" % title)
