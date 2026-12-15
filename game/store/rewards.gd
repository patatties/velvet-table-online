extends RefCounted
## Wat een hand oplevert in Laurels. Pure functie: geen opslag, geen nodes. Het uitbetalen (Profile.earn) en tonen doet
## de aanroeper (game/store/hand_awards.gd). Verliezen kost nooit iets; een inzet die terugkomt is geen winst.

const PLAYED := 1             # kaarten gekregen en de hand uitgespeeld
const SHOWDOWN := 1           # extra: zelf tot de showdown gekomen
const WON_POT := 2            # extra: echt chips gewonnen (zonder teruggave van de eigen inzet)
const KNOCKOUT := 10          # per tegenstander die in deze hand zijn laatste chips verliest aan jou
const DAILY_HANDS := 10       # de eerste tien handen van de dag...
const DAILY_HANDS_BONUS := 60 # ...samen eenmalig dit (bij de tiende)
## Extra voor winnen met een sterke hand: categorie (HandEvaluator.Category) -> Laurels.
## 4 straat, 5 flush, 6 full house, 7 vier gelijke, 8 straatflush.
const HAND_BONUS := {4: 10, 5: 15, 6: 25, 7: 75, 8: 200}

## o: {played: bool (kaarten gekregen en hand klaar), showdown: bool (zelf tot de showdown), won: int (gewonnen chips, zonder
##   teruggave van een niet-gecallde inzet), category: int (eigen hand bij de showdown, -1 = onbekend), knockouts: int,
##   hand_of_day: int (hoeveelste hand vandaag; alleen de tiende telt)}. Ontbrekende velden = nee.
## Geeft [{reason: String (code), amount: int, detail: int}], alleen regels met een bedrag. `detail` is de categorie bij
## "strong_hand" en het aantal bij "knockout"; anders 0.
static func for_hand(o: Dictionary) -> Array:
	var out: Array = []
	if not o.get("played", false):
		return out
	out.append({"reason": "hand_played", "amount": PLAYED, "detail": 0})
	var won: bool = int(o.get("won", 0)) > 0
	if o.get("showdown", false):
		out.append({"reason": "showdown", "amount": SHOWDOWN, "detail": 0})
		var cat := int(o.get("category", -1))
		var bonus: int = HAND_BONUS.get(cat, 0)
		if won and bonus > 0:
			out.append({"reason": "strong_hand", "amount": bonus, "detail": cat})
	if won:
		out.append({"reason": "pot_won", "amount": WON_POT, "detail": 0})
		var k: int = int(o.get("knockouts", 0))
		if k > 0:
			out.append({"reason": "knockout", "amount": KNOCKOUT * k, "detail": k})
	if int(o.get("hand_of_day", 0)) == DAILY_HANDS:
		out.append({"reason": "daily_hands", "amount": DAILY_HANDS_BONUS, "detail": 0})
	return out

static func total(list: Array) -> int:
	var s := 0
	for e in list:
		s += int(e["amount"])
	return s

## Korte tekst voor de melding. Spelertekst: Engels via vertaling.
static func label(e: Dictionary) -> String:
	match e["reason"]:
		"hand_played": return TranslationServer.translate("Hand played")
		"showdown": return TranslationServer.translate("Showdown")
		"pot_won": return TranslationServer.translate("Pot won")
		"strong_hand":
			match int(e.get("detail", 0)):
				4: return TranslationServer.translate("Straight")
				5: return TranslationServer.translate("Flush")
				6: return TranslationServer.translate("Full house")
				7: return TranslationServer.translate("Four of a kind")
				8: return TranslationServer.translate("Straight flush")
			return TranslationServer.translate("Strong hand")
		"knockout":
			var n := int(e.get("detail", 1))
			return TranslationServer.translate("Knockout") if n <= 1 else TranslationServer.translate("Knockouts x%d") % n
		"daily_hands": return TranslationServer.translate("First 10 hands of the day")
		"goal": return str(e.get("text", TranslationServer.translate("Daily goal")))
		"milestone": return str(e.get("text", TranslationServer.translate("Milestone")))
	return str(e["reason"])
