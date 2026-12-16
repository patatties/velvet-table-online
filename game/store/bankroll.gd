extends RefCounted
## De fiches van het actieve personage aan tafel. Alles wat met de balans te maken heeft loopt via deze paar aanroepen; ze
## zijn allemaal veilig als ze dubbel of te laat komen:
##   sit(want)            aanschuiven aan een eigen tafel -> met hoeveel fiches
##   watch(client)        LAN: aanschuiven, stand na elke hand en einde volgen uit de berichten van de host
##   hand_done(no, stack) stand na hand `no`
##   leave(stack)         weg van tafel of sessie klaar; opnieuw spelen = gewoon weer sit()
## In testmodus en autoplay (Roster.counts()) verandert er niets en schuift iedereen aan met de gevraagde startstack.

const Roster = preload("res://game/store/roster.gd")
const GameLog = preload("res://game/game_log.gd")

static var _seat := {}                # {sid, id, hand, loan}; leeg = niet aan tafel

static var uncounted := false         # de eigen tafel van nu telt niet mee: het personagebestand was niet te schrijven

static func seated() -> bool:
	return not _seat.is_empty()

## Met hoeveel fiches zou het actieve personage nu aanschuiven?
static func buy_in(want: int) -> int:
	return mini(want, Roster.current().chips()) if Roster.counts() else want

## De startstack die bij de balans past. Wie net iets tekortkomt (minstens driekwart van `want`) schuift gewoon aan met alles;
## wie minder heeft krijgt de grootste tafel waarvoor dat wel geldt (blinds en tegenstanders horen daarbij), of de kleinste.
static func fit(want: int, choices: Array) -> int:
	var have := buy_in(want)
	if have * 4 >= want * 3 or have <= 0:
		return want
	var best: int = choices.min()
	for c in choices:
		if c * 3 <= have * 4:
			best = maxi(best, c)
	return mini(best, want)

## Nieuwe eigen tafel. Zat er nog iemand aan een vorige, dan wordt die eerst verrekend. 0 = blut, niet aangeschoven.
static func sit(want: int) -> int:
	leave()
	if not Roster.counts():
		return want
	var have := buy_in(want)
	var got := _open(Crypto.new().generate_random_bytes(8).hex_encode(), want, 0)
	uncounted = got == 0 and have > 0
	if uncounted:
		GameLog.warn("balans kan nu niet opgeslagen worden: deze sessie telt niet mee")
		return have
	return got

static func _open(sid: String, want: int, loan: int) -> int:
	var r = Roster.current()
	var id: String = r.active_id()
	var got: int = r.table_open(id, sid, want)
	if got > 0:
		_seat = {"sid": sid, "id": id, "hand": 0, "loan": loan}
		GameLog.info("aangeschoven met %d fiches (balans %d)" % [got, r.chips(id)])
	return got

static func hand_done(no: int, stack: int) -> void:
	if _seat.is_empty() or no <= _seat["hand"]:
		return
	_seat["hand"] = no
	if stack <= 0:
		leave(0)                          # alles kwijt: meteen verrekend, dan zijn de gratis fiches er ook
		return
	Roster.current().table_later(_seat["id"], _seat["sid"], _own(stack))

## stack = wat er nu voor hem staat (midden in een hand: zonder wat al is ingezet); -1 = de stand na de laatste hand.
static func leave(stack := -1) -> void:
	if _seat.is_empty():
		return
	var s := _seat
	_seat = {}
	var r = Roster.current()
	r.table_close_later(s["id"], s["sid"], _own(stack, s) if stack >= 0 else -1)
	GameLog.info("van tafel (balans %d)" % r.chips(s["id"]))

## Een host van voor de balansen geeft iedereen de volle startstack. Wat het personage niet zelf had, is geleend van het huis
## en gaat er bij het verrekenen weer af.
static func _own(stack: int, s := _seat) -> int:
	return maxi(0, stack - s["loan"])

## Eigen tafel: verrekent na elke hand en aan het einde van de sessie. ctrl = TableController, na setup().
static func follow(ctrl) -> void:
	ctrl.hand_finished.connect(func(_r): hand_done(ctrl.hands_played, ctrl.table.seats[ctrl.human_seat].stack))
	ctrl.session_finished.connect(func(_s): leave(ctrl.table.seats[ctrl.human_seat].stack))

## De speler verlaat de tafel (menu, venster dicht), ook midden in een hand: wat hij al had ingezet blijft achter.
static func leave_table(ctrl) -> void:
	if ctrl == null or not seated():
		return
	if ctrl.get("is_network") == true:
		_leave_net(ctrl.client, true)
	else:
		leave(ctrl.table.seats[ctrl.human_seat].stack)

# ------------------------------------------------------------------ LAN

## Wat een speler bij het aanmelden aan de host meldt: zijn balans (0 = niet meesturen).
static func offer() -> int:
	return Roster.current().chips() if Roster.counts() else 0

static func watch(client) -> void:
	var w: WeakRef = weakref(client)              # een client die zichzelf vasthoudt komt nooit meer vrij
	client.game_message.connect(func(msg): _on_net(msg, w.get_ref()))
	client.closed.connect(func(_reason): _leave_net(w.get_ref(), false))

## own_choice: zelf weg, dus de inzet van een lopende hand blijft achter. Gaat de host weg, dan telt die hand niet.
static func _leave_net(client, own_choice: bool) -> void:
	if seated() and _seat["sid"] == client.token:
		leave(_net_stack(client) if own_choice else -1)

static func _net_stack(client) -> int:
	var m = client.model
	return m.seats[m.d(client.seat)].stack if client.seat >= 0 and client.seat < m.n else -1

static func _on_net(msg: Dictionary, client) -> void:
	match msg["t"]:
		"state":
			if not Roster.counts():
				return
			var me: Dictionary = msg["seats"][msg["you"]] if msg["you"] >= 0 and msg["you"] < msg["seats"].size() else {}
			var given: int = me.get("stack", 0) + me.get("total", 0)
			if seated() and _seat["sid"] == client.token:
				# terug na een onderbreking: zelfde stoel; de handen van intussen tellen mee
				hand_done(msg["hand_no"] - (1 if msg["active"] else 0), given)
				return
			leave()
			if given > 0:
				_open(client.token, given, maxi(0, given - buy_in(given)))
		"result":
			if seated() and _seat["sid"] == client.token:
				hand_done(client.model.hand_no, _net_stack(client))
		"end":
			_leave_net(client, true)
