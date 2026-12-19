extends Node3D
## Een speelkaart als twee dunne quads (voor- en achterkant) met het gedeelde kaartmateriaal (atlas).
## rotation.z = PI betekent gesloten (voorkant naar beneden).
## Met een zachte contactschaduw op het vilt zolang de kaart (bijna) op tafel ligt (ouder = scheepsruimte).

const CardArt = preload("card_art.gd")
const Dims = preload("table_dims.gd")

const SIZE := Dims.CARD_SIZE   # 63 x 88 mm
const SHADOW_GROW := 1.16      # schaduw iets groter dan de kaart (zachte rand)
const SHADOW_LIFT := 0.035     # hoger dan dit boven het vilt: geen schaduw meer

static var _mesh: QuadMesh = null
static var _shadow_mesh: QuadMesh = null
static var _shadow_mat: ShaderMaterial = null
static var _halo_mesh: QuadMesh = null
static var _halo_mat: ShaderMaterial = null
const HALO_SCALE := 1.7

var card := -1
var table_shadow := true     # uit voor kaarten die niet direct in de scheepsruimte liggen (bv. bovenop de dealerstapel)
var _front: MeshInstance3D
var _back: MeshInstance3D
var _shadow: MeshInstance3D
var _halo: MeshInstance3D

static func _get_mesh() -> QuadMesh:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = SIZE
	return _mesh

static func _get_shadow() -> Array:
	if _shadow_mesh == null:
		_shadow_mesh = QuadMesh.new()
		_shadow_mesh.size = SIZE * SHADOW_GROW
		_shadow_mesh.orientation = PlaneMesh.FACE_Y
		_shadow_mat = ShaderMaterial.new()
		_shadow_mat.shader = load("res://game/shaders/card_shadow.gdshader")
		_shadow_mat.set_shader_parameter("aspect", SIZE.y / SIZE.x)
	return [_shadow_mesh, _shadow_mat]

func _init() -> void:
	var mat := CardArt.material()
	_front = MeshInstance3D.new()
	_front.mesh = _get_mesh()
	_front.rotation.x = -PI / 2.0
	_front.position.y = 0.0007
	_front.material_override = mat
	add_child(_front)
	_back = MeshInstance3D.new()
	_back.mesh = _get_mesh()
	_back.rotation.x = PI / 2.0
	_back.position.y = -0.0007
	_back.material_override = mat
	_back.set_instance_shader_parameter("cell", CardArt.back_cell())
	_back.scale.x = -1.0   # achterkant spiegelen zodat het ontwerp goed staat
	add_child(_back)
	var sh := _get_shadow()
	_shadow = MeshInstance3D.new()
	_shadow.mesh = sh[0]
	_shadow.material_override = sh[1]
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shadow.top_level = true
	_shadow.visible = false
	add_child(_shadow)
	var hl := _get_halo()
	_halo = MeshInstance3D.new()
	_halo.mesh = hl[0]
	_halo.material_override = hl[1]
	_halo.rotation.x = -PI / 2.0
	_halo.position.y = 0.0012
	_halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_halo.visible = false
	add_child(_halo)

func _process(_delta: float) -> void:
	var p := get_parent() as Node3D
	var h := position.y - Dims.TOP_Y
	var on := table_shadow and p != null and is_visible_in_tree() and h < SHADOW_LIFT
	_shadow.visible = on
	if not on:
		return
	var b := Basis(Vector3.UP, rotation.y).scaled(scale)
	# review R2-046: 1,3 mm boven het vilt, boven de vlakke matten (top 0,9 mm) en onder de kaart (2 mm)
	_shadow.global_transform = p.global_transform * Transform3D(b, Vector3(position.x, Dims.TOP_Y + 0.0013, position.z))
	_shadow.set_instance_shader_parameter("fade", clampf(1.0 - h / SHADOW_LIFT, 0.0, 1.0))

func set_card(c: int) -> void:
	card = c
	if c >= 0:
		_front.set_instance_shader_parameter("cell", CardArt.cell_for(c))
		_front.visible = true
	else:
		_front.visible = false

func set_open(open: bool) -> void:
	rotation.z = 0.0 if open else PI

func is_open() -> bool:
	return absf(rotation.z) < 0.01

## PKR-kaartflip: draait om de lange rand (rotation.z) naar open/dicht, licht op en landt plat op het vilt.
## Geeft de tween terug (of null buiten de boom); instant zetten kan met set_open().
func flip_anim(open := true, dur := 0.42, lift := 0.022) -> Tween:
	if not is_inside_tree():
		set_open(open)
		return null
	var dest_y := position.y
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(self, "rotation:z", 0.0 if open else PI, dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	if lift > 0.0:
		var up = func(t: float) -> float:
			return dest_y + lift * sin(clampf(t, 0.0, 1.0) * PI)
		tw.tween_method(up, 0.0, 1.0, dur).set_trans(Tween.TRANS_SINE)
	tw.chain().tween_callback(func():
		rotation.z = 0.0 if open else PI
		position.y = dest_y)
	return tw

## Showdown: winnende kaart licht op (0..1), andere kaarten worden iets donkerder.
func set_glow(g: float) -> void:
	_front.set_instance_shader_parameter("glow", g)
	_halo.set_instance_shader_parameter("glow", g)
	_halo.visible = g > 0.01

func set_dim(d: float) -> void:
	_front.set_instance_shader_parameter("dim", d)

## Afgelegde kaart (muck): gedempt en grauwer, zodat hij zich onderscheidt van een levende hand (review VT-035).
func set_muck(v: float) -> void:
	_front.set_instance_shader_parameter("muck", v)
	_back.set_instance_shader_parameter("muck", v)

static func _get_halo() -> Array:
	if _halo_mesh == null:
		_halo_mesh = QuadMesh.new()
		_halo_mesh.size = SIZE * HALO_SCALE
		_halo_mat = ShaderMaterial.new()
		_halo_mat.shader = load("res://game/shaders/card_halo.gdshader")
		_halo_mat.set_shader_parameter("aspect", SIZE.y / SIZE.x)
		_halo_mat.set_shader_parameter("scale", HALO_SCALE)
		_halo_mat.render_priority = 2
	return [_halo_mesh, _halo_mat]
