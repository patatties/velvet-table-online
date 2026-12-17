extends RefCounted
## Bouwstenen voor de binnenstages (penthouse, Monte Carlo): gebouwen met meter-UV's voor de skyline-shader,
## stofdeeltjes in het licht en wat kleine helpers.

const MeshUtil = preload("res://game/mesh_util.gd")
const EM = preload("res://game/env/env_mats.gd")

## Doos met UV's in meters op de zijvlakken (u = horizontale lengte, v = hoogte). Voor het skyline-shader:
## de raampjes hebben daardoor overal dezelfde maat, ongeacht de grootte van het gebouw.
static func uv_box(size: Vector3) -> ArrayMesh:
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var h := size.y
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [normaal, punt linksonder, punt rechtsonder, punt rechtsboven, breedte, hoogte]
	var faces := [
		[Vector3(0, 0, 1), Vector3(-hx, 0, hz), Vector3(hx, 0, hz), Vector3(hx, h, hz), size.x],
		[Vector3(0, 0, -1), Vector3(hx, 0, -hz), Vector3(-hx, 0, -hz), Vector3(-hx, h, -hz), size.x],
		[Vector3(1, 0, 0), Vector3(hx, 0, hz), Vector3(hx, 0, -hz), Vector3(hx, h, -hz), size.z],
		[Vector3(-1, 0, 0), Vector3(-hx, 0, -hz), Vector3(-hx, 0, hz), Vector3(-hx, h, hz), size.z],
	]
	for f in faces:
		var n: Vector3 = f[0]
		var a: Vector3 = f[1]
		var b: Vector3 = f[2]
		var c: Vector3 = f[3]
		var d := c + (a - b)
		var wdt: float = f[4]
		for v in [[a, Vector2(0, 0)], [b, Vector2(wdt, 0)], [c, Vector2(wdt, h)], [d, Vector2(0, h)]]:
			st.set_normal(n)
			st.set_uv(v[1])
			st.add_vertex(v[0])
	# indices per vlak
	var idx := 0
	for f in faces:
		for tri in [[0, 1, 2], [0, 2, 3]]:
			st.add_index(idx + tri[0])
			st.add_index(idx + tri[1])
			st.add_index(idx + tri[2])
		idx += 4
	# dak (donker, geen ramen)
	for tri in [[Vector3(-hx, h, -hz), Vector3(hx, h, -hz), Vector3(hx, h, hz)], [Vector3(-hx, h, -hz), Vector3(hx, h, hz), Vector3(-hx, h, hz)]]:
		for p in tri:
			st.set_normal(Vector3.UP)
			st.set_uv(Vector2(0, 0))
			st.add_vertex(p)
	var base2 := idx
	for tri in [[0, 1, 2], [3, 4, 5]]:
		for k in tri:
			st.add_index(base2 + k)
	st.generate_tangents()
	return st.commit()

static func city_material(lit := 0.42, energy := 2.4, seed := 0.0, wall := Color(0.012, 0.014, 0.022), win_w := 1.5, floor_h := 1.35, haze := Color(0.07, 0.065, 0.11), far_start := 110.0, far_end := 420.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/city.gdshader")
	m.set_shader_parameter("lit_fraction", lit)
	m.set_shader_parameter("energy", energy)
	m.set_shader_parameter("seed", seed)
	m.set_shader_parameter("wall_color", wall)
	m.set_shader_parameter("win_w", win_w)
	m.set_shader_parameter("floor_h", floor_h)
	m.set_shader_parameter("haze_color", haze)
	m.set_shader_parameter("far_start", far_start)
	m.set_shader_parameter("far_end", far_end)
	return m

## Zwevende stofdeeltjes in een luchtvolume, zacht oplichtend in het licht.
static func dust(parent: Node, center: Vector3, box: Vector3, amount: int, color: Color, size := 0.012, energy := 0.6) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.name = "Dust"
	p.amount = amount
	p.lifetime = 22.0
	p.preprocess = 22.0
	p.randomness = 0.8
	p.local_coords = false
	p.position = center
	p.visibility_aabb = AABB(-box * 0.6, box * 1.2)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = box * 0.5
	pm.direction = Vector3(0.3, 1.0, 0.1)
	pm.spread = 70.0
	pm.initial_velocity_min = 0.01
	pm.initial_velocity_max = 0.045
	pm.gravity = Vector3(0.0, 0.004, 0.0)
	pm.scale_min = 0.5
	pm.scale_max = 1.4
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.06
	pm.turbulence_noise_scale = 1.4
	pm.turbulence_noise_speed = Vector3(0.02, 0.01, 0.02)
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.r, color.g, color.b, 0.0))
	ramp.add_point(0.25, Color(color.r, color.g, color.b, 1.0))
	ramp.add_point(0.75, Color(color.r, color.g, color.b, 1.0))
	ramp.set_color(ramp.get_point_count() - 1, Color(color.r, color.g, color.b, 0.0))
	ramp.set_offset(ramp.get_point_count() - 1, 1.0)
	var gt := GradientTexture1D.new()
	gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	var quad := QuadMesh.new()
	quad.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_color = Color(color.r, color.g, color.b, 0.75)
	mat.albedo_texture = _dot_texture()
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = energy
	mat.disable_receive_shadows = true
	mat.no_depth_test = false
	quad.material = mat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(p)
	return p

static var _dot: GradientTexture2D

static func _dot_texture() -> GradientTexture2D:
	if _dot != null:
		return _dot
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 32
	t.height = 32
	_dot = t
	return _dot
