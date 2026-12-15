extends RefCounted
## WearFit: meet aan het uiteindelijke hoofd en lichaam waar accessoires horen te zitten (neusbrug, slapen, oren, schedel,
## hals, borst, polsen, vingers). Niets staat vast per personage: alles komt uit de meshes in hun rusthouding, dus ook de
## schuiven van de creator tellen mee.
##
## Alles rekent in de rustruimte van het skelet: y omhoog, +z vooruit, +x = links van het personage. Dat is bij Rocketbox en
## MetaHuman gelijk. Een meting is een Field: de meshes van bovenaf "gefotografeerd" op een raster, plat (hoogte boven een vlak)
## of rond een as (straal per hoek). Een Field weet ook welke driehoek er ligt, zodat een accessoire dezelfde
## botgewichten krijgt als de huid of stof eronder en er dus nooit overheen glijdt.

enum {SKIN, CLOTH, HAIR}

class Field:
	var na := 0
	var nb := 0
	var a0 := 0.0
	var b0 := 0.0
	var da := 1.0
	var db := 1.0
	var wrap := false
	var h := PackedFloat32Array()      # NONE = leeg
	var tri := PackedInt32Array()      # begin in Src.idx
	var src = null
	const NONE := -1e9

	func cell(a: float, b: float) -> int:
		var i := int(floorf((a - a0) / da))
		var j := int(floorf((b - b0) / db))
		i = posmod(i, na) if wrap else clampi(i, 0, na - 1)
		return clampi(j, 0, nb - 1) * na + i

	## Hoogte (of straal) op deze plek, vloeiend tussen de cellen; NONE als er niets ligt.
	func at(a: float, b: float) -> float:
		var fa := (a - a0) / da - 0.5
		var fb := clampf((b - b0) / db - 0.5, 0.0, nb - 1.001)
		if not wrap:
			fa = clampf(fa, 0.0, na - 1.001)
		var i := int(floorf(fa))
		var j := int(fb)
		var u := fa - i
		var v := fb - j
		var s := 0.0
		var w := 0.0
		for k in 4:
			var ii := i + (k & 1)
			ii = posmod(ii, na) if wrap else mini(ii, na - 1)
			var x := h[mini(j + (k >> 1), nb - 1) * na + ii]
			if x > NONE * 0.5:
				var q := (u if k & 1 else 1.0 - u) * (v if k >> 1 else 1.0 - v) + 1e-5
				s += x * q
				w += q
		return s / w if w > 0.0 else NONE

	## Hoogste waarde binnen een blokje rond deze plek.
	func top(a: float, b: float, ra: float, rb: float) -> float:
		var m := NONE
		var ja := int(ceilf(ra / da))
		var jb := int(ceilf(rb / db))
		for x in range(-ja, ja + 1):
			for y in range(-jb, jb + 1):
				m = maxf(m, at(a + x * da, b + y * db))
		return m

	func bind_at(a: float, b: float) -> Array:
		var t := tri[cell(a, b)]
		return src.bind_of(t) if t >= 0 else []

	## Gaten vullen met de buren.
	func fill(times: int) -> void:
		for q in times:
			var h2 := h.duplicate()
			var changed := false
			for k in h.size():
				if h[k] > NONE * 0.5:
					continue
				var i := k % na
				var s := 0.0
				var n := 0
				for o in [k - 1 if i > 0 else (k + na - 1 if wrap else -1), k + 1 if i < na - 1 else (k - na + 1 if wrap else -1), k - na, k + na]:
					if o >= 0 and o < h.size() and h[o] > NONE * 0.5:
						s += h[o]
						n += 1
						tri[k] = tri[o]
				if n > 0:
					h2[k] = s / n
					changed = true
			h = h2
			if not changed:
				break

## Verzamelde driehoeken van een of meer oppervlakken, in rusthouding.
class Src:
	var pos := PackedVector3Array()
	var idx := PackedInt32Array()
	var bones := PackedInt32Array()      # 4 per punt
	var weights := PackedFloat32Array()

	func add(p: PackedVector3Array, ix: PackedInt32Array, bo: PackedInt32Array, we: PackedFloat32Array) -> void:
		var base := pos.size()
		pos.append_array(p)
		bones.append_array(bo)
		weights.append_array(we)
		if base == 0:
			idx = ix.duplicate()           # pakketten zijn verwijzingen
			return
		var at := idx.size()
		idx.resize(at + ix.size())
		for i in ix.size():
			idx[at + i] = ix[i] + base

	## Botgewichten in het midden van driehoek t: [4 botten, 4 gewichten].
	func bind_of(t: int) -> Array:
		var w := {}
		for c in 3:
			var v := idx[t + c]
			for j in 4:
				var x := weights[v * 4 + j]
				if x > 0.0:
					w[bones[v * 4 + j]] = w.get(bones[v * 4 + j], 0.0) + x
		return pack_bind(w)

	static func pack_bind(w: Dictionary) -> Array:
		var ks: Array = w.keys()
		ks.sort_custom(func(a, b): return w[a] > w[b])
		var bo := PackedInt32Array([0, 0, 0, 0])
		var we := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
		var s := 0.0
		for j in mini(4, ks.size()):
			bo[j] = ks[j]
			we[j] = w[ks[j]]
			s += we[j]
		for j in 4:
			we[j] /= maxf(s, 1e-6)
		return [bo, we]

static func pack_bind(w: Dictionary) -> Array:
	return Src.pack_bind(w)

var rig
var skel: Skeleton3D
var rests: Array = []              # rustplek van elk bot (skeletruimte)
var head: MeshInstance3D
var eye := Vector3.ZERO            # midden tussen de ogen
var eye_half := 0.032              # halve oogafstand
var mh_body := false               # eigen MetaHuman-lichaam (kleding is een aparte mesh)
var _srcs := {}
var _memo := {}

func _init(p_rig) -> void:
	rig = p_rig
	skel = rig.skel
	for b in skel.get_bone_count():
		var p := skel.get_bone_parent(b)
		rests.append((rests[p] as Transform3D) * skel.get_bone_rest(b) if p >= 0 else skel.get_bone_rest(b))
	head = rig.face
	mh_body = skel.get_node_or_null("Outfit") != null
	var l: Vector3 = rest("Bip01 LEye").origin
	var r: Vector3 = rest("Bip01 REye").origin
	eye = (l + r) * 0.5
	eye_half = absf(l.x - r.x) * 0.5

## Bot op Rocketbox-naam (de rig vertaalt voor MetaHuman); -1 als het er niet is.
func bone(n: String) -> int:
	return rig._bi(n)

func rest(n: String) -> Transform3D:
	var b := bone(n)
	return rests[b] if b >= 0 else Transform3D.IDENTITY

func bone_bind(n: String) -> Array:
	return pack_bind({maxi(bone(n), 0): 1.0})

# ------------------------------------------------------------------ meshes

## Oppervlak s van mi in rusthouding: [punten, index, botten (4 per punt), gewichten].
func surface(mi: MeshInstance3D, s: int) -> Array:
	var a := mi.mesh.surface_get_arrays(s)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var bo = a[Mesh.ARRAY_BONES]
	var we = a[Mesh.ARRAY_WEIGHTS]
	if bo == null or mi.skin == null:      # haar op een BoneAttachment
		var xf := mi.transform
		var par := mi.get_parent()
		if par is BoneAttachment3D:
			xf = (rests[skel.find_bone(par.bone_name)] as Transform3D) * par_xf(par) * xf
		var b := PackedInt32Array()
		b.resize(v.size() * 4)
		b.fill(0)
		var w := PackedFloat32Array()
		w.resize(v.size() * 4)
		return [xf * v, a[Mesh.ARRAY_INDEX], b, w]
	var nb: int = bo.size() / maxi(v.size(), 1)
	var mats: Array = []
	var ids: Array = []
	var plain := true
	for i in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(i))
		var b := skel.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(i)
		ids.append(b)
		var m: Transform3D = (rests[b] as Transform3D) * mi.skin.get_bind_pose(i)
		mats.append(m)
		plain = plain and b == i and m.is_equal_approx(Transform3D.IDENTITY)
	if plain and nb == 4:
		return [v, a[Mesh.ARRAY_INDEX], bo, we]
	var out := PackedVector3Array()
	out.resize(v.size())
	var b4 := PackedInt32Array()
	b4.resize(v.size() * 4)
	var w4 := PackedFloat32Array()
	w4.resize(v.size() * 4)
	for k in v.size():
		var p := Vector3.ZERO
		var lo := 0
		var sum := 0.0
		for j in nb:
			var w: float = we[k * nb + j]
			if w <= 0.0:
				continue
			p += ((mats[bo[k * nb + j]] as Transform3D) * v[k]) * w
			var at := lo
			if lo < 4:
				lo += 1
			else:                           # kleding met acht botten per punt: de vier zwaarste houden
				at = 0
				for q in range(1, 4):
					if w4[k * 4 + q] < w4[k * 4 + at]:
						at = q
				if w4[k * 4 + at] >= w:
					continue
				sum -= w4[k * 4 + at]
			b4[k * 4 + at] = ids[bo[k * nb + j]]
			w4[k * 4 + at] = w
			sum += w
		if sum > 0.0:                       # samen weer 1, anders zakt een sieraad naar de oorsprong
			for q in 4:
				w4[k * 4 + q] /= sum
		out[k] = p
	return [out, a[Mesh.ARRAY_INDEX], b4, w4]

static func par_xf(_p: Node) -> Transform3D:
	return Transform3D.IDENTITY      # een BoneAttachment zit precies op zijn bot

## "head" = gezicht en schedel, "hair" = kapsel, "body" = huid en kleding samen, "skin"/"cloth" apart (alleen MetaHuman).
func src(kind: String) -> Src:
	if _srcs.has(kind):
		return _srcs[kind]
	var o := Src.new()
	match kind:
		"head":
			for s in head.mesh.get_surface_count():
				if surf_name(head, s) == "head":
					_take(o, head, s)
		"hair":
			for s in head.mesh.get_surface_count():
				if surf_name(head, s) == "hair":
					_take(o, head, s)
			var hm: MeshInstance3D = skel.find_child("Hair", true, false)
			if hm != null and hm.mesh != null:
				for s in hm.mesh.get_surface_count():
					_take(o, hm, s)
		"body", "skin", "cloth":
			for n in ["Body", "Outfit"]:
				var mi: MeshInstance3D = skel.get_node_or_null(n)
				if mi == null or (n == "Body" and kind == "cloth") or (n == "Outfit" and kind == "skin"):
					continue
				for s in mi.mesh.get_surface_count():
					_take(o, mi, s)
	_srcs[kind] = o
	return o

func _take(o: Src, mi: MeshInstance3D, s: int) -> void:
	var a := surface(mi, s)
	o.add(a[0], a[1], a[2], a[3])

static func surf_name(mi: MeshInstance3D, s: int) -> String:
	return (mi.mesh as ArrayMesh).surface_get_name(s) if mi.mesh is ArrayMesh else ""

# ------------------------------------------------------------------ rasteren

## Raster van `list` (Src'en) in het stelsel `t` (lokaal -> skelet). Plat: a = x, b = y, hoogte = z. Rond (`cyl`): a = hoek
## van z naar x, b = y, hoogte = straal. `lim` = hoogste hoogte/straal die meetelt, `low` = laagste.
func field(list: Array, t: Transform3D, a_rng: Vector2, b_rng: Vector2, step: Vector2, cyl := false, lim := 1.0, holes := 2, low := -1.0) -> Field:
	var f := Field.new()
	f.wrap = cyl
	f.a0 = -PI if cyl else a_rng.x
	f.na = maxi(int(round(TAU / step.x)) if cyl else int(ceilf((a_rng.y - a_rng.x) / step.x)), 1)
	f.da = TAU / f.na if cyl else step.x
	f.b0 = b_rng.x
	f.db = step.y
	f.nb = maxi(int(ceilf((b_rng.y - b_rng.x) / step.y)), 1)
	f.h.resize(f.na * f.nb)
	f.h.fill(Field.NONE)
	f.tri.resize(f.na * f.nb)
	f.tri.fill(-1)
	var one: Src = list[0]
	if list.size() > 1:
		one = Src.new()
		for s in list:
			one.add(s.pos, s.idx, s.bones, s.weights)
	f.src = one
	var q: PackedVector3Array = t.affine_inverse() * one.pos
	var ix := one.idx
	var lo := b_rng.x
	var hi := b_rng.y
	for k in range(0, ix.size(), 3):
		var p := q[ix[k]]
		var r := q[ix[k + 1]]
		var s := q[ix[k + 2]]
		if (p.y < lo and r.y < lo and s.y < lo) or (p.y > hi and r.y > hi and s.y > hi):
			continue
		if low > -1.0 and p.z < low:
			continue
		if cyl:
			var c := p.x * p.x + p.z * p.z
			if c > lim * lim:
				continue
			p = Vector3(atan2(p.x, p.z), p.y, sqrt(c))
			r = Vector3(atan2(r.x, r.z), r.y, sqrt(r.x * r.x + r.z * r.z))
			s = Vector3(atan2(s.x, s.z), s.y, sqrt(s.x * s.x + s.z * s.z))
			if r.x - p.x > PI: r.x -= TAU
			elif r.x - p.x < -PI: r.x += TAU
			if s.x - p.x > PI: s.x -= TAU
			elif s.x - p.x < -PI: s.x += TAU
		else:
			if p.z > lim or (p.x < a_rng.x and r.x < a_rng.x and s.x < a_rng.x) or (p.x > a_rng.y and r.x > a_rng.y and s.x > a_rng.y):
				continue
		var i0 := int(ceilf((minf(p.x, minf(r.x, s.x)) - f.a0) / f.da - 0.5))
		var i1 := int(floorf((maxf(p.x, maxf(r.x, s.x)) - f.a0) / f.da - 0.5))
		var j0 := maxi(int(ceilf((minf(p.y, minf(r.y, s.y)) - f.b0) / f.db - 0.5)), 0)
		var j1 := mini(int(floorf((maxf(p.y, maxf(r.y, s.y)) - f.b0) / f.db - 0.5)), f.nb - 1)
		if i1 < i0 or j1 < j0:      # kleiner dan een cel: alleen het midden
			_put(f, (p + r + s) / 3.0, k)
			continue
		if i1 - i0 > f.na:
			continue
		var d := (r.y - s.y) * (p.x - s.x) + (s.x - r.x) * (p.y - s.y)
		if absf(d) < 1e-12:
			continue
		for j in range(j0, j1 + 1):
			var y := f.b0 + (j + 0.5) * f.db
			for i in range(i0, i1 + 1):
				var x := f.a0 + (i + 0.5) * f.da
				var u := ((r.y - s.y) * (x - s.x) + (s.x - r.x) * (y - s.y)) / d
				var v := ((s.y - p.y) * (x - s.x) + (p.x - s.x) * (y - s.y)) / d
				var w := 1.0 - u - v
				if u < -0.001 or v < -0.001 or w < -0.001:
					continue
				var ii := i
				if cyl:
					ii = posmod(i, f.na)
				elif i < 0 or i >= f.na:
					continue
				var z := p.z * u + r.z * v + s.z * w
				var c := j * f.na + ii
				if z > f.h[c] and z <= lim:
					f.h[c] = z
					f.tri[c] = k
	if holes > 0:
		f.fill(holes)
	return f

static func _put(f: Field, p: Vector3, k: int) -> void:
	var j := int(floorf((p.y - f.b0) / f.db))
	var i := int(floorf((p.x - f.a0) / f.da))
	if f.wrap:
		i = posmod(i, f.na)
	if i < 0 or i >= f.na or j < 0 or j >= f.nb:
		return
	if p.z > f.h[j * f.na + i]:
		f.h[j * f.na + i] = p.z
		f.tri[j * f.na + i] = k

# ------------------------------------------------------------------ hoofd (a, b en hoogte t.o.v. het midden tussen de ogen)

## Gezicht van voren: a = x, b = y, hoogte = z.
func front() -> Field:
	if not _memo.has("front"):
		_memo["front"] = field([src("head")], Transform3D(Basis.IDENTITY, eye), Vector2(-0.09, 0.09), Vector2(-0.07, 0.09), Vector2(0.002, 0.002))
	return _memo["front"]

## Hoofd van opzij: a = z (vooruit), b = y, hoogte = afstand tot het midden. sg = 1 links, -1 rechts van het personage.
func side(sg: float) -> Field:
	var k := "side%d" % int(sg)
	if not _memo.has(k):
		_memo[k] = field([src("head")], Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(sg, 0, 0)), eye), Vector2(-0.13, 0.03), Vector2(-0.085, 0.037), Vector2(0.002, 0.002), false, 0.13, 1, 0.03)
	return _memo[k]

## Oor aan kant sg: {ok, lobe: Vector2(z, y) onderkant van de lel, top: Vector2(z, y) bovenkant, front: z waar de schelp begint}.
## ok = false als het oor onder het kapsel zit (dan een gewone plek, voor brilpoten).
func ear(sg: float) -> Dictionary:
	var o := _ear(sg)
	var e := _ear(-sg)
	if o["ok"] and not (e["ok"] and (o["lobe"] as Vector2).distance_to(e["lobe"]) < 0.006):
		return {"ok": false, "lobe": NO_EAR["lobe"], "top": NO_EAR["top"], "front": NO_EAR["front"]}      # een haarlok, geen oor: oren zitten gelijk
	return o

const NO_EAR := {"lobe": Vector2(-0.076, -0.042), "top": Vector2(-0.088, 0.014), "front": -0.072}

func _ear(sg: float) -> Dictionary:
	var k := "ear%d" % int(sg)
	if _memo.has(k):
		return _memo[k]
	var f := side(sg)
	var low := Vector2(0, 1)
	var hits: Array = []
	for j in range(4, f.nb - 2):
		var y := f.b0 + (j + 0.5) * f.db
		if y < -0.072 or y > -0.018:
			continue
		for i in f.na:
			var z := f.a0 + (i + 0.5) * f.da
			if z < -0.092 or z > -0.052:
				continue
			var h0: float = f.h[(j - 2) * f.na + i]
			var h1: float = f.h[j * f.na + i]
			if h0 > 0.0 and h1 - h0 > 0.0035 and h1 > 0.055 and h1 - h0 < 0.03:
				hits.append(Vector2(z, y))
				if y < low.y:
					low = Vector2(z, y)
	var o := {"ok": false, "lobe": Vector2(-0.076, -0.042), "top": Vector2(-0.088, 0.014), "front": -0.072}
	if hits.size() >= 3:
		# de onderste aaneengesloten rand: gemiddelde z van de punten vlak boven het laagste
		var s := 0.0
		var n := 0
		for p: Vector2 in hits:
			if p.y < low.y + 0.0035 and absf(p.x - low.x) < 0.012:
				s += p.x
				n += 1
		if n >= 2:
			o["ok"] = true
			o["lobe"] = Vector2(s / n, low.y)
			var best := Vector2(s / n - 0.014, low.y + 0.056)
			var by := -1.0
			for j in range(2, f.nb - 4):
				var y := f.b0 + (j + 0.5) * f.db
				if y < low.y + 0.04 or y > low.y + 0.075:
					continue
				for i in f.na:
					var z := f.a0 + (i + 0.5) * f.da
					if z < o["lobe"].x - 0.034 or z > o["lobe"].x + 0.004:
						continue
					var h0: float = f.h[j * f.na + i]
					var h1: float = f.h[(j + 2) * f.na + i]
					if h1 > 0.0 and h0 - h1 > 0.0025 and y > by:
						by = y
						best = Vector2(z, y)
			o["top"] = best
			o["front"] = maxf(o["lobe"].x + 0.002, best.x + 0.012)
	_memo[k] = o
	return o

# ------------------------------------------------------------------ schedel en hoed

const RING := 48                   # hoeken rond het hoofd

## Waar de rand van een hoed rust: {xf: stelsel (y = hoogte boven de rand, z = voorhoofd), r: straal per hoek (RING), top: hoogte kruin}.
## Zit er haar in de hoofdmesh zelf (Rocketbox), dan telt dat maar tot een gewone hoofdmaat mee; de hoed drukt de rest plat.
func crown(up := 0.047, tilt := -0.12) -> Dictionary:
	var k := "crown%.3f,%.2f" % [up, tilt]
	if _memo.has(k):
		return _memo[k]
	var brow: float = maxf(front().at(0.0, up), front().at(0.0, up - 0.01))
	var t := Transform3D(Basis(Vector3.RIGHT, tilt), eye + Vector3(0, up, (brow if brow > -0.5 else 0.02) - 0.097))
	var f := field([src("head")], t, Vector2.ZERO, Vector2(-0.012, 0.02), Vector2(TAU / RING, 0.004), true, 0.2, 1)
	var r := PackedFloat32Array()
	for i in RING:
		var a := -PI + TAU * (i + 0.5) / RING
		var base := _oval(a, 0.0775, 0.0985)
		var m := -1.0
		for b in [-0.004, 0.002, 0.010]:
			m = maxf(m, f.at(a, b))
		r.append(clampf(m if m > 0.0 else base, base * 0.93, base * 1.1) + 0.003)
	for q in 3:                         # vilt volgt geen deukjes
		var r2 := r.duplicate()
		for i in RING:
			r2[i] = (r[i] * 2.0 + r[posmod(i - 1, RING)] + r[(i + 1) % RING]) * 0.25
		r = r2
	var top := 0.09
	for p in t.affine_inverse() * src("head").pos:
		if absf(p.x) < 0.05 and absf(p.z) < 0.05:
			top = maxf(top, p.y)
	_memo[k] = {"xf": t, "r": r, "top": top, "f": f}
	return _memo[k]

static func _oval(a: float, w: float, l: float) -> float:
	return w * l / sqrt(pow(l * sin(a), 2.0) + pow(w * cos(a), 2.0))

static func ring_at(r: PackedFloat32Array, a: float) -> float:
	var f := (a + PI) / TAU * RING - 0.5
	var i := int(floorf(f))
	return lerpf(r[posmod(i, RING)], r[posmod(i + 1, RING)], f - i)

# ------------------------------------------------------------------ armen en handen

## Stelsel rond de pols: y = van elleboog naar hand, z = handrug, oorsprong = handbot. s = "L" of "R".
func wrist(s: String) -> Transform3D:
	var b := "Bip01 %s " % s
	var h := rest(b + "Hand").origin
	var y := (h - rest(b + "Forearm").origin).normalized()
	return Transform3D(_basis(y, dorsal(s)), h)

static func _basis(y: Vector3, z: Vector3) -> Basis:
	z = (z - y * z.dot(y)).normalized()
	return Basis(y.cross(z), y, z)

## Richting waarin de handrug wijst.
func dorsal(s: String) -> Vector3:
	var b := "Bip01 %s " % s
	var across := rest(b + "Finger1").origin - rest(b + "Finger4").origin
	var along := rest(b + "Finger2").origin - rest(b + "Hand").origin
	return (across.cross(along) * (1.0 if s == "L" else -1.0)).normalized()

const ARM_STEP := 0.003
## Onderarm tot en met de pols: {xf, edge: waar de mouw ophoudt (y in xf; -0.2 = blote arm), skin: polsstraal, f: veld van de huid}.
func arm(s: String) -> Dictionary:
	var k := "arm" + s
	if _memo.has(k):
		return _memo[k]
	var t := wrist(s)
	var rng := Vector2(-0.12, 0.045)
	var two := _sleeve(s, t)
	var c := field([two[1]], t, Vector2.ZERO, rng, Vector2(TAU / 16.0, ARM_STEP), true, 0.085, 0)
	var edge := -0.2
	for j in c.nb:
		var n := 0
		for i in c.na:
			n += 1 if c.h[j * c.na + i] > 0.0 else 0
		if n >= 8:
			edge = rng.x + (j + 1) * ARM_STEP
	var f := field([two[0]], t, Vector2.ZERO, Vector2(-0.06, 0.045), Vector2(TAU / 32.0, ARM_STEP), true, 0.06, 2)
	var rr := 0.0
	var rn := 0
	for y in ([-0.016, -0.008] if edge < -0.03 else [edge + 0.002, edge + 0.008]):
		for i in 12:
			var x: float = f.at(TAU * i / 12.0, y)
			if x > 0.0:
				rr += x
				rn += 1
	_memo[k] = {"n": [two[0].idx.size() / 3, two[1].idx.size() / 3], "xf": t, "f": f, "edge": edge, "skin": clampf(rr / rn if rn > 0 else 0.027, 0.02, 0.036)}
	return _memo[k]

func arm_skin(s: String) -> Field:
	return arm(s)["f"]

## Huid en mouw rond deze pols, als twee Src'en. Bij MetaHuman zijn dat twee meshes; bij Rocketbox is het een mesh, maar de
## hand heeft daarin een eigen stuk textuur: alles wat binnen de textuur aan de vingers vastzit is huid.
func _sleeve(s: String, t: Transform3D) -> Array:
	if mh_body:
		return [src("skin"), src("cloth")]
	var all := src("body")
	var q := t.affine_inverse() * all.pos
	var tris := PackedInt32Array()
	for k in range(0, all.idx.size(), 3):
		var p := q[all.idx[k]]
		if p.y > -0.18 and p.y < 0.26 and absf(p.x) < 0.14 and absf(p.z) < 0.14:
			tris.append(k)
	var uv: PackedVector2Array = (skel.get_node("Body") as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV]
	var up := {}                          # punt -> ouder (samenvoegen op plek in de textuur)
	var key := func(v: int) -> Vector2i: return Vector2i((uv[v] * 8192.0).round())
	var find := func(a: Vector2i) -> Vector2i:
		while up[a] != a:
			up[a] = up[up[a]]
			a = up[a]
		return a
	var tips := {}
	for k in tris:
		for c in 3:
			var a: Vector2i = key.call(all.idx[k + c])
			if not up.has(a):
				up[a] = a
			if q[all.idx[k + c]].y > 0.075:
				tips[a] = true
		var r: Vector2i = find.call(key.call(all.idx[k]))
		for c in [1, 2]:
			up[find.call(key.call(all.idx[k + c]))] = r
	var out: Array = []
	for m in 2:
		var o := Src.new()
		o.pos = all.pos
		o.bones = all.bones
		o.weights = all.weights
		out.append(o)
	var hand := {}
	for a in tips:
		hand[find.call(a)] = true
	for k in tris:
		var o: Src = out[0 if hand.has(find.call(key.call(all.idx[k]))) else 1]
		for c in 3:
			o.idx.append(all.idx[k + c])
	return out

## Vingerkootje: {xf (y langs de vinger, z = boven), r: straal, b: gewichten}. finger 1..4 (3 = ringvinger), at = plek op het kootje.
func finger(s: String, n: int, at := 0.5) -> Dictionary:
	var k := "finger%s%d" % [s, n]
	if _memo.has(k):
		return _memo[k]
	var nm := "Bip01 %s Finger%d" % [s, n]
	var a := rest(nm).origin
	var b := rest(nm + "1").origin
	var t := Transform3D(_basis((b - a).normalized(), dorsal(s)), a.lerp(b, at))
	var own := {bone(nm): true, bone(nm + "1"): true}
	var all: Src = _sleeve(s, wrist(s))[0]
	var one := Src.new()
	one.pos = all.pos
	one.bones = all.bones
	one.weights = all.weights
	for q in range(0, all.idx.size(), 3):
		var p := all.pos[all.idx[q]]
		if absf(p.x - t.origin.x) > 0.03 or absf(p.y - t.origin.y) > 0.03 or absf(p.z - t.origin.z) > 0.03:
			continue
		var w := 0.0
		for c in 3:
			for j in 4:
				if own.has(all.bones[all.idx[q + c] * 4 + j]):
					w += all.weights[all.idx[q + c] * 4 + j]
		if w > 1.5:
			one.idx.append_array(all.idx.slice(q, q + 3))
	var f := field([one], t, Vector2.ZERO, Vector2(-0.005, 0.005), Vector2(TAU / 16.0, 0.0025), true, 0.02, 2)
	var c := Vector2.ZERO
	var r := 0.0
	var m := 0
	for i in 16:
		var h := f.at(TAU * i / 16.0, 0.0)
		if h > 0.0:
			r += h
			c += Vector2(sin(TAU * i / 16.0), cos(TAU * i / 16.0)) * h
			m += 1
	r = r / m if m > 8 else 0.0088
	if m == 16:                          # kootje ligt zelden precies om het bot: schuif naar het midden
		c = c * 2.0 / m
		t.origin += t.basis * Vector3(c.x, 0, c.y)
		var most := 0.0                   # vingers zijn niet rond: de ring moet over het breedste stuk heen
		for i in 16:
			most = maxf(most, (Vector2(sin(TAU * i / 16.0), cos(TAU * i / 16.0)) * f.at(TAU * i / 16.0, 0.0) - c).length())
		r = lerpf(r, most, 0.7)
	var o := {"xf": t, "r": clampf(r, 0.006, 0.013), "b": bone_bind(nm)}
	_memo[k] = o
	return o

# ------------------------------------------------------------------ hals en borst

func chest_origin() -> Vector3:
	var n := rest("Bip01 Neck").origin
	return Vector3(0, n.y, n.z)

## Midden van de hals: hoeken en stralen van neck() gelden hiervandaan.
func neck_origin() -> Vector3:
	return chest_origin() + Vector3(0, 0, 0.012)

## Hals en borst rondom: hoek 0 = voor, y t.o.v. het halsgewricht. "skin": huid (bij Rocketbox zit de hals met decollete in de
## hoofdmesh), "cloth": kleding.
func neck(kind: String) -> Field:
	var k := "neck" + kind
	if not _memo.has(k):
		var l: Array = [src("head"), src("skin")] if kind == "skin" and mh_body else [src("head" if kind == "skin" else ("cloth" if mh_body else "body"))]
		_memo[k] = field(l, Transform3D(Basis.IDENTITY, neck_origin()), Vector2.ZERO, Vector2(-0.14, 0.075), Vector2(TAU / 64.0, 0.005), true, 0.15, 1)
	return _memo[k]

## Borst van voren: a = x, b = y, hoogte = z, alles t.o.v. het halsgewricht. Alleen kleding als die een eigen mesh heeft.
func chest() -> Field:
	if not _memo.has("chest"):
		_memo["chest"] = field([src("cloth" if mh_body else "body")], Transform3D(Basis.IDENTITY, chest_origin()), Vector2(0.0, 0.16), Vector2(-0.24, 0.0), Vector2(0.004, 0.004), false, 0.4, 0)
	return _memo["chest"]
