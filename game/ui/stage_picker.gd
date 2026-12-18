extends VBoxContainer
## Locatiekeuze met kleine vooraf geladen voorvertoningen (review VT-102): drie kaarten met de bestaande
## stage-previews en sfeerregel, plus de huidige keuze als omlijnde kaart. Alleen UI; de stages zelf blijven
## ongewijzigd. Koppelt aan de OptionButton in het menu via het signaal selected(id).

signal selected(id: String)

const UiTheme = preload("res://game/ui_theme.gd")
const Stages = preload("res://game/stages.gd")

const PREVIEW := "res://assets/stages/preview_%s.webp"

var _buttons := {}
var _caption: Label
var _current := "yacht"

func _init() -> void:
	add_theme_constant_override("separation", 6)

func _ready() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	add_child(row)
	for id in Stages.ids():
		var b := Button.new()
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_ALL
		b.custom_minimum_size = Vector2(140, 96)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.tooltip_text = _desc(id)
		b.pressed.connect(func(): _pick(str(id), true))
		row.add_child(b)
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.add_theme_constant_override("separation", 2)
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var tex := TextureRect.new()
		tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tex.custom_minimum_size = Vector2(120, 72)
		tex.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tex.size_flags_vertical = Control.SIZE_EXPAND_FILL
		tex.clip_contents = true
		tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		var path := PREVIEW % str(id)
		tex.texture = load(path) if ResourceLoader.exists(path) else null
		v.add_child(tex)
		var nm := UiTheme.label(tr_x(Stages.title(str(id))), 12, UiTheme.CREAM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		nm.clip_text = true
		v.add_child(nm)
		_buttons[str(id)] = b
	_caption = UiTheme.label("", 14, UiTheme.GOLD_SOFT)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.custom_minimum_size.x = 520
	add_child(_caption)
	_apply()

## tr() in een zin zonder extra functies; Stages.title geeft Engelse naam.
func tr_x(s: String) -> String:
	return tr(s)

func set_selected(id: String, notify := false) -> void:
	var rid := Stages.resolve(id)
	if rid == _current and not notify:
		_apply()
		return
	_current = rid
	_apply()
	if notify:
		selected.emit(_current)

func _pick(id: String, notify: bool) -> void:
	set_selected(id, notify)

func current() -> String:
	return _current

func _desc(id: String) -> String:
	match Stages.resolve(id):
		"penthouse":
			return tr("Penthouse Lounge: evening skyline above the lounge.")
		"montecarlo":
			return tr("Monte Carlo Salon: warm lamplight in the salon.")
		_:
			return tr("Yacht at Sunset: golden-hour sun on the open deck.")

func _apply() -> void:
	if _caption == null:
		return
	_caption.text = _desc(_current)
	for id in _buttons:
		var b: Button = _buttons[id]
		b.set_pressed_no_signal(id == _current)
		var on: bool = id == _current
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(UiTheme.PANEL_SOLID, 0.78), UiTheme.GOLD_BRIGHT if on else Color(UiTheme.GOLD_DIM, 0.55), 2 if on else 1, 8, 4))
		b.add_theme_stylebox_override("hover", UiTheme.glow_box(Color(UiTheme.BUTTON_HOVER, 0.92), UiTheme.GOLD, Color(0.95, 0.72, 0.3, 0.16), 6, 1, 8, 4))
		b.add_theme_stylebox_override("pressed", UiTheme.glow_box(Color(UiTheme.EMERALD, 0.92), UiTheme.GOLD_BRIGHT, Color(0.95, 0.72, 0.3, 0.2), 6, 2, 8, 4))
