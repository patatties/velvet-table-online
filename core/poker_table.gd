extends RefCounted
## Tafel: stoelen met stacks over meerdere handen, dealer-knop en blinds.

const PokerHand = preload("poker_hand.gd")
const Seat = preload("seat.gd")

var seats: Array = []
var small_blind := 5
var big_blind := 10
var button := -1
var rng
var hand_number := 0
var last_hand

func _init(p_rng, p_sb := 5, p_bb := 10) -> void:
	rng = p_rng
	small_blind = p_sb
	big_blind = p_bb

func add_seat(p_name: String, p_stack: int) -> int:
	seats.append(Seat.new(seats.size(), p_name, p_stack))
	return seats.size() - 1

func total_chips() -> int:
	var t := 0
	for s in seats:
		t += s.stack
	return t

func players_with_chips() -> int:
	var n := 0
	for s in seats:
		if s.stack > 0:
			n += 1
	return n

## Spelers die nu mee kunnen doen: fiches en niet sat-out.
func players_ready() -> int:
	var n := 0
	for s in seats:
		if s.stack > 0 and not s.sit_out:
			n += 1
	return n

func _advance_button() -> void:
	for k in range(1, seats.size() + 1):
		var i := (button + k) % seats.size() if button >= 0 else k - 1
		if seats[i].stack > 0 and not seats[i].sit_out:
			button = i
			return

## Start de volgende hand (knop verschuift, blinds worden gezet) zonder hem af te spelen.
## Voor presentatielagen die zelf per actie door de hand stappen. Geeft null als er < 2 spelers zijn.
func begin_hand(rig: Dictionary = {}):
	if players_ready() < 2:
		return null
	_advance_button()
	var hand := PokerHand.new(seats, button, small_blind, big_blind, rng)
	if not hand.start(rig):
		return null
	hand_number += 1
	last_hand = hand
	return hand

## chooser: Callable(hand, stoel) -> {"action": String, "amount": int}. Geeft de afgeronde hand terug (null als er < 2 spelers zijn).
func play_hand(chooser: Callable, rig: Dictionary = {}):
	var hand = begin_hand(rig)
	if hand == null:
		return null
	var guard := 0
	while not hand.is_over():
		guard += 1
		if guard > 1000:
			push_error("hand loopt vast")
			break
		var i: int = hand.current
		var choice: Dictionary = chooser.call(hand, i)
		if not hand.act(i, choice.get("action", "fold"), choice.get("amount", 0)):
			# ongeldige keuze: veilige terugval
			if not hand.act(i, "check"):
				hand.act(i, "fold")
	return hand
