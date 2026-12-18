extends Node3D
## AvatarStudio: een donkere fotostudio met warme sleutel-, vul- en randlichten en een draaiplateau.
## Gebruikt door de character creator, de personagekeuze en de screenshots. Zelfstandig of in een SubViewport.

const UiTheme = preload("res://game/ui_theme.gd")

var camera: Camera3D
var turntable: Node3D            # hierop staat het personage; draaien = rotation.y
var env: Environment
var key: SpotLight3D
var rim_l: SpotLight3D
var rim_r: SpotLight3D
var fill: OmniLight3D
var _cam_target := Vector3(0, 1.0, 0)

func _init() -> void:
	name = "AvatarStudio"

## Zachte donkere vlek voor de contactschaduw onder de schoenen (radiale alfa, zwart).
static func _foot_blob() -> Texture2D:
	var g := Gradient.new()
	g.set_color(0, Color(0.0, 0.0, 0.0, 0.72))
	g.set_color(1, Color(0.0, 0.0, 0.0, 0.0))
	g.add_point(0.55, Color(0.0, 0.0, 0.0, 0.32))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	return t

func build(with_world_env := true) -> void:
	if with_world_env:
		var we := WorldEnvironment.new()
		env = Environment.new()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.035, 0.02, 0.025)
		var sky := Sky.new()
		var psm := ProceduralSkyMaterial.new()
		psm.sky_top_color = Color(0.12, 0.09, 0.10)
		psm.sky_horizon_color = Color(0.55, 0.40, 0.31)
		psm.ground_horizon_color = Color(0.30, 0.21, 0.17)
		psm.ground_bottom_color = Color(0.05, 0.035, 0.03)
		psm.sky_energy_multiplier = 0.9
		sky.sky_material = psm
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.ambient_light_energy = 0.55
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
		env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		env.tonemap_exposure = 1.0
		# geen bloom/halo rond het personage (de oude waarden gaven een witte gloed langs haar en schouders)
		env.glow_enabled = false
		env.glow_intensity = 0.0
		env.glow_bloom = 0.0
		env.ssao_enabled = true
		env.ssao_radius = 0.6
		env.ssao_intensity = 1.4
		we.environment = env
		add_child(we)
	# achterwand: zachte lichtvlek
	var grad := Gradient.new()
	grad.set_color(0, Color(0.105, 0.062, 0.070, 1.0))
	grad.set_color(1, Color(0.0, 0.0, 0.0, 1.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 512
	gt.height = 512
	var wall := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(24, 13)
	wall.mesh = q
	var wm := StandardMaterial3D.new()
	wm.albedo_texture = gt
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	wm.albedo_color = Color(0.9, 0.9, 0.9)
	wall.material_override = wm
	wall.position = Vector3(0, 1.5, 3.4)
	wall.rotation.y = PI
	wall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(wall)
	# draaiplateau (walnoot + messing)
	turntable = Node3D.new()
	turntable.name = "Turntable"
	add_child(turntable)
	var plat := Node3D.new()
	plat.name = "Platform"
	add_child(plat)
	var top := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.85
	cyl.bottom_radius = 0.87
	cyl.height = 0.06
	cyl.radial_segments = 64
	top.mesh = cyl
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.09, 0.045, 0.03)
	wood.roughness = 0.28
	wood.clearcoat_enabled = true
	wood.clearcoat = 0.8
	top.material_override = wood
	top.position = Vector3(0, -0.03, 0)
	plat.add_child(top)
	var rim := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 0.855
	tor.outer_radius = 0.885
	tor.rings = 64
	tor.ring_segments = 8
	rim.mesh = tor
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.86, 0.68, 0.34)
	brass.metallic = 1.0
	brass.roughness = 0.25
	rim.material_override = brass
	rim.position = Vector3(0, -0.004, 0)
	plat.add_child(rim)
	var floor_mesh := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(30, 30)
	floor_mesh.mesh = pl
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.02, 0.012, 0.014)
	fm.roughness = 0.55
	fm.metallic_specular = 0.8
	floor_mesh.material_override = fm
	floor_mesh.position = Vector3(0, -0.062, 0)
	add_child(floor_mesh)
	# review R2-067: contactschaduw onder de schoenen op het plateau (de platformrand was licht en eronder ontbrak
	# een donkere lijn, waardoor de schoenen los van de vloer leken). Kind van de turntable zodat hij meedraait; in de
	# tafelstand zakt de turntable onder de vloer en valt deze schaduw weg.
	var foot_sh := MeshInstance3D.new()
	foot_sh.name = "FootContactShadow"
	var fq := PlaneMesh.new()
	fq.size = Vector2(0.54, 0.40)
	foot_sh.mesh = fq
	var fsmat := StandardMaterial3D.new()
	fsmat.albedo_texture = _foot_blob()
	fsmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fsmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fsmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	foot_sh.material_override = fsmat
	foot_sh.position = Vector3(0, 0.0014, -0.02)
	foot_sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	turntable.add_child(foot_sh)
	# lichten
	key = SpotLight3D.new()
	key.light_color = Color(1.0, 0.88, 0.72)
	key.light_energy = 3.4
	key.spot_range = 9.0
	key.spot_angle = 34.0
	key.spot_attenuation = 0.8
	key.shadow_enabled = true
	key.position = Vector3(-2.2, 3.1, -2.6)
	add_child(key)
	key.look_at_from_position(key.position, Vector3(0, 1.0, 0), Vector3.UP)
	rim_l = SpotLight3D.new()
	rim_l.light_color = Color(0.75, 0.82, 1.0)
	rim_l.light_energy = 2.1
	rim_l.spot_range = 9.0
	rim_l.spot_angle = 16.0
	rim_l.shadow_enabled = false
	add_child(rim_l)
	rim_l.look_at_from_position(Vector3(-2.4, 2.4, 2.6), Vector3(0, 1.1, 0), Vector3.UP)
	rim_r = SpotLight3D.new()
	rim_r.light_color = Color(1.0, 0.82, 0.62)
	rim_r.light_energy = 2.1
	rim_r.spot_range = 9.0
	rim_r.spot_angle = 16.0
	add_child(rim_r)
	rim_r.look_at_from_position(Vector3(2.4, 2.5, 2.6), Vector3(0, 1.1, 0), Vector3.UP)
	fill = OmniLight3D.new()
	fill.light_color = Color(1.0, 0.9, 0.85)
	fill.light_energy = 1.4
	fill.omni_range = 8.0
	fill.position = Vector3(1.4, 1.5, -2.4)
	add_child(fill)
	camera = Camera3D.new()
	camera.fov = 30.0
	camera.near = 0.05
	camera.far = 40.0
	add_child(camera)
	frame_full()
	camera.current = true

## hele figuur (staand)
func frame_full(angle := 0.0) -> void:
	_cam_target = Vector3(0, 0.92, 0)
	camera.position = Vector3(0, 1.1, -5.2)
	camera.look_at(_cam_target, Vector3.UP)

## buste: hoofd en schouders
func frame_bust() -> void:
	_cam_target = Vector3(0, 1.42, 0)
	camera.position = Vector3(0, 1.45, -2.35)
	camera.look_at(_cam_target, Vector3.UP)

func frame_portrait() -> void:
	_cam_target = Vector3(0, 1.56, 0)
	camera.position = Vector3(0, 1.58, -1.15)
	camera.look_at(_cam_target, Vector3.UP)

func frame_wide(width: float) -> void:
	_cam_target = Vector3(0, 0.95, 0)
	camera.fov = 28.0
	camera.position = Vector3(0, 1.1, -width * 1.9)
	camera.look_at(_cam_target, Vector3.UP)
