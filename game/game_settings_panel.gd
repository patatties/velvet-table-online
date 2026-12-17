extends PanelContainer
## Instellingen tijdens het potje (menu > Settings): alleen wat meteen werkt, zodat je aan tafel blijft. De rest staat in het
## hoofdmenu. Wijzigingen gelden direct en worden bij "Back" bewaard (niet in testmodus).

const UiTheme = preload("ui_theme.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")

signal back_requested
signal changed(key: String)      # "tempo", "after_fold", ...: de HUD past dan het lopende spel aan

var btn_back: Button

func _ready() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	add_child(v)
	var title := UiTheme.heading(tr("Settings"), 28, UiTheme.GOLD, 700)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var rule := HSeparator.new()
	v.add_child(rule)
	_volume(v, tr("Master volume"), Settings.volume, func(x): Settings.volume = x)
	_volume(v, tr("Music"), Settings.music_volume, func(x): Settings.music_volume = x)
	_volume(v, tr("Effects"), Settings.sfx_volume, func(x): Settings.sfx_volume = x)
	_volume(v, tr("Ambience (sea, wind)"), Settings.amb_volume, func(x): Settings.amb_volume = x)
	_volume(v, tr("Voices"), Settings.voice_volume, func(x): Settings.voice_volume = x)
	var tempo_names := [TranslationServer.translate("Relaxed"), TranslationServer.translate("Normal"), TranslationServer.translate("Fast")]
	_option(v, tr("Game speed"), tempo_names, 2 - Settings.tempo_index, func(i):
		Settings.tempo_index = 2 - i
		changed.emit("tempo"))
	_option(v, tr("After I fold"), Settings.after_fold_names(), Settings.after_fold, func(i):
		Settings.after_fold = i
		changed.emit("after_fold"))
	_option(v, tr("Social intensity"), Settings.social_intensity_names(), Settings.social_intensity, func(i):
		Settings.social_intensity = i
		changed.emit("social_intensity"))
	_check(v, tr("Cinematic camera shots"), Settings.cinematic, func(on): Settings.cinematic = on)
	_option(v, tr("Turn camera"), Settings.turn_camera_names(), Settings.turn_camera, func(i): Settings.turn_camera = i)
	_check(v, tr("Camera breathing (subtle)"), Settings.breathing, func(on): Settings.breathing = on)
	_check(v, tr("Camera reacts to all-in"), Settings.camera_shake, func(on): Settings.camera_shake = on)
	_option(v, tr("Vertical sync"), [tr("On"), tr("Off"), tr("Adaptive")], Settings.vsync_index, func(i):
		Settings.vsync_index = i
		Settings.apply(Session.test_mode))
	var gap := Control.new()
	gap.custom_minimum_size.y = 4
	v.add_child(gap)
	btn_back = Button.new()
	btn_back.text = tr("Back")
	btn_back.custom_minimum_size = Vector2(220, 46)
	btn_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_back.pressed.connect(func(): back_requested.emit())
	UiTheme.primary_button(btn_back)
	v.add_child(btn_back)

func open() -> void:
	visible = true
	if btn_back != null:
		btn_back.grab_focus()

## Bewaar de wijzigingen (niet in testmodus).
func save() -> void:
	if not Session.test_mode:
		Settings.save_settings()

func _row(parent: Control, caption: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var l := UiTheme.label(caption, 17)
	l.custom_minimum_size.x = 236
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	parent.add_child(h)
	return h

func _volume(parent: Control, caption: String, value: float, on_change: Callable) -> void:
	var r := _row(parent, caption)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.value = value * 100.0
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(210, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(x):
		on_change.call(x / 100.0)
		Settings._apply_volume())
	r.add_child(s)

func _check(parent: Control, caption: String, value: bool, on_change: Callable) -> void:
	var r := _row(parent, caption)
	var c := CheckButton.new()
	c.button_pressed = value
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on): on_change.call(on))
	r.add_child(c)

func _option(parent: Control, caption: String, items: Array, selected: int, on_change: Callable) -> void:
	var r := _row(parent, caption)
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 16)
	for it in items:
		o.add_item(it)
	# Ongeldige index (bv. uit een oude settings.cfg of een test-sentinel) niet doorgeven aan Godot: dat geeft
	# "Index p_which = ... is out of bounds" en selecteert niets; val terug op de eerste keuze.
	if selected >= 0 and selected < o.item_count:
		o.select(selected)
	elif o.item_count > 0:
		o.select(0)
	o.custom_minimum_size.x = 210
	o.focus_mode = Control.FOCUS_NONE
	o.item_selected.connect(func(i): on_change.call(i))
	r.add_child(o)
