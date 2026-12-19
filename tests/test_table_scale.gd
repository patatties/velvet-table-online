extends "case_base.gd"
## Tafel, kaarten en fiches op echte maat (zie game/table_dims.gd en work/notes/referentie-pkr.md).

const Dims = preload("res://game/table_dims.gd")
const CardNode = preload("res://game/card_node.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const RbRig = preload("res://game/avatar/rocketbox_rig.gd")

func test_tafel_is_een_pkr_ovaal() -> void:
	# PKR-stand (implementatieplan §0.2): ovale teeal vilten tafel 1,65 x 1,30 m, hoogte 0,74 m, dikke rand 0,13 m
	var w := 2.0 * (Dims.A + Dims.RAIL_R)
	var d := 2.0 * (Dims.B + Dims.RAIL_R)
	assert_true(w >= 1.60 and w <= 1.70, "lengte 1,60-1,70 m (%.2f)" % w)
	assert_true(d >= 1.25 and d <= 1.35, "breedte 1,25-1,35 m (%.2f)" % d)
	assert_true(w > d, "ovaal: langer dan breed")
	var rail_top := Dims.rail_top()
	assert_true(rail_top >= 0.76 and rail_top <= 0.80, "bovenkant rand 0,76-0,80 m (%.3f)" % rail_top)
	assert_true(absf(Dims.TOP_Y - 0.74) < 0.02, "vilt op tafelhoogte 0,74 m (%.3f)" % Dims.TOP_Y)
	assert_true(Dims.RAIL_R * 2.0 >= 0.12 and Dims.RAIL_R * 2.0 <= 0.14, "rand 12-14 cm breed (%.3f)" % (Dims.RAIL_R * 2.0))
	assert_true(Dims.TOP_Y < rail_top and Dims.TOP_Y > rail_top - 0.08, "vilt net onder de rand")
	assert_true(Dims.SEAT_TOP >= 0.45 and Dims.SEAT_TOP <= 0.50, "zitting 0,45-0,50 m")
	assert_eq(RbRig.SEAT_TOP, Dims.SEAT_TOP, "personages zitten op de echte zitting")
	assert_eq(Dims.SEAT_SLOTS, 8, "acht fysieke stoelposities (2-6 bezet)")

func test_speler_zit_dicht_aan_tafel() -> void:
	# afstand van het bekken (iets achter het midden van de stoel) tot de buitenkant van de rand
	var gap: float = Dims.SEAT_RIM - Dims.RAIL_R + 0.075
	assert_true(gap > 0.2 and gap < 0.4, "bekken 20-40 cm van de rand (%.2f)" % gap)
	assert_true(Dims.TABLE_UNDER > Dims.SEAT_TOP + 0.15, "dijen passen onder de tafel")

func test_kaarten_en_fiches_op_echte_maat() -> void:
	assert_true(CardNode.SIZE.is_equal_approx(Vector2(0.063, 0.088)), "pokerkaart 63 x 88 mm")
	assert_true(absf(ChipStack.CHIP_R * 2.0 - 0.039) < 0.0015, "fiche 39 mm")
	assert_true(ChipStack.CHIP_H > 0.003 and ChipStack.CHIP_H < 0.0036, "fiche ~3,3 mm dik")

func test_stapels_zien_eruit_als_echte_stapels() -> void:
	# een stack van 965 bestaat uit tientallen fiches in kolommen van hoogstens 20, niet uit vijf losse fiches
	for v in [175, 965, 3075, 25000, 1234567]:
		var total := 0
		var cols := 0
		for pair in ChipStack.display_breakdown(v):
			total += pair[0] * pair[1]
			cols += ceili(pair[1] / float(ChipStack.MAX_COLUMN))
		assert_eq(total, v, "waarde klopt (%d)" % v)
		if v < 100000:
			assert_true(cols <= ChipStack.MAX_COLUMNS, "past in %d kolommen (%d)" % [ChipStack.MAX_COLUMNS, v])
	var n := 0
	for pair in ChipStack.display_breakdown(965):
		n += pair[1]
	assert_true(n >= 20, "965 = minstens 20 fiches (%d)" % n)

func test_stapels_groeien_met_het_bedrag() -> void:
	# tot het plafond (MAX_COLUMN x MAX_COLUMNS) meer fiches; daarboven hogere waarden (zie test_win_chips.gd)
	var prev := 0
	for v in [35, 350, 1000, 2000, 3500]:
		var n := 0
		for pair in ChipStack.display_breakdown(v):
			n += pair[1]
		assert_true(n > prev, "%d: meer fiches dan een kleiner bedrag (%d <= %d)" % [v, n, prev])
		prev = n

func test_tafel_en_stoelen_per_aantal_spelers() -> void:
	# Eén vaste PKR-tafel (1,65 x 1,30 m) met 8 fysieke stoelposities; bij 2-6 spelers zijn de bezette posities
	# een symmetrische keuze daaruit, met de eigen stoel altijd zuid (positie 0) en in klokvolgorde.
	var TableView = load("res://game/table_view.gd")
	for n in range(2, 7):
		var sz: Vector2 = Dims.table_size(n)
		assert_true(sz.is_equal_approx(Vector2(Dims.A, Dims.B)), "%d spelers: vaste PKR-tafel" % n)
		var v = TableView.new()
		v.A = sz.x
		v.B = sz.y
		var all: Array = v.seat_slot_thetas()
		assert_eq(all.size(), 8, "8 fysieke stoelposities")
		var slots: Array = Dims.slot_indices(n)
		assert_eq(slots.size(), n, "%d spelers: %d bezette posities" % [n, n])
		assert_eq(slots[0], 0, "%d spelers: eigen stoel is positie 0 (zuid)" % n)
		var seen := {}
		for sl in slots:
			seen[int(sl)] = true
		assert_eq(seen.size(), n, "%d spelers: geen dubbele positie" % n)
		# symmetrie om de noord-zuidas: posities komen in paren (1,7), (2,6), (3,5) plus eventueel 0 en 4
		for sl in slots:
			var s2 := int(sl)
			assert_true(s2 == 0 or s2 == 4 or seen.has(8 - s2), "%d spelers: positie %d is symmetrisch bezet" % [n, s2])
		var th: Array = v.seat_thetas(n)
		assert_eq(th.size(), n, "%d stoelen" % n)
		assert_true(absf(th[0]) < 0.001, "stoel 0 (de speler) zuid")
		# stoelposities identiek aan Dims.slot_indices: de bezette stoelen staan exact op hun slotthetas
		for i in n:
			var want_theta: float = float(all[int(slots[i])])
			assert_true(absf(angle_difference(float(th[i]), want_theta)) < 0.001, "%d spelers: stoel %d op slot %d" % [n, i, int(slots[i])])
		# de onbezette posities van de 8 zijn de rest: samen altijd 8 fysieke stoelen, geen dubbele posities
		var free_slots: Array = []
		for k in Dims.SEAT_SLOTS:
			if not seen.has(k):
				free_slots.append(k)
		assert_eq(free_slots.size(), 8 - n, "%d spelers: %d lege stoelposities" % [n, 8 - n])
		var joined := {}
		for sl in slots:
			joined[int(sl)] = true
		for k in free_slots:
			joined[int(k)] = true
		assert_eq(joined.size(), 8, "%d spelers: samen 8 fysieke stoelposities" % n)
		var pos := func(t: float) -> Vector3:
			return Vector3((v.A + Dims.SEAT_RIM) * sin(t), 0, (v.B + Dims.SEAT_RIM) * cos(t))
		var all_pts: Array = []
		for k in Dims.SEAT_SLOTS:
			all_pts.append(pos.call(float(all[k])))
		for a in Dims.SEAT_SLOTS:
			for b in range(a + 1, Dims.SEAT_SLOTS):
				assert_true(all_pts[a].distance_to(all_pts[b]) >= 0.55, "%d spelers: stoelposities %d en %d uit elkaar (%.2f m)" % [n, a, b, all_pts[a].distance_to(all_pts[b])])
		var ring: Array = []
		for t in th:
			ring.append(pos.call(t))
		# bezette stoelen onderling: dicht op de tafel, geen gedrang en geen gat
		var dmin := 99.0
		var dmax := 0.0
		for i in n:
			for j in range(i + 1, n):
				var d: float = ring[i].distance_to(ring[j])
				dmin = minf(dmin, d)
				dmax = maxf(dmax, d)
		assert_true(dmin >= 0.60, "%d spelers: elleboogruimte (%.2f m)" % [n, dmin])
		assert_true(dmax <= 2.1, "%d spelers: geen overdreven gat (%.2f m)" % [n, dmax])
		# dicht op de tafel: stoelzitting SEAT_RIM (0,27 m) buiten de middellijn van de rand
		assert_true(Dims.SEAT_RIM <= 0.30, "stoel dicht tegen de tafel (%.2f m)" % Dims.SEAT_RIM)
		v.free()

## Stoelindex i+1 zit van bovenaf gezien (camera boven, +X rechts, +Z naar beneden in beeld, dus -Y de kijkrichting)
## met de klok mee naast stoel i, ook met de dealer als plek in de rij. Delen, dealerknop en beurten volgen de
## stoelindex en gaan zo met de klok mee (links van de dealer eerst).
func test_stoelen_lopen_met_de_klok_mee() -> void:
	var TableView = load("res://game/table_view.gd")
	for n in range(2, 7):
		var sz: Vector2 = Dims.table_size(n)
		var v = TableView.new()
		v.A = sz.x
		v.B = sz.y
		var th: Array = v.seat_thetas(n)
		var pts: Array = []
		for t in th:
			var place: Array = v._seat_place(t)
			var p: Vector3 = place[0]
			pts.append(Vector2(p.x, p.z))     # beeld van bovenaf: x rechts, z omlaag
		assert_true(pts[0].y > 0.0 and absf(pts[0].x) < 0.01, "%d spelers: stoel 0 onderaan in beeld (camerakant)" % n)
		# beeldhoek (y omlaag: groter = met de klok mee) vanaf stoel 0, genormaliseerd naar 0..TAU: strikt oplopend per stoel
		var prev := -1.0
		for i in n:
			var ang := fposmod(pts[i].angle() - pts[0].angle(), TAU)
			assert_true(ang > prev, "%d spelers: stoel %d komt na stoel %d met de klok mee (%.2f rad)" % [n, i, i - 1, ang])
			prev = ang
		# de dealer zit recht tegenover stoel 0 (halve ronde); de hoogste stoel zit dus niet voorbij de dealer langs de klok
		var dplace: Array = v._seat_place(v.DEALER_THETA)
		var dang := fposmod(Vector2(dplace[0].x, dplace[0].z).angle() - pts[0].angle(), TAU)
		assert_true(absf(dang - PI) < 0.05, "%d spelers: dealer tegenover stoel 0 (%.2f rad)" % [n, dang])
		v.free()
