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
func decide(lg: Dictionary) -> Dictionary:
	return resolve(mode, lg)

static func resolve(m: int, lg: Dictionary) -> Dictionary:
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
				return {"action": "call"}
	return {}

## Na een eigen beurt (zelf gekozen of automatisch): eenmalige keuzes vervallen.
func after_turn() -> void:
	if mode != FOLD_ANY:
		mode = NONE

func new_hand() -> void:
	mode = NONE
