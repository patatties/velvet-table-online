extends "case_base.gd"
## HUD-teksten: raise-knop ("Raise to 1,234" / "Bet 40" / "All-in"), actielog-kleuren en kaartsymbolen, handsterkte-hint.

const HudText = preload("res://game/hud_text.gd")
const HandHint = preload("res://game/hand_hint.gd")
const LogText = preload("res://game/log_text.gd")
const Card = preload("res://core/card.gd")

func test_raise_label() -> void:
	assert_eq(HudText.raise_text("bet", 40, 1000), "Bet 40", "geen inzet: Bet")
	assert_eq(HudText.raise_text("raise", 1234, 5000), "Raise to 1,234", "één term: Raise to, met duizendtallen")
	assert_eq(HudText.raise_text("raise", 5000, 5000), "All-in 5,000")
	assert_eq(HudText.raise_text("bet", 900, 900), "All-in 900")
	assert_true(not HudText.raise_text("raise", 80, 1000).contains("–") and not HudText.raise_text("raise", 80, 1000).contains(" - "), "geen streepje")
	assert_eq(HudText.raise_parts("raise", 80, 1000), ["Raise to", "80"])

func test_call_label() -> void:
	assert_eq(HudText.call_parts({"can_check": true}), ["Check", ""])
	assert_eq(HudText.call_parts({"can_check": false, "call_amount": 2500}), ["Call", "2,500"])

func test_log_soorten() -> void:
	assert_eq(HudText.classify(LogText.action("fold", "Malik", false, 0, 0)), "fold")
	assert_eq(HudText.classify(LogText.action("fold", "", true, 0, 0)), "fold")
	assert_eq(HudText.classify(LogText.action("raise", "Malik", false, 60, 80)), "raise")
	assert_eq(HudText.classify(LogText.action("call", "Ana Lucia", false, 40, 40)), "call")
	assert_eq(HudText.classify(LogText.action("check", "Ana", false, 0, 0)), "check")
	assert_eq(HudText.classify(LogText.action("allin", "Ana", false, 900, 900)), "allin")
	assert_eq(HudText.classify(LogText.action("post_bb", "Ana", false, 10, 10)), "blind")
	assert_eq(HudText.classify(LogText.wins("Ana", false, 300, "Pair of Aces")), "win")
	assert_eq(HudText.classify(LogText.wins("", true, 300, "")), "win")
	assert_eq(HudText.classify(LogText.shows("Ana", false, "Ah Kd", "Pair of Aces")), "show")
	assert_eq(HudText.classify("Flop: Ah Kd 7c"), "board")
	assert_eq(HudText.classify("--- Hand 3, button: Ana ---"), "header")
	assert_eq(HudText.classify("Hester: good luck"), "chat")

func test_kaartsymbolen() -> void:
	var s := HudText.card_symbols("Flop: Ah Td 7s")
	assert_true(s.contains("A♥") and s.contains("10♦") and s.contains("7♠"), s)
	assert_true(s.contains("#" + HudText.RED_SUIT), "rood voor harten/ruiten")
	assert_eq(HudText.card_symbols("Ahmed calls 40"), "Ahmed calls 40", "namen blijven heel")
	var bb := HudText.log_bbcode("Bob [x] folds")
	assert_true(bb.contains("[lb]x]"), "blokhaken uit chat worden geen BBCode")

func _c(t: String) -> Array:
	return Card.parse(t)

func test_handhint() -> void:
	assert_eq(HandHint.describe(_c("As Ad"), []), ["Pocket Aces", ""])
	assert_eq(HandHint.describe(_c("Ks Qs"), []), ["King-Queen suited", ""])
	assert_eq(HandHint.describe(_c("Ks 7d"), [])[0], "King-Seven offsuit")
	assert_eq(HandHint.describe(_c("As 7d"), _c("Ah 7c 2s"))[0], "Two Pair, Aces and Sevens")
	assert_eq(HandHint.describe(_c("Ah 7h"), _c("Kh 2h 9c")), ["High Card, Ace", "Flush Draw"])
	assert_eq(HandHint.describe(_c("8s 9d"), _c("Th Jc 2s"))[1], "Open-Ended Straight Draw")
	assert_eq(HandHint.describe(_c("8s 9d"), _c("Jh Qc 2s"))[1], "Gutshot Straight Draw")
	assert_eq(HandHint.describe(_c("8s 9d"), _c("Jh Qc 2s 4h 3d"))[1], "", "river: geen draw meer")
	assert_eq(HandHint.describe(_c("2c 3d"), _c("9h Tc Jd Qs"))[1], "", "straatdraw alleen op het bord telt niet")
	assert_eq(HandHint.describe([-1, -1], []), ["", ""])

const NAMES := ["You", "Casper", "Charlotte", "Dolores", "Victor", "Isa"]

func test_banner_zijpot_is_geen_split_pot() -> void:
	var res := {"payouts": [0, 91, 3048, 0, 0, 0], "showdown": true,
		"pots": [{"amount": 3048, "winners": [2]}, {"amount": 91, "winners": [1]}]}
	var b := HudText.win_banner(res, NAMES, 0, 20, {1: "Pair of Jacks", 2: "Flush"})
	assert_true(b["show"], "banner wordt getoond")
	assert_eq(b["title"], "Charlotte wins 3,048", "titel is de hoofdpot")
	assert_eq(b["sub"], "Flush", "handnaam van de hoofdpot")
	assert_eq(b["extra"], "Casper wins 91 (side pot)  ·  Pair of Jacks", "zijpot op een eigen regel")
	assert_true(b["title"] != "Split pot", "geen Split pot")

func test_banner_echte_split_pot() -> void:
	var res := {"payouts": [0, 300, 300, 0, 0, 0], "showdown": true, "pots": [{"amount": 600, "winners": [1, 2]}]}
	var b := HudText.win_banner(res, NAMES, 0, 20, {1: "Straight", 2: "Straight"})
	assert_eq(b["title"], "Split pot")
	assert_true(b["sub"].contains("Straight"), "handnaam in de subregel")
	assert_eq(b["extra"], "")

func test_banner_zonder_potinfo_en_verschillende_handen() -> void:
	var res := {"payouts": [0, 91, 3048, 0, 0, 0], "showdown": true}
	var b := HudText.win_banner(res, NAMES, 0, 20, {1: "Pair of Jacks", 2: "Flush"})
	assert_eq(b["title"], "Charlotte wins 3,048", "LAN-client: grootste uitbetaling is de titel")
	assert_true(b["extra"].contains("Casper wins 91"))
