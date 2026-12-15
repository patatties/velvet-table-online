extends SceneTree
## Maakt de gegevens voor de character creator (game/avatar/creator_head.gd) uit een aantal MetaHuman-hoofden.
##
## Invoer: res://assets_private/metahuman/cr_<basis>/cr_<basis>.scn (tools/import_metahuman.gd --id cr_<basis> --only-shapes ...)
##         en de losse kapsels/wenkbrauwen/baarden uit <export>/hair/<naam>/ (work\metahuman\scripts\creator_shared.py)
## Uitvoer in res://assets_private/metahuman/creator/ (NIET in git, zie work\notes\metahuman.md):
##   topo.res           gedeelde topologie: UV, botten, gewichten, indices, LOD's, gebiedsmaskers
##   face_<basis>.res   per basis: vorm, normalen, occlusie en uitdrukkingen (ijl), alles t.o.v. het hoofdbot
##   hair_<naam>.res    kaarten + binding aan het hoofd + haarlijn; hair_<naam>_tex.res: textuur (neutraal grijs)
##
## MetaHuman-hoofden hebben dezelfde topologie, maar de volgorde van de vertices verschilt per export: we koppelen op
## UV (en positie bij dubbele UV's) en controleren dat de driehoeken daarna gelijk zijn.
##
## godot_console --headless --path . --script tools/import_creator.gd -- --export <map> [--bases a,b] [--hair a,b] [--steps faces,hair]

const Imp = preload("res://tools/import_metahuman.gd")
const Cat = preload("res://game/avatar/creator_catalog.gd")
const ROOT := "res://assets_private/metahuman/"
const OUT := "res://assets_private/metahuman/creator/"
const REF := "archetype"              # het hoofd waarop de kapsels van de plugin passen; levert de volgorde en de LOD's
const EPS := 0.00004                 # kleinere verplaatsingen van een uitdrukking slaan we over (m)

var _export := ""
var _ok := true

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var bases: Array = Cat.FACES.map(func(f): return f["id"])
	var hairs: Array = []
	for l in [Cat.HAIRS, Cat.BROWS, Cat.BEARDS, Cat.MOUSTACHES]:
		for h in l:
			if h["src"] != "":
				hairs.append(h["src"])
	var steps := ["faces", "hair"]
	for i in a.size():
		match a[i]:
			"--export": _export = a[i + 1]
			"--bases": bases = Array(a[i + 1].split(","))
			"--hair": hairs = Array(a[i + 1].split(","))
			"--steps": steps = Array(a[i + 1].split(","))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	if steps.has("faces"):
		_faces(bases)
		_shared()
	if _ok and steps.has("hair"):
		_hairs(hairs)
	quit(0 if _ok else 1)

func _fail(s: String) -> void:
	printerr("  FOUT: " + s)
	_ok = false

static func _save(d: Dictionary, path: String) -> void:
	var r := Resource.new()
	r.set_meta("d", d)
	ResourceSaver.save(r, path, ResourceSaver.FLAG_COMPRESS)
	print("  %s: %d KB" % [path.get_file(), FileAccess.get_file_as_bytes(path).size() / 1024])

static func _rests(sk: Skeleton3D) -> Array:
	return Imp._global_rest(sk)

## Alle oppervlakken van een basis, in vaste volgorde: {"surf": {naam: arrays}, "shapes": {naam: {vorm: [dpos, normalen]}}, ...}
func _read(id: String) -> Dictionary:
	var p := ROOT + id + "/" + id + ".scn"
	if not ResourceLoader.exists(p):
		return {}
	var n: Node3D = (load(p) as PackedScene).instantiate()
	var sk: Skeleton3D = n.get_node("Skeleton3D")
	var g := _rests(sk)
	var d := {"surf": {}, "shapes": {}, "lods": {}, "head": (g[sk.find_bone("head")] as Transform3D).origin, "bones": [], "parents": [], "rest": []}
	d["eyes"] = [(g[sk.find_bone("FACIAL_L_Eye")] as Transform3D).origin - d["head"], (g[sk.find_bone("FACIAL_R_Eye")] as Transform3D).origin - d["head"]]
	for b in sk.get_bone_count():
		d["bones"].append(sk.get_bone_name(b))
		d["parents"].append(sk.get_bone_parent(b))
		d["rest"].append(sk.get_bone_rest(b))
	d["yaw"] = sk.rotation.y
	for mn in ["Head", "Eyes"]:
		var m: ArrayMesh = (sk.get_node(mn) as MeshInstance3D).mesh
		for s in m.get_surface_count():
			var sn := m.surface_get_name(s)
			if sn == "eyeshell":                    # wordt nooit getoond
				continue
			d["surf"][sn] = m.surface_get_arrays(s)
			d["lods"][sn] = preload("res://game/avatar/metahuman_avatar_builder.gd")._lods(m, s)
			d["shapes"][sn] = {}
			var bs := m.surface_get_blend_shape_arrays(s)
			for k in bs.size():
				var nm := String(m.get_blend_shape_name(k))
				if Cat.SHAPES.has(nm):
					d["shapes"][sn][nm] = [bs[k][Mesh.ARRAY_VERTEX], bs[k][Mesh.ARRAY_NORMAL]]
	n.free()
	return d

static func _uvk(u: Vector2) -> Vector2i:
	return Vector2i(roundi(u.x * 20000.0), roundi(u.y * 20000.0))

## Volgorde: voor elke vertex van `ref` de index in `cur` (zelfde UV; bij meer kandidaten de dichtstbijzijnde normaal/plek).
func _match(ref: Array, cur: Array, off_r: Vector3, off_c: Vector3, what: String) -> PackedInt32Array:
	var ru: PackedVector2Array = ref[Mesh.ARRAY_TEX_UV]
	var cu: PackedVector2Array = cur[Mesh.ARRAY_TEX_UV]
	var out := PackedInt32Array()
	if ru.size() != cu.size():
		_fail("%s: %d tegen %d vertices" % [what, ru.size(), cu.size()])
		return out
	var by := {}
	for i in cu.size():
		var k := _uvk(cu[i])
		if not by.has(k):
			by[k] = []
		by[k].append(i)
	var used := PackedByteArray()
	used.resize(cu.size())
	var miss := 0
	var twice := 0
	for i in ru.size():
		var k := _uvk(ru[i])
		var best := -1
		var bd := INF
		for dx in [0, -1, 1]:
			for dy in [0, -1, 1]:
				for c in by.get(k + Vector2i(dx, dy), []):
					var d: float = ((ref[0][i] - off_r) - (cur[0][c] - off_c)).length() + (ref[1][i] - cur[1][c]).length() * 0.02 + cu[c].distance_to(ru[i]) * 50.0 + (0.5 if used[c] else 0.0)
					if d < bd:
						bd = d
						best = c
		if best < 0:
			miss += 1
			best = 0
		elif used[best]:
			twice += 1
		used[best] = 1
		out.append(best)
	# controle: driehoeken gelijk na omnummeren (als verzameling)
	var inv := {}
	for i in out.size():
		inv[out[i]] = i
	var tri := {}
	var ri: PackedInt32Array = ref[Mesh.ARRAY_INDEX]
	for t in range(0, ri.size(), 3):
		tri[_tri_key(ri[t], ri[t + 1], ri[t + 2])] = true
	var ci: PackedInt32Array = cur[Mesh.ARRAY_INDEX]
	var bad := 0
	for t in range(0, ci.size(), 3):
		if not tri.has(_tri_key(inv.get(ci[t], -1), inv.get(ci[t + 1], -1), inv.get(ci[t + 2], -1))):
			bad += 1
	print("    %s: %d vertices, geen UV-partner %d, dubbel %d, afwijkende driehoeken %d van %d" % [what, ru.size(), miss, twice, bad, ci.size() / 3])
	if miss > 0 or bad > ci.size() / 300:
		_fail("%s: topologie komt niet overeen" % what)
	return out

static func _tri_key(a: int, b: int, c: int) -> Vector3i:
	if a < b and a < c: return Vector3i(a, b, c)
	if b < a and b < c: return Vector3i(b, c, a)
	return Vector3i(c, a, b)

func _faces(bases: Array) -> void:
	var ref := {}
	for b in [REF] + bases:
		var id: String = "cr_" + b if ResourceLoader.exists(ROOT + "cr_" + b + "/cr_" + b + ".scn") else b
		var d := _read(id)
		if d.is_empty():
			_fail("geen scene voor %s" % b)
			return
		print("== ", b)
		var order: Array = Cat.SURFACES
		var first := ref.is_empty()
		if first:
			ref = d
		var pos := PackedVector3Array()
		var nrm := PackedVector3Array()
		var tan := PackedFloat32Array()
		var ao := PackedByteArray()
		var sh := {}
		for nm in Cat.SHAPES:
			sh[nm] = [PackedInt32Array(), PackedVector3Array(), PackedVector3Array()]
		for sn in order:
			var m := _match(ref["surf"][sn], d["surf"][sn], ref["head"], d["head"], sn)
			if not _ok:
				return
			var a: Array = d["surf"][sn]
			var base := pos.size()
			for i in m.size():
				var k := m[i]
				pos.append(a[Mesh.ARRAY_VERTEX][k] - d["head"])
				nrm.append(a[Mesh.ARRAY_NORMAL][k])
				for c in 4:
					tan.append(a[Mesh.ARRAY_TANGENT][k * 4 + c])
				ao.append(int(a[Mesh.ARRAY_COLOR][k].r * 255.0) if a[Mesh.ARRAY_COLOR] != null else 255)
			for nm in d["shapes"][sn]:
				var dv: PackedVector3Array = d["shapes"][sn][nm][0]
				var dn: PackedVector3Array = d["shapes"][sn][nm][1]
				var nn: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
				for i in m.size():
					var k := m[i]
					if dv[k].length_squared() > EPS * EPS or dn[k].distance_squared_to(nn[k]) > 0.0004:
						sh[nm][0].append(base + i)
						sh[nm][1].append(dv[k])
						sh[nm][2].append(dn[k] - nn[k])
		var tot := 0
		for nm in sh:
			tot += sh[nm][0].size()
		print("    uitdrukkingen: %d van %d waarden bewaard" % [tot, pos.size() * sh.size()])
		if first:
			_topo(d, pos, sh)
			continue
		ao = nostrils(pos, nrm, ao, (ref["surf"]["head"][Mesh.ARRAY_VERTEX] as PackedVector3Array).size())
		_save({"pos": pos, "nrm": nrm, "tan": tan, "ao": ao, "eyes": d["eyes"], "shapes": sh, "avg": _avg(b, ref, pos)}, OUT + "face_%s.res" % b)

## Gemiddelde huidkleur (lineair) van wangen en voorhoofd, om huidtinten en handen op af te stemmen.
func _avg(b: String, ref: Dictionary, pos: PackedVector3Array) -> Color:
	var p := ROOT + "cr_" + b + "/head_color.webp"
	if not FileAccess.file_exists(p):
		return Color(0.45, 0.27, 0.19)
	var img := Image.load_from_file(p)
	var uv: PackedVector2Array = ref["surf"]["head"][Mesh.ARRAY_TEX_UV]
	var eye: Vector3 = ref["eyes"][0]
	var s := Vector3.ZERO
	var n := 0
	for i in uv.size():
		var q := pos[i]
		if absf(q.x) > 0.06 or q.z < eye.z - 0.03 or q.y < eye.y - 0.05 or q.y > eye.y + 0.06 or absf(q.y - eye.y) < 0.018:
			continue
		var c := img.get_pixel(int(fposmod(uv[i].x, 1.0) * (img.get_width() - 1)), int(fposmod(uv[i].y, 1.0) * (img.get_height() - 1))).srgb_to_linear()
		s += Vector3(c.r, c.g, c.b)
		n += 1
	print("    huid: ", Color(s.x / n, s.y / n, s.z / n).linear_to_srgb())
	return Color(s.x / n, s.y / n, s.z / n)

## Texturen die voor alle gezichten gelijk zijn.
func _shared() -> void:
	var first := ROOT + "cr_" + str(Cat.FACES[0]["id"]) + "/"
	if FileAccess.file_exists(first + "teeth_color.webp"):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(first + "teeth_color.webp"), ProjectSettings.globalize_path(OUT + "teeth_color.webp"))
		DirAccess.copy_absolute(ProjectSettings.globalize_path(ROOT + "mh01/skin_micro_normal.webp"), ProjectSettings.globalize_path(OUT + "skin_micro_normal.webp"))
		var f := FileAccess.get_file_as_string(ROOT + "mh01/skin_micro_normal.webp.import")      # zelfde importinstellingen (normal map)
		var lines := PackedStringArray()
		for l in f.split("\n"):
			if not (l.begins_with("uid=") or l.begins_with("path") or l.begins_with("dest_files") or l.begins_with("metadata") or l.begins_with("valid=")):
				lines.append(l.replace("/mh01/", "/creator/"))
		var w := FileAccess.open(OUT + "skin_micro_normal.webp.import", FileAccess.WRITE)
		w.store_string("\n".join(lines))
		w.close()
	var lash := ROOT + "mh01/eyelashes.res"
	if FileAccess.file_exists(lash):
		DirAccess.copy_absolute(ProjectSettings.globalize_path(lash), ProjectSettings.globalize_path(OUT + "eyelashes.res"))

## Gedeelde topologie en de gebiedsmaskers voor het mengen.
func _topo(d: Dictionary, pos: PackedVector3Array, sh: Dictionary) -> void:
	var t := {"surf": [], "bones": d["bones"], "parents": d["parents"], "rest": d["rest"], "yaw": d["yaw"], "head": d["head"]}
	var jaw := PackedVector3Array()            # JawOpen van het archetype: onderlip en kin
	jaw.resize(pos.size())
	for i in sh["JawOpen"][0].size():
		jaw[sh["JawOpen"][0][i]] = sh["JawOpen"][1][i]
	t["jaw"] = jaw
	var base := 0
	for sn in Cat.SURFACES:
		var a: Array = d["surf"][sn]
		var n: int = a[0].size()
		t["surf"].append({"name": sn, "base": base, "n": n, "uv": a[Mesh.ARRAY_TEX_UV], "bones": a[Mesh.ARRAY_BONES], "weights": a[Mesh.ARRAY_WEIGHTS],
			"index": a[Mesh.ARRAY_INDEX], "lods": d["lods"][sn]})
		base += n
	t["regions"] = _regions(t, pos, d["eyes"])
	_save(t, OUT + "topo.res")

## Per gebied (Cat.REGIONS) een gewicht per vertex; samen altijd 1, en overal vloeiend, zodat elke mengstand een gladde
## huid geeft. Ogen, wimpers en ooghoeken volgen één oogwaarde en het gebit één mondwaarde: anders kantelen ze.
func _regions(t: Dictionary, pos: PackedVector3Array, eyes: Array) -> Array:
	var out: Array = []
	for r in Cat.REGIONS:
		var w := PackedFloat32Array()
		w.resize(pos.size())
		out.append(w)
	var em: Vector3 = (eyes[0] + eyes[1]) * 0.5
	var ipd: float = (eyes[0] - eyes[1]).length()
	var fwd := Vector3(em.x, 0, em.z).normalized()
	# mond en kin: midden van het gebit en het laagste punt van het gezicht recht onder de ogen
	var mouth := Vector3.ZERO
	var n := 0
	for s in t["surf"]:
		if s["name"] == "teeth":
			var front := -INF
			for i in s["n"]:
				front = maxf(front, pos[s["base"] + i].dot(fwd))
			for i in s["n"]:
				if pos[s["base"] + i].dot(fwd) > front - 0.004:
					mouth += pos[s["base"] + i]
					n += 1
	mouth /= n
	mouth.x = em.x
	var nose := Vector3(em.x, lerpf(em.y, mouth.y, 0.52), em.z) + fwd * 0.03
	print("    merkpunten: ogen %s  ipd %.4f  neus %s  mond %s" % [em, ipd, nose, mouth])
	for s in t["surf"]:
		for i in s["n"]:
			var k: int = s["base"] + i
			var w := [0.0, 0.0, 0.0, 0.0, 0.0]
			match s["name"]:
				"head":
					var p := pos[k]
					var front := smoothstep(-0.075, -0.02, (p - em).dot(fwd))     # alleen de voorkant van het hoofd
					var f := func(c: Vector3, rx: float, ry: float) -> float:        # 1 in het midden (oogleden en lippen volgen precies), 0 erbuiten
						return (1.0 - smoothstep(0.55, 1.4, Vector2((p.x - c.x) / rx, (p.y - c.y) / ry).length())) * front
					var ew: float = maxf(f.call(eyes[0] + Vector3(0, 0.008, 0), 0.036, 0.030), f.call(eyes[1] + Vector3(0, 0.008, 0), 0.036, 0.030))
					var mw: float = f.call(mouth, 0.046, 0.025) * (1.0 - ew)
					var nw: float = f.call(nose, 0.026, 0.034) * (1.0 - ew) * (1.0 - mw)
					# kaak en wangen: onder de ogen, ook opzij; loopt in de hals uit
					var jw := smoothstep(em.y - 0.012, em.y - 0.05, p.y) * smoothstep(-0.125, -0.06, (p - em).dot(fwd)) * smoothstep(mouth.y - 0.095, mouth.y - 0.05, p.y)
					var sum := ew + nw + mw
					w = [ew, nw, mw, (1.0 - sum) * jw, (1.0 - sum) * (1.0 - jw)]
				"teeth":
					w[2] = 1.0
				_:
					w[0] = 1.0
			for r in 5:
				out[r][k] = w[r]
	return out

# ------------------------------------------------------------------ haar

## Kapsels, wenkbrauwen, baarden: kaarten op het archetype-hoofd, gebonden aan hoofdpunten in de buurt.
func _hairs(list: Array) -> void:
	var t: Dictionary = load(OUT + "topo.res").get_meta("d")
	var fits := {}
	for k in GROOM_HEADS:
		var f := _fit_head(GROOM_HEADS[k], t)
		if f.is_empty():
			_fail("groomhoofd %s ontbreekt of past niet" % k)
			return
		fits[k] = f
		_save({"pos": f}, OUT + "fit_%s.res" % k)
	for src in list:
		var dir := _export.path_join("hair/" + src)
		if not DirAccess.dir_exists_absolute(dir):
			print("  %s: niet in de export, overgeslagen" % src)
			continue
		print("== ", src)
		var face_hair: bool = not src.begins_with("Hair_")
		var cards := {}
		for lod in [1, 2]:                        # hoogste detail dat betaalbaar is aan tafel
			var c := _cards(dir, "extra/cards%d" % lod, GROOM_HEAD)
			if not c.is_empty() and (cards.is_empty() or cards["index"].size() / 3 > MAX_CARD_TRIS):
				cards = c
		if cards.is_empty():
			print("  %s: geen kaarten" % src)
			continue
		var helm := _cards(dir, "extra/hair_helmet", GROOM_HEAD)
		if not face_hair:
			cards = _with_lods(cards)
		t["fit"] = fits[Cat.fit_of(src)]
		var h := {"cards": cards}
		if not helm.is_empty():
			h["helmet"] = helm
		_bind(h, t, face_hair, src.begins_with("Mustache"))
		_near(h, t, dir, face_hair)
		if not face_hair:
			_roots(h, t, dir, src == "Hair_S_Clean")
			h.erase("helmet")                     # alleen voor de haargrens; als laag gaf hij een harde rand en vlekken
			_out_of_skin(h, t)
		_save(h, OUT + "hair_%s.res" % src)
		_hair_textures(src, dir, 512 if face_hair else 1024)

const MAX_CARD_TRIS := 17000
## Hoofdbot van het gezicht waarop de kapsels van de plugin gemaakt zijn (archetype in zijn eigen gezichtsskelet; het
## ingevoerde archetype staat op een ander lichaam en dus 11 cm lager).
const GROOM_HEAD := Vector3(0.0, 1.544888, 0.009232)

const GROOM_HEADS := {"legacy1": "SKM_Groom_Head_Legacy01", "legacy2": "SKM_Groom_Head_Legacy02", "mh": "MH_Groom_Head"}

## Plaats van al onze hoofdvertices op het hoofd waarop een kapsel gemaakt is: zoek per vertex dezelfde UV op dat hoofd
## (dat meer detail heeft, dus binnen een driehoek).
func _fit_head(n: String, t: Dictionary) -> PackedVector3Array:
	var p := _export.path_join("groomheads/%s.gltf" % n)
	var sc: Node = Imp._load_gltf(p) if FileAccess.file_exists(p) else null
	if sc == null:
		return PackedVector3Array()
	var uv: PackedVector2Array = t["surf"][0]["uv"]
	var best := PackedVector3Array()
	var best_miss := uv.size()
	for mi in sc.find_children("*", "MeshInstance3D", true, false):
		var xf: Transform3D = Imp._node_xf(mi)
		for s in mi.mesh.get_surface_count():
			var a: Array = mi.mesh.surface_get_arrays(s)
			if a[Mesh.ARRAY_TEX_UV] == null or a[Mesh.ARRAY_INDEX].size() < 20000:
				continue
			var r := _uv_lookup(xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array), a[Mesh.ARRAY_TEX_UV], a[Mesh.ARRAY_INDEX], uv)
			print("    %s oppervlak %d (%s, %d vertices): %d van %d punten niet gevonden" % [n, s, mi.mesh.surface_get_name(s), a[0].size(), r[1], uv.size()])
			if r[1] < best_miss:
				best_miss = r[1]
				best = r[0]
	sc.free()
	return best if best_miss < uv.size() / 50 else PackedVector3Array()

func _uv_lookup(v: PackedVector3Array, u: PackedVector2Array, ix: PackedInt32Array, want: PackedVector2Array) -> Array:
	const G := 160
	var grid := {}
	for q in range(0, ix.size(), 3):
		var bb := Rect2(u[ix[q]], Vector2.ZERO).expand(u[ix[q + 1]]).expand(u[ix[q + 2]])
		for x in range(int(floorf(bb.position.x * G)), int(floorf(bb.end.x * G)) + 1):
			for y in range(int(floorf(bb.position.y * G)), int(floorf(bb.end.y * G)) + 1):
				var k := Vector2i(x, y)
				if not grid.has(k):
					grid[k] = PackedInt32Array()
				grid[k].append(q)
	var o := PackedVector3Array()
	var miss := 0
	for w in want:
		var c := Vector2i((w * G).floor())
		var hit := Vector3.ZERO
		var bd := INF
		for dx in [0, -1, 1]:
			for dy in [0, -1, 1]:
				if (dx != 0 or dy != 0) and bd < 1e-4:
					continue
				for q in grid.get(c + Vector2i(dx, dy), PackedInt32Array()):
					var a := u[ix[q]]
					var e1 := u[ix[q + 1]] - a
					var e2 := u[ix[q + 2]] - a
					var den := e1.cross(e2)
					if absf(den) < 1e-12:
						continue
					var b1 := (w - a).cross(e2) / den
					var b2 := e1.cross(w - a) / den
					# buiten de driehoek: naar de rand trekken
					var s := maxf(0.0, b1) + maxf(0.0, b2) + maxf(0.0, 1.0 - b1 - b2)
					var c1 := maxf(0.0, b1) / s
					var c2 := maxf(0.0, b2) / s
					var d := (a + e1 * c1 + e2 * c2).distance_to(w)
					if d < bd:
						bd = d
						hit = v[ix[q]] * (1.0 - c1 - c2) + v[ix[q + 1]] * c1 + v[ix[q + 2]] * c2
		if bd > 0.004:
			miss += 1
		o.append(hit - GROOM_HEAD)
	return [o, miss]

func _cards(dir: String, f: String, head: Vector3) -> Dictionary:
	var o := {"pos": PackedVector3Array(), "nrm": PackedVector3Array(), "tan": PackedFloat32Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "index": PackedInt32Array(), "lods": {}}
	for suf in ["", "_g1"]:
		var p := dir.path_join(f + suf + ".gltf")
		if not FileAccess.file_exists(p):
			continue
		var sc: Node = Imp._load_gltf(p)
		if sc == null:
			continue
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			var xf: Transform3D = Imp._node_xf(mi)
			for s in mi.mesh.get_surface_count():
				var a: Array = mi.mesh.surface_get_arrays(s)
				var base: int = o["pos"].size()
				o["pos"].append_array(Transform3D(Basis.IDENTITY, -head) * (xf * (a[Mesh.ARRAY_VERTEX] as PackedVector3Array)))
				var n: PackedVector3Array = Transform3D(xf.basis.orthonormalized(), Vector3.ZERO) * (a[Mesh.ARRAY_NORMAL] as PackedVector3Array)
				o["nrm"].append_array(n)
				if a[Mesh.ARRAY_TANGENT] != null:
					o["tan"].append_array(a[Mesh.ARRAY_TANGENT])
				else:
					for v in n:
						var q := v.cross(Vector3.UP if absf(v.y) < 0.9 else Vector3.RIGHT).normalized()
						o["tan"].append_array([q.x, q.y, q.z, 1.0])
				o["uv"].append_array(a[Mesh.ARRAY_TEX_UV])
				if a[Mesh.ARRAY_TEX_UV2] != null:
					o["uv2"].append_array(a[Mesh.ARRAY_TEX_UV2])
				for i in a[Mesh.ARRAY_INDEX]:
					o["index"].append(base + i)
		sc.free()
	if o["uv2"].size() != o["pos"].size():
		o["uv2"] = PackedVector2Array()
	return o if o["pos"].size() > 0 else {}

## Minder maar bredere kaarten op afstand, zoals bij MH01 (zie _card_lods in import_metahuman).
func _with_lods(c: Dictionary) -> Dictionary:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = c["pos"]
	a[Mesh.ARRAY_NORMAL] = c["nrm"]
	a[Mesh.ARRAY_TANGENT] = c["tan"]
	a[Mesh.ARRAY_TEX_UV] = c["uv"]
	if not c["uv2"].is_empty():
		a[Mesh.ARRAY_TEX_UV2] = c["uv2"]
	a[Mesh.ARRAY_INDEX] = c["index"]
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	am = Imp._card_lods(am, Imp.CARD_LODS["hair"])
	var b := am.surface_get_arrays(0)
	var uv2 = b[Mesh.ARRAY_TEX_UV2]
	return {"pos": b[Mesh.ARRAY_VERTEX], "nrm": b[Mesh.ARRAY_NORMAL], "tan": b[Mesh.ARRAY_TANGENT], "uv": b[Mesh.ARRAY_TEX_UV],
		"uv2": uv2 if uv2 != null else PackedVector2Array(), "index": b[Mesh.ARRAY_INDEX],
		"lods": preload("res://game/avatar/metahuman_avatar_builder.gd")._lods(am, 0)}

## Bindt elke kaartvertex aan de BIND_K dichtstbijzijnde van een uitgedunde set hoofdpunten; gewichten lopen naar 0 bij het
## eerste punt dat niet meer meedoet, zodat buren vloeiend meebewegen.
const BIND_K := 6
func _bind(h: Dictionary, t: Dictionary, fine: bool, upper_lip: bool) -> void:
	var fit: PackedVector3Array = t["fit"]
	var n: int = t["surf"][0]["n"]
	var parts := ["cards", "helmet"].filter(func(k): return h.has(k))
	var bb := AABB(h["cards"]["pos"][0], Vector3.ZERO)
	for v in h["cards"]["pos"]:
		bb = bb.expand(v)
	bb = bb.grow(0.012 if fine else 0.03)
	var jaw: PackedVector3Array = t["jaw"]
	var cell := 0.004 if fine else 0.01
	var seen := {}
	var ctrl := PackedInt32Array()
	for i in n:
		if not bb.has_point(fit[i]) or (upper_lip and jaw[i].length() > 0.0035):     # snor: niet aan de onderlip
			continue
		var c := Vector3i((fit[i] / cell).floor())
		if not seen.has(c):
			seen[c] = true
			ctrl.append(i)
	h["ctrl"] = ctrl
	# zoekraster
	var gs := 0.012 if fine else 0.03
	var grid := {}
	for j in ctrl.size():
		var c := Vector3i((fit[ctrl[j]] / gs).floor())
		if not grid.has(c):
			grid[c] = PackedInt32Array()
		grid[c].append(j)
	for pn in parts:
		var part: Dictionary = h[pn]
		var bi := PackedInt32Array()
		var bw := PackedFloat32Array()
		var far := 0.0
		var dist: Array = []
		for p in part["pos"]:
			var cand: Array = []
			var r := 1
			while cand.size() <= BIND_K * 2 and r < 14:
				cand = []
				var c := Vector3i((p / gs).floor())
				for x in range(-r, r + 1):
					for y in range(-r, r + 1):
						for z in range(-r, r + 1):
							for j in grid.get(c + Vector3i(x, y, z), PackedInt32Array()):
								cand.append([p.distance_to(fit[ctrl[j]]), j])
				r += 1
			cand.sort_custom(func(a, b): return a[0] < b[0])
			var lim: float = cand[BIND_K][0] * 1.0001
			var tot := 0.0
			var w := []
			for j in BIND_K:
				var q: float = pow(1.0 - cand[j][0] / lim, 2.0) / (0.0005 + cand[j][0])
				w.append(q)
				tot += q
			for j in BIND_K:
				bi.append(cand[j][1])
				bw.append(w[j] / maxf(tot, 1e-12) if tot > 0.0 else 1.0 / BIND_K)
			dist.append(cand[0][0])
			far = maxf(far, cand[0][0])
		part["bi"] = bi
		part["bw"] = bw
		dist.sort()
		print("    %s: %d vertices, %d driehoeken; %d hoofdpunten; afstand tot het hoofd: midden %.1f mm, verst %.1f mm" % [pn, part["pos"].size(), part["index"].size() / 3, ctrl.size(), dist[dist.size() / 2] * 1000.0, far * 1000.0])

## Haarlijn per hoofdvertex (0..255): afstand tot het haar dat op de huid ligt.
func _near(h: Dictionary, t: Dictionary, dir: String, fine: bool) -> void:
	var fit: PackedVector3Array = t["fit"]
	var n: int = t["surf"][0]["n"]
	var pts := PackedVector3Array()
	var tex := dir.path_join("textures/hair_rootuv.png")
	if h.has("helmet") and FileAccess.file_exists(tex) and not fine:
		var img := Image.load_from_file(tex)
		img.convert(Image.FORMAT_RGBA8)
		var a: Dictionary = h["helmet"]
		var ix: PackedInt32Array = a["index"]
		for q in range(0, ix.size(), 3):
			for w in [Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(0.34, 0.33, 0.33), Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5)]:
				var u: Vector2 = a["uv"][ix[q]] * w.x + a["uv"][ix[q + 1]] * w.y + a["uv"][ix[q + 2]] * w.z
				if img.get_pixel(int(fposmod(u.x, 1.0) * (img.get_width() - 1)), int(fposmod(u.y, 1.0) * (img.get_height() - 1))).a > 0.35:
					pts.append(a["pos"][ix[q]] * w.x + a["pos"][ix[q + 1]] * w.y + a["pos"][ix[q + 2]] * w.z)
	else:
		# geen helm: de wortels van de kaarten (vertices vlak op de huid)
		var part: Dictionary = h["cards"]
		for i in part["pos"].size():
			var j: int = part["bi"][i * BIND_K]
			if part["pos"][i].distance_to(fit[h["ctrl"][j]]) < (0.005 if fine else 0.009):
				pts.append(part["pos"][i])
	var cs := 0.012
	var grid := {}
	for p in pts:
		var c := Vector3i((p / cs).floor())
		if not grid.has(c):
			grid[c] = PackedVector3Array()
		grid[c].append(p)
	var near := PackedByteArray()
	near.resize(n)
	var cnt := 0
	for i in n:
		var c := Vector3i((fit[i] / cs).floor())
		var d := cs
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for p in grid.get(c + Vector3i(x, y, z), PackedVector3Array()):
						d = minf(d, p.distance_to(fit[i]))
		near[i] = int(255.0 * (1.0 - smoothstep(0.002, cs, d)))
		cnt += 1 if near[i] > 0 else 0
	h["near"] = near
	print("    haarlijn op %d hoofdvertices (%d punten)" % [cnt, pts.size()])

## Punten op de driehoeken van een haardeel waar de textuur dekt, hooguit ~`step` uit elkaar. `ch`: kanaal met de dekking.
func _samples(part: Dictionary, img: Image, ch: int, thr: float, step: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	var ix: PackedInt32Array = part["index"]
	var v: PackedVector3Array = part["pos"]
	var uv: PackedVector2Array = part["uv"]
	var w := img.get_width() if img != null else 1
	var hh := img.get_height() if img != null else 1
	for q in range(0, ix.size(), 3):
		var a := v[ix[q]]
		var b := v[ix[q + 1]]
		var c := v[ix[q + 2]]
		var n := clampi(ceili(maxf(a.distance_to(b), maxf(b.distance_to(c), c.distance_to(a))) / step), 1, 24)
		for i in n + 1:
			for j in n + 1 - i:
				var x := float(i) / n
				var y := float(j) / n
				if img != null:
					var u := uv[ix[q]] * (1.0 - x - y) + uv[ix[q + 1]] * x + uv[ix[q + 2]] * y
					if img.get_pixel(mini(int(fposmod(u.x, 1.0) * w), w - 1), mini(int(fposmod(u.y, 1.0) * hh), hh - 1))[ch] < thr:
						continue
				out.append(a * (1.0 - x - y) + b * x + c * y)
	return out

func _fit_normals(t: Dictionary) -> PackedVector3Array:
	var fit: PackedVector3Array = t["fit"]
	var ix: PackedInt32Array = t["surf"][0]["index"]
	var o := PackedVector3Array()
	o.resize(fit.size())
	for q in range(0, ix.size(), 3):
		var c := (fit[ix[q + 2]] - fit[ix[q]]).cross(fit[ix[q + 1]] - fit[ix[q]])
		for j in 3:
			o[ix[q + j]] += c
	# naden (dubbele vertices) samenvoegen
	var sum := {}
	for i in fit.size():
		var k := Vector3i((fit[i] * 20000.0).round())
		sum[k] = sum.get(k, Vector3.ZERO) + o[i]
	for i in fit.size():
		o[i] = (sum[Vector3i((fit[i] * 20000.0).round())] as Vector3).normalized()
	return o

const ROOT_FAR := 0.03
const ROOT_IN := 0.013
## Haarwortels op de huid (0..255, zie metahuman_roots.gdshaderinc): vol vanaf ROOT_IN binnen de haarlijn, 0 vlak erbuiten; en tot 1,6 cm
## buiten de haarlijn waar haar boven de huid hangt, zodat er tussen de kaarten geen blote huid doorschijnt.
func _roots(h: Dictionary, t: Dictionary, dir: String, clean: bool) -> void:
	var fit: PackedVector3Array = t["fit"]
	var nrm := _fit_normals(t)
	var n: int = t["surf"][0]["n"]
	var atlas := Image.load_from_file(dir.path_join("textures/hair_atlas.png"))
	var all := _samples(h["cards"], atlas, 0, 0.19, 0.003)
	var strands := all.duplicate()
	var ru := dir.path_join("textures/hair_rootuv.png")
	var pts := PackedVector3Array()
	if h.has("helmet"):
		pts = _samples(h["helmet"], Image.load_from_file(ru) if FileAccess.file_exists(ru) else null, 3, 0.35, 0.003)
		all.append_array(pts)
	else:
		var part: Dictionary = h["cards"]
		for i in part["pos"].size():
			if part["pos"][i].distance_to(fit[h["ctrl"][part["bi"][i * BIND_K]]]) < 0.005:
				pts.append(part["pos"][i])
	const VX := 0.003
	var vox := {}
	var cards := {}                              # alleen kaarten: de helm rafelt aan de rand uit en telt daar niet
	for p in all:
		vox[Vector3i((p / VX).floor())] = true
	for p in strands:
		cards[Vector3i((p / VX).floor())] = true
	var loose: bool = h.has("helmet") and not FileAccess.file_exists(ru)
	if loose:      # helm zonder wortels (los van de huid): wat eronder ligt is behaard
		for i in n:
			for s in range(1, 8):
				if vox.has(Vector3i(((fit[i] + nrm[i] * VX * s) / VX).floor())):
					pts.append(fit[i])
					break
	var grid := {}
	for p in pts:
		var c := Vector3i((p / 0.0025).floor())      # uitdunnen
		grid[c] = p
	var coarse := {}
	for c in grid:
		var k := Vector3i((grid[c] / ROOT_FAR).floor())
		if not coarse.has(k):
			coarse[k] = PackedVector3Array()
		coarse[k].append(grid[c])
	var cover := PackedFloat32Array()
	var dist := PackedFloat32Array()
	var dens := PackedFloat32Array()            # ligt er een kaart boven dit punt?
	for i in n:
		var c := Vector3i((fit[i] / ROOT_FAR).floor())
		var d := ROOT_FAR
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for p in coarse.get(c + Vector3i(x, y, z), PackedVector3Array()):
						d = minf(d, p.distance_to(fit[i]))
		dist.append(d)
		var over := 0.0
		for s in 8:
			if cards.has(Vector3i(((fit[i] + nrm[i] * VX * s) / VX).floor())):
				over = 1.0
				break
		dens.append(over)
		var hit := 0.0
		if d < ROOT_FAR:
			# alleen wat van voren, schuin en van opzij achter haar zit; anders krijgt het voorhoofd naast een gordijn vegen
			var side := signf(fit[i].x) if absf(fit[i].x) > 0.004 else 0.0
			for dir2: Vector3 in [Vector3(0, 0, 1), Vector3(side * 0.7, 0, 0.7), Vector3(-side * 0.45, 0, 0.9), nrm[i]]:
				for s in range(1, 25):
					if vox.has(Vector3i(((fit[i] + nrm[i] * 0.002 + dir2 * VX * s) / VX).floor())):
						hit += 0.25
						break
			hit = smoothstep(0.6, 1.0, hit)
		cover.append(hit)
	# gladstrijken over de buren
	var ix: PackedInt32Array = t["surf"][0]["index"]
	for k in 4:
		if k == 2:                                   # eerst cover twee keer, dan dens twee keer
			var tmp := cover
			cover = dens
			dens = tmp
		var s := cover.duplicate()
		var m := PackedFloat32Array()
		m.resize(n)
		m.fill(1.0)
		for q in range(0, ix.size(), 3):
			for j in 3:
				s[ix[q + j]] += cover[ix[q + (j + 1) % 3]]
				m[ix[q + j]] += 1.0
		for i in n:
			cover[i] = s[i] / m[i]
	var sw := cover
	cover = dens
	dens = sw
	var bald := {}
	for i in n:
		if dist[i] >= 0.004:
			var k := Vector3i((fit[i] / ROOT_FAR).floor())
			if not bald.has(k):
				bald[k] = PackedVector3Array()
			bald[k].append(fit[i])
	var out := PackedByteArray()
	out.resize(n)
	for i in n:
		var sg := -dist[i]
		if dist[i] < 0.004:                       # binnen: afstand tot de blote huid
			sg = ROOT_IN
			var c := Vector3i((fit[i] / ROOT_FAR).floor())
			for x in range(-1, 2):
				for y in range(-1, 2):
					for z in range(-1, 2):
						for p in bald.get(c + Vector3i(x, y, z), PackedVector3Array()):
							sg = minf(sg, p.distance_to(fit[i]) - 0.004)
		out[i] = int(255.0 * maxf(smoothstep(-0.013 if loose else -0.005, 0.007 if loose else ROOT_IN, sg) * lerpf(0.8 if loose else 0.4, 1.0, smoothstep(0.35, 0.95, dens[i])), cover[i] * (1.0 - smoothstep(0.016, 0.028, dist[i]))))
	if clean:
		h["scalp"] = _scalp(fit, ix, dist)
	if not t.has("core"):
		t["core"] = _core(fit, h["scalp"]) if clean else (load(OUT + "hair_Hair_S_Clean.res").get_meta("d")["core"] as PackedByteArray)
	if clean:
		h["core"] = t["core"]
	for i in n:                                  # kruin: los van het haar, maar wel behaard
		out[i] = maxi(out[i], t["core"][i])
		if t["core"][i] > 128:
			dist[i] = 0.0
	h["roots"] = out
	h["root_d"] = dist

## De hele behaarde huid (geschoren hoofd). Op de kruin ligt het haar los van de huid en telt die als bloot: alles wat
## vanaf de neus niet te bereiken is zonder de haarlijn over te steken, hoort bij de hoofdhuid.
func _scalp(fit: PackedVector3Array, ix: PackedInt32Array, dist: PackedFloat32Array) -> PackedByteArray:
	var n := fit.size()
	var weld := {}
	var id := PackedInt32Array()
	id.resize(n)
	for i in n:
		var k := Vector3i((fit[i] * 20000.0).round())
		if not weld.has(k):
			weld[k] = i
		id[i] = weld[k]
	var nb := {}
	for q in range(0, ix.size(), 3):
		for j in 3:
			var a := id[ix[q + j]]
			var b := id[ix[q + (j + 1) % 3]]
			for e in [[a, b], [b, a]]:
				if not nb.has(e[0]):
					nb[e[0]] = PackedInt32Array()
				nb[e[0]].append(e[1])
	var tip := 0
	for i in n:
		if fit[i].z > fit[tip].z:
			tip = i
	var face := {id[tip]: true}
	var todo := [id[tip]]
	while not todo.is_empty():
		for b in nb.get(todo.pop_back(), PackedInt32Array()):
			if not face.has(b) and dist[b] >= 0.0065:
				face[b] = true
				todo.append(b)
	var v := PackedFloat32Array()
	v.resize(n)
	for i in n:
		v[i] = 0.0 if face.has(id[i]) else 1.0
	for k in 5:                                  # zachte rand van ongeveer een centimeter
		var s := v.duplicate()
		for a in nb:
			var t := v[a]
			for b in nb[a]:
				t += v[b]
			s[a] = t / (nb[a].size() + 1)
		v = s
	var out := PackedByteArray()
	out.resize(n)
	for i in n:
		out[i] = int(255.0 * v[id[i]])
	print("    hoofdhuid: %d van %d punten, %d bij het gezicht" % [n - face.size(), n, face.size()])
	return out

## Kern van de hoofdhuid, ruim binnen de haargrens van Clean cut. Alle hoofden hebben dezelfde vertices, dus dit geldt voor elk
## kapsel: bij lang haar staan de wortels te ver uit elkaar en scheen de blote huid door het achterhoofd.
func _core(fit: PackedVector3Array, scalp: PackedByteArray) -> PackedByteArray:
	const C := 0.02
	var grid := {}
	for i in fit.size():
		if scalp[i] <= 250:
			var c := Vector3i((fit[i] / C).floor())
			if not grid.has(c):
				grid[c] = PackedVector3Array()
			grid[c].append(fit[i])
	var out := PackedByteArray()
	out.resize(fit.size())
	for i in fit.size():
		if scalp[i] <= 250:
			continue
		var d := C
		var c := Vector3i((fit[i] / C).floor())
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for p in grid.get(c + Vector3i(x, y, z), PackedVector3Array()):
						d = minf(d, p.distance_to(fit[i]))
		out[i] = int(255.0 * smoothstep(0.004, 0.016, d))
	return out

## Kaarten die door de huid snijden, gaven losse zwarte streepjes op wang en slaap. Alles wat niet op de haarlijn zelf
## staat, komt minstens OUT_GAP boven de huid te liggen.
const OUT_GAP := 0.003
func _out_of_skin(h: Dictionary, t: Dictionary) -> void:
	var fit: PackedVector3Array = t["fit"]
	var nrm := _fit_normals(t)
	var n: int = t["surf"][0]["n"]
	var cs := 0.012
	var grid := {}
	for i in n:
		var c := Vector3i((fit[i] / cs).floor())
		if not grid.has(c):
			grid[c] = PackedInt32Array()
		grid[c].append(i)
	var v: PackedVector3Array = h["cards"]["pos"]
	var cnt := 0
	for k in v.size():
		var c := Vector3i((v[k] / cs).floor())
		var bd := INF
		var b := -1
		for x in range(-1, 2):
			for y in range(-1, 2):
				for z in range(-1, 2):
					for i in grid.get(c + Vector3i(x, y, z), PackedInt32Array()):
						var d := v[k].distance_squared_to(fit[i])
						if d < bd:
							bd = d
							b = i
		if b < 0 or h["root_d"][b] < 0.004:
			continue
		var gap := (v[k] - fit[b]).dot(nrm[b])
		var want: float = OUT_GAP * smoothstep(0.004, 0.012, h["root_d"][b]) * (1.0 + 1.5 * smoothstep(0.015, 0.03, h["root_d"][b]))
		if gap < want:
			v[k] += nrm[b] * (want - gap)
			cnt += 1
	h["cards"]["pos"] = v
	h.erase("root_d")
	print("    %d kaartvertices uit de huid getild" % cnt)

## Neusgaten donker maken. Het gat is in dit detailniveau een ondiep kuiltje waar de stralen van de occlusie uit ontsnappen;
## zonder schaduw van de gezichtslampen glom het als een neusring. Alles wat naast het neustussenschot omlaag kijkt telt mee.
static func nostrils(pos: PackedVector3Array, nrm: PackedVector3Array, ao: PackedByteArray, n: int) -> PackedByteArray:
	var tip := Vector3(0, 0, -1)
	for i in n:
		if pos[i].z > tip.z and pos[i].y > 0.0:
			tip = pos[i]
	for i in n:
		var d := pos[i] - tip
		if absf(d.x) < 0.003 or absf(d.x) > 0.019 or d.z > -0.005 or d.z < -0.032 or d.y > 0.012 or d.y < -0.016:
			continue
		ao[i] = mini(ao[i], int(255.0 * lerpf(1.0, 0.15, smoothstep(0.2, 0.6, -nrm[i].normalized().y))))
	return ao

## Texturen zonder kleur: grijs (0,5 = de gekozen haarkleur) met dekking; de kleur komt in het materiaal.
func _hair_textures(src: String, dir: String, size: int) -> void:
	var p := dir.path_join("textures/hair_atlas.png")
	if not FileAccess.file_exists(p):
		return
	var img := Image.load_from_file(p)
	img.convert(Image.FORMAT_RGBA8)
	if img.get_width() > size:
		img.resize(size, size, Image.INTERPOLATE_LANCZOS)
	var b := img.get_data()
	for i in range(0, b.size(), 4):
		var al := mini(255, int(b[i] * 2.2))
		var g := int(lerpf(96.0, 168.0, b[i + 2] / 255.0))
		b[i] = g
		b[i + 1] = g
		b[i + 2] = g
		b[i + 3] = al
	img = Image.create_from_data(img.get_width(), img.get_height(), false, Image.FORMAT_RGBA8, b)
	var path := OUT + "hair_%s_tex.res" % src
	ResourceSaver.save(Imp._soft_texture(img) if src.begins_with("Eyebrows") else Imp._coverage_texture(img, Imp.ALPHA_SCISSOR), path)
	print("  %s: %dx%d %d KB" % [path.get_file(), img.get_width(), img.get_height(), FileAccess.get_file_as_bytes(path).size() / 1024])
