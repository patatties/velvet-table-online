extends SceneTree
## Lichamen en kleding voor de character creator (game/avatar/creator_body.gd), uit de gegevens van de kleermaker:
## work\metahuman\tailor\pack.py -> <pack>/{body_m,body_f,<outfit>}.{json,bin}. Nodig: creator/topo.res (import_creator.gd).
##
## Uitvoer in res://assets_private/metahuman/creator/ (NIET in git): body_<m|f>.res, outfit_<naam>.res, en per basishoofd
## cr_<basis>/body_{color,normal,srmf}.webp. Draai daarna --import, zodat de texturen gecomprimeerd worden.
##
## godot_console --headless --path . --script tools/import_creator_body.gd -- --pack <map> --export <map> [--steps body,outfits,textures]

const Cat = preload("res://game/avatar/creator_catalog.gd")
const MhBuilder = preload("res://game/avatar/metahuman_avatar_builder.gd")
const Imp = preload("res://tools/import_creator.gd")
const ROOT := "res://assets_private/metahuman/"
const BUILDS := ["slim", "regular", "broad"]

var _ok := true

func _init() -> void:
	var a := OS.get_cmdline_user_args()
	var pack := ""
	var export := ""
	var steps := ["body", "outfits", "textures"]
	for i in a.size():
		match a[i]:
			"--pack": pack = a[i + 1]
			"--export": export = a[i + 1]
			"--steps": steps = Array(a[i + 1].split(","))
	if steps.has("textures"):
		_textures(pack, export)
	for sx in ["m", "f"]:
		if steps.has("body") or steps.has("outfits"):
			_body(pack, sx, steps)
	quit(0 if _ok else 1)

## <naam>.json + .bin -> {"_h": kop, reeks: Packed...Array}
static func _read(p: String) -> Dictionary:
	var h: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(p + ".json"))
	var b := FileAccess.get_file_as_bytes(p + ".bin")
	var o := {"_h": h}
	for k in h["arrays"]:
		var e: Array = h["arrays"][k]
		var s := b.slice(int(e[0]), int(e[0]) + int(e[1]) * 4)
		o[k] = s.to_float32_array() if e[2] == "f4" else s.to_int32_array()
	return o

static func _v3(a: PackedFloat32Array) -> PackedVector3Array:
	return a.to_byte_array().to_vector3_array()

static func _v2(a: PackedFloat32Array) -> PackedVector2Array:
	return a.to_byte_array().to_vector2_array()

## Driehoeken omdraaien: Godot telt met de klok mee.
static func _flip(ix: PackedInt32Array) -> PackedInt32Array:
	var o := ix.duplicate()
	for i in range(0, o.size(), 3):
		o[i + 1] = ix[i + 2]
		o[i + 2] = ix[i + 1]
	return o

## Tangenten en LOD's: {"tan", "index", "lods"}
static func _finish(pos: PackedVector3Array, nrm: PackedVector3Array, uv: PackedVector2Array, ix: PackedInt32Array, bones: PackedInt32Array, weights: PackedFloat32Array) -> Dictionary:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = nrm
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_INDEX] = ix
	var st := SurfaceTool.new()
	st.create_from_arrays(a)
	st.generate_tangents()
	var tan: PackedFloat32Array = st.commit_to_arrays()[Mesh.ARRAY_TANGENT]
	a[Mesh.ARRAY_TANGENT] = tan
	a[Mesh.ARRAY_BONES] = bones
	a[Mesh.ARRAY_WEIGHTS] = weights
	var im := ImporterMesh.new()
	im.add_surface(Mesh.PRIMITIVE_TRIANGLES, a, [], {}, null, "", Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if bones.size() == pos.size() * 8 else 0)
	im.generate_lods(60.0, 25.0, [])
	var lods := {}
	for l in im.get_surface_lod_count(0):
		lods[im.get_surface_lod_size(0, l)] = im.get_surface_lod_indices(0, l)
	return {"tan": tan, "index": im.get_surface_arrays(0)[Mesh.ARRAY_INDEX], "lods": lods}

func _body(pack: String, sx: String, steps: Array) -> void:
	var d := _read(pack.path_join("body_" + sx))
	var uv := _v2(d["uv"])
	var pos := []
	var nrm := []
	for b in BUILDS:
		pos.append(_v3(d["pos_" + b]))
		nrm.append(_v3(d["nrm_" + b]))
	var t: Dictionary = load(Cat.DIR + "topo.res").get_meta("d")
	var hmap := _head_map(t, d)
	if steps.has("body"):
		var n: int = t["surf"][0]["n"]
		var o := {"uv": uv, "pos": pos, "nrm": nrm, "bones": d["bones"], "weights": d["weights"], "names": d["_h"]["bones"], "parents": d["_h"]["parents"],
			"bone_pos": BUILDS.map(func(b): return _v3(d["bone_" + b])), "head_pos": [], "head_nrm": []}
		o["tan"] = _finish(pos[1], nrm[1], uv, _flip(d["idx"]), d["bones"], d["weights"])["tan"]
		for b in BUILDS:
			var hp := _v3(d["h_pos_" + b])
			var hn := _v3(d["h_nrm_" + b])
			var p2 := PackedVector3Array()
			var n2 := PackedVector3Array()
			p2.resize(n)
			n2.resize(n)
			for i in n:
				for j in 3:
					p2[i] += hp[hmap[0][i * 3 + j]] * hmap[1][i * 3 + j]
					n2[i] += hn[hmap[0][i * 3 + j]] * hmap[1][i * 3 + j]
			o["head_pos"].append(p2)
			o["head_nrm"].append(n2)
		_sew(o, t, _flip(d["idx"]))
		Imp._save(o, Cat.DIR + "body_" + sx + ".res")
	if not steps.has("outfits"):
		return
	for f in DirAccess.get_files_at(pack):
		if not (f.begins_with(sx + "_") and f.ends_with(".json")):
			continue
		var e := _read(pack.path_join(f.get_basename()))
		var s := _finish(pos[1], nrm[1], uv, _flip(e["body_idx"]), d["bones"], d["weights"])
		var ao := PackedByteArray()
		for x in e["body_ao"]:
			ao.append(int(clampf(x, 0, 1) * 255))
		var cov := PackedByteArray()
		var hao := PackedByteArray()
		for i in range(0, hmap[0].size(), 3):
			var c := 1
			var x := 0.0
			for j in 3:
				c = mini(c, e["head_cov"][hmap[0][i + j]])
				x += e["head_ao"][hmap[0][i + j]] * hmap[1][i + j]
			cov.append(c)
			hao.append(int(clampf(x, 0, 1) * 255))
		var o := {"body": {"index": s["index"], "lods": s["lods"], "ao": ao}, "head_cov": cov, "head_ao": hao, "surf": []}
		var tris: int = s["index"].size() / 3
		for m in e["_h"]["mats"]:
			var u := {"name": m, "uv": _v2(e[m + "/uv"]), "uv2": _v2(e[m + "/uv2"]), "bones": e[m + "/bones"], "weights": e[m + "/weights"], "pos": [], "nrm": []}
			for b in BUILDS:
				u["pos"].append(_v3(e[m + "/pos_" + b]))
				u["nrm"].append(_v3(e[m + "/nrm_" + b]))
			if (f.contains("gown") or e["_h"].get("bare", false)) and not m in ["shoes", "sole"]:
				if f.contains("gown") and m == "trim" and not o["surf"].is_empty():
					_follow_cloth(u, o["surf"][0], _v3(d["bone_regular"])[d["_h"]["bones"].find("head")].y - 0.3)
				else:
					_follow_head(u, d, t, hmap)
			var col := PackedColorArray()
			for x in e[m + "/ao"]:
				col.append(Color(x, 0, 0))
			u["color"] = col
			u.merge(_finish(u["pos"][1], u["nrm"][1], u["uv"], _flip(e[m + "/idx"]), u["bones"], u["weights"]))
			tris += u["index"].size() / 3
			print("    %-9s %6d punten %6d driehoeken  lods %s" % [m, u["uv"].size(), u["index"].size() / 3, u["lods"].values().map(func(q): return q.size() / 3)])
			o["surf"].append(u)
		print("  %s: huid %d driehoeken, lods %s, totaal %d" % [f.get_basename(), s["index"].size() / 3, s["lods"].values().map(func(q): return q.size() / 3), tris])
		Imp._save(o, Cat.DIR + "outfit_" + f.get_basename() + ".res")

## Randen (hoekpunten [a, b]) die maar aan een driehoek zitten; punten op dezelfde plek tellen als een.
static func _rim(ix: PackedInt32Array, pos: PackedVector3Array) -> Array:
	var id := {}
	var w := PackedInt32Array()
	for i in pos.size():
		var k := Vector3i((pos[i] * 20000.0).round())
		if not id.has(k):
			id[k] = i
		w.append(id[k])
	var seen := {}
	for i in range(0, ix.size(), 3):
		for j in 3:
			var a := ix[i + j]
			var b := ix[i + (j + 1) % 3]
			var k := Vector2i(mini(w[a], w[b]), maxi(w[a], w[b]))
			if k.x != k.y:
				seen[k] = null if seen.has(k) else [a, b]
	return seen.values().filter(func(e): return e != null)

## Het lichaam aan de hals naaien: de bovenrand van het lichaam precies op de onderrand van het hoofd (grover net), met
## dezelfde botgewichten. Anders zie je haarfijne kieren.
static func _sew(o: Dictionary, t: Dictionary, ix: PackedInt32Array) -> void:
	var hd: int = Array(o["names"]).find("head")
	var sf: Dictionary = t["surf"][0]
	var hp := []
	for b in 3:
		var q := PackedVector3Array()
		for v in o["head_pos"][b]:
			q.append(v + o["bone_pos"][b][hd])
		hp.append(q)
	var map := PackedInt32Array()
	for b in t["bones"].size():
		var c: int = b
		while c >= 0 and not Array(o["names"]).has(t["bones"][c]):
			c = t["parents"][c]
		map.append(maxi(Array(o["names"]).find(t["bones"][c]) if c >= 0 else 0, 0))
	var edges := _rim(sf["index"], hp[1]).filter(func(e): return hp[1][e[0]].y < o["bone_pos"][1][hd].y - 0.05)
	var per: int = sf["weights"].size() / hp[1].size()
	var own: int = o["weights"].size() / o["pos"][1].size()      # 4 of 8 botten per punt
	var todo := {}
	for e in _rim(ix, o["pos"][1]):
		todo[e[0]] = true
		todo[e[1]] = true
	var at := {}
	for v in todo:
		at[Vector3i((o["pos"][1][v] * 20000.0).round())] = true
	var n := 0
	var far := 0.0
	for v in o["pos"][1].size():
		var p: Vector3 = o["pos"][1][v]
		if not at.has(Vector3i((p * 20000.0).round())):
			continue
		var best := [0.015, -1, 0.0]
		for i in edges.size():
			var a: Vector3 = hp[1][edges[i][0]]
			var b: Vector3 = hp[1][edges[i][1]]
			var u := clampf((p - a).dot(b - a) / maxf((b - a).length_squared(), 1e-12), 0.0, 1.0)
			var q := p.distance_to(a.lerp(b, u))
			if q < best[0]:
				best = [q, i, u]
		if best[1] < 0:
			continue
		n += 1
		far = maxf(far, best[0])
		var e: Array = edges[best[1]]
		for b in 3:
			o["pos"][b][v] = hp[b][e[0]].lerp(hp[b][e[1]], best[2])
			o["nrm"][b][v] = o["head_nrm"][b][e[0]].lerp(o["head_nrm"][b][e[1]], best[2]).normalized()
		var w := {}
		for k in 2:
			for j in per:
				var x: float = sf["weights"][e[k] * per + j] * (best[2] if k == 1 else 1.0 - best[2])
				var b2: int = map[sf["bones"][e[k] * per + j]]
				w[b2] = w.get(b2, 0.0) + x
		var l := w.keys()
		l.sort_custom(func(x, y): return w[x] > w[y])
		l = l.slice(0, own)
		var sum := 0.0
		for b2 in l:
			sum += w[b2]
		for j in own:
			o["bones"][v * own + j] = l[j] if j < l.size() else 0
			o["weights"][v * own + j] = w[l[j]] / sum if j < l.size() else 0.0
	print("  hals: %d randpunten op %d hoofdranden genaaid, grootste stap %.1f mm" % [n, edges.size(), far * 1000.0])

## De bies ligt op de stof van `on`: zelfde beweging, anders komt de stof er hier en daar bovenuit.
static func _follow_cloth(u: Dictionary, on: Dictionary, low: float) -> void:
	var own: int = u["weights"].size() / u["pos"][1].size()
	var cand := PackedInt32Array()
	for i in on["pos"][1].size():
		if on["pos"][1][i].y > low - 0.02:
			cand.append(i)
	for v in u["pos"][1].size():
		var p: Vector3 = u["pos"][1][v]
		if p.y < low:
			continue
		var near := []
		for i in cand:
			var q := p.distance_squared_to(on["pos"][1][i])
			if q < 0.0004:
				near.append([q, i])
		if near.is_empty():
			continue
		near.sort_custom(func(x, y): return x[0] < y[0])
		var w := {}
		for x in near.slice(0, 4):
			for j in own:
				var b: int = on["bones"][x[1] * own + j]
				w[b] = w.get(b, 0.0) + float(on["weights"][x[1] * own + j]) / (x[0] + 1e-6)
		var l := w.keys()
		l.sort_custom(func(x, y): return w[x] > w[y])
		l = l.slice(0, own)
		var sum := 0.0
		for b in l:
			sum += w[b]
		for j in own:
			u["bones"][v * own + j] = l[j] if j < l.size() else 0
			u["weights"][v * own + j] = w[l[j]] / sum if j < l.size() else 0.0

## Schouderbandjes liggen deels op het hoofdmodel (dat loopt door tot de schouders) en dat heeft een eigen weging: die
## overnemen, anders prikt de huid door het bandje zodra de arm naar voren gaat.
static func _follow_head(u: Dictionary, d: Dictionary, t: Dictionary, hmap: Array) -> void:
	var names: Array = d["_h"]["bones"]
	var bone: Vector3 = _v3(d["bone_regular"])[names.find("head")]
	var hp := _v3(d["h_pos_regular"])
	var sf: Dictionary = t["surf"][0]
	var per: int = sf["weights"].size() / int(sf["n"])
	var own: int = u["weights"].size() / u["pos"][1].size()
	var map := PackedInt32Array()
	for b in t["bones"].size():
		var c: int = b
		while c >= 0 and not names.has(t["bones"][c]):
			c = t["parents"][c]
		map.append(maxi(names.find(t["bones"][c]) if c >= 0 else 0, 0))
	var low := PackedVector3Array()
	var id := PackedInt32Array()
	for i in int(sf["n"]):
		var p := bone
		for j in 3:
			p += hp[hmap[0][i * 3 + j]] * hmap[1][i * 3 + j]
		if p.y < bone.y - 0.04:
			low.append(p)
			id.append(i)
	var done := 0
	for v in u["pos"][1].size():
		var p: Vector3 = u["pos"][1][v]
		if p.y < bone.y - 0.3:
			continue
		var near := []
		for i in low.size():
			var q := p.distance_squared_to(low[i])
			if q < 0.0009:
				near.append([q, id[i]])
		if near.is_empty():
			continue
		near.sort_custom(func(x, y): return x[0] < y[0])
		var k := 1.0 - smoothstep(0.012, 0.028, sqrt(near[0][0]))
		var w := {}
		for j in own:
			var b: int = u["bones"][v * own + j]
			w[b] = w.get(b, 0.0) + float(u["weights"][v * own + j]) * (1.0 - k)
		near = near.slice(0, 4)
		var sum := 0.0
		for x in near:
			sum += 1.0 / (x[0] + 1e-6)
		for x in near:
			for j in per:
				var b: int = map[sf["bones"][x[1] * per + j]]
				w[b] = w.get(b, 0.0) + float(sf["weights"][x[1] * per + j]) * k / (x[0] + 1e-6) / sum
		var l := w.keys()
		l.sort_custom(func(x, y): return w[x] > w[y])
		l = l.slice(0, own)
		sum = 0.0
		for b in l:
			sum += w[b]
		for j in own:
			u["bones"][v * own + j] = l[j] if j < l.size() else 0
			u["weights"][v * own + j] = w[l[j]] / sum if j < l.size() else 0.0
		done += 1
	print("    bandjes: %d punten volgen het hoofdmodel" % done)

## Plaats van elke vertex van het creator-hoofd op het hoofd van dit lichaam: zelfde UV, binnen een driehoek (het hoofd van
## het lichaam heeft meer detail). Geeft per vertex [i0, i1, i2, w0, w1, w2], achter elkaar.
func _head_map(t: Dictionary, d: Dictionary) -> Array:
	const G := 160
	var want: PackedVector2Array = t["surf"][0]["uv"]
	var u := _v2(d["h_uv"])
	var ix: PackedInt32Array = d["h_idx"]
	var grid := {}
	for q in range(0, ix.size(), 3):
		var bb := Rect2(u[ix[q]], Vector2.ZERO).expand(u[ix[q + 1]]).expand(u[ix[q + 2]])
		for x in range(int(floorf(bb.position.x * G)), int(floorf(bb.end.x * G)) + 1):
			for y in range(int(floorf(bb.position.y * G)), int(floorf(bb.end.y * G)) + 1):
				var k := Vector2i(x, y)
				if not grid.has(k):
					grid[k] = PackedInt32Array()
				grid[k].append(q)
	var oi := PackedInt32Array()
	var ow := PackedFloat32Array()
	var worst := 0.0
	var miss := 0
	for w in want:
		var c := Vector2i((w * G).floor())
		var bd := INF
		var hit := [0, 0, 0, 1.0, 0.0, 0.0]
		for dx in [0, -1, 1]:
			for dy in [0, -1, 1]:
				if (dx != 0 or dy != 0) and bd < 1e-5:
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
					var s := maxf(0.0, b1) + maxf(0.0, b2) + maxf(0.0, 1.0 - b1 - b2)      # buiten de driehoek: naar de rand
					var c1 := maxf(0.0, b1) / s
					var c2 := maxf(0.0, b2) / s
					var dist := (a + e1 * c1 + e2 * c2).distance_to(w)
					if dist < bd:
						bd = dist
						hit = [ix[q], ix[q + 1], ix[q + 2], 1.0 - c1 - c2, c1, c2]
		miss += int(bd > 0.004)
		worst = maxf(worst, bd)
		oi.append_array([hit[0], hit[1], hit[2]])
		ow.append_array([hit[3], hit[4], hit[5]])
	print("  hoofd: %d punten (lichaam %d), niet gevonden %d, grootste UV-afstand %.5f" % [want.size(), u.size(), miss, worst])
	if miss > want.size() / 200:
		printerr("  FOUT: hoofd past niet op dit lichaam")
		_ok = false
	return [oi, ow]

## Epic tekent grijs ondergoed op de huid. Bij een open hals of mouwloze jurk zie je dat: vullen met de huid eromheen (steeds
## grover gemiddelde), en in de normal map vlak maken.
static func _no_underwear(im: Image, masks: Dictionary, part: String, only: Image = null) -> Image:
	var n := im.get_width()
	if part.ends_with("_color"):
		var m := Image.create(512, 512, false, Image.FORMAT_L8)
		var sm := im.duplicate()
		sm.resize(512, 512, Image.INTERPOLATE_BILINEAR)
		for y in 512:
			for x in 512:
				var c: Color = sm.get_pixel(x, y)
				if absf(c.r - c.b) < 0.05 and c.r > 0.2 and (only == null or only.get_pixel(x, y).r > 0.5):
					for dy in range(-3, 4):
						for dx in range(-3, 4):
							m.set_pixel(clampi(x + dx, 0, 511), clampi(y + dy, 0, 511), Color.WHITE)
		masks["m"] = m
	if part == "body_srmf" or not masks.has("m"):
		return im
	var flat := Color(0.5, 0.5, 1.0)
	var fill: Image = null
	var mask: Image = masks["m"]
	if part.ends_with("_color"):                   # gemiddelde van de geldige pixels, van fijn naar grof
		fill = im.duplicate()
		fill.resize(512, 512, Image.INTERPOLATE_BILINEAR)
		var lv := [[fill, mask]]
		while lv[-1][0].get_width() > 2:
			var a: Image = lv[-1][0]
			var am: Image = lv[-1][1]
			var h := a.get_width() / 2
			var b := Image.create(h, h, false, Image.FORMAT_RGBF)
			var bm := Image.create(h, h, false, Image.FORMAT_L8)
			for y in h:
				for x in h:
					var s := Vector3.ZERO
					var k := 0
					for q in 4:
						var p := Vector2i(x * 2 + q % 2, y * 2 + q / 2)
						if am.get_pixelv(p).r < 0.5:
							var c := a.get_pixelv(p)
							s += Vector3(c.r, c.g, c.b)
							k += 1
					bm.set_pixel(x, y, Color.BLACK if k > 0 else Color.WHITE)
					if k > 0:
						b.set_pixel(x, y, Color(s.x / k, s.y / k, s.z / k))
			lv.append([b, bm])
		for i in range(lv.size() - 2, -1, -1):
			var up: Image = lv[i + 1][0].duplicate()
			up.resize(lv[i][0].get_width(), lv[i][0].get_width(), Image.INTERPOLATE_CUBIC)
			lv[i][0].convert(Image.FORMAT_RGBF)
			for y in up.get_width():
				for x in up.get_width():
					if lv[i][1].get_pixel(x, y).r > 0.5:
						lv[i][0].set_pixel(x, y, up.get_pixel(x, y))
		fill = lv[0][0]
		fill.resize(n, n, Image.INTERPOLATE_CUBIC)
	var big: Image = mask.duplicate()
	big.resize(n, n, Image.INTERPOLATE_BILINEAR)
	for y in n:
		for x in n:
			var w := big.get_pixel(x, y).r
			if w > 0.0:
				im.set_pixel(x, y, im.get_pixel(x, y).lerp(flat if fill == null else fill.get_pixel(x, y), w))
	return im

## Welk deel van de hoofdtextuur (512 x 512) onder aan de hals zit.
func _neck_area(pack: String) -> Image:
	if _neck != null:
		return _neck
	_neck = Image.create(512, 512, false, Image.FORMAT_L8)
	var d := _read(pack.path_join("body_f"))
	var uv := _v2(d["h_uv"])
	var p := _v3(d["h_pos_regular"])
	for i in uv.size():
		if p[i].y < -0.07:
			_neck.fill_rect(Rect2i(Vector2i(uv[i] * 512.0) - Vector2i(7, 7), Vector2i(15, 15)), Color.WHITE)
	return _neck

var _neck: Image = null

## Donkere huid in BC7 in plaats van BC1. BC1 heeft maar 5-6-5 bits per kleur: bij een donkere textuur zit daar 5-7 % fout in,
## en met een lichte huidtint erover (tot 10x helderder) worden dat oranje vlekken. Lichte texturen hebben 1,5 % en blijven BC1.
func _fine_color(dst: String) -> void:
	for x in ["body_color", "head_color"]:
		var im := Image.load_from_file(dst + x + ".webp")
		im.resize(1, 1, Image.INTERPOLATE_TRILINEAR)
		var dark := im.get_pixel(0, 0).srgb_to_linear().get_luminance() < 0.08
		var p: String = dst + x + ".webp.import"
		var s := FileAccess.get_file_as_string(p).replace("compress/high_quality=true", "compress/high_quality=false")
		if dark:
			s = s.replace("compress/high_quality=false", "compress/high_quality=true")
		var w := FileAccess.open(p, FileAccess.WRITE)
		w.store_string(s)
		w.close()
		print("    %s %s" % [x, "BC7" if dark else "BC1"])

func _textures(pack: String, export: String) -> void:
	for f in Cat.FACES:
		var src: String = export.path_join(f["id"]) + "/textures/"
		var dst: String = ROOT + "cr_" + f["id"] + "/"
		var masks := {}
		for x in [["body_color", 2048, 0.9], ["body_normal", 2048, 0.95], ["body_srmf", 512, 0.9]]:
			var im := Image.load_from_file(src + x[0] + ".png")
			if im == null:
				printerr("  FOUT: geen " + src + x[0])
				_ok = false
				continue
			im.convert(Image.FORMAT_RGB8)
			if im.get_width() > x[1]:
				im.resize(x[1], x[1], Image.INTERPOLATE_LANCZOS)
			if f["frame"] == "f" or x[0] == "body_color":
				im = _no_underwear(im, masks, x[0])
			im.save_webp(dst + x[0] + ".webp", true, x[2])
			var lines := PackedStringArray()           # zelfde importinstellingen als het hoofd
			var h: String = x[0].replace("body", "head")
			for l in FileAccess.get_file_as_string(dst + h + ".webp.import").split("\n"):
				if not (l.begins_with("uid=") or l.begins_with("path") or l.begins_with("dest_files") or l.begins_with("metadata") or l.begins_with("valid=")):
					lines.append(l.replace(h, x[0]))
			var w := FileAccess.open(dst + x[0] + ".webp.import", FileAccess.WRITE)
			w.store_string("\n".join(lines))
			w.close()
		if f["frame"] == "f":                      # ook onder aan de hals van de hoofdtextuur staat een randje hemd
			masks = {}
			for x in ["head_color", "head_normal"]:
				var im := Image.load_from_file(dst + x + ".webp")
				im.convert(Image.FORMAT_RGB8)
				_no_underwear(im, masks, x, _neck_area(pack)).save_webp(dst + x + ".webp", true, 0.95)
		_fine_color(dst)
		print("  texturen ", f["id"])
