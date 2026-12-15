extends SceneTree
## Maakt de dealerkleding van twee Rocketbox-personages (wit overhemd/blouse, zwart vest, zwarte broek, zoals een
## casinodealer). Plooien en naden blijven, alleen de kleur verandert:
##   bf01 (zwart mantelpak, lila blouse): mouwen van het jasje worden witte blousemouwen (jasje -> vest), blouse wit.
##   bm04 (grijs vest over een grijs overhemd): overhemd wit, vest en broek zwart.
## Uitvoer: assets/avatars/dealer/<id>_body_color.webp (daarna `--import`).
##   godot_console --headless --path . --script tools/make_dealer_texture.gd
## Gebieden in UV-ruimte (0..1) komen uit de textuuratlas van elk model.

const OUT_DIR := "res://assets/avatars/dealer/"
const MODELS := ["bf01", "bm04"]

func _init() -> void:
	var ok := true
	for id in MODELS:
		ok = _make(id) and ok
	quit(0 if ok else 1)

func _make(id: String) -> bool:
	var src := "res://assets/avatars/rocketbox/%s/body_color.webp" % id
	var tex: Texture2D = load(src)
	if tex == null:
		push_error("bron ontbreekt: " + src)
		return false
	var im: Image = tex.get_image()
	if im.is_compressed():
		im.decompress()
	im.convert(Image.FORMAT_RGBA8)
	var w := im.get_width()
	var h := im.get_height()
	# vervaagde helderheid: bepaalt of iets vest of overhemd is (plooischaduwen in het overhemd worden zo geen vlekken)
	var lum := PackedFloat32Array()
	lum.resize(w * h)
	for y in h:
		for x in w:
			var c0 := im.get_pixel(x, y)
			lum[y * w + x] = c0.r * 0.3 + c0.g * 0.59 + c0.b * 0.11
	_blur = _box_blur(lum, w, h, maxi(w / 160, 2))
	_w = w
	for y in h:
		var v := (y + 0.5) / h
		for x in w:
			var u := (x + 0.5) / w
			var c := im.get_pixel(x, y)
			var l := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			_bl = _blur[y * w + x]
			var out = _bf01(u, v, c, l) if id == "bf01" else _bm04(u, v, c, l)
			if out == null:
				continue
			out.a = c.a
			im.set_pixel(x, y, out)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var out_path := OUT_DIR + id + "_body_color.webp"
	var err := im.save_webp(ProjectSettings.globalize_path(out_path), true, 0.9)
	print("dealertextuur: ", out_path, " (", err, ")")
	return err == OK

var _blur := PackedFloat32Array()
var _w := 0
var _bl := 0.0          # vervaagde helderheid van de huidige pixel

## Gemiddelde over een vierkant van (2r+1)^2 (twee keer een lopende som: horizontaal, dan verticaal).
static func _box_blur(src: PackedFloat32Array, w: int, h: int, r: int) -> PackedFloat32Array:
	var tmp := PackedFloat32Array()
	tmp.resize(w * h)
	for y in h:
		var row := y * w
		var s := 0.0
		for i in range(-r, r + 1):
			s += src[row + clampi(i, 0, w - 1)]
		for x in w:
			tmp[row + x] = s
			s += src[row + clampi(x + r + 1, 0, w - 1)] - src[row + clampi(x - r, 0, w - 1)]
	var out := PackedFloat32Array()
	out.resize(w * h)
	var n := float((2 * r + 1) * (2 * r + 1))
	for x in w:
		var s2 := 0.0
		for i in range(-r, r + 1):
			s2 += tmp[clampi(i, 0, h - 1) * w + x]
		for y in h:
			out[y * w + x] = s2 / n
			s2 += tmp[clampi(y + r + 1, 0, h - 1) * w + x] - tmp[clampi(y - r, 0, h - 1) * w + x]
	return out

## Wit overhemd uit een grijs origineel (helderheid l, gemiddeld `mean`): plooien blijven als lichte variatie.
func _white(l: float, mean: float, gain := 0.95) -> Color:
	var g := clampf(0.86 + (l - mean) * gain, 0.42, 0.95)
	return Color(g, g * 0.99, g * 0.965)

## Bijna zwart (vest, broek), met de plooien als lichte variatie.
func _black(l: float, mean: float) -> Color:
	var g := clampf(0.045 * l / mean, 0.012, 0.09)
	return Color(g, g * 0.98, g * 1.04)

## bf01: null = pixel ongewijzigd laten.
func _bf01(u: float, v: float, c: Color, l: float):
	var sleeve := v > 0.265 and v < 0.505 and (u < 0.335 or u > 0.665)
	if sleeve:
		# manchet is al wit (alleen het lila eruit), de rest van de mouw van zwart naar wit
		return _white(l, 0.78, 0.6) if l > 0.4 else _white(l, 0.1, 2.6)
	# lila blouse (V-hals en de onderkant): neutraal wit
	var mx := maxf(c.r, maxf(c.g, c.b))
	if mx > 0.45 and c.b > c.r and v > 0.49:
		return _white(l, 0.78, 0.6)
	return null

func _bm04(u: float, v: float, _c: Color, l: float):
	if v < 0.43 and (u < 0.285 or u > 0.715):
		return _black(l, 0.2) if v > 0.025 else null          # broek (niet de riem)
	if v >= 0.43 and v < 0.835 and (u < 0.29 or u > 0.71):
		return _white(l, 0.45)                                 # mouwen
	if u >= 0.36 and u <= 0.64 and v > 0.04 and v < 0.465:
		return _black(l, 0.24)                                 # rugpand van het vest: egaal zwart
	if u >= 0.29 and u <= 0.71 and v > 0.04 and v < 0.84:
		# voorkant: lichte delen (overhemd in de V-hals, schouders) wit, donkere delen (het vest) zwart
		var k := smoothstep(0.29, 0.34, _bl)
		return _black(l, 0.24).lerp(_white(l, 0.45), k)
	return null
