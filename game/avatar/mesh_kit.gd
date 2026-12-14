extends RefCounted
## MeshKit: gladde procedurele vormen voor personages. Alles is geindexeerd en zonder naden (kolommen lopen rond),
## met normalen uit de gladde oppervlakken. Generatoren geven een "stuk" ({v, i, c?, n}) dat in een Acc
## (accumulator per materiaal) wordt samengevoegd tot een ArrayMesh met een oppervlak per materiaal.
## Voorwaarde-winding: Godot gebruikt kloksgewijs = voorkant; de oriëntatie wordt per stuk automatisch gecorrigeerd
## (buitenkant wijst weg van de referentiepunten).

# ------------------------------------------------------------------ accumulator

class Acc:
	var keys: Array = []
	var data := {}

	func add(key: String, g: Dictionary, xf: Transform3D = Transform3D.IDENTITY) -> void:
		if g.is_empty() or g["v"].size() == 0:
			return
		if not data.has(key):
			data[key] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
			keys.append(key)
		var d: Dictionary = data[key]
		var base: int = d["v"].size()
		var nb := xf.basis.inverse().transposed()
		var has_c: bool = g.has("c") and g["c"].size() == g["v"].size()
		var det := xf.basis.determinant()
		for k in g["v"].size():
			d["v"].append(xf * g["v"][k])
			d["n"].append((nb * g["n"][k]).normalized())
			d["c"].append(g["c"][k] if has_c else Color.WHITE)
		var idx: PackedInt32Array = g["i"]
		var t := 0
		while t < idx.size():
			if det < 0.0:
				d["i"].append(base + idx[t])
				d["i"].append(base + idx[t + 2])
				d["i"].append(base + idx[t + 1])
			else:
				d["i"].append(base + idx[t])
				d["i"].append(base + idx[t + 1])
				d["i"].append(base + idx[t + 2])
			t += 3

	func is_empty() -> bool:
		return keys.is_empty()

	## mats: key -> Material. Onbekende keys krijgen geen materiaal.
	func commit(mats: Dictionary) -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for k in keys:
			var d: Dictionary = data[k]
			var arr := []
			arr.resize(Mesh.ARRAY_MAX)
			arr[Mesh.ARRAY_VERTEX] = d["v"]
			arr[Mesh.ARRAY_NORMAL] = d["n"]
			arr[Mesh.ARRAY_COLOR] = d["c"]
			arr[Mesh.ARRAY_INDEX] = d["i"]
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var si := mesh.get_surface_count() - 1
			mesh.surface_set_name(si, k)
			if mats.has(k):
				mesh.surface_set_material(si, mats[k])
		return mesh

# ------------------------------------------------------------------ kern

## Maakt van rijen punten (rondlopende kolommen) een gesloten-in-de-breedte raster. Een rij met 1 punt is een pool.
## ref: per rij een referentiepunt binnen het lichaam (voor de oriëntatie). skip: Callable(rij, kolom) -> bool laat vlakjes weg.
static func grid(rows: Array, ref: Array, col_fn: Callable = Callable(), skip: Callable = Callable(), wrap := true) -> Dictionary:
	var v := PackedVector3Array()
	var rv := PackedVector3Array()
	var starts: Array = []
	for r in rows.size():
		starts.append(v.size())
		for p in rows[r]:
			v.append(p)
			rv.append(ref[r])
	var idx := PackedInt32Array()
	for r in rows.size() - 1:
		var na: int = rows[r].size()
		var nb: int = rows[r + 1].size()
		var sa: int = starts[r]
		var sb: int = starts[r + 1]
		if na == 1 and nb == 1:
			continue
		var n := maxi(na, nb)
		var last := n if wrap else n - 1
		for c in last:
			if skip.is_valid() and skip.call(r, c):
				continue
			var c1 := (c + 1) % n
			if na == 1:
				idx.append_array([sa, sb + c1, sb + c])
			elif nb == 1:
				idx.append_array([sa + c, sa + c1, sb])
			else:
				idx.append_array([sa + c, sa + c1, sb + c])
				idx.append_array([sa + c1, sb + c1, sb + c])
	var g := {"v": v, "i": idx}
	if col_fn.is_valid():
		var cols := PackedColorArray()
		for p in v:
			cols.append(col_fn.call(p))
		g["c"] = cols
	return _finish(g, rv)

static func _normals(v: PackedVector3Array, idx: PackedInt32Array) -> PackedVector3Array:
	var n := PackedVector3Array()
	n.resize(v.size())
	var t := 0
	while t < idx.size():
		var a := v[idx[t]]
		var b := v[idx[t + 1]]
		var c := v[idx[t + 2]]
		var fn := (c - a).cross(b - a)
		n[idx[t]] += fn
		n[idx[t + 1]] += fn
		n[idx[t + 2]] += fn
		t += 3
	for k in n.size():
		n[k] = n[k].normalized() if n[k].length_squared() > 1e-14 else Vector3.UP
	return n

static func _finish(g: Dictionary, rv: PackedVector3Array) -> Dictionary:
	var n := _normals(g["v"], g["i"])
	var score := 0.0
	for k in n.size():
		score += n[k].dot((g["v"][k] - rv[k]).normalized())
	if score < 0.0:
		var idx: PackedInt32Array = g["i"]
		var t := 0
		while t < idx.size():
			var tmp := idx[t + 1]
			idx[t + 1] = idx[t + 2]
			idx[t + 2] = tmp
			t += 3
		g["i"] = idx
		for k in n.size():
			n[k] = -n[k]
	g["n"] = n
	return g

# ------------------------------------------------------------------ vormen

## Ring van n punten in het xz-vlak: c + (cos a * rx, 0, sin a * rz), gedraaid met rot rond y.
static func ring(c: Vector3, rx: float, rz: float, n: int, rot := 0.0) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in n:
		var a := TAU * k / n
		var x := cos(a) * rx
		var z := sin(a) * rz
		if rot != 0.0:
			var cs := cos(rot)
			var sn := sin(rot)
			var xx := x * cs + z * sn
			z = -x * sn + z * cs
			x = xx
		out.append(c + Vector3(x, 0, z))
	return out

## Loft langs de y-as. profile: Array van [y, rx, rz, cx, cz]. Optioneel afgedekt (pool) boven en onder.
static func loft(profile: Array, n := 24, cap0 := true, cap1 := true, col_fn: Callable = Callable(), skip: Callable = Callable()) -> Dictionary:
	var rows: Array = []
	var ref: Array = []
	var dn := signf(profile[profile.size() - 1][0] - profile[0][0])
	if dn == 0.0:
		dn = 1.0
	if cap0:
		var p0: Array = profile[0]
		rows.append(PackedVector3Array([Vector3(p0[3], p0[0] - dn * minf(p0[1], p0[2]) * 0.35, p0[4])]))
		ref.append(Vector3(p0[3], p0[0] + dn * 0.1, p0[4]))
	for p in profile:
		rows.append(ring(Vector3(p[3], p[0], p[4]), p[1], p[2], n))
		ref.append(Vector3(p[3], p[0], p[4]))
	if cap1:
		var pl: Array = profile[profile.size() - 1]
		rows.append(PackedVector3Array([Vector3(pl[3], pl[0] + dn * minf(pl[1], pl[2]) * 0.35, pl[4])]))
		ref.append(Vector3(pl[3], pl[0] - dn * 0.1, pl[4]))
	var sk := skip
	if skip.is_valid() and cap0:
		sk = func(r, c): return skip.call(r - 1, c) if r >= 1 else false
	return grid(rows, ref, col_fn, sk)

## Buis langs een polyline. radii: per punt (float of Vector2 voor ellips: x = breedte, y = hoogte in het vlak).
static func tube(points: Array, radii: Array, sides := 8, caps := true, up := Vector3.UP, col_fn: Callable = Callable()) -> Dictionary:
	var n := points.size()
	var rows: Array = []
	var ref: Array = []
	var t0: Vector3 = (points[1] - points[0]).normalized()
	var nrm: Vector3 = up.cross(t0)
	if nrm.length() < 0.01:
		nrm = Vector3.RIGHT.cross(t0)
	nrm = nrm.normalized()
	var prev_t := t0
	if caps:
		rows.append(PackedVector3Array([points[0] - t0 * _rad_max(radii[0]) * 0.6]))
		ref.append(points[0] + t0 * 0.001)
	for i in n:
		var t: Vector3
		if i == 0:
			t = t0
		elif i == n - 1:
			t = (points[i] - points[i - 1]).normalized()
		else:
			t = (points[i + 1] - points[i - 1]).normalized()
		if i > 0:
			var axis := prev_t.cross(t)
			if axis.length() > 1e-6:
				nrm = nrm.rotated(axis.normalized(), prev_t.angle_to(t))
		prev_t = t
		var bin := t.cross(nrm).normalized()
		nrm = bin.cross(t).normalized()
		var rr = radii[i] if radii.size() > 1 else radii[0]
		var rx: float = rr.x if rr is Vector2 else rr
		var ry: float = rr.y if rr is Vector2 else rr
		var pts := PackedVector3Array()
		for k in sides:
			var a := TAU * k / sides
			pts.append(points[i] + nrm * (cos(a) * rx) + bin * (sin(a) * ry))
		rows.append(pts)
		ref.append(points[i])
	if caps:
		var tl: Vector3 = (points[n - 1] - points[n - 2]).normalized()
		rows.append(PackedVector3Array([points[n - 1] + tl * _rad_max(radii[mini(n - 1, radii.size() - 1)]) * 0.6]))
		ref.append(points[n - 1] - tl * 0.001)
	return grid(rows, ref, col_fn)

static func _rad_max(r) -> float:
	return maxf(r.x, r.y) if r is Vector2 else float(r)

## (Deel van een) bol rond de lokale +y-as: poolhoek theta0..theta1 (radialen), radii per as.
static func sphere(center: Vector3, radii: Vector3, seg := 16, rings := 10, theta0 := 0.0, theta1 := PI, basis := Basis.IDENTITY, col_fn: Callable = Callable()) -> Dictionary:
	var rows: Array = []
	var ref: Array = []
	for j in rings + 1:
		var th := lerpf(theta0, theta1, float(j) / rings)
		var s := sin(th)
		var y := cos(th)
		if (is_equal_approx(th, 0.0) or is_equal_approx(th, PI)):
			rows.append(PackedVector3Array([center + basis * Vector3(0, y * radii.y, 0)]))
		else:
			var pts := PackedVector3Array()
			for k in seg:
				var a := TAU * k / seg
				pts.append(center + basis * Vector3(cos(a) * s * radii.x, y * radii.y, sin(a) * s * radii.z))
			rows.append(pts)
		ref.append(center)
	return grid(rows, ref, col_fn)

## Hoofdvorm en andere sterachtige vormen: punt = f(richting). f: Callable(Vector3 dir) -> Vector3.
static func star(f: Callable, seg := 40, rings := 28, center := Vector3.ZERO, col_fn: Callable = Callable(), skip: Callable = Callable(), th0 := 0.0, th1 := PI) -> Dictionary:
	var rows: Array = []
	var ref: Array = []
	for j in rings + 1:
		var th := lerpf(th0, th1, float(j) / rings)
		var s := sin(th)
		var y := cos(th)
		if is_equal_approx(th, 0.0) or is_equal_approx(th, PI):
			rows.append(PackedVector3Array([f.call(Vector3(0, y, 0))]))
		else:
			var pts := PackedVector3Array()
			for k in seg:
				var a := TAU * k / seg
				pts.append(f.call(Vector3(cos(a) * s, y, sin(a) * s)))
			rows.append(pts)
		ref.append(center)
	return grid(rows, ref, col_fn, skip)

## Platte schijf/ring (hoedrand) in het xz-vlak op hoogte y: van r_in naar r_out, met dikte; curl buigt de rand omhoog.
static func disc(y: float, r_in: float, r_out: float, thick: float, n := 40, rx_scale := 1.0, rz_scale := 1.0, curl := 0.0) -> Dictionary:
	var steps := 6
	var up_rows: Array = []
	var dn_rows: Array = []
	for k in steps + 1:
		var u := float(k) / steps
		var r := lerpf(r_in, r_out, u)
		var yy := y + curl * u * u
		up_rows.append(ring(Vector3(0, yy + thick * 0.5, 0), r * rx_scale, r * rz_scale, n))
		dn_rows.append(ring(Vector3(0, yy - thick * 0.5, 0), r * rx_scale, r * rz_scale, n))
	dn_rows.reverse()
	var rows: Array = up_rows + dn_rows
	var ref: Array = []
	for k in rows.size():
		ref.append(Vector3(0, y - 1.0, 0) if k < up_rows.size() else Vector3(0, y + 1.0, 0))
	return grid(rows, ref)
## Een bestaande Mesh (oppervlak 0) als stuk, bv. voor MeshUtil.rounded_box.
static func from_mesh(m: Mesh) -> Dictionary:
	var a := m.surface_get_arrays(0)
	return {"v": a[Mesh.ARRAY_VERTEX], "n": a[Mesh.ARRAY_NORMAL], "i": a[Mesh.ARRAY_INDEX]}

## Verschuif/draai/schaal een stuk (voor hergebruik binnen een Acc is een Transform3D bij add() genoeg).
static func xf_basis(b: Basis, pos := Vector3.ZERO) -> Transform3D:
	return Transform3D(b, pos)

## Open boog (n punten) van hoek a0 tot a1 in het xz-vlak; voor jasjes met een V-opening.
static func arc_ring(c: Vector3, rx: float, rz: float, n: int, a0: float, a1: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in n:
		var a := lerpf(a0, a1, float(k) / (n - 1))
		out.append(c + Vector3(cos(a) * rx, 0, sin(a) * rz))
	return out
