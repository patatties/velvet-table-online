extends RefCounted
## Een stoel aan de tafel.

var id := 0
var name := ""
var stack := 0
var hole: Array = []
var bet := 0       # inzet in de huidige ronde
var total := 0     # totaal in de pot gestopt deze hand
var folded := false
var all_in := false
var in_hand := false
var sit_out := false   # sat-out (Away/SAT OUT): speelt niet mee, houdt fiches, geen kaarten/blinds/beurt (PKR CLD-005)
var acted := false
var can_raise := true

func _init(p_id := 0, p_name := "", p_stack := 0) -> void:
	id = p_id
	name = p_name
	stack = p_stack

func reset_for_hand() -> void:
	hole = []
	bet = 0
	total = 0
	folded = false
	all_in = false
	in_hand = false
	acted = false
	can_raise = true

func active() -> bool:
	return in_hand and not folded

func can_act() -> bool:
	return in_hand and not folded and not all_in
