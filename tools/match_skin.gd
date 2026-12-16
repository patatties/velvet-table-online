extends SceneTree
## Meet per Rocketbox-model de huidkleur van het gezicht en van de handen (uit de texturen, gewogen met het oppervlak) en
## schrijft game/avatar/skin_match.gd en per model hand_mask.webp (waar op de kledingtextuur de handen zitten): daarmee trekt
## de shader de handen gelijk met het gezicht. Daarna een keer importeren.
##   godot --headless --path . --script tools/match_skin.gd -- [--write]

const Catalog = preload("res://game/avatar/rocketbox_catalog.gd")
const MASK := 512
const OUT := "res://game/avatar/skin_match.gd"

func _initialize() -> void:
	var lines := PackedStringArray()
	for i in Catalog.count():
		var id: String = Catalog.entry(i)["id"]
		var dir := Catalog.dir_of(i)
		var inst: Node = load(Catalog.scene_path(i)).instantiate()
		var sk: Skeleton3D = inst.get_node("Skeleton3D")
		var face := _median(_samples(sk.get_node("Head"), sk, dir + "head_color.webp", "face")[0])
		var h := _samples(sk.get_node("Body"), sk, dir + "body_color.webp", "hand")
		var hand := _median(h[0])
		var after := PackedStringArray()
		for k in [2, 3]:
			var c := _median(h[k])
			after.append("%.1f -> %.1f" % [lab(face).distance_to(lab(c)), lab(face).distance_to(lab(matched(c, face, hand)))])
		print("%s verschil met het gezicht (dE), voor -> na: handrug %s, handpalm %s" % [id, after[0], after[1]])
		print("%s gezicht %s hand %s dE %.1f | rug %s palm %s" % [id, _t(lab(face)), _t(lab(hand)),
			lab(face).distance_to(lab(hand)), _t(lab(_median(h[2]))), _t(lab(_median(h[3])))])
		if OS.get_cmdline_user_args().has("--write"):
			(h[1] as Image).save_webp(ProjectSettings.globalize_path(dir + "hand_mask.webp"), false)
		lines.append("\t\"%s\": [Vector3(%.4f, %.4f, %.4f), Vector3(%.4f, %.4f, %.4f)]," % [id, face.r, face.g, face.b, hand.r, hand.g, hand.b])
		inst.free()
	if OS.get_cmdline_user_args().has("--write"):
		var f := FileAccess.open(OUT, FileAccess.WRITE)
		f.store_string("extends RefCounted\n## GEMAAKT door tools/match_skin.gd, niet met de hand wijzigen.\n"
			+ "## model -> [huid van het gezicht, huid van de handen (lineaire kleur)]\n"
			+ "const DATA := {\n" + "\n".join(lines) + "\n}\n")
	quit()

func _t(v: Vector3) -> String:
	return "L%.0f a%.0f b%.0f" % [v.x, v.y, v.z]

## Driehoek in het masker, met een rand van anderhalve pixel (mipmaps en filtering). Wat geen huidkleur heeft (manchet, ring)
## blijft zwart; ook de dealertextuur telt mee.
static func _fill(im: Image, texs: Array, a: Vector2, b: Vector2, c: Vector2) -> void:
	var s := float(im.get_width())
	var off := ((a + b + c) / 3.0).floor()
	var t := PackedVector2Array([(a - off) * s, (b - off) * s, (c - off) * s])
	var r := Rect2(t[0], Vector2.ZERO).expand(t[1]).expand(t[2]).grow(1.5)
	for y in range(int(r.position.y), int(r.end.y) + 1):
		for x in range(int(r.position.x), int(r.end.x) + 1):
			var p := Vector2(x + 0.5, y + 0.5)
			var hit := Geometry2D.is_point_in_polygon(p, t)
			for k in 3:
				hit = hit or Geometry2D.get_closest_point_to_segment(p, t[k], t[(k + 1) % 3]).distance_to(p) < 1.5
			var px := Vector2i(posmod(x, int(s)), posmod(y, int(s)))
			for tx in texs:
				var l := lab((tx as Image).get_pixelv(px).srgb_to_linear())
				hit = hit and l.y > 6.0 and l.z > 4.0 and l.x > 15.0
			if hit:
				im.set_pixelv(px, Color.WHITE)

## CIELAB van een lineaire kleur.
static func lab(l: Color) -> Vector3:
	var f := func(t: float) -> float: return pow(t, 1.0 / 3.0) if t > 0.008856 else 7.787 * t + 16.0 / 116.0
	var x: float = f.call((0.4124 * l.r + 0.3576 * l.g + 0.1805 * l.b) / 0.95047)
	var y: float = f.call(0.2126 * l.r + 0.7152 * l.g + 0.0722 * l.b)
	var z: float = f.call((0.0193 * l.r + 0.1192 * l.g + 0.9505 * l.b) / 1.08883)
	return Vector3(116.0 * y - 16.0, 500.0 * (x - y), 200.0 * (y - z))

## Dezelfde berekening als match_face in rocketbox_common.gdshaderinc.
static func matched(c: Color, face: Color, hand: Color) -> Color:
	var g := Color(c.r * face.r / hand.r, c.g * face.g / hand.g, c.b * face.b / hand.b)
	var y := _lum(face) * pow(_lum(c) / _lum(hand), 0.75)
	var out := Color()
	for k in 3:
		out[k] = y * lerpf(1.0, lerpf(g[k] / _lum(g), face[k] / _lum(face), 0.6), 0.92)
	return out

static func _lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

## Gewogen mediaan per kanaal van [[kleur, gewicht], ...].
static func _median(s: Array) -> Color:
	var out := Color.BLACK
	var tot := 0.0
	for e in s:
		tot += e[1]
	for k in 3:
		s.sort_custom(func(a, b): return a[0][k] < b[0][k])
		var acc := 0.0
		for e in s:
			acc += e[1]
			if acc >= tot * 0.5:
				out[k] = e[0][k]
				break
	return out

## [alles, handmasker (Image), handrug, handpalm]
func _samples(mi: MeshInstance3D, sk: Skeleton3D, tex: String, part: String) -> Array:
	var im := Image.load_from_file(ProjectSettings.globalize_path(tex))
	im.decompress()
	var a := mi.mesh.surface_get_arrays(0)
	var V: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var UV: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var B: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var W: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var per := B.size() / V.size()
	var own := PackedStringArray()
	for v in V.size():
		var best := 0
		for k in per:
			if W[v * per + k] > W[v * per + best]:
				best = k
		var b := B[v * per + best]
		own.append(String(mi.skin.get_bind_name(b)) if mi.skin.get_bind_name(b) != &"" else sk.get_bone_name(mi.skin.get_bind_bone(b)))
	var eyes := Vector3.ZERO           # midden tussen de ogen, in de ruimte van het net
	for b in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(b)) if mi.skin.get_bind_name(b) != &"" else sk.get_bone_name(mi.skin.get_bind_bone(b))
		if nm.ends_with("LEye") or nm.ends_with("REye"):
			eyes += mi.skin.get_bind_pose(b).affine_inverse().origin * 0.5
	var all: Array = []
	var top: Array = []
	var under: Array = []
	var texs: Array = [im.duplicate()]
	var dealer := "res://assets/avatars/dealer/%s_body_color.webp" % tex.get_base_dir().get_file()
	if FileAccess.file_exists(dealer):
		texs.append(Image.load_from_file(ProjectSettings.globalize_path(dealer)))
		texs[1].decompress()
	for tx in texs:
		tx.resize(MASK, MASK, Image.INTERPOLATE_TRILINEAR)
	var mask := Image.create(MASK, MASK, false, Image.FORMAT_L8)
	for t in range(0, idx.size(), 3):
		var i0 := idx[t]
		var n := (V[idx[t + 2]] - V[i0]).cross(V[idx[t + 1]] - V[i0])
		var mid := (UV[i0] + UV[idx[t + 1]] + UV[idx[t + 2]]) / 3.0
		var area := n.length()
		var c := im.get_pixelv(Vector2i(mid.posmod(1.0) * Vector2(im.get_size() - Vector2i.ONE))).srgb_to_linear()
		if part == "face":
			# voorhoofd en wangen: van voren gezien, rond de ogen, zonder ogen, brauwen, lippen en baard (geen huidkleur)
			var p := (V[i0] + V[idx[t + 1]] + V[idx[t + 2]]) / 3.0 - eyes
			if absf(p.x) < 0.075 and p.length() < 0.11 and _skin(im.get_pixelv(Vector2i(mid.posmod(1.0) * Vector2(im.get_size() - Vector2i.ONE)))):
				all.append([c, area])
			continue
		var bn := own[i0]
		if bn.contains("Hand") or bn.contains("Finger"):
			_fill(mask, texs, UV[i0], UV[idx[t + 1]], UV[idx[t + 2]])
			all.append([c, area])
			(top if n.normalized().z > 0.5 else under if n.normalized().z < -0.5 else []).append([c, area])
	return [all, mask, top, under]

static func _skin(c: Color) -> bool:
	var mx := maxf(c.r, maxf(c.g, c.b))
	var sat := (mx - minf(c.r, minf(c.g, c.b))) / maxf(mx, 0.001)
	return c.r > c.g and c.g > c.b * 0.97 and sat > 0.15 and sat < 0.75 and mx > 0.3
