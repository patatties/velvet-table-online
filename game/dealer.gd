extends Node
## De dealer aan tafel: personage (Rocketbox in dealerkleding), stoel en de koppeling met het spelverloop.
## Zit midden op de lange zijde tegenover de speler (TableView.DEALER_THETA). Puur weergave: telt niet als speler,
## heeft geen naamplaatje en geen beurt, en er gaat niets over het netwerk (iedere client tekent zijn eigen dealer).
## TableView roept de gebaren aan (delen, bord, vegen, pot schuiven, muck, schudden) en laat kaarten en fiches vanuit
## de hand van de dealer vertrekken (card_origin) of op zijn gebaren wachten (when).

const DealerActor = preload("res://game/avatar/dealer_actor.gd")
const AvatarAppearance = preload("res://game/avatar/avatar_appearance.gd")
const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const Mats = preload("materials.gd")
const MeshUtil = preload("mesh_util.gd")
const Session = preload("session.gd")

## Voorkeursvolgorde van personages voor de dealer (het eerste dat niet aan tafel zit). bf01 en bm04 hebben een eigen
## dealertextuur (tools/make_dealer_texture.gd: wit overhemd, zwart vest); de andere dragen al een zwart pak.
## Alleen vrouwen: er is maar een vrouwelijke dealerstem (assets/voices/dealer), dus een man als dealer zou haar stem krijgen.
## Pas als alle zes vrouwenmodellen aan tafel zitten valt pick_model terug op een man die niet aan tafel zit (nooit een model
## dat al een speler is).
const MODELS := ["bf01", "bf04", "bf02", "fa09", "fp02", "fa05"]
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

## Dealerstoel: dezelfde stoel als de spelers maar in zwart leer (casino-stijl), zonder bijzettafeltje.
static func build_chair(tv, at: Node3D) -> void:
	var m := Mats.leather(Color(0.035, 0.03, 0.03), true, false)
	m.set_shader_parameter("stitch_v", Vector2(0.12, 0.88))
	m.set_shader_parameter("stitch_density", 14.0)
	tv._build_chair(at, m, Mats.std(Color(0.05, 0.04, 0.04), 0.35, 0.7))

static func pick_model(used: Dictionary) -> int:
	if Session.dealer_id != "" and Catalog.index_of(Session.dealer_id) >= 0:
		return Catalog.index_of(Session.dealer_id)      # testmodus (--dealer id)
	for id in MODELS:
		var i := Catalog.index_of(id)
		if i >= 0 and not used.has(i) and Catalog.available(i):
			return i
	for i in Catalog.count():
		if not used.has(i) and Catalog.available(i):
			return i
	return Catalog.index_of(MODELS[0])

## (Opnieuw) het personage bouwen met een model dat niet aan tafel zit.
func rebuild(used: Dictionary) -> void:
	var m := pick_model(used)
	if actor != null and m == model:
		return
	if actor != null:
		actor.queue_free()
		actor = null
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
	actor.set_reach(view._rim_distance(root.position, root.rotation.y))
	actor.set_rim(view._rim_samples(root.position, root.rotation.y))
	actor.set_rest_gaze(view.ship.to_global(Vector3(0.0, view.TOP_Y + 0.05, 0.15)))
	actor.gesture_event.connect(_on_event)

## Dealerkleding: eigen kleurtextuur (wit overhemd, zwart vest) als die er is voor dit model.
static func dress(av: Node3D, idx: int) -> void:
	var e: Dictionary = Catalog.entry(idx)
	var p: String = TEX_DIR + str(e.get("id", "")) + "_body_color.webp"
	if not ResourceLoader.exists(p):
		return
	var body := av.find_child("Body", true, false) as MeshInstance3D
	if body == null:
		return
	var mat = body.get_surface_override_material(0)
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("albedo_tex", load(p))
		(mat as ShaderMaterial).set_shader_parameter("cloth_rough_spec", 0.32)   # zwart vest met een lichte glans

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
	view.get_tree().create_timer(fallback / maxf(view.spd(), 0.1)).timeout.connect(func():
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

func push(to: Vector3) -> void:
	if not _prep():
		return
	actor.gesture_push(local(view.POT_POS), local(to))

func muck() -> void:
	if not _prep():
		return
	actor.gesture_muck(local(view.MUCK_POS))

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
	_next_glance = _t + _rng.randf_range(2.0, 4.5)
	var r := _rng.randf()
	if r < 0.45 and not view.seats.is_empty():
		var j: int = _rng.randi() % view.seats.size()
		actor.look_at_point(view.seats[j]["root"].to_global(Vector3(0, 1.3, 0)), _rng.randf_range(1.0, 2.0))
	elif r < 0.7:
		actor.look_at_point(view.ship.to_global(Vector3(0, view.TOP_Y, view.BOARD_Z)), 1.2)
