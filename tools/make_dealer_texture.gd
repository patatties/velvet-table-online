extends SceneTree
## Maakt de dealerkleding van de Rocketbox-personages die dealer kunnen zijn (Catalog.DEALERS; wit overhemd/blouse,
## zwart vest, zwarte broek, zoals een casinodealer). Plooien en naden blijven, alleen de kleur verandert:
##   bf01 (zwart mantelpak, lila blouse): mouwen van het jasje worden witte blousemouwen (jasje -> vest), blouse wit.
##   bf04, fa09, fa05, bf02 (jasje of vest met lange mouwen): mouwen wit, romp en broek zwart, blouse wit (zie _jacket).
##   bm04 (grijs vest over een grijs overhemd): overhemd wit, vest en broek zwart.
## Uitvoer: assets/avatars/dealer/<id>_body_color.webp (daarna `--import`).
##   godot_console --headless --path . --script tools/make_dealer_texture.gd [-- id ...]
## Gebieden in UV-ruimte (0..1) komen uit de textuuratlas van elk model.

const OUT_DIR := "res://assets/avatars/dealer/"
const MODELS := ["bf01", "bf04", "fa09", "fa05", "bf02", "bm04"]

## Per model met een jasje: bovenrand van de mouw (v) en de armsgatnaad als lijn van [v, u] (linkerhelft; rechts gespiegeld),
## met daarbij de gemiddelde helderheid van mouw en romp in het origineel.
const JACKETS := {
	"bf04": {"top": 0.277, "seam": [[0.27, 0.30], [0.30, 0.335], [0.34, 0.385], [0.39, 0.398], [0.43, 0.385], [0.47, 0.365], [0.492, 0.345]], "mean": 0.13},
	"fa09": {"top": 0.291, "seam": [[0.27, 0.345], [0.31, 0.39], [0.315, 0.40], [0.52, 0.385]], "mean": 0.34},
	"fa05": {"top": 0.291, "seam": [[0.28, 0.32], [0.30, 0.35], [0.34, 0.385], [0.39, 0.39], [0.43, 0.38], [0.47, 0.35], [0.50, 0.32], [0.52, 0.285]], "mean": 0.66},
	"bf02": {"top": 0.277, "seam": [[0.27, 0.33], [0.30, 0.35], [0.34, 0.378], [0.38, 0.384], [0.42, 0.378], [0.46, 0.355], [0.50, 0.33], [0.515, 0.305]], "mean": 0.2},
}

func _init() -> void:
	var ok := true
	var want := OS.get_cmdline_user_args()
	for id in (Array(want) if not want.is_empty() else MODELS):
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
			var out
			match id:
				"bf01": out = _bf01(u, v, c, l)
				"bm04": out = _bm04(u, v, c, l)
				_: out = _jacket(id, u, v, c, l)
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

## Jasje met lange mouwen: de mouwen worden wit, de romp en de broek zwart, de blouse wit. Het patroon (krijtstreep, ruit,
## tweed) verdwijnt doordat de vervaagde helderheid de plooien geeft en de pixel zelf maar licht meetelt.
func _jacket(id: String, u: float, v: float, c: Color, l: float):
	var j: Dictionary = JACKETS[id]
	var mean: float = j["mean"]
	var um := minf(u, 1.0 - u)                  # beide helften van de atlas zijn gespiegeld
	var seam: Array = j["seam"]
	var soft := lerpf(_bl, l, 0.2)
	if v > j["top"] and v < seam[-1][0]:
		var edge: float = seam[0][1]
		for k in range(1, seam.size()):
			if v >= seam[k - 1][0] and v <= seam[k][0]:
				edge = remap(v, seam[k - 1][0], seam[k][0], seam[k - 1][1], seam[k][1])
		if um < edge:
			return _white(soft, mean, 0.22 / mean)
	if v < 0.3 and um < 0.29:
		return null                               # handen, voeten en schoenen
	var sat := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
	if id in ["bf04", "fa09"] and c.r > 0.45 and c.r - c.b > 0.17 and um > 0.42:
		return null                               # huid in de halslijn
	var shirt := false
	match id:
		"bf04": shirt = l > 0.3 and _bl > 0.26 and v > 0.45
		"fa09": shirt = sat < 0.085 and l > 0.3 and ((v > 0.66 and um > lerpf(0.488, 0.453, (v - 0.66) / 0.27)) or (v > 0.92 and um > 0.36) or (v < 0.3 and um < 0.375))
		"fa05": shirt = c.b > c.r and um > 0.28 and v > 0.4
		"bf02": shirt = (v > 0.475 and v < 0.635 and um > 0.5 - lerpf(0.06, 0.012, (v - 0.475) / 0.16)) or (v > 0.8 and um > 0.37 and c.r - c.b < 0.1)
	if shirt:
		return _white(_bl if id == "bf02" else l, 0.4 if id == "bf02" else 0.58, 0.45)
	return _black(soft, mean if um > 0.29 else (0.33 if id == "fa05" else 0.12))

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
