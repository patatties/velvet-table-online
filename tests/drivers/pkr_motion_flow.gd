extends SceneTree
## Driver (headless) voor WP3 op de echte tafel: 10 s stille rust met alle stoelen (geen idles, friemels of trucs),
## ademen/knipperen per speler, rusthouding stabiel, en de contactlaag per beeld voor elke speler.
## Exitcode 0 = OK, 2 = fout.

const Session = preload("res://game/session.gd")
const Dims = preload("res://game/table_dims.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")
const ContactSolver = preload("res://game/avatar/contact_solver.gd")

var _errors: Array = []
var _checks := 0

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

## 8-stoelgeometrie op de echte tafel: gelijke boogafstand, koorde, laterale buurafstand t.o.v. NEIGH_X.
func _test_8seats(view) -> void:
	var bad0 := _errors.size()
	var thetas: Array = view.seat_slot_thetas()
	_expect(thetas.size() == Dims.SEAT_SLOTS, "8 fysieke stoelposities (%d)" % thetas.size())
	var cum: PackedFloat32Array = view._seat_arc()
	var arc: float = float(cum[cum.size() - 1]) / float(Dims.SEAT_SLOTS)
	_expect(arc >= 0.70 and arc <= 0.78, "8 stoelen op gelijke boogafstand (%.3f m per stoel, ±0,72)" % arc)
	var places: Array = []
	for th in thetas:
		places.append(view._seat_place(float(th)))
	var south: Vector3 = places[0][0]
	var north: Vector3 = places[4][0]
	_expect(south.z > 0.7 and absf(south.x) < 0.05, "slot 0 is zuid (%.2f, %.2f)" % [south.x, south.z])
	_expect(north.z < -0.7 and absf(north.x) < 0.05, "slot 4 is noord (%.2f, %.2f)" % [north.x, north.z])
	# symmetrie om de noord-zuidas (1<->7, 2<->6, 3<->5)
	for k in [1, 2, 3]:
		var a: Vector3 = places[k][0]
		var b: Vector3 = places[8 - k][0]
		_expect(absf(a.x + b.x) < 0.002 and absf(a.z - b.z) < 0.002, "slot %d en %d symmetrisch (%.3f/%.3f, %.3f/%.3f)" % [k, 8 - k, a.x, b.x, a.z, b.z])
	# bezette posities per spelersaantal: geldig, uniek, eigen stoel 0
	for n in range(2, 7):
		var idx: Array = Dims.slot_indices(n)
		var uniq := {}
		for s in idx:
			uniq[int(s)] = true
			_expect(int(s) >= 0 and int(s) < Dims.SEAT_SLOTS, "%d spelers: slot %d binnen 0..7" % [n, int(s)])
		_expect(idx.size() == n and int(idx[0]) == 0 and uniq.size() == n, "%d spelers: %d unieke slots met eigen stoel 0 (%s)" % [n, n, str(idx)])
	# naaste buur: koorde en laterale afstand in de stoelruimte van de eigen stoel
	var min_chord := 9.0
	var min_lat := 9.0
	for k in Dims.SEAT_SLOTS:
		var p0: Vector3 = places[k][0]
		var yaw: float = float(places[k][1])
		var p1: Vector3 = places[(k + 1) % Dims.SEAT_SLOTS][0]
		var delta: Vector3 = p1 - p0
		min_chord = minf(min_chord, Vector2(delta.x, delta.z).length())
		var right := Vector3(cos(yaw), 0.0, -sin(yaw))
		min_lat = minf(min_lat, absf(delta.dot(right)))
	_expect(min_chord >= 0.66 and min_chord <= 0.78, "buurkoorde 0,66-0,78 m (kleinste %.3f m)" % min_chord)
	_expect(min_lat >= 0.60, "buur lateraal >= 0,60 m (kleinste %.3f m)" % min_lat)
	# NEIGH_X laat van de eigen armgrens tot het buurmidden minstens een schouder + bovenarm over
	var shoulder_arm: float = 0.17 + ContactSolver.UPPER_R
	var gap: float = min_lat - ContactSolver.NEIGH_X
	_expect(gap >= shoulder_arm - 0.012, "NEIGH_X %.2f m: %.3f m tot buurmidden (schouder+arm %.3f m)" % [ContactSolver.NEIGH_X, gap, shoulder_arm])
	_expect(ContactSolver.NEIGH_X > ContactSolver.HAND_LIM and ContactSolver.NEIGH_X <= 0.50, "NEIGH_X %.2f m tussen handclamp %.2f en 0,50" % [ContactSolver.NEIGH_X, ContactSolver.HAND_LIM])
	print("8stoel %s slots=%d arc=%.3fm chord_min=%.3fm lat_min=%.3fm gap_neigh=%.3fm" % ["OK" if _errors.size() == bad0 else "FOUT", thetas.size(), arc, min_chord, min_lat, gap])

func _initialize() -> void:
	Session.rng_seed = 12
	Session.num_bots = 5
	Session.start_stack = 1000
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.autoplay = 0
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await process_frame
	var view = scn.view
	var d = view.director
	# stille rust aan (in de testmodus is er geen aankomst die dit al doet)
	d.set_quiet(true)
	await create_timer(3.2).timeout          # deal/peek/bord even laten landen
	var n: int = view.seats.size()
	var ids: Array = []
	var blink0: Array = []
	var sh_min: Array = []
	var sh_max: Array = []
	var rest0: Array = []
	var contact_max := {}
	var fidget_frames := 0
	var meta_frames := 0
	var idle0: int = d._idle_started.size()
	var seen_blink := 0
	for i in n:
		var a = view.seats[i].get("actor")
		ids.append(a)
		blink0.append(a._blink_count if a != null else 0)
		sh_min.append(9.0)
		sh_max.append(-9.0)
		rest0.append(a.rest_kind if a != null else "")
	# 10 s meten (600 beelden op 60 Hz)
	var frames := 0
	var t_end := Time.get_ticks_msec() + 10000
	while Time.get_ticks_msec() < t_end:
		await process_frame
		frames += 1
		for i in n:
			var a = ids[i]
			if a == null or not view.seats[i]["avatar"].visible:
				continue
			for k in a.contact.last:
				contact_max[k] = maxf(float(contact_max.get(k, 0.0)), float(a.contact.last[k]))
			if a.mocap != null and String(a.mocap.current()["fidget"]) != "":
				fidget_frames += 1
			if a.has_meta("social"):
				meta_frames += 1
			var y: float = a.rig.bone("RightUpperArm").position.y
			sh_min[i] = minf(sh_min[i], y)
			sh_max[i] = maxf(sh_max[i], y)
	for i in n:
		var a = ids[i]
		if a == null:
			continue
		_expect(a.is_quiet(), "stoel %d staat in de stille rust" % i)
		_expect(a.rest_kind == rest0[i], "stoel %d houdt dezelfde rusthouding (%s -> %s)" % [i, rest0[i], a.rest_kind])
		if a._blink_count > int(blink0[i]):
			seen_blink += 1
		var amp: float = float(sh_max[i]) - float(sh_min[i])
		_expect(amp > 0.0002 and amp < 0.03, "stoel %d ademt rustig (schouder %.4f m)" % [i, amp])
	_expect(seen_blink >= n - 1, "spelers knipperen (%d van %d stoelen)" % [seen_blink, n])
	_expect(d._idle_started.size() == idle0, "geen enkele random idle in 10 s (%d -> %d)" % [idle0, d._idle_started.size()])
	_expect(fidget_frames == 0, "geen mocap-friemel in 10 s (0 frames, was %d)" % fidget_frames)
	_expect(meta_frames == 0, "geen truc/emote vanzelf in 10 s (was %d)" % meta_frames)
	var contact_bad := 0
	var detail := ""
	for k in contact_max:
		detail += "%s=%.1fmm " % [k, float(contact_max[k]) * 1000.0]
		if float(contact_max[k]) > 0.003:
			contact_bad += 1
	_expect(contact_bad == 0, "contactlaag vrij op alle stoelen (%s)" % detail)
	_expect(n >= 2 and n <= 6, "bezetting %d stoelen binnen 2-6 spelers" % n)
	_test_8seats(view)
	print("PKRMOTION %s stoelen=%d beelden=%d idles=%d friemels=%d emotes=%d contact=%s" % [
		"OK" if _errors.is_empty() else "FOUT", n, frames, d._idle_started.size() - idle0, fidget_frames, meta_frames, detail])
	if not _errors.is_empty():
		for e in _errors.slice(0, 12):
			print("  " + e)
	quit(0 if _errors.is_empty() else 2)
