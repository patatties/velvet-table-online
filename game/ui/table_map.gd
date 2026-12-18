extends Control
## Kleine tafelplattegrond vanuit jouw stoel (review VT-097): laat zien wie er links en rechts van je zit,
## waar de dealer zit en dat stoel 1..n met de klok mee rond de tafel staan. De hoeken komen uit dezelfde
## formule als TableView.seat_thetas, zodat de kaart klopt met wat je aan tafel in beeld krijgt.

const UiTheme = preload("res://game/ui_theme.gd")
const Dims = preload("res://game/table_dims.gd")
const SeatCam = preload("res://game/seat_cam.gd")

var names: Array = []
var count := 3
var locked: Array = []

func _init() -> void:
	custom_minimum_size = Vector2(340, 148)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_state(p_names: Array, p_count: int, p_locked: Array = []) -> void:
	names = p_names.duplicate()
	count = clampi(p_count, 1, 5)
	locked = p_locked.duplicate()
	queue_redraw()

## Genormeerde stoelposities (x rechts, y omlaag) voor `players` spelers (0 = jij, 1..n = tegenstanders).
## Zelfde hoeken als TableView.seat_thetas, met de tafelmaat van Dims.table_size.
static func seat_points(players: int) -> Array:
	var n := clampi(players, 2, 6)
	var tsz := Dims.table_size(n)
	var a := tsz.x + Dims.SEAT_RIM
	var b := tsz.y + Dims.SEAT_RIM
	var steps := 720
	var cum := PackedFloat32Array([0.0])
	var prev := Vector2(0.0, b)
	for k in range(1, steps + 1):
		var th := TAU * k / steps
		var p := Vector2(a * sin(th), b * cos(th))
		cum.append(cum[k - 1] + p.distance_to(prev))
		prev = p
	var half: float = cum[steps] * 0.5
	var others := n - 1
	var k_r := (others + 1) / 2
	var k_l := others - k_r
	var arcs: Array = [0.0]
	var gap := SeatCam.gap(n)
	for j in range(1, k_r + 1):
		arcs.append(half - SeatCam.arc_of(k_r - j + 1, k_r, gap))
	for j in range(1, k_l + 1):
		arcs.append(half + SeatCam.arc_of(j, k_l, gap))
	var out: Array = []
	var k2 := 0
	for sv in arcs:
		var s: float = sv
		while k2 < steps and cum[k2 + 1] < s:
			k2 += 1
		var f := 0.0 if k2 >= steps else (s - cum[k2]) / maxf(cum[k2 + 1] - cum[k2], 1e-6)
		var theta: float = TAU * (k2 + f) / steps
		theta = 0.0 if theta < 1e-6 else TAU - theta
		out.append(Vector2(sin(theta), cos(theta)))
	return out

func _draw() -> void:
	var w := size.x
	var h := size.y
	var c := Vector2(w * 0.5, h * 0.5 + 4.0)
	var rx := w * 0.32
	var ry := h * 0.34
	# vilt en rand
	draw_style_box(UiTheme.glow_box(Color(0.035, 0.145, 0.105, 0.95), Color(UiTheme.GOLD_DIM, 0.8), Color(0, 0, 0, 0.35), 8, 1, int(ry), 0),
		Rect2(c - Vector2(rx, ry), Vector2(rx * 2.0, ry * 2.0)))
	var font := UiTheme.ui_font(500)
	var font_b := UiTheme.ui_font(600)
	# dealer boven, jij onder
	_dot(c + Vector2(0, -ry * 1.10), 10.0, Color(UiTheme.PANEL_SOLID, 0.95), UiTheme.GOLD, "D", font_b, 11, UiTheme.GOLD_BRIGHT)
	_label(tr("Dealer"), c + Vector2(0, -ry * 1.10 - 24.0), font, 11, UiTheme.GOLD_SOFT)
	var total := clampi(count + 1, 2, 6)
	var pts := seat_points(total)
	if total > 0 and pts.size() > 0:
		var p0: Vector2 = pts[0]
		var pos0 := c + Vector2(p0.x * rx, p0.y * ry)
		_dot(pos0, 14.0, Color(UiTheme.EMERALD, 0.95), UiTheme.GOLD_BRIGHT, tr("You").left(1), font_b, 12, UiTheme.GOLD_BRIGHT)
		_label(tr("You"), pos0 + Vector2(0, 23.0), font, 12, UiTheme.GOLD_BRIGHT)
	for i in range(1, pts.size()):
		var p: Vector2 = pts[i]
		var pos := c + Vector2(p.x * rx, p.y * ry)
		var nm: String = str(names[i - 1]) if i - 1 < names.size() else ""
		var is_locked: bool = i - 1 < locked.size() and bool(locked[i - 1])
		var border: Color = UiTheme.GOLD_BRIGHT if is_locked else Color(UiTheme.GOLD_SOFT, 0.85)
		_dot(pos, 13.0, Color(UiTheme.PANEL_SOLID, 0.96), border, nm.left(1).to_upper(), font_b, 12, UiTheme.CREAM)
		if nm != "":
			var outward := 20.0 if p.y >= 0.0 else -25.0
			_label(nm.left(9), pos + Vector2(0, outward), font, 11, UiTheme.CREAM)
		if is_locked:
			_dot(pos + Vector2(12.0, -10.0), 5.0, UiTheme.GOLD, UiTheme.GOLD_BRIGHT, "", font, 8, UiTheme.INK)
	# richting links/rechts naast je stoel voor de zekerheid
	_label(tr("left of you"), c + Vector2(-rx * 0.75, ry * 0.86), font, 10, UiTheme.TEXT_DIM)
	_label(tr("right of you"), c + Vector2(rx * 0.75, ry * 0.86), font, 10, UiTheme.TEXT_DIM)

func _dot(pos: Vector2, r: float, fill: Color, border: Color, letter: String, font: Font, fsize: int, col: Color) -> void:
	draw_circle(pos, r, fill)
	draw_arc(pos, r, 0.0, TAU, 24, border, 1.5, true)
	if letter != "":
		_center_text(pos, letter, font, fsize, col)

func _label(text: String, pos: Vector2, font: Font, fsize: int, col: Color) -> void:
	_center_text(pos, text, font, fsize, col)

func _center_text(pos: Vector2, text: String, font: Font, fsize: int, col: Color) -> void:
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	draw_string(font, pos + Vector2(-sz.x * 0.5, sz.y * 0.32), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
