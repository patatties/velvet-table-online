extends "case_base.gd"
## Voor-acties (Check/Fold, Check, Call any, Fold to any bet): keuze, vervallen en de actie bij de beurt.

const PreAction = preload("res://game/pre_action.gd")

func _lg(to_call: int) -> Dictionary:
	return {"to_call": to_call, "call_amount": to_call, "can_check": to_call == 0, "can_call": to_call > 0,
		"can_raise": true, "kind": "raise" if to_call > 0 else "bet", "min_raise_to": 20, "max_raise_to": 1000}

func test_check_fold() -> void:
	var p := PreAction.new()
	p.toggle(PreAction.CHECK_FOLD)
	assert_eq(p.decide(_lg(0)), {"action": "check"})
	assert_eq(p.decide(_lg(40)), {"action": "fold"})
	assert_true(not p.on_bet_changed(40), "check/fold blijft staan bij een inzet")
	p.after_turn()
	assert_eq(p.mode, PreAction.NONE, "eenmalig")

func test_check_vervalt_bij_inzet() -> void:
	var p := PreAction.new()
	p.toggle(PreAction.CHECK)
	assert_true(not p.on_bet_changed(0))
	assert_eq(p.decide(_lg(0)), {"action": "check"})
	assert_true(p.on_bet_changed(30), "check vervalt zodra er een inzet bijkomt")
	assert_eq(p.mode, PreAction.NONE)
	assert_eq(p.decide(_lg(30)), {}, "zonder keuze beslist de speler zelf")
	assert_eq(PreAction.resolve(PreAction.CHECK, _lg(30)), {}, "check kan niet: niets automatisch doen")

func test_call_any() -> void:
	var p := PreAction.new()
	p.toggle(PreAction.CALL_ANY)
	assert_true(not p.on_bet_changed(200), "call any blijft staan na een raise")
	assert_eq(p.decide(_lg(200)), {"action": "call"})
	assert_eq(p.decide(_lg(0)), {"action": "check"})
	p.after_turn()
	assert_eq(p.mode, PreAction.NONE)

func test_fold_to_any_bet_blijft_de_hele_hand() -> void:
	var p := PreAction.new()
	p.toggle(PreAction.FOLD_ANY)
	assert_eq(p.decide(_lg(0)), {"action": "check"}, "gratis checken")
	p.after_turn()
	assert_eq(p.mode, PreAction.FOLD_ANY, "blijft staan na een gratis check")
	assert_eq(p.decide(_lg(10)), {"action": "fold"})
	p.new_hand()
	assert_eq(p.mode, PreAction.NONE, "nieuwe hand: alles uit")

func test_toggle_uit_en_wisselen() -> void:
	var p := PreAction.new()
	p.toggle(PreAction.CALL_ANY)
	p.toggle(PreAction.CALL_ANY)
	assert_eq(p.mode, PreAction.NONE, "nogmaals klikken zet hem uit")
	p.toggle(PreAction.CHECK)
	p.toggle(PreAction.CHECK_FOLD)
	assert_eq(p.mode, PreAction.CHECK_FOLD, "één keuze tegelijk")
	assert_eq(p.decide({}), {}, "geen legale acties bekend: niets doen")

## De gekozen actie is altijd legaal volgens dezelfde regels als de controllers (_legal).
func test_actie_altijd_legaal() -> void:
	for m in [PreAction.CHECK_FOLD, PreAction.CHECK, PreAction.CALL_ANY, PreAction.FOLD_ANY]:
		for tc in [0, 10, 500]:
			var lg := _lg(tc)
			var c := PreAction.resolve(m, lg)
			if c.is_empty():
				assert_true(true)
				continue
			var ok: bool = c["action"] == "fold" or (c["action"] == "check" and lg["can_check"]) or (c["action"] == "call" and lg["can_call"])
			assert_true(ok, "modus %d, to_call %d: %s" % [m, tc, str(c)])

func test_hud_demo_loopt_nooit_uit() -> void:
	# --hud-demo: preflop altijd callen/checken, ook als de voor-actie al vervallen is (geen tijdsoverschrijding)
	assert_eq(PreAction.demo_auto(_lg(40), 0, true, ""), {"action": "call"})
	assert_eq(PreAction.demo_auto(_lg(0), 0, true, "human"), {"action": "check"})
	# na de flop: check/fold, behalve als het actiepaneel van de mens gefotografeerd wordt
	assert_eq(PreAction.demo_auto(_lg(0), 3, true, ""), {"action": "check"})
	assert_eq(PreAction.demo_auto(_lg(60), 4, true, ""), {"action": "fold"})
	assert_eq(PreAction.demo_auto(_lg(60), 3, true, "human"), {})
	assert_eq(PreAction.demo_auto(_lg(40), 0, false, ""), {}, "buiten de demo nooit automatisch")
