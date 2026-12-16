extends RefCounted
## Schrijven buiten de hoofddraad: op de uitslag en bij het verlaten van de tafel mag het beeld niet haperen (gemeten: 22-34 ms op
## de hoofddraad), en een trage of vastzittende schijf mag het spel niet stilzetten.
## Per bestand lopen de opdrachten een voor een, in volgorde. Wie het bestand daarna zelf leest of schrijft roept eerst settle()
## aan. Geeft die false, dan zit het bestand vast: niet lezen en niet schrijven, anders raakt de volgorde zoek.

const GameLog = preload("res://game/game_log.gd")

static var limit_ms := 2000      # zo lang wacht settle() hooguit; daarna is het bestand "vast" en wacht niemand er nog op
static var _jobs := {}           # pad -> Job
static var _hooked := false

class Job:
	extends RefCounted
	var todo: Array[Callable] = []
	var ended := false
	var late := false
	var task := -1
	var _m := Mutex.new()

	## false = deze werkdraad is net klaar, er moet een nieuwe komen.
	func add(f: Callable, only_last := false) -> bool:
		_m.lock()
		var ok := not ended
		if ok:
			if only_last:
				todo.clear()
			todo.append(f)
		_m.unlock()
		return ok

	func run() -> void:
		while true:
			_m.lock()
			ended = todo.is_empty()
			var f: Callable = Callable() if ended else todo.pop_front()
			_m.unlock()
			if not f.is_valid():
				return
			f.call()

## In de rij voor dit bestand. Wacht nooit. only_last: elke opdracht schrijft het hele bestand, dus wat nog stond te wachten vervalt.
static func later(path: String, f: Callable, only_last := false) -> void:
	_hook()
	if _jobs.has(path):
		if _jobs[path].add(f, only_last):
			return
		WorkerThreadPool.wait_for_task_completion(_jobs[path].task)      # al klaar, alleen nog opruimen
	var j := Job.new()
	j.add(f)
	_jobs[path] = j
	j.task = WorkerThreadPool.add_task(j.run, true, "opslaan")

## Wacht tot er niets meer voor dit bestand loopt ("" = voor alle), hooguit limit_ms. Vanuit de opdracht zelf: niets.
static func settle(path := "") -> bool:
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		return true
	var all := true
	for p in ([path] if path != "" else _jobs.keys()):
		if not _jobs.has(p):
			continue
		var j: Job = _jobs[p]
		var end := Time.get_ticks_msec() + (0 if j.late else limit_ms)
		while not WorkerThreadPool.is_task_completed(j.task) and Time.get_ticks_msec() < end:
			OS.delay_msec(1)
		if WorkerThreadPool.is_task_completed(j.task):
			WorkerThreadPool.wait_for_task_completion(j.task)
			_jobs.erase(p)
			if j.late:
				GameLog.info("opslaan loopt weer: " + p.get_file())
		else:
			if not j.late:
				GameLog.warn("opslaan duurt langer dan %d ms, het spel gaat door: %s" % [limit_ms, p.get_file()])
			j.late = true
			all = false
	return all

## Bij het afsluiten, als alle scenes al weg zijn: alles wat nog in de rij staat moet op schijf.
static func _hook() -> void:
	if not _hooked:
		_hooked = true
		Engine.get_main_loop().root.tree_exiting.connect(_at_exit)

static func _at_exit() -> void:
	if not settle():
		# de engine wacht anders bij het afsluiten voor altijd op deze werkdraad
		GameLog.warn("afgesloten terwijl het opslaan vastzat")
		OS.kill(OS.get_process_id())
