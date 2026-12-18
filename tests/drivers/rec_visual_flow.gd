extends SceneTree
## Driver (headless) voor de rec-3d verificatie (review C61-C85, D95/D96/D99): echte tafel voor 2..6 spelers,
## met metingen van de overzichtskadering, bordkaartgrootte, stapelafstanden, glaspositie, dealerhand bij het pak
## en het aantal labels/nodes over de tijd.

const Session = preload("res://game/session.gd")
const GameLog = preload("res://game/game_log.gd")
const Settings = preload("res://game/settings.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const Dims = preload("res://game/table_dims.gd")
const SeatCam = preload("res://game/seat_cam.gd")

var _errors: Array = []
var _checks := 0

func _initialize() -> void:
	GameLog._opened = true
	Session.test_mode = true
	Session.mute = true
	Session.no_update = true
	Session.start_stack = 1000
	create_timer(150.0).timeout.connect(func():
		print("RECVISUAL TIMEOUT")
		quit(3))
	for bots in range(1, 6):
		Session.num_bots = bots
		Session.rng_seed = 40 + bots
		var scn = load("res://scenes/table.tscn").instantiate()
		root.add_child(scn)
		await create_timer(1.4).timeout
		var view = scn.view
		_check_table(scn, view)
		scn.process_mode = Node.PROCESS_MODE_DISABLED
	var ok := _errors.is_empty() and _checks > 0
	print("RECVISUAL %s controles=%d fouten=%d %s" % ["OK" if ok else "FOUT", _checks, _errors.size(), "\n  ".join(_errors.slice(0, 14))])
	quit(0 if ok else 2)

func _expect(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors.append(msg)

func _check_table(scn, view) -> void:
	var n: int = view.seats.size()
	var A: float = view.A
	var B: float = view.B
	# 1) glas op het bijzettafeltje: buiten de leren rand (ellipsmaat > 1,10)
	for i in n:
		var side: Node3D = view.seats[i]["root"].get_node_or_null("SeatSide")
		if side == null:
			continue
		var g: Node3D = side.get_node_or_null("Glass")
		if g == null:
			continue
		var gw: Vector3 = view.ship.to_local(g.global_position)
		var e: float = sqrt(pow(gw.x / (A + Dims.RAIL_R), 2.0) + pow(gw.z / (B + Dims.RAIL_R), 2.0))
		_expect(e >= 1.10, "%d spelers: glas stoel %d buiten de tafelrand (ellipsmaat %.2f)" % [n, i, e])
	# 2) stapels (met flip voor de andere stoelen) uit elkaar
	ChipStack.unit = 10
	var items: Array = []
	for i in n:
		var d: Dictionary = view.seats[i]
		for kind in ["stack", "bet"]:
			var amt: int = 1000 if kind == "stack" else (15 if i % 2 == 0 else 10)
			var flip: bool = (i != 0) and kind == "stack" or (i != 0 and kind == "bet")
			var lay: Array = ChipStack.layout(amt, false, flip)
			var mn := Vector2(9, 9)
			var mx := Vector2(-9, -9)
			for o in lay:
				var p: Vector3 = (o[1] as Transform3D).origin
				mn = mn.min(Vector2(p.x, p.z))
				mx = mx.max(Vector2(p.x, p.z))
			var pos: Vector3 = d[kind + "_pos"]
			items.append(["%d:%s" % [i, kind], Vector2(pos.x, pos.z), ((mx - mn) * 0.5).length()])
	for a in items.size():
		for b in range(a + 1, items.size()):
			var gap: float = (items[a][1] as Vector2).distance_to(items[b][1]) - float(items[a][2]) - float(items[b][2])
			_expect(gap >= 0.0, "%d spelers: stapels %s en %s overlappen (afstand %.3f)" % [n, items[a][0], items[b][0], gap])
	# 3) pot vrij van het bord
	var lay_b: Dictionary = view.layout_values(A, B, view.BOARD_SCALE)
	var back: float = lay_b["back"]
	var pot_front: float = view.POT_POS.z + 0.0625
	_expect(back - pot_front >= 0.02, "%d spelers: pot vrij van het bord (%.3f)" % [n, back - pot_front])
	# 4) dealerhand bij het echte pak (x/z van deck_point t.o.v. DECK_POS, op ~4 cm na)
	var dk_w: Vector3 = view.dealer.root.to_global(view.dealer.actor.deck_point())
	var dk_err: float = Vector2(dk_w.x - view.DECK_POS.x, dk_w.z - view.DECK_POS.z).length()
	_expect(dk_err <= 0.08, "%d spelers: dealerhand bij het pak (%.3f m)" % [n, dk_err])
	# 5) labels: geen groei van Label3D/MultiMesh-nodes over 90 frames
	var lab0 := _count_class(root, "Label3D")
	var node0 := _count_nodes(root)
	for k in 90:
		view._process(1.0 / 60.0)
	var lab1 := _count_class(root, "Label3D")
	_expect(lab1 == lab0, "%d spelers: geen nieuwe 3D-labels per frame (%d -> %d)" % [n, lab0, lab1])
	_expect(_count_nodes(root) <= node0 + 4, "%d spelers: geen node-groei per frame (%d -> %d)" % [n, node0, _count_nodes(root)])
	# 6) overzichtskadering + bordkaartgrootte op 1920x1080
	root.size = Vector2i(1920, 1080)
	await process_frame
	view.overview = true
	view.rig.transform = view._cam_transform(view.OVERVIEW_POS, view.OVERVIEW_TARGET)
	view.camera.transform = Transform3D.IDENTITY
	view.camera.fov = view.cam_fov()
	await process_frame
	var vs: Vector2 = root.get_visible_rect().size
	var cam: Camera3D = view.camera
	for i in n:
		var tf: Transform3D = view.seats[i]["root"].transform
		for pt in [Vector3(0, 1.30, 0.05), Vector3(0, 1.15, -0.15), Vector3(-0.28, 1.15, 0.05), Vector3(0.28, 1.15, 0.05),
				Vector3(0, 1.36, 0.25), Vector3(-0.35, 0.75, 0.35), Vector3(0.35, 0.75, 0.35), Vector3(0, 0.75, 0.45)]:
			var wp: Vector3 = view.ship.to_global(tf * pt)
			_expect(not cam.is_position_behind(wp), "%d spelers: stoel %d punt niet achter de camera" % [n, i])
			var sp: Vector2 = cam.unproject_position(wp)
			var nx: float = sp.x / vs.x * 2.0 - 1.0
			var ny: float = 1.0 - sp.y / vs.y * 2.0
			_expect(absf(nx) <= 0.94 and absf(ny) <= 0.94, "%d spelers: stoel %d punt in het overzicht binnen beeld (%.2f, %.2f)" % [n, i, nx, ny])
	var s: float = view._board_scale()
	var p0: Vector3 = view.ship.to_global(Vector3(-Dims.CARD_SIZE.x * 0.5 * s, Dims.TOP_Y, view.BOARD_Z))
	var p1: Vector3 = view.ship.to_global(Vector3(Dims.CARD_SIZE.x * 0.5 * s, Dims.TOP_Y, view.BOARD_Z))
	var px: float = cam.unproject_position(p0).distance_to(cam.unproject_position(p1)) * (1920.0 / vs.x)
	_expect(px >= 62.0, "%d spelers: bordkaart in bovenaanzicht groot genoeg (%.1f px op 1080p)" % [n, px])
	var bc: Vector2 = cam.unproject_position(view.ship.to_global(Vector3(0, Dims.TOP_Y, view.BOARD_Z)))
	_expect(bc.y / vs.y <= 0.58, "%d spelers: bord in de vrije zone boven het kaartpaneel (%.2f van de hoogte)" % [n, bc.y / vs.y])
	view.overview = false

func _count_nodes(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count_nodes(ch)
	return c

func _count_class(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for ch in n.get_children():
		c += _count_class(ch, cls)
	return c
