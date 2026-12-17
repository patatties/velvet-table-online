extends RefCounted
## CreatorHead: mengt MetaHuman-hoofden tot één nieuw hoofd. Alles gebeurt één keer op de CPU; het resultaat is een gewone
## scene met dezelfde opbouw als <id>.scn van tools/import_metahuman.gd (Skeleton3D > Head, Eyes, HairAttach/Hair, ...).
## MetaHumanAvatarBuilder zet die op een Rocketbox-lichaam zoals elk ander MetaHuman-hoofd, en aan tafel kost een
## gemaakt personage dus evenveel als een vast.
##
## Waarom dit kan: alle hoofden hebben dezelfde vertices (tools/import_creator.gd controleert dat). Per vertex mengen we
## plaats, normaal en elke uitdrukking tussen gezicht A en B, met een gewicht per gebied (ogen, neus, mond, kaak, hoofd).
## Ogen, wimpers en gebit hebben één gewicht, dus ze blijven onvervormd en op hun plek. Haar, wenkbrauwen en baard zijn
## gemaakt op het archetype-hoofd; elke kaartvertex volgt de dichtstbijzijnde hoofdpunten naar het nieuwe hoofd.

const Cat = preload("creator_catalog.gd")
const Shape = preload("creator_shape.gd")

static var _res := {}

## Testmodus (ook: omgevingsvariabele VT_NO_METAHUMAN=1): doen alsof de MetaHuman-bestanden ontbreken, zoals in de publieke build.
static var hide := OS.get_environment("VT_NO_METAHUMAN") == "1"

static func available() -> bool:
	return not hide and ResourceLoader.exists(Cat.DIR + "topo.res") \
		and Cat.FACES.all(func(f): return ResourceLoader.exists(Cat.DIR + "face_" + f["id"] + ".res"))

static func data(n: String) -> Dictionary:
	if not _res.has(n):
		var p := Cat.DIR + n + ".res"
		var r: Resource = load(p) if ResourceLoader.exists(p) else null
		_res[n] = r.get_meta("d") if r != null else {}
	return _res[n]

## Mengaandeel van gezicht B per vertex.
static func _weights(t: Dictionary, f: Dictionary) -> PackedFloat32Array:
	var w := PackedFloat32Array()
	var reg: Array = t["regions"]
	var a := []
	for r in Cat.REGIONS:
		a.append(clampf(float(f[r]) / 100.0, 0.0, 1.0))
	if a.min() == a.max():
		w.resize(reg[0].size())
		w.fill(a[0])
		return w
	w.resize(reg[0].size())
	var r0: PackedFloat32Array = reg[0]
	var r1: PackedFloat32Array = reg[1]
	var r2: PackedFloat32Array = reg[2]
	var r3: PackedFloat32Array = reg[3]
	var r4: PackedFloat32Array = reg[4]
	var a0: float = a[0]
	var a1: float = a[1]
	var a2: float = a[2]
	var a3: float = a[3]
	var a4: float = a[4]
	for i in w.size():
		w[i] = r0[i] * a0 + r1[i] * a1 + r2[i] * a2 + r3[i] * a3 + r4[i] * a4
	return w

static func _mix3(a: PackedVector3Array, b: PackedVector3Array, w: PackedFloat32Array) -> PackedVector3Array:
	var o := a.duplicate()
	for i in o.size():
		o[i] = a[i].lerp(b[i], w[i])
	return o

## Het gemengde hoofd als ruwe gegevens: pos, nrm, tan, ao, eyes, shapes {naam: [verschil, normaal]}. null zonder bestanden.
static func blend(f: Dictionary, with_shapes := true):
	var t := data("topo")
	var a := data("face_" + Cat.FACES[f["a"]]["id"])
	var b := data("face_" + Cat.FACES[f["b"]]["id"])
	if t.is_empty() or a.is_empty() or b.is_empty():
		return null
	var w := _weights(t, f)
	var one: bool = f["a"] == f["b"]
	var o := {"w": w}
	o["pos"] = a["pos"] if one else _mix3(a["pos"], b["pos"], w)
	o["nrm"] = a["nrm"] if one else _mix3(a["nrm"], b["nrm"], w)
	o["tan"] = a["tan"]
	o["ao"] = a["ao"]
	var ew := clampf(float(f["eyes"]) / 100.0, 0.0, 1.0)
	o["eyes"] = [a["eyes"][0].lerp(b["eyes"][0], ew), a["eyes"][1].lerp(b["eyes"][1], ew)]
	var lin := Shape.apply(o, f) if Shape.active(f) else []      # vormschuiven; neutraal = precies het gemengde hoofd
	var sh := {}
	if with_shapes:
		for nm in Cat.SHAPES:
			var dv := PackedVector3Array()
			dv.resize(o["pos"].size())
			var dn: PackedVector3Array = o["nrm"].duplicate()
			var sa: Array = a["shapes"][nm]
			var ix: PackedInt32Array = sa[0]
			var p: PackedVector3Array = sa[1]
			var n: PackedVector3Array = sa[2]
			if one:
				for i in ix.size():
					dv[ix[i]] = p[i]
					dn[ix[i]] += n[i]
			else:
				for i in ix.size():
					var k := ix[i]
					var q := 1.0 - w[k]
					dv[k] = p[i] * q
					dn[k] += n[i] * q
				var sb: Array = b["shapes"][nm]
				ix = sb[0]
				p = sb[1]
				n = sb[2]
				for i in ix.size():
					var k := ix[i]
					dv[k] += p[i] * w[k]
					dn[k] += n[i] * w[k]
			if not lin.is_empty():
				Shape.deltas(nm, dv, lin)
			sh[nm] = [dv, dn]
	o["shapes"] = sh
	return o

## Verplaatsing van de hoofdpunten waaraan een kapsel hangt (archetype -> nieuw hoofd).
static func _carry(h: Dictionary, part: Dictionary, delta: PackedVector3Array) -> PackedVector3Array:
	var bi: PackedInt32Array = part["bi"]
	var bw: PackedFloat32Array = part["bw"]
	var o: PackedVector3Array = part["pos"].duplicate()
	var k := bi.size() / o.size()
	var q := 0
	for i in o.size():
		var d := Vector3.ZERO
		for j in k:
			d += delta[bi[q]] * bw[q]
			q += 1
		o[i] += d
	return o

static func _ctrl(h: Dictionary, field: PackedVector3Array) -> PackedVector3Array:
	var c: PackedInt32Array = h["ctrl"]
	var o := PackedVector3Array()
	o.resize(c.size())
	for i in c.size():
		o[i] = field[c[i]]
	return o

## Bouwt de scene voor keuze `f` (zie CreatorCatalog.unpack). null zonder MetaHuman-bestanden.
## `on` (creator_body.gd): het hoofd op een eigen MetaHuman-lichaam. {"blend": hoofd met aangepaste hals, "skel": skelet,
## "head": plek van het hoofdbot, "bones": bot van topo -> bot in het skelet, "cover": bedekte huid, "neck": aandeel hals}.
## Met `raw` komt de wortel terug in plaats van een PackedScene.
static func build_scene(f: Dictionary, with_shapes := true, closed := false, on := {}, raw := false):
	var m = blend(f, with_shapes) if on.is_empty() else on["blend"]
	if m == null:
		return null
	var t := data("topo")
	var ho: Vector3 = t["head"] if on.is_empty() else on["head"]
	var off := Transform3D(Basis.IDENTITY, ho)
	var root := Node3D.new()
	root.name = "Creator"
	var sk: Skeleton3D = Skeleton3D.new() if on.is_empty() else on["skel"]
	root.add_child(sk)
	sk.owner = root
	if on.is_empty():
		sk.name = "Skeleton3D"
		sk.rotation.y = t["yaw"]
		for b in t["bones"].size():
			sk.add_bone(t["bones"][b])
		for b in t["bones"].size():
			sk.set_bone_parent(b, t["parents"][b])
			sk.set_bone_rest(b, t["rest"][b])
	# oogbotten naar het gemengde gezicht
	var hg := Transform3D.IDENTITY
	var hb := sk.find_bone("head")
	var c := hb
	while c >= 0:
		hg = sk.get_bone_rest(c) * hg
		c = sk.get_bone_parent(c)
	for e in 2:
		var eb := sk.find_bone(["FACIAL_L_Eye", "FACIAL_R_Eye"][e])
		var r := sk.get_bone_rest(eb)
		r.origin = hg.affine_inverse() * (ho + (m["eyes"][e] as Vector3))
		sk.set_bone_rest(eb, r)
	sk.reset_bone_poses()
	# haar, baard en wenkbrauwen meenemen
	var hairs := {}
	for slot in ["hair", "brows", "beard", "moustache"]:
		var src := Cat.src_of(slot, f[slot])
		var h := data("hair_" + src) if src != "" else {}
		if not h.is_empty():
			hairs[slot] = h
	var delta := {}                  # kapselhoofd -> verplaatsing per hoofdvertex
	for slot in hairs:
		var fk := Cat.fit_of(Cat.src_of(slot, f[slot]))
		hairs[slot]["fit"] = fk
		if not delta.has(fk):
			var fit: PackedVector3Array = data("fit_" + fk)["pos"]
			var d: PackedVector3Array = (m["pos"] as PackedVector3Array).slice(0, fit.size())
			for i in d.size():
				d[i] -= fit[i]
			delta[fk] = d
	var col := _colors(m["ao"], t, f)
	if not on.is_empty():            # in de hals de schaduw van kraag en kleding, gelijk aan die op het lichaam
		for i in col.size():
			var w: float = on["neck"][i]
			if w > 0.0:
				col[i].r = lerpf(col[i].r, on["ao"][i] / 255.0, w)
	var head := ArrayMesh.new()
	head.blend_shape_mode = Mesh.BLEND_SHAPE_MODE_RELATIVE
	if with_shapes:
		for nm in Cat.SHAPES:
			head.add_blend_shape(nm)
	var eyes := ArrayMesh.new()
	for s in t["surf"]:
		var b: int = s["base"]
		var e: int = b + int(s["n"])
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		var sp := (m["pos"] as PackedVector3Array).slice(b, e)
		if s["name"] == "head" and on.is_empty():     # de borst wijkt naar binnen: kleding en eigen huid van het lichaam liggen ervoor
			var p0: PackedVector3Array = m.get("pos0", m["pos"])
			var ey: float = (m["eyes"][0] as Vector3).y
			var ez: float = (m["eyes"][0] as Vector3).z
			for i in sp.size():
				if p0[i].y < ey - 0.13:
					sp[i].z -= (0.032 if closed else 0.006) * smoothstep(0.13, 0.18, ey - p0[i].y) * smoothstep(-0.09, -0.05, p0[i].z - ez)
		a[Mesh.ARRAY_VERTEX] = off * sp
		a[Mesh.ARRAY_NORMAL] = (m["nrm"] as PackedVector3Array).slice(b, e)
		a[Mesh.ARRAY_TANGENT] = (m["tan"] as PackedFloat32Array).slice(b * 4, e * 4)
		a[Mesh.ARRAY_TEX_UV] = s["uv"]
		a[Mesh.ARRAY_BONES] = s["bones"] if on.is_empty() else _remap(s["bones"], on["bones"])
		a[Mesh.ARRAY_WEIGHTS] = s["weights"]
		a[Mesh.ARRAY_INDEX] = s["index"]
		var lods: Dictionary = s["lods"]
		if s["name"] == "head":
			a[Mesh.ARRAY_COLOR] = col
			if on.is_empty():
				if not _bust.has(closed):
					_bust[closed] = _trim_bust(s, m, closed)
				a[Mesh.ARRAY_INDEX] = _bust[closed][0]
				lods = _bust[closed][1]
			else:
				a[Mesh.ARRAY_INDEX] = _uncovered(s["index"], on["cover"])
				lods = {}
				for l in s["lods"]:
					lods[l] = _uncovered(s["lods"][l], on["cover"])
		var is_eye: bool = Cat.EYE_SURFACES.has(s["name"])
		var shapes := []
		if with_shapes and not is_eye:
			for nm in Cat.SHAPES:
				var sa := []
				sa.resize(Mesh.ARRAY_MAX)
				sa[Mesh.ARRAY_VERTEX] = (m["shapes"][nm][0] as PackedVector3Array).slice(b, e)
				sa[Mesh.ARRAY_NORMAL] = (m["shapes"][nm][1] as PackedVector3Array).slice(b, e)
				sa[Mesh.ARRAY_TANGENT] = a[Mesh.ARRAY_TANGENT]
				shapes.append(sa)
		var am := eyes if is_eye else head
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, shapes, lods)
		am.surface_set_name(am.get_surface_count() - 1, s["name"])
	# wenkbrauwen, baard en snor zijn extra oppervlakken van het hoofd: ze volgen dan vanzelf elke uitdrukking
	for slot in ["brows", "beard", "moustache"]:
		if not hairs.has(slot):
			continue
		var h: Dictionary = hairs[slot]
		var part: Dictionary = h["cards"]
		var a := _card_arrays(part, off * _carry(h, part, _ctrl(h, delta[h["fit"]])))
		var n: int = part["pos"].size()
		var bo := PackedInt32Array()
		bo.resize(n * 4)
		var we := PackedFloat32Array()
		we.resize(n * 4)
		for i in n:
			bo[i * 4] = hb
			we[i * 4] = 1.0
		a[Mesh.ARRAY_BONES] = bo
		a[Mesh.ARRAY_WEIGHTS] = we
		var shapes := []
		if with_shapes:
			var zero := {"pos": PackedVector3Array(), "bi": part["bi"], "bw": part["bw"]}
			zero["pos"].resize(n)
			for nm in Cat.SHAPES:
				var sa := []
				sa.resize(Mesh.ARRAY_MAX)
				sa[Mesh.ARRAY_VERTEX] = _carry(h, zero, _ctrl(h, m["shapes"][nm][0]))
				sa[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
				sa[Mesh.ARRAY_TANGENT] = a[Mesh.ARRAY_TANGENT]
				shapes.append(sa)
		head.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, shapes, part["lods"])
		head.surface_set_name(head.get_surface_count() - 1, slot)
	for p in [["Head", head], ["Eyes", eyes]]:
		var mi := MeshInstance3D.new()
		mi.name = p[0]
		mi.mesh = p[1]
		sk.add_child(mi)
		mi.owner = root
	if hairs.has("hair"):
		var h: Dictionary = hairs["hair"]
		var cd := _ctrl(h, delta[h["fit"]])
		for p in [["Hair", "cards"]]:            # geen helm: de haarwortels op de huid doen dat werk (zie _colors)
			if not h.has(p[1]):
				continue
			var am := ArrayMesh.new()
			am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _card_arrays(h[p[1]], _carry(h, h[p[1]], cd)), [], h[p[1]]["lods"])
			var ba := BoneAttachment3D.new()
			ba.name = p[0] + "Attach"
			ba.bone_name = "head"
			sk.add_child(ba)
			ba.owner = root
			var mi := MeshInstance3D.new()
			mi.name = p[0]
			mi.mesh = am
			mi.transform = hg.affine_inverse() * off
			ba.add_child(mi)
			mi.owner = root
	if raw:
		return root
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps

static func _remap(b: PackedInt32Array, to: PackedInt32Array) -> PackedInt32Array:
	var o := b.duplicate()
	for i in o.size():
		o[i] = to[b[i]]
	return o

## Driehoeken die niet helemaal onder de kleding zitten.
static func _uncovered(ix: PackedInt32Array, cover: PackedByteArray) -> PackedInt32Array:
	var o := PackedInt32Array()
	for q in range(0, ix.size(), 3):
		if cover[ix[q]] == 0 or cover[ix[q + 1]] == 0 or cover[ix[q + 2]] == 0:
			o.append_array([ix[q], ix[q + 1], ix[q + 2]])
	return o

## De achterkant van de buste (onder de nek) prikt door de rug van een jasje: weg. Voor blijft hij, voor open halslijnen.
const BUST_BACK := 0.175          # zoveel onder de ogen
const BUST_SIDE := 0.075          # halve breedte: daarbuiten zijn het schouders, die staken door de mouwen
const BUST_CLOSED := 0.215        # bij een coltrui of gekleurde kraag loopt de hals niet verder dan dit onder de ogen
static var _bust := {}          # dichte halslijn (bool) -> [index, lods]

static func _trim_bust(s: Dictionary, m: Dictionary, closed: bool) -> Array:
	var pos: PackedVector3Array = m.get("pos0", m["pos"])
	var eye: Vector3 = (m["eyes"][0] + m["eyes"][1]) * 0.5
	var cut := func(ix: PackedInt32Array) -> PackedInt32Array:
		var o := PackedInt32Array()
		for q in range(0, ix.size(), 3):
			var keep := true
			for j in 3:
				var p := pos[int(s["base"]) + ix[q + j]]
				keep = keep and (p.y > eye.y - BUST_BACK or p.z > eye.z - 0.11)
				keep = keep and (p.y > eye.y - 0.12 or absf(p.x - eye.x) < BUST_SIDE)
				keep = keep and not (closed and p.y < eye.y - BUST_CLOSED)
			if keep:
				o.append_array(ix.slice(q, q + 3))
		return o
	var lods := {}
	for e in s["lods"]:
		lods[e] = cut.call(s["lods"][e])
	return [cut.call(s["index"]), lods]

static func _card_arrays(part: Dictionary, pos: PackedVector3Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = pos
	a[Mesh.ARRAY_NORMAL] = part["nrm"]
	a[Mesh.ARRAY_TANGENT] = part["tan"]
	a[Mesh.ARRAY_TEX_UV] = part["uv"]
	if not part.get("uv2", PackedVector2Array()).is_empty():
		a[Mesh.ARRAY_TEX_UV2] = part["uv2"]      # wortelplaats: lokken in metahuman_hair.gdshaderinc
	a[Mesh.ARRAY_INDEX] = part["index"]
	return a

## Vertexkleur van de huid: r = occlusie, g = haarlijn van het kapsel, b = baardschaduw.
static func _colors(ao: PackedByteArray, t: Dictionary, f: Dictionary) -> PackedColorArray:
	var n: int = t["surf"][0]["n"]
	var hl := PackedByteArray()
	var hs := Cat.hairline_src(f["hair"])
	if hs != "":
		var hd := data("hair_" + hs)
		hl = hd.get("roots" if Cat.src_of("hair", f["hair"]) != "" else "scalp", PackedByteArray())
	var st := PackedByteArray()
	if int(f["stubble"]) > 0 or int(f["beard"]) > 0 or int(f["moustache"]) > 0:
		st = data("hair_" + Cat.BEARDS[1]["src"]).get("near", PackedByteArray()).duplicate()
		var mo: PackedByteArray = data("hair_" + Cat.MOUSTACHES[1]["src"]).get("near", PackedByteArray())
		for i in mini(st.size(), mo.size()):
			st[i] = maxi(st[i], mo[i])
	var o := PackedColorArray()
	o.resize(n)
	for i in n:
		o[i] = Color(ao[i] / 255.0, hl[i] / 255.0 if hl.size() == n else 0.0, st[i] / 255.0 if st.size() == n else 0.0, 1.0)
	return o
