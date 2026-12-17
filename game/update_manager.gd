extends Node
## Update-controle en -installatie in een achtergrond-thread (blokkeert nooit het spel).
## Twee manieren om het te gebruiken:
##  - automatisch bij het starten (start_once): controleren, downloaden en klaarzetten, melding met herstart-knop;
##  - handmatig via Instellingen > Updates (scenes/updates_panel.gd): check(), install(), restart().
## Beide delen dezelfde instantie en dezelfde Updater-functies (check/install).
## De exe wordt pas gewisseld bij afsluiten (_exit_tree) of "Restart now" (restart). Lukte dat niet (spel afgebroken,
## bestand vergrendeld), dan doet de volgende start het voordat er iets van het spel laadt (apply_at_start).

signal changed

const Updater = preload("res://game/updater.gd")
const HttpTransport = preload("res://game/http_transport.gd")
const GameLog = preload("res://game/game_log.gd")
const Paths = preload("res://game/paths.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const BuildInfo = preload("res://game/build_info.gd")
const UiTheme = preload("res://game/ui_theme.gd")

enum S { IDLE, CHECKING, UP_TO_DATE, AVAILABLE, DOWNLOADING, READY, OFFLINE, ERROR, UNSUPPORTED }

static var _started := false
static var instance: Node = null

var state: int = S.IDLE
var latest_version := ""        # nieuwste versie (bij AVAILABLE/DOWNLOADING/READY), anders de huidige
var code := ""                  # korte sleutel bij OFFLINE/ERROR (zie Updater.check/install)
var http_code := 0              # statuscode van de server bij code busy/server
var retry_min := 0              # minuten tot GitHub weer antwoordt bij code busy; 0 = onbekend
var message := ""               # log-tekst (Nederlands, voor het log)
var progress := 0.0             # 0..1 tijdens DOWNLOADING
var transport                   # vervangbaar (tests); standaard HttpTransport
var cfg_override: Dictionary = {}   # tests: vervangt de standaardconfig (api_url, exe_path, ...)
var persist := true             # tijdstip van de laatste controle in de instellingen opslaan

var _pick: Dictionary = {}
var _auto := false
var _exe_path := ""
var _thread: Thread
var _op := ""
var _result: Dictionary = {}
var _done := false
var _swap_on_exit := false      # er staat een gecontroleerde update klaar die bij het afsluiten geplaatst wordt

## De gedeelde instantie (wordt aangemaakt als hij er nog niet is).
static func get_instance(tree: SceneTree) -> Node:
	if instance == null or not is_instance_valid(instance):
		var m := new()
		m.name = "UpdateManager"
		instance = m
		tree.root.add_child.call_deferred(m)
	return instance

## Waarom er niet automatisch bijgewerkt wordt; "" = wel bijwerken.
static func skip_reason() -> String:
	if Session.test_mode:
		return "testmodus"
	if Session.no_update:
		return "--no-update"
	if not Settings.check_on_startup:
		return "controle bij start uit (instelling)"
	if OS.has_feature("editor"):
		return "ontwikkelomgeving (editor)"
	return ""

## Waarom een handmatige installatie geblokkeerd is: "" = mag, "editor" of "test".
## Controleren mag altijd. Een test-hook (--update-hook) of een testconfig mag testmodus/--no-update negeren.
func install_block_reason() -> String:
	if not cfg_override.is_empty() or Session.update_hook:
		return ""
	if OS.has_feature("editor"):
		return "editor"
	if Session.test_mode or Session.no_update:
		return "test"
	return ""

## Staat er nog een update klaar van de vorige keer, plaats die dan en herstart meteen. Als eerste aanroepen, voor er
## iets laadt. true = het spel sluit nu af. Geen lus: herstarten gebeurt alleen als het plaatsen gelukt is (dan staat er
## niets meer klaar), en na Updater.READY_TRIES mislukte pogingen probeert een start het niet meer.
static func apply_at_start(tree: SceneTree) -> bool:
	if _started:
		return false
	var m = instance if instance != null and is_instance_valid(instance) else new()
	var gone := false
	var cfg: Dictionary = m._config()
	# Eerst een afgebroken wissel herstellen (exe ontbreekt, alleen .old/.new over) en oude resten opruimen.
	var rec := Updater.recover_exe(cfg)
	match rec["state"]:
		"restored":
			GameLog.warn("update: %s" % rec["message"])
			if rec["source"] == "new" and m.install_block_reason() == "":
				GameLog.info("update: %s; opnieuw starten" % rec["message"])
				_relaunch(cfg["exe_path"])
				gone = true
				tree.quit()
		"cleaned":
			GameLog.info("update: %s" % rec["message"])
		"missing":
			GameLog.warn("update: %s" % rec["message"])
		"busy":
			GameLog.info("update: herstel overgeslagen (%s)" % rec["message"])
	if not gone and m.install_block_reason() == "":
		var r := Updater.read_ready(cfg)
		if r.is_empty():
			Updater.discard_ready(cfg)      # restje van een afgebroken download of een oudere versie
		elif int(r.get("tries", 0)) >= Updater.READY_TRIES:
			GameLog.warn("update: v%s staat klaar maar kon %d keer niet geplaatst worden; alleen nog bij afsluiten" % [r["version"], Updater.READY_TRIES])
		else:
			var a := Updater.apply_ready(cfg, true)
			if a["state"] == "installed":
				GameLog.info("update: %s; opnieuw starten" % a["message"])
				_relaunch(cfg["exe_path"])
				gone = true
				tree.quit()      # ook als het starten mislukt: met een gewisselde exe mag dit proces niet doorspelen
			else:
				GameLog.warn("update: %s" % a["message"])
	if m != instance:
		m.free()
	return gone

## Start de exe opnieuw met dezelfde opdrachtregel, ook de spelopties na `--`.
static func _relaunch(exe: String) -> void:
	var args := Array(OS.get_cmdline_args())
	var user := Array(OS.get_cmdline_user_args())
	if not user.is_empty():
		args.append("--")
		args.append_array(user)
	if OS.create_process(exe, args) <= 0:
		GameLog.error("update: de nieuwe versie kon niet gestart worden; start het spel zelf opnieuw")

## Eenmalig vanuit het hoofdmenu aanroepen.
static func start_once(tree: SceneTree) -> void:
	if _started:
		return
	_started = true
	if not OS.has_feature("editor"):
		cleanup_with_retry(tree, OS.get_executable_path())
	var why := skip_reason()
	if why != "":
		GameLog.info("update: overgeslagen (%s)" % why)
		return
	var m := get_instance(tree)
	m._auto = true
	m.check.call_deferred()

## Oude exe('s) van een vorige update opruimen: meteen, en lukt dat niet (het vorige proces houdt de .old nog vast,
## bv. vlak na "Restart now"), dan opnieuw na Updater.CLEANUP_RETRY seconden, tot het gelukt is. Ook in testmodus
## en met uitgestelde updates. Geeft true als het meteen gelukt is.
static func cleanup_with_retry(tree: SceneTree, exe_path: String, delays: Array = Updater.CLEANUP_RETRY) -> bool:
	if Updater.old_files(exe_path).is_empty():
		return true
	if Updater.cleanup_old(exe_path):
		GameLog.info("update: oude exe opgeruimd")
		return true
	GameLog.info("update: oude exe nog vergrendeld; straks opnieuw")
	_retry_cleanup(tree, exe_path, delays, 0)
	return false

static func _retry_cleanup(tree: SceneTree, exe_path: String, delays: Array, k: int) -> void:
	if tree == null or k >= delays.size():
		if k >= delays.size():
			GameLog.warn("update: oude exe kon niet worden opgeruimd; volgende start opnieuw")
		return
	var wait: float = delays[k] - (delays[k - 1] if k > 0 else 0.0)
	tree.create_timer(maxf(wait, 0.05), true, false, true).timeout.connect(func():
		if Updater.cleanup_old(exe_path):
			GameLog.info("update: oude exe opgeruimd (poging %d)" % (k + 2))
		else:
			_retry_cleanup(tree, exe_path, delays, k + 1))

func is_busy() -> bool:
	return state == S.CHECKING or state == S.DOWNLOADING

func _config() -> Dictionary:
	if not cfg_override.is_empty():
		return cfg_override
	return {
		"list_url": Updater.LATEST_LIST,
		"download_base": Updater.DOWNLOAD_BASE,
		"api_url": Updater.RELEASES_API,
		"current_version": BuildInfo.version(),
		"platform": Updater.platform_key(),
		"cache_dir": Paths.sub_dir("cache").path_join("update"),
		"exe_path": OS.get_executable_path(),
		"check_timeout": 8.0,
	}

func _set_state(s: int) -> void:
	state = s
	changed.emit()

## Controleert of er een nieuwere release is (geen download). Meerdere keren aanroepen terwijl het loopt doet niets.
func check() -> void:
	if is_busy():
		return
	if transport == null:
		transport = HttpTransport.new()
	transport.cancelled = false
	var cfg := _config()
	_exe_path = cfg["exe_path"]
	code = ""
	message = ""
	latest_version = ""
	_pick = {}
	_op = "check"
	_done = false
	_set_state(S.CHECKING)
	_thread = Thread.new()
	_thread.start(_work.bind(cfg))
	set_process(true)

## Downloadt en installeert de gevonden update (alleen na check() met resultaat AVAILABLE; nooit zonder SHA-256-controle).
func install() -> void:
	if state != S.AVAILABLE or _pick.is_empty():
		return
	if install_block_reason() != "":
		GameLog.info("update: installeren geblokkeerd (%s)" % install_block_reason())
		return
	var cfg := _config()
	_exe_path = cfg["exe_path"]
	transport.bytes_done = 0
	transport.bytes_total = 0
	progress = 0.0
	_op = "install"
	_done = false
	_set_state(S.DOWNLOADING)
	_thread = Thread.new()
	_thread.start(_work.bind(cfg))
	set_process(true)

func _work(cfg: Dictionary) -> void:
	if _op == "check":
		_result = Updater.check(transport, cfg)
	else:
		_result = Updater.install(transport, cfg, _pick)
	_done = true

func _process(_dt: float) -> void:
	if not _done:
		if state == S.DOWNLOADING and transport != null:
			var total: int = transport.bytes_total if transport.bytes_total > 0 else int(_pick.get("size", 0))
			progress = clampf(float(transport.bytes_done) / float(total), 0.0, 1.0) if total > 0 else 0.0
			changed.emit()
		return
	set_process(false)
	_thread.wait_to_finish()
	_done = false
	for line in _result.get("log", []):
		GameLog.info("update: %s" % line)
	code = str(_result.get("code", ""))
	message = str(_result.get("message", ""))
	http_code = int(_result.get("http", 0))
	retry_min = int(_result.get("retry_min", 0))
	var st: String = _result.get("state", "error")
	if _op == "check":
		_finish_check(st)
	else:
		_finish_install(st)

func _finish_check(st: String) -> void:
	var auto := _auto
	_auto = false      # blijft alleen aan als dit een automatische controle is die daarna installeert
	if st == "uptodate" or st == "available":
		Settings.last_update_check = int(Time.get_unix_time_from_system())
		if persist:
			Settings.save_settings()
	latest_version = str(_result.get("version", ""))
	match st:
		"uptodate": _set_state(S.UP_TO_DATE)
		"available":
			_pick = _result.get("pick", {})
			_set_state(S.AVAILABLE)
			if auto and install_block_reason() == "":
				_auto = true
				install()
		"offline": _set_state(S.OFFLINE)
		"unsupported": _set_state(S.UNSUPPORTED)
		_:
			GameLog.warn("update: %s" % message)
			_set_state(S.ERROR)

func _finish_install(st: String) -> void:
	var auto := _auto
	_auto = false
	if st == "ready":
		progress = 1.0
		_swap_on_exit = true
		_set_state(S.READY)
		if auto:
			_show_notice(latest_version)
	else:
		GameLog.warn("update: %s" % message)
		_set_state(S.ERROR)

func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		if transport != null:
			transport.cancelled = true
		_thread.wait_to_finish()
	if _swap_on_exit:
		_swap_on_exit = false
		var r := Updater.apply_ready(_config(), false)
		GameLog.info("update: bij afsluiten: %s" % r["message"])
	if instance == self:
		instance = null

func _show_notice(version: String) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var panel := PanelContainer.new()
	panel.theme = UiTheme.make()
	panel.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.offset_bottom = -40
	layer.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var l := UiTheme.label(tr("Update v%s is ready. It will be installed when you close the game.") % version, 20, UiTheme.GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	var restart_btn := Button.new()
	restart_btn.text = tr("Restart now")
	restart_btn.pressed.connect(restart)
	h.add_child(restart_btn)
	var later := Button.new()
	later.text = tr("Later")
	later.pressed.connect(func(): layer.queue_free())
	h.add_child(later)

## "Restart now": wisselt de exe en start de nieuwe versie. Lukt het wisselen niet, dan speel je gewoon door met de oude
## (met een melding); bij het afsluiten probeert hij het nog eens. In de test-hook wordt alleen afgesloten.
func restart() -> void:
	if Session.update_hook:
		GameLog.info("update: herstart overgeslagen (test-hook)")
		get_tree().quit()
		return
	var r := Updater.apply_ready(_config(), false)
	if r["state"] != "installed":
		code = "replace"
		message = str(r["message"])
		GameLog.warn("update: herstarten niet gelukt: %s" % message)
		_set_state(S.ERROR)
		return
	_swap_on_exit = false
	GameLog.info("update: %s; herstarten" % r["message"])
	_relaunch(_exe_path if _exe_path != "" else OS.get_executable_path())
	get_tree().quit()
