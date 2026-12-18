extends RefCounted
## Gedeelde bedieningselementen voor de instellingen (hoofdmenu en in-game paneel):
## - schakelaar met zichtbare On/Off-stand en focus (VT-107);
## - volumeschuif met percentage, testgeluid en Undo naar de vorige waarde (VT-108);
## - keuzelijst die ongeldige index veilig opvangt en met het toetsenbord te bedienen is.

const UiTheme = preload("res://game/ui_theme.gd")
const Settings = preload("res://game/settings.gd")
const Audio = preload("res://game/audio.gd")
const Voice = preload("res://game/voice.gd")
const Toggle = preload("res://game/ui/access_toggle.gd")

static func row(parent: Control, caption: String, cap_w: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := UiTheme.label(caption, 17, UiTheme.CREAM)
	l.custom_minimum_size.x = cap_w
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	parent.add_child(h)
	return h

static func toggle(parent: Control, caption: String, value: bool, on_change: Callable, cap_w := 220) -> Button:
	var r := row(parent, caption, cap_w)
	var t := Toggle.new()
	t.custom_minimum_size = Vector2(112, 34)
	r.add_child(t)
	t.setup(value, on_change)
	return t

static func option(parent: Control, caption: String, items: Array, selected: int, on_change: Callable, cap_w := 220, ctrl_w := 300) -> OptionButton:
	var r := row(parent, caption, cap_w)
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 17)
	for it in items:
		o.add_item(str(it))
	if selected >= 0 and selected < o.item_count:
		o.select(selected)
	elif o.item_count > 0:
		o.select(0)
	o.custom_minimum_size.x = ctrl_w
	o.focus_mode = Control.FOCUS_ALL
	o.tooltip_text = TranslationServer.translate("Use the arrow keys to change this setting")
	o.item_selected.connect(func(i): on_change.call(i))
	r.add_child(o)
	return o

## Volumeschuif met percentage, knop Test (kort voorbeeld op het eigen kanaal) en Undo (vorige waarde).
## Geeft de bediening terug zodat de aanroeper de beginwaarde later kan bijwerken (bij openen van het paneel).
static func volume(parent: Control, caption: String, value: float, on_change: Callable, cap_w := 220, ctrl_w := 300, bus_key := "sfx") -> Dictionary:
	var r := row(parent, caption, cap_w)
	var box := HBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.custom_minimum_size.x = ctrl_w
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r.add_child(box)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.value = roundi(value * 100.0)
	s.focus_mode = Control.FOCUS_ALL
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.custom_minimum_size = Vector2(96, 28)
	s.tooltip_text = TranslationServer.translate("Use the arrow keys to adjust; changes are saved with Save and Back")
	box.add_child(s)
	var pct := UiTheme.label("%d%%" % roundi(s.value), 16, UiTheme.CREAM)
	pct.custom_minimum_size.x = 44
	pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	box.add_child(pct)
	var snap := [s.value]
	var test_btn := _mini(box, TranslationServer.translate("Test"), func(): preview(bus_key), TranslationServer.translate("Play a short sample at this level"))
	test_btn.focus_mode = Control.FOCUS_ALL
	var undo_btn := _mini(box, TranslationServer.translate("Undo"), func(): s.value = snap[0], "")
	undo_btn.focus_mode = Control.FOCUS_ALL
	undo_btn.tooltip_text = TranslationServer.translate("Back to the previous value")
	var refresh_undo := func():
		undo_btn.disabled = is_equal_approx(s.value, snap[0])
		undo_btn.tooltip_text = TranslationServer.translate("Back to the previous value (%d%%)") % roundi(snap[0])
	s.value_changed.connect(func(x):
		pct.text = "%d%%" % roundi(x)
		on_change.call(x / 100.0)
		Settings._apply_volume()
		refresh_undo.call())
	refresh_undo.call()
	return {"slider": s, "percent": pct, "reset_snapshot": func():
		snap[0] = s.value
		refresh_undo.call()}

static func _mini(parent: Control, text: String, cb: Callable, tip := "") -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.add_theme_font_size_override("font_size", 15)
	b.custom_minimum_size = Vector2(54, 32)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(cb)
	UiTheme.ghost_button(b)
	# smalle binnenmarge (B59): Test en Undo passen naast de schuif en het percentage
	for st in ["normal", "hover", "pressed"]:
		if b.has_theme_stylebox_override(st):
			var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
			sb.content_margin_left = 6
			sb.content_margin_right = 6
			b.add_theme_stylebox_override(st, sb)
	parent.add_child(b)
	return b

## Kort geluid- of stemvoorbeeld op het kanaal waar de schuif bij hoort. In headless/testmodus stil.
static func preview(bus_key: String) -> void:
	if DisplayServer.get_name() == "headless" or Audio.silent():
		return
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return
	var bus := "Master"
	var stream: AudioStream = null
	match bus_key:
		"music":
			bus = Audio.BUS_MUSIC
			stream = Audio.stream("music_lounge")
		"amb":
			bus = Audio.BUS_AMB
			stream = Audio.stream("amb_sea")
		"voice":
			bus = Audio.BUS_VOICE
			stream = Voice.stream("f1", "call_0")
		_:
			bus = Audio.BUS_SFX
			stream = Audio.stream("chip_stack")
	if stream == null:
		return
	var p := AudioStreamPlayer.new()
	p.stream = stream
	p.bus = bus
	p.volume_db = 0.0
	tree.root.add_child(p)
	p.play()
	var t := tree.create_timer(1.1)
	t.timeout.connect(func():
		if is_instance_valid(p):
			p.stop()
			p.queue_free())
