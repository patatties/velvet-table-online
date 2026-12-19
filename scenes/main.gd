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
const PortraitMaker = preload("res://scenes/portrait_maker.gd")
const FigureBuild = preload("res://game/figure_build.gd")
const BankNote = preload("res://game/store/bank_note.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Graphics = preload("res://game/graphics.gd")
const SettingsControls = preload("res://game/ui/settings_controls.gd")
const TableMap = preload("res://game/ui/table_map.gd")
const StagePicker = preload("res://game/ui/stage_picker.gd")
const PaceRules = preload("res://game/pace_rules.gd")
const UiScale = preload("res://game/ui/ui_scale.gd")
const Glyph = preload("res://game/ui/glyph.gd")

const STACKS := Session.STACKS
## "Game speed" in weergavevolgorde (rustig, normaal, snel). Settings.tempo_index telt andersom (0 snel ... 2 rustig),
## zo blijft een bestaande settings.cfg geldig: weergave-index = 2 - tempo_index.
static func tempo_names() -> Array:
	return [TranslationServer.translate("Relaxed"), TranslationServer.translate("Normal"), TranslationServer.translate("Fast")]
const LOGO := "res://assets/brand/logo_menu.png"
const LOGO_H := 136.0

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
var _portraits: Node               # PortraitMaker: live portretten (R2-098)
var _profile_portrait: TextureRect
var _profile_name: Label
var _setup_profile_portrait: TextureRect
var _setup_profile_name: Label
var _skill_desc: Label
var _stage_picker: Control
var _stack_info: Label
var _stack_players: Label
var _tempo_opt: OptionButton
var _tempo_eff: Label
var _watch_btn: Button
var _map: Control
var _volume_controls: Array = []
var _settings_refs := {}
var _cards_desc: Label
var _picture_info: Label
var _cam_reason := "Turn off Fixed camera to change this"
var _ui_scale := 1.0
var _menu_w := 600.0
var _settings_scroll: ScrollContainer
var _settings_cols: HBoxContainer
var _setup_panel: PanelContainer
var _menu_tween: Tween

## Korte onderregel onder Play: welke tafel je het laatst koos (review VT-095). Puur uit de bewaarde keuzes.
static func last_table_text() -> String:
	var lvl: String = [TranslationServer.translate("Relaxed"), TranslationServer.translate("Normal"), TranslationServer.translate("Sharp")][clampi(Settings.last_level, 0, 2)]
	var stage := TranslationServer.translate(Stages.title(Settings.last_stage))
	var finite := TranslationServer.translate("Last table: %d bots · %s chips · %s · %s")
	return finite % [clampi(Settings.last_bots, 1, 5), ChipStack.format_amount(Settings.last_stack), lvl, stage]

## Blinds met de bijbehorende diepte in big blinds (review VT-100): "Blinds 5/10 · 100 BB".
static func stack_blinds_text(stack: int) -> String:
	var old: int = Session.start_stack
	Session.start_stack = stack
	var b := Session.blinds()
	Session.start_stack = old
	var depth := int(round(float(stack) / float(maxi(b.y, 1))))
	return TranslationServer.translate("Blinds %d/%d · %d BB") % [b.x, b.y, depth]

## R2-099: wat er echt aan tafel komt te staan, direct bij de limiet: "You 970 · 97 BB · Bots 1,000 · 100 BB".
## De bots beginnen met de gekozen startstack; jouw stoel gebruikt jouw fichebalans (hooguit de startstack).
static func stack_players_text(stack: int) -> String:
	return stack_players_line(stack, Bankroll.buy_in(stack))

## Formatteerregel voor R2-099 met losse inleg van jou: "You 970 · 97 BB  ·  Bots 1,000 · 100 BB".
static func stack_players_line(stack: int, you: int) -> String:
	var old: int = Session.start_stack
	Session.start_stack = stack
	var b := Session.blinds()
	Session.start_stack = old
	var bb := maxi(b.y, 1)
	var you_depth := int(round(float(you) / float(bb)))
	var bot_depth := int(round(float(stack) / float(bb)))
	return TranslationServer.translate("You %s · %d BB  ·  Bots %s · %d BB") % [ChipStack.format_amount(you), you_depth, ChipStack.format_amount(stack), bot_depth]

## Portret van een personage-uiterlijk (zelfde kleine kaartjes als in de lineup).
static func look_portrait(look) -> Texture2D:
	if look == null or int(look.model) < 0:
		return null
	var path := "res://assets/avatars/portraits/p%02d.png" % int(look.model)
	return load(path) if ResourceLoader.exists(path) else null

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
	_style_version_label()
	_apply_ui_scale()
	if not get_window().size_changed.is_connected(_on_window_resized):
		get_window().size_changed.connect(_on_window_resized)
	resized.connect(_layout_menu)
	Fade.fade_in(get_tree(), 0.8)
	_build_background()
	_portraits = PortraitMaker.new()
	_portraits.name = "PortraitMaker"
	add_child(_portraits)
	_portraits.made.connect(_on_portrait_made)
	_build_menu()
	_build_setup()
	_build_settings()
	_layout_menu()
	_refresh_profile()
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
	_who.setup(get_node_or_null("MenuBackdrop"), _avatar, _portraits)
	# R2-097: één kaart met portret, naam, saldo en beheer; de oude profielkaart links is weg.
	_profile_name = _who._name
	_profile_portrait = _who._portrait
	_refresh_profile()
	get_tree().set_auto_accept_quit(false)      # het kruisje gaat via _quit()
	_who.edit.connect(func(presets): _open_characters() if presets else _open_avatar(AvatarScreen.MODE_CREATOR))
	Roster.current().changed.connect(_refresh_profile)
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

## Globale UI-schaal (reviewpunt B36): menu's schalen met de echte vensterhoogte (basis 1080p, 1,2x op 1440p).
func _apply_ui_scale() -> void:
	var w := get_window()
	if w == null:
		return
	_ui_scale = UiScale.apply(w)

func _on_window_resized() -> void:
	_apply_ui_scale()
	_layout_menu()

## Versietekst rechtsonder: leesbaar (15 px, goud op donker) en niet over de profielkaart (B42).
func _style_version_label() -> void:
	var vl := get_node_or_null("VersionLabel") as Label
	if vl == null:
		return
	vl.add_theme_font_override("font", UiTheme.ui_font(500))
	vl.add_theme_font_size_override("font_size", 15)
	vl.add_theme_color_override("font_color", UiTheme.GOLD_SOFT)
	vl.offset_left = -340.0
	vl.offset_top = -36.0
	vl.offset_right = -16.0
	vl.offset_bottom = -12.0
	vl.mouse_filter = Control.MOUSE_FILTER_IGNORE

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
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	return v

const MENU_LEFT := 96.0
const MENU_W := 600.0

## Hoofdmenu links: een verticale kolom tegen de linkerrand, verticaal gecentreerd. Zo blijft de tafel rechts in beeld.
func _menu_column() -> VBoxContainer:
	var v := VBoxContainer.new()
	v.anchor_left = 0.0
	v.anchor_right = 0.0
	v.anchor_top = 0.0
	v.anchor_bottom = 1.0
	v.offset_left = MENU_LEFT
	v.offset_right = MENU_LEFT + MENU_W
	v.add_theme_constant_override("separation", 8)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	add_child(v)
	return v

## Kolommaat op het huidige venster (B37): op 1440p is het virtuele vlak 1067 breed, dan smaller zodat het
## personage rechts vrij blijft; op 1280 breed de volle 600 px.
func _menu_layout_values() -> Array:
	return [clampf(size.x * 0.065, 28.0, MENU_LEFT), clampf(size.x * 0.50, 400.0, MENU_W)]

func _layout_menu() -> void:
	if _menu_box == null:
		return
	var lv := _menu_layout_values()
	_menu_w = float(lv[1])
	if _menu_tween != null and _menu_tween.is_running():
		return
	_menu_box.offset_left = float(lv[0])
	_menu_box.offset_right = float(lv[0]) + float(lv[1])

func _title(parent: Control, text: String, size := 84) -> Label:
	var t := UiTheme.heading(text, size, UiTheme.GOLD, 700)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	parent.add_child(t)
	return t

## Klein kapitalen-label boven een groep instellingen, met een dunne gouden lijn ernaast.
func _section(parent: Control, text: String) -> void:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.add_child(UiTheme.overline(text, 15, UiTheme.GOLD_SOFT))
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

## Knop in de menukolom. w <= 0: volle kolombreedte (expandeert mee). Met icoon staat er een getekend teken links.
func _btn(parent: Control, text: String, cb: Callable, w := 0.0, h := 54.0, fsize := 24, icon := "") -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(w, h)
	if w <= 0.0:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.add_theme_font_size_override("font_size", fsize)
	b.pressed.connect(cb)
	if icon != "":
		var g := Glyph.new(icon, minf(24.0, h * 0.42), UiTheme.GOLD)
		g.position = Vector2(20.0, (h - g.px) * 0.5)
		b.add_child(g)
	parent.add_child(b)
	return b

## Kleinere binnenmarge voor knoppen in smalle rijen (profielkaart, kaarten), zodat de tekst niet afgekapt wordt.
static func _tight(b: Button, px := 8) -> void:
	for st in ["normal", "hover", "pressed", "disabled"]:
		if b.has_theme_stylebox_override(st):
			var sb: StyleBoxFlat = b.get_theme_stylebox(st).duplicate()
			sb.content_margin_left = px
			sb.content_margin_right = px
			b.add_theme_stylebox_override(st, sb)

## Lage verticale marge voor knoppen/keuzelijsten, zodat meer rijen in het 1440p-vlak (600 hoog) passen.
static func _slim_v(c: Control, pad_v := 3) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var has_o: bool = c.has_theme_stylebox_override(st) if c is Button else false
		if c is OptionButton:
			var sb: StyleBoxFlat = c.get_theme_stylebox(st).duplicate()
			sb.content_margin_top = pad_v
			sb.content_margin_bottom = pad_v
			c.add_theme_stylebox_override(st, sb)
		elif has_o:
			var sb2: StyleBoxFlat = c.get_theme_stylebox(st).duplicate()
			sb2.content_margin_top = pad_v
			sb2.content_margin_bottom = pad_v
			c.add_theme_stylebox_override(st, sb2)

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
	if box == _menu_box and is_inside_tree():
		_refresh_profile()
		if _play_btn != null:
			_play_btn.grab_focus()
	elif box == _setup_box and is_inside_tree():
		_refresh_profile()
		_update_tempo_info()
		if _setup_start_btn != null:
			_setup_start_btn.grab_focus()
	elif box == _settings_box and is_inside_tree():
		for vc in _volume_controls:
			vc["reset_snapshot"].call()
		_update_picture_info()
		_update_settings_deps()
		_sync_camera_controls()
		if _cards_desc != null:
			_cards_desc.text = Settings.card_mode_desc(Settings.card_mode())
		if _settings_save_btn != null:
			_settings_save_btn.grab_focus()

## Profiel in de hoofdmenu-kaart en de regel "Playing as ..." in New Session (review VT-096): laat zien met wie je aanschuift.
## R2-098: het portret komt uit PortraitMaker (zelfde uiterlijk/accessoires); tot het klaar is de vaste afbeelding.
func _refresh_profile() -> void:
	var look = AvatarStore.load_current()
	var nm := str(look.name) if look != null else tr("Player")
	if _profile_name != null:
		_profile_name.text = nm
	var tex: Texture2D = look_portrait(look)
	var key := ""
	if look != null:
		key = look.key()
		if _portraits != null:
			_portraits.request(look)
			var live: Texture2D = PortraitMaker.cached(key)
			if live != null:
				tex = live
	if _profile_portrait != null and tex != null:
		_profile_portrait.texture = tex
	if _setup_profile_name != null:
		_setup_profile_name.text = tr("Playing as %s") % nm
	if _setup_profile_portrait != null and tex != null:
		_setup_profile_portrait.texture = tex

## Het live portret is klaar: overnemen als dit uiterlijk nog steeds actief is (menu, sessiekop en kaart).
func _on_portrait_made(key: String, tex: Texture2D) -> void:
	var look = AvatarStore.load_current()
	if look == null or look.key() != key or tex == null:
		return
	if _profile_portrait != null:
		_profile_portrait.texture = tex
	if _setup_profile_portrait != null:
		_setup_profile_portrait.texture = tex
	if _who != null and _who.has_method("apply_portrait"):
		_who.apply_portrait(key, tex)

func _build_menu() -> void:
	_menu_box = _menu_column()
	_logo(_menu_box)
	var sub := UiTheme.label(tr("High-stakes atmosphere. Nothing to lose."), 20, UiTheme.GOLD)
	sub.add_theme_font_override("font", UiTheme.ui_font(500))
	# op een smal donker pilletje: de 3D-achtergrond beweegt, dus schaduw alleen maakt de regel niet altijd leesbaar
	var strip := PanelContainer.new()
	strip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	strip.add_theme_stylebox_override("panel", UiTheme.pill(Color(UiTheme.PANEL, 0.74), Color(UiTheme.GOLD_DIM, 0.55), 16, 18))
	strip.add_child(sub)
	_menu_box.add_child(strip)
	_play_btn = _btn(_menu_box, tr("Play vs Bots"), func(): _show(_setup_box), 0.0, 82.0, 32, "play")
	_play_btn.tooltip_text = tr("Play at a table against computer opponents")
	UiTheme.primary_button(_play_btn)
	# onderregel: de laatst gekozen tafel, zodat je vóór de klik weet wat je krijgt (VT-095); nu 16 px en leesbaar (B38)
	var last := UiTheme.label(last_table_text(), 16, UiTheme.GOLD_SOFT)
	last.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	last.clip_text = true
	last.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	last.tooltip_text = last.text
	# dunne donkere rand: de 3D-achtergrond is op deze plek licht (tafel/zee), de regel moet altijd leesbaar blijven
	last.add_theme_color_override("font_outline_color", Color(0.005, 0.018, 0.014, 0.92))
	last.add_theme_constant_override("outline_size", 5)
	_menu_box.add_child(last)
	var lan := _btn(_menu_box, tr("Play on LAN"), func(): _show(_lan), 0.0, 56.0, 22, "network")
	lan.tooltip_text = tr("Play with friends on your local network")
	UiTheme.ghost_button(lan)
	var row2 := HBoxContainer.new()
	row2.add_theme_constant_override("separation", 10)
	row2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_menu_box.add_child(row2)
	var st := _btn(row2, tr("Store"), func(): _open_store(), 0.0, 48.0, 18, "store")
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.ghost_button(st)
	var se := _btn(row2, tr("Settings"), func(): _show(_settings_box), 0.0, 48.0, 18, "settings")
	se.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.ghost_button(se)
	var q := _btn(_menu_box, tr("Quit"), func(): _quit(), 0.0, 46.0, 18, "quit")
	UiTheme.ghost_button(q)
	# zachte entree: van links naar binnen schuiven en infaden
	var lv := _menu_layout_values()
	_menu_box.modulate.a = 0.0
	_menu_box.offset_left = float(lv[0]) - 24.0
	_menu_box.offset_right = float(lv[0]) + float(lv[1]) - 24.0
	_menu_tween = create_tween().set_parallel(true)
	_menu_tween.tween_property(_menu_box, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_menu_tween.tween_property(_menu_box, "offset_left", float(lv[0]), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_menu_tween.tween_property(_menu_box, "offset_right", float(lv[0]) + float(lv[1]), 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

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

func _row(parent: Control, caption: String, cap_w := 132) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var l := UiTheme.label(caption, 16, UiTheme.CREAM)
	l.custom_minimum_size.x = cap_w
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(l)
	parent.add_child(h)
	return h

## New Session (B43-B50): één glas-paneel met de kop bovenin, twee kolommen en Back/Start in een vaste footer
## bínnen het paneel, zodat er niets onder de dialoog afgesneden wordt. Alles past binnen 1040 x 590 (1440p-schaal).
func _build_setup() -> void:
	_setup_box = _column()
	_setup_box.add_theme_constant_override("separation", 6)
	var panel := PanelContainer.new()
	_setup_panel = panel
	var sb := UiTheme.glass_panel(0.94, 16)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	panel.add_theme_stylebox_override("panel", sb)
	_setup_box.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	panel.add_child(v)
	# ---- kop: variant + titel links, "Playing as ..." rechts ernaast (B46, minder lege ruimte) ----
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var hleft := VBoxContainer.new()
	hleft.add_theme_constant_override("separation", -4)
	hleft.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(hleft)
	# spelvariant in de kop (VT-100) en de eerste optie duidelijk tegen bots (VT-095)
	var over := UiTheme.overline(tr("Texas Hold'em · Play vs Bots"), 15, UiTheme.GOLD)
	over.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hleft.add_child(over)
	var ttl := _title(hleft, tr("New Session"), 32)
	ttl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var prof_line := HBoxContainer.new()
	prof_line.alignment = BoxContainer.ALIGNMENT_END
	prof_line.add_theme_constant_override("separation", 8)
	prof_line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(prof_line)
	_setup_profile_portrait = TextureRect.new()
	_setup_profile_portrait.custom_minimum_size = Vector2(34, 38)
	_setup_profile_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_setup_profile_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_setup_profile_portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prof_line.add_child(_setup_profile_portrait)
	_setup_profile_name = UiTheme.label("", 19, UiTheme.CREAM)
	_setup_profile_name.add_theme_font_override("font", UiTheme.ui_font(500))
	prof_line.add_child(_setup_profile_name)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 12)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 1)
	left.custom_minimum_size.x = 390
	cols.add_child(left)
	_section(left, tr("Table"))
	var r1 := _row(left, tr("Number of bots"), 132)
	_bots_slider = HSlider.new()
	_bots_slider.min_value = 1
	_bots_slider.max_value = 5
	_bots_slider.step = 1
	var start_bots: int = Session.num_bots if Session.test_mode else clampi(Settings.last_bots, 1, 5)
	_bots_slider.value = start_bots
	_bots_slider.custom_minimum_size = Vector2(130, 24)
	_bots_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bots_slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_bots_slider.tooltip_text = tr("Use the arrow keys to add or remove one opponent")
	r1.add_child(_bots_slider)
	_bots_label = UiTheme.heading(str(start_bots), 22, UiTheme.GOLD_BRIGHT, 700)
	_bots_label.custom_minimum_size.x = 26
	_bots_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	r1.add_child(_bots_label)
	# stack en blinds op één regel met de diepte in big blinds (VT-100)
	var r2 := _row(left, tr("Stack & blinds"), 132)
	_stack_option = OptionButton.new()
	_stack_option.add_theme_font_size_override("font_size", 16)
	_slim_v(_stack_option, 3)
	for s in STACKS:
		_stack_option.add_item(ChipStack.format_amount(s))
	var want_stack: int = Session.start_stack if Session.test_mode else Settings.last_stack
	_stack_option.select(maxi(0, STACKS.find(want_stack)) if STACKS.has(want_stack) else 1)
	_stack_option.custom_minimum_size.x = 108
	_stack_option.tooltip_text = tr("Pick the starting stack here. Bots always start with this amount; your seat sits down with your own chip balance, up to this amount. The blinds follow from the stack.")
	r2.add_child(_stack_option)
	_stack_info = UiTheme.label("", 16, UiTheme.GOLD_BRIGHT)
	var pill := PanelContainer.new()
	pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.add_theme_stylebox_override("panel", UiTheme.pill(Color(UiTheme.EMERALD, 0.42), Color(UiTheme.GOLD_DIM, 0.65), 12, 10))
	pill.add_child(_stack_info)
	r2.add_child(pill)
	# R2-099: direct bij de limiet wat jij en de bots echt meenemen, in fiches en big blinds
	_stack_players = UiTheme.label("", 15, UiTheme.GOLD_SOFT)
	_stack_players.clip_text = true
	_stack_players.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_stack_players.custom_minimum_size.x = 390
	_stack_players.mouse_filter = Control.MOUSE_FILTER_PASS
	left.add_child(_stack_players)
	var r4 := _row(left, tr("Bot skill"), 132)
	_skill_option = OptionButton.new()
	_skill_option.add_theme_font_size_override("font_size", 16)
	_slim_v(_skill_option, 3)
	for n in [tr("Relaxed"), tr("Normal"), tr("Sharp")]:
		_skill_option.add_item(n)
	var want_level: int = Session.bot_level if Session.test_mode else Settings.last_level
	_skill_option.select(clampi(want_level, 0, 2))
	_skill_option.custom_minimum_size.x = 200
	_skill_option.tooltip_text = tr("How tough the other players play: Relaxed makes few bluffs and pays little attention, Sharp bluffs and pressures more")
	r4.add_child(_skill_option)
	# één concrete zin over wat het niveau verandert (VT-101), ververst bij keuze (B49: 15 px, goed contrast)
	_skill_desc = UiTheme.label(Settings.skill_desc(_skill_option.selected), 15, UiTheme.TEXT_DIM)
	_skill_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_skill_desc.add_theme_constant_override("line_spacing", -3)
	_skill_desc.custom_minimum_size.x = 390
	left.add_child(_skill_desc)
	_skill_option.item_selected.connect(func(i):
		_skill_desc.text = Settings.skill_desc(i))
	var r5 := _row(left, tr("Location"), 132)
	_stage_option = OptionButton.new()
	_stage_option.add_theme_font_size_override("font_size", 16)
	_slim_v(_stage_option, 3)
	for n in Stages.titles():
		_stage_option.add_item(tr(n))
	var want_stage: String = Session.stage_id if Session.test_mode else Settings.last_stage
	_stage_option.select(maxi(0, Stages.ids().find(Stages.resolve(want_stage))))
	_stage_option.custom_minimum_size.x = 200
	_stage_option.tooltip_text = tr("Where the table stands: the seaside terrace, the yacht at sunset, the penthouse lounge or the Monte Carlo salon")
	r5.add_child(_stage_option)
	_stage_picker = StagePicker.new()
	_stage_picker.set_selected(Stages.ids()[clampi(_stage_option.selected, 0, Stages.ids().size() - 1)])
	left.add_child(_stage_picker)
	_stage_option.item_selected.connect(func(i):
		_stage_picker.set_selected(Stages.ids()[clampi(i, 0, Stages.ids().size() - 1)])
		_on_stage_selected(i))
	_stage_picker.selected.connect(func(id: String):
		var i := maxi(0, Stages.ids().find(id))
		_stage_option.select(i)
		_on_stage_selected(i))
	var r3 := _row(left, tr("Session speed"), 132)
	_tempo_opt = OptionButton.new()
	_tempo_opt.add_theme_font_size_override("font_size", 16)
	_slim_v(_tempo_opt, 3)
	_tempo_opt.add_item(tr("Use settings: %s") % tempo_names()[2 - Settings.tempo_pref])
	for n in tempo_names():
		_tempo_opt.add_item(n)
	_tempo_opt.select(0 if Settings.session_tempo < 0 else 3 - clampi(Settings.session_tempo, 0, 2))
	_tempo_opt.custom_minimum_size.x = 200
	_tempo_opt.tooltip_text = tr("Speed for this session only; your saved preference is not changed")
	_tempo_opt.item_selected.connect(func(i):
		Settings.session_tempo = -1 if i == 0 else 3 - i
		_update_tempo_info())
	r3.add_child(_tempo_opt)
	# R2-102: samenvatting in twee groepen ("During your hand" / "After your fold") naast de optie om bij rustig
	# spelen te blijven kijken na je fold. De knop staat ernaast, zodat het paneel niet hoger wordt.
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 8)
	left.add_child(trow)
	_tempo_eff = UiTheme.label("", 15, UiTheme.TEXT_DIM)
	_tempo_eff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tempo_eff.add_theme_constant_override("line_spacing", -3)
	_tempo_eff.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tempo_eff.custom_minimum_size.x = 240
	trow.add_child(_tempo_eff)
	_watch_btn = Button.new()
	_watch_btn.text = tr("Watch")
	_watch_btn.toggle_mode = true
	_watch_btn.add_theme_font_size_override("font_size", 15)
	_watch_btn.custom_minimum_size = Vector2(0, 34)
	_watch_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_watch_btn.focus_mode = Control.FOCUS_ALL
	_watch_btn.tooltip_text = tr("Stay at the table and watch the rest of the hand after you fold. Off fast-forwards to the end.")
	UiTheme.ghost_button(_watch_btn)
	_watch_btn.add_theme_color_override("font_pressed_color", UiTheme.GOLD_BRIGHT)
	_watch_btn.add_theme_color_override("font_hover_pressed_color", UiTheme.GOLD_BRIGHT)
	_watch_btn.toggled.connect(func(on: bool):
		Session.after_fold = 0 if on else 1         # Watch of Fast-forward voor deze sessie (game.gd leest Session.after_fold)
		_update_tempo_info())
	trow.add_child(_watch_btn)
	# sociale plek (review VT-113): kies wie er links (en rechts) van je komt te zitten
	var r6 := _row(left, tr("Left-hand neighbour"), 132)
	_seat_option = OptionButton.new()
	_seat_option.add_theme_font_size_override("font_size", 16)
	_slim_v(_seat_option, 3)
	_seat_option.custom_minimum_size.x = 200
	_seat_option.tooltip_text = tr("Who sits directly to your left at the table; the others take the remaining seats")
	if _seat_option.get_popup() != null:
		_seat_option.get_popup().about_to_popup.connect(_refresh_seat_option)
	_seat_option.item_selected.connect(func(i):
		Session.seat_left = "" if i <= 0 or i - 1 >= _opponents.names.size() else String(_opponents.names[i - 1]))
	r6.add_child(_seat_option)
	var sep := VSeparator.new()
	sep.add_theme_stylebox_override("separator", UiTheme.box(Color(UiTheme.GOLD_DIM, 0.28), Color(UiTheme.GOLD_DIM, 0.28), 0, 0, 0))
	sep.custom_minimum_size.x = 1
	cols.add_child(sep)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 4)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_section(right, tr("At the table"))
	# tafelplattegrond vanuit jouw stoel: links/rechts en de dealer kloppen met de tafel (VT-097), nu groter (B44/B45)
	_map = TableMap.new()
	_map.custom_minimum_size = Vector2(390, 168)
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right.add_child(_map)
	_opponents = OpponentsRow.new(start_bots)
	_opponents.names = Session.opponents.duplicate()
	_opponents.count_requested.connect(func(n: int):
		_bots_slider.value = clampi(n, 1, 5))
	_opponents.lineup_changed.connect(_update_map)
	_bots_slider.value_changed.connect(func(v2):
		_bots_label.text = str(int(v2))
		_opponents.set_count(int(v2))
		_update_map()
		_refresh_seat_option())
	_setup_box.visibility_changed.connect(func():
		if _setup_box.visible:
			_opponents.reopen()
			_update_map()
			_refresh_seat_option()
			_update_tempo_info()
			if _skill_desc != null:
				_skill_desc.text = Settings.skill_desc(_skill_option.selected))
	right.add_child(_opponents)
	_refresh_seat_option()
	_update_map()
	_update_tempo_info()
	var upd := func():
		var st: int = STACKS[_stack_option.selected]
		_stack_info.text = stack_blinds_text(st)
		_stack_players.text = stack_players_text(st)
		_stack_players.tooltip_text = _stack_players.text + "\n" + tr("Change the starting stack in the list above; your seat uses your own chip balance up to that amount.")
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
	# ---- vaste footer binnen het paneel (B43): Back en Start altijd zichtbaar ----
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 12)
	foot.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(foot)
	var back := _btn(foot, tr("Back"), func(): _show(_menu_box), 0.0, 44.0, 19)
	back.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.ghost_button(back)
	_slim_v(back, 4)
	_setup_start_btn = _btn(foot, tr("Start"), _start_game, 0.0, 46.0, 22, "play")
	_setup_start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UiTheme.primary_button(_setup_start_btn)
	_slim_v(_setup_start_btn, 4)
	note.gate = [_setup_start_btn]
	note.refresh()

func _on_stage_selected(i: int) -> void:
	Settings.last_stage = Stages.ids()[clampi(i, 0, Stages.ids().size() - 1)]
	if not Session.test_mode:
		Settings.save_settings()

func _update_map() -> void:
	if _map == null or _opponents == null or _bots_slider == null:
		return
	_map.set_state(_opponents.names, int(_bots_slider.value), _opponents.locked)

func _update_tempo_info() -> void:
	if _tempo_eff == null:
		return
	if _tempo_opt != null and _tempo_opt.item_count > 0:
		_tempo_opt.set_item_text(0, tr("Use settings: %s") % tempo_names()[2 - Settings.tempo_pref])
	var eff: int = Settings.effective_tempo()
	var tname: String = tempo_names()[2 - eff]
	var fast: String = tr("on") if Settings.fast_anim else tr("off")
	var af: int = PaceRules.after_fold_effective(Session.after_fold, Settings.after_fold, eff, false)
	var af_txt: String = tr("keep watching") if af == PaceRules.Pacing.AfterFold.WATCH \
		else (tr("fast-forward to the end") if af == PaceRules.Pacing.AfterFold.FAST_FORWARD else tr("go straight to the next hand"))
	_tempo_eff.text = (tr("During your hand: %s · Fast animations %s") % [tname, fast]) + "\n" + (tr("After your fold: %s") % af_txt)
	if _watch_btn != null:
		# de optie om te blijven kijken hoort bij rustig spelen; buiten dat tempo regelt Settings het al
		_watch_btn.visible = eff >= PaceRules.Pacing.Speed.RELAXED
		_watch_btn.set_pressed_no_signal(af == PaceRules.Pacing.AfterFold.WATCH)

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
	Settings.apply_session_tempo()
	if not Session.test_mode:
		Settings.last_bots = Session.num_bots
		Settings.last_stack = Session.start_stack
		Settings.last_level = Session.bot_level
		Settings.last_stage = Session.stage_id
		Settings.save_settings()
	Session.arrive = true
	var tree := get_tree()
	Fade.out_then(tree, SceneSwitch.go.bind(tree, SceneSwitch.TABLE))

## Settings (B59): twee kolommen in een eigen scrollvlak met vaste hoogte, zodat het scherm op elke resolutie
## op 100% leesbaar blijft (geen verkleinen meer dat de labels naar 11-13 px drukte). De knoppenrij en titel
## staan buiten de scroll, dus "Save and Back" is altijd zichtbaar.
func _build_settings() -> void:
	_settings_box = _column()
	_settings_box.add_theme_constant_override("separation", 8)
	_title(_settings_box, tr("Settings"), 36)
	var panel := PanelContainer.new()
	var psb := UiTheme.glass_panel(0.95, 16)
	psb.content_margin_left = 14
	psb.content_margin_right = 14
	psb.content_margin_top = 10
	psb.content_margin_bottom = 10
	panel.add_theme_stylebox_override("panel", psb)
	_settings_box.add_child(panel)
	_settings_scroll = ScrollContainer.new()
	_settings_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_settings_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_settings_scroll.clip_contents = true
	panel.add_child(_settings_scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_scroll.add_child(body)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 22)
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_settings_cols = cols
	body.add_child(cols)
	var col_w := SET_CAP_W + 10 + SET_CTRL_W
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.custom_minimum_size.x = col_w
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(v)
	var v2 := VBoxContainer.new()
	v2.add_theme_constant_override("separation", 4)
	v2.custom_minimum_size.x = col_w
	v2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(v2)
	var v3 := v2

	# ---- Beeld: alle kwaliteitskeuzes bij elkaar (review VT-103) ----
	_section(v, tr("Picture"))
	_settings_refs["window"] = _opt2(v, tr("Window mode"), [tr("Windowed"), tr("Borderless Window"), tr("Fullscreen")], Settings.window_mode, func(i):
		Settings.window_mode = i
		_update_settings_deps())
	var res_names: Array = []
	for r in Settings.RESOLUTIONS:
		res_names.append("%d x %d" % [r.x, r.y])
	_settings_refs["resolution"] = _opt2(v, tr("Resolution (windowed)"), res_names, Settings.resolution_index, func(i):
		Settings.resolution_index = i)
	_opt2(v, tr("Vertical sync"), [tr("On"), tr("Off"), tr("Adaptive")], Settings.vsync_index, func(i): Settings.vsync_index = i)
	var fps_names: Array = []
	for f in Settings.FPS_CAPS:
		fps_names.append(tr("Unlimited") if f == 0 else tr("%d fps") % f)
	_opt2(v, tr("Frame rate limit"), fps_names, Settings.fps_cap_index, func(i): Settings.fps_cap_index = i)
	_opt2(v, tr("Graphics quality"), Settings.quality_names(), Settings.quality_index, func(i): Settings.quality_index = i)
	_opt2(v, tr("Render scale"), Settings.render_scale_names(), Settings.render_scale_index, func(i): Settings.render_scale_index = i)
	_opt2(v, tr("Upscaling"), Settings.upscaler_names(), Settings.upscaler_index, func(i): Settings.upscaler_index = i)
	_picture_info = UiTheme.label("", 15, UiTheme.GOLD_SOFT)
	_picture_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_picture_info.custom_minimum_size.x = col_w
	v.add_child(_picture_info)
	_section(v, tr("Updates"))
	SettingsControls.toggle(v, tr("Check for updates on startup"), Settings.check_on_startup, func(on): Settings.check_on_startup = on, SET_CAP_W)

	# ---- Geluid: schuiven met percentage, Test en Undo (review VT-108) ----
	_section(v, tr("Sound"))
	_volume_controls.append(SettingsControls.volume(v, tr("Master volume"), Settings.volume, func(x): Settings.volume = x, SET_CAP_W, SET_CTRL_W, "master"))
	_volume_controls.append(SettingsControls.volume(v, tr("Music"), Settings.music_volume, func(x): Settings.music_volume = x, SET_CAP_W, SET_CTRL_W, "music"))
	_volume_controls.append(SettingsControls.volume(v, tr("Effects"), Settings.sfx_volume, func(x): Settings.sfx_volume = x, SET_CAP_W, SET_CTRL_W, "sfx"))
	_volume_controls.append(SettingsControls.volume(v, tr("Ambience (sea, wind)"), Settings.amb_volume, func(x): Settings.amb_volume = x, SET_CAP_W, SET_CTRL_W, "amb"))
	_volume_controls.append(SettingsControls.volume(v, tr("Voices"), Settings.voice_volume, func(x): Settings.voice_volume = x, SET_CAP_W, SET_CTRL_W, "voice"))
	_opt2(v, tr("Character voices"), Settings.voice_mode_names(), Settings.voice_mode, func(i): Settings.voice_mode = i)
	_opt2(v, tr("Dealer announces"), Settings.dealer_mode_names(), Settings.dealer_mode, func(i): Settings.dealer_mode = i)
	# ---- Speltempo: basisvoorkeur, sessie-afwijking en "After I fold" uit elkaar (review VT-105) ----
	_section(v2, tr("Game pace"))
	_opt2(v2, tr("Game speed"), tempo_names(), 2 - Settings.tempo_pref, func(i):
		Settings.set_tempo_pref(2 - i)
		_update_tempo_info())
	_opt2(v2, tr("After I fold"), Settings.after_fold_names(), Settings.after_fold, func(i):
		Settings.after_fold = i
		_update_tempo_info())
	SettingsControls.toggle(v2, tr("Fast animations"), Settings.fast_anim, func(on):
		Settings.fast_anim = on
		_update_tempo_info(), SET_CAP_W)
	var pace_hint := UiTheme.label(tr("Game speed sets how long bots think and how long the table pauses. Fast animations only shortens card and chip animations; After I fold only changes the rest of the hand after you fold."), 16, UiTheme.GOLD_SOFT)
	pace_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	pace_hint.custom_minimum_size.x = col_w
	v2.add_child(pace_hint)

	# ---- Camera: één vaste camera boven de losse camerabewegingen (review VT-104) ----
	_section(v3, tr("Camera"))
	var fixed_t = SettingsControls.toggle(v3, tr("Fixed camera"), Settings.camera_fixed, func(on):
		Settings.set_camera_fixed(on)
		_sync_camera_controls(), SET_CAP_W)
	fixed_t.tooltip_text = tr("Stops all automatic camera motion. Your own combination comes back when you turn this off; manual zoom still works.")
	fixed_t.focus_mode = Control.FOCUS_ALL
	_settings_refs["fixed"] = fixed_t
	var fixed_hint := UiTheme.label(tr("Fixed camera stops ship sway, cinematic shots, the turn camera, breathing and the all-in reaction. Manual zooming still works."), 16, UiTheme.GOLD_SOFT)
	fixed_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fixed_hint.custom_minimum_size.x = col_w
	v3.add_child(fixed_hint)
	_settings_refs["sway"] = SettingsControls.toggle(v3, tr("Ship sway"), Settings.ship_sway, func(on): Settings.ship_sway = on, SET_CAP_W)
	_settings_refs["cinematic"] = SettingsControls.toggle(v3, tr("Cinematic camera shots"), Settings.cinematic, func(on): Settings.cinematic = on, SET_CAP_W)
	_settings_refs["turn"] = _opt2(v3, tr("Turn camera"), Settings.turn_camera_names(), Settings.turn_camera, func(i): Settings.turn_camera = i)
	_settings_refs["breathing"] = SettingsControls.toggle(v3, tr("Camera breathing (subtle)"), Settings.breathing, func(on): Settings.breathing = on, SET_CAP_W)
	_settings_refs["shake"] = SettingsControls.toggle(v3, tr("Camera reacts to all-in"), Settings.camera_shake, func(on): Settings.camera_shake = on, SET_CAP_W)
	var hint := UiTheme.label(tr("Turning off ship sway and camera breathing helps against motion sickness."), 16, UiTheme.GOLD_SOFT)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = col_w
	v3.add_child(hint)
	_section(v3, tr("Table & cards"))
	# één keuze voor eigen kaarten met uitleg (review VT-106)
	_opt2(v3, tr("Your cards"), Settings.card_mode_names(), Settings.card_mode(), func(i):
		Settings.set_card_mode(i)
		if _cards_desc != null:
			_cards_desc.text = Settings.card_mode_desc(Settings.card_mode()))
	_cards_desc = UiTheme.label(Settings.card_mode_desc(Settings.card_mode()), 15, UiTheme.GOLD_SOFT)
	_cards_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_cards_desc.custom_minimum_size.x = col_w
	v3.add_child(_cards_desc)
	_opt2(v3, tr("Card deck"), Settings.card_deck_names(), Settings.card_deck, func(i):
		Settings.card_deck = i
		CardArt.apply_deck())
	_opt2(v3, tr("HUD width"), [tr("16:9 (centred)"), tr("21:9"), tr("Full screen")], Settings.hud_width, func(i): Settings.hud_width = i)
	SettingsControls.toggle(v3, tr("Tips for new players"), Settings.show_tips, func(on):
		Settings.show_tips = on
		if on:
			Settings.tips_seen = false, SET_CAP_W)
	SettingsControls.toggle(v3, tr("Hide emotes of other players"), Settings.mute_emotes, func(on): Settings.mute_emotes = on, SET_CAP_W)
	_opt2(v3, tr("Social intensity"), Settings.social_intensity_names(), Settings.social_intensity, func(i): Settings.social_intensity = i)
	var up_wrap := PanelContainer.new()
	up_wrap.add_theme_stylebox_override("panel", UiTheme.box(Color(UiTheme.PANEL_SOLID, 0.55), Color(UiTheme.GOLD_DIM, 0.35), 1, 10, 10))
	up_wrap.add_child(UpdatesPanel.new())
	body.add_child(up_wrap)
	var bx := HBoxContainer.new()
	bx.alignment = BoxContainer.ALIGNMENT_CENTER
	_settings_box.add_child(bx)
	_settings_save_btn = _btn(bx, tr("Save and Back"), func():
		Settings.save_settings()
		_show(_menu_box), 0.0, 50.0, 22)
	UiTheme.primary_button(_settings_save_btn)
	_settings_box.resized.connect(_fit_settings)
	resized.connect(_fit_settings)
	_fit_settings.call_deferred()
	_update_picture_info()
	_update_settings_deps()
	_sync_camera_controls()
	_settings_box.visibility_changed.connect(func():
		if _settings_box.visible:
			for vc in _volume_controls:
				vc["reset_snapshot"].call()
			_update_picture_info()
			_update_settings_deps()
			_sync_camera_controls())

## Keuzelijst voor de instellingen: eerst de eigen callback, dan de wijziging toepassen en de afhankelijke bediening bijwerken.
func _opt2(parent: Control, caption: String, items: Array, selected: int, on_change: Callable) -> OptionButton:
	return SettingsControls.option(parent, caption, items, selected, func(i):
		on_change.call(i)
		Settings.apply(Session.test_mode)
		_update_picture_info()
		_update_settings_deps(), SET_CAP_W, SET_CTRL_W)

## "Resolution (windowed)" is alleen te bedienen in het venster; uitgeschakeld krijgt een eigen vorm en uitleg (VT-107).
func _update_settings_deps() -> void:
	if _settings_refs.is_empty():
		return
	var wo = _settings_refs.get("window")
	var ro = _settings_refs.get("resolution")
	if wo != null and ro != null:
		ro.disabled = wo.selected != 0
		ro.tooltip_text = tr("Only used in Windowed mode") if ro.disabled else tr("Use the arrow keys to change this setting")

## Echte uitvoerresolutie en interne 3D-renderresolutie (review VT-103), berekend zonder een tafel te laden.
func _update_picture_info() -> void:
	if _picture_info == null:
		return
	var r: Vector2i = Settings.RESOLUTIONS[clampi(Settings.resolution_index, 0, Settings.RESOLUTIONS.size() - 1)]
	var rr := Graphics.resolve_scale(Settings.quality_index, r)
	var sc: float = float(rr[0])
	var iw := roundi(r.x * sc)
	var ih := roundi(r.y * sc)
	var mode: int = int(rr[1])
	var via := ""
	if sc < 0.999:
		via = " · " + ["", "FSR 1.0", "FSR 2.2"][clampi(mode, 0, 2)]
	_picture_info.text = tr("Output %d x %d · 3D render %d x %d (%d%%)%s") % [r.x, r.y, iw, ih, roundi(sc * 100.0), via] + "\n" + tr("HUD and cards stay sharp at the full output resolution.")

## Houdt de losse cameraknoppen in de pas met "Fixed camera": waarden terugzetten en tijdelijk niet bedienbaar maken.
func _sync_camera_controls() -> void:
	if _settings_refs.is_empty() or not _settings_refs.has("sway"):
		return
	var fixed: bool = Settings.camera_fixed
	var pairs := {"sway": Settings.ship_sway, "cinematic": Settings.cinematic, "breathing": Settings.breathing, "shake": Settings.camera_shake}
	for key in pairs:
		var t: Button = _settings_refs[key]
		t.set_value(bool(pairs[key]))
		t.set_unavailable(tr(_cam_reason) if fixed else "")
	var turn: OptionButton = _settings_refs["turn"]
	turn.select(clampi(Settings.turn_camera, 0, 2))
	turn.disabled = fixed
	turn.tooltip_text = tr(_cam_reason) if fixed else tr("Use the arrow keys to change this setting")
	var ft = _settings_refs.get("fixed")
	if ft != null:
		ft.set_value(fixed)

## Het instellingenscherm schaalt nooit kleiner (B59): het scrollvlak krijgt de ruimte die overblijft tussen
## titel en Save-knop, de rest scrollt netjes binnen het paneel.
func _fit_settings() -> void:
	if _settings_box == null or _settings_scroll == null:
		return
	var body := _settings_scroll.get_child(0) as Control
	if body == null:
		return
	var cm := body.get_combined_minimum_size()
	var avail_w := maxf(320.0, size.x - 44.0)
	var avail_h := maxf(200.0, size.y - 156.0)
	_settings_scroll.custom_minimum_size = Vector2(minf(cm.x, avail_w), minf(cm.y, avail_h))
	_settings_box.scale = Vector2.ONE


const SET_CAP_W := 176
const SET_CTRL_W := 284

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
	# De UI-schaal van de menu's terugzetten: de tafel-HUD houdt zijn eigen schaal (rec-hud).
	var w := get_window()
	if w != null:
		w.content_scale_factor = 1.0
	get_tree().set_auto_accept_quit(true)
