extends SceneTree
## Driver (test_arrival_review, headless): aankomst met "I'm ready", oriëntatiebeeld, eigen houding, al lopend leven,
## één welkom, hints, sociale plek (linkerbuur) en de tempo-afspraken na een fold / tussen handen.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Fade = preload("res://game/fade.gd")
const Arrival = preload("res://game/arrival.gd")
const ArrivalHints = preload("res://game/arrival_hints.gd")
const SeatPlace = preload("res://game/seat_place.gd")
const SeatCam = preload("res://game/seat_cam.gd")
const PaceRules = preload("res://game/pace_rules.gd")
const Pacing = preload("res://core/pacing.gd")

var _bad: Array = []

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.rng_seed = 42
	Session.start_stack = 1000
	Session.after_fold = -1
	Settings.cinematic = true
	Settings.show_tips = true
	Settings.tips_seen = false
	Settings.turn_camera = 0
	Settings.fast_anim = false
	create_timer(90.0).timeout.connect(func():
		print("ARRIVAL REVIEW TIMEOUT")
		quit(3))
	await process_frame
	await _case_arrival()
	await _case_seat_and_pace()
	print("ARRIVAL REVIEW %s %s" % ["OK" if _bad.is_empty() else "FOUT", "\n  ".join(_bad)])
	quit(0 if _bad.is_empty() else 2)

func _expect(ok: bool, msg: String) -> void:
	print("  ", "goed " if ok else "FOUT ", msg)
	if not ok:
		_bad.append(msg)

func _inside(view, cam_pos: Vector3, look: Vector3, point: Vector3, margin := 0.92) -> bool:
	var b := Basis.looking_at(look - cam_pos, Vector3.UP)
	var q := b.inverse() * (point - cam_pos)
	if q.z >= -0.05:
		return false
	var tv := tan(deg_to_rad(SeatCam.lens(4)) * 0.5) * margin
	var th := tv * 16.0 / 9.0
	return absf(q.x / -q.z) <= th and absf(q.y / -q.z) <= tv

func _case_arrival() -> void:
	Arrival.force_confirm = true
	ArrivalHints.force_enabled = 1
	Session.num_bots = 4
	Session.opponents = ["Casper", "Isa", "Kenji", "Victor"]
	Session.arrive = true
	Fade.fade_in(self, 1.1, true)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	root.size = Vector2i(1920, 1080)
	var got := {"hand": false, "hand_t": 0.0}
	scn.ctrl.hand_started.connect(func(_h):
		got["hand"] = true
		got["hand_t"] = Time.get_ticks_msec() / 1000.0)
	# wacht tot de aankomst er is
	var arrival = null
	var t0 := Time.get_ticks_msec()
	while arrival == null and Time.get_ticks_msec() - t0 < 5000:
		for c in scn.get_children():
			if c is Arrival:
				arrival = c
		await process_frame
	_expect(arrival != null, "aankomst begint")
	if arrival == null:
		return
	_expect(arrival.full and arrival.confirm, "volledige aankomst met rustige start (VT-111)")
	# VT-112: oriëntatiebeeld toont eigen stoel, eigen stapel en beide buren
	var iv: Array = arrival.intro_view()
	var pos0: Vector3 = iv[0]
	var look0: Vector3 = iv[1]
	var v = scn.view
	var own_ok := _inside(v, pos0, look0, v.seats[0]["root"].position + Vector3(0, 0.9, 0))
	var stack_ok := _inside(v, pos0, look0, v.seats[0]["stack_pos"] + Vector3(0, 0.08, 0))
	var n1_ok := _inside(v, pos0, look0, v.seats[1]["root"].position + Vector3(0, 1.0, 0))
	var n4_ok := _inside(v, pos0, look0, v.seats[4]["root"].position + Vector3(0, 1.0, 0))
	_expect(own_ok and stack_ok and n1_ok and n4_ok, "oriëntatiebeeld: eigen stoel=%s stapel=%s buren=%s/%s (VT-112)" % [str(own_ok), str(stack_ok), str(n1_ok), str(n4_ok)])
	_expect(arrival._seat_mark == null and arrival._seat_glow != null, "R2-083: geen zwevende titel, rugleuning licht op")
	# VT-114: twee al lopende bezigheden, verschillend per start
	var life: Array = arrival.view.director.last_arrival_life
	var kinds: Array = []
	var seats_life: Array = []
	for e in life:
		seats_life.append(e[0])
		kinds.append(e[1])
	_expect(life.size() == 2 and seats_life[0] != seats_life[1] and kinds[0] != kinds[1], "twee verschillende tafelgenoten doen elk iets anders: %s" % [str(life)])
	var seqs: Array = []
	for sd in [11, 23, 37]:
		var s: Array = arrival.view.director.arrival_life(sd)
		seqs.append(str(s))
	_expect(seqs[0] != seqs[1] or seqs[1] != seqs[2] or seqs[0] != seqs[2], "beginfasen verschillen per start: %s" % [str(seqs)])
	# wacht op de klaar-knop
	t0 = Time.get_ticks_msec()
	while not arrival.awaiting_ready and Time.get_ticks_msec() - t0 < 9000:
		if not is_instance_valid(arrival):
			break
		await process_frame
	_expect(is_instance_valid(arrival) and arrival.awaiting_ready, "klaar-knop verschijnt (VT-111)")
	_expect(not got["hand"], "er wordt nog niet gedeeld voor de bevestiging (VT-111)")
	from_checkpoint(arrival, scn)
	# VT-115: één klein welkom, niet herhaald
	var d = scn.view.director
	_expect(d.welcomed_seat >= 1 and d.welcomed_seat <= 4, "één tafelgenoot begroet (stoel %d)" % d.welcomed_seat)
	_expect(not d.welcome(1), "begroeting wordt niet herhaald (VT-115)")
	# VT-116: één hint tegelijk, bovenaan, boven de kaarten en het actiepaneel
	var h = scn.hints
	_expect(h.current_step() == "seat", "hint bij aankomst: waar je zit (VT-116)")
	_expect(h.visible_steps() == ["seat"], "nooit twee hints tegelijk (VT-116)")
	var pr: Rect2 = h.panel_rect()
	var ap: Rect2 = scn.hud.action_panel.get_global_rect() if scn.hud.action_panel != null else Rect2()
	var mp: Rect2 = scn.hud.me_panel.get_global_rect() if scn.hud.me_panel != null else Rect2()
	_expect(pr.size.x > 0.0 and pr.position.y < 200.0, "hint staat in de vrije bovenstrook (%s)" % str(pr))
	_expect(not pr.intersects(ap) and not pr.intersects(mp), "hint bedekt geen keuze of kaarten (%s)" % str(pr))
	# R2-084/085: de camera blijft op de stoel (geen automatisch tegenshot); kaarten nog niet gedeeld
	await create_timer(1.2).timeout
	var back_now: float = scn.view.rig.transform.origin.distance_to(scn.view.SEAT_CAM_POS)
	_expect(back_now < 0.25, "camera blijft op de eigen stoel, geen tegenshot (%.2f m)" % back_now)
	_expect(scn.view.seats[0]["cards"].is_empty(), "kaarten nog niet gedeeld tijdens het wachten (VT-118)")
	# R2-084: het tegenshot kan nog wel vrijwillig (portretweergave)
	arrival._toggle_portrait()
	await create_timer(0.95).timeout
	var port_d: float = scn.view.rig.transform.origin.distance_to(scn.view.SEAT_CAM_POS)
	_expect(port_d > 1.2 and scn.view.own_body.full(), "vrijwillige portretweergave toont het hele personage (%.2f m)" % port_d)
	await create_timer(3.0).timeout
	_expect(scn.view.rig.transform.origin.distance_to(scn.view.SEAT_CAM_POS) < 0.25, "portretweergave keert terug naar de stoel")
	# bevestigen: eerst nog even op de knop wachten (niet automatisch), dan meteen delen
	var t_confirm := Time.get_ticks_msec() / 1000.0
	arrival._confirm()
	t0 = Time.get_ticks_msec()
	while not got["hand"] and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	_expect(got["hand"], "na bevestigen begint het delen (VT-111)")
	_expect(got["hand_t"] - t_confirm < 2.0, "delen begint meteen na de bevestiging (%.2f s)" % (got["hand_t"] - t_confirm))
	await create_timer(1.7).timeout
	_expect(scn.ctrl.hands_played == 1 and scn.ctrl.hand != null, "eerste hand is begonnen")
	var logk: Array = []
	if scn.ctrl.hand != null:
		for e in scn.ctrl.hand.action_log:
			logk.append(e.get("t", ""))
	_expect(logk.has("post_sb") and logk.has("post_bb"), "geen blind gemist na de rustige start: %s" % [str(logk)])
	_expect(h.current_step() == "look", "na het delen: hoe je kijkt (VT-116)")
	across_hints(h, scn)
	scn.process_mode = Node.PROCESS_MODE_DISABLED
	Arrival.force_confirm = false
	ArrivalHints.force_enabled = -1
	await create_timer(0.3).timeout

func from_checkpoint(_arrival, _scn) -> void:
	pass

func across_hints(h, _scn) -> void:
	_expect(h.show_step("react"), "na een hand: hoe je reageert (VT-116)")
	_expect(h.current_step() == "react" and h.visible_steps() == ["seat", "look", "react"], "drie momenten, elk één keer: %s" % [str(h.visible_steps())])
	_expect(not h.show_step("seat"), "geen herhaling van een eerdere hint (VT-116)")
	ArrivalHints.force_enabled = 0
	var off = ArrivalHints.new()
	off.force_enabled = 0
	root.add_child(off)
	_expect(not off.enabled() and not off.show_step("seat"), "tips uit: geen aanwijzingen (VT-116)")
	off.queue_free()
	ArrivalHints.force_enabled = 1

func _case_seat_and_pace() -> void:
	Arrival.force_confirm = false
	Session.arrive = false
	Session.num_bots = 4
	Session.opponents = SeatPlace.arrange(["Casper", "Isa", "Kenji", "Victor"], "Isa")
	Settings.tempo_index = Pacing.Speed.RELAXED
	Settings.after_fold = Pacing.AfterFold.FAST_FORWARD
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	root.size = Vector2i(1920, 1080)
	await create_timer(1.4).timeout
	var c = scn.ctrl
	var v = scn.view
	_expect(c.seat_name(1) == "Isa", "gekozen speler zit links naast de speler (VT-113): %s" % c.seat_name(1))
	var names0: Array = []
	var pos0: Array = []
	for i in v.seats.size():
		names0.append(c.seat_name(i))
		pos0.append((v.seats[i]["root"] as Node3D).position)
	var blinds0 := Vector2i(c.small_blind, c.big_blind)
	var button0: int = c.table.button
	_expect(c.after_fold == Pacing.AfterFold.WATCH, "relaxed tempo: na fold blijven kijken (VT-119)")
	_expect(c.hand_pause > PaceRules.HAND_PAUSE_BASE, "adempauze tussen handen staat aan (VT-120): %.2f s" % c.hand_pause)
	# camerawissel verandert geen posities, blinds of beurtvolgorde (VT-113)
	v.toggle_camera()
	await create_timer(0.9).timeout
	var same := true
	for i in v.seats.size():
		if c.seat_name(i) != names0[i] or not (v.seats[i]["root"] as Node3D).position.is_equal_approx(pos0[i]):
			same = false
	_expect(same, "camerawissel verandert stoelen of namen niet (VT-113)")
	_expect(Vector2i(c.small_blind, c.big_blind) == blinds0 and c.table.button == button0, "camerawissel verandert blinds of button niet (VT-113)")
	scn.process_mode = Node.PROCESS_MODE_DISABLED
	await create_timer(0.2).timeout
