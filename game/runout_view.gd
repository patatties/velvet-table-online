extends Node
## All-in-runout in beeld: de handen liggen al open terwijl het bord nog komt. Per open hand staat de winstkans groot op
## het naamplaatje en de handnaam eronder; beide veranderen pas als de kaart echt open ligt (TableView.revealed).
## Het rekenen (core/equity.gd) loopt op een andere thread en begint zodra de kaart onderweg is: geen hapering.

const Equity = preload("res://core/equity.gd")
const Runout = preload("res://core/runout.gd")
const Mats = preload("materials.gd")
const UiTheme = preload("ui_theme.gd")

const COUNT_SECS := 0.5        # zo lang telt een kans naar zijn nieuwe waarde

var view
var active := false            # handen open en er komt nog bord
var hands := {}                # stoel -> [2 kaarten], in showvolgorde
var shares := {}               # stoel -> kans die nu getoond wordt (0..1); leeg zolang niet alle handen open liggen
var texts := {}                # stoel -> "62%"
var _board: Array = []         # bord volgens de controller (kan nog onderweg zijn)
var _jobs: Array = []          # [aantal bordkaarten, taak-id, [uitkomst]]
var _named := -1               # voor zoveel open bordkaarten staan de handnamen er
var _labels := {}              # stoel -> Label op het naamplaatje

func setup(p_view) -> void:
	view = p_view
	name = "RunoutView"
	Equity.prepare()
	set_process(false)
	view.ctrl.hand_started.connect(func(_h): clear())
	view.ctrl.board_dealt.connect(_on_board)
	view.ctrl.showdown.connect(_on_showdown)
	view.revealed.connect(_update)

func _exit_tree() -> void:
	_drop_jobs()

func _drop_jobs() -> void:
	for j in _jobs:
		WorkerThreadPool.wait_for_task_completion(j[1])
	_jobs.clear()

func clear() -> void:
	_drop_jobs()
	active = false
	set_process(false)
	hands = {}
	shares = {}
	texts = {}
	_board = []
	_named = -1
	for i in _labels:
		if is_instance_valid(_labels[i]):
			_labels[i].queue_free()
		var st = _stack_label(i)
		if st != null:
			st.visible = true
	_labels.clear()

func _on_board(_phase: int, cards: Array) -> void:
	_board.append_array(cards)
	if active:
		_compute()

func _on_showdown(shown: Dictionary) -> void:
	if _board.size() >= 5 or shown.size() < 2:
		return
	active = true
	hands = shown.duplicate(true)
	_named = _board.size()       # TableView zet de namen bij het omdraaien zelf
	_compute()
	set_process(true)

func _compute() -> void:
	var out := [{}]
	var h := hands.duplicate(true)
	var b := _board.duplicate()
	var id := WorkerThreadPool.add_task(func(): out[0] = Equity.compute(h, b), false, "winstkans")
	_jobs.append([b.size(), id, out])

## De uitslag komt: handnamen bij het volle bord, ook als de laatste kaart net nog niet open lag (doorspoelen).
func finish() -> void:
	if not active:
		return
	_name_hands(_board.size())
	clear()

func _name_hands(n: int) -> void:
	if n == _named or n < 3:
		return
	_named = n
	var names: Dictionary = Runout.names(hands, _board.slice(0, n))
	for i in names:
		view.hand_texts[i] = names[i]
		if view.hand_seen(i):
			view.seats[i]["action"] = names[i]
			view.seats[i]["act_kind"] = "show"
			view._refresh_seat(i)

## Klik of toets: de volgende kaart van het bord komt meteen (een shot dat nog loopt gaat voor).
func _unhandled_input(event: InputEvent) -> void:
	if not active or view.cinema.active or not view.ctrl.has_method("next_runout_card"):
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventKey and event.pressed and not event.echo):
		if view.ctrl.next_runout_card():
			get_viewport().set_input_as_handled()

func _process(_dt: float) -> void:
	_update()

func _update() -> void:
	if not active:
		return
	for i in hands:
		if not view.hand_seen(i):
			return
	_name_hands(mini(view.board_open, _board.size()))
	# de nieuwste berekening voor het bord dat open ligt; oudere vervallen
	while not _jobs.is_empty() and _jobs[0][0] <= view.board_open and WorkerThreadPool.is_task_completed(_jobs[0][1]):
		var j: Array = _jobs.pop_front()
		WorkerThreadPool.wait_for_task_completion(j[1])
		if j[0] == view.board_open or _jobs.is_empty():
			_show(j[2][0])

func _show(now: Dictionary) -> void:
	var was := shares
	shares = now
	texts = Equity.texts(now)
	var best := 0.0
	for i in now:
		best = maxf(best, now[i])
	for i in now:
		var l := _label(i)
		if l == null:
			continue
		var col := UiTheme.GOLD_BRIGHT if now[i] >= best - 1e-6 else Color(UiTheme.CREAM, 0.8 if now[i] > 0.0 else 0.5)
		l.add_theme_color_override("font_color", col)
		var from: float = was.get(i, now[i])
		var to: float = now[i]
		var txt: String = texts[i]
		var t := l.create_tween()
		t.set_speed_scale(view.spd())
		if absf(from - to) > 0.005:
			t.tween_method(func(v: float): l.text = "%d%%" % int(round(v * 100.0)), from, to, COUNT_SECS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		else:
			l.text = txt
		t.parallel().tween_method(func(g: float):
			l.self_modulate = Color.WHITE.lerp(Color(1.5, 1.4, 1.2), g), 1.0, 0.0, 0.7)
		t.tween_callback(func(): l.text = txt)

func _stack_label(i: int):
	if view.plates == null or i >= view.plates.plates.size():
		return null
	return view.plates.plates[i]["stack"]

## Kans-label op het naamplaatje, onder de naam. Wie alles heeft ingezet heeft geen stack: dan vervangt de kans de "0".
func _label(i: int) -> Label:
	if _labels.has(i) and is_instance_valid(_labels[i]):
		return _labels[i]
	var st = _stack_label(i)
	if st == null:
		return null
	var l := Label.new()
	l.add_theme_font_override("font", Mats.ui(700))
	l.add_theme_font_size_override("font_size", 26)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 5)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	st.get_parent().add_child(l)
	st.visible = int(view.ctrl.disp_stack[i]) > 0
	_labels[i] = l
	return l
