extends Control
## Hoofdmenu: Speel tegen bots, Instellingen, Afsluiten. Verwerkt ook de opdrachtregel-opties (testmodus).

const BuildInfo = preload("res://game/build_info.gd")
const UpdateManager = preload("res://game/update_manager.gd")
const UiTheme = preload("res://game/ui_theme.gd")
const Settings = preload("res://game/settings.gd")
const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const LanMenu = preload("res://scenes/lan_menu.gd")
const NetSession = preload("res://net/net_session.gd")
const Roster = preload("res://game/store/roster.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const AvatarScreen = preload("res://scenes/avatar_screen.gd")
const StoreScreen = preload("res://scenes/store_screen.gd")
const StorePages = preload("res://scenes/store_pages.gd")
const RosterScreen = preload("res://scenes/roster_screen.gd")
const AvatarStore = preload("res://game/avatar/avatar_store.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Audio = preload("res://game/audio.gd")
const MenuBackdrop = preload("res://game/menu_backdrop.gd")
const Fade = preload("res://game/fade.gd")
const SceneSwitch = preload("res://game/scene_switch.gd")
const CardArt = preload("res://game/card_art.gd")
const OpponentsRow = preload("res://scenes/opponents_row.gd")
const SeatPlace = preload("res://game/seat_place.gd")
const Stages = preload("res://game/stages.gd")
const UpdatesPanel = preload("res://scenes/updates_panel.gd")
const MenuCharacter = preload("res://scenes/menu_character.gd")
const FigureBuild = preload("res://game/figure_build.gd")
const BankNote = preload("res://game/store/bank_note.gd")

const STACKS := Session.STACKS
## "Game speed" in weergavevolgorde (rustig, normaal, snel). Settings.tempo_index telt andersom (0 snel ... 2 rustig),
## zo blijft een bestaande settings.cfg geldig: weergave-index = 2 - tempo_index.
static func tempo_names() -> Array:
	return [TranslationServer.translate("Relaxed"), TranslationServer.translate("Normal"), TranslationServer.translate("Fast")]
const LOGO := "res://assets/brand/logo_menu.png"
const LOGO_H := 176.0

static var _args_done := false

var _menu_box: Control
var _setup_box: Control
var _opponents: Control
var _settings_box: Control
var _bots_label: Label
var _bots_slider: HSlider
var _stack_option: OptionButton
var _seat_option: OptionButton       # wie er links van je zit (review VT-113)
var _skill_option: OptionButton
var _stage_option: OptionButton
var _play_btn: Button
var _setup_start_btn: Button
var _settings_save_btn: Button
var _lan: Control
var _avatar: Control
var _store: Control
var _roster: Control
var _store_from: Control          # scherm waar de store vandaan geopend is (Back gaat daarheen terug)
var _veil: Control = null        # houdt de knoppen dicht, zie _when_built()
var _who: Control                 # MenuCharacter: het eigen personage in het hoofdmenu

func _ready() -> void:
	$VersionLabel.text = BuildInfo.version_string()
	Settings.load_settings()
	if not _args_done:
		_args_done = true
		Session.parse_args(Session.cmdline_options())
		Session.arm_max_time(get_tree())
		if Session.avatar_name != "":
			var pr = AvatarAppearance.preset_by_name(Session.avatar_name)
			if pr != null:
				AvatarStore.override = pr
		GameLog.info("Velvet Table %s gestart (test=%s autoplay=%d)" % [BuildInfo.version_string(), str(Session.test_mode), Session.autoplay])
		if UpdateManager.apply_at_start(get_tree()):
			return      # de klaarstaande update is geplaatst: de nieuwe versie start al
	Audio.ensure(get_tree())
	if Session.test_mode:
		Settings.apply_test_mode(Session.mute or not Session.sound)
		Settings.apply(true)
	else:
		Settings.apply()
		if Session.mute:
			# --mute geldt ook buiten de testmodus: muziek, effecten en stemmen blijven stil
			var master := AudioServer.get_bus_index("Master")
			if master >= 0:
				AudioServer.set_bus_mute(master, true)
	Audio.music(true, 3.0)
	UpdateManager.start_once(get_tree())
	if Session.screen == "lineup":
		SceneSwitch.go(get_tree(), SceneSwitch.LINEUP)
		return
	if (Session.autoplay > 0 or Session.hud_demo) and Session.net_mode == "":
		SceneSwitch.go(get_tree(), SceneSwitch.TABLE)
		return
	theme = UiTheme.make()
	Fade.fade_in(get_tree(), 0.8)
	_build_background()
	_build_menu()
	_build_setup()
	_build_settings()
	_lan = LanMenu.new()
	add_child(_lan)
	_lan.back.connect(func(): _show(_menu_box))
	_lan.before_table = _when_built
	_avatar = AvatarScreen.new()
	add_child(_avatar)
	_avatar.back.connect(func(): _show(_menu_box))
	_avatar.store_requested.connect(func(id): _open_store(id, _avatar))
	_store = StoreScreen.new()
	_store.visible = false
	add_child(_store)
	StorePages.attach(_store)
	_store.back.connect(_leave_store)
	_roster = RosterScreen.new()
	_roster.visible = false
	add_child(_roster)
	_roster.back.connect(func(): _show(_menu_box))
	_roster.edit.connect(func(creator): _open_avatar(AvatarScreen.MODE_CREATOR if creator else AvatarScreen.MODE_PRESETS))
	_who = MenuCharacter.new()
	add_child(_who)
	_who.hold(Session.screen != "")      # meteen een ander scherm: dan geen menupersonage beginnen
	_who.setup(get_node_or_null("MenuBackdrop"), _avatar)
	get_tree().set_auto_accept_quit(false)      # het kruisje gaat via _quit()
	_who.edit.connect(func(presets): _open_characters() if presets else _open_avatar(AvatarScreen.MODE_CREATOR))
	match Session.view_mode:     # alleen voor screenshots (--view settings|setup|lan|lanhost)
		"settings": _show(_settings_box)
		"setup": _show(_setup_box)
		"lan": _show(_lan)
		"lanhost":
			_show(_lan)
			_lan._show(_lan._host_box)
		_: _show(_menu_box)
	if Session.screen == "creator" or Session.screen == "presets":
		_open_avatar(AvatarScreen.MODE_CREATOR if Session.screen == "creator" else AvatarScreen.MODE_PRESETS)
		if Session.preset_index >= 0:
			_avatar._pick_preset(Session.preset_index % AvatarAppearance.presets().size())
		if Session.screenshot_path != "":
			_avatar.screenshot_and_quit(Session.screenshot_path)
		return
	if Session.screen == "store":
		_open_store()
		if Session.screenshot_path != "":
			_store.screenshot_and_quit(Session.screenshot_path)
		return
	if Session.screen == "characters":
		_open_characters()
		if Session.screenshot_path != "":
			_menu_screenshot.call_deferred()
		return
	if Session.net_mode != "":
		_start_cmdline_net.call_deferred()
	if Session.screenshot_path != "" and Session.autoplay == 0 and not Session.hud_demo:
		_menu_screenshot.call_deferred()

## Achtergrond: het jachtdek bij zonsondergang met een trage filmische camera (3D), met daaroverheen een
## donker vignet zodat het menu leesbaar blijft. Zonder 3D (headless) een groen verloop.
func _build_background() -> void:
	var use_3d := (DisplayServer.get_name() != "headless" or OS.get_environment("VT_MENU_3D") == "1") and Session.view_mode != "flat"
	if use_3d:
		$Background.visible = false
		var bd := MenuBackdrop.new()
		bd.name = "MenuBackdrop"
		add_child(bd)
	var grad := Gradient.new()
	if use_3d:
		grad.set_color(0, Color(0.006, 0.022, 0.017, 0.14))
		grad.add_point(0.55, Color(0.006, 0.022, 0.017, 0.42))
		grad.set_color(grad.get_point_count() - 1, Color(0.003, 0.011, 0.008, 0.92))
	else:
		grad.set_color(0, Color(0.04, 0.17, 0.125))
		grad.set_color(1, Color(0.008, 0.022, 0.018))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.45)
	gt.fill_to = Vector2(1.0, 1.0)
	gt.width = 512
	gt.height = 512
	var tr := TextureRect.new()
	tr.texture = gt
	tr.set_anchors_preset(Control.PRESET_FULL_RECT)
	tr.stretch_mode = TextureRect.STRETCH_SCALE
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tr)
	move_child(tr, 1)
	if use_3d:
		# zachte donkere gradiënt van links naar rechts: het menu staat links, de tafel en zee blijven rechts vrij zichtbaar
		var g2 := Gradient.new()
		g2.set_color(0, Color(0.004, 0.014, 0.011, 0.86))
		g2.add_point(0.38, Color(0.004, 0.014, 0.011, 0.42))
		g2.set_color(g2.get_point_count() - 1, Color(0.004, 0.014, 0.011, 0.0))
		var gt2 := GradientTexture2D.new()
		gt2.gradient = g2
		gt2.fill = GradientTexture2D.FILL_LINEAR
		gt2.fill_from = Vector2(0.0, 0.5)
		gt2.fill_to = Vector2(0.72, 0.5)
		gt2.width = 512
		gt2.height = 8
		var tr2 := TextureRect.new()
		tr2.name = "MenuShade"
		tr2.texture = gt2
		tr2.set_anchors_preset(Control.PRESET_FULL_RECT)
		tr2.stretch_mode = TextureRect.STRETCH_SCALE
		tr2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(tr2)
		move_child(tr2, 2)

func _column() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.grow_horizontal = Control.GROW_DIRECTION_BOTH
	v.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 16)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	return v

const MENU_LEFT := 112.0
const MENU_W := 560.0

## Hoofdmenu links: een verticale kolom tegen de linkerrand, verticaal gecentreerd. Zo blijft de tafel rechts in beeld.
func _menu_column() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.anchor_left = 0.0
	v.anchor_right = 0.0
	v.anchor_top = 0.0
	v.anchor_bottom = 1.0
	v.offset_left = MENU_LEFT
	v.offset_right = MENU_LEFT + MENU_W
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	return v

func _title(parent: Control, text: String, size := 84) -> Label:
	var t := UiTheme.heading(text, size, UiTheme.GOLD, 700)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(t)
	return t

## Klein kapitalen-label boven een groep instellingen, met een dunne gouden lijn ernaast.
func _section(parent: Control, text: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(UiTheme.overline(text, 13, UiTheme.GOLD_SOFT))
	var line := HSeparator.new()
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(line)
	parent.add_child(h)

## Logo (embleem + woordmerk) met een langzame lichtglans; valt terug op tekst als de texture ontbreekt.
func _logo(parent: Control) -> void:
	if not ResourceLoader.exists(LOGO):
		_title(parent, "Velvet Table")
		return
	var tr := TextureRect.new()
	tr.name = "Logo"
	tr.texture = load(LOGO)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(LOGO_H * tr.texture.get_width() / tr.texture.get_height(), LOGO_H)
	tr.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://game/shaders/logo_shine.gdshader")
	tr.material = mat
	parent.add_child(tr)

func _btn(parent: Control, text: String, cb: Callable, w := 340.0, h := 54.0, fsize := 24) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	b.add_theme_font_size_override("font_size", fsize)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b

func _show(box: Control) -> void:
	for b in [_menu_box, _setup_box, _settings_box, _lan, _avatar, _store, _roster]:
		b.visible = (b == box)
	if _who != null:
		_who.visible = box == _menu_box
		_who.show_figure(box == _menu_box)
	# de 3D van het menu erachter hoeft niet getekend te worden als een van de scherm-schermen open staat
	# (de avatar- en store-schermen zetten dit zelf ook; hier is het de enige plek die het voor de roster regelt)
	if box != _store:
		get_viewport().disable_3d = box == _roster or box == _avatar
	if box == _menu_box and _play_btn != null and is_inside_tree():
		_play_btn.grab_focus()
	elif box == _setup_box and _setup_start_btn != null and is_inside_tree():
		_setup_start_btn.grab_focus()
	elif box == _settings_box and _settings_save_btn != null and is_inside_tree():
		_settings_save_btn.grab_focus()

func _build_menu() -> void:
	_menu_box = _menu_column()
	_logo(_menu_box)
	var sub := UiTheme.label(tr("High-stakes atmosphere. Nothing to lose."), 15, UiTheme.GOLD_SOFT)
	sub.add_theme_font_override("font", UiTheme.ui_font(500))
	# op een smal donker pilletje: de 3D-achtergrond beweegt, dus schaduw alleen maakt de regel niet altijd leesbaar
	var strip := PanelContainer.new()
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	strip.add_theme_stylebox_override("panel", UiTheme.pill(Color(UiTheme.PANEL, 0.60), Color(UiTheme.GOLD_DIM, 0.4), 14, 16))
	strip.add_child(sub)
	_menu_box.add_child(strip)
	var gap := Control.new()
	gap.custom_minimum_size.y = 8
	_menu_box.add_child(gap)
	_play_btn = _btn(_menu_box, tr("Play"), func(): _show(_setup_box), 372.0, 70.0, 30)
	_play_btn.tooltip_text = tr("Play vs Bots")
	UiTheme.primary_button(_play_btn)
	_play_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var lan := _btn(_menu_box, tr("Play on LAN"), func(): _show(_lan), 372.0, 50.0, 20)
	lan.tooltip_text = tr("Play with friends on your local network")
	UiTheme.ghost_button(lan)
	lan.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	var gap2 := Control.new()
	gap2.custom_minimum_size.y = 2
	_menu_box.add_child(gap2)
	var row1 := HBoxContainer.new()
	row1.add_theme_constant_override("separation", 8)
	row1.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_menu_box.add_child(row1)
	var ch := _btn(row1, tr("Choose Character"), func(): _open_characters(), 182.0, 44.0, 16)
	UiTheme.ghost_button(ch)
	var cr := _btn(row1, tr("Character Creator"), func(): _open_avatar(AvatarScreen.MODE_CREATOR), 182.0, 44.0, 16)
	UiTheme.ghost_button(cr)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 8)
	row2.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_menu_box.add_child(row2)
	var st := _btn(row2, tr("Store"), func(): _open_store(), 182.0, 44.0, 16)
	UiTheme.ghost_button(st)
	var se := _btn(row2, tr("Settings"), func(): _show(_settings_box), 182.0, 44.0, 16)
	UiTheme.ghost_button(se)
	var row3 := HBoxContainer.new()
	row3.add_theme_constant_override("separation", 8)
	row3.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	_menu_box.add_child(row3)
	var q := _btn(row3, tr("Quit"), func(): _quit(), 372.0, 44.0, 16)
	UiTheme.ghost_button(q)
	# zachte entree: van links naar binnen schuiven en infaden
	_menu_box.modulate.a = 0.0
	_menu_box.offset_left = MENU_LEFT - 24.0
	_menu_box.offset_right = MENU_LEFT + MENU_W - 24.0
	var tw := create_tween().set_parallel(true)
	tw.tween_property(_menu_box, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(_menu_box, "offset_left", MENU_LEFT, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_menu_box, "offset_right", MENU_LEFT + MENU_W, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _open_avatar(m: int) -> void:
	_when_built(func():
		_who.opened()
		_show(_avatar)
		_avatar.open(m))

## Personages: overzicht met per personage de fichebalans; van daaruit kiezen, aanpassen of een nieuw maken.
func _open_characters() -> void:
	_when_built(func():
		_show(_roster)
		_roster.open())

## item: meteen dit item laten zien. from: daar gaat Back naartoe (anders het hoofdmenu).
func _open_store(item := "", from: Control = null) -> void:
	_when_built(func():              # de store bouwt zelf personages, zie figure_build.gd
		_store_from = from
		_show(_store)
		_store.open()
		if item != "":
			_store.go_to(item))

func _leave_store() -> void:
	if _store_from == _avatar:
		_show(_avatar)
		_avatar.resume()             # wat de speler aan het maken was staat er nog
	else:
		_show(_menu_box)
	_store_from = null

func _row(parent: Control, caption: String, cap_w := 160) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	var l := UiTheme.label(caption, 17, UiTheme.CREAM)
	l.custom_minimum_size.x = cap_w
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	parent.add_child(h)
	return h

func _build_setup() -> void:
	_setup_box = _column()
	_setup_box.add_theme_constant_override("separation", 18)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.glass_panel(0.94, 18))
	_setup_box.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 16)
	panel.add_child(v)
	var head := VBoxContainer.new()
	head.add_theme_constant_override("separation", -4)
	v.add_child(head)
	var over := UiTheme.overline(tr("Play vs Bots"), 13, UiTheme.GOLD_SOFT)
	over.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	head.add_child(over)
	_title(head, tr("New Session"), 42)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 34)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.custom_minimum_size.x = 372
	cols.add_child(left)
	_section(left, tr("Table"))
	var r1 := _row(left, tr("Number of bots"), 148)
	_bots_slider = HSlider.new()
	_bots_slider.min_value = 1
	_bots_slider.max_value = 5
	_bots_slider.step = 1
	var start_bots: int = Session.num_bots if Session.test_mode else clampi(Settings.last_bots, 1, 5)
	_bots_slider.value = start_bots
	_bots_slider.custom_minimum_size = Vector2(150, 26)
	_bots_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bots_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	r1.add_child(_bots_slider)
	_bots_label = UiTheme.heading(str(start_bots), 24, UiTheme.GOLD_BRIGHT, 700)
	_bots_label.custom_minimum_size.x = 30
	_bots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r1.add_child(_bots_label)
	var r2 := _row(left, tr("Starting stack"), 148)
	_stack_option = OptionButton.new()
	_stack_option.add_theme_font_size_override("font_size", 17)
	for s in STACKS:
		_stack_option.add_item(str(s))
	var want_stack: int = Session.start_stack if Session.test_mode else Settings.last_stack
	_stack_option.select(maxi(0, STACKS.find(want_stack)) if STACKS.has(want_stack) else 1)
	_stack_option.custom_minimum_size.x = 210
	r2.add_child(_stack_option)
	var r4 := _row(left, tr("Bot skill"), 148)
	_skill_option = OptionButton.new()
	_skill_option.add_theme_font_size_override("font_size", 17)
	for n in [tr("Relaxed"), tr("Normal"), tr("Sharp")]:
		_skill_option.add_item(n)
	var want_level: int = Session.bot_level if Session.test_mode else Settings.last_level
	_skill_option.select(clampi(want_level, 0, 2))
	_skill_option.custom_minimum_size.x = 210
	_skill_option.tooltip_text = tr("How tough the other players play: Relaxed makes few bluffs and pays little attention, Sharp bluffs and pressures more")
	r4.add_child(_skill_option)
	var r5 := _row(left, tr("Location"), 148)
	_stage_option = OptionButton.new()
	_stage_option.add_theme_font_size_override("font_size", 17)
	for n in Stages.titles():
		_stage_option.add_item(tr(n))
	var want_stage: String = Session.stage_id if Session.test_mode else Settings.last_stage
	_stage_option.select(maxi(0, Stages.ids().find(Stages.resolve(want_stage))))
	_stage_option.custom_minimum_size.x = 210
	_stage_option.tooltip_text = tr("Where the table stands: the yacht at sunset, the penthouse lounge or the Monte Carlo salon")
	_stage_option.item_selected.connect(func(i):
		Settings.last_stage = Stages.ids()[clampi(i, 0, Stages.ids().size() - 1)]
		if not Session.test_mode:
			Settings.save_settings())
	r5.add_child(_stage_option)
	var r3 := _row(left, tr("Game speed"), 148)
	var tempo := OptionButton.new()
	tempo.add_theme_font_size_override("font_size", 17)
	for n in tempo_names():
		tempo.add_item(n)
	tempo.select(2 - Settings.tempo_index)
	tempo.custom_minimum_size.x = 210
	tempo.tooltip_text = tr("How long the other players think and how long the table pauses after each action")
	tempo.item_selected.connect(func(i): Settings.tempo_index = 2 - i; Settings.save_settings())
	r3.add_child(tempo)
	var info := UiTheme.label("", 15, UiTheme.GOLD)
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.add_theme_stylebox_override("panel", UiTheme.pill(Color(UiTheme.EMERALD, 0.30), Color(UiTheme.GOLD_DIM, 0.55), 12, 14))
	pill.add_child(info)
	left.add_child(pill)
	var sep := VSeparator.new()
	sep.add_theme_stylebox_override("separator", UiTheme.box(Color(UiTheme.GOLD_DIM, 0.28), Color(UiTheme.GOLD_DIM, 0.28), 0, 0, 0))
	sep.custom_minimum_size.x = 1
	cols.add_child(sep)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_section(right, tr("At the table"))
	_opponents = OpponentsRow.new(start_bots)
	_opponents.names = Session.opponents.duplicate()
	_bots_slider.value_changed.connect(func(v2):
		_bots_label.text = str(int(v2))
		_opponents.set_count(int(v2))
		_refresh_seat_option())
	_setup_box.visibility_changed.connect(func():
		if _setup_box.visible:
			_opponents.reopen()
			_refresh_seat_option())
	right.add_child(_opponents)
	# sociale plek (review VT-113): kies wie er links (en rechts) van je komt te zitten
	var r6 := _row(left, tr("Left-hand neighbour"), 148)
	_seat_option = OptionButton.new()
	_seat_option.add_theme_font_size_override("font_size", 17)
	_seat_option.custom_minimum_size.x = 210
	_seat_option.tooltip_text = tr("Who sits directly to your left at the table; the others take the remaining seats")
	if _seat_option.get_popup() != null:
		_seat_option.get_popup().about_to_popup.connect(_refresh_seat_option)
	_seat_option.item_selected.connect(func(i):
		Session.seat_left = "" if i <= 0 or i - 1 >= _opponents.names.size() else String(_opponents.names[i - 1]))
	r6.add_child(_seat_option)
	_refresh_seat_option()
	var upd := func():
		var st: int = STACKS[_stack_option.selected]
		var old: int = Session.start_stack
		Session.start_stack = st
		var b := Session.blinds()
		Session.start_stack = old
		info.text = tr("Blinds %d/%d") % [b.x, b.y]
	_stack_option.item_selected.connect(func(_i): upd.call())
	upd.call()
	var note := BankNote.new(func(): return STACKS[_stack_option.selected])
	v.add_child(note)
	# meer dan dit personage heeft: bij het openen (of na gratis fiches) een tafel voorstellen die past; zelf hoger kiezen mag
	var fit := func():
		if _setup_box.visible:
			var i := STACKS.find(Bankroll.fit(STACKS[_stack_option.selected], STACKS))
			if i >= 0 and i != _stack_option.selected:
				_stack_option.select(i)
				upd.call()
			note.refresh()
	_setup_box.visibility_changed.connect(fit)
	Roster.current().changed.connect(fit)
	_stack_option.item_selected.connect(func(_i): note.refresh())
	var bx := HBoxContainer.new()
	bx.add_theme_constant_override("separation", 12)
	bx.alignment = BoxContainer.ALIGNMENT_CENTER
	_setup_box.add_child(bx)
	var back := _btn(bx, tr("Back"), func(): _show(_menu_box), 200.0, 48.0, 19)
	UiTheme.ghost_button(back)
	_setup_start_btn = _btn(bx, tr("Start"), _start_game, 260.0, 58.0, 26)
	UiTheme.primary_button(_setup_start_btn)
	note.gate = [_setup_start_btn]
	note.refresh()

func _start_game() -> void:
	_when_built(_to_table)

## Vul de keuzelijst voor de linkerbuur opnieuw (namen kunnen wisselen met het aantal bots of "Other opponents").
func _refresh_seat_option() -> void:
	if _seat_option == null or _opponents == null:
		return
	var cur := Session.seat_left
	_seat_option.clear()
	_seat_option.add_item(tr("Anyone"))
	for n in _opponents.names:
		var nm := String(n)
		if not _has_item(_seat_option, nm):
			_seat_option.add_item(nm)
	_seat_option.select(_find_item(_seat_option, cur))

func _find_item(o: OptionButton, text: String) -> int:
	if text == "":
		return 0
	for i in o.item_count:
		if o.get_item_text(i) == text:
			return i
	return 0

func _has_item(o: OptionButton, text: String) -> bool:
	for i in o.item_count:
		if o.get_item_text(i) == text:
			return true
	return false

func _to_table() -> void:
	Session.num_bots = int(_bots_slider.value)
	Session.start_stack = STACKS[_stack_option.selected]
	Session.bot_level = _skill_option.selected
	Session.stage_id = Stages.ids()[clampi(_stage_option.selected, 0, Stages.ids().size() - 1)]
	# gekozen linkerbuur vooraan: die zit op stoel 1 naast de speler; de rest draait rond (review VT-113)
	Session.opponents = SeatPlace.arrange(_opponents.names.duplicate(), Session.seat_left)
	if not Session.test_mode:
		Settings.last_bots = Session.num_bots
		Settings.last_stack = Session.start_stack
		Settings.last_level = Session.bot_level
		Settings.last_stage = Session.stage_id
		Settings.save_settings()
	Session.arrive = true
	var tree := get_tree()
	Fade.out_then(tree, SceneSwitch.go.bind(tree, SceneSwitch.TABLE))

func _build_settings() -> void:
	_settings_box = _column()
	_settings_box.add_theme_constant_override("separation", 14)
	_title(_settings_box, tr("Settings"), 40)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UiTheme.glass_panel(0.95, 18))
	_settings_box.add_child(panel)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	panel.add_child(body)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 32)
	body.add_child(cols)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	v.custom_minimum_size.x = SET_CAP_W + 14 + SET_CTRL_W
	cols.add_child(v)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 5)
	v2.custom_minimum_size.x = SET_CAP_W + 14 + SET_CTRL_W
	cols.add_child(v2)
	var v3 := VBoxContainer.new()
	v3.add_theme_constant_override("separation", 5)
	v3.custom_minimum_size.x = SET_CAP_W + 14 + SET_CTRL_W
	cols.add_child(v3)
	_section(v, tr("Video and Audio"))
	_option(v, tr("Window mode"), [tr("Windowed"), tr("Borderless Window"), tr("Fullscreen")], Settings.window_mode, func(i): Settings.window_mode = i)
	var res_names: Array = []
	for r in Settings.RESOLUTIONS:
		res_names.append("%d x %d" % [r.x, r.y])
	_option(v, tr("Resolution (windowed)"), res_names, Settings.resolution_index, func(i): Settings.resolution_index = i)
	_option(v, tr("Vertical sync"), [tr("On"), tr("Off"), tr("Adaptive")], Settings.vsync_index, func(i): Settings.vsync_index = i)
	var fps_names: Array = []
	for f in Settings.FPS_CAPS:
		fps_names.append(tr("Unlimited") if f == 0 else tr("%d fps") % f)
	_option(v, tr("Frame rate limit"), fps_names, Settings.fps_cap_index, func(i): Settings.fps_cap_index = i)
	_volume(v, tr("Master volume"), Settings.volume, func(x): Settings.volume = x)
	_volume(v, tr("Music"), Settings.music_volume, func(x): Settings.music_volume = x)
	_volume(v, tr("Effects"), Settings.sfx_volume, func(x):
		Settings.sfx_volume = x
		Audio.play("chip_stack", -4.0))
	_volume(v, tr("Ambience (sea, wind)"), Settings.amb_volume, func(x): Settings.amb_volume = x)
	_volume(v, tr("Voices"), Settings.voice_volume, func(x): Settings.voice_volume = x)
	_option(v, tr("Character voices"), Settings.voice_mode_names(), Settings.voice_mode, func(i): Settings.voice_mode = i)
	_option(v, tr("Dealer announces"), Settings.dealer_mode_names(), Settings.dealer_mode, func(i): Settings.dealer_mode = i)
	_check(v, tr("Check for updates on startup"), Settings.check_on_startup, func(on): Settings.check_on_startup = on)
	_section(v2, tr("Scene and Camera"))
	_option(v2, tr("Graphics quality"), Settings.quality_names(), Settings.quality_index, func(i): Settings.quality_index = i)
	_option(v2, tr("Render scale"), Settings.render_scale_names(), Settings.render_scale_index, func(i): Settings.render_scale_index = i)
	_option(v2, tr("Upscaling"), Settings.upscaler_names(), Settings.upscaler_index, func(i): Settings.upscaler_index = i)
	_option(v2, tr("Time of day"), Settings.time_mode_names(), Settings.time_mode, func(i): Settings.time_mode = i)
	_option(v2, tr("Start time"), Settings.start_time_names(), Settings.start_time_index, func(i): Settings.start_time_index = i)
	_check(v2, tr("Ship sway"), Settings.ship_sway, func(on): Settings.ship_sway = on)
	_check(v2, tr("Cinematic camera shots"), Settings.cinematic, func(on): Settings.cinematic = on)
	_option(v2, tr("Turn camera"), Settings.turn_camera_names(), Settings.turn_camera, func(i): Settings.turn_camera = i)
	_check(v2, tr("Camera breathing (subtle)"), Settings.breathing, func(on): Settings.breathing = on)
	var hint := UiTheme.label(tr("Turning off ship sway and camera breathing helps against motion sickness."), 13, UiTheme.GOLD_SOFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = SET_CAP_W + 14 + SET_CTRL_W
	v2.add_child(hint)
	_section(v3, tr("Game"))
	_option(v3, tr("Game speed"), tempo_names(), 2 - Settings.tempo_index, func(i): Settings.tempo_index = 2 - i)
	_option(v3, tr("After I fold"), Settings.after_fold_names(), Settings.after_fold, func(i): Settings.after_fold = i)
	_check(v3, tr("Fast animations"), Settings.fast_anim, func(on): Settings.fast_anim = on)
	_check(v3, tr("Camera reacts to all-in"), Settings.camera_shake, func(on): Settings.camera_shake = on)
	_check(v3, tr("Own cards in the HUD"), Settings.card_preview, func(on): Settings.card_preview = on)
	_check(v3, tr("Live card camera"), Settings.card_camera, func(on): Settings.card_camera = on)
	_check(v3, tr("Tips for new players"), Settings.show_tips, func(on):
		Settings.show_tips = on
		if on:
			Settings.tips_seen = false)
	_check(v3, tr("Hide emotes of other players"), Settings.mute_emotes, func(on): Settings.mute_emotes = on)
	_option(v3, tr("Card deck"), Settings.card_deck_names(), Settings.card_deck, func(i):
		Settings.card_deck = i
		CardArt.apply_deck())
	_option(v3, tr("HUD width"), [tr("16:9 (centred)"), tr("21:9"), tr("Full screen")], Settings.hud_width, func(i): Settings.hud_width = i)
	var up_wrap := PanelContainer.new()
	up_wrap.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL_SOLID, 0.55), Color(UiTheme.GOLD_DIM, 0.32), 1, 10, 12))
	up_wrap.add_child(UpdatesPanel.new())
	body.add_child(up_wrap)
	var bx := HBoxContainer.new()
	bx.alignment = BoxContainer.ALIGNMENT_CENTER
	_settings_box.add_child(bx)
	_settings_save_btn = _btn(bx, tr("Save and Back"), func():
		Settings.save_settings()
		_show(_menu_box), 300.0, 54.0, 22)
	UiTheme.primary_button(_settings_save_btn)
	_settings_box.resized.connect(_fit_settings)
	resized.connect(_fit_settings)
	_fit_settings.call_deferred()

## Het instellingenscherm past bij elk formaat: is het hoger of breder dan het scherm, dan wordt het (alleen dan) iets verkleind.
func _fit_settings() -> void:
	if _settings_box == null:
		return
	var ms := _settings_box.get_combined_minimum_size()
	var s := minf(1.0, minf((size.y - 16.0) / maxf(ms.y, 1.0), (size.x - 28.0) / maxf(ms.x, 1.0)))
	_settings_box.pivot_offset = _settings_box.size / 2.0
	_settings_box.scale = Vector2(s, s)


const SET_CAP_W := 232
const SET_CTRL_W := 236

func _volume(parent: Control, caption: String, value: float, on_change: Callable) -> void:
	var r := _row(parent, caption, SET_CAP_W)
	var s := HSlider.new()
	s.min_value = 0
	s.max_value = 100
	s.step = 1
	s.value = value * 100.0
	s.focus_mode = Control.FOCUS_NONE
	s.custom_minimum_size = Vector2(SET_CTRL_W, 28)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.value_changed.connect(func(x):
		on_change.call(x / 100.0)
		Settings._apply_volume())
	r.add_child(s)

func _check(parent: Control, caption: String, value: bool, on_change: Callable) -> void:
	var r := _row(parent, caption, SET_CAP_W)
	var c := CheckButton.new()
	c.button_pressed = value
	c.focus_mode = Control.FOCUS_NONE
	c.toggled.connect(func(on): on_change.call(on))
	r.add_child(c)

func _option(parent: Control, caption: String, items: Array, selected: int, on_change: Callable) -> void:
	var r := _row(parent, caption, SET_CAP_W)
	var o := OptionButton.new()
	o.add_theme_font_size_override("font_size", 16)
	for it in items:
		o.add_item(it)
	o.select(clampi(selected, 0, maxi(0, o.item_count - 1)))
	o.custom_minimum_size.x = SET_CTRL_W
	o.item_selected.connect(func(i):
		on_change.call(i)
		Settings.apply(Session.test_mode))
	r.add_child(o)

## Testmodus: scherm van het menu opslaan en afsluiten (alleen met --screenshot en zonder autoplay).
func _menu_screenshot() -> void:
	await get_tree().create_timer(1.0).timeout
	await RenderingServer.frame_post_draw
	if DisplayServer.get_name() != "headless":
		var img := get_viewport().get_texture().get_image()
		DirAccess.make_dir_recursive_absolute(Session.screenshot_path.get_base_dir())
		img.save_png(Session.screenshot_path)
	get_tree().quit(0)

## Opdrachtregel: --host of --join ip:poort (met --name, --port, --bind, --min-players; --autoplay N laat de
## eigen stoel door bot-logica spelen en stopt na N handen). Gaat via de wachtkamer naar de tafel.
func _start_cmdline_net() -> void:
	var mode := Session.net_mode      # eenmalig: niet opnieuw starten als we later terug in het menu komen
	Session.net_mode = ""
	var name := Session.player_name if Session.player_name != "" else (Settings.player_name if Settings.player_name != "" else tr("Player"))
	var err := ""
	if mode == "host":
		var cfg := {"name": Session.table_name if Session.table_name != "" else tr("%s's Table") % name,
			"max_players": 6, "stack": Session.start_stack, "bots": Session.num_bots if Session.autoplay > 0 else 0,
			"player_name": name, "port": Session.net_port, "bind": Session.net_bind, "autoplay": Session.autoplay > 0,
			"max_hands": Session.autoplay, "seed": Session.rng_seed, "speed": 25.0 if Session.fast else 1.0,
			"tempo": 0 if Session.autoplay > 0 else Settings.tempo_index,
			"peek_public": Session.peek_public,
			"hand_pause": 1.2 if Session.autoplay > 0 else 3.0}
		err = NetSession.host_table(get_tree(), cfg)
		if err == "" and Session.min_players > 0 and (Session.autoplay > 0 or Session.test_mode):
			NetSession.current.autostart_min = Session.min_players
	elif mode == "join":
		err = NetSession.join_table(get_tree(), Session.net_address, name, Session.autoplay > 0)
	GameLog.info("LAN via opdrachtregel: %s %s -> %s" % [mode, Session.net_address, err if err != "" else "ok"])
	if err != "":
		if Session.autoplay > 0:
			GameLog.error("LAN-start mislukt: " + err)
			get_tree().quit(4)
			return
		_show(_lan)
		_lan.show_home(err)
		return
	_show(_lan)
	_lan.open_lobby()
	if Session.autoplay > 0:
		NetSession.current.client.closed.connect(func(reason):
			if not NetSession.current or not NetSession.current.client.started:
				GameLog.error("LAN gestopt voor de start: " + reason)
				get_tree().quit(4))

# ------------------------------------------------------------------ wachten op het menupersonage

## Voert `then` uit zodra er geen menupersonage meer gebouwd wordt: dat mag nooit tegelijk met een ander scherm of de tafel
## (figure_build.gd). Tot dan zijn de knoppen dicht, maar het beeld loopt door. Duurt het te lang, dan blijft het menu staan met
## een melding, of gebeurt `late`.
func _when_built(then: Callable, late := Callable()) -> void:
	if _veil != null:
		return                           # er staat al iets te wachten
	_who.hold()
	if not FigureBuild.busy():
		then.call()
		return
	_veil = _make_veil()
	var t0 := Time.get_ticks_msec()
	while FigureBuild.busy() and Time.get_ticks_msec() - t0 < FigureBuild.limit_ms:
		_veil.get_child(0).visible = Time.get_ticks_msec() - t0 > 400
		await get_tree().process_frame
		if not is_inside_tree():
			return
	_veil.queue_free()
	_veil = null
	if not FigureBuild.busy():
		then.call()
		return
	GameLog.error("menupersonage na %d ms nog niet klaar" % (Time.get_ticks_msec() - t0))
	if late.is_valid():
		late.call()
		return
	_who.hold(false)
	var note := _make_veil()
	note.mouse_filter = Control.MOUSE_FILTER_IGNORE
	note.get_child(0).text = tr("Your character is still loading. Please try again.")
	note.create_tween().tween_callback(note.queue_free).set_delay(4.0)

func _make_veil() -> Control:
	get_viewport().gui_release_focus()
	var c := Control.new()
	c.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(c)
	var l := UiTheme.label(tr("One moment..."), 22, UiTheme.GOLD_BRIGHT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	l.offset_top = -44.0
	l.offset_bottom = -12.0
	c.add_child(l)
	return c

func _quit() -> void:
	var out := func(): get_tree().quit()
	if _veil != null:
		out.call()                       # tweede keer: niet langer wachten
	else:
		_when_built(out, out)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and _who != null:
		_quit.call_deferred()      # nu kan er nog geen scherm bij

func _exit_tree() -> void:
	get_tree().set_auto_accept_quit(true)
