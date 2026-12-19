extends SceneTree
## Driver (headless) voor WP3 op de echte tafel: 10 s stille rust met alle stoelen (geen idles, friemels of trucs),
## ademen/knipperen per speler, rusthouding stabiel, en de contactlaag per beeld voor elke speler.
## Exitcode 0 = OK, 2 = fout.

const Session = preload("res://game/session.gd")
const Dims = preload("res://game/table_dims.gd")
const Actor = preload("res://game/avatar/avatar_actor.gd")

var _errors: Array = []
var _checks := 0

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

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
	print("PKRMOTION %s stoelen=%d beelden=%d idles=%d friemels=%d emotes=%d contact=%s" % [
		"OK" if _errors.is_empty() else "FOUT", n, frames, d._idle_started.size() - idle0, fidget_frames, meta_frames, detail])
	if not _errors.is_empty():
		for e in _errors.slice(0, 12):
			print("  " + e)
	quit(0 if _errors.is_empty() else 2)
