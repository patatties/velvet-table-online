extends Node
## Het moment na een grote pot of een uitschakeling. Gewone handen raken dit niet (BigMoment.is_moment).
##  1. Dicht op de fiches: de stapel van de winnaar groeit (WinChips), daarna blijft het beeld nog even staan. Win je
##     zelf, dan is dat je eigen stapel zoals jij hem ziet; wint een ander, dan zijn stapel met zijn gezicht erboven.
##  2. Het gezicht van de verliezer, die baalt en iets zegt; een ander aan tafel reageert.
##  3. Is hij zijn laatste fiches kwijt: hij groet, staat op en loopt weg (AvatarLeave).
##  4. Terug naar je stoel. TableController wacht met de volgende hand op busy().
## Hoe lang elk deel duurt staat in BigMoment. Klik of toets: alles meteen klaar. Staan de camerashots uit, dan gebeurt
## hetzelfde zonder camera. Na een eigen fold (versneld) een enkel kort shot: de winnaar, of wie eruit ligt. Sloeg je
## de hand over (N), dan alleen het weglopen, binnen de gewone pauze.

const BigMoment = preload("res://core/big_moment.gd")
const AvatarLeave = preload("avatar/avatar_leave.gd")
const Social = preload("avatar/avatar_social.gd")
const Voice = preload("voice.gd")
const GameLog = preload("game_log.gd")
const Audio = preload("audio.gd")
const Pacing = preload("res://core/pacing.gd")

const CARDS_FIRST := 0.9       # na een showdown: zo lang eerst de winnende kaarten in het bovenaanzicht
const PAYOUT_CAP := 7.0
const FF_LEAVE_SPEED := 1.4

signal finished

var view
var running := false
var closing := false           # camera terug naar de stoel; de banner mag weg
var plan := {}                 # BigMoment.read van deze hand
var was_moment := false        # deze hand had een moment (de volgende hand wacht dan ook op de banner)
var quick := false             # versneld na een eigen fold: korte versie
var brief := false             # uitschakeling in een kleine pot: zonder shots, hij loopt weg terwijl er uitbetaald wordt
var _plan_for := {}
var _gen := 0
var _shot_t := 0.0
var _clock := 0.0             # speltijd, geen echte klok: op een trage pc breekt niets af
var zoom := 1.0                # beeldhoek t.o.v. normaal: op een gezicht wat langer brandpunt (TableView.cam_fov)
var _zoom_to := 1.0
var _leaving: Array = []

func setup(p_view) -> void:
	view = p_view
	name = "RewardMoment"
	view.win_chips.first_payout.connect(func(i):
		if running and plan["big"] and i == plan["winner"]:
			Audio.event("win_glow", 0.0 if _human(i) else -6.0))
	view.cinema.skipped.connect(func(): if running: skip())

## Mag er een moment zijn? Snelle autoplay (tests) wacht nergens op.
func allowed() -> bool:
	return view.ctrl.get("wait_for_presentation") == true

func prepare(result: Dictionary) -> Dictionary:
	if is_same(result, _plan_for):
		return plan
	_plan_for = result
	var put: Array = []
	var stacks: Array = []
	for s in view.ctrl.table.seats:
		put.append(s.total)
		stacks.append(s.stack)
	plan = BigMoment.read(result, put, stacks, int(view.ctrl.big_blind))
	var m = view.ctrl.get("ff_mult")
	var ff := float(m) if m != null else 1.0
	quick = ff > 1.0
	var s = view.ctrl.get("stakes")
	brief = BigMoment.is_brief(plan, float(s) if s != null else 1.0)
	was_moment = allowed() and BigMoment.is_moment(plan) and ff < Pacing.SKIP_SPEED
	return plan

## Doet dit moment de reactie van deze stoel zelf (dan laat de rest van het spel hem met rust)?
func owns(seat: int) -> bool:
	return was_moment and (seat == plan["loser"] or plan["busts"].has(seat))

func busy() -> bool:
	return running

## Blijft de winst-banner nog staan?
func holds_banner() -> bool:
	return running and not closing

func _human(i: int) -> bool:
	return i == view.ctrl.human_seat and view.ctrl.human_controlled

func start(result: Dictionary) -> void:
	finish_now()
	prepare(result)
	if not allowed() or not BigMoment.is_moment(plan):
		return
	_gen += 1
	if not was_moment:
		_leave_only(_gen)
		return
	running = true
	closing = false
	_zoom_to = 1.0
	if view.ctrl.get("log_tempo") == true:
		GameLog.info("MOMENT stoel %d wint %.0f bb, verliezer %d, uit %s" % [plan["winner"], plan["bb"], plan["loser"], str(plan["busts"])])
	if brief:
		_run_brief(_gen, result.get("showdown", false))
	elif quick:
		_run_quick(_gen)
	else:
		_run(_gen, result.get("showdown", false))

# ------------------------------------------------------------------ verloop

func _run(gen: int, showdown: bool) -> void:
	var w: int = plan["winner"]
	var l: int = plan["loser"]
	var own := _human(w)
	var f := 1.0 if _cam() else 0.5      # zonder filmcamera is er minder te zien: korter
	await _sleep(CARDS_FIRST if showdown else 0.3)
	if gen != _gen: return
	if plan["big"]:
		_chips_shot(w, own)
		_say(w, "win_big" if showdown else "win", 0.5, 0.35 if own else 0.8)
	var t0 := _clock
	while view.win_chips.busy() and _clock - t0 < PAYOUT_CAP:
		await get_tree().process_frame
		if gen != _gen: return
	if plan["big"]:
		await _sleep(f * BigMoment.chips_secs(own, plan["size"]))
		if gen != _gen: return
	if l >= 0 and not _human(l):
		var out: bool = plan["busts"].has(l)
		_face_shot(l)
		await _sleep(0.5)
		if gen != _gen: return
		_lose(l, out)
		_others(w, l)
		await _sleep(BigMoment.BUST_WAIT if out else f * BigMoment.loser_secs(own, plan["size"]))
		if gen != _gen: return
	elif l >= 0:
		# je verliest zelf: de winnaar kijkt je aan, een ander zegt iets; ben je alles kwijt, dan duurt dat iets langer
		_home()
		_to_you(w, l)
		await _sleep(2.4 if plan["busts"].has(l) else 1.2)
		if gen != _gen: return
	if await _leave(gen, view.spd()):
		return
	if own and view.ctrl.table.seats.filter(func(s): return s.stack > 0).size() == 1:
		await _champion(gen)
		if gen != _gen: return
	closing = true
	_home()
	await _sleep(BigMoment.RETURN)
	if gen != _gen: return
	_done()

## Na een eigen fold: de versnelde uitbetaling afwachten, dan een kort shot en door.
func _run_quick(gen: int) -> void:
	var t0 := _clock
	while (view.win_chips.busy() or float(view.ctrl.ff_mult) > 1.0) and _clock - t0 < PAYOUT_CAP:
		await get_tree().process_frame
		if gen != _gen: return
	var l: int = plan["loser"]
	var out: bool = l >= 0 and plan["busts"].has(l) and not _human(l)
	if out:
		_face_shot(l)
		_say(l, "bust", 0.3)
	else:
		_winner_shot(plan["winner"])
		_say(plan["winner"], "win", 0.3, 0.8)
	await _sleep(BigMoment.QUICK * (0.6 if out else 1.0))
	if gen != _gen: return
	if await _leave(gen, FF_LEAVE_SPEED):
		return
	closing = true
	_home()
	await _sleep(BigMoment.RETURN)
	if gen != _gen: return
	_done()

## Kleine pot: wie eruit ligt baalt, staat op en loopt weg terwijl de fiches al naar de winnaar gaan.
func _run_brief(gen: int, showdown: bool) -> void:
	await _sleep(BigMoment.BRIEF_FIRST if showdown else 0.3)
	if gen != _gen: return
	var l: int = plan["loser"]
	if l >= 0 and not _human(l):
		_say(l, "bust", 0.2)
	if await _leave(gen, BigMoment.BRIEF_LEAVE):
		return
	closing = true
	_done()

## Iedereen die uitgeschakeld is staat op en loopt weg. true = onderbroken.
func _leave(gen: int, speed: float) -> bool:
	_leaving = plan["busts"].filter(func(i): return not _human(i) and view.seats[i]["avatar"].visible)
	if _leaving.is_empty():
		return false
	for i in _leaving:
		var a = view.seats[i].get("actor")
		a.set_cards(null)
		view.seats[i]["leaving"] = true
		view._refresh_seat(i)
		AvatarLeave.start(a, -1.0, speed)
		if view.ctrl.has_method("tell_out"):
			view.ctrl.tell_out(i)
		view.director.glance_all(view.director._seat_head(i), 2.0, 0.8, i, 2, 0.7)
	var secs := AvatarLeave.SECS / maxf(speed, 0.1)
	await get_tree().create_timer(secs).timeout
	if gen != _gen:
		return true
	_gone()
	return false

func _leave_only(gen: int) -> void:
	await _leave(gen, FF_LEAVE_SPEED)

func _gone() -> void:
	for i in _leaving:
		view.seats[i]["gone"] = true
		view.seats[i].erase("leaving")
		view._refresh_seat(i)
		AvatarLeave.reset(view.seats[i].get("actor"))
	_leaving.clear()

func _done() -> void:
	running = false
	closing = false
	finished.emit()

## Overslaan: fiches op hun plek, wie wegloopt vervaagt snel, camera terug.
func skip() -> void:
	if not running or closing:
		return
	_gen += 1
	var gen := _gen
	closing = true
	view.win_chips.finish_now()
	if view.cinema.active and not view.cinema.returning:
		view.cinema.abort(true)
	for i in plan["busts"]:
		if not _human(i) and not _leaving.has(i) and not view.seats[i].get("gone", false):
			_leaving.append(i)
	var t := 0.0
	while t < 0.35:
		await get_tree().process_frame
		if gen != _gen: return
		t += get_process_delta_time()
		for i in _leaving:
			AvatarLeave.fade(view.seats[i]["actor"], clampf(t / 0.3, 0.0, 1.0))
	_gone()
	_done()
	if view.ctrl.has_method("tell_out"):
		view.ctrl.tell_out()

## Nieuwe hand (of LAN: de host gaat door): alles direct in de eindstand.
func finish_now() -> void:
	_gen += 1
	_gone()
	for d in view.seats:
		AvatarLeave.reset(d.get("actor"))
	if running:
		if view.cinema.active and not view.cinema.returning:
			view.cinema.abort(true)
		_done()

func _unhandled_input(event: InputEvent) -> void:
	if not running or closing or view.cinema.active:
		return
	if (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) \
			or (event is InputEventKey and event.pressed and not event.echo):
		skip()
		get_viewport().set_input_as_handled()

## Tafel verlaten midden in een moment: alles wat nog wacht stopt.
func _exit_tree() -> void:
	_gen += 1

func _process(dt: float) -> void:
	_clock += dt
	_shot_t += dt * view.spd()
	zoom = lerpf(zoom, _zoom_to if running else 1.0, 1.0 - exp(-4.0 * dt * view.spd()))

func _sleep(sec: float) -> void:
	await get_tree().create_timer(maxf(sec, 0.01) / maxf(view.spd(), 0.1)).timeout

# ------------------------------------------------------------------ beeld

func _cam() -> bool:
	return view.cinema.enabled() and view.debug_pose == null

## Camera terug naar de stoel (of naar het bovenaanzicht als de speler dat zelf koos).
func _home() -> void:
	_zoom_to = 1.0
	if view.cinema.active and not view.cinema.returning:
		view.cinema._return_to_base(BigMoment.RETURN / maxf(view.spd(), 0.1))
	else:
		view.end_auto_overview()

func _shoot(pose: Callable, seat: int) -> void:
	view.leave_auto_overview()
	_shot_t = -0.7          # eerst de aanloop van Cinematic._play
	view.cinema._play("reward", func(_w: float) -> Transform3D:
		var p: Array = pose.call(maxf(_shot_t, 0.0))
		return view.cinema._look_at(p[0], p[1]),
		func(_w: float) -> Vector3: return pose.call(maxf(_shot_t, 0.0))[1], 30.0, seat)

func _chips_shot(w: int, own: bool) -> void:
	if not _cam():
		return
	var sp: Vector3 = view.seats[w]["stack_pos"]
	var rp: Vector3 = view.seats[w]["root"].position
	if own:
		_shoot(func(t: float) -> Array: return own_path(sp, rp, t), -1)
	else:
		_winner_shot(w)

func _winner_shot(w: int) -> void:
	if not _cam():
		return
	var sp: Vector3 = view.seats[w]["stack_pos"]
	var rp: Vector3 = view.seats[w]["root"].position
	view.cinema._lower_neighbour_hands(w, sp)
	_zoom_to = 0.95
	var way := clear_way(func(x: float) -> Array: return winner_path(sp, rp, 1.5, x), _other_heads(w), _half_width(), 1.0)
	_shoot(func(t: float) -> Array: return winner_path(sp, rp, t, way), w)

func _face_shot(l: int) -> void:
	if not _cam():
		return
	var rp: Vector3 = view.seats[l]["root"].position
	var a = view.seats[l]["actor"]
	var out: bool = plan["busts"].has(l)
	# schuin vanaf de kant van de dealer, tenzij daar een ander hoofd groot in beeld komt (zie clear_way)
	var inward := Vector3(-rp.x, 0, -rp.z)
	var side := 1.0 if Vector3(inward.z, 0, -inward.x).dot(view.seat_point(view.DEALER_THETA) - rp) >= 0.0 else -1.0
	_zoom_to = 0.8 if out else 0.68
	side = clear_way(func(x: float) -> Array: return face_path(rp, 1.5, out, 0.0, x), _other_heads(l), _half_width(), side)
	_shoot(func(t: float) -> Array: return face_path(rp, t, out, float(a.rise), side), l)

## Halve beeldbreedte (rad) van het shot dat nu begint.
func _half_width() -> float:
	var size: Vector2 = view.get_viewport().get_visible_rect().size
	return minf(atan(tan(deg_to_rad(view.SEAT_CAM_FOV * _zoom_to) * 0.5) * size.x / maxf(size.y, 1.0)), deg_to_rad(view.CAM_MAX_HFOV * 0.5))

## Hoofden van de anderen en de dealer, iets over de tafel geleund (zo zitten ze na een grote hand).
func _other_heads(l: int) -> Array:
	var feet: Array = [view.seat_point(view.DEALER_THETA)]
	for i in view.seats.size():
		if i != l and i != 0 and view.seats[i]["avatar"].visible and not view.seats[i].get("gone", false):
			feet.append(view.seats[i]["root"].position)
	return feet.map(func(p: Vector3) -> Vector3: return p + Vector3(-p.x, 0, -p.z).normalized() * LEAN + Vector3(0, 1.16, 0))

const LEAN := 0.15
const HEAD_R := 0.17

## Hoe ver moet de camera opzij (1 = de gewone afstand aan de ene kant, -1 aan de andere), zodat er zo min mogelijk van een
## ander hoofd in beeld staat? `path`(opzij) geeft [plek, kijkpunt]; bij gelijke stand wint wat het dichtst bij `prefer` ligt.
static func clear_way(path: Callable, heads: Array, half: float, prefer: float) -> float:
	var best := prefer
	var least := INF
	for k in range(-10, 11):
		var way := k * 0.25
		var p: Array = path.call(way)
		var cost := absf(way - prefer) * 0.004 + heads_in_view(p, heads, half)
		if cost < least:
			least = cost
			best = way
	return best

## Maat voor de hoofden die in beeld staan: een hoofd dat groot is of verder naar het midden staat telt zwaarder. 0 = geen.
static func heads_in_view(p: Array, heads: Array, half: float) -> float:
	var to: Vector3 = p[1] - p[0]
	var sum := 0.0
	for h: Vector3 in heads:
		var d: Vector3 = h - p[0]
		var r := atan(HEAD_R / maxf(d.length(), 0.05))
		sum += maxf(0.0, half + r - d.angle_to(to)) * r
	return sum

static func _ease(t: float, secs: float) -> float:
	return 1.0 - exp(-2.2 * t / secs)

## Je eigen stapel, gezien vanaf je stoel: rustig ernaartoe, de tafel erachter. [plek, kijkpunt]
static func own_path(sp: Vector3, root_pos: Vector3, t: float) -> Array:
	var inward := Vector3(-root_pos.x, 0, -root_pos.z).normalized()
	var k := _ease(t, 4.0)
	return [sp - inward * lerpf(0.5, 0.4, k) + Vector3(0, lerpf(0.4, 0.3, k), 0), sp + inward * 0.12 + Vector3(0, 0.03, 0)]

## Stapel van een ander met zijn gezicht erboven.
static func winner_path(sp: Vector3, root_pos: Vector3, t: float, way := 1.0) -> Array:
	var inward := Vector3(-sp.x, 0, -sp.z).normalized()
	var side := Vector3(inward.z, 0, -inward.x)
	var k := _ease(t, 4.0)
	var head := root_pos + Vector3(0, 1.18, 0)
	return [sp + inward * lerpf(1.12, 0.98, k) + side * 0.22 * way + Vector3(0, 0.4, 0), sp.lerp(head, 0.55)]

## Gezicht van de verliezer. Loopt hij weg (`out`), dan staat de camera verder en gaat hij mee omhoog.
static func face_path(root_pos: Vector3, t: float, out: bool, rise: float, way := 1.0) -> Array:
	var inward := Vector3(-root_pos.x, 0, -root_pos.z).normalized()
	var side := Vector3(inward.z, 0, -inward.x)
	var head := root_pos + Vector3(0, 1.16, 0)
	var far := lerpf(1.3, 1.18, _ease(t, 3.0))
	if out:
		far = lerpf(1.45, 1.35, _ease(t, 3.0)) + 0.12 * rise
	return [head + inward * far + side * (0.42 if out else 0.28) * way + Vector3(0, 0.1 + 0.12 * rise, 0), head + Vector3(0, -0.1 + 0.2 * rise, 0)]

# ------------------------------------------------------------------ reacties

func _say(seat: int, what: String, delay := 0.0, chance := 1.0) -> void:
	var v = view.voices
	if v == null or not v.enabled() or not v.chatter() or randf() > chance:
		return
	v.say(seat, [what if what.right(1).is_valid_int() else Voice.variant(what)], delay)

func _lose(l: int, out: bool) -> void:
	var a = view.seats[l].get("actor")
	if a != null and is_instance_valid(a):
		a.set_temp_mood(Social.DISAPPOINTED if out or randf() < 0.6 else Social.IRRITATED, 6.0)
		a.gesture_lose()
	if out:
		_say(l, "bust", 0.5)
	else:
		_say(l, "unlucky_1" if randf() < 0.5 else "nice_hand", 0.3)

## Een ander aan tafel leeft mee; de rest kijkt even naar de verliezer.
func _others(w: int, l: int) -> void:
	view.director.glance_all(view.director._seat_head(l), 1.8, 0.7, l, 2, 0.7)
	var who := _bystander(w, l)
	if who < 0:
		return
	var a = view.seats[who].get("actor")
	a.play_emote(Social.APPLAUD if randf() < 0.35 else (Social.NOD if randf() < 0.6 else Social.SHAKE))
	if not plan["busts"].has(l):
		_say(who, "unlucky_0", 1.3, 0.6)

func _bystander(w: int, l: int) -> int:
	var list: Array = []
	for i in view.seats.size():
		if i != w and i != l and not _human(i) and view.seats[i]["avatar"].visible and view.ctrl.table.seats[i].stack > 0:
			list.append(i)
	return -1 if list.is_empty() else list[randi() % list.size()]

## Je verliest zelf een grote pot: de tafel kijkt naar jou.
func _to_you(w: int, l: int) -> void:
	view.director.glance_all(view.director._seat_head(l), 2.4, 0.5, l, 2, 1.0)
	var out: bool = plan["busts"].has(l)
	_say(w, "nice_hand_1" if out else "unlucky_0", 0.5, 1.0 if out else 0.7)
	if out:
		var who := _bystander(w, l)
		if who >= 0:
			view.seats[who]["actor"].play_emote(Social.NOD)

## Alles gewonnen: terug op je stoel, de dealer tegenover je feliciteert.
func _champion(gen: int) -> void:
	_home()
	await _sleep(BigMoment.RETURN)
	if gen != _gen: return
	var d = view.get("dealer")
	if d != null and d.actor != null and is_instance_valid(d.actor):
		d.actor.play_emote(Social.APPLAUD)
	if view.voices != null and view.voices.chatter():
		view.voices.dealer_say(["nice_hand_1"], 0.2)
	await _sleep(2.4)
