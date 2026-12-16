extends SceneTree
## Driver (door test_allin gestart, headless): de eigen inzet, ook een zo groot mogelijke all-in, staat nooit voor het
## bord en nooit in andermans fiches of kaarten. Voor 2 t/m 6 spelers, 1080p en ultrawide, stoelcamera en bovenaanzicht.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Dims = preload("res://game/table_dims.gd")

var _errors: Array = []
var _checks := 0

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	create_timer(80.0).timeout.connect(func(): quit(3))
	for bots in range(1, 6):
		Session.num_bots = bots
		Session.rng_seed = 60 + bots
		var scn = load("res://scenes/table.tscn").instantiate()
		root.add_child(scn)
		await create_timer(0.4).timeout
		_space(scn.view, bots + 1)
		for sz in [Vector2i(1920, 1080), Vector2i(3440, 1440)]:
			root.size = sz
			await process_frame
			for ov in [false, true]:
				scn.view.set_camera(ov, true)
				scn.view._focus_seat = 0
				for k in 90:
					scn.view._process(1.0 / 60.0)
				if not ov:
					_stack(scn, "%d spelers %s" % [bots + 1, sz])
				_screen(scn.view, "%d spelers %s %s" % [bots + 1, sz, "overzicht" if ov else "stoel"])
		if bots == 5:
			await _banner(scn)
		scn.process_mode = Node.PROCESS_MODE_DISABLED
	print("PLEK %s controles=%d fouten=%d %s" % ["OK" if _errors.is_empty() and _checks > 0 else "FOUT", _checks, _errors.size(), "\n  ".join(_errors.slice(0, 12))])
	quit(0 if _errors.is_empty() and _checks > 0 else 2)

## Hoekpunten van de grootste stapel op de eigen inzetplek (schip-ruimte).
func _pile(view) -> Array:
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for e in ChipStack.layout(5000000):
		var p: Vector3 = e[1].origin
		lo = lo.min(p - Vector3(Dims.CHIP_R, 0, Dims.CHIP_R))
		hi = hi.max(p + Vector3(Dims.CHIP_R, Dims.CHIP_H, Dims.CHIP_R))
	var at: Vector3 = view.seats[0]["bet_pos"]
	var out: Array = []
	for x in [lo.x, hi.x]:
		for y in [0.0, hi.y]:
			for z in [lo.z, hi.z]:
				out.append(at + Vector3(x, y, z))
	return out

func _hull(view, pts: Array) -> PackedVector2Array:
	var s := PackedVector2Array()
	for p in pts:
		s.append(view.camera.unproject_position(view.ship.to_global(p)))
	return Geometry2D.convex_hull(s)

func _screen(view, what: String) -> void:
	var pile := _hull(view, _pile(view))
	for idx in 5:
		var c: Vector3 = view._board_dest(idx)
		var s: float = view._board_scale()
		var h := Dims.CARD_SIZE * 0.5 * s
		var quad: Array = []
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				quad.append(c + Vector3(sx * h.x, 0, sz * h.y))
		_checks += 1
		if not Geometry2D.intersect_polygons(pile, _hull(view, quad)).is_empty():
			_errors.append("%s: eigen inzet voor bordkaart %d" % [what, idx + 1])
	var r := root.get_visible_rect()
	for p in pile:
		_checks += 1
		if not r.grow(-4.0).has_point(p):
			_errors.append("%s: eigen inzet valt buiten beeld %s" % [what, p])
			break

## Bovenaanzicht: de uitslag valt over niemands hoofd, hij en de potbalk zijn nooit samen te lezen, en het eigen plaatje
## staat naast het eigen kaartpaneel. Begint er een shot, dan gaat de banner naar boven (onderin liggen dan de kaarten).
func _banner(scn) -> void:
	var view = scn.view
	var hud = scn.hud
	view.set_camera(true, true)
	for k in 20:
		await process_frame
	hud.show_banner("Split pot", "Yara and Kenji get 110 each", 0.6)
	var seen := false
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2600:
		await process_frame
		_checks += 1
		var a: float = hud.banner.modulate.a if hud.banner.visible else 0.0
		if a > 0.02 and hud.pot_panel.modulate.a > 0.02:
			_errors.append("banner (%.2f) en potbalk (%.2f) door elkaar" % [a, hud.pot_panel.modulate.a])
		if a < 0.9:
			continue
		seen = true
		var r: Rect2 = hud.banner.get_global_rect()
		for i in range(1, view.seats.size()):
			var h: Vector2 = view.camera.unproject_position(view.seats[i]["actor"].rig.head_holder.global_position)
			if r.grow(10.0).has_point(h):
				_errors.append("banner over het hoofd van stoel %d" % i)
		view.cinema.active = true
		var y0: float = hud.banner.position.y
		for k in 12:
			hud._place_banner(1.0 / 60.0)
			if hud.banner.position.y != y0 and hud.banner.modulate.a > 0.2 and y0 > 40.0:
				_errors.append("banner springt zichtbaar (%.2f)" % hud.banner.modulate.a)
			y0 = hud.banner.position.y
		if hud.banner.position.y > 40.0:
			_errors.append("banner blijft tijdens een shot onderin staan: %s" % hud.banner.position)
		view.cinema.active = false
		for k in 18:
			hud._place_banner(1.0 / 60.0)
	_checks += 1
	if not seen or hud.pot_panel.modulate.a < 0.9:
		_errors.append("banner niet gezien of potbalk niet terug (%.2f)" % hud.pot_panel.modulate.a)

## De eigen stapel (beginstand) staat vrij van het kaartpaneel en het actiepaneel.
func _stack(scn, what: String) -> void:
	var view = scn.view
	var pts: Array = []
	for e in ChipStack.layout(1000):
		for dx in [-1.0, 1.0]:
			for dz in [-1.0, 1.0]:
				for y in [0.0, Dims.CHIP_H]:
					pts.append(view.seats[0]["stack_pos"] + e[1].origin + Vector3(dx * Dims.CHIP_R, y, dz * Dims.CHIP_R))
	var r := Rect2(view.camera.unproject_position(view.ship.to_global(pts[0])), Vector2.ZERO)
	for p in pts:
		r = r.expand(view.camera.unproject_position(view.ship.to_global(p)))
	var vp := root.get_visible_rect().size
	for pr in [["kaartpaneel", Rect2(vp.x * 0.5 - 103.0, vp.y - 207.0, 206.0, 207.0)], ["actiepaneel", scn.hud.action_panel.get_global_rect()]]:      # kaartpaneel: maat met kaarten erin
		_checks += 1
		if r.grow(-2.0).intersects(pr[1]):
			_errors.append("%s: eigen stapel %s achter het %s %s" % [what, r, pr[0], pr[1]])

func _space(view, n: int) -> void:
	var at: Vector3 = view.seats[0]["bet_pos"]
	for i in view.seats.size():
		for j in view.seats.size():
			# ieders inzet apart zichtbaar: niet door die van een ander, niet in andermans stapel of kaarten
			if i == j:
				continue
			_checks += 1
			var b: Vector3 = view.seats[i]["bet_pos"]
			if b.distance_to(view.seats[j]["bet_pos"]) < 0.16 or b.distance_to(view.seats[j]["stack_pos"]) < 0.16:
				_errors.append("%d spelers: inzet van stoel %d ligt tegen de fiches van stoel %d" % [n, i, j])
			for c in view.seats[j]["card_pos"]:
				if b.distance_to(c) < 0.10:
					_errors.append("%d spelers: inzet van stoel %d ligt op de kaarten van stoel %d" % [n, i, j])
		var d: Dictionary = view.seats[i]
		var keys := ["stack_pos", "button_pos"] + (["bet_pos"] if i > 0 else [])
		for k in keys:
			_checks += 1
			var gap: float = (d[k] as Vector3).distance_to(at)
			if gap < (0.13 if k == "button_pos" else 0.17):
				_errors.append("%d spelers: eigen inzet %.2f m van %s van stoel %d" % [n, gap, k, i])
		for c in d["card_pos"]:
			_checks += 1
			if (c as Vector3).distance_to(at) < 0.14:
				_errors.append("%d spelers: eigen inzet op de kaarten van stoel %d" % [n, i])
