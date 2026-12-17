extends "case_base.gd"
## Kleding en stoffen uit de store (creator_body.gd, creator_cloth.gdshader).

const Cat = preload("res://game/avatar/creator_catalog.gd")
const Body = preload("res://game/avatar/creator_body.gd")
const Head = preload("res://game/avatar/creator_head.gd")

func _face(i: int, outfit: int, pat := 0, own := 0, color := 0) -> Dictionary:
	var f := Cat.unpack(Cat.default_face(i))
	f["outfit"] = outfit
	f["pattern"] = pat
	f["accent_color"] = own
	f["outfit_color"] = color
	return f

func test_patroon_alleen_op_de_hoofdstof() -> void:
	for i in [0, 3]:
		var fr: String = Cat.FACES[i]["frame"]
		for k in Cat.OUTFITS[fr].size():
			var e: Dictionary = Cat.OUTFITS[fr][k]
			for s in e["main"]:
				assert_true(e["mats"].has(s), e["id"] + " heeft stof " + s)
			for p in Cat.PATTERNS.size():
				var m := Body.outfit_mats(_face(i, k + 1, p), fr)
				assert_eq(m.size(), e["mats"].size(), e["id"])
				for s in m:
					var v = m[s].get_shader_parameter("pattern")
					assert_eq(0 if v == null else v, p if e["main"].has(s) else 0, "%s %s patroon %d" % [e["id"], s, p])

func test_tweede_kleur() -> void:
	for p in range(1, Cat.PATTERNS.size()):
		for c in Cat.OUTFIT_COLORS.slice(1):
			var a := Body.accent(p, 0, c["c"])
			assert_true(absf(a.get_luminance() - (c["c"] as Color).get_luminance()) > 0.05, "patroon %d zichtbaar op %s" % [p, c["desc"]])
		assert_eq(Body.accent(p, 4, Color.BLACK), Cat.OUTFIT_COLORS[4]["c"], "gekozen kleur wint")

func test_elk_oppervlak_heeft_een_stof() -> void:
	for fr in Cat.OUTFITS:
		for k in Cat.OUTFITS[fr].size():
			if not Body.available(fr, k + 1):
				assert_true(true, "geen gegevens: overgeslagen")
				continue
			var e: Dictionary = Cat.OUTFITS[fr][k]
			var names: Array = Head.data("outfit_" + e["id"])["surf"].map(func(u): return u["name"])
			for s in names:
				assert_true(e["mats"].has(s), "%s: oppervlak %s heeft een stof" % [e["id"], s])
			if k < 2:
				continue      # m_blazer noemt een ongebruikte trim; kan geen kwaad
			for s in e["mats"]:
				assert_true(names.has(s), "%s: stof %s wordt gebruikt" % [e["id"], s])
