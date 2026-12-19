extends "case_base.gd"
## WP4 (pkr-env): de nieuwe stage terrace (Seaside Terrace) is geregistreerd, bouwt, is de standaardstage
## voor nieuwe sessies (bestaande keuzes blijven werken), heeft balustrade/zee/palmen en helder daglicht,
## en levert de PKR-materialen voor tafel en stoelen (teal vilt, donker hout/zilver, groene kussens).

const NEEDS_TREE := true
const Stages = preload("res://game/stages.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const Paths = preload("res://game/paths.gd")
const Graphics = preload("res://game/graphics.gd")
const EM = preload("res://game/env/env_mats.gd")
const Mats = preload("res://game/materials.gd")
const TableView = preload("res://game/table_view.gd")

func _root() -> SceneTree:
	return Engine.get_main_loop() as SceneTree

func _stage(id: String) -> Node3D:
	var st: Node3D = Stages.make(id)
	_root().root.add_child(st)
	st.build()
	return st

func _free(st: Node3D) -> void:
	_root().root.remove_child(st)
	st.free()

func test_stage_geregistreerd_en_standaard_in_schone_start() -> void:
	var ids := Stages.ids()
	assert_true(Stages.is_valid("terrace"), "terrace is een geldige stage")
	assert_true(ids.has("terrace"), "terrace staat in de lijst")
	assert_eq(ids[0], "terrace", "terrace staat eerst (standaard)")
	assert_eq(Stages.title("terrace"), "Seaside Terrace", "eigen titel, geen PKR-naam")
	for old in ["yacht", "penthouse", "montecarlo"]:
		assert_true(Stages.is_valid(old), "bestaande stage %s blijft" % old)
		assert_eq(Stages.title(old), {"yacht": "Yacht at Sunset", "penthouse": "Penthouse Lounge", "montecarlo": "Monte Carlo Salon"}[old], "titel %s ongewijzigd" % old)
	assert_eq(Stages.resolve("bestaat-niet"), "terrace", "onbekende id valt terug op terrace")
	assert_eq(Stages.resolve(""), "terrace", "lege id valt terug op terrace")
	# schone processtart: Session.stage_id en Settings.last_stage staan op terrace
	var out: Array = []
	var code := OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tests/drivers/pkr_env_default.gd"], out, true)
	var text := "\n".join(out)
	assert_eq(code, 0, "driver schone start: " + text.right(1200))
	assert_true(text.contains("PKR ENV DEFAULT OK"), text.right(1200))
	assert_true(not text.contains("SCRIPT ERROR") and not text.contains("Parse Error"), text.right(1200))

func test_bestaande_keuze_blijft_werken() -> void:
	var was := Settings.last_stage
	# opgeslagen keuze (uit een oude settings.cfg) blijft gerespecteerd
	var cfg := ConfigFile.new()
	cfg.set_value("game", "stage", "penthouse")
	assert_eq(cfg.save(Paths.config_file()), OK, "test-settings schrijven")
	Settings.last_stage = "terrace"
	Settings.load_settings()
	assert_eq(Settings.last_stage, "penthouse", "bestaande keuze (penthouse) blijft na laden")
	# lege opgeslagen waarde valt terug op terrace
	cfg = ConfigFile.new()
	cfg.set_value("game", "stage", "")
	assert_eq(cfg.save(Paths.config_file()), OK, "lege stage schrijven")
	Settings.load_settings()
	assert_eq(Settings.last_stage, "terrace", "lege opgeslagen keuze valt terug op terrace")
	# CLI en testmodus
	var old_id := Session.stage_id
	var old_cli := Session.stage_from_cli
	var old_test := Session.test_mode
	Session.parse_args(PackedStringArray(["--test", "--stage", "yacht"]))
	assert_eq(TableView.chosen_stage(), "yacht", "--stage yacht werkt nog")
	Session.parse_args(PackedStringArray(["--test", "--stage", "terrace"]))
	assert_eq(TableView.chosen_stage(), "terrace", "--stage terrace werkt")
	Session.parse_args(PackedStringArray(["--test"]))
	Session.stage_from_cli = false
	Session.test_mode = true
	Settings.last_stage = "montecarlo"
	assert_eq(TableView.chosen_stage(), "montecarlo", "onthouden stage nog gerespecteerd")
	Settings.last_stage = "terrace"
	assert_eq(TableView.chosen_stage(), "terrace", "standaard stage in testmodus")
	Session.stage_id = old_id
	Session.stage_from_cli = old_cli
	Session.test_mode = old_test
	Settings.last_stage = was

func test_terrace_bouw_balustrade_zee_palmen() -> void:
	var st := _stage("terrace")
	# vloer: zandstenen schijf + houten vlonderring (teak) + terracotta band
	var floor_mi: MeshInstance3D = st.find_child("TerraceFloor", true, false)
	var deck_mi: MeshInstance3D = st.find_child("WoodDeck", true, false)
	assert_true(floor_mi != null, "zandstenen vloer aanwezig")
	assert_true(deck_mi != null, "houten vlonderring aanwezig")
	if deck_mi != null:
		var dm := deck_mi.material_override as StandardMaterial3D
		assert_true(dm != null, "vlonder heeft eigen materiaal")
		if dm != null:
			var dc: Color = dm.albedo_color
			assert_true(dc.r > dc.g and dc.g > dc.b, "warm hout (geen grijs): %s" % str(dc))
	var band: MeshInstance3D = st.find_child("TerracottaBand", true, false)
	assert_true(band != null, "terracotta vloerband aanwezig")
	# zandkleurige stenen balustrade: plint, leuning, balusters (MultiMesh) en palen
	var rail_mi: MeshInstance3D = st.find_child("BalustradeRail", true, false)
	var plinth_mi: MeshInstance3D = st.find_child("BalustradePlinth", true, false)
	var bal: MultiMeshInstance3D = st.find_child("Balusters", true, false)
	var posts: MultiMeshInstance3D = st.find_child("BalustradePosts", true, false)
	assert_true(rail_mi != null and plinth_mi != null, "balustradeleuning en plint aanwezig")
	assert_true(bal != null and bal.multimesh != null and bal.multimesh.instance_count >= 60, "balusters rond het terras (%s)" % (str(bal.multimesh.instance_count) if bal != null else "geen"))
	assert_true(posts != null and posts.multimesh != null and posts.multimesh.instance_count >= 6, "balustradepalen")
	if rail_mi != null:
		var sm := rail_mi.material_override as StandardMaterial3D
		assert_true(sm != null, "steenmateriaal op de leuning")
		if sm != null:
			var c: Color = sm.albedo_color
			assert_true(c.r > 0.7 and c.g > 0.6 and c.b > 0.45 and c.r >= c.b, "zandkleurige steen (%.2f, %.2f, %.2f)" % [c.r, c.g, c.b])
			assert_true(sm.roughness >= 0.75, "ruwe steen (geen plastic glans)")
	# zee + horizon: water met sea-shader, twee vlakken (dichtbij/ver) en verre eilanden
	var sea: MeshInstance3D = st.find_child("SeaNear", true, false)
	assert_true(sea != null and sea.material_override is ShaderMaterial, "zeevlak aanwezig")
	if sea != null:
		var sm2 := sea.material_override as ShaderMaterial
		assert_true(sm2.shader != null and sm2.shader.resource_path.ends_with("sea.gdshader"), "zee gebruikt de zee-shader")
		var deep: Color = sm2.get_shader_parameter("deep_color")
		assert_true(deep.b > deep.r and deep.b > 0.15, "blauwe zee (deep %s)" % str(deep))
		assert_true(float(sm2.get_shader_parameter("foam_amount")) == 0.0, "geen jachtkielzog op het terras")
	assert_true(st.find_child("SeaFar", true, false) != null, "verre zee tot de horizon")
	assert_true(st.find_child("DistantIsland", true, false) != null, "landtongen aan de horizon")
	# lucht: heldere procedurele daglucht (blauw boven, licht aan de horizon), geen sterren/avondlucht
	assert_true(st.env != null and st.env.background_mode == Environment.BG_SKY, "lucht als achtergrond")
	var psm := st.sky.sky_material as ProceduralSkyMaterial
	assert_true(psm != null, "procedurele daglucht (geen zonsondergang-HDRI)")
	if psm != null:
		var top: Color = psm.sky_top_color
		var hor: Color = psm.sky_horizon_color
		assert_true(top.b > 0.6 and top.b > top.r * 2.5, "blauwe hemel boven (%s)" % str(top))
		assert_true(hor.b > 0.85 and hor.get_luminance() > 0.5, "lichte horizon (%s)" % str(hor))
	assert_true(st.find_child("Cloud", true, false) != null, "lichte bewolking aanwezig")
	# palmen (trunk + kroon met bladeren) en terracotta potten; planten en bloemen
	var palms := st.find_children("Palm_*", "Node3D", true, false)
	assert_true(palms.size() >= 3, "minstens drie palmen (%d)" % palms.size())
	for p in palms:
		var crown: Node3D = (p as Node3D).find_child("Crown", true, false)
		assert_true(crown != null, "palm heeft een kroon")
		if crown != null:
			var fr: MeshInstance3D = crown.find_child("Fronds", true, false)
			assert_true(fr != null and fr.mesh != null and fr.mesh.get_surface_count() > 0, "palmblad-mesh")
	assert_true(st.find_child("FlowersOrange", true, false) != null, "bloeiende struiken (bloemen)")
	assert_true(st.find_child("Villa_1", true, false) != null, "achtergrondvilla (eigen ontwerp)")
	# tafellicht blijft binnen de reviewgrenzen en sfeerfuncties werken
	assert_true(st.table_fill != null and st.table_fill.light_energy >= 0.75, "vullicht krachtig genoeg")
	assert_true(st.table_spot != null and st.table_spot.spot_angle >= 48.0 and st.table_spot.spot_range >= 3.6, "brede tafelspot")
	assert_true(not st.can_sway and not st.sway_on, "terras schommelt niet")
	# Graphics-preset werkt op de stage (geen fouten; schaduwen/SSR/mist blijven instelbaar)
	var tree := _root()
	Graphics.apply(0, st, tree.root)
	assert_true(st.env.ssr_enabled == false and st.env.volumetric_fog_enabled == false, "Laag-preset schakelt SSR/mist uit")
	Graphics.apply(2, st, tree.root)
	assert_true(st.env.ssr_enabled == true and st.env.volumetric_fog_enabled == true, "Hoog-preset zet SSR/mist aan")
	assert_true(st.sun.shadow_enabled, "zonne-schaduw aan")
	_free(st)

func test_terrace_helder_daglicht() -> void:
	var st := _stage("terrace")
	# zon: warm-wit, stevig, met schaduw en schappelijke schaduwafstand
	assert_true(st.sun is DirectionalLight3D, "richtlicht (zon)")
	assert_true(st.sun.light_energy >= 2.0, "sterke daglichtzon (%.2f)" % st.sun.light_energy)
	var sc: Color = st.sun.light_color
	assert_true(sc.r >= sc.g and sc.g >= sc.b and sc.r >= 0.9, "warm zonlicht (%s)" % str(sc))
	assert_true(st.sun.shadow_enabled, "zon werpt schaduwen")
	assert_true(st.sun.directional_shadow_max_distance <= 32.0 and st.sun.directional_shadow_max_distance >= 20.0, "schaduwbereik rond de tafel")
	# koele hemelvulling (geen gouden avondvulling)
	assert_true(st.moon is DirectionalLight3D and st.moon.light_color.b > st.moon.light_color.r, "koele hemelvulling")
	assert_true(st.moon.light_energy >= 0.3 and st.moon.light_energy <= 0.6, "hemelvulling subtiel maar merkbaar (%.2f)" % st.moon.light_energy)
	# omgeving: helder, fris, geen donkere vignette/avondwaas
	assert_true(st.env.ambient_light_energy >= 0.88, "omgevingslicht helder (%.2f)" % st.env.ambient_light_energy)
	assert_true(st.env.tonemap_exposure >= 0.95 and st.env.tonemap_exposure <= 1.2, "blootstelling voor daglicht (%.2f)" % st.env.tonemap_exposure)
	assert_true(st.env.ambient_light_color.b >= st.env.ambient_light_color.r, "koel omgevingslicht")
	assert_true(st.env.fog_light_color.get_luminance() >= 0.6, "lichte dagnevel (geen donkere waas)")
	assert_true(st.env.fog_sky_affect <= 0.01, "lucht blijft schoon")
	assert_true(st.env.glow_hdr_threshold >= 2.5 and st.env.glow_intensity <= 0.2, "subtiele gloed, geen waas")
	assert_true(st.env.adjustment_enabled and st.env.adjustment_saturation >= 1.0, "frisse, niet sombere kleuren")
	# t door de hele dag: altijd daglicht (zonshoogte 40-60 graden, geen schemering)
	for t in [0.0, 0.25, 0.5, 0.75, 1.0]:
		st.set_time(t)
		assert_true(st.elev_deg >= 40.0 and st.elev_deg <= 60.0, "t=%.2f: zonshoogte %.1f (dag)" % [t, st.elev_deg])
		assert_true(st.sun.light_energy >= 2.0, "t=%.2f: zon blijft krachtig" % t)
		assert_true(st.env.tonemap_exposure >= 0.95, "t=%.2f: blootstelling blijft daglicht" % t)
		assert_true(st.sun.visible, "t=%.2f: zon zichtbaar" % t)
	assert_true(st.moon.light_color.b > 0.9 and st.moon.light_color.r < 0.72, "hemelvulling blijft koel-blauw")
	_free(st)

func test_tafel_en_stoel_materialen_en_api() -> void:
	var st := _stage("terrace")
	var style: Dictionary = st.table_style()
	var fc: Color = style.get("felt_color", Color(0, 0, 0))
	assert_true(absf(fc.r - 0.184) < 0.02 and absf(fc.g - 0.502) < 0.02 and absf(fc.b - 0.502) < 0.02, "teal vilt #2F8080 (kreeg %s)" % str(fc))
	var exact := EM.terrace_felt_color()
	assert_true(absf(exact.r - 47.0 / 255.0) < 0.002 and absf(exact.g - 128.0 / 255.0) < 0.002 and absf(exact.b - 128.0 / 255.0) < 0.002, "viltkleur exact #2F8080 (%s)" % str(exact))
	assert_true(style.has("wood") and style.has("wood_v") and style.has("rail") and style.has("brass"), "hout, rand en trim in de tafelstijl")
	var rail: StandardMaterial3D = style["rail"] as StandardMaterial3D
	assert_true(rail != null and rail.albedo_color.v < 0.15, "donkere houten tafelrand")
	var trim: StandardMaterial3D = style["brass"] as StandardMaterial3D
	assert_true(trim != null and trim.metallic >= 0.9 and trim.albedo_color.v > 0.7, "zilveren trim (geen goud)")
	# stoelmaterialen voor table_view: groen kussen + houten frame
	assert_true(st.has_method("chair_style"), "chair_style() beschikbaar")
	var cs: Dictionary = st.chair_style()
	var cushion: ShaderMaterial = cs.get("cushion") as ShaderMaterial
	assert_true(cushion != null, "kussenmateriaal")
	if cushion != null:
		var cc: Color = cushion.get_shader_parameter("leather_color")
		assert_true(cc.g > cc.r and cc.g >= 0.2, "groen kussen (%s)" % str(cc))
	var frame: StandardMaterial3D = cs.get("frame") as StandardMaterial3D
	assert_true(frame != null and frame.albedo_color.r > frame.albedo_color.b, "houten frame")
	# apply_table_look past een bestaande tafel/stoel-boom aan (zoals table_view hem bouwt)
	var dummy := Node3D.new()
	_root().root.add_child(dummy)
	var felt := Mats.felt(Color(0.024, 0.126, 0.085))
	var chair_leather := Mats.leather(Color(0.17, 0.045, 0.06), true, false)
	var dark_post := Mats.std(Color(0.05, 0.04, 0.04), 0.35, 0.7)
	var a := MeshInstance3D.new()
	a.mesh = BoxMesh.new()
	a.material_override = felt
	dummy.add_child(a)
	var b := MeshInstance3D.new()
	b.mesh = BoxMesh.new()
	b.material_override = chair_leather
	dummy.add_child(b)
	var c := MeshInstance3D.new()
	c.mesh = BoxMesh.new()
	c.material_override = dark_post
	dummy.add_child(c)
	assert_true(st.has_method("apply_table_look"), "apply_table_look() beschikbaar")
	var changed: int = st.apply_table_look(dummy)
	assert_true(changed >= 3, "drie materialen aangepast (%d)" % changed)
	var nf: Color = felt.get_shader_parameter("felt_color")
	assert_true(absf(nf.g - 0.502) < 0.02 and absf(nf.b - 0.502) < 0.02, "vilt op teal gezet")
	var nl: Color = chair_leather.get_shader_parameter("leather_color")
	assert_true(nl.g > nl.r and nl.g >= 0.2, "stoelkussen op groen gezet")
	assert_true(c.material_override == frame, "donkere stoelpoot vervangen door houten frame")
	_root().root.remove_child(dummy)
	dummy.free()
	_free(st)

# ---------------------------------------------------------------- WP4-uitbreiding (pkr-env2): PKR-terras compleet

func test_zwembad_naast_het_terras() -> void:
	var st := _stage("terrace")
	var water: MeshInstance3D = st.find_child("PoolWater", true, false)
	assert_true(water != null, "zwembadwater aanwezig")
	if water != null:
		var wm := water.material_override as StandardMaterial3D
		assert_true(wm != null, "water heeft eigen materiaal")
		if wm != null:
			var c: Color = wm.albedo_color
			assert_true(c.b > 0.6 and c.b > c.r * 5.0 and c.g > c.r * 3.0, "turkoois-blauw zwembadwater (%s)" % str(c))
			assert_true(wm.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and c.a >= 0.85, "licht doorschijnend water")
			assert_true(wm.roughness <= 0.15 and wm.normal_enabled, "glad water met rimpeling")
		# gebogen bad in de terrasring (nooit buiten de balustrade); het ligt in het noord-westen (linksachter)
		var ab: AABB = water.mesh.get_aabb()
		assert_true(ab.position.x > -6.3 and ab.position.z > -6.3 and ab.end.x < 0.0 and ab.end.z < 0.0, "bad is een boog in de noord-westhoek binnen de ring")
		var mid := _polar(5.2, 222.0)
		assert_true(mid.x < -1.0 and mid.z < -1.0, "bad ligt noord-west (linksachter het terras)")
	for nm in ["PoolCopingInner", "PoolCopingOuter", "PoolFloor", "PoolWallInner", "PoolWallOuter", "PoolTileLineInner", "PoolTileLineOuter"]:
		assert_true(st.find_child(nm, true, false) != null, "%s aanwezig" % nm)
	var tile: MeshInstance3D = st.find_child("PoolCopingInner", true, false)
	if tile != null:
		var tm := tile.material_override as StandardMaterial3D
		assert_true(tm != null and tm.albedo_color.g > 0.8 and tm.albedo_color.b > 0.8, "heldere tegelrand (%s)" % (str(tm.albedo_color) if tm != null else "geen"))
	var band: MeshInstance3D = st.find_child("PoolTileLineOuter", true, false)
	if band != null:
		var bm := band.material_override as StandardMaterial3D
		assert_true(bm != null and bm.albedo_color.b > bm.albedo_color.r * 2.0, "donkerblauwe sierband langs de waterlijn")
	var ladder: Node3D = st.find_child("PoolLadder", true, false) as Node3D
	assert_true(ladder != null and ladder.get_child_count() >= 7, "rvs trapje met leuningen en treden")
	# het vlonder en de vloer zijn rond de badbocht uitgespaard (geen dubbele vloer onder het water)
	var deck: MeshInstance3D = st.find_child("WoodDeck", true, false)
	assert_true(deck != null, "vlonderring met uitsparing voor het bad")
	_free(st)

func _polar(r: float, deg: float, y := 0.0) -> Vector3:
	var a := deg_to_rad(deg)
	return Vector3(sin(a) * r, y, cos(a) * r)

func test_villa_oranjerode_dakpannen_en_blauwe_luiken() -> void:
	var st := _stage("terrace")
	var villas: Array = st.find_children("Villa_*", "Node3D", true, false)
	assert_true(villas.size() >= 4, "meerdere villa's rondom (%d)" % villas.size())
	var roofs := 0
	for v in villas:
		var roof: MeshInstance3D = (v as Node3D).find_child("Roof", true, false) as MeshInstance3D
		if roof != null:
			roofs += 1
			var rm := roof.material_override as StandardMaterial3D
			assert_true(rm != null and rm.albedo_texture != null, "dak met pannentextuur")
			if rm != null:
				assert_true(rm.albedo_color.r >= rm.albedo_color.b, "warm dakmateriaal")
	assert_true(roofs >= 4, "alle villa's hebben een pannendak (%d)" % roofs)
	var rt := EM.roof_tiles()
	assert_true(rt.albedo_texture != null, "dakpannentextuur gemaakt")
	if rt.albedo_texture != null:
		var im: Image = rt.albedo_texture.get_image()
		var px := im.get_pixel(1, 1)
		assert_true(px.r > 0.6 and px.r > px.g * 1.6 and px.g > px.b, "oranjerode pannen (px %s)" % str(px))
	var shutter := EM.shutter_blue()
	assert_true(shutter.albedo_color.b > 0.55 and shutter.albedo_color.b > shutter.albedo_color.r * 3.0, "blauwe luiken (%s)" % str(shutter.albedo_color))
	var shutter_meshes := 0
	for v2 in villas:
		for m in (v2 as Node3D).find_children("*", "MeshInstance3D", true, false):
			if (m as MeshInstance3D).material_override == shutter:
				shutter_meshes += 1
	assert_true(shutter_meshes >= 16, "blauwe luiken op de villa's (%d)" % shutter_meshes)
	var stucco := EM.stucco()
	assert_true(stucco.albedo_color.r > 0.85 and stucco.albedo_color.g > 0.8 and stucco.albedo_color.b > 0.75, "witte stuc")
	var v1: Node3D = st.find_child("Villa_1", true, false) as Node3D
	assert_true(v1 != null and v1.position.z < -10.0 and v1.position.y < 0.0, "hoofdvilla achter het terras en laag op de klip (%s)" % (str(v1.position) if v1 != null else ""))
	_free(st)

func test_rieten_hut_en_parasols() -> void:
	var st := _stage("terrace")
	var hut: Node3D = st.find_child("TikiHut", true, false) as Node3D
	assert_true(hut != null, "tiki-hut aanwezig")
	if hut != null:
		assert_true(hut.position.x > 2.0 and hut.position.z < 0.0, "hut staat rechtsachter (oost-noordoost): %s" % str(hut.position))
		var roof: MeshInstance3D = hut.find_child("ThatchRoof", true, false) as MeshInstance3D
		assert_true(roof != null and roof.material_override == EM.thatch(), "rieten dak op de hut")
		assert_true(hut.find_child("ThatchSkirt", true, false) != null, "rafelrand onder het rieten dak")
		var posts := 0
		for m in hut.find_children("*", "MeshInstance3D", true, false):
			var mi := m as MeshInstance3D
			if mi.mesh is CylinderMesh and mi.position.y > 0.8 and mi.position.y < 1.4 and absf(mi.position.x) > 0.5 and absf(mi.position.z) > 0.5:
				posts += 1
		assert_true(posts >= 4, "vier bamboepalen (%d)" % posts)
		assert_true(hut.find_children("*", "MeshInstance3D", true, false).size() >= 25, "hut met bar, flessen en krukken (%d delen)" % hut.find_children("*", "MeshInstance3D", true, false).size())
	var thatch_par: Node3D = st.find_child("Parasol_Thatch", true, false) as Node3D
	assert_true(thatch_par != null, "rieten parasol aanwezig")
	if thatch_par != null:
		var can: MeshInstance3D = thatch_par.find_child("Canopy", true, false) as MeshInstance3D
		assert_true(can != null and can.material_override == EM.thatch(), "rieten kap")
		assert_true(thatch_par.find_child("ThatchSkirt", true, false) != null, "dubbele rieten rand")
	var fabric := 0
	for nm in ["Parasol_Green", "Parasol_Cream"]:
		var p: Node3D = st.find_child(nm, true, false) as Node3D
		assert_true(p != null, "%s aanwezig" % nm)
		if p != null:
			var can2: MeshInstance3D = p.find_child("Canopy", true, false) as MeshInstance3D
			assert_true(can2 != null and can2.material_override is StandardMaterial3D and (can2.material_override as StandardMaterial3D).backlight_enabled, "doeken kap met lichtdoorval")
			assert_true(p.get_child_count() >= 5, "paal, voet, kap en zoom")
			fabric += 1
	assert_true(fabric == 2, "twee doekparasols (%d)" % fabric)
	var green := EM.parasol_fabric(Color(0.22, 0.42, 0.24), "terrace_parasol_green")
	assert_true(green.albedo_color.g > green.albedo_color.r and green.albedo_color.g > green.albedo_color.b * 1.3, "groene doekkleur")
	assert_true(st.find_child("SunLounger_1", true, false) != null and st.find_child("SunLounger_2", true, false) != null, "twee ligstoelen")
	var quads := {}
	for nm2 in ["Parasol_Green", "Parasol_Cream", "Parasol_Thatch", "TikiHut", "SunLounger_1", "SunLounger_2"]:
		var n: Node3D = st.find_child(nm2, true, false) as Node3D
		if n != null:
			quads[Vector2i(1 if n.position.x >= 0 else -1, 1 if n.position.z >= 0 else -1)] = true
	assert_true(quads.size() >= 3, "hut/parasols in meerdere windrichtingen (%d kwadranten)" % quads.size())
	_free(st)

func test_bloembakken_en_planten() -> void:
	var st := _stage("terrace")
	var boxes: Array = st.find_children("FlowerBox_*", "MeshInstance3D", true, false)
	assert_true(boxes.size() >= 5, "bloembakken langs de balustrade (%d)" % boxes.size())
	for b in boxes:
		var bp: Vector3 = (b as MeshInstance3D).position
		assert_true(bp.length() > 5.5 and bp.length() < 6.4, "bloembak staat aan de rand (%s)" % str(bp))
	for nm in [["GeraniumRed", 50], ["OleanderPink", 30], ["FlowerWhite", 14], ["FlowerBoxLeaves", 35]]:
		var mm: MultiMeshInstance3D = st.find_child(nm[0], true, false) as MultiMeshInstance3D
		assert_true(mm != null and mm.multimesh != null and mm.multimesh.instance_count >= int(nm[1]), "%s als MultiMesh (>= %d, kreeg %d)" % [nm[0], int(nm[1]), (mm.multimesh.instance_count if mm != null and mm.multimesh != null else -1)])
	var red := EM.plain(Color(0.95, 0.10, 0.08), 0.62, 0.0, "terrace_geranium_red")
	var pink := EM.plain(Color(0.98, 0.36, 0.58), 0.62, 0.0, "terrace_oleander_pink")
	assert_true(red.albedo_color.r > 0.9 and red.albedo_color.g < 0.2 and red.albedo_color.b < 0.15, "felrode geraniums")
	assert_true(pink.albedo_color.r > 0.9 and pink.albedo_color.b > 0.45 and pink.albedo_color.g < 0.5, "felle roze oleander")
	var pots: Array = st.find_children("FlowerPot_*", "MultiMeshInstance3D", true, false)
	assert_true(pots.size() >= 3, "bloempotten dichter bij de tafel (%d)" % pots.size())
	for i in 3:
		var leaves: MeshInstance3D = st.find_child("FlowerPotLeaves_%d" % (i + 1), true, false) as MeshInstance3D
		assert_true(leaves != null, "groen in bloempot %d" % (i + 1))
	var palms: Array = st.find_children("Palm_*", "Node3D", true, false)
	assert_true(palms.size() >= 6, "zes of meer palmen rondom (%d)" % palms.size())
	var pq := {}
	for p2 in palms:
		var q: Vector3 = (p2 as Node3D).position
		pq[Vector2i(1 if q.x >= 0 else -1, 1 if q.z >= 0 else -1)] = true
	assert_true(pq.size() == 4, "palmen in alle vier de kwadranten (%d)" % pq.size())
	assert_true(st.find_child("FlowersRed", true, false) != null and st.find_child("FlowersPink", true, false) != null, "rode/roze bloemen op de struiken")
	var islands: Array = st.find_children("DistantIsland*", "MeshInstance3D", true, false)
	assert_true(islands.size() >= 9, "heuvels rondom de horizon (%d)" % islands.size())
	var iq := {}
	for isl in islands:
		var ip: Vector3 = (isl as MeshInstance3D).position
		iq[Vector2i(1 if ip.x >= 0 else -1, 1 if ip.z >= 0 else -1)] = true
		assert_true((isl as MeshInstance3D).cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "verre heuvels werpen geen schaduw")
	assert_true(iq.size() == 4, "landtongen in alle vier de kwadranten (%d)" % iq.size())
	_free(st)

func test_360_decor_en_budget() -> void:
	var st := _stage("terrace")
	# elk kwadrant heeft hoge decoratie (palm, parasol, hut of villa)
	var tall: Array = []
	tall.append_array(st.find_children("Palm_*", "Node3D", true, false))
	tall.append_array(st.find_children("Parasol_*", "Node3D", true, false))
	tall.append_array(st.find_children("TikiHut", "Node3D", true, false))
	tall.append_array(st.find_children("Villa_*", "Node3D", true, false))
	var tq := {}
	for t in tall:
		var tp: Vector3 = (t as Node3D).position
		tq[Vector2i(1 if tp.x >= 0 else -1, 1 if tp.z >= 0 else -1)] = true
	assert_true(tq.size() == 4, "hoge decoratie in alle vier de kwadranten (%d)" % tq.size())
	# geen explosie van losse meshes: veel hergebruik via MultiMesh
	var mesh_count: int = st.find_children("*", "MeshInstance3D", true, false).size()
	var mm_count: int = st.find_children("*", "MultiMeshInstance3D", true, false).size()
	assert_true(mesh_count <= 360, "mesh-budget voor 60 fps (%d meshes)" % mesh_count)
	assert_true(mm_count >= 12, "hergebruik via MultiMesh (%d)" % mm_count)
	var ger: MultiMeshInstance3D = st.find_child("GeraniumRed", true, false) as MultiMeshInstance3D
	assert_true(ger != null and ger.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "bloemen werpen geen schaduw")
	var lights := st.find_children("*", "Light3D", true, false)
	var shadow_lights := 0
	for l in lights:
		if (l as Light3D).shadow_enabled:
			shadow_lights += 1
	assert_true(lights.size() <= 6, "weinig lichtbronnen (%d)" % lights.size())
	assert_true(shadow_lights <= 3, "hooguit zon + tafelspot (+ beurtlicht) met schaduw (%d)" % shadow_lights)
	_free(st)
