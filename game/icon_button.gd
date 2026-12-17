extends Button
## Compacte, halfdoorzichtige iconknop voor de HUD (camera, gebaren, menu). Iconen zijn getekend (geen bestanden),
## zodat ze op elke resolutie scherp zijn. Bij hover helemaal zichtbaar.

const UiTheme = preload("ui_theme.gd")

var icon_kind := ""

func _init(kind: String = "", tip: String = "") -> void:
	icon_kind = kind
	tooltip_text = tip
	focus_mode = Control.FOCUS_NONE
	custom_minimum_size = Vector2(40, 40)
	var n := UiTheme.glow_box(Color(0.016, 0.038, 0.031, 0.66), Color(UiTheme.GOLD_DIM, 0.5), Color(0, 0, 0, 0.35), 8, 1, 20, 0)
	var h := UiTheme.glow_box(Color(UiTheme.BUTTON_HOVER, 0.92), UiTheme.GOLD, Color(0.95, 0.72, 0.3, 0.22), 8, 1, 20, 0)
	add_theme_stylebox_override("normal", n)
	add_theme_stylebox_override("hover", h)
	add_theme_stylebox_override("pressed", h)
	add_theme_stylebox_override("hover_pressed", h)
	add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	modulate.a = 0.86
	mouse_entered.connect(func(): modulate.a = 1.0)
	mouse_exited.connect(func(): modulate.a = 0.86)

func _draw() -> void:
	var c := size * 0.5
	var col := UiTheme.GOLD_BRIGHT if is_hovered() else UiTheme.CREAM
	var w := 1.6
	match icon_kind:
		"camera":
			var body := Rect2(c + Vector2(-9, -5), Vector2(18, 12))
			_rrect(body, col, w)
			draw_arc(c + Vector2(0, 1), 3.6, 0, TAU, 20, col, w, true)
			draw_polyline(PackedVector2Array([c + Vector2(-4, -5), c + Vector2(-2.5, -8), c + Vector2(2.5, -8), c + Vector2(4, -5)]), col, w, true)
		"gestures":
			draw_arc(c, 9.0, 0, TAU, 28, col, w, true)
			draw_circle(c + Vector2(-3.3, -2.5), 1.3, col)
			draw_circle(c + Vector2(3.3, -2.5), 1.3, col)
			draw_arc(c + Vector2(0, 0.5), 4.8, 0.35, PI - 0.35, 12, col, w, true)
		"menu":
			for dy in [-5.0, 0.0, 5.0]:
				draw_line(c + Vector2(-8, dy), c + Vector2(8, dy), col, w + 0.2, true)
		"log":
			for dy in [-5.0, 0.0, 5.0]:
				draw_line(c + Vector2(-5, dy), c + Vector2(8, dy), col, w, true)
				draw_circle(c + Vector2(-8, dy), 1.1, col)

func _rrect(r: Rect2, col: Color, w: float) -> void:
	var p := PackedVector2Array([r.position + Vector2(2, 0), Vector2(r.end.x - 2, r.position.y), Vector2(r.end.x, r.position.y + 2),
		Vector2(r.end.x, r.end.y - 2), Vector2(r.end.x - 2, r.end.y), Vector2(r.position.x + 2, r.end.y), Vector2(r.position.x, r.end.y - 2),
		Vector2(r.position.x, r.position.y + 2), r.position + Vector2(2, 0)])
	draw_polyline(p, col, w, true)
