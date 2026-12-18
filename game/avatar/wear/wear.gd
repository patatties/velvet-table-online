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

## `made`: passing van het vorige lichaam (meta "wear_made"), voor tijdens het slepen aan een schuif: die scheelt het meten.
static func dress(root: Node3D, app, made := {}) -> Node3D:
	if app != null and root != null:
		var w := looks(app)
		if not w.is_empty():
			put(root, w, made)
	return root

## Is iets op deze plek bij dit personage te zien? Niet bij een ketting onder een dichtgeknoopt overhemd, en niet bij
## oorbellen onder haar dat over de oren valt. De store meldt dat voor de koop.
static func fits(root: Node3D, slot: String) -> bool:
	var rig = root.get_meta("rig", null)
	if rig == null or not "skel" in rig or rig.face == null:
		return false
	match slot:
		"necklace": return OnBody.neck_free(Fit.new(rig), _body_id(root))
		"earrings":
			var fit := Fit.new(rig)
			return fit.ear(1.0)["ok"] or fit.ear(-1.0)["ok"]
	return true

## Trekt {plek: look} aan. Los van AvatarAppearance, ook voor de etalage in de store.
static func put(root: Node3D, w: Dictionary, old := {}) -> MeshInstance3D:
	var rig = root.get_meta("rig", null)
	if rig == null or not "skel" in rig or rig.face == null:
		return null                        # procedureel personage: geen maten
	var skel: Skeleton3D = rig.skel
	var made: Dictionary = old if old.get("w", {}) == w else {}
	if made.is_empty():
		var key := _key(skel, w)
		if not _made.has(key):
			while _made.size() >= KEEP:
				_made.erase(_made.keys()[0])
			_made[key] = _make(root, rig, w)
		made = _made[key]
	root.set_meta("wear_made", made)
	for e in made["hair"]:
		var hm: MeshInstance3D = skel.find_child(e[0], true, false)
		if hm != null and hm.mesh.get_surface_count() == (e[1] as ArrayMesh).get_surface_count():
			Hat.swap(hm, e[1])
	if w.has("glasses"):
		_own_glasses_off(rig.face)
	var hat: MeshInstance3D = null
	if made["hat"] != null:                # los van de rest: bij een groet gaat de hoed mee in de hand (emotes/social.gd)
		hat = _instance(root, "WearHat", made["hat"])
		hat.set_meta("wear_slot", "hat")
		var head := BoneAttachment3D.new()
		head.name = "HatHolder"
		skel.add_child(head)
		head.bone_idx = made["head"]
		head.add_child(hat)
		hat.transform = skel.get_bone_global_rest(made["head"]).affine_inverse()
		# De BoneAttachment3D volgt de botstand pas na een beeld; zet hem meteen op de huidige stand
		# (scheelt een zichtbare sprong en klopt direct in tests).
		var sg = rig._sg if rig.get("_sg") != null else null
		if sg != null and made["head"] >= 0 and made["head"] < sg.size() and sg[made["head"]] != null:
			head.transform = sg[made["head"]]
	rig.dims["hat_on"] = made["hat"] != null      # review R2-053: raakvlak van hand bij hoofd is dan de hoed
	if w.has("gloves"):
		# review R2-044: de huid onder de handschoen iets naar binnen (shader), zodat er op afstand en bij elke
		# detailstand geen huidvlekken door het leer heen komen. Alleen op materialen die de regel kennen.
		for mmi: MeshInstance3D in skel.find_children("*", "MeshInstance3D", true, false):
			if mmi.mesh == null:
				continue
			for s in mmi.mesh.get_surface_count():
				var sm = mmi.get_surface_override_material(s)
				if sm is ShaderMaterial and (sm as ShaderMaterial).shader != null:
					# alleen op shaders die de uniform echt hebben (skin-shaders; niet op kleding of haar)
					for u in (sm as ShaderMaterial).shader.get_shader_uniform_list():
						if String(u.get("name", "")) == "glove_hide":
							(sm as ShaderMaterial).set_shader_parameter("glove_hide", 0.0026)
							break
	if made["mesh"] == null:
		return hat
	var mi := _instance(root, "Wear", made["mesh"])
	mi.skin = skel.create_skin_from_rest_transforms()
	skel.add_child(mi)
	mi.skeleton = NodePath("..")
	return mi

static func _instance(root: Node3D, what: String, mesh: ArrayMesh) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = what
	mi.mesh = mesh
	mi.skeleton = NodePath()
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

static func _body_id(root: Node3D) -> String:
	return root.get_meta("outfit", root.get_meta("model_id", ""))

## `fit`: maten die al genomen zijn (de etalage in de store meet haar pop een keer).
static func _make(root: Node3D, rig, w: Dictionary, fit = null) -> Dictionary:
	var parts := {}                       # met eigen maten: niets bewaren
	if fit == null:
		var body := _key(rig.skel, {}) + _body_id(root)
		if body != _parts_body:
			_parts = {}                    # alleen van het laatste lichaam: passen in de store gaat stuk voor stuk
			_parts_body = body
		parts = _parts
	if fit == null and w.keys().any(func(s): return s != "card_guard" and not parts.has(_part_key(s, w))):
		fit = Fit.new(rig)
	var geo := Geo.new()
	for s in SLOTS:
		if not w.has(s):
			continue
		var k := _part_key(s, w)
		if not parts.has(k):
			parts[k] = _part(root, fit, s, w)
		geo.join(parts[k])
	var hk := _part_key("hat", w)
	if w.has("hat") and not parts.has(hk):
		var top := Geo.new()
		var hair := Hat.tuck(fit, Hat.hat(top, fit, w["hat"]))
		parts[hk] = {"mesh": null if top.is_empty() else top.commit(), "hair": hair}
	var hat: Dictionary = parts[hk] if w.has("hat") else {"mesh": null, "hair": []}
	return {"w": w.duplicate(), "mesh": null if geo.is_empty() else geo.commit(), "hat": hat["mesh"], "hair": hat["hair"],
		"head": rig._bi("Bip01 Head")}

const SLOTS := ["glasses", "earrings", "gloves", "watch", "bracelet", "ring", "necklace", "brooch"]
static var _parts := {}           # plek en look -> los stuk, van het lichaam _parts_body
static var _parts_body := ""

## Aan de hand zit alles iets ruimer als er een handschoen onder zit.
static func _part_key(slot: String, w: Dictionary) -> String:
	return "%s|%s|%s" % [slot, w.get(slot, ""), slot in ["watch", "bracelet", "ring"] and w.has("gloves")]

static func _part(root: Node3D, fit, slot: String, w: Dictionary) -> Geo:
	var geo := Geo.new()
	var fem: bool = root.get_meta("frame", "m") == "f"
	var glove := (0.0024 if fit.mh_body else OnHand.GLOVE) if w.has("gloves") else 0.0
	match slot:
		"glasses": OnHead.glasses(geo, fit, w[slot])
		"earrings": OnHead.earrings(geo, fit, w[slot])
		"gloves": OnHand.gloves(geo, fit, w[slot])
		"watch": OnHand.watch(geo, fit, w[slot], fem, glove)
		"bracelet": OnHand.bracelet(geo, fit, w[slot], glove)
		"ring": OnHand.ring(geo, fit, w[slot], fem, glove)
		"necklace":
			if OnBody.neck_free(fit, _body_id(root)):
				OnBody.necklace(geo, fit, w[slot])
		"brooch": OnBody.brooch(geo, fit, w[slot])
	return geo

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
