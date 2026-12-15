extends RefCounted
## Kettingen en broches. Een ketting ligt op wat er werkelijk onder zit (hals, borst, kraag van een trui) en elke schakel
## krijgt de botgewichten van die plek.

const Geo = preload("wear_geo.gd")
const MeshKit = preload("../mesh_kit.gd")
const OnHand = preload("wear_hand.gd")

## Waar een ketting ligt: {low: laagste plek middenvoor waar de huid nog vrij is, side: hoogte waarop hij naast de hals rust,
## over: true als er een col of sjaal zit en hij dus over de stof hangt}.
static func _neckline(fit) -> Dictionary:
	var skin = fit.neck("skin")
	var cloth = fit.neck("cloth")
	var low := -0.13
	while low < 0.05:                     # de stof die van onderaf middenvoor doorloopt; een losse ketting van het model telt niet
		var c: float = cloth.h[cloth.cell(0.0, low)]
		if low > -0.05 and c < 0.0:
			break
		low += 0.005
	var bare := true
	for y in [-0.055, -0.048, -0.041]:
		bare = bare and cloth.h[cloth.cell(0.0, y)] < 0.0
	if bare:
		low = -0.11
	var over := low > 0.018
	var slim := 1.0                       # dunste stuk hals opzij
	for y in [0.03, 0.04, 0.05, 0.06]:
		var r: float = skin.at(PI * 0.5, y)
		if r > 0.0:
			slim = minf(slim, r)
	slim = clampf(slim, 0.038, 0.062)
	var side := 0.05
	while side > 0.0:
		var r := maxf(skin.at(PI * 0.5, side), cloth.at(PI * 0.5, side) if over else 0.0)
		if r > (0.084 if over else slim * 1.22):
			break
		side -= 0.005
	return {"low": low, "side": side + 0.005, "over": over}

## Legt een ketting tot `drop` onder het halsgewricht, of hoger als de kleding hoger sluit (`room`: wat er nog onder hangt).
## v = vorm van de voorkant (1 = punt, 2 = rond). Geeft {p: punten, n: naar buiten, b: gewichten, len} met `n` gelijke
## stappen; het eerste punt is middenvoor. Onder een kraag of revers loopt hij gewoon door, over de huid.
static func drape(fit, drop: float, room: float, v: float, lift: float, n: int) -> Dictionary:
	var nl := _neckline(fit)
	var over: bool = nl["over"]
	var f = fit.neck("cloth" if over else "skin")
	var f2 = fit.neck("skin" if over else "cloth")
	var o: Vector3 = fit.neck_origin()
	var m := 96
	var ys := PackedFloat32Array()
	var rs := PackedFloat32Array()
	var front := -drop if over else minf(maxf(-drop, float(nl["low"]) + room + 0.008), float(nl["side"]) - 0.004)
	for k in m:
		var a := TAU * k / m
		var y: float = lerpf(front, nl["side"], pow(absf(sin(a)), v)) if cos(a) > 0.0 else float(nl["side"]) + 0.024 * cos(a) * cos(a)
		ys.append(y)
		var r: float = f.top(a, y, 0.0, 0.003)
		if r < 0.0:
			r = f2.at(a, y) - (0.0 if over else 0.014)
			if not over:
				r = minf(r, 0.066)
		rs.append(r if r > 0.0 else (rs[k - 1] if k > 0 else 0.065))
	for q in 4:                           # een ketting overspant kuiltjes
		var r2 := rs.duplicate()
		for k in m:
			r2[k] = maxf(rs[k], (rs[(k + 1) % m] + rs[posmod(k - 1, m)]) * 0.5)
		rs = r2
	for q in 2:
		var r2 := rs.duplicate()
		for k in m:
			r2[k] = (rs[k] * 2.0 + rs[(k + 1) % m] + rs[posmod(k - 1, m)]) * 0.25
		rs = r2
	var raw := PackedVector3Array()
	var total := 0.0
	for k in m + 1:
		var a := TAU * k / m
		raw.append(o + Vector3(sin(a) * (rs[k % m] + lift), ys[k % m], cos(a) * (rs[k % m] + lift)))
		if k > 0:
			total += raw[k].distance_to(raw[k - 1])
	var p := PackedVector3Array()
	var nn := PackedVector3Array()
	var b: Array = []
	var run := 0.0
	var i := 0
	for k in n:
		var want := total * k / n
		while i < m - 1 and run + raw[i].distance_to(raw[i + 1]) < want:
			run += raw[i].distance_to(raw[i + 1])
			i += 1
		var q := raw[i].lerp(raw[i + 1], (want - run) / maxf(raw[i].distance_to(raw[i + 1]), 1e-6))
		p.append(q)
		var a := atan2(q.x - o.x, q.z - o.z)
		var y := q.y - o.y
		# normaal van het vlak eronder
		var e := 0.12
		var out := Vector3(sin(a), 0, cos(a))
		var du: Vector3 = Vector3(sin(a + e), 0, cos(a + e)) * f.at(a + e, y) - Vector3(sin(a - e), 0, cos(a - e)) * f.at(a - e, y)
		var dv: Vector3 = out * (f.at(a, y + 0.008) - f.at(a, y - 0.008)) + Vector3(0, 0.016, 0)
		var w := dv.cross(du).normalized()
		if w.dot(out + Vector3(0, 0.3, 0)) < 0.0:
			w = -w
		nn.append(w.lerp((out + Vector3(0, 0.2, 0)).normalized(), 0.35).normalized())
		var bb: Array = f.bind_at(a, y)
		if bb.is_empty():
			bb = f2.bind_at(a, y)
		b.append(bb if not bb.is_empty() else fit.bone_bind("Bip01 Neck"))
	return {"p": p, "n": nn, "b": b, "len": total}

## Rocketbox-personages met overhemd en das, en onze eigen kleding met een overhemd: daar hangt een ketting onder de stof en
## is er niets te zien.
const CLOSED := ["bm01", "bm02", "bm03", "bm05"]
const SHIRTS := ["shirt"]
const OPEN_SHIRT := ["m_linen"]      # overhemd, maar met de kraag ver open

static func neck_free(fit, body_id: String) -> bool:
	var o: MeshInstance3D = fit.skel.get_node_or_null("Outfit")
	if o == null:
		return not body_id in CLOSED
	for s in o.mesh.get_surface_count():
		if fit.surf_name(o, s) in SHIRTS and not body_id in OPEN_SHIRT:
			return false
	return true

static func necklace(geo, fit, look: String) -> void:
	var gold := Geo.metal(Geo.GOLD, 0.18)
	match look:
		"pearls":
			var n := int(round(drape(fit, 0.034, 0.004, 1.7, 0.0036, 1)["len"] / 0.0079))
			var d := drape(fit, 0.034, 0.004, 1.7, 0.0036, n)
			for k in n:
				var r := lerpf(0.0036, 0.0043, 0.5 + 0.5 * cos(TAU * k / n))
				geo.add(Geo.ball(9, 6), Geo.spec(Color(0.93, 0.89, 0.83), 0.1, 0.2, Geo.PEARL), d["b"][k], Transform3D(Basis.from_scale(Vector3.ONE * r), d["p"][k]), Geo.ball(6, 4))
		"gold_chain":
			var d := drape(fit, 0.05, 0.024, 1.15, 0.0014, 200)
			_rope(geo, d, 0.0013, gold)
			var x := _hang(d)
			var coin := x * Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.0135))
			geo.add(Geo.lathe([[0.0, 0.0017], [0.0088, 0.0017], [0.0092, 0.0021], [0.0101, 0.0021], [0.0105, 0.0016], [0.0105, 0.0]], 32), gold, d["b"][0], coin, Geo.lathe([[0.0, 0.002], [0.0105, 0.002], [0.0105, 0.0]], 12))
			OnHand.laurel(geo, coin * Transform3D(Basis.IDENTITY, Vector3(0, 0.0016, 0)), 0.0056, Geo.metal(Geo.GOLD, 0.12), d["b"][0], 6)
			geo.add(Geo.hoop(0.0021, Geo.round_sec(0.0005, 0.0005, 5), 12), gold, d["b"][0], x * Transform3D(Basis(Vector3.BACK, PI * 0.5), Vector3(0, 0.0008, -0.0018)), {})
		"curb":
			var n := int(round(drape(fit, 0.045, 0.004, 1.5, 0.0018, 1)["len"] / 0.0062))
			var d := drape(fit, 0.045, 0.004, 1.5, 0.0018, n)
			var link := Geo.hoop(1.0, Geo.round_sec(0.3, 0.34, 4), 9)
			var bs := PackedVector3Array()
			for k in n:
				var t := _dir(d, k)
				var up := _up(d, k, t)
				bs.append(t.cross(up))
				var b := Basis(t, up, t.cross(up)) * Basis(Vector3.RIGHT, 0.5)      # alle schakels dezelfde kant op gedraaid
				geo.add(link, Geo.metal(Geo.GOLD, 0.15), d["b"][k], Transform3D(b.scaled_local(Vector3(0.0041, 0.0032, 0.0031)), d["p"][k]), {})
			geo.far(Geo.sweep(d["p"], d["n"], bs, Geo.round_sec(0.0014, 0.0032, 4), true), Geo.metal(Geo.GOLD, 0.25), _bands(d, 4))
		"emerald_pendant":
			var d := drape(fit, 0.045, 0.026, 1.1, 0.0011, 180)
			_rope(geo, d, 0.0009, gold)
			var x := _hang(d) * Transform3D(Basis.IDENTITY, Vector3(0, 0.0034, -0.0135))
			OnHand.stone(geo, x, "step", 0.0088, OnHand.EMERALD, gold, d["b"][0], 4)
			for k in 18:
				var a := TAU * k / 18.0
				geo.add(Geo.cut("small"), Geo.gem(OnHand.DIAMOND), d["b"][0], x * Transform3D(Basis.from_scale(Vector3.ONE * 0.0014), Vector3(sin(a) * 0.0083, -0.0006, cos(a) * 0.0108)), {})
			var o := PackedVector2Array()
			for k in 20:
				o.append(Vector2(sin(TAU * k / 20.0) * 0.0098, cos(TAU * k / 20.0) * 0.0122))
			geo.add(Geo.plate(o, 0.0012, 0.0004), gold, d["b"][0], x * Transform3D(Basis.IDENTITY, Vector3(0, -0.0026, 0)))
		"riviere":
			var n := int(round(drape(fit, 0.036, 0.02, 1.6, 0.0016, 1)["len"] / 0.0066))
			var d := drape(fit, 0.036, 0.02, 1.6, 0.0016, n)
			var white := Geo.metal(Geo.SILVER, 0.14)
			for k in n:
				var t := _dir(d, k)
				var up := _up(d, k, t)
				var x := Transform3D(Basis(t, up, t.cross(up)), d["p"][k])
				var r := lerpf(0.0023, 0.0039, pow(0.5 + 0.5 * cos(TAU * k / n), 1.4))
				geo.add(Geo.cut("small"), Geo.gem(OnHand.DIAMOND), d["b"][k], x * Transform3D(Basis.from_scale(Vector3.ONE * r), Vector3(0, r * 0.5, 0)), Geo.faceted(Geo.ball(6, 3)))
				geo.add(Geo.lathe([[r * 1.06, r * 0.52], [r * 1.12, r * 0.4], [r * 0.7, -r * 0.2]], 8), white, d["b"][k], x, {})
			OnHand.stone(geo, _hang(d) * Transform3D(Basis.IDENTITY, Vector3(0, 0.0036, -0.0135)), "pear", 0.0056, OnHand.DIAMOND, white, d["b"][0], 0)

static func _dir(d: Dictionary, k: int) -> Vector3:
	var p: PackedVector3Array = d["p"]
	return (p[(k + 1) % p.size()] - p[posmod(k - 1, p.size())]).normalized()

static func _up(d: Dictionary, k: int, t: Vector3) -> Vector3:
	var u: Vector3 = d["n"][k]
	return (u - t * t.dot(u)).normalized()

## Stelsel voor een hanger middenvoor: y = van de borst af, z = omhoog.
static func _hang(d: Dictionary) -> Transform3D:
	var o: Vector3 = d["n"][0]
	o.x = 0.0
	return Transform3D(OnHand._on(o.normalized()), d["p"][0])

static func _bands(d: Dictionary, per: int) -> Callable:
	var b: Array = d["b"]
	return func(q: int, _p: Vector3) -> Array: return b[(q / per) % b.size()]

## Gedraaide schakelketting: een gegolfde doorsnede die om de lengteas draait.
static func _rope(geo, d: Dictionary, r: float, sp: Array) -> void:
	var p: PackedVector3Array = d["p"]
	var n := p.size()
	var rows: Array = []
	var ref: Array = []
	var bs := PackedVector3Array()
	for k in n + 1:
		var i := k % n
		var t := _dir(d, i)
		var u := _up(d, i, t)
		var w := t.cross(u)
		var tw := TAU * k * 28.0 / n
		var row := PackedVector3Array()
		for c in 6:
			var a := TAU * c / 6.0 + tw
			row.append(p[i] + (u * cos(a) + w * sin(a)) * r * (1.25 if c % 2 == 0 else 0.72))
		rows.append(row)
		ref.append(p[i])
		if k < n:
			bs.append(w)
	geo.near(MeshKit.grid(rows, ref), sp, _bands(d, 6))
	geo.far(Geo.sweep(p, d["n"], bs, Geo.round_sec(r, r, 3), true), sp, _bands(d, 3))

# ------------------------------------------------------------------ broches

## Links op de borst (revers), plat op de stof. Geeft false als daar geen stof zit.
static func brooch(geo, fit, look: String) -> bool:
	var f = fit.chest()
	var best := Vector2.INF
	# eigen lichaam: mee met de schouderbreedte, want de revers schuift dan ook op
	var out: float = clampf(fit.rest("Bip01 L UpperArm").origin.x * 0.5, 0.072, 0.102) if fit.mh_body else 0.078
	for y in 24:                          # zoek een plek met stof rondom, van sleutelbeen naar beneden
		for x in [out, out - 0.008, out + 0.008, out - 0.016]:
			var c := Vector2(x, -0.085 - y * 0.005)
			var ok := true
			for e in [Vector2(0.012, 0), Vector2(-0.012, 0), Vector2(0, 0.012), Vector2(0, -0.012), Vector2.ZERO]:
				ok = ok and f.h[f.cell(c.x + e.x, c.y + e.y)] > -1.0
			if ok:
				best = c
				break
		if best != Vector2.INF:
			break
	if best == Vector2.INF:
		return false
	var e := 0.012
	var gx: float = (f.at(best.x + e, best.y) - f.at(best.x - e, best.y)) / (2.0 * e)
	var gy: float = (f.at(best.x, best.y + e) - f.at(best.x, best.y - e)) / (2.0 * e)
	var n := Vector3(-gx, -gy, 1.0).normalized()
	var z: float = (f.top(best.x, best.y, 0.008, 0.008) + f.at(best.x, best.y)) * 0.5
	var b: Array = f.bind_at(best.x, best.y)
	if b.is_empty():
		b = fit.bone_bind("Bip01 Spine2")
	var xf := Transform3D(OnHand._on(n), fit.chest_origin() + Vector3(best.x, best.y, z) + n * 0.0008)
	var gold := Geo.metal(Geo.GOLD, 0.16)
	var white := Geo.metal(Geo.SILVER, 0.14)
	match look:
		"laurel":
			OnHand.laurel(geo, xf, 0.0125, gold, b, 9, null)
			OnHand.stone(geo, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.0012, -0.0125)), "round", 0.0030, OnHand.EMERALD, gold, b, 4)
		"spade":
			var o := _spade(0.0115)
			geo.add(Geo.plate(o, 0.0022, 0.0006), gold, b, xf)
			geo.add(Geo.plate(Geometry2D.offset_polygon(o, -0.0011)[0], 0.0004, 0.0002), Geo.spec(Color(0.02, 0.02, 0.026), 0.0, 0.06), b, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.0020, 0)))
		"star":
			for k in 16:
				var a := TAU * k / 16.0
				var big := k % 4 == 0
				var l := 0.0165 if big else (0.0125 if k % 2 == 0 else 0.0095)
				var w := 0.0019 if k % 2 == 0 else 0.0013
				var turn := Basis(Vector3.UP, a)
				geo.add(Geo.plate(PackedVector2Array([Vector2(-w, 0.003), Vector2(w, 0.003), Vector2(w * 0.25, l), Vector2(-w * 0.25, l)]), 0.0016, 0.0005), white, b, xf * Transform3D(turn, Vector3(0, 0.0002 * (k % 2), 0)))
				for q in (3 if big else (2 if k % 2 == 0 else 0)):
					geo.add(Geo.cut("small"), Geo.gem(OnHand.DIAMOND), b, xf * Transform3D(turn * Basis.from_scale(Vector3.ONE * (0.0014 - q * 0.0002)), turn * Vector3(0, 0.0019, 0.0058 + q * 0.0032)), {})
			OnHand.stone(geo, xf * Transform3D(Basis.IDENTITY, Vector3(0, 0.0030, 0)), "round", 0.0046, Color(0.02, 0.08, 0.5), white, b, 6)
	return true

## Schoppen als omtrek, ongeveer 2 x s hoog.
static func _spade(s: float) -> PackedVector2Array:
	var half: Array = []
	for k in 13:                          # van de punt naar de onderkant van de bolling
		var t := k / 12.0
		var a := t * PI * 0.94
		half.append(Vector2(sin(a) * (0.30 + 0.62 * smoothstep(0.0, 0.62, t)) * 0.98, cos(a * 0.98) * 0.72 + 0.28 * (1.0 - t)))
	half.append_array([Vector2(0.10, -0.60), Vector2(0.14, -0.84), Vector2(0.36, -1.0)])
	var o := PackedVector2Array()
	for p: Vector2 in half:
		o.append(p * s)
	for k in range(half.size() - 1, 0, -1):
		o.append(Vector2(-half[k].x, half[k].y) * s)
	return o
