extends "case_base.gd"
## Handmatige update-knop: Updater.check/install apart, UpdateManager (toestanden, voortgang, blokkades)
## en de statusteksten van Instellingen > Updates. Alles met een nep-release; raakt nooit het netwerk of de echte exe.

const Updater = preload("res://game/updater.gd")
const UpdateManager = preload("res://game/update_manager.gd")
const UpdatesPanel = preload("res://scenes/updates_panel.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const FileTransport = preload("res://tests/file_transport.gd")

const OLD_BYTES := "OUDE-EXE-INHOUD"
const NEW_BYTES := "NIEUWE-EXE-INHOUD-0123456789"
const API := "https://fake.invalid/api"
const ZIP_NAME := "VelvetTable-0.2.0-windows-x64.zip"

func _tmp() -> String:
	var d := OS.get_temp_dir().path_join("vt_updmgr_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(d)
	return d

func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

## Bouwt een omgeving: oude exe, zip met nieuwe exe, nep-transport. checksum "" = de juiste.
func _setup(tmp: String, checksum := "") -> Dictionary:
	_write(tmp.path_join("app/Velvet Table.exe"), OLD_BYTES)
	var zip := tmp.path_join("srv/" + ZIP_NAME)
	DirAccess.make_dir_recursive_absolute(zip.get_base_dir())
	var z := ZIPPacker.new()
	z.open(zip)
	z.start_file("Velvet Table.exe")
	z.write_file(NEW_BYTES.to_utf8_buffer())
	z.close_file()
	z.close()
	var rel := {"tag_name": "v0.2.0", "draft": false, "prerelease": false, "assets": [
		{"name": ZIP_NAME, "browser_download_url": "https://fake.invalid/dl/" + ZIP_NAME, "size": 10},
		{"name": "checksums.txt", "browser_download_url": "https://fake.invalid/dl/checksums.txt", "size": 5}]}
	var tr := FileTransport.new()
	tr.routes[API] = {"text": JSON.stringify(rel)}
	tr.routes["https://fake.invalid/dl/checksums.txt"] = {"text": "%s  %s\n" % [checksum if checksum != "" else FileAccess.get_sha256(zip), ZIP_NAME]}
	tr.routes["https://fake.invalid/dl/" + ZIP_NAME] = {"file": zip}
	var cfg := {"api_url": API, "current_version": "0.1.0", "platform": "windows-x64",
		"cache_dir": tmp.path_join("cache/update"), "exe_path": tmp.path_join("app/Velvet Table.exe")}
	return {"transport": tr, "cfg": cfg}

func _manager(env: Dictionary) -> Node:
	var m := UpdateManager.new()
	m.transport = env["transport"]
	m.cfg_override = env["cfg"]
	m.persist = false        # niet naar de echte settings.cfg schrijven
	return m

func _wait(m: Node) -> void:
	var t0 := Time.get_ticks_msec()
	while m.is_busy() and Time.get_ticks_msec() - t0 < 5000:
		m._process(0.0)
		OS.delay_msec(2)
	m._process(0.0)

func test_check_en_install_los() -> void:
	var tmp := _tmp()
	var env := _setup(tmp)
	var c := Updater.check(env["transport"], env["cfg"])
	assert_eq(c["state"], "available", str(c["log"]))
	assert_eq(c["version"], "0.2.0")
	assert_eq(env["transport"].requested.size(), 1, "check downloadt niets")
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), OLD_BYTES, "check raakt de exe niet aan")
	var i := Updater.install(env["transport"], env["cfg"], c["pick"])
	assert_eq(i["state"], "ready", str(i["log"]))
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), OLD_BYTES, "het lopende spel leest uit deze exe: nog niet wisselen")
	assert_eq(FileAccess.get_file_as_string(Updater.new_path(env["cfg"]["exe_path"])), NEW_BYTES, "staat klaar")
	Updater._rm_tree(tmp)

func test_manager_check_dan_installeren() -> void:
	var tmp := _tmp()
	var env := _setup(tmp)
	var m := _manager(env)
	var seen: Array = []
	m.changed.connect(func(): seen.append(m.state))
	var last_before := Settings.last_update_check
	assert_eq(m.install_block_reason(), "", "testconfig mag installeren")
	m.check()
	assert_eq(m.state, UpdateManager.S.CHECKING)
	m.check()   # tweede aanroep tijdens het controleren doet niets
	_wait(m)
	assert_eq(m.state, UpdateManager.S.AVAILABLE)
	assert_eq(m.latest_version, "0.2.0")
	assert_gt(Settings.last_update_check, last_before - 1, "tijdstip van laatste controle bijgewerkt")
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), OLD_BYTES, "alleen gecontroleerd, niet geinstalleerd")
	m.install()
	assert_eq(m.state, UpdateManager.S.DOWNLOADING)
	_wait(m)
	assert_eq(m.state, UpdateManager.S.READY, m.message)
	assert_eq(m.progress, 1.0)
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), OLD_BYTES, "tijdens het spelen blijft de exe gelijk")
	m._exit_tree()      # het spel sluit af
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), NEW_BYTES)
	assert_true(Updater.read_ready(env["cfg"]).is_empty() and not FileAccess.file_exists(Updater.new_path(env["cfg"]["exe_path"])), "niets meer klaar")
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"] + ".old"), OLD_BYTES)
	assert_true(seen.has(UpdateManager.S.CHECKING) and seen.has(UpdateManager.S.AVAILABLE) and seen.has(UpdateManager.S.DOWNLOADING), "toestanden doorlopen: " + str(seen))
	m.free()
	Updater._rm_tree(tmp)

func test_manager_installeert_nooit_zonder_klopt_checksum() -> void:
	var tmp := _tmp()
	var env := _setup(tmp, "0".repeat(64))
	var m := _manager(env)
	m.check()
	_wait(m)
	assert_eq(m.state, UpdateManager.S.AVAILABLE)
	m.install()
	_wait(m)
	assert_eq(m.state, UpdateManager.S.ERROR)
	assert_eq(m.code, "checksum_mismatch")
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), OLD_BYTES, "exe ongemoeid")
	assert_true(not FileAccess.file_exists(env["cfg"]["exe_path"] + ".old"))
	m.free()
	Updater._rm_tree(tmp)

func test_manager_up_to_date_en_offline() -> void:
	var tmp := _tmp()
	var env := _setup(tmp)
	env["cfg"]["current_version"] = "0.2.0"
	var m := _manager(env)
	m.check()
	_wait(m)
	assert_eq(m.state, UpdateManager.S.UP_TO_DATE)
	assert_eq(m.latest_version, "0.2.0")
	m.install()
	assert_eq(m.state, UpdateManager.S.UP_TO_DATE, "niets te installeren")
	env["transport"].routes[API] = {"offline": true}
	m.check()
	_wait(m)
	assert_eq(m.state, UpdateManager.S.OFFLINE)
	assert_eq(m.code, "offline")
	m.free()
	Updater._rm_tree(tmp)

func test_manager_geeft_bezig_door() -> void:
	var env := _setup(_tmp())
	env["transport"].routes[API] = {"status": 403, "retry_s": 700}
	var m := _manager(env)
	var before := Settings.last_update_check
	m.check()
	_wait(m)
	assert_eq([m.state, m.code, m.http_code, m.retry_min], [UpdateManager.S.ERROR, "busy", 403, 12])
	assert_eq(Settings.last_update_check, before, "mislukt telt niet als laatste controle")
	m.cfg_override = {}
	var c: Dictionary = m._config()
	assert_eq(c["list_url"], Updater.LATEST_LIST, "standaard eerst de lijst van github.com")
	assert_true(not str(c["list_url"]).contains("api."))
	m.free()
	Updater._rm_tree(str(env["cfg"]["cache_dir"]).get_base_dir().get_base_dir())

## Wisselen lukt niet bij "Restart now": doorspelen met de oude exe, melding, en het blijft klaarstaan.
func test_herstart_zonder_wissel_speelt_door() -> void:
	var tmp := _tmp()
	var env := _setup(tmp)
	var m := _manager(env)
	m.check()
	_wait(m)
	m.install()
	_wait(m)
	DirAccess.make_dir_recursive_absolute(env["cfg"]["exe_path"] + ".old")      # een map op de plek van .old: hernoemen kan niet
	m.restart()
	assert_eq([m.state, m.code], [UpdateManager.S.ERROR, "replace"])
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), OLD_BYTES, "oude exe staat er nog")
	assert_eq(int(Updater.read_ready(env["cfg"])["tries"]), 1, "blijft klaarstaan")
	DirAccess.remove_absolute(env["cfg"]["exe_path"] + ".old")
	m._exit_tree()
	assert_eq(FileAccess.get_file_as_string(env["cfg"]["exe_path"]), NEW_BYTES, "bij het afsluiten alsnog")
	m.free()
	Updater._rm_tree(tmp)

func test_installeren_geblokkeerd_in_testmodus_tenzij_hook() -> void:
	var was_test := Session.test_mode
	var was_hook := Session.update_hook
	var m := UpdateManager.new()    # zonder testconfig: echte regels (editor of testmodus blokkeert)
	assert_true(m.install_block_reason() != "", "zonder hook nooit installeren vanuit editor/testmodus")
	Session.test_mode = true
	assert_true(m.install_block_reason() != "")
	Session.update_hook = true
	assert_eq(m.install_block_reason(), "", "test-hook mag wel")
	Session.test_mode = was_test
	Session.update_hook = was_hook
	m.free()

func test_geblokkeerde_installatie_doet_niets() -> void:
	var m := UpdateManager.new()     # zonder testconfig + zonder hook: geblokkeerd (editor of testmodus)
	m.state = UpdateManager.S.AVAILABLE
	m._pick = {"version": "9.9.9", "name": "x.zip", "url": "https://fake.invalid/x", "size": 1, "checksums_url": "https://fake.invalid/c"}
	m.install()
	assert_eq(m.state, UpdateManager.S.AVAILABLE, "geen download gestart")
	assert_true(m._thread == null, "geen thread")
	m.free()

func test_statusteksten() -> void:
	var m := UpdateManager.new()
	var p := UpdatesPanel.new()
	p.manager = m
	var S = UpdateManager.S
	m.latest_version = "0.2.0"
	m.state = S.CHECKING
	assert_eq(p.status_text(), "Checking…")
	m.state = S.UP_TO_DATE
	assert_eq(p.status_text(), "You're up to date (v0.2.0)")
	m.state = S.AVAILABLE
	m.cfg_override = {"x": 1}
	assert_eq(p.status_text(), "Update v0.2.0 available")
	m.state = S.DOWNLOADING
	m.progress = 0.5
	assert_eq(p.status_text(), "Downloading v0.2.0… 50%")
	m.state = S.READY
	assert_eq(p.status_text(), "v0.2.0 is ready. Restart to update, or it installs when you close the game.")
	m.state = S.ERROR
	m.code = "checksum_mismatch"
	assert_true(p.status_text().contains("mismatch") and p.status_text().contains("nothing was installed"))
	m.code = "busy"
	assert_eq(p.status_text(), "GitHub is busy, try again later.")
	m.retry_min = 1
	assert_eq(p.status_text(), "GitHub is busy, try again in 1 minute.")
	m.retry_min = 12
	assert_eq(p.status_text(), "GitHub is busy, try again in 12 minutes.")
	m.code = "server"
	m.http_code = 503
	assert_eq(p.status_text(), "The update server reported an error (503). Try again later.")
	m.state = S.OFFLINE
	assert_true(p.status_text().contains("internet"))
	m.state = S.UNSUPPORTED
	assert_eq(p.status_text(), "Updates are installed automatically on Windows.")
	assert_eq(UpdatesPanel.format_last_check(0), "never")
	assert_eq(UpdatesPanel.format_last_check(1800000000).length(), 16)
	p.free()
	m.free()

