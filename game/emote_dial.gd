extends Control
## De schijf van het emotewiel: acht vakken met een naam (en een sneltoets), het midden leeg voor uitleg. Tekent en meldt
## alleen; wat een vak doet, bepaalt wie hem gebruikt (game/emote_wheel.gd aan tafel, scenes/emote_wheel_editor.gd in de store).
## Vak 0 ligt bovenin, daarna met de klok mee. Alleen de ring zelf vangt de muis.

const UiTheme = preload("ui_theme.gd")
const Mats = preload("materials.gd")
const Items = preload("store/item_catalog.gd")

signal slot_pressed(i: int)
signal slot_hovered(i: int)                 # -1 = geen

const N := 8
const GAP := 0.018                          # halve voeg tussen twee vakken (rad)

var radius := 148.0
var inner := 50.0
var slots: Array = ["", "", "", "", "", "", "", ""]      # item-id's, "" = leeg
var shown := N                               # R2-011: aantal zichtbare vakken (5 aan tafel; de bewerker toont alle 8)
var hints: Array = []                       # sneltoets per vak (leeg = geen)
var hot := -1                               # vak onder de muis of de gekozen richting
var picked := -1                            # gekozen vak (bewerker)
var cool := 0.0                             # 1 = net gespeeld, loopt af naar 0: ring in het midden, vakken gedempt
var center_text := ""
var center_sub := ""
var empty_text := ""                        # tekst in een leeg vak

func _init(p_radius := 148.0) -> void:
	radius = p_radius
	inner = p_radius * 0.34
	custom_minimum_size = Vector2.ONE * radius * 2.0
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_exited.connect(func(): _set_hot(-1))

func _center() -> Vector2:
	return size * 0.5

## Vak bij een richting vanuit het midden.
static func slot_of(dir: Vector2, count: int = N) -> int:
	count = clampi(count, 1, N)
	return posmod(roundi((dir.angle() + PI * 0.5) / (TAU / count)), count)

static func direction(i: int, count: int = N) -> Vector2:
	return Vector2.UP.rotated(i * TAU / clampi(count, 1, N))

func slot_at(p: Vector2) -> int:
	var d := p - _center()
	return slot_of(d, shown) if d.length() >= inner and d.length() <= radius else -1

func _has_point(p: Vector2) -> bool:
	return (p - _center()).length() <= radius

func _set_hot(i: int) -> void:
	if i != hot:
		hot = i
		slot_hovered.emit(i)
		queue_redraw()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_set_hot(slot_at(event.position))
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var i := slot_at(event.position)
		if i >= 0:
			slot_pressed.emit(i)
		accept_event()

func set_cool(v: float) -> void:
	if not is_equal_approx(v, cool):
		cool = v
		queue_redraw()

static func slot_name(id: String) -> String:
	return TranslationServer.translate(Items.by_id(id).get("name", "")) if id != "" else ""

func _draw() -> void:
	var c := _center()
	draw_circle(c, radius + 4.0, Color(UiTheme.PANEL, 0.78), true, -1.0, true)
	draw_arc(c, radius + 4.0, 0, TAU, 96, Color(UiTheme.GOLD_DIM, 0.8), 1.2, true)
	for i in clampi(shown, 1, N):
		_sector(c, i)
	draw_circle(c, inner - 4.0, Color(UiTheme.INK, 0.92), true, -1.0, true)
	draw_arc(c, inner - 4.0, 0, TAU, 64, Color(UiTheme.GOLD_DIM, 0.7), 1.0, true)
	if cool > 0.0:
		draw_arc(c, inner - 4.0, -PI * 0.5, -PI * 0.5 + TAU * cool, 64, UiTheme.GOLD, 3.0, true)
	_text(center_text, c + Vector2(0, -9.0 if center_sub != "" else 0.0), 14, (inner - 8.0) * 1.9, UiTheme.GOLD, 600)
	_text(center_sub, c + Vector2(0, 11), 11, (inner - 10.0) * 1.8, Color(UiTheme.CREAM, 0.65), 400)

func _sector(c: Vector2, i: int) -> void:
	var count := clampi(shown, 1, N)
	var mid := -PI * 0.5 + i * TAU / count
	var a0 := mid - PI / count + GAP
	var a1 := mid + PI / count - GAP
	var filled: bool = slots[i] != ""
	var bg := UiTheme.BUTTON
	if i == picked:
		bg = UiTheme.EMERALD
	elif i == hot and (filled or empty_text != ""):
		bg = UiTheme.BUTTON_HOVER if cool > 0.0 else UiTheme.EMERALD_HOVER
	elif not filled:
		bg = Color(UiTheme.INK, 0.55)
	var pts := PackedVector2Array()
	for k in 13:
		pts.append(c + Vector2.from_angle(lerpf(a0, a1, k / 12.0)) * radius)
	for k in 13:
		pts.append(c + Vector2.from_angle(lerpf(a1, a0, k / 12.0)) * inner)
	draw_colored_polygon(pts, bg)
	pts.append(pts[0])
	draw_polyline(pts, UiTheme.GOLD if i in [hot, picked] else Color(UiTheme.GOLD_DIM, 0.55), 1.6 if i in [hot, picked] else 1.0, true)
	var dir := Vector2.from_angle(mid)
	var col := Color(UiTheme.CREAM, 0.45 if cool > 0.0 else 1.0)
	if filled:
		_text(slot_name(slots[i]), c + dir * radius * 0.655 + Vector2(0, 5 if i < hints.size() else 0), 13, radius * 0.5, col, 500)
	else:
		_text(empty_text, c + dir * radius * 0.66, 12, radius * 0.5, Color(UiTheme.CREAM, 0.4), 400)
	if i < hints.size() and filled:
		_text(hints[i], c + dir * radius * 0.9 + (Vector2(0, 0) if absf(dir.y) > 0.5 else Vector2(0, -22)), 11, 40, UiTheme.GOLD, 600)

## Tekst rond een punt, zo nodig over meer regels.
func _text(t: String, at: Vector2, px: int, width: float, col: Color, weight: int) -> void:
	if t == "":
		return
	var f: Font = Mats.ui(weight)
	var box := f.get_multiline_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, width, px)
	var y := at.y - box.y * 0.5 + f.get_ascent(px)
	draw_multiline_string(f, Vector2(at.x - width * 0.5, y), t, HORIZONTAL_ALIGNMENT_CENTER, width, px, -1, col)
