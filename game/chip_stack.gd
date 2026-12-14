extends Node3D
## Pokerfiches in kolommen per denominatie, met een bedraglabel erboven.

const DENOMS := [100000, 25000, 5000, 1000, 500, 100, 25, 5, 1]
const COLORS := {
	1: Color(0.88, 0.85, 0.76), 5: Color(0.72, 0.10, 0.12), 25: Color(0.10, 0.42, 0.20),
	100: Color(0.07, 0.07, 0.09), 500: Color(0.36, 0.16, 0.50), 1000: Color(0.80, 0.64, 0.22),
	5000: Color(0.10, 0.26, 0.62), 25000: Color(0.85, 0.40, 0.15), 100000: Color(0.75, 0.75, 0.80),
}
const MeshUtil = preload("mesh_util.gd")
const Mats = preload("materials.gd")
const CHIP_R := 0.0195          # echte fiche: 39 mm
const CHIP_H := 0.0034          # 3,4 mm dik
const MAX_COLUMN := 20          # casino: kolommen van 20
const MAX_COLUMNS := 8
const PER_ROW := 4
const EMBLEM := "res://assets/brand/chip_emblem.png"   # wit masker van het embleem (tools/brand/make_brand.gd)

static var _mesh: ArrayMesh = null
static var _mats := {}

var amount := 0
var show_label := true
var label_muted := false        # tijdelijk geen label (inzet onderweg naar de pot); weer aan bij de volgende set_amount
var pile := false               # pot: stapels los door elkaar in plaats van in een nette rij
var _height := 0.0
var _label: Label3D
var _holder: Node3D

func _init(p_label := true) -> void:
	show_label = p_label
	_holder = Node3D.new()
	add_child(_holder)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	# inzetbedrag: altijd even groot op het scherm (fixed_size), vet met een donkere rand, leesbaar vanuit elke camera
	_label.fixed_size = true
	_label.pixel_size = 0.00075
	_label.font = Mats.serif_bold()
	_label.font_size = 44
	_label.outline_size = 16
	_label.outline_modulate = Color(0.06, 0.03, 0.02, 0.92)
	_label.modulate = Color(1.0, 0.9, 0.62)
	_label.position = Vector3(0, 0.1, 0)
	_label.visible = false
	add_child(_label)

static func _ensure() -> void:
	if _mesh != null:
		return
	var R := CHIP_R
	var H := CHIP_H
	var b := H * 0.22
	var prof := PackedVector2Array([
		Vector2(0, H * 0.5), Vector2(R - b, H * 0.5), Vector2(R - b, H * 0.5), Vector2(R, H * 0.5 - b),
		Vector2(R, H * 0.5 - b), Vector2(R, -H * 0.5 + b), Vector2(R, -H * 0.5 + b), Vector2(R - b, -H * 0.5),
		Vector2(R - b, -H * 0.5), Vector2(0, -H * 0.5)])
	prof.reverse()   # profielen lopen tegen de klok in (onderzijde, buitenrand, bovenzijde)
	_mesh = MeshUtil.lathe(prof, 40)
	var emblem: Texture2D = load(EMBLEM) if ResourceLoader.exists(EMBLEM) else null
	for d in DENOMS:
		var m := ShaderMaterial.new()
		m.shader = load("res://game/shaders/chip.gdshader")
		var base: Color = COLORS[d]
		m.set_shader_parameter("base_color", base)
		m.set_shader_parameter("stripe_color", Color(0.93, 0.91, 0.85) if base.get_luminance() < 0.7 else Color(0.2, 0.18, 0.2))
		m.set_shader_parameter("inlay_color", base.lerp(Color(0.95, 0.92, 0.85), 0.72))
		m.set_shader_parameter("chip_radius", CHIP_R)
		if emblem != null:
			m.set_shader_parameter("emblem_tex", emblem)
			m.set_shader_parameter("has_emblem", true)
		_mats[d] = m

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
	label_muted = false
	if value == amount and _holder.get_child_count() > 0:
		_update_label()
		return
	amount = value
	_ensure()
	for c in _holder.get_children():
		c.queue_free()
		_holder.remove_child(c)
	_height = 0.0
	if value <= 0:
		_update_label()
		return
	var cols: Array = []   # [denom, hoogte]
	for pair in display_breakdown(value):
		var left: int = pair[1]
		while left > 0:
			var h := mini(left, MAX_COLUMN)
			cols.append([pair[0], h])
			left -= h
	cols = cols.slice(0, MAX_COLUMNS)
	var n := cols.size()
	# kolommen in rijen van PER_ROW naast elkaar, volgende rij ervoor (-z = naar het midden van de tafel)
	var per_row := mini(n, PER_ROW)
	var xf_by_denom := {}
	for k in n:
		var row := k / per_row
		var col_in_row := k % per_row
		var in_this_row := mini(per_row, n - row * per_row)
		var x := (col_in_row - (in_this_row - 1) / 2.0) * (CHIP_R * 2.08)
		var z := -row * (CHIP_R * 2.06)
		if pile:
			# pot: nette kolommen per waarde, net niet in het gelid (zoals de dealer ze bij elkaar schuift)
			x += _jit(k, 31) * CHIP_R * 0.25
			z += _jit(k, 47) * CHIP_R * 0.25 + (n / per_row) * CHIP_R
		var denom: int = cols[k][0]
		var height: int = cols[k][1]
		_height = maxf(_height, CHIP_H * height)
		if not xf_by_denom.has(denom):
			xf_by_denom[denom] = []
		for j in height:
			var lean := 0.0007 if pile else 0.0004
			var p := Vector3(x + _jit(k, j) * lean * 2.0, CHIP_H * (j + 0.5), z + _jit(k, j + 7) * lean * 2.0)
			xf_by_denom[denom].append(Transform3D(Basis(Vector3.UP, _jit(k + 3, j + 11) * TAU), p))
	for denom in xf_by_denom:
		var list: Array = xf_by_denom[denom]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh
		mm.instance_count = list.size()
		for q in list.size():
			mm.set_instance_transform(q, list[q])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = _mats[denom]
		_holder.add_child(mmi)
	_update_label()

## Aantallen per denominatie zoals een echte stapel eruitziet. Begint bij zo weinig mogelijk fiches (breakdown()) en wisselt
## dan steeds een fiche van de grootste waarde om in kleinere (zoals een speler kleingeld heeft), tot het aantal fiches
## past bij het bedrag: het aantal groeit zichtbaar mee (logaritmisch: 35 ~ 19 fiches, 1.000 ~ 34, 20.000 ~ 47) en de
## stapel bestaat uit een paar kleuren. Hoogstens MAX_COLUMNS kolommen van MAX_COLUMN.
static func display_breakdown(value: int) -> Array:
	if value <= 0:
		return []
	var counts := {}
	for pair in breakdown(value):
		counts[pair[0]] = pair[1]
	var target := clampi(int(round(4.0 + 10.0 * log(float(value)) / log(10.0))), 1, MAX_COLUMN * MAX_COLUMNS)
	for _guard in 400:
		var total := 0
		for d in counts:
			total += counts[d]
		var big := -1
		for d in DENOMS:
			if d > DENOMS[-1] and counts.get(d, 0) > 0:
				big = d
				break
		if big < 0:
			break
		var change := breakdown_below(big)
		var add := 0
		for pair in change:
			add += pair[1]
		if total - 1 + add > target:
			break
		var trial := counts.duplicate()
		trial[big] -= 1
		if trial[big] == 0:
			trial.erase(big)
		for pair in change:
			trial[pair[0]] = trial.get(pair[0], 0) + pair[1]
		var cols := 0
		for d in trial:
			cols += ceili(trial[d] / float(MAX_COLUMN))
		if cols > MAX_COLUMNS:
			break
		counts = trial
	var out: Array = []
	for d in DENOMS:
		if counts.get(d, 0) > 0:
			out.append([d, counts[d]])
	return out

## Wisselgeld voor één fiche van waarde `d` in de eerstvolgende kleinere waarden (bv. 25 -> 5 x 5, 1000 -> 2 x 500).
static func breakdown_below(d: int) -> Array:
	var out: Array = []
	var rest := d
	for e in DENOMS:
		if e >= d:
			continue
		var n: int = rest / e
		if n > 0:
			out.append([e, n])
			rest -= n * e
	return out

func _jit(a: int, b: int) -> float:
	return fposmod(sin(a * 12.9898 + b * 78.233) * 43758.5453, 1.0) - 0.5

func _update_label() -> void:
	_label.visible = show_label and amount > 0 and not label_muted
	_label.text = format_amount(amount)
	_label.position.y = _height + 0.045

## Label meteen verbergen (bv. zodra de inzet naar de pot schuift).
func mute_label() -> void:
	label_muted = true
	if _label != null:
		_update_label()

static func format_amount(v: int) -> String:
	var s := str(v)
	var out := ""
	for i in s.length():
		if i > 0 and (s.length() - i) % 3 == 0:
			out += ","
		out += s[i]
	return out
