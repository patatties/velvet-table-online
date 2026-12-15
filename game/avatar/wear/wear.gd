extends RefCounted
## Wear: kleedt een gebouwd personage aan met de accessoires uit AvatarAppearance.extra(). De builder roept aan het einde
## alleen `Wear.dress(root, app)` aan. Alles zit in een mesh "Wear" onder het skelet (zie wear_geo.gd) en wordt op maat
## gemaakt uit het uiteindelijke hoofd en lichaam (wear_fit.gd). Kaartbeschermers liggen op tafel: card_guards.gd.

const ItemCatalog = preload("res://game/store/item_catalog.gd")
const Fit = preload("wear_fit.gd")
const Geo = preload("wear_geo.gd")
const OnHead = preload("wear_head.gd")
const OnHand = preload("wear_hand.gd")
const OnBody = preload("wear_body.gd")
const Hat = preload("wear_hat.gd")

const KEEP := 16
static var _mats := {}
static var _made := {}            # sleutel -> {mesh, hair: [[naam, mesh]]}; oudste eerst

static func material(surf: String) -> ShaderMaterial:
	if not _mats.has(surf):
		var m := ShaderMaterial.new()
		m.shader = load("res://game/avatar/wear/%s.gdshader" % ("wear" if surf == "wear" else "wear_lens"))
		_mats[surf] = m
	return _mats[surf]

static func look_of(app, slot: String) -> String:
	return ItemCatalog.by_n(app.extra(slot)).get("data", {}).get("look", "")

## {plek: look} van alles wat op het lichaam zit.
static func looks(app) -> Dictionary:
	var o := {}
	for slot in ItemCatalog.SLOTS:
		var l := look_of(app, slot)
		if l != "" and slot != "card_guard":
			o[slot] = l
	return o

static func dress(root: Node3D, app) -> Node3D:
	if app != null and root != null:
		var w := looks(app)
		if not w.is_empty():
			put(root, w)
	return root

## Past dit bij dit personage? Een ketting onder een dichtgeknoopt overhemd is niet te zien; de store kan dat zo melden.
static func fits(root: Node3D, slot: String) -> bool:
	var rig = root.get_meta("rig", null)
	if rig == null or not "skel" in rig:
		return false
	return slot != "necklace" or OnBody.neck_free(Fit.new(rig), root.get_meta("model_id", ""))

## Trekt {plek: look} aan. Los van AvatarAppearance, ook voor de etalage in de store.
static func put(root: Node3D, w: Dictionary) -> MeshInstance3D:
	var rig = root.get_meta("rig", null)
	if rig == null or not "skel" in rig or rig.face == null:
		return null                        # procedureel personage: geen maten
	var skel: Skeleton3D = rig.skel
	var key := _key(skel, w)
	if not _made.has(key):
		while _made.size() >= KEEP:
			_made.erase(_made.keys()[0])
		_made[key] = _make(root, rig, w)
	var made: Dictionary = _made[key]
	for e in made["hair"]:
		Hat.swap(skel.find_child(e[0], true, false), e[1])
	if w.has("glasses"):
		_own_glasses_off(rig.face)
	if made["mesh"] == null:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "Wear"
	mi.mesh = made["mesh"]
	mi.skin = skel.create_skin_from_rest_transforms()
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	for s in mi.mesh.get_surface_count():
		mi.set_surface_override_material(s, material((mi.mesh as ArrayMesh).surface_get_name(s)))
	if root.has_meta("metahuman"):         # zelfde gezichtslicht als het hoofd eronder
		mi.set_meta("extra_layers", 1 << 11)
		mi.layers |= 1 << 11
	return mi

static func _key(skel: Skeleton3D, w: Dictionary) -> String:
	var k := []
	for mi: MeshInstance3D in skel.find_children("*", "MeshInstance3D", true, false):
		k.append(mi.mesh.get_instance_id() if mi.mesh != null else 0)
	var r := []
	for b in skel.get_bone_count():
		r.append(skel.get_bone_rest(b))
	return "%s|%d|%s" % [k, hash(r), w]

static func _make(root: Node3D, rig, w: Dictionary) -> Dictionary:
	var fit := Fit.new(rig)
	var geo := Geo.new()
	var fem: bool = root.get_meta("frame", "m") == "f"
	var glove := (0.0024 if fit.mh_body else OnHand.GLOVE) if w.has("gloves") else 0.0
	var hair: Array = []
	if w.has("glasses"):
		OnHead.glasses(geo, fit, w["glasses"])
	if w.has("earrings"):
		OnHead.earrings(geo, fit, w["earrings"])
	if w.has("hat"):
		hair = Hat.tuck(fit, Hat.hat(geo, fit, w["hat"]))
	if w.has("gloves"):
		OnHand.gloves(geo, fit, w["gloves"])
	if w.has("watch"):
		OnHand.watch(geo, fit, w["watch"], fem, glove)
	if w.has("bracelet"):
		OnHand.bracelet(geo, fit, w["bracelet"], glove)
	if w.has("ring"):
		OnHand.ring(geo, fit, w["ring"], fem, glove)
	if w.has("necklace") and OnBody.neck_free(fit, root.get_meta("model_id", "")):
		OnBody.necklace(geo, fit, w["necklace"])
	if w.has("brooch"):
		OnBody.brooch(geo, fit, w["brooch"])
	return {"mesh": null if geo.is_empty() else geo.commit(), "hair": hair}

static var _none: StandardMaterial3D

## Een Rocketbox-personage heeft een eigen bril in de hoofdmesh: die gaat af voor een bril uit de store.
static func _own_glasses_off(head: MeshInstance3D) -> void:
	for s in head.mesh.get_surface_count():
		if head.mesh is ArrayMesh and (head.mesh as ArrayMesh).surface_get_name(s) == "glasses":
			if _none == null:
				_none = StandardMaterial3D.new()
				_none.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				_none.alpha_scissor_threshold = 1.0
				_none.albedo_color = Color(0, 0, 0, 0)
			head.set_surface_override_material(s, _none)
