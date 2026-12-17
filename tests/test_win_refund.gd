extends "case_base.gd"
## Een niet-gecallde inzet die terugkomt is geen winst; handnamen met kicker; bovenaanzicht bij elke showdown.

const Card = preload("res://core/card.gd")
const Hand = preload("res://core/poker_hand.gd")
const Seat = preload("res://core/seat.gd")
const Winnings = preload("res://core/winnings.gd")
const HN = preload("res://core/hand_names.gd")
const HudText = preload("res://game/hud_text.gd")
const LogText = preload("res://game/log_text.gd")
const WinChips = preload("res://game/win_chips.gd")
const Protocol = preload("res://net/protocol.gd")

func _hand(stacks: Array, button: int, holes: Array, board: String):
	var seats: Array = []
	for i in stacks.size():
		seats.append(Seat.new(i, "S%d" % i, stacks[i]))
	var r := RandomNumberGenerator.new()
	r.seed = 1
	var h := Hand.new(seats, button, 5, 10, r)
	var hd := {}
	for i in holes.size():
		hd[i] = Card.parse(holes[i])
	assert_true(h.start({"holes": hd, "board": Card.parse(board)}), "start")
	return h

# ---------------------------------------------------------------- 1. teruggave is geen winst

func test_teruggegeven_inzet_is_geen_winst() -> void:
	# AA (100) wint de hoofdpot tegen KK (300); KK krijgt 200 terug: dat is geen winst
	var h = _hand([100, 300], 1, ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c")
	assert_eq(h.current, 1)
	assert_true(h.act(1, "allin"))
	assert_true(h.act(0, "call"))
	assert_true(h.is_over())
	var res: Dictionary = h.result
	assert_eq(res["payouts"], [200, 200], "stacks kloppen: 200 voor de winnaar, 200 terug")
	assert_eq(res["refunds"], [0, 200], "KK krijgt zijn niet-gecallde 200 terug")
	assert_eq(res["won"], [200, 0], "alleen AA won")
	assert_eq(res["winners"], [0], "KK is geen winnaar")
	assert_eq(Winnings.winners(res), [0])
	assert_true(res["pots"][1].get("refund", false), "de pot met een gerechtigde is een teruggave")
	assert_true(not res["pots"][0].get("refund", false))
	assert_eq(h.seats[0].stack, 200)
	assert_eq(h.seats[1].stack, 200)

func test_drie_potten_met_teruggave() -> void:
	var h = _hand([100, 300, 500], 0, ["As Ah", "Ks Kh", "Qs Qh"], "2c 7d 9h Js 3c")
	assert_true(h.act(0, "allin"))
	assert_true(h.act(1, "allin"))
	assert_true(h.act(2, "allin"))
	var res: Dictionary = h.result
	assert_eq(res["payouts"], [300, 400, 200])
	assert_eq(res["refunds"], [0, 0, 200])
	assert_eq(res["won"], [300, 400, 0])
	assert_eq(res["winners"], [0, 1])

func test_zonder_teruggave_blijft_alles_winst() -> void:
	var h = _hand([100, 100], 1, ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c")
	assert_true(h.act(1, "allin"))
	assert_true(h.act(0, "call"))
	assert_eq(h.result["refunds"], [0, 0])
	assert_eq(h.result["won"], h.result["payouts"])

func test_banner_noemt_de_teruggave_niet_als_winst() -> void:
	var h = _hand([100, 300], 1, ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c")
	h.act(1, "allin")
	h.act(0, "call")
	var bn := HudText.win_banner(h.result, ["S0", "S1"], 5, 10, {0: "Pair of Aces", 1: "Pair of Kings"})
	assert_true(bn["show"])
	assert_eq(bn["title"], "S0 wins 200", "alleen de winnaar, met de echte winst")
	assert_eq(bn["sub"], "Pair of Aces")
	assert_true(not bn["extra"].contains("side pot"), "geen 'side pot' voor de teruggave")
	assert_true(bn["extra"].contains("Net +100"), "wel de netto winst van de winnaar: " + bn["extra"])

func test_banner_meerdere_winnaars_slaat_teruggave_over() -> void:
	var h = _hand([100, 300, 500], 0, ["As Ah", "Ks Kh", "Qs Qh"], "2c 7d 9h Js 3c")
	h.act(0, "allin")
	h.act(1, "allin")
	h.act(2, "allin")
	var bn := HudText.win_banner(h.result, ["S0", "S1", "S2"], 5, 10, {0: "Pair of Aces"})
	var all: String = str(bn["title"]) + str(bn["sub"]) + str(bn["extra"])
	assert_true(not all.contains("S2"), "de speler met de teruggave staat er niet in: " + all)

func test_netto_bij_winst_banner() -> void:
	# review VT-009: "You win 25" is de pot; de speler legde zelf 30 in (10 blind + 20 raise), krijgt 20 terug en
	# verdient netto 15. Het banner noemt beide, zodat winst en netto niet te verwarren zijn.
	var h = _hand([1000, 1000, 1000], 0, [], "")
	assert_true(h.act(0, "raise", 30))
	assert_true(h.act(1, "fold"))
	assert_true(h.act(2, "fold"))
	var res: Dictionary = h.result
	assert_eq(res["payouts"], [45, 0, 0])
	assert_eq(res["won"], [25, 0, 0])
	assert_eq(res["net"], [15, -5, -10], "netto per stoel telt op tot nul")
	assert_eq(Winnings.net(res), [15, -5, -10])
	assert_eq(Winnings.net({"payouts": [45, 0, 0]}), [], "LAN-client zonder net-veld: leeg, geen gok")
	var sum := 0
	for v in res["net"]:
		sum += int(v)
	assert_eq(sum, 0, "de som van de nettobedragen over alle stoelen is nul")
	var bn := HudText.win_banner(res, ["You", "Casper", "Victor"], 0, 10, {})
	assert_eq(bn["title"], "You win 25")
	assert_eq(bn["sub"], "Everyone folded")
	assert_true(bn["extra"].contains("Net +15"), "netto winst staat er: " + bn["extra"])
	assert_true(bn["extra"].contains("20 returned (uncalled bet)"), "teruggave staat er los bij: " + bn["extra"])

func test_netto_alleen_bij_winst() -> void:
	# iedereen legt hetzelfde in, geen teruggave: winnaar +20, verliezers elk -10; som nul
	var h = _hand([1000, 1000, 1000], 0, ["As Ah", "Ks Kh", "Qs Qh"], "2c 7d 9h Js 3c")
	var guard := 0
	while not h.is_over() and guard < 40:
		guard += 1
		var lg: Dictionary = h.legal_actions(h.current)
		assert_true(h.act(h.current, "check" if lg["can_check"] else "call"))
	assert_true(h.is_over())
	var res: Dictionary = h.result
	assert_eq(res["refunds"], [0, 0, 0], "geen teruggave")
	assert_eq(Winnings.net(res), [20, -10, -10], "netto per stoel")
	var bn := HudText.win_banner(res, ["You", "Casper", "Victor"], 99, 10, {})
	assert_true(bn["extra"].contains("Net +20"), "netto staat er: " + bn["extra"])
	assert_true(not bn["extra"].contains("returned"), "geen teruggave-regel")

func test_winst_aandacht_vaste_regel() -> void:
	# review VT-010: elke winnaar krijgt hetzelfde "wins X"-plaatje op zijn stoel; de grote banner is er volgens een
	# vaste regel (showdown, eigen winst of een pot van minstens 10 big blinds), niet willekeurig.
	var names := ["You", "Casper", "Victor"]
	var small := {"payouts": [0, 0, 15], "refunds": [0, 0, 5], "won": [0, 0, 10], "showdown": false,
		"pots": [{"amount": 15, "winners": [2], "refund": true}, {"amount": 5, "winners": [2], "refund": true}]}
	assert_true(not HudText.win_banner(small, names, 0, 10, {})["show"], "alleen blinds van een ander: geen centrale banner")
	var big := {"payouts": [0, 0, 115], "refunds": [0, 0, 0], "won": [0, 0, 115], "showdown": false,
		"pots": [{"amount": 115, "winners": [2]}]}
	var b := HudText.win_banner(big, names, 0, 10, {})
	assert_true(b["show"], "pot vanaf 10 BB: wel banner")
	assert_eq(b["title"], "Victor wins 115")
	var sd := {"payouts": [0, 0, 10], "refunds": [0, 0, 0], "won": [0, 0, 10], "showdown": true,
		"pots": [{"amount": 10, "winners": [2]}]}
	assert_true(HudText.win_banner(sd, names, 0, 10, {})["show"], "showdown altijd een banner")

func test_win_chips_stromen_met_teruggave() -> void:
	var h = _hand([100, 300], 1, ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c")
	h.act(1, "allin")
	h.act(0, "call")
	var list := WinChips.streams(h.result)
	assert_eq(list.size(), 2)
	# de teruggave (hoogste pot) gaat eerst, rustig; de winst erna
	assert_eq(list[0]["seat"], 1)
	assert_true(list[0]["refund"])
	assert_eq(list[0]["wave"], 0)
	assert_eq(list[1]["seat"], 0)
	assert_true(not list[1]["refund"])
	assert_eq(list[1]["wave"], 1)

func test_win_chips_stromen_zonder_potten_lan_client() -> void:
	# een LAN-client kent de potten niet, wel payouts en refunds
	var list := WinChips.streams({"payouts": [200, 200], "refunds": [0, 200]})
	assert_eq(list.size(), 2)
	assert_eq(list[0]["seat"], 1)
	assert_true(list[0]["refund"])
	assert_eq(list[1]["seat"], 0)
	assert_eq(list[1]["amount"], 200)
	# een oude host stuurt geen refunds: alles blijft winst (zoals vroeger)
	var old := WinChips.streams({"payouts": [200, 200]})
	assert_eq(old.size(), 2)
	assert_true(not old[0]["refund"])

func test_protocol_refund_optioneel_oude_en_nieuwe_versie() -> void:
	var base := {"t": "result", "payouts": [200, 200], "stacks": [200, 200], "board": [1, 2, 3, 4, 5], "showdown": true, "desc": ["a", "b"]}
	var oud := Protocol.validate(base, true)
	assert_true(not oud.is_empty(), "een bericht van een oude host (zonder refund) is geldig")
	assert_true(not oud.has("refund"))
	var nieuw_msg: Dictionary = base.duplicate()
	nieuw_msg["refund"] = [0, 200]
	var nieuw := Protocol.validate(nieuw_msg, true)
	assert_eq(nieuw.get("refund"), [0, 200], "refund komt door de validatie")
	# te lange of foute refund-lijst: het hele bericht wordt geweigerd, net als elk ander fout veld
	nieuw_msg["refund"] = [0, 1, 2, 3, 4, 5, 6]
	assert_true(Protocol.validate(nieuw_msg, true).is_empty())

# ---------------------------------------------------------------- 3. kickers in de handnaam

func _group(a: String, b: String, board: String) -> Dictionary:
	return HN.describe_group({0: Card.parse(a), 1: Card.parse(b)}, Card.parse(board))

func test_kicker_bij_paar() -> void:
	var g := _group("Ah 3c", "Kh 3d", "7h 7d 2c 9s 4d")
	assert_eq(g[0], "Pair of Sevens, Ace kicker")
	assert_eq(g[1], "Pair of Sevens, King kicker")

func test_kicker_tweede_en_derde_kicker_beslist() -> void:
	var g := _group("Ah Qd", "Ac Js", "Kh 7d 7c 3s 2d")
	assert_eq(g[0], "Pair of Sevens, Ace, King and Queen kickers")
	assert_eq(g[1], "Pair of Sevens, Ace, King and Jack kickers")
	var g2 := _group("Ah 9d", "Ac 8s", "Kh 7d 7c 3s 2d")
	assert_eq(g2[0], "Pair of Sevens, Ace, King and Nine kickers")
	assert_eq(g2[1], "Pair of Sevens, Ace, King and Eight kickers")

func test_kicker_alle_handsoorten() -> void:
	var hc := _group("Ah 7d", "Ac 6d", "2c 5d 9h Jc 3s")
	assert_eq(hc[0], "High Card, Ace, Jack, Nine and Seven kickers")
	var tp := _group("Kc 3d", "Qc 3h", "Ah Ad 9c 9s 2d")
	assert_eq(tp[0], "Two Pair, Aces and Nines, King kicker")
	assert_eq(tp[1], "Two Pair, Aces and Nines, Queen kicker")
	var tr := _group("Ah Kd", "Ac Qd", "7h 7d 7c 2s 3d")
	assert_eq(tr[0], "Three of a Kind, Sevens, Ace and King kickers")
	assert_eq(tr[1], "Three of a Kind, Sevens, Ace and Queen kickers")
	var qd := _group("Ah Kd", "Kc Qd", "7h 7d 7c 7s 3d")
	assert_eq(qd[0], "Four of a Kind, Sevens, Ace kicker")
	assert_eq(qd[1], "Four of a Kind, Sevens, King kicker")
	var fl := _group("7h 6h", "8h 4h", "Ah Kh 9h 2c 3d")
	assert_eq(fl[0], "Flush in Hearts, Ace high, King, Nine and Seven kickers")
	assert_eq(fl[1], "Flush in Hearts, Ace high, King, Nine and Eight kickers")

func test_geen_kicker_zonder_beslissend_verschil() -> void:
	# andere handnaam: geen kicker
	var g := _group("Ah Ad", "Kh Kd", "7h 8d 2c 9s 4d")
	assert_eq(g[0], "Pair of Aces")
	assert_eq(g[1], "Pair of Kings")
	# echte split (zelfde vijf kaarten): de naam blijft gewoon
	var s := _group("Ah 3c", "Ad 3d", "Kh Kd Qc Js 2d")
	assert_eq(s[0], "Pair of Kings", "split: geen kicker")
	assert_eq(s[0], s[1])

func test_kicker_alleen_voor_de_handen_met_dezelfde_naam() -> void:
	# drie handen: twee met "Pair of Sevens", een met twee paar. Alleen bij een zijpot beslist de kicker daar nog iets.
	var holes := {0: Card.parse("Ah 3c"), 1: Card.parse("Kh 3d"), 2: Card.parse("9c 4h")}
	var kaal := HN.describe_group(holes, Card.parse("7h 7d 2c 9s 4d"))
	assert_eq(kaal[0], "Pair of Sevens", "de beste hand wint toch al: geen kicker")
	assert_eq(kaal[1], "Pair of Sevens")
	var g := HN.describe_group(holes, Card.parse("7h 7d 2c 9s 4d"), true)
	assert_eq(g[0], "Pair of Sevens, Ace kicker")
	assert_eq(g[1], "Pair of Sevens, King kicker")
	assert_eq(g[2], "Two Pair, Nines and Sevens")

func test_tijdens_de_runout_geen_kickers() -> void:
	var Runout = load("res://core/runout.gd")
	var holes := {0: Card.parse("Ah 3c"), 1: Card.parse("Ad 4s")}
	assert_eq(Runout.names(holes, Card.parse("Kh Qd Tc"))[0], "High Card, Ace")
	assert_eq(Runout.names(holes, Card.parse("Kh Qd Tc 7s"))[1], "High Card, Ace")
	assert_eq(Runout.names(holes, [])[0], "")

func test_zonder_gegroepeerde_kickers_blijft_describe_hetzelfde() -> void:
	assert_eq(HN.describe(Card.parse("Ah 3c 7h 7d 2c 9s 4d")), "Pair of Sevens")

func test_teruggave_is_een_eigen_soort_logregel() -> void:
	# de HUD houdt de regel vast tot de fiches terug zijn, en kleurt hem niet als winst
	for t in [LogText.returned("Casper", false, 625), LogText.returned("Casper", true, 625)]:
		assert_eq(HudText.classify(t), "returned", t)

# ---------------------------------------------------------------- iedereen past: de eigen niet-gecallde inzet is geen winst

func test_allin_iedereen_past_teruggave_apart() -> void:
	var h = _hand([100, 2000], 1, ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c")
	assert_eq(h.current, 1)
	assert_true(h.act(1, "allin"))
	assert_true(h.act(0, "fold"))
	assert_true(h.is_over())
	var res: Dictionary = h.result
	assert_eq(res["payouts"], [0, 2010], "totale uitbetaling ongewijzigd (pot 2010)")
	assert_eq(res["refunds"], [0, 1990], "wat tegenstander (10) niet gecalld heeft komt terug")
	assert_eq(res["won"], [0, 20], "echte pot: 10 + 10")
	assert_eq(res["winners"], [1])
	assert_eq(h.seats[1].stack, 2010)
	assert_eq(h.seats[0].stack, 90)

func test_alleen_blinds_walk_voor_de_big_blind() -> void:
	var h = _hand([1000, 1000, 1000], 0, [], "")
	# knop 0, SB 1, BB 2; stoel 0 past, SB past: de BB wint de SB, zijn eigen overschot (5) komt terug
	assert_true(h.act(0, "fold"))
	assert_true(h.act(1, "fold"))
	assert_true(h.is_over())
	var res: Dictionary = h.result
	assert_eq(res["payouts"], [0, 0, 15])
	assert_eq(res["refunds"], [0, 0, 5])
	assert_eq(res["won"], [0, 0, 10])
	assert_eq(h.seats[2].stack, 1005, "stacks als altijd: +5")

func test_raise_waarop_iedereen_past() -> void:
	var h = _hand([1000, 1000, 1000], 0, [], "")
	assert_true(h.act(0, "raise", 30))
	assert_true(h.act(1, "fold"))
	assert_true(h.act(2, "fold"))
	var res: Dictionary = h.result
	assert_eq(res["payouts"], [45, 0, 0])
	assert_eq(res["refunds"], [20, 0, 0], "de raise boven de big blind (30 - 10) komt terug")
	assert_eq(res["won"], [25, 0, 0])
	assert_eq(h.seats[0].stack, 1015)

func test_hud_banner_na_allin_en_fold() -> void:
	var h = _hand([100, 2000], 1, ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c")
	h.act(1, "allin")
	h.act(0, "fold")
	var bn := HudText.win_banner(h.result, ["S0", "S1"], 1, 10, {})
	assert_eq(bn["title"], "You win 20")
	assert_eq(bn["sub"], "Everyone folded")

func test_win_chips_stromen_na_fold() -> void:
	var h = _hand([100, 2000], 1, ["As Ah", "Ks Kh"], "2c 7d 9h Js 3c")
	h.act(1, "allin")
	h.act(0, "fold")
	var list := WinChips.streams(h.result)
	assert_eq(list.size(), 2)
	assert_true(list[0]["refund"])
	assert_eq(list[0]["amount"], 1990)
	assert_true(not list[1]["refund"])
	assert_eq(list[1]["amount"], 20)
	assert_gt(list[1]["wave"], list[0]["wave"])
