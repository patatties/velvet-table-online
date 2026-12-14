extends Node3D
## Een speelkaart als twee dunne quads (voor- en achterkant) met het gedeelde kaartmateriaal (atlas).
## rotation.z = PI betekent gesloten (voorkant naar beneden).

const CardArt = preload("card_art.gd")

const SIZE := preload("table_dims.gd").CARD_SIZE   # 63 x 88 mm

static var _mesh: QuadMesh = null

var card := -1
var _front: MeshInstance3D
var _back: MeshInstance3D

static func _get_mesh() -> QuadMesh:
	if _mesh == null:
		_mesh = QuadMesh.new()
		_mesh.size = SIZE
	return _mesh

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

## Showdown: winnende kaart licht op (0..1), andere kaarten worden iets donkerder.
func set_glow(g: float) -> void:
	_front.set_instance_shader_parameter("glow", g)

func set_dim(d: float) -> void:
	_front.set_instance_shader_parameter("dim", d)
