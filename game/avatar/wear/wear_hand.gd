extends RefCounted
## Horloge, armband, ring en handschoenen. Pols en vinger komen uit WearFit; met een lange mouw schuift alles tot net onder de
## rand van de mouw, zodat het eruit piept zoals in het echt.

const Geo = preload("wear_geo.gd")
const MeshKit = preload("../mesh_kit.gd")
const MhBuilder = preload("../metahuman_avatar_builder.gd")

const DIAMOND := Color(0.95, 0.97, 1.0)
const EMERALD := Color(0.01, 0.42, 0.2)

## Plek op de pols voor iets van `width` breed: [y in het polsstelsel, gewichten]. `out`: zoveel komt er onder een mouw uit.
static func _place(fit, s: String, width: float, out: float, most := 0.028) -> Array:
	var a: Dictionary = fit.arm(s)
	var y := -0.020
	if a["edge"] > -0.045:
		y = clampf(float(a["edge"]) - width * 0.5 + out, -0.024, most)
	var b: Array = fit.arm_skin(s).bind_at(0.0, y)
	return [y, b if not b.is_empty() else fit.bone_bind("Bip01 %s Hand" % s)]

## Lus om de pols op hoogte y: [punten, naar buiten, langs de arm] in polsruimte. `gap`: speling; `round`: 1 = cirkel.
static func _loop(fit, s: String, y: float, gap: float, n := 40, round := 0.0) -> Array:
	var f = fit.arm_skin(s)
	var sk: float = fit.arm(s)["skin"]
	var r := PackedFloat32Array()
	for k in n:
		var h := -1.0
		for dy in [-0.006, -0.003, 0.0, 0.003, 0.006]:
			h = maxf(h, f.at(TAU * k / n, y + dy))
		r.append(clampf(h if h > 0.0 else (r[k - 1] if k > 0 else sk), sk * 0.78, sk * 1.8))
	for q in 3:
		var r2 := r.duplicate()
		for k in n:
			r2[k] = maxf((r[k] * 2.0 + r[(k + 1) % n] + r[posmod(k - 1, n)]) * 0.25, r[k] - 0.0004)
		r = r2
	var top := 0.0
	for x in r:
		top = maxf(top, x)
	var pts := PackedVector3Array()
	for k in n:
		pts.append(Vector3(sin(TAU * k / n), 0, cos(TAU * k / n)) * (lerpf(r[k], top, round) + gap) + Vector3(0, y, 0))
	var ns := PackedVector3Array()
	var bs := PackedVector3Array()
	for k in n:
		var t := (pts[(k + 1) % n] - pts[posmod(k - 1, n)]).normalized()
		var o := t.cross(Vector3.UP).normalized()
		ns.append(o if o.dot(pts[k] - Vector3(0, y, 0)) > 0.0 else -o)
		bs.append(Vector3.UP)
	return [pts, ns, bs]

## Gewichten rond de pols: een soepele band volgt de huid eronder, ook als de hand ver doorbuigt. Geeft {at: Callable(punt) ->
## gewicht, mean: gemiddelde over de hele pols, voor iets stijfs}.
static func _round(fit, s: String, y: float, spare: Array) -> Dictionary:
	var f = fit.arm_skin(s)
	var n := 24
	var l: Array = []
	for k in n:
		var b: Array = f.bind_at(TAU * k / n, y)
		l.append(b if not b.is_empty() else spare)
	var soft: Array = []
	for k in n:                           # over de buren uitgesmeerd: geen knikken tussen twee driehoeken
		soft.append(_blend([l[k], l[k], l[(k + 1) % n], l[posmod(k - 1, n)], l[(k + 2) % n], l[posmod(k - 2, n)]]))
	return {"mean": _blend(l), "at": func(p: Vector3) -> Array: return soft[posmod(roundi(atan2(p.x, p.z) / TAU * n), n)]}

static func _blend(l: Array) -> Array:
	var sum := {}
	for b in l:
		for q in b[0].size():
			if b[1][q] > 0.0:
				sum[b[0][q]] = sum.get(b[0][q], 0.0) + b[1][q]
	var k := sum.keys()
	k.sort_custom(func(a, b): return sum[a] > sum[b])
	var bo := PackedInt32Array([0, 0, 0, 0])
	var we := PackedFloat32Array([0, 0, 0, 0])
	var tot := 0.0
	for q in mini(k.size(), 4):
		bo[q] = k[q]
		we[q] = sum[k[q]]
		tot += we[q]
	for q in 4:
		we[q] /= maxf(tot, 1e-6)
	return [bo, we]

## Rechtshandig stelsel met y = o en z ongeveer = up.
static func _on(o: Vector3, up := Vector3.UP) -> Basis:
	var z := (up - o * up.dot(o)).normalized()
	return Basis(o.cross(z), o, z)

# ------------------------------------------------------------------ horloges

static func watch(geo, fit, look: String, fem: bool, glove := 0.0) -> void:
	var s := "L"
	var r := 0.0165 if fem else 0.0195
	var d := {}
	match look:
		"steel":
			d = {"case": Geo.metal(Geo.SILVER, 0.2), "dial": Color(0.02, 0.05, 0.13), "mark": Geo.metal(Geo.SILVER, 0.15), "strap": "links", "bezel": Geo.metal(Geo.SILVER, 0.12, Geo.ENGRAVED), "h": 0.0095}
		"dress":
			r -= 0.0005
			d = {"case": Geo.metal(Geo.GOLD, 0.16), "dial": Color(0.9, 0.87, 0.79), "mark": Geo.metal(Geo.GOLD, 0.15), "strap": "leather", "bezel": Geo.metal(Geo.GOLD, 0.12), "h": 0.0068}
		"gold":
			d = {"case": Geo.metal(Geo.GOLD, 0.18), "dial": Color(0.01, 0.15, 0.095), "mark": Geo.metal(Geo.GOLD, 0.12), "strap": "links", "bezel": Geo.metal(Geo.GOLD, 0.12), "h": 0.0092, "stones": true}
	if d.is_empty():
		return
	var band := r * (0.98 if d["strap"] == "links" else 0.9)
	var at := _place(fit, s, r * 2.0, r * 1.65)
	var y: float = at[0]
	var bind: Array = at[1]
	var w := _round(fit, s, at[0], bind)
	var skin := func(_q: int, p: Vector3) -> Array: return w["at"].call(p)
	var xf: Transform3D = fit.arm(s)["xf"]
	var lp := _loop(fit, s, y, 0.0016 + glove, 40, 0.25)
	var top: float = lp[0][0].z
	if d["strap"] == "leather":
		geo.add(Geo.sweep(lp[0], lp[1], lp[2], Geo.box_sec(0.0024, band, 0.0008), true), Geo.spec(Color(0.17, 0.075, 0.04), 0.0, 0.4, Geo.LEATHER), skin, xf)
		var bk: Vector3 = lp[0][20] + lp[1][20] * 0.0018      # gesp aan de binnenkant van de pols
		var fr := PackedVector3Array()
		var fn := PackedVector3Array()
		var fb := PackedVector3Array()
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			fr.append(Vector3(c.x * 0.006, c.y * band * 0.56, 0))
			fn.append(Vector3(c.x, c.y, 0).normalized())
			fb.append(Vector3.BACK)
		geo.add(Geo.sweep(fr, fn, fb, Geo.round_sec(0.0008, 0.0008, 6), true), d["case"], w["at"].call(bk), xf * Transform3D(Basis.IDENTITY, bk), {})
	else:
		_links(geo, lp, band, d["case"], w["at"], xf)
	# kast: y van de draaivorm = van de pols af, z = 12 uur
	var h: float = d["h"]
	var face := xf * Transform3D(Basis(Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)), Vector3(0, y, top - 0.0008))
	geo.add(Geo.lathe([[r * 0.80, h * 0.97], [r * 0.83, h], [r * 0.93, h * 0.94], [r * 0.985, h * 0.8]], 36), d["bezel"], bind, face, Geo.lathe([[r * 0.8, h], [r * 0.985, h * 0.8]], 14))
	geo.add(Geo.lathe([[r * 0.985, h * 0.8], [r, h * 0.74], [r, h * 0.3], [r * 0.9, 0.0], [0.0, 0.0]], 36), d["case"], bind, face, Geo.lathe([[r, h * 0.8], [r * 0.92, 0.0]], 14))
	geo.add(Geo.lathe([[0.0, h * 0.9], [r * 0.81, h * 0.9]], 28), Geo.spec(d["dial"], 0.25, 0.1), bind, face, Geo.lathe([[0.0, h * 0.9], [r * 0.81, h * 0.9]], 10))
	var dy := h * 0.9 + 0.00025
	for k in 12:
		var a := TAU * k / 12.0
		var p := Vector3(sin(a), 0, cos(a)) * r * 0.68 + Vector3.UP * dy
		if d.has("stones"):
			geo.add(Geo.faceted(Geo.ball(5, 3)), Geo.gem(DIAMOND), bind, face * Transform3D(Basis.from_scale(Vector3(0.0008, 0.0005, 0.0008)), p), {})
		else:
			_bar(geo, face * Transform3D(Basis(Vector3.UP, a), p), 0.0012 if k % 3 == 0 else 0.0008, r * (0.15 if k % 3 == 0 else 0.1), d["mark"], bind)
	for e in [[305.0, 0.2, 0.46, 0.0011, 0.0002], [60.0, 0.28, 0.66, 0.0008, 0.0004]]:      # tien over tien
		var a := deg_to_rad(e[0])
		_bar(geo, face * Transform3D(Basis(Vector3.UP, a), Vector3(sin(a), 0, cos(a)) * r * float(e[1]) + Vector3.UP * (dy + float(e[4]))), e[3], r * float(e[2]), d["mark"], bind)
	# kroon (3 uur, naar de hand) en aanzetten van de band
	var crown: Array = (d["case"] as Array).duplicate()
	crown[3] = Geo.ENGRAVED
	geo.add(Geo.lathe([[0.0, 0.0034], [0.0021, 0.0032], [0.0024, 0.0026], [0.0024, 0.0]], 12), crown, bind, face * Transform3D(_on(Vector3(1, 0, 0)), Vector3(r * 0.98, h * 0.5, 0)), {})
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var lug: Array = []
			for e in [[0.5, 0.72], [0.34, 1.02], [0.02, 1.17]]:
				lug.append(Vector3(sx * band * 0.52, h * float(e[0]), sz * r * float(e[1])))
			geo.add(MeshKit.tube(lug, [Vector2(0.0016, 0.0022), Vector2(0.0015, 0.002), Vector2(0.0012, 0.0013)], 8), d["case"], bind, face, {})

static func _bar(geo, xf: Transform3D, w: float, l: float, sp: Array, bind) -> void:
	geo.add(Geo.plate(_rect(w, l), 0.0003, 0.0001), sp, bind, xf, {})

static func _rect(w: float, l: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-w, -l) * 0.5, Vector2(w, -l) * 0.5, Vector2(w, l) * 0.5, Vector2(-w, l) * 0.5])

## `count` plekken op gelijke afstand langs een gesloten lus: [plek, naar buiten].
static func _along(lp: Array, step: float, shift := 0.0) -> Array:
	var pts: PackedVector3Array = lp[0]
	var ns: PackedVector3Array = lp[1]
	var n := pts.size()
	var acc := PackedFloat32Array([0.0])
	for k in n:
		acc.append(acc[k] + pts[k].distance_to(pts[(k + 1) % n]))
	var count := maxi(int(round(acc[n] / step)), 3)
	var out: Array = []
	var i := 0
	for q in count:
		var t := (q + shift) * acc[n] / count
		while i < n - 1 and acc[i + 1] < t:
			i += 1
		var u := (t - acc[i]) / maxf(acc[i + 1] - acc[i], 1e-6)
		out.append([pts[i].lerp(pts[(i + 1) % n], u), ns[i].lerp(ns[(i + 1) % n], u).normalized()])
	return out

## Schakelband: drie rijen, de middelste gepolijst.
static func _links(geo, lp: Array, width: float, mat: Array, at: Callable, xf: Transform3D) -> void:
	var brushed: Array = mat.duplicate()
	brushed[2] = minf(float(mat[2]) + 0.14, 0.5)
	for e in [[-0.34, 0.31, 0.0], [0.0, 0.34, 0.5], [0.34, 0.31, 0.0]]:
		var link := Geo.plate(_rect(0.0054, width * float(e[1])), 0.0026, 0.0007)
		for p in _along(lp, 0.0058, e[2]):
			if (p[1] as Vector3).z > 0.92:                # onder de kast
				continue
			geo.add(link, mat if e[2] > 0.0 else brushed, at.call(p[0]), xf * Transform3D(_on(p[1]), p[0] - p[1] * 0.0012 + Vector3.UP * width * float(e[0])), {})
	geo.far(Geo.sweep(lp[0], lp[1], lp[2], Geo.box_sec(0.0026, width * 0.97, 0.0006), true), brushed, func(_q: int, p: Vector3) -> Array: return at.call(p), xf)

# ------------------------------------------------------------------ armbanden

static func bracelet(geo, fit, look: String, glove := 0.0) -> void:
	var s := "R"
	var at := _place(fit, s, 0.008, 0.009, 0.036)
	var y: float = at[0]
	var w := _round(fit, s, y, at[1])
	var skin := func(_q: int, p: Vector3) -> Array: return w["at"].call(p)
	var xf: Transform3D = fit.arm(s)["xf"]
	match look:
		"bangle":                             # stijf en ruim: hangt iets scheef om de pols
			var lp := _loop(fit, s, y, 0.0022 + glove, 44, 0.65)
			var c := Vector3(0, y, 0)
			var tip := Transform3D(Basis.IDENTITY, c) * Transform3D(Basis(Vector3.BACK, 0.07) * Basis(Vector3.RIGHT, 0.09), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -c)
			geo.add(Geo.sweep(lp[0], lp[1], lp[2], Geo.round_sec(0.0019, 0.0034, 10), true), Geo.metal(Geo.GOLD, 0.14), w["mean"], xf * tip)
		"tennis":
			var lp := _loop(fit, s, y, 0.0012 + glove, 44, 0.2)
			geo.add(Geo.sweep(lp[0], lp[1], lp[2], Geo.box_sec(0.0018, 0.0030, 0.0004), true), Geo.metal(Geo.SILVER, 0.16), skin, xf)
			for p in _along(lp, 0.0040):
				geo.add(Geo.cut("small"), Geo.gem(DIAMOND), w["at"].call(p[0]), xf * Transform3D(_on(p[1]).scaled_local(Vector3.ONE * 0.00185), p[0] + p[1] * 0.0011), Geo.faceted(Geo.ball(5, 3)))
		"braid":
			var lp := _loop(fit, s, y, 0.0022 + glove, 96, 0.3)
			var leather := Geo.spec(Color(0.16, 0.085, 0.05), 0.0, 0.42, Geo.LEATHER)
			for q in 3:
				var c := PackedVector3Array()
				for k in 96:
					var t := TAU * k / 96.0 * 13.0 + TAU * q / 3.0
					c.append(lp[0][k] + Vector3.UP * sin(t) * 0.0026 + (lp[1][k] as Vector3) * cos(t * 2.0) * 0.0009)
				var ns := PackedVector3Array()
				var bs := PackedVector3Array()
				for k in 96:
					var d := (c[(k + 1) % 96] - c[posmod(k - 1, 96)]).normalized()
					ns.append(((lp[1][k] as Vector3) - d * d.dot(lp[1][k])).normalized())
					bs.append(d.cross(ns[k]).normalized())
				geo.add(Geo.sweep(c, ns, bs, Geo.round_sec(0.0016, 0.0019, 6), true), leather, skin, xf, {})
			geo.far(Geo.sweep(lp[0], lp[1], lp[2], Geo.round_sec(0.0022, 0.004, 6), true), leather, skin, xf)
			var o: Vector3 = lp[1][4]             # zilveren sluiting bovenop
			var t := o.cross(Vector3.UP)
			var m: Vector3 = lp[0][4]
			geo.add(MeshKit.tube([m - t * 0.005, m - t * 0.0045, m + t * 0.0045, m + t * 0.005], [0.0040, 0.0047, 0.0047, 0.0040], 14), Geo.metal(Geo.SILVER, 0.18), w["at"].call(m), xf)

# ------------------------------------------------------------------ ringen

static func ring(geo, fit, look: String, fem: bool, glove := 0.0) -> void:
	var f: Dictionary = fit.finger("R", 4 if look == "signet" else 3, 0.46)
	var xf: Transform3D = f["xf"]
	var bind: Array = f["b"]
	var r: float = f["r"] + 0.0003 + glove
	var gold := Geo.metal(Geo.GOLD, 0.15)
	var white := Geo.metal(Geo.SILVER, 0.14)
	var on := func(h: float) -> Transform3D:      # y = van de vinger af, z = langs de vinger
		return xf * Transform3D(_on(Vector3.BACK), Vector3(0, 0, r + h))
	match look:
		"band":
			geo.add(Geo.hoop(r, Geo.box_sec(0.0016, 0.0046, 0.0006), 32), gold, bind, xf, Geo.hoop(r, Geo.round_sec(0.0009, 0.0023, 4), 12))
		"signet":
			var pts := PackedVector3Array()
			var ns := PackedVector3Array()
			var bs := PackedVector3Array()
			var sz: Array = []
			for k in 32:
				var a := TAU * k / 32.0
				pts.append(Vector3(sin(a), 0, cos(a)) * r)
				ns.append(Vector3(sin(a), 0, cos(a)))
				bs.append(Vector3.UP)
				sz.append(1.0 + 1.15 * pow(maxf(cos(a), 0.0), 3.0))
			geo.add(Geo.sweep(pts, ns, bs, Geo.box_sec(0.0016, 0.0036, 0.0006), true, sz), gold, bind, xf)
			var o := PackedVector2Array()
			for k in 20:
				var a := TAU * k / 20.0
				o.append(Vector2(signf(sin(a)) * pow(absf(sin(a)), 0.7) * 0.0052, signf(cos(a)) * pow(absf(cos(a)), 0.7) * 0.0060))
			geo.add(Geo.plate(o, 0.0022, 0.0005), gold, bind, on.call(0.0002))
			var inl := PackedVector2Array()
			for p in o:
				inl.append(p * 0.78)
			geo.add(Geo.plate(inl, 0.0004, 0.0001), Geo.spec(Color(0.02, 0.02, 0.025), 0.0, 0.08), bind, on.call(0.0021))
			laurel(geo, on.call(0.0024), 0.0033, gold, bind, 4)
		"solitaire":
			geo.add(Geo.hoop(r, Geo.round_sec(0.0009, 0.0011, 8), 32), white, bind, xf, Geo.hoop(r, Geo.round_sec(0.001, 0.0011, 4), 12))
			stone(geo, on.call(0.0030), "round", 0.0037 if fem else 0.0034, DIAMOND, white, bind, 6)
			geo.add(Geo.lathe([[0.0026, 0.0026], [0.0013, 0.0]], 10), white, bind, on.call(0.0002), {})
		"emerald":
			geo.add(Geo.hoop(r, Geo.round_sec(0.0010, 0.0014, 8), 32), gold, bind, xf, Geo.hoop(r, Geo.round_sec(0.001, 0.0014, 4), 12))
			stone(geo, on.call(0.0030), "step", 0.0055, EMERALD, gold, bind, 4)
			geo.add(Geo.lathe([[0.0034, 0.0020], [0.0016, 0.0]], 10), gold, bind, on.call(0.0002), {})
			for sx in [-1.0, 1.0]:
				geo.add(Geo.cut("small"), Geo.gem(DIAMOND), bind, on.call(0.0014) * Transform3D(Basis(Vector3.BACK, -sx * 0.5).scaled_local(Vector3.ONE * 0.0016), Vector3(sx * 0.0052, -0.0004, 0)), {})

## Geslepen steen in een zetting. `xf`: y = naar buiten, z = lengte van de steen. claws = aantal pootjes (0 = gladde rand).
static func stone(geo, xf: Transform3D, kind: String, r: float, c: Color, setting: Array, bind, claws := 4) -> void:
	geo.add(Geo.cut(kind), Geo.gem(c), bind, xf * Transform3D(Basis.from_scale(Vector3.ONE * r), Vector3.ZERO))
	var rim := PackedVector3Array()
	var ns := PackedVector3Array()
	var bs := PackedVector3Array()
	for p: Vector3 in Geo.girdle(kind):
		rim.append((p * 1.04 + Vector3(0, -0.12, 0)) * r)
		ns.append(p.normalized())
		bs.append(Vector3.UP)
	geo.add(Geo.sweep(rim, ns, bs, Geo.box_sec(r * 0.16, r * (0.3 if claws > 0 else 0.42), r * 0.04), true), setting, bind, xf, {})
	for k in claws:
		var a := TAU * (k + 0.5) / claws
		var d := Vector3(sin(a), 0, cos(a)) * 0.97
		if kind == "step":
			d = Vector3(signf(d.x) * 0.60, 0, signf(d.z) * 0.86)
		geo.add(MeshKit.sphere(Vector3.ZERO, Vector3(0.14, 0.2, 0.14) * r, 6, 4), setting, bind, xf * Transform3D(Basis.IDENTITY, (d + Vector3.UP * 0.12) * r), {})

## Lauriertak: twee bogen met blaadjes, open aan de bovenkant. y = naar buiten, z = omhoog.
static func laurel(geo, xf: Transform3D, r: float, sp: Array, bind, pairs := 7, lo = {}) -> void:
	var leaf := PackedVector2Array()
	for k in 12:
		var t := TAU * k / 12.0
		leaf.append(Vector2(sin(t) * 0.36 * (1.0 - 0.25 * cos(t)), cos(t)))
	var pl := Geo.plate(leaf, 0.35, 0.2)
	var q := r * 2.1 / pairs
	for sx in [-1.0, 1.0]:
		for k in pairs:
			var a: float = lerpf(0.22, 2.55, float(k) / (pairs - 1)) * sx
			var c := Vector3(sin(a), 0, -cos(a)) * r
			var grow := Vector3(cos(a) * sx, 0, sin(a) * sx)      # richting waarin de tak groeit
			for side in [-1.0, 1.0]:
				var dir := grow.rotated(Vector3.UP, side * 0.55)
				var b := Basis(Vector3.UP.cross(dir), Vector3.UP, dir) * Basis(Vector3.RIGHT, -0.22)
				geo.add(pl, sp, bind, xf * Transform3D(b.scaled_local(Vector3(q, q * 0.5, q) * 0.62), c + Vector3.UP.cross(dir) * 0.0 + (dir * 0.45) * q + Vector3.UP * r * 0.03), lo)

# ------------------------------------------------------------------ handschoenen

const GLOVE := 0.0020              # dikte van het leer (review R2-044: ruim boven de huid, ook bij de grovere stand)

static func gloves(geo, fit, look: String) -> void:
	var sp: Array
	match look:
		"black": sp = Geo.spec(Color(0.1, 0.095, 0.097), 0.0, 0.4, Geo.LEATHER)
		"white": sp = Geo.spec(Color(0.88, 0.87, 0.84), 0.0, 0.85, Geo.WEAVE)
		"burgundy": sp = Geo.spec(Color(0.3, 0.05, 0.08), 0.0, 0.48, Geo.LEATHER)
		_: return
	for s in ["L", "R"]:
		_glove(geo, fit, s, sp)

## Een handschoen is de hand zelf, een millimeter dikker: zelfde botgewichten, dus hij volgt elke vinger precies.
static func _glove(geo, fit, s: String, sp: Array) -> void:
	var a: Dictionary = fit.arm(s)
	var xf: Transform3D = a["xf"]
	var edge: float = a["edge"]
	var start := maxf(-0.034, edge - 0.04)
	var mi: MeshInstance3D = fit.skel.get_node("Body")
	var d: Array = fit.surface(mi, 0)
	var pos: PackedVector3Array = d[0]
	var loc: PackedVector3Array = xf.affine_inverse() * pos
	var keep := PackedByteArray()
	keep.resize(pos.size())
	for i in pos.size():
		var p := loc[i]
		if p.y < start:                  # alleen boven de mouwrand: de hele hand (ook vingertoppen en gespreide vingers)
			continue
		keep[i] = 1
	if not fit.mh_body:                   # Rocketbox: de mouw zit in dezelfde mesh
		var skin := PackedByteArray()
		skin.resize(pos.size())
		for i in fit._sleeve(s, xf)[0].idx:
			skin[i] = keep[i]
		keep = skin
	var lods := MhBuilder._lods(mi.mesh, 0)
	var ks := lods.keys()
	ks.sort()
	var hi := _pick(d[1], keep)
	var lo := PackedInt32Array()
	var thick := GLOVE
	for k in ks:                          # MetaHuman-handen zijn erg fijn: begin een stap lager
		var l := _pick(lods[k], keep)
		if hi.size() > 12000 and l.size() > 4500:
			hi = l
			thick = 0.0028             # grover dan de huid eronder: iets meer ruimte (review R2-044)
		elif l.size() > 1800 or lo.is_empty():
			lo = l
	# normalen samen over dubbele punten: geen kieren op de naden van de textuur
	var nrm := {}
	for q in range(0, hi.size(), 3):
		var fn := (pos[hi[q + 2]] - pos[hi[q]]).cross(pos[hi[q + 1]] - pos[hi[q]])
		for c in 3:
			var key := Vector3i((pos[hi[q + c]] * 20000.0).round())
			nrm[key] = nrm.get(key, Vector3.ZERO) + fn
	var map := {}
	var g := {"v": PackedVector3Array(), "n": PackedVector3Array(), "i": PackedInt32Array()}
	var bo: PackedInt32Array = d[2]
	var we: PackedFloat32Array = d[3]
	var binds: Array = []
	for list in [hi, lo]:
		for i in list:
			if map.has(i):
				continue
			var n: Vector3 = nrm.get(Vector3i((pos[i] * 20000.0).round()), Vector3.ZERO)
			n = n.normalized() if n.length_squared() > 1e-20 else (pos[i] - xf.origin).normalized()
			map[i] = g["v"].size()
			g["v"].append(pos[i] + n * (thick * smoothstep(start - 0.001, start + 0.004, loc[i].y) + 0.0002))
			g["n"].append(n)
			binds.append([bo.slice(i * 4, i * 4 + 4), we.slice(i * 4, i * 4 + 4)])
	var g2 := g.duplicate()
	for pair in [[g, hi], [g2, lo]]:
		var o := PackedInt32Array()
		o.resize(pair[1].size())
		for q in o.size():
			o[q] = map[pair[1][q]]
		pair[0]["i"] = o
	geo.add(g, sp, func(q: int, _p: Vector3) -> Array: return binds[q], Transform3D.IDENTITY, g2 if lo.size() > 0 and lo.size() < hi.size() * 0.8 else null)
	if edge < -0.06:               # blote pols: een zichtbare zoom
		var lp := _loop(fit, s, start + 0.0035, 0.0012, 32)
		geo.add(Geo.sweep(lp[0], lp[1], lp[2], Geo.round_sec(0.0012, 0.0022, 6), true), sp, fit.arm_skin(s).bind_at(0.0, start + 0.0035), xf)

static func _pick(ix: PackedInt32Array, keep: PackedByteArray) -> PackedInt32Array:
	var o := PackedInt32Array()
	for q in range(0, ix.size(), 3):
		if keep[ix[q]] and keep[ix[q + 1]] and keep[ix[q + 2]]:
			o.append(ix[q])
			o.append(ix[q + 1])
			o.append(ix[q + 2])
	return o
