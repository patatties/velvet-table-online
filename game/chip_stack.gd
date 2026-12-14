extends Node3D
## Pokerfiches in kolommen per denominatie, met een bedraglabel erboven.

const DENOMS := [100000, 25000, 5000, 1000, 500, 100, 25, 5, 1]
const COLORS := {
	1: Color(0.88, 0.85, 0.76), 5: Color(0.72, 0.10, 0.12), 25: Color(0.10, 0.42, 0.20),
	100: Color(0.07, 0.07, 0.09), 500: Color(0.36, 0.16, 0.50), 1000: Color(0.80, 0.64, 0.22),
	5000: Color(0.10, 0.26, 0.62), 25000: Color(0.85, 0.40, 0.15), 100000: Color(0.75, 0.75, 0.80),
}
const CHIP_R := 0.03
const CHIP_H := 0.0075
const MAX_COLUMN := 14
const MAX_COLUMNS := 8

static var _mesh: CylinderMesh = null
static var _inlay_mesh: CylinderMesh = null
static var _mats := {}
static var _inlay_mats := {}

var amount := 0
var show_label := true
var _label: Label3D
var _holder: Node3D

func _init(p_label := true) -> void:
	show_label = p_label
	_holder = Node3D.new()
	add_child(_holder)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.0022
	_label.font_size = 56
	_label.outline_size = 14
	_label.modulate = Color(1.0, 0.9, 0.62)
	_label.position = Vector3(0, 0.1, 0)
	_label.visible = false
	add_child(_label)

static func _ensure() -> void:
	if _mesh != null:
		return
	_mesh = CylinderMesh.new()
	_mesh.top_radius = CHIP_R
	_mesh.bottom_radius = CHIP_R
	_mesh.height = CHIP_H
	_mesh.radial_segments = 20
	_mesh.rings = 1
	_inlay_mesh = CylinderMesh.new()
	_inlay_mesh.top_radius = CHIP_R * 0.62
	_inlay_mesh.bottom_radius = CHIP_R * 0.62
	_inlay_mesh.height = CHIP_H * 1.04
	_inlay_mesh.radial_segments = 20
	_inlay_mesh.rings = 1
	for d in DENOMS:
		var m := StandardMaterial3D.new()
		m.albedo_color = COLORS[d]
		m.roughness = 0.35
		m.metallic = 0.05
		_mats[d] = m
		var im := StandardMaterial3D.new()
		im.albedo_color = COLORS[d].lerp(Color(0.95, 0.92, 0.85), 0.7)
		im.roughness = 0.4
		_inlay_mats[d] = im

static func breakdown(value: int) -> Array:
	var out: Array = []
	var rest := value
	for d in DENOMS:
		var n: int = rest / d
		if n > 0:
			out.append([d, n])
			rest -= n * d
	return out

func set_amount(value: int) -> void:
	if value == amount and _holder.get_child_count() > 0:
		_update_label()
		return
	amount = value
	_ensure()
	for c in _holder.get_children():
		c.queue_free()
		_holder.remove_child(c)
	var cols: Array = []   # [denom, hoogte]
	for pair in breakdown(value):
		var left: int = pair[1]
		while left > 0:
			var h := mini(left, MAX_COLUMN)
			cols.append([pair[0], h])
			left -= h
	cols = cols.slice(0, MAX_COLUMNS)
	var n := cols.size()
	var per_row := 4
	for k in n:
		var row := k / per_row
		var col_in_row := k % per_row
		var in_this_row := mini(per_row, n - row * per_row)
		var x := (col_in_row - (in_this_row - 1) / 2.0) * (CHIP_R * 2.15)
		var z := row * (CHIP_R * 2.1)
		var denom: int = cols[k][0]
		var height: int = cols[k][1]
		for j in height:
			var mi := MeshInstance3D.new()
			mi.mesh = _mesh
			mi.material_override = _mats[denom]
			mi.position = Vector3(x + _jit(k, j) * 0.0018, CHIP_H * (j + 0.5), z + _jit(k, j + 7) * 0.0018)
			_holder.add_child(mi)
			if j == height - 1:
				var inlay := MeshInstance3D.new()
				inlay.mesh = _inlay_mesh
				inlay.material_override = _inlay_mats[denom]
				mi.add_child(inlay)
	_update_label()

func _jit(a: int, b: int) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0) - 0.5

func _update_label() -> void:
	_label.visible = show_label and amount > 0
	_label.text = format_amount(amount)
	_label.position.y = 0.04 + CHIP_H * MAX_COLUMN * minf(1.0, amount / 400.0) + 0.05

static func format_amount(v: int) -> String:
	var s := str(v)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += "."
		out += s[i]
	return out
