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

## Haarhelm een fractie naar binnen (om het midden van de helm), zodat de haarkaarten er altijd boven liggen.
const HELMET_SHRINK := 0.975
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
	if s == "head":
		return "head"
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
	# haar: gedempte, brede glans (UE M_hair_v4: Roughness ~0.6, Spec ~0.45); hoge anisotropie oogt als plastic
	d["hair"] = _alpha_card(_tex(dir, "hair"), Color(1, 1, 1), 0.3)
	d["hair"].roughness = 0.62
	d["hair"].metallic_specular = 0.3
	if _tex(dir, "hair_normal") != null:
		d["hair"].normal_enabled = true
		d["hair"].normal_texture = _tex(dir, "hair_normal")
	d["brows"] = _alpha_card(_tex(dir, "brows"), Color(1, 1, 1), 0.4)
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
## Hoofdgrootte t.o.v. het Rocketbox-hoofd (afstand hoofdbot -> ogen), begrensd.
const GRAFT_SCALE_MIN := 0.94
const GRAFT_SCALE_MAX := 1.06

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
	var idx := RbCatalog.index_of(rb_id)
	if not RbCatalog.available(idx):
		return null
	var rb_ps: PackedScene = RbBuilder._scene(idx)
	if not _scenes.has(id):
		_scenes[id] = load(Catalog.scene_path(id))
	var mh_ps: PackedScene = _scenes[id]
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
		_grafts[key] = _make_graft(mh_ps, skel)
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
		_culled[rb_id] = _cull_head(body.mesh as ArrayMesh, body.skin, skel)
	body.mesh = _culled[rb_id]
	skel.remove_child(rb_head)
	rb_head.free()
	var q := quality if quality >= 0 else Graphics.current
	var lite := q <= 0
	var rbm: Dictionary = RbBuilder._materials(idx, lite)
	var body_mat: ShaderMaterial = rbm["body"].duplicate()
	body.set_surface_override_material(0, body_mat)
	body.lod_bias = 0.6 if lite else 1.0
	var mats := _materials(id, lite)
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
	var rig = RbRig.create(root, skel, face)
	rig.cloth_mats.append(body_mat)
	root.set_meta("rig", rig)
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
static func _make_graft(mh_ps: PackedScene, rsk: Skeleton3D) -> Dictionary:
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
	var s := clampf((er - hr).length() / maxf((em - hm).length(), 0.001), GRAFT_SCALE_MIN, GRAFT_SCALE_MAX)
	var basis := Basis(Vector3.UP, -yaw).scaled(Vector3(s, s, s))
	var xf := Transform3D(basis, hr - basis * hm)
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
			out["parts"].append([String(c.name), _graft_mesh((c as MeshInstance3D).mesh as ArrayMesh, xf, rot, remap)])
		elif c is BoneAttachment3D:
			var hg: Transform3D = mg[msk.find_bone((c as BoneAttachment3D).bone_name)]
			for cc in c.get_children():
				if cc is MeshInstance3D:
					var t: Transform3D = (rg[rb_head] as Transform3D).affine_inverse() * xf * hg * (cc as MeshInstance3D).transform
					out["attach"].append([String(cc.name), (cc as MeshInstance3D).mesh, t])
	mh.free()
	return out

static func _graft_mesh(src: ArrayMesh, xf: Transform3D, rot: Basis, remap: PackedInt32Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	m.blend_shape_mode = src.blend_shape_mode
	for i in src.get_blend_shape_count():
		m.add_blend_shape(src.get_blend_shape_name(i))
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		for k in v.size():
			v[k] = xf * v[k]
		a[Mesh.ARRAY_VERTEX] = v
		if a[Mesh.ARRAY_NORMAL] != null:
			var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
			for k in n.size():
				n[k] = rot * n[k]
			a[Mesh.ARRAY_NORMAL] = n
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
			a[Mesh.ARRAY_BONES] = bo
		var shapes: Array = []
		for bs in src.surface_get_blend_shape_arrays(s):
			var sa: Array = bs
			var sv: PackedVector3Array = sa[Mesh.ARRAY_VERTEX]
			var relative := src.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_RELATIVE
			for k in sv.size():
				sv[k] = (xf.basis * sv[k]) if relative else (xf * sv[k])
			sa[Mesh.ARRAY_VERTEX] = sv
			if sa[Mesh.ARRAY_NORMAL] != null:
				var sn: PackedVector3Array = sa[Mesh.ARRAY_NORMAL]
				for k in sn.size():
					sn[k] = rot * sn[k]
				sa[Mesh.ARRAY_NORMAL] = sn
			if sa[Mesh.ARRAY_TANGENT] != null:
				var st: PackedFloat32Array = sa[Mesh.ARRAY_TANGENT]
				for k in range(0, st.size(), 4):
					var tv := rot * Vector3(st[k], st[k + 1], st[k + 2])
					st[k] = tv.x; st[k + 1] = tv.y; st[k + 2] = tv.z
				sa[Mesh.ARRAY_TANGENT] = st
			shapes.append(sa)
		var flags := src.surface_get_format(s) & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		m.add_surface_from_arrays(src.surface_get_primitive_type(s), a, shapes, {}, flags)
		m.surface_set_name(s, src.surface_get_name(s))
	return m

## Lichaam zonder hoofd: driehoeken met een vertex die vooral door het hoofd (of een bot daaronder) bewogen wordt, weg.
## De hals blijft (die verdwijnt onder de hals van de MetaHuman en de kraag).
static func _cull_head(src: ArrayMesh, skin: Skin, sk: Skeleton3D) -> ArrayMesh:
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
		var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var keep := PackedInt32Array()
		for t in range(0, idx.size(), 3):
			if drop[idx[t]] == 0 and drop[idx[t + 1]] == 0 and drop[idx[t + 2]] == 0:
				keep.append(idx[t]); keep.append(idx[t + 1]); keep.append(idx[t + 2])
		a[Mesh.ARRAY_INDEX] = keep
		m.add_surface_from_arrays(src.surface_get_primitive_type(s), a, [], {}, src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		m.surface_set_name(s, src.surface_get_name(s))
	return m
