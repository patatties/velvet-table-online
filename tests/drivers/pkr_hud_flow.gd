extends SceneTree
## Driver voor test_pkr_hud (headless): de PKR-HUD aan de echte tafel op 720p/1080p/1440p/3440x1440.
##  - hoekindeling zonder overlap en met vrije middenzone; boardpaneel 430x215 linksonder; dropdowns eronder;
##    spelerslijst links; top-left MENU/LEAVE; top-right info+opties; chat+MORE CHIPS/CHAT OPTIONS+HAND HISTORY.
##  - Peek-PiP linksonder (3,0 s) en terugkeer van het boardpaneel.
##  - YOU FOLDED-paneel met de eigen kaarten; YOU WIN-overlay (bedrag + Click to continue).
##  - emotelijst (verticaal) + 5 ronde knoppen; opties; camera/mood-dropdowns.
##  - geen kaartmodus-knop / eigen-kaartpaneel / oude logpanelen.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const HudLayout = preload("res://game/hud_layout.gd")
const Hud = preload("res://game/hud.gd")
const NamePlates = preload("res://game/name_plates.gd")
const PkrSkin = preload("res://game/ui/pkr_skin.gd")

const SIZES := [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3440, 1440)]
const MIN_MARGIN := 17.0

var _bad: Array = []
var _checks := 0
var _ctrl
var _view
var _hud
var _emotes: Array = []
var _directed: Array = []
var _decided: Array = []

func _expect(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_bad.append(msg)

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 2
	Session.rng_seed = 11
	Session.start_stack = 1000
	Session.after_fold = -1
	Session.arrive = false
	Settings.show_tips = false
	Settings.cinematic = false
	create_timer(110.0).timeout.connect(func():
		print("PKR HUD TIMEOUT %s" % "\n  ".join(_bad.slice(0, 10)))
		quit(3))
	await process_frame
	root.size = Vector2i(1920, 1080)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	_hud.emote_requested.connect(func(e): _emotes.append(e))
	_hud.directed_emote.connect(func(e, t): _directed.append([e, t]))
	_ctrl.human_decided.connect(func(c): _decided.append(c))
	_ctrl.speed = 5.0
	_ctrl.max_hands = 1
	_ctrl.turn_time = 60.0
	# wachten tot de deal zover is dat de HUD verschijnt
	var t0 := Time.get_ticks_msec()
	while not _hud._ui_revealed and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	_expect(_hud._ui_revealed, "HUD zichtbaar na de deal")
	# wachten tot de mens aan de beurt is (actiebalk zichtbaar)
	t0 = Time.get_ticks_msec()
	while not _ctrl._awaiting_human and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	await create_timer(0.35).timeout
	_expect(_ctrl._awaiting_human, "mens is aan de beurt")
	# ---------------- geen kaartweergave-keuze / oude panelen meer
	_expect(_hud.card_mode_btn == null, "geen kaartmodus-knop in de HUD")
	_expect(_hud.presence_trigger == null and _hud.presence_panel == null, "geen oude presence-popover")
	_expect(_hud.quick_bar == null, "geen oude snelbalk")
	var src := FileAccess.get_file_as_string("res://game/hud.gd")
	_expect(not src.contains("card_mode_btn ="), "geen kaartmodus-knop in hud.gd")
	_expect(not src.contains("_cycle_card_mode"), "geen kaartmodus-wissel in hud.gd")
	_expect(not src.contains("Settings.card_mode()"), "card_mode wordt niet meer in de HUD gebruikt")
	_expect(not src.contains("SubViewport"), "geen SubViewport/CardCam in hud.gd")
	# ---------------- panelen bestaan
	_expect(_hud.topleft_bar != null and _hud.btn_show_menu != null and _hud.leave_label != null, "top-left: SHOW MENU + LEAVE TABLE")
	_expect(_hud.btn_show_menu.text.to_lower().contains("show menu"), "SHOW MENU-knop (%s)" % _hud.btn_show_menu.text)
	_expect(_hud.leave_label.text.to_lower().contains("leave table:"), "LEAVE TABLE: <naam> (%s)" % _hud.leave_label.text)
	_expect(_hud.info_panel != null and _hud.options_panel != null, "top-right: info + opties")
	for k in ["name", "game", "hand", "blinds", "money"]:
		_expect(_hud.info_rows.has(k), "infopaneel rij %s" % k)
	_expect(_hud.info_panel.get_theme_stylebox("panel") is StyleBoxFlat, "infopaneel heeft glasstijl")
	for k in ["away", "muck", "uncalled", "autoblinds"]:
		_expect(_hud.option_buttons.has(k), "optie %s" % k)
	_expect(_hud.players_panel != null, "spelerslijst links")
	_expect(_hud.player_rows.size() >= 2, "spelerslijst heeft rijen (%d)" % _hud.player_rows.size())
	_expect(_hud.board_panel != null and _hud.board_panel.get_theme_stylebox("panel") is StyleBoxFlat, "boardpaneel")
	_expect(_hud.board_slots.size() == 5 and _hud.board_cards_nodes.size() == 5, "vijf bordkaartgleuven")
	_expect(_hud.camera_btn != null and _hud.mood_btn != null, "camera- en mood-dropdown")
	_expect(_hud.btn_look != null and _hud.btn_look.visible, "LOOK AT CARDS/oogknop")
	_expect(_hud.log_panel != null and _hud.chat_more_btn != null and _hud.chat_options_btn != null, "chat + MORE CHIPS/CHAT OPTIONS")
	_expect(_hud.history_tab != null and _hud.history_tab.visible, "verticale tab HAND HISTORY")
	_expect(_hud.emote_buttons.size() == 5, "vijf ronde emote-knoppen (%d)" % _hud.emote_buttons.size())
	_expect(_hud.emote_row != null, "emoterij bestaat")
	_expect(_hud.action_panel.visible and _hud.action_box.visible, "actiebalk zichtbaar tijdens eigen beurt")
	_expect(_hud.btn_fold.visible and _hud.btn_call.visible and _hud.btn_raise.visible, "FOLD/CHECK/CALL/RAISE-knoppen")
	_expect(_vr(_hud.btn_fold).size.y >= 43.0, "actieknoppen minstens 44 px hoog (%s)" % str(_vr(_hud.btn_fold).size.y))
	# C-04/CLD-006: preflop presets min, 2.5xBB, 3xBB, 4xBB, pot, max; bedrag in de raiseknop; wiel/pijltjes op BB
	var pre_vis: Array = []
	for b in _hud.presets:
		if b.visible:
			pre_vis.append(b.text)
	_expect(pre_vis.size() == 6, "preflop zes presets (%s)" % str(pre_vis))
	_expect(pre_vis.size() >= 4 and pre_vis[1] == "2.5xBB" and pre_vis[2] == "3xBB" and pre_vis[3] == "4xBB" and pre_vis[4] == "Pot" and pre_vis[5] == "Max", "preflop presets (min, 2.5xBB, 3xBB, 4xBB, pot, max): %s" % str(pre_vis))
	if _ctrl.hand != null and _ctrl.hand.legal_actions(_ctrl.human_seat).get("can_raise", false):
		_hud.guard.until_ms = 0
		_hud._preset_key(1)
		_expect(_hud._bet_to == int(round(float(_ctrl.big_blind) * 2.5)) or _hud._bet_to == _hud._bet_lo, "2.5xBB-preset zet 2,5x blind (%d)" % _hud._bet_to)
		var amt_txt: String = _hud.button_text(_hud.btn_raise)
		_expect(amt_txt.contains(str(_hud._bet_to)), "bedrag in de raiseknop (%s)" % amt_txt)
		var b0: int = _hud._bet_to
		_hud._unhandled_key_input(_key(KEY_RIGHT))
		_expect(_hud._bet_to != b0 and _hud._bet_to % _ctrl.big_blind == 0, "pijltje rechts: BB-stap (%d -> %d)" % [b0, _hud._bet_to])
		var b1: int = _hud._bet_to
		var wev := InputEventMouseButton.new()
		wev.button_index = MOUSE_BUTTON_WHEEL_UP
		wev.pressed = true
		_hud._on_action_panel_input(wev)
		_expect(_hud._bet_to > b1 and _hud._bet_to % _ctrl.big_blind == 0, "muiswiel: BB-stap omhoog (%d -> %d)" % [b1, _hud._bet_to])
	# ---------------- layout op vier resoluties
	var saw_emote_row := false
	for sz in SIZES:
		root.size = sz
		await process_frame
		await process_frame
		await process_frame
		var vp := _vpv()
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
			_expect(_inside(r, vp, MIN_MARGIN), "A32: %s binnen veilige marge op %s (%s)" % [c.name, str(sz), str(r)])
			_expect(_in_safe_x(r), "A32: %s binnen het veilige 16:9-vlak op %s (%s)" % [c.name, str(sz), str(r)])
		for i in vis.size():
			for j in range(i + 1, vis.size()):
				_expect(not (vis[i][1] as Rect2).intersects(vis[j][1] as Rect2),
					"D97: geen overlap %s/%s op %s (%s vs %s)" % [vis[i][0].name, vis[j][0].name, str(sz), str(vis[i][1]), str(vis[j][1])])
		# boardpaneel: 430x215 linksonder
		var br := _vr(_hud.board_panel)
		_expect(absf(br.size.x - 430.0) < 6.0 and absf(br.size.y - 215.0) < 6.0, "boardpaneel 430x215 op %s (%s)" % [str(sz), str(br.size)])
		_expect(absf(br.position.x - 18.0) < 2.0, "boardpaneel linksonder marge 18 op %s (%s)" % [str(sz), str(br.position.x)])
		_expect(br.end.y <= vp.y - 44.0 and br.end.y >= vp.y - 60.0, "boardpaneel boven de dropdowns op %s (%s vs %s)" % [str(sz), str(br.end.y), str(vp.y)])
		# middenzone altijd vrij
		var centre := Rect2(480.0, 120.0, 960.0, 560.0)
		for v in vis:
			_expect(not centre.intersects(v[1] as Rect2), "midden vrij van %s op %s (%s)" % [v[0].name, str(sz), str(v[1])])
		# emoterij past ook (verborgen tijdens eigen beurt; meet de rij zelf)
		var ev0: bool = _hud.emote_row.visible
		_hud.emote_row.visible = true
		await process_frame
		await process_frame
		var er := _vr(_hud.emote_row)
		_expect(_inside(er, vp, MIN_MARGIN), "emoterij binnen marge op %s (%s)" % [str(sz), str(er)])
		_expect(not (er as Rect2).intersects(br), "emoterij niet over boardpaneel op %s" % str(sz))
		_hud.emote_row.visible = ev0
		saw_emote_row = true
	_expect(saw_emote_row, "emoterij gemeten")
	root.size = Vector2i(1920, 1080)
	await process_frame
	await process_frame
	# ---------------- Peek-PiP: 3,0 s linksonder, daarna board terug
	_expect(not _hud.peek_panel.visible and _hud.board_panel.visible, "boardpaneel zichtbaar, Peek-PiP dicht")
	var br_n := _vr(_hud.board_panel)
	var pk_n := _vr(_hud.peek_panel)
	_expect(pk_n.position.distance_to(br_n.position) < 2.0 and pk_n.size.distance_to(br_n.size) < 2.0, "Peek-PiP zelfde footprint als boardpaneel (%s vs %s)" % [str(pk_n), str(br_n)])
	_hud._unhandled_key_input(_key(KEY_SPACE))
	await process_frame
	await process_frame
	_expect(_hud.peek_active and _hud.peek_panel.visible, "peek actief na kijkactie")
	_expect(not _hud.board_panel.visible, "boardpaneel wijkt voor Peek-PiP")
	_expect(_hud.peek_tex_rect.visible or (_hud.peek_fallback != null and _hud.peek_fallback.visible), "Peek-PiP toont camera of kaarten")
	_expect(_hud.peek_cards[0].card() >= 0 and _hud.peek_cards[1].card() >= 0, "terugval toont de twee eigen kaarten")
	# C: de 3D-PiP (SubViewport 512x256) van de peek-camera is actief en zichtbaar
	_expect(_hud.peek_tex_rect.visible and _view.peek_active(), "Peek-PiP toont de 3D-kaartcamera")
	var ptex: Texture2D = _view.get_peek_texture()
	_expect(ptex != null and ptex.get_width() == 512, "peek-textuur 512 px breed (%s)" % (str(ptex.get_width()) if ptex != null else "null"))
	await create_timer(Hud.PEEK_SECS - 0.4).timeout
	_expect(_hud.peek_panel.visible, "Peek-PiP nog zichtbaar vlak voor 3,0 s")
	await create_timer(0.8).timeout
	_expect(not _hud.peek_panel.visible and not _hud.peek_active, "Peek-PiP sluit na 3,0 s")
	_expect(_hud.board_panel.visible, "boardpaneel keert terug")
	# ---------------- opties top-right
	_hud.option_buttons["away"].pressed.emit()
	await process_frame
	_expect(bool(_hud.options_state["away"]), "AWAY FROM TABLE aan")
	_hud._refresh_players()
	_expect(_hud.player_rows[_ctrl.human_seat]["status"].text == "SAT OUT", "spelerslijst: SAT OUT bij away")
	_hud.option_buttons["away"].pressed.emit()
	await process_frame
	_expect(not bool(_hud.options_state["away"]), "AWAY FROM TABLE weer uit")
	# ---------------- camera- en mood-dropdown (gekoppeld aan de echte camera-API)
	_hud._on_camera_choice("orbit")
	_expect((_hud.camera_btn.get_meta("value_label") as Label).text == "ORBIT", "camera-dropdown toont ORBIT")
	_expect(_view.camera_mode == "orbit", "dropdown zet de camera op orbit (%s)" % _view.camera_mode)
	_hud._on_camera_choice("overview")
	_expect((_hud.camera_btn.get_meta("value_label") as Label).text == "OVERVIEW", "camera-dropdown toont OVERVIEW")
	_expect(_view.camera_mode == "overview", "dropdown zet de camera op overview (%s)" % _view.camera_mode)
	_view.set_camera_mode("dynamic")
	_expect((_hud.camera_btn.get_meta("value_label") as Label).text == "DYNAMIC", "label volgt camera_mode_changed (%s)" % (_hud.camera_btn.get_meta("value_label") as Label).text)
	_hud._unhandled_key_input(_key(KEY_TAB))
	_expect(_view.camera_mode == "first_person", "Tab cyclet naar de volgende camera (%s)" % _view.camera_mode)
	_expect((_hud.camera_btn.get_meta("value_label") as Label).text == "FIRST PERSON", "label volgt Tab-cyclus (%s)" % (_hud.camera_btn.get_meta("value_label") as Label).text)
	# C-05: C is check/call, geen camera-cyclus meer (camera alleen Tab/dropdown)
	_hud._on_camera_choice("overview")
	var cam_before: String = _view.camera_mode
	_hud._arm_guard()      # C is check/call; hier alleen toetsen dat hij de camera niet meer wisselt
	_hud._unhandled_key_input(_key(KEY_C))
	_expect(_view.camera_mode == cam_before, "C wisselt de camera niet meer (%s)" % _view.camera_mode)
	_expect(_hud.SHORTCUTS.get("C", "") == "check_call" and _hud.SHORTCUTS.get("Tab", "") == "next_camera", "toetsenmatrix: C=check/call, Tab=camera")
	_expect(_hud.SHORTCUTS.get("F", "") == "fold" and _hud.SHORTCUTS.get("R", "") == "raise" and _hud.SHORTCUTS.get("Space", "") == "peek", "toetsenmatrix: F/R/Space")
	_expect(_hud.SHORTCUTS.get("Enter", "") == "chat_focus" and _hud.SHORTCUTS.get("1-5", "") == "quick_emote_groups", "toetsenmatrix: Enter/1-5")
	var src_keys := FileAccess.get_file_as_string("res://game/hud.gd")
	_expect(src_keys.contains("KEY_TAB: _cycle_camera()") and not src_keys.contains("KEY_TAB, KEY_C"), "camera alleen op Tab (geen C-cyclus)")
	_expect(src_keys.contains("KEY_C: if _human_turn and not btn_call.disabled"), "C gekoppeld aan check/call")
	_expect(src_keys.contains("KEY_F: if _human_turn and not btn_fold.disabled") and src_keys.contains("KEY_K: if _human_turn and not btn_call.disabled"), "F fold, K check-alias")
	_view.set_camera_mode("dynamic", true)
	var old_mood: int = Settings.mood
	_hud._on_mood_choice(2)
	_expect(Settings.mood == 2, "mood-dropdown zet stemming")
	_expect((_hud.mood_btn.get_meta("value_label") as Label).text == "CONFIDENT", "mood-dropdown toont CONFIDENT (%s)" % (_hud.mood_btn.get_meta("value_label") as Label).text)
	_hud._on_mood_choice(old_mood)
	# ---------------- emotelijst + 5 ronde knoppen
	_expect(not _hud.emote_panel.visible, "emotelijst standaard dicht")
	_hud.emote_buttons[2].pressed.emit()
	await process_frame
	_expect(_hud.emote_panel.visible and _hud.emote_panel.group == "social", "ronde knop opent social-groep")
	_expect(_hud.emote_panel.list_box.get_child_count() >= 5, "verticale emotelijst gevuld (%d)" % _hud.emote_panel.list_box.get_child_count())
	var row0: Button = null
	for c in _hud.emote_panel.list_box.get_children():
		if c is Button:
			row0 = c
			break
	_expect(row0 != null, "emotelijst heeft knoppen")
	_emotes.clear()
	if row0 != null:
		row0.pressed.emit()
	await process_frame
	_expect(_emotes.size() == 1, "klik in emotelijst stuurt één emote (%s)" % str(_emotes))
	_expect(not _hud.emote_panel.visible, "emotelijst sluit na keuze")
	_hud._unhandled_key_input(_key(KEY_E))
	await process_frame
	_expect(_hud.emote_panel.visible, "E opent de emotelijst")
	_hud._unhandled_key_input(_key(KEY_E))
	await process_frame
	_expect(not _hud.emote_panel.visible, "E sluit de emotelijst")
	# 5 groepen openen elk een groep
	var gids := ["emotes", "tricks", "social", "celebrations", "moods"]
	for gi in 5:
		_hud.emote_buttons[gi].pressed.emit()
		await process_frame
		_expect(_hud.emote_panel.visible and _hud.emote_panel.group == gids[gi], "emoteknop %d opent groep %s" % [gi, gids[gi]])
		_expect(_hud.emote_panel.list_box.get_child_count() > 0, "groep %s heeft keuzes" % gids[gi])
		_hud.emote_panel.close()
	# ---------------- emotelijst (CLD-008/C-06): >= 40 items, twee kolommen, alfabetisch, scroll, gericht + groen log + geluid
	_hud._open_emote_group("emotes")
	await process_frame
	await process_frame
	var ep = _hud.emote_panel
	_expect(ep.visible and ep.group == "emotes", "emotelijst opent groep emotes")
	_expect(ep.list_box.columns == 2, "emotelijst in twee kolommen (%d)" % ep.list_box.columns)
	_expect(ep.list_box.get_child_count() >= 40, "emotelijst minstens 40 items (%d)" % ep.list_box.get_child_count())
	var names: Array = []
	for c in ep.list_box.get_children():
		if c is Button:
			names.append((c as Button).text)
	var sorted_names := names.duplicate()
	sorted_names.sort_custom(func(a, b): return String(a).naturalnocasecmp_to(String(b)) < 0)
	_expect(names == sorted_names, "emotelijst alfabetisch (%s ... %s)" % [str(names.slice(0, 3)), str(names.slice(-2))])
	var er := _vr(ep)
	var vp_list := _vpv()
	_expect(er.size.y >= vp_list.y * 0.62, "emotelijst vult bijna de schermhoogte (%s)" % str(er))
	_expect(_inside(er, vp_list, MIN_MARGIN), "emotelijst binnen de veilige marge (%s)" % str(er))
	if _hud.action_panel.visible:
		_expect(not er.intersects(_vr(_hud.action_panel)), "emotelijst openklapt boven de actieknoppen (%s vs %s)" % [str(er), str(_vr(_hud.action_panel))])
	_expect(ep.scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO, "emotelijst scrollt")
	# gerichte emote op een speler: groene logregel met beide namen, geluid en animatie
	ep.set_target(1)
	_expect(ep.target_seat == 1, "doelkeuze in de lijst (stoel 1)")
	var good_job: Button = null
	for c in ep.list_box.get_children():
		if c is Button and (c as Button).text == "GOOD JOB":
			good_job = c
			break
	_expect(good_job != null, "gerichte keuze GOOD JOB in de lijst")
	_directed.clear()
	_emotes.clear()
	var snd0: int = _hud._social_sound_count
	if good_job != null:
		good_job.pressed.emit()
	await process_frame
	var nm_me: String = _ctrl.seat_name(_ctrl.human_seat)
	var nm_t: String = _ctrl.seat_name(1)
	var last_line: String = _hud._social_log_last
	_expect(_directed.size() == 1 and _directed[0][0] == 1 and _directed[0][1] == 1, "gerichte emote signaal (%s)" % str(_directed))
	_expect(_emotes.is_empty(), "gerichte emote niet dubbel via gewone weg")
	_expect(last_line.contains(nm_me) and last_line.contains(nm_t), "logregel noemt beide namen (%s)" % last_line)
	_expect(last_line.to_lower().contains("support"), "logregel is een steun-regel (%s)" % last_line)
	_expect(_hud._compact_lines.has(last_line) and _hud.log_box.get_parsed_text().contains(last_line), "logregel staat in de chat")
	_expect(Hud.log_bbcode(last_line, "emote").contains("#5ee06a"), "emote-logregel is groen (%s)" % Hud.log_bbcode(last_line, "emote"))
	_expect(_hud._social_sound_count == snd0 + 1 and _hud._social_sound_last != "", "geluid bij de emote (%s)" % _hud._social_sound_last)
	var act_me = _view.director.actor(_ctrl.human_seat)
	_expect(act_me != null and act_me.get("_g_tween") != null and (act_me._g_tween as Tween).is_valid(), "animatie gestart voor de gerichte emote")
	_expect(not ep.visible, "lijst sluit na gerichte keuze")
	# gewone (niet-gerichte) keuze: via de bestaande controller-weg (emote_requested) + groene log
	_hud._open_emote_group("emotes")
	await process_frame
	ep.set_target(-1)
	_expect(ep.target_btn.text.to_upper().contains("ANYONE"), "doelkeuze terug op ANYONE (%s)" % ep.target_btn.text)
	var applause: Button = null
	for c in ep.list_box.get_children():
		if c is Button and (c as Button).text == "APPLAUSE":
			applause = c
			break
	_expect(applause != null, "APPLAUSE in de lijst")
	_emotes.clear()
	if applause != null:
		applause.pressed.emit()
	await process_frame
	_expect(_emotes.size() == 1 and _emotes[0] == 2, "gewone emote via emote_requested (%s)" % str(_emotes))
	_expect(Hud.log_bbcode(_hud._social_log_last, "emote").contains("#5ee06a") and _hud._social_log_last.contains(nm_me), "groene logregel bij gewone emote (%s)" % _hud._social_log_last)
	# toetsen 1-5 openen de vijf groepen
	_hud._unhandled_key_input(_key(KEY_2))
	await process_frame
	_expect(ep.visible and ep.group == "tricks", "toets 2 opent groep tricks (%s)" % ep.group)
	_hud._unhandled_key_input(_key(KEY_5))
	await process_frame
	_expect(ep.visible and ep.group == "moods", "toets 5 opent groep moods (%s)" % ep.group)
	_hud._unhandled_key_input(_key(KEY_ESCAPE))
	await process_frame
	_expect(not ep.visible, "Esc sluit de emotelijst")
	# Enter = chatfocus (chatveld bestaat lokaal niet; test met tijdelijk veld)
	var ci := LineEdit.new()
	ci.visible = true
	_hud.root.add_child(ci)
	_hud.chat_input = ci
	_hud._unhandled_key_input(_key(KEY_ENTER))
	await process_frame
	_expect(ci.has_focus(), "Enter geeft chatfocus")
	ci.release_focus()
	ci.queue_free()
	_hud.chat_input = null
	# ---------------- chatkleuren (CLD-017): wit systeem, groen emote, lichtblauw getypt, wit resultaat
	_expect(Hud.log_bbcode("Table notice", "info").contains("#f2f4f6"), "systeemregel wit")
	_expect(Hud.log_bbcode("Hester: good luck", "chat").contains("#c9d6e8"), "getypte chat lichtblauw")
	_expect(Hud.log_bbcode("Hester: good luck").contains("#c9d6e8"), "getypte chat herkend aan de regel")
	_expect(Hud.log_bbcode("Ana wins 40 with Pair of Aces", "win").contains("#f4f6f8"), "handresultaat wit")
	_expect(Hud.log_bbcode("Ana supports Bo", "emote").contains("#5ee06a"), "emote/truc groen")
	# ---------------- vier HUD-opties (CLD-014): togglen + gedrag
	for id in ["muck", "uncalled", "autoblinds"]:
		var before: bool = _hud.option_on(id)
		_hud.option_buttons[id].pressed.emit()
		await process_frame
		_expect(_hud.option_on(id) == not before, "optie %s togglet (%s)" % [id, str(_hud.option_on(id))])
		_expect((_hud.option_buttons[id].get_meta("option_mark") as Label).text == ("✕" if before else "✓"), "optie %s markering" % id)
		_hud.option_buttons[id].pressed.emit()
		await process_frame
		_expect(_hud.option_on(id) == before, "optie %s terug" % id)
	var losing := {"showdown": true, "payouts": [0, 100, 0], "refunds": [0, 0, 0], "pots": [{"amount": 100, "winners": [1]}]}
	_hud.set_option("muck", true)
	_expect(_hud.should_muck_losing(_ctrl.human_seat, losing), "always muck: verliezende showdown wordt gedumpt")
	_hud.set_option("muck", false)
	_expect(not _hud.should_muck_losing(_ctrl.human_seat, losing), "muck uit: hand blijft staan")
	_hud.set_option("muck", true)
	var unc := {"showdown": false, "payouts": [15, 0, 0], "refunds": [15, 0, 0], "pots": [{"amount": 15, "refund": true, "winners": [0]}]}
	_hud.set_option("uncalled", true)
	_expect(not _hud.should_show_uncalled(unc), "never show uncalled: niet-gecallde hand verborgen")
	_hud.set_option("uncalled", false)
	_expect(_hud.should_show_uncalled(unc), "uncalled uit: hand mag getoond")
	_hud.set_option("uncalled", true)
	_expect(_hud.auto_post_blinds(), "auto post blinds staat aan")
	_expect(_ctrl.hand != null and (int(_ctrl.hand.current_bet) > 0 or _ctrl.disp_bet[_ctrl.human_seat] >= 0), "blinds automatisch geplaatst")
	# ---------------- naamplaatjes (CLD-015): actie 2 s groen, beurt goudgeel, tijdsbalk rood laatste 5 s
	var np = _view.plates
	_expect(np != null and np.plates.size() >= 2, "naamplaatjes aanwezig")
	if np != null and np.plates.size() >= 2:
		var ns: int = 1
		var nn: String = _ctrl.seat_name(ns)
		np.refresh(ns, nn, "990", "", "normal", true, "", "", "", 990)
		np._on_action(ns, {"t": "call", "amount": 20, "to": 20})
		await process_frame
		await process_frame
		var pp: Dictionary = np.plates[ns]
		_expect(pp["pill"].visible and pp["act"].text.begins_with("CALL") and pp["act"].text.contains("20"), "naamplaatje toont CALL 20 (%s)" % pp["act"].text)
		_expect(pp["sb"].border_color.g > pp["sb"].border_color.r + 0.2, "groene gloed om het naamplaatje (%s)" % str(pp["sb"].border_color))
		np._clock_tick(1.0)
		await process_frame
		_expect(pp["pill"].visible, "actie staat na 1 s nog in het naamplaatje")
		np._clock_tick(1.3)
		await process_frame
		_expect(not pp["pill"].visible, "actie verdwijnt na 2 s uit het naamplaatje")
		# FOLD ook 2 s zichtbaar (ook al is de speler gevouwen)
		np.refresh(2, _ctrl.seat_name(2), "990", "Fold", "folded", true, "fold", "", "", 990)
		np._on_action(2, {"t": "fold"})
		await process_frame
		await process_frame
		var pf: Dictionary = np.plates[2]
		_expect(pf["pill"].visible and pf["act"].text == "FOLD", "FOLD 2 s in het naamplaatje (%s)" % pf["act"].text)
		_expect(pf["psb"].border_color.g > pf["psb"].border_color.r + 0.2, "groene actiepil bij FOLD (%s)" % str(pf["psb"].border_color))
		np._clock_tick(2.2)
		await process_frame
		_expect(not pf["pill"].visible, "FOLD verdwijnt na 2 s")
		# TOONT / NIET TONEN
		np.refresh(ns, nn, "990", "", "normal", true, "", "", "", 990)
		np.show_choice(ns, true)
		await process_frame
		await process_frame
		_expect(pp["pill"].visible and pp["act"].text == NamePlates.SHOW_LABEL.to_upper(), "showdown: TOONT (%s)" % pp["act"].text)
		np._clock_tick(2.2)
		np.show_choice(ns, false)
		await process_frame
		await process_frame
		_expect(pp["pill"].visible and pp["act"].text == NamePlates.MUCK_LABEL.to_upper(), "showdown: NIET TONEN (%s)" % pp["act"].text)
		np._clock_tick(2.2)
		# beurt: goudgele rand + tijdsbalk in het naamplaatje; laatste 5 s rood
		np._on_turn_started(ns, false, 20.0)
		np.refresh(ns, nn, "990", "", "turn", true, "", "", "", 990)
		await process_frame
		await process_frame
		_expect(pp["turn"], "speler aan de beurt")
		_expect(pp["sb"].border_color.r > 0.85 and pp["sb"].border_color.g > 0.6 and pp["sb"].border_color.b < 0.45, "beurt: goudgele rand (%s)" % str(pp["sb"].border_color))
		_expect(pp["bar"].visible and bool(pp["clock_on"]), "tijdsbalk in het naamplaatje")
		_expect(np.seat_time_left(ns) > 15.0, "beurtklok loopt (%s)" % str(np.seat_time_left(ns)))
		var c_red: Color = NamePlates.clock_color(4.0)
		var c_gold: Color = NamePlates.clock_color(6.0)
		_expect(c_red.r > c_red.g + 0.3, "tijdsbalk rood in de laatste 5 s (%s)" % str(c_red))
		_expect(c_gold.r > 0.9 and c_gold.g > 0.75 and c_gold.b < 0.5, "tijdsbalk goudgeel daarvoor (%s)" % str(c_gold))
		pp["clock_end_ms"] = Time.get_ticks_msec() + 4000
		np._clock_tick(0.0)
		await process_frame
		_expect(pp["bar_fill"].color.r > pp["bar_fill"].color.g + 0.3, "tijdsbalk kleurt rood (%s)" % str(pp["bar_fill"].color))
		np._on_turn_ended(ns)
		await process_frame
		_expect(not pp["bar"].visible, "tijdsbalk uit na de beurt")
		np.refresh(ns, nn, "990", "", "normal", true, "", "", "", 990)
		np.refresh(2, _ctrl.seat_name(2), "990", "", "normal", true, "", "", "", 990)
	# gevouwen speler verdwijnt uit de spelerslijst (CLD-015)
	_hud.player_status[2] = {"text": "FOLD", "kind": "fold"}
	_hud._refresh_players()
	_expect(not _hud.player_rows[2]["row"].visible, "gevouwen speler weg uit de spelerslijst")
	_hud.player_status.erase(2)
	_hud._refresh_players()
	_expect(_hud.player_rows[2]["row"].visible, "speler weer in de lijst zonder fold")
	# ---------------- bordkaarten in het boardpaneel: speel verder tot de flop (C = check/call)
	_decided.clear()
	_hud.guard.until_ms = 0
	_hud._unhandled_key_input(_key(KEY_C))
	await process_frame
	await process_frame
	_expect(_decided.size() >= 1 and str(_decided[0].get("action", "")) in ["check", "call"], "C voert check/call uit (%s)" % str(_decided))
	var t1 := Time.get_ticks_msec()
	while _view.board_open < 3 and _hud._hand_on and Time.get_ticks_msec() - t1 < 30000:
		if _ctrl._awaiting_human:
			var lg2: Dictionary = _ctrl.hand.legal_actions(_ctrl.human_seat)
			_ctrl.submit_human({"action": "check" if lg2.get("can_check", false) else "call"})
		await process_frame
	await create_timer(0.4).timeout
	_expect(_view.board_open >= 3, "bord gedeeld (%d)" % _view.board_open)
	var shown := 0
	for k in 5:
		if _hud.board_cards_nodes[k].visible:
			shown += 1
	_expect(shown >= 3, "boardpaneel toont minstens 3 kaarten (%d)" % shown)
	_expect(_hud.street_label.text.to_lower().contains("flop") or _hud.street_label.text.to_lower().contains("turn") or _hud.street_label.text.to_lower().contains("river"), "straatnaam in het boardpaneel (%s)" % _hud.street_label.text)
	_expect(_hud._board.size() >= 3, "HUD kent de bordkaarten (%d)" % _hud._board.size())
	for k in mini(_hud._board.size(), 5):
		_expect(_hud.board_cards_nodes[k].card() == int(_hud._board[k]), "bordkaart %d klopt (%d vs %d)" % [k, _hud.board_cards_nodes[k].card(), int(_hud._board[k])])
	_expect(_hud.pot_label.text != "" and _hud.pot_label.text != "0", "pot in het boardpaneel (%s)" % _hud.pot_label.text)
	# ---------------- YOU FOLDED: eigen fold toont paneel met de twee kaarten
	t1 = Time.get_ticks_msec()
	while not _ctrl._awaiting_human and _hud._hand_on and Time.get_ticks_msec() - t1 < 15000:
		await process_frame
	if _ctrl._awaiting_human and _hud._hand_on:
		# C-04: postflop presets min, ½ pot, ¾ pot, pot, max
		var post_vis: Array = []
		for b in _hud.presets:
			if b.visible:
				post_vis.append(b.text)
		_expect(post_vis.size() == 5, "postflop vijf presets (%s)" % str(post_vis))
		_expect(post_vis.size() >= 5 and post_vis[1] == "½ Pot" and post_vis[2] == "¾ Pot" and post_vis[3] == "Pot" and post_vis[4] == "Max", "postflop presets (min, ½ pot, ¾ pot, pot, max): %s" % str(post_vis))
		if _ctrl.hand != null and _ctrl.hand.legal_actions(_ctrl.human_seat).get("can_raise", false):
			_hud._preset_key(2)
			_expect(_hud._bet_to > _hud._bet_lo, "¾-pot-preset zet een bedrag boven minimum (%d)" % _hud._bet_to)
		_hud.guard.until_ms = 0
		_hud._unhandled_key_input(_key(KEY_F))
		await process_frame
		await process_frame
		_expect(_hud._folded, "eigen fold geregistreerd (toets F)")
		_expect(_hud.me_panel.visible, "YOU FOLDED-paneel zichtbaar")
		_expect(_hud.preview.visible and _hud._preview_cards[0].card() >= 0 and _hud._preview_cards[1].card() >= 0, "YOU FOLDED toont de twee eigen kaarten")
		var fr := _vr(_hud.me_panel)
		var vp1080 := _vpv()
		_expect(absf(fr.get_center().x - vp1080.x * 0.5) < 40.0 and fr.position.y > 500.0, "YOU FOLDED staat midden-onder (%s)" % str(fr))
	else:
		_expect(false, "geen eigen beurt op de flop om te folden")
	# wachten tot de hand afgelopen is
	t1 = Time.get_ticks_msec()
	while _hud._hand_on and Time.get_ticks_msec() - t1 < 20000:
		await process_frame
	await create_timer(0.4).timeout
	_expect(not _hud._hand_on, "hand afgelopen")
	_expect(not _hud.me_panel.visible, "YOU FOLDED verdwijnt na de hand")
	# wacht tot de sessie-afronding (max_hands=1) geweest is, zodat die het geschiedenispaneel niet meer sluit
	var ts := Time.get_ticks_msec()
	while not _hud.end_panel.visible and Time.get_ticks_msec() - ts < 6000:
		await process_frame
	await process_frame
	# ---------------- HAND HISTORY-paneel (tab schuift uit; huidige/afgelopen handen, winnaar/pot/handnaam, scroll)
	_expect(_hud._hand_history.size() >= 1, "handgeschiedenis bijgehouden (%d)" % _hud._hand_history.size())
	_expect(_hud.history_tab != null and _hud.history_tab.visible, "HAND HISTORY-tab aanwezig")
	_hud.history_tab.pressed.emit()
	await process_frame
	await create_timer(0.25).timeout
	_expect(_hud.recap_open() and _hud._history_mode, "HAND HISTORY-tab opent het paneel")
	_expect(_hud.recap_title.text.to_lower() == "hand history", "titel HAND HISTORY (%s)" % _hud.recap_title.text)
	_expect(_hud.recap_box.get_child_count() >= _hud._hand_history.size(), "geschiedenisregels aanwezig (%d)" % _hud.recap_box.get_child_count())
	_expect(_hud.recap_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_AUTO or _hud.recap_scroll.vertical_scroll_mode == ScrollContainer.SCROLL_MODE_DISABLED, "geschiedenis scrollt")
	var h0: Dictionary = _hud._hand_history[0]
	_expect(h0.has("winners") and h0.has("pot") and h0.has("hand_name") and int(h0.get("pot", 0)) > 0, "geschiedenis: winnaar/pot/handnaam (%s)" % str(h0))
	_hud._unhandled_key_input(_key(KEY_ESCAPE))
	await process_frame
	_expect(not _hud.recap_open(), "Esc sluit HAND HISTORY")
	_hud.history_tab.pressed.emit()
	await process_frame
	_expect(_hud.recap_open() and _hud._history_mode, "HAND HISTORY opnieuw geopend")
	_hud.history_tab.pressed.emit()
	await process_frame
	_expect(not _hud.recap_open(), "klik op de tab sluit HAND HISTORY")
	_hud.history_tab.pressed.emit()
	await process_frame
	_expect(_hud.recap_close != null and _hud.recap_close.visible, "Close-knop in het paneel")
	if _hud.recap_close != null:
		_hud.recap_close.pressed.emit()
	await process_frame
	_expect(not _hud.recap_open(), "klik op Close sluit HAND HISTORY")
	# ---------------- YOU WIN-overlay
	_hud.show_banner("You win 95", "Two Pair, Jacks and Sevens", 5.0, "Net +95")
	await process_frame
	await create_timer(0.2).timeout
	_expect(_hud.banner.visible, "YOU WIN-overlay zichtbaar")
	_expect(_hud.banner_title.text.to_upper() == "YOU WIN", "titel YOU WIN (%s)" % _hud.banner_title.text)
	_expect(_hud.win_amount_label.visible and _hud.win_amount_label.text == "95", "bedrag 95 in de overlay (%s)" % _hud.win_amount_label.text)
	_expect(_hud.win_click_label.visible and _hud.win_click_label.text.to_lower().contains("click to continue"), "Click to continue zichtbaar")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	_hud._on_banner_input(ev)
	await create_timer(0.8).timeout
	_expect(not _hud.banner.visible, "klik sluit de YOU WIN-overlay")
	_hud.show_banner("Bruno wins 120", "Flush, King high", 2.0, "")
	await process_frame
	_expect(_hud.banner.visible and not _hud.win_amount_label.visible and not _hud.win_click_label.visible, "gewone uitslag: geen YOU WIN-labels")
	_hud.fade_banner()
	_hud._hide_banner_now()
	print("PKR HUD %s controles=%d fouten=%d %s" % ["OK" if _bad.is_empty() else "FOUT", _checks, _bad.size(), "\n  ".join(_bad.slice(0, 14))])
	quit(0 if _bad.is_empty() else 2)

func _key(code: int) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	return ev

## Rechthoek in virtuele ontwerp-coördinaten (1920x1080 bij 16:9), relatief aan het veilige HUD-vlak.
func _vr(c: Control) -> Rect2:
	var r := c.get_global_rect()
	var s: Vector2 = _hud.safe.scale
	return Rect2((r.position - _hud.safe.global_position) / s, r.size / s)

func _vpv() -> Vector2:
	return HudLayout.virtual_size(Vector2(root.size))

func _inside(r: Rect2, vp: Vector2, m := MIN_MARGIN) -> bool:
	return r.position.x >= m - 0.6 and r.position.y >= m - 0.6 and r.end.x <= vp.x - m + 0.6 and r.end.y <= vp.y - m + 0.6

## Binnen het 16:9-veilige vlak (1920 breed) in virtuele coördinaten.
func _in_safe_x(r: Rect2) -> bool:
	return r.position.x >= MIN_MARGIN - 0.6 and r.end.x <= 1920.0 - MIN_MARGIN + 0.6
