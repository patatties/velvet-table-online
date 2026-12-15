extends "case_base.gd"
## Korte ongevoeligheid na een actie of wissel van paneel: een dubbelklik zet nooit een voor-actie die geld kost.

const InputGuard = preload("res://game/input_guard.gd")

func test_na_een_actie_is_alles_even_geblokkeerd() -> void:
	var g := InputGuard.new()
	assert_true(not g.blocked(1000), "voor de eerste actie niet geblokkeerd")
	g.arm(1000)
	assert_true(g.blocked(1000))
	assert_true(g.blocked(1000 + InputGuard.DEFAULT_MS - 1))
	assert_true(not g.blocked(1000 + InputGuard.DEFAULT_MS), "daarna weer vrij")

func test_dubbelklik_op_bet_zet_geen_call_any() -> void:
	# klik 1 op Bet (actie), 150 ms later staat Call any onder de muis: tweede klik wordt genegeerd; een bewuste klik later telt
	var g := InputGuard.new()
	g.arm(5000)                               # klik 1: _on_raise
	g.arm(5010)                               # het paneel wisselt (voor-acties verschijnen)
	var second_click_ms := 5150
	assert_true(g.blocked(second_click_ms), "tweede klik (dubbelklik) telt niet")
	assert_true(not g.blocked(5010 + InputGuard.DEFAULT_MS + 50), "een bewuste klik na een tel wel")

func test_langere_blokkade_blijft_staan() -> void:
	var g := InputGuard.new()
	g.arm(0, 1000)
	g.arm(100, 200)
	assert_true(g.blocked(900), "een korte nieuwe blokkade verkort de lopende niet")
