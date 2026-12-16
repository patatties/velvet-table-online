extends SceneTree
## Driver (door test_cinematic gestart, headless): het kader van het all-in-shot in de echte scène. Voor 2 t/m 6 spelers,
## elke stoel, 1920x1080 en 3440x1440: hoe groot staat het grootste andere hoofd in beeld naast dat van de speler om wie
## het gaat, en valt er een hand van een ander achter naam en bedrag? Opties na --: --tabel (alle regels),
## --meet (alleen meten, geen fouten). Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")

const HEAD := 0.125            # straal van een hoofd met haar (m)
const MAX_SHARE := 1.0         # een ander hoofd is op geen enkel moment groter in beeld dan dat van de speler ...
const MAX_MEAN := 0.25         # ... en over alle stoelen is het ergste moment gemiddeld hooguit dit deel (was 0,67)

var _errors: Array = []
var _rows: Array = []
var _crop: Array = []          # per shot: deel van de tijd dat de kruin boven het beeld uitsteekt

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Engine.max_fps = 0
	var a := OS.get_cmdline_user_args()
	create_timer(400.0).timeout.connect(func(): quit(3))
	for bots in range(1, 6):
		Session.num_bots = bots
		Session.rng_seed = 40 + bots
		var scn = load("res://scenes/table.tscn").instantiate()
		root.add_child(scn)
		await create_timer(0.5).timeout
		var v = scn.view
		for sz in [Vector2i(1920, 1080), Vector2i(3440, 1440)]:
			root.size = sz
			for seat in range(1, bots + 1):
				await _shot(v, seat, bots + 1, sz)
		scn.queue_free()
		await process_frame
	var worst := 0.0
	var sum := 0.0
	for r in _rows:
		worst = maxf(worst, r[4])
		sum += r[4]
		if a.find("--tabel") >= 0:
			print("KADER %d spelers stoel %d %dx%d: hoofd %.1f%% van het beeld, grootste buurhoofd %.1f%% (verhouding %.2f), hoofdhoogte %.0f%%, hand achter de tekst %.0f%% van de tijd" % [r[0], r[1], r[2].x, r[2].y, r[3] * 100.0, r[5] * 100.0, r[4], r[6] * 100.0, r[7] * 100.0])
		if r[4] > MAX_SHARE:
			_errors.append("%d spelers, stoel %d, %s: een buurhoofd is %.2f keer zo groot in beeld" % [r[0], r[1], r[2], r[4]])
		if r[7] > 0.25:
			_errors.append("%d spelers, stoel %d, %s: hand van een ander achter de tekst" % [r[0], r[1], r[2]])
		if r[6] < 0.3 or r[6] > 0.75:
			_errors.append("%d spelers, stoel %d, %s: hoofd vult %.2f van de hoogte" % [r[0], r[1], r[2], r[6]])
	if sum / maxi(_rows.size(), 1) > MAX_MEAN:
		_errors.append("gemiddeld staat het grootste buurhoofd op %.2f" % (sum / _rows.size()))
	if a.find("--meet") >= 0:
		_errors.clear()
	var cropped := 0.0
	for c in _crop:
		cropped += c / _crop.size()
	print("KADER kruin buiten beeld: %.0f%% van de tijd, ergste shot %.0f%%" % [cropped * 100.0, _crop.max() * 100.0])
	print("KADER %s shots=%d ergste=%.2f gemiddeld=%.2f fouten=%d %s" % ["OK" if _errors.is_empty() and _rows.size() == 30 else "FOUT", _rows.size(), worst, sum / maxi(_rows.size(), 1), _errors.size(), "\n  ".join(_errors.slice(0, 15))])
	quit(0 if _errors.is_empty() and _rows.size() == 30 else 2)

## Zichtbaar vlak van een hoofd als deel van het beeld.
func _share(cam: Camera3D, p: Vector3, sz: Vector2) -> float:
	var q := cam.global_transform.affine_inverse() * p
	if q.z > -0.05:
		return 0.0
	var r := HEAD / -q.z / tan(deg_to_rad(cam.fov) * 0.5) * sz.y * 0.5
	var c := cam.unproject_position(p)
	var n := 0
	for k in 400:
		var s := Vector2((k % 20) - 9.5, (k / 20) - 9.5) / 10.0
		if s.length() <= 1.0 and Rect2(Vector2.ZERO, sz).has_point(c + s * r):
			n += 1
	return n / 400.0 * 4.0 * r * r / (sz.x * sz.y)

func _shot(v, seat: int, n: int, res: Vector2i) -> void:
	var cin = v.cinema
	cin._last_end_ms = -1000000
	v.director.on_action(seat, {"t": "allin", "seat": seat, "amount": 990, "to": 990})
	cin.request_allin(seat)
	if not cin.active:
		_errors.append("geen shot voor stoel %d" % seat)
		return
	var own := 0.0
	var other := 0.0
	var ratio := 0.0
	var high := 0.0
	var hands := 0
	var count := 0
	var crop := 0
	while cin.active and not cin.returning and cin._shot_t < 3.0:
		await process_frame
		if cin._shot_t < 1.0:
			continue
		var sz: Vector2 = v.get_viewport().get_visible_rect().size
		var cam: Camera3D = v.camera
		var me := _share(cam, v.director.actor(seat).rig.bone("Head").global_position, sz)
		var most := 0.0
		var rigs: Array = [v.dealer.actor]
		for i in range(1, v.seats.size()):
			if i != seat:
				rigs.append(v.director.actor(i))
		var box := Rect2()
		if cin._cap != null:
			box = cin._cap._box.get_global_rect()
		var hit := false
		for a in rigs:
			most = maxf(most, _share(cam, a.rig.bone("Head").global_position, sz))
			for b in ["RightHand", "LeftHand"]:
				var h = a.rig.bone(b)
				if h != null and not cam.is_position_behind(h.global_position) and box.has_point(cam.unproject_position(h.global_position)):
					hit = true
		count += 1
		if cam.unproject_position(v.director.actor(seat).rig.bone("Head").global_position + Vector3(0, 0.17, 0)).y < 0.0:
			crop += 1
		own += me
		other += most
		ratio = maxf(ratio, most / maxf(me, 1e-5))
		hands += 1 if hit else 0
		var d: float = (cam.global_transform.affine_inverse() * (v.director.actor(seat).rig.bone("Head").global_position as Vector3)).z
		high += 2.0 * HEAD / absf(d) / tan(deg_to_rad(cam.fov) * 0.5) * 0.5
	count = maxi(count, 1)
	_crop.append(float(crop) / count)
	_rows.append([n, seat, res, own / count, ratio, other / count, high / count, float(hands) / count])
	cin.abort(true)
	while cin.active:
		await process_frame
