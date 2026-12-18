extends "avatar_builder.gd"
## RocketboxAvatarBuilder: bouwt een realistisch personage (Microsoft Rocketbox, MIT) uit een AvatarAppearance.
## Laadt assets/avatars/rocketbox/<id>/<id>.scn (skelet + meshes, gemaakt door tools/import_rocketbox.gd), draait het
## model naar -Z, maakt PBR-materialen (huid met subsurface scattering, haar met alpha-to-coverage) en een RocketboxRig.
## Zonder model (AvatarAppearance.model = -1) of zonder assets valt hij terug op de procedurele builder.

const Catalog = preload("rocketbox_catalog.gd")
const SkinMatch = preload("skin_match.gd")
const RbRig = preload("rocketbox_rig.gd")
const Fallback = preload("procedural_avatar_builder.gd")
const Graphics = preload("res://game/graphics.gd")

const SKIN_SHADER := "res://game/shaders/rocketbox_skin.gdshader"
const SKIN_LITE_SHADER := "res://game/shaders/rocketbox_skin_lite.gdshader"
const HAIR_SHADER := "res://game/shaders/rocketbox_hair.gdshader"
const HAIR_FRINGE_SHADER := "res://game/shaders/rocketbox_hair_fringe.gdshader"

static var _scenes := {}          # id -> PackedScene
static var _mats := {}            # id|lite -> {"body", "head", "hair"}

## Kwaliteit: -1 = volg Graphics.current (0 = Laag: lichte shader en lagere LOD).
var quality := -1

func build(app) -> Node3D:
	var idx: int = app.model if app != null and "model" in app else -1
	if not Catalog.available(idx):
		return Fallback.new().build(app)
	var e: Dictionary = Catalog.entry(idx)
	var ps: PackedScene = _scene(idx)
	if ps == null:
		return Fallback.new().build(app)
	var root := Node3D.new()
	root.name = "Avatar_" + str(app.name)
	var model := Node3D.new()
	model.name = "Model"
	model.rotation.y = PI                 # Rocketbox kijkt naar +Z, het spel verwacht -Z
	root.add_child(model)
	var inst: Node3D = ps.instantiate()
	model.add_child(inst)
	var skel: Skeleton3D = inst.get_node("Skeleton3D")
	var body: MeshInstance3D = skel.get_node("Body")
	var head: MeshInstance3D = skel.get_node("Head")
	var q := quality if quality >= 0 else Graphics.current
	var lite := q <= 0
	var mats := _materials(idx, lite)
	var body_mat: ShaderMaterial = mats["body"].duplicate()     # eigen kopie: de gloed is per speler
	body.set_surface_override_material(0, body_mat)
	head.set_surface_override_material(0, mats["head"])
	for s in range(1, head.mesh.get_surface_count()):
		# oppervlakken op naam: "hair" (haar en wimpers) en "glasses" (bril van het model zelf)
		var sn: String = (head.mesh as ArrayMesh).surface_get_name(s) if head.mesh is ArrayMesh else "hair"
		head.set_surface_override_material(s, mats["glasses"] if sn == "glasses" else mats["hair"])
	for mi in [body, head]:
		mi.lod_bias = 0.6 if lite else 1.0
	var rig = RbRig.create(root, skel, head)
	rig.cloth_mats.append(body_mat)
	_setup_anatomy(rig, body, head, body_mat, mats, e["id"])
	root.set_meta("rig", rig)
	root.set_meta("person", str(app.name))
	root.set_meta("model_id", e["id"])
	root.set_meta("frame", e.get("frame", "m"))
	if app.has_accessory("bril") and not e.get("glasses", false):
		add_glasses(rig)
	var sync = RbRig.Sync.new()
	sync.rig = rig
	root.add_child(sync)
	rig.set_stance(true)
	rig.set_lids(0.90)
	rig.set_brows(0.0, 0.0)
	rig.set_mouth(0.15, 0.0, 0.0)
	rig.sync()
	return root

## Anatomie-correcties op de mesh (review VT-063/066/067/075/078/079): elleboogvolume, hoofd/hals-volume voor
## handcontact en het na-ijlen van een paardenstaart. Alles via shader-uniforms; de maten komen uit de mesh zelf,
## zodat elk model (kale kop, kort haar, krullen, paardenstaart) de juiste ruimte krijgt.
static func _setup_anatomy(rig, body: MeshInstance3D, head: MeshInstance3D, body_mat: ShaderMaterial, mats: Dictionary, id: String) -> void:
	rig.body = body
	rig.head_mesh = head
	# review R2-047: Yara's elleboog had een scherpe richel waar de mouw over de onderarm schoof; bij fp02 een
	# bredere, zachtere correctiezone (langere afstand waarover de vorm bijbuigt) en iets minder amplitude.
	rig._elbow_radius = 0.112 if id == "fp02" else 0.085
	body_mat.set_shader_parameter("elbow_l_pos", rig._elbow_rest["L"])
	body_mat.set_shader_parameter("elbow_r_pos", rig._elbow_rest["R"])
	body_mat.set_shader_parameter("elbow_radius", rig._elbow_radius)
	# hoofd + haar als ellipsoide in wortel-ruimte (mesh: x, y, z -> wortel: -x, z, y)
	var mn := Vector3(9, 9, 9)
	var mx := Vector3(-9, -9, -9)
	var hair_verts: PackedVector3Array = PackedVector3Array()
	for s in head.mesh.get_surface_count():
		var arr: Array = head.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if s == 1:
			hair_verts = v
		for p in v:
			var q := Vector3(-p.x, p.z, p.y)
			mn = mn.min(q)
			mx = mx.max(q)
	var c := (mn + mx) * 0.5
	# head_holder hangt onder de Head-proxy; zijn rustpositie in wortel-ruimte is de proxy-rust van Head + offset
	var head_rest: Vector3 = rig.proxy_xf(rig.bones["Head"]).origin + rig.bones["Head"].basis * rig.head_holder.position
	rig.dims["head_c_off"] = c - head_rest
	rig.dims["head_r"] = (mx - mn) * 0.5
	# paardenstaart: haar achter het hoofd dat onder de kruin hangt (anders geen na-ijlen)
	if hair_verts.size() > 0:
		var n := 0
		var zmin := 9.0
		var zmax := -9.0
		for p in hair_verts:
			if p.y > 0.08 and p.z < 1.56:
				n += 1
				zmin = minf(zmin, p.z)
				zmax = maxf(zmax, p.z)
		if n > 20:
			rig._hair_tail = true
			for m in [mats["hair"], mats["hair"].next_pass]:
				if m != null:
					m.set_shader_parameter("hair_tail_top", zmax + 0.02)
					m.set_shader_parameter("hair_tail_bot", zmin)
					m.set_shader_parameter("hair_back_y", 0.05)
					m.set_shader_parameter("hair_break", 1.0 if id == "fp02" else 0.0)

## review R2-045: laad scenes, texturen en materialen van deze modellen vooraf, zodat kapsel en huid klaar zijn
## vóór de eerste camerarit (geen laadwissel tijdens de begroeting).
static func prewarm(ids: Array) -> void:
	for v in ids:
		var idx := int(v)
		if not Catalog.available(idx):
			continue
		_scene(idx)
		var dir := Catalog.dir_of(idx)
		for n in ["body_color", "body_normal", "body_spec", "head_color", "head_normal", "head_spec", "hair", "hand_mask"]:
			_tex(dir, n)
		_materials(idx, false)

static func _scene(idx: int) -> PackedScene:
	var id: String = Catalog.entry(idx)["id"]
	if not _scenes.has(id):
		_scenes[id] = load(Catalog.scene_path(idx))
	return _scenes[id]

static func _tex(dir: String, n: String) -> Texture2D:
	var p := dir + n + ".webp"
	return load(p) if ResourceLoader.exists(p) else null

## Materialen per personage (gedeeld tussen exemplaren, behalve de kledingkopie voor de gloed).
static func _materials(idx: int, lite: bool) -> Dictionary:
	var e: Dictionary = Catalog.entry(idx)
	var key: String = e["id"] + ("|lite" if lite else "")
	if _mats.has(key):
		return _mats[key]
	var dir := Catalog.dir_of(idx)
	var skin_sh: Shader = load(SKIN_LITE_SHADER if lite else SKIN_SHADER)
	var body := ShaderMaterial.new()
	body.shader = skin_sh
	body.set_shader_parameter("albedo_tex", _tex(dir, "body_color"))
	body.set_shader_parameter("normal_tex", _tex(dir, "body_normal"))
	body.set_shader_parameter("spec_tex", _tex(dir, "body_spec"))
	body.set_shader_parameter("skin_sss", 0.5)          # gelijk aan het hoofd
	# Per personage (review R2-057..065; 0/standaard = ongewijzigd voor de andere modellen):
	match str(e["id"]):
		"bm02":
			# Kenji's jasmouw: de ingebakken waaierplooien op de schouder zachter (was 0.55, review VT-076/R2-063)
			body.set_shader_parameter("normal_depth", 0.45)
			body.set_shader_parameter("crease_soft", 0.45)
		"bm01":
			# Caspers zwarte pak: revers en romp krijgen iets meer niveau, stofglans en reliëf (R2-064)
			body.set_shader_parameter("normal_depth", 1.12)
			body.set_shader_parameter("dark_add", Vector3(0.019, 0.020, 0.024))
			body.set_shader_parameter("sheen_gain", 0.085)
		"fp02":
			# Yara's jurk: fijne ruit op de bewegende schouder/afstand verzachten en contrast iets omlaag (R2-065)
			body.set_shader_parameter("cloth_soft", 0.68)
			body.set_shader_parameter("cloth_flat", 0.14)
	var sm: Array = SkinMatch.DATA.get(e["id"], [])
	if not sm.is_empty():
		body.set_shader_parameter("face_skin", sm[0])
		body.set_shader_parameter("hand_skin", sm[1])
		body.set_shader_parameter("hand_mask", _tex(dir, "hand_mask"))
		body.set_shader_parameter("bare_arms", 1.0 if e.get("bare_arms", false) else 0.0)
	var head := ShaderMaterial.new()
	head.shader = skin_sh
	head.set_shader_parameter("albedo_tex", _tex(dir, "head_color"))
	head.set_shader_parameter("normal_tex", _tex(dir, "head_normal"))
	head.set_shader_parameter("spec_tex", _tex(dir, "head_spec"))
	head.set_shader_parameter("skin_min_bright", 0.2)
	head.set_shader_parameter("cloth_rough", 0.62)
	head.set_shader_parameter("cloth_rough_spec", 0.1)
	head.set_shader_parameter("skin_sss", 0.5)
	var hair := ShaderMaterial.new()
	hair.shader = load(HAIR_SHADER)
	var htex: Texture2D = _tex(dir, "hair")
	hair.set_shader_parameter("albedo_tex", htex)
	var fringe := ShaderMaterial.new()
	fringe.shader = load(HAIR_FRINGE_SHADER)
	fringe.set_shader_parameter("albedo_tex", htex)
	fringe.render_priority = 1
	hair.next_pass = fringe
	# review R2-045: tekstuurmaat voor de mip-dekking van de haarkaarten; daarna per kapsel de eigen instellingen
	var ts := Vector2(htex.get_width(), htex.get_height()) if htex != null else Vector2(2048.0, 2048.0)
	for hm in [hair, fringe]:
		hm.set_shader_parameter("tex_size", ts)
		hm.set_shader_parameter("alpha_lod", 0.0)       # review 19-12: R2-045-hack uit (gaten in Rocketbox-kapsels)
	match str(e["id"]):
		"fp02":
			# Yara's krullen (R2-045/R2-057/R2-058): silhouetbreuk sterker en onregelmatiger, ruis over de banen,
			# en de losse lok voor de wang/ooghoek weggeknipt (zelfde silhouet bij elk detailniveau, geen losse krul)
			for hm in [hair, fringe]:
				hm.set_shader_parameter("hair_break_amp", 0.0130)
				hm.set_shader_parameter("hair_grain", 0.85)
				hm.set_shader_parameter("trim_on", 1.0)
				hm.set_shader_parameter("trim_box", Vector4(1.470, 1.665, 0.0, 0.0))
				hm.set_shader_parameter("trim_y", 0.158)
				hm.set_shader_parameter("trim_x", 0.030)
		"bm02":
			# Kenji's haar (R2-060, preset model 7 = bm02): geen spiegelende platen bovenop de schedel; doffer en donkerder
			for hm in [hair, fringe]:
				hm.set_shader_parameter("spec", 0.018)
				hm.set_shader_parameter("rough", 0.95)
				hm.set_shader_parameter("albedo_gain", 0.82)
	# bril die bij het model hoort (eigen oppervlak + textuur): montuur ondoorzichtig, glazen half doorzichtig
	var glasses := StandardMaterial3D.new()
	if ResourceLoader.exists(dir + "glasses.webp"):
		glasses.albedo_texture = _tex(dir, "glasses")
	glasses.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS
	glasses.cull_mode = BaseMaterial3D.CULL_DISABLED
	glasses.roughness = 0.18
	glasses.metallic_specular = 0.7
	var d := {"body": body, "head": head, "hair": hair, "glasses": glasses}
	_mats[key] = d
	return d

## Cache legen (bv. na het wisselen van grafische kwaliteit).
static func clear_cache() -> void:
	_mats.clear()

# ------------------------------------------------------------------ accessoires

const MeshKit = preload("mesh_kit.gd")

## Dun metalen montuur met glazen, op maat van de ogen van het model (in de HeadHolder: midden tussen de ogen,
## kijkt naar -Z), zodat het meebeweegt met hoofd en nek.
static func add_glasses(rig) -> MeshInstance3D:
	if rig.eyes.size() < 2:
		return null
	var half: float = absf(rig.eyes[0].position.x - rig.eyes[1].position.x) * 0.5
	var ey: float = (rig.eyes[0].position.y + rig.eyes[1].position.y) * 0.5
	# review C77: glazen en montuur vrij van neus/gezicht (1,5 cm verder naar voren dan de oogbol), armpoot langs de slaap
	var zf := -0.044                       # glazen ~1,5 cm voor het hoornvlies
	var lw := 0.0235                       # halve breedte glas
	var lh := 0.0175                       # halve hoogte glas
	var cx := half + 0.003
	var acc := MeshKit.Acc.new()
	for sg in [-1.0, 1.0]:
		var pts: Array = []
		var rad: Array = []
		var steps := 32
		for k in steps + 1:
			var t := TAU * k / steps
			# iets rechthoekig (superellips), bovenkant rechter dan onderkant
			var c := cos(t)
			var s := sin(t)
			var px := signf(c) * pow(absf(c), 0.72) * lw
			var py := signf(s) * pow(absf(s), 0.8 if s > 0.0 else 0.62) * lh
			pts.append(Vector3(sg * cx + px, ey + py, zf + absf(px) * 0.12))
			rad.append(0.001 if s < 0.0 else 0.0013)
		acc.add("frame", MeshKit.tube(pts, rad, 6, false))
		acc.add("lens", MeshKit.sphere(Vector3(sg * cx, ey, zf + 0.0012), Vector3(lw * 0.97, lh * 0.95, 0.0008), 24, 6))
		# poot: van de buitenkant van het glas langs de slaap naar het oor
		var x0: float = sg * (cx + lw)
		var arm: Array = [Vector3(x0, ey + 0.009, zf + 0.004), Vector3(sg * (cx + lw + 0.012), ey + 0.009, zf + 0.03),
			Vector3(sg * (cx + lw + 0.016), ey + 0.006, zf + 0.085), Vector3(sg * (cx + lw + 0.012), ey - 0.012, zf + 0.11)]
		acc.add("frame", MeshKit.tube(arm, [0.0013, 0.0012, 0.0012, 0.0012], 6, true))
	var bridge: Array = [Vector3(-cx + lw * 0.62, ey + 0.011, zf + 0.002), Vector3(0, ey + 0.0135, zf - 0.002), Vector3(cx - lw * 0.62, ey + 0.011, zf + 0.002)]
	acc.add("frame", MeshKit.tube(bridge, [0.0013, 0.0013, 0.0013], 6, true))
	var frame := StandardMaterial3D.new()
	frame.albedo_color = Color(0.09, 0.08, 0.075)
	frame.metallic = 0.9
	frame.roughness = 0.28
	var lens := StandardMaterial3D.new()
	lens.albedo_color = Color(0.1, 0.11, 0.115, 0.08)     # donker: lichtgrijs glas werd melkwit voor een donkere huid
	lens.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lens.roughness = 0.03
	lens.metallic_specular = 0.5
	lens.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "Glasses"
	mi.mesh = acc.commit({"frame": frame, "lens": lens})
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rig.head_holder.add_child(mi)
	return mi
