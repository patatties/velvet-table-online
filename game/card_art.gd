extends RefCounted
## Kaartatlas, eigen ontwerp: crème papier, bordeaux en gouden accenten, serif-cijfers en vectorachtige symbolen.
## Alle 52 voorkanten plus de achterkant worden één keer met anti-aliasing in een SubViewport getekend
## (Control._draw) en daarna als mipmapped texture in één gedeeld materiaal gezet.
## Kaartcodering: cel = (rank-2, suit); achterkant = cel (0, 4). Suits: 0 klaveren, 1 ruiten, 2 harten, 3 schoppen.

const Card = preload("res://core/card.gd")
const Mats = preload("materials.gd")

const CW := 256
const CH := 358
const COLS := 13
const ROWS := 5
const PAPER := Color(0.962, 0.940, 0.885)
const PAPER_EDGE := Color(0.90, 0.87, 0.80)
const RED := Color(0.70, 0.07, 0.13)
const BLACK := Color(0.09, 0.08, 0.11)
const GOLD := Color(0.78, 0.60, 0.24)
const BURGUNDY := Color(0.40, 0.05, 0.10)
const BURGUNDY_DARK := Color(0.27, 0.03, 0.07)

static var _mat: ShaderMaterial = null
static var _building := false
static var ready_flag := false

static func suit_color(suit: int) -> Color:
	return RED if suit == 1 or suit == 2 else BLACK

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://game/shaders/card.gdshader")
	return _mat

static func cell_for(card: int) -> Vector2:
	return Vector2(Card.rank(card) - 2, Card.suit(card))

static func back_cell() -> Vector2:
	return Vector2(0, 4)

## Start het tekenen van de atlas (eenmalig). `host` moet in de scene staan.
static func ensure(host: Node) -> void:
	if _building or ready_flag:
		return
	_building = true
	material()
	if DisplayServer.get_name() == "headless":
		return
	_build(host)

static func _build(host: Node) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(CW * COLS, CH * ROWS)
	vp.transparent_bg = false
	vp.msaa_2d = Viewport.MSAA_8X
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	vp.disable_3d = true
	var painter := Control.new()
	painter.size = Vector2(vp.size)
	painter.draw.connect(func(): _paint(painter))
	vp.add_child(painter)
	host.add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	if img != null and not img.is_empty():
		img.generate_mipmaps()
		_mat.set_shader_parameter("atlas", ImageTexture.create_from_image(img))
		ready_flag = true
	vp.queue_free()

# ---------------------------------------------------------------- tekenen

static func _paint(c: Control) -> void:
	for suit in 4:
		for rank in range(2, 15):
			_cell_origin = Vector2((rank - 2) * CW, suit * CH)
			c.draw_set_transform(_cell_origin, 0.0, Vector2.ONE)
			_face(c, rank, suit)
	c.draw_set_transform(Vector2(0, 4 * CH), 0.0, Vector2.ONE)
	_back(c)
	c.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _rr(c: Control, rect: Rect2, fill: Color, radius: int, border: Color, bw: int) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	s.anti_aliasing_size = 1.0
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	s.draw(c.get_canvas_item(), rect)

static func _face(c: Control, rank: int, suit: int) -> void:
	var col := suit_color(suit)
	c.draw_rect(Rect2(0, 0, CW, CH), PAPER)
	# zachte rand en dubbele lijst
	_rr(c, Rect2(7, 7, CW - 14, CH - 14), Color(0, 0, 0, 0), 20, PAPER_EDGE, 3)
	_rr(c, Rect2(15, 15, CW - 30, CH - 30), Color(0, 0, 0, 0), 12, BURGUNDY.lerp(PAPER, 0.55), 2)
	var label: String = "10" if rank == 10 else ("JQKA"[rank - 11] if rank >= 11 else str(rank))
	# hoekindex linksboven en (gedraaid) rechtsonder
	for k in 2:
		if k == 0:
			c.draw_set_transform(c_origin(c, 0.0), 0.0, Vector2.ONE)
		else:
			c.draw_set_transform(c_origin(c, 1.0), PI, Vector2.ONE)
		_corner(c, label, suit, col)
	c.draw_set_transform(c_origin(c, 0.0), 0.0, Vector2.ONE)
	if rank >= 11 and rank <= 13:
		_court(c, rank, suit, col)
	elif rank == 14:
		_ace(c, suit, col)
	else:
		_pips(c, rank, suit, col)

# Houdt de celoorsprong bij zodat gedraaide hoeken binnen dezelfde cel blijven.
static var _cell_origin := Vector2.ZERO
static func c_origin(c: Control, flipped: float) -> Vector2:
	# de huidige transform is (cel-oorsprong, 0); lees hem terug uit de statische waarde
	return _cell_origin + Vector2(CW, CH) * flipped

static func _corner(c: Control, label: String, suit: int, col: Color) -> void:
	var font := Mats.serif_bold()
	var fs := 74 if label.length() == 1 else 60
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var cx := 44.0
	c.draw_string(font, Vector2(cx - w * 0.5, 82), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	_suit(c, suit, Vector2(cx, 118), 17.0, col, false)

static func _pips(c: Control, rank: int, suit: int, col: Color) -> void:
	var layouts := {
		2: [[0.5, 0.0], [0.5, 1.0]],
		3: [[0.5, 0.0], [0.5, 0.5], [0.5, 1.0]],
		4: [[0, 0.0], [1, 0.0], [0, 1.0], [1, 1.0]],
		5: [[0, 0.0], [1, 0.0], [0.5, 0.5], [0, 1.0], [1, 1.0]],
		6: [[0, 0.0], [1, 0.0], [0, 0.5], [1, 0.5], [0, 1.0], [1, 1.0]],
		7: [[0, 0.0], [1, 0.0], [0.5, 0.25], [0, 0.5], [1, 0.5], [0, 1.0], [1, 1.0]],
		8: [[0, 0.0], [1, 0.0], [0.5, 0.25], [0, 0.5], [1, 0.5], [0.5, 0.75], [0, 1.0], [1, 1.0]],
		9: [[0, 0.0], [1, 0.0], [0, 0.333], [1, 0.333], [0.5, 0.5], [0, 0.667], [1, 0.667], [0, 1.0], [1, 1.0]],
		10: [[0, 0.0], [1, 0.0], [0.5, 0.167], [0, 0.333], [1, 0.333], [0, 0.667], [1, 0.667], [0.5, 0.833], [0, 1.0], [1, 1.0]],
	}
	var area := Rect2(80, 66, CW - 160, CH - 132)
	for p in layouts[rank]:
		var pos := Vector2(area.position.x + float(p[0]) * area.size.x, area.position.y + float(p[1]) * area.size.y)
		var flip: bool = p[1] > 0.5
		_suit(c, suit, pos, 29.0, col, flip)

static func _ace(c: Control, suit: int, col: Color) -> void:
	var ctr := Vector2(CW * 0.5, CH * 0.5)
	_suit(c, suit, ctr, 66.0, col, false)
	c.draw_arc(ctr, 98.0, 0.0, TAU, 96, GOLD, 2.5, true)
	c.draw_arc(ctr, 106.0, 0.0, TAU, 96, GOLD.lerp(PAPER, 0.4), 1.2, true)
	for i in 16:
		var a := TAU * i / 16.0
		var p := ctr + Vector2(cos(a), sin(a)) * 114.0
		_diamond(c, p, 5.0, GOLD)

static func _court(c: Control, rank: int, suit: int, col: Color) -> void:
	var box := Rect2(70, 64, CW - 140, CH - 128)
	_rr(c, box, col.lerp(PAPER, 0.93), 10, GOLD, 4)
	_rr(c, box.grow(-9), Color(0, 0, 0, 0), 6, col.lerp(PAPER, 0.35), 1)
	# diagonale scheiding in twee tinten
	var pts := PackedVector2Array([box.position + Vector2(9, 9), Vector2(box.end.x - 9, box.position.y + 9), Vector2(box.position.x + 9, box.end.y - 9)])
	c.draw_colored_polygon(pts, col.lerp(PAPER, 0.88))
	var mid := Vector2(CW * 0.5, CH * 0.5)
	var letter: String = "JQK"[rank - 11]
	var font := Mats.serif_bold()
	var fs := 128
	var sz := font.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	c.draw_string_outline(font, mid + Vector2(-sz.x * 0.5, sz.y * 0.28), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, GOLD.lerp(PAPER, 0.3))
	c.draw_string(font, mid + Vector2(-sz.x * 0.5, sz.y * 0.28), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	# kroon / diadeem boven en onder
	for k in 2:
		if k == 0:
			_crown(c, Vector2(mid.x, box.position.y + 36), rank, col)
			_suit(c, suit, Vector2(box.position.x + 28, box.position.y + 30), 11.0, col, false)
			_suit(c, suit, Vector2(box.end.x - 28, box.position.y + 30), 11.0, col, false)
		else:
			_crown(c, Vector2(mid.x, box.end.y - 36), rank, col, true)
			_suit(c, suit, Vector2(box.position.x + 28, box.end.y - 30), 11.0, col, true)
			_suit(c, suit, Vector2(box.end.x - 28, box.end.y - 30), 11.0, col, true)

static func _crown(c: Control, at: Vector2, rank: int, col: Color, flip := false) -> void:
	var s := -1.0 if flip else 1.0
	var pts := PackedVector2Array()
	if rank == 13:      # koning: vijf punten
		pts = PackedVector2Array([Vector2(-26, 12), Vector2(-26, -4), Vector2(-14, 4), Vector2(-7, -12), Vector2(0, 2), Vector2(7, -12), Vector2(14, 4), Vector2(26, -4), Vector2(26, 12)])
	elif rank == 12:    # dame: diadeem met drie parels
		pts = PackedVector2Array([Vector2(-22, 12), Vector2(-22, 2), Vector2(-11, 8), Vector2(0, -6), Vector2(11, 8), Vector2(22, 2), Vector2(22, 12)])
	else:               # boer: veer / baret
		pts = PackedVector2Array([Vector2(-20, 12), Vector2(-16, 0), Vector2(-4, -6), Vector2(14, -10), Vector2(22, -2), Vector2(12, 4), Vector2(18, 12)])
	var out := PackedVector2Array()
	for p in pts:
		out.append(at + Vector2(p.x, p.y * s))
	c.draw_colored_polygon(out, GOLD)
	c.draw_polyline(out, col.lerp(GOLD, 0.2), 1.6, true)
	if rank != 11:
		for dx in [-14.0, 0.0, 14.0] if rank == 12 else [-26.0, -7.0, 7.0, 26.0]:
			c.draw_circle(at + Vector2(dx, (-12.0 if rank == 13 else -8.0) * s), 3.0, col)

static func _diamond(c: Control, p: Vector2, r: float, col: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array([p + Vector2(0, -r), p + Vector2(r * 0.7, 0), p + Vector2(0, r), p + Vector2(-r * 0.7, 0)]), col)

static func _back(c: Control) -> void:
	c.draw_rect(Rect2(0, 0, CW, CH), PAPER)
	_rr(c, Rect2(10, 10, CW - 20, CH - 20), BURGUNDY, 16, BURGUNDY_DARK, 2)
	var inner := Rect2(26, 26, CW - 52, CH - 52)
	# ruitpatroon, geknipt op de binnenrand
	var step := 22.0
	var n := int((inner.size.x + inner.size.y) / step) + 1
	for i in n:
		var d := i * step
		# lijn x + y = d (relatief aan inner), geknipt
		var a := Vector2(clampf(d, 0, inner.size.x), maxf(0.0, d - inner.size.x))
		var b := Vector2(maxf(0.0, d - inner.size.y), clampf(d, 0, inner.size.y))
		if a != b:
			c.draw_line(inner.position + a, inner.position + b, BURGUNDY_DARK.lerp(GOLD, 0.25), 1.2, true)
		# lijn x - y = d - inner.size.y
		var a2 := Vector2(clampf(inner.size.x - d, 0, inner.size.x), maxf(0.0, d - inner.size.x))
		var b2 := Vector2(maxf(0.0, inner.size.x - d + inner.size.y), clampf(d, 0, inner.size.y))
		if a2 != b2:
			c.draw_line(inner.position + a2, inner.position + b2, BURGUNDY_DARK.lerp(GOLD, 0.25), 1.2, true)
	_rr(c, inner, Color(0, 0, 0, 0), 8, GOLD, 3)
	_rr(c, inner.grow(-8), Color(0, 0, 0, 0), 5, GOLD.lerp(BURGUNDY, 0.4), 1)
	var ctr := Vector2(CW * 0.5, CH * 0.5)
	c.draw_circle(ctr, 66.0, BURGUNDY_DARK)
	c.draw_arc(ctr, 66.0, 0.0, TAU, 96, GOLD, 3.0, true)
	c.draw_arc(ctr, 58.0, 0.0, TAU, 96, GOLD.lerp(BURGUNDY, 0.3), 1.2, true)
	# rozet van twaalf bloemblaadjes
	for i in 12:
		var a := TAU * i / 12.0
		var pts := PackedVector2Array()
		for j in 25:
			var t := TAU * j / 24.0
			var local := Vector2(cos(t) * 8.0 + 24.0, sin(t) * 22.0 * 0.0 + sin(t) * 6.5)
			pts.append(ctr + local.rotated(a))
		c.draw_polyline(pts, GOLD, 1.8, true)
	c.draw_circle(ctr, 9.0, GOLD)
	c.draw_circle(ctr, 5.0, BURGUNDY_DARK)
	for i in 4:
		var a := PI * 0.25 + TAU * i / 4.0
		_diamond(c, ctr + Vector2(cos(a), sin(a)) * 46.0, 5.0, GOLD)
	# hoekjes
	for sx in [0.0, 1.0]:
		for sy in [0.0, 1.0]:
			var p := inner.position + Vector2(sx * inner.size.x, sy * inner.size.y) + Vector2(1 - 2 * sx, 1 - 2 * sy) * 20.0
			c.draw_circle(p, 5.0, GOLD)

# ---------------------------------------------------------------- symbolen

static func _suit(c: Control, suit: int, at: Vector2, size: float, col: Color, flip: bool) -> void:
	var s := -1.0 if flip else 1.0
	match suit:
		2: c.draw_colored_polygon(_heart_pts(at, size, s), col)
		1: c.draw_colored_polygon(_diamond_pts(at, size, s), col)
		3:
			c.draw_colored_polygon(_heart_pts(at + Vector2(0, -size * 0.12 * s), size * 0.98, -s), col)
			c.draw_colored_polygon(_stem(at, size, s), col)
		_:
			var r := size * 0.37
			c.draw_circle(at + Vector2(0, -size * 0.38 * s), r, col)
			c.draw_circle(at + Vector2(-size * 0.40, size * 0.14 * s), r, col)
			c.draw_circle(at + Vector2(size * 0.40, size * 0.14 * s), r, col)
			c.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -size * 0.34 * s), at + Vector2(-size * 0.28, size * 0.14 * s), at + Vector2(size * 0.28, size * 0.14 * s)]), col)
			c.draw_colored_polygon(_stem(at, size, s), col)

static func _heart_pts(at: Vector2, size: float, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var n := 72
	for i in n:
		var t := TAU * i / n
		var x := 16.0 * pow(sin(t), 3.0)
		var y := 13.0 * cos(t) - 5.0 * cos(2.0 * t) - 2.0 * cos(3.0 * t) - cos(4.0 * t)
		pts.append(at + Vector2(x / 17.0 * size * 0.95, (-y + 2.0) / 17.0 * size * s))
	return pts

static func _diamond_pts(at: Vector2, size: float, s: float) -> PackedVector2Array:
	var w := size * 0.72
	var h := size * 1.0
	var pts := PackedVector2Array()
	var corners := [Vector2(0, -h), Vector2(w, 0), Vector2(0, h), Vector2(-w, 0)]
	for i in 4:
		var a: Vector2 = corners[i]
		var b: Vector2 = corners[(i + 1) % 4]
		pts.append(at + Vector2(a.x, a.y * s))
		var m := (a + b) * 0.5 * 0.93
		pts.append(at + Vector2(m.x, m.y * s))
	return pts

static func _stem(at: Vector2, size: float, s: float) -> PackedVector2Array:
	var pts := PackedVector2Array([Vector2(-size * 0.07, size * 0.1), Vector2(size * 0.07, size * 0.1), Vector2(size * 0.09, size * 0.5), Vector2(size * 0.3, size * 0.92), Vector2(-size * 0.3, size * 0.92), Vector2(-size * 0.09, size * 0.5)])
	var out := PackedVector2Array()
	for p in pts:
		out.append(at + Vector2(p.x, p.y * s))
	return out
