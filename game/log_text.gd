extends RefCounted
## Regels voor het actielog ("Malik raises to 80" / "You raise to 80"). Gedeeld door de lokale en de netwerk-controller.
## `you` = de lokale speler: tweede persoon ("You call"), anders derde persoon ("Malik calls").

static func _t(s: String) -> String:
	return TranslationServer.translate(s)

## Vult een sjabloon met `%d`/`%s`: getallen (int) krijgen duizendtalscheiding ("12,500"), zoals de rest van de HUD.
## De msgids blijven `%d`, zodat bestaande vertalingen blijven werken.
static func _f(tpl: String, args: Array) -> String:
	var vals: Array = []
	for a in args:
		vals.append(_amt(a) if a is int else a)
	return tpl.replace("%d", "%s") % vals

static func action(kind: String, who: String, you: bool, amount: int, to: int) -> String:
	match kind:
		"post_sb": return _f(_t("You post the small blind (%d)"), [amount]) if you else _f(_t("%s posts the small blind (%d)"), [who, amount])
		"post_bb": return _f(_t("You post the big blind (%d)"), [amount]) if you else _f(_t("%s posts the big blind (%d)"), [who, amount])
		"fold": return _t("You fold") if you else (_t("%s folds") % who)
		"check": return _t("You check") if you else (_t("%s checks") % who)
		"call": return _f(_t("You call %d"), [amount]) if you else _f(_t("%s calls %d"), [who, amount])
		"bet": return _f(_t("You bet %d"), [to]) if you else _f(_t("%s bets %d"), [who, to])
		"raise": return _f(_t("You raise to %d"), [to]) if you else _f(_t("%s raises to %d"), [who, to])
		"allin": return _f(_t("You are all-in (%d)"), [amount]) if you else _f(_t("%s is all-in (%d)"), [who, amount])
	return ""

## Kort actielabel bij de speler (naamplaatje): "Call 20", "Raise to 80", "Bet 40", "Check", "Fold", "All-in".
## amount = wat er bij komt, to = het totaal van de inzet (bet/raise).
static func label(kind: String, amount: int, to: int) -> String:
	match kind:
		"post_sb": return _t("Small blind %s") % _amt(amount)
		"post_bb": return _t("Big blind %s") % _amt(amount)
		"fold": return _t("Fold")
		"check": return _t("Check")
		"call": return _t("Call %s") % _amt(amount)
		"bet": return _t("Bet %s") % _amt(to if to > 0 else amount)
		"raise": return _t("Raise to %s") % _amt(to if to > 0 else amount)
		"allin": return _t("All-in")
	return ""

## 12500 -> "12,500" (zelfde notatie als de fiches, ChipStack.format_amount).
static func _amt(v: int) -> String:
	var s := str(v)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out

## `hand_name` leeg = nog geen bord (all-in voor de flop): alleen de kaarten.
static func shows(who: String, you: bool, cards: String, hand_name: String) -> String:
	if hand_name == "":
		return (_t("You show %s") % cards) if you else (_t("%s shows %s") % [who, cards])
	return (_t("You show %s (%s)") % [cards, hand_name]) if you else (_t("%s shows %s (%s)") % [who, cards, hand_name])

## `hand_name` leeg = zonder " with ...".
static func wins(who: String, you: bool, amount: int, hand_name: String) -> String:
	var how := (_t(" with %s") % hand_name) if hand_name != "" else ""
	return _f(_t("You win %d%s"), [amount, how]) if you else _f(_t("%s wins %d%s"), [who, amount, how])

## Een niet-gecallde inzet komt terug: geen winst, dus ook geen "wins".
static func returned(who: String, you: bool, amount: int) -> String:
	return _f(_t("Your uncalled bet of %d is returned"), [amount]) if you else _f(_t("%s's uncalled bet of %d is returned"), [who, amount])

## Laatste fiches kwijt.
static func out(who: String, you: bool) -> String:
	return _t("You are out of chips") if you else (_t("%s is out of chips and leaves the table") % who)

## Alle sjablonen met hun soort (voor het kleuren van het actielog, zie hud_text.gd). Zelfde teksten als hierboven.
static func templates() -> Array:
	return [
		["blind", "You post the small blind (%d)"], ["blind", "%s posts the small blind (%d)"],
		["blind", "You post the big blind (%d)"], ["blind", "%s posts the big blind (%d)"],
		["fold", "You fold"], ["fold", "%s folds"], ["check", "You check"], ["check", "%s checks"],
		["call", "You call %d"], ["call", "%s calls %d"], ["bet", "You bet %d"], ["bet", "%s bets %d"],
		["raise", "You raise to %d"], ["raise", "%s raises to %d"],
		["allin", "You are all-in (%d)"], ["allin", "%s is all-in (%d)"],
		["show", "You show %s (%s)"], ["show", "%s shows %s (%s)"], ["show", "You show %s"], ["show", "%s shows %s"],
		["win", "You win %d%s"], ["win", "%s wins %d%s"],
		["out", "You are out of chips"], ["out", "%s is out of chips and leaves the table"],
		["returned", "Your uncalled bet of %d is returned"], ["returned", "%s's uncalled bet of %d is returned"],
	]
