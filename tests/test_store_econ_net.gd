extends "case_base.gd"
## LAN: de client kent de Laurels van een hand precies een keer toe, ook als de verbinding midden in de hand terugkomt
## (nieuwe "state") of het resultaat nog een keer binnenkomt. Een hand waarvan het resultaat nooit komt, geeft niets.
## De NetTableController wordt hier stap voor stap gevoerd (zonder boom en zonder wachttijden): de berichten gaan door dezelfde
## handlers als in het spel (_on_hand, _apply_state, _on_result); alleen het afspelen met pauzes ontbreekt.

const Card = preload("res://core/card.gd")
const Profile = preload("res://game/store/profile.gd")
const Rewards = preload("res://game/store/rewards.gd")
const HandAwards = preload("res://game/store/hand_awards.gd")
const NetTableController = preload("res://game/net_table_controller.gd")

class FakeClient extends Node:
	signal lobby_updated(lobby)
	signal social(msg)
	signal closed(reason)
	signal status_changed(status)
	var queue: Array = []
	var lobby := {}
	var invalid_count := 0
	var started := true

const BOARD := "7s 6s 5s Kd 2c"

func _state(active: bool, hand_no: int, hole: Array, board: Array, stacks: Array) -> Dictionary:
	var seats: Array = []
	for i in 2:
		seats.append({"name": ["A", "Ik"][i], "kind": "human", "conn": true, "stack": stacks[i], "bet": 0, "total": 100 if active else 0,
			"in_hand": active, "folded": false, "all_in": active})
	return {"t": "state", "you": 1, "hand_no": hand_no, "active": active, "button": 0, "sb": 5, "bb": 10, "board": board, "hole": hole,
		"current": -1, "cur_bet": 0, "last_raise": 10, "seats": seats}

func _hand(c, no: int) -> void:
	c._on_hand({"t": "hand", "no": no, "button": 0, "stacks": [100, 100], "in_hand": [1, 1], "names": ["A", "Ik"], "hole": Card.parse("9s 8s")})
	c.table.apply({"t": "act", "s": 0, "a": "allin", "n": 100})
	c.table.apply({"t": "act", "s": 1, "a": "call", "n": 100})

func _result() -> Dictionary:
	return {"t": "result", "payouts": [0, 200], "stacks": [0, 200], "board": Card.parse(BOARD), "showdown": true, "desc": ["", ""], "refund": [0, 0]}

func _finish(c) -> void:
	c.table.apply({"t": "board", "ph": 4, "c": Card.parse(BOARD)})
	c.table.apply({"t": "show", "hands": [{"s": 0, "c": Card.parse("Ac Ad"), "d": ""}, {"s": 1, "c": Card.parse("9s 8s"), "d": ""}]})
	c._on_result(_result())

func test_lan_een_keer_ook_na_opnieuw_verbinden() -> void:
	var was := OS.get_environment("VT_PROFILE_FILE")
	var path := ProjectSettings.globalize_path("user://test_econ_net_profile.cfg")
	for e in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + e):
			DirAccess.remove_absolute(path + e)
	OS.set_environment("VT_PROFILE_FILE", path)
	var p := Profile.new(path)
	var client := FakeClient.new()
	client.queue.append(_state(false, 0, [], [], [100, 100]))
	var c := NetTableController.new()
	c.client = client
	c.setup()
	var a := HandAwards.attach(c, p)
	var seen: Array = []
	a.awarded.connect(func(lines, total, hand): seen.append([total, hand]))
	# hand 7: midden in de hand valt de verbinding weg en komt terug met een nieuwe "state"; het resultaat komt twee keer binnen
	_hand(c, 7)
	c._apply_state(_state(true, 7, Card.parse("9s 8s"), [], [0, 0]), true)
	_finish(c)
	c._on_result(_result())
	assert_eq(seen.size(), 1, "hand 7 een keer toegekend")
	if seen.size() == 1:
		assert_true(seen[0][0] >= Rewards.PLAYED + Rewards.SHOWDOWN + 200 + Rewards.WON_POT + Rewards.KNOCKOUT, "straatflush + pot + knock-out + showdown + gespeeld")
		assert_eq(seen[0][1], 7)
	var after7 := p.balance()
	assert_eq(after7 - 500, seen[0][0] if seen.size() > 0 else -1, "saldo = wat de melding noemt")
	# hand 8: de verbinding valt weg en het resultaat gaat verloren: er komt niets bij
	_hand(c, 8)
	c._apply_state(_state(false, 8, [], [], [0, 200]), true)
	assert_eq(seen.size(), 1, "hand 8 zonder resultaat geeft niets")
	assert_eq(p.balance(), after7)
	# hand 9 gaat weer gewoon
	_hand(c, 9)
	_finish(c)
	assert_eq(seen.size(), 2, "hand 9 telt weer")
	assert_eq(p.stat("lt_hands", 0), 2)
	assert_eq(c.hands_played, 9)
	c.free()
	client.free()
	OS.set_environment("VT_PROFILE_FILE", was)
	load("res://game/store/disk_work.gd").settle()
	for e in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(path + e):
			DirAccess.remove_absolute(path + e)
