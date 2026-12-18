extends SceneTree
## Driver voor test_r2_hud_logic (headless): R2-017/019/021/023/026/028/030/031/032/034/006 aan de echte tafel.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")

var _bad: Array = []
var _checks := 0
var _hud
var _view
var _ctrl
var _post_pots: Array = []
var _emotes := 0
var _cams := 0
var _done := false
var _hand_no := 0
var _header_ok := true
var _ran_first := false
var _first_done_wait := false
var _landing_seen := false

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 2
	Session.rng_seed = 7
	Session.start_stack = 1000
	Session.after_fold = -1
	Session.arrive = false
	Settings.show_tips = false
	Settings.cinematic = false
	Settings.set_card_mode(0)
	create_timer(100.0).timeout.connect(func():
		print("R2 HUD TIMEOUT %s" % "\n  ".join(_bad.slice(0, 10)))
		quit(3))
	await process_frame
	root.size = Vector2i(1920, 1080)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	_ctrl = scn.ctrl
	_view = scn.view
	_hud = scn.hud
	_ctrl.speed = 5.0
	_ctrl.max_hands = 2
	_ctrl.turn_time = 60.0
	_hud.emote_requested.connect(func(_e): _emotes += 1)
	_hud.camera_requested.connect(func(): _cams += 1)
	_ctrl.action_taken.connect(_on_action)
	_ctrl.hand_started.connect(_on_hand_started)
	_ctrl.turn_started.connect(func(seat: int, human: bool, _s: float):
		if human:
			_run_turn(seat))
	var t0 := Time.get_ticks_msec()
	while not _done and Time.get_ticks_msec() - t0 < 95000:
		await process_frame
	print("R2 HUD %s controles=%d fouten=%d %s" % ["OK" if _bad.is_empty() else "FOUT", _checks, _bad.size(), "\n  ".join(_bad.slice(0, 12))])
	quit(0 if _bad.is_empty() else 2)

func _expect(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_bad.append(msg)

func _on_action(_seat: int, entry: Dictionary) -> void:
	var t: String = str(entry.get("t", ""))
	if t.begins_with("post_"):
		# R2-034: op het moment van de eerste blindmelding moeten beide stacks al verlaagd zijn en de pot compleet
		var lowered := 0
		for i in range(1, _ctrl.disp_stack.size()):
			if int(_ctrl.disp_stack[i]) < int(_ctrl.hand.start_stacks[i]):
				lowered += 1
		_post_pots.append([t, int(str(_hud.pot_label.text).replace(",", "")), lowered])

func _on_hand_started(_hand) -> void:
	_hand_no += 1
	if _hand_no == 1:
		# R2-090: compacte status (stoel/blinds/pot) staat al bij de landing, vóór de eigen kaarten; de rest pas na de deal.
		_landing_seen = _hud.landing_panel != null and _hud.landing_panel.visible and not _hud._ui_revealed \
			and _hud.landing_label.text.contains("Pot") and _hud.landing_label.text.contains("Blinds")
	if _hand_no == 2:
		var t: String = _hud.last_action.text.to_lower()
		_header_ok = t.contains("hand 2") and t.contains("button") and not t.contains("wins")

func _run_turn(seat: int) -> void:
	if _done:
		return
	await create_timer(0.55).timeout
	if _done or _ctrl.hand == null or _ctrl.hand.is_over() or _ctrl.hand.current != seat:
		return
	if _hand_no == 1 and not _ran_first:
		_ran_first = true
		await _check_first_turn(seat)
	else:
		await _play_simple(seat)

func _play_simple(seat: int) -> void:
	var lg: Dictionary = _ctrl.hand.legal_actions(seat)
	_ctrl.submit_human({"action": "check" if lg.get("can_check", false) else "call"})

func _check_first_turn(seat: int) -> void:
	# R2-034: blinds kwamen samen: pot 15 en beide stacks verlaagd bij de eerste melding
	_expect(_post_pots.size() >= 2, "twee blindmeldingen gezien (%s)" % str(_post_pots))
	if _post_pots.size() >= 2:
		_expect(int(_post_pots[0][1]) == 15, "R2-034: pot staat al op 15 bij de eerste blindmelding (%s)" % str(_post_pots))
		_expect(int(_post_pots[0][2]) >= 2, "R2-034: beide blindstacks al verlaagd (%s)" % str(_post_pots))
	# R2-008: één primaire beurtfocus: geen YOUR TURN-pil en geen tweede gouden ring
	_expect(not _hud.turn_badge.visible, "R2-008: geen YOUR TURN-pil naast de actiebalk")
	_expect(not _hud.me_ring.visible, "R2-008: geen tweede gouden ring om het eigen paneel")
	# R2-090: landingsstatus gezien vóór de eigen kaarten en nu weer weg (samen met de gefaseerde HUD)
	_expect(_landing_seen, "R2-090: compacte status (stoel/blinds/pot) zichtbaar bij de landing, vóór de eigen kaarten")
	_expect(not _hud.landing_panel.visible and _hud._ui_revealed, "R2-090: landingsstatus wijkt voor de gefaseerde HUD bij de eigen kaarten")
	# R2-018: uitleg staat in de vaste regel; de actieknoppen hebben geen muisvolgende tooltip
	_expect(_hud.action_help.text.length() > 0, "R2-018: vaste uitlegregel boven de knoppen (%s)" % _hud.action_help.text)
	_expect(_hud.btn_call.tooltip_text == "" and _hud.btn_call.has_meta("help"), "R2-018: Call heeft geen muistooltip maar een uitleg-meta")
	_expect(_hud.btn_raise.tooltip_text == "" and _hud.btn_fold.tooltip_text == "", "R2-018: geen muistooltip over de knoppen")
	_expect(_hud.action_help.text.contains("→") or _hud.action_help.text.contains("Check"), "R2-017: calluitleg met potwaarden (%s)" % _hud.action_help.text)
	# R2-023: All-in staat niet naast Raise maar in een aparte bevestigingsstap
	_expect(_hud.btn_allin.get_parent() != _hud.btn_raise.get_parent(), "R2-023: All-in niet in dezelfde rij als Raise")
	_expect(not _hud.allin_row.visible, "R2-023: All-in-stap standaard dicht")
	var lg: Dictionary = _ctrl.hand.legal_actions(seat)
	if lg.get("can_raise", false):
		# R2-023: Max + Raise verzendt geen all-in maar opent de bevestigingsstap
		_hud.guard.until_ms = 0
		_hud._on_slider_moved(float(1000) * 0.999)
		_hud._set_amount(int(lg["max_raise_to"]))
		_hud._on_raise()
		_expect(_hud.allin_row.visible, "R2-023: Raise op Max opent de bevestigingsstap")
		_expect(_hud.allin_info.text.contains("left"), "R2-023: toont totaal en resterende stack (%s)" % _hud.allin_info.text)
		_expect(_ctrl._awaiting_human, "R2-023: er is nog niets verzonden")
		_hud._show_allin_confirm(false)
		_expect(not _hud.allin_row.visible, "R2-023: annuleren sluit de stap")
		# R2-024: uitlegregel toont totaal en meerkosten
		_expect(_hud.action_help.text.contains("more"), "R2-024: meerkosten in de uitleg (%s)" % _hud.action_help.text)
		_expect(_hud.slider_min_lbl.text != "" and _hud.slider_max_lbl.text != "", "R2-024: schuifuiteinden gelabeld")
	# R2-026: tijdens de korte ongevoeligheid zijn de knoppen niet gedimd
	_hud.guard.until_ms = Time.get_ticks_msec() + 400
	_hud._process(0.0)
	_expect(_hud.action_box.modulate.a >= 0.99, "R2-026: knoppen volledig zichtbaar tijdens de invoerblokkade")
	_hud.guard.until_ms = 0
	# R2-019: loslaten zonder indrukken in deze paneelstand telt niet; met indrukken wel
	var hits: Array = [0]
	var probe := func(): hits[0] += 1
	_hud._down_btn = null
	_hud._guarded_action(_hud.btn_fold, probe)
	_expect(hits[0] == 0, "R2-019: loslaten zonder geldige indruk telt niet")
	_hud._down_btn = _hud.btn_fold
	_hud._down_serial = _hud._action_serial
	_hud._guarded_action(_hud.btn_fold, probe)
	_expect(hits[0] == 1, "R2-019: indrukken en loslaten op dezelfde knop en stand telt")
	_hud._guarded_action(_hud.btn_fold, probe)
	_expect(hits[0] == 1, "R2-019: een tweede loslaat (dubbelklik) telt niet")
	# R2-028: tekstinvoer heeft voorrang op tafelsneltoetsen
	var mood_before: int = Settings.mood
	_emotes = 0
	_cams = 0
	_hud.bet_edit.grab_focus()
	await process_frame
	_expect(_hud.bet_edit.has_focus(), "R2-028: inzetveld krijgt focus")
	_expect(_hud.bet_edit.get_theme_stylebox("focus") != null, "R2-028: zichtbare focusrand op de invoer")
	for code in [KEY_1, KEY_6, KEY_C, KEY_F, KEY_R]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.pressed = true
		_hud._unhandled_key_input(ev)
	_expect(Settings.mood == mood_before, "R2-028: cijfer activeert geen stemming")
	_expect(_emotes == 0, "R2-028: 6 activeert geen gebaar")
	_expect(_cams == 0, "R2-028: C activeert geen camerawissel")
	_expect(_ctrl._awaiting_human, "R2-028: F/R bevestigt geen actie tijdens typen")
	_hud.bet_edit.release_focus()
	# R2-006: maat van het eigen kaartpaneel vóór de flop
	await create_timer(0.9).timeout
	var scale_before: float = _hud.me_panel.scale.x
	# spelen: check/call zodat de flop komt
	_hud.guard.until_ms = 0
	var lg2: Dictionary = _ctrl.hand.legal_actions(seat)
	_ctrl.submit_human({"action": "check" if lg2.get("can_check", false) else "call"})
	# flop afwachten en de tussenstand van de straatnaam zien
	var saw_dealing := false
	var t0 := Time.get_ticks_msec()
	while _view.board_open < 3 and _ctrl.hand != null and not _ctrl.hand.is_over() and Time.get_ticks_msec() - t0 < 20000:
		if _view.board_open in [1, 2] and _hud.street_label.text.to_lower().contains("dealing"):
			saw_dealing = true
		await process_frame
	if _view.board_open >= 3 and _ctrl.hand != null and not _ctrl.hand.is_over():
		_expect(saw_dealing, "R2-032: bij de eerste flopkaart staat 'Dealing flop' in de kop")
		await create_timer(0.9).timeout
		_expect(absf(_hud.me_panel.scale.x - scale_before) < 0.01, "R2-006: eigen hand verandert niet van formaat bij de flop (%s -> %s)" % [str(scale_before), str(_hud.me_panel.scale.x)])
	# R2-014: kop van hand 2 begint met de nieuwe hand/button, niet met de vorige uitslag
	while _hand_no < 2 and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	_expect(_hand_no >= 2, "hand 2 gestart (%d)" % _hand_no)
	_expect(_header_ok, "R2-014: nieuwe-handkop toont nieuwe hand/button, niet de vorige winnaar")
	# R2-091: uitslagvak houdt zijn schermanker vast, ook als de camera (kijker) intussen zou wisselen
	_hud.show_banner("Test", "Sub", 5.0, "")
	var by: float = _hud.banner.position.y
	var ov0: bool = _view.overview
	_view.overview = not ov0
	_hud._place_banner(0.05)
	_expect(absf(_hud.banner.position.y - by) < 0.6, "R2-091: uitslagvak blijft op zijn vaste anker tijdens een camerawissel (%s -> %s)" % [str(by), str(_hud.banner.position.y)])
	_view.overview = ov0
	_hud.fade_banner()
	_hud._hide_banner_now()
	# einde: speel hand 2 af via de gewone knop
	if _ctrl._awaiting_human:
		var lg3: Dictionary = _ctrl.hand.legal_actions(_ctrl.human_seat)
		_ctrl.submit_human({"action": "check" if lg3.get("can_check", false) else "call"})
	var tout := Time.get_ticks_msec()
	while _hand_no < 3 and not _ctrl.finished and Time.get_ticks_msec() - tout < 25000 and _ctrl._awaiting_human:
		var lg4: Dictionary = _ctrl.hand.legal_actions(_ctrl.human_seat)
		_ctrl.submit_human({"action": "check" if lg4.get("can_check", false) else "call"})
		await create_timer(0.3).timeout
	_done = true
