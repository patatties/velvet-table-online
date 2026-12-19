extends Node
## Camera-director voor de PKR-stand (implementatieplan §0.3): reageert op gebeurtenissen uit TableView en kiest in
## de stand `dynamic` een camerabeat (deal, beurt, check, bet/call/raise, fold, flop/turn/river, showdown/reveal,
## win, peek). Alle overgangen zijn cubic ease-in-out; de camera blijft boven/naast de tafel en nooit in een hoofd.
## In de handmatige standen (first_person, orbit, compass, overview) geeft de director alleen een zachte duw
## (geen gedwongen cuts) — TableView._mode_pose blijft dan leidend.
##
## Signalen voor HUD/avatars: look_at_event(kind, seat), peek_started(seat), peek_finished(seat).

## CLD-002 regels (camera-director):
##  - niet knippen binnen 0,8 s: een lopende beat wordt pas vervangen na MIN_CUT_SECS, tenzij de nieuwe gebeurtenis een
##    hogere prioriteit heeft (zie PRIO);
##  - eigen beurt prevaleert: turn_own (prioriteit 6) mag een lopende beat wel direct overnemen;
##  - duel-lijn: _seat_shot/_felt_shot kijken altijd vanaf de tafelkant/binnenlijn (inward) en houden ≥0,22 m afstand
##    tot elk hoofd (getest in pkr_camera_flow), zodat de camera nooit door de lijn tussen twee spelers snijdt;
##  - achterstand (minder chips dan de leider): lagere close-up-beats (check/fold) mogen vervallen; de emotes/gewone
##    tafelstand blijven. (Bewuste backlog-verfijning; de regie kiest nu geen close-ups op basis van stack.)

const Session = preload("res://game/session.gd")
const Dims = preload("table_dims.gd")

signal look_at_event(kind: String, seat: int)
signal peek_started(seat: int)
signal peek_finished(seat: int)

const BLEND_IN := 0.34          # instappen vanuit de huidige stand (s)
const BLEND_OUT := 0.36         # terug naar de basisstand (s)
## CLD-002: minimale shotduur voordat een lagere-prioriteit beat mag afbreken; eigen beurt mag wel voor.
const MIN_CUT_SECS := 0.8
const PRIO := {"peek": 1, "fold": 1, "check": 2, "flop": 2, "turn": 2, "river": 2, "bet": 3, "call": 3, "deal": 3,
	"turn_other": 4, "win": 5, "turn_own": 6, "showdown": 7, "reveal": 7}
var _pending_kind := ""
var _pending_seat := -1

var view
## Tests en vaste opnames zetten `force` aan: dan speelt de regie ook in Session.test_mode (anders deterministisch uit).
var force := false
var active := false
var kind := ""
var seat := -1
var _t := 0.0
var _dur := 0.0
var _lens := 54.0
var _from := Transform3D.IDENTITY
var _last := Transform3D.IDENTITY
var _returning := false
var _return_t := 0.0
var _return_secs := BLEND_OUT
var _seq: Array = []            # [[soort, stoel, duur], ...] voor reveal/showdown
var _seq_total := 0.0

# zachte push in handmatige standen
var _soft_seat := -1
var _soft_t := 0.0
var _soft_kind := ""
const SOFT_SECS := 0.8

func setup(p_view) -> void:
	view = p_view
	set_process(false)

func _dynamic() -> bool:
	return view != null and view.camera_mode == "dynamic"

func _allowed() -> bool:
	if view == null or view.camera == null or view.rig == null:
		return false
	if not _dynamic():
		return false
	if view.cinema != null and view.cinema.active:
		return false
	if view.debug_pose != null:
		return false
	if Session.test_mode and not force:
		return false
	return true

## Mag de director deze frame de camera overnemen? Alleen in dynamic, buiten cinema/debug en in de testmodus
## tenzij `force` aanstaat.
func wants_camera() -> bool:
	return _allowed() and (active or _returning)

func lens() -> float:
	return _lens

## Verticale fov die TableView zet: de lens hierboven is al door fov_for_aspect() gehaald.
func lens_fov(f_vert: float) -> float:
	return f_vert

## Overgang zonder roll/kanteling: positie lineair, richting via yaw/pitch (zelfde als Cinematic.blend).
static func _blend(a: Transform3D, b: Transform3D, w: float) -> Transform3D:
	var ea := a.basis.get_euler(EULER_ORDER_YXZ)
	var eb := b.basis.get_euler(EULER_ORDER_YXZ)
	var yaw := lerp_angle(ea.y, eb.y, w)
	var pitch := lerpf(ea.x, eb.x, w)
	return Transform3D(Basis.from_euler(Vector3(pitch, yaw, 0.0), EULER_ORDER_YXZ), a.origin.lerp(b.origin, w))

# ------------------------------------------------------------------ gebeurtenissen

func _prio(k: String) -> int:
	return int(PRIO.get(k, 0))


## kind: deal, turn_own, turn_other, check, bet, call, raise, fold, flop, turn, river, showdown, reveal, win, peek.
func on_event(k: String, s: int) -> void:
	var kk := k
	match k:
		"raise", "allin": kk = "bet"
		"turn": kk = "turn_other"
		"south": kk = "turn_own"
	look_at_event.emit(k, s)
	if not _allowed():
		_start_soft(k, s)
		return
	# CLD-002: niet knippen binnen 0,8 s; eigen beurt (hogere prioriteit) prevaleert en mag wel overschakelen.
	if active and not _returning and _t < MIN_CUT_SECS and _prio(kk) <= _prio(kind):
		_pending_kind = kk
		_pending_seat = s
		return
	_start(kk, s)

func _start(k: String, s: int) -> void:
	# een lopende beat wordt kort afgebroken (de nieuwe actie is belangrijker dan de vorige)
	_pending_kind = ""
	_pending_seat = -1
	if active or _returning:
		_from = _last
	else:
		_from = view.rig.transform * view.camera.transform
	kind = k
	seat = s
	_t = 0.0
	_returning = false
	_seq = []
	match k:
		"check": _dur = 0.34                    # 0,25-0,4 s: close-up knokkeltik op het vilt
		"deal": _dur = 1.45                     # lage tafelbeeld-shot, dan korte close-up eigen kaarten
		"turn_own": _dur = 0.75
		"turn_other": _dur = 0.80
		"bet", "call": _dur = 0.60
		"fold": _dur = 0.65
		"flop": _dur = 0.85
		"river": _dur = 0.85
		"win": _dur = 1.05
		"peek": _dur = 0.75
		"showdown", "reveal": _build_reveal_seq()
		_: _dur = 0.85
	active = true
	_last = _from

## Reveal-volgorde (showdown): elke speler met open/te tonen kaarten kort in beeld (kaarten + gezicht), dan de
## bordgroep, dan de winnaar. Volgt de showdown-volgorde van de controller als `ctrl.hand` die kent.
func _build_reveal_seq() -> void:
	_seq = []
	var order: Array = view.showdown_order() if view.has_method("showdown_order") else []
	if order.is_empty():
		for i in view.seats.size():
			if not view.seats[i]["folded"] and not view.seats[i]["cards"].is_empty():
				order.append(i)
	for i in order:
		_seq.append(["reveal_seat", int(i), 0.55])
	_seq.append(["reveal_board", 0, 0.70])
	var winners: Array = []
	if view.ctrl != null and view.ctrl.hand != null and view.ctrl.hand.result.has("payouts"):
		var pay: Array = view.ctrl.hand.result["payouts"]
		for i in pay.size():
			if int(pay[i]) > 0:
				winners.append(i)
	if not winners.is_empty():
		_seq.append(["reveal_win", int(winners[0]), 0.85])
	_seq_total = 0.0
	for p in _seq:
		_seq_total += float(p[2])
	_dur = maxf(_seq_total, 0.7)

# ------------------------------------------------------------------ zachte push (handmatige standen)

func _start_soft(k: String, s: int) -> void:
	if view == null or not _dynamic() and view.camera_mode in ["orbit", "first_person", "overview", "west", "south", "north", "east"]:
		_soft_kind = k
		_soft_seat = s
		_soft_t = 0.0

## Zachte push in een handmatige stand: gewicht 0..1 voor een kleine blik/zoom naar de actor (geen cut).
func soft_pull(delta: float) -> Dictionary:
	if _soft_seat < 0:
		return {"weight": 0.0, "seat": -1}
	_soft_t += delta
	var secs := SOFT_SECS / maxf(view.spd() if view != null else 1.0, 0.1)
	var w := sin(clampf(_soft_t / maxf(secs, 0.01), 0.0, 1.0) * PI)
	if _soft_t >= secs:
		_soft_seat = -1
		return {"weight": 0.0, "seat": -1}
	return {"weight": w, "seat": _soft_seat}

# ------------------------------------------------------------------ poses

func _center() -> Vector3:
	return Vector3(0.0, view.TOP_Y, 0.0)

func _root(s: int) -> Vector3:
	if s < 0 or s >= view.seats.size():
		return Vector3(0, view.TOP_Y, 0)
	return (view.seats[s]["root"] as Node3D).position

func _inward(s: int) -> Vector3:
	var r := _root(s)
	var v := Vector3(-r.x, 0.0, -r.z)
	return v.normalized() if v.length() > 0.01 else Vector3(0, 0, -1)

func _cards(s: int) -> Vector3:
	if s < 0 or s >= view.seats.size():
		return _center()
	var cp: Array = view.seats[s]["card_pos"]
	return ((cp[0] as Vector3) + (cp[1] as Vector3)) * 0.5

## Tikplek van de check-tik van stoel s op het vilt (overgenomen van AvatarActor.gesture_check: x = handzijde * 0,10,
## z = -(rim + 0,11) in stoelruimte) in schip-ruimte. De camera van de check-beat mikt hierop.
func _check_spot(s: int) -> Vector3:
	if s < 0 or s >= view.seats.size():
		return _center()
	var a = view.seats[s].get("actor")
	var side := "R"
	var x := 0.10
	if a != null and is_instance_valid(a) and a.has_method("_arm_side"):
		side = String(a._arm_side(a._hand_pref))
		if side == "L":
			x = -0.10
	var rim_d: float = Dims.SEAT_RIM
	if a != null and is_instance_valid(a) and a.has_method("rim_at"):
		rim_d = float(a.rim_at(x))
	elif view.get("SEAT_RIM") != null:
		rim_d = float(view.SEAT_RIM)
	var root: Node3D = view.seats[s]["root"]
	var p: Vector3 = root.transform * Vector3(x, 0.0, -(rim_d + 0.11))
	p.y = view.TOP_Y
	return p

## Persoonlijke close-up op de actor vanuit het tafelcentrum (bovenlichaam/gezicht), nooit in het hoofd.
func _seat_shot(s: int, dist: float, up: float, aim_y: float) -> Array:
	var aim := _root(s) + Vector3(0.0, aim_y, 0.0) - _inward(s) * 0.04
	var pos := aim + _inward(s) * dist + Vector3(0.0, up, 0.0)
	return [pos, aim, 44.0]

## Close-up van de hand/kaarten van een stoel op het vilt (knokkeltik, fold, eigen kaarten).
func _felt_shot(s: int, dist: float, up: float, at: Vector3) -> Array:
	# tegenstander: camera aan de tafelkant (tussen kaarten en midden) kijkt naar de hand/kaarten; eigen kaarten
	# (stoel 0): vanaf de spelerkant over het vilt, zoals de speler zelf kijkt.
	var dir := _inward(s) if s != 0 else -_inward(s)
	var pos := at + dir * dist + Vector3(0.0, up, 0.0)
	return [pos, at, 42.0]

func _board_shot(dist: float, up: float) -> Array:
	var at := Vector3(0.0, view.TOP_Y, view.BOARD_Z)
	var pos := at + Vector3(0.0, up, dist)
	return [pos, at, 46.0]

## Bordgroep met context voor de reveal (PKR-showdown): iets verder en schuin van boven-achter de eigen stoel,
## zodat 3-5 bordkaarten leesbaar zijn en niet onder de actiebalk/HUD vallen. De camera blijft naast de eigen stoel
## (niet in het eigen hoofd) en kijkt op de bordkaarten.
func _reveal_board_shot() -> Array:
	var at := Vector3(0.0, view.TOP_Y, view.BOARD_Z)
	var pos := at + Vector3(0.20, 0.86, 0.32)
	return [pos, at, 46.0]

## Pose voor een beat op moment w (0..1): [positie, kijkpunt, lens].
func _beat_pose(k: String, s: int, w: float) -> Array:
	match k:
		"deal":
			# eerst laag over het vilt naar de schoen/kaarten, dan korte close-up van de eigen kaarten
			# laag over het vilt (boven de tafel, binnen de rand) naar de schoen/kaarten; geen hoofden in de weg
			var low_p := Vector3(0.12, view.TOP_Y + 0.24, 0.46)
			var low_t := Vector3(0.02, view.TOP_Y + 0.04, -0.20)
			var own := _cards(0)
			var own_cards := _felt_shot(0, 0.18, 0.27, own)
			var close_p: Vector3 = own_cards[0]
			var split := 0.45
			if w < split:
				var a: float = smoothstep(0.0, 1.0, float(w) / float(split))
				return [low_p.lerp(close_p, a), low_t.lerp(own, a), lerpf(46.0, 44.0, a)]
			var e: float = smoothstep(0.0, 1.0, (float(w) - split) / (1.0 - split))
			return [close_p, own.lerp(own, e), 44.0]
		"turn_own":
			# eigen beurt: first-person/over-shoulder op de eigen stoel (iets naar voren naar de kaarten)
			var f: Transform3D = view._cam_transform(view.SEAT_CAM_POS, view.SEAT_CAM_TARGET)
			return [f.origin + Vector3(0.0, -0.02, -0.10), view.SEAT_CAM_TARGET, 54.0]
		"turn_other":
			return _seat_shot(s, 1.15, 0.10, 1.08)
		"bet", "call":
			# cut naar de actor; fiches schuiven naar de pot (kijkpunt zakt iets mee naar de inzet)
			var a := _seat_shot(s, 1.0, 0.08, 0.98)
			var bet: Vector3 = view.seats[s]["bet_pos"]
			return [(a[0] as Vector3), (a[1] as Vector3).lerp(bet + Vector3(0, 0.06, 0), 0.30 * w), a[2]]
		"check":
			# medium close-up van de hand die 2x met de vingers op het vilt tikt (kort, 0,34 s): ~0,95 m afstand,
			# ~30 gr omlaag, gericht op de tikplek op het vilt vóór de speler (naast/vóórbij de kaarten), met de
			# kaarten en de rand als context. Vanaf de spelerkant (eigen stoel) of de tafelkant (tegenstander),
			# nooit in een hoofd of door de tafel/fiches.
			var spot := _check_spot(s)
			var dir := _inward(s) if s != 0 else -_inward(s)
			var hd := 0.70
			var up := 0.40
			var pos := spot + dir * hd + Vector3(0.0, up, 0.0)
			return [pos, spot + Vector3(0.0, 0.015, 0.0), 34.0]
		"fold":
			# kaarten plat naar de muck; korte blik op de hand/kaarten
			var c0 := _cards(s)
			var muck: Vector3 = view.MUCK_POS
			var at := c0.lerp(muck, w * 0.55)
			return _felt_shot(s, 0.60, 0.34, at)
		"flop", "turn", "river":
			var b := _board_shot(lerpf(0.52, 0.44, w), lerpf(0.58, 0.50, w))
			return b
		"peek":
			return _felt_shot(0, 0.24, 0.30, _cards(0))
		"reveal_seat":
			# close-up: kaarten op het vilt + gezicht van deze speler samen in beeld (camera tussen tafel en speler)
			var c := _cards(s)
			var rootp := _root(s)
			var aim := c + Vector3(0.0, 0.24, 0.0)
			var pos := aim + _inward(s) * 1.02 + Vector3(0.0, 0.34, 0.0)
			return [pos, aim, 50.0]
		"reveal_board":
			return _reveal_board_shot()
		"reveal_win":
			return _seat_shot(s, 1.10, 0.12, 1.12)
		"win":
			# reactie + inset-kaarten: winnaar in beeld, eerst iets op de tafel/kaarten gericht
			var a2 := _seat_shot(s, 1.10, 0.12, 1.12)
			var p2: Vector3 = (a2[0] as Vector3).lerp(_cards(s) + Vector3(0.0, 0.34, 0.0), 0.12 * (1.0 - w))
			return [p2, (a2[1] as Vector3).lerp(_cards(s), 0.18), 46.0]
	return [view.base_transform().origin, view.OVERVIEW_TARGET, 54.0]

func _seq_pose(w: float) -> Array:
	var t := w * _dur
	if _seq.is_empty():
		return _board_shot(0.9, 0.8)
	var acc := 0.0
	for p in _seq:
		var d: float = p[2]
		if t <= acc + d or p == _seq[_seq.size() - 1]:
			var lw := clampf((t - acc) / maxf(d, 0.01), 0.0, 1.0)
			return _beat_pose(p[0], int(p[1]), lw)
		acc += d
	return _board_shot(0.9, 0.8)

## Per frame (alleen aangeroepen als wants_camera() waar is). Geeft {"active", "pose"}; de director regelt zelf
## het instappen, de beat en het terugglijden naar de basisstand.
func tick(delta: float) -> Dictionary:
	if not active and not _returning:
		return {"active": false}
	var cur_world: Transform3D = view.rig.transform * view.camera.transform
	if _returning:
		_return_t += delta
		var b := clampf(_return_t / maxf(_return_secs, 0.01), 0.0, 1.0)
		var e: float = view._cubic_ease(b)
		var bp: Transform3D = view.base_transform()
		if b >= 1.0:
			_last = bp
		var out: Transform3D = _blend(_return_from, bp, e) if b < 1.0 else bp
		if b >= 1.0:
			_returning = false
			active = false
			# terug naar de basis: de rig staat al op base_transform; de volgende frame neemt de gewone stoelcamera over
			view.rig.transform = bp
			view.camera.transform = Transform3D.IDENTITY
			return {"active": false}
		return {"active": true, "pose": out}
	if not active:
		return {"active": false}
	_t += delta
	# CLD-002: wachtende lagere-prioriteit beat pas starten na de minimum shotduur (0,8 s)
	if _pending_kind != "" and _t >= MIN_CUT_SECS:
		var pk := _pending_kind
		var ps := _pending_seat
		_start(pk, ps)
	var w := clampf(_t / maxf(_dur, 0.01), 0.0, 1.0)
	var pose: Array
	if kind in ["showdown", "reveal"]:
		pose = _seq_pose(w)
	else:
		pose = _beat_pose(kind, seat, w)
	var target := Transform3D(Basis.looking_at((pose[1] as Vector3) - (pose[0] as Vector3), Vector3.UP), pose[0] as Vector3)
	_lens = float(pose[2])
	var blend := minf(BLEND_IN, _dur * 0.6)
	if _t < blend:
		var e0: float = view._cubic_ease(_t / maxf(blend, 0.01))
		_last = _blend(_from, target, e0)
	else:
		_last = target
	if _t >= _dur:
		# een wachtende beat (binnen 0,8 s binnengekomen) gaat direct hierna verder in plaats van terug te glijden
		if _pending_kind != "":
			var pk2 := _pending_kind
			var ps2 := _pending_seat
			_start(pk2, ps2)
			return {"active": true, "pose": _last}
		# beat klaar: glijd terug naar de basisstand (cubic)
		_returning = true
		_return_t = 0.0
		_return_secs = minf(BLEND_OUT, 0.45)
		_return_from = _last
		return {"active": true, "pose": _last}
	return {"active": true, "pose": _last}

var _return_from := Transform3D.IDENTITY
