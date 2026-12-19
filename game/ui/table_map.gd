extends Control
## Kleine tafelplattegrond vanuit jouw stoel (review VT-097): laat zien wie er links en rechts van je zit,
## waar de dealer zit en dat stoel 1..n met de klok mee rond de tafel staan. De hoeken komen uit dezelfde
## formule als TableView.seat_thetas, zodat de kaart klopt met wat je aan tafel in beeld krijgt.
## Sinds rec-ui (B44/B45/D86): groter, labels van 15 px en met vaste schrijfwijze (Dealer / Left of you /
## Right of you / You). Sinds R2-100: de eigen stoel is een pil "You" (geen gedeelde letter Y met Yara), de vaste dealer
## is een spelleider-tekening met het woord Dealer (geen "D"-fiche) en het ronde "D"-fiche is uitsluitend de button,
## die bij de eerste hand op stoel 0 (jouw plek) ligt.

const UiTheme = preload("res://game/ui_theme.gd")
const Dims = preload("res://game/table_dims.gd")
const SeatCam = preload("res://game/seat_cam.gd")

const FS := 15
const FS_SMALL := 15

var names: Array = []
var count := 3
var locked: Array = []
var button_seat := 0              # stoel met de dealer-button (eerste hand: stoel 0, zie core/poker_table._advance_button)

func _init() -> void:
	custom_minimum_size = Vector2(380, 186)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func set_state(p_names: Array, p_count: int, p_locked: Array = []) -> void:
	names = p_names.duplicate()
	count = clampi(p_count, 1, 5)
	locked = p_locked.duplicate()
	queue_redraw()

## De spelleider (vaste dealer) als klein figuurtje: hoofd en schouders, geen letter die met de button botst.
func _dealer_icon(pos: Vector2) -> void:
	draw_circle(pos + Vector2(0, -6), 4.2, UiTheme.GOLD_SOFT)
	draw_colored_polygon(PackedVector2Array([pos + Vector2(-7.5, 7), pos + Vector2(-5.5, 1.5), pos + Vector2(5.5, 1.5), pos + Vector2(7.5, 7)]), UiTheme.GOLD_SOFT)

## Het ronde "D"-fiche: alleen voor de button, op tafel vlak bij de stoel die de button heeft.
func _button_puck(pos: Vector2, font: Font) -> void:
	draw_circle(pos, 10.0, Color(UiTheme.INK, 0.98))
	draw_arc(pos, 10.0, 0.0, TAU, 24, UiTheme.GOLD_BRIGHT, 1.8, true)
	_text("D", pos, font, FS, UiTheme.GOLD_BRIGHT, 0, true)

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
	# PKR-tafel: 8 fysieke posities op gelijke boogafstand; bezette posities komen uit Dims.slot_indices(n).
	# Zelfde formule als TableView.seat_slot_thetas()/seat_thetas(n), zodat de plattegrond klopt met de tafel.
	var total: float = cum[steps]
	var slots: Array = []
	for k in Dims.SEAT_SLOTS:
		var s: float = total * float(k) / float(Dims.SEAT_SLOTS)
		var k2 := 0
		while k2 < steps and cum[k2 + 1] < s:
			k2 += 1
		var f := 0.0 if k2 >= steps else (s - cum[k2]) / maxf(cum[k2 + 1] - cum[k2], 1e-6)
		var theta: float = TAU * (float(k2) + f) / float(steps)
		theta = 0.0 if theta < 1e-6 else TAU - theta
		slots.append(Vector2(sin(theta), cos(theta)))
	var out: Array = []
	for s in Dims.slot_indices(n):
		out.append(slots[int(s)])
	return out

func _draw() -> void:
	var w := size.x
	var h := size.y
	var c := Vector2(w * 0.5, h * 0.53)
	var rx := w * 0.31
	var ry := h * 0.31
	# vilt en rand
	draw_style_box(UiTheme.glow_box(Color(0.035, 0.145, 0.105, 0.95), Color(UiTheme.GOLD_DIM, 0.8), Color(0, 0, 0, 0.35), 8, 1, int(ry), 0),
		Rect2(c - Vector2(rx, ry), Vector2(rx * 2.0, ry * 2.0)))
	var font := UiTheme.ui_font(500)
	var font_b := UiTheme.ui_font(600)
	var font_cap := UiTheme.ui_font(600)
	# vaste dealer als spelleider (figuurtje buiten de tafel) met het woord Dealer; geen "D"-fiche
	var dpos := c + Vector2(-14.0, -ry - 12.0)
	_dealer_icon(dpos)
	_text(tr("Dealer"), Vector2(dpos.x + 12.0, dpos.y + 4.0), font_cap, FS, UiTheme.GOLD_SOFT, -1)
	var total := clampi(count + 1, 2, 6)
	var pts := seat_points(total)
	if pts.size() > 0:
		var p0: Vector2 = pts[0]
		var pos0 := c + Vector2(p0.x * rx, p0.y * ry)
		# eigen stoel: pil met "You" (duidelijk anders dan de ronde letterfiches van de bots)
		var pill := Rect2(pos0 - Vector2(23.0, 13.0), Vector2(46.0, 26.0))
		draw_style_box(UiTheme.box(Color(UiTheme.EMERALD, 0.96), UiTheme.GOLD_BRIGHT, 2, 13, 0), pill)
		_text(tr("You"), pos0, font_b, FS, UiTheme.GOLD_BRIGHT, 0, true)
	for i in range(1, pts.size()):
		var p: Vector2 = pts[i]
		var pos := c + Vector2(p.x * rx, p.y * ry)
		var nm: String = str(names[i - 1]) if i - 1 < names.size() else ""
		var is_locked: bool = i - 1 < locked.size() and bool(locked[i - 1])
		var border: Color = UiTheme.GOLD_BRIGHT if is_locked else Color(UiTheme.GOLD_SOFT, 0.9)
		_dot(pos, 14.0, Color(UiTheme.PANEL_SOLID, 0.96), border, nm.left(1).to_upper(), font_b, FS, UiTheme.CREAM)
		if nm != "":
			if p.x > 0.45:
				_text(nm.left(10), Vector2(pos.x + 17.0, pos.y + 5.0), font, FS, UiTheme.CREAM, -1)
			elif p.x < -0.45:
				_text(nm.left(10), Vector2(pos.x - 17.0, pos.y + 5.0), font, FS, UiTheme.CREAM, 1)
			else:
				_text(nm.left(10), Vector2(pos.x, pos.y + 24.0), font, FS, UiTheme.CREAM, 0)
		if is_locked:
			_dot(pos + Vector2(12.0, -11.0), 5.0, UiTheme.GOLD, UiTheme.GOLD_BRIGHT, "", font, 8, UiTheme.INK)
	# button: het ronde "D"-fiche ligt op tafel bij de stoel die de button heeft (eerste hand: jouw stoel)
	if button_seat >= 0 and button_seat < pts.size():
		var bp: Vector2 = pts[button_seat]
		var bpos := c + Vector2(bp.x * rx, bp.y * ry)
		var toward := (c - bpos).normalized() * 27.0
		_button_puck(bpos + toward, font_b)
	# richting links/rechts naast je stoel, op de onderste regel
	var by := h - 6.0
	_text(tr("Left of you"), Vector2(c.x - 40.0, by), font_cap, FS_SMALL, UiTheme.GOLD_SOFT, 1)
	_text(tr("Right of you"), Vector2(c.x + 40.0, by), font_cap, FS_SMALL, UiTheme.GOLD_SOFT, -1)

func _dot(pos: Vector2, r: float, fill: Color, border: Color, letter: String, font: Font, fsize: int, col: Color) -> void:
	draw_circle(pos, r, fill)
	draw_arc(pos, r, 0.0, TAU, 24, border, 1.6, true)
	if letter != "":
		_text(letter, pos + Vector2(0, 0), font, fsize, col, 0, true)

## Tekent tekst met baseline; align -1 = links van x, 0 = gecentreerd op x, 1 = rechts van x.
func _text(text: String, pos: Vector2, font: Font, fsize: int, col: Color, align := 0, middle := false) -> void:
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize)
	var x := pos.x
	if align == 0:
		x -= sz.x * 0.5
	elif align == 1:
		x -= sz.x
	var y := pos.y + (sz.y * 0.32 if middle else 0.0)
	draw_string(font, Vector2(x, y), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize, col)
