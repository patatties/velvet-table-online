extends RefCounted
## Herbruikbare PKR-widgets voor de tafel-HUD: donkere glaspanelen, pillknoppen, ronde icoonknoppen, dropdowns en
## eigen getekende icoontjes (vector, geen externe assets). Alles bouwt op pkr_skin.gd.

const PkrSkin = preload("pkr_skin.gd")
const Mats = preload("res://game/materials.gd")

## Eigen getekend icoon in een vierkant vlak; past zich aan de node-maat aan.
class Glyph extends Control:
	var kind := "card"
	var col := PkrSkin.SILVER_BRIGHT
	var col2 := PkrSkin.TEAL_BRIGHT

	func _init(p_kind := "card", p_col := PkrSkin.SILVER_BRIGHT, p_col2 := PkrSkin.TEAL_BRIGHT) -> void:
		kind = p_kind
		col = p_col
		col2 = p_col2
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _draw() -> void:
		var s: float = minf(size.x, size.y) * 0.5
		if s <= 0.5:
			return
		var c := size * 0.5
		var w := maxf(1.5, s * 0.16)
		match kind:
			"menu":
				for k in 3:
					var y: float = c.y + (k - 1) * s * 0.62
					draw_line(Vector2(c.x - s * 0.85, y), Vector2(c.x + s * 0.85, y), col, w, true)
			"eye":
				var top := PackedVector2Array()
				var bot := PackedVector2Array()
				for k in 17:
					var t := float(k) / 16.0
					var x := c.x - s * 0.95 + t * s * 1.9
					var bulge := sin(t * PI) * s * 0.55
					top.append(Vector2(x, c.y - bulge))
					bot.append(Vector2(x, c.y + bulge))
				draw_polyline(top, col, w, true)
				draw_polyline(bot, col, w, true)
				draw_circle(c, s * 0.34, col2, true, -1.0, true)
				draw_circle(c, s * 0.15, Color(0, 0, 0, 0.85), true, -1.0, true)
			"camera":
				var body := Rect2(c.x - s * 0.9, c.y - s * 0.45, s * 1.8, s * 1.05)
				draw_rect(body, col, false, w)
				draw_colored_polygon(PackedVector2Array([
					Vector2(c.x - s * 0.4, c.y - s * 0.45), Vector2(c.x - s * 0.22, c.y - s * 0.8),
					Vector2(c.x + s * 0.22, c.y - s * 0.8), Vector2(c.x + s * 0.4, c.y - s * 0.45)]), col)
				draw_arc(c + Vector2(0, s * 0.08), s * 0.32, 0, TAU, 24, col2, w, true)
			"heart":
				draw_circle(c + Vector2(-s * 0.38, -s * 0.22), s * 0.46, col, true, -1.0, true)
				draw_circle(c + Vector2(s * 0.38, -s * 0.22), s * 0.46, col, true, -1.0, true)
				draw_colored_polygon(PackedVector2Array([
					Vector2(c.x - s * 0.80, c.y), Vector2(c.x + s * 0.80, c.y), Vector2(c.x, c.y + s * 0.92)]), col)
			"chat":
				var b := Rect2(c.x - s * 0.9, c.y - s * 0.72, s * 1.8, s * 1.15)
				draw_rect(b, col, false, w)
				draw_colored_polygon(PackedVector2Array([
					Vector2(c.x - s * 0.45, c.y + s * 0.43), Vector2(c.x - s * 0.72, c.y + s * 0.85),
					Vector2(c.x - s * 0.05, c.y + s * 0.43)]), col)
				for k in 3:
					draw_circle(Vector2(c.x + (k - 1) * s * 0.45, c.y - s * 0.14), w * 0.8, col2, true, -1.0, true)
			"history":
				draw_arc(c, s * 0.82, -PI * 0.5, PI * 1.15, 28, col, w, true)
				draw_line(c, c + Vector2(0, -s * 0.6), col, w, true)
				draw_line(c, c + Vector2(s * 0.42, s * 0.25), col2, w, true)
			"card":
				for k in 2:
					var r := Rect2(c.x - s * 0.62 + k * s * 0.42, c.y - s * 0.85, s * 0.95, s * 1.45)
					draw_rect(r, col, false, w)
				draw_line(c + Vector2(-s * 0.05, -s * 0.35), c + Vector2(-s * 0.05, s * 0.35), col2, w, true)
				draw_line(c + Vector2(-s * 0.35, 0), c + Vector2(s * 0.25, 0), col2, w, true)
			"chip":
				draw_arc(c, s * 0.84, 0, TAU, 32, col, w, true)
				draw_arc(c, s * 0.5, 0, TAU, 24, col2, w, true)
			"chips":
				for k in 3:
					var yy: float = c.y + s * 0.62 - k * s * 0.34
					draw_line(Vector2(c.x - s * 0.8, yy), Vector2(c.x + s * 0.8, yy), col, w * 1.2, true)
				draw_arc(c + Vector2(0, -s * 0.82), s * 0.82, PI * 0.08, PI * 0.92, 20, col2, w, true)
			"face":
				draw_arc(c, s * 0.86, 0, TAU, 32, col, w, true)
				draw_circle(c + Vector2(-s * 0.32, -s * 0.2), w * 0.85, col, true, -1.0, true)
				draw_circle(c + Vector2(s * 0.32, -s * 0.2), w * 0.85, col, true, -1.0, true)
				draw_arc(c + Vector2(0, s * 0.08), s * 0.42, PI * 0.2, PI * 0.8, 16, col2, w, true)
			"star":
				var pts := PackedVector2Array()
				for k in 10:
					var a: float = -PI * 0.5 + k * PI / 5.0
					var rr: float = s * (0.92 if k % 2 == 0 else 0.42)
					pts.append(c + Vector2(cos(a), sin(a)) * rr)
				draw_colored_polygon(pts, col2)
				pts.append(pts[0])
				draw_polyline(pts, col, w * 0.7, true)
			"trick":
				for k in 3:
					draw_circle(c + Vector2((k - 1) * s * 0.55, s * 0.5 if k == 1 else -s * 0.2), s * 0.42, col if k != 1 else col2, true, -1.0, true)
			"hand":
				draw_rect(Rect2(c.x - s * 0.55, c.y - s * 0.2, s * 0.9, s * 0.95), col, false, w)
				draw_line(c + Vector2(-s * 0.55, c.y - s * 0.2), c + Vector2(-s * 0.78, c.y - s * 0.7), col, w * 1.4, true)
				for k in 3:
					draw_line(c + Vector2(-s * 0.2 + k * s * 0.28, c.y - s * 0.2), c + Vector2(-s * 0.2 + k * s * 0.28, c.y + s * 0.3), col, w * 0.8, true)
			"arrow_up":
				draw_colored_polygon(PackedVector2Array([
					Vector2(c.x, c.y - s * 0.55), Vector2(c.x + s * 0.62, c.y + s * 0.38), Vector2(c.x - s * 0.62, c.y + s * 0.38)]), col)
			"dot":
				draw_circle(c, s * 0.55, col, true, -1.0, true)
			_:
				draw_rect(Rect2(c.x - s * 0.7, c.y - s * 0.7, s * 1.4, s * 1.4), col, false, w)

## Paneel in PKR-stijl.
static func panel(pname := "", alpha := 0.84, radius := 6, pad_x := 10, pad_y := 8) -> PanelContainer:
	var p := PanelContainer.new()
	if pname != "":
		p.name = pname
	p.add_theme_stylebox_override("panel", PkrSkin.glass(alpha, radius, pad_x, pad_y))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p

static func glyph(kind: String, col := PkrSkin.SILVER_BRIGHT, col2 := PkrSkin.TEAL_BRIGHT) -> Glyph:
	return Glyph.new(kind, col, col2)

## Tekstknop in PKR-stijl (zwart glas, zilveren rand, witte kleine caps).
static func button(text: String, cb: Callable = Callable(), min_size := Vector2(0, 30), font_size := 11) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = min_size
	b.add_theme_font_override("font", PkrSkin.caps_font(600, 0.8))
	b.add_theme_font_size_override("font_size", font_size)
	b.add_theme_color_override("font_color", PkrSkin.WHITE)
	b.add_theme_color_override("font_hover_color", PkrSkin.SILVER_BRIGHT)
	b.add_theme_color_override("font_pressed_color", PkrSkin.TEAL_BRIGHT)
	b.add_theme_color_override("font_disabled_color", Color(PkrSkin.MUTED, 0.55))
	b.add_theme_stylebox_override("normal", PkrSkin.button_box())
	b.add_theme_stylebox_override("hover", PkrSkin.button_hover_box())
	b.add_theme_stylebox_override("pressed", PkrSkin.button_pressed_box())
	b.add_theme_stylebox_override("hover_pressed", PkrSkin.button_pressed_box())
	b.add_theme_stylebox_override("disabled", PkrSkin.button_disabled_box())
	b.add_theme_stylebox_override("focus", PkrSkin.bevel(6, 2, PkrSkin.TEAL_BRIGHT))
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

## Ronde icoonknop met eigen glyph; optioneel een klein pijltje rechtsonder.
static func round_button(kind: String, tip: String, d := 38.0, with_arrow := false) -> Button:
	var b := Button.new()
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(d, d)
	b.flat = false
	b.add_theme_stylebox_override("normal", PkrSkin.round_box(d))
	b.add_theme_stylebox_override("hover", PkrSkin.round_box(d, Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT))
	b.add_theme_stylebox_override("pressed", PkrSkin.round_box(d, Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT))
	b.add_theme_stylebox_override("focus", PkrSkin.bevel(int(d * 0.5), 2, PkrSkin.TEAL_BRIGHT))
	var g := Glyph.new(kind, PkrSkin.SILVER_BRIGHT, PkrSkin.TEAL_BRIGHT)
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	g.offset_left = d * 0.2
	g.offset_top = d * 0.2
	g.offset_right = -d * 0.2
	g.offset_bottom = -d * 0.2
	b.add_child(g)
	if with_arrow:
		var ar := Label.new()
		ar.text = "▲"
		ar.add_theme_font_override("font", Mats.ui(700))
		ar.add_theme_font_size_override("font_size", 8)
		ar.add_theme_color_override("font_color", PkrSkin.SILVER)
		ar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		ar.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		ar.position = Vector2(d - 13.0, d - 12.0)
		b.add_child(ar)
	return b

## Dropdown: icoon + tekst + ▲. `items` is een lijst [id, label] of strings. `cb(id)` krijgt het id (of de index).
static func dropdown(kind: String, text: String, items: Array, cb: Callable, min_w := 188.0) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(min_w, 32)
	b.add_theme_stylebox_override("normal", PkrSkin.pill_box(PkrSkin.GLASS, PkrSkin.SILVER_EDGE, 16, 10, 4))
	b.add_theme_stylebox_override("hover", PkrSkin.pill_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 16, 10, 4))
	b.add_theme_stylebox_override("pressed", PkrSkin.pill_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 16, 10, 4))
	b.add_theme_stylebox_override("focus", PkrSkin.bevel(16, 2, PkrSkin.TEAL_BRIGHT))
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 10
	row.offset_right = -10
	row.add_theme_constant_override("separation", 7)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var g := Glyph.new(kind, PkrSkin.SILVER_BRIGHT, PkrSkin.TEAL_BRIGHT)
	g.custom_minimum_size = Vector2(16, 16)
	g.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(g)
	var l := PkrSkin.label(text, 11, PkrSkin.WHITE, 600, true, 0.8)
	l.name = "Value"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.clip_text = true
	row.add_child(l)
	var arrow := Label.new()
	arrow.text = "▲"
	arrow.add_theme_font_override("font", Mats.ui(700))
	arrow.add_theme_font_size_override("font_size", 8)
	arrow.add_theme_color_override("font_color", PkrSkin.SILVER)
	arrow.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(arrow)
	b.set_meta("value_label", l)
	var menu := PopupMenu.new()
	menu.add_theme_stylebox_override("panel", PkrSkin.glass(0.97, 4, 4, 4))
	menu.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 3, 8, 4))
	menu.add_theme_font_override("font", PkrSkin.caps_font(500, 0.5))
	menu.add_theme_font_size_override("font_size", 11)
	menu.add_theme_color_override("font_color", PkrSkin.WHITE)
	menu.add_theme_color_override("font_hover_color", PkrSkin.SILVER_BRIGHT)
	for i in items.size():
		var it = items[i]
		if it is Array:
			menu.add_item(str(it[1]), i)
		else:
			menu.add_item(str(it), i)
	menu.id_pressed.connect(func(idx: int):
		if idx >= 0 and idx < items.size():
			var it = items[idx]
			var id = it[0] if it is Array else idx
			if b.has_meta("value_label") and it is Array:
				(b.get_meta("value_label") as Label).text = str(it[1]).to_upper()
			if cb.is_valid():
				cb.call(id))
	b.add_child(menu)
	b.pressed.connect(func():
		menu.reset_size()
		menu.position = Vector2i(int(b.get_global_rect().position.x), int(b.get_global_rect().end.y + 2.0))
		menu.popup())
	b.set_meta("menu", menu)
	return b

static func set_dropdown_text(b: Button, text: String) -> void:
	if b != null and b.has_meta("value_label"):
		(b.get_meta("value_label") as Label).text = text.to_upper()

## Optie-rij: label links, ✓ of ✕ rechts; klikbaar als knop in glas.
static func option_row(text: String, on: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(268, 24)
	b.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.GLASS, 0.55), Color(PkrSkin.SILVER_EDGE, 0.35), 3, 6, 3))
	b.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.92), PkrSkin.SILVER_BRIGHT, 3, 6, 3))
	b.add_theme_stylebox_override("pressed", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.95), PkrSkin.TEAL_BRIGHT, 3, 6, 3))
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 5
	row.offset_right = -6
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(row)
	var l := PkrSkin.label(text, 10, PkrSkin.MUTED, 500, true, 0.7)
	l.name = "Text"
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(l)
	var m := PkrSkin.label("✓" if on else "✕", 11, PkrSkin.SILVER_BRIGHT if on else PkrSkin.MUTED, 700)
	m.name = "Mark"
	m.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(m)
	b.set_meta("option_text", l)
	b.set_meta("option_mark", m)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b

static func set_option(b: Button, on: bool) -> void:
	if b != null and b.has_meta("option_mark"):
		var m: Label = b.get_meta("option_mark")
		m.text = "✓" if on else "✕"
		m.add_theme_color_override("font_color", PkrSkin.SILVER_BRIGHT if on else PkrSkin.MUTED)
	if b != null:
		b.set_meta("on", on)

## Rij uit een infopaneel: kop links (kleine caps, grijs) en waarde rechts (wit).
static func info_row(label_text: String, value_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 8)
	var k := PkrSkin.label(label_text + ":", 10, PkrSkin.SILVER, 600, true, 0.8)
	k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	k.custom_minimum_size.x = 96
	k.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(k)
	var v := PkrSkin.label(value_text, 10, PkrSkin.WHITE, 600, true, 0.5)
	v.name = "Value"
	v.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.clip_text = true
	row.add_child(v)
	row.set_meta("value_label", v)
	return row

static func set_info_value(row: Control, text: String) -> void:
	if row != null and row.has_meta("value_label"):
		(row.get_meta("value_label") as Label).text = text.to_upper()

## Spelerrij in de lijst links: naam, groene statusbalk + status, stack. Actieve speler licht op.
static func player_row() -> Dictionary:
	var row := PanelContainer.new()
	row.custom_minimum_size = Vector2(272, 42)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.name = "PlayerRow"
	var sb := PkrSkin.button_box(Color(PkrSkin.GLASS, 0.72), Color(PkrSkin.SILVER_EDGE, 0.35), 4, 8, 4)
	sb.shadow_size = 3
	row.add_theme_stylebox_override("panel", sb)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(v)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(top)
	var name_l := PkrSkin.label("", 12, PkrSkin.WHITE, 600, true, 0.8)
	name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	name_l.clip_text = true
	top.add_child(name_l)
	var stack_l := PkrSkin.label("", 11, PkrSkin.SILVER_BRIGHT, 600, false, 0.4)
	stack_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	stack_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(stack_l)
	var bar_row := HBoxContainer.new()
	bar_row.add_theme_constant_override("separation", 0)
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.custom_minimum_size = Vector2(0, 5)
	v.add_child(bar_row)
	var bar := ColorRect.new()
	bar.color = PkrSkin.GREEN
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.custom_minimum_size = Vector2(0, 3)
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_child(bar)
	var status_l := PkrSkin.label("", 9, PkrSkin.GREEN, 600, true, 0.8)
	status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	status_l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_l.visible = false
	bar_row.add_child(status_l)
	return {"row": row, "sb": sb, "name": name_l, "stack": stack_l, "bar": bar, "status": status_l}

## Kaartgleuf voor het boardpaneel (leeg = donkere omtrek).
static func card_slot(size: Vector2) -> Panel:
	var p := Panel.new()
	p.custom_minimum_size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0.28)
	sb.border_color = Color(PkrSkin.SILVER_BRIGHT, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.anti_aliasing = true
	p.add_theme_stylebox_override("panel", sb)
	return p
