extends "case_base.gd"
## Inzetschuif: beginbedrag, doseren, ronde stappen, muiswiel, intypen, pot- en halve-potinzet volgens de pokerregels.

const BetSlider = preload("res://game/bet_slider.gd")

func test_begint_op_halve_pot_en_minstens_het_minimum() -> void:
	# pot 215, nog geen inzet, bb 10, stack 1950: halve pot = 107,5 -> ronde stap
	var a := BetSlider.start_amount(10, 1950, 0, 215, 0, 10)
	assert_true(a >= 100 and a <= 120, "ongeveer halve pot, was %d" % a)
	assert_eq(a % 10, 0, "ronde stap")
	# kleine pot: nooit onder het minimum
	assert_eq(BetSlider.start_amount(20, 1950, 0, 30, 0, 20), 20, "halve pot (15) is minder dan de minimuminzet")
	# na een inzet van 50 (pot 150, bijleggen 50): raise to = 50 + 0,5 * 200 = 150
	assert_eq(BetSlider.start_amount(100, 1950, 50, 150, 50, 10), 150)
	# nooit boven het maximum (korte stack)
	assert_eq(BetSlider.start_amount(10, 60, 0, 400, 0, 10), 60)

func test_pot_en_halve_pot_volgen_de_pokerregels() -> void:
	# geen inzet: pot-grote inzet = de pot, halve pot = de helft
	assert_eq(BetSlider.pot_to(1.0, 0, 215, 0, 10, 1950), 215)
	assert_eq(BetSlider.pot_to(0.5, 0, 215, 0, 10, 1950), 108)
	# tegenstander zet 50 in een pot van 100 (pot nu 150, bijleggen 50): pot-raise = 50 + (150 + 50) = 250
	assert_eq(BetSlider.pot_to(1.0, 50, 150, 50, 100, 1950), 250)
	assert_eq(BetSlider.pot_to(0.5, 50, 150, 50, 100, 1950), 150)
	# raise op een raise: bb-open 20, raise naar 60, jij zit in de big blind (bet 20, bijleggen 40), pot 20+20+60=100... tot 100
	assert_eq(BetSlider.pot_to(1.0, 60, 100, 40, 100, 1980), 60 + (100 + 40))
	# begrensd door minimum en maximum
	assert_eq(BetSlider.pot_to(0.5, 50, 150, 50, 200, 1950), 200, "niet onder de minimale raise")
	assert_eq(BetSlider.pot_to(1.0, 0, 5000, 0, 10, 300), 300, "niet boven al je fiches")

func test_schuif_is_fijn_bij_kleine_bedragen() -> void:
	var lo := 10
	var hi := 1950
	var quarter := BetSlider.amount_for(0.25, lo, hi, 10)
	var half := BetSlider.amount_for(0.5, lo, hi, 10)
	assert_true(quarter < 200, "een kwart van de schuif is nog een kleine inzet, was %d" % quarter)
	assert_true(half < 600, "halverwege de schuif is het nog geen derde van de stack, was %d" % half)
	assert_eq(BetSlider.amount_for(0.0, lo, hi, 10), lo)
	assert_eq(BetSlider.amount_for(1.0, lo, hi, 10), hi, "einde van de schuif is precies al je fiches")
	# monotoon en alleen ronde bedragen (behalve de uiteinden)
	var prev := lo
	for k in range(1, RESOLUTION_STEPS()):
		var a := BetSlider.amount_for(float(k) / RESOLUTION_STEPS(), lo, hi, 10)
		assert_true(a >= prev, "niet dalend")
		if a != hi and a != lo:
			assert_eq(a % BetSlider.nice_step(a, 10), 0, "ronde stap bij %d" % a)
		prev = a

func RESOLUTION_STEPS() -> int:
	return BetSlider.RESOLUTION

func test_schuifstand_en_bedrag_horen_bij_elkaar() -> void:
	for a in [10, 40, 100, 500, 1950]:
		var t := BetSlider.t_for(a, 10, 1950)
		var back := BetSlider.amount_for(t, 10, 1950, 10)
		assert_true(absi(back - a) <= BetSlider.nice_step(a, 10), "%d -> %d" % [a, back])

func test_stappen_zijn_rond() -> void:
	assert_eq(BetSlider.nice_step(15, 10), 5)
	assert_eq(BetSlider.nice_step(100, 10), 10)
	assert_eq(BetSlider.nice_step(500, 10), 50)
	assert_eq(BetSlider.nice_step(5000, 10), 100)

func test_muiswiel_per_big_blind() -> void:
	assert_eq(BetSlider.wheel(100, 1, 10, 10, 1950), 110)
	assert_eq(BetSlider.wheel(107, 1, 10, 10, 1950), 110, "eerst naar het eerstvolgende veelvoud")
	assert_eq(BetSlider.wheel(110, -1, 10, 10, 1950), 100)
	assert_eq(BetSlider.wheel(113, -1, 10, 10, 1950), 110)
	assert_eq(BetSlider.wheel(10, -1, 10, 10, 1950), 10, "niet onder het minimum")
	assert_eq(BetSlider.wheel(1950, 1, 10, 10, 1950), 1950, "niet boven het maximum")

func test_bedrag_intypen() -> void:
	assert_eq(BetSlider.parse_text("250", 10, 1950), 250)
	assert_eq(BetSlider.parse_text("1,250", 10, 1950), 1250)
	assert_eq(BetSlider.parse_text(" 80 chips", 10, 1950), 80)
	assert_eq(BetSlider.parse_text("5", 10, 1950), 10, "onder het minimum: het minimum")
	assert_eq(BetSlider.parse_text("999999", 10, 1950), 1950, "boven je stack: al je fiches")
	assert_eq(BetSlider.parse_text("abc", 10, 1950), -1, "geen getal")
	assert_eq(BetSlider.parse_text("98765432109876543210", 10, 1950), 1950)
