extends RefCounted
## Emotes aan tafel: wie speelt wat en wanneer. AvatarDirector geeft hier de gebeurtenissen door.
##   - emotes van anderen tonen of niet (instelling, en per speler aan tafel);
##   - waar een emote op gericht is (wijzen en proosten naar de speler die aan zet is);
##   - het winstmoment: pas als de winnaar de pot heeft binnengeharkt, en nooit als de volgende hand al loopt;
##   - bots: af en toe een passende emote, hooguit een per BOT_GAP seconden aan de hele tafel.
## Niets hier houdt het spel op: alles is weergave, en een beurt of inzet breekt een emote altijd af.

const Social = preload("avatar_social.gd")
const SocialEmotes = preload("emotes/social.gd")
const Settings = preload("res://game/settings.gd")
const Profile = preload("res://game/store/profile.gd")
const Items = preload("res://game/store/item_catalog.gd")
const Winnings = preload("res://core/winnings.gd")
const WinChips = preload("res://game/win_chips.gd")

const BOT_GAP := 30.0            # seconden tussen twee emotes van bots
const WIN_AFTER := 1.0           # winstmoment: op zijn vroegst zoveel na de uitslag
const WIN_POT := 2.6             # zo lang na de uitslag wacht het hooguit op de laatste fiches van de pot
const WIN_LATEST := 4.0          # en anders niet meer: dan komt de volgende hand eraan
const YAWN_AFTER := 14.0         # iemand denkt zo lang na: een ander kan geeuwen

static var muted := {}           # naam -> true: emotes van deze speler niet tonen (tot het spel sluit)

var dir                          # AvatarDirector
var _queue: Array = []           # [{seat, e, level, at, until, hand, own}]
var _later: Array = []           # [{at, go}]: emotes van bots die straks komen
var _last_bot := -99.0
var _aggressor := -1
var _winner := -1
var _hand := 0
var _turn_at := 0.0
var _yawned := false

func _init(p_dir) -> void:
	dir = p_dir

# ------------------------------------------------------------------ uitzetten

static func set_muted(name: String, on: bool) -> void:
	if on:
		muted[name] = true
	else:
		muted.erase(name)

## Emotes van deze stoel niet tonen? De eigen emotes zijn er altijd.
func blocked(seat: int) -> bool:
	var ctrl = dir.view.ctrl
	if seat == ctrl.human_seat and ctrl.human_controlled:
		return false
	return Settings.mute_emotes or muted.has(_name(seat))

func _name(seat: int) -> String:
	var t = dir.view.ctrl.get("table")
	return String(t.seats[seat].name) if t != null and seat >= 0 and seat < t.seats.size() else ""

# ------------------------------------------------------------------ afspelen

## Een emote van een speler (zelf, of via het netwerk).
func play(seat: int, e: int, level: int) -> void:
	var d := Social.emote(e)
	if d.is_empty() or dir.actor(seat) == null or blocked(seat):
		return
	if d["kind"] == "celebration":
		_queue.append({"seat": seat, "e": e, "level": level, "at": dir._t, "until": dir._t + WIN_LATEST, "hand": -1, "own": false})
		return
	_do(seat, e, level)
	_answer(seat, d["key"])

func _do(seat: int, e: int, level: int) -> void:
	var a = dir.actor(seat)
	if a == null:
		return
	a.set_meta(SocialEmotes.AT, dir._seat_head(target(seat)) - Vector3(0, 0.2, 0))
	a.play_emote(e, level)
	dir.glance_all(dir._seat_head(seat), 1.6, 0.6, seat)

## Op wie een emote van `seat` gericht is: wie aan zet is, anders wie het laatst inzette of won, anders de overbuur.
func target(seat: int) -> int:
	for t in [dir._turn, _aggressor, _winner]:
		if t >= 0 and t != seat and t < dir.view.seats.size() and dir._visible(t):
			return t
	var n: int = dir.view.seats.size()
	for k in n:
		var j := (seat + n / 2 + (k + 1) / 2 * (1 if k % 2 == 0 else -1) + n) % n
		if j != seat and dir._visible(j):
			return j
	return seat

# ------------------------------------------------------------------ gebeurtenissen

func on_hand_started() -> void:
	_hand += 1
	_aggressor = -1
	_winner = -1
	_yawned = false
	_queue = _queue.filter(func(q): return q["hand"] < 0)      # een winstmoment dat nog niet begon, komt niet meer

func on_turn_started(_seat: int) -> void:
	_turn_at = dir._t
	_yawned = false

func on_action(seat: int, kind: String, invested: int) -> void:
	if kind in ["bet", "raise", "allin"]:
		_aggressor = seat
	elif kind == "fold" and invested >= int(dir.view.ctrl.big_blind) * 8 and _chance(seat, "fold", 0.14):
		_bot(seat, _pick(seat, "fold", ["shrug", "facepalm", "shake"]), 1.4)

func on_hand_finished(result: Dictionary) -> void:
	var won: Array = Winnings.won(result)
	var best := 0
	for i in won.size():
		if won[i] > won[best]:
			best = i
	if won.is_empty() or won[best] <= 0 or best >= dir.view.seats.size():
		return
	_winner = best
	var ctrl = dir.view.ctrl
	var total: int = int(ctrl.expected_total) if ctrl.get("expected_total") != null else 0
	# de winst zelf telt, niet de teruggekregen eigen inzet: wie met een all-in alleen de blinds pakt, juicht niet
	var gain: int = won[best] - maxi(0, int(dir._invested[best]) - Winnings.refunds(result)[best])
	if not WinChips.is_big(gain, int(ctrl.big_blind), total) or not dir.gestures_on():
		return
	var e := -1
	var own: bool = best == ctrl.human_seat and ctrl.human_controlled
	if own:
		e = celebration()
	elif dir._bot(best) and _chance(best, "win", 0.4):
		e = Social.emote_index(_favourite(best))
	if e >= 0 and (own or not blocked(best)):
		_queue.append({"seat": best, "e": e, "level": 1, "at": dir._t + WIN_AFTER, "until": dir._t + WIN_LATEST, "hand": _hand, "own": own})

## Wire-nummer van het gekozen winstmoment van de speler, of -1.
static func celebration() -> int:
	var it: Dictionary = Items.by_id(Profile.current().celebration())
	return Social.emote_index(it["data"].get("emote", "")) if it.get("kind", "") == "celebration" else -1

func tick() -> void:
	for l in _later.duplicate():
		if dir._t >= l["at"]:
			_later.erase(l)
			l["go"].call()
	if not _queue.is_empty():
		_tick_queue()
	if dir._turn >= 0 and not _yawned and dir._t - _turn_at > YAWN_AFTER and dir.gestures_on():
		_yawned = true
		for i in dir.view.seats.size():
			if i != dir._turn and _chance(i, "yawn%d" % int(_turn_at), 0.12):
				_bot(i, "yawn", 0.0)
				break

func _tick_queue() -> void:
	for q in _queue.duplicate():
		var a = dir.actor(q["seat"])
		if a == null or dir._t > q["until"] or not dir.gestures_on():
			_queue.erase(q)
			continue
		if dir._t < q["at"] or dir._turn == q["seat"]:
			continue
		# eerst de pot binnenharken: het gebaar moet zijn fiches nog melden
		if a.hands_busy() or not a._must.is_empty() or (q["hand"] >= 0 and _pot_moving() and dir._t < q["at"] - WIN_AFTER + WIN_POT):
			continue
		_queue.erase(q)
		if q["own"]:
			dir.view.ctrl.human_emote(q["e"])      # ook de anderen zien het (LAN); komt terug via play()
		else:
			_do(q["seat"], q["e"], q["level"])

func _pot_moving() -> bool:
	var w = dir.view.get("win_chips")
	return w != null and w.busy()

# ------------------------------------------------------------------ bots

## Een keuze die op elke pc aan een LAN-tafel gelijk uitvalt: hangt alleen af van de hand, de speler en het moment.
func _rng(seat: int, what: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	var h = dir.view.ctrl.get("hands_played")
	r.seed = hash("%s|%s|%s" % [h if h != null else _hand, _name(seat), what])
	return r

func _chance(seat: int, what: String, p: float) -> bool:
	return dir._bot(seat) and dir._visible(seat) and dir.actor(seat) != null and _rng(seat, what).randf() < p

func _pick(seat: int, what: String, keys: Array) -> String:
	var r := _rng(seat, what + "?")
	return keys[r.randi() % keys.size()]

## Elke bot heeft zijn eigen winstmoment.
func _favourite(seat: int) -> String:
	var keys := ["cool", "fist", "cool", "hug", "fist", "rain"]
	return keys[absi(hash(_name(seat))) % keys.size()]

## Een bot doet straks een emote, als hij dan niets anders te doen heeft en de tafel niet net een emote zag.
func _bot(seat: int, key: String, delay: float) -> bool:
	if key == "" or dir._t - _last_bot < BOT_GAP or not dir.gestures_on() or blocked(seat) or not dir._bot(seat):
		return false
	_last_bot = dir._t
	var go := func():
		if dir.actor(seat) != null and dir._visible(seat) and not dir._busy(seat) and not dir._next_to_act(seat):
			dir.idle.cancel(seat, dir._t)
			_do(seat, Social.emote_index(key), 1)
	if delay <= 0.0:
		go.call()
	else:
		_later.append({"at": dir._t + delay / maxf(dir.view.spd(), 0.1), "go": go})
	return true

## Wie een grote pot ziet winnen: klappen, knikken, kloppen of het glas heffen. Altijd hooguit een bot.
func on_big_pot(seat: int) -> void:
	if not blocked(seat):
		_do(seat, Social.emote_index(_pick(seat, "pot", ["applaud", "nod", "knock", "applaud", "cheers", "nod"])), 1)
		_last_bot = dir._t

const ANSWERS := {"wave": ["wave", "nod"], "cheers": ["cheers"], "hat": ["nod"], "bow": ["nod", "applaud"], "nod": ["nod"], "point": ["shrug"]}

## Iemand groet, proost of wijst: soms antwoordt een bot.
func _answer(seat: int, key: String) -> void:
	if not ANSWERS.has(key) or dir._bot(seat):
		return
	var who := target(seat)
	if dir._turn == who:
		who = dir._next_after(who) if key != "point" else -1
	if who < 0 or who == seat or not _chance(who, key, 0.45):
		return
	_bot(who, _pick(who, key, ANSWERS[key]), dir.rng.randf_range(0.9, 1.5))
