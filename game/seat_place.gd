extends RefCounted
## Sociale plek aan tafel (review VT-113): wie zit er links (en rechts) van de speler. In een botsessie kiest de speler
## vooraf wie zijn linkerbuur is; de rij namen draait daarvoor rond, zonder de stoelnummers, blinds of beurtvolgorde te
## veranderen. Puur rekenwerk, zodat het ook los te testen is.

## Draai `names` (de tegenstanders in stoelvolgorde 1..n) zo dat `left` op stoel 1 komt te zitten (de linkerbuur van de
## speler). Onbekende of lege naam: de volgorde blijft zoals hij was. Geeft een nieuwe array terug.
static func arrange(names: Array, left: String) -> Array:
	var out: Array = names.duplicate()
	if left == "":
		return out
	var at := out.find(left)
	if at <= 0:
		return out
	return out.slice(at) + out.slice(0, at)

## De naam tegenover de speler (achter de dealer) bij deze opstelling, of "" als de tafel te klein is.
static func opposite(names: Array) -> String:
	if names.size() < 2:
		return ""
	return String(names[names.size() / 2])

## Welke namen zijn de buren (links en rechts) van de speler bij deze rij?
static func neighbours(names: Array) -> Array:
	if names.is_empty():
		return []
	if names.size() == 1:
		return [names[0], names[0]]
	return [names[0], names[names.size() - 1]]
