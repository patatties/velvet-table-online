extends RefCounted
## Brillen, oorbellen en hoeden. Alles wordt op maat gemaakt uit WearFit: neusbrug, wenkbrauwen, slapen, oren en schedel.

const Geo = preload("wear_geo.gd")
const MeshKit = preload("../mesh_kit.gd")
const OnHand = preload("wear_hand.gd")

# ------------------------------------------------------------------ brillen

## shape: omtrek van het glas; w/h: halve maat (m); rim: breedte van de rand (0 = randloos); deep: dikte naar voren;
## frame: materiaal; lens: [kleur boven, kleur onder] met dekking in alfa; brow: alleen de bovenrand van acetaat (browline);
## bars: aantal bruggen; arm: hoogte van de poot.
static func _glasses(look: String) -> Dictionary:
	var acetate := func(c: Color): return Geo.spec(c, 0.0, 0.16)
	match look:
		"round":
			return {"shape": "round", "w": 0.0225, "h": 0.0215, "rim": 0.0015, "deep": 0.0015, "frame": Geo.metal(Geo.GOLD, 0.2), "lens": [Color(0.1, 0.11, 0.115, 0.06), Color(0.1, 0.11, 0.115, 0.06)], "arm": 0.0014, "pads": true}
		"browline":
			return {"shape": "panto", "w": 0.0245, "h": 0.0185, "rim": 0.0014, "deep": 0.0016, "frame": Geo.metal(Geo.GOLD, 0.2), "brow": acetate.call(Color(0.1, 0.055, 0.04)), "lens": [Color(0.1, 0.11, 0.115, 0.06), Color(0.1, 0.11, 0.115, 0.06)], "arm": 0.005, "pads": true}
		"tortoise":
			return {"shape": "panto", "w": 0.0235, "h": 0.0200, "rim": 0.0040, "deep": 0.0036, "frame": Geo.spec(Color(0.085, 0.04, 0.022), 0.0, 0.14, Geo.TORTOISE), "lens": [Color(0.1, 0.11, 0.115, 0.06), Color(0.1, 0.11, 0.115, 0.06)], "arm": 0.0055}
		"pilot":
			return {"shape": "pilot", "w": 0.0285, "h": 0.0225, "rim": 0.0014, "deep": 0.0015, "frame": Geo.metal(Geo.GOLD, 0.2), "lens": [Color(0.012, 0.015, 0.014, 0.985), Color(0.07, 0.05, 0.028, 0.93)], "arm": 0.0015, "bars": 2, "pads": true}
		"classic":
			return {"shape": "trapeze", "w": 0.0262, "h": 0.0205, "rim": 0.0046, "deep": 0.0042, "frame": acetate.call(Color(0.022, 0.021, 0.022)), "lens": [Color(0.014, 0.016, 0.017, 0.992), Color(0.018, 0.02, 0.021, 0.985)], "arm": 0.0085}
		"cateye":
			return {"shape": "cat", "w": 0.0268, "h": 0.0200, "rim": 0.0044, "deep": 0.0038, "frame": acetate.call(Color(0.2, 0.012, 0.03)), "lens": [Color(0.035, 0.018, 0.02, 0.988), Color(0.06, 0.03, 0.028, 0.94)], "arm": 0.0065}
	return {}

static func _outline(shape: String, w: float, h: float, n := 44) -> PackedVector2Array:
	var o := PackedVector2Array()
	for k in n:
		var t := TAU * k / n
		var c := cos(t)
		var s := sin(t)
		var p := Vector2(c * w, s * h)
		match shape:
			"panto":
				p = Vector2(signf(c) * pow(absf(c), 0.78) * w, signf(s) * pow(absf(s), 0.7 if s > 0.0 else 0.92) * h)
				p.x *= 1.0 + 0.05 * s
			"pilot":
				p = Vector2(signf(c) * pow(absf(c), 0.8) * w, signf(s) * pow(absf(s), 0.72 if s > 0.0 else 0.95) * h * (0.92 if s > 0.0 else 1.16))
				if s < 0.0:
					p.x = p.x * (1.0 - 0.16 * s * s) + 0.0028 * s * s      # druppel: onder smaller en naar buiten
			"trapeze":
				p = Vector2(signf(c) * pow(absf(c), 0.58) * w * (1.0 + 0.09 * s), signf(s) * pow(absf(s), 0.62) * h)
			"cat":
				p = Vector2(signf(c) * pow(absf(c), 0.66) * w * (1.0 + 0.08 * s), signf(s) * pow(absf(s), 0.66 if s > 0.0 else 0.85) * h)
				if c > 0.0 and s > 0.0:
					p += Vector2(0.0035, 0.0075) * pow(c, 1.6) * minf(s * 2.4, 1.0)
		o.append(p)
	return o

## Geeft de afstand glas-oog terug (m), voor de tests.
static func glasses(geo, fit, look: String) -> Dictionary:
	var d := _glasses(look)
	if d.is_empty():
		return {}
	var f = fit.front()
	var w: float = d["w"]
	var rim: float = d["rim"]
	var cx := maxf(fit.eye_half + 0.001, w + rim * 0.5 + 0.0072)
	var pts := _outline(d["shape"], w, d["h"])
	var lift := 0.0005                    # glas een fractie boven het midden van het oog
	var slope := 0.07                     # glas licht voorover: onderkant dichter bij de wang
	var curve := func(x: float, y: float) -> float: return -1.9 * x * x + slope * y
	# zo ver naar voren dat neus, wenkbrauwboog, wimpers en wang vrij blijven
	var need := 0.0245
	var bridge_y := 0.004
	var nose: float = f.top(0.0, bridge_y, 0.004, 0.002)
	need = maxf(need, nose + 0.0004)
	var b := rim * 0.5 + 0.0005
	for sg in [-1.0, 1.0]:
		for k in range(0, pts.size(), 2):
			for q in [1.0, 0.55]:
				var p := pts[k] * float(q)
				var x: float = sg * (cx + p.x + signf(p.x) * b)
				var y: float = p.y + lift + signf(p.y) * b
				var z: float = f.at(x, y)
				if z > -0.1:
					need = maxf(need, z - curve.call(x, y) + 0.0016 + float(d["deep"]) * 0.5)
	var z0 := minf(need, 0.044)
	var at := func(x: float, y: float) -> Vector3: return fit.eye + Vector3(x, y + lift, z0 + curve.call(x, y + lift))
	var bind: Array = fit.bone_bind("Bip01 Head")
	var fr: Array = d["frame"]
	var sec := Geo.box_sec(rim, d["deep"], minf(rim, float(d["deep"])) * 0.3) if rim > 0.002 else Geo.round_sec(rim * 0.5, float(d["deep"]) * 0.5, 6)
	var xo := 0.0
	for p in pts:
		xo = maxf(xo, p.x)
	for sg in [-1.0, 1.0]:
		var c := PackedVector3Array()
		var ns := PackedVector3Array()
		var bs := PackedVector3Array()
		var n := pts.size()
		for k in n:
			var t := (pts[(k + 1) % n] - pts[posmod(k - 1, n)]).normalized()
			var o := Vector2(t.y, -t.x)
			c.append(at.call(sg * (cx + pts[k].x), pts[k].y))
			ns.append(Vector3(sg * o.x, o.y, 0))
			bs.append(Vector3(0, 0, 1))
		geo.add(Geo.sweep(c, ns, bs, sec, true), fr, bind, Transform3D.IDENTITY, null if rim > 0.002 else Geo.sweep(c, ns, bs, Geo.round_sec(rim * 0.6, rim * 0.6, 3), true))
		if d.has("brow"):                 # bovenste helft van de rand van acetaat
			var c2 := PackedVector3Array()
			var n2 := PackedVector3Array()
			var b2 := PackedVector3Array()
			var sz: Array = []
			for k in range(-2, n / 2 + 3):
				var i := posmod(k, n)
				c2.append(c[i] + Vector3(0, 0.0008, 0.0008))
				n2.append(ns[i])
				b2.append(bs[i])
				var e := float(k + 2) / (n / 2 + 4)
				sz.append(0.35 + 0.65 * minf(sin(e * PI) * 2.2, 1.0))
			geo.add(Geo.sweep(c2, n2, b2, Geo.box_sec(0.0052, 0.0042, 0.0012), false, sz), d["brow"], bind)
		_lens(geo, pts, at, sg, cx, d["lens"], bind)
		_arm(geo, fit, d, at, sg, cx + xo, bind)
	# brug
	var inner := 0.0
	var iy := 0.0
	for p in pts:
		if p.x < inner:
			inner = p.x
	iy = float(d["h"]) * (0.28 if d["shape"] != "pilot" else 0.42)
	for q in int(d.get("bars", 1)):
		var y := iy if q == 0 else float(d["h"]) * 0.84
		var xi := 0.0
		for p in pts:                     # rand van het glas op deze hoogte
			if absf(p.y - y) < float(d["h"]) * 0.12:
				xi = minf(xi, p.x)
		var x0 := cx + xi
		var c := PackedVector3Array()
		var ns := PackedVector3Array()
		var bs := PackedVector3Array()
		var arc := 0.0028 if q == 0 else 0.0
		for k in 11:
			var u := k / 5.0 - 1.0
			var p: Vector3 = at.call(u * x0, y + arc * (1.0 - u * u))
			p.z = maxf(p.z + 0.0004 * (1.0 - u * u), fit.eye.z + f.top(u * x0, p.y - fit.eye.y, 0.001, 0.001) + 0.0006 + rim * 0.5)
			c.append(p)
		for k in 11:
			var t := (c[mini(k + 1, 10)] - c[maxi(k - 1, 0)]).normalized()
			var up := (Vector3.UP - t * t.y).normalized()
			ns.append(up)
			bs.append(t.cross(up).normalized())
		var bsec := Geo.box_sec(maxf(rim * 1.15, 0.0017), maxf(float(d["deep"]) * 0.9, 0.0017), 0.0005)
		geo.add(Geo.sweep(c, ns, bs, bsec), fr, bind)
	if d.has("pads"):
		for sg in [-1.0, 1.0]:
			var y := -0.0055
			var x := 0.0088
			var z: float = f.at(sg * x, y)
			var p: Vector3 = fit.eye + Vector3(sg * (x + 0.0008), y, z + 0.0012)
			var rim_at: Vector3 = at.call(sg * (cx + inner * 0.93), -0.002)
			geo.add(MeshKit.sphere(Vector3.ZERO, Vector3(0.0011, 0.0042, 0.0024), 8, 6), Geo.spec(Color(0.75, 0.72, 0.68), 0.0, 0.3), bind,
				Transform3D(Basis(Vector3.UP, sg * 0.7) * Basis(Vector3.BACK, sg * 0.25), p), {})
			geo.add(MeshKit.tube([p, p.lerp(rim_at, 0.5) + Vector3(0, 0, 0.002), rim_at], [0.0004], 5), fr, bind, Transform3D.IDENTITY, {})
	return {"z": z0}

static func _lens(geo, pts: PackedVector2Array, at: Callable, sg: float, cx: float, cols: Array, bind: Array) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var k := pts.size()
	var h := 0.0
	for p in pts:
		h = maxf(h, absf(p.y))
	for r in [0.0, 0.5, 1.0]:
		for i in (1 if r == 0.0 else k):
			var p := pts[i] * float(r)
			var q: Vector3 = at.call(sg * (cx + p.x), p.y)
			q.z += 0.0012 * (1.0 - float(r) * float(r))
			v.append(q)
			n.append(Vector3(sg * (cx + p.x) * 3.0 + sg * p.x * 6.0, p.y * 9.0, 1.0).normalized())
			var t := clampf(p.y / h * 0.5 + 0.5, 0.0, 1.0)
			c.append((cols[1] as Color).lerp(cols[0], smoothstep(0.1, 0.8, t)))
	for i in k:
		var j := (i + 1) % k
		var a := [0, 1 + i, 1 + j, 1 + i, 1 + k + i, 1 + k + j, 1 + i, 1 + k + j, 1 + j]
		if sg > 0.0:
			for q in range(0, 9, 3):
				var s: int = a[q + 1]
				a[q + 1] = a[q + 2]
				a[q + 2] = s
		ix.append_array(a)
	geo.add({"v": v, "n": n, "i": ix, "c": c}, Geo.spec(Color.WHITE, 0.0, 0.04), bind, Transform3D.IDENTITY, null, "lens")

## Poot: van de hoek van het montuur langs de slaap, over het oor en erachter omlaag.
static func _arm(geo, fit, d: Dictionary, at: Callable, sg: float, xo: float, bind: Array) -> void:
	var e: Dictionary = fit.ear(sg)
	var s = fit.side(sg)
	var thick: float = d["arm"]
	var slim := thick < 0.003
	var hy: float = float(d["h"]) * (0.45 if d["shape"] != "cat" else 0.72)
	var p0: Vector3 = at.call(sg * (xo + float(d["rim"]) * 0.3), hy) - fit.eye
	var zt: float = e["top"].x
	var yt: float = e["top"].y + 0.0012 + thick * 0.35
	var head := func(z: float, y: float) -> float:          # breedte van het hoofd zonder de oorschelp
		return s.top(maxf(z, float(e["front"]) + 0.006), y, 0.0015, thick * 0.5)
	var hinge: float = maxf(absf(p0.x) + 0.0022, head.call(p0.z - 0.02, hy) + 0.0015)
	var path: Array = [p0, Vector3(sg * hinge, hy, p0.z - 0.0035)]
	for k in range(1, 7):
		var t := k / 6.0
		var z := lerpf(p0.z - 0.0035, zt + 0.004, t)
		var y := lerpf(hy, yt, smoothstep(0.0, 1.0, t))
		var x: float = maxf(lerpf(hinge, float(head.call(zt, yt)) + 0.0012, t), float(head.call(z, y)) + 0.0011)
		path.append(Vector3(sg * minf(x, hinge + 0.03), y, z))
	var last: Vector3 = path[path.size() - 1]
	path.append(Vector3(last.x - sg * 0.001, yt - 0.004, zt - 0.008))
	path.append(Vector3(last.x - sg * 0.0035, yt - 0.019, zt - 0.0165))
	path.append(Vector3(last.x - sg * 0.006, yt - 0.033, zt - 0.0205))
	var c := PackedVector3Array()
	for p in path:
		c.append(p + fit.eye)
	var ns := PackedVector3Array()
	var bs := PackedVector3Array()
	var sz: Array = []
	for k in c.size():
		var t := (c[mini(k + 1, c.size() - 1)] - c[maxi(k - 1, 0)]).normalized()
		var o := Vector3(sg, 0, 0)
		o = (o - t * o.dot(t)).normalized()
		ns.append(o)
		bs.append(t.cross(o).normalized())
		sz.append(1.0 if k < c.size() - 2 else (0.85 if k == c.size() - 2 else 0.7))
	var mat: Array = d.get("brow", d["frame"])
	geo.add(Geo.sweep(c, ns, bs, Geo.round_sec(thick * 0.5, thick * 0.5, 6) if slim else Geo.box_sec(0.0024, thick, 0.0007), false, sz), mat, bind)
	if not slim:                          # klein metalen plaatje op de hoek
		var p: Vector3 = fit.eye + Vector3(sg * (hinge + 0.0013), hy, p0.z - 0.010)
		geo.add(MeshKit.sphere(Vector3.ZERO, Vector3(0.0003, 0.0009, 0.0026), 8, 4), Geo.metal(Geo.GOLD), bind, Transform3D(Basis.IDENTITY, p), {})

# ------------------------------------------------------------------ oorbellen

## Geeft hoeveel oren vrij waren (0 = onder het haar: dan is er niets te zien).
static func earrings(geo, fit, look: String) -> int:
	var done := 0
	for sg in [-1.0, 1.0]:
		var e: Dictionary = fit.ear(sg)
		if not e["ok"]:
			continue
		done += 1
		var f = fit.side(sg)
		var at := Vector2(e["lobe"].x, e["lobe"].y + 0.0048)
		var x: float = f.at(at.x, at.y)
		var b: Array = f.bind_at(at.x, at.y)
		if b.is_empty():
			b = fit.bone_bind("Bip01 Head")
		var p: Vector3 = fit.eye + Vector3(sg * x, at.y, at.x)
		var out := Vector3(sg, -0.05, 0.28).normalized()          # oorlel wijst iets naar voren
		var up := (Vector3.UP - out * out.y).normalized()
		var fwd := up.cross(out)
		var face := Transform3D(Basis(fwd, out, up) if fwd.cross(out).dot(up) > 0.0 else Basis(-fwd, out, up), p)      # y = naar buiten
		match look:
			"pearl_stud":
				geo.add(Geo.ball(18, 12), Geo.spec(Color(0.93, 0.89, 0.83), 0.1, 0.2, Geo.PEARL), b, face * Transform3D(Basis.from_scale(Vector3.ONE * 0.0042), Vector3(0, 0.0034, 0)), Geo.ball(8, 5))
				geo.add(Geo.lathe([[0.0, 0.0012], [0.0022, 0.0009], [0.0026, 0.0]], 12), Geo.metal(Geo.GOLD), b, face, {})
			"diamond_stud":
				OnHand.stone(geo, face * Transform3D(Basis.IDENTITY, Vector3(0, 0.0022, 0)), "round", 0.0034, Color(0.95, 0.97, 1.0), Geo.metal(Geo.SILVER, 0.14), b, 4)
			"gold_hoop":
				var r := 0.0125
				var dir := Vector3(sg * 0.35, 0, 1).normalized()
				var c := p + Vector3(sg * -0.0005, -r + 0.0012, 0.0)
				geo.add(Geo.hoop(r, Geo.round_sec(0.0013, 0.0013, 8), 40), Geo.metal(Geo.GOLD, 0.16), b, Transform3D(Basis(dir, dir.cross(Vector3.UP), Vector3.UP), c), Geo.hoop(r, Geo.round_sec(0.0014, 0.0014, 3), 14))
			"emerald_drop":
				OnHand.stone(geo, face * Transform3D(Basis.IDENTITY, Vector3(0, 0.0018, 0)), "round", 0.0023, Color(0.95, 0.97, 1.0), Geo.metal(Geo.GOLD, 0.16), b, 4)
				# hangt recht omlaag voor de lel langs
				var q := p + Vector3(sg * 0.0024, -0.0055, 0.0006)
				geo.add(MeshKit.tube([p + out * 0.0018 + Vector3(0, -0.0022, 0), q + Vector3(0, -0.0035, 0)], [0.0004], 5), Geo.metal(Geo.GOLD), b, Transform3D.IDENTITY, {})
				var hang := Transform3D(Basis(fwd, out, Vector3.UP).orthonormalized(), q + Vector3(0, -0.0115, 0))
				if hang.basis.determinant() < 0.0:
					hang.basis.x = -hang.basis.x
				OnHand.stone(geo, hang, "pear", 0.0044, Color(0.01, 0.42, 0.2), Geo.metal(Geo.GOLD, 0.16), b, 0)
	return done
