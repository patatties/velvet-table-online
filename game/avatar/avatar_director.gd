extends RefCounted
## AvatarDirector: regisseert het leven aan tafel. Vertaalt spelgebeurtenissen naar kijkrichtingen, gebaren,
## stemmingen en emotes van de AvatarActors. Bots kiezen hun stemming op basis van het verloop van het spel
## (stack t.o.v. de rest, wie er verhoogt, winst/verlies, folds); de mens kiest zelf (emote-menu).
## Daarbovenop:
##   blik     - iedereen kijkt naar wie aan de beurt is of inzet, naar het bord als er een kaart valt, naar de getoonde
##              kaarten en de winnaar bij de showdown, en af en toe naar de eigen kaarten of fiches; niet allemaal
##              tegelijk (reactietijd), met prioriteiten (een eigen gebaar gaat voor rondkijken);
##   idle     - wachtende bots doen kleine dingen (avatar_idle.gd), hooguit twee tegelijk;
##   tells    - bots verraden hun hand een beetje (avatar_tells.gd): per personage vaste, subtiele signalen, met ruis.
##              Alleen bots, en alleen als hun kaarten op deze machine bekend zijn (netwerk: niet bij andere spelers).
## Alles is lokaal (wat de actors ermee doen); er gaat niets over het netwerk. Werkt via de actor-methoden, dus ook
## voor andere rigs (MetaHuman) met dezelfde proxy-interface.

const Later = preload("res://game/later.gd")
const Social = preload("avatar_social.gd")
const Tells = preload("avatar_tells.gd")
const Idle = preload("avatar_idle.gd")
const EmotePlay = preload("emote_play.gd")
const Bot = preload("res://core/bot.gd")
const GameLog = preload("res://game/game_log.gd")
const Winnings = preload("res://core/winnings.gd")
const Settings = preload("res://game/settings.gd")

const OWN_PEEK := 2.5         # s na het begin van de hand (dan is er gedeeld) kijk je in je eigen kaarten
const PRONOUNCED_FIDGETS := ["touchface", "scratch", "touchhair", "thoughtful", "shrug"]
const PRONOUNCE_COOLDOWN := 18.0     # R2-071: afkoeltijd per personage voor uitgesproken gebaren (s)
const FOLDED_GLANCE_MIN := 3.5       # R2-076: gefolde spelers leven alleen klein mee (oog/hoofd)
const FOLDED_GLANCE_MAX := 8.0
const SHOWDOWN_FREEZE := 9.0         # R2-077: vanaf de laatste call geen nieuwe grote routine
const BET_REACT_BODY := 0.06         # R2-072: bij een nieuwe bet eerst ogen/hoofd, romp pas bij reiken

## Klein optioneel zijaanblik van het eigen bovenlichaam (R2-079/081/094): een tweede camera in een SubViewport
## toont kort de eigen schouderlijn/rughoek/steunarm op een vrij hoekje van het scherm. De hoofd camera blijft staan.
class PreviewInset extends CanvasLayer:
	var view
	var sub: SubViewport
	var cam: Camera3D
	var frame: TextureRect
	var active := false
	var _tw: Tween

	func setup(p_view) -> void:
		view = p_view
		layer = 26
		sub = SubViewport.new()
		sub.name = "PosturePreviewViewport"
		sub.size = Vector2i(360, 270)
		sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
		(view as Node).add_child(sub)
		cam = Camera3D.new()
		cam.fov = 38.0
		cam.near = 0.05
		cam.far = 100.0
		sub.add_child(cam)
		cam.current = true
		frame = TextureRect.new()
		frame.name = "PosturePreview"
		frame.texture = sub.get_texture()
		frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		frame.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		frame.anchor_left = 1.0
		frame.anchor_right = 1.0
		frame.offset_left = -244.0
		frame.offset_right = -24.0
		frame.offset_top = 190.0
		frame.offset_bottom = 355.0
		frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.modulate.a = 0.0
		frame.visible = false
		add_child(frame)

	func show_seat(seat_root: Node3D, secs := 1.9) -> bool:
		if view == null or seat_root == null or not is_instance_valid(seat_root) or not is_inside_tree():
			return false
		if not (view is Node3D) or not seat_root.is_inside_tree():
			return false
		var xf: Transform3D = seat_root.global_transform
		var side_pos: Vector3 = xf * Vector3(1.25, 1.22, 0.10)
		var target: Vector3 = xf * Vector3(0.0, 1.00, 0.02)
		cam.global_transform = view._cam_transform(side_pos, target)
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		frame.visible = true
		active = true
		if _tw != null and _tw.is_valid():
			_tw.kill()
		frame.modulate.a = 0.0
		_tw = create_tween()
		_tw.tween_property(frame, "modulate:a", 1.0, 0.18)
		_tw.tween_interval(maxf(secs - 0.4, 0.1))
		_tw.tween_property(frame, "modulate:a", 0.0, 0.22)
		_tw.tween_callback(func():
			active = false
			frame.visible = false
			sub.render_target_update_mode = SubViewport.UPDATE_DISABLED)
		return true

var view                      # TableView
var rng := RandomNumberGenerator.new()
var idle := Idle.new()
var emotes: EmotePlay           # emotes van spelers en bots, winstmomenten
var tells := {}               # stoel -> Tells (alleen bots)
var _next_glance: Array = []  # per stoel: tijdstip van de volgende blikwisseling
var _t := 0.0
var _folded: Array = []
var _invested: Array = []
var _turn := -1
var _fast := false            # testmodus met hoge snelheid: geen gebaren (alles meteen)
var _hand_end_t := -100.0     # tijdstip van de laatste handuitslag (VT-051: geen wegdraaien vlak erna)
var _recap: Array = []        # openbare gebeurtenissen van deze hand (VT-140)
var _recap_hand := 0
var _recap_t0 := 0.0
var last_recap: Dictionary = {}   # samenvatting van de laatste hand (openbaar; voor terugblik/log)
var _emote_react_until := {}  # stoel -> tijdstip tot wanneer geen automatisch antwoord (VT-057)
var _welcomed := false         # één klein welkom per aanschuiven (review VT-115): nooit herhalen
var welcomed_seat := -1        # wie er knikte (voor log/tests)
var last_arrival_life: Array = []   # wat er al liep bij het binnenkomen (review VT-114): [[stoel, soort, vertraging], ...]
# R2-071/076/077: gedrag per stoel bijhouden (cooldown uitgesproken gebaren, gefolde blikken, showdown-freeze)
var _pron_seen: Array = []     # per stoel: laatst geziene mocap-friemel
var _pron_last: Array = []     # per stoel: [tijd, soort, hand]
var _idle_hand: Array = []     # per stoel: laatst gestarte idle-soort
var _idle_hand_no: Array = []  # per stoel: handnummer van die idle
var _folded_next: Array = []   # per stoel: wanneer een gefolde speler weer klein meekijkt
var _idle_started: Array = []  # log voor tests: [tijd, stoel, soort]
var _showdown_freeze_until := -100.0
var _bet_react_until := -100.0
# R2-079/081/094: optioneel zijaanblik van het eigen bovenlichaam (camera blijft staan)
var preview_on := true
var preview_inset = null
var last_preview: Dictionary = {}
# PKR-stille rust (WP3): zet de idle-planner en willekeurige routines uit voor de hele tafel; alleen ademen, knipperen
# en blik op actie/board/kaarten (events en expliciete emotes blijven werken).
var quiet_mode := false
var rng_q := RandomNumberGenerator.new()   # eigen RNG voor de stille blik-planning (bestaande rng blijft gelijk)

func setup(p_view) -> void:
	view = p_view
	emotes = EmotePlay.new(self)
	rng.randomize()
	rng_q.seed = 1907
	for i in view.seats.size():
		_next_glance.append(rng.randf_range(0.5, 3.0))
		_folded.append(false)
		_invested.append(0)
		_pron_seen.append("")
		_pron_last.append([-100.0, "", -1])
		_idle_hand.append("")
		_idle_hand_no.append(-1)
		_folded_next.append(2.5 + float(i) * 1.3)      # vaste start, geen extra rng-trekking
	idle.setup(view.seats.size(), rng.randi() | 1)
	# eigen blijvende keuzes (review VT-121/125): zithouding en stemming van de speler, los van elkaar en los van
	# elk gebaar. De HUD/creator bewaart ze in Settings; hier gelden ze vanaf de eerste seconde aan tafel.
	var hs := _human_seat()
	var ha = actor(hs)
	if ha != null:
		if ha.has_method("set_posture"):
			ha.set_posture(Settings.posture, true)
		if ha.has_method("set_base_mood"):
			ha.set_base_mood(Settings.mood)
			ha.set_mood(Settings.mood)

## Stille rust aan de hele tafel (WP3): `set_quiet(true)` zet alle actoren in de stille laag en de idle-planner uit.
## Blik blijft (alleen actie/board/kaarten/pot), ademen en knipperen blijven; events en expliciete emotes werken door.
func set_quiet(on: bool) -> void:
	quiet_mode = on
	for i in view.seats.size() if view != null else 0:
		var a = actor(i)
		if a != null and a.has_method("set_quiet"):
			a.set_quiet(on)
	if on:
		idle.hush(_t, 1.0e9)
	_log("STILLE RUST %s" % ("aan" if on else "uit"))

func _human_seat() -> int:
	if view != null and view.get("ctrl") != null and view.ctrl.get("human_seat") != null:
		return int(view.ctrl.human_seat)
	return 0

## Eigen zithouding kiezen (ook midden in een hand, review VT-121): de HUD roept dit aan; de stemming blijft staan.
## R2-079: toon daarbij kort het eigen bovenlichaam (zijaanblik) op een vrij hoekje; de camera blijft staan.
func on_posture(seat: int, id: String) -> void:
	var a = actor(seat)
	if a != null and a.has_method("set_posture"):
		a.set_posture(id)
		GameLog.info("zithouding stoel %d: %s" % [seat, String(a.get_posture())])
		if seat == _human_seat():
			_show_own_preview("posture", String(a.get_posture()))

## Eigen blijvende stemming kiezen (los van de houding, VT-125): zet de stemming en bewaart de keuze voor de volgende keer.
## R2-081: dezelfde optionele voorvertoning als bij de zithouding, zodat de lichamelijke terugkoppeling te zien is.
func user_set_mood(m: int) -> void:
	Settings.mood = clampi(m, 0, Social.MOOD_COUNT - 1)
	on_mood(_human_seat(), Settings.mood)
	_show_own_preview("mood", str(Settings.mood))

## Eigen zithouding kiezen en bewaren (voor de creator/het menu; later ook de HUD).
func user_set_posture(id: String) -> void:
	var hs := _human_seat()
	var a = actor(hs)
	if a != null and a.has_method("set_posture"):
		a.set_posture(id, true)
		Settings.posture = String(a.get_posture())
		_show_own_preview("posture", Settings.posture)

## Optioneel zijaanblik van het eigen bovenlichaam (R2-079/081/094). In de happy flow (aankomst, HUD-wissel) is de
## eigen stoel in beeld; de inset kijkt van opzij naar schouderlijn/rughoek/steunarm zonder de camera te verplaatsen.
func _show_own_preview(reason: String, label: String) -> void:
	if not preview_on or view == null:
		return
	var hs := _human_seat()
	var a = actor(hs)
	if a == null or not _visible(hs) or hs < 0 or hs >= view.seats.size():
		return
	if not (view is Node) or not (view as Node).is_inside_tree():
		return
	if preview_inset == null or not is_instance_valid(preview_inset):
		preview_inset = PreviewInset.new()
		preview_inset.name = "PosturePreviewInset"
		(view as Node).add_child(preview_inset)
		preview_inset.setup(view)
	var shown: bool = preview_inset.show_seat(view.seats[hs]["root"] as Node3D)
	last_preview = {"seat": hs, "reason": reason, "label": label, "t": _t, "shown": shown}

## Kort loggen voor tests: is de voorvertoning nog actief?
func preview_active() -> bool:
	return preview_inset != null and is_instance_valid(preview_inset) and bool(preview_inset.active)

## Over `secs` iets doen, als deze tafel er dan nog is: wie vertrekt laat geplande blikken en gebaren achter.
func _later(secs: float, fn: Callable) -> void:
	Later.run(view, secs, func():
		if is_instance_valid(view) and view.is_inside_tree():
			fn.call())

func actor(i: int):
	return view.seats[i].get("actor")

func gestures_on() -> bool:
	return view.ctrl.speed < 4.0

func _bot(i: int) -> bool:
	return view.is_bot_seat(i)

func _visible(i: int) -> bool:
	return view.seats[i]["avatar"].visible

## Liggen de kaarten van stoel i echt op het vilt (zichtbaar en op hun plek)? Niet alleen logisch gedeeld:
## anders kijkt een speler naar lege handen terwijl de kaarten nog onderweg zijn (VT-043).
func _cards_landed(i: int) -> bool:
	var d: Dictionary = view.seats[i]
	if d["cards"].is_empty():
		return false
	for r in d["cards"].size():
		var c = d["cards"][r]
		if not is_instance_valid(c) or not c.visible:
			return false
		var dest: Vector3 = d["card_pos"][mini(r, d["card_pos"].size() - 1)]
		if c.position.distance_to(dest) > 0.05:
			return false
	return true

func _seat_name(i: int) -> String:
	if i < 0 or i >= view.seats.size():
		return "?"
	if view.ctrl != null and view.ctrl.has_method("seat_name"):
		return String(view.ctrl.seat_name(i))
	return "seat%d" % i

func _recap_add(seat: int, kind: String, target := -1) -> void:
	_recap.append({"t": snappedf(_t - _recap_t0, 0.01), "seat": seat, "kind": kind, "target": target})

# ------------------------------------------------------------------ kijken

## Kijkpunt van een speler: de ogen van die speler zelf (hoofd beweegt mee met leunen en draaien),
## anders een vaste hoogte op ooghoogte van iemand die zit.
func _seat_head(i: int) -> Vector3:
	var a = actor(i)
	if a != null and "rig" in a and a.rig != null:
		var hh = a.rig.get("head_holder")
		if hh is Node3D and is_instance_valid(hh) and hh.is_inside_tree():
			return hh.global_position + Vector3(0, 0.02, 0)
	return view.seats[i]["root"].to_global(Vector3(0, 1.22, 0))

func _pot_point() -> Vector3:
	return view.ship.to_global(view.POT_POS + Vector3(0, 0.05, 0))

func _board_point() -> Vector3:
	return view.ship.to_global(Vector3(0, view.TOP_Y, view.BOARD_Z))

func _own_cards_point(i: int) -> Vector3:
	var d: Dictionary = view.seats[i]
	return view.ship.to_global((d["card_pos"][0] + d["card_pos"][1]) * 0.5)

func _own_stack_point(i: int) -> Vector3:
	return view.ship.to_global(view.seats[i]["stack_pos"] + Vector3(0, 0.03, 0))

func _look(i: int, pos: Vector3, secs: float, prio := 1, delay := 0.0, body := 0.34) -> void:
	var a = actor(i)
	if a == null:
		return
	if delay > 0.0:
		if body == 0.34 and a.has_method("look_later"):
			a.look_later(pos, secs, delay, prio)
		else:
			_later(delay, func():
				if is_instance_valid(a) and a.has_method("look_at_point") and a.is_inside_tree():
					a.look_at_point(pos, secs, prio, body))
	else:
		a.look_at_point(pos, secs, prio, body)

## Iedereen (met kans `chance`) kijkt naar `pos`, elk met een eigen reactietijd (niet als een zwerm tegelijk).
## `body` is hoeveel de romp meedraait: bij een inzet eerst alleen ogen/hoofd (R2-072), romp pas bij reiken.
func glance_all(pos: Vector3, secs: float, chance := 1.0, except := -1, prio := 1, react := 0.7, body := 0.34) -> void:
	for i in view.seats.size():
		if i == except or not _visible(i):
			continue
		if rng.randf() <= chance:
			_look(i, pos, secs * rng.randf_range(0.8, 1.3), prio, rng.randf_range(0.04, react), body)

## Duidelijke gebaren (mocap-friemels zoals een das corrigeren, aan het haar/gezicht) hebben een afkoeltijd per
## personage en dezelfde combinatie komt niet in opeenvolgende handen terug (R2-071). Puur te testen.
func pronounced_ok(seat: int, kind: String, t: float, hand_no: int) -> bool:
	if not PRONOUNCED_FIDGETS.has(kind):
		return true
	if _pron_last.size() <= seat:
		return true
	var last: Array = _pron_last[seat]
	var lt: float = float(last[0])
	var lk: String = String(last[1])
	var lh: int = int(last[2])
	if lk == kind:
		if t - lt < PRONOUNCE_COOLDOWN:
			return false
		if hand_no > lh and hand_no <= lh + 1:
			return false
	return true

func note_pronounced(seat: int, kind: String, t: float, hand_no: int) -> void:
	if seat >= 0 and seat < _pron_last.size():
		_pron_last[seat] = [t, kind, hand_no]

## Ziet een personage een uitgesproken friemel beginnen die te snel of in de volgende hand terugkomt? Dan de clip
## zacht stoppen en even stilte opleggen; de ademhaling en kleine blikken lopen gewoon door (R2-071).
func _watch_pronounced() -> void:
	for i in range(1, view.seats.size()):
		var a = actor(i)
		if a == null or not _visible(i):
			continue
		var mc = a.get("mocap")
		if mc == null:
			continue
		var cur: String = String(mc.current().get("fidget", ""))
		var prev: String = String(_pron_seen[i]) if i < _pron_seen.size() else ""
		if cur == prev:
			continue
		if i < _pron_seen.size():
			_pron_seen[i] = cur
		if cur == "" or not PRONOUNCED_FIDGETS.has(cur):
			continue
		if pronounced_ok(i, cur, _t, _recap_hand):
			note_pronounced(i, cur, _t, _recap_hand)
		else:
			if a.has_method("interrupt_idle"):
				a.interrupt_idle()
			if a.has_method("hush_fidget"):
				a.hush_fidget(6.0)
			_log("GEBAAR stoel %d %s te snel opnieuw: onderdrukt (R2-071)" % [i, cur])

## R2-069: een gevouwen/komhand-houding boven de eigen kaarten (mocap-rust) lijkt op lege handen bestuderen.
## Zodra iemand kaarten heeft, kiezen we een rusthouding die de kaarten of de rand raakt.
func _fix_empty_hands(i: int) -> void:
	var a = actor(i)
	if a == null or not _visible(i) or a.get("cards_local") == null:
		return
	if String(a.get("rest_kind")) != "mocap":
		return
	if String(a.get("posture")) != "" or bool(a.get("_arrival_hold")):
		return
	if maxf(float(a.get("gw_r")), float(a.get("gw_l"))) > 0.01:
		return
	if _busy(i):
		return
	if a.has_method("shift_arms"):
		a.shift_arms()

## R2-076: gefolde spelers leven alleen klein mee met oog/hoofd; geen armen, drinken, fiches of grote wendingen.
func _tick_folded_glances() -> void:
	for i in range(1, view.seats.size()):
		if not _folded[i] or not _visible(i) or i >= _folded_next.size():
			continue
		if _t < float(_folded_next[i]):
			continue
		_folded_next[i] = _t + FOLDED_GLANCE_MIN + fmod(float(i) * 1.7 + _t * 0.13, FOLDED_GLANCE_MAX - FOLDED_GLANCE_MIN)
		var a = actor(i)
		if a == null or _busy(i):
			continue
		var pick := int(floor(_t * 0.37 + float(i))) % 3
		var pos: Vector3 = _pot_point() if pick == 0 else (_board_point() if pick == 1 or view.board_cards.is_empty() else _seat_head(_turn if _turn >= 0 else 0))
		a.look_at_point(pos, 1.0, 0, 0.035)

func tick(delta: float) -> void:
	_t += delta
	_watch_pronounced()
	_fix_empty_hands_all()
	_tick_folded_glances()
	_tick_idles()
	emotes.tick()
	if view == null:
		return
	for i in view.seats.size():
		var a = actor(i)
		if a == null or not _visible(i):
			_next_glance[i] = _t + 1.0
			continue
		if quiet_mode:
			# stille rust: alleen blik op actie (aan de beurt), bord, eigen kaarten en pot; geen willekeurige rondkijk
			if _t < _next_glance[i]:
				continue
			if not view.board_cards.is_empty():
				_next_glance[i] = _t + rng_q.randf_range(1.8, 3.6)
				var pick := rng_q.randi() % 3
				var pos: Vector3 = _pot_point() if pick == 0 else (_board_point() if pick == 1 else (_seat_head(_turn if _turn >= 0 and _turn != i else i)))
				a.look_at_point(pos, rng_q.randf_range(1.1, 1.9), 0, 0.08)
			elif _turn >= 0 and _turn != i:
				_next_glance[i] = _t + rng_q.randf_range(1.8, 3.6)
				a.look_at_point(_seat_head(_turn), rng_q.randf_range(1.2, 2.0), 0, 0.08)
			else:
				_next_glance[i] = _t + rng_q.randf_range(2.0, 3.8)
			continue
		if _t < _next_glance[i]:
			continue
		_next_glance[i] = _t + rng.randf_range(2.0, 5.5) * (a.glance_scale() if a.has_method("glance_scale") else 1.0)
		var r := rng.randf()
		var n: int = view.seats.size()
		var in_hand: bool = not _folded[i] and view.seats[i]["cards"].size() > 0
		var body: float = 0.04 if _folded[i] else 0.34
		# rondkijken (prioriteit 0): het meest naar wie aan de beurt is, verder pot, bord, de anderen, eigen spul
		if r < 0.24 and _turn >= 0 and _turn != i:
			a.look_at_point(_seat_head(_turn), rng.randf_range(1.2, 2.6), 0, body)
		elif r < 0.42:
			a.look_at_point(_pot_point(), rng.randf_range(1.0, 2.0), 0, body)
		elif r < 0.56 and not view.board_cards.is_empty():
			# R2-081: Focused houdt de blik langer bij het bord (lichamelijke terugkoppeling, los van de zitkeuze)
			a.look_at_point(_board_point(), rng.randf_range(1.0, 2.0) * board_gaze_scale(a.mood), 0, body)
		elif r < 0.67:
			var j: int = (i + 1 + rng.randi() % maxi(n - 1, 1)) % n
			if _visible(j):
				a.look_at_point(_seat_head(j), rng.randf_range(0.9, 1.8), 0, body)
		elif r < 0.78 and in_hand:
			a.look_at_point(_own_cards_point(i), rng.randf_range(0.8, 1.5), 0, body)
		elif r < 0.87:
			a.look_at_point(_own_stack_point(i), rng.randf_range(0.8, 1.4), 0, body)
		# anders: rustblik

func _fix_empty_hands_all() -> void:
	for i in view.seats.size():
		_fix_empty_hands(i)

## R2-081: Focused kijkt langer naar het bord; Confident iets meer ontspanning (korte blik), los van de zitkeuze.
func board_gaze_scale(mood_value: int) -> float:
	if mood_value == Social.FOCUSED:
		return 1.8
	if mood_value == Social.CONFIDENT:
		return 1.1
	return 1.0

# ------------------------------------------------------------------ tells

## De tells van een bot (vast per personage); null voor mensen of zonder actor.
func tells_for(i: int):
	if not _bot(i):
		return null
	var a = actor(i)
	if a == null or not a.has_method("set_calm"):
		return null
	var person := ""
	if a.avatar != null:
		person = String(a.avatar.get_meta("person", ""))
	if person == "":
		person = "seat%d" % i
	var key := "%d:%s" % [i, person]
	if not tells.has(i) or tells[i].get_meta("key", "") != key:
		var t = Tells.new()
		t.setup(person, a.temper, 0)
		t.set_meta("key", key)
		tells[i] = t
	return tells[i]

## Handsterkte (0..1) van stoel i zoals die op tafel ligt (eigen kaarten + zichtbaar bord); -1 als de kaarten hier
## niet bekend zijn (netwerk) of er geen zijn.
func strength(i: int) -> float:
	var hole: Array = []
	for c in view.seats[i]["cards"]:
		if not is_instance_valid(c) or int(c.card) < 0:
			return -1.0
		hole.append(int(c.card))
	if hole.size() < 2:
		return -1.0
	var board: Array = []
	for c in view.board_cards:
		if is_instance_valid(c) and int(c.card) >= 0:
			board.append(int(c.card))
	return Bot.hand_strength(hole, board)

func _read_tell(i: int, aggressive: bool):
	var t = tells_for(i)
	if t == null or _folded[i]:
		return null
	var s := strength(i)
	if s < 0.0:
		return null
	var r: Dictionary = t.read(s, aggressive)
	_log("TELL stoel %d %s %s sterkte=%.2f toont=%s" % [i, t.person, str(t.kinds), s, r["shown"]])
	return r

## Testmodus: wat het leven aan tafel doet, in het log (TELL/IDLE), om na te gaan of het klopt.
func _log(msg: String) -> void:
	if view.ctrl != null and view.ctrl.get("log_tempo") == true:
		GameLog.info(msg)

# ------------------------------------------------------------------ spelgebeurtenissen

func on_hand_started(hand) -> void:
	emotes.on_hand_started()
	var n: int = view.seats.size()
	_recap_hand += 1
	_recap_t0 = _t
	_recap = []
	_showdown_freeze_until = -100.0
	_bet_react_until = -100.0
	_recap_add(-1, "hand_start")
	for i in n:
		var a0 = actor(i)
		if a0 != null and a0.has_method("interrupt_idle"):
			a0.interrupt_idle()          # lopende friemel-clip (haar/keel) stopt bij de nieuwe hand (VT-046)
		if a0 != null and a0.has_method("set_folded"):
			a0.set_folded(false)
	var total := 0
	var count := 0
	for s in hand.seats:
		if s.stack + s.bet > 0:
			total += s.stack + s.bet
			count += 1
	var avg := float(total) / maxi(count, 1)
	for i in n:
		_folded[i] = false
		_invested[i] = 0
		var a = actor(i)
		if a != null and "stack_local" in a:
			# de eigen fiches: daar leggen de handen niet op (rusthouding schuift opzij)
			a.stack_local = _local(i, view.ship.to_global(view.seats[i]["stack_pos"]))
			_col_amt.erase(i)
			update_stack(i)
		if i == 0 and a != null and gestures_on() and hand.seats[0].in_hand:
			# je eigen kaarten: de hoeken optillen zodra ze er liggen
			_later(OWN_PEEK / maxf(view.spd(), 0.1), func(): _peek(0, hand, 4))
		if a == null or not _bot(i):
			continue
		var st: int = hand.seats[i].stack + hand.seats[i].bet
		var ratio := st / maxf(avg, 1.0)
		a.set_base_mood(Social.CONFIDENT if ratio > 1.45 else (Social.FOCUSED if ratio < 0.6 else Social.RELAXED))
		# kaarten bekijken: bots kijken even na het delen (en pas als de kaarten echt liggen, zie _peek)
		if gestures_on() and hand.seats[i].in_hand and i != 0 and rng.randf() < 0.8:
			var seat_i := i
			var delay := 1.4 + rng.randf() * 2.8
			_later(delay / maxf(view.spd(), 0.1), func():
				_peek(seat_i, hand))

## Eigen kaarten bekijken. Is iemand net zijn blind of inzet aan het neerleggen, dan daarna (een afgebroken inzet liet
## de fiches aan de hand hangen); duurt dat te lang of is het een andere hand geworden, dan niet. Ook wachten tot de
## kaarten op het vilt liggen (VT-043): nooit naar lege handen kijken.
func _peek(i: int, hand, tries := 12) -> void:
	var a = actor(i)
	if a == null or tries <= 0 or view.ctrl.hand != hand or view.seats[i]["folded"] or view.seats[i]["cards"].is_empty():
		return
	if _t < _showdown_freeze_until:
		return      # R2-077: geen nieuwe kijkbeweging tijdens de onthulling
	if (a.has_method("hands_busy") and a.hands_busy()) or not _cards_landed(i):
		_later(0.2 / maxf(view.spd(), 0.1), func(): _peek(i, hand, tries - 1))
		return
	if i == 0 and not view.own_gesture():
		return      # geen hand in beeld: de kaarten blijven liggen
	idle.cancel(i, _t)
	_fix_empty_hands(i)
	_do_peek(i, a)
	_recap_add(i, "peek")

## R2-069: vingertoppen op de eigen kaartpunten (binnenhoek van de rechterkaart), afschermen met de andere hand en de
## blik op datzelfde hoekje (niet op een leeg kommetje). De blik volgt het opgetilde hoekje.
func _do_peek(seat: int, a) -> void:
	var c_local: Vector3 = _local(seat, _own_cards_point(seat))
	a.gesture_peek(c_local)
	var corner_l := c_local + Vector3(0.028, 0.0, 0.044)
	var corner_w: Vector3 = (view.seats[seat]["root"] as Node3D).to_global(corner_l)
	if a.has_method("look_at_point"):
		a.look_at_point(corner_w, 2.0, 3, 0.26)

## Zichtbaar opnieuw kijken (VT-044): dezelfde afschermende kijkbeweging, voor de eigen stoel en voor anderen.
## In LAN stuurt de client hiervoor het openbare "peek"-bericht en geeft de host het door; de client speelt hetzelfde
## gebaar af zodra het bericht terugkomt (net/**), zodat iedereen hetzelfde ziet. Alleen de stoel gaat mee, nooit kaarten.
func request_peek(seat: int) -> void:
	var a = actor(seat)
	if a == null or not gestures_on() or not _visible(seat):
		return
	if view.seats[seat]["folded"] or view.seats[seat]["cards"].is_empty() or not _cards_landed(seat):
		return
	if a.has_method("hands_busy") and a.hands_busy():
		return
	idle.cancel(seat, _t)
	_fix_empty_hands(seat)
	_do_peek(seat, a)
	_recap_add(seat, "peek")

## Eén klein welkom bij het aanschuiven (review VT-115): de dichtstbijzijnde tafelgenoot maakt kort oogcontact en
## knikt één keer; de rest blijft doen waar hij mee bezig was. Nooit een tweede keer (cameraswitch, nieuwe hand,
## netwerkonderbreking): `_welcomed` blijft staan voor de hele tafel. Geeft true als er gegroet is.
func welcome(seat: int) -> bool:
	if _welcomed or seat <= 0 or seat >= view.seats.size():
		return false
	var a = actor(seat)
	if a == null or not _visible(seat):
		return false
	_welcomed = true
	welcomed_seat = seat
	_look(seat, _seat_head(0), 1.8, 2)
	a.play_emote(Social.NOD)
	_recap_add(seat, "welcome", 0)
	_log("WELCOME stoel %d %s" % [seat, _seat_name(seat)])
	return true

## Al lopende bezigheden als de zaal verschijnt (review VT-114): twee verschillende tafelgenoten zijn al iets aan het
## doen (slokje, stapel ordenen, tellen, friemelen), met verschillende beginfasen en vertragingen, zodat het niet lijkt
## of iedereen alleen op de speler zat te wachten. De dealer doet gewoon zijn eigen werk.
func arrival_life(seed_value := -1) -> Array:
	last_arrival_life = []
	if quiet_mode:
		return last_arrival_life      # stille rust: bij aankomst doet niemand al een friemel/slokje
	var rng2 := RandomNumberGenerator.new()
	if seed_value >= 0:
		rng2.seed = seed_value
	else:
		rng2.randomize()
	var cands: Array = []
	for i in range(1, view.seats.size()):
		var a = actor(i)
		if a != null and _visible(i):
			cands.append(i)
	if cands.is_empty():
		return last_arrival_life
	cands.shuffle()
	# twee verschillende, al lopende bezigheden; nooit twee keer hetzelfde voorwerp
	var kinds := ["drink", "stack", "count", "riffle"]
	kinds.shuffle()
	var n := mini(2, cands.size())
	var used: Array = []
	for k in n:
		var seat: int = cands[k]
		var kind: String = ""
		for cand in kinds:
			if not used.has(cand):
				kind = cand
				break
		if kind == "":
			continue
		used.append(kind)
		var delay: float = 0.0 if k == 0 else rng2.randf_range(0.25, 0.7)
		var st: int = seat
		_later(delay, func(): _start_arrival_act(st, kind, rng2.randf_range(0.15, 0.55)))
		last_arrival_life.append([seat, kind, snappedf(delay, 0.01)])
		_log("AANKOMST leven stoel %d %s +%.2f s" % [seat, kind, delay])
	return last_arrival_life

## Start één al lopende bezigheid (beginfase willekeurig: het gebaar is al bezig als het beeld verschijnt).
func _start_arrival_act(seat: int, kind: String, _phase: float) -> void:
	var a = actor(seat)
	if a == null or not is_instance_valid(a) or not _visible(seat) or _busy(seat):
		return
	match kind:
		"drink":
			if a.gesture_drink():
				idle.started(seat, "drink", _t)
		"stack":
			if a.stack_local != null:
				a.gesture_stack(a.stack_local)
				idle.started(seat, "stack", _t)
		"count":
			if a.stack_local != null and a.has_method("gesture_count"):
				a.gesture_count(a.stack_local)
				idle.started(seat, "count", _t)
		"riffle":
			if a.stack_local != null:
				a.gesture_riffle(a.stack_local)
				idle.started(seat, "riffle", _t)

## De stapel van stoel i is veranderd: geef iedereen die er met de handen bij kan de kolommen door (zijn eigen fiches en
## die van zijn buren), zodat rustende handen ernaast liggen (HandGuard.aside).
func update_stack(i: int) -> void:
	var amt: int = view.seats[i]["stack"].amount if is_instance_valid(view.seats[i]["stack"]) else 0
	if _col_amt.get(i, -1) == amt:
		return
	_col_amt[i] = amt
	for k in view.seats.size():
		var a = actor(k)
		if a == null or not "stack_cols" in a:
			continue
		var inv: Transform3D = view.seats[k]["root"].global_transform.affine_inverse()
		if k != i and (inv * view.ship.to_global(view.seats[i]["stack_pos"])).length() > 0.85:
			continue
		var out: Array = []
		for n in view.seats.size():
			var st = view.seats[n]["stack"]
			if not is_instance_valid(st):
				continue
			var xf: Transform3D = inv * st.global_transform
			if n != k and Vector2(xf.origin.x, xf.origin.z).length() > 0.85:
				continue
			for c in st.columns():
				var p: Vector3 = xf * Vector3(c[0], c[2], c[1])
				out.append([p.x, p.z, p.y])
		a.stack_cols = out

var _col_amt := {}             # stoel -> stapel waarvoor de kolommen zijn doorgegeven

func _local(i: int, world_pos: Vector3) -> Vector3:
	return view.seats[i]["root"].to_local(world_pos)

func on_turn_started(seat: int, _is_human: bool) -> void:
	_turn = seat
	emotes.on_turn_started(seat)
	idle.cancel(seat, _t)
	_recap_add(seat, "turn")
	var a = actor(seat)
	if a != null:
		if a.has_method("cancel_drink_soft"):
			a.cancel_drink_soft()      # VT-128: glas zacht terug, hand vrij voor de beurt
		Social.stop(a)            # een emote of truc houdt de beurt niet op
		a.set_active(true)
		if a.has_method("set_turn_focus"):
			a.set_turn_focus(true)     # PKR: eigen beurt = 6-8 gr naar voren leunen
		if _bot(seat):
			_pre_action_look(seat)
		var tl = _read_tell(seat, false)
		if tl != null:
			a.set_calm(tl["calm"], 7.0)
		if tl != null and tl["chip_stare"] > 0.0:
			# tell: met een sterke hand stil en lang naar de eigen fiches kijken
			a.look_at_point(_own_stack_point(seat), tl["chip_stare"], 2)
		glance_all(_seat_head(seat), 1.8, 0.42, seat, 1, 0.75)

## Zelfde aanloop voor elke beslissing (VT-054): eerst de eigen kaarten, dan de pot, dan de inzetplek/tegenstander.
## Onafhankelijk van de verborgen kaarten en van welke actie volgt (fold, call, raise beginnen hetzelfde).
## R2-072: ogen eerst naar de inzet, hoofd iets later, romp pas bij reiken (lage body-waarde voor de inzetplek).
func _pre_action_look(seat: int) -> void:
	var a = actor(seat)
	if a == null:
		return
	a.look_at_point(_own_cards_point(seat), 0.55, 1, 0.22)
	_look(seat, _pot_point(), 0.65, 1, 0.5, 0.2)
	var bet: Vector3 = view.ship.to_global(view.seats[seat]["bet_pos"] + Vector3(0, 0.04, 0))
	_look(seat, bet, 0.55, 1, 1.05, BET_REACT_BODY)

func on_turn_ended(seat: int) -> void:
	if _turn == seat:
		_turn = -1
	var a = actor(seat)
	if a != null:
		a.set_active(false)
		if a.has_method("set_turn_focus"):
			a.set_turn_focus(false)

func on_action(seat: int, entry: Dictionary) -> void:
	var a = actor(seat)
	var kind: String = entry["t"]
	_recap_add(seat, kind)
	if kind == "fold":
		_folded[seat] = true
		if a != null and a.has_method("set_folded"):
			a.set_folded(true)          # gefold: rustig blijven, geen grote gebaren meer (VT-047/060)
	_invested[seat] += int(entry.get("amount", 0))
	emotes.on_action(seat, kind, _invested[seat])
	idle.cancel(seat, _t)
	# stemmingen
	var big: int = view.ctrl.big_blind
	var aggressive := kind == "raise" or kind == "allin" or kind == "bet"
	if aggressive:
		if a != null and _bot(seat) and rng.randf() < 0.5:
			a.set_temp_mood(Social.CONFIDENT, 6.0)
		for i in view.seats.size():
			var o = actor(i)
			if i != seat and o != null and _bot(i) and not _folded[i] and rng.randf() < 0.6:
				o.set_temp_mood(Social.FOCUSED if kind != "allin" else Social.IRRITATED if rng.randf() < 0.25 else Social.FOCUSED, 5.0)
	elif kind == "fold" and a != null and _bot(seat) and _invested[seat] >= big * 6:
		a.set_temp_mood(Social.DISAPPOINTED, 5.0)
	# wie inzet, krijgt de blikken (prioriteit boven rondkijken). R2-072: bij een nieuwe bet eerst ogen/hoofd naar de
	# inzet met een lage rompdraai; de gefolde spelers onder hen krijgen een nog kleinere blik (R2-076).
	var bet_w: Vector3 = view.ship.to_global(view.seats[seat]["bet_pos"])
	if aggressive:
		_bet_react_until = _t + 2.2
	glance_all(bet_w, 1.0, 0.40 if not aggressive else 0.62, seat, 1, 0.7, 0.18 if not aggressive else BET_REACT_BODY)
	if aggressive:
		glance_all(_seat_head(seat), 1.4, 0.32, seat, 1, 0.9, 0.22)
	# tells na de beslissing (niet bij blinds of fold)
	var tl = null
	if a != null and not kind.begins_with("post_") and kind != "fold":
		tl = _read_tell(seat, aggressive)
	if tl != null:
		a.set_calm(tl["calm"], 8.0)
		if aggressive or kind == "call":
			a.next_gesture_speed(tl["speed"])
		_after_tell(seat, tl, aggressive)
	# R2-077: valt na deze actie de showdown, dan vanaf de laatste call geen nieuwe grote routines meer
	_maybe_showdown_freeze(kind)
	# gebaren
	if a == null or not gestures_on() or not _visible(seat):
		return
	if seat == 0 and not view.own_gesture(kind):
		return      # TableView._on_action laat kaarten en fiches dan zelf bewegen
	var d: Dictionary = view.seats[seat]
	var stack_l: Vector3 = d["root"].to_local(view.ship.to_global(d["stack_pos"]))
	var bet_l: Vector3 = d["root"].to_local(view.ship.to_global(d["bet_pos"]))
	match kind:
		"check": a.gesture_check()
		"fold": a.gesture_fold(_fold_target(seat))
		"allin":
			a.gesture_allin(stack_l, bet_l)
			_schedule_post_bet(seat)
		"call":
			if a.has_method("gesture_call"):
				a.gesture_call(stack_l, bet_l)
			else:
				a.gesture_bet(stack_l, bet_l)
			_schedule_post_bet(seat)
		"bet", "raise", "post_sb", "post_bb":
			a.gesture_bet(stack_l, bet_l)
			_schedule_post_bet(seat)

## R2-073: het kaartdoel van een fold iets dichterbij leggen (naar de eigen stoel toe) zodat een ontspannen fold
## zonder volle armstrekking kan; de actor zet er zelf nog de polsruimte bovenop.
func _fold_target(seat: int) -> Vector3:
	var d: Dictionary = view.seats[seat]
	var c: Vector3 = (d["card_pos"][0] + d["card_pos"][1]) * 0.5
	var root: Node3D = d["root"]
	var l: Vector3 = root.to_local(view.ship.to_global(c))
	l.z += 0.06
	l.x *= 0.9
	return l

## R2-074: na een bet geen lege kom-handen meer. De vrije arm zakt terug naar de rand (de andere rust op de schoot
## in een gekozen houding); de rustwissel wordt even vastgezet zodat de mocap-kom niet terugkomt.
func _schedule_post_bet(seat: int) -> void:
	if quiet_mode:
		return      # stille rust: de handen blijven op de vaste tafelrandhouding (geen recline-wissel, R2-074)
	var spd := maxf(view.spd(), 0.1)
	_later(2.6 / spd, func():
		if seat >= 0 and seat < view.seats.size() and not view.seats[seat]["folded"]:
			_settle_after_bet(seat))

func _settle_after_bet(seat: int) -> bool:
	if quiet_mode:
		return false
	var a = actor(seat)
	if a == null or not is_instance_valid(a) or not _visible(seat):
		return false
	if String(a.get("posture")) != "":
		return false
	if maxf(float(a.get("gw_r")), float(a.get("gw_l"))) > 0.01:
		return false
	if a.get("_arrival_hold") == true:
		return false
	if a.has_method("_switch_rest"):
		# één onderarm op de rail, de andere los op de schoot (de recline-rustdoelen van de actor) i.p.v. de
		# komvormige mocap-handen; de rustwissel staat 12 s vast zodat de kom niet terugkomt (R2-074).
		a._switch_rest("recline")
		a._rest_next = float(a.get("_t")) + 12.0
		if "_back_bias" in a:
			a._back_bias = minf(float(a._back_bias), 0.0)
		return true
	return false

## R2-077: showdown begint zodra de laatste call/check de ronde sluit. Vanaf dan geen nieuwe grote routines (idles,
## slokjes, peeks) tot de kaarten leesbaar zijn; een lopende slok maken we niet af (die loopt rustig door).
func _maybe_showdown_freeze(kind: String) -> bool:
	if kind.begins_with("post_") or not (kind in ["call", "check"]):
		return false
	var h = view.ctrl.get("hand")
	if h == null or not h.is_over():
		return false
	var r: Dictionary = h.result if "result" in h else {}
	if not bool(r.get("showdown", false)):
		return false
	begin_showdown_freeze("last_call")
	return true

func begin_showdown_freeze(reason: String) -> void:
	_showdown_freeze_until = _t + SHOWDOWN_FREEZE
	idle.hush(_t, SHOWDOWN_FREEZE)
	_log("SHOWDOWN stil vanaf %s (geen nieuwe routine, lopende slok loopt door) (R2-077)" % reason)

func _in_showdown_freeze() -> bool:
	return _t < _showdown_freeze_until

## Na het inzetten: wegkijken (bluf) of de volgende speler aankijken (sterk), of een slokje nemen.
func _after_tell(seat: int, tl: Dictionary, aggressive: bool) -> void:
	var a = actor(seat)
	if quiet_mode:
		return      # stille rust: geen wegdraaiblikken of slokjes na een inzet (alleen events/blik op tafel)
	var spd := maxf(view.spd(), 0.1)
	var look: String = tl["look_after"]
	if look == "away" and aggressive:
		var side := 1.0 if rng.randf() < 0.5 else -1.0
		_later(rng.randf_range(1.4, 2.0) / spd, func():
			if is_instance_valid(a) and _turn != seat and not _folded[seat] and _t - _hand_end_t > 3.0 and not _in_showdown_freeze():
				a.look_out(side, rng.randf_range(2.0, 3.2)))
	elif look == "stare":
		_later(rng.randf_range(1.5, 2.1) / spd, func():
			var nx := _next_after(seat)
			if is_instance_valid(a) and _turn != seat and nx >= 0 and _t - _hand_end_t > 2.5 and not _in_showdown_freeze():
				a.look_at_point(_seat_head(nx), rng.randf_range(1.4, 2.2), 2))
	if aggressive and tl["sip"] > 0.0 and gestures_on() and rng.randf() < tl["sip"]:
		_later(rng.randf_range(2.4, 3.4) / spd, func():
			if is_instance_valid(a) and not _busy(seat) and idle.active_count(_t) < Idle.MAX_ACTIVE and not _in_showdown_freeze() and a.gesture_drink():
				idle.started(seat, "drink", _t))

## De eerstvolgende speler na `seat` die nog meedoet (-1 als er geen is). Soms de vorige: niet iedereen
## draait tegelijk dezelfde kant op (dat oogt als een zwerm).
func _next_after(seat: int) -> int:
	var n: int = view.seats.size()
	var cands: Array = []
	for k in range(1, n):
		var j := (seat + k) % n
		if not _folded[j] and view.seats[j]["cards"].size() > 0 and _visible(j):
			cands.append(j)
	if cands.is_empty():
		return -1
	if cands.size() > 1 and rng.randf() < 0.55:
		# bij voorkeur een andere bot dan de mens (niet iedereen staart naar stoel 0)
		var others: Array = cands.filter(func(j): return j != 0)
		var pool: Array = others if others.size() > 1 else cands
		return pool[rng.randi() % pool.size()]
	return cands[0]

func on_board(_phase: int, _cards: Array) -> void:
	idle.hush(_t, 2.5)
	_recap_add(-1, "board_%d" % _cards.size())
	# gefolde spelers blijven rustig tijdens het openen van de kaarten (VT-047/060): geen hand naar keel/haar
	for i in view.seats.size():
		if _folded[i]:
			var af = actor(i)
			if af != null and af.has_method("hush_fidget"):
				af.hush_fidget(2.5)
	glance_all(_board_point(), 1.5, 0.78, -1, 1, 0.45, 0.18)
	# na nieuwe kaarten: sommigen kijken hun eigen kaarten nog eens na (nerveus vaker dan zelfverzekerd; met een tell
	# vaker bij een zwakke of trekkende hand, nooit bij een sterke)
	if not gestures_on() or quiet_mode:
		return
	for i in range(1, view.seats.size()):
		var a = actor(i)
		if a == null or not _bot(i) or _folded[i] or not _visible(i) or not a.has_method("recheck_chance"):
			continue
		var chance: float = a.recheck_chance()
		var tl = _read_tell(i, false)
		if tl != null:
			chance = clampf(chance + tl["recheck"], 0.0, 0.9)
			a.set_calm(tl["calm"] * 0.6, 5.0)
		if rng.randf() < chance:
			var seat_i := i
			_later(rng.randf_range(1.2, 3.0) / maxf(view.spd(), 0.1), func():
				var ac = actor(seat_i)
				if ac != null and not view.seats[seat_i]["folded"] and view.seats[seat_i]["cards"].size() > 0 \
						and view.ctrl.hand != null and not _busy(seat_i):
					idle.cancel(seat_i, _t)
					ac.gesture_peek(_local(seat_i, _own_cards_point(seat_i))))

## Is iemand nu aan de beurt of met de handen bezig (gebaar)?
func _busy(i: int) -> bool:
	var a = actor(i)
	if a == null:
		return true
	return maxf(a.gw_r, a.gw_l) > 0.01 or _turn == i or a.has_meta(Social.META)

# ------------------------------------------------------------------ idle-leven

## Mag stoel i nu een zelfstandige idle kiezen? (testbaar; gebruikt door _tick_idles)
func idle_eligible(i: int) -> bool:
	var a = actor(i)
	if quiet_mode:
		return false      # stille rust: geen zelfstandige idles
	# R2-076: gefolde spelers doen geen idles (geen drinken, fiches, armen); alleen kleine oog/hoofdbewegingen.
	return i != 0 and a != null and _bot(i) and _visible(i) and a.has_method("gesture_stack") \
			and not _busy(i) and not _next_to_act(i) and not _folded[i]

## Wachtende bots doen af en toe iets kleins (zie avatar_idle.gd): hooguit twee tegelijk, nooit wie aan de beurt is of
## de volgende, en niet tijdens gebaren.
func _tick_idles() -> void:
	if not gestures_on() or quiet_mode:
		return
	var n: int = view.seats.size()
	var eligible: Array = []
	var tempers: Array = []
	for i in n:
		var a = actor(i)
		eligible.append(idle_eligible(i))
		tempers.append(a.temper if a != null and "temper" in a else -1)
	var pick: Dictionary = idle.pick(_t, eligible, tempers)
	if pick.is_empty():
		return
	var seat: int = pick["seat"]
	var a2 = actor(seat)
	var kind: String = pick["kind"]
	# R2-077: geen nieuwe routine vanaf de laatste call tot de kaarten leesbaar zijn
	if _in_showdown_freeze():
		idle.skipped(seat, _t)
		return
	# gefolde spelers: alleen kleine bewegingen (VT-060); vlak na de uitslag geen wegdraaien (VT-051)
	if _folded[seat] and kind in ["view", "arms", "stack", "riffle"]:
		idle.skipped(seat, _t)
		return
	if kind == "view" and _t - _hand_end_t < 3.5:
		idle.skipped(seat, _t)
		return
	# R2-072: tijdens een nieuwe bet geen wegdraaien naar het uitzicht (eerst naar de inzet kijken)
	if kind == "view" and _t < _bet_react_until:
		idle.skipped(seat, _t)
		return
	# R2-071: dezelfde uitgesproken armbeweging niet in opeenvolgende handen bij hetzelfde personage
	if seat < _idle_hand.size() and _idle_hand[seat] == kind and _idle_hand_no[seat] == _recap_hand - 1 \
			and kind in ["arms", "stack", "riffle"]:
		idle.skipped(seat, _t)
		return
	var ok2 := false
	match kind:
		"drink":
			ok2 = a2.gesture_drink()
		"stack", "riffle":
			if a2.stack_local != null:
				if kind == "stack":
					a2.gesture_stack(a2.stack_local)
				else:
					a2.gesture_riffle(a2.stack_local)
				ok2 = true
		"count":
			if a2.stack_local != null and a2.has_method("gesture_count"):
				a2.gesture_count(a2.stack_local)
				ok2 = true
		"roll":
			if a2.stack_local != null and a2.has_method("gesture_chip_roll"):
				a2.gesture_chip_roll(a2.stack_local)
				ok2 = a2._g_tween != null and a2._g_tween.is_valid()
		"view":
			a2.look_out(1.0 if rng.randf() < 0.5 else -1.0, rng.randf_range(2.0, 3.5))
			ok2 = true
		"arms":
			ok2 = a2.shift_arms()
		"fingers":
			ok2 = a2.gesture_hand_fidget() if a2.has_method("gesture_hand_fidget") else false
	if ok2:
		idle.started(seat, kind, _t)
		if seat < _idle_hand.size():
			_idle_hand[seat] = kind
			_idle_hand_no[seat] = _recap_hand
		_idle_started.append([snappedf(_t, 0.01), seat, kind])
		if _idle_started.size() > 80:
			_idle_started.pop_front()
		_log("IDLE stoel %d %s (bezig: %d)" % [seat, kind, idle.active_count(_t)])
	else:
		idle.skipped(seat, _t)

## Is deze stoel binnenkort aan de beurt (de volgende)? Dan geen idle.
func _next_to_act(i: int) -> bool:
	if _turn < 0 or _folded[i]:
		return false
	var n: int = view.seats.size()
	for k in range(1, n):
		var j := (_turn + k) % n
		if not _folded[j]:
			return j == i
	return false

# ------------------------------------------------------------------ showdown en einde

func on_showdown(hands: Dictionary) -> void:
	begin_showdown_freeze("showdown")
	# iedereen kijkt de getoonde kaarten een voor een na, in de volgorde waarin ze open gaan (weinig romp)
	var k := 0
	for i in hands:
		glance_all(_own_cards_point(i), 1.2, 0.75 if k == 0 else 0.5, -1, 2, 0.3 + k * 0.9, 0.2)
		k += 1

func on_hand_finished(result: Dictionary) -> void:
	_hand_end_t = _t
	idle.hush(_t, 4.0)
	emotes.on_hand_finished(result)
	_recap_add(-1, "hand_end")
	var payouts: Array = Winnings.won(result)      # een teruggegeven inzet is geen winst
	var big: int = view.ctrl.big_blind
	var showdown: bool = result.get("showdown", false)
	var best := 0
	for i in payouts.size():
		if payouts[i] > payouts[best]:
			best = i
	var has_win: bool = payouts.size() > 0 and payouts[best] > 0 and best < view.seats.size()
	# eerst de uitslag: iedereen kijkt naar de winnaar en de pot (VT-051), daarna pas eventueel rondkijken.
	# Gefolde spelers blijven rustig (VT-047/060) en er draait niemand meteen weg langs de tafel.
	for i in view.seats.size():
		var ao = actor(i)
		if ao != null:
			if ao.has_method("hush_fidget"):
				ao.hush_fidget(3.0)
			if ao.has_method("look_free"):
				ao.look_free()          # geplande showdown-blikken (eigen kaarten) niet over de uitslag heen
	if has_win:
		glance_all(_seat_head(best), rng.randf_range(1.8, 2.6), 0.92, best, 2, 0.45, 0.22)
		var wb = actor(best)
		if gestures_on() and _visible(best) and wb != null:
			# R2-078: de winnaar kijkt eerst zijn eigen kaarten aan, dan de pot/tegenstander; een gekozen viering
			# (winstmoment) krijgt voorrang en wordt niet door een geplande blik overdwars gezet.
			var cards_w := _winner_cards_point(best)
			wb.look_at_point(cards_w, 0.75, 2, 0.18)
			# korte oogcontact-blik met een buur na het harken (menselijk slot, VT-056)
			var nb: int = (best + 1) % view.seats.size()
			for k in range(1, view.seats.size()):
				var j: int = (best + k) % view.seats.size()
				if _visible(j) and j != best:
					nb = j
					break
			var nb_delay: float = rng.randf_range(1.1, 1.6)
			if not _celebration_queued(best):
				_later(0.8, func():
					if is_instance_valid(wb) and not _celebration_started(best):
						wb.look_at_point(_pot_point(), 1.4, 2, 0.2))
				_later(nb_delay + 0.65, func():
					if is_instance_valid(wb) and view.ctrl.hand == null and not _celebration_started(best):
						wb.look_at_point(_seat_head(nb), 1.0, 1, 0.22))
		else:
			_look(best, _pot_point(), 1.6, 2)
		# verliezers kijken naar de winnaar (reactie op de winnaar, niet langs de tafel weg)
		for i in view.seats.size():
			if i == best or not _visible(i):
				continue
			var al = actor(i)
			if al == null:
				continue
			_later(rng.randf_range(0.15, 0.7), func():
				if is_instance_valid(al):
					al.look_at_point(_seat_head(best), rng.randf_range(1.2, 1.8), 2))
	for i in payouts.size():
		var a = actor(i)
		if a == null:
			continue
		if payouts[i] > 0:
			if _bot(i):
				a.set_temp_mood(Social.CONFIDENT, 8.0)
			# de pot harken: TableView start dat zelf als de fiches voor de winnaar liggen (zie wants_rake)
		elif showdown and not _folded[i] and _bot(i) and _invested[i] > 0 and not view.reward.owns(i):
			a.set_temp_mood(Social.DISAPPOINTED if rng.randf() < 0.7 else Social.IRRITATED, 7.0)
			if gestures_on() and _visible(i) and rng.randf() < 0.65:
				var who = a
				_later(rng.randf_range(0.3, 1.2), func():
					if is_instance_valid(who):
						who.gesture_lose())
		if a.has_method("set_calm"):
			a.set_calm(0.0, 0.0)
	# een grote pot: iemand applaudisseert of knikt
	if has_win and payouts[best] >= big * 15 and gestures_on() and not view.reward.was_moment:
		var cands: Array = []
		for i in view.seats.size():
			if i != best and _bot(i) and _visible(i) and actor(i) != null:
				cands.append(i)
		if not cands.is_empty() and rng.randf() < 0.55:
			var who: int = cands[rng.randi() % cands.size()]
			emotes.on_big_pot(who)
	_finish_recap(best if has_win else -1, int(payouts[best]) if payouts.size() > 0 else 0)

## Waar de getoonde kaarten van de winnaar nu liggen (voor de blikvolgorde, R2-078).
func _winner_cards_point(seat: int) -> Vector3:
	var d: Dictionary = view.seats[seat]
	for c in d.get("cards", []):
		if is_instance_valid(c) and c is Node3D and (c as Node3D).is_visible_in_tree() and not c.has_meta("lifted"):
			return (c as Node3D).global_position
	return _own_cards_point(seat)

## Is er voor deze stoel een (gekozen) viering gepland of bezig? Dan krijgt die voorrang boven een extra blik (R2-078).
func _celebration_started(seat: int) -> bool:
	var a = actor(seat)
	if a != null and is_instance_valid(a) and a.has_meta(Social.META):
		return true
	return false

func _celebration_queued(seat: int) -> bool:
	if _celebration_started(seat):
		return true
	for q in emotes._queue:
		if int(q.get("seat", -1)) == seat:
			return true
	return false

## Terugblik (VT-140): openbare gebeurtenissen van de hand (stoel, soort, ontvanger, tijd) in het log en
## beschikbaar als `last_recap` voor een latere replayer. Alleen openbare acties; nooit verborgen kaarten.
func _finish_recap(winner: int, won: int) -> void:
	var parts: Array = []
	for e in _recap:
		var nm := _seat_name(int(e["seat"])) if int(e["seat"]) >= 0 else "tafel"
		var s := "%s %s" % [nm, e["kind"]]
		if int(e["target"]) >= 0:
			s += " -> %s" % _seat_name(int(e["target"]))
		parts.append("%.1fs %s" % [float(e["t"]), s])
	var wname := _seat_name(winner) if winner >= 0 else "-"
	last_recap = {"hand": _recap_hand, "winner": winner, "won": won, "events": _recap.duplicate(),
		"text": " | ".join(parts)}
	GameLog.info("TERUGBLIK hand %d winnaar=%s (%d): %s" % [_recap_hand, wname, won, last_recap["text"]])

# ------------------------------------------------------------------ spelers (mens, LAN)

func on_mood(seat: int, m: int) -> void:
	var a = actor(seat)
	if a != null:
		a.set_base_mood(m)
		a.set_mood(m)

func on_emote(seat: int, e: int, level := 1) -> void:
	_recap_add(seat, "emote_%d" % e, -1)
	emotes.play(seat, e, level)
	glance_all(_seat_head(seat), 1.6, 0.6, seat)

## Reactie met een herkenbare ontvanger (VT-057): standaard de winnaar/aan de beurt/volgende tegenstander,
## of expliciet gekozen met `target`. De ontvanger (bot) knikt hooguit één keer terug, met een pauze.
func on_emote_to(seat: int, e: int, target: int) -> void:
	var a = actor(seat)
	if a == null:
		return
	_recap_add(seat, "emote_%d" % e, target)
	if target >= 0 and target < view.seats.size() and target != seat:
		a.play_emote(e, _seat_head(target))
		var r = actor(target)
		if r != null and _bot(target) and _t >= float(_emote_react_until.get(target, -100.0)):
			_emote_react_until[target] = _t + 4.0
			_later(0.55, func():
				if is_instance_valid(r):
					r.play_emote(Social.NOD))
	else:
		a.play_emote(e)
	glance_all(_seat_head(seat), 1.6, 0.6, seat)

func _default_emote_target(seat: int) -> int:
	if last_recap.get("winner", -1) >= 0 and int(last_recap["winner"]) != seat:
		return int(last_recap["winner"])
	if _turn >= 0 and _turn != seat:
		return _turn
	var n: int = view.seats.size()
	for k in range(1, n):
		var j := (seat + k) % n
		if j != seat and _visible(j) and not _folded[j]:
			return j
	return -1

## Harkt de winnaar de pot zelf binnen (met beide handen), in plaats van dat de fiches naar de stapel vliegen? Ook een
## kleine pot: het reiken begint al tijdens het schuiven, dus het kost geen tijd.
## Je eigen personage harkt niet: van achter je eigen ogen steekt zijn elleboog dan als een stomp voor de camera.
func wants_rake(i: int, amount: int) -> bool:
	if i == 0:
		return false
	return actor(i) != null and gestures_on() and _visible(i) and amount > 0
