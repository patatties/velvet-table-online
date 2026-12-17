extends "case_base.gd"
## Updater: herstel na een afgebroken wissel (ontbrekende exe met alleen .old/.new), het lock tegen twee exemplaren
## tegelijk, en kleine stabiliteitschecks (lege/te grote downloads, lege bestanden, .part-resten).

const Updater = preload("res://game/updater.gd")
const FileTransport = preload("res://tests/file_transport.gd")

const OLD := "OUDE-EXE-INHOUD"
const NEW := "NIEUWE-EXE-INHOUD-0123456789"
const WIN := "VelvetTable-0.2.0-windows-x64.zip"
const WIN_URL := "https://fake.invalid/dl/" + WIN
const SUMS_URL := "https://fake.invalid/dl/checksums.txt"

func _tmp() -> String:
	var d := OS.get_temp_dir().path_join("vt_recovery_test_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(d)
	return d

func _rm(dir: String) -> void:
	Updater._rm_tree(dir)

func _write(path: String, text: String) -> void:
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

func _cfg(tmp: String) -> Dictionary:
	return {"current_version": "0.1.0", "platform": "windows-x64",
		"cache_dir": tmp.path_join("cache/update"), "exe_path": tmp.path_join("app/Velvet Table.exe")}

## Zet een klaarstaande update neer zoals Updater.place_ready dat doet (exe.new + update_ready.json).
func _stage_new(cfg: Dictionary, version: String, content: String) -> void:
	var np := Updater.new_path(cfg["exe_path"])
	_write(np, content)
	var m := {"version": version, "sha256": FileAccess.get_sha256(np), "exe": cfg["exe_path"], "tries": 0}
	_write(Updater.ready_file(cfg["cache_dir"]), JSON.stringify(m))

func _write_foreign_lock(cfg: Dictionary, pid := OS.get_process_id(), expires_in := 600.0) -> void:
	var now := Time.get_unix_time_from_system()
	_write(Updater.lock_file(cfg), JSON.stringify({"pid": pid, "token": "andere-instantie", "created": now, "expires": now + expires_in}))

func _make_zip(tmp: String) -> String:
	var path := tmp.path_join("srv/" + WIN)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var z := ZIPPacker.new()
	z.open(path)
	z.start_file("Velvet Table.exe")
	z.write_file(NEW.to_utf8_buffer())
	z.close_file()
	z.close()
	return path

func _pick() -> Dictionary:
	return {"version": "0.2.0", "name": WIN, "url": WIN_URL, "checksums_url": SUMS_URL, "size": 0}

# ------------------------------------------------------------------ herstel na afgebroken wissel

## Stroom eraf precies tussen de twee hernoemacties: exe weg, alleen .old en .new staan er. De gecontroleerde .new wint.
func test_halve_wissel_met_old_en_new_herstelt_de_nieuwe() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"] + ".old", OLD)
	_stage_new(cfg, "0.2.0", NEW)
	var r := Updater.recover_exe(cfg)
	assert_eq([r["state"], r["source"], r["version"]], ["restored", "new", "0.2.0"], str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), NEW, "nieuwe exe terug op zijn plek")
	assert_true(not FileAccess.file_exists(cfg["exe_path"] + ".old"), ".old opgeruimd")
	assert_true(not FileAccess.file_exists(Updater.new_path(cfg["exe_path"])), ".new is verplaatst")
	assert_true(not FileAccess.file_exists(Updater.ready_file(cfg["cache_dir"])), "update_ready.json opgeruimd")
	# nog een keer: niets meer te doen
	assert_eq(Updater.recover_exe(cfg)["state"], "none", "exe staat er: niets te herstellen")
	_rm(tmp)

## Alleen .old over (de .new was er nog niet of is al weg): de vorige exe komt terug, onbevestigde .new wordt weggegooid.
func test_halve_wissel_alleen_old_herstelt_de_oude() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"] + ".old", OLD)
	_write(Updater.new_path(cfg["exe_path"]), NEW)      # geen update_ready.json: niet gecontroleerd
	var r := Updater.recover_exe(cfg)
	assert_eq([r["state"], r["source"]], ["restored", "old"], str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD, "vorige exe terug")
	assert_true(not FileAccess.file_exists(cfg["exe_path"] + ".old"))
	assert_true(not FileAccess.file_exists(Updater.new_path(cfg["exe_path"])), "onbevestigde .new weg")
	_rm(tmp)

## Een beschadigde .new (SHA-256 klopt niet) mag nooit als exe terugkomen; de .old neemt over.
func test_halve_wissel_beschadigde_new_valt_terug_op_old() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"] + ".old", OLD)
	_write(Updater.new_path(cfg["exe_path"]), "ROMMEL")
	_write(Updater.ready_file(cfg["cache_dir"]), JSON.stringify({"version": "0.2.0", "sha256": "a".repeat(64), "exe": cfg["exe_path"], "tries": 0}))
	var r := Updater.recover_exe(cfg)
	assert_eq([r["state"], r["source"]], ["restored", "old"], str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD)
	assert_true(not FileAccess.file_exists(Updater.new_path(cfg["exe_path"])), "beschadigde .new weg")
	assert_true(not FileAccess.file_exists(Updater.ready_file(cfg["cache_dir"])))
	_rm(tmp)

## Alleen een niet-lege, niet-gecontroleerde .new en geen .old: noodgreep zet hem toch terug.
func test_ontbrekende_exe_alleen_new_zonder_controle() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(Updater.new_path(cfg["exe_path"]), NEW)
	var r := Updater.recover_exe(cfg)
	assert_eq([r["state"], r["source"]], ["restored", "new_unverified"], str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), NEW)
	_rm(tmp)

## Lege resten (.old en .new van 0 bytes) leveren geen geldige exe op; ze worden wel opgeruimd.
func test_lege_resten_geven_geen_herstel() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"] + ".old", "")
	_write(Updater.new_path(cfg["exe_path"]), "")
	var r := Updater.recover_exe(cfg)
	assert_eq(r["state"], "missing", str(r))
	assert_true(not FileAccess.file_exists(cfg["exe_path"]), "geen lege exe aangemaakt")
	assert_true(not FileAccess.file_exists(cfg["exe_path"] + ".old") and not FileAccess.file_exists(Updater.new_path(cfg["exe_path"])), "lege resten weg")
	_rm(tmp)

## Alleen een .old.<n> (opzij gezette oude exe) is ook een geldige kandidaat.
func test_herstel_uit_old_met_nummer() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"] + ".old.1", OLD)
	var r := Updater.recover_exe(cfg)
	assert_eq([r["state"], r["source"]], ["restored", "old"], str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD)
	assert_true(Updater.old_files(cfg["exe_path"]).is_empty())
	_rm(tmp)

## Een bestaande exe wordt nooit aangeraakt; oude resten en cache/.part-rommel gaan wel weg.
func test_bestaande_exe_blijft_en_resten_gaan_weg() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"], OLD)
	_stage_new(cfg, "0.2.0", NEW)
	_write(cfg["exe_path"] + ".old", "VORIGE")
	_write(cfg["exe_path"] + ".old.1", "VORIGE2")
	_write(cfg["exe_path"] + ".old.notes", "blijft")
	_write(cfg["exe_path"] + ".new.part", "half")
	_write(cfg["cache_dir"].path_join("junk.part"), "half")
	var r := Updater.recover_exe(cfg)
	assert_eq(r["state"], "cleaned", str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD, "exe ongemoeid")
	assert_true(FileAccess.file_exists(Updater.new_path(cfg["exe_path"])), "geldige .new blijft voor apply_at_start")
	assert_true(FileAccess.file_exists(Updater.ready_file(cfg["cache_dir"])), "gegevens blijven")
	assert_true(Updater.old_files(cfg["exe_path"]).is_empty(), "oude resten opgeruimd")
	assert_true(FileAccess.file_exists(cfg["exe_path"] + ".old.notes"), "ander bestand blijft")
	assert_true(not FileAccess.file_exists(cfg["exe_path"] + ".new.part") and not DirAccess.dir_exists_absolute(cfg["cache_dir"]), "part-resten en cache weg")
	# daarna werkt de gewone wissel nog steeds
	assert_eq(Updater.apply_ready(cfg, true)["state"], "installed")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), NEW)
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"] + ".old"), OLD)
	_rm(tmp)

## apply_ready op een ontbrekende exe met een geldige klaarstaande update: meteen geplaatst (als installed).
func test_apply_ready_herstelt_ontbrekende_exe() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"] + ".old", OLD)
	_stage_new(cfg, "0.2.0", NEW)
	var r := Updater.apply_ready(cfg, true)
	assert_eq([r["state"], r["version"]], ["installed", "0.2.0"], str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), NEW)
	assert_true(not FileAccess.file_exists(cfg["exe_path"] + ".old"))
	assert_true(Updater.read_ready(cfg).is_empty())
	_rm(tmp)

## apply_ready op een ontbrekende exe met alleen .old: de oude exe komt terug en er is niets klaar om te wisselen.
func test_apply_ready_met_alleen_old() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"] + ".old", OLD)
	var r := Updater.apply_ready(cfg, true)
	assert_eq(r["state"], "none", str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD)
	_rm(tmp)

# ------------------------------------------------------------------ lock tegen twee exemplaren

func test_lock_nemen_en_vrijgeven() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"], OLD)
	var lock := Updater.acquire_lock(cfg)
	assert_true(lock["ok"], "lock gepakt")
	var path := Updater.lock_file(cfg)
	assert_true(FileAccess.file_exists(path), "lockbestand staat er")
	var j := JSON.new()
	assert_eq(j.parse(FileAccess.get_file_as_string(path)), OK)
	assert_true(j.data is Dictionary and int(j.data.get("pid", 0)) == OS.get_process_id(), "pid erin")
	assert_true(float(j.data.get("expires", 0)) > float(j.data.get("created", 0)), "vervaltijd erin")
	var again := Updater.acquire_lock(cfg)
	assert_true(again["ok"] and again["reentrant"], "zelfde proces mag herintreden")
	Updater.release_lock(again)
	assert_true(FileAccess.file_exists(path), "binnenste lock vrijgegeven: bestand blijft voor de buitenste")
	Updater.release_lock(lock)
	assert_true(not FileAccess.file_exists(path), "lockbestand weg na vrijgeven")
	_rm(tmp)

## Een tweede exemplaar (lock van een ander, levend proces) kan niet downloaden, niet wisselen en niet herstellen.
func test_tweede_exemplaar_kan_niets_overschrijven() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"], OLD)
	_stage_new(cfg, "0.2.0", NEW)
	_write_foreign_lock(cfg)
	# pakket klaarzetten voor de test
	var zip := _make_zip(tmp)
	var tr := FileTransport.new()
	tr.routes[SUMS_URL] = {"text": "%s  %s\n" % [FileAccess.get_sha256(zip), WIN]}
	tr.routes[WIN_URL] = {"file": zip}
	assert_true(not Updater.acquire_lock(cfg)["ok"], "lock van ander proces blokkeert")
	var ri := Updater.install(tr, cfg, _pick())
	assert_eq([ri["state"], ri["code"]], ["error", "locked"], str(ri))
	assert_eq(tr.requested.size(), 0, "niets gedownload")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD, "exe ongemoeid")
	var ra := Updater.apply_ready(cfg, true)
	assert_eq([ra["state"], ra["code"]], ["error", "locked"], str(ra))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD)
	assert_eq(FileAccess.get_file_as_string(Updater.new_path(cfg["exe_path"])), NEW, "klaarstaande .new blijft staan")
	assert_eq(Updater.recover_exe(cfg)["state"], "busy", "herstel slaat over")
	# ander exemplaar stopt: nu lukt het wel
	DirAccess.remove_absolute(Updater.lock_file(cfg))
	assert_eq(Updater.apply_ready(cfg, true)["state"], "installed")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), NEW)
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"] + ".old"), OLD)
	_rm(tmp)

## Een verlopen of van een dood proces achtergebleven lock blokkeert niet.
func test_verlopen_en_dode_lock_blokkeren_niet() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write_foreign_lock(cfg, OS.get_process_id(), -10.0)
	var l1 := Updater.acquire_lock(cfg)
	assert_true(l1["ok"], "verlopen lock overgenomen")
	Updater.release_lock(l1)
	if OS.has_method("is_process_running") and not OS.is_process_running(9999996):
		_write_foreign_lock(cfg, 9999996, 600.0)
		var l2 := Updater.acquire_lock(cfg)
		assert_true(l2["ok"], "lock van dood proces overgenomen")
		Updater.release_lock(l2)
	else:
		assert_true(true, "procescontrole niet beschikbaar in deze omgeving")
	_rm(tmp)

# ------------------------------------------------------------------ kleine stabiliteitschecks

func test_lege_download_wordt_geweigerd() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"], OLD)
	var zip := tmp.path_join("srv/" + WIN)
	_write(zip, "")      # leeg pakket, met een checksum die daar wel bij zou passen
	var tr := FileTransport.new()
	tr.routes[SUMS_URL] = {"text": "%s  %s\n" % [FileAccess.get_sha256(zip), WIN]}
	tr.routes[WIN_URL] = {"file": zip}
	var r := Updater.install(tr, cfg, _pick())
	assert_eq([r["state"], r["code"]], ["error", "download"], str(r))
	assert_true(str(r["message"]).contains("leeg"), r["message"])
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD)
	assert_true(not FileAccess.file_exists(Updater.new_path(cfg["exe_path"])))
	_rm(tmp)

func test_te_grote_download_wordt_geweigerd() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"], OLD)
	var zip := _make_zip(tmp)
	var tr := FileTransport.new()
	tr.routes[SUMS_URL] = {"text": "%s  %s\n" % [FileAccess.get_sha256(zip), WIN]}
	tr.routes[WIN_URL] = {"file": zip}
	# pakket zelf is groter dan de (test)limiet: na download geweigerd
	cfg["max_asset_bytes"] = 10
	var r := Updater.install(tr, cfg, _pick())
	assert_eq([r["state"], r["code"]], ["error", "download"], str(r))
	assert_true(str(r["message"]).contains("te groot"), r["message"])
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD)
	assert_true(not FileAccess.file_exists(Updater.new_path(cfg["exe_path"])))
	# gemelde grootte al te groot: niet eens downloaden
	var tr2 := FileTransport.new()
	var p := _pick()
	p["size"] = 100000
	var r2 := Updater.install(tr2, cfg, p)
	assert_eq([r2["state"], r2["code"], tr2.requested.size()], ["error", "download", 0], str(r2))
	assert_true(str(r2["message"]).contains("te groot"), r2["message"])
	_rm(tmp)

func test_lege_bestanden_bij_klaarzetten_en_wisselen() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"], OLD)
	_write(tmp.path_join("leeg.exe"), "")
	var pr := Updater.place_ready(tmp.path_join("leeg.exe"), cfg, "0.2.0")
	assert_true(not pr["ok"], "lege nieuwe exe niet klaarzetten")
	assert_true(not FileAccess.file_exists(Updater.new_path(cfg["exe_path"])) and not FileAccess.file_exists(Updater.ready_file(cfg["cache_dir"])))
	_write(Updater.new_path(cfg["exe_path"]), "")
	var sw := Updater.swap_exe(cfg["exe_path"])
	assert_true(not sw["ok"], "lege .new niet wisselen")
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD, "oude exe blijft")
	_rm(tmp)

func test_zip_zonder_inhoud_wordt_geweigerd() -> void:
	var tmp := _tmp()
	var cfg := _cfg(tmp)
	_write(cfg["exe_path"], OLD)
	var path := tmp.path_join("srv/" + WIN)
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var z := ZIPPacker.new()
	z.open(path)
	z.start_file("Velvet Table.exe")
	z.write_file(PackedByteArray())      # leeg bestand in het pakket
	z.close_file()
	z.close()
	var tr := FileTransport.new()
	tr.routes[SUMS_URL] = {"text": "%s  %s\n" % [FileAccess.get_sha256(path), WIN]}
	tr.routes[WIN_URL] = {"file": path}
	var r := Updater.install(tr, cfg, _pick())
	assert_eq([r["state"], r["code"]], ["error", "extract"], str(r))
	assert_eq(FileAccess.get_file_as_string(cfg["exe_path"]), OLD)
	_rm(tmp)
