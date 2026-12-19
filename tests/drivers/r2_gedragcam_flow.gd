extends SceneTree
## Driver (test_r2_gedragcam, headless): aankomst en camera (R2-083..089, 094), houding/stemming/inset (R2-079/080/081),
## gedrag op de echte tafel (R2-069/071/073/074/076/077), HUD-fasering (R2-090) en de eerste hand.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Fade = preload("res://game/fade.gd")
const Arrival = preload("res://game/arrival.gd")
const ArrivalHints = preload("res://game/arrival_hints.gd")
const SeatCam = preload("res://game/seat_cam.gd")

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
	Settings.posture = "social"
	Settings.mood = 0
	create_timer(120.0).timeout.connect(func():
		print("R2 GEDRAGCAM TIMEOUT")
		quit(3))
	await process_frame
	await _run()
	print("R2 GEDRAGCAM %s %s" % ["OK" if _bad.is_empty() else "FOUT", "\n  ".join(_bad)])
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
	var tv := tan(deg_to_rad(SeatCam.lens(view.seats.size())) * 0.5) * margin
	var th := tv * 16.0 / 9.0
	return absf(q.x / -q.z) <= th and absf(q.y / -q.z) <= tv

func _run() -> void:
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
	var v = scn.view
	var d = v.director
	# R2-083: geen zwevende titel; rugleuning licht op; eigen naamplaatje blijft
	_expect(arrival._seat_mark == null and arrival._seat_glow != null, "R2-083: geen zwevende 'Your seat', rugleuning-gloed aanwezig")
	_expect(arrival._seat_glow != null and arrival._seat_glow.get_parent() == v.seats[0]["root"], "gloed hangt aan de eigen stoel")
	# R2-087: oriëntatiebeeld toont ieder gezicht vrij (niet achter een ander)
	var iv: Array = arrival.intro_view()
	var pos0: Vector3 = iv[0]
	var look0: Vector3 = iv[1]
	var own_ok := _inside(v, pos0, look0, v.seats[0]["root"].position + Vector3(0, 0.9, 0))
	var stack_ok := _inside(v, pos0, look0, v.seats[0]["stack_pos"] + Vector3(0, 0.08, 0))
	var n1_ok := _inside(v, pos0, look0, v.seats[1]["root"].position + Vector3(0, 1.0, 0))
	var n4_ok := _inside(v, pos0, look0, v.seats[4]["root"].position + Vector3(0, 1.0, 0))
	_expect(own_ok and stack_ok and n1_ok and n4_ok, "oriëntatiebeeld: eigen stoel/stapel/buren in beeld")
	_expect(float(arrival._intro_choice.get("pair", -1.0)) >= 0.16 or v.seats.size() <= 2, "R2-087: gezichten in het introbeeld blijven uit elkaar (paar %.2f)" % float(arrival._intro_choice.get("pair", -1.0)))
	# R2-085: de camerabaan schampt het eigen hoofd niet (per frame; blijft achter de eigen stoel). De laatste
	# zitstap komt bij de eigen ogen; daar staat OwnBody al op first-person en is het eigen hoofd verborgen.
	var head_w: Vector3 = arrival._head_point(0)
	var min_d := 99.0
	var min_early := 99.0
	var behind_ok := true
	for k in 51:
		var w := float(k) / 50.0
		var tf: Transform3D = arrival.pose(w)
		var dd: float = tf.origin.distance_to(head_w)
		min_d = minf(min_d, dd)
		if w <= 0.7:
			min_early = minf(min_early, dd)
		var lc: Vector3 = (v.seats[0]["root"] as Node3D).to_local(tf.origin)
		var lh: Vector3 = (v.seats[0]["root"] as Node3D).to_local(head_w)
		if lc.z < lh.z + 0.004:
			behind_ok = false
	var tf_end: Transform3D = arrival.pose(1.0)
	_expect(min_early > 0.20 and behind_ok and tf_end.origin.distance_to(v.SEAT_CAM_POS) < 0.01, "R2-085: camerabaan blijft achter het hoofd buiten het volume tot de zit (vroeg min %.2f m, eind %.2f, achter=%s)" % [min_early, min_d, str(behind_ok)])
	# R2-086: tijdens de snelle beweging geen naamkaarten met lange lijnen; rustig beeld wel
	var hidden_seen := false
	t0 = Time.get_ticks_msec()
	while not arrival.awaiting_ready and Time.get_ticks_msec() - t0 < 9000:
		if not is_instance_valid(arrival):
			break
		if not arrival.awaiting_ready:
			var w2: float = clampf((arrival.t - Arrival.MOVE.x) / (Arrival.MOVE.y - Arrival.MOVE.x), 0.0, 1.0)
			if w2 > 0.45 and w2 < 0.9 and v.plates != null and not v.plates.visible:
				hidden_seen = true
		await process_frame
	_expect(hidden_seen, "R2-086: naamkaarten dimmen/verdwijnen tijdens de snelle intro-beweging")
	_expect(is_instance_valid(arrival) and arrival.awaiting_ready, "klaar-knop verschijnt")
	if not is_instance_valid(arrival):
		return
	_expect(v.plates == null or v.plates.visible, "na de beweging zijn de naamkaarten terug")
	# R2-084/085: camera staat op de eigen stoel (geen tegenshot); begroeting met zichtbare buur en naam in de knop
	await create_timer(1.0).timeout
	var at_seat: float = v.rig.transform.origin.distance_to(v.SEAT_CAM_POS)
	_expect(at_seat < 0.25, "R2-084: camera blijft op de eigen stoel (%.2f m)" % at_seat)
	_expect(d.welcomed_seat > 0 and d.welcomed_seat < v.seats.size(), "R2-088: één buur groet (stoel %d)" % d.welcomed_seat)
	var gname: String = scn.ctrl.seat_name(d.welcomed_seat) if d.welcomed_seat > 0 else ""
	_expect(arrival._nod_btn != null and arrival._nod_btn.text.contains(gname), "R2-088: knop noemt de afzender (%s)" % arrival._nod_btn.text)
	_expect(arrival._ready_btn != arrival._nod_btn and arrival._nod_btn.visible, "R2-088: knikken en delen zijn aparte knoppen")
	var greeter_in := false
	if d.welcomed_seat > 0:
		var b: Transform3D = v.base_transform()
		var q: Vector2 = arrival._ndc(b.origin, b.origin - b.basis.z, arrival._head_point(d.welcomed_seat), arrival._intro_fov())
		greeter_in = absf(q.x) <= 0.86 and absf(q.y) <= 0.84
	_expect(greeter_in, "R2-088: de groetende buur staat in het stoelbeeld")
	# R2-094 + R2-079: houding kiezen bij het welkom; camera blijft staan; inset toont het bovenlichaam
	_expect(arrival._posture_btns.size() == 3, "R2-094: drie pose-keuzes bij het welkom")
	arrival._choose_posture("recline")
	var own_a = v.seats[0]["actor"]
	_expect(own_a.get_posture() == "recline", "R2-094: gekozen houding staat op het eigen personage (%s)" % own_a.get_posture())
	_expect(Settings.posture == "recline", "R2-094: keuze bewaard in Settings")
	_expect(d.last_preview.get("reason", "") == "posture" and d.preview_active(), "R2-079: korte zijaanblik-inset bij houdingwissel")
	_expect(d.preview_inset != null and d.preview_inset.frame.visible, "R2-079: inset staat zichtbaar op een hoekje van het scherm")
	_expect(v.rig.transform.origin.distance_to(v.SEAT_CAM_POS) < 0.25, "R2-079: hoofdcamera blijft staan tijdens de inset")
	# R2-081: stemming wisselen geeft lichamelijke terugkoppeling + dezelfde optionele inset, los van de zitkeuze
	d.user_set_mood(1)
	_expect(d.last_preview.get("reason", "") == "mood", "R2-081: stemming gebruikt dezelfde optionele voorvertoning")
	await create_timer(1.2).timeout
	var hp_focused: float = float(own_a._p["hp"])
	_expect(hp_focused < -0.01, "R2-081: Focused zakt met de kin/het hoofd naar het bord (hp %.2f)" % hp_focused)
	d.user_set_mood(2)
	await create_timer(1.2).timeout
	var hp_conf: float = float(own_a._p["hp"])
	_expect(hp_conf > hp_focused + 0.03, "R2-081: Confident richt de kin op (hp %.2f > %.2f)" % [hp_conf, hp_focused])
	_expect(own_a.get_posture() == "recline", "R2-081: stemming verandert de zitkeuze niet")
	# R2-084: tegenshot alleen vrijwillig (portretweergave) en daarna weer terug
	arrival._toggle_portrait()
	await create_timer(0.95).timeout
	var port_d: float = v.rig.transform.origin.distance_to(v.SEAT_CAM_POS)
	_expect(port_d > 1.2 and v.own_body.full(), "R2-084: vrijwillige portretweergave toont de eigen stoel van de overkant (%.2f m)" % port_d)
	await create_timer(3.0).timeout
	_expect(v.rig.transform.origin.distance_to(v.SEAT_CAM_POS) < 0.25, "R2-084: daarna staat de camera weer op de stoel")
	# R2-080: gekozen houding fysiek behouden na call/check/fold (steunhand terug, romp blijft achterover)
	var supp: String = String(own_a._posture_live_cfg().get("support", "R"))
	own_a.gesture_bet(Vector3(0.17, 0.755, -0.27), Vector3(-0.03, 0.755, -0.4))
	for k in 220:
		await process_frame
	var lean_after: float = own_a._lean_back()
	_expect(lean_after >= 0.42, "R2-080: recline blijft na een call fysiek achterover (lean %.2f)" % lean_after)
	_expect(own_a.get_posture() == "recline" and own_a.rest_kind == "recline", "R2-080: zitbasis keert terug naar de gekozen rustpose")
	# R2-089: knop los van deal: knikken start niet de hand
	arrival.nod_back()
	await create_timer(0.3).timeout
	_expect(not got["hand"], "R2-088: terugknikken start het delen niet")
	# bevestigen -> eerste hand, houding blijft
	arrival._confirm()
	t0 = Time.get_ticks_msec()
	while not got["hand"] and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	_expect(got["hand"], "na bevestigen begint de hand")
	t0 = Time.get_ticks_msec()
	while not scn.hud.safe.visible and Time.get_ticks_msec() - t0 < 2500:
		await process_frame
	_expect(scn.hud.safe.visible, "R2-090: HUD verschijnt pas bij de eigen kaarten")
	_expect(not scn.hud._presence_open and not scn.hud.presence_panel.visible if scn.hud.presence_panel != null else true, "R2-090: optioneel paneel blijft dicht")
	_expect(own_a.get_posture() == "recline", "R2-094: eerste hand begint in de gekozen houding")
	# R2-073: folddoel dichterbij
	if scn.ctrl.hand != null and v.seats.size() > 2:
		var ft: Vector3 = d._fold_target(2)
		var cm: Vector3 = (v.seats[2]["card_pos"][0] + v.seats[2]["card_pos"][1]) * 0.5
		var cl: Vector3 = (v.seats[2]["root"] as Node3D).to_local(v.ship.to_global(cm))
		_expect(ft.z > cl.z + 0.05, "R2-073: folddoel ligt dichter bij de speler (%.3f > %.3f)" % [ft.z, cl.z])
	# R2-076: gefolde stoel is niet idle-geschikt en kijkt alleen klein mee
	d._folded[2] = true
	d._turn = -1
	v.seats[2]["actor"].set_folded(true)
	var fa = v.seats[2]["actor"]
	fa.gw_r = 0.0
	fa.gw_l = 0.0
	if fa.has_meta("emote"):
		fa.remove_meta("emote")
	_expect(not d.idle_eligible(2), "R2-076: gefolde speler doet geen grote idles")
	d._t = 100.0
	d._folded_next[2] = 0.0
	fa.look_free()
	d._tick_folded_glances()
	_expect(fa.gaze_target() != null and float(fa._gaze_body) <= 0.05, "R2-076: gefolde speler leeft klein mee met oog/hoofd (blik=%s, body=%.2f)" % [str(fa.gaze_target() != null), float(fa._gaze_body)])
	v.seats[2]["actor"].set_folded(false)
	d._folded[2] = false
	# R2-074: na een bet zakt de hand terug naar een duidelijke eindpose (onderarm rail, andere op schoot)
	var b3 = v.seats[3]["actor"]
	b3.gw_r = 0.0
	b3.gw_l = 0.0
	if b3.has_meta("emote"):
		b3.remove_meta("emote")
	b3._rest_next = 0.0
	d._t = 60.0
	b3._t = 60.0
	# WP3 (PKR-stille rust): na de aankomst staat de tafel in de stille modus en blijft de rust op de rail (geen
	# recline-wissel na een inzet). Deze oude check (R2-074) test die oude wissel apart: even de stille modus uit.
	d.set_quiet(false)
	var settled: bool = d._settle_after_bet(3)
	_expect(settled and b3.rest_kind == "recline" and b3._rest_next > b3._t + 5.0, "R2-074: na een bet duidelijke eindpose, geen lege kom-handen (rest %s)" % b3.rest_kind)
	d.set_quiet(true)
	# R2-077: showdown-freeze stopt nieuwe routines maar maakt een lopende slok niet af
	var drinker = null
	var drinker_seat := -1
	for i in range(1, v.seats.size()):
		var ai = v.seats[i]["actor"]
		if ai != null and ai.gesture_drink():
			drinker = ai
			drinker_seat = i
			break
	if drinker != null:
		var n_before: int = d._idle_started.size()
		d.begin_showdown_freeze("test")
		_expect(drinker._drinking and d._in_showdown_freeze(), "R2-077: lopende slok blijft lopen tijdens de freeze")
		for k in 12:
			d._t += 0.2
			d._tick_idles()
		var n_after: int = d._idle_started.size()
		_expect(n_after == n_before, "R2-077: geen nieuwe grote routine tijdens de freeze (%d -> %d)" % [n_before, n_after])
	else:
		_expect(false, "R2-077: kon geen slok starten om de freeze te testen")
	scn.process_mode = Node.PROCESS_MODE_DISABLED
	Arrival.force_confirm = false
	ArrivalHints.force_enabled = -1
	await create_timer(0.2).timeout
