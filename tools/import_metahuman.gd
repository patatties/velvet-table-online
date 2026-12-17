extends SceneTree
## Zet een geexporteerde Epic MetaHuman om naar een compacte Godot-scene voor Velvet Table.
##
## Invoer (buiten git, zie work\metahuman\, gemaakt door de UE-scripts work\metahuman\scripts\*.py):
##   body.gltf         lichaam (Skeletal Mesh, UE5-mannequin-skelet), LOD1, in meters
##   face_arkit.gltf   gezicht (LOD1) + animatie: 1 frame per ARKit-pose, door RigLogic geevalueerd (Sequencer-bake)
##   arkit_poses.json  {"fps", "frames", "poses": ["Default", "EyeBlinkLeft", ...]} (volgorde van de frames)
##   sections.json     (optioneel) namen van de oppervlakken van het gezicht, in glTF-volgorde
##   extra/*.gltf      (optioneel) haarkaarten, wenkbrauwen, kleding: statisch aan "head" of geskind op het lichaam
##   textures/*.png    (optioneel) head_color, head_normal, head_srmf, body_color, ..., zie TEX hieronder
##
## Uitvoer in res://assets_private/metahuman/<id>/ (staat in .gitignore: MetaHuman-content gaat niet in de publieke
## repo, zie work\notes\metahuman.md):
##   <id>.scn   Node3D > Skeleton3D (lichaamsskelet + FACIAL_L_Eye/FACIAL_R_Eye) > Body, Head (52 ARKit-blendshapes),
##              Eyes (oogbollen), en eventuele extra's; kijkt naar -Z, in meters
##   *.webp     texturen (verkleind, lossy WebP; Godot importeert ze VRAM-gecomprimeerd)
##   *.res      alpha-kaarten (haar, helm, wenkbrauwen, wimpers): eigen mipmaps die de dekking behouden, zie _coverage_texture
##
## Het gezicht: alle gezichtsbotten (RigLogic, ~500-700 stuks) worden weggebakken. Per ARKit-pose rekenen we de
## geskinde vertexposities uit (linear blend skinning op de CPU) en slaan het verschil met de "Default"-pose op als
## blendshape. Gewichten van gezichtsbotten gaan naar het dichtstbijzijnde voorouderbot dat het lichaam ook heeft
## (meestal "head"); de oogbollen houden eigen botten voor de blik.
##
## Gebruik (vanuit de projectmap):
##   godot_console --headless --path . --script tools/import_metahuman.gd -- --src C:/DEV/GamesDev/velvet-table/work/metahuman/export/mh01 --id mh01
## Daarna: godot_console --headless --path . --import

const OUT_ROOT := "res://assets_private/metahuman/"
## Geen vertexcompressie: ARRAY_FLAG_COMPRESS_ATTRIBUTES geeft bij deze geskinde meshes in Godot 4.8 kapotte
## geometrie (getest). De .scn wordt wel als geheel gecomprimeerd opgeslagen.
const COMPRESS := 0
const EYE_BONES := ["FACIAL_L_Eye", "FACIAL_R_Eye"]
## Oppervlakken van het gezicht die meevervormen (blendshapes); de rest (oogbollen) niet.
const DEFORM_SURF := ["head", "teeth", "saliva", "eyeshell", "eyelashes", "eyeEdge", "cartilage"]
## Oppervlakken die we niet meenemen (UE verbergt ze ook op lagere LOD's of ze zijn alleen voor RigLogic-correctives).
const SKIP_SURF := ["saliva", "cartilage"]
## Volgorde van de gezichtsoppervlakken als sections.json ontbreekt (UE-materiaalsloten van SKM_Face).
const FACE_SURF_ORDER := ["head", "teeth", "saliva", "eyeLeft", "eyeRight", "eyeshell", "eyelashes", "eyeEdge", "cartilage"]
## Texturen: bronnaam (zonder extensie) -> [doelnaam, maximale grootte, kwaliteit, normal map, alpha]
const TEX := [
	["head_color", "head_color", 2048, 0.9, false, false],
	["head_normal", "head_normal", 2048, 0.94, true, false],
	["head_srmf", "head_srmf", 1024, 0.86, false, false],
	["head_scatter", "head_scatter", 512, 0.86, false, false],
	["body_color", "body_color", 2048, 0.88, false, false],
	["body_normal", "body_normal", 1024, 0.92, true, false],
	["body_srmf", "body_srmf", 1024, 0.84, false, false],
	["skin_micro_normal", "skin_micro_normal", 512, 0.94, true, false],
	["eye_color", "eye_color", 512, 0.9, false, false],
	["teeth_color", "teeth_color", 512, 0.88, false, false],
	["eyelashes", "eyelashes", 512, 0.92, false, true],
	["hair", "hair", 2048, 0.92, false, true],
	["hair_normal", "hair_normal", 1024, 0.9, true, false],
	["brows", "brows", 1024, 0.92, false, true],
	["hair_helmet", "hair_helmet", 512, 0.92, false, true],
	["outfit_color", "outfit_color", 2048, 0.86, false, false],
	["outfit_normal", "outfit_normal", 1024, 0.9, true, false],
	["outfit_srm", "outfit_srm", 1024, 0.84, false, false],
]

var _src := ""
var _id := "mh01"
var _keep_shapes: Array = []      # leeg = alle ARKit-poses
var _log := PackedStringArray()

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		match a[i]:
			"--src":
				i += 1
				_src = a[i]
			"--id":
				i += 1
				_id = a[i]
			"--only-shapes":
				i += 1
				_keep_shapes = Array(a[i].split(","))
		i += 1
	if _src == "" or not DirAccess.dir_exists_absolute(_src):
		printerr("gebruik: --src <exportmap van een MetaHuman> --id <id> (bestaat niet: '%s')" % _src)
		quit(2)
		return
	var ok := _convert()
	quit(0 if ok else 1)

func _p(s: String) -> void:
	print(s)
	_log.append(s)

# ------------------------------------------------------------------ glTF laden

## Laadt een glTF. UE's exporter schrijft soms lege accessors (count 0) die Godot weigert; die vervangen we eerst
## door een geldige accessor van hetzelfde type (ze worden nergens gebruikt).
static func _load_gltf(path: String) -> Node:
	var txt := FileAccess.get_file_as_string(path)
	var js = JSON.parse_string(txt)
	if typeof(js) != TYPE_DICTIONARY:
		printerr("  geen geldige glTF: " + path)
		return null
	var acc: Array = js.get("accessors", [])
	var fixed := 0
	for k in acc.size():
		if int(acc[k].get("count", 1)) == 0:
			for m in acc.size():
				if int(acc[m].get("count", 0)) > 0 and acc[m].get("type") == acc[k].get("type") and acc[m].get("componentType") == acc[k].get("componentType") and acc[m].has("bufferView"):
					acc[k] = acc[m].duplicate(true)
					fixed += 1
					break
	var load_path := path
	if fixed > 0:
		load_path = path.get_basename() + "_godot.gltf"
		var f := FileAccess.open(load_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(js))
		f.close()
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	st.create_animations = true
	var err := doc.append_from_file(load_path, st)
	if err != OK:
		printerr("  glTF laden mislukt (%d): %s" % [err, path])
		return null
	return doc.generate_scene(st)

## Laadt <naam>.fbx (voorkeur: UE schrijft daar de botindices goed) of <naam>.gltf.
func _load_any(base: String) -> Node:
	var fbx := _src.path_join(base + ".fbx")
	if FileAccess.file_exists(fbx):
		var doc := FBXDocument.new()
		var st := FBXState.new()
		st.create_animations = true
		var err := doc.append_from_file(fbx, st)
		if err != OK:
			printerr("  FBX laden mislukt (%d): %s" % [err, fbx])
			return null
		return doc.generate_scene(st)
	return _load_gltf(_src.path_join(base + ".gltf"))

## Transformatie van knoop n t.o.v. de wortel van zijn (losse) scene.
static func _node_xf(n: Node) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf

## Mesh-ruimte -> skelet-ruimte, afgeleid uit de bind-pose van een bot (bij UE-FBX staat het gezichtsmesh in Z-op
## terwijl het skelet al Y-op is; de bind-poses vangen dat op).
static func _mesh_to_skel(skin: Skin, sk: Skeleton3D) -> Transform3D:
	var g := _global_rest(sk)
	var best := -1
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(i))
		if b >= 0 and (best < 0 or sk.get_bone_name(b) == "head"):
			best = i
			if sk.get_bone_name(b) == "head":
				break
	if best < 0:
		return Transform3D.IDENTITY
	var bb := skin.get_bind_bone(best)
	if bb < 0:
		bb = sk.find_bone(skin.get_bind_name(best))
	var m: Transform3D = (g[bb] as Transform3D) * skin.get_bind_pose(best)
	return Transform3D.IDENTITY if m.is_equal_approx(Transform3D.IDENTITY) else m

## Posities, normalen en tangenten van surface-arrays transformeren (in place).
static func _xf_arrays(arr: Array, xf: Transform3D) -> void:
	if xf.is_equal_approx(Transform3D.IDENTITY):
		return
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	for i in v.size():
		v[i] = xf * v[i]
	arr[Mesh.ARRAY_VERTEX] = v
	var bs := xf.basis.orthonormalized()
	if arr[Mesh.ARRAY_NORMAL] != null:
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in n.size():
			n[i] = (bs * n[i]).normalized()
		arr[Mesh.ARRAY_NORMAL] = n
	if arr[Mesh.ARRAY_TANGENT] != null:
		var t: PackedFloat32Array = arr[Mesh.ARRAY_TANGENT]
		for i in t.size() / 4:
			var tv := bs * Vector3(t[i * 4], t[i * 4 + 1], t[i * 4 + 2])
			t[i * 4] = tv.x
			t[i * 4 + 1] = tv.y
			t[i * 4 + 2] = tv.z
		arr[Mesh.ARRAY_TANGENT] = t

func _find(n: Node, cls: String) -> Node:
	if n.is_class(cls) or n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null

func _find_all(n: Node, cls: String, out: Array) -> void:
	if n.is_class(cls) or n.get_class() == cls:
		out.append(n)
	for c in n.get_children():
		_find_all(c, cls, out)

## Globale rusttransformaties (skelet-ruimte) van alle botten.
static func _global_rest(sk: Skeleton3D) -> Array:
	var g: Array = []
	g.resize(sk.get_bone_count())
	for b in sk.get_bone_count():
		var p := sk.get_bone_parent(b)
		g[b] = (g[p] * sk.get_bone_rest(b)) if p >= 0 else sk.get_bone_rest(b)
	return g

# ------------------------------------------------------------------ hoofdroutine

func _convert() -> bool:
	var t0 := Time.get_ticks_msec()
	var out := OUT_ROOT + _id + "/"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	_p("== MetaHuman %s uit %s" % [_id, _src])
	var body_scene := _load_any("body")
	var face_scene := _load_any("face_arkit")
	if body_scene == null or face_scene == null:
		return false
	var bsk: Skeleton3D = _find(body_scene, "Skeleton3D")
	var fsk: Skeleton3D = _find(face_scene, "Skeleton3D")
	var bmi: MeshInstance3D = _find(body_scene, "MeshInstance3D")
	var fmi: MeshInstance3D = _find(face_scene, "MeshInstance3D")
	var ap: AnimationPlayer = _find(face_scene, "AnimationPlayer")
	if bsk == null or fsk == null or bmi == null or fmi == null:
		printerr("  onverwachte opbouw (skelet/mesh ontbreekt): %s %s %s %s" % [bsk, fsk, bmi, fmi])
		return false
	_p("  lichaam: %d botten, gezicht: %d botten, animatie: %s" % [bsk.get_bone_count(), fsk.get_bone_count(), ap.get_animation_list() if ap else "geen"])
	# FBX uit UE: skelet in Z-op onder een gedraaide knoop; die transformatie bakken we in (eindresultaat Y-op)
	var tb := _node_xf(bsk)
	var tf := _node_xf(fsk)
	# --- eindskelet: lichaamsskelet + oogbotten
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	for b in bsk.get_bone_count():
		sk.add_bone(bsk.get_bone_name(b))
	for b in bsk.get_bone_count():
		sk.set_bone_parent(b, bsk.get_bone_parent(b))
		sk.set_bone_rest(b, (tb * bsk.get_bone_rest(b)) if bsk.get_bone_parent(b) < 0 else bsk.get_bone_rest(b))
	var fg := _global_rest(fsk)
	for k in fg.size():
		fg[k] = tf * (fg[k] as Transform3D)
	var head_b := sk.find_bone("head")
	var head_f := fsk.find_bone("head")
	if head_b < 0 or head_f < 0:
		printerr("  geen 'head'-bot")
		return false
	var bg0 := _global_rest(bsk)
	for k in bg0.size():
		bg0[k] = tb * (bg0[k] as Transform3D)
	# controle: gedeelde botten op dezelfde plek in beide skeletten
	var worst := 0.0
	for nm in ["pelvis", "spine_05", "neck_01", "head"]:
		var a := bsk.find_bone(nm)
		var c := fsk.find_bone(nm)
		if a >= 0 and c >= 0:
			worst = maxf(worst, (bg0[a] as Transform3D).origin.distance_to((fg[c] as Transform3D).origin))
	_p("  gezicht/lichaam-skelet: grootste verschil gedeelde botten %.4f m" % worst)
	for en in EYE_BONES:
		var fe := fsk.find_bone(en)
		if fe < 0:
			_p("  let op: geen oogbot " + en)
			continue
		var bi := sk.get_bone_count()
		sk.add_bone(en)
		sk.set_bone_parent(bi, head_b)
		# rust t.o.v. het hoofd zoals in het gezichtsskelet
		sk.set_bone_rest(bi, (fg[head_f] as Transform3D).affine_inverse() * (fg[fe] as Transform3D))
	sk.reset_bone_poses()
	var sg := _global_rest(sk)
	var e0 := sk.find_bone(EYE_BONES[0])
	var e1 := sk.find_bone(EYE_BONES[1])
	if e0 >= 0 and e1 >= 0:
		_eye_mid = ((sg[e0] as Transform3D).origin + (sg[e1] as Transform3D).origin) * 0.5
		_fwd = _eye_mid - (sg[head_b] as Transform3D).origin
		_fwd = Vector3(_fwd.x, 0, _fwd.z).normalized()
	# --- lichaam
	var body := _rebind_mesh(bmi, bsk, sk, sg, tb, "body")
	# --- gezicht: blendshapes bakken
	var poses := _read_poses()
	var face_parts := _bake_face(fmi, fsk, sk, sg, ap, poses, tf)
	if face_parts.is_empty():
		return false
	# --- richting: het model moet naar -Z kijken
	var eye_mid := Vector3.ZERO
	var ne := 0
	for en in EYE_BONES:
		var e := sk.find_bone(en)
		if e >= 0:
			eye_mid += (sg[e] as Transform3D).origin
			ne += 1
	var fwd := Vector3(0, 0, -1)
	if ne == 2:
		eye_mid /= 2.0
		var d: Vector3 = eye_mid - (sg[head_b] as Transform3D).origin
		d.y = 0.0
		if d.length() > 0.001:
			fwd = d.normalized()
	var yaw := atan2(fwd.x, fwd.z) - atan2(0.0, -1.0)     # draai zodat fwd -> -Z
	_p("  kijkrichting in de export: %s -> draai %.1f graden" % [fwd, rad_to_deg(-yaw)])
	# --- scene opbouwen
	var root := Node3D.new()
	root.name = "MH_" + _id
	root.add_child(sk)
	sk.owner = root
	sk.rotation.y = -yaw
	var skin := sk.create_skin_from_rest_transforms()
	var meshes := {"Body": body}
	meshes.merge(face_parts)
	for nm in meshes:
		var m: ArrayMesh = meshes[nm]
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.name = nm
		mi.mesh = m
		mi.skin = skin
		sk.add_child(mi)
		mi.owner = root
		mi.skeleton = NodePath("..")
	# --- extra's (haar, wenkbrauwen, kleding): optioneel
	_extras(root, sk, sg, skin, bsk)
	var ps := PackedScene.new()
	ps.pack(root)
	var path := out + _id + ".scn"
	var err := ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)
	if err != OK:
		printerr("  opslaan mislukt: %s (%d)" % [path, err])
		return false
	_p("  %s: %d KB" % [path.get_file(), FileAccess.get_file_as_bytes(path).size() / 1024])
	_textures(out)
	_p("  klaar in %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	var lf := FileAccess.open(ProjectSettings.globalize_path(out + "import_log.txt"), FileAccess.WRITE)
	lf.store_string("\n".join(_log))
	lf.close()
	body_scene.free()
	face_scene.free()
	root.free()
	return true

func _read_poses() -> Dictionary:
	var p := _src.path_join("arkit_poses.json")
	if not FileAccess.file_exists(p):
		return {}
	return JSON.parse_string(FileAccess.get_file_as_string(p))

# ------------------------------------------------------------------ skinning

## Per vertex: lijst [bind-index, gewicht] uit de surface-arrays (4 of 8 invloeden).
static func _influences(arrays: Array) -> Array:
	var n: int = arrays[Mesh.ARRAY_VERTEX].size()
	var bones = arrays[Mesh.ARRAY_BONES]
	var wts = arrays[Mesh.ARRAY_WEIGHTS]
	if bones == null or wts == null or n == 0:
		return []
	var k: int = bones.size() / n
	return [k, bones, wts]

## Botnaam per bind-index van een Skin (bind_name of het bot in het skelet).
static func _bind_names(skin: Skin, sk: Skeleton3D) -> Array:
	var out: Array = []
	for i in skin.get_bind_count():
		var nm := String(skin.get_bind_name(i))
		if nm == "":
			var b := skin.get_bind_bone(i)
			nm = sk.get_bone_name(b) if b >= 0 else ""
		out.append(nm)
	return out

## Doelbot in het eindskelet voor een bot van het bronskelet: zelfde naam, anders het dichtstbijzijnde voorouderbot
## dat het eindskelet wel heeft.
static func _target_bone(src_sk: Skeleton3D, nm: String, dst: Skeleton3D) -> int:
	var b := dst.find_bone(nm)
	if b >= 0:
		return b
	var s := src_sk.find_bone(nm)
	while s >= 0:
		var t := dst.find_bone(src_sk.get_bone_name(s))
		if t >= 0:
			return t
		s = src_sk.get_bone_parent(s)
	return dst.find_bone("head")

## Nieuwe bot-/gewichtsarrays (4 invloeden, bot-index = index in het eindskelet).
static func _remap_weights(arrays: Array, bind_to_dst: Array) -> Array:
	var inf := _influences(arrays)
	var n: int = arrays[Mesh.ARRAY_VERTEX].size()
	var nb := PackedInt32Array()
	var nw := PackedFloat32Array()
	nb.resize(n * 4)
	nw.resize(n * 4)
	if inf.is_empty():
		return [nb, nw]
	var k: int = inf[0]
	var bones = inf[1]
	var wts = inf[2]
	for v in n:
		var acc := {}
		for j in k:
			var w: float = wts[v * k + j]
			if w <= 0.0:
				continue
			var t: int = bind_to_dst[bones[v * k + j]]
			acc[t] = acc.get(t, 0.0) + w
		var keys := acc.keys()
		keys.sort_custom(func(a, b): return acc[a] > acc[b])
		var tot := 0.0
		for j in mini(4, keys.size()):
			tot += acc[keys[j]]
		for j in 4:
			if j < keys.size() and tot > 0.0:
				nb[v * 4 + j] = keys[j]
				nw[v * 4 + j] = acc[keys[j]] / tot
			else:
				nb[v * 4 + j] = 0
				nw[v * 4 + j] = 0.0
	return [nb, nw]

## Zet een mesh om naar het eindskelet (zelfde vertices, nieuwe botindices). `shapes`: per surface een lijst
## blendshape-arrays (of leeg).
func _rebind_mesh(mi: MeshInstance3D, src_sk: Skeleton3D, dst: Skeleton3D, dg: Array, xf: Transform3D, label: String) -> ArrayMesh:
	var im: ArrayMesh = mi.mesh
	var names := _bind_names(mi.skin, src_sk)
	var b2d: Array = []
	for nm in names:
		b2d.append(_target_bone(src_sk, nm, dst))
	var out := ImporterMesh.new()
	var tris := 0
	for s in im.get_surface_count():
		var arr := im.surface_get_arrays(s)
		var w := _remap_weights(arr, b2d)
		arr[Mesh.ARRAY_BONES] = w[0]
		arr[Mesh.ARRAY_WEIGHTS] = w[1]
		_xf_arrays(arr, xf * _mesh_to_skel(mi.skin, src_sk))
		out.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, label if im.get_surface_count() == 1 else "%s_%d" % [label, s], 0)
		tris += arr[Mesh.ARRAY_INDEX].size() / 3
	out.generate_lods(25.0, 60.0, [])
	_p("  %s: %d oppervlak(ken), %d driehoeken" % [label, im.get_surface_count(), tris])
	return out.get_mesh()

## Bakt de ARKit-poses tot blendshapes. Geeft {"Head": ArrayMesh, "Eyes": ArrayMesh}.
func _bake_face(mi: MeshInstance3D, fsk: Skeleton3D, dst: Skeleton3D, dg: Array, ap: AnimationPlayer, poses: Dictionary, tf: Transform3D) -> Dictionary:
	var im: ArrayMesh = mi.mesh
	var skin: Skin = mi.skin
	var names := _bind_names(skin, fsk)
	var surf_names := _face_surface_names(im)
	_p("  gezicht: %d oppervlakken %s" % [im.get_surface_count(), surf_names])
	var anim: Animation = null
	if ap != null and ap.get_animation_list().size() > 0:
		anim = ap.get_animation(ap.get_animation_list()[0])
	var pose_list: Array = poses.get("poses", [])
	var fps: float = float(poses.get("fps", 24))
	# welke poses bakken: ARKit-namen (niet "Default" en niet de extra "Pose_N")
	var bake: Array = []
	for k in pose_list.size():
		var pn: String = pose_list[k]
		if pn == "Default" or pn.begins_with("Pose_"):
			continue
		if not _keep_shapes.is_empty() and not _keep_shapes.has(pn):
			continue
		bake.append([k, pn])
	if anim == null or bake.is_empty():
		_p("  let op: geen ARKit-animatie; gezicht zonder blendshapes (alleen knipperen via oogleden niet mogelijk)")
	# sporen per bot
	var tracks := {}
	if anim != null:
		for t in anim.get_track_count():
			var path := String(anim.track_get_path(t))
			var bn := path.get_slice(":", 1)
			if bn == "":
				continue
			if not tracks.has(bn):
				tracks[bn] = {}
			match anim.track_get_type(t):
				Animation.TYPE_POSITION_3D: tracks[bn]["p"] = t
				Animation.TYPE_ROTATION_3D: tracks[bn]["r"] = t
				Animation.TYPE_SCALE_3D: tracks[bn]["s"] = t
	# skinning-matrices per pose (bind-index -> Transform3D)
	var mats_default := _skin_mats(fsk, skin, anim, tracks, 0.0)
	var pose_mats: Array = []
	for b in bake:
		pose_mats.append(_skin_mats(fsk, skin, anim, tracks, float(b[0]) / fps))
	# eindskelet: bind -> doelbot
	var b2d: Array = []
	for nm in names:
		b2d.append(_target_bone(fsk, nm, dst))     # oogbotten bestaan in het eindskelet: zelfde naam
	# per eindbot: verplaatsing van de gezichts-rustpose naar de lichaams-rustpose
	var fg := _global_rest(fsk)
	for k in fg.size():
		fg[k] = tf * (fg[k] as Transform3D)
	var conform := {}
	var worst := 0.0
	for t in dst.get_bone_count():
		var fb := fsk.find_bone(dst.get_bone_name(t))
		var c := Transform3D.IDENTITY
		if fb >= 0:
			c = (dg[t] as Transform3D) * (fg[fb] as Transform3D).affine_inverse()
		conform[t] = c
		worst = maxf(worst, c.origin.length())
	_p("  gezicht naar lichaam zetten: grootste verschuiving %.3f m" % worst)
	var m2s := _mesh_to_skel(skin, fsk)
	var head := ImporterMesh.new()
	var eyes := ImporterMesh.new()
	for b in bake:
		head.add_blend_shape(b[1])
	head.set_blend_shape_mode(Mesh.BLEND_SHAPE_MODE_RELATIVE)
	var stats := {}
	for s in im.get_surface_count():
		var sn: String = surf_names[s]
		if SKIP_SURF.has(sn):
			continue
		var arr := im.surface_get_arrays(s)
		# skinning gebeurt in mesh-ruimte (met de bind-poses); de basis voor de blendshapes in skelet-ruimte
		var verts_m: PackedVector3Array = (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).duplicate()
		var norms_m: PackedVector3Array = (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		_xf_arrays(arr, m2s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var inf := _influences(arr)
		var w := _remap_weights(arr, b2d)
		var deform := DEFORM_SURF.has(sn)
		var shapes: Array = []
		if deform:
			var base_p := _skin_positions(verts_m, norms_m, inf, mats_default)
			for pi in bake.size():
				var sp := _skin_positions(verts_m, norms_m, inf, pose_mats[pi])
				var nv := PackedVector3Array()
				var nn := PackedVector3Array()
				nv.resize(verts.size())
				nn.resize(verts.size())
				var mx := 0.0
				for v in verts.size():
					var d: Vector3 = sp[0][v] - base_p[0][v]
					nv[v] = verts[v] + d
					var dn: Vector3 = sp[1][v] - base_p[1][v]
					nn[v] = (norms[v] + dn).normalized() if norms.size() > 0 else Vector3.UP
					mx = maxf(mx, d.length())
				var sa: Array = []
				sa.resize(Mesh.ARRAY_MAX)
				sa[Mesh.ARRAY_VERTEX] = nv
				sa[Mesh.ARRAY_NORMAL] = nn
				if arr[Mesh.ARRAY_TANGENT] != null:
					sa[Mesh.ARRAY_TANGENT] = arr[Mesh.ARRAY_TANGENT]
				shapes.append(sa)
				if sn == "head":
					stats[bake[pi][1]] = mx
		arr[Mesh.ARRAY_BONES] = w[0]
		arr[Mesh.ARRAY_WEIGHTS] = w[1]
		# gezicht naar de rustpose van het lichaamsskelet zetten (bij een eigen MetaHuman passen ze al; bij het
		# archetype zit het hoofd anders op de nek)
		_xf_arrays(arr, tf)
		for sa in shapes:
			_xf_arrays(sa, tf)
		var cv := _conform(arr[Mesh.ARRAY_VERTEX], arr[Mesh.ARRAY_NORMAL], w, conform)
		arr[Mesh.ARRAY_VERTEX] = cv[0]
		arr[Mesh.ARRAY_NORMAL] = cv[1]
		for sa in shapes:
			var cs := _conform(sa[Mesh.ARRAY_VERTEX], sa[Mesh.ARRAY_NORMAL], w, conform)
			# RELATIVE-modus: posities als verschil t.o.v. de basis; normalen absoluut
			var dv: PackedVector3Array = cs[0]
			var bv: PackedVector3Array = cv[0]
			for v in dv.size():
				dv[v] -= bv[v]
			sa[Mesh.ARRAY_VERTEX] = dv
			sa[Mesh.ARRAY_NORMAL] = cs[1]
		_p("    %s: %d vertices, %d driehoeken" % [sn, verts.size(), arr[Mesh.ARRAY_INDEX].size() / 3])
		if sn == "head":
			arr[Mesh.ARRAY_COLOR] = _face_colors(arr)
		if deform:
			# geen attribuutcompressie met blendshapes: dat geeft in Godot 4.8 kapotte vormen
			head.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, shapes, {}, null, sn, 0)
		else:
			eyes.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, null, sn, COMPRESS)
	var line := "  blendshapes (grootste verplaatsing, mm):"
	for k in stats:
		line += " %s=%.1f" % [k, stats[k] * 1000.0]
	_p(line)
	head.generate_lods(25.0, 60.0, [])
	eyes.generate_lods(25.0, 60.0, [])
	return {"Head": head.get_mesh(), "Eyes": eyes.get_mesh() if eyes.get_surface_count() > 0 else null}

## Vertices (en normalen) met de lichaamsgewichten van de gezichts- naar de lichaams-rustpose zetten.
static func _conform(verts: PackedVector3Array, norms: PackedVector3Array, w: Array, conform: Dictionary) -> Array:
	var n := verts.size()
	var ov := PackedVector3Array()
	var on := PackedVector3Array()
	ov.resize(n)
	on.resize(n)
	var nb: PackedInt32Array = w[0]
	var nw: PackedFloat32Array = w[1]
	var has_n := norms.size() == n
	for v in n:
		var p := Vector3.ZERO
		var q := Vector3.ZERO
		for j in 4:
			var ww: float = nw[v * 4 + j]
			if ww <= 0.0:
				continue
			var c: Transform3D = conform[nb[v * 4 + j]]
			p += (c * verts[v]) * ww
			if has_n:
				q += (c.basis * norms[v]) * ww
		ov[v] = p
		on[v] = q.normalized() if has_n else Vector3.UP
	return [ov, on]

## Namen van de gezichtsoppervlakken: sections.json (uit UE) of de vaste volgorde van SKM_Face.
func _face_surface_names(im: ArrayMesh) -> Array:
	# 1. eigen namen uit de FBX (materiaalnaam); Godot zet oppervlakken zonder bekend materiaal ("Fbx Default Material")
	#    soms in een andere volgorde dan UE. Die krijgen de nog niet gebruikte namen uit sections.json, in volgorde.
	var own: Array = []
	var known := 0
	for s in im.get_surface_count():
		var c := _canon_surface(im.surface_get_name(s))
		own.append(c if FACE_SURF_ORDER.has(c) else "")
		if FACE_SURF_ORDER.has(c):
			known += 1
	if known > 0 and known < im.get_surface_count():
		var rest: Array = []
		for nm in _sections_face():
			if not own.has(nm):
				rest.append(nm)
		for s in own.size():
			if own[s] == "" and not rest.is_empty():
				own[s] = rest.pop_front()
		if not own.has(""):
			return own
	return _sections_names(im)

func _sections_face() -> Array:
	var p := _src.path_join("sections.json")
	var out: Array = []
	if FileAccess.file_exists(p):
		var js = JSON.parse_string(FileAccess.get_file_as_string(p))
		if typeof(js) == TYPE_DICTIONARY and js.has("face"):
			for nm in js["face"]:
				out.append(_canon_surface(String(nm)))
	return out

func _sections_names(im: ArrayMesh) -> Array:
	var p := _src.path_join("sections.json")
	var out: Array = []
	if FileAccess.file_exists(p):
		var js = JSON.parse_string(FileAccess.get_file_as_string(p))
		if typeof(js) == TYPE_DICTIONARY and js.has("face"):
			for nm in js["face"]:
				var c := _canon_surface(String(nm))
				# onbekende slotnaam (bv. "slot-1": LOD-sectie zonder eigen slot): vaste volgorde
				if not FACE_SURF_ORDER.has(c) and out.size() < FACE_SURF_ORDER.size():
					c = FACE_SURF_ORDER[out.size()]
				out.append(c)
	if out.size() != im.get_surface_count():
		out = FACE_SURF_ORDER.slice(0, im.get_surface_count())
	return out

## "head_LOD1_shader_shader" -> "head", "eyeLeft_shader_shader" -> "eyeLeft", "eyelashes_HiLOD_shader" -> "eyelashes".
static func _canon_surface(s: String) -> String:
	for c in ["eyeLeft", "eyeRight", "eyeshell", "eyelashes", "eyeEdge", "teeth", "saliva", "cartilage", "head"]:
		if s.to_lower().begins_with(c.to_lower()):
			return c
	return s

## Skinning-matrix per bind-index voor de pose op tijdstip t (sporen uit de animatie, anders rust).
func _skin_mats(sk: Skeleton3D, skin: Skin, anim: Animation, tracks: Dictionary, t: float) -> Array:
	var n := sk.get_bone_count()
	var g: Array = []
	g.resize(n)
	for b in n:
		var rest := sk.get_bone_rest(b)
		var pos := rest.origin
		var rot := rest.basis.get_rotation_quaternion()
		var scl := rest.basis.get_scale()
		var tr = tracks.get(String(sk.get_bone_name(b)))
		if tr != null and anim != null:
			if tr.has("p"):
				pos = anim.position_track_interpolate(tr["p"], t)
			if tr.has("r"):
				rot = anim.rotation_track_interpolate(tr["r"], t)
			if tr.has("s"):
				scl = anim.scale_track_interpolate(tr["s"], t)
		var local := Transform3D(Basis(rot).scaled(scl), pos)
		var p := sk.get_bone_parent(b)
		g[b] = (g[p] * local) if p >= 0 else local
	var m: Array = []
	for i in skin.get_bind_count():
		var b := skin.get_bind_bone(i)
		if b < 0:
			b = sk.find_bone(skin.get_bind_name(i))
		m.append((g[b] as Transform3D) * skin.get_bind_pose(i) if b >= 0 else Transform3D.IDENTITY)
	return m

## Linear blend skinning: [posities, normalen].
static func _skin_positions(verts: PackedVector3Array, norms: PackedVector3Array, inf: Array, mats: Array) -> Array:
	var n := verts.size()
	var op := PackedVector3Array()
	var on := PackedVector3Array()
	op.resize(n)
	on.resize(n)
	if inf.is_empty():
		return [verts, norms]
	var k: int = inf[0]
	var bones = inf[1]
	var wts = inf[2]
	var has_n := norms.size() == n
	for v in n:
		var p := Vector3.ZERO
		var nn := Vector3.ZERO
		var vp := verts[v]
		var vn := norms[v] if has_n else Vector3.UP
		for j in k:
			var w: float = wts[v * k + j]
			if w <= 0.0:
				continue
			var mt: Transform3D = mats[bones[v * k + j]]
			p += (mt * vp) * w
			nn += (mt.basis * vn) * w
		op[v] = p
		on[v] = nn
	return [op, on]

# ------------------------------------------------------------------ occlusie en haarlijn per vertex

## Vertexkleur van de huid (game/shaders/metahuman_skin.gdshader): r = ambient occlusion (stralen over de halve bol,
## reikwijdte AO_REACH), g = haardichtheid rond het punt (zie _density_at: 1 onder het kapsel, 0 op kale huid).
const AO_RAYS := 64
const AO_REACH := 0.09
## Haar in de buurt: aandeel van de hoofdhuid binnen DENS_R voxels met haar erop. Op een rechte haarlijn ~0,5, in een
## inham (slaap) hoger: die kleurt dus vanzelf dicht en wordt rond in plaats van hoekig.
const DENS_CELL := 0.004
const DENS_R := 5
var _bare := PackedVector3Array()      # hoofdpunten zonder haar (skeletruimte), voor de rand van de helm
var _helm_texels := {}                 # Vector2i -> plaats (skeletruimte)


func _face_colors(arr: Array) -> PackedColorArray:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var faces := PackedVector3Array()
	faces.resize(idx.size())
	for i in idx.size():
		faces[i] = v[idx[i]]
	var tm := TriangleMesh.new()
	tm.create_from_faces(faces)
	# cosinus-gewogen richtingen (Fibonacci-spiraal op de eenheidsschijf)
	var dirs := PackedVector3Array()
	for k in AO_RAYS:
		var r := sqrt((k + 0.5) / AO_RAYS)
		var a := k * 2.399963
		dirs.append(Vector3(r * cos(a), r * sin(a), sqrt(maxf(0.0, 1.0 - r * r))))
	var hair := _cover_density()
	# naadvertices (zelfde plek, andere UV) delen hun waarde, anders zie je de UV-naad
	var memo := {}
	var out := PackedColorArray()
	out.resize(v.size())
	for i in v.size():
		var key := Vector3i(v[i] * 20000.0)
		if memo.has(key):
			out[i] = memo[key]
			continue
		var nn := n[i].normalized()
		var tx := nn.cross(Vector3.UP if absf(nn.y) < 0.9 else Vector3.RIGHT).normalized()
		var ty := nn.cross(tx)
		var from := v[i] + nn * 0.0006
		var occ := 0.0
		for d in dirs:
			var hit := tm.intersect_ray(from, tx * d.x + ty * d.y + nn * d.z)
			if not hit.is_empty():
				occ += 1.0 - clampf(from.distance_to(hit["position"]) / AO_REACH, 0.0, 1.0)
		var c := Color(1.0 - occ / AO_RAYS, smoothstep(0.1, 0.48, _density_at(hair, v[i])), 0.0, 1.0)
		if c.g < 0.35:
			_bare.append(v[i])
		memo[key] = c
		out[i] = c
	var lo := 1.0
	var hn := 0
	for c in out:
		lo = minf(lo, c.r)
		hn += 1 if c.g > 0.0 else 0
	_p("    occlusie per vertex: minimum %.2f; haarlijn op %d vertices (%d haarvoxels)" % [lo, hn, hair.get("vox", {}).size()])
	_plant_points(arr, hair)
	return out

## Plekken voor losse plukjes langs de haarlijn: kale huid boven de ogen en voor de oren met veel haar eromheen. Op een
## rechte haarlijn is dat een strook van een paar mm, in de inham bij de slaap veel meer.
const PLANT_MIN := 0.33
const PLANT_AREA := 8.0e-6             # m2 per plukje
var _plant: Array = []                 # [plaats, normaal] (skeletruimte)
var _eye_mid := Vector3.ZERO
var _fwd := Vector3.ZERO
func _plant_points(arr: Array, hair: Dictionary) -> void:
	_plant.clear()
	if hair.is_empty() or _fwd == Vector3.ZERO:
		return
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for t in range(0, ix.size(), 3):
		var a := v[ix[t]]
		if a.y < _eye_mid.y + 0.012 or (a - _eye_mid).dot(_fwd) < -0.07:
			continue
		var b := v[ix[t + 1]]
		var c := v[ix[t + 2]]
		var want := (b - a).cross(c - a).length() * 0.5 / PLANT_AREA
		var cnt := int(want) + (1 if rng.randf() < want - int(want) else 0)
		for q in cnt:
			var r := sqrt(rng.randf())
			var s := rng.randf()
			var p := a * (1.0 - r) + b * (r * (1.0 - s)) + c * (r * s)
			var d := _density_at(hair, p)
			if d > PLANT_MIN and (d < 0.97 or not _covered(hair, p)) and rng.randf() < (d - PLANT_MIN) * 7.0:
				_plant.append([p, (n[ix[t]] * (1.0 - r) + n[ix[t + 1]] * (r * (1.0 - s)) + n[ix[t + 2]] * (r * s)).normalized()])
	_p("    %d plukjes langs de haarlijn" % _plant.size())

## Ligt er haar (helm) vlak boven dit punt van de huid?
static func _covered(d: Dictionary, p: Vector3) -> bool:
	var c := _cell(p)
	for x in range(-2, 3):
		for y in range(-2, 3):
			for z in range(-2, 3):
				if d["vox"].has(c + Vector3i(x, y, z)):
					return true
	return false

## Kopieert voor elk plantpunt de kaart waarvan de wortel er het dichtst bij ligt. `xf`: mesh -> skeletruimte.
func _plant_cards(src: ArrayMesh, xf: Transform3D) -> ArrayMesh:
	if _plant.is_empty():
		return src
	var a := src.surface_get_arrays(0)
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var base := v.size()
	var par := PackedInt32Array(range(base))
	for t in range(0, ix.size(), 3):
		for e in 2:
			var r0 := _root(par, ix[t + e])
			par[r0] = _root(par, ix[t + e + 1])
	var tris := {}
	for t in range(0, ix.size(), 3):
		var r := _root(par, ix[t])
		if not tris.has(r):
			tris[r] = PackedInt32Array()
		tris[r].append_array(ix.slice(t, t + 3))
	var roots := []                                  # [wortel, indices]: dunne kaarten (korte of open plukjes)
	for r in tris:
		var lo := INF
		for q in tris[r]:
			lo = minf(lo, uv[q].y)
		var s := Vector3.ZERO
		var n := 0
		var hi := 0.0
		var u := 0.0
		for q in tris[r]:
			if uv[q].y < lo + 0.002:
				s += v[q]
				n += 1
			u = maxf(u, uv[q].x)
		s /= n
		for q in tris[r]:
			hi = maxf(hi, v[q].distance_to(s))
		if hi < 0.035 and (lo > 0.3 or u > 0.3):
			roots.append([s, tris[r]])
	if roots.is_empty():
		return src
	var inv := xf.affine_inverse()
	var take := PackedInt32Array()
	var nv := PackedVector3Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = 13
	for p in _plant:
		var at: Vector3 = inv * (p[0] + p[1] * 0.0008)
		var best := []
		var bd := INF
		for r in roots:
			var d: float = at.distance_squared_to(r[0]) * rng.randf_range(0.7, 1.4)
			if d < bd:
				bd = d
				best = r
		if bd > 0.02 * 0.02:
			continue
		var map := {}
		var rot := Basis(inv.basis.orthonormalized() * (p[1] as Vector3), rng.randf_range(-0.25, 0.25)) * rng.randf_range(0.55, 0.85)
		for q in best[1]:
			if not map.has(q):
				map[q] = base + take.size()
				take.append(q)
				nv.append(at + rot * (v[q] - best[0]))
			ix.append(map[q])
	for ch in a.size():
		if a[ch] == null or ch == Mesh.ARRAY_INDEX:
			continue
		if ch == Mesh.ARRAY_VERTEX:
			a[ch].append_array(nv)
			continue
		var stride: int = a[ch].size() / base
		for q in take:
			a[ch].append_array(a[ch].slice(q * stride, (q + 1) * stride))
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_name(0, src.surface_get_name(0))
	return m

## Elke texel van de haarhelm met haar erop -> plaats in de skeletruimte (net als het gezicht).
func _raster_helmet(img: Image) -> void:
	_helm_texels.clear()
	var p := _src.path_join("extra/hair_helmet.gltf")
	var sc := _load_gltf(p) if FileAccess.file_exists(p) else null
	if sc == null:
		return
	var w := img.get_width()
	var h := img.get_height()
	var mis: Array = []
	_find_all(sc, "MeshInstance3D", mis)
	for m in mis:
		var xf: Transform3D = (m as MeshInstance3D).transform
		for s in m.mesh.get_surface_count():
			var a: Array = m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
			for q in range(0, ix.size(), 3):
				var t := [uv[ix[q]] * Vector2(w, h), uv[ix[q + 1]] * Vector2(w, h), uv[ix[q + 2]] * Vector2(w, h)]
				var bb := Rect2(t[0], Vector2.ZERO).expand(t[1]).expand(t[2])
				for y in range(int(bb.position.y), int(bb.end.y) + 1):
					for x in range(int(bb.position.x), int(bb.end.x) + 1):
						var c := Vector2(x + 0.5, y + 0.5)
						var den: float = (t[1] - t[0]).cross(t[2] - t[0])
						if absf(den) < 1e-6:
							continue
						var b1: float = (c - t[0]).cross(t[2] - t[0]) / den
						var b2: float = (t[1] - t[0]).cross(c - t[0]) / den
						if b1 < -0.02 or b2 < -0.02 or b1 + b2 > 1.02:
							continue
						var k := Vector2i(posmod(x, w), posmod(y, h))
						if img.get_pixelv(k).a > ALPHA_SCISSOR:
							_helm_texels[k] = xf * (v[ix[q]] * (1.0 - b1 - b2) + v[ix[q + 1]] * b1 + v[ix[q + 2]] * b2)
	sc.free()

static func _cell(p: Vector3) -> Vector3i:
	return Vector3i((p / DENS_CELL).floor())

## Voxels (DENS_CELL) met haar; leeg als er geen helm is. "full" = dichtheid midden in het haar.
func _cover_density() -> Dictionary:
	var t := _src.path_join("textures/hair_helmet.png")
	if not FileAccess.file_exists(t):
		return {}
	var img := Image.load_from_file(t)
	img.convert(Image.FORMAT_RGBA8)
	_raster_helmet(img)
	var vox := {}
	for k in _helm_texels:
		vox[_cell(_helm_texels[k])] = true
	var d := {"vox": vox, "full": 1.0}
	var smp: Array = []
	var keys := vox.keys()
	for k in range(0, keys.size(), maxi(1, keys.size() / 300)):
		smp.append(_density_at(d, (Vector3(keys[k]) + Vector3.ONE * 0.5) * DENS_CELL))
	smp.sort()
	if not smp.is_empty():
		d["full"] = smp[smp.size() * 3 / 4]
	return d

static func _density_at(d: Dictionary, p: Vector3) -> float:
	if d.is_empty():
		return 0.0
	var c := _cell(p)
	var n := 0
	for x in range(-DENS_R, DENS_R + 1):
		for y in range(-DENS_R, DENS_R + 1):
			for z in range(-DENS_R, DENS_R + 1):
				if x * x + y * y + z * z <= DENS_R * DENS_R and d["vox"].has(c + Vector3i(x, y, z)):
					n += 1
	return n / float(d["full"])

## De helm eindigt niet in een harde lijn maar rafelt per streng uit over HELMET_FADE: de kaarten vormen de haarlijn.
## Afstand tot kale huid in 3D, zodat de naden tussen de UV-eilanden dicht blijven.
const HELMET_FADE := 0.015
func _fade_helmet(img: Image) -> void:
	var grid := {}
	for b in _bare:
		var c := Vector3i((b / HELMET_FADE).floor())
		if not grid.has(c):
			grid[c] = PackedVector3Array()
		grid[c].append(b)
	for k in _helm_texels:
		var p: Vector3 = _helm_texels[k]
		var c := Vector3i((p / HELMET_FADE).floor())
		var near := HELMET_FADE
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for b in grid.get(c + Vector3i(x, y, z), PackedVector3Array()):
						near = minf(near, p.distance_to(b))
		var px := img.get_pixelv(k)
		var seed01 := fposmod(px.r * 37.0 + px.g * 11.0, 1.0)
		px.a *= clampf(lerpf(-0.4, 1.5, near / HELMET_FADE) + (seed01 - 0.5) * 0.9, 0.0, 1.0)
		img.set_pixelv(k, px)

# ------------------------------------------------------------------ LOD's voor kaarten

## [randlengte (m), deel van de kaarten, breedtefactor]. Godot kiest het niveau waarvan de randlengte kleiner is dan ~1 pixel:
## de stoel naast de speler (~1 m) blijft op vol detail, de overkant van de tafel krijgt minder maar bredere kaarten.
const CARD_LODS := {
	"hair": [[0.00105, 0.55, 1.45], [0.0019, 0.28, 2.1]],
	"brows": [[0.00105, 0.6, 1.5], [0.0019, 0.4, 2.0]],
}

## Kaarten (losse stroken) laten zich niet vereenvoudigen door randen samen te voegen: dan verdwijnt het haar. Elk niveau
## houdt een vaste, willekeurige selectie over die zoveel breder is dat de dekking gelijk blijft.
static func _card_lods(src: ArrayMesh, levels: Array) -> ArrayMesh:
	var m := ArrayMesh.new()
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		var par := PackedInt32Array(range(v.size()))
		for t in range(0, ix.size(), 3):
			for e in 2:
				var r0 := _root(par, ix[t + e])
				var r1 := _root(par, ix[t + e + 1])
				par[r0] = r1
		var tris := {}                                  # kaart -> indices
		for t in range(0, ix.size(), 3):
			var r := _root(par, ix[t])
			if not tris.has(r):
				tris[r] = PackedInt32Array()
			tris[r].append_array(ix.slice(t, t + 3))
		var order := tris.keys()
		var rng := RandomNumberGenerator.new()
		rng.seed = 5
		for i in range(order.size() - 1, 0, -1):
			var j := rng.randi_range(0, i)
			var tmp = order[i]
			order[i] = order[j]
			order[j] = tmp
		var lods := {}
		for lv in levels:
			var li := PackedInt32Array()
			var take := PackedInt32Array()               # gekozen oude vertices, in volgorde van de nieuwe
			var nv := PackedVector3Array()
			var base: int = (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			for i in int(order.size() * float(lv[1])):
				var card: PackedInt32Array = tris[order[i]]
				var map := {}
				for q in card:
					if not map.has(q):
						map[q] = base + take.size()
						take.append(q)
					li.append(map[q])
				for q in map:
					var other := Vector3.ZERO
					var n := 0
					for o in map:
						if absf(uv[o].y - uv[q].y) < 0.002 and absf(uv[o].x - uv[q].x) > 0.01:
							other += v[o]
							n += 1
					nv.append(v[q] if n == 0 else v[q] + (v[q] - other / n) * 0.5 * (float(lv[2]) - 1.0))
			for ch in a.size():
				if a[ch] == null or ch == Mesh.ARRAY_INDEX:
					continue
				if ch == Mesh.ARRAY_VERTEX:
					a[ch].append_array(nv)
					continue
				var stride: int = a[ch].size() / base
				for q in take:
					a[ch].append_array(a[ch].slice(q * stride, (q + 1) * stride))
			lods[float(lv[0])] = li
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods)
		m.surface_set_name(s, src.surface_get_name(s))
	return m

static func _root(par: PackedInt32Array, x: int) -> int:
	while par[x] != x:
		par[x] = par[par[x]]
		x = par[x]
	return x

# ------------------------------------------------------------------ extra's en texturen

## extra/<naam>.gltf: haarkaarten, wenkbrauwen, kleding. Geskind (met skin) -> op het eindskelet zetten;
## statisch -> aan het "head"-bot hangen (BoneAttachment3D).
func _extras(root: Node3D, sk: Skeleton3D, sg: Array, skin: Skin, bsk: Skeleton3D) -> void:
	var dir := _src.path_join("extra")
	if not DirAccess.dir_exists_absolute(dir):
		return
	for f in DirAccess.get_files_at(dir):
		if not f.ends_with(".gltf") or f.ends_with("_godot.gltf"):
			continue
		var sc := _load_gltf(dir.path_join(f))
		if sc == null:
			continue
		var nm := f.get_basename()
		var mis: Array = []
		_find_all(sc, "MeshInstance3D", mis)
		var esk: Skeleton3D = _find(sc, "Skeleton3D")
		for m in mis:
			var mi: MeshInstance3D = m
			var node := MeshInstance3D.new()
			node.name = nm.capitalize().replace(" ", "")
			if mi.skin != null and esk != null:
				node.mesh = _rebind_mesh(mi, esk, sk, sg, _node_xf(esk), nm)
				node.skin = skin
				sk.add_child(node)
				node.owner = root
				node.skeleton = NodePath("..")
			else:
				var ba := BoneAttachment3D.new()
				ba.name = nm.capitalize().replace(" ", "") + "Attach"
				ba.bone_name = "head"
				sk.add_child(ba)
				ba.owner = root
				var hg: Transform3D = sg[sk.find_bone("head")]
				node.transform = hg.affine_inverse() * mi.global_transform if mi.is_inside_tree() else hg.affine_inverse() * mi.transform
				node.mesh = mi.mesh
				if nm == "hair":
					node.mesh = _plant_cards(mi.mesh, hg * node.transform)
				if CARD_LODS.has(nm):
					node.mesh = _card_lods(node.mesh, CARD_LODS[nm])
				ba.add_child(node)
				node.owner = root
			_p("  extra: %s (%s)" % [nm, "geskind" if node.skin != null else "aan het hoofd"])
		sc.free()

func _textures(out: String) -> void:
	var dir := _src.path_join("textures")
	if not DirAccess.dir_exists_absolute(dir):
		_p("  geen texturen in %s (alleen vormen/kleuren)" % dir)
		return
	for t in TEX:
		var p := ""
		for ext in [".png", ".tga", ".jpg"]:
			if FileAccess.file_exists(dir.path_join(t[0] + ext)):
				p = dir.path_join(t[0] + ext)
				break
		if p == "":
			continue
		var img := Image.load_from_file(p)
		if img == null or img.is_empty():
			continue
		var alpha: bool = t[5]
		img.convert(Image.FORMAT_RGBA8 if alpha else Image.FORMAT_RGB8)
		var size: int = t[2]
		if img.get_width() > size or img.get_height() > size:
			img.resize(mini(size, img.get_width()), mini(size, img.get_height()), Image.INTERPOLATE_LANCZOS)
		if alpha:
			if t[1] == "hair_helmet":
				_fade_helmet(img)
			img.fix_alpha_edges()
			var res: String = out + t[1] + ".res"
			ResourceSaver.save(_soft_texture(img) if SOFT_TEX.has(t[1]) else _coverage_texture(img, ALPHA_SCISSOR), res)
			if FileAccess.file_exists(out + t[1] + ".webp"):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(out + t[1] + ".webp"))
				DirAccess.remove_absolute(ProjectSettings.globalize_path(out + t[1] + ".webp.import"))
			_p("  %s %dx%d %d KB (dekking-mipmaps)" % [res.get_file(), img.get_width(), img.get_height(), FileAccess.get_file_as_bytes(res).size() / 1024])
			continue
		var dst: String = out + t[1] + ".webp"
		img.save_webp(ProjectSettings.globalize_path(dst), true, t[3])
		_write_import(dst, t[4], alpha)
		_p("  %s %dx%d %d KB" % [dst.get_file(), img.get_width(), img.get_height(), FileAccess.get_file_as_bytes(dst).size() / 1024])

## Drempel van de alpha-scissor in de haar-/wimpermaterialen (metahuman_avatar_builder._alpha_card).
const ALPHA_SCISSOR := 0.35

## Kaarten die met alpha-blend getekend worden (wenkbrauwen, wimpers): gewone mipmaps, anders worden ze op afstand dik.
const SOFT_TEX := ["brows", "eyelashes"]

static func _soft_texture(src: Image) -> PortableCompressedTexture2D:
	var img := src.duplicate() as Image
	img.generate_mipmaps()
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)
	var t := PortableCompressedTexture2D.new()
	t.create_from_image(img, PortableCompressedTexture2D.COMPRESSION_MODE_BPTC)
	return t

## Alpha-kaarten met gewone mipmaps "verdunnen" op afstand: dunne haren middelen weg tot onder de scissor-drempel en
## het kapsel wordt kaal. Hier per mipniveau de alpha opschalen zodat het deel boven de drempel gelijk blijft aan
## niveau 0 (coverage-preserving mipmaps). Opslag als PortableCompressedTexture2D in BC7 (eigen mipmaps blijven behouden, een kwart van het geheugen).
static func _coverage_texture(src: Image, thr: float) -> PortableCompressedTexture2D:
	var img := src.duplicate() as Image
	img.convert(Image.FORMAT_RGBA8)
	var w := img.get_width()
	var h := img.get_height()
	var target := _coverage(img.get_data(), thr)
	var data := img.get_data()
	var cur := img
	while w > 1 or h > 1:
		w = maxi(1, w / 2)
		h = maxi(1, h / 2)
		var m := cur.duplicate() as Image
		m.resize(w, h, Image.INTERPOLATE_BILINEAR)
		var b := m.get_data()
		_scale_alpha(b, target, thr)
		data.append_array(b)
		cur = Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, b)
	var full := Image.create_from_data(img.get_width(), img.get_height(), true, Image.FORMAT_RGBA8, data)
	PortableCompressedTexture2D.set_keep_all_compressed_buffers(true)   # anders slaat ResourceSaver een lege textuur op
	var t := PortableCompressedTexture2D.new()
	t.create_from_image(full, PortableCompressedTexture2D.COMPRESSION_MODE_BPTC)
	return t

static func _coverage(b: PackedByteArray, thr: float) -> float:
	var n := 0
	var lim := int(thr * 255.0)
	for i in range(3, b.size(), 4):
		if b[i] > lim:
			n += 1
	return float(n) / maxf(1.0, b.size() / 4.0)

## Schaal de alpha in b (RGBA8) zodat het deel boven thr ongeveer target is.
static func _scale_alpha(b: PackedByteArray, target: float, thr: float) -> void:
	var hist := PackedInt32Array()
	hist.resize(256)
	var n := b.size() / 4
	for i in range(3, b.size(), 4):
		hist[b[i]] += 1
	# kleinste alpha-waarde a zodat het deel met alpha >= a het doel haalt
	var want := int(target * n)
	var acc := 0
	var a := 255
	while a > 1 and acc + hist[a] <= want:
		acc += hist[a]
		a -= 1
	var s := clampf((thr * 255.0 + 1.0) / maxf(1.0, float(a)), 1.0, 8.0)   # +1: a * s moet de drempel echt halen
	if s <= 1.001:
		return
	for i in range(3, b.size(), 4):
		b[i] = mini(255, int(b[i] * s))

func _write_import(res_path: String, normal_map: bool, alpha: bool) -> void:
	var s := "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[deps]\n\nsource_file=\"%s\"\n\n[params]\n\n" % res_path
	s += "compress/mode=2\ncompress/high_quality=%s\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\n" % ("true" if alpha else "false")
	s += "compress/normal_map=%d\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\n" % (1 if normal_map else 2)
	s += "roughness/mode=0\nroughness/src_normal=\"\"\nprocess/channel_remap/red=0\nprocess/channel_remap/green=1\nprocess/channel_remap/blue=2\nprocess/channel_remap/alpha=3\n"
	# UE-normal maps zijn DirectX-stijl: groen omdraaien voor Godot
	s += "process/fix_alpha_border=true\nprocess/premult_alpha=false\nprocess/normal_map_invert_y=%s\nprocess/hdr_as_srgb=false\n" % ("true" if normal_map else "false")
	s += "process/hdr_clamp_exposure=false\nprocess/size_limit=0\ndetect_3d/compress_to=0\n"
	var f := FileAccess.open(ProjectSettings.globalize_path(res_path + ".import"), FileAccess.WRITE)
	f.store_string(s)
	f.close()
