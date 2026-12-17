extends Control
## Ring langs de rand van een paneel (afgeronde rechthoek) die laat zien wie aan de beurt is.
## Met een beurttijd (`start(seconds)`): de ring loopt vanaf boven-midden met de klok mee leeg en kleurt
## naar rood als de tijd bijna op is. Zonder beurttijd (seconds <= 0): een rustig pulserende volle ring.

const UiTheme = preload("ui_theme.gd")

var radius := 9.0
var width := 2.5
var _total := 0.0
var _deadline_ms := 0
var _t := 0.0

func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func start(seconds: float) -> void:
	_total = seconds
	_deadline_ms = Time.get_ticks_msec() + int(seconds * 1000.0)
	_t = 0.0
	visible = true
	queue_redraw()

func stop() -> void:
	visible = false

## 1 = vol, 0 = tijd op; -1 = geen beurttijd (pulseren).
func fraction() -> float:
	var now := _paused_at if _paused_at != 0 else Time.get_ticks_msec()
	if _total <= 0.0:
		return -1.0
	return clampf((_deadline_ms - now) / (_total * 1000.0), 0.0, 1.0)

func _process(delta: float) -> void:
	if visible:
		_t += delta
		queue_redraw()

func _draw() -> void:
	var pts := _perimeter(Rect2(Vector2.ZERO, size), radius)
	var f := fraction()
	if f < 0.0:
		var pulse := 0.5 + 0.5 * sin(_t * 3.4)
		draw_polyline(pts, Color(UiTheme.GOLD_BRIGHT, 0.10 + 0.10 * pulse), width + 6.0, true)
		draw_polyline(pts, Color(UiTheme.GOLD_BRIGHT, 0.45 + 0.55 * pulse), width, true)
		return
	draw_polyline(pts, Color(0, 0, 0, 0.45), width + 1.0, true)
	var col := UiTheme.GOLD_BRIGHT
	if f < 0.25:
		col = Color(0.95, 0.32, 0.26).lerp(UiTheme.GOLD_BRIGHT, f / 0.25 * 0.4)
		col.a = 0.75 + 0.25 * sin(_t * 10.0)
	var part := _partial(pts, f)
	if part.size() >= 2:
		draw_polyline(part, Color(col.r, col.g, col.b, col.a * 0.18), width + 6.0, true)
		draw_polyline(part, col, width, true)

## Omtrek van een afgeronde rechthoek, beginnend boven-midden, met de klok mee, gesloten.
static func _perimeter(r: Rect2, rad: float) -> PackedVector2Array:
	rad = minf(rad, minf(r.size.x, r.size.y) * 0.5)
	var out := PackedVector2Array()
	var cx := r.position.x + r.size.x * 0.5
	out.append(Vector2(cx, r.position.y))
	var corners := [
		[Vector2(r.end.x - rad, r.position.y + rad), -PI * 0.5],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[Vector2(r.position.x + rad, r.position.y + rad), PI],
	]
	for c in corners:
		for k in 7:
			var a: float = c[1] + PI * 0.5 * k / 6.0
			out.append(c[0] + Vector2(cos(a), sin(a)) * rad)
	out.append(Vector2(cx, r.position.y))
	return out

static func _partial(pts: PackedVector2Array, f: float) -> PackedVector2Array:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	var want := total * f
	var out := PackedVector2Array([pts[0]])
	var acc := 0.0
	for i in range(1, pts.size()):
		var seg := pts[i].distance_to(pts[i - 1])
		if acc + seg >= want:
			out.append(pts[i - 1].lerp(pts[i], (want - acc) / maxf(seg, 0.001)))
			return out
		acc += seg
		out.append(pts[i])
	return out

var _paused_at := 0

## Beurttimer stilzetten (spelmenu open): de ring staat stil en loopt daarna door waar hij stond.
func pause(on: bool) -> void:
	if on and _paused_at == 0:
		_paused_at = Time.get_ticks_msec()
	elif not on and _paused_at != 0:
		_deadline_ms += Time.get_ticks_msec() - _paused_at
		_paused_at = 0
		queue_redraw()
