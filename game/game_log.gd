extends RefCounted
## Eenvoudig logbestand in Documenten\My Games\Velvet Table\logs\ (en ook naar stdout).

const Paths = preload("paths.gd")
const KEEP_LOGS := 10

static var _file: FileAccess = null
static var _opened := false
static var path := ""

static func _open() -> void:
	if _opened:
		return
	_opened = true
	var dir := Paths.logs_dir()
	_prune(dir)
	var stamp := Time.get_datetime_string_from_system().replace(":", "-").replace("T", "_")
	path = dir.path_join("velvet-table_%s_%d.log" % [stamp, OS.get_process_id()])
	_file = FileAccess.open(path, FileAccess.WRITE)

static func _prune(dir: String) -> void:
	var files: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.begins_with("velvet-table_") and f.ends_with(".log"):
			files.append(f)
	files.sort()
	while files.size() >= KEEP_LOGS:
		DirAccess.remove_absolute(dir.path_join(files.pop_front()))

static func info(msg: String) -> void:
	_write("INFO", msg)

static func warn(msg: String) -> void:
	_write("WARN", msg)

static func error(msg: String) -> void:
	_write("ERROR", msg)
	push_error(msg)

static func _write(level: String, msg: String) -> void:
	_open()
	var line := "[%s] %s %s" % [Time.get_time_string_from_system(), level, msg]
	print(line)
	if _file != null:
		_file.store_line(line)
		_file.flush()
