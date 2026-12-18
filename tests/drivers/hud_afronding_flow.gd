extends SceneTree
## Driver (test_hud_afronding, headless): de HUD-afronding aan de echte tafel:
##  - VT-125/126: houding, stemming en één gebaar bedienen aan tafel; houding overleeft een inzet;
##  - VT-106: stand "alleen zelf kijken (P)": kaarten verborgen tot de kijkactie, dan even zichtbaar;
##  - VT-134: conceptfiches naast de schuif zonder de stapel of inzet te muteeren, weg bij bevestigen;
##  - VT-140: terugblik met R tijdens de pauze/na afloop, Esc sluit, blokkeert het spel niet;
##  - layout van de nieuwe HUD-hoek op 720p, 1080p en 3440x1440.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const BetSlider = preload("res://game/bet_slider.gd")
const Hud = preload("res://game/hud.gd")

var _bad: Array = []
var _checks := 0
var _emotes: Array = []
var _done := false

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.num_bots = 2
	Session.rng_seed = 77
	Session.start_stack = 1000
	Session.after_fold = -1
	Settings.show_tips = false
	Settings.cinematic = false
	Settings.set_card_mode(3)      # vanaf de deal: alleen zelf kijken (P)
	Settings.posture = "social"
	Settings.mood = Social.RELAXED
	create_timer(80.0).timeout.connect(func():
		print("HUD AFRONDING TIMEOUT")
		quit(3))
	await process_frame
	root.size = Vector2i(1280, 720)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	var ctrl = scn.ctrl
	var view = scn.view
	var hud = scn.hud
	ctrl.speed = 5.0
	ctrl.max_hands = 1
	hud.emote_requested.connect(func(e): _emotes.append(e))
	ctrl.turn_started.connect(func(seat: int, human: bool, _secs: float):
		if not human:
			return
		if _done:
			# volgende eigen beurt in dezelfde hand: snel doorspelen (geen extra controles)
			await create_timer(0.1).timeout
			if ctrl.hand != null and not ctrl.hand.is_over() and ctrl.hand.current == seat:
				var lg2: Dictionary = ctrl.hand.legal_actions(seat)
				ctrl.submit_human({"action": "check" if lg2.get("can_check", false) else "call"})
			return
		_done = true
		await _at_human_turn(ctrl, view, hud))
	# wachten tot de sessie klaar is (max_hands = 1) en de terugblik beschikbaar is
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		if ctrl.hands_played >= 1 and not hud._hand_on and view.director.last_recap.get("events", []).size() > 0:
			break
		await process_frame
	await create_timer(0.4).timeout
	_expect(ctrl.hands_played >= 1 and not hud._hand_on, "eerste hand is afgespeeld")
	await _after_hand(ctrl, view, hud)
	print("HUD AFRONDING %s controles=%d fouten=%d %s" % ["OK" if _bad.is_empty() else "FOUT", _checks, _bad.size(), "\n  ".join(_bad)])
	quit(0 if _bad.is_empty() else 2)

func _expect(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_bad.append(msg)

func _key(hud, code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	hud._unhandled_key_input(ev)

func _rect(c: Control) -> Rect2:
	return c.get_global_rect()

func _at_human_turn(ctrl, view, hud) -> void:
	# wachten tot de HUD de eigen kaarten heeft getoond
	var t0 := Time.get_ticks_msec()
	while not hud._own_shown and Time.get_ticks_msec() - t0 < 6000:
		await process_frame
	var actor = view.director.actor(ctrl.human_seat)
	_expect(actor != null, "eigen personage bestaat aan tafel")
	# stand 3 vanaf de deal: de kaarten zijn wel gedeeld (eigen kans/beurt loopt), maar niet zichtbaar
	_expect(hud._own_shown, "kaarten zijn gedeeld (stand 3 wacht niet op eigen_dealt)")
	_expect(Settings.card_mode() == 3 and not hud.preview.visible, "stand 3 bij de deal: kaartvenster verborgen")
	_expect(hud.hint_label.text == "Press P to look at your cards", "stand 3 bij de deal: P-hint (%s)" % hud.hint_label.text)
	# ---------------- VT-125: aparte bediening houding, stemming, één gebaar
	for id in ["recline", "social", "attentive"]:
		_expect(hud.posture_buttons.has(id) and (hud.posture_buttons[id] as Button).focus_mode == Control.FOCUS_ALL,
			"houding %s: knop focusbaar" % id)
	# R2-010: stemmingen en gebaren staan in het emotewiel (niet dubbel in de presence-popover); de popover houdt
	# zithouding en kaartweergave.
	_expect(hud.mood_buttons.is_empty() and hud.gesture_btn == null, "R2-010: geen dubbele stemmings/gebaarlijst in de popover")
	for c in hud.emote_panel._mood_box.get_children():
		if c is Button and c.has_meta("mood"):
			_expect((c as Button).focus_mode == Control.FOCUS_ALL, "stemmingsknop focusbaar")
	_expect(hud.card_mode_btn != null and hud.card_mode_btn.focus_mode == Control.FOCUS_ALL, "kaartweergaveknop focusbaar")
	_expect(hud.presence_panel.get_theme_stylebox("panel") != null, "hoek gebruikt de HUD-paneelstijl")
	_expect(hud.card_mode_btn.text != "", "kaartweergaveknop heeft leesbare tekst")
	# houding kiezen via de knop
	(hud.posture_buttons["recline"] as Button).pressed.emit()
	_expect(Settings.posture == "recline", "houding: Settings.posture = recline")
	await process_frame
	if actor != null:
		_expect(actor.get_posture() == "recline", "houding: director past de houding toe (%s)" % (actor.get_posture() if actor != null else "-"))
	_expect((hud.posture_buttons["recline"] as Button).button_pressed, "houding: actieve knop is gemarkeerd")
	# V wisselt naar de volgende houding en terug
	_key(hud, KEY_V)
	_expect(Settings.posture == "social", "V wisselt de zithouding (na recline: %s)" % Settings.posture)
	_key(hud, KEY_V)
	_key(hud, KEY_V)
	_expect(Settings.posture == "recline", "V doorloopt alle drie de houdingen (%s)" % Settings.posture)
	# stemming via het emotewiel (R2-010/R2-027): gekozen stemming krijgt een vinkje
	hud.emote_panel.mood_chosen.emit(Social.CONFIDENT)
	_expect(Settings.mood == Social.CONFIDENT, "stemming: Settings.mood = Confident")
	await process_frame
	if actor != null:
		_expect(actor.mood == Social.CONFIDENT, "stemming: actor neemt de stemming over (%d)" % actor.mood)
		_expect(actor.get_posture() == "recline", "stemming verandert de houding niet")
	# één gebaar uit het wiel
	_emotes.clear()
	hud.emote_panel.visible = true
	hud.emote_panel.refresh()
	var nod_slot := -1
	for i in 8:
		if hud.emote_panel.emote_at(i) == Social.NOD:
			nod_slot = i
			break
	_expect(nod_slot >= 0, "R2-011: beschikbare reacties (o.a. Nod) staan in het wiel")
	if nod_slot >= 0:
		hud.emote_panel.play_slot(nod_slot)
	hud.emote_panel.visible = false
	_expect(_emotes == [Social.NOD], "gebaar-knop stuurt één knik: %s" % str(_emotes))
	await process_frame
	if actor != null:
		_expect(actor.get_posture() == "recline", "gebaar laat de houding staan")
		_expect(Settings.mood == Social.CONFIDENT, "gebaar laat de stemming staan")
	# ---------------- layout hoop: 720p, 1080p, 3440x1440
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3440, 1440)]:
		root.size = sz
		await process_frame
		await process_frame
		var pr := _rect(hud.presence_panel)
		var vp := Rect2(Vector2.ZERO, Vector2(root.size))
		_expect(pr.size.x > 40.0 and pr.size.y > 40.0, "%s: hoek heeft inhoud (%s)" % [sz, str(pr)])
		_expect(vp.encloses(pr), "%s: hoek past in het scherm (%s in %s)" % [sz, str(pr), str(vp)])
		for c in [hud.quick_bar, hud.pot_panel, hud.me_panel, hud.action_panel, hud.log_panel, hud.safe.get_node("Icons")]:
			if c.visible:
				_expect(not pr.intersects(_rect(c)), "%s: geen overlap met %s (%s vs %s)" % [sz, c.name, str(pr), str(_rect(c))])
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	# ---------------- VT-106: alleen zelf kijken (P)
	hud.set_card_mode(3)
	_expect(Settings.card_mode() == 3, "kaartstand 3 gekozen")
	_expect(not view.lift_human_cards and not view.open_own_3d, "stand 3: eigen 3D-kaarten dicht op het vilt")
	await process_frame
	_expect(not hud.preview.visible, "stand 3: kaartvenster verborgen tot de kijkactie")
	var hint_before: String = hud.hint_label.text
	_expect(hint_before == "Press P to look at your cards", "stand 3: hint vraagt om P (%s)" % hint_before)
	_expect(not hint_before.contains("Pair") and not hint_before.contains("High") and not hint_before.contains("Ace"), "stand 3: geen handsterkte verklapt voor de peek")
	ctrl.human_peek()
	await process_frame
	_expect(hud.preview.visible, "P toont de eigen kaarten tijdens de kijkactie")
	_expect(hud.hint_label.text != hint_before, "tijdens de peek is de handhint weer zichtbaar (%s)" % hud.hint_label.text)
	# na de kijkactie gaan de kaarten weer netjes dicht
	await create_timer(Hud.PEEK_SECS + 0.5).timeout
	_expect(not hud.preview.visible, "na de kijkactie verdwijnt het kaartvenster weer")
	_expect(not hud._peeking, "peek-window is afgelopen")
	_expect(hud.hint_label.text == "Press P to look at your cards", "daarna weer de P-hint")
	hud.set_card_mode(0)
	await process_frame
	_expect(hud.preview.visible, "terug naar HUD-paneel: kaarten zichtbaar")
	_expect(not view.lift_human_cards and not view.open_own_3d, "stand 0: 3D-kaarten blijven op het vilt")
	# ---------------- R2-025: geen tweede indicator (rode conceptfiches) naast de schuif meer
	var lg: Dictionary = hud._lg
	_expect(not lg.is_empty() and lg.get("can_raise", false), "mens kan raisen (schuif testbaar)")
	var stack_before: Array = ctrl.disp_stack.duplicate()
	var bet_before: Array = ctrl.disp_bet.duplicate()
	var pot_before: int = ctrl.pot_display_total()
	if lg.get("can_raise", false):
		hud.guard.until_ms = 0
		hud._on_slider_moved(float(BetSlider.RESOLUTION) * 0.55)
		await process_frame
		_expect(not hud.concept_visible(), "R2-025: geen tweede schuifknop (conceptfiches) naast de lijn")
		_expect(hud.action_help.text.contains("more"), "R2-024: uitlegregel toont totaal en meerkosten (%s)" % hud.action_help.text)
		_expect(ctrl.disp_stack == stack_before and ctrl.disp_bet == bet_before and ctrl.pot_display_total() == pot_before,
			"schuiven muteert stapel, inzet of pot niet")
	else:
		_expect(false, "zonder raise geen schuif kunnen testen")

func _after_hand(ctrl, view, hud) -> void:
	# houding en stemming overleven de inzet/hand
	var actor = view.director.actor(ctrl.human_seat)
	if actor != null:
		_expect(actor.get_posture() == "recline", "VT-126: houding overleeft de inzet (%s)" % actor.get_posture())
	_expect(Settings.posture == "recline", "VT-126: Settings.posture blijft recline")
	_expect(Settings.mood == Social.CONFIDENT, "VT-125: stemming blijft Confident")
	_expect(hud.card_mode_btn != null and Settings.card_mode() == 0, "kaartstand blijft wat de speler koos")
	# ---------------- VT-140: terugblik
	var recap: Dictionary = view.director.last_recap
	_expect(hud._recap_can_open(), "terugblik beschikbaar na de hand")
	hud.close_recap()
	_key(hud, KEY_R)
	_expect(hud.recap_open(), "R opent de terugblik na afloop")
	_expect(hud.recap_box.get_child_count() == recap.get("events", []).size(), "alle openbare gebeurtenissen staan in de terugblik (%d vs %d)" % [hud.recap_box.get_child_count(), recap.get("events", []).size()])
	_expect(hud.recap_title.text.contains(str(int(recap.get("hand", 0)))), "terugblik noemt de hand (%s)" % hud.recap_title.text)
	var rows: Array = Hud.recap_rows(recap, hud._seat_names())
	var all_text := ""
	for r in rows:
		all_text += str(r["text"]) + "\n"
	_expect(rows.size() == recap.get("events", []).size(), "recap_rows geeft elke gebeurtenis")
	_expect(not all_text.to_lower().contains("hole") and not all_text.contains("Ace") and not all_text.contains("A♥"), "geen verborgen kaarten in de terugblik")
	_expect(all_text.contains("Hand dealt") and all_text.contains("Hand ended"), "begin en eind van de hand staan erin: %s" % all_text)
	_expect(not ctrl.hold and not ctrl.menu_pause and not hud.flow.is_open(), "terugblik blokkeert of pauzeert het spel niet")
	# past op 720p, 1080p en ultrawide en valt over geen enkel belangrijk paneel
	for sz in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(3440, 1440)]:
		root.size = sz
		await process_frame
		await process_frame
		hud.recap_panel.reset_size()
		hud.recap_panel.size = Vector2(360, minf(hud.recap_panel.get_combined_minimum_size().y, 420.0))
		var rr := _rect(hud.recap_panel)
		var vp := Rect2(Vector2.ZERO, Vector2(root.size))
		_expect(vp.encloses(rr), "%s: terugblik past in het scherm (%s)" % [sz, str(rr)])
		for c in [hud.end_panel, hud.action_panel, hud.me_panel, hud.log_panel, hud.safe.get_node("Icons")]:
			if c.visible:
				_expect(not rr.intersects(_rect(c)), "%s: terugblik raakt %s niet (%s vs %s)" % [sz, c.name, str(rr), str(_rect(c))])
	root.size = Vector2i(1280, 720)
	await process_frame
	await process_frame
	_key(hud, KEY_ESCAPE)
	_expect(not hud.recap_open(), "Esc sluit de terugblik")
	_expect(not hud.flow.is_open(), "Esc sloot alleen de terugblik, niet het menu")
	# vanuit het eindscherm nog eens open en dicht met R
	_key(hud, KEY_R)
	_expect(hud.recap_open(), "R opent de terugblik ook na afloop van de sessie")
	_key(hud, KEY_R)
	_expect(not hud.recap_open(), "R sluit de terugblik weer")
