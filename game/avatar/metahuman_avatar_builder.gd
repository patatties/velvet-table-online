extends "avatar_builder.gd"
## MetaHumanAvatarBuilder: bouwt een Epic MetaHuman (proef) uit res://assets_private/metahuman/<id>/<id>.scn, gemaakt
## door tools/import_metahuman.gd. Zelfde uitvoer als RocketboxAvatarBuilder (Node3D, kijkt naar -Z, meta "rig",
## "frame", "person"), dus AvatarActor (mocap, gebaren, IK, blik, ademhaling) werkt ongewijzigd.
## Zonder assets: build_id() geeft null en de aanroeper gebruikt Rocketbox.
##
## Materialen (op runtime, per grafische kwaliteit):
##   hoofd: metahuman_skin.gdshader (SSS, occlusie en haarlijn per vertex); op Laag een StandardMaterial3D
##   lichaam (alleen zonder Rocketbox-lichaam): StandardMaterial3D met subsurface scattering en SRMF-textuur
##   ogen: glanzende laag (clearcoat), "eyeshell" (natte laag) onzichtbaar, "eyeEdge" als zachte schaduw in de ooghoek
##   haar: de haarshaders van Rocketbox (scissor-kern + zachte randpas), zodat het kapsel bij de buren past
##   wimpers/wenkbrauwen: alpha-blend (dunne kaarten vlak op de huid; scissor geeft zwarte blokjes en losse puntjes)
## Licht: key en rim die alleen het hoofd raken (FACE_LAYER), zie _face_lights.
## Zonder texturen (het archetype) krijgen huid/ogen/tanden vaste kleuren.

const Catalog = preload("metahuman_catalog.gd")
const MhRig = preload("metahuman_rig.gd")
const RbRig = preload("rocketbox_rig.gd")
const Graphics = preload("res://game/graphics.gd")

const SKIN_SHADER := "res://game/shaders/metahuman_skin.gdshader"
const HAIR_SHADER := "res://game/shaders/metahuman_hair.gdshader"
const HAIR_FRINGE_SHADER := "res://game/shaders/metahuman_hair_fringe.gdshader"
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
				_shrink_helmet(cc)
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

## Dekking van de wenkbrauwkaarten (er liggen er meerdere over elkaar; 1.0 geeft een dichte, getekende balk).
const BROW_ALPHA := 0.6

## Renderlaag voor het MetaHuman-hoofd: het gezichtslicht raakt alleen deze laag (niet de buren, het pak of de scène).
const FACE_LAYER := 1 << 11

## Zachte key (schuin van voren boven, warm) en rim (schuin van achteren, koel) voor het gezicht. Geen schaduwen: de
## occlusie zit in de vertexkleur. Coördinaten in de ruimte van het personage (kijkt naar -Z, zittend hoofd op ~1,2 m).
static func _face_lights(root: Node3D) -> void:
	for l in [["FaceKey", Vector3(-0.75, 1.95, -0.85), Color(1.0, 0.93, 0.85), KEY_ENERGY, 0.35],
			["FaceRim", Vector3(0.6, 1.85, 0.75), Color(0.82, 0.9, 1.0), RIM_ENERGY, 0.6]]:
		var s := SpotLight3D.new()
		s.name = l[0]
		s.transform = Transform3D(Basis.looking_at(Vector3(0, 1.2, -0.05) - l[1], Vector3.UP), l[1])
		s.light_color = l[2]
		s.light_energy = l[3]
		s.light_specular = l[4]
		s.light_size = 0.15
		s.spot_range = 2.2
		s.spot_angle = 24.0
		s.spot_angle_attenuation = 0.8
		s.shadow_enabled = false
		s.light_volumetric_fog_energy = 0.0
		s.light_cull_mask = FACE_LAYER
		root.add_child(s)

const KEY_ENERGY := 0.6
const RIM_ENERGY := 0.8

## Hoofd, haar en ogen op FACE_LAYER (avatar_actor neemt "extra_layers" mee als hij de lagen zet).
static func _on_face_layer(mi: MeshInstance3D) -> void:
	mi.set_meta("extra_layers", FACE_LAYER)
	mi.layers |= FACE_LAYER

## Schaduw van het kapsel komt van de dichte helm; kaarten, wenkbrauwen en wimpers in elke schaduwpas tekenen kost
## alleen tijd (21k driehoeken x 4 zon-splits + spot).
static func _shadow_mode(mi: MeshInstance3D) -> void:
	var n := String(mi.name).to_lower()
	if n.contains("brow") or (n.contains("hair") and not n.contains("helmet")):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

## Haarhelm een fractie naar binnen (om het midden van de helm), zodat de haarkaarten er altijd boven liggen.
const HELMET_SHRINK := 0.955
## Haarhelm tonen (standaard). VT_MH_HELMET=0 verbergt hem: alleen voor vergelijkingsscreenshots.
static var USE_HELMET := OS.get_environment("VT_MH_HELMET") != "0"

static func _shrink_helmet(mi: MeshInstance3D) -> void:
	if mi.mesh == null or not String(mi.name).to_lower().contains("helmet"):
		return
	mi.visible = USE_HELMET
	var c := mi.mesh.get_aabb().get_center()
	mi.transform = mi.transform * Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * HELMET_SHRINK), c - c * HELMET_SHRINK)

static func _surface_key(node: String, surf: String) -> String:
	var s := surf.to_lower()
	var n := node.to_lower()
	if s.begins_with("eyeleft") or s.begins_with("eyeright"):
		return "eye"
	for k in ["teeth", "eyeshell", "eyelashes", "eyeedge"]:
		if s.begins_with(k):
			return k
	if s == "head" or s == "beard" or s == "moustache":
		return s
	if n.contains("helmet") or s.contains("helmet"):
		return "helmet"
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
	# alpha-kaarten staan als .res (eigen dekking-mipmaps, zie tools/import_metahuman.gd), de rest als .webp
	for ext in [".res", ".webp"]:
		var p: String = dir + n + ext
		if ResourceLoader.exists(p):
			return load(p)
	return null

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
		m.roughness = 0.82 if part == "head" else 1.0   # iets meer glans (UE: dubbele specular-lob); anders oogt het gezicht vlak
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
		# doorschijnend rood bij dunne delen (oren, neusvleugels) als er licht achter zit
		m.subsurf_scatter_transmittance_enabled = true
		m.subsurf_scatter_transmittance_color = Color(0.85, 0.3, 0.2)
		m.subsurf_scatter_transmittance_depth = 0.08
		m.subsurf_scatter_transmittance_boost = 0.15
		# micro-detail (UE T_MicroDetail001_N): poriën/fijne rimpels die van dichtbij de "plastic" gladheid breken.
		# Triplanar in objectruimte (geen extra UV-set nodig); detail.a = mengfactor met de normal map van het gezicht.
		var micro := _tex(dir, "skin_micro_normal")
		if micro != null:
			m.detail_enabled = true
			m.detail_normal = micro
			m.detail_albedo = _detail_mix()
			m.detail_blend_mode = BaseMaterial3D.BLEND_MODE_MUL
			m.detail_uv_layer = BaseMaterial3D.DETAIL_UV_2
			m.uv2_triplanar = true
			m.uv2_scale = Vector3.ONE * MICRO_TILING
	return m

## Herhaling van de micro-normal per meter (objectruimte): ~6 mm per tegel.
const MICRO_TILING := 160.0
## Hoe sterk de micro-normal meeweegt (0..1) tegen de normal map van het gezicht.
const MICRO_MIX := 0.3
static var _detail_tex: Texture2D

## Witte 4x4-textuur met alpha = MICRO_MIX: laat de huidkleur ongemoeid (MUL met wit) en stuurt alleen de normal-menging.
static func _detail_mix() -> Texture2D:
	if _detail_tex == null:
		var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		im.fill(Color(1, 1, 1, MICRO_MIX))
		_detail_tex = ImageTexture.create_from_image(im)
	return _detail_tex

## Huid van het hoofd met eigen shader (alles boven Laag).
static func _face_skin(dir: String, hair_col: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SKIN_SHADER)
	m.set_shader_parameter("albedo_tex", _tex(dir, "head_color"))
	m.set_shader_parameter("normal_tex", _tex(dir, "head_normal"))
	m.set_shader_parameter("srmf_tex", _tex(dir, "head_srmf"))
	m.set_shader_parameter("scatter_tex", _tex(dir, "head_scatter"))
	m.set_shader_parameter("micro_tex", _tex(dir, "skin_micro_normal"))
	m.set_shader_parameter("hair_color", hair_col)
	return m

## Haarkaarten (metahuman_hair.gdshaderinc): kern met alpha-scissor, daarna de zachte randen (niet op Laag).
static func _hair_cards(tex: Texture2D, lite: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(HAIR_SHADER)
	var mats := [m]
	if not lite:
		var fringe := ShaderMaterial.new()
		fringe.shader = load(HAIR_FRINGE_SHADER)
		fringe.render_priority = 1
		m.next_pass = fringe
		mats.append(fringe)
	for x in mats:
		x.set_shader_parameter("albedo_tex", tex)
	return m

## Wimpers en wenkbrauwen: dunne kaarten vlak op de huid, alpha-blend zonder diepte.
static func _soft_card(tex: Texture2D, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = col
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.8
	m.metallic_specular = 0.1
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
	var hair_col: Color = Catalog.entry(id).get("hair_color", Color(0.09, 0.062, 0.042))
	d["head"] = _skin(dir, "head", true) if lite or _tex(dir, "head_color") == null else _face_skin(dir, hair_col)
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
	var shell := StandardMaterial3D.new()          # natte laag: onzichtbaar, hij spiegelt de lucht als grijze waas over iris en pupil
	shell.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	shell.albedo_color = Color(1, 1, 1, 0)
	shell.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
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
		teeth.albedo_color = Color(0.5, 0.42, 0.4)      # mondholte: geen eigen occlusie, dus hier donkerder
	else:
		teeth.albedo_color = Color(0.86, 0.82, 0.74)
	teeth.roughness = 0.5
	teeth.metallic_specular = 0.25
	d["teeth"] = teeth
	var lash_tex := _tex(dir, "eyelashes")
	var lashes: StandardMaterial3D
	if lash_tex != null:
		lashes = _soft_card(lash_tex, Color(1, 1, 1, 0.8))
	else:
		lashes = StandardMaterial3D.new()
		lashes.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		lashes.albedo_color = Color(0.05, 0.035, 0.03, 0.0)   # zonder textuur onzichtbaar (UE verbergt ze ook)
	d["eyelashes"] = lashes
	d["hair"] = _hair_cards(_tex(dir, "hair"), lite)
	d["brows"] = _soft_card(_tex(dir, "brows"), Color(1, 1, 1, BROW_ALPHA))
	# haarhelm (UE: verre LOD van het kapsel): dichte, matte laag onder de haarkaarten, zodat de hoofdhuid niet doorschijnt
	var htex := _tex(dir, "hair_helmet")
	var helmet: StandardMaterial3D
	if htex != null:
		# UE-helmtextuur: dekking met rafelige haarlijn, dus geen harde rand op het voorhoofd
		helmet = _alpha_card(htex, Color(1, 1, 1), 0.0)
	else:
		helmet = StandardMaterial3D.new()
		helmet.albedo_color = Catalog.entry(id).get("hair_color", Color(0.05, 0.037, 0.028))
	helmet.roughness = 0.85
	helmet.metallic_specular = 0.2
	helmet.render_priority = -1
	d["helmet"] = helmet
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

# ------------------------------------------------------------------ hybride: MetaHuman-hoofd op een Rocketbox-lichaam

const RbCatalog = preload("rocketbox_catalog.gd")
const RbBuilder = preload("rocketbox_avatar_builder.gd")

## MetaHuman-bot -> Rocketbox-bot. Botten die hier niet staan gaan naar hun dichtstbijzijnde voorouder die er wel staat.
const GRAFT_BONES := {
	"head": "Bip01 Head", "neck_02": "Bip01 Neck", "neck_01": "Bip01 Neck",
	"spine_05": "Bip01 Spine2", "spine_04": "Bip01 Spine2", "spine_03": "Bip01 Spine1",
	"spine_02": "Bip01 Spine", "spine_01": "Bip01 Spine", "pelvis": "Bip01 Pelvis", "root": "Bip01 Pelvis",
	"clavicle_l": "Bip01 L Clavicle", "clavicle_r": "Bip01 R Clavicle",
	"upperarm_l": "Bip01 L UpperArm", "upperarm_r": "Bip01 R UpperArm",
	"FACIAL_L_Eye": "Bip01 LEye", "FACIAL_R_Eye": "Bip01 REye",
}
## Hoofdgrootte t.o.v. ware grootte ("head_scale" in de catalogus). Rocketbox-mannen: kin-kruin 23,1-25,7 cm (gem. 24,3);
## een MetaHuman met haar op ware grootte is ~27 cm en oogt daarnaast te groot.
const HEAD_SCALE := 0.94

static var _grafts := {}          # "mh|rb" -> {"parts": [[naam, ArrayMesh]], "attach": [[naam, Mesh, Transform3D]], "eyes": {...}}
static var _culled := {}          # rb-id -> ArrayMesh (lichaam zonder hoofd)

## Personage voor de tafel: `body` = Rocketbox-id voor de hybride, "mh" = eigen MetaHuman-lichaam, "" = uit de catalogus.
func build_for_table(app, id: String, body := "") -> Node3D:
	var b := body if body != "" else str(Catalog.entry(id).get("body", ""))
	if b != "" and b != "mh":
		var h := build_hybrid(app, id, b)
		if h != null:
			return h
		push_warning("MetaHuman-hybride %s op %s mislukt, eigen lichaam gebruikt" % [id, b])
	return build_id(app, id)

## MetaHuman-hoofd (gezicht met ARKit-blendshapes, ogen, haar, wenkbrauwen) op Rocketbox-lichaam `rb_id` (bv. een pak).
## Het Rocketbox-hoofd verdwijnt; de hals van de MetaHuman loopt onder de kraag door. Skelet, mocap en rig zijn die van
## Rocketbox (RocketboxRig), dus alles werkt als bij een gewoon Rocketbox-personage. null als iets ontbreekt.
func build_hybrid(app, id: String, rb_id: String) -> Node3D:
	if not Catalog.available(id):
		return null
	if not _scenes.has(id):
		_scenes[id] = load(Catalog.scene_path(id))
	var q := quality if quality >= 0 else Graphics.current
	return _hybrid(app, id, _scenes[id], _materials(id, q <= 0), rb_id)

## Het hoofd uit scene `mh_ps` (sleutel `id` voor de cache) met materialen `mats` op Rocketbox-lichaam `rb_id`. Ook gebruikt
## door CreatorAvatarBuilder voor gemengde hoofden.
func _hybrid(app, id: String, mh_ps: PackedScene, mats: Dictionary, rb_id: String) -> Node3D:
	var idx := RbCatalog.index_of(rb_id)
	if not RbCatalog.available(idx):
		return null
	var rb_ps: PackedScene = RbBuilder._scene(idx)
	if rb_ps == null or mh_ps == null:
		return null
	var root := Node3D.new()
	root.name = "Avatar_" + (str(app.name) if app != null else id)
	var model := Node3D.new()
	model.name = "Model"
	model.rotation.y = PI
	root.add_child(model)
	var inst: Node3D = rb_ps.instantiate()
	model.add_child(inst)
	var skel: Skeleton3D = inst.get_node("Skeleton3D")
	var body: MeshInstance3D = skel.get_node("Body")
	var rb_head: MeshInstance3D = skel.get_node("Head")
	var key := id + "|" + rb_id
	if not _grafts.has(key):
		_grafts[key] = _make_graft(mh_ps, skel, float(Catalog.entry(id).get("head_scale", HEAD_SCALE)),
			_collar(body, skel, _image(RbBuilder._tex(RbCatalog.dir_of(idx), "body_color"))))
	var g: Dictionary = _grafts[key]
	if g.is_empty():
		return null
	# oogbotten naar de ogen van de MetaHuman (vóór de skin en de rig: die lezen de rust)
	for en in g["eyes"]:
		var bi := skel.find_bone(en)
		if bi >= 0:
			skel.set_bone_rest(bi, g["eyes"][en])
	skel.reset_bone_poses()
	if not _culled.has(rb_id):
		_culled[rb_id] = _cull_head(body.mesh as ArrayMesh, body.skin, skel, _image(RbBuilder._tex(RbCatalog.dir_of(idx), "body_color")),
			String(RbCatalog.MODELS[idx].get("frame", "m")) == "m", rb_id)
	body.mesh = _culled[rb_id]
	skel.remove_child(rb_head)
	rb_head.free()
	var q := quality if quality >= 0 else Graphics.current
	var lite := q <= 0
	var rbm: Dictionary = RbBuilder._materials(idx, lite)
	var body_mat: ShaderMaterial = rbm["body"].duplicate()
	body.set_surface_override_material(0, body_mat)
	body.lod_bias = 0.6 if lite else 1.0
	var skin := skel.create_skin_from_rest_transforms()
	var face: MeshInstance3D = null
	for part in g["parts"]:
		var mi := MeshInstance3D.new()
		mi.name = part[0]
		mi.mesh = part[1]
		mi.skin = skin
		skel.add_child(mi)
		mi.skeleton = NodePath("..")
		_apply(mi, mats)
		mi.lod_bias = 0.6 if lite else 1.0
		if part[0] == "Head":
			_on_face_layer(mi)
			face = mi
	var hb := skel.find_bone("Bip01 Head")
	for a in g["attach"]:
		var ba := BoneAttachment3D.new()
		ba.name = a[0] + "Attach"
		ba.bone_name = "Bip01 Head"
		skel.add_child(ba)
		var mi := MeshInstance3D.new()
		mi.name = a[0]
		mi.mesh = a[1]
		mi.transform = a[2]
		ba.add_child(mi)
		_apply(mi, mats)
		_shrink_helmet(mi)
		_shadow_mode(mi)
		if not String(mi.name).begins_with("Hair"):      # het koele randlicht geeft op haar grijze banen
			_on_face_layer(mi)
	if not lite:
		_face_lights(root)
	var rig = RbRig.create(root, skel, face)
	rig.set_eye_tuck(0.0015)
	rig.cloth_mats.append(body_mat)
	root.set_meta("rig", rig)
	root.set_meta("body_mat", body_mat)
	root.set_meta("person", str(app.name) if app != null else Catalog.entry(id).get("name", id))
	root.set_meta("model_id", id)
	root.set_meta("frame", RbCatalog.entry(idx).get("frame", "m"))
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

static func _rests(sk: Skeleton3D) -> Array:
	var g: Array = []
	g.resize(sk.get_bone_count())
	for b in sk.get_bone_count():
		var p := sk.get_bone_parent(b)
		g[b] = (g[p] as Transform3D) * sk.get_bone_rest(b) if p >= 0 else sk.get_bone_rest(b)
	return g

## Rekent de MetaHuman-meshes om naar de ruimte en de botten van het Rocketbox-skelet `rsk` (rustpose).
static func _make_graft(mh_ps: PackedScene, rsk: Skeleton3D, s := HEAD_SCALE, collar := []) -> Dictionary:
	var mh: Node3D = mh_ps.instantiate()
	var msk: Skeleton3D = mh.get_node("Skeleton3D")
	var mg := _rests(msk)
	var rg := _rests(rsk)
	var mh_head := msk.find_bone("head")
	var rb_head := rsk.find_bone("Bip01 Head")
	var mel := msk.find_bone("FACIAL_L_Eye")
	var mer := msk.find_bone("FACIAL_R_Eye")
	var rel := rsk.find_bone("Bip01 LEye")
	var rer := rsk.find_bone("Bip01 REye")
	if mh_head < 0 or rb_head < 0 or mel < 0 or mer < 0 or rel < 0 or rer < 0:
		mh.free()
		return {}
	var hm: Vector3 = (mg[mh_head] as Transform3D).origin
	var em: Vector3 = ((mg[mel] as Transform3D).origin + (mg[mer] as Transform3D).origin) * 0.5
	var hr: Vector3 = (rg[rb_head] as Transform3D).origin
	var er: Vector3 = ((rg[rel] as Transform3D).origin + (rg[rer] as Transform3D).origin) * 0.5
	var fm := Vector3(em.x - hm.x, 0, em.z - hm.z).normalized()
	var fr := Vector3(er.x - hr.x, 0, er.z - hr.z).normalized()
	var yaw := atan2(fm.x, fm.z) - atan2(fr.x, fr.z)
	var basis := Basis(Vector3.UP, -yaw).scaled(Vector3(s, s, s))
	# ogen op de plek van de Rocketbox-ogen: dan klopt ook de kinhoogte boven de kraag
	var xf := Transform3D(basis, er - basis * em)
	# botten: MetaHuman-index -> Rocketbox-index
	var remap := PackedInt32Array()
	remap.resize(msk.get_bone_count())
	for b in msk.get_bone_count():
		var c := b
		var t := -1
		while c >= 0 and t < 0:
			var nm := msk.get_bone_name(c)
			if GRAFT_BONES.has(nm):
				t = rsk.find_bone(GRAFT_BONES[nm])
			c = msk.get_bone_parent(c)
		remap[b] = t if t >= 0 else rb_head
	var out := {"parts": [], "attach": [], "eyes": {}}
	for pair in [[rel, mel], [rer, mer]]:
		var rp := rsk.get_bone_parent(pair[0])
		var glob := Transform3D((rg[pair[0]] as Transform3D).basis, xf * (mg[pair[1]] as Transform3D).origin)
		out["eyes"][rsk.get_bone_name(pair[0])] = (rg[rp] as Transform3D).affine_inverse() * glob
	var rot := basis.orthonormalized()
	for c in msk.get_children():
		if c is MeshInstance3D and c.name != "Body" and not String(c.name).to_lower().contains("outfit"):
			out["parts"].append([String(c.name), _graft_mesh((c as MeshInstance3D).mesh as ArrayMesh, xf, rot, remap, collar)])
		elif c is BoneAttachment3D:
			var hg: Transform3D = mg[msk.find_bone((c as BoneAttachment3D).bone_name)]
			for cc in c.get_children():
				if cc is MeshInstance3D:
					var t: Transform3D = (rg[rb_head] as Transform3D).affine_inverse() * xf * hg * (cc as MeshInstance3D).transform
					out["attach"].append([String(cc.name), (cc as MeshInstance3D).mesh, t])
	mh.free()
	return out

## De hals sluit aan op de kraag van het lichaam: op kraaghoogte volgt hij de kraagrand (NECK_GAP erbinnen) en dezelfde
## botten, en dat loopt over NECK_BLEND naar boven uit. Zo prikt hij er bij een gedraaid hoofd niet doorheen (rafels)
## en valt er geen gat. Wat onder de rand zit, past binnen de kraag.
const NECK_GAP := 0.0015
const NECK_BLEND := 0.045
const COLLAR_BINS := 36

## Kraagrand van het overhemd in rust: per hoek om de hals [straal, hoogte, botten {index: gewicht}], plus het midden (z).
## Leeg als er geen lichte kraag is.
static func _collar(body: MeshInstance3D, sk: Skeleton3D, albedo: Image) -> Array:
	var nk := sk.find_bone("Bip01 Neck")
	if albedo == null or body.skin == null or nk < 0:
		return []
	var g := _rests(sk)
	var bones := PackedInt32Array()
	for i in body.skin.get_bind_count():
		var b := sk.find_bone(body.skin.get_bind_name(i)) if String(body.skin.get_bind_name(i)) != "" else body.skin.get_bind_bone(i)
		bones.append(b)
	var a := (body.mesh as ArrayMesh).surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var nb := bo.size() / maxi(v.size(), 1)
	var rest := _rest_verts(a, body.skin, sk, g)
	var o: Vector3 = (g[nk] as Transform3D).origin
	var pts := []
	var z0 := INF
	var z1 := -INF
	for k in v.size():
		var p := rest[k]
		if p.y < o.y - 0.008 or Vector2(p.x, p.z - o.z).length() > 0.1:
			continue
		var c := albedo.get_pixel(int(fposmod(uv[k].x, 1.0) * (albedo.get_width() - 1)), int(fposmod(uv[k].y, 1.0) * (albedo.get_height() - 1)))
		if c.b < 0.6 or c.r - c.b > 0.1:
			continue
		var w := {}
		for j in nb:
			if we[k * nb + j] > 0.0:
				var bn := bones[bo[k * nb + j]]
				w[bn] = w.get(bn, 0.0) + we[k * nb + j]
		pts.append([p, w])
		z0 = minf(z0, p.z)
		z1 = maxf(z1, p.z)
	if pts.size() < 12:
		return []
	var mid := (z0 + z1) * 0.5
	# per hoek de hoogste kraagpunten; daarvan de binnenste
	var bins := []
	for b in COLLAR_BINS:
		var ang := (b + 0.5) / COLLAR_BINS * TAU - PI
		var top := -INF
		var near := []
		for p in pts:
			var d := absf(angle_difference(atan2(p[0].x, p[0].z - mid), ang))
			if d < TAU / COLLAR_BINS * 1.3:
				near.append(p)
				top = maxf(top, p[0].y)
		var best := []
		for p in near:
			var r := Vector2(p[0].x, p[0].z - mid).length()
			if p[0].y > top - 0.005 and (best.is_empty() or r < best[0]):
				best = [r, top, p[1]]
		bins.append(best)
	for b in COLLAR_BINS:                            # lege hoeken: de dichtstbijzijnde gevulde
		var d := 1
		while (bins[b] as Array).is_empty() and d < COLLAR_BINS:
			for q in [posmod(b - d, COLLAR_BINS), (b + d) % COLLAR_BINS]:
				if (bins[b] as Array).is_empty() and not (bins[q] as Array).is_empty():
					bins[b] = bins[q]
			d += 1
	return [mid, bins]

## Kraag op hoek `ang`: [straal, hoogte, botten], vloeiend tussen de vakken.
static func _collar_at(collar: Array, ang: float) -> Array:
	var f := fposmod((ang + PI) / TAU * COLLAR_BINS - 0.5, float(COLLAR_BINS))
	var a: Array = collar[1][int(f) % COLLAR_BINS]
	var b: Array = collar[1][(int(f) + 1) % COLLAR_BINS]
	var t := f - floorf(f)
	var w := {}
	for k in a[2]:
		w[k] = w.get(k, 0.0) + a[2][k] * (1.0 - t)
	for k in b[2]:
		w[k] = w.get(k, 0.0) + b[2][k] * t
	return [lerpf(a[0], b[0], t), lerpf(a[1], b[1], t), w]

## Mengt de botgewichten van vertex k voor `t` naar `w` ({bot: gewicht}); houdt de zwaarste `nb` over.
static func _blend_weights(bo: PackedInt32Array, we: PackedFloat32Array, k: int, nb: int, w: Dictionary, t: float) -> void:
	var m := {}
	for j in nb:
		m[bo[k * nb + j]] = m.get(bo[k * nb + j], 0.0) + we[k * nb + j] * (1.0 - t)
	for b in w:
		m[b] = m.get(b, 0.0) + w[b] * t
	var keys := m.keys()
	keys.sort_custom(func(x, y): return m[x] > m[y])
	var tot := 0.0
	for j in mini(nb, keys.size()):
		tot += m[keys[j]]
	for j in nb:
		bo[k * nb + j] = keys[j] if j < keys.size() else 0
		we[k * nb + j] = m[keys[j]] / tot if j < keys.size() else 0.0

static func _graft_mesh(src: ArrayMesh, xf: Transform3D, rot: Basis, remap: PackedInt32Array, collar := []) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.blend_shape_mode = src.blend_shape_mode
	for i in src.get_blend_shape_count():
		m.add_blend_shape(src.get_blend_shape_name(i))
	for s in src.get_surface_count():
		if src.surface_get_name(s) == "eyeshell":      # wordt niet getoond, zie _materials
			continue
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k] = xf * v[k]
		a[Mesh.ARRAY_VERTEX] = v
		if a[Mesh.ARRAY_NORMAL] != null:
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			a[Mesh.ARRAY_NORMAL] = Transform3D(rot, Vector3.ZERO) * n
		if a[Mesh.ARRAY_TANGENT] != null:
			var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
			for k in range(0, t.size(), 4):
				var tv := rot * Vector3(t[k], t[k + 1], t[k + 2])
				t[k] = tv.x; t[k + 1] = tv.y; t[k + 2] = tv.z
			a[Mesh.ARRAY_TANGENT] = t
		if a[Mesh.ARRAY_BONES] != null:
			var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
			for k in bo.size():
				bo[k] = remap[bo[k]] if bo[k] < remap.size() else bo[k]
			if not collar.is_empty() and src.surface_get_name(s) == "head":
				var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
				var nb := bo.size() / v.size()
				for k in v.size():
					var r := Vector2(v[k].x, v[k].z - collar[0])
					var c := _collar_at(collar, atan2(r.x, r.y))
					var t := 1.0 - smoothstep(0.0, NECK_BLEND, v[k].y - c[1])
					if t <= 0.0 or r.length() > 0.2:
						continue
					var want: float = c[0] - NECK_GAP
					want = minf(want, r.length() + 0.012)      # kin en kaak niet naar buiten trekken
					# de kaak hangt over de kraag: alleen de hals zelf (niet ver buiten de rand) volgt
					if v[k].y > c[1] and r.length() > c[0] + 0.012:
						t *= 1.0 - smoothstep(0.012, 0.022, r.length() - c[0])
					r = r.normalized() * lerpf(r.length(), want, t)
					v[k].x = r.x
					v[k].z = collar[0] + r.y
					_blend_weights(bo, we, k, nb, c[2], t)
				a[Mesh.ARRAY_VERTEX] = v
				a[Mesh.ARRAY_WEIGHTS] = we
			a[Mesh.ARRAY_BONES] = bo
		var shapes: Array = []
		for bs in src.surface_get_blend_shape_arrays(s):
			var sa: Array = bs
			var relative := src.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
			sa[Mesh.ARRAY_VERTEX] = (Transform3D(xf.basis, Vector3.ZERO) if relative else xf) * (sa[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			if sa[Mesh.ARRAY_NORMAL] != null:
				sa[Mesh.ARRAY_NORMAL] = Transform3D(rot, Vector3.ZERO) * (sa[Mesh.ARRAY_NORMAL] as PackedVector3Array)
			if sa[Mesh.ARRAY_TANGENT] != null:
				sa[Mesh.ARRAY_TANGENT] = a[Mesh.ARRAY_TANGENT]      # de importeur slaat hier de tangenten van de basis op
			shapes.append(sa)
		var flags := src.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		m.add_surface_from_arrays(src.surface_get_primitive_type(s), a, shapes, _lods(src, s), flags)
		m.surface_set_name(m.get_surface_count() - 1, src.surface_get_name(s))
	return m

## Lichaam zonder hoofd: driehoeken met een vertex die vooral door het hoofd (of een bot daaronder) bewogen wordt, weg.
## De hals blijft (die verdwijnt onder de hals van de MetaHuman en de kraag).
static func _image(t: Texture2D) -> Image:
	var im := t.get_image() if t != null else null
	if im != null and im.is_compressed():
		im.decompress()
	return im

## `man`: overhemd met manchetten. UV2 krijgt de huidzone (_skin_zone).
static func _cull_head(src: ArrayMesh, skin: Skin, sk: Skeleton3D, albedo: Image, man := true, rb_id := "") -> ArrayMesh:
	var head := sk.find_bone("Bip01 Head")
	var in_head := {}
	for b in sk.get_bone_count():
		var c := b
		while c >= 0:
			if c == head:
				in_head[b] = true
				break
			c = sk.get_bone_parent(c)
	var bind_bone := PackedInt32Array()
	if skin != null:
		bind_bone.resize(skin.get_bind_count())
		for i in skin.get_bind_count():
			var bb := skin.get_bind_bone(i)
			if bb < 0:
				bb = sk.find_bone(skin.get_bind_name(i))
			bind_bone[i] = bb
	var m := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
		var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
		var nb := bo.size() / maxi(v.size(), 1)
		var drop := PackedByteArray()
		drop.resize(v.size())
		for k in v.size():
			var hw := 0.0
			for j in nb:
				var bi := bo[k * nb + j]
				var bone := bind_bone[bi] if bi < bind_bone.size() else bi
				if in_head.has(bone):
					hw += we[k * nb + j]
			drop[k] = 1 if hw > 0.5 else 0
		a[Mesh.ARRAY_INDEX] = _keep(a[Mesh.ARRAY_INDEX], drop)
		var ring_mark := PackedByteArray()      # vertices van het oude manchetringetje
		ring_mark.resize(v.size())
		var cuffs := _add_cuffs(a, skin, sk, albedo, ring_mark) if man else PackedInt32Array()
		a[Mesh.ARRAY_TEX_UV2] = _skin_zone(a[Mesh.ARRAY_TEX_UV], rb_id)
		var inner := _inner_collar(a, skin, sk)      # na UV2: kopieert alle kanalen
		var lods := _lods(src, s)
		for e in lods:
			var li := _keep(_keep(lods[e], drop), ring_mark)
			li.append_array(cuffs)
			li.append_array(_flipped(li, inner))
			lods[e] = li
		var full: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		full.append_array(_flipped(full, inner))
		a[Mesh.ARRAY_INDEX] = full
		m.add_surface_from_arrays(src.surface_get_primitive_type(s), a, [], lods, src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		m.surface_set_name(s, src.surface_get_name(s))
	return m

## Waar huid zit op de lichaamstextuur (deel van 0..1): de handen, en per lichaam de rest (hals, armen, benen, voeten).
## Op kleur alleen gaat het mis: een roze blazer en losse pixels in een wit overhemd lijken op huid.
const SKIN_HANDS := [Rect2(0.0, 0.0, 0.205, 0.28), Rect2(0.795, 0.0, 0.205, 0.28)]
const SKIN_MORE := {
	"bf04": [Rect2(0.42, 0.43, 0.16, 0.125)],
	"fa09": [Rect2(0.463, 0.452, 0.072, 0.115), Rect2(0.17, 0.15, 0.13, 0.15), Rect2(0.7, 0.15, 0.13, 0.15)],
	"fp02": [Rect2(0.0, 0.28, 0.32, 0.25), Rect2(0.68, 0.28, 0.32, 0.25), Rect2(0.0, 0.64, 0.32, 0.36), Rect2(0.68, 0.64, 0.32, 0.36),
		Rect2(0.205, 0.0, 0.12, 0.3), Rect2(0.675, 0.0, 0.12, 0.3)],
	"fa05": [Rect2(0.15, 0.13, 0.16, 0.17), Rect2(0.69, 0.13, 0.16, 0.17)],
}

## Per vertex de huidzone: UV2 = (1, 0) handen, (1, 1) andere huid, (0, 0) kleding.
static func _skin_zone(uv: PackedVector2Array, rb_id: String) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(uv.size())
	for k in uv.size():
		var u := Vector2(fposmod(uv[k].x, 1.0), fposmod(uv[k].y, 1.0))
		for r: Rect2 in SKIN_HANDS:
			if r.has_point(u):
				out[k] = Vector2(1, 0)
		for r: Rect2 in SKIN_MORE.get(rb_id, []):
			if r.has_point(u):
				out[k] = Vector2(1, 1)
	return out

## De stof is enkelzijdig: tussen hals en kraag keek je door de binnenkant van de kraag heen. Deze kopieert de vertices
## rond de hals met omgekeerde normaal; _flipped maakt er driehoeken van. -> oude vertex -> nieuwe (-1 = niet bij de hals)
static func _inner_collar(a: Array, skin: Skin, sk: Skeleton3D) -> PackedInt32Array:
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var base := v.size()
	var map := PackedInt32Array()
	map.resize(base)
	map.fill(-1)
	var nk := sk.find_bone("Bip01 Neck")
	if skin == null or nk < 0:
		return map
	var g := _rests(sk)
	var o: Vector3 = (g[nk] as Transform3D).origin
	var p := _rest_verts(a, skin, sk, g)
	var take := PackedInt32Array()
	for k in base:
		if p[k].y > o.y - 0.07 and Vector2(p[k].x, p[k].z - o.z).length() < 0.12:
			map[k] = base + take.size()
			take.append(k)
	for ch in a.size():
		if a[ch] == null or ch == Mesh.ARRAY_INDEX:
			continue
		var stride: int = a[ch].size() / base
		var arr = a[ch]
		for q in take:
			if ch == Mesh.ARRAY_NORMAL:
				arr.append(-arr[q])
			else:
				arr.append_array(arr.slice(q * stride, (q + 1) * stride))
		a[ch] = arr
	return map

static func _flipped(idx: PackedInt32Array, map: PackedInt32Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		var i := idx[t]
		var j := idx[t + 1]
		var k := idx[t + 2]
		if i < map.size() and j < map.size() and k < map.size() and map[i] >= 0 and map[j] >= 0 and map[k] >= 0:
			out.append_array(PackedInt32Array([map[i], map[k], map[j]]))
	return out

## Vertices van een geskind oppervlak in de rusthouding (skeletruimte).
static func _rest_verts(a: Array, skin: Skin, sk: Skeleton3D, g: Array) -> PackedVector3Array:
	var mats := []
	for i in skin.get_bind_count():
		var b := sk.find_bone(skin.get_bind_name(i)) if String(skin.get_bind_name(i)) != "" else skin.get_bind_bone(i)
		mats.append((g[b] as Transform3D) * skin.get_bind_pose(i))
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var nb := bo.size() / maxi(v.size(), 1)
	var out := PackedVector3Array()
	for k in v.size():
		var p := Vector3.ZERO
		for j in nb:
			p += ((mats[bo[k * nb + j]] as Transform3D) * v[k]) * we[k * nb + j]
		out.append(p)
	return out

## Alleen de driehoeken waarvan geen enkele hoek in `drop` gemarkeerd is.
static func _keep(idx: PackedInt32Array, drop: PackedByteArray) -> PackedInt32Array:
	var keep := PackedInt32Array()
	for t in range(0, idx.size(), 3):
		if drop[idx[t]] == 0 and drop[idx[t + 1]] == 0 and drop[idx[t + 2]] == 0:
			keep.append(idx[t]); keep.append(idx[t + 1]); keep.append(idx[t + 2])
	return keep

## LOD-indexlijsten van een oppervlak ({randlengte: indices}), in de vorm die add_surface_from_arrays verwacht. Zonder dit
## verliest een omgerekende mesh zijn LOD's en staat het hoofd ook aan de overkant van de tafel op vol detail.
static func _lods(src: ArrayMesh, s: int) -> Dictionary:
	var out := {}
	var sd := RenderingServer.mesh_get_surface(src.get_rid(), s)
	var wide: bool = int(sd.get("vertex_count", 0)) > 65535
	for l in sd.get("lods", []):
		var raw: PackedByteArray = l["index_data"]
		var ix := PackedInt32Array()
		if wide:
			ix = raw.to_int32_array()
		else:
			ix.resize(raw.size() / 2)
			for i in ix.size():
				ix[i] = raw.decode_u16(i * 2)
		if ix.size() >= 3:
			out[float(l["edge_length"])] = ix
	return out

# ------------------------------------------------------------------ manchetten

const CUFF_SEG := 28
## Doorsneden van de manchet langs de onderarm (m, 0 = pols): begint in de mouw en eindigt net voorbij de mouwrand.
## Per doorsnede: [plaats, straal-toeslag]. Het gewicht op de hand volgt _wrist_w, net als de mouw en de huid eronder.
const CUFF_RINGS := [[-0.010, -0.005], [0.000, 0.001], [0.010, 0.0035], [0.022, 0.0045], [0.0232, 0.0035], [0.021, 0.001]]

## Aandeel van het handbot rond de pols (t = plaats langs de onderarm, 0 = pols). bm01 springt daar van 0,5 naar 1,0:
## de handrug schuift dan bij een gebogen pols centimeters over de manchet heen.
static func _wrist_w(t: float) -> float:
	return smoothstep(-0.055, 0.07, t)

## bm01 heeft per pols alleen een ringetje van ~5 mm dat helemaal aan de hand hangt, met daarachter een huidkleurig
## buisje. Buigt de pols, dan zie je huid tussen mouw en ring: een losse witte armband. Deze manchet loopt door tot in
## de mouw en buigt geleidelijk mee. De straal volgt het bestaande ringetje. Wit komt uit de textuur (UV van het ringetje).
static func _add_cuffs(a: Array, skin: Skin, sk: Skeleton3D, albedo: Image, is_ring: PackedByteArray) -> PackedInt32Array:
	if skin == null or albedo == null:
		return PackedInt32Array()
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var ix: PackedInt32Array
	var tg = a[Mesh.ARRAY_TANGENT]
	var nb := bo.size() / maxi(v.size(), 1)
	var count := v.size()
	for side in ["L", "R"]:
		var bf := -1
		var bh := -1
		for i in skin.get_bind_count():
			var nm := String(skin.get_bind_name(i))
			if nm == "":
				nm = sk.get_bone_name(skin.get_bind_bone(i))
			if nm == "Bip01 %s Forearm" % side:
				bf = i
			elif nm == "Bip01 %s Hand" % side:
				bh = i
		var hb := sk.find_bone("Bip01 %s Hand" % side)
		if bf < 0 or bh < 0 or hb < 0:
			continue
		var bind := skin.get_bind_pose(bf)
		var inv := bind.affine_inverse()
		var wrist := sk.get_bone_rest(hb).origin
		var ax := wrist.normalized()
		var ux := ax.cross(Vector3.UP if absf(ax.y) < 0.9 else Vector3.RIGHT).normalized()
		var uy := ax.cross(ux)
		# het bestaande ringetje: lichte, kleurloze vertices vlak voor de pols
		# gewichten rond de pols gladstrijken (vingers en duimmuis blijven zoals ze zijn)
		for k in count:
			var dw := bind * v[k] - wrist
			var tw := dw.dot(ax)
			if absf(tw) > 0.08 or (dw - ax * tw).length() > 0.08:
				continue
			var jf := -1
			var jh := -1
			var free := -1
			for j in nb:
				var q := k * nb + j
				if we[q] <= 0.0:
					free = q
				elif bo[q] == bf:
					jf = q
				elif bo[q] == bh:
					jh = q
			var tot := (we[jf] if jf >= 0 else 0.0) + (we[jh] if jh >= 0 else 0.0)
			var want := _wrist_w(tw)
			if tot < 0.9:
				continue
			if jf < 0:
				jf = free
			elif jh < 0:
				jh = free
			if jf < 0 or jh < 0:
				continue
			bo[jf] = bf
			bo[jh] = bh
			we[jh] = tot * want
			we[jf] = tot * (1.0 - want)
		var ring: Array = []
		var best := 0.0
		var white := Vector2.ZERO
		for k in count:
			var d := bind * v[k] - wrist
			var t := d.dot(ax)
			if t < 0.005 or t > 0.03 or (d - ax * t).length() > 0.07:
				continue
			var c := albedo.get_pixel(int(fposmod(uv[k].x, 1.0) * (albedo.get_width() - 1)), int(fposmod(uv[k].y, 1.0) * (albedo.get_height() - 1)))
			if c.b < 0.6 or c.r - c.b > 0.1:
				continue
			is_ring[k] = 1
			ring.append(Vector2(d.dot(ux), d.dot(uy)))
			if c.b > best:
				best = c.b
				white = uv[k]
		if ring.size() < 8:
			continue
		a[Mesh.ARRAY_INDEX] = _keep(a[Mesh.ARRAY_INDEX], is_ring)      # het oude ringetje weg
		var mid := Vector2.ZERO
		for p in ring:
			mid += p / ring.size()
		var rad := PackedFloat32Array()
		rad.resize(CUFF_SEG)
		for j in CUFF_SEG:
			# draagvlak van het ringetje in deze richting (grootste projectie): een gladde, bolle doorsnede
			var dir := Vector2.from_angle(TAU * j / CUFF_SEG)
			for p in ring:
				rad[j] = maxf(rad[j], (p - mid).dot(dir))
		var base := v.size()
		for r in CUFF_RINGS.size():
			var cw := _wrist_w(CUFF_RINGS[r][0])
			for j in CUFF_SEG:
				var dir := Vector2.from_angle(TAU * j / CUFF_SEG)
				var p2 := mid + dir * (rad[j] + float(CUFF_RINGS[r][1]))
				var p := wrist + ax * float(CUFF_RINGS[r][0]) + ux * p2.x + uy * p2.y
				var nl := (ux * dir.x + uy * dir.y)
				if r >= 4:
					nl = (nl * (0.3 if r == 4 else -1.0) + ax).normalized()
				v.append(inv * p)
				n.append((inv.basis * nl).normalized())
				uv.append(white)
				if tg != null:
					var tv := (inv.basis * ax).normalized()
					tg.append_array([tv.x, tv.y, tv.z, 1.0])
				for b in nb:
					bo.append(bf if b == 0 else (bh if b == 1 else 0))
					we.append(1.0 - cw if b == 0 else (cw if b == 1 else 0.0))
		for r in CUFF_RINGS.size() - 1:
			for j in CUFF_SEG:
				var j1 := (j + 1) % CUFF_SEG
				var q := [base + r * CUFF_SEG + j, base + r * CUFF_SEG + j1, base + (r + 1) * CUFF_SEG + j, base + (r + 1) * CUFF_SEG + j1]
				# beide kanten: de binnenkant is zichtbaar als de hand wegbuigt
				ix.append_array([q[0], q[1], q[2], q[1], q[3], q[2], q[0], q[2], q[1], q[1], q[2], q[3]])
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_BONES] = bo
	a[Mesh.ARRAY_WEIGHTS] = we
	if a[Mesh.ARRAY_COLOR] != null:            # de vrouwelijke lichamen hebben ook vertexkleuren
		var vc: PackedColorArray = a[Mesh.ARRAY_COLOR]
		while vc.size() < v.size():
			vc.append(Color.WHITE)
		a[Mesh.ARRAY_COLOR] = vc
	var all: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	all.append_array(ix)
	a[Mesh.ARRAY_INDEX] = all
	if tg != null:
		a[Mesh.ARRAY_TANGENT] = tg
	return ix
