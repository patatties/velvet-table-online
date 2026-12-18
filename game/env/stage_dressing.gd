extends Node3D
## Aankleding die table_view van elke stage vraagt: bijzettafeltjes naast de stoelen (add_seat_side) en
## de kwaliteitspreset (set_quality). Stijl: "modern" (glans, chroom, steen) of "classic" (marmer, messing).
## Hangt onder de stage en schommelt dus mee met de stage-node.

const P = preload("res://game/env/env_props.gd")
const EM = preload("res://game/env/env_mats.gd")
const MeshUtil = preload("res://game/mesh_util.gd")

var style := "modern"
var low := false

func set_quality(q: int) -> void:
	low = q <= 0

func add_seat_side(chair_root: Node3D, idx: int) -> void:
	var root := Node3D.new()
	root.name = "SeatSide"
	# review C64: iets verder opzij en achter de stoel, buiten het armbereik over de rail
	root.position = Vector3(0.68, 0, 0.22)
	chair_root.add_child(root)
	var top_y := 0.625
	if style == "classic":
		# klassiek guéridon: marmeren blad op verguld basement
		var prof := PackedVector2Array([Vector2(0, 0), Vector2(0.17, 0), Vector2(0.17, 0.014), Vector2(0.035, 0.045), Vector2(0.026, 0.58), Vector2(0.0, 0.58)])
		P.mi(root, P.cached("classic_side_base", func(): return MeshUtil.lathe(prof, 32)), EM.brass_polished())
		P.mi(root, P.cyl(0.175, 0.028, 36), _marble_top(), Vector3(0, 0.604, 0))
		P.mi(root, P.cyl(0.178, 0.012, 36), EM.brass_polished(), Vector3(0, 0.584, 0))
	else:
		# modern: slanke metalen poot, donker stenen blad
		var prof2 := PackedVector2Array([Vector2(0, 0), Vector2(0.16, 0), Vector2(0.16, 0.01), Vector2(0.025, 0.028), Vector2(0.02, 0.58), Vector2(0.0, 0.58)])
		P.mi(root, P.cached("modern_side_base", func(): return MeshUtil.lathe(prof2, 28)), EM.metal(Color(0.08, 0.08, 0.09), 0.18, "dark_chrome"))
		P.mi(root, P.cyl(0.19, 0.022, 36), EM.plain(Color(0.05, 0.045, 0.04), 0.12, 0.0, "stone_top"), Vector3(0, 0.595, 0))
		P.mi(root, P.cyl(0.195, 0.006, 36), EM.metal(Color(0.08, 0.08, 0.09), 0.18, "dark_chrome"), Vector3(0, 0.582, 0))
	var top := top_y
	P.mi(root, P.cyl(0.05, 0.006, 24), EM.plain(Color(0.1, 0.06, 0.04), 0.55, 0.0, "coaster"), Vector3(0.02, top + 0.003, 0.0), Vector3.ZERO, Vector3.ONE, false)
	if style == "classic":
		var drinks_c := [
			["coupe", Color(0.95, 0.85, 0.5, 0.55), 0.8, false],
			["wine", Color(0.35, 0.03, 0.06, 0.9), 0.6, false],
			["flute", Color(0.95, 0.86, 0.5, 0.5), 0.75, false],
			["tumbler", Color(0.55, 0.26, 0.05, 0.75), 0.4, true],
			["coupe", Color(0.95, 0.85, 0.5, 0.55), 0.8, false],
			["wine", Color(0.35, 0.03, 0.06, 0.9), 0.6, false],
		]
		var dc: Array = drinks_c[idx % drinks_c.size()]
		_glass(root, dc[0], Vector3(0.02, top + 0.006, 0.0), dc[1], dc[2], dc[3])
	else:
		var drinks_m := [
			["tumbler", Color(0.55, 0.26, 0.05, 0.75), 0.4, true],
			["highball", Color(0.85, 0.9, 0.8, 0.35), 0.7, true],
			["coupe", Color(0.95, 0.85, 0.5, 0.55), 0.8, false],
			["tumbler", Color(0.6, 0.3, 0.06, 0.75), 0.3, true],
			["flute", Color(0.95, 0.86, 0.5, 0.5), 0.75, false],
			["highball", Color(0.85, 0.9, 0.8, 0.35), 0.7, true],
		]
		var dm: Array = drinks_m[idx % drinks_m.size()]
		_glass(root, dm[0], Vector3(0.02, top + 0.006, 0.0), dm[1], dm[2], dm[3])

func _marble_top() -> Material:
	if EM._cache.has("side_marble"):
		return EM._cache["side_marble"]
	EM._hook()
	var m := ShaderMaterial.new()
	m.shader = load("res://game/shaders/marble.gdshader")
	m.set_shader_parameter("base_color", Color(0.74, 0.69, 0.6))
	m.set_shader_parameter("vein_color", Color(0.32, 0.28, 0.24))
	m.set_shader_parameter("scale", 2.5)
	m.set_shader_parameter("vein_strength", 0.55)
	EM._cache["side_marble"] = m
	return m

func _glass(parent: Node3D, kind: String, pos: Vector3, drink: Color, level: float, ice := false) -> void:
	var g := P.mi(parent, P.glass_mesh(kind), EM.clear_glass(), pos, Vector3.ZERO, Vector3.ONE, false)
	g.name = "Glass"
	# review R2-052: dunne lichte rand boven op het glas, zodat de rand te volgen is als het glas meegaat
	P.mi(parent, P.rim_mesh(kind), EM.clear_glass(Color(0.94, 0.97, 1.0, 0.42)), pos, Vector3.ZERO, Vector3.ONE, false)
	if level > 0.0 and drink.a > 0.0:
		P.mi(parent, P.fill_mesh(kind, level), EM.liquid(drink), pos, Vector3.ZERO, Vector3.ONE, false)
		if ice:
			var cube := P.cached("ice", func(): return MeshUtil.rounded_box(Vector3(0.026, 0.026, 0.026), 0.005, 2))
			var ice_m := EM.clear_glass(Color(0.9, 0.95, 1.0, 0.35))
			for k in 2:
				P.mi(parent, cube, ice_m, pos + Vector3(-0.01 + k * 0.02, 0.016 + 0.07 * level - 0.008, 0.005 - k * 0.01), Vector3(20 * k, 30 + 25 * k, 10), Vector3.ONE, false)
