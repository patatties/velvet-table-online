extends Node3D
## Een speelkaart als twee dunne quads (voor- en achterkant). rotation.z = PI betekent gesloten (voorkant naar beneden).

const CardArt = preload("card_art.gd")

const SIZE := Vector2(0.125, 0.175)

static var _mesh: QuadMesh = null
static var _back_mat: StandardMaterial3D = null

var card := -1
var _front: MeshInstance3D
var _back: MeshInstance3D

static func _get_mesh() -> QuadMesh:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = SIZE
	return _mesh

static func _mat(tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = tex
	m.albedo_color = Color(0.82, 0.8, 0.76)
	m.roughness = 0.8
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	m.alpha_scissor_threshold = 0.5
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m

func _init() -> void:
	_front = MeshInstance3D.new()
	_front.mesh = _get_mesh()
	_front.rotation.x = -PI / 2.0
	_front.position.y = 0.0007
	add_child(_front)
	_back = MeshInstance3D.new()
	_back.mesh = _get_mesh()
	_back.rotation.x = PI / 2.0
	_back.position.y = -0.0007
	if _back_mat == null:
		_back_mat = _mat(CardArt.back_texture())
	_back.material_override = _back_mat
	add_child(_back)

func set_card(c: int) -> void:
	card = c
	if c >= 0:
		_front.material_override = _mat(CardArt.texture_for(c))
		_front.visible = true
	else:
		_front.visible = false

func set_open(open: bool) -> void:
	rotation.z = 0.0 if open else PI

func is_open() -> bool:
	return absf(rotation.z) < 0.01
