extends SceneTree
## Maakt de speltexturen van de huisstijl uit de masters in assets/brand/set:
##   node tools/brand/render_masters.mjs                                        (alleen na een wijziging in set/bron)
##   godot_console --headless --path . --script tools/brand/make_brand.gd
##   godot_console --headless --path . --script tools/make_icon.gd
##
## assets/brand/set/bron/  ontwerp "Emerald Salon" (logo, icoon) en "Laurel Royale" (kaartdeck), zoals gekozen
## assets/brand/set/       masters zonder gloed, transparant; niet in het spel geimporteerd (.gdignore)
## assets/brand/           texturen voor het spel:
##   logo_menu.png           hoofdmenu (1024 hoog, strak bijgesneden)
##   felt_print.png          goudopdruk op het vilt (alleen het goud van het logo)
##   chip_emblem.png         wit masker van het VT-medaillon voor de fiches (512)
##   splash.png              opstartscherm 1920 x 1080
##   card_back.png           kaartrug "Laurel Royale" met ivoren rand (1536 x 2151)
##   card_back_bordeaux.png  tweede deck: bordeaux fluweel met hetzelfde medaillon

const B = preload("brand_art.gd")
const SET_DIR := "res://assets/brand/set"
const DIR := "res://assets/brand"
const CARD := Vector2i(1536, 2151)
const CARD_SCALE := 1.5
const IVORY := Color(0.962, 0.940, 0.885)      # = CardArt.PAPER: hetzelfde papier als de voorkant
const BORDER := Vector2i(70, 80)               # ivoren rand, zodat de kaart op het groene vilt los blijft liggen

func _initialize() -> void:
	var logo := _master("velvet_table_logo")
	logo = logo.get_region(_bounds(logo, 0.02).grow(4).intersection(Rect2i(Vector2i.ZERO, logo.get_size())))
	_fit_height(logo, 1024).save_png(DIR + "/logo_menu.png")
	_fit_width(_gold_only(logo), 1400).save_png(DIR + "/felt_print.png")
	_chip_emblem().save_png(DIR + "/chip_emblem.png")
	_splash(logo).save_png(DIR + "/splash.png")
	_framed(_master("laurel_royale")).save_png(DIR + "/card_back.png")
	_framed(_bordeaux()).save_png(DIR + "/card_back_bordeaux.png")
	print("huisstijl geschreven")
	quit(0)

static func _master(name: String) -> Image:
	var img := Image.load_from_file(ProjectSettings.globalize_path(SET_DIR + "/" + name + ".png"))
	img.convert(Image.FORMAT_RGBA8)
	return img

static func _bounds(img: Image, min_a: float) -> Rect2i:
	var lo := Vector2i(img.get_width(), img.get_height())
	var hi := Vector2i.ZERO
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).a > min_a:
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x + 1), maxi(hi.y, y + 1))
	return Rect2i(lo, hi - lo)

## Verkleint met voorvermenigvuldigde alfa, anders krijgt het goud donkere randjes.
static func _resized(img: Image, w: int, h: int) -> Image:
	var out: Image = img.duplicate()
	out.premultiply_alpha()
	out.resize(w, h, Image.INTERPOLATE_LANCZOS)
	for y in h:
		for x in w:
			var c := out.get_pixel(x, y)
			if c.a > 0.003 and c.a < 1.0:
				out.set_pixel(x, y, Color(minf(c.r / c.a, 1.0), minf(c.g / c.a, 1.0), minf(c.b / c.a, 1.0), c.a))
	return out

static func _fit_height(img: Image, h: int) -> Image:
	return _resized(img, roundi(img.get_width() * float(h) / img.get_height()), h)

static func _fit_width(img: Image, w: int) -> Image:
	return _resized(img, w, roundi(img.get_height() * float(w) / img.get_width()))

## Hoe goud een pixel is (0..1): goud is rood > groen > blauw, het email is groen > rood.
static func _goldness(c: Color) -> float:
	return smoothstep(0.02, 0.14, c.r - c.g) * smoothstep(0.25, 0.42, c.r) * c.a

static func _gold_only(img: Image) -> Image:
	var out := Image.create(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			out.set_pixel(x, y, Color(c.r, c.g, c.b, _goldness(c)))
	out.fix_alpha_edges()
	return out

## Medaillon (zonder lauwer en krullen) als wit masker: op een fiche blijft alleen de ovale rand met VT over.
func _chip_emblem() -> Image:
	var med := _master("velvet_table_medaillon")
	var r := Rect2i(76, 196, 1288, 1608)
	med = med.get_region(r)
	var out := Image.create(1640, 1640, false, Image.FORMAT_RGBA8)
	out.fill(Color(1, 1, 1, 0))
	var off := (out.get_size() - r.size) / 2
	var ctr := Vector2(r.size) * 0.5
	for y in r.size.y:
		for x in r.size.x:
			# alleen de buitenrand en de letters; de fijne lijnen ertussen worden op een fiche ruis
			var e := ((Vector2(x, y) - ctr) / ctr).length()
			var a := _goldness(med.get_pixel(x, y)) if e < 0.66 else (smoothstep(1.0, 0.99, e) * smoothstep(0.86, 0.87, e))
			out.set_pixel(x + off.x, y + off.y, Color(1, 1, 1, a))
	out.resize(512, 512, Image.INTERPOLATE_LANCZOS)
	return out

## Kaartrug op ivoor papier: het ontwerp iets kleiner in het midden, met zijn eigen afgeronde hoeken.
static func _framed(art: Image) -> Image:
	var out := Image.create(CARD.x, CARD.y, false, Image.FORMAT_RGBA8)
	out.fill(IVORY)
	var s := CARD - BORDER * 2
	out.blend_rect(_resized(art, s.x, s.y), Rect2i(Vector2i.ZERO, s), BORDER)
	out.convert(Image.FORMAT_RGB8)
	return out

static func _hash(x: int, y: int) -> float:
	var h := (x * 374761393 + y * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0

## Bordeaux deck: fluweel (vezels en zachte glansvlekken), goud lijnwerk en het VT-medaillon met bordeaux email.
func _bordeaux() -> Image:
	var base := Image.new()
	base.load_svg_from_string(B.card_back_base_svg(), CARD_SCALE)
	base.convert(Image.FORMAT_RGBA8)
	var w := base.get_width()
	var h := base.get_height()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.006
	noise.fractal_octaves = 3
	for y in h:
		for x in w:
			var fib := _hash(x, y / 3) * 0.6 + _hash(x * 7 + 3, y) * 0.4 - 0.5
			var m := 1.0 + noise.get_noise_2d(x, y) * 0.11 + fib * 0.10
			var c := base.get_pixel(x, y)
			var q := (Vector2(x, y) - Vector2(w, h) * 0.5).abs() - Vector2(w, h) * 0.5 + Vector2(80, 80)
			var sdf := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() - 80.0
			base.set_pixel(x, y, Color(c.r * m, c.g * m, c.b * m, clampf(0.5 - sdf, 0.0, 1.0)))
	var orn := Image.new()
	orn.load_svg_from_string(B.card_back_ornament_svg(), CARD_SCALE)
	orn.convert(Image.FORMAT_RGBA8)
	base.blend_rect(orn, Rect2i(Vector2i.ZERO, orn.get_size()), Vector2i.ZERO)
	var med := _fit_height(_master("velvet_table_medaillon"), 590)
	for y in med.get_height():
		for x in med.get_width():
			var c := med.get_pixel(x, y)
			if c.g > c.r:      # groen email -> bordeaux
				med.set_pixel(x, y, Color(c.g * 0.92, c.r * 0.55 + c.g * 0.06, c.b * 0.5 + c.r * 0.1, c.a))
	base.blend_rect(med, Rect2i(Vector2i.ZERO, med.get_size()), Vector2i((w - med.get_width()) / 2, (h - med.get_height()) / 2 - 12))
	return base

## Opstartscherm: diep groen dat naar de randen bijna zwart wordt, met het logo in het midden.
func _splash(logo: Image) -> Image:
	var bg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1920\" height=\"1080\"><defs><radialGradient id=\"r\" gradientUnits=\"userSpaceOnUse\" cx=\"960\" cy=\"500\" r=\"1100\"><stop offset=\"0\" stop-color=\"#0c3427\"/><stop offset=\"0.55\" stop-color=\"#061b15\"/><stop offset=\"1\" stop-color=\"#020a08\"/></radialGradient></defs><rect width=\"1920\" height=\"1080\" fill=\"url(#r)\"/></svg>"
	var img := Image.new()
	img.load_svg_from_string(bg, 1.0)
	img.convert(Image.FORMAT_RGBA8)
	for y in img.get_height():      # een half niveau ruis tegen banding in het donkere verloop
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			var d := (_hash(x, y) - 0.5) / 160.0
			img.set_pixel(x, y, Color(c.r + d, c.g + d, c.b + d))
	var l := _fit_height(logo, 620)
	img.blend_rect(l, Rect2i(Vector2i.ZERO, l.get_size()), (img.get_size() - l.get_size()) / 2)
	img.convert(Image.FORMAT_RGB8)
	return img
