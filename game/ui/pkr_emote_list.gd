extends PanelContainer
## PKR-emotelijst aan tafel: één verticale lijst met tekst/reacties/gebaren/trucs en stemmingen, gekoppeld aan de
## bestaande Social-emotes en trucs. Vervangt het taartpuntwiel in de tafel-HUD; de vijf ronde icoonknoppen openen
## telkens een groep. Toetsen: E/G openen of sluiten, 1-5 stemming, 6-0 de basisemotes.

const PkrSkin = preload("pkr_skin.gd")
const Widgets = preload("pkr_widgets.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const Settings = preload("res://game/settings.gd")
const Mats = preload("res://game/materials.gd")

signal emote_chosen(e: int)
signal mood_chosen(m: int)

const GROUPS := [
	{"id": "emotes", "title": "Emotes", "glyph": "face", "lo": 0, "hi": 4},
	{"id": "tricks", "title": "Tricks", "glyph": "trick", "lo": 100, "hi": 199},
	{"id": "social", "title": "Social", "glyph": "chat", "lo": 200, "hi": 299},
	{"id": "celebrations", "title": "Celebrations", "glyph": "star", "lo": 300, "hi": 399},
	{"id": "moods", "title": "Moods", "glyph": "heart", "lo": -1, "hi": -1},
]

const BASE_KEYS := [KEY_6, KEY_7, KEY_8, KEY_9, KEY_0]

var others := Callable()
var group := "emotes"
var header: Label
var list_box: VBoxContainer
var scroll: ScrollContainer
var _cool_until := {}
var _rows: Array = []

func _init() -> void:
	name = "EmoteList"
	mouse_filter = Control.MOUSE_FILTER_STOP
	custom_minimum_size = Vector2(236, 0)
	add_theme_stylebox_override("panel", PkrSkin.glass(0.94, 6, 8, 8))
	visible = false
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	v.add_child(head)
	header = PkrSkin.label(tr("Emotes"), 11, PkrSkin.SILVER_BRIGHT, 700, true, 1.2)
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(header)
	var close_b := Widgets.button("✕", Callable(), Vector2(24, 22), 10)
	close_b.tooltip_text = tr("Close (E or Esc)")
	close_b.pressed.connect(close)
	head.add_child(close_b)
	var rule := ColorRect.new()
	rule.color = Color(PkrSkin.SILVER_EDGE, 0.5)
	rule.custom_minimum_size = Vector2(0, 1)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(rule)
	scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(216, 0)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	v.add_child(scroll)
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 2)
	scroll.add_child(list_box)
	visibility_changed.connect(func():
		if visible:
			refresh())

func group_of(id: String) -> Dictionary:
	for g in GROUPS:
		if g["id"] == id:
			return g
	return GROUPS[0]

func open_group(id := "emotes") -> void:
	group = id
	refresh()
	visible = true
	_fit()

func close() -> void:
	visible = false

func toggle(id := "") -> void:
	if visible:
		close()
	else:
		open_group(id if id != "" else group)

func _fit() -> void:
	var max_h := 360.0
	var parent_h := 720.0
	var p := get_parent()
	if p is Control and (p as Control).size.y > 0.0:
		parent_h = (p as Control).size.y
	max_h = clampf(parent_h - 420.0, 160.0, 360.0)
	var content := 0.0
	for c in list_box.get_children():
		if c is Control:
			content += (c as Control).get_combined_minimum_size().y + 2.0
	scroll.custom_minimum_size.y = clampf(content, 60.0, max_h)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if content > max_h else ScrollContainer.SCROLL_MODE_DISABLED
	reset_size()

func refresh() -> void:
	if list_box == null:
		return
	for c in list_box.get_children():
		list_box.remove_child(c)
		c.queue_free()
	_rows.clear()
	var g := group_of(group)
	header.text = tr(g["title"]).to_upper()
	if group == "moods":
		var sel: int = clampi(int(Settings.mood), 0, Social.MOOD_COUNT - 1)
		for m in Social.MOOD_COUNT:
			var label: String = String(Social.mood_names()[m])
			if m == sel:
				label = "✓  " + label
			var b := _row(label, m == sel)
			var mm: int = m
			b.pressed.connect(func():
				mood_chosen.emit(mm)
				refresh())
			list_box.add_child(b)
			_rows.append({"kind": "mood", "id": m, "button": b})
	else:
		var lo: int = int(g["lo"])
		var hi: int = int(g["hi"])
		for d in Social.EMOTES:
			var e: int = int(d["e"])
			if e < lo or e > hi:
				continue
			var b := _row(String(TranslationServer.translate(d.get("name", ""))), false)
			var ee: int = e
			b.pressed.connect(func(): _choose(ee))
			list_box.add_child(b)
			_rows.append({"kind": "emote", "id": e, "button": b})
	_fit()

func _row(text: String, active: bool) -> Button:
	var b := Button.new()
	b.text = text.to_upper()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 26)
	b.add_theme_font_override("font", PkrSkin.caps_font(500, 0.7))
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", PkrSkin.TEAL_BRIGHT if active else PkrSkin.WHITE)
	b.add_theme_color_override("font_hover_color", PkrSkin.SILVER_BRIGHT)
	b.add_theme_stylebox_override("normal", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.85) if active else Color(0, 0, 0, 0.0), Color(PkrSkin.TEAL_BRIGHT, 0.6) if active else Color(0, 0, 0, 0.0), 3, 6, 3))
	b.add_theme_stylebox_override("hover", PkrSkin.button_box(Color(0.06, 0.09, 0.10, 0.95), PkrSkin.SILVER_BRIGHT, 3, 6, 3))
	b.add_theme_stylebox_override("pressed", PkrSkin.button_box(Color(PkrSkin.TEAL_DARK, 0.97), PkrSkin.TEAL_BRIGHT, 3, 6, 3))
	return b

func _choose(e: int) -> void:
	if cooling(e):
		return
	cool(e)
	emote_chosen.emit(e)
	close()

func cooling(e: int) -> bool:
	return _cool_until.get(e, 0.0) > Time.get_ticks_msec() / 1000.0

func cool(e: int) -> void:
	_cool_until[e] = Time.get_ticks_msec() / 1000.0 + float(Social.emote(e).get("secs", 1.0)) + 0.6

## Compatibiliteit met de oude tafelwiel-API (tests/oude koppelingen): plek i is de i-de basisemote.
func emote_at(i: int) -> int:
	return i if i >= 0 and i < Social.EMOTE_COUNT else -1

func play_slot(i: int) -> bool:
	var e := emote_at(i)
	if e < 0 or cooling(e):
		return false
	cool(e)
	emote_chosen.emit(e)
	return true

## Toets ingedrukt (door de HUD gemeld). true = hier afgehandeld.
func key(code: int) -> bool:
	if code in [KEY_G, KEY_E]:
		toggle("emotes" if not visible else "")
		return true
	if not visible:
		return false
	if code >= KEY_1 and code <= KEY_5:
		mood_chosen.emit(code - KEY_1)
		return true
	var i := BASE_KEYS.find(code)
	if i >= 0:
		play_slot(i)
		return true
	if code == KEY_ESCAPE:
		close()
		return true
	return false
