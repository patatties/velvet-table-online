extends "case_base.gd"
## De kreet "X is all-in" staat bij wie het zegt, niet aan de andere kant van de tafel, en niet over een plaatje.

const Moment = preload("res://game/allin_moment.gd")

func test_bij_de_speler_zelf() -> void:
	var vp := Vector2(1280, 720)
	var sz := Vector2(120, 70)
	assert_true(absf(Moment.pick_x(vp, sz, 960.0, []) - 900.0) < 1.0, "vrij: recht boven de speler")
	var plate := Rect2(910, 80, 100, 70)
	var x := Moment.pick_x(vp, sz, 960.0, [plate])
	assert_true(not Rect2(x, 80, 120, 70).intersects(plate), "niet over het plaatje")
	assert_true(absf(x + 60.0 - 960.0) < 180.0, "wel vlak ernaast")
	assert_true(Moment.pick_x(vp, sz, 1300.0, []) + 120.0 <= 1256.0, "binnen het beeld")
	assert_true(Moment.pick_x(vp, sz, -50.0, []) >= 24.0)
