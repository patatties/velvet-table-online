extends Node
## Een all-in is een moment: het bedrag groot in beeld zodra de fiches liggen, de muziek en de zee even weg, en iedereen
## kijkt naar wie alles inzet en reageert naar zijn aard. De eigen all-in (in de stoelcamera maakt het eigen personage
## geen gebaar) schuift hier zelf de hele stapel zichtbaar naar voren. Het camerashot zelf hoort bij cinematic.gd.

const ChipStack = preload("chip_stack.gd")
const Audio = preload("audio.gd")
const Mats = preload("materials.gd")
const UiTheme = preload("ui_theme.gd")
const Temper = preload("res://game/avatar/avatar_temperament.gd")
const Social = preload("res://game/avatar/avatar_social.gd")

const PUSH_LEAD := 0.12        # de stapel komt los
const PUSH_SECS := 0.85        # en schuift naar de inzetplek
const BANNER_TOP := 96.0       # onder de potbalk, boven de hoofden aan de overkant
const DUCK_DB := -16.0

var view
var layer: CanvasLayer
var box: VBoxContainer
var title: Label
var amount_l: Label
var _tw: Tween
var _duck_tw: Tween
var _fx: Array = []
var rng := RandomNumberGenerator.new()

## Gaat hier iemand met al zijn fiches in? Ook een call die alles kost.
static func is_allin(ctrl, seat: int, entry: Dictionary) -> bool:
	var t: String = entry.get("t", "")
	return t == "allin" or (t == "call" and int(entry.get("amount", 0)) > 0 and int(ctrl.disp_stack[seat]) == 0)

func setup(p_view) -> void:
	view = p_view
	name = "AllinMoment"
	layer = CanvasLayer.new()
	layer.layer = 6
	add_child(layer)
	box = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", -14)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	title = _text(Mats.heading(700), 30, UiTheme.CREAM, 8)
	amount_l = _text(Mats.serif_bold(), 84, UiTheme.GOLD_BRIGHT, 14)
	box.visible = false
	view.ctrl.hand_started.connect(func(_h): hide_banner())
	view.ctrl.turn_started.connect(func(seat: int, _human: bool, _s: float):
		if seat != 0:
			_fade_out())      # de camera draait naar de volgende speler: het bedrag schuift niet over een gezicht

func _text(font: Font, size: int, col: Color, outline: int) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.03, 0.02, 0.9))
	l.add_theme_constant_override("outline_size", outline)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(l)
	return l

func _exit_tree() -> void:
	for e in _fx:
		e.volume_db = 0.0

# ------------------------------------------------------------------ eigen stapel naar voren

## Schuift `added` aan fiches van de stapel naar de inzetplek; `landed` als ze liggen. Wat er al lag blijft liggen.
## Tot dan staat d["defer_chips_grab"]: voor TableView zitten de fiches "in de hand" (HUD en vegen wachten erop).
func push(d: Dictionary, added: int, landed: Callable) -> void:
	var pile = ChipStack.new(false)
	view.ship.add_child(pile)
	pile.position = d["stack_pos"]
	pile.rotation.y = d["yaw"]
	pile.set_amount(added)
	drop(d)
	d["push_node"] = pile
	var done := func():
		drop(d)
		landed.call()
	d["defer_chips_grab"] = done
	Audio.event_at(view.ship, d["stack_pos"], "chip_sweep")
	var t: Tween = view._tween_on(pile)
	t.tween_interval(PUSH_LEAD)
	t.tween_property(pile, "position", d["bet_pos"], PUSH_SECS).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func():
		if d.get("defer_chips_grab") == done:
			d.erase("defer_chips_grab")
			done.call())

static func drop(d: Dictionary) -> void:
	if d.has("push_node"):
		if is_instance_valid(d["push_node"]):
			d["push_node"].queue_free()
		d.erase("push_node")

# ------------------------------------------------------------------ de tafel reageert

## Meteen bij de handeling: blikken en stemming. Niets hiervan hangt van iemands kaarten af.
func react(seat: int) -> void:
	var dir = view.director
	if dir == null or view.spd() > 3.0:
		return
	if dir.idle != null:
		dir.idle.hush(dir._t, 6.0)       # nu geen slok of blik over zee
	var own: bool = seat == 0 and not view.overview
	# in de stoelcamera kijk je zelf uit de ogen van stoel 0: dan kijken ze echt in de lens
	var head: Vector3 = view.camera.global_position if own else dir._seat_head(seat)
	for i in view.seats.size():
		var a = dir.actor(i)
		if i == seat or a == null or not dir._visible(i):
			continue
		a.look_later(head, rng.randf_range(2.8, 4.0), rng.randf_range(0.15, 0.6), 3)
		if not dir._bot(i):
			continue
		var out: bool = view.seats[i]["folded"] or view.seats[i]["cards"].is_empty()
		_react_one(i, a, out)
	if view.dealer != null and view.dealer.actor != null and is_instance_valid(view.dealer.actor):
		view.dealer.actor.look_at_point(head, 2.2, 2)

func _react_one(i: int, a, out: bool) -> void:
	var gest: bool = view.director.gestures_on()
	match a.temper:
		Temper.CONFIDENT:
			# houdt de blik vast, beweegt niet
			a.set_temp_mood(Social.CONFIDENT if not out else Social.RELAXED, 6.0)
			a.set_calm(1.0, 5.0)
		Temper.NERVOUS:
			# schrikt: onrustig, en wie nog meedoet kijkt nog eens naar zijn kaarten
			a.set_temp_mood(Social.FOCUSED, 6.0)
			a.set_calm(-1.0, 5.0)
			if gest and not out:
				_later(rng.randf_range(0.9, 1.3), i, func(): a.gesture_peek(view.director._local(i, view.director._own_cards_point(i))))
		_:
			# leunt achterover; wie al weg is schudt zijn hoofd of knikt
			a.set_temp_mood(Social.RELAXED if rng.randf() < 0.6 else Social.IRRITATED, 5.0)
			if gest and out:
				_later(rng.randf_range(0.8, 1.6), i, func(): a.play_emote(Social.SHAKE if rng.randf() < 0.6 else Social.NOD))
			elif gest:
				_later(rng.randf_range(0.7, 1.2), i, func(): a.shift_arms())

func _later(secs: float, i: int, fn: Callable) -> void:
	var h = view.ctrl.hand
	get_tree().create_timer(secs / maxf(view.spd(), 0.1)).timeout.connect(func():
		var a = view.director.actor(i)
		if a != null and is_instance_valid(a) and view.ctrl.hand == h and h != null and view._turn_seat != i and not a.hands_busy():
			fn.call())

# ------------------------------------------------------------------ bedrag en stilte

## De fiches liggen: naam en bedrag groot in beeld, en het geluid van de omgeving even terug.
func landed(seat: int, amount: int) -> void:
	if view.spd() > 6.0:
		return
	if view.cinema != null and view.cinema.allin_shot() and view.cinema.shot_seat == seat:
		_hush()
		return      # naam en bedrag staan al onder het gezicht (allin_caption.gd)
	var mine: bool = seat == view.ctrl.human_seat
	title.text = tr("You are all-in") if mine else tr("%s is all-in") % view.ctrl.seat_name(seat)
	amount_l.text = ChipStack.format_amount(amount)
	box.reset_size()
	box.size = box.get_combined_minimum_size()
	var vp: Vector2 = view.get_viewport().get_visible_rect().size
	box.position = Vector2(_free_x(vp, box.size), BANNER_TOP)
	box.pivot_offset = box.size * 0.5
	box.visible = true
	box.modulate.a = 0.0
	box.scale = Vector2.ONE * 1.35
	if _tw != null:
		_tw.kill()
	_tw = create_tween()
	_tw.set_speed_scale(view.spd())
	_tw.tween_property(box, "modulate:a", 1.0, 0.12)
	_tw.parallel().tween_property(box, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_tw.tween_interval(1.7)
	_tw.tween_property(box, "modulate:a", 0.0, 0.45)
	_tw.tween_callback(func(): box.visible = false)
	_hush()

## Waar het bedrag niemands gezicht bedekt: midden boven de tafel als dat kan, anders er zo dicht mogelijk naast.
func _free_x(vp: Vector2, size: Vector2) -> float:
	var heads: Array = []
	for i in view.seats.size():
		if view.seats[i]["avatar"].visible:
			heads.append(view.director._seat_head(i))
	if view.dealer != null and view.dealer.actor != null and is_instance_valid(view.dealer.actor):
		heads.append(view.dealer.actor.rig.bone("Head").global_position)
	var cam: Camera3D = view.camera
	var blocked: Array = []
	for h in heads:
		if cam.is_position_behind(h):
			continue
		var p := cam.unproject_position(h)
		# een hoofd met wat marge, zo groot als het op deze afstand in beeld is
		var r := absf(cam.unproject_position(h + cam.global_transform.basis.x * 0.17).x - p.x)
		blocked.append(Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0))
	if view.plates != null:
		for pl in view.plates.plates:
			if pl["panel"].is_visible_in_tree():
				blocked.append(pl["panel"].get_global_rect().grow(8.0))
	var mid := (vp.x - size.x) * 0.5
	var best := mid
	var least := INF
	for k in 13:
		for side in [1.0, -1.0]:
			var x: float = mid + side * k * vp.y * 0.05
			if x < 24.0 or x + size.x > vp.x - 24.0:
				continue
			var r := Rect2(Vector2(x, BANNER_TOP), size)
			var cost := k * 1.0
			for b in blocked:
				cost += r.intersection(b).get_area()
			if cost < least:
				least = cost
				best = x
	return round(best)

func _fade_out() -> void:
	if not box.visible or box.modulate.a < 0.99:
		return
	_tw.kill()
	_tw = create_tween()
	_tw.set_speed_scale(view.spd())
	_tw.tween_property(box, "modulate:a", 0.0, 0.3)
	_tw.tween_callback(func(): box.visible = false)

func hide_banner() -> void:
	if _tw != null:
		_tw.kill()
	box.visible = false

## Muziek en omgeving zakken even weg. Een eigen versterker-effect per bus: de volumes uit de instellingen blijven af.
func _hush() -> void:
	if Audio.silent():
		return
	if _fx.is_empty():
		for b in [Audio.BUS_MUSIC, Audio.BUS_AMB]:
			var k := AudioServer.get_bus_index(b)
			if k < 0:
				continue
			var fx: AudioEffectAmplify = null
			for e in AudioServer.get_bus_effect_count(k):
				if AudioServer.get_bus_effect(k, e) is AudioEffectAmplify:
					fx = AudioServer.get_bus_effect(k, e)
			if fx == null:
				fx = AudioEffectAmplify.new()
				AudioServer.add_bus_effect(k, fx)
			_fx.append(fx)
	if _duck_tw != null:
		_duck_tw.kill()
	_duck_tw = create_tween()
	_duck_tw.set_speed_scale(view.spd())
	var now: float = _fx[0].volume_db if not _fx.is_empty() else 0.0
	_duck_tw.tween_method(_duck, now, DUCK_DB, 0.15)
	_duck_tw.tween_interval(1.6)
	_duck_tw.tween_method(_duck, DUCK_DB, 0.0, 1.4)

func _duck(db: float) -> void:
	for e in _fx:
		e.volume_db = db
