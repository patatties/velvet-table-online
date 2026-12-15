extends RefCounted
## Wat een hand oplevert in Laurels. Pure functie: geen opslag, geen nodes. Het uitbetalen (Profile.earn) en tonen doet
## de aanroeper. Startwaarden uit het plan; pakket P1 stelt ze bij. Verliezen kost nooit iets.

const PLAYED := 2
const SHOWDOWN := 2
const WON_POT := 4
const KNOCKOUT := 20
const DAILY_HANDS := 10
const DAILY_HANDS_BONUS := 60
## Extra voor de eigen hand bij een showdown: categorie (HandEvaluator.Category) -> Laurels.
const HAND_BONUS := {4: 10, 5: 15, 6: 25, 7: 75, 8: 200}

## o: {played: bool (kaarten gekregen), showdown: bool (zelf tot de showdown), won: int (gewonnen fiches, zonder teruggave van
##   een niet-gecallde inzet), category: int (eigen hand bij de showdown, -1 = onbekend), knockouts: int,
##   hand_of_day: int (1 = eerste hand vandaag; 0 = niet meetellen)}. Ontbrekende velden = nee.
## Geeft [{reason: String (code), amount: int}], alleen regels met een bedrag.
static func for_hand(o: Dictionary) -> Array:
	var out: Array = []
	if not o.get("played", false):
		return out
	out.append({"reason": "hand_played", "amount": PLAYED})
	if o.get("showdown", false):
		out.append({"reason": "showdown", "amount": SHOWDOWN})
		var bonus: int = HAND_BONUS.get(int(o.get("category", -1)), 0)
		if bonus > 0:
			out.append({"reason": "strong_hand", "amount": bonus})
	if int(o.get("won", 0)) > 0:
		out.append({"reason": "pot_won", "amount": WON_POT})
	var k: int = int(o.get("knockouts", 0))
	if k > 0:
		out.append({"reason": "knockout", "amount": KNOCKOUT * k})
	if int(o.get("hand_of_day", 0)) == DAILY_HANDS:
		out.append({"reason": "daily_hands", "amount": DAILY_HANDS_BONUS})
	return out

static func total(list: Array) -> int:
	var s := 0
	for e in list:
		s += int(e["amount"])
	return s
