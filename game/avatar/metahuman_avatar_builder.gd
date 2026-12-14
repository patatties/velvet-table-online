extends "avatar_builder.gd"
## MetaHumanAvatarBuilder: bouwt een Epic MetaHuman (proef) uit res://assets_private/metahuman/<id>/<id>.scn, gemaakt
## door tools/import_metahuman.gd. Zelfde uitvoer als RocketboxAvatarBuilder (Node3D, kijkt naar -Z, meta "rig",
## "frame", "person"), dus AvatarActor (mocap, gebaren, IK, blik, ademhaling) werkt ongewijzigd.
## Zonder assets: build_id() geeft null en de aanroeper gebruikt Rocketbox.
##
## Materialen (op runtime, per grafische kwaliteit):
##   huid (hoofd en lichaam): StandardMaterial3D met subsurface scattering in skin-modus (Forward+), SRMF-textuur:
##     G = roughness; scatter-map als SSS-sterkte; UE-normal maps (groen omgedraaid bij import)
##   ogen: glanzende laag (clearcoat), "eyeshell" als dunne natte laag, "eyeEdge" als zachte schaduw in de ooghoek
##   wimpers/wenkbrauwen/haar: alpha-scissor met alpha-to-coverage (MSAA) of alpha-hash, haar met anisotropie
## Zonder texturen (het archetype) krijgen huid/ogen/tanden vaste kleuren.

const Catalog = preload("metahuman_catalog.gd")
const MhRig = preload("metahuman_rig.gd")
const RbRig = preload("rocketbox_rig.gd")
const Graphics = preload("res://game/graphics.gd")

const SKIN_TONE := Color(0.72, 0.53, 0.45)

static var _scenes := {}
static var _mats := {}

## Kwaliteit: -1 = volg Graphics.current (0 = Laag: geen SSS, lagere LOD).
var quality := -1

static func available(id: String) -> bool:
	return Catalog.available(id)

func build(app) -> Node3D:
	var id := Catalog.first_available()
	return build_id(app, id) if id != "" else null

## Bouwt MetaHuman `id` met de naam/het temperament van `app`. null als de assets ontbreken.
func build_id(app, id: String) -> Node3D:
	if not Catalog.available(id):
		return null
	if not _scenes.has(id):
		_scenes[id] = load(Catalog.scene_path(id))
	var ps: PackedScene = _scenes[id]
	if ps == null:
		return null
	var e := Catalog.entry(id)
	var root := Node3D.new()
	root.name = "Avatar_" + (str(app.name) if app != null else id)
	var inst: Node3D = ps.instantiate()
	root.add_child(inst)
	var skel: Skeleton3D = inst.get_node("Skeleton3D")
	var head: MeshInstance3D = skel.get_node_or_null("Head")
	var q := quality if quality >= 0 else Graphics.current
	var lite := q <= 0
	var mats := _materials(id, lite)
	for c in skel.get_children():
		if c is MeshInstance3D:
			_apply(c, mats)
			c.lod_bias = 0.6 if lite else 1.0
		for cc in c.get_children():
			if cc is MeshInstance3D:
				_apply(cc, mats)
	var rig = MhRig.create_mh(root, skel, head)
	root.set_meta("rig", rig)
	root.set_meta("person", str(app.name) if app != null else e.get("name", id))
	root.set_meta("model_id", id)
	root.set_meta("frame", e.get("frame", "m"))
	root.set_meta("metahuman", true)
	var sync = RbRig.Sync.new()
	sync.rig = rig
	root.add_child(sync)
	rig.set_stance(true)
	rig.set_lids(0.82)
	rig.set_brows(0.0, 0.0)
	rig.set_mouth(0.15, 0.0, 0.0)
	rig.sync()
	return root

## Materiaal per oppervlak (op naam van het oppervlak of van de mesh).
static func _apply(mi: MeshInstance3D, mats: Dictionary) -> void:
	var m: Mesh = mi.mesh
	if m == null:
		return
	for s in m.get_surface_count():
		var sn: String = (m as ArrayMesh).surface_get_name(s) if m is ArrayMesh else ""
		var key := _surface_key(String(mi.name), sn)
		if mats.has(key):
			mi.set_surface_override_material(s, mats[key])

static func _surface_key(node: String, surf: String) -> String:
	var s := surf.to_lower()
	var n := node.to_lower()
	if s.begins_with("eyeleft") or s.begins_with("eyeright"):
		return "eye"
	for k in ["teeth", "eyeshell", "eyelashes", "eyeedge"]:
		if s.begins_with(k):
			return k
	if s == "head":
		return "head"
	if n.contains("hair") or s.contains("hair"):
		return "hair"
	if n.contains("brow") or s.contains("brow") or n.contains("beard") or n.contains("mustache"):
		return "brows"
	if n.contains("outfit") or n.contains("cloth") or n.contains("shirt") or n.contains("suit") or s.contains("outfit"):
		return "outfit"
	if n == "body" or s.begins_with("body"):
		return "body"
	return "body"

static func _tex(dir: String, n: String) -> Texture2D:
	var p := dir + n + ".webp"
	return load(p) if ResourceLoader.exists(p) else null

static func _skin(dir: String, part: String, lite: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	var col := _tex(dir, part + "_color")
	if col != null:
		m.albedo_texture = col
	else:
		m.albedo_color = SKIN_TONE
	var nrm := _tex(dir, part + "_normal")
	if nrm != null:
		m.normal_enabled = true
		m.normal_texture = nrm
		m.normal_scale = 1.0
	var srmf := _tex(dir, part + "_srmf")
	if srmf != null:
		m.roughness_texture = srmf
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		m.roughness = 1.0
	else:
		m.roughness = 0.55
	m.metallic_specular = 0.45
	if not lite:
		m.subsurf_scatter_enabled = true
		m.subsurf_scatter_skin_mode = true
		m.subsurf_scatter_strength = 0.55 if part == "head" else 0.4
		var sc := _tex(dir, part + "_scatter")
		if sc != null:
			m.subsurf_scatter_texture = sc
	return m

static func _alpha_card(tex: Texture2D, col: Color, aniso: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	if tex != null:
		m.albedo_texture = tex
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	# alpha-to-coverage als MSAA aan staat, anders alpha-hash (ruis die TAA/FXAA gladstrijkt); nooit alpha-blend
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.35
	m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	m.roughness = 0.45
	if aniso > 0.0:
		m.anisotropy_enabled = true
		m.anisotropy = aniso
	return m

## Materialen per personage, gedeeld tussen exemplaren.
static func _materials(id: String, lite: bool) -> Dictionary:
	var key := id + ("|lite" if lite else "")
	if _mats.has(key):
		return _mats[key]
	var dir := Catalog.dir_of(id)
	var d := {}
	d["head"] = _skin(dir, "head", lite)
	d["body"] = _skin(dir, "body", lite)
	var eye := StandardMaterial3D.new()
	var et := _tex(dir, "eye_color")
	if et != null:
		eye.albedo_texture = et
	else:
		eye.albedo_texture = _iris_fallback()   # zonder export-textuur: getekende iris (UV-midden = iris)
	eye.roughness = 0.12
	eye.clearcoat_enabled = true
	eye.clearcoat = 1.0
	eye.clearcoat_roughness = 0.03
	d["eye"] = eye
	var shell := StandardMaterial3D.new()          # natte laag over oog en ooglid
	shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell.albedo_color = Color(1, 1, 1, 0.04)
	shell.roughness = 0.02
	shell.metallic_specular = 0.9
	d["eyeshell"] = shell
	var edge := StandardMaterial3D.new()           # zachte schaduw in de ooghoeken (eye occlusion)
	edge.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	edge.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	edge.albedo_color = Color(0.08, 0.04, 0.03, 0.18)
	d["eyeedge"] = edge
	var teeth := StandardMaterial3D.new()
	var tt := _tex(dir, "teeth_color")
	if tt != null:
		teeth.albedo_texture = tt
	else:
		teeth.albedo_color = Color(0.86, 0.82, 0.74)
	teeth.roughness = 0.35
	d["teeth"] = teeth
	var lash_tex := _tex(dir, "eyelashes")
	var lashes := _alpha_card(lash_tex, Color(0.05, 0.035, 0.03), 0.0)
	if lash_tex == null:
		lashes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lashes.albedo_color = Color(0.05, 0.035, 0.03, 0.0)   # zonder textuur onzichtbaar (UE verbergt ze ook)
	d["eyelashes"] = lashes
	d["hair"] = _alpha_card(_tex(dir, "hair"), Color(1, 1, 1), 0.65)
	if _tex(dir, "hair_normal") != null:
		d["hair"].normal_enabled = true
		d["hair"].normal_texture = _tex(dir, "hair_normal")
	d["brows"] = _alpha_card(_tex(dir, "brows"), Color(1, 1, 1), 0.4)
	var outfit := StandardMaterial3D.new()
	var ot := _tex(dir, "outfit_color")
	if ot != null:
		outfit.albedo_texture = ot
	else:
		outfit.albedo_color = Color(0.06, 0.06, 0.07)
	var on := _tex(dir, "outfit_normal")
	if on != null:
		outfit.normal_enabled = true
		outfit.normal_texture = on
	outfit.roughness = 0.8
	d["outfit"] = outfit
	_mats[key] = d
	return d

## Radiale iris-textuur (pupil, bruine iris, donkere rand, oogwit) voor modellen zonder oogtextuur.
static func _iris_fallback() -> Texture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.07, 0.085, 0.17, 0.2, 0.24, 1.0])
	g.colors = PackedColorArray([Color(0.02, 0.02, 0.02), Color(0.02, 0.02, 0.02), Color(0.27, 0.16, 0.08),
		Color(0.36, 0.24, 0.12), Color(0.1, 0.07, 0.05), Color(0.82, 0.79, 0.75), Color(0.86, 0.83, 0.79)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 256
	t.height = 256
	return t

static func clear_cache() -> void:
	_mats.clear()
