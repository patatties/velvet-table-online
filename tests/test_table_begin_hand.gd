extends "case_base.gd"

const Table = preload("res://core/poker_table.gd")

func _table() -> Object:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var t := Table.new(rng, 5, 10)
	for i in 3:
		t.add_seat("S%d" % i, 500)
	return t

func test_begin_hand_start_een_hand_zonder_af_te_spelen() -> void:
	var t = _table()
	var h = t.begin_hand()
	assert_true(h != null)
	assert_true(not h.is_over())
	assert_eq(t.hand_number, 1)
	assert_eq(h.pot_total(), 15, "blinds staan in de pot")
	assert_true(h.current >= 0)
	assert_true(t.last_hand == h)

func test_begin_hand_en_stap_voor_stap_spelen_behoudt_chips() -> void:
	var t = _table()
	var total: int = t.total_chips()
	for n in 5:
		var h = t.begin_hand()
		assert_true(h != null)
		while not h.is_over():
			var lg: Dictionary = h.legal_actions(h.current)
			h.act(h.current, "check" if lg["can_check"] else "call")
		assert_eq(t.total_chips(), total)

func test_begin_hand_geeft_null_met_minder_dan_twee_spelers() -> void:
	var rng := RandomNumberGenerator.new()
	var t := Table.new(rng)
	t.add_seat("A", 100)
	t.add_seat("B", 0)
	assert_true(t.begin_hand() == null)
