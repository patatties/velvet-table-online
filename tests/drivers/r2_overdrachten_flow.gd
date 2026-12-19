extends SceneTree
## Driver (test_r2_overdrachten, headless): de tafel-integratie van de overdrachten.
## R2-070 eigen inzet vertrekt met een korte duw-impuls van de eigen stapel (stoel- en bovenaanzicht);
## R2-078 gezicht van de winnaar in beeld bij de uitslag (runout-close-up + aandacht naar de winnaar);
## R2-079 preview-inset wordt niet door de tafelcamera overschreven en snijdt niet door de eigen stoel;
## R2-082 eigen kaarten liggen niet open voor andere kijkers.

const Session = preload("res://game/session.gd")
const Settings = preload("res://game/settings.gd")
const GameLog = preload("res://game/game_log.gd")
const Dims = preload("res://game/table_dims.gd")

var _errors: Array = []
var _checks := 0

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	Session.num_bots = 5
	Session.rng_seed = 77
	Settings.cinematic = false
	Settings.mood = 0
	Settings.posture = ""
	create_timer(90.0).timeout.connect(func():
		print("OVERDRACHTEN TIMEOUT")
		quit(3))
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	root.size = Vector2i(1920, 1080)
	await create_timer(2.0).timeout
	var view = scn.view
	var d = view.director
	# wacht tot de eerste hand gedeeld is (eigen kaarten liggen)
	var t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000 and (view.seats[0]["cards"].size() < 2 or view.seats[1]["cards"].size() < 2):
		await process_frame
	# eigen kaarten zijn na het optillen open; geef de dealtween even de tijd
	var t_open = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_open < 2500 and view.seats[0]["cards"].size() >= 2 and not view.seats[0]["cards"].all(func(c): return c.is_open()):
		await process_frame
	_check_privacy(view)
	_check_inset(view, d)
	_check_close_frame(view)
	_check_focus_winner(view)
	for ov in [false, true]:
		view.set_camera(ov, true)
		for k in 20:
			await process_frame
		await _check_own_push(view, "bovenaanzicht" if ov else "stoelcamera")
	scn.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := _errors.is_empty() and _checks > 0
	print("OVERDRACHTEN %s controles=%d fouten=%d %s" % ["OK" if ok else "FOUT", _checks, _errors.size(), "\n  ".join(_errors.slice(0, 16))])
	quit(0 if ok else 2)

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

# ------------------------------------------------------------------ R2-082 privékaarten

func _check_privacy(view) -> void:
	var n: int = view.seats.size()
	_expect(n >= 4, "tafel heeft meerdere kijkers (%d stoelen)" % n)
	for i in n:
		var cards: Array = view.seats[i]["cards"]
		_expect(cards.size() >= 2, "stoel %d heeft twee kaarten gedeeld" % i)
		for c in cards:
			# PKR-stand: ook eigen kaarten liggen dicht op het vilt; alleen de eigenaar mag ze via peek bekijken.
			_expect(not c.is_open(), "kaart van stoel %d ligt dicht (voorkant naar beneden) voor de eigen kijker" % i)
	_expect(view._is_human_cards(0) and not view._is_human_cards(1) and not view._is_human_cards(n - 1),
		"alleen stoel 0 wordt als eigenaar/humaan behandeld")
	_expect(view._hands_open.is_empty(), "geen handen opengelegd vóór de showdown")
	for i in range(1, n):
		_expect(not view.seats[i].has("shown"), "stoel %d niet als getoond gemarkeerd vóór de showdown" % i)
	print("  privacy: %d stoelen, eigen kaarten open, %d overige handen dicht" % [n, n - 1])

# ------------------------------------------------------------------ R2-079 preview-inset

func _check_inset(view, d) -> void:
	var before_rig: Transform3D = view.rig.transform
	d._show_own_preview("posture", "social")
	var inset = d.preview_inset
	_expect(inset != null and is_instance_valid(inset), "preview-inset aangemaakt")
	if inset == null or not is_instance_valid(inset):
		return
	_expect(inset.frame != null and inset.frame.visible and inset.active, "inset staat zichtbaar en actief")
	var cam_tf: Transform3D = inset.cam.global_transform
	var seat: Node3D = view.seats[0]["root"]
	var lp: Vector3 = seat.global_transform.affine_inverse() * inset.cam.global_position
	var target_l: Vector3 = Vector3(0.0, 1.00, 0.02)
	# eigen stoel: rugleuning lokaal rond (0, 0.48..1.11, 0.31..0.41), armleuningen x +-0.29, z ~0.15
	var inside_chair: bool = absf(lp.x) <= 0.30 and lp.y >= 0.40 and lp.y <= 1.20 and lp.z >= -0.26 and lp.z <= 0.45
	_expect(not inside_chair, "insetcamera staat niet in de eigen stoel (lokaal %s)" % str(lp))
	var blocked := false
	for k in range(1, 20):
		var p: Vector3 = lp.lerp(target_l, float(k) / 20.0)
		if absf(p.x) <= 0.285 and p.y >= 0.46 and p.y <= 1.15 and p.z >= 0.30 and p.z <= 0.42:
			blocked = true
	_expect(not blocked, "zichlijn van de insetcamera naar het eigen bovenlichaam snijdt niet door de rugleuning")
	var min_other := 9.0
	for i in range(1, view.seats.size()):
		min_other = minf(min_other, inset.cam.global_position.distance_to((view.seats[i]["root"] as Node3D).global_position))
	_expect(min_other >= 0.40, "insetcamera blijft vrij van de andere stoelen (min %.2f m)" % min_other)
	# de tafelcamera raakt de inset niet aan: insetcamera blijft staan, hoofdcamera blijft op de eigen stoel
	for k in 12:
		view._process(1.0 / 60.0)
	await process_frame
	_expect(inset.cam.global_transform.origin.distance_to(cam_tf.origin) < 0.001, "preview-inset wordt niet door de tafelcamera overschreven")
	_expect(view.rig.transform.origin.distance_to(before_rig.origin) < 0.001, "hoofdcamera blijft staan tijdens de inset")
	_expect(view.rig.transform.origin.distance_to(view.SEAT_CAM_POS) < 0.35, "hoofdcamera staat op de eigen stoel")
	print("  inset: lokaal cam=%s, min afstand andere stoel %.2f m, inset cam onveranderd=%s" % [str(lp.snapped(Vector3.ONE * 0.001)), min_other, str(inset.cam.global_transform.origin.distance_to(cam_tf.origin) < 0.001)])

# ------------------------------------------------------------------ R2-078 winnaar in kader

func _ndc(tf_cam: Transform3D, p: Vector3, vs: Vector2, fov: float) -> Vector2:
	var q: Vector3 = tf_cam.affine_inverse() * p
	if q.z >= -0.05:
		return Vector2(9.0, 9.0)
	var tv := tan(deg_to_rad(fov) * 0.5)
	var aspect: float = vs.x / maxf(vs.y, 1.0)
	return Vector2(q.x / (-q.z * tv * aspect), q.y / (-q.z * tv))

func _check_close_frame(view) -> void:
	view.set_camera(true, true)
	for k in 10:
		view._process(1.0 / 60.0)
	var vs: Vector2 = root.get_visible_rect().size
	var fov: float = view.cam_fov()
	var winners: Array = [2]
	# beginstand van de runout-close-up (bord + open handen), daarna met het gezicht van de winnaar erbij
	view._start_close({2: true, 3: true})
	var base_pts: Array = view._close_pts.duplicate()
	var extra: Array = view.winner_frame_points(winners)
	_expect(extra.size() == 4, "kruin/hoofd van de winnaar levert vier kadreringspunten")
	view._close_pts.append_array(extra)
	view._close = 1.0
	view._close_push = 1.0
	view._close_for = Vector2.ZERO
	var cam_tf: Transform3D = view._close_pose(Transform3D.IDENTITY, 0.0)
	var s: float = view._board_scale()
	var half := Dims.CARD_SIZE * 0.5 * s
	var min_w := 9999.0
	var board_ok := true
	for idx in 5:
		var c: Vector3 = view._board_dest(idx)
		for sx in [-1.0, 0.0, 1.0]:
			for sz in [-1.0, 1.0]:
				var p: Vector3 = c + Vector3(sx * half.x, 0.0, sz * half.y)
				var q := _ndc(cam_tf, p, vs, fov)
				if absf(q.x) > 0.96 or q.y > 0.72 or q.y < -0.60:
					board_ok = false
		var w: float = _ndc(cam_tf, c + Vector3(-half.x, 0, 0), vs, fov).distance_to(_ndc(cam_tf, c + Vector3(half.x, 0, 0), vs, fov)) * vs.x * 0.5
		min_w = minf(min_w, w)
	print("  close: cam=%s pts=%d bordkaart smalste %.0f px (fov %.1f)" % [str(cam_tf.origin), view._close_pts.size(), min_w, fov])
	_expect(board_ok, "R2-078: alle vijf bordkaarten blijven binnen de veilige zone bij de winnaarskadrering")
	_expect(min_w >= 55.0, "R2-078: bordkaarten blijven leesbaar (smalste %.0f px)" % min_w)
	var head_p: Vector3 = (view.seats[2]["root"] as Node3D).transform * Vector3(0, 1.30, 0.05)
	var hq := _ndc(cam_tf, head_p, vs, fov)
	_expect(absf(hq.x) <= 0.94 and hq.y <= 0.74 and hq.y >= -0.50, "R2-078: gezicht van de winnaar valt in kader bij de uitslag (%.2f, %.2f)" % [hq.x, hq.y])
	# de close-up zonder winnaarspunt is krapper: bewijs dat de toevoeging echt iets doet
	view._close_pts = base_pts
	view._close_for = Vector2.ZERO
	var cam_old: Transform3D = view._close_pose(Transform3D.IDENTITY, 0.0)
	var hq_old := _ndc(cam_old, head_p, vs, fov)
	_expect(cam_old.origin.distance_to(cam_tf.origin) > 0.02 or hq_old.y > hq.y + 0.02,
		"R2-078: zonder winnaarspunt valt het gezicht hoger/buiten (oud y %.2f vs nieuw %.2f)" % [hq_old.y, hq.y])
	view._close_to = false
	view._close = 0.0
	view._close_pts = []
	view.set_camera(false, true)

func _check_focus_winner(view) -> void:
	var res := {"payouts": [0, 0, 300, 0, 0, 0], "refunds": [0, 0, 0, 0, 0, 0],
		"pots": [{"amount": 300, "winners": [2]}], "showdown": true}
	view._on_hand_finished(res)
	_expect(view._focus_seat == 2, "R2-078: camerablik gaat bij de uitslag naar de winnaar (stoel %d)" % view._focus_seat)
	var tgt: Vector3 = view.attn_target(2, 1.0)
	var own: Vector3 = view.attn_target(0, 1.0)
	_expect(own.length() <= 0.001, "R2-078: eigen first-person winst houdt de camera recht vooruit")
	_expect(tgt.length() > 0.0 or Settings.turn_camera == 0, "R2-078: aandacht volgt de winnaar (doel %s)" % str(tgt))

# ------------------------------------------------------------------ R2-070 eigen inzet-duw

func _check_own_push(view, what: String) -> void:
	var d: Dictionary = view.seats[0]
	var stack: Vector3 = d["stack_pos"]
	var target: Vector3 = d["bet_pos"]
	# zet de eigen inzet terug op de inzetplek en nul, zodat de duw opnieuw vanaf de eigen stapel begint
	d["bet_want"] = 0
	d["bet"].set_amount(0)
	d["bet"].position = target
	view.ctrl.disp_bet[0] = 10
	view._on_action(0, {"t": "call", "amount": 10, "seat": 0})
	var p0: Vector3 = d["bet"].position
	_expect(p0.distance_to(stack) < 0.01, "%s: R2-070 eigen inzet start op de eigen stapel (geen teleport)" % what)
	var total: float = stack.distance_to(target)
	var pts: Array = []
	var t_start := Time.get_ticks_msec()
	var last := p0
	var max_jump := 0.0
	var mono := true
	var prev_from_stack := 0.0
	while Time.get_ticks_msec() - t_start < 1000:
		await process_frame
		var p: Vector3 = d["bet"].position
		var el: float = float(Time.get_ticks_msec() - t_start) / 1000.0
		var from_stack: float = p.distance_to(stack)
		if from_stack < prev_from_stack - 0.003:
			mono = false
		prev_from_stack = from_stack
		max_jump = maxf(max_jump, p.distance_to(last))
		last = p
		pts.append([el, from_stack])
		if p.distance_to(target) < 0.006:
			break
	var dur: float = pts[pts.size() - 1][0] if not pts.is_empty() else 0.0
	var reached: bool = last.distance_to(target) < 0.01
	var frac_early := -1.0
	for e in pts:
		var el: float = e[0]
		if el >= 0.035 and el <= 0.075:
			frac_early = float(e[1]) / maxf(total, 0.001)
			break
	_expect(reached, "%s: R2-070 eigen inzet landt op de inzetplek" % what)
	_expect(mono, "%s: R2-070 eigen inzet beweegt in één richting van stapel naar plek" % what)
	_expect(max_jump <= 0.09, "%s: R2-070 geen sprong per beeld (max %.3f m)" % [what, max_jump])
	_expect(pts.size() >= 6 and dur >= 0.28 and dur <= 0.70, "%s: R2-070 eigen inzet duwt kort en rolt dan uit (%.2f s, %d metingen)" % [what, dur, pts.size()])
	_expect(frac_early >= 0.0 and frac_early <= 0.12, "%s: R2-070 eerste centimeters langzaam op gang (%.1f%% na %.0f ms)" % [what, frac_early * 100.0, 50.0])
	print("  eigen inzet (%s): total %.2f s, %d samples, max sprong %.3f m, eerste 50 ms %.1f%% van de afstand" % [what, dur, pts.size(), max_jump, frac_early * 100.0])
	# laat de fiches even Tot rust komen voor de volgende meting
	await create_timer(0.3).timeout
