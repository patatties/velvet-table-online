extends SceneTree
## Zet de gekozen Microsoft Rocketbox-personages (MIT) om naar compacte Godot-assets voor Velvet Table.
##
## Bron: de originele bestanden uit https://github.com/microsoft/Microsoft-Rocketbox (zie work\notes\licenses.md
## voor commit en bestandslijst), per personage een map met <naam>_facial.fbx en de TGA-texturen.
## Uitvoer per personage in res://assets/avatars/rocketbox/<id>/:
##   <id>.scn          Skeleton3D (Bip01-botten) + mesh "Body" (kleding/handen) + mesh "Head" (hoofd en haar,
##                     met alleen de blendshapes die het spel gebruikt) en automatische LOD's
##   head_color.webp, head_normal.webp, head_spec.webp, body_color.webp, body_normal.webp, body_spec.webp, hair.webp
##                     (verkleind en lossy WebP; Godot importeert ze VRAM-gecomprimeerd met mipmaps)
## Materialen worden niet opgeslagen: RocketboxAvatarBuilder maakt ze op runtime (per grafische kwaliteit).
##
## Gebruik (vanuit mod\):
##   godot_console --headless --path . --script tools/import_rocketbox.gd -- --src C:/DEV/GamesDev/velvet-table/work/downloads/rocketbox/src [--only bf01,bm02] [--no-tex] [--no-mesh]
## Daarna: godot_console --headless --path . --import   (zodat de nieuwe texturen geimporteerd worden)

const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")

## Blendshapes (ARKit-set van de Rocketbox "_facial"-modellen) die het spel gebruikt; de rest valt weg (bestandsgrootte).
const KEEP_BS := [
	"AK_01_BrowDownLeft", "AK_02_BrowDownRight", "AK_03_BrowInnerUp", "AK_04_BrowOuterUpLeft", "AK_05_BrowOuterUpRight",
	"AK_07_CheekSquintLeft", "AK_08_CheekSquintRight", "AK_09_EyeBlinkLeft", "AK_10_EyeBlinkRight",
	"AK_19_EyeSquintLeft", "AK_20_EyeSquintRight", "AK_21_EyeWideLeft", "AK_22_EyeWideRight", "AK_25_JawOpen",
	"AK_28_MouthDimpleLeft", "AK_29_MouthDimpleRight", "AK_30_MouthFrownLeft", "AK_31_MouthFrownRight",
	"AK_36_MouthPressLeft", "AK_37_MouthPressRight", "AK_42_MouthShrugLower", "AK_44_MouthSmileLeft", "AK_45_MouthSmileRight",
	"AK_50_NoseSneerLeft", "AK_51_NoseSneerRight",
]

## Texturen: bron-achtervoegsel -> [doelnaam, maximale grootte, kwaliteit, normal map]
const TEX := [
	["head_color", "head_color", 2048, 0.9, false],
	["head_normal", "head_normal", 1024, 0.94, true],
	["head_specular", "head_spec", 1024, 0.85, false],
	["body_color", "body_color", 2048, 0.86, false],
	["body_normal", "body_normal", 1024, 0.92, true],
	["body_specular", "body_spec", 1024, 0.82, false],
	["opacity_color", "hair", 1024, 0.92, false],
	["glasses_opacity_color", "glasses", 512, 0.92, false],   # alleen bij modellen met een bril (bv. Business_Female_02)
]
const OPTIONAL_TEX := ["hair", "glasses"]
const ALPHA_TEX := ["hair", "glasses"]

var _src := ""
var _only: Array = []
var _do_tex := true
var _do_mesh := true

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		match a[i]:
			"--src":
				i += 1
				_src = a[i]
			"--only":
				i += 1
				_only = Array(a[i].split(","))
			"--no-tex":
				_do_tex = false
			"--no-mesh":
				_do_mesh = false
		i += 1
	if _src == "" or not DirAccess.dir_exists_absolute(_src):
		printerr("gebruik: --src <map met Rocketbox-personages> (bestaat niet: '%s')" % _src)
		quit(2)
		return
	var fails := 0
	for k in Catalog.count():
		var e: Dictionary = Catalog.entry(k)
		if not _only.is_empty() and not _only.has(e["id"]):
			continue
		if not _convert(k, e):
			fails += 1
	quit(1 if fails > 0 else 0)

func _convert(k: int, e: Dictionary) -> bool:
	var dir := _src.path_join(e["src"])
	var out := Catalog.dir_of(k)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	print("== %s (%s)" % [e["id"], e["src"]])
	var ok := true
	if _do_tex:
		ok = _textures(dir, out) and ok
	if _do_mesh:
		ok = _mesh(dir.path_join(e["src"] + "_facial.fbx"), out, e["id"]) and ok
	return ok

# ------------------------------------------------------------------ texturen

func _find(dir: String, suffix: String) -> String:
	for f in DirAccess.get_files_at(dir):
		var lf := f.to_lower()
		# "opacity_color" mag niet de bril-textuur ("glasses_opacity_color") pakken
		if lf.contains("glasses") and not suffix.begins_with("glasses"):
			continue
		if lf.ends_with(suffix + ".tga"):
			return dir.path_join(f)
	return ""

func _textures(dir: String, out: String) -> bool:
	for t in TEX:
		var p := _find(dir, t[0])
		if p == "":
			if OPTIONAL_TEX.has(t[1]):
				print("  geen %s-textuur (komt niet voor in dit model)" % t[1])
				continue
			printerr("  ontbreekt: *%s.tga" % t[0])
			return false
		var img := Image.load_from_file(p)
		if img == null or img.is_empty():
			printerr("  kan niet laden: " + p)
			return false
		var has_alpha: bool = ALPHA_TEX.has(t[1])
		img.convert(Image.FORMAT_RGBA8 if has_alpha else Image.FORMAT_RGB8)
		var size: int = t[2]
		if img.get_width() > size or img.get_height() > size:
			img.resize(mini(size, img.get_width()), mini(size, img.get_height()), Image.INTERPOLATE_LANCZOS)
		if has_alpha:
			img.fix_alpha_edges()
		var dst: String = out + t[1] + ".webp"
		var err := img.save_webp(ProjectSettings.globalize_path(dst), true, t[3])
		if err != OK:
			printerr("  opslaan mislukt: %s (%d)" % [dst, err])
			return false
		_write_import(dst, t[4], has_alpha)
		print("  %s %dx%d %d KB" % [dst.get_file(), img.get_width(), img.get_height(), FileAccess.get_file_as_bytes(dst).size() / 1024])
	return true

func _write_import(res_path: String, normal_map: bool, alpha: bool) -> void:
	var s := "[remap]\n\nimporter=\"texture\"\ntype=\"CompressedTexture2D\"\n\n[deps]\n\nsource_file=\"%s\"\n\n[params]\n\n" % res_path
	s += "compress/mode=2\ncompress/high_quality=%s\ncompress/lossy_quality=0.7\ncompress/hdr_compression=1\n" % ("true" if alpha else "false")
	s += "compress/normal_map=%d\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\n" % (1 if normal_map else 2)
	s += "roughness/mode=0\nroughness/src_normal=\"\"\nprocess/channel_remap/red=0\nprocess/channel_remap/green=1\nprocess/channel_remap/blue=2\nprocess/channel_remap/alpha=3\n"
	s += "process/fix_alpha_border=true\nprocess/premult_alpha=false\nprocess/normal_map_invert_y=%s\nprocess/hdr_as_srgb=false\n" % ("true" if normal_map else "false")
	s += "process/hdr_clamp_exposure=false\nprocess/size_limit=0\ndetect_3d/compress_to=0\n"
	var f := FileAccess.open(ProjectSettings.globalize_path(res_path + ".import"), FileAccess.WRITE)
	f.store_string(s)
	f.close()

# ------------------------------------------------------------------ mesh en skelet

func _find_node(n: Node, cls: String) -> Node:
	if n.is_class(cls):
		return n
	for c in n.get_children():
		var r := _find_node(c, cls)
		if r != null:
			return r
	return null

func _mesh(fbx: String, out: String, id: String) -> bool:
	if not FileAccess.file_exists(fbx):
		printerr("  ontbreekt: " + fbx)
		return false
	var t0 := Time.get_ticks_msec()
	var doc := FBXDocument.new()
	var st := FBXState.new()
	var err := doc.append_from_file(fbx, st)
	if err != OK:
		printerr("  FBX laden mislukt (%d): %s" % [err, fbx])
		return false
	var scene: Node = doc.generate_scene(st)
	var sk: Skeleton3D = _find_node(scene, "Skeleton3D")
	var mi: MeshInstance3D = _find_node(scene, "MeshInstance3D")
	if sk == null or mi == null or not (mi.mesh is ArrayMesh) or mi.mesh.get_surface_count() < 2:
		printerr("  onverwachte opbouw in " + fbx)
		return false
	var src: ArrayMesh = mi.mesh
	var skin: Skin = mi.skin
	print("  FBX geladen in %.1f s: %d botten, %d blendshapes" % [(Time.get_ticks_msec() - t0) / 1000.0, sk.get_bone_count(), src.get_blend_shape_count()])
	# welke blendshapes houden we (index in de bron)
	var keep: Array = []
	var keep_names: Array = []
	for want in KEEP_BS:
		var found := -1
		for b in src.get_blend_shape_count():
			if String(src.get_blend_shape_name(b)).ends_with(want):
				found = b
				break
		if found < 0:
			print("  let op: blendshape %s ontbreekt" % want)
			continue
		keep.append(found)
		keep_names.append(want.substr(3))     # "BrowDownLeft" enz. (zonder "AK_nn_")
	# oppervlakken op naam (<code>_body, _head, _opacity = haar/wimpers met alpha, _glasses = bril)
	var surf := {}
	for s in src.get_surface_count():
		var sn := src.surface_get_name(s).to_lower()
		for kind in ["body", "head", "opacity", "glasses"]:
			if sn.ends_with("_" + kind):
				surf[kind] = s
	if not surf.has("body") or not surf.has("head"):
		printerr("  geen body/head-oppervlak in " + fbx)
		return false
	var head_s: Array = [surf["head"]]
	var head_n: Array = ["head"]
	if surf.has("opacity"):
		head_s.append(surf["opacity"])
		head_n.append("hair")
	if surf.has("glasses"):
		head_s.append(surf["glasses"])
		head_n.append("glasses")
	var body := _rebuild(src, [surf["body"]], [], [], ["body"])
	var head := _rebuild(src, head_s, keep, keep_names, head_n)
	# nieuwe scene: Node3D > Skeleton3D > Body, Head
	var root := Node3D.new()
	root.name = "RB_" + id
	sk.owner = null
	sk.get_parent().remove_child(sk)
	sk.name = "Skeleton3D"
	sk.transform = Transform3D.IDENTITY
	root.add_child(sk)
	sk.owner = root
	for c in sk.get_children():
		sk.remove_child(c)
		c.free()
	for pair in [["Body", body], ["Head", head]]:
		var m := MeshInstance3D.new()
		m.name = pair[0]
		m.mesh = pair[1]
		m.skin = skin
		sk.add_child(m)
		m.owner = root
		m.skeleton = NodePath("..")
	var ps := PackedScene.new()
	ps.pack(root)
	var path: String = out + id + ".scn"
	err = ResourceSaver.save(ps, path, ResourceSaver.FLAG_COMPRESS)
	scene.free()
	root.free()
	if err != OK:
		printerr("  opslaan mislukt: %s (%d)" % [path, err])
		return false
	print("  %s: %d KB, lichaam %d + hoofd %d driehoeken, %d blendshapes" % [path.get_file(), FileAccess.get_file_as_bytes(path).size() / 1024,
		_tris(body), _tris(head), keep.size()])
	return true

func _tris(m: ArrayMesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		t += m.surface_get_array_index_len(s) / 3
	return t

## Nieuw ArrayMesh uit een deel van de oppervlakken, met een deel van de blendshapes, plus LOD's.
func _rebuild(src: ArrayMesh, surfaces: Array, keep: Array, keep_names: Array, names: Array) -> ArrayMesh:
	var im := ImporterMesh.new()
	im.set_blend_shape_mode(src.blend_shape_mode)
	for n in keep_names:
		im.add_blend_shape(n)
	for k in surfaces.size():
		var s: int = surfaces[k]
		var arrays := src.surface_get_arrays(s)
		var bs_all := src.surface_get_blend_shape_arrays(s)
		var bs: Array = []
		for b in keep:
			var ba: Array = bs_all[b]
			var clean: Array = []
			clean.resize(Mesh.ARRAY_MAX)
			clean[Mesh.ARRAY_VERTEX] = ba[Mesh.ARRAY_VERTEX]
			clean[Mesh.ARRAY_NORMAL] = ba[Mesh.ARRAY_NORMAL]
			clean[Mesh.ARRAY_TANGENT] = ba[Mesh.ARRAY_TANGENT]
			bs.append(clean)
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arrays, bs, {}, null, names[k], 0)
	im.generate_lods(25.0, 60.0, [])
	var m := im.get_mesh()
	return m
