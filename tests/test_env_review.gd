extends "case_base.gd"
## Review omgeving (VT-083 t/m VT-093) — eigen controles van werkstroom review-omgeving op de omgevingsdelen die
## na de integratie zijn bijgesteld: boeien buiten de hoofdsilhouetten, kleinere stofdeeltjes, zon/dekreflectie,
## baai zonder raamraster in de salon, rustige daken achter de gezichten in het penthouse en strijklicht op de wand.

const Stages = preload("res://game/stages.gd")
const Graphics = preload("res://game/graphics.gd")
const YachtDressing = preload("res://game/env/yacht_dressing.gd")
const YachtScript = preload("res://game/yacht.gd")

func _stage(id: String) -> Node3D:
	var tree := Engine.get_main_loop() as SceneTree
	var st: Node3D = Stages.make(id)
	tree.root.add_child(st)
	st.build()
	return st

func _free(st: Node3D) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.remove_child(st)
	st.free()

func test_reddingsboeien_buiten_hoofdsilhouetten() -> void:
	var y := _stage("yacht")
	var bl: Node3D = y.dressing.get_node_or_null("LifebuoyPort")
	var br: Node3D = y.dressing.get_node_or_null("LifebuoyStarboard")
	assert_true(bl != null and br != null, "beide reddingsboeien aanwezig")
	assert_true(bl.position.x <= -5.5, "linkerboei aan de uiterste rand, los van de hoofden (%.2f)" % bl.position.x)
	assert_true(br.position.x >= 6.5, "rechterboei buiten de hoofdgroep (%.2f)" % br.position.x)
	# geen van beide midden achter een stoel (waar de koppen staan)
	for c in y.dressing.get_children():
		if c is Node3D and String(c.name).begins_with("Lifebuoy"):
			assert_true(absf(c.position.x) >= 5.5, "boei %s niet in de hoofdgroep" % c.name)
	_free(y)

func test_stofdeeltjes_klein_en_optioneel() -> void:
	for id in Stages.ids():
		var st := _stage(id)
		var dust: Array = []
		for c in st.world.get_children():
			if c is GPUParticles3D and String(c.name) == "Dust":
				dust.append(c)
		assert_true(dust.size() >= 1, "%s: stof aanwezig" % id)
		for d in dust:
			var p: GPUParticles3D = d
			var quad := p.draw_pass_1 as QuadMesh
			assert_true(quad != null and quad.size.x <= 0.006, "%s: stofdeeltje klein (geen lichtbol)" % id)
			var mat := quad.material as StandardMaterial3D
			assert_true(mat != null and mat.emission_energy_multiplier <= 0.25, "%s: stof gedempt" % id)
		var old_q: int = Graphics.current
		Graphics.current = 2
		st._process(0.016)
		assert_true((dust[0] as GPUParticles3D).visible, "%s: stof zichtbaar bij Hoog" % id)
		Graphics.current = 1
		st._process(0.016)
		assert_true(not (dust[0] as GPUParticles3D).visible, "%s: stof uit bij minder effecten" % id)
		Graphics.current = old_q
		_free(st)

func test_yacht_zon_verder_naar_stuurboord_en_zachte_dekreflectie() -> void:
	assert_true(YachtScript.SUN_AZIMUTH_DEG >= 40.0, "zon verder naar stuurboord gedraaid (%.1f)" % YachtScript.SUN_AZIMUTH_DEG)
	var y := _stage("yacht")
	var bounce: Node = y.ship.get_node_or_null("DeckBounce")
	assert_true(bounce is OmniLight3D, "brede dekreflectie aanwezig")
	var l := bounce as OmniLight3D
	assert_true(l.light_energy >= 0.7, "dekreflectie sterk genoeg voor de gezichten (%.2f)" % l.light_energy)
	assert_true(l.position.z >= 2.0 and l.light_color.r >= 0.95, "reflectie van voren/onder, warm")
	assert_true(l.shadow_enabled == false, "zachte reflectie zonder schaduw")
	for t in [0.0, 0.35, 0.7, 1.0]:
		y.set_time(t)
		assert_true(y.elev_deg <= YachtScript.E_START + 0.01 and y.elev_deg >= YachtScript.E_END - 0.01, "zoncyclus t=%.2f" % t)
	_free(y)

func test_salon_baai_zonder_raamraster_en_met_kade_en_boten() -> void:
	var m := _stage("montecarlo")
	var boats := 0
	var sails := 0
	var masts := 0
	var quay := 0
	var quay_lamps := 0
	var coast := 0
	var coast_lit := 0
	var shore := 0
	for c in m.world.get_children():
		var nm := String(c.name)
		if nm.begins_with("Boat"):
			boats += 1
		elif nm.begins_with("Sail"):
			sails += 1
		elif nm.begins_with("MastLight"):
			masts += 1
		elif nm.begins_with("QuayLamp"):
			quay_lamps += 1
		elif nm.begins_with("Quay"):
			quay += 1
		elif nm.begins_with("CoastBlock"):
			coast += 1
			if c is MeshInstance3D and (c as MeshInstance3D).material_override is ShaderMaterial:
				coast_lit += 1
		elif c is MeshInstance3D and (c as MeshInstance3D).mesh is SphereMesh and (c as MeshInstance3D).material_override is StandardMaterial3D:
			var sm := (c as MeshInstance3D).material_override as StandardMaterial3D
			if sm.emission_enabled and sm.emission.r > 0.9:
				shore += 1
	assert_true(boats >= 18, "baai heeft boten (%d)" % boats)
	assert_true(sails >= 6, "boten met zeilen (%d)" % sails)
	assert_true(masts >= 15, "mastlichten (%d)" % masts)
	assert_true(quay >= 20, "gebogen kade (%d segmenten)" % quay)
	assert_true(quay_lamps >= 15, "kadelantaarns (%d)" % quay_lamps)
	assert_true(coast >= 10, "lage kustsilhouetten (%d)" % coast)
	assert_eq(coast_lit, 0, "kustblokken hebben geen verlicht raamraster (anders lijkt het weer een stad)")
	assert_true(shore >= 10, "losse kustlampjes langs de kustlijn (%d)" % shore)
	var water: MeshInstance3D = m.world.get_node_or_null("BayWater")
	assert_true(water != null, "baaiwater aanwezig")
	var wm := water.material_override as StandardMaterial3D
	assert_true(wm != null and wm.albedo_color.get_luminance() >= 0.06, "water vangt schemerlicht")
	_free(m)

func test_penthouse_lage_daken_rustig_achter_gezichten() -> void:
	var p := _stage("penthouse")
	var low := 0
	var towers := 0
	var calm_lit := 99.0
	var calm_energy := 99.0
	var low_mat_shared = null
	var tower_mat_shared = null
	for c in p.world.get_children():
		if not (c is MeshInstance3D):
			continue
		var nm := String(c.name)
		var mat := (c as MeshInstance3D).material_override as ShaderMaterial
		if nm.begins_with("LowBlock"):
			low += 1
			if low_mat_shared == null:
				low_mat_shared = mat
			if mat != null:
				calm_lit = minf(calm_lit, float(mat.get_shader_parameter("lit_fraction")))
				calm_energy = minf(calm_energy, float(mat.get_shader_parameter("energy")))
		elif nm.begins_with("Tower"):
			towers += 1
			if tower_mat_shared == null:
				tower_mat_shared = mat
	assert_true(towers >= 60, "skyline met torens (%d)" % towers)
	assert_true(low >= 10, "lage daken dichtbij (%d)" % low)
	assert_true(low_mat_shared != null and low_mat_shared != tower_mat_shared, "eigen, rustiger materiaal voor de daken achter de gezichten")
	assert_true(calm_lit <= 0.12 and calm_energy <= 1.4, "weinig raamlicht op de dichtstbijzijnde daken (lit %.2f, energy %.2f)" % [calm_lit, calm_energy])
	_free(p)

func test_salon_strijklicht_ook_in_het_midden() -> void:
	var m := _stage("montecarlo")
	var wash: Array = []
	for c in m.ship.get_children():
		if c is OmniLight3D:
			var l := c as OmniLight3D
			if l.position.z < -3.0 and l.light_energy >= 0.4 and l.light_energy <= 0.6:
				wash.append(l.position.x)
	assert_true(wash.size() >= 5, "vijf strijklichten langs de achterwand (%d)" % wash.size())
	var center := false
	for x in wash:
		if absf(float(x)) < 0.1:
			center = true
	assert_true(center, "ook midden achter de dealer, zodat de strook onder de ramen niet dichtklapt")
	_free(m)

func test_tafelstijlen_blijven_verschillen() -> void:
	var rails := {}
	for id in Stages.ids():
		var st := _stage(id)
		assert_true(st.has_method("table_style"), "%s heeft table_style" % id)
		var style: Dictionary = st.table_style()
		assert_true(style.has("rail"), "%s: eigen rand" % id)
		if id == "terrace":
			# WP4: de standaardstage (PKR-terras) heeft teal vilt; de drie bestaande stages houden hun vilt gelijk
			assert_true(style.has("felt_color"), "terrace: teal vilt in de tafelstijl")
			if style.has("felt_color"):
				var fc: Color = style["felt_color"]
				assert_true(absf(fc.r - 0.184) < 0.02 and absf(fc.g - 0.502) < 0.02 and absf(fc.b - 0.502) < 0.02, "terrace: vilt #2F8080 (kreeg %s)" % str(fc))
		else:
			assert_true(not style.has("felt_color"), "%s: leesbaar vilt blijft gelijk" % id)
		rails[id] = style["rail"]
		_free(st)
	assert_true(rails["yacht"] != rails["penthouse"] and rails["penthouse"] != rails["montecarlo"] and rails["yacht"] != rails["montecarlo"], "drie verschillende tafelranden")
	assert_true(rails["terrace"] != rails["yacht"] and rails["terrace"] != rails["penthouse"] and rails["terrace"] != rails["montecarlo"], "terras heeft een eigen tafelrand")
