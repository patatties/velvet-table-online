extends CanvasLayer
## Naamplaatjes boven de spelers: klein donker glas met een gouden rand, naam (serif), stack en laatste actie.
## Wie aan de beurt is krijgt een zacht pulserende gouden rand; wie gepast heeft vervaagt. 2D-overlay, dus
## altijd scherp en leesbaar, ook in tegenlicht. Positie volgt het hoofd van de speler via de camera.

const UiTheme = preload("ui_theme.gd")
const Mats = preload("materials.gd")

const ANCHOR_Y := 1.6          # boven het hoofd (stoel-lokaal)
const EDGE := 10.0

var view
var plates: Array = []         # per stoel: Dictionary
var _t := 0.0

func setup(p_view) -> void:
	view = p_view
	layer = 5
	var root := Control.new()
	root.name = "Plates"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	for i in view.seats.size():
		plates.append(_make_plate(root))

func _make_plate(parent: Control) -> Dictionary:
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(holder)
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := UiTheme.glow_box(Color(0.035, 0.027, 0.032, 0.80), Color(UiTheme.GOLD_DIM, 0.9), Color(0, 0, 0, 0.45), 6, 1, 7, 9)
	sb.content_margin_top = 3
	sb.content_margin_bottom = 4
	panel.add_theme_stylebox_override("panel", sb)
	panel.custom_minimum_size.x = 104
	holder.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", -3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	var name_l := Label.new()
	name_l.add_theme_font_override("font", Mats.heading(700))
	name_l.add_theme_font_size_override("font_size", 17)
	name_l.add_theme_color_override("font_color", UiTheme.CREAM)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(name_l)
	var stack_l := Label.new()
	stack_l.add_theme_font_override("font", Mats.ui(500))
	stack_l.add_theme_font_size_override("font_size", 13)
	stack_l.add_theme_color_override("font_color", UiTheme.GOLD)
	stack_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(stack_l)
	# actie-label: klein pilletje onder het plaatje
	var pill := PanelContainer.new()
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var psb := UiTheme.box(Color(0.30, 0.07, 0.11, 0.92), Color(UiTheme.GOLD_DIM, 0.8), 1, 9, 8)
	psb.content_margin_top = 0
	psb.content_margin_bottom = 1
	pill.add_theme_stylebox_override("panel", psb)
	holder.add_child(pill)
	var act_l := Label.new()
	act_l.add_theme_font_override("font", Mats.ui(500))
	act_l.add_theme_font_size_override("font_size", 11)
	act_l.add_theme_color_override("font_color", UiTheme.CREAM)
	act_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pill.add_child(act_l)
	pill.visible = false
	return {"holder": holder, "panel": panel, "sb": sb, "name": name_l, "stack": stack_l, "pill": pill, "psb": psb,
		"act": act_l, "turn": false, "fade": 1.0, "fade_to": 1.0, "win": false, "shown": true, "last_act": ""}

## Werkt de inhoud bij. state: "normal", "turn", "folded", "out", "win".
func refresh(i: int, name: String, stack_text: String, action: String, state: String, visible_on: bool) -> void:
	if i < 0 or i >= plates.size():
		return
	var p: Dictionary = plates[i]
	p["shown"] = visible_on and name != ""
	p["name"].text = name
	p["stack"].text = stack_text
	p["turn"] = state == "turn"
	p["win"] = state == "win"
	p["fade_to"] = 0.42 if (state == "folded" or state == "out") else 1.0
	var act := action.to_upper() if action.length() <= 18 else action
	if act != p["last_act"]:
		p["last_act"] = act
		p["pill"].visible = act != ""
		if act != "":
			p["act"].text = act
			var pill: Control = p["pill"]
			pill.modulate.a = 0.0
			var tw := pill.create_tween()
			tw.tween_property(pill, "modulate:a", 1.0, 0.18)
	var psb: StyleBoxFlat = p["psb"]
	if state == "win":
		psb.bg_color = Color(0.80, 0.62, 0.26, 0.95)
		psb.border_color = UiTheme.GOLD_BRIGHT
		p["act"].add_theme_color_override("font_color", UiTheme.INK)
	elif action.to_lower().begins_with("all-in"):
		psb.bg_color = Color(0.45, 0.06, 0.10, 0.95)
		psb.border_color = UiTheme.GOLD
		p["act"].add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT)
	else:
		psb.bg_color = Color(0.09, 0.07, 0.07, 0.9)
		psb.border_color = Color(UiTheme.GOLD_DIM, 0.7)
		p["act"].add_theme_color_override("font_color", UiTheme.CREAM)
	p["name"].add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT if state == "win" else UiTheme.CREAM)

func _process(delta: float) -> void:
	_t += delta
	if view == null or view.camera == null:
		return
	var cam: Camera3D = view.camera
	var vp_size: Vector2 = cam.get_viewport().get_visible_rect().size
	var cine: bool = view.cinema != null and view.cinema.active
	for i in plates.size():
		var p: Dictionary = plates[i]
		var holder: Control = p["holder"]
		var root: Node3D = view.seats[i]["root"]
		var want: bool = p["shown"] and root.visible and not cine
		var world: Vector3 = root.to_global(Vector3(0, ANCHOR_Y, 0))
		if not want or cam.is_position_behind(world):
			holder.visible = false
			continue
		holder.visible = true
		var sp := cam.unproject_position(world)
		var panel: Control = p["panel"]
		var sz: Vector2 = panel.get_combined_minimum_size()
		panel.size = sz
		var pos := sp - Vector2(sz.x * 0.5, sz.y)
		pos.x = clampf(pos.x, EDGE, vp_size.x - sz.x - EDGE)
		pos.y = clampf(pos.y, EDGE + 64.0, vp_size.y - sz.y - 210.0)
		holder.position = pos.round()
		var pill: Control = p["pill"]
		if pill.visible:
			var ps: Vector2 = pill.get_combined_minimum_size()
			pill.size = ps
			pill.position = Vector2(round((sz.x - ps.x) * 0.5), sz.y - 3.0)
		# vervagen bij folden, gloed bij de beurt
		p["fade"] = lerpf(p["fade"], p["fade_to"], 1.0 - exp(-6.0 * delta))
		holder.modulate.a = p["fade"]
		var sb: StyleBoxFlat = p["sb"]
		if p["turn"]:
			var pulse := 0.5 + 0.5 * sin(_t * 3.6)
			sb.border_color = UiTheme.GOLD.lerp(UiTheme.GOLD_BRIGHT, pulse)
			sb.set_border_width_all(2)
			sb.shadow_color = Color(1.0, 0.78, 0.35, 0.22 + 0.2 * pulse)
			sb.shadow_size = 10
		elif p["win"]:
			sb.border_color = UiTheme.GOLD_BRIGHT
			sb.set_border_width_all(2)
			sb.shadow_color = Color(1.0, 0.8, 0.4, 0.35)
			sb.shadow_size = 12
		else:
			sb.border_color = Color(UiTheme.GOLD_DIM, 0.9)
			sb.set_border_width_all(1)
			sb.shadow_color = Color(0, 0, 0, 0.45)
			sb.shadow_size = 6
