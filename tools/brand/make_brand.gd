extends SceneTree
## Bouwt de Velvet Table-huisstijl uit brand_art.gd (eigen SVG-tekenwerk):
##   godot_console --headless --path . --script tools/brand/make_brand.gd
##
## assets/brand/set/      logo-set (SVG + PNG 2048 px, transparant), niet in het spel geimporteerd (.gdignore)
##   velvet_table_logo_*        embleem + woordmerk
##   velvet_table_embleem_*     alleen het embleem
##   velvet_table_woordmerk_*   alleen het woordmerk
##   velvet_table_liggend_*     embleem links, woordmerk rechts
##   *_licht = voor donkere achtergrond (champagnegoud, fluwelen ruit), *_donker = voor lichte achtergrond (inkt)
## assets/brand/          texturen voor het spel:
##   logo_menu.png     hoofdmenu (licht logo, 1024 hoog)
##   card_back.png     kaartachterkant 1536 x 2151 (fluweeltextuur + goud lijnwerk)
##   felt_print.png    goudopdruk op het vilt (liggend logo)
##   chip_emblem.png   wit masker van het embleem voor de fiches (512)
##   splash.png        opstartscherm 1920 x 1080

const B = preload("brand_art.gd")
const SET_DIR := "res://assets/brand/set"
const DIR := "res://assets/brand"
const CARD_SCALE := 1.5

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(SET_DIR))
	_write(SET_DIR + "/.gdignore", "")
	for style in ["gold", "ink"]:
		var suffix := "licht" if style == "gold" else "donker"
		_svg_png(B.primary_svg(style), SET_DIR + "/velvet_table_logo_" + suffix, 2048, true)
		_svg_png(B.emblem_svg(style), SET_DIR + "/velvet_table_embleem_" + suffix, 2048, true)
		_svg_png(B.wordmark_svg(style), SET_DIR + "/velvet_table_woordmerk_" + suffix, 2048, false)
		_svg_png(B.lockup_svg(style), SET_DIR + "/velvet_table_liggend_" + suffix, 2048, false)
	_svg_png(B.icon_svg(2), SET_DIR + "/velvet_table_icoon", 1024, true)
	_write(SET_DIR + "/kaartachterkant_basis.svg", B.card_back_base_svg())
	_write(SET_DIR + "/kaartachterkant_lijnwerk.svg", B.card_back_ornament_svg())
	# spel-texturen
	_render_fit(B.primary_svg("gold"), 1024, true).save_png(DIR + "/logo_menu.png")
	_render_fit(B.lockup_svg("print"), 2048, false).save_png(DIR + "/felt_print.png")
	_render_fit(B.emblem_square_svg("mask"), 512, true).save_png(DIR + "/chip_emblem.png")
	_card_back().save_png(DIR + "/card_back.png")
	_splash().save_png(DIR + "/splash.png")
	print("huisstijl geschreven")
	quit(0)

func _write(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()

## Rendert een SVG zo dat de hoogte (by_height) of breedte `px` pixels is.
func _render_fit(svg: String, px: int, by_height: bool) -> Image:
	var probe := Image.new()
	probe.load_svg_from_string(svg, 1.0)
	var base := float(probe.get_height() if by_height else probe.get_width())
	var img := Image.new()
	img.load_svg_from_string(svg, px / base)
	img.convert(Image.FORMAT_RGBA8)
	return img

func _svg_png(svg: String, base_path: String, px: int, by_height: bool) -> void:
	print("  ", base_path.get_file())
	_write(base_path + ".svg", svg)
	_render_fit(svg, px, by_height).save_png(base_path + ".png")

static func _hash(x: int, y: int) -> float:
	var h := (x * 374761393 + y * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0

## Kaartachterkant: basislaag + fluweeltextuur (vezels en zachte glansvlekken), daarna het goud lijnwerk erover.
func _card_back() -> Image:
	var base := Image.new()
	base.load_svg_from_string(B.card_back_base_svg(), CARD_SCALE)
	base.convert(Image.FORMAT_RGBA8)
	var w := base.get_width()
	var h := base.get_height()
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.006
	noise.fractal_octaves = 3
	# zachte glansvlekken, puntsymmetrisch gemaakt (gemiddelde met de 180-graden-gedraaide kopie)
	var n1 := noise.get_image(w, h)
	n1.convert(Image.FORMAT_L8)
	var n2: Image = n1.duplicate()
	n2.rotate_180()
	var a1 := n1.get_data()
	var a2 := n2.get_data()
	var data := base.get_data()
	for y in h:
		var row := y * w
		for x in w:
			var j := row + x
			var i := j * 4
			var lo := (a1[j] + a2[j]) / 510.0 - 0.5
			# vezels: korte verticale nap plus fijne korrel
			var fib := _hash(x, y / 3) * 0.6 + _hash(x * 7 + 3, y) * 0.4 - 0.5
			var m := 1.0 + lo * 0.22 + fib * 0.10
			data[i] = mini(int(data[i] * m), 255)
			data[i + 1] = mini(int(data[i + 1] * m), 255)
			data[i + 2] = mini(int(data[i + 2] * m), 255)
	base = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
	var orn := Image.new()
	orn.load_svg_from_string(B.card_back_ornament_svg(), CARD_SCALE)
	orn.convert(Image.FORMAT_RGBA8)
	base.blend_rect(orn, Rect2i(Vector2i.ZERO, orn.get_size()), Vector2i.ZERO)
	return base

## Opstartscherm: donker met het lichte logo in het midden (Godot schaalt het met behoud van verhouding).
func _splash() -> Image:
	var bg := "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"1920\" height=\"1080\"><defs><radialGradient id=\"r\" gradientUnits=\"userSpaceOnUse\" cx=\"960\" cy=\"500\" r=\"1100\"><stop offset=\"0\" stop-color=\"#2a0a15\"/><stop offset=\"0.6\" stop-color=\"#12060c\"/><stop offset=\"1\" stop-color=\"#070306\"/></radialGradient></defs><rect width=\"1920\" height=\"1080\" fill=\"url(#r)\"/></svg>"
	var img := Image.new()
	img.load_svg_from_string(bg, 1.0)
	img.convert(Image.FORMAT_RGBA8)
	var logo := _render_fit(B.primary_svg("gold"), 600, true)
	img.blend_rect(logo, Rect2i(Vector2i.ZERO, logo.get_size()), Vector2i((1920 - logo.get_width()) / 2, (1080 - logo.get_height()) / 2))
	img.convert(Image.FORMAT_RGB8)
	return img
