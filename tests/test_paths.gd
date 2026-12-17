extends "case_base.gd"
## Opslagmappen: testruns en --data-dir schrijven nooit in de echte spelersmap (Documenten\My Games\Velvet Table).

const Paths = preload("res://game/paths.gd")
const Session = preload("res://game/session.gd")

func _norm(p: String) -> String:
	return p.replace("\\", "/").to_lower()

func test_override_wins_and_subdirs_follow() -> void:
	var was := Paths.override_dir
	# een testrun mag VT_AVATAR_FILE en VT_PROFILE_FILE zetten; die gaan voor op de map
	var env := {}
	for k in ["VT_AVATAR_FILE", "VT_PROFILE_FILE"]:
		env[k] = OS.get_environment(k)
		OS.set_environment(k, "")
	var tmp := OS.get_temp_dir().path_join("vt_paths_test_%d" % OS.get_process_id()).replace("\\", "/")
	Paths.override_dir = tmp
	assert_eq(Paths.base_dir(), tmp)
	assert_eq(Paths.config_file(), tmp + "/config/settings.cfg")
	assert_eq(Paths.avatar_file(), tmp + "/config/avatar.cfg")
	assert_eq(Paths.profile_file(), tmp + "/saves/profile.cfg")
	assert_eq(Paths.logs_dir(), tmp + "/logs")
	assert_true(DirAccess.dir_exists_absolute(tmp + "/logs"), "logs-map wordt in de override gemaakt")
	Paths.override_dir = was
	for k in env:
		OS.set_environment(k, env[k])
	DirAccess.remove_absolute(tmp + "/saves")
	DirAccess.remove_absolute(tmp + "/logs")
	DirAccess.remove_absolute(tmp + "/config")
	DirAccess.remove_absolute(tmp)

func test_test_mode_uses_temp_dir_not_documents() -> void:
	var was_dir := Paths.override_dir
	var was_test := Session.test_mode
	Paths.override_dir = ""
	Session.test_mode = true
	var d := Paths.base_dir()
	assert_true(_norm(d).ends_with("velvettable-test"), "testmodus gebruikt %TEMP%\\VelvetTable-test, kreeg " + d)
	assert_true(not _norm(d).contains("my games"), "niet de echte spelersmap")
	assert_true(not _norm(Paths.logs_dir()).contains("my games"))
	Session.test_mode = false
	if OS.get_name() == "Windows":
		assert_true(_norm(Paths.base_dir()).ends_with("my games/velvet table"), "gewoon spelen: Documenten\\My Games\\Velvet Table")
	assert_eq(Paths.real_dir(), Paths.base_dir())
	Session.test_mode = was_test
	Paths.override_dir = was_dir

func test_test_runner_is_isolated() -> void:
	# run_tests.gd zet de override; hier controleren we dat die niet de echte map is
	assert_true(not _norm(Paths.base_dir()).contains("my games"), "de testrunner schrijft niet in de echte map: " + Paths.base_dir())

func test_game_log_goes_to_test_dir() -> void:
	const GameLog = preload("res://game/game_log.gd")
	GameLog.info("test_paths: logregel")
	assert_true(GameLog.path != "" and not _norm(GameLog.path).contains("my games"), "logbestand: " + GameLog.path)
