extends "case_base.gd"
## Naamplaatjes: nooit over een gezicht, de eigen kaarten of een HUD-paneel, en niet over elkaar
## (2-6 spelers, 16:9, 21:9 en 32:9; plaatjes bewust eerst precies op het gezicht gezet).

const NamePlates = preload("res://game/name_plates.gd")

const RESOLUTIONS := [Vector2(1920, 1080), Vector2(3440, 1440), Vector2(5120, 1440)]

func test_plaatjes_vallen_niet_over_gezichten() -> void:
	for vp in RESOLUTIONS:
		for n in range(2, 7):
			for phase in [0.0, 0.4, 1.1]:
				_check_layout(vp, n, phase)

func _check_layout(vp: Vector2, n: int, phase: float) -> void:
	var centre := Vector2(vp.x * 0.5, vp.y * 0.5)
	var rx := vp.y * 0.62
	var ry := vp.y * 0.30
	var r := vp.y * 0.05
	var faces: Array = []
	var vis: Array = []
	var holders: Array = []
	for i in n:
		var a := phase + TAU * i / n
		var head := centre + Vector2(cos(a) * rx, sin(a) * ry - vp.y * 0.06)
		faces.append(Rect2(head.x - r * 1.15, head.y - r * 1.7, r * 2.3, r * 3.2))
	for i in n:
		var head: Vector2 = (faces[i] as Rect2).get_center()
		var sz := Vector2(124, 52 + 18)
		var c := Control.new()
		c.position = head - sz * 0.5      # slechtste geval: midden op het gezicht
		holders.append(c)
		vis.append([c, sz, false])
	var obstacles: Array = faces.duplicate()
	var hud := Rect2(vp.x * 0.5 - 160.0 * vp.y / 1080.0, vp.y - 285.0 * vp.y / 1080.0, 320.0 * vp.y / 1080.0, 285.0 * vp.y / 1080.0)
	obstacles.append(hud)
	NamePlates.avoid(vis, obstacles, vp)
	var tag := "%dx%d, %d spelers, fase %.1f" % [vp.x, vp.y, n, phase]
	var rects: Array = []
	for k in vis.size():
		var c: Control = vis[k][0]
		assert_true(c.visible, "plaatje %d blijft zichtbaar (%s)" % [k, tag])
		if not c.visible:
			continue
		var pr := Rect2(c.position, vis[k][1])
		rects.append(pr)
		for o in obstacles:
			assert_true(not (o as Rect2).intersects(pr), "plaatje %d raakt een gezicht of HUD-paneel (%s)" % [k, tag])
		assert_true(Rect2(Vector2.ZERO, vp).encloses(pr), "plaatje %d valt binnen beeld (%s)" % [k, tag])
	for a in rects.size():
		for b in range(a + 1, rects.size()):
			assert_true(not (rects[a] as Rect2).intersects(rects[b]), "plaatjes %d en %d overlappen (%s)" % [a, b, tag])
	for c in holders:
		c.free()

func test_plaatje_blijft_buiten_het_tafelpolygoon() -> void:
	var vp := Vector2(1920, 1080)
	var poly := PackedVector2Array()
	for k in 32:
		var t := TAU * k / 32.0
		poly.append(Vector2(960 + cos(t) * 440, 520 + sin(t) * 190))
	var sz := Vector2(124, 70)
	for start in [Vector2(900, 480), Vector2(700, 420), Vector2(1100, 560), Vector2(500, 500)]:
		var c := Control.new()
		c.position = start
		NamePlates.avoid([[c, sz, false]], [], vp, [poly])
		assert_true(c.visible, "plaatje blijft zichtbaar")
		var rp := PackedVector2Array([c.position, c.position + Vector2(sz.x, 0), c.position + sz, c.position + Vector2(0, sz.y)])
		assert_true(Geometry2D.intersect_polygons(rp, poly).is_empty(), "plaatje van %s staat buiten het vilt" % str(start))
		c.free()

func test_plaatje_blijft_in_eigen_zone() -> void:
	# drie hoofden naast elkaar; een obstakel (HUD) midden boven het middelste hoofd dwingt het plaatje weg.
	# Het mag zijwaarts, maar nooit dichter bij het hoofd van een buurman komen dan bij het eigen hoofd.
	var vp := Vector2(1920, 1080)
	var heads := [Vector2(700, 500), Vector2(960, 500), Vector2(1220, 500)]
	var sz := Vector2(124, 52)
	var c := Control.new()
	c.position = Vector2(960, 400) - sz * 0.5
	var obstacles := [Rect2(860, 330, 200, 120)]
	NamePlates.avoid([[c, sz, false, null, heads[1]]], obstacles, vp, [], heads)
	var centre := c.position + sz * 0.5
	assert_true(c.visible, "plaatje blijft zichtbaar")
	assert_true(centre.distance_to(heads[1]) <= centre.distance_to(heads[0]) and centre.distance_to(heads[1]) <= centre.distance_to(heads[2]), "plaatje ligt in de eigen zone")
	c.free()

func test_zone_ok() -> void:
	var heads := [Vector2(0, 0), Vector2(100, 0)]
	assert_true(NamePlates._zone_ok(Vector2(30, 0), heads[0], heads), "dichter bij eigen hoofd")
	assert_true(not NamePlates._zone_ok(Vector2(70, 0), heads[0], heads), "dichter bij de buurman")
	assert_true(NamePlates._zone_ok(Vector2(70, 0), Vector2.INF, heads), "zonder hoofd: altijd goed")

func test_sitting_out_toont_geen_nul() -> void:
	var view := Node3D.new()
	var plates = NamePlates.new()
	var root := Control.new()
	var p: Dictionary = plates._make_plate(root)
	plates.plates.append(p)
	plates.refresh(0, "Kenji", "0", "", "out", true, "", "", "Sitting out", 0)
	assert_true(p["stack"].text != "0" and p["stack"].text != "", "geen 0 bij sitting out")
	assert_true(not p["pill"].visible, "geen apart label onder het plaatje")
	assert_eq(p["panel"].custom_minimum_size.x, 0.0, "sitting out: smal plaatje")
	assert_true(p["name"].get_theme_font_size("font_size") <= 13, "sitting out: kleine naam")
	assert_true(p["stack"].get_theme_font_size("font_size") <= 12, "sitting out: kleine tekst, wel leesbaar")
	plates.refresh(0, "Kenji", "250", "", "normal", true, "", "", "", 250)
	assert_eq(p["stack"].text, "250")
	assert_eq(p["panel"].custom_minimum_size.x, NamePlates.PLATE_W, "weer een gewoon (compact) plaatje als hij meespeelt")
	assert_eq(p["name"].get_theme_font_size("font_size"), NamePlates.NAME_PX)
	root.free()
	plates.free()
	view.free()

func test_plaatje_blijft_bij_zijn_speler_als_lijven_alles_dichtzetten() -> void:
	# bovenaanzicht: naast, boven en onder de speler staan de lijven van de buren. Dan liever over een schouder dan een
	# plaatje aan de andere kant van de tafel met een lange lijn erdoorheen.
	var vp := Vector2(1920, 1080)
	var heads := [Vector2(640, 100), Vector2(400, 180), Vector2(940, 180)]
	var sz := Vector2(156, 100)
	var c := Control.new()
	c.position = Vector2(562, 30)
	var start := c.position
	var v := [c, sz, false, {}, heads[0], Vector2.INF, 3]
	var faces := [Rect2(590, 30, 100, 140)]
	var bodies := [[Rect2(0, 10, 570, 700), 2], [Rect2(710, 10, 1210, 700), -1]]
	NamePlates.avoid([v], faces, vp, [], heads, bodies)
	assert_true(c.visible, "plaatje blijft zichtbaar")
	assert_true(c.position.distance_to(start) <= NamePlates.FAR, "plaatje blijft bij zijn speler (%s)" % str(c.position))
	assert_true(not (faces[0] as Rect2).intersects(Rect2(c.position, sz)), "en niet over het gezicht")
	c.free()

## De snelle toets tegen de opgeblazen polygoon (_spot) keurt dezelfde plekken goed als polygonen snijden (_open).
## Bovenaanzicht: is er bij zijn hoofd geen plek, dan op zijn eigen borst over de tafelrand, en niet naast een buurman.
func test_plaatje_liever_over_de_tafelrand_dan_bij_een_buurman() -> void:
	var vp := Vector2(1720, 720)
	var heads := [Vector2(1070, 40), Vector2(1230, 80), Vector2(650, 40)]
	var faces := [Rect2(840, 0, 110, 150), Rect2(1025, 0, 90, 95), Rect2(1185, 20, 90, 110)]
	var rim := PackedVector2Array([Vector2(600, 160), Vector2(1200, 160), Vector2(1200, 600), Vector2(600, 600)])
	var felt := PackedVector2Array([Vector2(640, 190), Vector2(1160, 190), Vector2(1160, 560), Vector2(640, 560)])
	var sz := Vector2(104, 69)
	var c := Control.new()
	for f in [[], [felt]]:
		c.position = Vector2(1018, 16)
		NamePlates.avoid([[c, sz, false, {}, heads[0], Vector2.INF, 4]], faces, vp, [rim], heads, [], f)
		assert_eq(NamePlates._zone_ok(c.position + sz * 0.5, heads[0], heads), not f.is_empty(), "plek %s" % c.position)
	assert_true(not Rect2(c.position, sz).intersects(faces[1]), "niet over zijn gezicht")
	c.free()

func test_snelle_plektoets_is_gelijk_aan_polygonen_snijden() -> void:
	var poly := PackedVector2Array()
	for k in 32:
		var t := TAU * k / 32.0
		poly.append(Vector2(960 + cos(t) * 440, 520 + sin(t) * 190))
	var sz := Vector2(150, 54)
	var obstacles := [Rect2(300, 200, 120, 160), Rect2(1300, 700, 90, 90)]
	var walls := NamePlates._walls(obstacles, [Rect2(500, 60, 150, 54)])
	var hulls := NamePlates._hulls([poly], sz)
	var cores := NamePlates._cores(hulls)
	assert_eq(cores.size(), 3, "drie kernen binnen de ovaal")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var vrij := 0
	var anders := 0
	for i in 4000:
		var p := Vector2(rng.randf_range(0, 1770), rng.randf_range(0, 1026))
		var open := NamePlates._open(Rect2(p, sz), walls, [poly])
		vrij += int(open)
		if open != NamePlates._spot(p, sz, walls, hulls):
			anders += 1
		for c in cores:
			if open and c.has_point(p):
				anders += 1
	assert_eq(anders, 0, "zelfde uitkomst op 4000 plekken")
	assert_true(vrij > 500 and vrij < 3500, "de proef raakt vrije en bezette plekken (%d vrij)" % vrij)

## Het plaatje hangt aan waar het hoofd meestal is: even leunen of knikken verplaatst het niet.
func test_vaste_plek_volgt_geen_gebaren() -> void:
	var p := {}
	var upright := Vector3(0.0, 1.2, -0.1)
	var who := RefCounted.new()
	NamePlates.rest_head(p, upright, who, 0.0)
	for k in 120:
		NamePlates.rest_head(p, upright + Vector3(0.15, -0.12, -0.2), who, 1.0 / 60.0)      # 2 s ver voorover
	var r: Vector3 = p["rest_l"]
	assert_true(absf(r.y - upright.y) < 0.02 and r.distance_to(upright) < 0.08, "2 s vooroverleunen: %s" % str(r))
	for k in 120:
		NamePlates.rest_head(p, upright + Vector3(0, 0.1, 0), who, 1.0 / 60.0)
	assert_gt(p["rest_l"].y, 1.28, "gaat hij rechtop zitten, dan gaat het plaatje wel omhoog")
	var other := RefCounted.new()
	assert_eq(NamePlates.rest_head(p, upright, other, 0.0), upright, "ander personage op de stoel: opnieuw")

## Wisselt de camera van stand, dan zijn de plaatjes weg tot het beeld staat; een klein duwtje van de stoelcamera telt niet.
func test_plaatjes_weg_tijdens_een_camerawissel() -> void:
	var np = NamePlates.new()
	var p := {"sm": Vector2(10, 10), "tgt": Vector2(10, 10), "amul": 1.0}
	np.plates.append(p)
	var cam := Transform3D()
	assert_true(not np._flight([false, false, false], cam, 0.016), "begin: geen wissel")
	np._cam_last = cam
	cam.origin.x += 0.1
	assert_true(not np._flight([false, false, false], cam, 0.016), "zelfde stand: bewegen mag")
	assert_true(np._flight([true, false, false], cam, 0.016), "bovenaanzicht: weg")
	for k in 10:
		np._cam_last = cam
		cam.origin.y += 0.05
		assert_true(np._flight([true, false, false], cam, 0.016), "zolang de camera vliegt")
	np._cam_last = cam
	assert_true(not np._flight([true, false, false], cam, 0.016), "beeld staat: terug")
	assert_true(not p.has("sm") and not p.has("tgt") and p["amul"] == 0.0, "op een nieuwe plek, met infaden")
	np.free()

## Een plaatje dat een paar pixels achter zijn doel aan schuift en daarbij een gezicht raakt, staat meteen goed zonder te knipperen.
func test_kleine_correctie_knippert_niet() -> void:
	var hd := Control.new()
	var pd := {"amul": 1.0, "sm": Vector2(100, 100), "xf": 0.05}
	hd.position = Vector2(100, 100)
	NamePlates._snap(hd, pd, Vector2(106, 100))
	assert_eq(hd.position, Vector2(106, 100))
	assert_eq(pd["amul"], 1.0, "kleine correctie: blijft zichtbaar")
	assert_true(not pd.has("xf"))
	NamePlates._snap(hd, pd, Vector2(300, 100))
	assert_eq(pd["amul"], 0.0, "echte verplaatsing: infaden")
	hd.free()

func test_lange_handnaam_op_twee_regels_in_het_bovenaanzicht() -> void:
	assert_eq(NamePlates._pill_text("Flush in Clubs, King high", true), "Flush in Clubs,\nKing high")
	assert_eq(NamePlates._pill_text("Flush in Clubs, King high", false), "Flush in Clubs, King high")
	assert_eq(NamePlates._pill_text("Raise to 1,000", true), "Raise to 1,000")

## Breed beeld: wie naast de potbalk zit houdt zijn plaatje boven zijn hoofd, naast de balk.
func test_naast_de_potbalk() -> void:
	var sz := Vector2(104, 51)
	var x := NamePlates._past_bar(Vector2(655, 20), sz, 1720.0)
	assert_true(x + sz.x <= 860.0 - 121.0, "links naast de balk (%.0f)" % x)
	assert_eq(NamePlates._top_at(x, sz.x, 1720.0, 1500.0), NamePlates.EDGE + 6.0, "en dan mag hij bovenaan")
	x = NamePlates._past_bar(Vector2(1290, 30), sz, 1720.0, 1500.0)
	assert_eq(NamePlates._top_at(x, sz.x, 1720.0, 1500.0), NamePlates.EDGE + 6.0, "ook links naast de iconknoppen (%.0f)" % x)
	assert_eq(NamePlates._past_bar(Vector2(800, 20), sz, 1720.0), 800.0, "midden onder de balk: niet opzij")
	assert_eq(NamePlates._past_bar(Vector2(655, 110), sz, 1720.0), 655.0, "past hij eronder, dan blijft hij recht boven zijn hoofd")
	var last := NamePlates._past_bar(Vector2(1290, 20), sz, 1720.0, 1500.0)
	for y in range(21, 130):
		x = NamePlates._past_bar(Vector2(1290, y), sz, 1720.0, 1500.0)
		assert_true(absf(x - last) < 4.0, "geleidelijk terug, geen sprong (%d)" % y)
		last = x
	assert_eq(last, 1290.0)

## Eenmaal naast het hoofd blijft een plaatje daar tot er boven ruim plek is: geen heen en weer op de grens.
func test_naast_het_hoofd_met_marge() -> void:
	var p := {}
	var hs := Vector2(300, 160)
	var r := 70.0
	var sz := Vector2(104, 51)
	var vp := Vector2(1280, 720)
	var above := Vector2(248, hs.y - r * 1.3 - sz.y)
	assert_eq(NamePlates._beside(p, hs, r, above + Vector2(0, -2), sz, vp), above + Vector2(0, -2), "boven past het")
	var side: Vector2 = NamePlates._beside(p, hs, r, above + Vector2(0, 4), sz, vp)
	assert_gt(side.x, hs.x + r * 1.15, "past het boven niet, dan ernaast, vrij van het gezicht")
	assert_eq(NamePlates._beside(p, hs, r, above + Vector2(0, -2), sz, vp), side, "en daar blijft het op de grens")
	assert_eq(NamePlates._beside(p, hs, r, above + Vector2(0, -r), sz, vp), above + Vector2(0, -r), "ruim plek: weer boven")

## Het eigen haar mag het eigen plaatje raken, het eigen gezicht niet; bij een ander blijft het hele hoofd vrij.
func test_eigen_haar_jaagt_het_plaatje_niet_weg() -> void:
	var face := Rect2(400, 100, 115, 160)      # r = 50, hoofd op (457, 185)
	var other := Rect2(700, 100, 115, 160)
	var v := [null, Vector2(104, 51), false, {"face": face}]
	var o: Array = NamePlates._with_own(v, [face, other])
	assert_eq(o[1], other, "een ander: hele hoofd")
	assert_true(not (o[0] as Rect2).intersects(Rect2(405, 60, 104, 69)), "het label tegen het haar mag")
	assert_true((o[0] as Rect2).has_point(Vector2(457, 185)), "ogen blijven vrij")
	assert_eq(NamePlates._with_own([null, Vector2.ONE, false, {}], [face]), [face])
