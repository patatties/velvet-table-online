extends SceneTree
## Driver (headless) voor test_pkr_seats: altijd 8 fysieke stoelen rond de PKR-tafel (2-6 bezet).
## Controleert op de echte tafel-scene: 8 stoelen (bezette posities exact op Dims.slot_indices + lege stoelen op de
## overige slotthetas),zelfde stoelmesh/materialen, geen avatar/naamplaatje/fiches/bijzettafel in lege stoelen,
## geen dubbele posities en geen bijzettafel in een lege stoel.
## Gebruik: godot --headless --path . --script tests/drivers/pkr_seats_flow.gd -- --bots N
## Exitcode 0 = goed, 2 = fout, 3 = time-out.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")
const Dims = preload("res://game/table_dims.gd")

var _errors: Array = []
var _checks := 0
var _view
var _bots := 5

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var bi := a.find("--bots")
	if bi >= 0 and bi + 1 < a.size():
		_bots = clampi(int(a[bi + 1]), 1, 5)
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.arrive = false
	Session.start_stack = 1000
	Session.num_bots = _bots
	Session.rng_seed = 47
	Settings.turn_camera = 0
	Settings.cinematic = false
	create_timer(90.0).timeout.connect(func():
		print("PKRSEATS TIMEOUT")
		quit(3))
	root.size = Vector2i(1920, 1080)
	var scn = load("res://scenes/table.tscn").instantiate()
	root.add_child(scn)
	await create_timer(1.6).timeout
	_view = scn.view
	root.size = Vector2i(1920, 1080)
	await process_frame
	_test_seats()
	var ok := _errors.is_empty() and _checks > 0
	print("PKRSEATS %s bots=%d spelers=%d stoelen=%d controles=%d fouten=%d %s" % [
		"OK" if ok else "FOUT", _bots, _view.seats.size(), _view.seats.size() + _view.empty_chairs.size(), _checks, _errors.size(),
		"\n  ".join(_errors.slice(0, 16))])
	quit(0 if ok else 2)

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

func _dir_meshes(root: Node) -> Array:
	var out: Array = []
	for c in root.get_children():
		if c is MeshInstance3D:
			out.append(c)
	return out

func _mat_set(meshes: Array) -> Array:
	var out: Array = []
	for m in meshes:
		var mm: Material = (m as MeshInstance3D).material_override
		if not out.has(mm):
			out.append(mm)
	return out

func _mats_ok(meshes: Array, mats: Array) -> bool:
	for m in meshes:
		var mm: Material = (m as MeshInstance3D).material_override
		if not mats.has(mm):
			return false
	return true

func _test_seats() -> void:
	var v = _view
	var n: int = v.seats.size()
	_expect(n == _bots + 1, "spelers = bots + 1 (%d, verwacht %d)" % [n, _bots + 1])
	var all: Array = v.seat_slot_thetas()
	_expect(all.size() == 8, "8 fysieke slotthetas (%d)" % all.size())
	var slots: Array = Dims.slot_indices(n)
	_expect(slots.size() == n, "%d bezette slotindices" % n)
	var cm: Array = []
	var used := {}
	var positions: Array = []
	var chair_meshes := -1
	for i in n:
		var si: int = int(slots[i])
		used[si] = true
		var root: Node3D = v.seats[i]["root"]
		var th: float = v.seats[i]["theta"]
		_expect(absf(angle_difference(th, float(all[si]))) < 0.001, "bezette stoel %d op slot %d (zelfde hoek)" % [i, si])
		var place: Array = v._seat_place(float(all[si]))
		_expect(root.position.distance_to(place[0]) < 0.001, "bezette stoel %d positie onveranderd" % i)
		_expect(root.get_parent() == v.ship, "bezette stoel %d in ship" % i)
		_expect(root.get_node_or_null("Actor") != null, "bezette stoel %d heeft avatar" % i)
		var meshes := _dir_meshes(root)
		if cm.is_empty():
			cm = _mat_set(meshes)
			_expect(cm.size() == 2, "stoel heeft 2 materialen: groen kussen + houten frame (%d)" % cm.size())
		_expect(meshes.size() >= 12 and _mats_ok(meshes, cm), "bezette stoel %d: stoelmeshes met stoelmaterialen (%d)" % [i, meshes.size()])
		if chair_meshes < 0:
			chair_meshes = meshes.size()
		positions.append(root.position)
		_expect(_ellipse(root.position) > 1.20, "bezette stoel %d buiten de tafelrand (%.2f)" % [i, _ellipse(root.position)])
	# lege stoelen op de overige posities
	var empty: Array = v.empty_chairs
	_expect(empty.size() == 8 - n, "%d lege stoelen (verwacht %d)" % [empty.size(), 8 - n])
	var seen_empty := {}
	for e in empty:
		var k: int = int(e["slot"])
		_expect(not used.has(k), "lege stoel slot %d is onbezette positie" % k)
		_expect(not seen_empty.has(k), "lege stoel slot %d maar een keer" % k)
		seen_empty[k] = true
		_expect(absf(angle_difference(float(e["theta"]), float(all[k]))) < 0.001, "lege stoel slot %d op slotthetatas %d" % [k, k])
		var root: Node3D = e["root"]
		var place: Array = v._seat_place(float(all[k]))
		_expect(root is Node3D and root.position.distance_to(place[0]) < 0.001, "lege stoel slot %d op exacte slotpositie" % k)
		_expect(root.get_parent() == v.ship, "lege stoel slot %d in ship" % k)
		_expect(root.name == "EmptySeat%d" % k, "lege stoel slot %d heeft eigen naam" % k)
		var meshes := _dir_meshes(root)
		_expect(chair_meshes > 0 and meshes.size() == chair_meshes, "lege stoel slot %d: zelfde stoelmesh-aantal (%d vs %d)" % [k, meshes.size(), chair_meshes])
		_expect(meshes.size() > 0 and _mats_ok(meshes, cm), "lege stoel slot %d: zelfde kussen/houten frame-materiaal" % k)
		_expect(root.get_node_or_null("Actor") == null, "lege stoel slot %d: geen avatar" % k)
		_expect(root.get_node_or_null("SeatSide") == null, "lege stoel slot %d: geen bijzettafel/glas" % k)
		_expect(root.find_children("*", "Label3D", true, false).is_empty(), "lege stoel slot %d: geen naamplaatje/label" % k)
		var chips := 0
		for c in root.find_children("*", "", true, false):
			if c.get_script() != null and String((c.get_script() as Script).resource_path).ends_with("chip_stack.gd"):
				chips += 1
			if c.get_class() == "AvatarActor":
				chips += 100
		_expect(chips == 0, "lege stoel slot %d: geen fiches/personage" % k)
		positions.append(root.position)
		_expect(_ellipse(root.position) > 1.20, "lege stoel slot %d buiten de tafelrand (%.2f)" % [k, _ellipse(root.position)])
	# samen precies de 8 posities, geen dubbele
	var all_slots := {}
	for k in Dims.SEAT_SLOTS:
		all_slots[k] = used.has(k) or seen_empty.has(k)
	for k in Dims.SEAT_SLOTS:
		_expect(all_slots[k], "fysieke stoelpositie %d bestaat (bezet of leeg)" % k)
	_expect(used.size() + seen_empty.size() == 8, "8 stoelen = %d bezet + %d leeg" % [used.size(), seen_empty.size()])
	_expect(positions.size() == 8, "8 fysieke stoelposities (%d)" % positions.size())
	for a in positions.size():
		for b in range(a + 1, positions.size()):
			var d: float = (positions[a] as Vector3).distance_to(positions[b])
			_expect(d > 0.45, "stoelen %d en %d uit elkaar (%.2f m)" % [a, b, d])
	# bijzettafels van bezette stoelen niet in een lege stoel
	for i in n:
		var root: Node3D = v.seats[i]["root"]
		var side := root.get_node_or_null("SeatSide") as Node3D
		if side == null:
			continue
		var sp: Vector3 = root.transform * side.position
		for e in empty:
			var ep: Vector3 = (e["root"] as Node3D).position
			var d2: float = Vector2(sp.x - ep.x, sp.z - ep.z).length()
			_expect(d2 >= 0.48, "bijzettafel stoel %d vrij van lege stoel slot %d (%.2f m)" % [i, int(e["slot"]), d2])

func _ellipse(p: Vector3) -> float:
	return sqrt(pow(p.x / (Dims.A + Dims.RAIL_R), 2.0) + pow(p.z / (Dims.B + Dims.RAIL_R), 2.0))
