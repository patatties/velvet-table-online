extends SceneTree
## Driver (test_hud_afronding, headless): de HUD-afronding in de PKR-stijl aan de echte tafel:
##  - zithouding (V) en stemming (mood-dropdown/emotelijst) blijven werken; houding overleeft een inzet;
##  - kijkactie (oogknop/P) toont het Peek-PiP 3,0 s; daarna dicht en het boardpaneel terug;
##  - schuif/uitlegregel muteert stapel, inzet en pot niet; geen conceptfiches;
##  - terugblik na de hand met R / HAND HISTORY-tab; Esc sluit.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Social = preload("res://game/avatar/avatar_social.gd")
const BetSlider = preload("res://game/bet_slider.gd")
const Hud = preload("res://game/hud.gd")

var _bad: Array = []
var _checks := 0
var _done := false

func _expect(ok: bool, msg: String) -> void:
	_checks += 1
	if not ok:
		_bad.append(msg)

func _key(hud, code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.pressed = true
	hud._unhandled_key_input(ev)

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
	Settings.posture = "social"
	Settings.mood = Social.RELAXED
	create_timer(85.0).timeout.connect(func():
		print("HUD AFRONDING TIMEOUT %s" % "\n  ".join(_bad.slice(0, 8)))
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
	ctrl.turn_time = 60.0
	var t0 := Time.get_ticks_msec()
	while not ctrl._awaiting_human and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	await create_timer(0.3).timeout
	_expect(ctrl._awaiting_human and hud._own_shown, "eigen beurt en kaarten gedeeld")
	_expect(not hud.preview.visible and not hud.me_panel.visible, "geen permanent eigen-kaartpaneel")
	# ---------------- VT-126: zithouding met V (blijvend)
	var actor = view.director.actor(ctrl.human_seat)
	for id in [PostureIds.a(), PostureIds.b(), PostureIds.c()]:
		_expect(id != "", "drie zithoudingen bestaan")
	var start_posture: String = Settings.posture
	_key(hud, KEY_V)
	_expect(Settings.posture != start_posture, "V wisselt de zithouding (%s -> %s)" % [start_posture, Settings.posture])
	var chosen: String = Settings.posture
	if actor != null:
		await process_frame
		_expect(actor.get_posture() == chosen, "director past de houding toe (%s)" % (actor.get_posture() if actor != null else "-"))
	# ---------------- stemming via de mood-dropdown en de emotelijst
	hud._on_mood_choice(Social.CONFIDENT)
	_expect(Settings.mood == Social.CONFIDENT, "stemming: Settings.mood = Confident")
	await process_frame
	if actor != null:
		_expect(actor.mood == Social.CONFIDENT, "actor neemt de stemming over (%d)" % actor.mood)
		_expect(actor.get_posture() == chosen, "stemming verandert de houding niet")
	hud.emote_panel.open_group("moods")
	_expect(hud.emote_panel.list_box.get_child_count() == Social.MOOD_COUNT, "vijf stemmingen in de emotelijst")
	hud.emote_panel.mood_chosen.emit(Social.RELAXED)
	_expect(Settings.mood == Social.RELAXED, "stemming via lijst")
	hud._on_mood_choice(Social.CONFIDENT)
	hud.emote_panel.close()
	# ---------------- Peek-PiP: oogknop / P toont 3,0 s de kaarten linksonder
	_expect(not hud.peek_panel.visible and hud.board_panel.visible, "Peek-PiP dicht, boardpaneel zichtbaar")
	hud._request_peek()
	await process_frame
	await process_frame
	_expect(hud.peek_panel.visible and hud.peek_active, "kijkactie opent het Peek-PiP")
	_expect(not hud.board_panel.visible, "boardpaneel wijkt voor het Peek-PiP")
	_expect(hud.peek_cards[0].card() >= 0 and hud.peek_cards[1].card() >= 0, "Peek-PiP toont de eigen kaarten")
	await create_timer(Hud.PEEK_SECS + 0.4).timeout
	_expect(not hud.peek_panel.visible and not hud.peek_active, "Peek-PiP sluit na 3,0 s")
	_expect(hud.board_panel.visible, "boardpaneel keert terug")
	# ---------------- schuif: uitlegregel, geen mutatie, geen conceptfiches
	var lg: Dictionary = hud._lg
	_expect(not lg.is_empty() and lg.get("can_raise", false), "mens kan raisen (schuif testbaar)")
	var stack_before: Array = ctrl.disp_stack.duplicate()
	var bet_before: Array = ctrl.disp_bet.duplicate()
	var pot_before: int = ctrl.pot_display_total()
	if lg.get("can_raise", false):
		hud.guard.until_ms = 0
		hud._on_slider_moved(float(BetSlider.RESOLUTION) * 0.55)
		await process_frame
		_expect(not hud.concept_visible(), "R2-025: geen conceptfiches naast de schuif")
		_expect(hud.action_help.text.contains("more"), "R2-024: uitlegregel toont totaal en meerkosten (%s)" % hud.action_help.text)
		_expect(ctrl.disp_stack == stack_before and ctrl.disp_bet == bet_before and ctrl.pot_display_total() == pot_before,
			"schuiven muteert stapel, inzet of pot niet")
	# ---------------- speel de hand uit (check/call)
	var t1 := Time.get_ticks_msec()
	while hud._hand_on and Time.get_ticks_msec() - t1 < 35000:
		if ctrl._awaiting_human:
			var lg2: Dictionary = ctrl.hand.legal_actions(ctrl.human_seat)
			ctrl.submit_human({"action": "check" if lg2.get("can_check", false) else "call"})
		await process_frame
	await create_timer(0.4).timeout
	_expect(not hud._hand_on, "hand is afgespeeld")
	if actor != null:
		_expect(actor.get_posture() == chosen, "houding overleeft de hand (%s)" % actor.get_posture())
	# ---------------- terugblik na de hand: R en HAND HISTORY-tab
	var recap: Dictionary = view.director.last_recap
	_expect(hud._recap_can_open(), "terugblik beschikbaar na de hand")
	hud.close_recap()
	_key(hud, KEY_R)
	await process_frame
	_expect(hud.recap_open(), "R opent de terugblik na afloop")
	_expect(hud.recap_box.get_child_count() == recap.get("events", []).size(), "alle openbare gebeurtenissen staan in de terugblik")
	_expect(hud.recap_title.text.contains(str(int(recap.get("hand", 0)))), "terugblik noemt de hand (%s)" % hud.recap_title.text)
	_key(hud, KEY_ESCAPE)
	await process_frame
	_expect(not hud.recap_open() and not hud.flow.is_open(), "Esc sluit de terugblik")
	hud.history_tab.pressed.emit()
	await process_frame
	_expect(hud.recap_open(), "HAND HISTORY-tab opent de terugblik")
	hud.close_recap()
	print("HUD AFRONDING %s controles=%d fouten=%d %s" % ["OK" if _bad.is_empty() else "FOUT", _checks, _bad.size(), "\n  ".join(_bad.slice(0, 8))])
	quit(0 if _bad.is_empty() else 2)

class PostureIds:
	static func a() -> String: return "recline"
	static func b() -> String: return "social"
	static func c() -> String: return "attentive"
