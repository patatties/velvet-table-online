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
