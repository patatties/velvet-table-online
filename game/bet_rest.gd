extends RefCounted
## Een inzet ligt eerst even zichtbaar voor de speler, met het bedrag erbij, voordat de dealer alles verzamelt. De
## controllers wachten hierop vlak voor het vegen. (Vroeger begon het vegen een vaste pauze na de laatste call, terwijl
## het inzetgebaar de fiches pas na ruim een seconde loslaat: dan gingen ze uit de hand regelrecht naar de pot.)
## Geteld in speltijd (delta), niet met de klok: bij een trage pc blijven de fiches even lang zichtbaar liggen.

const REST := 0.55             # zo lang blijft de laatste inzet minstens liggen (s)
const REST_ALLIN := 1.1        # een all-in (of een call met alles) langer: de handen moeten er eerst af zijn
const CAP := 5.5               # nooit langer wachten dan dit, wat er ook met een gebaar gebeurt

## `left`: TableView.bet_rest_left (seconden die nog nodig zijn, > 0 = wachten). Geeft de gewachte tijd in seconden.
static func wait(node: Node, left: Callable, rate := 1.0) -> float:
	if not left.is_valid():
		return 0.0
	var waited := 0.0
	while node.is_inside_tree() and float(left.call()) > 0.0 and waited < CAP / maxf(rate, 0.01):
		await node.get_tree().process_frame
		# een statische coroutine hoort bij geen enkel object en loopt dus door als de tafel intussen weg is
		if not is_instance_valid(node):
			return waited
		if not node.is_inside_tree():
			break
		waited += node.get_process_delta_time()
	return waited
