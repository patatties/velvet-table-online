extends VBoxContainer
## Regel over de fichebalans van het actieve personage: waarmee je aanschuift, of (blut) de knop voor gratis fiches. Staat bij
## New Session, Play on LAN en op het eindscherm aan tafel. `gate`: knoppen die pas werken als er fiches zijn.
## In testmodus en autoplay (Roster.counts()) telt de balans niet en is de regel weg.

const UiTheme = preload("res://game/ui_theme.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Roster = preload("res://game/store/roster.gd")

var want := Callable()            # () -> int: startstack; niet gezet = alleen de balans tonen
var gate: Array = []
var usual := Callable()           # () -> int: de startstack van de vorige tafel; is `want` lager, dan staat dat erbij
var _text: Label
var _free: Button

func _init(p_want := Callable(), p_gate: Array = []) -> void:
	want = p_want
	gate = p_gate
	add_theme_constant_override("separation", 8)
	_text = UiTheme.label("", 17, UiTheme.CREAM)
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_text)
	_free = free_button()
	add_child(_free)

func _ready() -> void:
	Roster.current().changed.connect(refresh)
	visibility_changed.connect(refresh)
	refresh()

## De knop zelf; ook in het hoofdmenu.
static func free_button() -> Button:
	var b := Button.new()
	b.text = TranslationServer.translate("Get %s free chips") % ChipStack.format_amount(Roster.START_CHIPS)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.custom_minimum_size = Vector2(250, 44)
	UiTheme.tint_button(b, UiTheme.EMERALD, UiTheme.EMERALD_HOVER, UiTheme.GOLD)
	b.pressed.connect(func(): Roster.current().refill())
	return b

func refresh() -> void:
	var r = Roster.current()
	visible = Roster.counts()
	if not Roster.counts():
		return
	var who: String = r.name_of()
	var have: int = r.chips()
	var amount := ChipStack.format_amount(have)
	var w: int = want.call() if want.is_valid() else 0
	_free.visible = r.broke()
	_text.add_theme_color_override("font_color", UiTheme.CREAM)
	if r.broke():
		_text.text = tr("%s is out of chips.") % who
	elif have == 0:
		_text.text = tr("All of %s's chips are at another table.") % who
	elif w <= 0:
		_text.text = tr("%s has %s chips.") % [who, amount]
	elif have < w:
		_text.text = tr("%s sits down with everything: %s chips.") % [who, amount]
		_text.add_theme_color_override("font_color", UiTheme.GOLD_BRIGHT)
	else:
		_text.text = tr("%s sits down with %s of %s chips.") % [who, ChipStack.format_amount(w), amount]
	if have > 0 and w > 0 and usual.is_valid() and w < usual.call():
		_text.text += "\n" + tr("The next table is smaller to match: %s each.") % ChipStack.format_amount(w)
	if r.unsaved():
		_text.text += "\n" + tr("Not saved yet, trying again...")
	for b in gate:
		b.disabled = have == 0
