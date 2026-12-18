extends RefCounted
## Hulpmiddelen voor de omgeving: Poly Haven-modellen (CC0) laden en plaatsen, en eigen eenvoudige
## draaimodellen (glazen, flessen, kaarsen) maken.

const MeshUtil = preload("res://game/mesh_util.gd")
const DIR := "res://assets/environment/models/"
static var _scenes := {}
static var _meshes := {}

static func _hook() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree != null and tree.root != null and not _scenes.has("_hooked"):
		_scenes["_hooked"] = true
		tree.root.tree_exiting.connect(func():
			_scenes.clear()
			_meshes.clear(), CONNECT_ONE_SHOT)

static func _scene(id: String) -> PackedScene:
	if _scenes.has(id):
		return _scenes[id]
	_hook()
	var ps: PackedScene = null
	for f in DirAccess.get_files_at(DIR + id):
		if f.ends_with(".gltf"):
			ps = load(DIR + id + "/" + f)
	_scenes[id] = ps
	return ps

## Instantie van een Poly Haven-model. `keep` = alleen deze kindknopen houden (bv. één variant uit een set);
## die worden naar de oorsprong verschoven. `vis_end` = zichtbaarheidsafstand (0 = altijd).
static func model(id: String, keep: Array = [], shadows := true, vis_end := 0.0) -> Node3D:
	var ps := _scene(id)
	if ps == null:
		return Node3D.new()
	var n: Node3D = ps.instantiate()
	if not keep.is_empty():
		var anchor := Vector3.INF
		for c in n.get_children():
			var hit := false
			for k in keep:
				if String(c.name).ends_with(k):
					hit = true
			if not hit:
				n.remove_child(c)
				c.queue_free()
			elif anchor == Vector3.INF:
				anchor = (c as Node3D).position
		if anchor != Vector3.INF:
			for c in n.get_children():
				(c as Node3D).position -= Vector3(anchor.x, 0.0, anchor.z)
	for g in n.find_children("*", "GeometryInstance3D", true, false):
		var gi := g as GeometryInstance3D
		gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if vis_end > 0.0:
			gi.visibility_range_end = vis_end
			gi.visibility_range_end_margin = vis_end * 0.1
			gi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	return n

static func place(parent: Node, n: Node3D, pos: Vector3, yaw_deg := 0.0, scl := 1.0) -> Node3D:
	n.position = pos
	n.rotation_degrees.y = yaw_deg
	n.scale = Vector3.ONE * scl
	parent.add_child(n)
	return n

static func mi(parent: Node, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot_deg := Vector3.ZERO, scl := Vector3.ONE, shadows := true) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = pos
	m.rotation_degrees = rot_deg
	m.scale = scl
	if not shadows:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(m)
	return m

static func box(size: Vector3) -> BoxMesh:
	var b := BoxMesh.new()
	b.size = size
	return b

static func cyl(r: float, h: float, seg := 24, r_top := -1.0) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r if r_top < 0.0 else r_top
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c

static func cached(key: String, maker: Callable) -> Mesh:
	if not _meshes.has(key):
		_hook()
		_meshes[key] = maker.call()
	return _meshes[key]

## Glas met wanddikte (dubbelwandig profiel). kind: tumbler, coupe, flute, wine, highball
static func glass_mesh(kind: String) -> Mesh:
	return cached("glass_" + kind, func():
		var p: PackedVector2Array
		match kind:
			"tumbler":
				p = PackedVector2Array([Vector2(0, 0), Vector2(0.036, 0), Vector2(0.038, 0.004), Vector2(0.041, 0.088), Vector2(0.0385, 0.088), Vector2(0.0355, 0.016), Vector2(0.0, 0.016)])
			"highball":
				p = PackedVector2Array([Vector2(0, 0), Vector2(0.03, 0), Vector2(0.031, 0.004), Vector2(0.033, 0.15), Vector2(0.031, 0.15), Vector2(0.029, 0.01), Vector2(0.0, 0.01)])
			"coupe":
				p = PackedVector2Array([Vector2(0, 0), Vector2(0.034, 0), Vector2(0.034, 0.003), Vector2(0.006, 0.008), Vector2(0.004, 0.09), Vector2(0.03, 0.1), Vector2(0.05, 0.118), Vector2(0.052, 0.13), Vector2(0.050, 0.13), Vector2(0.046, 0.12), Vector2(0.0, 0.103)])
			"flute":
				p = PackedVector2Array([Vector2(0, 0), Vector2(0.032, 0), Vector2(0.032, 0.003), Vector2(0.004, 0.008), Vector2(0.0035, 0.1), Vector2(0.02, 0.115), Vector2(0.03, 0.2), Vector2(0.032, 0.235), Vector2(0.030, 0.235), Vector2(0.028, 0.2), Vector2(0.0, 0.112)])
			_: # wijnglas
				p = PackedVector2Array([Vector2(0, 0), Vector2(0.036, 0), Vector2(0.036, 0.003), Vector2(0.005, 0.008), Vector2(0.004, 0.09), Vector2(0.035, 0.11), Vector2(0.046, 0.15), Vector2(0.036, 0.205), Vector2(0.034, 0.205), Vector2(0.043, 0.15), Vector2(0.0, 0.098)])
		return MeshUtil.lathe(p, 28))

## Vulling van een glas (bovenvlak + wand), passend bij glass_mesh.
static func fill_mesh(kind: String, level: float) -> Mesh:
	return cached("fill_%s_%s" % [kind, level], func():
		var p: PackedVector2Array
		match kind:
			"tumbler":
				var r := lerpf(0.0355, 0.0385, level)
				p = PackedVector2Array([Vector2(0, 0.0165), Vector2(0.0353, 0.0165), Vector2(r - 0.0005, 0.016 + 0.07 * level), Vector2(0, 0.016 + 0.07 * level)])
			"highball":
				p = PackedVector2Array([Vector2(0, 0.0105), Vector2(0.0288, 0.0105), Vector2(0.0303, 0.01 + 0.13 * level), Vector2(0, 0.01 + 0.13 * level)])
			"coupe":
				var y := 0.103 + 0.02 * level
				p = PackedVector2Array([Vector2(0, 0.1035), Vector2(lerpf(0.01, 0.045, level), y), Vector2(0, y)])
			"flute":
				var y2 := 0.113 + 0.1 * level
				p = PackedVector2Array([Vector2(0, 0.1125), Vector2(0.0195, 0.118), Vector2(lerpf(0.02, 0.0275, level), y2), Vector2(0, y2)])
			_:
				var y3 := 0.1 + 0.04 * level
				p = PackedVector2Array([Vector2(0, 0.0985), Vector2(0.03, 0.11), Vector2(lerpf(0.035, 0.042, level), y3), Vector2(0, y3)])
		return MeshUtil.lathe(p, 24))

## Dunne rand van het glas (review R2-052): vangt licht zodat de bovenrand te volgen is tegen de achtergrond.
## Maten passen bij glass_mesh: [straal van de rand, hoogte van de rand].
static func rim_mesh(kind: String) -> Mesh:
	return cached("rim_" + kind, func():
		var r := 0.034
		var y := 0.205
		match kind:
			"tumbler": r = 0.041; y = 0.088
			"highball": r = 0.033; y = 0.150
			"coupe": r = 0.050; y = 0.130
			"flute": r = 0.030; y = 0.235
			_: r = 0.034; y = 0.205
		var e := r * 0.92
		var p := PackedVector2Array([Vector2(e, y - 0.0016), Vector2(r, y - 0.0012), Vector2(r + 0.0004, y - 0.0002),
			Vector2(r, y + 0.0010), Vector2(e, y + 0.0016)])
		return MeshUtil.lathe(p, 28))

## Fles (champagne/wijn/sterke drank) als eenvoudig draaimodel.
static func bottle_mesh(kind: String) -> Mesh:
	return cached("bottle_" + kind, func():
		var p: PackedVector2Array
		match kind:
			"champagne":
				p = PackedVector2Array([Vector2(0, 0.012), Vector2(0.035, 0), Vector2(0.044, 0.006), Vector2(0.045, 0.2), Vector2(0.036, 0.25), Vector2(0.016, 0.29), Vector2(0.015, 0.33), Vector2(0.018, 0.335), Vector2(0.0, 0.34)])
			"decanter":
				p = PackedVector2Array([Vector2(0, 0), Vector2(0.075, 0), Vector2(0.078, 0.01), Vector2(0.08, 0.15), Vector2(0.06, 0.19), Vector2(0.022, 0.205), Vector2(0.02, 0.24), Vector2(0.026, 0.245), Vector2(0.0, 0.25)])
			"stopper":
				p = PackedVector2Array([Vector2(0, 0.24), Vector2(0.012, 0.24), Vector2(0.012, 0.25), Vector2(0.035, 0.27), Vector2(0.03, 0.31), Vector2(0.0, 0.32)])
			_:
				p = PackedVector2Array([Vector2(0, 0), Vector2(0.035, 0), Vector2(0.037, 0.005), Vector2(0.037, 0.2), Vector2(0.03, 0.235), Vector2(0.013, 0.26), Vector2(0.013, 0.3), Vector2(0.0, 0.3)])
		return MeshUtil.lathe(p, 28))

## Buis langs een pad (touw, kabel, leuning). Eenvoudig: rotatie-minimaliserend frame.
static func tube(pts: PackedVector3Array, r: float, sides := 8, u_per_m := 4.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := pts.size()
	var up := Vector3.UP
	var t0 := (pts[1] - pts[0]).normalized()
	if absf(t0.dot(up)) > 0.9:
		up = Vector3.RIGHT
	var nrm := t0.cross(up).normalized()
	var acc := 0.0
	for i in n:
		var t: Vector3
		if i == 0:
			t = (pts[1] - pts[0]).normalized()
		elif i == n - 1:
			t = (pts[n - 1] - pts[n - 2]).normalized()
		else:
			t = (pts[i + 1] - pts[i - 1]).normalized()
		nrm = (nrm - t * nrm.dot(t)).normalized()
		var bin := t.cross(nrm)
		if i > 0:
			acc += pts[i].distance_to(pts[i - 1])
		for s in sides + 1:
			var a := TAU * s / sides
			var dir := nrm * cos(a) + bin * sin(a)
			st.set_normal(dir)
			st.set_uv(Vector2(float(s) / sides, acc * u_per_m))
			st.add_vertex(pts[i] + dir * r)
	for i in n - 1:
		for s in sides:
			var p := i * (sides + 1) + s
			var q := p + sides + 1
			for idx in [p, q, p + 1, p + 1, q, q + 1]:
				st.add_index(idx)
	st.generate_tangents()
	return st.commit()

## Doorhangende lijn (kettinglijn benaderd met een parabool) van a naar b met `sag` meter doorhang.
static func catenary(a: Vector3, b: Vector3, sag: float, n := 24) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / n
		out.append(a.lerp(b, t) + Vector3.DOWN * sag * 4.0 * t * (1.0 - t))
	return out
