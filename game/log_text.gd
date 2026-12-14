extends RefCounted
## Regels voor het actielog ("Malik raises to 80" / "You raise to 80"). Gedeeld door de lokale en de netwerk-controller.
## `you` = de lokale speler: tweede persoon ("You call"), anders derde persoon ("Malik calls").

static func _t(s: String) -> String:
	return TranslationServer.translate(s)

static func action(kind: String, who: String, you: bool, amount: int, to: int) -> String:
	match kind:
		"post_sb": return (_t("You post the small blind (%d)") % amount) if you else (_t("%s posts the small blind (%d)") % [who, amount])
		"post_bb": return (_t("You post the big blind (%d)") % amount) if you else (_t("%s posts the big blind (%d)") % [who, amount])
		"fold": return _t("You fold") if you else (_t("%s folds") % who)
		"check": return _t("You check") if you else (_t("%s checks") % who)
		"call": return (_t("You call %d") % amount) if you else (_t("%s calls %d") % [who, amount])
		"bet": return (_t("You bet %d") % to) if you else (_t("%s bets %d") % [who, to])
		"raise": return (_t("You raise to %d") % to) if you else (_t("%s raises to %d") % [who, to])
		"allin": return (_t("You are all-in (%d)") % amount) if you else (_t("%s is all-in (%d)") % [who, amount])
	return ""

static func shows(who: String, you: bool, cards: String, hand_name: String) -> String:
	return (_t("You show %s (%s)") % [cards, hand_name]) if you else (_t("%s shows %s (%s)") % [who, cards, hand_name])

## `hand_name` leeg = zonder " with ...".
static func wins(who: String, you: bool, amount: int, hand_name: String) -> String:
	var how := (_t(" with %s") % hand_name) if hand_name != "" else ""
	return (_t("You win %d%s") % [amount, how]) if you else (_t("%s wins %d%s") % [who, amount, how])

## Alle sjablonen met hun soort (voor het kleuren van het actielog, zie hud_text.gd). Zelfde teksten als hierboven.
static func templates() -> Array:
	return [
		["blind", "You post the small blind (%d)"], ["blind", "%s posts the small blind (%d)"],
		["blind", "You post the big blind (%d)"], ["blind", "%s posts the big blind (%d)"],
		["fold", "You fold"], ["fold", "%s folds"], ["check", "You check"], ["check", "%s checks"],
		["call", "You call %d"], ["call", "%s calls %d"], ["bet", "You bet %d"], ["bet", "%s bets %d"],
		["raise", "You raise to %d"], ["raise", "%s raises to %d"],
		["allin", "You are all-in (%d)"], ["allin", "%s is all-in (%d)"],
		["show", "You show %s (%s)"], ["show", "%s shows %s (%s)"],
		["win", "You win %d%s"], ["win", "%s wins %d%s"],
	]
