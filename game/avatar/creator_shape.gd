extends RefCounted
## CreatorShape: de vormschuiven van de character creator (CreatorCatalog.SHAPE_KEYS) als verschuivingen van het gemengde hoofd.
## CreatorHead.blend() roept apply() aan vóór de uitdrukkingen gebouwd worden. Staan alle schuiven op 50, dan gebeurt er niets:
## het hoofd is dan op de bit gelijk aan een hoofd zonder schuiven.
##
## Hoe: alle hoofden hebben dezelfde UV, dus de plek op de huid (a = afstand tot de middenlijn, v = hoogte) zegt bij elk gezicht
## hetzelfde. Per schuif is er één gewicht per punt met zachte randen, eenmalig berekend; het verplaatsen zelf gebeurt met
## maten van het gezicht van nu (oogmidden, middenlijn). Wat bij elkaar hoort beweegt als één stuk:
##   - rond elk oog is het gewicht overal 1 (bol, oogleden, wimpers, ooghoek): schalen, draaien en schuiven om het oogmidden.
##     De uitslag van knipperen draait en schaalt mee (deltas()), dus een dicht ooglid sluit precies zo goed als eerst;
##   - het gebit volgt gezichtsbreedte helemaal en mondbreedte deels;
##   - kapsel, wenkbrauwen, baard en haarlijn hangen aan de hoofdpunten en volgen vanzelf (CreatorHead._carry).

const Cat = preload("creator_catalog.gd")

# Uiterste uitslag bij 0 en 100 (m, deel of radialen). Gekozen op beelden van alle zes gezichten: ook 0 en 100 zijn nog een mens.
const EYE_SIZE := 0.11
const EYE_SPACE := 0.0032
const EYE_TILT := deg_to_rad(6.5)
const BROW_UP := 0.0045
const BROW_DOWN := 0.0035
const NOSE_WIDTH := 0.2
const NOSE_LENGTH := 0.0042
const NOSE_BRIDGE := 0.004
const MOUTH_WIDTH := 0.16
const LIP_OUT := 0.0023          # lippenrand omhoog/omlaag
const LIP_FORWARD := 0.0026
const JAW_WIDER := 0.075         # breder bolt al snel op als dikke wangen
const JAW_NARROWER := 0.12
const CHIN := 0.0066
const FACE_WIDTH := 0.06
const EAR := 0.2

const EYE_UV := Vector2(0.122, 0.376)        # midden van het oog: (a, v)
const LIP_V := 0.5862                        # spleet tussen de lippen
const LIP_A := 0.0855                        # mondhoek

static var _f := {}              # gewichten en hulplijsten, eenmalig

static func active(f: Dictionary) -> bool:
	for k in Cat.SHAPE_KEYS:
		if int(f.get(k, 50)) != 50:
			return true
	return false

## -1..1
static func amount(f: Dictionary, k: String) -> float:
	return (clampi(int(f.get(k, 50)), 0, 100) - 50) / 50.0

static func _band(x: float, lo0: float, lo1: float, hi1: float, hi0: float) -> float:
	return smoothstep(lo0, lo1, x) * (1.0 - smoothstep(hi1, hi0, x))

## Aandeel van het oog (1 = beweegt als één stuk met de bol).
static func orbit(a: float, v: float) -> float:
	var r := Vector2((a - EYE_UV.x) / (0.078 if a > EYE_UV.x else 0.06), (v - EYE_UV.y) / (0.044 if v < EYE_UV.y else 0.046)).length()
	return 1.0 - smoothstep(1.0, 1.7, r)

## Gewicht van elke schuif op plek (a, v) van de huid. Volgorde = KEYS.
const KEYS := ["brow_height", "nose_width", "nose_length", "nose_bridge", "mouth_width", "lip_up", "lip_fwd", "jaw_width", "chin_length",
	"cheek_high", "cheek_low", "ear_size"]

static func _weights(a: float, v: float) -> Array:
	var lip := sqrt(maxf(1.0 - pow(a / LIP_A, 2.0), 0.0))
	var q := (v - LIP_V) / maxf((0.0385 if v < LIP_V else 0.0395) * lip, 0.004)       # 0 = spleet, -1 bovenrand, 1 onderrand
	var s := absf(q)
	var taper := lip * lip
	var aside := smoothstep(0.088, 0.14, a)          # wang: neusvleugel en mondhoek blijven staan
	var ear := Vector2((a - 0.352) / 0.052, (v - 0.46) / 0.104).length()
	return [
		_band(v, 0.225, 0.285, 0.312, 0.352) * lerpf(0.45, 1.0, smoothstep(0.0, 0.045, a)) * (1.0 - smoothstep(0.17, 0.27, a)),
		_band(v, 0.435, 0.475, 0.503, 0.53) * (1.0 - smoothstep(0.085, 0.15, a)),
		_band(v, 0.37, 0.455, 0.505, 0.542) * (1.0 - smoothstep(0.055, 0.125, a)),
		_band(v, 0.285, 0.35, 0.4, 0.452) * (1.0 - smoothstep(0.006, 0.064, a)),
		1.0 - smoothstep(1.0, 1.9, Vector2(a / 0.092, (v - LIP_V) / 0.05).length()),
		signf(-q) * taper * (smoothstep(0.1, 1.0, s) if s <= 1.0 else 1.0 - smoothstep(1.0, 2.1, s)),
		taper * (lerpf(0.4, 1.0, smoothstep(0.0, 0.5, s)) if s <= 0.5 else 1.0 - smoothstep(0.5, 1.7, s)),
		_band(v, 0.41, 0.6, 0.67, 0.78) * _band(a, 0.07, 0.24, 0.32, 0.45),
		_band(v, 0.632, 0.69, 0.72, 0.79) * (1.0 - smoothstep(0.06, 0.21, a)),
		aside * (1.0 - smoothstep(0.15, 1.0, Vector2((a - 0.15) / 0.12, (v - 0.465) / 0.075).length())),
		aside * (1.0 - smoothstep(0.15, 1.0, Vector2((a - 0.16) / 0.12, (v - 0.552) / 0.085).length())),
		1.0 - smoothstep(0.8, 1.25, ear),
	]

## Gewichten per punt: {sleutel: [punten, gewichten]}, plus "orbit" ([punten links, gewichten, rechts, gewichten]), "orb" en "wide"
## (per punt), "weld" (punt -> eerste punt op dezelfde plek), "tris" en "ear" (vier punten aan de voet van elk oor).
static func fields() -> Dictionary:
	if not _f.is_empty():
		return _f
	var t: Dictionary = load(Cat.DIR + "topo.res").get_meta("d")
	var ref: PackedVector3Array = load(Cat.DIR + "face_" + Cat.FACES[0]["id"] + ".res").get_meta("d")["pos"]
	var n: int = ref.size()
	var hs: Dictionary = t["surf"][0]
	var hn: int = hs["n"]
	var uv: PackedVector2Array = hs["uv"].duplicate()
	var weld := PackedInt32Array()
	weld.resize(hn)
	var seen := {}
	for i in hn:
		var k := Vector3i((ref[i] * 50000.0).round())
		# het eiland van de mondholte heeft een eigen plek in de UV: neem bij de lasnaad de plek op de lippen
		var isle := uv[i].y < 0.13 and absf(uv[i].x - 0.5) > 0.385
		if not seen.has(k):
			seen[k] = i
		elif not isle and uv[seen[k]].y < 0.13 and absf(uv[seen[k]].x - 0.5) > 0.385:
			weld[seen[k]] = i
			seen[k] = i
		weld[i] = seen[k]
	var fade := _islands(uv, hs["index"], weld, ref)
	for i in hn:
		weld[i] = weld[weld[i]]
	var sets := {}
	var wl := []
	for k in KEYS:
		wl.append([PackedInt32Array(), PackedFloat32Array()])
		sets[k] = wl.back()
	var orb := PackedFloat32Array()
	orb.resize(n)
	var wide := PackedFloat32Array()
	wide.resize(n)
	wide.fill(1.0)
	var side := [[PackedInt32Array(), PackedFloat32Array()], [PackedInt32Array(), PackedFloat32Array()]]
	for i in hn:
		var a := absf(uv[i].x - 0.5)
		var v := uv[i].y
		var fd := fade[i]
		if fd < 0.0:                             # binnenrand van de oogleden: hoort bij de bol
			orb[i] = 1.0
		else:
			orb[i] = orbit(a, v)
			var w := _weights(a, v)
			for k in w.size():
				var x: float = w[k] * fd
				if absf(x) > 0.002:
					wl[k][0].append(i)
					wl[k][1].append(x)
			wide[i] = 1.0 - smoothstep(0.7, 0.82, v)
		if orb[i] > 0.0:
			var e := 1 if ref[i].x < 0.0 else 0
			side[e][0].append(i)
			side[e][1].append(orb[i])
	for s in t["surf"].slice(1):
		for j in s["n"]:
			var i: int = s["base"] + j
			if s["name"] == "teeth":
				sets["mouth_width"][0].append(i)
				sets["mouth_width"][1].append(0.4)
				continue
			var e := 1 if ref[i].x < 0.0 else 0
			orb[i] = 1.0
			side[e][0].append(i)
			side[e][1].append(1.0)
	# voet van het oor: hier draait het groter en kleiner worden om
	var foot := []
	for e in [1.0, -1.0]:
		var l := PackedInt32Array()
		for q in [Vector2(0.318, 0.47), Vector2(0.318, 0.43), Vector2(0.405, 0.43), Vector2(0.4, 0.49)]:
			var want := Vector2(0.5 + e * q.x, q.y)
			var b := 0
			for i in hn:
				if uv[i].distance_squared_to(want) < uv[b].distance_squared_to(want):
					b = i
			l.append(b)
		foot.append(l)
	_f = {"sets": sets, "orb": orb, "wide": wide, "orbit": side, "weld": weld, "ear": foot, "hn": hn, "index": hs["index"]}
	return _f

## De mondholte (twee eilandjes in de hoeken van de UV) krijgt de plek op de huid van de lip waar hij aan vastzit, aflopend naar
## binnen. Geeft per punt hoeveel het meedoet: 1 = gewone huid, -1 = binnenrand van een ooglid.
static func _islands(uv: PackedVector2Array, ix: PackedInt32Array, weld: PackedInt32Array, ref: PackedVector3Array) -> PackedFloat32Array:
	var n := uv.size()
	var fade := PackedFloat32Array()
	fade.resize(n)
	fade.fill(1.0)
	var isle := PackedByteArray()
	isle.resize(n)
	for i in n:
		var a := absf(uv[i].x - 0.5)
		if a > 0.455 and uv[i].y > 0.08 and uv[i].y < 0.13 and absf(ref[i].y - 0.058) < 0.03 and ref[i].z > 0.07:
			fade[i] = -1.0
		elif a > 0.385 and uv[i].y < 0.08 and ref[i].z > 0.0 and ref[i].y < 0.03:
			isle[i] = 1
	var dist := {}
	var todo: Array = []
	for i in n:
		if isle[i] == 1 and isle[weld[i]] == 0:
			uv[i] = uv[weld[i]]
			dist[i] = 0.0
			todo.append(i)
	var near := {}
	for q in range(0, ix.size(), 3):
		if isle[ix[q]] == 1:
			for j in 3:
				for p in [1, 2]:
					near.get_or_add(ix[q + j], []).append(ix[q + (j + p) % 3])
	while not todo.is_empty():
		var i: int = todo.pop_front()
		for k in near.get(i, []):
			var d: float = dist[i] + ref[i].distance_to(ref[k])
			if not dist.has(k) or d < dist[k] - 0.00001:
				dist[k] = d
				uv[k] = uv[i]
				todo.append(k)
	for i in n:
		if isle[i] == 1:
			fade[i] = 1.0 - smoothstep(0.0, 0.018, dist.get(i, 1.0))
	return fade

## Verschuift het gemengde hoofd `m` (CreatorHead.blend: pos, nrm, eyes) naar de schuiven van `f`. "pos0" blijft de plek zonder
## schuiven (voor de overgang naar de hals). Geeft wat deltas() nodig heeft, of [].
static func apply(m: Dictionary, f: Dictionary) -> Array:
	var d := fields()
	var pos: PackedVector3Array = m["pos"].duplicate()
	var nrm: PackedVector3Array = m["nrm"].duplicate()
	m["pos0"] = m["pos"]
	var eyes: Array = m["eyes"].duplicate()
	var xm: float = (eyes[0].x + eyes[1].x) * 0.5
	# 1. breedte van het hele hoofd; de ogen schuiven mee maar blijven rond
	var fw := amount(f, "face_width") * FACE_WIDTH
	if fw != 0.0:
		var orb: PackedFloat32Array = d["orb"]
		var wide: PackedFloat32Array = d["wide"]
		var ex: Array = [eyes[0].x - xm, eyes[1].x - xm]
		for i in pos.size():
			var w := wide[i] * fw
			if w == 0.0:
				continue
			var x := pos[i].x - xm
			var o := orb[i]
			pos[i].x += w * (x if o == 0.0 else lerpf(x, ex[0] if x > 0.0 else ex[1], o))
			if o < 1.0:
				var q := nrm[i]
				q.x /= 1.0 + w * (1.0 - o)
				nrm[i] = q.normalized()
		for e in 2:
			eyes[e].x += fw * ex[e]
	# 2. plaatselijke vormen, allemaal gerekend vanaf dezelfde stand
	var base := pos.duplicate()
	var touched := PackedByteArray()
	touched.resize(pos.size())
	var lin := _eyes(f, d, base, pos, eyes, touched)
	var c := {}
	for k in Cat.SHAPE_KEYS:
		c[k] = amount(f, k)
	if c["brow_height"] != 0.0:              # over het voorhoofd: langs de huid, niet er vanaf
		_slide(d["sets"]["brow_height"], base, nrm, pos, touched, Vector3.UP * (BROW_UP if c["brow_height"] > 0.0 else BROW_DOWN) * c["brow_height"])
	if c["nose_width"] != 0.0:
		_widen(d["sets"]["nose_width"], base, pos, touched, xm, NOSE_WIDTH * c["nose_width"], 0.0)
	if c["nose_length"] != 0.0:
		_move(d["sets"]["nose_length"], pos, touched, Vector3(0.0, -NOSE_LENGTH, NOSE_LENGTH * 0.2) * c["nose_length"])
	if c["nose_bridge"] != 0.0:
		_move(d["sets"]["nose_bridge"], pos, touched, Vector3(0.0, 0.0, NOSE_BRIDGE) * c["nose_bridge"])
	if c["mouth_width"] != 0.0:              # langs de ronding van de tanden: breder is ook iets naar achteren
		_widen(d["sets"]["mouth_width"], base, pos, touched, xm, MOUTH_WIDTH * c["mouth_width"], 1.0 / 0.052)
	if c["lip_full"] != 0.0:
		var q: float = c["lip_full"] * (1.0 if c["lip_full"] > 0.0 else 0.75)
		_move(d["sets"]["lip_up"], pos, touched, Vector3(0.0, LIP_OUT * q, 0.0))
		_move(d["sets"]["lip_fwd"], pos, touched, Vector3(0.0, 0.0, LIP_FORWARD * q))
	if c["jaw_width"] != 0.0:
		_widen(d["sets"]["jaw_width"], base, pos, touched, xm, (JAW_WIDER if c["jaw_width"] > 0.0 else JAW_NARROWER) * c["jaw_width"], 0.0)
	if c["chin_length"] != 0.0:
		_move(d["sets"]["chin_length"], pos, touched, Vector3(0.0, -CHIN, CHIN * 0.15) * c["chin_length"])
	if c["cheek"] != 0.0:                    # voller: appelwang en onderwang; smaller: ingevallen onder het jukbeen
		var q: float = c["cheek"]
		_puff(d["sets"]["cheek_high"], nrm, pos, touched, q * (0.0026 if q > 0.0 else 0.0004))
		_puff(d["sets"]["cheek_low"], nrm, pos, touched, q * (0.0052 if q > 0.0 else 0.0048))
	if c["ear_size"] != 0.0:
		var s: Array = d["sets"]["ear_size"]
		var foot := [Vector3.ZERO, Vector3.ZERO]
		for e in 2:
			for i in d["ear"][e]:
				foot[e] += base[i] * 0.25
		var ix: PackedInt32Array = s[0]
		var w: PackedFloat32Array = s[1]
		for j in ix.size():
			var i := ix[j]
			pos[i] += (base[i] - foot[0 if base[i].x > xm else 1]) * (w[j] * EAR * c["ear_size"])
			touched[i] = 1
	_normals(d, base, pos, nrm, touched)
	m["pos"] = pos
	m["nrm"] = nrm
	m["eyes"] = eyes
	return lin

static func _eyes(f: Dictionary, d: Dictionary, base: PackedVector3Array, pos: PackedVector3Array, eyes: Array, touched: PackedByteArray) -> Array:
	var size := 1.0 + EYE_SIZE * amount(f, "eye_size")
	var space := EYE_SPACE * amount(f, "eye_space")
	var tilt := EYE_TILT * amount(f, "eye_tilt")
	if size == 1.0 and space == 0.0 and tilt == 0.0:
		return []
	var out := []
	for e in 2:
		var sg := 1.0 if e == 0 else -1.0
		var b := Basis(Vector3(0, 0, 1), tilt * sg).scaled(Vector3.ONE * size)
		var lin := Basis(b.x - Vector3(1, 0, 0), b.y - Vector3(0, 1, 0), b.z - Vector3(0, 0, 1))
		var at: Vector3 = eyes[e]
		var by := Vector3(space * sg, 0.0, 0.0)
		var ix: PackedInt32Array = d["orbit"][e][0]
		var w: PackedFloat32Array = d["orbit"][e][1]
		for j in ix.size():
			var i := ix[j]
			pos[i] += (lin * (base[i] - at) + by) * w[j]
			touched[i] = 1
		eyes[e] = at + by
		out.append([ix, w, lin])
	return out

## De uitslag van een uitdrukking rond de ogen meedraaien en -schalen.
static func deltas(nm: String, dv: PackedVector3Array, lin: Array) -> void:
	if not (nm.begins_with("Eye") or nm.begins_with("Brow") or nm.begins_with("Cheek")):
		return
	for e in lin.size():
		if nm.ends_with(["Right", "Left"][e]):
			continue
		var ix: PackedInt32Array = lin[e][0]
		var w: PackedFloat32Array = lin[e][1]
		var b: Basis = lin[e][2]
		for j in ix.size():
			var i := ix[j]
			var v := dv[i]
			if v != Vector3.ZERO:
				dv[i] = v + (b * v) * w[j]

static func _move(s: Array, pos: PackedVector3Array, touched: PackedByteArray, by: Vector3) -> void:
	var ix: PackedInt32Array = s[0]
	var w: PackedFloat32Array = s[1]
	for j in ix.size():
		pos[ix[j]] += by * w[j]
		touched[ix[j]] = 1

static func _slide(s: Array, base: PackedVector3Array, nrm: PackedVector3Array, pos: PackedVector3Array, touched: PackedByteArray, by: Vector3) -> void:
	var ix: PackedInt32Array = s[0]
	var w: PackedFloat32Array = s[1]
	for j in ix.size():
		var i := ix[j]
		pos[i] += (by - nrm[i] * (by.dot(nrm[i]) * 0.8)) * w[j]
		touched[i] = 1

static func _puff(s: Array, nrm: PackedVector3Array, pos: PackedVector3Array, touched: PackedByteArray, by: float) -> void:
	var ix: PackedInt32Array = s[0]
	var w: PackedFloat32Array = s[1]
	for j in ix.size():
		var i := ix[j]
		pos[i] += nrm[i] * (by * w[j])
		touched[i] = 1

static func _widen(s: Array, base: PackedVector3Array, pos: PackedVector3Array, touched: PackedByteArray, xm: float, by: float, curve: float) -> void:
	var ix: PackedInt32Array = s[0]
	var w: PackedFloat32Array = s[1]
	for j in ix.size():
		var i := ix[j]
		var x := base[i].x - xm
		var dx := x * by * w[j]
		pos[i] += Vector3(dx, 0.0, -x * dx * curve)
		touched[i] = 1

## Normalen: het verschil tussen de vlakken voor en na, opgeteld bij de normaal uit de data (die details en lasnaden bevat).
static func _normals(d: Dictionary, a: PackedVector3Array, b: PackedVector3Array, nrm: PackedVector3Array, touched: PackedByteArray) -> void:
	var ix: PackedInt32Array = d["index"]
	var weld: PackedInt32Array = d["weld"]
	var n: int = d["hn"]
	var g0 := PackedVector3Array()
	g0.resize(n)
	var g1 := g0.duplicate()
	for q in range(0, ix.size(), 3):
		var i := ix[q]
		var j := ix[q + 1]
		var k := ix[q + 2]
		if touched[i] + touched[j] + touched[k] == 0:
			continue
		var o := a[i]
		var c0 := (a[k] - o).cross(a[j] - o)
		o = b[i]
		var c1 := (b[k] - o).cross(b[j] - o)
		i = weld[i]
		j = weld[j]
		k = weld[k]
		g0[i] += c0
		g0[j] += c0
		g0[k] += c0
		g1[i] += c1
		g1[j] += c1
		g1[k] += c1
	for i in n:
		var w := weld[i]
		var x := g1[w]
		if x != g0[w] and x != Vector3.ZERO:
			nrm[i] = (nrm[i] + x.normalized() - g0[w].normalized()).normalized()
