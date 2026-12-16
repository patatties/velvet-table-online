extends CanvasLayer
## Kleine melding na een hand: "+14 Laurels" met de regels eronder, rechtsonder, in de groene huisstijl.
## Staat nooit in de weg: zichtbaar alleen tussen twee handen. Zodra de volgende hand wordt gedeeld of de speler aan de beurt is,
## verdwijnt hij meteen (en komt hij niet meer terug). Het paneel staat in de groep "plate_avoid", dus naamplaatjes wijken ervoor.
## Reageert op `awarded` van hand_awards.gd; verder niets, geen invoer (muis gaat erdoorheen).

const UiTheme = preload("res://game/ui_theme.gd")
const Settings = preload("res://game/settings.gd")
const Mats = preload("res://game/materials.gd")

const SHOW_AFTER := 0.9        # s na de uitslag: eerst de banner en de pot
const SHOW_FOR := 4.0
const MAX_LINES := 5
const BOTTOM := 50.0           # onderrand: rechtsonder, net boven "Click or press any key to skip" (hud.gd); tussen twee handen is daar verder niets
const MARGIN := 12.0

var root: Control
var panel: PanelContainer
var _head: Label
var _rows: VBoxContainer
var _tw: Tween
var _my_turn := false
var _gen := 0                  # elke nieuwe melding of verberg-actie maakt oudere wachtende meldingen ongeldig

## Maakt de melding voor deze tafel en koppelt hem aan awarder en controller. parent = de tafelscene.
static func attach(parent: Node, controller, awards: Node) -> CanvasLayer:
	var t: CanvasLayer = load("res://game/store/reward_toast.gd").new()
	t.name = "RewardToast"
	parent.add_child(t)
	t.bind(controller, awards)
	return t

func _ready() -> void:
	layer = 9
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = UiTheme.make()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	panel = PanelContainer.new()
	panel.name = "ToastPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_to_group("plate_avoid")
	var sb := UiTheme.glow_box(Color(UiTheme.PANEL, 0.93), Color(UiTheme.GOLD_DIM, 0.9), Color(0, 0, 0, 0.4), 10, 1, 9, 12)
	sb.content_margin_top = 6
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(v)
	_head = UiTheme.heading("", 24, UiTheme.GOLD_BRIGHT, 700)
	_head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_head)
	_rows = VBoxContainer.new()
	_rows.add_theme_constant_override("separation", 0)
	_rows.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(_rows)
	panel.visible = false
	root.resized.connect(_place)

func bind(controller, awards: Node) -> void:
	awards.awarded.connect(_on_awarded)
	controller.hand_started.connect(func(_h): hide_now())
	controller.turn_started.connect(func(_seat: int, is_human: bool, _s: float):
		_my_turn = is_human
		if is_human:
			hide_now())
	controller.turn_ended.connect(func(seat: int):
		if seat == controller.human_seat:
			_my_turn = false)

func _on_awarded(lines: Array, total: int, _hand: int) -> void:
	if total <= 0:
		return
	show_lines(lines, total)

## Toont de melding na SHOW_AFTER (tests: after = 0). lines: [{reason, amount, text}].
func show_lines(lines: Array, total: int, after := SHOW_AFTER) -> void:
	_gen += 1
	var gen := _gen
	_fill(lines, total)
	if after > 0.0:
		await get_tree().create_timer(after).timeout
		if gen != _gen:
			return
	if _my_turn:
		return
	_present(gen)

func hide_now() -> void:
	_gen += 1
	if _tw != null:
		_tw.kill()
	if panel != null:
		panel.visible = false

func is_showing() -> bool:
	return panel != null and panel.visible

## Welke regels er staan, belangrijkste eerst: mijlpaal, doel, sterke hand, knock-outs, de rest. Meer dan MAX_LINES: samengevoegd.
static func pick(lines: Array) -> Array:
	var order := {"milestone": 0, "goal": 1, "strong_hand": 2, "knockout": 3, "daily_hands": 4, "pot_won": 5, "showdown": 6, "hand_played": 7}
	var sorted := lines.duplicate()
	sorted.sort_custom(func(a, b): return order.get(a["reason"], 9) < order.get(b["reason"], 9))
	if sorted.size() <= MAX_LINES:
		return sorted
	var out: Array = sorted.slice(0, MAX_LINES - 1)
	var rest := 0
	for e in sorted.slice(MAX_LINES - 1):
		rest += int(e["amount"])
	out.append({"reason": "more", "amount": rest, "text": TranslationServer.translate("And more")})
	return out

func _fill(lines: Array, total: int) -> void:
	_head.text = TranslationServer.translate("+%d Laurels") % total
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	for e in pick(lines):
		var big: bool = e["reason"] in ["goal", "milestone"]
		var h := HBoxContainer.new()
		h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		h.add_theme_constant_override("separation", 14)
		var name_l := UiTheme.label(str(e["text"]), 14, UiTheme.GOLD if big else Color(UiTheme.CREAM, 0.9))
		name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		name_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_l.custom_minimum_size.x = 150
		h.add_child(name_l)
		var amt := UiTheme.label("+%d" % int(e["amount"]), 14, UiTheme.GOLD_BRIGHT if big else UiTheme.GOLD)
		amt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		amt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		h.add_child(amt)
		_rows.add_child(h)

## Rechts uitgelijnd op het veilige vlak van de HUD (op ultrawide niet helemaal aan de rand).
func _place() -> void:
	if panel == null or root == null:
		return
	panel.reset_size()
	var r := UiTheme.safe_rect(root.size)
	panel.position = Vector2(r.position.x + r.size.x - panel.size.x - MARGIN, root.size.y - panel.size.y - BOTTOM)

func _present(gen: int) -> void:
	panel.modulate.a = 0.0
	panel.visible = true
	panel.reset_size()
	if is_inside_tree():
		await get_tree().process_frame      # de containers rekenen hun maat pas in het volgende beeld uit
		if gen != _gen:
			return
	panel.reset_size()
	_place()
	if _tw != null:
		_tw.kill()
	var spd := 1.0 / Settings.anim_factor()
	_tw = create_tween()
	_tw.tween_property(panel, "modulate:a", 1.0, 0.3 / spd).set_trans(Tween.TRANS_SINE)
	_tw.parallel().tween_property(panel, "position:y", panel.position.y, 0.35 / spd).from(panel.position.y + 8.0).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tw.tween_interval(SHOW_FOR / spd)
	_tw.tween_property(panel, "modulate:a", 0.0, 0.6 / spd)
	_tw.tween_callback(func():
		if gen == _gen:
			panel.visible = false)
