extends RefCounted
## Schrijven na een hand, buiten de hoofddraad: op de uitslag mag het beeld niet haperen (gemeten: 22-34 ms op de hoofddraad).
## Per bestand loopt er hooguit een schrijfopdracht. Wie het bestand daarna zelf leest of schrijft roept eerst settle() aan;
## zo blijft de volgorde gelijk en ziet iedereen de laatste stand. hand_awards.gd wacht bij het verlaten van de tafel.

static var _tasks := {}          # pad -> taaknummer

static func later(path: String, f: Callable) -> void:
	settle(path)
	_tasks[path] = WorkerThreadPool.add_task(f, true, "opslaan na een hand")

## Wacht tot er niets meer voor dit bestand loopt ("" = voor alle). Vanuit de opdracht zelf: niets.
static func settle(path := "") -> void:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return
	for p in ([path] if path != "" else _tasks.keys()):
		if _tasks.has(p):
			WorkerThreadPool.wait_for_task_completion(_tasks[p])
			_tasks.erase(p)
