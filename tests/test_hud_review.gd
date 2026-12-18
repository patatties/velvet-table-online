extends "case_base.gd"
## Review HUD (VT-014 t/m VT-028): focusring om plaatje+actiepil, beurttekst i.p.v. vorige actie,
## ingeklapte gevouwen plaatjes en de sociale instelling (VT-138).

const NamePlates = preload("res://game/name_plates.gd")
const Settings = preload("res://game/settings.gd")

class FakeCtrl:
	var disp_bet: Array = [10, 90, 0]

class FakeView:
	var ctrl = FakeCtrl.new()

func test_focusring_omvat_plaatje_en_actiepil() -> void:
	var sz := Vector2(104, 51)
	var pill := Vector2(120, 24)
	var rr := NamePlates.ring_rect(sz, pill, true)
	# het hele plaatje en de pil eronder vallen binnen de ring, met marge voor de gloed
	assert_true(rr.encloses(Rect2(Vector2.ZERO, sz)), "plaatje binnen de ring")
	var pill_rect := Rect2(Vector2(0.0, sz.y - 3.0), pill)
	assert_true(rr.encloses(pill_rect), "actiepil binnen de ring: %s vs %s" % [str(rr), str(pill_rect)])
	assert_true(rr.position.x <= -4.0 and rr.position.y <= -4.0, "marge rondom")
	# zonder pil: alleen het plaatje
	var no_pill := NamePlates.ring_rect(sz, pill, false)
	assert_true(no_pill.encloses(Rect2(Vector2.ZERO, sz)))
	assert_true(no_pill.size.y < rr.size.y, "zonder pil is de ring lager")

func test_beurttekst_vervangt_vorige_actie() -> void:
	var plates = NamePlates.new()
	plates.view = FakeView.new()
	assert_eq(plates._turn_text(0), "To call 80", "eigen inzet 10, hoogste 90: bijleggen 80")
	assert_eq(plates._turn_text(1), "To act", "hoogste inzet zelf: gratis checken, dus 'To act'")
	plates.free()

func test_gevouwen_plaatje_is_compact_maar_leesbaar() -> void:
	var plates = NamePlates.new()
	var root := Control.new()
	Engine.get_main_loop().root.add_child(root)
	var p: Dictionary = plates._make_plate(root)
	plates.plates.append(p)
	plates.refresh(0, "Kenji", "945", "Fold", "folded", true, "fold", "", "", 945)
	assert_eq(p["fade_to"], NamePlates.FOLD_DIM, "duidelijk gedimd")
	assert_eq(p["panel"].custom_minimum_size.x, 0.0, "smalle naamstrook")
	assert_true(p["name"].get_theme_font_size("font_size") <= 13, "kleine naam")
	assert_true(p["stack"].get_theme_font_size("font_size") <= 11, "klein saldo")
	assert_eq(p["stack"].text, "945", "saldo blijft afleesbaar")
	assert_eq(p["act"].text, "Fold", "klein fold-label")
	assert_true(p["act"].get_theme_font_size("font_size") <= 11)
	assert_true(not p["pill"].visible, "gevouwen: geen los Fold-label op het vilt (A8)")
	# weer normaal meespelen: alles terug op de compacte volle maat (A5)
	plates.refresh(0, "Kenji", "945", "", "normal", true, "", "", "", 945)
	assert_eq(p["panel"].custom_minimum_size.x, NamePlates.PLATE_W)
	assert_eq(p["name"].get_theme_font_size("font_size"), NamePlates.NAME_PX)
	assert_eq(p["stack"].get_theme_font_size("font_size"), NamePlates.STACK_PX)
	assert_true(NamePlates.NAME_PX <= 15 and NamePlates.STACK_PX <= 13, "compacte naam en saldo (A5)")
	root.queue_free()
	plates.free()

func test_sociale_intensiteit_instelling() -> void:
	assert_eq(Settings.social_intensity_names().size(), 3, "rustig / neutraal / expressief")
	assert_true(Settings.social_intensity >= 0 and Settings.social_intensity <= 2, "geldige stand")
	assert_eq(Settings.social_intensity_names()[0], "Calm")
	assert_eq(Settings.social_intensity_names()[2], "Expressive")
