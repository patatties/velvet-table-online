extends "case_base.gd"
## Stage-systeem (game/stages.gd): alle stages hebben dezelfde interface als het jacht, bouwen zonder fouten,
## en de keuze wordt via Session (--stage) en Settings ("game"/"stage") onthouden.

const Stages = preload("res://game/stages.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const Paths = preload("res://game/paths.gd")
const Graphics = preload("res://game/graphics.gd")
const Ambience = preload("res://game/ambience.gd")
const Audio = preload("res://game/audio.gd")
const TableView = preload("res://game/table_view.gd")

const NEEDS_TREE := true

func test_ids_en_titels() -> void:
	var ids := Stages.ids()
	var titles := Stages.titles()
	assert_true(ids.size() >= 4, "minstens vier stages")
	assert_eq(ids[0], "terrace", "standaardstage (terrace) staat eerst")
	assert_eq(titles.size(), ids.size(), "evenveel titels als ids")
	var seen := {}
	for i in ids.size():
		assert_true(not seen.has(ids[i]), "id %s uniek" % ids[i])
		seen[ids[i]] = true
		assert_true(Stages.is_valid(ids[i]), "id %s geldig" % ids[i])
		assert_true(String(titles[i]).length() > 3, "titel %s niet leeg" % ids[i])
		assert_eq(Stages.title(ids[i]), titles[i], "titel op id")
	assert_eq(Stages.resolve("bestaat-niet"), "terrace", "onbekende id valt terug op terrace")
	assert_eq(Stages.resolve(""), "terrace", "lege id valt terug op terrace")
	for old in ["yacht", "penthouse", "montecarlo"]:
		assert_true(Stages.is_valid(old), "bestaande stage %s blijft bestaan" % old)
		assert_eq(Stages.resolve(old), old, "bestaande stage %s blijft kiesbaar" % old)
	assert_eq(Stages.title("terrace"), "Seaside Terrace", "terrassentitel")

func test_elke_stage_interface_en_bouw() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for id in Stages.ids():
		var stage: Node3D = Stages.make(id)
		assert_true(stage != null, "%s: stage-node" % id)
		for m in ["build", "set_time", "set_active_seat", "apply_tod"]:
			assert_true(stage.has_method(m), "%s heeft %s()" % [id, m])
		assert_true(stage.get("ambience_kind") != null, "%s heeft ambience_kind" % id)
		tree.root.add_child(stage)
		stage.build()
		for prop in ["ship", "world", "env", "sun", "lanterns", "dressing", "table_spot", "ambience_kind"]:
			assert_true(stage.get(prop) != null, "%s heeft eigenschap %s (na build)" % [id, prop])
		assert_true(stage.ship is Node3D and stage.ship.get_child_count() > 3, "%s: ship met kinderen" % id)
		assert_true(stage.world is Node3D and stage.world.get_child_count() > 0, "%s: world met kinderen" % id)
		assert_true(stage.env is Environment, "%s: Environment" % id)
		assert_true(stage.sun is DirectionalLight3D, "%s: zon/richtlicht" % id)
		assert_true(stage.table_spot is SpotLight3D, "%s: spot op de tafel" % id)
		assert_true(stage.lanterns is Array, "%s: lanterns-array" % id)
		assert_true(stage.dressing != null and stage.dressing.has_method("add_seat_side"), "%s: dressing met bijzettafeltjes" % id)
		assert_true(stage.dressing.has_method("set_quality"), "%s: dressing.set_quality" % id)
		# tijd, spot en kwaliteitspreset werken en geven geen fouten
		stage.tod_rate = 0.0
		stage.set_time(0.0)
		stage.set_time(0.5)
		stage.set_time(1.0)
		var dummy := Node3D.new()
		dummy.position = Vector3(0, 0, 1.6)
		stage.ship.add_child(dummy)
		stage.set_active_seat(dummy)
		stage._process(0.016)
		assert_true(stage._seat_k > 0.0, "%s: _seat_k loopt op" % id)
		stage.set_active_seat(null)
		Graphics.apply(2, stage, tree.root)
		var amb = Ambience.new()
		amb.setup(stage)
		amb.free()
		# schommelen alleen op het jacht
		if id == "yacht":
			assert_true(stage.can_sway, "jacht kan schommelen")
		else:
			assert_true(not stage.can_sway, "%s schommelt niet (binnen)" % id)
			assert_true(not stage.sway_on, "%s: sway_on standaard uit" % id)
		tree.root.remove_child(stage)
		stage.free()

func test_ambience_eigen_sfeer_per_stage() -> void:
	for kind in ["penthouse", "salon"]:
		var layers: Dictionary = Ambience.layers_for(kind)
		assert_true(layers.size() >= 2, "%s heeft een eigen laagmix" % kind)
		assert_true(not layers.has("amb_sea"), "%s: geen zee" % kind)
		for n in layers:
			assert_true(Audio.stream(n) != null, "%s laag %s heeft een loop" % [kind, n])
			for d in [0.0, 0.5, 1.0]:
				assert_true(Ambience.layer_db(n, d, kind) < -5.0, "%s %s zacht genoeg" % [kind, n])
	assert_true(not Ambience.layers_for("salon").has("amb_rigging"), "salon: geen tuigage")

func test_settings_stage_opslag() -> void:
	var was := Settings.last_stage
	Settings.last_stage = "montecarlo"
	Settings.save_settings()
	var cfg := ConfigFile.new()
	assert_eq(cfg.load(Paths.config_file()), OK, "settings.cfg leest")
	assert_eq(str(cfg.get_value("game", "stage", "")), "montecarlo", "sleutel game/stage")
	Settings.last_stage = "yacht"
	Settings.load_settings()
	assert_eq(Settings.last_stage, "montecarlo", "stage onthouden na laden")
	Settings.last_stage = was
	Settings.save_settings()

func test_cli_en_gekozen_stage() -> void:
	var old_id := Session.stage_id
	var old_cli := Session.stage_from_cli
	var old_test := Session.test_mode
	var old_last := Settings.last_stage
	Session.parse_args(PackedStringArray(["--test", "--stage", "penthouse"]))
	assert_eq(Session.stage_id, "penthouse", "--stage leest de id")
	assert_true(Session.stage_from_cli, "--stage gemarkeerd")
	assert_eq(TableView.chosen_stage(), "penthouse", "table_view gebruikt de CLI-stage")
	Session.parse_args(PackedStringArray(["--test", "--stage", "onbekend"]))
	assert_eq(TableView.chosen_stage(), "terrace", "onbekende CLI-stage valt terug op terrace")
	Session.stage_from_cli = false
	Session.test_mode = true
	Settings.last_stage = "penthouse"
	assert_eq(TableView.chosen_stage(), "penthouse", "testmodus gebruikt de onthouden stage")
	Settings.last_stage = "salon-bestaat-niet"
	assert_eq(TableView.chosen_stage(), "terrace", "onbekende onthouden stage valt terug op terrace")
	Session.stage_id = old_id
	Session.stage_from_cli = old_cli
	Session.test_mode = old_test
	Settings.last_stage = old_last
