extends CanvasLayer
## Eén ding per moment voor nieuwe spelers (review VT-116): bij aankomst waar je zit, bij het delen hoe je kijkt, na de
## eerste afgeronde hand hoe je reageert. Hooguit één hint tegelijk, bovenin in een vrije strook (boven de kaarten en
## het actiepaneel), en alleen als de tips aan staan en nog niet gezien zijn. Ervaren spelers (tips uit) krijgen niets.

const Later = preload("res://game/later.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const UiTheme = preload("res://game/ui_theme.gd")

const STEPS := {
	"seat": "You are sitting here. Your own chips are in front of you; the other players are across the table.",
	"look": "Your two cards are private. Click them or press P to look at them again; the table sees that you peeked.",
	"react": "After a hand you can react with a nod or a quick emote: press 6, 7 or 8, or G for the full wheel.",
}
const SHOW_SECS := 7.0
const TOP_Y := 74.0        # onder de potbalk/banner, boven het spelbeeld: nooit over kaarten of keuzes

static var force_enabled := -1     # tests: 1 = altijd aan, 0 = altijd uit, -1 = volgens Settings.show_tips/tips_seen

var _panel: PanelContainer
var _label: Label
var _step := ""
var _shown_once := {}
var _hide_at := -1.0
var _t := 0.0
var _order: Array = []             # stappen in volgorde (alleen voor de test)

func _ready() -> void:
	layer = 19
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()

func _build() -> void:
	_panel = PanelContainer.new()
	_panel.name = "ArrivalHint"
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.offset_top = TOP_Y
	_panel.offset_bottom = TOP_Y
	_panel.add_to_group("plate_avoid")
	_panel.add_theme_stylebox_override("panel", UiTheme.pill(Color(UiTheme.PANEL, 0.84), Color(UiTheme.GOLD_DIM, 0.5), 12, 16))
	_label = UiTheme.label("", 15, UiTheme.CREAM)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_label.custom_minimum_size.x = 560
	_panel.add_child(_label)
	_panel.visible = false
	add_child(_panel)

func enabled() -> bool:
	if Session.autoplay > 0 or Session.screenshot_path != "" or Session.hud_demo:
		return false
	if force_enabled >= 0:
		return force_enabled == 1
	return Settings.show_tips and not Settings.tips_seen

## Toon de hint van deze stap (als hij aan staat en nog niet getoond is). Een nieuwe stap vervangt de vorige: nooit twee
## tegelijk. Geeft true als de hint echt zichtbaar werd.
func show_step(step: String) -> bool:
	if not enabled() or not STEPS.has(step) or _shown_once.has(step):
		return false
	if _step != "":
		_hide()
	_shown_once[step] = true
	_order.append(step)
	_step = step
	_label.text = TranslationServer.translate(STEPS[step])
	_panel.visible = true
	_panel.modulate.a = 0.0
	_hide_at = _t + SHOW_SECS
	return true

func _hide() -> void:
	_panel.visible = false
	_step = ""

func _process(delta: float) -> void:
	_t += delta
	if _step == "" or not _panel.visible:
		return
	_panel.modulate.a = minf(1.0, _panel.modulate.a + delta * 2.5)
	if _t >= _hide_at:
		_hide()

func current_step() -> String:
	return _step

func visible_steps() -> Array:
	return _order.duplicate()

## Rechthoek van de hint in schermcoördinaten (voor de test dat hij niets anders bedekt).
func panel_rect() -> Rect2:
	return _panel.get_global_rect() if _panel != null else Rect2()
