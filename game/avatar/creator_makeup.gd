extends RefCounted
## CreatorMakeup: zet make-up, sproeten, leeftijd, vlekken en nagellak van een gemaakt gezicht op de huidmaterialen.
## Het tekenen zelf staat in game/shaders/creator_makeup.gdshaderinc. Staat alles op 0, dan blijven de materialen ongemoeid.

const Cat = preload("creator_catalog.gd")

## Van dit hoofd komen de plooien en vlekken van de leeftijd (alle hoofden delen hun UV).
const OLD := "walter"
const FACE_KEYS := ["shadow", "liner", "lip_color", "lip_gloss", "blush", "freckles", "age", "mark"]

## Nagels van een hand in de UV van het lichaam (voor alle lichamen gelijk), pink tot duim: [midden u, v, halve lengte, halve
## breedte, richting van de vingertop]. De andere hand is het spiegelbeeld (u -> 1 - u).
const NAILS := [
	[0.3018, 0.0496, 0.0037, 0.0027, 2.9748],
	[0.2967, 0.0913, 0.0049, 0.0039, 2.6827],
	[0.3150, 0.1268, 0.0048, 0.0039, 2.3401],
	[0.3512, 0.1493, 0.0048, 0.0037, 2.0344],
	[0.4575, 0.1213, 0.0048, 0.0041, 1.1760],
]

static func face(m: ShaderMaterial, f: Dictionary, dir_old: Callable) -> void:
	if not FACE_KEYS.any(func(k): return int(f[k]) > 0):
		return
	m.set_shader_parameter("mk_part", 1)
	for k in ["liner", "blush", "freckles", "age"]:
		if int(f[k]) > 0:
			m.set_shader_parameter("mk_" + k, f[k] / 100.0)
	if int(f["shadow_color"]) > 0 and int(f["shadow"]) > 0:
		m.set_shader_parameter("mk_shadow", f["shadow"] / 100.0)
		m.set_shader_parameter("mk_shadow_color", Cat.SHADOW_COLORS[f["shadow_color"]]["c"])
	if int(f["lip_color"]) > 0:
		m.set_shader_parameter("mk_lip", 1.0)
		m.set_shader_parameter("mk_lip_color", Cat.LIP_COLORS[f["lip_color"]]["c"])
	if int(f["lip_gloss"]) > 0:
		m.set_shader_parameter("mk_gloss", f["lip_gloss"] / 100.0)
	if int(f["age"]) > 0:
		m.set_shader_parameter("mk_age_color", dir_old.call("head_color"))
		m.set_shader_parameter("mk_age_normal", dir_old.call("head_normal"))
	if int(f["mark"]) > 0:
		m.set_shader_parameter("mk_mark", int(f["mark"]))
		m.set_shader_parameter("mk_place", int(f["mark_place"]))

## Huid van armen en handen. Het materiaal is een kopie van dat van het gezicht, dus hier altijd zelf zetten.
static func body(m: ShaderMaterial, f: Dictionary) -> void:
	m.set_shader_parameter("mk_part", 2 if int(f["nails"]) > 0 else 0)
	if int(f["nails"]) == 0:
		return
	var at := PackedVector4Array()
	var dir := PackedFloat32Array()
	for n in NAILS:
		at.append(Vector4(n[0], n[1], n[2], n[3]))
		at.append(Vector4(1.0 - n[0], n[1], n[2], n[3]))
		dir.append(n[4])
		dir.append(PI - n[4])
	m.set_shader_parameter("mk_nail_at", at)
	m.set_shader_parameter("mk_nail_dir", dir)
	m.set_shader_parameter("mk_nail_color", Cat.NAIL_COLORS[f["nails"]]["c"])
	m.set_shader_parameter("mk_nails", 0.45 if Cat.NAIL_COLORS[f["nails"]]["desc"] == "Clear" else 0.96)
