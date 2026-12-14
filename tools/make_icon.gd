extends SceneTree
## Genereert het Velvet Table-icoon (gouden fiche op fluweel) procedureel:
##   godot_console --headless --path . --script tools/make_icon.gd
## Schrijft assets/icon/velvet_table.ico (16/24/32/48/64/128/256 px) en assets/icon/icon.png (256 px).

const OUT_DIR := "res://assets/icon"
const MASTER := 768
const SIZES := [16, 24, 32, 48, 64, 128, 256]

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var master := _render(MASTER)
	var images := {}
	for s in SIZES:
		var im: Image = master.duplicate()
		im.resize(s, s, Image.INTERPOLATE_LANCZOS)
		im.convert(Image.FORMAT_RGBA8)
		images[s] = im
	images[256].save_png(OUT_DIR + "/icon.png")
	var ico := _build_ico(images)
	var f := FileAccess.open(OUT_DIR + "/velvet_table.ico", FileAccess.WRITE)
	f.store_buffer(ico)
	f.close()
	print("icoon geschreven: %d bytes" % ico.size())
	quit(0)

static func _smooth(e0: float, e1: float, x: float) -> float:
	var t := clampf((x - e0) / (e1 - e0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

static func _hash(x: int, y: int) -> float:
	var h := (x * 374761393 + y * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h & 0xffff) / 65535.0

## Spade-vorm: omgekeerd hart plus steeltje. Coordinaten in [-1,1], y omhoog.
static func _spade(x: float, y: float) -> bool:
	# hart: (x^2+y^2-1)^3 - x^2*y^3 < 0 ; gespiegeld in y voor een schop
	var hx := x * 1.25
	var hy := -(y - 0.12) * 1.25 + 0.0
	var a := hx * hx + hy * hy - 1.0
	if a * a * a - hx * hx * hy * hy * hy < 0.0:
		return true
	# steel: driehoek onder de schop
	if y < -0.45 and y > -0.95:
		var w := 0.06 + (-0.45 - y) * 0.42
		return absf(x) < w
	return false

func _render(n: int) -> Image:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := n * 0.5
	for py in n:
		for px in n:
			var u := (px + 0.5 - c) / c   # -1..1
			var v := (py + 0.5 - c) / c
			var r := sqrt(u * u + v * v)
			# afgeronde vierkante achtergrond (fluweel)
			var q := Vector2(absf(u), absf(v)) - Vector2(0.78, 0.78)
			var sd := Vector2(maxf(q.x, 0.0), maxf(q.y, 0.0)).length() + minf(maxf(q.x, q.y), 0.0) - 0.20
			var bg_a := 1.0 - _smooth(-0.01, 0.01, sd)
			if bg_a <= 0.0:
				img.set_pixel(px, py, Color(0, 0, 0, 0))
				continue
			var nz := _hash(px / 2, py / 2) * 0.05 + _hash(px / 5, py / 3) * 0.04
			var vel := Color(0.36, 0.04, 0.09).lerp(Color(0.10, 0.01, 0.03), _smooth(0.0, 1.3, r)) + Color(nz, nz * 0.3, nz * 0.4) * 0.5
			var col := vel
			# schaduw van de fiche
			var shadow := 1.0 - _smooth(0.74, 0.98, sqrt(u * u + (v - 0.05) * (v - 0.05)))
			col = col.lerp(Color(0, 0, 0), shadow * 0.55)
			# fiche
			var chip_r := 0.72
			if r < chip_r:
				var ang := atan2(v, u)
				var gold_hi := Color(1.0, 0.86, 0.45)
				var gold := Color(0.85, 0.62, 0.16)
				var gold_lo := Color(0.52, 0.34, 0.07)
				# lichtverloop schuin
				var lit := clampf(0.5 - (u * 0.5 + v * 0.7) * 0.5, 0.0, 1.0)
				var base := gold_lo.lerp(gold, _smooth(0.0, 0.55, lit)).lerp(gold_hi, _smooth(0.55, 1.0, lit))
				col = base
				# randvlakken: 8 donkerrode inlays
				if r > 0.54:
					var seg := fposmod(ang + PI / 8.0, TAU / 8.0) / (TAU / 8.0)
					if absf(seg - 0.5) < 0.19:
						col = Color(0.42, 0.04, 0.09).lerp(Color(0.62, 0.08, 0.14), lit)
				# ringen
				if absf(r - 0.535) < 0.012 or absf(r - 0.30) < 0.012:
					col = gold_hi if lit > 0.4 else gold
				# binnenvlak
				if r < 0.30:
					col = Color(0.30, 0.03, 0.07).lerp(Color(0.45, 0.06, 0.12), lit)
					var sx := u / 0.30
					var sy := -v / 0.30
					if _spade(sx * 1.7, sy * 1.7 + 0.25):
						col = gold_hi.lerp(gold, 1.0 - lit)
				# rand-hoogtelicht
				col = col.lerp(gold_hi, (1.0 - _smooth(0.0, 0.025, chip_r - r)) * 0.8)
			# vignet op de achtergrond
			col.a = bg_a
			img.set_pixel(px, py, col)
	return img

func _build_ico(images: Dictionary) -> PackedByteArray:
	var out := PackedByteArray()
	var sizes: Array = images.keys()
	sizes.sort()
	var blobs: Array = []
	for s in sizes:
		var im: Image = images[s]
		if s >= 256:
			blobs.append(im.save_png_to_buffer())
		else:
			blobs.append(_bmp_dib(im))
	var header := PackedByteArray()
	header.resize(6)
	header.encode_u16(0, 0)
	header.encode_u16(2, 1)
	header.encode_u16(4, sizes.size())
	out.append_array(header)
	var offset := 6 + 16 * sizes.size()
	for i in sizes.size():
		var s: int = sizes[i]
		var e := PackedByteArray()
		e.resize(16)
		e[0] = 0 if s >= 256 else s
		e[1] = 0 if s >= 256 else s
		e[2] = 0
		e[3] = 0
		e.encode_u16(4, 1)
		e.encode_u16(6, 32)
		e.encode_u32(8, blobs[i].size())
		e.encode_u32(12, offset)
		offset += blobs[i].size()
		out.append_array(e)
	for b in blobs:
		out.append_array(b)
	return out

## ICO-DIB: BITMAPINFOHEADER (hoogte x2), BGRA onderaan-begin, plus AND-masker.
func _bmp_dib(im: Image) -> PackedByteArray:
	var w := im.get_width()
	var h := im.get_height()
	var d := PackedByteArray()
	d.resize(40)
	d.encode_u32(0, 40)
	d.encode_s32(4, w)
	d.encode_s32(8, h * 2)
	d.encode_u16(12, 1)
	d.encode_u16(14, 32)
	d.encode_u32(20, w * h * 4)
	for y in range(h - 1, -1, -1):
		for x in w:
			var col := im.get_pixel(x, y)
			d.append(int(round(col.b * 255.0)))
			d.append(int(round(col.g * 255.0)))
			d.append(int(round(col.r * 255.0)))
			d.append(int(round(col.a * 255.0)))
	var row_bytes := ((w + 31) / 32) * 4
	var mask := PackedByteArray()
	mask.resize(row_bytes * h)
	d.append_array(mask)
	return d
