extends RefCounted
## CreatorBody: MetaHuman-lichaam met eigen gesneden kleding voor een gemaakt personage. Levert één scene met een gewoon
## skelet (spelbotten van de UE-mannequin, zie metahuman_rig.gd): Body (hals, armen, handen), Outfit (één oppervlak per
## stof) en het gemengde hoofd van CreatorHead. MetaHumanRig speelt daarop dezelfde zit- en inzetanimaties als overal.
##
## Drie lichamen per geslacht (slank, gewoon, stevig) hebben dezelfde punten, dus de bouwvorm is een gewone menging van
## punten en botten; kleding en lichaam schuiven samen. Gegevens: tools/import_creator_body.gd (niet in git).

const Cat = preload("creator_catalog.gd")
const CreatorHead = preload("creator_head.gd")
const EYE_BONES := ["FACIAL_L_Eye", "FACIAL_R_Eye"]
const CLOTH_SHADER := "res://game/shaders/creator_cloth.gdshader"

## Gegevens van lichaam `fr` ("m"/"f") en kledingstuk i (1..) aanwezig?
static var hide := false          # test: doen alsof de lichamen er niet zijn

static func available(fr: String, i: int) -> bool:
	return not hide and CreatorHead.available() and i > 0 and i <= Cat.OUTFITS[fr].size() and ResourceLoader.exists(Cat.DIR + "body_" + fr + ".res") \
		and ResourceLoader.exists(Cat.DIR + "outfit_" + Cat.OUTFITS[fr][i - 1]["id"] + ".res")

## Bouwvorm 0..100 -> [lichaam a, lichaam b, aandeel b] met 0 = slank, 50 = gewoon, 100 = stevig.
static func build_mix(v: int) -> Array:
	var x := clampf(v / 50.0, 0.0, 2.0)
	return [0, 1, x] if x <= 1.0 else [1, 2, x - 1.0]

static func _mix(l: Array, m: Array) -> PackedVector3Array:
	var a: PackedVector3Array = l[m[0]]
	var b: PackedVector3Array = l[m[1]]
	var t: float = m[2]
	if t <= 0.0:
		return a
	if t >= 1.0:
		return b
	var o := a.duplicate()
	for i in o.size():
		o[i] = a[i].lerp(b[i], t)
	return o

# ------------------------------------------------------------------ lengte en schouders

const TALL := 0.035               # lengte: zoveel groter of kleiner bij 100 en 0 (ongeveer 6 cm)
const SHOULDER := 0.022           # schouders: zoveel breder of smaller per kant (m)
## Aandeel van de schouderverschuiving per bot; alles vanaf de bovenarm schuift helemaal mee. Romp: ook naar rato van de afstand tot het midden.
const SHOULDER_SHARE := {"clavicle": 0.75, "spine_05": 0.5, "spine_04": 0.35, "spine_03": 0.2}

## Wat er na de bouwvorm nog verandert: {} (neutraal) of {"scale", "dx", "share" (bot -> aandeel), "arm" (bot -> 1 links, -1 rechts, 0), "half"}.
static func _stature(f: Dictionary, d: Dictionary, mix: Array) -> Dictionary:
	if int(f["height"]) == 50 and int(f["shoulders"]) == 50:
		return {}
	var names: Array = d["names"]
	var at := _mix(d["bone_pos"], mix)
	var share := PackedFloat32Array()
	var arm := PackedFloat32Array()
	for i in names.size():
		var n: String = names[i]
		var s := 0.0
		var a := 0.0
		var b := i
		while b >= 0 and a == 0.0:
			if String(names[b]).begins_with("upperarm_l") or String(names[b]).begins_with("upperarm_r"):
				a = signf(at[names.find(String(names[b]).left(10))].x)
				s = 1.0
			b = int(d["parents"][b])
		if a == 0.0:
			s = SHOULDER_SHARE.get(n.trim_suffix("_l").trim_suffix("_r"), 0.0)
		share.append(s)
		arm.append(a)
	for e in EYE_BONES:              # staan achteraan in het skelet
		share.append(0.0)
		arm.append(0.0)
	return {"scale": 1.0 + TALL * (int(f["height"]) - 50) / 50.0, "dx": SHOULDER * (int(f["shoulders"]) - 50) / 50.0, "share": share, "arm": arm,
		"half": absf(at[names.find("upperarm_l")].x)}

## Punten (met hun botten en gewichten) naar de gekozen lengte en schouders.
static func _restate(pos: PackedVector3Array, bones: PackedInt32Array, weights: PackedFloat32Array, st: Dictionary) -> PackedVector3Array:
	if st.is_empty():
		return pos
	var o := pos.duplicate()
	var dx: float = st["dx"]
	if dx != 0.0:
		var share: PackedFloat32Array = st["share"]
		var arm: PackedFloat32Array = st["arm"]
		var half: float = st["half"]
		var k := bones.size() / pos.size()
		var q := 0
		for i in o.size():
			var s := 0.0
			var x := o[i].x
			for j in k:
				var b := bones[q]
				var w := share[b] * weights[q]
				if w > 0.0:
					s += w * (arm[b] if arm[b] != 0.0 else clampf(x / half, -1.0, 1.0))
				q += 1
			if s != 0.0:
				o[i].x = x + s * dx
	return Transform3D(Basis.from_scale(Vector3.ONE * float(st["scale"])), Vector3.ZERO) * o

static func _bones_at(d: Dictionary, mix: Array, st: Dictionary) -> PackedVector3Array:
	var at := _mix(d["bone_pos"], mix)
	if st.is_empty():
		return at
	at = at.duplicate()
	for i in at.size():
		var a: float = st["arm"][i]
		at[i].x += float(st["dx"]) * float(st["share"][i]) * (a if a != 0.0 else clampf(at[i].x / float(st["half"]), -1.0, 1.0))
		at[i] *= float(st["scale"])
	return at

## De hals van het hoofd gaat over in de hals van dit lichaam: onder de kin (zoveel onder de ogen) loopt dat van 0 naar 1.
const NECK_TOP := 0.115
const NECK_END := 0.178

static func neck_share(y_below_eyes: float) -> float:
	return smoothstep(NECK_TOP, NECK_END, y_below_eyes)

## Past het gemengde hoofd `m` (CreatorHead.blend) aan de hals van het lichaam aan. Geeft het aandeel lichaam per punt.
static func _fit_neck(m: Dictionary, d: Dictionary, mix: Array, n: int, st := {}, map := PackedInt32Array()) -> PackedFloat32Array:
	var hp := _mix(d["head_pos"], mix)
	if not st.is_empty():
		var s: Dictionary = CreatorHead.data("topo")["surf"][0]
		hp = _restate(hp.slice(0, n), CreatorHead._remap(s["bones"], map), s["weights"], st)
	var hn := _mix(d["head_nrm"], mix)
	var pos: PackedVector3Array = m["pos"].duplicate()
	var p0: PackedVector3Array = m.get("pos0", m["pos"])      # zonder vormschuiven: een lange kin verlegt de hals niet
	var nrm: PackedVector3Array = m["nrm"].duplicate()
	var ey: float = (m["eyes"][0] as Vector3).y
	var w := PackedFloat32Array()
	w.resize(n)
	for i in n:
		var t := neck_share(ey - p0[i].y)
		w[i] = t
		if t > 0.0:
			pos[i] = pos[i].lerp(hp[i], t)
			nrm[i] = nrm[i].lerp(hn[i], t).normalized()
	m["pos"] = pos
	m["nrm"] = nrm
	return w

## Skelet met de rustplekken van dit lichaam en de draaiing van de botten uit het archetype.
static func _skeleton(d: Dictionary, at: PackedVector3Array, eyes: Array, t: Dictionary) -> Skeleton3D:
	var sk := Skeleton3D.new()
	sk.name = "Skeleton3D"
	sk.rotation.y = PI
	var names: Array = d["names"]
	var g := []
	var ref := []                     # globale rust van het archetype
	for b in t["bones"].size():
		var p: int = t["parents"][b]
		ref.append(t["rest"][b] if p < 0 else ref[p] * t["rest"][b])
	for i in names.size():
		sk.add_bone(names[i])
		var k: int = t["bones"].find(names[i])
		g.append(Transform3D((ref[k] as Transform3D).basis.orthonormalized() if k >= 0 else Basis.IDENTITY, at[i]))
	for i in names.size():
		var p := int(d["parents"][i])
		if p >= 0:
			sk.set_bone_parent(i, p)
		sk.set_bone_rest(i, g[i] if p < 0 else (g[p] as Transform3D).affine_inverse() * (g[i] as Transform3D))
	var hb := sk.find_bone("head")
	for e in 2:
		var eb := sk.add_bone(EYE_BONES[e])
		sk.set_bone_parent(eb, hb)
		var k: int = t["bones"].find(EYE_BONES[e])
		sk.set_bone_rest(eb, (g[hb] as Transform3D).affine_inverse() * Transform3D((ref[k] as Transform3D).basis.orthonormalized(), at[hb] + eyes[e]))
	sk.reset_bone_poses()
	return sk

## Bot van het archetype (met hulpbotten) -> bot in het spelskelet (dichtstbijzijnde ouder die meedoet).
static func _bone_map(t: Dictionary, sk: Skeleton3D) -> PackedInt32Array:
	var o := PackedInt32Array()
	for b in t["bones"].size():
		var c: int = b
		while c >= 0 and sk.find_bone(t["bones"][c]) < 0:
			c = t["parents"][c]
		o.append(maxi(sk.find_bone(t["bones"][c]) if c >= 0 else 0, 0))
	return o

static func _surface(am: ArrayMesh, u: Dictionary, mix: Array, name: String, st := {}) -> void:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = _restate(_mix(u["pos"], mix), u["bones"], u["weights"], st)
	a[Mesh.ARRAY_NORMAL] = _mix(u["nrm"], mix)
	a[Mesh.ARRAY_TANGENT] = u["tan"]
	a[Mesh.ARRAY_TEX_UV] = u["uv"]
	if u.has("uv2"):
		a[Mesh.ARRAY_TEX_UV2] = u["uv2"]
	a[Mesh.ARRAY_COLOR] = u["color"]
	a[Mesh.ARRAY_BONES] = u["bones"]
	a[Mesh.ARRAY_WEIGHTS] = u["weights"]
	a[Mesh.ARRAY_INDEX] = u["index"]
	# kleding heeft acht botten per punt (met vier verspringt de stof in zit), oudere gegevens vier
	var eight: bool = u["bones"].size() == a[Mesh.ARRAY_VERTEX].size() * 8
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], u["lods"], Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if eight else 0)
	am.surface_set_name(am.get_surface_count() - 1, name)

static func build_scene(f: Dictionary, fr: String) -> PackedScene:
	var d := CreatorHead.data("body_" + fr)
	var o := CreatorHead.data("outfit_" + Cat.OUTFITS[fr][int(f["outfit"]) - 1]["id"])
	var t := CreatorHead.data("topo")
	var m = CreatorHead.blend(f, true)
	if d.is_empty() or o.is_empty() or m == null:
		return null
	var mix := build_mix(int(f["build"]))
	var n: int = t["surf"][0]["n"]
	var st := _stature(f, d, mix)
	var at := _bones_at(d, mix, st)
	var sk := _skeleton(d, at, m["eyes"], t)
	var map := _bone_map(t, sk)
	var neck := _fit_neck(m, d, mix, n, st, map)
	var hb := sk.find_bone("head")
	var root: Node3D = CreatorHead.build_scene(f, true, false, {"blend": m, "skel": sk, "head": at[hb], "bones": map,
		"cover": o["head_cov"], "ao": o["head_ao"], "neck": neck}, true)
	var am := ArrayMesh.new()
	var col := PackedColorArray()
	for x in o["body"]["ao"]:
		col.append(Color(x / 255.0, 0.0, 0.0))
	_surface(am, {"pos": d["pos"], "nrm": d["nrm"], "tan": d["tan"], "uv": d["uv"], "color": col, "bones": d["bones"], "weights": d["weights"],
		"index": o["body"]["index"], "lods": o["body"]["lods"]}, mix, "body", st)
	var cl := ArrayMesh.new()
	for u in o["surf"]:
		_surface(cl, u, mix, u["name"], st)
	for p in [["Body", am], ["Outfit", cl]]:
		var mi := MeshInstance3D.new()
		mi.name = p[0]
		mi.mesh = p[1]
		sk.add_child(mi)
		mi.owner = root
	var ps := PackedScene.new()
	ps.pack(root)
	root.free()
	return ps

# ------------------------------------------------------------------ stoffen

static var _weaves := {}

## Kleine herhaalbare normal map: "twill" (wol), "knit" (tricot), "fine" (katoen, zijde).
static func weave(kind: String) -> Texture2D:
	if _weaves.has(kind):
		return _weaves[kind]
	var n := 64
	var h := func(x: int, y: int) -> float:
		var u := float(posmod(x, n)) / n
		var v := float(posmod(y, n)) / n
		match kind:
			"twill":                # schuine lijnen, per draad onderbroken
				var r := fposmod((u + v) * 4.0, 1.0)
				return sin(r * PI) * (0.75 + 0.25 * sin((u - v) * TAU * 8.0))
			"linen":                # platbinding met ongelijke draden
				var a := sin(u * TAU * 4.0) * (0.75 + 0.25 * sin(v * TAU + u * 9.0))
				var b := sin(v * TAU * 4.0) * (0.75 + 0.25 * sin(u * TAU * 2.0 + 2.0))
				return maxf(a, b) * 0.7
			"knit":                 # ribbels met V-steken
				var rib := absf(sin(u * PI * 2.0))
				var q := fposmod(v * 4.0 + absf(fposmod(u * 2.0, 1.0) - 0.5) * 1.6, 1.0)
				return rib * 0.8 + sin(q * PI) * 0.45
		return (absf(sin(u * PI * 8.0)) + absf(sin(v * PI * 8.0))) * 0.5
	var im := Image.create(n, n, true, Image.FORMAT_RGB8)
	for y in n:
		for x in n:
			var dx: float = h.call(x + 1, y) - h.call(x - 1, y)
			var dy: float = h.call(x, y + 1) - h.call(x, y - 1)
			var v := Vector3(-dx * 2.2, dy * 2.2, 1.0).normalized()
			im.set_pixel(x, y, Color(v.x * 0.5 + 0.5, v.y * 0.5 + 0.5, v.z * 0.5 + 0.5))
	im.generate_mipmaps(true)
	_weaves[kind] = ImageTexture.create_from_image(im)
	return _weaves[kind]

## soort stof -> [weefsel, tegel (m), diepte, ruwheid, glans, waas (fluweel/wol aan de rand)]
const CLOTHS := {
	"wool": ["twill", 0.006, 0.4, 0.86, 0.25, 0.25],
	"velvet": ["fine", 0.004, 0.35, 0.95, 0.15, 1.0],
	"satin": ["fine", 0.0025, 0.2, 0.5, 0.35, 0.15],
	"crepe": ["fine", 0.003, 0.35, 0.64, 0.3, 0.45],
	"silk": ["fine", 0.0025, 0.15, 0.5, 0.4, 0.1],
	"cotton": ["fine", 0.003, 0.3, 0.85, 0.2, 0.0],
	"knit": ["knit", 0.011, 1.0, 0.95, 0.15, 0.35],
	"leather": ["fine", 0.01, 0.1, 0.3, 0.5, 0.0],
	"pearl": ["fine", 0.01, 0.0, 0.22, 0.6, 0.0],
	"linen": ["linen", 0.006, 0.5, 0.93, 0.15, 0.1],
	"metal": ["fine", 0.01, 0.0, 0.3, 0.5, 0.0],
}
## Eigen tweede kleur per patroon (accent_color 0): [hoe ver van de hoofdstof af, waarheen op donkere stof, waarheen op lichte stof].
const ACCENTS := [[], [0.75, Color(0.8, 0.8, 0.82), Color(0.12, 0.13, 0.18)], [0.4, Color(0.75, 0.73, 0.7), Color(0.16, 0.15, 0.16)],
	[0.3, Color(0.78, 0.77, 0.75), Color(0.2, 0.18, 0.16)], [0.75, Color(0.66, 0.5, 0.26), Color(0.55, 0.42, 0.24)], [0.85, Color(0.88, 0.86, 0.8), Color(0.1, 0.1, 0.14)]]

## Tweede kleur van patroon p op stofkleur c; own = plek in OUTFIT_COLORS, 0 = de eigen kleur van het patroon.
static func accent(p: int, own: int, c: Color) -> Color:
	if own > 0:
		return Cat.OUTFIT_COLORS[own]["c"]
	var a: Array = ACCENTS[p]
	return c.lerp(a[1] if c.get_luminance() < 0.45 else a[2], a[0])

static func cloth(kind: String, c: Color) -> ShaderMaterial:
	var k: Array = CLOTHS[kind]
	var m := ShaderMaterial.new()
	m.shader = load(CLOTH_SHADER)
	m.set_shader_parameter("color", c)
	m.set_shader_parameter("weave_tex", weave(k[0]))
	m.set_shader_parameter("tiling", 1.0 / float(k[1]))
	m.set_shader_parameter("depth", k[2])
	m.set_shader_parameter("rough", k[3])
	m.set_shader_parameter("spec", k[4])
	m.set_shader_parameter("sheen", k[5])
	m.set_shader_parameter("metal", 1.0 if kind == "metal" else 0.0)
	return m

## Materialen voor de oppervlakken van een kledingstuk: {naam: ShaderMaterial}. De hoofdstof krijgt de gekozen kleur en het patroon.
static func outfit_mats(f: Dictionary, fr: String) -> Dictionary:
	var e: Dictionary = Cat.OUTFITS[fr][int(f["outfit"]) - 1]
	var out := {}
	var pat := int(f.get("pattern", 0))
	for s in e["mats"]:
		var c: Color = e["mats"][s][1]
		if int(f["outfit_color"]) > 0 and (e["main"] as Array).has(s):
			c = Cat.OUTFIT_COLORS[f["outfit_color"]]["c"]
		elif int(f["outfit_color"]) > 0 and s == "trim" and e["id"] == "f_gown":
			c = (Cat.OUTFIT_COLORS[f["outfit_color"]]["c"] as Color).darkened(0.3)      # bies en ceintuur in de kleur van de jurk
		out[s] = cloth(e["mats"][s][0], c)
		if pat > 0 and (e["main"] as Array).has(s):
			out[s].set_shader_parameter("pattern", pat)
			out[s].set_shader_parameter("accent", accent(pat, int(f.get("accent_color", 0)), c))
	return out
