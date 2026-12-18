extends Control
## Klein getekend icoon in de huisstijl (reviewpunt B41/B48): geen lettertype-glyph nodig, altijd scherp en in dezelfde
## goudkleur. Soorten: play, network, store, settings, quit, plus, check.

var kind := "play"
var color := Color(0.86, 0.68, 0.30)
var px := 22.0

func _init(p_kind := "play", p_px := 22.0, p_color := Color(0.86, 0.68, 0.30)) -> void:
	kind = p_kind
	px = p_px
	color = p_color
	custom_minimum_size = Vector2(px, px)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER

func _draw() -> void:
	var s := minf(size.x, size.y)
	if s <= 0.0:
		return
	var c := size * 0.5
	var w := maxf(1.8, s * 0.09)
	match kind:
		"play":
			var r := s * 0.42
			var tri := PackedVector2Array([c + Vector2(-r * 0.62, -r), c + Vector2(r * 0.95, 0.0), c + Vector2(-r * 0.62, r)])
			draw_colored_polygon(tri, color)
		"plus":
			var r := s * 0.34
			draw_line(c + Vector2(-r, 0), c + Vector2(r, 0), color, w, true)
			draw_line(c + Vector2(0, -r), c + Vector2(0, r), color, w, true)
		"check":
			var r := s * 0.36
			var pts := PackedVector2Array([c + Vector2(-r, r * 0.05), c + Vector2(-r * 0.25, r * 0.7), c + Vector2(r, -r * 0.65)])
			draw_polyline(pts, color, w, true)
		"network":
			var r := s * 0.36
			var a := c + Vector2(-r, -r * 0.55)
			var b := c + Vector2(r, -r * 0.55)
			var d := c + Vector2(0, r * 0.85)
			draw_line(a, d, color, w * 0.8, true)
			draw_line(b, d, color, w * 0.8, true)
			draw_line(a, b, color, w * 0.8, true)
			for p in [a, b, d]:
				draw_circle(p, w * 1.5, color)
		"store":
			var r := s * 0.36
			draw_rect(Rect2(c + Vector2(-r, -r * 0.35), Vector2(r * 2.0, r * 1.35)), color, false, w)
			draw_arc(c + Vector2(0, -r * 0.35), r * 0.5, PI, TAU, 16, color, w, true)
		"settings":
			var r := s * 0.30
			draw_arc(c, r, 0.0, TAU, 24, color, w, true)
			draw_circle(c, r * 0.28, color)
			for i in 8:
				var ang := TAU * i / 8.0
				var v := Vector2(cos(ang), sin(ang))
				draw_line(c + v * r * 1.05, c + v * r * 1.55, color, w, true)
		"quit":
			# aan/uit-symbool: bijna rond met een gat bovenin en een streep naar boven
			var r := s * 0.30
			var cc := c + Vector2(0, s * 0.04)
			draw_arc(cc, r, -PI * 0.5 + 0.42, PI * 1.5 - 0.42, 28, color, w, true)
			draw_line(c + Vector2(0, -r * 1.25), cc + Vector2(0, -r * 0.12), color, w, true)
		_:
			draw_arc(c, s * 0.36, 0.0, TAU, 24, color, w, true)
