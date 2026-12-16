extends VBoxContainer
## "At the table": de tegenstanders van de nieuwe sessie met portret en naam, en een knop voor andere gezichten.

const UiTheme = preload("res://game/ui_theme.gd")
const Lineup = preload("res://game/lineup.gd")

const CARD := Vector2(104, 112)
var names: Array = []
var _n := 3
var _cards: Array = []

func _init(count := 3) -> void:
	_n = count
	add_theme_constant_override("separation", 8)

func _ready() -> void:
	var top := HBoxContainer.new()
	var l := UiTheme.label(tr("At the table"), 20)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(l)
	var b := Button.new()
	b.text = tr("Other opponents")
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(reshuffle)
	top.add_child(b)
	add_child(top)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(row)
	for i in Lineup.MAX:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.INK, 0.9), UiTheme.GOLD_DIM, 1, 6, 3))
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 1)
		p.add_child(v)
		var pic := TextureRect.new()
		pic.custom_minimum_size = CARD
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.clip_contents = true
		v.add_child(pic)
		var nm := UiTheme.label("", 17, UiTheme.CREAM)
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
