extends "case_base.gd"
## Huisstijl "Emerald Salon": logo zonder gloed, icoon met alle formaten, kaartruggen met ivoren rand en de deckkeuze.

const CardArt = preload("res://game/card_art.gd")
const Settings = preload("res://game/settings.gd")
const UiTheme = preload("res://game/ui_theme.gd")

func _image(path: String) -> Image:
	var img: Image = (load(path) as Texture2D).get_image()
	if img.is_compressed():
		img.decompress()
	return img

func test_logo_zonder_gloed() -> void:
	var img := _image("res://assets/brand/logo_menu.png")
	# de gloed van het ontwerp lag links en rechts van het lauwer; daar moet het logo nu echt leeg zijn
	var w := img.get_width()
	var h := img.get_height()
	for f in [Vector2(0.02, 0.02), Vector2(0.98, 0.02), Vector2(0.10, 0.45), Vector2(0.90, 0.45), Vector2(0.02, 0.60), Vector2(0.98, 0.60)]:
		assert_true(img.get_pixel(int(f.x * (w - 1)), int(f.y * (h - 1))).a < 0.02, "gloed of rand bij %s" % f)
	var mid := img.get_pixel(w / 2, int(h * 0.30))
	assert_true(mid.a > 0.98 and mid.g > mid.r * 1.5, "groen medaillon")

func test_icoon_formaten() -> void:
	var b := FileAccess.get_file_as_bytes("res://assets/icon/velvet_table.ico")
	var sizes: Array = []
	for i in b.decode_u16(4):
		sizes.append(b[6 + i * 16] if b[6 + i * 16] != 0 else 256)
	assert_eq(sizes, [16, 24, 32, 48, 64, 128, 256])

func test_kaartruggen() -> void:
	assert_eq(CardArt.BACKS.size(), Settings.card_deck_names().size(), "elk deck heeft een naam")
	for path in CardArt.BACKS:
		var img := _image(path)
		var edge := img.get_pixel(img.get_width() / 2, 20)
		assert_gt(edge.get_luminance(), 0.8, "lichte rand, anders valt de kaart weg op het vilt: " + path)
	var field := _image(CardArt.BACKS[0]).get_pixel(300, 1075)
	assert_true(field.g > field.r * 1.5 and field.g > field.b, "Laurel Royale is groen")

func test_deckkeuze() -> void:
	var old := Settings.card_deck
	assert_eq(old, 0, "Laurel Royale is de standaard")
	for k in CardArt.BACKS.size():
		Settings.card_deck = k
		CardArt.apply_deck()
		assert_eq(CardArt.back_texture().resource_path, CardArt.BACKS[k])
		assert_eq(CardArt.material().get_shader_parameter("back_tex").resource_path, CardArt.BACKS[k])
	Settings.card_deck = old
	CardArt.apply_deck()

func _contrast(a: Color, b: Color) -> float:
	var la := a.srgb_to_linear().get_luminance()
	var lb := b.srgb_to_linear().get_luminance()
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func test_knoppen_leesbaar_en_te_onderscheiden() -> void:
	for bg in [UiTheme.BUTTON, UiTheme.EMERALD, UiTheme.EMERALD_HOVER, UiTheme.DANGER, UiTheme.DANGER_HOVER, UiTheme.NEUTRAL, UiTheme.NEUTRAL_HOVER]:
		assert_gt(_contrast(UiTheme.CREAM, bg), 4.5, "crème tekst op %s" % bg)
	assert_gt(UiTheme.EMERALD.g, UiTheme.EMERALD.r * 2.0)
	assert_gt(UiTheme.DANGER.r, UiTheme.DANGER.g * 2.0)
