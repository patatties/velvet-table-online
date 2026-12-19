extends Node
## Tafelscene: bouwt controller, 3D-weergave en HUD, en regelt autoplay/screenshot in testmodus.

const TableController = preload("res://game/table_controller.gd")
const TableView = preload("res://game/table_view.gd")
const Hud = preload("res://game/hud.gd")
const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const NetTableController = preload("res://game/net_table_controller.gd")
const NetSession = preload("res://net/net_session.gd")
const AvatarSocial = preload("res://game/avatar/avatar_social.gd")
const Fade = preload("res://game/fade.gd")
const SceneSwitch = preload("res://game/scene_switch.gd")
const Arrival = preload("res://game/arrival.gd")
const ArrivalHints = preload("res://game/arrival_hints.gd")
const PaceRules = preload("res://game/pace_rules.gd")
const PeekRules = preload("res://game/peek_rules.gd")
const Pacing = preload("res://core/pacing.gd")
const HandAwards = preload("res://game/store/hand_awards.gd")
const RewardToast = preload("res://game/store/reward_toast.gd")
const Bankroll = preload("res://game/store/bankroll.gd")
const Audio = preload("res://game/audio.gd")

var ctrl
var view
var hud
var hints                       # ArrivalHints: één uitleg per moment voor nieuwe spelers (VT-116)
var _shot_done := false

func _ready() -> void:
	var net = NetSession.current
	if net != null and net.client != null and net.client.started:
		_make_net_controller(net)
	else:
		_make_local_controller()
	if Session.fps_report:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
	ctrl.setup()
	Audio.set_table_mode(true)          # PKR CLD-011: aan tafel geen menu-/loungemuziek
	if ctrl.get("is_network") != true:
		Bankroll.follow(ctrl)       # voor de HUD: het eindscherm toont de verrekende balans
	add_child(ctrl)
	view = TableView.new()
	view.name = "TableView"
	add_child(view)
	view.setup(ctrl)
	ctrl.presentation_busy = view.presentation_busy
	if "reveal_busy" in ctrl:
		ctrl.reveal_busy = view.reveal_busy
	if "dealer_busy" in ctrl:
		ctrl.dealer_busy = view.dealer_voice_pending
	if "payout_busy" in ctrl:
		ctrl.payout_busy = func() -> bool: return view.win_chips != null and view.win_chips.busy()
	if "bet_rest" in ctrl:
		ctrl.bet_rest = view.bet_rest_left
	if ctrl.get("is_network") == true:
		ctrl.reward_busy = view.reward.busy
	elif "reward_busy" in ctrl:
		ctrl.reward_busy = func() -> bool: return view.reward.busy() or (view.reward.was_moment and not view.reward.brief and hud != null and hud.banner.visible)
	hud = Hud.new()
	hud.name = "Hud"
	add_child(hud)
	hud.view = view
	hud.setup(ctrl)
	RewardToast.attach(self, ctrl, HandAwards.attach(ctrl))      # Laurels na elke hand + melding (P1)
	Fade.fade_in(get_tree(), 1.1)
	hud.menu_requested.connect(_to_menu)
	hud.restart_requested.connect(_play_again)
	hud.camera_requested.connect(_on_camera_request)
	hud._on_log(tr("Press E for moods and emotes."))
	# tafelregel voor spieken (review VT-133): bij de start voor iedereen gelijk uitgelegd
	var peek_rule: bool = Session.peek_public
	if ctrl.get("is_network") == true and ctrl.get("client") != null:
		peek_rule = bool(ctrl.client.lobby.get("peek", true))
	hud._on_log(PeekRules.table_note(peek_rule))
	if Bankroll.uncounted and ctrl.get("is_network") != true:
		hud._on_log(tr("Your chips cannot be saved right now. This session does not count."))
	hud.mood_requested.connect(ctrl.human_mood)
	hud.emote_requested.connect(ctrl.human_emote)
	if ctrl.has_signal("peek_requested"):
		ctrl.peek_requested.connect(func(seat): view.director.request_peek(seat))
	# PKR: klik op eigen kaarten (TableView.peek_requested) -> bewuste kijkactie via de controller (openbaar peek-signaal
	# en het kijkgebaar van het personage)
	if view.has_signal("peek_requested"):
		view.peek_requested.connect(func(seat):
			if ctrl != null and ctrl.has_method("human_peek") and (not "human_seat" in ctrl or int(ctrl.human_seat) == seat):
				ctrl.human_peek())
	hints = ArrivalHints.new()
	hints.name = "ArrivalHints"
	add_child(hints)
	ctrl.hand_started.connect(func(_h): hints.show_step("look"))
	ctrl.hand_finished.connect(func(_r): hints.show_step("react"))
	view.cinema.state_changed.connect(hud.set_cinematic)
	ctrl.session_finished.connect(_on_session_finished)
	# PKR CLD-010: de controller meldt de presentatie-wachtrij; game.gd koppelt de records aan camera, audio en HUD-log.
	if ctrl.has_signal("queue_event"):
		ctrl.queue_event.connect(_on_queue_event)
	if Session.rest_demo != "":
		# testmodus: iedereen dezelfde rusthouding van de handen (--rest rail|fold|cards|mocap)
		for d in view.seats:
			d["actor"].rest_kind = Session.rest_demo
			d["actor"]._rest_next = 1.0e9
	if Session.no_hud:
		hud.hide()
		view.plates.hide()
	if Session.screenshot_path != "" and Session.view_mode == "auto:result":
		ctrl.hand_finished.connect(_on_result_shot)
	elif Session.screenshot_path != "" and Session.view_mode == "auto:reveal":
		ctrl.showdown.connect(_on_reveal_shots)
	elif Session.screenshot_path != "" and Session.view_mode in ["auto:showdown", "auto:runout"]:
		view.auto_overview_started.connect(_on_overview_shot)
	elif Session.screenshot_path != "" and Session.view_mode.begins_with("auto:"):
		view.cinema.state_changed.connect(_on_cine_state)
	elif Session.screenshot_path != "":
		if Session.shot_at != "":
			_connect_shot_at()
		else:
			ctrl.turn_started.connect(_maybe_screenshot)
		view.set_camera(Session.view_mode == "overview", true)
		if Session.view_mode == "low":
			view.debug_pose = view._cam_transform(Vector3(2.6, 0.55, 2.4), Vector3(0, 0.55, 0))
			view.rig.transform = view.debug_pose
		elif Session.view_mode == "stern":
			view.debug_pose = view._cam_transform(Vector3(-5.5, 2.2, 6.5), Vector3(0, 0.9, -1.0))
			view.rig.transform = view.debug_pose
		elif Session.view_mode.begins_with("pose:"):
			# vrije camera voor close-ups: --view pose:px,py,pz,tx,ty,tz (scheepscoordinaten)
			var f := Session.view_mode.substr(5).split_floats(",")
			if f.size() == 6:
				view.debug_pose = view._cam_transform(Vector3(f[0], f[1], f[2]), Vector3(f[3], f[4], f[5]))
				view.rig.transform = view.debug_pose
		elif Session.view_mode.begins_with("seat:"):
			# close-up van een stoel: --view seat:N[:hoek_graden[:afstand[:hoogte[:focus_y[:focus_z]]]]] (hoek 0 = vanaf de tafel,
			# 90 = rechts; focus in stoelruimte, bv. 0.8:-0.3 voor de handen op de rand)
			var p := Session.view_mode.split(":")
			var si := clampi(int(p[1]), 0, view.seats.size() - 1)
			var ang := deg_to_rad(float(p[2]) if p.size() > 2 else 25.0)
			var dist := float(p[3]) if p.size() > 3 else 1.5
			var hgt := float(p[4]) if p.size() > 4 else 1.25
			var r: Node3D = view.seats[si]["root"]
			var focus := Vector3(0, float(p[5]) if p.size() > 5 else 0.88, float(p[6]) if p.size() > 6 else -0.12)
			var cam_l := focus + Vector3(sin(ang) * dist, hgt - focus.y, -cos(ang) * dist)
			view.debug_pose = view._cam_transform(r.transform * cam_l, r.transform * focus)
			view.rig.transform = view.debug_pose
			view.seats[si]["avatar"].visible = true
		elif Session.view_mode.begins_with("close"):
			# close-up van twee buren: --view close:N (stoel N en N+1, gezien vanaf de overkant)
			var si := clampi(int(Session.view_mode.get_slice(":", 1)) if Session.view_mode.contains(":") else 1, 0, view.seats.size() - 1)
			var sj: int = (si + 1) % view.seats.size()
			# de eigen stoel (0) is in de spelerscamera verborgen: neem dan de andere buurman
			if sj == 0 and si > 1:
				sj = si - 1
			elif si == 0:
				si = 1
				sj = 2 % view.seats.size()
			var pa: Vector3 = view.seats[si]["root"].position
			var pb: Vector3 = view.seats[sj]["root"].position
			var mid := (pa + pb) * 0.5 + Vector3(0, 1.02, 0)
			var cam_pos := mid.lerp(Vector3(0, 1.62, 0), 0.6)
			view.debug_pose = view._cam_transform(cam_pos, mid)
			view.rig.transform = view.debug_pose
	GameLog.info("tafel gestart: %s bots=%d stack=%d blinds=%d/%d autoplay=%d" % ["LAN" if ctrl.get("is_network") == true else "lokaal", Session.num_bots, Session.start_stack, ctrl.small_blind, ctrl.big_blind, Session.autoplay])
	if Arrival.none():
		ctrl.start()
	else:
		# eerst aankomen; delen begint pas als het beeld licht is
		var arrival := Arrival.new()
		add_child(arrival)
		arrival.intro_guard = self
		arrival.finished.connect(ctrl.start)
		arrival.begin(view, hud)
		if arrival.full:
			hints.show_step("seat")

func _make_local_controller() -> void:
	ctrl = TableController.new()
	ctrl.name = "TableController"
	var bl := Session.blinds()
	ctrl.small_blind = bl.x
	ctrl.big_blind = bl.y
	ctrl.num_bots = Session.num_bots
	ctrl.bot_level = Session.bot_level
	ctrl.opponents = Session.opponents
	ctrl.start_stack = Session.start_stack
	ctrl.human_stack = Bankroll.sit(Session.start_stack)
	ctrl.rng_seed = Session.rng_seed
	if Session.turn_time > 0.0:
		ctrl.turn_time = Session.turn_time
	# "Game speed": denktijd van bots en pauzes; autoplay (tests) speelt snel en wacht niet op stemmen en gebaren
	ctrl.tempo = Settings.tempo_index if (Session.autoplay == 0 or Session.paced) else Pacing.Speed.FAST
	if Session.autoplay > 0:
		ctrl.human_controlled = false
		ctrl.max_hands = Session.autoplay
		ctrl.hand_pause = 1.2
	if Session.fast:
		ctrl.speed = 25.0
	if Session.speed_override > 0.0:
		ctrl.speed = Session.speed_override
	ctrl.wait_for_presentation = (Session.autoplay == 0 or Session.paced) and ctrl.speed < 4.0
	ctrl.log_tempo = Session.test_mode
	if Session.autoplay == 0 and not Session.fast:
		# adempauze tussen twee handen (review VT-120): kaartspel terug, button doorschuiven; snel/autoplay niet
		ctrl.hand_pause = PaceRules.hand_pause(Settings.tempo_index, Settings.fast_anim, Session.fast)
	_apply_after_fold()

## LAN-tafel: dezelfde HUD en TableView, maar de host bepaalt wat er gebeurt (zie net/).
func _make_net_controller(net) -> void:
	ctrl = NetTableController.new()
	ctrl.name = "NetTableController"
	ctrl.client = net.client
	ctrl.tempo = Settings.tempo_index
	if Session.autoplay > 0:
		ctrl.human_controlled = false
		ctrl.max_hands = Session.autoplay
	if Session.fast:
		ctrl.speed = 25.0
	if Session.speed_override > 0.0:
		ctrl.speed = Session.speed_override
	ctrl.wait_for_presentation = Session.autoplay == 0 and ctrl.speed < 4.0
	ctrl.log_tempo = Session.test_mode
	_apply_after_fold()

## Ook als het venster dichtgaat: verrekenen met wat er nu staat.
func _exit_tree() -> void:
	Audio.set_table_mode(false)
	Audio.rush = false
	Bankroll.leave_table(ctrl)

## PKR CLD-010: record uit de gebeurteniswachtrij van de controller.
## - hud/log/chat/direct: meteen tonen (HUD-log loopt daarnaast al direct via ctrl.log_line);
## - camera: `view.look_at_event` (cameraregisseur), ook bij overslaan/springen naar de eindtoestand;
## - audio: `Audio.event` (respecteert Audio.rush: bij inhalen slaan niet-prioritaire klanken over);
## - anim: de bestaande animaties/audio lopen al via de tafel-signalen (action_taken, board_dealt, ...), dus niet
##   nochmaals afspelen (voorkomt dubbele camerabeats en geluid).
func _on_queue_event(rec: Dictionary) -> void:
	if rec.is_empty():
		return
	var ev = rec.get("event", {})
	if not (ev is Dictionary) or ev.is_empty():
		return
	var phase: String = str(rec.get("phase", ""))
	var kind: String = str(ev.get("kind", ""))
	var ev_name: String = str(ev.get("name", ""))
	var data = ev.get("data", {})
	var seat := 0
	var text := ""
	var audio_name := ev_name
	if data is Dictionary:
		seat = int(data.get("seat", data.get("s", 0)))
		text = str(data.get("text", ""))
		audio_name = str(data.get("ev", ev_name))
	if kind in ["hud", "log", "chat", "direct"]:
		if hud != null and text != "" and phase in ["start", "urgent", "done"] and hud.has_method("_add_log"):
			hud._add_log(text, kind if kind in ["log", "chat"] else "")
		return
	if kind == "camera":
		if view != null and view.has_method("look_at_event") and phase in ["start", "urgent", "skip", "jump"]:
			view.look_at_event(_queue_camera_kind(ev_name, seat), seat)
		return
	if kind == "audio":
		if phase in ["start", "urgent"] and audio_name != "":
			Audio.event(audio_name)
		return

## Naam uit de wachtrij -> camerabeat (zie TableView.look_at_event / CameraDirector.on_event).
func _queue_camera_kind(ev_name: String, seat: int) -> String:
	match ev_name:
		"board_2": return "flop"
		"board_3": return "turn"
		"board_4": return "river"
		"bet", "raise": return "bet"
		"allin": return "allin"
		"turn": return "turn_own" if seat == 0 else "turn_other"
	return ev_name

## Play Again: eerst verrekenen, dan een tafel die bij het saldo past.
func _play_again() -> void:
	Bankroll.leave_table(ctrl)
	Session.start_stack = Bankroll.fit(Session.start_stack, Session.STACKS)
	SceneSwitch.go(get_tree(), SceneSwitch.TABLE)

func _to_menu() -> void:
	Bankroll.leave_table(ctrl)
	if NetSession.current != null:
		NetSession.current.shutdown()
	var tree := get_tree()
	Fade.out_then(tree, SceneSwitch.go.bind(tree, SceneSwitch.MENU), 0.4)

func _on_session_finished(summary: Dictionary) -> void:
	if Session.autoplay > 0:
		var ok: bool = summary.get("ok", false)
		var net = NetSession.current
		if net != null and net.host != null:
			# host: ook het chipbehoud van de host-autoritatieve tafel telt mee
			summary["host"] = net.host.summary
			ok = ok and net.host.summary.get("ok", false)
			summary["ok"] = ok
		GameLog.info("AUTOPLAY SAMENVATTING: %s" % JSON.stringify(summary))
		if net != null:
			net.shutdown()
			await get_tree().create_timer(0.8).timeout
		get_tree().quit(0 if ok else 2)

## --shot-at deal|board|sweep|push[:sec[:n]]: screenshot(s) `sec` seconden na de n-de keer (vanaf 1) dat de dealer
## deelt, bordkaarten legt, inzetten veegt of de pot schuift (camera volgens --view). Voor de dealergebaren.
var _shot_at_n := 0
func _connect_shot_at() -> void:
	var p := Session.shot_at.split(":")
	var sig: Signal
	match p[0]:
		"deal": sig = ctrl.hand_started
		"board": sig = ctrl.board_dealt
		"sweep": sig = ctrl.bets_swept
		_: sig = ctrl.hand_finished
	var delay := float(p[1]) if p.size() > 1 else 0.5
	var nth := int(p[2]) if p.size() > 2 else 1
	sig.connect(func(_a = null, _b = null):
		_shot_at_n += 1
		if _shot_at_n != nth or _shot_done:
			return
		_shot_done = true
		await get_tree().create_timer(delay / maxf(view.spd(), 0.1)).timeout
		for k in Session.shots:
			if k > 0:
				await get_tree().create_timer(Session.shot_interval).timeout
			await RenderingServer.frame_post_draw
			if DisplayServer.get_name() != "headless":
				var path := Session.screenshot_path
				if Session.shots > 1:
					path = path.get_basename() + "_%d.png" % k
				DirAccess.make_dir_recursive_absolute(path.get_base_dir())
				get_viewport().get_texture().get_image().save_png(path)
				GameLog.info("screenshot (%s) %s" % [Session.shot_at, path])
		if Session.screenshot_quit:
			get_tree().quit(0))

func _maybe_screenshot(_seat: int, _is_human: bool, _secs: float) -> void:
	if (Session.shot_turn == "human" and not _is_human) or (Session.shot_turn == "other" and _is_human):
		return
	if _shot_done or ctrl.hand == null or ctrl.hand.board.size() < 3 or ctrl.disp_pot + 0 < 0:
		return
	if ctrl.pot_display_total() < ctrl.big_blind * 3:
		return
	_shot_done = true
	ctrl.hold = not Session.shot_live
	var wait := 2.8 if not Session.shot_live else 0.2
	if Session.emote_demo != "" or Session.mood_demo >= 0:
		# demo voor screenshots: de bots doen een emote of krijgen een stemming
		for s in range(1, view.seats.size()):
			if Session.emote_demo != "":
				view.director.on_emote(s, AvatarSocial.emote_index(Session.emote_demo))
			if Session.mood_demo >= 0:
				view.director.on_mood(s, Session.mood_demo)
		wait = 1.9
	if Session.gesture_demo != "":
		view.demo_gesture(Session.gesture_demo)
		wait = 0.25
	if Session.win_demo != "":
		view.demo_win(Session.win_demo)
		wait = 2.6 if view.cinema.active else (1.2 if Session.win_demo in ["split", "side"] else 0.05)    # filmisch win-shot (--win-demo big): midden in het shot
	if Session.view_mode == "cine":
		view.cinema.play_demo()
		wait = 3.6
	await get_tree().create_timer(wait).timeout
	if Session.spot_demo >= -1:
		# vergelijken (--spot N): eerst een beeld zonder spot (<naam>_uit.png), dan met de spot vast op stoel N
		# (-1 = alleen uit), meteen op volle sterkte
		view.yacht.set_active_seat(null)
		view.yacht._seat_k = 0.0
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		if DisplayServer.get_name() != "headless":
			get_viewport().get_texture().get_image().save_png(Session.screenshot_path.get_basename() + "_uit.png")
		var sn: int = Session.spot_demo
		view.yacht.set_active_seat(view.seats[sn]["root"] if sn >= 0 and sn < view.seats.size() else null)
		view.yacht._seat_k = 1.0 if sn >= 0 else 0.0
		await get_tree().process_frame
		await get_tree().process_frame
	for k in Session.shots:
		if k > 0:
			await get_tree().create_timer(Session.shot_interval).timeout
		await RenderingServer.frame_post_draw
		if DisplayServer.get_name() != "headless":
			var img := get_viewport().get_texture().get_image()
			var path := Session.screenshot_path
			if Session.shots > 1:
				path = path.get_basename() + "_%d.png" % k
			DirAccess.make_dir_recursive_absolute(path.get_base_dir())
			var err := img.save_png(path)
			GameLog.info("screenshot %s (%d) %dx%d (venster %s, 3D-schaal %.2f)" % [path, err, img.get_width(), img.get_height(), str(get_window().size), get_viewport().scaling_3d_scale])
	ctrl.hold = false
	if Session.screenshot_quit:
		get_tree().quit(0)

# ------------------------------------------------------------------ FPS-meting (--fps-report)

var _fps_t := 0.0
var _fps_frames := 0
var _fps_max_dt := 0.0
var _fps_min_fps := 9999.0
var _fps_demo_next := 4.0

func _process(dt: float) -> void:
	_tick_camera_request(dt)
	if not Session.fps_report:
		return
	_fps_t += dt
	# --fps-report met --win-demo: steeds opnieuw een uitbetaling, zodat er tijdens de hele meting fiches bewegen
	if Session.win_demo != "" and _fps_t >= _fps_demo_next:
		_fps_demo_next += 4.0
		view.demo_win(Session.win_demo)
	if _fps_t < 6.0:
		return          # opwarmen (shaders, kaartatlas, wolken)
	_fps_frames += 1
	_fps_max_dt = maxf(_fps_max_dt, dt)
	if _fps_t >= 16.0:
		var n := _fps_frames
		var secs := _fps_t - 6.0
		GameLog.info("FPS_REPORT kwaliteit=%d resolutie=%s 3D-schaal=%.2f gemiddeld=%.1f traagste_frame=%.1fms (%.0f fps) frames=%d" % [
			view.yacht_quality(), str(get_window().size), get_viewport().scaling_3d_scale, n / secs, _fps_max_dt * 1000.0, 1.0 / maxf(_fps_max_dt, 0.0001), n])
		get_tree().quit(0)

## --view auto:result : screenshot kort na de eerste showdown (winnende kaarten, handnaam, winst-melding).
func _on_result_shot(result: Dictionary) -> void:
	if _shot_done or not result.get("showdown", false):
		return
	_shot_done = true
	ctrl.hold = true
	if view.cinema.active:
		view.cinema.abort(true)
	await get_tree().create_timer(1.6).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(Session.screenshot_path.get_base_dir())
	img.save_png(Session.screenshot_path)
	GameLog.info("screenshot (resultaat) %s %dx%d" % [Session.screenshot_path, img.get_width(), img.get_height()])
	get_tree().quit(0)

## --view auto:reveal : reeks van --shots K beelden (elke --shot-interval s) vanaf het begin van de eerste showdown (volgorde van omdraaien).
func _on_reveal_shots(_hands: Dictionary) -> void:
	if _shot_done:
		return
	_shot_done = true
	for k in Session.shots:
		await get_tree().create_timer(Session.shot_interval).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(Session.screenshot_path.get_basename() + "_%d.png" % k)
	GameLog.info("screenshot (reveal) %s_0..%d" % [Session.screenshot_path.get_basename(), Session.shots - 1])
	get_tree().quit(0)

## --view auto:allin|showdown|win : screenshot midden in het eerste echte filmische shot van dat soort.
func _on_cine_state(active: bool) -> void:
	if not active or _shot_done:
		return
	var want := Session.view_mode.substr(5)
	if view.cinema._kind != want:
		return
	_shot_done = true
	ctrl.hold = true
	await get_tree().create_timer(0.9 if want == "showdown" else 2.3).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(Session.screenshot_path.get_base_dir())
	img.save_png(Session.screenshot_path)
	GameLog.info("screenshot (shot %s) %s %dx%d" % [want, Session.screenshot_path, img.get_width(), img.get_height()])
	get_tree().quit(0)

## --view auto:showdown | auto:runout : screenshot in het bovenaanzicht dat het spel bij de showdown (pot onderweg naar
## de winnaar) of bij de all-in-runout (bord wordt uitgedeeld) zelf kiest.
func _on_overview_shot(reason: String) -> void:
	if _shot_done or reason != Session.view_mode.substr(5):
		return
	_shot_done = true
	await get_tree().create_timer(2.2 if reason == "showdown" else 1.8).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(Session.screenshot_path.get_base_dir())
	img.save_png(Session.screenshot_path)
	GameLog.info("screenshot (overzicht %s) %s %dx%d" % [reason, Session.screenshot_path, img.get_width(), img.get_height()])
	get_tree().quit(0)

## "After I fold" (Settings.after_fold, of --after-fold voor een testrun; dan ook bij autoplay).
## In de sociale stand (Relaxed) en op LAN blijft kijken de standaard; wie sneller wil, kiest het in Settings of drukt op
## doorspoelen (review VT-119).
func _apply_after_fold() -> void:
	ctrl.after_fold = PaceRules.after_fold_effective(Session.after_fold, Settings.after_fold, Settings.tempo_index, ctrl.get("is_network") == true)
	ctrl.ff_in_autoplay = Session.after_fold >= 0 and Session.autoplay > 0

## Toetsen die bij de aankomst horen (review VT-044/119). HUD, tafel en menu hebben hun eigen toetsen (F, C=check/call, K, Tab=camera, ...).
func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus != null and (focus is LineEdit or focus is TextEdit):
		return
	if event.keycode == PeekRules.KEY:
		# bewust opnieuw kijken: dezelfde openbare handeling, de tafel ziet dat je kijkt (VT-044/133)
		if ctrl != null and ctrl.has_method("human_peek"):
			ctrl.human_peek()
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_T:
		# tijdelijke doorspoeltoets na een eigen fold (naast de knop in de HUD)
		if ctrl != null and ctrl.has_method("can_skip") and ctrl.can_skip():
			ctrl.skip_hand()
			get_viewport().set_input_as_handled()

# ------------------------------------------------------------------ aankomst-invoer en camerawissel (R2-089/091)

## R2-089: de intro verwerkt de afsluitende invoer (overslaan/klaar). Daarna mag dezelfde ingehouden toets (echo)
## of de loslating van de muisklik niet meteen in de speellaag landen. Andere toetsen blijven gewoon beschikbaar.
var _intro_keys := {}          # keycode -> true zolang ingehouden na de intro
var _intro_btns := {}          # muisbutton -> true tot loslaten

func note_intro_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		_intro_keys[event.keycode] = true
	elif event is InputEventMouseButton and event.pressed:
		_intro_btns[event.button_index] = true

## Mag deze gebeurtenis stil ingeslagen worden (en zo nodig de administratie bijwerken)? Puur te testen zonder viewport.
func intro_swallow(event: InputEvent) -> bool:
	if event is InputEventKey:
		var k: int = event.keycode
		if not _intro_keys.has(k):
			return false
		if not event.pressed:
			_intro_keys.erase(k)       # loslaten: een nieuwe druk telt daarna weer gewoon
		elif not event.echo:
			_intro_keys.erase(k)       # een nieuwe (niet-echo) druk mag weer door
			return false
		return true
	if event is InputEventMouseButton:
		var b: int = event.button_index
		if not _intro_btns.has(b):
			return false
		if not event.pressed:
			_intro_btns.erase(b)
		return true
	return false

func _input(event: InputEvent) -> void:
	if intro_swallow(event):
		get_viewport().set_input_as_handled()

## R2-091: uitbetaling zonder tussenstops. Tijdens de uitbetaling wordt de camerawissel uitgesteld; meerdere
## klikken in dezelfde tijd laten alleen de laatste keuze gelden (geen tussenstand in de 3D-camera).
var _cam_pending := false
var _cam_goal := -1            # 0 = stoel, 1 = overzicht
var _cam_mode_goal := ""       # PKR: volgende camerastand (dynamic/first_person/overview/orbit/...)
var _cam_wait_t := 0.0

func _on_camera_request() -> void:
	# PKR-camerastand (cameraknop of Tab in de HUD; C is check/call): wisselt door dynamic -> first_person -> overview -> orbit -> compass
	if view != null and view.get("camera_mode") != null and view.has_method("set_camera_mode"):
		var from_mode: String = _cam_mode_goal if (_cam_pending and _cam_mode_goal != "") else String(view.camera_mode)
		var i: int = view.CAMERA_CYCLE.find(from_mode)
		_cam_mode_goal = view.CAMERA_CYCLE[(i + 1) % view.CAMERA_CYCLE.size()]
		_cam_pending = true
		_cam_wait_t = 0.0
		return
	var cur: bool = bool(view.overview) if view != null else false
	var target: bool = not cur
	if _cam_pending and _cam_goal >= 0:
		target = not bool(_cam_goal)      # laatste invoer wint, ten opzichte van de vorige wens
	_cam_goal = 1 if target else 0
	_cam_pending = true
	_cam_wait_t = 0.0

func _payout_busy() -> bool:
	if view == null:
		return false
	var w = view.get("win_chips")
	if w != null and w.has_method("busy") and w.busy():
		return true
	return false

## R2-091: pas toepassen als de uitbetaling klaar is (en één keer, met de laatst gekozen stand).
func _tick_camera_request(dt: float) -> void:
	if not _cam_pending or view == null:
		return
	if _payout_busy():
		_cam_wait_t += dt
		return
	# PKR-camerastand: pas toepassen als de uitbetaling klaar is (laatste keuze wint, net als de oude wissel)
	if _cam_mode_goal != "" and view.has_method("set_camera_mode"):
		var m: String = _cam_mode_goal
		_cam_mode_goal = ""
		_cam_pending = false
		view.set_camera_mode(m)
		return
	if _cam_goal < 0:
		_cam_pending = false
		return
	_cam_pending = false
	var want: bool = _cam_goal == 1
	var cur: bool = bool(view.overview)
	if want != cur:
		view.toggle_camera()
	_cam_goal = -1
	if _cam_mode_goal != "" and view.has_method("set_camera_mode"):
		var m2: String = _cam_mode_goal
		_cam_mode_goal = ""
		_cam_pending = false
		view.set_camera_mode(m2)
		return
	if _cam_goal < 0:
		_cam_pending = false
		return
