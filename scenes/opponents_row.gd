extends VBoxContainer
## "At the table": de tegenstanders van de nieuwe sessie met portret en naam, en een knop voor andere gezichten.
## Alleen de rij kaarten en de knop; de sectiekop staat in het menu zelf.

const UiTheme = preload("res://game/ui_theme.gd")
const Lineup = preload("res://game/lineup.gd")

const CARD := Vector2(112, 122)
var names: Array = []
var _n := 3
var _cards: Array = []

func _init(count := 3) -> void:
	_n = count
	add_theme_constant_override("separation", 8)

func _ready() -> void:
	var top := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(spacer)
	var b := Button.new()
	b.text = tr("Other opponents")
	b.add_theme_font_size_override("font_size", 14)
	b.custom_minimum_size = Vector2(150, 32)
	UiTheme.ghost_button(b)
	b.pressed.connect(reshuffle)
	top.add_child(b)
	add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	add_child(row)
	for i in Lineup.MAX:
		var p := PanelContainer.new()
		var psb := UiTheme.glow_box(Color(UiTheme.INK, 0.92), Color(UiTheme.GOLD_DIM, 0.75), Color(0, 0, 0, 0.35), 6, 1, 10, 3)
		psb.content_margin_top = 3
		psb.content_margin_bottom = 5
		p.add_theme_stylebox_override("panel", psb)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		p.add_child(v)
		var pic := TextureRect.new()
		pic.custom_minimum_size = CARD
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.clip_contents = true
		v.add_child(pic)
		var nm := UiTheme.label("", 16, UiTheme.CREAM)
		nm.add_theme_font_override("font", UiTheme.ui_font(500))
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		row.add_child(p)
		_cards.append({"box": p, "pic": pic, "name": nm})
	if names.is_empty():
		reshuffle()
	else:
		_refresh()

func reshuffle() -> void:
	names = Lineup.pick(names.slice(0, _n))
	_refresh()

## Het menu gaat open: kan de speler intussen een andere look hebben? Dan mag die niet ook als bot aan tafel.
func reopen() -> void:
	var ok := Lineup.pick()
	names = Lineup.seat_names(names, ok, Lineup.MAX)
	_refresh()

func set_count(n: int) -> void:
	_n = n
	_refresh()

## Lege plaatsen blijven als lege stoel staan, zodat het paneel niet verspringt met de schuif.
func _refresh() -> void:
	for i in _cards.size():
		var c: Dictionary = _cards[i]
		var on: bool = i < _n and i < names.size()
		c["name"].text = names[i] if on else tr("Open")
		c["pic"].texture = Lineup.portrait(names[i]) if on else null
		c["box"].modulate.a = 1.0 if on else 0.35
