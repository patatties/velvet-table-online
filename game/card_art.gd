extends RefCounted
## Programmatisch gegenereerde kaartplaatjes (eigen ontwerp: crème papier, bordeaux rand, gouden accenten).
## Suits in kaartcodering: 0 klaveren, 1 ruiten, 2 harten, 3 schoppen.

const Card = preload("res://core/card.gd")

const W := 200
const H := 280
const CREAM := Color(0.955, 0.925, 0.85)
const RED := Color(0.70, 0.08, 0.14)
const BLACK := Color(0.10, 0.09, 0.12)
const GOLD := Color(0.80, 0.62, 0.25)
const BURGUNDY := Color(0.36, 0.05, 0.10)

const GLYPHS := {
	"A": ".###.|#...#|#...#|#####|#...#|#...#|#...#",
	"K": "#...#|#..#.|#.#..|##...|#.#..|#..#.|#...#",
	"Q": ".###.|#...#|#...#|#...#|#.#.#|#..#.|.##.#",
	"J": "..###|...#.|...#.|...#.|...#.|#..#.|.##..",
	"2": ".###.|#...#|....#|...#.|..#..|.#...|#####",
	"3": "####.|....#|....#|.###.|....#|....#|####.",
	"4": "...#.|..##.|.#.#.|#..#.|#####|...#.|...#.",
	"5": "#####|#....|####.|....#|....#|#...#|.###.",
	"6": "..##.|.#...|#....|####.|#...#|#...#|.###.",
	"7": "#####|....#|...#.|..#..|.#...|.#...|.#...",
	"8": ".###.|#...#|#...#|.###.|#...#|#...#|.###.",
	"9": ".###.|#...#|#...#|.####|....#|...#.|.##..",
	"1": "..#..|.##..|..#..|..#..|..#..|..#..|.###.",
	"0": ".###.|#...#|#..##|#.#.#|##..#|#...#|.###.",
}

const PIPS := {
	2: [[0.5, 0.0], [0.5, 1.0]],
	3: [[0.5, 0.0], [0.5, 0.5], [0.5, 1.0]],
	4: [[0, 0.0], [1, 0.0], [0, 1.0], [1, 1.0]],
	5: [[0, 0.0], [1, 0.0], [0.5, 0.5], [0, 1.0], [1, 1.0]],
	6: [[0, 0.0], [1, 0.0], [0, 0.5], [1, 0.5], [0, 1.0], [1, 1.0]],
	7: [[0, 0.0], [1, 0.0], [0.5, 0.25], [0, 0.5], [1, 0.5], [0, 1.0], [1, 1.0]],
	8: [[0, 0.0], [1, 0.0], [0.5, 0.25], [0, 0.5], [1, 0.5], [0.5, 0.75], [0, 1.0], [1, 1.0]],
	9: [[0, 0.0], [1, 0.0], [0, 0.33], [1, 0.33], [0.5, 0.5], [0, 0.67], [1, 0.67], [0, 1.0], [1, 1.0]],
	10: [[0, 0.0], [1, 0.0], [0.5, 0.17], [0, 0.33], [1, 0.33], [0, 0.67], [1, 0.67], [0.5, 0.83], [0, 1.0], [1, 1.0]],
}

static var _cache := {}
static var _back_tex: ImageTexture = null

static func suit_color(suit: int) -> Color:
	return RED if suit == 1 or suit == 2 else BLACK

static func texture_for(card: int) -> ImageTexture:
	if not _cache.has(card):
		_cache[card] = ImageTexture.create_from_image(make_face(card))
	return _cache[card]

static func back_texture() -> ImageTexture:
	if _back_tex == null:
		_back_tex = ImageTexture.create_from_image(make_back())
	return _back_tex

# ---------------------------------------------------------------- vlakken

static func _blank(fill: Color) -> Image:
	var img := Image.create(W, H, true, Image.FORMAT_RGBA8)
	img.fill(fill)
	return img

static func _round_corners(img: Image, radius: int) -> void:
	for cy: int in [0, H - 1]:
		for cx: int in [0, W - 1]:
			var ox := radius if cx == 0 else W - 1 - radius
			var oy := radius if cy == 0 else H - 1 - radius
			for dy in radius + 1:
				for dx in radius + 1:
					var px := cx + (dx if cx == 0 else -dx)
					var py := cy + (dy if cy == 0 else -dy)
					if Vector2(px - ox, py - oy).length() > radius + 0.5:
						img.set_pixel(px, py, Color(0, 0, 0, 0))

static func _rect_outline(img: Image, x0: int, y0: int, x1: int, y1: int, t: int, col: Color) -> void:
	for i in t:
		for x in range(x0 + i, x1 - i + 1):
			img.set_pixel(x, y0 + i, col)
			img.set_pixel(x, y1 - i, col)
		for y in range(y0 + i, y1 - i + 1):
			img.set_pixel(x0 + i, y, col)
			img.set_pixel(x1 - i, y, col)

static func make_back() -> Image:
	var img := _blank(CREAM)
	_rect_outline(img, 0, 0, W - 1, H - 1, 7, CREAM)
	for y in range(9, H - 9):
		for x in range(9, W - 9):
			var d := ((x + y) % 14 < 2) or ((x - y + 1000) % 14 < 2)
			img.set_pixel(x, y, Color(0.5, 0.07, 0.13) if not d else Color(0.38, 0.04, 0.09))
	_rect_outline(img, 9, 9, W - 10, H - 10, 3, GOLD)
	_rect_outline(img, 22, 22, W - 23, H - 23, 2, GOLD)
	# gouden ruit in het midden
	for y in range(H / 2 - 46, H / 2 + 47):
		for x in range(W / 2 - 34, W / 2 + 35):
			var u := absf(x - W / 2) / 34.0
			var v := absf(y - H / 2) / 46.0
			if u + v <= 1.0:
				img.set_pixel(x, y, GOLD if u + v > 0.8 else BURGUNDY)
	_round_corners(img, 12)
	img.generate_mipmaps()
	return img

static func make_face(card: int) -> Image:
	var rank := Card.rank(card)
	var suit := Card.suit(card)
	var col := suit_color(suit)
	var img := _blank(CREAM)
	_rect_outline(img, 6, 6, W - 7, H - 7, 2, BURGUNDY.lerp(CREAM, 0.35))
	var label := "10" if rank == 10 else (Card.RANK_CHARS[rank - 2] if rank < 10 else "JQKA"[rank - 11])
	var lw := _label_width(label, 4)
	_draw_label(img, label, 16, 14, 4, col, false)
	_draw_pip(img, 16 + lw / 2.0, 64.0, 13.0, suit, false)
	_draw_label(img, label, W - 16, H - 14, 4, col, true)
	_draw_pip(img, W - 16 - lw / 2.0, H - 64.0, 13.0, suit, true)
	if rank >= 11 and rank <= 13:
		_draw_court(img, rank, suit, col)
	elif rank == 14:
		_draw_pip(img, W / 2.0, H / 2.0, 52.0, suit, false)
	else:
		var area := Rect2(60, 50, W - 120, H - 100)
		for p in PIPS[rank]:
			_draw_pip(img, area.position.x + float(p[0]) * area.size.x, area.position.y + float(p[1]) * area.size.y, 24.0, suit, p[1] > 0.5)
	_round_corners(img, 12)
	img.generate_mipmaps()
	return img

static func _draw_court(img: Image, rank: int, suit: int, col: Color) -> void:
	var box := Rect2i(52, 52, W - 104, H - 104)
	_rect_outline(img, box.position.x, box.position.y, box.end.x, box.end.y, 3, GOLD)
	_rect_outline(img, box.position.x + 7, box.position.y + 7, box.end.x - 7, box.end.y - 7, 1, col)
	var letter := "JQK"[rank - 11]
	_draw_label(img, letter, W / 2 - 17, H / 2 - 24, 7, col, false)
	_draw_pip(img, W / 2.0, box.position.y + 24.0, 12.0, suit, false)
	_draw_pip(img, W / 2.0, box.end.y - 24.0, 12.0, suit, true)

# ---------------------------------------------------------------- tekst en pips

static func _label_width(text: String, scale: int) -> int:
	return text.length() * 6 * scale - scale

## Tekent tekst met het 5x7-bitmaplettertype. anchor = linkerbovenhoek (of, gedraaid, rechteronderhoek).
static func _draw_label(img: Image, text: String, ax: int, ay: int, scale: int, col: Color, rotated: bool) -> void:
	var cx := ax
	for ch in text:
		var rows: PackedStringArray = GLYPHS[ch].split("|")
		for ry in 7:
			for rx in 5:
				if rows[ry][rx] == "#":
					for sy in scale:
						for sx in scale:
							var x := rx * scale + sx
							var y := ry * scale + sy
							if rotated:
								img.set_pixel(clampi(cx - x - 1, 0, W - 1), clampi(ay - y - 1, 0, H - 1), col)
							else:
								img.set_pixel(clampi(cx + x, 0, W - 1), clampi(ay + y, 0, H - 1), col)
		cx += (6 * scale) * (-1 if rotated else 1)

static func _heart(x: float, y: float) -> bool:
	var a := x * x + y * y - 1.0
	return a * a * a - x * x * y * y * y <= 0.0

static func _inside(suit: int, u: float, v: float) -> bool:
	match suit:
		2:
			return _heart(u * 1.25, v * 1.2 + 0.1)
		1:
			return absf(u) / 0.72 + absf(v) <= 1.0
		3:
			if _heart(u * 1.25, -(v - 0.28) * 1.25):
				return true
			return v <= -0.15 and v >= -0.95 and absf(u) <= 0.09 + maxf(0.0, -0.45 - v) * 0.75
		_:
			if Vector2(u, v - 0.42).length() <= 0.36 or Vector2(u - 0.4, v + 0.12).length() <= 0.36 or Vector2(u + 0.4, v + 0.12).length() <= 0.36:
				return true
			return v <= 0.2 and v >= -0.95 and absf(u) <= 0.09 + maxf(0.0, -0.45 - v) * 0.75
	return false

static func _draw_pip(img: Image, cx: float, cy: float, size: float, suit: int, flip: bool) -> void:
	var col := suit_color(suit)
	var r := int(size * 1.05) + 1
	for py in range(int(cy) - r, int(cy) + r + 1):
		for px in range(int(cx) - r, int(cx) + r + 1):
			if px < 0 or py < 0 or px >= W or py >= H:
				continue
			var hit := 0
			for sy in 2:
				for sx in 2:
					var u := (px + 0.25 + sx * 0.5 - cx) / size
					var v := -(py + 0.25 + sy * 0.5 - cy) / size
					if flip:
						u = -u
						v = -v
					if _inside(suit, u, v):
						hit += 1
			if hit > 0:
				var base := img.get_pixel(px, py)
				img.set_pixel(px, py, base.lerp(col, hit / 4.0))
