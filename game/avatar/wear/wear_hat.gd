extends RefCounted
## Hoeden, en het kapsel eronder: haar dat in de bol zou komen wordt platgedrukt en net onder de rand naar binnen gehaald,
## zoals een echte hoed doet. Zo steekt er nooit haar doorheen, bij geen enkel kapsel.

const Geo = preload("wear_geo.gd")
const Fit = preload("wear_fit.gd")
const MeshKit = preload("../mesh_kit.gd")

const N := 48

static func _dir(a: float) -> Vector3:
	return Vector3(sin(a), 0, cos(a))

## Bouwt de hoed. Geeft {xf, r, lim: Callable(hoek, y) -> hoogste straal voor haar, cap: hoogste y voor haar}.
static func hat(geo, fit, look: String) -> Dictionary:
	match look:
		"fedora": return _felt(geo, fit, Geo.spec(Color(0.085, 0.082, 0.08), 0.0, 0.92, Geo.FELT), Geo.spec(Color(0.02, 0.02, 0.024), 0.0, 0.75, Geo.RIBBON), 0.055, 1.0)
		"panama": return _felt(geo, fit, Geo.spec(Color(0.74, 0.62, 0.42), 0.0, 0.8, Geo.STRAW), Geo.spec(Color(0.03, 0.03, 0.04), 0.0, 0.75, Geo.RIBBON), 0.062, 0.8)
		"tophat": return _top(geo, fit)
		"visor": return _visor(geo, fit)
	return {}

static func _ring(r: PackedFloat32Array, xf: Transform3D, f: Callable) -> PackedVector3Array:
	var o := PackedVector3Array()
	for k in N:
		var a := -PI + TAU * (k + 0.5) / N
		o.append(xf * (f.call(a, Fit.ring_at(r, a)) as Vector3))
	return o

## Rij punten als stuk, in hoedruimte (zodat stro- en viltpatroon om de hoed lopen).
static func _rows(rows: Array, ref: Array) -> Dictionary:
	return MeshKit.grid(rows, ref)

const CROWN := [[0.0, 1.0], [0.016, 1.008], [0.038, 1.0], [0.06, 0.972], [0.078, 0.935], [0.09, 0.89], [0.098, 0.82], [0.1, 0.72], [0.1, 0.56], [0.1, 0.38], [0.1, 0.19]]

static func _felt(geo, fit, mat: Array, band: Array, brim: float, snap: float) -> Dictionary:
	var c: Dictionary = fit.crown()
	var r: PackedFloat32Array = c["r"]
	var xf: Transform3D = c["xf"]
	var bind: Array = fit.bone_bind("Bip01 Head")
	var tall := clampf((float(c["top"]) + 0.026) / 0.1, 1.06, 1.42)
	var shape := func(a: float, q: float, y: float, s: float) -> Vector3:
		var p := _dir(a) * q * s
		var h := y * tall
		var u := smoothstep(0.045, 0.095, y)
		# kneep links en rechts voor, en een lange deuk over de bol
		var pin := exp(-pow((absf(a) - 0.62) / 0.27, 2.0)) * u
		p *= 1.0 - 0.17 * pin * smoothstep(0.1, 0.6, s)
		h += 0.10 * p.z * u
		h -= 0.024 * u * exp(-pow(p.x / 0.021, 2.0)) * smoothstep(0.96, 0.6, s) * smoothstep(-0.1, -0.05, p.z)
		return Vector3(p.x, h, p.z)
	var lo_rows := [0, 2, 4, 6, 8, 10]
	for lod in 2:
		var rows: Array = []
		var ref: Array = []
		for k in CROWN.size():
			if lod == 1 and not k in lo_rows:
				continue
			var y: float = CROWN[k][0]
			var s: float = CROWN[k][1]
			rows.append(_ring(r, Transform3D.IDENTITY, func(a, q): return shape.call(a, q, y, s)))
			ref.append(Vector3(0, 0.03, 0))
		rows.append(PackedVector3Array([shape.call(0.0, 0.0, 0.1, 0.0)]))
		ref.append(Vector3(0, 0.03, 0))
		# rand: bovenkant naar buiten, onderkant terug
		var up: Array = []
		var dn: Array = []
		var st := 6 if lod == 0 else 3
		for k in st + 1:
			var u := float(k) / st
			var f := func(a: float, q: float, d: float) -> Vector3:
				var w := brim * (1.0 - 0.07 * absf(sin(a)))
				var side := pow(absf(sin(a)), 2.0)
				var fr := maxf(cos(a), 0.0)
				var bk := maxf(-cos(a), 0.0)
				var h := (0.012 * side - 0.011 * snap * fr * fr + 0.010 * bk * bk) * u * u
				return _dir(a) * (q + w * u) + Vector3(0, h + d, 0)
			up.append(_ring(r, Transform3D.IDENTITY, func(a, q): return f.call(a, q, 0.001)))
			dn.append(_ring(r, Transform3D.IDENTITY, func(a, q): return f.call(a, q - 0.002 * (1.0 - u), -0.001)))
		dn.reverse()
		var all: Array = up + dn
		var rf: Array = []
		for k in all.size():
			rf.append(Vector3(0, -2.0 if k < up.size() else 2.0, 0))
		var g1 := _rows(rows, ref)
		var g2 := _rows(all, rf)
		for g in [_rows(rows, ref), _rows(all, rf)]:
			if lod == 0:
				geo.near(g, mat, bind, xf)
			else:
				geo.far(g, mat, bind, xf)
	_band(geo, r, xf, band, bind, func(a, q, y): return shape.call(a, q, y, 1.008 if y < 0.03 else 1.0), tall)
	return {"xf": xf, "r": r, "cap": 0.07 * tall, "lim": func(q: float, y: float) -> float:
		return q * lerpf(0.985, 0.72, smoothstep(0.03, 0.09, y)) - 0.002 if y >= 0.0 else q + 0.0005 - y * 0.55}

## Lint om de bol met een platte strik links.
static func _band(geo, r: PackedFloat32Array, xf: Transform3D, mat: Array, bind: Array, at: Callable, tall := 1.0) -> void:
	var mid := 0.0165
	var pts := PackedVector3Array()
	var ns := PackedVector3Array()
	var bs := PackedVector3Array()
	for k in N:
		var a := -PI + TAU * (k + 0.5) / N
		pts.append((at.call(a, Fit.ring_at(r, a), mid / tall) as Vector3) + _dir(a) * 0.0006)
		ns.append(_dir(a))
		bs.append(Vector3.UP)
	geo.add(Geo.sweep(pts, ns, bs, Geo.box_sec(0.0024, 0.027, 0.0007), true), mat, bind, xf)
	var a := 1.62
	var p: Vector3 = (at.call(a, Fit.ring_at(r, a), mid / tall) as Vector3) + _dir(a) * 0.0018
	var b := Basis(Vector3.UP.cross(_dir(a)), _dir(a), Vector3.UP)
	if b.determinant() < 0.0:
		b.x = -b.x
	for s in [-1.0, 1.0]:
		var o := PackedVector2Array([Vector2(0.0, -0.0085), Vector2(s * 0.016, -0.0125), Vector2(s * 0.0185, 0.0), Vector2(s * 0.016, 0.0125), Vector2(0.0, 0.0085)])
		geo.add(Geo.plate(o, 0.0022, 0.0006), mat, bind, xf * Transform3D(b * Basis(Vector3(0, 0, 1), -s * 0.1), p), {})
	geo.add(Geo.plate(PackedVector2Array([Vector2(-0.0038, -0.0135), Vector2(0.0038, -0.0135), Vector2(0.0038, 0.0135), Vector2(-0.0038, 0.0135)]), 0.0032, 0.0008), mat, bind, xf * Transform3D(b, p), {})

static func _top(geo, fit) -> Dictionary:
	var c: Dictionary = fit.crown(0.052, -0.1)
	var r: PackedFloat32Array = c["r"]
	var xf: Transform3D = c["xf"]
	var bind: Array = fit.bone_bind("Bip01 Head")
	var silk := Geo.spec(Color(0.035, 0.034, 0.038), 0.0, 0.44, Geo.PLAIN)
	var h := maxf(0.128, float(c["top"]) + 0.012)
	var prof := [[0.0, 1.0], [0.3, 0.985], [0.62, 1.0], [0.9, 1.045], [0.975, 1.052], [1.0, 1.03], [1.0, 1.0], [0.994, 0.6]]
	var rows: Array = []
	var ref: Array = []
	for e in prof:
		rows.append(_ring(r, Transform3D.IDENTITY, func(a, q): return _dir(a) * q * float(e[1]) + Vector3(0, h * float(e[0]), 0)))
		ref.append(Vector3(0, h * 0.4, 0))
	rows.append(PackedVector3Array([Vector3(0, h * 0.993, 0)]))
	ref.append(Vector3(0, h * 0.4, 0))
	geo.add(_rows(rows, ref), silk, bind, xf)
	var up: Array = []
	var dn: Array = []
	var edge := PackedVector3Array()
	for k in 7:
		var u := k / 6.0
		var f := func(a: float, q: float, d: float) -> Vector3:
			var side := pow(absf(sin(a)), 2.0)
			return _dir(a) * (q + 0.046 * u * (1.0 - 0.16 * side)) + Vector3(0, (0.019 * side - 0.005 * (1.0 - side)) * u * u + d, 0)
		up.append(_ring(r, Transform3D.IDENTITY, func(a, q): return f.call(a, q, 0.0012)))
		dn.append(_ring(r, Transform3D.IDENTITY, func(a, q): return f.call(a, q - 0.002 * (1.0 - u), -0.0012)))
		edge = _ring(r, Transform3D.IDENTITY, func(a, q): return f.call(a, q, 0.0))
	dn.reverse()
	var rf: Array = []
	for k in 14:
		rf.append(Vector3(0, -2.0 if k < 7 else 2.0, 0))
	geo.add(_rows(up + dn, rf), silk, bind, xf)
	var ns := PackedVector3Array()
	var bs := PackedVector3Array()
	for k in N:
		ns.append(_dir(-PI + TAU * (k + 0.5) / N))
		bs.append(Vector3.UP)
	geo.add(Geo.sweep(edge, ns, bs, Geo.box_sec(0.004, 0.0046, 0.001), true), Geo.spec(Color(0.03, 0.03, 0.033), 0.0, 0.75, Geo.RIBBON), bind, xf, {})
	_band(geo, r, xf, Geo.spec(Color(0.035, 0.034, 0.038), 0.0, 0.72, Geo.RIBBON), bind, func(a, q, _y): return _dir(a) * q * 0.996 + Vector3(0, 0.0165, 0))
	return {"xf": xf, "r": r, "cap": h * 0.9, "lim": func(q: float, y: float) -> float: return q * 0.965 - 0.001 if y >= 0.0 else q + 0.0005 - y * 0.55}

## Pokerklep: leren band met een doorzichtige groene klep. Het haar erboven blijft vrij.
static func _visor(geo, fit) -> Dictionary:
	var c: Dictionary = fit.crown(0.044, -0.13)
	var r: PackedFloat32Array = c["r"].duplicate()
	for k in N:                           # elastisch: sluit ook achter aan
		var h: float = c["f"].at(-PI + TAU * (k + 0.5) / N, 0.010)
		if h > 0.0:
			r[k] = clampf(h + 0.0016, r[k] * 0.86, r[k])
	var xf: Transform3D = c["xf"]
	var bind: Array = fit.bone_bind("Bip01 Head")
	var pts := PackedVector3Array()
	var ns := PackedVector3Array()
	var bs := PackedVector3Array()
	var sz: Array = []
	for k in N:
		var a := -PI + TAU * (k + 0.5) / N
		pts.append(_dir(a) * (Fit.ring_at(r, a) + 0.0008) + Vector3(0, 0.012, 0))
		ns.append(_dir(a))
		bs.append(Vector3.UP)
		sz.append(lerpf(0.62, 1.0, smoothstep(-0.3, 0.6, cos(a))))      # achter smaller
	geo.add(Geo.sweep(pts, ns, bs, Geo.box_sec(0.003, 0.031, 0.001), true, sz), Geo.spec(Color(0.05, 0.035, 0.028), 0.0, 0.42, Geo.LEATHER), bind, xf)
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var cc := PackedColorArray()
	var ix := PackedInt32Array()
	var edge := PackedVector3Array()
	var m := 28
	for j in 7:
		var u := j / 6.0
		for k in m + 1:
			var a := lerpf(-1.32, 1.32, float(k) / m)
			var q := Fit.ring_at(r, a) + 0.002
			var w := 0.07 * sqrt(maxf(1.0 - pow(absf(a) / 1.36, 2.4), 0.0))
			var p := _dir(a) * q + Vector3(_dir(a).x * 0.45, 0, maxf(_dir(a).z, 0.2)).normalized() * w * u
			p.y = 0.002 - 0.024 * u * u * (w / 0.07) - 0.010 * u + 0.01 * (1.0 - cos(a)) * u
			v.append(p)
			cc.append(Color(0.0, 0.1, 0.038, 0.86).lerp(Color(0.0, 0.14, 0.055, 0.72), u))
			if j == 6:
				edge.append(p)
	for j in 6:
		for k in m:
			var q := j * (m + 1) + k
			ix.append_array([q, q + m + 1, q + 1, q + 1, q + m + 1, q + m + 2])
	n = MeshKit._normals(v, ix)
	if n[m / 2].y < 0.0:
		for q in n.size():
			n[q] = -n[q]
		for q in range(0, ix.size(), 3):
			var s := ix[q + 1]
			ix[q + 1] = ix[q + 2]
			ix[q + 2] = s
	geo.add({"v": v, "n": n, "i": ix, "c": cc}, Geo.spec(Color.WHITE, 0.0, 0.12), bind, xf, null, "lens")
	var en := PackedVector3Array()
	var eb := PackedVector3Array()
	for k in edge.size():
		var t := (edge[mini(k + 1, edge.size() - 1)] - edge[maxi(k - 1, 0)]).normalized()
		eb.append((Vector3.UP - t * t.y).normalized())
		en.append(eb[k].cross(t).normalized())
	geo.add(Geo.sweep(edge, en, eb, Geo.round_sec(0.0015, 0.0015, 6)), Geo.spec(Color(0.0, 0.07, 0.028), 0.0, 0.2), bind, xf)
	return {"xf": xf, "r": r, "cap": 1.0, "lim": func(q: float, y: float) -> float:
		return q - 0.0008 if y > -0.004 and y < 0.028 else (q + (y - 0.028) * 1.5 if y > 0.0 else q - (y + 0.004) * 0.8)}

# ------------------------------------------------------------------ haar onder de hoed

## Drukt het kapsel van dit personage onder hoed `h` (uitkomst van hat()). Geeft [[naam van de node, nieuwe mesh]].
static func tuck(fit, h: Dictionary) -> Array:
	var out: Array = []
	if h.is_empty():
		return out
	var hm: MeshInstance3D = fit.skel.find_child("Hair", true, false)
	if hm != null and hm.mesh is ArrayMesh:
		out.append(["Hair", _press(fit, hm, h, [])])
	var rb: Array = []
	var own_hair: bool = fit.skel.get_node_or_null("Eyes") == null      # Rocketbox: kapsel zit (deels) in de hoofdmesh zelf
	for s in fit.head.mesh.get_surface_count():
		if own_hair and fit.surf_name(fit.head, s) in ["hair", "head"]:
			rb.append(s)
	if not rb.is_empty():
		out.append([String(fit.head.name), _press(fit, fit.head, h, rb)])
	return out

## Andere mesh met dezelfde oppervlakken en gezichtsvormen: materialen en standen blijven.
static func swap(mi: MeshInstance3D, mesh: ArrayMesh) -> void:
	var mats: Array = []
	for s in mi.mesh.get_surface_count():
		mats.append(mi.get_surface_override_material(s))
	var bs: Array = []
	for b in mi.get_blend_shape_count():
		bs.append(mi.get_blend_shape_value(b))
	mi.mesh = mesh
	for s in mats.size():
		mi.set_surface_override_material(s, mats[s])
	for b in bs.size():
		mi.set_blend_shape_value(b, bs[b])

const MhBuilder = preload("../metahuman_avatar_builder.gd")

static func _press(fit, mi: MeshInstance3D, h: Dictionary, only: Array) -> ArrayMesh:
	var src: ArrayMesh = mi.mesh
	var out := ArrayMesh.new()
	out.blend_shape_mode = src.blend_shape_mode
	for b in src.get_blend_shape_count():
		out.add_blend_shape(src.get_blend_shape_name(b))
	var inv: Transform3D = (h["xf"] as Transform3D).affine_inverse()
	var r: PackedFloat32Array = h["r"]
	var lim: Callable = h["lim"]
	var cap: float = h["cap"]
	for s in src.get_surface_count():
		var a := src.surface_get_arrays(s)
		var shapes := src.surface_get_blend_shape_arrays(s)
		if only.is_empty() or s in only:
			var face: bool = fit.surf_name(mi, s) == "head"
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var q: PackedVector3Array = inv * (fit.surface(mi, s)[0] as PackedVector3Array)
			var back := _back(fit, mi, a)
			for i in v.size():
				var p := q[i]
				if p.y < -0.06:
					continue
				var ang := atan2(p.x, p.z)
				if absf(ang) < (0.9 if face else 0.5) and p.y < -0.002:      # voorhoofd, gezicht en wimpers
					continue
				var d := Vector2(p.x, p.z).length()
				var y := p.y
				if y > cap * 0.6:             # hoog haar zakt in
					y = cap * 0.6 + (cap * 0.38) * (1.0 - exp(-(y - cap * 0.6) / (cap * 0.38)))
				var m: float = lim.call(Fit.ring_at(r, ang), y)
				var e := d
				if d > m - 0.004:              # zacht tegen de wand, in volgorde blijven
					e = m - 0.004 + 0.004 * (1.0 - exp(-(d - m + 0.004) / 0.012))
				if face and y < 0.0:           # oren en slapen niet
					e = d if d < m - 0.005 or absf(p.x) > absf(p.z) * 1.1 and d < m + 0.02 else m - 0.005      # onder de haarlokken blijven
				if is_equal_approx(e, d) and y == p.y:
					continue
				var np := Vector3(p.x / maxf(d, 1e-5) * e, y, p.z / maxf(d, 1e-5) * e)
				var dv: Vector3 = (h["xf"] as Transform3D).basis * (np - p)
				dv = (back[i] if back.size() > 1 else back[0]) * dv
				v[i] += dv
				if src.blend_shape_mode == Mesh.BLEND_SHAPE_MODE_NORMALIZED:
					for sh in shapes:
						sh[Mesh.ARRAY_VERTEX][i] += dv
			a[Mesh.ARRAY_VERTEX] = v
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a, shapes, MhBuilder._lods(src, s), src.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
		out.surface_set_name(s, src.surface_get_name(s))
		out.surface_set_material(s, src.surface_get_material(s))
	return out

## Draaiing van skeletruimte terug naar de ruimte van de mesh, per punt (geskind) of een voor alles.
static func _back(fit, mi: MeshInstance3D, a: Array) -> Array:
	if mi.skin == null or a[Mesh.ARRAY_BONES] == null:
		var par := mi.get_parent()
		var b: Transform3D = fit.rests[fit.skel.find_bone(par.bone_name)] if par is BoneAttachment3D else Transform3D.IDENTITY
		return [(b.basis * mi.transform.basis).inverse()]
	var inv: Array = []
	for i in mi.skin.get_bind_count():
		var nm := String(mi.skin.get_bind_name(i))
		var b: int = fit.skel.find_bone(nm) if nm != "" else mi.skin.get_bind_bone(i)
		inv.append(((fit.rests[b] as Transform3D).basis * mi.skin.get_bind_pose(i).basis).inverse())
	var bo: PackedInt32Array = a[Mesh.ARRAY_BONES]
	var we: PackedFloat32Array = a[Mesh.ARRAY_WEIGHTS]
	var n: int = a[Mesh.ARRAY_VERTEX].size()
	var nb := bo.size() / maxi(n, 1)
	var out: Array = []
	for i in n:
		var best := 0
		for j in nb:
			if we[i * nb + j] > we[i * nb + best]:
				best = j
		out.append(inv[bo[i * nb + best]])
	return out
