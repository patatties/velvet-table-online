extends Node
## Korte automatische camerashots (dolly met scherptediepte) bij all-in en een grote pot zonder showdown.
## De showdown en de all-in-runout gebruiken geen shot maar het bovenaanzicht (TableView.auto_overview).
## Altijd overslaanbaar (klik of toets), uit te zetten in de instellingen, en weg zodra de mens aan de beurt is.

const Settings = preload("settings.gd")
const Session = preload("session.gd")
const Graphics = preload("graphics.gd")
const GameLog = preload("game_log.gd")
const AllinShot = preload("allin_shot.gd")
const AllinCaption = preload("allin_caption.gd")

signal state_changed(active: bool)
signal skipped                      # de speler klikte het shot weg

const COOLDOWN_MS := 4500

var view
var active := false
var returning := false           # op de terugweg: de stoelcamera draait dan al naar wie aan de beurt is (TableView._process)
const ALLIN_MIN := 3.0           # zo lang (s, met 0,7 s aanloop) is de all-in minstens in beeld als de volgende speler al aan de beurt is
var _tween: Tween
var _attr: CameraAttributesPractical
var _focus := Vector3.ZERO
var _last_end_ms := -100000
var _kind := ""
var shot_seat := -1               # stoel waar het huidige shot over gaat (het win-shot houdt zijn naamplaatje in beeld)
var _await_human := false        # het eigen personage verschijnt zodra de camera ver genoeg uit zijn hoofd is
const HUMAN_SHOW_DIST := 0.65    # zo ver (m) van het hoofd, anders vult het haar het beeld
const HUMAN_HIDE_DIST := 0.8     # op de terugweg: binnen deze afstand weer verbergen
var _human_shot := false        # het shot gaat over de speler zelf (camera begint en eindigt in zijn hoofd)
var _low: Array = []            # actors die tijdens het shot hun handen laag houden

func setup(v) -> void:
	view = v
	_attr = CameraAttributesPractical.new()
	_attr.dof_blur_amount = 0.05

func enabled() -> bool:
	return Settings.cinematic and not Session.cinematic_off

func _cooldown_ok() -> bool:
	return Time.get_ticks_msec() - _last_end_ms > COOLDOWN_MS

# ------------------------------------------------------------------ aanvragen

## Een close-up is er voor een all-in die ertoe doet: een kort stapeltje (3 big blinds) in een kleine pot krijgt alleen
## het bedrag in beeld (AllinMoment), anders legt een speler zonder fiches elke hand het spel stil.
const SHOT_BET := 10      # big blinds ingezet, of ...
const SHOT_POT := 20      # ... big blinds in de pot

static func worth_allin(bet: int, pot: int, big_blind: int) -> bool:
	return bet >= SHOT_BET * big_blind or pot >= SHOT_POT * big_blind

func request_allin(seat: int) -> void:
	if not enabled() or not _cooldown_ok() or active or view.ctrl.hand == null:
		return
	if seat == view.ctrl.human_seat and view.ctrl.human_controlled:
		return    # het eigen all-in: geen shot, de speler wil direct verder
	var d: Dictionary = view.seats[seat]
	var root: Node3D = d["root"]
	var actor = d.get("actor")
	var head_of := func(a, dflt: Vector3) -> Vector3:      # echte plek van iemands hoofd, ook als hij voorover leunt
		if a != null and is_instance_valid(a) and a.rig != null and a.rig.head_holder != null:
			return view.ship.to_local(a.rig.head_holder.global_position)
		return dflt
	var face := func() -> Vector3: return head_of.call(actor, root.position + Vector3(0, 1.22, 0))
	var others: Array = []
	for i in view.seats.size():
		if i != seat:
			others.append(head_of.call(view.seats[i].get("actor") if i != view.ctrl.human_seat else null, view.seats[i]["root"].position + Vector3(0, 1.2, 0)))
			if i != view.ctrl.human_seat:
				others.append(view.seats[i]["root"].position + Vector3(0, 1.2, 0) - (view.seats[i]["root"] as Node3D).transform.basis.z * 0.08)      # en waar hij zit zodra hij weer rechtop komt
	if view.dealer != null and is_instance_valid(view.dealer.actor):
		others.append(head_of.call(view.dealer.actor, view.ship.to_local(view.dealer.actor.global_position) + Vector3(0, 1.2, 0)))
	var sz: Vector2 = view.get_viewport().get_visible_rect().size
	var aspect := sz.x / maxf(sz.y, 1.0)
	# hij zit nu nog over zijn fiches gebogen en komt zo rechtop: het kader is gekozen voor waar zijn hoofd dan is
	var up: Vector3 = (face.call() as Vector3).lerp(root.position + Vector3(0, 1.23, 0) - root.transform.basis.z * 0.04, 0.75)
	var pts: Array = AllinShot.path(up, -root.transform.basis.z, others, aspect)
	var p0: Vector3 = pts[0]
	var p1: Vector3 = pts[1]
	_allin_lens = pts[2]
	var shift: float = pts[3]
	var tan_h := tan(deg_to_rad(_allin_lens) * 0.5) * aspect
	GameLog.info("allin shot: stoel %d p0=%s p1=%s lens=%.0f plek=%.2f" % [seat, str(p0), str(p1), _allin_lens, shift])
	# kijkt op van zijn fiches, net naast de camera
	if actor != null and is_instance_valid(actor) and actor.has_method("look_later"):
		for k in 5:
			actor.look_later(view.ship.to_global(p1 + Vector3(0, 0.02, 0)), 1.2, 0.3 + 0.6 * k, 3)
	var tgt := {"p": face.call()}
	_focus = tgt["p"]
	_blur = 0.0
	_play("allin", func(w: float) -> Transform3D:
		tgt["p"] = (tgt["p"] as Vector3).lerp(face.call(), 0.12)      # het gezicht blijft in het midden, ook als hij naar voren leunt
		return AllinShot.aim(p0.lerp(p1, w) + (tgt["p"] - up) * 0.35, tgt["p"], shift, tan_h),
		func(_w: float) -> Vector3: return tgt["p"], 3.6, seat)
	# niet alles in het beeld van de actie zelf (samen 20 ms, een hapering): de tekst komt toch pas na 0,45 s op
	_next_frames(seat, [_caption.bind(seat, shift),
		_lower_neighbour_hands.bind(seat, d["stack_pos"])])      # buren rechtop, handen uit beeld

## Voert de stappen uit in de volgende beelden, elk in een eigen beeld, zolang het all-in-shot van `seat` nog loopt.
func _next_frames(seat: int, steps: Array) -> void:
	for step: Callable in steps:
		await get_tree().process_frame
		if not active or returning or _kind != "allin" or shot_seat != seat:
			return
		step.call()

var _cap: CanvasLayer
## Naam en bedrag onder in beeld tijdens het all-in-shot.
func _caption(seat: int, shift: float) -> void:
	if _cap != null and is_instance_valid(_cap):
		_cap.queue_free()
	_cap = AllinCaption.new()
	add_child(_cap)
	_cap.show_text(view.ctrl.seat_name(seat), int(view.ctrl.disp_bet[seat]), shift)

## Het all-in-shot is nog geen ALLIN_MIN bezig: het spel wacht met de volgende beurt (TableView.presentation_busy).
func holding() -> bool:
	return active and not returning and _kind == "allin" and _shot_t < ALLIN_MIN / maxf(view.spd(), 0.1)

## Loopt het all-in-shot nog, ook op de terugweg?
func allin_shot() -> bool:
	return active and _kind == "allin"

func request_win(seat: int, amount: int) -> void:
	if not enabled():
		return
	var ctrl = view.ctrl
	var big: bool = amount >= ctrl.big_blind * 30 or amount >= int(ctrl.expected_total * 0.25)
	if not big:
		return
	var d: Dictionary = view.seats[seat]
	var sp: Vector3 = d["stack_pos"]
	var rp: Vector3 = (d["root"] as Node3D).position
	_lower_neighbour_hands(seat, sp)
	var tgt: Vector3 = win_path(sp, rp, 0.0)[1]
	_play("win", func(w: float) -> Transform3D:
		var pt: Array = win_path(sp, rp, w)
		return _look_at(pt[0], pt[1]),
		func(_w: float) -> Vector3: return tgt, 3.6, seat)

## Baan van het win-shot: [camerapositie, kijkpunt] op moment w (0..1). `sp` = stack van de winnaar, `root_pos` = zijn
## stoel. De camera blijft aan de tafelkant van de stack (richting het midden) en kijkt naar buiten, naar de stack met
## de winnaar erachter. Vroeger liep de boog om de stack heen langs de buitenkant en vloog hij bij een grote pot dwars
## door het personage van de winnaar.
static func win_path(sp: Vector3, root_pos: Vector3, w: float) -> Array:
	var inward := Vector3(-sp.x, 0, -sp.z).normalized()
	var base_a := atan2(inward.x, inward.z)
	var head := root_pos + Vector3(0, 1.18, 0)
	var tgt := sp.lerp(head, 0.45)         # stack onderin beeld, het gezicht van de winnaar erboven
	var a := base_a + lerpf(deg_to_rad(-30), deg_to_rad(20), w)
	var r := lerpf(1.05, 0.85, w)        # niet te dichtbij: de winnaar harkt de pot naar zich toe
	return [Vector3(sp.x + sin(a) * r, sp.y + lerpf(0.40, 0.30, w), sp.z + cos(a) * r), tgt]

## Voor schermafbeeldingen en tests: speel een shot ongeacht de instellingen.
func play_demo() -> void:
	var c := Vector3(0, 0.8, 0.02)
	_play("demo", func(w: float) -> Transform3D:
		var a := lerpf(deg_to_rad(-38), deg_to_rad(38), w)
		var r := lerpf(2.15, 1.7, w)
		var h := lerpf(1.6, 1.3, w)
		return _look_at(Vector3(sin(a) * r, h, cos(a) * r + 0.05), c),
		func(_w: float) -> Vector3: return c, 6.0, -1)

# ------------------------------------------------------------------ afspelen

## Overgang tussen twee camerastanden zonder kanteling: positie lineair, richting via draaihoek (yaw) en kijkhoek (pitch),
## zonder roll. Transform3D.interpolate_with draait over de kortste boog en kantelde de horizon bij het aanvliegen
## vanuit het bovenaanzicht naar het win-shot aan de andere kant van de tafel.
static func blend(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	var ea := a.basis.get_euler(EULER_ORDER_YXZ)
	var eb := b.basis.get_euler(EULER_ORDER_YXZ)
	var yaw := lerp_angle(ea.y, eb.y, w)
	var pitch := lerpf(ea.x, eb.x, w)
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ), a.origin.lerp(b.origin, w))

func _look_at(pos: Vector3, target: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(target - pos, Vector3.UP), pos)

func _play(kind: String, pose: Callable, focus: Callable, dur: float, seat: int) -> void:
	if _tween != null:
		_tween.kill()
	_kind = kind
	returning = false
	_shot_t = 0.0
	_next_up = false
	shot_seat = seat
	GameLog.info("cinematic shot: %s (stoel %d)" % [kind, seat])
	var rig: Node3D = view.rig
	_human_shot = seat == view.ctrl.human_seat and view.ctrl.human_controlled
	if _human_shot and view.overview:
		# in het bovenaanzicht is het eigen personage al helemaal te zien
		view.show_human_avatar(true)
	elif _human_shot:
		# de camera begint in het hoofd van de speler zelf: het personage pas tonen als de camera eruit is (anders een beeld vol haar)
		view.show_human_avatar(false)
		_await_human = true      # _process toont het personage zodra de camera ver genoeg van zijn hoofd is
	var first: Transform3D = pose.call(0.0)
	var cur: Transform3D = rig.transform
	_set_active(true)
	var speed: float = view.spd()
	_tween = create_tween()
	_tween.tween_method(func(b: float): rig.transform = blend(cur, first, b), 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_method(func(w: float):
		rig.transform = pose.call(w)
		_focus = focus.call(w), 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(func(): _return_to_base(0.9))
	_apply_dof()

func abort(fast := true) -> void:
	if not active:
		return
	if _tween != null:
		_tween.kill()
	_return_to_base(0.35 if fast else 0.9)

## De volgende speler is aan de beurt: het all-in-shot rondt af, zodat de camera bij hem is voordat hij handelt.
func next_player(seat: int) -> void:
	if not active or returning or _kind != "allin" or seat == shot_seat:
		return
	_next_up = true      # _process rondt af zodra het minimum om is

## Verticale beeldhoek van het shot bij 16:9: het all-in-shot is een portret, zodat de buren buiten beeld blijven.
var _allin_lens := 40.0
func lens() -> float:
	return _allin_lens if _kind == "allin" else 54.0

func skip() -> void:
	abort(true)
	skipped.emit()

func _return_to_base(secs: float) -> void:
	returning = true
	if _cap != null and is_instance_valid(_cap):
		_cap.fade_out()
		_cap = null
	var rig: Node3D = view.rig
	var cur: Transform3D = rig.transform
	var base: Transform3D = view.base_transform()
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_method(func(b: float):
		rig.transform = blend(cur, view.base_transform(), b)
		# de camera zelf kan door het meekijken (TableView._attn) wat van de rig af staan: de dichtste telt
		var near := minf(rig.transform.origin.distance_to(view.SEAT_CAM_POS), (rig.transform * view.camera.position).distance_to(view.SEAT_CAM_POS))
		if _human_shot and near < HUMAN_HIDE_DIST:
			_human_shot = false      # de camera zit bijna weer in het hoofd: personage verbergen (in het overzicht blijft het)
			view.show_human_avatar(view.overview), 0.0, 1.0, secs).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_callback(_finish)

func _finish() -> void:
	returning = false
	_await_human = false
	view.rig.transform = view.base_transform()
	view.show_human_avatar(view.overview)
	view.camera.attributes = null
	_release_hands()
	_last_end_ms = Time.get_ticks_msec()
	_set_active(false)

func _set_active(on: bool) -> void:
	if active == on:
		return
	active = on
	set_process(on)
	state_changed.emit(on)

func _apply_dof() -> void:
	if Graphics.dof_allowed and DisplayServer.get_name() != "headless":
		view.camera.attributes = _attr
		_attr.dof_blur_far_enabled = true
		_attr.dof_blur_near_enabled = true
	else:
		view.camera.attributes = null

## Opwarmen (TableView._warm_up): een paar frames scherptediepte aan onder de fade-in, zodat de eerste shot niet hapert.
func warm_up(on: bool) -> void:
	if active:
		return
	if _cap != null and is_instance_valid(_cap):
		_cap.queue_free()
	_cap = null
	if on:
		# de letters van naam en bedrag alvast in de letterkast: anders maakt de eerste all-in ze allemaal in een beeld
		var names := ""
		for i in view.seats.size():
			names += view.ctrl.seat_name(i)
		_cap = AllinCaption.new()
		add_child(_cap)
		_cap.warm(names)
	if on and Graphics.dof_allowed and DisplayServer.get_name() != "headless":
		_attr.dof_blur_far_enabled = true
		_attr.dof_blur_near_enabled = true
		_attr.dof_blur_far_distance = 3.0
		_attr.dof_blur_near_distance = 0.3
		view.camera.attributes = _attr
	else:
		view.camera.attributes = null

var _shot_t := 0.0        # speltijd in dit shot (s); gelijk op met de beweging, ook als een frame lang duurt
var _next_up := false
var _blur := 0.0          # sterkte van de scherptediepte in het all-in-shot (0..1)
func _process(dt: float) -> void:
	_shot_t += dt
	if _next_up and active and not returning and not holding():
		_next_up = false
		_return_to_base(0.7)
	if _await_human and active and _human_shot and view.rig.transform.origin.distance_to(view.SEAT_CAM_POS) > HUMAN_SHOW_DIST:
		_await_human = false
		view.show_human_avatar(true)
	if not active or view.camera.attributes == null:
		return
	var dist: float = view.camera.global_position.distance_to(view.ship.to_global(_focus))
	if _kind == "allin":
		# alleen hij is scherp: wie er toch nog aan de rand zit, dichterbij of verder weg, vervaagt
		# de aanvlucht en de terugweg blijven scherp: het vervagen komt op als hij in beeld staat
		_blur = move_toward(_blur, 1.0 if _shot_t > 0.5 / maxf(view.spd(), 0.1) and not returning else 0.0, dt * 2.5 * view.spd())
		_attr.dof_blur_amount = maxf(0.11 * _blur, 0.001)
		_attr.dof_blur_far_distance = dist + 0.22
		_attr.dof_blur_far_transition = 0.7
		_attr.dof_blur_near_distance = maxf(dist - 0.20, 0.1)
		_attr.dof_blur_near_transition = 0.2
		return
	_attr.dof_blur_amount = 0.05
	_attr.dof_blur_far_distance = dist * 1.12
	_attr.dof_blur_far_transition = maxf(dist * 1.6, 2.0)
	_attr.dof_blur_near_distance = maxf(dist * 0.55, 0.1)
	_attr.dof_blur_near_transition = maxf(dist * 0.4, 0.2)

func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	var press := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		press = true
	elif event is InputEventKey and event.pressed and not event.echo:
		press = true
	if press:
		skip()
		get_viewport().set_input_as_handled()

## Win-shot: de handen van de buren (alle stoelen binnen NEIGHBOUR_RANGE van de stack van de winnaar) gaan naar hun
## schoot, zodat er geen losse handen onderin of aan de rand van het beeld hangen. Na het shot weer normaal.
const NEIGHBOUR_RANGE := 1.9
func _lower_neighbour_hands(seat: int, sp: Vector3) -> void:
	_release_hands()
	for j in view.seats.size():
		if j == seat:
			continue
		var a = view.seats[j].get("actor")
		if a == null or not is_instance_valid(a) or not a.has_method("hands_low"):
			continue
		if (view.seats[j]["stack_pos"] as Vector3).distance_to(sp) < NEIGHBOUR_RANGE:
			a.hands_low(true)
			_low.append(a)

func _release_hands() -> void:
	for a in _low:
		if is_instance_valid(a):
			a.hands_low(false)
	_low.clear()
