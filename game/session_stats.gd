extends RefCounted
## Wat er op het eindscherm komt: hoe ver je kwam, hoeveel handen, en je grootste pot. Puur rekenwerk.

const Winnings = preload("res://core/winnings.gd")
const ChipStack = preload("chip_stack.gd")

var best_pot := 0
var won_hands := 0

func add(result: Dictionary, seat: int) -> void:
	var won := Winnings.won(result)
	if seat < won.size() and won[seat] > 0:
		won_hands += 1
		best_pot = maxi(best_pot, won[seat])

static func _t(s: String) -> String:
	return TranslationServer.translate(s)

## Eindplaats van wie net alles kwijt is: na iedereen die nog fiches heeft.
static func place(stacks: Array) -> int:
	return 1 + stacks.filter(func(e): return int(e["stack"]) > 0).size()

static func ordinal(n: int) -> String:
	match n:
		1: return _t("1st")
		2: return _t("2nd")
		3: return _t("3rd")
	return _t("%dth") % n

## Regels onder de kop van het eindscherm.
func lines(summary: Dictionary) -> String:
	var out: PackedStringArray = []
	var stacks: Array = summary.get("stacks", [])
	match summary.get("reason", ""):
		"uitgeschakeld":
			if not stacks.is_empty():
				# LAN: de plek van toen hij uitviel, en zonder lege stoelen
				var at: int = summary.get("place", 0)
				out.append(_t("You finished %s of %d") % [ordinal(at if at > 0 else place(stacks)), maxi(summary.get("players", stacks.size()), at)])
		"winnaar":
			out.append(_t("The table is yours."))
	out.append((_t("Hands played: %d") % int(summary.get("mine", summary.get("hands", 0)))) + "   ·   " + (_t("Hands won: %d") % won_hands))
	if best_pot > 0:
		out.append(_t("Biggest pot: %s") % ChipStack.format_amount(best_pot))
	return "\n".join(out)
