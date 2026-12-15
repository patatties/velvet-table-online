extends "case_base.gd"
## Tafel, kaarten en fiches op echte maat (zie game/table_dims.gd en work/notes/referentie-pkr.md).

const Dims = preload("res://game/table_dims.gd")
const CardNode = preload("res://game/card_node.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const RbRig = preload("res://game/avatar/rocketbox_rig.gd")

func test_tafel_is_een_echte_6max_tafel() -> void:
	var w := 2.0 * (Dims.A + Dims.RAIL_R)
	var d := 2.0 * (Dims.B + Dims.RAIL_R)
	assert_true(w >= 2.1 and w <= 2.4, "lengte 2,1-2,4 m (%.2f)" % w)
	assert_true(d >= 1.1 and d <= 1.25, "breedte 1,1-1,25 m (%.2f)" % d)
	var rail_top := Dims.rail_top()
	assert_true(rail_top >= 0.76 and rail_top <= 0.80, "bovenkant rand 0,76-0,80 m (%.3f)" % rail_top)
	assert_true(Dims.RAIL_R * 2.0 >= 0.10 and Dims.RAIL_R * 2.0 <= 0.13, "rand 10-13 cm breed")
	assert_true(Dims.TOP_Y < rail_top and Dims.TOP_Y > rail_top - 0.06, "vilt net onder de rand")
	assert_true(Dims.SEAT_TOP >= 0.45 and Dims.SEAT_TOP <= 0.50, "zitting 0,45-0,50 m")
	assert_eq(RbRig.SEAT_TOP, Dims.SEAT_TOP, "personages zitten op de echte zitting")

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
	var TableView = load("res://game/table_view.gd")
	var last := 0.0
	for n in range(2, 7):
		var sz: Vector2 = Dims.table_size(n)
		assert_true(sz.x >= last, "tafel groeit mee met het aantal spelers (%d)" % n)
		last = sz.x
		var v = TableView.new()
		v.A = sz.x
		v.B = sz.y
		var th: Array = v.seat_thetas(n)
		assert_eq(th.size(), n, "%d stoelen" % n)
		assert_true(absf(th[0]) < 0.001, "stoel 0 (de speler) midden op de lange zijde, tegenover de dealer")
		# rondgang: spelers en de dealer (op DEALER_THETA, tegenover stoel 0) als één rij plekken langs de omtrek
		var ring: Array = th.duplicate()
		ring.append(v.DEALER_THETA)
		ring.sort()
		var pos := func(t: float) -> Vector3:
			return Vector3((v.A + Dims.SEAT_RIM) * sin(t), 0, (v.B + Dims.SEAT_RIM) * cos(t))
		var dmin := 99.0
		var dmax := 0.0
		var dealer_gap := 99.0
		for i in ring.size():
			var ta: float = ring[i]
			var tb: float = ring[(i + 1) % ring.size()]
			var d: float = pos.call(ta).distance_to(pos.call(tb))
			dmin = minf(dmin, d)
			dmax = maxf(dmax, d)
			if is_equal_approx(ta, v.DEALER_THETA) or is_equal_approx(tb, v.DEALER_THETA):
				dealer_gap = minf(dealer_gap, d)
		for t in th:
			assert_true(absf(angle_difference(t, v.DEALER_THETA)) > 0.3, "%d spelers: geen stoel op de plek van de dealer" % n)
		# geen gedrang; de tegenstanders zitten als groep tegenover de speler (SeatCam.gap), onderling even ver uit elkaar.
		# Alleen naast de speler zelf mag meer ruimte zijn: daar zou een buur naast de camera zitten.
		assert_true(dmin >= 0.6, "%d spelers: elleboogruimte (%.2f m)" % [n, dmin])
		assert_true(dmax <= 2.2, "%d spelers: geen overdreven gat (%.2f m)" % [n, dmax])
		for i in range(1, ring.size() - 1):
			var dd: float = pos.call(ring[i]).distance_to(pos.call(ring[i + 1]))
			assert_true(dd <= dmin * 1.35, "%d spelers: groep gelijk verdeeld (%.2f, kleinste %.2f m)" % [n, dd, dmin])
		assert_true(dealer_gap >= 0.6, "%d spelers: ruimte naast de dealer (%.2f m)" % [n, dealer_gap])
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
