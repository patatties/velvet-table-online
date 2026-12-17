extends "case_base.gd"
## HUD-verbeteringen v0.3.6: duizendtallen in het log, "X to act" klopt, "Leave table?", Call any met all-in en het
## zwevende inzetgetal bij hele grote bedragen.

const LogText = preload("res://game/log_text.gd")
const HudText = preload("res://game/hud_text.gd")
const TurnCaption = preload("res://game/turn_caption.gd")
const PreAction = preload("res://game/pre_action.gd")
const ChipStack = preload("res://game/chip_stack.gd")

# ------------------------------------------------------------------ 2. log met duizendtallen

func test_log_duizendtallen() -> void:
	assert_eq(LogText.action("call", "Yara", false, 44100, 44100), "Yara calls 44,100")
	assert_eq(LogText.action("allin", "", true, 16300, 16300), "You are all-in (16,300)")
	assert_eq(LogText.action("allin", "Bruno", false, 643304309, 0), "Bruno is all-in (643,304,309)")
	assert_eq(LogText.action("post_sb", "Bruno", false, 643304309, 0), "Bruno posts the small blind (643,304,309)")
	assert_eq(LogText.action("post_bb", "", true, 1286608618, 0), "You post the big blind (1,286,608,618)")
	assert_eq(LogText.action("raise", "Isa", false, 0, 2990), "Isa raises to 2,990")
	assert_eq(LogText.action("bet", "", true, 0, 150), "You bet 150", "kleine bedragen blijven zoals ze waren")
	assert_eq(LogText.wins("Isa", false, 2990, "Two Pair, Queens and Jacks"), "Isa wins 2,990 with Two Pair, Queens and Jacks")
	assert_eq(LogText.wins("", true, 1030, ""), "You win 1,030")
	assert_eq(LogText.returned("Isa", false, 12500), "Isa's uncalled bet of 12,500 is returned")
	assert_eq(HudText.classify(LogText.returned("Isa", false, 12500)), "returned")
	assert_eq(HudText.classify(LogText.returned("", true, 1250)), "returned")

func test_log_kleuren_blijven_werken_met_duizendtallen() -> void:
	assert_eq(HudText.classify(LogText.action("call", "Yara", false, 44100, 44100)), "call")
	assert_eq(HudText.classify(LogText.action("allin", "", true, 16300, 16300)), "allin")
	assert_eq(HudText.classify(LogText.action("post_bb", "Ana", false, 1286608618, 0)), "blind")
	assert_eq(HudText.classify(LogText.action("raise", "Ana", false, 0, 12500)), "raise")
	assert_eq(HudText.classify(LogText.wins("Ana", false, 44100, "Pair of Aces")), "win")

# ------------------------------------------------------------------ 5. "X to act"

func _name(s: int) -> String:
	return ["You", "Bruno", "Elena"][s]

func test_beurttekst_volgt_de_speler() -> void:
	var c := TurnCaption.new()
	assert_eq(c.text(_name), "", "voor de eerste beurt niets")
	c.started(1, false)
	assert_eq(c.text(_name), "Bruno to act")
	c.started(0, true)
	assert_eq(c.text(_name), "Your turn")

func test_beurttekst_leeg_zodra_die_speler_gehandeld_heeft() -> void:
	var c := TurnCaption.new()
	c.started(1, false)
	c.ended(1)
	assert_eq(c.text(_name), "", "Bruno heeft gehandeld: niet meer 'Bruno to act', ook als de volgende beurt nog even duurt")
	c.started(0, true)
	c.ended(0)
	assert_eq(c.text(_name), "", "ook 'Your turn' verdwijnt na je actie")

func test_late_melding_over_andere_speler_laat_de_beurt_staan() -> void:
	var c := TurnCaption.new()
	c.started(2, false)
	c.ended(1)
	assert_eq(c.text(_name), "Elena to act", "een beurt-einde van een eerdere speler raakt de huidige niet")
	c.clear()
	assert_eq(c.text(_name), "", "einde hand")

# ------------------------------------------------------------------ 6. Call any, all-in en het bedrag op de knop

func _lg(to_call: int, stack: int) -> Dictionary:
	return {"to_call": to_call, "call_amount": mini(to_call, stack), "can_check": to_call == 0, "can_call": to_call > 0,
		"can_raise": stack > to_call, "kind": "raise", "min_raise_to": 20, "max_raise_to": stack}

func test_call_any_calt_gewone_inzet_maar_geen_all_in() -> void:
	var p := PreAction.new()
	p.toggle(PreAction.CALL_ANY)
	assert_eq(p.decide(_lg(200, 1000), 1000), {"action": "call"}, "gewone verhoging: gewoon meecallen")
	assert_eq(p.decide(_lg(900, 1000), 1000), {"action": "call"}, "bijna alles maar niet alles: nog steeds call")
	assert_eq(p.decide(_lg(1000, 1000), 1000), {}, "kost de call alle fiches: niet stilletjes, de speler bevestigt zelf")
	assert_eq(p.decide(_lg(5000, 1000), 1000), {}, "grotere all-in dan mijn stack: idem")
	assert_true(PreAction.needs_confirm(PreAction.CALL_ANY, _lg(1000, 1000), 1000))
	assert_true(not PreAction.needs_confirm(PreAction.CALL_ANY, _lg(0, 1000), 1000), "gratis: check, geen vraag")
	assert_true(not PreAction.needs_confirm(PreAction.FOLD_ANY, _lg(1000, 1000), 1000))

func test_call_any_zonder_bekende_stack_blijft_zoals_het_was() -> void:
	assert_eq(PreAction.resolve(PreAction.CALL_ANY, _lg(1000, 1000)), {"action": "call"})

func test_call_any_label_noemt_het_werkelijke_bedrag() -> void:
	var f := Callable(ChipStack, "format_amount")
	assert_eq(PreAction.call_any_label(0, 20000, f), "Call any")
	assert_eq(PreAction.call_any_label(150, 20000, f), "Call any (150)", "geen 'x+' meer maar het bedrag")
	assert_eq(PreAction.call_any_label(1286608618, 987654321012, f), "Call any (1,286,608,618)")
	assert_eq(PreAction.call_any_label(30000, 20000, f), "Call any (all-in 20,000)", "meer dan mijn stack: alles, en dat staat erbij")
	assert_eq(PreAction.call_any_label(20000, 20000, f), "Call any (all-in 20,000)")

func test_check_dat_vervalt_geeft_te_melden_gebeurtenis() -> void:
	var p := PreAction.new()
	p.toggle(PreAction.CHECK)
	assert_true(p.on_bet_changed(50), "true = de HUD toont de melding dat Check verviel")
	assert_true(not p.on_bet_changed(50), "tweede keer: er was niets meer te laten vervallen, dus ook geen melding")

# ------------------------------------------------------------------ 7. zwevend inzetgetal

func test_inzetlabel_afgekort_bij_grote_bedragen() -> void:
	assert_eq(ChipStack.format_label(1500), "1,500")
	assert_eq(ChipStack.format_label(9999999), "9,999,999")
	assert_eq(ChipStack.format_label(12500000), "12.5M")
	assert_eq(ChipStack.format_label(1286608618), "1.29B")
	assert_eq(ChipStack.format_label(987654321012), "987.65B")
	assert_eq(ChipStack.format_label(1500000000000), "1.5T")
	assert_gt(str(ChipStack.format_amount(1286608618)).length(), str(ChipStack.format_label(1286608618)).length(), "label is korter dan het volle getal")

func test_check_melding_alleen_bij_echte_inzetten() -> void:
	assert_true(PreAction.is_real_bet("bet"))
	assert_true(PreAction.is_real_bet("raise"))
	assert_true(PreAction.is_real_bet("allin"))
	assert_true(not PreAction.is_real_bet("post_sb"), "blinds: Check vervalt stilletjes")
	assert_true(not PreAction.is_real_bet("post_bb"))
	assert_true(not PreAction.is_real_bet("call"))
	assert_true(not PreAction.is_real_bet("fold"))
	assert_true(not PreAction.is_real_bet("check"))

# ------------------------------------------------------------------ plaatjes mogen niet over elkaar glijden

const NamePlates = preload("res://game/name_plates.gd")

func _holder(pos: Vector2, tgt: Vector2) -> Array:
	var c := Control.new()
	c.position = pos
	return [c, Vector2(120, 60), false, {"tgt": tgt, "sm": pos}, Vector2.INF]

func test_schuivende_plaatjes_springen_naar_doelplek_in_plaats_van_overlap() -> void:
	var np = NamePlates.new()
	# A schuift naar rechts, B naar links; halverwege liggen ze over elkaar, de doelplekken zijn vrij van elkaar
	var a := _holder(Vector2(300, 100), Vector2(100, 100))
	var b := _holder(Vector2(330, 110), Vector2(500, 100))
	np._snap_overlaps([a, b])
	assert_eq((a[0] as Control).position, Vector2(100, 100), "overlap tijdens het schuiven: A naar zijn doelplek")
	assert_eq((b[0] as Control).position, Vector2(500, 100))
	assert_true(not Rect2((a[0] as Control).position, a[1]).intersects(Rect2((b[0] as Control).position, b[1])))
	for h in [a[0], b[0]]:
		(h as Control).free()
	np.free()

func test_schuivende_plaatjes_zonder_overlap_blijven_zacht_schuiven() -> void:
	var np = NamePlates.new()
	var a := _holder(Vector2(100, 100), Vector2(150, 100))
	var b := _holder(Vector2(500, 100), Vector2(450, 100))
	np._snap_overlaps([a, b])
	assert_eq((a[0] as Control).position, Vector2(100, 100), "geen overlap: niets verspringen")
	assert_eq((b[0] as Control).position, Vector2(500, 100))
	for h in [a[0], b[0]]:
		(h as Control).free()
	np.free()

func test_plaatje_glijdt_niet_over_zwevend_inzetgetal() -> void:
	var np = NamePlates.new()
	var a := _holder(Vector2(300, 100), Vector2(100, 100))
	np._snap_overlaps([a], [Rect2(Vector2(330, 120), Vector2(80, 36))])
	assert_eq((a[0] as Control).position, Vector2(100, 100), "raakt het schuivende plaatje een inzetlabel: naar de vrije doelplek")
	var b := _holder(Vector2(300, 100), Vector2(100, 100))
	np._snap_overlaps([b], [Rect2(Vector2(900, 700), Vector2(80, 36))])
	assert_eq((b[0] as Control).position, Vector2(300, 100), "label elders: geen sprong")
	for h in [a[0], b[0]]:
		(h as Control).free()
	np.free()

# ------------------------------------------------------------------ rustig: geen harde sprongen

func test_grote_verplaatsing_faadt_uit_en_in_zonder_zichtbare_sprong() -> void:
	var np = NamePlates.new()
	var c := Control.new()
	var pd := {"sm": Vector2(100, 100)}
	var prev := Vector2(100, 100)
	var worst := 0.0
	var seen_out := false
	var seen_in := false
	for k in 40:
		c.position = Vector2(700, 300)            # avoid() koos een plek ver weg
		np._smooth_plate(c, pd, 0.016)
		var a: float = pd.get("amul", 1.0)
		if a < 0.99:
			seen_out = true
		if c.position == Vector2(700, 300) and a < 0.99:
			seen_in = true
		var step := c.position.distance_to(prev)
		if step > 12.0:
			worst = maxf(worst, a if k > 0 else 1.0)     # hoe zichtbaar was het plaatje bij een verspringing?
		prev = c.position
	assert_true(seen_out and seen_in, "uitfaden op de oude plek en infaden op de nieuwe")
	assert_true(worst < 0.25, "een verspringing gebeurt alleen als het plaatje (bijna) onzichtbaar is, was %s" % str(worst))
	assert_eq(c.position, Vector2(700, 300), "uiteindelijk op de nieuwe plek")
	assert_true(not pd.has("xf") and is_equal_approx(pd.get("amul", 1.0), 1.0), "daarna weer volledig zichtbaar")
	c.free()
	np.free()

func test_verborgen_tijdens_een_sprong_geeft_geen_fout() -> void:
	var np = NamePlates.new()
	var c := Control.new()
	var pd := {"xf": 0.02, "amul": 0.5}       # _process wiste "sm" toen het plaatje midden in de sprong verdween
	c.position = Vector2(700, 300)
	np._smooth_plate(c, pd, 0.016)
	assert_eq(c.position, Vector2(700, 300), "meteen op de nieuwe plek")
	assert_true(not pd.has("xf") and pd.has("sm") and is_equal_approx(pd["amul"], 1.0), "sprong afgerond, volledig zichtbaar")
	c.free()
	np.free()

func test_kleine_verplaatsing_blijft_zacht_schuiven() -> void:
	var np = NamePlates.new()
	var c := Control.new()
	var pd := {"sm": Vector2(100, 100)}
	c.position = Vector2(160, 100)
	np._smooth_plate(c, pd, 0.016)
	assert_true(c.position.x > 100.0 and c.position.x < 160.0, "schuift een stukje")
	assert_true(not pd.has("xf"), "geen sprong")
	assert_eq(float(pd.get("amul", 1.0)), 1.0, "blijft zichtbaar")
	c.free()
	np.free()

func test_vasthouden_op_uitgeweken_plek_tot_natuurlijke_plek_ruim_vrij_is() -> void:
	var c := Control.new()
	c.position = Vector2(300, 200)                            # natuurlijke plek
	var vis := [[c, Vector2(100, 50), false, {}, Vector2.INF, Vector2(300, 310)]]    # stond op (300,310): uitgeweken
	# obstakel vlak naast de natuurlijke plek (6 px ruimte): vrij, maar niet ruim vrij
	NamePlates.avoid(vis, [Rect2(Vector2(406, 200), Vector2(60, 60))], Vector2(1920, 1080))
	assert_eq(c.position, Vector2(300, 310), "blijft op de vorige plek zolang de natuurlijke plek maar net vrij is")
	# 200 px weg is te ver om te blijven hangen: het plaatje van een speler hing zo seconden lang laag op zijn arm
	c.position = Vector2(300, 200)
	NamePlates.avoid([[c, Vector2(100, 50), false, {}, Vector2.INF, Vector2(300, 400)]], [Rect2(Vector2(406, 200), Vector2(60, 60))], Vector2(1920, 1080))
	assert_eq(c.position, Vector2(300, 200), "ver uitgeweken: terug zodra de eigen plek vrij is")
	c.position = Vector2(300, 200)
	NamePlates.avoid(vis, [Rect2(Vector2(600, 200), Vector2(60, 60))], Vector2(1920, 1080))
	assert_eq(c.position, Vector2(300, 200), "natuurlijke plek ruim vrij: terug")
	c.position = Vector2(300, 200)
	var vis2 := [[c, Vector2(100, 50), false, {}, Vector2.INF, Vector2(300, 200)]]   # stond al op zijn natuurlijke plek
	NamePlates.avoid(vis2, [Rect2(Vector2(406, 200), Vector2(60, 60))], Vector2(1920, 1080))
	assert_eq(c.position, Vector2(300, 200), "niet uitgeweken: geen vasthouden")
	c.free()

## Na een camerawissel bleef een plaatje achter op een plek uit het vorige beeld, soms half buiten het scherm.
func test_plaatje_blijft_niet_achter_op_verre_plek() -> void:
	var vp := Vector2(1920, 1080)
	var c := Control.new()
	var sz := Vector2(150, 60)
	c.position = Vector2(1500, 400)
	NamePlates.avoid([[c, sz, false, {}, Vector2.INF, Vector2(1750, 1000)]], [Rect2(1480, 380, 200, 100)], vp)
	assert_true(c.position.distance_to(Vector2(1500, 400)) < 200.0, "dichterbij is plek: %s" % str(c.position))
	# plaatje werd breder (handnaam eronder) terwijl het rechts tegen de rand stond
	var wide := Vector2(300, 60)
	c.position = Vector2(1590, 400)
	NamePlates.avoid([[c, wide, false, {}, Vector2.INF, Vector2(1640, 490)]], [Rect2(1580, 380, 200, 100)], vp)
	assert_true(Rect2(Vector2.ZERO, vp).encloses(Rect2(c.position, wide)), "helemaal in beeld: %s" % str(c.position))
	c.free()

func test_vasthoudtijd_tegen_heen_en_weer_springen() -> void:
	var np = NamePlates.new()
	var c := Control.new()
	var pd := {}
	var vis := [[c, Vector2(100, 50), false, pd, Vector2.INF, Vector2.INF]]
	var a := Vector2(100, 100)
	var b := Vector2(100, 260)
	c.position = a
	np.hold_targets(vis, [], [], 0.016)
	assert_eq(c.position, a, "eerste keer: gewoon accepteren")
	c.position = b
	np.hold_targets(vis, [], [], 0.016)
	assert_eq(c.position, b, "eerste grote verplaatsing: accepteren")
	# avoid() kiest nu steeds om en om A en B: het plaatje blijft op B
	var flips := 0
	for k in 20:
		c.position = a if k % 2 == 0 else b
		np.hold_targets(vis, [], [], 0.016)
		if c.position != b:
			flips += 1
	assert_eq(flips, 0, "binnen de vasthoudtijd geen wissel van plek")
	# na de vasthoudtijd mag het wel
	c.position = a
	np.hold_targets(vis, [], [], NamePlates.HOLD_MIN + 0.1)
	assert_eq(c.position, a, "na de vasthoudtijd naar de nieuwe plek")
	# kleine verplaatsing (meebewegen met het hoofd) volgt meteen
	c.position = a + Vector2(6, 3)
	np.hold_targets(vis, [], [], 0.016)
	assert_eq(c.position, a + Vector2(6, 3))
	c.free()
	np.free()


func test_plaatje_beweegt_met_het_hoofd_mee_en_wisselt_niet_om_een_leunende_speler() -> void:
	var np = NamePlates.new()
	var c := Control.new()
	var vis := [[c, Vector2(100, 50), false, {}, Vector2(400, 200), Vector2.INF]]
	c.position = Vector2(300, 100)
	np._calm = 5.0                       # de camera staat stil
	np.hold_targets(vis, [], [], 0.016)
	vis[0][3]["hold_t"] = 10.0           # de vasthoudtijd is allang om
	# de speler leunt 30 px opzij; even lijkt een andere plek beter
	vis[0][4] = Vector2(430, 200)
	for k in 6:
		c.position = Vector2(600, 100)
		np.hold_targets(vis, [], [], 0.04)
		assert_eq(c.position, Vector2(330, 100), "meegeschoven met het hoofd, niet van plek gewisseld")
	for k in 6:
		c.position = Vector2(600, 100)
		np.hold_targets(vis, [Rect2(300, 80, 200, 120)], [], 0.04)      # nu staat er een gezicht onder
	assert_eq(c.position, Vector2(600, 100), "over een gezicht: na PATIENCE naar de andere plek")
	for k in 2:
		c.position = Vector2(300, 100)
		np.hold_targets(vis, [], [], NamePlates.PATIENCE_BODY * 0.6)
		assert_eq(c.position, Vector2(600, 100) if k == 0 else Vector2(300, 100), "alleen een arm of schouder: pas na een volle inzet")
	c.free()
	np.free()

func test_vasthoudtijd_laat_niet_vasthouden_op_plek_die_niet_vrij_meer_is() -> void:
	var np = NamePlates.new()
	var c := Control.new()
	var vis := [[c, Vector2(100, 50), false, {}, Vector2.INF, Vector2.INF]]
	var a := Vector2(100, 100)
	var b := Vector2(100, 260)
	c.position = a
	np.hold_targets(vis, [], [], 0.016)
	c.position = b
	np.hold_targets(vis, [Rect2(Vector2(90, 90), Vector2(130, 80))], [], 0.016)    # een gezicht staat nu op A
	assert_eq(c.position, b, "oude plek bezet: meteen naar de nieuwe")
	c.free()
	np.free()

# ------------------------------------------------------------------ kaartpaneel onder het bord (A8)

const Hud = preload("res://game/hud.gd")

## 1920x1080 met 2 bots: bordkaarten laag in beeld. Het kaartpaneel moet krimpen zodat het er niet overheen valt, maar
## niet onnodig klein worden; zonder bordkaarten blijft het vol.
func test_kaartpaneel_blijft_onder_de_bordkaarten() -> void:
	var h := 191.0
	var end := 710.0
	var b := 520.6
	var s := Hud.panel_fit_scale(b, end, h)
	assert_true(s < 1.0 and s > 0.85, "iets kleiner dan vol, niet onnodig klein: %s" % str(s))
	assert_true(end - h * s >= b + 10.0 - 0.001, "paneeltop blijft minstens 10 px onder de bordkaarten")
	assert_eq(Hud.panel_fit_scale(0.0, end, h), 1.0, "geen bordkaarten: vol")
	assert_eq(Hud.panel_fit_scale(300.0, end, h), 1.0, "bord hoog in beeld: vol")
	assert_eq(Hud.panel_fit_scale(700.0, end, h), 0.58, "nooit kleiner dan de minimumschaal")

# ------------------------------------------------------------------ punt 9: plaatjes bij de juiste speler, in beeld

func _vis_entry(c: Control, id: int) -> Array:
	return [c, Vector2(100, 50), false, {}, Vector2.INF, Vector2.INF, id]

func test_plaatje_staat_niet_op_het_lijf_van_een_ander_personage() -> void:
	var c := Control.new()
	c.position = Vector2(300, 150)
	var vis := [_vis_entry(c, 1)]
	var bodies := [[Rect2(Vector2(280, 100), Vector2(160, 260)), 2]]      # lijf van seat 2 (of de dealer) onder het plaatje
	NamePlates.avoid(vis, [], Vector2(1920, 1080), [], [], bodies)
	assert_true(c.visible)
	assert_true(not Rect2(c.position, Vector2(100, 50)).intersects(bodies[0][0]), "plaatje van seat 1 niet over het lijf van seat 2, stond op %s" % str(c.position))
	c.free()

func test_plaatje_mag_over_het_eigen_lijf_en_mijdt_dat_van_de_dealer() -> void:
	var c := Control.new()
	c.position = Vector2(300, 150)
	var vis := [_vis_entry(c, 1)]
	NamePlates.avoid(vis, [], Vector2(1920, 1080), [], [], [[Rect2(Vector2(280, 100), Vector2(160, 260)), 1]])
	assert_eq(c.position, Vector2(300, 150), "eigen lijf is geen hindernis")
	NamePlates.avoid(vis, [], Vector2(1920, 1080), [], [], [[Rect2(Vector2(280, 100), Vector2(160, 260)), -1]])
	assert_true(c.position != Vector2(300, 150), "het lijf van de dealer (-1) is wel een hindernis")
	c.free()

func test_plaatje_verdwijnt_niet_als_er_nergens_plek_is_zonder_lijven() -> void:
	var c := Control.new()
	c.position = Vector2(300, 150)
	var vis := [_vis_entry(c, 1)]
	# lijven van anderen bedekken het hele beeld: dan alleen de gezichten ontwijken, maar wel zichtbaar blijven
	NamePlates.avoid(vis, [], Vector2(1920, 1080), [], [], [[Rect2(Vector2(0, 0), Vector2(1920, 1080)), 2]])
	assert_true(c.visible, "een plaatje blijft in beeld")
	c.free()

func test_plaatje_blijft_helemaal_in_beeld_ook_met_brede_handnaam() -> void:
	var vp := Vector2(1920, 1080)
	var sz := Vector2(380, 70)
	for p in [Vector2(1850, 500), Vector2(-40, 500), Vector2(900, 1075), Vector2(900, -30)]:
		var q: Vector2 = NamePlates._in_view(p, sz, vp)
		var r := Rect2(q, sz)
		assert_true(r.position.x >= 0.0 and r.position.y >= 0.0 and r.end.x <= vp.x and r.end.y <= vp.y, "%s -> %s valt buiten beeld" % [str(p), str(q)])

func test_lijntje_loopt_niet_over_een_gezicht() -> void:
	var np = NamePlates.new()
	np._faces = [Rect2(Vector2(200, 200), Vector2(60, 80)), Rect2(Vector2(500, 100), Vector2(60, 80))]
	assert_true(np._line_clear(Vector2(100, 100), Vector2(530, 200) + Vector2(0, 60)), "vrij: gaat langs de gezichten")
	assert_true(not np._line_clear(Vector2(100, 240), Vector2(400, 240)), "dwars door het gezicht van een ander: geen lijntje")
	assert_true(not np._line_clear(Vector2(530, 20), Vector2(530, 260)), "ook niet door het eigen gezicht (plaatje boven het hoofd heeft geen lijntje nodig)")
	np.free()

## Bij de anderen kijk je laag tegen de stapel aan: meer geld moet van voren te zien zijn, breder of hoger.
func test_stapel_van_een_ander_groeit_van_voren() -> void:
	var CS = preload("res://game/chip_stack.gd")
	CS.unit = 10
	var last := 0.0
	for v in [250, 500, 1000, 2000, 3500]:
		var cols := {}
		var n := 0
		for e in CS.layout(v, false, true):
			var o: Vector3 = (e[1] as Transform3D).origin
			cols[roundi(o.x / (CS.CHIP_R * 2.08) * 2.0)] = true
			assert_true(absf(o.z) < CS.CHIP_R, "een rij (%d)" % v)
			n += 1
		assert_eq(n, CS.layout(v).size(), "evenveel fiches als in twee rijen (%d)" % v)
		assert_true(cols.size() <= CS.PER_ROW_FAR, "hooguit %d kolommen" % CS.PER_ROW_FAR)
		assert_true(float(n) > last + 2.0, "%d fiches: voorkant groter dan de vorige" % v)
		last = n

# ------------------------------------------------------------------ eigen kaarten in de HUD (kaart-2027)

const HoleCard = preload("res://game/hole_card.gd")

## De live kaartcamera (SubViewport) is weg; de HUD toont de eigen kaarten altijd als scherpe 2D-kaarten.
func test_hud_gebruikt_geen_live_kaartcamera_meer() -> void:
	var src := FileAccess.get_file_as_string("res://game/hud.gd")
	assert_true(not src.contains("SubViewport"), "geen SubViewport/CardCam meer in hud.gd")
	assert_true(not src.contains("_update_card_cam"), "geen camera-update meer in hud.gd")
	assert_true(src.contains("HoleCard"), "de HUD gebruikt de 2D-kaarten (HoleCard)")
	assert_true(src.contains("Settings.card_camera"), "de instelling blijft bestaan voor de 3D-kaarten op het vilt")

## Eén eigen kaart: 104 x 146 logische px (5:7, zoals de atlas) plus schaduwrand, en de juiste cel uit de atlas.
func test_hole_card_toont_de_juiste_atlascel() -> void:
	var hc = HoleCard.new()
	assert_eq(hc.size, HoleCard.CARD_SIZE + Vector2(HoleCard.PAD, HoleCard.PAD) * 2.0, "kaartmaat plus schaduwrand")
	assert_eq(HoleCard.CARD_SIZE, Vector2(104, 146), "groot en scherp: 104 x 146 logische px")
	var mat: ShaderMaterial = hc.material
	assert_true(mat != null and mat.get_shader_parameter("atlas") != null, "de kaartatlas is gekoppeld")
	hc.set_card(0)                          # 2 klaveren = cel (0, 0)
	var c0: Vector4 = mat.get_shader_parameter("cell")
	var ew := 320.0 / 4160.0
	var eh := 448.0 / 1792.0
	assert_true(absf(c0.z - ew) < 1e-5 and absf(c0.w - eh) < 1e-5, "celgrootte klopt")
	assert_true(c0.x > 0.0 and c0.x < ew and c0.y > 0.0 and c0.y < eh, "2 klaveren: cel linksboven")
	hc.set_card(51)                         # aas schoppen = cel (12, 3)
	var c1: Vector4 = mat.get_shader_parameter("cell")
	assert_true(absf(c1.x - (12.0 * ew + 0.5 / 4160.0)) < 1e-5, "aas schoppen: laatste kolom")
	assert_true(absf(c1.y - (3.0 * eh + 0.5 / 1792.0)) < 1e-5, "aas schoppen: onderste rij")
	assert_eq(hc.card(), 51)
	hc.free()
