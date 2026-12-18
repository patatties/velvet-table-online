extends Node
## Plaatjes op de kaarten van de store, live gemaakt terwijl de winkel open is en alleen in het geheugen bewaard (nooit op
## schijf: er zit MetaHuman-data in). Twee banen naast elkaar, elk met een eigen klein SubViewport:
## - spullen: accessoires los zoals in een vitrine (dezelfde meshes als op het personage, aangemeten op een onzichtbare
##   pop), kleding en stoffen op een lege pop, kaartbeschermers op het vilt;
## - bewegingen: het eigen personage aan tafel, vastgelegd midden in het gebaar.
## Tot een plaatje er is houdt de kaart zijn getekende icoon. Een stap per beeld, wat in beeld staat eerst.

const App = preload("res://game/avatar/avatar_appearance.gd")
const Builder = preload("res://game/avatar/creator_avatar_builder.gd")
const Body = preload("res://game/avatar/creator_body.gd")
const Head = preload("res://game/avatar/creator_head.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const Rocketbox = preload("res://game/avatar/rocketbox_catalog.gd")
const Wear = preload("res://game/avatar/wear/wear.gd")
const CardGuards = preload("res://game/avatar/wear/card_guards.gd")
const Stage = preload("store_stage.gd")
const L = preload("store_logic.gd")

signal made(id: String)

const SIZE := Vector2i(360, 200)
const FOV := 9.0
## Pop per soort: kale oren en schedel, of een open hals.
const DOLL := {"necklace": "fp02", "": "bm04"}
## Kijkrichting per soort in de ruimte van het personage (-z = voor, +x = zijn links) en hoeveel van het beeld het vult.
## Let op: het personage kijkt naar -Z (zie menu_figure.gd), dus de camera staat aan de -Z-kant voor gezicht en borst.
const LOOK := {
	"glasses": [Vector3(0.55, 0.12, -1), 0.86], "hat": [Vector3(0.5, 0.14, -1), 0.84], "earrings": [Vector3(1, 0.05, -0.45), 0.62],
	"necklace": [Vector3(0.15, 0.12, -1), 0.86], "watch": [Vector3(1, 0.55, -0.35), 0.84], "ring": [Vector3(-1, 0.7, -0.55), 0.7],
	"bracelet": [Vector3(0.6, 0.75, -0.6), 0.8], "brooch": [Vector3(-0.1, 0.1, -1), 0.78], "gloves": [Vector3(0.1, 1, -0.2), 0.94],
	"card_guard": [Vector3(0.1, 0.95, 0.6), 0.8],
}
## R2-107: minimale beeldhoogte (m) per soort, zodat het accessoire op het echte lichaam te zien is: aan het oor, de
## handschoen om de hand, de klep op het hoofd, de ketting om de hals. Zo is de context per categorie gelijk.
const CONTEXT := {
	"glasses": 0.44, "hat": 0.68, "earrings": 0.36, "necklace": 0.56, "watch": 0.36, "ring": 0.28, "bracelet": 0.34,
	"brooch": 0.46, "gloves": 0.48, "card_guard": 0.36,
}
## Moment van het gebaar dat op de kaart komt (s); anders tweevijfde van de duur.
const MOMENT := {}
const REST := 0.4                  # tussen twee gebaren, zodat de armen eerst terug zijn


static var _pics := {}             # id -> ImageTexture
static var _look := ""             # uiterlijk op de plaatjes van de bewegingen

var _things: Array = []            # items, eerst wat in beeld staat
var _moves: Array = []
var _app
var _vp: SubViewport
var _cam: Camera3D
var _item: Dictionary = {}         # spul dat nu voor de camera staat
var _node: Node3D
var _wait := 0
var _dolls := {}
var _fits := {}                    # pop -> haar maten
var _stage: Control
var _move: Dictionary = {}
var _t := 0.0

static func pic(id: String) -> Texture2D:
	return _pics.get(id)

## Er is een beeldkaart nodig, en een venster.
static func possible() -> bool:
	return DisplayServer.get_name() != "headless"

func _ready() -> void:
	set_process(false)

## De winkel gaat open met dit personage. Draagt het iets anders dan de vorige keer, dan gaan de gebaren opnieuw.
func open(app) -> void:
	_app = app.duplicate_app()
	if _look != _app.key():
		_look = _app.key()
		for id in _pics.keys():
			if L.is_move(L.Items.by_id(id)):
				_pics.erase(id)

## Maakt de ontbrekende plaatjes, in deze volgorde.
func want(items: Array) -> void:
	if not possible() or _app == null:
		return
	var todo := items.filter(func(it): return not _pics.has(it["id"]))
	_things = todo.filter(func(it): return not L.is_move(it))
	_moves = todo.filter(func(it): return L.is_move(it) and L.emote_of(it) >= 0)
	set_process(true)

func close() -> void:
	_things = []
	_moves = []
	_app = null
	_clear()
	_end_moves()
	for k in _dolls:
		_dolls[k].queue_free()
	_dolls = {}
	_fits = {}
	set_process(false)

func busy() -> bool:
	return is_processing()

func _process(dt: float) -> void:
	_thing()
	_gesture(dt)
	if _things.is_empty() and _item.is_empty() and _moves.is_empty() and _move.is_empty():
		_clear()
		_end_moves()
		set_process(false)

static func _keep(id: String, vp: SubViewport) -> void:
	var im := vp.get_texture().get_image()
	if im == null or im.is_empty():
		return
	if im.get_size() != SIZE:
		im.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_BILINEAR)
	im.generate_mipmaps()
	_pics[id] = ImageTexture.create_from_image(im)

# ------------------------------------------------------------------ spullen

func _thing() -> void:
	if not _item.is_empty():
		_wait -= 1
		if _wait > 0:
			return
		_keep(_item["id"], _vp)
		var id: String = _item["id"]
		_clear()
		made.emit(id)
		return                                 # het bouwen van het volgende komt in een ander beeld
	if _things.is_empty():
		return
	var it: Dictionary = _things.pop_front()
	if _pics.has(it["id"]):
		return
	_build_vitrine()
	var made_node := _make(it)
	if made_node == null:
		return
	_item = it
	_node = made_node
	_vp.add_child(_node)
	_show_doll(it)
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_wait = 3

func _clear() -> void:
	_item = {}
	if _node != null:
		_node.queue_free()
		_node = null
	for k in _dolls:
		_dolls[k].visible = false
	if _vp != null:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED

## R2-107: accessoires worden op de pop getoond (hand, oor, hoofd, hals), zodat vorm en schaal te beoordelen zijn.
func _show_doll(it: Dictionary) -> void:
	for k in _dolls:
		_dolls[k].visible = false
	var kind: String = str(it.get("kind", ""))
	if not CONTEXT.has(kind) or kind == "card_guard":
		return
	var data: Dictionary = it.get("data", {})
	if not (data.has("look") or data.has("accessory")):
		return
	var id: String = DOLL.get(kind, DOLL[""])
	var d = _doll(id)
	if d != null:
		d.visible = true

func _build_vitrine() -> void:
	if _vp != null:
		return
	_vp = SubViewport.new()
	_vp.size = SIZE
	_vp.own_world_3d = true
	_vp.transparent_bg = true
	_vp.msaa_3d = Viewport.MSAA_8X
	add_child(_vp)
	var we := WorldEnvironment.new()
	var env := Environment.new()
	var sky := Sky.new()
	var psm := ProceduralSkyMaterial.new()       # lichte bovenkant, donkere grond: zo krijgt metaal een rand
	psm.sky_top_color = Color(0.95, 0.9, 0.82)
	psm.sky_horizon_color = Color(0.2, 0.165, 0.135)
	psm.ground_horizon_color = Color(0.13, 0.1, 0.08)
	psm.ground_bottom_color = Color(0.04, 0.03, 0.03)
	sky.sky_material = psm
	env.sky = sky
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0, 0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.7
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	we.environment = env
	_vp.add_child(we)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.01
	_vp.add_child(_cam)
	for q in [[Vector3(-38, -32, 0), 1.15, Color(1.0, 0.94, 0.85)], [Vector3(-18, 140, 0), 0.9, Color(0.8, 0.88, 1.0)], [Vector3(-10, 50, 0), 0.4, Color(1, 0.95, 0.9)]]:
		var l := DirectionalLight3D.new()          # hangt aan de camera: elk spul krijgt hetzelfde licht
		l.rotation_degrees = q[0]
		l.light_energy = q[1]
		l.light_color = q[2]
		_cam.add_child(l)

func _make(it: Dictionary) -> Node3D:
	var kind: String = it["kind"]
	match kind:
		"outfit": return _clothes(it["data"]["outfit"], 0)
		"pattern": return _clothes("m_three", it["data"]["pattern"])
		"card_guard":
			var g := Node3D.new()
			g.add_child(CardGuards.make(it["data"]["look"]))
			_frame(g, LOOK[kind], false, CONTEXT.get(kind, 0.0))
			return g
	if it["data"].has("accessory"):
		return _house_glasses()
	var look: String = it["data"].get("look", "")
	if look == "" or not LOOK.has(kind):
		return null
	var doll := _doll(DOLL.get(kind, DOLL[""]))
	var rig = doll.get_meta("rig", null)
	if rig == null or rig.get("skel") == null or rig.face == null:
		return null
	var w := {kind: look}
	if not _fits.has(doll):
		_fits[doll] = Wear.Fit.new(rig)
	var m: Dictionary = Wear._make(doll, rig, w, _fits[doll])
	var mesh: ArrayMesh = m["hat"] if m["hat"] != null else m["mesh"]
	if mesh == null:
		return null
	var root := Node3D.new()
	var mi := Wear._instance(root, "Thing", mesh)
	mi.lod_bias = 100.0                      # op een kaart telt elk facet
	root.add_child(mi)
	_frame(root, LOOK[kind], kind in ["earrings", "gloves"], CONTEXT.get(kind, 0.0))
	return root

## De huisbril is geen stuk van Wear maar hoort bij het personage zelf (voorkant = -z).
func _house_glasses() -> Node3D:
	var gl: MeshInstance3D = Builder.RbBuilder.add_glasses(_doll(DOLL[""]).get_meta("rig"))
	if gl == null:
		return null
	gl.get_parent().remove_child(gl)
	var root := Node3D.new()
	root.add_child(gl)
	_frame(root, [LOOK["glasses"][0] * Vector3(-1, 1, -1), LOOK["glasses"][1]], false, CONTEXT.get("glasses", 0.0))
	return root

func _doll(id: String) -> Node3D:
	if not _dolls.has(id):
		var app = App.new()
		for i in Rocketbox.MODELS.size():
			if Rocketbox.MODELS[i]["id"] == id:
				app.model = i
				app.frame = Rocketbox.MODELS[i]["frame"]
		var n: Node3D = Builder.new().build(app)
		n.visible = false
		n.process_mode = Node.PROCESS_MODE_DISABLED
		_vp.add_child(n)
		_dolls[id] = n
	return _dolls[id]

## Kleding zonder iemand erin. Stoffen liggen op hetzelfde pak, van dichtbij.
func _clothes(id: String, pattern: int) -> Node3D:
	for fr in Cat.OUTFITS:
		for i in Cat.OUTFITS[fr].size():
			if Cat.OUTFITS[fr][i]["id"] != id or not Body.available(fr, i + 1):
				continue
			var known: bool = Head._res.has("outfit_" + id)
			var o := Head.data("outfit_" + id)
			if o.is_empty():
				return null
			var mesh := ArrayMesh.new()
			for u in o["surf"]:
				Body._surface(mesh, u, [1, 1, 0.0], u["name"])
			if not known:
				Head._res.erase("outfit_" + id)      # alleen bewaren wat iemand draagt
			var mats := Body.outfit_mats({"outfit": i + 1, "outfit_color": 2 if pattern > 0 else 0, "pattern": pattern}, fr)
			var mi := MeshInstance3D.new()
			mi.mesh = mesh
			for s in mesh.get_surface_count():
				mi.set_surface_override_material(s, mats[mesh.surface_get_name(s)])
			var root := Node3D.new()
			root.add_child(mi)
			if pattern > 0:
				_aim(Vector3(0.1, 1.2, 0.1), Vector3(0.25, 0.05, 1), 0.12 if pattern == 3 else 0.26)
			else:
				_aim(Vector3(0, 1.13, 0), Vector3(0.3, 0.06, 1), 0.74)
			return root
	return null

## Camera op `at`, zo ver dat er `height` meter in beeld past.
func _aim(at: Vector3, dir: Vector3, height: float) -> void:
	var d := height * 0.5 / tan(deg_to_rad(FOV * 0.5))
	_cam.look_at_from_position(at + dir.normalized() * d, at, Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.FORWARD)

## Past de camera om de punten heen. one: van een paar alleen het linker. min_h: minimale kijkhoogte in meters
## (context van het lichaam eromheen, R2-107).
func _frame(root: Node3D, look: Array, one := false, min_h := 0.0) -> void:
	var pts := PackedVector3Array()
	for mi: MeshInstance3D in root.find_children("*", "MeshInstance3D", true, false):
		var at := Transform3D.IDENTITY
		var n: Node = mi
		while n != root and n is Node3D:
			at = (n as Node3D).transform * at
			n = n.get_parent()
		for s in mi.mesh.get_surface_count():
			var v: PackedVector3Array = mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for i in range(0, v.size(), maxi(1, v.size() / 3000)):
				var p := at * v[i]
				if not one or p.x > 0.0:
					pts.append(p)
	if pts.is_empty():
		return
	_aim(Vector3.ZERO, look[0], 1.0)
	var inv := _cam.transform.basis.inverse()
	var lo := Vector3.INF
	var hi := -Vector3.INF
	for p in pts:
		var q := inv * p
		lo = lo.min(q)
		hi = hi.max(q)
	var h := maxf(maxf(hi.y - lo.y, (hi.x - lo.x) * SIZE.y / SIZE.x) / float(look[1]), min_h)
	_aim(_cam.transform.basis * ((lo + hi) * 0.5), look[0], h)

# ------------------------------------------------------------------ bewegingen

func _gesture(dt: float) -> void:
	if not _move.is_empty():
		if _stage._queue.is_empty():             # begonnen (na het opbouwen wacht het podium even)
			_t -= dt
		if _t > 0.0:
			return
		# dit beeld staat al op het scherm van het podium
		_keep(_move["id"], _stage._vp)
		made.emit(_move["id"])
		_move = {}
		_stage.stop()
		_t = REST
		return
	if _moves.is_empty():
		return
	_t -= dt
	if _t > 0.0:
		return
	var it: Dictionary = _moves.pop_front()
	if _pics.has(it["id"]):
		return
	if _stage == null:
		_stage = Stage.new()
		add_child(_stage)
		_stage.visible = false
		_stage.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_stage.size = Vector2(SIZE) / get_viewport().get_stretch_transform().get_scale()
		_stage.set_running(true)
	_move = it
	_stage.show_look(_app, _view(it))
	_stage.actor.set_meta("silent", true)
	_stage._snap = true
	var e := L.emote_of(it)
	_stage.play(e, 2)
	_t = MOMENT.get(it["data"]["emote"], float(L.Social.emote(e).get("secs", 2.0)) * 0.4)

## Dichterbij dan in de store zelf: de kaart is klein.
static func _view(it: Dictionary) -> String:
	var v := L.view_of(it)
	if it["data"]["emote"] in ["nod", "shake"]:
		return "card_head"
	return {"trick": "card_trick", "felt": "card_felt", "win": "card_win"}.get(v, "card_emote")

func _end_moves() -> void:
	_move = {}
	if _stage != null:
		_stage.set_running(false)
		_stage.queue_free()
		_stage = null
