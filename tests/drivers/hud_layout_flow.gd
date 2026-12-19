extends SceneTree
## Driver (test_hud_layout, headless): layoutmeting van de PKR-HUD aan de echte tafel op 720p, 1080p, 1440p en 3440x1440.
##  - A31/A32: schaalt met de viewporthoogte; elk paneel binnen de veilige marge en binnen het 16:9-veilige vlak.
##  - D97: geen overlap tussen de hoekpanelen; de middenzone blijft vrij.
##  - boardpaneel 430x215 linksonder; dropdowns eronder; actiebalk/emoterij midden-onder.
##  - D89: focusring op de bedienbare knoppen; D90 cursor-drempel; D94 geen felle flits.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const HudLayout = preload("res://game/hud_layout.gd")

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440)]
const MIN_MARGIN := 17.0
var _bad: Array = []
var _checks := 0
var _done := false
var _hud
var _view
var _ctrl

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 2
	Session.rng_seed = 5
	Session.start_stack = 1000
	Session.after_fold = -1
	Session.arrive = false
	Settings.show_tips = false
	Settings.cinematic = false
	create_timer(90.0).timeout.connect(func():
		print("HUD LAYOUT TIMEOUT %s" % "\n  ".join(_bad.slice(0, 8)))
		quit(3))
	await process_frame
	root.size = Vector2i(1280, 720)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	_hidden_start = not _hud.safe.visible and not _hud._ui_revealed
	_ctrl.speed = 5.0
	_ctrl.max_hands = 1
	_ctrl.turn_time = 60.0
	var t0 := Time.get_ticks_msec()
	while not _hud._ui_revealed and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	_expect(_hud.safe != null, "HUD heeft een veilig vlak")
	_expect(_hidden_start, "A33: HUD begint verborgen tot de eerste gedeelde kaarten")
	_expect(_hud._ui_revealed and _hud.safe.visible, "A33: HUD zichtbaar na de deal")
	# wachten tot de mens aan de beurt is: actiebalk zichtbaar
	t0 = Time.get_ticks_msec()
	while not _ctrl._awaiting_human and Time.get_ticks_msec() - t0 < 15000:
		await process_frame
	await create_timer(0.3).timeout
	_expect(_hud.emote_panel != null and not _hud.emote_panel.visible, "A29: emotelijst standaard dicht")
	# D89: focusring en focus_mode op de bedienbare knoppen
	var focusables: Array = [_hud.btn_fold, _hud.btn_call, _hud.btn_raise, _hud.btn_allin, _hud.btn_more,
		_hud.presets[0], _hud.presets[1], _hud.presets[2], _hud.presets[3], _hud.btn_show_menu, _hud.log_toggle,
		_hud.btn_look, _hud.camera_btn, _hud.mood_btn, _hud.chat_more_btn, _hud.chat_options_btn, _hud.history_tab]
	focusables.append_array(_hud.emote_buttons)
	for c in focusables:
		if c == null:
			continue
		_expect(c.focus_mode == Control.FOCUS_ALL, "D89: focus_mode op %s" % c.name)
		_expect(c.get_theme_stylebox("focus") != null, "D89: focusring op %s" % c.name)
	# cursor verbergen na 2 s inactiviteit tijdens het spel
	_hud._idle_s = 2.5
	_hud._update_cursor(0.0)
	_expect(_hud._cursor_hidden, "D90: cursor verborgen na 2 s")
	_hud._input(InputEventMouseMotion.new())
	_hud._update_cursor(0.0)
	_expect(not _hud._cursor_hidden and _hud._idle_s == 0.0, "D90: muisbeweging toont de cursor weer")
	_expect(HudLayout.cursor_should_hide(2.0, true) and not HudLayout.cursor_should_hide(1.9, true) and not HudLayout.cursor_should_hide(5.0, false), "D90: drempel 2 s")
	# vier resoluties
	for sz in SIZES:
		root.size = sz
		await process_frame
		await process_frame
		await process_frame
		var vp := _vpv()
		var cs: float = float(sz.y) / maxf(float(_hud.root.size.y), 1.0)
		var eff: float = _hud.ui_scale() * cs
		_expect(absf(eff - float(sz.y) / 1080.0) < 0.02, "A31: effectieve schaal %s = hoogte/1080 (%.3f)" % [str(sz), eff])
		var zones: Array = [_hud.topleft_bar, _hud.info_panel, _hud.options_panel, _hud.players_panel,
			_hud.board_panel, _hud.btn_look, _hud.camera_btn, _hud.mood_btn, _hud.log_panel,
			_hud.chat_more_btn, _hud.chat_options_btn, _hud.history_tab]
		if _hud.action_panel.visible:
			zones.append(_hud.action_panel)
		else:
			zones.append(_hud.emote_row)
		var vis: Array = []
		for c in zones:
			if c == null or not c.is_visible_in_tree():
				continue
			var r := _vr(c)
			vis.append([c, r])
			_expect(_inside(r, vp, MIN_MARGIN), "A32: %s binnen marge op %s (%s)" % [c.name, str(sz), str(r)])
			_expect(r.position.x >= MIN_MARGIN - 0.6 and r.end.x <= 1920.0 - MIN_MARGIN + 0.6, "A32: %s binnen 16:9-vlak op %s" % [c.name, str(sz)])
		for i in vis.size():
			for j in range(i + 1, vis.size()):
				_expect(not (vis[i][1] as Rect2).intersects(vis[j][1] as Rect2),
					"D97: geen overlap %s/%s op %s (%s vs %s)" % [vis[i][0].name, vis[j][0].name, str(sz), str(vis[i][1]), str(vis[j][1])])
		var br := _vr(_hud.board_panel)
		_expect(absf(br.size.x - 430.0) < 6.0 and absf(br.size.y - 215.0) < 6.0, "boardpaneel 430x215 op %s (%s)" % [str(sz), str(br.size)])
		_expect(absf(br.position.x - 18.0) < 2.0, "boardpaneel marge 18 op %s (%s)" % [str(sz), str(br.position.x)])
		var centre := Rect2(480.0, 120.0, 960.0, 560.0)
		for v in vis:
			_expect(not centre.intersects(v[1] as Rect2), "midden vrij van %s op %s" % [v[0].name, str(sz)])
		# log compact en uitgeklapt
		_expect(_hud.log_compact.visible and not _hud.log_box.visible, "A11: log standaard compact op %s" % str(sz))
		_hud._toggle_log()
		await process_frame
		await process_frame
		_expect(_hud.log_box.visible and not _hud.log_compact.visible, "A13: log uitgeklapt op %s" % str(sz))
		var lr2 := _vr(_hud.log_panel)
		_expect(_inside(lr2, vp, MIN_MARGIN), "A32: uitgeklapt log binnen marge op %s" % str(sz))
		_expect(lr2.size.y <= 420.0, "A11: log niet te hoog op %s (%s)" % [str(sz), str(lr2.size.y)])
		_hud._toggle_log()
		await process_frame
		# emotelijst past binnen het scherm
		_hud._toggle_emotes()
		await process_frame
		await process_frame
		var er := _vr(_hud.emote_panel)
		_expect(_inside(er, vp, MIN_MARGIN), "A29: emotelijst binnen marge op %s (%s)" % [str(sz), str(er)])
		_expect(not (er as Rect2).intersects(br) and not (er as Rect2).intersects(_vr(_hud.topleft_bar)), "A29: emotelijst raakt hoekpanelen niet op %s" % str(sz))
		_hud._toggle_emotes()
		await process_frame
	# pot/straat leesbaar hoog contrast
	_expect(_hud.street_label != null and _hud.pot_label.get_theme_font_size("font_size") >= 16, "A27: pot leesbaar in het boardpaneel")
	# banner niet over de bordkaarten (A35) en zachte overgang (D94)
	_hud.show_banner("Test wins 95", "Two Pair, Jacks and Sevens", 1.6)
	await create_timer(0.55).timeout
	_expect(_hud.banner.visible and _hud.banner.modulate.a > 0.7, "A35: banner zichtbaar")
	var brr := _vr(_hud.banner)
	_expect(_inside(brr, _vpv(), 6.0), "A35: banner binnen beeld (%s)" % str(brr))
	_expect(_hud.banner_burst == null or not _hud.banner_burst.visible or _hud.banner_burst.modulate.a <= 0.35, "D94: zachte overgang zonder flits")
	_hud.fade_banner()
	_hud._hide_banner_now()
	_done = true
	print("HUD LAYOUT %s controles=%d fouten=%d %s" % ["OK" if _bad.is_empty() else "FOUT", _checks, _bad.size(), "\n  ".join(_bad.slice(0, 14))])
	quit(0 if _bad.is_empty() else 2)

var _hidden_start := false

func _expect(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_bad.append(msg)

func _vr(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var s: Vector2 = _hud.safe.scale
	return Rect2((r.position - _hud.safe.global_position) / s, r.size / s)

func _vpv() -> Vector2:
	return HudLayout.virtual_size(Vector2(root.size))

func _inside(r: Rect2, vp: Vector2, m := MIN_MARGIN) -> bool:
	return r.position.x >= m - 0.6 and r.position.y >= m - 0.6 and r.end.x <= vp.x - m + 0.6 and r.end.y <= vp.y - m + 0.6
