extends Node
## De dealer aan tafel: personage (Rocketbox in dealerkleding), stoel en de koppeling met het spelverloop.
## Zit midden op de lange zijde tegenover de speler (TableView.DEALER_THETA). Puur weergave: telt niet als speler,
## heeft geen naamplaatje en geen beurt, en er gaat niets over het netwerk (iedere client tekent zijn eigen dealer).
## TableView roept de gebaren aan (delen, bord, vegen, pot schuiven, muck, schudden) en laat kaarten en fiches vanuit
## de hand van de dealer vertrekken (card_origin) of op zijn gebaren wachten (when).

const Later = preload("res://game/later.gd")
const DealerActor = preload("res://game/avatar/dealer_actor.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Mats = preload("materials.gd")
const MeshUtil = preload("mesh_util.gd")
const Session = preload("session.gd")
const WinChips = preload("win_chips.gd")

const TEX_DIR := "res://assets/avatars/dealer/"
const HEAD := Vector3(0.0, 1.22, -0.02)       # ongeveer de mond, in de ruimte van de dealerstoel

var view                                      # TableView
var root: Node3D                              # dealerplek (scheepsruimte), -Z kijkt naar het midden van de tafel
var actor                                     # DealerActor
var model := -1
var deck: Node3D                              # het pak kaarten op het vilt (TableView._build_table)
var deck_rest := Transform3D.IDENTITY
var _deck_hold := false
var _deck_w := 0.0                            # 0 = pak op tafel, 1 = in de linkerhand
var _waits: Array = []                        # [soort, Callable]: uitgestelde acties tot de dealer het gebaar maakt
var _t := 0.0
var _next_glance := 0.0
var _last_turn := -2
var _rng := RandomNumberGenerator.new()

func setup(p_view, pos: Vector3, yaw: float, used: Dictionary) -> void:
	view = p_view
	name = "Dealer"
	_rng.seed = 4711
	root = Node3D.new()
	root.name = "DealerSeat"
	root.position = pos
	root.rotation.y = yaw
	view.ship.add_child(root)
	build_chair(view, root)
	deck = view.deck_node
	if deck != null:
		deck_rest = deck.transform
	rebuild(used)

## Dealerstoel: een nette, hoge barkruk (rond zwartleren kussen, slanke messing zuil met voetring en ronde voet),
## zonder rugleuning of armleuningen. Zo zit de dealer rechtop en alert achter de tafel in plaats van onderuit in
## een bureaustoel. De zitting blijft op 0,48 m (dezelfde hoogte als de spelersstoelen, zie TableView.CHAIR_LIFT).
static func build_chair(tv, at: Node3D) -> void:
	var leather := Mats.leather(Color(0.030, 0.027, 0.028), true, false)
	leather.set_shader_parameter("stitch_v", Vector2(0.10, 0.90))
	leather.set_shader_parameter("stitch_density", 18.0)
	var brass := Mats.std(Color(0.62, 0.47, 0.22), 0.32, 0.85)
	var dark := Mats.std(Color(0.045, 0.040, 0.038), 0.38, 0.55)
	var cz := 0.09                                    # midden van de kruk (onder het bekken van de dealer)
	var seat_y := 0.372                               # onderkant van het kussen; bovenkant 0,48 m
	# zacht, rond kussen met opstaande rand
	var cushion := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.142, 0.0), Vector2(0.180, 0.008), Vector2(0.199, 0.026),
		Vector2(0.206, 0.052), Vector2(0.203, 0.078), Vector2(0.184, 0.096), Vector2(0.140, 0.104),
		Vector2(0.070, 0.107), Vector2(0.0, 0.108)])
	tv._add_mesh(MeshUtil.lathe(cushion, 56), leather, Vector3(0, seat_y, cz), Vector3.ONE, at)
	# messing ring onder het kussen
	var ring := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.192, 0.0), Vector2(0.205, 0.008), Vector2(0.208, 0.022),
		Vector2(0.200, 0.032), Vector2(0.060, 0.040), Vector2(0.0, 0.040)])
	tv._add_mesh(MeshUtil.lathe(ring, 56), brass, Vector3(0, seat_y - 0.040, cz), Vector3.ONE, at)
	# slanke zuil
	tv._add_mesh(tv._cyl(0.026, 0.345), dark, Vector3(0, 0.195, cz), Vector3.ONE, at)
	tv._add_mesh(tv._cyl(0.040, 0.030), brass, Vector3(0, 0.352, cz), Vector3.ONE, at)
	# ronde voet (messing)
	var foot := PackedVector2Array([
		Vector2(0.0, 0.0), Vector2(0.215, 0.0), Vector2(0.218, 0.010), Vector2(0.205, 0.020),
		Vector2(0.090, 0.042), Vector2(0.045, 0.052), Vector2(0.030, 0.062), Vector2(0.0, 0.062)])
	tv._add_mesh(MeshUtil.lathe(foot, 56), brass, Vector3(0, 0.0, cz), Vector3.ONE, at)
	# voetring (torus) met vier spaken
	var torus := PackedVector2Array()
	for k in 15:
		var a := TAU * float(k) / 14.0
		torus.append(Vector2(0.150 + cos(a) * 0.011, 0.252 + sin(a) * 0.011))
	tv._add_mesh(MeshUtil.lathe(torus, 56), brass, Vector3(0, 0, cz), Vector3.ONE, at)
	for k in 4:
		var ang := TAU * float(k) / 4.0 + PI * 0.25
		var spoke: MeshInstance3D = tv._add_mesh(MeshUtil.rounded_box(Vector3(0.010, 0.010, 0.128), 0.003, 2), dark,
			Vector3(sin(ang) * 0.090, 0.252, cz + cos(ang) * 0.090), Vector3.ONE, at)
		spoke.rotation.y = ang

static func pick_model(used: Dictionary) -> int:
	if Session.dealer_id != "" and Catalog.index_of(Session.dealer_id) >= 0:
		return Catalog.index_of(Session.dealer_id)      # testmodus (--dealer id)
	return Catalog.dealer_for(used)

## (Opnieuw) het personage bouwen met een model dat niet aan tafel zit.
func rebuild(used: Dictionary) -> void:
	var m := pick_model(used)
	if actor != null and m == model:
		return
	if actor != null:
		actor.queue_free()
		actor = null
		_deck_hold = false      # het gebaar van de vorige dealer komt niet meer: pak terug op tafel
	model = m
	var base = AvatarAppearance.preset_for_model(model)
	var app = base.duplicate_app() if base != null else AvatarAppearance.new()
	app.model = model
	app.name = "Dealer"
	app.accessories = []
	var av: Node3D = view.builder.build(app)
	dress(av, model)
	actor = DealerActor.new()
	actor.name = "Actor"
	root.add_child(actor)
	actor.setup(av, true, 4242)
	actor.deck_local = local(view.DECK_POS)      # review C72: handen bij het echte pak, niet ernaast
	actor.set_reach(view._rim_distance(root.position, root.rotation.y))
	actor.set_rim(view._rim_samples(root.position, root.rotation.y))
	actor.set_rest_gaze(view.ship.to_global(Vector3(0.0, view.TOP_Y + 0.56, 0.25)))
	actor.gesture_event.connect(_on_event)

## Dealerkleding: eigen kleurtextuur (wit overhemd, zwart vest) als die er is voor dit model.
static func dress(av: Node3D, idx: int) -> void:
	var e: Dictionary = Catalog.entry(idx)
	var id := str(e.get("id", ""))
	var p: String = TEX_DIR + id + "_body_color.webp"
	if not ResourceLoader.exists(p):
		return
	var body := av.find_child("Body", true, false) as MeshInstance3D
	if body != null:
		var mat = body.get_surface_override_material(0)
		if mat is ShaderMaterial:
			(mat as ShaderMaterial).set_shader_parameter("albedo_tex", load(p))
			(mat as ShaderMaterial).set_shader_parameter("cloth_rough_spec", 0.32)   # zwart vest met een lichte glans
			# review R2-061: het rugembleem in de gebakken textuur staat gespiegeld (TV); de shader overschrijft
			# de rug met een leesbaar VT in dezelfde borduurstreken (de rest van het vest blijft ongemoeid)
			(mat as ShaderMaterial).set_shader_parameter("emblem_back_on", 1.0)


func gestures_on() -> bool:
	return actor != null and is_instance_valid(actor) and view.director != null and view.director.gestures_on()

func local(ship_pos: Vector3) -> Vector3:
	return root.to_local(view.ship.to_global(ship_pos))

## Waar een kaart vertrekt (scheepsruimte): uit de rechterhand tijdens het delen, anders van het pak.
func card_origin() -> Vector3:
	if gestures_on() and _deck_hold:
		var p: Vector3 = view.ship.to_local(actor.grip_point("R"))
		return Vector3(p.x, maxf(p.y, view.TOP_Y + 0.02), p.z)
	if deck != null:
		return deck.position + Vector3(0, 0.012, 0)
	return view.DECK_POS + Vector3(0, 0.03, 0)

## Mondpositie (wereld), voor de dealerstem.
func head_world() -> Vector3:
	return root.to_global(HEAD)

func mouth_parent() -> Node3D:
	return root

# ------------------------------------------------------------------ wachten op een gebaar

## Voert `fn` uit zodra de dealer het gebaar `kind` maakt; zonder gebaar meteen, en anders uiterlijk na `fallback` s.
func when(kind: String, fn: Callable, fallback := 1.2, gesture := true) -> void:
	if not gesture or not gestures_on():
		fn.call()
		return
	var entry := [kind, fn]
	_waits.append(entry)
	Later.run(self, fallback / maxf(view.spd(), 0.1), func():
		if _waits.has(entry):
			_waits.erase(entry)
			fn.call())

func _on_event(kind: String) -> void:
	match kind:
		"deck_up", "shuffle_start":
			_deck_hold = true
		"deck_down", "shuffle_end":
			_deck_hold = false
	for e in _waits.duplicate():
		if e[0] == kind:
			_waits.erase(e)
			(e[1] as Callable).call()
			break

# ------------------------------------------------------------------ gebaren

func _prep() -> bool:
	if not gestures_on():
		return false
	actor.speed = view.spd()
	return true

## Delen: `aims` = [[stoel-doel (scheepsruimte), tijdstip], ...].
func deal(aims: Array) -> void:
	if not _prep():
		return
	var loc: Array = []
	for a in aims:
		loc.append([local(a[0]), a[1]])
	actor.gesture_deal(loc)

func board(dests: Array) -> void:
	if not _prep():
		return
	var loc: Array = []
	for a in dests:
		loc.append([local(a[0]), a[1]])
	actor.gesture_board(loc, local(view.MUCK_POS))
	actor.look_at_point(view.ship.to_global(Vector3(0, view.TOP_Y, view.BOARD_Z)), 1.6)

func sweep(points: Array) -> void:
	if not _prep():
		return
	var loc: Array = []
	for p in points:
		loc.append(local(p))
	actor.gesture_sweep(loc, local(view.POT_POS))

## Verzamelpunten van het vegen in scheepsruimte (review R2-055): [rechts, links]; de inzetten schuiven daar eerst heen.
func sweep_gather_points() -> Array:
	if actor == null:
		return [view.POT_POS, view.POT_POS]
	var out: Array = []
	for k in ["R", "L"]:
		var p: Vector3 = actor.sweep_gather[k]
		out.append(root.transform * p)        # root hangt onder ship: local -> scheepsruimte
	return out

func push(to: Vector3) -> void:
	if not _prep():
		return
	actor.gesture_push(local(view.POT_POS), local(to), WinChips.slide_duration(view.POT_POS.distance_to(to)))

func muck() -> void:
	if not _prep():
		return
	actor.gesture_muck(local(view.MUCK_POS))

## Is een schudgebaar dat `at` s na de uitslag begint klaar voor de volgende hand (`pause` s na de uitslag)?
static func shuffle_fits(at: float, pause: float) -> bool:
	return at + DealerActor.SHUFFLE_SECS <= pause

func shuffle() -> void:
	if not _prep():
		return
	actor.gesture_shuffle()

## Kijkt even naar een plek (scheepsruimte).
func glance(ship_pos: Vector3, secs := 1.2) -> void:
	if actor != null and is_instance_valid(actor):
		actor.look_at_point(view.ship.to_global(ship_pos), secs)

# ------------------------------------------------------------------ per frame

func tick(delta: float) -> void:
	if actor == null or not is_instance_valid(actor):
		return
	_t += delta
	# pak kaarten: in de linkerhand tijdens delen en schudden, daarna terug op zijn plek op het vilt
	if deck != null:
		_deck_w = move_toward(_deck_w, 1.0 if _deck_hold and gestures_on() else 0.0, delta * 5.0)
		if _deck_w > 0.0:
			var hand: Vector3 = view.ship.to_local(actor.grip_point("L"))
			var held := Transform3D(Basis(Vector3.UP, root.rotation.y + 0.15), Vector3(hand.x, maxf(hand.y, view.TOP_Y + 0.012), hand.z))
			deck.transform = deck_rest.interpolate_with(held, smoothstep(0.0, 1.0, _deck_w))
		else:
			deck.transform = deck_rest
	# blik: naar wie aan de beurt is (met af en toe een blik op de pot of het bord), anders rustig rond
	var ts: int = view._turn_seat
	if ts != _last_turn:
		_last_turn = ts
		_next_glance = _t + 0.15        # nieuwe beurt: meteen (na een kort moment) naar die speler kijken
	if _t < _next_glance or actor.busy():
		return
	if ts >= 0 and ts < view.seats.size():
		_next_glance = _t + _rng.randf_range(1.4, 2.6)
		if _rng.randf() < 0.8:
			actor.look_at_point(view.seats[ts]["root"].to_global(Vector3(0, 1.3, 0)), 2.4)
		else:
			actor.look_at_point(view.ship.to_global(view.POT_POS + Vector3(0, 0.05, 0)), 0.9)
		return
	_next_glance = _t + _rng.randf_range(1.8, 3.8)
	var r := _rng.randf()
	if r < 0.62 and not view.seats.is_empty():
		var j: int = _rng.randi() % view.seats.size()
		actor.look_at_point(view.seats[j]["root"].to_global(Vector3(0, 1.3, 0)), _rng.randf_range(1.1, 2.2))
	elif r < 0.82:
		actor.look_at_point(view.ship.to_global(Vector3(0, view.TOP_Y + 0.02, view.BOARD_Z)), 1.0)
