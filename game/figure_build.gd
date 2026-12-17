extends RefCounted
## Een personage bouwen op een werkdraad (een MetaHuman-gezicht kost enkele honderden milliseconden). De opdracht staat los van het
## menu: verdwijnt dat, dan loopt de bouw gewoon af en wordt het resultaat opgeruimd. Er loopt er altijd hooguit een, want de
## bouwers delen caches; zolang busy() mag de hoofddraad dus zelf geen personages bouwen en niet van scene wisselen.
## Nooit blijven wachten op de werkdraad: load() daar wacht op de renderserver, en die wordt door de hoofddraad afgehandeld.

const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const DiskWork = preload("res://game/store/disk_work.gd")
const GameLog = preload("res://game/game_log.gd")

static var limit_ms := 8000        # langer wacht het menu er niet op
static var exit_ms := 3000         # bij het afsluiten
static var slow_ms := 0            # test: zoveel later beginnen
static var _now = null             # de bouw die loopt
static var _hooked := false

var key := ""
var ms := 0.0
var _app
var _node: Node3D
var _task := -1

static func busy() -> bool:
	return _now != null

static func start(app) -> RefCounted:
	if _now != null:
		return null
	if not _hooked:
		_hooked = true
		Engine.get_main_loop().root.tree_exiting.connect(_at_exit)
	var b = load("res://game/figure_build.gd").new()
	b._app = app
	b.key = app.key()
	_now = b
	b._task = WorkerThreadPool.add_task(b._run, true, "menu-personage")
	return b

func _run() -> void:
	if slow_ms > 0:
		OS.delay_msec(slow_ms)
	var t0 := Time.get_ticks_usec()
	_node = Builder.new().build(_app)
	ms = (Time.get_ticks_usec() - t0) / 1000.0

func done() -> bool:
	return WorkerThreadPool.is_task_completed(_task)

## Het resultaat, alleen als done(). Daarna is er weer plaats voor een volgende.
func take() -> Node3D:
	WorkerThreadPool.wait_for_task_completion(_task)
	_now = null
	return _node

## Niemand wil hem meer: laten aflopen en dan opruimen.
func drop(tree: SceneTree) -> void:
	if not tree.process_frame.is_connected(_reap):
		tree.process_frame.connect(_reap)

func _reap() -> void:
	if not done():
		return
	Engine.get_main_loop().process_frame.disconnect(_reap)
	var n := take()
	if n != null:
		n.free()

static func _at_exit() -> void:
	if _now == null:
		return
	var end := Time.get_ticks_msec() + exit_ms
	while not _now.done() and Time.get_ticks_msec() < end:
		RenderingServer.force_sync()
		OS.delay_msec(1)
	if _now.done():
		var n: Node3D = _now.take()
		if n != null:
			n.free()
		return
	# de engine wacht anders bij het afsluiten voor altijd op deze werkdraad; eerst alles op schijf
	DiskWork.settle()
	GameLog.warn("afgesloten terwijl het menupersonage nog werd gebouwd")
	OS.kill(OS.get_process_id())
