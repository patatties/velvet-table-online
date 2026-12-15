extends Node
## Kent na elke hand de Laurels toe: bij de lokale tafel (TableController) en bij LAN, als host en als client (die spelen
## allebei via NetTableController). Luistert alleen naar `hand_finished` van de controller; er verandert niets in het spel.
##
## Precies een keer per hand: de sleutel is het handnummer van de tafel (lokaal: hands_played, LAN: het nummer van de host).
## Een tweede melding van dezelfde hand (opnieuw verbinden, een herhaald resultaat) doet niets. Een hand die niet klaar komt
## (menu, opnieuw beginnen, verbinding weg en het resultaat nooit meer binnen) geeft niets: er is dan ook geen hand_finished.
## Doorspoelen na een fold verandert hier niets: de hand wordt gewoon uitgespeeld en meldt zich als altijd.
##
## Wie de melding wil tonen luistert naar `awarded` (zie reward_toast.gd).

const Profile = preload("res://game/store/profile.gd")
const Rewards = preload("res://game/store/rewards.gd")
const Goals = preload("res://game/store/goals.gd")
const Evaluator = preload("res://core/hand_evaluator.gd")
const Winnings = preload("res://core/winnings.gd")
const GameLog = preload("res://game/game_log.gd")
const DiskWork = preload("res://game/store/disk_work.gd")

## lines: [{reason, amount, text?, detail}] in de volgorde van de melding; total = wat er echt bij kwam; hand = handnummer.
signal awarded(lines: Array, total: int, hand: int)

var ctrl
var profile
var _last_key := -1

## Hangt een awarder aan de controller en geeft hem terug (hij wordt kind van de controller).
static func attach(controller, p = null) -> Node:
	var a: Node = load("res://game/store/hand_awards.gd").new()
	a.name = "HandAwards"
	a.ctrl = controller
	a.profile = p if p != null else Profile.current()
	controller.add_child(a)
	controller.hand_finished.connect(a._on_hand_finished)
	return a

func _on_hand_finished(res: Dictionary) -> void:
	var key := _hand_key()
	if key >= 0 and key == _last_key:
		return
	_last_key = key
	award(observe(ctrl, res))

func _exit_tree() -> void:
	DiskWork.settle()

## Handnummer van de tafel (lokaal en LAN allebei `hands_played`).
func _hand_key() -> int:
	return int(ctrl.hands_played) if "hands_played" in ctrl else -1

## Betaalt een hand uit en meldt het. Los aan te roepen (tests). Geeft de regels terug.
func award(o: Dictionary) -> Array:
	var lines: Array = []
	if not o.get("played", false) or not Profile.counts():
		return lines
	profile.together(_pay.bind(o, lines))
	return lines

func _pay(o: Dictionary, lines: Array) -> void:
	var rec := Goals.record(profile, o)
	o = o.duplicate()
	o["hand_of_day"] = rec["hand_of_day"]
	var base: Array = Rewards.for_hand(o)
	var extra: Array = rec["lines"]
	var got := 0
	got += profile.earn(Rewards.total(base), "hand")
	for e in base:
		lines.append({"reason": e["reason"], "amount": e["amount"], "detail": e.get("detail", 0), "text": Rewards.label(e)})
	for kind in ["goal", "milestone"]:
		var sum := 0
		for e in extra:
			if e["reason"] == kind:
				sum += int(e["amount"])
				lines.append({"reason": kind, "amount": e["amount"], "detail": 0, "text": e["text"]})
		got += profile.earn(sum, kind)
	var parts: PackedStringArray = []
	for e in lines:
		parts.append("%s=%d" % [e["reason"], e["amount"]])
	GameLog.info("LAURELS hand %d: +%d (%s) saldo %d" % [_hand_key(), got, ", ".join(parts), profile.balance()])
	awarded.emit(lines, got, _hand_key())

# ------------------------------------------------------------------ wat er gebeurd is

## Zet de uitkomst van een hand voor de eigen stoel om naar de velden van Rewards.for_hand en Goals.facts. Werkt voor
## TableController (lokaal) en NetTableController (spiegeltafel met de eigen stoel op 0); aangeroepen vanuit hand_finished,
## als de stacks al bijgewerkt zijn.
static func observe(c, res: Dictionary) -> Dictionary:
	var o := {"played": false}
	var table = c.table
	var me: int = c.human_seat
	if table == null or me < 0 or me >= table.seats.size():
		return o
	var seats: Array = table.seats
	var mine = seats[me]
	if not mine.in_hand:
		return o
	o["played"] = true
	var won_all: Array = Winnings.won(res)
	o["won"] = int(won_all[me]) if me < won_all.size() else 0
	o["showdown"] = bool(res.get("showdown", false)) and mine.active()
	var hole: Array = mine.hole if mine.hole.size() == 2 and mine.hole[0] >= 0 and mine.hole[1] >= 0 else []
	o["hole"] = hole
	o["button"] = int(table.button) == me
	o["category"] = -1
	var board: Array = res.get("board", [])
	if o["showdown"] and not hole.is_empty() and board.size() >= 3:
		o["category"] = Evaluator.category(Evaluator.evaluate(hole + board))
	# uitgeschakeld: tegenstanders die meespeelden en nu zonder chips zitten, terwijl jij chips won
	var k := 0
	if o["won"] > 0:
		for i in seats.size():
			if i != me and seats[i].in_hand and seats[i].stack <= 0:
				k += 1
	o["knockouts"] = k
	return o
