extends RefCounted
## WearGeo: bouwt alle accessoires van een personage als een enkele geskinde mesh met hooguit twee oppervlakken: "wear" (alles
## wat dicht is) en "lens" (glas). Kleur, metaal, ruwheid en soort stof zitten per punt in de mesh, dus goud, leer, vilt en
## edelstenen delen een materiaal: hooguit twee extra tekenopdrachten per speler, hoeveel hij ook draagt.
##
## Een stuk is {v, n, i, uv?} (zie MeshKit). Elk stuk krijgt botgewichten: een vaste binding (stijf stuk) of per punt
## (handschoen). Voor op afstand geef je een eenvoudiger stuk mee (`lo`); {} = op afstand weg.

const MeshKit = preload("../mesh_kit.gd")

## Soort oppervlak voor wear.gdshader.
enum {PLAIN, LEATHER, FELT, STRAW, GEM, PEARL, WEAVE, RIBBON, TORTOISE, BRUSHED, ENGRAVED}

## Afstand waarop de eenvoudige versie genoeg is: die is tot op zoveel meter (m) gelijk aan de volle.
const LOD_ERROR := 0.0016

# ------------------------------------------------------------------ materialen per punt

const GOLD := Color(1.0, 0.76, 0.39)
const ROSE_GOLD := Color(0.96, 0.65, 0.52)
const SILVER := Color(0.86, 0.87, 0.88)
const STEEL := Color(0.62, 0.64, 0.66)
const BRASS := Color(0.86, 0.66, 0.34)
const BLACK_METAL := Color(0.09, 0.09, 0.1)

static func spec(c: Color, metal := 0.0, rough := 0.5, kind := PLAIN, param := 0.0) -> Array:
	return [c.srgb_to_linear() if kind != GEM else c, metal, rough, kind, param]

static func metal(c: Color, rough := 0.22, kind := PLAIN) -> Array:
	return spec(c, 1.0, rough, kind)

static func gem(c: Color, bright := 1.0) -> Array:
	return spec(c.srgb_to_linear(), 0.9, 0.06, GEM, bright)

# ------------------------------------------------------------------ verzamelen

class Part:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var uv := PackedVector2Array()
	var m := PackedFloat32Array()      # CUSTOM0: metaal, ruwheid, soort, parameter
	var o := PackedFloat32Array()      # CUSTOM1: plek in het stuk (m), voor patronen die niet schuiven
	var bo := PackedInt32Array()
	var we := PackedFloat32Array()
	var hi := PackedInt32Array()
	var lo := PackedInt32Array()

var parts := {"wear": Part.new(), "lens": Part.new()}

## Voegt stuk `g` toe. `bind`: [botten, gewichten] voor het hele stuk, of Callable(punt-index, plek) -> zo'n paar.
## `lo`: null = ook op afstand dit stuk, {} = op afstand weg, anders het eenvoudige stuk.
func add(g: Dictionary, sp: Array, bind, xf := Transform3D.IDENTITY, lo = null, surf := "wear") -> void:
	var p: Part = parts[surf]
	if lo == null:
		_put(p, g, sp, bind, xf, true, true)
	else:
		_put(p, g, sp, bind, xf, true, false)
		if not (lo as Dictionary).is_empty():
			_put(p, lo, sp, bind, xf, false, true)

## Alleen van dichtbij, of alleen op afstand.
func near(g: Dictionary, sp: Array, bind, xf := Transform3D.IDENTITY) -> void:
	_put(parts["wear"], g, sp, bind, xf, true, false)

func far(g: Dictionary, sp: Array, bind, xf := Transform3D.IDENTITY) -> void:
	_put(parts["wear"], g, sp, bind, xf, false, true)

func _put(p: Part, g: Dictionary, sp: Array, bind, xf: Transform3D, hi: bool, lo: bool) -> void:
	var gv: PackedVector3Array = g["v"]
	var k := gv.size()
	if k == 0:
		return
	var base := p.v.size()
	p.v.append_array(xf * gv)
	var nb := xf.basis.inverse().transposed()
	for q in g["n"]:
		p.n.append((nb * q).normalized())
	var cols = g.get("c", PackedColorArray())
	if cols.size() == k:
		p.c.append_array(cols)
	else:
		var cc := PackedColorArray()
		cc.resize(k)
		cc.fill(sp[0])
		p.c.append_array(cc)
	if g.get("uv", PackedVector2Array()).size() == k:
		p.uv.append_array(g["uv"])
	else:
		p.uv.resize(base + k)
	var one := PackedFloat32Array([sp[1], sp[2], float(sp[3]), sp[4]])
	var big := xf.basis.get_scale().abs()
	for q in k:
		p.m.append_array(one)
		p.o.append(gv[q].x * big.x)
		p.o.append(gv[q].y * big.y)
		p.o.append(gv[q].z * big.z)
	if bind is Callable:
		for q in k:
			var b: Array = bind.call(q, gv[q])
			p.bo.append_array(b[0])
			p.we.append_array(b[1])
	else:
		for q in k:
			p.bo.append_array(bind[0])
			p.we.append_array(bind[1])
	var ix: PackedInt32Array = g["i"]
	var out := PackedInt32Array()
	out.resize(ix.size())
	var flip := xf.basis.determinant() < 0.0
	for q in range(0, ix.size(), 3):
		out[q] = base + ix[q]
		out[q + 1] = base + ix[q + (2 if flip else 1)]
		out[q + 2] = base + ix[q + (1 if flip else 2)]
	if hi:
		p.hi.append_array(out)
	if lo:
		p.lo.append_array(out)

## Zet een ander verzameld stuk erachter.
func join(other) -> void:
	for s in parts:
		var p: Part = parts[s]
		var q: Part = other.parts[s]
		var base := p.v.size()
		p.v.append_array(q.v)
		p.n.append_array(q.n)
		p.c.append_array(q.c)
		p.uv.append_array(q.uv)
		p.m.append_array(q.m)
		p.o.append_array(q.o)
		p.bo.append_array(q.bo)
		p.we.append_array(q.we)
		for pair in [[p.hi, q.hi], [p.lo, q.lo]]:
			if base == 0:
				pair[0].append_array(pair[1])
				continue
			for i in pair[1]:
				pair[0].append(base + i)

func is_empty() -> bool:
	return parts["wear"].hi.is_empty() and parts["lens"].hi.is_empty()

func commit(skinned := true) -> ArrayMesh:
	var am := ArrayMesh.new()
	for s in parts:
		var p: Part = parts[s]
		if p.hi.is_empty():
			continue
		var a := []
		a.resize(Mesh.ARRAY_MAX)
		a[Mesh.ARRAY_VERTEX] = p.v
		a[Mesh.ARRAY_NORMAL] = p.n
		a[Mesh.ARRAY_COLOR] = p.c
		a[Mesh.ARRAY_TEX_UV] = p.uv
		a[Mesh.ARRAY_CUSTOM0] = p.m
		a[Mesh.ARRAY_CUSTOM1] = p.o
		if skinned:
			a[Mesh.ARRAY_BONES] = p.bo
			a[Mesh.ARRAY_WEIGHTS] = p.we
		a[Mesh.ARRAY_INDEX] = p.hi
		var lods := {}
		if p.lo.size() >= 3 and p.lo.size() < p.hi.size() * 0.9:
			lods[LOD_ERROR] = p.lo
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, [], lods,
			(Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGB_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT))
		am.surface_set_name(am.get_surface_count() - 1, s)
	return am

func triangles() -> int:
	return (parts["wear"].hi.size() + parts["lens"].hi.size()) / 3

# ------------------------------------------------------------------ vormen

## Trekt doorsnede `sec` (punten in het vlak n-b) langs `pts`. `ns`/`bs`: richtingen per punt. `size`: schaal per punt (of []).
static func sweep(pts: PackedVector3Array, ns: PackedVector3Array, bs: PackedVector3Array, sec: PackedVector2Array, closed := false, size: Array = [], caps := true) -> Dictionary:
	var rows: Array = []
	var ref: Array = []
	var n := pts.size()
	var total := n + 1 if closed else n
	if caps and not closed:
		rows.append(PackedVector3Array([pts[0]]))
		ref.append(pts[1])
	for q in total:
		var i := q % n
		var s: float = size[i] if not size.is_empty() else 1.0
		var r := PackedVector3Array()
		for e in sec:
			r.append(pts[i] + (ns[i] * e.x + bs[i] * e.y) * s)
		rows.append(r)
		ref.append(pts[i])
	if caps and not closed:
		rows.append(PackedVector3Array([pts[n - 1]]))
		ref.append(pts[n - 2])
	var g := MeshKit.grid(rows, ref)
	if closed:                        # naad: zelfde normaal aan beide kanten
		var k := sec.size()
		var e: PackedVector3Array = g["n"]
		for c in k:
			var m := (e[c] + e[n * k + c]).normalized()
			e[c] = m
			e[n * k + c] = m
		g["n"] = e
	var uv := PackedVector2Array()
	var per := 0.0
	for c in sec.size():
		per += sec[c].distance_to(sec[(c + 1) % sec.size()])
	var along := 0.0
	for q in rows.size():
		if q > 0 and rows[q].size() > 1 and rows[q - 1].size() > 1:
			along += ref[q].distance_to(ref[q - 1])
		for c in rows[q].size():
			uv.append(Vector2(along, per * c / maxf(rows[q].size(), 1.0)))
	g["uv"] = uv
	return g

## Afgeronde rechthoek als doorsnede: w x h, afronding r; per hoek twee punten (geeft strakke vlakken met een fijne afschuining).
static func box_sec(w: float, h: float, r: float) -> PackedVector2Array:
	var a := w * 0.5
	var b := h * 0.5
	return PackedVector2Array([Vector2(a, -b + r), Vector2(a, b - r), Vector2(a - r, b), Vector2(-a + r, b), Vector2(-a, b - r), Vector2(-a, -b + r),
		Vector2(-a + r, -b), Vector2(a - r, -b)])

static func round_sec(rx: float, ry: float, n := 8) -> PackedVector2Array:
	var o := PackedVector2Array()
	for k in n:
		o.append(Vector2(cos(TAU * k / n) * rx, sin(TAU * k / n) * ry))
	return o

## Vlakke kopie: elke driehoek zijn eigen normaal (slijpfacetten).
static func faceted(g: Dictionary) -> Dictionary:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	var i: PackedInt32Array = g["i"]
	for q in range(0, i.size(), 3):
		var a: Vector3 = g["v"][i[q]]
		var b: Vector3 = g["v"][i[q + 1]]
		var c: Vector3 = g["v"][i[q + 2]]
		var m := (c - a).cross(b - a)
		if m.length_squared() < 1e-20:
			continue
		m = m.normalized()
		for p in [a, b, c]:
			ix.append(v.size())
			v.append(p)
			n.append(m)
	return {"v": v, "n": n, "i": ix}

static var _cuts := {}
const STEP := [Vector2(0.45, 1), Vector2(0.72, 0.68), Vector2(0.72, -0.68), Vector2(0.45, -1), Vector2(-0.45, -1), Vector2(-0.72, -0.68), Vector2(-0.72, 0.68), Vector2(-0.45, 1)]

## Omtrek van een steen op zijn breedst (straal 1, y = 0).
static func girdle(kind: String, half := false) -> PackedVector3Array:
	var o := PackedVector3Array()
	if kind == "step":
		for e in STEP:
			o.append(Vector3(e.x, 0, e.y))
		return o
	var seg: int = {"round": 12, "small": 6, "pear": 14}[kind]
	for k in seg:
		var a := TAU * (k + (0.5 if half else 0.0)) / seg
		var p := Vector3(sin(a), 0, cos(a))
		if kind == "pear" and p.z > 0.0:      # druppel: punt naar +z
			p = Vector3(p.x * (1.0 - 0.42 * pow(p.z, 1.5)), 0, p.z * 1.75)
		o.append(p)
	return o

## Geslepen steen, straal 1, rond y: "round" (briljant), "small" (briljant met weinig facetten), "step" (smaragdslijp, langer in z),
## "pear" (druppel, punt naar +z).
static func cut(kind: String) -> Dictionary:
	if _cuts.has(kind):
		return _cuts[kind]
	var prof: Array = {"round": [[0.40, 0.56], [0.26, 0.82], [0.05, 1.0], [-0.05, 1.0], [-0.5, 0.5]], "small": [[0.36, 0.58], [0.0, 1.0]],
		"pear": [[0.36, 0.56], [0.22, 0.82], [0.04, 1.0], [-0.05, 1.0], [-0.4, 0.5]], "step": [[0.34, 0.60], [0.22, 0.82], [0.07, 1.0], [-0.05, 1.0], [-0.3, 0.66]]}[kind]
	var rows: Array = [PackedVector3Array([Vector3(0, prof[0][0], 0)])]
	var ref: Array = [Vector3.ZERO]
	for j in prof.size():
		var r := PackedVector3Array()
		for p in girdle(kind, j % 2 == 1 and kind in ["round", "small"]):
			r.append(p * float(prof[j][1]) + Vector3(0, prof[j][0], 0))
		rows.append(r)
		ref.append(Vector3.ZERO)
	rows.append(PackedVector3Array([Vector3(0, -0.72 if kind != "step" else -0.5, 0)]))
	ref.append(Vector3.ZERO)
	_cuts[kind] = faceted(MeshKit.grid(rows, ref))
	return _cuts[kind]

static var _cache := {}

static func ball(seg := 10, rings := 7) -> Dictionary:
	var k := "ball%d,%d" % [seg, rings]
	if not _cache.has(k):
		_cache[k] = MeshKit.sphere(Vector3.ZERO, Vector3.ONE, seg, rings)
	return _cache[k]

## Draaivorm rond y uit [straal, hoogte]; opeenvolgende dubbele punten geven een scherpe rand.
static func lathe(prof: Array, seg := 24) -> Dictionary:
	var rows: Array = []
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var ix := PackedInt32Array()
	for j in prof.size() - 1:          # elk stuk van het profiel zijn eigen ringen: strakke randen, vloeiend als de hoek klein is
		var p := Vector2(prof[j][0], prof[j][1])
		var q := Vector2(prof[j + 1][0], prof[j + 1][1])
		if p.distance_to(q) < 1e-6:
			continue
		var m := Vector2(p.y - q.y, q.x - p.x).normalized()      # profiel van boven naar beneden, buitenkant rechts
		var m0 := m
		var m1 := m
		if j > 0:
			var o := Vector2(prof[j - 1][0], prof[j - 1][1])
			var b := Vector2(o.y - p.y, p.x - o.x).normalized()
			if o.distance_to(p) > 1e-6 and b.dot(m) > 0.8:
				m0 = (m + b).normalized()
		if j + 2 < prof.size():
			var o := Vector2(prof[j + 2][0], prof[j + 2][1])
			var b := Vector2(q.y - o.y, o.x - q.x).normalized()
			if o.distance_to(q) > 1e-6 and b.dot(m) > 0.8:
				m1 = (m + b).normalized()
		var base := v.size()
		for k in seg + 1:
			var d := Vector3(sin(TAU * k / seg), 0, cos(TAU * k / seg))
			v.append(d * p.x + Vector3.UP * p.y)
			v.append(d * q.x + Vector3.UP * q.y)
			n.append(d * m0.x + Vector3.UP * m0.y)
			n.append(d * m1.x + Vector3.UP * m1.y)
			uv.append(Vector2(TAU * k / seg * maxf(p.x, q.x), p.y))
			uv.append(Vector2(TAU * k / seg * maxf(p.x, q.x), q.y))
		for k in seg:
			var a := base + k * 2
			if p.x > 1e-6:
				ix.append_array([a, a + 2, a + 1])
			if q.x > 1e-6:
				ix.append_array([a + 1, a + 2, a + 3])
	rows.clear()
	var g := {"v": v, "n": n, "i": ix, "uv": uv}
	# winding controleren aan de hand van de normalen
	var s := 0.0
	for q in range(0, mini(ix.size(), 600), 3):
		s += (v[ix[q + 2]] - v[ix[q]]).cross(v[ix[q + 1]] - v[ix[q]]).normalized().dot(n[ix[q]])
	if s < 0.0:
		for q in range(0, ix.size(), 3):
			var t := ix[q + 1]
			ix[q + 1] = ix[q + 2]
			ix[q + 2] = t
		g["i"] = ix
	return g

## Ring (torus) rond y met straal r en doorsnede sec (x = naar buiten, y = omhoog).
static func hoop(r: float, sec: PackedVector2Array, seg := 32) -> Dictionary:
	var pts := PackedVector3Array()
	var ns := PackedVector3Array()
	var bs := PackedVector3Array()
	for k in seg:
		var d := Vector3(sin(TAU * k / seg), 0, cos(TAU * k / seg))
		pts.append(d * r)
		ns.append(d)
		bs.append(Vector3.UP)
	return sweep(pts, ns, bs, sec, true)

## Platte plaat met dikte uit een gesloten omtrek (xz-vlak, tegen de klok in), met afgeschuinde rand; bovenkant op y = t.
static func plate(outline: PackedVector2Array, t: float, bevel: float) -> Dictionary:
	var tri := Geometry2D.triangulate_polygon(outline)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var ix := PackedInt32Array()
	var k := outline.size()
	var nrm := PackedVector2Array()
	for i in k:
		var d := (outline[(i + 1) % k] - outline[posmod(i - 1, k)]).normalized()
		nrm.append(Vector2(d.y, -d.x))
	if Geometry2D.is_polygon_clockwise(outline):
		for i in k:
			nrm[i] = -nrm[i]
	for i in k:
		var p := outline[i] - nrm[i] * bevel
		v.append(Vector3(p.x, t, p.y))
		n.append(Vector3.UP)
	for q in range(0, tri.size(), 3):
		ix.append_array([tri[q], tri[q + 1], tri[q + 2]])
	for i in k:
		for r in [[-bevel, t], [0.0, t - bevel], [0.0, 0.0]]:
			var p := outline[i] + nrm[i] * float(r[0])
			v.append(Vector3(p.x, r[1], p.y))
			var up := 0.75 if r[1] > t - bevel * 0.5 else (0.45 if r[1] > 0.0 else 0.0)
			n.append(Vector3(nrm[i].x, up, nrm[i].y).normalized())
	for i in k:
		var a := k + i * 3
		var b := k + ((i + 1) % k) * 3
		for r in 2:
			ix.append_array([a + r, b + r, a + r + 1, b + r, b + r + 1, a + r + 1])
	for q in range(0, ix.size(), 3):      # voorkant volgt de normaal
		if (v[ix[q + 2]] - v[ix[q]]).cross(v[ix[q + 1]] - v[ix[q]]).dot(n[ix[q]] + n[ix[q + 1]] + n[ix[q + 2]]) < 0.0:
			var s := ix[q + 1]
			ix[q + 1] = ix[q + 2]
			ix[q + 2] = s
	return {"v": v, "n": n, "i": ix}
