extends RefCounted
## Voor-acties: wat de speler alvast kiest terwijl een ander aan de beurt is. Puur gedrag (geen UI), zodat het
## te testen is. Wordt de speler aan de beurt, dan geeft `decide()` de normale actie die de HUD verstuurt; lokaal en
## via LAN gaat die dus gewoon via submit_human (het LAN-protocol verandert niet).
##   CHECK_FOLD  eenmalig: checken als het kan, anders folden
##   CHECK       eenmalig: alleen checken; komt er een inzet bij, dan vervalt de keuze
##   CALL_ANY    eenmalig: checken of elke inzet callen (ook na een raise)
##   FOLD_ANY    blijft de hele hand staan: checken als het gratis is, folden op elke inzet

enum { NONE, CHECK_FOLD, CHECK, CALL_ANY, FOLD_ANY }

var mode := NONE

## Klik op een voor-actie: aan, of uit als hij al aan stond.
func toggle(m: int) -> void:
	mode = NONE if mode == m else m

## Er is een inzet bijgekomen (to_call = wat de speler nu zou moeten bijleggen). Geeft true als de keuze vervalt.
func on_bet_changed(to_call: int) -> bool:
	if mode == CHECK and to_call > 0:
		mode = NONE
		return true
	return false

## De speler is aan de beurt: de actie die bij de keuze hoort, of {} (dan kiest de speler zelf).
func decide(lg: Dictionary, stack := -1) -> Dictionary:
	return resolve(mode, lg, stack)

## Zou deze keuze nu een all-in call betekenen (de call kost alle eigen fiches, `stack`; -1 = onbekend)? Dan wordt hij
## nooit stilletjes gedaan: de speler krijgt het gewone actiepaneel en bevestigt die ene keer zelf met Call.
static func needs_confirm(m: int, lg: Dictionary, stack: int) -> bool:
	return m == CALL_ANY and stack >= 0 and not lg.get("can_check", false) and lg.get("can_call", false) \
		and int(lg.get("to_call", 0)) >= stack

## Een echte inzet van een tegenstander (bet, raise, all-in): alleen dan krijgt de speler de melding dat Check verviel.
## Blinds laten de keuze ook vervallen (preflop is er altijd iets bij te leggen), maar stilletjes.
static func is_real_bet(kind: String) -> bool:
	return kind == "bet" or kind == "raise" or kind == "allin"

## Tekst op de Call any-knop: het werkelijke bedrag (niet "x+"), en duidelijk als het een all-in zou zijn.
## `fmt`: bedrag -> tekst (ChipStack.format_amount).
static func call_any_label(to_call: int, stack: int, fmt: Callable) -> String:
	if to_call <= 0:
		return TranslationServer.translate("Call any")
	if stack >= 0 and to_call >= stack:
		return TranslationServer.translate("Call any (all-in %s)") % fmt.call(stack)
	return TranslationServer.translate("Call any (%s)") % fmt.call(to_call)

static func resolve(m: int, lg: Dictionary, stack := -1) -> Dictionary:
	if lg.is_empty():
		return {}
	var can_check: bool = lg.get("can_check", false)
	match m:
		CHECK_FOLD, FOLD_ANY:
			return {"action": "check"} if can_check else {"action": "fold"}
		CHECK:
			return {"action": "check"} if can_check else {}
		CALL_ANY:
			if can_check:
				return {"action": "check"}
			if lg.get("can_call", false):
				if needs_confirm(m, lg, stack):
					return {}
				return {"action": "call"}
	return {}

## Na een eigen beurt (zelf gekozen of automatisch): eenmalige keuzes vervallen.
func after_turn() -> void:
	if mode != FOLD_ANY:
		mode = NONE

func new_hand() -> void:
	mode = NONE

## Testmodus (--hud-demo): de mens mag nooit op tijd uitlopen (30 s per beurt maakt screenshots traag en de
## uitslag onvoorspelbaar). Los van de voor-actieknoppen: preflop altijd "Call any", daarna "Check/Fold". Alleen
## bij --shot-turn human blijft de mens na de flop zelf aan zet (dan wordt juist het actiepaneel gefotografeerd).
static func demo_auto(lg: Dictionary, board_n: int, demo: bool, shot_turn: String) -> Dictionary:
	if not demo or lg.is_empty():
		return {}
	if board_n == 0:
		return resolve(CALL_ANY, lg)
	if shot_turn == "human":
		return {}
	return resolve(CHECK_FOLD, lg)
