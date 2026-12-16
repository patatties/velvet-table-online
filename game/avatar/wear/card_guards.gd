extends Node
## Kaartbeschermers op tafel. Hangt onder TableView en kijkt alleen mee: elke stoel met een beschermer (plek "card_guard")
## heeft er een liggen. Zodra zijn twee kaarten dicht op tafel liggen schuift hij erop; bij fold, showdown of het einde van
## de hand gaat hij terug naar zijn vaste plek ernaast. Zo ligt hij nooit op een open kaart.

const Wear = preload("wear.gd")
const Geo = preload("wear_geo.gd")
const OnHand = preload("wear_hand.gd")
const Dims = preload("res://game/table_dims.gd")

const ON := Vector2(0.036, 0.158)        # op de rechterkaart, aan de kant van de pot: vrij van de kaart die bij het kijken omhoog komt
const HOME := Vector2(0.112, 0.205)      # ernaast; ook vrij van de vergrote open kaarten in het bovenaanzicht
const MOVE := 0.42                       # s

var view
var _guards := {}                        # stoel -> {node, key, look, p (0 = ernaast, 1 = op de kaarten)}
var _shown := {}                         # stoelen die hun kaarten openen

func _init(v = null) -> void:
	view = v
	name = "CardGuards"

func _ready() -> void:
	if view == null:
		return
	view.ctrl.hand_started.connect(func(_h): _shown.clear())
	view.ctrl.showdown.connect(func(hands): for i in hands: _shown[i] = true)

func _process(delta: float) -> void:
	if view == null:
		return
	for i in view.seats.size():
		_tick(i, delta * maxf(view.spd(), 0.1))

func _tick(i: int, delta: float) -> void:
	var d: Dictionary = view.seats[i]
	var g: Dictionary = _guards.get(i, {})
	if g.is_empty() or g["key"] != d.get("look_key", ""):
		var look := Wear.look_of(view.ctrl.seat_appearance(i), "card_guard")
		if not g.is_empty() and g["look"] != look and g["node"] != null:
			g["node"].queue_free()
			g = {}
		if g.is_empty():
			g = {"node": null, "look": look, "p": 0.0}
			if look != "":
				g["node"] = make(look)
				view.ship.add_child(g["node"])
		g["key"] = d.get("look_key", "")
		_guards[i] = g
	if g["node"] == null:
		return
	var want := 1.0 if covers(d, _shown.has(i)) else 0.0
	g["p"] = move_toward(g["p"], want, delta / (MOVE if want > 0.0 else MOVE * 0.5))
	var p: float = smoothstep(0.0, 1.0, g["p"])
	var n: Node3D = g["node"]
	n.visible = i == 0 or not is_instance_valid(d.get("actor")) or d["actor"].visible
	var lift := _height(d)
	var at := [p, lift, d["yaw"], d["root"].position]
	if g.get("at", []) == at:            # ligt stil: de afstand tot de rand zoeken kost per stoel en per beeld te veel
		return
	g["at"] = at
	var b := Basis(Vector3.UP, d["yaw"])
	var seat: Vector3 = d["root"].position     # zelfde meting als de kaarten: naast het midden, afstand vanaf de rand
	var a: Vector3 = view._seat_spot(seat, d["yaw"], [HOME.x, HOME.y])
	var c: Vector3 = view._seat_spot(seat, d["yaw"], [ON.x, ON.y])
	var y := Dims.TOP_Y + sin(p * PI) * 0.022 + p * lift
	n.transform = Transform3D(b, Vector3(lerpf(a.x, c.x, p), y, lerpf(a.z, c.z, p)))

## Liggen de kaarten van deze stoel dicht op tafel (of houdt de speler ze zelf vast)?
static func covers(d: Dictionary, shown: bool) -> bool:
	if shown or d["folded"] or d["cards"].size() != 2:
		return false
	for r in 2:
		var c: Node3D = d["cards"][r]
		if not is_instance_valid(c) or not c.visible:
			return false
		if c.has_meta("lifted"):
			continue
		if absf(wrapf(c.rotation.z - PI, -PI, PI)) > 0.05 or Vector2(c.position.x - d["card_pos"][r].x, c.position.z - d["card_pos"][r].z).length() > 0.012:
			return false
	return true

static func _height(d: Dictionary) -> float:
	if d["cards"].size() != 2 or not is_instance_valid(d["cards"][1]) or d["cards"][1].has_meta("lifted"):
		return 0.0
	return clampf(d["cards"][1].position.y - Dims.TOP_Y, 0.0, 0.006) + 0.0005

# ------------------------------------------------------------------ modellen

static var _meshes := {}

## Los model, ook voor de etalage. Onderkant op y = 0, bovenkant van het beeld naar -z.
static func make(look: String) -> MeshInstance3D:
	if not _meshes.has(look):
		_meshes[look] = _mesh(look)
	var mi := MeshInstance3D.new()
	mi.name = "CardGuard"
	mi.mesh = _meshes[look]
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, Wear.material((mi.mesh as ArrayMesh).surface_get_name(s)))
	return mi

static func _mesh(look: String) -> ArrayMesh:
	var geo := Geo.new()
	var b := [PackedInt32Array([0, 0, 0, 0]), PackedFloat32Array([1, 0, 0, 0])]
	var up := Transform3D(Basis(Vector3.UP, PI), Vector3.ZERO)      # z van het beeld naar -z
	match look:
		"coin":
			_coin(geo, Geo.metal(Geo.BRASS, 0.26), b)
			geo.add(Geo.plate(preload("wear_body.gd")._spade(0.0098), 0.0006, 0.0003), Geo.spec(Color(0.03, 0.03, 0.035), 0.0, 0.2), b, up * Transform3D(Basis.IDENTITY, Vector3(0, 0.0038, 0)))
		"anchor":
			var m := Geo.metal(Geo.SILVER, 0.24)
			_coin(geo, m, b)
			geo.add(Geo.lathe([[0.0, 0.0040], [0.0158, 0.0040]], 40), Geo.spec(Color(0.03, 0.07, 0.17), 0.1, 0.16), b)
			_anchor(geo, up * Transform3D(Basis.IDENTITY, Vector3(0, 0.0039, 0)), Geo.metal(Geo.SILVER, 0.16), b)
		"stone":                               # gladde kiezel met een witte ader, door de jaren gepolijst
			var g := Geo.ball(36, 20).duplicate()
			var v: PackedVector3Array = g["v"].duplicate()
			var c := PackedColorArray()
			for k in v.size():
				var p := v[k]
				var vein := absf(p.x * 0.62 + p.z * 0.5 + 0.1 * sin(p.z * 5.0) - 0.12)
				c.append(Color(0.035, 0.05, 0.052).lerp(Color(0.62, 0.6, 0.55), 1.0 - smoothstep(0.02, 0.06, vein)))
				v[k] = Vector3(p.x * 0.0215 * (1.0 + 0.07 * p.z), (p.y * 0.5 + 0.5) * 0.0135 - 0.0006, p.z * 0.0165 * (1.0 + 0.1 * p.x))
			g["v"] = v
			g["c"] = c
			geo.add(g, Geo.spec(Color.WHITE, 0.0, 0.16), b)
		"crystal":                             # grote geslepen steen in een messing ring
			geo.add(Geo.cut("round"), Geo.gem(Color(0.82, 0.92, 1.0)), b, Transform3D(Basis.from_scale(Vector3(0.0165, 0.0165, 0.0165)), Vector3(0, 0.0122, 0)))
			geo.add(Geo.lathe([[0.0158, 0.0118], [0.0178, 0.0118], [0.0186, 0.0105], [0.0186, 0.0018], [0.0194, 0.0], [0.0, 0.0]], 48), Geo.metal(Geo.GOLD, 0.16), b)
	return geo.commit(false)

static func _coin(geo, m: Array, b: Array) -> void:
	geo.add(Geo.lathe([[0.0, 0.0038], [0.0162, 0.0038], [0.0166, 0.0049], [0.0183, 0.0049], [0.0192, 0.0042]], 56), m, b)
	var e: Array = m.duplicate()
	e[3] = Geo.ENGRAVED
	geo.add(Geo.lathe([[0.0192, 0.0042], [0.0192, 0.0007], [0.0186, 0.0], [0.0, 0.0]], 56), e, b)
	for k in 36:                               # parelrand
		var a := TAU * k / 36.0
		geo.add(Geo.ball(6, 4), m, b, Transform3D(Basis.from_scale(Vector3(0.0006, 0.0005, 0.0006)), Vector3(sin(a) * 0.0151, 0.0039, cos(a) * 0.0151)), {})

static func _anchor(geo, xf: Transform3D, m: Array, b: Array) -> void:
	var MeshKit := Geo.MeshKit
	var s := 0.0105
	var f := Transform3D(Basis.from_scale(Vector3(s, s * 0.55, s)), Vector3(0, 0.0002, 0))
	geo.add(MeshKit.tube([Vector3(0, 0, 0.62), Vector3(0, 0, -0.95)], [0.1, 0.13], 8), m, b, xf * f)
	geo.add(MeshKit.tube([Vector3(-0.42, 0, 0.42), Vector3(0.42, 0, 0.42)], [0.09, 0.09], 8), m, b, xf * f)
	geo.add(Geo.hoop(0.19, Geo.round_sec(0.07, 0.08, 6), 18), m, b, xf * f * Transform3D(Basis.IDENTITY, Vector3(0, 0, 0.8)))
	var arc: Array = []
	var rad: Array = []
	for k in 13:
		var a := lerpf(-1.22, 1.22, k / 12.0)
		arc.append(Vector3(sin(a) * 0.82, 0, -cos(a) * 0.82 - 0.12))
		rad.append(lerpf(0.14, 0.07, absf(a) / 1.22))
	geo.add(MeshKit.tube(arc, rad, 8), m, b, xf * f)
	for sx in [-1.0, 1.0]:
		geo.add(Geo.plate(PackedVector2Array([Vector2(sx * 0.6, -0.36), Vector2(sx * 0.98, -0.42), Vector2(sx * 0.84, -0.02)]), 0.14, 0.04), m, b, xf * f)
