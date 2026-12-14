extends Node
## Start de update-controle bij het opstarten, in een achtergrond-thread (blokkeert nooit het spel),
## logt de status en toont na een geslaagde update een melding met een herstart-knop.

const Updater = preload("res://game/updater.gd")
const HttpTransport = preload("res://game/http_transport.gd")
const GameLog = preload("res://game/game_log.gd")
const Paths = preload("res://game/paths.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const BuildInfo = preload("res://game/build_info.gd")
const UiTheme = preload("res://game/ui_theme.gd")

static var _started := false

var _thread: Thread
var _transport
var _result: Dictionary = {}
var _done := false

## Waarom er niet bijgewerkt wordt; "" = wel bijwerken.
static func skip_reason() -> String:
	if Session.test_mode:
		return "testmodus"
	if Session.no_update:
		return "--no-update"
	if Settings.defer_updates:
		return "updates uitgesteld (instelling)"
	if OS.has_feature("editor"):
		return "ontwikkelomgeving (editor)"
	return ""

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
	var m := new()
	m.name = "UpdateManager"
	tree.root.add_child.call_deferred(m)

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

func _ready() -> void:
	_transport = HttpTransport.new()
	var cfg := {
		"api_url": Updater.RELEASES_API,
		"current_version": BuildInfo.version(),
		"platform": Updater.platform_key(),
		"cache_dir": Paths.sub_dir("cache").path_join("update"),
		"exe_path": OS.get_executable_path(),
	}
	_thread = Thread.new()
	_thread.start(_work.bind(cfg))

func _work(cfg: Dictionary) -> void:
	var r: Dictionary = Updater.run(_transport, cfg)
	_result = r
	_done = true

func _process(_dt: float) -> void:
	if not _done:
		return
	set_process(false)
	_thread.wait_to_finish()
	for line in _result.get("log", []):
		GameLog.info("update: %s" % line)
	var st: String = _result.get("state", "error")
	if st == "installed":
		_show_notice(str(_result.get("version", "")))
	elif st == "error":
		GameLog.warn("update: %s" % _result.get("message", "onbekende fout"))

func _exit_tree() -> void:
	if _thread != null and _thread.is_started():
		if _transport != null:
			_transport.cancelled = true
		_thread.wait_to_finish()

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
	var l := UiTheme.label(tr("Update installed (v%s). Restart the game to use the new version.") % version, 20, UiTheme.GOLD)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(l)
	var h := HBoxContainer.new()
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("separation", 14)
	v.add_child(h)
	var restart := Button.new()
	restart.text = tr("Restart now")
	restart.pressed.connect(_restart)
	h.add_child(restart)
	var later := Button.new()
	later.text = tr("Later")
	later.pressed.connect(func(): layer.queue_free())
	h.add_child(later)

func _restart() -> void:
	GameLog.info("update: herstarten na update")
	OS.create_process(OS.get_executable_path(), OS.get_cmdline_args())
	get_tree().quit()
