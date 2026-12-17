extends RefCounted
## Teksten en opmaak voor de HUD: knopteksten ("Raise to 1,234"), het actielog (kleur per soort regel,
## kaartsymbolen in kleur). Los van de HUD zodat het te testen is.

const ChipStack = preload("chip_stack.gd")
const LogText = preload("log_text.gd")
const Winnings = preload("res://core/winnings.gd")

const SUIT_SYMBOLS := {"c": "♣", "d": "♦", "h": "♥", "s": "♠"}
const RED_SUIT := "e8656b"
const BLACK_SUIT := "dfe3ea"
const KIND_COLORS := {
	"fold": "8f8a84", "check": "efe8d6", "call": "efe8d6", "blind": "b7ab92",
	"bet": "e7c06a", "raise": "e7c06a", "allin": "ffd27a", "win": "8fd694", "returned": "b7ab92", "out": "e0a08a", "show": "efe8d6",
	"board": "efe8d6", "header": "8c7444", "info": "b7ab92", "chat": "c9d6e8",
}

static func _t(s: String) -> String:
	return TranslationServer.translate(s)

## Raise-knop: [bijschrift, bedrag]. kind "bet" = er staat nog niets in deze ronde.
static func raise_parts(kind: String, to: int, max_to: int) -> Array:
	if to >= max_to:
		return [String(TranslationServer.translate("All-in")), ChipStack.format_amount(max_to)]
	if kind == "bet":
		return [String(TranslationServer.translate("Bet")), ChipStack.format_amount(to)]
	return [String(TranslationServer.translate("Raise to")), ChipStack.format_amount(to)]

static func raise_text(kind: String, to: int, max_to: int) -> String:
	var p := raise_parts(kind, to, max_to)
	return "%s %s" % p

## Call-knop: [bijschrift, bedrag]; bedrag leeg bij checken.
static func call_parts(lg: Dictionary) -> Array:
	if lg.get("can_check", false):
		return [String(TranslationServer.translate("Check")), ""]
	return [String(TranslationServer.translate("Call")), ChipStack.format_amount(lg.get("call_amount", 0))]

# ------------------------------------------------------------------ actielog

static var _patterns: Array = []
static var _patterns_locale := ""

## Soort regel: fold, check, call, bet, raise, allin, blind, show, win, returned, out, board, header, info, chat.
static func classify(text: String) -> String:
	if text.begins_with("---"):
		return "header"
	if text.begins_with("! "):
		return "info"
	for street in ["Flop", "Turn", "River", "Board"]:
		if text.begins_with(_t(street) + ": "):
			return "board"
	_ensure_patterns()
	for p in _patterns:
		if (p[1] as RegEx).search(text) != null:
			return p[0]
	return "chat" if text.contains(": ") else "info"

static func _ensure_patterns() -> void:
	var loc := TranslationServer.get_locale()
	if not _patterns.is_empty() and _patterns_locale == loc:
		return
	_patterns_locale = loc
	_patterns = []
	for k in LogText.templates():
		var re := RegEx.create_from_string("^" + _to_regex(_t(k[1])) + "$")
		if re != null and re.is_valid():
			_patterns.append([k[0], re])

static func _to_regex(tpl: String) -> String:
	var out := ""
	var i := 0
	while i < tpl.length():
		var ch := tpl[i]
		if ch == "%" and i + 1 < tpl.length() and (tpl[i + 1] == "s" or tpl[i + 1] == "d"):
			out += "(.*?)" if tpl[i + 1] == "s" else "([\\d,]+)"
			i += 2
			continue
		if "\\^$.|?*+()[]{}".contains(ch):
			out += "\\"
		out += ch
		i += 1
	return out

## Kaarten als "Ah" of "Td" worden "A♥" / "10♦" met de kleur van de soort (BBCode).
static func card_symbols(text: String) -> String:
	var re := RegEx.create_from_string("\\b([2-9TJQKA])([cdhs])\\b")
	var out := ""
	var last := 0
	for m in re.search_all(text):
		out += text.substr(last, m.get_start() - last)
		var r := m.get_string(1)
		var s := m.get_string(2)
		var col := RED_SUIT if (s == "h" or s == "d") else BLACK_SUIT
		out += "[color=#%s]%s%s[/color]" % [col, "10" if r == "T" else r, SUIT_SYMBOLS[s]]
		last = m.get_end()
	return out + text.substr(last)

## Eén logregel als BBCode: kleur per soort; kaartsymbolen bij bord, showdown en winst.
static func log_bbcode(text: String, kind := "") -> String:
	if kind == "":
		kind = classify(text)
	var safe := text.replace("[", "[lb]")
	if kind in ["board", "show", "win"]:
		safe = card_symbols(safe)
	var col: String = KIND_COLORS.get(kind, "efe8d6")
	if kind == "header":
		return "[font_size=11][color=#%s]%s[/color][/font_size]" % [col, safe.trim_prefix("--- ").trim_suffix(" ---").to_upper()]
	if kind == "win":
		return "[b][color=#%s]%s[/color][/b]" % [col, safe]
	return "[color=#%s]%s[/color]" % [col, safe]

# ------------------------------------------------------------------ winst-banner

static func _join_names(names: Array) -> String:
	if names.size() <= 1:
		return "" if names.is_empty() else str(names[0])
	return ", ".join(names.slice(0, names.size() - 1)) + _t(" and ") + str(names[names.size() - 1])

## Handnaam(men) bij een groep winnaars: één naam als ze allemaal hetzelfde hebben, anders "Naam: hand" per winnaar.
static func _hands_of(group: Array, names: Array, texts: Dictionary) -> String:
	var same := true
	var first: String = texts.get(group[0], "")
	for w in group:
		same = same and texts.get(w, "") == first
	if same:
		return first
	var parts: Array = []
	for k in group.size():
		if texts.get(group[k], "") != "":
			parts.append("%s: %s" % [names[k], texts[group[k]]])
	return "  ·  ".join(parts)

## Tekst voor de winst-banner van een afgeronde hand: {"show": bool, "title", "sub", "extra", "secs"}.
## Eén winnaar: "Charlotte wins 3,048" + handnaam. Echt gedeelde pot (alle potten naar dezelfde winnaars): "Split pot".
## Hoofdpot en zijpot naar verschillende winnaars is geen gedeelde pot: de titel is de hoofdpot ("Charlotte wins 3,048",
## handnaam eronder) en `extra` heeft per zijpot een regel ("Casper wins 91 (side pot)  ·  Pair of Jacks").
## seat_names: naam per stoel; texts: handnaam per stoel (alleen bij showdown gevuld).
static func win_banner(result: Dictionary, seat_names: Array, human_seat: int, big_blind: int, texts: Dictionary) -> Dictionary:
	var out := {"show": false, "title": "", "sub": "", "extra": "", "secs": 3.0}
	var payouts: Array = Winnings.won(result)      # alleen echte winst: een teruggegeven inzet is geen "side pot"
	var showdown: bool = result.get("showdown", false)
	var winners: Array = []
	for i in payouts.size():
		if payouts[i] > 0:
			winners.append(i)
	if winners.is_empty():
		return out
	var hand_name: String = texts.get(winners[0], "")
	if winners.size() == 1:
		var w: int = winners[0]
		var who: String = _t("You win") if w == human_seat else _t("%s wins") % seat_names[w]
		out["sub"] = hand_name if showdown and hand_name != "" else (_t("Everyone folded") if not showdown else "")
		out["title"] = "%s %s" % [who, ChipStack.format_amount(payouts[w])]
		out["show"] = showdown or w == human_seat or payouts[w] >= big_blind * 10
		# maak winst en netto winst uit elkaar te houden (review VT-009): "wins 25" is de pot, de speler verdient
		# 15 als er 10 van hemzelf in zat; de teruggave van een niet-gecallde inzet staat er los bij.
		var nets := Winnings.net(result)
		if w < nets.size():
			var bits: Array = []
			var nv: int = int(nets[w])
			bits.append(_t("Net %s") % (("+%s" % ChipStack.format_amount(nv)) if nv > 0 else ChipStack.format_amount(nv)))
			var refunds := Winnings.refunds(result)
			if w < refunds.size() and refunds[w] > 0:
				bits.append(_t("%s returned (uncalled bet)") % ChipStack.format_amount(refunds[w]))
			out["extra"] = "  ·  ".join(bits)
		return out
	out["show"] = true
	out["secs"] = 4.2
	# groepeer de potten per winnaarsgroep; de groep met de hoofdpot (potten[0]) staat vooraan
	var groups: Array = []      # [{"seats": [...], "amount": int, "main": bool}]
	var pots: Array = result.get("pots", [])
	for pi in pots.size():
		if pots[pi].get("refund", false):
			continue
		var ws: Array = (pots[pi].get("winners", []) as Array).duplicate()
		ws.sort()
		if ws.is_empty():
			continue
		var hit := false
		for g in groups:
			if g["seats"] == ws:
				g["amount"] += int(pots[pi].get("amount", 0))
				g["main"] = g["main"] or pi == 0
				hit = true
				break
		if not hit:
			groups.append({"seats": ws, "amount": int(pots[pi].get("amount", 0)), "main": pi == 0})
	if groups.is_empty() and showdown:
		# geen potinformatie (LAN-client): winnaars met een verschillende handnaam hebben niet dezelfde pot gedeeld
		var distinct := {}
		for w in winners:
			distinct[texts.get(w, "")] = true
		if distinct.size() > 1:
			var top: int = winners[0]
			for w in winners:
				if payouts[w] > payouts[top]:
					top = w
			for w in winners:
				groups.append({"seats": [w], "amount": payouts[w], "main": w == top})
	var names: Array = []
	var amounts: Array = []
	for w in winners:
		names.append(_t("you") if w == human_seat else seat_names[w])
		amounts.append(ChipStack.format_amount(payouts[w]))
	if groups.size() >= 2:
		var lines: Array = []
		for gi in groups.size():
			var g: Dictionary = groups[gi]
			var gs: Array = g["seats"]
			var gn: Array = []
			for w in gs:
				gn.append(_t("you") if w == human_seat else seat_names[w])
			var line: String
			if gs.size() == 1:
				line = "%s %s" % [(_t("You win") if gs[0] == human_seat else _t("%s wins") % seat_names[gs[0]]), ChipStack.format_amount(g["amount"])]
			else:
				line = "%s %s" % [_t("%s split") % _join_names(gn), ChipStack.format_amount(g["amount"])]
			var hand := _hands_of(gs, gn, texts) if showdown else ""
			lines.append({"line": line, "hand": hand, "main": g["main"]})
		# hoofdpot eerst, daarna de rest op volgorde van de potten (zijpotten)
		lines.sort_custom(func(a, b): return a["main"] and not b["main"])
		out["title"] = lines[0]["line"]
		out["sub"] = lines[0]["hand"]
		var extra: Array = []
		for k in range(1, lines.size()):
			var t: String = lines[k]["line"] + " " + _t("(side pot)")
			if lines[k]["hand"] != "":
				t += "  ·  " + lines[k]["hand"]
			extra.append(t)
		out["extra"] = "\n".join(extra)
		return out
	# echt gedeelde pot
	var same := true
	for a in amounts:
		same = same and a == amounts[0]
	var sub2 := _t("%s get %s each") % [_join_names(names), amounts[0]] if same else "%s: %s" % [_join_names(names), " / ".join(amounts)]
	if showdown:
		var hs := _hands_of(winners, names, texts)
		if hs != "":
			if texts.get(winners[0], "") == hs:
				sub2 += "  ·  " + hs
			else:
				sub2 = hs
	out["title"] = _t("Split pot")
	out["sub"] = sub2[0].to_upper() + sub2.substr(1)
	return out
