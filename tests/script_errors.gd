extends Logger
## Vangt scriptfouten op (run_tests.gd en drivers): die breken code stil af zonder dat een test het merkt.

var _found: Array = []
var _lock := Mutex.new()

func take() -> Array:
	_lock.lock()
	var out := _found
	_found = []
	_lock.unlock()
	return out

func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _trace: Array) -> void:
	if type != ERROR_TYPE_SCRIPT and not code.begins_with("Lambda capture") and not rationale.begins_with("Lambda capture"):
		return
	_lock.lock()
	_found.append("%s (%s, %s:%d)" % [rationale if rationale != "" else code, function, file, line])
	_lock.unlock()
