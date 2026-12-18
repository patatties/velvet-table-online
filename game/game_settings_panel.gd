extends PanelContainer
## Instellingen tijdens het potje (menu > Settings): alleen wat meteen werkt, zodat je aan tafel blijft. De rest staat in het
## hoofdmenu. Wijzigingen gelden direct en worden bij "Back" bewaard (niet in testmodus).
## Sinds review VT-104/107/108: gedeelde schakelaars met zichtbare On/Off-stand en focus, volumeschuiven met percentage,
## Test en Undo, en één "Fixed camera" boven de losse cameraknoppen.
## Sinds rec-ui (B59): de lijst staat in een eigen scrollvlak met een vaste maximumhoogte, zodat het paneel op 720p en
## kleiner binnen het scherm past; de titel en de Back-knop blijven altijd zichtbaar.

const UiTheme = preload("ui_theme.gd")
const Settings = preload("settings.gd")
const Session = preload("session.gd")
const SettingsControls = preload("ui/settings_controls.gd")

signal back_requested
signal changed(key: String)      # "tempo", "after_fold", ...: de HUD past dan het lopende spel aan

const CAP_W := 220
const CTRL_W := 280
var btn_back: Button
var _cam_refs := {}
var _volume_controls: Array = []
var _scroll: ScrollContainer
var _body: VBoxContainer

func _ready() -> void:
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	add_child(outer)
	var title := UiTheme.heading(tr("Settings"), 28, UiTheme.GOLD, 700)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	outer.add_child(title)
	var rule := HSeparator.new()
	outer.add_child(rule)
	_scroll = ScrollContainer.new()
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_scroll.clip_contents = true
	outer.add_child(_scroll)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body = v
	_scroll.add_child(v)
	_volume_controls.append(SettingsControls.volume(v, tr("Master volume"), Settings.volume, func(x): Settings.volume = x, CAP_W, CTRL_W, "master"))
	_volume_controls.append(SettingsControls.volume(v, tr("Music"), Settings.music_volume, func(x): Settings.music_volume = x, CAP_W, CTRL_W, "music"))
	_volume_controls.append(SettingsControls.volume(v, tr("Effects"), Settings.sfx_volume, func(x): Settings.sfx_volume = x, CAP_W, CTRL_W, "sfx"))
	_volume_controls.append(SettingsControls.volume(v, tr("Ambience (sea, wind)"), Settings.amb_volume, func(x): Settings.amb_volume = x, CAP_W, CTRL_W, "amb"))
	_volume_controls.append(SettingsControls.volume(v, tr("Voices"), Settings.voice_volume, func(x): Settings.voice_volume = x, CAP_W, CTRL_W, "voice"))
	var tempo_names := [TranslationServer.translate("Relaxed"), TranslationServer.translate("Normal"), TranslationServer.translate("Fast")]
	SettingsControls.option(v, tr("Game speed"), tempo_names, 2 - Settings.tempo_pref, func(i):
		Settings.set_tempo_pref(2 - i)
		changed.emit("tempo"), CAP_W, CTRL_W)
	SettingsControls.option(v, tr("After I fold"), Settings.after_fold_names(), Settings.after_fold, func(i):
		Settings.after_fold = i
		changed.emit("after_fold"), CAP_W, CTRL_W)
	SettingsControls.option(v, tr("Social intensity"), Settings.social_intensity_names(), Settings.social_intensity, func(i):
		Settings.social_intensity = i
		changed.emit("social_intensity"), CAP_W, CTRL_W)
	# "Fixed camera" boven de losse camerabewegingen (review VT-104)
	var fixed_t = SettingsControls.toggle(v, tr("Fixed camera"), Settings.camera_fixed, func(on):
		Settings.set_camera_fixed(on)
		_sync_cam(), CAP_W)
	fixed_t.tooltip_text = tr("Stops all automatic camera motion. Your own combination comes back when you turn this off; manual zoom still works.")
	_cam_refs["fixed"] = fixed_t
	_cam_refs["cinematic"] = SettingsControls.toggle(v, tr("Cinematic camera shots"), Settings.cinematic, func(on): Settings.cinematic = on, CAP_W)
	_cam_refs["turn"] = SettingsControls.option(v, tr("Turn camera"), Settings.turn_camera_names(), Settings.turn_camera, func(i): Settings.turn_camera = i, CAP_W, CTRL_W)
	_cam_refs["breathing"] = SettingsControls.toggle(v, tr("Camera breathing (subtle)"), Settings.breathing, func(on): Settings.breathing = on, CAP_W)
	_cam_refs["shake"] = SettingsControls.toggle(v, tr("Camera reacts to all-in"), Settings.camera_shake, func(on): Settings.camera_shake = on, CAP_W)
	SettingsControls.option(v, tr("Vertical sync"), [tr("On"), tr("Off"), tr("Adaptive")], Settings.vsync_index, func(i):
		Settings.vsync_index = i
		Settings.apply(Session.test_mode), CAP_W, CTRL_W)
	var gap := Control.new()
	gap.custom_minimum_size.y = 2
	outer.add_child(gap)
	btn_back = Button.new()
	btn_back.text = tr("Back")
	btn_back.custom_minimum_size = Vector2(220, 44)
	btn_back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn_back.pressed.connect(func(): back_requested.emit())
	UiTheme.primary_button(btn_back)
	outer.add_child(btn_back)
	_sync_cam()
	_fit_scroll.call_deferred()
	if not resized.is_connected(_fit_scroll):
		resized.connect(_fit_scroll)

## De lijst krijgt hooguit de ruimte die overblijft tussen de titel en de Back-knop (minimaal 180 px); anders scrollt hij.
func _fit_scroll() -> void:
	if _scroll == null or _body == null:
		return
	var vp := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(1280, 720)
	var max_h := maxf(180.0, vp.y - 150.0)
	var content: Vector2 = _body.get_combined_minimum_size()
	_scroll.custom_minimum_size = Vector2(minf(content.x, maxf(320.0, vp.x - 80.0)), minf(content.y, max_h))

func _sync_cam() -> void:
	if _cam_refs.is_empty():
		return
	var fixed: bool = Settings.camera_fixed
	var pairs := {"cinematic": Settings.cinematic, "breathing": Settings.breathing, "shake": Settings.camera_shake}
	for key in pairs:
		var t: Button = _cam_refs[key]
		t.set_value(bool(pairs[key]))
		t.set_unavailable(tr("Turn off Fixed camera to change this") if fixed else "")
	var turn: OptionButton = _cam_refs["turn"]
	turn.select(clampi(Settings.turn_camera, 0, 2))
	turn.disabled = fixed
	turn.tooltip_text = tr("Turn off Fixed camera to change this") if fixed else tr("Use the arrow keys to change this setting")
	var ft = _cam_refs.get("fixed")
	if ft != null:
		ft.set_value(fixed)

func open() -> void:
	visible = true
	for vc in _volume_controls:
		vc["reset_snapshot"].call()
	_sync_cam()
	_fit_scroll.call_deferred()
	if btn_back != null:
		btn_back.grab_focus()

## Bewaar de wijzigingen (niet in testmodus).
func save() -> void:
	if not Session.test_mode:
		Settings.save_settings()
