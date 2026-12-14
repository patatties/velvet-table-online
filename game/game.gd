extends Node
## Tafelscene: bouwt controller, 3D-weergave en HUD, en regelt autoplay/screenshot in testmodus.

const TableController = preload("res://game/table_controller.gd")
const TableView = preload("res://game/table_view.gd")
const Hud = preload("res://game/hud.gd")
const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")

var ctrl
var view
var hud
var _shot_done := false

func _ready() -> void:
	ctrl = TableController.new()
	ctrl.name = "TableController"
	var bl := Session.blinds()
	ctrl.small_blind = bl.x
	ctrl.big_blind = bl.y
	ctrl.num_bots = Session.num_bots
	ctrl.start_stack = Session.start_stack
	ctrl.rng_seed = Session.rng_seed
	var tempo := Settings.tempo_factor() if Session.autoplay == 0 else 1.0
	ctrl.think_min = 0.7 * tempo
	ctrl.think_max = 1.8 * tempo
	if Session.autoplay > 0:
		ctrl.human_controlled = false
		ctrl.max_hands = Session.autoplay
		ctrl.hand_pause = 1.2
	if Session.fast:
		ctrl.speed = 25.0
	ctrl.setup()
	add_child(ctrl)
	view = TableView.new()
	view.name = "TableView"
	add_child(view)
	view.setup(ctrl)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.setup(ctrl)
	hud.menu_requested.connect(_to_menu)
	hud.restart_requested.connect(func(): get_tree().reload_current_scene())
	hud.camera_requested.connect(view.toggle_camera)
	ctrl.session_finished.connect(_on_session_finished)
	if Session.screenshot_path != "":
		ctrl.turn_started.connect(_maybe_screenshot)
		view.set_camera(false, true)
	if Session.max_time > 0.0:
		get_tree().create_timer(Session.max_time).timeout.connect(_on_max_time)
	GameLog.info("tafel gestart: bots=%d stack=%d blinds=%d/%d autoplay=%d" % [Session.num_bots, Session.start_stack, bl.x, bl.y, Session.autoplay])
	ctrl.start()

func _to_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/main.tscn")

func _on_max_time() -> void:
	GameLog.error("maximale testtijd bereikt; afgebroken")
	get_tree().quit(3)

func _on_session_finished(summary: Dictionary) -> void:
	if Session.autoplay > 0:
		GameLog.info("AUTOPLAY SAMENVATTING: %s" % JSON.stringify(summary))
		get_tree().quit(0 if summary.get("ok", false) else 2)

func _maybe_screenshot(_seat: int, _is_human: bool, _secs: float) -> void:
	if _shot_done or ctrl.hand == null or ctrl.hand.board.size() < 3 or ctrl.disp_pot + 0 < 0:
		return
	if ctrl.pot_display_total() < ctrl.big_blind * 3:
		return
	_shot_done = true
	ctrl.hold = true
	await get_tree().create_timer(2.8).timeout
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(Session.screenshot_path.get_base_dir())
		var err := img.save_png(Session.screenshot_path)
		GameLog.info("screenshot %s (%d) %dx%d" % [Session.screenshot_path, err, img.get_width(), img.get_height()])
	ctrl.hold = false
