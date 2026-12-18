extends RefCounted
## Procedurele meshes: draaivlak (lathe), afgeronde doos, ovale buis.

## Draait een profiel (x = straal, y = hoogte) om de Y-as. Dubbele opeenvolgende punten geven een scherpe rand.
## Godot rekent met de klok mee als voorkant; met flip (standaard) wijst die voorkant naar buiten. Zonder flip
## stond elk draaiprofiel binnenstebuiten: van boven keek je ín een fiche (leek een gat) en de belichting was omgekeerd.
static func lathe(profile: PackedVector2Array, segments := 48, uv_scale := 1.0, flip := true) -> ArrayMesh:
	var n := profile.size()
	var seg_n: Array = []   # normaal (r, y) per profielsegment
	for k in n - 1:
		var d := profile[k + 1] - profile[k]
		if d.length() < 0.00001:
			seg_n.append(Vector2.ZERO)
		else:
			seg_n.append(Vector2(d.y, -d.x).normalized())
	var pn: Array = []
	for k in n:
		var acc := Vector2.ZERO
		if k > 0:
			acc += seg_n[k - 1]
		if k < n - 1:
			acc += seg_n[k]
		pn.append(acc.normalized() if acc.length() > 0.0001 else Vector2(1, 0))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var vlen := 0.0
	var vs: Array = [0.0]
	for k in range(1, n):
		vlen += (profile[k] - profile[k - 1]).length()
		vs.append(vlen)
	for i in segments + 1:
		var a := TAU * i / segments
		var s := sin(a)
		var c := cos(a)
		for k in n:
			var nn: Vector2 = pn[k]
			st.set_normal(Vector3(nn.x * s, nn.y, nn.x * c))
			st.set_uv(Vector2(float(i) / segments * uv_scale, vs[k] * uv_scale))
			st.add_vertex(Vector3(profile[k].x * s, profile[k].y, profile[k].x * c))
	for i in segments:
		for k in n - 1:
			var p := i * n + k
			var q := (i + 1) * n + k
			# volgorde zodat de buitenkant (normaal = (dy,-dx)) de voorkant is
			if flip:
				for idx in [p, p + 1, q, p + 1, q + 1, q]:
					st.add_index(idx)
			else:
				for idx in [p, q, p + 1, p + 1, q, q + 1]:
					st.add_index(idx)
	st.generate_tangents()
	return st.commit()

## Afgeronde doos: ondergedeelde kubus, naar binnen geklemd en met straal r naar buiten geduwd.
static func rounded_box(size: Vector3, radius: float, div := 6) -> ArrayMesh:
	var half := size * 0.5
	var inner := half - Vector3.ONE * radius
	inner = inner.max(Vector3.ZERO)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var faces := [
		[Vector3.RIGHT, Vector3.UP, Vector3.BACK],
		[Vector3.LEFT, Vector3.UP, Vector3.FORWARD],
		[Vector3.UP, Vector3.BACK, Vector3.RIGHT],
		[Vector3.DOWN, Vector3.FORWARD, Vector3.RIGHT],
		[Vector3.BACK, Vector3.UP, Vector3.LEFT],
		[Vector3.FORWARD, Vector3.UP, Vector3.RIGHT],
	]
	var base := 0
	for f in faces:
		var nrm: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		# (u,v,nrm) moet rechtshandig zijn voor de windingsvolgorde; corrigeer op teken
		var flip := u.cross(v).dot(nrm) < 0.0
		for j in div + 1:
			for i in div + 1:
				var a := (float(i) / div) * 2.0 - 1.0
				var b := (float(j) / div) * 2.0 - 1.0
				var p := nrm + u * b + v * a
				var pos := p * half
				var cl := Vector3(clampf(pos.x, -inner.x, inner.x), clampf(pos.y, -inner.y, inner.y), clampf(pos.z, -inner.z, inner.z))
				var dir := pos - cl
				var nn := dir.normalized() if dir.length() > 0.00001 else nrm
				st.set_normal(nn)
				st.set_uv(Vector2((a + 1.0) * 0.5, (b + 1.0) * 0.5))
				st.add_vertex(cl + nn * radius)
		for j in div:
			for i in div:
				var p0 := base + j * (div + 1) + i
				var p1 := p0 + 1
				var p2 := p0 + div + 1
				var p3 := p2 + 1
				if flip:
					st.add_index(p0); st.add_index(p1); st.add_index(p2)
					st.add_index(p1); st.add_index(p3); st.add_index(p2)
				else:
					st.add_index(p0); st.add_index(p2); st.add_index(p1)
					st.add_index(p1); st.add_index(p2); st.add_index(p3)
		base += (div + 1) * (div + 1)
	st.generate_tangents()
	return st.commit()

## Platte pad/onderlegger (review C78): boven- en onderkant volledig vlak met rechte normaal (omhoog/omlaag) en
## afgeronde hoeken in het xz-vlak. Anders dan rounded_box met een dikte kleiner dan de afrondingsstraal krijgen de
## vlakken hier geen schuine normals en worden ze niet ten onrechte bijna zwart belicht.
static func flat_pad(size: Vector3, radius: float, segs := 3, skirt := true) -> ArrayMesh:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var hy := size.y * 0.5
	var r := clampf(radius, 0.0, minf(hx, hz))
	var outline := PackedVector2Array()
	var cs := [Vector2(hx - r, hz - r), Vector2(-(hx - r), hz - r), Vector2(-(hx - r), -(hz - r)), Vector2(hx - r, -(hz - r))]
	var a0 := [0.0, PI * 0.5, PI, PI * 1.5]
	for k in 4:
		for s in segs + 1:
			var a: float = float(a0[k]) + (PI * 0.5) * float(s) / segs
			outline.append((cs[k] as Vector2) + Vector2(cos(a), sin(a)) * r)
	var n := outline.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		var up: Vector3 = Vector3.UP * side
		var y: float = hy * side
		st.set_normal(up); st.set_uv(Vector2(0.5, 0.5)); st.add_vertex(Vector3(0, y, 0))
		for i in n:
			var p := outline[i]
			st.set_normal(up); st.set_uv(Vector2(0.5 + p.x / size.x, 0.5 + p.y / size.z)); st.add_vertex(Vector3(p.x, y, p.y))
		for i in n:
			var a := 1 + i
			var b := 1 + (i + 1) % n
			if side > 0.0:
				st.add_index(0); st.add_index(a); st.add_index(b)
			else:
				st.add_index(0); st.add_index(b); st.add_index(a)
	if skirt:
		var vcount: int = 2 * (n + 1)
		for i in n:
			var p0 := outline[i]
			var p1 := outline[(i + 1) % n]
			var d := p1 - p0
			var nn := Vector3(d.y, 0.0, -d.x).normalized() * -1.0
			var b0: int = vcount
			vcount += 4
			st.set_normal(nn); st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(p0.x, hy, p0.y))
			st.set_normal(nn); st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(p0.x, -hy, p0.y))
			st.set_normal(nn); st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(p1.x, hy, p1.y))
			st.set_normal(nn); st.set_uv(Vector2(1, 1)); st.add_vertex(Vector3(p1.x, -hy, p1.y))
			st.add_index(b0); st.add_index(b0 + 1); st.add_index(b0 + 2)
			st.add_index(b0 + 2); st.add_index(b0 + 1); st.add_index(b0 + 3)
	st.generate_tangents()
	return st.commit()

## Platte rand (lijst) rond een vlakke pad (review R2-046): boven- en onderkant als ring, met dezelfde buiten- en
## binnenomtrek als de pad ernaast, zodat er geen twee vlakken op elkaar liggen die om de diepte kunnen vechten
## (de zwarte wiggen in het bordvlak waren z-fighting tussen de rand en de vulling, 0,2 mm uit elkaar).
static func flat_frame(size: Vector3, border: float, radius: float, segs := 3, inner_radius := -1.0) -> ArrayMesh:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var hy := size.y * 0.5
	var r1 := clampf(radius, 0.0, minf(hx, hz))
	var ix := maxf(hx - border, 0.0)
	var iz := maxf(hz - border, 0.0)
	var r2 := clampf(inner_radius if inner_radius >= 0.0 else r1 - border, 0.0, minf(ix, iz))
	var outer := _rounded_outline(hx, hz, r1, segs)
	var inner := _rounded_outline(ix, iz, r2, segs)
	var n := outer.size()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for side: float in [1.0, -1.0]:
		var up: Vector3 = Vector3.UP * side
		var y: float = hy * side
		for i in n:
			var a := outer[i]
			var b := outer[(i + 1) % n]
			var c := inner[(i + 1) % n]
			var d := inner[i]
			var pts := [a, b, c, d]
			for p in pts:
				st.set_normal(up); st.set_uv(Vector2(0.5 + p.x / size.x, 0.5 + p.y / size.z)); st.add_vertex(Vector3(p.x, y, p.y))
		var base := 0 if side > 0.0 else n * 4
		for i in n:
			var q := base + i * 4
			if side > 0.0:
				st.add_index(q); st.add_index(q + 1); st.add_index(q + 2)
				st.add_index(q); st.add_index(q + 2); st.add_index(q + 3)
			else:
				st.add_index(q); st.add_index(q + 2); st.add_index(q + 1)
				st.add_index(q); st.add_index(q + 3); st.add_index(q + 2)
	# buiten- en binnenrand (dunne zijvlakken)
	var vc := n * 8
	for ring in [[outer, false], [inner, true]]:
		var pts2: PackedVector2Array = ring[0]
		var inward: bool = ring[1]
		for i in n:
			var p0 := pts2[i]
			var p1 := pts2[(i + 1) % n]
			var e := p1 - p0
			var nn := Vector3(e.y, 0.0, -e.x).normalized()
			if not inward:
				nn = -nn
			var b0 := vc
			vc += 4
			st.set_normal(nn); st.set_uv(Vector2(0, 0)); st.add_vertex(Vector3(p0.x, hy, p0.y))
			st.set_normal(nn); st.set_uv(Vector2(0, 1)); st.add_vertex(Vector3(p0.x, -hy, p0.y))
			st.set_normal(nn); st.set_uv(Vector2(1, 0)); st.add_vertex(Vector3(p1.x, hy, p1.y))
			st.set_normal(nn); st.set_uv(Vector2(1, 1)); st.add_vertex(Vector3(p1.x, -hy, p1.y))
			if inward:
				st.add_index(b0); st.add_index(b0 + 2); st.add_index(b0 + 1)
				st.add_index(b0 + 2); st.add_index(b0 + 3); st.add_index(b0 + 1)
			else:
				st.add_index(b0); st.add_index(b0 + 1); st.add_index(b0 + 2)
				st.add_index(b0 + 2); st.add_index(b0 + 1); st.add_index(b0 + 3)
	st.generate_tangents()
	return st.commit()

static func _rounded_outline(hx: float, hz: float, r: float, segs: int) -> PackedVector2Array:
	var o := PackedVector2Array()
	var cs := [Vector2(hx - r, hz - r), Vector2(-(hx - r), hz - r), Vector2(-(hx - r), -(hz - r)), Vector2(hx - r, -(hz - r))]
	var a0 := [0.0, PI * 0.5, PI, PI * 1.5]
	for k in 4:
		for s in segs + 1:
			var a: float = float(a0[k]) + (PI * 0.5) * float(s) / segs
			o.append((cs[k] as Vector2) + Vector2(cos(a), sin(a)) * r)
	return o

## Buis langs een ellips (x = a*sin t, z = b*cos t) op hoogte y.
static func oval_tube(a: float, b: float, r: float, y: float, segs := 160, sides := 16, u_total := 10.0, flat := 1.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in segs + 1:
		var t := TAU * i / segs
		var c := Vector3(a * sin(t), y, b * cos(t))
		var out := Vector3(b * sin(t), 0, a * cos(t)).normalized()
		for j in sides + 1:
			var phi := TAU * j / sides
			var n := out * cos(phi) + Vector3.UP * sin(phi)
			st.set_normal(n)
			st.set_uv(Vector2(float(i) / segs * u_total, float(j) / sides))
			st.add_vertex(c + Vector3(n.x, n.y * flat, n.z) * r)
	for i in segs:
		for j in sides:
			var p := i * (sides + 1) + j
			var q := (i + 1) * (sides + 1) + j
			st.add_index(p)
			st.add_index(p + 1)
			st.add_index(q)
			st.add_index(p + 1)
			st.add_index(q + 1)
			st.add_index(q)
	st.generate_tangents()
	return st.commit()
