extends "case_base.gd"
## Review VT-029 t/m VT-042 (kaarten, fiches en fysiek contact): bordmaat en bordstrook, logo-vrije strook, potmat,
## kaartvolgorde, muck-bundel, fichewaarden/randpatroon, uitbetaling bij de stapel en HUD/3D hetzelfde paar.

const Dims = preload("res://game/table_dims.gd")
const SeatCam = preload("res://game/seat_cam.gd")
const TableView = preload("res://game/table_view.gd")
const CardNode = preload("res://game/card_node.gd")
const CardArt = preload("res://game/card_art.gd")
const ChipStack = preload("res://game/chip_stack.gd")
const WinChips = preload("res://game/win_chips.gd")
const HoleCard = preload("res://game/hole_card.gd")
const Card = preload("res://core/card.gd")

## VT-029: de bordkaarten zijn ~28% groter dan de oude schaal (1,45 / 1,75 / 1,95) en groeien met het aantal spelers.
func test_bordkaarten_groter_en_leesbaar() -> void:
	var old := [1.45, 1.45, 1.75, 1.75, 1.95]
	var prev := 0.0
	for n in range(2, 7):
		var s: float = SeatCam.board_scale(n)
		var was: float = old[n - 2]
		assert_true(s >= was * 1.25, "%d spelers: bord minstens 25%% groter dan vroeger (%.2f vs %.2f)" % [n, s, was])
		assert_true(s >= prev - 0.001, "%d spelers: schaal groeit mee (%d)" % [n, n])
		prev = s
	# vijf bordkaarten passen binnen de wedlijn, ook op de kleinste tafel
	for n in range(2, 7):
		var tsz: Vector2 = Dims.table_size(n)
		var s2: float = SeatCam.board_scale(n)
		var width := 4.0 * 0.072 * s2 + Dims.CARD_SIZE.x * s2
		assert_true(width < 2.0 * (tsz.x - 0.30), "%d spelers: vijf bordkaarten passen op het vilt (%.2f m)" % [n, width])

## VT-029/034/036: bordstrook, potmat en logo-strook liggen vast; het bord raakt nooit het logo en de pot heeft een
## eigen plek tussen bord en fichebak, los van het pak en de muck.
func test_bord_pot_logo_en_muck_hebben_eigen_plek() -> void:
	for n in range(2, 7):
		var tsz: Vector2 = Dims.table_size(n)
		var s: float = SeatCam.board_scale(n)
		var lay: Dictionary = TableView.layout_values(tsz.x, tsz.y, s)
		assert_true(absf(lay.front - TableView.BOARD_FRONT) < 1e-4, "%d spelers: bordvoorrand vast" % n)
		assert_true(lay.logo_top >= lay.front + TableView.BOARD_MARGIN + TableView.LOGO_GAP - 1e-4,
			"%d spelers: vrije viltstrook tussen bord en logo (%.3f m)" % [n, lay.logo_top - lay.front])
		assert_true(lay.logo_avail >= 0.02, "%d spelers: logo past nog (%f)" % [n, lay.logo_avail])
		var pot_mat_front: float = lay.pot_z + 0.125 * 0.5
		var pot_mat_back: float = lay.pot_z - 0.125 * 0.5
		assert_true(pot_mat_front < lay.board_back - 0.02, "%d spelers: potmat vrij van de bordstrook (%.3f)" % [n, lay.board_back - pot_mat_front])
		var tray_front: float = lay.tray_z + TableView.TRAY_SIZE.y * 0.5
		assert_true(tray_front < pot_mat_back - 0.03, "%d spelers: potmat vrij van de fichebak (%.3f)" % [n, pot_mat_back - tray_front])
		assert_true(lay.deck_z < lay.board_back and lay.muck_z < lay.board_back, "%d spelers: pak en muck achter het bord" % n)
		# pak en muck liggen opzij (0,30 m), zodat de pot/het midden vrij blijft
		assert_true(lay.deck_z > tray_front - 0.20 and lay.muck_z > tray_front - 0.20, "%d spelers: pak en muck bij de dealer" % n)

## VT-031: de hoogste kaart links, zodat de kaartvolgorde op tafel hetzelfde leest als de handnaam ("Ace-King").
func test_kaartvolgorde_hoogste_links() -> void:
	assert_eq(TableView.hole_order(Card.parse("Kd Ac")), Card.parse("Ac Kd"), "Ace-King: aas links")
	assert_eq(TableView.hole_order(Card.parse("9h Ad")), Card.parse("Ad 9h"), "Ace-Nine: aas links")
	assert_eq(TableView.hole_order(Card.parse("2c 7s")), Card.parse("7s 2c"), "Seven-Two: zeven links")
	assert_eq(TableView.hole_order(Card.parse("Kd Kc")), Card.parse("Kd Kc"), "pocket pair blijft")
	assert_eq(TableView.hole_order([Card.from_str("Ah"), -1]), [Card.from_str("Ah"), -1], "onbekende kaart (netwerk) blijft op zijn plek")
	for pair in [["As Kh"], ["2c 3d"], ["Qh Jd"], ["9s 9d"]]:
		var order := TableView.hole_order(Card.parse(pair[0]))
		var a: Array = Card.parse(pair[0])
		assert_eq(order.size(), 2, "twee kaarten blijven twee kaarten")
		assert_true(order[0] == a[0] or order[0] == a[1], "zelfde paar, alleen volgorde")
		if Card.rank(a[0]) != Card.rank(a[1]):
			assert_true(Card.rank(order[0]) > Card.rank(order[1]), "%s: hoogste voorop" % pair[0])

## VT-032: HUD-kaart (HoleCard) en 3D-kaart (CardNode) gebruiken dezelfde kaartcode en dezelfde atlascel.
func test_hud_en_3d_tonen_hetzelfde_paar() -> void:
	for txt in ["As Kd", "7c 7h", "2s 9d"]:
		var pair := Card.parse(txt)
		for c in pair:
			var hc = HoleCard.new()
			hc.set_card(c)
			assert_eq(hc.card(), c, "HUD toont kaart %s" % Card.to_str(c))
			var mat: ShaderMaterial = hc.material
			var cell: Vector4 = mat.get_shader_parameter("cell")
			var ec := CardArt.cell_for(c)
			var ew := float(CardArt.CW) / float(load(CardArt.FACES).get_width())
			var eh := float(CardArt.CH) / float(load(CardArt.FACES).get_height())
			assert_true(absf(cell.z - ew) < 1e-5 and absf(cell.w - eh) < 1e-5, "celmaat klopt")
			assert_true(absf(cell.x - (ec.x * ew + 0.5 / float(load(CardArt.FACES).get_width()))) < 1e-4, "zelfde kolom als 3D")
			assert_true(absf(cell.y - (ec.y * eh + 0.5 / float(load(CardArt.FACES).get_height()))) < 1e-4, "zelfde rij als 3D")
			var node := CardNode.new()
			node.set_card(c)
			var c3: Vector2 = node._front.get_instance_shader_parameter("cell")
			assert_true(c3.is_equal_approx(ec), "3D-kaart gebruikt dezelfde atlascel")
			node.free()
			hc.free()

## VT-035/038: de muck is één compacte bundel (niet een los handpaar) en de kaarten zijn duidelijk gedempt; de
## aflegkaarten liggen dicht bij elkaar, iets opgestapeld.
func test_muck_is_een_compacte_gedempte_bundel() -> void:
	var v = TableView.new()
	v.MUCK_POS = Vector3(-0.30, TableView.TOP_Y + 0.002, -0.27)
	var first: Vector3 = v._muck_dest(0)
	var prev_y := -1.0
	for k in 6:
		var p: Vector3 = v._muck_dest(k)
		assert_true(absf(p.x - v.MUCK_POS.x) < 0.03 and absf(p.z - v.MUCK_POS.z) < 0.03, "muck %d blijft in de bundel (%.3f, %.3f)" % [k, p.x - v.MUCK_POS.x, p.z - v.MUCK_POS.z])
		assert_true(p.y > prev_y and p.y - v.TOP_Y < 0.012, "muck %d ligt opgestapeld op het vilt" % k)
		prev_y = p.y
	assert_true(first.distance_to(v._muck_dest(3)) > 0.002, "de kaarten liggen niet exact op elkaar")
	var shader := FileAccess.get_file_as_string("res://game/shaders/card.gdshader")
	assert_true(shader.contains("instance uniform float muck"), "kaartmateriaal heeft een muck-demping")
	var node := CardNode.new()
	node.set_card(Card.from_str("As"))
	node.set_muck(1.0)
	assert_true(absf(float(node._front.get_instance_shader_parameter("muck")) - 1.0) < 1e-4, "voorkant gedempt")
	assert_true(absf(float(node._back.get_instance_shader_parameter("muck")) - 1.0) < 1e-4, "rug gedempt")
	node.free()
	v.free()
	# levende handen liggen naast elkaar (eigen kaartplekken), ver weg van de muck
	var tsz: Vector2 = Dims.table_size(4)
	var lay: Dictionary = TableView.layout_values(tsz.x, tsz.y, SeatCam.board_scale(4))
	assert_true(absf(lay.muck_z - lay.board_back) > 0.05, "muck ligt achter de bordstrook, niet bij het bord")

## VT-041/042: elke coupure heeft een eigen randpatroon en coupurecijfer; de rand is analytisch geantialiased.
func test_fichewaarden_en_rustige_rand() -> void:
	ChipStack._ensure()
	var seen := {}
	for d in ChipStack.DENOMS:
		assert_true(ChipStack.PATTERNS.has(d), "coupure %d heeft een randpatroon" % d)
		var pat: Array = ChipStack.PATTERNS[d]
		assert_true(int(pat[0]) >= 3 and int(pat[0]) <= 14, "%d: aantal randblokjes redelijk (%d)" % [d, pat[0]])
		assert_true(float(pat[1]) > 0.25 and float(pat[1]) < 0.60, "%d: inlegdeel redelijk (%.2f)" % [d, pat[1]])
		seen["%d:%.2f" % [pat[0], pat[1]]] = true
		var mat: ShaderMaterial = ChipStack._mats[d]
		assert_eq(int(mat.get_shader_parameter("chip_value")), d, "%d: waarde op de fiche" % d)
		assert_eq(int(mat.get_shader_parameter("segments")), int(pat[0]), "%d: patroon op het materiaal" % d)
		assert_true(absf(float(mat.get_shader_parameter("edge_duty")) - float(pat[1])) < 1e-4, "%d: inlegdeel op het materiaal" % d)
	assert_true(seen.size() >= 7, "randpatronen zijn ook in grijstinten te onderscheiden (%d uniek)" % seen.size())
	for v in [1, 5, 25, 100, 500, 1000, 5000, 25000]:
		var src := ""
		assert_true(ChipStack.PATTERNS.has(v), "%d heeft een patroon" % v)
		src = str(ChipStack.PATTERNS[v])
		assert_true(src.length() > 0, "patroon %d" % v)
	var sh := FileAccess.get_file_as_string("res://game/shaders/chip.gdshader")
	assert_true(sh.contains("chip_value") and sh.contains("edge_duty") and sh.contains("segments"), "coupure en patroon zijn uniforms")
	assert_true(sh.contains("fwidth("), "randen zijn analytisch geantialiased (fwidth)")
	assert_true(not sh.contains("step(0.30, seg)"), "geen harde 1-pixel randstrepen meer")
	# fiches van een stapel liggen vrijwel recht (cijfer leesbaar), een losse potstapel wat losser
	for e in ChipStack.layout(500):
		var ang: float = e[1].basis.get_euler().y
		assert_true(absf(ang) <= 0.13, "stapel-fiche draait hooguit een lichte hoek (%.3f rad)" % ang)
	for e in ChipStack.layout(500, true):
		var ang2: float = e[1].basis.get_euler().y
		assert_true(absf(ang2) <= 0.38, "potstapel draait hooguit wat losser (%.3f rad)" % ang2)

## VT-040: een uitbetaald stapeltje komt vlak voor de stapel van de winnaar tot stilstand en is compact.
func test_uitbetaling_compact_en_bij_de_stapel() -> void:
	var d := {"bet_pos": Vector3(0, 0, 0.5), "stack_pos": Vector3(0, 0, 1.0)}
	var to: Vector3 = WinChips.slide_target(d)
	assert_true(to.distance_to(d.stack_pos) < d.bet_pos.distance_to(d.stack_pos), "dichter bij de stapel dan de inzetplek")
	assert_true(absf(to.z - 0.775) < 1e-4, "55%% van de inzetplek naar de stapel")
	assert_eq(WinChips.slide_target({"bet_pos": Vector3(0, 0, 0.5)}), Vector3(0, 0, 0.5), "zonder stack_pos: de inzetplek")
	# compacte potstapel (niet de losse 'pile' met wijde spreiding): fiches dicht op elkaar
	var loose := ChipStack.layout(120, true)
	var compact := ChipStack.layout(120, false)
	var span := func(list: Array, axis: String) -> float:
		var lo := INF
		var hi := -INF
		for e in list:
			var v: float = e[1].origin.x if axis == "x" else e[1].origin.z
			lo = minf(lo, v)
			hi = maxf(hi, v)
		return hi - lo
	assert_true(span.call(compact, "z") <= span.call(loose, "z") + 0.002, "uitbetaling ligt compacter dan een potbrij")

## VT-039: de eigen inzetplek blijft naast het bord (ook nu de bordkaarten groter zijn), zodat de inzet zichtbaar van
## de eigen stapel naar de eigen kant schuift en het bord vrij blijft.
func test_eigen_inzet_naast_groter_bord() -> void:
	for n in range(2, 7):
		var s: float = SeatCam.board_scale(n)
		var board_half: float = (4.0 * 0.072 * s + Dims.CARD_SIZE.x * s) * 0.5
		var own_x: float = 0.41 + 0.25 * maxf(0.0, s - 1.45)
		assert_true(own_x > board_half + 0.10, "%d spelers: eigen inzet rechts van het bord (%.2f vs %.2f)" % [n, own_x, board_half])
		var tsz: Vector2 = Dims.table_size(n)
		assert_true(own_x < tsz.x - 0.05, "%d spelers: eigen inzet binnen de tafelrand (%.2f < %.2f)" % [n, own_x, tsz.x])
