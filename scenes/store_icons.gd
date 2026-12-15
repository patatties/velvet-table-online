extends Control
## Getekende iconen voor de store (geen bestanden, op elke resolutie scherp): een per soort item, en de Laurel.

const UiTheme = preload("res://game/ui_theme.gd")

var kind := ""
var color := UiTheme.GOLD

func _init(p_kind := "", px := 40.0, p_color := UiTheme.GOLD) -> void:
	kind = p_kind
	color = p_color
	custom_minimum_size = Vector2(px, px)
	size_flags_vertical = Control.SIZE_SHRINK_CENTER
	mouse_filter = Control.MOUSE_FILTER_IGNORE

var _s := 1.0
var _o := Vector2.ZERO
var _w := 1.5

## Lijn door punten in een vak van 40 x 40.
func _line(pts: Array, closed := false) -> void:
	var a := PackedVector2Array()
	for p in pts:
		a.append(_o + Vector2(p[0], p[1]) * _s)
	if closed:
		a.append(a[0])
	draw_polyline(a, color, _w, true)

func _ring(x: float, y: float, r: float, from := 0.0, to := 360.0) -> void:
	draw_arc(_o + Vector2(x, y) * _s, r * _s, deg_to_rad(from), deg_to_rad(to), 28, color, _w, true)

func _dot(x: float, y: float, r: float) -> void:
	draw_circle(_o + Vector2(x, y) * _s, r * _s, color, true, -1.0, true)

func _leaf(x: float, y: float, dir: Vector2) -> void:
	var c := _o + Vector2(x, y) * _s
	var n := dir.orthogonal() * 2.3 * _s
	var l := dir * 5.2 * _s
	draw_colored_polygon(PackedVector2Array([c - l, c - l * 0.3 + n, c + l * 0.3 + n * 0.9, c + l, c + l * 0.3 - n * 0.9, c - l * 0.3 - n]), color)

func _draw() -> void:
	_s = minf(size.x, size.y) / 40.0
	_o = (size - Vector2(40, 40) * _s) * 0.5
	_w = maxf(1.1, 1.7 * _s)
	match kind:
		"laurel":
			for i in 4:
				var a := deg_to_rad(28.0 + i * 36.0)
				for sx in [-1.0, 1.0]:
					var p := Vector2(sx * sin(a) * 13.0, cos(a) * 13.0)
					var t := Vector2(sx * cos(a), -sin(a)).rotated(sx * 0.35)
					_leaf(20 + p.x, 20 + p.y, t)
			_ring(20, 20, 18.6)
		"updown":
			_line([[13, 11], [20, 4], [27, 11]])
			_line([[20, 5], [20, 35]])
			_line([[13, 29], [20, 36], [27, 29]])
		"leftright":
			_line([[11, 13], [4, 20], [11, 27]])
			_line([[5, 20], [35, 20]])
			_line([[29, 13], [36, 20], [29, 27]])
		"outfit":
			_line([[14, 6], [5, 12], [8, 20], [12, 18], [12, 35], [28, 35], [28, 18], [32, 20], [35, 12], [26, 6]])
			_line([[14, 6], [20, 18], [26, 6]])
			_line([[20, 18], [20, 35]])
		"pattern":
			_line([[6, 6], [34, 6], [34, 34], [6, 34]], true)
			for i in 3:
				_line([[6, 13 + i * 7], [13 + i * 7, 6]])
				_line([[34, 13 + i * 7], [13 + i * 7, 34]])
		"glasses":
			_ring(11, 21, 7)
			_ring(29, 21, 7)
			_ring(20, 21, 3, 200, 340)
			_line([[4, 20], [2, 15]])
			_line([[36, 20], [38, 15]])
		"hat":
			_line([[4, 27], [36, 27]])
			_line([[11, 27], [12, 10], [28, 10], [29, 27]])
			_line([[11.5, 22], [28.5, 22]])
		"earrings":
			for x in [12, 28]:
				_ring(x, 9, 3)
				_line([[x, 12], [x, 18]])
				_line([[x, 18], [x - 5, 26], [x, 34], [x + 5, 26]], true)
		"necklace":
			_ring(20, 8, 15, 5, 175)
			_line([[20, 23], [15, 28], [20, 35], [25, 28]], true)
		"watch":
			_ring(20, 20, 9)
			_line([[15, 12], [16, 3], [24, 3], [25, 12]])
			_line([[15, 28], [16, 37], [24, 37], [25, 28]])
			_line([[20, 14], [20, 20], [24, 22]])
		"ring":
			_ring(20, 25, 11)
			_line([[14, 10], [17, 5], [23, 5], [26, 10], [20, 15]], true)
		"bracelet":
			for i in 10:
				var a := TAU * i / 10.0
				_ring(20 + cos(a) * 13, 20 + sin(a) * 13, 3.2)
		"brooch":
			_ring(20, 20, 5)
			for i in 8:
				var a := TAU * i / 8.0
				_ring(20 + cos(a) * 11, 20 + sin(a) * 11, 3.6)
		"gloves":
			_line([[12, 35], [12, 22], [6, 15], [9, 12], [14, 17], [14, 6], [18, 6], [18, 15], [19, 4], [23, 4], [23, 15], [25, 7], [29, 8], [28, 24], [26, 35]], true)
			_line([[12, 30], [27, 30]])
		"card_guard":
			_line([[7, 12], [22, 8], [28, 30], [13, 34]], true)
			_ring(26, 20, 8)
			_ring(26, 20, 4.5)
		"trick":
			_ring(20, 13, 9)
			_ring(20, 13, 5)
			for i in 3:
				_line([[8, 27 + i * 4], [32, 27 + i * 4]])
		"emote":
			_ring(20, 20, 14)
			_dot(15, 16, 1.8)
			_dot(25, 16, 1.8)
			_ring(20, 20, 8, 25, 155)
		"celebration":
			_line([[12, 6], [28, 6], [26, 19], [20, 23], [14, 19]], true)
			_line([[20, 23], [20, 32]])
			_line([[13, 34], [27, 34]])
			_ring(10, 12, 5, 80, 280)
			_ring(30, 12, 5, -100, 100)
		_:
			_line([[20, 6], [34, 20], [20, 34], [6, 20]], true)
